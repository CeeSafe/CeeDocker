# Docker API

CeeDocker serves version 1.45 of the Docker Engine API on a socket, so the Docker client and tools built on it work with
your CeeDocker containers.

```sh
ceedocker engine start      # on macOS; on Linux, run `ceedocker daemon`
ceedocker setup             # makes the Docker context "ceedocker"
docker --context ceedocker run --rm -it alpine sh
```

The socket is `~/.ceedocker/run/docker.sock`. **Whoever can use it can do anything your user can**, for example by mounting
your home folder.

## What works

| Area | Docker commands |
|---|---|
| Containers | `run`, `create`, `start`, `stop`, `restart`, `kill`, `rm`, `rename`, `ps`, `inspect`, `wait` |
| Input and output | `logs`, `attach`, `exec`, `cp`, `top`, `stats`, `events` |
| Images | `images`, `pull`, `push`, `build`, `tag`, `rmi`, `save`, `load`, `image prune`, `builder prune` |
| Networks, volumes | `ls`, `create`, `inspect`, `rm`; `network connect`, `network disconnect`; `volume prune` |
| Engine | `version`, `info` |

## What does not

These have no support: `pause`, `unpause`, `update`, `commit`, `export`, `diff`, and `prune` for anything but images, builds and volumes.

`docker run` warns about options that have no effect, and starts the container all the same. These work:

| Option | |
|---|---|
| `--name`, `--platform`, `--label`, `--rm`, `--restart` | |
| `-e`, `-u`, `-w`, `--entrypoint`, `-i`, `-t`, `-d` | |
| `--hostname` | Not on `apple-container`, where it is always the container's name |
| `-v`, `--mount`, `--tmpfs` | Of `--mount`, the types `bind`, `volume` and `tmpfs`, without options for propagation and drivers. `-v` [without a source](configuration.md#volumes-without-a-name), gives the folder a new volume. |
| `--read-only`, `--cap-add`, `--cap-drop`, `--add-host` | See [`run`](cli.md#options-of-run-and-create) |
| `-p` | A port needs a fixed number on the host: `-p 8080:80` |
| `--network`, `--network-alias` | Several networks too. [`network connect`](cli.md#networks-and-volumes) adds others later. The first has the ports and the way to the internet. On `apple-container`, only the containers of Compose find others by name. |
| `--memory`, `--cpus` | Parts of a CPU are rounded up |
| `--health-cmd` and the other `--health-…`, `--no-healthcheck` | See [health checks](configuration.md#health-checks) |

So `--privileged`, `--security-opt`, `--dns`, `--device` and `--ulimit`, among others, have no effect.
**A container may have more rights than you asked for**, so look at the warnings.

## Notes

- **`docker build`:** CeeDocker does not serve BuildKit. If `docker build` uses it, set `DOCKER_BUILDKIT=0`.
- **`docker builder prune`** removes all that no build is using, and takes only the options `-a` and `-f`.
- **`docker volume prune`** removes the [volumes without a name](configuration.md#volumes-without-a-name) that no container uses. It does not take `-a` or `--filter`.
- **`docker compose`:** not tested. Use [`ceedocker compose`](compose.md).
- **`docker stats`:** real figures on `linux-native` and `shared-vm`; zeros on `apple-container`.
- **Container IDs** are like Docker's on `linux-native` and `shared-vm`, so `docker rm -f $(docker ps -aq)` works. The start of an ID needs at least four characters. On `apple-container` the ID is the name, which `docker ps` cuts to 12 characters: use `--no-trunc` there.
- **Exit codes** in `docker wait`, `ps -a` and `inspect` are those of the containers. With `apple-container`, that of a container that no client was attached to shows as 0.
- **`docker events`:** found by looking twice a second, so a container that lives shorter than that may not show. Past events are not kept: with `--since` or `--until`, the containers that run now are shown as started.
- **`docker cp`** into a container takes up to 256 MB. `docker load` and build folders can have any size.
- **`docker attach`** and terminals have more limits: see [limitations](limitations.md).

## Endpoints

| Path | Methods |
|---|---|
| `/_ping`, `/version`, `/info`, `/events` | GET |
| `/containers/json`, `/containers/create` | GET; POST |
| `/containers/{id}` | DELETE |
| `/containers/{id}/json`, `logs`, `top`, `stats` | GET |
| `/containers/{id}/start`, `stop`, `restart`, `kill`, `wait`, `rename`, `attach`, `resize`, `exec` | POST |
| `/containers/{id}/archive` | HEAD, GET, PUT |
| `/exec/{id}/start`, `resize`; `/exec/{id}/json` | POST; GET |
| `/build` | POST |
| `/images/json`, `/images/create`, `/images/load`, `/images/prune` | GET; POST for the others |
| `/images/{name}`; `json`, `get`; `tag`, `push` | DELETE; GET; POST |
| `/networks`, `/networks/create`, `/networks/{id}`; `connect`, `disconnect` | GET; POST; GET, DELETE; POST |
| `/volumes`; `/volumes/create`, `/volumes/prune`; `/volumes/{name}` | GET; POST; GET, DELETE |

- `_ping` answers for the daemon, and does not say whether the engine runs.
- Lists take `filters`. For containers these are `id`, `name`, `status` and `label`.
- `events` goes on sending with `stream=1`, `follow=1`, `since` or `until`; without them it answers once.
