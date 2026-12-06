import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigamiaddons.dateandtime as KDate
import "CalendarMath.js" as CalendarMath
import "Format.js" as Format
import "Style.js" as Style

// Self-contained so qmltestrunner can instantiate it without the Plasma
// applet or a live ApiClient. main.qml anchors it over the whole widget
// and wires saveRequested/closed to the backend save flows.
Item {
    id: root

    property var event: null
    property var calendars: []
    property date defaultDate: new Date()
    property string defaultCalendarId: ""

    property string errorText: ""
    property bool busy: false
    property string validationError: ""
    property bool darkMode: true

    property date startDate: new Date()
    property int startHour: 10
    property int startMinute: 30
    property date endDate: new Date()
    property int endHour: 11
    property int endMinute: 30
    property bool allDay: false
    property string calendarId: ""

    property bool _loading: false

    readonly property var _calendarLabels: {
        var labels = []
        var list = root.calendars || []
        for (var i = 0; i < list.length; i++) {
            var calendar = list[i]
            labels.push(calendar && (calendar.summary || calendar.id)
                ? ("" + (calendar.summary || calendar.id)) : "Calendar")
        }
        return labels
    }

    signal saveRequested(var payload)
    signal closed()

    AgendaTheme {
        id: theme
        darkMode: root.darkMode
    }

    width: parent ? parent.width : 0
    height: parent ? parent.height : 0
    focus: true

    function isValidDate(value) {
        return value instanceof Date && !isNaN(value.getTime())
    }

    function noneSpec() {
        return {
            frequency: "NONE", interval: 1, weekdays: [],
            end_type: "never", until: null, count: null
        }
    }

    function nextHalfHour(value) {
        var base = root.isValidDate(value) ? value : new Date()
        var totalMinutes = base.getHours() * 60 + base.getMinutes()
        var snapped = (Math.floor(totalMinutes / 30) + 1) * 30
        return new Date(base.getFullYear(), base.getMonth(), base.getDate(),
                        Math.floor(snapped / 60), snapped % 60)
    }

    function dateTimeAt(date, hour, minute) {
        return new Date(date.getFullYear(), date.getMonth(), date.getDate(),
                        hour, minute)
    }

    function localDateTimeText(date, hour, minute) {
        return Format.isoDate(date) + "T" + Format.pad2(hour) + ":"
            + Format.pad2(minute) + ":00"
    }

    function calendarIndexForId(id) {
        var list = root.calendars || []
        for (var i = 0; i < list.length; i++) {
            if (list[i] && "" + list[i].id === "" + id) {
                return i
            }
        }
        return -1
    }

    function pickedCalendarId() {
        if (root.calendarId) {
            return "" + root.calendarId
        }
        if (root.defaultCalendarId) {
            return "" + root.defaultCalendarId
        }
        var list = root.calendars || []
        return list.length > 0 && list[0] && list[0].id ? "" + list[0].id : ""
    }

    function syncEditorControls() {
        // Controls whose bindings are broken by user interaction must be
        // reset explicitly when the editor is reused for another event.
        startTimePicker.hours = root.startHour
        startTimePicker.minutes = root.startMinute
        endTimePicker.hours = root.endHour
        endTimePicker.minutes = root.endMinute
        startDatePopup.value = root.startDate
        endDatePopup.value = root.endDate
        allDaySwitch.checked = root.allDay
    }

    function resetToDefaults() {
        root._loading = true
        titleField.text = ""
        locationField.text = ""
        descriptionField.text = ""
        root.allDay = false

        var start = root.nextHalfHour(root.defaultDate)
        var end = new Date(start.getFullYear(), start.getMonth(),
                           start.getDate(), start.getHours() + 1,
                           start.getMinutes())
        root.startDate = CalendarMath.atMidnight(start)
        root.startHour = start.getHours()
        root.startMinute = start.getMinutes()
        root.endDate = CalendarMath.atMidnight(end)
        root.endHour = end.getHours()
        root.endMinute = end.getMinutes()

        var chosen = ""
        if (root.defaultCalendarId
                && root.calendarIndexForId(root.defaultCalendarId) !== -1) {
            chosen = "" + root.defaultCalendarId
        }
        if (chosen === "") {
            var list = root.calendars || []
            chosen = list.length > 0 && list[0] && list[0].id
                ? "" + list[0].id : (root.defaultCalendarId || "")
        }
        root.calendarId = chosen

        root.validationError = ""
        root.errorText = ""
        recurrenceEditor.startDate = root.startDate
        recurrenceEditor.loadSpec(root.noneSpec())
        root.syncEditorControls()
        root._loading = false
    }

    function loadEvent() {
        if (!root.event) {
            root.resetToDefaults()
            return
        }
        var ev = root.event
        root._loading = true
        titleField.text = ev.summary ? "" + ev.summary : ""
        locationField.text = ev.location ? "" + ev.location : ""
        descriptionField.text = ev.description ? "" + ev.description : ""
        root.calendarId = ev.calendarId ? "" + ev.calendarId : ""

        var dayEvent = CalendarMath.eventIsAllDay(ev)
        root.allDay = dayEvent

        var start = null
        var end = null
        if (dayEvent) {
            if (ev.start && ev.start.date) {
                start = Format.parseISODate(ev.start.date)
            }
            if (ev.end && ev.end.date) {
                var exclusiveEnd = Format.parseISODate(ev.end.date)
                // Backend/Google all-day ends are exclusive; the editor
                // shows (and emits) the inclusive final day.
                end = exclusiveEnd ? CalendarMath.addDays(exclusiveEnd, -1) : null
            }
        } else {
            if (ev.start && ev.start.dateTime) {
                start = CalendarMath.parseDateTime(ev.start.dateTime)
            } else if (ev.start && ev.start.date) {
                start = Format.parseISODate(ev.start.date)
            }
            if (ev.end && ev.end.dateTime) {
                end = CalendarMath.parseDateTime(ev.end.dateTime)
            } else if (ev.end && ev.end.date) {
                end = Format.parseISODate(ev.end.date)
            }
        }
        if (!root.isValidDate(start)) {
            var fallback = root.nextHalfHour(root.defaultDate)
            start = CalendarMath.atMidnight(fallback)
        }
        if (!root.isValidDate(end)) {
            end = start
        }
        if (CalendarMath.daysBetween(start, end) < 0) {
            end = start
        }

        root.startDate = CalendarMath.atMidnight(start)
        root.startHour = start.getHours()
        root.startMinute = start.getMinutes()
        root.endDate = CalendarMath.atMidnight(end)
        root.endHour = end.getHours()
        root.endMinute = end.getMinutes()

        root.validationError = ""
        root.errorText = ""
        recurrenceEditor.startDate = root.startDate
        var spec = (ev.recurrenceSpec && typeof ev.recurrenceSpec === "object")
            ? ev.recurrenceSpec : root.noneSpec()
        recurrenceEditor.loadSpec(spec)
        root.syncEditorControls()
        root._loading = false
    }

    function validate() {
        if (!titleField.text || titleField.text.trim() === "") {
            return "Title is required."
        }
        if (!root.calendarId
                || root.calendarIndexForId(root.calendarId) === -1) {
            return "Choose a writable calendar."
        }
        if (!root.isValidDate(root.startDate) || !root.isValidDate(root.endDate)) {
            return "Please choose a valid date."
        }
        if (root.allDay) {
            if (CalendarMath.daysBetween(root.startDate, root.endDate) < 0) {
                return "End date must be on or after the start date."
            }
        } else {
            var start = root.dateTimeAt(root.startDate, root.startHour,
                                        root.startMinute)
            var end = root.dateTimeAt(root.endDate, root.endHour,
                                      root.endMinute)
            if (!(end.getTime() > start.getTime())) {
                return "End must be after start."
            }
        }

        var spec = recurrenceEditor.specObject()
        var frequencies = ["NONE", "DAILY", "WEEKLY", "MONTHLY", "YEARLY"]
        if (frequencies.indexOf(spec.frequency) === -1) {
            return "Invalid repeat rule."
        }
        if (spec.frequency !== "NONE") {
            if (!isFinite(spec.interval) || spec.interval < 1) {
                return "Repeat interval must be at least 1."
            }
            if (spec.frequency === "WEEKLY"
                    && (!spec.weekdays || spec.weekdays.length === 0)) {
                return "Choose at least one weekday to repeat."
            }
            if (spec.end_type === "until") {
                if (!spec.until) {
                    return "Choose an end date for the repeat."
                }
                var until = Format.parseISODate(spec.until)
                if (!until) {
                    return "Choose a valid end date for the repeat."
                }
                if (CalendarMath.daysBetween(root.startDate, until) < 0) {
                    return "Repeat end date must be on or after the start date."
                }
            }
            if (spec.end_type === "count" && !(Number(spec.count) >= 1)) {
                return "Occurrence count must be at least 1."
            }
        }
        return ""
    }

    function buildPayload() {
        var spec = recurrenceEditor.specObject()
        var mode = ""
        if (!root.event) {
            mode = spec.frequency === "NONE" ? "none" : "replace"
        } else if (!recurrenceEditor.changed) {
            mode = "preserve"
        } else {
            mode = spec.frequency === "NONE" ? "none" : "replace"
        }

        var selectedCalendar = root.pickedCalendarId()
        var targetCalendar = null
        if (root.event && root.event.calendarId && selectedCalendar
                && selectedCalendar !== "" + root.event.calendarId) {
            targetCalendar = selectedCalendar
        }

        var startValue = null
        var endValue = null
        if (root.allDay) {
            startValue = { date: Format.isoDate(root.startDate) }
            endValue = { date: Format.isoDate(root.endDate) }
        } else {
            startValue = {
                dateTime: root.localDateTimeText(root.startDate,
                    root.startHour, root.startMinute)
            }
            endValue = {
                dateTime: root.localDateTimeText(root.endDate,
                    root.endHour, root.endMinute)
            }
        }

        return {
            summary: titleField.text,
            calendarId: selectedCalendar,
            start: startValue,
            end: endValue,
            allDay: root.allDay,
            location: locationField.text,
            description: descriptionField.text,
            recurrence_mode: mode,
            recurrence_spec: spec,
            targetCalendarId: targetCalendar
        }
    }

    function submit() {
        if (root.busy) {
            return
        }
        var error = root.validate()
        if (error !== "") {
            root.validationError = error
            return
        }
        root.validationError = ""
        root.errorText = ""
        root.saveRequested(root.buildPayload())
    }

    function requestClose() {
        if (root.busy) {
            return
        }
        root.closed()
    }

    onStartDateChanged: {
        if (!root._loading && typeof recurrenceEditor !== "undefined"
                && recurrenceEditor) {
            recurrenceEditor.startDate = root.startDate
        }
    }

    onCalendarIdChanged: {
        var index = root.calendarIndexForId(root.calendarId)
        if (index !== -1 && calendarCombo.currentIndex !== index) {
            calendarCombo.currentIndex = index
        }
    }

    onEventChanged: {
        if (root.event) {
            root.loadEvent()
        } else {
            root.resetToDefaults()
        }
    }

    Component.onCompleted: {
        if (root.event) {
            root.loadEvent()
        } else {
            root.resetToDefaults()
        }
    }

    onVisibleChanged: {
        if (root.visible) {
            root.forceActiveFocus()
            if (root.event) {
                root.loadEvent()
            } else {
                root.resetToDefaults()
            }
        }
    }

    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.58)

        MouseArea {
            anchors.fill: parent
            onClicked: root.requestClose()
        }
    }

    Rectangle {
        id: shadow
        objectName: "editorShadow"
        anchors.centerIn: parent
        anchors.verticalCenterOffset: 5
        width: editorCard.width
        height: editorCard.height
        radius: 18
        color: Qt.rgba(0, 0, 0, 0.38)
        z: 1
    }

    Rectangle {
        id: editorCard
        objectName: "editorCard"
        anchors.centerIn: parent
        width: Math.max(0, Math.min(parent.width - 48, 680))
        height: Math.max(0, Math.min(parent.height - 48, 680))
        radius: 18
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

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 22
            spacing: 12

            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Text {
                    objectName: "editorTitle"
                    Layout.fillWidth: true
                    text: root.event ? "Edit event" : "New event"
                    color: theme.foreground
                    font.pixelSize: 20
                    font.weight: Font.DemiBold
                }

                QQC2.Button {
                    objectName: "closeButton"
                    text: "✕"
                    flat: true
                    enabled: !root.busy
                    onClicked: root.requestClose()

                    contentItem: Text {
                        text: "✕"
                        color: theme.foreground
                        font.pixelSize: 18
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                }
            }

            Flickable {
                id: contentFlick
                Layout.fillWidth: true
                Layout.fillHeight: true
                contentWidth: width
                contentHeight: contentColumn.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                ColumnLayout {
                    id: contentColumn
                    width: contentFlick.width
                    spacing: 10

                    QQC2.TextField {
                        id: titleField
                        objectName: "titleField"
                        Layout.fillWidth: true
                        placeholderText: "Title"
                        color: theme.foreground
                        selectByMouse: true
                        background: Rectangle {
                            color: theme.inputBackground
                            border.width: 1
                            border.color: theme.line
                            radius: 8
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        Text {
                            text: "Calendar"
                            color: theme.muted
                            font.pixelSize: 12
                        }

                        QQC2.ComboBox {
                            id: calendarCombo
                            objectName: "calendarCombo"
                            Layout.fillWidth: true
                            model: root._calendarLabels
                            onCurrentIndexChanged: {
                                if (!root._loading) {
                                    var list = root.calendars || []
                                    if (currentIndex >= 0
                                            && currentIndex < list.length) {
                                        root.calendarId = "" + list[currentIndex].id
                                    }
                                }
                            }
                        }
                    }

                    QQC2.Switch {
                        id: allDaySwitch
                        objectName: "allDaySwitch"
                        text: "All day"
                        checked: root.allDay
                        onToggled: root.allDay = checked
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        Text {
                            text: "Start"
                            color: theme.muted
                            font.pixelSize: 12
                        }

                        QQC2.Button {
                            id: startDateButton
                            objectName: "startDateButton"
                            text: Format.isoDate(root.startDate)
                            onClicked: startDatePopup.open()
                        }
                    }

                    KDate.TimePicker {
                        id: startTimePicker
                        objectName: "startTimePicker"
                        Layout.fillWidth: true
                        visible: !root.allDay
                        hours: root.startHour
                        minutes: root.startMinute
                        onHoursChanged: {
                            if (!root._loading) {
                                root.startHour = hours
                            }
                        }
                        onMinutesChanged: {
                            if (!root._loading) {
                                root.startMinute = minutes
                            }
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        Text {
                            text: "End"
                            color: theme.muted
                            font.pixelSize: 12
                        }

                        QQC2.Button {
                            id: endDateButton
                            objectName: "endDateButton"
                            text: Format.isoDate(root.endDate)
                            onClicked: endDatePopup.open()
                        }
                    }

                    KDate.TimePicker {
                        id: endTimePicker
                        objectName: "endTimePicker"
                        Layout.fillWidth: true
                        visible: !root.allDay
                        hours: root.endHour
                        minutes: root.endMinute
                        onHoursChanged: {
                            if (!root._loading) {
                                root.endHour = hours
                            }
                        }
                        onMinutesChanged: {
                            if (!root._loading) {
                                root.endMinute = minutes
                            }
                        }
                    }

                    QQC2.TextField {
                        id: locationField
                        objectName: "locationField"
                        Layout.fillWidth: true
                        placeholderText: "Location"
                        color: theme.foreground
                        selectByMouse: true
                        background: Rectangle {
                            color: theme.inputBackground
                            border.width: 1
                            border.color: theme.line
                            radius: 8
                        }
                    }

                    QQC2.TextArea {
                        id: descriptionField
                        objectName: "descriptionField"
                        Layout.fillWidth: true
                        implicitHeight: 76
                        placeholderText: "Description"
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

                    RecurrenceEditor {
                        id: recurrenceEditor
                        objectName: "recurrenceEditor"
                        Layout.fillWidth: true
                        darkMode: root.darkMode
                    }
                }
            }

            Text {
                objectName: "validationError"
                Layout.fillWidth: true
                visible: root.validationError !== ""
                text: root.validationError
                color: theme.error
                font.pixelSize: 12
                wrapMode: Text.WordWrap
            }

            Text {
                objectName: "errorText"
                Layout.fillWidth: true
                visible: root.errorText !== ""
                text: root.errorText
                color: theme.error
                font.pixelSize: 12
                wrapMode: Text.WordWrap
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Item {
                    Layout.fillWidth: true
                }

                QQC2.Button {
                    objectName: "cancelButton"
                    text: "Cancel"
                    enabled: !root.busy
                    onClicked: root.requestClose()
                }

                QQC2.Button {
                    objectName: "saveButton"
                    text: root.busy ? "Saving…" : "Save"
                    enabled: !root.busy
                    onClicked: root.submit()
                }
            }
        }
    }

    KDate.DatePopup {
        id: startDatePopup
        objectName: "startDatePopup"
        value: root.startDate
        onAccepted: root.startDate = startDatePopup.value
    }

    KDate.DatePopup {
        id: endDatePopup
        objectName: "endDatePopup"
        value: root.endDate
        onAccepted: root.endDate = endDatePopup.value
    }

    Keys.onEscapePressed: {
        if (root.visible) {
            root.requestClose()
        }
    }
}
