# Selûne Paired A–G Benchmark & E2E Verification Suite (Sec 19 & 20)

This directory contains the hardened end-to-end beta verifier (`e2e_beta_verify.py`) and blinded paired A–G benchmark harness (`tasks.py`, `arms.py`, `stats.py`, `runner.py`) for the **Selûne** MoonBit Agentic Programming Platform against `beta-app/ledgerflow` (7 MoonBit packages + external `held_out_tests`).

## Strict Provenance Contract

Every emitted metric in `reports/benchmark-results.json` and `reports/BENCHMARK-REPORT.md` carries an explicit provenance tag (`METRIC_PROVENANCE` in `stats.py`):

- **`MEASURED_LIVE`**: Directly observed on this host via live `moon check`, `moon test`, `moon ide`, `rg`, SQLite fact store (`libs/facts`), production `libs/context/bridge/context_engine.py::build_context_pack`, production `libs/knowledge/bridge/graphify_adapter.py`, and `libs/export` Cypher export.
- **`SENSITIVITY_MODEL`**: Analytical cost/acceptance/fleet projections computed from transparent unit cost weights (`SENSITIVITY_PROFILES`) on top of live retrieval payloads. Reported strictly as sensitivity analyses, never as measured LLM production outcomes.
- **`NOT_MEASURED_OFFLINE`**: Arm F live Neo4j Bolt query latency when no Neo4j instance is explicitly configured via `SELUNE_NEO4J_URI`. Never extrapolated or fabricated offline.

## Blinded Design & Statistical Guarantees

- **Blinded retrieval (`tasks.py`)**: All retrieval arms receive only `TaskQuery` (zero gold-label fields). Ground-truth reference sets in `BenchmarkTask` are read exclusively by the independent post-retrieval scorer.
- **Process-independent seeds (`stats.py`)**: All PRNG seeds are derived via 64-bit SHA-256 (`stable_seed`), invariant across `PYTHONHASHSEED`.
- **Task-clustered paired bootstrap**: Resamples whole `task_id` clusters with replacement (`B = 2000`) over strictly matched `(workload, task_id, seed)` pairs; raises `ValueError` on duplicate or missing pairs and returns `null` CI + `INCONCLUSIVE_UNDEFINED` if any resample has zero accepted tasks.
- **Safe scratch & non-zero exit (`e2e_beta_verify.py`)**: Always creates a private `mkdtemp(prefix="selune-e2e-", dir=scratch_parent)` child and removes only that child in `finally:` (never deletes `--scratch` parent or sibling files). Works on clean source-only checkouts without `.git` and exits `0` iff `all_required_passed` is `True` across all 5 stages and surfaces.

## Usage

```bash
# Unit tests (statistical engine, blinding, strict pair validation, infinite-resample honesty)
python3 -m unittest -v benchmark/test_benchmark.py

# End-to-end platform beta verification (exits non-zero on ANY stage or surface failure)
python3 benchmark/e2e_beta_verify.py --app beta-app/ledgerflow --out reports/e2e-beta-results.json

# Paired A-G benchmark suite (5 seeds x 3 workloads x 9 tasks x 6 live arms = 810 raw trials)
PYTHONHASHSEED=0 python3 benchmark/runner.py --app beta-app/ledgerflow --workspace . --out reports/benchmark-results.json --seeds 5 --boot 2000
```
