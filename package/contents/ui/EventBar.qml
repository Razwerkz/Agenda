import QtQuick
import "Style.js" as Style

Item {
    id: root

    property var event: null
    property string calendarColor: "#039be5"
    property int col: 0
    property int span: 1
    property real cellWidth: 0
    property real barHeight: 18
    // Always scale against the whole grid width, never the ~200 px cell.
    property real scaleWidth: Style.TARGET_WIDTH
    property var colors: []
    readonly property int colorCount: colors && colors.length > 0 ? colors.length : 1
    readonly property real seamSlant: colorBreak.seamSlant

    function seamTopX(index) {
        return colorBreak.seamTopX(index)
    }

    function seamBottomX(index) {
        return colorBreak.seamBottomX(index)
    }

    readonly property real titleFontSize: Style.px(root.scaleWidth, 10)
    readonly property string eventTitle: root.event && root.event.summary
        ? root.event.summary : "Untitled event"

    signal clicked(var event, var anchorItem)

    Rectangle {
        id: barBackground
        objectName: "barBackground"
        anchors.fill: parent
        anchors.rightMargin: Style.px(root.scaleWidth, 1)
        color: "transparent"

        ColorBreak {
            id: colorBreak
            objectName: "barColors"
            anchors.fill: parent
            colors: root.colors
            fallbackColor: root.calendarColor
            cornerRadius: Style.px(root.scaleWidth, 3)
        }
    }

    Text {
        objectName: "barTitle"
        anchors.fill: parent
        anchors.leftMargin: Style.px(root.scaleWidth, 6)
        anchors.rightMargin: Style.px(root.scaleWidth, 6)
        verticalAlignment: Text.AlignVCenter
        text: root.eventTitle
        color: Style.contrastColor(root.colors && root.colors.length > 0
            ? root.colors[0] : root.calendarColor)
        font.pixelSize: root.titleFontSize
        elide: Text.ElideRight
        maximumLineCount: 1
    }

    TapHandler {
        onTapped: root.clicked(root.event, root)
    }
}
