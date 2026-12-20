#!/bin/sh
# Signs, notarizes, staples, and Gatekeeper-verifies out/CeeDocker.app using the local
# App Store Connect API key under ~/.appstoreconnect (never logs key or issuer ID values).
#
#   tools/notarize.sh [--build]
#
# Optional overrides:
#   CEEDOCKER_SIGN_IDENTITY  Developer ID Application SHA-1 or name (auto-detected if unset)
#   ASC_DIR                  Default: ~/.appstoreconnect
#   ASC_KEY_ID               Auto-detected from private_keys/AuthKey_*.p8 if unset
#   ASC_KEY_PATH             Path to AuthKey_<ID>.p8
#   ASC_ISSUER_ID            Issuer ID (or read from $ASC_DIR/issuer-id.txt)
#   ASC_ISSUER_FILE          Default: $ASC_DIR/issuer-id.txt
set -eu

HERE=$(cd "$(dirname "$0")/.." && pwd)
APP="$HERE/out/CeeDocker.app"
ASC_DIR=${ASC_DIR:-"$HOME/.appstoreconnect"}
ISSUER_FILE=${ASC_ISSUER_FILE:-"$ASC_DIR/issuer-id.txt"}

if [ -n "${CEEDOCKER_SIGN_IDENTITY:-}" ]; then
    IDENTITY="$CEEDOCKER_SIGN_IDENTITY"
else
    IDENTITY=$(security find-identity -v -p codesigning | awk '/Developer ID Application:/ {print $2; exit}')
    [ -n "$IDENTITY" ] || { echo "error: no Developer ID Application identity found; set CEEDOCKER_SIGN_IDENTITY" >&2; exit 1; }
fi

if [ -n "${ASC_KEY_PATH:-}" ]; then
    KEY_PATH="$ASC_KEY_PATH"
else
    KEY_PATH=$(ls "$ASC_DIR"/private_keys/AuthKey_*.p8 2>/dev/null | head -n 1 || true)
    [ -n "$KEY_PATH" ] && [ -f "$KEY_PATH" ] || { echo "error: no AuthKey_*.p8 found under $ASC_DIR/private_keys; set ASC_KEY_PATH" >&2; exit 1; }
fi

if [ -n "${ASC_KEY_ID:-}" ]; then
    KEY_ID="$ASC_KEY_ID"
else
    KEY_BASE=$(basename "$KEY_PATH")
    KEY_ID=${KEY_BASE#AuthKey_}
    KEY_ID=${KEY_ID%.p8}
fi

if [ -n "${ASC_ISSUER_ID:-}" ]; then
    ISSUER="$ASC_ISSUER_ID"
elif [ -f "$ISSUER_FILE" ]; then
    ISSUER=$(tr -d ' \t\r\n' < "$ISSUER_FILE")
else
    echo "error: issuer ID not found (set ASC_ISSUER_ID or create $ISSUER_FILE)" >&2
    exit 1
fi

echo "notarize: signing with '$IDENTITY'"
if [ "${1:-}" = "--build" ]; then
    CEEDOCKER_SIGN_IDENTITY="$IDENTITY" "$HERE/tools/make-app.sh"
else
    CEEDOCKER_SIGN_IDENTITY="$IDENTITY" "$HERE/tools/make-app.sh" --no-build
fi

TMP_ZIP=$(mktemp /tmp/ceedocker-notarize.XXXXXX.zip)
trap 'rm -f "$TMP_ZIP"' EXIT

echo "notarize: archiving $APP"
ditto -c -k --keepParent "$APP" "$TMP_ZIP"

echo "notarize: submitting to Apple notary service (this usually takes 30-120s)"
xcrun notarytool submit "$TMP_ZIP" \
    --key "$KEY_PATH" \
    --key-id "$KEY_ID" \
    --issuer "$ISSUER" \
    --wait

echo "notarize: stapling ticket"
xcrun stapler staple "$APP"
xcrun stapler validate "$APP"

echo "notarize: verifying Gatekeeper"
spctl --assess --type execute --verbose=4 "$APP"
echo "notarize: done ($APP)"
