import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import "CalendarMath.js" as CalendarMath
import "Format.js" as Format
import "Style.js" as Style

// Floating full-day list opened from a cell's "+N more". It shows every event
// for that day, not just the ones the week cell had room for.
Item {
    id: root

    property date date: new Date()
    property var events: []
    property var calendarMap: ({})
    // Clicked "+N more" position, already mapped into this item's parent space.
    property real anchorX: 0
    property real anchorY: 0
    property bool darkMode: true

    signal eventClicked(var event, var anchorItem)
    signal closed()

    AgendaTheme {
        id: theme
        darkMode: root.darkMode
    }

    width: parent ? parent.width : 0
    height: parent ? parent.height : 0
    focus: true

    readonly property var dayEvents: CalendarMath.eventsForDay(root.events, root.date)
    readonly property real scaleWidth: Math.min(root.width, Math.max(0, root.height) * 16 / 9)
    readonly property real margin: Style.px(root.scaleWidth, 20)
    readonly property real padding: Style.px(root.scaleWidth, 16)
    readonly property real rowHeight: Style.px(root.scaleWidth, 44)
    readonly property real cardWidth: Math.max(0, Math.min(Style.px(root.scaleWidth, 420),
        root.width - root.margin * 2))
    readonly property real maxListHeight: Style.px(root.scaleWidth, 300)
    readonly property real cardHeight: Math.max(0, Math.min(
        contentColumn.implicitHeight + root.padding * 2, root.height - root.margin * 2))
    readonly property real gap: Style.px(root.scaleWidth, 8)
    readonly property bool flipAbove: (root.anchorY + root.gap + root.cardHeight
            > root.height - root.margin)
        && (root.anchorY - root.gap - root.cardHeight >= root.margin)
    readonly property real desiredY: root.flipAbove
        ? root.anchorY - root.gap - root.cardHeight
        : root.anchorY + root.gap
    readonly property real cardX: Math.max(root.margin,
        Math.min(root.anchorX, root.width - root.cardWidth - root.margin))
    readonly property real cardY: Math.max(root.margin, Math.min(root.desiredY,
        Math.max(root.margin, root.height - root.cardHeight - root.margin)))

    function calendarNameFor(event) {
        if (!event) {
            return ""
        }
        var calendar = root.calendarMap ? root.calendarMap[event.calendarId] : null
        if (calendar) {
            return "" + (calendar.summary || calendar.id || "")
        }
        return event.calendarId ? "" + event.calendarId : ""
    }

    function calendarColorFor(event) {
        var calendar = event && root.calendarMap
            ? root.calendarMap[event.calendarId] : null
        if (calendar && typeof calendar.backgroundColor === "string"
                && calendar.backgroundColor !== "") {
            return calendar.backgroundColor
        }
        return "#039be5"
    }

    function timeLabelFor(event) {
        if (!event) {
            return ""
        }
        if (CalendarMath.eventIsAllDay(event)) {
            return "All day"
        }
        if (event.start && event.start.dateTime) {
            var start = CalendarMath.parseDateTime(event.start.dateTime)
            if (start && !isNaN(start.getTime())) {
                return Format.time(start)
            }
        }
        return ""
    }

    function requestClose() {
        root.closed()
    }

    MouseArea {
        anchors.fill: parent
        onClicked: root.requestClose()
    }

    Rectangle {
        id: shadow
        x: root.cardX
        y: root.cardY + Style.px(root.scaleWidth, 5)
        width: root.cardWidth
        height: root.cardHeight
        radius: Style.px(root.scaleWidth, 14)
        color: Qt.rgba(0, 0, 0, 0.38)
        z: 1
    }

    Rectangle {
        id: card
        objectName: "dayEventsList"
        x: root.cardX
        y: root.cardY
        width: root.cardWidth
        height: root.cardHeight
        radius: Style.px(root.scaleWidth, 14)
        color: theme.glass
        border.width: 1
        border.color: theme.glassBorder
        clip: true
        z: 2

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            onPressed: function (mouse) { mouse.accepted = true }
            onReleased: function (mouse) { mouse.accepted = true }
        }

        Column {
            id: contentColumn
            x: root.padding
            y: root.padding
            width: Math.max(0, card.width - root.padding * 2)
            spacing: Style.px(root.scaleWidth, 8)

            RowLayout {
                width: contentColumn.width
                spacing: Style.px(root.scaleWidth, 8)

                Text {
                    objectName: "dayListHeader"
                    Layout.fillWidth: true
                    text: Format.header(root.date)
                    color: theme.foreground
                    font.pixelSize: Style.px(root.scaleWidth, 14)
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }

                QQC2.Button {
                    objectName: "dayListCloseButton"
                    text: "✕"
                    flat: true
                    onClicked: root.requestClose()

                    contentItem: Text {
                        text: "✕"
                        color: theme.foreground
                        font.pixelSize: Style.px(root.scaleWidth, 12)
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                }
            }

            Rectangle {
                width: contentColumn.width
                height: 1
                color: theme.line
            }

            Flickable {
                id: listFlick
                width: contentColumn.width
                height: Math.min(rowsColumn.implicitHeight, root.maxListHeight)
                contentWidth: width
                contentHeight: rowsColumn.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                interactive: contentHeight > height

                Column {
                    id: rowsColumn
                    width: listFlick.width

                    Repeater {
                        model: root.dayEvents

                        delegate: Item {
                            id: rowItem
                            objectName: "dayListRow" + index
                            width: rowsColumn.width
                            height: root.rowHeight

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: Style.px(root.scaleWidth, 4)
                                anchors.rightMargin: Style.px(root.scaleWidth, 4)
                                spacing: Style.px(root.scaleWidth, 8)

                                Rectangle {
                                    Layout.preferredWidth: Style.px(root.scaleWidth, 8)
                                    Layout.preferredHeight: Style.px(root.scaleWidth, 8)
                                    Layout.alignment: Qt.AlignVCenter
                                    radius: width / 2
                                    color: root.calendarColorFor(modelData)
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 0

                                    Text {
                                        Layout.fillWidth: true
                                        text: modelData && modelData.summary
                                            ? "" + modelData.summary : "(No title)"
                                        color: theme.foreground
                                        font.pixelSize: Style.px(root.scaleWidth, 12)
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: root.calendarNameFor(modelData)
                                        color: theme.muted
                                        font.pixelSize: Style.px(root.scaleWidth, 10)
                                        elide: Text.ElideRight
                                    }
                                }

                                Text {
                                    Layout.alignment: Qt.AlignVCenter
                                    text: root.timeLabelFor(modelData)
                                    color: theme.muted
                                    font.pixelSize: Style.px(root.scaleWidth, 10)
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                onClicked: root.eventClicked(modelData, rowItem)
                            }
                        }
                    }
                }
            }
        }
    }

    Keys.onEscapePressed: {
        if (root.visible) {
            root.requestClose()
        }
    }

    Component.onCompleted: root.forceActiveFocus()
    onVisibleChanged: {
        if (root.visible) {
            root.forceActiveFocus()
        }
    }
}
