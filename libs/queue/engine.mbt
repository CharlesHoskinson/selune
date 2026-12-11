///|
/// Core Transaction Engine & Speculative Merge Queue (`CommitQueue`).
/// Runs identically in:
/// 1. Pure deterministic single-threaded mode via injected `ValidationServices`
///    (driving 1,000,000 DST schedules and 1:1 Quint ITF trace conformance), AND
/// 2. Production mode backed by real Git worktrees + real `moon check`/`moon test`.
pub struct CommitQueue {
  config : QueueConfig
  services : @rt.ValidationServices
  replay_adapter : ReplayAdapter
  cache : EvidenceCacheAdapter
  leases : LeaseManager
  mut head_rev_seq : Int
  mut head_rev_id : String
  history_seqs : Array[Int]
  history_revs : Array[String]
  mut prev_history_len : Int
  head_versions : Map[Int, Int]
  head_digests : Map[String, String]
  rev_whole_program_ok : Map[Int, Bool]
  candidates : Map[String, CandidateState]
  mut queue : Array[String]
  spec_results : Map[Int, SpecOutcome]
  accepted_commits : Array[CommitAuditRecord]
  committed_rev_seqs : Array[Int]
  committed_cand_ids : Array[String]
  committed_quint_cand_ids : Array[Int]
  cancelled_cand_ids : Array[String]
  cancelled_quint_cand_ids : Array[Int]
  superseded_rev_seqs : Array[Int]
  evidence_ledger : Map[String, StoredEvidence]
  metrics : QueueMetrics
  /// R15.15 (PDF §15 L1381): `ProofContract` is advisory by default (`moon prove`
  /// records evidence without hard-blocking merge) unless `strict_proof_gate: true`
  /// is explicitly enabled.
  mut strict_proof_gate : Bool
  /// Optimistic STM transactional snapshot of queue head & active queue membership.
  head_state_tx : @rt.TxRef[QueueHeadState]
  /// Queue-wide shutdown cancellation token; candidate tokens link as children.
  shutdown_token : @rt.CancelToken
  /// Per-candidate linked `CancelToken`s tripped by supersede, cancel, or shutdown.
  candidate_tokens : Map[String, @rt.CancelToken]
  /// Chronological audit log of every cleanup failure observed by protected brackets.
  cleanup_failures : Array[@rt.CleanupFailure]
  /// Diagnostic reports from `eval_spec_batch` preserving primary validation failure FIRST
  /// and cleanup failures SECOND (Gap M2).
  last_batch_reports : Map[Int, BatchEvalReport]
  mut last_batch_report : BatchEvalReport?
}

///|
/// Default deterministic replay adapter that refreshes read entries to current head
/// and recomputes closure digest (succeeding whenever head digests exist).
pub fn ReplayAdapter::default_deterministic() -> ReplayAdapter {
  {
    replay: (cand, new_head_rev, new_head_seq, head_digests, head_versions) => {
      let updated_reads : Array[ReadEntry] = []
      for re in cand.read_set {
        let actual_digest = match head_digests.get(re.logical_id) {
          Some(d) => d
          None => re.seen_digest
        }
        let def_idx = parse_quint_def_index(re.logical_id)
        let actual_ver = match def_idx {
          Some(di) =>
            match head_versions.get(di) {
              Some(v) => v
              None => re.seen_version
            }
          None => re.seen_version + 1
        }
        updated_reads.push({
          logical_id: re.logical_id,
          seen_digest: actual_digest,
          seen_version: actual_ver,
        })
      }
      let next_gen = cand.generation + 1
      let new_closure = "cl:sha256:\{cand.id}:r\{new_head_seq}:g\{next_gen}:\{new_head_rev}"
      let ob_ids : Array[String] = []
      for ob in cand.obligations {
        ob_ids.push(ob.id)
      }
      Replayed(updated_reads, new_closure, ob_ids)
    },
  }
}

///|
/// Create a new `CommitQueue` using injected `ValidationServices`, optional custom
/// `ReplayAdapter`, and optional `EvidenceCacheAdapter`.
pub fn CommitQueue::new(
  config : QueueConfig,
  services : @rt.ValidationServices,
  replay_adapter? : ReplayAdapter = ReplayAdapter::default_deterministic(),
  cache? : EvidenceCacheAdapter = InMemoryEvidenceCache::new().as_adapter(),
  strict_proof_gate? : Bool = false,
) -> CommitQueue {
  let init_rev = (services.store.head_revision)()
  let init_digests = (services.store.head_digests)()
  let head_versions : Map[Int, Int] = Map([])
  for d in config.quint_defs {
    head_versions[d] = 1
    let key = quint_def_key(d)
    if init_digests.get(key) is None {
      init_digests[key] = "if:sha256:def\{d}:v1"
    }
  }
  let rev_whole_program_ok : Map[Int, Bool] = Map([])
  rev_whole_program_ok[0] = true
  let spec_results : Map[Int, SpecOutcome] = Map([])
  for k in 1..<=config.max_speculation_depth {
    spec_results[k] = SpecPending
  }
  {
    config,
    services,
    replay_adapter,
    cache,
    leases: LeaseManager::new(),
    head_rev_seq: 0,
    head_rev_id: init_rev,
    history_seqs: [0],
    history_revs: [init_rev],
    prev_history_len: 1,
    head_versions,
    head_digests: init_digests,
    rev_whole_program_ok,
    candidates: Map([]),
    queue: [],
    spec_results,
    accepted_commits: [],
    committed_rev_seqs: [0],
    committed_cand_ids: [],
    committed_quint_cand_ids: [],
    cancelled_cand_ids: [],
    cancelled_quint_cand_ids: [],
    superseded_rev_seqs: [],
    evidence_ledger: Map([]),
    metrics: QueueMetrics::new(),
    strict_proof_gate,
    head_state_tx: @rt.TxRef::new({
      head_rev_seq: 0,
      head_rev_id: init_rev,
      queue_ids: [],
    }),
    shutdown_token: @rt.CancelToken::new(),
    candidate_tokens: Map([]),
    cleanup_failures: [],
    last_batch_reports: Map([]),
    last_batch_report: None,
  }
}

///|
/// Return the current monotonic STM version of `CommitQueue`'s shared head/queue state.
pub fn CommitQueue::head_tx_version(self : CommitQueue) -> UInt64 {
  self.head_state_tx.version()
}

///|
/// Read the latest committed `QueueHeadState` from `CommitQueue`'s transactional ref.
pub fn CommitQueue::head_tx_snapshot(self : CommitQueue) -> QueueHeadState {
  self.head_state_tx.unsafe_get()
}

///|
/// Return (or create) the linked child `CancelToken` for `cand_id`.
/// Automatically observes queue-wide `shutdown(...)` as well as candidate-level
/// `supersede_candidate(...)` and `cancel_candidate(...)`.
pub fn CommitQueue::candidate_token(
  self : CommitQueue,
  cand_id : String,
) -> @rt.CancelToken {
  match self.candidate_tokens.get(cand_id) {
    Some(tok) => tok
    None => {
      let tok = self.shutdown_token.child()
      self.candidate_tokens[cand_id] = tok
      tok
    }
  }
}

///|
/// Initiate queue-wide graceful shutdown, cancelling the root `shutdown_token`
/// (propagating `Shutdown(reason)` to all active candidate tokens while shielding
/// in-flight cleanup sections).
pub fn CommitQueue::shutdown(self : CommitQueue, reason : String) -> Unit {
  self.shutdown_token.cancel(Shutdown(reason))
  self.services.record_trace("queue", "shutdown", None, "reason=\{reason}")
}

///|
/// Mark a candidate's token as `Superseded(superseded_by)` so in-flight or
/// pending validation/batch checks interrupt cooperatively while shielded
/// worktree cleanup still executes.
pub fn CommitQueue::supersede_candidate(
  self : CommitQueue,
  cand_id : String,
  superseded_by : String,
) -> Unit {
  let tok = self.candidate_token(cand_id)
  tok.cancel(Superseded(superseded_by))
  self.services.record_trace(
    "queue",
    "supersede",
    Some(cand_id),
    "superseded_by=\{superseded_by}",
  )
}

///|
/// Return a copy of all `CleanupFailure`s recorded by protected brackets in this queue.
pub fn CommitQueue::recorded_cleanup_failures(
  self : CommitQueue,
) -> Array[@rt.CleanupFailure] {
  self.cleanup_failures.copy()
}

///|
/// Return the most recent `BatchEvalReport` (optionally scoped to `prefix_len`),
/// preserving BOTH primary validation failure (FIRST) and cleanup failures (SECOND).
pub fn CommitQueue::last_batch_eval_report(
  self : CommitQueue,
  prefix_len? : Int? = None,
) -> BatchEvalReport? {
  match prefix_len {
    Some(k) => self.last_batch_reports.get(k)
    None => self.last_batch_report
  }
}

///|
/// V2-5 / O1: In advisory proof mode (`strict_proof_gate == false`), ONLY
/// `Proved`, `Unknown`, `Unsupported`, and `Timeout` are non-blocking.
/// Refutations (`Failed`, `Disproved`, `Counterexample`) and execution faults
/// (`Cancelled`, `ToolError`) or test-only `Passed` are ALWAYS rejected.
fn is_advisory_proof_status(status : @rt.EvidenceStatus) -> Bool {
  match status {
    Proved | Unknown | Unsupported | Timeout => true
    Failed
    | Disproved
    | Counterexample
    | Cancelled
    | ToolError
    | Passed => false
  }
}

///|
fn CommitQueue::record_cleanup_failures(
  self : CommitQueue,
  cand_id : String?,
  failures : Array[@rt.CleanupFailure],
) -> Unit {
  for cf in failures {
    self.cleanup_failures.push(cf)
    self.services.record_trace(
      "cleanup",
      "failed",
      cand_id,
      "resource=\{cf.resource} timed_out=\{cf.timed_out} msg=\{cf.message}",
    )
  }
}

///|
/// Explicitly enable or disable strict `ProofContract` merge gating (R15.15).
/// Default is `false` (advisory: `moon prove` records evidence without hard-blocking merge).
pub fn CommitQueue::set_strict_proof_gate(
  self : CommitQueue,
  strict : Bool,
) -> Unit {
  self.strict_proof_gate = strict
}

///|
/// Convenience constructor initializing the exact bounded domain of `spec/commit_queue.qnt`
/// (`CANDS={1,2,3}`, `DEFS={1,2}`, `HOTSPOTS={1}`, `MAX_SPEC_DEPTH=3`) backed by the REAL
/// `CommitQueue` engine and injected deterministic `ValidationServices`.
pub fn CommitQueue::new_quint_domain(
  services : @rt.ValidationServices,
  toolchain_digest? : String = "tc:sha256:quint-sim",
  replay_adapter? : ReplayAdapter = ReplayAdapter::default_deterministic(),
  cache? : EvidenceCacheAdapter = InMemoryEvidenceCache::new().as_adapter(),
  strict_proof_gate? : Bool = false,
) -> CommitQueue {
  let cfg = QueueConfig::default(toolchain_digest)
  CommitQueue::new(
    cfg,
    services,
    replay_adapter~,
    cache~,
    strict_proof_gate~,
  )
}

