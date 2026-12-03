"""RRULE helpers for the supported Google Calendar recurrence subset.

The functions in this module keep recurrence rules as text so rules the editor
does not understand survive untouched.  ``dateutil.rrule`` is only used to
count occurrences when a ``COUNT`` rule has to be split.
"""

from __future__ import annotations

from dataclasses import dataclass
from datetime import date, datetime, time, timedelta, timezone

from dateutil.rrule import rrulestr

FREQUENCIES = ("NONE", "DAILY", "WEEKLY", "MONTHLY", "YEARLY")

_WEEKDAY_CODES = ("MO", "TU", "WE", "TH", "FR", "SA", "SU")
_WEEKDAY_NAMES = {
    "MO": "Monday",
    "TU": "Tuesday",
    "WE": "Wednesday",
    "TH": "Thursday",
    "FR": "Friday",
    "SA": "Saturday",
    "SU": "Sunday",
}
_MONTH_NAMES = (
    "January",
    "February",
    "March",
    "April",
    "May",
    "June",
    "July",
    "August",
    "September",
    "October",
    "November",
    "December",
)


@dataclass
class RecurrenceSpec:
    """Editor-friendly representation of an RRULE."""

    frequency: str
    interval: int = 1
    weekdays: tuple[str, ...] = ()
    end_type: str = "never"
    until: str | None = None
    count: int | None = None


def spec_to_rrule(
    spec: RecurrenceSpec,
    start: date,
    all_day: bool = True,
) -> str | None:
    """Return the RRULE body for ``spec`` anchored at ``start``, or None.

    Timed events get a UTC DATE-TIME ``UNTIL`` (``YYYYMMDDT235959Z``) so the
    end date is inclusive; all-day events keep the date-only form.
    """
    frequency = spec.frequency.upper()
    if frequency == "NONE":
        return None
    if frequency not in FREQUENCIES:
        raise ValueError(f"unsupported frequency: {spec.frequency}")

    anchor = _as_date(start)
    parts = [f"FREQ={frequency}"]
    if spec.interval and spec.interval > 1:
        parts.append(f"INTERVAL={spec.interval}")

    if frequency == "WEEKLY":
        days = tuple(day.upper() for day in spec.weekdays)
        if not days:
            days = (_WEEKDAY_CODES[anchor.weekday()],)
        parts.append("BYDAY=" + ",".join(days))
    elif frequency == "MONTHLY":
        parts.append(f"BYMONTHDAY={anchor.day}")
    # YEARLY needs no BY part: FREQ=YEARLY recurs on the start date.

    if spec.end_type == "count" and spec.count is not None:
        parts.append(f"COUNT={spec.count}")
    elif spec.end_type == "until" and spec.until:
        compact = _iso_to_compact_date(spec.until)
        parts.append("UNTIL=" + (compact if all_day else f"{compact}T235959Z"))

    return ";".join(parts)


def spec_from_rrule(rrule: str | None, start: date) -> RecurrenceSpec:
    """Parse a common RRULE into a RecurrenceSpec, ignoring unknown parts."""
    del start  # Only needed for rules that omit an anchor; we keep the raw text.
    if not rrule:
        return RecurrenceSpec("NONE")

    parts = _rrule_parts(rrule)
    frequency = parts.get("FREQ", "").upper()
    if frequency not in FREQUENCIES or frequency == "NONE":
        return RecurrenceSpec("NONE")

    interval = _as_int(parts.get("INTERVAL"), 1)
    weekdays = tuple(
        day for day in (part.strip().upper() for part in parts.get("BYDAY", "").split(","))
        if day in _WEEKDAY_CODES
    )

    count = _as_int(parts.get("COUNT"))
    until = _compact_to_iso_date(parts["UNTIL"]) if parts.get("UNTIL") else None
    if count is not None and count > 0:
        end_type = "count"
    elif until is not None:
        end_type = "until"
    else:
        end_type = "never"

    return RecurrenceSpec(
        frequency=frequency,
        interval=interval,
        weekdays=weekdays,
        end_type=end_type,
        until=until,
        count=count,
    )


