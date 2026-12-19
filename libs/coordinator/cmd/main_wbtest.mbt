///|
priv struct FixedCliClock {
  now_s : Int64
}

///|
impl @coord.ClockSource for FixedCliClock with now_epoch_s(self) {
  Ok(self.now_s)
}

///|
fn make_cli_tick0_bundle(
  run_id : String,
  warden_id : String,
  observed_at_s : Int64,
  timestamp_utc : String,
  tree : String,
  dirty_count? : Int32 = 0,
) -> (String, String, String) {
  let report_raw = "{\"schema\":\"selune.warden.tick.v1\",\"timestamp_utc\":\"" +
    timestamp_utc +
    "\",\"tick_number\":423,\"repo_root\":\"/home/charl/code/selune-sf-v1\",\"host\":{\"stop_flag_present\":false,\"git_head\":\"1c79bee2\",\"dirty_count\":" +
    dirty_count.to_string() +
    "},\"scope\":\"all\",\"counts\":{\"critical\":0,\"high\":0,\"medium\":0,\"improvement\":0,\"total\":0},\"gate_pass\":true,\"findings\":[]}"
  let report_sha = @coord.q08_sha256_utf8_hex(report_raw)
  let rcpt_raw = "{\"schema\":\"selune-coordinator-tick0/2\",\"ok\":true,\"run_id\":\"" +
    run_id +
    "\",\"warden_id\":\"" +
    warden_id +
    "\",\"observed_at_s\":" +
    observed_at_s.to_string() +
    ",\"warden_tick\":{\"path\":\"warden/tick0.json\",\"sha256\":\"" +
    report_sha +
    "\",\"gate_pass\":true,\"critical\":0,\"high\":0,\"scope\":\"all\",\"tree\":\"" +
    tree +
    "\"}}"
  (rcpt_raw, @coord.q08_sha256_utf8_hex(rcpt_raw), report_raw)
}

///|
test "CLI init emits an unarmed draft and live subcommands use coordinator authoritative clock" {
  let (rc_init, out_init) = dispatch_cli([
    "selune", "init", "--run-id", "cli-01",
  ])
  assert_eq(rc_init, 0)
  assert_true(out_init.contains("\"warden_armed_tick0\":false"))
  assert_true(out_init.contains("\"run_id\":\"cli-01\""))
  assert_eq(dispatch_cli(["selune", "lint", "--json", out_init]).0, 1)

  // Live host-clock status, backfill, and audit succeed on a fresh real-time plan without caller --now
  let host_now = @coord.host_unix_epoch_s().unwrap()
  let base_gp = @coord.sample_gameplan("cli-01")
  let live_gp : @coord.Gameplan = {
    ..base_gp,
    last_heartbeat_s: host_now - 10L,
    cells: base_gp.cells.map(fn(c) { { ..c, last_progress_s: host_now - 10L } }),
  }
  let live_plan = live_gp.to_json()
  assert_eq(dispatch_cli(["selune", "lint", "--json", live_plan]).0, 0)
  let (rc_status, out_status) = dispatch_cli([
    "selune", "status", "--json", live_plan,
  ])
  assert_eq(rc_status, 0)
  assert_true(out_status.contains("\"idle_workers\":2"))
  let (rc_bf, out_bf) = dispatch_cli([
    "selune", "backfill", "--json", live_plan,
  ])
  assert_eq(rc_bf, 0)
  assert_true(out_bf.contains("\"dispatched_count\":2"))
  assert_true(out_bf.contains("\"task_id\":\"T3-DEFECT-FIX\""))
  assert_eq(dispatch_cli(["selune", "audit", "--json", live_plan]).0, 0)
}

