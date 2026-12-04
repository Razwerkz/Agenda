from datetime import date, datetime, time, timedelta

import pytest

from agenda.calendar_service import (
    CalendarService,
    normalize_calendar,
    normalize_event,
)
from agenda.grid import month_grid_range


class FakeCredStore:
    def __init__(self, token=None): self.token = token
    def save_token(self, token): self.token = token
    def load_token(self): return self.token
    def clear_token(self): self.token = None


class FakeRequest:
    def __init__(self, value): self.value = value
    def execute(self): return self.value


class FakeCalendarList:
    def __init__(self, pages): self.pages = pages; self.calls = 0; self.call_kwargs = []
    def list(self, **kwargs):
        self.call_kwargs.append(kwargs)
        page = self.pages[self.calls]; self.calls += 1
        return FakeRequest(page)


class FakeEvents:
    def __init__(self, pages_by_calendar, masters=None):
        self.pages_by_calendar = pages_by_calendar
        self.masters = masters or {}
        self.list_calls = []
        self.get_calls = []
        self.insert_calls = []
        self.patch_calls = []
        self.delete_calls = []
        self.move_calls = []
        self._page_index = {}

    def list(self, **kwargs):
        self.list_calls.append(dict(kwargs))
        calendar_id = kwargs["calendarId"]
        index = self._page_index.get(calendar_id, 0)
        self._page_index[calendar_id] = index + 1
        pages = self.pages_by_calendar.get(calendar_id) or [{"items": []}]
        return FakeRequest(pages[min(index, len(pages) - 1)])

    def get(self, **kwargs):
        self.get_calls.append(dict(kwargs))
        key = (kwargs["calendarId"], kwargs["eventId"])
        return FakeRequest(self.masters[key])

    def insert(self, **kwargs):
        self.insert_calls.append(dict(kwargs))
        return FakeRequest({"id": "created"})

    def patch(self, **kwargs):
        self.patch_calls.append(dict(kwargs))
        return FakeRequest({"id": kwargs["eventId"]})

    def delete(self, **kwargs):
        self.delete_calls.append(dict(kwargs))
        return FakeRequest({})

    def move(self, **kwargs):
        self.move_calls.append(dict(kwargs))
        return FakeRequest({"id": "moved-id"})


class FakeService:
    def __init__(self, pages, events=None):
        self._calendar_list = FakeCalendarList(pages)
        self._events = events or FakeEvents({})

    def calendarList(self): return self._calendar_list

    def events(self): return self._events


def test_calendar_list_paginates_and_normalizes():
    fake_service = FakeService([
        {"items": [{"id": "a", "summary": "Personal", "backgroundColor": "#039be5", "accessRole": "owner"}], "nextPageToken": "p1"},
        {"items": [{"id": "b", "summary": "Holidays", "backgroundColor": "#8e24aa", "accessRole": "reader"}]},
    ])
    service = CalendarService(FakeCredStore("{}"), service_builder=lambda: fake_service)
    calendars = service.list_calendars()
    assert [c["id"] for c in calendars] == ["a", "b"]
    assert calendars[1]["readOnly"] is True
    assert fake_service._calendar_list.call_kwargs[1]["pageToken"] == "p1"


def test_normalize_calendar_defaults():
    cal = normalize_calendar({"id": "x", "accessRole": "freeBusyReader"})
    assert cal["summary"] == "x"
    assert cal["readOnly"] is True
    assert cal["backgroundColor"].startswith("#")


def test_authenticated_flags_follow_token_presence():
    assert CalendarService(FakeCredStore(None), service_builder=lambda: FakeService([])).is_authenticated() is False
    assert CalendarService(FakeCredStore("{}"), service_builder=lambda: FakeService([])).is_authenticated() is True


def test_sign_out_clears_token():
    store = FakeCredStore("{}")
    service = CalendarService(store, service_builder=lambda: FakeService([]))
    service.sign_out()
    assert store.load_token() is None


