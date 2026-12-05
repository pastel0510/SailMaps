/*
 * Backend end to end, through the real C++ network factory (qmlrun), against
 * test/mock_server.py: settings, search, routing, a whole navigation session
 * fed fix by fix (with a wrong turn that must reroute), arrival, and what
 * the servers actually received (User-Agent, request count).
 *
 *   qmlrun test/qml/tst_backend.qml test/silica-stub
 */
import QtQuick 2.6
import "../../harbour-sailmaps/qml/api"
import "../../harbour-sailmaps/qml/api/Db.js" as Db
import "../../harbour-sailmaps/qml/js/Geo.js" as Geo

Item {
    id: root
    property string base: "http://127.0.0.1:8421"
    property int passed: 0
    property int failed: 0
    property var steps: []
    property int stepIndex: -1
    property var prompts: []
    property int arrivals: 0

    function ok(name, cond, detail) {
        if (cond) { passed++; console.log("  PASS  " + name) }
        else { failed++; console.log("  FAIL  " + name + (detail ? "  -- " + detail : "")) }
    }
    function eq(name, a, b) { ok(name, a === b, "got " + JSON.stringify(a) + ", expected " + JSON.stringify(b)) }
    function next() {
        stepIndex++
        if (stepIndex >= steps.length) {
            console.log("  " + passed + " passed, " + failed + " failed")
            Qt.exit(failed)
            return
        }
        try { steps[stepIndex]() } catch (e) { ok("exception in step " + stepIndex, false, e + "\n" + e.stack); next() }
    }
    function get(path, cb) {
        var x = new XMLHttpRequest()
        x.onreadystatechange = function () { if (x.readyState === XMLHttpRequest.DONE) cb(JSON.parse(x.responseText)) }
        x.open("GET", base + path); x.send()
    }
    Component { id: delay; Timer { repeat: false } }
    function after(ms, fn) { var t = delay.createObject(root, { interval: ms }); t.triggered.connect(fn); t.start() }

    Connections {
        target: Backend
        onPrompt: root.prompts.push(text)
        onArrived: root.arrivals++
    }

    // Drive along the current route from `from` to `to` metres.
    function drive(from, to, step, offset) {
        var r = Backend.route
        for (var a = from; a <= to; a += step) {
            var p = Geo.pointAlong(r.points, r.cum, a)
            if (offset) p = Geo.destination(p, offset.bearing, offset.meters)
            Backend.onFix({ lat: p.lat, lon: p.lon, accuracy: 5, speed: 10, heading: 0 })
            if (!Backend.navigating) return
        }
    }

    Component.onCompleted: {
        console.log("== Backend ==")
        // Clean slate, then point every provider at the mock.
        Db.db().transaction(function (tx) {
            tx.executeSql("DELETE FROM prefs WHERE key != 'schemaVersion'")
            tx.executeSql("DELETE FROM bookmarks"); tx.executeSql("DELETE FROM recents")
        })
        Backend.ready
        Backend.setSetting("geocoder", "photon")
        Backend.setSetting("geocoderUrl", base + "/photon")
        Backend.setSetting("router", "valhalla")
        Backend.setSetting("routerUrl", base + "/valhalla")
        eq("settings persist", Db.get("routerUrl"), base + "/valhalla")
        eq("defaults fill the rest", Backend.settings.units, "metric")
        ok("not a Chum build: no voice engine", !Backend.voiceAvailable)

        steps.push(function () { get("/__reset", function () { next() }) })
        steps.push(function () {
            Backend.search("café", { lat: 60.17, lon: 24.94 }, function (places) {
                ok("search through Backend", places.length === 1 && places[0].name === "Café Mock", JSON.stringify(places))
                next()
            }, function (m) { ok("search", false, m); next() })
        })
        steps.push(function () {
            Backend.search("60.1699, 24.9384", null, function (places) {
                ok("typed coordinates answer without a server",
                   places.length === 1 && places[0].lat === 60.1699 && places[0].source === "coordinates")
                next()
            }, function (m) { ok("coord search", false, m); next() })
        })
        steps.push(function () {
            Backend.requestRoute({ lat: 60.17, lon: 24.94 }, {}, function (okRoute) {
                ok("routing without a position waits for one", !okRoute && Backend.routeError.length > 0, Backend.routeError)
                next()
            })
        })
        steps.push(function () {
            Backend.onFix({ lat: 60.1600, lon: 24.9300, accuracy: 8, speed: 0 })
            ok("first fix gives a position", Backend.hasPosition)
            Backend.requestRoute({ lat: 60.1716, lon: 24.9372, name: "Destination" }, {}, function (okRoute) {
                ok("route found", okRoute, Backend.routeError)
                ok("route kept with its destination", !!Backend.route && Backend.destination.name === "Destination")
                ok("route has cumulative distances", Backend.route && Backend.route.cum.length === Backend.route.points.length)
                next()
            })
        })
        steps.push(function () {
            Backend.startNavigation()
            ok("navigating", Backend.navigating)
            // One utterance: the departure and the first announcement joined,
            // never two say() calls where the second cuts off the first.
            eq("departure and first turn prompt spoken together", JSON.stringify(prompts),
               JSON.stringify(["Drive north on Testikatu. In 600 m, turn right onto Itäkatu."]))
            drive(0, 590, 10)
            ok("snapshot follows progress", Backend.snapshot && Math.abs(Backend.snapshot.along - 590) < 2)
            ok("near and now prompts before the right turn",
               prompts.some(function (t) { return /^In 150 m, turn right/.test(t) }) &&
               prompts.some(function (t) { return t === "Turn right onto Itäkatu." }), JSON.stringify(prompts))
            // Wrong turn: 80 m off the line for a while.
            get("/__reset", function () {
                drive(640, 700, 10, { bearing: 180, meters: 80 })
                ok("off-route announced", prompts.indexOf("Recalculating route") !== -1, JSON.stringify(prompts))
                ok("reroute requested", Backend.reroutes === 1 && Backend.routing)
                after(800, next)
            })
        })
        steps.push(function () {
            ok("rerouted: new route arrived", !Backend.routing && !!Backend.route, Backend.routeError)
            ok("still navigating after the reroute", Backend.navigating)
            get("/__calls", function (calls) {
                var routes = calls.filter(function (c) { return c.path === "/valhalla/route" })
                eq("exactly one reroute request", routes.length, 1)
                ok("reroute starts at the current position",
                   routes.length && Math.abs(routes[0].body.locations[0].lat - Backend.lat) < 1e-5)
                ok("reroute passes the heading", routes.length && routes[0].body.locations[0].heading === 0)
                ok("identifying User-Agent from the C++ factory",
                   routes.length && /^SailMaps\/[\d.]+ \(Sailfish OS; \+https:\/\/github.com\/pastel0510\/SailMaps\)$/.test(routes[0].ua),
                   routes.length ? routes[0].ua : "")
                // Rate limit: another wrong turn within 10 s must not reroute again.
                Backend.reroute()
                eq("reroutes are rate-limited", Backend.reroutes, 1)
                next()
            })
        })
        steps.push(function () {
            // The mock always answers with the same L-shaped trip from the
            // requested start, so drive the new route to the end.
            drive(0, Backend.route.length, 10)
            eq("arrived once", arrivals, 1)
            ok("navigation stops on arrival", !Backend.navigating && Backend.snapshot === null)
            ok("arrival prompt", /arrived/.test(prompts[prompts.length - 1]), prompts[prompts.length - 1])
            Backend.clearRoute()
            ok("route cleared", Backend.route === null && Backend.destination === null)
            next()
        })
        steps.push(function () {
            Backend.setSetting("routerUrl", base + "/valhalla")
            Backend.onFix({ lat: 0, lon: 0, accuracy: 5, speed: 0 })
            Backend.requestRoute({ lat: 60.17, lon: 24.94 }, {}, function (okRoute) {
                ok("router error surfaces its message", !okRoute && /No path could be found/.test(Backend.routeError),
                   Backend.routeError)
                next()
            })
        })
        steps.push(function () {
            // Offline: a tile seen before comes from the cache, a new one fails fast.
            var seen = base + "/tiles/1/0/0.png", unseen = base + "/tiles/1/1/1.png"
            var img = Qt.createQmlObject('import QtQuick 2.6; Image { asynchronous: true; cache: false }', root)
            img.source = seen
            after(500, function () {
                eq("online tile loads", img.status, Image.Ready)
                NetControl.setOffline(true)
                var img2 = Qt.createQmlObject('import QtQuick 2.6; Image { asynchronous: true; cache: false }', root)
                img2.source = seen
                var img3 = Qt.createQmlObject('import QtQuick 2.6; Image { asynchronous: true; cache: false }', root)
                img3.source = unseen
                after(500, function () {
                    eq("offline: a tile seen before comes from the disk cache", img2.status, Image.Ready)
                    ok("offline: unseen tile fails instead of hanging", img3.status === Image.Error, img3.status)
                    NetControl.setOffline(false)
                    next()
                })
            })
        })
        steps.push(function () {
            var id = Db.addBookmark({ name: "Home", lat: 60.2, lon: 24.9, category: "Mine" })
            ok("bookmark stored", id > 0 && Db.bookmarks().length === 1)
            ok("bookmarkAt finds it nearby", !!Db.bookmarkAt(60.20005, 24.90005))
            Db.removeBookmark(id)
            eq("bookmark removed", Db.bookmarks().length, 0)
            Db.addRecent({ id: "osm:N1", name: "A", lat: 1, lon: 1 })
            Db.addRecent({ id: "osm:N2", name: "B", lat: 2, lon: 2 })
            Db.addRecent({ id: "osm:N1", name: "A", lat: 1, lon: 1 })
            var r = Db.recents()
            ok("recents: re-used place moves to the top, no duplicate", r.length === 2 && r[0].name === "A",
               JSON.stringify(r))
            next()
        })
        next()
    }
}
