///|
test "quint trace conformance: 100% step-by-step match on all 33 ITF traces + drift negative control" {
  let root = match @agentic_sim.resolve_repo_root() {
    Ok(r) => r
    Err(e) => abort("resolve_repo_root failed: \{e}")
  }
  let dir = "\{root}/spec/traces"
  let entries = @fs.read_dir(dir) catch {
    err => abort("read_dir failed: \{@debug.to_string(err)}")
  }
  let names : Array[String] = []
  for name in entries {
    if name.has_suffix(".itf.json") {
      names.push(name)
    }
  }
  names.sort()
  let traces : Array[@agentic_sim.ItfTrace] = []
  for name in names {
    let text = @fs.read_file_to_string("\{dir}/\{name}") catch {
      err => abort("read_file failed: \{@debug.to_string(err)}")
    }
    match @agentic_sim.parse_itf(text) {
      Ok(tr) => traces.push(tr)
      Err(e) => abort("parse_itf failed: \{@debug.to_string(e)}")
    }
  }
  // Positive control: 100% conformance across all 34 traces (incl. F01 failed-prefix witness)!
  match @agentic_sim.replay_commit_queue_suite(traces, broken_cancel=false) {
    Ok(summary) => {
      assert_eq(summary.traces_checked, 34)
      assert_true(summary.states_checked >= 200)
    }
    Err(e) => abort("conformance failed: \{@debug.to_string(e)}")
  }
  // Negative control: deliberate cancellation drift MUST fail with StateDiverged!
  match @agentic_sim.replay_commit_queue_suite(traces, broken_cancel=true) {
    Ok(_) => abort("broken_cancel negative control should have failed!")
    Err(TraceFailed(_, StateDiverged(_, "stepCancel", _, _))) => ()
    Err(other) =>
      abort("expected StateDiverged on stepCancel, got: \{@debug.to_string(other)}")
  }
}

///|
test "p1-20/f08 dynamic toolchain digest computed at runtime from toolchain.lock" {
  let root = match @agentic_sim.resolve_repo_root() {
    Ok(r) => r
    Err(e) => abort("resolve_repo_root failed: \{e}")
  }
  let lock_path = "\{root}/toolchain.lock"
  let d1 = match @agentic_sim.compute_toolchain_digest_from_lock(lock_path) {
    Ok(d) => d
    Err(e) => abort("compute_toolchain_digest_from_lock failed: \{e}")
  }
  let d2 = match @agentic_sim.load_default_toolchain_digest() {
    Ok(d) => d
    Err(e) => abort("load_default_toolchain_digest failed: \{e}")
  }
  assert_eq(d1, d2)
  assert_true(d1.has_prefix("tc:sha256:"))
  // "tc:sha256:" (10) + 64 hex chars = 74 chars
  assert_eq(d1.length(), 74)
  // Missing lock file MUST return Err (never silently fall back to a hardcoded digest!)
  match @agentic_sim.compute_toolchain_digest_from_lock("\{root}/no-such-toolchain.lock") {
    Ok(_) => abort("expected Err for missing lock file")
    Err(_) => ()
  }
}

///|
test "p0-11/f01 batch history soundness: failed prefix A never claims pass when A+B lands" {
  let driver = @agentic_sim.CommitQueueDriver::new()
  let q = driver.queue
  assert_true(q.step_quint(StepPropose(1, 1, false, true)) is Ok(_))
  assert_true(q.step_quint(StepPropose(2, 2, false, true)) is Ok(_))
  assert_true(q.step_quint(StepValidate(1)) is Ok(_))
  assert_true(q.step_quint(StepValidate(2)) is Ok(_))
  assert_true(q.step_quint(StepEnqueue(1)) is Ok(_))
  assert_true(q.step_quint(StepEnqueue(2)) is Ok(_))
  assert_true(q.step_quint(StepEvalSpecBatch(1, false)) is Ok(_))
  assert_true(q.step_quint(StepEvalSpecBatch(2, true)) is Ok(_))
  assert_true(q.step_quint(StepPublishBatch(2)) is Ok(_))
  assert_eq(q.check_invariants().length(), 0)
  let snap = @agentic_sim.project_queue_to_snapshot(q)
  assert_eq(snap.head_rev, 1)
  assert_eq(snap.history, [0, 1])
  assert_eq(snap.accepted_commits.length(), 2)
  // Member A (prefix 1 failed): MUST have prefix_spec_outcome == "SpecFail" and whole_program_passed == false!
  assert_eq(snap.accepted_commits[0].cand_id, 1)
  assert_eq(snap.accepted_commits[0].rev, 1)
  assert_eq(snap.accepted_commits[0].prefix_spec_outcome, "SpecFail")
  assert_eq(snap.accepted_commits[0].whole_program_passed, false)
  assert_eq(snap.accepted_commits[0].batch_tip_passed, true)
  // Member B (prefix 2 passed): batch tip passed!
  assert_eq(snap.accepted_commits[1].cand_id, 2)
  assert_eq(snap.accepted_commits[1].rev, 1)
  assert_eq(snap.accepted_commits[1].prefix_spec_outcome, "SpecPass")
  assert_eq(snap.accepted_commits[1].whole_program_passed, true)
  assert_eq(snap.accepted_commits[1].batch_tip_passed, true)
}

///|
test "m4 dst campaign smoke (500 schedules) + exact seed reproducibility" {
  let faults = @agentic_sim.FaultConfig::adversarial()
  let (repro, sum) = @agentic_sim.verify_dst_reproducibility(
    0x20261128UL,
    500,
    faults,
  )
  assert_true(repro)
  assert_eq(sum.schedules_run, 500)
  assert_eq(sum.invariant_violations, 0)
  assert_true(sum.total_commits_landed > 0L)
  assert_true(sum.total_stale_attacks_rejected > 0L)
  assert_true(sum.total_worker_crashes > 0L)
  assert_true(sum.total_test_timeouts > 0L)
  assert_true(sum.total_reorders > 0L)
}

///|
test "m7 fleet load simulation smoke (10 agents independent & overlapping)" {
  let ind = @agentic_sim.run_fleet_scenario(10, false, 0x1001UL)
  let ovl = @agentic_sim.run_fleet_scenario(10, true, 0x1002UL)
  assert_eq(ind.invariant_violations, 0)
  assert_eq(ovl.invariant_violations, 0)
  assert_true(ind.commits_landed > 0)
  assert_true(ovl.commits_landed > 0)
  assert_true(ind.cache_hit_rate > 0.0)
  assert_true(ind.throughput_commits_per_hr > 0.0)
}
