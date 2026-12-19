///|
fn cli_error(message : String) -> (Int32, String) {
  (
    2,
    Json::object({ "ok": Json::boolean(false), "error": Json::string(message) }).stringify(),
  )
}

///|
fn starter(run_id : String) -> @coord.Gameplan {
  let sample = @coord.sample_gameplan(run_id)
  {
    ..sample,
    warden_armed_tick0: false,
    tick0_receipt_sha256: "",
    last_heartbeat_s: 0L,
    installed_formal_tools: [],
    host_budget: {
      free_ram_mb: 0,
      per_cell_cap_mb: 0,
      disk_avail_gb: 0,
      disk_stop_flag: true,
    },
    cells: sample.cells.map(fn(c) {
      {
        ..c,
        state: @coord.Idle,
        assigned_task: "",
        last_progress_s: 0L,
        memory_cap_mb: 0,
      }
    }),
    tasks: sample.tasks.map(fn(t) {
      {
        ..t,
        status: @coord.Queued,
        assigned_cell: "",
        observed_tier: @coord.L0Empirical,
        claimed_tier: @coord.L0Empirical,
        observed_verdict: @coord.Unknown,
        claimed_verdict: @coord.Unknown,
        has_positive_control: false,
        required_tools: [],
      }
    }),
  }
}

///|
fn render_lint_findings(findings : Array[@coord.CoordFinding]) -> (Int32, String) {
  let buf = StringBuilder()
  buf.write_string(
    if findings.is_empty() {
      "{\"ok\":true"
    } else {
      "{\"ok\":false"
    },
  )
  buf.write_string(",\"findings\":[")
  for k in 0..<findings.length() {
    if k > 0 {
      buf.write_char(',')
    }
    buf.write_string(findings[k].to_json())
  }
  buf.write_string("]}")
  (if findings.is_empty() { 0 } else { 1 }, buf.to_string())
}