def rrule_from_recurrence(recurrence: list[str]) -> str | None:
    """Return the RRULE body from a Google recurrence array, if present."""
    for line in recurrence or []:
        if line.upper().startswith("RRULE:"):
            body = line.split(":", 1)[1].strip()
            return body or None
    return None


def summarize(rrule: str | None, start: date) -> str:
    """Return a short human-readable description of an RRULE."""
    if not rrule:
        return "Does not repeat"

    spec = spec_from_rrule(rrule, start)
    if spec.frequency == "NONE":
        return "Repeats"

    anchor = _as_date(start)
    parts = _rrule_parts(rrule)
    interval = max(spec.interval, 1)
    text = _summary_body(parts, spec.frequency, interval, anchor)
    if text is None:
        return "Repeats"

    if spec.end_type == "count" and spec.count is not None:
        text += f", {spec.count} times"
    elif spec.end_type == "until" and spec.until:
        text += ", until " + _human_date(date.fromisoformat(spec.until))
    return text


def add_exdate(
    recurrence: list[str],
    occurrence_start: datetime | date,
    all_day: bool,
) -> list[str]:
    """Return ``recurrence`` with an EXDATE for the given occurrence."""
    if all_day:
        value = _as_date(occurrence_start).strftime("%Y%m%d")
        line = f"EXDATE;VALUE=DATE:{value}"
    else:
        value = _as_utc(occurrence_start).strftime("%Y%m%dT%H%M%SZ")
        line = f"EXDATE:{value}"

    for existing in recurrence:
        if existing.upper().startswith("EXDATE"):
            values = existing.split(":", 1)[1].split(",")
            if any(candidate.strip().upper() == value for candidate in values):
                return list(recurrence)

    return [*recurrence, line]


def truncate(
    recurrence: list[str],
    before: datetime | date,
    all_day: bool,
    master_start: datetime | date | None = None,
) -> list[str] | None:
    """Return the part of a recurrence that ends just before ``before``.

    When ``master_start`` is supplied, it is the series' first occurrence; if
    ``before`` is at or before it, there is nothing to keep and ``None`` is
    returned.  Without ``master_start`` (the legacy three-argument call) the
    first occurrence cannot be located because Google's recurrence arrays carry
    no DTSTART, so an exhausted ``COUNT`` is the only empty series detectable.
    """
    body = rrule_from_recurrence(recurrence)
    if body is None:
        return None

    if master_start is not None and _compare_key(before) <= _compare_key(master_start):
        return None

    parts = _rrule_parts(body)
    count = _as_int(parts.get("COUNT"))
    if count is not None and count <= 0:
        return None

    if _series_ends_before(body, before):
        # The series already ends before the split point; adding a later UNTIL
        # would extend it, so leave the rule untouched.
        return list(recurrence)

    head_body = _truncate_body(body, before, all_day)
    return [f"RRULE:{head_body}"] + [
        line for line in recurrence if not line.upper().startswith("RRULE:")
    ]


