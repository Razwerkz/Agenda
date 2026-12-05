import QtQuick
import QtTest
import "../../package/contents/ui"
import "../../package/contents/ui/Format.js" as Format
import "../../package/contents/ui/CalendarMath.js" as CalendarMath

TestCase {
    id: testCase
    name: "Agenda"
    when: windowShown

    Component {
        id: monthGridComponent
        MonthGrid {}
    }

    Component {
        id: weekRowComponent
        WeekRow {}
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
        const firstRow = findChild(grid, "weekRow0")
        verify(firstRow !== null)
        compare(firstRow.width, 1440)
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
}
