import QtQuick
import QtTest
import "../../package/contents/ui"
import "../../package/contents/ui/Format.js" as Format
import "../../package/contents/ui/CalendarMath.js" as CalendarMath
import "../../package/contents/ui/Style.js" as Style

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

    SignalSpy {
        id: darkModeSpy
        signalName: "darkModeToggled"
    }

    SignalSpy {
        id: replaceMoonSpy
        signalName: "replaceMoonEventsToggled"
    }

    SignalSpy {
        id: showMoonSpy
        signalName: "showMoonPhasesToggled"
    }

    SignalSpy {
        id: mergeSpy
        signalName: "mergeSameEventsToggled"
    }

    SignalSpy {
        id: clockFormatSpy
        signalName: "clockFormatEdited"
    }

    SignalSpy {
        id: weatherEnabledSpy
        signalName: "weatherEnabledToggled"
    }

    SignalSpy {
        id: weatherProviderSpy
        signalName: "weatherProviderSelected"
    }

    SignalSpy {
        id: weatherLocationSpy
        signalName: "weatherLocationEdited"
    }

    SignalSpy {
        id: astronomyLocationSpy
        signalName: "astronomyLocationEdited"
    }

    Component {
        id: agendaThemeComponent
        AgendaTheme {}
    }

    Component {
        id: dayCellComponent
        DayCell {}
    }

    Component {
        id: eventBarComponent
        EventBar {}
    }

    SignalSpy {
        id: saveRequestedSpy
        signalName: "saveRequested"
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
            height: 800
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

    Component {
        id: eventEditorComponent
        EventEditor {}
    }

    Component {
        id: recurrenceEditorComponent
        RecurrenceEditor {}
    }

    function editorCalendars() {
        return [
            { id: "c1", summary: "Personal", backgroundColor: "#039be5", readOnly: false },
            { id: "c2", summary: "Work", backgroundColor: "#8e24aa", readOnly: false }
        ]
    }

    function createEventEditor(overrides) {
        const props = {
            width: 1000,
            height: 800,
            calendars: editorCalendars(),
            defaultDate: new Date(2026, 11, 2, 10, 7),
            defaultCalendarId: "c1"
        }
        if (overrides) {
            for (const key in overrides) {
                props[key] = overrides[key]
            }
        }
        return createTemporaryObject(eventEditorComponent, testCase, props)
    }

    function noneRecurrenceSpec() {
        return {
            frequency: "NONE", interval: 1, weekdays: [],
            end_type: "never", until: null, count: null
        }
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

    function test_week_with_only_all_day_events_uses_free_chip_lanes() {
        const events = []
        for (let i = 0; i < 5; i++) {
            events.push({
                id: "ad" + i,
                summary: "All day " + i,
                allDay: true,
                start: { date: "2026-12-0" + (1 + i) },
                end: { date: "2026-12-0" + (2 + i) },
                calendarId: "c1"
            })
        }
        const row = createTemporaryObject(weekRowComponent, testCase, {
            width: 1440,
            height: 130,
            weekStart: new Date(2026, 10, 29),
            today: new Date(2026, 11, 2),
            events: events,
            calendarMap: ({ "c1": { backgroundColor: "#039be5" } })
        })
        verify(row !== null)
        // These bars never overlap, so they all share the first lane instead
        // of reserving empty lanes on days they do not cover.
        compare(row.bars.length, 5)
        compare(row.barSpace, row.barHeight)
        compare(findChild(row, "eventChip0"), null)
        const lastDay = findChild(row, "weekRowDay6")
        verify(lastDay !== null)
        compare(lastDay.hiddenCount, 0)
    }

    function test_bars_reuse_lanes_on_days_they_do_not_cover() {
        const events = [
            { id: "early", summary: "Early", allDay: true,
              start: { date: "2026-12-01" }, end: { date: "2026-12-03" }, calendarId: "c1" },
            { id: "late", summary: "Late", allDay: true,
              start: { date: "2026-12-04" }, end: { date: "2026-12-05" }, calendarId: "c1" }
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
        compare(row.bars[0].lane, 0)
        compare(row.bars[1].lane, 0)
        compare(row.barSpace, row.barHeight)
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

    function test_event_bar_text_contrasts_with_calendar_color() {
        compare(Style.contrastColor("#ffffff"), "#111111")
        compare(Style.contrastColor("#000000"), "#ffffff")
        compare(Style.contrastColor("#fff59d"), "#111111")
        compare(Style.contrastColor("#039be5"), "#ffffff")
        compare(Style.contrastColor(null), "#ffffff")
    }

    function test_clock_format_is_customizable() {
        const d = new Date(2026, 11, 2, 2, 51, 20)
        compare(Format.customClock(d, "yyyyMMdd HHmmss"), "20261202 025120")
        compare(Format.customClock(d, "ddd MMM d, yyyy HH:mm"), "Wed Dec 2, 2026 02:51")
        compare(Format.customClock(d, ""), "20261202 025120")
    }

    function test_merge_same_name_and_identical_span_only() {
        const events = [
            { id: "a", summary: "Christmas Day", calendarId: "c1", allDay: true,
              start: { date: "2026-12-25" }, end: { date: "2026-12-26" } },
            { id: "b", summary: "Christmas Day", calendarId: "c2", allDay: true,
              start: { date: "2026-12-25" }, end: { date: "2026-12-26" } },
            { id: "c", summary: "Christmas Day", calendarId: "c3", allDay: true,
              start: { date: "2026-12-26" }, end: { date: "2026-12-27" } },
            { id: "t1", summary: "Standup", calendarId: "c1", allDay: false,
              start: { dateTime: "2026-12-25T09:00:00" },
              end: { dateTime: "2026-12-25T09:30:00" } },
            { id: "t2", summary: "Standup", calendarId: "c2", allDay: false,
              start: { dateTime: "2026-12-25T09:00:00" },
              end: { dateTime: "2026-12-25T09:30:00" } },
            { id: "t3", summary: "Standup", calendarId: "c2", allDay: false,
              start: { dateTime: "2026-12-25T09:00:00" },
              end: { dateTime: "2026-12-25T10:00:00" } }
        ]
        const merged = CalendarMath.mergeSameEvents(events)
        compare(merged.length, 4)
        compare(merged[0].id, "a")
        compare(merged[0].mergedEvents.length, 2)
        compare(merged[1].id, "c")
        compare(merged[2].id, "t1")
        compare(merged[2].mergedEvents.length, 2)
        compare(merged[3].id, "t3")
        compare(events.length, 6)
    }

    function test_moon_event_filter_and_display_events() {
        const events = [
            { id: "moon", summary: "New moon", calendarId: "moon" },
            { id: "other", summary: "Holiday", calendarId: "calendar" }
        ]
        compare(CalendarMath.filterMoonEvents(events, "moon", false).length, 2)
        compare(CalendarMath.filterMoonEvents(events, "moon", true).length, 1)
        compare(CalendarMath.filterMoonEvents(events, "", true).length, 2)
        compare(CalendarMath.displayEvents(events, {
            moonCalendarId: "moon",
            replaceMoonEvents: true,
            mergeSameEvents: false
        }).length, 1)
    }

    function test_event_bar_splits_merged_colors() {
        const bar = createTemporaryObject(eventBarComponent, testCase, {
            width: 300,
            height: 18,
            calendarColor: "#039be5",
            colors: ["#ff0000", "#00ff00"],
            event: { summary: "Christmas Day" }
        })
        verify(bar !== null)
        wait(20)
        const first = findChild(bar, "barSegment0")
        const second = findChild(bar, "barSegment1")
        verify(first !== null)
        verify(second !== null)
        compare(first.color, "#ff0000")
        compare(second.color, "#00ff00")
        compare(first.width, second.width)
        verify(first.width > 0)
        verify(first.width <= bar.width / 2)
    }

    function test_week_row_renders_merged_event_as_one_split_bar() {
        const events = CalendarMath.mergeSameEvents([
            { id: "a", summary: "Christmas Day", allDay: true, calendarId: "c1",
              start: { date: "2026-12-25" }, end: { date: "2026-12-26" } },
            { id: "b", summary: "Christmas Day", allDay: true, calendarId: "c2",
              start: { date: "2026-12-25" }, end: { date: "2026-12-26" } }
        ])
        compare(events.length, 1)
        const row = createTemporaryObject(weekRowComponent, testCase, {
            width: 1440,
            height: 130,
            weekStart: new Date(2026, 11, 20),
            today: new Date(2026, 11, 25),
            events: events,
            calendarMap: {
                c1: { backgroundColor: "#ff0000" },
                c2: { backgroundColor: "#00ff00" }
            }
        })
        verify(row !== null)
        compare(row.bars.length, 1)
        const first = findChild(row, "barSegment0")
        const second = findChild(row, "barSegment1")
        verify(first !== null)
        verify(second !== null)
        compare(first.color, "#ff0000")
        compare(second.color, "#00ff00")
    }

    function test_moon_phases_follow_event_dates_when_not_every_day() {
        const events = [
            { id: "m1", calendarId: "moon", summary: "Full moon", allDay: true,
              start: { date: "2026-12-02" }, end: { date: "2026-12-03" } },
            { id: "m2", calendarId: "moon", summary: "Overnight", allDay: false,
              start: { dateTime: "2026-12-05T22:00:00" },
              end: { dateTime: "2026-12-06T01:00:00" } },
            { id: "other", calendarId: "c1", summary: "Holiday", allDay: true,
              start: { date: "2026-12-04" }, end: { date: "2026-12-05" } }
        ]
        const dates = CalendarMath.moonEventDates(events, "moon")
        compare(dates["2026-12-02"], true)
        compare(dates["2026-12-03"], undefined)
        compare(dates["2026-12-04"], undefined)
        compare(dates["2026-12-05"], true)
        compare(dates["2026-12-06"], true)

        const phases = {
            "2026-12-02": "full",
            "2026-12-03": "waning-gibbous",
            "2026-12-05": "new",
            "2026-12-06": "waxing-crescent",
            "2026-12-07": "first-quarter"
        }
        const filtered = CalendarMath.moonPhasesForDisplay(phases, events, "moon", false, true)
        compare(filtered["2026-12-02"], "full")
        compare(filtered["2026-12-03"], undefined)
        compare(filtered["2026-12-05"], "new")
        compare(filtered["2026-12-06"], "waxing-crescent")
        compare(filtered["2026-12-07"], undefined)
        const all = CalendarMath.moonPhasesForDisplay(phases, events, "moon", true, true)
        compare(Object.keys(all).length, 5)
        const none = CalendarMath.moonPhasesForDisplay(phases, events, "", false, true)
        compare(Object.keys(none).length, 0)
        const replacementOff = CalendarMath.moonPhasesForDisplay(
            phases, events, "moon", true, false)
        compare(Object.keys(replacementOff).length, 0)

        const row = createTemporaryObject(weekRowComponent, testCase, {
            width: 1440,
            height: 130,
            weekStart: new Date(2026, 10, 29),
            today: new Date(2026, 11, 2),
            moonPhases: filtered
        })
        verify(row !== null)
        const eventDay = findChild(row, "weekRowDay3")
        const otherDay = findChild(row, "weekRowDay4")
        verify(eventDay !== null)
        verify(otherDay !== null)
        compare(findChild(eventDay, "moonIcon").visible, true)
        compare(findChild(otherDay, "moonIcon").visible, false)
    }

    function test_moon_event_details_parse_phase_and_time() {
        const events = [
            { id: "m1", calendarId: "moon", summary: "Full moon 8:28pm",
              allDay: true, start: { date: "2026-12-23" }, end: { date: "2026-12-24" } },
            { id: "m2", calendarId: "moon", summary: "Last quarter 1:09am",
              allDay: true, start: { date: "2026-12-01" }, end: { date: "2026-12-02" } },
            { id: "x", calendarId: "c1", summary: "Holiday",
              allDay: true, start: { date: "2026-12-23" }, end: { date: "2026-12-24" } }
        ]
        const details = CalendarMath.moonDetails(events, "moon")
        compare(details["2026-12-23"].phaseText, "Full moon")
        compare(details["2026-12-23"].timeText, "8:28 PM")
        compare(details["2026-12-01"].phaseText, "Last quarter")
        compare(details["2026-12-01"].timeText, "1:09 AM")
        compare(details["2026-12-24"], undefined)
        compare(CalendarMath.phaseLabel("waxing-crescent"), "Waxing crescent")
        compare(CalendarMath.phaseLabel("full"), "Full moon")
    }

    function test_moon_icon_tooltip_uses_event_time() {
        const events = [
            { id: "m1", calendarId: "moon", summary: "Full moon 8:28pm",
              allDay: true, start: { date: "2026-12-23" }, end: { date: "2026-12-24" } }
        ]
        const details = CalendarMath.moonDetails(events, "moon")
        const row = createTemporaryObject(weekRowComponent, testCase, {
            width: 1440,
            height: 130,
            weekStart: new Date(2026, 11, 20),
            today: new Date(2026, 11, 23),
            moonPhases: {
                "2026-12-23": "full",
                "2026-12-24": "waning-gibbous"
            },
            moonDetails: details
        })
        verify(row !== null)
        const eventDay = findChild(row, "weekRowDay3")
        const nextDay = findChild(row, "weekRowDay4")
        verify(eventDay !== null)
        verify(nextDay !== null)
        const eventIcon = findChild(eventDay, "moonIcon")
        const nextIcon = findChild(nextDay, "moonIcon")
        verify(eventIcon !== null)
        verify(nextIcon !== null)
        compare(eventIcon.tooltipText, "Full moon\n8:28 PM")
        const tooltip = findChild(eventIcon, "moonTooltip")
        compare(tooltip.text, "Full moon\n8:28 PM")
        mouseMove(eventIcon, eventIcon.width / 2, eventIcon.height / 2)
        wait(500)
        compare(tooltip.visible, true)
        compare(nextIcon.tooltipText, "Waning gibbous")
    }

    function test_weather_badge_and_sun_times_render() {
        const weather = {
            icon: "partly",
            condition: "Partly cloudy",
            high: 52,
            low: 38,
            precipitation: 10,
            wind: 7,
            sunrise: "07:32",
            sunset: "17:22"
        }
        const cell = createTemporaryObject(dayCellComponent, testCase, {
            width: 200,
            height: 130,
            scaleWidth: 1440,
            dayDate: new Date(2026, 11, 6),
            weather: weather
        })
        verify(cell !== null)
        wait(20)
        const badge = findChild(cell, "weatherBadge")
        verify(badge !== null)
        compare(badge.visible, true)
        compare(findChild(cell, "weatherText").text, "52/38°F")
        compare(findChild(cell, "weatherText").font.pixelSize, 15)
        compare(findChild(cell, "weatherIcon").width, 13)
        compare(findChild(cell, "weatherIcon").width, findChild(cell, "moonIcon").width)
        compare(findChild(cell, "sunriseTime").text, "07:32")
        compare(findChild(cell, "sunsetTime").text, "17:22")
        const sunrise = findChild(cell, "sunriseRow")
        const sunset = findChild(cell, "sunsetRow")
        verify(sunrise.x < cell.width / 2)
        verify(sunset.x > cell.width / 2)
        compare(findChild(cell, "sunriseIcon").width, findChild(cell, "moonIcon").width)
        compare(findChild(cell, "sunsetIcon").width, findChild(cell, "moonIcon").width)

        const dateNumber = findChild(cell, "dateNumberText")
        const moonIcon = findChild(cell, "moonIcon")
        const weatherIcon = findChild(cell, "weatherIcon")
        const dateCenter = dateNumber.mapToItem(cell, 0, 0).y
            + dateNumber.height / 2
        const moonCenter = moonIcon.mapToItem(cell, 0, 0).y
            + moonIcon.height / 2
        const weatherCenter = weatherIcon.mapToItem(cell, 0, 0).y
            + weatherIcon.height / 2
        verify(Math.abs(moonCenter - dateCenter) <= 0.5)
        verify(Math.abs(weatherCenter - dateCenter) <= 0.5)

        const tooltip = findChild(cell, "weatherTooltip")
        verify(tooltip !== null)
        verify(tooltip.text.indexOf("Partly cloudy") !== -1)
        verify(tooltip.text.indexOf("High 52°F") !== -1)
        verify(tooltip.text.indexOf("Low 38°F") !== -1)
        mouseMove(badge, badge.width / 2, badge.height / 2)
        wait(500)
        compare(tooltip.visible, true)
    }

    function test_weather_hidden_without_data() {
        const cell = createTemporaryObject(dayCellComponent, testCase, {
            width: 200,
            height: 130,
            scaleWidth: 1440,
            dayDate: new Date(2026, 11, 6)
        })
        verify(cell !== null)
        compare(findChild(cell, "weatherBadge").visible, false)
        compare(findChild(cell, "sunriseRow").visible, false)
        compare(findChild(cell, "sunsetRow").visible, false)
        compare(cell.sunRowHeight, 0)
    }

    function test_theme_palette_dark_and_light() {
        const dark = createTemporaryObject(agendaThemeComponent, testCase, {
            darkMode: true
        })
        verify(dark !== null)
        compare(dark.foreground, "#ffffff")
        compare(dark.todayBackground, "#ffffff")
        compare(dark.todayForeground, "#111111")
        verify(dark.muted !== dark.foreground)
        verify(dark.glass !== dark.line)

        const light = createTemporaryObject(agendaThemeComponent, testCase, {
            darkMode: false
        })
        verify(light !== null)
        compare(light.foreground, "#111111")
        compare(light.todayBackground, "#111111")
        compare(light.todayForeground, "#ffffff")
        verify(light.glass !== dark.glass)
        verify(light.line !== dark.line)
        verify(light.muted !== dark.muted)
    }

    function test_outer_grid_borders_are_hidden() {
        const interior = createTemporaryObject(dayCellComponent, testCase, {
            width: 200,
            height: 130,
            scaleWidth: 1440,
            dayDate: new Date(2026, 11, 2)
        })
        verify(interior !== null)
        compare(findChild(interior, "rightBorder").visible, true)
        compare(findChild(interior, "bottomBorder").visible, true)

        const edge = createTemporaryObject(dayCellComponent, testCase, {
            width: 200,
            height: 130,
            scaleWidth: 1440,
            dayDate: new Date(2026, 11, 2),
            isLastColumn: true,
            isLastRow: true
        })
        verify(edge !== null)
        compare(findChild(edge, "rightBorder").visible, false)
        compare(findChild(edge, "bottomBorder").visible, false)
    }

    function test_month_grid_hides_outer_right_and_bottom_borders() {
        const grid = createTemporaryObject(monthGridComponent, testCase, {
            width: 1440,
            height: 900,
            today: new Date(2026, 11, 2)
        })
        verify(grid !== null)
        for (let row = 0; row < grid.weekCount; row++) {
            const week = findChild(grid, "weekRow" + row)
            verify(week !== null)
            for (let col = 0; col < 7; col++) {
                const cell = findChild(week, "weekRowDay" + col)
                verify(cell !== null)
                compare(findChild(cell, "rightBorder").visible, col < 6)
                compare(findChild(cell, "bottomBorder").visible,
                        row < grid.weekCount - 1)
            }
        }
    }

    function test_day_cell_theme_switches_foreground_and_today() {        const dark = createTemporaryObject(dayCellComponent, testCase, {
            width: 200,
            height: 130,
            scaleWidth: 1440,
            dayDate: new Date(2026, 11, 2),
            isToday: false,
            darkMode: true
        })
        verify(dark !== null)
        compare(findChild(dark, "dateNumberText").color, "#ffffff")

        const light = createTemporaryObject(dayCellComponent, testCase, {
            width: 200,
            height: 130,
            scaleWidth: 1440,
            dayDate: new Date(2026, 11, 2),
            isToday: false,
            darkMode: false
        })
        verify(light !== null)
        compare(findChild(light, "dateNumberText").color, "#111111")

        const lightToday = createTemporaryObject(dayCellComponent, testCase, {
            width: 200,
            height: 130,
            scaleWidth: 1440,
            dayDate: new Date(2026, 11, 2),
            isToday: true,
            darkMode: false
        })
        verify(lightToday !== null)
        compare(findChild(lightToday, "dateNumberText").color, "#ffffff")
        compare(findChild(lightToday, "todayCircle").color, "#111111")
    }

    function test_settings_dark_mode_toggle_emits() {
        const overlay = createTemporaryObject(settingsOverlayComponent, testCase, {
            darkMode: true
        })
        verify(overlay !== null)
        darkModeSpy.target = overlay
        darkModeSpy.clear()

        const toggle = findChild(overlay, "darkModeToggle")
        verify(toggle !== null)
        compare(toggle.checked, true)
        wait(20)
        mouseClick(toggle)
        compare(darkModeSpy.count, 1)
        compare(darkModeSpy.signalArguments[0][0], false)
    }

    function test_settings_moon_controls_require_calendar() {
        const overlay = createTemporaryObject(settingsOverlayComponent, testCase, {
            moonCalendarAvailable: false
        })
        verify(overlay !== null)
        const replace = findChild(overlay, "replaceMoonEventsToggle")
        const show = findChild(overlay, "showMoonPhasesToggle")
        verify(replace !== null)
        verify(show !== null)
        compare(replace.enabled, false)
        compare(show.enabled, false)
    }

    function test_settings_show_toggle_is_off_when_replacement_is_off() {
        const overlay = createTemporaryObject(settingsOverlayComponent, testCase, {
            moonCalendarAvailable: true,
            replaceMoonEvents: false,
            showMoonPhases: true
        })
        verify(overlay !== null)
        const replace = findChild(overlay, "replaceMoonEventsToggle")
        const show = findChild(overlay, "showMoonPhasesToggle")
        verify(replace !== null)
        verify(show !== null)
        compare(replace.enabled, true)
        compare(replace.checked, false)
        compare(show.enabled, false)
        compare(show.checked, false)
    }

    function test_settings_appearance_controls_emit() {
        const overlay = createTemporaryObject(settingsOverlayComponent, testCase, {
            moonCalendarAvailable: true,
            replaceMoonEvents: true,
            showMoonPhases: true,
            mergeSameEvents: false
        })
        verify(overlay !== null)
        replaceMoonSpy.target = overlay
        showMoonSpy.target = overlay
        mergeSpy.target = overlay
        clockFormatSpy.target = overlay
        replaceMoonSpy.clear()
        showMoonSpy.clear()
        mergeSpy.clear()
        clockFormatSpy.clear()

        const replace = findChild(overlay, "replaceMoonEventsToggle")
        const show = findChild(overlay, "showMoonPhasesToggle")
        const merge = findChild(overlay, "mergeSameEventsToggle")
        verify(replace !== null)
        verify(show !== null)
        verify(merge !== null)
        compare(replace.enabled, true)
        compare(show.enabled, true)
        wait(20)
        mouseClick(replace)
        mouseClick(show)
        mouseClick(merge)
        compare(replaceMoonSpy.count, 1)
        compare(replaceMoonSpy.signalArguments[0][0], false)
        compare(showMoonSpy.count, 1)
        compare(showMoonSpy.signalArguments[0][0], false)
        compare(mergeSpy.count, 1)
        compare(mergeSpy.signalArguments[0][0], true)

        const field = findChild(overlay, "clockFormatField")
        verify(field !== null)
        field.text = "ddd HH:mm"
        compare(clockFormatSpy.count, 1)
        compare(clockFormatSpy.signalArguments[0][0], "ddd HH:mm")
    }

    function test_settings_weather_controls_emit() {
        const overlay = createTemporaryObject(settingsOverlayComponent, testCase, {
            weatherEnabled: false,
            weatherLocation: "Louisville",
            astronomyLocation: "Frankfort"
        })
        verify(overlay !== null)
        weatherEnabledSpy.target = overlay
        weatherProviderSpy.target = overlay
        weatherLocationSpy.target = overlay
        astronomyLocationSpy.target = overlay
        weatherEnabledSpy.clear()
        weatherProviderSpy.clear()
        weatherLocationSpy.clear()
        astronomyLocationSpy.clear()

        const toggle = findChild(overlay, "weatherEnabledToggle")
        verify(toggle !== null)
        wait(20)
        mouseClick(toggle)
        compare(weatherEnabledSpy.count, 1)
        compare(weatherEnabledSpy.signalArguments[0][0], true)

        const provider = findChild(overlay, "weatherProviderCombo")
        verify(provider !== null)
        compare(provider.count, 1)

        const weatherField = findChild(overlay, "weatherLocationField")
        const astronomyField = findChild(overlay, "astronomyLocationField")
        verify(weatherField !== null)
        verify(astronomyField !== null)
        compare(weatherField.text, "Louisville")
        compare(astronomyField.text, "Frankfort")
        weatherField.text = "Nashville"
        weatherField.editingFinished()
        astronomyField.text = "Memphis"
        astronomyField.editingFinished()
        compare(weatherLocationSpy.count, 1)
        compare(weatherLocationSpy.signalArguments[0][0], "Nashville")
        compare(astronomyLocationSpy.count, 1)
        compare(astronomyLocationSpy.signalArguments[0][0], "Memphis")
    }

    function test_settings_close_button_follows_theme() {
        const light = createTemporaryObject(settingsOverlayComponent, testCase, {
            darkMode: false
        })
        verify(light !== null)
        wait(20)
        const lightClose = findChild(light, "settingsCloseButton")
        verify(lightClose !== null)
        compare(lightClose.contentItem.color, "#111111")

        const dark = createTemporaryObject(settingsOverlayComponent, testCase, {
            darkMode: true
        })
        verify(dark !== null)
        wait(20)
        const darkClose = findChild(dark, "settingsCloseButton")
        verify(darkClose !== null)
        compare(darkClose.contentItem.color, "#ffffff")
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
        const content = findChild(overlay, "settingsContent")
        verify(content !== null)
        const targetY = check.mapToItem(content, 0, 0).y
        content.contentY = Math.max(0, Math.min(targetY - 100,
            content.contentHeight - content.height))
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

    function test_event_editor_new_defaults_next_half_hour() {
        const editor = createEventEditor({ event: null })
        verify(editor !== null)
        compare(Format.isoDate(editor.startDate), "2026-12-02")
        compare(editor.startHour, 10)
        compare(editor.startMinute, 30)
        compare(editor.endHour, 11)
        compare(editor.endMinute, 30)
        compare(editor.calendarId, "c1")
        compare(editor.allDay, false)
        const recurrence = findChild(editor, "recurrenceEditor")
        verify(recurrence !== null)
        compare(recurrence.changed, false)
        compare(recurrence.specObject().frequency, "NONE")
        compare(editor.buildPayload().recurrence_mode, "none")
    }

    function test_event_editor_blocks_empty_title_and_end_before_start() {
        const editor = createEventEditor({ event: null })
        verify(editor !== null)
        saveRequestedSpy.target = editor
        saveRequestedSpy.clear()

        editor.submit()
        compare(saveRequestedSpy.count, 0)
        verify(editor.validationError.length > 0)
        const validation = findChild(editor, "validationError")
        verify(validation !== null)
        compare(validation.visible, true)
        compare(validation.text, editor.validationError)

        findChild(editor, "titleField").text = "Planning"
        editor.endHour = 9
        editor.endMinute = 30
        editor.submit()
        compare(saveRequestedSpy.count, 0)
        verify(editor.validationError.length > 0)
    }

    function test_event_editor_emits_timed_and_all_day_payloads() {
        const editor = createEventEditor({ event: null })
        verify(editor !== null)
        findChild(editor, "titleField").text = "Planning"

        editor.allDay = true
        editor.startDate = new Date(2026, 11, 2)
        editor.endDate = new Date(2026, 11, 4)
        const allDayPayload = editor.buildPayload()
        compare(allDayPayload.allDay, true)
        compare(allDayPayload.start.date, "2026-12-02")
        compare(allDayPayload.end.date, "2026-12-04")
        compare(allDayPayload.start.dateTime, undefined)
        compare(allDayPayload.end.dateTime, undefined)

        editor.allDay = false
        editor.startDate = new Date(2026, 11, 2)
        editor.startHour = 9
        editor.startMinute = 15
        editor.endDate = new Date(2026, 11, 2)
        editor.endHour = 10
        editor.endMinute = 45
        const timedPayload = editor.buildPayload()
        compare(timedPayload.allDay, false)
        compare(timedPayload.start.dateTime, "2026-12-02T09:15:00")
        compare(timedPayload.end.dateTime, "2026-12-02T10:45:00")
        compare(timedPayload.start.date, undefined)

        saveRequestedSpy.target = editor
        saveRequestedSpy.clear()
        editor.submit()
        compare(saveRequestedSpy.count, 1)
        compare(saveRequestedSpy.signalArguments[0][0].summary, "Planning")
        compare(saveRequestedSpy.signalArguments[0][0].start.dateTime,
                "2026-12-02T09:15:00")
    }

    function test_event_editor_loads_all_day_event_with_inclusive_end() {
        const event = {
            id: "a1",
            calendarId: "c1",
            summary: "Holiday",
            location: "Home",
            description: "Break",
            allDay: true,
            start: { date: "2026-12-02" },
            end: { date: "2026-12-05" },
            recurrence: [],
            recurrenceSpec: noneRecurrenceSpec()
        }
        const editor = createEventEditor({ event: event })
        verify(editor !== null)
        compare(editor.allDay, true)
        compare(Format.isoDate(editor.startDate), "2026-12-02")
        // Backend end 2026-12-05 is exclusive; UI end is inclusive.
        compare(Format.isoDate(editor.endDate), "2026-12-04")
        compare(findChild(editor, "titleField").text, "Holiday")
        compare(findChild(editor, "locationField").text, "Home")
        compare(findChild(editor, "descriptionField").text, "Break")
        const recurrence = findChild(editor, "recurrenceEditor")
        verify(recurrence !== null)
        compare(recurrence.changed, false)
        const payload = editor.buildPayload()
        compare(payload.end.date, "2026-12-04")
        compare(payload.recurrence_mode, "preserve")
        compare(payload.targetCalendarId, null)
    }

    function test_event_editor_moving_calendar_sets_target() {
        const event = {
            id: "e9",
            calendarId: "c1",
            summary: "Design review",
            allDay: false,
            start: { dateTime: "2026-12-02T09:00:00" },
            end: { dateTime: "2026-12-02T10:30:00" },
            recurrence: [],
            recurrenceSpec: noneRecurrenceSpec()
        }
        const editor = createEventEditor({ event: event })
        verify(editor !== null)
        compare(editor.startHour, 9)
        compare(editor.startMinute, 0)
        compare(editor.endHour, 10)
        compare(editor.endMinute, 30)
        compare(editor.buildPayload().targetCalendarId, null)

        editor.calendarId = "c2"
        const payload = editor.buildPayload()
        compare(payload.calendarId, "c2")
        compare(payload.targetCalendarId, "c2")
    }

    function test_event_editor_blocks_invalid_custom_repeat() {
        const editor = createEventEditor({ event: null })
        verify(editor !== null)
        findChild(editor, "titleField").text = "Standup"
        const recurrence = findChild(editor, "recurrenceEditor")
        verify(recurrence !== null)
        recurrence.choosePreset(6)
        // Default custom weekly day is the start weekday (Wednesday);
        // clearing it must block the save.
        recurrence.setWeekday("WE", false)
        compare(recurrence.specObject().weekdays.length, 0)
        saveRequestedSpy.target = editor
        saveRequestedSpy.clear()
        editor.submit()
        compare(saveRequestedSpy.count, 0)
        verify(editor.validationError.length > 0)
    }

    function test_recurrence_editor_weekly_preset_uses_start_weekday() {
        const editor = createTemporaryObject(recurrenceEditorComponent, testCase, {
            width: 600,
            height: 420,
            startDate: new Date(2026, 11, 1),
            spec: noneRecurrenceSpec()
        })
        verify(editor !== null)
        compare(editor.changed, false)
        compare(editor.presetIndex, 0)

        editor.choosePreset(2)
        const spec = editor.specObject()
        compare(spec.frequency, "WEEKLY")
        compare(spec.interval, 1)
        compare(spec.weekdays.length, 1)
        compare(spec.weekdays[0], "TU")
        compare(spec.end_type, "never")
        compare(spec.until, null)
        compare(spec.count, null)
        compare(editor.changed, true)
    }

    function test_event_editor_resyncs_controls_when_reused() {
        const first = {
            id: "e1",
            calendarId: "c1",
            summary: "First",
            allDay: false,
            start: { dateTime: "2026-12-02T09:00:00" },
            end: { dateTime: "2026-12-02T10:00:00" },
            recurrence: []
        }
        const editor = createEventEditor({ event: first })
        verify(editor !== null)

        // Simulate user edits, which break the TimePicker/Switch/popup
        // bindings in ways a plain property reload would not repair.
        findChild(editor, "startTimePicker").hours = 7
        compare(editor.startHour, 7)
        findChild(editor, "allDaySwitch").checked = true
        findChild(editor, "startDatePopup").value = new Date(2026, 11, 20)

        const second = {
            id: "e2",
            calendarId: "c1",
            summary: "Second",
            allDay: false,
            start: { dateTime: "2026-12-04T14:15:00" },
            end: { dateTime: "2026-12-04T15:45:00" },
            recurrence: []
        }
        editor.event = second
        editor.loadEvent()
        compare(editor.startHour, 14)
        compare(editor.startMinute, 15)
        compare(findChild(editor, "startTimePicker").hours, 14)
        compare(findChild(editor, "startTimePicker").minutes, 15)
        compare(findChild(editor, "allDaySwitch").checked, false)
        compare(Format.isoDate(findChild(editor, "startDatePopup").value),
                "2026-12-04")

        editor.event = {
            id: "e3",
            calendarId: "c1",
            summary: "All day",
            allDay: true,
            start: { date: "2026-12-05" },
            end: { date: "2026-12-07" },
            recurrence: []
        }
        editor.loadEvent()
        compare(editor.allDay, true)
        compare(findChild(editor, "allDaySwitch").checked, true)
        compare(editor.endDate.getDate(), 6)
    }

    function test_event_editor_start_date_change_updates_weekly_preset() {
        const editor = createEventEditor({ event: null })
        verify(editor !== null)
        const recurrence = findChild(editor, "recurrenceEditor")
        verify(recurrence !== null)

        editor.startDate = new Date(2026, 11, 1) // Tuesday
        compare(Format.isoDate(recurrence.startDate), "2026-12-01")
        recurrence.choosePreset(2)
        compare(recurrence.specObject().weekdays[0], "TU")

        // Moving the start date again keeps an already-selected Weekly rule
        // aligned with the new start weekday.
        editor.startDate = new Date(2026, 10, 30) // Monday
        compare(recurrence.specObject().weekdays[0], "MO")
    }

    function test_event_editor_blocks_missing_calendar() {
        const editor = createEventEditor({
            event: null,
            calendars: [],
            defaultCalendarId: ""
        })
        verify(editor !== null)
        findChild(editor, "titleField").text = "Orphan"
        saveRequestedSpy.target = editor
        saveRequestedSpy.clear()
        editor.submit()
        compare(saveRequestedSpy.count, 0)
        verify(editor.validationError.indexOf("calendar") !== -1)
    }

    function test_recurrence_editor_null_spec_defaults_to_none() {
        const editor = createTemporaryObject(recurrenceEditorComponent, testCase, {
            startDate: new Date(2026, 11, 1)
        })
        verify(editor !== null)
        compare(editor.presetIndex, 0)
        compare(editor.frequency, "NONE")
        compare(editor.specObject().frequency, "NONE")
        compare(editor.changed, false)
    }

    function test_recurrence_editor_non_weekly_clears_weekdays() {
        const editor = createTemporaryObject(recurrenceEditorComponent, testCase, {
            startDate: new Date(2026, 11, 1),
            spec: noneRecurrenceSpec()
        })
        verify(editor !== null)
        editor.choosePreset(2)
        compare(editor.specObject().weekdays[0], "TU")
        editor.chooseCustomFrequency("MONTHLY")
        compare(editor.specObject().frequency, "MONTHLY")
        compare(editor.specObject().weekdays.length, 0)

        const monthly = createTemporaryObject(recurrenceEditorComponent, testCase, {
            startDate: new Date(2026, 11, 1),
            spec: {
                frequency: "MONTHLY", interval: 1, weekdays: ["MO"],
                end_type: "never", until: null, count: null
            }
        })
        verify(monthly !== null)
        compare(monthly.presetIndex, 4)
        compare(monthly.specObject().weekdays.length, 0)
    }

    function test_recurrence_editor_custom_frequency_selector() {
        const editor = createTemporaryObject(recurrenceEditorComponent, testCase, {
            startDate: new Date(2026, 11, 2)
        })
        verify(editor !== null)
        editor.choosePreset(6)
        editor.chooseCustomFrequency("MONTHLY")
        editor.interval = 3
        const spec = editor.specObject()
        compare(spec.frequency, "MONTHLY")
        compare(spec.interval, 3)
        const combo = findChild(editor, "customFrequencyCombo")
        verify(combo !== null)
        compare(combo.currentIndex, 2)
    }

    function test_recurrence_editor_count_end_defaults_to_ten() {
        const editor = createTemporaryObject(recurrenceEditorComponent, testCase, {
            startDate: new Date(2026, 11, 2)
        })
        verify(editor !== null)
        editor.choosePreset(6)
        editor.endType = "count"
        const spec = editor.specObject()
        compare(spec.end_type, "count")
        compare(spec.count, 10)
    }

    function test_recurrence_editor_custom_every_two_weeks_round_trips() {
        const editor = createTemporaryObject(recurrenceEditorComponent, testCase, {
            width: 600,
            height: 420,
            startDate: new Date(2026, 11, 1),
            spec: noneRecurrenceSpec()
        })
        verify(editor !== null)
        editor.choosePreset(6)
        editor.setWeekday("TU", false)
        editor.setWeekday("MO", true)
        editor.setWeekday("WE", true)
        editor.interval = 2
        editor.endType = "count"
        editor.count = 5

        verify(findChild(editor, "intervalSpin") !== null)
        verify(findChild(editor, "weekdayMO") !== null)
        verify(findChild(editor, "weekdayWE") !== null)
        verify(findChild(editor, "endTypeCombo") !== null)
        verify(findChild(editor, "untilPopup") !== null)
        verify(findChild(editor, "countSpin") !== null)
        compare(findChild(editor, "weekdayMO").text, "M")

        const spec = editor.specObject()
        compare(spec.frequency, "WEEKLY")
        compare(spec.interval, 2)
        compare(JSON.stringify(spec.weekdays), JSON.stringify(["MO", "WE"]))
        compare(spec.end_type, "count")
        compare(spec.count, 5)
        compare(spec.until, null)
        compare(editor.changed, true)

        const loaded = createTemporaryObject(recurrenceEditorComponent, testCase, {
            width: 600,
            height: 420,
            startDate: new Date(2026, 11, 1),
            spec: spec
        })
        verify(loaded !== null)
        compare(loaded.presetIndex, 6)
        compare(loaded.changed, false)
        compare(JSON.stringify(loaded.specObject()), JSON.stringify(spec))
    }

    function test_recurrence_editor_loaded_spec_and_changed_flag() {
        const spec = {
            frequency: "WEEKLY", interval: 1, weekdays: ["TU"],
            end_type: "never", until: null, count: null
        }
        const editor = createTemporaryObject(recurrenceEditorComponent, testCase, {
            width: 600,
            height: 420,
            startDate: new Date(2026, 11, 1),
            spec: spec
        })
        verify(editor !== null)
        compare(editor.presetIndex, 2)
        compare(editor.changed, false)
        compare(JSON.stringify(editor.specObject()), JSON.stringify(spec))

        editor.setWeekday("WE", true)
        compare(editor.changed, true)
        compare(editor.presetIndex, 6)
        compare(JSON.stringify(editor.specObject().weekdays),
                JSON.stringify(["TU", "WE"]))
    }

    function test_needs_scope_prompt_for_recurring_events() {
        compare(CalendarMath.needsScopePrompt({ recurringEventId: "series-1" }), true)
        compare(CalendarMath.needsScopePrompt(
            { recurrence: ["RRULE:FREQ=WEEKLY;BYDAY=TU"] }), true)
        compare(CalendarMath.needsScopePrompt({ recurrence: [] }), false)
        compare(CalendarMath.needsScopePrompt({}), false)
        compare(CalendarMath.needsScopePrompt(null), false)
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
        verify(source.indexOf("events: root.displayEvents") !== -1)
        verify(source.indexOf("calendarMap: root.calendarMap") !== -1)
        verify(source.indexOf("Format.customClock(root.now, root.clockFormat)") !== -1)
        verify(source.indexOf("CalendarMath.displayEvents") !== -1)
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
