import json
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PACKAGE = ROOT / "package"

REQUIRED_FILES = [
    PACKAGE / "metadata.json",
    PACKAGE / "contents" / "config" / "main.xml",
    PACKAGE / "contents" / "config" / "config.qml",
    PACKAGE / "contents" / "ui" / "main.qml",
    PACKAGE / "contents" / "ui" / "ApiClient.qml",
    PACKAGE / "contents" / "ui" / "Style.js",
    PACKAGE / "contents" / "ui" / "Format.js",
    PACKAGE / "contents" / "ui" / "CalendarMath.js",
    PACKAGE / "contents" / "ui" / "MonthGrid.qml",
    PACKAGE / "contents" / "ui" / "WeekRow.qml",
    PACKAGE / "contents" / "ui" / "DayCell.qml",
    PACKAGE / "contents" / "ui" / "MoonIcon.qml",
    PACKAGE / "contents" / "ui" / "SettingsOverlay.qml",
    PACKAGE / "contents" / "ui" / "SessionEpoch.qml",
    PACKAGE / "contents" / "ui" / "EventDetailCard.qml",
    PACKAGE / "contents" / "ui" / "ConfirmDialog.qml",
    PACKAGE / "contents" / "ui" / "DayEventsList.qml",
    PACKAGE / "contents" / "ui" / "EventEditor.qml",
    PACKAGE / "contents" / "ui" / "RecurrenceEditor.qml",
]


def test_required_package_files_exist():
    missing = [str(path.relative_to(ROOT)) for path in REQUIRED_FILES if not path.is_file()]
    assert missing == []


def test_metadata_contract():
    metadata = json.loads((PACKAGE / "metadata.json").read_text(encoding="utf-8"))
    plugin = metadata["KPlugin"]
    assert plugin["Id"] == "com.razwerkz.agenda"
    assert plugin["Name"] == "Agenda"
    assert plugin["Category"] == "Office"
    assert plugin["Icon"] == "view-calendar"
    assert plugin["License"] == "MIT"
    assert plugin["Version"] == "0.1.0"
    assert "Google Calendar" in plugin["Description"]
    assert "month" in plugin["Description"].lower()
    assert metadata["X-Plasma-API-Minimum-Version"] == "6.0"
    assert metadata["KPackageStructure"] == "Plasma/Applet"


def test_main_qml_uses_transparent_plasmoid_shell():
    source = (PACKAGE / "contents" / "ui" / "main.qml").read_text(encoding="utf-8")
    assert "PlasmoidItem {" in source
    assert "Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground" in source
    assert "preferredRepresentation: fullRepresentation" in source
    assert "fullRepresentation: Item {" in source
    assert "Layout.minimumWidth: 960" in source
    assert "Layout.minimumHeight: 600" in source
    assert "Layout.preferredWidth: 1440" in source
    assert "Layout.preferredHeight: 900" in source
    assert "Format.header(root.now)" in source
    assert "Format.clock(root.now)" in source


def test_main_qml_auth_wiring_survives_sign_out():
    source = (PACKAGE / "contents" / "ui" / "main.qml").read_text(encoding="utf-8")
    # Stale state/sync callbacks are ignored after a session change.
    assert "SessionEpoch {" in source
    assert "sessionEpoch.begin()" in source
    assert "sessionEpoch.isCurrent(epoch)" in source
    # Login has a busy state for the long browser flow.
    assert "property bool authBusy" in source
    assert "root.isSyncing || root.authBusy" in source
    assert "320000" in source
    # The first sync only runs once loadState confirms authentication, and
    # the timer falls back to state reloads while signed out.
    assert "if (root.authenticated)" in source
    assert "root.loadState()" in source
    assert "root.sync()" in source
    assert "/api/auth/logout" in source


def test_main_qml_wires_detail_delete_and_day_list():
    source = (PACKAGE / "contents" / "ui" / "main.qml").read_text(encoding="utf-8")
    assert "EventDetailCard {" in source
    assert "DayEventsList {" in source
    assert "ConfirmDialog {" in source
    assert "openEventDetail" in source
    assert "CalendarMath.eventsForDay(root.visibleEvents, date)" in source
    assert "CalendarMath.needsScopePrompt" in source
    assert "/api/events/" in source
    assert "encodeURIComponent(calendarId)" in source
    assert "encodeURIComponent(eventId)" in source
    assert "onSignOutRequested: root.signOutConfirmOpen = true" in source

    dialog = (PACKAGE / "contents" / "ui" / "ConfirmDialog.qml").read_text(
        encoding="utf-8"
    )
    assert "This and following events" in dialog
    assert "All events" in dialog
    assert "scopeChoices" in dialog


def test_main_qml_wires_event_editor_save_flows():
    source = (PACKAGE / "contents" / "ui" / "main.qml").read_text(encoding="utf-8")
    assert "EventEditor {" in source
    assert '"POST", "/api/events"' in source
    assert '"PATCH"' in source
    assert '"/api/events/"' in source
    assert "encodeURIComponent(calendarId)" in source
    assert "encodeURIComponent(eventId)" in source
    assert "targetCalendarId" in source
    assert "openAddEditor" in source
    assert "openEditEditor" in source
    assert "saveEvent" in source
    assert "savePayload" in source
    assert "Save repeating event?" in source
    assert "addEventButton" in source
    assert "canAddEvent" in source
    assert "writableCalendars" in source


def _config_entries(path: Path) -> dict[str, tuple[str, str]]:
    root = ET.parse(path).getroot()
    entries: dict[str, tuple[str, str]] = {}
    for entry in root.iter():
        if not entry.tag.endswith("entry"):
            continue
        default = next(
            (child for child in entry if child.tag.endswith("default")),
            None,
        )
        entries[entry.attrib["name"]] = (
            entry.attrib.get("type", ""),
            (default.text or "") if default is not None else "",
        )
    return entries


def test_config_contract():
    entries = _config_entries(PACKAGE / "contents" / "config" / "main.xml")
    assert entries["port"] == ("Int", "49153")
    assert entries["syncIntervalSeconds"] == ("Int", "900")
    assert entries["hiddenCalendarIds"] == ("StringList", "")

    config_qml = (PACKAGE / "contents" / "config" / "config.qml").read_text(encoding="utf-8")
    assert "ConfigModel" in config_qml
    assert "org.kde.plasma.configuration" in config_qml
