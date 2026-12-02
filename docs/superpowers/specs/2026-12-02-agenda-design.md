# Agenda — Desktop Month Calendar

**Date:** 2026-12-02
**Status:** Draft for approval
**Project:** `/home/razwerkz/Projects/Agenda`

## Intent

Agenda is a KDE Plasma 6 desktop widget that fills the upper-left display with a
full-page month calendar backed by Google Calendar. It is the sibling of Task
Keeper: transparent, always on the desktop, no browser tab, no window chrome.

The calendar is for glancing at the month and for light event work: read an
event, add one, edit one, delete one. It is not a full Google Calendar client.

The visual direction is the transparent HUD selected from the mockups: white
type and hairline rules directly over the SIGMA wallpaper, with colored event
chips and a small moon-phase mark in each date cell.

## What success looks like

- Opening the desktop shows the current month at a glance: today is obvious,
  events are color-coded, all-day and multi-day events read like Google
  Calendar, and busy days expose the rest through `+N more`.
- The header reads `Wednesday - December 02, 2026` and a live
  `20261202 025120` clock ticks underneath.
- Each day carries a small moon-phase icon; moon phases never occupy event
  slots.
- Clicking an event opens a floating card with its details and Edit/Delete
  actions. Deleting always asks for confirmation.
- Adding an event is one click on the header button; the editor supports
  Google Calendar's repeat rules, including custom recurrence.
- Individual calendars can be switched off in the widget settings without
  leaving the desktop.
- The widget survives a backend restart, a network outage, and a Plasma
  restart without losing its place.

## Non-goals

- No manual month navigation. The grid always shows the current month and
  rolls over at midnight.
- No day, week, or agenda views.
- No Tasks, Keep, Reminders, or other Google products.
- No multiple Google accounts.
- No notifications, attendees/invitations, attachments, conferencing, maps,
  or event reminders UI.
- No per-event color picker. Color comes from the event's calendar.
- No drag-to-move, drag-to-resize, or drag-to-create.
- No event creation by clicking an empty day cell. The Add Event button is the
  only entry point.
- No theme switch. The widget is white-on-wallpaper; the selected wallpaper is
  dark.
- No always-on-top window. This is a desktop widget, not an application.
- No search.

## Decisions from the conversation

| Area | Decision |
|---|---|
| Layout | Full-page month grid with dimmed adjacent-month days for week completion |
| Header | `dddd - MMMM DD, YYYY` with a single space after the dash; today's date |
| Subtitle | Live `YYYYMMdd HHmmSS` clock, updated every second |
| Today | Highlighted with a filled light circle behind the date number |
| Events | All events visible, color-coded by calendar; per-calendar toggles in widget settings |
| Moon phases | Icons in the corner of every date cell, not events |
| All-day / multi-day / overflow | Mirror Google Calendar's month-view behavior |
| Event click | Floating detail card anchored to the event |
| Delete | Always requires confirmation |
| Add | Dedicated header button opens the event editor |
| Recurring events | Edit/delete asks this event / this and following / all events, like Google Calendar |
| Recurrence rules | Editable, including creating/changing repeat rules |
| Surface | Transparent HUD (mockup A) over the wallpaper |
| Month navigation | None; current month only |

## Builder calls

These are choices the builder is making, not choices the user explicitly made.
They are recorded here so they can be challenged during review.

- **Architecture:** Mirror Task Keeper: a Plasma 6 applet in `package/` plus a
  local Python JSON backend in `backend/agenda/`, managed by a systemd user
  service. Agenda is independent of Task Keeper; it does not share a backend or
  a token.
- **Port:** `127.0.0.1:49153` (Task Keeper owns 49152).
- **Account:** one Google account, authorized with the full
  `https://www.googleapis.com/auth/calendar` scope. This covers calendar-list
  colors and event CRUD without scope-combination surprises. It is a personal,
  local app; the consent screen stays in Personal mode like Task Keeper's.
- **Week start:** Sunday, matching the en-US locale shown in the mockups.
- **Time format:** 24-hour times for both the header clock and event times, to
  match the specified `HHmmSS` header.