///|
/// Read-set commit check against current head digests (and versions for Quint defs).
/// Returns `[]` iff every entry in `cand.read_set` matches current head; otherwise
/// returns the exact list of moved `LogicalDefId`s.
pub fn CommitQueue::check_read_set_against(
  self : CommitQueue,
  read_set : Array[ReadEntry],
  digests : Map[String, String],
  versions : Map[Int, Int],
) -> Array[String] {
  let _ = self
  let moved : Array[String] = []
  for entry in read_set {
    let mut mismatched = false
    if entry.seen_version < 0 {
      mismatched = true
    } else if entry.seen_version > 0 {
      match parse_quint_def_index(entry.logical_id) {
        Some(di) =>
          match versions.get(di) {
            Some(v) =>
              if v < 1 || !@kproofs.read_entry_matches(entry.seen_version, v) {
                mismatched = true
              }
            None => mismatched = true
          }
        None => ()
      }
    }
    if !entry.seen_digest.is_empty() {
      match digests.get(entry.logical_id) {
        Some(actual) => if actual != entry.seen_digest { mismatched = true }
        None => mismatched = true
      }
    }
    if mismatched {
      moved.push(entry.logical_id)
    }
  }
  moved
}

///|
pub fn CommitQueue::read_set_matches_head(
  self : CommitQueue,
  cand : CandidateState,
) -> Bool {
  self
    .check_read_set_against(cand.read_set, self.head_digests, self.head_versions)
    .is_empty()
}

///|
fn CommitQueue::has_valid_evidence(
  self : CommitQueue,
  cand : CandidateState,
) -> Bool {
  let _ = self
  cand.evidence_valid &&
  !cand.closure_digest.is_empty() &&
  cand.evidence_closure == cand.closure_digest &&
  (cand.quint_id == 0 ||
  @kproofs.evidence_binding_ok(
    cand.quint_closure_digest,
    cand.quint_evidence_closure,
    cand.evidence_valid,
  ))
}

///|
fn CommitQueue::reset_all_spec_results(self : CommitQueue) -> Unit {
  for k in 1..<=self.config.max_speculation_depth {
    self.spec_results[k] = SpecPending
  }
}

///|
fn CommitQueue::snapshot_prev_history_len(self : CommitQueue) -> Unit {
  self.prev_history_len = self.history_seqs.length()
}

///|
/// Propose a new candidate (ordinary edit or revert) based on current head.
pub fn CommitQueue::propose(
  self : CommitQueue,
  spec : CandidateSpec,
) -> Result[String, QueueError] {
  if array_contains_str(self.cancelled_cand_ids, spec.id) {
    return Err(CandidateCancelled(spec.id))
  }
  if array_contains_str(self.committed_cand_ids, spec.id) {
    return Err(CandidateAlreadyExists(spec.id))
  }
  match self.candidates.get(spec.id) {
    Some(existing) =>
      if existing.status != Idle {
        return Err(CandidateAlreadyExists(spec.id))
      }
    None => ()
  }
  if spec.is_revert {
    let target_ok = spec.revert_target_seq > 0 &&
      array_contains_int(self.committed_rev_seqs, spec.revert_target_seq)
    if !target_ok {
      let label = match spec.revert_target_rev {
        Some(r) => r
        None => "rev:\{spec.revert_target_seq}"
      }
      return Err(InvalidRevertTarget(label))
    }
  }
  let qid = match spec.quint_id {
    Some(i) => i
    None => 0
  }
  let q_read_map = build_quint_read_map(self.config.quint_defs, spec.read_set)
  let q_digest = if qid > 0 {
    compute_quint_closure_digest(
      qid,
      spec.base_seq,
      1,
      q_read_map,
      spec.write_def_ids,
    )
  } else {
    0
  }
  let closure = if spec.closure_digest.is_empty() {
    "cl:sha256:\{spec.id}:r\{spec.base_seq}:g1"
  } else {
    spec.closure_digest
  }
  let now = (self.services.clock.now_ms)()
  let state : CandidateState = {
    id: spec.id,
    quint_id: qid,
    status: Proposed,
    base_rev: spec.base_rev,
    base_seq: spec.base_seq,
    read_set: spec.read_set.copy(),
    write_defs: spec.write_defs.copy(),
    write_def_ids: sort_unique_ints(spec.write_def_ids),
    write_digests: clone_str_map(spec.write_digests),
    touched_seams: spec.touched_seams.copy(),
    needs_leases: spec.needs_leases.copy(),
    obligations: spec.obligations.copy(),
    fallback_ratio: spec.fallback_ratio,
    is_large_change: spec.is_large_change,
    is_revert: spec.is_revert,
    revert_target_rev: spec.revert_target_rev,
    revert_target_seq: spec.revert_target_seq,
    generation: 1,
    closure_digest: closure,
    quint_closure_digest: q_digest,
    evidence_valid: false,
    evidence_closure: "",
    quint_evidence_closure: 0,
    evidence_ids: [],
    alone_valid: spec.alone_valid,
    replay_count: 0,
    created_at_ms: now,
    terminated_at_ms: None,
    worktree_active: true,
    conflict_report: None,
  }
  self.snapshot_prev_history_len()
  self.candidates[spec.id] = state
  self.candidate_tokens[spec.id] = self.shutdown_token.child()
  self.metrics.proposals = self.metrics.proposals + 1
  self.services.record_trace(
    "queue",
    if spec.is_revert { "propose_revert" } else { "propose" },
    Some(spec.id),
    "base=\{spec.base_rev} closure=\{closure}",
  )
  Ok(spec.id)
}

///|
/// Enqueue a `revert` of an accepted revision as an ordinary queued candidate (Sec 18).
/// Automatically builds the inverse write digests restoring prior state at `target_rev`.
pub fn CommitQueue::enqueue_revert(
  self : CommitQueue,
  cand_id : String,
  target_rev : String,
) -> Result[String, QueueError] {
  let mut target_record : CommitAuditRecord? = None
  for rec in self.accepted_commits {
    if rec.rev == target_rev {
      target_record = Some(rec)
      break
    }
  }
  let rec = match target_record {
    Some(r) => r
    None => return Err(InvalidRevertTarget(target_rev))
  }
  // Build read set checking current head digests for every definition touched by target_rev,
  // and inverse write digests restoring the pre-commit digest recorded in head_digests_at_commit.
  let read_set : Array[ReadEntry] = []
  let write_defs : Array[String] = []
  let write_def_ids : Array[Int] = []
  let write_digests : Map[String, String] = Map([])
  for entry in rec.read_set {
    let cur_digest = match self.head_digests.get(entry.logical_id) {
      Some(d) => d
      None => entry.seen_digest
    }
    let cur_ver = match parse_quint_def_index(entry.logical_id) {
      Some(di) =>
        match self.head_versions.get(di) {
          Some(v) => v
          None => entry.seen_version
        }
      None => entry.seen_version
    }
    read_set.push({
      logical_id: entry.logical_id,
      seen_digest: cur_digest,
      seen_version: cur_ver,
    })
  }
  rec.head_digests_at_commit.each((def_id, old_digest) => {
    let cur = match self.head_digests.get(def_id) {
      Some(d) => d
      None => ""
    }
    if cur != old_digest {
      write_defs.push(def_id)
      match parse_quint_def_index(def_id) {
        Some(di) => write_def_ids.push(di)
        None => ()
      }
      write_digests[def_id] = old_digest
    }
  })
  let closure = "cl:sha256:\{cand_id}:revert:\{target_rev}:r\{self.head_rev_seq}"
  let ob : @rt.ObligationSpec = {
    id: "ob:revert:\{target_rev}",
    kind: UnitTest,
    subject_candidate: cand_id,
    closure_digest: closure,
    target_pkg: "revert",
  }
  self.propose({
    id: cand_id,
    quint_id: None,
    base_rev: self.head_rev_id,
    base_seq: self.head_rev_seq,
    read_set,
    write_defs,
    write_def_ids,
    write_digests,
    touched_seams: write_defs.copy(),
    needs_leases: [],
    obligations: [ob],
    fallback_ratio: 0.0,
    is_large_change: false,
    is_revert: true,
    revert_target_rev: Some(target_rev),
    revert_target_seq: rec.rev_seq,
    alone_valid: true,
    closure_digest: closure,
  })
}

///|
/// Acquire a short hotspot lease for an active candidate.
pub fn CommitQueue::acquire_lease(
  self : CommitQueue,
  cand_id : String,
  resource_id : String,
  ttl_ms? : Int64 = -1L,
) -> Result[Lease, QueueError] {
  let cand = match self.candidates.get(cand_id) {
    Some(c) => c
    None => return Err(UnknownCandidate(cand_id))
  }
  match cand.status {
    Proposed | Validated | Queued => ()
    _ =>
      return Err(
        InvalidStateTransition(cand_id, "acquire_lease requires active candidate"),
      )
  }
  if !array_contains_str(cand.needs_leases, resource_id) {
    return Err(LeaseNotHeld(cand_id, resource_id))
  }
  let now = (self.services.clock.now_ms)()
  let effective_ttl = if ttl_ms <= 0L {
    self.config.default_lease_ttl_ms
  } else {
    ttl_ms
  }
  match self.leases.acquire(resource_id, cand_id, now, effective_ttl) {
    Ok(lease) => {
      self.snapshot_prev_history_len()
      self.services.record_trace(
        "lease",
        "acquire",
        Some(cand_id),
        "resource=\{resource_id} token=\{lease.fencing_token}",
      )
      Ok(lease)
    }
    Err(existing) => Err(LeaseConflict(resource_id, existing.holder))
  }
}

///|
/// Release or expire a hotspot lease. If holder was queued, invalidates pending/passed
/// speculative batch results immediately so no batch publishes without its lease.
pub fn CommitQueue::release_lease(
  self : CommitQueue,
  cand_id : String,
  resource_id : String,
) -> Result[Unit, QueueError] {
  let released = self.leases.release(resource_id, cand_id)
  if !released {
    return Err(LeaseNotHeld(cand_id, resource_id))
  }
  self.snapshot_prev_history_len()
  if array_contains_str(self.queue, cand_id) {
    self.reset_all_spec_results()
  }
  self.services.record_trace(
    "lease",
    "release",
    Some(cand_id),
    "resource=\{resource_id}",
  )
  Ok(())
}

