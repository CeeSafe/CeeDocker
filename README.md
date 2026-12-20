# CeeDocker

A lightweight, Kiri-inspired container and VM runtime manager written in pure **[CeeSafe](https://github.com/CeeSafe/CeeSafe)** (zero `unsafe`, no garbage collector).

On macOS, **CeeDocker** wraps Apple's native **[`apple/container`](https://github.com/apple/container)** runtime (lightweight per-container Linux VMs via `Virtualization.framework`) behind a runtime-agnostic `RuntimeBackend` interface, and also integrates **[CeeVM](https://github.com/CeeSafe/CeeVM)** virtual machines via `CEEDOCKER_BACKEND=ceevm` or `ceedocker machine`.

It ships as a single native binary (`out/ceedocker`) and a signed macOS app bundle (`out/CeeDocker.app`) combining:

- **Native desktop UI** built with **CeeUI** (plus headless screenshot rendering)
- **Docker Engine API v1.45 Unix socket daemon** (`~/.ceedocker/run/docker.sock`) with live bidirectional streaming `docker exec -i/-it`
- **Built-in `ceedocker compose`** YAML runner (no external Compose plugin required)
- **Local dev domains (`*.ceedocker.local`)** HTTP & **native `ceetls_tls` HTTPS** reverse proxies with local CA management
- **Kiri-style CLI** (`engine`, `doctor`, `diag`, `setup`, `build`, `compose`, `domains`, `import`, `share`, `k8s`, `machine`, and container/image/network/volume CRUD)

---

## Architecture

```mermaid
flowchart TD
    UI["CeeUI Desktop App<br/>(src/desktop.cee)"] --> BE
    CLI["ceedocker CLI<br/>(src/cli.cee, src/extras.cee)"] --> BE
    CMP["Built-in Compose<br/>(src/compose.cee)"] --> BE
    DKR["docker CLI"] --> SOCK["Unix Socket Daemon<br/>~/.ceedocker/run/docker.sock<br/>(src/daemon.cee)"]
    SOCK --> API["Docker Engine API v1.45 Router<br/>(src/docker_api.cee)"]
    API --> BE
    HTTP["HTTP / HTTPS Reverse Proxy<br/>:8080 / :8443 via ceetls_tls<br/>(src/proxy.cee)"] --> BE
    BE{"RuntimeBackend<br/>(src/model.cee, src/backends.cee)"}
    BE --> AC["AppleContainerBackend<br/>/usr/local/bin/container<br/>(src/apple_container.cee)"]
    BE --> CV["CeeVmBackend<br/>ceevm ctl<br/>(src/ceevm_backend.cee)"]
    BE --> LX["LinuxNativeBackend<br/>crun / runc + OCI v1.0.2<br/>(src/linux_backend.cee, src/oci_spec.cee)"]
```

### Source Layout

| Path | Responsibility |
|---|---|
| `src/main.cee` | Entry point: launches desktop UI (no args), headless screenshot mode, or CLI dispatcher |
| `src/model.cee` | Runtime-agnostic domain types (`ContainerInfo`, `ImageInfo`, `NetworkInfo`, `VolumeInfo`, `EngineStatus`, `CreateSpec`, `RuntimeSnapshot`) and the `RuntimeBackend` interface |
| `src/backends.cee` | `CEEDOCKER_BACKEND` selection (`apple-container`, `ceevm`, `linux-native`) |
| `src/apple_container.cee` | macOS backend wrapping Apple's `container` CLI (`--format json`) |
| `src/ceevm_backend.cee` | CeeVM backend wrapping `ceevm ctl` virtual machines |
| `src/oci_spec.cee` | Pure CeeSafe OCI Runtime Specification v1.0.2 (`config.json`) generator for `crun` / `runc` |
| `src/linux_net.cee` | CNI networking (`loopback`, `bridge` + `host-local`, `portmap`), deterministic `10.88.x.0/24` subnets, and rootless user-mode networking (`pasta` / `slirp4netns` via `unshare -Urn`) |
| `src/linux_build.cee` | Pure CeeSafe Dockerfile builder (`FROM ... AS stage`, `COPY --from=stage`, `ARG`, `USER`, `.dockerignore`, `WORKDIR`, `ENV`, `LABEL`, `COPY`/`ADD`, `RUN`, `CMD`, `ENTRYPOINT`) |
| `src/linux_backend.cee` | Linux native daemonless backend wrapping `crun` (preferred) or `runc` with OverlayFS layering, `stdio.log` capture, CNI & rootless networking, Dockerfile builds, and tarball / `skopeo`+`umoci` image unpacking |
| `src/docker_api.cee` | Docker Engine API v1.45 router (filters, multiplexed logs, `101 UPGRADED` exec, `top`, `stats`, `wait`, `events`, `cp`, `rename`, `POST /build`) |
| `src/daemon.cee` | Concurrent `AsyncUnixListener` daemon (`Async.tasks`) with binary HTTP/chunked decoding and live bidirectional streaming `exec` relay |
| `src/compose.cee` | Zero-dependency Compose YAML subset parser & runner (`up`, `stop`, `restart`, `down`, `ps`, `logs`) |
| `src/proxy.cee` | Dynamic `Host`-routed `*.ceedocker.local` HTTP (`:8080`) and native `ceetls_tls` HTTPS (`:8443`) proxies, lifecycle management, and local Root CA / wildcard cert generator |
| `src/meta.cee` | Local persistence in `~/.ceedocker/{created,exec}.tsv` for container creation timestamps and Docker exec specs |
| `src/extras.cee` | `diag report`, `import`, `share`, and `k8s` commands |
| `src/cli.cee` | CLI command dispatcher, `engine`, `doctor`, `setup`, `machine`, and CRUD commands |
| `src/desktop.cee` | Native `CeeUI` dark-mode Control Center and `--screenshot` headless renderer |
| `src/paths.cee` | `~/.ceedocker/{run/, logs/, certs/}` paths, file helpers, and formatting utilities |
| `src/json_helpers.cee` | Safe JSON read/encode helpers built on `CeeSafeLibs/json` |
| `assets/CeeDocker.icns` | macOS application icon |
| `tools/make-app.sh` | Assembles and signs `out/CeeDocker.app` |
| `tools/smoke-test.sh` | Repeatable end-to-end verification suite with automatic cleanup |
| `packaging/systemd/ceedocker-daemon.service` | systemd user unit for `ceedocker daemon` on Linux |
| `packaging/linux/install.sh` | Linux installer (`~/.local/bin/ceedocker` + optional `--systemd`) |
| `.github/workflows/ci.yml` | GitHub Actions matrix CI (`ubuntu-latest` + `macos-15`) |

---

## Prerequisites

- **macOS** on Apple Silicon (macOS 15+ recommended for Apple `container`)
- **[CeeSafe](https://github.com/CeeSafe/CeeSafe)** compiler (`ceesafec >= 0.95.113`)
- **[Apple `container`](https://github.com/apple/container)** CLI installed at `/usr/local/bin/container` (tested with `0.5.0`; override via `CEEDOCKER_CONTAINER_BIN`)
- **Sibling CeeSafe packages** matching the relative paths in `ceesafe.toml`:
  ```text
  <root>/
  ├── CeeSafeLibs/json
  └── CeeSafeApps/
      ├── CeeDocker/     # this repo
      ├── CeeUI/         # ceeui, ceeui-desktop, ceeui-fonts
      ├── ceetls/        # ceetls/tls
      └── CeeVM/         # optional, for CeeVmBackend / `ceedocker machine`
  ```
- **Optional host tools:**
  - `docker` CLI (for using `~/.ceedocker/run/docker.sock` via a Docker context)
  - `openssl` / LibreSSL (for `ceedocker domains ca init`)
  - `cloudflared` or `ssh` (for `ceedocker share`)
  - `kind` and `kubectl` (for `ceedocker k8s`)

---

## Building from Source

```sh
cd ~/dev/CeeSafeApps/CeeDocker
ceesafec fetch
ceesafec check
ceesafec build            # produces out/ceedocker
```

Optional — bundle & sign the macOS `.app` (defaults to ad-hoc signing; set `CEEDOCKER_SIGN_IDENTITY` for a Developer ID certificate):

```sh
./tools/make-app.sh --no-build     # produces out/CeeDocker.app
```

Optional — put `ceedocker` on your `PATH` (stays automatically up to date after rebuilds):

```sh
ln -sf "$(pwd)/out/ceedocker" ~/.local/bin/ceedocker
```

---

## Quickstart

```sh
# 1. Check host runtime, socket, proxies, CA, and tools
ceedocker doctor

# 2. Start Apple container + the Docker Engine API Unix socket daemon
ceedocker engine start

# 3. (Optional) Register the `ceedocker` Docker CLI context
ceedocker setup            # use with: docker --context ceedocker ps
ceedocker setup --use      # or make it your active default context

# 4. (Optional) Initialize local Root CA + wildcard *.ceedocker.local cert
ceedocker domains ca init
ceedocker domains start            # HTTP:  http://127.0.0.1:8080
ceedocker domains start-https      # HTTPS: https://127.0.0.1:8443

# 5. Open the native CeeUI desktop app
open out/CeeDocker.app             # or run: ceedocker
```

---

## Desktop UI

Launch with `ceedocker`, `ceedocker ui`, or `open out/CeeDocker.app`.

| Tab | Capabilities |
|---|---|
| **Containers** | Quick-run form (`Image`, `Name`, `Port`), Start/Stop/Kill/Remove, **`Show system (buildkit)`** filter (off by default; badges system containers `[sys]`), Details card with live **Dev Domain** URL, **Fetch Logs**, and quick **Exec** command input for running containers |
| **Compose** | Groups containers automatically by `com.docker.compose.project` with per-service state, IP, and Start/Stop controls |
| **Images** | List cached OCI images, **Pull image**, **Build dir + Tag + Build** (via Apple BuildKit), Delete |
| **Volumes** | List, Create, and Delete volumes |
| **Networks** | List (mode, subnet, gateway), Create, and Delete networks |
| **Engine** | Apple `container` status + Start/Stop, Docker API socket daemon toggle, HTTP & HTTPS proxy toggles, and **Start All Services** / **Stop All Services** |

The sidebar shows live status indicators for the engine, Docker socket daemon, HTTP proxy, and HTTPS proxy, refreshing automatically every 3 seconds via background threads.

### Headless Screenshot Rendering

CeeUI's software renderer runs with no window required:

```sh
ceedocker ui --tab containers --screenshot containers.ppm
ceedocker ui --tab compose    --screenshot compose.ppm
ceedocker ui --tab images     --screenshot images.ppm
ceedocker ui --tab volumes    --screenshot volumes.ppm
ceedocker ui --tab networks   --screenshot networks.ppm
ceedocker ui --tab engine     --screenshot engine.ppm
```

Convert to PNG on macOS with `sips -s format png containers.ppm --out containers.png`.

---

## CLI Reference

### Engine, Diagnostics & Setup

| Command | Description |
|---|---|
| `ceedocker engine start\|stop\|restart\|status [--json]` | Manage Apple `container` and the Docker API socket daemon |
| `ceedocker daemon [--socket PATH]` | Run the Docker Engine API Unix socket daemon in the foreground |
| `ceedocker doctor [--json]` | Check Apple `container`, apiserver, socket, HTTP/HTTPS proxies, Local CA, and `docker` CLI |
| `ceedocker diag report [--out PATH]` | Generate a token-redacted diagnostic report (no private keys, tokens, or container env secrets) |
| `ceedocker setup [--use]` | Create/update the `ceedocker` Docker CLI context pointing at `~/.ceedocker/run/docker.sock` |

### Containers, Images, Networks & Volumes

| Command | Description |
|---|---|
| `ceedocker ps [-a\|--all]` | List running (or all) containers |
| `ceedocker inspect ID` | Inspect a container (raw JSON) |
| `ceedocker run [-d] [--rm] [--name N] [-p H:C] [-v S:D] [-e K=V] [--network NET] [--platform P] [-m MEM] IMAGE [CMD...]` | Create and run a container |
| `ceedocker start\|stop\|kill\|rm [-f] ID` | Manage container lifecycle |
| `ceedocker logs [-n N] ID` | Fetch container logs |
| `ceedocker exec [-i] [-t] [-it] ID CMD...` | Run commands or an interactive shell inside a running container |
| `ceedocker build [OPTIONS] [CONTEXT]` | Build an image from a Dockerfile via Apple `container build` |
| `ceedocker images` / `pull IMAGE` / `rmi IMAGE` | List, pull, and remove OCI images |
| `ceedocker networks` / `network create\|rm NAME` | Manage container networks |
| `ceedocker volumes` / `volume create\|rm NAME` | Manage container volumes |

### Built-in Compose

Pure CeeSafe YAML runner — works without installing Docker Desktop or any external Compose plugin:

```sh
ceedocker compose [-f compose.yml] up [-d]
ceedocker compose [-f compose.yml] stop
ceedocker compose [-f compose.yml] restart
ceedocker compose [-f compose.yml] ps
ceedocker compose [-f compose.yml] logs
ceedocker compose [-f compose.yml] down
```

Supported keys:
- `services.<name>.image`
- `services.<name>.build` (string context or `{ context, dockerfile }`; automatically passes `-f <context>/Dockerfile` so builds work from any CWD)
- `services.<name>.container_name`
- `services.<name>.platform` (e.g. `linux/amd64` under Rosetta on Apple Silicon, `linux/arm64`)
- `services.<name>.mem_limit` and `deploy.resources.limits.memory` (e.g. `2g`, `4G`, `2048m`, `4096MiB`)
- `services.<name>.command` (string or list)
- `services.<name>.working_dir`
- `services.<name>.ports` (`"HOST:CONTAINER[/proto]"`)
- `services.<name>.volumes` (relative `./` and `../` bind mounts resolve against the compose file directory)
- `services.<name>.environment` (map or list) and `env_file` (string or list)
- `services.<name>.labels` (map or list)
- `services.<name>.depends_on` (list or map form, topological startup order with cycle guard)
- Top-level `volumes:` and `networks:`

Notes:
- Every container is tagged with `com.docker.compose.project` and `com.docker.compose.service` so it appears grouped in the **Compose** UI tab and resolves as `<service>.ceedocker.local`.
- `compose restart` recreates services cleanly in topological order (avoiding Apple `container 0.5.0`'s transient `shuttingDown` race on immediate stop-then-start).

### Local Dev Domains & HTTPS (`*.ceedocker.local`)

Every running container with an IP automatically gets a route at `<container>.ceedocker.local`. Customize with container labels:

- `ceedocker.domain=api.ceedocker.local`
- `ceedocker.port=3000` (otherwise uses the first published container port, or `80`)

| Command | Description |
|---|---|
| `ceedocker domains routes [--json]` | Print active container routes |
| `ceedocker domains start\|stop\|status\|serve [--port 8080]` | Manage the HTTP reverse proxy (no `sudo` required) |
| `ceedocker domains start-https\|stop-https\|status-https\|serve-https [--port 8443]` | Manage the native `ceetls_tls` HTTPS reverse proxy |
| `ceedocker domains ca init\|status\|trust-hint` | Generate/inspect the local Root CA and named-curve P-256 wildcard cert (`~/.ceedocker/certs/{ca,wildcard}.{crt,key}`) |
| `ceedocker domains dns-hint` | Show optional `sudo container system dns create ceedocker.local` setup |

Test HTTPS without disabling verification:

```sh
curl --cacert ~/.ceedocker/certs/ca.crt \
  --resolve ceedocker.local:8443:127.0.0.1 \
  https://ceedocker.local:8443/
```

To trust the local CA system-wide on macOS:

```sh
ceedocker domains ca trust-hint
```

### Extra Operations & CeeVM Machines

| Command | Description |
|---|---|
| `ceedocker import [kiri\|orbstack\|desktop-linux] [--list]` | Detect local container runtimes and pull tagged images from Docker contexts |
| `ceedocker share <PORT> [--to USER@HOST]` | Expose a local port using `cloudflared` (quick tunnel) or `ssh -R` |
| `ceedocker k8s [status\|start\|stop\|delete]` | Detect `kubectl`/`kind`/`k3s`; creates/deletes a `ceedocker` `kind` cluster when `kind` is installed |
| `ceedocker machine [list\|status\|show\|start\|stop\|kill\|pause\|resume\|suspend\|compact\|logs\|clone\|snapshot\|snapshots\|revert\|snapshot-delete\|resize\|rm NAME]` | Manage **CeeVM** virtual machines right alongside Apple `container` |
| `ceedocker oci-spec [--rootless] [--no-net] [--name N] [--cpus N] [--memory MEM] [-e K=V] [-v S:D[:ro]] [-w DIR] [-l K=V] [-t] IMAGE [CMD...]` | Generate an OCI Runtime Spec v1.0.2 `config.json` (works on both macOS and Linux) |

### Linux Native Backend (`crun` / `runc`)

Set `CEEDOCKER_BACKEND=linux-native` on Linux (override the runtime binary with `CEEDOCKER_OCI_RUNTIME`):

- Uses `crun` (preferred) or `runc` directly — daemonless, storing state under `~/.ceedocker/linux/{images,containers,volumes,networks}/`.
- Generates OCI Runtime Spec v1.0.2 bundles via `src/oci_spec.cee`, including rootless user namespaces (`uidMappings`/`gidMappings` using the host UID/GID and omitting unmapped `gid=5` on `/dev/pts`), bind/tmpfs mounts, annotations (`io.ceedocker.image` + labels), and CPU/memory resource limits.
- `ceedocker pull <path.tar>` unpacks local rootfs tarballs via `tar -xf`; registry pulls (`ceedocker pull docker.io/...`) use optional `skopeo` + `umoci` (`unpack --rootless` when non-root).
- Supports `engine status|start|stop`, `doctor [--json]`, `daemon`, `build`, `compose`, `domains`, `ps [-a]`, `inspect`, `create`, `run`, `start`, `stop`, `kill`, `rename`, `rm [-f]`, `logs [-n N]`, `exec`, `images`, `pull`, `rmi`, `networks`/`network`, and `volumes`/`volume`.
- **OverlayFS rootfs layering:** rootful runs automatically mount `overlay` (`lowerdir`/`upperdir`/`workdir` -> `bundle/rootfs`) with clean `umount` on removal; rootless or unsupported kernels fall back cleanly to `cp -a`.
- **`stdio.log` capture:** `createContainer` redirects container stdout/stderr directly into `~/.ceedocker/linux/containers/<id>/stdio.log` (file-backed to avoid pipe EOF hangs), so `ceedocker logs`, `compose logs`, and `docker logs` all work.
- **CNI bridge networking & port mapping (`src/linux_net.cee`):** automatically wires `loopback`, `bridge` (`ceedocker0` `10.88.0.0/16` + per-network `10.88.<N>.0/24` subnets), and `portmap` (`-p H:C`) via `/usr/lib/cni` (or `/opt/cni/bin`) using `env` + JSON stdin, plus `--network host` and `--network none`, `/etc/resolv.conf`, and CNI `DEL` teardown on `rm`.
- **Rootless user-mode networking (`src/linux_net.cee`):** spawns a persistent `unshare -Urn` holder so `/proc/<holderPid>/ns/{net,user}` stay readable by the non-root user, attaches `pasta` (preferred, native `-t`/`-u` port forwarding) or `slirp4netns` (`10.0.2.100`, `add_hostfwd` via `slirp.sock`), joins those namespaces in OCI `config.json`, and tears both down on `rm`.
- **Pure-CeeSafe Dockerfile builder (`src/linux_build.cee`):** supports multi-stage builds (`FROM ... AS stage` + `COPY --from=stage`), `ARG` substitution, `USER` (`uid:gid`), `.dockerignore` filtering, `WORKDIR`, `ENV`, `LABEL`, `COPY`/`ADD`, `RUN` (with `\` line continuations), `CMD`, and `ENTRYPOINT`, persisting defaults in `image.json` and powering `ceedocker build`, `POST /build`, and `compose build:`.
- **Image management (`tag`, `push`, `save`, `load`):** CLI commands and Docker Engine API endpoints (`POST /images/{name}/tag`, `POST /images/{name}/push` via `skopeo`, `GET /images/{name}/get`, `POST /images/load`).
- **Zero-`python3` rootless networking:** `slirp4netns` `add_hostfwd` speaks directly over a native CeeSafe `AsyncUnixStream`.
- **OCI security hardening (`src/oci_spec.cee`):** drops `CAP_MKNOD` and `CAP_AUDIT_WRITE` from default capabilities and applies a baseline `linux.seccomp` policy (`SCMP_ACT_ERRNO` `EPERM` on high-risk syscalls like `kexec_load`, `mount`, `umount2`, `pivot_root`, `init_module`, `bpf`, `ptrace`, `userfaultfd`), verified live with `Seccomp: 2` under both `crun 1.21` and `runc 1.3.6`.
- **Linux packaging & CI:** install on Linux with `./packaging/linux/install.sh` (pass `--systemd` to enable `ceedocker-daemon.service`). Matrix CI runs `ceesafec check`, `fmt --check`, `build`, and `oci-spec` assertions on both Linux and macOS.
- **Shared `ActiveBackend` (`src/backends.cee`):** `desktop.cee` (CeeUI desktop & headless), `daemon.cee` (Docker Engine API v1.45), `compose.cee`, and `proxy.cee` all route seamlessly to `LinuxNativeBackend` (which auto-defaults on Linux when `CEEDOCKER_BACKEND` is unset).
- **Bridge `/etc/hosts` peer discovery:** containers on the same bridge network automatically get bidirectional `/etc/hosts` entries for container names and `com.docker.compose.service` aliases.
- **Live cgroup v2 `stats`, real image sizes & `pruneImages`:** `GET /containers/{id}/stats` reads real `memory.current`/`max`, `cpu.stat`, and `io.stat`; `images/index.tsv` records real directory sizes via `du -sb`; `POST /images/prune` removes unreferenced images and returns actual `ImagesDeleted` & `SpaceReclaimed`.
- **Exec streaming & `stop` timeout:** `ceedocker exec [-i] [-t] [-it]` streams directly with `ChildOptions.inherit()` (passing `-t` for TTY); `stopContainer` sends `TERM`, waits up to 10s, and escalates to `KILL`.
- **Verified on bare-metal Linux (Debian 13 `trixie`, kernel `6.12.122+deb13-amd64` `x86_64`, `cgroup2fs`):**
  - Native Linux `x86_64` build with `ceesafec 0.95.115` (`out/ceedocker`, 2.5M ELF), including headless `CeeUI` screenshot rendering (`2.4 MB` PPM).
  - Live `skopeo 1.18.0` + `umoci 0.4.7` pull/unpack of `docker.io/library/alpine:latest` (`3.25.1`, `x86_64`).
  - OverlayFS mount, `upper/` write capture, and clean `umount` on `rm`.
  - `stdio.log` capture of both stdout and stderr.
  - CNI `ceedocker0` (`10.88.0.x`), custom bridge (`10.88.1.x`), `--network none` isolation, `domains routes`, and live HTTP `curl` through CNI `portmap` (`127.0.0.1:18089 -> 10.88.0.4:8089`).
  - Rootless user-mode networking as non-root `debian` (`uid=1000`): live HTTP `curl` port forwarding verified with **both `pasta`** (`127.0.0.1:18090 -> 8090`) and **`slirp4netns`** (`10.0.2.100`, `127.0.0.1:18091 -> 8091`).
  - Pure-CeeSafe Dockerfile builds (`FROM`/`WORKDIR`/`ENV`/`LABEL`/`COPY`/`RUN` with line continuations/`CMD` defaults), `POST /build` via `ceedocker daemon`, and `compose build:`.
  - Real `docker` CLI (`29.6.1`) over `ceedocker daemon` Unix socket (`version`, `info`, `create`, `rename`, `start`, `ps`, `logs`, `exec -i` live stdin, `top`, `cp` round-trip, `kill`, `rm`).
  - Built-in `ceedocker compose` (`depends_on`, `env_file`, `mem_limit: 128m`, relative bind mount, `build:`, `ps`, `logs`, `down`).
  - Host cgroup v2 enforcement on `runc 1.3.6` (`memory.max = 134217728`, `cpu.max = 100000 100000`) and rootless `crun 1.21` under `env -i` (`uid=1000` -> container `uid=0`).

---

## Docker Engine API Compatibility

`ceedocker daemon` serves Docker Engine API **v1.45** concurrently over `~/.ceedocker/run/docker.sock` via `Async.tasks(64, ...)`, supporting raw binary bodies up to 64 MiB and `Transfer-Encoding: chunked` requests.

| Endpoint / Feature | Status | Notes |
|---|---|---|
| `GET/HEAD /_ping`, `GET /version`, `GET /info` | Supported | Negotiates API `1.45` |
| `GET /containers/json` | Supported | Supports `?all=1` and `?filters=` (both array & v1.45+ object formats: `id`, `name`, `status`, `label`), persisted `Created` timestamps |
| `GET /containers/{id}/json` | Supported | Full inspect view |
| `POST /containers/create` | Supported | Honors `?name=`, `?platform=`, `Image`, `Cmd`, `Entrypoint`, `Env`, `WorkingDir`, `Labels`, `Tty`, `OpenStdin`, `HostConfig.{Binds,PortBindings,AutoRemove,Memory,NanoCpus,NetworkMode}` |
| `POST /containers/{id}/start\|stop\|restart\|kill`, `DELETE /containers/{id}` | Supported | Lifecycle operations |
| `POST /containers/{id}/rename` | Supported | Recreates stopped containers preserving exact `initExecutable`/`initArgs`, mounts, ports, env, labels, platform, resources, and `Created` timestamp |
| `GET /containers/{id}/logs` | Supported | Raw bytes for TTY containers; 8-byte multiplexed frames for non-TTY |
| `POST /containers/{id}/exec`, `GET /exec/{id}/json`, `POST /exec/{id}/start`, `POST /exec/{id}/resize` | Supported | Sends `HTTP/1.1 101 UPGRADED` first; live bidirectional streaming relay via `Channel` + pipe threads (stdout + stderr multiplexed frames for non-TTY, `/usr/bin/script` PTY wrapping for `-t`) |
| `POST /containers/{id}/attach`, `POST /containers/{id}/resize` | Supported | `101 UPGRADED` log stream |
| `GET /containers/{id}/top`, `GET /containers/{id}/stats`, `POST /containers/{id}/wait` | Supported | `top` runs `ps -ef` inside container |
| `HEAD\|GET\|PUT /containers/{id}/archive` | Supported | Full `docker cp` round-trip via `tar` inside container + base64 `X-Docker-Container-Path-Stat` header |
| `POST /build` | Supported | Extracts binary tar context to a temp dir and invokes Apple `container build` (BuildKit) |
| `GET /events` | Supported | Emits JSON event lines for running containers (snapshot) |
| `GET /images/json`, `GET /images/{name}/json`, `POST /images/create`, `POST /images/prune`, `DELETE /images/{name}` | Supported | OCI image management |
| `GET /networks`, `GET /networks/{id}`, `POST /networks/create`, `DELETE /networks/{id}` | Supported | Supports `?filters=` |
| `GET /volumes`, `GET /volumes/{name}`, `POST /volumes/create`, `DELETE /volumes/{name}` | Supported | Supports `?filters=` |

---

## Environment Variables

| Variable | Purpose | Default |
|---|---|---|
| `CEEDOCKER_BACKEND` | Select runtime backend (`apple-container`, `ceevm`, `linux-native`) | `apple-container` |
| `CEEDOCKER_OCI_RUNTIME` | Path to `crun` or `runc` for `linux-native` | auto-detected (`crun`, then `runc`) |
| `CEEDOCKER_CONTAINER_BIN` | Path to Apple `container` CLI | `/usr/local/bin/container` |
| `CEEDOCKER_CEEVM_BIN` | Path to `ceevm` binary | `~/dev/CeeSafeApps/CeeVM/out/ceevm` |

Local runtime state is stored under `~/.ceedocker/`:

```text
~/.ceedocker/
├── certs/          # ca.crt, ca.key, wildcard.crt, wildcard.key
├── logs/           # daemon logs
├── run/            # docker.sock, daemon.pid, proxy.pid, https-proxy.pid
├── created.tsv     # persisted container Created Unix timestamps
└── exec.tsv        # Docker Engine API exec session specs
```

---

## Testing

Run the repeatable end-to-end smoke suite (non-destructive; cleans up all temporary resources on exit):

```sh
./tools/smoke-test.sh
```

It verifies:
1. `doctor --json`, `oci-spec` (rootful & rootless JSON assertions), `CEEDOCKER_BACKEND=linux-native` `doctor --json` + missing-runtime guard, `CEEDOCKER_BACKEND=ceevm engine status`, and `ceedocker machine list`
2. CLI CRUD (`network`, `volume`, `run`, `ps`, `logs`, `exec`, `stop`, `rm`)
3. Docker Engine API socket (`version`, `info`, filters, `--platform`, `rename`, multiplexed `logs`, `exec -i` piped stdin, stderr frames, `top`, `stats`, `events`, `cp` round-trip, `POST /build`)
4. Built-in `compose` (`depends_on`, `env_file`, `mem_limit`, relative bind mount, `restart`, `down`)
5. HTTP (`:18088`) and HTTPS (`:18448`, verified with `--cacert`, no `-k`) domain proxies
6. Headless UI screenshot generation for all 6 tabs

---

## Known Limitations & Roadmap

- **Rename on running containers:** `docker rename` requires stopping the container first (Apple `container 0.5.0` does not expose native rename).
- **Created timestamps:** persisted locally in `~/.ceedocker/created.tsv` because Apple `container 0.5.0` JSON does not include a creation timestamp; pre-existing containers created outside CeeDocker report `0`.
- **Events stream:** `GET /events` returns a snapshot of running containers rather than a long-lived event stream.
- **Real stats & events:** `GET /containers/{id}/stats` reads live cgroup v2 (`memory.current`/`memory.max`, `cpu.stat`, `io.stat`) on `linux-native`; `GET /events` supports `?filters=` (`type`, `container`, `event`).
- **Compose subset:** covers common single-host Compose workflows; features like `healthcheck`, `profiles`, and `configs`/`secrets` are not yet parsed.
- **CeeVM backend:** supports VM lifecycle (`start`, `stop`, `kill`, `pause`, `resume`, `suspend`, `compact`, `resize`, `clone`, `snapshot`, `snapshots`, `revert`, `snapshot-delete`, `rm`), full `inspect` metadata, `logs` (reading `.ceevm/serial.log` with `engine.log` fallback), SSH `exec` over forwarded guest port `22` (`CEEDOCKER_CEEVM_SSH_USER`), and `virtiofs` shared-folder volumes (`~/.ceedocker/ceevm/volumes/` + active VM shares). OCI registry pulls and custom networks remain `Unsupported` (CeeVM uses VM disk images and built-in `ceevm-nat`/`ceevm-shared`).
- **Linux native backend:** Full parity verified on bare-metal Debian 13 `x86_64` (`crun 1.21`, `runc 1.3.6`, `skopeo 1.18.0`, `umoci 0.4.7`, OverlayFS layering, `stdio.log` capture, CNI bridge + `portmap`, bridge `/etc/hosts` peer discovery, live cgroup v2 `stats`, rootless `pasta` & native-Unix-socket `slirp4netns` port forwarding, multi-stage Dockerfile builds + `ARG`/`USER`/`.dockerignore` + `POST /build`, image `tag`/`save`/`load` CLI & API, `pruneImages`, cgroup v2 limits, rootless `uid=1000` -> container `uid=0`, `docker` CLI over `ceedocker daemon`, and `ceedocker compose` including `build` & `exec`).
- **Local `k8s` & `share`:** delegate to host tools (`kind`/`kubectl`, `cloudflared`/`ssh`) rather than bundling k3s or hosting a custom tunnel relay.

---

## Related Projects

- [CeeSafe](https://github.com/CeeSafe/CeeSafe) — memory-safe systems programming language
- [CeeUI](https://github.com/CeeSafe/CeeUI) — cross-platform native & headless UI toolkit
- [CeeVM](https://github.com/CeeSafe/CeeVM) — virtual machines on Apple Silicon
- [ceetls](https://github.com/CeeSafe/ceetls) — pure CeeSafe TLS 1.3/1.2 stack
- [libracoder/kiri](https://github.com/libracoder/kiri) — inspiration for the DX and feature set
- [apple/container](https://github.com/apple/container) — Apple's native macOS container platform
