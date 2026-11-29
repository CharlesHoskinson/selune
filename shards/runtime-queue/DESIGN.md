# Phase 1 Design: `libs/runtime` & `libs/queue`

## 1. Verified MoonBit 1.0 RC Async & Error Semantics

Fetched via `scrapling` from official MoonBit docs (`docs.moonbitlang.com`):
- **`moonbitlang/core/async`** (`async-experimental.md`):
  - Ships built-in with the toolchain (`moonbitlang/core/async`); requires `options("allow-experimental-packages": true)` in the importing package's `moon.pkg` only.
  - `async fn` implicitly raises (`raise Error`) and is cancellable by default. `noraise` rules out ordinary errors; `nocancel` rules out cancellation; `noraise + nocancel` rules out both.
  - Structured concurrency via `@async.with_task_group` + `group.spawn_bg(...)`. `with_task_group` only returns after all child tasks terminate; raising an error cancels siblings automatically, whereas returning a value (`Err(...)` / `Outcome::Failure(...)`) completes the child normally and does NOT cancel siblings.
- **Diagnostic E4188 (`async_with_error_poly`)**:
  - `async` functions CANNOT combine with `raise?` (error polymorphism). All async helpers in `libs/runtime` use explicit `async fn` (implicit `raise`), `async fn ... noraise`, or return `Outcome[A, E]` without `raise?`.
- **Diagnostic E0098 (`cancellable_defer`)**:
  - `defer` / `errdefer` containing cancellable async operations triggers E0098 and can itself be cancelled mid-cleanup.
  - Required pattern: `defer @async.protect_from_cancel(() => ...)` with bounded cleanup duration.

## 2. Architecture: Strict `async` Isolation + Dual-Mode Execution

Explicitly NO Effect-TS monad wrapper. Instead:
- **`libs/runtime` (`hoskinson/agentic_runtime`)**:
  - Root package (`hoskinson/agentic_runtime`): Pure, zero-async, zero-syscall core:
    - `Outcome[A, E]`: `Success(A) | Failure(E) | Interrupted(CancelReason) | Defect(Defect) | FailureWithCleanup(E, Array[CleanupFailure])`.
    - `CancelReason`, `Defect`, `CleanupFailure`, `EvidenceStatus` (exact 10-value Sec 8 vocabulary).
    - `ValidationServices` record (`store`, `compiler`, `tests`, `proofs`, `processes`, `clock`, `trace`) where every service is closure-injectable so `@dst-quint` can inject 100% deterministic simulated implementations with zero direct system calls.
    - `CancelToken`, `ResourceGuard`, synchronous `bracket_protected_sync` (enforcing registration at acquisition, cancellation-protected bounded cleanup, and never losing the first failure), and deterministic `run_fail_fast_sync`.
  - Isolated async subpackage (`hoskinson/agentic_runtime/async_rt`):
    - The ONLY package in the repository importing `moonbitlang/core/async` (`options("allow-experimental-packages": true)`).
    - Implements real `async fn bracket_protected`, `async fn run_fail_fast_tasks` (explicitly inspecting returned `Outcome[A, E]` and cancelling siblings on returned failure — proving returned error != task failure), and `async fn run_speculative_wave` using `@async.with_task_group`, `@async.protect_from_cancel`, and `@async.with_timeout`.
- **`libs/queue` (`hoskinson/agentic_queue`)**:
  - Depends on `hoskinson/agentic_runtime` (pure core — no experimental async contagion, runs identically on native/js/wasm-gc).
  - Core deterministic state-machine engine `CommitQueue`:
    - **Read-set commit checker**: compares every `(LogicalDefId, Digest)` in `candidate.read_set` against `head_digests`. Body-only unrelated edits do not invalidate.
    - **Semantic replay trigger**: invokes injectable `ReplayAdapter` on read-set conflict or batch-head mid-flight caller failure; bounded replay attempts; fail-closed `ConflictReport` with exact moved `LogicalDefId`s.
    - **Strict evidence verification & cache integration**: verifies `subject_candidate == candidate.id`, `closure_digest == candidate.closure_digest`, `toolchain_digest` match, `not superseded`, and terminal acceptable status (`Proved | Passed` only; `Timeout` etc. never upgraded). Degrades to fresh sandbox validation if cache unavailable.
    - **Speculative batch merge queue**: forms prefix batches `[A]`, `[A, B]`, `[A, B, C]` up to `max_speculation_depth`; enforces mandatory whole-program `moon check` on every batch head before atomic Git publish; performs automatic binary bisection on batch failure (handling "Passes Alone, Fails Together" cleanly so clean candidates still land while conflicting ones replay/reject).
    - **Hotspot short-lease manager**: clock-injected TTL leases with monotonic fencing tokens, automatic expiration reclamation, and cleanup-guaranteed release.
    - **Seam-aware scheduler**: disjoint dependency-closure scheduling + deliberate isolation of large cross-package interface changes.
    - **`revert` as ordinary queued candidate**: enqueues inverse candidate through the normal queue & whole-program check; appends new revision (preserving monotonic history); marks reverted revision's evidence `superseded = true` (never deleted).
    - **Retention GC**: expires abandoned/cancelled/rejected/conflicted candidates and unreferenced evidence past TTL while preserving everything referenced by accepted revisions (including superseded evidence).
    - **5 Global Commit Invariants** (`check_invariants()`):
      1. No accepted revision fails whole-program check.
      2. Every committed candidate's read set matched head at commit.
      3. Evidence used for commit refers to candidate's exact closure (and candidate id, toolchain, non-superseded, acceptable status).
      4. No accepted commit is lost (monotonic accepted history).
      5. A cancelled candidate never publishes.
    - **`QueueStateProjection`**: explicit 1:1 projection to `@dst-quint`'s `spec/commit_queue.qnt` state schema, plus `step(QueueAction)` deterministic transition driver for Quint ITF trace conformance and 1,000,000-schedule DST.
  - Real Git worktree + real `moon check`/`moon test` adapter (`libs/queue/git_bridge` or host runner + MoonBit adapter): wires `ValidationServices` to real local Git worktrees (`git worktree add`, atomic branch ref update via `git update-ref` CAS) and real `moon check` / `moon test` commands so `libs/queue` runs end-to-end on real repos (including `beta-app/ledgerflow`).

## 3. Proposed `QueueStateProjection` Schema (for alignment with `@dst-quint`)

```
QueueStateProjection {
  head_rev            : Int / String         // current accepted head revision
  accepted_history    : Array[String]        // ordered list of accepted revision IDs (monotonic)
  head_digests        : Map[String, String]  // def_id -> digest at current head
  candidates          : Map[String, CandidateProjection]
  queue_order         : Array[String]        // queued candidate IDs in priority/FIFO order
  active_batches      : Map[String, BatchProjection]
  leases              : Map[String, LeaseProjection]  // hotspot_id -> active lease
  committed_ids       : Array[String]        // set/list of landed candidate IDs
  cancelled_ids       : Array[String]        // set/list of cancelled candidate IDs
  superseded_evidence : Array[String]        // evidence IDs marked superseded by revert
  clock_ms            : Int64
}
```
Where `CandidateProjection`:
`{ id, base_rev, status, closure_digest, read_set_matched, evidence_valid, evidence_closure, replay_count, is_revert }`
and `BatchProjection`:
`{ batch_id, members, base_rev, whole_program_status, state }`.
