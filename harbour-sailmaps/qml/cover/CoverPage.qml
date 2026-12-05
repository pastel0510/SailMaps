/*
 * CoverPage — the live cover. While navigating it is a tiny turn-by-turn
 * display (arrow, distance, street), readable from the home screen; else the
 * app name and, with a route, its summary. Binds to Backend only.
 */
import QtQuick 2.6
import Sailfish.Silica 1.0
import "../api"
import "../components"
import "../js/Geo.js" as Geo

CoverBackground {
    readonly property var snap: Backend.snapshot
    readonly property var man: snap ? snap.maneuver : null

    Column {
        visible: Backend.navigating && !!parent.man
        anchors.centerIn: parent
        width: parent.width - 2 * Theme.paddingLarge
        spacing: Theme.paddingSmall
        ManeuverIcon {
            anchors.horizontalCenter: parent.horizontalCenter
            width: parent.width * 0.5
            height: width
            type: man ? man.type : "continue"
            exit: man ? man.exit : 0
            color: Theme.highlightColor
        }
        Label {
            anchors.horizontalCenter: parent.horizontalCenter
            text: snap ? Geo.formatDistance(snap.distanceToManeuver, Backend.settings.units) : ""
            font.pixelSize: Theme.fontSizeLarge
            color: Theme.highlightColor
        }
        Label {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: man ? (man.street || man.instruction) : ""
            wrapMode: Text.Wrap
            maximumLineCount: 2
            font.pixelSize: Theme.fontSizeSmall
        }
        Label {
            anchors.horizontalCenter: parent.horizontalCenter
            text: snap ? Geo.formatDuration(snap.remainingTime) : ""
            font.pixelSize: Theme.fontSizeExtraSmall
            color: Theme.secondaryColor
        }
    }

    CoverPlaceholder {
        visible: !Backend.navigating
        text: Backend.route
              ? Geo.formatDistance(Backend.route.length, Backend.settings.units) + "\n" + Geo.formatDuration(Backend.route.duration)
              : "SailMaps"
        icon.source: "/usr/share/icons/hicolor/86x86/apps/harbour-sailmaps.png"
    }

    CoverActionList {
        enabled: Backend.navigating
        CoverAction {
            iconSource: "image://theme/icon-cover-cancel"
            onTriggered: Backend.stopNavigation()
        }
    }
}
