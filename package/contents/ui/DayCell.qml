import QtQuick
import "Style.js" as Style

Item {
    id: root

    property date dayDate: new Date()
    property bool isToday: false
    property bool isOtherMonth: false
    property string moonPhase: ""
    property string moonTooltip: ""
    property var chips: []
    property int hiddenCount: 0
    property real barSpace: 0
    property var calendarMap: ({})

    signal eventClicked(var event, var anchorItem)
    signal moreClicked(var date, var anchorItem)

    property bool darkMode: true
    property bool isLastColumn: false
    property bool isLastRow: false

    AgendaTheme {
        id: theme
        darkMode: root.darkMode
    }

    // px() is calibrated to the whole grid width; a cell is only 1/7 of it.
    property real scaleWidth: width
    readonly property real padding: Style.px(scaleWidth, 8)
    readonly property real numberSize: Style.px(scaleWidth, 24)
    readonly property real dateGap: Style.px(scaleWidth, 2)
    readonly property real dateRowHeight: padding + numberSize + dateGap
    readonly property real moreHeight: Style.px(scaleWidth, 12)
    readonly property real bottomInset: Style.px(scaleWidth, 2)
    readonly property real chipGap: Style.px(scaleWidth, 1)
    readonly property real maxChipHeight: Style.px(scaleWidth, 16)
    readonly property real minChipHeight: Math.max(1, Style.px(scaleWidth, 12))
    readonly property real chipTop: dateRowHeight + barSpace
    readonly property real chipsAreaHeight: Math.max(0, height - chipTop
        - (hiddenCount > 0 ? moreHeight + bottomInset : bottomInset))
    // Shrink chips just enough that every chip layoutWeek returned stays
    // visible; at the target-size 130 px cell this stays around 15-16 px.
    readonly property real chipHeight: {
        var count = chips ? chips.length : 0
        if (count <= 0) {
            return 0
        }
        var available = chipsAreaHeight - chipGap * (count - 1)
        return Math.max(0, Math.min(maxChipHeight, available / count))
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

    Rectangle {
        anchors.fill: parent
        visible: root.isToday
        color: theme.todayTint
    }

    // Hairline column separator; the outer right edge stays clean.
    Rectangle {
        objectName: "rightBorder"
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        width: 1
        color: theme.line
        visible: !root.isLastColumn
    }

    // Hairline row separator; the outer bottom edge stays clean.
    Rectangle {
        objectName: "bottomBorder"
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 1
        color: theme.line
        visible: !root.isLastRow
    }

    Rectangle {
        objectName: "todayCircle"
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.leftMargin: root.padding
        anchors.topMargin: root.padding
        width: root.numberSize
        height: root.numberSize
        radius: width / 2
        color: theme.todayBackground
        visible: root.isToday
    }

    Text {
        objectName: "dateNumberText"
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.leftMargin: root.padding
        anchors.topMargin: root.padding
        width: root.numberSize
        height: root.numberSize
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        text: root.dayDate.getDate()
        color: root.isToday ? theme.todayForeground : theme.foreground
        opacity: root.isOtherMonth ? 0.34 : 1.0
        font.pixelSize: Style.px(root.scaleWidth, 15)
        font.weight: root.isToday ? Font.DemiBold : Font.Normal
    }

    MoonIcon {
        objectName: "moonIcon"
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.rightMargin: root.padding
        anchors.topMargin: root.padding
        width: Style.px(root.scaleWidth, 13)
        height: width
        phase: root.moonPhase
        tooltipText: root.moonTooltip
        darkMode: root.darkMode
        opacity: 0.55
        visible: root.moonPhase !== ""
    }

    // Chips sit below the bar lanes; a bottom `+N more` label counts every
    // hidden bar and chip for this day.
    Text {
        id: moreLabel
        objectName: "moreLabel"
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.leftMargin: root.padding
        anchors.rightMargin: root.padding
        anchors.bottomMargin: root.bottomInset
        height: root.moreHeight
        verticalAlignment: Text.AlignVCenter
        text: "+" + root.hiddenCount + " more"
        color: theme.muted
        opacity: root.isOtherMonth ? 0.42 : 1.0
        font.pixelSize: Style.px(root.scaleWidth, 10)
        visible: root.hiddenCount > 0

        TapHandler {
            onTapped: root.moreClicked(root.dayDate, moreLabel)
        }
    }

    Item {
        id: chipContainer
        objectName: "chipContainer"
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.topMargin: root.chipTop
        anchors.bottom: parent.bottom
        anchors.bottomMargin: root.hiddenCount > 0
            ? root.moreHeight + root.bottomInset : root.bottomInset
        opacity: root.isOtherMonth ? 0.42 : 1.0
        clip: true

        Column {
            anchors.fill: parent
            spacing: root.chipGap

            Repeater {
                model: root.chips

                delegate: EventChip {
                    objectName: "eventChip" + index
                    width: parent.width
                    height: root.chipHeight
                    event: modelData
                    calendarColor: root.calendarColorFor(modelData)
                    colors: root.calendarColorsFor(modelData)
                    scaleWidth: root.scaleWidth
                    darkMode: root.darkMode

                    onClicked: function (event, anchorItem) {
                        root.eventClicked(event, anchorItem)
                    }
                }
            }
        }
    }
}
