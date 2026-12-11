///|
/// Step-by-step Quint ITF trace conformance driver connecting `spec/commit_queue.qnt`
/// directly to the REAL `hoskinson/agentic_queue::CommitQueue` via `QueueStateProjection`.

///|
fn cand_status_to_quint_tag(st : @q.CandStatus) -> String {
  match st {
    Idle => "Idle"
    Proposed => "Proposed"
    Validated => "Validated"
    Queued => "Queued"
    Committed => "Committed"
    Failed => "Failed"
    Cancelled => "Cancelled"
    Expired => "Expired"
  }
}

///|
fn spec_outcome_to_quint_tag(o : @q.SpecOutcome) -> String {
  match o {
    SpecPending => "SpecPending"
    SpecPass => "SpecPass"
    SpecFail => "SpecFail"
  }
}

///|
fn map_get_int_or(m : Map[Int, Int], key : Int, fallback : Int) -> Int {
  match m.get(key) {
    Some(v) => v
    None => fallback
  }
}

///|
/// Convert `@q.CommitQueue::project_state()` (`QueueStateProjection`) 1:1 into
/// `CommitQueueSnapshot` for direct equality checking against decoded Quint ITF states.
pub fn project_queue_to_snapshot(
  queue : @q.CommitQueue,
) -> CommitQueueSnapshot {
  let proj = queue.project_state()
  let rev_wp_ok : Array[(Int, Bool)] = []
  proj.rev_whole_program_ok.each((r, ok) => rev_wp_ok.push((r, ok)))
  rev_wp_ok.sort_by((a, b) => a.0.compare(b.0))

  let candidates : Array[CandSnapshot] = []
  proj.candidates.each((cid, c) => {
    let wd = c.write_defs.copy()
    wd.sort()
    let nl = c.needs_lease.copy()
    nl.sort()
    candidates.push({
      cand_id: cid,
      status: cand_status_to_quint_tag(c.status),
      base_rev: c.base_rev,
      read_d1: map_get_int_or(c.read_set, 1, 0),
      read_d2: map_get_int_or(c.read_set, 2, 0),
      write_defs: wd,
      needs_lease: nl,
      generation: c.generation,
      closure_digest: c.closure_digest,
      evidence_valid: c.evidence_valid,
      evidence_closure: c.evidence_closure,
      alone_valid: c.alone_valid,
      is_revert: c.is_revert,
      revert_target_rev: c.revert_target_rev,
    })
  })
  candidates.sort_by((a, b) => a.cand_id.compare(b.cand_id))

  let spec_1 = match proj.spec_results.get(1) {
    Some(o) => spec_outcome_to_quint_tag(o)
    None => "SpecPending"
  }
  let spec_2 = match proj.spec_results.get(2) {
    Some(o) => spec_outcome_to_quint_tag(o)
    None => "SpecPending"
  }
  let spec_3 = match proj.spec_results.get(3) {
    Some(o) => spec_outcome_to_quint_tag(o)
    None => "SpecPending"
  }

  let accepted_commits : Array[CommitRecordSnapshot] = []
  for rec in proj.accepted_commits {
    accepted_commits.push({
      cand_id: rec.cand_id,
      rev: rec.rev,
      closure_digest: rec.closure_digest,
      evidence_valid: rec.evidence_valid,
      evidence_closure: rec.evidence_closure,
      read_d1: map_get_int_or(rec.read_set, 1, 0),
      read_d2: map_get_int_or(rec.read_set, 2, 0),
      head_d1: map_get_int_or(rec.head_versions_at_commit, 1, 0),
      head_d2: map_get_int_or(rec.head_versions_at_commit, 2, 0),
      whole_program_passed: rec.whole_program_passed,
      prefix_spec_outcome: spec_outcome_to_quint_tag(rec.prefix_spec_outcome),
      batch_tip_passed: rec.batch_tip_passed,
      alone_valid: rec.alone_valid,
    })
  }

  let committed_set = proj.committed_set.copy()
  committed_set.sort()
  let committed_cand_ids = proj.committed_cand_ids.copy()
  committed_cand_ids.sort()
  let cancelled_cands = proj.cancelled_cands.copy()
  cancelled_cands.sort()
  let superseded_revs = proj.superseded_revs.copy()
  superseded_revs.sort()

  {
    head_rev: proj.head_rev,
    history: proj.history.copy(),
    prev_history_len: proj.prev_history_len,
    head_d1: map_get_int_or(proj.head_versions, 1, 1),
    head_d2: map_get_int_or(proj.head_versions, 2, 1),
    rev_wp_ok,
    candidates,
    queue: proj.queue.copy(),
    spec_1,
    spec_2,
    spec_3,
    lease_h1: map_get_int_or(proj.leases, 1, 0),
    accepted_commits,
    committed_set,
    committed_cand_ids,
    cancelled_cands,
    superseded_revs,
  }
}

///|
pub struct CommitQueueDriver {
  queue : @q.CommitQueue
  broken_cancel : Bool
}

///|
fn make_fresh_quint_queue() -> @q.CommitQueue {
  let init_digests : Map[String, String] = {
    "def:1": "if:sha256:def1:v1",
    "def:2": "if:sha256:def2:v1",
  }
  let services = @rt.ValidationServices::deterministic_mock(
    "rev:0",
    init_digests,
    "tc:sha256:quint-conformance",
  )
  @q.CommitQueue::new_quint_domain(
    services,
    toolchain_digest="tc:sha256:quint-conformance",
  )
}

