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
    PACKAGE / "contents" / "ui" / "AgendaTheme.qml",
    PACKAGE / "contents" / "ui" / "WeatherIcon.qml",
    PACKAGE / "contents" / "ui" / "SunEventIcon.qml",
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
    assert plugin["Version"] == "0.2.0"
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
    assert 'objectName: "clockText"' in source
    assert "Layout.alignment: Qt.AlignVCenter" in source
    assert "Format.customClock(root.now, root.clockFormat)" in source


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
    assert 'objectName: "offlineBadge"' in source


def test_dark_mode_setting_and_theme_wiring():
    main = (PACKAGE / "contents" / "ui" / "main.qml").read_text(encoding="utf-8")
    assert "property bool darkMode: Plasmoid.configuration.darkMode !== false" in main
    assert "AgendaTheme {" in main
    assert "darkMode: root.darkMode" in main

    settings = (PACKAGE / "contents" / "ui" / "SettingsOverlay.qml").read_text(
        encoding="utf-8"
    )
    assert "property bool darkMode" in settings
    assert 'objectName: "darkModeToggle"' in settings
    assert "darkModeToggled" in settings

    theme = (PACKAGE / "contents" / "ui" / "AgendaTheme.qml").read_text(
        encoding="utf-8"
    )
    assert "property bool darkMode" in theme
    assert "#ffffff" in theme and "#111111" in theme


def test_moon_merge_and_clock_setting_wiring():
    main = (PACKAGE / "contents" / "ui" / "main.qml").read_text(encoding="utf-8")
    assert "moonCalendarId" in main
    assert "moonCalendarAvailable" in main
    assert "replaceMoonEvents" in main
    assert "showMoonPhases" in main
    assert "mergeSameEvents" in main
    assert "clockFormat" in main
    assert "CalendarMath.displayEvents" in main
    assert "CalendarMath.moonPhasesForDisplay" in main
    assert "CalendarMath.moonDetails" in main
    assert "Format.customClock(root.now, root.clockFormat)" in main

    settings = (PACKAGE / "contents" / "ui" / "SettingsOverlay.qml").read_text(
        encoding="utf-8"
    )
    assert 'objectName: "replaceMoonEventsToggle"' in settings
    assert 'objectName: "showMoonPhasesToggle"' in settings
    assert 'objectName: "mergeSameEventsToggle"' in settings
    assert 'objectName: "clockFormatField"' in settings
    assert "enabled: root.moonCalendarAvailable" in settings


def test_header_text_uses_task_keeper_typography():
    source = (PACKAGE / "contents" / "ui" / "main.qml").read_text(encoding="utf-8")
    assert "font.pixelSize: Style.px(root.width, 20)" in source
    assert "font.bold: true" in source
    assert "font.weight: Font.DemiBold" not in source


def test_header_has_calendar_icon_beside_date():
    source = (PACKAGE / "contents" / "ui" / "main.qml").read_text(encoding="utf-8")
    assert 'objectName: "headerCalendarIcon"' in source
    assert 'source: "view-calendar"' in source
    assert "Format.header(root.now)" in source
    assert 'objectName: "clockText"' in source
    assert "Layout.alignment: Qt.AlignVCenter" in source


def test_clock_is_right_justified_before_header_actions():
    source = (PACKAGE / "contents" / "ui" / "main.qml").read_text(encoding="utf-8")
    assert 'objectName: "headerSpacer"' in source
    assert source.index('objectName: "headerSpacer"') < source.index('objectName: "clockText"')
    assert source.index('objectName: "clockText"') < source.index('objectName: "addEventButton"')


def test_header_buttons_mirror_task_keeper_style():
    source = (PACKAGE / "contents" / "ui" / "main.qml").read_text(encoding="utf-8")
    assert 'objectName: "syncButton"' in source
    assert 'source: "view-refresh"' in source
    assert 'source: "configure"' in source
    assert "root.isSyncing ? \"Syncing…\"" not in source
    assert "function refreshNow" in source
    assert "refreshWeather()" in source


def test_weather_setting_and_render_wiring():
    main = (PACKAGE / "contents" / "ui" / "main.qml").read_text(encoding="utf-8")
    assert "refreshWeather" in main
    assert "/api/weather" in main
    assert "weatherEnabled" in main
    assert "weatherProvider" in main
    assert "weatherLocation" in main
    assert "astronomyLocation" in main
    assert "weather: root.weatherDays" in main

    settings = (PACKAGE / "contents" / "ui" / "SettingsOverlay.qml").read_text(
        encoding="utf-8"
    )
    assert 'objectName: "weatherEnabledToggle"' in settings
    assert 'objectName: "weatherProviderCombo"' in settings
    assert 'objectName: "weatherLocationField"' in settings
    assert 'objectName: "astronomyLocationField"' in settings

    cell = (PACKAGE / "contents" / "ui" / "DayCell.qml").read_text(encoding="utf-8")
    assert 'objectName: "weatherBadge"' in cell
    assert 'objectName: "sunriseRow"' in cell
    assert 'objectName: "sunsetRow"' in cell


