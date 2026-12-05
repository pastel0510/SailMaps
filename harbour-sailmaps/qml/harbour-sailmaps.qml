/*
 * SailMaps — application root. The map page is the initial page; everything
 * else is pushed over it. No toolbar and no back buttons: right-swipe pops,
 * top-edge swipe minimises to the cover.
 */
import QtQuick 2.6
import Sailfish.Silica 1.0

import "pages"
import "api"

ApplicationWindow {
    id: app
    initialPage: Component { MapPage {} }
    cover: Qt.resolvedUrl("cover/CoverPage.qml")
    // Never upside down: tilting the phone forward while looking around
    // must not flip the map. The pages allow all, so this decides.
    allowedOrientations: Orientation.Portrait | Orientation.Landscape | Orientation.LandscapeInverted

    // Construct the singleton at startup (settings, GPS) rather than lazily.
    Component.onCompleted: Backend.ready

    Connections {
        target: typeof AppService !== "undefined" ? AppService : null
        onRaiseRequested: app.activate()
        onUrlRequested: { app.activate(); pageStack.pop(null) }
    }
}