///|
/// Validate a `Proposed` candidate in isolation using the evidence cache + sandboxed
/// ValidationServices inside cancellation-protected bounded cleanup (`bracket_protected_sync`).
/// Supports optional `external_verdicts` (to test rejection of wrong-candidate / stale / timeout evidence).
pub fn CommitQueue::validate_candidate(
  self : CommitQueue,
  cand_id : String,
  external_verdicts? : Array[@rt.EvidenceVerdict] = [],
) -> Result[CandidateState, QueueError] {
  if array_contains_str(self.cancelled_cand_ids, cand_id) {
    return Err(CandidateCancelled(cand_id))
  }
  let cand = match self.candidates.get(cand_id) {
    Some(c) => c
    None => return Err(UnknownCandidate(cand_id))
  }
  if cand.status != Proposed {
    return Err(
      InvalidStateTransition(cand_id, "validate requires Proposed state"),
    )
  }
  let now = (self.services.clock.now_ms)()
  let token = self.candidate_token(cand_id)
  if token.is_effectively_cancelled() {
    let reason = match token.reason() {
      Some(r) => r
      None => @rt.CancelReason::UserRequested("validation cancelled")
    }
    ignore(self.cancel_candidate(cand_id, reason))
    return Err(CandidateCancelled(cand_id))
  }

  // Run validation (including external verdict auditing on the CLI path — Gap M1)
  // inside the cancellation-protected bounded `worktree:<cand_id>` bracket!
  let bracket_out : @rt.Outcome[Array[@rt.EvidenceVerdict], QueueError] = @rt.bracket_protected_sync(
    "worktree:\{cand_id}",
    token,
    self.services.clock,
    self.config.cleanup_timeout_ms,
    () =>
      match (self.services.store.create_worktree)(cand.id, cand.base_rev) {
        Ok(wt) => Success(wt)
        Err(se) => Failure(StoreFailure(se.message))
      },
    wt =>
      match (self.services.store.remove_worktree)(wt) {
        Ok(_) => Ok(())
        Err(se) => Err("leaked worktree=\{wt.id} path=\{wt.path}: \{se.message}")
      },
    (wt, tok) => {
      if tok.is_effectively_cancelled() {
        let r = match tok.reason() {
          Some(reason) => reason
          None => @rt.CancelReason::UserRequested("validation cancelled")
        }
        return Interrupted(r)
      }
      self.services.record_trace(
        "bracket",
        "enter",
        Some(cand_id),
        "resource=worktree:\{cand_id} worktree=\{wt.id} path=\{wt.path} external_verdicts=\{external_verdicts.length()}",
      )
      // If external verdicts were supplied, strictly audit EVERY verdict AND verify
      // complete obligation coverage + proof-vs-test distinction (P0-04 / P1-08 / F06 / M1 / V2-5)
      // INSIDE the `worktree:<cand_id>` bracket so worktree lifecycle & cleanup failures
      // are uniformly enforced on both direct and CLI paths.
      if !external_verdicts.is_empty() {
        let accepted_verdicts : Array[@rt.EvidenceVerdict] = []
        let accepted_by_ob : Map[String, @rt.EvidenceVerdict] = Map([])
        let ob_by_id : Map[String, @rt.ObligationSpec] = Map([])
        for ob in cand.obligations {
          ob_by_id[ob.id] = ob
        }
        for v in external_verdicts {
          if tok.is_effectively_cancelled() {
            let r = match tok.reason() {
              Some(reason) => reason
              None => @rt.CancelReason::UserRequested("validation cancelled")
            }
            return Interrupted(r)
          }
          match
            verify_evidence_binding(
              v,
              cand.id,
              cand.closure_digest,
              self.config.toolchain_digest,
            ) {
            Ok(_) => {
              accepted_verdicts.push(v)
              accepted_by_ob[v.obligation_id] = v
            }
            Err(err) => {
              // R15.15 / V2-5: ProofContract is advisory by default ONLY for inconclusive
              // statuses (`Unknown`, `Unsupported`, `Timeout`) when produced by `moon-prove`
              // and `strict_proof_gate: false`. Refutations (`Failed`, `Disproved`,
              // `Counterexample`) and execution faults are ALWAYS rejected.
              let advisory_proof = match (err, ob_by_id.get(v.obligation_id)) {
                (EvidenceNotAcceptable(_, st), Some(ob)) =>
                  !self.strict_proof_gate &&
                  ob.kind == ProofContract &&
                  v.verification_method == "moon-prove" &&
                  is_advisory_proof_status(st)
                _ => false
              }
              if advisory_proof {
                accepted_verdicts.push(v)
                accepted_by_ob[v.obligation_id] = v
                self.services.record_trace(
                  "proof_advisory",
                  "recorded",
                  Some(cand_id),
                  "obligation=\{v.obligation_id} status=\{@debug.to_string(v.status)} strict=false",
                )
              } else {
                return Failure(err)
              }
            }
          }
        }
        // Check completeness & method/status discipline against every required obligation.
        for ob in cand.obligations {
          match accepted_by_ob.get(ob.id) {
            None =>
              return Failure(
                EvidenceNotAcceptable(ob.id, @rt.EvidenceStatus::Unknown),
              )
            Some(v) =>
              match ob.kind {
                ProofContract =>
                  if v.verification_method != "moon-prove" ||
                    (self.strict_proof_gate && v.status != Proved) ||
                    (!self.strict_proof_gate &&
                    !is_advisory_proof_status(v.status)) {
                    return Failure(EvidenceNotAcceptable(ob.id, v.status))
                  }
                TypeCheck | WholeProgramCheck =>
                  if v.verification_method != "moon-check" {
                    return Failure(EvidenceNotAcceptable(ob.id, v.status))
                  }
                _ => ()
              }
          }
        }
        if tok.is_effectively_cancelled() {
          let r = match tok.reason() {
            Some(reason) => reason
            None => @rt.CancelReason::UserRequested("validation cancelled")
          }
          return Interrupted(r)
        }
        return Success(accepted_verdicts)
      }
      if !cand.alone_valid {
        return Failure(
          EvidenceNotAcceptable("alone_obligations", @rt.EvidenceStatus::Failed),
        )
      }
      let collected : Array[@rt.EvidenceVerdict] = []
      // If fallback_ratio > 0 (ReplaceFileRegion present), bypass cache reuse and force fresh revalidation.
      let allow_cache = cand.fallback_ratio == 0.0
      if cand.obligations.is_empty() {
        // Default single package check verdict bound to candidate's exact closure.
        let ck = (self.services.compiler.check_package)(
          wt,
          cand.id,
          "default",
          cand.closure_digest,
        )
        if tok.is_effectively_cancelled() {
          let r = match tok.reason() {
            Some(reason) => reason
            None => @rt.CancelReason::UserRequested("validation cancelled")
          }
          return Interrupted(r)
        }
        let verdict : @rt.EvidenceVerdict = {
          evidence_id: "ev:pkg:\{cand.id}:\{cand.closure_digest}",
          subject_candidate: ck.subject_candidate,
          closure_digest: ck.closure_digest,
          obligation_id: "pkg_check",
          status: ck.status,
          verification_method: "moon-check",
          toolchain_digest: ck.toolchain_digest,
          receipt_digest: ck.receipt_digest,
          duration_ms: ck.duration_ms,
          superseded: false,
        }
        match
          verify_evidence_binding(
            verdict,
            cand.id,
            cand.closure_digest,
            self.config.toolchain_digest,
          ) {
          Ok(_) => collected.push(verdict)
          Err(e) => return Failure(e)
        }
      } else {
        for ob in cand.obligations {
          if tok.is_effectively_cancelled() {
            let r = match tok.reason() {
              Some(reason) => reason
              None => @rt.CancelReason::UserRequested("validation cancelled")
            }
            return Interrupted(r)
          }
          let spec : @rt.ObligationSpec = {
            ..ob,
            subject_candidate: cand.id,
            closure_digest: cand.closure_digest,
          }
          let vmethod = match ob.kind {
            ProofContract => "moon-prove"
            TypeCheck | WholeProgramCheck => "moon-check"
            _ => "moon-test"
          }
          let cache_key : EvidenceCacheKey = {
            closure_digest: cand.closure_digest,
            obligation_id: spec.id,
            verification_method: vmethod,
            toolchain_digest: self.config.toolchain_digest,
          }
          let mut verdict_opt : @rt.EvidenceVerdict? = None
          if allow_cache {
            match (self.cache.lookup)(cache_key) {
              Ok(Some(cached)) => {
                // Re-bind candidate subject ONLY when closure & toolchain match identically.
                if cached.closure_digest == cand.closure_digest &&
                  cached.toolchain_digest == self.config.toolchain_digest &&
                  cached.obligation_id == spec.id &&
                  !cached.superseded &&
                  cached.status.is_acceptable_terminal() &&
                  (ob.kind != ProofContract ||
                  (cached.status == Proved &&
                  cached.verification_method == "moon-prove")) {
                  self.metrics.cache_hits = self.metrics.cache_hits + 1
                  verdict_opt = Some({
                    ..cached,
                    subject_candidate: cand.id,
                  })
                }
              }
              Ok(None) =>
                self.metrics.cache_misses = self.metrics.cache_misses + 1
              Err(_) =>
                // Architecture Sec 22: cache unavailable -> run checks fresh!
                self.metrics.fresh_fallbacks = self.metrics.fresh_fallbacks + 1
            }
          }
          let verdict = match verdict_opt {
            Some(v) => v
            None => {
              let fresh = match ob.kind {
                ProofContract => (self.services.proofs.run_proof)(wt, spec)
                TypeCheck | WholeProgramCheck => {
                  let ck = (self.services.compiler.check_package)(
                    wt,
                    cand.id,
                    spec.target_pkg,
                    cand.closure_digest,
                  )
                  {
                    evidence_id: "ev:chk:\{cand.id}:\{spec.id}:\{cand.closure_digest}",
                    subject_candidate: ck.subject_candidate,
                    closure_digest: ck.closure_digest,
                    obligation_id: spec.id,
                    status: ck.status,
                    verification_method: vmethod,
                    toolchain_digest: ck.toolchain_digest,
                    receipt_digest: ck.receipt_digest,
                    duration_ms: ck.duration_ms,
                    superseded: false,
                  }
                }
                _ => (self.services.tests.run_obligation)(wt, spec)
              }
              if fresh.status.is_acceptable_terminal() {
                ignore((self.cache.put)(cache_key, fresh))
              }
              fresh
            }
          }
          if tok.is_effectively_cancelled() {
            let r = match tok.reason() {
              Some(reason) => reason
              None => @rt.CancelReason::UserRequested("validation cancelled")
            }
            return Interrupted(r)
          }
          // Record every produced verdict (including Timeout/Failed!) in evidence ledger.
          self.evidence_ledger[verdict.evidence_id] = {
            verdict,
            created_at_ms: now,
            referenced_by_rev: None,
            superseded: false,
            superseded_by: None,
          }
          match
            verify_evidence_binding(
              verdict,
              cand.id,
              cand.closure_digest,
              self.config.toolchain_digest,
            ) {
            Ok(_) =>
              // Enforce exact obligation identity match + ProofContract discipline (P1-08 / F06 / R15.15).
              if verdict.obligation_id != spec.id {
                return Failure(EvidenceNotAcceptable(ob.id, @rt.EvidenceStatus::Unknown))
              } else if ob.kind == ProofContract &&
                verdict.verification_method != "moon-prove" {
                return Failure(EvidenceNotAcceptable(ob.id, verdict.status))
              } else if ob.kind == ProofContract &&
                verdict.status != Proved &&
                self.strict_proof_gate {
                return Failure(EvidenceNotAcceptable(ob.id, verdict.status))
              } else {
                collected.push(verdict)
              }
            Err(e) =>
              // R15.15 (PDF §15 L1381): `moon prove` records evidence in advisory mode by
              // default without hard-blocking merge unless `strict_proof_gate: true`.
              match e {
                EvidenceNotAcceptable(_, st) =>
                  if ob.kind == ProofContract &&
                    !self.strict_proof_gate &&
                    verdict.obligation_id == spec.id &&
                    verdict.verification_method == "moon-prove" &&
                    is_advisory_proof_status(st) {
                    self.services.record_trace(
                      "proof_advisory",
                      "recorded",
                      Some(cand_id),
                      "obligation=\{spec.id} status=\{@debug.to_string(verdict.status)} strict=false",
                    )
                    collected.push(verdict)
                  } else {
                    return Failure(e)
                  }
                _ => return Failure(e)
              }
          }
        }
      }
      Success(collected)
    },
  )

  self.snapshot_prev_history_len()
  match bracket_out {
    Success(verdicts) => {
      let ev_ids : Array[String] = []
      for v in verdicts {
        self.evidence_ledger[v.evidence_id] = {
          verdict: v,
          created_at_ms: now,
          referenced_by_rev: None,
          superseded: false,
          superseded_by: None,
        }
        ev_ids.push(v.evidence_id)
      }
      cand.status = Validated
      cand.evidence_valid = true
      cand.evidence_closure = cand.closure_digest
      cand.quint_evidence_closure = cand.quint_closure_digest
      cand.evidence_ids = ev_ids
      self.services.record_trace(
        "validate",
        "passed",
        Some(cand_id),
        "closure=\{cand.closure_digest} verdicts=\{ev_ids.length()}",
      )
      Ok(cand)
    }
    Failure(err) => {
      cand.status = Failed
      cand.evidence_valid = false
      cand.evidence_closure = ""
      cand.quint_evidence_closure = 0
      cand.terminated_at_ms = Some(now)
      ignore(self.leases.release_all_for(cand_id))
      self.metrics.failures = self.metrics.failures + 1
      self.services.record_trace(
        "validate",
        "failed",
        Some(cand_id),
        "err=\{@debug.to_string(err)}",
      )
      Err(err)
    }
    FailureWithCleanup(err, cleanup_errs) => {
      cand.status = Failed
      cand.evidence_valid = false
      cand.evidence_closure = ""
      cand.quint_evidence_closure = 0
      cand.terminated_at_ms = Some(now)
      ignore(self.leases.release_all_for(cand_id))
      self.metrics.failures = self.metrics.failures + 1
      self.record_cleanup_failures(Some(cand_id), cleanup_errs)
      self.services.record_trace(
        "validate",
        "failed_with_cleanup",
        Some(cand_id),
        "err=\{@debug.to_string(err)} cleanup_failures=\{@debug.to_string(cleanup_errs)}",
      )
      Err(ValidationFailedWithCleanup(err, cleanup_errs))
    }
    Interrupted(reason) => {
      ignore(self.cancel_candidate(cand_id, reason))
      Err(CandidateCancelled(cand_id))
    }
    InterruptedWithCleanup(reason, cleanup_errs) => {
      self.record_cleanup_failures(Some(cand_id), cleanup_errs)
      ignore(self.cancel_candidate(cand_id, reason))
      Err(CandidateCancelledWithCleanup(cand_id, reason, cleanup_errs))
    }
    Defect(d) => {
      cand.status = Failed
      cand.evidence_valid = false
      cand.evidence_closure = ""
      cand.quint_evidence_closure = 0
      cand.terminated_at_ms = Some(now)
      ignore(self.leases.release_all_for(cand_id))
      self.metrics.failures = self.metrics.failures + 1
      self.services.record_trace(
        "validate",
        "defect",
        Some(cand_id),
        "msg=\{d.message} loc=\{d.location}",
      )
      Err(CleanupFault(d.message))
    }
  }
}

