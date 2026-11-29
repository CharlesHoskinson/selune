# Selûne Paired A–G Benchmark Report (Architecture Sec 20 / Round-2 Hardened)

**Machine-Readable Artifact**: [`reports/benchmark-results.json`](benchmark-results.json) (`schema: moonbit-benchmark-results/3`, **810 raw paired trials** preserved, `independent_seed_retrieval_timing: true`)
**Target Application**: `beta-app/ledgerflow` (7 MoonBit packages + 4 design docs; `repo_content_digest: sha256:5c0a27daa730c9a0715674a885153ac627902e1a8c2c63b7770627d5a8963a07`)
**Toolchain & Versions**: `moon 0.1.20261126`, `ripgrep 15.2.0`, `sqlite3 3.54.0`, `graphify 0.9.121`, `python3 3.14.8` (`tc:sha256:87efd65580f2458f...`)
**Reproducibility & Timing Independence**: Verified byte-identical serialized payload bytes, byte-derived token estimates, recall/precision, missed dependencies, and sensitivity decisions across `PYTHONHASHSEED=0` and `PYTHONHASHSEED=1` (`stable_seed` 64-bit SHA-256 PRNG derivation, `B = 2000` **task-clustered** bootstrap resamples over `n_clusters = 9` tasks). Every `(arm, task_id, workload, seed)` trial independently executes and times its live retrieval (zero cross-seed timing reuse across all 162 `(arm, task, workload)` groups).

---

## 1. Strict Metric Provenance Registry

Every figure in this report belongs to one of four non-interchangeable provenance classes:

| Provenance Class | Meaning | Metrics Covered |
|---|---|---|
| **`MEASURED_LIVE`** | Directly timed and byte-counted on host `muninn` executing live tools against `beta-app/ledgerflow` under blinded, query-derived `TaskQuery` inputs (zero gold-label visibility and zero fixture-specific symbol literals in retrieval arms) | `moon check`, `moon test`, per-package `moon test -p`, SQLite fact index build & 1-pkg incremental update, Graphify `0.9.121` build, OGS Cypher export, exact serialized UTF-8 `payload_bytes` & `shared_prefix_bytes`, per-seed retrieval wall/CPU ms, retrieval precision, recall, F1, missed dependencies |
| **`ESTIMATED_FROM_BYTES`** | Heuristic token counts derived mechanically from exact `MEASURED_LIVE` UTF-8 bytes at `3.7 bytes/token` (NOT exact model-tokenizer counts and containing ZERO assumed prompt-cache discounts) | `retrieval_estimated_tokens`, `shared_prefix_estimated_tokens` |
| **`SENSITIVITY_MODEL`** | Analytical prompt-cache hit assumptions (`cold_repo=0%`, `warm_repeated`/`high_source_churn=100%` of `shared_prefix`), retry/output tokens, human review, acceptance, `cost_per_accepted_cents`, Sec 20 `KEEP_IN_SENSITIVITY_MODEL` / `DROP_IN_SENSITIVITY_MODEL` decisions, and 10/100/1000-agent fleet scaling | `modeled_assumed_uncached_input_tokens`, `modeled_assumed_cached_prefix_tokens`, `cost_per_accepted_cents`, modeled acceptance/regressions, modeled validation wall time, modeled fleet scaling |
| **`NOT_MEASURED_OFFLINE`** | Excluded from live execution because no Neo4j endpoint (`SELUNE_NEO4J_URI`) responded to a live query check on this offline host (`live_queries_executed: 0`); never synthesized or extrapolated | Arm F live Neo4j query latency & Arm F vs Arm C live query contrast |

> **Scope Caution**: All live measurements come from a single 7-package MoonBit fixture (`beta-app/ledgerflow`, full `moon test` = `70.08 ms`). Serialized UTF-8 bytes (`MEASURED_LIVE`), heuristic token estimates (`ESTIMATED_FROM_BYTES`), and assumed prompt-cache reuse (`SENSITIVITY_MODEL`) are reported separately throughout.

---

## 2. Live Host Baseline Telemetry (`MEASURED_LIVE` & `ESTIMATED_FROM_BYTES`)

