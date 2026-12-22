///|
/// The seed of issue #33. It takes 29 steps and cancels candidates 2 and 3.
const ISSUE_SEED : UInt64 = 7136346090177712185UL

///|
fn issue_trace() -> DstTrace {
  record_dst_schedule(
    ISSUE_SEED,
    FaultConfig::adversarial(),
    mutant=AllowCancelledPublish,
    revision="rev-a",
  )
}

///|
fn saved(trace : DstTrace) -> DstRecording raise {
  match parse_dst_recording(dst_trace_to_json(trace).stringify()) {
    Ok(r) => r
    Err(e) => fail(e)
  }
}

///|
/// The trace as JSON, with one top-level change.
fn edited(trace : DstTrace, change : (Map[String, Json]) -> Unit) -> String {
  guard! dst_trace_to_json(trace) is Object(root)
  change(root)
  Json::object(root).stringify()
}

///|
fn with_step(
  trace : DstTrace,
  n : Int32,
  change : (DstTraceStep) -> DstTraceStep,
) -> DstTrace {
  let steps = trace.steps.copy()
  steps[n - 1] = change(steps[n - 1])
  { ..trace, steps, }
}

///|
test "recording changes no result, and a replay of a trace matches completely" {
  let faults = FaultConfig::adversarial()
  for mutant in [DstMutant::Clean, AllowCancelledPublish, AcceptStaleReadSet] {
    for i in 0..<150 {
      let seed = dst_schedule_seed_at(0x20261128UL, i)
      let trace = record_dst_schedule(seed, faults, mutant~)
      assert_eq(trace.result, run_one_dst_schedule(seed, faults, mutant~))
      assert_eq(trace.steps.length().to_int64(), trace.result.steps)
      let recording = saved(trace)
      assert_true(recording.compare(recording.replay()).is_complete_match())
    }
  }
}

///|
test "issue seed: an unchanged replay matches all 29 steps" {
  let trace = issue_trace()
  assert_eq(trace.steps.length(), 29)
  assert_eq(trace.result.schedule_checksum, 2477199538962872000UL)
  assert_true(
    trace.result.first_violation_detail.contains(
      "inv_cancelled_never_publishes",
    ),
  )
  let recording = saved(trace)
  let observed = recording.replay(revision="rev-a")
  let comparison = recording.compare(observed)
  assert_true(comparison.is_complete_match())
  assert_eq(comparison.compared, ["steps 1 to 29", "run summary"])
  let lines = recording.report(observed, comparison)
  assert_eq(lines[0], "Selune revision: rev-a (unchanged)")
  assert_eq(lines[lines.length() - 1], "RESULT: complete match (29 steps)")
}

///|
test "a rejected validation of a cancelled candidate differs from a skip" {
  let trace = issue_trace()
  let step = trace.steps[19]
  assert_eq(step.operation, "OpValidate(2)")
  assert_eq(step.outcome, ["skipped: cand:2 is Cancelled, not Proposed"])
  // The queue wrapper records any call, also one that a later edit adds.
  let env = SimEnv::new(1UL, "rev:0", Map([]), "tc", FaultConfig::clean())
  let rec = StepRecorder::new(true, 10)
  let queue = TracedQueue::new(
    @q.CommitQueue::new_quint_domain(env.services, toolchain_digest="tc"),
    rec,
  )
  ignore(queue.raw.step_quint(StepPropose(2, 1, false, true)))
  ignore(queue.raw.step_quint(StepCancel(2)))
  rec.begin("schedule", [OpValidate(2)], 0, () => "OpValidate(2)")
  ignore(queue.validate_candidate("cand:2"))
  rec.finish(queue.raw, ["cand:2"], 0L)
  let called = rec.steps[0].outcome
  assert_eq(called, [
    "validate_candidate(cand:2) returned CandidateCancelled(\"cand:2\")",
  ])
  let observed = with_step(trace, 20, fn(s) { { ..s, outcome: called, } })
  guard! saved(trace).compare(observed).difference is Some(d)
  assert_eq(
    (d.step, d.operation, d.field),
    (Some(20), "OpValidate(2)", "outcome"),
  )
  assert_eq(d.expected, "[skipped: cand:2 is Cancelled, not Proposed]")
  assert_true(d.observed.contains("CandidateCancelled(\"cand:2\")"))
}

///|
test "a missing duplicate in the pending list is found at step 1" {
  let trace = issue_trace()
  let pending = trace.steps[0].pending
  assert_eq(pending.filter(fn(op) { op == "OpLease(1)" }).length(), 2)
  let at = pending.search("OpLease(1)").unwrap()
  let recorded = with_step(trace, 1, fn(s) {
    let pending = s.pending.copy()
    ignore(pending.remove(at))
    { ..s, pending, }
  })
  let recording = saved(recorded)
  guard! recording.compare(recording.replay()).difference is Some(d)
  assert_eq(
    (d.step, d.operation, d.field),
    (Some(1), "OpPropose(1)", "pending"),
  )
}

///|
test "a different evidence ledger size is found at step 16" {
  let trace = issue_trace()
  let recorded = with_step(trace, 16, fn(s) {
    { ..s, evidence_ledger_size: 0, }
  })
  let recording = saved(recorded)
  guard! recording.compare(recording.replay()).difference is Some(d)
  assert_eq(d, {
    step: Some(16),
    operation: "OpValidate(1)",
    field: "evidence_ledger_size",
    expected: "0",
    observed: "1",
  })
}