///|
/// Enqueue a `Validated` candidate whose read-set matches current head and whose
/// evidence matches its exact closure into the speculative merge queue.
pub fn CommitQueue::enqueue_candidate(
  self : CommitQueue,
  cand_id : String,
) -> Result[Unit, QueueError] {
  if array_contains_str(self.cancelled_cand_ids, cand_id) {
    return Err(CandidateCancelled(cand_id))
  }
  let cand = match self.candidates.get(cand_id) {
    Some(c) => c
    None => return Err(UnknownCandidate(cand_id))
  }
  let tok = self.candidate_token(cand_id)
  if tok.is_effectively_cancelled() {
    let reason = match tok.reason() {
      Some(r) => r
      None => @rt.CancelReason::UserRequested("enqueue cancelled")
    }
    ignore(self.cancel_candidate(cand_id, reason))
    return Err(CandidateCancelled(cand_id))
  }
  if cand.status != Validated {
    return Err(
      InvalidStateTransition(cand_id, "enqueue requires Validated state"),
    )
  }
  if array_contains_str(self.queue, cand_id) {
    return Err(InvalidStateTransition(cand_id, "candidate already queued"))
  }
  if self.queue.length() >= self.config.max_speculation_depth {
    return Err(QueueFull(self.config.max_speculation_depth))
  }
  if !self.has_valid_evidence(cand) {
    return Err(
      EvidenceClosureMismatch(
        cand_id,
        cand.closure_digest,
        cand.evidence_closure,
      ),
    )
  }
  let moved = self.check_read_set_against(
    cand.read_set,
    self.head_digests,
    self.head_versions,
  )
  if !moved.is_empty() {
    return Err(ReadSetStale(cand_id, moved))
  }
  self.snapshot_prev_history_len()
  cand.status = Queued
  self.queue.push(cand_id)
  let new_pos = self.queue.length()
  self.spec_results[new_pos] = SpecPending
  ignore(
    @rt.run_tx_with_retry(4, tx => {
      let cur = tx.get(self.head_state_tx)
      tx.set(self.head_state_tx, {
        ..cur,
        queue_ids: self.queue.copy(),
      })
    }),
  )
  self.services.record_trace(
    "queue",
    "enqueue",
    Some(cand_id),
    "pos=\{new_pos}",
  )
  Ok(())
}

///|
/// Semantic replay of a stale candidate (`Proposed | Validated`) onto current head.
/// Increments generation, refreshes read set, recomputes closure digest, and
/// STRICTLY INVALIDATES prior evidence so stale closure evidence can never be reused.
pub fn CommitQueue::replay_candidate(
  self : CommitQueue,
  cand_id : String,
  force_outcome? : Bool? = None,
) -> Result[CandidateState, QueueError] {
  if array_contains_str(self.cancelled_cand_ids, cand_id) {
    return Err(CandidateCancelled(cand_id))
  }
  let cand = match self.candidates.get(cand_id) {
    Some(c) => c
    None => return Err(UnknownCandidate(cand_id))
  }
  let tok = self.candidate_token(cand_id)
  if tok.is_effectively_cancelled() {
    let reason = match tok.reason() {
      Some(r) => r
      None => @rt.CancelReason::UserRequested("replay cancelled")
    }
    ignore(self.cancel_candidate(cand_id, reason))
    return Err(CandidateCancelled(cand_id))
  }
  match cand.status {
    Proposed | Validated => ()
    _ =>
      return Err(
        InvalidStateTransition(cand_id, "replay requires Proposed or Validated"),
      )
  }
  let moved = self.check_read_set_against(
    cand.read_set,
    self.head_digests,
    self.head_versions,
  )
  if moved.is_empty() {
    return Err(ReplayNotNeeded(cand_id))
  }
  if force_outcome is None && cand.replay_count >= self.config.max_replay_attempts {
    let now = (self.services.clock.now_ms)()
    self.snapshot_prev_history_len()
    cand.status = Failed
    cand.evidence_valid = false
    cand.evidence_closure = ""
    cand.quint_evidence_closure = 0
    cand.terminated_at_ms = Some(now)
    ignore(self.leases.release_all_for(cand_id))
    self.metrics.replay_conflicts = self.metrics.replay_conflicts + 1
    return Err(ReplayLimitExceeded(cand_id, self.config.max_replay_attempts))
  }
  let outcome : ReplayOutcome = match force_outcome {
    Some(true) =>
      (self.replay_adapter.replay)(
        cand,
        self.head_rev_id,
        self.head_rev_seq,
        self.head_digests,
        self.head_versions,
      )
    Some(false) =>
      ReplayConflict({
        candidate_id: cand_id,
        base_rev: cand.base_rev,
        head_rev: self.head_rev_id,
        changed_defs: moved,
        reason: "semantic replay conflict",
      })
    None =>
      (self.replay_adapter.replay)(
        cand,
        self.head_rev_id,
        self.head_rev_seq,
        self.head_digests,
        self.head_versions,
      )
  }
  let now = (self.services.clock.now_ms)()
  self.snapshot_prev_history_len()
  match outcome {
    Replayed(new_reads, new_closure, _affected_obs) => {
      let next_gen = cand.generation + 1
      let q_read_map = build_quint_read_map(self.config.quint_defs, new_reads)
      let new_q_digest = if cand.quint_id > 0 {
        compute_quint_closure_digest(
          cand.quint_id,
          self.head_rev_seq,
          next_gen,
          q_read_map,
          cand.write_def_ids,
        )
      } else {
        0
      }
      cand.status = Proposed
      cand.base_rev = self.head_rev_id
      cand.base_seq = self.head_rev_seq
      cand.read_set = new_reads
      cand.generation = next_gen
      cand.replay_count = cand.replay_count + 1
      cand.closure_digest = new_closure
      cand.quint_closure_digest = new_q_digest
      // CRITICAL: invalidate all prior evidence bound to old closure!
      cand.evidence_valid = false
      cand.evidence_closure = ""
      cand.quint_evidence_closure = 0
      cand.evidence_ids = []
      self.metrics.replays = self.metrics.replays + 1
      self.services.record_trace(
        "replay",
        "succeeded",
        Some(cand_id),
        "new_base=\{self.head_rev_id} gen=\{next_gen} closure=\{new_closure}",
      )
      Ok(cand)
    }
    ReplayConflict(report) => {
      cand.status = Failed
      cand.evidence_valid = false
      cand.evidence_closure = ""
      cand.quint_evidence_closure = 0
      cand.evidence_ids = []
      cand.terminated_at_ms = Some(now)
      cand.conflict_report = Some(report)
      ignore(self.leases.release_all_for(cand_id))
      self.metrics.replay_conflicts = self.metrics.replay_conflicts + 1
      self.metrics.failures = self.metrics.failures + 1
      self.services.record_trace(
        "replay",
        "conflict",
        Some(cand_id),
        "reason=\{report.reason}",
      )
      Ok(cand)
    }
  }
}

///|
/// Sequentially verify whether prefix `queue[0..<prefix_len]` is admissible on top of
/// current head state (checking Queued status, non-cancelled, alone_valid, valid closure-bound
/// evidence, required leases held, and cumulative read-set match after earlier batch members).
pub fn CommitQueue::prefix_admissible(
  self : CommitQueue,
  prefix_len : Int,
) -> Bool {
  if prefix_len < 1 || prefix_len > self.queue.length() {
    return false
  }
  let now = (self.services.clock.now_ms)()
  let cur_digests = clone_str_map(self.head_digests)
  let cur_versions = clone_int_map(self.head_versions)
  for i in 0..<prefix_len {
    let cid = self.queue[i]
    let cand = match self.candidates.get(cid) {
      Some(c) => c
      None => return false
    }
    if cand.status != Queued {
      return false
    }
    if array_contains_str(self.cancelled_cand_ids, cid) {
      return false
    }
    if !cand.alone_valid {
      return false
    }
    if !self.has_valid_evidence(cand) {
      return false
    }
    if !self
      .check_read_set_against(cand.read_set, cur_digests, cur_versions)
      .is_empty() {
      return false
    }
    if !self.leases.holds_all(cid, cand.needs_leases, now) {
      return false
    }
    apply_candidate_writes(cand, cur_digests, cur_versions)
  }
  true
}

