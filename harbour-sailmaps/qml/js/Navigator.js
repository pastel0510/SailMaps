.pragma library
.import "Geo.js" as Geo

/*
 * Navigator — turn-by-turn guidance as a pure state machine.
 *
 *   var nav = Navigator.create(route, { profile: "car" })
 *   var r = Navigator.update(nav, fix)   // on every position fix
 *   r.events    -> [{kind: "announce", stage, maneuver, distance},
 *                   {kind: "offroute"}, {kind: "arrived"}]
 *   r.snapshot  -> what the navigation overlay and the cover draw
 *
 * No timers, no QML, no I/O: Backend feeds it fixes and acts on the events
 * (speaks, reroutes, stops). That is what lets test/qml/tst_navigator.qml
 * drive a whole trip, including GPS noise and a wrong turn, in milliseconds.
 *
 * `route` is the normalised shape every router module returns
 * (qml/api/Router.md): {points, cum, length, duration, maneuvers[]} with each
 * maneuver carrying `index` (the vertex where it happens), `along` (metres from
 * the start), `type`, `instruction`, and optional `verbal*` strings.
 */

/*
 * Tuning per travel mode. Distances in metres, times in seconds.
 *   offRoute:   how far from the line a fix may be before it counts as off
 *   offFixes:   consecutive off-route fixes before rerouting (GPS jitter in
 *               city canyons regularly throws single fixes 40 m sideways)
 *   minSpeed:   assumed speed when the fix has none, for prompt timing
 *   nowTime/nearTime/farTime: seconds-before-maneuver for each prompt stage
 *   nowMin/nearMin: floors in metres, so a slow walker still gets a prompt
 *   arrive:     distance to destination that counts as arrived
 */
var PROFILES = {
    car:     { offRoute: 35, offFixes: 3, minSpeed: 8,   nowTime: 5, nearTime: 15, farTime: 60,
               nowMin: 30, nearMin: 150, farMin: 700, arrive: 30 },
    bicycle: { offRoute: 25, offFixes: 3, minSpeed: 4,   nowTime: 5, nearTime: 15, farTime: 45,
               nowMin: 15, nearMin: 60,  farMin: 250, arrive: 20 },
    foot:    { offRoute: 25, offFixes: 4, minSpeed: 1.3, nowTime: 8, nearTime: 25, farTime: 0,
               nowMin: 10, nearMin: 30,  farMin: 0,   arrive: 15 }
}

function profileFor(name) { return PROFILES[name] || PROFILES.car }

function create(route, opts) {
    opts = opts || {}
    if (!route.cum) route.cum = Geo.cumulative(route.points)
    if (route.length === undefined) route.length = route.cum[route.cum.length - 1]
    return {
        route: route,
        p: profileFor(opts.profile || route.profile),
        lastIndex: 0,          // segment the previous fix snapped to
        along: 0,              // metres travelled along the route
        offCount: 0,
        offRoute: false,
        arrived: false,
        announced: {},         // "<maneuverIdx>:<stage>" -> true
        next: firstManeuverAfter(route, 0)
    }
}

function firstManeuverAfter(route, along) {
    var ms = route.maneuvers || []
    for (var i = 0; i < ms.length; i++) {
        // A maneuver a couple of metres behind us has just been passed.
        if (ms[i].along > along + 3 || (i === ms.length - 1 && ms[i].along >= along))
            return i
    }
    return ms.length - 1
}

/*
 * Remaining time, from the router's own per-maneuver durations where present
 * (they know about road classes and turn costs), else pro rata.
 */
function remainingTime(route, along) {
    var ms = route.maneuvers || []
    if (!route.length) return 0
    var haveDur = ms.length > 0 && ms[0].duration !== undefined
    if (!haveDur) return route.duration * Math.max(0, route.length - along) / route.length
    var t = 0
    for (var i = 0; i < ms.length; i++) {
        var start = ms[i].along
        var end = i + 1 < ms.length ? ms[i + 1].along : route.length
        if (end <= along) continue
        var len = end - start
        var frac = len > 0 ? (end - Math.max(start, along)) / len : 0
        t += (ms[i].duration || 0) * Math.min(1, frac)
    }
    return t
}

