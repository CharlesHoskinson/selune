///|
/// Native executable runner for M4 Deterministic Simulation Testing:
/// - `conformance`: 34 Quint ITF traces (step-by-step projection + drift negative control)
/// - `dst <N>`: high-volume seeded fault-injected DST campaign with coverage + bounded liveness
///   (stdout-only by default; requires explicit `--out <path>` to write JSON report!)
/// - `dst-one --schedule-seed <U64>`: exact single-seed replay without re-mixing
///   (`--record FILE` saves a step trace, `--compare FILE` replays and compares one)
/// - `dst-mutant <N>`: planted-bug negative control verified via `check_invariants` + exact replay
/// - `dst-real <N>`: sample-seed DST through real Git repos/worktrees/CAS + real `moon`
/// - `fleet`: M7 10 / 100 / 1,000 concurrent agent fleet load simulation

///|
fn print_help() -> Unit {
  println("Usage: sim_cmd <subcommand> [options]")
  println("")
  println("Subcommands:")
  println(
    "  dst [N] [--seed U64] [--out PATH] [--record FILE] [--negative-control] [--mutant NAME]",
  )
  println(
    "      Run N fault-injected DST schedules (default 1000000) with state coverage",
  )
  println(
    "      and bounded liveness checks. Stdout-only unless --out PATH is given.",
  )
  println("  dst-one --schedule-seed <U64> [--mutant NAME] [--out PATH] [--record FILE]")
  println(
    "      Replay ONE exact schedule_seed directly (no splitmix64 re-mixing).",
  )
  println("  dst-one --compare FILE [--out PATH] [--record FILE]")
  println(
    "      Replay the seed and settings saved in FILE and show the first difference.",
  )
  println(
    "      Exit code: 0 complete match, 1 different, 2 incomplete comparison.",
  )
  println("  dst-mutant [N] [--seed U64] [--mutant NAME] [--out PATH] [--record FILE]")
  println(
    "      Run N schedules (default 500) with a planted queue bug and verify",
  )
  println(
    "      CommitQueue::check_invariants catches it with exact single-seed replay.",
  )
  println(
    "  dst-real [N] [--seed U64] [--moon-bin PATH] [--work-dir DIR] [--out PATH]",
  )
  println(
    "      Run N sample-seed DST schedules (default 2) against real Git worktrees,",
  )
  println(
    "      git merge-tree, atomic CAS update-ref, and real moon check/test.",
  )
  println("  conformance [--traces DIR] [--repo-root DIR]")
  println(
    "      Replay all Quint ITF traces against libs/queue + drift negative control.",
  )
  println("  fleet [--lock FILE] [--out PATH]")
  println(
    "      Run M7 10/100/1000-agent fleet load simulation (stdout-only unless --out).",
  )
  println("  all [options]")
  println("      Run conformance, dst, and fleet (stdout-only unless --out/--dst-out/--fleet-out).")
  println("")
  println("Options:")
  println("  --schedules N          Override schedule count")
  println("  --seed U64             Campaign base seed (default 0x20261128 / 539365672)")
  println("  --schedule-seed U64    Exact per-schedule seed for dst-one (not re-mixed)")
  println(
    "  --mutant NAME          none | allow-cancelled-publish | accept-stale-read-set",
  )
  println("  --negative-control     Run dst in planted-bug negative-control mode")
  println("  --out FILE             Write JSON report to FILE (never overwrites checked-in reports by default)")
  println("  --record FILE          Save a step trace: the dst-one run, or the first failing")
  println("                         schedule of dst/dst-mutant")
  println("  --compare FILE         Compare a dst-one replay with a saved trace or report")
  println("  --dst-out FILE         Alias for --out on dst/all")
  println("  --fleet-out FILE       Alias for --out on fleet/all")
  println("  --repo-root DIR        Repository root for locating spec/traces and toolchain.lock")
  println("  --traces DIR           Quint ITF trace directory")
  println("  --lock FILE            Path to toolchain.lock")
  println("  --moon-bin PATH        Path to moon binary for dst-real")
  println("  --work-dir DIR         Scratch directory for isolated dst-real temp repos")
  println("  -h, --help             Show this help message")
}

