/*
 * CoMaps routing and search, wrapped for SailMaps (see comapscore.h).
 *
 * How the pieces fit is described in docs/03-comaps-core-spike.md, section
 * 4: the routing setup follows CoMaps' routes_builder.cpp and the search
 * setup its test_search_request.cpp. Compiled as C++23 with CoMaps' include
 * paths (harbour-sailmaps.pro, CONFIG+=comaps).
 */
#include "comapscore.h"

/*
 * 4 KiB of zeros as the first thread-local data of the executable (this is
 * the first object on the link line, comaps.pri). On the Jolla Phone the
 * Mali GPU driver runs through libhybris, whose linker places the TLS of
 * every Android library it loads at TPIDR_EL0 + 0 onwards (tls_tp_base is
 * 0 in hybris/common/q/linker.cpp), and patches bionic's slots to
 * TPIDR_EL0 + 0x10..0x38. With glibc on aarch64 the executable's own TLS
 * block starts at TPIDR_EL0 + 0x10, so those libraries share the start of
 * it: anything not 0 there crashes the driver as soon as Qt creates the GL
 * context (SuperTuxKart hit the same: github.com/JimKnopfIoT/
 * supertuxkart-sailfishos). The guard gives them 4 KiB of zeros of their
 * own. CoMaps is also built without protobuf's initialised thread-local
 * cache (build-sfos.sh), and build.yml checks the first 4 KiB are zero.
 */
asm(".section .tdata.0sailmaps_guard,\"awT\",%progbits\n"
    ".balign 16\n"
    "sailmaps_tls_guard: .zero 4096\n"
    ".previous");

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
#include "indexer/classificator.hpp"
#include "indexer/classificator_loader.hpp"
#include "indexer/data_source.hpp"

#include "platform/local_country_file.hpp"
#include "platform/platform.hpp"

#include "geometry/mercator.hpp"
#include "geometry/tree4d.hpp"

#include "base/exception.hpp"

#include <algorithm>
#include <cmath>
#include <cstdlib>
#include <dirent.h>
#include <map>
#include <mutex>

namespace sailmaps {
namespace comaps {

namespace {

std::string ManeuverType(routing::turns::CarDirection d)
{
    using routing::turns::CarDirection;
    switch (d) {
    case CarDirection::GoStraight: return "continue";
    case CarDirection::TurnRight: return "right";
    case CarDirection::TurnSharpRight: return "sharp-right";
    case CarDirection::TurnSlightRight: return "slight-right";
    case CarDirection::TurnLeft: return "left";
    case CarDirection::TurnSharpLeft: return "sharp-left";
    case CarDirection::TurnSlightLeft: return "slight-left";
    case CarDirection::UTurnLeft:
    case CarDirection::UTurnRight: return "uturn";
    case CarDirection::EnterRoundAbout:
    case CarDirection::StayOnRoundAbout: return "roundabout";
    case CarDirection::LeaveRoundAbout: return "roundabout-exit";
    case CarDirection::StartAtEndOfStreet: return "continue";
    case CarDirection::ReachedYourDestination: return "arrive";
    case CarDirection::ExitHighwayToLeft: return "keep-left";
    case CarDirection::ExitHighwayToRight: return "keep-right";
    default: return "";
    }
}

std::string ManeuverType(routing::turns::PedestrianDirection d)
{
    using routing::turns::PedestrianDirection;
    switch (d) {
    case PedestrianDirection::GoStraight: return "continue";
    case PedestrianDirection::TurnRight: return "right";
    case PedestrianDirection::TurnLeft: return "left";
    case PedestrianDirection::ReachedYourDestination: return "arrive";
    default: return "";
    }
}

bool EndsWith(const std::string &s, const std::string &suffix)
{
    return s.size() >= suffix.size()
           && s.compare(s.size() - suffix.size(), suffix.size(), suffix) == 0;
}

// "amenity-cafe" -> "amenity/cafe"; deeper types keep their first two parts.
std::string Category(uint32_t type)
{
    std::string name = classif().GetReadableObjectName(type);
    size_t dash = name.find('-');
    if (dash == std::string::npos)
        return name;
    size_t second = name.find('-', dash + 1);
    std::string cat = name.substr(0, second);
    cat[dash] = '/';
    return cat;
}

} // namespace

struct Core::Impl
{
    FrozenDataSource dataSource;
    std::unique_ptr<storage::CountryInfoGetter> infoGetter;
    std::unique_ptr<search::Engine> searchEngine;
    traffic::TrafficCache trafficCache;

