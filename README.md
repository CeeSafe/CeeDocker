# CeeDocker

A Kiri-inspired container runtime manager written in **CeeSafe**. On macOS it wraps Apple's native [`container`](https://github.com/apple/container) platform behind a runtime-agnostic `RuntimeBackend` interface, exposing:

- **Native CeeUI desktop app** (`ceedocker` / `ceedocker ui`) — manage Containers, Images, Volumes, Networks, Logs, local dev domain URLs, and Engine/Socket/Proxy state.
- **Docker Engine API Unix socket daemon** (`ceedocker daemon`) — concurrent `Async.tasks` daemon on `~/.ceedocker/run/docker.sock` supporting `docker --context ceedocker`, chunked HTTP/1.1 requests, multiplexed `docker logs`, Compose-style `?filters=` (array & object formats), and persisted `Created` timestamps.
- **Built-in `ceedocker compose`** — zero-dependency YAML subset runner (`up`, `down`, `ps`, `logs`) managing project networks, named volumes, labels, and automatic `<service>.ceedocker.local` routing.
- **Local dev domains proxy & CA helper** (`ceedocker domains`) — background HTTP/1.1 reverse proxy (`start`, `stop`, `status`, `serve`, `routes`) routing `http://<container>.ceedocker.local:8080` (and custom `ceedocker.domain` / `ceedocker.port` labels) plus `ca init|status|trust-hint` for a local root CA in `~/.ceedocker/certs/`.
- **Kiri-style CLI** (`ceedocker engine`, `doctor`, `setup`, `build`, `compose`, `domains`, `ps`, `images`, `pull`, `rmi`, `networks`, `volumes`, `run`, `start`, `stop`, `kill`, `rm`, `logs`, `exec`, `inspect`).

## Quickstart

```sh
ceesafec build
./out/ceedocker doctor
./out/ceedocker engine start          # starts Apple container + Docker socket daemon
./out/ceedocker setup --use           # optional: points docker CLI at ~/.ceedocker/run/docker.sock
./out/ceedocker domains start         # optional: background http://127.0.0.1:8080 (*.ceedocker.local)
./out/ceedocker compose up -d         # runs compose.yml / docker-compose.yml in pure CeeSafe
./out/ceedocker                       # opens the CeeUI desktop app
```

## Architecture

| File | Responsibility |
|---|---|
| `src/model.cee` | Runtime-agnostic domain types and `RuntimeBackend` interface |
| `src/apple_container.cee` | macOS backend wrapping `/usr/local/bin/container` (`--format json`) |
| `src/compose.cee` | Built-in Compose YAML parser & runner (`up`, `down`, `ps`, `logs`) |
| `src/meta.cee` | Local `~/.ceedocker/created.tsv` metadata store (`Created` Unix timestamps) |
| `src/proxy.cee` | `*.ceedocker.local` HTTP/1.1 reverse proxy, lifecycle & local CA helper |
| `src/paths.cee` | `~/.ceedocker/{run/, logs/, certs/}` paths and helpers |
| `src/json_helpers.cee` | Safe JSON read/write helpers over `CeeSafeLibs/json` |
| `src/docker_api.cee` | Docker Engine API v1.45 HTTP router |
| `src/daemon.cee` | Concurrent `AsyncUnixListener` daemon serving the Docker Engine API socket |
| `src/cli.cee` | Terminal commands |
| `src/desktop.cee` | Native `CeeUI` desktop application with background polling & actions |

## Roadmap

- Wire `~/.ceedocker/certs/` root CA into `ceetls` for automatic HTTPS termination on `*.ceedocker.local`
- Streaming `/events`, `/containers/{id}/exec`, and attach hijack for external `docker compose` plugin compatibility
- Port sharing / tunnels
- Additional backends implementing `RuntimeBackend` (e.g. `CeeVM`-hosted Linux VM, native Linux namespaces)
