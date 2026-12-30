# Compose

`ceedocker compose` runs Compose files itself. It needs no Docker plugin, and supports the part of Compose that most
single-machine projects use.

Two things to know first:

- **Services find each other by name**, by the service's or the container's, if they are on the same network. This does not work on `linux-native` without root, or on `apple-container` with Apple's `container` before 1.0.
- **Settings that are not supported have no effect, and `up` lists them**; see [settings without effect](#settings-without-effect).

## Commands

```sh
ceedocker compose up
```

| Command | What it does |
|---|---|
| `up [SERVICE...]` | Builds the images that have a `build`, pulls the others if you do not have them, and starts the services in the background |
| `ps [SERVICE...]` | Lists the project's containers |
| `logs [OPTIONS] [SERVICE...]` | Shows the last 100 lines of each service. [Options](#logs) |
| `exec SERVICE CMD...` | Runs a command in a service |
| `build [SERVICE...]` | Builds the images only. `--no-cache`: without the steps of earlier builds. |
| `stop [SERVICE...]` | Stops the services |
| `restart [SERVICE...]` | Stops the services and starts the same containers again. Changes in the file need `up`. |
| `down [SERVICE...]` | Removes the containers and the project's networks, or only the containers of the services that you name |
| `down -v` | Also removes the project's [volumes](#removing-volumes), **with their data** |

| Option | Meaning |
|---|---|
| `-f FILE` | The file to use. Otherwise `compose.yml`, `compose.yaml`, `docker-compose.yml` or `docker-compose.yaml` here. |
| `-p NAME`, `--project-name NAME` | The [project's name](#the-projects-name) |
| `--force-recreate` | For `up`: makes all containers anew |
| `--profile NAME` | For `up` and `restart`: also services with this profile. One name only. |

A service or option that there is not is an error, and nothing is done.

`up` always runs in the background. It **leaves a container as it is** if neither the service nor its image has changed, and starts it if
it has stopped. A change in the file, an `env_file`, a variable, a secret, a config or the image makes the container anew: what it wrote outside
volumes is then lost. So it is once for containers of a CeeDocker version before this one, and for those that `docker compose` made.

**`up SERVICE`** also starts the services that it needs by `depends_on`. Those that run already are left as they are. With
`--no-deps` it starts only the ones that you name. A service that you name needs no `--profile`.

### Removing volumes

`down -v` removes the volumes that belong to the project alone, and those [without a name](configuration.md#volumes-without-a-name)
of its containers. It keeps, and names, a volume that has a `name` in the file, as other projects may use it: remove that with
`ceedocker volume rm`. It never touches an `external` one.

## The project's name

It is the first of these that there is:

1. `-p NAME`
2. `COMPOSE_PROJECT_NAME`, in your shell or the `.env` file
3. `name: NAME` at the top of the file
4. The name of the file's folder

It has small letters, digits, `-` and `_`, and begins with a letter or digit. In a folder's name, other characters become `-`. A container
is named `<project>-<service>`, or as `container_name` says.

**Earlier versions ignored `name` in the file.** After the update, such a project gets new containers and empty volumes. It warns as
long as there are some with the folder's name. `ceedocker compose -p FOLDER down` removes the old containers. To go on with
your data, set `name` to the old name, or [copy the volumes](#volumes-from-earlier-versions).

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
      - data:/data
    healthcheck:
      test: redis-cli ping

volumes:
  data:
```

In a folder named `shop`, or with `name: shop` at the top, this makes the containers `shop-web` and `shop-cache`, the network `shop_default` and the volume `shop_data`.

## Keys of a service

| Key | Notes |
|---|---|
| `image` | |
| `build` | A folder, or `context`, `dockerfile`, `target`, `args` and [`secrets`](#secrets-for-a-build). An argument without a value gets the one from your shell. |
| `command`, `entrypoint` | Text or a list |
| `container_name` | |
| `depends_on` | Sets the order. With `condition: service_healthy`, `up` waits for the [health check](#health-checks), also for one that only the image has. With `condition: service_completed_successfully`, it waits until the other service has ended; if that failed, the service does not start, nor do those that need it, and `up` exits with 1. `apple-container` does not tell exit codes: there `up` warns and starts the service in any case. |
| `healthcheck` | `test`, `interval`, `timeout`, `retries`, `start_period`, `start_interval` and `disable`; see [health checks](#health-checks) |
| `hostname` | Not on `apple-container`, where it is always the container's name |
| `environment`, `env_file` | A variable without a value gets the one from your shell |
| `ports` | `"[[IP:]HOST:]CONTAINER[/PROTO]"`, or the [long form](#ports-in-the-long-form). Without `HOST` a [free port](cli.md#free-ports) is chosen. Ranges are not published, and `up` says so. |
| `volumes` | `SOURCE:TARGET[:ro][,nocopy]`, where the source is a folder or a [volume](#volumes), or only a folder of the container for a [volume without a name](configuration.md#volumes-without-a-name). Relative folders start with `./` or `../`, those in your home folder with `~/`. A folder that is not there is made. Or the [long form](#volumes-in-the-long-form). |
| `networks` | See [networks](#networks). Of their settings, only `aliases`. |
| `secrets`, `configs` | See below |
| `restart` | `always`, `unless-stopped`, `on-failure[:N]`. Needs the [daemon](configuration.md#restart-policies). |
| `user`, `working_dir`, `labels`, `platform` | `platform` is for the `build` too |
| `mem_limit`, `deploy.resources.limits.memory` | Such as `512m` or `2g` |
| `cpus`, `deploy.resources.limits.cpus` | Such as `2` or `0.5`, as [`--cpus`](cli.md#options-of-run-and-create). `0` is no limit. |
| `extra_hosts` | A list of `host:ip`. `host-gateway` is [the host](cli.md#options-of-run-and-create). On `apple-container`, needs Apple's `container` 1.0 or later. |
| `dns` | The IP address of a DNS server, or a list of them; as [`--dns`](cli.md#options-of-run-and-create). Not `dns_search` and `dns_opt`. |
| `init` | `true` runs a small program first, which passes signals on and cleans up after others |
| `stop_signal`, `stop_grace_period` | What a stop sends, and how long it waits before it kills, such as `1m30s`. Whole seconds, rounded up. Not on `apple-container`. |
| `ulimits` | Such as `nofile: 1024`, or with `soft` and `hard` |
| `cap_add`, `cap_drop`, `read_only`, `tmpfs` | As [for `run`](cli.md#options-of-run-and-create) |
| `profiles` | |

The file can use all common YAML: any indentation, lists and maps in brackets, text over several lines with `|` and `>`, and
anchors with `&`, `*` and `<<`. If it is not valid, `up` names the line.

### Settings without effect

`up` warns about settings that it does not support, in one line for each service that it starts and one for the rest of the file:

```text
ceedocker compose: warning: web: not supported, so without effect: build.cache_from, dns
```

The services start all the same, so check whether yours can do without them. There is no warning for `version`, `expose` and names that begin
with `x-`, which change nothing.

## Logs

`ceedocker compose logs` puts the name of the container before each line, as in `web  | ready`. It takes
[the options of `ceedocker logs`](cli.md#logs): `-n`, `-f`, `-t`, `--since` and `--until`, and `--no-log-prefix`, which
leaves out the names.

- **`-f` after `logs` means to follow.** Write the one that names the file before it: `ceedocker compose -f FILE logs -f`.
- **`-f` also follows containers that are made or started later**, within a second or two: those of a new service, those that `up` makes anew, and those that are started again, of which it shows only what is new. What a container wrote in a run that began and ended within that time is shown afterwards. It ends when all have ended, unless a restart policy starts one of them again. As in Docker Compose, it also ends when the only container is stopped to be started again by hand.

## What differs from Docker Compose

- **`restart` leaves out services with a profile** unless you name them or give `--profile`.
- **`down -v` keeps volumes that have a `name`.**

## Health checks

The [daemon](configuration.md#health-checks) runs a service's health check while the service runs. What the file does not say, such as
`test`, comes from the image.

After `up` starts a service, it also tries the check itself until that succeeds:

- **If another service needs it**, with `condition: service_healthy`, for `start_period` plus `retries` times `interval`. As in Docker, these are 0, 3 and 30 seconds if the file does not say.
- **Otherwise**, if the file has a `test`, for 7.5 seconds, only to tell you whether it is healthy.

A try that takes longer than `timeout`, by default 30 seconds, has failed. `up` does not wait for `interval` between tries: it tries every half
second at first, and later at least every 3 seconds, so that the next service can start soon.

If the service does not become healthy, or has no health check at all, `up` warns and **starts the others all the same**, where Docker would stop.

## Variables

`$NAME` and `${NAME}` in a value are filled in. The value comes from your shell, else from a file named `.env` beside the Compose
file.

| Written as | Is |
|---|---|
| `${NAME}`, `$NAME` | The value. If it is not set, nothing, with a warning. |
| `${NAME:-default}` | `default` if it is not set or empty |
| `${NAME:?message}` | An error with `message` if it is not set or empty |
| `${NAME:+other}` | `other` if it is set and not empty, else nothing |
| `$$` | A dollar sign |

Without the `:`, an empty value counts as set. **Write `$$` for variables that the container's own shell should read**, as in
`command: sh -c 'echo $$HOME'`. Files named in `env_file` are taken as they are.

## Networks

`up` makes the networks that the services need, and `down` removes them. Services without `networks` join `<project>_default`.

```yaml
services:
  api:
    image: myapi
    networks: [back, shared]
  db:
    image: mydb
    networks:
      back:
        aliases: [database]      # another name for `db`, on this network only

networks:
  back:                # made as <project>_back
  shared:
    external: true     # must exist: ceedocker network create shared
```

`name` gives a network a name of its own. `down` keeps such a network, as other projects may use it. Other settings, such as `internal` and
`ipam`, have no effect.

Services find each other if they have a network in common. **The first network in a service's list** is the one that its published ports
and its connections to the internet use.

## Volumes

A volume in the file belongs to the project: `data` is made as `<project>_data`. To share a volume, or to use one you have, give its name:

```yaml
volumes:
  data:                # made as <project>_data
  models:
    name: models       # made if it is not there; the same for all projects
  backup:
    external: true     # must exist: ceedocker volume create backup
```

Other settings, such as `driver_opts`, have no effect. `down` keeps volumes, but for [`down -v`](#removing-volumes); `ceedocker volume rm` removes one, once no container has it.
An empty volume [gets the files of the image](configuration.md#volumes-with-a-name).

A service whose image names folders for data gets [volumes for these](configuration.md#volumes-without-a-name) too, as for
`- /folder`, except on `apple-container`. `up` keeps them, but after `down` the next `up` makes new ones: name a volume for data that matters.

### Ports in the long form

```yaml
services:
  web:
    image: nginx
    ports:
      - target: 80
        published: "8080"
        host_ip: 127.0.0.1
        protocol: tcp
```

`target` is the port in the container and `published` the one on your machine. Only `target` is needed: without
`published` a [free port](cli.md#free-ports) is chosen. `published` must be one port: with a range the port is not published. `mode`, `name`
and `app_protocol` change nothing.

### Volumes in the long form

```yaml
services:
  db:
    image: postgres:17
    volumes:
      - type: volume
        source: data
        target: /var/lib/postgresql/data
      - type: bind
        source: ./init
        target: /docker-entrypoint-initdb.d
        read_only: true
      - type: tmpfs
        target: /tmp
        tmpfs:
          size: 64m
```

- **`bind`:** a `source` such as `init` is a folder of the project too, not a volume. Other than in the short form, it must exist, unless you set `create_host_path: true` under `bind`.
- **`volume`:** without a `source` it is a [volume without a name](configuration.md#volumes-without-a-name). `nocopy: true` under `volume` leaves an empty one empty.
- **`tmpfs`:** `size`, and `mode`, which is octal only if it begins with 0, as in `0700`.

`up` says which other settings, such as `propagation` or `subpath`, have no effect. If the type is missing or another one, or something else is wrong, it says so and starts nothing.

### Volumes from earlier versions

Earlier versions used the volume `data` itself, for all projects. **After the update, a project starts with an empty
`<project>_data`.** Your data is still in `data`, and `up` warns as long as that volume exists. Either:

- **Go on using it:** set `name: data` for the volume in the file.
- **Copy it:** with the project down, and `shop` as its name:

  ```sh
  ceedocker compose down
  docker --context ceedocker run --rm -v data:/from:ro -v shop_data:/to alpine cp -a /from/. /to/
  ```

  When all projects that used `data` have their copy, `ceedocker volume rm data` ends the warning.

## Secrets and configs

Both take a `file`, which may start with `~/`, or a variable of your shell with `environment`:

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

### Secrets for a build

List them under `build` for a `RUN --mount=type=secret` in the Dockerfile:

```yaml
services:
  app:
    build:
      context: .
      secrets:
        - npm_token
        - source: npm_settings
          target: npmrc

secrets:
  npm_token:
    environment: NPM_TOKEN
  npm_settings:
    file: ~/.npmrc
```

The `id` in the Dockerfile is the secret's name, or its `target`:

```dockerfile
RUN --mount=type=secret,id=npm_token,env=NPM_TOKEN --mount=type=secret,id=npmrc,target=/root/.npmrc npm ci
```

The secrets are not part of the image, unless the command writes them there. `uid`, `gid` and `mode` have no effect here: set them in
the Dockerfile. A secret that is not defined, or whose file or variable does not exist, stops the build.
