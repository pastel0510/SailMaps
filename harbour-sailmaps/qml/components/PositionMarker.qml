/*
 * PositionMarker — the "you are here" dot on a MapView: an accuracy circle,
 * a dot, and a heading arrow when the direction of travel is known.
 * Lives in the map's (north-up) layer, so `heading` is a plain compass
 * bearing and map rotation is applied by the layer for free.
 */
import QtQuick 2.6

Item {
    id: marker
    property Item map
    property real lat: 0
    property real lon: 0
    property real accuracy: -1        // metres; < 0 hides the circle
    property real heading: NaN        // degrees; NaN hides the arrow
    property color color: "#3d8bff"
    property real size: 18

    readonly property var _pt: map ? map.layerPoint(lat, lon) : ({ x: 0, y: 0 })
    x: _pt.x
    y: _pt.y
    width: 0
    height: 0
    z: 50

    Rectangle {
        // The accuracy radius in pixels, at the current zoom.
        readonly property real r: marker.map && marker.accuracy > 0
                                  ? marker.accuracy / marker.map.metersPerPixel : 0
        visible: r > marker.size
        width: 2 * r
        height: 2 * r
        radius: r
        x: -r
        y: -r
        color: Qt.rgba(marker.color.r, marker.color.g, marker.color.b, 0.15)
        border.color: Qt.rgba(marker.color.r, marker.color.g, marker.color.b, 0.5)
        border.width: 1
    }

    Canvas {
        id: arrow
        visible: !isNaN(marker.heading)
        width: marker.size * 3
        height: marker.size * 3
        x: -width / 2
        y: -height / 2
        rotation: isNaN(marker.heading) ? 0 : marker.heading
        onPaint: {
            var ctx = getContext("2d")
            ctx.reset()
            var c = width / 2, s = marker.size
            ctx.beginPath()
            ctx.moveTo(c, c - 1.45 * s)
            ctx.lineTo(c + 0.6 * s, c - 0.7 * s)
            ctx.lineTo(c - 0.6 * s, c - 0.7 * s)
            ctx.closePath()
            ctx.fillStyle = marker.color
            ctx.fill()
        }
    }

    Rectangle {
        width: marker.size
        height: marker.size
        radius: width / 2
        x: -width / 2
        y: -height / 2
        color: marker.color
        border.color: "white"
        border.width: Math.max(2, marker.size / 6)
    }
}