///|
test "CLI W1-11 native nested tick0/2 lint, Int64 post-2038 epochs, and caller time-manipulation rejection" {
  let tree = "64dbd9ffa4565d5a17761f17d073d3bcc5b3b581"
  let (rcpt_2039, sha_2039, rep_2039) = make_cli_tick0_bundle(
    "cli-2039", "warden", 2_200_000_000L, "2039-09-18T23:06:40Z", tree,
  )
  let base_gp = @coord.sample_gameplan("cli-2039")
  let gp_2039 : @coord.Gameplan = {
    ..base_gp,
    tick0_receipt_sha256: sha_2039,
    last_heartbeat_s: 2_200_000_050L,
    cells: base_gp.cells.map(fn(c) { { ..c, last_progress_s: 2_200_000_050L } }),
  }
  let plan_2039 = gp_2039.to_json()

  // 1. Genuine nested selune-coordinator-tick0/2 receipt + tick report passes native lint
  let (rc_lint_ok, out_lint_ok) = dispatch_cli([
    "selune", "lint", "--json", plan_2039, "--tick0-receipt", rcpt_2039,
    "--tick0-report", rep_2039, "--expected-tree", tree, "--snapshot-now",
    "2200000100",
  ])
  assert_eq(rc_lint_ok, 0)
  assert_true(out_lint_ok.contains("\"ok\":true"))

  // 2. Wrong tree rejected by native lint
  let (rc_bad_tree, _) = dispatch_cli([
    "selune", "lint", "--json", plan_2039, "--tick0-receipt", rcpt_2039,
    "--tick0-report", rep_2039, "--expected-tree",
    "1111111111111111111111111111111111111111", "--snapshot-now", "2200000100",
  ])
  assert_eq(rc_bad_tree, 1)

  // 3. Altered tick report bytes rejected by native lint
  let tampered_rep = rep_2039.replace(old="1c79bee2", new="deadbeef")
  let (rc_bad_rep, _) = dispatch_cli([
    "selune", "lint", "--json", plan_2039, "--tick0-receipt", rcpt_2039,
    "--tick0-report", tampered_rep, "--expected-tree", tree, "--snapshot-now",
    "2200000100",
  ])
  assert_eq(rc_bad_rep, 1)

  // 4. Dirty checkout in tick report rejected even when sha256 matches
  let (dirty_rcpt, dirty_sha, dirty_rep) = make_cli_tick0_bundle(
    "cli-2039",
    "warden",
    2_200_000_000L,
    "2039-09-18T23:06:40Z",
    tree,
    dirty_count=2,
  )
  let dirty_plan = { ..gp_2039, tick0_receipt_sha256: dirty_sha }.to_json()
  assert_eq(
    dispatch_cli([
      "selune", "lint", "--json", dirty_plan, "--tick0-receipt", dirty_rcpt,
      "--tick0-report", dirty_rep, "--expected-tree", tree, "--snapshot-now",
      "2200000100",
    ]).0,
    1,
  )

  // 5. Missing paired --tick0-report rejected (exit 2)
  assert_eq(
    dispatch_cli([
      "selune", "lint", "--json", plan_2039, "--tick0-receipt", rcpt_2039,
    ]).0,
    2,
  )

  // 6. Post-2038 Int64 epoch (2200000050 > Int32.max 2147483647) accepted in explicit offline snapshot audit
  let (rc_audit_2039, out_audit_2039) = dispatch_cli([
    "selune", "audit", "--json", plan_2039, "--snapshot-now", "2200000080",
  ])
  assert_eq(rc_audit_2039, 0)
  assert_true(out_audit_2039.contains("\"ok\":true"))
  // Explicit offline snapshot audit rejects invalid non-Int64 timestamps (overflow / string / negative)
  assert_eq(
    dispatch_cli([
      "selune", "audit", "--json", plan_2039, "--snapshot-now",
      "9223372036854775808",
    ]).0,
    2,
  )
  assert_eq(
    dispatch_cli([
      "selune", "audit", "--json", plan_2039, "--snapshot-now", "-1",
    ]).0,
    2,
  )
  // Int64 lint rejects float/ISO string time fields in plan
  let bad_time_plan = plan_2039.replace(
    old="\"last_heartbeat_s\":2200000050",
    new="\"last_heartbeat_s\":\"2039-09-18T23:06:40Z\"",
  )
  assert_eq(dispatch_cli(["selune", "lint", "--json", bad_time_plan]).0, 1)

  // 7. Caller time-manipulation (--now everywhere, --snapshot-now on live status/backfill) REJECTED (Q08-27)
  let stale_plan = @coord.sample_gameplan("stale-01").to_json()
  assert_eq(
    dispatch_cli(["selune", "backfill", "--json", stale_plan, "--now", "1050"]).0,
    2,
  )
  assert_eq(
    dispatch_cli(["selune", "status", "--json", stale_plan, "--now", "1050"]).0,
    2,
  )
  assert_eq(
    dispatch_cli(["selune", "audit", "--json", stale_plan, "--now", "1050"]).0,
    2,
  )
  assert_eq(
    dispatch_cli([
      "selune", "backfill", "--json", stale_plan, "--snapshot-now", "1050",
    ]).0,
    2,
  )
  assert_eq(
    dispatch_cli([
      "selune", "status", "--json", stale_plan, "--snapshot-now", "1050",
    ]).0,
    2,
  )
  // Live backfill on a stale plan (year 1970 heartbeat=1000) is REFUSED using coordinator's live clock!
  assert_eq(dispatch_cli(["selune", "backfill", "--json", stale_plan]).0, 1)

  // 8. Package-private test clock exercises live backfill & hang cutoff at post-2038 Int64 epochs
  let clk_ok : FixedCliClock = { now_s: 2_200_000_100L }
  let (rc_bf_2039, out_bf_2039) = dispatch_cli_with_clock(
    ["selune", "backfill", "--json", plan_2039],
    clk_ok,
  )
  assert_eq(rc_bf_2039, 0)
  assert_true(out_bf_2039.contains("\"dispatched_count\":2"))
  let clk_hung : FixedCliClock = { now_s: 2_200_001_900L }
  assert_eq(
    dispatch_cli_with_clock(["selune", "backfill", "--json", plan_2039], clk_hung).0,
    1,
  )

  // 9. Usage errors rejected
  assert_eq(dispatch_cli(["selune", "lint"]).0, 2)
  assert_eq(dispatch_cli(["selune", "audit", "--json", "{bad"]).0, 2)
  assert_eq(dispatch_cli(["selune", "lint", "--jsoon", "bad"]).0, 2)
}
