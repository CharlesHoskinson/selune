///|
/// Native executable runner for M4 (1,000,000 seeded DST schedules + exact seed
/// reproducibility + Quint ITF trace conformance + Effect v4 concurrency bug DST)
/// and M7 (10 / 100 / 1,000 concurrent agent fleet load simulation).

///|
fn load_quint_traces(dir : String) -> Array[@sim.ItfTrace] {
  let entries = @fs.read_dir(dir) catch {
    err => abort("failed to read trace dir \{dir}: \{@debug.to_string(err)}")
  }
  let names : Array[String] = []
  for name in entries {
    if name.has_suffix(".itf.json") {
      names.push(name)
    }
  }
  names.sort()
  let traces : Array[@sim.ItfTrace] = []
  for name in names {
    let path = "\{dir}/\{name}"
    let text = @fs.read_file_to_string(path) catch {
      err => abort("failed to read \{path}: \{@debug.to_string(err)}")
    }
    match @sim.parse_itf(text) {
      Ok(tr) => traces.push(tr)
      Err(e) =>
        abort("ITF parse error in \{name}: \{@debug.to_string(e)}")
    }
  }
  traces
}

///|
fn run_conformance_cmd(trace_dir : String) -> Unit {
  let traces = load_quint_traces(trace_dir)
  println("=== QUINT ITF TRACE CONFORMANCE (REAL libs/queue) ===")
  match @sim.replay_commit_queue_suite(traces, broken_cancel=false) {
    Ok(summary) =>
      println(
        "PASS: \{summary.traces_checked} Quint traces / \{summary.states_checked} states matched 100% step-by-step via QueueStateProjection!",
      )
    Err(err) =>
      abort("CONFORMANCE FAILED: \{@debug.to_string(err)}")
  }
  // Negative control: verify broken_cancel drift IS caught!
  match @sim.replay_commit_queue_suite(traces, broken_cancel=true) {
    Ok(_) => abort("NEGATIVE CONTROL FAILED: broken_cancel drift was NOT caught!")
    Err(err) =>
      println(
        "PASS (negative control caught drift as expected): \{@debug.to_string(err)}",
      )
  }
}

///|
fn run_dst_cmd(schedules : Int, seed : UInt64, out_path : String) -> Unit {
  println(
    "=== M4 DETERMINISTIC SIMULATION TESTING (\{schedules} schedules, seed=\{seed}) ===",
  )
  let faults = @sim.FaultConfig::adversarial()
  let summary = @sim.run_dst_campaign(seed, schedules, faults)
  println(
    "schedules=\{summary.schedules_run} steps=\{summary.total_steps} inv_checks=\{summary.total_invariant_checks} violations=\{summary.invariant_violations}",
  )
  println(
    "commits=\{summary.total_commits_landed} replays=\{summary.total_replays} bisections=\{summary.total_bisections} cancels=\{summary.total_cancellations} reverts=\{summary.total_reverts_landed}",
  )
  println(
    "faults: crashes=\{summary.total_worker_crashes} timeouts=\{summary.total_test_timeouts} midflight_paft=\{summary.total_midflight_callers} stale_rejected=\{summary.total_stale_attacks_rejected} reorders=\{summary.total_reorders} lease_exp=\{summary.total_lease_expiries}",
  )
  println("campaign_checksum=\{summary.campaign_checksum}")
  if summary.invariant_violations != 0 {
    abort(
      "M4 DST FAILED: \{summary.invariant_violations} violations (first seed=\{summary.first_violation_seed}: \{summary.first_violation_detail})",
    )
  }

  // Exact seed reproducibility proof (5,000 schedules run twice from scratch -> bit-identical checksum!)
  let (repro_ok, repro_sum) = @sim.verify_dst_reproducibility(seed, 5000, faults)
  if !repro_ok {
    abort("SEED REPRODUCIBILITY FAILED!")
  }
  println(
    "PASS: Exact seed reproducibility verified (5000 schedules x2, identical checksum=\{repro_sum.campaign_checksum})",
  )

  // Effect v4 Sep 2026 concurrency bug classes DST (10,000 schedules + negative control!)
  let eff = @sim.run_effect_concurrency_dst(0xEFFE4C00UL, 10000)
  if eff.violations != 0 || !eff.negative_control_caught {
    abort("EFFECT V4 DST FAILED: \{@debug.to_string(eff)}")
  }
  println(
    "PASS: Effect v4 concurrency bug-class DST (\{eff.schedules_run} schedules, 0 violations, negative control caught=true)",
  )

  // Write JSON report
  let root : Map[String, Json] = Map([])
  root["schema"] = Json::string("moonbit-dst-report/1")
  root["m4_campaign"] = @sim.dst_summary_to_json(summary)
  root["seed_reproducibility_verified"] = Json::boolean(repro_ok)
  root["seed_reproducibility_schedules"] = Json::number(5000.0)
  root["seed_reproducibility_checksum"] = Json::string(
    repro_sum.campaign_checksum.to_string(),
  )
  root["effect_v4_dst_schedules"] = Json::number(eff.schedules_run.to_double())
  root["effect_v4_dst_violations"] = Json::number(eff.violations.to_double())
  root["effect_v4_negative_control_caught"] = Json::boolean(
    eff.negative_control_caught,
  )
  let json_text = Json::object(root).stringify(indent=2)
  @fs.write_string_to_file(out_path, json_text) catch {
    err => abort("failed to write \{out_path}: \{@debug.to_string(err)}")
  }
  println("Wrote DST report to \{out_path}")
}