- **Moon icons:** eight standard phases, computed locally from the date; no
  API, no per-day event.
- **Event colors:** calendar `backgroundColor`; per-event Google color
  overrides are ignored so the color coding stays tied to the calendar.
- **Calendar visibility:** all calendars visible by default; the widget stores
  a hidden-calendar ID list so newly added calendars appear automatically.
- **Cell density:** at the 1440x900 target, show up to three timed events per
  cell, then `+N more`. The count adapts if the widget is resized.
- **Grid rows:** five or six weeks depending on the month, stretched to fill
  the available height. No fixed sixth row.
- **Popups:** floating cards and the settings panel use a near-opaque dark
  glass fill with a light border and shadow. True compositor backdrop blur is
  not relied on; it is not reliably available to a Plasma applet overlay.
- **Read-only calendars:** visible and toggleable, but their events cannot be
  edited or deleted and cannot be chosen as the target for a new event.
- **Declined events:** hidden, matching Google Calendar's default.
- **Polling:** refresh every 15 minutes (900 seconds) and after every mutation.
  No push notifications. `Refresh now` in settings forces an immediate sync.
- **Project setup:** use the existing public repository
  `https://github.com/Razwerkz/Agenda` as `origin`. Initialize/push this
  directory with `package/`, `backend/`, `systemd/`, `scripts/`, `tests/`,
  `docs/`, and a README, following Task Keeper's conventions.

## Architecture

```
Plasma 6 applet (QML)
  main.qml
  ApiClient.qml
  MonthGrid.qml / WeekRow.qml / DayCell.qml
  EventBar.qml / EventChip.qml
  EventDetailCard.qml
  EventEditor.qml / RecurrenceEditor.qml
  SettingsOverlay.qml / ConfirmDialog.qml
  MoonIcon.qml
        |
        | HTTP JSON on 127.0.0.1:49153
        v
Python backend (agenda)
  server.py          localhost HTTP server + on-demand sync
  calendar_service.py Google Calendar API + OAuth
  recurrence.py      RRULE parse/serialize/split helpers
  moon.py            local phase calculation
  storage.py         keyring credentials + atomic JSON cache
        |
        v
Google Calendar API v3
```

The backend is the only component that talks to Google. The QML widget never
sees OAuth tokens or client secrets. The backend serves cached state instantly;
the widget requests a sync on startup, every 15 minutes, after every mutation,
and when the user presses Refresh now. The backend serializes syncs and never
holds a lock across network I/O.

### Layout ownership

The backend returns normalized events plus the grid range. QML owns all view
layout: week segmentation, all-day/multi-day lane assignment, timed-chip
counts, and overflow. The API never needs to know the widget's pixel size, and
overflow is recomputed whenever the widget is resized. Backend tests cover
event normalization and range calculation; QML tests cover segmentation, lane
assignment, and overflow counts.

## Repository layout

```
Agenda/
  package/
    metadata.json                 com.razwerkz.agenda
    contents/
      config/main.xml             port, sync interval, hidden calendar IDs
      config/config.qml
      ui/main.qml
      ui/...                      components listed above
  backend/agenda/
    __init__.py
    server.py
    calendar_service.py
    recurrence.py
    moon.py
    storage.py
  systemd/agenda-backend.service
  scripts/install.sh
  scripts/uninstall.sh
  tests/
    test_server.py
    test_calendar_service.py
    test_recurrence.py
    test_moon.py
    test_storage.py
    test_plasmoid_package.py
    test_qml_runtime.py
    qml/tst_agenda.qml
  docs/superpowers/specs/2026-12-02-agenda-design.md
  pyproject.toml
  README.md
  .gitignore
```

## UI specification

### Canvas

- Transparent, no background panel. The wallpaper shows through.
- Target size: 1440x900 (the upper-left display). The widget is resizable; the
  layout scales with width and height and remains usable down to roughly
  960x600.
