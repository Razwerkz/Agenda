"""Google OAuth login and calendar listing for the Agenda backend."""

from __future__ import annotations

import json
import logging
from dataclasses import asdict
from datetime import date, datetime, time, timedelta
from pathlib import Path
from typing import Any, Callable

from google.auth.transport.requests import Request
from google.oauth2.credentials import Credentials
from google_auth_oauthlib.flow import InstalledAppFlow
from googleapiclient.discovery import build

from .grid import month_grid_range
from .moon import phase_map
from .recurrence import (
    RecurrenceSpec,
    add_exdate,
    is_first_occurrence,
    rrule_from_recurrence,
    spec_from_rrule,
    spec_to_rrule,
    split,
    summarize,
    truncate,
)
from .storage import CredentialStore, save_client_config

logger = logging.getLogger("agenda.calendar")

CALENDAR_SCOPES = ["https://www.googleapis.com/auth/calendar"]
DEFAULT_CLIENT_CONFIG_PATH = Path.home() / ".config/agenda/google_client_secret.json"

DEFAULT_BACKGROUND_COLOR = "#039be5"
DEFAULT_FOREGROUND_COLOR = "#ffffff"
DEFAULT_ACCESS_ROLE = "reader"
READ_ONLY_ROLES = {"reader", "freeBusyReader"}


def normalize_calendar(raw: dict[str, Any]) -> dict[str, Any]:
    """Return the widget-facing shape for a Google calendarList item."""
    calendar_id = str(raw.get("id") or "")
    access_role = str(raw.get("accessRole") or DEFAULT_ACCESS_ROLE)
    return {
        "id": calendar_id,
        "summary": str(raw.get("summary") or calendar_id),
        "backgroundColor": str(raw.get("backgroundColor") or DEFAULT_BACKGROUND_COLOR),
        "foregroundColor": str(raw.get("foregroundColor") or DEFAULT_FOREGROUND_COLOR),
        "accessRole": access_role,
        "readOnly": access_role in READ_ONLY_ROLES,
        "primary": bool(raw.get("primary", False)),
    }


def normalize_event(
    raw: dict[str, Any],
    calendar: dict[str, Any],
    master: dict[str, Any] | None,
) -> dict[str, Any]:
    """Return the widget-facing shape for a Google Calendar event."""
    start_raw = raw.get("start") or {}
    end_raw = raw.get("end") or {}
    all_day = isinstance(start_raw, dict) and "date" in start_raw

    recurring_id = raw.get("recurringEventId")
    recurring_event_id = str(recurring_id) if recurring_id else None
    # Instances inherit the master's rule; a master carries its own.
    recurrence = [str(line) for line in (raw.get("recurrence") or [])]
    if recurring_event_id and master:
        recurrence = [str(line) for line in (master.get("recurrence") or [])]

    rrule = rrule_from_recurrence(recurrence)
    start_date = _event_start_date_from_start(start_raw)

    return {
        "id": str(raw.get("id") or ""),
        "calendarId": str(calendar.get("id") or ""),
        "summary": _event_text(raw, master, "summary"),
        "description": _event_text(raw, master, "description"),
        "location": _event_text(raw, master, "location"),
        "start": _normalize_event_time(start_raw),
        "end": _normalize_event_time(end_raw),
        "allDay": all_day,
        "recurringEventId": recurring_event_id,
        "originalStartTime": _normalize_original_start(raw.get("originalStartTime")),
        "recurrence": recurrence,
        "recurrenceSpec": asdict(spec_from_rrule(rrule, start_date)),
        "recurrenceSummary": summarize(rrule, start_date),
        "readOnly": bool(calendar.get("readOnly", False)),
    }


