---
name: moonbit
description: Use when reading, writing, refactoring, testing, proving, or reviewing MoonBit 1.0 RC3 code (.mbt, .mbti, .mbtx, moon.mod, moon.pkg, moon.work) in Selûne or standalone MoonBit modules. Routes to compiler-first navigation, 1.0 RC3 syntax and manifests, testing and moon prove, runtime/FFI boundaries, and Selûne Warden gates.
---

# MoonBit 1.0 RC3 Development Skill

Best-practice engineering guide for **MoonBit 1.0 RC3** (`moonc v1.0.0-rc3+59b6157b9`, `moon 0.1.20261218`) in Selûne and standalone MoonBit repositories.

**Environment baseline:**
```bash
export PATH="${MOON_HOME:-$HOME/.moon}/bin:$HOME/.local/bin:$HOME/.elan/bin:$PATH"
export LC_ALL=C TZ=UTC
```
Wrap builds, test suites, and proof runs in a memory-capped scope (`systemd-run --user --scope -p MemoryMax=8G -p MemorySwapMax=2G -- <cmd>`). When this skill disagrees with a normative repository source (`toolchain.lock`, `libs/warden/checks.mbt`, `docs/TOOLCHAIN-FACTS.md`, or explicit repository rules), the normative source wins; report the difference. Treat `llm-wiki/SIM.md` as compiled, advisory history and hypotheses rather than normative source.

---

## 1. Token-Cheap Compiler-First Order of Work

Query the compiler and generated `.mbti` interfaces before opening `.mbt` implementation files. Never read a whole `.mbt` file over 20 KB or paste raw `--output-json` streams into context.

| Question | Cheapest First Tool | Never |
|---|---|---|
| Package public API | Read `pkg.generated.mbti` (inspect relevant symbols when large) | Read every `.mbt` file in the package |
| File symbol outline | `moon ide outline <file.mbt>` | Dump the full file to find a function |
| Type, signature, or doc | `moon ide hover --json --loc <file>:<line>:<col>` or host LSP `hover` | Guess types from call sites |
| Definition or callers | `moon ide peek-def --json --loc <f>:<l>:<c>` / `find-references --json --loc <f>:<l>:<c>` / `./bin/selune agentic impact` | Raw `grep` for common names |
| Workspace symbol search | `moon ide workspace-symbols --json <query>` or `./bin/selune agentic find` | Recursive wildcard search |
| Unused exports / dead code | `moon ide analyze` | Manual eyeball scan |
| Stdlib / dependency docs | `moon ide doc "<query>"` | Guess deprecated pre-1.0 methods |
| Rename across packages | `moon ide rename <old> <new> --loc <f>:<l>:<c>` (prints patch; `--apply` writes) or `./bin/selune agentic propose` | Regex search-and-replace |
| Single error code | `moon explain --diagnostic EXXXX` (supported for `E` codes) | Trial-and-error edits |

---

## 2. Manifest, Workspace, and Core Runtime Guardrails

1. **DSL manifests only:** Use `moon.mod`, `moon.pkg`, and per-consumer `moon.work` (`members = [".", "../dep"]`). Avoid a shared repo-root `moon.work` so parallel worktree cells do not contend on one `_build/` lock.
2. **Hermetic builds:** Pass `--frozen --deny-warn` whenever `.mooncakes/` is populated. Run `moon ide gen-symbols` only on single-module roots (it rejects `moon.work` directories).
3. **Strings and canonical ordering:** The built-in `String` type is UTF-16 internally, so encode with `@utf8.encode(s)` before hashing or UTF-8 wire output. Default `String::compare` is shortlex (length-first), so compare using the protocol's specified encoding (UTF-16 code units or UTF-8 bytes).
4. **Native non-atomic RC (`moonbit.h`):** Reference counting on `native` and `wasm` is strictly single-threaded and non-atomic. Never share MoonBit heap objects across C `pthreads` and never call raw `fork()` without `exec`; use `posix_spawn` + `exec` worker processes over pipes for native parallelism.
5. **Measured performance and isolation claims:** Reusing flat `FixedArray` workspaces behind plain abstract `struct` wrappers (omitting `pub` and field `priv`, avoiding `W0102`) can reduce allocations, and unrolling fixed-round branches can eliminate a specific jump-table lowering; verify with allocation measurements and linked-artifact inspection before claiming zero allocations or constant time. Linear-memory Wasm (`supported_targets = "wasm"`) requires a host-side memory access policy, verified limits and secret boundaries, and wipe coverage on every exit path.
6. **Semantic edit boundary (Selûne):** Keep provenance classes separate, send exact symbols and interface/body digests in the proposal read set, bind validation to that candidate's closure, revalidate if the read set drifts before landing, and treat adapter and wiki output as advisory.

