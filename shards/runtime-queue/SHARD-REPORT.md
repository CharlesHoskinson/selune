# Shard Report: `runtime-queue`

## Summary
Built and verified `libs/runtime` (`hoskinson/agentic_runtime`) and `libs/queue` (`hoskinson/agentic_queue`) for the MoonBit Agentic Platform on MoonBit 1.0 RC1 (`moonc v1.0.0-rc1+3c0520448`, `moon 0.1.20261126`). Zero warnings (`--deny-warn`), zero errors, 100% test pass rate across native, wasm, and js targets, live `moon prove` verification of pure queue kernels (`z3 5.3.3` / `cvc5 1.4.2`), and live end-to-end Git worktree + `moon check`/`moon test` verification.

## Deliverables & Artifact Paths
- **`libs/runtime` (`hoskinson/agentic_runtime`, 20 MiB incl. `_build/`)**:
  - `libs/runtime/outcome.mbt`: `Outcome[A, E]` (`Success`, `Failure`, `Interrupted`, `Defect`, `FailureWithCleanup`), `CancelReason`, `Defect`, `CleanupFailure`, and exact 10-value `EvidenceStatus` vocabulary (never upgraded).
  - `libs/runtime/services.mbt`: Explicit closure-injectable `ValidationServices` record (`store`, `compiler`, `tests`, `proofs`, `processes`, `clock`, `trace`) + deterministic `ClockService::fake`, `TraceService::in_memory`, `ProjectStore::in_memory`, and `ValidationServices::deterministic_mock` (zero direct syscalls).
  - `libs/runtime/bracket.mbt`: `CancelToken`, `ResourceScope`, `bracket_protected_sync`, and `run_fail_fast_sync`.
  - `libs/runtime/cause_scope.mbt`: Flat multi-reason `Cause[E]` & `Reason[E]` (Effect v4 lossless model avoiding `TaskGroup::add_defer` error overwrite), `ExitStatus`, exit-aware LIFO `Scope`, and `with_scope_sync`.
  - `libs/runtime/effect_primitives.mbt`: Layer 1 pure synchronous Effect v4 primitives: `Exit[A, E]`, `FinalizerStrategy`, deterministic priority-queued `TestClock`, composable pure `Schedule` algebra (`recurs`, `spaced`, `exponential`, `jittered`, `union`, `intersect`, `and_then`), optimistic STM (`TxRef`, `TxJournal`, `run_tx`), and bounded reusable `Pool[A]` (for queue-owned validation worktrees).
  - `libs/runtime/async_rt/` (`hoskinson/agentic_runtime/async_rt`): **SOLE package importing `moonbitlang/core/async`** (`options("allow-experimental-packages": true)`, zero `E4188` `raise?` + `async`, zero `E0098` cancellable `defer`): `bracket_protected` (cancellation-shielded via `@async.protect_from_cancel` + duration-bounded child task + `FailureWithCleanup`), `run_fail_fast_outcomes` (explicitly inspects returned `Outcome` and cancels siblings since returned error != task failure), `run_speculative_wave`, `AsyncScope` (sequential LIFO & parallel exit-aware finalizers), `Deferred[A, E]`, `Latch`, non-reserving `MultiSemaphore` (with dynamic `resize`), `FiberHandle`, `FiberMap`, and `run_host_process`.
  - `libs/runtime/host_proc/` (`hoskinson/agentic_runtime/host_proc`): Native POSIX `fork`/`execvp`/`poll` C-FFI stub (`proc_stub.c`, zero shell invocation, explicit `#borrow` annotations, bounded timeout) exposing `real_process_service()` synchronously without leaking `async` into `libs/queue`.
  - Generated `.mbti` interfaces: `libs/runtime/pkg.generated.mbti`, `libs/runtime/async_rt/pkg.generated.mbti`, `libs/runtime/host_proc/pkg.generated.mbti`.
