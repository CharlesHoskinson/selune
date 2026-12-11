///|
/// Integer keys and values use the portable ITF representation, including in maps.
fn itf_num(n : Int32) -> Json {
  Json::object({ "#bigint": Json::string(n.to_string()) })
}

///|
fn itf_tag(name : String) -> Json {
  Json::object({
    "tag": Json::string(name),
    "value": Json::object({ "#tup": [] }),
  })
}

///|
fn itf_set(ns : Array[Int32]) -> Json {
  Json::object({ "#set": Json::array(ns.map(itf_num)) })
}

///|
fn itf_int_map(entries : Array[(Int32, Json)]) -> Json {
  Json::object({
    "#map": Json::array(entries.map(e => Json::array([itf_num(e.0), e.1]))),
  })
}

///|
fn itf_defs(a : Int32, b : Int32) -> Json {
  itf_int_map([(1, itf_num(a)), (2, itf_num(b))])
}

///|
fn scheduler_state(s : CommitQueueSnapshot) -> Map[String, Json] {
  let candidates = s.candidates.map(c => {
    (
      c.cand_id,
      Json::object({
        "status": itf_tag(c.status),
        "baseRev": itf_num(c.base_rev),
        "readSet": itf_defs(c.read_d1, c.read_d2),
        "writeDefs": itf_set(c.write_defs),
        "needsLease": itf_set(c.needs_lease),
        "generation": itf_num(c.generation),
        "closureDigest": itf_num(c.closure_digest),
        "evidenceValid": @json.to_json(c.evidence_valid),
        "evidenceClosure": itf_num(c.evidence_closure),
        "aloneValid": @json.to_json(c.alone_valid),
        "isRevert": @json.to_json(c.is_revert),
        "revertTargetRev": itf_num(c.revert_target_rev),
      }),
    )
  })
  let commits = s.accepted_commits.map(c => {
    Json::object({
      "candId": itf_num(c.cand_id),
      "rev": itf_num(c.rev),
      "closureDigest": itf_num(c.closure_digest),
      "evidenceValid": @json.to_json(c.evidence_valid),
      "evidenceClosure": itf_num(c.evidence_closure),
      "readSet": itf_defs(c.read_d1, c.read_d2),
      "headVersionsAtCommit": itf_defs(c.head_d1, c.head_d2),
      "wholeProgramPassed": @json.to_json(c.whole_program_passed),
      "prefixSpecOutcome": itf_tag(c.prefix_spec_outcome),
      "batchTipPassed": @json.to_json(c.batch_tip_passed),
      "aloneValid": @json.to_json(c.alone_valid),
    })
  })
  {
    "headRev": itf_num(s.head_rev),
    "history": Json::array(s.history.map(itf_num)),
    "prevHistoryLen": itf_num(s.prev_history_len),
    "headVersions": itf_defs(s.head_d1, s.head_d2),
    "revWholeProgramOk": itf_int_map(
      s.rev_wp_ok.map(p => (p.0, @json.to_json(p.1))),
    ),
    "candidates": itf_int_map(candidates),
    "queue": Json::array(s.queue.map(itf_num)),
    "specResults": itf_int_map([
      (1, itf_tag(s.spec_1)),
      (2, itf_tag(s.spec_2)),
      (3, itf_tag(s.spec_3)),
    ]),
    "leases": itf_int_map([(1, itf_num(s.lease_h1))]),
    "acceptedCommits": Json::array(commits),
    "committedSet": itf_set(s.committed_set),
    "committedCandIds": itf_set(s.committed_cand_ids),
    "cancelledCands": itf_set(s.cancelled_cands),
    "supersededRevs": itf_set(s.superseded_revs),
  }
}

///|
/// Run the speculative scheduler on two independent proposals. Capture the compiler
/// result at its service boundary before the queue computes the modeled evaluation.
pub fn capture_scheduler_wave(
  services : @rt.ValidationServices,
  toolchain_digest : String,
) -> Result[Json, String] {
  let mut compiler_result : Bool? = None
  let mut incident : String? = None
  let compiler : @rt.CompilerService = {
    ..services.compiler,
    check_whole_program: (wt, ids, digest) => {
      let actual = (services.compiler.check_whole_program)(wt, ids, digest)
      match actual.status {
        Passed => compiler_result = Some(true)
        Failed => compiler_result = Some(false)
        other =>
          incident = Some(
            "whole-program validation incident: " + @debug.to_string(other),
          )
      }
      actual
    },
  }
  let q = @q.CommitQueue::new_quint_domain(
    { ..services, compiler, },
    toolchain_digest~,
  )
  let states : Array[Json] = []
  let vars : Array[String] = []
  fn record(action : String, inputs : Map[String, Json]) -> Unit {
    let state = scheduler_state(project_queue_to_snapshot(q))
    state["mbt::actionTaken"] = Json::string(action)
    let picks : Map[String, Json] = Map([])
    for key, v in inputs {
      picks[key] = Json::object({ "tag": "Some", "value": v })
    }
    state["mbt::nondetPicks"] = Json::object(picks)
    if states.is_empty() {
      for key, _ in state {
        vars.push(key)
      }
      vars.sort()
    }
    state["#meta"] = Json::object({ "index": @json.to_json(states.length()) })
    states.push(Json::object(state))
  }
  record("init", {})
  for cid in [1, 2] {
    for
      (action, name, args) in [
        (
          @q.QueueAction::StepPropose(cid, cid, false, true),
          "stepPropose",
          {
            "candId": itf_num(cid),
            "shape": itf_num(cid),
            "requireHotspot": false,
            "aloneOk": true,
          },
        ),
        (StepValidate(cid), "stepValidate", { "candId": itf_num(cid) }),
        (StepEnqueue(cid), "stepEnqueue", { "candId": itf_num(cid) }),
      ] {
      if q.step_quint(action) is Err(e) {
        return Err(@debug.to_string(e))
      }
      record(name, args)
    }
  }
  compiler_result = None
  ignore(
    q.process_speculative_wave_observed(event => {
      match event {
        Evaluated(depth) => {
          if compiler_result is Some(ok) {
            record("stepEvalSpecBatch", {
              "prefixLen": itf_num(depth),
              "wholeProgramOk": @json.to_json(ok),
            })
          } else {
            incident = Some("evaluation outside the observed compiler domain")
          }
          compiler_result = None
        }
        Published(depth) =>
          record("stepPublishBatch", { "prefixLen": itf_num(depth) })
        Bisected(depth) =>
          record("stepBisectBatch", { "prefixLen": itf_num(depth) })
        Rejected(e) => incident = Some(@debug.to_string(e))
      }
    }),
  )
  if incident is Some(e) {
    return Err(e)
  }
  Ok(
    Json::object({ "vars": @json.to_json(vars), "states": Json::array(states) }),
  )
}

///|
/// Replay actions only. This adapter receives no model state or scheduler decisions beyond its inputs.
pub fn scheduler_queue_observations(
  trace : ItfTrace,
  skip_publish : Bool,
) -> Result[Array[Json], String] {
  let mut driver = CommitQueueDriver::new()
  let values : Array[Json] = []
  for state in trace.states {
    if !(skip_publish && state.action == "stepPublishBatch") {
      driver = match driver.apply(state.action, state.nondet_picks) {
        Ok(next) => next
        Err(e) => return Err(e)
      }
    }
    values.push(
      Json::array(project_queue_to_snapshot(driver.queue).queue.map(itf_num)),
    )
  }
  Ok(values)
}
