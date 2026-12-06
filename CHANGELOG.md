# Changelog

All notable changes to Agenda are documented here.

## [Unreleased]

### Changed

- Merged event color breaks use forward-slanted (`/`) seams instead of
  vertical splits.

## [0.2.0] - 2026-12-06

### Added

- Light and dark HUD themes with an Appearance switch.
- Open-Meteo weather forecasts: daily condition icon, °F high/low, sunrise and
  sunset times in each day cell, and hover details.
- Weather settings for location, separate sunrise/sunset location, and a
  provider drop-down ready for future providers.
- Moon-phase settings: replace a `Phases of the Moon` calendar's events with
  icons, show icons every day or only on moon-event dates, and hover tooltips
  with phase text and event time.
- Merge same-name events with identical time spans into one event split
  evenly across the applicable calendar colors.
- Editable clock format using Qt date/time tokens.
- Header calendar icon, Task Keeper-style action buttons, a refresh-icon sync
  button, and a right-justified clock.
- Always-run version consistency tests and a release changelog.

### Changed

- Header typography and controls now match Task Keeper's headers.
- All-day bars pack lanes per day so events that do not span a day no longer
  reserve space or create a staircase layout.
- Weather, sunrise, and sunset icons match the moon-phase icon size.

### Fixed

- Sign-out is durable across in-flight syncs and clears cached account data.
- Loopback API rejects foreign Host/Origin requests, non-JSON mutations, and
  oversized bodies.
- Hidden calendars no longer leave events in overflow counts.
- Outer right/bottom grid hairlines removed; inner separators remain.

## [0.1.0] - 2026-12-06

- Initial release: transparent Plasma calendar month HUD with Google Calendar
  OAuth, event layout, detail/editor/delete flows, recurrence scopes, installer,
  systemd backend, and README.
