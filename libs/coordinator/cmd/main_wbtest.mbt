///|
priv struct FixedCliClock {
  now_s : Int64
}

///|
impl @coord.ClockSource for FixedCliClock with now_epoch_s(self) {
  Ok(self.now_s)
}

///|
priv struct FixedCliTreeResolver {
  head_tree : String
}

///|
impl @coord.RepoTreeResolver for FixedCliTreeResolver with resolve_head_tree(
  self,
  _repo_root,
) {
  Ok(self.head_tree)
}

///|
impl @coord.RepoTreeResolver for FixedCliTreeResolver with resolve_rev_tree(
  self,
  _repo_root,
  _rev,
) {
  Ok(self.head_tree)
}

///|
fn make_cli_tick0_bundle(
  run_id : String,
  warden_id : String,
  observed_at_s : Int64,
  timestamp_utc : String,
  tree : String,
  git_head? : String = "1c79bee2",
  git_tree? : String? = None,
  dirty_count? : Int32 = 0,
) -> (String, String, String) {
  let git_tree_part = match git_tree {
    Some(gt) => ",\"git_tree\":\"" + gt + "\""
    None => ""
  }
  let report_raw = "{\"schema\":\"selune.warden.tick.v1\",\"timestamp_utc\":\"" +
    timestamp_utc +
    "\",\"tick_number\":423,\"repo_root\":\"/home/charl/code/selune-sf-v1\",\"host\":{\"stop_flag_present\":false,\"git_head\":\"" +
    git_head +
    "\"" +
    git_tree_part +
    ",\"dirty_count\":" +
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
  let (rc_init_lint, out_init_lint) = dispatch_cli([
    "selune", "lint", "--json", out_init,
  ])
  assert_eq(rc_init_lint, 1)
  assert_true(out_init_lint.contains("\"live_arming_verified\":false"))

  // Live host-clock status, backfill, and audit succeed on a fresh real-time plan without caller --now
  let host_now = @coord.host_unix_epoch_s().unwrap()
  let live_tree = @coord.resolve_repo_tree_oid(".").unwrap()
  let live_head = @coord.resolve_repo_head_oid(".").unwrap()
  let live_ts_utc = @coord.format_utc_iso8601_s(host_now - 15L).unwrap()
  let (live_rcpt, live_rcpt_sha, live_rep) = make_cli_tick0_bundle(
    "cli-01",
    "warden",
    host_now - 15L,
    live_ts_utc,
    live_tree,
    git_head=live_head,
    git_tree=Some(live_tree),
  )
  let base_gp = @coord.sample_gameplan("cli-01")
  let live_gp : @coord.Gameplan = {
    ..base_gp,
    tick0_receipt_sha256: live_rcpt_sha,
    last_heartbeat_s: host_now - 10L,
    cells: base_gp.cells.map(fn(c) { { ..c, last_progress_s: host_now - 10L } }),
  }
  let live_plan = live_gp.to_json()

  // Live-arming lint with fresh bundle matching independently resolved current repo HEAD^{tree} succeeds!
  let (rc_live_lint, out_live_lint) = dispatch_cli([
    "selune", "lint", "--json", live_plan, "--tick0-receipt", live_rcpt,
    "--tick0-report", live_rep,
  ])
  assert_eq(rc_live_lint, 0)
  assert_true(out_live_lint.contains("\"ok\":true"))
  assert_true(out_live_lint.contains("\"mode\":\"live-arming\""))
  assert_true(out_live_lint.contains("\"live_arming_verified\":true"))
  assert_true(out_live_lint.contains("\"resolved_tree\":\"" + live_tree + "\""))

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
test "CLI W1-11 r3 three lint modes: live-arming requires bundle & independent repo tree, historical-fixture, plan-only" {
  let live_tree = @coord.resolve_repo_tree_oid(".").unwrap()
  let live_head = @coord.resolve_repo_head_oid(".").unwrap()
  let host_now = @coord.host_unix_epoch_s().unwrap()
  let live_ts_utc = @coord.format_utc_iso8601_s(host_now - 15L).unwrap()

  // 1. Armed plan (warden_armed_tick0=true) with missing --tick0-receipt or --tick0-report on live lint -> REJECTED!
  let armed_plan = @coord.sample_gameplan("r3-armed").to_json()
  let (rc_no_bundle, out_no_bundle) = dispatch_cli([
    "selune", "lint", "--json", armed_plan,
  ])
  assert_eq(rc_no_bundle, 1)
  assert_true(out_no_bundle.contains("\"ok\":false"))
  assert_true(out_no_bundle.contains("\"mode\":\"live-arming\""))
  assert_true(out_no_bundle.contains("\"live_arming_verified\":false"))
  assert_true(out_no_bundle.contains("WD-TICK0-ARMING"))

  // Missing --tick0-report alone on armed plan -> ALSO REJECTED!
  let (dummy_rcpt, _, _) = make_cli_tick0_bundle(
    "r3-armed", "warden", host_now - 15L, live_ts_utc, live_tree,
  )
  let (rc_half_bundle, out_half_bundle) = dispatch_cli([
    "selune", "lint", "--json", armed_plan, "--tick0-receipt", dummy_rcpt,
  ])
  assert_eq(rc_half_bundle, 1)
  assert_true(out_half_bundle.contains("\"mode\":\"live-arming\""))
  assert_true(out_half_bundle.contains("\"live_arming_verified\":false"))

  // 2. Historical bundle (tree 64dbd9ff... from coordinator/silverfire-v1/tick0-receipt.json)
  //    evaluated by default live lint WITHOUT --expected-tree/--historical-tree -> REJECTED against live repo tree!
  let hist_tree = "64dbd9ffa4565d5a17761f17d073d3bcc5b3b581"
  assert_not_eq(live_tree, hist_tree)
  let (hist_rcpt, hist_sha, hist_rep) = make_cli_tick0_bundle(
    "sf-v1-SF-20", "warden", 1_797_652_198L, "2026-12-19T03:49:58Z", hist_tree,
  )
  let base_hist = @coord.sample_gameplan("sf-v1-SF-20")
  let hist_gp : @coord.Gameplan = {
    ..base_hist,
    tick0_receipt_sha256: hist_sha,
    last_heartbeat_s: 1_797_653_413L,
    cells: base_hist.cells.map(fn(c) { { ..c, last_progress_s: 1_797_653_413L } }),
  }
  let hist_plan = hist_gp.to_json()
  let (rc_hist_on_live, out_hist_on_live) = dispatch_cli([
    "selune", "lint", "--json", hist_plan, "--tick0-receipt", hist_rcpt,
    "--tick0-report", hist_rep,
  ])
  assert_eq(rc_hist_on_live, 1)
  assert_true(out_hist_on_live.contains("\"ok\":false"))
  assert_true(out_hist_on_live.contains("\"mode\":\"live-arming\""))
  assert_true(out_hist_on_live.contains("\"live_arming_verified\":false"))
  assert_true(
    out_hist_on_live.contains("\"resolved_tree\":\"" + live_tree + "\""),
  )

  // Live lint rejects --expected-tree outright (cannot bypass independent repo tree!)
  assert_eq(
    dispatch_cli([
      "selune", "lint", "--json", hist_plan, "--tick0-receipt", hist_rcpt,
      "--tick0-report", hist_rep, "--expected-tree", hist_tree,
    ]).0,
    2,
  )

  // Live lint against nonexistent --repo-root fails closed!
  let (rc_bad_root, out_bad_root) = dispatch_cli([
    "selune", "lint", "--json", hist_plan, "--tick0-receipt", hist_rcpt,
    "--tick0-report", hist_rep, "--repo-root", "/nonexistent-selune-w1-11-r3",
  ])
  assert_eq(rc_bad_root, 1)
  assert_true(out_bad_root.contains("\"live_arming_verified\":false"))

  // 3. Fresh bundle matching independently resolved live repo tree & HEAD -> ACCEPTED ("mode":"live-arming")!
  let (fresh_rcpt, fresh_sha, fresh_rep) = make_cli_tick0_bundle(
    "r3-live",
    "warden",
    host_now - 15L,
    live_ts_utc,
    live_tree,
    git_head=live_head,
    git_tree=Some(live_tree),
  )
  let base_live = @coord.sample_gameplan("r3-live")
  let fresh_gp : @coord.Gameplan = {
    ..base_live,
    tick0_receipt_sha256: fresh_sha,
    last_heartbeat_s: host_now - 5L,
    cells: base_live.cells.map(fn(c) { { ..c, last_progress_s: host_now - 5L } }),
  }
  let (rc_fresh, out_fresh) = dispatch_cli([
    "selune", "lint", "--json", fresh_gp.to_json(), "--tick0-receipt",
    fresh_rcpt, "--tick0-report", fresh_rep, "--repo-root", ".",
  ])
  assert_eq(rc_fresh, 0)
  assert_true(out_fresh.contains("\"ok\":true"))
  assert_true(out_fresh.contains("\"mode\":\"live-arming\""))
  assert_true(out_fresh.contains("\"live_arming_verified\":true"))

  // 4. Historical fixture mode (--historical-tree 64dbd9ff...) -> ACCEPTED with explicit non-live mode!
  let (rc_hist_mode, out_hist_mode) = dispatch_cli([
    "selune", "lint", "--historical-tree", hist_tree, "--json", hist_plan,
    "--tick0-receipt", hist_rcpt, "--tick0-report", hist_rep,
  ])
  assert_eq(rc_hist_mode, 0)
  assert_true(out_hist_mode.contains("\"ok\":true"))
  assert_true(out_hist_mode.contains("\"mode\":\"historical-fixture\""))
  assert_true(out_hist_mode.contains("\"live_arming_verified\":false"))
  assert_true(out_hist_mode.contains("\"resolved_tree\":\"" + hist_tree + "\""))

  // Historical fixture mode rejects wrong tree, tampered report, dirty_count > 0, and missing bundle
  assert_eq(
    dispatch_cli([
      "selune", "lint", "--historical-tree",
      "1111111111111111111111111111111111111111", "--json", hist_plan,
      "--tick0-receipt", hist_rcpt, "--tick0-report", hist_rep,
    ]).0,
    1,
  )
  let tampered_hist_rep = hist_rep.replace(old="1c79bee2", new="deadbeef")
  assert_eq(
    dispatch_cli([
      "selune", "lint", "--historical-tree", hist_tree, "--json", hist_plan,
      "--tick0-receipt", hist_rcpt, "--tick0-report", tampered_hist_rep,
    ]).0,
    1,
  )
  let (dirty_rcpt, dirty_sha, dirty_rep) = make_cli_tick0_bundle(
    "sf-v1-SF-20",
    "warden",
    1_797_652_198L,
    "2026-12-19T03:49:58Z",
    hist_tree,
    dirty_count=2,
  )
  let dirty_plan = { ..hist_gp, tick0_receipt_sha256: dirty_sha }.to_json()
  assert_eq(
    dispatch_cli([
      "selune", "lint", "--historical-tree", hist_tree, "--json", dirty_plan,
      "--tick0-receipt", dirty_rcpt, "--tick0-report", dirty_rep,
    ]).0,
    1,
  )
  assert_eq(
    dispatch_cli([
      "selune", "lint", "--historical-tree", hist_tree, "--json", hist_plan,
    ]).0,
    2,
  )

  // 5. Plan-only structural mode (--plan-only) -> ACCEPTED with explicit non-live mode!
  let (rc_plan_only, out_plan_only) = dispatch_cli([
    "selune", "lint", "--plan-only", "--json", armed_plan,
  ])
  assert_eq(rc_plan_only, 0)
  assert_true(out_plan_only.contains("\"ok\":true"))
  assert_true(out_plan_only.contains("\"mode\":\"plan-only\""))
  assert_true(out_plan_only.contains("\"live_arming_verified\":false"))
  // Plan-only rejects mixing with --tick0-receipt or --historical-tree
  assert_eq(
    dispatch_cli([
      "selune", "lint", "--plan-only", "--json", armed_plan, "--tick0-receipt",
      hist_rcpt,
    ]).0,
    2,
  )
  assert_eq(
    dispatch_cli([
      "selune", "lint", "--plan-only", "--historical-tree", hist_tree, "--json",
      armed_plan,
    ]).0,
    2,
  )
}

///|
test "CLI W1-11 Int64 post-2038 epochs and caller time-manipulation rejection" {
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

  // 1. Historical-fixture lint accepts post-2038 Int64 epoch with --snapshot-now
  let (rc_hist_2039, out_hist_2039) = dispatch_cli([
    "selune", "lint", "--historical-tree", tree, "--json", plan_2039,
    "--tick0-receipt", rcpt_2039, "--tick0-report", rep_2039, "--snapshot-now",
    "2200000100",
  ])
  assert_eq(rc_hist_2039, 0)
  assert_true(out_hist_2039.contains("\"mode\":\"historical-fixture\""))
  assert_true(out_hist_2039.contains("\"live_arming_verified\":false"))

  // 2. Post-2038 Int64 epoch (2200000080 > Int32.max 2147483647) accepted in explicit offline snapshot audit
  let (rc_audit_2039, out_audit_2039) = dispatch_cli([
    "selune", "audit", "--json", plan_2039, "--snapshot-now", "2200000080",
  ])
  assert_eq(rc_audit_2039, 0)
  assert_true(out_audit_2039.contains("\"ok\":true"))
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
  // Int64 lint rejects ISO string time fields in plan
  let bad_time_plan = plan_2039.replace(
    old="\"last_heartbeat_s\":2200000050",
    new="\"last_heartbeat_s\":\"2039-09-18T23:06:40Z\"",
  )
  assert_eq(
    dispatch_cli(["selune", "lint", "--plan-only", "--json", bad_time_plan]).0,
    1,
  )

  // 3. Caller time-manipulation (--now everywhere, --snapshot-now on live lint/status/backfill) REJECTED (Q08-27)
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
      "selune", "lint", "--json", plan_2039, "--tick0-receipt", rcpt_2039,
      "--tick0-report", rep_2039, "--snapshot-now", "2200000100",
    ]).0,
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

  // 4. Package-private providers exercise live lint, backfill, & hang cutoff at post-2038 Int64 epochs
  let clk_ok : FixedCliClock = { now_s: 2_200_000_100L }
  let res_ok : FixedCliTreeResolver = { head_tree: tree }
  let (rc_live_2039, out_live_2039) = dispatch_cli_with_providers(
    [
      "selune", "lint", "--json", plan_2039, "--tick0-receipt", rcpt_2039,
      "--tick0-report", rep_2039,
    ],
    clk_ok,
    res_ok,
  )
  assert_eq(rc_live_2039, 0)
  assert_true(out_live_2039.contains("\"live_arming_verified\":true"))
  let (rc_bf_2039, out_bf_2039) = dispatch_cli_with_providers(
    ["selune", "backfill", "--json", plan_2039],
    clk_ok,
    res_ok,
  )
  assert_eq(rc_bf_2039, 0)
  assert_true(out_bf_2039.contains("\"dispatched_count\":2"))
  let clk_hung : FixedCliClock = { now_s: 2_200_001_900L }
  assert_eq(
    dispatch_cli_with_providers(
      ["selune", "backfill", "--json", plan_2039],
      clk_hung,
      res_ok,
    ).0,
    1,
  )

  // 5. Usage errors rejected
  assert_eq(dispatch_cli(["selune", "lint"]).0, 2)
  assert_eq(dispatch_cli(["selune", "audit", "--json", "{bad"]).0, 2)
  assert_eq(dispatch_cli(["selune", "lint", "--jsoon", "bad"]).0, 2)
}
