import QtQuick
import "CalendarMath.js" as CalendarMath
import "Format.js" as Format
import "Style.js" as Style

Item {
    id: root

    property date weekStart: new Date()
    property var events: []
    property date today: new Date()
    property var moonPhases: ({})
    property var calendarMap: ({})

    signal eventClicked(var event, var anchorItem)
    signal moreClicked(var date, var anchorItem)

    readonly property var days: {
        var result = []
        for (var i = 0; i < 7; i++) {
            result.push(new Date(weekStart.getFullYear(), weekStart.getMonth(),
                                 weekStart.getDate() + i))
        }
        return result
    }

    readonly property real cellWidth: width / 7
    readonly property real padding: Style.px(width, 8)
    readonly property real numberSize: Style.px(width, 24)
    readonly property real dateGap: Style.px(width, 2)
    readonly property real dateRowHeight: padding + numberSize + dateGap
    readonly property real barHeight: Style.px(width, 17)
    readonly property var budget: CalendarMath.laneBudget(height)
    readonly property var weekLayout: CalendarMath.layoutWeek(weekStart, events, budget)
    readonly property var bars: weekLayout.bars
    readonly property var dayLayouts: weekLayout.days
    readonly property real barSpace: bars.length * barHeight

    function phaseFor(date) {
        if (!root.moonPhases) {
            return ""
        }
        return root.moonPhases[Format.isoDate(date)] || ""
    }

    function calendarColorFor(event) {
        if (!event || !root.calendarMap) {
            return "#039be5"
        }
        var calendar = root.calendarMap[event.calendarId]
        if (calendar && typeof calendar.backgroundColor === "string"
                && calendar.backgroundColor !== "") {
            return calendar.backgroundColor
        }
        return "#039be5"
    }

    // Dim a bar only when every day it covers belongs to an adjacent month.
    function barIsDimmed(bar) {
        var start = root.days[bar.col]
        if (!start) {
            return false
        }
        for (var i = 0; i < bar.span; i++) {
            var date = new Date(start.getFullYear(), start.getMonth(), start.getDate() + i)
            if (CalendarMath.isSameMonth(date, root.today)) {
                return false
            }
        }
        return true
    }

    Row {
        anchors.fill: parent

        Repeater {
            model: root.days

            delegate: DayCell {
                objectName: "weekRowDay" + index
                width: root.cellWidth
                height: root.height
                scaleWidth: root.width
                dayDate: modelData
                isToday: CalendarMath.isSameDay(modelData, root.today)
                isOtherMonth: !CalendarMath.isSameMonth(modelData, root.today)
                moonPhase: root.phaseFor(modelData)
                chips: root.dayLayouts[index] ? root.dayLayouts[index].chips : []
                hiddenCount: root.dayLayouts[index] ? root.dayLayouts[index].hiddenCount : 0
                barSpace: root.barSpace
                calendarMap: root.calendarMap

                onEventClicked: function (event, anchorItem) {
                    root.eventClicked(event, anchorItem)
                }
                onMoreClicked: function (date, anchorItem) {
                    root.moreClicked(date, anchorItem)
                }
            }
        }
    }

    // Bars overlay the cell row so a multi-day event reads as one rectangle.
    Repeater {
        model: root.bars

        delegate: EventBar {
            objectName: "eventBar" + index
            x: modelData.col * root.cellWidth
            y: root.dateRowHeight + index * root.barHeight
            width: modelData.span * root.cellWidth
            height: root.barHeight
            event: modelData.event
            calendarColor: root.calendarColorFor(modelData.event)
            col: modelData.col
            span: modelData.span
            cellWidth: root.cellWidth
            barHeight: root.barHeight
            scaleWidth: root.width
            opacity: root.barIsDimmed(modelData) ? 0.42 : 1.0

            onClicked: function (event, anchorItem) {
                root.eventClicked(event, anchorItem)
            }
        }
    }
}
