///|
/// Deterministic JSON (`moonbit-benchmark-results/3`) and Markdown (`BENCHMARK-REPORT.md`)
/// report generators for the Sec 20 paired A-G benchmark.

///|
#derive(Eq, Debug)
pub(all) struct BaselineTelemetryReport {
  full_check_ms : Double
  full_test_ms : Double
  per_package_test_ms : Map[String, Double]
  fact_index_build_ms : Double
  fact_incremental_update_ms : Double
  fact_db_bytes : Int
  ogs_cypher_export_ms : Double
  ogs_cypher_bytes : Int
  neo4j_live_available : Bool
  neo4j_probe_status : String
  neo4j_reason : String
  knowledge_graphify_build_ms : Double
  knowledge_graphify_bytes : Int
  shared_prefix_bytes : Int
  shared_prefix_estimated_tokens : Int
  code_facts_count : Int
  compiler_edges_count : Int
  parser_edges_count : Int
  doc_nodes_count : Int
  graphify_describes_edges : Int
}

///|
#derive(Eq, Debug)
pub(all) struct AblationReportEntry {
  ablation : String
  reference_arm : String
  description : String
  ablated_summary : ArmSummary
  sensitivity_decision : LayerDecision
}

///|
#derive(Eq, Debug)
pub(all) struct BenchmarkFullReport {
  repo_content_digest : String
  toolchain_digest : String
  tool_versions : Array[(String, String)]
  master_seed : Int
  n_seeds : Int
  n_tasks : Int
  n_workloads : Int
  n_boot : Int
  baseline : BaselineTelemetryReport
  arm_summaries : Array[(String, ArmSummary)]
  workload_breakdowns : Array[(String, Array[(String, ArmSummary)])]
  measured_contrasts : Array[MeasuredRetrievalContrast]
  sensitivity_decisions : Array[LayerDecision]
  ablations : Array[AblationReportEntry]
  fleet_model : FleetSensitivityReport
  raw_trials : Array[TaskObservation]
}

///|
pub fn arm_summary_to_json(s : ArmSummary) -> String {
  "{" +
  "\"arm\":" + json_escape(s.arm) + "," +
  "\"n_observations\":" + s.n_observations.to_string() + "," +
  "\"n_task_clusters\":" + s.n_task_clusters.to_string() + "," +
  "\"measured_live\":{" +
  "\"provenance\":\"MEASURED_LIVE\"," +
  "\"mean_retrieval_payload_bytes\":" + s.mean_retrieval_payload_bytes.to_string() + "," +
  "\"mean_retrieval_payload_bytes_ci95\":[" + s.mean_retrieval_payload_bytes_ci95_low.to_string() + "," + s.mean_retrieval_payload_bytes_ci95_high.to_string() + "]," +
  "\"mean_shared_prefix_bytes\":" + s.mean_shared_prefix_bytes.to_string() + "," +
  "\"mean_retrieval_wall_ms\":" + s.mean_retrieval_wall_ms.to_string() + "," +
  "\"mean_retrieval_wall_ms_ci95\":[" + s.mean_retrieval_wall_ms_ci95_low.to_string() + "," + s.mean_retrieval_wall_ms_ci95_high.to_string() + "]," +
  "\"mean_retrieval_cpu_ms\":" + s.mean_retrieval_cpu_ms.to_string() + "," +
  "\"mean_index_amortized_ms\":" + s.mean_index_amortized_ms.to_string() + "," +
  "\"mean_storage_bytes\":" + s.mean_storage_bytes.to_string() + "," +
  "\"retrieval_precision\":" + s.retrieval_precision.to_string() + "," +
  "\"retrieval_recall\":" + s.retrieval_recall.to_string() + "," +
  "\"retrieval_f1\":" + s.retrieval_f1.to_string() + "," +
  "\"total_missed_dependencies\":" + s.total_missed_dependencies.to_string() +
  "}," +
  "\"estimated_from_bytes\":{" +
  "\"provenance\":\"ESTIMATED_FROM_BYTES\"," +
  "\"bytes_per_token_heuristic\":" + bytes_per_token_heuristic.to_string() + "," +
  "\"mean_retrieval_estimated_tokens\":" + s.mean_retrieval_estimated_tokens.to_string() + "," +
  "\"mean_retrieval_estimated_tokens_ci95\":[" + s.mean_retrieval_estimated_tokens_ci95_low.to_string() + "," + s.mean_retrieval_estimated_tokens_ci95_high.to_string() + "]," +
  "\"mean_shared_prefix_estimated_tokens\":" + s.mean_shared_prefix_estimated_tokens.to_string() +
  "}," +
  "\"sensitivity_model\":{" +
  "\"provenance\":\"SENSITIVITY_MODEL\"," +
  "\"assumed_prompt_cache_policy\":\"cold_repo=0%_prefix_hit; warm_repeated/high_source_churn=100%_shared_prefix_hit\"," +
  "\"mean_assumed_uncached_input_tokens\":" + s.mean_assumed_uncached_input_tokens.to_string() + "," +
  "\"mean_assumed_cached_prefix_tokens\":" + s.mean_assumed_cached_prefix_tokens.to_string() + "," +
  "\"cost_per_accepted_cents\":" + json_opt_double(s.cost_per_accepted_cents) + "," +
  "\"cost_per_accepted_ci95_clustered\":[" + json_opt_double(s.cost_per_accepted_ci95_low) + "," + json_opt_double(s.cost_per_accepted_ci95_high) + "]," +
  "\"undefined_resamples\":" + s.undefined_resamples.to_string() + "," +
  "\"mean_total_tokens_incl_retries\":" + s.mean_total_tokens_incl_retries.to_string() + "," +
  "\"mean_total_wall_ms\":" + s.mean_total_wall_ms.to_string() + "," +
  "\"mean_human_review_min\":" + s.mean_human_review_min.to_string() + "," +
  "\"validated_accepted_rate\":" + s.validated_accepted_rate.to_string() + "," +
  "\"total_regressions\":" + s.total_regressions.to_string() + "," +
  "\"cache_hit_rate\":" + s.cache_hit_rate.to_string() + "," +
  "\"clean_replay_count\":" + s.clean_replay_count.to_string() + "," +
  "\"raw_merge_conflict_count\":" + s.raw_merge_conflict_count.to_string() +
  "}}"
}

