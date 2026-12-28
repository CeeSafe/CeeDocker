# Configuration

CeeDocker has no configuration file. It reads environment variables, and labels on containers.

## Environment variables

The daemon keeps the variables it was started with. After a change, run `ceedocker engine restart`.

| Variable | Meaning | Default |
|---|---|---|
| `CEEDOCKER_BACKEND` | The [engine](engines.md): `apple-container`, `shared-vm`, `linux-native` or `ceevm` | What `engine use` chose, else `apple-container` on macOS and `linux-native` on Linux |
| `CEEDOCKER_CONTAINER_BIN` | Apple's `container` program | `/usr/local/bin/container` |
| `CEEDOCKER_OCI_RUNTIME` | Path of `crun` or `runc` | `crun`, else `runc`, from `PATH` |

For `linux-native` and `shared-vm`:

| Variable | Meaning | Default |
|---|---|---|
| `CEEDOCKER_BUILD_CACHE_SIZE` | Most space for [reusable build steps](engines.md#steps-that-are-reused), such as `20g`. `0` keeps none. | `10g` |

For `shared-vm`:

| Variable | Meaning | Default |
|---|---|---|
| `CEEDOCKER_SHARED_VM_CPUS` | CPUs of the VM | `4` |
| `CEEDOCKER_SHARED_VM_MEMORY` | Most memory it can use | `4g` |
| `CEEDOCKER_SHARED_VM_FOLDERS` | More Mac folders to share, separated by `:` | None |
| `CEEDOCKER_SHARED_VM_LINUX_BIN` | Path of `ceedocker-linux-arm64` | Beside `ceedocker`, or in the app |
| `CEEDOCKER_SHARED_VM_NAME` | Name of its Apple container | `ceedocker-shared-vm` |

For `ceevm`:

| Variable | Meaning | Default |
|---|---|---|
| `CEEDOCKER_CEEVM_BIN` | Path of `ceevm` | `~/dev/CeeSafeApps/CeeVM/out/ceevm` |
| `CEEDOCKER_CEEVM_VMS_DIR` | Folder of the machines | `~/Library/Application Support/CeeVM/VMs` |
| `CEEDOCKER_CEEVM_SSH_USER` | User for `exec` over SSH | SSH's own default |

## Labels

| Label | Meaning |
|---|---|
| `ceedocker.domain` | Another [local domain](domains.md) for the container |
| `ceedocker.port` | The container port its domains go to |
| `com.ceedocker.restart` | Its restart policy |

## Restart policies

`always`, `unless-stopped`, `on-failure` and `on-failure:N`. Set one with `docker run --restart`, with `restart` in a Compose file,
or with the label.

- **The daemon carries them out**, so they work only while it runs. It looks every 2 seconds.
- A container you stop yourself stays stopped, with `always` too.
- `on-failure` leaves a container that ended with exit code 0 stopped. `N` is the most times it is started again. The count begins anew when you start or restart the container (`docker start`, `ceedocker start`, `ceedocker restart`, `ceedocker compose restart`, the desktop app), and for a new container of the same name. It outlasts a restart of the daemon, of the engine and of the machine: as in Docker, a container that had used up its tries is then not started again.
- With `apple-container`, `on-failure` starts a container that ended well again too, as Apple's `container` does not tell the exit code.
- A container that has used up the `N` tries stays as it is: a prune removes it, and `ceedocker compose logs -f` does not wait for it.

## Health checks

A container has the health check of its image, from `HEALTHCHECK` in its Dockerfile. [Options of `run`](cli.md#options-of-run-and-create),
`docker run --health-cmd` and the like, or `healthcheck` in a [Compose file](compose.md#health-checks) change it or turn it off.

- **The daemon runs the checks**, by the same rules as Docker, and notices a new container within about 2 seconds. Without it, a container stays at `starting`.
- `ceedocker ps`, `docker ps` and `docker inspect` show `starting`, `healthy` or `unhealthy`. `docker inspect` also has the last 5 results, and `docker events` tells of changes.
- **An unhealthy container goes on running**, as in Docker. A restart policy does not look at health.

## Volumes without a name

An image can name folders with `VOLUME`, as databases do for their data, and you can name others with `-v FOLDER`. On `linux-native` and
`shared-vm`, a container gets a new volume for each of them, unless you mount something there yourself. As in Docker, the volume begins
with what the image has in the folder, has a long random name, and **outlives the container**:

| Command | What happens to these volumes |
|---|---|
| `rm`, `compose down` | They stay. |
| `rm -v`, or the end of a container made with `--rm` | They are removed, unless another container uses them. |
| `rename`, `compose up`, `compose restart` | The new container goes on with them. |
| `volume prune` | Those that no container uses are removed. Volumes that you named are removed only with `-a`. |

To find the data again easily, give the folder a [named volume](#volumes-with-a-name): `-v data:/var/lib/postgresql/data`.

On `apple-container`, these folders stay in the container's own files (`run` says so for `-v FOLDER`), and are deleted with it. Volumes of Apple's `container` begin
empty but for a `lost+found` folder, belong to root, and serve one container at a time, so many images would not start with them.

## Volumes with a name

`-v data:/folder` mounts the volume `data`, which is made if it is not there. On `linux-native` and `shared-vm` these work as in Docker:

- **An empty volume gets the image's files** in the folder, with their owner and permissions, when a container is made with it. One that has files
  stays as it is. `-v data:/folder:nocopy`, or `volume-nocopy` for `--mount`, leaves it empty.
- **A volume in use is not removed.** `volume rm` names the containers that have it, also stopped ones. Remove these first.

On `apple-container`, volumes begin empty but for `lost+found`. On `ceevm` they begin empty, and `volume rm` does not look at who uses them.

## Files

Everything is under `~/.ceedocker`:

| Path | What it is |
|---|---|
| `meta.db` | SQLite: when containers were made, which ones you stopped, which ones their restart policy has started again and which ones used up its tries, their health, which volumes have no name of yours, the chosen engine. `meta.db-wal` and `meta.db-shm` belong to it: copy or remove all three together, and with CeeDocker stopped |
| `log-times/` | When containers wrote what is in their logs, for `-t`, `--since` and `--until` of `logs` |
| `run/` | `docker.sock`, and the process IDs of the daemon and proxies |
| `logs/` | Logs of background programs |
| `certs/` | Certificates and keys for local domains. Keep `ca.key` to yourself. |
| `hosts/` | `apple-container`: the `/etc/hosts` of each Compose container |
| `api-builds/` | The files and secrets of a `docker build`, while it runs |
| `compose/` | Copies of secrets and configs, while a project is up |
| `k8s/` | The local cluster's `kubeconfig.yaml` |
| `linux/` | `linux-native`: images, containers, volumes, networks, build caches, layers of images and builds, and the folders of running builds |
| `shared-vm/` | `shared-vm`: its socket, program and image files |
| `ceevm/volumes/` | `ceevm`: volumes |

Apple's `container` keeps its own images, containers and volumes in `~/Library/Application Support/com.apple.container`.

Files ending in `.tsv.bak` are what older versions used before `meta.db`. You can delete them.
