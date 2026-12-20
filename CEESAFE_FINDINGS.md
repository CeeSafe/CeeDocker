# CeeSafe Findings & Gaps (from CeeDocker)

Concrete compiler, runtime, stdlib, and tooling observations recorded while building and testing **CeeDocker** (`ceesafec 0.95.115`, `CeeSafeLibs/json`, `ceetls`, `CeeUI`) across:

- **macOS `arm64`** (Apple Silicon, `apple/container 0.5.0`, Developer ID + Apple Notarization)
- **Linux `x86_64`** (bare-metal Debian 13 `trixie`, `6.12.122+deb13-amd64`, `crun 1.21` / `runc 1.3.6`)
- **Windows 11 — WSL2 `x86_64`** (Build `26200.9974`, `Ubuntu 26.04.1 LTS`, `6.6.87.2-microsoft-standard-WSL2`, `crun 1.21` / `runc 1.4.0`)
- **Windows 11 — Native `AMD64`** (Build `26200.9974`, MSVC `cl`)

All entries below were hit directly during this port.

---

## 1. Compiler Bugs

### 1.1 MSVC `rt.h`: `ceesafe_u32x4` / `ceesafe_u64x2` missing 16-byte alignment (Blocker on native Windows)

- **Observed on:** `ceesafec 0.95.115`, Windows 11 `AMD64`, MSVC `cl`.
- **Frontend status:** `ceesafec check` passes with **zero errors** across `CeeDocker`, `CeeSafeLibs/json`, `ceetls`, and `CeeUI`.
- **Backend failure:** `ceesafec build` fails while compiling the generated C:
  ```text
  main.c(24967): error C2338: static assertion failed: 'ceesafec layout: alignof([U32x4; 16])'
  ceesafec: the C compiler 'cl' failed (exit code 2)
  ```
- **Trigger:** `ceetls/src/crypto/chacha20.cee` uses `[U32x4; 16]`.
- **Root cause:** In generated `rt.h` (non-GCC/Clang `#else` branch, lines ~742–743):
  ```c
  typedef struct { uint32_t l[4]; } ceesafe_u32x4;
  typedef struct { uint64_t l[2]; } ceesafe_u64x2;
  ```
  Under MSVC `cl`, those structs have alignment `4` / `8` instead of `16`, while `ceesafec` emits:
  ```c
  _Static_assert(_Alignof(ceeA16_U32x4) == 16, "ceesafec layout: alignof([U32x4; 16])");
  ```
- **Suggested upstream fix:** Add `__declspec(align(16))` under `#elif defined(_MSC_VER)` for `ceesafe_u32x4` and `ceesafe_u64x2`.

---

## 2. Tooling Gaps

### 2.1 Source scanner parses macOS AppleDouble `._*.cee` files

- **Observed on:** `ceesafec 0.95.115` on Linux after extracting a macOS-created `tar` archive.
- **Symptom:** `ceesafec check` treats `src/._*.cee` (and dependency `._*.cee` files) as CeeSafe source files and fails with `error[N0001]: unexpected character U+0000` / `error[N0364]` across every dependency package.
- **Workaround:** Use `COPYFILE_DISABLE=1 tar ...` and/or `find ... -name '._*' -delete` after extraction.
- **Suggested improvement:** Ignore `._*` dot-underscore metadata files in `ceesafec`'s source directory discovery.

### 2.2 No way to keep generated C on failure without extra flags (minor)

- **Observed on:** Windows 11 MSVC failure — `ceesafec` deleted its temp directory (`AppData\Local\Temp\ceesafe-*\main.c`) after `cl` exited non-zero, so we had to locate the corresponding `rt.h` line in a sibling benchmark's emitted output.

---

## 3. Standard Library Gaps

| Gap | Impact / Workaround in CeeDocker |
|---|---|
| **No recursive directory creation (`mkdir -p`)** | `Directory.createWith` only creates a single directory level; failed when `HOME` was fresh (`~/.ceedocker/linux/images/...`). Implemented a prefix-walking `ensureDir` in `src/paths.cee`. |
| **No blocking `UnixStream`** | Only `AsyncUnixStream` is available. Synchronous Unix socket checks (`pingSocket` in `src/daemon.cee`) and `slirp4netns` `add_hostfwd` (`sendSlirpCommand` in `src/linux_net.cee`) have to spin up `Async.run(...)`. |
| **No `Process` env-override parameter** | `Process.capture` / `Process.runWith` cannot pass custom environment variables directly. CNI plugin calls in `src/linux_net.cee` invoke `env CNI_COMMAND=... <plugin>`. |
| **No file-handle stdio redirection in `ChildOptions`** | To capture detached `crun`/`runc` stdout/stderr straight into a regular file (`stdio.log`) without pipe EOF hangs, `src/linux_backend.cee` launches via `sh -c 'exec "$1" create ... </dev/null >>"$4" 2>&1'`. |
| **No `Process` identity / filesystem utilities** | Had to shell out for `id -u`/`id -g`, `which`, `cp -a`, `rm -rf`, `du -sb`/`du -sk`, `kill`, `mount`/`umount`, `tar`. |
| **No `StringView` `lastIndexOf` used/obvious** | Used byte loops where scanning from the end or splitting paths was needed. |
| **No recursive directory copy/delete/size** | Implemented small `copyDirContents`, `cleanupDir`, and `dirSizeBytes` helpers wrapping host tools. |

---

## 4. Language / Ergonomics Notes

| Behavior | Error / Detail | Workaround |
|---|---|---|
| **Methods inside `enum { ... }`** | `N0100`: `expected '}', found 'public'` when placing `public fn` after variants inside `enum ActiveBackend { ... }`. | Used `struct ActiveBackend { isLinux: bool; apple: ...; linux: ...; }` in `src/backends.cee`. |
| **Tuple indexing (`.0`, `.1`)** | `N0100`: `expected identifier, found integer literal`. | Destructure with `let (a, b) = fn();`. |
| **`mut` in pattern bindings** | `N0100`: `expected identifier, found 'mut', which is a reserved word`. | Bind immutable first: `Ok(opened) => { var f = opened; ... }`. |
| **No local shadowing** | `N0203`: `'netName' is already declared in this function; locals cannot be shadowed`. | Use distinct variable names. |
| **`Interpolation` has no `.view()`** | `N0200`: `'Interpolation' has no method named 'view'; it has 'of', 'into' and 'show'`. | Use `String.create(); s.add()...done()!` when building reusable strings. |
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
