# Agenda

Agenda (`com.razwerkz.agenda`) is a transparent, full-page Google Calendar
month view for the KDE Plasma 6 desktop. It fills the upper-left display as a
HUD directly over the wallpaper — no window chrome, no browser tab — showing
the current month with today's date and a live clock in the header, a small
moon-phase mark in every day cell, and color-coded events (color comes from
each calendar). All-day and multi-day events render as spanning bars like
Google Calendar; timed events render as compact chips, with `+N more` when a
day has more events than fit. Clicking an event opens a detail card with
Edit/Delete; delete always asks for confirmation, and recurring events ask
you to choose "This event", "This and following events", or "All events".

The widget is built for a 1440x900 display and stays usable down to 960x600.
It always shows the current month (no month navigation) and rolls over at
midnight. A small Python backend (`127.0.0.1:49153`, run as a systemd user
service) owns Google OAuth, Calendar API access, and the event cache; the QML
widget syncs on load, every 900 seconds, after every change, and whenever you
press **Refresh now** in the gear settings. Settings → Appearance switches
between the default dark HUD and a light HUD; calendar/event colors are
unchanged in both themes.

> **Screenshot note:** this repository contains design mockups (see
> `docs/superpowers/specs/2026-12-02-agenda-design.md`), but no live
> screenshot yet — the widget is best judged by placing it on the desktop.

## Requirements

- KDE Plasma 6
- Python 3.11+ (with `venv` support)
- KDE Kirigami Addons — provides the `DatePopup` and `TimePicker` controls
  (`org.kde.kirigamiaddons.dateandtime`) used by the event editor. Install your
  distribution's package (on Arch/CachyOS it is `kirigami-addons`).
- A systemd user session
- A Google account with Google Calendar

## Install

From a checkout of this repository:

```bash
git clone https://github.com/Razwerkz/Agenda.git
cd Agenda
./scripts/install.sh
```

The installer is idempotent and needs no elevated privileges. It creates the
backend venv at `~/.local/share/agenda/venv` and installs the project into
it, installs or upgrades the Plasma applet `com.razwerkz.agenda` (via
`kpackagetool6`, falling back to copying into
`~/.local/share/plasma/plasmoids/com.razwerkz.agenda`), installs
`agenda-backend.service` into `~/.config/systemd/user`, and enables it:

```bash
systemctl --user status agenda-backend.service
```

