import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami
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
    property bool darkMode: Plasmoid.configuration.darkMode !== false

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
    property bool authBusy: false
    property string lastDateKey: ""

    property var hiddenCalendarIds: (Plasmoid.configuration.hiddenCalendarIds || []).slice()
    readonly property var visibleEvents: CalendarMath.filterVisibleEvents(events, hiddenCalendarIds)
    readonly property string moonCalendarId: {
        var list = root.calendars || []
        for (var i = 0; i < list.length; i++) {
            var calendar = list[i]
            if (calendar && ("" + (calendar.summary || "")).trim().toLowerCase()
                    === "phases of the moon") {
                return "" + calendar.id
            }
        }
        return ""
    }
    readonly property bool moonCalendarAvailable: root.moonCalendarId !== ""
    property bool replaceMoonEvents: Plasmoid.configuration.replaceMoonEvents !== false
    property bool showMoonPhases: Plasmoid.configuration.showMoonPhases !== false
    property bool mergeSameEvents: Plasmoid.configuration.mergeSameEvents === true
    property string clockFormat: Plasmoid.configuration.clockFormat || "yyyyMMdd HHmmss"
    property bool weatherEnabled: Plasmoid.configuration.weatherEnabled === true
    property string weatherProvider: Plasmoid.configuration.weatherProvider || "open-meteo"
    property string weatherLocation: Plasmoid.configuration.weatherLocation || ""
    property string astronomyLocation: Plasmoid.configuration.astronomyLocation || ""
    property var weatherReport: ({})
    readonly property var weatherDays: weatherReport && weatherReport.days
        ? weatherReport.days : ({})
    property bool weatherLoading: false
    property string weatherError: ""
    property int weatherSerial: 0
    readonly property var displayEvents: CalendarMath.displayEvents(root.visibleEvents, {
        moonCalendarId: root.moonCalendarId,
        replaceMoonEvents: root.replaceMoonEvents,
        mergeSameEvents: root.mergeSameEvents
    })
    readonly property var displayedMoonPhases: CalendarMath.moonPhasesForDisplay(
        root.moonPhases, root.events, root.moonCalendarId,
        root.showMoonPhases, root.replaceMoonEvents)
    readonly property var moonDetails: CalendarMath.moonDetails(
        root.events, root.moonCalendarId)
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

    property var selectedEvent: null
    property var selectedCalendar: null
    property real eventAnchorX: 0
    property real eventAnchorY: 0

    property bool dayListOpen: false
    property date dayListDate: new Date()
    property var dayListEvents: []
    property real dayListAnchorX: 0
    property real dayListAnchorY: 0

    property bool deleteConfirmOpen: false
    property var deleteTarget: null
    property bool deleteBusy: false
    property string toastText: ""

    readonly property var writableCalendars: {
        var visibleWritable = []
        var allCalendars = root.calendars || []
        var hidden = root.hiddenCalendarIds || []
        for (var i = 0; i < allCalendars.length; i++) {
            var calendar = allCalendars[i]
            if (calendar && !calendar.readOnly
                    && hidden.indexOf(calendar.id) === -1) {
                visibleWritable.push(calendar)
            }
        }
        return visibleWritable
    }
    readonly property bool canAddEvent: root.authenticated
        && root.writableCalendars.length > 0

    property bool editorOpen: false
    property var editorEvent: null
    property string editorError: ""
    property bool editorSaving: false
    property var pendingSavePayload: null
    property bool saveScopeOpen: false

    property bool signOutConfirmOpen: false

    ApiClient {
        id: api
        port: Plasmoid.configuration.port || 49153
    }

    SessionEpoch {
        id: sessionEpoch
    }

    AgendaTheme {
        id: theme
        darkMode: root.darkMode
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

        // Keep an open detail card/day list consistent with freshly synced
        // events instead of showing the object captured at click time.
        if (root.selectedEvent) {
            var updated = null
            var all = root.events || []
            for (var j = 0; j < all.length; j++) {
                var candidate = all[j]
                if (candidate && candidate.id === root.selectedEvent.id
                        && candidate.calendarId === root.selectedEvent.calendarId) {
                    updated = candidate
                    break
                }
            }
            if (updated) {
                root.selectedEvent = updated
                root.selectedCalendar = root.calendarMap[updated.calendarId] || null
            } else {
                root.closeEventDetail()
            }
        }
        if (root.dayListOpen) {
            var nextDayEvents = CalendarMath.eventsForDay(root.displayEvents,
                                                          root.dayListDate)
            root.dayListEvents = nextDayEvents
            if (nextDayEvents.length === 0) {
                root.dayListOpen = false
            }
        }
    }

    function loadState() {
        var epoch = sessionEpoch.epoch
        api.request("GET", "/api/state", null, function(status, data) {
            if (!sessionEpoch.isCurrent(epoch)) {
                return
            }
            if (status === 200 && data) {
                root.applyState(data)
                // loadState runs before the first sync and whenever the
                // signed-out app needs fresh moon phases; never POST /sync
                // until the backend has confirmed a usable token.
                if (root.authenticated) {
                    root.sync()
                }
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
        var epoch = sessionEpoch.epoch
        api.request("POST", "/api/sync", {}, function(status, data) {
            if (!sessionEpoch.isCurrent(epoch)) {
                return
            }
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
                var message = (data && data.error) ? "" + data.error : ""
                if (status === 502
                        && message.toLowerCase().indexOf("not authenticated") !== -1) {
                    // The token disappeared or expired. Keep cached events
                    // (design: auth-expired state) but leave signed-in UI.
                    root.authenticated = false
                    root.accountLabel = ""
                    root.lastError = ""
                } else if (message !== "") {
                    root.lastError = message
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

    function mapAnchor(anchorItem) {
        var point = { x: 0, y: 0 }
        if (anchorItem && typeof anchorItem.mapToItem === "function") {
            var mapped = anchorItem.mapToItem(shell, 0, 0)
            point.x = mapped.x
            point.y = mapped.y
        }
        return point
    }

    function openEventDetail(event, anchorItem) {
        if (!event) {
            return
        }
        var point = root.mapAnchor(anchorItem)
        root.selectedEvent = event
        root.selectedCalendar = root.calendarMap[event.calendarId] || null
        root.eventAnchorX = point.x
        root.eventAnchorY = point.y
    }

    function closeEventDetail() {
        root.selectedEvent = null
        root.selectedCalendar = null
    }

    function openAddEditor() {
        root.editorError = ""
        root.editorSaving = false
        root.pendingSavePayload = null
        root.saveScopeOpen = false
        root.editorEvent = null
        root.editorOpen = true
        eventEditor.errorText = ""
        eventEditor.resetToDefaults()
    }

    function openEditEditor(event) {
        if (!event) {
            return
        }
        root.closeEventDetail()
        root.editorError = ""
        root.editorSaving = false
        root.pendingSavePayload = null
        root.saveScopeOpen = false
        root.editorEvent = event
        root.editorOpen = true
        eventEditor.errorText = ""
        eventEditor.loadEvent()
    }

    function saveEvent(payload) {
        if (!payload || root.editorSaving) {
            return
        }
        if (!root.editorEvent) {
            root.editorSaving = true
            root.editorError = ""
            api.request("POST", "/api/events", {
                calendarId: payload.calendarId,
                event: payload
            }, function (status, data) {
                root.editorSaving = false
                if (status === 200) {
                    root.editorOpen = false
                    root.editorEvent = null
                    root.pendingSavePayload = null
                    root.saveScopeOpen = false
                    root.closeEventDetail()
                    root.sync()
                } else {
                    root.editorError = (data && data.error)
                        ? "" + data.error : "Save failed"
                    eventEditor.errorText = root.editorError
                    eventEditor.forceActiveFocus()
                }
            }, 60000)
            return
        }
        if (CalendarMath.needsScopePrompt(root.editorEvent)) {
            // The editor stays mounted behind the prompt; cancelling the
            // prompt returns to it with the edits intact.
            root.pendingSavePayload = payload
            saveScopeDialog.selectedScope = "single"
            root.saveScopeOpen = true
            return
        }
        root.savePayload(payload, "single")
    }

    function savePayload(payload, scope) {
        if (!payload || !root.editorEvent || root.editorSaving) {
            return
        }
        root.editorSaving = true
        root.editorError = ""

        var calendarId = root.editorEvent.calendarId
            ? "" + root.editorEvent.calendarId : ""
        var eventId = root.editorEvent.id ? "" + root.editorEvent.id : ""
        var path = "/api/events/" + encodeURIComponent(calendarId)
                + "/" + encodeURIComponent(eventId)

        api.request("PATCH", path, {
            event: payload,
            scope: scope || "single",
            targetCalendarId: payload.targetCalendarId !== undefined
                ? payload.targetCalendarId : null
        }, function (status, data) {
            root.editorSaving = false
            if (status === 200) {
                root.saveScopeOpen = false
                root.pendingSavePayload = null
                root.editorOpen = false
                root.editorEvent = null
                root.closeEventDetail()
                root.sync()
            } else {
                root.saveScopeOpen = false
                root.pendingSavePayload = null
                root.editorError = (data && data.error)
                    ? "" + data.error : "Save failed"
                eventEditor.errorText = root.editorError
                eventEditor.forceActiveFocus()
            }
        }, 60000)
    }

    function requestDelete(event) {
        if (!event) {
            return
        }
        root.deleteTarget = event
        root.deleteBusy = false
        deleteDialog.selectedScope = "single"
        root.deleteConfirmOpen = true
    }

    function confirmDelete(event, scope) {
        if (!event || root.deleteBusy) {
            return
        }
        root.deleteBusy = true

        var calendarId = event.calendarId ? "" + event.calendarId : ""
        var eventId = event.id ? "" + event.id : ""
        var path = "/api/events/" + encodeURIComponent(calendarId)
                + "/" + encodeURIComponent(eventId)

        api.request("DELETE", path, { scope: scope || "single" }, function (status, data) {
            root.deleteBusy = false
            root.deleteConfirmOpen = false
            root.deleteTarget = null
            if (status === 200) {
                root.closeEventDetail()
                root.sync()
            } else {
                // Keep the detail card open so the user can retry; the
                // event itself has not changed on Google.
                root.toastText = (data && data.error) ? "" + data.error : "Delete failed"
                toastTimer.restart()
                eventDetail.forceActiveFocus()
            }
        }, 60000)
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

        // Signing in starts a new session: ignore any sync or state request
        // that was already in flight under the previous session.
        var epoch = sessionEpoch.begin()
        root.isSyncing = false
        root.authBusy = true
        root.lastError = ""
        api.request("POST", "/api/auth/login", body, function(status, data) {
            if (!sessionEpoch.isCurrent(epoch)) {
                return
            }
            root.authBusy = false
            if (status === 200) {
                root.backendOnline = true
                root.authenticated = !data || data.authenticated !== false
                if (data && data.account) {
                    var account = data.account
                    root.accountLabel = (account && typeof account === "object")
                            ? "" + (account.summary || account.id || "")
                            : "" + account
                }
                root.lastError = ""
                if (root.authenticated) {
                    root.sync()
                }
            } else {
                root.backendOnline = status !== 0
                root.lastError = (data && data.error)
                        ? "" + data.error : "Google sign-in failed"
            }
        }, 320000)
    }

    function signOut() {
        // Log out starts a new session; a sync that was already running must
        // not be able to re-apply its signed-in snapshot when it finishes.
        var epoch = sessionEpoch.begin()
        root.isSyncing = false
        root.authBusy = true
        api.request("POST", "/api/auth/logout", {}, function(status, data) {
            if (!sessionEpoch.isCurrent(epoch)) {
                return
            }
            root.authBusy = false
            if (status === 200) {
                root.calendars = []
                root.events = []
                root.moonPhases = ({})
                root.authenticated = false
                root.accountLabel = ""
                root.lastSync = ""
                root.backendOnline = true
                root.lastError = ""
                // The backend clears its cache on logout, so this reload only
                // restores the current grid range and moon phases.
                root.loadState()
            } else if (status === 0) {
                root.backendOnline = false
                if (data && data.error) {
                    root.lastError = "" + data.error
                }
            } else {
                root.backendOnline = true
                root.lastError = (data && data.error)
                        ? "" + data.error : "Sign out failed"
            }
        }, 15000)
    }

    function refreshNow() {
        root.sync()
        root.refreshWeather()
    }

    function refreshWeather() {
        var serial = root.weatherSerial + 1
        root.weatherSerial = serial
        if (!root.weatherEnabled) {
            root.weatherReport = ({})
            root.weatherLoading = false
            root.weatherError = ""
            return
        }
        if (root.weatherLocation.trim() === "") {
            root.weatherReport = ({})
            root.weatherLoading = false
            root.weatherError = "Set a weather location in settings"
            return
        }
        root.weatherLoading = true
        var path = "/api/weather?provider=" + encodeURIComponent(root.weatherProvider)
                + "&weather_location=" + encodeURIComponent(root.weatherLocation)
                + "&astronomy_location=" + encodeURIComponent(
                    root.astronomyLocation.trim() !== ""
                        ? root.astronomyLocation : root.weatherLocation)
        if (root.rangeStart !== "") {
            path += "&start=" + encodeURIComponent(root.rangeStart)
        }
        if (root.rangeEnd !== "") {
            path += "&end=" + encodeURIComponent(root.rangeEnd)
        }
        api.request("GET", path, null, function (status, data) {
            if (serial !== root.weatherSerial) {
                return
            }
            root.weatherLoading = false
            if (status === 200 && data && data.days) {
                root.weatherReport = data
                root.weatherError = ""
            } else {
                root.weatherReport = ({})
                root.weatherError = (data && data.error)
                    ? "" + data.error : "Weather unavailable"
            }
        }, 30000)
    }

    Component.onCompleted: {
        root.lastDateKey = Format.isoDate(root.now)
        // loadState triggers the first sync once the backend confirms that a
        // usable token exists, avoiding a doomed POST when signed out.
        loadState()
        refreshWeather()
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
                // The view is date-driven; a new local day needs events for it
                // (or fresh moon phases when there is no signed-in account).
                if (root.authenticated) {
                    root.sync()
                } else {
                    root.loadState()
                }
                root.refreshWeather()
            }
        }
    }

    Timer {
        interval: CalendarMath.syncIntervalMillis(
            Plasmoid.configuration.syncIntervalSeconds || 900)
        running: true
        repeat: true
        onTriggered: {
            if (root.authenticated) {
                root.sync()
            } else {
                // Re-discover a backend/token that came up after startup
                // without triggering a red "not authenticated" error.
                root.loadState()
            }
            root.refreshWeather()
        }
    }

    Timer {
        id: toastTimer
        interval: 6000
        onTriggered: root.toastText = ""
    }

    fullRepresentation: Item {
        id: shell
        ColumnLayout {
            anchors.fill: parent
            anchors.margins: Style.px(root.width, 32)
            spacing: Style.px(root.width, 10)

            RowLayout {
                Layout.fillWidth: true
                spacing: Style.px(root.width, 10)

                RowLayout {
                    spacing: Style.px(root.width, 8)
                    Layout.alignment: Qt.AlignTop

                    Kirigami.Icon {
                        objectName: "headerCalendarIcon"
                        Layout.preferredWidth: Style.px(root.width, 22)
                        Layout.preferredHeight: Style.px(root.width, 22)
                        Layout.alignment: Qt.AlignTop
                        source: "view-calendar"
                        color: theme.foreground
                    }

                    ColumnLayout {
                        spacing: Style.px(root.width, 2)

                        RowLayout {
                            spacing: Style.px(root.width, 8)

                            Text {
                                text: Format.header(root.now)
                                color: theme.foreground
                                font.pixelSize: Style.px(root.width, 20)
                                font.bold: true
                            }

                            Text {
                                objectName: "clockText"
                                Layout.alignment: Qt.AlignVCenter
                                text: Format.customClock(root.now, root.clockFormat)
                                color: theme.muted
                                font.family: "monospace"
                                font.pixelSize: Style.px(root.width, 13)
                                font.letterSpacing: Style.px(root.width, 1.2)
                            }
                        }

                        Text {
                            objectName: "statusText"
                            visible: text !== ""
                            Layout.preferredWidth: Math.min(implicitWidth,
                                Style.px(root.width, 440))
                            Layout.maximumWidth: Style.px(root.width, 440)
                            text: !root.authenticated
                                ? "Connect Google Calendar in settings"
                                : root.lastError
                            color: (root.authenticated && root.backendOnline
                                    && !root.isSyncing && root.lastError !== "")
                                ? theme.error : theme.muted
                            font.pixelSize: Style.px(root.width, 12)
                            elide: Text.ElideRight
                        }
                    }
                }

                Item {
                    Layout.fillWidth: true
                }

                Rectangle {
                    objectName: "addEventButton"
                    Layout.preferredWidth: addEventText.implicitWidth
                        + Style.px(root.width, 20)
                    Layout.preferredHeight: Style.px(root.width, 28)
                    radius: Style.px(root.width, 6)
                    color: addEventMouse.containsMouse && enabled
                        ? theme.shade(0.2) : "transparent"
                    border.width: 1
                    border.color: theme.shade(0.3)
                    opacity: root.canAddEvent ? 1 : 0.5
                    enabled: root.canAddEvent

                    Text {
                        id: addEventText
                        anchors.centerIn: parent
                        text: "+ Event"
                        color: theme.foreground
                        font.pixelSize: Style.px(root.width, 12)
                    }

                    HoverHandler {
                        id: addEventHover
                    }

                    MouseArea {
                        id: addEventMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: root.canAddEvent
                        onClicked: root.openAddEditor()
                    }

                    QQC2.ToolTip.visible: addEventHover.hovered && !root.canAddEvent
                    QQC2.ToolTip.text: root.authenticated
                        ? "No writable calendar is visible"
                        : "Connect Google Calendar in settings to add events"
                }

                Rectangle {
                    objectName: "offlineBadge"
                    visible: !root.backendOnline
                    Layout.preferredWidth: offlineBadgeText.implicitWidth
                        + Style.px(root.width, 16)
                    Layout.preferredHeight: Style.px(root.width, 22)
                    radius: height / 2
                    color: Qt.rgba(0.66, 0.23, 0.23, 0.22)
                    border.width: 1
                    border.color: Qt.rgba(0.94, 0.45, 0.45, 0.35)

                    Text {
                        id: offlineBadgeText
                        anchors.centerIn: parent
                        text: "Offline"
                        color: theme.error
                        font.pixelSize: Style.px(root.width, 11)
                    }
                }

                Rectangle {
                    objectName: "syncButton"
                    Layout.preferredWidth: Style.px(root.width, 30)
                    Layout.preferredHeight: Style.px(root.width, 28)
                    radius: Style.px(root.width, 6)
                    opacity: root.isSyncing ? 0.5 : 1.0
                    enabled: !root.isSyncing
                    color: syncHover.hovered && enabled
                        ? theme.shade(0.22) : "transparent"
                    border.width: 1
                    border.color: theme.shade(0.3)

                    Kirigami.Icon {
                        objectName: "syncIcon"
                        anchors.centerIn: parent
                        width: Style.px(root.width, 16)
                        height: width
                        source: "view-refresh"
                        color: theme.foreground
                    }

                    HoverHandler {
                        id: syncHover
                    }

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: !root.isSyncing
                        onClicked: root.refreshNow()
                    }

                    QQC2.ToolTip.visible: syncHover.hovered
                    QQC2.ToolTip.text: root.isSyncing ? "Syncing" : "Sync now"
                }

                Rectangle {
                    objectName: "settingsButton"
                    Layout.preferredWidth: Style.px(root.width, 30)
                    Layout.preferredHeight: Style.px(root.width, 28)
                    radius: Style.px(root.width, 6)
                    color: settingsHover.hovered ? theme.shade(0.22) : "transparent"
                    border.width: 1
                    border.color: theme.shade(0.3)

                    Kirigami.Icon {
                        anchors.centerIn: parent
                        width: Style.px(root.width, 16)
                        height: width
                        source: "configure"
                        color: theme.foreground
                    }

                    HoverHandler {
                        id: settingsHover
                    }

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: root.openSettings()
                    }

                    QQC2.ToolTip.visible: settingsHover.hovered
                    QQC2.ToolTip.text: "Settings"
                }
            }

            MonthGrid {
                Layout.fillWidth: true
                Layout.fillHeight: true
                today: root.now
                events: root.displayEvents
                moonPhases: root.displayedMoonPhases
                moonDetails: root.moonDetails
                weather: root.weatherDays
                calendarMap: root.calendarMap
                darkMode: root.darkMode

                onEventClicked: function (event, anchorItem) {
                    root.openEventDetail(event, anchorItem)
                }

                onMoreClicked: function (date, anchorItem) {
                    var point = root.mapAnchor(anchorItem)
                    root.dayListDate = date
                    root.dayListEvents = CalendarMath.eventsForDay(root.displayEvents, date)
                    root.dayListAnchorX = point.x
                    root.dayListAnchorY = point.y
                    root.dayListOpen = true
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
            busy: root.isSyncing || root.authBusy
            darkMode: root.darkMode
            moonCalendarAvailable: root.moonCalendarAvailable
            replaceMoonEvents: root.replaceMoonEvents
            showMoonPhases: root.showMoonPhases
            mergeSameEvents: root.mergeSameEvents
            clockFormat: root.clockFormat
            weatherEnabled: root.weatherEnabled
            weatherProvider: root.weatherProvider
            weatherLocation: root.weatherLocation
            astronomyLocation: root.astronomyLocation

            onSignInRequested: function (clientConfigText) {
                root.signIn(clientConfigText)
            }
            onDarkModeToggled: function (dark) {
                Plasmoid.configuration.darkMode = dark
            }
            onReplaceMoonEventsToggled: function (replace) {
                Plasmoid.configuration.replaceMoonEvents = replace
            }
            onShowMoonPhasesToggled: function (show) {
                Plasmoid.configuration.showMoonPhases = show
            }
            onMergeSameEventsToggled: function (merge) {
                Plasmoid.configuration.mergeSameEvents = merge
            }
            onClockFormatEdited: function (format) {
                Plasmoid.configuration.clockFormat = format
            }
            onWeatherEnabledToggled: function (enabled) {
                Plasmoid.configuration.weatherEnabled = enabled
                Qt.callLater(root.refreshWeather)
            }
            onWeatherProviderSelected: function (provider) {
                Plasmoid.configuration.weatherProvider = provider
                Qt.callLater(root.refreshWeather)
            }
            onWeatherLocationEdited: function (location) {
                Plasmoid.configuration.weatherLocation = location
                Qt.callLater(root.refreshWeather)
            }
            onAstronomyLocationEdited: function (location) {
                Plasmoid.configuration.astronomyLocation = location
                Qt.callLater(root.refreshWeather)
            }
            onSignOutRequested: root.signOutConfirmOpen = true
            onRefreshRequested: root.refreshNow()
            onCalendarToggled: function (calendarId, visible) {
                root.toggleCalendar(calendarId, visible)
            }
            onClosed: root.settingsOpen = false
        }

        DayEventsList {
            id: dayList
            z: 140
            visible: root.dayListOpen
            date: root.dayListDate
            events: root.dayListEvents
            calendarMap: root.calendarMap
            darkMode: root.darkMode
            anchorX: root.dayListAnchorX
            anchorY: root.dayListAnchorY

            onEventClicked: function (event, anchorItem) {
                root.openEventDetail(event, anchorItem)
                root.dayListOpen = false
            }
            onClosed: root.dayListOpen = false
        }

        EventDetailCard {
            id: eventDetail
            z: 150
            visible: root.selectedEvent !== null
            event: root.selectedEvent
            calendar: root.selectedCalendar
            readOnly: root.selectedEvent
                ? (root.selectedEvent.readOnly === true
                   || (root.selectedCalendar && root.selectedCalendar.readOnly === true))
                : false
            anchorX: root.eventAnchorX
            anchorY: root.eventAnchorY
            darkMode: root.darkMode

            onEditRequested: root.openEditEditor(root.selectedEvent)
            onDeleteRequested: root.requestDelete(root.selectedEvent)
            onClosed: root.closeEventDetail()
        }

        EventEditor {
            id: eventEditor
            z: 200
            visible: root.editorOpen
            event: root.editorEvent
            calendars: root.writableCalendars
            defaultDate: root.now
            defaultCalendarId: root.writableCalendars.length > 0
                ? "" + root.writableCalendars[0].id : ""
            busy: root.editorSaving
            darkMode: root.darkMode

            onSaveRequested: function (payload) {
                root.saveEvent(payload)
            }
            onClosed: {
                root.editorOpen = false
                root.editorEvent = null
                root.pendingSavePayload = null
                root.saveScopeOpen = false
            }
        }

        ConfirmDialog {
            id: saveScopeDialog
            z: 330
            visible: root.saveScopeOpen
            title: "Save repeating event?"
            message: "This event repeats. Choose which events to save."
            confirmText: "Save"
            destructive: false
            scopeChoices: true
            busy: root.editorSaving
            darkMode: root.darkMode

            onAccepted: function (scope) {
                var payload = root.pendingSavePayload
                root.saveScopeOpen = false
                root.savePayload(payload, scope)
            }
            onRejected: {
                root.saveScopeOpen = false
                root.pendingSavePayload = null
                eventEditor.forceActiveFocus()
            }
        }

        ConfirmDialog {
            id: deleteDialog
            z: 300
            visible: root.deleteConfirmOpen
            title: root.deleteTarget
                ? 'Delete "' + (root.deleteTarget.summary || "(No title)") + '"?'
                : "Delete event?"
            message: root.deleteTarget && CalendarMath.needsScopePrompt(root.deleteTarget)
                ? "This event repeats. Choose which events to delete."
                : "This cannot be undone."
            confirmText: "Delete"
            destructive: true
            scopeChoices: root.deleteTarget
                ? CalendarMath.needsScopePrompt(root.deleteTarget) : false
            busy: root.deleteBusy
            darkMode: root.darkMode

            onAccepted: function (scope) {
                root.confirmDelete(root.deleteTarget, scope)
            }
            onRejected: {
                root.deleteConfirmOpen = false
                root.deleteTarget = null
                eventDetail.forceActiveFocus()
            }
        }

        ConfirmDialog {
            id: signOutDialog
            z: 310
            visible: root.signOutConfirmOpen
            title: "Sign out of Google Calendar?"
            message: "Cached events will be removed. You can sign in again at any time."
            confirmText: "Sign out"
            destructive: true
            scopeChoices: false
            busy: root.authBusy
            darkMode: root.darkMode

            onAccepted: function (scope) {
                root.signOutConfirmOpen = false
                root.signOut()
            }
            onRejected: root.signOutConfirmOpen = false
        }

        Rectangle {
            objectName: "toast"
            z: 400
            visible: root.toastText !== ""
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: Style.px(shell.width, 24)
            width: Math.min(Math.max(0, shell.width - Style.px(shell.width, 64)),
                toastLabel.implicitWidth + Style.px(shell.width, 32))
            height: Style.px(shell.width, 36)
            radius: Style.px(shell.width, 8)
            color: theme.glass
            border.width: 1
            border.color: theme.glassBorder

            Text {
                id: toastLabel
                anchors.fill: parent
                anchors.leftMargin: Style.px(shell.width, 16)
                anchors.rightMargin: Style.px(shell.width, 16)
                text: root.toastText
                color: theme.foreground
                font.pixelSize: Style.px(shell.width, 12)
                verticalAlignment: Text.AlignVCenter
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
            }
        }
    }
}
