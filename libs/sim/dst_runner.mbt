///|
/// M4 Acceptance Gate: Deterministic Simulation Testing (DST) harness driving
/// 1,000,000+ seeded schedules with injected faults directly against the REAL
/// `hoskinson/agentic_queue::CommitQueue` and `hoskinson/agentic_runtime::ValidationServices`.
///
/// Faults injected per schedule:
/// - Worker crashes (`ToolError` from compiler/test runner)
/// - Test timeouts (`Timeout` — never upgraded to pass)
/// - Deterministic message / commit / event reordering (`SimScheduler`)
/// - Mid-flight new callers ("Passes Alone, Fails Together" batch-head whole-program failure -> bisection)
/// - Stale evidence attacks (wrong closure digest or wrong candidate ID passed to validate -> rejected!)
/// - Hotspot lease expiration via simulated clock jumps
/// - Mid-flight candidate cancellations at Proposed, Validated, and Queued stages
/// - Reverts queued as ordinary candidates
///
/// Additional verification properties:
/// - Exact single-seed replay via `run_one_dst_schedule` (without re-mixing `schedule_seed`)
/// - Planted-bug negative controls (`DstMutant`) verified to be caught by `CommitQueue::check_invariants`
/// - State-coverage counters (`DstCoverageCounters`) tracking candidate statuses, batch depths,
///   bisections, replays, cancellations, reverts, and lease conflicts
/// - Bounded quiescence liveness verification: once arrivals stop, every enqueued/active candidate
///   reaches a terminal state (`Committed | Failed | Cancelled`) within `max_quiescence_steps`

///|
#derive(Eq, Debug)
pub(all) enum DstMutant {
  /// Clean production queue — zero planted bugs (default).
  Clean
  /// Planted bug #1: a cancelled candidate is allowed to publish into the
  /// accepted commit log (violates Invariant 5: `inv_cancelled_never_publishes`).
  AllowCancelledPublish
  /// Planted bug #2: a candidate whose read-set became stale after head moved
  /// is accepted to commit without replay (violates Invariant 2:
  /// `inv_read_set_matched_at_commit`).
  AcceptStaleReadSet
}

///|
pub fn dst_mutant_name(m : DstMutant) -> String {
  match m {
    Clean => "none"
    AllowCancelledPublish => "allow-cancelled-publish"
    AcceptStaleReadSet => "accept-stale-read-set"
  }
}

///|
pub fn parse_dst_mutant(name : String) -> Result[DstMutant, String] {
  match name {
    "none" | "clean" => Ok(Clean)
    "allow-cancelled-publish" | "cancelled-publish" =>
      Ok(AllowCancelledPublish)
    "accept-stale-read-set" | "stale-read-set" => Ok(AcceptStaleReadSet)
    _ =>
      Err(
        "unknown mutant '\{name}' (expected: none, allow-cancelled-publish, accept-stale-read-set)",
      )
  }
}

///|
/// State-coverage counters collected across DST schedules to verify that all
/// protocol states, batch depths, and fault-recovery paths are actively visited.
#derive(Eq, Debug)
pub(all) struct DstCoverageCounters {
  mut status_proposed : Int64
  mut status_validated : Int64
  mut status_queued : Int64
  mut status_committed : Int64
  mut status_failed : Int64
  mut status_cancelled : Int64
  mut batch_depth_1 : Int64
  mut batch_depth_2 : Int64
  mut batch_depth_3_plus : Int64
  mut max_batch_depth : Int
  mut bisections : Int64
  mut replays : Int64
  mut replay_conflicts : Int64
  mut cancels : Int64
  mut reverts : Int64
  mut lease_conflicts : Int64
}

///|
pub fn DstCoverageCounters::new() -> DstCoverageCounters {
  {
    status_proposed: 0L,
    status_validated: 0L,
    status_queued: 0L,
    status_committed: 0L,
    status_failed: 0L,
    status_cancelled: 0L,
    batch_depth_1: 0L,
    batch_depth_2: 0L,
    batch_depth_3_plus: 0L,
    max_batch_depth: 0,
    bisections: 0L,
    replays: 0L,
    replay_conflicts: 0L,
    cancels: 0L,
    reverts: 0L,
    lease_conflicts: 0L,
  }
}

///|
pub fn DstCoverageCounters::add_from(
  self : DstCoverageCounters,
  other : DstCoverageCounters,
) -> Unit {
  self.status_proposed = self.status_proposed + other.status_proposed
  self.status_validated = self.status_validated + other.status_validated
  self.status_queued = self.status_queued + other.status_queued
  self.status_committed = self.status_committed + other.status_committed
  self.status_failed = self.status_failed + other.status_failed
  self.status_cancelled = self.status_cancelled + other.status_cancelled
  self.batch_depth_1 = self.batch_depth_1 + other.batch_depth_1
  self.batch_depth_2 = self.batch_depth_2 + other.batch_depth_2
  self.batch_depth_3_plus = self.batch_depth_3_plus + other.batch_depth_3_plus
  if other.max_batch_depth > self.max_batch_depth {
    self.max_batch_depth = other.max_batch_depth
  }
  self.bisections = self.bisections + other.bisections
  self.replays = self.replays + other.replays
  self.replay_conflicts = self.replay_conflicts + other.replay_conflicts
  self.cancels = self.cancels + other.cancels
  self.reverts = self.reverts + other.reverts
  self.lease_conflicts = self.lease_conflicts + other.lease_conflicts
}

