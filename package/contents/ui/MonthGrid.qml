import QtQuick
import "CalendarMath.js" as CalendarMath
import "Style.js" as Style

Item {
    id: root

    property date today: new Date()
    property var events: []
    property var moonPhases: ({})
    property var moonDetails: ({})
    property var weather: ({})
    property var calendarMap: ({})
    property bool darkMode: true

    AgendaTheme {
        id: theme
        darkMode: root.darkMode
    }

    // Keyed on year/month so the 1-second clock tick does not rebuild the grid.
    readonly property int displayYear: today.getFullYear()
    readonly property int displayMonth: today.getMonth()
    readonly property var weeks: CalendarMath.weeksForMonth(new Date(displayYear, displayMonth, 1))
    readonly property int weekCount: weeks.length

    // Width-only scaling makes chrome huge on wide, short grids and squeezes
    // the event lanes out of the row. Cap the basis at the 16:9 height fit.
    readonly property real scaleWidth: Math.min(width, Math.max(0, height) * 16 / 9)
    readonly property real weekdayHeight: Style.px(scaleWidth, 26)

    signal eventClicked(var event, var anchorItem)
    signal moreClicked(var date, var anchorItem)

    Column {
        anchors.fill: parent

        Row {
            id: weekdayRow
            width: parent.width
            height: root.weekdayHeight

            Repeater {
                model: ["SUN", "MON", "TUE", "WED", "THU", "FRI", "SAT"]

                delegate: Item {
                    width: weekdayRow.width / 7
                    height: weekdayRow.height

                    Text {
                        anchors.left: parent.left
                        anchors.leftMargin: Style.px(root.scaleWidth, 8)
                        anchors.verticalCenter: parent.verticalCenter
                        objectName: "weekdayLabel"
                        text: modelData
                        color: theme.muted
                        font.pixelSize: Style.px(root.scaleWidth, 11)
                        font.letterSpacing: Style.px(root.scaleWidth, 1.5)
                        font.weight: Font.DemiBold
                    }
                }
            }
        }

        Item {
            id: weeksHost
            width: parent.width
            height: parent.height - root.weekdayHeight

            Repeater {
                model: root.weeks

                delegate: WeekRow {
                    objectName: "weekRow" + index
                    x: 0
                    y: index * (weeksHost.height / root.weekCount)
                    width: weeksHost.width
                    height: weeksHost.height / root.weekCount
                    scaleWidth: root.scaleWidth
                    weekStart: modelData
                    today: root.today
                    events: root.events
                    moonPhases: root.moonPhases
                    moonDetails: root.moonDetails
                    weather: root.weather
                    calendarMap: root.calendarMap
                    darkMode: root.darkMode
                    isLastWeek: index === root.weekCount - 1

                    onEventClicked: function (event, anchorItem) {
                        root.eventClicked(event, anchorItem)
                    }
                    onMoreClicked: function (date, anchorItem) {
                        root.moreClicked(date, anchorItem)
                    }
                }
            }
        }
    }
}
