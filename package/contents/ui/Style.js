.pragma library

var white = "#ffffff"
var muted = "rgba(255, 255, 255, 0.48)"
var line = "rgba(255, 255, 255, 0.12)"
var glass = "rgba(18, 18, 20, 0.96)"
var glassBorder = "rgba(255, 255, 255, 0.16)"

var TARGET_WIDTH = 1440

function scale(width) {
    return Math.max(0, width) / TARGET_WIDTH
}

function px(width, value) {
    return Math.round(value * scale(width))
}

function hexToRgba(hex, alpha) {
    if (typeof hex !== "string") {
        return hex
    }
    var value = hex.charAt(0) === "#" ? hex.substring(1) : hex
    var r
    var g
    var b
    if (value.length === 3) {
        r = parseInt(value.charAt(0) + value.charAt(0), 16)
        g = parseInt(value.charAt(1) + value.charAt(1), 16)
        b = parseInt(value.charAt(2) + value.charAt(2), 16)
    } else if (value.length === 6) {
        r = parseInt(value.substring(0, 2), 16)
        g = parseInt(value.substring(2, 4), 16)
        b = parseInt(value.substring(4, 6), 16)
    } else {
        return hex
    }
    if (isNaN(r) || isNaN(g) || isNaN(b)) {
        return hex
    }
    return "rgba(" + r + ", " + g + ", " + b + ", " + alpha + ")"
}