///|
fn format_batch_queue_error(err : QueueError) -> String {
  match err {
    WholeProgramCheckFailed(cids, msg) => {
      let ids = cids.join(",")
      "WholeProgramCheckFailed(\{ids}: \{msg})"
    }
    StoreFailure(msg) => "StoreFailure(\{msg})"
    CleanupFault(msg) => "CleanupFault(\{msg})"
    PrefixNotAdmissible(k, msg) => "PrefixNotAdmissible(prefix=\{k}: \{msg})"
    other => @debug.to_string(other)
  }
}

///|
/// Evaluate speculative batch prefix `queue[0..<prefix_len]` (e.g. `A`, `A+B`, `A+B+C`)
/// with the mandatory whole-program `moon check` backstop, returning the full
/// `BatchEvalReport` preserving BOTH primary validation/check failure (FIRST) AND
/// every worktree cleanup failure (SECOND) — Gap M2!
pub fn CommitQueue::eval_spec_batch_detailed(
  self : CommitQueue,
  prefix_len : Int,
  whole_program_override? : Bool? = None,
) -> Result[BatchEvalReport, QueueError] {
  if prefix_len < 1 ||
    prefix_len > self.config.max_speculation_depth ||
    prefix_len > self.queue.length() {
    return Err(InvalidPrefixLen(prefix_len))
  }
  match self.spec_results.get(prefix_len) {
    Some(SpecPending) => ()
    _ => return Err(SpecBatchNotPending(prefix_len))
  }
  let admissible = self.prefix_admissible(prefix_len)
  let batch_ids : Array[String] = []
  let sb = StringBuilder()
  sb.write_string("cl:batch:r\{self.head_rev_seq}:")
  for i in 0..<prefix_len {
    let cid = self.queue[i]
    batch_ids.push(cid)
    if i > 0 {
      sb.write_string("+")
    }
    sb.write_string(cid)
  }
  let batch_closure = sb.to_string()
  let mut primary_error : QueueError? = None
  let mut primary_message : String? = None
  let batch_cleanup_failures : Array[@rt.CleanupFailure] = []
  let wp_ok = if !admissible {
    let err = PrefixNotAdmissible(
      prefix_len,
      "prefix not admissible (stale read-set, cancelled, missing lease, or invalid evidence)",
    )
    primary_error = Some(err)
    primary_message = Some(format_batch_queue_error(err))
    false
  } else {
    match whole_program_override {
      Some(flag) => {
        if !flag {
          let err = WholeProgramCheckFailed(
            batch_ids,
            "whole_program_override=false",
          )
          primary_error = Some(err)
          primary_message = Some(format_batch_queue_error(err))
        }
        flag
      }
      None => {
        let token = self.shutdown_token.child()
        for cid in batch_ids {
          let ctok = self.candidate_token(cid)
          if ctok.is_cancelled() {
            match ctok.reason() {
              Some(r) => token.cancel(r)
              None => token.cancel(Superseded("candidate cancelled"))
            }
            break
          }
        }
        let (out, cause) = @rt.bracket_protected_sync_with_cause(
          "batch-wt:\{prefix_len}",
          token,
          self.services.clock,
          self.config.cleanup_timeout_ms,
          () =>
            match
              (self.services.store.create_worktree)(
                "batch-\{prefix_len}",
                self.head_rev_id,
              ) {
              Ok(wt) => Success(wt)
              Err(se) => Failure(StoreFailure(se.message))
            },
          wt =>
            match (self.services.store.remove_worktree)(wt) {
              Ok(_) => Ok(())
              Err(se) =>
                Err("leaked worktree=\{wt.id} path=\{wt.path}: \{se.message}")
            },
          (wt, tok) => {
            if tok.is_effectively_cancelled() {
              let r = match tok.reason() {
                Some(reason) => reason
                None => @rt.CancelReason::UserRequested("batch cancelled")
              }
              return Interrupted(r)
            }
            self.services.record_trace(
              "bracket",
              "enter",
              None,
              "resource=batch-wt:\{prefix_len} worktree=\{wt.id} path=\{wt.path}",
            )
            let ck = (self.services.compiler.check_whole_program)(
              wt, batch_ids, batch_closure,
            )
            for cid in batch_ids {
              let ctok = self.candidate_token(cid)
              if ctok.is_cancelled() {
                match ctok.reason() {
                  Some(r) => tok.cancel(r)
                  None => tok.cancel(Superseded("candidate cancelled"))
                }
                break
              }
            }
            if tok.is_effectively_cancelled() {
              let r = match tok.reason() {
                Some(reason) => reason
                None => @rt.CancelReason::UserRequested("batch cancelled")
              }
              return Interrupted(r)
            }
            let ck_ok = ck.status.is_acceptable_terminal() &&
              ck.closure_digest == batch_closure &&
              ck.toolchain_digest == self.config.toolchain_digest
            if !ck_ok {
              let diag_detail = if !ck.diagnostics.is_empty() {
                ck.diagnostics.join("; ")
              } else {
                "status=\{ck.status.as_wire_string()} closure_match=\{ck.closure_digest == batch_closure} toolchain_match=\{ck.toolchain_digest == self.config.toolchain_digest}"
              }
              return Failure(WholeProgramCheckFailed(batch_ids, diag_detail))
            }
            Success(ck)
          },
        )
        match out {
          Success(_) => true
          Failure(err) => {
            primary_error = Some(err)
            primary_message = Some(format_batch_queue_error(err))
            false
          }
          FailureWithCleanup(err, cleanup_errs) => {
            primary_error = Some(err)
            primary_message = Some(format_batch_queue_error(err))
            for cf in cleanup_errs {
              batch_cleanup_failures.push(cf)
            }
            self.record_cleanup_failures(None, cleanup_errs)
            false
          }
          Interrupted(reason) => {
            let err = CandidateCancelled(batch_ids.join(","))
            primary_error = Some(err)
            primary_message = Some(
              "batch interrupted: \{@debug.to_string(reason)}",
            )
            false
          }
          InterruptedWithCleanup(reason, cleanup_errs) => {
            let err = CandidateCancelled(batch_ids.join(","))
            primary_error = Some(err)
            primary_message = Some(
              "batch interrupted: \{@debug.to_string(reason)}",
            )
            for cf in cleanup_errs {
              batch_cleanup_failures.push(cf)
            }
            self.record_cleanup_failures(None, cleanup_errs)
            false
          }
          Defect(d) => {
            for r in cause.reasons {
              match r {
                @rt.Reason::Cleanup(cf) => batch_cleanup_failures.push(cf)
                _ => ()
              }
            }
            if !batch_cleanup_failures.is_empty() {
              self.record_cleanup_failures(None, batch_cleanup_failures)
            }
            let err = CleanupFault(d.message)
            primary_error = Some(err)
            primary_message = Some("cleanup defect: \{d.message}")
            self.services.record_trace(
              "batch_cleanup",
              "defect",
              None,
              "prefix_len=\{prefix_len} msg=\{d.message}",
            )
            false
          }
        }
      }
    }
  }
  let outcome : SpecOutcome = if admissible && wp_ok {
    SpecPass
  } else {
    self.metrics.wasted_validations = self.metrics.wasted_validations + 1
    SpecFail
  }
  let report : BatchEvalReport = {
    prefix_len,
    outcome,
    primary_error,
    primary_message,
    cleanup_failures: batch_cleanup_failures,
  }
  self.snapshot_prev_history_len()
  self.spec_results[prefix_len] = outcome
  self.last_batch_reports[prefix_len] = report
  self.last_batch_report = Some(report)
  self.services.record_trace(
    "batch",
    "eval",
    None,
    "prefix_len=\{prefix_len} outcome=\{report.format_operator_summary()}",
  )
  Ok(report)
}

///|
/// Evaluate speculative batch prefix `queue[0..<prefix_len]` (e.g. `A`, `A+B`, `A+B+C`)
/// with the mandatory whole-program `moon check` backstop!
/// Full validation + cleanup diagnostics are preserved in `last_batch_eval_report()`.
pub fn CommitQueue::eval_spec_batch(
  self : CommitQueue,
  prefix_len : Int,
  whole_program_override? : Bool? = None,
) -> Result[SpecOutcome, QueueError] {
  match self.eval_spec_batch_detailed(prefix_len, whole_program_override~) {
    Ok(report) => Ok(report.outcome)
    Err(e) => Err(e)
  }
}

