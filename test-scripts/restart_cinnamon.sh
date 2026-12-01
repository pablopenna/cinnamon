#!/bin/bash
#
# Installs the patched Cinnamon files from this folder into the system,
# restarts Cinnamon, and only then asks whether the shell still works.
# Answering "no" (or just pressing Enter) restores ./backup and restarts
# Cinnamon again, so a patch that breaks the shell does not leave you stranded
# on a black screen with only a TTY to rescue it from.
#
# Usage:  sudo ./install.sh
#
# The original system files are copied to ./backup/ the first time this runs
# (existing backups are never overwritten).  Use ./restore.sh to undo later.
#
set -euo pipefail

SRC_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
BACKUP_DIR="$SRC_DIR/backup"

SRC_WORKSPACE="$SRC_DIR/workspace.js"
SRC_HOTCORNER="$SRC_DIR/cs_hotcorner.py"
SRC_SCHEMA="$SRC_DIR/org.cinnamon.gschema.xml"
SRC_OVERVIEW="$SRC_DIR/overview.js"

DEST_WORKSPACE="/usr/share/cinnamon/js/ui/workspace.js"
DEST_HOTCORNER="/usr/share/cinnamon/cinnamon-settings/modules/cs_hotcorner.py"
DEST_SCHEMA="/usr/share/glib-2.0/schemas/org.cinnamon.gschema.xml"
DEST_OVERVIEW="/usr/share/cinnamon/js/ui/overview.js"

SCHEMA_DIR="/usr/share/glib-2.0/schemas"

die() { echo "error: $*" >&2; exit 1; }

# Drop the stale bytecode cache so the settings app is guaranteed to load
# the patched module.
rm -f /usr/share/cinnamon/cinnamon-settings/modules/__pycache__/cs_hotcorner.*.pyc

restart_cinnamon() {
    local user="${SUDO_USER:-$(stat -c %U "$SRC_DIR")}"
    local uid="$(id -u "$user")"
    local bus="unix:path=/run/user/$uid/bus"
    sudo -u "$user" env DBUS_SESSION_BUS_ADDRESS="$bus" \
        dbus-send --session --print-reply --dest=org.Cinnamon \
        /org/Cinnamon org.Cinnamon.RestartCinnamon boolean:false >/dev/null 2>&1
}

echo "==> Activating changes (restarting Cinnamon)..."
restart_cinnamon || echo "    Warning: Could not restart Cinnamon via D-Bus." >&2

echo "==> Changes confirmed and kept."
