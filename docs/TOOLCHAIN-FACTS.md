# MoonBit 1.0 RC2 Toolchain Facts (Empirically Verified)

Verified: 2026-11-29 on `Linux aarch64` (`linux-aarch64`)
Lock file: [`toolchain.lock`](../toolchain.lock)
Canonical `ToolchainDigest`: `tc:sha256:5942a84206b71eaf4f9a15f7e7ff75298a04a16763437daae491d079696feff4` (SHA-256 of the raw lock bytes)
Q05 lock-set digest printed by `doctor` and `lock-digest`: `tc:sha256:fc6fd835a53d1880d21666063ac8a402d8fa895de262f15f929ac18b2f2b1343` (also covers the lock filename)
*(Digest before the v1.1.0 pins: `tc:sha256:317cbbb43e5d34ff9a3a35728850e40c24af27d70f6a39c184926ec4921bac47`. Previous digest before the 2026-12-11 R1 lock completion: `tc:sha256:ea963b821b50400d8baae74c56e76d0e992f46effd2a5faea9885e04ac8730b7`. Historical Wave-1 pre-solver digest prior to installing Z3 5.3.3, cvc5 1.4.2, Quint 0.35.0, Lean 4.35.0, and Veil 2.0: `tc:sha256:4c7b95c28c3b9dfe5e652470d93a2200485d2b70b56f278c61e6af34ea66fdeb`; pre-QG10 digest prior to removing the stale `platform.python` pin: `tc:sha256:87efd65580f2458f820b11e4438c47e16b0360236e11422cca2c0b9b32313a41`.)*

---

## 1. Installed Environment & Pinned Versions

Always export PATH so MoonBit, SMT solvers, Lean, and the pinned Node/Quint versions take precedence over system defaults (note: on hosts where `/usr/bin/node` differs from mise's Node `26.13.1`, ensure mise's Node bin directory precedes `/usr/bin`):

```bash
export PATH="$HOME/.moon/bin:$HOME/.local/bin:$HOME/.elan/bin:$PATH"
export LC_ALL=C TZ=UTC
```

Measured `moon version --all`:
- `moon`: `0.1.20261207 (454d7df 2026-12-07)` (`~/.moon/bin/moon`)
- `moonc`: `v1.0.0-rc2+ca74ebe6d (2026-12-04)` (`~/.moon/bin/moonc`)
- `moonrun`: `0.1.20261207 (454d7df 2026-12-07)` (`~/.moon/bin/moonrun`)
- `moonbitlang/core`: `1.0.0-rc2+ca74ebe6d` (`~/.moon/lib/core/moon.mod`)
- `moonbitlang/x`: `0.5.9` (registry SHA-256 checksum `410bc5f928d84944c11a2f9be22070d1785fb65e5b80917ba92b2e67c910ce86`, cached in `~/.moon/registry/cache`)
- Bundled binaries in `~/.moon/bin/`: `moon`, `moonc`, `moonc-prove`, `moon-ide`, `moon-lsp`, `mooninfo`, `moonfmt`, `moondoc`, `moonrun`, `moonx` (symlink -> `moon`), `mooncake`, `moon-wasm-opt`, `moon-cram`.

Pinned verification tools (`[verification]` in `toolchain.lock`):
- `why3`: `1.7.2` (bundled OCaml library in `~/.moon/lib/why3`)
- `solvers`: `z3 5.5.0`, `cvc5 1.5.0`, `bitwuzla 0.11.1` (pinned in `toolchain.lock`; vetted side-by-side under `~/.cache/selune-candidates/`, not installed over `~/.local/bin`)
- `lean`: `4.36.0` (`leanprover/lean4:v4.36.0`, commit `611c117bfaf7b7ae1cfcf246ce6fba31e8f509e9`, `~/.elan/bin/lean`)
- `veil`: `2.0` (`verse-lab/veil` commit `d618dab314bf67d96f78e1ef226e9b2eb45f9080`, managed by `quint veil install`)

Pinned vendor repositories fetched/verified via `scripts/fetch-vendor.sh` under `tools/vendor/`:
- `tools/vendor/tree-sitter-moonbit`: `dd8c9ebab659cf5cd039342704e42aca88b2b34a` (2026-11-18)
- `tools/vendor/parser`: `d7972eacc35bf9fa6eeaa0d0135096b17227270a` (2026-11-26)
- `tools/vendor/moonbit-agent-guide`: `7fc203dfb9d0926c1b7d36ff02527cfdf4c8e442` (2026-11-27)

