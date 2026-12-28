<!--CEESAFE START-->

# Using CeeSafe

This package is written in CeeSafe, a memory-safe systems programming language with modern syntax that
`ceesafec` compiles ahead of time to C. Ownership and borrowing are checked at compile time; there is no garbage
collector. CeeSafe is new: code that looks right from C#, TypeScript or Rust often is not CeeSafe. Check every edit with the
compiler, and read the guide for agents: https://ceesafe.github.io/CeeSafe/guide/for-agents (the whole guide and
specification for a model's context: https://ceesafe.github.io/CeeSafe/llms-full.txt).

## The package

- `ceesafe.toml` names the package, its kind (`executable` or `library`) and its dependencies; `ceesafe.lock` pins them.
- The sources are the `.cee` files under `src/`. A program starts at `fn main()`.
- `ceesafec build` writes to `out/`, which is not committed.

## Commands

Run them in the package's directory; without file arguments they use the package.

| Command | What it does |
|---|---|
| `ceesafec check` | parse, type-check and borrow-check; the fastest way to find errors |
| `ceesafec fix` | apply the fixes the compiler is sure of, then check again |
| `ceesafec explain N0249` | what a diagnostic code means |
| `ceesafec run --interp` | run the program in the interpreter |
| `ceesafec build` | compile through C to `out/<name>` |
| `ceesafec fmt` | format in the one canonical style; `ceesafec fmt --check` lists files that would change |
| `ceesafec fetch` | resolve the dependencies and write `ceesafe.lock` |

Add `--diagnostics-format=json` to `check`, `build`, `run` or `fix` for one JSON document with every diagnostic, its
position and its fixes.

## The MCP server

If you have the `ceesafe` MCP server (`ceesafec mcp`), use its tools: `ceesafe_check` after every edit (in a package,
with `{"package": "."}`, which sees the dependencies; `files` beside it checks text you have not saved), `ceesafe_fix` for the
fixes it offers, `ceesafe_explain` for a code, `ceesafe_spec_search` and `ceesafe_spec_section` for the rules, `ceesafe_run` to
run code in a sandbox. The specification is embedded in `ceesafec`, so its answers match the compiler.

## Before you finish

- [ ] `ceesafec check` reports no errors (run `ceesafec fix` first).
- [ ] `ceesafec fmt --check` lists no file.
- [ ] The program does what was asked: `ceesafec run --interp`, or `ceesafec build` and run it.

## Common mistakes

- `~x`, `& | ^` and shifts take unsigned integers only; `!` is for `bool`. There are no type aliases, and
  `==` on a struct needs `@derive(Equal)`. A tuple is a function's result, `-> (A, B)` and `return (a, b);`, or is
  matched, `match (a, b) { (x, y) => … }`; take it apart, `let (q, r) = f()?;`. It has no fields and no `==`; values
  kept together are a struct.
- An optional's fallback is `o ?? value`, or a block that leaves, `o ?? { return Err(e); }`; `o.isSome()` and
  `o.isNull()` test it, and `o == Some(3)` compares. `let _ = f();` discards a value.
- Indexes are `usize`. `0..4` is a `usize` range when the body indexes with its variable, else `i32`; `0..values.length` is `usize`.
- `if` and `match` expressions take expressions, `let s = if (x < 0) -1 else 1;`, or blocks that end with their value
  without `;`; a statement's block has no value.
- A variable that changes is `var`; a `let` cannot be assigned. A `borrow mut` argument is written `mut x`.
- A call that allocates (`v.push(x)`, `String.from(t)`, `Box.create(v)`) returns a `Result`: end it with `!` or `?`,
  or put `out-of-memory = "panic"` in `[package]` so that the package's own calls stop the program on failure.
- `as` converts only without loss; `truncate<u8>(x)` wraps; `checkedTruncate<i64>(n)` (an optional) and
  `saturatingTruncate<u8>(n)` check or clamp, for integers and floats.
- `for (part in text.split(","))` loops over any value with `fn next(borrow mut this) -> T?`.
- A multi-line string is a raw `"""` literal: the closing `"""` line's indentation is removed, and there are no escapes.
- A function that always exits returns `never`: `fn die(m: StringView) -> never { …; Process.exit(1); }`.
- An `async move` child (`s.spawn`, `set.spawn`, `Async.timeout`/`race`/`all`) owns its captures and may move them.
- A view of a temporary, `make().view()`, lasts until the end of its statement: to keep it, bind the value to a local.
- `Console.writeLine($"x = {x}, hex {n:08x}")` shows values, checked; a hole names a value or field (`{p.name}`), so a
  computed one goes into a local first. `"x = {x}"` without `$` prints `{x}` (warning N0400). `String.format($"…")?`
  and `s.format(…)` build text; `format` also takes values for `{}` holes.
- A function or closure in a field is called as `c.step(n)`; a struct that borrows a closure has a region parameter.
- A `StringView` inside an enum or struct needs a region parameter; for fixed messages, use an enum of reasons.
- A method cannot have the name of a field.
- Look a name up before deciding it does not exist: MCP `ceesafe_api` (`TextWriter.decimal`, `Process.argument`), or
  the guide's built-in types page and the lib/core and lib/std API pages. A "did you mean" in an error names the real one.
- A lookup that may find nothing is an optional (`Process.argument(i)`, `StringView.fromUtf8(b)`): `Some`/`null`.
- Some keywords read like names (`type`, `move`, `in`, `static`, `yield`); async code uses `AsyncConsole`, not `Console`.

<!--CEESAFE END-->

# CeeDocker project rules

CeeDocker is a container manager: a CLI, a Docker Engine API socket daemon, a Compose runner, domain proxies and a CeeUI
desktop app over three runtime backends. docs/development.md has the architecture and the source layout, and docs/limitations.md the known
limitations: read them first. Keep README.md and docs/ current with what you change.

- **Compiler.** The version is pinned: `ceesafec` in `ceesafe.toml` and `CEESAFEC_VERSION` (with its SHA-256 sums) in
  `.github/workflows/ci.yml`. Change them together.
- **Dependencies** are sibling checkouts (`../CeeUI`, `../ceetls`, `../sqlite`, `../../CeeSafeLibs/json`).
  A new one also needs a checkout step in `ci.yml`. The packages of CeeSafe.Web come from Git at one revision, which must be the one that
  `../ceetls/web` names: two sources of one package do not go together.
- **Pure CeeSafe**, no `unsafe`, no C files. New CeeSafe gaps or bugs go in CEESAFE_FINDINGS.md.
- **Backends.** Shared code (Compose, daemon, Docker API, proxies, desktop) goes through `ActiveBackend`
  (`src/backends.cee`). It covers Apple `container` and `linux-native` only; CeeVM is dispatched separately in `cli.cee`.
- **Metadata** goes in `~/.ceedocker/meta.db` through `src/meta.cee`. The CLI, daemon and desktop app write it at the
  same time, so do not add read-and-rewrite files for shared state. A schema change needs a new `user_version` step.
- **PID files** are written after the socket is bound, and only `terminatePidFile` signals the process in one.

## Tests

- `ceesafec test` runs `tests/`. They write under `out/`.
- `tools/smoke-test.sh` runs the whole program on macOS against the real Apple `container` engine. It makes and removes
  its own containers, images, networks and volumes, all named `smoke-*` or `ceedocker-smoke-*`.
- To try the daemon by hand, set `HOME` to a temporary directory, and `CEEDOCKER_CONTAINER_BIN` to a stub before
  `engine stop`, which stops the machine's Apple `container` engine.
