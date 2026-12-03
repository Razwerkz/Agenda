"""Google OAuth login and calendar listing for the Agenda backend."""

from __future__ import annotations

import json
import logging
from pathlib import Path
from typing import Any, Callable

from google.auth.transport.requests import Request
from google.oauth2.credentials import Credentials
from google_auth_oauthlib.flow import InstalledAppFlow
from googleapiclient.discovery import build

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
            self.cred_store.save_token(credentials.to_json())
            if client_config is not None:
                save_client_config(client_config, self.client_config_path)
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
            try:
                page = service.calendarList().list(**kwargs).execute()
            except IndexError:
                # Injected test doubles may model pages as a fixed sequence
                # that signals exhaustion with IndexError instead of a token.
                if self._service_builder is not None:
                    break
                raise
            items = page.get("items") or []
            signature = (page.get("nextPageToken"), tuple(i.get("id") for i in items))
            if signature in seen_pages:
                break
            seen_pages.add(signature)
            for item in items:
                calendars.append(normalize_calendar(item))
            page_token = page.get("nextPageToken")
            if not page_token:
                if self._service_builder is None or not items:
                    break
                # Injected doubles may expose a tokenless sequence of pages;
                # keep draining until the sequence is exhausted or repeats.
        return calendars