class CalendarService:
    """One-account Google Calendar client with keyring-backed OAuth tokens."""

    def __init__(
        self,
        cred_store: CredentialStore,
        client_config_path: Path | None = None,
        service_builder: Callable[[], Any] | None = None,
        flow_factory: Callable[..., Any] | None = None,
    ):
        self.cred_store = cred_store
        self.client_config_path = (
            Path(client_config_path)
            if client_config_path is not None
            else DEFAULT_CLIENT_CONFIG_PATH
        )
        self._service_builder = service_builder
        self._flow_factory = flow_factory
        self._service: Any = None

    def _load_credentials(self) -> Credentials | None:
        """Load stored credentials, refreshing and re-saving them if expired."""
        token_json = self.cred_store.load_token()
        if not token_json:
            return None
        info = json.loads(token_json)
        credentials = Credentials.from_authorized_user_info(info, CALENDAR_SCOPES)
        if credentials.expired and credentials.refresh_token:
            credentials.refresh(Request())
            self.cred_store.save_token(credentials.to_json())
        return credentials

    def is_authenticated(self) -> bool:
        """Return whether a usable Google token is available, never raising."""
        try:
            token_json = self.cred_store.load_token()
        except Exception:
            logger.debug("Could not read the credential store")
            return False
        if not token_json:
            return False
        if self._service_builder is not None:
            return True
        try:
            credentials = self._load_credentials()
        except Exception:
            logger.debug("Stored Google credentials could not be loaded")
            return False
        return credentials is not None and bool(credentials.valid)

    def _get_service(self) -> Any:
        """Return a cached Google Calendar API client."""
        if self._service is not None:
            return self._service
        if self._service_builder is not None:
            self._service = self._service_builder()
            return self._service
        credentials = self._load_credentials()
        if credentials is None:
            raise RuntimeError("Not authenticated with Google Calendar")
        self._service = build(
            "calendar", "v3", credentials=credentials, cache_discovery=False
        )
        return self._service

    def run_oauth_login(self, client_config: dict[str, Any] | None = None) -> bool:
        """Run the installed-app OAuth flow and store the resulting token.

        An injected ``flow_factory`` receives ``(client_config_or_path, scopes)``,
        mirroring ``InstalledAppFlow.from_client_config`` and
        ``from_client_secrets_file``.
        """
        try:
            if self._flow_factory is not None:
                if client_config is not None:
                    flow = self._flow_factory(client_config, CALENDAR_SCOPES)
                else:
                    flow = self._flow_factory(
                        str(self.client_config_path), CALENDAR_SCOPES
                    )
            elif client_config is not None:
                flow = InstalledAppFlow.from_client_config(
                    client_config, CALENDAR_SCOPES
                )
            else:
                flow = InstalledAppFlow.from_client_secrets_file(
                    str(self.client_config_path), CALENDAR_SCOPES
                )
            credentials = flow.run_local_server(
                port=0, open_browser=True, timeout_seconds=300
            )
            if client_config is not None:
                save_client_config(client_config, self.client_config_path)
            self.cred_store.save_token(credentials.to_json())
            self._service = None
        except Exception:
            logger.warning("Google OAuth login failed")
            return False
        return True

    def sign_out(self) -> None:
        """Remove the stored Google token."""
        self.cred_store.clear_token()
        self._service = None

    def list_calendars(self) -> list[dict[str, Any]]:
        """Return every calendar in the account, following page tokens."""
        service = self._get_service()
        calendars: list[dict[str, Any]] = []
        page_token: str | None = None
        seen_pages: set[tuple[Any, ...]] = set()
        while True:
            kwargs: dict[str, Any] = {"maxResults": 250}
            if page_token:
                kwargs["pageToken"] = page_token
            page = service.calendarList().list(**kwargs).execute()
            items = page.get("items") or []
            signature = (page.get("nextPageToken"), tuple(i.get("id") for i in items))
            if signature in seen_pages:
                break
            seen_pages.add(signature)
            for item in items:
                calendars.append(normalize_calendar(item))
            page_token = page.get("nextPageToken")
            if not page_token:
                break
        return calendars

    def fetch_state(self, today: date) -> dict[str, Any]:
        """Fetch calendars and events for the month grid containing ``today``."""
        start, end = month_grid_range(today)
        calendars = self.list_calendars()
        service = self._get_service()

        events: list[dict[str, Any]] = []
        masters: dict[tuple[str, str], dict[str, Any] | None] = {}
        for calendar in calendars:
            calendar_id = calendar["id"]
            for raw in self._list_events(service, calendar_id, start, end):
                if _is_hidden_event(raw):
                    continue
                recurring_id = raw.get("recurringEventId")
                master: dict[str, Any] | None = None
                if recurring_id:
                    key = (calendar_id, str(recurring_id))
                    if key not in masters:
                        masters[key] = self._fetch_master_or_none(service, key)
                    master = masters[key]
                event = normalize_event(raw, calendar, master)
                if recurring_id and master is None:
                    event["recurrenceSummary"] = "Repeats"
                events.append(event)

        primary = next((item for item in calendars if item.get("primary")), None)
        account = None
        if primary is not None:
            account = primary.get("summary") or primary.get("id") or None

        return {
            "calendars": calendars,
            "events": events,
            "range": {"start": start.isoformat(), "end": end.isoformat()},
            "moon_phases": phase_map(start, end),
            "auth": {"authenticated": True, "account": account},
            "last_sync": datetime.now().astimezone().isoformat(timespec="seconds"),
            "last_error": None,
        }

    def _list_events(self, service: Any, calendar_id: str, start: date, end: date):
        """Yield raw events for one calendar, following page tokens."""
        page_token: str | None = None
        seen_tokens: set[str] = set()
        while True:
            kwargs: dict[str, Any] = {
                "calendarId": calendar_id,
                "timeMin": _local_midnight(start),
                "timeMax": _local_midnight(end + timedelta(days=1)),
                "singleEvents": True,
                "orderBy": "startTime",
                "showDeleted": False,
                "maxResults": 2500,
            }
            if page_token:
                kwargs["pageToken"] = page_token
            page = service.events().list(**kwargs).execute()
            yield from page.get("items") or []
            page_token = page.get("nextPageToken")
            if not page_token or page_token in seen_tokens:
                break
            seen_tokens.add(page_token)

    def _fetch_master_or_none(
        self, service: Any, key: tuple[str, str]
    ) -> dict[str, Any] | None:
        """Fetch one recurring master, returning None if it cannot be read."""
        calendar_id, event_id = key
        try:
            return service.events().get(
                calendarId=calendar_id, eventId=event_id
            ).execute()
        except Exception:
            logger.warning(
                "Could not fetch recurring master %s in %s", event_id, calendar_id
            )
            return None

    def create_event(
        self, calendar_id: str, payload: dict[str, Any]
    ) -> dict[str, Any]:
        """Create an event from an editor payload."""
        body = _event_body(payload)
        service = self._get_service()
        return service.events().insert(
            calendarId=calendar_id, body=body
        ).execute()

    def update_event(
        self, calendar_id: str, event_id: str, payload: dict[str, Any]
    ) -> dict[str, Any]:
        """Apply an edit using Google Calendar's recurring scope semantics."""
        scope = _normalized_scope(payload.get("scope"))
        existing = self._fetch_event(calendar_id, event_id)
        if not _is_recurring_event(existing):
            return self._update_non_recurring(
                calendar_id, event_id, existing, payload
            )
        if scope == "single":
            return self._update_single(calendar_id, event_id, existing, payload)
        if scope == "all":
            return self._update_all(calendar_id, existing, payload)
        return self._update_following(calendar_id, existing, payload)

    def delete_event(
        self, calendar_id: str, event_id: str, scope: str = "single"
    ) -> None:
        """Delete an event using Google Calendar's recurring scope semantics."""
        scope = _normalized_scope(scope)
        if scope == "single":
            return self._delete_single(calendar_id, event_id)
        event = self._fetch_event(calendar_id, event_id)
        if not _is_recurring_event(event):
            return self._delete_single(calendar_id, event_id)
        if scope == "all":
            return self._delete_all(calendar_id, event)
        return self._delete_following(calendar_id, event)

    def _fetch_event(self, calendar_id: str, event_id: str) -> dict[str, Any]:
        """Fetch one event, letting errors propagate to the caller."""
        return self._get_service().events().get(
            calendarId=calendar_id, eventId=event_id
        ).execute()

    def _fetch_master(
        self, calendar_id: str, event: dict[str, Any]
    ) -> dict[str, Any]:
        """Fetch the master for an instance; an unreadable master raises."""
        recurring_id = (event or {}).get("recurringEventId")
        if not recurring_id:
            return event or {}
        return self._fetch_event(calendar_id, str(recurring_id))

    def _update_non_recurring(
        self,
        calendar_id: str,
        event_id: str,
        existing: dict[str, Any],
        payload: dict[str, Any],
    ) -> dict[str, Any]:
        """Patch a plain event, moving it first when requested."""
        service = self._get_service()
        # Validate and build the body before mutating anything, so a bad
        # payload never leaves a half-applied move behind.
        body = _event_body(payload, existing=existing)
        target_calendar_id = payload.get("targetCalendarId")
        if target_calendar_id and target_calendar_id != calendar_id:
            moved = service.events().move(
                calendarId=calendar_id,
                eventId=event_id,
                destination=target_calendar_id,
            ).execute() or {}
            calendar_id = str(target_calendar_id)
            event_id = str(moved.get("id") or event_id)
        return service.events().patch(
            calendarId=calendar_id, eventId=event_id, body=body
        ).execute()

    def _update_single(
        self,
        calendar_id: str,
        event_id: str,
        event: dict[str, Any],
        payload: dict[str, Any],
    ) -> dict[str, Any]:
        """Patch one instance, detaching it when its rule or calendar changes."""
        mode = _recurrence_mode(payload)
        target_calendar_id = payload.get("targetCalendarId")
        calendar_changed = bool(
            target_calendar_id and target_calendar_id != calendar_id
        )
        recurrence_changed = (
            "recurrence_mode" in payload and mode in ("none", "replace")
        )
        if calendar_changed or recurrence_changed:
            return self._detach_occurrence(calendar_id, event, payload)
        body = _event_body(payload, existing=event)
        return self._get_service().events().patch(
            calendarId=calendar_id, eventId=event_id, body=body
        ).execute()

    def _update_all(
        self,
        calendar_id: str,
        event: dict[str, Any],
        payload: dict[str, Any],
    ) -> dict[str, Any]:
        """Patch the master, keeping its start date and applying the new time."""
        service = self._get_service()
        master = self._fetch_master(calendar_id, event)
        master_id = str(event.get("recurringEventId") or event.get("id") or "")
        master_date = _event_start_date(master)
        shifted = _payload_on_date(payload, master_date)
        body = _event_body(shifted, existing=master)
        if "recurrence_mode" not in payload:
            recurrence = master.get("recurrence") or []
            if recurrence:
                body["recurrence"] = list(recurrence)
        elif _recurrence_mode(payload) == "none":
            body["recurrence"] = []

        result = service.events().patch(
            calendarId=calendar_id, eventId=master_id, body=body
        ).execute() or {}
        target_calendar_id = payload.get("targetCalendarId")
        if target_calendar_id and target_calendar_id != calendar_id:
            result = self._move_master(
                calendar_id, master_id, str(target_calendar_id)
            )
        return result

    def _update_following(
        self,
        calendar_id: str,
        event: dict[str, Any],
        payload: dict[str, Any],
    ) -> dict[str, Any]:
        """Truncate the master at the occurrence and insert a new tail."""
        service = self._get_service()
        master = self._fetch_master(calendar_id, event)
        all_day = _event_all_day(master)
        master_start = (
            _event_start_date(master) if all_day else _event_start_dt(master)
        )
        occurrence_start = _occurrence_anchor(event)
        if is_first_occurrence(master_start, occurrence_start):
            return self._update_all(calendar_id, event, payload)

        head, tail = split(
            master.get("recurrence") or [],
            master_start,
            occurrence_start,
            all_day,
        )
        if head is None:
            return self._update_all(calendar_id, event, payload)

        master_id = str(event.get("recurringEventId") or event.get("id") or "")
        mode = _recurrence_mode(payload) if "recurrence_mode" in payload else "preserve"
        if mode == "replace":
            body = _event_body(payload, existing=None)
        else:
            body = _event_body(
                {**payload, "recurrence_mode": "none"}, existing=None
            )
            if mode == "preserve" and tail:
                new_date = _payload_date(payload.get("start"))
                occurrence_date = (
                    occurrence_start.date()
                    if isinstance(occurrence_start, datetime)
                    else occurrence_start
                )
                if new_date != occurrence_date:
                    body["recurrence"] = _reanchor_recurrence(tail, new_date)
                else:
                    body["recurrence"] = list(tail)
        body = _with_master_fallbacks(body, payload, master)

        target_calendar_id = payload.get("targetCalendarId")
        destination = (
            str(target_calendar_id)
            if target_calendar_id and target_calendar_id != calendar_id
            else calendar_id
        )

        service.events().patch(
            calendarId=calendar_id,
            eventId=master_id,
            body={"recurrence": head},
        ).execute()
        return service.events().insert(
            calendarId=destination, body=body
        ).execute()

    def _detach_occurrence(
        self,
        calendar_id: str,
        event: dict[str, Any],
        payload: dict[str, Any],
    ) -> dict[str, Any]:
        """Exclude an occurrence from its master and insert the edited event."""
        service = self._get_service()
        master = self._fetch_master(calendar_id, event)
        master_id = str(event.get("recurringEventId") or event.get("id") or "")
        all_day = _event_all_day(event)
        occurrence_start = _occurrence_anchor(event)
        recurrence = add_exdate(
            master.get("recurrence") or [], occurrence_start, all_day
        )

        mode = _recurrence_mode(payload)
        if mode == "replace":
            body = _event_body(payload, existing=None)
        else:
            # Preserved recurrence becomes a standalone event once detached.
            body = _event_body(
                {**payload, "recurrence_mode": "none"}, existing=None
            )
        body = _with_master_fallbacks(body, payload, master)

        target_calendar_id = payload.get("targetCalendarId")
        destination = (
            str(target_calendar_id)
            if target_calendar_id and target_calendar_id != calendar_id
            else calendar_id
        )
        instance_id = str(event.get("id") or "")
        delete_instance = (
            _instance_was_moved(event)
            and instance_id
            and instance_id != master_id
        )

        service.events().patch(
            calendarId=calendar_id,
            eventId=master_id,
            body={"recurrence": recurrence},
        ).execute()
        if delete_instance:
            self._delete_single(calendar_id, instance_id)
        return service.events().insert(
            calendarId=destination, body=body
        ).execute()

    def _move_master(
        self, calendar_id: str, event_id: str, target_calendar_id: str
    ) -> dict[str, Any]:
        """Move a master and return the moved response."""
        moved = self._get_service().events().move(
            calendarId=calendar_id,
            eventId=event_id,
            destination=target_calendar_id,
        ).execute() or {}
        moved = dict(moved)
        moved["id"] = str(moved.get("id") or event_id)
        return moved

    def _delete_single(self, calendar_id: str, event_id: str) -> None:
        self._get_service().events().delete(
            calendarId=calendar_id, eventId=event_id
        ).execute()

    def _delete_all(
        self, calendar_id: str, event: dict[str, Any]
    ) -> None:
        master_id = str(event.get("recurringEventId") or event.get("id") or "")
        self._delete_single(calendar_id, master_id)

    def _delete_following(
        self, calendar_id: str, event: dict[str, Any]
    ) -> None:
        master = self._fetch_master(calendar_id, event)
        all_day = _event_all_day(master)
        master_start = (
            _event_start_date(master) if all_day else _event_start_dt(master)
        )
        occurrence_start = _occurrence_anchor(event)
        master_id = str(event.get("recurringEventId") or event.get("id") or "")
        if is_first_occurrence(master_start, occurrence_start):
            return self._delete_single(calendar_id, master_id)

        truncated = truncate(
            master.get("recurrence") or [],
            occurrence_start,
            all_day,
            master_start=master_start,
        )
        if truncated is None:
            return self._delete_single(calendar_id, master_id)
        self._get_service().events().patch(
            calendarId=calendar_id,
            eventId=master_id,
            body={"recurrence": truncated},
        ).execute()