Pinned host tools (`[platform]` in `toolchain.lock`):
- `quint`: `0.35.0` (includes `quint veil`, `--backend veil`, `--proofs`, `--symbolic`)
- `graphify`: `0.9.121`
- `tree-sitter`: `0.26.9`
- `sqlite3`: `3.54.0`
- `bwrap` (bubblewrap): `0.13.1`
- `clang`: `23.1.3`
- `node`: `26.13.1` (mise-managed; verify `node --version` matches before running JS/Quint/MCP checks because system `/usr/bin/node` may differ)
- Zero Python required (pure MoonBit 1.0 RC1 stack)

Pinned assurance tools (added 2026-12-11, lane R1):
- `cbmc`: `6.11.0` with per-arch binary SHA-256 in `toolchain.lock` (`[cbmc]`)
- `bitwuzla`: `0.11.1` with per-arch binary SHA-256 in `toolchain.lock` (`[bitwuzla]`); the CBMC recipe in `libs/crypto_jasmin/Makefile` selects it explicitly by path, version and SHA-256, never from PATH
- `jasmin` `2026.09.0`, `easycrypt` `2026.10`, `binsec` `0.11.3`, `drwatt` `0.3.0` (commit `852be898…`) in `toolchain.lock`; binary hashes marked `NEEDS-RUN` were not measured on this host
- `chromium`: Playwright `1.65.1`, Chromium `159.0.8154.6` (revision `@98a25920…`) in `toolchain.lock` (`[chromium]`), sourced from `bindings/wasm-signer/chromium-runtime-lock.json`
- CI actions are pinned by tag and commit in `toolchain.lock` (`[ci-actions]`: `actions_<name>_tag` plus `actions_<name>` commit) and by full commit SHA with a `# <tag>` comment in `.github/workflows`; `scripts/doctor.sh` compares both and fails on any mismatch, and only a tag-only workflow ref (whose commit cannot be compared offline) stays `warn` NEEDS-RUN
- Host arches for the gates are `linux-x86_64` and `linux-aarch64` (`[moonbit] arches`); `scripts/doctor.sh` fails when the host arch is not listed, when a gate tool has no lock entry, or when a pinned binary differs by version or SHA-256

---

## 2. CRITICAL: MoonBit 1.0 RC1 Manifest Syntax (`moon.mod`, `moon.pkg`, `moon.work`)

**BREAKING CHANGE vs older MoonBit docs**: `moon.mod.json` and `moon.pkg.json` are **NO LONGER ACCEPTED** by ordinary `moon` commands in MoonBit 1.0 RC1. Every module MUST use the new DSL files **`moon.mod`** and **`moon.pkg`**.

### 2.1 `moon.mod` Syntax

```moonbit
name = "hoskinson/agentic_<name>"
version = "0.1.0"
preferred_target = "wasm" // or "native" or "js"

import {
  "moonbitlang/x@0.5.9",
  "hoskinson/agentic_toolchain@0.1.0",
}
```

- `deps = { ... }` and inline `path = "..."` in `moon.mod` are **rejected** by the parser.
- `preferred_target` uses underscore (`preferred_target = "native"`), not hyphen.

### 2.2 Local Cross-Library Dependencies Without Build-Lock Contention (`moon.work`)

In MoonBit 1.0 RC1, local path dependencies are resolved via **`moon.work`**. To allow all 10 swarm workers to run `moon check` and `moon test` concurrently with ZERO `_build` lock contention:

1. **Do NOT create a shared `moon.work` in the repo root** while multiple workers build concurrently (otherwise `moon` builds into a shared root `_build`).
2. **Each consuming module `libs/<name>/` that depends on sibling modules puts its OWN `libs/<name>/moon.work`**:

```moonbit
// libs/<consumer>/moon.work
members = [
  ".",
  "../toolchain",
  "../identity",
]
```

And declares the dependency in `libs/<consumer>/moon.mod`:

```moonbit
name = "hoskinson/agentic_<consumer>"
version = "0.1.0"
import {
  "hoskinson/agentic_toolchain@0.1.0",
  "hoskinson/agentic_identity@0.1.0",
}
```

