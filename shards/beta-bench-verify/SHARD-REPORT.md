# Shard Report — `@beta-bench-verify` (Iteration 2: Astra Audit Wave A)

## Scope & Owned Paths
- `beta-app/ledgerflow/` (7 MoonBit packages + external immutable `held_out_tests/` + 4 docs)
- `benchmark/` (`e2e_beta_verify.py`, `tasks.py`, `stats.py`, `arms.py`, `runner.py`, `test_benchmark.py`, `README.md`)
- `reports/` (`BETA-TEST-REPORT.md`, `BENCHMARK-REPORT.md`, `e2e-beta-results.json`, `benchmark-results.json`)
- `shards/beta-bench-verify/SHARD-REPORT.md`

## Remediations Completed (Astra Round 1 Findings)

| Finding | Summary of Fix | Verification Proof |
|---|---|---|
| **`P0-16` / `F04`** | Added `packages/ledger/kernel/{kernel_spec.mbtp,kernel.mbt}` proving finite 64-bit checked arithmetic (`checked_add_i64`, `checked_neg_i64`, `apply_delta`, `is_balanced_pair`, `apply_balanced_step`, `apply_posting_pair`) and wired directly into `packages/ledger/ledger.mbt` (rejecting `(min_i64, min_i64)` and `max_i64 + 1` atomically) | `moon prove --frozen packages/ledger/kernel`: **6/6 goals proved, 0 timeouts** under default prelude (`309.32 ms`) AND **6/6 goals proved, 0 timeouts** under `prelude_proof_machine_int` (`341.25 ms`) |
| **`P1-13` / `R02`** | Made `Entry.postings` private with defensive input/output copying (`Entry::postings_copy`, `Ledger::entries_snapshot`), exact `BigInt` entry zero-sum & `trial_balance_exact()`, pre-staged overflow check before mutating accounts | `moon check --frozen --deny-warn` (0 err/warn), `moon test --frozen` **16/16 wasm & 16/16 native**, `held_out_tests` **20/20 PASS** |
| **`P1-12` / `R03`** | Replaced unkeyed `sig:<hex>` with real keyed `@crypto.hmac(@crypto.SHA256::new(), ...)`, private `SigningKey` (`>=16` UTF-8 bytes), constant-time `ct_equal_ascii`, duplicate-claim & `Int64`-overflow parser rejection, and explicit trusted-clock expiry (`verify(key, token, clock)`) on distributable `beta-app/ledgerflow` | Unit tests + `held_out_tests` verify wrong-key rejection, expiry boundaries (`exp-1`, `exp`, `exp+1`), and live `moon run packages/cli` prints `expired_rejected=true` |
| **`P1-14` / `R05`** | Replaced truncating integer refill with fractional `remainder_milli` `[0..999]` + exact `@bigint.BigInt` arithmetic, added `PermanentlyDenied(Int64)` when `cost > capacity` or `refill_per_sec == 0` with empty bucket, replaced static `WallClock` with honest `FixedEpochClock` | `packages/ratelimit/ratelimit_test.mbt` & `held_out_tests` verify fractional accumulation, huge-delta overflow safety, and permanent denial |
| **`P0-19` / `R06`** | `e2e_beta_verify.py` and `runner.py` create a private `mkdtemp(prefix="selune-...", dir=scratch_parent)` child and remove ONLY that child in `finally:` — never deleting `--scratch` parent or sibling files | Verified `sentinel.txt` inside `--scratch` remained intact after BOTH passing (`rc=0`) and failing (`--inject-failure mcp`, `rc=1`) E2E runs |
| **`P0-20` / `R10`, `R12`** | Strict `all_required_passed` aggregate across ALL 5 stages and ALL 5 Stage-4 surfaces (plugins, 10/10 CLI, MCP 17 tools + allowlist escape `-32020`, `edit_engine` snapshot `52 defs / 37 files`, `cells_ctl` hook veto + reclaim protection); returns exit `0` iff `all_required_passed` else `1` | Live run: `ALL_REQUIRED_PASSED=True`, `rc=0`; `--inject-failure mcp`: `ALL_REQUIRED_PASSED=False`, `rc=1` |
| **`P1-18` / `R11`** | Stage 2 uses production `edit_engine` (`build_workspace_snapshot`, `apply_plan_to_repo`, `replay_plan_onto_repo`); Stage 1 isolates pre-clock fixture in scratch, checks full-pack `held_out_tests` isolation, uses Wave B signed `PersistentEvidenceCache` + `reviewer_keyring`; Stage 0 enforces Draft 2020-12 schema validation, decodes SCIP protobuf wire counts (`7 docs, 79 symbols, 79 occurrences`), verifies `held_out_tests` SHA-256 immutability; Stage 4 explicitly scopes plugin checks as elementary structural checks only | `reports/e2e-beta-results.json` (`schema: moonbit-beta-test-results/2`, all 5 stages `passed: true`, 8/8 independent faults `passed: true`) |
| **`P1-19` / `R15`** | Source-only copy (`ignore=.git, _build, .mooncakes, .agentic`) + scratch `git init` in `e2e_beta_verify.py` | Verified clean source-only checkout without `.git` passed all 5 stages with `rc=0` (`ALL_REQUIRED_PASSED=True`) |
| **`P1-15`, `P1-16`, `P1-17` (`R07`–`R09`)** | Blinded `TaskQuery` (zero gold labels) vs post-retrieval scorer; real production `context_engine.py` & `graphify_adapter.py`; Arm B real 25-line windows; Arm C labeled `compiler_resolved` vs `parser_extracted` edges + `0.55 ms` 1-pkg incremental update; Arm F honest `NOT_MEASURED_OFFLINE`; SHA-256 `stable_seed`, strict pair validation, honest `INCONCLUSIVE_UNDEFINED` on zero-accepted resamples (no `1e9`), task-clustered paired bootstrap (`n_clusters=9`, `B=2000`), wall-only compute billing, explicit `G vs A` contrast, all `810` raw paired trials saved, explicit `MEASURED_LIVE` vs `SENSITIVITY_MODEL` vs `NOT_MEASURED_OFFLINE` provenance tags | `benchmark/test_benchmark.py` **13/13 PASS**; `runner.py` verified identical across `PYTHONHASHSEED=0` & `PYTHONHASHSEED=1` (`REPRODUCIBILITY_HASHSEED_0_VS_1=PASS`); honest `no_evidence_cache` small-repo finding & `Graphify` `DROP_IN_SENSITIVITY_MODEL` reported in `reports/BENCHMARK-REPORT.md` |

