#!/bin/bash
#
# Restores the original Cinnamon files saved by ./install.sh.
#
# Usage:  sudo ./test-scripts/restore.sh
#
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(cd -- "$SCRIPT_DIR/.." && pwd)"
BACKUP_DIR="$SCRIPT_DIR/backup"

DEST_WORKSPACE="/usr/share/cinnamon/js/ui/workspace.js"
DEST_OVERVIEW="/usr/share/cinnamon/js/ui/overview.js"
DEST_HOTCORNER="/usr/share/cinnamon/cinnamon-settings/modules/cs_hotcorner.py"
DEST_SCHEMA="/usr/share/glib-2.0/schemas/org.cinnamon.gschema.xml"
DEST_CSS="/usr/share/cinnamon/theme/cinnamon.css"

SCHEMA_DIR="/usr/share/glib-2.0/schemas"

die() { echo "error: $*" >&2; exit 1; }


restart_cinnamon() {
    local user="${SUDO_USER:-$(stat -c %U "$REPO_DIR")}"
    local uid="$(id -u "$user")"
    local bus="unix:path=/run/user/$uid/bus"
    sudo -u "$user" env DBUS_SESSION_BUS_ADDRESS="$bus" \
        dbus-send --session --print-reply --dest=org.Cinnamon \
        /org/Cinnamon org.Cinnamon.RestartCinnamon boolean:false >/dev/null 2>&1
}


[[ $EUID -eq 0 ]] || die "must be run as root:  sudo $0"

for f in workspace.js overview.js cs_hotcorner.py org.cinnamon.gschema.xml; do
    [[ -f "$BACKUP_DIR/$f" ]] || die "missing backup $BACKUP_DIR/$f (was install.sh ever run?)"
done

TARGET_USER="${SUDO_USER:-$(stat -c %U "$REPO_DIR")}"
TARGET_UID="$(id -u "$TARGET_USER")"
BUS="unix:path=/run/user/$TARGET_UID/bus"

# Clear the settings while the patched schema is still installed, otherwise
# dconf would keep a stale value around for a future re-install.
echo "==> Clearing the hotcorner settings"
sudo -u "$TARGET_USER" env DBUS_SESSION_BUS_ADDRESS="$BUS" \
    gsettings reset org.cinnamon hotcorner-window-overview-hide-minimized 2>/dev/null || true
sudo -u "$TARGET_USER" env DBUS_SESSION_BUS_ADDRESS="$BUS" \
    gsettings reset org.cinnamon hotcorner-window-overview-show-minimized-cards 2>/dev/null || true

echo "==> Restoring original files"
install -m 644 "$BACKUP_DIR/workspace.js"             "$DEST_WORKSPACE"
install -m 644 "$BACKUP_DIR/overview.js"              "$DEST_OVERVIEW"
install -m 755 "$BACKUP_DIR/cs_hotcorner.py"          "$DEST_HOTCORNER"
install -m 644 "$BACKUP_DIR/org.cinnamon.gschema.xml" "$DEST_SCHEMA"
if [[ -f "$BACKUP_DIR/cinnamon.css" ]]; then
    install -m 644 "$BACKUP_DIR/cinnamon.css"         "$DEST_CSS"
else
    echo "    no cinnamon.css backup; leaving the theme stylesheet untouched" >&2
fi

# Drop the bytecode cache of the patched settings module.
rm -f /usr/share/cinnamon/cinnamon-settings/modules/__pycache__/cs_hotcorner.*.pyc

echo "==> Recompiling GSettings schemas"
glib-compile-schemas "$SCHEMA_DIR"

echo
echo "Done. The original files are back in place."
echo "==> Restarting Cinnamon..."
restart_cinnamon || echo "    Warning: Could not restart Cinnamon via D-Bus." >&2
echo "Restart done."