- **`libs/queue` (`hoskinson/agentic_queue`, 36 MiB incl. `_build/`)**:
  - `libs/queue/types.mbt`, `leases.mbt`, `seam_scheduler.mbt`, `evidence_cache.mbt`, `projection.mbt`, `engine.mbt`: Full dual-mode `CommitQueue` engine supporting read-set commit checks, semantic conflict replay (with mandatory evidence invalidation and fail-closed `ConflictReport`), strict content-addressed evidence binding & cache outage fallback, speculative batching (`A`, `A+B`, `A+B+C` up to `max_speculation_depth`) with mandatory whole-program `moon check` backstop and automatic binary bisection ("Passes Alone, Fails Together"), clock-injected hotspot short leases with monotonic fencing tokens, seam-aware disjoint scheduler with deliberate large-change isolation, `revert` as an ordinary queued candidate marking prior evidence `superseded = true` (never deleted), retention GC preserving accepted/superseded evidence while expiring abandoned candidates/unreferenced evidence, and `check_invariants()` checking all 5 global commit invariants.
  - 1:1 Quint conformance interface (`libs/queue/projection.mbt`, `CommitQueue::new_quint_domain`, `step_quint(QueueAction)`, `project_state() -> QueueStateProjection`) aligned to all 14 frozen vars and 11 frozen actions in `spec/SCHEMA-CONTRACT.md` (`spec/commit_queue.qnt`).
  - `libs/queue/git_adapter.mbt` + `libs/queue/git_e2e/git_e2e_test.mbt`: Real Git worktree (`git worktree add --detach --lock`, protected unlock/remove), real object-store merge (`git merge-tree --write-tree`), atomic CAS branch publish (`git update-ref <ref> <new> <old>`), and real `moon check --output-json` / `moon test --test-failure-json` adapter verified live against a real temporary Git + MoonBit repo (including live "Passes Alone, Fails Together" bisection and Git CAS refusal of stale updates).
  - `libs/queue/proofs/kernel.mbt`: `proof_enabled = true` pure kernels (`bisect_midpoint`, `read_entry_matches`, `evidence_binding_ok`, `next_head_rev`) proved with live `moon prove`.
  - Generated `.mbti` interfaces: `libs/queue/pkg.generated.mbti`, `libs/queue/proofs/pkg.generated.mbti`, `libs/queue/git_e2e/pkg.generated.mbti`.
- Design notes: `shards/runtime-queue/DESIGN.md`.

## Commands Run & Pass/Fail Results
All heavy commands ran under `systemd-run --user --scope -p MemoryMax=12G -p MemorySwapMax=2G` with `LC_ALL=C TZ=UTC`:

1. **MoonBit Docs Verification (Phase 1, via `scrapling extract get --ai-targeted`)**:
   - Confirmed `async-experimental.html`, `E4188.html` (`async_with_error_poly`), `E0098.html` (`cancellable_defer`), and `error-handling.html`.
   - Verified `moonbitlang/core/async` isolation via `rg -n "moonbitlang/core/async" libs/runtime libs/queue`: ONLY `libs/runtime/async_rt/moon.pkg` imports `moonbitlang/core/async`.
2. **`libs/runtime` verification**:
   - `moon check --target native --deny-warn`: **PASS** (0 errors, 0 warnings)
   - `moon test --target native`: **21/21 PASS** (13 core pure sync + 7 `async_rt` real async + 1 `host_proc` real POSIX exec/timeout)
   - `moon test --target wasm -p hoskinson/agentic_runtime`: **13/13 PASS**
   - `moon test --target js -p hoskinson/agentic_runtime`: **13/13 PASS**
3. **`libs/queue` verification**:
   - `moon prove` (`libs/queue/proofs`, `z3 5.3.3` / `cvc5 1.4.2`): **PASS — 1 of 1 packages proved, 4 goals proved** (0 `proof_axiomatized` assumptions; trusted surface: `moonc-prove`, bundled Why3 `1.7.2`, host SMT solver)
   - `moon check --target native --deny-warn`: **PASS** (0 errors, 0 warnings)
   - `moon test --target native`: **29/29 PASS** (21 `libs/runtime` workspace tests + 6 `libs/queue` core/invariant/bisection/lease/seam/revert/GC/projection tests + 1 `libs/queue/proofs` test + 1 `libs/queue/git_e2e` live Git worktree + real `moon check`/`moon test` bisection & CAS refusal test)
   - `moon test --target wasm -p hoskinson/agentic_queue`: **6/6 PASS**
   - `moon test --target js -p hoskinson/agentic_queue`: **6/6 PASS**
   - `moon test --target wasm -p hoskinson/agentic_queue/proofs` & `--target js`: **1/1 PASS** each

## Disk & Scratch Hygiene
- Deliverables: `libs/runtime` (20 MiB), `libs/queue` (36 MiB), `shards/runtime-queue` (12 KiB).
- Removed temporary scrape & test scratch `/mnt/ai-scratch/mbt-work/runtime-queue` (196 KiB freed; zero leaked Git worktrees).

