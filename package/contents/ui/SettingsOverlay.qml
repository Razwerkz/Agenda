import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import "Format.js" as Format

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
    property bool darkMode: true
    property bool moonCalendarAvailable: false
    property bool replaceMoonEvents: true
    property bool showMoonPhases: true
    property bool mergeSameEvents: false
    property string clockFormat: "yyyyMMdd HHmmss"
    property bool weatherEnabled: false
    property string weatherProvider: "open-meteo"
    property string weatherLocation: ""
    property string astronomyLocation: ""

    signal signInRequested(string clientConfigText)
    signal signOutRequested()
    signal refreshRequested()
    signal calendarToggled(string calendarId, bool visible)
    signal closed()
    signal darkModeToggled(bool dark)
    signal replaceMoonEventsToggled(bool replace)
    signal showMoonPhasesToggled(bool show)
    signal mergeSameEventsToggled(bool merge)
    signal clockFormatEdited(string format)
    signal weatherEnabledToggled(bool enabled)
    signal weatherProviderSelected(string provider)
    signal weatherLocationEdited(string location)
    signal astronomyLocationEdited(string location)

    AgendaTheme {
        id: theme
        darkMode: root.darkMode
    }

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
        height: Math.max(0, Math.min(parent.height - 48, 760))
        radius: 18
        color: theme.glass
        border.width: 1
        border.color: theme.glassBorder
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
            objectName: "settingsContent"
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
                        color: theme.foreground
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
                        onClicked: root.close()

                        contentItem: Text {
                            text: "✕"
                            color: theme.foreground
                            font.pixelSize: 16
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 1
                    color: theme.line
                }

                Text {
                    text: "ACCOUNT"
                    color: theme.muted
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
                        color: theme.muted
                        font.pixelSize: 12
                        wrapMode: Text.WordWrap
                    }

                    QQC2.TextArea {
                        id: clientConfigField
                        objectName: "clientConfigTextArea"
                        Layout.fillWidth: true
                        implicitHeight: 112
                        placeholderText: "{ \"installed\": { ... } }"
                        color: theme.foreground
                        placeholderTextColor: theme.muted
                        wrapMode: QQC2.TextArea.Wrap
                        selectByMouse: true
                        background: Rectangle {
                            color: theme.inputBackground
                            border.width: 1
                            border.color: theme.line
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
                        color: (root.lastError !== "") ? theme.error : theme.muted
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
                        color: theme.foreground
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
                        color: (root.lastError !== "") ? theme.error : theme.muted
                        font.pixelSize: 12
                        wrapMode: Text.WordWrap
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 1
                    color: theme.line
                }

                Text {
                    text: "APPEARANCE"
                    color: theme.muted
                    font.pixelSize: 11
                    font.letterSpacing: 1.4
                    font.weight: Font.DemiBold
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Text {
                        Layout.fillWidth: true
                        text: "Dark mode"
                        color: theme.foreground
                        font.pixelSize: 13
                    }

                    QQC2.Switch {
                        objectName: "darkModeToggle"
                        checked: root.darkMode
                        onToggled: root.darkModeToggled(checked)
                    }
                }

                Text {
                    Layout.fillWidth: true
                    text: "White text, brighter grid lines, and dark glass panels for dark wallpapers."
                    color: theme.muted
                    font.pixelSize: 10
                    wrapMode: Text.WordWrap
                }

                Text {
                    text: "CALENDAR DISPLAY"
                    color: theme.muted
                    font.pixelSize: 11
                    font.letterSpacing: 1.4
                    font.weight: Font.DemiBold
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Text {
                        Layout.fillWidth: true
                        text: "Replace Phases of the Moon events with icons"
                        color: theme.foreground
                        font.pixelSize: 12
                        wrapMode: Text.WordWrap
                        opacity: root.moonCalendarAvailable ? 1 : 0.5
                    }

                    QQC2.Switch {
                        objectName: "replaceMoonEventsToggle"
                        checked: root.replaceMoonEvents
                        enabled: root.moonCalendarAvailable
                        opacity: enabled ? 1 : 0.5
                        onToggled: root.replaceMoonEventsToggled(checked)
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Text {
                        Layout.fillWidth: true
                        text: "Show moon phase icons on each day"
                        color: theme.foreground
                        font.pixelSize: 12
                        wrapMode: Text.WordWrap
                        opacity: (root.moonCalendarAvailable
                            && root.replaceMoonEvents) ? 1 : 0.5
                    }

                    QQC2.Switch {
                        objectName: "showMoonPhasesToggle"
                        checked: root.replaceMoonEvents && root.showMoonPhases
                        enabled: root.moonCalendarAvailable && root.replaceMoonEvents
                        opacity: enabled ? 1 : 0.5
                        onToggled: {
                            if (enabled) {
                                root.showMoonPhasesToggled(checked)
                            }
                        }
                    }
                }

                Text {
                    Layout.fillWidth: true
                    text: root.replaceMoonEvents
                        ? "When off, moon marks appear only on days with Phases of the Moon events."
                        : "Enable replacement above to use moon icons."
                    color: theme.muted
                    font.pixelSize: 10
                    wrapMode: Text.WordWrap
                }

                Text {
                    Layout.fillWidth: true
                    visible: !root.moonCalendarAvailable
                    text: "Subscribe to a calendar named \"Phases of the Moon\" to enable these options."
                    color: theme.muted
                    font.pixelSize: 10
                    wrapMode: Text.WordWrap
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Text {
                        Layout.fillWidth: true
                        text: "Merge same-name events with identical times"
                        color: theme.foreground
                        font.pixelSize: 12
                        wrapMode: Text.WordWrap
                    }

                    QQC2.Switch {
                        objectName: "mergeSameEventsToggle"
                        checked: root.mergeSameEvents
                        onToggled: root.mergeSameEventsToggled(checked)
                    }
                }

                Text {
                    text: "CLOCK FORMAT"
                    color: theme.muted
                    font.pixelSize: 11
                    font.letterSpacing: 1.4
                    font.weight: Font.DemiBold
                }

                QQC2.TextField {
                    objectName: "clockFormatField"
                    Layout.fillWidth: true
                    text: root.clockFormat
                    placeholderText: "yyyyMMdd HHmmss"
                    color: theme.foreground
                    placeholderTextColor: theme.muted
                    selectByMouse: true
                    onTextChanged: root.clockFormatEdited(text)
                    background: Rectangle {
                        color: theme.inputBackground
                        border.width: 1
                        border.color: theme.line
                        radius: 8
                    }
                }

                Text {
                    Layout.fillWidth: true
                    text: "Preview: " + Format.customClock(new Date(), root.clockFormat)
                    color: theme.muted
                    font.pixelSize: 10
                    wrapMode: Text.WordWrap
                }

                Text {
                    text: "WEATHER"
                    color: theme.muted
                    font.pixelSize: 11
                    font.letterSpacing: 1.4
                    font.weight: Font.DemiBold
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Text {
                        Layout.fillWidth: true
                        text: "Show weather in day cells"
                        color: theme.foreground
                        font.pixelSize: 12
                        wrapMode: Text.WordWrap
                    }

                    QQC2.Switch {
                        objectName: "weatherEnabledToggle"
                        checked: root.weatherEnabled
                        onToggled: root.weatherEnabledToggled(checked)
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Text {
                        text: "Provider"
                        color: theme.muted
                        font.pixelSize: 12
                    }

                    QQC2.ComboBox {
                        objectName: "weatherProviderCombo"
                        Layout.fillWidth: true
                        model: ["Open-Meteo"]
                        currentIndex: 0
                        onActivated: root.weatherProviderSelected("open-meteo")
                    }
                }

                QQC2.TextField {
                    objectName: "weatherLocationField"
                    Layout.fillWidth: true
                    text: root.weatherLocation
                    placeholderText: "Weather location (city, region)"
                    color: theme.foreground
                    placeholderTextColor: theme.muted
                    selectByMouse: true
                    onEditingFinished: root.weatherLocationEdited(text)
                    background: Rectangle {
                        color: theme.inputBackground
                        border.width: 1
                        border.color: theme.line
                        radius: 8
                    }
                }

                QQC2.TextField {
                    objectName: "astronomyLocationField"
                    Layout.fillWidth: true
                    text: root.astronomyLocation
                    placeholderText: "Sunrise/sunset location (blank = weather)"
                    color: theme.foreground
                    placeholderTextColor: theme.muted
                    selectByMouse: true
                    onEditingFinished: root.astronomyLocationEdited(text)
                    background: Rectangle {
                        color: theme.inputBackground
                        border.width: 1
                        border.color: theme.line
                        radius: 8
                    }
                }

                Text {
                    Layout.fillWidth: true
                    text: "Open-Meteo needs no API key. Weather appears only for dates the provider forecasts."
                    color: theme.muted
                    font.pixelSize: 10
                    wrapMode: Text.WordWrap
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 1
                    color: theme.line
                }

                Text {
                    text: "CALENDARS"
                    color: theme.muted
                    font.pixelSize: 11
                    font.letterSpacing: 1.4
                    font.weight: Font.DemiBold
                }

                Text {
                    Layout.fillWidth: true
                    visible: !root.calendars || root.calendars.length === 0
                    text: "No calendars loaded yet."
                    color: theme.muted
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
                                color: theme.foreground
                                font.pixelSize: 13
                                elide: Text.ElideRight
                            }

                            Text {
                                visible: modelData && modelData.readOnly === true
                                text: "🔒 Read-only"
                                color: theme.muted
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
                    color: theme.line
                }

                Text {
                    text: "ABOUT"
                    color: theme.muted
                    font.pixelSize: 11
                    font.letterSpacing: 1.4
                    font.weight: Font.DemiBold
                }

                Text {
                    text: "Agenda 0.1.0"
                    color: theme.foreground
                    font.pixelSize: 13
                }

                Text {
                    Layout.fillWidth: true
                    text: "Local Google Calendar backend on 127.0.0.1:49153."
                    color: theme.muted
                    font.pixelSize: 12
                    wrapMode: Text.WordWrap
                }

                Text {
                    Layout.fillWidth: true
                    text: root.backendOnline ? "Backend online." : "Backend offline."
                    color: theme.muted
                    font.pixelSize: 12
                }
            }
        }
    }
}
