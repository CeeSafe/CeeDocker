# Engines

An engine is what runs your containers. CeeDocker has four, and the same commands work on top of each.

| Engine | Runs on | Each container is | Choose it for |
|---|---|---|---|
| [`apple-container`](#apple-container) | macOS (default) | A virtual machine of its own | Strong isolation |
| [`shared-vm`](#shared-vm) | macOS | A process in one shared Linux VM | Fast starts, less memory |
| [`linux-native`](#linux-native) | Linux (default) | A process on your machine | Linux and WSL2 |
| [`ceevm`](#ceevm) | macOS | A CeeVM virtual machine | Managing [CeeVM](https://github.com/CeeSafe/CeeVM) machines |

**Each engine has its own images, containers, networks and volumes.** After you switch, those of the other engine are still
there, but you do not see them.

## Choose an engine

On macOS, this choice is remembered:

```sh
ceedocker engine use shared-vm      # or apple-container
ceedocker engine restart
```

For one command or one shell, set `CEEDOCKER_BACKEND`. It goes before the remembered choice:

```sh
CEEDOCKER_BACKEND=ceevm ceedocker ps
```

`ceedocker engine status` shows the engine in use.

## `apple-container`

CeeDocker runs Apple's [`container`](https://github.com/apple/container) program, which boots a small Linux virtual machine
for each container. Containers do not share a kernel with each other, but starting one takes most of a second.

[Compose](compose.md) services on the same network find each other by name. Other containers only have IP addresses.

CeeDocker does this with files in `~/.ceedocker/hosts`, mounted as `/etc/hosts`. It updates them when a container starts or stops, and a
running container sees that after a second or two. If you use Apple's `container` program to start or stop one, it takes up to
a minute, and needs CeeDocker's daemon to run.

`ceedocker engine stop` stops Apple's `container` as a whole, including containers you started without CeeDocker.

## `shared-vm`

One Apple container is the Linux machine, and the `linux-native` engine runs all your containers inside it. Only the first
start boots a virtual machine.

Medians on an Apple silicon Mac, measured with `tools/bench-kiri.py`:

| | `shared-vm` | Apple's `container` program |
|---|---|---|
| Start a container and run a first command | 88 ms | 764 ms |
| Run a command in a container | 23 ms | 61 ms |
| Remove a running container | 38 ms | 117 ms |

### Set it up

```sh
brew install zig
./tools/build-linux.sh               # again after each CeeDocker update
ceedocker engine use shared-vm
ceedocker engine restart             # the first start also builds the VM's image
```

### What is different

- **Containers on the same network find each other by name.**
- **Isolation is weaker.** Containers share the VM's kernel, as in Docker on Linux.
- **Only some of your folders can be mounted:** your home folder, `/tmp` and `/private/var/folders`. Name others in `CEEDOCKER_SHARED_VM_FOLDERS`, separated by `:`, and restart the engine. A container gets only what you mount into it, but the VM itself can write to all of these folders.
- **Files in Mac folders belong to root**, and `chown` on them has no effect. A database that checks the owner of its data folder needs a volume.
- **Published ports**, TCP and UDP, are opened on your Mac before the start returns, and closed before `stop`, `kill` or `rm` returns, so the next container or program can have the port at once. If a port is taken, by a program or by another container that runs, the start fails. Two containers cannot have one port at different addresses.
- **A published UDP port** serves up to 128 clients at a time. After 90 seconds without a datagram a client counts as new, and if there are more clients, the one that was quiet for longest does.
- **Commands run inside the VM**, in the same folder as on your Mac.
- **`engine stop` stops the VM and every container in it**, but not Apple's `container`. After the next `engine start`, containers with a restart policy run again; start the others yourself.

### Size and data

The VM has 4 CPUs and up to 4 GB of memory. To change that, set `CEEDOCKER_SHARED_VM_CPUS` and
`CEEDOCKER_SHARED_VM_MEMORY`, and restart the engine.

Images, containers and volumes are kept on the Apple volume `ceedocker-shared-vm-data`. They outlive the VM. To delete all
of them:

```sh
ceedocker engine stop
container rm ceedocker-shared-vm
container volume rm ceedocker-shared-vm-data
```

## `linux-native`

CeeDocker runs `crun` or `runc` itself. Containers do not depend on a daemon: they go on when `ceedocker daemon` stops, apart
from [attached runs](limitations.md#linux-native-and-shared-vm).

### With and without root

It works both ways, and root and your own user have separate images and containers.

| | As root | Without root |
|---|---|---|
| Container files | OverlayFS: starts at once, stores only changes | A full copy of the image for each container |
| Images | [Share their layers](image-layers-design.md): each is stored once | A full copy of its files for each image and tag |
| Files of a build | OverlayFS for each step | A full copy for each stage |
| Unchanged steps of a build | [Reused](#steps-that-are-reused) | Run every time |
| Network | A bridge for each network, with CNI plugins | `pasta`, or `slirp4netns` |
| Containers find each other by name | Yes, on the same network | No |
| Root in the container is | Root | Your own user |

Without root, other users in a container get IDs from your ranges in `/etc/subuid` and `/etc/subgid`. Most
distributions set these up, and `ceedocker doctor` tells you if they are missing. Without them, a container has only
root: `USER` in an image is ignored, and images that switch users when they start, such as nginx and redis, fail.

#### Limits without root

`--memory`, `--cpus`, `pause` and `update` need a cgroup for the container. Without root, your user's systemd makes it, if:

- it goes on after you log out: `sudo loginctl enable-linger $USER`. Otherwise the containers would end with your login.
- it may set limits for memory and CPU, as on most distributions with cgroup v2.
- `crun` is built with systemd, as on most distributions (`crun --version` shows `+SYSTEMD`).

Otherwise containers run without limits and cannot be paused. A container that was started without a cgroup gets one at its next
start.

### Networks

As root, containers without `--network` are on `ceedocker0` (`10.88.0.0/16`). Each network you make gets a range of its own.
`--network host` uses the machine's own network, and `--network none` gives no network. As root, a container
can [join and leave networks](cli.md#networks-and-volumes) later.

A published port that a program of the machine already has, TCP or UDP, makes the start fail with `address already in use`, as
does one that another running container publishes, with `port is already allocated`.

### Building images

CeeDocker reads the Dockerfile itself, without BuildKit.

| Works | Does not work |
|---|---|
| `FROM`, with `AS`, `scratch`, an earlier stage and `--platform`; `--target` | |
| `RUN`, `CMD`, `ENTRYPOINT`, `SHELL` | |
| `RUN --mount` with `type=bind`, `cache`, `secret` and `tmpfs`; `--secret` | `type=ssh`, `RUN --network` and `RUN --security`: these stop the build. `size` of a `tmpfs` has no effect. |
| `WORKDIR`, `USER`, `ENV`, `LABEL` and `--label`, `STOPSIGNAL` | `ONBUILD`: has no effect, and the build says so |
| `HEALTHCHECK`, which the [daemon runs](configuration.md#health-checks) | |
| `VOLUME`: a container gets [a volume of its own](configuration.md#volumes-without-a-name) | |
| `EXPOSE` | It is only kept with the image, for a push. |
| `ARG` and `--build-arg`; `BUILDPLATFORM`, `TARGETPLATFORM` and their `…OS`, `…ARCH` and `…VARIANT` | Other arguments that BuildKit sets, such as `TARGETSTAGE` |
| `--platform`, for one platform | Several platforms at once |
| `COPY` and `ADD`, with `*`, `?` and `[a-z]`, `--chown` and `--chmod`; `COPY --from` a stage or an image; `ADD` of an archive | URLs, `--parents` and `--exclude`: these stop the build |
| Text in the Dockerfile (`<<EOF`) for `RUN`, `COPY` and `ADD` | |
| `.dockerignore`, and `NAME.dockerignore` beside a Dockerfile called `NAME` | |

`$NAME`, `${NAME}` and `${NAME:-default}` work as in Docker, also with `-`, `+` and `?`. Other forms stop the build. An `ARG`
counts only in its stage and those made from it. One before the first `FROM` is for `FROM` lines, and a stage that needs it
repeats `ARG NAME`.

`RUN` for another platform needs emulation, such as `qemu-user-static`, which the shared VM does not have. Without it, compile in a
stage `FROM --platform=$BUILDPLATFORM` and `COPY --from` it. An image pulled for another platform is stored beside your own, with
a name such as `docker.io/library/alpine:3.22@linux/amd64`.

`--secret id=NAME,src=FILE` or `id=NAME,env=VARIABLE` gives a `RUN --mount=type=secret,id=NAME` its value. It is never part of the
image, unless the command writes it there. In a Compose file, use
[`build.secrets`](compose.md#secrets-for-a-build). Over the Docker API, use [`docker build --secret`](docker-api.md#builds).

A `RUN --mount=type=cache` keeps its files from one build to the next, in `linux/build-cache/` of the
[data folder](configuration.md). `ceedocker builder prune` empties the caches that no build is using.

A build also builds stages that the target does not use, if they stand before it.

#### Steps that are reused

As root and in the shared VM, a build reuses what earlier builds did, up to the first step that changed, and says
`---> Using cache`. `--no-cache` runs all steps. The rules are Docker's:

- `COPY`, `ADD` and `RUN --mount=type=bind` run again if a file's name, content or permissions changed (for a mount, also its owner), but not for a
  new time.
- `RUN` runs again if the command, or an `ENV` or `ARG` before it, changed. What it downloads is not looked at, so
  `RUN apt-get update` stays as it is until something before it changes.
- Another value of a secret, other files in a `type=cache` and other proxy variables do not count.
- A new version of the base image runs everything again.

Also as in Docker, each step works on top of the files of the one before. If a `RUN` changes a file that an earlier step gave two names with
`ln`, only the name it uses changes.

If two builds need the same step, the second waits for the first. The results are in `linux/build-layers/` of the
[data folder](configuration.md), which only root can read, as a command may have written a secret into a file. After a build, those that were not used for longest
are removed until the rest is below 10 GB; [`CEEDOCKER_BUILD_CACHE_SIZE`](configuration.md#environment-variables) changes that, and
`0` keeps none. `ceedocker builder prune` removes them all, unless a build is running. The files that an image
needs always stay, and do not count, but after `prune` its steps run again.

### Security

Containers get a reduced set of capabilities, and a seccomp filter blocks calls such as `mount`, `ptrace` and `bpf`. `ping`
does not work, because `NET_RAW` is not among the capabilities. [`--cap-add` and `--cap-drop`](cli.md#options-of-run-and-create)
change them, and the filter then lets through what an added capability is for. `--privileged` does not exist.

## `ceevm`

Shows [CeeVM](https://github.com/CeeSafe/CeeVM) virtual machines as if they were containers. For most uses,
[`ceedocker machine`](cli.md#virtual-machines) is simpler, as it needs no switch of engine.

- `exec` goes over SSH, and needs guest port 22 forwarded. `CEEDOCKER_CEEVM_SSH_USER` sets the user.
- Volumes are folders shared with the machine.
- Pulling and removing images, and making networks, are not supported.
