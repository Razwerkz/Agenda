import QtQuick
import "Style.js" as Style

// Fills a rounded bar/chip with evenly sized color segments whose internal
// boundaries are forward slashes (/), not vertical breaks.
Item {
    id: root

    property var colors: []
    property color fallbackColor: "#039be5"
    property real tintAlpha: 1.0
    property real cornerRadius: 0

    readonly property var palette: colors && colors.length > 0
        ? colors : [fallbackColor]
    readonly property int colorCount: palette.length
    readonly property real seamSlant: {
        if (colorCount <= 1 || width <= 0 || height <= 0) {
            return 0
        }
        var segment = width / colorCount
        return Math.max(0, Math.min(height * 0.28, segment * 0.35))
    }

    function seamTopX(index) {
        return index * (width / colorCount) + seamSlant
    }

    function seamBottomX(index) {
        return index * (width / colorCount) - seamSlant
    }

    function fillStyleFor(color) {
        return tintAlpha < 1.0 ? Style.hexToRgba(color, tintAlpha) : "" + color
    }

    Canvas {
        id: canvas
        anchors.fill: parent
        objectName: "colorBreakCanvas"

        function roundedPath(ctx, w, h, radius) {
            var r = Math.max(0, Math.min(radius, w / 2, h / 2))
            ctx.beginPath()
            ctx.moveTo(r, 0)
            ctx.lineTo(w - r, 0)
            ctx.quadraticCurveTo(w, 0, w, r)
            ctx.lineTo(w, h - r)
            ctx.quadraticCurveTo(w, h, w - r, h)
            ctx.lineTo(r, h)
            ctx.quadraticCurveTo(0, h, 0, h - r)
            ctx.lineTo(0, r)
            ctx.quadraticCurveTo(0, 0, r, 0)
            ctx.closePath()
        }

        onPaint: {
            var ctx = getContext("2d")
            var w = width
            var h = height
            ctx.clearRect(0, 0, w, h)
            if (w <= 0 || h <= 0 || root.colorCount <= 0) {
                return
            }
            ctx.save()
            roundedPath(ctx, w, h, root.cornerRadius)
            ctx.clip()

            var count = root.colorCount
            var slant = root.seamSlant
            for (var i = 0; i < count; i++) {
                var leftTop = i === 0 ? 0 : root.seamTopX(i)
                var leftBottom = i === 0 ? 0 : root.seamBottomX(i)
                var rightTop = i === count - 1 ? w : root.seamTopX(i + 1)
                var rightBottom = i === count - 1 ? w : root.seamBottomX(i + 1)
                ctx.beginPath()
                ctx.moveTo(leftTop, 0)
                ctx.lineTo(rightTop, 0)
                ctx.lineTo(rightBottom, h)
                ctx.lineTo(leftBottom, h)
                ctx.closePath()
                ctx.fillStyle = root.fillStyleFor(root.palette[i])
                ctx.fill()
            }
            ctx.restore()
        }

        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        Component.onCompleted: requestPaint()
    }

    onColorsChanged: canvas.requestPaint()
    onFallbackColorChanged: canvas.requestPaint()
    onTintAlphaChanged: canvas.requestPaint()
    onCornerRadiusChanged: canvas.requestPaint()
}
