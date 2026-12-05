/*
 * MapButton — a round icon button floating over the map, with a scrim so
 * it stays legible on any tile colours.
 */
import QtQuick 2.6
import Sailfish.Silica 1.0

IconButton {
    id: button
    width: Theme.itemSizeMedium
    height: Theme.itemSizeMedium
    Rectangle {
        anchors.fill: parent
        radius: width / 2
        z: -1
        color: Theme.rgba(Theme.highlightDimmerColor, 0.85)
        border.width: button.highlighted ? 2 : 0
        border.color: Theme.highlightColor
    }
}
