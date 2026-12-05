.pragma library
.import "Http.js" as Http
.import "../js/Polyline.js" as Polyline

/*
 * Valhalla router (MIT; https://github.com/valhalla/valhalla). The public
 * FOSSGIS instance runs at valhalla1.openstreetmap.de; OSM Scout Server runs
 * one on the phone itself for offline routing, so this module is also the
 * offline router.
 *
 *   POST /route  {locations, costing, directions_options, costing_options}
 *   -> {trip: {legs: [{shape (polyline6), maneuvers: [...]}], summary, units}}
 *   errors: HTTP 400 {error_code, error, status_code}
 *
 * Why Valhalla is the default: it returns localised, ready-to-speak
 * instructions (`verbal_transition_alert_instruction`,
 * `verbal_pre_transition_instruction`) in ~40 languages, which is exactly
 * what voice guidance needs and what OSRM does not provide.
 */

var ID = "valhalla"

var COSTING = { car: "auto", bicycle: "bicycle", foot: "pedestrian" }

/* Valhalla's maneuver type enum (valhalla/proto/directions.proto). */
var TYPES = {
    1: "depart", 2: "depart", 3: "depart",
    4: "arrive", 5: "arrive", 6: "arrive",
    7: "continue", 8: "continue", 17: "continue", 22: "continue", 29: "continue",
    9: "slight-right", 10: "right", 11: "sharp-right",
    12: "uturn", 13: "uturn",
    14: "sharp-left", 15: "left", 16: "slight-left",
    18: "keep-right", 20: "keep-right", 23: "keep-right",
    19: "keep-left", 21: "keep-left", 24: "keep-left",
    25: "merge", 37: "merge", 38: "merge",
    26: "roundabout", 27: "roundabout-exit",
    28: "ferry"
}

function buildRequest(waypoints, opts) {
    opts = opts || {}
    var locs = waypoints.map(function (w, i) {
        var l = { lat: w.lat, lon: w.lon, type: (i === 0 || i === waypoints.length - 1) ? "break" : "through" }
        if (w.heading !== undefined && w.heading !== null && !isNaN(w.heading)) {
            l.heading = Math.round(w.heading)
            l.heading_tolerance = 45
        }
        return l
    })
    var costing = COSTING[opts.profile] || "auto"
    var co = {}
    var avoid = opts.avoid || {}
    if (costing === "auto") {
        co.auto = {}
        if (avoid.tolls) co.auto.use_tolls = 0
        if (avoid.highways) co.auto.use_highways = 0
        if (avoid.ferries) co.auto.use_ferry = 0
    } else if (avoid.ferries) {
        co[costing] = { use_ferry: 0 }
    }
    return {
        locations: locs,
        costing: costing,
        costing_options: co,
        directions_options: {
            units: opts.units === "imperial" ? "miles" : "kilometers",
            language: opts.lang || "en-US"
        }
    }
}

function parse(data, profile) {
    var trip = data && data.trip
    if (!trip || !trip.legs || !trip.legs.length) return null
    var toMeters = trip.units === "miles" ? 1609.344 : 1000
    var points = [], maneuvers = []
    for (var li = 0; li < trip.legs.length; li++) {
        var leg = trip.legs[li]
        var shape = Polyline.decode(leg.shape, 6)
        // Legs share their joint vertex; drop the duplicate and shift the
        // following leg's shape indices by what is already in `points`.
        var offset = points.length ? points.length - 1 : 0
        for (var p = (points.length ? 1 : 0); p < shape.length; p++) points.push(shape[p])
        var ms = leg.maneuvers || []
        for (var mi = 0; mi < ms.length; mi++) {
            var m = ms[mi]
            var type = TYPES[m.type] || "continue"
            // Intermediate legs end in "arrive" and start in "depart" at a
            // via point; keep them as a waypoint marker only at the trip ends.
            if (li > 0 && mi === 0 && type === "depart") type = "continue"
            if (li < trip.legs.length - 1 && mi === ms.length - 1 && type === "arrive") type = "waypoint"
            maneuvers.push({
                type: type,
                index: offset + (m.begin_shape_index || 0),
                instruction: m.instruction || "",
                verbalAlert: m.verbal_transition_alert_instruction || m.verbal_pre_transition_instruction || "",
                verbalPre: m.verbal_pre_transition_instruction || m.instruction || "",
                street: (m.street_names && m.street_names.length) ? m.street_names[0] : "",
                exit: m.roundabout_exit_count || 0,
                length: (m.length || 0) * toMeters,
                duration: m.time || 0
            })
        }
    }
    return {
        points: points,
        length: (trip.summary ? trip.summary.length : 0) * toMeters,
        duration: trip.summary ? trip.summary.time : 0,
        profile: profile,
        maneuvers: maneuvers,
        source: ID
    }
}

function route(cfg, waypoints, opts, onOk, onErr) {
    var req = buildRequest(waypoints, opts)
    // OSM Scout Server exposes Valhalla as GET /v2/route?json=…; the public
    // instances take a POST body. cfg.getJson selects the former.
    var http = cfg.getJson
        ? { base: cfg.baseUrl, path: cfg.routePath || "/v2/route", params: { json: JSON.stringify(req) } }
        : { base: cfg.baseUrl, path: cfg.routePath || "/route", method: "POST", body: req }
    http.timeout = 30000
    return Http.request(http, function (data) {
        var r = parse(data, (opts && opts.profile) || "car")
        if (!r) { if (onErr) onErr({ status: 200, message: qsTr("No route in the response") }); return }
        onOk(r)
    }, function (err) {
        if (err.body && err.body.error) err.message = err.body.error
        if (onErr) onErr(err)
    })
}
