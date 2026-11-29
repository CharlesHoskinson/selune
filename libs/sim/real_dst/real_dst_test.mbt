///|
/// Gap G20 integration test: runs sample-seed DST schedules against REAL Git
/// repositories, detached locked worktrees, `git merge-tree`, atomic CAS
/// `git update-ref`, and real `moon test` / `moon check`, verifying invariants,
/// bounded liveness, stale CAS refusal, zero leaked worktrees, and full cleanup.

///|
test "g20 real git + moon sample-seed DST campaign (2 seeds, isolated cleanup)" {
  let procs = @hp.real_process_service()
  let (moon_bin, work_dir) = @sim.detect_real_dst_env(procs)
  let summary = @sim.run_real_git_dst_campaign(
    0x20261129UL,
    2,
    procs,
    work_dir,
    moon_bin,
  )
  assert_eq(summary.schedules_run, 2)
  assert_eq(
    summary.invariant_violations,
    0,
    msg="real-git DST invariant violation: \{summary.first_error_detail}",
  )
  assert_eq(
    summary.liveness_violations,
    0,
    msg="real-git DST liveness violation: \{summary.first_error_detail}",
  )
  assert_eq(summary.total_worktrees_leaked, 0)
  assert_true(summary.total_commits_landed > 0)
  assert_true(summary.git_heads_advanced > 0)
  assert_true(summary.stale_cas_refusals_verified > 0)
  assert_true(summary.total_stale_attacks_rejected >= 2)
  assert_true(summary.coverage.status_proposed > 0L)
  assert_true(summary.coverage.status_committed > 0L)
  assert_eq(summary.first_error_detail, "")
  ignore(@debug.to_string(summary))
}