def _event_body(
    payload: dict[str, Any], existing: dict[str, Any] | None = None
) -> dict[str, Any]:
    """Build a Google Calendar event body from an editor payload."""
    all_day = _payload_all_day(payload)
    start_date = _payload_date(payload.get("start"))
    if all_day:
        end_date = _payload_date(payload.get("end") or payload.get("start"))
        if end_date < start_date:
            end_date = start_date
        body: dict[str, Any] = {
            "start": {"date": start_date.isoformat()},
            "end": {"date": (end_date + timedelta(days=1)).isoformat()},
        }
    else:
        body = {
            "start": _payload_timed(payload.get("start")),
            "end": _payload_timed(payload.get("end")),
        }

    for key in ("summary", "location", "description"):
        value = payload.get(key)
        if value is not None:
            body[key] = str(value)

    mode = str(payload.get("recurrence_mode") or "none").lower()
    if mode == "replace":
        rrule = spec_to_rrule(
            _payload_recurrence_spec(payload),
            start_date,
            all_day=all_day,
        )
        if rrule:
            body["recurrence"] = [f"RRULE:{rrule}"]
    elif mode == "preserve":
        recurrence = (existing or {}).get("recurrence") or []
        if recurrence:
            body["recurrence"] = list(recurrence)

    return body


