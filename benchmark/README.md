# Selûne Paired A–G Benchmark & 5-Stage E2E Verification Suite (Pure MoonBit 1.0 RC1)

This directory contains the pure **MoonBit 1.0 RC1** native paired A–G benchmark harness, statistical engine, 5-stage beta E2E verifier, and `moon prove` formal proof kernels (`benchmark/mbt/`) for the **Selûne** MoonBit Agentic Programming Platform anchored on `beta-app/ledgerflow` (7 MoonBit packages + 4 design docs + immutable external `held_out_tests`).

All benchmark, statistical, E2E verification, and formal proof workflows under `benchmark/` are implemented natively in MoonBit 1.0 RC1 with zero Python scripts.

## Module Layout (`benchmark/mbt/`)

- `benchmark/mbt/moon.mod` — Pure MoonBit 1.0 RC1 module (`hoskinson/agentic_benchmark`, pinned `moonbitlang/x@0.5.9`).
- `benchmark/mbt/src/` — Pure multi-target library (`native`, `wasm`, `js`):
  - `tasks.mbt` — Blinded `TaskQuery` (zero gold-label fields) + 9 canonical Sec 20 `BenchmarkTask` definitions (`T1`–`T9`), 3 workloads (`cold_repo`, `warm_repeated`, `high_source_churn`), 6 live arms (`A`, `B`, `C`, `D`, `E`, `G`), Arm `F` (`NOT_MEASURED_OFFLINE`), and 6 single-factor ablations.
  - `stats.mbt` — Four-way provenance registry (`METRIC_PROVENANCE`), process-independent SHA-256 `stable_seed`, deterministic SplitMix64 PRNG, strict `(workload, task_id, seed)` pair validation, task-clustered paired bootstrap 95% CIs (`B = 2000`), honest infinite-resample handling (`INCONCLUSIVE_UNDEFINED`), 4 sensitivity profiles, and analytical 10/100/1000-agent fleet scaling model.
  - `scoring.mbt` — Independent post-retrieval scorer (sole reader of ground truth) and sensitivity-model observation builder.
  - `platform.mbt` — Pure-MoonBit transitive closure computer (`build_closure` + `test_closure` with `trans_dep_bodies` invalidation), staged `moonbit-context-pack/1` builder with held-out exclusion and prompt-injection quarantine, non-code knowledge ingestion and fail-open query, Neo4j Cypher projection, SCIP Protobuf wire encoder/decoder, strict OGS 1.1.0 JSON/YAML validator, policy weakening detector with HMAC spec-only review tokens, in-toto SLSA DSSE evidence signing/cache, lexical semantic replay engine, and Worktree Cells `reference-transaction` hook & lease guard.
  - `report.mbt` — Deterministic `moonbit-benchmark-results/3` JSON and `BENCHMARK-REPORT.md` Markdown report generators.
  - `bench_wbtest.mbt` — Multi-target unit tests (`native`, `wasm`, `js`).
- `benchmark/mbt/proofs/` — Pure `moon prove` formal proof kernels (`proof_enabled = true`, zero external imports, zero `proof_axiomatized` assumptions) verified live with Z3 5.3.3:
  - Bootstrap CI ordering (`lo <= median && median <= hi`) and sorted quantile index ordering (`0 <= lo_idx <= med_idx <= hi_idx < n`).
  - Exact trial count (`6 * 9 * 3 * 5 == 810` total; `9 * 3 * 5 == 135` per arm).
  - Non-negative attempt cost and cost-per-accepted bounds.
  - Strict paired stratum cardinality guard.
- `benchmark/mbt/cmd/` — Native executable (`self-test`, `run-bench`, `e2e`) with POSIX process/timeout/rusage + in-process `libsqlite3` C stub (`bench_stub.c`).

## Strict Provenance Contract

Every emitted metric in `benchmark-results.json` and `BENCHMARK-REPORT.md` carries an explicit provenance tag:

- **`MEASURED_LIVE`**: Directly timed and byte-counted on the host via live `moon check`, `moon test`, `moon test -p`, `moon ide`, `rg`, in-process SQLite fact index build/incremental update/2-hop queries, staged context-pack UTF-8 byte counts, Cypher projection export, and non-code knowledge ingestion.
- **`ESTIMATED_FROM_BYTES`**: Mechanical heuristic token estimates derived from exact UTF-8 byte counts at `3.7 B/tok` (zero assumed prompt-cache discounts).
- **`SENSITIVITY_MODEL`**: Analytical prompt-cache hit policies, retry/output tokens, human review time, modeled acceptance/cost-per-accepted, Sec 20 `KEEP_IN_SENSITIVITY_MODEL` / `DROP_IN_SENSITIVITY_MODEL` verdicts, and fleet scaling.
- **`NOT_MEASURED_OFFLINE`**: Arm F live Neo4j query latency when no live Neo4j server is explicitly configured via `SELUNE_NEO4J_URI` (`live_queries_executed: 0`, never extrapolated offline).

## Build, Verify, and Run

Always ensure the MoonBit 1.0 RC1 toolchain and SMT solvers are on `PATH`:

```bash
export PATH="$HOME/.moon/bin:$HOME/.local/bin:$HOME/.elan/bin:$PATH"
```

### 1. Run Multi-Target Unit Tests & Live `moon prove`

```bash
cd benchmark/mbt
moon test --deny-warn --target native
moon test --deny-warn --target wasm src proofs
moon test --deny-warn --target js src proofs
moon prove --deny-warn proofs
```

### 2. Build Release Native Binary

```bash
cd benchmark/mbt
moon build --release --deny-warn --target native cmd
```

The native binary is emitted at `benchmark/mbt/_build/native/release/build/cmd/cmd.exe`.

### 3. Execute Native CLI Subcommands

```bash
BIN=./benchmark/mbt/_build/native/release/build/cmd/cmd.exe

# Run live native self-test suite (statistical engine, blinding, synthetic SQLite, OGS 1.1.0, proof kernels)
"$BIN" self-test

# Run full 810-trial paired A-G benchmark (6 live arms x 9 tasks x 3 workloads x 5 independent seeds)
# Emits benchmark-results.json and BENCHMARK-REPORT.md inside --out-dir
"$BIN" run-bench --out-dir /mnt/ai-scratch/bench-out

# Run full 5-stage LedgerFlow beta E2E verifier (exits 0 iff all 5 stages and all surfaces pass)
"$BIN" e2e --out /mnt/ai-scratch/e2e-beta-results.json

# Verify fail-closed behavior under fault injection (exits non-zero cleanly)
"$BIN" e2e --inject-failure --out /mnt/ai-scratch/e2e-inject.json
"$BIN" e2e --inject-failure ogs --out /mnt/ai-scratch/e2e-inject-ogs.json
```