Verified behavior: running `moon check` / `moon test` inside `libs/<consumer>/` resolves sibling modules locally (ignoring `@0.1.0` registry lookup), writes `_build/` strictly inside `libs/<consumer>/_build/`, and never writes into sibling directories. (For an explicit override, pass `--target-dir <dir>`.)

Note: `moon ide gen-symbols` is module-only and returns `Error: gen-symbols only supports module` inside a `moon.work` workspace. All other `moon ide` commands work in both single modules and workspaces.

### 2.3 `moon.pkg` Syntax

```moonbit
import {
  "moonbitlang/x/crypto",
  "moonbitlang/core/encoding/utf8",
  "hoskinson/agentic_toolchain" @tc,
}

import {
  "moonbitlang/core/json",
} for "test"

import {
  "moonbitlang/core/debug",
} for "wbtest"

// For executable packages (replaces deprecated is-main):
// pkgtype(kind: "executable")

// For formal verification packages:
// proof_enabled = true

// For core/async (experimental package opt-in):
// options("allow-experimental-packages": true)

// For native C-FFI stubs:
// options(
//   "native-stub": [ "stub.c" ],
//   "link": { "native": { "cc-link-flags": "-L. -lmbcrypto" } },
// )
```

Conditional imports use `#cfg(target = "native")` above an `import { ... }` block.

### 2.4 Key MoonBit 1.0 RC1 Language & Style Facts

- Separate top-level declarations with `///|`.
- Trait declarations require `fn` inside traits, and implementations use `pub impl Trait for Type with fn method(...)`.
- In `.mbti` output, `Int` is rendered as `Int32` (32-bit signed integer).
- Infinite loops use `for ;; { ... }`, not `for { ... }`.
- Labeled enum/suberror fields use `label~ : Type`.
- Error propagation is implicit inside `raise` functions (no `!` or `?` suffixes).
- `async fn` implicitly raises errors; add `noraise`, `nocancel`, or `noraise + nocancel` to restrict effects. There is no `await` keyword.
- Use `#derive(Debug, Eq)` **before** type declarations (not trailing `} derive(...)`, which triggers deprecation warning 0027); use `debug_inspect(...)` and prelude `json_inspect(...)` (do not prefix `@json.inspect`).
- Use `Map([])` for empty maps (`{}` triggers ambiguous-braces warning 0082).
- On `StringView`, use `.trim()` (not `.trim_space()`) and `.to_owned()` (not `.to_string()`).
- Match `Json` constructors directly (`String(s)`, `Number(n, ..)`, `Object(o)`, `Array(a)`, `True`, `False`, `Null`); `.as_*()` helpers are deprecated.
- Blackbox tests (`*_test.mbt`) must qualify symbols from the module under test as `@<pkg_name>.symbol` (warning 0025).
- Standalone automation scripts use `.mbtx` run via `moonx script.mbtx [args...]` with optional `----` import header.

---

## 3. Verified Hashing & Crypto API (`moonbitlang/x@0.5.9` + UTF-8)

**CRITICAL UTF-8 RULE**: MoonBit `String` is UTF-16 internally. Always encode strings to UTF-8 via `moonbitlang/core/encoding/utf8` before hashing so SHA-256 digests match standard UTF-8 tools (`sha256sum`, Python `hashlib`, OpenSSL).

```moonbit
// moon.pkg:
// import {
//   "moonbitlang/core/encoding/utf8",
//   "moonbitlang/x/crypto",
// }

pub fn sha256_utf8_hex(input : String) -> String {
  let bytes = @utf8.encode(input)
  @crypto.bytes_to_hex_string(@crypto.sha256(bytes))
}

pub fn hmac_sha256_hex(key : Bytes, msg : Bytes) -> String {
  @crypto.bytes_to_hex_string(@crypto.hmac(@crypto.SHA256::new(), key[:], msg[:]))
}
```

