import http.client
import json
import threading
import time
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


def _request(server, method, path, payload=None, raw=None):
    conn = http.client.HTTPConnection("127.0.0.1", server.server_port, timeout=5)
    if raw is not None:
        body = raw
    elif payload is not None:
        body = json.dumps(payload).encode("utf-8")
    else:
        body = b""
    conn.request(
        method, path, body=body, headers={"Content-Type": "application/json"}
    )
    response = conn.getresponse()
    data = response.read()
    return response.status, json.loads(data) if data else None


def _post(server, path, payload=None, raw=None):
    return _request(server, "POST", path, payload=payload, raw=raw)


def _patch(server, path, payload=None, raw=None):
    return _request(server, "PATCH", path, payload=payload, raw=raw)


def _delete(server, path, payload=None):
    return _request(server, "DELETE", path, payload=payload)


def _request_with_headers(server, method, path, headers, body=b""):
    conn = http.client.HTTPConnection("127.0.0.1", server.server_port, timeout=5)
    conn.request(method, path, body=body, headers=headers)
    response = conn.getresponse()
    data = response.read()
    return response.status, json.loads(data) if data else None


class FakeCalendarService:
    def __init__(
        self,
        state=None,
        fetch_error=None,
        login_result=True,
        mutation_error=None,
    ):
        self.state = state
        self.fetch_error = fetch_error
        self.login_result = login_result
        self.mutation_error = mutation_error
        self.fetch_calls = []
        self.login_calls = []
        self.logout_calls = 0
        self.create_calls = []
        self.update_calls = []
        self.delete_calls = []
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

    def create_event(self, calendar_id, payload):
        if self.mutation_error is not None:
            raise self.mutation_error
        self.create_calls.append((calendar_id, payload))
        return {"id": "created"}

    def update_event(self, calendar_id, event_id, payload):
        if self.mutation_error is not None:
            raise self.mutation_error
        self.update_calls.append((calendar_id, event_id, payload))
        return {"id": event_id}

    def delete_event(self, calendar_id, event_id, scope="single"):
        if self.mutation_error is not None:
            raise self.mutation_error
        self.delete_calls.append((calendar_id, event_id, scope))


class FakeWeatherService:
    def __init__(self, result=None, error=None):
        self.result = result or {"provider": "open-meteo", "days": {}}
        self.error = error
        self.calls = []

    def get_forecast(self, provider, weather_location, astronomy_location, start, end):
        self.calls.append(
            (provider, weather_location, astronomy_location, start, end)
        )
        if self.error is not None:
            raise self.error
        return self.result


class BlockingCalendarService(FakeCalendarService):
    """Holds a sync inside fetch_state until the test releases it."""

    def __init__(self, *args, **kwargs):
        super().__init__(*args, **kwargs)
        self.entered = threading.Event()
        self.release = threading.Event()

    def fetch_state(self, today):
        self.fetch_calls.append(today)
        self.entered.set()
        self.release.wait(timeout=5)
        return dict(self.state or {})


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


def test_rejects_foreign_host_header(tmp_path):
    app = AgendaApp(CredentialStore("test"), CacheStore(tmp_path / "cache.json"), None)
    server, thread = _start(app)
    try:
        status, body = _request_with_headers(
            server, "GET", "/api/state", {"Host": "evil.example"}
        )
        assert status == 403
        assert body == {"error": "Forbidden host"}
        status, _ = _request_with_headers(
            server, "POST", "/api/events",
            {"Host": "evil.example", "Content-Type": "application/json"}, b"{}"
        )
        assert status == 403
    finally:
        server.shutdown(); thread.join()


def test_rejects_cross_site_origin(tmp_path):
    app = AgendaApp(CredentialStore("test"), CacheStore(tmp_path / "cache.json"), None)
    server, thread = _start(app)
    try:
        status, body = _request_with_headers(
            server, "GET", "/api/state", {"Origin": "http://evil.example"}
        )
        assert status == 403
        assert body == {"error": "Forbidden origin"}
        status, _ = _request_with_headers(
            server, "GET", "/api/state", {"Origin": "null"}
        )
        assert status == 403
        origin = "http://127.0.0.1:" + str(server.server_port)
        status, body = _request_with_headers(
            server, "GET", "/api/state", {"Origin": origin}
        )
        assert status == 200
        assert body["auth"]["authenticated"] is False
    finally:
        server.shutdown(); thread.join()


