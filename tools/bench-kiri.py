#!/usr/bin/env python3
"""Compare CeeDocker (Apple `container` or its shared VM) with Kiri on this Mac.

Both engines are driven by the same docker client over their own sockets, with the same image and the same
per-container limits. The engines take turns, and which goes first alternates, so background load falls on both.
Everything made is named cdbench-<pid>-* and removed at the end. CeeDocker's daemon runs on a socket and a HOME of
its own; Kiri must be running.

usage: tools/bench-kiri.py [--rounds N] [--json PATH] [--backend apple-container|shared-vm]
"""
import argparse
import json
import os
import re
import shutil
import socket
import statistics
import subprocess
import sys
import tempfile
import time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
IMAGE = "alpine:3.20"
LIMITS = ["--cpus", "2", "-m", "1g"]
KIRI_SOCK = os.path.expanduser("~/.kiri/run/docker.sock")
KIRI_DOCKER = "/Applications/Kiri.app/Contents/Resources/bin/docker"
PREFIX = f"cdbench-{os.getpid()}"
STREAM_MB = 256
IDLE = 4

# Each prints its own seconds, read from /proc/uptime (10 ms steps), so the docker client's time is not in it.
IN_CONTAINER = {
    "CPU: sha256 of 512 MB": "dd if=/dev/zero bs=1M count=512 2>/dev/null | sha256sum >/dev/null",
    "Disk: write 256 MB + fsync": "dd if=/dev/zero of=/root/t bs=1M count=256 conv=fsync 2>/dev/null",
    "Bind mount: 500 small files": (
        "mkdir /m/d; for i in $(seq 500); do echo x > /m/d/$i; done; cat /m/d/* >/dev/null; rm -r /m/d"
    ),
}


class Engine:
    def __init__(self, name, sock, docker, env, port):
        self.name, self.sock, self.docker_bin, self.env, self.port = name, sock, docker, env, port

    def docker(self, *args, check=True):
        p = subprocess.run([self.docker_bin, "-H", f"unix://{self.sock}", *args], env=self.env, text=True,
                           capture_output=True, timeout=120)
        if check and p.returncode != 0:
            raise RuntimeError(f"{self.name}: docker {' '.join(args)}: {p.stderr.strip()}")
        return p

    def timed(self, *args):
        t = time.perf_counter()
        self.docker(*args)
        return time.perf_counter() - t


def ping(sock):
    """Median seconds of 50 GET /_ping, a connection each, to the end of the reply ("OK")."""
    times = []
    for _ in range(50):
        t = time.perf_counter()
        with socket.socket(socket.AF_UNIX) as s:
            s.connect(sock)
            s.sendall(b"GET /_ping HTTP/1.1\r\nHost: x\r\nConnection: close\r\n\r\n")
            reply = b""
            while not reply.endswith(b"\r\n\r\nOK") and (part := s.recv(4096)):
                reply += part
            if b" 200 " not in reply:
                raise RuntimeError(f"{sock}: bad ping")
        times.append(time.perf_counter() - t)
    return statistics.median(times)


def stream(port):
    """MB/s from a published port, from the first byte on."""
    want, deadline = STREAM_MB << 20, time.time() + 20
    while time.time() < deadline:
        try:
            with socket.create_connection(("127.0.0.1", port), timeout=10) as s:
                # Apple container 0.5.0 forwards nothing until the client has sent something.
                s.sendall(b"x\n")
                got = len(s.recv(1 << 20))
                if got:
                    t = time.perf_counter()
                    while got < want:
                        n = len(s.recv(1 << 20))
                        if n == 0:
                            raise RuntimeError(f"port {port}: closed after {got} bytes")
                        got += n
                    return STREAM_MB / (time.perf_counter() - t)
        except (ConnectionError, socket.timeout):
            pass
        time.sleep(0.05)
    raise RuntimeError(f"port {port}: no data")


def vm_footprints():
    """MB of physical footprint of each virtual machine process, by PID."""
    pids = subprocess.run(["pgrep", "-f", "com.apple.Virtualization.VirtualMachine"], text=True,
                          capture_output=True).stdout.split()
    sizes = {}
    for pid in pids:
        out = subprocess.run(["footprint", "-p", pid], text=True, capture_output=True).stdout
        m = re.search(r"Footprint: ([\d.]+) (KB|MB|GB)", out)
        if m:
            sizes[pid] = float(m[1]) * {"KB": 1 / 1024, "MB": 1, "GB": 1024}[m[2]]
    return sizes


def is_kiri(pid):
    return "kiri" in subprocess.run(["lsof", "-p", pid], text=True, capture_output=True).stdout.lower()


