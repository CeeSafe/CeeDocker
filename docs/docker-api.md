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
| Containers | `run`, `create`, `start`, `stop`, `restart`, `kill`, `pause`, `unpause`, `update`, `rm`, `rename`, `ps`, `port`, `inspect`, `wait`, `container prune` |
| Input and output | `logs`, `attach`, `exec`, `cp`, `diff`, `export`, `top`, `stats`, `events` |
| Images | `images`, `pull`, `push`, `build`, `tag`, `rmi`, `save`, `load`, `commit`, `image prune`, `builder prune`, `buildx du` |
| Networks, volumes | `ls`, `create`, `inspect`, `rm`; `network connect`, `network disconnect`; `network prune`, `volume prune` |
| Engine | `version`, `info`, `system prune` |

## Pause, diff, commit and update

- **`pause`**: a paused container counts as running. Nothing can start in it, so `exec`, `top` and `cp` give an error, and its health checks wait. `stop` and
  `kill` have it go on, so that it can end. `events` are found by looking now and then, so a pause of a moment may be missing there.
- **`diff`** compares the container's files with its image's. It leaves out what the engine itself writes: `/etc/hosts`, `/etc/resolv.conf`, `/etc/hostname`, `/dev`, `/proc` and `/sys`.
  A new time alone does not make a folder a changed one.
- **`export`** has all files but those in volumes. The daemon makes the whole archive before it sends it.
- **`commit`** adds one layer to those of the container's image. It takes `--change` with `CMD`, `ENTRYPOINT`, `ENV`, `EXPOSE`, `HEALTHCHECK`, `LABEL`, `STOPSIGNAL`, `USER`, `VOLUME` and
  `WORKDIR`. `--author` and `--message` have no effect. On `apple-container` it takes only the name of the image.
- **`update`** changes `--memory`, `--cpus` and `--restart`, and warns about the other options. Another policy does not start a container that has already ended.