def _payload_all_day(payload: dict[str, Any]) -> bool:
    value = payload.get("allDay")
    if value is not None:
        return bool(value)
    start = payload.get("start")
    return isinstance(start, dict) and "date" in start


def _payload_date(raw: Any) -> date:
    if isinstance(raw, dict):
        text = raw.get("date") or raw.get("dateTime")
    else:
        text = raw
    if not text:
        raise ValueError("event date is required")
    value = str(text)
    try:
        return datetime.fromisoformat(value.replace("Z", "+00:00")).date()
    except ValueError as exc:
        raise ValueError(f"invalid event date: {value}") from exc


def _payload_timed(raw: Any) -> dict[str, str]:
    if not isinstance(raw, dict):
        raise ValueError("event start and end must be objects")
    result: dict[str, str] = {}
    date_time = raw.get("dateTime")
    if date_time:
        value = str(date_time)
        try:
            parsed = datetime.fromisoformat(value.replace("Z", "+00:00"))
        except ValueError:
            result["dateTime"] = value
        else:
            if parsed.tzinfo is None:
                value = parsed.astimezone().isoformat()
            result["dateTime"] = value
    else:
        raise ValueError("event dateTime is required")
    if raw.get("timeZone"):
        result["timeZone"] = str(raw["timeZone"])
    return result