def apple(*args):
    """Milliseconds of one command of Apple's own CLI: what CeeDocker's backend costs without CeeDocker."""
    t = time.perf_counter()
    subprocess.run(["container", *args], check=True, capture_output=True, timeout=120)
    return (time.perf_counter() - t) * 1000


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--rounds", type=int, default=4)
    parser.add_argument("--json", help="also write every sample here")
    parser.add_argument("--backend", choices=["apple-container", "shared-vm"], default="apple-container")
    opts = parser.parse_args()
    shared = opts.backend == "shared-vm"

    work = tempfile.mkdtemp(prefix="cdbench-", dir="/private/tmp")
    config = os.path.join(work, "docker-config")
    os.mkdir(config)
    env = {**os.environ, "DOCKER_CONFIG": config}
    cee_env = {**env, "HOME": work, "CEEDOCKER_BACKEND": opts.backend, "CEEDOCKER_SHARED_VM_NAME": f"{PREFIX}-vm"}
    cee_sock = os.path.join(work, "d.sock")
    log = open(os.path.join(work, "daemon.log"), "w")
    vms_before = vm_footprints() if shared else {}
    daemon = subprocess.Popen([os.path.join(ROOT, "out/ceedocker"), "daemon", "--socket", cee_sock], env=cee_env,
                              stdout=log, stderr=log)
    engines = [Engine("CeeDocker", cee_sock, KIRI_DOCKER, env, 18771), Engine("Kiri", KIRI_SOCK, KIRI_DOCKER, env, 18772)]
    samples = {}
    made, pulled, raws = [], [], []

    def record(what, unit, engine, value):
        name = engine if isinstance(engine, str) else engine.name
        samples.setdefault((what, unit), {}).setdefault(name, []).append(value)

    def start(e, name, *args):
        made.append((e, name))
        return e.timed("run", "-d", "--name", name, *LIMITS, *args)

    load = [os.getloadavg()[0]]
    try:
        for _ in range(3000 if shared else 50):  # the first shared VM builds its image
            if os.path.exists(cee_sock) or daemon.poll() is not None:
                break
            time.sleep(0.1)
        for e in engines:
            if e.docker("image", "inspect", IMAGE, check=False).returncode != 0:
                e.docker("pull", "-q", IMAGE)
                pulled.append(e)
            start(e, f"{PREFIX}-warm", IMAGE, "true")

        # The long-lived container each engine's inside measurements run in.
        for e in engines:
            mount = os.path.join(work, e.name)
            os.mkdir(mount)
            serve = f"while :; do dd if=/dev/zero bs=1M count={STREAM_MB} 2>/dev/null | nc -l -p 80; done"
            start(e, f"{PREFIX}-main", "-p", f"{e.port}:80", "-v", f"{mount}:/m", IMAGE, "sh", "-c", serve)

        for r in range(opts.rounds):
            for e in engines if r % 2 == 0 else engines[::-1]:
                main_c, name = f"{PREFIX}-main", f"{PREFIX}-r{r}"
                record("API: GET /_ping", "ms", e, ping(e.sock) * 1000)
                record("docker ps", "ms", e, e.timed("ps") * 1000)
                t = time.perf_counter()
                start(e, name, IMAGE, "sleep", "300")
                e.docker("exec", name, "true")
                record("Start a container, first exec done", "ms", e, (time.perf_counter() - t) * 1000)
                record("docker exec true", "ms", e, e.timed("exec", name, "true") * 1000)
                record("docker rm -f", "ms", e, e.timed("rm", "-f", name) * 1000)
                for what, script in IN_CONTAINER.items():
                    out = e.docker("exec", main_c, "sh", "-c",
                                   f"read a _ </proc/uptime; {script}; read b _ </proc/uptime; echo $a $b").stdout
                    a, b = map(float, out.split())
                    record(what, "s", e, b - a)
                record("Published port, container to host", "MB/s", e, stream(e.port))

            raw = f"{PREFIX}-raw{r}"
            raws.append(raw)
            record("docker ps", "ms", "Apple CLI", apple("list"))
            ms = apple("run", "-d", "--name", raw, *LIMITS, IMAGE, "sleep", "300") + apple("exec", raw, "true")
            record("Start a container, first exec done", "ms", "Apple CLI", ms)
            record("docker exec true", "ms", "Apple CLI", apple("exec", raw, "true"))
            record("docker rm -f", "ms", "Apple CLI", apple("rm", "-f", raw))

        # Memory: CeeDocker's idle containers are VMs of their own, so the new VMs are theirs; Kiri's share its one VM.
        for e in engines:
            before = vm_footprints()
            for i in range(IDLE):
                start(e, f"{PREFIX}-idle{i}", IMAGE, "sleep", "300")
            time.sleep(3)
            after = vm_footprints()
            if e.name == "Kiri":
                used = sum(mb for pid, mb in after.items() if is_kiri(pid))
            elif shared:
                used = sum(mb for pid, mb in after.items() if pid not in vms_before and not is_kiri(pid))
            else:
                used = sum(mb for pid, mb in after.items() if pid not in before)
            record(f"VM memory holding {IDLE} idle containers", "MB", e, used)
        load.append(os.getloadavg()[0])
    finally:
        for e, name in made:
            e.docker("rm", "-f", name, check=False)
        for raw in raws:
            subprocess.run(["container", "rm", "-f", raw], capture_output=True)
        for e in pulled:
            e.docker("rmi", IMAGE, check=False)
        daemon.terminate()
        daemon.wait()
        if shared:
            subprocess.run(["container", "rm", "-f", f"{PREFIX}-vm"], capture_output=True)
            subprocess.run(["container", "volume", "rm", f"{PREFIX}-vm-data"], capture_output=True)
        shutil.rmtree(work, ignore_errors=True)

    print(f"{opts.rounds} rounds; load average {' -> '.join(f'{x:.1f}' for x in load)}; median (min-max)\n")
    print(f"{'':44}{'CeeDocker':>20}{'Kiri':>20}{'Apple CLI alone':>20}")
    for (what, unit), by in samples.items():
        cells = []
        for name in ("CeeDocker", "Kiri", "Apple CLI"):
            v = by.get(name)
            if not v:
                cells.append("-")
                continue
            f = "{:.2f}" if statistics.median(v) < 10 else "{:.0f}"
            cells.append(f.format(statistics.median(v)) + (f" ({f.format(min(v))}-{f.format(max(v))})" if len(v) > 1 else ""))
        print(f"{what + ', ' + unit:44}{cells[0]:>20}{cells[1]:>20}{cells[2]:>20}")
    if opts.json:
        with open(opts.json, "w") as out:
            json.dump([{"what": w, "unit": u, "samples": by} for (w, u), by in samples.items()], out, indent=1)


if __name__ == "__main__":
    sys.exit(main())
