from pathlib import Path
from agenda.storage import CacheStore, CredentialStore, save_client_config


def test_cache_round_trip_is_private(tmp_path: Path):
    path = tmp_path / "cache.json"
    store = CacheStore(path)
    store.save({"calendars": [{"id": "c1"}], "events": []})
    assert store.load()["calendars"][0]["id"] == "c1"
    assert (path.stat().st_mode & 0o777) == 0o600


def test_cache_survives_corrupt_json(tmp_path: Path):
    path = tmp_path / "cache.json"
    path.write_text("{not json", encoding="utf-8")
    assert CacheStore(path).load()["events"] == []


def test_client_config_is_saved_private(tmp_path: Path):
    path = tmp_path / "client.json"
    save_client_config({"installed": {"client_id": "x"}}, path)
    assert path.stat().st_mode & 0o777 == 0o600
    assert "client_id" in path.read_text(encoding="utf-8")


def test_credentials_round_trip_through_keyring(monkeypatch):
    bag = {}
    monkeypatch.setattr("keyring.set_password", lambda s, k, v: bag.__setitem__((s, k), v))
    monkeypatch.setattr("keyring.get_password", lambda s, k: bag.get((s, k)))
    monkeypatch.setattr("keyring.delete_password", lambda s, k: bag.pop((s, k), None))
    store = CredentialStore("test")
    store.save_token("{}")
    assert store.load_token() == "{}"
    store.clear_token()
    assert store.load_token() is None
