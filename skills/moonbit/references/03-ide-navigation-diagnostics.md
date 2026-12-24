# `moon ide`, `moon-lsp`, Diagnostics, and Token-Cheap Code Intelligence

Token-saving navigation hierarchy and compiler diagnostic reference for `moon 0.1.20261218` (`moon-ide`, `moon-lsp`) and `moonc v1.0.0-rc3+59b6157b9`.

---

## 1. Compiler-First Navigation Hierarchy

Follow this escalation ladder from smallest output to largest. Stop as soon as the question is answered.

1. **Package interface (`pkg.generated.mbti`)** — Read the package's exported surface first (or inspect relevant interface symbols when the interface is large) before opening `.mbt` files.
2. **File outline (`moon ide outline <file.mbt>`)** — List every top-level declaration and line span in a single file.
3. **Symbol queries (`moon ide hover --json --loc ...`, `peek-def --json --loc ...`, `find-references --json --loc ...`)** (or host LSP / `./bin/selune agentic`) — Resolve exact types, docstrings, definitions, and callers without false positives from same-named symbols.
4. **Documentation lookup (`moon ide doc "<query>"`)** — Search documentation across `moonbitlang/core`, dependencies, and local packages.
5. **Windowed file read (`sed -n A,Bp`)** — Open only the 40–80 lines around the located symbol. Never read entire `>20 KB` `.mbt` files.

---

## 2. Complete `moon ide` Subcommand Reference (All 10 Commands)

| Subcommand | Example Invocation | Purpose |
|---|---|---|
| `outline` | `moon ide outline src/parser.mbt` | Top-level declarations and line ranges in one file |
| `peek-def` | `moon ide peek-def --json --loc src/main.mbt:42:10` | Jump to exact definition source span |
| `find-references` | `moon ide find-references --json --loc src/lib.mbt:18:8` | All compiler-resolved references across workspace |
| `hover` | `moon ide hover --json --loc src/lib.mbt:18:8` | Resolved type signature and doc comment |
| `rename` | `moon ide rename old_name new_name --loc src/lib.mbt:18:8` | Prints semantic rename patch across callers (pass `--apply` to write edits) |
| `workspace-symbols` | `moon ide workspace-symbols --json parse_` | Locate symbols by substring across the workspace |
| `analyze` | `moon ide analyze` | Unused functions, dead exports, and visibility suggestions |
| `doc` | `moon ide doc "Array::binary_search"` | Query stdlib and dependency API documentation |
| `codelens` | `moon ide codelens src/lib.mbt` | Test/run/main entrypoints plus local and outside reference lenses |
| `gen-symbols` | `moon ide gen-symbols` | Emit symbol index (single-module roots only; fails inside `moon.work`) |

**Selûne semantic edit boundary:** Inside Selûne, prefer `./bin/selune agentic` (or the configured `.mcp.json` server) for `find`, `deps`, `dependents`, `impact`, `evidence`, `context build`, and typed `propose` / `validate` / `commit`. Keep provenance classes separate. Send exact symbols and interface/body digests in the proposal read set. Bind validation to that candidate's closure. Revalidate if the read set has drifted before landing. Treat adapter and wiki output as advisory.

---

## 3. `moon-lsp` Integration

- Binary path: `${MOON_HOME:-$HOME/.moon}/bin/moon-lsp` (configured in Selûne's `.lsp.json`).
- Capabilities: diagnostics, hover, go-to-definition, references, workspace symbols, document symbols, formatting, semantic tokens, and code actions.
- Caveat: An empty `findReferences` result can indicate an unindexed or out-of-workspace file; verify with `moon check --frozen` or `moon ide find-references --loc ...` before concluding a symbol has zero callers.

---

## 4. Compact Validation Loop and Diagnostic Explanation

```bash
# Compact check during edits (limits displayed diagnostics while preserving exit status)
moon check --frozen --deny-warn --no-mbti --diagnostic-limit 1

# Explain compiler error codes directly from the toolchain (supported for E codes; W codes exit 255)
moon explain --diagnostic E4015
moon explain --diagnostic E4151
moon explain --diagnostic E4188
```

**Output and exit-status hygiene:** Never pipe `moon check` or `moon test` directly into `head` without `pipefail` (otherwise `head` masks a failing compiler status with exit 0). Avoid pasting raw `--output-json` or `--test-failure-json` into context; save the command exit status first, then filter the saved log with `jq` or a narrow slice.

---

## 5. High-Frequency Compiler Diagnostics and Fast Fixes

| Code | Class | Meaning | Fast 1.0 RC3 Fix |
|---|---|---|---|
| **`E4015`** | Error | Missing method on receiver (including implicit trait dot-call dispatch) | Check method name or add `pub extend T with Trait::{m}` / call `Trait::m(x)` |
| **`E4151`** | Error | Non-closed closure assigned to `FuncRef[T]` | Remove captured locals; pass C context via an explicit callback parameter or adapter |
| **`E4156`** | Error | Unsupported `extern` backend (such as `extern "js"` under `--target native`) | Check and test JS-only packages with `--target js` or gate files via `options(targets: ...)` |
| **`E4188`** | Error | `async fn` combined with error polymorphism (`raise?`) | Make core HOF synchronous (`raise?`) and wrap `async` in a thin adapter |
| **`W0025`** | Warning (`--deny-warn` error) | Unqualified symbol from package under test in `*_test.mbt` | Qualify as `@pkg.symbol` (prefer qualification over switching to whitebox, which changes coverage boundaries) |
| **`W0027`** | Warning (`--deny-warn` error) | Deprecated trailing `derive(...)` or anonymous `fn` effect inference | Move `#derive(...)` above the type; use `x => ...` or `fn(x) raise { ... }` |
| **`W0035`** | Warning (`--deny-warn` error) | Reserved future keyword used as identifier (such as `sealed`) | Rename the identifier |
| **`W0078`** | Warning (`--deny-warn` error) | Public function returning `Result[T, Error]` | Return `-> T raise SpecificError` or a concrete `Result[T, SpecificError]` |
| **`W0082`** | Warning (`--deny-warn` error) | Ambiguous untyped empty braces `{}` | Write `Map([])` for an empty map or `()` for `Unit` |
| **`W0087`** | Warning (`--deny-warn` error) | Nonexhaustive `guard` missing `else` branch | Write `guard pat else { return ... }` or `guard! pat` |
| **`W0055`** | Warning (`--deny-warn` error) | Unannotated pointer-type FFI parameter (`unannotated_ffi`) | Annotate pointer parameters explicitly with `#borrow(...)` or `#owned(...)` |
| **`W0098`** | Warning (`--deny-warn` error) | Cancellable `async` call inside `defer` / `errdefer` | Wrap cleanup call in `@async.protect_from_cancel(() => cleanup())` |
| **`W0102`** | Warning (`--deny-warn` error) | `pub struct` whose fields are all `priv` (`pub_struct_all_private`) | Remove `pub` on the struct and `priv` on its fields so the type is plain abstract `struct S` |
