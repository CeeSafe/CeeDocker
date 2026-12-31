# Install

CeeDocker is one program, `ceedocker`. The same line installs and updates it.

| System | Command |
|---|---|
| macOS, Apple silicon | `curl -fsSL https://ceesafe.github.io/CeeDocker/install.sh \| sh` |
| Linux, also with the packages it needs | `curl -fsSL https://ceesafe.github.io/CeeDocker/install.sh \| sh -s -- --packages` |
| Windows 11, in PowerShell | `irm https://ceesafe.github.io/CeeDocker/install.ps1 \| iex` |

The script downloads the latest [release](https://github.com/CeeSafe/CeeDocker/releases), checks its SHA-256, and then:

- **On macOS** puts the app into `/Applications`, its icon into the menu bar, and `ceedocker` into `~/.local/bin`. The app is signed and notarized. Apple's
  [`container`](https://github.com/apple/container/releases) runs the containers: install its `.pkg` yourself. The script says so if it is missing.
- **On Linux** puts `ceedocker` into `~/.local/bin` and runs its daemon as a service: yours, or the system's if you are root. `--packages` uses `sudo`, and
  knows Debian, Ubuntu and Fedora. Without it, the script lists what is missing.
- **On Windows** puts the engine and its packages into your default WSL distribution, where Linux asks for your password, and the tray icon into your user folder. If you have no
  distribution yet, run `wsl --install -d Ubuntu` first. For `docker` itself, see [Docker's client on Windows](#dockers-client-on-windows).

| Option of `install.sh` | Meaning |
|---|---|
| `--packages` | Linux: also installs the packages it needs |
| `--no-service` | Does not start CeeDocker now and at each login |
| `--remove` | Removes CeeDocker, but not your images, containers and volumes |
| `--from FOLDER` | Takes the release's files from a folder, for a computer without Internet |

`CEEDOCKER_VERSION=v0.1.0` in the environment installs that release instead of the latest. Containers go on during an update.

The rest of this page is for building it yourself, and for special cases.

## What you need

### To build

- [CeeSafe](https://github.com/CeeSafe/CeeSafe)'s compiler, `ceesafec`, in exactly version **0.95.139**. `ceesafe.toml` pins it. If another version is installed,
  the scripts in `tools/` use the copy `~/.ceesafe/bin/ceesafec-VERSION`, where there is one.
- These repositories, checked out next to each other. `ceesafe.toml` finds them by path. `ceesafec fetch` downloads the
  packages of [CeeSafe.Web](https://github.com/CeeSafe/CeeSafe.Web):

```text
<folder>/
├── CeeSafeLibs/          github.com/CeeSafe/CeeSafeLibs
└── CeeSafeApps/
    ├── CeeDocker/        this repository
    ├── CeeUI/            github.com/CeeSafe/CeeUI
    ├── ceetls/           github.com/CeeSafe/ceetls
    └── sqlite/           github.com/CeeSafe/sqlite
```

CeeUI has to be at version 0.13.0, as later ones may need a newer compiler: `git -C CeeUI checkout v0.13.0`.

### To run on macOS

- A Mac with Apple silicon.
- Apple's [`container`](https://github.com/apple/container) at `/usr/local/bin/container`. Use 1.8.0 or later: 0.5.0 works too, with [known problems](limitations.md#apple-container-050).

### To run on Linux

Works on `x86_64` and `arm64`, and in WSL2 on Windows 11.

| Package | Needed for |
|---|---|
| `crun`, or `runc` | Running containers. Required; `crun` is used if you have both. |
| `skopeo` and `umoci` | Pushing images, and pulling those that [CeeDocker does not download itself](image-layers-design.md#pulling) |
| GNU `tar` and `findutils` | Images that [share their layers](image-layers-design.md), as root. Without them, each is a full copy. |
| `containernetworking-plugins` and `iptables` | Networks and published ports, as root |
| `passt` (for `pasta`), or `slirp4netns` | Networks and published ports, without root |
| `uidmap` | Users other than root in containers, without root |
| `tini-static`, or `catatonit` | `--init` |
| `util-linux` (for `script`) | Terminals: `-t` |

### Optional, on both

| Tool | Needed for |
|---|---|
| `docker` | Using CeeDocker through the Docker client |
| `openssl` | HTTPS for [local domains](domains.md) |
| `cloudflared`, `ssh` or `bore` | [`ceedocker share`](cli.md#share-a-port) |
| `kind`, `k3s` or `minikube`, and `kubectl` | [`ceedocker k8s`](cli.md#kubernetes) |

## Build

```sh
cd CeeSafeApps/CeeDocker
ceesafec fetch
ceesafec build        # makes out/ceedocker
```

If the build stops with an error in `ceeui_desktop`, check that `../CeeUI` is on its `main` branch.

## Install on macOS

Put the program on your `PATH`. With a link, it stays current when you build again:

```sh
mkdir -p ~/.local/bin
ln -sf "$(pwd)/out/ceedocker" ~/.local/bin/ceedocker
```

To make the desktop app as well:

```sh
./tools/make-app.sh          # builds, then makes out/CeeDocker.app
./packaging/macos/install.sh # puts it in /Applications, and its icon in the menu bar at each login
```

`install.sh --no-login` leaves the login out, and `--remove` takes both away. [The icon](desktop.md#the-icon-in-the-menu-bar-on-macos) starts
and stops the engine.

To use the faster [`shared-vm` engine](engines.md#shared-vm), build its Linux program too. Do this before
`make-app.sh` if you want it inside the app:

```sh
brew install zig
./tools/build-linux.sh       # makes out/ceedocker-linux-arm64
```

## Install on Linux

```sh
./packaging/linux/install.sh              # copies the program to ~/.local/bin
./packaging/linux/install.sh --systemd    # also runs the daemon as a user service
```

## Install on Windows

On Windows the engine is CeeDocker in WSL2. Install it there first, [as on Linux](#install-on-linux) with `--systemd`. Windows then
gets an icon beside the clock, the control panel, and `ceedocker` as a command.

If your user in WSL is root, there is no user service: make one of the system from `packaging/systemd/ceedocker-daemon.service`, with
`/root` for `%h`, `Environment=HOME=/root` and `WantedBy=multi-user.target`. Also put the program into the login `PATH`, which leaves
`~/.local/bin` out for root: `ln -s ~/.local/bin/ceedocker /usr/local/bin/`.

Then build the part for Windows:

```sh
tools/build-windows.sh        # on a Mac or Linux, with zig: makes out/windows/
```

`out/windows/ceedocker-linux` is the program for WSL. Both have to be of the same version. Copy the folder to Windows, and there run

```powershell
powershell -ExecutionPolicy Bypass -File install.ps1             # -NoLogin: do not start the icon at each login
```

It copies `ceedocker.exe` to `%LOCALAPPDATA%\Programs\CeeDocker` and needs no administrator. It also starts the icon, again after an update,
for WSL and its containers stop without it. Then open **CeeDocker** from the Start
menu. [The tray icon](desktop.md#the-tray-icon-on-windows) says what it does.

### Docker's client on Windows

For `docker` in a Windows terminal, put these files of Docker's into the folder before you run `install.ps1`:

| File | From |
|---|---|
| `docker.exe` | The `.zip` in <https://download.docker.com/win/static/stable/x86_64/> |
| `docker-compose.exe`, for `docker compose` | `docker-compose-windows-x86_64.exe` of <https://github.com/docker/compose/releases> |
| `docker-buildx.exe`, for `docker build` | `buildx-*.windows-amd64.exe` of <https://github.com/docker/buildx/releases> |

It installs them, puts its folder into your `PATH`, and runs `ceedocker setup --use`. That makes the Docker context `ceedocker`, over TLS to
`127.0.0.1:2376`, and Docker's client uses it from then on. The engine needs `openssl` in WSL for the certificates.

**Keep the certificate to yourself.** Who has it can use the engine, and so read and change your files in WSL. Docker keeps it in
`.docker\contexts` in your Windows user folder, and CeeDocker in `~/.ceedocker/certs/docker` in WSL. To make a new one, run in WSL
`ceedocker tls off`, then in Windows `ceedocker engine stop`, `ceedocker engine start` and `ceedocker setup --use`.

| Variable in Windows | Meaning |
|---|---|
| `CEEDOCKER_WSL_DISTRO` | The distribution with the engine; without it, WSL's default one |
| `CEEDOCKER_WSL_PROGRAM` | CeeDocker's path there; without it, `ceedocker` in the login shell's `PATH` |

### An engine on another computer

`ceedocker.exe` can use an engine that is not in WSL, for example on the Mac that a Windows virtual machine runs on. It goes there over
SSH, and Windows needs no WSL. The other computer needs CeeDocker of the same version, and has to accept this one's SSH key without a
password. Connect once with `ssh me@mac` to make the computer known, and then set the variable before you run `install.ps1`:

```powershell
[Environment]::SetEnvironmentVariable('CEEDOCKER_SSH_HOST', 'me@mac', 'User')
```

The icon, the control panel and `ceedocker` then act on that engine. **Paths are the other computer's**, also in `-v` and for a build, and
its containers' ports are on its address. `ceedocker setup` does not work this way: for Docker's client, forward a port to
`~/.ceedocker/run/docker.sock` there with `ssh -L 127.0.0.1:2375:/path/to/docker.sock`, and set `DOCKER_HOST` to `tcp://127.0.0.1:2375`.
Every program on this Windows computer can use that port.

## Start it

```sh
ceedocker doctor          # what is installed, and what is missing
ceedocker engine start    # on macOS: starts the engine and the Docker API
```

On Linux there is no engine to start, and `engine start` does not start the Docker API. For that, install with `--systemd`, or run
`ceedocker daemon` and leave it running.

`doctor` marks each item:

| Mark | Meaning |
|---|---|
| `[OK]` | Working |
| `[!]` | Optional, or not started |
| `[X]` | Missing, and required |

## Use it from the Docker client

```sh
ceedocker setup                      # makes a Docker context named "ceedocker"
docker --context ceedocker ps
```

`ceedocker setup --use` also makes it the context that `docker` uses by default. Other tools can use the socket
directly:

```sh
export DOCKER_HOST="unix://$HOME/.ceedocker/run/docker.sock"
```

## Remove it

On Linux, if you installed with `--systemd`, first remove the service:

```sh
systemctl --user disable --now ceedocker-daemon.service
rm ~/.config/systemd/user/ceedocker-daemon.service
systemctl --user daemon-reload
```

On Windows, run `install.ps1 -Remove`.

Then, on macOS and Linux:

```sh
ceedocker engine stop
docker context rm ceedocker      # if you ran setup
rm ~/.local/bin/ceedocker
```

With `apple-container`, `engine stop` stops Apple's `container` as a whole, and with it any containers you started without
CeeDocker.

What is left is your data: `~/.ceedocker`, which on Linux holds all images, containers and volumes, and on macOS what
Apple's `container` stores itself. On Linux, the files of some containers belong to other users, so remove the
containers and images with `ceedocker` first.