///|
/// Atomically publish a passing speculative batch prefix `queue[0..<prefix_len]`.
/// Re-verifies ALL commit preconditions atomically at publish time before updating head.
pub fn CommitQueue::publish_batch(
  self : CommitQueue,
  prefix_len : Int,
) -> Result[Array[CommitAuditRecord], QueueError] {
  if prefix_len < 1 ||
    prefix_len > self.config.max_speculation_depth ||
    prefix_len > self.queue.length() {
    return Err(InvalidPrefixLen(prefix_len))
  }
  match self.spec_results.get(prefix_len) {
    Some(SpecPass) => ()
    _ => return Err(SpecBatchNotPassed(prefix_len))
  }
  if !self.prefix_admissible(prefix_len) {
    return Err(
      PrefixNotAdmissible(
        prefix_len,
        "atomic publish gate rejected prefix (cancelled, stale read-set, missing lease, or invalid evidence)",
      ),
    )
  }
  if self.head_rev_seq < 0 || self.head_rev_seq >= 1000000000 {
    return Err(StoreFailure("revision sequence bound exceeded"))
  }
  // P0-11 (Option A — 1:1 with spec/commit_queue.qnt):
  // One accepted batch-tip revision `tip_seq = next_head_rev(head_rev_seq)` is published
  // atomically; each member gets honest provenance (`prefix_spec_outcome` and
  // `whole_program_passed == (prefix_spec_outcome == SpecPass)`), never fabricating
  // passing intermediate revisions!
  let tip_seq = @kproofs.next_head_rev(self.head_rev_seq)
  let proposed_tip_rev = quint_rev_key(tip_seq)
  let cur_digests = clone_str_map(self.head_digests)
  let cur_versions = clone_int_map(self.head_versions)
  let added_records : Array[CommitAuditRecord] = []
  let batch_cand_ids : Array[String] = []
  let newly_superseded_seqs : Array[Int] = []
  for i in 0..<prefix_len {
    let cid = self.queue[i]
    let cand = self.candidates[cid]
    let member_pos = i + 1
    let prefix_outcome : SpecOutcome = match self.spec_results.get(member_pos) {
      Some(o) => o
      None => SpecPending
    }
    let rec : CommitAuditRecord = {
      cand_id: cid,
      quint_cand_id: cand.quint_id,
      rev: proposed_tip_rev,
      rev_seq: tip_seq,
      closure_digest: cand.closure_digest,
      quint_closure_digest: cand.quint_closure_digest,
      evidence_valid: cand.evidence_valid,
      evidence_closure: cand.evidence_closure,
      quint_evidence_closure: cand.quint_evidence_closure,
      evidence_ids: cand.evidence_ids.copy(),
      read_set: cand.read_set.copy(),
      head_digests_at_commit: clone_str_map(cur_digests),
      head_versions_at_commit: clone_int_map(cur_versions),
      prefix_spec_outcome: prefix_outcome,
      whole_program_passed: prefix_outcome == SpecPass,
      batch_tip_passed: true,
      alone_valid: cand.alone_valid,
      superseded: false,
      superseded_by: None,
    }
    added_records.push(rec)
    batch_cand_ids.push(cid)
    if cand.is_revert && cand.revert_target_seq > 0 {
      newly_superseded_seqs.push(cand.revert_target_seq)
    }
    apply_candidate_writes(cand, cur_digests, cur_versions)
  }

  // Atomic CAS publish of the single validated batch tip into underlying ProjectStore!
  match
    (self.services.store.publish_atomic)(
      self.head_rev_id,
      proposed_tip_rev,
      batch_cand_ids,
      cur_digests,
    ) {
    Err(se) =>
      return Err(CasPublishConflict(self.head_rev_id, se.message))
    Ok(committed_rev) => {
      // Commit succeeded atomically — record ONE accepted tip revision + all member provenance!
      self.snapshot_prev_history_len()
      let now = (self.services.clock.now_ms)()
      self.history_seqs.push(tip_seq)
      self.history_revs.push(committed_rev)
      self.rev_whole_program_ok[tip_seq] = true
      self.committed_rev_seqs.push(tip_seq)
      let final_records : Array[CommitAuditRecord] = []
      for rec in added_records {
        let final_rec : CommitAuditRecord = { ..rec, rev: committed_rev }
        final_records.push(final_rec)
        self.accepted_commits.push(final_rec)
        self.committed_cand_ids.push(final_rec.cand_id)
        if final_rec.quint_cand_id > 0 {
          self.committed_quint_cand_ids.push(final_rec.quint_cand_id)
        }
        // Pin all evidence used by this accepted revision so Retention GC NEVER deletes it!
        for ev_id in final_rec.evidence_ids {
          match self.evidence_ledger.get(ev_id) {
            Some(se_rec) => se_rec.referenced_by_rev = Some(committed_rev)
            None => ()
          }
        }
        let cand = self.candidates[final_rec.cand_id]
        cand.status = Committed
        cand.terminated_at_ms = Some(now)
        cand.worktree_active = false
        if cand.is_revert {
          self.metrics.reverts_landed = self.metrics.reverts_landed + 1
        }
      }
      // Mark reverted revisions' evidence as superseded (NEVER deleted — Sec 18!).
      for sup_seq in newly_superseded_seqs {
        if !array_contains_int(self.superseded_rev_seqs, sup_seq) {
          self.superseded_rev_seqs.push(sup_seq)
        }
        for prior in self.accepted_commits {
          if prior.rev_seq == sup_seq {
            prior.superseded = true
            prior.superseded_by = Some(committed_rev)
            ignore((self.cache.mark_superseded_by_closure)(prior.closure_digest))
            for ev_id in prior.evidence_ids {
              match self.evidence_ledger.get(ev_id) {
                Some(ev_entry) => {
                  ev_entry.superseded = true
                  ev_entry.superseded_by = Some(committed_rev)
                }
                None => ()
              }
            }
          }
        }
      }
      let remaining : Array[String] = []
      for i in prefix_len..<self.queue.length() {
        remaining.push(self.queue[i])
      }
      // Compose head advancement, queue slice update, and batch lease release
      // atomically in ONE nested optimistic STM transaction!
      ignore(
        @rt.run_tx_with_retry(4, tx => {
          for final_rec in final_records {
            ignore(self.leases.release_all_for(final_rec.cand_id))
          }
          tx.set(self.head_state_tx, {
            head_rev_seq: tip_seq,
            head_rev_id: committed_rev,
            queue_ids: remaining.copy(),
          })
        }),
      )
      self.head_rev_seq = tip_seq
      self.head_rev_id = committed_rev
      cur_digests.each((k, v) => self.head_digests[k] = v)
      cur_versions.each((k, v) => self.head_versions[k] = v)
      // Remove published prefix from queue and reset remaining spec results.
      self.queue = remaining
      self.reset_all_spec_results()
      self.metrics.commits = self.metrics.commits + final_records.length()
      self.services.record_trace(
        "queue",
        "publish_batch",
        None,
        "count=\{final_records.length()} new_head=\{committed_rev}",
      )
      Ok(final_records)
    }
  }
}

///|
/// Automatic bisection when speculative batch prefix `queue[0..<prefix_len]` fails.
/// Exact semantics matching `spec/commit_queue.qnt`:
/// - If `prefix_len == 1`: evict `queue[0]` (`Failed` if read-set & leases matched head,
///   else `Proposed` for replay/revalidation with evidence invalidated).
/// - If `prefix_len > 1`: bisect at `mid = prefix_len / 2`; keep `queue[0..<mid]` and
///   tail `queue[prefix_len..<len]` in queue, eject suspect second half `[mid..<prefix_len]`
///   to `Proposed` (invalidating evidence), preserving `spec_results[1..=mid]` and resetting `> mid`.
pub fn CommitQueue::bisect_batch(
  self : CommitQueue,
  prefix_len : Int,
) -> Result[Array[String], QueueError] {
  if prefix_len < 1 ||
    prefix_len > self.config.max_speculation_depth ||
    prefix_len > self.queue.length() {
    return Err(InvalidPrefixLen(prefix_len))
  }
  match self.spec_results.get(prefix_len) {
    Some(SpecFail) => ()
    _ => return Err(SpecBatchNotFailed(prefix_len))
  }
  let now = (self.services.clock.now_ms)()
  if prefix_len > 1000000 {
    return Err(InvalidPrefixLen(prefix_len))
  }
  let mid = @kproofs.bisect_midpoint(prefix_len)
  let ejected : Array[String] = []
  for i in mid..<prefix_len {
    ejected.push(self.queue[i])
  }
  let kept : Array[String] = []
  for i in 0..<mid {
    kept.push(self.queue[i])
  }
  for i in prefix_len..<self.queue.length() {
    kept.push(self.queue[i])
  }
  self.snapshot_prev_history_len()
  for cid in ejected {
    let cand = self.candidates[cid]
    let rs_ok = self.read_set_matches_head(cand)
    let leases_ok = self.leases.holds_all(cid, cand.needs_leases, now)
    if prefix_len == 1 && rs_ok && leases_ok {
      cand.status = Failed
      cand.terminated_at_ms = Some(now)
      ignore(self.leases.release_all_for(cid))
      self.metrics.failures = self.metrics.failures + 1
    } else {
      cand.status = Proposed
    }
    cand.evidence_valid = false
    cand.evidence_closure = ""
    cand.quint_evidence_closure = 0
    cand.evidence_ids = []
  }
  self.queue = kept
  ignore(
    @rt.run_tx_with_retry(4, tx => {
      let cur = tx.get(self.head_state_tx)
      tx.set(self.head_state_tx, {
        ..cur,
        queue_ids: kept.copy(),
      })
    }),
  )
  for d in 1..<=self.config.max_speculation_depth {
    if d > mid {
      self.spec_results[d] = SpecPending
    }
  }
  self.metrics.bisections = self.metrics.bisections + 1
  self.services.record_trace(
    "queue",
    "bisect",
    None,
    "prefix_len=\{prefix_len} mid=\{mid} ejected=\{ejected.length()}",
  )
  Ok(ejected)
}

///|
/// Cancel an uncommitted candidate at any active stage (`Proposed | Validated | Queued`).
/// Enforces Invariant 5 immediately: removes from queue, resets affected spec results,
/// releases all leases, invalidates evidence, and marks terminal `Cancelled`.
pub fn CommitQueue::cancel_candidate(
  self : CommitQueue,
  cand_id : String,
  reason : @rt.CancelReason,
) -> Result[Unit, QueueError] {
  if array_contains_str(self.cancelled_cand_ids, cand_id) {
    return Err(CandidateCancelled(cand_id))
  }
  let cand = match self.candidates.get(cand_id) {
    Some(c) => c
    None => return Err(UnknownCandidate(cand_id))
  }
  match cand.status {
    Proposed | Validated | Queued => ()
    _ =>
      return Err(
        InvalidStateTransition(cand_id, "cannot cancel terminal or idle candidate"),
      )
  }
  let now = (self.services.clock.now_ms)()
  let was_queued = array_contains_str(self.queue, cand_id)
  self.snapshot_prev_history_len()
  self.candidate_token(cand_id).cancel(reason)
  cand.status = Cancelled
  cand.evidence_valid = false
  cand.evidence_closure = ""
  cand.quint_evidence_closure = 0
  cand.evidence_ids = []
  cand.terminated_at_ms = Some(now)
  let next_q : Array[String] = []
  if was_queued {
    for x in self.queue {
      if x != cand_id {
        next_q.push(x)
      }
    }
    self.queue = next_q
    self.reset_all_spec_results()
  }
  ignore(
    @rt.run_tx_with_retry(4, tx => {
      ignore(self.leases.release_all_for(cand_id))
      if was_queued {
        let cur = tx.get(self.head_state_tx)
        tx.set(self.head_state_tx, {
          ..cur,
          queue_ids: next_q.copy(),
        })
      }
    }),
  )
  self.cancelled_cand_ids.push(cand_id)
  if cand.quint_id > 0 {
    self.cancelled_quint_cand_ids.push(cand.quint_id)
  }
  self.metrics.cancellations = self.metrics.cancellations + 1
  self.services.record_trace(
    "queue",
    "cancel",
    Some(cand_id),
    "reason=\{@debug.to_string(reason)}",
  )
  Ok(())
}

///|
/// Retention GC (Architecture Sec 18):
/// Expires abandoned/failed/cancelled candidates and unreferenced evidence past TTL,
/// while strictly keeping EVERYTHING referenced by any accepted revision (including
/// superseded evidence of reverted revisions!).
pub fn CommitQueue::run_retention_gc(
  self : CommitQueue,
  policy : RetentionPolicy,
) -> GcReport {
  let now = (self.services.clock.now_ms)()
  let expired_cands : Array[String] = []
  self.candidates.each((cid, cand) => {
    match cand.status {
      Failed | Cancelled =>
        match cand.terminated_at_ms {
          Some(t) =>
            if now - t >= policy.abandoned_ttl_ms {
              cand.status = Expired
              cand.worktree_active = false
              ignore((self.services.store.expire_overlay)(cid))
              expired_cands.push(cid)
            }
          None => ()
        }
      Proposed | Validated =>
        if now - cand.created_at_ms >= policy.abandoned_ttl_ms {
          // Abandoned unqueued candidate -> expire overlay & release any stale leases.
          cand.status = Expired
          cand.evidence_valid = false
          cand.evidence_closure = ""
          cand.quint_evidence_closure = 0
          cand.worktree_active = false
          cand.terminated_at_ms = Some(now)
          ignore(self.leases.release_all_for(cid))
          ignore((self.services.store.expire_overlay)(cid))
          expired_cands.push(cid)
        }
      _ => ()
    }
  })

  let expired_ev : Array[String] = []
  let mut preserved_accepted = 0
  let mut preserved_superseded = 0
  self.evidence_ledger.each((ev_id, entry) => {
    match entry.referenced_by_rev {
      Some(_) => {
        preserved_accepted = preserved_accepted + 1
        if entry.superseded {
          preserved_superseded = preserved_superseded + 1
        }
      }
      None =>
        if now - entry.created_at_ms >= policy.unreferenced_evidence_ttl_ms {
          expired_ev.push(ev_id)
        }
    }
  })
  for ev_id in expired_ev {
    ignore(self.evidence_ledger.remove(ev_id))
  }
  self.metrics.gc_expired_candidates = self.metrics.gc_expired_candidates +
    expired_cands.length()
  self.metrics.gc_expired_evidence = self.metrics.gc_expired_evidence +
    expired_ev.length()
  self.services.record_trace(
    "gc",
    "retention",
    None,
    "expired_cands=\{expired_cands.length()} expired_ev=\{expired_ev.length()}",
  )
  {
    expired_candidates: expired_cands,
    expired_evidence: expired_ev,
    preserved_accepted_evidence: preserved_accepted,
    preserved_superseded_evidence: preserved_superseded,
  }
}

