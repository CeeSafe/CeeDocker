# CeeSafe Findings & Gaps (from CeeDocker)

Concrete compiler, runtime, stdlib, and tooling observations recorded while building and testing **CeeDocker** (`ceesafec 0.95.115`, `CeeSafeLibs/json`, `ceetls`, `CeeUI`) across:

- **macOS `arm64`** (Apple Silicon, `apple/container 0.5.0`, Developer ID + Apple Notarization)
- **Linux `x86_64`** (bare-metal Debian 13 `trixie`, `6.12.122+deb13-amd64`, `crun 1.21` / `runc 1.3.6`)
- **Windows 11 — WSL2 `x86_64`** (Build `26200.9974`, `Ubuntu 26.04.1 LTS`, `6.6.87.2-microsoft-standard-WSL2`, `crun 1.21` / `runc 1.4.0`)
- **Windows 11 — Native `AMD64`** (Build `26200.9974`, MSVC `cl`)

All entries below were hit directly during this port. On 2026-12-21 they were checked against `ceesafec 0.95.115`'s
source and with small test programs, and corrected where the check disagreed. Not rechecked: the Linux and WSL2 results,
`N0364` (§2.1), `N0241` and where a `TaskSet` child's locals are declared (§4), and the binary sizes and notary times (§5).

---

## 1. Compiler Bugs

### 1.1 MSVC `rt.h`: `ceesafe_u32x4` / `ceesafe_u64x2` missing 16-byte alignment (fixed in 0.95.116)

