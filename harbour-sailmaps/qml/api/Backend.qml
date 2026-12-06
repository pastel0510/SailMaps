pragma Singleton

/*
 * Backend — the single shared state object (as in NzbSail).
 *
 * Pages and the cover bind to its properties; only Backend talks to
 * providers, the GPS, the navigator and the speech engine. The cover never
 * starts work of its own, which keeps it cheap while minimised.
 *
 * Positioning policy (battery):
 *   - navigating: GPS on whatever the app state (the user expects guidance
 *     with the screen off or the cover showing), screen kept on while the
 *     app is in front if the setting allows it
 *   - otherwise: GPS on only while the app is active
 */
import QtQuick 2.6
import QtPositioning 5.2
import Nemo.KeepAlive 1.2

import "Db.js" as Db
import "Http.js" as Http
import "Providers.js" as Providers
import "../js/Geo.js" as Geo
import "../js/Navigator.js" as Navigator
import "../js/TileSources.js" as TileSources

Item {
    id: backend

    // --- lifecycle / settings ------------------------------------------
    property bool ready: false
    property var settings: Db.DEFAULTS
    // A vector style saved earlier falls back to raster if the plugin is gone.
    readonly property bool vectorMaps: typeof vectorMapsAvailable !== "undefined" && !!vectorMapsAvailable
    readonly property var tileSource: {
        var s = TileSources.source(settings.tileSource, settings.customTileUrl)
        return s.vector && !vectorMaps ? TileSources.source(TileSources.DEFAULT) : s
    }
    // The CoMaps engine (CONFIG+=comaps builds), else null.
    readonly property var comaps: typeof comapsEngine !== "undefined" ? comapsEngine : null
    readonly property var caps: comaps ? ["comaps"] : []
    readonly property var mapDownloads: typeof mapDownloader !== "undefined" ? mapDownloader : null
    // Settings: a map server of the user's own instead of CoMaps' mirrors.
    onSettingsChanged: if (mapDownloads) mapDownloads.servers = settings.mapServer ? [settings.mapServer] : []
    // A provider saved earlier that this build lacks falls back to the default.
    readonly property string geocoderId: Providers.effective(Providers.GEOCODERS, settings.geocoder, caps, Providers.DEFAULT_GEOCODER)
    readonly property string routerId: Providers.effective(Providers.ROUTERS, settings.router, caps, Providers.DEFAULT_ROUTER)
    readonly property bool voiceAvailable: typeof Speech !== "undefined" && Speech !== null && Speech.available
    // Piper voices can be downloaded (voices build, or Chum with piper).
    readonly property var voiceDownloads: typeof voiceDownloader !== "undefined" && voiceDownloader !== null
                                          && typeof Speech !== "undefined" && Speech !== null && Speech.piperVoices
                                          ? voiceDownloader : null
    // Locale for router instructions and the geocoder ("fi-FI").
    property string locale: Qt.locale().name.replace("_", "-")

    // --- position ----------------------------------------------------------
    property bool hasPosition: false
    // Why there is no position yet, for the map page; "" once there is one.
    readonly property string gpsStatus: hasPosition
        ? (positionCoarse
           ? qsTr("Approximate position (±%1) from Wi-Fi or phone masts, which can be far off. Waiting for GPS…")
                 .arg(accuracy > 0 ? Geo.formatDistance(accuracy, settings.units) : "?")
           : "")
        : !gps.valid ? qsTr("This phone offers no positioning to SailMaps. Is Location on in Settings?")
        : gps.sourceError === PositionSource.AccessError ? qsTr("SailMaps may not use your location. Allow it in Settings → Apps → SailMaps.")
        : gps.sourceError === PositionSource.ClosedError ? qsTr("Location is off. Turn it on in Settings → Location.")
        : gps.sourceError !== PositionSource.NoError ? qsTr("Positioning failed.")
        // Location or GPS switched off in Settings is not reported as an
        // error: positions just never come (geoclue-providers-hybris).
        : roughOnly ? qsTr("Only a very rough position is available (from the network, can be a city or more "
                           + "away), so it is not shown. Waiting for GPS…")
        : gpsWaitedLong ? qsTr("No GPS position yet. Check that Location is on in Settings → Location, "
                               + "with GPS enabled; under custom settings, BeaconDB also finds you from "
                               + "Wi-Fi networks. Outdoors, a first GPS position can take a few minutes.")
        : qsTr("Waiting for a GPS position… Outdoors with a view of the sky is fastest.")
    property bool gpsWaitedLong: false
    Timer {
        interval: 60000
        running: gps.active && !backend.hasPosition
        onTriggered: { backend.gpsWaitedLong = true; console.log("GPS: no position after 60 s") }
    }
    property real lat: settings.lastLat
    property real lon: settings.lastLon
    property real accuracy: -1
    // Not good enough to trust: no accuracy, or worse than 300 m (a network
    // position from Wi-Fi or phone masts rather than GPS).
    readonly property bool positionCoarse: hasPosition && (accuracy < 0 || accuracy > 300)
    property real _lastGoodFix: 0
    // Only positions too rough to use have come (see onPositionChanged).
    property bool roughOnly: false
    property real speed: -1
    property real heading: NaN
    readonly property bool positionActive: gps.active

    // --- compass ------------------------------------------------------------------
    // Where the top of the phone points, degrees from north, smoothed; NaN
    // without a compass. The map page turns it for landscape. Made at run
    // time so that a system without QtSensors' QML plugin (the desktop
    // tests) still loads Backend.
    property real compassAzimuth: NaN
    property var _compass: null
    property real _cx: 0
    property real _cy: 0
    function _startCompass() {
        try {
            _compass = Qt.createQmlObject("import QtSensors 5.0; Compass { dataRate: 10 }", backend, "Compass")
        } catch (e) {
            console.log("Compass: not available")
            return
        }
        _compass.active = Qt.binding(function () { return Qt.application.active && backend.hasPosition })
        _compass.readingChanged.connect(function () {
            var r = _compass.reading
            if (!r) return
            // Low-pass filter on the unit vector, so 359 -> 1 does not swing.
            var a = r.azimuth * Math.PI / 180
            var k = isNaN(compassAzimuth) ? 1 : 0.25
            _cx += k * (Math.cos(a) - _cx)
            _cy += k * (Math.sin(a) - _cy)
            var deg = Math.atan2(_cy, _cx) * 180 / Math.PI
            deg = (deg + 360) % 360
            // Small changes are not worth a repaint.
            if (isNaN(compassAzimuth) || Math.abs(((deg - compassAzimuth + 540) % 360) - 180) > 2)
                compassAzimuth = deg
        })
    }

    // --- routing -----------------------------------------------------------
    property var destination: null        // place the route goes to
    property var route: null              // normalised route (Providers.md)
    property bool routing: false
    property string routeError: ""
    property string routeProfile: settings.profile

    // --- navigation ----------------------------------------------------------
    property bool navigating: false
    property var nav: null                // Navigator state (not bound)
    property var snapshot: null           // Navigator snapshot: what UI shows
    property string lastPrompt: ""
    property int reroutes: 0
    property real _lastReroute: 0

    signal prompt(string text)
    signal arrived()

    // --- settings ------------------------------------------------------------
    function setSetting(key, value) {
        Db.set(key, value)
        var s = {}
        for (var k in settings) s[k] = settings[k]
        s[key] = value
        settings = s
    }

    function geocoderCfg() {
        return Providers.config(Providers.GEOCODERS, geocoderId, settings.geocoderUrl, { engine: comaps })
    }
    function routerCfg() {
        return Providers.config(Providers.ROUTERS, routerId, settings.routerUrl, { engine: comaps })
    }

    // --- search --------------------------------------------------------------
    // Returns a handle with cancel(); onOk(places), onErr(message).
    function search(query, near, onOk, onErr) {
        var cfg = geocoderCfg()
        // A typed coordinate needs no server.
        var c = Geo.parseCoordinates(query)
        if (c) {
            onOk([{ id: "coord:" + c.lat + "," + c.lon, name: Geo.formatCoordinates(c.lat, c.lon),
                    label: qsTr("Coordinates"), lat: c.lat, lon: c.lon, bounds: null,
                    category: "", address: {}, source: "coordinates" }])
            return { cancel: function () {} }
        }
        return Providers.geocoder(geocoderId).search(cfg, query,
            { near: near, limit: 20, lang: locale },
            onOk, function (e) { if (onErr) onErr(e.message) })
    }

    function reverse(lat, lon, onOk) {
        var cfg = geocoderCfg()
        if (cfg.reverse === false) { onOk(null); return { cancel: function () {} } }
        return Providers.geocoder(geocoderId).reverse(cfg, lat, lon, { lang: locale },
            onOk, function () { onOk(null) })
    }

    function autocompletes() { return !!geocoderCfg().autocomplete }

    // --- routing -------------------------------------------------------------
    property var _routeReq: null

    /*
     * Route from the current position (or `from`) to `to`, optionally via
     * `vias`. The result lands in `route`; onDone(ok) is optional.
     */
    function requestRoute(to, opts, onDone) {
        opts = opts || {}
        if (_routeReq) _routeReq.cancel()
        var from = opts.from || (hasPosition ? { lat: lat, lon: lon } : null)
        if (!from) {
            routeError = qsTr("Waiting for position")
            if (onDone) onDone(false)
            return
        }
        if (opts.useHeading && !isNaN(heading) && speed > 1.5) from.heading = heading
        var wps = [from].concat(opts.vias || []).concat([{ lat: to.lat, lon: to.lon }])
        var profile = opts.profile || routeProfile
        routing = true
        routeError = ""
        _routeReq = Providers.router(routerId).route(routerCfg(), wps, {
            profile: profile, lang: locale, units: settings.units,
            avoid: { tolls: settings.avoidTolls, highways: settings.avoidHighways, ferries: settings.avoidFerries }
        }, function (r) {
            _routeReq = null
            routing = false
            var err = Providers.finishRoute(r)
            if (err) {
                routeError = qsTr("The router returned an unusable route") + " (" + err + ")"
                if (onDone) onDone(false)
                return
            }
            destination = to
            routeProfile = profile
            route = r
            if (navigating) nav = Navigator.create(r, { profile: profile })
            if (onDone) onDone(true)
        }, function (e) {
            _routeReq = null
            routing = false
            routeError = e.message || qsTr("Routing failed")
            if (onDone) onDone(false)
        })
    }

    function clearRoute() {
        stopNavigation()
        if (_routeReq) { _routeReq.cancel(); _routeReq = null }
        routing = false
        route = null
        destination = null
        routeError = ""
    }

    // --- navigation ------------------------------------------------------------
    function startNavigation() {
        if (!route) return
        nav = Navigator.create(route, { profile: routeProfile })
        snapshot = null
        reroutes = 0
        navigating = true
        // The departure instruction is spoken together with whatever the
        // first fix announces: two separate say() calls would cut the first
        // one off ("Drive north…" interrupted by "In 600 m, turn right").
        _pendingSpeech = [route.maneuvers[0].instruction || ""]
        if (hasPosition) onFix({ lat: lat, lon: lon, accuracy: accuracy, speed: speed, heading: heading })
        else _flushSpeech()
    }

    function stopNavigation() {
        navigating = false
        nav = null
        snapshot = null
        if (voiceAvailable) Speech.stop()
    }

    property var _pendingSpeech: []
    function _flushSpeech() {
        var parts = _pendingSpeech.filter(function (t) { return !!t })
        _pendingSpeech = []
        if (parts.length) say(parts.join(" "))
    }

    function say(text) {
        lastPrompt = text
        prompt(text)
        if (settings.voice && voiceAvailable && text) Speech.say(text)
    }

    function fmtDistance(m) { return Geo.formatDistance(m, settings.units) }

    /* Every position fix ends up here (from the GPS, or from a test). */
    function onFix(fix) {
        lat = fix.lat; lon = fix.lon
        accuracy = fix.accuracy === undefined ? -1 : fix.accuracy
        speed = fix.speed === undefined ? -1 : fix.speed
        heading = fix.heading === undefined ? NaN : fix.heading
        hasPosition = true
        if (!navigating || !nav) return
        var r = Navigator.update(nav, fix)
        snapshot = r.snapshot
        // At most one utterance per fix; see startNavigation().
        var arrivedNow = false
        for (var i = 0; i < r.events.length; i++) {
            var ev = r.events[i]
            if (ev.kind === "announce") {
                _pendingSpeech.push(Navigator.spokenText(ev, fmtDistance))
            } else if (ev.kind === "offroute") {
                if (reroute()) _pendingSpeech.push(qsTr("Recalculating route"))
            } else if (ev.kind === "arrived") {
                _pendingSpeech.push(route.maneuvers[route.maneuvers.length - 1].verbalPre
                                    || qsTr("You have arrived at your destination"))
                arrivedNow = true
            }
        }
        _flushSpeech()
        if (arrivedNow) {
            arrived()
            stopNavigation()
        }
    }

    /*
     * New route from here, keeping the destination; at most one per 10 s.
     * Returns whether a request was made (the caller announces it).
     */
    function reroute() {
        var now = Date.now()
        if (!destination || routing || now - _lastReroute < 10000) return false
        _lastReroute = now
        reroutes++
        requestRoute(destination, { useHeading: true, profile: routeProfile })
        return true
    }

    // --- GPS ------------------------------------------------------------------------
    PositionSource {
        id: gps
        active: backend.ready && (Qt.application.active || backend.navigating)
        updateInterval: 1000
        preferredPositioningMethods: PositionSource.AllPositioningMethods
        // In the terminal output (harbour-sailmaps run from the Terminal app).
        Component.onCompleted: console.log("GPS: source", name, "valid", valid,
                                           "methods", supportedPositioningMethods)
        onActiveChanged: console.log("GPS: active", active)
        onSourceErrorChanged: console.log("GPS: error", sourceError, "(0 access, 1 closed, 2 unknown, 3 none)")
        onPositionChanged: {
            var p = position
            if (!p.latitudeValid || !p.longitudeValid) return
            var acc = p.horizontalAccuracyValid ? p.horizontalAccuracy : -1
            var age = p.timestamp ? (Date.now() - p.timestamp.getTime()) / 1000 : -1
            // The system's cached last known position, from long ago, is not
            // where the phone is now. (Only before the first fix, and with a
            // wide margin, so a phone clock that is off cannot drop them all.)
            if (!backend.hasPosition && age > 600) { console.log("GPS: ignored a position", Math.round(age), "s old"); return }
            // Worse than 10 km is a guess from the IP address (beaconDB's last
            // resort when it knows no Wi-Fi or mast nearby): it can be a city
            // or more away, so it is no position at all.
            if (acc > 10000) {
                if (!backend.roughOnly) console.log("GPS: ignored a position ±" + Math.round(acc / 1000) + " km")
                backend.roughOnly = true
                return
            }
            // A network position must not replace a recent good GPS one.
            var good = acc >= 0 && acc <= 300
            if (good) backend._lastGoodFix = Date.now()
            else if (Date.now() - backend._lastGoodFix < 15000) return
            if (!backend.hasPosition || good !== !backend.positionCoarse)
                console.log("GPS: fix, accuracy", Math.round(acc), "m, age", Math.round(age), "s")
            backend.onFix({
                lat: p.coordinate.latitude,
                lon: p.coordinate.longitude,
                accuracy: acc,
                speed: p.speedValid ? p.speed : -1,
                heading: p.directionValid ? p.direction : NaN
            })
        }
    }

    // Screen on during navigation, only while SailMaps is in front.
    DisplayBlanking {
        preventBlanking: backend.navigating && backend.settings.keepScreenOn && Qt.application.active
    }
    // Keep the CPU (and so guidance) running with the screen off.
    KeepAlive {
        enabled: backend.navigating
    }

    // --- startup ----------------------------------------------------------------------
    Component { id: timerComp; Timer { repeat: false } }
    function _makeTimer(ms, cb) {
        var t = timerComp.createObject(backend, { interval: ms })
        t.triggered.connect(cb)
        t.start()
        return t
    }

    // Remember where the map was, for the next start.
    function saveView(clat, clon, zoom) {
        Db.set("lastLat", clat); Db.set("lastLon", clon); Db.set("lastZoom", zoom)
    }

    Component.onCompleted: {
        Http.installTimerFactory(_makeTimer)
        settings = Db.settings()
        // Also when no engine speaks yet: a voice downloaded later is
        // looked up for this language.
        if (typeof Speech !== "undefined" && Speech !== null) Speech.language = locale
        if (voiceDownloads) voiceDownloads.language = locale
        _startCompass()
        ready = true
    }
}