///|
pub fn arm_f_offline_to_json(base : BaselineTelemetryReport) -> String {
  "{" +
  "\"arm\":\"F\"," +
  "\"status\":\"NOT_MEASURED_OFFLINE\"," +
  "\"probe_status\":" + json_escape(base.neo4j_probe_status) + "," +
  "\"provenance\":\"NOT_MEASURED_OFFLINE\"," +
  "\"live_queries_executed\":0," +
  "\"reason\":" + json_escape(base.neo4j_reason) + "," +
  "\"measured_live_cypher_export\":{" +
  "\"provenance\":\"MEASURED_LIVE\"," +
  "\"ogs_cypher_export_ms\":" + round_digits(base.ogs_cypher_export_ms, 2).to_string() + "," +
  "\"ogs_cypher_bytes\":" + base.ogs_cypher_bytes.to_string() +
  "}}"
}

///|
pub fn measured_contrast_to_json(c : MeasuredRetrievalContrast) -> String {
  "{" +
  "\"contrast_name\":" + json_escape(c.contrast_name) + "," +
  "\"arm_with\":" + json_escape(c.arm_with) + "," +
  "\"arm_without\":" + json_escape(c.arm_without) + "," +
  "\"provenance\":" + json_escape(c.provenance) + "," +
  "\"payload_bytes_with\":" + c.payload_bytes_with.to_string() + "," +
  "\"payload_bytes_without\":" + c.payload_bytes_without.to_string() + "," +
  "\"delta_payload_bytes\":" + c.delta_payload_bytes.to_string() + "," +
  "\"delta_payload_bytes_ci95_clustered\":[" + json_opt_double(c.delta_payload_bytes_ci95_low) + "," + json_opt_double(c.delta_payload_bytes_ci95_high) + "]," +
  "\"estimated_tokens_provenance\":" + json_escape(c.estimated_tokens_provenance) + "," +
  "\"estimated_tokens_with\":" + c.estimated_tokens_with.to_string() + "," +
  "\"estimated_tokens_without\":" + c.estimated_tokens_without.to_string() + "," +
  "\"delta_estimated_tokens\":" + c.delta_estimated_tokens.to_string() + "," +
  "\"delta_estimated_tokens_ci95_clustered\":[" + json_opt_double(c.delta_estimated_tokens_ci95_low) + "," + json_opt_double(c.delta_estimated_tokens_ci95_high) + "]," +
  "\"wall_ms_with\":" + c.wall_ms_with.to_string() + "," +
  "\"wall_ms_without\":" + c.wall_ms_without.to_string() + "," +
  "\"delta_wall_ms\":" + c.delta_wall_ms.to_string() + "," +
  "\"delta_wall_ms_ci95_clustered\":[" + json_opt_double(c.delta_wall_ms_ci95_low) + "," + json_opt_double(c.delta_wall_ms_ci95_high) + "]," +
  "\"recall_with\":" + c.recall_with.to_string() + "," +
  "\"recall_without\":" + c.recall_without.to_string() + "," +
  "\"delta_recall\":" + c.delta_recall.to_string() + "," +
  "\"delta_recall_ci95_clustered\":[" + json_opt_double(c.delta_recall_ci95_low) + "," + json_opt_double(c.delta_recall_ci95_high) + "]," +
  "\"precision_with\":" + c.precision_with.to_string() + "," +
  "\"precision_without\":" + c.precision_without.to_string() + "," +
  "\"delta_precision\":" + c.delta_precision.to_string() +
  "}"
}

