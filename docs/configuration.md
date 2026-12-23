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
- `on-failure` does not look at the exit code: a container that ended well is started again too. `N` is the most times it is started again.

## Health checks

A container has the health check of its image, from `HEALTHCHECK` in its Dockerfile. [Options of `run`](cli.md#options-of-run-and-create),
`docker run --health-cmd` and the like, or `healthcheck` in a [Compose file](compose.md#health-checks) change it or turn it off.

- **The daemon runs the checks**, by the same rules as Docker, and notices a new container within about 2 seconds. Without it, a container stays at `starting`.
- `ceedocker ps`, `docker ps` and `docker inspect` show `starting`, `healthy` or `unhealthy`. `docker inspect` also has the last 5 results, and `docker events` tells of changes.
- **An unhealthy container goes on running**, as in Docker. A restart policy does not look at health.

## Files

Everything is under `~/.ceedocker`:

| Path | What it is |
|---|---|
| `meta.db` | SQLite: when containers were made, which ones you stopped, the chosen engine |
| `run/` | `docker.sock`, and the process IDs of the daemon and proxies |
| `logs/` | Logs of background programs |
| `certs/` | Certificates and keys for local domains. Keep `ca.key` to yourself. |
| `hosts/` | `apple-container`: the `/etc/hosts` of each Compose container |
| `compose/` | Copies of secrets and configs, while a project is up |
| `k8s/` | The local cluster's `kubeconfig.yaml` |
| `linux/` | `linux-native`: images, containers, volumes, networks, build caches, reusable build steps and the folders of running builds |
| `shared-vm/` | `shared-vm`: its socket, program and image files |
| `ceevm/volumes/` | `ceevm`: volumes |

Apple's `container` keeps its own images, containers and volumes in `~/Library/Application Support/com.apple.container`.

Files ending in `.tsv.bak` are what older versions used before `meta.db`. You can delete them.