///|
pub fn CommitQueueDriver::new(broken_cancel? : Bool = false) -> CommitQueueDriver {
  { queue: make_fresh_quint_queue(), broken_cancel }
}

///|
fn req_pick_int(picks : Json, name : String) -> Result[Int, String] {
  match required_nondet(picks, name) {
    Ok(v) => decode_itf_int(v)
    Err(e) => Err(e)
  }
}

///|
fn req_pick_bool(picks : Json, name : String) -> Result[Bool, String] {
  match required_nondet(picks, name) {
    Ok(v) => decode_itf_bool(v)
    Err(e) => Err(e)
  }
}

///|
fn CommitQueueDriver::apply(
  self : CommitQueueDriver,
  action : String,
  picks : Json,
) -> Result[CommitQueueDriver, String] {
  if action == "init" {
    let fresh = make_fresh_quint_queue()
    let violations = fresh.check_invariants()
    if !violations.is_empty() {
      return Err("invariant violation after init: \{@debug.to_string(violations[0])}")
    }
    return Ok({ queue: fresh, broken_cancel: self.broken_cancel })
  }
  let step_res : Result[Unit, @q.QueueError] = match action {
    "stepPropose" => {
      let cid = match req_pick_int(picks, "candId") {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let shape = match req_pick_int(picks, "shape") {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let req_hs = match req_pick_bool(picks, "requireHotspot") {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let alone_ok = match req_pick_bool(picks, "aloneOk") {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      self.queue.step_quint(StepPropose(cid, shape, req_hs, alone_ok))
    }
    "stepProposeRevert" => {
      let cid = match req_pick_int(picks, "candId") {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let shape = match req_pick_int(picks, "shape") {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let target = match req_pick_int(picks, "targetRev") {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      self.queue.step_quint(StepProposeRevert(cid, shape, target))
    }
    "stepAcquireLease" => {
      let cid = match req_pick_int(picks, "candId") {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let hs = match req_pick_int(picks, "hotspot") {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      self.queue.step_quint(StepAcquireLease(cid, hs))
    }
    "stepReleaseLease" => {
      let cid = match req_pick_int(picks, "candId") {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let hs = match req_pick_int(picks, "hotspot") {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      self.queue.step_quint(StepReleaseLease(cid, hs))
    }
    "stepValidate" => {
      let cid = match req_pick_int(picks, "candId") {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      self.queue.step_quint(StepValidate(cid))
    }
    "stepEnqueue" => {
      let cid = match req_pick_int(picks, "candId") {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      self.queue.step_quint(StepEnqueue(cid))
    }
    "stepReplay" => {
      let cid = match req_pick_int(picks, "candId") {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let ok = match req_pick_bool(picks, "replayOk") {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      self.queue.step_quint(StepReplay(cid, ok))
    }
    "stepEvalSpecBatch" => {
      let k = match req_pick_int(picks, "prefixLen") {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let wp_ok = match req_pick_bool(picks, "wholeProgramOk") {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      self.queue.step_quint(StepEvalSpecBatch(k, wp_ok))
    }
    "stepPublishBatch" => {
      let k = match req_pick_int(picks, "prefixLen") {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      self.queue.step_quint(StepPublishBatch(k))
    }
    "stepBisectBatch" => {
      let k = match req_pick_int(picks, "prefixLen") {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      self.queue.step_quint(StepBisectBatch(k))
    }
    "stepCancel" => {
      let cid = match req_pick_int(picks, "candId") {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      if self.broken_cancel {
        // Deliberate drift negative control: drop the cancel action!
        Ok(())
      } else {
        self.queue.step_quint(StepCancel(cid))
      }
    }
    _ => return Err("unknown Quint commit_queue action: \{action}")
  }
  match step_res {
    Err(qe) => return Err("CommitQueue rejected \{action}: \{@debug.to_string(qe)}")
    Ok(_) => ()
  }
  let violations = self.queue.check_invariants()
  if !violations.is_empty() {
    return Err(
      "CommitQueue invariant violation after \{action}: \{@debug.to_string(violations[0])}",
    )
  }
  Ok(self)
}

///|
/// Replay a suite of Quint ITF traces step-by-step against the REAL `libs/queue`
/// implementation via `QueueStateProjection`, verifying 100% state equality at every step.
pub fn replay_commit_queue_suite(
  traces : Array[ItfTrace],
  broken_cancel? : Bool = false,
) -> Result[ReplaySuiteSummary, SuiteError] {
  replay_suite(
    traces,
    () => CommitQueueDriver::new(broken_cancel~),
    (driver, action, picks) => driver.apply(action, picks),
    driver => project_queue_to_snapshot(driver.queue),
    decode_commit_queue_snapshot,
  )
}

///| Execute action-only inputs for the MARS cancellation pilot. The model
/// observations are held by the caller. The control skips the real cancel call.
pub fn cancellation_observations(trace : ItfTrace, skip_cancel : Bool) -> Result[Array[Json], String] {
  let mut driver = CommitQueueDriver::new(broken_cancel=skip_cancel)
  let observed : Array[Json] = []
  for state in trace.states {
    driver = match driver.apply(state.action, state.nondet_picks) {
      Ok(next) => next
      Err(e) => return Err(e)
    }
    let ids = project_queue_to_snapshot(driver.queue).cancelled_cands
    observed.push(Json::object({"#set": Json::array(ids.map(fn(id) {
      Json::object({"#bigint": Json::string(id.to_string())})
    }))}))
  }
  Ok(observed)
}