def _local_midnight(day):
    return datetime.combine(day, time.min).astimezone().isoformat()


def test_fetch_state_fetches_events_and_recurring_masters():
    primary_instance = {
        "id": "instance-1",
        "status": "confirmed",
        "summary": "Standup",
        "start": {
            "dateTime": "2026-12-01T09:00:00-05:00",
            "timeZone": "America/New_York",
        },
        "end": {
            "dateTime": "2026-12-01T09:30:00-05:00",
            "timeZone": "America/New_York",
        },
        "recurringEventId": "master-1",
        "originalStartTime": {
            "dateTime": "2026-12-01T09:00:00-05:00",
            "timeZone": "America/New_York",
        },
    }
    second_instance = {
        "id": "instance-2",
        "summary": "Standup",
        "start": {
            "dateTime": "2026-12-08T09:00:00-05:00",
            "timeZone": "America/New_York",
        },
        "end": {
            "dateTime": "2026-12-08T09:30:00-05:00",
            "timeZone": "America/New_York",
        },
        "recurringEventId": "master-1",
        "originalStartTime": {
            "dateTime": "2026-12-08T09:00:00-05:00",
            "timeZone": "America/New_York",
        },
    }
    all_day = {
        "id": "allday",
        "summary": "Holiday Market",
        "start": {"date": "2026-12-02"},
        "end": {"date": "2026-12-03"},
    }
    timed = {
        "id": "timed",
        "summary": "Dinner",
        "location": "Cafe",
        "start": {
            "dateTime": "2026-12-05T18:30:00-05:00",
            "timeZone": "America/New_York",
        },
        "end": {
            "dateTime": "2026-12-05T20:00:00-05:00",
            "timeZone": "America/New_York",
        },
    }
    declined = {
        "id": "declined",
        "summary": "Declined meeting",
        "start": {"dateTime": "2026-12-06T10:00:00-05:00", "timeZone": "America/New_York"},
        "end": {"dateTime": "2026-12-06T11:00:00-05:00", "timeZone": "America/New_York"},
        "attendees": [{"self": True, "responseStatus": "declined"}],
    }
    cancelled = {
        "id": "cancelled",
        "status": "cancelled",
        "summary": "Cancelled meeting",
        "start": {"dateTime": "2026-12-07T10:00:00-05:00", "timeZone": "America/New_York"},
        "end": {"dateTime": "2026-12-07T11:00:00-05:00", "timeZone": "America/New_York"},
    }
    guest_declined = {
        "id": "guest-declined",
        "summary": "Team lunch",
        "start": {"dateTime": "2026-12-09T12:00:00-05:00", "timeZone": "America/New_York"},
        "end": {"dateTime": "2026-12-09T13:00:00-05:00", "timeZone": "America/New_York"},
        "attendees": [
            {"self": False, "responseStatus": "declined"},
            {"self": True, "responseStatus": "accepted"},
        ],
    }
    holiday = {
        "id": "holiday-1",
        "summary": "Christmas",
        "start": {"date": "2026-12-24"},
        "end": {"date": "2026-12-25"},
    }
    master = {
        "id": "master-1",
        "summary": "Standup",
        "description": "Daily sync",
        "location": "Room 1",
        "recurrence": ["RRULE:FREQ=WEEKLY;BYDAY=TU"],
    }
    events = FakeEvents(
        {
            "primary": [
                {"items": [primary_instance, all_day], "nextPageToken": "p2"},
                {"items": [second_instance, timed, declined, cancelled, guest_declined]},
            ],
            "holidays": [{"items": [holiday]}],
        },
        masters={("primary", "master-1"): master},
    )
    fake_service = FakeService(
        [
            {
                "items": [
                    {
                        "id": "primary",
                        "summary": "Ada Lovelace",
                        "accessRole": "owner",
                        "primary": True,
                    }
                ],
                "nextPageToken": "cal-p2",
            },
            {
                "items": [
                    {
                        "id": "holidays",
                        "summary": "Holidays",
                        "accessRole": "reader",
                    }
                ]
            },
        ],
        events=events,
    )
    service = CalendarService(FakeCredStore("{}"), service_builder=lambda: fake_service)

    state = service.fetch_state(date(2026, 12, 15))

    events_by_id = {event["id"]: event for event in state["events"]}
    assert set(events_by_id) == {
        "instance-1",
        "instance-2",
        "allday",
        "timed",
        "guest-declined",
        "holiday-1",
    }
    assert "declined" not in events_by_id
    assert "cancelled" not in events_by_id

    instance = events_by_id["instance-1"]
    assert instance["recurrence"] == ["RRULE:FREQ=WEEKLY;BYDAY=TU"]
    assert instance["recurrenceSpec"]["frequency"] == "WEEKLY"
    assert instance["recurrenceSpec"]["weekdays"] == ("TU",)
    assert instance["recurrenceSummary"] == "Weekly on Tuesday"
    assert instance["recurringEventId"] == "master-1"
    assert instance["originalStartTime"] == "2026-12-01T09:00:00-05:00"
    assert instance["description"] == "Daily sync"
    assert instance["location"] == "Room 1"
    assert instance["allDay"] is False

    assert events_by_id["allday"]["allDay"] is True
    assert events_by_id["allday"]["start"] == {"date": "2026-12-02"}
    assert events_by_id["allday"]["end"] == {"date": "2026-12-03"}

    assert events_by_id["timed"]["allDay"] is False
    assert events_by_id["timed"]["start"] == {
        "dateTime": "2026-12-05T18:30:00-05:00",
        "timeZone": "America/New_York",
    }

    assert events_by_id["holiday-1"]["readOnly"] is True
    assert events_by_id["timed"]["readOnly"] is False
    assert len(events.get_calls) == 1
    assert events.get_calls[0] == {"calendarId": "primary", "eventId": "master-1"}

    start, end = month_grid_range(date(2026, 12, 15))
    assert state["range"] == {"start": start.isoformat(), "end": end.isoformat()}
    assert len(state["moon_phases"]) == 35
    assert state["auth"] == {"authenticated": True, "account": "Ada Lovelace"}
    assert state["last_sync"]
    assert state["last_error"] is None

    first_call = events.list_calls[0]
    assert first_call["calendarId"] == "primary"
    assert first_call["timeMin"] == _local_midnight(start)
    assert first_call["timeMax"] == _local_midnight(end + timedelta(days=1))
    assert first_call["singleEvents"] is True
    assert first_call["orderBy"] == "startTime"
    assert first_call["showDeleted"] is False
    assert first_call["maxResults"] == 2500
    assert "pageToken" not in first_call
    assert events.list_calls[1]["pageToken"] == "p2"