Verified `moonbitlang/x/crypto` signatures (version `0.5.9`):
- `pub fn[Data : ByteSource] sha256(Data) -> FixedArray[Byte]` (`ByteSource` impls: `Bytes`, `BytesView`, `FixedArray[Byte]`)
- `pub fn[D : ByteSource] bytes_to_hex_string(D) -> String` (lowercase hex)
- `pub fn SHA256::new(...) -> SHA256`, `SHA256::update`, `SHA256::finalize` (streaming hasher; implements `CryptoHasher`)
- `pub fn[H : CryptoHasher] hmac(H, BytesView, BytesView) -> FixedArray[Byte]`
- Also available: `sha224`, `sha384`, `sha512`, `sha1`, `md5`, `sm3`, `aes_cbc_*`, `aes_ecb_*`, `ChaCha`.
- Verified SHA-256 test vectors pass on `moonc v1.0.0-rc1`: `sha256(b"") == e3b0c442...855`, `sha256(b"abc") == ba7816bf...5ad`.

---

## 4. Verified CLI & `moon ide` Output Formats (Machine-Readable JSON Support!)

Contrary to the pre-RC assumption in Architecture Sec 4/23, MoonBit 1.0 RC1 **ships `--json` / `--output-json`** on compiler diagnostics, test failures, and 5 of the 10 `moon ide` commands:

| Command | JSON Flag | Observed Output Schema |
|---|---|---|
| `moon check --output-json` | `--output-json` | NDJSON diagnostic lines: `{"$message_type":"diagnostic","level":"error"\|"warning","error_code":Int,"path":Str,"loc":"L:C-L:C","message":Str,"context":Str}` + summary line |
| `moon test --test-failure-json` | `--test-failure-json` | NDJSON failure lines: `{"package":Str,"filename":Str,"index":Str,"test_name":Str,"message":Str}` + `Total tests: N, passed: P, failed: F.` |
| `moon test --outline` | text | `   1. <pkg> <file>:<line> index=<idx> name="<name>"` |
| `moon info` | writes `.mbti` | Writes deterministic `pkg.generated.mbti` per package (`moon check` also generates `.mbti`) |
| `moon prove --output-json` | `--output-json` | JSON diagnostics when Why3 + solver present; explicit solver error when absent |
| `moon ide peek-def` | `--json` | `[{"path":Str,"range":"L:C-L:C"}]` |
| `moon ide find-references` | `--json` (+ `--include-definition`) | `[{"path":Str,"range":"L:C-L:C","is_test":Bool}]` or `null` when empty |
| `moon ide hover` | `--json` / `--output-json` (repeatable `--loc`) | Single: `{"range":"L:C-L:C","contents":[Str,...]}`; multi `--loc`: array of `{"loc":Str,"result":...\|"error":...}` |
| `moon ide workspace-symbols` | `--json` | `[{"name":Str,"kind":Str,"location":{"path":Str,"range":"L:C-L:C"}}]` |
| `moon ide codelens <file>` | always JSON (`--json` accepted) | `[{"command":{"arguments":[...],"command":Str,"title":Str},"range":"L:C-L:C"}]` |
| `moon ide gen-symbols` | JSONL file (module-only) | Writes `./symbols.jsonl`: `{"kind":[...],"path":Str,"pkg":Str,"tag":Str,"range":[L1,C1,L2,C2],"name_range":[...],"doc_range":[...]}` |
| `moon ide rename` | text only (`--apply` optional) | `*** Begin Patch` / `*** Update File: <path>` / `@@` unified-like diff / `*** End Patch` |
| `moon ide outline <path>` | text only | `<file>:` followed by `<line> \|<decl header>` and `   \|...` |
| `moon ide analyze [dir...]` | text only | `.mbti`-like package blocks with `// usage: N (M in test)` and `// (all) or (open) can be removed` |
| `moon ide doc [query...]` | text only | Package header + exported signatures and docstrings |

All `moon ide` commands also accept `--no-check` (skip re-running `moon check`) and `--target <backend>`.

---

## 5. Section 23 "Facts to Confirm" — Empirically Verified Answers

1. **How `moon` locks package dependencies**:
   - MoonBit 1.0 RC1 has **no separate lockfile** (`moon.lock` does not exist). `.mooncakes/.moon-lock` and `~/.moon/registry/.moon-lock` are 0-byte advisory download locks.
   - Exact versions are pinned directly in `moon.mod` (`"moonbitlang/x@0.5.9"`). The registry index (`~/.moon/registry/index/user/<owner>/<mod>.index`) records a SHA-256 `checksum` for every version.
   - Offline hermetic enforcement uses `--frozen` (`moon check --frozen`, `moon test --frozen`, `moon info --frozen`, `moon prove --frozen`) against populated `.mooncakes/`, combined with our repository `toolchain.lock` pinning dependency versions and SHA-256 checksums.