def _payload_recurrence_spec(payload: dict[str, Any]) -> RecurrenceSpec:
    raw = payload.get("recurrence_spec") or {}
    if not isinstance(raw, dict):
        raise ValueError("recurrence_spec must be an object")
    allowed = {"frequency", "interval", "weekdays", "end_type", "until", "count"}
    data = {key: value for key, value in raw.items() if key in allowed}
    data.setdefault("frequency", "NONE")
    if data.get("weekdays") is not None:
        data["weekdays"] = tuple(data["weekdays"])
    return RecurrenceSpec(**data)


def _is_recurring_event(raw: dict[str, Any] | None) -> bool:
    if not raw:
        return False
    return bool(raw.get("recurrence")) or bool(raw.get("recurringEventId"))


def _normalized_scope(scope: Any) -> str:
    value = str(scope or "single").lower()
    if value not in {"single", "following", "all"}:
        raise ValueError("scope must be single, following, or all")
    return value


def _recurrence_mode(payload: dict[str, Any]) -> str:
    return str(payload.get("recurrence_mode") or "none").lower()


def _event_all_day(event: dict[str, Any] | None) -> bool:
    start = (event or {}).get("start")
    return isinstance(start, dict) and "date" in start


def _event_start_date(event: dict[str, Any]) -> date:
    return _event_start_date_from_start((event or {}).get("start") or {})


