///|
test "T13 agentic CLI: pipeline-check and pipeline-run execute live tree check and Q13 fixtures" {
  let (rc_run, out_run) = dispatch_cli([
    "--repo", "..", "--read-only", "pipeline-run", "--target", "all",
  ])
  assert_eq(rc_run, 0)
  assert_true(out_run.contains("\"result\": \"passed\""))
  assert_true(out_run.contains("\"q13-44\""))
  assert_true(out_run.contains("\"resolved_tree\""))

  let (rc_chk, out_chk) = dispatch_cli([
    "--repo", "..", "--read-only", "pipeline-check", "--target", "q13-47",
  ])
  assert_eq(rc_chk, 0)
  assert_true(out_chk.contains("\"q13-47\""))

  // Negative control: unknown fixture target fails cleanly
  let (rc_bad, _) = dispatch_cli([
    "--repo", "..", "--read-only", "pipeline-run", "--target", "no-such-q13",
  ])
  assert_eq(rc_bad, 1)
}