2. **Restriction on combining `raise?` with `async` (diagnostic E4188)**:
   - **Confirmed live** on `moonc v1.0.0-rc1+3c0520448` (`moon explain --diagnostic E4188` and live compilation of `async fn bad_async() -> Unit raise?`).
   - Compiler emits `error_code: 4188` (`async_with_error_poly`): *"Using error polymorphism (`raise?`) with `async` is currently not supported. Consider making the async function raising by removing the `raise?` annotation (`async fn` implies `raise` by default)."*
   - Design impact: Keep pure/sync core libraries (`libs/queue`, `libs/identity`, etc.) free of `async` so error polymorphism works freely, and isolate `moonbitlang/core/async` in dedicated async adapter packages.

3. **MoonBit FFI type table, ownership annotations, and backend support**:
   - **Confirmed** from official 1.0 RC docs + live native C-FFI test on `linux-aarch64` (`moon test --target native`).
   - **Backends (5)**: `wasm` (RC), `wasm-gc` (host GC), `js` (host GC), `native` (C backend / new native backend, RC), `llvm` (experimental, **no FFI support**).
   - **Stable C ABI types**: `Bool`/`Int32`/constant `enum` -> `int32_t`; `UInt32` -> `uint32_t`; `Int64`/`UInt64` -> `int64_t`/`uint64_t`; `Float`/`Double` -> `float`/`double`; `#external type T` -> `void*` (not RC-managed); abstract `type T` -> valid RC-managed MoonBit ptr (use `moonbit_make_external_object(finalize, payload_size)` in `moonbit.h`); `FixedArray[Byte]`/`Bytes` -> `uint8_t*`; `FixedArray[T]`/`Ref[T]` -> `T*`; `FuncRef[T]` -> C function pointer (must be closed/non-capturing, else E4151). Layouts of `struct`/`enum` with payloads and resizable `Array[T]` are **unstable** across FFI.
   - **Ownership annotations**: Default calling convention on C/Wasm is currently migrating from `#owned` (callee must call `moonbit_decref`) to `#borrow` (callee reads without `decref`). Always annotate C-FFI declarations explicitly with `#borrow(param...)` or `#owned(param...)`.
   - **Native foreign libraries**: `pkgtype(kind: "foreign_library")` + `#export_name("sym")` builds a **static archive (`.a`)**, not `.so`, and requires the C host to call `moonbit_init()` first.
   - **Native stdlib capabilities**: `moonbitlang/core/async` includes `fs`, `http`, `socket`, `tls`, `process`, `stdio`, `signal`, `pipe` (best supported on `native`, experimental Wasm1 via `moonrun`, limited JS). No built-in SQLite driver in `core`; SQLite/bwrap/tree-sitter/quint/graphify use either thin native C-FFI stubs or host bridge runners (`moonbitlang/core/async/process` or Python/Node CLI bridge).

4. **Task-group finalizers and cancellation protection (`moonbitlang/core/async`)**:
   - **Confirmed directly from `~/.moon/lib/core/async/task_group.mbt` and `internal/coroutine/coroutine.mbt`** + `moon explain --diagnostic E0098`:
   - `TaskGroup::add_defer(self, block : async () -> Unit nocancel) -> Unit` statically requires a `nocancel` closure, aborts if the group is already terminated, and executes registered finalizers in **LIFO order** only after **all child tasks have terminated**.
   - **Critical error-overwrite behavior (`task_group.mbt:269-273`)**: each `defer_block` runs inside `catch { err => tg.state = Fail(err) }`, so a failing defer **overwrites** any earlier failure or `Cancelled` state (only the last error survives). Platform runtime (`libs/runtime`) must explicitly wrap cleanup steps and accumulate `Array[CleanupFailure]` into `Outcome::FailureWithCleanup`.
   - `protect_from_cancel(f : async () -> X) -> X nocancel` sets `coro.shielded = true` (reentrant if already shielded) so the scheduler never cancels the coroutine inside the block. Cancellable async operations inside `defer`/`errdefer` trigger compiler warning **E0098 (`cancellable_defer`)** unless wrapped in `@async.protect_from_cancel`.

