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
    if name.has_suffix(".itf.json") &&
      (name.has_prefix("trace_") || name.has_prefix("witness_")) {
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

///|
test "g21 dst state-coverage counters and bounded quiescence liveness" {
  let faults = @agentic_sim.FaultConfig::adversarial()
  let sum = @agentic_sim.run_dst_campaign(0x20261128UL, 500, faults)
  assert_eq(sum.invariant_violations, 0)
  assert_eq(sum.liveness_violations, 0)
  assert_eq(sum.liveness_checks, 500L)
  assert_true(sum.total_quiescence_steps > 0L)
  assert_true(sum.max_quiescence_steps_used > 0)
  let cov = sum.coverage
  assert_true(cov.status_proposed > 0L)
  assert_true(cov.status_validated > 0L)
  assert_true(cov.status_queued > 0L)
  assert_true(cov.status_committed > 0L)
  assert_true(cov.status_failed > 0L)
  assert_true(cov.status_cancelled > 0L)
  assert_true(cov.batch_depth_1 > 0L)
  assert_true(cov.batch_depth_2 > 0L)
  assert_true(cov.batch_depth_3_plus > 0L)
  assert_true(cov.max_batch_depth >= 3)
  assert_true(cov.bisections > 0L)
  assert_true(cov.replays > 0L)
  assert_true(cov.cancels > 0L)
  assert_true(cov.reverts > 0L)
  assert_true(cov.lease_conflicts > 0L)

  // Negative control for bounded liveness: zero quiescence budget MUST flag
  // candidates left non-terminal after the arrival window stops!
  let starved = @agentic_sim.run_dst_campaign(
    0x20261128UL,
    200,
    faults,
    check_liveness=true,
    max_quiescence_steps=0,
  )
  assert_true(starved.liveness_violations > 0)
  assert_true(starved.first_violation_detail.contains("liveness violation"))
}

///|
test "g22 dst planted-bug negative controls caught by check_invariants" {
  let faults = @agentic_sim.FaultConfig::adversarial()
  // Mutant 1: cancelled candidate allowed to publish -> Invariant 5
  let mut1 = @agentic_sim.run_dst_campaign(
    0x20261128UL,
    500,
    faults,
    mutant=@agentic_sim.DstMutant::AllowCancelledPublish,
  )
  assert_true(mut1.invariant_violations > 0)
  assert_true(mut1.first_violation_detail.contains("inv_cancelled_never_publishes"))

  // Mutant 2: stale read-set accepted without replay -> Invariant 2
  let mut2 = @agentic_sim.run_dst_campaign(
    0x20261128UL,
    500,
    faults,
    mutant=@agentic_sim.DstMutant::AcceptStaleReadSet,
  )
  assert_true(mut2.invariant_violations > 0)
  assert_true(mut2.first_violation_detail.contains("inv_read_set_matched_at_commit"))
}

///|
test "g23 single reported schedule_seed replays identically without re-mixing" {
  let faults = @agentic_sim.FaultConfig::adversarial()
  // 1. Clean exact single-seed replay from campaign index 17
  let exact_seed = @agentic_sim.dst_schedule_seed_at(0x20261128UL, 17)
  let r1 = @agentic_sim.run_one_dst_schedule(exact_seed, faults)
  let r2 = @agentic_sim.run_one_dst_schedule(exact_seed, faults)
  assert_eq(r1, r2)
  assert_eq(r1.schedule_seed, exact_seed)
  assert_eq(r1.invariant_violations, 0)
  assert_eq(r1.liveness_violations, 0)
  // Proving NO re-mixing: passing `exact_seed` as base_seed to campaign mixes it again!
  let remixed_seed = @agentic_sim.dst_schedule_seed_at(exact_seed, 0)
  assert_true(remixed_seed != exact_seed)

  // 2. Failing mutant seed reported by campaign replays identically on run_one_dst_schedule
  let mut_sum = @agentic_sim.run_dst_campaign(
    0x20261128UL,
    500,
    faults,
    mutant=@agentic_sim.DstMutant::AllowCancelledPublish,
  )
  assert_true(mut_sum.invariant_violations > 0)
  let fail_seed = mut_sum.first_violation_seed
  let rep1 = @agentic_sim.run_one_dst_schedule(
    fail_seed,
    faults,
    mutant=@agentic_sim.DstMutant::AllowCancelledPublish,
  )
  let rep2 = @agentic_sim.run_one_dst_schedule(
    fail_seed,
    faults,
    mutant=@agentic_sim.DstMutant::AllowCancelledPublish,
  )
  assert_eq(rep1, rep2)
  assert_true(rep1.invariant_violations > 0)
  assert_eq(rep1.first_violation_detail, mut_sum.first_violation_detail)

  // Also verify mutant 2 (AcceptStaleReadSet) failing seed replays identically
  let mut2_sum = @agentic_sim.run_dst_campaign(
    0x20261128UL,
    500,
    faults,
    mutant=@agentic_sim.DstMutant::AcceptStaleReadSet,
  )
  assert_true(mut2_sum.invariant_violations > 0)
  let rep_stale = @agentic_sim.run_one_dst_schedule(
    mut2_sum.first_violation_seed,
    faults,
    mutant=@agentic_sim.DstMutant::AcceptStaleReadSet,
  )
  assert_true(rep_stale.invariant_violations > 0)
  assert_eq(rep_stale.first_violation_detail, mut2_sum.first_violation_detail)
}
