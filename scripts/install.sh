#!/usr/bin/env bash
set -euo pipefail

if (( $# > 0 )); then
    echo "Usage: $0" >&2
    exit 2
fi

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_SHARE_DIR="${HOME}/.local/share/agenda"
VENV="${APP_SHARE_DIR}/venv"
PLASMOID_ID="com.razwerkz.agenda"
PLASMOID_DEST="${HOME}/.local/share/plasma/plasmoids/${PLASMOID_ID}"
SYSTEMD_USER_DIR="${HOME}/.config/systemd/user"

# --- Python backend -------------------------------------------------------
mkdir -p "${APP_SHARE_DIR}"
if [[ ! -x "${VENV}/bin/python" ]]; then
    python3 -m venv "${VENV}"
fi
"${VENV}/bin/python" -m pip install --upgrade "${REPO_DIR}"

# --- Plasma applet --------------------------------------------------------
if command -v kpackagetool6 >/dev/null 2>&1; then
    if kpackagetool6 -t Plasma/Applet -s "${PLASMOID_ID}" >/dev/null 2>&1; then
        kpackagetool6 -t Plasma/Applet -u "${REPO_DIR}/package"
    else
        kpackagetool6 -t Plasma/Applet -i "${REPO_DIR}/package"
    fi
else
    mkdir -p "$(dirname "${PLASMOID_DEST}")"
    rm -rf "${PLASMOID_DEST}"
    cp -a "${REPO_DIR}/package" "${PLASMOID_DEST}"
fi

# --- systemd user service -------------------------------------------------
mkdir -p "${SYSTEMD_USER_DIR}"
cp "${REPO_DIR}/systemd/agenda-backend.service" "${SYSTEMD_USER_DIR}/agenda-backend.service"
systemctl --user daemon-reload
systemctl --user enable agenda-backend.service
# restart also starts the unit when it was previously inactive, and picks up
# an upgraded backend on a reinstall.
systemctl --user restart agenda-backend.service

# --- Refresh the KDE service cache (best effort) --------------------------
if command -v kbuildsycoca6 >/dev/null 2>&1; then
    kbuildsycoca6 --noincremental || true
fi

cat <<EOF
Agenda installed.

Next steps:
  1. Place the widget: right-click the desktop, choose "Enter Edit Mode",
     then "Add or Manage Widgets", add "Agenda", drag it to the upper-left
     display, and resize it to fill that display.
  2. Open the gear in the widget header and sign in with Google Calendar
     (see the "Google Cloud setup" section of the README).
  3. Check the backend with:
       systemctl --user status agenda-backend.service
EOF
