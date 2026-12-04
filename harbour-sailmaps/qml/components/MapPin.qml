/*
 * MapPin — a teardrop pin standing on a coordinate. It stays upright when
 * the map rotates (counter-rotates against the map's layer).
 */
import QtQuick 2.6

Item {
    id: pin
    property Item map
    property real lat: 0
    property real lon: 0
    property color color: "#e8453c"
    property real size: 32
    property string label: ""
    signal clicked()

    readonly property var _pt: map ? map.layerPoint(lat, lon) : ({ x: 0, y: 0 })
    x: _pt.x
    y: _pt.y
    z: 60
    rotation: map ? map.bearing : 0

    Canvas {
        id: shape
        width: pin.size
        height: pin.size * 1.4
        x: -width / 2
        y: -height
        onPaint: {
            var ctx = getContext("2d")
            ctx.reset()
            var r = width / 2 - 1
            ctx.beginPath()
            ctx.arc(width / 2, r + 1, r, Math.PI * 0.8, Math.PI * 0.2, false)
            ctx.lineTo(width / 2, height)
            ctx.closePath()
            ctx.fillStyle = pin.color
            ctx.fill()
            ctx.lineWidth = 2
            ctx.strokeStyle = "white"
            ctx.stroke()
            ctx.beginPath()
            ctx.arc(width / 2, r + 1, r * 0.38, 0, 2 * Math.PI)
            ctx.fillStyle = "white"
            ctx.fill()
        }
        MouseArea {
            anchors.fill: parent
            anchors.margins: -pin.size / 3
            onClicked: pin.clicked()
        }
    }
    Text {
        visible: pin.label.length > 0
        text: pin.label
        anchors.horizontalCenter: shape.horizontalCenter
        anchors.top: shape.bottom
        font.pixelSize: pin.size * 0.45
        font.bold: true
        color: "#202020"
        style: Text.Outline
        styleColor: "white"
    }
}