///|
pub fn decision_to_json(d : LayerDecision) -> String {
  if d.provenance == "NOT_MEASURED_OFFLINE" {
    return "{" +
      "\"layer_name\":" + json_escape(d.layer_name) + "," +
      "\"arm_with\":" + json_escape(d.arm_with) + "," +
      "\"arm_without\":" + json_escape(d.arm_without) + "," +
      "\"provenance\":\"NOT_MEASURED_OFFLINE\"," +
      "\"decision\":\"NOT_MEASURED_OFFLINE\"," +
      "\"live_queries_executed\":0," +
      "\"rationale\":" + json_escape(d.rationale) +
      "}"
  }
  let sens_sb = StringBuilder()
  sens_sb.write_char('{')
  for i = 0; i < d.sensitivity.length(); i = i + 1 {
    if i > 0 {
      sens_sb.write_char(',')
    }
    sens_sb.write_string(json_escape(d.sensitivity[i].0) + ":" + json_escape(d.sensitivity[i].1))
  }
  sens_sb.write_char('}')
  "{" +
  "\"layer_name\":" + json_escape(d.layer_name) + "," +
  "\"arm_with\":" + json_escape(d.arm_with) + "," +
  "\"arm_without\":" + json_escape(d.arm_without) + "," +
  "\"provenance\":" + json_escape(d.provenance) + "," +
  "\"cost_with_cents\":" + json_opt_double(d.cost_with_cents) + "," +
  "\"cost_without_cents\":" + json_opt_double(d.cost_without_cents) + "," +
  "\"delta_cents\":" + json_opt_double(d.delta_cents) + "," +
  "\"pct_change\":" + json_opt_double(d.pct_change) + "," +
  "\"ci_low_cents\":" + json_opt_double(d.ci_low_cents) + "," +
  "\"ci_high_cents\":" + json_opt_double(d.ci_high_cents) + "," +
  "\"undefined_resamples\":" + d.undefined_resamples.to_string() + "," +
  "\"clustered_by\":" + json_escape(d.clustered_by) + "," +
  "\"n_clusters\":" + d.n_clusters.to_string() + "," +
  "\"accepted_rate_with\":" + d.accepted_rate_with.to_string() + "," +
  "\"accepted_rate_without\":" + d.accepted_rate_without.to_string() + "," +
  "\"decision\":" + json_escape(d.decision) + "," +
  "\"rationale\":" + json_escape(d.rationale) + "," +
  "\"sensitivity\":" + sens_sb.to_string() +
  "}"
}

