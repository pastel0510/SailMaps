/*
 * PositionMarker — the "you are here" marker on a MapView, drawn as CoMaps
 * does:
 *   - moving (heading known): a large arrow pointing the way you go;
 *   - standing: a dot, with a light beam towards where the phone points
 *     (`beam`, from the compass) when that is known;
 *   - an accuracy circle around either.
 * Lives in the map's (north-up) layer, so `heading` and `beam` are plain
 * compass bearings and map rotation is applied by the layer for free.
 */
import QtQuick 2.6

Item {
    id: marker
    property Item map
    property real lat: 0
    property real lon: 0
    property real accuracy: -1        // metres; < 0 hides the circle
    property real heading: NaN        // direction of travel; NaN: not moving
    property real beam: NaN           // where the phone points; NaN hides the beam
    property color color: "#3d8bff"
    property real size: 18            // the dot's diameter; the arrow is bigger

    readonly property bool moving: !isNaN(heading)
    readonly property var _pt: map ? map.layerPoint(lat, lon) : ({ x: 0, y: 0 })
    x: _pt.x
    y: _pt.y
    width: 0
    height: 0
    z: 50
    onColorChanged: { arrow.requestPaint(); beamCanvas.requestPaint() }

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

    // The beam: a fading wedge of about 70 degrees, from the dot outwards.
    Canvas {
        id: beamCanvas
        visible: !marker.moving && !isNaN(marker.beam)
        width: marker.size * 7
        height: marker.size * 7
        x: -width / 2
        y: -height / 2
        rotation: isNaN(marker.beam) ? 0 : marker.beam
        onPaint: {
            var ctx = getContext("2d")
            ctx.reset()
            var c = width / 2
            var g = ctx.createRadialGradient(c, c, 0, c, c, c)
            g.addColorStop(0, Qt.rgba(marker.color.r, marker.color.g, marker.color.b, 0.55))
            g.addColorStop(1, Qt.rgba(marker.color.r, marker.color.g, marker.color.b, 0))
            ctx.beginPath()
            ctx.moveTo(c, c)
            // Canvas angles start at 3 o'clock; the beam points up (north).
            ctx.arc(c, c, c, -Math.PI / 2 - 0.6, -Math.PI / 2 + 0.6, false)
            ctx.closePath()
            ctx.fillStyle = g
            ctx.fill()
        }
    }

    // The arrow: a broad chevron with a white edge, CoMaps' "navigation"
    // marker, pointing up before it is turned to the heading.
    Canvas {
        id: arrow
        visible: marker.moving
        width: marker.size * 2.6
        height: marker.size * 2.6
        x: -width / 2
        y: -height / 2
        rotation: marker.moving ? marker.heading : 0
        onPaint: {
            var ctx = getContext("2d")
            ctx.reset()
            var w = width, h = height, e = Math.max(2, marker.size / 6)
            ctx.beginPath()
            ctx.moveTo(w / 2, e)                 // tip
            ctx.lineTo(w - e * 1.5, h - e)       // right corner
            ctx.lineTo(w / 2, h * 0.72)          // notch
            ctx.lineTo(e * 1.5, h - e)           // left corner
            ctx.closePath()
            ctx.lineJoin = "round"
            ctx.lineWidth = e * 1.6
            ctx.strokeStyle = "white"
            ctx.stroke()
            ctx.fillStyle = marker.color
            ctx.fill()
        }
    }

    Rectangle {
        visible: !marker.moving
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