def test_state_changing_requests_require_json_content_type(tmp_path):
    fake_service = FakeCalendarService(state=_sync_state())
    app = AgendaApp(
        CredentialStore("test"), CacheStore(tmp_path / "cache.json"), fake_service
    )
    server, thread = _start(app)
    try:
        status, body = _request_with_headers(
            server, "POST", "/api/auth/logout", {}
        )
        assert status == 415
        assert "application/json" in body["error"]
        status, _ = _request_with_headers(
            server, "POST", "/api/auth/logout",
            {"Content-Type": "application/x-www-form-urlencoded"}
        )
        assert status == 415
        status, body = _request_with_headers(
            server, "POST", "/api/auth/logout",
            {"Content-Type": "application/json; charset=utf-8"}
        )
        assert status == 200
        assert body == {"authenticated": False}
    finally:
        server.shutdown(); thread.join()


def test_rejects_oversized_request_body(tmp_path):
    app = AgendaApp(CredentialStore("test"), CacheStore(tmp_path / "cache.json"), None)
    server, thread = _start(app)
    try:
        status, body = _request_with_headers(
            server, "POST", "/api/sync",
            {
                "Content-Type": "application/json",
                "Content-Length": str(1024 * 1024 + 1),
            },
        )
        assert status == 413
        assert body == {"error": "Request body too large"}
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


def test_weather_route_uses_provider_and_range(tmp_path):
    weather = FakeWeatherService({
        "provider": "open-meteo",
        "days": {"2026-12-06": {"high": 52, "low": 38}}
    })
    app = AgendaApp(
        CredentialStore("test"), CacheStore(tmp_path / "cache.json"), None,
        weather_service=weather
    )
    server, thread = _start(app)
    try:
        status, body = _get(
            server,
            "/api/weather?weather_location=Louisville&astronomy_location=Frankfort"
            "&start=2026-12-06&end=2026-12-07"
        )
    finally:
        server.shutdown(); thread.join()
    assert status == 200
    assert body["days"]["2026-12-06"]["high"] == 52
    assert weather.calls == [
        ("open-meteo", "Louisville", "Frankfort", date(2026, 12, 6),
         date(2026, 12, 7))
    ]


def test_weather_route_requires_location_and_reports_provider_errors(tmp_path):
    app = AgendaApp(
        CredentialStore("test"), CacheStore(tmp_path / "cache.json"), None,
        weather_service=FakeWeatherService(error=RuntimeError("upstream down"))
    )
    server, thread = _start(app)
    try:
        status, body = _get(server, "/api/weather")
        assert status == 400
        assert "weather_location" in body["error"]
        status, body = _get(server, "/api/weather?weather_location=Louisville")
        assert status == 502
        assert body == {"error": "upstream down"}
    finally:
        server.shutdown(); thread.join()


def test_sign_out_clears_cached_calendars_and_events(tmp_path):
    cache = CacheStore(tmp_path / "cache.json")
    cache.save(_sync_state())
    fake_service = FakeCalendarService(state=_sync_state())
    app = AgendaApp(CredentialStore("test"), cache, fake_service)
    server, thread = _start(app)
    try:
        status, body = _post(server, "/api/auth/logout", {})
        state_status, state = _get(server, "/api/state")
    finally:
        server.shutdown(); thread.join()

    assert status == 200
    assert body == {"authenticated": False}
    assert fake_service.logout_calls == 1
    assert state_status == 200
    assert state["calendars"] == []
    assert state["events"] == []
    assert state["auth"]["authenticated"] is False
    # The signed-out grid still receives the current date range and moons.
    assert state["range"]["start"] is not None
    assert state["moon_phases"] != {}


def test_sign_out_does_not_wait_for_an_in_flight_sync(tmp_path):
    cache = CacheStore(tmp_path / "cache.json")
    fake_service = BlockingCalendarService(state=_sync_state())
    app = AgendaApp(CredentialStore("test"), cache, fake_service)
    server, thread = _start(app)
    result = {}

    def run_sync():
        result["sync"] = _post(server, "/api/sync", {})

    worker = threading.Thread(target=run_sync)
    worker.start()
    try:
        assert fake_service.entered.wait(2), "sync never reached fetch_state"
        started = time.monotonic()
        status, body = _post(server, "/api/auth/logout", {})
        elapsed = time.monotonic() - started

        assert status == 200
        assert body == {"authenticated": False}
        # Logout must not wait for the blocked Google fetch.
        assert elapsed < 2.0

        fake_service.release.set()
        worker.join(5)
        assert not worker.is_alive()

        sync_status, sync_body = result["sync"]
        assert sync_status == 502
        assert "Session changed during sync" in sync_body["error"]

        state_status, state = _get(server, "/api/state")
        assert state_status == 200
        assert state["events"] == []
        assert state["calendars"] == []
    finally:
        fake_service.release.set()
        worker.join(5)
        server.shutdown(); thread.join()


