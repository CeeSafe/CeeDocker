#!/bin/sh
# End-to-end non-destructive smoke test for CeeDocker on macOS (Apple container 0.5.0).
# Tests: CLI CRUD, Docker Engine API socket (filters, platform, rename, logs, exec -i,
# stderr, top, stats, events, cp, POST /build), built-in compose (depends_on, variables, networks, env_file,
# mem_limit, relative bind mount, restart), HTTP/HTTPS proxies (verified with --cacert),
# and headless UI screenshot rendering. Cleans up all temporary resources on exit.
set -eu

HERE=$(cd "$(dirname "$0")/.." && pwd)
BIN=${CEEDOCKER_BIN:-"$HERE/out/ceedocker"}
TAG="smoke-$$"
SOCK="/tmp/ceedocker-smoke-$TAG.sock"
TMP="/tmp/ceedocker-smoke-$TAG"
NET="smoke-net-$TAG"
VOL="smoke-vol-$TAG"
# The Compose project, by the name of its folder: its containers, network and volume are named after it.
PROJECT="$TAG-comp"
C_CLI="smoke-cli-$TAG"
C_OLD="smoke-old-$TAG"
C_NEW="smoke-new-$TAG"
C_FG="smoke-fg-$TAG"
C_HEALTH="smoke-health-$TAG"
C_VOLUME="smoke-volume-$TAG"
IMG_BUILD="ceedocker-smoke-build:$TAG"
IMG_SECRET="ceedocker-smoke-secret:$TAG"
IMG_HEALTH="ceedocker-smoke-health:$TAG"
IMG_VOLUME="ceedocker-smoke-volume:$TAG"
IMG_TAG_CLI="ceedocker-smoke-tag:$TAG"
IMG_TAG_API="ceedocker-smoke-api:$TAG"
IMG_LOADED_API="ceedocker-smoke-loaded:$TAG"
HTTP_PORT=${SMOKE_HTTP_PORT:-18088}
HTTPS_PORT=${SMOKE_HTTPS_PORT:-18448}

DPID=""
PPID_HTTP=""
PPID_HTTPS=""

cleanup() {
    set +e
    [ -n "$DPID" ] && kill "$DPID" 2>/dev/null
    [ -n "$PPID_HTTP" ] && kill "$PPID_HTTP" 2>/dev/null
    [ -n "$PPID_HTTPS" ] && kill "$PPID_HTTPS" 2>/dev/null
    wait "$DPID" "$PPID_HTTP" "$PPID_HTTPS" 2>/dev/null
    "$BIN" stop "$C_CLI" "$C_NEW" "$C_OLD" >/dev/null 2>&1
    "$BIN" rm -f "$C_CLI" "$C_NEW" "$C_OLD" >/dev/null 2>&1
    "$BIN" rm -f "$C_OLD-end" >/dev/null 2>&1
    "$BIN" rm -f "$C_FG" >/dev/null 2>&1
    "$BIN" rm -f "$C_HEALTH" >/dev/null 2>&1
    "$BIN" rm -f -v "$C_VOLUME" >/dev/null 2>&1
    "$BIN" compose -f "$TMP/$PROJECT/compose.yml" down >/dev/null 2>&1
    "$BIN" volume rm "${PROJECT}_kept" >/dev/null 2>&1
    "$BIN" volume rm "$VOL" >/dev/null 2>&1
    "$BIN" network rm "$NET" >/dev/null 2>&1
    "$BIN" network rm "$NET-b" >/dev/null 2>&1
    "$BIN" network rm "$NET-old" >/dev/null 2>&1
    "$BIN" rmi "$IMG_BUILD" >/dev/null 2>&1
    "$BIN" rmi "$IMG_SECRET" >/dev/null 2>&1
    "$BIN" rmi "$IMG_HEALTH" >/dev/null 2>&1
    "$BIN" rmi "$IMG_VOLUME" >/dev/null 2>&1
    "$BIN" rmi "$IMG_TAG_CLI" >/dev/null 2>&1
    "$BIN" rmi "$IMG_TAG_API" >/dev/null 2>&1
    "$BIN" rmi "$IMG_LOADED_API" >/dev/null 2>&1
    rm -f "$SOCK"
    rm -rf "$TMP"
}
trap cleanup EXIT

fail() {
    echo "FAIL: $1" >&2
    exit 1
}

pass() {
    echo "  [OK] $1"
}

mkdir -p "$TMP/ctx" "$TMP/$PROJECT/data" "$TMP/ui"

echo "==> 1. Doctor, OCI spec, linux-native guard & CeeVM backend"
"$BIN" doctor --json >/dev/null || fail "doctor --json"
"$BIN" oci-spec --name smoke-oci --cpus 2 --memory 256m -e FOO=bar docker.io/library/alpine:latest /bin/sh -c "echo ok" | python3 -c 'import json,sys; c=json.load(sys.stdin); assert c["ociVersion"]=="1.0.2"; assert c["linux"]["resources"]["memory"]["limit"]==268435456; assert c["linux"]["resources"]["cpu"]=={"quota":200000,"period":100000}' || fail "oci-spec rootful"
"$BIN" oci-spec --rootless --no-net busybox:latest | python3 -c 'import json,sys; c=json.load(sys.stdin); ns=[n["type"] for n in c["linux"]["namespaces"]]; assert "user" in ns and "network" not in ns; assert "uidMappings" in c["linux"]' || fail "oci-spec rootless"
CEEDOCKER_BACKEND=linux-native "$BIN" doctor --json 2>/dev/null | python3 -c 'import json,sys; d=json.load(sys.stdin); assert d["backend"]=="linux-native"' || fail "linux-native doctor --json"
if ! command -v crun >/dev/null 2>&1 && ! command -v runc >/dev/null 2>&1; then
    CEEDOCKER_BACKEND=linux-native "$BIN" ps >/dev/null 2>&1 && fail "linux-native ps should report missing crun/runc"
