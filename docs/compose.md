# Compose

`ceedocker compose` runs Compose files itself. It needs no Docker plugin, and supports the part of Compose that most
single-machine projects use.

Two things to know first:

- **On `apple-container`, services cannot find each other by name.** For projects whose services talk to each other, use [`shared-vm`](engines.md#shared-vm), or `linux-native` as root. There, both the service's name and the container's name work.
- **A key that is not listed here is ignored without a message.** Check your file against this page.

## Commands

```sh
ceedocker compose up
```

| Command | What it does |
|---|---|
| `up` | Builds images, then makes and starts all services in the background |
| `ps` | Lists the project's containers |
| `logs` | Shows the last 100 lines of each service |
| `exec SERVICE CMD...` | Runs a command in a service |
| `build` | Builds the images only |
| `stop` | Stops the services |
| `restart` | Makes all containers anew, without building |
| `down` | Removes the containers and the project's network. Volumes are kept. |

| Option | Meaning |
|---|---|
| `-f FILE` | The file to use. Otherwise `compose.yml`, `compose.yaml`, `docker-compose.yml` or `docker-compose.yaml` here. |
| `--profile NAME` | For `up`: also start services with this profile. One name only. |

`up` always runs in the background, and **replaces existing containers** of the project, so what they wrote outside
volumes is lost.

The project is named after the folder of the file. A container is named `<project>-<service>`, or as `container_name` says.

## Example

```yaml
services:
  web:
    build: .
    ports: ["3000:3000"]
    environment:
      CACHE_HOST: cache
    depends_on: [cache]
    restart: always

  cache:
    image: redis:8
    env_file: cache.env
    volumes:
      - shop-cache-data:/data
    healthcheck:
      test: redis-cli ping
```

In a folder named `shop`, this makes the containers `shop-web` and `shop-cache`. The volume is made when it is first used.

## Keys of a service

| Key | Notes |
|---|---|
| `image` | |
| `build` | A folder, or `context` and `dockerfile`. Not `args` or `target`. |
| `command`, `entrypoint` | Text or a list |
| `container_name` | |
| `depends_on` | Sets the order. Conditions such as `service_healthy` are ignored. |
| `healthcheck` | Only `test`; see below |
| `environment`, `env_file` | |
| `ports` | `"[IP:]HOST:CONTAINER[/PROTO]"`. Other forms, such as ranges, are not published, and `up` says so. |
| `volumes` | `SOURCE:TARGET[:ro]`. Relative folders start with `./` or `../`. The long form is not supported. |
| `networks` | Only the first; see below |
| `secrets`, `configs` | See below |
| `restart` | `always`, `unless-stopped`, `on-failure[:N]`. Needs the [daemon](configuration.md#restart-policies). |
| `user`, `working_dir`, `labels`, `platform` | |
| `mem_limit`, `deploy.resources.limits.memory` | Such as `512m` or `2g`. There is no limit for CPUs. |
| `extra_hosts` | A list of `host:ip` |
| `profiles` | |

Lists and maps can also be in brackets: `ports: ["8080:80"]`.

## What differs from Docker Compose

- **Variables are not filled in.** `${NAME}` in the file stays as it is. Use `env_file`.
- **Networks are not made.** Services without `networks` join `<project>_default`, which `up` makes. Any other network must exist already: `ceedocker network create NAME`.
- **Named volumes are not separate for each project.** `data:/var/lib/data` uses the volume `data`, which another project with the same name in its file shares. Use names of your own, as in the example.
- **A health check is run only by `up`.** After it starts a service, `up` tries `test` up to 15 times, half a second apart, and goes on with a warning if it never succeeds. `interval`, `timeout` and `retries` are ignored.
- **`restart` leaves out services with a profile.**

## Secrets and configs

Both take a `file` or a variable of your shell with `environment`:

```yaml
services:
  app:
    image: myapp
    secrets: [api_key]
    configs:
      - source: settings
        target: /etc/myapp/settings.json

secrets:
  api_key:
    file: ./api_key.txt

configs:
  settings:
    file: ./settings.json
```

They are mounted read-only at `/run/secrets/<name>` and `/run/configs/<name>`. A `target` that is an absolute path works too;
on `apple-container` the file is copied there just after the start, so a program that reads it at once may miss it.

Copies are kept in `~/.ceedocker/compose` until `down`.