- **Status:** fixed in `ceesafec 0.95.116` (CeeSafe PR #37). CeeDocker `059fd6e` builds natively on Windows 11 `AMD64` with
  a pre-release compiler that has the fix, and `ceedocker.exe --help` runs; the UI, the daemon and the backends are untested there. CeeDocker
  has required at least that version since.
- **Observed on:** `ceesafec 0.95.115`, Windows 11 `AMD64`, MSVC `cl`.
- **Frontend status:** `ceesafec check` passes with **zero errors** across `CeeDocker`, `CeeSafeLibs/json`, `ceetls`, and `CeeUI`.
- **Backend failure:** `ceesafec build` fails while compiling the generated C:
  ```text
  main.c(24967): error C2338: static assertion failed: 'ceesafec layout: alignof([U32x4; 16])'
  ceesafec: the C compiler 'cl' failed (exit code 2)
  ```
- **Trigger:** `ceetls/src/crypto/chacha20.cee` uses `[U32x4; 16]`.
- **Root cause:** In generated `rt.h` (non-GCC/Clang `#else` branch, lines 753–754):
  ```c
  typedef struct { uint32_t l[4]; } ceesafe_u32x4;
  typedef struct { uint64_t l[2]; } ceesafe_u64x2;
  ```
  Under MSVC `cl`, those structs have alignment `4` / `8` instead of `16`, while `ceesafec` emits:
  ```c
  _Static_assert(_Alignof(ceeA16_U32x4) == 16, "ceesafec layout: alignof([U32x4; 16])");
  ```
- **Fix:** `_Alignas(16)` on the lanes of both structs, as ADR 0333 §2.3 specifies.

### 1.2 GCC 15.2 at `-O2`: a wait for a database lock gives up at once (fixed in 0.95.117)

- **Status:** fixed in `ceesafec 0.95.117` (CeeSafe issue #39, PR #40), which turns the faulty GCC pass off. CeeDocker has pinned
  a version with the fix since, and builds without a workaround.
- **Observed on:** `ceesafec 0.95.115`, Ubuntu 26.04 `x86_64` (GitHub's `ubuntu-latest`), `gcc 15.2.0-16ubuntu1`.
- **Symptom:** `Connection.openWaiting(path, 30000)` returns "database is locked" after its first try. A system call trace
  shows no sleep and no second try. `writersAtTheSameTimeLoseNothing` fails on every run.
- **Depends on the program:** the same code in a small package passes on the same machine, as did CeeDocker `457e296`.
- **C compiler settings** (one run each): fails with `-O2`; passes with `-O2 -fno-ipa-cp`, `-O2 -fno-inline`, `-O1`, `-O0`,
  `gcc-14` and `clang 21`. `-fno-strict-aliasing` does not help.
- **Cause:** a fault in GCC 15, not in the generated C. Its `-fipa-bit-cp` takes a signed `x.max(constant)` for a single value
  when every caller passes a constant, so `busyTimeout.max(0)` in `sqlite`'s `openWaiting` was 0.
- **Workaround before 0.95.117:** `ceesafec build --cflag -fno-ipa-cp`.

### 1.3 macOS: `embed` rarely fails with "it is not a regular file"

`ceesafec 0.95.127` refused a PNG that was there, unchanged and readable: `error[N0362]: cannot embed
'../assets/tray/running.png': it is not a regular file`. That happened twice in some 260 checks and builds, both times with
several compilers at work on a busy Mac. The same command worked right after.

The compiler asks for the open file's kind with a stat of `/dev/fd/N` (`descriptorKind` in `src/host/embedding.cee`), and
takes no answer for "not a regular file". The reason for the missing answer is not known. `fstat` on the descriptor would not
need the path.

**Workaround:** run it again. No wrong program comes of it, as the build stops. Since 0.95.131 the message gives the reason why
the kind could not be checked.

---

## 2. Tooling Gaps

### 2.1 Source scanner parses macOS AppleDouble `._*.cee` files (fixed in 0.95.135)

- **Observed on:** `ceesafec 0.95.115` on Linux after extracting a macOS-created `tar` archive.
- **Symptom:** `ceesafec check` treats `src/._*.cee` (and dependency `._*.cee` files) as CeeSafe source files and fails with `error[N0001]: unexpected character U+0000` / `error[N0364]` across every dependency package.
- **Workaround:** Use `COPYFILE_DISABLE=1 tar ...` and/or `find ... -name '._*' -delete` after extraction.
- **Suggested improvement:** Ignore `._*` dot-underscore metadata files in `ceesafec`'s source directory discovery.

### 2.2 The generated C is deleted when the C compiler fails (minor; since 0.95.135 a note names the workaround)

- **Observed on:** Windows 11 MSVC failure — `ceesafec` deleted its temp directory (`AppData\Local\Temp\ceesafe-*\main.c`) after `cl` exited non-zero, so we had to locate the corresponding `rt.h` line in a sibling benchmark's emitted output.
- **Workaround:** `ceesafec build --emit c -o <dir>` writes the same C, with `rt.h` and the runtime, without calling the C compiler.

---

## 3. Standard Library Gaps

| Gap | Impact / Workaround in CeeDocker |
|---|---|
| **No recursive directory creation (`mkdir -p`)** | `Directory.createWith` only creates a single directory level; failed when `HOME` was fresh (`~/.ceedocker/linux/images/...`). Implemented a prefix-walking `ensureDir` in `src/paths.cee`. |
| **No blocking `UnixStream`** | Only `AsyncUnixStream` is available. Synchronous Unix socket checks (`pingSocket` in `src/daemon.cee`) and `slirp4netns` `add_hostfwd` (`sendSlirpCommand` in `src/linux_net.cee`) have to spin up `Async.run(...)`. |
| **No file-handle stdio redirection in `ChildOptions`** | To capture detached `crun`/`runc` stdout/stderr straight into a regular file (`stdio.log`) without pipe EOF hangs, `src/linux_backend.cee` launches via `sh -c 'exec "$1" create ... </dev/null >>"$4" 2>&1'`. |
| **No `Process` identity / filesystem utilities** | No API for the current user's ID, a `PATH` lookup, or a signal to a process that is not one's own child (`ChildProcess` has `terminate` and `kill`). The user's ID now comes from `/proc/self/status` and the lookup from `File.status`, but the rest is shelled out: `id` elsewhere, `cp -a`, `rm -rf`, `du -sb`/`du -sk`, `kill`, `mount`/`umount`, `tar`. |
| **`PRAGMA synchronous` has no effect in the `sqlite` package** | It is stored and answered, but no commit looks at it: in WAL mode with `NORMAL`, SQLite does not wait for the disk at a commit, and the package does (about 2 ms each in WSL). `src/meta.cee` sets it all the same. |
| **No process groups for children** | `ChildProcess.terminate` reaches only the child, not what it started. A build that is stopped would leave its `crun` container or Apple's `container build` running: `src/build_files.cee` notes the container in the build's folder, and `runUntilStopped` in `src/apple_container.cee` passes the signal on. |
| **A child of a windowed program opens a console window on Windows** | `Process.spawn` and `capture` give `CreateProcessW` no `CREATE_NO_WINDOW`, and `ChildOptions` has nothing for it. `ceedocker tray` starts `wsl.exe`, so it is a console program that its shortcut starts with `conhost.exe --headless` (`src/tray.cee`). |
| **No Unix sockets and no named pipes on Windows** | `AsyncUnixListener` is `Unsupported` there (ADR 0298 §6 has it as a later step). `docker.exe` takes either, so without them the API goes over TLS on a local port (`src/tls_api.cee`). |
| **`Directory.createWith` is `Unsupported` on Windows** | Any mode is refused, also where the caller only wants the folder. `src/paths.cee` calls `Directory.create` there. |
| **A lock on a file can outlive the `File`** | Closing the file ends its locks only when no other process has it open, and a program that another thread is just starting has a copy until its `exec`. In a loop beside such starts, 4 to 14 % of `tryLock` calls right after the end of the other `File` gave `false` (macOS). `File` could unlock what it locked before it closes. Code here that is followed by a `tryLock` calls `unlock` itself (`LayerStore.close` in `src/build_cache.cee`). |
| **No recursive directory copy/delete/size** | Implemented small `copyDirContents`, `cleanupDir`, and `dirSizeBytes` helpers wrapping host tools. |

**Not gaps** (listed here before, but the library has them):

- **A child's environment:** `ChildOptions.setEnvironment(name, value)`, `removeEnvironment` and `clearEnvironment`, with
  `Process.runWith`, `Process.captureWith` (which also takes standard input) or `Process.spawn`. The CNI plugin calls in
  `src/linux_net.cee` can use `captureWith` in place of `env CNI_COMMAND=... <plugin>`.
- **`StringView.lastIndexOf(needle)`** returns `usize?`.

---

## 4. Language / Ergonomics Notes

| Behavior | Error / Detail | Workaround |
|---|---|---|
| **Methods inside `enum { ... }`** | `N0100`: `expected '}', found 'public'` when placing `public fn` after variants inside `enum ActiveBackend { ... }`. | An enum's methods come from an interface: `impl Backend for ActiveBackend { ... }`. `src/backends.cee` uses `struct ActiveBackend { isLinux: bool; apple: ...; linux: ...; }`. |
| **Tuple indexing (`.0`, `.1`)** | `N0100`: `expected identifier, found integer literal`. | Destructure with `let (a, b) = fn();`. |
| **`mut` in pattern bindings** | `N0100`: `expected identifier, found 'mut', which is a reserved word`. | Write `var`: `Ok(var opened) => { ... }`. |
| **No local shadowing** | `N0203`: `'netName' is already declared in this function; locals cannot be shadowed`. | Use distinct names. Blocks beside each other may use the same name; a nested one may not. |
| **`Interpolation` has no `.view()`** | `N0200`: `'Interpolation' has no method named 'view'; it has 'of', 'into' and 'show'`. | `String.format($"n={x}")!` gives a `String`; `s.add()...done()!` appends to one. |
| **`$"..."` holes only take bare names/fields** | Complex expressions like `e.message()` or `s.trim()` cannot sit directly inside `{...}`. | Bind to a local first. |
| **`Optional<T>.isNull()` (not `.isNone()`)** | `N0234` (helpfully lists all available methods). | Use `.isNull()` / `.isSome()`. |
| **`match` statement arms require `{ ... }`** | `N0100`: `expected '{'` for bare expression arm in statement position. | Wrap arm body in `{ ... }` or use `return match (...) { ... };`. |
| **`ChildOptions` field names** | Fields are `input`, `output`, `error` (not `stdin`, `stdout`, `stderr`). | Verified in `src/daemon.cee`. |
| **Effect separation in `async fn`** | `N0295`: blocking FS/Console/Thread calls disallowed directly in `async fn`. | Wrap blocking work in `await Async.blocking(...)`. |
| **`TaskSet.spawn` closure** | Requires `async move () => ...` moving locals declared inside the `async (set)` body. | Pattern used in `src/daemon.cee`. |
| **Borrow rule across `var` reuse in loops** | `N0240`/`N0241` when `cpArgs` borrows `srcGlob` and `srcGlob` is reassigned in the next step. | Extract a small helper function (`copyDirContents`). |
| **`let` vs `var` for `.pop()`** | `N0248`: `list.pop()` requires `var list`, not `let list`. | Declare mutable bindings explicitly. |

---

## 5. What Worked Exceptionally Well

- **True cross-platform portability (zero `unsafe` in CeeDocker):** The exact same `src/` tree compiled cleanly with `ceesafec 0.95.115` on macOS `arm64`, bare-metal Debian 13 `x86_64` (`2.5–2.6M` ELF), and Windows 11 WSL2 `Ubuntu 26.04.1 LTS` `x86_64` (`2.7M` ELF), including headless `CeeUI` software rendering on all three.
- **Pinpoint diagnostics:** Errors like `N0234`, `N0248`, `N0240`, and `N0203` clearly identified the root cause and fix (e.g., listing valid methods on `Optional<T>`).
- **Apple notarization compatibility:** `ceesafec`-built macOS binaries passed Developer ID signing (`--options runtime --timestamp`), Apple notary submission (`Accepted` in 24s), stapling, and Gatekeeper (`source=Notarized Developer ID`) on the first attempt.
- **Formatting consistency:** `ceesafec fmt` / `fmt --check` behaved identically across macOS and Linux CI-style checks.
- **Small, self-contained native binaries:** ~2.5–2.7 MB ELF on Linux with `CeeUI`, `ceetls_tls`, `json`, Docker API daemon, Compose runner, HTTP/HTTPS proxy, and three runtime backends linked in.
