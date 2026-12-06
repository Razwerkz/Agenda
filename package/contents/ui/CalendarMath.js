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

function parseDateOnly(text) {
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

function parseDateTime(text) {
    if (!text) {
        return null
    }
    var parsed = new Date(text)
    if (isNaN(parsed.getTime())) {
        return null
    }
    return parsed
}

function eventIsAllDay(event) {
    if (!event) {
        return false
    }
    if (event.allDay === true) {
        return true
    }
    return !!(event.start && event.start.date)
}

function eventStartDay(event) {
    if (!event || !event.start) {
        return null
    }
    if (event.start.date) {
        return parseDateOnly(event.start.date)
    }
    if (event.start.dateTime) {
        var start = parseDateTime(event.start.dateTime)
        return start ? atMidnight(start) : null
    }
    return null
}

function eventEndDay(event) {
    var start = eventStartDay(event)
    if (!start) {
        return null
    }

    var end = null
    if (event.end && event.end.date) {
        // All-day Google end dates are exclusive.
        end = parseDateOnly(event.end.date)
        if (end) {
            end = addDays(end, -1)
        }
    } else if (event.end && event.end.dateTime) {
        end = parseDateTime(event.end.dateTime)
        if (end) {
            // A timed event that ends exactly at midnight belongs to the
            // previous day, so an evening event stays a single-day chip.
            if (!eventIsAllDay(event) && end.getHours() === 0 && end.getMinutes() === 0
                    && end.getSeconds() === 0 && daysBetween(start, end) > 0) {
                end = addDays(end, -1)
            }
            end = atMidnight(end)
        }
    }

    if (!end) {
        end = start
    }
    if (daysBetween(start, end) < 0) {
        end = start
    }
    return end
}

function isSpanning(event) {
    if (!event) {
        return false
    }
    if (eventIsAllDay(event)) {
        return true
    }
    var start = eventStartDay(event)
    var end = eventEndDay(event)
    if (!start || !end) {
        return false
    }
    return daysBetween(start, end) !== 0
}

function eventStartMillis(event) {
    var day = eventStartDay(event)
    if (!day) {
        return 0
    }
    if (!eventIsAllDay(event) && event.start && event.start.dateTime) {
        var start = parseDateTime(event.start.dateTime)
        if (start) {
            return start.getTime()
        }
    }
    return day.getTime()
}

function eventSummary(event) {
    return event && event.summary ? ("" + event.summary) : ""
}

// Recurrence detection is shared by delete (and, later, save) so a series
// instance and a series master always offer the same scope prompt.
function needsScopePrompt(event) {
    if (!event) {
        return false
    }
    if (event.recurringEventId) {
        return true
    }
    return !!(event.recurrence && event.recurrence.length > 0)
}

// Every event overlapping the local day, including all-day spans and timed
// events that cross midnight. Bars/all-day events come first, then timed
// events; each group sorts by start and then title.
function eventOverlapsDay(event, date) {
    var start = eventStartDay(event)
    var end = eventEndDay(event)
    if (!start || !end) {
        return false
    }
    var day = atMidnight(date)
    return daysBetween(start, day) >= 0 && daysBetween(day, end) >= 0
}

function eventsForDay(events, date) {
    var source = events || []
    var result = []
    for (var i = 0; i < source.length; i++) {
        if (eventOverlapsDay(source[i], date)) {
            result.push(source[i])
        }
    }

    result.sort(function (a, b) {
        var aSpanning = isSpanning(a)
        var bSpanning = isSpanning(b)
        if (aSpanning !== bSpanning) {
            return aSpanning ? -1 : 1
        }
        var aStart = eventStartMillis(a)
        var bStart = eventStartMillis(b)
        if (aStart !== bStart) {
            return aStart - bStart
        }
        var aSummary = eventSummary(a).toLowerCase()
        var bSummary = eventSummary(b).toLowerCase()
        return aSummary < bSummary ? -1 : (aSummary > bSummary ? 1 : 0)
    })
    return result
}

// The target-size week row is roughly 130-150 px tall. Two bar lanes and
// three chip lanes fit from 120 px upward; smaller rows fall back to the
// minimum one lane each (with a two-chip step in between).
function laneBudget(cellHeight) {
    var height = Number(cellHeight)
    if (!isFinite(height)) {
        height = 0
    }
    if (height >= 120) {
        return { bars: 2, chips: 3 }
    }
    if (height >= 100) {
        return { bars: 1, chips: 2 }
    }
    return { bars: 1, chips: 1 }
}

// Calendar visibility is expressed as the set of hidden calendar ids, so a
// newly added calendar is visible without any extra configuration.
function filterVisibleEvents(events, hiddenCalendarIds) {
    var source = events || []
    var hidden = {}
    var ids = hiddenCalendarIds || []
    for (var i = 0; i < ids.length; i++) {
        hidden[ids[i]] = true
    }
    var visible = []
    for (var j = 0; j < source.length; j++) {
        var event = source[j]
        if (event && !hidden[event.calendarId]) {
            visible.push(event)
        }
    }
    return visible
}

// Hide "Phases of the Moon" events when the user asks for icons instead.
function filterMoonEvents(events, moonCalendarId, replaceMoonEvents) {
    if (!replaceMoonEvents || !moonCalendarId) {
        return events || []
    }
    var result = []
    var source = events || []
    for (var i = 0; i < source.length; i++) {
        if (source[i] && source[i].calendarId !== moonCalendarId) {
            result.push(source[i])
        }
    }
    return result
}

function _timeSpanKey(event) {
    if (!event || !event.start || !event.end) {
        return ""
    }
    if (eventIsAllDay(event)) {
        if (!event.start.date || !event.end.date) {
            return ""
        }
        return "D|" + event.start.date + "|" + event.end.date
    }
    if (!event.start.dateTime || !event.end.dateTime) {
        return ""
    }
    return "T|" + event.start.dateTime + "|" + event.end.dateTime
}

// Merge only events with the same visible name and exactly the same time
// span. The merged event keeps the first event's fields and carries the
// originals in mergedEvents so bars/chips can split their calendar colors.
function mergeSameEvents(events) {
    var source = events || []
    var groups = {}
    var order = []
    for (var i = 0; i < source.length; i++) {
        var event = source[i]
        var span = _timeSpanKey(event)
        var summary = eventSummary(event).trim().toLowerCase()
        if (!event || span === "" || summary === "") {
            order.push(null)
            groups[order.length - 1] = [event]
            continue
        }
        var key = summary + "|" + span
        if (!groups[key]) {
            groups[key] = []
            order.push(key)
        }
        groups[key].push(event)
    }

    var merged = []
    for (var j = 0; j < order.length; j++) {
        var entry = order[j]
        if (entry === null) {
            if (groups[j] && groups[j][0]) {
                merged.push(groups[j][0])
            }
            continue
        }
        var group = groups[entry]
        if (!group || group.length === 0) {
            continue
        }
        if (group.length === 1) {
            var single = {}
            for (var p in group[0]) {
                single[p] = group[0][p]
            }
            merged.push(single)
            continue
        }
        var first = group[0]
        var copy = {}
        for (var prop in first) {
            copy[prop] = first[prop]
        }
        copy.mergedEvents = group
        copy.mergedCount = group.length
        merged.push(copy)
    }
    return merged
}

function _dayKey(date) {
    return date.getFullYear() + "-"
        + (date.getMonth() + 1 < 10 ? "0" : "") + (date.getMonth() + 1) + "-"
        + (date.getDate() < 10 ? "0" : "") + date.getDate()
}

// Dates covered by "Phases of the Moon" events, including multi-day and
// overnight spans. Used when the icon toggle is off so marks only appear on
// days the calendar actually marks.
function moonEventDates(events, moonCalendarId) {
    var result = {}
    if (!moonCalendarId) {
        return result
    }
    var source = events || []
    for (var i = 0; i < source.length; i++) {
        var event = source[i]
        if (!event || event.calendarId !== moonCalendarId) {
            continue
        }
        var start = eventStartDay(event)
        var end = eventEndDay(event)
        if (!start || !end) {
            continue
        }
        var day = start
        var guard = 0
        while (daysBetween(day, end) >= 0 && guard < 3660) {
            result[_dayKey(day)] = true
            day = addDays(day, 1)
            guard++
        }
    }
    return result
}

var PHASE_LABELS = {
    "new": "New moon",
    "waxing-crescent": "Waxing crescent",
    "first-quarter": "First quarter",
    "waxing-gibbous": "Waxing gibbous",
    "full": "Full moon",
    "waning-gibbous": "Waning gibbous",
    "last-quarter": "Last quarter",
    "waning-crescent": "Waning crescent"
}

function phaseLabel(phase) {
    var key = "" + (phase || "")
    if (PHASE_LABELS[key]) {
        return PHASE_LABELS[key]
    }
    var text = key.replace(/-/g, " ")
    return text.length > 0 ? text.charAt(0).toUpperCase() + text.substring(1) : ""
}

function _parseMoonSummary(summary) {
    var text = ("" + (summary || "")).trim()
    var match = text.match(/(\d{1,2}:\d{2})\s*([ap]m)\s*$/i)
    if (!match) {
        return { phaseText: text, timeText: "" }
    }
    return {
        phaseText: text.substring(0, match.index).trim(),
        timeText: match[1] + " " + match[2].toUpperCase()
    }
}

// Per-date phase text and event time from the Phases of the Moon calendar.
function moonDetails(events, moonCalendarId) {
    var result = {}
    if (!moonCalendarId) {
        return result
    }
    var source = events || []
    for (var i = 0; i < source.length; i++) {
        var event = source[i]
        if (!event || event.calendarId !== moonCalendarId) {
            continue
        }
        var parsed = _parseMoonSummary(event.summary)
        var start = eventStartDay(event)
        var end = eventEndDay(event)
        if (!start || !end) {
            continue
        }
        var day = start
        var guard = 0
        while (daysBetween(day, end) >= 0 && guard < 3660) {
            var key = _dayKey(day)
            if (!result[key]) {
                result[key] = {
                    phaseText: parsed.phaseText || phaseLabel(""),
                    timeText: parsed.timeText,
                    summary: event.summary || ""
                }
            }
            day = addDays(day, 1)
            guard++
        }
    }
    return result
}

function moonPhasesForDisplay(moonPhases, events, moonCalendarId, showEachDay, replaceMoonEvents) {
    if (!replaceMoonEvents) {
        return {}
    }
    var source = moonPhases || {}
    if (showEachDay) {
        return source
    }
    var eventDates = moonEventDates(events, moonCalendarId)
    var result = {}
    for (var key in source) {
        if (eventDates[key]) {
            result[key] = source[key]
        }
    }
    return result
}

function displayEvents(events, options) {
    var opts = options || {}
    var filtered = filterMoonEvents(events, opts.moonCalendarId, opts.replaceMoonEvents)
    return opts.mergeSameEvents ? mergeSameEvents(filtered) : filtered
}

// The backend can also be asked not to hammer Google: never schedule more
// often than once a minute, and fall back to the default for bad values.
function syncIntervalMillis(seconds) {
    var value = Number(seconds)
    if (seconds === null || seconds === undefined || seconds === ""
            || !isFinite(value)) {
        value = 900
    }
    return Math.max(60, value) * 1000
}

function layoutWeek(weekStart, events, budget) {
    var start = atMidnight(weekStart)
    var end = addDays(start, 6)
    var source = events || []
    var barBudget = budget && budget.bars !== undefined
        ? Math.max(0, budget.bars) : 1
    var chipBudget = budget && budget.chips !== undefined
        ? Math.max(0, budget.chips) : 1

    var barCandidates = []
    var chipCandidates = []
    var i
    for (i = 0; i < source.length; i++) {
        var event = source[i]
        var eventStart = eventStartDay(event)
        var eventEnd = eventEndDay(event)
        if (!eventStart || !eventEnd) {
            continue
        }
        if (daysBetween(eventEnd, start) > 0 || daysBetween(end, eventStart) > 0) {
            continue
        }

        if (isSpanning(event)) {
            var clippedStart = daysBetween(start, eventStart) > 0 ? eventStart : start
            var clippedEnd = daysBetween(end, eventEnd) > 0 ? end : eventEnd
            barCandidates.push({
                event: event,
                col: daysBetween(start, clippedStart),
                span: daysBetween(clippedStart, clippedEnd) + 1,
                allDay: eventIsAllDay(event),
                sortStart: eventStartMillis(event)
            })
        } else {
            var col = daysBetween(start, eventStart)
            if (col >= 0 && col <= 6) {
                chipCandidates.push({
                    event: event,
                    col: col,
                    sortStart: eventStartMillis(event)
                })
            }
        }
    }

    barCandidates.sort(function (a, b) {
        if (a.allDay !== b.allDay) {
            return a.allDay ? -1 : 1
        }
        if (a.sortStart !== b.sortStart) {
            return a.sortStart - b.sortStart
        }
        var aSummary = eventSummary(a.event).toLowerCase()
        var bSummary = eventSummary(b.event).toLowerCase()
        return aSummary < bSummary ? -1 : (aSummary > bSummary ? 1 : 0)
    })

    // Pack bars into the lowest lane that is free on every day they cover.
    // A bar must not reserve a lane on days outside its span, otherwise later
    // events on those days appear to stair-step downward.
    var lanesByDay = [[], [], [], [], [], [], []]
    var bars = []
    var hiddenBars = []
    var barLaneCount = 0
    for (i = 0; i < barCandidates.length; i++) {
        var candidate = barCandidates[i]
        var lane = 0
        while (true) {
            var free = true
            for (var day = candidate.col; day < candidate.col + candidate.span; day++) {
                if (lanesByDay[day].indexOf(lane) !== -1) {
                    free = false
                    break
                }
            }
            if (free) {
                break
            }
            lane++
        }
        var bar = {
            event: candidate.event,
            col: candidate.col,
            span: candidate.span,
            lane: lane
        }
        if (lane < barBudget) {
            for (var occupiedDay = candidate.col;
                    occupiedDay < candidate.col + candidate.span; occupiedDay++) {
                lanesByDay[occupiedDay].push(lane)
            }
            bars.push(bar)
            barLaneCount = Math.max(barLaneCount, lane + 1)
        } else {
            hiddenBars.push(bar)
        }
    }

    var chipsByCol = [[], [], [], [], [], [], []]
    for (i = 0; i < chipCandidates.length; i++) {
        chipsByCol[chipCandidates[i].col].push(chipCandidates[i])
    }

    var days = []
    for (var dayIndex = 0; dayIndex < 7; dayIndex++) {
        var dayCandidates = chipsByCol[dayIndex]
        dayCandidates.sort(function (a, b) {
            if (a.sortStart !== b.sortStart) {
                return a.sortStart - b.sortStart
            }
            var aSummary = eventSummary(a.event).toLowerCase()
            var bSummary = eventSummary(b.event).toLowerCase()
            return aSummary < bSummary ? -1 : (aSummary > bSummary ? 1 : 0)
        })

        var chips = []
        for (i = 0; i < dayCandidates.length && i < chipBudget; i++) {
            chips.push(dayCandidates[i].event)
        }
        var hiddenChips = Math.max(0, dayCandidates.length - chipBudget)

        var hiddenBarsForDay = 0
        for (i = 0; i < hiddenBars.length; i++) {
            if (dayIndex >= hiddenBars[i].col && dayIndex < hiddenBars[i].col + hiddenBars[i].span) {
                hiddenBarsForDay++
            }
        }

        days.push({
            date: addDays(start, dayIndex),
            chips: chips,
            hiddenCount: hiddenBarsForDay + hiddenChips
        })
    }

    return { bars: bars, days: days, barLaneCount: barLaneCount }
}
