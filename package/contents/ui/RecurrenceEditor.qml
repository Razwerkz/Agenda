import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigamiaddons.dateandtime as KDate
import "CalendarMath.js" as CalendarMath
import "Format.js" as Format
import "Style.js" as Style

// Self-contained recurrence editor so qmltestrunner can instantiate it
// without the Plasma applet or a live ApiClient.
//
// `specChanged` is the implicit change signal of the `spec` property (QML
// forbids redeclaring it); user edits reassign `spec` from specObject(),
// which emits that signal and keeps `spec` current.
ColumnLayout {
    id: root

    property var spec: null
    property date startDate: new Date()
    property bool changed: false
    property bool darkMode: true

    property int presetIndex: 0

    AgendaTheme {
        id: theme
        darkMode: root.darkMode
    }
    property string frequency: "NONE"
    property int interval: 1
    property var weekdays: []
    property string endType: "never"
    property date untilDate: new Date()
    property var count: null

    property bool _loading: true
    property bool _syncing: false
    readonly property var _weekdayOrder: ["MO", "TU", "WE", "TH", "FR", "SA", "SU"]
    readonly property var _weekdaysMoFr: ["MO", "TU", "WE", "TH", "FR"]
    readonly property var _presetLabels: [
        "Does not repeat", "Daily", "Weekly", "Every weekday",
        "Monthly", "Yearly", "Custom"
    ]

    function isValidDate(value) {
        return value instanceof Date && !isNaN(value.getTime())
    }

    function weekdayCodeForDate(value) {
        var jsDayCodes = ["SU", "MO", "TU", "WE", "TH", "FR", "SA"]
        var date = isValidDate(value) ? value : new Date()
        return jsDayCodes[date.getDay()]
    }

    function startWeekdayCode() {
        return weekdayCodeForDate(root.startDate)
    }

    function normalizedWeekdays(list) {
        var wanted = {}
        var source = list || []
        for (var i = 0; i < source.length; i++) {
            var code = ("" + source[i]).toUpperCase()
            if (root._weekdayOrder.indexOf(code) !== -1) {
                wanted[code] = true
            }
        }
        var result = []
        for (var j = 0; j < root._weekdayOrder.length; j++) {
            if (wanted[root._weekdayOrder[j]]) {
                result.push(root._weekdayOrder[j])
            }
        }
        return result
    }

    function sameWeekdays(a, b) {
        var left = root.normalizedWeekdays(a)
        var right = root.normalizedWeekdays(b)
        if (left.length !== right.length) {
            return false
        }
        for (var i = 0; i < left.length; i++) {
            if (left[i] !== right[i]) {
                return false
            }
        }
        return true
    }

    function specObject() {
        var resultFrequency = root.frequency ? "" + root.frequency : "NONE"
        var intervalValue = Math.floor(Number(root.interval))
        if (!isFinite(intervalValue) || intervalValue < 1) {
            intervalValue = 1
        }
        var result = {
            frequency: resultFrequency,
            interval: intervalValue,
            weekdays: resultFrequency === "WEEKLY"
                ? root.normalizedWeekdays(root.weekdays) : [],
            end_type: "never",
            until: null,
            count: null
        }
        if (resultFrequency !== "NONE") {
            if (root.endType === "until") {
                result.end_type = "until"
                result.until = root.isValidDate(root.untilDate)
                    ? Format.isoDate(root.untilDate) : null
            } else if (root.endType === "count") {
                result.end_type = "count"
                var rawCount = (root.count === null || root.count === undefined)
                    ? 10 : root.count
                var countValue = Math.floor(Number(rawCount))
                result.count = isFinite(countValue) ? countValue : 10
            }
        }
        return result
    }

    function syncControls() {
        root._syncing = true
        if (customFrequencyCombo.currentIndex !== root.customFrequencyIndex()) {
            customFrequencyCombo.currentIndex = root.customFrequencyIndex()
        }
        if (intervalSpin.value !== root.interval) {
            intervalSpin.value = root.interval
        }
        var desiredCount = (root.count === null || root.count === undefined)
            ? 10 : root.count
        if (countSpin.value !== desiredCount) {
            countSpin.value = desiredCount
        }
        untilPopup.value = root.untilDate
        root._syncing = false
    }

    function notifyChanged() {
        if (root._loading) {
            return
        }
        root.changed = true
        root._loading = true
        root.spec = root.specObject()
        root._loading = false
    }

    function matchedPreset(frequencyValue, intervalValue, days, endTypeValue) {
        if (frequencyValue === "NONE") {
            return 0
        }
        if (intervalValue === 1 && endTypeValue === "never") {
            if (frequencyValue === "DAILY" && days.length === 0) {
                return 1
            }
            if (frequencyValue === "WEEKLY"
                    && root.sameWeekdays(days, [root.startWeekdayCode()])) {
                return 2
            }
            if (frequencyValue === "WEEKLY"
                    && root.sameWeekdays(days, root._weekdaysMoFr)) {
                return 3
            }
            if (frequencyValue === "MONTHLY" && days.length === 0) {
                return 4
            }
            if (frequencyValue === "YEARLY" && days.length === 0) {
                return 5
            }
        }
        return 6
    }

    function loadSpec(newSpec) {
        var source = (newSpec && typeof newSpec === "object") ? newSpec : {}
        var frequencies = ["NONE", "DAILY", "WEEKLY", "MONTHLY", "YEARLY"]
        var loadedFrequency = ("" + (source.frequency || "NONE")).toUpperCase()
        if (frequencies.indexOf(loadedFrequency) === -1) {
            loadedFrequency = "NONE"
        }
        var loadedInterval = parseInt(source.interval, 10)
        if (isNaN(loadedInterval) || loadedInterval < 1) {
            loadedInterval = 1
        }
        var loadedDays = root.normalizedWeekdays(source.weekdays)
        if (loadedFrequency !== "WEEKLY") {
            loadedDays = []
        }
        var loadedEndType = "" + (source.end_type || source.endType || "never")
        if (["never", "until", "count"].indexOf(loadedEndType) === -1) {
            loadedEndType = "never"
        }
        var loadedUntil = root.isValidDate(root.startDate)
            ? CalendarMath.atMidnight(root.startDate) : new Date()
        if (source.until) {
            var parsedUntil = Format.parseISODate(source.until)
            if (parsedUntil) {
                loadedUntil = parsedUntil
            }
        }
        var loadedCount = null
        if (source.count !== null && source.count !== undefined) {
            var parsedCount = parseInt(source.count, 10)
            loadedCount = isNaN(parsedCount) ? null : parsedCount
        }
        if (loadedFrequency === "WEEKLY" && loadedDays.length === 0) {
            loadedDays = [root.startWeekdayCode()]
        }

        root._loading = true
        root.frequency = loadedFrequency
        root.interval = loadedInterval
        root.weekdays = loadedDays
        root.endType = loadedEndType
        root.untilDate = loadedUntil
        root.count = loadedCount
        root.presetIndex = root.matchedPreset(
            loadedFrequency, loadedInterval, loadedDays, loadedEndType)
        root.spec = root.specObject()
        root._loading = false
        root.syncControls()
        root.changed = false
    }

    function choosePreset(index) {
        var chosen = Math.floor(Number(index))
        if (!isFinite(chosen) || chosen < 0) {
            chosen = 0
        }
        if (chosen > 6) {
            chosen = 6
        }
        var startCode = root.startWeekdayCode()
        root._loading = true
        root.presetIndex = chosen
        if (chosen === 0) {
            root.frequency = "NONE"
            root.interval = 1
            root.weekdays = []
            root.endType = "never"
            root.count = null
        } else if (chosen === 1) {
            root.frequency = "DAILY"
            root.interval = 1
            root.weekdays = []
            root.endType = "never"
            root.count = null
        } else if (chosen === 2) {
            root.frequency = "WEEKLY"
            root.interval = 1
            root.weekdays = [startCode]
            root.endType = "never"
            root.count = null
        } else if (chosen === 3) {
            root.frequency = "WEEKLY"
            root.interval = 1
            root.weekdays = root._weekdaysMoFr.slice()
            root.endType = "never"
            root.count = null
        } else if (chosen === 4) {
            root.frequency = "MONTHLY"
            root.interval = 1
            root.weekdays = []
            root.endType = "never"
            root.count = null
        } else if (chosen === 5) {
            root.frequency = "YEARLY"
            root.interval = 1
            root.weekdays = []
            root.endType = "never"
            root.count = null
        } else {
            if (root.frequency === "NONE") {
                root.frequency = "WEEKLY"
            }
            if (root.frequency === "WEEKLY" && root.weekdays.length === 0) {
                root.weekdays = [startCode]
            }
            if (!root.interval || root.interval < 1) {
                root.interval = 1
            }
            if (["never", "until", "count"].indexOf(root.endType) === -1) {
                root.endType = "never"
            }
        }
        root._loading = false
        root.syncControls()
        root.notifyChanged()
    }

    function setWeekday(code, on) {
        var normalizedCode = ("" + code).toUpperCase()
        if (root._weekdayOrder.indexOf(normalizedCode) === -1) {
            return
        }
        var days = root.normalizedWeekdays(root.weekdays)
        var at = days.indexOf(normalizedCode)
        if (on && at === -1) {
            days.push(normalizedCode)
        } else if (!on && at !== -1) {
            days.splice(at, 1)
        }
        days = root.normalizedWeekdays(days)

        root._loading = true
        if (on && root.frequency !== "WEEKLY") {
            root.frequency = "WEEKLY"
            root.presetIndex = 6
        } else if (root.presetIndex === 2
                   && !root.sameWeekdays(days, [root.startWeekdayCode()])) {
            root.presetIndex = 6
        } else if (root.presetIndex === 3
                   && !root.sameWeekdays(days, root._weekdaysMoFr)) {
            root.presetIndex = 6
        }
        root._loading = false
        // Fires onWeekdaysChanged, which notifies exactly once.
        root.weekdays = days
    }

    function endIndexForType(type) {
        if (type === "until") {
            return 1
        }
        if (type === "count") {
            return 2
        }
        return 0
    }

    function endTypeForIndex(index) {
        if (index === 1) {
            return "until"
        }
        if (index === 2) {
            return "count"
        }
        return "never"
    }

    function customFrequencyIndex() {
        var order = ["DAILY", "WEEKLY", "MONTHLY", "YEARLY"]
        var index = order.indexOf(root.frequency)
        return index === -1 ? 1 : index
    }

    function customFrequencyForIndex(index) {
        var order = ["DAILY", "WEEKLY", "MONTHLY", "YEARLY"]
        return (index >= 0 && index < order.length) ? order[index] : "WEEKLY"
    }

    function chooseCustomFrequency(value) {
        var frequencyValue = ("" + value).toUpperCase()
        if (["DAILY", "WEEKLY", "MONTHLY", "YEARLY"].indexOf(frequencyValue) === -1) {
            return
        }
        root._loading = true
        root.frequency = frequencyValue
        if (frequencyValue === "WEEKLY" && (root.weekdays || []).length === 0) {
            root.weekdays = [root.startWeekdayCode()]
        }
        root._loading = false
        root.syncControls()
        root.notifyChanged()
    }

    onSpecChanged: {
        if (!root._loading) {
            root.loadSpec(root.spec)
        }
    }

    onPresetIndexChanged: {
        if (!root._loading) {
            root.choosePreset(root.presetIndex)
        }
    }

    onFrequencyChanged: {
        if (!root._loading) {
            root._syncing = true
            var index = root.customFrequencyIndex()
            if (customFrequencyCombo.currentIndex !== index) {
                customFrequencyCombo.currentIndex = index
            }
            root._syncing = false
            root.notifyChanged()
        }
    }

    onIntervalChanged: {
        if (!root._loading) {
            root._syncing = true
            if (intervalSpin.value !== root.interval) {
                intervalSpin.value = root.interval
            }
            root._syncing = false
            root.notifyChanged()
        }
    }

    onWeekdaysChanged: {
        if (!root._loading) {
            root.notifyChanged()
        }
    }

    onStartDateChanged: {
        if (!root._loading && root.presetIndex === 2) {
            // Keep the Weekly preset on the (possibly new) start weekday.
            root._loading = true
            root.weekdays = [root.startWeekdayCode()]
            root._loading = false
            root.notifyChanged()
        }
    }

    onEndTypeChanged: {
        if (!root._loading) {
            root.notifyChanged()
        }
    }

    onUntilDateChanged: {
        if (!root._loading) {
            root.notifyChanged()
        }
    }

    onCountChanged: {
        if (!root._loading) {
            root._syncing = true
            var desiredCount = (root.count === null
                || root.count === undefined) ? 10 : root.count
            if (countSpin.value !== desiredCount) {
                countSpin.value = desiredCount
            }
            root._syncing = false
            root.notifyChanged()
        }
    }

    Component.onCompleted: root.loadSpec(root.spec)

    spacing: 8

    RowLayout {
        Layout.fillWidth: true
        spacing: 10

        Text {
            text: "Repeat"
            color: theme.foreground
            font.pixelSize: 13
        }

        QQC2.ComboBox {
            id: repeatPreset
            objectName: "repeatPreset"
            Layout.fillWidth: true
            model: root._presetLabels
            currentIndex: root.presetIndex
            onCurrentIndexChanged: {
                if (!root._loading && currentIndex !== root.presetIndex) {
                    root.choosePreset(currentIndex)
                }
            }
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        visible: root.presetIndex === 6
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            Text {
                text: "Repeat every"
                color: theme.muted
                font.pixelSize: 12
            }

            QQC2.ComboBox {
                id: customFrequencyCombo
                objectName: "customFrequencyCombo"
                Layout.fillWidth: true
                model: ["Days", "Weeks", "Months", "Years"]
                onCurrentIndexChanged: {
                    if (!root._loading && !root._syncing) {
                        root.chooseCustomFrequency(
                            root.customFrequencyForIndex(currentIndex))
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            Text {
                text: "Interval"
                color: theme.muted
                font.pixelSize: 12
            }

            QQC2.SpinBox {
                id: intervalSpin
                objectName: "intervalSpin"
                from: 1
                to: 99
                editable: true
                value: 1
                onValueChanged: {
                    if (!root._loading && !root._syncing) {
                        root.interval = value
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            visible: root.frequency === "WEEKLY"

            Repeater {
                model: [
                    { code: "SU", label: "S" }, { code: "MO", label: "M" },
                    { code: "TU", label: "T" }, { code: "WE", label: "W" },
                    { code: "TH", label: "T" }, { code: "FR", label: "F" },
                    { code: "SA", label: "S" }
                ]

                delegate: QQC2.Button {
                    objectName: "weekday" + modelData.code
                    text: modelData.label
                    checkable: true
                    checked: (root.weekdays || []).indexOf(modelData.code) !== -1
                    Layout.preferredWidth: 36
                    onToggled: root.setWeekday(modelData.code, checked)
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            Text {
                text: "Ends"
                color: theme.muted
                font.pixelSize: 12
            }

            QQC2.ComboBox {
                id: endTypeCombo
                objectName: "endTypeCombo"
                Layout.fillWidth: true
                model: ["Never", "On date", "After N occurrences"]
                currentIndex: root.endIndexForType(root.endType)
                onCurrentIndexChanged: {
                    var type = root.endTypeForIndex(currentIndex)
                    if (!root._loading && type !== root.endType) {
                        root.endType = type
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            visible: root.endType === "until"

            Text {
                text: "On"
                color: theme.muted
                font.pixelSize: 12
            }

            QQC2.Button {
                objectName: "untilButton"
                text: root.isValidDate(root.untilDate)
                    ? Format.isoDate(root.untilDate) : "Select date"
                onClicked: untilPopup.open()
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            visible: root.endType === "count"

            Text {
                text: "After"
                color: theme.muted
                font.pixelSize: 12
            }

            QQC2.SpinBox {
                id: countSpin
                objectName: "countSpin"
                from: 1
                to: 999
                editable: true
                value: 10
                onValueChanged: {
                    if (!root._loading && !root._syncing) {
                        root.count = value
                    }
                }
            }

            Text {
                text: "occurrences"
                color: theme.muted
                font.pixelSize: 12
            }
        }
    }

    // Zero-size host so the modal popup never takes part in this layout.
    Item {
        Layout.preferredWidth: 0
        Layout.preferredHeight: 0

        KDate.DatePopup {
            id: untilPopup
            objectName: "untilPopup"
            value: root.untilDate
            onAccepted: root.untilDate = untilPopup.value
        }
    }
}
