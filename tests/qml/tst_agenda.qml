import QtQuick
import QtTest
import "../../package/contents/ui"
import "../../package/contents/ui/Format.js" as Format
import "../../package/contents/ui/CalendarMath.js" as CalendarMath

TestCase {
    id: testCase
    name: "Agenda"
    // Room for the settings card, which centers on the test window.
    width: 1000
    height: 800
    when: windowShown
    // qmltestrunner leaves the TestCase hidden; show it so effective
    // visibility and real mouse clicks behave like the running widget.
    visible: true

    SignalSpy {
        id: acceptedSpy
        signalName: "accepted"
    }

    SignalSpy {
        id: rejectedSpy
        signalName: "rejected"
    }

    SignalSpy {
        id: closedSpy
        signalName: "closed"
    }

    SignalSpy {
        id: eventClickedSpy
        signalName: "eventClicked"
    }

    Component {
        id: detailCardComponent
        EventDetailCard {}
    }

    Component {
        id: confirmDialogComponent
        ConfirmDialog {}
    }

    Component {
        id: dayEventsListComponent
        DayEventsList {}
    }

    Component {
        id: monthGridComponent
        MonthGrid {}
    }

    Component {
        id: weekRowComponent
        WeekRow {}
    }

    Component {
        id: settingsOverlayComponent

        SettingsOverlay {
            width: 900
            height: 600
            auth: true
            accountLabel: "personal@example.com"
            backendOnline: true
            busy: false
        }
    }

    Component {
        id: toggleCaptureComponent

        Connections {
            property string lastId: ""
            property bool lastVisible: true
            function onCalendarToggled(calendarId, visible) {
                lastId = calendarId
                lastVisible = visible
            }
        }
    }

    Component {
        id: sessionEpochComponent

        SessionEpoch {}
    }

    function test_header_is_exact() {
        const d = new Date(2026, 11, 2, 2, 51, 20)
        compare(Format.header(d), "Wednesday - December 02, 2026")
    }

    function test_clock_is_exact() {
        const d = new Date(2026, 11, 2, 2, 51, 20)
        compare(Format.clock(d), "20261202 025120")
    }

    function test_iso_date_is_local() {
        const d = new Date(2026, 11, 2, 23, 30, 0)
        compare(Format.isoDate(d), "2026-12-02")
    }

    function test_december_2026_grid() {
        const start = CalendarMath.monthGridStart(new Date(2026, 11, 2))
        const end = CalendarMath.monthGridEnd(new Date(2026, 11, 2))
        compare(Format.isoDate(start), "2026-11-29")
        compare(Format.isoDate(end), "2027-01-02")
        compare(CalendarMath.weeksForMonth(new Date(2026, 11, 2)).length, 5)
    }

    function test_dst_month_keeps_week_starts() {
        // US spring-forward is 2026-03-08; date math must not lose a day.
        const weeks = CalendarMath.weeksForMonth(new Date(2026, 2, 15))
        compare(weeks.length, 5)
        compare(Format.isoDate(weeks[0]), "2026-03-01")
        compare(Format.isoDate(weeks[4]), "2026-03-29")
    }

    function test_month_grid_component_builds_rows() {
        const grid = createTemporaryObject(monthGridComponent, testCase, {
            width: 1440,
            height: 900,
            today: new Date(2026, 11, 2)
        })
        verify(grid !== null)
        compare(grid.weekCount, 5)
        compare(grid.weekdayHeight, 26)
        compare(grid.scaleWidth, Math.min(1440, 900 * 16 / 9))
        const firstRow = findChild(grid, "weekRow0")
        verify(firstRow !== null)
        compare(firstRow.width, 1440)
        compare(firstRow.scaleWidth, grid.scaleWidth)
    }

    function test_wide_short_grid_uses_height_fitted_scale() {
        const grid = createTemporaryObject(monthGridComponent, testCase, {
            width: 1920,
            height: 600,
            today: new Date(2026, 4, 15)
        })
        verify(grid !== null)
        compare(grid.weekCount, 6)
        compare(grid.scaleWidth, 600 * 16 / 9)
        const firstRow = findChild(grid, "weekRow0")
        verify(firstRow !== null)
        compare(firstRow.scaleWidth, grid.scaleWidth)
    }

    function test_day_cell_scales_by_grid_not_cell_width() {
        const row = createTemporaryObject(weekRowComponent, testCase, {
            width: 1440,
            height: 130,
            weekStart: new Date(2026, 10, 29),
            today: new Date(2026, 11, 2)
        })
        verify(row !== null)
        const cell = findChild(row, "weekRowDay0")
        verify(cell !== null)
        compare(cell.scaleWidth, 1440)
        compare(cell.numberSize, 24)
        const dateText = findChild(cell, "dateNumberText")
        verify(dateText !== null)
        compare(dateText.font.pixelSize, 15)
        const moon = findChild(cell, "moonIcon")
        verify(moon !== null)
        compare(moon.width, 13)

        const todayCell = findChild(row, "weekRowDay3")
        verify(todayCell !== null)
        compare(todayCell.isToday, true)
        const todayCircle = findChild(todayCell, "todayCircle")
        verify(todayCircle !== null)
        compare(todayCircle.width, 24)
        compare(findChild(todayCell, "dateNumberText").text, "2")
    }

    function test_lane_budget_target_and_compact() {
        compare(CalendarMath.laneBudget(130).bars, 2)
        compare(CalendarMath.laneBudget(130).chips, 3)
        compare(CalendarMath.laneBudget(85).bars, 1)
        compare(CalendarMath.laneBudget(85).chips, 1)
    }

    function test_multi_day_event_splits_at_week_boundary() {
        const events = [{
            id: "e1", summary: "Holiday Market", allDay: true,
            start: { date: "2026-12-04" }, end: { date: "2026-12-07" },
            calendarId: "c1"
        }]
        // All-day end is exclusive: this covers Fri Dec 4 through Sun Dec 6.
        const week1 = CalendarMath.layoutWeek(new Date(2026, 10, 29), events, { bars: 2, chips: 3 })
        compare(week1.bars.length, 1)
        compare(week1.bars[0].col, 5)
        compare(week1.bars[0].span, 2)
        const week2 = CalendarMath.layoutWeek(new Date(2026, 11, 6), events, { bars: 2, chips: 3 })
        compare(week2.bars[0].col, 0)
        compare(week2.bars[0].span, 1)
    }

    function test_overflow_counts_hidden_bars_and_chips() {
        const events = [
            { id: "b1", summary: "Bar 1", allDay: true,
              start: { date: "2026-12-02" }, end: { date: "2026-12-03" }, calendarId: "c1" },
            { id: "b2", summary: "Bar 2", allDay: true,
              start: { date: "2026-12-02" }, end: { date: "2026-12-03" }, calendarId: "c1" },
            { id: "t1", summary: "T1", allDay: false,
              start: { dateTime: "2026-12-02T09:00:00" }, end: { dateTime: "2026-12-02T10:00:00" }, calendarId: "c1" },
            { id: "t2", summary: "T2", allDay: false,
              start: { dateTime: "2026-12-02T10:00:00" }, end: { dateTime: "2026-12-02T11:00:00" }, calendarId: "c1" },
            { id: "t3", summary: "T3", allDay: false,
              start: { dateTime: "2026-12-02T11:00:00" }, end: { dateTime: "2026-12-02T12:00:00" }, calendarId: "c1" },
            { id: "t4", summary: "T4", allDay: false,
              start: { dateTime: "2026-12-02T12:00:00" }, end: { dateTime: "2026-12-02T13:00:00" }, calendarId: "c1" }
        ]
        const layout = CalendarMath.layoutWeek(new Date(2026, 10, 29), events, { bars: 1, chips: 3 })
        compare(layout.bars.length, 1)
        const dec2 = layout.days.find(function (d) {
            return Format.isoDate(d.date) === "2026-12-02"
        })
        compare(dec2.chips.length, 3)
        // One hidden bar covers Dec 2 and one timed chip is over budget.
        compare(dec2.hiddenCount, 2)
    }

    function test_week_row_renders_spans_and_chips_at_grid_scale() {
        const events = [
            { id: "span1", summary: "Conference", allDay: true,
              start: { date: "2026-12-02" }, end: { date: "2026-12-04" }, calendarId: "c1" },
            { id: "timed1", summary: "Standup", allDay: false,
              start: { dateTime: "2026-12-02T09:00:00" },
              end: { dateTime: "2026-12-02T10:00:00" }, calendarId: "c1" }
        ]
        const row = createTemporaryObject(weekRowComponent, testCase, {
            width: 1440,
            height: 130,
            weekStart: new Date(2026, 10, 29),
            today: new Date(2026, 11, 2),
            events: events,
            calendarMap: ({ "c1": { backgroundColor: "#039be5" } })
        })
        verify(row !== null)

        const bar = findChild(row, "eventBar0")
        verify(bar !== null)
        verify(Math.abs(bar.x - 3 * row.cellWidth) < 0.001)
        verify(Math.abs(bar.width - 2 * row.cellWidth) < 0.001)
        verify(Math.abs(bar.y - row.dateRowHeight) < 0.001)
        compare(bar.calendarColor, "#039be5")

        const chip = findChild(row, "eventChip0")
        verify(chip !== null)
        // Guards the Task 8 bug: these must scale from the 1440 px grid, not
        // the ~206 px cell, so the chip font stays readable.
        verify(chip.timeFontSize >= 10)
        verify(chip.height >= 12)
        compare(chip.calendarColor, "#039be5")
    }

    function test_overflow_chips_and_label_fit_at_130() {
        const events = [
            { id: "b1", summary: "Bar 1", allDay: true,
              start: { date: "2026-12-02" }, end: { date: "2026-12-03" }, calendarId: "c1" },
            { id: "b2", summary: "Bar 2", allDay: true,
              start: { date: "2026-12-02" }, end: { date: "2026-12-03" }, calendarId: "c1" },
            { id: "t1", summary: "T1", allDay: false,
              start: { dateTime: "2026-12-02T09:00:00" }, end: { dateTime: "2026-12-02T10:00:00" }, calendarId: "c1" },
            { id: "t2", summary: "T2", allDay: false,
              start: { dateTime: "2026-12-02T10:00:00" }, end: { dateTime: "2026-12-02T11:00:00" }, calendarId: "c1" },
            { id: "t3", summary: "T3", allDay: false,
              start: { dateTime: "2026-12-02T11:00:00" }, end: { dateTime: "2026-12-02T12:00:00" }, calendarId: "c1" },
            { id: "t4", summary: "T4", allDay: false,
              start: { dateTime: "2026-12-02T12:00:00" }, end: { dateTime: "2026-12-02T13:00:00" }, calendarId: "c1" }
        ]
        const row = createTemporaryObject(weekRowComponent, testCase, {
            width: 1440,
            height: 130,
            weekStart: new Date(2026, 10, 29),
            today: new Date(2026, 11, 2),
            events: events,
            calendarMap: ({ "c1": { backgroundColor: "#039be5" } })
        })
        verify(row !== null)
        compare(row.bars.length, 2)

        const cell = findChild(row, "weekRowDay3")
        verify(cell !== null)
        compare(cell.hiddenCount, 1)

        const more = findChild(cell, "moreLabel")
        verify(more !== null)
        compare(more.text, "+1 more")

        const chips = []
        for (let i = 0; i < 3; i++) {
            const chip = findChild(cell, "eventChip" + i)
            verify(chip !== null)
            verify(chip.height >= 12)
            chips.push(chip)
        }
        const lastChip = chips[2]
        const chipBottom = lastChip.mapToItem(cell, 0, lastChip.height).y
        const moreTop = more.mapToItem(cell, 0, 0).y
        verify(chipBottom <= moreTop + 0.01)
        verify(chipBottom <= cell.height)
    }

    function shortRowEvents() {
        const events = [{
            id: "bar",
            summary: "All day",
            allDay: true,
            start: { date: "2026-05-15" },
            end: { date: "2026-05-16" },
            calendarId: "c1"
        }]
        for (let i = 0; i < 8; i++) {
            const startHour = 8 + i
            const endHour = 9 + i
            events.push({
                id: "t" + i,
                summary: "Timed " + i,
                allDay: false,
                start: { dateTime: "2026-05-15T" + (startHour < 10 ? "0" : "") + startHour + ":00:00" },
                end: { dateTime: "2026-05-15T" + (endHour < 10 ? "0" : "") + endHour + ":00:00" },
                calendarId: "c1"
            })
        }
        return events
    }

    function verifyWideShortRow(width, height) {
        // Six-week shell: the row sees the grid's height-fitted scale basis.
        const scaleWidth = Math.min(width, height * 6 * 16 / 9)
        const row = createTemporaryObject(weekRowComponent, testCase, {
            width: width,
            height: height,
            scaleWidth: scaleWidth,
            weekStart: new Date(2026, 4, 10),
            today: new Date(2026, 4, 15),
            events: shortRowEvents(),
            calendarMap: { c1: { backgroundColor: "#039be5" } }
        })
        verify(row !== null)
        const cell = findChild(row, "weekRowDay5")
        verify(cell !== null)
        // No event may disappear: every timed event is a chip or in +N more,
        // and any visible chip must be readable.
        compare(cell.chips.length + cell.hiddenCount >= 8, true)
        if (cell.chips.length > 0) {
            verify(cell.chipHeight >= cell.minChipHeight)
        }
        if (cell.hiddenCount > 0) {
            const more = findChild(cell, "moreLabel")
            verify(more !== null)
            compare(more.text, "+" + cell.hiddenCount + " more")
        }
        // Bar lanes must stop before the +N more band.
        verify(row.dateRowHeight + row.bars.length * row.barHeight
               <= row.height - row.moreReserve + 0.5)
        compare(row.bars.length, 1)
    }

    function test_wide_short_rows_never_hide_events() {
        verifyWideShortRow(1834, 68.5)
        verifyWideShortRow(1834, 82)
    }

    function test_hidden_calendar_filters_events() {
        const events = [
            { id: "e1", calendarId: "c1" },
            { id: "e2", calendarId: "c2" }
        ]
        const visible = CalendarMath.filterVisibleEvents(events, ["c2"])
        compare(visible.length, 1)
        compare(visible[0].id, "e1")
    }

    function test_sync_interval_is_fifteen_minutes() {
        compare(CalendarMath.syncIntervalMillis(900), 900000)
        compare(CalendarMath.syncIntervalMillis(30), 60000)
        compare(CalendarMath.syncIntervalMillis(59), 60000)
        compare(CalendarMath.syncIntervalMillis(60), 60000)
        compare(CalendarMath.syncIntervalMillis(-5), 60000)
        compare(CalendarMath.syncIntervalMillis(NaN), 900000)
        compare(CalendarMath.syncIntervalMillis(null), 900000)
        compare(CalendarMath.syncIntervalMillis(undefined), 900000)
        compare(CalendarMath.syncIntervalMillis(Infinity), 900000)
    }

    function test_session_epoch_rejects_stale_tokens() {
        const session = createTemporaryObject(sessionEpochComponent, testCase, {})
        verify(session !== null)
        const first = session.begin()
        compare(session.isCurrent(first), true)
        const second = session.begin()
        compare(session.isCurrent(second), true)
        compare(session.isCurrent(first), false)
    }

    function test_settings_calendar_toggle_emits() {
        const overlay = createTemporaryObject(settingsOverlayComponent, testCase, {
            calendars: [
                { id: "c1", summary: "Personal", backgroundColor: "#039be5", readOnly: false },
                { id: "c2", summary: "Work", backgroundColor: "#8e24aa", readOnly: false }
            ],
            hiddenCalendarIds: []
        })
        verify(overlay !== null)
        const capture = createTemporaryObject(toggleCaptureComponent, testCase, { target: overlay })
        verify(capture !== null)
        const check = findChild(overlay, "calendarCheck_c1")
        verify(check !== null)
        wait(20)
        mouseClick(check)
        compare(capture.lastId, "c1")
        compare(capture.lastVisible, false)
    }

    function timedEvent() {
        return {
            id: "e1",
            calendarId: "c1",
            summary: "Design review",
            description: "Discuss the month grid",
            location: "Room 4",
            allDay: false,
            start: { dateTime: "2026-12-02T09:00:00" },
            end: { dateTime: "2026-12-02T10:30:00" },
            recurrence: [],
            recurrenceSummary: "Does not repeat",
            recurringEventId: null
        }
    }

    function workCalendar() {
        return {
            id: "c1",
            summary: "Work",
            backgroundColor: "#8e24aa",
            readOnly: false
        }
    }

    function test_event_detail_card_shows_timed_event() {
        const card = createTemporaryObject(detailCardComponent, testCase, {
            event: timedEvent(),
            calendar: workCalendar(),
            readOnly: false,
            anchorX: 120,
            anchorY: 140
        })
        verify(card !== null)

        compare(findChild(card, "titleText").text, "Design review")
        compare(findChild(card, "calendarNameText").text, "Work")
        compare(findChild(card, "dateText").text,
                "Wednesday - December 02, 2026")
        compare(findChild(card, "timeText").text, "09:00 – 10:30")
        compare(findChild(card, "locationText").text, "Room 4")
        compare(findChild(card, "locationText").visible, true)
        compare(findChild(card, "descriptionText").text,
                "Discuss the month grid")
        compare(findChild(card, "descriptionText").visible, true)
        compare(findChild(card, "colorDot").color, "#8e24aa")
        compare(findChild(card, "editButton").visible, true)
        compare(findChild(card, "deleteButton").visible, true)
        compare(findChild(card, "readOnlyLabel").visible, false)
        // Backend-shaped plain events carry "Does not repeat"; hide the line.
        compare(findChild(card, "recurrenceText").text, "")
        compare(findChild(card, "recurrenceText").visible, false)
    }

    function test_event_detail_card_all_day_time_is_exact() {
        const card = createTemporaryObject(detailCardComponent, testCase, {
            event: {
                id: "a1",
                calendarId: "c1",
                summary: "Company holiday",
                allDay: true,
                start: { date: "2026-12-02" },
                end: { date: "2026-12-03" }
            },
            calendar: workCalendar()
        })
        verify(card !== null)
        compare(findChild(card, "timeText").text, "All day")
    }

    function test_event_detail_card_read_only_hides_actions() {
        const card = createTemporaryObject(detailCardComponent, testCase, {
            event: timedEvent(),
            calendar: workCalendar(),
            readOnly: true
        })
        verify(card !== null)
        compare(findChild(card, "editButton").visible, false)
        compare(findChild(card, "deleteButton").visible, false)
        compare(findChild(card, "readOnlyLabel").visible, true)
    }

    function test_event_detail_card_shows_recurrence_summary() {
        const event = timedEvent()
        event.recurrenceSummary = "Weekly on Monday"
        event.recurrence = ["RRULE:FREQ=WEEKLY;BYDAY=MO"]
        event.recurringEventId = "series-1"
        const card = createTemporaryObject(detailCardComponent, testCase, {
            event: event,
            calendar: workCalendar()
        })
        verify(card !== null)
        compare(findChild(card, "recurrenceText").text, "Weekly on Monday")
        compare(findChild(card, "recurrenceText").visible, true)
    }

    function test_event_detail_card_closes_once_on_outside_and_escape() {
        const card = createTemporaryObject(detailCardComponent, testCase, {
            event: timedEvent(),
            calendar: workCalendar(),
            anchorX: 300,
            anchorY: 200
        })
        verify(card !== null)
        closedSpy.target = card
        closedSpy.clear()

        mouseClick(card, 4, 4)
        compare(closedSpy.count, 1)

        // Clicking content inside the card must not close it.
        mouseClick(findChild(card, "titleText"))
        compare(closedSpy.count, 1)

        card.forceActiveFocus()
        keyClick(Qt.Key_Escape)
        compare(closedSpy.count, 2)
    }

    function test_event_detail_card_keeps_actions_visible_at_minimum_size() {
        const event = timedEvent()
        event.summary = "A very long event title that should wrap across several lines "
                + "without pushing the action buttons outside the card"
        event.location = "Building 7, Floor 12, Room 1204, East Campus, "
                + "near the north entrance by the reception desk, ".repeat(40)
        event.description = "Preparing the month grid, reviewing overflow behavior, "
                + "checking recurrence scopes, and confirming the detail card remains "
                + "usable with a long description at the minimum supported widget size. "
                + "This paragraph is intentionally long enough to need scrolling."
        const card = createTemporaryObject(detailCardComponent, testCase, {
            width: 960,
            height: 600,
            event: event,
            calendar: workCalendar(),
            anchorX: 480,
            anchorY: 300
        })
        verify(card !== null)
        const panel = findChild(card, "eventDetailCard")
        const del = findChild(card, "deleteButton")
        verify(panel !== null)
        verify(del !== null)
        const deleteBottom = del.mapToItem(card, 0, del.height).y
        verify(deleteBottom <= panel.y + panel.height + 0.5)
        verify(panel.y + panel.height <= card.height + 0.5)
    }

    function test_event_detail_card_clamps_and_flips_inside_widget() {
        const card = createTemporaryObject(detailCardComponent, testCase, {
            width: 960,
            height: 600,
            event: timedEvent(),
            calendar: workCalendar(),
            anchorX: 950,
            anchorY: 590
        })
        verify(card !== null)
        const panel = findChild(card, "eventDetailCard")
        verify(panel !== null)
        verify(panel.x >= 0)
        verify(panel.x + panel.width <= card.width + 0.5)
        verify(panel.y >= 0)
        verify(panel.y + panel.height <= card.height + 0.5)
        // Near the bottom edge the card opens above the clicked event.
        verify(panel.y + panel.height <= card.anchorY + 0.5)
    }

    function test_confirm_dialog_ignores_reject_while_busy() {
        const dialog = createTemporaryObject(confirmDialogComponent, testCase, {
            title: 'Delete "Design review"?',
            confirmText: "Delete",
            destructive: true,
            busy: true
        })
        verify(dialog !== null)
        rejectedSpy.target = dialog
        rejectedSpy.clear()
        acceptedSpy.target = dialog
        acceptedSpy.clear()

        mouseClick(dialog, 4, 4)
        mouseClick(findChild(dialog, "cancelButton"))
        keyClick(Qt.Key_Escape)
        compare(rejectedSpy.count, 0)

        dialog.accept()
        compare(acceptedSpy.count, 0)
    }

    function test_confirm_dialog_selects_all_scope() {
        const dialog = createTemporaryObject(confirmDialogComponent, testCase, {
            title: 'Delete "Design review"?',
            confirmText: "Delete",
            destructive: true,
            scopeChoices: true
        })
        verify(dialog !== null)
        compare(dialog.selectedScope, "single")

        acceptedSpy.target = dialog
        acceptedSpy.clear()

        const all = findChild(dialog, "scopeAll")
        verify(all !== null)
        mouseClick(all)
        compare(dialog.selectedScope, "all")

        const confirm = findChild(dialog, "confirmButton")
        verify(confirm !== null)
        mouseClick(confirm)
        compare(acceptedSpy.count, 1)
        compare(acceptedSpy.signalArguments[0][0], "all")
    }

    function test_confirm_dialog_hides_scopes_and_accepts_single() {
        const dialog = createTemporaryObject(confirmDialogComponent, testCase, {
            title: 'Delete "Design review"?',
            confirmText: "Delete",
            destructive: true,
            scopeChoices: false
        })
        verify(dialog !== null)
        compare(findChild(dialog, "scopeGroup").visible, false)

        acceptedSpy.target = dialog
        acceptedSpy.clear()
        rejectedSpy.target = dialog
        rejectedSpy.clear()

        mouseClick(findChild(dialog, "confirmButton"))
        compare(acceptedSpy.count, 1)
        compare(acceptedSpy.signalArguments[0][0], "single")

        mouseClick(findChild(dialog, "cancelButton"))
        compare(rejectedSpy.count, 1)
    }

    function test_events_for_day_all_day_end_is_exclusive() {
        const events = [{
            id: "all",
            summary: "Holiday",
            allDay: true,
            start: { date: "2026-12-04" },
            end: { date: "2026-12-07" },
            calendarId: "c1"
        }]
        compare(CalendarMath.eventsForDay(events, new Date(2026, 11, 4)).length, 1)
        compare(CalendarMath.eventsForDay(events, new Date(2026, 11, 6)).length, 1)
        compare(CalendarMath.eventsForDay(events, new Date(2026, 11, 7)).length, 0)
    }

    function test_events_for_day_includes_timed_overnight() {
        const events = [{
            id: "night",
            summary: "Late deploy",
            allDay: false,
            start: { dateTime: "2026-12-02T22:00:00" },
            end: { dateTime: "2026-12-03T01:00:00" },
            calendarId: "c1"
        }]
        const dec2 = CalendarMath.eventsForDay(events, new Date(2026, 11, 2))
        const dec3 = CalendarMath.eventsForDay(events, new Date(2026, 11, 3))
        const dec4 = CalendarMath.eventsForDay(events, new Date(2026, 11, 4))
        compare(dec2.length, 1)
        compare(dec2[0].id, "night")
        compare(dec3.length, 1)
        compare(dec3[0].id, "night")
        compare(dec4.length, 0)
    }

    function test_events_for_day_sorts_spans_before_timed() {
        const events = [
            {
                id: "timed",
                summary: "Standup",
                allDay: false,
                start: { dateTime: "2026-12-02T08:00:00" },
                end: { dateTime: "2026-12-02T08:30:00" },
                calendarId: "c1"
            },
            {
                id: "span",
                summary: "Conference",
                allDay: true,
                start: { date: "2026-12-02" },
                end: { date: "2026-12-04" },
                calendarId: "c1"
            },
            {
                id: "later",
                summary: "Lunch",
                allDay: false,
                start: { dateTime: "2026-12-02T12:00:00" },
                end: { dateTime: "2026-12-02T13:00:00" },
                calendarId: "c1"
            },
            {
                id: "other-day",
                summary: "Elsewhere",
                allDay: false,
                start: { dateTime: "2026-12-05T09:00:00" },
                end: { dateTime: "2026-12-05T10:00:00" },
                calendarId: "c1"
            }
        ]
        const result = CalendarMath.eventsForDay(events, new Date(2026, 11, 2))
        compare(result.length, 3)
        compare(result[0].id, "span")
        compare(result[1].id, "timed")
        compare(result[2].id, "later")
    }

    function test_day_events_list_shows_every_event_and_emits() {
        const events = [
            {
                id: "all",
                summary: "All day",
                allDay: true,
                start: { date: "2026-12-02" },
                end: { date: "2026-12-03" },
                calendarId: "c1"
            },
            {
                id: "t1",
                summary: "Morning",
                allDay: false,
                start: { dateTime: "2026-12-02T09:00:00" },
                end: { dateTime: "2026-12-02T10:00:00" },
                calendarId: "c1"
            },
            {
                id: "t2",
                summary: "Afternoon",
                allDay: false,
                start: { dateTime: "2026-12-02T14:00:00" },
                end: { dateTime: "2026-12-02T15:00:00" },
                calendarId: "c1"
            },
            {
                id: "other",
                summary: "Other day",
                allDay: false,
                start: { dateTime: "2026-12-05T09:00:00" },
                end: { dateTime: "2026-12-05T10:00:00" },
                calendarId: "c1"
            }
        ]
        const list = createTemporaryObject(dayEventsListComponent, testCase, {
            date: new Date(2026, 11, 2),
            events: events,
            calendarMap: {
                c1: { summary: "Work", backgroundColor: "#039be5" }
            },
            anchorX: 260,
            anchorY: 220
        })
        verify(list !== null)
        compare(list.dayEvents.length, 3)
        const row0 = findChild(list, "dayListRow0")
        const row1 = findChild(list, "dayListRow1")
        const row2 = findChild(list, "dayListRow2")
        verify(row0 !== null)
        verify(row1 !== null)
        verify(row2 !== null)
        verify(findChild(list, "dayListRow3") === null)

        eventClickedSpy.target = list
        eventClickedSpy.clear()
        mouseClick(row1)
        compare(eventClickedSpy.count, 1)
        compare(eventClickedSpy.signalArguments[0][0].id, "t1")
        compare(eventClickedSpy.signalArguments[0][1].objectName, "dayListRow1")
    }

    function test_main_shell_wires_live_state_and_endpoints() {
        // main.qml is a PlasmoidItem and cannot be instantiated by
        // qmltestrunner, so guard the wiring at the source level. Local file
        // reads are disabled by default in Qt 6; enable QML_XHR_ALLOW_FILE_READ
        // to run this check instead of skipping it.
        const url = Qt.resolvedUrl("../../package/contents/ui/main.qml")
        let source = ""
        try {
            const xhr = new XMLHttpRequest()
            xhr.open("GET", url, false)
            xhr.send()
            source = xhr.responseText
        } catch (error) {
            source = ""
        }
        if (source === "") {
            skip("local QML file reads disabled (set QML_XHR_ALLOW_FILE_READ=1)")
        }
        verify(source.indexOf("events: root.visibleEvents") !== -1)
        verify(source.indexOf("calendarMap: root.calendarMap") !== -1)
        verify(source.indexOf("/api/state") !== -1)
        verify(source.indexOf("/api/sync") !== -1)
        verify(source.indexOf("/api/auth/login") !== -1)
        verify(source.indexOf("/api/auth/logout") !== -1)
        // Sign-out durability: session tokens gate stale callbacks and the
        // login flow gets a real busy state.
        verify(source.indexOf("SessionEpoch {") !== -1)
        verify(source.indexOf("sessionEpoch.begin()") !== -1)
        verify(source.indexOf("sessionEpoch.isCurrent(epoch)") !== -1)
        verify(source.indexOf("root.authBusy") !== -1)
        verify(source.indexOf("320000") !== -1)
    }
}
