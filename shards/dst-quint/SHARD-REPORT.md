# Shard Report: `dst-quint` (Quint Formal Protocol Model, Veil 2.0 + Lean 4.35.0 Audited Proofs, Trace Conformance, M4 1M DST, M7 Fleet Load Simulation)

- **Owner**: `dst-quint`
- **Owned Paths**: `spec/` (`commit_queue*`, `CONFORMANCE-NOTES.md`, `SCHEMA-CONTRACT.md`, `traces/`), `libs/sim/`, `shards/dst-quint/`
- **Date**: 2026-11-28 (Iteration 2 — Astra Audit Wave A Remediation Complete)
- **Status**: **PASS** (`P0-11` / `F01`, `P2-03` / `F09`, `P1-20` / `F08` all closed & verified; **Veil 2.0 Exhaustive MC `4,149,597` states / 0 violations**; **Lean 4.35.0 `ProofAudit` 7/7 theorems proved incl. `inv_all` & `all_invariants`**; **34/34 Quint ITF traces / 335 states 100% conformant**; **M4 1,000,000-schedule DST 0 violations**; **M7 10/100/1,000-agent fleet load w/ live runtime `ToolchainDigest`**; **relocated checkout portability verified**)

---

## 1. Iteration 2 Astra Audit Remediation (`P0-11`/`F01`, `P2-03`/`F09`, `P1-20`/`F08`)

1. **`P0-11` / `F01` (CRITICAL — Batch history soundness)**:
   - Coordinated Option A contract (`#62`) 1:1 with `@runtime-queue` (`#72`, `libs/queue/{types,projection,engine,git_adapter}.mbt`).
   - Updated `spec/commit_queue.qnt`:
     - `publishBatch(prefixLen)` creates **ONE** accepted batch-tip revision (`tipRev = headRev + 1`, appended once to `history`, `committedSet`, and `revWholeProgramOk[tipRev] = true`), matching Git's single CAS advance of `main` with zero synthetic intermediate revisions.
     - Member provenance in `CommitRecord` records `rev = tipRev`, exact `prefixSpecOutcome = specResults.get(pos)` (`SpecPass | SpecFail | SpecPending`), `batchTipPassed = true`, and per-member `wholeProgramPassed = (prefixSpecOutcome == SpecPass)` — **NEVER** `true` for a failed or unchecked earlier prefix when only a longer batch tip passed.
     - Strengthened `inv_no_bad_accepted_revision`: every accepted revision `r` in `history` has `revWholeProgramOk.get(r) == true`, AND every `rec` in `acceptedCommits` satisfies `rec.aloneValid && rec.batchTipPassed && committedSet.contains(rec.rev) && revWholeProgramOk.get(rec.rev) && (rec.wholeProgramPassed == (rec.prefixSpecOutcome == SpecPass))`.
     - Added witness `w_failed_prefix_batch_published` and exported `spec/traces/witness_w_failed_prefix_batch_published.itf.json` (replayed step-by-step against real `libs/queue`!).
   - Updated `spec/commit_queue_test.qnt`:
     - Added positive regression witness `failedPrefixBatchTipLandsWithoutFalsePassTest` (fail prefix `A`, pass `A+B`, publish `A+B` -> single tip rev `1`, `acceptedCommits[0].prefixSpecOutcome == SpecFail`, `acceptedCommits[0].wholeProgramPassed == false`).
     - Added negative bug-control `bugMarkFailedPrefixPassed` + `bug1bFailedPrefixMarkedPassedCaughtTest` + randomized `bugStep_1b_failed_prefix_passed` proving `inv_no_bad_accepted_revision` immediately rejects forging `wholeProgramPassed = true` on a failed prefix.
     - Verified Astra's verbatim `prefix_test.qnt` reproducer from `audit/round1/seat2-formal-proofs.md:60-72` **FAILS** (rejects the per-member passing claim for `A`).
2. **`P2-03` / `F09` (Conjunction proof entry point & stale notes)**:
   - Exposed both `all_invariants` and alias `inv_all` in `spec/commit_queue.qnt`.
   - Added `all_invariants` and `inv_all` to `quint_module` `(invariants := [...])` in `spec/commit_queue_proofs.lean`, proving `all_invariants_holds` and `inv_all_holds` directly from the 5 individually proved global safety theorems (`ProofAudit`, 0 `sorry`, 0 warnings, 0 SMT trust, 3 standard axioms `[propext, Classical.choice, Quot.sound]`).
   - Verified both single-flag CLI invocations (`--invariants inv_all` and `--invariants all_invariants`) pass `quint verify --backend veil --proofs spec/commit_queue_proofs.lean`.
   - Updated `spec/CONFORMANCE-NOTES.md` and `spec/SCHEMA-CONTRACT.md` to reflect live `quint 0.35.0`, Lean `v4.35.0`, Veil 2.0, `z3 5.3.3`, `cvc5 1.4.2`, and the completed 7-obligation audited proof suite (removing stale `quint 0.34.0` and "one pilot invariant" text).