def _event_start_dt(event: dict[str, Any]) -> datetime:
    start = (event or {}).get("start") or {}
    date_time = start.get("dateTime")
    if date_time:
        value = str(date_time)
        try:
            parsed = datetime.fromisoformat(value.replace("Z", "+00:00"))
        except ValueError as exc:
            raise ValueError(f"invalid event dateTime: {value}") from exc
        if parsed.tzinfo is None:
            parsed = parsed.astimezone()
        return parsed
    return datetime.combine(_event_start_date(event), time.min)


def _occurrence_anchor(event: dict[str, Any]) -> datetime | date:
    """Return the series position, preferring ``originalStartTime``."""
    original = (event or {}).get("originalStartTime")
    if isinstance(original, dict) and (
        original.get("date") or original.get("dateTime")
    ):
        if original.get("date"):
            return _event_start_date_from_start(original)
        return _event_start_dt({"start": original})
    return _event_start_date(event) if _event_all_day(event) else _event_start_dt(event)


def _instance_was_moved(event: dict[str, Any]) -> bool:
    """Return True when a recurring instance's current start is an exception."""
    original = (event or {}).get("originalStartTime")
    if not isinstance(original, dict):
        return False
    if not (original.get("date") or original.get("dateTime")):
        return False
    if original.get("date") or _event_all_day(event):
        return _event_start_date_from_start(original) != _event_start_date(event)
    try:
        return _event_start_dt({"start": original}) != _event_start_dt(event)
    except ValueError:
        return True


