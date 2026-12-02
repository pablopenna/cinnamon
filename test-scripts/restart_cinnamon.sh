#!/bin/bash
#
# Restarts Cinnamon so it reloads already-installed js/ui files, the compiled
# GSettings schemas and the theme stylesheet.  Does not install anything; use
# ./install.sh for that.
#
# Usage:  sudo ./test-scripts/restart_cinnamon.sh
#
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(cd -- "$SCRIPT_DIR/.." && pwd)"

die() { echo "error: $*" >&2; exit 1; }

[[ $EUID -eq 0 ]] || die "must be run as root:  sudo $0"

# Drop the bytecode cache so the settings app is guaranteed to reload the
# installed module.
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

echo "==> Cinnamon restart signaled."