| Telemetry Signal | Value | Provenance | Notes |
|---|---:|---|---|
| `moon check` (full 7 packages) | **`23.51 ms`** | `MEASURED_LIVE` | Live workspace check (`rc=0`) |
| `moon test` (full 7 packages) | **`70.08 ms`** | `MEASURED_LIVE` | Live 16/16 test suite (`rc=0`) |
| Per-package `moon test -p <pkg>` | **`25.02 – 59.39 ms`** | `MEASURED_LIVE` | `cli` 25.02, `ratelimit` 38.21, `kernel` 43.97, `clock` 45.32, `ledger` 52.30, `api` 55.37, `auth` 59.39 ms |
| SQLite fact index full build | **`8,867.56 ms`** | `MEASURED_LIVE` | `96` code facts, `49` compiler-resolved (`moon ide`, generically discovered from `.mbti`) edges, `174` parser-extracted edges, `225,280 B` DB |
| SQLite incremental 1-package update | **`0.41 ms`** | `MEASURED_LIVE` | Real single-package re-parse + SQLite transaction update (`packages/api`) |
| Production `context_engine` `shared_prefix` serialized size | **`8,839 B`** | `MEASURED_LIVE` | Exact UTF-8 JSON bytes of `shared_prefix` across all 7 package `.mbti` interfaces |
| Production `context_engine` `shared_prefix` heuristic tokens | **`~2,389` est. tok** | `ESTIMATED_FROM_BYTES` | Heuristic `round(8839 / 3.7)` — NOT an exact tokenizer count; prompt-cache hit rate is modeled separately in Section 4 |
| Graphify `0.9.121` non-code corpus build | **`484.57 ms`** | `MEASURED_LIVE` | `4` Markdown docs, `36` `DESCRIBES` edges, `35,417 B` bundle |
| OGS Cypher projection export (`libs/export`) | **`0.69 ms`** | `MEASURED_LIVE` | `82,528 B` Cypher script (`neo4j_live_available: false`, `neo4j_probe_status: NOT_CONFIGURED`, `live_queries_executed: 0`) |

---

## 3. Blinded Live Retrieval Results (`MEASURED_LIVE` + `ESTIMATED_FROM_BYTES`, 135 Independent Trials / Arm)

All 6 offline-executable arms received ONLY `TaskQuery` (zero gold-label attributes, zero fixture-specific symbol literals). Every trial independently timed wall and CPU execution across all 5 seeds. Prompt-cache reuse is **not** credited in this table.

| Arm | Configuration | Payload Bytes (`MEASURED_LIVE`) | Shared Prefix Bytes (`MEASURED_LIVE`) | Est. Tokens (`B/3.7`, `ESTIMATED_FROM_BYTES`) | Retrieval Wall ms (`MEASURED_LIVE`) | Retrieval CPU ms (`MEASURED_LIVE`) | Precision | Recall | F1 | Missed Deps (135 obs) |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| **A** | `ripgrep` (`rg`) + matched files | 37,902.7 | 0.0 | 10,243.9 | 25.671 | 36.345 | 0.2178 | 0.7926 | 0.3417 | 150 |
| **B** | `moon ide` + 25-line windows | 5,761.6 | 0.0 | 1,557.4 | 305.338 | 339.855 | **0.6746** | 0.5602 | **0.6121** | 315 |
| **C** | SQLite fact store (query-derived 2-hop) | 26,249.6 | 0.0 | 7,094.4 | **0.874** | **0.847** | 0.2066 | 0.8759 | 0.3344 | 90 |
| **D** | Arm C + `context_engine` packs | 29,123.3 | 8,839.0 | 7,871.2 | 13.769 | 13.660 | 0.2066 | 0.8759 | 0.3344 | 90 |
| **E** | Arm D + Graphify `0.9.121` docs | 40,274.0 | 8,839.0 | 10,885.0 | 16.841 | 16.715 | 0.1642 | **0.9500** | 0.2800 | **30** |
| **F** | Neo4j / OGS 1.1.0 live query | *N/A* | *N/A* | *N/A* | *N/A* | *N/A* | *N/A* | *N/A* | *N/A* | **`NOT_MEASURED_OFFLINE`** (`0` live queries) |
| **G** | Full stack (Arm D + cache + replay) | 29,123.3 | 8,839.0 | 7,871.2 | 10.646 | 10.540 | 0.2066 | 0.8759 | 0.3344 | 90 |

