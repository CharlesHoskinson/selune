# Quint Conformance & Verification Notes

Verified against primary sources on 2026-11-28 to confirm Architecture Section 15 and Section 23 ("Facts to confirm").

## 1. Local Toolchain Verified (`muninn`)

- `quint`: `0.35.0` (`--backend rust`, `--backend typescript`, and `--backend veil` all installed and verified).
- Lean 4 / Veil 2.0: Lean `v4.35.0` (elan) + Veil 2.0 compiled explicit-state model checker and interactive Lean proof workspace (0 `sorry`, 3 standard axioms `[propext, Classical.choice, Quot.sound]`, 0 SMT trust).
- SMT solvers: `z3 5.3.3` and `cvc5 1.4.2` on PATH.
- `apalache-mc`: `0.63.0` on PATH (`~/.local/bin/apalache-mc`); cached Apalache `0.62.4` (`build: 7954daf`) under `~/.quint/` invoked by `quint verify --backend apalache`.
- JVM: OpenJDK `21.0.12.1` (2026-08-18).
- `quint 0.35.0` verification backends: `apalache`, `tlc`, and `veil` (added in `quint v0.35.0`, released `2026-11-27T13:39:04Z`).
- Recorded Apalache BMC run on `spec/commit_queue.qnt` (2026-11-29, 8 GiB systemd scope, 60 s cap):
  `quint verify spec/commit_queue.qnt --backend apalache --main commit_queue --invariants inv_all --max-steps 5`
  → **passed** (`APALACHE 0.62.4`, Snowcat typecheck passed, 18 verification conditions, 11 transitions, `The outcome is: NoError`, `[ok] No violation found` in `36,163 ms`, exit `0`; recorded as Level 1 bounded model-checking `evidence` in `spec/SELUNE.mars`, receipt `spec/receipts/apalache-commit-queue-bmc.receipt.txt`). Bounded symbolic model checking is Level 1 evidence only and does not discharge Level 2 inductive proofs.

## 2. `mizchi/quint-connect-moonbit` (Sec 23 Fact Confirmed)

- Repository: `https://github.com/mizchi/quint-connect-moonbit`
- Verified HEAD: `a8e24e3ed972c40e453dcba6dcb8fa8c025a3bfc` (2026-08-05, `"Add portable BigInt and Wasm replay support"`), License: Apache-2.0.
- MoonBit package name: `mizchi/quint_connect` (declared via `moon.mod`, `version = "0.1.0"`, `preferred_target = "native"`, imports `moonbitlang/async@0.20.3` for the native `runner/` package).
- Architecture & API verified from `adapter.mbt`, `generator.mbt`, `runner/runner.mbt`, and `examples/`:
  - **Core replay kernel (`adapter.mbt`)** is pure and portable across native, Wasm, and JS targets; process invocation is isolated in `runner/runner.mbt`.
  - **ITF parsing**:
    - `parse_itf(text)` consumes `quint run --mbt --out-itf` JSON with `mbt::actionTaken` and `mbt::nondetPicks` (automatically unwrapping Quint `Some`/`None` variant tags in `nondetPicks`).
    - `parse_itf_with_config(text, TraceConfig { state_path, nondet_path })` supports custom state and action paths (e.g. named `quint test` traces).
    - Keeps domain state as raw `Json` intentionally so domain adapters explicitly decode and project every compared field (avoiding unreviewed auto-deserialization in the trusted contract).
    - ITF integers MUST be encoded as `{ "#bigint": "..." }`; `decode_itf_bigint` preserves full precision via `@bigint.BigInt`, while `decode_itf_int` checks 32-bit `Int` bounds before narrowing.
    - ITF sets encode as `{ "#set": [...] }`, maps as `{ "#map": [[k, v], ...] }`, tuples as `{ "#tup": [...] }`, and sum/enum variants as `{ "tag": "...", "value": ... }`.
  - **Replay contract**:
    - Three explicit callbacks:
      - `apply : (Driver, String, Json) -> Result[Driver, String]`
      - `project : (Driver) -> Snapshot` (`Snapshot : Eq + Debug`)
      - `expected : (Json) -> Result[Snapshot, String]`
    - `replay` checks a single `ItfTrace` step-by-step; `replay_suite` instantiates a fresh driver per trace.
    - Failure boundaries are distinct enums (`ConnectError`): `TraceDecode`, `DriverRejected`, `StateDiverged`.
    - Supports positive controls and deliberate broken-mode negative controls (`broken_withdraw`, `broken_cancel`) to prove the projection is load-bearing.
  - **Documented constraints & limits**:
    - Action callbacks are synchronous (matching our single-threaded deterministic `ValidationServices` mode in `libs/queue`!).
    - `--mbt` metadata is experimental in Quint; `quint-connect-moonbit` uses `--backend typescript` as its deterministic baseline for `--mbt` traces (verified on `quint 0.35.0`).
    - Trace conformance establishes agreement on tested traces only; omitted projection fields are unchecked.

