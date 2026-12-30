#!/bin/sh
# Makes the files of a release in out/release/, on a Mac with zig: the programs for macOS, Linux and Windows and their
# SHA256SUMS. packaging/web/install.sh and install.ps1 install them.
#
#   tools/make-release.sh [--no-app]     --no-app leaves out the app, which tools/notarize.sh has to have made
set -eu

HERE=$(cd "$(dirname "$0")/.." && pwd)
CEESAFEC=${CEESAFEC:-$HERE/tools/ceesafec.sh}
OUT="$HERE/out/release"
APP="$HERE/out/CeeDocker.app"
VERSION=$(sed -n 's/^version = "\(.*\)"$/\1/p' "$HERE/ceesafe.toml" | head -n 1)
[ -z "${1:-}" ] || [ "$1" = "--no-app" ] || { echo "usage: make-release.sh [--no-app]" >&2; exit 2; }
command -v zig > /dev/null || { echo "make-release: needs zig" >&2; exit 1; }
grep -q "^const PROGRAM_VERSION: StringView = \"$VERSION\";" "$HERE/src/version.cee" ||
    { echo "make-release: src/version.cee and ceesafe.toml have different versions" >&2; exit 1; }

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
rm -rf "$OUT"
mkdir -p "$OUT"
cd "$HERE"

if [ -z "${1:-}" ]; then
    xcrun stapler validate "$APP" > /dev/null || { echo "make-release: run tools/notarize.sh --build first" >&2; exit 1; }
    [ "$("$APP/Contents/MacOS/ceedocker" --version)" = "ceedocker $VERSION" ] ||
        { echo "make-release: out/CeeDocker.app is of another version" >&2; exit 1; }
    ditto -c -k --keepParent "$APP" "$OUT/ceedocker-macos-arm64.zip"
fi

for arch in x64 arm64; do
    case $arch in
        x64) cpu=x86_64 ;;
        arm64) cpu=arm64 ;;
    esac
    ARCH=$cpu CEESAFEC=$CEESAFEC tools/build-windows.sh
    mkdir -p "$WORK/$arch" "$WORK/win-$arch/wsl"
    cp out/windows/ceedocker-linux "$WORK/$arch/ceedocker"
    cp packaging/systemd/ceedocker-daemon.service LICENSE THIRD_PARTY_NOTICES.md "$WORK/$arch/"
    # Without macOS's own attributes, of which GNU tar warns.
    COPYFILE_DISABLE=1 tar --no-xattrs -C "$WORK/$arch" -czf "$OUT/ceedocker-linux-$arch.tar.gz" .
    cp out/windows/ceedocker.exe out/windows/CeeDocker.ico out/windows/install.ps1 LICENSE THIRD_PARTY_NOTICES.md "$WORK/win-$arch/"
    cp packaging/web/install.sh "$OUT/ceedocker-linux-$arch.tar.gz" "$WORK/win-$arch/wsl/"
    (cd "$WORK/win-$arch/wsl" && shasum -a 256 "ceedocker-linux-$arch.tar.gz" > SHA256SUMS)
    (cd "$WORK/win-$arch" && zip -q -X -r "$OUT/ceedocker-windows-$arch.zip" .)
done
(cd "$OUT" && shasum -a 256 -- *.zip *.tar.gz > SHA256SUMS && cat SHA256SUMS)
echo "make-release: $VERSION is ready in $OUT"
