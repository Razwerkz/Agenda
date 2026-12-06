.pragma library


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

// Event bars keep their Google calendar color in both themes; pick black or
// white text from the bar's luminance so every calendar stays readable.
function contrastColor(hex) {
    if (typeof hex !== "string") {
        return "#ffffff"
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
        return "#ffffff"
    }
    if (isNaN(r) || isNaN(g) || isNaN(b)) {
        return "#ffffff"
    }
    var luminance = (0.2126 * r + 0.7152 * g + 0.0722 * b) / 255
    return luminance > 0.55 ? "#111111" : "#ffffff"
}
