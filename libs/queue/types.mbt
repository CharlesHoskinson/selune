///|
/// Candidate lifecycle states matching `spec/commit_queue.qnt` + Retention GC `Expired`.
#derive(Eq, Debug)
pub(all) enum CandStatus {
  Idle
  Proposed
  Validated
  Queued
  Committed
  Failed
  Cancelled
  Expired
}

///|
/// Speculative batch whole-program check outcome per prefix length (1..=max_speculation_depth).
#derive(Eq, Debug)
pub(all) enum SpecOutcome {
  SpecPending
  SpecPass
  SpecFail
}

///|
/// Single entry in a candidate's read set (`CONTRACTS.md` Sec 3 & Architecture Sec 6/7).
#derive(Eq, Debug)
pub(all) struct ReadEntry {
  logical_id : String
  seen_digest : String
  seen_version : Int
}

///|
/// Structured conflict report returned to the agent when semantic replay fails closed.
#derive(Eq, Debug)
pub(all) struct ConflictReport {
  candidate_id : String
  base_rev : String
  head_rev : String
  changed_defs : Array[String]
  reason : String
}

///|
/// Outcome of semantic replay onto a moved head revision.
#derive(Eq, Debug)
pub(all) enum ReplayOutcome {
  /// Replay succeeded: updated read set, new closure digest, and obligations needing recheck.
  Replayed(Array[ReadEntry], String, Array[String])
  /// Genuine semantic conflict: fail closed with exact changed LogicalDefIds.
  ReplayConflict(ConflictReport)
}

///|
/// Injectable semantic replay adapter (wired to `libs/edit` in production, deterministic in DST).
pub(all) struct ReplayAdapter {
  replay : (
    CandidateState,
    String,
    Int,
    Map[String, String],
    Map[Int, Int],
  ) -> ReplayOutcome
}

///|
/// Input specification for proposing a new candidate to the commit queue.
#derive(Eq, Debug)
pub(all) struct CandidateSpec {
  id : String
  quint_id : Int?
  base_rev : String
  base_seq : Int
  read_set : Array[ReadEntry]
  write_defs : Array[String]
  write_def_ids : Array[Int]
  write_digests : Map[String, String]
  touched_seams : Array[String]
  needs_leases : Array[String]
  obligations : Array[@rt.ObligationSpec]
  fallback_ratio : Double
  is_large_change : Bool
  is_revert : Bool
  revert_target_rev : String?
  revert_target_seq : Int
  alone_valid : Bool
  closure_digest : String
}

///|
/// Live per-candidate protocol state maintained by `CommitQueue`.
#derive(Eq, Debug)
pub(all) struct CandidateState {
  id : String
  quint_id : Int
  mut status : CandStatus
  mut base_rev : String
  mut base_seq : Int
  mut read_set : Array[ReadEntry]
  write_defs : Array[String]
  write_def_ids : Array[Int]
  write_digests : Map[String, String]
  touched_seams : Array[String]
  needs_leases : Array[String]
  mut obligations : Array[@rt.ObligationSpec]
  fallback_ratio : Double
  is_large_change : Bool
  is_revert : Bool
  revert_target_rev : String?
  revert_target_seq : Int
  mut generation : Int
  mut closure_digest : String
  mut quint_closure_digest : Int
  mut evidence_valid : Bool
  mut evidence_closure : String
  mut quint_evidence_closure : Int
  mut evidence_ids : Array[String]
  alone_valid : Bool
  mut replay_count : Int
  created_at_ms : Int64
  mut terminated_at_ms : Int64?
  mut worktree_active : Bool
  mut conflict_report : ConflictReport?
}

///|
/// Immutable audit entry appended on every accepted batch member commit.
/// Matches `@dst-quint` P0-11 Option A contract: one accepted tip revision per batch,
/// with honest per-member `prefix_spec_outcome`, `whole_program_passed` (true ONLY if
/// this member's own prefix passed), and `batch_tip_passed` (true for the accepted batch tip).
#derive(Eq, Debug)
pub(all) struct CommitAuditRecord {
  cand_id : String
  quint_cand_id : Int
  rev : String
  rev_seq : Int
  closure_digest : String
  quint_closure_digest : Int
  evidence_valid : Bool
  evidence_closure : String
  quint_evidence_closure : Int
  evidence_ids : Array[String]
  read_set : Array[ReadEntry]
  head_digests_at_commit : Map[String, String]
  head_versions_at_commit : Map[Int, Int]
  prefix_spec_outcome : SpecOutcome
  whole_program_passed : Bool
  batch_tip_passed : Bool
  alone_valid : Bool
  mut superseded : Bool
  mut superseded_by : String?
}

///|
/// Stored evidence metadata tracked for superseding on revert and retention GC.
#derive(Eq, Debug)
pub(all) struct StoredEvidence {
  verdict : @rt.EvidenceVerdict
  created_at_ms : Int64
  mut referenced_by_rev : String?
  mut superseded : Bool
  mut superseded_by : String?
}

///|
/// Retention GC policy (Architecture Sec 18).
#derive(Eq, Debug)
pub(all) struct RetentionPolicy {
  abandoned_ttl_ms : Int64
  unreferenced_evidence_ttl_ms : Int64
}

///|
/// Retention GC execution summary.
#derive(Eq, Debug)
pub(all) struct GcReport {
  expired_candidates : Array[String]
  expired_evidence : Array[String]
  preserved_accepted_evidence : Int
  preserved_superseded_evidence : Int
}