///|
pub fn dst_coverage_to_json(c : DstCoverageCounters) -> Json {
  let obj : Map[String, Json] = Map([])
  obj["status_proposed"] = Json::number(c.status_proposed.to_double())
  obj["status_validated"] = Json::number(c.status_validated.to_double())
  obj["status_queued"] = Json::number(c.status_queued.to_double())
  obj["status_committed"] = Json::number(c.status_committed.to_double())
  obj["status_failed"] = Json::number(c.status_failed.to_double())
  obj["status_cancelled"] = Json::number(c.status_cancelled.to_double())
  obj["batch_depth_1"] = Json::number(c.batch_depth_1.to_double())
  obj["batch_depth_2"] = Json::number(c.batch_depth_2.to_double())
  obj["batch_depth_3_plus"] = Json::number(c.batch_depth_3_plus.to_double())
  obj["max_batch_depth"] = Json::number(c.max_batch_depth.to_double())
  obj["bisections"] = Json::number(c.bisections.to_double())
  obj["replays"] = Json::number(c.replays.to_double())
  obj["replay_conflicts"] = Json::number(c.replay_conflicts.to_double())
  obj["cancels"] = Json::number(c.cancels.to_double())
  obj["reverts"] = Json::number(c.reverts.to_double())
  obj["lease_conflicts"] = Json::number(c.lease_conflicts.to_double())
  Json::object(obj)
}

///|
/// Exact per-schedule result returned by `run_one_dst_schedule` (supports
/// direct single-seed replay without re-mixing `schedule_seed`).
#derive(Eq, Debug)
pub(all) struct DstScheduleResult {
  schedule_seed : UInt64
  mutant : DstMutant
  steps : Int64
  quiescence_steps : Int
  invariant_checks : Int64
  commits_landed : Int64
  replays : Int64
  replay_conflicts : Int64
  bisections : Int64
  cancellations : Int64
  reverts_landed : Int64
  stale_attacks_rejected : Int64
  worker_crashes : Int64
  test_timeouts : Int64
  midflight_callers : Int64
  reorders : Int64
  lease_expiries : Int64
  invariant_violations : Int
  liveness_violations : Int
  enqueued_candidates_checked : Int
  first_violation_detail : String
  coverage : DstCoverageCounters
  schedule_checksum : UInt64
}

///|
#derive(Eq, Debug)
pub(all) struct DstCampaignSummary {
  base_seed : UInt64
  mutant : DstMutant
  schedules_run : Int
  total_steps : Int64
  total_quiescence_steps : Int64
  max_quiescence_steps_used : Int
  total_invariant_checks : Int64
  total_commits_landed : Int64
  total_replays : Int64
  total_replay_conflicts : Int64
  total_bisections : Int64
  total_cancellations : Int64
  total_reverts_landed : Int64
  total_stale_attacks_rejected : Int64
  total_worker_crashes : Int64
  total_test_timeouts : Int64
  total_midflight_callers : Int64
  total_reorders : Int64
  total_lease_expiries : Int64
  invariant_violations : Int
  liveness_checks : Int64
  liveness_violations : Int
  first_violation_seed : UInt64
  first_violation_detail : String
  coverage : DstCoverageCounters
  campaign_checksum : UInt64
}

///|
#derive(Debug)
priv enum SimOp {
  OpPropose(Int)
  OpLease(Int)
  OpValidate(Int)
  OpStaleAttack(Int)
  OpEnqueue(Int)
  OpReplay(Int)
  OpSpecEval(Int)
  OpPublish(Int)
  OpBisect(Int)
  OpCancel(Int)
  OpClockJump
  OpRevert(Int)
}

///|
fn mix_u64(acc : UInt64, v : UInt64) -> UInt64 {
  splitmix64_mix(acc ^ (v + 0x9E3779B97F4A7C15UL))
}

///|
/// Derive the exact per-schedule seed used at index `index` of a campaign
/// started from `base_seed`. Passing this returned value to
/// `run_one_dst_schedule` replays that exact schedule with zero re-mixing.
pub fn dst_schedule_seed_at(base_seed : UInt64, index : Int) -> UInt64 {
  splitmix64_mix(base_seed + index.to_uint64())
}

///|
fn is_terminal_cand_status(st : @q.CandStatus) -> Bool {
  match st {
    Committed | Failed | Cancelled => true
    _ => false
  }
}

///|
fn record_status_visit(cov : DstCoverageCounters, st : @q.CandStatus) -> Unit {
  match st {
    Proposed => cov.status_proposed = cov.status_proposed + 1L
    Validated => cov.status_validated = cov.status_validated + 1L
    Queued => cov.status_queued = cov.status_queued + 1L
    Committed => cov.status_committed = cov.status_committed + 1L
    Failed => cov.status_failed = cov.status_failed + 1L
    Cancelled => cov.status_cancelled = cov.status_cancelled + 1L
    _ => ()
  }
}

///|
fn observe_queue_coverage(
  queue : @q.CommitQueue,
  cand_keys : Array[String],
  prev_statuses : Map[String, @q.CandStatus],
  ever_enqueued : Map[String, Bool],
  last_qlen : Ref[Int],
  cov : DstCoverageCounters,
) -> Unit {
  for key in cand_keys {
    match queue.candidates.get(key) {
      Some(c) => {
        let changed = match prev_statuses.get(key) {
          Some(prev) => prev != c.status
          None => true
        }
        if changed {
          prev_statuses[key] = c.status
          record_status_visit(cov, c.status)
          if c.status == Queued {
            ever_enqueued[key] = true
          }
        }
      }
      None => ()
    }
  }
  let qlen = queue.queue.length()
  if qlen > cov.max_batch_depth {
    cov.max_batch_depth = qlen
  }
  if qlen != last_qlen.val {
    last_qlen.val = qlen
    if qlen == 1 {
      cov.batch_depth_1 = cov.batch_depth_1 + 1L
    } else if qlen == 2 {
      cov.batch_depth_2 = cov.batch_depth_2 + 1L
    } else if qlen >= 3 {
      cov.batch_depth_3_plus = cov.batch_depth_3_plus + 1L
    }
  }
}

///|
fn clone_str_map_local(m : Map[String, String]) -> Map[String, String] {
  let out : Map[String, String] = Map([])
  m.each((k, v) => out[k] = v)
  out
}

///|
fn clone_int_map_local(m : Map[Int, Int]) -> Map[Int, Int] {
  let out : Map[Int, Int] = Map([])
  m.each((k, v) => out[k] = v)
  out
}