    // Routing maps: every registered .mwm except World and WorldCoasts.
    struct Country
    {
        platform::CountryFile file;
        m2::RectD rect;
    };
    std::map<std::string, Country> countries;
    std::vector<MapInfo> maps;

    std::map<routing::VehicleType, std::unique_ptr<routing::IndexRouter>> routers;

    std::mutex mutex; // guards the two below
    routing::RouterDelegate *runningRoute = nullptr;
    std::map<int, std::weak_ptr<search::ProcessorHandle>> searches;
    int nextSearch = 1;

    void RegisterMaps();
    std::string CountryAt(m2::PointD const &pt) const;
    routing::IndexRouter &Router(routing::VehicleType vt);
};

bool Core::PrepareEnvironment(const std::string &resourcesDir,
                              const std::string &mapsDir,
                              const std::string &configDir,
                              std::string &error)
{
    setenv("MWM_RESOURCES_DIR", resourcesDir.c_str(), 1);
    setenv("MWM_WRITABLE_DIR", mapsDir.c_str(), 1);
    const char *lang = getenv("LANG");
    if (!lang || !*lang)
        setenv("LANG", "C.UTF-8", 1);

    // Platform's constructor makes $XDG_CONFIG_HOME/CoMaps and throws when it
    // cannot; point it into the app's own config directory just for that.
    const char *old = getenv("XDG_CONFIG_HOME");
    std::string saved = old ? old : "";
    setenv("XDG_CONFIG_HOME", configDir.c_str(), 1);
    bool ok = true;
    try {
        GetPlatform();
    } catch (std::exception const &e) {
        error = std::string("CoMaps could not start: ") + e.what();
        ok = false;
    }
    if (old)
        setenv("XDG_CONFIG_HOME", saved.c_str(), 1);
    else
        unsetenv("XDG_CONFIG_HOME");
    return ok;
}

Core::Core()
    : d(new Impl)
{}

Core::~Core()
{
    d->searchEngine.reset();
    d->routers.clear();
}

bool Core::Load(std::string &error)
{
    // Check the files first: a missing one would otherwise end in a CHECK
    // (abort) somewhere inside CoMaps rather than an exception.
    Platform &p = GetPlatform();
    for (const char *f : {"classificator.txt",
                          "types.txt",
                          "categories.txt",
                          "countries.txt",
                          "packed_polygons.bin"}) {
        if (!Platform::IsFileExistsByFullPath(p.ResourcesDir() + f)) {
            error = std::string("CoMaps data file missing: ") + p.ResourcesDir() + f;
            return false;
        }
    }
    try {
        classificator::Load();
        d->infoGetter = storage::CountryInfoReader::CreateCountryInfoGetter(p);
        d->RegisterMaps();
        d->searchEngine = std::make_unique<search::Engine>(d->dataSource,
                                                           GetDefaultCategories(),
                                                           *d->infoGetter,
                                                           search::Engine::Params("en", 1));
    } catch (RootException const &e) {
        error = e.Msg();
        return false;
    } catch (std::exception const &e) {
        error = e.what();
        return false;
    }
    return true;
}

void Core::Impl::RegisterMaps()
{
    routers.clear();
    for (auto const &m : maps)
        dataSource.DeregisterMap(platform::CountryFile(m.name));
    maps.clear();
    countries.clear();

    std::string const dir = GetPlatform().WritableDir();
    std::vector<std::string> names;
    if (DIR *dp = opendir(dir.c_str())) {
        while (dirent *e = readdir(dp)) {
            std::string n = e->d_name;
            if (EndsWith(n, ".mwm"))
                names.push_back(n.substr(0, n.size() - 4));
        }
        closedir(dp);
    }
    std::sort(names.begin(), names.end());

    for (auto const &name : names) {
        platform::LocalCountryFile local(dir, platform::CountryFile(name), 0);
        local.SyncWithDisk();
        auto const reg = dataSource.RegisterMap(local);
        if (reg.second != MwmSet::RegResult::Success)
            continue; // wrong version, corrupt
        auto const info = reg.first.GetInfo();
        m2::RectD const rect = info->m_bordersRect;
        MapInfo mi;
        mi.name = name;
        mi.version = info->m_version.GetVersion();
        auto const sw = mercator::ToLatLon(rect.LeftBottom());
        auto const ne = mercator::ToLatLon(rect.RightTop());
        mi.south = sw.m_lat;
        mi.west = sw.m_lon;
        mi.north = ne.m_lat;
        mi.east = ne.m_lon;
        maps.push_back(mi);
        if (name != "World" && name != "WorldCoasts")
            countries.emplace(name, Country{local.GetCountryFile(), rect});
    }
}

std::string Core::Impl::CountryAt(m2::PointD const &pt) const
{
    // The proper answer is the region polygon (packed_polygons.bin). A map
    // that is not a CoMaps region (a test map, a custom extract) is found by
    // its bounding box instead.
    std::string const id = infoGetter ? infoGetter->GetRegionCountryId(pt) : std::string();
    if (countries.count(id))
        return id;
    for (auto const &c : countries)
        if (c.second.rect.IsPointInside(pt))
            return c.first;
    return id;
}

routing::IndexRouter &Core::Impl::Router(routing::VehicleType vt)
{
    auto &r = routers[vt];
    if (r)
        return *r;
    auto numMwmIds = std::make_shared<routing::NumMwmIds>();
    auto tree = std::make_shared<m4::Tree<routing::NumMwmId>>();
    for (auto const &c : countries) {
        numMwmIds->RegisterFile(c.second.file);
        tree->Add(numMwmIds->GetId(c.second.file), c.second.rect);
    }
    auto rects = countries; // copies for the callbacks, which outlive this call
    storage::CountryInfoGetter const *getter = infoGetter.get();
    r = std::make_unique<routing::IndexRouter>(
        vt,
        vt != routing::VehicleType::Car /* altitudes, for walking and cycling times */,
        [](std::string const &) { return std::string(); },
        [this](m2::PointD const &pt) { return CountryAt(pt); },
        [rects, getter](std::string const &id) {
            auto it = rects.find(id);
            if (it != rects.end())
                return it->second.rect;
            return getter ? getter->GetLimitRectForLeaf(id) : m2::RectD();
        },
        numMwmIds,
        tree,
        trafficCache,
        dataSource);
    return *r;
}

void Core::Reload()
{
    d->RegisterMaps();
}

std::vector<MapInfo> Core::Maps() const
{
    return d->maps;
}

bool Core::Route(const std::vector<Waypoint> &waypoints,
                 const std::string &profile,
                 const std::string &lang,
                 RouteResult &out,
                 std::string &error)
{
    if (waypoints.size() < 2) {
        error = "need two waypoints";
        return false;
    }
    if (d->countries.empty()) {
        error = "No offline maps installed";
        return false;
    }

    auto const vt = profile == "car"       ? routing::VehicleType::Car
                    : profile == "bicycle" ? routing::VehicleType::Bicycle
                                           : routing::VehicleType::Pedestrian;
    std::vector<m2::PointD> pts;
    for (auto const &w : waypoints)
        pts.push_back(mercator::FromLatLon(w.lat, w.lon));
    for (auto const &p : pts) {
        if (d->CountryAt(p).empty() || !d->countries.count(d->CountryAt(p))) {
            error = "No offline map covers this place";
            return false;
        }
    }
    // A heading on the start (a reroute while moving) as a direction vector
    // in Mercator: x east, y north.
    m2::PointD direction = m2::PointD::Zero();
    if (waypoints[0].hasHeading) {
        double const a = waypoints[0].heading * M_PI / 180.0;
        direction = m2::PointD(std::sin(a), std::cos(a));
    }

    routing::RouterDelegate delegate;
    delegate.SetTimeout(60);
    {
        std::lock_guard<std::mutex> l(d->mutex);
        d->runningRoute = &delegate;
    }
    routing::Route route("sailmaps", 0);
    routing::RouterResultCode code;
    try {
        code = d->Router(vt).CalculateRoute(routing::Checkpoints(std::move(pts)),
                                            direction,
                                            false /* adjustToPrevRoute */,
                                            delegate,
                                            route);
    } catch (RootException const &e) {
        std::lock_guard<std::mutex> l(d->mutex);
        d->runningRoute = nullptr;
        error = e.Msg();
        return false;
    }
    {
        std::lock_guard<std::mutex> l(d->mutex);
        d->runningRoute = nullptr;
    }
    if (code != routing::RouterResultCode::NoError) {
        switch (code) {
        case routing::RouterResultCode::Cancelled: error = "cancelled"; break;
        case routing::RouterResultCode::RouteNotFound: error = "No route found"; break;
        case routing::RouterResultCode::StartPointNotFound: error = "No road near the start"; break;
        case routing::RouterResultCode::EndPointNotFound:
            error = "No road near the destination";
            break;
        case routing::RouterResultCode::NeedMoreMaps:
        case routing::RouterResultCode::FileTooOld:
            error = "The offline maps do not cover this route";
            break;
        default: error = DebugPrint(code);
        }
        return false;
    }

    auto const &poly = route.GetPoly().GetPoints();
    out = RouteResult();
    for (auto const &p : poly) {
        auto const ll = mercator::ToLatLon(p);
        out.lats.push_back(ll.m_lat);
        out.lons.push_back(ll.m_lon);
    }
    uint32_t const last = poly.empty() ? 0 : uint32_t(poly.size() - 1);
    out.length = route.GetTotalDistanceMeters();
    out.duration = route.GetTotalTimeSec();

    // Segment i runs from vertex i to vertex i + 1 (route.hpp).
    auto const &segs = route.GetRouteSegments();
    out.timeAt.assign(poly.size(), 0.0);
    for (size_t i = 0; i < segs.size() && i + 1 < poly.size(); ++i)
        out.timeAt[i + 1] = segs[i].GetTimeFromBeginningSec();

    Maneuver depart;
    depart.type = "depart";
    out.maneuvers.push_back(depart);
    bool const pedestrian = vt == routing::VehicleType::Pedestrian;
    for (auto const &s : route.GetTurnsForDisplay(lang)) {
        Maneuver m;
        m.type = pedestrian ? ManeuverType(s.m_pedestrianTurn) : ManeuverType(s.m_turn);
        if (m.type.empty())
            continue;
        uint32_t const idx = s.m_index < segs.size() ? segs[s.m_index].GetTurn().m_index : last;
        m.index = std::min(idx, last);
        m.instruction = s.m_textualInstruction;
        m.street = s.m_toRoad.m_name;
        m.exit = int(s.m_exitNum);
        if (m.index == 0) {
            // A first step at the start ("start at the end of the street")
            // says what depart says; keep its street.
            out.maneuvers[0].street = m.street;
            if (!m.instruction.empty())
                out.maneuvers[0].instruction = m.instruction;
            continue;
        }
        if (m.index < out.maneuvers.back().index)
            m.index = out.maneuvers.back().index;
        out.maneuvers.push_back(m);
    }
    // Intermediate waypoints: CoMaps has no turn for them, but each one
    // ends a subroute (whose end segment index is the vertex reached).
    for (auto const &sub = route.GetSubroutes();
         auto const &a :
         std::vector<routing::Route::SubrouteAttrs>(sub.begin(),
                                                    sub.empty() ? sub.end() : sub.end() - 1)) {
        Maneuver w;
        w.type = "waypoint";
        w.index = std::min(uint32_t(a.GetEndSegmentIdx()), last);
        auto pos = std::upper_bound(out.maneuvers.begin(),
                                    out.maneuvers.end(),
                                    w.index,
                                    [](uint32_t i, Maneuver const &m) { return i < m.index; });
        out.maneuvers.insert(pos, w);
    }
    for (size_t i = 1; i + 1 < out.maneuvers.size(); ++i)
        if (out.maneuvers[i].type == "arrive")
            out.maneuvers[i].type = "waypoint";
    if (out.maneuvers.back().type != "arrive") {
        Maneuver arrive;
        arrive.type = "arrive";
        arrive.index = last;
        out.maneuvers.push_back(arrive);
    } else {
        out.maneuvers.back().index = last;
    }
    return true;
}

void Core::CancelRoute()
{
    std::lock_guard<std::mutex> l(d->mutex);
    if (d->runningRoute)
        d->runningRoute->Cancel();
}

int Core::Search(const std::string &query,
                 bool hasNear,
                 double lat,
                 double lon,
                 int limit,
                 const std::string &lang,
                 const SearchDone &done)
{
    if (!d->searchEngine) {
        done(std::vector<Place>(), false);
        return 0;
    }
    search::SearchParams p;
    p.m_query = query;
    p.m_inputLocale = lang;
    p.m_mode = search::Mode::Everywhere;
    p.m_needAddress = true;
    p.m_maxNumResults = std::max(1, limit);
    if (hasNear) {
        m2::PointD const c = mercator::FromLatLon(lat, lon);
        p.m_position = c;
        // About 20 km around the centre: results nearby rank first.
        p.m_viewport = mercator::RectByCenterXYAndSizeInMeters(c, 20000);
    } else if (!d->countries.empty()) {
        p.m_viewport = d->countries.begin()->second.rect;
    } else {
        p.m_viewport = mercator::Bounds::FullRect();
    }
    p.m_onResults = [done](search::Results const &rs) {
        if (!rs.IsEndMarker())
            return;
        std::vector<Place> places;
        for (auto const &r : rs) {
            if (r.GetResultType() != search::Result::Type::Feature || !r.HasPoint())
                continue;
            Place pl;
            auto const ll = mercator::ToLatLon(r.GetFeatureCenter());
            pl.lat = ll.m_lat;
            pl.lon = ll.m_lon;
            pl.name = r.GetString();
            pl.label = r.GetAddress();
            pl.category = Category(r.GetFeatureType());
            auto const &fid = r.GetFeatureID();
            pl.id = "comaps:"
                    + (fid.m_mwmId.IsAlive() ? fid.m_mwmId.GetInfo()->GetCountryName()
                                             : std::string())
                    + ":" + std::to_string(fid.m_index);
            if (pl.name.empty())
                pl.name = pl.label;
            places.push_back(pl);
        }
        done(places, rs.IsEndedCancelled());
    };
    std::lock_guard<std::mutex> l(d->mutex);
    for (auto it = d->searches.begin(); it != d->searches.end();)
        it = it->second.expired() ? d->searches.erase(it) : std::next(it);
    int const handle = d->nextSearch++;
    d->searches[handle] = d->searchEngine->Search(std::move(p));
    return handle;
}

void Core::CancelSearch(int handle)
{
    std::lock_guard<std::mutex> l(d->mutex);
    auto it = d->searches.find(handle);
    if (it == d->searches.end())
        return;
    if (auto h = it->second.lock())
        h->Cancel();
    d->searches.erase(it);
}

} // namespace comaps
} // namespace sailmaps
