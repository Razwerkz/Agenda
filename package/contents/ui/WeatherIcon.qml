import QtQuick
import "Style.js" as Style

// Small monochrome weather glyphs drawn in the HUD foreground color.
Item {
    id: root

    property string condition: ""
    property bool darkMode: true

    AgendaTheme {
        id: theme
        darkMode: root.darkMode
    }

    Canvas {
        id: canvas
        anchors.fill: parent

        function repaint() {
            requestPaint()
        }

        function drawSun(ctx, cx, cy, radius) {
            ctx.beginPath()
            ctx.arc(cx, cy, radius, 0, Math.PI * 2)
            ctx.stroke()
            for (var i = 0; i < 8; i++) {
                var angle = i * Math.PI / 4
                ctx.beginPath()
                ctx.moveTo(cx + Math.cos(angle) * radius * 1.35,
                           cy + Math.sin(angle) * radius * 1.35)
                ctx.lineTo(cx + Math.cos(angle) * radius * 1.8,
                           cy + Math.sin(angle) * radius * 1.8)
                ctx.stroke()
            }
        }

        function drawCloud(ctx, cx, cy, scale) {
            ctx.beginPath()
            ctx.arc(cx - scale * 0.28, cy, scale * 0.28, 0, Math.PI * 2)
            ctx.arc(cx, cy - scale * 0.18, scale * 0.36, 0, Math.PI * 2)
            ctx.arc(cx + scale * 0.32, cy, scale * 0.26, 0, Math.PI * 2)
            ctx.moveTo(cx - scale * 0.55, cy + scale * 0.2)
            ctx.lineTo(cx + scale * 0.55, cy + scale * 0.2)
            ctx.stroke()
        }

        onPaint: {
            var ctx = getContext("2d")
            var w = width
            var h = height
            ctx.clearRect(0, 0, w, h)
            if (w < 3 || h < 3) {
                return
            }
            ctx.strokeStyle = "" + theme.foreground
            ctx.fillStyle = "" + theme.foreground
            ctx.lineWidth = Math.max(1, w * 0.075)
            ctx.lineCap = "round"
            ctx.lineJoin = "round"

            var cx = w / 2
            var cy = h / 2
            var scale = w * 0.27

            if (root.condition === "clear") {
                drawSun(ctx, cx, cy, scale * 0.9)
            } else if (root.condition === "partly") {
                drawSun(ctx, w * 0.36, h * 0.34, w * 0.15)
                drawCloud(ctx, w * 0.57, h * 0.62, w * 0.32)
            } else if (root.condition === "cloudy") {
                drawCloud(ctx, cx, cy, scale * 1.35)
            } else if (root.condition === "fog") {
                for (var i = 0; i < 3; i++) {
                    ctx.beginPath()
                    ctx.moveTo(w * 0.15, h * (0.34 + i * 0.16))
                    ctx.lineTo(w * 0.85, h * (0.34 + i * 0.16))
                    ctx.stroke()
                }
            } else if (root.condition === "drizzle" || root.condition === "rain") {
                drawCloud(ctx, cx, h * 0.4, scale)
                for (var j = 0; j < 3; j++) {
                    ctx.beginPath()
                    ctx.moveTo(w * (0.28 + j * 0.2), h * 0.7)
                    ctx.lineTo(w * (0.22 + j * 0.2), h * 0.9)
                    ctx.stroke()
                }
            } else if (root.condition === "snow") {
                drawCloud(ctx, cx, h * 0.4, scale)
                for (var k = 0; k < 3; k++) {
                    var x = w * (0.28 + k * 0.2)
                    ctx.beginPath()
                    ctx.moveTo(x - w * 0.07, h * 0.78)
                    ctx.lineTo(x + w * 0.07, h * 0.78)
                    ctx.moveTo(x, h * 0.71)
                    ctx.lineTo(x, h * 0.85)
                    ctx.stroke()
                }
            } else if (root.condition === "thunder") {
                drawCloud(ctx, cx, h * 0.38, scale)
                ctx.beginPath()
                ctx.moveTo(w * 0.52, h * 0.62)
                ctx.lineTo(w * 0.4, h * 0.82)
                ctx.lineTo(w * 0.53, h * 0.8)
                ctx.lineTo(w * 0.46, h * 0.96)
                ctx.lineTo(w * 0.66, h * 0.72)
                ctx.lineTo(w * 0.53, h * 0.74)
                ctx.closePath()
                ctx.stroke()
            } else {
                drawCloud(ctx, cx, cy, scale * 1.25)
            }
        }
    }

    onConditionChanged: canvas.repaint()
    onDarkModeChanged: canvas.repaint()
    onWidthChanged: canvas.repaint()
    onHeightChanged: canvas.repaint()
    Component.onCompleted: canvas.repaint()
}
