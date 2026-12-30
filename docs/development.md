# Development

[Install](install.md) says what you need to build. Rules for changes are in [AGENTS.md](../AGENTS.md), and problems we found
in CeeSafe itself in [CEESAFE_FINDINGS.md](../CEESAFE_FINDINGS.md).

## Architecture

```mermaid
flowchart TD
    CLI["Command line"] --> BE
    UI["Desktop app"] --> BE
    CMP["Compose"] --> BE
    DKR["Docker client"] --> D["Daemon<br/>docker.sock"]
    D --> API["Docker API"] --> BE
    PX["Domain proxies"] --> BE
    BE{"ActiveBackend"}
    BE --> AC["apple-container<br/>runs container"]
    BE --> LX["linux-native<br/>runs crun or runc"]
    BE --> SV["shared-vm"]
    SV -->|"in one Apple container"| LX
    BE --> WS["wsl, on Windows"]
    WS -->|"over wsl.exe"| LX
    CLI --> CV["ceevm<br/>runs ceevm"]
```

- **One program.** The command line, the desktop app, the daemon and the proxies are all `ceedocker`.
- **`ActiveBackend`** (`src/backends.cee`) sends each call to the engine in use. Compose, the Docker API, the proxies and the app use only it.
- **The command line calls engines directly**, with a dispatcher for each: `dispatchLinuxNative`, `dispatchSharedVm` and `dispatchCeeVm`. `ceevm` is not in `ActiveBackend`.
- **On Windows, the engine is in WSL.** `SharedVmBackend` reaches it, over `ceedocker api-bridge` there in place of the socket; other commands
  are passed on whole (`dispatchWsl`).
- **Shared state is in `~/.ceedocker/meta.db`**, because the command line, the daemon and the app write it at the same time.
  Commits go to a log beside it (`meta.db-wal`), and the daemon keeps a connection open so that the log is not copied back
  after each one.

### How `shared-vm` works

- The VM is an Apple container that runs `ceedocker daemon` for Linux. Its image is built from a Dockerfile in `src/shared_vm.cee`.
- Commands run in the VM through `container exec`.
- The daemon on the Mac passes each Docker API connection on to the socket of the daemon in the VM.
- Published ports are opened by the daemon on the Mac, and carried to the VM's IP address. For UDP each client has a socket of its own towards the VM, so that answers find their way back. With several daemons for one VM, the one that holds `ports.lock` opens the ports, and the others ask it. A listener that is told to stop closes a channel when its thread has ended, and the request that ended the container is answered after that, or after two seconds.
- The domain proxies reach containers through the VM's daemon, as the Mac has no route to their addresses.

### How `linux-native` works

- A container is a folder in `~/.ceedocker/linux/containers`: its OCI configuration, `meta.json`, file system and log.
- `crun` or `runc` runs it. A runtime starts a container only once, so starting one again makes it anew on the files it left.
- Containers get the MTU of the machine's default route if it is below 1500, as in the VM. Otherwise the first longer datagram to each address is lost.
- As root, a container's network namespace is held by a mount until it is removed, so that its address and firewall rules can be taken back after it has ended.
- `rm` returns once the container and its ports are gone. `ceedocker linux-finish-remove` cleans up the rest in the background, and the daemon finishes what a crash left over.
- A detached container has a small shell that waits for the runtime's `run` and then calls `ceedocker linux-ended`, which keeps the exit code or, with `--rm`, removes the container. With a terminal, a `ceedocker linux-tty-run` process does this and holds the terminal.
- The runtime knows nothing of a container before its first start. Creating one makes its network namespace and notes it
  as `waiting` in its folder; the runtime's `run` joins that namespace. Only where the namespace cannot be made does the
  runtime's `create` make it, or where a file is copied into the container first, and the start deletes that again.
- A pull unpacks up to four layers at a time. What their marks for deleted files do depends on the layers below, so that
  follows one layer after the other.

## Source