def _payload_start_dt(raw: Any) -> datetime:
    if not isinstance(raw, dict) or not raw.get("dateTime"):
        raise ValueError("event dateTime is required")
    value = str(raw["dateTime"])
    try:
        parsed = datetime.fromisoformat(value.replace("Z", "+00:00"))
    except ValueError as exc:
        raise ValueError(f"invalid event dateTime: {value}") from exc
    if parsed.tzinfo is None:
        parsed = parsed.astimezone()
    return parsed


def _timed_value(value: datetime, raw: Any) -> dict[str, str]:
    result = {"dateTime": value.isoformat()}
    time_zone = raw.get("timeZone") if isinstance(raw, dict) else None
    if time_zone:
        result["timeZone"] = str(time_zone)
    return result


def _payload_on_date(
    payload: dict[str, Any], target_date: date
) -> dict[str, Any]:
    """Shift a payload's start/end onto ``target_date``, keeping its duration."""
    shifted = dict(payload)
    if _payload_all_day(payload):
        start_date = _payload_date(payload.get("start"))
        end_date = _payload_date(payload.get("end") or payload.get("start"))
        duration = max((end_date - start_date).days, 0)
        shifted["start"] = {"date": target_date.isoformat()}
        shifted["end"] = {
            "date": (target_date + timedelta(days=duration)).isoformat()
        }
        return shifted

    start = _payload_start_dt(payload.get("start"))
    end = _payload_start_dt(payload.get("end") or payload.get("start"))
    duration = end - start
    new_start = start.replace(
        year=target_date.year,
        month=target_date.month,
        day=target_date.day,
    )
    new_end = new_start + duration
    shifted["start"] = _timed_value(new_start, payload.get("start"))
    shifted["end"] = _timed_value(
        new_end, payload.get("end") or payload.get("start")
    )
    return shifted


