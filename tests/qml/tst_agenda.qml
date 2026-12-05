import QtQuick
import QtTest
import "../../package/contents/ui/Format.js" as Format
import "../../package/contents/ui/CalendarMath.js" as CalendarMath

TestCase {
    id: testCase
    name: "Agenda"
    when: windowShown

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
}
