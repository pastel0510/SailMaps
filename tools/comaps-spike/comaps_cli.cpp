// Minimal CoMaps-core CLI: load one MWM, route between two lat/lon points, search by name.
// Usage: comaps_cli <mwm-name-without-ext> route <car|ped|bike> lat1 lon1 lat2 lon2
//        comaps_cli <mwm-name-without-ext> search "<query>" [lat lon]
// Env: MWM_RESOURCES_DIR (CoMaps data/), MWM_WRITABLE_DIR (dir containing the .mwm).
#include "routing/checkpoints.hpp"
#include "routing/index_router.hpp"
#include "routing/route.hpp"
#include "routing/router_delegate.hpp"
#include "routing/routing_callbacks.hpp"
#include "routing_common/num_mwm_id.hpp"
#include "traffic/traffic_cache.hpp"

#include "search/engine.hpp"
#include "search/result.hpp"
#include "search/search_params.hpp"

#include "storage/country_info_getter.hpp"

#include "indexer/categories_holder.hpp"
#include "indexer/classificator_loader.hpp"
#include "indexer/data_source.hpp"

#include "platform/local_country_file.hpp"
#include "platform/platform.hpp"

#include "geometry/mercator.hpp"
#include "geometry/tree4d.hpp"

#include "base/logging.hpp"
#include "base/timer.hpp"

#include <condition_variable>
#include <cstdio>
#include <cstdlib>
#include <iostream>
#include <mutex>

using namespace std;

int main(int argc, char ** argv)
{
  if (argc < 4) { cerr << "usage: see source\n"; return 2; }
  string const mwmName = argv[1];
  string const cmd = argv[2];

  base::Timer t;
  classificator::Load();
  FrozenDataSource ds;
  auto const lf = platform::LocalCountryFile::MakeForTesting(mwmName);
  auto const reg = ds.RegisterMap(lf);
  if (reg.second != MwmSet::RegResult::Success) { cerr << "RegisterMap failed: " << DebugPrint(reg.second) << "\n"; return 1; }
  auto const info = reg.first.GetInfo();
  auto const ll1 = mercator::ToLatLon(info->m_bordersRect.LeftBottom());
  auto const ll2 = mercator::ToLatLon(info->m_bordersRect.RightTop());
  printf("Loaded %s: format v%d (data version %lld), bounds %.5f,%.5f .. %.5f,%.5f, init %.3f s\n",
         mwmName.c_str(), static_cast<int>(info->m_version.GetFormat()),
         static_cast<long long>(info->m_version.GetVersion()), ll1.m_lat, ll1.m_lon, ll2.m_lat, ll2.m_lon,
         t.ElapsedSeconds());

  if (cmd == "route" && argc >= 8)
  {
    string const mode = argv[3];
    auto const vt = mode == "car" ? routing::VehicleType::Car
                  : mode == "bike" ? routing::VehicleType::Bicycle : routing::VehicleType::Pedestrian;
    m2::PointD const a = mercator::FromLatLon(atof(argv[4]), atof(argv[5]));
    m2::PointD const b = mercator::FromLatLon(atof(argv[6]), atof(argv[7]));

    auto numMwmIds = make_shared<routing::NumMwmIds>();
    numMwmIds->RegisterFile(lf.GetCountryFile());
    auto tree = make_shared<m4::Tree<routing::NumMwmId>>();
    tree->Add(numMwmIds->GetId(lf.GetCountryFile()), info->m_bordersRect);
    traffic::TrafficCache trafficCache;
    m2::RectD const rect = info->m_bordersRect;

    routing::IndexRouter router(
        vt, vt != routing::VehicleType::Car /* loadAltitudes */,
        [](string const &) { return string(); },              // country parent name
        [mwmName](m2::PointD const &) { return mwmName; },    // point -> country file
        [rect](string const &) { return rect; },              // country -> rect
        numMwmIds, tree, trafficCache, ds);

    routing::RouterDelegate delegate;
    delegate.SetTimeout(60);
    routing::Route route("spike", 0);
    t.Reset();
    auto const code = router.CalculateRoute(routing::Checkpoints(a, b), m2::PointD::Zero(), false, delegate, route);
    printf("Route result: %s in %.3f s\n", DebugPrint(code).c_str(), t.ElapsedSeconds());
    if (code != routing::RouterResultCode::NoError)
      return 1;
    printf("Distance: %.0f m, ETA: %.0f s, polyline points: %zu\n", route.GetTotalDistanceMeters(),
           route.GetTotalTimeSec(), route.GetPoly().GetSize());
    auto const steps = route.GetTurnsForDisplay("en");
    printf("Steps (%zu):\n", steps.size());
    for (auto const & s : steps)
      printf("  %7.0f m (+%5.0f)  %-22s from '%s' to '%s'  %s\n", s.m_distFromStartMeters, s.m_distMeters,
             vt == routing::VehicleType::Pedestrian ? DebugPrint(s.m_pedestrianTurn).c_str()
                                                    : DebugPrint(s.m_turn).c_str(),
             s.m_fromStreetName.c_str(), s.m_toRoad.m_name.c_str(), s.m_textualInstruction.c_str());
    return 0;
  }

  if (cmd == "search")
  {
    auto infoGetter = storage::CountryInfoReader::CreateCountryInfoGetter(GetPlatform());
    search::Engine engine(ds, GetDefaultCategories(), *infoGetter, search::Engine::Params("en", 1));
    mutex mu; condition_variable cv; bool done = false;
    search::SearchParams p;
    p.m_query = argv[3];
    p.m_inputLocale = "en";
    p.m_mode = search::Mode::Everywhere;
    p.m_viewport = info->m_bordersRect;
    if (argc >= 6) p.m_position = mercator::FromLatLon(atof(argv[4]), atof(argv[5]));
    p.m_needAddress = true;
    p.m_maxNumResults = 10;
    vector<search::Result> results;
    p.m_onResults = [&](search::Results const & rs)
    {
      lock_guard<mutex> l(mu);
      results.assign(rs.begin(), rs.end());
      if (rs.IsEndMarker()) { done = true; cv.notify_one(); }
    };
    t.Reset();
    engine.Search(p);
    { unique_lock<mutex> l(mu); cv.wait(l, [&] { return done; }); }
    printf("Search '%s': %zu results in %.3f s\n", p.m_query.c_str(), results.size(), t.ElapsedSeconds());
    for (auto const & r : results)
    {
      if (r.GetResultType() != search::Result::Type::Feature) { printf("  [non-feature] %s\n", r.GetString().c_str()); continue; }
      auto const ll = mercator::ToLatLon(r.GetFeatureCenter());
      printf("  %-40s | %-40s | %.5f,%.5f\n", r.GetString().c_str(), r.GetAddress().c_str(), ll.m_lat, ll.m_lon);
    }
    return 0;
  }
  cerr << "bad command\n";
  return 2;
}