| File in `src/` | What is in it |
|---|---|
| `main.cee`, `cli.cee` | Start, and the commands |
| `model.cee`, `backends.cee` | The types all engines share, the `RuntimeBackend` interface, and the choice of engine |
| `apple_container.cee`, `apple_names.cee`, `image_list_cache.cee` | `apple-container`, how its containers find each other, and the images it had last |
| `prune.cee` | What `docker container prune` and `docker network prune` remove |
| `prune_cli.cee` | The `prune` commands of `ceedocker`, which ask for the same as Docker's client |
| `image_ids.cee` | Images named by their ID, and their removal |
| `free_ports.cee` | The choice of a free port, and `ceedocker port` |
| `image_archives.cee`, `image_saving.cee` | Reading and writing the files of `docker save` |
| `port_claims.cee` | The published ports on `linux-native`, which a container has while it runs. In WSL as root, `ceedocker linux-hold-ports` listens on them, as Windows reaches no others |
| `shared_vm.cee` | `shared-vm`: its image, start and stop, and calls to the engine in it |
| `shared_relay.cee`, `shared_ports.cee`, `udp_ports.cee`, `shared_cli.cee` | Its Docker API connections, published ports and commands |
| `framed_stream.cee` | Connections to a container in it, in frames, as Apple's socket is not reliable about the end of one side |
| `broken_connections.cee` | What a client is told when such a connection breaks |
| `linux_backend.cee` | `linux-native`: containers, images and volumes |
| `dockerfile.cee` | The options of a build, and the variables and stages of a Dockerfile |
| `platform.cee` | Names of platforms, such as `linux/arm64` |
| `dockerfile_lines.cee` | The instructions of a Dockerfile and their `<<EOF` texts |
| `run_mounts.cee` | `RUN --mount`: caches, secrets and mounted folders, and `--secret` |
| `container_ids.cee` | `linux-native`: the IDs of containers, and how one becomes a name where a request or a command comes in |
| `volumes.cee` | `linux-native`: the volumes without a name that containers get, how volumes are filled, and who uses them |
| `run_options.cee` | The options of `run` and `create`, and what is said about those without effect |
| `build_settings.cee` | `SHELL`, `EXPOSE`, `VOLUME`, `STOPSIGNAL` and `HEALTHCHECK` |
| `build_copy.cee`, `docker_ignore.cee` | `COPY` and `ADD`, paths inside an image, and `.dockerignore` |
| `build_files.cee` | The folder of a build, and the files of its stages |
| `build_cache.cee` | The steps that builds reuse: [the design](layer-cache-design.md) |
| `container_files.cee` | `docker cp` with a container there that has ended |
| `container_changes.cee`, `container_commit.cee`, `container_update.cee` | `docker diff` and `export`, `commit`, and `update` there |
| `change_cli.cee` | The commands of these and of `pause`, for `linux-native` and `apple-container` |
| `container_texts.cee` | The command and the times that `docker ps` shows |
| `container_lists.cee` | Which containers `docker ps` shows, and in which order |
| `disk_usage.cee` | `docker system df`: what images, containers, volumes and builds take of the disk |
| `build_usage.cee` | What `docker buildx du` lists and `docker builder prune` removes |
| `image_layers.cee` | The layers that images share: [the design](image-layers-design.md) |
| `registry_pull.cee` | Downloading images from a registry |
| `image_push.cee` | The archives of layers for `push` |
| `network_changes.cee` | `network connect` and `disconnect` there |
| `ulimits.cee` | `--ulimit` |
| `linux_net.cee`, `linux_build.cee`, `oci_spec.cee`, `rootless.cee`, `rootless_limits.cee` | Its networks, image builder, OCI configuration, user IDs, and cgroups without root |
| `ceevm_backend.cee` | `ceevm` |
| `daemon.cee`, `docker_api.cee`, `http_body.cee` | The daemon, the Docker API, and request bodies |
| `buildkit.cee` | `docker build` over BuildKit's protocol: sessions, secrets, and the news of a build |
| `file_sync.cee`, `grpc.cee`, `protobuf.cee` | For it: the client's files, gRPC over HTTP/2, and its messages |
| `attach.cee`, `execs.cee`, `terminals.cee` | Attached runs, `exec` commands and terminals |
| `compose_changes.cee` | Whether `up` can leave a container as it is |
| `compose_conditions.cee` | Services that wait until another has done its work |
| `compose_command.cee` | The words of `compose`, and the services that a command is for |
| `compose_logs.cee` | `compose logs`: the logs of a project's containers side by side |
| `container_logs.cee` | What containers have written, read from the engine's file, and followed |
| `log_times.cee` | When containers wrote it: the daemon's notes on how the logs grow |
| `health.cee` | Health checks: their settings, running them, and what comes of it |
| `compose.cee` | The Compose commands |
| `compose_file.cee`, `compose_vars.cee` | What is taken from a Compose file, which settings are not, and the variables |
| `yaml.cee` | Reads YAML into a tree |
| `proxy.cee`, `proxy_connection.cee` | Local domains and certificates, and the connections to them |
| `extras.cee` | `diag`, `import`, `share` and `k8s` |
| `desktop.cee` | The desktop app |
| `tls_api.cee` | `ceedocker tls`, and the daemon's TLS port |
| `wsl.cee` | Windows: the way to the engine in WSL |
| `login_session.cee` | macOS: `ceedocker engine` over SSH, done in the session that has Apple's engine |
| `tray.cee` | The icon in the menu bar on macOS, and beside the clock on Windows |
| `meta.cee`, `paths.cee`, `json_helpers.cee` | `meta.db`, file paths and JSON |

