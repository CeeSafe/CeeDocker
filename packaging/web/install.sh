#!/bin/sh
# Installs CeeDocker for the user who runs this, or updates it, from a GitHub release
# (https://github.com/CeeSafe/CeeDocker; docs/install.md):
#
#   curl -fsSL https://ceesafe.github.io/CeeDocker/install.sh | sh
#   curl -fsSL https://ceesafe.github.io/CeeDocker/install.sh | sh -s -- OPTIONS
#
#   --packages     on Linux, also installs the packages that it needs, with sudo (Debian, Ubuntu and Fedora)
#   --no-service   does not start it now and at each login
#   --remove       removes CeeDocker, but not its images, containers and volumes
#   --from FOLDER  takes the release's files from FOLDER instead of downloading them
#
# CEEDOCKER_VERSION=v0.1.0 installs that release instead of the latest.
# Each file is checked against the release's SHA256SUMS before anything is installed.
set -eu

# All of it is in functions, which the last line starts: a download that breaks off runs nothing.
repo="CeeSafe/CeeDocker"
team=68PG74DU2D
unit=ceedocker-daemon.service

say() {
    echo "ceedocker install: $*"
}

fail() {
    echo "ceedocker install: $*" >&2
    exit 1
}

has() {
    command -v "$1" > /dev/null 2>&1
}

download() {
    if has curl; then
        curl -fsSL "$1" -o "$2" || fail "cannot download $1"
    elif has wget; then
        wget -q "$1" -O "$2" || fail "cannot download $1"
    else
        fail "needs curl or wget"
    fi
}

checksum() {
    if has sha256sum; then
        sha256sum "$1" | cut -d ' ' -f 1
    elif has shasum; then
        shasum -a 256 "$1" | cut -d ' ' -f 1
    else
        fail "needs sha256sum or shasum"
    fi
}

# Puts the file $1 of the release into $work, checked.
get() {
    if [ -n "$from" ]; then
        [ -f "$from/$1" ] && [ -f "$from/SHA256SUMS" ] || fail "$from has no $1 with its SHA256SUMS"
        cp "$from/$1" "$from/SHA256SUMS" "$work/"
    else
        # CEEDOCKER_DOWNLOAD_BASE (a URL of a folder with the files) is for tests.
        if [ -n "${CEEDOCKER_DOWNLOAD_BASE:-}" ]; then
            base=$CEEDOCKER_DOWNLOAD_BASE
        elif [ "$version" = latest ]; then
            base="https://github.com/$repo/releases/latest/download"
        else
            base="https://github.com/$repo/releases/download/$version"
        fi
        say "downloading $1 ($version)"
        download "$base/$1" "$work/$1"
        download "$base/SHA256SUMS" "$work/SHA256SUMS"
    fi
    expected=$(grep "  $1\$" "$work/SHA256SUMS" | cut -d ' ' -f 1) || true
    [ -n "$expected" ] || fail "SHA256SUMS has no line for $1"
    [ "$(checksum "$work/$1")" = "$expected" ] || fail "$1 does not match its SHA-256 in SHA256SUMS; nothing was installed"
}

path_hint() {
    case ":$PATH:" in
        *":$bin:"*) ;;
        *)
            say "add it to your PATH, for example in ~/.zshrc or ~/.bashrc:"
            echo "    export PATH=\"$bin:\$PATH\""
            ;;
    esac
}

# ---- macOS