fi
CEEDOCKER_BACKEND=ceevm "$BIN" engine status >/dev/null || fail "ceevm backend engine status"
"$BIN" machine list >/dev/null || fail "ceedocker machine list"
pass "doctor, OCI spec, linux-native guard & CeeVM backend"

echo "==> 2. CLI CRUD (network, volume, run, ps, logs, exec, stop, rm)"
"$BIN" network create "$NET" >/dev/null
"$BIN" volume create "$VOL" >/dev/null
"$BIN" run -d --name "$C_CLI" --network "$NET" -e GREETING=hello-smoke docker.io/library/ubuntu:latest /bin/sh -c "echo \$GREETING; sleep 45" >/dev/null
sleep 1
"$BIN" ps | grep -q "$(echo "$C_CLI" | cut -c1-12)" || fail "cli ps missing $C_CLI"
"$BIN" logs "$C_CLI" | grep -q "hello-smoke" || fail "cli logs mismatch"
"$BIN" exec "$C_CLI" /bin/sh -c "echo EXEC_CLI_OK:\$GREETING" | grep -q "EXEC_CLI_OK:hello-smoke" || fail "cli exec mismatch"
case "${CEEDOCKER_BACKEND:-}" in
shared-vm|linux-native)
    "$BIN" network create "$NET-b" >/dev/null
    "$BIN" network connect "$NET-b" "$C_CLI" || fail "cli network connect"
    "$BIN" exec "$C_CLI" ls /sys/class/net | grep -q eth1 || fail "a connected network has an interface"
    "$BIN" network disconnect "$NET" "$C_CLI" || fail "cli network disconnect"
    "$BIN" exec "$C_CLI" ls /sys/class/net | grep -q eth0 && fail "a network that was left has no interface"
    "$BIN" exec "$C_CLI" cat /proc/net/route | grep -q '^eth1[[:space:]]*00000000' || fail "the next network gets the default route"
    ;;
*)
    "$BIN" network connect "$NET" "$C_CLI" 2>&1 | grep -q "keeps the networks it was made with" || fail "network connect says that it cannot"
    ;;
esac
"$BIN" stop "$C_CLI" >/dev/null
"$BIN" rm -f "$C_CLI" >/dev/null
"$BIN" network rm "$NET-b" >/dev/null 2>&1 || true
"$BIN" volume rm "$VOL" >/dev/null
"$BIN" network rm "$NET" >/dev/null
"$BIN" tag docker.io/library/ubuntu:latest "$IMG_TAG_CLI" >/dev/null || fail "cli tag"
"$BIN" images | grep -q "$IMG_TAG_CLI" || fail "cli images missing tagged image"
"$BIN" save -o "$TMP/cli-img.tar" "$IMG_TAG_CLI" || fail "cli save"
[ -s "$TMP/cli-img.tar" ] || fail "cli save produced empty tar"
"$BIN" rmi "$IMG_TAG_CLI" >/dev/null || fail "cli rmi tagged image"
# The Linux engine's archives do not carry the image's name.
if [ "${CEEDOCKER_BACKEND:-}" = "shared-vm" ]; then set -- -t "$IMG_TAG_CLI"; else set --; fi
"$BIN" load -i "$TMP/cli-img.tar" "$@" >/dev/null || fail "cli load"
"$BIN" images | grep -q "$IMG_TAG_CLI" || fail "cli images missing loaded image"
"$BIN" rmi "$IMG_TAG_CLI" >/dev/null || fail "cli rmi loaded image"
pass "CLI CRUD lifecycle (including tag/save/load)"

echo "==> 3. Docker Engine API socket"
"$BIN" daemon --socket "$SOCK" >/dev/null 2>&1 &
DPID=$!
for _ in $(seq 1 30); do [ -S "$SOCK" ] && break; sleep 0.1; done
[ -S "$SOCK" ] || fail "daemon socket did not bind"
sleep 0.2

