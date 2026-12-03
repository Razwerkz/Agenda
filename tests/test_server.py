import http.client
import json
import threading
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


def test_unknown_route_is_404(tmp_path):
    app = AgendaApp(CredentialStore("test"), CacheStore(tmp_path / "cache.json"), None)
    server, thread = _start(app)
    try:
        status, _ = _get(server, "/api/nope")
        assert status == 404
    finally:
        server.shutdown(); thread.join()