### Pure `MEASURED_LIVE` Paired Retrieval Contrasts (Task-Clustered 95% CIs, `n_clusters = 9`)

| Contrast | Δ Payload Bytes (`MEASURED_LIVE`) [Clustered 95% CI] | Δ Est. Tokens (`ESTIMATED_FROM_BYTES`) [Clustered 95% CI] | Δ Retrieval Wall ms (`MEASURED_LIVE`) [Clustered 95% CI] | Δ Recall [Clustered 95% CI] | Δ Precision |
|---|---:|---:|---:|---:|---:|
| **B vs A** (`moon ide` vs `rg`) | `-32,141.1` `[-41,231.2, -23,189.5]` | `-8,686.4` `[-10,990.6, -6,348.5]` | `+279.667` `[+198.403, +346.397]` | `-0.2324` `[-0.4158, -0.0277]` | `+0.4568` |
| **C vs B** (SQLite facts vs `moon ide`) | `+20,488.0` `[+13,593.3, +27,430.5]` | `+5,537.0` `[+3,656.9, +7,296.9]` | **`-304.463`** `[-369.613, -224.945]` | **`+0.3157`** `[+0.1787, +0.4389]` | `-0.4680` |
| **D vs C** (Context Packs vs raw SQLite) | `+2,873.8` `[+111.5, +5,403.0]` | `+776.8` `[+82.0, +1,436.6]` | `+12.895` `[+9.315, +16.236]` | `0.0000` `[0.0000, 0.0000]` | `0.0000` |
| **E vs D** (Graphify vs Context Packs) | `+11,150.7` `[+8,412.1, +13,511.0]` | `+3,013.8` `[+2,291.7, +3,614.6]` | `+3.072` `[+1.992, +4.123]` | `+0.0741` `[0.0000, +0.1852]` | `-0.0424` |
| **G vs D** (Full Stack vs Context Packs) | `0.0` `[0.0, 0.0]` | `0.0` `[0.0, 0.0]` | `-3.124` `[-4.811, -1.529]` | `0.0000` `[0.0000, 0.0000]` | `0.0000` |
| **G vs A** (Full Stack vs `rg` baseline) | **`-8,779.3`** `[-17,523.1, -572.3]` | **`-2,372.7`** `[-4,815.7, -179.7]` | **`-15.025`** `[-18.056, -12.082]` | `+0.0833` `[-0.0278, +0.1945]` | `-0.0111` |

**Key `MEASURED_LIVE` Observations**:
1. **SQLite Fact Store (Arm C)** cuts live retrieval latency from `305.338 ms` (`moon ide`, Arm B) and `25.671 ms` (`rg`, Arm A) down to **`0.874 ms`** while raising live recall from `56.02%` (Arm B) and `79.26%` (Arm A) to **`87.59%`** (`C vs B` recall `+31.57 pp`, clustered 95% CI strictly positive) using purely query-derived SQL with zero fixture-specific symbol literals.
2. **Production Context Packs (Arm D)** serialize **`29,123.3 B`** (`+2,873.8 B`, heuristic `+776.8` est. tokens over raw SQLite `26,249.6 B`) because they wrap facts in the structured Draft 2020-12 pack envelope and separate an **`8,839.0 B`** (`~2,389` est. tokens) `shared_prefix` block. Any uncached-token reduction from reusing that `8,839.0 B` prefix is **not** measured live and is evaluated exclusively under explicit prompt-cache hit assumptions in Section 4 (`SENSITIVITY_MODEL`).
3. **Graphify `0.9.121` (Arm E)** lifts live recall to **`95.00%`** (cutting missed dependencies from `90` to `30` by recovering non-code ADRs/runbooks via `DESCRIBES` edges), adding **`+11,150.7 B`** (`+3,013.8` est. tokens) across all tasks.
4. **Full Stack vs Ripgrep (`G vs A`)** achieves a statistically significant `MEASURED_LIVE` reduction in BOTH serialized payload bytes (`-8,779.3 B`, clustered 95% CI `[-17,523.1, -572.3]`) and retrieval wall latency (`-15.025 ms`, clustered 95% CI `[-18.056, -12.082]`) while reducing missed dependencies by 40% (`150 -> 90`).

