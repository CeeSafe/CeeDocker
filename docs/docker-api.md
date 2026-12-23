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
| Networks, volumes | `ls`, `create`, `inspect`, `rm`; `volume prune` |
| Engine | `version`, `info` |

## What does not

These have no support: `pause`, `unpause`, `update`, `commit`, `export`, `diff`, `network connect`, `network disconnect`, and
`prune` for anything but images, builds and volumes.

**Options of `docker run` that CeeDocker does not know are ignored without a message.** It knows these:

| Option | |
|---|---|
| `--name`, `--platform`, `--label`, `--rm`, `--restart` | |
| `-e`, `-u`, `-w`, `--entrypoint`, `-i`, `-t`, `-d` | |
| `-v` | Use it instead of `--mount`, which is ignored |
| `-p`, `--network` | One network |
| `--memory`, `--cpus` | |
| `--health-cmd` and the other `--health-…`, `--no-healthcheck` | See [health checks](configuration.md#health-checks) |

So `--privileged`, `--cap-add`, `--add-host`, `--dns` and `--tmpfs`, among others, have no effect.

## Notes

- **`docker build`:** CeeDocker does not serve BuildKit. If `docker build` uses it, set `DOCKER_BUILDKIT=0`.
- **`docker builder prune`** removes all that no build is using, and takes only the options `-a` and `-f`.
- **`docker volume prune`** removes [volumes that containers got from their image](configuration.md#volumes-of-an-image) and that none uses. It does not take `-a` or `--filter`.
- **`docker compose`:** not tested. Use [`ceedocker compose`](compose.md).
- **`docker stats`:** real figures on `linux-native` and `shared-vm`; zeros on `apple-container`.
- **`docker wait`:** gives the exit code of a container that a client was attached to, else 0.
- **`docker events`:** found by looking twice a second, so a container that lives shorter than that may not show.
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
| `/networks`, `/networks/create`, `/networks/{id}` | GET; POST; GET, DELETE |
| `/volumes`; `/volumes/create`, `/volumes/prune`; `/volumes/{name}` | GET; POST; GET, DELETE |

- `_ping` answers for the daemon, and does not say whether the engine runs.
- Lists take `filters`. For containers these are `id`, `name`, `status` and `label`.
- `events` goes on sending with `stream=1`, `follow=1`, `since` or `until`; without them it answers once.