///|
fn run_fleet_cmd(out_path : String, lock_path : String) -> Unit {
  println("=== M7 FLEET LOAD SIMULATION (10 / 100 / 1,000 AGENTS) ===")
  let report = @sim.run_full_m7_fleet_load(0xF1EE7001UL, lock_path~)
  println("live_toolchain_digest=\{report.toolchain_digest} (from \{lock_path})")
  for s in report.scenarios {
    println(
      "agents=\{s.agent_count} profile=\{s.workload_profile} seams=\{s.seams} commits=\{s.commits_landed}/\{s.proposals} throughput=\{s.throughput_commits_per_hr}/hr abort=\{s.abort_rate} retry=\{s.retry_rate} wasted=\{s.wasted_compute_ratio} cache_hit=\{s.cache_hit_rate} p50=\{s.queue_latency_p50_ms}ms p95=\{s.queue_latency_p95_ms}ms viol=\{s.invariant_violations}",
    )
    if s.invariant_violations != 0 {
      abort(
        "M7 FLEET INVARIANT VIOLATION at agents=\{s.agent_count} (\{s.workload_profile})",
      )
    }
  }
  let json_text = @sim.fleet_load_report_to_json(report).stringify(indent=2)
  @fs.write_string_to_file(out_path, json_text) catch {
    err => abort("failed to write \{out_path}: \{@debug.to_string(err)}")
  }
  println("Wrote M7 fleet load report to \{out_path}")
}

///|
fn main {
  let args = @env.args()
  let mut mode = "all"
  let mut repo_root = ""
  let mut trace_dir = ""
  let mut dst_out = ""
  let mut fleet_out = ""
  let mut lock_path = ""
  let mut schedules = 1000000
  let mut dst_seed : UInt64 = 0x20261128UL
  let mut positional_idx = 0
  let mut i = 1
  while i < args.length() {
    let a = args[i]
    if a == "--repo-root" && i + 1 < args.length() {
      repo_root = args[i + 1]
      i = i + 2
    } else if a == "--traces" && i + 1 < args.length() {
      trace_dir = args[i + 1]
      i = i + 2
    } else if a == "--dst-out" && i + 1 < args.length() {
      dst_out = args[i + 1]
      i = i + 2
    } else if a == "--fleet-out" && i + 1 < args.length() {
      fleet_out = args[i + 1]
      i = i + 2
    } else if a == "--lock" && i + 1 < args.length() {
      lock_path = args[i + 1]
      i = i + 2
    } else if a == "--schedules" && i + 1 < args.length() {
      schedules = @string.parse_int(args[i + 1]) catch {
        _ => abort("invalid --schedules value: \{args[i + 1]}")
      }
      i = i + 2
    } else if a == "--seed" && i + 1 < args.length() {
      dst_seed = @string.parse_uint64(args[i + 1]) catch {
        _ => abort("invalid --seed value: \{args[i + 1]}")
      }
      i = i + 2
    } else if a == "--help" || a == "-h" {
      println(
        "usage: sim_cmd [all|conformance|dst [count]|fleet] [--repo-root DIR] [--traces DIR] [--lock FILE] [--dst-out FILE] [--fleet-out FILE] [--schedules N] [--seed U64]",
      )
      return
    } else {
      if positional_idx == 0 {
        mode = a
      } else if positional_idx == 1 && mode == "dst" {
        schedules = @string.parse_int(a) catch { _ => 1000000 }
      } else {
        abort("unexpected argument: \{a}")
      }
      positional_idx = positional_idx + 1
      i = i + 1
    }
  }

  let resolved_root = if !repo_root.is_empty() {
    repo_root
  } else {
    match @sim.resolve_repo_root() {
      Ok(r) => r
      Err(_) => "."
    }
  }
  if trace_dir.is_empty() {
    trace_dir = "\{resolved_root}/spec/traces"
  }
  if lock_path.is_empty() {
    lock_path = "\{resolved_root}/toolchain.lock"
  }
  if dst_out.is_empty() {
    dst_out = "\{resolved_root}/libs/sim/dst-report.json"
  }
  if fleet_out.is_empty() {
    fleet_out = "\{resolved_root}/libs/sim/fleet-load-report.json"
  }

  match mode {
    "conformance" => run_conformance_cmd(trace_dir)
    "dst" => run_dst_cmd(schedules, dst_seed, dst_out)
    "fleet" => run_fleet_cmd(fleet_out, lock_path)
    "all" => {
      run_conformance_cmd(trace_dir)
      run_dst_cmd(schedules, dst_seed, dst_out)
      run_fleet_cmd(fleet_out, lock_path)
    }
    _ =>
      abort(
        "usage: sim_cmd [all|conformance|dst [count]|fleet] [--repo-root DIR] [--traces DIR] [--lock FILE] [--dst-out FILE] [--fleet-out FILE]",
      )
  }
}