///|
fn print_coverage_line(cov : @sim.DstCoverageCounters) -> Unit {
  println(
    "coverage: statuses(proposed=\{cov.status_proposed} validated=\{cov.status_validated} queued=\{cov.status_queued} committed=\{cov.status_committed} failed=\{cov.status_failed} cancelled=\{cov.status_cancelled}) batch_depth(1=\{cov.batch_depth_1} 2=\{cov.batch_depth_2} 3+=\{cov.batch_depth_3_plus} max=\{cov.max_batch_depth}) lease_conflicts=\{cov.lease_conflicts}",
  )
}

///|
fn write_json_if_requested(out_path : String, label : String, doc : Json) -> Unit {
  if out_path.is_empty() {
    println("(\{label} stdout-only; pass --out <path> to write JSON report)")
    return
  }
  let json_text = doc.stringify(indent=2)
  @fs.write_string_to_file(out_path, json_text) catch {
    err => abort("failed to write \{out_path}: \{@debug.to_string(err)}")
  }
  println("Wrote \{label} report to \{out_path}")
}

///|
fn load_quint_traces(dir : String) -> Array[@sim.ItfTrace] {
  let entries = @fs.read_dir(dir) catch {
    err => abort("failed to read trace dir \{dir}: \{@debug.to_string(err)}")
  }
  let names : Array[String] = []
  for name in entries {
    if name.has_suffix(".itf.json") &&
      (name.has_prefix("trace_") || name.has_prefix("witness_")) {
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
/// The commit of `repo_root`, with `-dirty` for uncommitted changes, or
/// `unknown`.
fn selune_revision(repo_root : String) -> String {
  let request : @rt.ProcessRequest = {
    program: "git",
    args: [
      "-C", repo_root, "describe", "--always", "--dirty", "--abbrev=40", "--exclude=*",
    ],
    cwd: None,
    env: Map([]),
    timeout_ms: 10000L,
  }
  match (@hp.real_process_service().exec)(request) {
    Success(out) if out.exit_code == 0 => {
      let text = out.stdout.trim().to_owned()
      if text.is_empty() {
        "unknown"
      } else {
        text
      }
    }
    _ => "unknown"
  }
}

///|
fn write_trace(path : String, trace : @sim.DstTrace) -> Unit {
  write_json_if_requested(path, "DST trace", @sim.dst_trace_to_json(trace))
  if trace.truncated {
    println("NOTE: the trace holds only the first \{trace.steps.length()} steps")
  }
}

///|
/// Saves the first failing schedule of a campaign.
fn record_first_failure(
  summary : @sim.DstCampaignSummary,
  faults : @sim.FaultConfig,
  record_path : String,
  repo_root : String,
) -> Unit {
  if record_path.is_empty() {
    return
  }
  if summary.invariant_violations == 0 && summary.liveness_violations == 0 {
    println("No failing schedule: no trace written to \{record_path}")
    return
  }
  write_trace(
    record_path,
    @sim.record_dst_schedule(
      summary.first_violation_seed,
      faults,
      mutant=summary.mutant,
      revision=selune_revision(repo_root),
    ),
  )
}

///|
fn run_dst_compare_cmd(
  compare_path : String,
  schedule_seed : UInt64?,
  mutant : @sim.DstMutant?,
  out_path : String,
  record_path : String,
  repo_root : String,
) -> Unit {
  if record_path == compare_path || out_path == compare_path {
    abort("--record and --out must not overwrite the --compare file")
  }
  let text = @fs.read_file_to_string(compare_path) catch {
    err => abort("failed to read \{compare_path}: \{@debug.to_string(err)}")
  }
  let recording = match @sim.parse_dst_recording(text) {
    Ok(r) => r
    Err(e) => abort("cannot compare \{compare_path}: \{e}")
  }
  if schedule_seed is Some(seed) && seed != recording.schedule_seed {
    abort("--schedule-seed \{seed} is not the saved seed \{recording.schedule_seed}")
  }
  if mutant is Some(m) && m != recording.mutant {
    abort("--mutant differs from the saved setting \{@sim.dst_mutant_name(recording.mutant)}")
  }
  println(
    "=== DST TRACE COMPARISON (schedule_seed=\{recording.schedule_seed}, mutant=\{@sim.dst_mutant_name(recording.mutant)}) ===",
  )
  let observed = recording.replay(revision=selune_revision(repo_root))
  let comparison = recording.compare(observed)
  for line in recording.report(observed, comparison) {
    println(line)
  }
  if !record_path.is_empty() {
    write_trace(record_path, observed)
  }
  if !out_path.is_empty() {
    write_schedule_report(out_path, observed.result)
  }
  if comparison.difference is Some(_) {
    @env.exit(1)
  } else if !comparison.is_complete_match() {
    @env.exit(2)
  }
}

///|
fn write_schedule_report(
  out_path : String,
  res : @sim.DstScheduleResult,
) -> Unit {
  let root : Map[String, Json] = Map([])
  root["schema"] = Json::string("moonbit-dst-schedule/1")
  root["schedule"] = @sim.dst_schedule_result_to_json(res)
  write_json_if_requested(out_path, "DST schedule", Json::object(root))
}

///|
fn run_dst_one_cmd(
  schedule_seed : UInt64,
  mutant : @sim.DstMutant,
  out_path : String,
  record_path : String,
  repo_root : String,
) -> Unit {
  println(
    "=== DST SINGLE-SEED REPLAY (schedule_seed=\{schedule_seed}, mutant=\{@sim.dst_mutant_name(mutant)}) ===",
  )
  let faults = @sim.FaultConfig::adversarial()
  let res = if record_path.is_empty() {
    @sim.run_one_dst_schedule(schedule_seed, faults, mutant~)
  } else {
    let trace = @sim.record_dst_schedule(
      schedule_seed,
      faults,
      mutant~,
      revision=selune_revision(repo_root),
    )
    write_trace(record_path, trace)
    trace.result
  }
  println(
    "schedule_seed=\{res.schedule_seed} steps=\{res.steps} quiescence_steps=\{res.quiescence_steps} inv_checks=\{res.invariant_checks} violations=\{res.invariant_violations} liveness_violations=\{res.liveness_violations}",
  )
  println(
    "commits=\{res.commits_landed} replays=\{res.replays} bisections=\{res.bisections} cancels=\{res.cancellations} reverts=\{res.reverts_landed} stale_rejected=\{res.stale_attacks_rejected}",
  )
  print_coverage_line(res.coverage)
  println("schedule_checksum=\{res.schedule_checksum}")

  write_schedule_report(out_path, res)

  if mutant == Clean {
    if res.invariant_violations != 0 || res.liveness_violations != 0 {
      abort(
        "DST SINGLE-SEED FAILED (schedule_seed=\{schedule_seed}): inv_violations=\{res.invariant_violations} liveness_violations=\{res.liveness_violations} detail=\{res.first_violation_detail}",
      )
    }
    println(
      "PASS: schedule_seed=\{schedule_seed} verified clean (0 invariant violations, 0 liveness violations)",
    )
  } else if res.invariant_violations > 0 {
    println(
      "PASS (mutant violation reproduced on schedule_seed=\{schedule_seed}): \{res.first_violation_detail}",
    )
  } else {
    println(
      "NOTE: mutant \{@sim.dst_mutant_name(mutant)} did not trigger on schedule_seed=\{schedule_seed} (0 violations)",
    )
  }
}

///|
fn run_dst_mutant_cmd(
  schedules : Int,
  seed : UInt64,
  mutant : @sim.DstMutant,
  out_path : String,
  record_path : String,
  repo_root : String,
) -> Unit {
  let active_mutant = if mutant == Clean {
    @sim.DstMutant::AllowCancelledPublish
  } else {
    mutant
  }
  println(
    "=== DST PLANTED-BUG NEGATIVE CONTROL (\{schedules} schedules, seed=\{seed}, mutant=\{@sim.dst_mutant_name(active_mutant)}) ===",
  )
  let faults = @sim.FaultConfig::adversarial()
  let summary = @sim.run_dst_campaign(
    seed,
    schedules,
    faults,
    mutant=active_mutant,
  )
  println(
    "schedules=\{summary.schedules_run} steps=\{summary.total_steps} inv_checks=\{summary.total_invariant_checks} violations=\{summary.invariant_violations} first_violation_seed=\{summary.first_violation_seed}",
  )
  print_coverage_line(summary.coverage)
  if summary.invariant_violations <= 0 {
    abort(
      "DST MUTANT NEGATIVE CONTROL FAILED: planted bug \{@sim.dst_mutant_name(active_mutant)} produced 0 violations across \{schedules} schedules!",
    )
  }
  record_first_failure(summary, faults, record_path, repo_root)
  // Verify exact single-seed replay reproduces the EXACT same violation!
  let replay = @sim.run_one_dst_schedule(
    summary.first_violation_seed,
    faults,
    mutant=active_mutant,
  )
  if replay.invariant_violations <= 0 ||
    replay.first_violation_detail != summary.first_violation_detail {
    abort(
      "DST MUTANT SINGLE-SEED REPLAY MISMATCH: seed=\{summary.first_violation_seed} campaign='\{summary.first_violation_detail}' replay='\{replay.first_violation_detail}'",
    )
  }
  println(
    "PASS (planted-bug negative control caught & replayed): mutant=\{@sim.dst_mutant_name(active_mutant)} violations=\{summary.invariant_violations} first_violation_seed=\{summary.first_violation_seed} detail=\{summary.first_violation_detail}",
  )

  let root : Map[String, Json] = Map([])
  root["schema"] = Json::string("moonbit-dst-mutant-report/1")
  root["mutant_campaign"] = @sim.dst_summary_to_json(summary)
  root["single_seed_replay_verified"] = Json::boolean(true)
  root["single_seed_replay"] = @sim.dst_schedule_result_to_json(replay)
  write_json_if_requested(out_path, "DST mutant", Json::object(root))
}

///|
fn run_dst_real_cmd(
  schedules : Int,
  seed : UInt64,
  moon_bin_override : String,
  work_dir_override : String,
  out_path : String,
) -> Unit {
  let procs = @hp.real_process_service()
  let (det_moon, det_work) = @sim.detect_real_dst_env(procs)
  let moon_bin = if moon_bin_override.is_empty() {
    det_moon
  } else {
    moon_bin_override
  }
  let work_dir = if work_dir_override.is_empty() {
    det_work
  } else {
    work_dir_override
  }
  println(
    "=== REAL GIT + MOON SAMPLE-SEED DST (\{schedules} schedules, seed=\{seed}, moon=\{moon_bin}) ===",
  )
  let summary = @sim.run_real_git_dst_campaign(
    seed,
    schedules,
    procs,
    work_dir,
    moon_bin,
  )
  println(
    "schedules=\{summary.schedules_run} steps=\{summary.total_steps} inv_checks=\{summary.total_invariant_checks} inv_violations=\{summary.invariant_violations} liveness_violations=\{summary.liveness_violations} worktrees_leaked=\{summary.total_worktrees_leaked}",
  )
  println(
    "commits=\{summary.total_commits_landed} git_heads_advanced=\{summary.git_heads_advanced} stale_cas_refused=\{summary.stale_cas_refusals_verified} bisections=\{summary.total_bisections} replays=\{summary.total_replays} cancels=\{summary.total_cancellations} stale_attacks_rejected=\{summary.total_stale_attacks_rejected}",
  )
  print_coverage_line(summary.coverage)

  let root : Map[String, Json] = Map([])
  root["schema"] = Json::string("moonbit-real-git-dst-report/1")
  root["real_git_dst"] = @sim.real_git_dst_summary_to_json(summary)
  write_json_if_requested(out_path, "Real-Git DST", Json::object(root))

  if summary.invariant_violations != 0 ||
    summary.liveness_violations != 0 ||
    summary.total_worktrees_leaked != 0 {
    abort(
      "REAL-GIT DST FAILED (seed=\{summary.first_error_seed}): \{summary.first_error_detail}",
    )
  }
  println(
    "PASS: Real Git + moon DST (\{summary.schedules_run} schedules, 0 invariant violations, 0 liveness violations, 0 leaked worktrees)",
  )
}

///|
fn run_dst_cmd(
  schedules : Int,
  seed : UInt64,
  out_path : String,
  record_path : String,
  repo_root : String,
) -> Unit {
  println(
    "=== M4 DETERMINISTIC SIMULATION TESTING (\{schedules} schedules, seed=\{seed}) ===",
  )
  let faults = @sim.FaultConfig::adversarial()
  let summary = @sim.run_dst_campaign(seed, schedules, faults)
  println(
    "schedules=\{summary.schedules_run} steps=\{summary.total_steps} quiescence_steps=\{summary.total_quiescence_steps} (max=\{summary.max_quiescence_steps_used}) inv_checks=\{summary.total_invariant_checks} violations=\{summary.invariant_violations} liveness_checks=\{summary.liveness_checks} liveness_violations=\{summary.liveness_violations}",
  )
  println(
    "commits=\{summary.total_commits_landed} replays=\{summary.total_replays} bisections=\{summary.total_bisections} cancels=\{summary.total_cancellations} reverts=\{summary.total_reverts_landed}",
  )
  println(
    "faults: crashes=\{summary.total_worker_crashes} timeouts=\{summary.total_test_timeouts} midflight_paft=\{summary.total_midflight_callers} stale_rejected=\{summary.total_stale_attacks_rejected} reorders=\{summary.total_reorders} lease_exp=\{summary.total_lease_expiries}",
  )
  print_coverage_line(summary.coverage)
  println("campaign_checksum=\{summary.campaign_checksum}")
  record_first_failure(summary, faults, record_path, repo_root)
  if summary.invariant_violations != 0 || summary.liveness_violations != 0 {
    abort(
      "M4 DST FAILED: inv_violations=\{summary.invariant_violations} liveness_violations=\{summary.liveness_violations} (first seed=\{summary.first_violation_seed}: \{summary.first_violation_detail})",
    )
  }

  // Exact seed reproducibility proof (5,000 schedules run twice from scratch -> bit-identical checksum!)
  let repro_n = if schedules < 5000 { schedules } else { 5000 }
  let (repro_ok, repro_sum) = @sim.verify_dst_reproducibility(
    seed,
    repro_n,
    faults,
  )
  if !repro_ok {
    abort("SEED REPRODUCIBILITY FAILED!")
  }
  println(
    "PASS: Exact seed reproducibility verified (\{repro_n} schedules x2, identical checksum=\{repro_sum.campaign_checksum})",
  )

  // Planted-bug negative control + exact single-seed replay verification (G22 + G23)
  let neg = @sim.run_dst_campaign(
    seed,
    200,
    faults,
    mutant=@sim.DstMutant::AllowCancelledPublish,
  )
  if neg.invariant_violations <= 0 {
    abort("DST NEGATIVE CONTROL FAILED: AllowCancelledPublish was NOT caught!")
  }
  let neg_replay = @sim.run_one_dst_schedule(
    neg.first_violation_seed,
    faults,
    mutant=@sim.DstMutant::AllowCancelledPublish,
  )
  if neg_replay.invariant_violations <= 0 ||
    neg_replay.first_violation_detail != neg.first_violation_detail {
    abort("DST NEGATIVE CONTROL SINGLE-SEED REPLAY FAILED!")
  }
  println(
    "PASS: DST planted-bug negative control caught (\{neg.invariant_violations} violations, replayable schedule_seed=\{neg.first_violation_seed})",
  )

  // Effect v4 Sep 2026 concurrency bug classes DST (10,000 schedules + negative control!)
  let eff = @sim.run_effect_concurrency_dst(0xEFFE4C00UL, 10000)
  if eff.violations != 0 || !eff.negative_control_caught {
    abort("EFFECT V4 DST FAILED: \{@debug.to_string(eff)}")
  }
  println(
    "PASS: Effect v4 concurrency bug-class DST (\{eff.schedules_run} schedules, 0 violations, negative control caught=true)",
  )

  // Write JSON report ONLY if explicit `--out` / `--dst-out` was provided (Gap 90)!
  let root : Map[String, Json] = Map([])
  root["schema"] = Json::string("moonbit-dst-report/1")
  root["m4_campaign"] = @sim.dst_summary_to_json(summary)
  root["seed_reproducibility_verified"] = Json::boolean(repro_ok)
  root["seed_reproducibility_schedules"] = Json::number(repro_n.to_double())
  root["seed_reproducibility_checksum"] = Json::string(
    repro_sum.campaign_checksum.to_string(),
  )
  root["dst_negative_control_caught"] = Json::boolean(true)
  root["dst_negative_control_seed"] = Json::string(
    neg.first_violation_seed.to_string(),
  )
  root["effect_v4_dst_schedules"] = Json::number(eff.schedules_run.to_double())
  root["effect_v4_dst_violations"] = Json::number(eff.violations.to_double())
  root["effect_v4_negative_control_caught"] = Json::boolean(
    eff.negative_control_caught,
  )
  write_json_if_requested(out_path, "DST", Json::object(root))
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
  write_json_if_requested(
    out_path,
    "M7 fleet load",
    @sim.fleet_load_report_to_json(report),
  )
}

///|
fn main {
  let args = @env.args()
  let mut mode = "all"
  let mut repo_root = ""
  let mut trace_dir = ""
  let mut out_path = ""
  let mut dst_out = ""
  let mut fleet_out = ""
  let mut lock_path = ""
  let mut moon_bin = ""
  let mut work_dir = ""
  let mut schedules_set = false
  let mut schedules = 1000000
  let mut dst_seed : UInt64 = 0x20261128UL
  let mut has_schedule_seed = false
  let mut schedule_seed : UInt64 = 0UL
  let mut negative_control = false
  let mut mutant : @sim.DstMutant = Clean
  let mut mutant_set = false
  let mut record_path = ""
  let mut compare_path = ""
  let mut positional_idx = 0
  let mut i = 1
  while i < args.length() {
    let a = args[i]
    if a == "--help" || a == "-h" || (positional_idx == 0 && a == "help") {
      print_help()
      return
    } else if a == "--repo-root" {
      if i + 1 >= args.length() {
        abort("missing value for --repo-root")
      }
      repo_root = args[i + 1]
      i = i + 2
    } else if a == "--traces" {
      if i + 1 >= args.length() {
        abort("missing value for --traces")
      }
      trace_dir = args[i + 1]
      i = i + 2
    } else if a == "--out" {
      if i + 1 >= args.length() {
        abort("missing value for --out")
      }
      out_path = args[i + 1]
      i = i + 2
    } else if a == "--dst-out" {
      if i + 1 >= args.length() {
        abort("missing value for --dst-out")
      }
      dst_out = args[i + 1]
      i = i + 2
    } else if a == "--fleet-out" {
      if i + 1 >= args.length() {
        abort("missing value for --fleet-out")
      }
      fleet_out = args[i + 1]
      i = i + 2
    } else if a == "--lock" {
      if i + 1 >= args.length() {
        abort("missing value for --lock")
      }
      lock_path = args[i + 1]
      i = i + 2
    } else if a == "--moon-bin" {
      if i + 1 >= args.length() {
        abort("missing value for --moon-bin")
      }
      moon_bin = args[i + 1]
      i = i + 2
    } else if a == "--work-dir" {
      if i + 1 >= args.length() {
        abort("missing value for --work-dir")
      }
      work_dir = args[i + 1]
      i = i + 2
    } else if a == "--schedules" {
      if i + 1 >= args.length() {
        abort("missing value for --schedules")
      }
      schedules = @string.parse_int(args[i + 1]) catch {
        _ => abort("invalid --schedules value: \{args[i + 1]}")
      }
      schedules_set = true
      i = i + 2
    } else if a == "--seed" {
      if i + 1 >= args.length() {
        abort("missing value for --seed")
      }
      dst_seed = @string.parse_uint64(args[i + 1]) catch {
        _ => abort("invalid --seed value: \{args[i + 1]}")
      }
      i = i + 2
    } else if a == "--schedule-seed" {
      if i + 1 >= args.length() {
        abort("missing value for --schedule-seed")
      }
      schedule_seed = @string.parse_uint64(args[i + 1]) catch {
        _ => abort("invalid --schedule-seed value: \{args[i + 1]}")
      }
      has_schedule_seed = true
      i = i + 2
    } else if a == "--mutant" {
      if i + 1 >= args.length() {
        abort("missing value for --mutant")
      }
      mutant = match @sim.parse_dst_mutant(args[i + 1]) {
        Ok(m) => m
        Err(e) => abort(e)
      }
      mutant_set = true
      i = i + 2
    } else if a == "--record" || a == "--compare" {
      if i + 1 >= args.length() || args[i + 1].is_empty() {
        abort("missing value for \{a}")
      }
      if a == "--record" {
        record_path = args[i + 1]
      } else {
        compare_path = args[i + 1]
      }
      i = i + 2
    } else if a == "--negative-control" {
      negative_control = true
      i = i + 1
    } else {
      if positional_idx == 0 {
        mode = a
      } else if positional_idx == 1 &&
        (mode == "dst" || mode == "dst-mutant" || mode == "dst-real") {
        schedules = @string.parse_int(a) catch {
          _ => abort("invalid schedule count: \{a}")
        }
        schedules_set = true
      } else if positional_idx == 1 && mode == "dst-one" {
        schedule_seed = @string.parse_uint64(a) catch {
          _ => abort("invalid schedule_seed: \{a}")
        }
        has_schedule_seed = true
      } else {
        abort("unexpected argument: \{a} (pass --help for usage)")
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
  // Gap 90: NEVER default dst_out / fleet_out to checked-in report files!
  let effective_dst_out = if !out_path.is_empty() { out_path } else { dst_out }
  let effective_fleet_out = if !out_path.is_empty() {
    out_path
  } else {
    fleet_out
  }

  if !compare_path.is_empty() && mode != "dst-one" {
    abort("--compare works only with dst-one")
  }
  if !record_path.is_empty() &&
    mode != "dst-one" &&
    mode != "dst" &&
    mode != "dst-mutant" {
    abort("--record works only with dst-one, dst and dst-mutant")
  }

  match mode {
    "conformance" => run_conformance_cmd(trace_dir)
    "dst" =>
      if negative_control || mutant != Clean {
        let count = if schedules_set { schedules } else { 500 }
        run_dst_mutant_cmd(
          count, dst_seed, mutant, effective_dst_out, record_path, resolved_root,
        )
      } else {
        run_dst_cmd(
          schedules, dst_seed, effective_dst_out, record_path, resolved_root,
        )
      }
    "dst-one" => {
      if !compare_path.is_empty() {
        run_dst_compare_cmd(
          compare_path,
          if has_schedule_seed {
            Some(schedule_seed)
          } else {
            None
          },
          if mutant_set {
            Some(mutant)
          } else {
            None
          },
          effective_dst_out,
          record_path,
          resolved_root,
        )
        return
      }
      if !has_schedule_seed {
        abort(
          "dst-one requires --schedule-seed <U64> (pass --help for usage)",
        )
      }
      run_dst_one_cmd(
        schedule_seed, mutant, effective_dst_out, record_path, resolved_root,
      )
    }
    "dst-mutant" => {
      let count = if schedules_set { schedules } else { 500 }
      run_dst_mutant_cmd(
        count, dst_seed, mutant, effective_dst_out, record_path, resolved_root,
      )
    }
    "dst-real" => {
      let count = if schedules_set { schedules } else { 2 }
      run_dst_real_cmd(count, dst_seed, moon_bin, work_dir, effective_dst_out)
    }
    "fleet" => run_fleet_cmd(effective_fleet_out, lock_path)
    "all" => {
      run_conformance_cmd(trace_dir)
      run_dst_cmd(schedules, dst_seed, dst_out, "", resolved_root)
      run_fleet_cmd(fleet_out, lock_path)
    }
    _ => {
      print_help()
      abort("unknown subcommand: \{mode}")
    }
  }
}
