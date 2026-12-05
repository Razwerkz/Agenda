import QtQuick
import "Style.js" as Style

Item {
    id: root

    property date dayDate: new Date()
    property bool isToday: false
    property bool isOtherMonth: false
    property string moonPhase: ""
    property var chips: []
    property int hiddenCount: 0
    property int barSpace: 0

    // px() is calibrated to the whole grid width; a cell is only 1/7 of it.
    property real scaleWidth: width
    readonly property real padding: Style.px(scaleWidth, 8)
    readonly property real numberSize: Style.px(scaleWidth, 24)

    Rectangle {
        anchors.fill: parent
        visible: root.isToday
        color: Style.hexToRgba("#ffffff", 0.035)
    }

    // Hairline column separator.
    Rectangle {
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        width: 1
        color: Style.line
    }

    // Hairline row separator.
    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 1
        color: Style.line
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
        color: Style.white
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
        color: root.isToday ? "#111111" : Style.white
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
        opacity: 0.55
        visible: root.moonPhase !== ""
    }

    // Event chips and bars are added by Task 9; barSpace reserves their lanes.
    Item {
        id: chipContainer
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.topMargin: root.padding + root.numberSize + Style.px(root.scaleWidth, 4) + root.barSpace
        anchors.bottom: parent.bottom
        anchors.bottomMargin: root.padding
        clip: true
    }
}