## 3. Quint + Lean / Veil (`quint.sh/posts/quint-and-lean`, Sec 23 Fact Confirmed)

- Source fetched via `scrapling`: `https://quint.sh/posts/quint-and-lean`
- Title: *"Specify with Quint, prove with Lean"*
- **Verified publication date**: **November 27, 2026** (author: Gabriela Moreira), coinciding with `quint-co/quint` release **`v0.35.0`** (`2026-11-27T13:39:04Z`).
- Technical details confirmed from the post and `quint-co/quint` `lean/README.md`:
  - **Direct embedding (not transpilation)**: `quint_module "spec.qnt"` elaborates the compiled Quint JSON IR directly into a Veil module inside Lean 4 (`lean/Quint/Embed.lean` + `lean/Quint/Builtins.lean`), preventing spec-to-Lean drift.
  - **Four verification paths**:
    1. Compiled explicit-state model checking (`quint verify --backend veil`, Veil 2.0 `#model_check compiled`), verified in Lean.
    2. Parameterized bounded symbolic checking (`--symbolic --max-steps N`, arbitrary constant sizes via SMT).
    3. Inductive invariant checking and `#updr` (IC3/PDR) synthesis (`--inductive-invariant`, `--synthesize-invariant`), parameterized over arbitrary constant sizes.
    4. Interactive Lean 4 proofs (`quint verify --backend veil --proofs <file>`) using `#gen_steps` + `reachable_induction` + `grind` (kernel-checked on Lean's 3 standard axioms `[propext, Classical.choice, Quot.sound]`, rejecting `sorry` or extra axioms), plus Lentil temporal proofs (`prove_temporal_by`).
  - **Trust surface & caveats confirmed**:
    - By default, Veil's SMT backend trusts the SMT solver (`--trust-smt`); setting `set_option veil.smt.trust false` replays SMT proofs through `lean-smt` into Lean's kernel.
    - Embedding trust surface: Quint parser & typechecker, `lean/Quint` builtin definitions, Veil, Lean kernel (plus SMT solver when `--trust-smt` is used).
    - Veil's SMT encoding (`(smt := true)`) does **not** yet cover all of Quint; Apalache's SMT encoding currently accepts a much larger subset of Quint.
    - `quint verify --backend veil` installs Lean, Veil, and the Quint Lean library on first use. On this platform, the Veil 2.0 + Lean 4.35.0 proof suite is live and complete: `spec/commit_queue_proofs.lean` proves all 5 global safety invariants AND their conjunctions (`all_invariants` / `inv_all`) directly inside Lean's kernel (`ProofAudit`: 0 `sorry`, standard axioms `[propext, Classical.choice, Quot.sound]`, 0 SMT trust), paired with Veil 2.0 exhaustive explicit-state model checking (`quint verify spec/commit_queue.qnt --backend veil --main commit_queue --invariants inv_all`).

## 4. Platform Conformance Plan (`spec/commit_queue.qnt` <-> `libs/queue`)

- `spec/commit_queue.qnt` models the commit protocol with flat top-level state variables and explicit `nondet` picks so `quint run --mbt --out-itf` emits clean ITF JSON traces directly consumable by a `quint-connect-moonbit`-compatible MoonBit replay harness in `libs/sim/`.
- `libs/queue` exposes `QueueStateProjection` projecting live queue engine state into the exact same observable schema as `spec/commit_queue.qnt`.
- Conformance suite verifies BOTH:
  - **Positive control**: 100% step-by-step state equality across multi-trace ITF suites exported from `spec/commit_queue.qnt`.
  - **Negative control**: deliberate invariant/projection bug injection fails with `StateDiverged` / `DriverRejected`, proving conformance checks are load-bearing.
