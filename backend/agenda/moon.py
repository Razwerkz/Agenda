"""Locally calculated moon phases, no astronomy service required."""

from __future__ import annotations

from datetime import date, datetime, time, timezone

from .grid import grid_dates

SYNODIC_MONTH = 29.530588853
NEW_MOON_EPOCH = datetime(2000, 1, 6, 18, 14, tzinfo=timezone.utc)

PHASES: tuple[str, ...] = (
    "new",
    "waxing-crescent",
    "first-quarter",
    "waxing-gibbous",
    "full",
    "waning-gibbous",
    "last-quarter",
    "waning-crescent",
)

_NOON = time(12, 0, tzinfo=timezone.utc)


def _age(day: date) -> float:
    """Return the moon's age in days at noon UTC on the given date."""
    when = datetime.combine(day, _NOON)
    return ((when - NEW_MOON_EPOCH).total_seconds() / 86400) % SYNODIC_MONTH


def phase_index(day: date) -> int:
    """Return the index into PHASES for the given date."""
    return round(_age(day) / SYNODIC_MONTH * len(PHASES)) % len(PHASES)


def phase_name(day: date) -> str:
    """Return the phase name for the given date."""
    return PHASES[phase_index(day)]


def phase_map(start: date, end: date) -> dict[str, str]:
    """Return phase names keyed by ISO date for every date in the range."""
    return {day.isoformat(): phase_name(day) for day in grid_dates(start, end)}
