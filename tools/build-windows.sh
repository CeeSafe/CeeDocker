#!/bin/sh
# Makes out/windows/ on a Mac or Linux: ceedocker.exe, its icon and install.ps1, to copy to a Windows computer.
# Also makes the Linux program for WSL there, ceedocker-linux.
#
#   tools/build-windows.sh     needs `zig`; ARCH=arm64 for Windows on ARM, CEESAFEC=path/to/ceesafec for another compiler
set -eu

HERE=$(cd "$(dirname "$0")/.." && pwd)
CEESAFEC=${CEESAFEC:-$HERE/tools/ceesafec.sh}
ARCH=${ARCH:-x86_64}
case $ARCH in
    x86_64) CPU=x86_64 ;;
    arm64) CPU=aarch64 ;;
    *) echo "build-windows: ARCH is x86_64 or arm64, not $ARCH" >&2; exit 2 ;;
esac
command -v zig > /dev/null || { echo "build-windows: needs zig" >&2; exit 1; }

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
# The libraries are for the link only.
cat > "$WORK/cc-windows" <<EOF
#!/bin/sh
for arg in "\$@"; do
    [ "\$arg" != -c ] || exec zig cc -target $CPU-windows-gnu -w "\$@"
done
exec zig cc -target $CPU-windows-gnu -w "\$@" -lws2_32 -lbcrypt -lcrypt32 -ladvapi32 -liphlpapi -luser32 -lgdi32 \\
    -lshell32 -lshlwapi -lole32 -loleaut32 -luuid -lcomdlg32 -lwinspool -ldwmapi -limm32
EOF
# Without debug information (-s), which has this machine's paths and is most of the file.
cat > "$WORK/cc-linux" <<EOF
#!/bin/sh
case " \$* " in *" -c "*) ;; *) set -- "\$@" -s ;; esac
exec zig cc -target $CPU-linux-musl -w "\$@"
EOF
chmod +x "$WORK/cc-windows" "$WORK/cc-linux"

cd "$HERE"
mkdir -p out/windows
"$CEESAFEC" build --target windows --arch "$ARCH" --cc "$WORK/cc-windows" -o out/windows/ceedocker.exe
"$CEESAFEC" build --target linux --arch "$ARCH" --cc "$WORK/cc-linux" -o out/windows/ceedocker-linux
rm -f out/windows/ceedocker.pdb
cp packaging/windows/install.ps1 assets/tray/CeeDocker.ico out/windows/
echo "build-windows: ready in $HERE/out/windows"