- Outer padding: about 32 px at target size.
- Fonts: system UI for prose and numbers; a monospace face for the clock.
- Text: white. Muted text is white at roughly 48% opacity. Hairlines are white
  at roughly 10–12% opacity.
- No scrollbars on the month grid. The grid always fits the page.

### Header

- Left:
  - Date line: today's date in `dddd - MMMM DD, YYYY`, for example
    `Wednesday - December 02, 2026`. Single space after the dash.
  - Clock line underneath: local time in `YYYYMMdd HHmmSS`, for example
    `20261202 025120`. Updates every second.
- Right:
  - `Add event` pill with a plus icon.
  - Gear icon for settings.
- The header date changes at midnight. The grid and events roll over with it.
- No month title and no navigation arrows.

### Weekday row and grid

- Seven columns, Sunday through Saturday. Uppercase three-letter labels,
  letter-spaced, muted.
- Five or six week rows depending on the month; rows share the remaining
  height equally.
- Every row is complete: leading and trailing days from adjacent months are
  present and dimmed (number at roughly 34% opacity, events at roughly 42%).
- Each cell has:
  - Date number top-left. Today gets a filled white circle with dark text.
  - Moon icon top-right, about 12–14 px at target size, roughly 55% opacity.
  - All-day and multi-day event bars at the top, spanning across cells.
  - Timed events stacked below, sorted by start time.
  - `+N more` at the bottom when events exceed the visible count.
- Today's cell also gets a very subtle white tint.
- Hairline separators between rows and columns.

### Event rendering

- **All-day events** render as colored bars at the top of the week.
- **Multi-day events** render as one continuous bar across the days they cover
  within a week, split at week boundaries exactly like Google Calendar.
- **Timed events within one day** render as compact chips: muted start time,
  then title. A colored left border and a translucent calendar-color tint.
- **Timed events that cross midnight** render as spanning bars, like Google
  Calendar.
- Bar height and chip height scale with the widget. At 1440x900, a bar is
  about 18 px and a chip about 16–18 px.
- Maximum three timed chips per cell at target size; the rest are represented
  by `+N more`.
- **Vertical budget:** each week row divides its event area into lanes. At the
  1440x900 target, two lanes are reserved for all-day/multi-day bars and three
  for timed chips. If a week has more bars than lanes, the extra bars are not
  drawn and each day they cover counts them as hidden. Timed chips use the
  remaining lanes. `+N more` counts every hidden event for that day — bars and
  chips together — and opens the full day list. On shorter cells the budget
  shrinks to a minimum of one bar lane and one chip lane; the layout never
  clips an event without counting it.
- Clicking a chip or a bar opens the event detail card.
- Clicking `+N more` opens a floating day list containing every event for that
  day; each row in that list opens the event detail card.
- Declined events are not shown. Cancelled events are not shown.
- Events on read-only calendars render normally but their detail card hides
  Edit/Delete and shows a small "Read-only" note.

### Event detail card

- Opens anchored near the clicked chip/bar; clamps inside the widget and flips
  above/below as needed.
- Dark glass surface: near-black, near-opaque fill (no compositor backdrop
  blur), 1 px light border, rounded corners, soft shadow.
- Contents:
  - Calendar color dot and event title.
  - Calendar name.
  - Date and time range. All-day events say `All day`.
  - Recurrence summary when the event repeats.
  - Location when present.
  - Description when present; scrolls if long.
  - `Edit` and `Delete` actions; `Delete` is visually destructive.
  - Close `X`.
- Escape or clicking outside closes the card.
- Read-only calendars: no Edit/Delete; show `Read-only`.

### Event editor

- Opens from `Add event` or from the detail card's `Edit`.
- A centered dark glass modal with a scrim behind it to focus attention while
  the widget is in use.