Without root, `pause` and the limits of `update` [need your user's systemd](engines.md#limits-without-root). Where it cannot be used, they give an error, and `commit` does not pause the container.

## What does not

On `apple-container`, `pause`, `unpause`, `update` and `diff` have no support.

`docker run` warns about options that have no effect, and starts the container all the same. These work:

| Option | |
|---|---|
| `--name`, `--platform`, `--label`, `--rm`, `--restart` | |
| `-e`, `-u`, `-w`, `--entrypoint`, `-i`, `-t`, `-d` | |
| `--hostname` | Not on `apple-container`, where it is always the container's name |
| `-v`, `--mount`, `--tmpfs` | Of `--mount`, the types `bind`, `volume` and `tmpfs`, without options for propagation and drivers. `-v` [without a source](configuration.md#volumes-without-a-name), gives the folder a new volume. |
| `--read-only`, `--cap-add`, `--cap-drop`, `--add-host`, `--dns`, `--init`, `--stop-timeout` | See [`run`](cli.md#options-of-run-and-create) |
| `-p`, `-P`, `--expose` | Without a port of the host, as in `-p 80`, a [free one](cli.md#free-ports) is chosen. `docker port` and `docker inspect` show it. Only IPv4 is shown. |
| `--network`, `--network-alias` | Several networks too. [`network connect`](cli.md#networks-and-volumes) adds others later. The first has the ports and the way to the internet. On `apple-container`, only the containers of Compose find others by name, also those of `docker compose`. |
| `--memory`, `--cpus` | Parts of a CPU, such as `0.5`, are exact, but `apple-container` rounds them up, with a warning. The least is 0.01, as in Docker |
| `--ulimit` | As in Docker. Without one for `nofile`, `linux-native` and `shared-vm` allow 65536 open files. `docker exec` and health checks start under the same limits, so very low ones, such as `nofile=3` or `fsize=0`, make them fail. |
| `--stop-signal` | Also `docker stop --signal`. On `apple-container` only that, and `--stop-signal` has no effect, with a warning. |
| `--health-cmd` and the other `--health-…`, `--no-healthcheck` | See [health checks](configuration.md#health-checks) |

So `--privileged`, `--security-opt`, `--dns-search` and `--device`, among others, have no effect.
**A container may have more rights than you asked for**, so look at the warnings.

## Notes

- **`docker build`** and `docker buildx build` work as they are, with `--secret`: see [builds](#builds).
- **`--platform`**, of `docker pull`, `run` and `create`, takes one platform, such as `linux/amd64`. On `linux-native` and `shared-vm`, an image has one platform at a time, as in Docker without its containerd store: a pull for another one replaces it, and a container that asks for another one than the stored image has gets it pulled. To run it, a machine of another kind needs emulation, such as `qemu-user-static`. Apple's engine keeps an image's platforms side by side, and runs this machine's unless you name one.
- **`docker builder prune`** removes the steps and caches that builds keep, and is an error while a build runs. `--filter until=24h` leaves what a build used since then. `--reserved-space 5GB` (or `--keep-storage`) leaves that much of the steps, and all caches of `RUN --mount=type=cache`. There are no other filters or limits, and `-a` changes nothing.
- **`docker buildx du`** lists the same. What belongs to an image, or may be in use by a build, is not reclaimable. On `apple-container`, Apple's builder keeps all this: `container builder delete --force` removes it.
- **`docker image prune`** removes images that were built without a name and that no container uses, and with `-a` all that no container uses. It takes the filters `until`, `label` and `label!`. As in Docker, `until` is about when an image was made, not when it was pulled. One without a date stays, and so does what CeeDocker and Apple's `container` need for themselves.
- **`docker volume prune`** removes the [volumes without a name](configuration.md#volumes-without-a-name) that no container uses, and with `-a` also the unused ones that you named. It takes the filters `label` and `label!`. On `apple-container` all volumes have a name, so only `-a` removes any. The volume with the data of a shared VM always stays.
- **`docker container prune`** removes the containers that do not run, but not their volumes. It takes the filters `until`, `label` and `label!`. These stay: containers that their restart policy starts again (not one that used up the tries of `on-failure:N`), those that were made in the last 10 seconds and not started yet, and what CeeDocker and Apple's `container` made for themselves.
- **`docker network prune`** removes the networks that no container is on. Unlike in Docker, a stopped container keeps its networks. It takes the filters `until`, `label` and `label!`.
- **`docker system prune`** does all of these, with `--volumes` also for volumes. It takes the filters `until`, `label` and `label!`. As in Docker, `--volumes` leaves the volumes that you named, and cannot be used with `until`. What builds keep has no labels, so it stays with the filter `label`.
- **`docker system df`** counts what several images share once. Images count with the compressed files they were unpacked from, so they are larger here than in `docker images`. Steps that belong to an image count there, not in the build cache. On `apple-container` the images have the files of all platforms that were pulled, the build cache is part of the container `buildkit`, and `container system df` shows a little more, as it also counts images that `container image list` leaves out.
- **`docker compose`** works on `apple-container` and `shared-vm`: `up`, `down`, `run`, `exec`, `logs`, `cp`, `--build`, `--scale` and others were tried with version 5.8. [`ceedocker compose`](compose.md) needs no plugin. Use one of the two for a project, not both.
- **`docker stats`:** real figures on `linux-native` and `shared-vm`; zeros on `apple-container`.
- **Container IDs** are like Docker's on `linux-native` and `shared-vm`, so `docker rm -f $(docker ps -aq)` works. The start of an ID needs at least four characters. On `apple-container` the ID is the name, which `docker ps` cuts to 12 characters: use `--no-trunc` there. A client that renames a container can go on using the old name as its ID until the daemon stops.
- **Restarts:** `docker inspect` shows the restart policy (`HostConfig.RestartPolicy`) and `RestartCount`: how often the policy has started the container again since you last started it. The count outlasts a restart of the daemon.
- **Times:** `docker ps` and `docker inspect` show when a container was made, started and ended, as in Docker. On `apple-container`, containers that were made with Apple's own program have them too, so `docker container prune --filter until=24h` also removes those if they have ended. After a restart of Apple's engine, `StartedAt` is not known for containers that have ended.
- **Exit codes** in `docker wait`, `ps -a` and `inspect` are those of the containers. With `apple-container`, that of a container that no client was attached to shows as 0.
- **`docker events`:** found by looking twice a second, so a container that lives shorter than that may not show. Past events are not kept: with `--since` or `--until`, the containers that run now are shown as started.
- **`docker logs`** takes `-f`, `--tail`, `--since`, `--until` and `-t`. What a container writes to standard error comes as standard output.
- **The times of `docker logs`** are noted by the daemon, which looks at the logs every quarter of a second, or every second when all are quiet. What was written between two looks has the time of the last of it. So does all that was written while the daemon was not running.
- **`docker image inspect`** shows an image's name, size and settings, such as its labels, but not its layers.
- **Labels of an image** are also those of its containers, but not on `apple-container`.
- **`docker cp`** works with containers that run, that have ended and, on `linux-native` and `shared-vm`, that have not started yet (with volumes only if their image has `tar`, and not without root). On `apple-container` they have to run. An ended container shows its volumes and shared folders too (not without root), and does not start before the copy is done. Into a container, it takes up to 256 MB. Files that an archive puts under a link with an absolute path, such as `/var/run`, are an error if the container does not run. `docker load` and build folders can have any size.
- **`docker attach`** and terminals have more limits: see [limitations](limitations.md).

## Builds

`docker build` sends the folder, the Dockerfile and the secrets over BuildKit's protocol. CeeDocker speaks the part of it that this
needs, and builds with the [chosen engine](engines.md#building-images), not with BuildKit's own builder. `DOCKER_BUILDKIT=0` still works, but
cannot give secrets.

- **Work:** `-t`, `-f` (also a file outside of the folder, or `-`), `--build-arg`, `--label`, `--target`, `--platform`, `--secret`, `--no-cache`, `-q`,
  `--iidfile`, `--push`, `.dockerignore`, and `docker buildx bake`.
- **Say that they have no effect:** `--add-host`, `--shm-size`, `--ulimit`, `--cgroup-parent`, `--network`, `--pull` and `--cache-from`.
- **Stop the build with an error:** an archive or an address instead of a folder, `--build-context`, `--output`, `--ssh` with a
  `RUN --mount=type=ssh`, `--check`, `--call`, `--network none`, and more than one platform.
- The client is asked for each secret that a `RUN --mount=type=secret` of the Dockerfile names. The name cannot have a variable in it.
- `-q` and `--iidfile` give the image's name, not an ID. Without `-t` it gets one such as `ceedocker-local:123`.
- The files and secrets are in `api-builds/` of the [data folder](configuration.md) during the build, where only you can read them. If the
  client leaves, the build stops.
- On `linux-native` and `shared-vm`, what a command prints shows once it has ended.

## Endpoints

| Path | Methods |
|---|---|
| `/_ping`, `/version`, `/info`, `/events`, `/system/df` | GET |
| `/containers/json`, `/containers/create` | GET; POST |
| `/containers/{id}` | DELETE |
| `/containers/prune` | POST |
| `/containers/{id}/json`, `logs`, `top`, `stats` | GET |
| `/containers/{id}/start`, `stop`, `restart`, `kill`, `pause`, `unpause`, `update`, `wait`, `rename`, `attach`, `resize`, `exec` | POST |
| `/containers/{id}/changes`, `export` | GET |
| `/commit` | POST |
| `/containers/{id}/archive` | HEAD, GET, PUT |
| `/exec/{id}/start`, `resize`; `/exec/{id}/json` | POST; GET |
| `/build`; `/session`, `/grpc` (BuildKit) | POST |
| `/images/json`, `/images/create`, `/images/load`, `/images/prune` | GET; POST for the others |
| `/images/{name}`; `json`, `get`; `tag`, `push` | DELETE; GET; POST |
| `/networks`; `/networks/create`, `/networks/prune`; `/networks/{id}`; `connect`, `disconnect` | GET; POST; GET, DELETE; POST |
| `/volumes`; `/volumes/create`, `/volumes/prune`; `/volumes/{name}` | GET; POST; GET, DELETE |

- `_ping` answers for the daemon, and does not say whether the engine runs.
- Lists take `filters`; one that is not named here is an error. All take `label`, and besides:
  - containers: `id`, `name`, `status`, `health`, `volume`, `network`, `exited`, `before`, `since` and `ancestor`: the name of an image, which without a tag means `latest`, or its ID or the beginning of that. Containers of images built on it are not among them.
  - images: `dangling` and `reference`
  - networks: `id`, `name`, `driver` and `scope`
  - volumes: `name` and `driver`
- The ID of an image is the registry's digest, or for one that was made here one from its files and settings. The list of images has one entry for each ID, with all its names. Requests for an image take its ID or the first characters of it, at least four. As in Docker, `docker rmi ID` needs `-f` for an image with several names, and `docker push` takes only names.
- `logs` with `follow` goes on sending until the container ends or the client leaves.
- `events` goes on sending until the client leaves, or until the time in `until`.
