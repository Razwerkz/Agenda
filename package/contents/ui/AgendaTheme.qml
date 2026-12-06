import QtQuick

// Central palette for the transparent HUD. Event/calendar colors stay
// independent; every non-event surface and text element uses these values.
QtObject {
    id: root

    property bool darkMode: true

    readonly property color foreground: darkMode ? "#ffffff" : "#111111"
    readonly property color muted: darkMode
        ? Qt.rgba(1, 1, 1, 0.68) : Qt.rgba(0, 0, 0, 0.62)
    readonly property color line: darkMode
        ? Qt.rgba(1, 1, 1, 0.28) : Qt.rgba(0, 0, 0, 0.22)
    readonly property color glass: darkMode
        ? Qt.rgba(0.07, 0.07, 0.08, 0.96) : Qt.rgba(0.97, 0.97, 0.98, 0.97)
    readonly property color glassBorder: darkMode
        ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(0, 0, 0, 0.14)
    readonly property color inputBackground: darkMode
        ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(0, 0, 0, 0.05)
    readonly property color buttonBackground: darkMode
        ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.08)
    readonly property color hover: darkMode
        ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.06)
    readonly property color todayBackground: darkMode ? "#ffffff" : "#111111"
    readonly property color todayForeground: darkMode ? "#111111" : "#ffffff"
    readonly property color todayTint: darkMode
        ? Qt.rgba(1, 1, 1, 0.035) : Qt.rgba(0, 0, 0, 0.04)
    readonly property color error: darkMode ? "#f2a6a6" : "#b3261e"
    readonly property color destructive: darkMode ? "#a83b3b" : "#c0392b"
    readonly property color moonLit: darkMode ? "#f4f1e8" : "#2a2a2e"
    readonly property color moonDark: darkMode ? "#101014" : "#f4f1e8"
    readonly property color moonRing: darkMode
        ? Qt.rgba(0.96, 0.95, 0.91, 0.45) : Qt.rgba(0.08, 0.08, 0.10, 0.45)

    function shade(alpha) {
        return darkMode ? Qt.rgba(1, 1, 1, alpha) : Qt.rgba(0, 0, 0, alpha)
    }
}
