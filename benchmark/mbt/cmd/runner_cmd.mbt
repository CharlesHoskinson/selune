///|
/// Paired A-E Measured Retrieval + Prepared-Plan Live CLI Landing Arm (B3) Benchmark Runner (`run-bench`).
/// Executes 45 unique live `(arm, task)` retrievals (`5 live arms A-E x 9 tasks`) repeated
/// `n_repeats` times (default 5 => 225 live timed retrieval observations, 45 per arm),
/// computes task-clustered paired bootstrap 95% CIs on measured retrieval deltas,
/// runs the Prepared-Plan Live CLI Landing Arm (B3) over all 9 canonical LedgerFlow tasks + 1 stale-read
/// negative control, and writes `benchmark-results.json` + `BENCHMARK-REPORT.md`.

///|
pub fn run_benchmark_cli(
  app_dir : String,
  workspace_dir : String,
  scratch_parent : String,
  out_json_path : String,
  out_md_path : String,
  n_repeats : Int,
  n_boot : Int,
  master_seed : Int,
  keep_scratch : Bool,
) -> Int {
  let abs_app = host_realpath(app_dir)
  let abs_ws = host_realpath(workspace_dir)
  let _ = host_mkdir_p(scratch_parent)
  let run_dir = match host_mkdtemp_in(scratch_parent, "selune-bench-") {
    Some(d) => d
    None => {
      println("ERROR: failed to create private scratch dir inside " + scratch_parent)
      return 1
    }
  }
  let run_id = match run_dir.rev_find("/") {
    Some(i) => run_dir.clamped_view(start=i + 1).to_owned()
    None => run_dir
  }

  let rc = run_benchmark_inner(
    abs_app,
    abs_ws,
    scratch_parent,
    run_dir,
    run_id,
    out_json_path,
    out_md_path,
    n_repeats,
    n_boot,
    master_seed,
    keep_scratch,
  )
  if !keep_scratch && host_is_dir(run_dir) {
    let _ = host_rm_rf(run_dir)
  }
  rc
}

