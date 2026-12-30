# <picture><source media="(prefers-color-scheme: dark)" srcset="assets/logo/name-on-dark.svg"><img src="assets/logo/name-on-light.svg" alt="CeeDocker" height="72"></picture>

CeeDocker runs containers on macOS and Linux. It is one small program with a command line, a desktop app, a Docker-compatible
API and its own Compose, written in [CeeSafe](https://github.com/CeeSafe/CeeSafe).

- **Works with the `docker` client** and tools that use its API.
- **On a Mac, you choose the engine:** a virtual machine for each container, or one shared by all, which starts containers in under a tenth of a second.
- **On Linux, there is no daemon to run containers:** it uses `crun` or `runc` directly, with or without root.
- **Local addresses** such as `http://web.ceedocker.local:8080` for your containers, with HTTPS.

CeeDocker is young (version 0.1.0), and does not do all that Docker does. Read [what does not work](docs/limitations.md) before you
rely on it.

## Quick start

On macOS (Apple silicon), and on Linux with `| sh -s -- --packages` at the end:

```sh
curl -fsSL https://ceesafe.github.io/CeeDocker/install.sh | sh
```

On Windows, with a Linux distribution in WSL2, in PowerShell:

```powershell
irm https://ceesafe.github.io/CeeDocker/install.ps1 | iex
```

[Install](docs/install.md) says what this does, and how to build CeeDocker yourself. Then:

```sh
ceedocker doctor                 # what is installed, and what is missing
ceedocker engine start           # on macOS: starts the engine and the Docker API
```

Run a web server, and look at it:

```sh
ceedocker run -d --name web -p 8088:80 nginx:alpine
curl http://localhost:8088
ceedocker logs web
ceedocker rm -f web
```

Use the Docker client with it:

```sh
ceedocker setup                  # makes the Docker context "ceedocker"
docker --context ceedocker run -it --rm alpine sh
```

Start a Compose project, or open the desktop app:

```sh
ceedocker compose up             # in a folder with a compose.yml
ceedocker                        # the app
```

## Which engine on a Mac?

| | `apple-container` (default) | `shared-vm` |
|---|---|---|
| Start a container and run a first command | 764 ms | 88 ms |
| Isolation | Each container has its own virtual machine | Containers share one |
| Containers find each other by name | Only Compose services | Yes |
| Folders you can mount | Any | Your home folder, `/tmp`, and others you name |

Times are Apple's own program for the first and CeeDocker for the second, on one Apple silicon Mac. For development with Compose, `shared-vm`
is usually the better choice. It takes [a few commands to set up](docs/engines.md#set-it-up).

## Documentation

| Page | What is in it |
|---|---|
| [Install](docs/install.md) | What you need, building, macOS, Linux and Windows, removing |
| [Engines](docs/engines.md) | The engines, how they differ, and how to choose |
| [Commands](docs/cli.md) | Every command and option |
| [Compose](docs/compose.md) | Supported keys, and what differs from Docker Compose |
| [Docker API](docs/docker-api.md) | Which Docker commands and options work |
| [Local domains](docs/domains.md) | Addresses and HTTPS for containers |
| [Desktop app](docs/desktop.md) | What each tab does, and its icon in the menu bar on macOS or beside the clock on Windows |
| [Configuration](docs/configuration.md) | Variables, labels, restart policies and files |
| [Limitations](docs/limitations.md) | What does not work, and what it was tested on |
| [Development](docs/development.md) | Architecture, source, tests and releases |

## Help

If something does not work, run `ceedocker doctor` first. To report a problem, open an
[issue](https://github.com/CeeSafe/CeeDocker/issues) with the output of `ceedocker diag report`. It leaves out keys, tokens and your containers'
variables, but read it before you post it.

## Related projects

- [Kiri](https://github.com/libracoder/kiri), which gave CeeDocker many of its ideas
- [apple/container](https://github.com/apple/container), which runs containers on macOS
- [CeeVM](https://github.com/CeeSafe/CeeVM), [CeeUI](https://github.com/CeeSafe/CeeUI), [ceetls](https://github.com/CeeSafe/ceetls), [CeeSafe.Web](https://github.com/CeeSafe/CeeSafe.Web) and [sqlite](https://github.com/CeeSafe/sqlite), the CeeSafe projects it uses

## License

CeeDocker is licensed under the [Apache License 2.0](LICENSE). [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) has the notices of what its programs contain.
