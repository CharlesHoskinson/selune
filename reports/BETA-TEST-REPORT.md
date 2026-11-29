# Selûne (MoonBit Agentic Platform) — End-to-End Beta-Test Report (Pure MoonBit Native Harness)

**Runner**: `pure-moonbit-1.0-rc1-native` (`./bin/selune e2e`, `benchmark/mbt/cmd/e2e_cmd.mbt`, zero Python)
**Provenance**: `MEASURED_LIVE` (executed directly on host `muninn` under capped `systemd-run` memory scopes; live timings are non-deterministic host wall-clock measurements)
**Target Application**: `beta-app/ledgerflow` (7 MoonBit packages + external immutable `held_out_tests/` + 4 design docs)
**Machine-Readable Results**: [`reports/e2e-beta-results.json`](e2e-beta-results.json) (`schema: moonbit-beta-test-results/2`)
**Toolchain Lock Digest**: `tc:sha256:87efd65580f2458f820b11e4438c47e16b0360236e11422cca2c0b9b32313a41` (`moon 0.1.20261126`)

---

## 1. Executive Summary

| Verification Gate | Result | Exit Code / Evidence |
|---|---|---|
| `beta-app/ledgerflow` `moon test --frozen` (`wasm` & `native`) | **passed** | `wasm_test_rc: 0`, `native_test_rc: 0` across 7 packages |
| `packages/ledger/kernel` `moon prove` (default prelude) | **proved** | `passed: true` (`323.28 ms`, non-deterministic live timing) |
| `packages/ledger/kernel` `moon prove` (`prelude_proof_machine_int`) | **proved** | `passed: true` (`352.32 ms`, non-deterministic live timing) |
| External immutable `held_out_tests/` (`moon test --frozen`) | **passed** | `held_out_immutable_passed: true` (`sha256:1c0c7017...e6d9d`) |
| CLI demo (`moon run packages/cli`) | **passed** | `cli_demo_ok: true` |
| **E2E Stage 0**: Indexing, 3× `.mbti`, manifest, OGS 1.1.0, Cypher, decoded SCIP protobuf, non-code docs | **passed** | `reproducible_3x_mbti: true`, `79` decoded SCIP symbols/occurrences (`15,602 B`), `25,263 B` in-harness Cypher, `4` docs / `220` `DESCRIBES` edges |
| **E2E Stage 1**: Worked Example A (`verify(token)` -> `verify(token, clock)`) in isolated scratch fixture | **passed** | `held_out_leaked_in_full_pack: false`, reviewer keyring HMAC token approval, transitive body invalidation verified, `bwrap` sandbox `moon check`/`moon test` `rc=0` |
| **E2E Stage 2**: Worked Example B (concurrent `Rename` + `ReplaceBody` via in-harness `ReplayEngine`) | **passed** | Raw `git apply` fails (`raw_git_apply_rc: 1`), replay succeeds (`replay_status: replayed`, `replay_check_rc: 0`, `replay_test_rc: 0`), untouched packages cache hit |
| **E2E Stage 3**: All 8 Independent Fault Injections (Sec 19A) | **passed** | **8 / 8 passed** (`F1..F8`: body-only, interface conflict, midflight caller, wrong candidate, `bwrap` timeout, deleted test, prompt injection, knowledge fail-open) |
| **E2E Stage 4**: Plugins (structural), CLI (`10/10`), MCP (`20` tools + allowlist escape rejection), edit snapshot (`79` defs / `39` files), Worktree Cells | **passed** | All 5 surfaces gated (`all_required_passed: true`) |
| **Fail-Closed Gate Probe** (`./bin/selune e2e --inject-failure mcp`) | **passed** | `all_required_passed: false`, exit code **`1`** |

---

## 2. Hardened `beta-app/ledgerflow` Architecture & Security Properties

1. **Checked 64-Bit Ledger Kernel & Machine-Int Proofs**:
   - `packages/ledger/kernel/{kernel_spec.mbtp,kernel.mbt}` defines overflow-checked 64-bit arithmetic (`checked_add_i64`, `checked_neg_i64`, `apply_delta`, `is_balanced_pair`, `apply_balanced_step`, `apply_posting_pair`) with explicit bounds predicates (`add_in_range`, `neg_in_range`, `exact_balanced_pair`, `positive_transfer`, `conservation_zero`).
   - Verified under both default `prelude_proof` and `prelude_proof_machine_int`.
2. **Keyed HMAC-SHA256 Auth & Trusted-Clock Expiry**:
   - `packages/auth/auth.mbt` uses `@crypto.hmac(@crypto.SHA256::new(), ...)` bound to a private `SigningKey` (`>= 16` UTF-8 bytes), constant-time ASCII verification (`ct_equal_ascii`), and explicit trusted-clock expiry (`verify(key, token, clock)`).