///|
/// High-level speculative merge queue wave driver (`CommitQueue` library):
/// - Default speculative window is `config.max_speculation_depth` (3 by default,
///   configurable up to arbitrary batch size N).
/// - **Batch-first validation**: evaluates the full speculative prefix `depth = min(queue.len, max_speculation_depth)`
///   FIRST so compatible candidates validate together in **1 whole-program check** (avoiding redundant
///   checks of `1..depth-1`).
/// - **O(log depth) binary halving on failure**: if `depth` fails (and no shorter prefix already
///   evaluated to `SpecPass`), immediately calls `bisect_batch(depth)` which halves at
///   `mid = @kproofs.bisect_midpoint(depth) = depth / 2`, isolating the passing prefix or failing
///   head in `O(log depth)` whole-program checks. Ejected candidates return to `Proposed` with
///   invalidated evidence for replay/revalidation.
/// - Note on library vs CLI scope: `CommitQueue` implements multi-candidate batching and halving;
///   `libs/cli/cmd/commit_queue_bridge.mbt` currently submits one candidate per CLI `commit` call.
pub fn CommitQueue::process_speculative_wave(
  self : CommitQueue,
) -> Array[CommitAuditRecord] {
  self.process_speculative_wave_observed(_ => ())
}

///| A completed operation in the speculative wave, or a rejected attempt.
#derive(Debug)
pub(all) enum WaveEvent {
  Evaluated(Int)
  Published(Int)
  Bisected(Int)
  Rejected(QueueError)
}

///| Run the same scheduler, notifying the observer synchronously at each operation boundary.
pub fn CommitQueue::process_speculative_wave_observed(
  self : CommitQueue,
  observe : (WaveEvent) -> Unit,
) -> Array[CommitAuditRecord] {
  fn bisect(depth : Int) -> Unit {
    match self.bisect_batch(depth) {
      Ok(_) => observe(Bisected(depth))
      Err(e) => observe(Rejected(e))
    }
  }
  let landed : Array[CommitAuditRecord] = []
  let mut guard_steps = 0
  for ;; {
    if self.queue.is_empty() || guard_steps > 64 {
      break
    }
    guard_steps = guard_steps + 1
    let depth = if self.queue.length() < self.config.max_speculation_depth {
      self.queue.length()
    } else {
      self.config.max_speculation_depth
    }
    // Evaluate full batch `depth` FIRST so compatible batches validate together once!
    if self.spec_results.get(depth) == Some(SpecPending) {
      match self.eval_spec_batch(depth) {
        Ok(_) => observe(Evaluated(depth))
        Err(e) => observe(Rejected(e))
      }
    }
    // Find longest already-passing prefix up to `depth` (usually `depth` itself on clean waves).
    let mut best_pass = 0
    for k in 1..<=depth {
      if self.spec_results.get(k) == Some(SpecPass) {
        best_pass = k
      }
    }
    if best_pass > 0 {
      match self.publish_batch(best_pass) {
        Ok(recs) => {
          for r in recs { landed.push(r) }
          observe(Published(best_pass))
        }
        Err(e) => {
          observe(Rejected(e))
          // Publish gate rejected due to concurrent change -> bisect!
          self.spec_results[best_pass] = SpecFail
          bisect(best_pass)
        }
      }
    } else {
      // Batch `depth` (or an earlier evaluated prefix) failed -> halve immediately via `bisect_batch`!
      let mut fail_k = 0
      for k in 1..<=depth {
        if self.spec_results.get(k) == Some(SpecFail) {
          fail_k = k
          break
        }
      }
      if fail_k > 0 {
        bisect(fail_k)
      } else {
        break
      }
    }
  }
  landed
}

///|
/// Execute one frozen Quint protocol action (`spec/SCHEMA-CONTRACT.md` Sec 3)
/// directly against the REAL `CommitQueue` state machine.
pub fn CommitQueue::step_quint(
  self : CommitQueue,
  action : QueueAction,
) -> Result[Unit, QueueError] {
  match action {
    StepPropose(cand_id, shape, require_hotspot, alone_ok) => {
      if !array_contains_int(self.config.quint_cands, cand_id) {
        return Err(UnknownCandidate(quint_cand_key(cand_id)))
      }
      if shape < 1 || shape > 4 {
        return Err(InvalidStateTransition(quint_cand_key(cand_id), "invalid shape"))
      }
      let r_defs = quint_shape_read_defs(shape)
      let w_defs = quint_shape_write_defs(shape)
      let read_entries : Array[ReadEntry] = []
      for d in r_defs {
        let dk = quint_def_key(d)
        let ver = match self.head_versions.get(d) {
          Some(v) => v
          None => 1
        }
        let dig = match self.head_digests.get(dk) {
          Some(s) => s
          None => "if:sha256:def\{d}:v\{ver}"
        }
        read_entries.push({
          logical_id: dk,
          seen_digest: dig,
          seen_version: ver,
        })
      }
      let write_def_keys : Array[String] = []
      let write_digests : Map[String, String] = Map([])
      for d in w_defs {
        let dk = quint_def_key(d)
        write_def_keys.push(dk)
        let next_v = match self.head_versions.get(d) {
          Some(v) => v + 1
          None => 2
        }
        write_digests[dk] = "if:sha256:def\{d}:v\{next_v}"
      }
      let needs_leases : Array[String] = if require_hotspot {
        [quint_hotspot_key(1)]
      } else {
        []
      }
      match
        self.propose({
          id: quint_cand_key(cand_id),
          quint_id: Some(cand_id),
          base_rev: self.head_rev_id,
          base_seq: self.head_rev_seq,
          read_set: read_entries,
          write_defs: write_def_keys,
          write_def_ids: w_defs,
          write_digests,
          touched_seams: write_def_keys.copy(),
          needs_leases,
          obligations: [],
          fallback_ratio: 0.0,
          is_large_change: false,
          is_revert: false,
          revert_target_rev: None,
          revert_target_seq: 0,
          alone_valid: alone_ok,
          closure_digest: "",
        }) {
        Ok(_) => Ok(())
        Err(e) => Err(e)
      }
    }
    StepProposeRevert(cand_id, shape, target_rev) => {
      if !array_contains_int(self.config.quint_cands, cand_id) {
        return Err(UnknownCandidate(quint_cand_key(cand_id)))
      }
      if shape < 1 || shape > 4 {
        return Err(InvalidStateTransition(quint_cand_key(cand_id), "invalid shape"))
      }
      let r_defs = quint_shape_read_defs(shape)
      let w_defs = quint_shape_write_defs(shape)
      let read_entries : Array[ReadEntry] = []
      for d in r_defs {
        let dk = quint_def_key(d)
        let ver = match self.head_versions.get(d) {
          Some(v) => v
          None => 1
        }
        let dig = match self.head_digests.get(dk) {
          Some(s) => s
          None => "if:sha256:def\{d}:v\{ver}"
        }
        read_entries.push({
          logical_id: dk,
          seen_digest: dig,
          seen_version: ver,
        })
      }
      let write_def_keys : Array[String] = []
      let write_digests : Map[String, String] = Map([])
      for d in w_defs {
        let dk = quint_def_key(d)
        write_def_keys.push(dk)
        let next_v = match self.head_versions.get(d) {
          Some(v) => v + 1
          None => 2
        }
        write_digests[dk] = "if:sha256:def\{d}:v\{next_v}"
      }
      match
        self.propose({
          id: quint_cand_key(cand_id),
          quint_id: Some(cand_id),
          base_rev: self.head_rev_id,
          base_seq: self.head_rev_seq,
          read_set: read_entries,
          write_defs: write_def_keys,
          write_def_ids: w_defs,
          write_digests,
          touched_seams: write_def_keys.copy(),
          needs_leases: [],
          obligations: [],
          fallback_ratio: 0.0,
          is_large_change: false,
          is_revert: true,
          revert_target_rev: Some(quint_rev_key(target_rev)),
          revert_target_seq: target_rev,
          alone_valid: true,
          closure_digest: "",
        }) {
        Ok(_) => Ok(())
        Err(e) => Err(e)
      }
    }
    StepAcquireLease(cand_id, hotspot) =>
      match
        self.acquire_lease(
          quint_cand_key(cand_id),
          quint_hotspot_key(hotspot),
          ttl_ms=1000000000L,
        ) {
        Ok(_) => Ok(())
        Err(e) => Err(e)
      }
    StepReleaseLease(cand_id, hotspot) =>
      self.release_lease(quint_cand_key(cand_id), quint_hotspot_key(hotspot))
    StepValidate(cand_id) =>
      match self.validate_candidate(quint_cand_key(cand_id)) {
        Ok(_) => Ok(())
        // In Quint, validating an aloneValid=false candidate is a valid transition to Failed!
        Err(EvidenceNotAcceptable(_, _)) => Ok(())
        Err(e) => Err(e)
      }
    StepEnqueue(cand_id) => self.enqueue_candidate(quint_cand_key(cand_id))
    StepReplay(cand_id, replay_ok) =>
      match
        self.replay_candidate(
          quint_cand_key(cand_id),
          force_outcome=Some(replay_ok),
        ) {
        Ok(_) => Ok(())
        Err(e) => Err(e)
      }
    StepEvalSpecBatch(prefix_len, wp_ok) =>
      match
        self.eval_spec_batch(prefix_len, whole_program_override=Some(wp_ok)) {
        Ok(_) => Ok(())
        Err(e) => Err(e)
      }
    StepPublishBatch(prefix_len) =>
      match self.publish_batch(prefix_len) {
        Ok(_) => Ok(())
        Err(e) => Err(e)
      }
    StepBisectBatch(prefix_len) =>
      match self.bisect_batch(prefix_len) {
        Ok(_) => Ok(())
        Err(e) => Err(e)
      }
    StepCancel(cand_id) =>
      self.cancel_candidate(
        quint_cand_key(cand_id),
        UserRequested("quint stepCancel"),
      )
  }
}