docker -H "unix://$SOCK" version >/dev/null || fail "docker version"
docker -H "unix://$SOCK" info >/dev/null || fail "docker info"
docker -H "unix://$SOCK" create --name "$C_OLD" --platform linux/arm64 --label "com.docker.compose.project=$TAG" docker.io/library/ubuntu:latest /bin/sh -c "echo DK_LOG_OK; sleep 600" >/dev/null
docker -H "unix://$SOCK" ps -a --filter "label=com.docker.compose.project=$TAG" | grep -q "$C_OLD" || fail "label filter positive"
docker -H "unix://$SOCK" ps -a --filter "label=com.docker.compose.project=no-such-project" | grep -q "$C_OLD" && fail "label filter negative"
docker -H "unix://$SOCK" ps -a --filter ancestor=ubuntu | grep -q "$C_OLD" || fail "ancestor filter by name"
docker -H "unix://$SOCK" ps -a --filter "ancestor=$(docker -H "unix://$SOCK" image inspect -f '{{.Id}}' ubuntu)" | grep -q "$C_OLD" || fail "ancestor filter by ID"
docker -H "unix://$SOCK" image inspect "$(docker -H "unix://$SOCK" image inspect -f '{{.Id}}' ubuntu | cut -c8-17)" >/dev/null || fail "inspect by the beginning of an ID"
# Only what has a label of this test: there may be others that do not run.
docker -H "unix://$SOCK" network create --label "smoke=$TAG" "$NET-old" >/dev/null || fail "network create"
docker -H "unix://$SOCK" network ls | grep -q "$NET-old" || fail "network ls"
docker -H "unix://$SOCK" run --name "$C_OLD-end" --label "smoke=$TAG" --network "$NET-old" docker.io/library/ubuntu:latest true || fail "run for prune"
docker -H "unix://$SOCK" network prune -f --filter "label=smoke=$TAG" | grep -q "$NET-old" && fail "network prune of a network in use"
docker -H "unix://$SOCK" container prune -f --filter "label=smoke=$TAG" >/dev/null || fail "container prune"
docker -H "unix://$SOCK" ps -a --no-trunc | grep -q "$C_OLD-end" && fail "container prune leaves the container"
docker -H "unix://$SOCK" ps -a --no-trunc | grep -q "$C_OLD" || fail "container prune takes one without the label"
docker -H "unix://$SOCK" network prune -f --filter "label=smoke=$TAG" --filter until=24h | grep -q "$NET-old" && fail "network prune of a new network"
docker -H "unix://$SOCK" network prune -f --filter "label=smoke=$TAG" | grep -q "$NET-old" || fail "network prune"
docker -H "unix://$SOCK" ps -a --no-trunc --filter "name=$C_OLD" --format '{{.Command}} {{.Status}}' | grep -Eq '^".+" (Up .*(second|minute|hour)|Exited|Created)' || fail "command and status in ps"
docker -H "unix://$SOCK" system df --format '{{.Type}} {{.TotalCount}} {{.Size}}' | grep -q "^Images [1-9][0-9]* [0-9.]*[kMG]B" || fail "system df"
docker -H "unix://$SOCK" image inspect -f '{{.Created}}' docker.io/library/ubuntu:latest | grep -q "^20" || echo "    (this ubuntu image has no date)"
docker -H "unix://$SOCK" ps -a --filter ancestor=nosuch | grep -q "$C_OLD" && fail "ancestor filter negative"
docker -H "unix://$SOCK" rename "$C_OLD" "$C_NEW" >/dev/null
docker -H "unix://$SOCK" inspect --format '{{.Name}}' "$C_NEW" | grep -q "/$C_NEW" || fail "rename inspect"
docker -H "unix://$SOCK" start "$C_NEW" >/dev/null
sleep 1
docker -H "unix://$SOCK" logs "$C_NEW" | grep -q "DK_LOG_OK" || fail "docker logs multiplexed"
echo "STDIN_SMOKE_OK" | docker -H "unix://$SOCK" exec -i "$C_NEW" cat | grep -q "STDIN_SMOKE_OK" || fail "docker exec -i stdin"
docker -H "unix://$SOCK" exec "$C_NEW" /bin/sh -c "echo STDERR_SMOKE_OK >&2" 2>&1 | grep -q "STDERR_SMOKE_OK" || fail "docker exec stderr"
EXEC_RC=0; docker -H "unix://$SOCK" exec "$C_NEW" /bin/sh -c "exit 7" >/dev/null 2>&1 || EXEC_RC=$?
[ "$EXEC_RC" = 7 ] || fail "docker exec exit code: got $EXEC_RC, want 7"
EXEC_RC=0; docker -H "unix://$SOCK" exec "$C_NEW" /no/such/command >/dev/null 2>&1 || EXEC_RC=$?
[ "$EXEC_RC" = 127 ] || fail "docker exec of a missing command: got $EXEC_RC, want 127"
SECONDS=0
docker -H "unix://$SOCK" exec -d "$C_NEW" /bin/sh -c "echo DETACHED >/tmp/detached; exec sleep 20" || fail "docker exec -d"
[ "$SECONDS" -lt 10 ] || fail "docker exec -d waited for its command"
docker -H "unix://$SOCK" exec "$C_NEW" cat /tmp/detached | grep -q DETACHED || fail "docker exec -d did not run its command"
docker -H "unix://$SOCK" exec -d "$C_NEW" /no/such/command >/dev/null 2>&1 && fail "docker exec -d of a missing command"
docker -H "unix://$SOCK" top "$C_NEW" | grep -q "sleep 600" || fail "docker top"
docker -H "unix://$SOCK" stats --no-stream "$C_NEW" >/dev/null || fail "docker stats"
# Without a time, events go on until the client leaves, and tell only what is new.
docker -H "unix://$SOCK" events >"$TMP/events" 2>&1 &
EVENTS=$!
sleep 1
docker -H "unix://$SOCK" run -d --name "$C_FG" docker.io/library/ubuntu:latest sleep 30 >/dev/null
for _ in 1 2 3 4 5 6 7 8 9 10; do
    grep -q "container start.*$C_FG" "$TMP/events" && break
    sleep 0.5
done
kill "$EVENTS" 2>/dev/null || fail "docker events ended by itself"
wait "$EVENTS" 2>/dev/null || true
grep -q "container start.*$C_FG" "$TMP/events" || fail "docker events"
grep -q "$C_NEW" "$TMP/events" && fail "docker events told of a container that ran already"
docker -H "unix://$SOCK" rm -f "$C_FG" >/dev/null
NOW_TS=$(date +%s)
UNTIL_TS=$((NOW_TS + 2))
curl -sf --max-time 5 --unix-socket "$SOCK" "http://localhost/events?until=$UNTIL_TS" | grep -q "$C_NEW" || fail "GET /events streaming ?until="

echo "CP_SMOKE_OK" > "$TMP/in.txt"
docker -H "unix://$SOCK" cp "$TMP/in.txt" "$C_NEW:/tmp/smoke.txt" >/dev/null
docker -H "unix://$SOCK" cp "$C_NEW:/tmp/smoke.txt" "$TMP/out.txt" >/dev/null
grep -q "CP_SMOKE_OK" "$TMP/out.txt" || fail "docker cp roundtrip"

cat > "$TMP/ctx/Dockerfile" <<'DF'
ARG RELEASE=none
FROM --platform=$BUILDPLATFORM docker.io/library/ubuntu:$RELEASE AS base
ARG WORD
ARG TARGETARCH
RUN test "$TARGETARCH" = "$(dpkg --print-architecture)"
SHELL ["/bin/bash", "-c"]
RUN [[ $0 == /bin/bash && -n $TARGETARCH ]]
RUN ["touch", "/exec form"]
RUN test -e "/exec form"
EXPOSE 80
STOPSIGNAL SIGINT
ENV FIRST="a b" \
    # comments do not end it
    SAID=$WORD