- Fields:
  - **Title** — required, single line.
  - **Calendar** — dropdown of writable calendars. Moving an event to another
    calendar uses Google Calendar's move operation.
  - **All day** — toggle. On: date-only start/end. Off: date + time start/end.
  - **Start / End** — date and time controls. End must be after start. For
    all-day events the UI shows an inclusive end date; it is converted to
    Google's exclusive end date on save.
  - **Location** — single line.
  - **Description** — multi-line.
  - **Repeat** — dropdown: Does not repeat, Daily, Weekly, Every weekday,
    Monthly, Yearly, Custom.
  - **Custom recurrence** — every N days/weeks/months/years; for weekly, the
    days of the week; ends never / on a date / after N occurrences. This
    mirrors Google Calendar's custom repeat panel.
  - **Save / Cancel**.
- Validation is inline: missing title, end before start, invalid custom repeat.
- For a new event, defaults: today's date, next half-hour, one hour duration,
  first writable visible calendar, all-day off.
- For an existing recurring event, pressing Save opens the scope prompt
  described below. For a non-recurring event, Save applies immediately.
- Recurrence rules are stored as RRULE strings and round-trip through the
  backend.

### Recurrence scope prompt

Mirrors Google Calendar when an edit or delete affects a repeating event:

- **This event** — only the clicked occurrence.
- **This and following events** — the clicked occurrence and all later ones.
- **All events** — the whole series.

The prompt appears:
- after Save in the editor, when the event is recurring;
- before the delete confirmation completes, when the event is recurring.

Default selection is **This event**. The prompt explains the scope in one line
under each choice.

### Delete confirmation

- Always shown, for single and recurring events.
- Non-recurring: `Delete "<title>"?` with Cancel and a destructive Delete.
- Recurring: the same confirmation plus the three scope choices.
- Delete is not optimistic. The card shows a busy state until Google confirms,
  then the calendar refreshes. On failure, the event stays and an error is
  shown.

### Settings overlay

Dark glass panel opened by the gear.

- **Account**
  - Signed out: OAuth client JSON paste field (and a hint that the client can
    be saved as `~/.config/agenda/google_client_secret.json`), `Sign in with
    Google` button, and current status.
  - Signed in: account label (primary calendar name/ID), `Refresh now`, and
    `Sign out` with confirmation.
  - OAuth opens the browser through the backend's installed-app flow.
- **Calendars**
  - Every calendar returned by Google, with its color dot and name.
  - Checkbox per calendar; checked means visible. Changes apply immediately
    and persist in the applet configuration.
  - Read-only calendars carry a small lock icon but can still be toggled.
- **About**
  - Widget name, version, and a short line about the backend.
- Close button.

### Empty, loading, and error states

- No auth: the grid still renders dates and moon phases. A muted line in the
  header or a small prompt says `Connect Google Calendar in settings`.
- Loading: a subtle `Syncing…` label near the clock; the grid is never blocked.
- Offline/backend down: cached events remain visible; a small `Offline` badge
  appears near the settings gear. The next successful sync clears it.
- Auth expired: cached events remain; settings shows `Reconnect needed`.
- Backend errors are non-destructive and never clear the cache.

## Moon phases

- Computed locally in the backend or QML from the date; no network call.
- Use a standard synodic-month calculation with a known new-moon epoch, then
  map the phase age to eight icons: new, waxing crescent, first quarter,
  waxing gibbous, full, waning gibbous, last quarter, waning crescent.
- Every date cell gets an icon, including adjacent-month days.
- Icon: a light disc with a dark cutout; eight vector variants; roughly 55%
  opacity so it reads as a corner mark, not an event.
- The phase is a property of the calendar date, not of the event list.

## Google Calendar integration

### OAuth

- Desktop OAuth client, Personal consent screen, same pattern as Task Keeper.
- Client JSON: `~/.config/agenda/google_client_secret.json`, mode 0600. A
  pasted client is saved there atomically.
- The user may copy Task Keeper's existing client JSON if the Google Cloud
  project has the Calendar API enabled and the Calendar scope added; otherwise
  they create a new Desktop client. README explains both.
- Token JSON: system keyring, service `com.razwerkz.agenda`, key
  `google_calendar_token_json`.
- Scope: `https://www.googleapis.com/auth/calendar`.
- Sign-out clears the keyring token. Cached events may remain but are shown as
  signed out until a new login.
