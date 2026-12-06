import QtQuick
import QtQuick.Controls as QQC2

Item {
    id: root

    property string phase: ""
    property string tooltipText: ""
    property bool darkMode: true

    AgendaTheme {
        id: theme
        darkMode: root.darkMode
    }

    readonly property var phaseNames: [
        "new", "waxing-crescent", "first-quarter", "waxing-gibbous",
        "full", "waning-gibbous", "last-quarter", "waning-crescent"
    ]
    readonly property int phaseIndex: phaseNames.indexOf(phase)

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

            var radius = Math.min(w, h) / 2
            var cx = w / 2
            var cy = h / 2
            var index = root.phaseIndex
            if (radius <= 0 || index < 0) {
                return
            }

            // Light disc.
            ctx.beginPath()
            ctx.arc(cx, cy, radius, 0, Math.PI * 2)
            ctx.fillStyle = "" + theme.moonLit
            ctx.fill()

            // Dark overlay offset per phase; the light remainder is the lit limb.
            ctx.save()
            ctx.beginPath()
            ctx.arc(cx, cy, radius, 0, Math.PI * 2)
            ctx.clip()
            ctx.fillStyle = "" + theme.moonDark

            if (index === 0) {
                ctx.beginPath()
                ctx.arc(cx, cy, radius, 0, Math.PI * 2)
                ctx.fill()
            } else if (index === 2) {
                ctx.fillRect(cx - radius, cy - radius, radius, radius * 2)
            } else if (index === 4) {
                // Full moon: no overlay.
            } else if (index === 6) {
                ctx.fillRect(cx, cy - radius, radius, radius * 2)
            } else {
                var offset = 0
                if (index === 1) {
                    offset = -0.55 * radius
                } else if (index === 3) {
                    offset = -1.55 * radius
                } else if (index === 5) {
                    offset = 1.55 * radius
                } else {
                    offset = 0.55 * radius
                }
                ctx.beginPath()
                ctx.arc(cx + offset, cy, radius, 0, Math.PI * 2)
                ctx.fill()
            }
            ctx.restore()

            // Keep the new moon readable as a faint ring on dark wallpapers.
            ctx.beginPath()
            ctx.arc(cx, cy, radius - 0.5, 0, Math.PI * 2)
            ctx.strokeStyle = "" + theme.moonRing
            ctx.lineWidth = Math.max(1, radius * 0.1)
            ctx.stroke()
        }
    }

    HoverHandler {
        id: hoverHandler
    }

    QQC2.ToolTip {
        objectName: "moonTooltip"
        visible: hoverHandler.hovered && root.tooltipText !== ""
        text: root.tooltipText
        delay: 400
    }

    onPhaseChanged: canvas.repaint()
    onDarkModeChanged: canvas.repaint()
    onWidthChanged: canvas.repaint()
    onHeightChanged: canvas.repaint()
    Component.onCompleted: canvas.repaint()
}