///|
fn inject_mutant_allow_cancelled_publish(queue : @q.CommitQueue) -> Bool {
  if queue.head_rev_seq < 1 || queue.cancelled_cand_ids.is_empty() {
    return false
  }
  let cid = queue.cancelled_cand_ids[0]
  let cand = match queue.candidates.get(cid) {
    Some(c) => c
    None => return false
  }
  // Deliberately publish a cancelled candidate onto the active accepted tip
  // so invariants 1-4 hold while Invariant 5 (`inv_cancelled_never_publishes`)
  // fires inside `CommitQueue::check_invariants`.
  let tip_seq = queue.head_rev_seq
  let rev_id = queue.head_rev_id
  cand.status = Committed
  queue.committed_cand_ids.push(cid)
  queue.accepted_commits.push({
    cand_id: cid,
    quint_cand_id: 0,
    rev: rev_id,
    rev_seq: tip_seq,
    closure_digest: "cl:mutant:cancelled-publish",
    quint_closure_digest: 0,
    evidence_valid: true,
    evidence_closure: "cl:mutant:cancelled-publish",
    quint_evidence_closure: 0,
    evidence_ids: [],
    read_set: [],
    head_digests_at_commit: clone_str_map_local(queue.head_digests),
    head_versions_at_commit: clone_int_map_local(queue.head_versions),
    prefix_spec_outcome: SpecPass,
    whole_program_passed: true,
    batch_tip_passed: true,
    alone_valid: true,
    superseded: false,
    superseded_by: None,
  })
  true
}

///|
fn inject_mutant_accept_stale_read_set(
  queue : @q.CommitQueue,
  cand_keys : Array[String],
) -> Bool {
  // Only trigger once head has genuinely moved and a candidate holds a stale read-set.
  if queue.head_rev_seq < 1 {
    return false
  }
  for key in cand_keys {
    match queue.candidates.get(key) {
      Some(c) =>
        match c.status {
          Proposed | Validated | Queued =>
            if !queue.read_set_matches_head(c) {
              // Deliberately commit candidate without replaying its stale read-set!
              // Invariant 1 passes, while Invariant 2 (`inv_read_set_matched_at_commit`)
              // fires inside `CommitQueue::check_invariants`.
              let tip_seq = queue.head_rev_seq
              let rev_id = queue.head_rev_id
              c.status = Committed
              queue.committed_cand_ids.push(key)
              queue.accepted_commits.push({
                cand_id: key,
                quint_cand_id: 0,
                rev: rev_id,
                rev_seq: tip_seq,
                closure_digest: "cl:mutant:stale-read-set",
                quint_closure_digest: 0,
                evidence_valid: true,
                evidence_closure: "cl:mutant:stale-read-set",
                quint_evidence_closure: 0,
                evidence_ids: [],
                read_set: c.read_set.copy(),
                head_digests_at_commit: clone_str_map_local(queue.head_digests),
                head_versions_at_commit: clone_int_map_local(
                  queue.head_versions,
                ),
                prefix_spec_outcome: SpecPass,
                whole_program_passed: true,
                batch_tip_passed: true,
                alone_valid: true,
                superseded: false,
                superseded_by: None,
              })
              return true
            }
          _ => ()
        }
      None => ()
    }
  }
  false
}

///|
fn ensure_candidate_leases(
  queue : TracedQueue,
  env : SimEnv,
  cand_id : String,
  cov : DstCoverageCounters,
) -> Bool {
  let cand = match queue.candidates.get(cand_id) {
    Some(c) => c
    None => return false
  }
  if cand.needs_leases.is_empty() {
    return true
  }
  let now = (env.clock.now_ms)()
  if queue.raw.leases.holds_all(cand_id, cand.needs_leases, now) {
    return true
  }
  for res in cand.needs_leases {
    match queue.acquire_lease(cand_id, res, ttl_ms=5000L) {
      Ok(_) => ()
      Err(LeaseConflict(_, _)) => {
        cov.lease_conflicts = cov.lease_conflicts + 1L
        // Expire any stale/competing short hotspot lease once arrivals have stopped
        (env.clock.advance_ms)(5001L)
        let reaped = queue.raw.leases.reap_expired((env.clock.now_ms)())
        if !reaped.is_empty() {
          env.stats.lease_expiries = env.stats.lease_expiries + reaped.length()
        }
        match queue.acquire_lease(cand_id, res, ttl_ms=5000L) {
          Ok(_) => ()
          Err(_) => return false
        }
      }
      Err(_) => return false
    }
  }
  true
}

///|
fn has_active_candidates(
  queue : @q.CommitQueue,
  cand_keys : Array[String],
) -> Bool {
  for key in cand_keys {
    match queue.candidates.get(key) {
      Some(c) => if !is_terminal_cand_status(c.status) { return true }
      None => ()
    }
  }
  false
}

///|
fn note_not_proposed(
  rec : StepRecorder,
  key : String,
  cand : @q.CandidateState?,
) -> Unit {
  rec.note(() => {
    match cand {
      Some(c) => "skipped: \{key} is \{@debug.to_string(c.status)}, not Proposed"
      None => "skipped: \{key} does not exist"
    }
  })
}

///|
fn note_no_prefix(rec : StepRecorder, k : Int, queue : TracedQueue) -> Unit {
  rec.note(() => {
    "skipped: no prefix of \{k} in a queue of \{queue.raw.queue.length()}"
  })
}

///|
fn note_injected(rec : StepRecorder, injected : Bool) -> Unit {
  if injected {
    rec.note(() => "test fault injected")
  }
}

///|
/// Execute one single-threaded deterministic schedule for the EXACT `schedule_seed`
/// directly against the REAL `CommitQueue` + `SimEnv` (`ValidationServices`),
/// without re-mixing `schedule_seed`.
pub fn run_one_dst_schedule(
  schedule_seed : UInt64,
  faults : FaultConfig,
  mutant? : DstMutant = Clean,
  check_liveness? : Bool = true,
  max_quiescence_steps? : Int = 64,
) -> DstScheduleResult {
  run_dst_schedule(
    schedule_seed,
    faults,
    mutant,
    check_liveness,
    max_quiescence_steps,
    StepRecorder::new(false, 0),
  )
}