///|
fn run_benchmark_inner(
  app_dir : String,
  workspace_dir : String,
  scratch_parent : String,
  run_dir : String,
  run_id : String,
  out_json_path : String,
  out_md_path : String,
  n_repeats : Int,
  n_boot : Int,
  master_seed : Int,
  keep_scratch : Bool,
) -> Int {
  let base = match measure_baseline(app_dir, workspace_dir, run_dir, run_id) {
    Ok(b) => b
    Err(e) => {
      println("ERROR: measure_baseline failed: " + e)
      return 1
    }
  }

  let live_arms = @bench.live_measured_arms()
  let tasks = @bench.benchmark_tasks()
  let expected_trials = @proofs.trial_count(live_arms.length(), tasks.length(), n_repeats)

  let arm_obs : Map[String, Array[@bench.TaskObservation]] = Map([])
  for arm in live_arms {
    arm_obs[arm] = []
  }

  // Independent live measurement for every (task, repeat, arm) across Arms A-E
  for task in tasks {
    for rep_idx = 1; rep_idx <= n_repeats; rep_idx = rep_idx + 1 {
      for arm in live_arms {
        let obs = run_single_observation(arm, task, rep_idx, base)
        match arm_obs.get(arm) {
          Some(arr) => arr.push(obs)
          None => ()
        }
      }
    }
  }

  let arm_summaries : Array[(String, @bench.ArmSummary)] = []
  for arm in live_arms {
    let obs_list = match arm_obs.get(arm) {
      Some(a) => a
      None => []
    }
    arm_summaries.push((arm, @bench.summarize_arm(arm, obs_list, n_boot=n_boot, seed=master_seed)))
  }

  let contrast_specs : Array[(String, String, String)] = [
    ("moon_ide_vs_ripgrep", "B", "A"),
    ("sqlite_graph_adapter_vs_moon_ide", "C", "B"),
    ("context_packs_vs_sqlite_graph_adapter", "D", "C"),
    ("knowledge_layer_vs_context_packs", "E", "D"),
    ("context_packs_vs_ripgrep", "D", "A"),
    ("knowledge_layer_vs_ripgrep", "E", "A"),
  ]
  let measured_contrasts : Array[@bench.MeasuredRetrievalContrast] = []
  for cs in contrast_specs {
    let ow = match arm_obs.get(cs.1) { Some(a) => a; None => [] }
    let owo = match arm_obs.get(cs.2) { Some(a) => a; None => [] }
    let mc = @bench.compare_measured_retrieval(cs.0, cs.1, cs.2, ow, owo, n_boot=n_boot, seed=master_seed) catch {
      _ => {
        println("ERROR: strict pair contrast failed for " + cs.0)
        return 1
      }
    }
    measured_contrasts.push(mc)
  }

  let raw_trials : Array[@bench.TaskObservation] = []
  for arm in live_arms {
    match arm_obs.get(arm) {
      Some(arr) =>
        for o in arr {
          raw_trials.push(o)
        }
      None => ()
    }
  }
  if raw_trials.length() != expected_trials {
    println("ERROR: raw_trials mismatch: got " + raw_trials.length().to_string() + ", expected " + expected_trials.to_string())
    return 1
  }

  // Live End-to-End Landing Arm (B3) via compiled native `agentic` CLI
  let live_landing = match run_live_landing_suite(app_dir, workspace_dir, scratch_parent, keep_scratch) {
    Ok(ll) => ll
    Err(e) => {
      println("ERROR: B3 live-landing arm failed: " + e)
      return 1
    }
  }

  // Arms C, D, E all query the SQLite Graph Adapter via live WITH RECURSIVE CTE
  let cte_live_count = (match arm_obs.get("C") { Some(a) => a.length(); None => 0 }) +
    (match arm_obs.get("D") { Some(a) => a.length(); None => 0 }) +
    (match arm_obs.get("E") { Some(a) => a.length(); None => 0 })

  let full_report : @bench.BenchmarkFullReport = {
    repo_content_digest: base.repo_digest,
    toolchain_digest: base.toolchain_digest,
    tool_versions: base.tool_versions,
    master_seed,
    n_repeats,
    n_tasks: tasks.length(),
    n_boot,
    baseline: base.to_report(graph_adapter_live_queries=cte_live_count),
    arm_summaries,
    measured_contrasts,
    live_landing,
    raw_trials,
  }

  let json_text = @bench.benchmark_report_to_json(full_report)
  let md_text = @bench.benchmark_report_to_markdown(full_report)
  if !host_write_text(out_json_path, json_text) {
    println("ERROR: failed to write " + out_json_path)
    return 1
  }
  if !host_write_text(out_md_path, md_text) {
    println("ERROR: failed to write " + out_md_path)
    return 1
  }
  let digest = truncate_str(@bench.sha256_utf8_hex(json_text), 16)
  println(
    "Benchmark complete -> " + out_json_path + " & " + out_md_path +
    " (sha256:" + digest + ", raw_trials=" + raw_trials.length().to_string() + ")",
  )
  for pair in arm_summaries {
    let s = pair.1
    println(
      "  Arm " + pair.0 + ": [LIVE] bytes=" + @bench.format_fixed(s.mean_retrieval_payload_bytes, 1) +
      " ret_ms=" + @bench.format_fixed(s.mean_retrieval_wall_ms, 3) +
      " P=" + @bench.format_fixed(s.retrieval_precision, 3) +
      " R=" + @bench.format_fixed(s.retrieval_recall, 3) +
      " missed=" + @bench.format_fixed(s.mean_missed_dependencies, 2) +
      " | [EST] tok=" + @bench.format_fixed(s.mean_retrieval_estimated_tokens, 1),
    )
  }
  println(
    "  Prepared-Plan Live CLI Landing Arm (B3): landed=" +
    live_landing.landed_tasks.to_string() +
    "/" +
    live_landing.attempted_tasks.to_string() +
    " (" +
    @bench.format_fixed(live_landing.land_rate * 100.0, 1) +
    "%), negative_control_rejected=" +
    (if live_landing.negative_control_rejected { "true" } else { "false" }) +
    " (propose_ok=" +
    (if live_landing.negative_control.propose_ok { "true" } else { "false" }) +
    ", conflict_reason=" +
    live_landing.negative_control.conflict_reason +
    ", head_unchanged=" +
    (if live_landing.negative_control.head_unchanged { "true" } else { "false" }) +
    "), mean_ctx=" +
    @bench.format_fixed(live_landing.mean_context_bytes, 1) +
    "B (~" +
    @bench.format_fixed(live_landing.mean_estimated_tokens, 1) +
    " tok), mean_wall=" +
    @bench.format_fixed(live_landing.mean_total_wall_ms, 1) +
    "ms",
  )
  if live_landing.landed_tasks == live_landing.attempted_tasks && live_landing.negative_control_rejected {
    0
  } else {
    1
  }
}
