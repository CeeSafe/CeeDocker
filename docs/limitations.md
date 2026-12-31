# Limitations

What does not work, or not as you may expect. Limits that belong to one feature are on its page: [Compose](compose.md),
[Docker API](docker-api.md), [building images on Linux](engines.md#building-images), [shared VM](engines.md#what-is-different).

## All engines

- **Restart policies need the daemon**. See [restart policies](configuration.md#restart-policies).
- **Health checks need the daemon.** See [health checks](configuration.md#health-checks).
- **Only stopped containers can be renamed.**
- **`docker start -ai`** connects your keyboard only if the container was made with `-i`.
- **`docker attach`** without a terminal: press Ctrl-C three times to leave.
- **`docker attach --no-stdin` with a terminal:** if the client leaves, that is noticed only when the container next writes something.
- **`docker exec -dt`:** the command loses its terminal when the daemon stops. Without `-t` it goes on.

## `apple-container`

- **Only [Compose](compose.md) services find other containers by name**, also those of `docker compose`, and only with Apple's `container` 1.0 or later. Elsewhere use IP addresses, or `shared-vm`.
- **`docker attach` cannot send input** to a container that is already running. Use `docker exec -it`.
- **`docker stats` shows zeros.** Apple's `container` is not asked for its figures.
- **`docker exec -d`** waits half a second for the command to fail. A later failure shows only in the exit code.
- **A health check that runs out of time** and ignores `SIGTERM` goes on in the container, as Apple's `container` cannot end it otherwise.
- **`VOLUME` in an image and `-v FOLDER`** give a container no volume. See [volumes without a name](configuration.md#volumes-without-a-name).
- **Terminal size:** a command that asks for it at once may see none, as it is set just after the start.
- **Containers not made by CeeDocker** may show no creation time.
- **Builds** use Apple's builder. A secret can have about 12 KB: with a larger one, the build stops with "Stream unexpectedly closed".
  `COPY` gives files the time of the build, and folders the mode 755.

### Apple `container` 0.5.0

Version 1.8.0 has none of these problems:

- A published port sends nothing until the client has sent something. Servers that speak first, such as MySQL and SMTP, seem dead. The container's own IP address works.
- `run -i` and `exec -i` hang when a lot is sent in while the container writes, for example 1 MB through `cat`.
- A container started again just after it ended can fail with "shuttingDown", and is then deleted.

## `linux-native` and `shared-vm`

- **`docker cp` into a stopped container with `--read-only`** works only for its writable volumes, and only if CeeDocker runs as root.
- **A script whose interpreter is missing,** or a file that is no program, exits with 1, as `crun` finds that out only after
  the start. In Docker, `docker run` exits with 127 for a missing interpreter.
- **`ping` does not work** in containers without `--cap-add NET_RAW`.
- **`--init` (`shared-vm`)** has no effect yet, and a warning says so: the VM has no program for it.
- **Files changed on the Mac (`shared-vm`):** for up to a second, a container that is already running may see a file as it was when it last looked: cut to its old length, or missing. Builds, Compose and new containers see it as it is.
- **Connections that break (`shared-vm`):** when the Mac is busy, Apple's `container` 1.8.0 now and then closes a connection to the VM that is in use
  ([apple/containerization#911](https://github.com/apple/containerization/pull/911)). `docker save` and `docker cp` from a container go on where they stopped.
  Other commands end with an error: run them again. `docker run`, `exec`, `attach` and `start -a` say that the connection broke, and the container goes on
  without them: `docker logs` has the rest of its output, unless it was started with `--rm` and has ended.
- **`docker run` without `-d` needs the daemon to stay up**, as the container belongs to it. Containers with `-d` do not.
- **`docker attach` can send input** only to a container started with `-dt`.
- **A container started again gets a new IP address.** It keeps its files.
- **After the machine restarts**, containers show as stopped once the daemon runs. Without it, `ceedocker start` does not find them.
- **Exit codes:** a container that was running when the machine stopped, or whose `linux-ended` shell was killed, shows 255.
- **`push`** of images you build has only been tested with a local `registry:2`. Without root, `push` and `save` make one layer of all the files of an image that you built.
- **Images pulled or built by an older version** share no files with others until you pull or build them again.

## `linux-native` without root

- **Files made by other users** of a container belong to IDs from your ranges. In a mounted folder, you need `sudo` or a container to delete them.
- **Without ID ranges, builds stop at files that their owner cannot read**, such as after `chmod 000`: your own user has to copy them.
- **Containers cannot reach each other by name**, and not the host's `127.0.0.1`. `--add-host NAME:host-gateway` does not work.
- **Limits and `pause` need your user's systemd**, and that it goes on after you log out. [What it takes](engines.md#limits-without-root). Without it, `--memory` and `--cpus` have no effect.
- **Images pulled by an old version** have all files owned by root. Pull them again.

## Windows

- **The engine runs in WSL2**, or [on another computer](install.md#an-engine-on-another-computer). In WSL CeeDocker works as on Linux. `ceedocker.exe` is its tray icon, its control panel and a command
  that passes everything on to it.
- **Paths in a command are not translated:** write `/mnt/c/Users/me/app` for `C:\Users\me\app`, or a path relative to the current folder.
- **There is no named pipe on Windows.** Docker's client connects [over TLS](install.md#dockers-client-on-windows); a tool that wants a
  pipe cannot.
- **A mounted folder of Windows** is expected under `/mnt`, where WSL has the drives unless `wsl.conf` says otherwise.
- **Published UDP ports** cannot be reached from Windows in WSL's usual network mode, which passes on only TCP.
- **Containers stop when WSL does**, which is soon after the last program on Windows that uses it. The tray icon keeps it on.

## Tested on

| System | With |
|---|---|
| macOS 27 on Apple silicon | Apple `container` 1.8.0, `apple-container` and `shared-vm` |
| Debian 13, `x86_64` | `crun` 1.21, `runc` 1.3.6 |
| Ubuntu 26.04 in WSL2 on Windows 11, `x86_64` | `crun` 1.21, `runc` 1.4.0 |

Debian was tested in a VM, also without root, there with `runc` 1.1.15. Restarts of the machine have been tested with an earlier version
only.
