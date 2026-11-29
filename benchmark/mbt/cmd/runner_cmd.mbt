///|
/// Paired A-G Benchmark Suite Runner (`run-bench` subcommand).
/// Executes exact `6 live arms x 9 tasks x 3 workloads x 5 independent seeds = 810` trials
/// plus 6 single-factor ablations, task-clustered paired bootstrap CIs, analytical fleet model,
/// and deterministic `benchmark-results.json` + `BENCHMARK-REPORT.md` output.

///|
pub fn run_benchmark_cli(
  app_dir : String,
  workspace_dir : String,
  scratch_parent : String,
  out_json_path : String,
  out_md_path : String,
  n_seeds : Int,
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
    run_dir,
    run_id,
    out_json_path,
    out_md_path,
    n_seeds,
    n_boot,
    master_seed,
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
  run_dir : String,
  run_id : String,
  out_json_path : String,
  out_md_path : String,
  n_seeds : Int,
  n_boot : Int,
  master_seed : Int,
) -> Int {
  let base = match measure_baseline(app_dir, workspace_dir, run_dir, run_id) {
    Ok(b) => b
    Err(e) => {
      println("ERROR: measure_baseline failed: " + e)
      return 1
    }
  }

  let seeds : Array[Int] = []
  for i = 0; i < n_seeds; i = i + 1 {
    seeds.push(master_seed + i * 97)
  }
  let live_arms = @bench.live_measured_arms()
  let tasks = @bench.benchmark_tasks()
  let wls = @bench.workloads()

  // Verify formal proof kernel agreement for canonical 6x9x3x5 = 810 trials
  let expected_trials = @proofs.trial_count(live_arms.length(), tasks.length(), wls.length(), n_seeds)

  let arm_obs : Map[String, Array[@bench.TaskObservation]] = Map([])
  for arm in live_arms {
    arm_obs[arm] = []
  }

  // Independent live measurement for every (workload, task, seed, arm) — zero cross-seed memoization!
  for wl in wls {
    for task in tasks {
      for seed in seeds {
        for arm in live_arms {
          let obs = run_single_observation(arm, wl, task, seed, base)
          match arm_obs.get(arm) {
            Some(arr) => arr.push(obs)
            None => ()
          }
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

  let workload_breakdowns : Array[(String, Array[(String, @bench.ArmSummary)])] = []
  let wl_boot = if n_boot < 1000 { n_boot } else { 1000 }
  for wl in wls {
    let wl_arms : Array[(String, @bench.ArmSummary)] = []
    for arm in live_arms {
      let filtered : Array[@bench.TaskObservation] = []
      match arm_obs.get(arm) {
        Some(all_o) =>
          for o in all_o {
            if o.workload == wl {
              filtered.push(o)
            }
          }
        None => ()
      }
      wl_arms.push((arm, @bench.summarize_arm(arm, filtered, n_boot=wl_boot, seed=master_seed)))
    }
    workload_breakdowns.push((wl, wl_arms))
  }

  let contrast_specs : Array[(String, String, String)] = [
    ("moon_ide_vs_ripgrep", "B", "A"),
    ("sqlite_fact_store_vs_moon_ide", "C", "B"),
    ("context_packs_vs_raw_fact_store", "D", "C"),
    ("graphify_knowledge_vs_context_packs", "E", "D"),
    ("full_stack_vs_context_packs", "G", "D"),
    ("full_stack_vs_ripgrep", "G", "A"),
  ]
  let measured_contrasts : Array[@bench.MeasuredRetrievalContrast] = []
  let sensitivity_decisions : Array[@bench.LayerDecision] = []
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
    let dec = @bench.evaluate_sec20_decision_rule(cs.0, cs.1, cs.2, ow, owo, n_boot=n_boot, seed=master_seed) catch {
      _ => {
        println("ERROR: decision rule failed for " + cs.0)
        return 1
      }
    }
    sensitivity_decisions.push(dec)
  }
  // Arm F honestly labeled NOT_MEASURED_OFFLINE
  sensitivity_decisions.push(
    @bench.offline_arm_f_decision(base.neo4j_reason, base.ogs_cypher_export_ms, base.ogs_cypher_bytes),
  )

  // Single-factor ablations
  let ablation_results : Array[@bench.AblationReportEntry] = []
  for ab in @bench.ablations() {
    let abl_obs : Array[@bench.TaskObservation] = []
    for wl in wls {
      for task in tasks {
        for seed in seeds {
          abl_obs.push(run_single_observation(ab.reference_arm, wl, task, seed, base, ablation=Some(ab.name)))
        }
      }
    }
    let abl_summary = @bench.summarize_arm(ab.reference_arm + ":" + ab.name, abl_obs, n_boot=n_boot, seed=master_seed)
    let ref_obs = match arm_obs.get(ab.reference_arm) { Some(a) => a; None => [] }
    let abl_dec = @bench.evaluate_sec20_decision_rule(
      "ablation:" + ab.name,
      ab.reference_arm,
      ab.reference_arm + "-" + ab.name,
      ref_obs,
      abl_obs,
      n_boot=n_boot,
      seed=master_seed,
    ) catch {
      _ => {
        println("ERROR: ablation decision failed for " + ab.name)
        return 1
      }
    }
    ablation_results.push({
      ablation: ab.name,
      reference_arm: ab.reference_arm,
      description: ab.description,
      ablated_summary: abl_summary,
      sensitivity_decision: abl_dec,
    })
  }

  let fleet_model = @bench.simulate_fleet_sensitivity_model(
    base.full_check_ms,
    base.full_test_ms,
    base.per_package_test_ms,
    seed=master_seed,
  )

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

  let full_report : @bench.BenchmarkFullReport = {
    repo_content_digest: base.repo_digest,
    toolchain_digest: base.toolchain_digest,
    tool_versions: base.tool_versions,
    master_seed,
    n_seeds,
    n_tasks: tasks.length(),
    n_workloads: wls.length(),
    n_boot,
    baseline: base.to_report(),
    arm_summaries,
    workload_breakdowns,
    measured_contrasts,
    sensitivity_decisions,
    ablations: ablation_results,
    fleet_model,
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
    let cpa = match s.cost_per_accepted_cents {
      Some(v) => @bench.format_fixed(v, 2) + "c"
      None => "null"
    }
    println(
      "  Arm " + pair.0 + ": [LIVE] bytes=" + @bench.format_fixed(s.mean_retrieval_payload_bytes, 1) +
      " ret_ms=" + @bench.format_fixed(s.mean_retrieval_wall_ms, 3) +
      " P=" + @bench.format_fixed(s.retrieval_precision, 3) +
      " R=" + @bench.format_fixed(s.retrieval_recall, 3) +
      " | [EST] tok=" + @bench.format_fixed(s.mean_retrieval_estimated_tokens, 1) +
      " | [MODEL] cost/acc=" + cpa,
    )
  }
  println(
    "  Arm F: NOT_MEASURED_OFFLINE (probe=" + base.neo4j_status +
    ", live_queries=0, live Cypher export=" + @bench.format_fixed(base.ogs_cypher_export_ms, 2) +
    "ms, " + base.ogs_cypher_bytes.to_string() + "B)",
  )
  println("Sensitivity Model Contrasts (task-clustered 95% CI):")
  for d in sensitivity_decisions {
    if d.provenance == "NOT_MEASURED_OFFLINE" {
      println("  " + d.layer_name + ": NOT_MEASURED_OFFLINE")
    } else {
      println(
        "  " + d.layer_name + " (" + d.arm_with + " vs " + d.arm_without + "): " + d.decision +
        " | delta=" + @bench.json_opt_double(d.delta_cents) + "c CI95_cl=[" +
        @bench.json_opt_double(d.ci_low_cents) + ", " + @bench.json_opt_double(d.ci_high_cents) + "]",
      )
    }
  }
  0
}
