# CeeDocker

A lightweight, Kiri-inspired container and VM runtime manager written in pure **[CeeSafe](https://github.com/CeeSafe/CeeSafe)** (zero `unsafe`, no garbage collector).

On macOS, **CeeDocker** wraps Apple's native **[`apple/container`](https://github.com/apple/container)** runtime (lightweight per-container Linux VMs via `Virtualization.framework`) and integrates **[CeeVM](https://github.com/CeeSafe/CeeVM)** virtual machines via `CEEDOCKER_BACKEND=ceevm` or `ceedocker machine`.

On Linux (including **WSL2** on Windows 11), **CeeDocker** auto-defaults to its daemonless **`linux-native`** backend wrapping `crun` (preferred) or `runc` directly with OCI Runtime Spec v1.0.2 bundles, OverlayFS layering, CNI bridge/`portmap` networking, rootless `pasta`/`slirp4netns` networking, and a pure-CeeSafe multi-stage Dockerfile builder.

It ships as a single native binary (`out/ceedocker`) — plus a signed macOS app bundle (`out/CeeDocker.app`) and a Linux installer/systemd user unit — combining:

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
    BE{"ActiveBackend / RuntimeBackend<br/>(src/model.cee, src/backends.cee)"}
    BE --> AC["AppleContainerBackend<br/>/usr/local/bin/container<br/>(src/apple_container.cee)"]
    BE --> SV["SharedVmBackend<br/>linux-native in one Apple container<br/>(src/shared_*.cee)"]
    BE --> CV["CeeVmBackend<br/>ceevm ctl + SSH + serial.log<br/>(src/ceevm_backend.cee)"]
    BE --> LX["LinuxNativeBackend<br/>crun / runc + OCI v1.0.2<br/>(src/linux_*.cee, src/oci_spec.cee)"]
```

### Source Layout

| Path | Responsibility |
|---|---|
| `src/main.cee` | Entry point: launches desktop UI (no args), headless screenshot mode, or CLI dispatcher |
| `src/model.cee` | Runtime-agnostic domain types (`ContainerInfo`, `ImageInfo`, `NetworkInfo`, `VolumeInfo`, `EngineStatus`, `CreateSpec`, `RuntimeSnapshot`) and the `RuntimeBackend` interface |
| `src/backends.cee` | Backend selection (`CEEDOCKER_BACKEND`, else `ceedocker engine use`, else `linux-native` on Linux, `apple-container` on macOS) and shared `ActiveBackend` router |
| `src/apple_container.cee` | macOS backend wrapping Apple's `container` CLI (`--format json`) |
| `src/shared_vm.cee` | macOS `shared-vm` backend: the VM's image, start and stop, and the client of the engine inside it |
| `src/shared_relay.cee` | Hands Docker API connections to the engine in the shared VM, and carries the domain proxies' connections to its containers |
| `src/shared_ports.cee` | Opens the shared VM's published TCP ports on this Mac |
| `src/shared_cli.cee` | The command line with `shared-vm`, and `ceedocker engine use` |
| `src/ceevm_backend.cee` | CeeVM backend wrapping `ceevm ctl`, `serial.log`/`engine.log`, SSH `exec`, and `virtiofs` shared-folder volumes |
| `src/oci_spec.cee` | Pure CeeSafe OCI Runtime Specification v1.0.2 (`config.json`) generator with capability drop & baseline `seccomp` policy |
| `src/linux_net.cee` | CNI networking (`loopback`, `bridge` + `host-local`, `portmap`), bridge `/etc/hosts` peer discovery, and rootless `pasta` / native-Unix-socket `slirp4netns` networking |
| `src/rootless.cee` | The user IDs of rootless containers (`/etc/subuid`, `/etc/subgid`), and file work done as them |
| `src/linux_build.cee` | Pure CeeSafe Dockerfile builder (`FROM ... AS stage`, `COPY --from=stage`, `ARG`, `USER`, `.dockerignore`, `WORKDIR`, `ENV`, `LABEL`, `COPY`/`ADD`, `RUN`, `CMD`, `ENTRYPOINT`) |
| `src/linux_backend.cee` | Linux native daemonless backend wrapping `crun` (preferred) or `runc` with OverlayFS layering, `stdio.log` capture, cgroup v2 `stats`, `stop` timeout, `pruneImages`, and `tag`/`push`/`save`/`load` |
| `src/docker_api.cee` | Docker Engine API v1.45 router (filters, multiplexed logs, `101 UPGRADED` exec, `top`, `stats`, `wait`, `events`, `cp`, `rename`, `POST /build`, image `tag`/`push`/`get`/`load`/`prune`) |
| `src/daemon.cee` | Concurrent `AsyncUnixListener` daemon (`Async.tasks`) with binary HTTP/chunked decoding and live bidirectional streaming `exec` relay |
| `src/attach.cee` | Registry tying together the attach, wait and start requests of a foreground `docker run` |
| `src/http_body.cee` | Decoder for chunked HTTP request bodies, as they arrive |
| `src/terminals.cee` | The terminals of `docker run -t` and `docker exec -t`, and their sizes |
| `src/execs.cee` | `docker exec` commands and their exit codes, in the daemon's memory |
| `src/compose.cee` | Zero-dependency Compose YAML subset parser & runner (`up`, `build`, `exec`, `stop`, `restart`, `down`, `ps`, `logs`, `--profile`) |
| `src/proxy.cee` | Dynamic `Host`-routed `*.ceedocker.local` HTTP (`:8080`) and native `ceetls_tls` HTTPS (`:8443`) proxies, lifecycle management, and local Root CA / wildcard cert generator |
| `src/meta.cee` | Local persistence in `~/.ceedocker/meta.db` (the CeeSafe `sqlite` engine) for container creation timestamps, explicitly stopped containers and the chosen engine |
| `src/extras.cee` | Cross-platform `diag report`, `import`, `share` (`cloudflared`/`ssh`/`bore`/built-in LAN TCP relay), and `k8s` (`kind`/`k3s`/`minikube`/container-backed `rancher/k3s` + `kubectl` wrappers) |
| `src/cli.cee` | CLI command dispatcher, `engine`, `doctor`, `setup`, `machine`, and CRUD commands |
| `src/desktop.cee` | Native `CeeUI` dark-mode Control Center and `--screenshot` headless renderer |
| `src/paths.cee` | `~/.ceedocker/{run/, logs/, certs/}` paths, file helpers, and formatting utilities |
| `src/json_helpers.cee` | Safe JSON read/encode helpers built on `CeeSafeLibs/json` |
| `assets/CeeDocker.icns` | macOS application icon |
| `tools/make-app.sh` | Assembles and signs `out/CeeDocker.app` (Hardened Runtime + timestamp for non-ad-hoc identities) |
| `tools/build-linux.sh` | Cross-compiles `out/ceedocker-linux-arm64`, the engine of the `shared-vm` backend, on macOS (needs `zig`) |
| `tools/notarize.sh` | Signs, notarizes, staples, and Gatekeeper-verifies `out/CeeDocker.app` using `~/.appstoreconnect` |
| `tools/smoke-test.sh` | Repeatable end-to-end verification suite with automatic cleanup |
| `packaging/systemd/ceedocker-daemon.service` | systemd user unit for `ceedocker daemon` on Linux |
| `packaging/linux/install.sh` | Linux installer (`~/.local/bin/ceedocker` + optional `--systemd`) |
| `.github/workflows/ci.yml` | GitHub Actions matrix CI (`ubuntu-latest` + `macos-15`) |

---

## Prerequisites

- **OS:**
  - **macOS** on Apple Silicon (macOS 15+ recommended for Apple `container` CLI at `/usr/local/bin/container`, tested with `0.5.0` and `1.8.0`; override via `CEEDOCKER_CONTAINER_BIN`)
  - **Linux** `x86_64` / `arm64` (bare-metal or **WSL2** on Windows 11): `crun` (preferred) or `runc`, plus optional `skopeo` + `umoci` (registry pulls), `containernetworking-plugins` (bridge/`portmap`), `pasta` or `slirp4netns` (rootless networking), and `newuidmap` + `newgidmap` (package `uidmap`: users other than root in rootless containers)
- **[CeeSafe](https://github.com/CeeSafe/CeeSafe)** compiler, exactly `ceesafec 0.95.118` (pinned in `ceesafe.toml` and CI)
- **Sibling CeeSafe packages** matching the relative paths in `ceesafe.toml`:
  ```text
  <root>/
  ├── CeeSafeLibs/json
  └── CeeSafeApps/
      ├── CeeDocker/     # this repo
      ├── CeeUI/         # ceeui, ceeui-desktop, ceeui-fonts
      ├── ceetls/        # ceetls/tls
      ├── sqlite/        # metadata store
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

Optional — the Linux program for the [`shared-vm` backend](#shared-vm-backend-macos) (`brew install zig` first):

```sh
./tools/build-linux.sh    # produces out/ceedocker-linux-arm64
```

Optional — bundle & sign the macOS `.app` (defaults to ad-hoc signing; set `CEEDOCKER_SIGN_IDENTITY` for a Developer ID certificate):

```sh
./tools/make-app.sh --no-build     # produces out/CeeDocker.app
./tools/notarize.sh                # Developer ID sign, notarize, staple & Gatekeeper-verify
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
| **Machines** | Lists CeeVM virtual machines (CPUs, RAM, OS, forwarded ports) with Start, Pause, Resume, Stop, Kill, and Logs controls |
| **K8s & Share** | Live status for `kubectl`/`kind`/`k3s`/`minikube`/kubeconfig with Start/Stop/Delete cluster actions, plus tunnel tools and built-in LAN TCP relay controls |
| **Engine** | Container runtime status + Start/Stop, Docker API socket daemon toggle, HTTP & HTTPS proxy toggles, and **Start All Services** / **Stop All Services** |

The sidebar shows live status indicators for the engine, Docker socket daemon, HTTP proxy, and HTTPS proxy, refreshing automatically every 3 seconds via background threads.

### Headless Screenshot Rendering

CeeUI's software renderer runs with no window required:

```sh
ceedocker ui --tab containers --screenshot containers.ppm
ceedocker ui --tab compose    --screenshot compose.ppm
ceedocker ui --tab images     --screenshot images.ppm
ceedocker ui --tab volumes    --screenshot volumes.ppm
ceedocker ui --tab networks   --screenshot networks.ppm
ceedocker ui --tab machines   --screenshot machines.ppm
ceedocker ui --tab k8s        --screenshot k8s.ppm
ceedocker ui --tab engine     --screenshot engine.ppm
```

Convert to PNG on macOS with `sips -s format png containers.ppm --out containers.png`.

---

## CLI Reference

### Engine, Diagnostics & Setup

| Command | Description |
|---|---|
| `ceedocker engine start\|stop\|restart\|status [--json]` | Manage Apple `container` and the Docker API socket daemon |
| `ceedocker engine use apple-container\|shared-vm` | Choose the engine on macOS; `ceedocker engine restart` then switches to it |
| `ceedocker daemon [--socket PATH]` | Run the Docker Engine API Unix socket daemon in the foreground |
| `ceedocker doctor [--json]` | Check Apple `container`, apiserver, socket, HTTP/HTTPS proxies, Local CA, and `docker` CLI |
| `ceedocker diag report [--out PATH]` | Generate a token-redacted diagnostic report (no private keys, tokens, or container env secrets) |
| `ceedocker setup [--use]` | Create/update the `ceedocker` Docker CLI context pointing at `~/.ceedocker/run/docker.sock` |

### Containers, Images, Networks & Volumes

| Command | Description |
|---|---|
| `ceedocker ps [-a\|--all]` | List running (or all) containers |
| `ceedocker inspect ID` | Inspect a container (raw JSON) |
| `ceedocker run [-d] [-i] [-t] [--rm] [--name N] [-p H:C] [-v S:D] [-e K=V] [-u USER] [-w DIR] [--entrypoint PROG] [--network NET] [--platform P] [-m MEM] IMAGE [CMD...]` | Create and run a container |
| `ceedocker start\|stop\|kill\|rm [-f] ID...` | Manage container lifecycle |
| `ceedocker logs [-n N] ID` | Fetch container logs |
| `ceedocker exec [-i] [-t] [-it] [-u USER] [-w DIR] [-e K=V] ID CMD...` | Run commands or an interactive shell inside a running container |
| `ceedocker build [OPTIONS] [CONTEXT]` | Build an image from a Dockerfile (BuildKit on macOS; pure-CeeSafe multi-stage builder on `linux-native`) |
| `ceedocker images` / `pull IMAGE` / `rmi IMAGE...` | List, pull, and remove OCI images |
| `ceedocker tag SRC DST` / `push IMAGE` / `save -o OUT.tar IMAGE` / `load -i IN.tar [-t TAG]` | Tag, push (Apple `container` on macOS, `skopeo` on `linux-native`), save, and load OCI tar archives |
| `ceedocker rename OLD NEW` | Rename a stopped container (`linux-native` CLI and Docker Engine API on both platforms) |
| `ceedocker networks` / `network create\|rm NAME` | Manage container networks |
| `ceedocker volumes` / `volume create\|rm NAME` | Manage container volumes |

### Built-in Compose

Pure CeeSafe YAML runner — works without installing Docker Desktop or any external Compose plugin:

```sh
ceedocker compose [-f compose.yml] [--profile NAME] up [-d]
ceedocker compose [-f compose.yml] build
ceedocker compose [-f compose.yml] exec SERVICE CMD...
ceedocker compose [-f compose.yml] stop
ceedocker compose [-f compose.yml] restart
ceedocker compose [-f compose.yml] ps
ceedocker compose [-f compose.yml] logs
ceedocker compose [-f compose.yml] down
```

Lists and maps may also be written in brackets (`ports: ["8080:80"]`, `environment: {A: 1}`), on one line or several.

Supported keys:
- `services.<name>.image`
- `services.<name>.build` (string context or `{ context, dockerfile }`; automatically passes `-f <context>/Dockerfile` so builds work from any CWD)
- `services.<name>.container_name`
- `services.<name>.platform` (e.g. `linux/amd64` under Rosetta on Apple Silicon, `linux/arm64`)
- `services.<name>.mem_limit` and `deploy.resources.limits.memory` (e.g. `2g`, `4G`, `2048m`, `4096MiB`)
- `services.<name>.entrypoint` and `command` (string or list)
- `services.<name>.user` (a name or number, with `:group` or not)
- `services.<name>.restart` (kept as the `com.ceedocker.restart` label)
- `services.<name>.working_dir`
- `services.<name>.ports` (`"[HOSTIP:]HOST:CONTAINER[/proto]"`; any other form is not published, and `up` says so)
- `services.<name>.volumes` (relative `./` and `../` bind mounts resolve against the compose file directory)
- `services.<name>.environment` (map or list) and `env_file` (string or list)
- `services.<name>.labels` (map or list)
- `services.<name>.extra_hosts` (list of `host:ip`; written to `/etc/hosts` on `linux-native`)
- `services.<name>.secrets` / top-level `secrets:` (`file:` or `environment:`; staged read-only with `0700`/`0600` permissions and mounted at `/run/secrets/<name>`, cleaned up on `compose down`)
- `services.<name>.configs` / top-level `configs:` (`file:` or `environment:`; staged read-only at `/run/configs/<name>` on macOS VirtioFS or exact `target:` file bind on `linux-native`, cleaned up on `compose down`)
- `services.<name>.networks` (attaches service to the listed network, otherwise `<project>_default`)
- `services.<name>.profiles` (services with profiles start only when matching `--profile NAME`)
- `services.<name>.healthcheck.test` (polled via exec before proceeding to dependent services)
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
| `ceedocker share [status [--json] \| <PORT\|CONTAINER> [--via cloudflared\|ssh\|bore\|lan] [--to USER@HOST] [--remote-port 8080] [--listen-port PORT]]` | Expose a local port or container via `cloudflared`, `ssh -R`, `bore`, or the built-in CeeSafe LAN TCP relay |
| `ceedocker k8s [status [--json] \| start [--provider auto\|kind\|k3s\|container] [--port 6443] \| stop \| delete \| kubeconfig [--raw] \| apply \| get]` | Manage local Kubernetes (`kind`, `k3s`, `minikube`, or container-backed `rancher/k3s` with kubeconfig extraction and `kubectl` wrappers) |
| `ceedocker machine [list\|status\|show\|start\|stop\|kill\|pause\|resume\|suspend\|compact\|logs\|clone\|snapshot\|snapshots\|revert\|snapshot-delete\|resize\|rm NAME]` | Manage **CeeVM** virtual machines right alongside Apple `container` |
| `ceedocker oci-spec [--rootless] [--no-net] [--name N] [--cpus N] [--memory MEM] [-e K=V] [-v S:D[:ro]] [-w DIR] [-l K=V] [-t] IMAGE [CMD...]` | Generate an OCI Runtime Spec v1.0.2 `config.json` (works on both macOS and Linux) |

### Shared VM Backend (macOS)

Apple `container` boots a virtual machine for each container, which takes most of a second. The opt-in `shared-vm`
backend boots one, itself an Apple `container`, and runs the `linux-native` engine in it, so a container starts in tens
of milliseconds.

```sh
./tools/build-linux.sh             # once, and after each update
ceedocker engine use shared-vm     # or set CEEDOCKER_BACKEND=shared-vm
ceedocker engine restart           # the first start builds the VM's image
```

| | `apple-container` (default) | `shared-vm` |
|---|---|---|
| Isolation | A virtual machine and kernel for each container | One virtual machine; containers share its kernel |
| Memory | A virtual machine for each container | One, of `CEEDOCKER_SHARED_VM_MEMORY` at most |
| Mac folders | Any | Your home folder, `/tmp`, and `CEEDOCKER_SHARED_VM_FOLDERS` |

- **Each engine has its own images, containers, networks and volumes.** Those of `shared-vm` are on the Apple volume `ceedocker-shared-vm-data`, which outlives the VM: `container volume rm ceedocker-shared-vm-data` deletes all of them.
- **The VM can write to the folders it sees.** The engine in it is root there, but a container gets only what is mounted into it.
- **Commands** other than `engine`, `daemon`, `doctor`, `domains`, `share`, `import`, `k8s`, `diag` and `machine` run inside the VM, where the Mac's folders have the same paths. `compose` gets your environment variables.
- **Published TCP ports** are opened on this Mac by `ceedocker daemon`, before `docker start` returns. A port that is taken fails the start, as in Docker. `-p 127.0.0.1:H:C` is reachable from this Mac only.
- **`engine stop`** stops the VM, with every container in it, and leaves Apple `container` itself running.

### Linux Native Backend (`crun` / `runc`)

Auto-defaults on Linux when `CEEDOCKER_BACKEND` is unset (override with `CEEDOCKER_BACKEND=linux-native` or runtime binary with `CEEDOCKER_OCI_RUNTIME`):

- Uses `crun` (preferred) or `runc` directly — daemonless, storing state under `~/.ceedocker/linux/{images,containers,volumes,networks}/`.
- Generates OCI Runtime Spec v1.0.2 bundles via `src/oci_spec.cee`, including rootless user namespaces (`uidMappings`/`gidMappings`: root is your own user, the other users come from your ranges in `/etc/subuid` and `/etc/subgid`), bind/tmpfs mounts, annotations (`io.ceedocker.image` + labels), and CPU/memory resource limits.
- `ceedocker pull <path.tar>` unpacks local rootfs tarballs via `tar -xf`; registry pulls (`ceedocker pull docker.io/...`) use optional `skopeo` + `umoci` (`unpack --rootless` when non-root with no ID ranges). Short names work as in Docker: `alpine` is `docker.io/library/alpine:latest`. Pulling a tag that has moved leaves running containers on the files they started with. A container takes its image's command, entrypoint, environment, user, working directory and labels, unless given others.
- Supports `engine status|start|stop`, `doctor [--json]`, `daemon`, `build`, `compose`, `domains`, `ps [-a]`, `inspect`, `create`, `run`, `start`, `stop`, `kill`, `rename`, `rm [-f]`, `logs [-n N]`, `exec [-i] [-t] [-it]`, `images`, `pull`, `tag`, `push`, `save`, `load`, `rmi`, `networks`/`network`, and `volumes`/`volume`.
- **OverlayFS rootfs layering:** rootful runs automatically mount `overlay` (`lowerdir`/`upperdir`/`workdir` -> `bundle/rootfs`) with clean `umount` on removal; rootless or unsupported kernels fall back cleanly to `cp -a`.
- **`stdio.log` capture:** `createContainer` redirects container stdout/stderr directly into `~/.ceedocker/linux/containers/<id>/stdio.log` (file-backed to avoid pipe EOF hangs), so `ceedocker logs`, `compose logs`, and `docker logs` all work. An attached run's output goes to the client and to that file.
- **Volumes:** `-v NAME:/path` mounts `~/.ceedocker/linux/volumes/NAME`, made on first use; a source starting with `/` is a host path. Volume and container names follow Docker's rule (letters, digits, `_`, `.`, `-`).
- **CNI bridge networking & port mapping (`src/linux_net.cee`):** automatically wires `loopback`, `bridge` (`ceedocker0` `10.88.0.0/16` + per-network `10.88.<N>.0/24` subnets), and `portmap` (`-p H:C`) via `/usr/lib/cni` (or `/opt/cni/bin`) using `env` + JSON stdin, plus `--network host` and `--network none`, `/etc/resolv.conf`, and CNI `DEL` teardown on `rm`. A container's network namespace is held by a bind mount (`<container>/netns`) from its creation to its removal, so the teardown finds it, and takes back the container's address and firewall rules, even after the container has ended. Each network has one masquerade rule (`-s SUBNET ! -o BRIDGE`), as Docker's networks do, and not a firewall chain for each container; the default network keeps its rule and gives out `10.88.0.2`–`10.88.0.254`, so its addresses never reach those of other networks. `rm` returns once the container is deleted and its published ports are taken back: the container's directory moves to `~/.ceedocker/linux/removing/`, and a `ceedocker linux-finish-remove` process gives back its address and unmounts and deletes it (the daemon finishes any left over when it starts). Each container has a network id of its own, so a new container of the same name is not affected. `network rm` removes the network's bridge, rule and address records, waits for removals still under way, and is refused while a container is still on it. A container is looked up with the runtime's `state` of that one container, not a list of all of them.
- **Rootless user-mode networking (`src/linux_net.cee`):** spawns a persistent `unshare` holder so `/proc/<holderPid>/ns/{net,user}` stay readable by the non-root user (its users are mapped with `newuidmap`/`newgidmap` when you have ID ranges, else `unshare -Urn` maps root alone), attaches `pasta` (preferred, native `-t`/`-u` port forwarding; only published ports are forwarded, and the host's loopback is not reachable from the container) or `slirp4netns` (`10.0.2.100`, `add_hostfwd` via native CeeSafe `AsyncUnixStream` on `slirp.sock` — no `python3` required), joins those namespaces in OCI `config.json`, and tears both down on `rm`.
- **Pure-CeeSafe Dockerfile builder (`src/linux_build.cee`):** supports multi-stage builds (`FROM ... AS stage` + `COPY --from=stage`), `ARG` substitution, `USER` (`uid:gid`), `.dockerignore` filtering, `WORKDIR`, `ENV`, `LABEL`, `COPY`/`ADD`, `RUN` (with `\` line continuations), `CMD`, and `ENTRYPOINT`, persisting defaults in `image.json` and powering `ceedocker build`, `POST /build`, and `compose build:`.
- **Image management (`tag`, `push`, `save`, `load`):** CLI commands and Docker Engine API endpoints (`POST /images/{name}/tag`, `POST /images/{name}/push` via `skopeo`, `GET /images/{name}/get`, `POST /images/load`).
- **OCI security hardening (`src/oci_spec.cee`):** drops `CAP_MKNOD` and `CAP_AUDIT_WRITE` from default capabilities and applies a baseline `linux.seccomp` policy (`SCMP_ACT_ERRNO` `EPERM` on high-risk syscalls like `kexec_load`, `mount`, `umount2`, `pivot_root`, `init_module`, `bpf`, `ptrace`, `userfaultfd`), verified live with `Seccomp: 2` under `crun 1.21`, `runc 1.3.6`, and `runc 1.4.0`.
- **Linux packaging & CI:** install on Linux with `./packaging/linux/install.sh` (pass `--systemd` to enable `ceedocker-daemon.service`). Matrix CI runs `ceesafec check`, `fmt --check`, `test`, `build`, and `oci-spec` assertions on both Linux and macOS.
- **Shared `ActiveBackend` (`src/backends.cee`):** `desktop.cee` (CeeUI desktop & headless), `daemon.cee` (Docker Engine API v1.45), `compose.cee`, and `proxy.cee` all route seamlessly to `LinuxNativeBackend`.
- **Bridge `/etc/hosts` peer discovery:** containers on the same bridge network automatically get bidirectional `/etc/hosts` entries for container names and `com.docker.compose.service` aliases.
- **Live cgroup v2 `stats`, real image sizes & `pruneImages`:** `GET /containers/{id}/stats` reads real `memory.current`/`max`, `cpu.stat`, and `io.stat`; `images/index.tsv` records real directory sizes via `du -sb` (`du -sk` fallback); `POST /images/prune` removes unreferenced images and returns actual `ImagesDeleted` & `SpaceReclaimed`.
- **Exec streaming & `stop` timeout:** `ceedocker exec [-i] [-t] [-it]` streams directly with `ChildOptions.inherit()` (passing `-t` for TTY); `stopContainer` sends `TERM`, waits up to 10s, and escalates to `KILL`.

---

## Platform Verification Matrix

| Platform | Environment | Status | Notes |
|---|---|---|---|
| **macOS** (`arm64`) | Apple Silicon, `apple/container 0.5.0`, `ceesafec 0.95.115` | **Pass** | Full 6-suite `tools/smoke-test.sh`, `out/CeeDocker.app` signed & verified, non-destructive `CeeVmBackend` checks (`serial.log`, `virtiofs` volumes, SSH port-22 `exec`) |
| **Linux** (`x86_64`) | Bare-metal Debian 13 `trixie` (`6.12.122+deb13-amd64`, `cgroup2fs`) | **Pass** | `crun 1.21`, `runc 1.3.6`, `skopeo 1.18.0`, `umoci 0.4.7`, OverlayFS, `stdio.log`, CNI bridge + `portmap`, rootless `pasta` & native-Unix-socket `slirp4netns`, multi-stage Dockerfile + `ARG`/`USER`/`.dockerignore` + `POST /build`, `tag`/`save`/`load` CLI & API, `pruneImages`, cgroup v2 limits & live `stats`, seccomp (`Seccomp: 2`), `docker 29.6.1` CLI over `ceedocker daemon`, `compose` (`build`, `exec`, `healthcheck`, `extra_hosts`, `--profile`, bridge `/etc/hosts` TCP), headless CeeUI (`2.4 MB` PPM) |
| **Windows 11 — WSL2** (`x86_64`) | Build `26200.9974`, WSL2 `Ubuntu 26.04.1 LTS` (`6.6.87.2-microsoft-standard-WSL2`, `cgroup2fs`) | **Pass** | Built `out/ceedocker` (`2.7M` ELF) with `ceesafec 0.95.115`; all 7 suites passed (`crun 1.21`, `runc 1.4.0`, `skopeo 1.21.0`, `umoci 0.4.7`, OverlayFS, `stdio.log`, CNI bridge + `portmap` HTTP, seccomp `mount()` block, multi-stage Dockerfile + `ARG`/`USER`/`.dockerignore`, Compose `healthcheck`/bridge TCP/`exec`/`extra_hosts`/`--profile`, live cgroup v2 `stats`, filtered `/events`, `POST /images/prune`, headless CeeUI screenshot) |
| **Windows 11 — Native** (`AMD64`) | Build `26200.9974`, a pre-release of `ceesafec 0.95.116`, MSVC `cl` | **Builds** | CeeDocker `059fd6e` builds and `ceedocker.exe --help` runs. The UI, the daemon and the backends are untested there; use **WSL2**. |

---

## Docker Engine API Compatibility

`ceedocker daemon` serves Docker Engine API **v1.45** concurrently over `~/.ceedocker/run/docker.sock` via `Async.tasks(64, ...)`, supporting raw binary bodies up to 64 MiB and `Transfer-Encoding: chunked` requests.

| Endpoint / Feature | Status | Notes |
|---|---|---|
| `GET/HEAD /_ping`, `GET /version`, `GET /info` | Supported | Negotiates API `1.45`; `_ping` answers for the daemon itself and does not check that the engine runs |
| `GET /containers/json` | Supported | Supports `?all=1` and `?filters=` (both array & v1.45+ object formats: `id`, `name`, `status`, `label`), persisted `Created` timestamps |
| `GET /containers/{id}/json` | Supported | Full inspect view |
| `POST /containers/create` | Supported | Honors `?name=`, `?platform=`, `Image`, `Cmd`, `Entrypoint`, `Env`, `User`, `WorkingDir`, `Labels`, `Tty`, `OpenStdin`, `HostConfig.{Binds,PortBindings,AutoRemove,Memory,NanoCpus,NetworkMode,RestartPolicy}` |
| `POST /containers/{id}/start\|stop\|restart\|kill`, `DELETE /containers/{id}` | Supported | Lifecycle operations |
| `POST /containers/{id}/rename` | Supported | Recreates stopped containers preserving exact `initExecutable`/`initArgs`, mounts, ports, env, labels, platform, resources, and `Created` timestamp |
| `GET /containers/{id}/logs` | Supported | Raw bytes for TTY containers; 8-byte multiplexed frames for non-TTY |
| `POST /containers/{id}/exec`, `GET /exec/{id}/json`, `POST /exec/{id}/start`, `POST /exec/{id}/resize` | Supported | A `-t` command starts at the size of the client's terminal and follows it. With `Detach`, returns once the command runs, or says why it cannot start. A command that cannot start has exit code 127 if it is missing, else 126. Otherwise sends `HTTP/1.1 101 UPGRADED` first; live bidirectional streaming relay via `Channel` + pipe threads (stdout + stderr multiplexed frames for non-TTY; a PTY from `script` for `-t`); `/json` returns the command's exit code |
| `POST /containers/{id}/attach`, `POST /containers/{id}/resize` | Supported | Attaching before the start (`docker run`, `docker start -a`) streams stdin, stdout and stderr live, with a TTY for `-t`; attaching to a running container streams what it writes from then on, until it ends or the client leaves, and what is typed reaches a `linux-native` container started detached with `-t`. `resize` sets the size of the terminal of a `docker run -t` or `docker start -a`, and of a detached `-t` container on `linux-native`; on any other container it does nothing |
| `GET /containers/{id}/top`, `GET /containers/{id}/stats`, `POST /containers/{id}/wait` | Supported | `top` runs `ps -ef` inside container; `stats` reads live cgroup v2 metrics on `linux-native` (minimal zeroed payload on macOS); `wait` returns the exit code of runs a client was attached to, and `0` for others, whose code the runtimes do not report |
| `HEAD\|GET\|PUT /containers/{id}/archive` | Supported | Full `docker cp` round-trip via `tar` inside container + base64 `X-Docker-Container-Path-Stat` header |
| `POST /build` | Supported | Extracts binary tar context to a temp dir and invokes Apple `container build` (macOS) or pure-CeeSafe multi-stage Dockerfile builder (`linux-native`) |
| `GET /events` | Supported | Snapshot by default; long-lived chunked streaming when `?stream=1`, `?follow=1`, `?since=`, or `?until=` is set (emits live `create`, `start`, `die`, `destroy` transitions with `?filters=` and `timeNano`) |
| `GET /images/json`, `GET /images/{name}/json`, `POST /images/create`, `POST /images/prune`, `DELETE /images/{name}` | Supported | OCI image management; `POST /images/prune` returns real `ImagesDeleted` & `SpaceReclaimed` |
| `POST /images/{name}/tag`, `POST /images/{name}/push`, `GET /images/{name}/get`, `POST /images/load` | Supported | Tagging, registry push (Apple `container` on macOS, `skopeo` on `linux-native`), tar export, and binary tar import (supports `?t=` tag) |
| `GET /networks`, `GET /networks/{id}`, `POST /networks/create`, `DELETE /networks/{id}` | Supported | Supports `?filters=` |
| `GET /volumes`, `GET /volumes/{name}`, `POST /volumes/create`, `DELETE /volumes/{name}` | Supported | Supports `?filters=` |

---

## Environment Variables

| Variable | Purpose | Default |
|---|---|---|
| `CEEDOCKER_BACKEND` | Select runtime backend (`apple-container`, `shared-vm`, `ceevm`, `linux-native`); goes before `ceedocker engine use` | `linux-native` on Linux, `apple-container` on macOS |
| `CEEDOCKER_SHARED_VM_CPUS`, `CEEDOCKER_SHARED_VM_MEMORY` | Size of the shared VM, from its next start | `4`, `4g` |
| `CEEDOCKER_SHARED_VM_FOLDERS` | More folders the shared VM sees, separated by `:` | none |
| `CEEDOCKER_SHARED_VM_LINUX_BIN` | Path to `ceedocker-linux-arm64` | beside `ceedocker`, or in the app's Resources |
| `CEEDOCKER_SHARED_VM_NAME` | Name of the VM's Apple container, for a second one | `ceedocker-shared-vm` |
| `CEEDOCKER_OCI_RUNTIME` | Path to `crun` or `runc` for `linux-native` | auto-detected (`crun`, then `runc`) |
| `CEEDOCKER_CONTAINER_BIN` | Path to Apple `container` CLI | `/usr/local/bin/container` |
| `CEEDOCKER_CEEVM_BIN` | Path to `ceevm` binary | `~/dev/CeeSafeApps/CeeVM/out/ceevm` |
| `CEEDOCKER_CEEVM_VMS_DIR` | Override CeeVM `.ceevm` bundle directory | `~/Library/Application Support/CeeVM/VMs` |
| `CEEDOCKER_CEEVM_SSH_USER` | Username for `CeeVmBackend` SSH `exec` over forwarded port `22` | unset (SSH default) |

Local runtime state is stored under `~/.ceedocker/`:

```text
~/.ceedocker/
├── certs/          # ca.crt, ca.key, wildcard.crt, wildcard.key
├── ceevm/volumes/  # virtiofs shared-folder volumes for CeeVmBackend
├── compose/        # staged read-only Compose configs/ & secrets/ (removed on down)
├── k8s/            # kubeconfig.yaml for local k3s/container clusters
├── linux/          # images/, containers/, volumes/, networks/ for LinuxNativeBackend
├── logs/           # daemon & k3s logs
├── shared-vm/      # the shared VM's socket, engine program and image files
├── run/            # docker.sock, daemon.pid, proxy.pid, https-proxy.pid, k3s.pid, share.{pid,meta}
└── meta.db         # SQLite: container Created timestamps, explicitly stopped containers, the chosen engine
```

Older versions kept the `meta.db` data in `created.tsv`, `stopped.tsv` and `exec.tsv`. The first run imports the first
two and renames all three to `*.tsv.bak`.

---

## Testing

`tools/bench-kiri.py` compares CeeDocker with [Kiri](https://github.com/libracoder/kiri) on the same Mac: container lifecycle, API latency, CPU, disk, network and memory. Kiri must be running. `--backend shared-vm` measures the shared VM.

Run the unit tests (`tests/`):

```sh
ceesafec test
```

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
6. Headless UI screenshot generation for all 8 tabs

---

## Known Limitations & Roadmap

- **`shared-vm`:** published UDP ports are not opened on this Mac. Files in Mac folders belong to root for the containers, and `chown` on them has no effect, so a database that checks its data directory's owner needs a volume. When the VM stops, its containers stop: after `engine start`, those with a restart policy run again and the others wait for `docker start`. Everything under Attached runs and `linux-native` below applies too.
- **Attached runs on `linux-native`:** `docker run` without `-d` needs the daemon to stay up: it runs `crun`/`runc run` as its child. `-t`, for `docker exec` too, needs `script` (util-linux). A container that has ended is started again by making it anew on its files, with a new address.
- **Users in rootless `linux-native` containers** need `newuidmap`, `newgidmap` and ranges for your user in `/etc/subuid` and `/etc/subgid`, which most distributions set up; `ceedocker doctor` tells. Without them a container has only root, your own user: `USER` is ignored, `-u` fails, and so do images that switch to another user when they start (nginx, redis).
- **Files made by a rootless container's other users** in a bind-mounted directory belong to IDs from those ranges, so deleting them outside a container needs `sudo` or a container. `ceedocker` deletes its own volumes, containers and images itself.
- **Images pulled without root by an older version** have all files owned by root. Pull them again to get their owners.
- **`--rm` on detached `linux-native` containers** is carried out by `ceedocker daemon`, a few seconds after the container ends; without a daemon it stays until `ceedocker rm`.
- **Published ports on macOS:** Apple `container 0.5.0` forwards nothing from a published port until the client has sent something, so servers that speak first (MySQL, SMTP) stay silent through `-p`. The container's own IP address works. `1.8.0` has no such limit.
- **Large input with `-i` on macOS:** Apple `container 0.5.0` hangs when a container writes output while it is still being sent a lot of input: `run -i` or `exec -i` of `cat` with 1 MB does it, with Apple's own CLI too. `1.8.0` does not hang.
- **Starting again at once on macOS:** Apple `container 0.5.0` can fail to start a container within a moment of its exit ("got: shuttingDown") and then deletes it. `1.8.0` starts it.
- **Large uploads:** images (`docker load`) and build contexts go to a file in `/tmp` as they arrive, at any size. `docker cp` into a container is kept in memory, up to 256 MB, and refused above that.
- **Containers made by older versions:** `docker start -ai` only connects the keyboard of a container that was made with `-i` by a version that notes it. Make an older one again.
- **Typing in `docker attach`** reaches only a `linux-native` container that was started detached with `-t` (`docker run -dit`): no other running container has an input that can be reached, and Apple's `container` has none at all. Use `docker exec -it`. The docker CLI leaves an attach without a terminal only at the third Ctrl-C.
- **A client that leaves `docker attach -t --no-stdin`** is noticed at the container's next output.
- **`docker run -dt` on Linux:** a copy of `ceedocker` (`linux-tty-run`) holds the container's terminal for as long as it runs, and ends with it. Such a container cannot be started a second time.
- **`docker exec -dt`:** the daemon holds the terminal, so such a command loses it when the daemon stops. Without `-t` a command goes on.
- **Terminal size on macOS, and now and then in `docker exec -t` with `runc`:** the runtime starts a command first and gives its terminal a size a moment later, so a command that asks at once (`docker exec -t ID stty size`) may see none.
- **`docker exec -d` on macOS:** Apple `container` does not say when a command has started, so a start waits half a second for it to fail. A command that fails later than that is only seen in the exit code of `GET /exec/{id}/json`.
- **Rename on running containers:** `docker rename` / `ceedocker rename` requires stopping the container first on both `apple-container` and `linux-native` (recreates from the container spec while preserving the original `Created` timestamp).
- **Created timestamps:** persisted locally in `~/.ceedocker/meta.db` because Apple `container 0.5.0` JSON does not include a creation timestamp; pre-existing containers created outside CeeDocker report `0`.
- **Events & Apple `stats`:** `GET /events` polls backend state every 500ms in streaming mode (`?stream=1`/`?until=`). `GET /containers/{id}/stats` returns live cgroup v2 metrics on `linux-native`, and minimal zeroed metrics on macOS until Apple `container` exposes per-VM live stats.
- **Restart policy supervisor:** `ceedocker daemon` supervises containers with `com.ceedocker.restart` (from Compose `restart:` or `HostConfig.RestartPolicy`), skipping containers explicitly stopped/killed via `~/.ceedocker/meta.db` (recorded across Docker API, Compose, CLI, and Desktop UI); `on-failure` currently restarts stopped containers up to optional `:N` retries without exit-code filtering on both `apple-container` and `linux-native`.
- **Compose subset:** covers common single-host workflows including `build`, `exec`, `depends_on`, `healthcheck.test`, `extra_hosts`, `secrets`, `configs`, `restart` (via `ceedocker daemon`), and `--profile`. On macOS VirtioFS (which requires directory mounts), `configs:` mounts read-only under `/run/configs/<name>` and copies any absolute `target:` file into the running container right after start (`chmod 0444`; `0400` for secrets). Direct absolute `target:` file bind mounts are used on `linux-native`.
- **Linux `push`:** `skopeo`-pulled images push directly from their local `oci/` layout; built/loaded images automatically pack a temporary OCI layer via `umoci raw add-layer` before pushing with `skopeo` (not yet live-pushed against a remote registry without credentials).
- **Windows native build:** the compiler fix it needed is in `ceesafec 0.95.116`. It was built with a pre-release of that version, and only `ceedocker.exe --help` has been run there. Running inside **WSL2** on Windows 11 works end-to-end.
- **CeeVM backend:** supports VM lifecycle (`start`, `stop`, `kill`, `pause`, `resume`, `suspend`, `compact`, `resize`, `clone`, `snapshot`, `snapshots`, `revert`, `snapshot-delete`, `rm`), full `inspect` metadata, `logs` (reading `.ceevm/serial.log` with `engine.log` fallback), SSH `exec` over forwarded guest port `22` (`CEEDOCKER_CEEVM_SSH_USER`), and `virtiofs` shared-folder volumes (`~/.ceedocker/ceevm/volumes/` + active VM shares). OCI registry pulls, image removal (`removeImage`), and custom networks remain `Unsupported` (CeeVM uses VM disk images and built-in `ceevm-nat`/`ceevm-shared`).
- **Local `k8s` & `share`:** `share --via lan` uses a built-in CeeSafe TCP relay; public tunneling delegates to `cloudflared`, `ssh`, or `bore`. `k8s` supports `status`/`start`/`stop`/`delete` for `kind`, `k3s`, `minikube` (profile `ceedocker`), and container-backed `docker.io/rancher/k3s:latest` (extracting `~/.ceedocker/k8s/kubeconfig.yaml`). Note: `rancher/k3s` container startup requires a privileged/cgroup-capable container runtime (not yet live-pulled in this session).

---

## Related Projects

- [CeeSafe](https://github.com/CeeSafe/CeeSafe) — memory-safe systems programming language
- [CeeUI](https://github.com/CeeSafe/CeeUI) — cross-platform native & headless UI toolkit
- [CeeVM](https://github.com/CeeSafe/CeeVM) — virtual machines on Apple Silicon
- [sqlite](https://github.com/CeeSafe/sqlite) — SQLite engine in pure CeeSafe
- [ceetls](https://github.com/CeeSafe/ceetls) — pure CeeSafe TLS 1.3/1.2 stack
- [libracoder/kiri](https://github.com/libracoder/kiri) — inspiration for the DX and feature set
- [apple/container](https://github.com/apple/container) — Apple's native macOS container platform