def _with_master_fallbacks(
    body: dict[str, Any],
    payload: dict[str, Any],
    master: dict[str, Any],
) -> dict[str, Any]:
    for key in ("summary", "location", "description"):
        if key not in payload and master.get(key):
            body[key] = str(master[key])
    return body


def _reanchor_recurrence(
    recurrence: list[str], new_start: date
) -> list[str]:
    """Re-anchor weekly/monthly/yearly rules to ``new_start``'s date."""
    result: list[str] = []
    for line in recurrence:
        if line.upper().startswith("RRULE:"):
            body = line.split(":", 1)[1]
            result.append("RRULE:" + _reanchor_rrule(body, new_start))
        else:
            result.append(line)
    return result


def _reanchor_rrule(body: str, new_start: date) -> str:
    parts = [part for part in body.split(";") if part]
    frequency = ""
    for part in parts:
        if part.upper().startswith("FREQ="):
            frequency = part.split("=", 1)[1].upper()
            break

    if frequency == "WEEKLY":
        weekday = ("MO", "TU", "WE", "TH", "FR", "SA", "SU")[
            new_start.weekday()
        ]
        _replace_rrule_part(parts, "BYDAY=", f"BYDAY={weekday}")
    elif frequency == "MONTHLY":
        _replace_rrule_part(
            parts, "BYMONTHDAY=", f"BYMONTHDAY={new_start.day}"
        )
    elif frequency == "YEARLY":
        _replace_rrule_part(parts, "BYMONTH=", f"BYMONTH={new_start.month}")
        _replace_rrule_part(
            parts, "BYMONTHDAY=", f"BYMONTHDAY={new_start.day}"
        )
    return ";".join(parts)


def _replace_rrule_part(parts: list[str], prefix: str, value: str) -> None:
    for index, part in enumerate(parts):
        if part.upper().startswith(prefix):
            parts[index] = value
            return
    parts.append(value)


def _local_midnight(day: date) -> str:
    return datetime.combine(day, time.min).astimezone().isoformat()


def _event_start_date_from_start(start_raw: dict[str, Any]) -> date:
    if not isinstance(start_raw, dict):
        return date.today()
    date_text = start_raw.get("date")
    if date_text:
        try:
            return date.fromisoformat(str(date_text))
        except ValueError:
            return date.today()
    date_time = start_raw.get("dateTime")
    if date_time:
        try:
            return datetime.fromisoformat(str(date_time)).date()
        except ValueError:
            pass
    return date.today()


def _normalize_event_time(raw: Any) -> dict[str, str]:
    if not isinstance(raw, dict):
        return {"dateTime": "", "timeZone": ""}
    if "date" in raw:
        return {"date": str(raw.get("date") or "")}
    return {
        "dateTime": str(raw.get("dateTime") or ""),
        "timeZone": str(raw.get("timeZone") or ""),
    }


def _normalize_original_start(raw: Any) -> str | None:
    if isinstance(raw, dict):
        raw = raw.get("date") or raw.get("dateTime")
    return str(raw) if raw else None


def _event_text(
    raw: dict[str, Any], master: dict[str, Any] | None, key: str
) -> str:
    value = raw.get(key)
    if not value and master is not None:
        value = master.get(key)
    return str(value) if value else ""


def _is_hidden_event(raw: dict[str, Any]) -> bool:
    if raw.get("status") == "cancelled":
        return True
    for attendee in raw.get("attendees") or []:
        if attendee.get("self") and attendee.get("responseStatus") == "declined":
            return True
    return False