///|
/// Queue runtime configuration.
#derive(Eq, Debug)
pub(all) struct QueueConfig {
  max_speculation_depth : Int
  max_replay_attempts : Int
  default_lease_ttl_ms : Int64
  cleanup_timeout_ms : Int64
  toolchain_digest : String
  quint_cands : Array[Int]
  quint_defs : Array[Int]
  quint_hotspots : Array[Int]
}

///|
pub fn QueueConfig::default(toolchain_digest : String) -> QueueConfig {
  {
    max_speculation_depth: 3,
    max_replay_attempts: 4,
    default_lease_ttl_ms: 30000L,
    cleanup_timeout_ms: 5000L,
    toolchain_digest,
    quint_cands: [1, 2, 3],
    quint_defs: [1, 2],
    quint_hotspots: [1],
  }
}

///|
/// Queue telemetry counters for fleet load simulation & operational monitoring (Sec 18 / M7).
#derive(Eq, Debug)
pub(all) struct QueueMetrics {
  mut proposals : Int
  mut commits : Int
  mut failures : Int
  mut replays : Int
  mut replay_conflicts : Int
  mut bisections : Int
  mut cancellations : Int
  mut reverts_landed : Int
  mut cache_hits : Int
  mut cache_misses : Int
  mut fresh_fallbacks : Int
  mut wasted_validations : Int
  mut gc_expired_candidates : Int
  mut gc_expired_evidence : Int
}

///|
pub fn QueueMetrics::new() -> QueueMetrics {
  {
    proposals: 0,
    commits: 0,
    failures: 0,
    replays: 0,
    replay_conflicts: 0,
    bisections: 0,
    cancellations: 0,
    reverts_landed: 0,
    cache_hits: 0,
    cache_misses: 0,
    fresh_fallbacks: 0,
    wasted_validations: 0,
    gc_expired_candidates: 0,
    gc_expired_evidence: 0,
  }
}

///|
/// Structured error type for every fail-closed commit queue check.
#derive(Eq, Debug)
pub(all) enum QueueError {
  UnknownCandidate(String)
  CandidateAlreadyExists(String)
  InvalidStateTransition(String, String)
  ReadSetStale(String, Array[String])
  WrongCandidateEvidence(String, String)
  EvidenceClosureMismatch(String, String, String)
  EvidenceToolchainMismatch(String, String)
  EvidenceSuperseded(String)
  EvidenceNotAcceptable(String, @rt.EvidenceStatus)
  LeaseConflict(String, String)
  LeaseNotHeld(String, String)
  QueueFull(Int)
  InvalidPrefixLen(Int)
  SpecBatchNotPending(Int)
  SpecBatchNotPassed(Int)
  SpecBatchNotFailed(Int)
  PrefixNotAdmissible(Int, String)
  WholeProgramCheckFailed(Array[String], String)
  CandidateCancelled(String)
  CasPublishConflict(String, String)
  ReplayNotNeeded(String)
  ReplayLimitExceeded(String, Int)
  InvalidRevertTarget(String)
  StoreFailure(String)
  CleanupFault(String)
  ValidationFailedWithCleanup(QueueError, Array[@rt.CleanupFailure])
  CandidateCancelledWithCleanup(
    String,
    @rt.CancelReason,
    Array[@rt.CleanupFailure],
  )
}

///|
/// Transactional snapshot of shared queue head & active queue membership stored in
/// `@rt.TxRef[QueueHeadState]` so head advances, queue updates, and lease releases
/// compose atomically under `@rt.run_tx_with_retry`.
#derive(Eq, Debug)
pub(all) struct QueueHeadState {
  head_rev_seq : Int
  head_rev_id : String
  queue_ids : Array[String]
}

///|
/// Violation reported by `CommitQueue::check_invariants()`.
#derive(Eq, Debug)
pub(all) struct InvariantViolation {
  invariant_id : Int
  name : String
  detail : String
}

///|
/// Structured diagnostic report for a speculative batch evaluation (`eval_spec_batch`).
/// Preserves BOTH the primary validation/check failure (FIRST) AND every cleanup
/// failure observed while releasing the batch worktree (SECOND) — Gap M2.
#derive(Eq, Debug)
pub(all) struct BatchEvalReport {
  prefix_len : Int
  outcome : SpecOutcome
  primary_error : QueueError?
  primary_message : String?
  cleanup_failures : Array[@rt.CleanupFailure]
}

///|
/// Format an operator-facing summary with validation/check failure FIRST and
/// cleanup failure(s) SECOND (never letting cleanup failures overwrite or hide
/// the primary validation failure).
pub fn BatchEvalReport::format_operator_summary(self : BatchEvalReport) -> String {
  let sb = StringBuilder()
  sb.write_string(@debug.to_string(self.outcome))
  match self.primary_message {
    Some(msg) if !msg.is_empty() => {
      sb.write_string("; validation_failure=")
      sb.write_string(msg)
    }
    _ =>
      match self.primary_error {
        Some(err) => {
          sb.write_string("; validation_failure=")
          sb.write_string(@debug.to_string(err))
        }
        None => ()
      }
  }
  if !self.cleanup_failures.is_empty() {
    sb.write_string("; cleanup_failures=[")
    for i in 0..<self.cleanup_failures.length() {
      if i > 0 {
        sb.write_string(" | ")
      }
      let cf = self.cleanup_failures[i]
      sb.write_string(cf.resource)
      sb.write_string(": ")
      sb.write_string(cf.message)
      sb.write_string(" (timed_out=")
      sb.write_string(cf.timed_out.to_string())
      sb.write_string(")")
    }
    sb.write_string("]")
  }
  sb.to_string()
}