mac() {
    app=/Applications/CeeDocker.app
    if [ "$action" = remove ]; then
        if [ -d "$app" ]; then
            mac_daemon > /dev/null
            sh "$app/Contents/Resources/install.sh" --remove
        fi
        [ ! -L "$bin/ceedocker" ] || rm -f "$bin/ceedocker"
        say "removed. Apple's container and all your data are as they were"
        return
    fi
    [ "$arch" = arm64 ] || fail "needs a Mac with Apple silicon"
    get ceedocker-macos-arm64.zip
    ditto -x -k "$work/ceedocker-macos-arm64.zip" "$work/new"
    codesign --verify --deep --strict -R="anchor apple generic and certificate leaf[subject.OU] = \"$team\"" "$work/new/CeeDocker.app" ||
        fail "the app does not have the signature of CeeDocker's makers; nothing was installed"
    # An app keeps its name while its files change below it: the service has to start anew.
    was_running=$(mac_daemon)
    if [ "$service" = yes ]; then
        sh "$work/new/CeeDocker.app/Contents/Resources/install.sh"
    else
        sh "$work/new/CeeDocker.app/Contents/Resources/install.sh" --no-login
    fi
    mkdir -p "$bin"
    ln -sf "$app/Contents/MacOS/ceedocker" "$bin/ceedocker"
    path_hint
    if ! has container && [ ! -x /usr/local/bin/container ]; then
        say "one thing is missing: Apple's container, which runs the containers. Install its latest .pkg from"
        echo "    https://github.com/apple/container/releases"
        say "then start CeeDocker with: ceedocker engine start"
    elif [ -n "$was_running" ]; then
        "$bin/ceedocker" engine start < /dev/null
    else
        say "start it with: ceedocker engine start"
    fi
}

# Ends the installed app's daemon, and prints its number. The containers go on.
mac_daemon() {
    pid=$(cat "$HOME/.ceedocker/run/daemon.pid" 2> /dev/null) || return 0
    case "$(ps -o command= -p "$pid" 2> /dev/null)" in
        "$app/Contents/"*"MacOS/ceedocker daemon"*) ;; # also the one that the menu bar icon started
        *) return 0 ;;
    esac
    kill "$pid"
    for _ in 1 2 3 4 5 6 7 8 9 10; do
        kill -0 "$pid" 2> /dev/null || break
        sleep 1
    done
    echo "$pid"
}

# ---- Linux

# Runs systemctl for the user's services, or for root for those of the machine.
ctl() {
    if [ "$(id -u)" = 0 ]; then
        systemctl "$@"
    else
        XDG_RUNTIME_DIR=${XDG_RUNTIME_DIR:-/run/user/$(id -u)} systemctl --user "$@"
    fi
}

linux() {
    if [ "$(id -u)" = 0 ]; then
        units=/etc/systemd/system
    else
        units="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"
    fi
    if [ "$action" = remove ]; then
        if [ -f "$units/$unit" ]; then
            ctl disable --now "$unit" 2> /dev/null || true
            rm -f "$units/$unit"
            ctl daemon-reload 2> /dev/null || true
        fi
        [ ! -L /usr/local/bin/ceedocker ] || [ "$(id -u)" != 0 ] || rm -f /usr/local/bin/ceedocker
        rm -f "$bin/ceedocker"
        say "removed. Containers that run go on, and your data is in ~/.ceedocker"
        return
    fi
    get "ceedocker-linux-$arch.tar.gz"
    mkdir -p "$work/new" "$bin"
    tar -xzf "$work/ceedocker-linux-$arch.tar.gz" -C "$work/new"
    [ "$packages" = no ] || linux_packages
    cp "$work/new/ceedocker" "$bin/ceedocker.new"
    chmod 755 "$bin/ceedocker.new"
    mv "$bin/ceedocker.new" "$bin/ceedocker" # also replaces one that runs
    say "installed $bin/ceedocker"
    if [ "$(id -u)" = 0 ]; then
        # Root's usual PATH has no ~/.local/bin.
        ln -sf "$bin/ceedocker" /usr/local/bin/ceedocker
    else
        path_hint
    fi
    missing_packages
    [ "$service" = no ] || linux_service
    say "'ceedocker doctor' says what works and what is missing"
}

linux_service() {
    if ! ctl show-environment > /dev/null 2>&1; then
        say "systemd does not run here for you, so CeeDocker does not start by itself. Start it with: ceedocker daemon &"
        if grep -qi microsoft /proc/version 2> /dev/null; then
            say "In WSL, put these two lines into /etc/wsl.conf, run 'wsl --shutdown' in Windows, and run this again:"
            printf '    [boot]\n    systemd=true\n'
        fi
        return
    fi
    mkdir -p "$units" "$HOME/.ceedocker/run"
    if [ "$(id -u)" = 0 ]; then
        sed "s|%h|$HOME|g; s|^Environment=CEEDOCKER_BACKEND.*|&\nEnvironment=HOME=$HOME|; s|^WantedBy=.*|WantedBy=multi-user.target|" \
            "$work/new/$unit" > "$units/$unit"
    else
        cp "$work/new/$unit" "$units/$unit"
    fi
    chmod 644 "$units/$unit"
    ctl daemon-reload
    ctl enable "$unit" 2> /dev/null
    ctl restart "$unit"
    say "CeeDocker runs, now and at each start (service $unit)"
    if [ "$(id -u)" != 0 ] && [ "$(loginctl show-user "$(id -un)" -p Linger --value 2> /dev/null)" = no ]; then
        say "it stops when you log out. To let it go on: loginctl enable-linger"
    fi
}

