from datetime import date, datetime, timezone
from agenda.recurrence import (
    RecurrenceSpec, spec_to_rrule, spec_from_rrule, summarize,
    add_exdate, truncate, split,
)


def test_weekly_rule_uses_weekday():
    spec = RecurrenceSpec("WEEKLY", weekdays=("TU",))
    assert spec_to_rrule(spec, date(2026, 12, 2)) == "FREQ=WEEKLY;BYDAY=TU"


def test_monthly_rule_uses_month_day():
    spec = RecurrenceSpec("MONTHLY")
    assert spec_to_rrule(spec, date(2026, 12, 2)) == "FREQ=MONTHLY;BYMONTHDAY=2"


def test_until_and_count_round_trip():
    until = RecurrenceSpec("WEEKLY", end_type="until", until="2027-01-31")
    assert "UNTIL=20270131" in spec_to_rrule(until, date(2026, 12, 2))
    parsed = spec_from_rrule("FREQ=WEEKLY;BYDAY=TU;COUNT=4", date(2026, 12, 2))
    assert parsed.frequency == "WEEKLY"
    assert parsed.end_type == "count"
    assert parsed.count == 4


def test_summary_for_common_rules():
    assert summarize("FREQ=WEEKLY;BYDAY=TU", date(2026, 12, 2)) == "Weekly on Tuesday"
    assert summarize("FREQ=WEEKLY;INTERVAL=2;BYDAY=MO,WE", date(2026, 12, 2)) == "Every 2 weeks on Monday, Wednesday"


def test_exdate_formats_timed_and_all_day():
    timed = add_exdate(["RRULE:FREQ=WEEKLY;BYDAY=TU"], datetime(2026, 12, 8, 15, 0, tzinfo=timezone.utc), False)
    assert "EXDATE:20261208T150000Z" in timed
    all_day = add_exdate(["RRULE:FREQ=WEEKLY;BYDAY=TU"], date(2026, 12, 8), True)
    assert "EXDATE;VALUE=DATE:20261208" in all_day


def test_truncate_converts_count_and_until():
    head = truncate(["RRULE:FREQ=WEEKLY;BYDAY=TU;COUNT=10"], datetime(2026, 12, 8, 15, 0, tzinfo=timezone.utc), False)
    assert head is not None
    rule = head[0].removeprefix("RRULE:")
    assert "COUNT" not in rule
    assert "UNTIL=20261208T145959Z" in rule


def test_split_preserves_until_and_partitions_exdates():
    recurrence = ["RRULE:FREQ=WEEKLY;BYDAY=TU;UNTIL=20270202T000000Z",
                  "EXDATE:20261215T150000Z", "EXDATE:20270112T150000Z"]
    head, tail = split(
        recurrence,
        datetime(2026, 12, 1, 15, 0, tzinfo=timezone.utc),
        datetime(2026, 12, 22, 15, 0, tzinfo=timezone.utc),
        False,
    )
    assert head is not None and tail is not None
    assert "EXDATE:20261215T150000Z" in head
    assert "EXDATE:20270112T150000Z" in tail
    assert "UNTIL=20270202T000000Z" in tail[0]


def test_truncate_at_first_occurrence_returns_none():
    start = datetime(2026, 12, 1, 15, 0, tzinfo=timezone.utc)
    head = truncate(
        ["RRULE:FREQ=WEEKLY;BYDAY=TU"],
        start,
        False,
        master_start=start,
    )
    assert head is None


def test_until_uses_utc_datetime_for_timed_rules():
    spec = RecurrenceSpec("WEEKLY", end_type="until", until="2027-01-31")
    timed = spec_to_rrule(spec, date(2026, 12, 2), all_day=False)
    assert "UNTIL=20270131T235959Z" in timed
    all_day = spec_to_rrule(spec, date(2026, 12, 2))
    assert "UNTIL=20270131" in all_day
    assert "T235959Z" not in all_day