///|
/// Project live `CommitQueue` state 1:1 onto the exact 14-variable schema of
/// `spec/commit_queue.qnt` (`spec/SCHEMA-CONTRACT.md`).
pub fn CommitQueue::project_state(self : CommitQueue) -> QueueStateProjection {
  let now = (self.services.clock.now_ms)()
  let projected_cands : Map[Int, QuintCandidateProjection] = Map([])
  for cid in self.config.quint_cands {
    let key = quint_cand_key(cid)
    match self.candidates.get(key) {
      Some(c) => {
        let lease_ids : Array[Int] = []
        for h in self.config.quint_hotspots {
          if array_contains_str(c.needs_leases, quint_hotspot_key(h)) {
            lease_ids.push(h)
          }
        }
        projected_cands[cid] = {
          status: c.status,
          base_rev: c.base_seq,
          read_set: build_quint_read_map(self.config.quint_defs, c.read_set),
          write_defs: sort_unique_ints(c.write_def_ids),
          needs_lease: sort_unique_ints(lease_ids),
          generation: c.generation,
          closure_digest: c.quint_closure_digest,
          evidence_valid: c.evidence_valid,
          evidence_closure: c.quint_evidence_closure,
          alone_valid: c.alone_valid,
          is_revert: c.is_revert,
          revert_target_rev: c.revert_target_seq,
        }
      }
      None =>
        projected_cands[cid] = {
          status: Idle,
          base_rev: 0,
          read_set: empty_quint_read_map(self.config.quint_defs),
          write_defs: [],
          needs_lease: [],
          generation: 0,
          closure_digest: 0,
          evidence_valid: false,
          evidence_closure: 0,
          alone_valid: false,
          is_revert: false,
          revert_target_rev: 0,
        }
    }
  }
  let projected_queue : Array[Int] = []
  for cid_str in self.queue {
    match self.candidates.get(cid_str) {
      Some(c) => if c.quint_id > 0 { projected_queue.push(c.quint_id) }
      None => ()
    }
  }
  let projected_spec : Map[Int, SpecOutcome] = Map([])
  for k in 1..<=self.config.max_speculation_depth {
    projected_spec[k] = match self.spec_results.get(k) {
      Some(o) => o
      None => SpecPending
    }
  }
  let projected_leases : Map[Int, Int] = Map([])
  for h in self.config.quint_hotspots {
    let holder_id = match self.leases.holder_of(quint_hotspot_key(h), now) {
      Some(holder_str) =>
        match self.candidates.get(holder_str) {
          Some(c) => c.quint_id
          None => 0
        }
      None => 0
    }
    projected_leases[h] = holder_id
  }
  let projected_commits : Array[QuintCommitRecordProjection] = []
  for rec in self.accepted_commits {
    projected_commits.push({
      cand_id: rec.quint_cand_id,
      rev: rec.rev_seq,
      closure_digest: rec.quint_closure_digest,
      evidence_valid: rec.evidence_valid,
      evidence_closure: rec.quint_evidence_closure,
      read_set: build_quint_read_map(self.config.quint_defs, rec.read_set),
      head_versions_at_commit: clone_int_map(rec.head_versions_at_commit),
      prefix_spec_outcome: rec.prefix_spec_outcome,
      whole_program_passed: rec.whole_program_passed,
      batch_tip_passed: rec.batch_tip_passed,
      alone_valid: rec.alone_valid,
    })
  }
  {
    head_rev: self.head_rev_seq,
    history: self.history_seqs.copy(),
    prev_history_len: self.prev_history_len,
    head_versions: clone_int_map(self.head_versions),
    rev_whole_program_ok: clone_bool_map(self.rev_whole_program_ok),
    candidates: projected_cands,
    queue: projected_queue,
    spec_results: projected_spec,
    leases: projected_leases,
    accepted_commits: projected_commits,
    committed_set: sort_unique_ints(self.committed_rev_seqs),
    committed_cand_ids: sort_unique_ints(self.committed_quint_cand_ids),
    cancelled_cands: sort_unique_ints(self.cancelled_quint_cand_ids),
    superseded_revs: sort_unique_ints(self.superseded_rev_seqs),
  }
}

///|
/// Verify ALL 5 Global Commit Invariants (Architecture Sec 15 & CONTRACTS.md Sec 3).
/// Returns an empty array iff all 5 invariants hold cleanly.
pub fn CommitQueue::check_invariants(
  self : CommitQueue,
) -> Array[InvariantViolation] {
  let violations : Array[InvariantViolation] = []

  // Invariant 1 (strengthened for P0-11 / F01):
  // Every accepted revision in history has revWholeProgramOk == true, AND every member
  // audit record has aloneValid, batchTipPassed, committed rev with passing tip check,
  // and honest wholeProgramPassed == (prefixSpecOutcome == SpecPass)!
  for r in self.history_seqs {
    match self.rev_whole_program_ok.get(r) {
      Some(true) => ()
      _ =>
        violations.push({
          invariant_id: 1,
          name: "inv_no_bad_accepted_revision",
          detail: "accepted revision \{r} lacks passing whole-program check",
        })
    }
  }
  for rec in self.accepted_commits {
    let tip_rev_ok = array_contains_int(self.committed_rev_seqs, rec.rev_seq) &&
      self.rev_whole_program_ok.get(rec.rev_seq) == Some(true)
    let honest_prefix = rec.whole_program_passed ==
      (rec.prefix_spec_outcome == SpecPass)
    if !rec.alone_valid || !rec.batch_tip_passed || !tip_rev_ok || !honest_prefix {
      violations.push({
        invariant_id: 1,
        name: "inv_no_bad_accepted_revision",
        detail: "commit \{rec.cand_id} at rev \{rec.rev} violated strengthened batch-tip soundness",
      })
    }
  }

  // Invariant 2: Every committed candidate's read set matched the head at commit.
  for rec in self.accepted_commits {
    let moved = self.check_read_set_against(
      rec.read_set,
      rec.head_digests_at_commit,
      rec.head_versions_at_commit,
    )
    if !moved.is_empty() {
      violations.push({
        invariant_id: 2,
        name: "inv_read_set_matched_at_commit",
        detail: "commit \{rec.cand_id} at rev \{rec.rev} had stale read set",
      })
    }
  }

  // Invariant 3: Evidence used for a commit refers to that candidate's exact closure.
  for rec in self.accepted_commits {
    let closure_ok = rec.evidence_valid &&
      !rec.closure_digest.is_empty() &&
      rec.evidence_closure == rec.closure_digest &&
      (rec.quint_cand_id == 0 ||
      @kproofs.evidence_binding_ok(
        rec.quint_closure_digest,
        rec.quint_evidence_closure,
        rec.evidence_valid,
      ))
    if !closure_ok {
      violations.push({
        invariant_id: 3,
        name: "inv_evidence_matches_closure",
        detail: "commit \{rec.cand_id} evidence closure mismatch",
      })
    }
  }
  self.candidates.each((cid, cand) => {
    if cand.status == Queued && !self.has_valid_evidence(cand) {
      violations.push({
        invariant_id: 3,
        name: "inv_evidence_matches_closure",
        detail: "queued candidate \{cid} lacks valid closure-bound evidence",
      })
    }
  })

  // Invariant 4: No accepted commit is lost (monotonic history & commit audit log).
  if self.history_seqs.is_empty() ||
    self.history_seqs.length() < self.prev_history_len ||
    self.history_seqs[0] != 0 ||
    self.history_seqs[self.history_seqs.length() - 1] != self.head_rev_seq {
    violations.push({
      invariant_id: 4,
      name: "inv_no_accepted_commit_lost",
      detail: "non-monotonic or corrupted accepted history",
    })
  }
  for r in self.committed_rev_seqs {
    if !array_contains_int(self.history_seqs, r) {
      violations.push({
        invariant_id: 4,
        name: "inv_no_accepted_commit_lost",
        detail: "committed rev \{r} missing from history",
      })
    }
  }
  for cid in self.committed_cand_ids {
    match self.candidates.get(cid) {
      Some(c) =>
        if c.status != Committed {
          violations.push({
            invariant_id: 4,
            name: "inv_no_accepted_commit_lost",
            detail: "committed candidate \{cid} status is not Committed",
          })
        }
      None =>
        violations.push({
          invariant_id: 4,
          name: "inv_no_accepted_commit_lost",
          detail: "committed candidate \{cid} vanished",
        })
    }
    let mut found = false
    for rec in self.accepted_commits {
      if rec.cand_id == cid {
        found = true
        break
      }
    }
    if !found {
      violations.push({
        invariant_id: 4,
        name: "inv_no_accepted_commit_lost",
        detail: "committed candidate \{cid} missing from accepted_commits",
      })
    }
  }

  // Invariant 5: A cancelled candidate never publishes.
  for cid in self.cancelled_cand_ids {
    if array_contains_str(self.committed_cand_ids, cid) {
      violations.push({
        invariant_id: 5,
        name: "inv_cancelled_never_publishes",
        detail: "cancelled candidate \{cid} appeared in committed_cand_ids",
      })
    }
    if array_contains_str(self.queue, cid) {
      violations.push({
        invariant_id: 5,
        name: "inv_cancelled_never_publishes",
        detail: "cancelled candidate \{cid} remained in queue",
      })
    }
    for rec in self.accepted_commits {
      if rec.cand_id == cid {
        violations.push({
          invariant_id: 5,
          name: "inv_cancelled_never_publishes",
          detail: "cancelled candidate \{cid} appeared in accepted_commits",
        })
      }
    }
  }

  violations
}

///|
fn apply_candidate_writes(
  cand : CandidateState,
  digests : Map[String, String],
  versions : Map[Int, Int],
) -> Unit {
  for d in cand.write_def_ids {
    let next_v = match versions.get(d) {
      Some(v) => v + 1
      None => 2
    }
    versions[d] = next_v
    let dk = quint_def_key(d)
    if cand.quint_id > 0 {
      digests[dk] = "if:sha256:def\{d}:v\{next_v}"
    } else {
      match cand.write_digests.get(dk) {
        Some(new_d) => digests[dk] = new_d
        None => digests[dk] = "if:sha256:def\{d}:v\{next_v}"
      }
    }
  }
  if cand.quint_id == 0 {
    cand.write_digests.each((k, v) => digests[k] = v)
  }
}

///|
fn empty_quint_read_map(defs : Array[Int]) -> Map[Int, Int] {
  let out : Map[Int, Int] = Map([])
  for d in defs {
    out[d] = 0
  }
  out
}

///|
fn build_quint_read_map(
  defs : Array[Int],
  read_set : Array[ReadEntry],
) -> Map[Int, Int] {
  let out = empty_quint_read_map(defs)
  for entry in read_set {
    match parse_quint_def_index(entry.logical_id) {
      Some(di) =>
        if array_contains_int(defs, di) {
          out[di] = entry.seen_version
        }
      None => ()
    }
  }
  out
}

///|
fn parse_quint_def_index(logical_id : String) -> Int? {
  if logical_id == "def:1" {
    Some(1)
  } else if logical_id == "def:2" {
    Some(2)
  } else if logical_id == "def:3" {
    Some(3)
  } else if logical_id == "def:4" {
    Some(4)
  } else {
    None
  }
}
