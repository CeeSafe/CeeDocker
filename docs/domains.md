# Local domains

CeeDocker can give each running container an address such as `http://web.ceedocker.local:8080`, so that you need no
published port for each one.

## Start

```sh
ceedocker domains start      # HTTP on 127.0.0.1:8080
ceedocker domains routes     # the addresses, and where each one goes
```

A container named `web` is `web.ceedocker.local`. For a Compose service, that is `<project>-<service>.ceedocker.local`.

Your machine does not know these names by itself. Without any setup, give the name along:

```sh
curl -H 'Host: web.ceedocker.local' http://127.0.0.1:8080/
```

For a browser, add the names you use to `/etc/hosts`:

```text
127.0.0.1  web.ceedocker.local
```

## Choose the name and port

Requests go to the container port in the label `ceedocker.port`, else to its first published port, else to port 80. Labels
change both:

```sh
ceedocker run -d --name api \
  -l ceedocker.domain=shop.ceedocker.local \
  -l ceedocker.port=3000 \
  myapp
```

The container keeps its own name as an address too.

## HTTPS

```sh
ceedocker domains ca init          # makes a certificate authority on this machine, and a certificate
ceedocker domains start-https      # HTTPS on 127.0.0.1:8443
```

To try it without changing what your system trusts:

```sh
curl --cacert ~/.ceedocker/certs/ca.crt \
  --resolve web.ceedocker.local:8443:127.0.0.1 \
  https://web.ceedocker.local:8443/
```

For browsers to accept the certificate, your system has to trust the authority. `ceedocker domains ca trust-hint` prints the
command for macOS. Its key is in `~/.ceedocker/certs/ca.key`: **whoever has that file can make certificates your system
trusts**, so do not share it.

## Commands

| Command | What it does |
|---|---|
| `domains routes [--json]` | Lists the addresses |
| `domains start\|stop\|status [--port 8080]` | HTTP, in the background |
| `domains start-https\|stop-https\|status-https [--port 8443]` | HTTPS, in the background |
| `domains serve`, `domains serve-https` | The same, in the foreground |
| `domains ca init\|status\|trust-hint` | The certificates |
| `domains dns-hint` | Shows Apple `container`'s own way to set up the names, which needs `sudo` |

Both listen on `127.0.0.1` only.

## What passes

Everything a client and a container send each other, both ways at the same time: uploads of any size, answers that come bit by
bit, and WebSockets. Each connection carries one request, and is closed after the answer, unless the request upgrades it.
