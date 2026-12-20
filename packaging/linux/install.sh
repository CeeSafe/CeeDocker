#!/bin/sh
# Install CeeDocker binary to ~/.local/bin/ceedocker and optionally enable the systemd user daemon.
set -eu

HERE=$(cd "$(dirname "$0")/../.." && pwd)
SRC="${CEEDOCKER_BIN:-$HERE/out/ceedocker}"
DEST_DIR="${HOME}/.local/bin"
UNIT_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"
INSTALL_UNIT=0

for arg in "$@"; do
    case "$arg" in
        --systemd) INSTALL_UNIT=1 ;;
    esac
done

[ -x "$SRC" ] || { echo "error: $SRC not found or not executable; run 'ceesafec build' first" >&2; exit 1; }

mkdir -p "$DEST_DIR" "$HOME/.ceedocker/run" "$HOME/.ceedocker/logs"
install -m 755 "$SRC" "$DEST_DIR/ceedocker"
echo "Installed $DEST_DIR/ceedocker"

if [ "$INSTALL_UNIT" -eq 1 ]; then
    mkdir -p "$UNIT_DIR"
    install -m 644 "$HERE/packaging/systemd/ceedocker-daemon.service" "$UNIT_DIR/ceedocker-daemon.service"
    systemctl --user daemon-reload
    systemctl --user enable --now ceedocker-daemon.service
    echo "Enabled systemd user unit: ceedocker-daemon.service"
else
    echo "Tip: pass --systemd to install and start the user daemon service."
fi
