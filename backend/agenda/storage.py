"""Credentials, cache, and client-secret storage for the Agenda backend."""

from __future__ import annotations

import json
import os
import tempfile
from pathlib import Path
from typing import Any

import keyring
import keyring.core
from keyring.errors import NoKeyringError, PasswordDeleteError

SERVICE_NAME = "com.razwerkz.agenda"
TOKEN_KEY = "google_calendar_token_json"
DEFAULT_CACHE_PATH = Path.home() / ".local/share/agenda/cache.json"


def default_state() -> dict[str, Any]:
    """Return a fresh copy of the empty cache/state document."""
    return {
        "calendars": [],
        "events": [],
        "range": {"start": None, "end": None},
        "moon_phases": {},
        "auth": {"authenticated": False, "account": None},
        "last_sync": None,
        "last_error": None,
    }


def _ensure_session_bus() -> None:
    """Point keyring at the user session bus when only XDG_RUNTIME_DIR is set."""
    if os.environ.get("DBUS_SESSION_BUS_ADDRESS"):
        return
    runtime_dir = os.environ.get("XDG_RUNTIME_DIR")
    if runtime_dir:
        os.environ["DBUS_SESSION_BUS_ADDRESS"] = f"unix:path={runtime_dir}/bus"


def _keyring_call(func, *args):
    """Call a keyring function, retrying once after backend initialization."""
    _ensure_session_bus()
    try:
        return func(*args)
    except NoKeyringError:
        keyring.core.init_backend()
        return func(*args)


class CredentialStore:
    """OAuth token storage backed by the desktop keyring."""

    def __init__(self, service_name: str = SERVICE_NAME):
        self.service_name = service_name

    def save_token(self, token_json: str) -> None:
        _keyring_call(keyring.set_password, self.service_name, TOKEN_KEY, token_json)

    def load_token(self) -> str | None:
        return _keyring_call(keyring.get_password, self.service_name, TOKEN_KEY)

    def clear_token(self) -> None:
        try:
            _keyring_call(keyring.delete_password, self.service_name, TOKEN_KEY)
        except PasswordDeleteError:
            pass


def _atomic_write_json(path: Path, data: dict[str, Any]) -> None:
    """Write JSON atomically with a private mode, creating the parent dir."""
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp_name = tempfile.mkstemp(
        dir=path.parent, prefix=f".{path.name}.", suffix=".tmp"
    )
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as handle:
            os.chmod(tmp_name, 0o600)
            json.dump(data, handle, ensure_ascii=False, indent=2)
            handle.flush()
            os.fsync(handle.fileno())
        os.chmod(tmp_name, 0o600)
        os.replace(tmp_name, path)
    except BaseException:
        try:
            os.unlink(tmp_name)
        except OSError:
            pass
        raise


class CacheStore:
    """Atomic, private JSON cache of the last known calendar state."""

    def __init__(self, path: Path | None = None):
        self.path = Path(path) if path is not None else DEFAULT_CACHE_PATH

    def load(self) -> dict[str, Any]:
        try:
            with self.path.open(encoding="utf-8") as handle:
                data = json.load(handle)
        except (OSError, ValueError):
            return default_state()
        if not isinstance(data, dict):
            return default_state()

        state = default_state()
        for key in state:
            if key in data:
                state[key] = data[key]
        if not isinstance(state["auth"], dict):
            state["auth"] = {"authenticated": False, "account": None}
        else:
            auth = {"authenticated": False, "account": None}
            auth.update(state["auth"])
            state["auth"] = auth
        if not isinstance(state["range"], dict):
            state["range"] = {"start": None, "end": None}
        else:
            grid_range = {"start": None, "end": None}
            grid_range.update(state["range"])
            state["range"] = grid_range
        return state

    def save(self, data: dict[str, Any]) -> None:
        _atomic_write_json(self.path, data)

    def clear(self) -> None:
        """Remove the cache so signed-out state cannot expose old events."""
        try:
            self.path.unlink()
        except FileNotFoundError:
            pass


def save_client_config(config: dict[str, Any], path: Path) -> None:
    """Persist a Google OAuth client-secret document with mode 0600."""
    _atomic_write_json(Path(path), config)
