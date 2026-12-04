/*
 * Unit tests for qml/js/Geo.js, Polyline.js and Navigator.js, executed in a
 * real Qt QML JavaScript engine (the same engine family the phone runs).
 *
 *   qml -platform offscreen test/qml/tst_geo.qml
 *
 * Exit code is the number of failures.
 */
import QtQuick 2.6

import "../../harbour-sailmaps/qml/js/Geo.js" as Geo
import "../../harbour-sailmaps/qml/js/Polyline.js" as Polyline
import "../../harbour-sailmaps/qml/js/Navigator.js" as Navigator

Item {
    id: root
    property int passed: 0
    property int failed: 0

    function ok(name, cond, detail) {
        if (cond) { passed++; console.log("  PASS  " + name) }
        else { failed++; console.log("  FAIL  " + name + (detail ? "  -- " + detail : "")) }
    }
    function near(name, actual, expected, tol) {
        ok(name, Math.abs(actual - expected) <= tol,
           "got " + actual + ", expected " + expected + " ± " + tol)
    }
    function eq(name, actual, expected) {
        ok(name, actual === expected, "got " + JSON.stringify(actual) + ", expected " + JSON.stringify(expected))
    }

    function testProjection() {
        // Known slippy-map tiles (checked against tile.openstreetmap.org URLs):
        // Helsinki Senate Square at z=15 is tile 18655/9484 (reference: the
        // standard slippy-map formula evaluated independently in Python).
        var t = Geo.tileFor(60.1695, 24.9525, 15)
        eq("tileFor Helsinki z15 x", t.x, 18655)
        eq("tileFor Helsinki z15 y", t.y, 9484)
        var t0 = Geo.tileFor(0, 0, 1)
        ok("tileFor (0,0) z1 is 1/1", t0.x === 1 && t0.y === 1)
        var p = Geo.project(51.5074, -0.1278, 12, 256)
        var back = Geo.unproject(p.x, p.y, 12, 256)
        near("project/unproject round trip lat", back.lat, 51.5074, 1e-9)
        near("project/unproject round trip lon", back.lon, -0.1278, 1e-9)
        var e = Geo.project(0, 180, 0, 256)
        near("antimeridian at world edge", e.x, 256, 1e-9)
        near("equator at world middle", e.y, 128, 1e-9)
        near("clamped at Mercator limit", Geo.project(89.9, 0, 0, 256).y, 0, 1e-6)
        eq("wrapLon 190 -> -170", Geo.wrapLon(190), -170)
        // Equator, z0, 256 px: 2*pi*6378137/256 = 156543.03 m/px
        near("metersPerPixel equator z0", Geo.metersPerPixel(0, 0, 256), 156543.03, 0.01)
        near("metersPerPixel 60N is half", Geo.metersPerPixel(60, 10, 256),
             Geo.metersPerPixel(0, 10, 256) / 2, 1e-6)
        var z = Geo.zoomToFit({ south: 60.15, west: 24.90, north: 60.20, east: 25.00 },
                              540, 1200, 20, 256, 0, 19)
        ok("zoomToFit Helsinki between 12 and 14", z > 12 && z < 14, "z=" + z)
    }

    function testDistances() {
        // Helsinki -> Tallinn, ~80.5 km great circle
        var hel = { lat: 60.1699, lon: 24.9384 }, tll = { lat: 59.4370, lon: 24.7536 }
        near("distance Helsinki-Tallinn", Geo.distance(hel, tll), 82100, 800)
        near("1 degree of latitude", Geo.distance({ lat: 0, lon: 0 }, { lat: 1, lon: 0 }), 111195, 5)
        near("bearing due east at equator", Geo.bearing({ lat: 0, lon: 0 }, { lat: 0, lon: 1 }), 90, 1e-9)
        near("bearing due south", Geo.bearing({ lat: 1, lon: 0 }, { lat: 0, lon: 0 }), 180, 1e-9)
        eq("angleDiff 350 -> 10", Geo.angleDiff(350, 10), 20)
        eq("angleDiff 10 -> 350", Geo.angleDiff(10, 350), -20)
        var d = Geo.destination(hel, 45, 1000)
        near("destination round trip distance", Geo.distance(hel, d), 1000, 0.01)
        near("destination round trip bearing", Geo.bearing(hel, d), 45, 0.01)

        var a = { lat: 60.0, lon: 25.0 }, b = { lat: 60.0, lon: 25.01 }
        var mid = { lat: 60.0001, lon: 25.005 }
        var r = Geo.projectOnSegment(mid, a, b)
        near("projectOnSegment t", r.t, 0.5, 0.01)
        near("projectOnSegment distance ~11 m", r.distance, 11.1, 0.3)
        var before = Geo.projectOnSegment({ lat: 60, lon: 24.99 }, a, b)
        eq("projectOnSegment clamps to start", before.t, 0)

        var line = [a, b, { lat: 60.01, lon: 25.01 }]
        var cum = Geo.cumulative(line)
        var n = Geo.nearestOnLine({ lat: 60.005, lon: 25.0101 }, line, cum)
        eq("nearestOnLine picks second segment", n.index, 1)
        near("nearestOnLine along", n.along, cum[1] + Geo.distance(b, { lat: 60.005, lon: 25.01 }), 1)
        var pa = Geo.pointAlong(line, cum, cum[1] + 100)
        near("pointAlong second segment", Geo.distance(b, pa), 100, 0.5)
        var simple = Geo.simplify([a, { lat: 60.0, lon: 25.005 }, b], 1)
        eq("simplify drops a collinear vertex", simple.length, 2)
        eq("simplify keeps a corner", Geo.simplify(line, 1).length, 3)
    }

    function testParsing() {
        var g = Geo.parseGeoUri("geo:60.17,24.94?z=15")
        ok("geo: basic", g && g.lat === 60.17 && g.lon === 24.94 && g.zoom === 15)
        g = Geo.parseGeoUri("geo:37.786971,-122.399677;u=35")
        ok("geo: with uncertainty", g && g.lat === 37.786971 && g.lon === -122.399677)
        g = Geo.parseGeoUri("geo:0,0?q=60.1699,24.9384(Rautatientori)")
        ok("geo: q with label", g && g.lat === 60.1699 && g.label === "Rautatientori")
        g = Geo.parseGeoUri("geo:0,0?q=Mannerheimintie+1%2C+Helsinki")
        ok("geo: q query", g && g.query === "Mannerheimintie 1, Helsinki" && g.lat === undefined)
        eq("geo: rejects junk", Geo.parseGeoUri("http://x"), null)
        eq("geo: rejects out of range", Geo.parseGeoUri("geo:95,10"), null)

        var c = Geo.parseCoordinates("60.1699, 24.9384")
        ok("coords decimal", c && c.lat === 60.1699 && c.lon === 24.9384)
        c = Geo.parseCoordinates("-33.8688 151.2093")
        ok("coords space separated, negative", c && c.lat === -33.8688 && c.lon === 151.2093)
        c = Geo.parseCoordinates("60°10'12\"N 24°56'24\"E")
        ok("coords DMS", c && Math.abs(c.lat - 60.17) < 1e-6 && Math.abs(c.lon - 24.94) < 1e-6)
        c = Geo.parseCoordinates("N 40.7128 W 74.0060")
        ok("coords hemisphere letters", c && c.lat === 40.7128 && c.lon === -74.006)
        eq("coords rejects a street", Geo.parseCoordinates("Mannerheimintie 1"), null)
        eq("coords rejects out of range", Geo.parseCoordinates("120, 10"), null)
    }

    function testFormatting() {
        eq("fmt 7 m", Geo.formatDistance(7, "metric"), "10 m")
        eq("fmt 340 m", Geo.formatDistance(340, "metric"), "350 m")
        eq("fmt 990 m", Geo.formatDistance(990, "metric"), "1 km")
        eq("fmt 1234 m", Geo.formatDistance(1234, "metric"), "1.2 km")
        eq("fmt 23.6 km", Geo.formatDistance(23600, "metric"), "24 km")
        eq("fmt imperial 100 m", Geo.formatDistance(100, "imperial"), "350 ft")
        eq("fmt imperial 5 km", Geo.formatDistance(5000, "imperial"), "3.1 mi")
        eq("duration 45 s", Geo.formatDuration(45), "45 s")
        eq("duration 12 min", Geo.formatDuration(725), "12 min")
        eq("duration 1 h 05", Geo.formatDuration(3900), "1 h 05 min")
        eq("speed km/h", Geo.formatSpeed(10, "metric"), "36 km/h")
        eq("compass 44", Geo.compassPoint(44), "NE")
        eq("compass 359", Geo.compassPoint(359), "N")
    }

    function testPolyline() {
        // The reference example from Google's polyline documentation.
        var pts = Polyline.decode("_p~iF~ps|U_ulLnnqC_mqNvxq`@", 5)
        eq("decode count", pts.length, 3)
        near("decode p0 lat", pts[0].lat, 38.5, 1e-9)
        near("decode p0 lon", pts[0].lon, -120.2, 1e-9)
        near("decode p2 lat", pts[2].lat, 43.252, 1e-9)
        near("decode p2 lon", pts[2].lon, -126.453, 1e-9)
        eq("encode reference", Polyline.encode(pts, 5), "_p~iF~ps|U_ulLnnqC_mqNvxq`@")
        var p6 = [{ lat: 60.169857, lon: 24.938379 }, { lat: 60.170123, lon: 24.941001 },
                  { lat: -33.868820, lon: 151.209296 }]
        var back = Polyline.decode(Polyline.encode(p6, 6), 6)
        ok("precision 6 round trip", back.length === 3 && Math.abs(back[2].lon - 151.209296) < 1e-9
           && Math.abs(back[1].lat - 60.170123) < 1e-9)
        // Decoding a precision-6 string as precision 5 puts it 10x off; this
        // is the silent failure the comment in Polyline.js warns about.
        var wrong = Polyline.decode(Polyline.encode(p6, 6), 5)
        ok("wrong precision is detectably wrong", Math.abs(wrong[0].lat - 601.69857) < 1e-6)
        eq("decode empty", Polyline.decode("", 6).length, 0)
    }

    /*
     * A synthetic L-shaped trip in Helsinki: 600 m north, turn right, 400 m
     * east, turn left, 300 m north, arrive. Vertices every ~50 m so snapping
     * has realistic segments.
     */
    function makeRoute() {
        var pts = [], start = { lat: 60.1600, lon: 24.9300 }
        var p = start, i
        pts.push(p)
        for (i = 0; i < 12; i++) { p = Geo.destination(p, 0, 50); pts.push(p) }
        var c1 = pts.length - 1
        for (i = 0; i < 8; i++) { p = Geo.destination(p, 90, 50); pts.push(p) }
        var c2 = pts.length - 1
        for (i = 0; i < 6; i++) { p = Geo.destination(p, 0, 50); pts.push(p) }
        var cum = Geo.cumulative(pts)
        var ms = [
            { type: "depart", instruction: "Head north on Testikatu", index: 0, along: 0, duration: 60 },
            { type: "right", instruction: "Turn right onto Itäkatu", verbalAlert: "Turn right onto Itäkatu",
              verbalPre: "Turn right onto Itäkatu", index: c1, along: cum[c1], duration: 40 },
            { type: "left", instruction: "Turn left onto Pohjoiskatu", verbalPre: "Turn left onto Pohjoiskatu",
              index: c2, along: cum[c2], duration: 30 },
            { type: "arrive", instruction: "You have arrived", verbalPre: "You have arrived at your destination",
              index: pts.length - 1, along: cum[pts.length - 1], duration: 0 }
        ]
        return { profile: "car", points: pts, cum: cum, length: cum[pts.length - 1],
                 duration: 130, maneuvers: ms }
    }

    function drive(nav, route, fromAlong, toAlong, step, speed, offset) {
        var events = [], last = null
        for (var a = fromAlong; a <= toAlong; a += step) {
            var p = Geo.pointAlong(route.points, route.cum, a)
            if (offset) p = Geo.destination(p, offset.bearing, offset.meters)
            var r = Navigator.update(nav, { lat: p.lat, lon: p.lon, speed: speed, accuracy: 5 })
            for (var i = 0; i < r.events.length; i++) events.push(r.events[i])
            last = r.snapshot
        }
        return { events: events, last: last }
    }

    function testNavigator() {
        var route = makeRoute()
        near("route length 1300 m", route.length, 1300, 1)
        var nav = Navigator.create(route, { profile: "car" })

        var r = drive(nav, route, 0, 200, 10, 10)
        eq("first snapshot targets the right turn", r.last.maneuverIndex, 1)
        near("distance to the turn after 200 m", r.last.distanceToManeuver, 400, 1)
        near("remaining distance", r.last.remainingDistance, 1100, 1)
        ok("remaining time from maneuver durations", r.last.remainingTime > 100 && r.last.remainingTime < 130,
           "t=" + r.last.remainingTime)
        near("map follows the route bearing (north)", r.last.routeBearing, 0, 0.5)

        r = drive(nav, route, 210, 640, 10, 10)
        var stages = []
        for (var i = 0; i < r.events.length; i++)
            if (r.events[i].kind === "announce") stages.push(r.events[i].index + ":" + r.events[i].stage)
        // 10 m/s: far = max(700, 600) -> too early for a 600 m leg (needs leg > 2*near),
        // near = max(150, 150) and now = max(30, 50).
        ok("near prompt for the right turn", stages.indexOf("1:near") !== -1, stages.join(","))
        ok("now prompt for the right turn", stages.indexOf("1:now") !== -1, stages.join(","))
        ok("each stage announced once", stages.length === stages.filter(function (s, k) { return stages.indexOf(s) === k }).length)
        eq("past the corner the next maneuver is the left turn", r.last.maneuverIndex, 2)
        near("bearing east after the turn", r.last.routeBearing, 90, 0.5)

        // GPS jitter: one fix 45 m off the line must not trigger a reroute.
        var p = Geo.destination(Geo.pointAlong(route.points, route.cum, 700), 0, 45)
        var j = Navigator.update(nav, { lat: p.lat, lon: p.lon, speed: 10, accuracy: 5 })
        eq("single stray fix is not off-route", j.events.length, 0)
        ok("progress does not jump on the stray fix", j.snapshot.along <= 710)

        // A wrong turn: keep going 100 m south of the line for several fixes.
        var off = drive(nav, route, 720, 760, 10, 10, { bearing: 180, meters: 100 })
        var kinds = off.events.map(function (e) { return e.kind })
        eq("off-route fires exactly once", kinds.filter(function (k) { return k === "offroute" }).length, 1)
        ok("snapshot says off-route", off.last.offRoute)

        // Back on the line: recovers, then arrives.
        var on = drive(nav, route, 770, 1300, 10, 10)
        ok("back on route clears off-route", !on.last.offRoute)
        var arrived = on.events.filter(function (e) { return e.kind === "arrived" })
        eq("arrives once", arrived.length, 1)
        ok("arrived snapshot", on.last.arrived && on.last.remainingDistance === 0)

        // Spoken text: verbal strings from the router, with distance for early stages.
        var txt = Navigator.spokenText({ stage: "near", distance: 150, maneuver: route.maneuvers[1] },
                                       function (m) { return Geo.formatDistance(m, "metric") })
        eq("spoken near prompt", txt, "In 150 m, turn right onto Itäkatu")
        eq("spoken now prompt", Navigator.spokenText({ stage: "now", distance: 20, maneuver: route.maneuvers[2] },
                                                     function () { return "" }), "Turn left onto Pohjoiskatu")

        // A route that passes the same point twice (out and back) must not
        // snap to the return leg while still on the way out.
        var pts = [], q = { lat: 60.2, lon: 25.0 }
        pts.push(q)
        for (var k = 0; k < 10; k++) { q = Geo.destination(q, 90, 50); pts.push(q) }
        for (k = 0; k < 10; k++) { q = Geo.destination(q, 270, 50); pts.push(q) }
        var back = { profile: "foot", points: pts, duration: 800,
                     maneuvers: [{ type: "depart", index: 0, along: 0 },
                                 { type: "uturn", index: 10, along: 500, instruction: "Turn around" },
                                 { type: "arrive", index: 20, along: 1000, instruction: "Arrive" }] }
        var nav2 = Navigator.create(back, { profile: "foot" })
        var r2 = drive(nav2, back, 0, 200, 10, 1.4)
        near("out-and-back: still on the way out", r2.last.along, 200, 1)
        eq("out-and-back: next is the U-turn", r2.last.maneuverIndex, 1)
        ok("out-and-back: not arrived at the start's twin", !r2.last.arrived)
    }

    Component.onCompleted: {
        console.log("== Geo / Polyline / Navigator ==")
        var tests = [testProjection, testDistances, testParsing, testFormatting, testPolyline, testNavigator]
        for (var i = 0; i < tests.length; i++) {
            try { tests[i]() } catch (e) { ok("exception in test " + i, false, e + "\n" + e.stack) }
        }
        console.log("  " + passed + " passed, " + failed + " failed")
        Qt.exit(failed)
    }
}
