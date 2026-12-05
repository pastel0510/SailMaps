/*
 * NavigationBar — bottom of the screen while navigating: time and distance
 * left, arrival time, current speed, and stop / re-centre.
 */
import QtQuick 2.6
import Sailfish.Silica 1.0
import "../js/Geo.js" as Geo

Rectangle {
    id: bar
    property var snapshot: null
    property string units: "metric"
    property real speed: -1
    property bool recenterVisible: false
    signal stopRequested()
    signal recenterRequested()

    height: Theme.itemSizeLarge
    color: Theme.rgba(Theme.highlightDimmerColor, 0.95)

    MouseArea { anchors.fill: parent }

    Column {
        anchors { left: parent.left; leftMargin: Theme.horizontalPageMargin; verticalCenter: parent.verticalCenter }
        Label {
            text: bar.snapshot ? Geo.formatDuration(bar.snapshot.remainingTime) : ""
            font.pixelSize: Theme.fontSizeLarge
            color: Theme.highlightColor
        }
        Label {
            text: bar.snapshot
                  ? qsTr("%1 · %2").arg(Geo.formatDistance(bar.snapshot.remainingDistance, bar.units))
                                   .arg(Qt.formatTime(new Date(Date.now() + bar.snapshot.remainingTime * 1000), "hh:mm"))
                  : ""
            font.pixelSize: Theme.fontSizeSmall
            color: Theme.secondaryColor
        }
    }

    Label {
        anchors.centerIn: parent
        visible: bar.speed >= 0
        text: Geo.formatSpeed(bar.speed, bar.units)
        font.pixelSize: Theme.fontSizeMedium
        color: Theme.primaryColor
    }

    Row {
        anchors { right: parent.right; rightMargin: Theme.horizontalPageMargin; verticalCenter: parent.verticalCenter }
        IconButton {
            visible: bar.recenterVisible
            icon.source: "image://theme/icon-m-whereami"
            onClicked: bar.recenterRequested()
        }
        IconButton {
            icon.source: "image://theme/icon-m-clear"
            onClicked: bar.stopRequested()
        }
    }
}
