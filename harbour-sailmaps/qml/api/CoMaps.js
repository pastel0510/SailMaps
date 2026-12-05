.pragma library
.import "../js/Geo.js" as Geo
.import "Instructions.js" as Instructions

/*
 * Offline routing and search with CoMaps' own engine, inside the app
 * (src/comaps/, built with CONFIG+=comaps) on maps downloaded in the app
 * (pages/OfflineMapsPage.qml). No server, no network.
 *
 * cfg.engine is the C++ CoMapsEngine (context property `comapsEngine`,
 * null in builds without it); Backend puts it in the config. The engine
 * answers through signals carrying the request id route()/search() gave.
 * docs/05-comaps-offline.md.
 */

var ID = "comaps"

function unavailable(onErr) {
    if (onErr) onErr({ status: 0, message: qsTr("Offline maps are not part of this build") })
    return { cancel: function () {} }
}

// Waits for the answer to request `id`; returns the cancel handle.
function track(engine, id, okSignal, onOk, onErr) {
    var done = false
    function finish() {
        done = true
        okSignal.disconnect(okHandler)
        engine.failed.disconnect(errHandler)
    }
    function okHandler(rid, value) {
        if (rid !== id || done) return
        finish()
        onOk(value)
    }
    function errHandler(rid, message) {
        if (rid !== id || done) return
        finish()
        if (onErr) onErr({ status: 0, message: message })
    }
    okSignal.connect(okHandler)
    engine.failed.connect(errHandler)
    return {
        cancel: function () {
            if (done) return
            finish()
            engine.cancel(id)
        }
    }
}

function lang2(lang) {
    return String(lang || "en").split(/[-_]/)[0].toLowerCase()
}

/* The engine's route -> Providers.md route. Exported for the tests. */
function normaliseRoute(r, profile) {
    var points = r.points
    var cum = Geo.cumulative(points)
    var timeAt = r.timeAt || []
    var ms = []
    for (var i = 0; i < r.maneuvers.length; i++) {
        var m = r.maneuvers[i]
        ms.push({
            type: m.type,
            index: m.index,
            instruction: m.instruction || "",
            street: m.street || "",
            exit: m.exit || 0
        })
    }
    for (var k = 0; k < ms.length; k++) {
        var next = k + 1 < ms.length ? ms[k + 1].index : ms[k].index
        ms[k].length = cum[next] - cum[ms[k].index]
        ms[k].duration = timeAt.length ? (timeAt[next] - timeAt[ms[k].index]) : 0
        // CoMaps has no sentence for the start, and none in languages it
        // was not shipped with.
        if (!ms[k].instruction) ms[k].instruction = Instructions.text(ms[k])
    }
    return {
        points: points,
        length: r.length,
        duration: r.duration,
        profile: profile,
        maneuvers: ms,
        source: ID
    }
}

function route(cfg, waypoints, opts, onOk, onErr) {
    var engine = cfg && cfg.engine
    if (!engine) return unavailable(onErr)
    opts = opts || {}
    var profile = opts.profile || "car"
    var wps = []
    for (var i = 0; i < waypoints.length; i++) {
        var w = { lat: waypoints[i].lat, lon: waypoints[i].lon }
        if (waypoints[i].heading !== undefined && !isNaN(waypoints[i].heading)) w.heading = waypoints[i].heading
        wps.push(w)
    }
    var id = engine.route(wps, { profile: profile, lang: lang2(opts.lang) })
    return track(engine, id, engine.routeFinished, function (r) {
        onOk(normaliseRoute(r, profile))
    }, onErr)
}

function normalisePlace(p) {
    var label = String(p.label || "")
    var name = String(p.name || "") || label.split(",")[0]
    if (label === name) label = ""
    return {
        id: p.id,
        name: name,
        label: label,
        lat: Number(p.lat), lon: Number(p.lon),
        bounds: null,
        category: p.category || "",
        address: {},
        source: ID
    }
}

function search(cfg, query, opts, onOk, onErr) {
    var engine = cfg && cfg.engine
    if (!engine) return unavailable(onErr)
    opts = opts || {}
    var o = { limit: opts.limit || 20, lang: lang2(opts.lang) }
    if (opts.near) o.near = { lat: opts.near.lat, lon: opts.near.lon }
    var id = engine.search(query, o)
    return track(engine, id, engine.searchFinished, function (places) {
        var out = []
        for (var i = 0; i < places.length; i++) out.push(normalisePlace(places[i]))
        onOk(out)
    }, onErr)
}

function reverse(cfg, lat, lon, opts, onOk, onErr) {
    onOk(null)
    return { cancel: function () {} }
}