---

## 4. Analytical Cost, Assumed Prompt-Cache Split & Sec 20 Decision Rule (`SENSITIVITY_MODEL`)

> **Provenance Warning**: All values in Sections 4–6 are **`SENSITIVITY_MODEL`** outputs derived from live retrieval bytes plus transparent analytical assumptions:
> - **Assumed prompt-cache policy**: `cold_repo` = `0%` prefix cache hit; `warm_repeated` and `high_source_churn` = `100%` cache hit on the `8,839 B` (`~2,389` est. tok) `shared_prefix` for Arms D, E, and G (yielding an average `1,592.7` assumed cached prefix tokens across the 3 equal-weight workloads).
> - **Unit cost weights (`balanced`)**: `$0.003/1k` uncached input, `$0.0003/1k` cached prefix, `$0.015/1k` output, `$0.0001/s` wall-only compute, `$1.50/min` review. These are NOT live LLM billing logs.

### Per-Arm Sensitivity Summary (`balanced` profile, task-clustered 95% CI)

| Arm | Assumed Uncached Est. Tok (`SENSITIVITY_MODEL`) | Assumed Cached Prefix Est. Tok (`SENSITIVITY_MODEL`) | Modeled Cost / Accepted (¢) | Clustered 95% CI (¢) | Modeled Accepted Rate | Regressions | Evidence Cache Hit Rate | Clean Replays / Raw Conflicts |
|---|---:|---:|---:|---|---:|---:|---:|---:|
| **A** | 10,243.9 | 0.0 | 204.62¢ | `[146.69¢, 289.11¢]` | 89.63% | 11 | 0.0% | 0 / 12 |
| **B** | 1,557.4 | 0.0 | 219.39¢ | `[129.63¢, 348.53¢]` | 65.93% | 45 | 0.0% | 0 / 12 |
| **C** | 7,094.4 | 0.0 | 137.93¢ | `[82.69¢, 215.88¢]` | 91.85% | 11 | 0.0% | 0 / 12 |
| **D** | 6,278.6 | 1,592.7 | 137.10¢ | `[80.85¢, 211.73¢]` | 91.85% | 11 | 0.0% | 0 / 12 |
| **E** | 9,292.3 | 1,592.7 | 125.74¢ | `[75.07¢, 185.32¢]` | 100.00% | 0 | 0.0% | 0 / 12 |
| **F** | *N/A* | *N/A* | *N/A* | *N/A* | *N/A* | *N/A* | *N/A* | **`NOT_MEASURED_OFFLINE`** |
| **G** | 6,278.6 | 1,592.7 | **66.47¢** | `[47.09¢, 95.78¢]` | 91.85% | 11 | 40.21% *(60.32% warm)* | **12 / 0** |

### Sec 20 Pairwise Layer Decisions (Task-Clustered 95% CI, `n_clusters = 9`, `undefined_resamples = 0`)

