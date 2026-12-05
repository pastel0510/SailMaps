/*
 * MapView in a real QtQuick scene, offscreen, against the mock tile server.
 *
 *   QT_QUICK_BACKEND=software qml -platform offscreen test/qml/tst_mapview.qml
 *
 * Checks the maths that every overlay and gesture depends on (screen <->
 * coordinate round trips with the map rotated, zoom about a point keeping
 * that point fixed), that tiles are diffed rather than reloaded on a pan,
 * and renders a frame with a route to /tmp/sailmaps-mapview.png for
 * test/check_render.py to inspect pixel by pixel.
 */
import QtQuick 2.6
import QtQuick.Window 2.2
import "../../harbour-sailmaps/qml/components"
import "../../harbour-sailmaps/qml/js/Geo.js" as Geo

Window {
    id: win
    width: 540
    height: 960
    visible: true
    property int passed: 0
    property int failed: 0

    function ok(name, cond, detail) {
        if (cond) { passed++; console.log("  PASS  " + name) }
        else { failed++; console.log("  FAIL  " + name + (detail ? "  -- " + detail : "")) }
    }
    function near(name, a, b, tol) { ok(name, Math.abs(a - b) <= tol, "got " + a + ", expected " + b) }

    property var routePts: {
        var pts = [], p = { lat: 60.1660, lon: 24.9330 }
        pts.push(p)
        for (var i = 0; i < 8; i++) { p = Geo.destination(p, 0, 50); pts.push(p) }
        for (i = 0; i < 8; i++) { p = Geo.destination(p, 90, 50); pts.push(p) }
        return pts
    }

    MapView {
        id: map
        anchors.fill: parent
        pixelRatio: 1
        centerLat: 60.1690
        centerLon: 24.9370
        zoom: 15
        source: ({ name: "mock", url: "http://127.0.0.1:8421/tiles/{z}/{x}/{y}.png",
                   minZoom: 0, maxZoom: 19, attribution: "© OpenStreetMap contributors" })

        RouteLine { id: route; map: map; points: win.routePts; color: "#ff0000"; lineWidth: 8 }
        PositionMarker { map: map; lat: 60.1690; lon: 24.9370; accuracy: 40; heading: 45; color: "#00ff00" }
    }

    Timer {
        id: settle
        interval: 1500
        onTriggered: {
            ok("tiles requested for the view", map._tileCount() >= 6, map._tileCount())
            ok("every tile loaded", map._readyCount() === map._tileCount(),
               map._readyCount() + "/" + map._tileCount())
            win.contentItem.grabToImage(function (img) {
                img.saveToFile("/tmp/sailmaps-mapview.png")
                console.log("  " + passed + " passed, " + failed + " failed")
                Qt.exit(failed)
            })
        }
    }

    // Run after the first layout pass: at Component.onCompleted the map
    // has no size yet.
    Timer { id: start; interval: 50; onTriggered: win.run() }
    Component.onCompleted: start.start()

    function run() {
        console.log("== MapView ==")
        // Round trips, unrotated and rotated.
        var bearings = [0, 30, 135, 270]
        for (var b = 0; b < bearings.length; b++) {
            map.bearing = bearings[b]
            var pt = map.coordinateToPoint(60.1700, 24.9400)
            var c = map.pointToCoordinate(pt.x, pt.y)
            near("round trip lat, bearing " + bearings[b], c.lat, 60.17, 1e-9)
            near("round trip lon, bearing " + bearings[b], c.lon, 24.94, 1e-9)
            var centre = map.coordinateToPoint(map.centerLat, map.centerLon)
            near("centre maps to screen centre x, bearing " + bearings[b], centre.x, 270, 1e-6)
        }
        // With the map turned to bearing 90 (east up), a point east of the
        // centre is straight above it.
        map.bearing = 90
        var east = map.coordinateToPoint(60.1690, 24.9470)
        near("east is up at bearing 90 (x)", east.x, 270, 0.01)
        ok("east is up at bearing 90 (y)", east.y < 480 - 100, "y=" + east.y)
        map.bearing = 0

        // Scale: at zoom 15, 256 px tiles, 60.169 N: ~2.38 m/px.
        near("metersPerPixel", map.metersPerPixel, Geo.metersPerPixel(60.169, 15, 256), 1e-9)
        var a = map.coordinateToPoint(60.1690, 24.9370)
        var d = Geo.destination({ lat: 60.169, lon: 24.937 }, 90, 100)
        var bpt = map.coordinateToPoint(d.lat, d.lon)
        near("100 m east is 100/mpp pixels", bpt.x - a.x, 100 / map.metersPerPixel, 0.05)

        // Zooming about a point keeps that point under the finger.
        map.bearing = 25
        var before = map.pointToCoordinate(100, 200)
        map.zoomAround(16.3, 100, 200)
        var after = map.coordinateToPoint(before.lat, before.lon)
        near("zoomAround keeps the anchor x", after.x, 100, 1e-6)
        near("zoomAround keeps the anchor y", after.y, 200, 1e-6)
        var pivot = map.pointToCoordinate(400, 700)
        map.rotateAround(80, 400, 700)
        var pv = map.coordinateToPoint(pivot.lat, pivot.lon)
        near("rotateAround keeps its anchor x", pv.x, 400, 1e-6)
        near("rotateAround keeps its anchor y", pv.y, 700, 1e-6)
        map.bearing = 0; map.zoom = 15; map.setCenter(60.1690, 24.9370)

        // panBy moves content with the finger.
        var p0 = map.coordinateToPoint(60.17, 24.94)
        map.panBy(30, -20)
        var p1 = map.coordinateToPoint(60.17, 24.94)
        near("panBy x", p1.x - p0.x, 30, 1e-6)
        near("panBy y", p1.y - p0.y, -20, 1e-6)
        map.panBy(-30, 20)

        // Antimeridian: centre at 179.99, a point at -179.99 is just east.
        map.setCenter(0, 179.99)
        var wrap = map.coordinateToPoint(0, -179.99)
        var expect = 270 + Geo.distance({ lat: 0, lon: 179.99 }, { lat: 0, lon: -179.99 }) / map.metersPerPixel
        near("antimeridian: drawn the short way round (east)", wrap.x, expect, 1)
        map.setCenter(60.1690, 24.9370)

        // fitBounds with a panel over the bottom: the bounds land inside the
        // uncovered area, centred in it, at any bearing.
        var bb = { north: 60.1750, south: 60.1600, west: 24.9300, east: 24.9500 }
        var fits = [0, 30]
        for (var f = 0; f < fits.length; f++) {
            map.bearing = fits[f]
            map.fitBounds(bb, 20, { top: 40, bottom: 300 })
            var corners = [[bb.north, bb.west], [bb.north, bb.east], [bb.south, bb.west], [bb.south, bb.east]]
            var inside = true, minY = 1e9, maxY = -1e9
            for (var q = 0; q < 4; q++) {
                var cp = map.coordinateToPoint(corners[q][0], corners[q][1])
                if (fits[f] === 0 && (cp.x < 20 - 0.5 || cp.x > map.width - 20 + 0.5 || cp.y < 60 - 0.5 || cp.y > map.height - 320 + 0.5)) inside = false
                minY = Math.min(minY, cp.y); maxY = Math.max(maxY, cp.y)
            }
            if (fits[f] === 0) {
                ok("fitBounds: all corners above the panel and inside the padding", inside)
                near("fitBounds: centred in the uncovered area", (minY + maxY) / 2, 40 + (map.height - 340) / 2, 1)
            } else {
                var mid = map.coordinateToPoint(Geo.unproject((Geo.project(bb.north, bb.west, 0, 256).x + Geo.project(bb.south, bb.east, 0, 256).x) / 2,
                                                              (Geo.project(bb.north, bb.west, 0, 256).y + Geo.project(bb.south, bb.east, 0, 256).y) / 2, 0, 256).lat,
                                                 (bb.west + bb.east) / 2)
                near("fitBounds rotated: middle of the bounds at the middle of the uncovered area", mid.y, 40 + (map.height - 340) / 2, 1)
            }
        }
        map.bearing = 0
        map.zoom = 15
        map.setCenter(60.1690, 24.9370)

        // Tile bookkeeping: a small pan adds a few tiles, never reloads all.
        map.updateTiles()
        var countBefore = map._tileCount()
        map.panBy(64, 0)
        map.updateTiles()
        var countAfter = map._tileCount()
        ok("pan keeps the tile set roughly stable", Math.abs(countAfter - countBefore) <= 6,
           countBefore + " -> " + countAfter)
        map.panBy(-64, 0)
        map.zoom = 16.4
        map.updateTiles()
        ok("level change keeps old tiles as stale backdrop", map._staleCount() > 0, map._staleCount())
        map.zoom = 15
        map.updateTiles()
        map._sweepStale()
        eq0("sweep removes stale tiles", map._staleCount())
        settle.start()
    }
    function eq0(name, v) { ok(name, v === 0, "got " + v) }
}
