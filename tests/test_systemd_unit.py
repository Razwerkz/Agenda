import os
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def test_service_uses_agenda_venv_and_port():
    text = (ROOT / "systemd" / "agenda-backend.service").read_text(encoding="utf-8")
    assert "%h/.local/share/agenda/venv/bin/python" in text
    assert "-m agenda.server" in text
    assert "127.0.0.1" in text and "49153" in text
    assert "graphical-session.target" in text


def test_install_and_uninstall_scripts_exist_and_are_executable():
    for name in ("install.sh", "uninstall.sh"):
        path = ROOT / "scripts" / name
        assert path.is_file(), f"missing {path}"
        assert os.access(path, os.X_OK), f"not executable: {path}"


def test_uninstall_rejects_extra_arguments_before_side_effects(tmp_path):
    # A previous reviewer accidentally purged a live HOME because extra
    # arguments were ignored. Rejection must happen before any command runs.
    home = tmp_path / "home"
    home.mkdir()
    env = {**os.environ, "HOME": str(home)}
    result = subprocess.run(
        [str(ROOT / "scripts" / "uninstall.sh"), "--purge", "bogus"],
        env=env,
        capture_output=True,
        text=True,
        timeout=10,
    )
    assert result.returncode == 2
    assert "Too many arguments" in result.stderr
    assert not (home / ".local" / "share" / "agenda").exists()
    assert not (home / ".config" / "agenda").exists()


def test_install_rejects_unexpected_arguments(tmp_path):
    home = tmp_path / "home"
    home.mkdir()
    env = {**os.environ, "HOME": str(home)}
    result = subprocess.run(
        [str(ROOT / "scripts" / "install.sh"), "--bogus"],
        env=env,
        capture_output=True,
        text=True,
        timeout=10,
    )
    assert result.returncode == 2
    assert not (home / ".local" / "share" / "agenda").exists()
