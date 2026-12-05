/*
 * NavigationBanner — the next maneuver at the top of the map during
 * navigation: arrow, distance, instruction, and "then …" when the following
 * maneuver comes right after.
 */
import QtQuick 2.6
import Sailfish.Silica 1.0
import "../js/Geo.js" as Geo

Rectangle {
    id: banner
    property var snapshot: null
    property string units: "metric"
    property bool offRoute: snapshot ? snapshot.offRoute : false
    property bool rerouting: false

    readonly property var maneuver: snapshot ? snapshot.maneuver : null

    color: Theme.rgba(Theme.highlightDimmerColor, 0.92)
    height: column.height + 2 * Theme.paddingMedium
    radius: Theme.paddingSmall

    Row {
        id: row
        x: Theme.horizontalPageMargin
        y: Theme.paddingMedium
        width: parent.width - 2 * Theme.horizontalPageMargin
        spacing: Theme.paddingLarge

        ManeuverIcon {
            id: arrow
            width: Theme.itemSizeMedium
            height: Theme.itemSizeMedium
            type: banner.maneuver ? banner.maneuver.type : "continue"
            exit: banner.maneuver ? banner.maneuver.exit : 0
            color: Theme.highlightColor
            anchors.verticalCenter: parent.verticalCenter
        }

        Column {
            id: column
            width: row.width - arrow.width - row.spacing

            Label {
                width: parent.width
                text: banner.offRoute || banner.rerouting
                      ? qsTr("Recalculating…")
                      : (banner.snapshot ? Geo.formatDistance(banner.snapshot.distanceToManeuver, banner.units) : "")
                font.pixelSize: Theme.fontSizeExtraLarge
                color: Theme.highlightColor
            }
            Label {
                width: parent.width
                text: banner.maneuver ? banner.maneuver.instruction : ""
                wrapMode: Text.Wrap
                maximumLineCount: 3
                font.pixelSize: Theme.fontSizeMedium
                color: Theme.primaryColor
            }
            Label {
                width: parent.width
                visible: !!(banner.snapshot && banner.snapshot.thenManeuver)
                text: visible ? qsTr("Then: %1").arg(banner.snapshot.thenManeuver.instruction) : ""
                truncationMode: TruncationMode.Fade
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.secondaryColor
            }
        }
    }
}