///|
pub fn observation_to_json(o : TaskObservation) -> String {
  "{" +
  "\"arm\":" + json_escape(o.arm) + "," +
  "\"workload\":" + json_escape(o.workload) + "," +
  "\"task_id\":" + json_escape(o.task_id) + "," +
  "\"task_kind\":" + json_escape(o.task_kind) + "," +
  "\"seed\":" + o.seed.to_string() + "," +
  "\"repo_digest\":" + json_escape(o.repo_digest) + "," +
  "\"retrieval_payload_bytes\":" + o.retrieval_payload_bytes.to_string() + "," +
  "\"retrieval_shared_prefix_bytes\":" + o.retrieval_shared_prefix_bytes.to_string() + "," +
  "\"retrieval_wall_ms\":" + o.retrieval_wall_ms.to_string() + "," +
  "\"retrieval_cpu_ms\":" + o.retrieval_cpu_ms.to_string() + "," +
  "\"index_amortized_ms\":" + o.index_amortized_ms.to_string() + "," +
  "\"storage_bytes\":" + o.storage_bytes.to_string() + "," +
  "\"retrieval_precision\":" + o.retrieval_precision.to_string() + "," +
  "\"retrieval_recall\":" + o.retrieval_recall.to_string() + "," +
  "\"missed_dependencies\":" + o.missed_dependencies.to_string() + "," +
  "\"retrieved_items_count\":" + o.retrieved_items_count.to_string() + "," +
  "\"retrieval_estimated_tokens\":" + o.retrieval_estimated_tokens.to_string() + "," +
  "\"shared_prefix_estimated_tokens\":" + o.shared_prefix_estimated_tokens.to_string() + "," +
  "\"modeled_assumed_uncached_input_tokens\":" + o.modeled_assumed_uncached_input_tokens.to_string() + "," +
  "\"modeled_assumed_cached_prefix_tokens\":" + o.modeled_assumed_cached_prefix_tokens.to_string() + "," +
  "\"output_and_retry_tokens\":" + o.output_and_retry_tokens.to_string() + "," +
  "\"pack_gen_tokens\":" + o.pack_gen_tokens.to_string() + "," +
  "\"validation_wall_ms\":" + o.validation_wall_ms.to_string() + "," +
  "\"validation_cpu_ms\":" + o.validation_cpu_ms.to_string() + "," +
  "\"human_review_minutes\":" + o.human_review_minutes.to_string() + "," +
  "\"retries\":" + o.retries.to_string() + "," +
  "\"accepted\":" + (if o.accepted { "true" } else { "false" }) + "," +
  "\"hidden_tests_passed\":" + (if o.hidden_tests_passed { "true" } else { "false" }) + "," +
  "\"regressions\":" + o.regressions.to_string() + "," +
  "\"cache_hits\":" + o.cache_hits.to_string() + "," +
  "\"cache_lookups\":" + o.cache_lookups.to_string() + "," +
  "\"replayed_cleanly\":" + (if o.replayed_cleanly { "true" } else { "false" }) + "," +
  "\"raw_merge_conflict\":" + (if o.raw_merge_conflict { "true" } else { "false" }) +
  "}"
}

///|
fn fleet_point_to_json(fp : FleetPoint) -> String {
  let sb = StringBuilder()
  sb.write_string("{\"agents\":")
  sb.write_string(fp.agents.to_string())
  match fp.batch_size {
    Some(b) => sb.write_string(",\"batch_size\":" + b.to_string())
    None => ()
  }
  sb.write_string(",\"candidates_submitted\":" + fp.candidates_submitted.to_string())
  sb.write_string(",\"commits_landed\":" + fp.commits_landed.to_string())
  match fp.semantic_replays {
    Some(r) => sb.write_string(",\"semantic_replays\":" + r.to_string())
    None => ()
  }
  sb.write_string(",\"commits_per_hour\":" + fp.commits_per_hour.to_string())
  sb.write_string(",\"abort_rate\":" + fp.abort_rate.to_string())
  sb.write_string(",\"wasted_compute_ratio\":" + fp.wasted_compute_ratio.to_string())
  sb.write_string(",\"queue_latency_p50_ms\":" + fp.queue_latency_p50_ms.to_string())
  sb.write_string(",\"queue_latency_p95_ms\":" + fp.queue_latency_p95_ms.to_string())
  sb.write_string(",\"cache_hit_rate\":" + fp.cache_hit_rate.to_string())
  sb.write_char('}')
  sb.to_string()
}