def test_login_clears_the_previous_cache(tmp_path):
    cache = CacheStore(tmp_path / "cache.json")
    cache.save(_sync_state())
    fake_service = FakeCalendarService(state=_sync_state())
    app = AgendaApp(CredentialStore("test"), cache, fake_service)
    server, thread = _start(app)
    try:
        status, body = _post(server, "/api/auth/login", {})
        state_status, state = _get(server, "/api/state")
    finally:
        server.shutdown(); thread.join()

    assert status == 200
    assert body == {"authenticated": True}
    assert state_status == 200
    assert state["events"] == []
    assert state["calendars"] == []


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


def _timed_event(summary="Lunch"):
    return {
        "summary": summary,
        "allDay": False,
        "start": {
            "dateTime": "2026-12-03T12:00:00-05:00",
            "timeZone": "America/New_York",
        },
        "end": {
            "dateTime": "2026-12-03T13:00:00-05:00",
            "timeZone": "America/New_York",
        },
        "recurrence_mode": "none",
    }


def test_post_events_creates_event(tmp_path):
    fake_service = FakeCalendarService(state=_sync_state())
    app = AgendaApp(
        CredentialStore("test"), CacheStore(tmp_path / "cache.json"), fake_service
    )
    server, thread = _start(app)
    try:
        event = _timed_event()
        status, body = _post(
            server, "/api/events", {"calendarId": "primary", "event": event}
        )
    finally:
        server.shutdown(); thread.join()

    assert status == 200
    assert body == {"ok": True}
    assert fake_service.create_calls == [("primary", event)]


def test_post_events_requires_calendar_and_event(tmp_path):
    fake_service = FakeCalendarService(state=_sync_state())
    app = AgendaApp(
        CredentialStore("test"), CacheStore(tmp_path / "cache.json"), fake_service
    )
    server, thread = _start(app)
    try:
        status, body = _post(server, "/api/events", {"event": _timed_event()})
        assert status == 400
        assert "error" in body

        status, body = _post(server, "/api/events", {"calendarId": "primary"})
        assert status == 400
        assert "error" in body
    finally:
        server.shutdown(); thread.join()

    assert fake_service.create_calls == []


def test_patch_event_decodes_path_and_passes_scope(tmp_path):
    fake_service = FakeCalendarService(state=_sync_state())
    app = AgendaApp(
        CredentialStore("test"), CacheStore(tmp_path / "cache.json"), fake_service
    )
    server, thread = _start(app)
    try:
        event = _timed_event("Updated lunch")
        status, body = _patch(
            server,
            "/api/events/team%40example.com/evt_123",
            {"event": event, "scope": "following"},
        )
    finally:
        server.shutdown(); thread.join()

    assert status == 200
    assert body == {"ok": True}
    assert len(fake_service.update_calls) == 1
    calendar_id, event_id, payload = fake_service.update_calls[0]
    assert calendar_id == "team@example.com"
    assert event_id == "evt_123"
    assert payload["summary"] == "Updated lunch"
    assert payload["scope"] == "following"


def test_patch_event_accepts_top_level_target_calendar(tmp_path):
    fake_service = FakeCalendarService(state=_sync_state())
    app = AgendaApp(
        CredentialStore("test"), CacheStore(tmp_path / "cache.json"), fake_service
    )
    server, thread = _start(app)
    try:
        status, body = _patch(
            server,
            "/api/events/primary/evt_123",
            {
                "event": _timed_event(),
                "scope": "single",
                "targetCalendarId": "work@example.com",
            },
        )
    finally:
        server.shutdown(); thread.join()

    assert status == 200
    assert body == {"ok": True}
    assert fake_service.update_calls[0][2]["targetCalendarId"] == "work@example.com"


def test_delete_event_scope_from_query_and_body(tmp_path):
    fake_service = FakeCalendarService(state=_sync_state())
    app = AgendaApp(
        CredentialStore("test"), CacheStore(tmp_path / "cache.json"), fake_service
    )
    server, thread = _start(app)
    try:
        status, body = _delete(
            server, "/api/events/team%40example.com/evt_1?scope=all"
        )
        assert status == 200
        assert body == {"ok": True}

        status, body = _delete(
            server, "/api/events/primary/evt_2", {"scope": "following"}
        )
        assert status == 200
        assert body == {"ok": True}

        status, body = _delete(server, "/api/events/primary/evt_3")
        assert status == 200
        assert body == {"ok": True}
    finally:
        server.shutdown(); thread.join()

    assert fake_service.delete_calls == [
        ("team@example.com", "evt_1", "all"),
        ("primary", "evt_2", "following"),
        ("primary", "evt_3", "single"),
    ]


