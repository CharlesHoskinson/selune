# Selûne retrieval benchmark, Prepared-Plan Live CLI Landing Arm (B3) and E2E suite (MoonBit)

`benchmark/mbt/` holds the native MoonBit harness for three checks against `beta-app/ledgerflow` (seven MoonBit packages, four design docs and the external `held_out_tests` suite):

1. **Paired retrieval benchmark (Arms A–E)**: measures how many bytes each lookup hands an agent, how fast it runs on this host, and its precision, recall and missed dependencies against hand-labelled targets that the lookup code never sees.
2. **Prepared-Plan Live CLI Landing Arm (B3)**: copies `beta-app/ledgerflow` to a fresh scratch Git repository and drives all nine canonical tasks through the compiled `agentic` CLI (`context build -> propose -> validate -> commit`) using prepared semantic edit plans, plus one strict stale-read negative control that must pass `propose` and `validate`, be rejected at `commit` with an explicit stale-read conflict marker (`conflict` / `stale_read` / `read_set`), and leave `HEAD` unchanged. This arm measures deterministic CLI landing throughput, context pack bytes, and stale-read rejection; stochastic live-LLM agent task completion and multi-turn token spend require an external model driver outside deterministic CI.
3. **5-stage E2E verifier (`e2e`)**: exercises indexing, exports, worked examples, injected faults, plugin descriptors, the CLI, the MCP server and Git worktree cells.

The harness uses MoonBit 1.0 RC3. The timing probes target LedgerFlow’s seven packages. Both the app and its isolated copies use the checked-in `moonbitlang/x` dependency.

## Module layout (`benchmark/mbt/`)

- `benchmark/mbt/moon.mod` and `benchmark/mbt/moon.work`: MoonBit workspace linking `hoskinson/agentic_benchmark` with production `libs/context` (`hoskinson/agentic_context`).
- `benchmark/mbt/src/`: multi-target library (`native`, `wasm`, `js`):
  - `tasks.mbt`: blinded `TaskQuery` (zero gold-label fields) and the nine canonical LedgerFlow `BenchmarkTask` definitions (`T1` to `T9`) over the five live retrieval arms (`A`–`E`).
  - `stats.mbt`: provenance registry (`MEASURED_LIVE` and `ESTIMATED_FROM_BYTES` only), SHA-256 `stable_seed`, SplitMix64 PRNG, strict `(task_id, repeat_idx)` pair validation, task-clustered paired bootstrap 95% CIs (`B = 2000`), and B3 live-landing summary helpers.
  - `scoring.mbt`: independent post-retrieval scorer (the only reader of ground-truth labels) and pure measured observation builder.
  - `platform.mbt`: pure-MoonBit codecs and gates used by the E2E verifier (transitive closures, SCIP Protobuf codec, OGS 1.1.0 validator, Cypher export helper, policy weakening detector, DSSE signing, lexical replay, worktree cell guard).
  - `report.mbt`: `moonbit-benchmark-results/4` JSON and `BENCHMARK-REPORT.md` Markdown report generators.
  - `bench_wbtest.mbt`: multi-target unit tests (`native`, `wasm`, `js`).
- `benchmark/mbt/proofs/`: `moon prove` formal proof kernels (`proof_enabled = true`, zero `proof_axiomatized` assumptions) verifying bootstrap CI ordering, quantile index monotonicity, exact trial counts (`5 * 9 * 5 == 225`; `9 * 5 == 45` per arm), the `(bytes + 3) / 4` token bound, landing-rate bounds and paired stratum cardinality.
- `benchmark/mbt/cmd/`: native executable (`self-test`, `run-bench`, `live-landing`, `e2e`) with POSIX process/timing/rusage support and an in-process `libsqlite3` C stub (`bench_stub.c`).

## Measured retrieval arms (A–E) and B3 landing

Every retrieval trial runs live on this host against `beta-app/ledgerflow`:

- **Arm A**: `ripgrep` (`rg`) and the matched files.
- **Arm B**: `moon ide` outline and `find-references --json` with 25-line windows.
- **Arm C**: SQLite fact store queried via the SQLite graph adapter (`WITH RECURSIVE` CTE, two hops).
- **Arm D**: Arm C closure packed through production `libs/context::build_context_pack`.
- **Arm E**: Arm D plus the non-code document knowledge layer.

Each `(arm, task)` pair runs for five independent timed repeats (`5 arms × 9 tasks × 5 repeats = 225` live retrieval observations, `45` per arm). The harness reports only live-measured payload bytes, retrieval latency, precision, recall, missed dependencies, paired task-clustered 95% bootstrap CIs and byte-derived token estimates (`3.7 B/tok` for retrieval payloads; `(bytes + 3) / 4` for B3 context packs). No external Neo4j arm, modeled cost column, prompt-cache assumption or synthetic fleet model is emitted.

The **Prepared-Plan Live CLI Landing Arm (B3)** runs inside `run-bench` (and standalone via `live-landing`) against an isolated scratch copy of `beta-app/ledgerflow` under `${TMPDIR:-/tmp}`. It measures deterministic end-to-end `agentic context build -> propose -> validate -> commit` landing throughput, context pack bytes, and fail-closed stale-read rejection across the 9 canonical LedgerFlow tasks using prepared semantic edit plans (including genuine behavioral edits verified by `moon test`, such as clamping negative timestamps before non-positive window checks and computing remainder-aligned window starts in `packages/clock/clock.mbt::window_start`). It records `live_landing_scope`, `attempted_tasks`, `landed_tasks`, `land_rate`, `negative_control_rejected`, strict negative-control fields (`propose_ok`, `conflict_reason`, `head_unchanged`), per-task context bytes, estimated tokens, stage wall times (`context_ms`, `propose_ms`, `validate_ms`, `commit_ms`, `total_wall_ms`), `verdict`, `evidence_id` and `commit_sha`. Stochastic live-LLM agent task completion, autonomous patch synthesis, per-approach agent landing rates, and multi-turn token spend are not measured by B3 and require an external model driver outside deterministic CI.

## Build, verify and run

Put the MoonBit 1.0 RC3 toolchain and the pinned SMT solvers on `PATH`.

```bash
export PATH="${MOON_HOME:-$HOME/.moon}/bin:$HOME/.local/share/mise/shims:$PATH"
```

### 1. Run the multi-target tests, proofs and native release build

```bash
cd benchmark/mbt
moon test --frozen --target native --deny-warn src proofs cmd
moon test --frozen --target wasm --deny-warn src proofs
moon test --frozen --target js --deny-warn src proofs
moon prove --frozen --deny-warn proofs
moon build --frozen --target native --release --deny-warn cmd
```

The native binary is emitted at `benchmark/mbt/_build/native/release/build/hoskinson/agentic_benchmark/cmd/cmd.exe`.

### 2. Run the CLI subcommands

```bash
BIN=./benchmark/mbt/_build/native/release/build/hoskinson/agentic_benchmark/cmd/cmd.exe

# Run native self-test suite
"$BIN" self-test

# Run Arms A-E retrieval + Prepared-Plan Live CLI Landing Arm (B3) into ${TMPDIR:-/tmp}/selune-bench-out (leaves reports/ untouched)
./bin/selune bench

# Run Arms A-E retrieval + Prepared-Plan Live CLI Landing Arm (B3) and update reports/BENCHMARK-REPORT.md + reports/benchmark-results.json
./bin/selune bench --write-reports

# Run only the Prepared-Plan Live CLI Landing Arm (B3)
"$BIN" live-landing --out /mnt/ai-scratch/live-landing.json

# Run full 5-stage LedgerFlow beta E2E verifier
./bin/selune e2e
```