def split(
    recurrence: list[str],
    master_start: datetime | date,
    occurrence_start: datetime | date,
    all_day: bool,
) -> tuple[list[str] | None, list[str] | None]:
    """Split a recurrence at ``occurrence_start`` into head and tail parts."""
    if is_first_occurrence(master_start, occurrence_start):
        return None, list(recurrence)

    body = rrule_from_recurrence(recurrence)
    if body is None:
        return None, list(recurrence)

    before = occurrence_start
    if _series_ends_before(body, before):
        return list(recurrence), None

    head_exdates: list[str] = []
    tail_exdates: list[str] = []
    other_lines: list[str] = []

    for line in recurrence:
        upper = line.upper()
        if upper.startswith("EXDATE"):
            prefix, _, value_text = line.partition(":")
            head_values: list[str] = []
            tail_values: list[str] = []
            for value in value_text.split(","):
                value = value.strip()
                if not value:
                    continue
                if _exdate_before(value, before):
                    head_values.append(value)
                else:
                    tail_values.append(value)
            if head_values:
                head_exdates.append(f"{prefix}:{','.join(head_values)}")
            if tail_values:
                tail_exdates.append(f"{prefix}:{','.join(tail_values)}")
        elif upper.startswith("RRULE"):
            continue
        else:
            other_lines.append(line)

    head_body = _truncate_body(body, before, all_day)
    head = [f"RRULE:{head_body}"] + other_lines + head_exdates

    parts = _rrule_parts(body)
    count = _as_int(parts.get("COUNT"))
    if count is not None:
        used = _count_before(body, master_start, before)
        remaining = count - used
        if remaining <= 0:
            return head, None
        tail_body = _with_count(body, remaining)
    else:
        tail_body = body

    tail = [f"RRULE:{tail_body}"] + tail_exdates
    return head, tail


def is_first_occurrence(
    master_start: datetime | date,
    occurrence_start: datetime | date,
) -> bool:
    """Return True when ``occurrence_start`` is the series' first instance."""
    if isinstance(master_start, datetime) and isinstance(occurrence_start, datetime):
        return _compare_key(master_start) == _compare_key(occurrence_start)
    return _as_date(master_start) == _as_date(occurrence_start)


# ---------------------------------------------------------------------------
# Internal helpers


def _as_date(value: datetime | date) -> date:
    return value.date() if isinstance(value, datetime) else value


def _as_utc(value: datetime | date) -> datetime:
    if not isinstance(value, datetime):
        value = datetime.combine(value, time.min)
    if value.tzinfo is None:
        value = value.replace(tzinfo=timezone.utc)
    return value.astimezone(timezone.utc)


def _as_compare_datetime(value: datetime | date) -> datetime:
    """Return a naive UTC datetime so aware and naive values compare safely."""
    if not isinstance(value, datetime):
        return datetime.combine(value, time.min)
    if value.tzinfo is None:
        return value
    return value.astimezone(timezone.utc).replace(tzinfo=None)


def _compare_key(value: datetime | date) -> datetime:
    return _as_compare_datetime(value)


def _rrule_parts(rrule: str) -> dict[str, str]:
    body = rrule.split(":", 1)[1] if rrule.upper().startswith("RRULE:") else rrule
    parts: dict[str, str] = {}
    for chunk in body.split(";"):
        if "=" in chunk:
            key, value = chunk.split("=", 1)
            parts[key.strip().upper()] = value.strip()
    return parts


def _as_int(value: str | None, default: int | None = None) -> int | None:
    try:
        return int(value)  # type: ignore[arg-type]
    except (TypeError, ValueError):
        return default


def _iso_to_compact_date(value: str) -> str:
    return date.fromisoformat(value[:10]).strftime("%Y%m%d")


def _compact_to_iso_date(value: str) -> str | None:
    parsed = _parse_compact_datetime(value)
    if parsed is None:
        return None
    return _as_date(parsed).isoformat()


def _parse_compact_datetime(value: str) -> datetime | None:
    text = value.strip()
    if not text:
        return None
    if "T" not in text:
        try:
            return datetime.combine(datetime.strptime(text[:8], "%Y%m%d").date(), time.min)
        except ValueError:
            return None

    core = text
    is_utc = core.upper().endswith("Z")
    if is_utc:
        core = core[:-1]
    for fmt in ("%Y%m%dT%H%M%S", "%Y%m%dT%H%M"):
        try:
            parsed = datetime.strptime(core, fmt)
        except ValueError:
            continue
        if is_utc:
            parsed = parsed.replace(tzinfo=timezone.utc)
        return parsed
    try:
        return datetime.strptime(core, "%Y%m%dT%H%M%S%z")
    except ValueError:
        return None