def test_patch_and_delete_pass_scope_and_target_calendar(tmp_path):
    fake_service = FakeCalendarService(state=_sync_state())
    app = AgendaApp(
        CredentialStore("test"), CacheStore(tmp_path / "cache.json"), fake_service
    )
    server, thread = _start(app)
    try:
        status, body = _patch(
            server,
            "/api/events/primary/evt_1",
            {
                "event": _timed_event("Moved lunch"),
                "scope": "all",
                "targetCalendarId": "work@example.com",
            },
        )
        assert status == 200 and body == {"ok": True}

        status, body = _delete(
            server, "/api/events/primary/evt_1", {"scope": "following"}
        )
        assert status == 200 and body == {"ok": True}
    finally:
        server.shutdown(); thread.join()

    assert len(fake_service.update_calls) == 1
    calendar_id, event_id, payload = fake_service.update_calls[0]
    assert (calendar_id, event_id) == ("primary", "evt_1")
    assert payload["scope"] == "all"
    assert payload["targetCalendarId"] == "work@example.com"
    assert fake_service.delete_calls == [("primary", "evt_1", "following")]


def test_event_routes_reject_unknown_paths_and_invalid_scope(tmp_path):
    fake_service = FakeCalendarService(state=_sync_state())
    app = AgendaApp(
        CredentialStore("test"), CacheStore(tmp_path / "cache.json"), fake_service
    )
    server, thread = _start(app)
    try:
        status, body = _patch(server, "/api/events/primary", {"event": {}})
        assert status == 404 and "error" in body

        status, body = _delete(server, "/api/events/primary")
        assert status == 404 and "error" in body

        status, body = _patch(
            server, "/api/events/primary/evt", {"event": {}, "scope": "weekly"}
        )
        assert status == 400 and "error" in body

        status, body = _delete(server, "/api/events/primary/evt?scope=weekly")
        assert status == 400 and "error" in body
    finally:
        server.shutdown(); thread.join()

    assert fake_service.update_calls == []
    assert fake_service.delete_calls == []


def test_event_routes_reject_non_string_scope(tmp_path):
    fake_service = FakeCalendarService(state=_sync_state())
    app = AgendaApp(
        CredentialStore("test"), CacheStore(tmp_path / "cache.json"), fake_service
    )
    server, thread = _start(app)
    try:
        status, body = _patch(
            server,
            "/api/events/primary/evt",
            {"event": _timed_event(), "scope": ["all"]},
        )
        assert status == 400 and "error" in body

        status, body = _delete(
            server, "/api/events/primary/evt", {"scope": {"name": "all"}}
        )
        assert status == 400 and "error" in body
    finally:
        server.shutdown(); thread.join()

    assert fake_service.update_calls == []
    assert fake_service.delete_calls == []


def test_event_mutation_value_error_returns_400(tmp_path):
    fake_service = FakeCalendarService(
        state=_sync_state(),
        mutation_error=ValueError("event dateTime is required"),
    )
    app = AgendaApp(
        CredentialStore("test"), CacheStore(tmp_path / "cache.json"), fake_service
    )
    server, thread = _start(app)
    try:
        status, body = _post(
            server,
            "/api/events",
            {
                "calendarId": "primary",
                "event": {"summary": "Broken", "allDay": False},
            },
        )
        assert status == 400
        assert "dateTime" in body["error"]
    finally:
        server.shutdown(); thread.join()


def test_patch_event_requires_event_object(tmp_path):
    fake_service = FakeCalendarService(state=_sync_state())
    app = AgendaApp(
        CredentialStore("test"), CacheStore(tmp_path / "cache.json"), fake_service
    )
    server, thread = _start(app)
    try:
        status, body = _patch(server, "/api/events/primary/evt", {"scope": "single"})
        assert status == 400 and "error" in body
    finally:
        server.shutdown(); thread.join()

    assert fake_service.update_calls == []


def test_event_mutation_errors_return_502(tmp_path):
    fake_service = FakeCalendarService(
        state=_sync_state(), mutation_error=RuntimeError("Google rejected")
    )
    app = AgendaApp(
        CredentialStore("test"), CacheStore(tmp_path / "cache.json"), fake_service
    )
    server, thread = _start(app)
    try:
        status, body = _post(
            server,
            "/api/events",
            {"calendarId": "primary", "event": _timed_event()},
        )
        assert status == 502 and "Google rejected" in body["error"]

        status, body = _patch(
            server,
            "/api/events/primary/evt",
            {"event": _timed_event(), "scope": "single"},
        )
        assert status == 502 and "Google rejected" in body["error"]

        status, body = _delete(server, "/api/events/primary/evt")
        assert status == 502 and "Google rejected" in body["error"]
    finally:
        server.shutdown(); thread.join()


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