///|
/// Serialize full benchmark report to deterministic JSON (`schema: "moonbit-benchmark-results/3"`).
pub fn benchmark_report_to_json(r : BenchmarkFullReport) -> String {
  let sb = StringBuilder()
  sb.write_string("{\n")
  sb.write_string("  \"schema\": \"moonbit-benchmark-results/3\",\n")
  sb.write_string("  \"runner_implementation\": \"pure-moonbit-1.0-rc1-native\",\n")
  sb.write_string("  \"repo_content_digest\": " + json_escape(r.repo_content_digest) + ",\n")
  sb.write_string("  \"toolchain_digest\": " + json_escape(r.toolchain_digest) + ",\n")

  // tool_versions
  sb.write_string("  \"resolved_tool_versions\": {")
  for i = 0; i < r.tool_versions.length(); i = i + 1 {
    if i > 0 {
      sb.write_string(", ")
    }
    sb.write_string(json_escape(r.tool_versions[i].0) + ": " + json_escape(r.tool_versions[i].1))
  }
  sb.write_string("},\n")

  sb.write_string("  \"master_seed\": " + r.master_seed.to_string() + ",\n")
  sb.write_string("  \"seed_derivation\": \"sha256_64bit_process_independent\",\n")
  sb.write_string("  \"independent_seed_retrieval_timing\": true,\n")
  sb.write_string("  \"n_seeds_per_task_workload\": " + r.n_seeds.to_string() + ",\n")
  sb.write_string("  \"n_tasks\": " + r.n_tasks.to_string() + ",\n")
  sb.write_string("  \"n_workloads\": " + r.n_workloads.to_string() + ",\n")
  sb.write_string("  \"total_paired_observations_per_arm\": " + (r.n_tasks * r.n_workloads * r.n_seeds).to_string() + ",\n")
  sb.write_string("  \"total_raw_trials\": " + r.raw_trials.length().to_string() + ",\n")
  sb.write_string("  \"bootstrap_resamples\": " + r.n_boot.to_string() + ",\n")
  sb.write_string("  \"bootstrap_clustering\": \"task_id\",\n")

  // metric_provenance
  sb.write_string("  \"metric_provenance\": {")
  let mp = metric_provenance()
  for i = 0; i < mp.length(); i = i + 1 {
    if i > 0 {
      sb.write_string(", ")
    }
    sb.write_string(json_escape(mp[i].0) + ": " + json_escape(mp[i].1))
  }
  sb.write_string("},\n")

  let bal = CostWeights::balanced()
  sb.write_string(
    "  \"cost_weights_balanced\": {\"name\":\"balanced\",\"uncached_input_token_cents\":" +
    bal.uncached_input_token_cents.to_string() +
    ",\"cached_prefix_token_cents\":" +
    bal.cached_prefix_token_cents.to_string() +
    ",\"output_token_cents\":" +
    bal.output_token_cents.to_string() +
    ",\"compute_sec_cents\":" +
    bal.compute_sec_cents.to_string() +
    ",\"index_sec_cents\":" +
    bal.index_sec_cents.to_string() +
    ",\"storage_mib_cents\":" +
    bal.storage_mib_cents.to_string() +
    ",\"human_review_min_cents\":" +
    bal.human_review_min_cents.to_string() +
    "},\n",
  )

  // baseline_telemetry_measured_live
  let b = r.baseline
  let pkg_keys : Array[String] = []
  for k, _ in b.per_package_test_ms {
    pkg_keys.push(k)
  }
  pkg_keys.sort()
  let pkg_sb = StringBuilder()
  pkg_sb.write_char('{')
  for i = 0; i < pkg_keys.length(); i = i + 1 {
    if i > 0 {
      pkg_sb.write_char(',')
    }
    let v = match b.per_package_test_ms.get(pkg_keys[i]) {
      Some(x) => round_digits(x, 2)
      None => 0.0
    }
    pkg_sb.write_string(json_escape(pkg_keys[i]) + ":" + v.to_string())
  }
  pkg_sb.write_char('}')
  sb.write_string(
    "  \"baseline_telemetry_measured_live\": {" +
    "\"provenance\":\"MEASURED_LIVE\"," +
    "\"full_check_ms\":" + round_digits(b.full_check_ms, 2).to_string() + "," +
    "\"full_test_ms\":" + round_digits(b.full_test_ms, 2).to_string() + "," +
    "\"per_package_test_ms\":" + pkg_sb.to_string() + "," +
    "\"fact_index_build_ms\":" + round_digits(b.fact_index_build_ms, 2).to_string() + "," +
    "\"fact_incremental_update_ms\":" + round_digits(b.fact_incremental_update_ms, 2).to_string() + "," +
    "\"fact_db_bytes\":" + b.fact_db_bytes.to_string() + "," +
    "\"ogs_cypher_export_ms\":" + round_digits(b.ogs_cypher_export_ms, 2).to_string() + "," +
    "\"ogs_cypher_bytes\":" + b.ogs_cypher_bytes.to_string() + "," +
    "\"neo4j_live_available\":" + (if b.neo4j_live_available { "true" } else { "false" }) + "," +
    "\"neo4j_probe_status\":" + json_escape(b.neo4j_probe_status) + "," +
    "\"knowledge_graphify_build_ms\":" + round_digits(b.knowledge_graphify_build_ms, 2).to_string() + "," +
    "\"knowledge_graphify_bytes\":" + b.knowledge_graphify_bytes.to_string() + "," +
    "\"shared_prefix_bytes\":" + b.shared_prefix_bytes.to_string() + "," +
    "\"shared_prefix_estimated_tokens\":" + b.shared_prefix_estimated_tokens.to_string() + "," +
    "\"shared_prefix_estimated_tokens_provenance\":\"ESTIMATED_FROM_BYTES\"," +
    "\"code_facts_count\":" + b.code_facts_count.to_string() + "," +
    "\"compiler_edges_count\":" + b.compiler_edges_count.to_string() + "," +
    "\"parser_edges_count\":" + b.parser_edges_count.to_string() + "," +
    "\"doc_nodes_count\":" + b.doc_nodes_count.to_string() + "," +
    "\"graphify_describes_edges\":" + b.graphify_describes_edges.to_string() +
    "},\n",
  )

  // arm_summaries (A, B, C, D, E, G + honest Arm F NOT_MEASURED_OFFLINE)
  sb.write_string("  \"arm_summaries\": {\n")
  for i = 0; i < r.arm_summaries.length(); i = i + 1 {
    let pair = r.arm_summaries[i]
    sb.write_string("    " + json_escape(pair.0) + ": " + arm_summary_to_json(pair.1) + ",\n")
  }
  sb.write_string("    \"F\": " + arm_f_offline_to_json(r.baseline) + "\n")
  sb.write_string("  },\n")

  // workload_breakdowns
  sb.write_string("  \"workload_breakdowns\": {\n")
  for wi = 0; wi < r.workload_breakdowns.length(); wi = wi + 1 {
    let wl_pair = r.workload_breakdowns[wi]
    sb.write_string("    " + json_escape(wl_pair.0) + ": {")
    for ai = 0; ai < wl_pair.1.length(); ai = ai + 1 {
      if ai > 0 {
        sb.write_char(',')
      }
      sb.write_string(json_escape(wl_pair.1[ai].0) + ":" + arm_summary_to_json(wl_pair.1[ai].1))
    }
    sb.write_string(if wi + 1 < r.workload_breakdowns.length() { "},\n" } else { "}\n" })
  }
  sb.write_string("  },\n")

  // measured_retrieval_contrasts
  sb.write_string("  \"measured_retrieval_contrasts\": [\n")
  for i = 0; i < r.measured_contrasts.length(); i = i + 1 {
    sb.write_string("    " + measured_contrast_to_json(r.measured_contrasts[i]))
    sb.write_string(if i + 1 < r.measured_contrasts.length() { ",\n" } else { "\n" })
  }
  sb.write_string("  ],\n")

  // sensitivity_model_decisions
  sb.write_string("  \"sensitivity_model_decisions\": [\n")
  for i = 0; i < r.sensitivity_decisions.length(); i = i + 1 {
    sb.write_string("    " + decision_to_json(r.sensitivity_decisions[i]))
    sb.write_string(if i + 1 < r.sensitivity_decisions.length() { ",\n" } else { "\n" })
  }
  sb.write_string("  ],\n")

  // ablations
  sb.write_string("  \"ablations\": [\n")
  for i = 0; i < r.ablations.length(); i = i + 1 {
    let ab = r.ablations[i]
    sb.write_string(
      "    {\"ablation\":" +
      json_escape(ab.ablation) +
      ",\"reference_arm\":" +
      json_escape(ab.reference_arm) +
      ",\"description\":" +
      json_escape(ab.description) +
      ",\"ablated_summary\":" +
      arm_summary_to_json(ab.ablated_summary) +
      ",\"sensitivity_decision\":" +
      decision_to_json(ab.sensitivity_decision) +
      "}",
    )
    sb.write_string(if i + 1 < r.ablations.length() { ",\n" } else { "\n" })
  }
  sb.write_string("  ],\n")

  // fleet_sensitivity_model
  let fm = r.fleet_model
  sb.write_string("  \"fleet_sensitivity_model\": {\n")
  sb.write_string("    \"provenance\": \"SENSITIVITY_MODEL\",\n")
  sb.write_string(
    "    \"assumptions\": {\"package_seams\":" +
    fm.package_seams.to_string() +
    ",\"measured_full_val_s\":" +
    fm.measured_full_val_s.to_string() +
    ",\"measured_avg_pkg_val_s\":" +
    fm.measured_avg_pkg_val_s.to_string() +
    ",\"assumed_replay_success_rate\":" +
    fm.assumed_replay_success_rate.to_string() +
    "},\n",
  )
  sb.write_string("    \"serial_git_baseline\": [")
  for i = 0; i < fm.serial_git_baseline.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    sb.write_string(fleet_point_to_json(fm.serial_git_baseline[i]))
  }
  sb.write_string("],\n")
  sb.write_string("    \"arm_g_merge_queue\": [")
  for i = 0; i < fm.arm_g_merge_queue.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    sb.write_string(fleet_point_to_json(fm.arm_g_merge_queue[i]))
  }
  sb.write_string("]\n  },\n")

  // raw_paired_trials
  sb.write_string("  \"raw_paired_trials\": [\n")
  for i = 0; i < r.raw_trials.length(); i = i + 1 {
    sb.write_string("    " + observation_to_json(r.raw_trials[i]))
    sb.write_string(if i + 1 < r.raw_trials.length() { ",\n" } else { "\n" })
  }
  sb.write_string("  ]\n")
  sb.write_string("}\n")
  sb.to_string()
}

