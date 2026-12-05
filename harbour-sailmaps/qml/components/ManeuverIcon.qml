/*
 * ManeuverIcon — the turn arrow for a maneuver type (Providers.MANEUVER_TYPES).
 *
 * Drawn rather than shipped as images: the Sailfish icon theme has no
 * navigation arrows, and a drawn arrow takes the ambience colour like
 * theme icons do. One path per family: a stem from the bottom centre, then
 * a bend whose angle encodes slight/normal/sharp.
 */
import QtQuick 2.6

Canvas {
    id: icon
    property string type: "continue"
    property int exit: 0
    property color color: "white"
    width: 96
    height: 96

    onTypeChanged: requestPaint()
    onColorChanged: requestPaint()
    onExitChanged: requestPaint()

    // Turn angle in degrees, positive to the right.
    readonly property var angles: ({
        "continue": 0, "depart": 0, "merge": 0, "ferry": 0,
        "slight-right": 40, "right": 90, "sharp-right": 135,
        "slight-left": -40, "left": -90, "sharp-left": -135,
        "keep-right": 25, "keep-left": -25
    })

    onPaint: {
        var ctx = getContext("2d")
        ctx.reset()
        var w = width, h = height, s = Math.min(w, h)
        var lw = s * 0.11
        ctx.strokeStyle = color
        ctx.fillStyle = color
        ctx.lineWidth = lw
        ctx.lineCap = "round"
        ctx.lineJoin = "round"

        function head(x, y, ang) {
            // Arrow head at (x, y) pointing along `ang` (radians, 0 = up).
            var len = s * 0.22
            ctx.beginPath()
            ctx.moveTo(x + Math.sin(ang) * len * 0.6, y - Math.cos(ang) * len * 0.6)
            ctx.lineTo(x + Math.sin(ang - 2.4) * len, y - Math.cos(ang - 2.4) * len)
            ctx.lineTo(x + Math.sin(ang + 2.4) * len, y - Math.cos(ang + 2.4) * len)
            ctx.closePath()
            ctx.fill()
        }

        if (type === "arrive" || type === "waypoint") {
            // A flag-like target: ring with a dot.
            ctx.beginPath()
            ctx.arc(w / 2, h * 0.42, s * 0.24, 0, 2 * Math.PI)
            ctx.stroke()
            ctx.beginPath()
            ctx.arc(w / 2, h * 0.42, s * 0.08, 0, 2 * Math.PI)
            ctx.fill()
            ctx.beginPath()
            ctx.moveTo(w / 2, h * 0.66); ctx.lineTo(w / 2, h * 0.9)
            ctx.stroke()
            return
        }
        if (type === "uturn") {
            ctx.beginPath()
            ctx.moveTo(w * 0.62, h * 0.9)
            ctx.lineTo(w * 0.62, h * 0.4)
            ctx.arc(w * 0.46, h * 0.4, s * 0.16, 0, Math.PI, true)
            ctx.lineTo(w * 0.30, h * 0.58)
            ctx.stroke()
            head(w * 0.30, h * 0.68, Math.PI)
            return
        }
        if (type === "roundabout" || type === "roundabout-exit") {
            ctx.beginPath()
            ctx.arc(w / 2, h / 2, s * 0.2, 0, 2 * Math.PI)
            ctx.stroke()
            ctx.beginPath()
            ctx.moveTo(w / 2, h * 0.92); ctx.lineTo(w / 2, h * 0.7)
            ctx.stroke()
            // Exit spoke: exit 1 to the right, then counter-clockwise
            // around (right-hand traffic), clamped to something readable.
            var e = Math.max(1, Math.min(exit || 2, 4))
            var ang = Math.PI / 2 - (e - 1) * (Math.PI / 2)
            var ex = w / 2 + Math.sin(ang) * s * 0.2, ey = h / 2 - Math.cos(ang) * s * 0.2
            var fx = w / 2 + Math.sin(ang) * s * 0.38, fy = h / 2 - Math.cos(ang) * s * 0.38
            ctx.beginPath(); ctx.moveTo(ex, ey); ctx.lineTo(fx, fy); ctx.stroke()
            head(fx, fy, ang)
            if (exit > 0) {
                ctx.font = "bold " + Math.round(s * 0.2) + "px sans-serif"
                ctx.textAlign = "center"
                ctx.textBaseline = "middle"
                ctx.fillText(String(exit), w / 2, h / 2)
            }
            return
        }
        var deg = angles[type] !== undefined ? angles[type] : 0
        var a = deg * Math.PI / 180
        var bx = w / 2, by = h * 0.52             // the bend
        var len2 = s * 0.34
        var tx = bx + Math.sin(a) * len2, ty = by - Math.cos(a) * len2
        ctx.beginPath()
        ctx.moveTo(bx, h * 0.92)
        ctx.lineTo(bx, by)
        ctx.lineTo(tx, ty)
        ctx.stroke()
        head(tx, ty, a)
        if (type === "keep-right" || type === "keep-left") {
            // The road continuing ahead, thinner.
            ctx.lineWidth = lw * 0.5
            ctx.beginPath(); ctx.moveTo(bx, by); ctx.lineTo(bx, h * 0.15); ctx.stroke()
        }
    }
}
