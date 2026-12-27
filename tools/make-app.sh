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
if [ -f "$HERE/assets/CeeDocker.icns" ]; then
    cp "$HERE/assets/CeeDocker.icns" "$APP.new/Contents/Resources/CeeDocker.icns"
fi

cat > "$APP.new/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
    <key>CFBundleName</key><string>CeeDocker</string>
    <key>CFBundleDisplayName</key><string>CeeDocker</string>
    <key>CFBundleExecutable</key><string>ceedocker</string>
    <key>CFBundleIconFile</key><string>CeeDocker</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>0.1.0</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>LSMinimumSystemVersion</key><string>15.0</string>
    <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
EOF

if [ "$IDENTITY" = "-" ]; then
    codesign --force --sign - "$APP.new"
else
    codesign --force --options runtime --timestamp --sign "$IDENTITY" "$APP.new"
fi
rm -rf "$APP"
mv "$APP.new" "$APP"
codesign --verify --deep --strict "$APP"
echo "make-app: ready at $APP"
