/*
 * PlacePanel — the bottom sheet for a selected place: name, address,
 * distance from here, and the actions CoMaps puts there (route, save,
 * details).
 */
import QtQuick 2.6
import Sailfish.Silica 1.0
import "../api"
import "../api/Db.js" as Db
import "../js/Geo.js" as Geo

Rectangle {
    id: panel
    property var place: null
    signal routeRequested()
    signal detailsRequested()
    signal closed()

    // Re-read when the place changes or a bookmark is added/removed.
    property int _rev: 0
    readonly property var bookmark: { _rev; return place ? Db.bookmarkAt(place.lat, place.lon) : null }

    height: content.height + 2 * Theme.paddingLarge
    color: Theme.rgba(Theme.highlightDimmerColor, 0.95)

    MouseArea { anchors.fill: parent }   // do not let taps through to the map

    Column {
        id: content
        x: Theme.horizontalPageMargin
        y: Theme.paddingLarge
        width: parent.width - 2 * Theme.horizontalPageMargin
        spacing: Theme.paddingSmall

        Item {
            width: parent.width
            height: Math.max(title.height, close.height)
            Label {
                id: title
                width: parent.width - close.width
                text: panel.place ? panel.place.name : ""
                font.pixelSize: Theme.fontSizeLarge
                color: Theme.highlightColor
                wrapMode: Text.Wrap
                maximumLineCount: 2
            }
            IconButton {
                id: close
                anchors.right: parent.right
                icon.source: "image://theme/icon-m-clear"
                onClicked: panel.closed()
            }
        }
        Label {
            width: parent.width
            visible: text.length > 0
            text: panel.place ? panel.place.label : ""
            color: Theme.secondaryColor
            font.pixelSize: Theme.fontSizeSmall
            wrapMode: Text.Wrap
        }
        Label {
            visible: Backend.hasPosition && !!panel.place
            text: panel.place && Backend.hasPosition
                  ? qsTr("%1 away").arg(Geo.formatDistance(Geo.distance({ lat: Backend.lat, lon: Backend.lon }, panel.place),
                                                          Backend.settings.units))
                  : ""
            color: Theme.secondaryColor
            font.pixelSize: Theme.fontSizeSmall
        }
        Item { width: 1; height: Theme.paddingSmall }
        Row {
            spacing: Theme.paddingMedium
            Button {
                text: qsTr("Route")
                enabled: Backend.hasPosition && !Backend.routing
                onClicked: panel.routeRequested()
            }
            Button {
                text: panel.bookmark ? qsTr("Saved") : qsTr("Save")
                onClicked: {
                    if (panel.bookmark) { Db.removeBookmark(panel.bookmark.id) }
                    else Db.addBookmark({ name: panel.place.name, lat: panel.place.lat, lon: panel.place.lon,
                                          category: "", note: panel.place.label || "" })
                    panel._rev++
                }
            }
            Button {
                text: qsTr("Details")
                onClicked: panel.detailsRequested()
            }
        }
        // Routes start from here, so they need a position.
        Label {
            width: parent.width
            visible: text.length > 0
            text: Backend.gpsStatus
            color: Theme.secondaryHighlightColor
            font.pixelSize: Theme.fontSizeExtraSmall
            wrapMode: Text.Wrap
        }
    }
}
