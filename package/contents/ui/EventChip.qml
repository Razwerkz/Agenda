import QtQuick
import "Format.js" as Format
import "Style.js" as Style

Item {
    id: root

    property var event: null
    property string calendarColor: "#039be5"
    // Always scale against the whole grid width, never the ~200 px cell.
    property real scaleWidth: Style.TARGET_WIDTH
    property bool darkMode: true
    property var colors: []
    readonly property int colorCount: colors && colors.length > 0 ? colors.length : 1

    AgendaTheme {
        id: theme
        darkMode: root.darkMode
    }

    readonly property real timeFontSize: Style.px(root.scaleWidth, 10)
    readonly property real borderWidth: Math.max(1, Style.px(root.scaleWidth, 3))
    readonly property string eventTime: {
        if (!root.event || !root.event.start || !root.event.start.dateTime) {
            return ""
        }
        var start = new Date(root.event.start.dateTime)
        return isNaN(start.getTime()) ? "" : Format.time(start)
    }
    readonly property string eventTitle: root.event && root.event.summary
        ? root.event.summary : "Untitled event"

    signal clicked(var event, var anchorItem)

    clip: true

    Rectangle {
        id: chipBackground
        anchors.fill: parent
        radius: Style.px(root.scaleWidth, 3)
        color: "transparent"
        clip: true

        Repeater {
            model: root.colors && root.colors.length > 0
                ? root.colors : [root.calendarColor]

            delegate: Rectangle {
                objectName: "chipSegment" + index
                x: index * (chipBackground.width / root.colorCount)
                width: chipBackground.width / root.colorCount
                height: chipBackground.height
                color: Style.hexToRgba(modelData, 0.22)
            }
        }
    }

    Rectangle {
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        width: root.borderWidth
        color: root.colors && root.colors.length > 0
            ? root.colors[0] : root.calendarColor
    }

    Text {
        id: timeText
        objectName: "chipTime"
        anchors.left: parent.left
        anchors.leftMargin: root.borderWidth + Style.px(root.scaleWidth, 4)
        anchors.verticalCenter: parent.verticalCenter
        text: root.eventTime
        color: theme.muted
        font.pixelSize: root.timeFontSize
        visible: text !== ""
    }

    Text {
        objectName: "chipTitle"
        anchors.left: timeText.visible ? timeText.right : parent.left
        anchors.leftMargin: timeText.visible ? Style.px(root.scaleWidth, 4) : 0
        anchors.right: parent.right
        anchors.rightMargin: Style.px(root.scaleWidth, 4)
        anchors.verticalCenter: parent.verticalCenter
        text: root.eventTitle
        color: theme.foreground
        font.pixelSize: root.timeFontSize
        elide: Text.ElideRight
        maximumLineCount: 1
    }

    TapHandler {
        onTapped: root.clicked(root.event, root)
    }
}
