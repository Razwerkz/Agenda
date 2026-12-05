import QtQuick
import "CalendarMath.js" as CalendarMath
import "Format.js" as Format

Item {
    id: root

    property date weekStart: new Date()
    property var events: []
    property date today: new Date()
    property var moonPhases: ({})
    property var calendarMap: ({})

    readonly property var days: {
        var result = []
        for (var i = 0; i < 7; i++) {
            result.push(new Date(weekStart.getFullYear(), weekStart.getMonth(),
                                 weekStart.getDate() + i))
        }
        return result
    }

    function phaseFor(date) {
        if (!root.moonPhases) {
            return ""
        }
        return root.moonPhases[Format.isoDate(date)] || ""
    }

    Row {
        anchors.fill: parent

        Repeater {
            model: root.days

            delegate: DayCell {
                objectName: "weekRowDay" + index
                width: root.width / 7
                height: root.height
                scaleWidth: root.width
                dayDate: modelData
                isToday: CalendarMath.isSameDay(modelData, root.today)
                isOtherMonth: !CalendarMath.isSameMonth(modelData, root.today)
                moonPhase: root.phaseFor(modelData)
                chips: []
                hiddenCount: 0
                barSpace: 0
            }
        }
    }
}