Then place the widget (see [Placing the widget](#placing-the-widget)) and
sign in via the gear in the widget header (see
[Google Cloud setup](#google-cloud-setup)).

## Uninstall

```bash
./scripts/uninstall.sh
```

This stops and disables the `agenda-backend` user service, removes the
service unit, and removes the Agenda plasmoid. By default your cached data
(`~/.local/share/agenda`) and configuration (`~/.config/agenda`) are left in
place. To remove those too — including the Python venv — pass `--purge`:

```bash
./scripts/uninstall.sh --purge
```

Note: your Google sign-in token is stored in the system keyring (service
`com.razwerkz.agenda`) and is not removed by the uninstall script. Delete
that entry from your keyring application manually if you want it gone.

## Display settings

Open the gear and use **Appearance** to customize the HUD:

- **Dark mode** switches between the default light-on-dark HUD and a
  black-on-light HUD. Calendar/event colors are unchanged.
- **Replace Phases of the Moon events with icons** hides the events from a
  calendar named `Phases of the Moon` and leaves the locally computed moon
  marks instead. This and the icon toggle are disabled when no such calendar
  is available.
- **Show moon phase icons on each day** controls the moon marks. When off,
  marks appear only on days covered by `Phases of the Moon` events. Hovering
  an icon shows its phase name and, when available, the exact event time.
- **Merge same-name events with identical times** shows duplicate events
  from multiple calendars as one event whose bar/chip is split evenly into
  the applicable calendar colors. Events must have the same title and exactly
  the same all-day range or timed start/end to merge.
- **Clock format** accepts Qt date/time tokens such as `yyyy`, `MM`, `dd`,
  `HH`, `mm`, `ss`, `ddd`, and `MMM`. The default is `yyyyMMdd HHmmss`.

## Weather

Settings → Appearance → Weather enables the Open-Meteo forecast (no API key).
Enter a weather location such as `Louisville, KY`; the sunrise/sunset location
can be left blank to reuse it. Each day cell shows a condition icon and the
high/low in °F when a forecast is available, with sunrise and sunset times in
the bottom corners. Hover the weather line or sun times for more details.

Open-Meteo's daily forecast is limited to roughly the next 16 days, so dates
beyond that horizon have no weather line. The provider selector is a drop-down
so future providers can be added without changing the layout.

## Google Cloud setup

Agenda signs in with a desktop OAuth client and requests the full Google
Calendar scope (`https://www.googleapis.com/auth/calendar`).

1. Create or select a project in the
   [Google Cloud Console](https://console.cloud.google.com/).
2. Enable the **Google Calendar API** for that project (APIs & Services →
   Library → Google Calendar API → Enable).
3. Configure the OAuth consent screen: choose the **External** audience for
   personal use, add **yourself as a test user**, and keep the app in this
   Personal/Testing mode — it is meant for your own account only, not for
   publishing to other users. (While an External app is still in Testing,
   Google can expire its refresh token after seven days; if sign-in stops
   working, sign in again via the gear.)
4. Create credentials: APIs & Services → Credentials → Create Credentials →
   OAuth client ID, with application type **Desktop app**.
5. Download the client JSON and save it as
   `~/.config/agenda/google_client_secret.json` with owner-only permissions:

   ```bash
   mkdir -p ~/.config/agenda
   cp ~/Downloads/client_secret_*.json ~/.config/agenda/google_client_secret.json
   chmod 600 ~/.config/agenda/google_client_secret.json
   ```

   Alternatively, paste the JSON into the field in the widget's gear
   settings; the backend saves it to the same path with mode `0600`.
6. Open the gear in the widget header, click **Sign in with Google**, and
   approve Calendar access in the browser window that opens.

Because the app is unpublished/personal, Google shows a **"Google hasn't
verified this app"** warning during sign-in. That is expected for an app you
created yourself in your own project — choose **Advanced** and continue to
Agenda. Only do this for a project you created; never approve that warning
for an app someone else handed you.

### Reusing Task Keeper's client JSON

If you already use Task Keeper, you can reuse its OAuth client instead of
creating a new one: copy its client JSON to the Agenda path and sign in
again via Agenda's gear:

```bash
mkdir -p ~/.config/agenda
cp ~/.config/task-keeper/google_client_secret.json ~/.config/agenda/google_client_secret.json
chmod 600 ~/.config/agenda/google_client_secret.json
```

Before doing that, confirm in Task Keeper's Google Cloud project that the
**Google Calendar API is enabled** and that the **calendar scope** is granted
when you sign in — a client created only for Google Tasks will not work for
Calendar until the Calendar API is enabled in that project. If it is not,
enable it there (step 2 above) or create a separate Desktop client for
Agenda. Reusing the client JSON does not reuse the sign-in itself: Agenda
keeps its own token in the keyring under `com.razwerkz.agenda`.

## Placing the widget

1. Right-click the desktop and choose **Enter Edit Mode**.
2. Choose **Add or Manage Widgets** and add **Agenda**.
3. Drag it to the **upper-left display** and resize it to fill that display
   (the 1440x900 target size; it remains usable down to 960x600).
4. Open the gear in the widget header and sign in with Google Calendar as
   described above.

## Development and tests

Create a development venv and install the project with its dev extra:

```bash
python3 -m venv .venv
.venv/bin/pip install -e ".[dev]"
```

Run the test suite (backend, QML runtime, package, and systemd checks; no
network or Google account is needed — Google calls are mocked):

```bash
.venv/bin/pytest -q
QML_XHR_ALLOW_FILE_READ=1 /usr/lib/qt6/bin/qmltestrunner -platform offscreen -input tests/qml/tst_agenda.qml
/usr/lib/qt6/bin/qmllint package/contents/ui/*.qml package/contents/config/config.qml
plasmoidviewer -a package
```

`qmllint` may print warnings; treat any errors as failures. The QML runner is
usually `/usr/lib/qt6/bin/qmltestrunner`; use `qmltestrunner` from `PATH` on
distributions that install it there. For the preview command, install the
`plasma-sdk` package if `plasmoidviewer` is not available.

## Troubleshooting

- **Backend not running / widget shows Offline:** check the service and its
  logs, then restart it:

  ```bash
  systemctl --user status agenda-backend.service
  journalctl --user -u agenda-backend.service -n 100 --no-pager
  systemctl --user restart agenda-backend.service
  ```

- **Port already in use:** the backend binds only to `127.0.0.1:49153`
  (Task Keeper uses 49152). Confirm nothing else owns that port and that the
  backend answers:

  ```bash
  curl http://127.0.0.1:49153/api/health
  ```

- **Offline behavior:** if the backend is stopped, the network is down, or
  Google returns an error, the widget keeps showing the cached events from
  `~/.local/share/agenda/cache.json` and shows an Offline badge. Failed syncs
  never erase the cache; the badge clears on the next successful sync.
- **Sign-out:** signing out from the gear settings clears the keyring token
  **and the cache**, so previously shown events disappear (the grid, dates,
  and moon phases still render). Signing in as a different account also
  clears the old cache. To start over completely, sign out, then run
  `./scripts/uninstall.sh --purge` and reinstall.

## Known limitations

- **Tail exceptions on "this and following" are not migrated:** that scope
  truncates the master series and creates a new tail series. Modified or
  cancelled occurrences that already existed after the split point are not
  carried over to the new series in v1, so a cancelled tail occurrence may
  reappear.
- **No true compositor backdrop blur:** popups use a near-opaque glass fill
  instead of real backdrop blur, which a Plasma applet overlay cannot rely on.
- **Full Calendar scope:** sign-in requests the complete
  `https://www.googleapis.com/auth/calendar` scope, in a Personal/Testing
  consent setup (see above).
- **One account:** a single Google account per install.
- **900 s polling:** the widget syncs on load, every 900 seconds, after
  every mutation, and on **Refresh now** — there is no push, and nothing
  polls while the widget is not running.
- **No Tasks, day/week views, search, or drag:** Agenda is a month view only
  — no Google Tasks/Keep integration, no day, week, or agenda views (and no
  manual month navigation), no search, and no drag-to-move or drag-to-resize
  events.