| Contrast | Provenance | Δ Cost / Accepted (¢) | % Change | Clustered 95% CI (¢) | Decision | 4-Profile Sensitivity (`bal/tok/lat/rev`) |
|---|---|---:|---:|---|---|---|
| **B vs A** (`moon ide` vs `rg`) | `SENSITIVITY_MODEL` | `+14.77¢` | `+7.22%` | `[-29.87¢, +88.56¢]` | **`DROP_IN_SENSITIVITY_MODEL`** | `DROP / DROP / DROP / DROP` |
| **C vs B** (SQLite facts vs `moon ide`) | `SENSITIVITY_MODEL` | **`-81.46¢`** | `-37.13%` | `[-153.08¢, -39.32¢]` | **`KEEP_IN_SENSITIVITY_MODEL`** | `KEEP / KEEP / KEEP / KEEP` |
| **D vs C** (Context Packs vs raw SQLite) | `SENSITIVITY_MODEL` | **`-0.83¢`** | `-0.60%` | `[-1.56¢, -0.22¢]` | **`KEEP_IN_SENSITIVITY_MODEL`** | `KEEP / KEEP / KEEP / KEEP` |
| **E vs D** (Graphify vs Context Packs) | `SENSITIVITY_MODEL` | `-11.36¢` | `-8.28%` | `[-41.68¢, +2.82¢]` | **`DROP_IN_SENSITIVITY_MODEL`** | `DROP / DROP / DROP / DROP` |
| **G vs D** (Full Stack vs Context Packs) | `SENSITIVITY_MODEL` | **`-70.63¢`** | `-51.51%` | `[-121.34¢, -33.99¢]` | **`KEEP_IN_SENSITIVITY_MODEL`** | `KEEP / KEEP / KEEP / KEEP` |
| **G vs A** (Full Stack vs `rg` baseline) | `SENSITIVITY_MODEL` | **`-138.14¢`** | **`-67.51%`** | `[-194.00¢, -98.38¢]` | **`KEEP_IN_SENSITIVITY_MODEL`** | `KEEP / KEEP / KEEP / KEEP` |
| **F vs C** (Neo4j live query vs SQLite) | **`NOT_MEASURED_OFFLINE`** | *N/A* | *N/A* | *N/A* | **`NOT_MEASURED_OFFLINE`** | *Not evaluated offline (`0` live queries)* |

---

## 5. Workload Breakdown & Component Ablations

### Workload Breakdown (Serialized Bytes `MEASURED_LIVE` | Assumed Cache Split & Cost `SENSITIVITY_MODEL`)

| Workload | Arm A (`bytes` / `est tok` / `model ¢`) | Arm C (`bytes` / `est tok` / `model ¢`) | Arm D (`bytes` / assumed `uncached/cached` tok / `model ¢`) | Arm E (`bytes` / `est tok` / `model ¢`) | Arm G (`bytes` / assumed `uncached/cached` tok / `model ¢` / cache hit) |
|---|---|---|---|---|---|
| `cold_repo` | 37,903 B / 10,243.9 / 188.72¢ | 26,250 B / 7,094.4 / 127.12¢ | 29,123 B / 7,871.2 / 0.0 / 127.84¢ | 40,274 B / 10,885.0 / 115.55¢ | 29,123 B / 7,871.2 / 0.0 / **68.42¢** / 0.0% |
| `warm_repeated` | 37,903 B / 10,243.9 / 179.94¢ | 26,250 B / 7,094.4 / 121.12¢ | 29,123 B / 5,482.2 / 2,389.0 / 119.88¢ | 40,274 B / 10,885.0 / 114.22¢ | 29,123 B / 5,482.2 / 2,389.0 / **63.23¢** / 60.32% |
| `high_source_churn` | 37,903 B / 10,243.9 / 250.91¢ | 26,250 B / 7,094.4 / 167.07¢ | 29,123 B / 5,482.2 / 2,389.0 / 165.11¢ | 40,274 B / 10,885.0 / 147.46¢ | 29,123 B / 5,482.2 / 2,389.0 / **67.97¢** / 60.32% |

### Component Ablations (`SENSITIVITY_MODEL`, task-clustered 95% CI)

| Ablation | Ref | Ablated Cost (¢) | Δ vs Ref (¢) | Clustered 95% CI (¢) | Decision (`bal/tok/lat/rev`) | Honest Interpretation |
|---|---|---:|---:|---|---|---|
| `no_compiler_facts` | G | 86.65¢ | `-20.18¢` (`-23.28%`) | `[-48.05¢, -2.65¢]` | `KEEP` (`K/D/K/K`) | Removing SQLite facts drops live recall `87.59% -> 56.02%` & raises wall latency `10.6ms -> 305.3ms` |
| `no_replay` | G | 74.35¢ | `-7.88¢` (`-10.60%`) | `[-13.89¢, -1.97¢]` | `KEEP` (`K/K/K/K`) | Removing semantic replay turns 12 concurrent clean replays into raw merge conflicts |
| `no_context_packs` | G | 67.10¢ | `-0.62¢` (`-0.93%`) | `[-1.29¢, -0.07¢]` | `KEEP` (`K/K/K/K`) | Savings depend on the modeled warm prompt-cache hit assumption (`100%` hit on `8,839 B` `shared_prefix`); cold-repo cost is `+0.72¢` higher |
| `no_interface_body_digests` | G | 66.48¢ | `-0.0008¢` (`-0.0%`) | `[-0.0010¢, -0.0006¢]` | `KEEP` (`K/K/K/K`) | Negligible dollar delta on a `70ms` 7-package fixture; structural benefit scales with repo size |
| `no_evidence_cache` | G | 66.47¢ | **`+0.0004¢`** (`+0.0%`) | `[+0.0000¢, +0.0008¢]` | **`DROP`** (`D/D/D/D`) | **Honest small-repo finding**: full `moon test` is only `70.08ms` on 7 tiny packages, so per-package test dispatch (`~160ms` across 3–4 affected pkgs) exceeds a single workspace run |
| `no_knowledge_layer` | E | 137.10¢ | `-11.36¢` (`-8.28%`) | `[-41.68¢, +2.82¢]` | **`DROP`** (`D/D/D/D`) | Clustered 95% CI crosses zero across the 9 tasks; keep Graphify strictly opt-in |

