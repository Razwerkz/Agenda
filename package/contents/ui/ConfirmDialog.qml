import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import "Style.js" as Style

// Self-contained confirmation dialog with an optional recurrence-scope
// choice. main.qml places it above the settings overlay and wires the
// accepted/rejected signals to the delete and sign-out flows.
Item {
    id: root

    property string title: ""
    property string message: ""
    property string confirmText: "Confirm"
    property bool destructive: false
    property bool scopeChoices: false
    property string selectedScope: "single"
    property bool busy: false
    property bool darkMode: true

    signal accepted(string scope)
    signal rejected()

    AgendaTheme {
        id: theme
        darkMode: root.darkMode
    }

    width: parent ? parent.width : 0
    height: parent ? parent.height : 0
    focus: true

    readonly property real scaleWidth: Math.min(root.width, Math.max(0, root.height) * 16 / 9)
    readonly property real margin: Style.px(root.scaleWidth, 20)
    readonly property real padding: Style.px(root.scaleWidth, 22)
    readonly property real cardWidth: Math.max(0, Math.min(Style.px(root.scaleWidth, 460),
        root.width - root.margin * 2))
    readonly property real cardHeight: Math.max(0, Math.min(
        contentColumn.implicitHeight + root.padding * 2, root.height - root.margin * 2))

    function accept() {
        if (root.busy) {
            return
        }
        root.accepted(root.scopeChoices ? (root.selectedScope || "single") : "single")
    }

    function reject() {
        if (root.busy) {
            return
        }
        root.rejected()
    }

    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.58)

        MouseArea {
            anchors.fill: parent
            onClicked: root.reject()
        }
    }

    Rectangle {
        id: shadow
        x: (root.width - root.cardWidth) / 2
        y: (root.height - root.cardHeight) / 2 + Style.px(root.scaleWidth, 5)
        width: root.cardWidth
        height: root.cardHeight
        radius: Style.px(root.scaleWidth, 14)
        color: Qt.rgba(0, 0, 0, 0.38)
        z: 1
    }

    Rectangle {
        id: card
        objectName: "confirmDialog"
        x: (root.width - root.cardWidth) / 2
        y: (root.height - root.cardHeight) / 2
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
            spacing: Style.px(root.scaleWidth, 12)

            Text {
                objectName: "confirmTitle"
                width: contentColumn.width
                text: root.title
                color: theme.foreground
                font.pixelSize: Style.px(root.scaleWidth, 17)
                font.weight: Font.DemiBold
                wrapMode: Text.WordWrap
                maximumLineCount: 3
                elide: Text.ElideRight
            }

            Text {
                objectName: "confirmMessage"
                width: contentColumn.width
                visible: root.message !== ""
                text: root.message
                color: theme.muted
                font.pixelSize: Style.px(root.scaleWidth, 12)
                wrapMode: Text.WordWrap
                maximumLineCount: 4
                elide: Text.ElideRight
            }

            Column {
                id: scopeGroup
                objectName: "scopeGroup"
                width: contentColumn.width
                spacing: Style.px(root.scaleWidth, 4)
                visible: root.scopeChoices

                Repeater {
                    model: [
                        { key: "Single", value: "single", label: "This event",
                          detail: "Only this occurrence" },
                        { key: "Following", value: "following",
                          label: "This and following events",
                          detail: "This occurrence and all later ones" },
                        { key: "All", value: "all", label: "All events",
                          detail: "The whole series" }
                    ]

                    delegate: Item {
                        id: scopeRow
                        objectName: "scope" + modelData.key
                        width: scopeGroup.width
                        height: Style.px(root.scaleWidth, 44)
                        property bool checked: root.selectedScope === modelData.value

                        Rectangle {
                            anchors.fill: parent
                            radius: Style.px(root.scaleWidth, 8)
                            color: scopeRow.checked
                                ? theme.hover : "transparent"
                            border.width: scopeRow.checked ? 1 : 0
                            border.color: theme.glassBorder
                        }

                        Rectangle {
                            x: Style.px(root.scaleWidth, 10)
                            y: (parent.height - height) / 2
                            width: Style.px(root.scaleWidth, 14)
                            height: width
                            radius: width / 2
                            color: "transparent"
                            border.width: 1
                            border.color: scopeRow.checked
                                ? theme.foreground : theme.muted

                            Rectangle {
                                anchors.centerIn: parent
                                width: parent.width * 0.48
                                height: width
                                radius: width / 2
                                color: theme.foreground
                                visible: scopeRow.checked
                            }
                        }

                        Column {
                            x: Style.px(root.scaleWidth, 34)
                            y: Style.px(root.scaleWidth, 5)
                            width: parent.width - x - Style.px(root.scaleWidth, 10)
                            spacing: Style.px(root.scaleWidth, 1)

                            Text {
                                width: parent.width
                                text: modelData.label
                                color: theme.foreground
                                font.pixelSize: Style.px(root.scaleWidth, 12)
                                elide: Text.ElideRight
                            }

                            Text {
                                width: parent.width
                                text: modelData.detail
                                color: theme.muted
                                font.pixelSize: Style.px(root.scaleWidth, 10)
                                elide: Text.ElideRight
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            enabled: !root.busy
                            onClicked: root.selectedScope = modelData.value
                        }
                    }
                }
            }

            RowLayout {
                width: contentColumn.width
                spacing: Style.px(root.scaleWidth, 8)

                Item {
                    Layout.fillWidth: true
                }

                QQC2.Button {
                    objectName: "cancelButton"
                    text: "Cancel"
                    enabled: !root.busy
                    onClicked: root.reject()
                }

                QQC2.Button {
                    objectName: "confirmButton"
                    text: root.busy ? "Working…" : root.confirmText
                    enabled: !root.busy
                    onClicked: root.accept()

                    background: Rectangle {
                        implicitWidth: Style.px(root.scaleWidth, 96)
                        implicitHeight: Style.px(root.scaleWidth, 32)
                        radius: Style.px(root.scaleWidth, 8)
                        color: root.destructive ? theme.destructive : "#2f6fed"
                        opacity: root.busy ? 0.55 : 1.0
                        border.width: 1
                        border.color: root.destructive
                            ? "#d46a6a" : "#5b8df5"
                    }

                    contentItem: Text {
                        text: root.busy ? "Working…" : root.confirmText
                        color: theme.foreground
                        font.pixelSize: Style.px(root.scaleWidth, 12)
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        elide: Text.ElideRight
                    }
                }
            }
        }
    }

    Keys.onEscapePressed: {
        if (root.visible) {
            root.reject()
        }
    }

    Component.onCompleted: root.forceActiveFocus()
    onVisibleChanged: {
        if (root.visible) {
            root.forceActiveFocus()
        }
    }
}
