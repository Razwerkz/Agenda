import os
import shutil
import subprocess
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parent.parent
QML_TEST = ROOT / "tests" / "qml" / "tst_agenda.qml"

QT6_QMLTESTRUNNER = Path("/usr/lib/qt6/bin/qmltestrunner")


def _qmltestrunner() -> str | None:
    if QT6_QMLTESTRUNNER.exists():
        return str(QT6_QMLTESTRUNNER)
    return shutil.which("qmltestrunner")


pytestmark = pytest.mark.skipif(_qmltestrunner() is None, reason="qmltestrunner is not installed")


def test_qml_runtime_components():
    _run_qml_test()


def test_qml_runtime_components_do_not_hang_or_warn():
    result = _run_qml_test()
    combined = result.stdout + result.stderr
    assert "Binding loop" not in combined
    assert "ReferenceError" not in combined


def _run_qml_test() -> subprocess.CompletedProcess:
    runner = _qmltestrunner()
    assert runner is not None
    env = os.environ.copy()
    env["QT_FORCE_STDERR_LOGGING"] = "1"
    env["QT_QPA_PLATFORM"] = "offscreen"
    env["QML_XHR_ALLOW_FILE_READ"] = "1"
    result = subprocess.run(
        [runner, "-platform", "offscreen", "-input", str(QML_TEST)],
        capture_output=True,
        text=True,
        timeout=120,
        env=env,
    )
    assert result.returncode == 0, f"qmltestrunner failed:\n{result.stdout}\n{result.stderr}"
    assert "FAIL!" not in result.stdout, result.stdout
    return result
