/*
 * The CoMaps routing and search core behind a plain C++ interface.
 *
 * comapscore.cpp is the only file that includes CoMaps headers; it is
 * compiled as C++23 (CoMaps needs it) while the rest of the app builds as
 * C++11 against Qt 5.6. This header therefore uses only C++11 and the
 * standard library, no Qt and no CoMaps types.
 *
 * Threading: Load(), Reload(), Route() and Search() are called from one
 * worker thread (CoMapsEngine's). CancelRoute() and CancelSearch() may be
 * called from any thread. Search's callback runs on a CoMaps search thread.
 */
#ifndef SAILMAPS_COMAPSCORE_H
#define SAILMAPS_COMAPSCORE_H

#include <cstdint>
#include <functional>
#include <memory>
#include <string>
#include <vector>

namespace sailmaps {
namespace comaps {

struct Waypoint
{
    double lat = 0, lon = 0;
    bool hasHeading = false;
    double heading = 0; // degrees clockwise from north
};

struct Maneuver
{
    std::string type;   // one of Providers.js MANEUVER_TYPES
    uint32_t index = 0; // vertex in points
    std::string instruction;
    std::string street;
    int exit = 0;
};

struct RouteResult
{
    std::vector<double> lats, lons;  // the polyline
    std::vector<double> timeAt;      // seconds from the start, per vertex
    double length = 0;               // metres
    double duration = 0;             // seconds
    std::vector<Maneuver> maneuvers; // depart ... arrive
};

struct Place
{
    std::string id, name, label, category;
    double lat = 0, lon = 0;
};

struct MapInfo
{
    std::string name;    // "Finland_Southern", "World"
    int64_t version = 0; // data version (yymmdd)
    double south = 0, west = 0, north = 0, east = 0;
};

class Core
{
public:
    /*
     * Must run before anything touches CoMaps' Platform (it reads these once):
     * the read-only data files, the directory holding the .mwm maps, and a
     * directory CoMaps may create its settings in (Sailjail does not allow
     * ~/.config/CoMaps). Sets LANG to C.UTF-8 when it is empty: CoMaps'
     * search crashes without a locale.
     */
    // Returns false, with the reason in error, if CoMaps' Platform could
    // not be set up (it throws, e.g. when it cannot create its directory).
    // Call it before other threads run: it sets environment variables.
    static bool PrepareEnvironment(const std::string &resourcesDir,
                                   const std::string &mapsDir,
                                   const std::string &configDir,
                                   std::string &error);

    Core();
    ~Core();

    // Loads the classificator and registers every .mwm in mapsDir.
    // Returns false and sets error when the data files are unusable.
    bool Load(std::string &error);
    // Re-scans mapsDir after maps were added or deleted.
    void Reload();
    std::vector<MapInfo> Maps() const;

    // profile: "car", "bicycle" or "foot". lang: "en", "fi", ... for the
    // instructions. Returns false and sets error when there is no route.
    bool Route(const std::vector<Waypoint> &waypoints,
               const std::string &profile,
               const std::string &lang,
               RouteResult &out,
               std::string &error);
    void CancelRoute();

    typedef std::function<void(const std::vector<Place> &places, bool cancelled)> SearchDone;
    // Starts a search and returns at once; `done` is called exactly once.
    // Returns a handle for CancelSearch().
    int Search(const std::string &query,
               bool hasNear,
               double lat,
               double lon,
               int limit,
               const std::string &lang,
               const SearchDone &done);
    void CancelSearch(int handle);

private:
    struct Impl;
    std::unique_ptr<Impl> d;
};

} // namespace comaps
} // namespace sailmaps

#endif
