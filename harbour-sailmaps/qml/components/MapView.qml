/*
 * MapView — a slippy raster map in plain QML.
 *
 * Why not QtLocation's Map: QtLocation 5.6 (what Sailfish ships) is
 * allowlisted, but which geoservice plugins a phone has installed is not
 * something an app can rely on, and 5.6 predates vector maps anyway. This
 * item needs nothing beyond QtQuick, so it works in a Harbour build with any
 * XYZ tile source, online or OSM Scout Server's on the phone.
 *
 * Vector sources (`source.vector`, Chum build with the MapLibre plugin
 * installed): the base map is painted by ../chum/VectorLayer.qml instead of
 * tiles, slaved to this item's view state; gestures, coordinate maths and
 * overlays are unchanged (docs/04-vector-maps.md).
 *
 * Model:
 *   centre (lat, lon), zoom (fractional), bearing (degrees the map is turned:
 *   the direction that points up). Display scale k = pixelRatio * 2^zoom
 *   display pixels per zoom-0 world pixel (a 256 px world at zoom 0).
 *
 * Everything that sits on the map (tiles, route, markers) lives in `layer`, a
 * square as big as the screen's diagonal, rotated by -bearing about the
 * screen centre, so rotation costs one transform instead of a recompute.
 */
import QtQuick 2.6
import "../js/Geo.js" as Geo
import "../js/TileSources.js" as TileSources

