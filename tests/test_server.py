import http.client
import json
import threading
from datetime import date
from agenda.grid import month_grid_range
from agenda.server import AgendaApp, make_server
from agenda.storage import CacheStore, CredentialStore


def _start(app):
    server = make_server("127.0.0.1", 0, app)
    thread = threading.Thread(target=server.serve_forever, daemon=True)
    thread.start()
    return server, thread


def _get(server, path):
    conn = http.client.HTTPConnection("127.0.0.1", server.server_port, timeout=5)
    conn.request("GET", path)
    response = conn.getresponse()
    return response.status, json.loads(response.read())


def _post(server, path, payload=None, raw=None):
    conn = http.client.HTTPConnection("127.0.0.1", server.server_port, timeout=5)
    if raw is not None:
        body = raw
    elif payload is not None:
        body = json.dumps(payload).encode("utf-8")
    else:
        body = b""
    conn.request(
        "POST", path, body=body, headers={"Content-Type": "application/json"}
    )
    response = conn.getresponse()
    data = response.read()
    return response.status, json.loads(data) if data else None


class FakeCalendarService:
    def __init__(self, state=None, fetch_error=None, login_result=True):
        self.state = state
        self.fetch_error = fetch_error
        self.login_result = login_result
        self.fetch_calls = []
        self.login_calls = []
        self.logout_calls = 0
        self.authenticated = True

    def is_authenticated(self):
        return self.authenticated

    def fetch_state(self, today):
        self.fetch_calls.append(today)
        if self.fetch_error is not None:
            raise self.fetch_error
        return dict(self.state or {})

    def run_oauth_login(self, client_config=None):
        self.login_calls.append(client_config)
        return self.login_result

    def sign_out(self):
        self.logout_calls += 1
        self.authenticated = False


def test_health_and_default_state(tmp_path):
    app = AgendaApp(CredentialStore("test"), CacheStore(tmp_path / "cache.json"), None)
    server, thread = _start(app)
    try:
        status, body = _get(server, "/api/health")
        assert status == 200 and body["status"] == "ok"
        status, body = _get(server, "/api/state")
        assert status == 200
        assert body["events"] == []
        assert body["auth"]["authenticated"] is False
    finally:
        server.shutdown(); thread.join()


def test_state_without_cached_range_uses_current_month_grid(tmp_path):
    app = AgendaApp(CredentialStore("test"), CacheStore(tmp_path / "cache.json"), None)
    server, thread = _start(app)
    try:
        status, body = _get(server, "/api/state")
        assert status == 200
        expected_start, _ = month_grid_range(date.today())
        assert body["range"]["start"] == expected_start.isoformat()
        assert len(body["moon_phases"]) in (35, 42)
    finally:
        server.shutdown(); thread.join()


def test_unknown_route_is_404(tmp_path):
    app = AgendaApp(CredentialStore("test"), CacheStore(tmp_path / "cache.json"), None)
    server, thread = _start(app)
    try:
        status, _ = _get(server, "/api/nope")
        assert status == 404
    finally:
        server.shutdown(); thread.join()


def _sync_state():
    return {
        "calendars": [{"id": "primary", "summary": "Test"}],
        "events": [{"id": "e1", "summary": "Synced event"}],
        "range": {"start": "2026-11-29", "end": "2027-01-02"},
        "moon_phases": {"2026-11-29": "new"},
        "auth": {"authenticated": True, "account": "Test"},
        "last_sync": "2026-12-03T10:00:00-05:00",
        "last_error": None,
    }


def test_post_sync_fetches_state_and_stores_cache(tmp_path):
    cache = CacheStore(tmp_path / "cache.json")
    fake_service = FakeCalendarService(state=_sync_state())
    app = AgendaApp(CredentialStore("test"), cache, fake_service)
    server, thread = _start(app)
    try:
        status, body = _post(server, "/api/sync", {})
    finally:
        server.shutdown(); thread.join()

    assert status == 200
    assert body["events"] == [{"id": "e1", "summary": "Synced event"}]
    assert body["last_error"] is None
    assert len(fake_service.fetch_calls) == 1
    cached = cache.load()
    assert cached["events"] == [{"id": "e1", "summary": "Synced event"}]
    assert cached["auth"] == {"authenticated": True, "account": "Test"}


def test_post_sync_error_returns_502_and_preserves_cache(tmp_path):
    cache = CacheStore(tmp_path / "cache.json")
    cache.save({"events": [{"id": "old"}], "auth": {"authenticated": True, "account": "Old"}})
    fake_service = FakeCalendarService(fetch_error=RuntimeError("Google is down"))
    app = AgendaApp(CredentialStore("test"), cache, fake_service)
    server, thread = _start(app)
    try:
        status, body = _post(server, "/api/sync", {})
    finally:
        server.shutdown(); thread.join()

    assert status == 502
    assert "Google is down" in body["error"]
    assert app.last_error == "Google is down"
    cached = cache.load()
    assert cached["events"] == [{"id": "old"}]
    assert cached["auth"] == {"authenticated": True, "account": "Old"}


def test_post_auth_login_and_logout_call_service(tmp_path):
    fake_service = FakeCalendarService(state=_sync_state())
    app = AgendaApp(
        CredentialStore("test"), CacheStore(tmp_path / "cache.json"), fake_service
    )
    server, thread = _start(app)
    try:
        client_config = {"installed": {"client_id": "abc"}}
        status, body = _post(
            server, "/api/auth/login", {"client_config": client_config}
        )
        assert status == 200
        assert body == {"authenticated": True}
        assert fake_service.login_calls == [client_config]

        status, body = _post(server, "/api/auth/logout", {})
    finally:
        server.shutdown(); thread.join()

    assert status == 200
    assert body == {"authenticated": False}
    assert fake_service.logout_calls == 1


def test_post_auth_login_failure_returns_502(tmp_path):
    fake_service = FakeCalendarService(login_result=False)
    app = AgendaApp(
        CredentialStore("test"), CacheStore(tmp_path / "cache.json"), fake_service
    )
    server, thread = _start(app)
    try:
        status, body = _post(server, "/api/auth/login", {})
    finally:
        server.shutdown(); thread.join()

    assert status == 502
    assert "error" in body
    assert fake_service.login_calls == [None]


def test_post_invalid_json_returns_400_and_unknown_path_404(tmp_path):
    fake_service = FakeCalendarService(state=_sync_state())
    app = AgendaApp(
        CredentialStore("test"), CacheStore(tmp_path / "cache.json"), fake_service
    )
    server, thread = _start(app)
    try:
        status, body = _post(server, "/api/auth/login", raw=b"{not json")
        assert status == 400
        assert "error" in body

        status, body = _post(server, "/api/nope", {})
        assert status == 404
        assert "error" in body
    finally:
        server.shutdown(); thread.join()