///|
/// Package-private CLI dispatcher accepting a `ClockSource` for whitebox unit tests.
/// Production `dispatch_cli` ALWAYS binds `@coord.HostClock::new()` (`Q08-27`).
fn dispatch_cli_with_clock(
  args : Array[String],
  clock : &@coord.ClockSource,
) -> (Int32, String) {
  let sub = if args.length() > 1 { args[1] } else { "help" }
  if sub == "help" || sub == "--help" {
    return (
      0, "{\"usage\":\"coordinator init [--run-id ID] | lint --json PLAN [--tick0-receipt JSON --tick0-report JSON [--expected-tree OID]] [--snapshot-now I64] | status|backfill --json PLAN | audit --json PLAN [--strict] [--snapshot-now I64]\"}",
    )
  }
  if !["init", "lint", "status", "backfill", "audit"].contains(sub) {
    return cli_error("unknown subcommand: " + sub)
  }
  let mut run_id = "selune-run-001"
  let mut raw_json : String? = None
  let mut tick0_receipt_json : String? = None
  let mut tick0_report_json : String? = None
  let mut expected_tree : String? = None
  let mut snapshot_now_s : Int64? = None
  let mut strict = false
  let seen : Map[String, Bool] = Map([])
  let mut i = 2
  while i < args.length() {
    let flag = args[i]
    if seen.contains(flag) {
      return cli_error("duplicate flag: " + flag)
    }
    seen[flag] = true
    if flag == "--strict" && sub == "audit" {
      strict = true
      i += 1
      continue
    }
    if i + 1 >= args.length() {
      return cli_error("missing value or unknown flag: " + flag)
    }
    let value = args[i + 1]
    if flag == "--run-id" && sub == "init" {
      if value.trim().is_empty() ||
        value.has_prefix("--") ||
        value.length() > 128 {
        return cli_error("invalid run id")
      }
      run_id = value
    } else if flag == "--json" && sub != "init" {
      raw_json = Some(value)
    } else if flag == "--tick0-receipt" && sub == "lint" {
      tick0_receipt_json = Some(value)
    } else if flag == "--tick0-report" && sub == "lint" {
      tick0_report_json = Some(value)
    } else if flag == "--expected-tree" && sub == "lint" {
      expected_tree = Some(value)
    } else if flag == "--now" {
      return cli_error(
        "--now is rejected (Q08-27): live coordinator commands use the coordinator's authoritative Int64 clock; pass --snapshot-now SEC only for explicit offline snapshot audits",
      )
    } else if flag == "--snapshot-now" {
      if sub != "audit" && sub != "lint" {
        return cli_error(
          "--snapshot-now is forbidden on live command '" +
          sub +
          "' (Q08-27): live decisions use the coordinator's authoritative Int64 clock",
        )
      }
      match @coord.parse_i64_epoch_str(value) {
        Ok(v) => snapshot_now_s = Some(v)
        Err(e) =>
          return cli_error(
            "--snapshot-now requires non-negative Int64 epoch seconds: " + e,
          )
      }
    } else {
      return cli_error("unknown flag: " + flag)
    }
    i += 2
  }
  if sub == "init" {
    return (0, starter(run_id).to_json())
  }

  let raw_json = match raw_json {
    Some(s) => s
    None => return cli_error("--json PLAN is required")
  }
  if sub == "lint" {
    let time_findings = @coord.lint_json_time_fields_int64(raw_json)
    if !time_findings.is_empty() {
      return render_lint_findings(time_findings)
    }
    match (tick0_receipt_json, tick0_report_json) {
      (Some(rcpt), Some(rep)) => {
        let clock_now = match snapshot_now_s {
          Some(s) => Some(s)
          None =>
            match clock.now_epoch_s() {
              Ok(t) => Some(t)
              Err(_) => None
            }
        }
        let findings = @coord.lint_gameplan_with_tick0_json(
          raw_json,
          rcpt,
          rep,
          expected_tree_oid?=expected_tree,
          clock_now_s?=clock_now,
        )
        return render_lint_findings(findings)
      }
      (Some(_), None) | (None, Some(_)) =>
        return cli_error(
          "--tick0-receipt and --tick0-report must be provided together to verify selune-coordinator-tick0/2",
        )
      (None, None) => {
        if expected_tree is Some(_) {
          return cli_error(
            "--expected-tree requires --tick0-receipt and --tick0-report",
          )
        }
        let gp = match @coord.parse_gameplan_json(raw_json) {
          Ok(g) => g
          Err(e) => return cli_error(e)
        }
        return render_lint_findings(@coord.lint_gameplan(gp))
      }
    }
  }
  let gp = match @coord.parse_gameplan_json(raw_json) {
    Ok(g) => g
    Err(e) => return cli_error(e)
  }
  let now : Int64 = match snapshot_now_s {
    Some(n) => n
    None =>
      match clock.now_epoch_s() {
        Ok(t) => t
        Err(e) =>
          return cli_error("authoritative coordinator clock unavailable: " + e)
      }
  }
  let rep = @coord.evaluate_coordinator_warden_i64(gp, now)
  if sub == "backfill" {
    if rep.findings
      .iter()
      .any(fn(f) { f.code != "WD-COORD-001" && f.severity != @coord.Info }) {
      return (1, rep.to_json())
    }
    let (next_gp, decisions) = @coord.schedule_backfill_i64(gp, now_s=now)
    let buf = StringBuilder()
    buf.write_string("{\"dispatched_count\":")
    buf.write_string(decisions.length().to_string())
    buf.write_string(",\"decisions\":[")
    for k in 0..<decisions.length() {
      if k > 0 {
        buf.write_char(',')
      }
      buf.write_string(decisions[k].to_json())
    }
    buf.write_string("],\"gameplan\":")
    buf.write_string(next_gp.to_json())
    buf.write_char('}')
    return (0, buf.to_string())
  }
  let failure = sub == "audit" && (!rep.ok || (strict && rep.medium_count > 0))
  if failure {
    let failed : @coord.AuditReport = { ..rep, ok: false, }
    (1, failed.to_json())
  } else {
    (0, rep.to_json())
  }
}

///|
/// The CLI emits JSON. Exit 0 on success, 1 on findings, 2 on usage or decode errors.
/// Live operational subcommands obtain `Int64` epoch time strictly from the
/// coordinator's own authoritative `HostClock` (`Q08-27`); simulated time is
/// restricted to explicit offline `audit --snapshot-now` / `lint --snapshot-now`.
pub fn dispatch_cli(args : Array[String]) -> (Int32, String) {
  dispatch_cli_with_clock(args, @coord.HostClock::new())
}

///|
fn main {
  let (rc, out) = dispatch_cli(@env.args())
  println(out)
  if rc != 0 {
    @env.exit(rc)
  }
}
