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
from .recurrence import rrule_from_recurrence, spec_from_rrule, summarize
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
    recurrence: list[str] = []
    if recurring_event_id and master:
        recurrence = [str(line) for line in (master.get("recurrence") or [])]

    rrule = rrule_from_recurrence(recurrence)
    start_date = _event_start_date(start_raw)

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
                        masters[key] = self._fetch_master(service, key)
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

    def _fetch_master(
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


def _local_midnight(day: date) -> str:
    return datetime.combine(day, time.min).astimezone().isoformat()


def _event_start_date(start_raw: dict[str, Any]) -> date:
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
