#!/bin/sh
# Installs CeeDocker.app, the one that this script is in or else out/CeeDocker.app (tools/make-app.sh), for the current user: the app in /Applications, and its icon in the
# menu bar now and at every login.
#
#   packaging/macos/install.sh [--no-login | --remove]     --remove leaves the engine and all its data
set -eu

HERE=$(cd "$(dirname "$0")" && pwd)
case "$HERE" in
    */CeeDocker.app/Contents/Resources) NEW=$(cd "$HERE/../.." && pwd) ;;
    *) NEW=$(cd "$HERE/../.." && pwd)/out/CeeDocker.app ;;
esac
APP=/Applications/CeeDocker.app
LABEL=com.ceesafe.ceedocker.tray
AGENT="$HOME/Library/LaunchAgents/$LABEL.plist"

[ -z "${1:-}" ] || [ "$1" = "--no-login" ] || [ "$1" = "--remove" ] || { echo "usage: install.sh [--no-login | --remove]" >&2; exit 2; }
[ "${1:-}" = "--remove" ] || [ -d "$NEW" ] || { echo "install: run tools/make-app.sh first" >&2; exit 1; }

launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
# The icon may also have been started from Finder. A daemon that its menu started has other words, and goes on.
pkill -U "$(id -u)" -f "^$APP/Contents/Library/LoginItems/CeeDocker Menu.app/Contents/MacOS/ceedocker tray" || true
rm -f "$AGENT"
if [ "${1:-}" = "--remove" ]; then
    rm -rf "$APP"
    echo "install: removed the app and its icon"
    exit 0
fi

rm -rf "$APP.new"
ditto "$NEW" "$APP.new"
codesign --verify --deep --strict "$APP.new"
rm -rf "$APP"
mv "$APP.new" "$APP"
echo "install: $APP"
[ "${1:-}" != "--no-login" ] || exit 0

mkdir -p "$HOME/Library/LaunchAgents"
# AbandonProcessGroup: the Docker API that the icon's menu starts goes on when the icon ends.
cat > "$AGENT" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key><string>$LABEL</string>
    <key>ProgramArguments</key>
    <array><string>$APP/Contents/Library/LoginItems/CeeDocker Menu.app/Contents/MacOS/ceedocker</string><string>tray</string></array>
    <key>EnvironmentVariables</key>
    <dict><key>PATH</key><string>$HOME/.local/bin:/usr/local/bin:/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin</string></dict>
    <key>RunAtLoad</key><true/>
    <key>AbandonProcessGroup</key><true/>
    <key>ProcessType</key><string>Interactive</string>
</dict>
</plist>
EOF
launchctl bootstrap "gui/$(id -u)" "$AGENT"
echo "install: the icon is in the menu bar, now and at each login"
