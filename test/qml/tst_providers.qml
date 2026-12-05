/*
 * Provider conformance: every geocoder and router registered in
 * qml/api/Providers.js, driven over real HTTP against test/mock_server.py,
 * must return the normalised shapes in qml/api/Providers.md. Then
 * module-specific checks on what was actually sent (read back from the
 * mock's /__calls).
 *
 *   qml -platform offscreen test/qml/tst_providers.qml
 */
import QtQuick 2.6

import "../../harbour-sailmaps/qml/api/Http.js" as Http
import "../../harbour-sailmaps/qml/api/Providers.js" as Providers
import "../../harbour-sailmaps/qml/js/Geo.js" as Geo
import "../../harbour-sailmaps/qml/js/Navigator.js" as Navigator
import "../../harbour-sailmaps/qml/api/CoMaps.js" as CoMaps
import "../comaps/fixture-route-car.js" as Fixture

Item {
    id: root
    property string base: "http://127.0.0.1:" + (Qt.application.arguments.length > 0 ? 8421 : 8421)
    property int passed: 0
    property int failed: 0
    property var steps: []
    property int stepIndex: -1

    // The CoMaps module talks to the C++ engine; this stands in for it.
    FakeCoMaps { id: fakeComaps; base: root.base }
    readonly property var extra: ({ engine: fakeComaps })

    function ok(name, cond, detail) {
        if (cond) { passed++; console.log("  PASS  " + name) }
        else { failed++; console.log("  FAIL  " + name + (detail ? "  -- " + detail : "")) }
    }
    function eq(name, a, b) { ok(name, a === b, "got " + JSON.stringify(a) + ", expected " + JSON.stringify(b)) }

    Component { id: timerComp; Timer { repeat: false } }
    function makeTimer(ms, cb) {
        var t = timerComp.createObject(root, { interval: ms })
        t.triggered.connect(cb)
        t.start()
        return t
    }

    // --- sequential async runner ---------------------------------------
    function next() {
        stepIndex++
        if (stepIndex >= steps.length) {
            console.log("  " + passed + " passed, " + failed + " failed")
            Qt.exit(failed)
            return
        }
        try { steps[stepIndex]() } catch (e) { ok("exception in step " + stepIndex, false, e + "\n" + e.stack); next() }
    }
    function fetchCalls(cb) {
        var x = new XMLHttpRequest()
        x.onreadystatechange = function () {
            if (x.readyState === XMLHttpRequest.DONE) cb(JSON.parse(x.responseText))
        }
        x.open("GET", base + "/__calls"); x.send()
    }
    function reset(cb) {
        var x = new XMLHttpRequest()
        x.onreadystatechange = function () { if (x.readyState === XMLHttpRequest.DONE) cb() }
        x.open("GET", base + "/__reset"); x.send()
    }

    function checkPlace(tag, p) {
        ok(tag + " id is a string", typeof p.id === "string" && p.id.length > 0, JSON.stringify(p.id))
        ok(tag + " name non-empty", typeof p.name === "string" && p.name.length > 0, JSON.stringify(p))
        ok(tag + " label is a string", typeof p.label === "string")
        ok(tag + " label does not repeat the name", p.label.indexOf(p.name + ",") !== 0 && p.label !== p.name, p.label)
        ok(tag + " lat/lon are numbers", typeof p.lat === "number" && typeof p.lon === "number" && !isNaN(p.lat + p.lon))
        ok(tag + " bounds null or ordered", p.bounds === null ||
           (p.bounds.south <= p.bounds.north && p.bounds.west <= p.bounds.east), JSON.stringify(p.bounds))
        ok(tag + " category is a string", typeof p.category === "string")
        ok(tag + " address object", typeof p.address === "object" && p.address !== null)
    }

    function checkRoute(tag, r) {
        var err = Providers.finishRoute(r)
        eq(tag + " satisfies the route contract", err, "")
        ok(tag + " length ~1300 m", Math.abs(r.length - 1300) < 15, "length=" + r.length)
        ok(tag + " duration > 0", r.duration > 0)
        ok(tag + " bounds", r.bounds && r.bounds.north > r.bounds.south)
        var types = r.maneuvers.map(function (m) { return m.type })
        ok(tag + " maneuvers depart,right,left,arrive", types.join(",") === "depart,right,left,arrive", types.join(","))
        var right = r.maneuvers[1]
        ok(tag + " right turn ~600 m along", Math.abs(right.along - 600) < 2, "along=" + right.along)
        ok(tag + " right turn has instruction", /right/i.test(right.instruction), right.instruction)
        ok(tag + " street names", right.street === "Itäkatu" && r.maneuvers[2].street === "Pohjoiskatu",
           right.street + "/" + r.maneuvers[2].street)
        // The route must actually work for navigation, not only parse.
        var nav = Navigator.create(r, { profile: "car" })
        var p = Geo.pointAlong(r.points, r.cum, 590)
        var u = Navigator.update(nav, { lat: p.lat, lon: p.lon, speed: 10, accuracy: 5 })
        ok(tag + " navigable: announces the right turn", u.events.length === 1 && u.events[0].index === 1,
           JSON.stringify(u.events.map(function (e) { return e.kind + e.stage })))
    }

    Component.onCompleted: {
        Http.installTimerFactory(makeTimer)
        var near = { lat: 60.17, lon: 24.94 }
        var start = { lat: 60.1600, lon: 24.9300 }, end = { lat: 60.1700, lon: 24.9400 }

        console.log("== geocoder conformance ==")
        Object.keys(Providers.GEOCODERS).forEach(function (id) {
            var cfg = Providers.config(Providers.GEOCODERS, id, base + "/" + id, extra)
            var mod = Providers.geocoder(id)
            steps.push(function () {
                mod.search(cfg, "helsinki", { near: near, limit: 5, lang: "fi" }, function (places) {
                    ok(id + " search returns places", places.length > 0, places.length)
                    for (var i = 0; i < places.length; i++) checkPlace(id + " search[" + i + "]", places[i])
                    places.forEach(function (p) { eq(id + " source", p.source, id) })
                    next()
                }, function (e) { ok(id + " search", false, JSON.stringify(e)); next() })
            })
            steps.push(function () {
                mod.reverse(cfg, 60.1699, 24.9384, { lang: "en" }, function (p) {
                    if (cfg.reverse === false) {
                        eq(id + " declares no reverse geocoding and answers null", p, null)
                        next(); return
                    }
                    ok(id + " reverse returns a place", !!p)
                    if (p) checkPlace(id + " reverse", p)
                    next()
                }, function (e) { ok(id + " reverse", false, JSON.stringify(e)); next() })
            })
        })

        steps.push(function () { reset(next) })
        steps.push(function () {
            // Specifics: Photon drops unsupported languages instead of
            // failing; Nominatim biases with a viewbox.
            var cfg = Providers.config(Providers.GEOCODERS, "photon", base + "/photon")
            Providers.geocoder("photon").search(cfg, "café", { lang: "fi_FI", near: near }, function (places) {
                eq("photon: unsupported lang still answers", places.length, 1)
                var cafe = places[0]
                eq("photon: id from osm type/id", cafe.id, "osm:N1234567")
                eq("photon: category", cafe.category, "amenity/cafe")
                eq("photon: label has street + city", cafe.label, "Mannerheimintie 5, Helsinki, Finland")
                eq("photon: countrycode upper-cased", cafe.address.countrycode, "FI")
                fetchCalls(function (calls) {
                    var c = calls[calls.length - 1]
                    ok("photon: lang not sent for fi", c.query.lang === undefined, JSON.stringify(c.query))
                    ok("photon: location bias sent", c.query.lat && c.query.lat[0] === "60.17000")
                    next()
                })
            }, function (e) { ok("photon search", false, JSON.stringify(e)); next() })
        })
        steps.push(function () {
            var cfg = Providers.config(Providers.GEOCODERS, "photon", base + "/photon")
            Providers.geocoder("photon").search(cfg, "senaatintori", {}, function (places) {
                var b = places[0].bounds
                ok("photon: extent [minLon,maxLat,maxLon,minLat] decoded",
                   b && b.west === 24.9515 && b.north === 60.17 && b.east === 24.9535 && b.south === 60.169,
                   JSON.stringify(b))
                next()
            }, function (e) { ok("photon extent", false, JSON.stringify(e)); next() })
        })
        steps.push(function () {
            var cfg = Providers.config(Providers.GEOCODERS, "nominatim", base + "/nominatim")
            Providers.geocoder("nominatim").search(cfg, "helsinki", { near: near }, function (places) {
                eq("nominatim: name for a nameless address falls back to street", places[1].name, "Mannerheimintie 5")
                eq("nominatim: town counts as city", places[1].address.city, "Helsinki")
                ok("nominatim: boundingbox strings parsed", places[0].bounds.south === 59.9224887)
                fetchCalls(function (calls) {
                    var q = calls[calls.length - 1].query
                    eq("nominatim: jsonv2", q.format[0], "jsonv2")
                    ok("nominatim: viewbox bias", q.viewbox && q.viewbox[0] === "24.4400,60.6700,25.4400,59.6700",
                       JSON.stringify(q.viewbox))
                    next()
                })
            }, function (e) { ok("nominatim specifics", false, JSON.stringify(e)); next() })
        })
        steps.push(function () {
            var cfg = Providers.config(Providers.GEOCODERS, "osmscout", base + "/osmscout")
            Providers.geocoder("osmscout").search(cfg, "tartu mnt", { near: near }, function (places) {
                eq("osmscout: address title not repeated in label", places[0].label,
                   "Kesklinna linnaosa, Tallinn, Harju maakond, Eesti")
                eq("osmscout: type becomes a category", places[1].category, "place/bigcity")
                fetchCalls(function (calls) {
                    var q = calls[calls.length - 1].query
                    ok("osmscout: bias sent as lat/lng", q.lng && q.lng[0] === "24.94000" && !q.lon,
                       JSON.stringify(q))
                    next()
                })
            }, function (e) { ok("osmscout search", false, JSON.stringify(e)); next() })
        })
        steps.push(function () {
            var cfg = Providers.config(Providers.GEOCODERS, "nominatim", base + "/nominatim")
            Providers.geocoder("nominatim").reverse(cfg, 0, 0, {}, function (p) {
                eq("nominatim: reverse in the sea is null, not an error", p, null)
                next()
            }, function (e) { ok("nominatim reverse null", false, JSON.stringify(e)); next() })
        })

        console.log("== router conformance ==")
        Object.keys(Providers.ROUTERS).forEach(function (id) {
            var cfg = Providers.config(Providers.ROUTERS, id, base + "/" + id, extra)
            if (id === "osrm") cfg.paths = { car: "/routed-car", bicycle: "/routed-bike", foot: "/routed-foot" }
            var mod = Providers.router(id)
            steps.push(function () {
                mod.route(cfg, [start, end], { profile: "car", lang: "en-US" }, function (r) {
                    checkRoute(id, r)
                    next()
                }, function (e) { ok(id + " route", false, JSON.stringify(e)); next() })
            })
            steps.push(function () {
                mod.route(cfg, [{ lat: 0, lon: 0 }, end], { profile: "car" }, function (r) {
                    ok(id + " impossible route fails", false); next()
                }, function (e) {
                    ok(id + " error carries the router's message",
                       /No path|Impossible route|No route found/.test(e.message), e.message)
                    next()
                })
            })
        })

        steps.push(function () { reset(next) })
        steps.push(function () {
            // Valhalla: request body, three waypoints -> two legs joined.
            var cfg = Providers.config(Providers.ROUTERS, "valhalla", base + "/valhalla")
            Providers.router("valhalla").route(cfg,
                [{ lat: 60.16, lon: 24.93, heading: 12.4 }, end, { lat: 60.18, lon: 24.95 }],
                { profile: "bicycle", lang: "fi-FI", avoid: { ferries: true } }, function (r) {
                eq("valhalla: two legs joined without the duplicate joint", r.points.length, 27 + 26)
                eq("valhalla: finishRoute ok on a multi-leg trip", Providers.finishRoute(r), "")
                var types = r.maneuvers.map(function (m) { return m.type })
                eq("valhalla: via point becomes a waypoint maneuver",
                   types.join(","), "depart,right,left,waypoint,continue,right,left,arrive")
                eq("valhalla: second leg indices offset", r.maneuvers[5].index, 26 + 12)
                fetchCalls(function (calls) {
                    var b = calls[calls.length - 1].body
                    eq("valhalla: costing for bicycle", b.costing, "bicycle")
                    eq("valhalla: language passed", b.directions_options.language, "fi-FI")
                    eq("valhalla: heading rounded", b.locations[0].heading, 12)
                    eq("valhalla: via is a through location", b.locations[1].type, "through")
                    ok("valhalla: avoid ferries", b.costing_options.bicycle.use_ferry === 0)
                    next()
                })
            }, function (e) { ok("valhalla multi-leg", false, JSON.stringify(e)); next() })
        })
        steps.push(function () {
            var cfg = Providers.config(Providers.ROUTERS, "valhalla", base + "/valhalla")
            Providers.router("valhalla").route(cfg, [start, end], { units: "imperial" }, function (r) {
                ok("valhalla: miles converted to metres", Math.abs(r.length - 1300) < 15, r.length)
                next()
            }, function (e) { ok("valhalla miles", false, JSON.stringify(e)); next() })
        })
        steps.push(function () { reset(next) })
        steps.push(function () {
            var cfg = Providers.config(Providers.ROUTERS, "osrm", base + "/osrm")
            cfg.paths = { car: "/routed-car", bicycle: "/routed-bike", foot: "/routed-foot" }
            Providers.router("osrm").route(cfg, [{ lat: 60.16, lon: 24.93, heading: 90 }, end],
                                           { profile: "foot", avoid: { tolls: true } }, function (r) {
                ok("osrm: notification steps dropped", r.maneuvers.length === 4)
                eq("osrm: ref used when name is empty", r.maneuvers[2].street, "Pohjoiskatu")
                fetchCalls(function (calls) {
                    var c = calls[calls.length - 1]
                    eq("osrm: per-profile path", c.path.indexOf("/osrm/routed-foot/route/v1/foot/"), 0)
                    eq("osrm: polyline6 requested", c.query.geometries[0], "polyline6")
                    eq("osrm: bearing for the first waypoint only", c.query.bearings[0], "90,45;")
                    ok("osrm: exclude only for car", c.query.exclude === undefined)
                    next()
                })
            }, function (e) { ok("osrm specifics", false, JSON.stringify(e)); next() })
        })
        steps.push(function () {
            var cfg = Providers.config(Providers.ROUTERS, "osmscout", base + "/osmscout")
            Providers.router("osmscout").route(cfg, [start, end], { profile: "foot" }, function (r) {
                fetchCalls(function (calls) {
                    var c = calls[calls.length - 1]
                    eq("osmscout routing: GET with ?json=", c.method + " " + c.path, "GET /osmscout/v2/route")
                    eq("osmscout routing: Valhalla request inside", JSON.parse(c.query.json[0]).costing, "pedestrian")
                    next()
                })
            }, function (e) { ok("osmscout route", false, JSON.stringify(e)); next() })
        })
        console.log("== CoMaps module ==")
        steps.push(function () {
            // The real engine's route (test/comaps/), through the module.
            var r = CoMaps.normaliseRoute(JSON.parse(JSON.stringify(Fixture.ROUTE)), "car")
            eq("comaps: real route satisfies the contract", Providers.finishRoute(r), "")
            ok("comaps: real route length", Math.abs(r.length - 4544) < 5, r.length)
            eq("comaps: depart gets a sentence", r.maneuvers[0].instruction, "Head out")
            ok("comaps: CoMaps' own sentences kept", /^Turn left onto /.test(r.maneuvers[1].instruction),
               r.maneuvers[1].instruction)
            var sum = 0
            r.maneuvers.forEach(function (m) { sum += m.length })
            ok("comaps: maneuver lengths add up to the route", Math.abs(sum - r.length) < 5, sum)
            var dsum = 0
            r.maneuvers.forEach(function (m) { dsum += m.duration })
            ok("comaps: maneuver durations add up", Math.abs(dsum - r.duration) < 2, dsum)
            var nav = Navigator.create(r, { profile: "car" })
            var m1 = r.maneuvers[1]
            var p = Geo.pointAlong(r.points, r.cum, m1.along - 15)
            var u = Navigator.update(nav, { lat: p.lat, lon: p.lon, speed: 10, accuracy: 5 })
            ok("comaps: real route is navigable", u.events.length === 1 && u.events[0].index === 1,
               JSON.stringify(u.events.map(function (e) { return e.kind + e.stage + e.index })))
            next()
        })
        steps.push(function () {
            var cfg = Providers.config(Providers.ROUTERS, "comaps", "", extra)
            CoMaps.route(cfg, [{ lat: 60.16, lon: 24.93, heading: 87 }, end], { profile: "foot", lang: "fi-FI" }, function (r) {
                var o = fakeComaps.lastOpts
                eq("comaps: language as CoMaps names it", o.opts.lang, "fi")
                eq("comaps: profile passed", o.opts.profile, "foot")
                eq("comaps: heading passed", o.waypoints[0].heading, 87)
                ok("comaps: no heading key on the destination", o.waypoints[1].heading === undefined)
                next()
            }, function (e) { ok("comaps route options", false, JSON.stringify(e)); next() })
        })
        steps.push(function () {
            var cfg = Providers.config(Providers.ROUTERS, "comaps", "", extra)
            var fired = false
            var h = CoMaps.route(cfg, [start, end], { profile: "car" }, function () { fired = true },
                                 function () { fired = true })
            h.cancel()
            makeTimer(300, function () { ok("comaps: cancelled route calls neither callback", !fired); next() })
        })
        steps.push(function () {
            var cfg = Providers.config(Providers.ROUTERS, "comaps", "", { engine: null })
            CoMaps.route(cfg, [start, end], {}, function () { ok("comaps without engine fails", false); next() },
                         function (e) { ok("comaps without engine fails with a message", e.message.length > 0, e.message); next() })
        })
        steps.push(function () {
            eq("registry: comaps hidden without the engine",
               Providers.ids(Providers.ROUTERS, []).indexOf("comaps"), -1)
            ok("registry: comaps offered with it", Providers.ids(Providers.ROUTERS, ["comaps"]).indexOf("comaps") !== -1)
            eq("registry: a saved comaps choice falls back", Providers.effective(Providers.ROUTERS, "comaps", [], "valhalla"), "valhalla")
            eq("registry: comaps is local", Providers.isLocal(Providers.ROUTERS, "comaps"), true)
            next()
        })
        steps.push(function () {
            var h = Http.request({ base: base, path: "/slow", timeout: 300 }, function () {
                ok("timeout fires", false); next()
            }, function (e) { eq("timeout reported", e.message, "Timed out"); next() })
        })
        steps.push(function () {
            var fired = false
            var h = Http.request({ base: base, path: "/slow", timeout: 3000 }, function () { fired = true },
                                 function () { fired = true })
            h.cancel()
            makeTimer(200, function () { ok("cancelled request calls neither callback", !fired); next() })
        })
        next()
    }
}