def test_normalize_event_defaults_missing_strings_and_fields():
    calendar = normalize_calendar({"id": "c1", "accessRole": "owner"})
    event = normalize_event(
        {
            "id": "e1",
            "start": {"date": "2026-12-02"},
            "end": {"date": "2026-12-03"},
        },
        calendar,
        None,
    )
    assert event["id"] == "e1"
    assert event["calendarId"] == "c1"
    assert event["summary"] == ""
    assert event["description"] == ""
    assert event["location"] == ""
    assert event["allDay"] is True
    assert event["recurringEventId"] is None
    assert event["originalStartTime"] is None
    assert event["recurrence"] == []
    assert event["recurrenceSpec"]["frequency"] == "NONE"
    assert event["recurrenceSummary"] == "Does not repeat"
    assert event["readOnly"] is False


def _event_payload(**overrides):
    payload = {
        "summary": "Holiday Market",
        "calendarId": "primary",
        "start": {"date": "2026-12-02"},
        "end": {"date": "2026-12-03"},
        "allDay": True,
        "location": "Town Square",
        "description": "Annual market",
        "recurrence_mode": "none",
        "recurrence_spec": {"frequency": "NONE"},
        "targetCalendarId": None,
        "scope": "single",
    }
    payload.update(overrides)
    return payload


