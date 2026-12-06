import QtQuick

// Small sunrise/sunset glyph: a sun with an up/down arrow.
Item {
    id: root

    property bool sunrise: true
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

        onPaint: {
            var ctx = getContext("2d")
            var w = width
            var h = height
            ctx.clearRect(0, 0, w, h)
            if (w < 3 || h < 3) {
                return
            }
            ctx.strokeStyle = "" + theme.foreground
            ctx.lineWidth = Math.max(1, w * 0.09)
            ctx.lineCap = "round"
            ctx.lineJoin = "round"

            var cx = w * 0.38
            var cy = h * 0.5
            var radius = w * 0.2
            ctx.beginPath()
            ctx.arc(cx, cy, radius, 0, Math.PI * 2)
            ctx.stroke()
            for (var i = 0; i < 8; i++) {
                var angle = i * Math.PI / 4
                ctx.beginPath()
                ctx.moveTo(cx + Math.cos(angle) * radius * 1.35,
                           cy + Math.sin(angle) * radius * 1.35)
                ctx.lineTo(cx + Math.cos(angle) * radius * 1.75,
                           cy + Math.sin(angle) * radius * 1.75)
                ctx.stroke()
            }

            var ax = w * 0.84
            ctx.beginPath()
            ctx.moveTo(ax, h * 0.15)
            ctx.lineTo(ax, h * 0.85)
            ctx.stroke()
            ctx.beginPath()
            if (root.sunrise) {
                ctx.moveTo(ax - w * 0.12, h * 0.3)
                ctx.lineTo(ax, h * 0.14)
                ctx.lineTo(ax + w * 0.12, h * 0.3)
            } else {
                ctx.moveTo(ax - w * 0.12, h * 0.7)
                ctx.lineTo(ax, h * 0.86)
                ctx.lineTo(ax + w * 0.12, h * 0.7)
            }
            ctx.stroke()
        }
    }

    onSunriseChanged: canvas.repaint()
    onDarkModeChanged: canvas.repaint()
    onWidthChanged: canvas.repaint()
    onHeightChanged: canvas.repaint()
    Component.onCompleted: canvas.repaint()
}