///|
/// The schedule itself. `rec` observes the run and does not change it.
fn run_dst_schedule(
  schedule_seed : UInt64,
  faults : FaultConfig,
  mutant : DstMutant,
  check_liveness : Bool,
  max_quiescence_steps : Int,
  rec : StepRecorder,
) -> DstScheduleResult {
  let tc = "tc:sha256:dst-m4"
  let init_digests : Map[String, String] = {
    "def:1": "if:sha256:def1:v1",
    "def:2": "if:sha256:def2:v1",
  }
  let env = SimEnv::new(schedule_seed, "rev:0", init_digests, tc, faults)
  let cache = @q.InMemoryEvidenceCache::new()
  let queue = TracedQueue::new(
    @q.CommitQueue::new_quint_domain(
      rec.watch_services(env.services),
      toolchain_digest=tc,
      cache=rec.watch_cache(cache.as_adapter()),
    ),
    rec,
  )
  let rng = env.rng
  let sched : SimScheduler[SimOp] = SimScheduler::new()
  let cand_keys : Array[String] = [
    @q.quint_cand_key(1),
    @q.quint_cand_key(2),
    @q.quint_cand_key(3),
  ]
  let cov = DstCoverageCounters::new()
  let prev_statuses : Map[String, @q.CandStatus] = Map([])
  let ever_enqueued : Map[String, Bool] = Map([])
  let last_qlen : Ref[Int] = { val: 0 }

  // Mix three adversarial schedule families so EVERY protocol mechanism
  // (speculative A/A+B/A+B+C batching, bisection on "Passes Alone, Fails Together",
  // read-set conflict replay, revert-as-ordinary-candidate, hotspot lease contention,
  // stale-evidence attacks, worker crashes, test timeouts, and mid-flight cancels)
  // is exercised tens of thousands to hundreds of thousands of times across 1M schedules.
  let family = rng.next_int(4)
  if family == 0 {
    // Family 0 (25%): Revert-focused schedule — land cand 1, then propose cand 3 as revert!
    sched.enqueue(OpPropose(1))
    sched.enqueue(OpPropose(2))
    sched.enqueue(OpValidate(1))
    sched.enqueue(OpEnqueue(1))
    sched.enqueue(OpSpecEval(1))
    sched.enqueue(OpPublish(1))
    sched.enqueue(OpRevert(3))
    sched.enqueue(OpValidate(3))
    sched.enqueue(OpEnqueue(3))
    sched.enqueue(OpSpecEval(1))
    sched.enqueue(OpPublish(1))
    sched.enqueue(OpValidate(2))
    sched.enqueue(OpReplay(2))
    sched.enqueue(OpValidate(2))
    sched.enqueue(OpEnqueue(2))
    sched.enqueue(OpSpecEval(1))
    sched.enqueue(OpPublish(1))
  } else if family == 1 {
    // Family 1 (25%): Speculative batch A+B+C + "Passes Alone, Fails Together" bisection!
    for cid in 1..<=3 {
      sched.enqueue(OpPropose(cid))
      sched.enqueue(OpValidate(cid))
      sched.enqueue(OpEnqueue(cid))
    }
    sched.enqueue(OpSpecEval(3))
    sched.enqueue(OpSpecEval(2))
    sched.enqueue(OpSpecEval(1))
    sched.enqueue(OpBisect(3))
    sched.enqueue(OpBisect(2))
    sched.enqueue(OpPublish(3))
    sched.enqueue(OpPublish(2))
    sched.enqueue(OpPublish(1))
    sched.enqueue(OpReplay(2))
    sched.enqueue(OpReplay(3))
    sched.enqueue(OpValidate(2))
    sched.enqueue(OpEnqueue(2))
    sched.enqueue(OpSpecEval(1))
    sched.enqueue(OpPublish(1))
  } else {
    // Family 2 & 3 (50%): Free-form adversarial fault storm across all 3 candidates!
    for cid in 1..<=3 {
      sched.enqueue(OpPropose(cid))
    }
    let extra_ops = 10 + rng.next_int(8)
    for _ in 0..<extra_ops {
      let cid = 1 + rng.next_int(3)
      let roll = rng.next_int(100)
      if roll < 13 {
        sched.enqueue(OpLease(cid))
      } else if roll < 28 {
        sched.enqueue(OpValidate(cid))
      } else if roll < 36 {
        sched.enqueue(OpStaleAttack(cid))
      } else if roll < 50 {
        sched.enqueue(OpEnqueue(cid))
      } else if roll < 61 {
        sched.enqueue(OpReplay(cid))
      } else if roll < 74 {
        sched.enqueue(OpSpecEval(1 + rng.next_int(3)))
      } else if roll < 83 {
        sched.enqueue(OpPublish(1 + rng.next_int(3)))
      } else if roll < 90 {
        sched.enqueue(OpBisect(1 + rng.next_int(3)))
      } else if roll < 95 {
        sched.enqueue(OpCancel(cid))
      } else if roll < 98 {
        sched.enqueue(OpClockJump)
      } else {
        sched.enqueue(OpRevert(cid))
      }
    }
    for cid in 1..<=3 {
      sched.enqueue(OpValidate(cid))
      sched.enqueue(OpEnqueue(cid))
    }
    sched.enqueue(OpSpecEval(1))
    sched.enqueue(OpSpecEval(2))
    sched.enqueue(OpBisect(2))
    sched.enqueue(OpPublish(2))
    sched.enqueue(OpPublish(1))
  }
  // Always inject 1-2 adversarial faults (stale evidence / cancel / clock jump) into every family
  sched.enqueue(OpStaleAttack(1 + rng.next_int(3)))
  if rng.chance_bps(3000) {
    sched.enqueue(OpCancel(1 + rng.next_int(3)))
  }
  if rng.chance_bps(2500) {
    sched.enqueue(OpClockJump)
  }

  let mut steps : Int64 = 0L
  let mut quiescence_steps = 0
  let mut inv_checks : Int64 = 0L
  let mut stale_rejected : Int64 = 0L
  let mut violations = 0
  let mut liveness_violations = 0
  let mut first_detail = ""

  while !sched.is_empty() {
    let pending = if rec.active { sched.ready.copy() } else { [] }
    let (index, op) = match
      sched.next_indexed_event(rng, faults.reorder_bps, env.stats) {
      Some(o) => o
      None => break
    }
    steps = steps + 1L
    rec.begin("schedule", pending, index, () => @debug.to_string(op))
    match op {
      OpPropose(cid) => {
        let shape = 1 + rng.next_int(4)
        let req_hs = rng.chance_bps(3000)
        let alone_ok = !rng.chance_bps(1200)
        ignore(queue.step_quint(StepPropose(cid, shape, req_hs, alone_ok)))
        if req_hs {
          match
            queue.acquire_lease(
              @q.quint_cand_key(cid),
              @q.quint_hotspot_key(1),
              ttl_ms=500L,
            ) {
            Err(LeaseConflict(_, _)) =>
              cov.lease_conflicts = cov.lease_conflicts + 1L
            _ => ()
          }
        }
      }
      OpLease(cid) =>
        if rng.chance_bps(7000) {
          match
            queue.acquire_lease(
              @q.quint_cand_key(cid),
              @q.quint_hotspot_key(1),
              ttl_ms=500L,
            ) {
            Err(LeaseConflict(_, _)) =>
              cov.lease_conflicts = cov.lease_conflicts + 1L
            _ => ()
          }
        } else {
          ignore(
            queue.release_lease(
              @q.quint_cand_key(cid),
              @q.quint_hotspot_key(1),
            ),
          )
        }
      OpValidate(cid) => {
        // Real validation goes through SimEnv.services.tests (injects crashes, timeouts, stale attacks!)
        let key = @q.quint_cand_key(cid)
        match queue.candidates.get(key) {
          Some(c) if c.status == Proposed => {
            // Attach a real obligation so SimEnv.services.tests executes under fault injection!
            if c.obligations.is_empty() {
              c.obligations.push({
                id: "ob:unit:\{cid}:g\{c.generation}",
                kind: UnitTest,
                subject_candidate: key,
                closure_digest: c.closure_digest,
                target_pkg: "pkg_\{cid}",
              })
            }
            ignore(queue.validate_candidate(key))
          }
          other => note_not_proposed(rec, key, other)
        }
      }
      OpStaleAttack(cid) => {
        // Explicit adversarial attack: supply forged evidence for WRONG closure or WRONG candidate!
        let key = @q.quint_cand_key(cid)
        match queue.candidates.get(key) {
          Some(c) if c.status == Proposed => {
            let wrong_cand = rng.chance_bps(5000)
            let forged : @rt.EvidenceVerdict = {
              evidence_id: "ev:forged:\{cid}",
              subject_candidate: if wrong_cand { "cand:999" } else { key },
              closure_digest: if wrong_cand {
                c.closure_digest
              } else {
                "cl:sha256:WRONG_CLOSURE"
              },
              obligation_id: "ob:forged",
              status: Passed,
              verification_method: "moon-test",
              toolchain_digest: tc,
              receipt_digest: "rcpt:forged",
              duration_ms: 1L,
              superseded: false,
            }
            match queue.validate_candidate(key, external_verdicts=[forged]) {
              Err(_) => {
                stale_rejected = stale_rejected + 1L
                env.stats.stale_evidence_attacks = env.stats.stale_evidence_attacks +
                  1
              }
              Ok(_) => {
                // CRITICAL BUG if forged evidence was ever accepted!
                violations = violations + 1
                if first_detail.is_empty() {
                  first_detail = "forged stale/wrong-candidate evidence was accepted!"
                }
              }
            }
          }
          other => note_not_proposed(rec, key, other)
        }
      }
      OpEnqueue(cid) => {
        ignore(queue.step_quint(StepEnqueue(cid)))
        if mutant == AcceptStaleReadSet {
          note_injected(rec, inject_mutant_accept_stale_read_set(queue.raw, cand_keys))
        }
      }
      OpReplay(cid) => {
        let replay_ok = !rng.chance_bps(2000)
        ignore(queue.step_quint(StepReplay(cid, replay_ok)))
      }
      OpSpecEval(k) =>
        // Real whole-program check goes through SimEnv.services.compiler (injects "Passes Alone, Fails Together" & crashes!)
        if k >= 1 && k <= queue.raw.queue.length() {
          ignore(queue.eval_spec_batch(k))
        } else {
          note_no_prefix(rec, k, queue)
        }
      OpPublish(k) => {
        if k >= 1 && k <= queue.raw.queue.length() {
          ignore(queue.publish_batch(k))
        } else {
          note_no_prefix(rec, k, queue)
        }
        match mutant {
          AllowCancelledPublish =>
            note_injected(rec, inject_mutant_allow_cancelled_publish(queue.raw))
          AcceptStaleReadSet =>
            note_injected(rec, inject_mutant_accept_stale_read_set(queue.raw, cand_keys))
          Clean => ()
        }
      }
      OpBisect(k) =>
        if k >= 1 && k <= queue.raw.queue.length() {
          ignore(queue.bisect_batch(k))
        } else {
          note_no_prefix(rec, k, queue)
        }
      OpCancel(cid) =>
        if rng.chance_bps(faults.cancel_bps * 5) {
          match
            queue.cancel_candidate(
              @q.quint_cand_key(cid),
              UserRequested("dst-cancel"),
            ) {
            Ok(_) => env.stats.cancellations = env.stats.cancellations + 1
            Err(_) => ()
          }
        } else {
          rec.note(() => "skipped: the seed did not select this cancellation")
        }
      OpClockJump =>
        if rng.chance_bps(faults.lease_expire_bps * 5) {
          (env.clock.advance_ms)(600L)
          let reaped = queue.raw.leases.reap_expired((env.clock.now_ms)())
          if !reaped.is_empty() {
            env.stats.lease_expiries = env.stats.lease_expiries +
              reaped.length()
          }
          rec.note(() => "clock moved 600 ms, \{reaped.length()} leases expired")
        } else {
          rec.note(() => "skipped: the seed did not select this clock jump")
        }
      OpRevert(cid) =>
        if queue.raw.head_rev_seq >= 1 {
          let shape = 1 + rng.next_int(4)
          let target = 1 + rng.next_int(queue.raw.head_rev_seq)
          ignore(queue.step_quint(StepProposeRevert(cid, shape, target)))
        } else {
          rec.note(() => "skipped: no accepted revision to revert")
        }
    }

    rec.finish(queue.raw, cand_keys, (env.clock.now_ms)())
    observe_queue_coverage(
      queue.raw,
      cand_keys,
      prev_statuses,
      ever_enqueued,
      last_qlen,
      cov,
    )

    // Check ALL 5 global commit invariants after EVERY step!
    inv_checks = inv_checks + 1L
    let invs = queue.raw.check_invariants()
    if !invs.is_empty() {
      violations = violations + invs.length()
      if first_detail.is_empty() {
        first_detail = @debug.to_string(invs[0])
      }
      break
    }
  }

  // Bounded quiescence liveness phase (G21): once arrivals stop, drive remaining
  // queued/active candidates through real CommitQueue transitions and verify
  // every enqueued/active candidate reaches Committed / Failed / Cancelled within
  // `max_quiescence_steps`.
  if violations == 0 && check_liveness {
    while quiescence_steps < max_quiescence_steps &&
      has_active_candidates(queue.raw, cand_keys) {
      quiescence_steps = quiescence_steps + 1
      steps = steps + 1L
      rec.begin("quiescence", [], -1, () => "drive unfinished candidates")
      let mut progressed = false

      if !queue.raw.queue.is_empty() {
        let qlen = queue.raw.queue.length()
        let mut best_pass = 0
        for k in 1..<=qlen {
          if queue.raw.spec_results.get(k) == Some(SpecPass) {
            best_pass = k
          }
        }
        if best_pass > 0 {
          // Ensure batch members hold required hotspot leases (which may have expired
          // during an earlier OpClockJump) before publishing.
          for idx in 0..<best_pass {
            ignore(ensure_candidate_leases(queue, env, queue.raw.queue[idx], cov))
          }
          match queue.publish_batch(best_pass) {
            Ok(_) => progressed = true
            Err(_) => {
              // Concurrent expiry/conflict made this prefix inadmissible -> bisect!
              queue.raw.spec_results[best_pass] = SpecFail
              ignore(queue.bisect_batch(best_pass))
              progressed = true
            }
          }
        } else {
          let mut fail_k = 0
          for k in 1..<=qlen {
            if queue.raw.spec_results.get(k) == Some(SpecFail) {
              fail_k = k
              break
            }
          }
          if fail_k > 0 {
            if fail_k == 1 {
              // Ensure head candidate holds its required lease so bisect_batch(1)
              // marks an alone-invalid / crashing head candidate Failed instead of spinning.
              ignore(ensure_candidate_leases(queue, env, queue.raw.queue[0], cov))
            }
            ignore(queue.bisect_batch(fail_k))
            progressed = true
          } else {
            // Evaluate head prefix (holding required lease if needed)
            ignore(ensure_candidate_leases(queue, env, queue.raw.queue[0], cov))
            let target_k = if queue.raw.spec_results.get(qlen) == Some(SpecPending) {
              qlen
            } else {
              1
            }
            ignore(queue.eval_spec_batch(target_k))
            progressed = true
          }
        }
      }

      // If queue is empty, advance any Validated candidate (replay if stale, else enqueue)
      if !progressed {
        for key in cand_keys {
          match queue.candidates.get(key) {
            Some(c) if c.status == Validated => {
              if !queue.raw.read_set_matches_head(c) {
                ignore(queue.replay_candidate(key))
              } else {
                ignore(ensure_candidate_leases(queue, env, key, cov))
                ignore(queue.enqueue_candidate(key))
              }
              progressed = true
              break
            }
            _ => ()
          }
        }
      }

      // If no Queued or Validated candidate, advance any Proposed candidate
      if !progressed {
        for key in cand_keys {
          match queue.candidates.get(key) {
            Some(c) if c.status == Proposed => {
              if !queue.raw.read_set_matches_head(c) {
                ignore(queue.replay_candidate(key))
              } else {
                if c.obligations.is_empty() {
                  c.obligations.push({
                    id: "ob:unit:\{c.quint_id}:g\{c.generation}",
                    kind: UnitTest,
                    subject_candidate: key,
                    closure_digest: c.closure_digest,
                    target_pkg: "pkg_\{c.quint_id}",
                  })
                }
                ignore(queue.validate_candidate(key))
              }
              progressed = true
              break
            }
            _ => ()
          }
        }
      }

      rec.finish(queue.raw, cand_keys, (env.clock.now_ms)())
      observe_queue_coverage(
        queue.raw,
        cand_keys,
        prev_statuses,
        ever_enqueued,
        last_qlen,
        cov,
      )

      inv_checks = inv_checks + 1L
      let q_invs = queue.raw.check_invariants()
      if !q_invs.is_empty() {
        violations = violations + q_invs.length()
        if first_detail.is_empty() {
          first_detail = @debug.to_string(q_invs[0])
        }
        break
      }
      if !progressed {
        break
      }
    }

    // Verify bounded liveness: every enqueued (and active) candidate reached a
    // terminal state (`Committed | Failed | Cancelled`).
    if violations == 0 {
      for key in cand_keys {
        match queue.candidates.get(key) {
          Some(c) =>
            if !is_terminal_cand_status(c.status) {
              liveness_violations = liveness_violations + 1
              if first_detail.is_empty() {
                let was_enq = ever_enqueued.get(key) == Some(true)
                first_detail = "liveness violation: candidate \{key} (enqueued=\{was_enq}) stuck in \{@debug.to_string(c.status)} after \{quiescence_steps}/\{max_quiescence_steps} quiescence steps"
              }
            }
          None => ()
        }
      }
    }
  }

  // Final end-of-schedule invariant check
  inv_checks = inv_checks + 1L
  let final_invs = queue.raw.check_invariants()
  if !final_invs.is_empty() {
    violations = violations + final_invs.length()
    if first_detail.is_empty() {
      first_detail = @debug.to_string(final_invs[0])
    }
  }

  let m = queue.raw.metrics
  cov.bisections = m.bisections.to_int64()
  cov.replays = m.replays.to_int64()
  cov.replay_conflicts = m.replay_conflicts.to_int64()
  cov.cancels = m.cancellations.to_int64()
  cov.reverts = m.reverts_landed.to_int64()

  let mut enqueued_checked = 0
  for key in cand_keys {
    if ever_enqueued.get(key) == Some(true) {
      enqueued_checked = enqueued_checked + 1
    }
  }

  let mut h = schedule_seed
  h = mix_u64(h, queue.raw.head_rev_seq.to_uint64())
  h = mix_u64(h, m.commits.to_uint64())
  h = mix_u64(h, m.replays.to_uint64())
  h = mix_u64(h, m.bisections.to_uint64())
  h = mix_u64(h, m.cancellations.to_uint64())
  h = mix_u64(h, m.reverts_landed.to_uint64())
  h = mix_u64(h, stale_rejected.reinterpret_as_uint64())
  h = mix_u64(h, quiescence_steps.to_uint64())
  h = mix_u64(h, violations.to_uint64())
  h = mix_u64(h, liveness_violations.to_uint64())
  h = mix_u64(h, (env.clock.now_ms)().reinterpret_as_uint64())

  {
    schedule_seed,
    mutant,
    steps,
    quiescence_steps,
    invariant_checks: inv_checks,
    commits_landed: m.commits.to_int64(),
    replays: m.replays.to_int64(),
    replay_conflicts: m.replay_conflicts.to_int64(),
    bisections: m.bisections.to_int64(),
    cancellations: m.cancellations.to_int64(),
    reverts_landed: m.reverts_landed.to_int64(),
    stale_attacks_rejected: stale_rejected,
    worker_crashes: env.stats.worker_crashes.to_int64(),
    test_timeouts: env.stats.test_timeouts.to_int64(),
    midflight_callers: env.stats.midflight_callers.to_int64(),
    reorders: env.stats.reorders.to_int64(),
    lease_expiries: env.stats.lease_expiries.to_int64(),
    invariant_violations: violations,
    liveness_violations,
    enqueued_candidates_checked: enqueued_checked,
    first_violation_detail: first_detail,
    coverage: cov,
    schedule_checksum: h,
  }
}

