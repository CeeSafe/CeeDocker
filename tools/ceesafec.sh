#!/bin/sh
# Runs the compiler in the version that ceesafe.toml pins: the installed ceesafec, or if that is another version, the copy
# ~/.ceesafe/bin/ceesafec-VERSION. Without such a copy the installed one runs, and says what it needs.
#
#   tools/ceesafec.sh check     any ceesafec command
set -eu

HERE=$(cd "$(dirname "$0")/.." && pwd)
PINNED=$(sed -n 's/^ceesafec *= *"=\([0-9.]*\)".*/\1/p' "$HERE/ceesafe.toml")
COPY="$HOME/.ceesafe/bin/ceesafec-$PINNED"
is_pinned() { [ "$("$1" --version 2>/dev/null)" = "ceesafec $PINNED" ]; }

if [ -n "$PINNED" ] && ! is_pinned ceesafec && [ -x "$COPY" ] && is_pinned "$COPY"; then
    echo "ceesafec.sh: using $COPY" >&2
    exec "$COPY" "$@"
fi
exec ceesafec "$@"