def _mutation_service(events):
    fake_service = FakeService([], events=events)
    return CalendarService(
        FakeCredStore("{}"), service_builder=lambda: fake_service
    )


def test_create_all_day_event_uses_exclusive_end_date():
    events = FakeEvents({})
    service = _mutation_service(events)

    service.create_event("primary", _event_payload())

    assert len(events.insert_calls) == 1
    call = events.insert_calls[0]
    assert call["calendarId"] == "primary"
    body = call["body"]
    assert body["start"] == {"date": "2026-12-02"}
    assert body["end"] == {"date": "2026-12-04"}
    assert body["summary"] == "Holiday Market"
    assert body["location"] == "Town Square"
    assert body["description"] == "Annual market"
    assert "recurrence" not in body


def test_create_timed_event_preserves_local_offset():
    events = FakeEvents({})
    service = _mutation_service(events)

    service.create_event(
        "primary",
        _event_payload(
            allDay=False,
            start={
                "dateTime": "2026-12-02T10:30:00-05:00",
                "timeZone": "America/New_York",
            },
            end={
                "dateTime": "2026-12-02T11:30:00-05:00",
                "timeZone": "America/New_York",
            },
        ),
    )

    body = events.insert_calls[0]["body"]
    assert body["start"] == {
        "dateTime": "2026-12-02T10:30:00-05:00",
        "timeZone": "America/New_York",
    }
    assert body["end"] == {
        "dateTime": "2026-12-02T11:30:00-05:00",
        "timeZone": "America/New_York",
    }


def test_create_timed_event_omits_timezone_when_payload_lacks_it():
    events = FakeEvents({})
    service = _mutation_service(events)

    service.create_event(
        "primary",
        _event_payload(
            allDay=False,
            start={"dateTime": "2026-12-02T10:30:00-05:00"},
            end={"dateTime": "2026-12-02T11:30:00-05:00"},
        ),
    )

    body = events.insert_calls[0]["body"]
    assert body["start"] == {"dateTime": "2026-12-02T10:30:00-05:00"}
    assert body["end"] == {"dateTime": "2026-12-02T11:30:00-05:00"}


def test_create_timed_recurring_event_uses_utc_until():
    events = FakeEvents({})
    service = _mutation_service(events)

    service.create_event(
        "primary",
        _event_payload(
            allDay=False,
            start={"dateTime": "2026-12-02T10:30:00-05:00"},
            end={"dateTime": "2026-12-02T11:30:00-05:00"},
            recurrence_mode="replace",
            recurrence_spec={
                "frequency": "WEEKLY",
                "interval": 1,
                "weekdays": ["WE"],
                "end_type": "until",
                "until": "2026-12-31",
                "count": None,
            },
        ),
    )

    assert events.insert_calls[0]["body"]["recurrence"] == [
        "RRULE:FREQ=WEEKLY;BYDAY=WE;UNTIL=20261231T235959Z"
    ]


def test_update_non_recurring_patches_event():
    existing = {
        "id": "evt",
        "summary": "Old title",
        "start": {"date": "2026-12-02"},
        "end": {"date": "2026-12-03"},
    }
    events = FakeEvents({}, masters={("primary", "evt"): existing})
    service = _mutation_service(events)

    service.update_event(
        "primary", "evt", _event_payload(summary="Updated title")
    )

    assert events.get_calls == [{"calendarId": "primary", "eventId": "evt"}]
    assert len(events.patch_calls) == 1
    call = events.patch_calls[0]
    assert call["calendarId"] == "primary"
    assert call["eventId"] == "evt"
    assert call["body"]["summary"] == "Updated title"
    assert call["body"]["start"] == {"date": "2026-12-02"}
    assert "recurrence" not in call["body"]
    assert events.move_calls == []