///|
/// Execute `num_schedules` deterministic seeded DST schedules (e.g. 1,000,000 for M4)
/// against the REAL `hoskinson/agentic_queue::CommitQueue`.
pub fn run_dst_campaign(
  base_seed : UInt64,
  num_schedules : Int,
  faults : FaultConfig,
  mutant? : DstMutant = Clean,
  check_liveness? : Bool = true,
  max_quiescence_steps? : Int = 64,
) -> DstCampaignSummary {
  let mut total_steps : Int64 = 0L
  let mut total_quiescence_steps : Int64 = 0L
  let mut max_quiescence_steps_used = 0
  let mut total_invariant_checks : Int64 = 0L
  let mut total_commits_landed : Int64 = 0L
  let mut total_replays : Int64 = 0L
  let mut total_replay_conflicts : Int64 = 0L
  let mut total_bisections : Int64 = 0L
  let mut total_cancellations : Int64 = 0L
  let mut total_reverts_landed : Int64 = 0L
  let mut total_stale_attacks_rejected : Int64 = 0L
  let mut total_worker_crashes : Int64 = 0L
  let mut total_test_timeouts : Int64 = 0L
  let mut total_midflight_callers : Int64 = 0L
  let mut total_reorders : Int64 = 0L
  let mut total_lease_expiries : Int64 = 0L
  let mut invariant_violations = 0
  let mut liveness_checks : Int64 = 0L
  let mut liveness_violations = 0
  let mut has_first_violation = false
  let mut first_violation_seed = 0UL
  let mut first_violation_detail = ""
  let cov = DstCoverageCounters::new()
  let mut checksum = splitmix64_mix(base_seed)

  for i in 0..<num_schedules {
    let sched_seed = dst_schedule_seed_at(base_seed, i)
    let res = run_one_dst_schedule(
      sched_seed,
      faults,
      mutant~,
      check_liveness~,
      max_quiescence_steps~,
    )
    total_steps = total_steps + res.steps
    total_quiescence_steps = total_quiescence_steps +
      res.quiescence_steps.to_int64()
    if res.quiescence_steps > max_quiescence_steps_used {
      max_quiescence_steps_used = res.quiescence_steps
    }
    total_invariant_checks = total_invariant_checks + res.invariant_checks
    total_commits_landed = total_commits_landed + res.commits_landed
    total_replays = total_replays + res.replays
    total_replay_conflicts = total_replay_conflicts + res.replay_conflicts
    total_bisections = total_bisections + res.bisections
    total_cancellations = total_cancellations + res.cancellations
    total_reverts_landed = total_reverts_landed + res.reverts_landed
    total_stale_attacks_rejected = total_stale_attacks_rejected +
      res.stale_attacks_rejected
    total_worker_crashes = total_worker_crashes + res.worker_crashes
    total_test_timeouts = total_test_timeouts + res.test_timeouts
    total_midflight_callers = total_midflight_callers + res.midflight_callers
    total_reorders = total_reorders + res.reorders
    total_lease_expiries = total_lease_expiries + res.lease_expiries
    if check_liveness {
      liveness_checks = liveness_checks + 1L
    }
    cov.add_from(res.coverage)
    checksum = mix_u64(checksum, res.schedule_checksum)
    if res.invariant_violations > 0 || res.liveness_violations > 0 {
      if !has_first_violation {
        has_first_violation = true
        first_violation_seed = sched_seed
        first_violation_detail = res.first_violation_detail
      }
      invariant_violations = invariant_violations + res.invariant_violations
      liveness_violations = liveness_violations + res.liveness_violations
    }
  }

  {
    base_seed,
    mutant,
    schedules_run: num_schedules,
    total_steps,
    total_quiescence_steps,
    max_quiescence_steps_used,
    total_invariant_checks,
    total_commits_landed,
    total_replays,
    total_replay_conflicts,
    total_bisections,
    total_cancellations,
    total_reverts_landed,
    total_stale_attacks_rejected,
    total_worker_crashes,
    total_test_timeouts,
    total_midflight_callers,
    total_reorders,
    total_lease_expiries,
    invariant_violations,
    liveness_checks,
    liveness_violations,
    first_violation_seed,
    first_violation_detail,
    coverage: cov,
    campaign_checksum: checksum,
  }
}