Item {
    id: map

    // --- view state ----------------------------------------------------
    property real centerLat: 60.1699
    property real centerLon: 24.9384
    property real zoom: 13
    property real bearing: 0
    property real minZoom: 2
    property real maxZoom: 20
    // Silica's Theme.pixelRatio (2.0 on the Jolla Phone); pages pass it in.
    property real pixelRatio: 1
    property var source: TileSources.source("osm")
    // A vector source is drawn only where main() found the plugin.
    readonly property bool vector: !!(source && source.vector) && vectorSupported
    readonly property bool vectorSupported: typeof vectorMapsAvailable !== "undefined" && !!vectorMapsAvailable

    // Where the map centre sits on screen, as a fraction of the height.
    // Navigation pushes it down so more of the road ahead is visible.
    property real centerYFraction: 0.5

    // True while a finger is on the map; pages stop following the GPS.
    readonly property bool interacting: drag.pressed || pinch.pinch.active
    signal userPanned()
    signal tapped(real lat, real lon)
    signal longPressed(real lat, real lon)

    // --- derived ---------------------------------------------------------
    readonly property real k: pixelRatio * Math.pow(2, zoom)
    readonly property var c0: Geo.project(centerLat, centerLon, 0, 256)
    readonly property real _cx: width / 2
    readonly property real _cy: height * centerYFraction
    readonly property real _diag: Math.ceil(Math.sqrt(width * width + height * height))
    readonly property real metersPerPixel: Geo.metersPerPixel(centerLat, zoom, 256) / pixelRatio

    clip: true

    // --- coordinate conversion ------------------------------------------
    // In `layer` coordinates (unrotated): what children of `layer` use.
    function layerPoint(lat, lon) {
        var p = Geo.project(lat, lon, 0, 256)
        var dx = p.x - c0.x
        // Take the short way round the antimeridian.
        if (dx > 128) dx -= 256; else if (dx < -128) dx += 256
        return { x: mapLayer.width / 2 + dx * k, y: mapLayer.height / 2 + (p.y - c0.y) * k }
    }

    // Screen coordinates of a coordinate, rotation applied.
    function coordinateToPoint(lat, lon) {
        var lp = layerPoint(lat, lon)
        var dx = lp.x - mapLayer.width / 2, dy = lp.y - mapLayer.height / 2
        var b = bearing * Math.PI / 180
        return { x: _cx + dx * Math.cos(b) + dy * Math.sin(b),
                 y: _cy - dx * Math.sin(b) + dy * Math.cos(b) }
    }

    function pointToCoordinate(x, y) {
        var dx = x - _cx, dy = y - _cy
        var b = bearing * Math.PI / 180
        var ux = dx * Math.cos(b) - dy * Math.sin(b)
        var uy = dx * Math.sin(b) + dy * Math.cos(b)
        return Geo.unproject(c0.x + ux / k, c0.y + uy / k, 0, 256)
    }

    // --- navigation -------------------------------------------------------
    function setCenter(lat, lon) {
        centerLat = Geo.clamp(lat, -Geo.MAX_LAT, Geo.MAX_LAT)
        centerLon = Geo.wrapLon(lon)
    }

    function panBy(dx, dy) {
        var c = pointToCoordinate(_cx - dx, _cy - dy)
        setCenter(c.lat, c.lon)
    }

    // Zoom keeping the coordinate under (x, y) fixed on screen.
    function zoomAround(newZoom, x, y) {
        newZoom = Geo.clamp(newZoom, minZoom, maxZoom)
        var before = pointToCoordinate(x, y)
        zoom = newZoom
        var after = coordinateToPoint(before.lat, before.lon)
        panBy(x - after.x, y - after.y)
    }

    function rotateAround(newBearing, x, y) {
        var before = pointToCoordinate(x, y)
        bearing = ((newBearing % 360) + 360) % 360
        var after = coordinateToPoint(before.lat, before.lon)
        panBy(x - after.x, y - after.y)
    }

    /*
     * Show bounds b with `padding` around it, inside the part of the view not
     * covered by panels: insets { top, bottom, left, right } in pixels.
     */
    function fitBounds(b, padding, insets) {
        if (!b) return
        var ins = insets || {}
        var t = ins.top || 0, btm = ins.bottom || 0, l = ins.left || 0, r = ins.right || 0
        var w = Math.max(1, width - l - r), h = Math.max(1, height - t - btm)
        zoom = Geo.zoomToFit(b, w / pixelRatio, h / pixelRatio,
                             (padding || 0) / pixelRatio, 256, minZoom, maxZoom)
        // The middle in projected space (not in degrees), placed at the
        // middle of the uncovered area.
        var a = Geo.project(b.north, b.west, 0, 256), c = Geo.project(b.south, b.east, 0, 256)
        var mid = Geo.unproject((a.x + c.x) / 2, (a.y + c.y) / 2, 0, 256)
        setCenter(mid.lat, mid.lon)
        panBy(l + w / 2 - _cx, t + h / 2 - _cy)
    }

    // Animated recentring (search result, "my position").
    function flyTo(lat, lon, z) {
        flight.stop()
        flightLat.from = centerLat; flightLat.to = lat
        flightLon.from = centerLon; flightLon.to = lon
        flightZoom.from = zoom; flightZoom.to = z === undefined ? zoom : Geo.clamp(z, minZoom, maxZoom)
        flight.start()
    }
    ParallelAnimation {
        id: flight
        NumberAnimation { id: flightLat; target: map; property: "centerLat"; duration: 400; easing.type: Easing.InOutQuad }
        NumberAnimation { id: flightLon; target: map; property: "centerLon"; duration: 400; easing.type: Easing.InOutQuad }
        NumberAnimation { id: flightZoom; target: map; property: "zoom"; duration: 400; easing.type: Easing.InOutQuad }
    }

    // --- tiles -------------------------------------------------------------
    /*
     * The tile set is diffed, not replaced, so a pan only creates the tiles
     * that scrolled in. On a level change the old level stays underneath
     * (`stale`) until the new one has had time to load, instead of the map
     * flashing empty.
     */
    ListModel { id: tiles }
    property int _level: -1
    property var _byKey: ({})

    function updateTiles() {
        // From the source, not `vector`: inside onSourceChanged that binding
        // may not have been re-evaluated yet.
        if (source && source.vector && vectorSupported) {
            if (tiles.count) { tiles.clear(); _byKey = {}; _level = -1 }
            return
        }
        if (width <= 0 || height <= 0 || !source || source.vector) return
        var want = TileSources.visibleTiles(source, zoom, c0, k, _diag / 2 + 32)
        var level = want.length ? want[0].z : _level
        var wanted = {}
        for (var i = 0; i < want.length; i++) wanted[want[i].key] = true

        if (level !== _level) {
            for (var s = 0; s < tiles.count; s++) tiles.setProperty(s, "stale", true)
            _level = level
            staleSweep.restart()
        }
        // Drop tiles of the current level that left the view.
        for (var j = tiles.count - 1; j >= 0; j--) {
            var t = tiles.get(j)
            if (!t.stale && !wanted[t.key]) { delete _byKey[t.key]; tiles.remove(j) }
        }
        for (var n = 0; n < want.length; n++) {
            var w = want[n]
            if (_byKey[w.key]) continue
            _byKey[w.key] = true
            tiles.append({ key: w.key, tz: w.z, tx: w.x, ty: w.y, stale: false,
                           url: TileSources.tileUrl(source, w.z, w.x, w.y, pixelRatio > 1.5) })
        }
    }

    function _sweepStale() {
        for (var j = tiles.count - 1; j >= 0; j--) {
            var t = tiles.get(j)
            if (t.stale) { delete _byKey[t.key]; tiles.remove(j) }
        }
    }

    // For tests and diagnostics.
    function _tileCount() { return tiles.count }
    function _vectorItem() { return vectorLoader.item }
    function _tileItem(i) { return tileRepeater.itemAt(i) }
    function _readyCount() {
        var n = 0
        for (var j = 0; j < tileRepeater.count; j++) {
            var it = tileRepeater.itemAt(j)
            if (it && it.status === Image.Ready) n++
        }
        return n
    }
    function _staleCount() {
        var n = 0
        for (var j = 0; j < tiles.count; j++) if (tiles.get(j).stale) n++
        return n
    }

    function reloadTiles() {
        tiles.clear(); _byKey = {}; _level = -1; updateTiles()
    }

    Timer { id: staleSweep; interval: 1500; onTriggered: map._sweepStale() }
    // Coalesce the many property changes of a gesture into one update/frame.
    Timer { id: tileTick; interval: 16; onTriggered: map.updateTiles() }
    onC0Changed: tileTick.start()
    onKChanged: tileTick.start()
    onWidthChanged: tileTick.start()
    onHeightChanged: tileTick.start()
    onSourceChanged: reloadTiles()
    onVectorChanged: reloadTiles()

    Loader {
        id: vectorLoader
        anchors.fill: parent
        active: map.vector
        source: active ? Qt.resolvedUrl("../chum/VectorLayer.qml") : ""
        onLoaded: item.view = map
    }

    Item {
        id: mapLayer
        width: map._diag
        height: map._diag
        x: map._cx - width / 2
        y: map._cy - height / 2
        rotation: -map.bearing

        Repeater {
            id: tileRepeater
            model: tiles
            delegate: Image {
                // Stale (previous-level) tiles stay below current ones.
                z: model.stale ? 0 : 1
                // Same formula for every level, so stale tiles stay aligned.
                readonly property real span: 256 / Math.pow(2, model.tz)
                x: mapLayer.width / 2 + (model.tx * span - map.c0.x) * map.k
                y: mapLayer.height / 2 + (model.ty * span - map.c0.y) * map.k
                // +1 px hides hairline seams between scaled tiles.
                width: span * map.k + 1
                height: span * map.k + 1
                source: model.url
                asynchronous: true
                cache: true
                smooth: true
                fillMode: Image.Stretch
                opacity: status === Image.Ready ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 150 } }
            }
        }

        // Children declared by users of MapView (RouteLine, markers) go here.
        Item {
            id: overlay
            anchors.fill: parent
            z: 10
        }
    }

    // Lets pages declare overlays as children: MapView { RouteLine {...} }
    default property alias overlays: overlay.data

    // --- gestures ------------------------------------------------------------
    PinchArea {
        id: pinch
        anchors.fill: parent
        property real startZoom
        property real startBearing
        property real lastRotation
        property real rotationJumps
        property bool rotating: false
        onPinchStarted: {
            flight.stop(); kinetic.stop()
            startZoom = map.zoom; startBearing = map.bearing
            lastRotation = 0; rotationJumps = 0
            rotating = false
            map.userPanned()
        }
        onPinchUpdated: {
            // Rotation only once the fingers have clearly turned: a pure
            // zoom gesture always wobbles a few degrees.
            // Fingers do not turn 90 degrees between two touch events: a jump
            // like that is the touch points being swapped or re-paired in a
            // fast gesture, which turned the map upside down. Ignore it.
            var turn = pinch.rotation - lastRotation
            lastRotation = pinch.rotation
            if (Math.abs(turn) > 90) rotationJumps += turn
            var rotation = pinch.rotation - rotationJumps
            if (!rotating && Math.abs(rotation) > 12) rotating = true
            map.zoomAround(startZoom + Math.log(pinch.scale) / Math.LN2, pinch.center.x, pinch.center.y)
            if (rotating) map.rotateAround(startBearing - rotation, pinch.center.x, pinch.center.y)
            map.panBy(pinch.center.x - pinch.previousCenter.x, pinch.center.y - pinch.previousCenter.y)
        }

        MouseArea {
            id: drag
            anchors.fill: parent
            property real lastX
            property real lastY
            property real lastT
            property real vx: 0
            property real vy: 0
            property bool moved: false
            onPressed: {
                flight.stop(); kinetic.stop()
                lastX = mouse.x; lastY = mouse.y; lastT = Date.now()
                vx = 0; vy = 0; moved = false
            }
            onPositionChanged: {
                var dx = mouse.x - lastX, dy = mouse.y - lastY
                if (!moved && Math.abs(dx) + Math.abs(dy) < 8) return
                if (!moved) map.userPanned()
                moved = true
                var now = Date.now(), dt = Math.max(1, now - lastT)
                // Smoothed velocity in px/ms, for the fling.
                vx = 0.7 * (dx / dt) + 0.3 * vx
                vy = 0.7 * (dy / dt) + 0.3 * vy
                map.panBy(dx, dy)
                lastX = mouse.x; lastY = mouse.y; lastT = now
            }
            onReleased: {
                if (moved && Date.now() - lastT < 80 && Math.abs(vx) + Math.abs(vy) > 0.3) kinetic.start()
            }
            onClicked: {
                if (moved) return
                var c = map.pointToCoordinate(mouse.x, mouse.y)
                map.tapped(c.lat, c.lon)
            }
            onDoubleClicked: map.zoomAround(Math.round(map.zoom) + 1, mouse.x, mouse.y)
            onPressAndHold: {
                if (moved) return
                var c = map.pointToCoordinate(mouse.x, mouse.y)
                map.longPressed(c.lat, c.lon)
            }
        }
    }

    // Fling: decay the release velocity over ~0.5 s.
    Timer {
        id: kinetic
        interval: 16
        repeat: true
        onTriggered: {
            drag.vx *= 0.92; drag.vy *= 0.92
            map.panBy(drag.vx * 16, drag.vy * 16)
            if (Math.abs(drag.vx) + Math.abs(drag.vy) < 0.02) stop()
        }
    }

    // --- attribution (required by every source's licence) ---------------------
    // Panels over the map's bottom edge set this so the attribution, which
    // the tile providers require to be visible, stays above them.
    property real attributionMargin: 0

    Rectangle {
        anchors { right: parent.right; bottom: parent.bottom; bottomMargin: map.attributionMargin }
        width: attribution.implicitWidth + 8 * map.pixelRatio
        height: attribution.implicitHeight + 4 * map.pixelRatio
        color: Qt.rgba(1, 1, 1, 0.6)
        z: 20
        Text {
            id: attribution
            anchors.centerIn: parent
            text: map.source ? map.source.attribution : ""
            font.pixelSize: 9 * map.pixelRatio
            color: "#333333"
        }
    }

    Component.onCompleted: updateTiles()
}
