/* RouteStepsPage — the route as a list of maneuvers. */
import QtQuick 2.6
import Sailfish.Silica 1.0
import "../api"
import "../components"
import "../js/Geo.js" as Geo

Page {
    allowedOrientations: Orientation.All
    SilicaListView {
        id: list
        anchors.fill: parent
        header: PageHeader {
            title: qsTr("Route")
            description: Backend.route ? Geo.formatDistance(Backend.route.length, Backend.settings.units) + " · "
                                         + Geo.formatDuration(Backend.route.duration) : ""
        }
        model: Backend.route ? Backend.route.maneuvers : []
        delegate: ListItem {
            contentHeight: Math.max(Theme.itemSizeSmall, text.height + 2 * Theme.paddingSmall)
            ManeuverIcon {
                id: icon
                x: Theme.horizontalPageMargin
                width: Theme.iconSizeMedium
                height: width
                anchors.verticalCenter: parent.verticalCenter
                type: modelData.type
                exit: modelData.exit
                color: Theme.highlightColor
            }
            Column {
                id: text
                anchors { left: icon.right; leftMargin: Theme.paddingLarge; right: parent.right
                          rightMargin: Theme.horizontalPageMargin; verticalCenter: parent.verticalCenter }
                Label { width: parent.width; text: modelData.instruction; wrapMode: Text.Wrap }
                Label {
                    visible: modelData.length > 0
                    text: Geo.formatDistance(modelData.length, Backend.settings.units)
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryColor
                }
            }
        }
        VerticalScrollDecorator {}
    }
}
