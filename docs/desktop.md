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

## The icon in the menu bar on macOS

Opening `CeeDocker.app` also puts an icon, a C, in the menu bar. `ceedocker tray` puts it there without the window.
[packaging/macos/install.sh](install.md#install-on-macos) has it start at each login.

| Icon | Engine |
|---|---|
| C with a container in it | Runs, and Docker's client can use it |
| C with an outlined container | Starting or stopping |
| Empty C | Stopped, or its Docker API is; the menu's first line says which |

Its menu opens the control panel and starts and stops the engine with its Docker API. **Stop engine and all containers** does so at
once, without a question. Closing the panel leaves the icon. **Quit** takes the icon away and leaves the engine as it is.

## The tray icon on Windows

`ceedocker tray` puts an icon beside the clock. [install.ps1](install.md#install-on-windows) has it start at each login. Windows may
keep the icon behind the **^** arrow; drag it out to see it always.

| Icon | Engine in WSL |
|---|---|
| Green | Running; the tooltip says how many containers run |
| Amber | Starting or stopping |
| Grey | Stopped, or WSL has no CeeDocker that this version can use |

Its menu opens the control panel and starts and stops the engine. Closing the panel leaves the icon. **Quit** takes the icon away and
leaves the engine as it is.

**WSL stops a distribution that nothing on Windows uses, and with it your containers.** The icon counts as a use: while it is there, WSL stays on.

The panel is the one above, without **Machines**, **K8s & Share** and the proxies, which would act on Windows and not on the engine. A
build folder may be a Windows path, such as `C:\Users\me\app`.

With [an engine on another computer](install.md#an-engine-on-another-computer) the icon shows that one. Stopping it stops its containers too.

## Pictures without a window

The app can draw a tab into a file, without a screen. This is useful in tests:

```sh
ceedocker ui --tab images --screenshot images.ppm
sips -s format png images.ppm --out images.png      # on macOS
```

Tabs are `containers`, `compose`, `images`, `volumes`, `networks`, `machines`, `k8s` and `engine`.
