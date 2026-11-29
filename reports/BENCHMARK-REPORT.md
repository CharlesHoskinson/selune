# Selûne Paired A–E Retrieval & Prepared-Plan Live CLI Landing Benchmark Report

- **Runner**: `pure-moonbit-1.0-rc1-native` (`benchmark/mbt`, zero Python)
- **Schema**: `moonbit-benchmark-results/4`
- **Retrieval Design**: **225** live timed retrieval observations = **45 unique `(arm, task)` lookups** (`5 live arms A–E × 9 LedgerFlow tasks`) × **5 independent timed repeats** (`45` observations per arm)
- **Prepared-Plan Live CLI Landing Arm (B3)**: **9** canonical LedgerFlow tasks executed end-to-end through `agentic context build -> propose -> validate -> commit` on an isolated scratch Git copy using prepared semantic edit plans, plus **1 negative-control stale-read edit**. Measures deterministic CLI landing throughput, context pack bytes, and stale-read rejection; stochastic live-LLM agent task completion and multi-turn token spend require an external model driver outside deterministic CI.
- **Timing & Honesty**: Every latency, byte count, precision/recall score, and CLI landing verdict is measured live on this host (`MEASURED_LIVE`), alongside mechanical byte-derived token estimates (`ESTIMATED_FROM_BYTES`).
- **Repo Content Digest**: `sha256:07aa6a66ee36c9f175bf83829276f1306b3691b6d5d45d88d2eae8bdaeae8466`
- **Toolchain Digest**: `tc:sha256:ea963b821b50400d8baae74c56e76d0e992f46effd2a5faea9885e04ac8730b7`
- **Bootstrap**: `B = 2000` task-clustered resamples (`clustered_by = task_id`), process-independent SHA-256 PRNG (`master_seed = 20261128`)

## 1. Provenance Registry

| Provenance Tag | Scope |
|---|---|
| `MEASURED_LIVE` | Host wall/CPU timings, serialized UTF-8 payload & shared-prefix bytes, retrieval precision/recall/F1, missed dependencies, and Prepared-Plan Live CLI Landing Arm (B3) outcomes |
| `ESTIMATED_FROM_BYTES` | Mechanical byte-to-token conversions (`3.7 B/tok` for retrieval payloads; `(bytes + 3) / 4` for B3 context packs) |

## 2. Live Host Baseline Telemetry (`MEASURED_LIVE`)

| Signal | Value | Provenance |
|---|---:|---|
| `moon check` (full workspace) | `29.13 ms` | `MEASURED_LIVE` |
| `moon test` (full workspace) | `90.53 ms` | `MEASURED_LIVE` |
| SQLite fact store build | `8836.47 ms` (96 facts, 49 compiler edges, 186 parser edges, 233472 B) | `MEASURED_LIVE` |
| SQLite incremental 1-package update | `0.60 ms` | `MEASURED_LIVE` |
| SQLite Graph Adapter (`WITH RECURSIVE` CTE tables) | `7.23 ms` (96 graph nodes, 235 graph edges, 4 doc nodes, 65 doc edges, 430080 B, 135 live CTE queries) | `MEASURED_LIVE` |
| Production `libs/context` `shared_prefix` bytes | `9252 B` (~2501 est. tok) | `MEASURED_LIVE` / `ESTIMATED_FROM_BYTES` |
| Non-code document knowledge corpus build | `0.73 ms` (4 docs, 65 DESCRIBES edges, 81399 B) | `MEASURED_LIVE` |

## 3. Retrieval Arm Summaries (Arms A–E, `MEASURED_LIVE`)

| Arm | Lookup | Payload B (`MEASURED_LIVE`) | Shared Prefix B (`MEASURED_LIVE`) | Ret Wall ms (`MEASURED_LIVE`) | Precision | Recall | F1 | Missed Deps (mean / total) | Est Tok (`ESTIMATED_FROM_BYTES`) |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|
| **Arm A** | `ripgrep` (`rg`) + matched files | 39729.0 | 0.0 | 28.516 | 0.216 | 0.793 | 0.340 | 1.11 / 50 | 10737.7 |
| **Arm B** | `moon ide` references + 25-line windows | 5761.6 | 0.0 | 270.753 | 0.675 | 0.560 | 0.612 | 2.33 / 105 | 1557.4 |
| **Arm C** | SQLite fact store + SQLite graph adapter (`WITH RECURSIVE` CTE, 2 hops) | 27924.9 | 0.0 | 3.798 | 0.204 | 0.876 | 0.330 | 0.67 / 30 | 7547.2 |
| **Arm D** | Arm C + production `libs/context` bounded context packs | 22064.0 | 9252.0 | 6.421 | 0.204 | 0.876 | 0.330 | 0.67 / 30 | 5963.7 |
| **Arm E** | Arm D + non-code document knowledge layer | 24939.0 | 9252.0 | 6.757 | 0.162 | 0.950 | 0.277 | 0.22 / 10 | 6740.8 |

## 4. Paired Retrieval Contrasts (`MEASURED_LIVE`, Task-Clustered 95% Bootstrap CI)

