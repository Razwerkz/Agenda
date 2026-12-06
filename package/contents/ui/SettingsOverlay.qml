import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import "Style.js" as Style

// Self-contained so qmltestrunner can instantiate it without the Plasma
// applet or a live ApiClient. Main wires its signals to the backend.
Item {
    id: root

    property bool auth: false
    property string accountLabel: ""
    property var calendars: []
    property var hiddenCalendarIds: []
    property string lastError: ""
    property bool backendOnline: false
    property bool busy: false

    signal signInRequested(string clientConfigText)
    signal signOutRequested()
    signal refreshRequested()
    signal calendarToggled(string calendarId, bool visible)
    signal closed()

    function isHidden(calendarId) {
        return (root.hiddenCalendarIds || []).indexOf(calendarId) !== -1
    }

    function close() {
        root.closed()
    }

    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.58)

        MouseArea {
            anchors.fill: parent
            onClicked: root.close()
        }
    }

    Rectangle {
        id: card
        objectName: "settingsCard"
        anchors.centerIn: parent
        width: Math.max(0, Math.min(parent.width - 48, 700))
        height: Math.max(0, Math.min(parent.height - 48, 560))
        radius: 18
        color: Style.glass
        border.width: 1
        border.color: Style.glassBorder
        clip: true

        // Keep clicks inside the card from reaching the scrim.
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            onPressed: function (mouse) { mouse.accepted = true }
            onReleased: function (mouse) { mouse.accepted = true }
        }

        Flickable {
            id: contentFlick
            anchors.fill: parent
            anchors.margins: 26
            contentWidth: width
            contentHeight: contentColumn.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            ColumnLayout {
                id: contentColumn
                width: contentFlick.width
                spacing: 12

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Text {
                        text: "Settings"
                        color: Style.white
                        font.pixelSize: 22
                        font.weight: Font.DemiBold
                    }

                    Item {
                        Layout.fillWidth: true
                    }

                    QQC2.Button {
                        objectName: "settingsCloseButton"
                        text: "✕"
                        flat: true
                        font.pixelSize: 16
                        onClicked: root.close()
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 1
                    color: Style.line
                }

                Text {
                    text: "ACCOUNT"
                    color: Style.muted
                    font.pixelSize: 11
                    font.letterSpacing: 1.4
                    font.weight: Font.DemiBold
                }

                ColumnLayout {
                    visible: !root.auth
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        Layout.fillWidth: true
                        text: "Paste your Google OAuth client JSON, or leave it empty to use ~/.config/agenda/google_client_secret.json."
                        color: Style.muted
                        font.pixelSize: 12
                        wrapMode: Text.WordWrap
                    }

                    QQC2.TextArea {
                        id: clientConfigField
                        objectName: "clientConfigTextArea"
                        Layout.fillWidth: true
                        implicitHeight: 112
                        placeholderText: "{ \"installed\": { ... } }"
                        color: Style.white
                        placeholderTextColor: Style.muted
                        wrapMode: QQC2.TextArea.Wrap
                        selectByMouse: true
                        background: Rectangle {
                            color: Qt.rgba(255, 255, 255, 0.05)
                            border.width: 1
                            border.color: Style.line
                            radius: 8
                        }
                    }

                    QQC2.Button {
                        objectName: "signInButton"
                        text: root.busy ? "Waiting for Google…" : "Sign in with Google"
                        enabled: !root.busy
                        onClicked: root.signInRequested(clientConfigField.text)
                    }

                    Text {
                        Layout.fillWidth: true
                        text: !root.backendOnline ? "Backend offline."
                            : (root.lastError !== "" ? root.lastError : "Not signed in.")
                        color: (root.lastError !== "") ? "#f2a6a6" : Style.muted
                        font.pixelSize: 12
                        wrapMode: Text.WordWrap
                    }
                }

                ColumnLayout {
                    visible: root.auth
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        Layout.fillWidth: true
                        text: root.accountLabel !== "" ? root.accountLabel : "Google Calendar"
                        color: Style.white
                        font.pixelSize: 15
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                    }

                    RowLayout {
                        spacing: 8

                        QQC2.Button {
                            objectName: "refreshNowButton"
                            text: "Refresh now"
                            enabled: !root.busy
                            onClicked: root.refreshRequested()
                        }

                        QQC2.Button {
                            objectName: "signOutButton"
                            text: "Sign out"
                            enabled: !root.busy
                            onClicked: root.signOutRequested()
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        text: !root.backendOnline ? "Backend offline. Showing cached events."
                            : (root.lastError !== "" ? root.lastError : "Connected.")
                        color: (root.lastError !== "") ? "#f2a6a6" : Style.muted
                        font.pixelSize: 12
                        wrapMode: Text.WordWrap
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 1
                    color: Style.line
                }

                Text {
                    text: "CALENDARS"
                    color: Style.muted
                    font.pixelSize: 11
                    font.letterSpacing: 1.4
                    font.weight: Font.DemiBold
                }

                Text {
                    Layout.fillWidth: true
                    visible: !root.calendars || root.calendars.length === 0
                    text: "No calendars loaded yet."
                    color: Style.muted
                    font.pixelSize: 12
                }

                Repeater {
                    model: root.calendars || []

                    delegate: RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        Rectangle {
                            Layout.preferredWidth: 12
                            Layout.preferredHeight: 12
                            radius: 6
                            color: (modelData && modelData.backgroundColor)
                                    ? modelData.backgroundColor : "#039be5"
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1

                            Text {
                                Layout.fillWidth: true
                                text: (modelData && (modelData.summary || modelData.id))
                                        ? (modelData.summary || modelData.id) : "Calendar"
                                color: Style.white
                                font.pixelSize: 13
                                elide: Text.ElideRight
                            }

                            Text {
                                visible: modelData && modelData.readOnly === true
                                text: "🔒 Read-only"
                                color: Style.muted
                                font.pixelSize: 10
                            }
                        }

                        QQC2.CheckBox {
                            objectName: "calendarCheck_" + (modelData ? modelData.id : "")
                            checked: !root.isHidden(modelData ? modelData.id : "")
                            onToggled: root.calendarToggled(modelData ? modelData.id : "", checked)
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 1
                    color: Style.line
                }

                Text {
                    text: "ABOUT"
                    color: Style.muted
                    font.pixelSize: 11
                    font.letterSpacing: 1.4
                    font.weight: Font.DemiBold
                }

                Text {
                    text: "Agenda 0.1.0"
                    color: Style.white
                    font.pixelSize: 13
                }

                Text {
                    Layout.fillWidth: true
                    text: "Local Google Calendar backend on 127.0.0.1:49153."
                    color: Style.muted
                    font.pixelSize: 12
                    wrapMode: Text.WordWrap
                }

                Text {
                    Layout.fillWidth: true
                    text: root.backendOnline ? "Backend online." : "Backend offline."
                    color: Style.muted
                    font.pixelSize: 12
                }
            }
        }
    }
}
