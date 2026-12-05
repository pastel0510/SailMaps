.pragma library
.import "../js/Geo.js" as Geo
.import "Photon.js" as Photon
.import "Nominatim.js" as Nominatim
.import "Valhalla.js" as Valhalla
.import "Osrm.js" as Osrm
.import "OsmScout.js" as OsmScout
.import "CoMaps.js" as CoMaps

/*
 * Provider registry: which services exist, their default endpoints, and the
 * invariants every module's output must satisfy (Providers.md).
 *
 * Endpoint choices and their usage policies are in docs/02-architecture.md,
 * "Online services". In short: community servers are free, keyless and run
 * by volunteers, so the app identifies itself (User-Agent, set in C++),
 * caches, never bulk-downloads, and lets the user point at their own server
 * or OSM Scout Server on the phone.
 */

var MANEUVER_TYPES = [
    "depart", "arrive", "waypoint", "continue",
    "slight-right", "right", "sharp-right", "uturn", "sharp-left", "left", "slight-left",
    "keep-right", "keep-left", "merge", "roundabout", "roundabout-exit", "ferry"
]

var GEOCODERS = {
    photon: {
        module: Photon, name: "Photon (komoot)",
        baseUrl: "https://photon.komoot.io",
        // Photon is built for search-as-you-type.
        autocomplete: true
    },
    nominatim: {
        module: Nominatim, name: "Nominatim (OpenStreetMap)",
        baseUrl: "https://nominatim.openstreetmap.org",
        // Usage policy: max 1 request/s and no autocomplete. Searching only
        // on Enter keeps a person well under that.
        autocomplete: false
    },
    osmscout: {
        // Offline, on the phone (OSM Scout Server, from OpenRepos/Chum).
        module: OsmScout, name: "OSM Scout Server (offline)",
        baseUrl: "http://127.0.0.1:8553",
        autocomplete: true,
        reverse: false,      // the server has no reverse geocoding endpoint
        local: true
    },
    comaps: {
        // CoMaps' own search engine inside the app, on maps downloaded in
        // Offline maps. Only in builds made with CONFIG+=comaps.
        module: CoMaps, name: "Offline maps (CoMaps)",
        baseUrl: "",
        autocomplete: true,
        reverse: false,
        local: true,
        requires: "comaps"
    }
}

var ROUTERS = {
    valhalla: {
        module: Valhalla, name: "Valhalla (FOSSGIS)",
        baseUrl: "https://valhalla1.openstreetmap.de",
        profiles: ["car", "bicycle", "foot"]
    },
    osrm: {
        module: Osrm, name: "OSRM (FOSSGIS)",
        baseUrl: "https://routing.openstreetmap.de",
        profiles: ["car", "bicycle", "foot"]
    },
    osmscout: {
        // OSM Scout Server's bundled Valhalla: offline routing.
        module: Valhalla, name: "OSM Scout Server (offline)",
        baseUrl: "http://127.0.0.1:8553",
        routePath: "/v2/route",
        getJson: true,
        profiles: ["car", "bicycle", "foot"],
        local: true
    },
    comaps: {
        // CoMaps' router inside the app (see GEOCODERS.comaps).
        module: CoMaps, name: "Offline maps (CoMaps)",
        baseUrl: "",
        profiles: ["car", "bicycle", "foot"],
        local: true,
        requires: "comaps"
    }
}

var DEFAULT_GEOCODER = "photon"
var DEFAULT_ROUTER = "valhalla"

/* Config for a provider: the registry default, with a user URL override.
 * `extra` is merged in (Backend passes the CoMaps engine as cfg.engine). */
function config(registry, id, overrideUrl, extra) {
    var e = registry[id]
    if (!e) return null
    var cfg = {}
    for (var k in e) if (k !== "module") cfg[k] = e[k]
    if (overrideUrl) cfg.baseUrl = overrideUrl
    if (extra) for (var x in extra) cfg[x] = extra[x]
    return cfg
}

/* Whether this build has what a provider `requires` (caps: ["comaps"]). */
function available(registry, id, caps) {
    var e = registry[id]
    return !!e && (!e.requires || (caps || []).indexOf(e.requires) !== -1)
}

/* The ids to offer in Settings. */
function ids(registry, caps) {
    return Object.keys(registry).filter(function (id) { return available(registry, id, caps) })
}

/* The id to use: the chosen one, or the default when this build lacks it. */
function effective(registry, id, caps, fallback) {
    return available(registry, id, caps) ? id : fallback
}

function geocoder(id) { return (GEOCODERS[id] || GEOCODERS[DEFAULT_GEOCODER]).module }
function router(id) { return (ROUTERS[id] || ROUTERS[DEFAULT_ROUTER]).module }

/* Ids whose provider lives on the phone, i.e. works with no network. */
function isLocal(registry, id) { return !!(registry[id] && registry[id].local) }

/*
 * Complete a module's route and check the contract. Returns an error string,
 * or "" when the route is usable. Called by Backend on every route, and by
 * the conformance test on every module.
 */
function finishRoute(r) {
    if (!r || !r.points || r.points.length < 2) return "route has fewer than two points"
    r.cum = Geo.cumulative(r.points)
    var geomLen = r.cum[r.cum.length - 1]
    if (!(r.length > 0)) r.length = geomLen
    r.bounds = Geo.boundsOf(r.points)
    var ms = r.maneuvers || []
    if (ms.length < 2) return "route has fewer than two maneuvers"
    if (ms[0].type !== "depart") return "first maneuver is " + ms[0].type + ", not depart"
    if (ms[ms.length - 1].type !== "arrive") return "last maneuver is " + ms[ms.length - 1].type + ", not arrive"
    var last = 0
    for (var i = 0; i < ms.length; i++) {
        var m = ms[i]
        if (MANEUVER_TYPES.indexOf(m.type) === -1) return "unknown maneuver type " + m.type
        if (!(m.index >= 0 && m.index < r.points.length)) return "maneuver " + i + " index out of range"
        if (m.index < last) return "maneuver " + i + " index goes backwards"
        last = m.index
        m.along = r.cum[m.index]
        if (m.instruction === undefined) m.instruction = ""
        if (m.street === undefined) m.street = ""
        if (m.exit === undefined) m.exit = 0
    }
    // The router's length and the geometry's should agree; a large mismatch
    // means a precision or unit bug (polyline5 vs 6, miles vs km).
    if (Math.abs(geomLen - r.length) > Math.max(50, 0.05 * r.length))
        return "geometry length " + Math.round(geomLen) + " m disagrees with reported " + Math.round(r.length) + " m"
    return ""
}
