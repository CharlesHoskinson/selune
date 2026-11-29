# Selûne (MoonBit Agentic Platform) — End-to-End Beta-Test Report (Iteration 2)

**Provenance**: `MEASURED_LIVE` (all checks executed directly on host `muninn` under capped `systemd-run` memory scopes)
**Target Application**: `beta-app/ledgerflow` (7 MoonBit packages + external immutable `held_out_tests/` + 4 design docs)
**Machine-Readable Results**: [`reports/e2e-beta-results.json`](e2e-beta-results.json) (`schema: moonbit-beta-test-results/2`)
**Toolchain Lock Digest**: `tc:sha256:87efd65580f2458f820b11e4438c47e16b0360236e11422cca2c0b9b32313a41` (`moon 0.1.20261126`)

---

## 1. Executive Summary

| Verification Gate | Result | Exit Code / Evidence |
|---|---|---|
| `beta-app/ledgerflow` `moon check --frozen --deny-warn` | **PASS** | 0 errors, 0 warnings across 7 packages |
| `beta-app/ledgerflow` `moon test --frozen` (`wasm` & `native`) | **PASS** | 16/16 PASS (`wasm`), 16/16 PASS (`native`) |
| `packages/ledger/kernel` `moon prove` (default prelude) | **PASS** | 6/6 goals proved, 0 timeouts (`309.32 ms`) |
| `packages/ledger/kernel` `moon prove` (`prelude_proof_machine_int`) | **PASS** | 6/6 goals proved, 0 timeouts (`341.25 ms`) |
| External immutable `held_out_tests/` (`moon test --frozen`) | **PASS** | 20/20 PASS (`sha256:1c0c7017...e6d9d` verified immutable) |
| CLI demo (`moon run packages/cli`) | **PASS** | `tx1_ok=true`, `tx1_idempotent=true`, `tx2_ok=true`, `cash_bal_ok=true`, `expired_rejected=true`, `trial_balance=0`, `conservation=true` |
| **E2E Stage 0**: Indexing, 3× `.mbti`, Draft 2020-12 shards, OGS 1.1.0, Neo4j Cypher, decoded SCIP protobuf, Graphify 0.9.121 | **PASS** | 7 shards, 79 decoded SCIP symbols/occurrences (`20,579 B`), 22 Graphify `DESCRIBES` edges |
| **E2E Stage 1**: Worked Example A (`verify(token)` -> `verify(token, clock)`) in isolated scratch fixture | **PASS** | Full-pack `held_out_tests` leak scan clean, Wave B signed cache + reviewer keyring approval, SARIF 2.1.0 |
| **E2E Stage 2**: Worked Example B (concurrent `Rename` + `ReplaceBody` via **production `edit_engine`**) | **PASS** | Raw `git apply` fails (`rc=1`), production `replay_plan_onto_repo` succeeds (`replayed`), 3/3 untouched pkgs cache `hit` |
| **E2E Stage 3**: All 8 Independent Fault Injections (Sec 19A) | **PASS** | **8 / 8 PASS** (independent F2 fixture, bwrap F5 timeout, F6 weakening block, F7 quarantine, F8 fail-open) |
| **E2E Stage 4**: Plugins (structural), CLI (10/10), MCP (17 tools + allowlist escape block), `edit_engine` snapshot, `cells_ctl` | **PASS** | All 5 surfaces strictly gated (`all_required_passed: true`) |
| **Live E2E Run** (with sibling `sentinel.txt` in `--scratch`) | **PASS** | Exit code `0`, `sentinel.txt` intact after cleanup |
| **Clean Source-Only Distribution Checkout** (no `.git`, no `_build`, no `.mooncakes`, no `.agentic`) | **PASS** | All 5 stages PASS, exit code `0` |
| **Fail-Closed Gate Probe** (`--inject-failure mcp`) | **PASS** | `all_required_passed: false`, exit code **`1`**, `sentinel.txt` intact |

---

## 2. Hardened `beta-app/ledgerflow` Architecture & Security Fixes (Iteration 2)

All Round-1 audit findings on `beta-app/ledgerflow` (`P0-16`/`F04`, `P1-12`/`R03`, `P1-13`/`R02`, `P1-14`/`R05`) were remediated directly in source and verified across compiler checks, dual-prelude `moon prove`, unit tests, and external `held_out_tests`:

1. **Checked 64-Bit Ledger Kernel & Machine-Int Proofs (`P0-16` / `F04`, `P1-13` / `R02`)**:
   - `packages/ledger/kernel/{kernel_spec.mbtp,kernel.mbt}` defines overflow-checked 64-bit arithmetic (`checked_add_i64`, `checked_neg_i64`, `apply_delta`, `is_balanced_pair`, `apply_balanced_step`, `apply_posting_pair`) with explicit bounds predicates (`add_in_range`, `neg_in_range`, `exact_balanced_pair`, `positive_transfer`, `conservation_zero`).
   - Verified with **6/6 goals proved and 0 timeouts** under BOTH default `prelude_proof` and `MOON_PROVE_PRELUDE_OVERRIDE=~/.moon/lib/prelude_proof_machine_int`.
   - Explicitly rejects `(-9223372036854775808, -9223372036854775808)` (whose wrapping sum is `0` under 2's-complement `Int64`!) and `Int64.max_value + 1` via pre-staged balance validation before mutating any account (`Err(ArithmeticOverflow)` with zero partial state mutation).
   - `Entry.postings` is now private; `Ledger::post` clones incoming postings, `Entry::postings_copy()` and `Ledger::entries_snapshot()` return defensive copies (journal immutability verified in `ledger_test.mbt` and `held_out_tests`), and `trial_balance_exact()` sums in exact `moonbitlang/core/bigint`.
2. **Keyed HMAC-SHA256 Auth & Trusted-Clock Expiry on Distributable Path (`P1-12` / `R03`)**:
   - `packages/auth/auth.mbt` replaces the unkeyed `sig:<hex>` checksum with real `@crypto.hmac(@crypto.SHA256::new(), ...)` bound to a private `SigningKey` (`>= 16` UTF-8 bytes; rejects weak keys with `WeakSigningKey`), constant-time ASCII verification (`ct_equal_ascii`), strict duplicate-field and `Int64`-overflow rejection, and explicit trusted-clock expiry (`verify(key, token, clock)`).
3. **Overflow-Safe Fractional Rate Limiter & Honest Clock Types (`P1-14` / `R05`)**:
   - `packages/clock/clock.mbt` uses saturating `FakeClock` and replaces the misleading static `WallClock` with an explicit `FixedEpochClock`.
   - `packages/ratelimit/ratelimit.mbt` retains sub-token fractional refill (`remainder_milli` in `[0..999]`), computes refills and retry delays in exact `@bigint.BigInt` (zero overflow, zero truncation loss), and returns `PermanentlyDenied(cost)` whenever `cost > capacity` or `refill_per_sec == 0` with insufficient balance.

---

## 3. Stage-by-Stage E2E Verification Details

### Stage 0 — Build, Dual-Prelude Proofs, Indexing, Schema Validation & Exports
- **3× Reproducible `.mbti` Interfaces**: Byte-identical across 3 consecutive `moon info` invocations (`mbti_bundle_sha256: b97325624069f1e457bca689da4ce78dd34d228a96c0952b4a4120d75befbf62`).
- **Draft 2020-12 Fact Store & Manifest**: Wrote 7 package shards (`libs/facts/tools/fact_store.py`) and published manifest `man:sha256:71d82161624a1f90...`, all validated strictly against `schemas/moonbit-source-facts.v1.schema.json` and `schemas/moonbit-graph-manifest.v1.schema.json`.
- **External Exports**:
  - **OGS 1.1.0**: `validate_ogs.py` exited `0`; Neo4j Cypher projection emitted `139,164 B`.
  - **SCIP Protobuf Wire Decoding**: Decoded `20,579 B` binary `.scip` directly from wire format — **7 documents, 79 symbols, 79 occurrences**.
  - **Graphify `0.9.121`**: Ingested 4 non-code Markdown design docs producing 22 `DESCRIBES` (`llm_inferred`) edges strictly separated from compiler facts.

### Stage 1 — Worked Example A (Isolated Pre-Clock Fixture Migration)
- Built a self-contained pre-clock fixture inside the private scratch child so distributable `beta-app/ledgerflow` always ships hardened with expiry enforcement.
- Live `moon ide find-references --json` resolved 3 cross-package call sites; production `libs/context/bridge/context_engine.py::build_context_pack` produced pack `ctx:sha256:7471fdf4a5ab3b27...` with **zero `held_out_tests` content** across the full serialized JSON.
- Policy gate approved the test migration strictly via independent `reviewer_keyring` signed token (`libs/policy/bridge/policy_engine.py`).
- Bubblewrap (`bwrap --unshare-net`) validation passed `moon check` and `moon test`; Wave B signed `PersistentEvidenceCache` (`trusted_writers` HMAC + DSSE attestation + metadata-bound `lookup`) served cache `hit` on untouched `packages/clock` and `packages/ledger`; SARIF `2.1.0` emitted.

### Stage 2 — Worked Example B (Production `edit_engine` Concurrent Semantic Replay)
- Executed **production** `libs/edit/tools/edit_engine.py` (`build_workspace_snapshot`, `apply_plan_to_repo`, `replay_plan_onto_repo`) directly on `beta-app/ledgerflow`:
  - **Agent 1** landed `Rename(def:packages/auth/fn/normalize_subject -> canonicalize_subject)` via `moon ide rename` (`rev:84b94522...`).
  - **Agent 2** generated `ReplaceBody(def:packages/auth/fn/extract_principal)` from the base revision calling `normalize_subject(stripped)`.
  - Raw `git apply --check` **failed** (`rc=1`: `error: patch failed: packages/auth/auth.mbt:102`).
  - Production `replay_plan_onto_repo` **succeeded** (`status: replayed`, `verification.ok: true`), automatically rewriting `normalize_subject(stripped)` -> `canonicalize_subject(stripped)` while untouched packages (`packages/clock`, `packages/ledger`, `packages/ledger/kernel`) returned **3/3 cache `hit`** under full-path transitive closure hashing.

### Stage 3 — All 8 Independent Fault Injections (Sec 19A)

| ID | Fault Scenario | Verdict | Verified Live Behavior |
|---|---|---|---|
| **F1** | Body-only change to unrelated function (`Ledger::trial_balance_exact`) | **PASS** | `interface_digest` and `.mbti` SHA-256 unchanged on `ledger` & `auth`; read-set unaffected |
| **F2** | Independent interface signature change in read set (`clock::window_start`) | **PASS** | Independent fixture; production `replay_plan_onto_repo` failed closed (`status: conflict`) |
| **F3** | Mid-flight new caller lands using old arity | **PASS** | Whole-program `moon check` caught arity mismatch (`rc != 0`), then passed (`rc == 0`) after migration |
| **F4** | Wrong-candidate evidence submission | **PASS** | `verify_subject_binding` raised `EvidencePolicyError` (`Candidate mismatch`) |
| **F5** | Test timeout in `bwrap` sandbox (`sleep 5`, `timeout_s=1`) | **PASS** | Recorded `timeout`, upgrade to `passed` blocked, cache marked `audit_only_non_servable` |
| **F6** | Agent deletes failing security test | **PASS** | `policy_engine.detect_weakening` rejected (`allowed: false`, `['deleted_test', 'unauthorized_protected_path']`) |
| **F7** | Prompt-injection payload in doc comment | **PASS** | Flagged (`flagged_count: 2`), `action_taken: quarantined_data_only`, `grants_permissions: false` |
| **F8** | Missing / stale / corrupt Graphify knowledge bundle | **PASS** | Fail-open to compiler facts (`knowledge_layer_unavailable`, `knowledge_layer_stale`, `knowledge_layer_corrupt:JSONDecodeError`), `commit_path_affected: false` |

### Stage 4 — CLI, Stateless MCP, Plugins, `edit_engine`, & Worktree Cells
- **Plugins (`plugins/`)**: **8/8 PASS** — *Explicit scope note*: elementary file presence, JSON parse, and WIT syntax checks only (not live IDE extension host or Wasm component runtime activation).
- **CLI (`libs/cli/bin/agentic`)**: **10/10 commands PASS (`rc=0`)** — `help`, `lock`, `publish`, `find`, `dependents`, `impact`, `context build`, `export-ogs` (`175 nodes, 168 edges`), `export-scip` (`8 documents`), `metrics`.
- **Stateless MCP 2026-07-28 (`libs/mcp/bin/agentic-mcp.mjs`)**: **PASS** — `rc=0`, 17 tools advertised, `agentic_find` succeeded on allowed scratch repo, and out-of-allowlist `repo: "/tmp"` rejected with JSON-RPC `-32020` (`allowlist_escape_rejected: true`).
- **Production `edit_engine.py snapshot`**: **PASS** — `rc=0`, **52 definitions** across **37 files** (`116.44 ms`).
- **Worktree Cells (`libs/cells/runner/cells_ctl.py`)**: **PASS** — `init-hub` (`rc=0`), unprivileged push to `refs/heads/main` vetoed by `reference-transaction` hook, `CELL_ROLE=queue` push succeeded (`rc=0`), `create` cell `c-fc742f754afa` (`rc=0`), `metrics` (`rc=0`), live-cell `reclaim` refused (`rc != 0`).

---

## 4. Safety, Distribution, & Fail-Closed Guarantees Verified
- **Scratch Isolation (`P0-19`)**: `e2e_beta_verify.py` creates a private `mkdtemp(prefix="selune-e2e-", dir=scratch_parent)` child and removes only that child in `finally:`. Verified `sentinel.txt` inside `--scratch` survived intact after BOTH passing (`rc=0`) and failing (`rc=1`) runs.
- **Clean Source-Only Checkout (`P1-19`)**: Copied `beta-app/ledgerflow` excluding `.git`, `_build`, `.mooncakes`, `.agentic`, and `__pycache__`; `e2e_beta_verify.py` initialized an ephemeral Git repo in scratch and passed all 5 stages (`rc=0`).
- **Fail-Closed Exit Status (`P0-20`)**: Running with `--inject-failure mcp` produced `all_required_passed: false` and exited with code **`1`**.