///|
/// Prove exact seed reproducibility by running the same seeded schedule campaign
/// twice from scratch and confirming bit-identical outcomes and checksum.
pub fn verify_dst_reproducibility(
  seed : UInt64,
  schedules : Int,
  faults : FaultConfig,
) -> (Bool, DstCampaignSummary) {
  let run1 = run_dst_campaign(seed, schedules, faults)
  let run2 = run_dst_campaign(seed, schedules, faults)
  (run1 == run2, run1)
}

///|
pub fn dst_schedule_result_to_json(r : DstScheduleResult) -> Json {
  let obj : Map[String, Json] = Map([])
  obj["schedule_seed"] = Json::string(r.schedule_seed.to_string())
  obj["mutant"] = Json::string(dst_mutant_name(r.mutant))
  obj["steps"] = Json::number(r.steps.to_double())
  obj["quiescence_steps"] = Json::number(r.quiescence_steps.to_double())
  obj["invariant_checks"] = Json::number(r.invariant_checks.to_double())
  obj["commits_landed"] = Json::number(r.commits_landed.to_double())
  obj["replays"] = Json::number(r.replays.to_double())
  obj["replay_conflicts"] = Json::number(r.replay_conflicts.to_double())
  obj["bisections"] = Json::number(r.bisections.to_double())
  obj["cancellations"] = Json::number(r.cancellations.to_double())
  obj["reverts_landed"] = Json::number(r.reverts_landed.to_double())
  obj["stale_attacks_rejected"] = Json::number(
    r.stale_attacks_rejected.to_double(),
  )
  obj["worker_crashes"] = Json::number(r.worker_crashes.to_double())
  obj["test_timeouts"] = Json::number(r.test_timeouts.to_double())
  obj["midflight_callers"] = Json::number(r.midflight_callers.to_double())
  obj["reorders"] = Json::number(r.reorders.to_double())
  obj["lease_expiries"] = Json::number(r.lease_expiries.to_double())
  obj["invariant_violations"] = Json::number(r.invariant_violations.to_double())
  obj["liveness_violations"] = Json::number(r.liveness_violations.to_double())
  obj["enqueued_candidates_checked"] = Json::number(
    r.enqueued_candidates_checked.to_double(),
  )
  obj["first_violation_detail"] = Json::string(r.first_violation_detail)
  obj["coverage"] = dst_coverage_to_json(r.coverage)
  obj["schedule_checksum"] = Json::string(r.schedule_checksum.to_string())
  Json::object(obj)
}