FROM base AS wanted
COPY --chown=33:33 a*.txt folder /copied/
RUN test "$(stat -c %u /copied/a1.txt /copied/inner.txt | tr '\n' ' ')" = "33 33 "
COPY . /all/
RUN test -f /all/folder/inner.txt && test ! -e /all/folder/secret.txt
RUN --mount=type=cache,target=/smoke-cache,id=ceedocker-smoke echo kept > /smoke-cache/file
RUN --mount=target=/ctx --mount=type=cache,target=/c,id=ceedocker-smoke --mount=type=secret,id=none \
    test -f /ctx/a1.txt && test ! -e /ctx/folder/secret.txt && grep -q kept /c/file && ! touch /ctx/new
RUN test ! -e /ctx && test ! -e /smoke-cache
COPY <<EOT <<'RAW' /texts/
said $SAID
EOT
said $SAID
RAW
RUN <<EOT
set -e
grep -qx "said OK" /texts/EOT
grep -qx 'said $SAID' /texts/RAW
echo ran > /texts/ran
EOT
RUN grep -q ran /texts/ran
CMD ["/bin/sh", "-c", "echo BUILT_API_$SAID"]
FROM wanted
RUN exit 3
DF
mkdir -p "$TMP/ctx/folder"
touch "$TMP/ctx/a1.txt" "$TMP/ctx/a2.txt" "$TMP/ctx/folder/inner.txt" "$TMP/ctx/folder/secret.txt"
echo '**/secret*' > "$TMP/ctx/.dockerignore"
tar -cf "$TMP/ctx.tar" -C "$TMP/ctx" .dockerignore Dockerfile a1.txt a2.txt folder
curl -sf --max-time 90 --unix-socket "$SOCK" -X POST -H "Content-Type: application/x-tar" \
    --data-binary "@$TMP/ctx.tar" \
    "http://localhost/build?t=$IMG_BUILD&dockerfile=Dockerfile&target=wanted&buildargs=%7B%22RELEASE%22%3A%22latest%22%2C%22WORD%22%3A%22OK%22%7D" |
    grep -q "Successfully built" || fail "POST /build"
docker -H "unix://$SOCK" run --rm "$IMG_BUILD" | grep -q "BUILT_API_OK" || fail "POST /build with target and buildargs"
docker -H "unix://$SOCK" rmi "$IMG_BUILD" >/dev/null 2>&1 || true

curl -sf --max-time 30 --unix-socket "$SOCK" -X POST \
    "http://localhost/images/docker.io%2Flibrary%2Fubuntu%3Alatest/tag?repo=ceedocker-smoke-api&tag=$TAG" >/dev/null || fail "POST /images/{name}/tag"
docker -H "unix://$SOCK" images | grep -q "$IMG_TAG_API" || fail "API tagged image missing"
curl -sf --max-time 60 --unix-socket "$SOCK" \
    "http://localhost/images/ceedocker-smoke-api%3A$TAG/get" -o "$TMP/api-img.tar" || fail "GET /images/{name}/get"
[ -s "$TMP/api-img.tar" ] || fail "GET /images/{name}/get produced empty tar"
docker -H "unix://$SOCK" save -o "$TMP/api-saved.tar" "$IMG_TAG_API" || fail "docker save"
[ -s "$TMP/api-saved.tar" ] || fail "docker save produced an empty file"
for path in images/tag images/push exec/start; do
    curl -s --max-time 10 --unix-socket "$SOCK" -X POST "http://localhost/$path" >/dev/null || fail "POST /$path without a name"
done
docker -H "unix://$SOCK" rmi "$IMG_TAG_API" >/dev/null || fail "API rmi tagged image"
curl -sf --max-time 60 --unix-socket "$SOCK" -X POST -H "Content-Type: application/x-tar" \
    --data-binary "@$TMP/api-img.tar" \
    "http://localhost/images/load?t=$IMG_LOADED_API" | grep -q "Loaded image" || fail "POST /images/load"
docker -H "unix://$SOCK" images | grep -q "$IMG_LOADED_API" || fail "API loaded image missing"
docker -H "unix://$SOCK" rmi "$IMG_LOADED_API" >/dev/null 2>&1 || true
docker -H "unix://$SOCK" rmi "$IMG_TAG_API" >/dev/null 2>&1 || true

docker -H "unix://$SOCK" stop "$C_NEW" >/dev/null

# Foreground runs: output, stdin and the exit code come through, and --rm removes the container.
RC=0
docker -H "unix://$SOCK" run --rm --name "$C_FG" docker.io/library/ubuntu:latest \
    /bin/sh -c "echo FG_OUT; echo FG_ERR >&2; exit 7" >"$TMP/fg.out" 2>"$TMP/fg.err" || RC=$?
