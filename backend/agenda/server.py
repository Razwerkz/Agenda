"""Local HTTP server for the Agenda backend."""

from __future__ import annotations

import argparse
import json
import logging
import re
import threading
from datetime import date, datetime
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from typing import Any, Callable
from urllib.parse import parse_qs, unquote, urlsplit

from . import __version__
from .grid import month_grid_range
from .moon import phase_map
from .storage import CacheStore, CredentialStore

logger = logging.getLogger("agenda.server")

_EVENT_PATH = re.compile(r"^/api/events/([^/]+)/([^/]+)$")
_MAX_BODY_BYTES = 1024 * 1024
_LOOPBACK_HOSTS = {"127.0.0.1", "localhost", "::1"}
_EVENT_SCOPES = {"single", "following", "all"}


class AgendaApp:
    """Application state and operations exposed by the HTTP routes."""

    def __init__(self, cred_store, cache_store, calendar_service,
                 weather_service=None):
        self.cred_store = cred_store
        self.cache_store = cache_store
        self.calendar_service = calendar_service
        self.weather_service = weather_service
        self._cache_lock = threading.Lock()
        self._sync_condition = threading.Condition()
        self._syncing = False
        self._auth_generation = 0
        self.last_error: str | None = None

    def get_health(self) -> dict[str, str]:
        return {"status": "ok", "version": __version__}

    def get_state(self) -> dict[str, Any]:
        with self._cache_lock:
            state = self.cache_store.load()
        cached_range = state.get("range") or {}
        if not cached_range.get("start") or not cached_range.get("end"):
            start, end = month_grid_range(date.today())
            state["range"] = {"start": start.isoformat(), "end": end.isoformat()}
            state["moon_phases"] = phase_map(start, end)
        if self.calendar_service is None:
            state["auth"] = {"authenticated": False, "account": None}
        else:
            auth = dict(state.get("auth") or {})
            auth["authenticated"] = bool(self.calendar_service.is_authenticated())
            auth.setdefault("account", None)
            state["auth"] = auth
        return state

    def get_weather(
        self,
        provider: str,
        weather_location: str,
        astronomy_location: str,
        start: date,
        end: date,
    ) -> dict[str, Any]:
        if self.weather_service is None:
            raise RuntimeError("Weather service unavailable")
        return self.weather_service.get_forecast(
            provider, weather_location, astronomy_location, start, end
        )

    def sync(self) -> dict[str, Any]:
        if self.calendar_service is None:
            raise RuntimeError("Calendar service unavailable")
        # Serialize syncs, but release the coordination lock before Google I/O
        # so logout and cache reads never wait on a slow network call.
        with self._sync_condition:
            while self._syncing:
                self._sync_condition.wait()
            self._syncing = True
        try:
            with self._cache_lock:
                generation = self._auth_generation
            try:
                state = dict(self.calendar_service.fetch_state(date.today()))
            except Exception as exc:
                self.last_error = str(exc)
                raise
            self.last_error = None
            state["last_error"] = None
            if not state.get("last_sync"):
                state["last_sync"] = datetime.now().astimezone().isoformat(
                    timespec="seconds"
                )
            with self._cache_lock:
                if generation != self._auth_generation:
                    raise RuntimeError("Session changed during sync")
                self.cache_store.save(state)
            return state
        finally:
            with self._sync_condition:
                self._syncing = False
                self._sync_condition.notify_all()

    def login(self, client_config: dict[str, Any] | None = None) -> bool:
        if self.calendar_service is None:
            raise RuntimeError("Calendar service unavailable")
        authenticated = self.calendar_service.run_oauth_login(client_config)
        if authenticated:
            # A different account may now be active; never let old cached
            # data or a sync started under the previous token survive.
            with self._cache_lock:
                self._auth_generation += 1
                self.cache_store.clear()
        return authenticated

    def sign_out(self) -> None:
        """Clear credentials and cached data without waiting for a sync."""
        if self.calendar_service is None:
            raise RuntimeError("Calendar service unavailable")
        # No sync can start between clearing the token and clearing the cache,
        # and any sync already fetching will discard its stale result.
        with self._cache_lock:
            self.calendar_service.sign_out()
            self._auth_generation += 1
            self.cache_store.clear()


def _host_only(value: str | None) -> str:
    """Return the hostname from a Host/origin value without brackets or port."""
    text = (value or "").strip().lower()
    if text.startswith("["):
        end = text.find("]")
        return text[1:end] if end != -1 else ""
    if text.count(":") == 1:
        return text.split(":", 1)[0]
    return text


def _is_loopback_host(value: str | None) -> bool:
    return _host_only(value) in _LOOPBACK_HOSTS


def _is_loopback_origin(value: str | None) -> bool:
    if not value:
        return True
    parts = urlsplit(value)
    if parts.scheme not in ("http", "https"):
        return False
    return _is_loopback_host(parts.hostname)