3. **`P1-20` / `F08` (Sim portability & live runtime `ToolchainDigest`)**:
   - Removed ALL hardcoded `/home/hoskinson/moonbit-agentic-platform/...` paths from `libs/sim/cmd/main.mbt`, `libs/sim/integration_test.mbt`, and `libs/sim/sim_core_test.mbt` (`grep` verified 0 occurrences across all `libs/sim/**/*.{mbt,pkg,mod}`).
   - Added portable `resolve_repo_root()`, `compute_toolchain_digest_from_lock(path)` (using `@fs.read_file_to_bytes` + `@crypto.sha256` from `moonbitlang/x/crypto`), and `load_default_toolchain_digest(lock_path~)` in `libs/sim/fleet_sim.mbt`, removing hardcoded stale digests from `fleet_sim.mbt`.
   - Extended `libs/sim/cmd/main.mbt` to accept explicit `--repo-root`, `--traces`, `--lock`, `--dst-out`, `--fleet-out`, `--schedules`, and `--seed` flags with relative repo-root defaults.
   - Aligned `libs/sim/effect_bugs_dst.mbt` to `@runtime-queue`'s `P1-06` cumulative synchronous cleanup deadline reporting.
   - Verified in a **relocated checkout** under `/mnt/ai-scratch/mbt-work/dst-quint-reloc/` (outside `/home/hoskinson/moonbit-agentic-platform`), including mutating the scratch `toolchain.lock` to prove `fleet-load-report.json` dynamically computes the new SHA-256 digest at runtime.

---

## 2. Commands Run & Verified Results

### A. Quint Model, Tests, Bug Controls, Veil 2.0 Exhaustive MC & Lean 4.35.0 Audited Proofs (`spec/`)
- `quint typecheck spec/commit_queue.qnt && quint typecheck spec/commit_queue_test.qnt` → **PASS** (0 errors).
- `quint test spec/commit_queue_test.qnt --main commit_queue_test` → **14/14 PASS** (1,017 ms; 8 positive incl. F01 regression + 6 negative bug controls incl. `bug1bFailedPrefixMarkedPassedCaughtTest`).
- Verbatim Astra F01 `prefix_test.qnt` check → **REJECTED as required** (`acceptedCommits.nth(0).wholeProgramPassed == false`).
- `quint run spec/commit_queue.qnt --main commit_queue --max-samples 10000 --max-steps 40 --invariant inv_all --seed 0x20261128` → **PASS** (`0` violations).
- Randomized negative controls (`bugStep_1_bad_rev`, `bugStep_1b_failed_prefix_passed`, `bugStep_2_stale_read_set`, `bugStep_3_stale_evidence`, `bugStep_4_lost_commit`, `bugStep_5_cancelled_publishes`) → **6/6 PASS** (all caught target invariant violations).
- **Lean 4.35.0 Audited Kernel Proofs (`Quint/ProofAudit.lean`, `quint 0.35.0`, Veil 2.0)**:
  - Combined 7-obligation check (`inv_all all_invariants inv_no_bad_accepted_revision inv_read_set_matched_at_commit inv_evidence_matches_closure inv_no_accepted_commit_lost inv_cancelled_never_publishes`): **7/7 proved (`9,177 ms`, 0 errors, 0 warnings, 0 `sorry`, 0 SMT trust)**.
  - Single-flag `--invariants inv_all`: **`✓ inv_all is proved` (`22,308 ms`)**.
  - Single-flag `--invariants all_invariants`: **`✓ all_invariants is proved` (`8,530 ms`)**.
- **Veil 2.0 Compiled Exhaustive Model Checker**:
  `quint verify spec/commit_queue.qnt --backend veil --main commit_queue --invariants inv_all`
  → **PASS**: **`[Veil] Explored 4,149,597 states. [ok] No violation found (34,304 ms)`**.

