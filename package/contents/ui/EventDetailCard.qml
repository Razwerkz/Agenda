import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import "CalendarMath.js" as CalendarMath
import "Format.js" as Format
import "Style.js" as Style

// Self-contained so qmltestrunner can instantiate it without the Plasma
// applet or a live ApiClient. main.qml anchors it over the whole widget.
Item {
    id: root

    property var event: null
    property var calendar: null
    property bool readOnly: false
    // Clicked chip/bar position, already mapped into this item's parent space.
    property real anchorX: 0
    property real anchorY: 0
    property bool darkMode: true

    signal editRequested()
    signal deleteRequested()
    signal closed()

    AgendaTheme {
        id: theme
        darkMode: root.darkMode
    }

    width: parent ? parent.width : 0
    height: parent ? parent.height : 0
    focus: true

    readonly property real scaleWidth: Math.min(root.width, Math.max(0, root.height) * 16 / 9)
    readonly property real margin: Style.px(root.scaleWidth, 20)
    readonly property real padding: Style.px(root.scaleWidth, 18)
    readonly property real cardWidth: Math.max(0, Math.min(Style.px(root.scaleWidth, 380),
        root.width - root.margin * 2))
    readonly property real maxHeight: Math.max(0, root.height - root.margin * 2)
    readonly property real cardHeight: Math.max(0, Math.min(
        contentColumn.implicitHeight + root.padding * 2, root.maxHeight))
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

    readonly property string titleText: root.event && root.event.summary
        ? "" + root.event.summary : "(No title)"
    readonly property string calendarNameText: {
        if (root.calendar) {
            var name = root.calendar.summary || root.calendar.id
            if (name) {
                return "" + name
            }
        }
        return root.event && root.event.calendarId ? "" + root.event.calendarId : ""
    }
    readonly property string calendarColor: root.calendar
            && typeof root.calendar.backgroundColor === "string"
            && root.calendar.backgroundColor !== ""
        ? root.calendar.backgroundColor : "#039be5"
    readonly property string dateText: {
        if (!root.event) {
            return ""
        }
        var start = CalendarMath.eventStartDay(root.event)
        if (!start) {
            return ""
        }
        var text = Format.header(start)
        var end = CalendarMath.eventEndDay(root.event)
        if (end && !CalendarMath.isSameDay(start, end)) {
            text += " – " + Format.header(end)
        }
        return text
    }
    readonly property string timeText: {
        if (!root.event) {
            return ""
        }
        if (CalendarMath.eventIsAllDay(root.event)) {
            return "All day"
        }
        var start = null
        var end = null
        if (root.event.start && root.event.start.dateTime) {
            start = CalendarMath.parseDateTime(root.event.start.dateTime)
        }
        if (root.event.end && root.event.end.dateTime) {
            end = CalendarMath.parseDateTime(root.event.end.dateTime)
        }
        if (!start || isNaN(start.getTime())) {
            return ""
        }
        if (!end || isNaN(end.getTime())) {
            return Format.time(start)
        }
        return Format.time(start) + " – " + Format.time(end)
    }
    readonly property string recurrenceText: {
        if (!root.event || !CalendarMath.needsScopePrompt(root.event)) {
            // The backend sets recurrenceSummary to "Does not repeat" for
            // plain events; the design only shows the line when it repeats.
            return ""
        }
        if (root.event.recurrenceSummary) {
            return "" + root.event.recurrenceSummary
        }
        return "Repeats"
    }
    readonly property string locationText: root.event && root.event.location
        ? "" + root.event.location : ""
    readonly property string descriptionText: root.event && root.event.description
        ? "" + root.event.description : ""

    function requestClose() {
        root.closed()
    }

    // Transparent backdrop: an outside click closes, the card below swallows
    // its own clicks so interacting with it never dismisses it.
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
        objectName: "eventDetailCard"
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
            spacing: Style.px(root.scaleWidth, 7)

            RowLayout {
                width: contentColumn.width
                spacing: Style.px(root.scaleWidth, 8)

                Rectangle {
                    objectName: "colorDot"
                    Layout.preferredWidth: Style.px(root.scaleWidth, 12)
                    Layout.preferredHeight: Style.px(root.scaleWidth, 12)
                    Layout.alignment: Qt.AlignVCenter
                    radius: width / 2
                    color: root.calendarColor
                }

                Text {
                    objectName: "titleText"
                    Layout.fillWidth: true
                    text: root.titleText
                    color: theme.foreground
                    font.pixelSize: Style.px(root.scaleWidth, 18)
                    font.weight: Font.DemiBold
                    wrapMode: Text.WordWrap
                    maximumLineCount: 3
                    elide: Text.ElideRight
                }

                QQC2.Button {
                    objectName: "closeButton"
                    Layout.alignment: Qt.AlignTop
                    text: "✕"
                    flat: true
                    onClicked: root.requestClose()

                    contentItem: Text {
                        text: "✕"
                        color: theme.foreground
                        font.pixelSize: Style.px(root.scaleWidth, 14)
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                }
            }

            Text {
                objectName: "calendarNameText"
                width: contentColumn.width
                text: root.calendarNameText
                color: theme.muted
                font.pixelSize: Style.px(root.scaleWidth, 12)
                elide: Text.ElideRight
            }

            Text {
                objectName: "dateText"
                width: contentColumn.width
                text: root.dateText
                color: theme.foreground
                font.pixelSize: Style.px(root.scaleWidth, 12)
                wrapMode: Text.WordWrap
            }

            Text {
                objectName: "timeText"
                width: contentColumn.width
                text: root.timeText
                color: theme.foreground
                font.pixelSize: Style.px(root.scaleWidth, 12)
            }

            Text {
                objectName: "recurrenceText"
                width: contentColumn.width
                text: root.recurrenceText
                visible: text !== ""
                color: theme.muted
                font.pixelSize: Style.px(root.scaleWidth, 12)
                wrapMode: Text.WordWrap
            }

            Text {
                objectName: "locationText"
                width: contentColumn.width
                text: root.locationText
                visible: text !== ""
                color: theme.muted
                font.pixelSize: Style.px(root.scaleWidth, 12)
                wrapMode: Text.WordWrap
                maximumLineCount: 3
                elide: Text.ElideRight
            }

            Flickable {
                id: descriptionFlick
                objectName: "descriptionFlick"
                width: contentColumn.width
                height: Math.min(descriptionText.implicitHeight,
                    Style.px(root.scaleWidth, 140))
                visible: root.descriptionText !== ""
                contentWidth: width
                contentHeight: descriptionText.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                interactive: contentHeight > height

                Text {
                    id: descriptionText
                    objectName: "descriptionText"
                    width: descriptionFlick.width
                    text: root.descriptionText
                    color: theme.muted
                    font.pixelSize: Style.px(root.scaleWidth, 12)
                    wrapMode: Text.WordWrap
                }
            }

            RowLayout {
                width: contentColumn.width
                spacing: Style.px(root.scaleWidth, 8)

                QQC2.Button {
                    objectName: "editButton"
                    text: "Edit"
                    visible: !root.readOnly
                    onClicked: root.editRequested()
                }

                QQC2.Button {
                    id: deleteButton
                    objectName: "deleteButton"
                    text: "Delete"
                    flat: true
                    visible: !root.readOnly
                    onClicked: root.deleteRequested()

                    background: Rectangle {
                        implicitWidth: Style.px(root.scaleWidth, 64)
                        implicitHeight: Style.px(root.scaleWidth, 28)
                        radius: Style.px(root.scaleWidth, 6)
                        color: deleteButton.hovered
                            ? Qt.rgba(0.66, 0.23, 0.23, 0.25) : "transparent"
                        border.width: 1
                        border.color: Qt.rgba(0.94, 0.45, 0.45, 0.35)
                    }

                    contentItem: Text {
                        text: "Delete"
                        color: theme.error
                        font.pixelSize: Style.px(root.scaleWidth, 12)
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        elide: Text.ElideRight
                    }
                }

                Text {
                    objectName: "readOnlyLabel"
                    text: "Read-only"
                    visible: root.readOnly
                    color: theme.muted
                    font.pixelSize: Style.px(root.scaleWidth, 12)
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
