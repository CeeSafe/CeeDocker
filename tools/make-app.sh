#!/bin/sh
# Builds out/CeeDocker.app: the native CeeUI desktop app + CLI binary bundled as a macOS application.
# Defaults to ad-hoc signing (CEEDOCKER_SIGN_IDENTITY=-); set CEEDOCKER_SIGN_IDENTITY to a Developer ID
# name/SHA-1 to sign for distribution.
#
#   tools/make-app.sh [--no-build]     CEESAFEC=path/to/ceesafec to use another compiler
set -eu

HERE=$(cd "$(dirname "$0")/.." && pwd)
CEESAFEC=${CEESAFEC:-$HERE/tools/ceesafec.sh}
BUNDLE_ID=com.ceesafe.ceedocker
APP="$HERE/out/CeeDocker.app"
VERSION=$(sed -n 's/^version = "\(.*\)"$/\1/p' "$HERE/ceesafe.toml" | head -n 1)
IDENTITY=${CEEDOCKER_SIGN_IDENTITY:--}

if [ "${1:-}" != "--no-build" ]; then
    echo "make-app: building ceedocker"
    (cd "$HERE" && "$CEESAFEC" build -o out/ceedocker)
fi

echo "make-app: assembling $APP"
rm -rf "$APP.new"
mkdir -p "$APP.new/Contents/MacOS" "$APP.new/Contents/Resources"
cp "$HERE/out/ceedocker" "$APP.new/Contents/MacOS/ceedocker"
chmod +x "$APP.new/Contents/MacOS/ceedocker"
if [ -f "$HERE/out/ceedocker-linux-arm64" ]; then
    # The engine of the shared-vm backend (tools/build-linux.sh).
    cp "$HERE/out/ceedocker-linux-arm64" "$APP.new/Contents/Resources/ceedocker-linux-arm64"
fi
cp "$HERE/packaging/macos/install.sh" "$APP.new/Contents/Resources/install.sh" # for packaging/web/install.sh
cp "$HERE/LICENSE" "$HERE/THIRD_PARTY_NOTICES.md" "$APP.new/Contents/Resources/"
if [ -f "$HERE/assets/CeeDocker.icns" ]; then
    cp "$HERE/assets/CeeDocker.icns" "$APP.new/Contents/Resources/CeeDocker.icns"
fi

# plist FILE BUNDLE_ID EXTRA
plist() {
    cat > "$1" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleIdentifier</key><string>$2</string>
    <key>CFBundleName</key><string>CeeDocker</string>
    <key>CFBundleDisplayName</key><string>CeeDocker</string>
    <key>CFBundleExecutable</key><string>ceedocker</string>
    <key>CFBundleIconFile</key><string>CeeDocker</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>$VERSION</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>LSMinimumSystemVersion</key><string>15.0</string>
    <key>NSHighResolutionCapable</key><true/>
    $3
</dict>
</plist>
EOF
}

# The app inside has the icon in the menu bar and the window (src/tray.cee says why). The one around it only opens it,
# and so has no icon in the Dock.
MENU="$APP.new/Contents/Library/LoginItems/CeeDocker Menu.app"
mkdir -p "$MENU/Contents"
cp -R "$APP.new/Contents/MacOS" "$APP.new/Contents/Resources" "$MENU/Contents/"
plist "$APP.new/Contents/Info.plist" "$BUNDLE_ID" "<key>LSUIElement</key><true/>"
plist "$MENU/Contents/Info.plist" "$BUNDLE_ID.menu" ""

sign() {
    if [ "$IDENTITY" = "-" ]; then
        codesign --force --sign - "$1"
    else
        codesign --force --options runtime --timestamp --sign "$IDENTITY" "$1"
    fi
}
sign "$MENU"
sign "$APP.new"
rm -rf "$APP"
mv "$APP.new" "$APP"
codesign --verify --deep --strict "$APP"
echo "make-app: ready at $APP"