---

## 3. Check, Test, Prove, and Pre-Commit Gate Loop

Run narrow checks during edits, then close with the full release gates:

```bash
# 1. Fast typecheck (bounded diagnostic display without masking exit code) and targeted tests
moon check --frozen --deny-warn --diagnostic-limit 1
moon test --frozen --deny-warn path/to/file_test.mbt -i 0
moon test --frozen --deny-warn path/to/file_test.mbt -f 'test name glob'
moon test --frozen --deny-warn --target all

# 2. Dual-prelude formal proof subpackages (pass directory path, not --package)
moon prove --frozen --deny-warn --jobs 4 --target-dir _build/prove-math <pkg_dir>
MOON_PROVE_PRELUDE_OVERRIDE="${MOON_HOME:-$HOME/.moon}/lib/prelude_proof_machine_int" \
  moon prove --frozen --deny-warn --jobs 4 --target-dir _build/prove-machine <pkg_dir>

# 3. Refresh .mbti interfaces (use moon info --frozen for absent interfaces or guaranteed frozen runs)
./bin/selune mbti-refresh --dry-run
./bin/selune mbti-refresh

# 4. Unified Selûne hygiene, Warden gate, and strict Halmos lint on skill prose
./bin/selune hygiene
./bin/selune warden gate --strict
```

**Hard verification rules:**
- Confirm the reported `Total tests` count covers the intended test before recording a pass (`-f` filters test names, not filenames, and exits 0 when zero tests match). Distinguish deliberate negative-control stderr messages (such as `libs/toolchain` bad-hash checks exiting `126` inside a passing suite) from live failures by checking `failed: 0` and test assertions.
- Qualify package-under-test symbols as `@pkg.sym` in blackbox `*_test.mbt` files (`W0025`). Review every diff after `moon test --frozen --deny-warn --update path/to/file_test.mbt`; never rubber-stamp broken snapshots.
- Never pipe `moon check` or `moon test` into `head` without `pipefail`, and never bury multi-step test helpers inside a Bash `if` condition; capture and return each command's exit status explicitly.
- Never edit `held_out_tests/` or weaken assertions, `.mbtp` contracts, or MARS verdicts. Report verification outcomes using only the exact 10-value vocabulary (`proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, `tool-error`).

---

## 4. References

- [01-language-types-errors-async.md](references/01-language-types-errors-async.md) — 1.0 RC3 syntax migration table, ADTs, visibility, traits, `#derive`, `raise`/`defer`/`errdefer`, `core/async`, and UTF-8/ordering/JSON stdlib traps.
- [02-manifests-workspaces-cli.md](references/02-manifests-workspaces-cli.md) — `moon.mod`, `moon.pkg`, per-consumer `moon.work`, `#cfg`, virtual packages, `.mbti`, `.mbtx`, and `moon` CLI flags.
- [03-ide-navigation-diagnostics.md](references/03-ide-navigation-diagnostics.md) — All 10 `moon ide` subcommands, `moon-lsp`, Selûne semantic edit boundary, `moon explain`, and compiler error/warning codes.
- [04-testing-proving-contracts.md](references/04-testing-proving-contracts.md) — Blackbox/whitebox tests, `inspect` snapshots, `moon bench`, `moon coverage`, QuickCheck, and `moon prove` (`where` contracts, `.mbtp` predicates, dual-prelude receipts).
- [05-targets-ffi-memory-perf.md](references/05-targets-ffi-memory-perf.md) — Backend matrix (`wasm-gc`, `wasm`, `js`, `native`, `llvm`), `moonbit.h` RC header, process-isolated multicore, C/JS FFI ownership contracts, and linear-memory Wasm.
- [06-cross-language-transfer.md](references/06-cross-language-transfer.md) — Concrete design and API lessons transferred from Rust, OCaml, Gleam, Zig, and Elm/Roc, plus what not to copy blindly.
- [07-selune-warden-hygiene.md](references/07-selune-warden-hygiene.md) — Selûne `WD-*` Warden gate catalog and exact check scopes, `mbti-refresh`, `./bin/selune hygiene`, and SIM root-cause lessons.