## Check a change

```sh
ceesafec check
ceesafec fmt --check
ceesafec test                 # unit tests, in tests/
./tools/smoke-test.sh         # the whole program, on macOS
```

CI runs the first three and a build on macOS and Linux, and checks the output of `oci-spec`. It starts no containers.

### Smoke test

It runs the commands, the Docker API, Compose, the domain proxies and the app's pictures against a real engine. It needs `docker` on
your `PATH`, and the image `ubuntu:latest`. What it makes is named `smoke-*` or `ceedocker-smoke-*`, and is removed at the end.

Run it for both macOS engines:

```sh
CEEDOCKER_BACKEND=apple-container ./tools/smoke-test.sh
CEEDOCKER_BACKEND=shared-vm ./tools/smoke-test.sh
```

`linux-native` has no such script yet. Test changes to it by hand with `crun` and `runc`, as root and not, and over a
restart of the machine.

### Benchmark

`tools/bench-kiri.py` compares CeeDocker with [Kiri](https://github.com/libracoder/kiri), which must be running. `--backend shared-vm`
measures the shared VM.

## Tools

| Script | What it does |
|---|---|
| `tools/ceesafec.sh COMMAND` | Runs `ceesafec` in the pinned version, such as `tools/ceesafec.sh check`: if the installed one is another version, the copy `~/.ceesafe/bin/ceesafec-VERSION`, where there is one. The three scripts below use it, unless `CEESAFEC` names a compiler. |
| `tools/build-linux.sh` | Makes `out/ceedocker-linux-arm64` on a Mac, with `zig` |
| `tools/build-windows.sh` | Makes `out/windows/` with `zig`: `ceedocker.exe`, its installer and the Linux program for WSL |
| `tools/make-app.sh [--no-build]` | Makes and signs `out/CeeDocker.app`, with the Linux program if it has been built |
| `tools/notarize.sh [--build]` | Signs the app for others, and has Apple notarize it |
| `packaging/linux/install.sh [--systemd]` | Installs on Linux |
| `packaging/macos/install.sh [--no-login] [--remove]` | Installs the app and its menu bar icon on macOS |
| `packaging/windows/install.ps1 [-NoLogin] [-Remove]` | Installs the tray icon and control panel on Windows |
| `assets/logo/make.py` | Draws the logo and all the icons |

`make-app.sh` signs for your own Mac only, unless `CEEDOCKER_SIGN_IDENTITY` names a Developer ID certificate. `notarize.sh` needs
one, and an App Store Connect key in `~/.appstoreconnect`; the comments at its top say more.

## Change the compiler version

It is in two places, which must agree: `ceesafec` in `ceesafe.toml`, and `CEESAFEC_VERSION` with its checksums in
`.github/workflows/ci.yml`. CI uses the default branch of CeeUI and the other repositories, so a newer CeeUI can require a newer compiler.

## Making a release

1. Set the version in `ceesafe.toml` and `src/version.cee`, and merge that.
2. On a Mac with `zig`: `tools/build-linux.sh`, `tools/notarize.sh --build`, then `tools/make-release.sh`. It makes `out/release/`.
3. Test the files with `packaging/web/install.sh --from out/release`.
4. `gh release create vVERSION out/release/*`. From then on the install scripts use it.

`packaging/web/` holds the install scripts and their page. `.github/workflows/pages.yml` publishes them when they change on `main`.
