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
    property var moonDetails: ({})
    property var weather: ({})
    property var calendarMap: ({})
    // MonthGrid passes its height-fitted basis; standalone use falls back to width.
    property real scaleWidth: width
    property bool darkMode: true
    property bool isLastWeek: false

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
    readonly property real padding: Style.px(scaleWidth, 8)
    readonly property real numberSize: Style.px(scaleWidth, 24)
    readonly property real dateGap: Style.px(scaleWidth, 2)
    readonly property real dateRowHeight: padding + numberSize + dateGap
    readonly property real barHeight: Math.max(1, Style.px(scaleWidth, 17))
    readonly property real moreReserve: Style.px(scaleWidth, 14)
    readonly property real minChipHeight: Math.max(1, Style.px(scaleWidth, 12))
    readonly property real chipGap: Style.px(scaleWidth, 1)

    // laneBudget describes the preferred target-size capability. The fitted
    // budgets additionally cap lanes to the pixels this row actually has and
    // hand chip lanes that this week does not need back to all-day bars.
    readonly property var baseBudget: CalendarMath.laneBudget(height)
    readonly property int fittedBarBudget: {
        var available = height - dateRowHeight - moreReserve
        if (available <= 0) {
            return 0
        }
        return Math.max(0, Math.min(baseBudget.bars,
            Math.floor(available / barHeight)))
    }
    readonly property int fittedChipBudget: {
        var available = height - dateRowHeight - fittedBarBudget * barHeight - moreReserve
        if (available <= 0) {
            return 0
        }
        var step = minChipHeight + chipGap
        return Math.max(1, Math.min(baseBudget.chips,
            Math.floor((available + chipGap) / step)))
    }
    readonly property var budget: ({ bars: fittedBarBudget, chips: fittedChipBudget })

    readonly property var weekLayout: CalendarMath.layoutWeek(weekStart, events, budget)
    readonly property var bars: weekLayout.bars
    readonly property var dayLayouts: weekLayout.days
    readonly property real barSpace: weekLayout.barLaneCount * barHeight

    function phaseFor(date) {
        if (!root.moonPhases) {
            return ""
        }
        return root.moonPhases[Format.isoDate(date)] || ""
    }

    function weatherFor(date) {
        var key = Format.isoDate(date)
        return root.weather && root.weather[key] ? root.weather[key] : null
    }

    function moonTooltipFor(date) {
        var phase = root.phaseFor(date)
        if (phase === "") {
            return ""
        }
        var key = Format.isoDate(date)
        var detail = root.moonDetails ? root.moonDetails[key] : null
        var phaseText = detail && detail.phaseText
            ? detail.phaseText : CalendarMath.phaseLabel(phase)
        if (detail && detail.timeText) {
            return phaseText + "\n" + detail.timeText
        }
        return phaseText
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

    function calendarColorsFor(event) {
        var list = event && event.mergedEvents ? event.mergedEvents : [event]
        var colors = []
        for (var i = 0; i < list.length; i++) {
            colors.push(root.calendarColorFor(list[i]))
        }
        return colors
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
                scaleWidth: root.scaleWidth
                dayDate: modelData
                isToday: CalendarMath.isSameDay(modelData, root.today)
                isOtherMonth: !CalendarMath.isSameMonth(modelData, root.today)
                moonPhase: root.phaseFor(modelData)
                moonTooltip: root.moonTooltipFor(modelData)
                weather: root.weatherFor(modelData)
                chips: root.dayLayouts[index] ? root.dayLayouts[index].chips : []
                hiddenCount: root.dayLayouts[index] ? root.dayLayouts[index].hiddenCount : 0
                barSpace: root.barSpace
                calendarMap: root.calendarMap
                darkMode: root.darkMode
                isLastColumn: index === 6
                isLastRow: root.isLastWeek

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
            y: root.dateRowHeight + modelData.lane * root.barHeight
            width: modelData.span * root.cellWidth
            height: root.barHeight
            event: modelData.event
            calendarColor: root.calendarColorFor(modelData.event)
            colors: root.calendarColorsFor(modelData.event)
            col: modelData.col
            span: modelData.span
            cellWidth: root.cellWidth
            barHeight: root.barHeight
            scaleWidth: root.scaleWidth
            opacity: root.barIsDimmed(modelData) ? 0.42 : 1.0

            onClicked: function (event, anchorItem) {
                root.eventClicked(event, anchorItem)
            }
        }
    }
}
