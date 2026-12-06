import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import "CalendarMath.js" as CalendarMath
import "Format.js" as Format
import "Style.js" as Style

PlasmoidItem {
    id: root

    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    preferredRepresentation: fullRepresentation

    Layout.minimumWidth: 960
    Layout.minimumHeight: 600
    Layout.preferredWidth: 1440
    Layout.preferredHeight: 900

    property date now: new Date()

    property var calendars: []
    property var events: []
    property var moonPhases: ({})
    property string rangeStart: ""
    property string rangeEnd: ""

    property bool authenticated: false
    property string accountLabel: ""
    property string lastSync: ""
    property string lastError: ""

    property bool backendOnline: false
    property bool isSyncing: false
    property string lastDateKey: ""

    property var hiddenCalendarIds: (Plasmoid.configuration.hiddenCalendarIds || []).slice()
    readonly property var visibleEvents: CalendarMath.filterVisibleEvents(events, hiddenCalendarIds)
    readonly property var calendarMap: {
        var map = {}
        var list = calendars || []
        for (var i = 0; i < list.length; i++) {
            var calendar = list[i]
            if (calendar && calendar.id) {
                map[calendar.id] = calendar
            }
        }
        return map
    }

    // Internal UI state is deliberately kept out of Plasmoid configuration:
    // the overlay is transient, calendar visibility is the persisted setting.
    property bool settingsOpen: false

    ApiClient {
        id: api
        port: Plasmoid.configuration.port || 49153
    }

    function applyState(data) {
        root.backendOnline = true
        if (!data) {
            return
        }

        root.calendars = Array.isArray(data.calendars) ? data.calendars : []
        root.events = Array.isArray(data.events) ? data.events : []
        root.moonPhases = (data.moon_phases && typeof data.moon_phases === "object")
                ? data.moon_phases : ({})

        var range = data.range || {}
        root.rangeStart = range.start ? "" + range.start : ""
        root.rangeEnd = range.end ? "" + range.end : ""

        var auth = data.auth || {}
        root.authenticated = auth.authenticated === true
        var account = auth.account
        if (account && typeof account === "object") {
            root.accountLabel = "" + (account.summary || account.id || "")
        } else {
            root.accountLabel = account ? "" + account : ""
        }

        root.lastSync = data.last_sync ? "" + data.last_sync : ""
        root.lastError = data.last_error ? "" + data.last_error : ""
    }

    function loadState() {
        api.request("GET", "/api/state", null, function(status, data) {
            if (status === 200 && data) {
                root.applyState(data)
            } else {
                root.backendOnline = false
                if (data && data.error) {
                    root.lastError = "" + data.error
                }
            }
        }, 15000)
    }

    function sync() {
        if (root.isSyncing) {
            return
        }
        root.isSyncing = true
        api.request("POST", "/api/sync", {}, function(status, data) {
            root.isSyncing = false
            if (status === 200 && data) {
                root.applyState(data)
            } else if (status === 0) {
                // Transport failure: the backend itself is unreachable.
                root.backendOnline = false
                if (data && data.error) {
                    root.lastError = "" + data.error
                }
            } else {
                // The backend answered, so cached state stays trustworthy.
                root.backendOnline = true
                if (data && data.error) {
                    root.lastError = "" + data.error
                }
            }
        }, 60000)
    }

    function toggleCalendar(calendarId, visible) {
        if (!calendarId) {
            return
        }
        var next = (root.hiddenCalendarIds || []).slice()
        var index = next.indexOf(calendarId)
        if (!visible && index === -1) {
            next.push(calendarId)
        } else if (visible && index !== -1) {
            next.splice(index, 1)
        } else {
            return
        }
        root.hiddenCalendarIds = next
        Plasmoid.configuration.hiddenCalendarIds = next
    }

    function openSettings() {
        root.settingsOpen = true
    }

    function signIn(clientConfigText) {
        var text = (clientConfigText || "").trim()
        var body = {}
        if (text.length > 0) {
            try {
                body["client_config"] = JSON.parse(text)
            } catch (error) {
                root.lastError = "Invalid client configuration JSON"
                return
            }
        }

        root.lastError = ""
        api.request("POST", "/api/auth/login", body, function(status, data) {
            if (status === 200) {
                root.authenticated = !data || data.authenticated !== false
                if (data && data.account) {
                    var account = data.account
                    root.accountLabel = (account && typeof account === "object")
                            ? "" + (account.summary || account.id || "")
                            : "" + account
                }
                root.lastError = ""
                root.sync()
            } else {
                root.backendOnline = status !== 0
                root.lastError = (data && data.error)
                        ? "" + data.error : "Google sign-in failed"
            }
        }, 320000)
    }

    function signOut() {
        api.request("POST", "/api/auth/logout", {}, function(status, data) {
            root.calendars = []
            root.events = []
            root.moonPhases = ({})
            root.authenticated = false
            root.accountLabel = ""
            if (status === 200) {
                root.lastError = ""
            } else {
                root.backendOnline = false
                if (data && data.error) {
                    root.lastError = "" + data.error
                }
            }
            root.loadState()
        }, 15000)
    }

    function refreshNow() {
        root.sync()
    }

    Component.onCompleted: {
        root.lastDateKey = Format.isoDate(root.now)
        loadState()
        sync()
    }

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: {
            root.now = new Date()
            var key = Format.isoDate(root.now)
            if (root.lastDateKey !== key) {
                root.lastDateKey = key
                // The view is date-driven; a new local day needs events for it.
                root.sync()
            }
        }
    }

    Timer {
        interval: CalendarMath.syncIntervalMillis(
            Plasmoid.configuration.syncIntervalSeconds || 900)
        running: true
        repeat: true
        onTriggered: root.sync()
    }

    fullRepresentation: Item {
        ColumnLayout {
            anchors.fill: parent
            anchors.margins: Style.px(root.width, 32)
            spacing: Style.px(root.width, 10)

            RowLayout {
                Layout.fillWidth: true
                spacing: Style.px(root.width, 10)

                ColumnLayout {
                    spacing: Style.px(root.width, 2)

                    Text {
                        text: Format.header(root.now)
                        color: Style.white
                        font.pixelSize: Style.px(root.width, 26)
                        font.weight: Font.DemiBold
                    }

                    Text {
                        text: Format.clock(root.now)
                        color: Style.muted
                        font.family: "monospace"
                        font.pixelSize: Style.px(root.width, 13)
                        font.letterSpacing: Style.px(root.width, 1.2)
                    }

                    Text {
                        objectName: "statusText"
                        visible: text !== ""
                        Layout.preferredWidth: Math.min(implicitWidth, Style.px(root.width, 440))
                        Layout.maximumWidth: Style.px(root.width, 440)
                        text: root.isSyncing ? "Syncing…"
                            : (!root.backendOnline ? "Offline"
                            : (!root.authenticated ? "Connect Google Calendar in settings"
                            : root.lastError))
                        color: (root.authenticated && root.backendOnline
                                && !root.isSyncing && root.lastError !== "")
                            ? "#f2a6a6" : Style.muted
                        font.pixelSize: Style.px(root.width, 12)
                        elide: Text.ElideRight
                    }
                }

                Item {
                    Layout.fillWidth: true
                }

                QQC2.Button {
                    objectName: "addEventButton"
                    text: "Add event"
                }

                QQC2.Button {
                    objectName: "settingsButton"
                    text: "⚙"
                    font.pixelSize: Style.px(root.width, 18)
                    onClicked: root.openSettings()
                }
            }

            MonthGrid {
                Layout.fillWidth: true
                Layout.fillHeight: true
                today: root.now
                events: root.visibleEvents
                moonPhases: root.moonPhases
                calendarMap: root.calendarMap

                onEventClicked: function (event, anchorItem) {
                    // Task 11 replaces this placeholder with the detail card.
                    console.log("Agenda event clicked:",
                                event ? event.id : "",
                                event ? event.summary : "")
                }

                onMoreClicked: function (date, anchorItem) {
                    // Task 11 replaces this placeholder with the day list.
                    console.log("Agenda more clicked:", Format.isoDate(date))
                }
            }
        }

        SettingsOverlay {
            id: settingsOverlay
            anchors.fill: parent
            z: 100
            visible: root.settingsOpen

            auth: root.authenticated
            accountLabel: root.accountLabel
            calendars: root.calendars
            hiddenCalendarIds: root.hiddenCalendarIds
            lastError: root.lastError
            backendOnline: root.backendOnline
            busy: root.isSyncing

            onSignInRequested: function (clientConfigText) {
                root.signIn(clientConfigText)
            }
            onSignOutRequested: root.signOut()
            onRefreshRequested: root.refreshNow()
            onCalendarToggled: function (calendarId, visible) {
                root.toggleCalendar(calendarId, visible)
            }
            onClosed: root.settingsOpen = false
        }
    }
}