- If the session bus is not exported when the service starts, derive
  `DBUS_SESSION_BUS_ADDRESS` from `XDG_RUNTIME_DIR` and retry the keyring,
  mirroring Task Keeper.

### Calendar list

- `calendarList.list` on every sync.
- Store id, summary, backgroundColor, foregroundColor, accessRole, selected,
  primary.
- Widget visibility is local; Google's `selected` is only used to seed the
  first-run default if desired. Because the widget stores a hidden list, all
  calendars are visible by default and newly added calendars appear.
- `accessRole` of `reader` or `freeBusyReader` means read-only.

### Event fetch

- For the visible grid range: first day of the week containing the 1st through
  the last day of the week containing the last day of the month (5 or 6 weeks).
- `events.list` per visible or all calendars, with:
  - `timeMin` = grid start (inclusive),
  - `timeMax` = grid end (exclusive),
  - `singleEvents=true`,
  - `orderBy=startTime`,
  - `showDeleted=false`,
  - pagination via `nextPageToken`.
- The API returns events overlapping the range, which covers multi-day events
  that begin before the grid.
- Normalize into the cache model:
  - `id`, `calendarId`, `summary`, `description`, `location`,
  - `start` / `end` as date or dateTime + timeZone,
  - `allDay` derived from date-only start,
  - `recurringEventId`, `originalStartTime`, `recurrence` (RRULE array),
  - `readOnly` from the calendar access role,
  - `color` from the calendar (not per-event).
- Hide events with `status == cancelled` or `responseStatus == declined`.
- Keep timed events in local time; all-day events are date-only and never
  shifted by timezone conversion.
- **Recurring masters:** instances returned by `singleEvents=true` do not carry
  the series RRULE. During sync, collect the unique `recurringEventId` values
  and fetch each master once with `events.get`. Cache the master's recurrence,
  summary, description, location, and reminders keyed by calendar and event ID,
  and attach the rule to every instance of that series. If a master fetch
  fails, instances still render with a generic `Repeats` summary; the editor
  fetches the master on demand before opening. This keeps the detail card and
  repeat editor correct offline after the first successful sync.

### Create

- `events.insert` with summary, start/end, location, description, recurrence,
  and calendar ID.
- All-day: date-only start and exclusive end date.
- Timed: dateTime with the local timezone offset.
- Recurrence: RRULE array generated from the editor.

### Update

The editor opens on one occurrence. The edited fields are anchored to that
occurrence. The scope decides how they are applied.

- **This event only:** patch the occurrence (instance ID). For a recurring
  instance, preserve `recurringEventId` and `originalStartTime`; Google records
  the exception. If the edit adds or changes a repeat rule, detach the
  occurrence:
  - a new "does not repeat" rule creates a standalone event at the occurrence
    and adds an EXDATE to the master;
  - a new repeating rule creates a new series starting at the occurrence and
    adds an EXDATE to the master.
  If the calendar changed, create the detached event in the target calendar and
  add the EXDATE to the master. A non-recurring event is moved with
  `events.move`.
- **All events:** patch the master event. Apply the edited time-of-day and
  duration to the master; keep the master's original start date and RRULE
  unless the user changed the repeat rule. If the repeat rule changed, replace
  the master RRULE. If the calendar changed, move the master with
  `events.move`. A non-recurring event is a normal patch.
- **This and following events:** split the series:
  1. Fetch the master.
  2. If the occurrence is the first instance, treat the operation as All
     events.
  3. Set the master's RRULE `UNTIL` to just before the occurrence start (or
     reduce `COUNT`). If no recurrence remains, the master becomes a single
     event.
  4. Create a new event starting at the edited occurrence with the edited
     fields. Preserve summary, description, location, and reminders from the
     master unless edited.
  5. If the date changed, re-anchor the remaining rule: weekly gets the new
     BYDAY, monthly the new BYMONTHDAY, yearly the new month/day. If only the
     time changed, keep the existing rule.
  6. If the calendar changed, create the new tail in the target calendar.
  7. Refresh.