| Contrast | Delta Payload B (95% CI) | Delta Wall ms (95% CI) | Delta Precision | Delta Recall (95% CI) | Delta Missed Deps |
|---|---:|---:|---:|---:|---:|
| `moon_ide_vs_ripgrep` (B vs A) | -33967.4 [-42987.1, -24448.4] | 242.237 [168.873, 308.038] | 0.4584 | -0.2324 [-0.4250, -0.0444] | 1.222 |
| `sqlite_graph_adapter_vs_moon_ide` (C vs B) | 22163.3 [13912.4, 29697.9] | -266.955 [-330.881, -194.071] | -0.4711 | 0.3157 [0.1861, 0.4380] | -1.667 |
| `context_packs_vs_sqlite_graph_adapter` (D vs C) | -5860.9 [-10439.8, -727.7] | 2.624 [1.257, 4.191] | 0.0000 | 0.0000 [0.0000, 0.0000] | 0.000 |
| `knowledge_layer_vs_context_packs` (E vs D) | 2875.0 [2613.6, 3051.0] | 0.335 [0.152, 0.573] | -0.0417 | 0.0741 [0.0000, 0.1852] | -0.444 |
| `context_packs_vs_ripgrep` (D vs A) | -17665.0 [-26803.1, -8916.3] | -22.095 [-24.652, -19.308] | -0.0127 | 0.0833 [-0.0280, 0.1852] | -0.444 |
| `knowledge_layer_vs_ripgrep` (E vs A) | -14790.0 [-23839.5, -6126.8] | -21.760 [-24.406, -18.943] | -0.0543 | 0.1574 [0.0000, 0.3426] | -0.889 |

## 5. Prepared-Plan Live CLI Landing Arm (B3)

- **Scope & Disclosure**: Measures deterministic end-to-end `agentic context build -> propose -> validate -> commit` landing throughput, context pack bytes, and fail-closed stale-read rejection on the 9 canonical LedgerFlow tasks using prepared semantic edit plans. Stochastic live-LLM agent task completion, autonomous patch synthesis, per-approach agent landing rates, and multi-turn token spend are not measured here and require an external model driver outside deterministic CI.
- **Landed**: **9 / 9** (`land_rate = 100.0%`)
- **Negative Control (`NEG_stale_read_set`, `stale_read_set`)**: rejected=`true` (`propose_ok=true`, `landed=false`, `status=conflict`, `conflict_reason=stale_read_set_at_base`, `head_unchanged=true`, `2963.4 ms`)
- **Aggregate**: mean context `19508.8 B` (`~4877.7 est. tok` at `(bytes + 3) / 4`), mean wall `4740.7 ms` (`total = 42666.3 ms`)

| Task | Target | Op | Context B | Est Tok | Context ms | Propose ms | Validate ms | Commit ms | Total ms | Verdict | Evidence ID | Commit SHA |
|---|---|---|---:|---:|---:|---:|---:|---:|---:|---|---|---|
| `T1_comprehension` | `Gateway::handle_transfer` | `ReplaceFileRegion` | 27089 | 6773 | 88.0 | 446.7 | 2348.4 | 1983.6 | 4866.7 | **passed** | `ev:sha256:58cdc79f2ef2` | `f3785bebbc76` |
| `T2_local_bug_fix` | `window_start` | `ReplaceFileRegion` | 10821 | 2706 | 56.9 | 408.5 | 2387.9 | 2056.2 | 4909.4 | **passed** | `ev:sha256:435a8d95dab5` | `b8d495647df3` |
| `T3_cross_file_bug_fix` | `RateLimiter::allow` | `ReplaceFileRegion` | 18132 | 4533 | 72.5 | 402.9 | 2263.1 | 1868.5 | 4607.0 | **passed** | `ev:sha256:9baab74cad9a` | `b7f0491063aa` |
| `T4_semantic_rename` | `normalize_subject` | `ReplaceFileRegion` | 20268 | 5067 | 98.8 | 382.3 | 2376.4 | 1799.4 | 4656.8 | **passed** | `ev:sha256:900ddb689ecb` | `7309c34a7b46` |
| `T5_signature_migration` | `verify` | `ReplaceFileRegion` | 20125 | 5032 | 47.7 | 393.9 | 2239.7 | 2002.2 | 4683.5 | **passed** | `ev:sha256:1f554f68b7df` | `b93e45d5fcee` |
| `T6_dependency_upgrade` | `packages/auth` | `ReplaceBody` | 15888 | 3972 | 56.6 | 438.3 | 2248.3 | 2015.5 | 4758.7 | **passed** | `ev:sha256:dc0369553016` | `d4d011cbaebd` |
| `T7_proof_repair` | `Ledger::post` | `ReplaceFileRegion` | 16029 | 4008 | 108.2 | 450.5 | 2309.4 | 1993.6 | 4861.6 | **passed** | `ev:sha256:83d84b97c19b` | `1a241b187727` |
| `T8_resource_cancellation_bug` | `Gateway::handle_transfer` | `ReplaceFileRegion` | 27101 | 6776 | 92.3 | 388.1 | 2462.9 | 1709.8 | 4653.1 | **passed** | `ev:sha256:ffa74571e720` | `3fe808fa57ab` |
| `T9_specification_change` | `verify` | `ReplaceFileRegion` | 20126 | 5032 | 103.1 | 403.7 | 2311.2 | 1851.6 | 4669.5 | **passed** | `ev:sha256:f534a0eec45f` | `6b84f86fe909` |
| **Mean / Aggregate** | `9/9 landed` | — | 19508.8 | 4877.7 | 80.5 | 412.7 | 2327.5 | 1920.0 | 4740.7 | **100.0%** | — | — |