def test_main_qml_wires_detail_delete_and_day_list():
    source = (PACKAGE / "contents" / "ui" / "main.qml").read_text(encoding="utf-8")
    assert "EventDetailCard {" in source
    assert "DayEventsList {" in source
    assert "ConfirmDialog {" in source
    assert "openEventDetail" in source
    assert "CalendarMath.eventsForDay(root.displayEvents, date)" in source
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
    assert 'text: "+ Event"' in source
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


def test_release_versions_are_consistent():
    metadata = json.loads((PACKAGE / "metadata.json").read_text(encoding="utf-8"))
    assert metadata["KPlugin"]["Version"] == "0.2.0"
    assert 'version = "0.2.0"' in (ROOT / "pyproject.toml").read_text(
        encoding="utf-8"
    )
    assert '__version__ = "0.2.0"' in (
        ROOT / "backend" / "agenda" / "__init__.py"
    ).read_text(encoding="utf-8")
    settings = (PACKAGE / "contents" / "ui" / "SettingsOverlay.qml").read_text(
        encoding="utf-8"
    )
    assert "Agenda 0.2.0" in settings
    assert (ROOT / "CHANGELOG.md").is_file()


def test_config_contract():
    entries = _config_entries(PACKAGE / "contents" / "config" / "main.xml")
    assert entries["port"] == ("Int", "49153")
    assert entries["syncIntervalSeconds"] == ("Int", "900")
    assert entries["hiddenCalendarIds"] == ("StringList", "")
    assert entries["darkMode"] == ("Bool", "true")
    assert entries["replaceMoonEvents"] == ("Bool", "true")
    assert entries["showMoonPhases"] == ("Bool", "true")
    assert entries["mergeSameEvents"] == ("Bool", "false")
    assert entries["clockFormat"] == ("String", "yyyyMMdd HHmmss")
    assert entries["weatherEnabled"] == ("Bool", "false")
    assert entries["weatherProvider"] == ("String", "open-meteo")
    assert entries["weatherLocation"] == ("String", "")
    assert entries["astronomyLocation"] == ("String", "")

    config_qml = (PACKAGE / "contents" / "config" / "config.qml").read_text(encoding="utf-8")
    assert "ConfigModel" in config_qml
    assert "org.kde.plasma.configuration" in config_qml


def test_install_script_installs_venv_applet_and_service():
    text = (ROOT / "scripts" / "install.sh").read_text(encoding="utf-8")
    assert text.startswith("#!/usr/bin/env bash")
    assert "set -euo pipefail" in text
    assert "com.razwerkz.agenda" in text
    assert ".local/share/agenda" in text
    # Venv lives under the Agenda share dir.
    assert "${APP_SHARE_DIR}/venv" in text
    assert ".local/share/plasma/plasmoids" in text
    assert "kpackagetool6 -t Plasma/Applet -i" in text
    assert '"${REPO_DIR}/package"' in text
    assert "kpackagetool6 -t Plasma/Applet -u" in text
    assert "cp -a" in text
    assert "agenda-backend.service" in text
    assert ".config/systemd/user" in text
    assert "systemctl --user daemon-reload" in text
    assert "systemctl --user enable agenda-backend.service" in text
    assert "systemctl --user restart agenda-backend.service" in text
    assert "kbuildsycoca6 --noincremental" in text
    assert "sudo" not in text


def test_uninstall_script_removes_service_and_applet_and_supports_purge():
    text = (ROOT / "scripts" / "uninstall.sh").read_text(encoding="utf-8")
    assert text.startswith("#!/usr/bin/env bash")
    assert "set -euo pipefail" in text
    # Service is disabled and stopped, then the unit file is removed.
    assert "systemctl --user disable --now agenda-backend.service" in text
    assert "agenda-backend.service" in text
    assert "systemctl --user daemon-reload" in text
    # Plasmoid removal goes through kpackagetool6 with a plain rm fallback.
    assert "com.razwerkz.agenda" in text
    assert ".local/share/plasma/plasmoids" in text
    assert "kpackagetool6 -t Plasma/Applet -r" in text
    assert 'rm -rf "${PLASMOID_DEST}"' in text
    assert "kbuildsycoca6" in text
    # Data and config are left in place by default; --purge removes them.
    assert "PURGE=false" in text
    assert "--purge" in text
    assert ".local/share/agenda" in text
    assert ".config/agenda" in text
    assert "keyring" in text.lower()
    assert "secret-tool" not in text


def test_readme_documents_google_setup_placement_and_development():
    text = (ROOT / "README.md").read_text(encoding="utf-8")
    lower = text.lower()
    assert "Google Calendar" in text
    # Personal/Testing consent mode instruction.
    assert "personal" in lower
    assert "testing" in lower
    # OAuth client JSON destination.
    assert "~/.config/agenda/google_client_secret.json" in text
    # Install / uninstall commands and the service check.
    assert "./scripts/install.sh" in text
    assert "./scripts/uninstall.sh" in text
    assert "systemctl --user status agenda-backend.service" in text
    # Widget placement steps.
    assert "Enter Edit Mode" in text
    assert "Add or Manage Widgets" in text
    assert "upper-left" in lower
    assert "resize" in lower
    # Development test commands.
    assert ".venv/bin/pytest -q" in text
    assert "qmltestrunner" in text
    assert "qmllint" in text
    assert "plasmoidviewer -a package" in text
