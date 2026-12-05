import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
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

    // Task 10 replaces these placeholders with backend state.
    property var events: []
    property var moonPhases: ({})

    ApiClient {
        id: api
        port: Plasmoid.configuration.port || 49153
    }

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: root.now = new Date()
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
                    text: "Settings"
                }
            }

            MonthGrid {
                Layout.fillWidth: true
                Layout.fillHeight: true
                today: root.now
                events: root.events
                moonPhases: root.moonPhases
                calendarMap: ({})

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
    }
}
