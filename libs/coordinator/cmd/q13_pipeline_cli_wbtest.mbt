///|
/// Native CLI tests for `coordinator pipeline-check` and `coordinator pipeline-run`
/// (`Q13-01`..`Q13-48`, Errata E2 & E3).
test "T13 CLI: pipeline-check and pipeline-run execute fixtures, verify decoded ReceiptV2 bytes, and reject zero OIDs" {
  // 1. pipeline-run --fixture all executes all 9 named Q13 fixtures with live git tree resolution
  let (rc_all, out_all) = dispatch_cli([
    "coordinator", "pipeline-run", "--fixture", "all",
  ])
  assert_eq(rc_all, 0)
  assert_true(out_all.contains("\"ok\":true"))
  assert_true(out_all.contains("\"q13-09\""))
  assert_true(out_all.contains("\"q13-29\""))
  assert_true(out_all.contains("\"q13-30\""))
  assert_true(out_all.contains("\"q13-31\""))
  assert_true(out_all.contains("\"q13-40\""))
  assert_true(out_all.contains("\"q13-44\""))
  assert_true(out_all.contains("\"q13-46\""))
  assert_true(out_all.contains("\"q13-47\""))
  assert_true(out_all.contains("\"q13-48\""))

  // 2. pipeline-check --fixture q13-44 succeeds and reports resolved non-zero tree
  let (rc_44, out_44) = dispatch_cli([
    "coordinator", "pipeline-check", "--fixture", "q13-44",
  ])
  assert_eq(rc_44, 0)
  assert_true(out_44.contains("\"resolved_tree\":"))

  // 3. pipeline-check --receipt-json verifies real decoded ReceiptV2 stop-trigger JSON
  let tree = "4444444444444444444444444444444444444444"
  let sb = StringBuilder()
  for _ in 0..<64 {
    sb.write_char('a')
  }
  let hex64 = sb.to_string()
  let eval_ok = @coord.resolve_pipeline_stop_triggers(
    @coord.Stage4b, false, false, false, true, true,
  )
  let valid_rcpt = @coord.create_stage_stop_receipt(
    eval=eval_ok,
    tree~,
    dirty_count=0,
    toolchain_digest="tc:sha256:" + hex64,
    checker_digest="sha256:" + hex64,
    issuer={ id: "mc", role: @ev.MasterCoordinator },
    limits={ timeout_s: 300, memory_mb: Some(4096), cpu_cores: Some(2) },
    provenance={
      started_at: "2026-12-19T13:00:00Z",
      finished_at: "2026-12-19T13:00:01Z",
      exit_code: 0,
      tool: "coordinator",
      command: ["coordinator", "pipeline-run"],
      host: "tyr",
    },
  ).unwrap()
  let (rc_rcpt_ok, out_rcpt_ok) = dispatch_cli([
    "coordinator",
    "pipeline-check",
    "--receipt-json",
    valid_rcpt.to_canonical_json(),
  ])
  assert_eq(rc_rcpt_ok, 0)
  assert_true(out_rcpt_ok.contains("\"applied_stop_reason\":\"budget\""))

  // 4. Negative control: tampered / zero-OID ReceiptV2 JSON rejected (`rc=1`)
  let bad_zero_json = valid_rcpt
    .to_canonical_json()
    .replace(
      old=tree,
      new="0000000000000000000000000000000000000000",
    )
  let (rc_rcpt_bad, out_rcpt_bad) = dispatch_cli([
    "coordinator", "pipeline-check", "--receipt-json", bad_zero_json,
  ])
  assert_eq(rc_rcpt_bad, 1)
  assert_true(out_rcpt_bad.contains("\"ok\":false"))

  // 5. Negative control: unknown fixture returns usage error (`rc=2`)
  let (rc_unk, _) = dispatch_cli([
    "coordinator", "pipeline-run", "--fixture", "nonexistent-fixture",
  ])
  assert_eq(rc_unk, 2)
}
