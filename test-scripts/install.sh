#!/bin/bash
#
# Installs the patched Cinnamon files from this checkout into the system,
# restarts Cinnamon, and only then asks whether the shell still works.
# Answering "no" (or just pressing Enter) restores ./backup and restarts
# Cinnamon again, so a patch that breaks the shell does not leave you stranded
# on a black screen with only a TTY to rescue it from.
#
# Usage:  sudo ./test-scripts/install.sh
#
# The sources are read from the checkout that contains this script, at the
# paths used by Cinnamon 6.8 (the version this branch is based on):
#
#     js/ui/workspace.js
#     js/ui/overview.js
#     data/org.cinnamon.gschema.xml
#     data/theme/cinnamon-sass/widgets/_expo.scss
#     files/usr/share/cinnamon/cinnamon-settings/modules/cs_hotcorner.py
#
# They are installed into the locations an installed Cinnamon 6.8 uses:
#
#     /usr/share/cinnamon/js/ui/workspace.js
#     /usr/share/cinnamon/js/ui/overview.js
#     /usr/share/glib-2.0/schemas/org.cinnamon.gschema.xml
#     /usr/share/cinnamon/theme/cinnamon.css            (from the .scss source)
#     /usr/share/cinnamon/cinnamon-settings/modules/cs_hotcorner.py
#
# The theme is shipped as SCSS, which the installed shell cannot read, so only
# the minimized-card rules are appended verbatim to the installed stylesheet.
#
# The original system files are copied to ./backup/ (next to this script) the
# first time this runs (existing backups are never overwritten).  Use
# ./restore.sh to undo later.
#
# Refuses to run unless the installed Cinnamon has the same major.minor version
# as this checkout.  Override with FORCE=1 if you really know what you are doing.
#
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(cd -- "$SCRIPT_DIR/.." && pwd)"
BACKUP_DIR="$SCRIPT_DIR/backup"

SRC_WORKSPACE="$REPO_DIR/js/ui/workspace.js"
SRC_OVERVIEW="$REPO_DIR/js/ui/overview.js"
SRC_HOTCORNER="$REPO_DIR/files/usr/share/cinnamon/cinnamon-settings/modules/cs_hotcorner.py"
SRC_SCHEMA="$REPO_DIR/data/org.cinnamon.gschema.xml"
SRC_SCSS="$REPO_DIR/data/theme/cinnamon-sass/widgets/_expo.scss"

DEST_WORKSPACE="/usr/share/cinnamon/js/ui/workspace.js"
DEST_OVERVIEW="/usr/share/cinnamon/js/ui/overview.js"
DEST_HOTCORNER="/usr/share/cinnamon/cinnamon-settings/modules/cs_hotcorner.py"
DEST_SCHEMA="/usr/share/glib-2.0/schemas/org.cinnamon.gschema.xml"
DEST_CSS="/usr/share/cinnamon/theme/cinnamon.css"

SCHEMA_DIR="/usr/share/glib-2.0/schemas"

die() { echo "error: $*" >&2; exit 1; }

[[ $EUID -eq 0 ]] || die "must be run as root:  sudo $0"

for f in "$SRC_WORKSPACE" "$SRC_OVERVIEW" "$SRC_HOTCORNER" "$SRC_SCHEMA" "$SRC_SCSS"; do
    [[ -f "$f" ]] || die "missing $f"
done
for f in "$DEST_WORKSPACE" "$DEST_OVERVIEW" "$DEST_HOTCORNER" "$DEST_SCHEMA" "$DEST_CSS"; do
    [[ -f "$f" ]] || die "missing $f (is Cinnamon installed?)"
done

# --- sanity check: same major.minor version as this checkout ----------------
expected_version="$(sed -n "s/^project('Cinnamon'[^)]*version *: *'\([0-9][0-9.]*\)'.*/\1/p" "$REPO_DIR/meson.build" | head -n 1)"
installed_version="$(cinnamon --version 2>/dev/null | awk '{print $2}' || true)"
expected_series="${expected_version%.*}"
installed_series="${installed_version%.*}"
if [[ -n "$installed_series" && -n "$expected_series" && "$installed_series" != "$expected_series" ]]; then
    if [[ "${FORCE:-0}" != "1" ]]; then
        die "installed Cinnamon is $installed_version but this checkout is $expected_version;
       these files are only interchangeable within the same major.minor series.
       Check out the matching branch, or set FORCE=1 to install anyway."
    fi
    echo "warning: installed Cinnamon $installed_version does not match checkout $expected_version (FORCE=1)" >&2
fi

# --- the checkout actually contains the patch? ------------------------------
if ! grep -qF 'hotcorner-window-overview-hide-minimized' "$SRC_SCHEMA"; then
    echo "warning: $SRC_SCHEMA has no hotcorner-window-overview-* keys;" >&2
    echo "warning: this checkout does not look like the patched branch." >&2
fi

# The card rules are plain CSS and can be appended to the installed theme as-is.
CARD_CSS="$(sed -n '/^\.minimized-cards-box[[:space:]]*{/,/^}/p; /^\.minimized-card[[:space:]]*{/,/^}/p' "$SRC_SCSS")"
[[ -n "$CARD_CSS" ]] || die "cannot find the .minimized-cards-box rules in $SRC_SCSS
       (are you on the branch that contains the patch?)"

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
backup "$DEST_OVERVIEW"
backup "$DEST_HOTCORNER"
backup "$DEST_SCHEMA"
backup "$DEST_CSS"

echo "==> Installing patched files from $REPO_DIR"
install -m 644 "$SRC_WORKSPACE" "$DEST_WORKSPACE"
install -m 644 "$SRC_OVERVIEW"  "$DEST_OVERVIEW"
install -m 755 "$SRC_HOTCORNER" "$DEST_HOTCORNER"
install -m 644 "$SRC_SCHEMA"    "$DEST_SCHEMA"

if grep -qF '.minimized-cards-box' "$DEST_CSS"; then
    echo "    minimized-card rules already present in $DEST_CSS"
else
    {
        echo
        echo "/* Minimized window cards, from data/theme/cinnamon-sass/widgets/_expo.scss */"
        printf '%s\n' "$CARD_CSS"
    } >> "$DEST_CSS"
    echo "    appended minimized-card rules to $DEST_CSS"
fi

echo "==> Compiling GSettings schemas"
glib-compile-schemas "$SCHEMA_DIR"

# Drop the stale bytecode cache so the settings app is guaranteed to load
# the patched module.
rm -f /usr/share/cinnamon/cinnamon-settings/modules/__pycache__/cs_hotcorner.*.pyc

restart_cinnamon() {
    local user="${SUDO_USER:-$(stat -c %U "$REPO_DIR")}"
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
    "$SCRIPT_DIR/restore.sh"
    restart_cinnamon || true
    echo "==> Rollback complete."
    exit 0
fi

echo "==> Changes confirmed and kept."
