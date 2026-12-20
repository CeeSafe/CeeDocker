# CeeDocker

A Kiri-inspired container runtime manager written in **CeeSafe**. On macOS it wraps Apple's native [`container`](https://github.com/apple/container) platform behind a runtime-agnostic `RuntimeBackend` interface, exposing:

- **Native CeeUI desktop app** (`ceedocker` / `ceedocker ui`) — manage Containers, Images, Volumes, Networks, Logs, local dev domain URLs, and Engine/Socket state.
- **Docker Engine API Unix socket daemon** (`ceedocker daemon`) — concurrent `Async.tasks` daemon on `~/.ceedocker/run/docker.sock` supporting `docker --context ceedocker`, chunked HTTP/1.1 requests, multiplexed `docker logs`, Compose-style `?filters=` queries, and persisted `Created` timestamps.
- **Local dev domains HTTP reverse proxy** (`ceedocker domains`) — routes `http://<container>.ceedocker.local:8080` (and custom `ceedocker.domain` / `ceedocker.port` labels) to running container IPs without `sudo`.
- **Kiri-style CLI** (`ceedocker engine`, `doctor`, `setup`, `build`, `domains`, `ps`, `images`, `pull`, `rmi`, `networks`, `volumes`, `run`, `start`, `stop`, `kill`, `rm`, `logs`, `exec`, `inspect`).

## Quickstart

```sh
ceesafec build
./out/ceedocker doctor
./out/ceedocker engine start          # starts Apple container + Docker socket daemon
./out/ceedocker setup --use           # optional: points docker CLI at ~/.ceedocker/run/docker.sock
./out/ceedocker domains serve         # optional: http://127.0.0.1:8080 (*.ceedocker.local proxy)
./out/ceedocker ps -a
./out/ceedocker                       # opens the CeeUI desktop app
```

## Architecture

| File | Responsibility |
|---|---|
| `src/model.cee` | Runtime-agnostic domain types and `RuntimeBackend` interface |
| `src/apple_container.cee` | macOS backend wrapping `/usr/local/bin/container` (`--format json`) |
| `src/meta.cee` | Local `~/.ceedocker/created.tsv` metadata store (`Created` Unix timestamps) |
| `src/proxy.cee` | `*.ceedocker.local` HTTP/1.1 reverse proxy & live route directory |
| `src/paths.cee` | `~/.ceedocker/{run/docker.sock, logs/, daemon.pid}` and helpers |
| `src/json_helpers.cee` | Safe JSON read/write helpers over `CeeSafeLibs/json` |
| `src/docker_api.cee` | Docker Engine API v1.45 HTTP router (incl. `?filters=`, multiplexed logs, wait/stats/events) |
| `src/daemon.cee` | Concurrent `AsyncUnixListener` daemon serving the Docker Engine API socket |
| `src/cli.cee` | Terminal commands (`engine`, `doctor`, `setup`, `build`, `domains`, CRUD) |
| `src/desktop.cee` | Native `CeeUI` desktop application with background polling & actions |

## Roadmap

- Automatic local HTTPS / CA for `*.ceedocker.local` (`ceetls` + `httpserver`)
- Streaming `/events`, `/containers/{id}/exec`, and attach hijack for full `docker compose` plugin compatibility
- Port sharing / tunnels
- Additional backends implementing `RuntimeBackend` (e.g. `CeeVM`-hosted Linux VM, native Linux namespaces)
- Trim CeeUI static framebuffer allocation in `desktop.cee`
