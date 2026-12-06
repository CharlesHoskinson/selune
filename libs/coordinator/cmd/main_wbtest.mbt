///|
test "CLI init emits an unarmed draft and live subcommands use an explicit snapshot" {
  let (rc_init, out_init) = dispatch_cli([
    "selune", "init", "--run-id", "cli-01",
  ])
  assert_eq(rc_init, 0)
  assert_true(out_init.contains("\"warden_armed_tick0\":false"))
  assert_true(out_init.contains("\"run_id\":\"cli-01\""))
  assert_eq(dispatch_cli(["selune", "lint", "--json", out_init]).0, 1)
  let plan = @coord.sample_gameplan("cli-01").to_json()
  assert_eq(dispatch_cli(["selune", "lint", "--json", plan]).0, 0)
  let (rc_status, out_status) = dispatch_cli([
    "selune", "status", "--json", plan, "--now", "1100",
  ])
  assert_eq(rc_status, 0)
  assert_true(out_status.contains("\"idle_workers\":2"))
  let (rc_bf, out_bf) = dispatch_cli([
    "selune", "backfill", "--json", plan, "--now", "1100",
  ])
  assert_eq(rc_bf, 0)
  assert_true(out_bf.contains("\"dispatched_count\":2"))
  assert_true(out_bf.contains("\"task_id\":\"T3-DEFECT-FIX\""))
  assert_eq(
    dispatch_cli(["selune", "audit", "--json", plan, "--now", "1100"]).0,
    0,
  )
}

///|
test "CLI refuses missing input, unknown flags, and overflowing timestamps" {
  assert_eq(dispatch_cli(["selune", "lint"]).0, 2)
  assert_eq(dispatch_cli(["selune", "audit", "--json", "{bad"]).0, 2)
  assert_eq(dispatch_cli(["selune", "lint", "--jsoon", "bad"]).0, 2)
  let plan = @coord.sample_gameplan("cli").to_json()
  assert_eq(
    dispatch_cli(["selune", "audit", "--json", plan, "--now", "2147483648"]).0,
    2,
  )
  assert_eq(
    dispatch_cli(["selune", "backfill", "--json", plan, "--now", "1800"]).0,
    1,
  )
}