function update(nav, fix) {
    var events = []
    var route = nav.route
    var p = nav.p
    var pos = { lat: fix.lat, lon: fix.lon }

    if (nav.arrived)
        return { events: events, snapshot: snapshot(nav, fix, null) }

    // Snap within a window around the last match first: on a route that
    // passes the same junction twice (an out-and-back, a cloverleaf) a global
    // search jumps to the other pass. Only if that fails, search everywhere.
    var n = route.points.length
    var snap = Geo.nearestOnLine(pos, route.points, route.cum,
                                 Math.max(0, nav.lastIndex - 2),
                                 Math.min(n - 2, nav.lastIndex + 40))
    var tolerance = Math.max(p.offRoute, (fix.accuracy || 0) * 1.5)
    if (!snap || snap.distance > tolerance) {
        var global = Geo.nearestOnLine(pos, route.points, route.cum)
        // Accept a global match only ahead of us; jumping backwards along the
        // route is how a doubled-back route would otherwise regress progress.
        if (global && global.distance <= tolerance && global.along >= nav.along - 50) snap = global
    }

    if (!snap || snap.distance > tolerance) {
        nav.offCount++
        if (nav.offCount >= p.offFixes && !nav.offRoute) {
            nav.offRoute = true
            events.push({ kind: "offroute", distance: snap ? snap.distance : -1 })
        }
        return { events: events, snapshot: snapshot(nav, fix, snap) }
    }

    nav.offCount = 0
    nav.offRoute = false
    nav.lastIndex = snap.index
    // Progress never goes backwards on a jittery fix; a real U-turn shows up
    // as off-route instead and gets a new route.
    if (snap.along > nav.along) nav.along = snap.along

    var remaining = route.length - nav.along
    var toDest = Geo.distance(pos, route.points[n - 1])
    if (remaining <= p.arrive || (toDest <= p.arrive && remaining < 4 * p.arrive)) {
        nav.arrived = true
        events.push({ kind: "arrived" })
        return { events: events, snapshot: snapshot(nav, fix, snap) }
    }

    nav.next = firstManeuverAfter(route, nav.along)
    var m = route.maneuvers[nav.next]
    if (m) {
        var dist = m.along - nav.along
        var speed = Math.max(p.minSpeed, fix.speed > 0 ? fix.speed : 0)
        var nowD = Math.max(p.nowMin, speed * p.nowTime)
        var nearD = Math.max(p.nearMin, speed * p.nearTime)
        var farD = p.farTime > 0 ? Math.max(p.farMin, speed * p.farTime) : 0
        // How long the stretch leading to this maneuver is: a prompt for
        // the next turn is pointless if it would be given before the
        // previous turn was even made.
        var prevAlong = nav.next > 0 ? route.maneuvers[nav.next - 1].along : 0
        var legLen = m.along - prevAlong

        var stage = null
        if (dist <= nowD) stage = "now"
        else if (dist <= nearD && legLen > nowD * 2) stage = "near"
        else if (farD > 0 && dist <= farD && dist > nearD * 1.5 && legLen > nearD * 2) stage = "far"

        if (stage) {
            var key = nav.next + ":" + stage
            // "now" supersedes the others, "near" supersedes "far": never
            // announce a stage after a closer one for the same maneuver.
            var closer = stage === "far" ? [ "near", "now" ] : (stage === "near" ? [ "now" ] : [])
            var skip = false
            for (var c = 0; c < closer.length; c++)
                if (nav.announced[nav.next + ":" + closer[c]]) skip = true
            if (!nav.announced[key] && !skip) {
                nav.announced[key] = true
                events.push({ kind: "announce", stage: stage, maneuver: m, index: nav.next,
                              distance: dist })
            }
        }
    }
    return { events: events, snapshot: snapshot(nav, fix, snap) }
}

function snapshot(nav, fix, snap) {
    var route = nav.route
    var m = route.maneuvers[nav.next] || null
    var after = route.maneuvers[nav.next + 1] || null
    var remaining = Math.max(0, route.length - nav.along)
    return {
        along: nav.along,
        remainingDistance: nav.arrived ? 0 : remaining,
        remainingTime: nav.arrived ? 0 : remainingTime(route, nav.along),
        maneuverIndex: nav.next,
        maneuver: m,
        distanceToManeuver: m ? Math.max(0, m.along - nav.along) : 0,
        // "Then turn left" when the following maneuver comes quickly.
        thenManeuver: (m && after && after.along - m.along < 150) ? after : null,
        snapped: snap && !nav.offRoute ? snap.point : null,
        // Direction of travel along the route: the map rotates to this when
        // the GPS heading is unreliable (standing still at a light).
        routeBearing: snap ? Geo.bearing(route.points[snap.index], route.points[snap.index + 1] || route.points[snap.index]) : (fix.heading || 0),
        offRoute: nav.offRoute,
        arrived: nav.arrived
    }
}

/*
 * The text to speak for an announcement. Routers that provide verbal
 * instructions (Valhalla) are used as-is; otherwise the instruction is
 * prefixed with the distance.
 */
function spokenText(ev, fmtDistance) {
    var m = ev.maneuver
    if (!m) return ""
    if (ev.stage === "now")
        return m.verbalPre || m.instruction || ""
    var pre = m.verbalAlert || m.instruction || ""
    return qsTr("In %1, %2").arg(fmtDistance(ev.distance)).arg(lowerFirst(pre))
}

function lowerFirst(s) {
    s = String(s || "")
    return s.length ? s.charAt(0).toLowerCase() + s.substring(1) : s
}