def _human_date(value: date) -> str:
    return f"{_MONTH_NAMES[value.month - 1]} {value.day}, {value.year}"


def _ordinal(number: int) -> str:
    if 10 <= number % 100 <= 20:
        suffix = "th"
    else:
        suffix = {1: "st", 2: "nd", 3: "rd"}.get(number % 10, "th")
    return f"{number}{suffix}"


def _summary_body(
    parts: dict[str, str],
    frequency: str,
    interval: int,
    anchor: date,
) -> str | None:
    if frequency == "DAILY":
        return "Daily" if interval == 1 else f"Every {interval} days"

    if frequency == "WEEKLY":
        raw_days = [
            day.strip().upper()
            for day in parts.get("BYDAY", "").split(",")
            if day.strip()
        ]
        days = tuple(day for day in raw_days if day in _WEEKDAY_CODES)
        if not days:
            days = (_WEEKDAY_CODES[anchor.weekday()],)
        names = [_WEEKDAY_NAMES[day] for day in days]
        if interval == 1 and days == ("MO", "TU", "WE", "TH", "FR"):
            return "Every weekday"
        prefix = "Weekly" if interval == 1 else f"Every {interval} weeks"
        return f"{prefix} on {', '.join(names)}"

    if frequency == "MONTHLY":
        if "BYDAY" in parts and "BYMONTHDAY" not in parts:
            return None
        raw_days = parts.get("BYMONTHDAY", str(anchor.day)).split(",")
        days = [_as_int(day.strip()) for day in raw_days if day.strip()]
        if not days or any(day is None or day < 1 for day in days):
            return None
        prefix = "Monthly" if interval == 1 else f"Every {interval} months"
        return f"{prefix} on the {', '.join(_ordinal(day) for day in days)}"

    if frequency == "YEARLY":
        month = _as_int(parts.get("BYMONTH"), anchor.month)
        day = _as_int(parts.get("BYMONTHDAY"), anchor.day)
        if month is None or day is None or not 1 <= month <= 12 or day < 1:
            return None
        prefix = "Yearly" if interval == 1 else f"Every {interval} years"
        return f"{prefix} on {_MONTH_NAMES[month - 1]} {day}"

    return None


def _series_ends_before(body: str, before: datetime | date) -> bool:
    parts = _rrule_parts(body)
    if not parts.get("UNTIL"):
        return False
    until = _parse_compact_datetime(parts["UNTIL"])
    return until is not None and _compare_key(until) < _compare_key(before)


def _truncate_body(body: str, before: datetime | date, all_day: bool) -> str:
    parts = [
        part for part in body.split(";")
        if part and not part.upper().startswith(("COUNT=", "UNTIL="))
    ]
    if all_day:
        cutoff = _as_date(before) - timedelta(days=1)
        parts.append("UNTIL=" + cutoff.strftime("%Y%m%d"))
    else:
        cutoff = _as_utc(before) - timedelta(seconds=1)
        parts.append("UNTIL=" + cutoff.strftime("%Y%m%dT%H%M%SZ"))
    return ";".join(parts)


def _with_count(body: str, count: int) -> str:
    result: list[str] = []
    for part in body.split(";"):
        if part.upper().startswith("COUNT="):
            result.append(f"COUNT={count}")
        elif part.upper().startswith("UNTIL="):
            continue
        else:
            result.append(part)
    return ";".join(result)


def _count_before(
    body: str,
    master_start: datetime | date,
    before: datetime | date,
) -> int:
    rule = rrulestr("RRULE:" + body, dtstart=_as_compare_datetime(master_start))
    limit = _as_compare_datetime(before)
    count = 0
    for occurrence in rule:
        if occurrence >= limit:
            break
        count += 1
    return count


def _exdate_before(value: str, before: datetime | date) -> bool:
    parsed = _parse_compact_datetime(value)
    if parsed is None:
        return False
    return _compare_key(parsed) < _compare_key(_as_compare_datetime(before))