[ "$RC" -eq 7 ] || fail "docker run exit code: $RC, not 7"
grep -q "FG_OUT" "$TMP/fg.out" || fail "docker run stdout"
grep -q "FG_ERR" "$TMP/fg.err" || fail "docker run stderr"
docker -H "unix://$SOCK" ps -a | grep -q "$C_FG" && fail "docker run --rm left its container"
if [ "${CEEDOCKER_BACKEND:-}" = shared-vm ]; then
    # Apple's runtime does not tell how a detached container ended.
    ID=$(docker -H "unix://$SOCK" run -d --name "$C_FG" docker.io/library/ubuntu:latest /bin/sh -c "exit 7")
    SHORT=$(echo "$ID" | cut -c1-12)
    [ "$(docker -H "unix://$SOCK" inspect -f '{{.Id}} {{.Name}}' "$SHORT")" = "$ID /$C_FG" ] || fail "docker inspect with a short ID"
    "$BIN" ps -a | grep "^$SHORT " | grep -q " $C_FG\$" || fail "ps shows the ID and the name"
    RC=$(docker -H "unix://$SOCK" wait "$C_FG")
    [ "$RC" = 7 ] || fail "docker wait: $RC, not 7"
    docker -H "unix://$SOCK" ps -a | grep "$C_FG" | grep -q "Exited (7)" || fail "docker ps -a exit code"
    docker -H "unix://$SOCK" rm "$SHORT" >/dev/null || fail "docker rm with a short ID"
    SMOKE_VALUE=passed "$BIN" run -d --name "$C_FG" -e SMOKE_VALUE docker.io/library/ubuntu:latest sleep 30 >/dev/null
    [ "$("$BIN" exec "$C_FG" printenv SMOKE_VALUE)" = passed ] || fail "run -e NAME takes the caller's value"
    "$BIN" rm -f "$C_FG" >/dev/null
fi
echo "FG_STDIN_OK" | docker -H "unix://$SOCK" run --rm -i --name "$C_FG" docker.io/library/ubuntu:latest cat |
    grep -q "FG_STDIN_OK" || fail "docker run -i stdin"
docker -H "unix://$SOCK" rm -f "$C_NEW" >/dev/null

# The daemon runs the health check of an image, with what `docker run` changes.
mkdir -p "$TMP/health"
cat > "$TMP/health/Dockerfile" <<'DOCKERFILE'
FROM docker.io/library/ubuntu:latest
HEALTHCHECK --interval=1s --retries=2 CMD echo HEALTH_OUT; test -e /tmp/well
CMD ["sleep", "120"]
DOCKERFILE
"$BIN" build -t "$IMG_HEALTH" "$TMP/health" >"$TMP/health/build.log" 2>&1 || fail "build with HEALTHCHECK: $(tail -5 "$TMP/health/build.log")"
health() { docker -H "unix://$SOCK" inspect -f '{{.State.Health.Status}}' "$1" 2>/dev/null || true; }
becomes() {
    for _ in $(seq 40); do
        [ "$(health "$1")" = "$2" ] && return
        sleep 0.5
    done
    fail "health of $1: $(health "$1"), not $2"
}
docker -H "unix://$SOCK" run -d --name "$C_HEALTH" "$IMG_HEALTH" >/dev/null || fail "run an image with HEALTHCHECK"
[ "$(health "$C_HEALTH")" = starting ] || fail "health after the start"
becomes "$C_HEALTH" unhealthy
docker -H "unix://$SOCK" inspect "$C_HEALTH" | grep -q "HEALTH_OUT" || fail "docker inspect shows what a health check wrote"
"$BIN" exec "$C_HEALTH" touch /tmp/well
becomes "$C_HEALTH" healthy
docker -H "unix://$SOCK" ps --filter health=healthy | grep "$C_HEALTH" | grep -q "(healthy)" || fail "docker ps shows health"
# It shows the first 12 characters of a name.
"$BIN" ps | grep "smoke-health" | grep -q "(healthy)" || fail "ps shows health"
docker -H "unix://$SOCK" rm -f "$C_HEALTH" >/dev/null
docker -H "unix://$SOCK" run -d --name "$C_HEALTH" --health-cmd "false" --health-retries 1 "$IMG_HEALTH" >/dev/null
becomes "$C_HEALTH" unhealthy
docker -H "unix://$SOCK" rm -f "$C_HEALTH" >/dev/null
"$BIN" run -d --name "$C_HEALTH" --health-cmd="test 1 = 1" --health-interval=1s "$IMG_HEALTH" >/dev/null || fail "run --health-cmd=COMMAND"
becomes "$C_HEALTH" healthy
docker -H "unix://$SOCK" rm -f "$C_HEALTH" >/dev/null
docker -H "unix://$SOCK" run -d --name "$C_HEALTH" --no-healthcheck "$IMG_HEALTH" >/dev/null
docker -H "unix://$SOCK" inspect "$C_HEALTH" | grep -q '"Health"' && fail "docker run --no-healthcheck"
docker -H "unix://$SOCK" rm -f "$C_HEALTH" >/dev/null
# What a container may do, on every engine.
SAID=$(docker -H "unix://$SOCK" run --rm --name "$C_HEALTH" --read-only --cap-drop ALL --tmpfs /t --add-host known:1.2.3.4 docker.io/library/ubuntu:latest sh -c 'touch /x; touch /t/x && echo TMPFS; grep CapEff /proc/self/status; grep known /etc/hosts' 2>&1)
for part in "Read-only file system" TMPFS 0000000000000000 1.2.3.4; do
    echo "$SAID" | grep -q "$part" || fail "--read-only, --cap-drop, --tmpfs and --add-host: $SAID"
done
pass "Docker Engine API socket (health checks, rights, filters, platform, rename, logs, exec -i, stderr, top, stats, events, cp, POST /build, image tag/get/load)"

echo "==> 4. Built-in compose (depends_on, variables, networks, env_file, mem_limit, bind mount, secrets, configs, restart, build.secrets)"
echo "MOUNT_SMOKE_OK" > "$TMP/$PROJECT/data/m.txt"
printf "SECRET_SMOKE_OK" > "$TMP/$PROJECT/db_pass.txt"
printf "CONFIG_SMOKE_OK" > "$TMP/$PROJECT/app.conf"
cat > "$TMP/$PROJECT/app.env" <<'ENV'
SMOKE_ENV=from-env-file
ENV
echo 'SMOKE_TAG=latest' > "$TMP/$PROJECT/.env"
cat > "$TMP/$PROJECT/compose.yml" <<'YAML'
services:
  app:
    image: docker.io/library/ubuntu:${SMOKE_TAG}
    networks: [inner, outer]
    depends_on:
      db:
        condition: service_healthy
    env_file: app.env
    mem_limit: 2g
    hostname: smoke-app
    stop_signal: SIGTERM
    volumes:
      - ./data:/mntdata
      - kept:/kept
    secrets:
      - db_pass
    configs:
      - source: app_cfg
        target: /etc/smoke-app/app.conf
    command: "/bin/sh -c 'getent hosts db; getent hosts database; echo $$SMOKE_ENV; cat /mntdata/m.txt; cat /run/secrets/db_pass; echo; cat /run/configs/app.conf; echo; cat /etc/smoke-app/app.conf; echo; sleep 30'"
  db:
      networks:
          outer:
              aliases: [database]
      command: >
          /bin/sh -c 'echo ${SMOKE_WORD:-DB_OK};
          sleep 600'
      image: docker.io/library/ubuntu:latest
      healthcheck:
          test: "test -e /tmp/tried || { touch /tmp/tried; sleep 20; }"
          interval: 1s
          timeout: 1s
networks:
  inner:
  outer:
volumes:
  kept:
secrets:
  db_pass:
    file: ./db_pass.txt
configs:
  app_cfg:
    file: ./app.conf
YAML
CUP=$("$BIN" compose -f "$TMP/$PROJECT/compose.yml" up -d 2>"$TMP/$PROJECT/up.err") || fail "compose up: $(cat "$TMP/$PROJECT/up.err")"
grep -q "warning: app: not supported, so without effect: .*stop_signal$" "$TMP/$PROJECT/up.err" ||
    fail "compose names settings without effect: $(cat "$TMP/$PROJECT/up.err")"
echo "$CUP" | grep -q "Service $PROJECT-db healthy" || fail "compose ends a health check at its timeout, and tries again"
if ! grep -q "hostname (on apple-container)" "$TMP/$PROJECT/up.err"; then
    "$BIN" exec $PROJECT-app cat /proc/sys/kernel/hostname | grep -q "^smoke-app$" || fail "compose hostname"
    "$BIN" exec $PROJECT-app getent hosts smoke-app >/dev/null || fail "a container finds its own hostname"
fi
echo "$CUP" | grep -q "$PROJECT-app.ceedocker.local" || fail "compose up prints the address"
"$BIN" networks | grep -q "${PROJECT}_inner" || fail "compose makes the file's networks"
"$BIN" volumes | grep -q "${PROJECT}_kept" || fail "compose makes the project's volumes"
"$BIN" compose -p "$PROJECT-other" -f "$TMP/$PROJECT/compose.yml" ps | grep -q "$PROJECT-app" && fail "compose -p is another project"
"$BIN" compose -p "$PROJECT" -f "$TMP/$PROJECT/compose.yml" ps | grep -q "$PROJECT-app" || fail "compose -p"
for _ in 1 2 3 4 5 6 7 8 9 10; do
    sleep 1
    CLOGS=$("$BIN" compose -f "$TMP/$PROJECT/compose.yml" logs)
    # The last line that app writes.
    [ "$(echo "$CLOGS" | grep -c CONFIG_SMOKE_OK)" -ge 2 ] && break
done
echo "$CLOGS" | grep -q "from-env-file" || fail "compose env_file"
echo "$CLOGS" | grep -q "MOUNT_SMOKE_OK" || fail "compose relative bind mount"
echo "$CLOGS" | grep -q "SECRET_SMOKE_OK" || fail "compose secret mount"
echo "$CLOGS" | grep -q "CONFIG_SMOKE_OK" || fail "compose config mount"
"$BIN" exec "$( "$BIN" compose -f "$TMP/$PROJECT/compose.yml" ps | awk '/app/{print $1; exit}' )" cat /etc/smoke-app/app.conf | grep -q "CONFIG_SMOKE_OK" || fail "compose config absolute target path"
echo "$CLOGS" | grep -q "DB_OK" || fail "compose depends_on db"
echo "$CLOGS" | grep -q "^app  | [0-9][0-9.]* .*$PROJECT-db .*database" || fail "compose services find each other by name and alias"
DLOGS=$("$BIN" compose -f "$TMP/$PROJECT/compose.yml" logs --no-log-prefix -n 1 db)
echo "$DLOGS" | grep -q "^DB_OK$" || fail "compose logs of one service: $DLOGS"
"$BIN" compose -f "$TMP/$PROJECT/compose.yml" stop nosuch 2>/dev/null && fail "compose stop of no service"
"$BIN" compose -f "$TMP/$PROJECT/compose.yml" stop --nosuch 2>/dev/null && fail "compose stop with an unknown option"
"$BIN" compose -f "$TMP/$PROJECT/compose.yml" stop app >/dev/null || fail "compose stop of one service"
"$BIN" compose -f "$TMP/$PROJECT/compose.yml" ps app | grep -q " running " && fail "compose stops the service"
"$BIN" compose -f "$TMP/$PROJECT/compose.yml" ps db | grep -q "$PROJECT-app" && fail "compose ps of one service"
"$BIN" exec $PROJECT-db sh -c 'echo STAYS >/mark'
"$BIN" compose -f "$TMP/$PROJECT/compose.yml" restart db >/dev/null || fail "compose restart"
"$BIN" compose -f "$TMP/$PROJECT/compose.yml" up >/dev/null 2>&1 || fail "compose up again"
"$BIN" exec $PROJECT-db cat /mark | grep -q STAYS || fail "compose restart and up leave an unchanged container"
SMOKE_WORD=CHANGED "$BIN" compose -f "$TMP/$PROJECT/compose.yml" up >/dev/null 2>&1 || fail "compose up with a change"
"$BIN" compose -f "$TMP/$PROJECT/compose.yml" logs db | grep -q CHANGED || fail "compose up makes a changed service anew"
"$BIN" compose -f "$TMP/$PROJECT/compose.yml" down >/dev/null
"$BIN" networks | grep -q "${PROJECT}_inner" && fail "compose down removes the file's networks"
"$BIN" volume rm "${PROJECT}_kept" >/dev/null || fail "compose down keeps volumes"
mkdir -p "$TMP/secret"
printf "FILE_SECRET_OK" > "$TMP/secret/key.txt"
cat > "$TMP/secret/Dockerfile" <<'DOCKERFILE'
FROM docker.io/library/ubuntu:latest
RUN --mount=type=secret,id=key --mount=type=secret,id=token cat /run/secrets/key /run/secrets/token > /both
DOCKERFILE
cat > "$TMP/secret/compose.yml" <<YAML
services:
  app:
    image: $IMG_SECRET
    build:
      context: .
      secrets: [key, { source: smoke_token, target: token }]
secrets:
  key: { file: ./key.txt }
  smoke_token: { environment: SMOKE_TOKEN }
YAML
SMOKE_TOKEN=-ENV_SECRET_OK "$BIN" compose -f "$TMP/secret/compose.yml" build >"$TMP/secret/build.log" 2>&1 ||
    fail "compose build with secrets: $(tail -5 "$TMP/secret/build.log")"
docker -H "unix://$SOCK" run --rm "$IMG_SECRET" cat /both | grep -q "FILE_SECRET_OK-ENV_SECRET_OK" || fail "compose build.secrets"
SMOKE_TOKEN=-ENV_SECRET_OK "$BIN" compose -f "$TMP/secret/compose.yml" build --no-cache >"$TMP/secret/build.log" 2>&1 ||
    fail "compose build --no-cache: $(tail -5 "$TMP/secret/build.log")"
"$BIN" compose -f "$TMP/secret/compose.yml" build 2>&1 | grep -q "not set: SMOKE_TOKEN" || fail "compose build without a secret's variable"
# Not on apple-container, whose own builder refuses some of these.
if "$BIN" doctor --json | grep -Eq '"backend":"(shared-vm|linux-native)"'; then
    printf 'FROM docker.io/library/ubuntu:latest\nARG N\nRUN echo "SAME_TAG_$N" > /both\n' > "$TMP/secret/Dockerfile"
    SAME_TAG_PIDS=""
    for n in 1 2 3 4; do
        "$BIN" build --build-arg N=$n -t "$IMG_SECRET" "$TMP/secret" >"$TMP/secret/build$n.log" 2>&1 &
        SAME_TAG_PIDS="$SAME_TAG_PIDS $!"
    done
    for pid in $SAME_TAG_PIDS; do wait "$pid" || fail "builds of one tag at once: $(tail -n 3 "$TMP"/secret/build?.log)"; done
    docker -H "unix://$SOCK" run --rm "$IMG_SECRET" cat /both | grep -q "SAME_TAG_[1-4]" || fail "the image after builds of one tag at once"
    printf 'FROM docker.io/library/ubuntu:latest\nCOPY f /f\nRUN echo %s; cat /f >/g\n' "$TMP" >"$TMP/secret/Dockerfile.cache"
    # With a name of this run, as the layers of earlier runs are still there.
    echo "ONE $TMP" >"$TMP/secret/f"
    cached() { "$BIN" build "$@" -f "$TMP/secret/Dockerfile.cache" -t "$IMG_SECRET" "$TMP/secret" 2>&1 | grep -c "Using cache" || true; }
    cached >/dev/null
    [ "$(cached)" = 2 ] || fail "unchanged steps are reused"
    [ "$(cached --no-cache)" = 0 ] || fail "build --no-cache"
    echo "TWO $TMP" >"$TMP/secret/f"
    [ "$(cached)" = 0 ] || fail "a changed file runs its steps again"
    docker -H "unix://$SOCK" run --rm "$IMG_SECRET" cat /g | grep -q TWO || fail "the image after a changed file"
    "$BIN" builder prune -f | grep -q "Total reclaimed space" || fail "builder prune"
    [ "$(cached)" = 0 ] || fail "builder prune removes the steps"
    docker -H "unix://$SOCK" run --rm "$IMG_SECRET" cat /g | grep -q TWO || fail "the image after builder prune"
    # Images share their files, and each keeps those it needs.
    "$BIN" tag "$IMG_SECRET" "$IMG_TAG_CLI" >/dev/null || fail "tag an image that was built"
    "$BIN" rmi "$IMG_SECRET" >/dev/null || fail "rmi an image that has another tag"
    "$BIN" builder prune -f >/dev/null || fail "builder prune with images"
    docker -H "unix://$SOCK" run --rm "$IMG_TAG_CLI" cat /g | grep -q TWO || fail "a tag after its source is removed"
    "$BIN" rmi "$IMG_TAG_CLI" >/dev/null || fail "rmi the last tag of an image"
    # The volumes that an image asks for. `volume prune` is left out, as it would remove others than ours.
    mkdir -p "$TMP/volume"
    printf 'FROM docker.io/library/ubuntu:latest\nRUN mkdir /kept && echo FROM_IMAGE >/kept/f && chown 5:6 /kept\nVOLUME /kept\nCMD ["sleep","120"]\n' >"$TMP/volume/Dockerfile"
    "$BIN" build -t "$IMG_VOLUME" "$TMP/volume" >"$TMP/volume/build.log" 2>&1 || fail "build with VOLUME: $(tail -5 "$TMP/volume/build.log")"
    docker -H "unix://$SOCK" run -d --name "$C_VOLUME" "$IMG_VOLUME" >/dev/null || fail "run an image with VOLUME"
    OWN_VOL=$(docker -H "unix://$SOCK" inspect -f '{{(index .Mounts 0).Name}}' "$C_VOLUME")
    [ "$("$BIN" exec "$C_VOLUME" sh -c 'cat /kept/f; stat -c %u:%g /kept; grep -c " /kept " /proc/mounts' | tr '\n' ' ')" = "FROM_IMAGE 5:6 1 " ] || fail "a volume begins with the image's files"
    "$BIN" volume ls | grep -q "^$OWN_VOL$" || fail "a volume for VOLUME"
    "$BIN" exec "$C_VOLUME" sh -c 'echo MINE >/kept/g'
    "$BIN" stop "$C_VOLUME" >/dev/null && "$BIN" start "$C_VOLUME" >/dev/null
    "$BIN" exec "$C_VOLUME" cat /kept/g | grep -q MINE || fail "a container started again keeps its volume"
    docker -H "unix://$SOCK" rm -f -v "$C_VOLUME" >/dev/null
    # A volume without a source, and options without effect.
    SAID=$(docker -H "unix://$SOCK" run -d --name "$C_VOLUME" --privileged -v /etc/apt "$IMG_VOLUME" 2>&1 >/dev/null)
    [ "$SAID" = "WARNING: --privileged is not supported, so it has no effect" ] || fail "a warning for --privileged: $SAID"
    [ "$("$BIN" exec "$C_VOLUME" sh -c 'grep -c " /etc/apt " /proc/mounts; ls /etc/apt | grep -c sources' | head -2 | tr '\n' ' ')" != "0 0 " ] || fail "-v FOLDER"
    docker -H "unix://$SOCK" rm -f -v "$C_VOLUME" >/dev/null
    "$BIN" volume ls | grep -q "^$OWN_VOL$" && fail "docker rm -v leaves the volume"
    # A volume with a name gets the image's files while it is empty, and is not removed from a container.
    docker -H "unix://$SOCK" run -d --name "$C_VOLUME" -v "$C_VOLUME:/kept" "$IMG_VOLUME" >/dev/null || fail "run with a new volume"
    [ "$("$BIN" exec "$C_VOLUME" sh -c 'cat /kept/f; stat -c %u:%g /kept' | tr '\n' ' ')" = "FROM_IMAGE 5:6 " ] || fail "a named volume begins with the image's files"
    "$BIN" exec "$C_VOLUME" sh -c 'echo MINE >/kept/f'
    docker -H "unix://$SOCK" volume rm "$C_VOLUME" 2>&1 | grep -q "in use by $C_VOLUME" || fail "volume rm of a volume in use"
    docker -H "unix://$SOCK" rm -f "$C_VOLUME" >/dev/null
    docker -H "unix://$SOCK" run --rm -v "$C_VOLUME:/kept" "$IMG_VOLUME" cat /kept/f | grep -q MINE || fail "a volume with files stays as it is"
    docker -H "unix://$SOCK" volume rm "$C_VOLUME" >/dev/null || fail "volume rm"
    # A port is for one container that runs, and one that has ended does not keep it.
    docker -H "unix://$SOCK" run -d --name "$C_VOLUME" -p 127.0.0.1::80 docker.io/library/ubuntu:latest sleep 600 >/dev/null || fail "run with a port"
    PORT=$(docker -H "unix://$SOCK" port "$C_VOLUME" 80/tcp)
    docker -H "unix://$SOCK" run --name "$C_HEALTH" -p "$PORT:80" docker.io/library/ubuntu:latest true 2>&1 | grep -q "port is already allocated" ||
        fail "two containers on one port"
    docker -H "unix://$SOCK" stop -t 1 "$C_VOLUME" >/dev/null
    docker -H "unix://$SOCK" start "$C_HEALTH" >/dev/null || fail "the port of a container that has ended"
    docker -H "unix://$SOCK" rm -f "$C_VOLUME" "$C_HEALTH" >/dev/null
    # A UDP port, with an answer longer than one packet.
    docker -H "unix://$SOCK" run -d --name "$C_VOLUME" -p 127.0.0.1::53/udp docker.io/library/ubuntu:latest perl -MIO::Socket::INET -e \
        '$s = IO::Socket::INET->new(LocalPort => 53, Proto => "udp") or die; while (1) { $s->recv($d, 9); $s->send($d x 1000); }' \
        >/dev/null || fail "run with a UDP port"
    PORT=$(docker -H "unix://$SOCK" port "$C_VOLUME" 53/udp)
    [ "$(perl -MIO::Socket::INET -e '
        $s = IO::Socket::INET->new(PeerAddr => $ARGV[0], Proto => "udp") or die;
        for (1 .. 10) { $s->send("four"); eval { local $SIG{ALRM} = sub { die }; alarm 1; $s->recv($d, 9000); alarm 0; }; last if $d; sleep 1; }
        print length $d;' "$PORT")" = 4000 ] || fail "a published UDP port"
    docker -H "unix://$SOCK" rm -f "$C_VOLUME" >/dev/null
fi
pass "built-in compose, builds of one tag at once, and volumes of images"

echo "==> 5. HTTP & HTTPS local domain proxies"
"$BIN" domains serve --port "$HTTP_PORT" >/dev/null 2>&1 &
PPID_HTTP=$!
sleep 0.4
curl -sf --max-time 3 "http://127.0.0.1:$HTTP_PORT/" | grep -q "ceedocker.local" || fail "HTTP proxy directory"
CODE=$(curl -s --max-time 3 -H "Host: nope.ceedocker.local" -o /dev/null -w "%{http_code}" "http://127.0.0.1:$HTTP_PORT/")
[ "$CODE" = "404" ] || fail "HTTP proxy unknown host expected 404 got $CODE"

"$BIN" domains ca init >/dev/null
"$BIN" domains serve-https --port "$HTTPS_PORT" >/dev/null 2>&1 &
PPID_HTTPS=$!
sleep 0.5
curl -sf --max-time 5 --cacert "$HOME/.ceedocker/certs/ca.crt" \
    --resolve "ceedocker.local:$HTTPS_PORT:127.0.0.1" \
    "https://ceedocker.local:$HTTPS_PORT/" | grep -q "ceedocker.local" || fail "HTTPS proxy verified TLS"
pass "HTTP & HTTPS proxies (verified with --cacert, no -k)"

echo "==> 6. Headless UI screenshots"
for tab in containers compose images volumes networks machines k8s engine; do
    "$BIN" ui --tab "$tab" --screenshot "$TMP/ui/$tab.ppm" >/dev/null
    [ -s "$TMP/ui/$tab.ppm" ] || fail "empty screenshot for $tab"
done
pass "headless UI screenshots (all 8 tabs)"

echo "ALL SMOKE TESTS PASSED"