5. **`moon prove` / Why3 status**:
   - `moonc-prove` and Why3 `1.7.2` OCaml libraries (`~/.moon/lib/why3/META`, `~/.moon/share/why3/`) ship bundled inside `~/.moon`.
   - `moon prove` requires `proof_enabled = true` in `moon.pkg` and at least one external SMT solver (`alt-ergo`, `cvc5`, or `z3` via `PATH` or `ALTERGOPATH`/`CVC5PATH`/`Z3PATH`).
   - **Verified live with `z3 5.3.3` & `cvc5 1.4.2` in `~/.local/bin/`**: `moon prove --output-json` discharges valid contracts (exits 0 -> `proved`) and rejects false postconditions (exits non-zero -> `failed`).
   - **Verified live without solvers (isolated PATH)**: `moon prove --output-json` exits non-zero with `Error: failed to locate any SMT solver for moon prove`, and `libs/toolchain` maps this honestly to `MissingSolver` / `tool-error` (never `proved` or `passed`). Both paths are exercised in `libs/toolchain/runner/test_runner.py`.

6. **`quint-connect-moonbit` adapter**:
   - Confirmed via `github.com/mizchi/quint-connect-moonbit` (package `mizchi/quint_connect`, experimental, pushed 2026-08-05).
   - Bridges `quint run --mbt` / `quint test` ITF JSON traces (`mbt::actionTaken`, `mbt::nondetPicks`) to a fresh MoonBit driver via explicit `apply(action, nondet_picks)` and `project(driver)` comparison against expected Quint state. Detects spec/implementation drift on generated traces; does not prove all executions.

7. **Unison's MCP server tools**:
   - Confirmed from `unison-lang.org/docs/usage-topics/mcp-setup` (`ucm mcp` over stdio; optional streamable HTTP at `/codebase/mcp`).
   - Exposes 16 semantic tools: `docs`, `get-current-project-context`, `lib-install`, `list-definition-dependencies`, `list-definition-dependents`, `list-library-definitions`, `list-local-projects`, `list-project-branches`, `list-project-definitions`, `list-project-libraries`, `search-by-type`, `search-definitions-by-name`, `share-project-readme`, `share-project-search`, `typecheck-code`, `view-definitions`.

8. **Rust `zeroize` crate guarantees**:
   - Confirmed from `docs.rs/zeroize/latest/zeroize/`: uses `core::ptr::write_volatile` plus inline-assembly optimization barriers on supported targets to prevent dead-store elimination; `no_std`, zero dependencies, no FFI, Wasm-friendly, MSRV Rust 1.85+. (Note: on `muninn`, `libs/crypto_ffi` uses pure C with explicit volatile zeroize per the host no-Rust-build rule.)

9. **Quint + Lean announcement publication date**:
   - Confirmed from `quint.sh/posts/quint-and-lean`: **November 27, 2026** (author: Gabriela Moreira), introducing Quint embedded in Lean via Veil (`quint_module "..."`, `quint verify --backend veil`).

10. **MoonBit 1.0 RC1 self-hosting findings (2026-11-28 dogfood pass)**:
   - **`String::compare` is shortlex (length-first), NOT lexicographical**: confirmed independently across `llm-wiki/tools/mbt/`, `libs/facts/`, `libs/export/`, and `libs/cells/cmd/`. Any canonical JSON key sorting, shard ordering, `SIM.md` table ordering, or SCIP/Cypher export must use an explicit byte/code-unit lexicographical comparator (`lex_compare`) to preserve byte-identical SHA-256 digests.
   - **`supported_targets = "native"` placement in `moon.pkg`**: must be a top-level statement in `moon.pkg` (not nested inside `options(...)`).
   - **Reserved keywords**: `readonly` and `sealed` are reserved keywords in MoonBit 1.0 RC1.
   - **`*_test.mbt` in executable packages**: files named `*_test.mbt` inside `pkgtype(kind: "executable")` compile only during `moon test` (blackbox test inputs), not into `moon build` executables.
   - **`moon prove` invocation**: takes a package directory path (e.g. `moon prove proofs`), not `--package`; helper postconditions must expose exact canonical equivalence for Z3 to discharge caller theorems without timeout.
   - **JS backend lowering of `FixedArray[Float]`**: `src/web` exports returning `Float32Array` directly over JS FFI (`mc_mesh_buffer`, `mc_entities`) avoid `JSON.parse` overhead on the render hot path.
