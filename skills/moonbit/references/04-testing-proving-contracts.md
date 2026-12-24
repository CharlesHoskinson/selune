# Testing, Snapshot Discipline, Benchmarking, Coverage, and `moon prove`

Comprehensive verification guide for MoonBit 1.0 RC3 (`moon test`, `moon bench`, `moon coverage`, `moon prove`).

---

## 1. Test File Architecture

| File Suffix | Visibility | Import Rules | Best Use |
|---|---|---|---|
| `*_test.mbt` | **Blackbox** | Sees only public API; must qualify package-under-test symbols as `@pkg.sym` (`W0025`) | Public API contracts, regressions, user-facing behavior |
| `*_wbtest.mbt` | **Whitebox** | Shares private symbols and package scope directly | Internal invariants, state-machine helpers, private algorithms |
| `*.mbt.md` | Literate doc tests | Executable fenced `moonbit` blocks | Documentation examples kept verified by `moon test` |

- Declare tests with `test "descriptive name" { ... }`. When a panic is the expected outcome, prefix the test name with `panic ` (`test "panic expected panic" { panic() }`).
- Prefer `assert_eq(got, expected)` and `assert_true(cond)` with concrete assertions; never write trivial `assert_true(true)` or `assert_false(false)` placeholders (flagged by Selûne's integrity gate).

---

## 2. Snapshot Testing (`inspect` and `--update` Discipline)

```moonbit
///|
test "canonical header serialization" {
  let out = @pkg.format_header("v1", 42)
  inspect(out, content="v1:42")
}
```

- Use `inspect(...)` for `Show`, `debug_inspect(...)` for `Debug`, and prelude `json_inspect(...)` for `ToJson`.
- Run `moon test --frozen --deny-warn --update path/to/file_test.mbt` **only** after verifying the new behavior is intentional. Inspect every changed `content="..."` line in `git diff`; never blindly update failing snapshots to silence regressions.

---

## 3. Targeted Runs, Multi-Target Matrix, Benchmarks, and Coverage

```bash
# Fast targeted loop (pass file path; -i selects index, -f matches test-name glob)
moon test --frozen --deny-warn path/to/file_test.mbt -i 0
moon test --frozen --deny-warn path/to/file_test.mbt -f 'canonical header serialization'

# Full cross-target parity (catches Int64/float/UTF-16/RC divergences early)
moon test --frozen --deny-warn --target wasm-gc
moon test --frozen --deny-warn --target js
moon test --frozen --deny-warn --target native
moon test --frozen --deny-warn --target wasm

# Microbenchmarks (wrap outputs with b.keep(...) to prevent dead-code elimination)
moon bench --frozen --release -p <pkg>

# Line coverage summary
moon test --frozen --enable-coverage -p <pkg>
moon coverage report -f summary
```

- **Zero-test filter trap and negative-control output:** Flag `-f` / `--filter` matches test names, not filenames. Passing a filename to `-f` can exit 0 with `Total tests: 0`. Always confirm the reported `Total tests` count covers every intended test before recording a pass. When a test suite intentionally exercises fail-closed error paths (such as `libs/toolchain` bad-hash self-tests printing `SELF-TEST FAIL: ... exit=126`), read the exit status and `passed`/`failed` totals rather than mistaking expected negative-control output for a live failure.
- **Bash exit-code safety:** Never run multi-step test wrappers inside a Bash `if` condition (`if run_tests; then ...`), which disables `set -e` inside the function and hides earlier failures. Inside multi-step helpers, check each command explicitly (`moon test ... || return "$?"`) and check the returned status in the caller.
- **Property-based and differential testing:** Pair unit suites with `moonbitlang/quickcheck` generators or deterministic seeded schedules (`SplitMix64`), and run cross-target differential checksums across `native`, `wasm-gc`, `wasm`, and `js`.

---

## 4. Formal Verification with `moon prove` and `.mbtp` Contracts

The `moon prove` subcommand lowers annotated MoonBit packages through `moonc-prove` and bundled Why3 `1.7.2` to SMT solvers (`z3`, `cvc5`, or `alt-ergo`).

### 4.1 Production Architecture: Zero-Drift Proof Subpackages

- Put proved arithmetic, state-transition, and guard kernels in a dedicated `proof_enabled = true` subpackage (for example `libs/<mod>/proofs/` or `libs/<mod>/kernels/`) and **import that subpackage directly from production code**.
- Avoid duplicating code into detached mirror files; detached mirrors drift and fail Warden `WD-DRIFT-001`.
- Keep proof kernels pure (no FFI, no I/O, no ambient clocks).

### 4.2 Verified Contract Syntax (`.mbt` and `.mbtp`)

Attach inline proof clauses with `where { proof_require: ..., proof_ensure: ... }` on functions in a `proof_enabled = true` package:

```moonbit
///|
pub fn bounded_increment(cur : Int32, cap : Int32) -> Int32 where {
  proof_require: 0 <= cur && cur <= cap,
  proof_ensure: res => cur <= res && res <= cap,
} {
  if cur < cap { cur + 1 } else { cap }
}
```

For reusable contract predicates, place a `.mbtp` file in the same package (for example `bounds.mbtp`) and call it from `proof_require`:

```moonbit
predicate valid_bounds(cur : Int32, cap : Int32) {
  0 <= cur && cur <= cap
}
```

### 4.3 Dual-Prelude Soundness (Mathematical vs. Machine Integers)

Run **both** preludes with separate `--target-dir` outputs so their `verif/` artifacts do not overwrite each other:

```bash
# 1. Default mathematical-integer prelude (checks algebraic specification)
moon prove --frozen --deny-warn --jobs 4 --target-dir _build/prove-math "$pkg_dir"

# 2. Machine-integer prelude (catches 32-bit/64-bit wraparound and overflow)
MOON_PROVE_PRELUDE_OVERRIDE="${MOON_HOME:-$HOME/.moon}/lib/prelude_proof_machine_int" \
  moon prove --frozen --deny-warn --jobs 4 --target-dir _build/prove-machine "$pkg_dir"
```

- Pass the **package directory path** (`"$pkg_dir"`), not `--package`.
- **Per-solver time limits:** Command `moon prove` does not accept `--timeout`. Configure a solver `timelimit` via `moon prove --why3-config <path>`, or use Selûne's wrapper `./bin/selune prove --jobs 4 --timeout 15 <package>` (which generates a Why3 config).
- **Receipt binding:** Locate the emitted `*.proof.json` and `*.mlw` files inside each target directory's `verif/` folder (`_build/prove-math/verif/` and `_build/prove-machine/verif/`). Record the git revision, toolchain digest, prelude setting, solver limits, and artifact SHA-256 digests explicitly (small goals can emit identical digests under both preludes, so always bind the prelude explicitly).
- **Non-vacuity:** Verify every `proof_require` predicate is satisfiable; a contradictory `proof_require` proves `proof_ensure: _ => false` vacuously. Pair proved functions with runtime boundary tests covering edge cases.

---

## 5. Honest Evidence Vocabulary and Protected Suites

- Report verification results using only the exact 10-value evidence vocabulary: `proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, `tool-error`.
- Never upgrade `timeout`, `unknown`, `unsupported`, `cancelled`, or `tool-error` (including missing SMT solver) to `passed` or `proved`.
- Never create, edit, rename, or delete files under `held_out_tests/`, and never hand-edit status or verdict fields in `obligations.mars`.