3. **Overflow-Safe Fractional Rate Limiter & Explicit Clock Types**:
   - `packages/clock/clock.mbt` provides `FakeClock` and `FixedEpochClock`; `packages/ratelimit/ratelimit.mbt` computes sub-token fractional refills in exact `@bigint.BigInt`.

---

## 3. Stage-by-Stage E2E Verification Details (`benchmark/mbt/cmd/e2e_cmd.mbt`)

### Stage 0 — Build, Dual-Prelude Proofs, Indexing & In-Harness Exports
- **3× Reproducible `.mbti` Interfaces**: Byte-identical across 3 consecutive `moon info` invocations (`mbti_bundle_sha256: 81ab2f6f3aa75d800ecb8f4b359d2348c8b527fef5b7b6eab7353530f83b8a97`).
- **In-Harness Fact Shards & Manifest (`benchmark/mbt/src/platform.mbt`)**: Generated 7 package shards and manifest `man:sha256:805600365e085d78d8048fc65dbb15bd8395a3407aa8ebdf38ad148c4fcd6b19`.
- **In-Harness External Format Projections (`benchmark/mbt/src/platform.mbt`, not `libs/export`)**:
  - **OGS 1.1.0**: `ogs_1_1_0_valid: true`; built-in Neo4j Cypher projection emitted `25,263 B`.
  - **SCIP Protobuf Wire Decoding**: Decoded `15,602 B` binary `.scip` directly from wire format — **7 documents, 79 symbols, 79 occurrences**.
  - **Non-Code Doc Ingestion**: Ingested `4` Markdown design docs producing `220` `DESCRIBES` edges separated from compiler facts.

### Stage 1 — Worked Example A (Isolated Pre-Clock Fixture Migration)
- Built a self-contained pre-clock fixture inside a private `mkdtemp` scratch child.
- Live `moon ide find-references --json` resolved `3` cross-package call sites; in-harness context pack `ctx:sha256:a1a592b1c130316d...` verified `held_out_leaked_in_full_pack: false`.
- Policy gate approved the test migration via `reviewer_keyring` HMAC token (`policy_allowed_with_spec_reviewer_token: true`).
- Bubblewrap (`bwrap --unshare-net`) validation passed `moon check` (`passed`) and `moon test` (`rc=0`); transitive implementation-body cache invalidation verified (`transitive_body_invalidation_verified: true`, `untouched_packages_cache_hit: true`).

### Stage 2 — Worked Example B (Concurrent Semantic Replay)
- Executed concurrent `Rename` (`moon ide rename`) vs `ReplaceBody` in scratch fixture:
  - Raw `git apply --check` failed (`raw_git_apply_rc: 1`).
  - In-harness semantic replay succeeded (`replay_status: replayed`, `replay_check_rc: 0`, `replay_test_rc: 0`, `untouched_packages_cache_hit: true`).

### Stage 3 — All 8 Independent Fault Injections (Sec 19A)

| ID | Fault Scenario | Result |
|---|---|---|
| **F1** | Body-only change to unrelated function | **passed** |
| **F2** | Independent interface signature conflict in read set | **passed** |
| **F3** | Mid-flight new caller using old arity | **passed** |
| **F4** | Wrong-candidate evidence submission | **passed** |
| **F5** | Test timeout in `bwrap` sandbox (`sleep 5`, 1s cap) | **passed** |
| **F6** | Agent deletes failing security test | **passed** |
| **F7** | Prompt-injection payload in doc comment | **passed** |
| **F8** | Missing / stale / corrupt non-code knowledge bundle (fail-open) | **passed** |

### Stage 4 — CLI, Stateless MCP, Plugins, Edit Snapshot & Worktree Cells
- **Plugins (`plugins/`)**: `plugins_passed: true` (elementary file presence, JSON parse, and WIT syntax checks only; not live IDE extension host or Wasm component runtime activation).
- **CLI (`libs/cli/bin/agentic`)**: `cli_passed: true`, `cli_commands_passed: 10`, `cli_ogs_1_1_0_valid: true`.
- **Stateless MCP (`libs/mcp/bin/agentic-mcp.mjs`)**: `mcp_passed: true`, `mcp_tools_count: 20`, `mcp_allowlist_escape_rejected: true`.
- **In-Harness Edit Snapshot**: `edit_snapshot_passed: true`, `edit_snapshot_defs: 79`, `edit_snapshot_files: 39`.
- **Worktree Cells**: `worktree_cells_passed: true`, `unprivileged_main_push_vetoed: true`, `live_cell_reclaim_protected: true`.
