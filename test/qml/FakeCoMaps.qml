/*
 * Stands in for the C++ CoMapsEngine (src/comaps/comapsengine.h) in QML
 * tests: the same methods and signals, answering asynchronously. Its
 * answers are the engine's raw shapes, built from what the mock server's
 * Valhalla and Photon return, so CoMaps.js's normalisation is held to the
 * same conformance checks as every other provider. test/comaps/ tests the
 * real engine on a real map.
 */
import QtQuick 2.6
import "../../harbour-sailmaps/qml/api/Providers.js" as Providers

QtObject {
    id: fake
    property string base
    property var cancelled: []
    property int nextId: 1
    property int calls: 0
    property var lastOpts: null

    signal routeFinished(int id, var route)
    signal searchFinished(int id, var places)
    signal failed(int id, string message)

    function later(fn) {
        var t = Qt.createQmlObject('import QtQuick 2.6; Timer { interval: 10 }', fake)
        t.triggered.connect(function () { fn(); t.destroy() })
        t.start()
    }
    function answer(id, fn) { later(function () { if (cancelled.indexOf(id) === -1) fn() }) }

    function route(waypoints, opts) {
        var id = nextId++
        calls++
        lastOpts = { waypoints: waypoints, opts: opts }
        if (waypoints[0].lat === 0) { answer(id, function () { fake.failed(id, "No route found") }); return id }
        var cfg = Providers.config(Providers.ROUTERS, "valhalla", base + "/valhalla")
        Providers.router("valhalla").route(cfg, waypoints, { profile: opts.profile }, function (r) {
            // Back to what the engine sends: no along/length/duration per
            // maneuver, a time per vertex, CoMaps' English sentences.
            var timeAt = [], t = 0
            Providers.finishRoute(r)
            for (var i = 0; i < r.points.length; i++) timeAt.push(r.duration * r.cum[i] / r.cum[r.cum.length - 1])
            var ms = r.maneuvers.map(function (m) {
                return { type: m.type, index: m.index, street: m.street, exit: m.exit,
                         instruction: m.type === "depart" ? "" : m.instruction }
            })
            answer(id, function () {
                fake.routeFinished(id, { points: r.points, timeAt: timeAt, length: r.length,
                                         duration: r.duration, maneuvers: ms })
            })
        }, function (e) { answer(id, function () { fake.failed(id, e.message) }) })
        return id
    }

    function search(query, opts) {
        var id = nextId++
        calls++
        lastOpts = { query: query, opts: opts }
        var cfg = Providers.config(Providers.GEOCODERS, "photon", base + "/photon")
        Providers.geocoder("photon").search(cfg, query, { near: opts.near, limit: opts.limit }, function (ps) {
            var raw = ps.map(function (p) {
                return { id: "comaps:Finland_Southern:" + p.id.length, name: p.name,
                         label: p.label, lat: p.lat, lon: p.lon, category: p.category }
            })
            answer(id, function () { fake.searchFinished(id, raw) })
        }, function (e) { answer(id, function () { fake.failed(id, e.message) }) })
        return id
    }

    function cancel(id) { cancelled.push(id) }
}
