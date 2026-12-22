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
fn render_lint_result(
  mode : @coord.LintMode,
  live_arming_verified : Bool,
  resolved_tree : String?,
  findings : Array[@coord.CoordFinding],
) -> (Int32, String) {
  let ok = findings.is_empty()
  let buf = StringBuilder()
  buf.write_string(if ok { "{\"ok\":true" } else { "{\"ok\":false" })
  buf.write_string(",\"mode\":")
  buf.write_string(Json::string(mode.to_tag()).stringify())
  buf.write_string(",\"live_arming_verified\":")
  buf.write_string(if live_arming_verified { "true" } else { "false" })
  match resolved_tree {
    Some(tree) if !tree.is_empty() => {
      buf.write_string(",\"resolved_tree\":")
      buf.write_string(Json::string(tree).stringify())
    }
    _ => ()
  }
  buf.write_string(",\"findings\":[")
  for k in 0..<findings.length() {
    if k > 0 {
      buf.write_char(',')
    }
    buf.write_string(findings[k].to_json())
  }
  buf.write_string("]}")
  (if ok { 0 } else { 1 }, buf.to_string())
}

///|
/// Package-private CLI dispatcher accepting injected `ClockSource` and
/// `RepoTreeResolver` for whitebox unit tests. Production `dispatch_cli` ALWAYS
/// binds `@coord.HostClock::new()` and `@coord.HostRepoTreeResolver::new()`
/// (`Q08-24`, `Q08-27`, `W1-11`).
fn dispatch_cli_with_providers(
  args : Array[String],
  clock : &@coord.ClockSource,
  tree_resolver : &@coord.RepoTreeResolver,
) -> (Int32, String) {
  let sub = if args.length() > 1 { args[1] } else { "help" }
  if sub == "help" || sub == "--help" {
    return (
      0, "{\"usage\":\"coordinator init [--run-id ID] | lint --json PLAN [--tick0-receipt JSON --tick0-report JSON] [--repo-root DIR] | lint --plan-only --json PLAN | lint --historical-tree OID --json PLAN --tick0-receipt JSON --tick0-report JSON [--snapshot-now I64] | status|backfill --json PLAN | audit --json PLAN [--strict] [--snapshot-now I64] | pipeline-check [--repo-root DIR] [--fixture NAME] [--receipt-json JSON|--receipt-file PATH --chain-json JSON|--chain-file PATH... --trusted-issuer ROLE:ID...|--issuer-registry FILE --expected-envelope HEX --expected-chain-envelope HEX...|--envelope-pins FILE --attachments-dir DIR|--artifact-store DIR [--reads-dir DIR] [--toolchain-lock PATH [--lane-lock PATH]...]] [--stage2-link-receipt-file PATH|--stage2-link-receipt-json JSON --stage2-nodes-file PATH|--stage2-nodes-json JSON --stage2-target T --stage2-level L3 --stage2-toolchain TC [--stage2-assumptions A,B]] [--require-clean] | pipeline-run [--repo-root DIR] [--fixture all|q13-09|q13-29|q13-30|q13-31|q13-40|q13-44|q13-46|q13-47|q13-48] [--require-clean]\"}",
    )
  }
  if sub == "pipeline-check" || sub == "pipeline-run" {
    return dispatch_pipeline_cli(sub, args, tree_resolver)
  }
  if !["init", "lint", "status", "backfill", "audit"].contains(sub) {
    return cli_error("unknown subcommand: " + sub)
  }
  let mut run_id = "selune-run-001"
  let mut raw_json : String? = None
  let mut tick0_receipt_json : String? = None
  let mut tick0_report_json : String? = None
  let mut plan_only = false
  let mut historical_tree : String? = None
  let mut repo_root : String? = None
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
    if flag == "--plan-only" && sub == "lint" {
      plan_only = true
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
    } else if flag == "--historical-tree" && sub == "lint" {
      if !@coord.is_valid_git_oid(value) {
        return cli_error(
          "--historical-tree requires a valid 40..64-hex lowercase git tree OID",
        )
      }
      historical_tree = Some(value)
    } else if flag == "--repo-root" && sub == "lint" {
      if value.trim().is_empty() || value.has_prefix("--") {
        return cli_error("--repo-root requires a non-empty directory path")
      }
      repo_root = Some(value)
    } else if flag == "--expected-tree" {
      return cli_error(
        "--expected-tree is rejected in live-arming lint (W1-11): live arming resolves the current repository tree independently via --repo-root; use --historical-tree OID for explicit historical fixture verification",
      )
    } else if flag == "--now" {
      return cli_error(
        "--now is rejected (Q08-27): live coordinator commands use the coordinator's authoritative Int64 clock; pass --snapshot-now SEC only for explicit offline snapshot audits or historical fixture checks",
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
    if plan_only &&
      (
        historical_tree is Some(_) ||
        tick0_receipt_json is Some(_) ||
        tick0_report_json is Some(_) ||
        repo_root is Some(_) ||
        snapshot_now_s is Some(_)
      ) {
      return cli_error(
        "--plan-only cannot be combined with --historical-tree, --tick0-receipt, --tick0-report, --repo-root, or --snapshot-now",
      )
    }
    if historical_tree is Some(_) && repo_root is Some(_) {
      return cli_error(
        "--historical-tree cannot be combined with live --repo-root",
      )
    }
    if !plan_only && historical_tree is None && snapshot_now_s is Some(_) {
      return cli_error(
        "--snapshot-now is forbidden on live-arming lint (Q08-27, W1-11): live-arming lint uses the coordinator's authoritative clock; use --historical-tree OID --snapshot-now SEC for offline historical fixtures",
      )
    }

    // Mode 1: explicit plan-only structural check (never counts as live arming)
    if plan_only {
      let time_findings = @coord.lint_json_time_fields_int64(raw_json)
      if !time_findings.is_empty() {
        return render_lint_result(@coord.PlanOnly, false, None, time_findings)
      }
      let gp = match @coord.parse_any_gameplan_json(raw_json) {
        Ok(g) => g
        Err(e) => return cli_error(e)
      }
      return render_lint_result(
        @coord.PlanOnly,
        false,
        None,
        gp.lint(),
      )
    }

    // Mode 2: explicit historical fixture verification (never counts as live arming)
    match historical_tree {
      Some(hist_tree) =>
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
            let findings = @coord.lint_gameplan_historical_fixture_json(
              raw_json,
              rcpt,
              rep,
              hist_tree,
              clock_now_s?=clock_now,
            )
            return render_lint_result(
              @coord.HistoricalFixture,
              false,
              Some(hist_tree),
              findings,
            )
          }
          _ =>
            return cli_error(
              "--historical-tree requires both --tick0-receipt and --tick0-report",
            )
        }
      None => ()
    }

    // Mode 3: default live-arming lint (requires Tick-0 bundle for armed plans and independently resolved repo HEAD^{tree})
    let time_findings = @coord.lint_json_time_fields_int64(raw_json)
    if !time_findings.is_empty() {
      return render_lint_result(@coord.LiveArming, false, None, time_findings)
    }
    let gp = match @coord.parse_any_gameplan_json(raw_json) {
      Ok(g) => g
      Err(e) => return cli_error(e)
    }
    let live_root = repo_root.unwrap_or(".")
    let live_clock_now = match clock.now_epoch_s() {
      Ok(t) => Some(t)
      Err(e) =>
        return render_lint_result(
          @coord.LiveArming,
          false,
          None,
          [
            {
              code: "WD-TICK0-ARMING",
              severity: @coord.Critical,
              message: "authoritative coordinator clock unavailable for live-arming lint: " +
              e,
            },
          ],
        )
    }
    if gp.plan().warden_armed_tick0 {
      match (tick0_receipt_json, tick0_report_json) {
        (Some(rcpt), Some(rep)) => {
          let (resolved_tree, findings) = @coord.lint_gameplan_live_arming_with_resolver(
            raw_json,
            rcpt,
            rep,
            tree_resolver,
            repo_root=live_root,
            clock_now_s?=live_clock_now,
          )
          let verified = findings.is_empty()
          let tree_opt = if resolved_tree.is_empty() {
            None
          } else {
            Some(resolved_tree)
          }
          return render_lint_result(
            @coord.LiveArming,
            verified,
            tree_opt,
            findings,
          )
        }
        _ =>
          return render_lint_result(
            @coord.LiveArming,
            false,
            None,
            [
              {
                code: "WD-TICK0-ARMING",
                severity: @coord.Critical,
                message: "Armed gameplan (warden_armed_tick0=true) requires both --tick0-receipt and --tick0-report for live-arming lint (Q08-24, W1-11); use --plan-only for non-arming structural checks",
              },
            ],
          )
      }
    }
    match (tick0_receipt_json, tick0_report_json) {
      (Some(rcpt), Some(rep)) => {
        let (resolved_tree, findings) = @coord.lint_gameplan_live_arming_with_resolver(
          raw_json,
          rcpt,
          rep,
          tree_resolver,
          repo_root=live_root,
          clock_now_s?=live_clock_now,
        )
        let tree_opt = if resolved_tree.is_empty() {
          None
        } else {
          Some(resolved_tree)
        }
        return render_lint_result(@coord.LiveArming, false, tree_opt, findings)
      }
      (Some(_), None) | (None, Some(_)) =>
        return cli_error(
          "--tick0-receipt and --tick0-report must be provided together",
        )
      (None, None) =>
        return render_lint_result(
          @coord.LiveArming,
          false,
          None,
          gp.lint(),
        )
    }
  }
  let gp = match @coord.parse_any_gameplan_json(raw_json) {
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
  let rep = gp.audit(now)
  if sub == "backfill" {
    if rep.findings
      .iter()
      .any(fn(f) { f.code != "WD-COORD-001" && f.severity != @coord.Info }) {
      return (1, rep.to_json())
    }
    let plan = match gp {
      @coord.V2(v2) =>
        return (0, @coord.schedule_backfill_v2(v2, now_s=now).to_json())
      @coord.V1(plan) => plan
    }
    let (next_gp, decisions) = @coord.schedule_backfill_i64(plan, now_s=now)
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
/// coordinator's own authoritative `HostClock` (`Q08-27`) and resolve live repository
/// `HEAD^{tree}` independently via `HostRepoTreeResolver` (`Q08-24`, `W1-11`).
pub fn dispatch_cli(args : Array[String]) -> (Int32, String) {
  dispatch_cli_with_providers(
    args,
    @coord.HostClock::new(),
    @coord.HostRepoTreeResolver::new(),
  )
}

///|
fn main {
  let (rc, out) = dispatch_cli(@env.args())
  println(out)
  if rc != 0 {
    @env.exit(rc)
  }
}