///|
/// Generate deterministic Markdown report (`BENCHMARK-REPORT.md`) with explicit provenance tags.
pub fn benchmark_report_to_markdown(r : BenchmarkFullReport) -> String {
  let sb = StringBuilder()
  sb.write_string("# Selûne Paired A–G Benchmark Report (Pure MoonBit 1.0 RC1 Native Harness)\n\n")
  sb.write_string("- **Schema**: `moonbit-benchmark-results/3`\n")
  sb.write_string("- **Raw Paired Trials**: **" + r.raw_trials.length().to_string() + "** (`6 live arms × " + r.n_tasks.to_string() + " tasks × " + r.n_workloads.to_string() + " workloads × " + r.n_seeds.to_string() + " independent seeds`)\n")
  sb.write_string("- **Repo Content Digest**: `" + r.repo_content_digest + "`\n")
  sb.write_string("- **Toolchain Digest**: `" + r.toolchain_digest + "`\n")
  sb.write_string("- **Bootstrap**: `B = " + r.n_boot.to_string() + "` task-clustered resamples (`clustered_by = task_id`), process-independent SHA-256 PRNG (`master_seed = " + r.master_seed.to_string() + "`)\n\n")

  sb.write_string("## 1. Strict Provenance Registry\n\n")
  sb.write_string("| Provenance Tag | Scope |\n|---|---|\n")
  sb.write_string("| `MEASURED_LIVE` | Live host tool timings, exact serialized UTF-8 payload & prefix bytes, retrieval precision/recall/F1, missed deps |\n")
  sb.write_string("| `ESTIMATED_FROM_BYTES` | Heuristic token counts derived mechanically from exact UTF-8 bytes at `3.7 B/tok` |\n")
  sb.write_string("| `SENSITIVITY_MODEL` | Analytical prompt-cache reuse, output/retry tokens, review time, cost/accepted, ablation verdicts, fleet model |\n")
  sb.write_string("| `NOT_MEASURED_OFFLINE` | Arm F live Neo4j Bolt/HTTP queries when no live Neo4j server is configured via `SELUNE_NEO4J_URI` |\n\n")

  let b = r.baseline
  sb.write_string("## 2. Live Host Baseline Telemetry (`MEASURED_LIVE`)\n\n")
  sb.write_string("| Signal | Value | Provenance |\n|---|---:|---|\n")
  sb.write_string("| `moon check` (full workspace) | `" + format_fixed(b.full_check_ms, 2) + " ms` | `MEASURED_LIVE` |\n")
  sb.write_string("| `moon test` (full workspace) | `" + format_fixed(b.full_test_ms, 2) + " ms` | `MEASURED_LIVE` |\n")
  sb.write_string("| SQLite fact index full build | `" + format_fixed(b.fact_index_build_ms, 2) + " ms` (" + b.code_facts_count.to_string() + " facts, " + b.compiler_edges_count.to_string() + " compiler edges, " + b.parser_edges_count.to_string() + " parser edges, " + b.fact_db_bytes.to_string() + " B) | `MEASURED_LIVE` |\n")
  sb.write_string("| SQLite incremental 1-package update | `" + format_fixed(b.fact_incremental_update_ms, 2) + " ms` | `MEASURED_LIVE` |\n")
  sb.write_string("| Context pack `shared_prefix` bytes | `" + b.shared_prefix_bytes.to_string() + " B` (~" + b.shared_prefix_estimated_tokens.to_string() + " est. tok) | `MEASURED_LIVE` / `ESTIMATED_FROM_BYTES` |\n")
  sb.write_string("| Non-code knowledge corpus build | `" + format_fixed(b.knowledge_graphify_build_ms, 2) + " ms` (" + b.doc_nodes_count.to_string() + " docs, " + b.graphify_describes_edges.to_string() + " DESCRIBES edges) | `MEASURED_LIVE` |\n")
  sb.write_string("| Neo4j Cypher projection export | `" + format_fixed(b.ogs_cypher_export_ms, 2) + " ms` (" + b.ogs_cypher_bytes.to_string() + " B) | `MEASURED_LIVE` |\n\n")

  sb.write_string("## 3. Arm Summaries (`MEASURED_LIVE`, `ESTIMATED_FROM_BYTES`, `SENSITIVITY_MODEL`)\n\n")
  sb.write_string("| Arm | Payload B (`MEASURED_LIVE`) | Ret ms (`MEASURED_LIVE`) | P / R / F1 (`MEASURED_LIVE`) | Est Tok (`ESTIMATED_FROM_BYTES`) | Cost/Acc c (`SENSITIVITY_MODEL`) | Status |\n")
  sb.write_string("|---|---:|---:|---|---:|---:|---|\n")
  for pair in r.arm_summaries {
    let s = pair.1
    let cpa_str = match s.cost_per_accepted_cents {
      Some(c) => format_fixed(c, 2) + "c"
      None => "null"
    }
    sb.write_string(
      "| **Arm " + pair.0 + "** | " +
      format_fixed(s.mean_retrieval_payload_bytes, 1) + " | " +
      format_fixed(s.mean_retrieval_wall_ms, 3) + " | " +
      format_fixed(s.retrieval_precision, 3) + " / " + format_fixed(s.retrieval_recall, 3) + " / " + format_fixed(s.retrieval_f1, 3) + " | " +
      format_fixed(s.mean_retrieval_estimated_tokens, 1) + " | " +
      cpa_str + " | `MEASURED_LIVE` |\n",
    )
  }
  sb.write_string("| **Arm F** | — | — | — | — | — | `NOT_MEASURED_OFFLINE` (`" + b.neo4j_probe_status + "`, 0 live queries) |\n\n")

  sb.write_string("## 4. Paired Retrieval Contrasts (`MEASURED_LIVE`)\n\n")
  sb.write_string("| Contrast | Delta Payload B (95% CI) | Delta Wall ms | Delta Recall |\n|---|---:|---:|---:|\n")
  for c in r.measured_contrasts {
    let ci_str = match (c.delta_payload_bytes_ci95_low, c.delta_payload_bytes_ci95_high) {
      (Some(lo), Some(hi)) => "[" + format_fixed(lo, 1) + ", " + format_fixed(hi, 1) + "]"
      _ => "[null, null]"
    }
    sb.write_string(
      "| `" + c.contrast_name + "` (" + c.arm_with + " vs " + c.arm_without + ") | " +
      format_fixed(c.delta_payload_bytes, 1) + " " + ci_str + " | " +
      format_fixed(c.delta_wall_ms, 3) + " | " +
      format_fixed(c.delta_recall, 4) + " |\n",
    )
  }
  sb.write_string("\n")

  sb.write_string("## 5. Sec 20 Decision Rule & Single-Factor Ablations (`SENSITIVITY_MODEL`)\n\n")
  sb.write_string("| Layer / Ablation | Contrast | Provenance | Verdict | Delta (95% Clustered CI) |\n|---|---|---|---|---|\n")
  for d in r.sensitivity_decisions {
    let d_str = match (d.delta_cents, d.ci_low_cents, d.ci_high_cents) {
      (Some(delta), Some(lo), Some(hi)) =>
        format_fixed(delta, 2) + "c [" + format_fixed(lo, 2) + "c, " + format_fixed(hi, 2) + "c]"
      _ => "N/A"
    }
    sb.write_string(
      "| `" + d.layer_name + "` | " + d.arm_with + " vs " + d.arm_without + " | `" + d.provenance + "` | **" + d.decision + "** | " + d_str + " |\n",
    )
  }
  for ab in r.ablations {
    let d = ab.sensitivity_decision
    let d_str = match (d.delta_cents, d.ci_low_cents, d.ci_high_cents) {
      (Some(delta), Some(lo), Some(hi)) =>
        format_fixed(delta, 2) + "c [" + format_fixed(lo, 2) + "c, " + format_fixed(hi, 2) + "c]"
      _ => "N/A"
    }
    sb.write_string(
      "| `ablation:" + ab.ablation + "` | " + d.arm_with + " vs " + d.arm_without + " | `" + d.provenance + "` | **" + d.decision + "** | " + d_str + " |\n",
    )
  }
  sb.write_string("\n")

  sb.write_string("## 6. Analytical Fleet Scaling (`SENSITIVITY_MODEL`)\n\n")
  sb.write_string("| Agents | Serial Git Commits/hr | Serial Abort Rate | Arm G Commits/hr | Arm G Abort Rate | Arm G Cache Hit Rate |\n|---:|---:|---:|---:|---:|---:|\n")
  for i = 0; i < r.fleet_model.serial_git_baseline.length(); i = i + 1 {
    let sp = r.fleet_model.serial_git_baseline[i]
    let gp = r.fleet_model.arm_g_merge_queue[i]
    sb.write_string(
      "| " + sp.agents.to_string() + " | " +
      format_fixed(sp.commits_per_hour, 1) + " | " +
      format_fixed(sp.abort_rate, 4) + " | " +
      format_fixed(gp.commits_per_hour, 1) + " | " +
      format_fixed(gp.abort_rate, 4) + " | " +
      format_fixed(gp.cache_hit_rate, 4) + " |\n",
    )
  }
  sb.to_string()
}
