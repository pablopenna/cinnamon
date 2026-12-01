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

[[ $EUID -eq 0 ]] || die "must be run as root:  sudo $0"

for f in "$SRC_WORKSPACE" "$SRC_HOTCORNER" "$SRC_SCHEMA" "$SRC_OVERVIEW"; do
    [[ -f "$f" ]] || die "missing $f"
done

echo "==> Checking syntax"
python3 -c 'import sys; compile(open(sys.argv[1]).read(), sys.argv[1], "exec")' \
    "$SRC_HOTCORNER" || die "cs_hotcorner.py has a syntax error"
python3 -c 'import sys, xml.dom.minidom; xml.dom.minidom.parse(sys.argv[1])' \
    "$SRC_SCHEMA" || die "org.cinnamon.gschema.xml is not valid XML"
if command -v node >/dev/null 2>&1; then
    node --check "$SRC_WORKSPACE" || die "workspace.js has a syntax error"
    node --check "$SRC_OVERVIEW" || die "overview.js has a syntax error"
fi

echo "==> Backing up the original system files to $BACKUP_DIR"
mkdir -p "$BACKUP_DIR"
backup() {
    local dst="$BACKUP_DIR/$(basename "$1")"
    if [[ -f "$dst" ]]; then
        echo "    keeping existing backup: $dst"
    else
        cp -p "$1" "$dst"
        echo "    $1 -> $dst"
    fi
}
backup "$DEST_WORKSPACE"
backup "$DEST_HOTCORNER"
backup "$DEST_SCHEMA"
backup "$DEST_OVERVIEW"

echo "==> Installing patched files from $SRC_DIR"
install -m 644 "$SRC_WORKSPACE" "$DEST_WORKSPACE"
install -m 755 "$SRC_HOTCORNER" "$DEST_HOTCORNER"
install -m 644 "$SRC_SCHEMA"    "$DEST_SCHEMA"
install -m 644 "$SRC_OVERVIEW"  "$DEST_OVERVIEW"

echo "==> Compiling GSettings schemas"
glib-compile-schemas "$SCHEMA_DIR"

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

echo
echo "Changes applied and Cinnamon restart signaled."
echo "Check the Hot Corners settings and the 'Show all windows' behavior."
echo
read -r -p "Do you want to KEEP these changes? [y/N] " answer || answer="n"

if [[ ! "$answer" =~ ^[Yy]$ ]]; then
    echo "==> Rolling back..."
    "$SRC_DIR/restore.sh"
    restart_cinnamon || true
    echo "==> Rollback complete."
    exit 0
fi

echo "==> Changes confirmed and kept."
