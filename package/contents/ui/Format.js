.pragma library

var WEEKDAYS = [
    "Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"
]

var MONTHS = [
    "January", "February", "March", "April", "May", "June",
    "July", "August", "September", "October", "November", "December"
]

function pad2(value) {
    return value < 10 ? "0" + value : "" + value
}

function pad4(value) {
    var text = "" + value
    while (text.length < 4) {
        text = "0" + text
    }
    return text
}

function header(date) {
    return WEEKDAYS[date.getDay()] + " - " + MONTHS[date.getMonth()] + " "
        + pad2(date.getDate()) + ", " + date.getFullYear()
}

function clock(date) {
    return pad4(date.getFullYear()) + pad2(date.getMonth() + 1) + pad2(date.getDate())
        + " " + pad2(date.getHours()) + pad2(date.getMinutes()) + pad2(date.getSeconds())
}

// User-editable clock line. Uses Qt's date/time format tokens; an empty
// pattern keeps the original compact timestamp.
function customClock(date, pattern) {
    var text = (pattern === null || pattern === undefined)
        ? "" : ("" + pattern).trim()
    if (text === "") {
        return clock(date)
    }
    return Qt.formatDateTime(date, text)
}

function time(date) {
    return pad2(date.getHours()) + ":" + pad2(date.getMinutes())
}

function isoDate(date) {
    return date.getFullYear() + "-" + pad2(date.getMonth() + 1) + "-" + pad2(date.getDate())
}

function parseISODate(text) {
    if (!text) {
        return null
    }
    var parts = ("" + text).split("-")
    if (parts.length !== 3) {
        return null
    }
    var year = parseInt(parts[0], 10)
    var month = parseInt(parts[1], 10)
    var day = parseInt(parts[2], 10)
    if (isNaN(year) || isNaN(month) || isNaN(day)) {
        return null
    }
    return new Date(year, month - 1, day)
}
