"""Local HTTP server for the Agenda backend."""

from __future__ import annotations

import argparse
import json
import logging
import threading
from datetime import date, datetime
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from typing import Any
from urllib.parse import urlsplit

from . import __version__
from .grid import month_grid_range
from .moon import phase_map
from .storage import CacheStore, CredentialStore

logger = logging.getLogger("agenda.server")


class AgendaApp:
    """Application state and operations exposed by the HTTP routes."""

    def __init__(self, cred_store, cache_store, calendar_service):
        self.cred_store = cred_store
        self.cache_store = cache_store
        self.calendar_service = calendar_service
        self._cache_lock = threading.Lock()
        self._sync_lock = threading.Lock()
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

    def sync(self) -> dict[str, Any]:
        if self.calendar_service is None:
            raise RuntimeError("Calendar service unavailable")
        with self._sync_lock:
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
                self.cache_store.save(state)
            return state


class _AgendaHandler(BaseHTTPRequestHandler):
    app: AgendaApp

    def do_GET(self) -> None:
        try:
            self._route_get()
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
        else:
            self._send_json(404, {"error": "Not found"})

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
    calendar_service = CalendarService(cred_store)
    app = AgendaApp(cred_store, cache_store, calendar_service)
    server = make_server(args.host, args.port, app)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        server.server_close()


if __name__ == "__main__":
    main()
