///|
fn cli_error(message : String) -> (Int32, String) {
  (
    2,
    Json::object({ "ok": Json::boolean(false), "error": Json::string(message) }).stringify(),
  )
}

///|
fn parse_seconds(s : String) -> Int32? {
  if s.length() == 0 {
    return None
  }
  let mut n = 0
  for i in 0..<s.length() {
    let d = s[i].to_int() - 48
    if d < 0 || d > 9 || n > (2147483647 - d) / 10 {
      return None
    }
    n = n * 10 + d
  }
  Some(n)
}

///|
fn starter(run_id : String) -> @coord.Gameplan {
  let sample = @coord.sample_gameplan(run_id)
  {
    ..sample,
    warden_armed_tick0: false,
    tick0_receipt_sha256: "",
    last_heartbeat_s: 0,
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
        last_progress_s: 0,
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
/// The CLI emits JSON. Exit 0 on success, 1 on findings, 2 on usage or decode errors.
pub fn dispatch_cli(args : Array[String]) -> (Int32, String) {
  let sub = if args.length() > 1 { args[1] } else { "help" }
  if sub == "help" || sub == "--help" {
    return (
      0, "{\"usage\":\"coordinator init [--run-id ID] | lint --json PLAN | status|backfill|audit --json PLAN --now SEC [audit --strict]\"}",
    )
  }
  if !["init", "lint", "status", "backfill", "audit"].contains(sub) {
    return cli_error("unknown subcommand: " + sub)
  }
  let mut run_id = "selune-run-001"
  let mut raw_json : String? = None
  let mut now_s : Int32? = None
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
    } else if flag == "--now" && sub != "lint" && sub != "init" {
      now_s = parse_seconds(value)
      if now_s is None {
        return cli_error("--now requires nonnegative Int32 epoch seconds")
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
  let gp = match @coord.parse_gameplan_json(raw_json) {
    Ok(g) => g
    Err(e) => return cli_error(e)
  }
  if sub == "lint" {
    let findings = @coord.lint_gameplan(gp)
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
    return (if findings.is_empty() { 0 } else { 1 }, buf.to_string())
  }
  let now = match now_s {
    Some(n) => n
    None => return cli_error("--now SEC is required")
  }
  let rep = @coord.evaluate_coordinator_warden(gp, now)
  if sub == "backfill" {
    if rep.findings
      .iter()
      .any(fn(f) { f.code != "WD-COORD-001" && f.severity != @coord.Info }) {
      return (1, rep.to_json())
    }
    let (next_gp, decisions) = @coord.schedule_backfill(gp, now_s=now)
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
fn main {
  let (rc, out) = dispatch_cli(@env.args())
  println(out)
  if rc != 0 {
    @env.exit(rc)
  }
}