def test_update_preserves_existing_recurrence():
    existing = {
        "id": "evt",
        "start": {"date": "2026-12-02"},
        "end": {"date": "2026-12-03"},
        "recurrence": [
            "RRULE:FREQ=WEEKLY;BYDAY=WE",
            "EXDATE;VALUE=DATE:20261216",
        ],
    }
    events = FakeEvents({}, masters={("primary", "evt"): existing})
    service = _mutation_service(events)

    service.update_event(
        "primary", "evt", _event_payload(recurrence_mode="preserve")
    )

    assert events.patch_calls[0]["body"]["recurrence"] == existing["recurrence"]


def test_update_moves_non_recurring_event_to_target_calendar():
    existing = {
        "id": "evt",
        "start": {"date": "2026-12-02"},
        "end": {"date": "2026-12-03"},
    }
    events = FakeEvents({}, masters={("primary", "evt"): existing})
    service = _mutation_service(events)

    service.update_event(
        "primary", "evt", _event_payload(targetCalendarId="work@example.com")
    )

    assert events.move_calls == [
        {
            "calendarId": "primary",
            "eventId": "evt",
            "destination": "work@example.com",
        }
    ]
    assert events.patch_calls[0]["calendarId"] == "work@example.com"
    assert events.patch_calls[0]["eventId"] == "moved-id"


def test_update_builds_body_before_moving():
    existing = {
        "id": "evt",
        "start": {"date": "2026-12-02"},
        "end": {"date": "2026-12-03"},
    }
    events = FakeEvents({}, masters={("primary", "evt"): existing})
    service = _mutation_service(events)

    with pytest.raises(ValueError, match="dateTime"):
        service.update_event(
            "primary",
            "evt",
            _event_payload(
                allDay=False,
                start={"date": "2026-12-02"},
                end={"date": "2026-12-03"},
                targetCalendarId="work@example.com",
            ),
        )

    assert events.move_calls == []
    assert events.patch_calls == []


def test_create_timed_event_requires_datetime():
    events = FakeEvents({})
    service = _mutation_service(events)

    with pytest.raises(ValueError, match="dateTime"):
        service.create_event(
            "primary",
            _event_payload(
                allDay=False,
                start={"date": "2026-12-02"},
                end={"date": "2026-12-03"},
            ),
        )

    assert events.insert_calls == []


def test_create_timed_event_adds_local_offset_when_missing():
    events = FakeEvents({})
    service = _mutation_service(events)

    service.create_event(
        "primary",
        _event_payload(
            allDay=False,
            start={"dateTime": "2026-12-02T10:30:00"},
            end={"dateTime": "2026-12-02T11:30:00"},
        ),
    )

    start = events.insert_calls[0]["body"]["start"]["dateTime"]
    assert start.startswith("2026-12-02T10:30:00")
    assert datetime.fromisoformat(start).tzinfo is not None


def test_delete_non_recurring_deletes_event():
    events = FakeEvents({})
    service = _mutation_service(events)

    service.delete_event("primary", "evt")

    assert events.delete_calls == [{"calendarId": "primary", "eventId": "evt"}]


def test_fetch_state_survives_a_missing_recurring_master():
    instance = {
        "id": "instance-1",
        "summary": "Standup",
        "start": {
            "dateTime": "2026-12-01T09:00:00-05:00",
            "timeZone": "America/New_York",
        },
        "end": {
            "dateTime": "2026-12-01T09:30:00-05:00",
            "timeZone": "America/New_York",
        },
        "recurringEventId": "missing-master",
    }
    events = FakeEvents({"primary": [{"items": [instance]}]}, masters={})
    fake_service = FakeService(
        [{"items": [{"id": "primary", "summary": "Primary", "accessRole": "owner"}]}],
        events=events,
    )
    service = CalendarService(FakeCredStore("{}"), service_builder=lambda: fake_service)

    state = service.fetch_state(date(2026, 12, 15))

    assert len(state["events"]) == 1
    event = state["events"][0]
    assert event["recurrence"] == []
    assert event["recurrenceSpec"]["frequency"] == "NONE"
    assert event["recurrenceSummary"] == "Repeats"
    assert len(events.get_calls) == 1

