/*
 * RouteLine — a polyline drawn on a MapView (route, recorded track).
 *
 * Repainting a Canvas with a 5000-vertex route on every frame of a pan would
 * cost far more than the tiles. Instead the canvas is painted for one view
 * (refC0, refK) and, while the map moves, only translated and scaled to
 * match; a real repaint follows once the view settles (or immediately when
 * the drift gets large enough to show blur or edges).
 *
 * Place it inside a MapView: MapView { RouteLine { map: theMap; points: … } }
 */
import QtQuick 2.6
import "../js/Geo.js" as Geo

Canvas {
    id: line
    property Item map
    property var points: []
    property color color: "#3d8bff"
    property color casingColor: Qt.rgba(0, 0, 0, 0.45)
    property real lineWidth: 6
    // Distance already travelled, drawn dimmed (navigation progress).
    property real travelled: 0
    property var cum: null

    // The view this canvas was last painted for.
    property var refC0: ({ x: 0, y: 0 })
    property real refK: 1

    anchors.fill: parent
    renderStrategy: Canvas.Threaded
    visible: points && points.length > 1

    readonly property real _scale: map && refK > 0 ? map.k / refK : 1
    transform: [
        Scale { origin.x: line.width / 2; origin.y: line.height / 2; xScale: line._scale; yScale: line._scale },
        Translate {
            x: line.map ? (line.refC0.x - line.map.c0.x) * line.map.k : 0
            y: line.map ? (line.refC0.y - line.map.c0.y) * line.map.k : 0
        }
    ]

    function scheduleRepaint() {
        if (!map) return
        // Large drift: repaint now rather than show a stretched line.
        var drift = Math.abs(_scale - 1) > 0.5 ||
                    Math.abs((refC0.x - map.c0.x) * map.k) > width / 4 ||
                    Math.abs((refC0.y - map.c0.y) * map.k) > height / 4
        if (drift) { settle.stop(); requestPaint() }
        else settle.restart()
    }
    Timer { id: settle; interval: 120; onTriggered: line.requestPaint() }
    Connections {
        target: line.map
        onC0Changed: line.scheduleRepaint()
        onKChanged: line.scheduleRepaint()
    }
    onPointsChanged: { cum = points && points.length > 1 ? Geo.cumulative(points) : null; requestPaint() }
    onTravelledChanged: settle.restart()
    onWidthChanged: requestPaint()

    onPaint: {
        var ctx = getContext("2d")
        ctx.reset()
        if (!map || !points || points.length < 2) return
        refC0 = map.c0
        refK = map.k
        var w = width / 2, h = height / 2, c0 = map.c0, k = map.k
        // Screen points, dropping vertices under 2 px from the previous one.
        var xs = [], ys = [], along = []
        var lastX = 1e9, lastY = 1e9
        for (var i = 0; i < points.length; i++) {
            var p = Geo.project(points[i].lat, points[i].lon, 0, 256)
            var x = w + (p.x - c0.x) * k, y = h + (p.y - c0.y) * k
            if (i > 0 && i < points.length - 1 && Math.abs(x - lastX) + Math.abs(y - lastY) < 2) continue
            xs.push(x); ys.push(y); along.push(cum ? cum[i] : 0)
            lastX = x; lastY = y
        }
        function stroke(from, to, style, width) {
            if (to - from < 1) return
            ctx.beginPath()
            ctx.moveTo(xs[from], ys[from])
            for (var j = from + 1; j <= to; j++) ctx.lineTo(xs[j], ys[j])
            ctx.strokeStyle = style
            ctx.lineWidth = width
            ctx.lineCap = "round"
            ctx.lineJoin = "round"
            ctx.stroke()
        }
        var split = 0
        if (travelled > 0) while (split < along.length - 1 && along[split + 1] <= travelled) split++
        var last = xs.length - 1
        stroke(0, last, casingColor, lineWidth + 4)
        if (split > 0) stroke(0, split + 1 > last ? last : split + 1, Qt.rgba(color.r, color.g, color.b, 0.35), lineWidth)
        stroke(split, last, color, lineWidth)
    }
}
