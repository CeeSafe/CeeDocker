# CeeDocker

A Kiri-inspired container & VM runtime manager written in **CeeSafe**. On macOS it wraps Apple's native [`container`](https://github.com/apple/container) platform by default **and** supports **CeeVM** virtual machines via `CEEDOCKER_BACKEND=ceevm` or `ceedocker machine` (`linux-native` extension point included).

## Features

- **Native CeeUI desktop app & macOS bundle** (`ceedocker`, `ceedocker ui`, `tools/make-app.sh` -> `out/CeeDocker.app` with `assets/CeeDocker.icns`)
  - Tabs: **Containers** (quick-run, Start/Stop/Kill/Remove, Details, Dev Domain, Logs & Exec), **Compose** (grouped by project), **Images** (Pull & Build Dockerfile), **Volumes**, **Networks**, and **Engine** (Apple runtime, Docker socket daemon, HTTP & HTTPS proxy toggles).
  - Headless rendering: `ceedocker ui --tab <name> --screenshot <path.ppm>`.
- **Docker Engine API v1.45 Unix socket daemon** (`ceedocker daemon`)
  - Concurrent `Async.tasks` server on `~/.ceedocker/run/docker.sock`.
  - Supports `docker` CLI: `version`, `info`, `ps` (`?filters=` array & v1.45+ object formats), `inspect`, `create`, `start`, `stop`, `restart`, `kill`, `rm`, `logs` (multiplexed 8-byte frames), **`exec` (`HTTP/1.1 101 UPGRADED` hijack)**, `top`, `stats`, `wait`, `events`, `images`, `pull`, `rmi`, `networks`, `volumes`, chunked HTTP/1.1 requests, and persisted `Created` timestamps (`~/.ceedocker/created.tsv`).
  - Clean `501` JSON responses for `POST /containers/{id}/rename` (unsupported by Apple `container 0.5.0`) and streaming-tar `POST /build` (use `ceedocker build` instead).
- **Built-in `ceedocker compose`** (pure CeeSafe, zero external plugin required)
  - `up [-d]`, `stop`, `restart`, `down`, `ps`, `logs` (`-f FILE`).
  - Supports `depends_on` (topological order + cycle guard), `env_file`, `build:` (via Apple BuildKit), `environment`, `labels`, `ports`, `volumes`, `networks`, and auto `ceedocker.port`.
- **Local dev domains & automatic HTTPS (`*.ceedocker.local`)**
  - `ceedocker domains routes [--json]` / `start|stop|status|serve [--port 8080]`
  - `ceedocker domains ca init|status|trust-hint` (Root CA + named-curve wildcard leaf cert in `~/.ceedocker/certs/`)
  - `ceedocker domains start-https|stop-https|status-https|serve-https [--port 8443]` (native TLS via `ceetls_tls`)
- **Kiri-style operations CLI**
  - `engine start|stop|restart|status [--json]`
  - `doctor [--json]` (checks Apple `container`, apiserver, socket, HTTP/HTTPS proxies, Local CA, `docker`)
  - `diag report [--out PATH]` (token-redacted diagnostic snapshot)
  - `import [kiri|orbstack|desktop-linux] [--list]` (imports tagged images from existing Docker contexts)
  - `share <PORT> [--to USER@HOST]` (exposes a local port via `cloudflared` or `ssh -R`)
  - `k8s status|start|stop|delete` (detects `kubectl`/`kind`/`k3s`; manages `kind` cluster if installed)
  - `machine [list|status|show|start|stop|kill|rm NAME]` (manages **CeeVM** virtual machines right alongside Apple `container`)
  - `CEEDOCKER_BACKEND=ceevm ceedocker engine|ps|images|networks|inspect|start|stop|kill|rm` (routes the CLI through `CeeVmBackend`)
  - `setup [--use]`, `build [OPTIONS] [CONTEXT]`, plus full CRUD (`ps`, `images`, `pull`, `rmi`, `networks`, `volumes`, `run`, `start`, `stop`, `kill`, `rm`, `logs`, `exec [-i] [-t] [-it]`, `inspect`).

## Quickstart

```sh
ceesafec build
./tools/make-app.sh --no-build        # assembles & signs out/CeeDocker.app
./out/ceedocker doctor
./out/ceedocker engine start          # starts Apple container + Docker socket daemon
./out/ceedocker setup --use           # optional: points docker CLI at ~/.ceedocker/run/docker.sock
./out/ceedocker domains ca init       # creates local Root CA & *.ceedocker.local cert
./out/ceedocker domains start         # HTTP proxy:  http://127.0.0.1:8080
./out/ceedocker domains start-https   # HTTPS proxy: https://127.0.0.1:8443
./out/ceedocker compose up -d         # runs compose.yml / docker-compose.yml
./out/ceedocker                       # opens the CeeUI desktop app
```

## Architecture

| File | Responsibility |
|---|---|
| `src/model.cee` | Runtime-agnostic domain types and `RuntimeBackend` interface |
| `src/backends.cee` | `CEEDOCKER_BACKEND` selector & `ceevm`/`linux-native` extension points |
| `src/apple_container.cee` | macOS backend wrapping `/usr/local/bin/container` (`--format json`) |
| `src/ceevm_backend.cee` | CeeVM backend wrapping `~/dev/CeeSafeApps/CeeVM/out/ceevm` (`RuntimeBackend`) |
| `src/compose.cee` | Built-in Compose YAML parser & runner |
| `src/proxy.cee` | HTTP/HTTPS `*.ceedocker.local` reverse proxy (`ceetls_tls`) & local CA helper |
| `src/docker_api.cee` | Docker Engine API v1.45 router (incl. `101 UPGRADED` exec, `top`, `events`, filters) |
| `src/daemon.cee` | Concurrent `AsyncUnixListener` daemon serving `~/.ceedocker/run/docker.sock` |
| `src/meta.cee` | Local `~/.ceedocker/{created,exec}.tsv` persistence |
| `src/extras.cee` | `diag report`, `import`, `share`, and `k8s` commands |
| `src/cli.cee` | Terminal CLI dispatcher & `doctor` |
| `src/desktop.cee` | Native `CeeUI` desktop app & headless screenshot renderer |
| `src/paths.cee` / `src/json_helpers.cee` / `src/main.cee` | Paths, JSON helpers, entry point |