### B. MoonBit Build, Tests, M4/M7 Release Runner & Relocated Portability (`libs/sim/`)
- `moon check --frozen --target native --deny-warn && moon info --frozen --target native && moon test --frozen --target native --deny-warn` → **48/48 PASS** (0 errors, 0 warnings).
- **Release Native Binary (`cmd.exe all`)**:
  1. **Quint ITF Trace Conformance (Real `libs/queue`)**: **34/34 traces / 335/335 states matched 100% step-by-step** via `QueueStateProjection` (incl. `witness_w_failed_prefix_batch_published.itf.json`) + `broken_cancel` negative control caught `StateDiverged` on `stepCancel`.
  2. **M4 Acceptance Gate (`libs/sim/dst-report.json`)**: **1,000,000 schedules**, `25,313,986` steps, `26,313,986` invariant checks, **`0` violations**, `672,276` commits, `133,499` replays, `172,825` bisections, `184,567` cancels, `58,874` reverts, `120,532` crashes, `101,953` timeouts, `6,655` midflight PAFT, `435,872` stale attacks rejected, `6,076,332` reorders, `44,028` lease expiries; campaign checksum `5911101907843523256`; exact seed reproducibility verified (`5,000` schedules x2, identical checksum `6488085773263571421`); Effect v4 concurrency DST (`10,000` schedules, `0` violations, negative control caught = `true`).
  3. **M7 Fleet Load Simulation (`libs/sim/fleet-load-report.json`)**: 6/6 scenarios (10 / 100 / 1,000 agents x `independent_seams` & `overlapping_seams`), **`0` invariant violations**; live `toolchain_digest = tc:sha256:87efd65580f2458f820b11e4438c47e16b0360236e11422cca2c0b9b32313a41` verified identical to `sha256sum toolchain.lock`.
- **Relocated Checkout Verification (`/mnt/ai-scratch/mbt-work/dst-quint-reloc/`)**:
  - `moon test --frozen --target native --deny-warn`: **48/48 PASS**.
  - `cmd.exe conformance --traces <reloc>/spec/traces`: **34/34 traces / 335/335 states PASS** + negative control caught.
  - `cmd.exe fleet --lock <mutated-lock> --fleet-out <reloc>/reloc-fleet.json`: dynamically computed mutated lock digest `tc:sha256:e1748d50d2d8bb54a33dd7a6ce45e3fb45cda35ef0dd614f0e3b3a30e0176e5b` (matching `sha256sum`), proving zero hardcoded fallback.

---

## 3. Artifact SHA-256 Fingerprints & Hygiene

- `spec/commit_queue.qnt`: `1893b87b05e4a9f3935f5bef6dd61500c9921269c6dd65e562c32e75e32b43a2`
- `spec/commit_queue_test.qnt`: `5d6b477bd042501d4b41854574bdb20923f5a66d82212f2b7951c47c3e6dbd0b`
- `spec/commit_queue_proofs.lean`: `a942aad425cd009dee5f433d16cac0efad47cdb59e7dc17c957c8b972fe0f49b`
- `spec/CONFORMANCE-NOTES.md`: `1fc509c6b77944ab02c23c386b9a1c18e3d4654b4f9a3747ce06cc96e6a4933a`
- `spec/SCHEMA-CONTRACT.md`: `0b8679232a4f5a729c4058ae90800bfb247d8dcb6e8c89cb570ac15009521fc7`
- `libs/sim/dst-report.json`: `e8fb18d1be13804eba09a3ccc85915b8037d38ec1e98727be3ce6f0468b65c90`
- `libs/sim/fleet-load-report.json`: `e80440c3ffc822dad899680571eb138588bf122da781142e9d7f20580786fdcf`
- `toolchain.lock`: `87efd65580f2458f820b11e4438c47e16b0360236e11422cca2c0b9b32313a41`
- **Trusted surface**: Quint `0.35.0` parser/typechecker, `lean/Quint` embedding, Veil 2.0 transition semantics, `Quint/ProofAudit.lean`, and Lean `4.35.0` kernel (`[propext, Classical.choice, Quot.sound]` only; 0 `sorry`, 0 SMT trust). Fleet load throughput metrics are virtual-clock simulated numbers under single-threaded queue scheduling assumptions, not host wall-clock deployment throughput.
- **Disk hygiene**: Removed `/mnt/ai-scratch/mbt-work/f01-check`, `/mnt/ai-scratch/mbt-work/dst-quint-reloc`, and `spec/_apalache-out`. Deliverables: `1.2M` (`spec/`), `60M` (`libs/sim/`), `16K` (`shards/dst-quint/`). Host btrfs free space: `3,343 GiB` (`level=ok`).