## Open Risks & Integration Notes
- `libs/runtime/async_rt` relies on experimental `moonbitlang/core/async` (isolated strictly to that one package per Architecture Sec 14 so any post-RC API change touches only one place).
- `libs/queue/git_adapter.mbt` assumes clean local object-store merges via `git merge-tree --write-tree`; semantic conflicts on moved heads delegate to the injected `ReplayAdapter` (`libs/edit`).
- `@dst-quint` has been notified (#26) to drive 1,000,000 DST schedules and Quint ITF trace conformance directly against `CommitQueue::new_quint_domain`, `step_quint`, `project_state`, and `check_invariants`.
- `@worktree-cells` can directly reuse `libs/runtime`'s `Pool`, `FiberMap`, `Scope`, and `git_adapter.mbt`'s `git merge-tree --write-tree` + CAS `git update-ref` convergence hooks.

## Iteration 2 (Astra Audit Wave B Remediation — `P0-10`, `P0-11`, `P1-05`, `P1-06`, `P1-08`)
All 5 assigned Wave B audit findings resolved, verified with `--frozen --deny-warn` (0 errors, 0 warnings), live `moon prove`, and new targeted regression tests:
1. **`P0-10` (`C05`, `F02`) — Complete Member Freeze & Validated Tree Binding**:
   - `libs/queue/git_adapter.mbt`: `resolve_all_member_commits` fails closed if any batch member is unmapped; `create_worktree` refuses unmapped candidates (never falls back to base); `check_whole_program` freezes all member commit SHAs, merges into one atomic batch-tip commit descending directly from `base_sha`, and records `ValidatedBatchTree`; `publish_atomic` re-checks all member mappings, verifies the commit's tree OID matches `validated.merged_tree_sha`, and publishes via CAS `git update-ref`.
2. **`P0-11` (`F01`) — Batch History Soundness (1:1 with `@dst-quint` Option A)**:
   - `libs/queue/{types,projection,engine}.mbt`: `publish_batch` creates ONE accepted batch-tip revision (`tip_seq = next_head_rev(head_rev_seq)`) with separate per-member provenance (`prefix_spec_outcome`, `whole_program_passed == (prefix_spec_outcome == SpecPass)`, `batch_tip_passed == true`). Strengthened `inv_no_bad_accepted_revision` in `check_invariants()`. Regression test confirms `evalSpecBatch(1, false) -> evalSpecBatch(2, true) -> publishBatch(2)` never marks A as passed.
3. **`P1-05` (`C12`) — `TxRef` Staged Reads**:
   - `libs/runtime/effect_primitives.mbt`: Per-transaction typed staging map keyed by monotonic `tx_id` on `TxRef[T]`; `TxJournal::get` reads staged writes immediately (`set(r, 2); get(r)` returns `TxCommitted(2)`), commits each written ref's version once, and cleans staging on commit/conflict/abort.
4. **`P1-06` (`C13`) — Closed Scope Protection & Process-Group Deadlines**:
   - `libs/runtime/cause_scope.mbt` & `libs/runtime/async_rt/async_scope.mbt`: Closed sync `Scope` rejects `try_acquire_release` before acquiring and immediately executes late `add_finalizer` / `add_finalizer_checked`; closed `AsyncScope` rejects `add_finalizer` (`Err`) and provides immediate bounded `add_finalizer_or_run`; sync `close_sequential` distinguishes non-preemptive measured overruns and enforces cumulative cleanup budget.
   - `libs/runtime/host_proc/proc_stub.c`: Places child in its own process group (`setpgid`), tracks deadline across BOTH pipe drainage AND non-blocking `waitpid(..., WNOHANG)` after pipe closure, and terminates the entire process group (`kill(-pid, SIGTERM/SIGKILL)`). Regression test proves closed-pipe sleeping child + grandchild exits cleanly at `timeout_ms=80L`.
5. **`P1-08` (`C15`, `F06`) — Proved Queue Helpers & Live `moon prove`**:
   - Wired all 4 proved helpers from `libs/queue/proofs/kernel.mbt` (`read_entry_matches`, `evidence_binding_ok`, `next_head_rev`, `bisect_midpoint`) directly into `libs/queue/engine.mbt` with precondition checks.
   - Enforced complete obligation coverage and proof-vs-test distinction (`ProofContract` requires `Proved` + `"moon-prove"`) on external and sandboxed validation paths.
   - Implemented real `run_real_moon_prove` + `parse_moon_prove_goals` in `libs/queue/git_adapter.mbt` requiring `exit_code == 0 && goals > 0` for `Proved` (returns `Unknown` on 0 goals, `Unsupported` when solver absent).

### Iteration 2 Verification Counts
- `libs/runtime`: `moon check --target native --deny-warn` (0 errors/0 warnings), `moon test --target native --frozen` (**25/25 PASS**), `moon test --target wasm -p hoskinson/agentic_runtime --frozen` (**15/15 PASS**), `moon test --target js -p hoskinson/agentic_runtime --frozen` (**15/15 PASS**).
- `libs/queue`: `moon prove` (**1 of 1 packages proved, 4 goals proved**), `moon check --target native --deny-warn` (0 errors/0 warnings), `moon test --target native --frozen` (**36/36 PASS** incl. `git_e2e` 2/2 live Git + live `moon prove`), `moon test --target wasm` & `--target js` (**8/8** core + **1/1** proofs PASS each).
- Scratch `/mnt/ai-scratch/mbt-work/runtime-queue` cleaned (0 bytes remaining).