A series-level edit that changes the repeat rule replaces the rule rather than
merging it. Complex rule parts the editor does not expose are preserved only
when the repeat rule itself is left untouched.

### Delete

- **This event only:** delete the occurrence by instance ID; Google records an
  exception.
- **All events:** delete the master.
- **This and following events:** set the master's RRULE `UNTIL` to just before
  the occurrence; if the occurrence is the first instance, delete the master.
- Deleting a single non-recurring event is a normal `events.delete`.

### Recurrence rules

- Support Google Calendar's common RRULE patterns:
  - `FREQ=DAILY`, `FREQ=WEEKLY`, `FREQ=MONTHLY`, `FREQ=YEARLY`
  - `INTERVAL=n`
  - `BYDAY=MO,TU,...` for weekly
  - `COUNT=n` or `UNTIL=...` for end conditions
  - `BYMONTHDAY` for monthly by date
- Editor presets:
  - Does not repeat → no RRULE.
  - Daily → `FREQ=DAILY`.
  - Weekly → `FREQ=WEEKLY;BYDAY=<event weekday>`.
  - Every weekday → `FREQ=WEEKLY;BYDAY=MO,TU,WE,TH,FR`.
  - Monthly → `FREQ=MONTHLY;BYMONTHDAY=<day>`.
  - Yearly → `FREQ=YEARLY`.
  - Custom → interval + frequency + optional weekly BYDAY + end condition.
- Preserve any parts of an existing rule the editor does not expose (for
  example, complex `BYSETPOS` rules) when the user only changes the title or
  time. If the user changes the repeat rule, replace it with the new rule.
- Generate a short human-readable summary for the detail card for common
  patterns; fall back to `Repeats` for rules the summarizer does not know.

## Backend HTTP API

All responses are JSON. Bind to `127.0.0.1` only.

| Method | Path | Purpose |
|---|---|---|
| GET | `/api/health` | Liveness and backend version |
| GET | `/api/state` | Calendars, events, range, auth, last sync, last error |
| POST | `/api/sync` | Force a refresh and return state |
| POST | `/api/auth/login` | Body may include `client_config`; starts OAuth in browser |
| POST | `/api/auth/logout` | Clear the keyring token |
| POST | `/api/events` | Create an event |
| PATCH | `/api/events/{calendar_id}/{event_id}` | Update an event with a scope; may include a target calendar |
| DELETE | `/api/events/{calendar_id}/{event_id}` | Delete an event with a scope |

Request/response shapes:

- Create/update body: `{ "event": { ...fields... }, "scope": "single" | "following" | "all", "targetCalendarId": "..." }`.
- Delete query/body: `scope`.
- Errors: HTTP 4xx/5xx with `{ "error": "human-readable message", "detail": "..." }`.
- Long OAuth login: the QML client uses a longer timeout than the normal 15 s.

The backend serializes syncs with a lock and never holds a lock across network
I/O. Cache reads stay fast while a sync is in progress.

## Storage

- Cache: `~/.local/share/agenda/cache.json`, atomic writes via temp file +
  `os.replace`, mode 0600.
- Cache contents: calendars, normalized events, grid range, last sync,
  last error, account label.
- Load the cache at startup and serve it immediately.
- Keyring: token JSON as above.
- Client secret: `~/.config/agenda/google_client_secret.json`.
- No secrets in logs, cache, or QML configuration.

## Configuration

Plasma applet config (`package/contents/config/main.xml`):

- `port` (Int, default 49153)
- `syncIntervalSeconds` (Int, default 900)
- `hiddenCalendarIds` (StringList, default empty)
- `backendUrl`? No — port is enough.
- No theme or layout settings.

Backend CLI: `--host 127.0.0.1 --port 49153`, optional `--once` for tests.

## Installation

`scripts/install.sh` mirrors Task Keeper:

1. Create `~/.local/share/agenda/venv`, install the project.
2. Install the Plasma applet with `kpackagetool6` (fallback to copying into
   `~/.local/share/plasma/plasmoids/com.razwerkz.agenda`).