# The names of the packages for this system, or nothing if they are not known.
package_names() {
    # For networks: as root those of CNI, else pasta. What a system does not have is left out.
    if has apt-get; then
        init=tini-static
        apt-cache show tini-static > /dev/null 2>&1 || init=catatonit
        for name in crun skopeo umoci openssl "$init" iptables containernetworking-plugins passt uidmap dbus-user-session; do
            if apt-cache show "$name" > /dev/null 2>&1; then echo "$name"; fi
        done
    elif has dnf; then
        printf '%s\n' crun skopeo umoci openssl catatonit iptables-nft containernetworking-plugins passt shadow-utils util-linux-script
    fi
}

linux_packages() {
    sudo=
    if [ "$(id -u)" != 0 ]; then
        has sudo || fail "--packages needs root or sudo"
        sudo=sudo
    fi
    if has apt-get; then
        $sudo apt-get update -qq < /dev/null || fail "apt-get update failed"
        # shellcheck disable=SC2046
        $sudo env DEBIAN_FRONTEND=noninteractive apt-get install -y -q --no-install-recommends $(package_names) < /dev/null ||
            fail "the packages could not be installed"
    elif has dnf; then
        # shellcheck disable=SC2046
        $sudo dnf install -y --setopt=install_weak_deps=False $(package_names) < /dev/null || fail "the packages could not be installed"
    else
        say "the packages for this system are not known: see https://github.com/$repo/blob/main/docs/install.md"
    fi
}

missing_packages() {
    missing=
    has crun || has runc || missing="crun"
    has skopeo || missing="$missing skopeo"
    has umoci || missing="$missing umoci"
    if [ "$(id -u)" = 0 ]; then
        has iptables || missing="$missing iptables"
        [ -x /opt/cni/bin/bridge ] || [ -x /usr/lib/cni/bridge ] || [ -x /usr/libexec/cni/bridge ] ||
            missing="$missing containernetworking-plugins"
    else
        has pasta || has slirp4netns || missing="$missing passt"
        has newuidmap || missing="$missing uidmap"
    fi
    [ -n "$missing" ] || return 0
    say "still missing: ${missing# }"
    names=$(package_names | tr '\n' ' ')
    if has apt-get && [ -n "$names" ]; then
        echo "    sudo apt-get install $names"
    elif [ -n "$names" ]; then
        echo "    sudo dnf install $names"
    fi
}

main() {
    action=install
    service=yes
    packages=no
    from=
    while [ $# -gt 0 ]; do
        case "$1" in
            --packages) packages=yes ;;
            --no-service) service=no ;;
            --remove) action=remove ;;
            --from)
                [ $# -gt 1 ] || fail "--from needs a folder"
                from=$2
                shift
                ;;
            *) fail "unknown option $1; there are --packages, --no-service, --remove and --from FOLDER" ;;
        esac
        shift
    done
    version="${CEEDOCKER_VERSION:-latest}"
    bin="$HOME/.local/bin"
    case "$(uname -m)" in
        x86_64 | amd64) arch=x64 ;;
        arm64 | aarch64) arch=arm64 ;;
        *) fail "there is no CeeDocker for $(uname -m)" ;;
    esac
    work=$(mktemp -d)
    trap 'rm -rf "$work"' EXIT
    trap 'exit 1' INT TERM
    case "$(uname -s)" in
        Darwin) mac ;;
        Linux) linux ;;
        *) fail "there is no CeeDocker for $(uname -s); on Windows use install.ps1" ;;
    esac
}

main "$@"
