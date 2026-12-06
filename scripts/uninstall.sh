#!/usr/bin/env bash
set -euo pipefail

if (( $# > 1 )); then
    echo "Too many arguments." >&2
    echo "Usage: $0 [--purge]" >&2
    exit 2
fi

PLASMOID_ID="com.razwerkz.agenda"
PLASMOID_DEST="${HOME}/.local/share/plasma/plasmoids/${PLASMOID_ID}"
APP_SHARE_DIR="${HOME}/.local/share/agenda"
APP_CONFIG_DIR="${HOME}/.config/agenda"
SYSTEMD_USER_DIR="${HOME}/.config/systemd/user"

PURGE=false
case "${1:-}" in
    --purge)
        PURGE=true
        ;;
    -h|--help)
        echo "Usage: $0 [--purge]"
        echo ""
        echo "Removes the Agenda widget and the agenda-backend user service."
        echo "By default the cached data in ${APP_SHARE_DIR} and the configuration"
        echo "in ${APP_CONFIG_DIR} are left in place. Pass --purge to remove them"
        echo "as well (including the Python venv)."
        exit 0
        ;;
    "")
        ;;
    *)
        echo "Unknown argument: $1" >&2
        echo "Usage: $0 [--purge]" >&2
        exit 2
        ;;
esac

# --- systemd user service -------------------------------------------------
systemctl --user disable --now agenda-backend.service || true
rm -f "${SYSTEMD_USER_DIR}/agenda-backend.service"
systemctl --user daemon-reload || true

# --- Plasma applet --------------------------------------------------------
if command -v kpackagetool6 >/dev/null 2>&1; then
    kpackagetool6 -t Plasma/Applet -r "${PLASMOID_ID}" || true
fi
if [[ -e "${PLASMOID_DEST}" ]]; then
    rm -rf "${PLASMOID_DEST}"
fi

# --- Refresh the KDE service cache (best effort) --------------------------
if command -v kbuildsycoca6 >/dev/null 2>&1; then
    kbuildsycoca6 --noincremental || true
fi

# --- Data and configuration -----------------------------------------------
if [[ "${PURGE}" == true ]]; then
    # The venv lives inside APP_SHARE_DIR, so this removes it too.
    rm -rf "${APP_SHARE_DIR}" "${APP_CONFIG_DIR}"
    echo "Removed data and configuration:"
    echo "  ${APP_SHARE_DIR} (including the venv)"
    echo "  ${APP_CONFIG_DIR}"
else
    echo "Leaving your data and configuration in place:"
    echo "  ${APP_SHARE_DIR}"
    echo "  ${APP_CONFIG_DIR}"
    echo "Re-run with --purge to remove them as well."
fi

cat <<EOF

Note: your Google sign-in token may still be stored in the system keyring
under the service name "${PLASMOID_ID}". This script does not remove it;
delete that entry manually from your keyring application if you want it gone.
EOF