3. Install and enable `agenda-backend.service` under
   `~/.config/systemd/user`.
4. Run `kbuildsycoca6` when available.
5. Print the next steps: add the Agenda widget, drag it to the upper-left
   display, resize to fill, open the gear, connect Google Calendar.

`scripts/uninstall.sh` stops/removes the service and applet; data and config
remain unless explicitly removed.

README covers:

- What Agenda is and what it looks like.
- Install/uninstall.
- Google Cloud setup: enable Calendar API, Desktop OAuth client, Personal
  consent screen, save JSON, sign in.
- Reusing Task Keeper's client JSON.
- Placement on the upper-left display.
- Development and tests.
- Known limitations.

## Testing

Backend (pytest, no network):

- Grid range calculation for months that start/end on every weekday, including
  5- and 6-week months.
- Event normalization: all-day vs timed, multi-day, overnight, declined,
  cancelled, read-only calendar, missing colors.
- Event normalization for events overlapping the grid range, including
  multi-day and overnight events.
- RRULE generation for every preset and custom case.
- RRULE summary for common patterns.
- Recurrence split: truncate master, create tail, first-occurrence edge case,
  count/until conversion.
- Moon phase known dates.
- Cache atomicity and keyring fallback behavior.
- HTTP routes with a mocked Google service: state, sync, create, update,
  delete, auth errors.

QML (qmltestrunner, offscreen):

- Header formatting (`dddd - MMMM DD, YYYY` single space, live clock format).
- Grid week generation and adjacent-day dimming.
- Week segmentation of multi-day events at week boundaries, lane assignment,
  and overflow counts at target and resized heights.
- Event sorting and `+N more` count.
- Moon icon class selection.
- Detail card and editor visibility/validation bindings.
- No binding loops or ReferenceErrors in the test run.

Package tests:

- metadata.json Plasma 6 contract and applet ID.
- main.qml uses `PlasmoidItem`, `NoBackground`, and the expected components.
- Required QML files exist.
- Config keys exist.

Manual verification:

- `plasmoidviewer -a package` at 1440x900.
- OAuth sign-in, calendar toggles, refresh.
- Create/edit/delete one-off events.
- Create/edit/delete recurring events with all three scopes.
- All-day and multi-day rendering across week boundaries.
- Offline behavior with the backend stopped.
- Month rollover at midnight (simulate with a fake clock or a temporary date).
- Restart Plasma and confirm the widget restores state.

## Milestones

1. **Scaffold:** git repo, package skeleton, backend skeleton, systemd unit,
   install/uninstall scripts, metadata, config.
2. **Calendar face:** month grid, adjacent days, header/date/live clock, today
   highlight, moon icons, transparent HUD styling, mock data.
3. **Google read path:** OAuth, calendar list, event fetch, cache, per-calendar
   toggles, offline/loading/error states.
4. **Event interaction:** detail card, add/edit editor, create/update/delete
   for non-recurring events, confirmation dialogs.
5. **Recurrence:** repeat presets and custom editor, scope prompts, series
   split/truncate operations, recurring tests.
6. **Polish:** all-day/multi-day bars, overflow day list, responsive sizing,
   README, install verification, full test pass.

## Known limitations

- **Tail exceptions on series splits:** "This and following" truncates the
  master and creates a new tail series. Modified or cancelled occurrences that
  already existed after the split point are not migrated to the new series in
  v1. A cancelled tail occurrence may reappear. If this matters, the plan needs
  an explicit exception-migration step: read the master's EXDATEs and fetch
  instances after the split, then re-apply cancellations and recreate moved
  occurrences as standalone events.
- **Consent:** the full `calendar` scope is sensitive. The OAuth consent screen
  must stay in Personal mode, as with Task Keeper; otherwise the refresh token
  expires after seven days while the app is in testing.
- **No true backdrop blur:** popups use a near-opaque dark fill instead of
  compositor blur, because a Plasma applet overlay cannot rely on it.
