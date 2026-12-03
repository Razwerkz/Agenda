"""Month grid range helpers for the calendar widget."""

from __future__ import annotations

import calendar
from datetime import date, timedelta

#: Week ends on Saturday, so weeks are Sunday through Saturday.
WEEK_LENGTH = 7


def month_grid_range(today: date) -> tuple[date, date]:
    """Return the inclusive Sunday and Saturday bounds of the month's grid."""
    first = date(today.year, today.month, 1)
    last_day = calendar.monthrange(today.year, today.month)[1]
    last = date(today.year, today.month, last_day)
    start = first - timedelta(days=(first.weekday() + 1) % WEEK_LENGTH)
    end = last + timedelta(days=(5 - last.weekday()) % WEEK_LENGTH)
    return start, end


def grid_dates(start: date, end: date) -> list[date]:
    """Return every date from start through end, inclusive."""
    days = (end - start).days + 1
    return [start + timedelta(days=offset) for offset in range(days)]


def weeks_in_grid(start: date, end: date) -> int:
    """Return how many full weeks the inclusive grid spans."""
    return ((end - start).days + 1) // WEEK_LENGTH
