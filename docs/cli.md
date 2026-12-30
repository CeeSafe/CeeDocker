# Commands

`ceedocker` without a command opens the [desktop app](desktop.md). `ceedocker help` lists the commands.

- [Engine and setup](#engine-and-setup)
- [Containers](#containers)
- [Images](#images)
- [Networks and volumes](#networks-and-volumes)
- [Share a port](#share-a-port)
- [Import images](#import-images)
- [Kubernetes](#kubernetes)
- [Virtual machines](#virtual-machines)
- [OCI configuration](#oci-configuration)

`compose` and `domains` have pages of their own: [Compose](compose.md), [local domains](domains.md).

## Engine and setup

| Command | What it does |
|---|---|
| `engine start` | Starts the engine and the Docker API. On Linux, `ceedocker daemon` or the [service](install.md#install-on-linux) serves the API. |
| `engine stop` | Stops both. On Linux it stops the daemon, and containers go on. What else stops depends on the [engine](engines.md). |
| `engine restart` | Stops and starts both |
| `engine status [--json]` | Shows the engine in use, and whether it runs |
| `engine use apple-container\|shared-vm` | Chooses the engine on macOS |
| `daemon [--socket PATH]` | Serves the Docker API in the foreground |
| `tray [--open]` | [The icon in the menu bar on macOS](desktop.md#the-icon-in-the-menu-bar-on-macos), or [beside the clock on Windows](desktop.md#the-tray-icon-on-windows); `--open` opens the control panel too |
| `tls on\|off\|status` | Linux: whether the daemon also serves the API over TLS on `127.0.0.1:2376`, for [Docker's client on Windows](install.md#dockers-client-on-windows). Takes effect when the daemon starts. |
| `doctor [--json]` | Checks what is installed and running |
| `setup [--use]` | Makes the Docker context `ceedocker`; `--use` also switches to it |
| `diag report [--out PATH]` | Writes a report for a bug report, without keys, tokens or container variables |

## Containers

| Command | What it does |
|---|---|
| `run [OPTIONS] IMAGE [CMD...]` | Makes and starts a container |
| `create [OPTIONS] IMAGE [CMD...]` | Makes a container. `linux-native` and `shared-vm` only. |
| `ps [-a]` | Lists running containers, with their [health](configuration.md#health-checks); `-a` lists all |
| `start\|stop\|restart\|kill NAME...` | Starts, stops, restarts or kills containers. `stop` and `restart` give each 10 seconds to end before it is killed (5 on `apple-container`), or as many as `-t SECONDS` says; `-t -1` waits for ever. `restart` stops a container that runs and starts it: it stays the same container, with its files. |
| `rm [-f] [-v] NAME...` | Removes containers; `-f` also running ones, `-v` also their [volumes without a name](configuration.md#volumes-without-a-name) |
| `logs [OPTIONS] NAME` | Shows [what a container wrote](#logs) |
| `exec [OPTIONS] NAME CMD...` | Runs a command in a running container |
| `inspect NAME` | Shows a container's details as JSON |
| `port NAME [PORT[/PROTO]]` | Shows which ports of your machine lead to the container's |
| `rename OLD NEW` | Renames a stopped container. `linux-native` and `shared-vm` only. |
| `pause\|unpause NAME...` | Stops the processes of a container where they are, or has them go on. `linux-native` and `shared-vm` only. |
| `update [-m SIZE] [--cpus N] [--restart POLICY] NAME...` | Gives a container another limit or [restart policy](docker-api.md#pause-diff-commit-and-update), now and for its next starts. `linux-native` and `shared-vm` only. |
| `diff NAME` | What a container changed in the files of its image: `A` is new, `C` changed and `D` gone. `linux-native` and `shared-vm` only. |
| `export -o FILE.tar NAME` | Saves all files of a container, without those in volumes |
| `commit [-c CHANGE] [--pause=false] NAME [IMAGE]` | Makes an image of a container. A `CHANGE` is a line of a Dockerfile, such as `'CMD ["sh"]'`; not on `apple-container`. |
| `container prune` | Removes the containers that do not run, but not their volumes. See [Pruning](#pruning). |

On `linux-native` and `shared-vm`, these commands also take a container's ID, as `ps` shows it, or at least the first four
characters of it. A container's name must be complete. On `apple-container` the ID is the name.

### Options of `run` and `create`

| Option | Meaning |
|---|---|
| `-d`, `--detach` | Run in the background |
| `--rm` | Remove the container when it ends |
| `--name NAME` | Its name |
| `-e KEY[=VALUE]` | Set a variable. Without a value it gets the one from your shell; if there is none, the container does not have it, even if its image does. |
| `-p [[IP:]HOST:]CONTAINER[/PROTO]` | Publish a port. Without `HOST` a [free one](#free-ports) is chosen. |
| `-P`, `--publish-all` | Publish all ports that the image or `--expose` names, each on a [free port](#free-ports) |
| `--expose PORT[/PROTO]` | One more port for `-P` |
| `-v SOURCE:TARGET[:ro]` | Mount a [volume](configuration.md#volumes-with-a-name) or a folder. Give a folder as an absolute path. If it is not there when the container is made, it is made too; a later start needs it. `:nocopy` leaves an empty volume empty. |
| `-v TARGET` | Give the folder a [new volume](configuration.md#volumes-without-a-name) |
| `--mount type=TYPE,src=SOURCE,dst=TARGET[,readonly]` | The same as `-v`, but a folder must exist. For the types `bind`, `volume` and `tmpfs` (without `src`, but with `tmpfs-size` and `tmpfs-mode`) |
| `--tmpfs TARGET[:OPTIONS]` | A folder in memory, such as `/run:size=64m,mode=700`. Programs in it do not run without the option `exec`. |
| `--read-only` | The container cannot change its own files, only what is mounted |
| `--cap-add NAME`, `--cap-drop NAME` | Give or take a capability, such as `NET_RAW` for `ping`, or `ALL` |
| `--add-host NAME:IP` | Let it know a host by name. The IP `host-gateway` is your machine, also from the shared VM; a server there must listen on more than `127.0.0.1`. |
| `--init` | Runs a small program as the first process, which passes signals on and cleans up after ended processes. On Linux it needs the package `tini-static` or `catatonit`. |
| `--stop-timeout SECONDS` | How long a stop waits before it kills. Not on `apple-container`. |
| `--dns IP` | Ask this DNS server for names, such as one of your company's network. Can be given several times. The container must be able to reach it. |
| `-h`, `--hostname NAME` | Its name for itself. Not on `apple-container`, where that is always the container's name. |
| `-l KEY=VALUE` | Set a label |
| `-w FOLDER` | Working directory |
| `-u USER[:GROUP]` | User to run as |
| `--entrypoint PROGRAM` | Program to run instead of the image's |
| `--network NAME` | Network to join. May be given more than once: the first has the ports and the way to the internet. `--network name=NAME,alias=ALIAS` gives the container another name there. |
| `--network-alias ALIAS` | Another name on the first network |
| `--cpus N`, `-m MEMORY` | Limits, such as `--cpus 2 -m 512m`. Parts of a CPU, such as `0.5`, are exact on `linux-native` and `shared-vm`, and rounded up on `apple-container`, with a warning. |
| `--ulimit NAME=SOFT[:HARD]` | A limit for its processes, such as `nofile=1024:2048`; `-1` is none |
| `--stop-signal SIGNAL` | What a stop sends instead of the image's signal or `SIGTERM`. Not on `apple-container`. |
| `--platform OS/ARCH` | Platform of the image, such as `linux/amd64` |
| `-i`, `-t` | Keep input open; give it a terminal |
| `--health-cmd COMMAND`, `--no-healthcheck` | Another [health check](configuration.md#health-checks) than the image's, or none |
| `--health-interval`, `--health-timeout`, `--health-start-period`, `--health-start-interval`, `--health-retries` | When it is run and what counts, such as `--health-interval 10s` |

You can also write `--option=value`. An option that is not here is an error.

An image that you do not have is pulled first.

### Free ports

`-p 80` and `-P` leave it to the engine which port of your machine to use. It chooses one between 32768 and 49151 when the container is made,
which no program has then, for TCP or, with `/udp`, for UDP. `ceedocker port NAME` shows it:

```sh
ceedocker run -d --name web -p 80 nginx
ceedocker port web        # 80/tcp -> 0.0.0.0:38211
```

Two containers can be made with the same port, but only one of them can run: the start of the other fails with
`port is already allocated`.

The container keeps the port for as long as it exists, also over restarts, where Docker may choose another one.

On `shared-vm` the engine cannot see which ports the programs of your Mac use. In the rare case that it chooses one of these, the start fails;
run the command again.

### Interactive containers

**For a shell in a new container, or its exit code, use the Docker client.** `ceedocker run` without `-d` is not
`docker run`:

- On `apple-container` it shows the output only when the container has ended, and exits with 1 for a failure.
- On `linux-native` and `shared-vm` it always runs the container in the background, and prints its name.

If the command cannot start, it exits as `docker run` does: with 127 if there is no such command, or with 126.

```sh
docker --context ceedocker run -it --rm alpine sh
```

In a running container, `ceedocker exec -it NAME sh` works. `exec` also takes `-u`, `-w` and `-e`.

## Images

| Command | What it does |
|---|---|
| `images` | Lists images |
| `pull [--platform OS/ARCH] IMAGE` | Pulls an image, for this machine or for the platform you name. On `linux-native`, also takes the path of a `.tar` file system. |
| `push IMAGE` | Pushes an image to its registry |
| `build [-t TAG] [-f FILE] [--target STAGE] [--build-arg NAME=VALUE] [--label NAME=VALUE] [--platform OS/ARCH] [--secret id=NAME,src=FILE] [--no-cache] [FOLDER]` | Builds an image from a Dockerfile |
| `builder prune` | Removes the steps and caches that builds keep for each other. Not on `apple-container`, where `container builder delete --force` does. |
| `image prune [-a]` | Removes the images that were built without a name and that no container uses; `-a` all that no container uses. See [Pruning](#pruning). |
| `tag IMAGE NEW` | Gives an image another name |
| `rmi [-f] IMAGE...` | Removes images, or one name of an image that has several. By its [ID](#image-ids), an image with several names is only removed with `-f`. With `linux-native` and `shared-vm`, not one that a container or a running build uses |
| `save -o FILE.tar IMAGE...` | Saves images to a file |
| `load -i FILE.tar [-t TAG]` | Loads an image from a file |

- On `apple-container`, `build` passes all options on to `container build`. On the other engines it takes only those shown; see [what the builder supports](engines.md#building-images).
- A saved file has the names, settings and layers of its images, in the form of `docker save`, so Docker can load it too. On `linux-native` and `shared-vm`, files that CeeDocker saved before 30 December 2026 hold only the files of one image: give `load` its name with `-t`.

### Image IDs

`run`, `create`, `tag`, `push`, `save` and `rmi` also take an image's ID as `images` shows it, or its first characters, at least four. If an
image has that text as its name, the name counts. `push` needs a name if the image has several.

## Logs

`ceedocker logs NAME` shows the last 200 lines that a container wrote.

| Option | |
|---|---|
| `-n LINES`, `--tail LINES` | How many of the last lines, or `all` |
| `-f`, `--follow` | Go on until the container ends |
| `-t`, `--timestamps` | The time before each line, in UTC |
| `--since TIME`, `--until TIME` | Only what was written from or up to then. Without `-n`, that is all of it. |

A `TIME` is how long ago, as `10m` or `1h30m`; a date, as `2026-12-24`, `2026-12-24T10:00` or `2026-12-24T10:00:00Z`, which
without a zone is in yours; or seconds since 1970.

**The times need the daemon**, which notes them while it runs: see [the times of `docker logs`](docker-api.md#notes). With
`ceevm`, only `-n` works.

## Networks and volumes

| Command | What it does |
|---|---|
| `networks`, `volumes` | Lists them |
| `network create\|rm NAME` | Makes or removes a network |
| `network connect [--alias ALIAS] NETWORK CONTAINER` | Puts a container on another network, where the others find it by its name and aliases |
| `network disconnect NETWORK CONTAINER` | Takes it off a network |
| `volume create\|rm NAME` | Makes or removes a [volume](configuration.md#volumes-with-a-name). One that a container has is not removed. |
| `volume prune [-a]` | Removes the [volumes without a name](configuration.md#volumes-without-a-name) that no container uses; `-a` also the unused ones that you named. On `apple-container` all volumes have a name, so only `-a` removes any. |
| `network prune` | Removes the networks that no container is on, running or not |
| `system prune [-a] [--volumes]` | Does `container prune`, `network prune`, `image prune` and `builder prune` in one; `--volumes` also `volume prune`, without `-a` |

- `network connect` and `disconnect` work on `linux-native` as root, and on `shared-vm`. The container may be running or stopped, and
  keeps its networks when it starts again.
- **The first network has the published ports and the way to the internet.** If a container leaves it, the next one gets both.
- A container with `--network none` can join a network. One with `--network host` cannot. `connect` has no `--ip` or `--link`.

### Pruning

The six `prune` commands remove what is not in use, and remove the same as the commands of
[Docker's client](docker-api.md#notes) with these names. What CeeDocker and Apple's `container` need for themselves always stays.

```sh
ceedocker system prune                      # asks first
ceedocker container prune -f                # does not ask
ceedocker image prune -a --filter until=24h # only images that were made more than a day ago
```

- **They ask first**, and remove only after `y` or `yes`. `-f` does not ask. Without an answer, as in a script, nothing is removed
  and the exit code is 1.
- **`--filter`** narrows it: `until=TIME`, `label=KEY`, `label=KEY=VALUE`, and `label!=…` for what does not have the label.
  `volume prune` takes only the labels, and `builder prune` only `until`. A filter that cannot be used is refused before anything is
  removed.
- **`system prune --volumes`** leaves the volumes that you named, as in Docker, and cannot be used with `until`. On `apple-container`
  it does not touch what builds keep, which Apple's builder has.

## Share a port

Makes a port or a container reachable for others, until you press Ctrl-C.

```sh
ceedocker share 3000                              # public address; needs cloudflared
ceedocker share web --via bore                    # public address, with bore
ceedocker share 3000 --to me@example.com          # port 8080 of a server, over SSH
ceedocker share 3000 --via lan --listen-port 9000 # your local network
```

| Option | Meaning |
|---|---|
| `--via cloudflared\|ssh\|bore\|lan` | How to share |
| `--to USER@HOST`, `--remote-port PORT` | The SSH server and its port (8080) |
| `--listen-port PORT` | The port on this machine, for `lan` |

- **Everyone who has the address can reach the port.** `lan` listens on all addresses of your machine.
- `lan` needs no other program, but handles one request for each connection. It suits simple HTTP, not databases or WebSockets.
- With `shared-vm`, a container must have a published port to be shared by name.

`ceedocker share status [--json]` shows which tools you have.

## Import images

```sh
ceedocker import                    # which other runtimes are installed
ceedocker import orbstack --list    # their images
ceedocker import orbstack           # pull those images here
```

The source is the name of a Docker context: `kiri`, `orbstack` or `desktop-linux`. Images are **pulled again from their registry**.
Images you built and never pushed are skipped, and containers and volumes are not copied.

## Kubernetes

Starts a local cluster with a tool you have, or in a container.

| Command | What it does |
|---|---|
| `k8s status [--json]` | Shows the tools and clusters |
| `k8s start [--provider NAME] [--name NAME] [--port 6443]` | Starts a cluster |
| `k8s stop`, `k8s delete` | Stops or deletes it |
| `k8s kubeconfig [--raw]` | Prints the `export KUBECONFIG` line, or the file |
| `k8s apply ...`, `k8s get ...` | Runs `kubectl` on it |

Providers are `auto`, `kind`, `k3s`, `minikube` and `container`. `auto` takes the first of these that you have. `container`
runs `rancher/k3s`, and **has not been tested**.

## Virtual machines

Manages [CeeVM](https://github.com/CeeSafe/CeeVM) machines, whichever engine you use. CeeVM has to be installed.

| Command | What it does |
|---|---|
| `machine list`, `machine status` | Lists machines; checks CeeVM |
| `machine show\|logs NAME` | Shows a machine's details or its console |
| `machine start\|stop\|kill\|pause\|resume\|suspend NAME` | Changes its state |
| `machine clone NAME NEW` | Copies it |
| `machine snapshot NAME [LABEL]`, `machine snapshots NAME` | Takes a snapshot; lists them |
| `machine revert NAME ID`, `machine snapshot-delete NAME ID` | Goes back to a snapshot; deletes one |
| `machine resize NAME GIB`, `machine compact NAME` | Changes the disk's size; gives back unused space |
| `machine rm [-f] NAME` | Deletes it |

## OCI configuration

`ceedocker oci-spec [OPTIONS] IMAGE [CMD...]` prints the `config.json` that `linux-native` would give to `crun` or
`runc`, and runs nothing. It works on macOS too. Options are `--rootless`, `--no-net`, `--name`, `--cpus`,
`--memory`, `-e`, `-v`, `-w`, `-l` and `-t`.
