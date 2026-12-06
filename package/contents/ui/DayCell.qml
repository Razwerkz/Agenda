import QtQuick
import QtQuick.Controls as QQC2
import "Style.js" as Style

Item {
    id: root

    property date dayDate: new Date()
    property bool isToday: false
    property bool isOtherMonth: false
    property string moonPhase: ""
    property string moonTooltip: ""
    property var weather: null
    property var chips: []
    property int hiddenCount: 0
    property real barSpace: 0
    property var calendarMap: ({})

    signal eventClicked(var event, var anchorItem)
    signal moreClicked(var date, var anchorItem)

    property bool darkMode: true
    property bool isLastColumn: false
    property bool isLastRow: false

    AgendaTheme {
        id: theme
        darkMode: root.darkMode
    }

    // px() is calibrated to the whole grid width; a cell is only 1/7 of it.
    property real scaleWidth: width
    readonly property real padding: Style.px(scaleWidth, 8)
    readonly property real numberSize: Style.px(scaleWidth, 24)
    readonly property real dateGap: Style.px(scaleWidth, 2)
    readonly property real dateRowHeight: padding + numberSize + dateGap
    readonly property real moreHeight: Style.px(scaleWidth, 12)
    readonly property real bottomInset: Style.px(scaleWidth, 2)
    readonly property real chipGap: Style.px(scaleWidth, 1)
    readonly property real maxChipHeight: Style.px(scaleWidth, 16)
    readonly property real minChipHeight: Math.max(1, Style.px(scaleWidth, 12))
    readonly property bool hasWeather: weather !== null && weather !== undefined
        && weather.high !== undefined && weather.low !== undefined
    readonly property bool hasSunrise: hasWeather && weather.sunrise !== undefined
        && weather.sunrise !== ""
    readonly property bool hasSunset: hasWeather && weather.sunset !== undefined
        && weather.sunset !== ""
    readonly property real moonIconSize: Style.px(scaleWidth, 13)
    readonly property real weatherIconSize: moonIconSize
    readonly property real sunIconSize: moonIconSize
    readonly property real sunRowHeight: (hasSunrise || hasSunset)
        ? Style.px(scaleWidth, 15) : 0
    readonly property real bottomReserve: bottomInset + sunRowHeight
        + (hiddenCount > 0 ? moreHeight : 0)
    readonly property string weatherTooltipText: {
        if (!hasWeather) {
            return ""
        }
        var parts = []
        if (weather.condition) {
            parts.push("" + weather.condition)
        }
        parts.push("High " + weather.high + "°F · Low " + weather.low + "°F")
        if (weather.precipitation !== undefined && weather.precipitation !== null) {
            parts.push("Precipitation " + weather.precipitation + "%")
        }
        if (weather.wind !== undefined && weather.wind !== null) {
            parts.push("Wind " + weather.wind + " mph")
        }
        return parts.join("\n")
    }
    readonly property real chipTop: dateRowHeight + barSpace
    readonly property real chipsAreaHeight: Math.max(0, height - chipTop
        - bottomReserve)
    // Shrink chips just enough that every chip layoutWeek returned stays
    // visible; at the target-size 130 px cell this stays around 15-16 px.
    readonly property real chipHeight: {
        var count = chips ? chips.length : 0
        if (count <= 0) {
            return 0
        }
        var available = chipsAreaHeight - chipGap * (count - 1)
        return Math.max(0, Math.min(maxChipHeight, available / count))
    }

    function calendarColorFor(event) {
        if (!event || !root.calendarMap) {
            return "#039be5"
        }
        var calendar = root.calendarMap[event.calendarId]
        if (calendar && typeof calendar.backgroundColor === "string"
                && calendar.backgroundColor !== "") {
            return calendar.backgroundColor
        }
        return "#039be5"
    }

    function calendarColorsFor(event) {
        var list = event && event.mergedEvents ? event.mergedEvents : [event]
        var colors = []
        for (var i = 0; i < list.length; i++) {
            colors.push(root.calendarColorFor(list[i]))
        }
        return colors
    }

    Rectangle {
        anchors.fill: parent
        visible: root.isToday
        color: theme.todayTint
    }

    // Hairline column separator; the outer right edge stays clean.
    Rectangle {
        objectName: "rightBorder"
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        width: 1
        color: theme.line
        visible: !root.isLastColumn
    }

    // Hairline row separator; the outer bottom edge stays clean.
    Rectangle {
        objectName: "bottomBorder"
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 1
        color: theme.line
        visible: !root.isLastRow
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
        color: theme.todayBackground
        visible: root.isToday
    }

    Text {
        id: dateNumberText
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
        color: root.isToday ? theme.todayForeground : theme.foreground
        opacity: root.isOtherMonth ? 0.34 : 1.0
        font.pixelSize: Style.px(root.scaleWidth, 15)
        font.weight: root.isToday ? Font.DemiBold : Font.Normal
    }

    MoonIcon {
        id: moonIcon
        objectName: "moonIcon"
        anchors.right: parent.right
        anchors.verticalCenter: dateNumberText.verticalCenter
        anchors.rightMargin: root.padding
        width: root.moonIconSize
        height: width
        phase: root.moonPhase
        tooltipText: root.moonTooltip
        darkMode: root.darkMode
        opacity: 0.55
        visible: root.moonPhase !== ""
    }

    Row {
        id: weatherBadge
        objectName: "weatherBadge"
        anchors.left: parent.left
        anchors.leftMargin: root.padding + root.numberSize + Style.px(root.scaleWidth, 5)
        anchors.right: moonIcon.left
        anchors.rightMargin: Style.px(root.scaleWidth, 4)
        anchors.top: parent.top
        anchors.topMargin: root.padding
        height: root.numberSize
        spacing: Style.px(root.scaleWidth, 3)
        visible: root.hasWeather
        opacity: root.isOtherMonth ? 0.34 : 0.6

        Item {
            width: root.weatherIconSize
            height: root.numberSize

            WeatherIcon {
                id: weatherIcon
                objectName: "weatherIcon"
                anchors.centerIn: parent
                width: root.weatherIconSize
                height: root.weatherIconSize
                condition: root.weather ? root.weather.icon : ""
                darkMode: root.darkMode
            }
        }

        Text {
            objectName: "weatherText"
            width: Math.max(0, weatherBadge.width - root.weatherIconSize
                - weatherBadge.spacing)
            height: root.numberSize
            text: root.hasWeather
                ? root.weather.high + "/" + root.weather.low + "°F" : ""
            color: theme.foreground
            font.pixelSize: Style.px(root.scaleWidth, 15)
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
            maximumLineCount: 1
        }

        HoverHandler {
            id: weatherHover
        }

        QQC2.ToolTip {
            objectName: "weatherTooltip"
            visible: weatherHover.hovered && root.hasWeather
            text: root.weatherTooltipText
            delay: 400
        }
    }

    Row {
        id: sunriseRow
        objectName: "sunriseRow"
        visible: root.hasSunrise
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        anchors.leftMargin: root.padding
        anchors.bottomMargin: root.bottomInset
        height: root.sunRowHeight
        spacing: Style.px(root.scaleWidth, 3)
        opacity: root.isOtherMonth ? 0.34 : 0.58

        SunEventIcon {
            objectName: "sunriseIcon"
            width: root.sunIconSize
            height: root.sunIconSize
            sunrise: true
            darkMode: root.darkMode
        }

        Text {
            objectName: "sunriseTime"
            text: root.hasSunrise ? root.weather.sunrise : ""
            color: theme.foreground
            font.pixelSize: Style.px(root.scaleWidth, 9)
            verticalAlignment: Text.AlignVCenter
        }

        HoverHandler {
            id: sunriseHover
        }

        QQC2.ToolTip {
            objectName: "sunriseTooltip"
            visible: sunriseHover.hovered && root.hasSunrise
            text: root.hasSunrise ? "Sunrise " + root.weather.sunrise : ""
            delay: 400
        }
    }

    Row {
        id: sunsetRow
        objectName: "sunsetRow"
        visible: root.hasSunset
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.rightMargin: root.padding
        anchors.bottomMargin: root.bottomInset
        height: root.sunRowHeight
        spacing: Style.px(root.scaleWidth, 3)
        opacity: root.isOtherMonth ? 0.34 : 0.58

        Text {
            objectName: "sunsetTime"
            text: root.hasSunset ? root.weather.sunset : ""
            color: theme.foreground
            font.pixelSize: Style.px(root.scaleWidth, 9)
            verticalAlignment: Text.AlignVCenter
        }

        SunEventIcon {
            objectName: "sunsetIcon"
            width: root.sunIconSize
            height: root.sunIconSize
            sunrise: false
            darkMode: root.darkMode
        }

        HoverHandler {
            id: sunsetHover
        }

        QQC2.ToolTip {
            objectName: "sunsetTooltip"
            visible: sunsetHover.hovered && root.hasSunset
            text: root.hasSunset ? "Sunset " + root.weather.sunset : ""
            delay: 400
        }
    }

    // Chips sit below the bar lanes; a bottom `+N more` label counts every
    // hidden bar and chip for this day.
    Text {
        id: moreLabel
        objectName: "moreLabel"
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.leftMargin: root.padding
        anchors.rightMargin: root.padding
        anchors.bottomMargin: root.bottomInset + root.sunRowHeight
        height: root.moreHeight
        verticalAlignment: Text.AlignVCenter
        text: "+" + root.hiddenCount + " more"
        color: theme.muted
        opacity: root.isOtherMonth ? 0.42 : 1.0
        font.pixelSize: Style.px(root.scaleWidth, 10)
        visible: root.hiddenCount > 0

        TapHandler {
            onTapped: root.moreClicked(root.dayDate, moreLabel)
        }
    }

    Item {
        id: chipContainer
        objectName: "chipContainer"
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.topMargin: root.chipTop
        anchors.bottom: parent.bottom
        anchors.bottomMargin: root.hiddenCount > 0
            ? root.moreHeight + root.bottomInset + root.sunRowHeight
            : root.bottomInset + root.sunRowHeight
        opacity: root.isOtherMonth ? 0.42 : 1.0
        clip: true

        Column {
            anchors.fill: parent
            spacing: root.chipGap

            Repeater {
                model: root.chips

                delegate: EventChip {
                    objectName: "eventChip" + index
                    width: parent.width
                    height: root.chipHeight
                    event: modelData
                    calendarColor: root.calendarColorFor(modelData)
                    colors: root.calendarColorsFor(modelData)
                    scaleWidth: root.scaleWidth
                    darkMode: root.darkMode

                    onClicked: function (event, anchorItem) {
                        root.eventClicked(event, anchorItem)
                    }
                }
            }
        }
    }
}
