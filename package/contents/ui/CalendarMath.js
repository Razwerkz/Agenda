.pragma library

function atMidnight(date) {
    return new Date(date.getFullYear(), date.getMonth(), date.getDate())
}

function addDays(date, days) {
    return new Date(date.getFullYear(), date.getMonth(), date.getDate() + days)
}

// Rounding keeps a DST day (23 or 25 hours) counting as exactly one day.
function daysBetween(a, b) {
    return Math.round((atMidnight(b).getTime() - atMidnight(a).getTime()) / 86400000)
}

function startOfWeek(date) {
    var day = atMidnight(date)
    return addDays(day, -day.getDay())
}

function monthGridStart(date) {
    return startOfWeek(new Date(date.getFullYear(), date.getMonth(), 1))
}

function monthGridEnd(date) {
    var lastDay = new Date(date.getFullYear(), date.getMonth() + 1, 0)
    return addDays(lastDay, 6 - lastDay.getDay())
}

function weeksForMonth(date) {
    var start = monthGridStart(date)
    var end = monthGridEnd(date)
    var weekCount = Math.floor(daysBetween(start, end) / 7) + 1
    var weeks = []
    for (var i = 0; i < weekCount; i++) {
        weeks.push(addDays(start, i * 7))
    }
    return weeks
}

function isSameDay(a, b) {
    return daysBetween(a, b) === 0
}

function isSameMonth(a, b) {
    return a.getFullYear() === b.getFullYear() && a.getMonth() === b.getMonth()
}