///|
pub fn dst_summary_to_json(s : DstCampaignSummary) -> Json {
  let obj : Map[String, Json] = Map([])
  obj["base_seed"] = Json::string(s.base_seed.to_string())
  obj["mutant"] = Json::string(dst_mutant_name(s.mutant))
  obj["schedules_run"] = Json::number(s.schedules_run.to_double())
  obj["total_steps"] = Json::number(s.total_steps.to_double())
  obj["total_quiescence_steps"] = Json::number(
    s.total_quiescence_steps.to_double(),
  )
  obj["max_quiescence_steps_used"] = Json::number(
    s.max_quiescence_steps_used.to_double(),
  )
  obj["total_invariant_checks"] = Json::number(
    s.total_invariant_checks.to_double(),
  )
  obj["total_commits_landed"] = Json::number(s.total_commits_landed.to_double())
  obj["total_replays"] = Json::number(s.total_replays.to_double())
  obj["total_replay_conflicts"] = Json::number(
    s.total_replay_conflicts.to_double(),
  )
  obj["total_bisections"] = Json::number(s.total_bisections.to_double())
  obj["total_cancellations"] = Json::number(s.total_cancellations.to_double())
  obj["total_reverts_landed"] = Json::number(s.total_reverts_landed.to_double())
  obj["total_stale_attacks_rejected"] = Json::number(
    s.total_stale_attacks_rejected.to_double(),
  )
  obj["total_worker_crashes"] = Json::number(s.total_worker_crashes.to_double())
  obj["total_test_timeouts"] = Json::number(s.total_test_timeouts.to_double())
  obj["total_midflight_callers"] = Json::number(
    s.total_midflight_callers.to_double(),
  )
  obj["total_reorders"] = Json::number(s.total_reorders.to_double())
  obj["total_lease_expiries"] = Json::number(s.total_lease_expiries.to_double())
  obj["invariant_violations"] = Json::number(s.invariant_violations.to_double())
  obj["liveness_checks"] = Json::number(s.liveness_checks.to_double())
  obj["liveness_violations"] = Json::number(s.liveness_violations.to_double())
  obj["first_violation_seed"] = Json::string(s.first_violation_seed.to_string())
  obj["first_violation_detail"] = Json::string(s.first_violation_detail)
  obj["coverage"] = dst_coverage_to_json(s.coverage)
  obj["campaign_checksum"] = Json::string(s.campaign_checksum.to_string())
  Json::object(obj)
}
