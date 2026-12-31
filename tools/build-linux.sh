#!/bin/sh
# Builds out/ceedocker-linux-arm64, the program the shared-vm backend runs inside its VM, on this Mac.
# Needs zig (brew install zig), as the C compiler and C library for Linux.
#
#   tools/build-linux.sh     CEESAFEC=path/to/ceesafec to use another compiler
set -eu

HERE=$(cd "$(dirname "$0")/.." && pwd)
CEESAFEC=${CEESAFEC:-$HERE/tools/ceesafec.sh}
command -v zig >/dev/null || { echo "error: zig is needed to build for Linux: brew install zig" >&2; exit 1; }

mkdir -p "$HERE/out"
CC=$(mktemp "${TMPDIR:-/tmp}/ceedocker-zigcc.XXXXXX")
trap 'rm -f "$CC"' EXIT
# Without debug information (-s), which has this machine's paths and is most of the file.
printf '#!/bin/sh\ncase " $* " in *" -c "*) ;; *) set -- "$@" -s ;; esac\nexec zig cc -target aarch64-linux-musl -w "$@"\n' > "$CC"
chmod +x "$CC"
(cd "$HERE" && "$CEESAFEC" build --target linux --cc "$CC" -o out/ceedocker-linux-arm64)
echo "build-linux: ready at $HERE/out/ceedocker-linux-arm64"