---

## 6. Fleet Concurrency Scaling (`SENSITIVITY_MODEL`)

Anchored on measured single-run validation latency (`full_val = 0.0936 s`, `avg_pkg_val = 0.0457 s`, 7 package seams, assumed replay rate `0.92`):

| Agents | Serial Git: Commits/hr | Serial Git: Abort Rate | Serial Git: p95 Queue (ms) | Arm G Queue: Commits/hr | Arm G Queue: Abort Rate | Arm G Queue: p95 Queue (ms) | Arm G Cache Hit |
|---:|---:|---:|---:|---:|---:|---:|---:|
| **10** | 3,027.9 | 0.0% | 93.6 | 3,026.7 | 0.0% | 186.9 | 81.86% |
| **100** | 30,033.1 | 0.0% | 93.6 | 30,852.4 | 1.5% | 213.7 | 80.36% |
| **1,000** | 16,727.8 | **56.51%** | **141,988.0** | **278,639.6** | **1.00%** | **782.0** | 80.61% |

---

## 7. Grounded Architectural Recommendations

1. **Default Core (`MEASURED_LIVE` supported)**: Compiler-derived SQLite fact store (`0.874 ms` query, `0.41 ms` 1-pkg incremental update, `87.59%` recall vs `56.02%` Arm B and `79.26%` Arm A, `-8,779.3 B` serialized payload vs ripgrep in Arm G) + production `edit_engine` semantic replay + bwrap verification.
2. **Structured Context Packs (`libs/context`) — Conditional on Prompt-Cache Support**: On `MEASURED_LIVE` serialized payload bytes alone, the Draft 2020-12 pack envelope adds `+2,873.8 B` (`+776.8` est. tokens) and `+12.895 ms` over raw SQLite JSON while structuring `8,839 B` (`~2,389` est. tokens) into a deterministic `shared_prefix`. Cost savings in Section 4 (`-0.83¢` `D vs C`) hold **only** when the LLM provider caches that prefix across warm/churn turns; enable prefix-split packs when provider prompt caching is active, or raw SQLite facts on cold single-shot calls.
3. **Graphify Knowledge Layer (`libs/knowledge`) — Keep Strictly Opt-In**: Improves live recall on doc-dependent tasks (`87.59% -> 95.00%`, cutting missed dependencies `90 -> 30`), but adds `+11,150.7 B` (`+3,013.8` est. tokens) across all tasks and fails the Sec 20 task-clustered CI gate (`[-41.68¢, +2.82¢]` crosses zero). Never place in the default commit path.
4. **Neo4j / OGS Live Query (Arm F) — Strictly Optional / `NOT_MEASURED_OFFLINE`**: Offline Cypher export is fast (`0.69 ms`, `82,528 B`), but zero live Neo4j requests ran offline (`SELUNE_NEO4J_URI` unset). Arm F remains `NOT_MEASURED_OFFLINE` until evaluated against a live Neo4j server.
5. **Evidence Cache Scaling Note**: While essential for deduplication at fleet concurrency and large workspaces, on tiny 7-package workspaces (`70.08 ms` full `moon test`) single-shot workspace tests beat per-package dispatch — multi-package batching should fall back to single workspace test execution when total suite runtime is sub-second.