///|
test "a changed revision is announced before the comparison" {
  let recording = saved(issue_trace())
  let observed = recording.replay(revision="rev-b")
  let lines = recording.report(observed, recording.compare(observed))
  assert_eq(lines[0], "Selune revision changed: rev-a -> rev-b")
}

///|
test "older summary reports are compared but never match completely" {
  let trace = issue_trace()
  for
    case in [
      ("moonbit-dst-schedule/1", "schedule"),
      ("moonbit-dst-mutant-report/1", "single_seed_replay"),
    ] {
    let (schema, field) = case
    let report : Map[String, Json] = { "schema": Json::string(schema) }
    report[field] = dst_schedule_result_to_json(trace.result)
    let raw = Json::object(report).stringify()
    guard! parse_dst_recording(raw) is Ok(recording)
    let comparison = recording.compare(recording.replay())
    assert_true(comparison.difference is None)
    assert_eq(comparison.compared, ["run summary"])
    assert_true(comparison.unknown.contains("steps: the recording has none"))
    assert_false(comparison.is_complete_match())
  }
}

///|
test "truncated and incomplete traces never match completely" {
  let trace = issue_trace()
  let limited = record_dst_schedule(
    ISSUE_SEED,
    FaultConfig::adversarial(),
    mutant=AllowCancelledPublish,
    max_steps=10,
  )
  assert_true(limited.truncated)
  assert_eq(limited.result, trace.result)
  let cut = fn(root : Map[String, Json]) {
    if root.get("steps") is Some(Array(steps)) {
      root["steps"] = Json::array(steps[:10].to_owned())
    }
  }
  let no_outcome = fn(root : Map[String, Json]) {
    if root.get("steps") is Some(Array(steps)) && steps[19] is Object(step) {
      step.remove("outcome")
    }
  }
  for
    case in [
      (dst_trace_to_json(limited).stringify(), "recorded steps after 10"),
      (edited(trace, cut), "recorded steps after 10"),
      (edited(trace, no_outcome), "step field outcome in 1 steps"),
      (edited(trace, fn(m) { m.remove("schedule") }), "run summary"),
      (
        edited(trace, fn(m) { m.remove("truncated") }),
        "recorded steps after 29",
      ),
      (
        edited(trace, fn(m) { m.remove("check_liveness") }),
        "setting check_liveness (assumed true)",
      ),
    ] {
    let (raw, gap) = case
    guard! parse_dst_recording(raw) is Ok(recording)
    let comparison = recording.compare(recording.replay())
    assert_true(comparison.difference is None)
    assert_true(comparison.unknown.contains(gap))
    assert_false(comparison.is_complete_match())
  }
  // A run that is really longer or shorter is a difference.
  let shorter = { ..trace, steps: trace.steps[:28].to_owned(), }
  guard! saved(trace).compare(shorter).difference is Some(d)
  assert_eq((d.step, d.expected, d.observed), (Some(29), "a step", "no step"))
}

///|
test "saved fault and liveness settings are used for the replay" {
  let trace = record_dst_schedule(
    5UL,
    FaultConfig::clean(),
    check_liveness=false,
    max_quiescence_steps=3,
  )
  let recording = saved(trace)
  let observed = recording.replay()
  assert_eq(observed.faults, FaultConfig::clean())
  assert_false(observed.check_liveness)
  assert_eq(observed.max_quiescence_steps, 3)
  assert_true(recording.compare(observed).is_complete_match())
}

///|
test "bad recordings are refused" {
  let trace = issue_trace()
  let set = fn(key : String, value : Json) {
    edited(trace, fn(m) { m[key] = value })
  }
  for
    raw in [
      "",
      "[]",
      "{}",
      "{\"schema\":\"moonbit-dst-report/1\"}",
      "{\"schema\":\"moonbit-dst-schedule/1\"}",
      set("schedule_seed", Json::string("x")),
      set("mutant", Json::string("other")),
      set("max_quiescence_steps", Json::number(1.0e9)),
      set("faults", Json::object({ "cancel_bps": Json::number(-1.0) })),
      set("steps", Json::string("none")),
    ] {
    assert_true(parse_dst_recording(raw) is Err(_))
  }
}

///|
test "a trace separates cached verdicts from fresh calls" {
  let env = SimEnv::new(1UL, "rev:0", Map([]), "tc", FaultConfig::clean())
  let rec = StepRecorder::new(true, 10)
  let store = @q.InMemoryEvidenceCache::new()
  let cache = rec.watch_cache(store.as_adapter())
  let services = rec.watch_services(env.services)
  let queue = @q.CommitQueue::new_quint_domain(
    services,
    toolchain_digest="tc",
    cache~,
  )
  ignore(queue.step_quint(StepPropose(1, 1, false, true)))
  guard! queue.candidates.get("cand:1") is Some(c)
  c.obligations.push({
    id: "ob:1",
    kind: UnitTest,
    subject_candidate: c.id,
    closure_digest: c.closure_digest,
    target_pkg: "p",
  })
  let key : @q.EvidenceCacheKey = {
    closure_digest: c.closure_digest,
    obligation_id: "ob:1",
    verification_method: "moon-test",
    toolchain_digest: "tc",
  }
  assert_true(queue.validate_candidate("cand:1") is Ok(_))
  assert_true(
    rec.services.iter().any(fn(x) { x.has_prefix("cache miss ob:1") }),
  )
  assert_true(
    rec.services.iter().any(fn(x) { x.has_prefix("fresh test ob:1: Passed") }),
  )
  rec.services.clear()
  assert_true((cache.lookup)(key) is Ok(Some(_)))
  assert_eq(rec.services.length(), 1)
  assert_true(rec.services[0].has_prefix("cache hit ob:1: Passed"))
}
