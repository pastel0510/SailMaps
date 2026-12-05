/*
 * RoutePanel — route preview: travel mode, length and time, and Start.
 */
import QtQuick 2.6
import Sailfish.Silica 1.0
import "../api"
import "../js/Geo.js" as Geo

Rectangle {
    id: panel
    signal startRequested()
    signal profileRequested(string profile)
    signal cleared()
    signal stepsRequested()

    readonly property var route: Backend.route
    height: content.height + 2 * Theme.paddingLarge
    color: Theme.rgba(Theme.highlightDimmerColor, 0.95)

    MouseArea { anchors.fill: parent }

    Column {
        id: content
        x: Theme.horizontalPageMargin
        y: Theme.paddingLarge
        width: parent.width - 2 * Theme.horizontalPageMargin
        spacing: Theme.paddingMedium

        Item {
            width: parent.width
            height: Math.max(summary.height, clear.height)
            Column {
                id: summary
                width: parent.width - clear.width
                Label {
                    text: panel.route ? Geo.formatDuration(panel.route.duration) : ""
                    font.pixelSize: Theme.fontSizeExtraLarge
                    color: Theme.highlightColor
                }
                Label {
                    text: panel.route
                          ? qsTr("%1 · arrive %2").arg(Geo.formatDistance(panel.route.length, Backend.settings.units))
                                                  .arg(Qt.formatTime(new Date(Date.now() + panel.route.duration * 1000), "hh:mm"))
                          : ""
                    color: Theme.secondaryColor
                }
            }
            IconButton {
                id: clear
                anchors.right: parent.right
                icon.source: "image://theme/icon-m-clear"
                onClicked: panel.cleared()
            }
        }

        // Travel mode. Text, not icons: the theme has no car/bike/walk glyphs.
        Row {
            spacing: Theme.paddingSmall
            Repeater {
                model: [ { id: "car", label: qsTr("Car") },
                         { id: "bicycle", label: qsTr("Bicycle") },
                         { id: "foot", label: qsTr("Walk") } ]
                delegate: Button {
                    text: modelData.label
                    // An explicit width: Silica's Button does not stretch to
                    // preferredWidth (seen with the real Silica, test/silica-run).
                    width: (content.width - 2 * Theme.paddingSmall) / 3
                    // The chosen mode in the ambience highlight colour.
                    color: Backend.routeProfile === modelData.id ? Theme.highlightColor : Theme.primaryColor
                    onClicked: if (Backend.routeProfile !== modelData.id) panel.profileRequested(modelData.id)
                }
            }
        }

        Row {
            spacing: Theme.paddingMedium
            Button {
                width: (content.width - Theme.paddingMedium) / 2
                text: qsTr("Start")
                enabled: !!panel.route && !Backend.routing
                onClicked: panel.startRequested()
            }
            Button {
                width: (content.width - Theme.paddingMedium) / 2
                text: qsTr("Steps")
                enabled: !!panel.route
                onClicked: panel.stepsRequested()
            }
        }
    }
}
