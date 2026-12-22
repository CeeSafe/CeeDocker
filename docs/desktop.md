# Desktop app

Open it with `ceedocker`, or on macOS by opening `CeeDocker.app` ([how to make it](install.md#install-on-macos)).

| Tab | What you can do |
|---|---|
| **Containers** | Run an image; start, stop, kill and remove containers; see logs and details; run a command |
| **Compose** | See containers by Compose project; start and stop services |
| **Images** | Pull, build and delete images |
| **Volumes**, **Networks** | List, make and delete them |
| **Machines** | Start, pause, resume, stop and kill CeeVM machines; see their logs |
| **K8s & Share** | Start, stop and delete a local cluster; share a port on your local network |
| **Engine** | Start and stop the engine, the Docker API and the domain proxies, one by one or all at once |

The sidebar shows whether the engine, the Docker API and the proxies run. It is brought up to date every 3 seconds.

Containers that belong to the system, such as Apple's image builder and the shared VM, are hidden. **Show system** shows them.

Closing the window leaves the engine, the containers and the Docker API running.

## Pictures without a window

The app can draw a tab into a file, without a screen. This is useful in tests:

```sh
ceedocker ui --tab images --screenshot images.ppm
sips -s format png images.ppm --out images.png      # on macOS
```

Tabs are `containers`, `compose`, `images`, `volumes`, `networks`, `machines`, `k8s` and `engine`.
