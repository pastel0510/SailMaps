.pragma library
.import "Http.js" as Http
.import "../js/Polyline.js" as Polyline
.import "../js/Geo.js" as Geo
.import "Instructions.js" as Instructions

/*
 * OSRM router (BSD-2; https://project-osrm.org). FOSSGIS runs one instance
 * per profile: routing.openstreetmap.de/routed-car|routed-bike|routed-foot.
 *
 *   GET /route/v1/{profile}/{lon,lat;lon,lat}?overview=full&steps=true
 *       &geometries=polyline6
 *   -> {code: "Ok", routes: [{distance, duration, geometry, legs: [{steps}]}]}
 *
 * OSRM returns structured maneuvers (type + modifier) but no sentences, so
 * the text comes from Instructions.js, in the app's own translations.
 */

var ID = "osrm"

/* Path prefix per profile, for servers (like FOSSGIS) that run one each. */
var DEFAULT_PATHS = { car: "/routed-car", bicycle: "/routed-bike", foot: "/routed-foot" }
var OSRM_PROFILE = { car: "driving", bicycle: "cycling", foot: "foot" }

function mapType(man) {
    var t = man.type, mod = man.modifier || "straight"
    if (t === "depart") return "depart"
    if (t === "arrive") return "arrive"
    if (t === "roundabout" || t === "rotary" || t === "roundabout turn") return "roundabout"
    if (t === "exit roundabout" || t === "exit rotary") return "roundabout-exit"
    if (t === "merge") return "merge"
    if (t === "fork" || t === "on ramp" || t === "off ramp") {
        if (mod.indexOf("right") !== -1) return "keep-right"
        if (mod.indexOf("left") !== -1) return "keep-left"
        return "continue"
    }
    switch (mod) {
    case "uturn": return "uturn"
    case "sharp right": return "sharp-right"
    case "right": return "right"
    case "slight right": return "slight-right"
    case "slight left": return "slight-left"
    case "left": return "left"
    case "sharp left": return "sharp-left"
    default: return "continue"
    }
}

function parse(data, profile) {
    var r = data && data.routes && data.routes[0]
    if (!r) return null
    var points = Polyline.decode(r.geometry, 6)
    var cum = Geo.cumulative(points)
    var maneuvers = []
    var cursor = 0
    var legs = r.legs || []
    for (var li = 0; li < legs.length; li++) {
        var steps = legs[li].steps || []
        for (var si = 0; si < steps.length; si++) {
            var s = steps[si]
            var man = s.maneuver || {}
            if (man.type === "notification") continue
            var type = mapType(man)
            if (li > 0 && type === "depart") type = "continue"
            if (li < legs.length - 1 && type === "arrive") type = "waypoint"
            // Find the maneuver's vertex by walking forward from the previous
            // one: a global nearest-point search would put the second pass of
            // a route through the same junction on the first.
            var loc = { lat: man.location[1], lon: man.location[0] }
            var hit = Geo.nearestOnLine(loc, points, cum, cursor, points.length - 2)
            var idx = hit ? (hit.t > 0.5 ? hit.index + 1 : hit.index) : cursor
            if (idx < cursor) idx = cursor
            cursor = idx
            var street = s.name || s.ref || ""
            var m = {
                type: type,
                index: idx,
                street: street,
                exit: man.exit || 0,
                length: s.distance || 0,
                duration: s.duration || 0
            }
            m.instruction = Instructions.text(m)
            maneuvers.push(m)
        }
    }
    return {
        points: points,
        length: r.distance,
        duration: r.duration,
        profile: profile,
        maneuvers: maneuvers,
        source: ID
    }
}

function route(cfg, waypoints, opts, onOk, onErr) {
    opts = opts || {}
    var profile = opts.profile || "car"
    var prefix = cfg.paths ? (cfg.paths[profile] || "") : (cfg.baseUrl.indexOf("routing.openstreetmap.de") !== -1 ? DEFAULT_PATHS[profile] : "")
    var coords = waypoints.map(function (w) { return w.lon.toFixed(6) + "," + w.lat.toFixed(6) }).join(";")
    var params = { overview: "full", steps: "true", geometries: "polyline6" }
    if (waypoints[0].heading !== undefined && !isNaN(waypoints[0].heading)) {
        var b = [Math.round(waypoints[0].heading) + ",45"]
        for (var i = 1; i < waypoints.length; i++) b.push("")
        params.bearings = b.join(";")
    }
    var ex = []
    if (opts.avoid) {
        if (opts.avoid.tolls) ex.push("toll")
        if (opts.avoid.highways) ex.push("motorway")
        if (opts.avoid.ferries) ex.push("ferry")
    }
    if (ex.length && profile === "car") params.exclude = ex.join(",")
    return Http.request({ base: cfg.baseUrl,
                          path: prefix + "/route/v1/" + (OSRM_PROFILE[profile] || "driving") + "/" + coords,
                          params: params, timeout: 30000 }, function (data) {
        if (data.code && data.code !== "Ok") {
            if (onErr) onErr({ status: 200, message: data.message || data.code })
            return
        }
        var r = parse(data, profile)
        if (!r) { if (onErr) onErr({ status: 200, message: qsTr("No route in the response") }); return }
        onOk(r)
    }, function (err) {
        if (err.body && err.body.message) err.message = err.body.message
        if (onErr) onErr(err)
    })
}