## Exact Verification Counts & Exit Codes
- `beta-app/ledgerflow` (`HEAD 97f0ebe75cf5fd77f898fcac2994bd6e3e88239c`, zero AI attribution):
  - `moon check --frozen --deny-warn`: **PASS (`rc=0`, 0 errors, 0 warnings)**
  - `moon test --frozen` (`wasm` / `native`): **16/16 PASS (`rc=0`)** / **16/16 PASS (`rc=0`)**
  - `held_out_tests` `moon test --frozen`: **20/20 PASS (`rc=0`)**
  - `moon prove --frozen packages/ledger/kernel`: **6/6 PASS (`rc=0`, default)** & **6/6 PASS (`rc=0`, `prelude_proof_machine_int`)**
  - `moon run packages/cli`: **PASS (`rc=0`)**
- `benchmark/test_benchmark.py`: **13/13 PASS (`rc=0`)**
- `benchmark/e2e_beta_verify.py`:
  - Live `beta-app/ledgerflow` + sibling `sentinel.txt`: **5/5 stages PASS, 8/8 faults PASS, `rc=0`**, `sentinel.txt` intact
  - Clean source-only checkout (no `.git`): **5/5 stages PASS, `rc=0`**
  - `--inject-failure mcp`: **`ALL_REQUIRED_PASSED=False`, `rc=1`**, `sentinel.txt` intact
- `benchmark/runner.py`: **810 paired trials, `rc=0`**, `PYTHONHASHSEED=0` vs `1` exact reproducibility **PASS**
