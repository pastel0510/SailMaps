/*
 * MapPage — the app's home: a full-screen map, as in CoMaps.
 *
 * A map cannot host pulley menus (dragging the map would open them), so
 * this is the one page with on-screen buttons; every other page is a normal
 * Silica list with pulleys. Three modes share the screen:
 *   browse      buttons at the bottom; tap a pin or long-press for a place
 *   place/route a bottom panel for the selected place or the route preview
 *   navigating  the maneuver banner at the top, progress at the bottom, the
 *               map following and turning with the direction of travel
 */
import QtQuick 2.6
import Sailfish.Silica 1.0
import "../api"
import "../components"
import "../js/Geo.js" as Geo

Page {
    id: page
    allowedOrientations: Orientation.All

    // The place shown in the bottom panel (search result, long-press, pin).
    property var place: null
    property bool follow: true
    // Search results shown as pins until one is chosen.
    property var resultPins: []

    readonly property bool navigating: Backend.navigating
    readonly property bool previewing: !!Backend.route && !navigating

    function showPlace(p, zoomTo) {
        place = p
        follow = false
        if (zoomTo) {
            if (p.bounds && (p.bounds.north - p.bounds.south) > 0.01) map.fitBounds(p.bounds, Theme.itemSizeLarge)
            else map.flyTo(p.lat, p.lon, Math.max(map.zoom, 16))
        }
    }

    function showResults(places) {
        resultPins = places
        if (places.length === 1) { showPlace(places[0], true); return }
        var b = Geo.boundsOf(places)
        if (b) map.fitBounds(b, Theme.itemSizeLarge * 1.5)
    }

    // The whole route and its destination pin, above the route panel.
    function showRoute() {
        if (!Backend.route) return
        var r = Backend.route.bounds, d = Backend.destination
        var b = d ? Geo.boundsOf([{ lat: r.north, lon: r.west }, { lat: r.south, lon: r.east }, d]) : r
        // Pins stand above their point: keep a pin's height clear at the top.
        map.fitBounds(b, Theme.itemSizeLarge, { top: Theme.itemSizeLarge, bottom: routePanel.height })
    }

    function routeTo(p) {
        Backend.requestRoute(p, {}, function (ok) {
            if (ok) { place = null; resultPins = []; showRoute() }
        })
    }

    function locate() {
        follow = true
        // An approximate position is shown zoomed out, so its circle fits.
        if (Backend.hasPosition)
            map.flyTo(Backend.lat, Backend.lon, Backend.positionCoarse ? Math.min(map.zoom, 13) : Math.max(map.zoom, 15))
        if (!Backend.hasPosition || Backend.positionCoarse) gpsHint.show()
    }

    // --- the map ---------------------------------------------------------------
    MapView {
        id: map
        anchors.fill: parent
        pixelRatio: Theme.pixelRatio
        source: Backend.tileSource
        centerYFraction: page.navigating ? 0.7 : 0.5
        attributionMargin: placePanel.visible ? placePanel.height
                         : routePanel.visible ? routePanel.height
                         : navBar.visible ? navBar.height : 0
        // Start where the map was left (set once, not bound: a binding
        // would snap back whenever any setting changes).
        Component.onCompleted: {
            setCenter(Backend.settings.lastLat, Backend.settings.lastLon)
            zoom = Backend.settings.lastZoom
        }
        Behavior on bearing { enabled: page.navigating; RotationAnimation { duration: 400; direction: RotationAnimation.Shortest } }

        onUserPanned: page.follow = false
        onLongPressed: {
            var p = { id: "coord:" + lat + "," + lon, name: Geo.formatCoordinates(lat, lon),
                      label: "", lat: lat, lon: lon, bounds: null, category: "", address: {} }
            page.showPlace(p, false)
            // Fill in the address when the geocoder knows it.
            Backend.reverse(lat, lon, function (r) {
                if (r && page.place && page.place.id === p.id) {
                    r.lat = lat; r.lon = lon
                    page.place = r
                }
            })
        }
        onTapped: if (!page.navigating) page.place = null

        RouteLine {
            map: map
            points: Backend.route ? Backend.route.points : []
            color: Theme.highlightColor
            lineWidth: 6 * Theme.pixelRatio
            travelled: Backend.snapshot ? Backend.snapshot.along : 0
        }
        Repeater {
            model: page.resultPins
            delegate: MapPin {
                map: map
                lat: modelData.lat
                lon: modelData.lon
                size: Theme.iconSizeMedium
                color: Theme.highlightBackgroundColor
                onClicked: page.showPlace(modelData, false)
            }
        }
        MapPin {
            map: map
            visible: !!page.place
            lat: page.place ? page.place.lat : 0
            lon: page.place ? page.place.lon : 0
            size: Theme.iconSizeMedium * 1.2
            color: Theme.highlightColor
        }
        MapPin {
            map: map
            visible: !!Backend.destination && !page.place
            lat: Backend.destination ? Backend.destination.lat : 0
            lon: Backend.destination ? Backend.destination.lon : 0
            size: Theme.iconSizeMedium
            color: Theme.highlightColor
        }
        PositionMarker {
            map: map
            visible: Backend.hasPosition
            // Snap the dot onto the route while navigating, as CoMaps does.
            lat: Backend.snapshot && Backend.snapshot.snapped ? Backend.snapshot.snapped.lat : Backend.lat
            lon: Backend.snapshot && Backend.snapshot.snapped ? Backend.snapshot.snapped.lon : Backend.lon
            accuracy: Backend.accuracy
            // The arrow while moving (as CoMaps: the GPS direction of travel);
            // standing, a beam where the phone points (the compass, turned
            // for landscape: the screen's top is then a side of the phone).
            heading: Backend.speed > 0.8 && !isNaN(Backend.heading) ? Backend.heading : NaN
            beam: isNaN(Backend.compassAzimuth) ? NaN
                  : (Backend.compassAzimuth + (page.orientation === Orientation.Landscape ? 90
                                               : page.orientation === Orientation.LandscapeInverted ? 270 : 0)) % 360
            color: Theme.highlightColor
            size: Theme.iconSizeSmall * 0.85
        }
    }

    // Follow the GPS while `follow` is on.
    Connections {
        target: Backend
        onLatChanged: page._followTick()
        onLonChanged: page._followTick()
    }
    function _followTick() {
        if (!follow || map.interacting) return
        if (navigating && Backend.snapshot && Backend.snapshot.snapped)
            map.setCenter(Backend.snapshot.snapped.lat, Backend.snapshot.snapped.lon)
        else
            map.setCenter(Backend.lat, Backend.lon)
    }

    // Heading-up while navigating (if enabled); otherwise the user's own.
    Binding {
        target: map
        property: "bearing"
        when: page.navigating && Backend.settings.autoRotate && page.follow && !!Backend.snapshot
        value: Backend.snapshot
               ? (Backend.speed > 2 && !isNaN(Backend.heading) ? Backend.heading : Backend.snapshot.routeBearing)
               : 0
    }

    // Navigation zoom: closer when slow, wider on fast roads.
    Binding {
        target: map
        property: "zoom"
        when: page.navigating && page.follow
        value: Backend.speed > 25 ? 15 : (Backend.speed > 12 ? 16 : 17)
    }

    // Remember the view for the next start, once it settles.
    Timer {
        id: saveView
        interval: 3000
        onTriggered: Backend.saveView(map.centerLat, map.centerLon, map.zoom)
    }
    Connections {
        target: map
        onC0Changed: saveView.restart()
    }

    // --- navigation overlay -----------------------------------------------------
    NavigationBanner {
        visible: page.navigating
        anchors { top: parent.top; left: parent.left; right: parent.right; margins: Theme.paddingSmall }
        snapshot: Backend.snapshot
        units: Backend.settings.units
        rerouting: Backend.routing
    }

    // Compass: shown when the map is turned; tap for north-up.
    Item {
        visible: Math.abs(map.bearing) > 1 && !page.navigating
        width: Theme.itemSizeSmall
        height: width
        anchors { right: parent.right; top: parent.top; margins: Theme.horizontalPageMargin }
        Rectangle { anchors.fill: parent; radius: width / 2; color: Theme.rgba(Theme.highlightDimmerColor, 0.8) }
        Canvas {
            anchors.fill: parent
            rotation: -map.bearing
            onPaint: {
                var ctx = getContext("2d"), w = width, h = height
                ctx.reset()
                ctx.fillStyle = "#e8453c"
                ctx.beginPath(); ctx.moveTo(w / 2, h * 0.15); ctx.lineTo(w * 0.62, h / 2); ctx.lineTo(w * 0.38, h / 2); ctx.fill()
                ctx.fillStyle = "white"
                ctx.beginPath(); ctx.moveTo(w / 2, h * 0.85); ctx.lineTo(w * 0.62, h / 2); ctx.lineTo(w * 0.38, h / 2); ctx.fill()
            }
        }
        MouseArea { anchors.fill: parent; onClicked: map.bearing = 0 }
    }

    // --- bottom area ---------------------------------------------------------------
    // Browse: the main buttons.
    Row {
        id: buttons
        visible: !page.place && !page.previewing && !page.navigating
        anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter; bottomMargin: Theme.paddingLarge }
        spacing: Theme.paddingLarge * 1.5
        MapButton {
            icon.source: "image://theme/icon-m-search"
            onClicked: {
                var sp = pageStack.push(Qt.resolvedUrl("SearchPage.qml"),
                                        { near: { lat: map.centerLat, lon: map.centerLon } })
                sp.placesChosen.connect(page.showResults)
            }
        }
        MapButton {
            icon.source: "image://theme/icon-m-favorite"
            onClicked: {
                var bp = pageStack.push(Qt.resolvedUrl("BookmarksPage.qml"))
                bp.placeChosen.connect(function (p) { page.showPlace(p, true) })
            }
        }
        MapButton {
            icon.source: "image://theme/icon-m-whereami"
            highlighted: page.follow && Backend.hasPosition
            onClicked: page.locate()
        }
        MapButton {
            icon.source: "image://theme/icon-m-menu"
            onClicked: pageStack.push(Qt.resolvedUrl("MenuPage.qml"))
        }
    }

    // A place: name, distance, and what to do with it.
    PlacePanel {
        id: placePanel
        visible: !!page.place && !page.navigating
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        place: page.place
        onRouteRequested: page.routeTo(page.place)
        onDetailsRequested: pageStack.push(Qt.resolvedUrl("PlacePage.qml"), { place: page.place })
        onClosed: page.place = null
    }

    // Route preview: profile, summary, start.
    RoutePanel {
        id: routePanel
        visible: page.previewing && !page.place
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        onStartRequested: { page.follow = true; Backend.startNavigation(); page._followTick() }
        onProfileRequested: {
            Backend.setSetting("profile", profile)
            Backend.routeProfile = profile
            if (Backend.destination) Backend.requestRoute(Backend.destination, { profile: profile })
        }
        onCleared: Backend.clearRoute()
        onStepsRequested: pageStack.push(Qt.resolvedUrl("RouteStepsPage.qml"))
    }

    // Navigating: what is left, and stop.
    NavigationBar {
        id: navBar
        visible: page.navigating
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        snapshot: Backend.snapshot
        units: Backend.settings.units
        speed: Backend.speed
        onStopRequested: Backend.stopNavigation()
        onRecenterRequested: page.locate()
        recenterVisible: !page.follow
    }

    // Routing in progress / failed.
    Rectangle {
        visible: Backend.routing || (Backend.routeError.length > 0 && !page.navigating)
        anchors { top: parent.top; left: parent.left; right: parent.right; margins: Theme.paddingLarge }
        height: status.height + 2 * Theme.paddingMedium
        radius: Theme.paddingSmall
        color: Theme.rgba(Theme.highlightDimmerColor, 0.9)
        Row {
            id: status
            x: Theme.paddingLarge
            anchors.verticalCenter: parent.verticalCenter
            spacing: Theme.paddingMedium
            width: parent.width - 2 * Theme.paddingLarge
            BusyIndicator { size: BusyIndicatorSize.Small; running: Backend.routing; visible: running }
            Label {
                width: parent.width - Theme.itemSizeSmall
                wrapMode: Text.Wrap
                text: Backend.routing ? qsTr("Finding a route…") : Backend.routeError
                color: Backend.routing ? Theme.highlightColor : Theme.errorColor
            }
        }
        MouseArea { anchors.fill: parent; onClicked: if (!Backend.routing) Backend.routeError = "" }
    }

    // Why "where am I" found nothing: shown for a while after the tap, and
    // gone as soon as a position arrives.
    Rectangle {
        id: gpsHint
        function show() { opacity = 1; gpsHintTimer.restart() }
        opacity: 0
        visible: opacity > 0 && Backend.gpsStatus.length > 0 && !page.navigating
        Behavior on opacity { NumberAnimation { duration: 200 } }
        anchors { top: parent.top; left: parent.left; right: parent.right; margins: Theme.paddingLarge }
        height: gpsHintText.height + 2 * Theme.paddingMedium
        radius: Theme.paddingSmall
        color: Theme.rgba(Theme.highlightDimmerColor, 0.9)
        Label {
            id: gpsHintText
            x: Theme.paddingLarge
            width: parent.width - 2 * x
            anchors.verticalCenter: parent.verticalCenter
            wrapMode: Text.Wrap
            text: Backend.gpsStatus
            color: Theme.highlightColor
        }
        Timer { id: gpsHintTimer; interval: 8000; onTriggered: gpsHint.opacity = 0 }
        MouseArea { anchors.fill: parent; onClicked: gpsHint.opacity = 0 }
    }

    // External requests: a geo: link or a GPX file from another app.
    Connections {
        target: typeof AppService !== "undefined" ? AppService : null
        onUrlRequested: page.openExternal(url)
    }
    function openExternal(url) {
        var g = Geo.parseGeoUri(url)
        if (!g) return
        if (g.lat !== undefined) {
            page.showPlace({ id: "geo:" + g.lat + "," + g.lon, name: g.label || Geo.formatCoordinates(g.lat, g.lon),
                             label: "", lat: g.lat, lon: g.lon, bounds: null, category: "", address: {} }, false)
            map.flyTo(g.lat, g.lon, g.zoom || 16)
        } else if (g.query) {
            var sp = pageStack.push(Qt.resolvedUrl("SearchPage.qml"),
                                    { near: { lat: map.centerLat, lon: map.centerLon }, initialQuery: g.query })
            sp.placesChosen.connect(page.showResults)
        }
    }

    Connections {
        target: Backend
        onArrived: page.place = null
    }
}
