/*
 * MapView with a vector source, as in a Chum build with the MapLibre plugin
 * (stubbed in test/silica-stub/MapboxMap): tiles stop, VectorLayer follows
 * the view, its scale is calibrated to MapView's within 0.3 %, and switching
 * back to raster brings the tiles back. Plus the Backend fallback when the
 * plugin is missing.
 *
 *   QMLRUN_VECTOR=1 qmlrun test/qml/tst_vector.qml test/silica-stub
 */
import QtQuick 2.6
import "../../harbour-sailmaps/qml/components"
import "../../harbour-sailmaps/qml/js/TileSources.js" as TileSources

Item {
    id: root
    width: 540; height: 960
    property int passed: 0
    property int failed: 0
    function ok(name, cond, detail) {
        if (cond) { passed++; console.log("  PASS  " + name) }
        else { failed++; console.log("  FAIL  " + name + (detail ? "  -- " + detail : "")) }
    }
    function near(a, b, tol) { return Math.abs(a - b) <= tol }
    function log2(x) { return Math.log(x) / Math.LN2 }
    Component { id: delay; Timer { repeat: false } }
    function after(ms, fn) { var t = delay.createObject(root, { interval: ms }); t.triggered.connect(fn); t.start() }

    MapView {
        id: map
        anchors.fill: parent
        pixelRatio: 2
        zoom: 14
        centerLat: 60.1699; centerLon: 24.9384
        centerYFraction: 0.7      // as while navigating: centre below the middle
        source: TileSources.source("openfreemap")
    }

    // MapboxMap's metersPerPixel is at its middle; MapView's at its centre.
    function scaleError(v) {
        var mid = map.pointToCoordinate(map.width / 2, map.height / 2)
        var want = map.metersPerPixel / Math.cos(map.centerLat * Math.PI / 180) * Math.cos(mid.lat * Math.PI / 180)
        return log2(v.metersPerPixel / want)
    }

    Component.onCompleted: {
        console.log("== Vector maps ==")
        ok("vector support seen", map.vectorSupported && map.vector)
        after(400, step1)
    }
    function step1() {
        var v = map._vectorItem()
        ok("VectorLayer loaded", !!v)
        if (!v) return finish()
        ok("no raster tiles under a vector map", map._tileCount() === 0, map._tileCount())
        ok("style URL from the source", v.styleUrl === "https://tiles.openfreemap.org/styles/liberty", v.styleUrl)
        ok("calibrated", v.calibrated)
        ok("scale matches MapView (±0.3 %)", Math.abs(scaleError(v)) < 0.0045, scaleError(v))
        var mid = map.pointToCoordinate(map.width / 2, map.height / 2)
        ok("its centre is the coordinate under the middle, not MapView's centre",
           near(v.center.latitude, mid.lat, 1e-9) && near(v.center.longitude, mid.lon, 1e-9)
           && !near(v.center.latitude, map.centerLat, 1e-4))
        map.bearing = 35
        ok("bearing passed through", v.bearing === 35)
        var offset = v.zoomOffset
        map.zoomAround(16.5, 100, 200)
        after(200, function () {
            ok("zoom followed with the same offset", near(v.zoomLevel, map.zoom + offset, 1e-6) && near(v.zoomOffset, offset, 0.003),
               v.zoomOffset + " vs " + offset)
            ok("scale still matches after zoom and pan", Math.abs(scaleError(v)) < 0.0045, scaleError(v))
            map.panBy(300, -150)
            after(200, function () {
                ok("scale still matches after a pan north", Math.abs(scaleError(v)) < 0.0045, scaleError(v))
                map.source = TileSources.source("osm")
                after(300, step2)
            })
        })
    }
    function step2() {
        ok("back to raster: VectorLayer unloaded", !map._vectorItem())
        ok("back to raster: tiles requested", map._tileCount() > 0, map._tileCount())
        // Settings list vector styles only when they can be drawn.
        ok("ids without plugin have no vector styles", TileSources.ids(false).indexOf("openfreemap") < 0)
        ok("ids with plugin include them", TileSources.ids(true).indexOf("openfreemap") >= 0
                                           && TileSources.ids(true).indexOf("osmscout-vector") >= 0)
        finish()
    }
    function finish() {
        console.log("  " + passed + " passed, " + failed + " failed")
        Qt.exit(failed)
    }
}