class _AgendaHandler(BaseHTTPRequestHandler):
    app: AgendaApp

    def _security_error(self) -> tuple[int, str] | None:
        # The API is loopback-only. Require a loopback Host so DNS rebinding
        # cannot reach it, reject cross-site Origins, and require JSON so a
        # simple cross-site form POST cannot mutate state without a preflight.
        if not _is_loopback_host(self.headers.get("Host")):
            return 403, "Forbidden host"
        origin = self.headers.get("Origin")
        if not _is_loopback_origin(origin):
            return 403, "Forbidden origin"
        if self.command in ("POST", "PATCH", "DELETE"):
            content_type = (self.headers.get("Content-Type") or "").split(";", 1)[0]
            if content_type.strip().lower() != "application/json":
                return 415, "Content-Type must be application/json"
            try:
                length = int(self.headers.get("Content-Length") or 0)
            except (TypeError, ValueError):
                return 400, "Invalid Content-Length"
            if length > _MAX_BODY_BYTES:
                return 413, "Request body too large"
        return None

    def _reject_unsafe(self) -> bool:
        error = self._security_error()
        if error is None:
            return False
        status, message = error
        self._send_json(status, {"error": message})
        return True

    def do_GET(self) -> None:
        if self._reject_unsafe():
            return
        try:
            self._route_get()
        except Exception as exc:  # keep the JSON API well-formed on failures
            logger.exception("Request failed: %s", exc)
            self._send_json(
                500, {"error": "Internal server error", "detail": str(exc)}
            )

    def do_POST(self) -> None:
        if self._reject_unsafe():
            return
        try:
            self._route_post()
        except Exception as exc:  # keep the JSON API well-formed on failures
            logger.exception("Request failed: %s", exc)
            self._send_json(
                500, {"error": "Internal server error", "detail": str(exc)}
            )

    def do_PATCH(self) -> None:
        if self._reject_unsafe():
            return
        try:
            self._route_patch()
        except Exception as exc:  # keep the JSON API well-formed on failures
            logger.exception("Request failed: %s", exc)
            self._send_json(
                500, {"error": "Internal server error", "detail": str(exc)}
            )

    def do_DELETE(self) -> None:
        if self._reject_unsafe():
            return
        try:
            self._route_delete()
        except Exception as exc:  # keep the JSON API well-formed on failures
            logger.exception("Request failed: %s", exc)
            self._send_json(
                500, {"error": "Internal server error", "detail": str(exc)}
            )

    def _route_get(self) -> None:
        path = urlsplit(self.path).path
        if path == "/api/health":
            self._send_json(200, self.app.get_health())
        elif path == "/api/state":
            self._send_json(200, self.app.get_state())
        elif path == "/api/weather":
            self._handle_weather()
        else:
            self._send_json(404, {"error": "Not found"})

    def _handle_weather(self) -> None:
        query = parse_qs(urlsplit(self.path).query)

        def first(name: str, default: str = "") -> str:
            values = query.get(name) or []
            return values[0] if values else default

        weather_location = first("weather_location").strip()
        if not weather_location:
            self._send_json(400, {"error": "weather_location is required"})
            return
        provider = first("provider", "open-meteo").strip() or "open-meteo"
        astronomy_location = first("astronomy_location", weather_location).strip()
        default_start, default_end = month_grid_range(date.today())
        try:
            start = date.fromisoformat(first("start", default_start.isoformat()))
            end = date.fromisoformat(first("end", default_end.isoformat()))
        except ValueError:
            self._send_json(400, {"error": "start and end must be ISO dates"})
            return
        try:
            result = self.app.get_weather(
                provider, weather_location, astronomy_location, start, end
            )
        except ValueError as exc:
            self._send_json(400, {"error": str(exc) or "Invalid weather request"})
            return
        except Exception as exc:
            self._send_json(502, {"error": str(exc) or "Weather fetch failed"})
            return
        self._send_json(200, result)

    def _route_post(self) -> None:
        path = urlsplit(self.path).path
        if path not in (
            "/api/sync",
            "/api/auth/login",
            "/api/auth/logout",
            "/api/events",
        ):
            self._send_json(404, {"error": "Not found"})
            return
        try:
            payload = self._read_json_body()
        except ValueError as exc:
            self._send_json(400, {"error": str(exc)})
            return

        if path == "/api/events":
            self._handle_create_event(payload)
        elif path == "/api/sync":
            try:
                state = self.app.sync()
            except Exception as exc:
                self._send_json(502, {"error": str(exc) or "Sync failed"})
                return
            self._send_json(200, state)
        elif path == "/api/auth/login":
            client_config = payload.get("client_config")
            if client_config is not None and not isinstance(client_config, dict):
                self._send_json(400, {"error": "client_config must be an object"})
                return
            try:
                authenticated = self.app.login(client_config)
            except Exception as exc:
                self._send_json(502, {"error": str(exc) or "Login failed"})
                return
            if not authenticated:
                self._send_json(502, {"error": "Google authentication failed"})
                return
            self._send_json(200, {"authenticated": True})
        else:
            try:
                self.app.sign_out()
            except Exception as exc:
                self._send_json(502, {"error": str(exc) or "Sign out failed"})
                return
            self._send_json(200, {"authenticated": False})

    def _route_patch(self) -> None:
        event_path = _event_path(urlsplit(self.path).path)
        if event_path is None:
            self._send_json(404, {"error": "Not found"})
            return
        calendar_id, event_id = event_path
        try:
            payload = self._read_json_body()
        except ValueError as exc:
            self._send_json(400, {"error": str(exc)})
            return

        event = payload.get("event")
        if not isinstance(event, dict):
            self._send_json(400, {"error": "event must be an object"})
            return
        event = dict(event)
        scope = payload.get("scope", event.get("scope", "single"))
        if not isinstance(scope, str) or scope not in _EVENT_SCOPES:
            self._send_json(
                400, {"error": "scope must be single, following, or all"}
            )
            return
        event["scope"] = scope
        if "targetCalendarId" in payload:
            event["targetCalendarId"] = payload["targetCalendarId"]

        self._run_mutation(
            lambda: self.app.calendar_service.update_event(
                calendar_id, event_id, event
            ),
            "Update failed",
        )

    def _route_delete(self) -> None:
        event_path = _event_path(urlsplit(self.path).path)
        if event_path is None:
            self._send_json(404, {"error": "Not found"})
            return
        calendar_id, event_id = event_path
        try:
            payload = self._read_json_body()
        except ValueError as exc:
            self._send_json(400, {"error": str(exc)})
            return

        scope = payload.get("scope")
        if scope is None:
            query = parse_qs(urlsplit(self.path).query)
            values = query.get("scope") or []
            scope = values[0] if values else "single"
        if not isinstance(scope, str) or scope not in _EVENT_SCOPES:
            self._send_json(
                400, {"error": "scope must be single, following, or all"}
            )
            return

        self._run_mutation(
            lambda: self.app.calendar_service.delete_event(
                calendar_id, event_id, scope
            ),
            "Delete failed",
        )

    def _handle_create_event(self, payload: dict[str, Any]) -> None:
        calendar_id = payload.get("calendarId")
        event = payload.get("event")
        if not isinstance(calendar_id, str) or not calendar_id:
            self._send_json(400, {"error": "calendarId is required"})
            return
        if not isinstance(event, dict):
            self._send_json(400, {"error": "event must be an object"})
            return
        self._run_mutation(
            lambda: self.app.calendar_service.create_event(
                calendar_id, dict(event)
            ),
            "Create failed",
        )

    def _run_mutation(
        self, operation: Callable[[], Any], fallback_error: str
    ) -> None:
        try:
            operation()
        except ValueError as exc:
            self._send_json(400, {"error": str(exc) or fallback_error})
        except Exception as exc:
            self._send_json(502, {"error": str(exc) or fallback_error})
        else:
            self._send_json(200, {"ok": True})

    def _read_json_body(self) -> dict[str, Any]:
        try:
            length = int(self.headers.get("Content-Length") or 0)
        except (TypeError, ValueError) as exc:
            raise ValueError("Invalid Content-Length") from exc
        if length > _MAX_BODY_BYTES:
            raise ValueError("Request body too large")
        if length <= 0:
            return {}
        raw = self.rfile.read(length)
        if not raw.strip():
            return {}
        try:
            payload = json.loads(raw)
        except (UnicodeDecodeError, ValueError) as exc:
            raise ValueError("Invalid JSON body") from exc
        if not isinstance(payload, dict):
            raise ValueError("JSON body must be an object")
        return payload

    def _send_json(self, status: int, payload: dict[str, Any]) -> None:
        body = json.dumps(payload, ensure_ascii=False).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)
        self.wfile.flush()

    def log_message(self, format: str, *args: Any) -> None:
        logger.debug("%s - %s", self.address_string(), format % args)


def _event_path(path: str) -> tuple[str, str] | None:
    match = _EVENT_PATH.match(path)
    if match is None:
        return None
    return unquote(match.group(1)), unquote(match.group(2))


def make_server(host: str, port: int, app: AgendaApp) -> ThreadingHTTPServer:
    class Handler(_AgendaHandler):
        def __init__(self, *args, **kwargs):
            self.app = app
            super().__init__(*args, **kwargs)

    return ThreadingHTTPServer((host, port), Handler)


def main() -> None:
    parser = argparse.ArgumentParser(prog="agenda-backend")
    parser.add_argument("--host", default="127.0.0.1")
    parser.add_argument("--port", type=int, default=49153)
    args = parser.parse_args()

    # Imported lazily so the core server stays testable before OAuth exists.
    from .calendar_service import CalendarService

    cred_store = CredentialStore()
    cache_store = CacheStore()
    from .weather import WeatherService

    calendar_service = CalendarService(cred_store)
    weather_service = WeatherService()
    app = AgendaApp(
        cred_store, cache_store, calendar_service, weather_service=weather_service
    )
    server = make_server(args.host, args.port, app)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        server.server_close()


if __name__ == "__main__":
    main()
