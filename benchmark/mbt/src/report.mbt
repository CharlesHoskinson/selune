///|
/// JSON (`moonbit-benchmark-results/4`) and Markdown (`BENCHMARK-REPORT.md`)
/// report generators for the paired A-E measured retrieval + Prepared-Plan Live CLI Landing Arm (B3).
///
/// Every number emitted is either `MEASURED_LIVE` on this host or `ESTIMATED_FROM_BYTES`.

///|
fn arm_configuration_label(arm : String) -> String {
  match arm {
    "A" => "`ripgrep` (`rg`) + matched files"
    "B" => "`moon ide` references + 25-line windows"
    "C" => "SQLite fact store + SQLite graph adapter (`WITH RECURSIVE` CTE, 2 hops)"
    "D" => "Arm C + production `libs/context` bounded context packs"
    "E" => "Arm D + non-code document knowledge layer"
    _ => arm
  }
}

///|
#derive(Eq, Debug)
pub(all) struct BaselineTelemetryReport {
  full_check_ms : Double
  full_test_ms : Double
  per_package_test_ms : Map[String, Double]
  fact_index_build_ms : Double
  fact_incremental_update_ms : Double
  fact_db_bytes : Int
  sqlite_graph_adapter_build_ms : Double
  sqlite_graph_adapter_bytes : Int
  sqlite_graph_adapter_nodes : Int
  sqlite_graph_adapter_edges : Int
  sqlite_graph_adapter_kg_nodes : Int
  sqlite_graph_adapter_kg_edges : Int
  sqlite_graph_adapter_live_queries : Int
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
pub(all) struct BenchmarkFullReport {
  repo_content_digest : String
  toolchain_digest : String
  tool_versions : Array[(String, String)]
  master_seed : Int
  n_repeats : Int
  n_tasks : Int
  n_boot : Int
  baseline : BaselineTelemetryReport
  arm_summaries : Array[(String, ArmSummary)]
  measured_contrasts : Array[MeasuredRetrievalContrast]
  live_landing : LiveLandingReport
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
  "\"mean_storage_bytes\":" + s.mean_storage_bytes.to_string() + "," +
  "\"retrieval_precision\":" + s.retrieval_precision.to_string() + "," +
  "\"retrieval_recall\":" + s.retrieval_recall.to_string() + "," +
  "\"retrieval_f1\":" + s.retrieval_f1.to_string() + "," +
  "\"mean_missed_dependencies\":" + s.mean_missed_dependencies.to_string() + "," +
  "\"total_missed_dependencies\":" + s.total_missed_dependencies.to_string() +
  "}," +
  "\"estimated_from_bytes\":{" +
  "\"provenance\":\"ESTIMATED_FROM_BYTES\"," +
  "\"bytes_per_token_heuristic\":" + bytes_per_token_heuristic.to_string() + "," +
  "\"mean_retrieval_estimated_tokens\":" + s.mean_retrieval_estimated_tokens.to_string() + "," +
  "\"mean_retrieval_estimated_tokens_ci95\":[" + s.mean_retrieval_estimated_tokens_ci95_low.to_string() + "," + s.mean_retrieval_estimated_tokens_ci95_high.to_string() + "]," +
  "\"mean_shared_prefix_estimated_tokens\":" + s.mean_shared_prefix_estimated_tokens.to_string() +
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
  "\"delta_precision\":" + c.delta_precision.to_string() + "," +
  "\"delta_precision_ci95_clustered\":[" + json_opt_double(c.delta_precision_ci95_low) + "," + json_opt_double(c.delta_precision_ci95_high) + "]," +
  "\"missed_deps_with\":" + c.missed_deps_with.to_string() + "," +
  "\"missed_deps_without\":" + c.missed_deps_without.to_string() + "," +
  "\"delta_missed_deps\":" + c.delta_missed_deps.to_string() + "," +
  "\"delta_missed_deps_ci95_clustered\":[" + json_opt_double(c.delta_missed_deps_ci95_low) + "," + json_opt_double(c.delta_missed_deps_ci95_high) + "]" +
  "}"
}

///|
pub fn observation_to_json(o : TaskObservation) -> String {
  "{" +
  "\"arm\":" + json_escape(o.arm) + "," +
  "\"task_id\":" + json_escape(o.task_id) + "," +
  "\"task_kind\":" + json_escape(o.task_kind) + "," +
  "\"repeat_idx\":" + o.repeat_idx.to_string() + "," +
  "\"repo_digest\":" + json_escape(o.repo_digest) + "," +
  "\"retrieval_payload_bytes\":" + o.retrieval_payload_bytes.to_string() + "," +
  "\"retrieval_shared_prefix_bytes\":" + o.retrieval_shared_prefix_bytes.to_string() + "," +
  "\"retrieval_wall_ms\":" + o.retrieval_wall_ms.to_string() + "," +
  "\"retrieval_cpu_ms\":" + o.retrieval_cpu_ms.to_string() + "," +
  "\"storage_bytes\":" + o.storage_bytes.to_string() + "," +
  "\"retrieval_precision\":" + o.retrieval_precision.to_string() + "," +
  "\"retrieval_recall\":" + o.retrieval_recall.to_string() + "," +
  "\"missed_dependencies\":" + o.missed_dependencies.to_string() + "," +
  "\"retrieved_items_count\":" + o.retrieved_items_count.to_string() + "," +
  "\"retrieval_estimated_tokens\":" + o.retrieval_estimated_tokens.to_string() + "," +
  "\"shared_prefix_estimated_tokens\":" + o.shared_prefix_estimated_tokens.to_string() +
  "}"
}

///|
pub fn live_landing_task_to_json(t : LiveLandingTaskResult) -> String {
  "{" +
  "\"task_id\":" + json_escape(t.task_id) + "," +
  "\"target_symbol\":" + json_escape(t.target_symbol) + "," +
  "\"target_package\":" + json_escape(t.target_package) + "," +
  "\"edit_op\":" + json_escape(t.edit_op) + "," +
  "\"context_bytes\":" + t.context_bytes.to_string() + "," +
  "\"estimated_tokens\":" + t.estimated_tokens.to_string() + "," +
  "\"context_ms\":" + round_digits(t.context_ms, 2).to_string() + "," +
  "\"propose_ms\":" + round_digits(t.propose_ms, 2).to_string() + "," +
  "\"validate_ms\":" + round_digits(t.validate_ms, 2).to_string() + "," +
  "\"commit_ms\":" + round_digits(t.commit_ms, 2).to_string() + "," +
  "\"total_wall_ms\":" + round_digits(t.total_wall_ms, 2).to_string() + "," +
  "\"landed\":" + (if t.landed { "true" } else { "false" }) + "," +
  "\"verdict\":" + json_escape(t.verdict) + "," +
  "\"evidence_id\":" + json_escape(t.evidence_id) + "," +
  "\"commit_sha\":" + json_escape(t.commit_sha) + "," +
  "\"detail\":" + json_escape(t.detail) +
  "}"
}

///|
/// Explicit scope and disclosure metadata for the Prepared-Plan Live CLI Landing Arm (B3).
pub fn live_landing_scope_to_json() -> String {
  "{" +
  "\"title\":\"Prepared-Plan Live CLI Landing Arm (B3)\"," +
  "\"mode\":\"prepared_semantic_edit_plans\"," +
  "\"measures\":\"Deterministic end-to-end agentic context build -> propose -> validate -> commit landing throughput, context pack bytes, and fail-closed stale-read rejection on the 9 canonical LedgerFlow tasks using prepared semantic edit plans.\"," +
  "\"not_measured\":\"Stochastic live-LLM agent task completion, autonomous patch synthesis, per-approach agent landing rates, and multi-turn token spend require an external model driver outside deterministic CI.\"" +
  "}"
}

///|
pub fn live_landing_to_json(ll : LiveLandingReport) -> String {
  let sb = StringBuilder()
  let nc = ll.negative_control
  sb.write_string("{")
  sb.write_string("\"provenance\":" + json_escape(ll.provenance) + ",")
  sb.write_string("\"live_landing_scope\":" + live_landing_scope_to_json() + ",")
  sb.write_string("\"agentic_cli_path\":" + json_escape(ll.agentic_cli_path) + ",")
  sb.write_string("\"attempted_tasks\":" + ll.attempted_tasks.to_string() + ",")
  sb.write_string("\"landed_tasks\":" + ll.landed_tasks.to_string() + ",")
  sb.write_string("\"land_rate\":" + ll.land_rate.to_string() + ",")
  sb.write_string("\"negative_control_rejected\":" + (if ll.negative_control_rejected { "true" } else { "false" }) + ",")
  sb.write_string(
    "\"negative_control\":{" +
    "\"control_name\":" + json_escape(nc.control_name) + "," +
    "\"kind\":" + json_escape(nc.kind) + "," +
    "\"propose_ok\":" + (if nc.propose_ok { "true" } else { "false" }) + "," +
    "\"rejected\":" + (if nc.rejected { "true" } else { "false" }) + "," +
    "\"landed\":" + (if nc.landed { "true" } else { "false" }) + "," +
    "\"status\":" + json_escape(nc.status) + "," +
    "\"conflict_reason\":" + json_escape(nc.conflict_reason) + "," +
    "\"head_unchanged\":" + (if nc.head_unchanged { "true" } else { "false" }) + "," +
    "\"wall_ms\":" + round_digits(nc.wall_ms, 2).to_string() +
    "},",
  )
  sb.write_string("\"token_estimate_formula\":\"(bytes + 3) / 4\",")
  sb.write_string("\"total_context_bytes\":" + ll.total_context_bytes.to_string() + ",")
  sb.write_string("\"mean_context_bytes\":" + ll.mean_context_bytes.to_string() + ",")
  sb.write_string("\"total_estimated_tokens\":" + ll.total_estimated_tokens.to_string() + ",")
  sb.write_string("\"mean_estimated_tokens\":" + ll.mean_estimated_tokens.to_string() + ",")
  sb.write_string("\"total_context_ms\":" + ll.total_context_ms.to_string() + ",")
  sb.write_string("\"mean_context_ms\":" + ll.mean_context_ms.to_string() + ",")
  sb.write_string("\"total_propose_ms\":" + ll.total_propose_ms.to_string() + ",")
  sb.write_string("\"mean_propose_ms\":" + ll.mean_propose_ms.to_string() + ",")
  sb.write_string("\"total_validate_ms\":" + ll.total_validate_ms.to_string() + ",")
  sb.write_string("\"mean_validate_ms\":" + ll.mean_validate_ms.to_string() + ",")
  sb.write_string("\"total_commit_ms\":" + ll.total_commit_ms.to_string() + ",")
  sb.write_string("\"mean_commit_ms\":" + ll.mean_commit_ms.to_string() + ",")
  sb.write_string("\"total_wall_ms\":" + ll.total_wall_ms.to_string() + ",")
  sb.write_string("\"mean_total_wall_ms\":" + ll.mean_total_wall_ms.to_string() + ",")
  sb.write_string("\"tasks\":[")
  for i = 0; i < ll.tasks.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    sb.write_string(live_landing_task_to_json(ll.tasks[i]))
  }
  sb.write_string("]}")
  sb.to_string()
}

///|
/// Serialize full benchmark report to JSON (`schema: "moonbit-benchmark-results/4"`).
/// Contains ONLY live-measured retrieval (Arms A-E), byte-derived token estimates,
/// paired task-clustered bootstrap CIs, and live-measured B3 end-to-end landing metrics.
pub fn benchmark_report_to_json(r : BenchmarkFullReport) -> String {
  let sb = StringBuilder()
  sb.write_string("{\n")
  sb.write_string("  \"schema\": \"moonbit-benchmark-results/4\",\n")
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

  let unique_retrievals = r.arm_summaries.length() * r.n_tasks
  sb.write_string("  \"master_seed\": " + r.master_seed.to_string() + ",\n")
  sb.write_string("  \"seed_derivation\": \"sha256_64bit_process_independent\",\n")
  sb.write_string("  \"live_timings_non_deterministic\": true,\n")
  sb.write_string("  \"n_repeats_per_arm_task\": " + r.n_repeats.to_string() + ",\n")
  sb.write_string("  \"n_tasks\": " + r.n_tasks.to_string() + ",\n")
  sb.write_string("  \"unique_live_retrieval_configs\": " + unique_retrievals.to_string() + ",\n")
  sb.write_string("  \"total_paired_observations_per_arm\": " + (r.n_tasks * r.n_repeats).to_string() + ",\n")
  sb.write_string("  \"total_raw_trials\": " + r.raw_trials.length().to_string() + ",\n")
  sb.write_string("  \"bootstrap_resamples\": " + r.n_boot.to_string() + ",\n")
  sb.write_string("  \"bootstrap_clustering\": \"task_id\",\n")
  sb.write_string(
    "  \"implementation_scope\": {" +
    "\"arms\":\"5 live measured retrieval arms A-E (pure live host measurements only)\"," +
    "\"arm_c_fact_store\":\"SQLite fact store + SQLite graph adapter WITH RECURSIVE CTE (2 hops)\"," +
    "\"arm_d_context_pack\":\"Arm C closure fed into production libs/context::build_context_pack\"," +
    "\"arm_e_knowledge_layer\":\"Arm D + non-code document knowledge layer\"," +
    "\"live_landing_arm\":\"Prepared-Plan Live CLI Landing Arm (B3): deterministic end-to-end agentic context build -> propose -> validate -> commit landing throughput, pack bytes, and stale-read rejection on the 9 canonical LedgerFlow tasks using prepared semantic edit plans (plus 1 stale-read negative control); stochastic live-LLM agent task completion and multi-turn token spend require an external model driver outside deterministic CI\"" +
    "},\n",
  )
  sb.write_string("  \"arm_configurations\": {")
  let cfg_arms = all_arms()
  for i = 0; i < cfg_arms.length(); i = i + 1 {
    if i > 0 {
      sb.write_string(", ")
    }
    sb.write_string(json_escape(cfg_arms[i]) + ": " + json_escape(arm_configuration_label(cfg_arms[i])))
  }
  sb.write_string("},\n")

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
    "\"sqlite_graph_adapter_build_ms\":" + round_digits(b.sqlite_graph_adapter_build_ms, 2).to_string() + "," +
    "\"sqlite_graph_adapter_bytes\":" + b.sqlite_graph_adapter_bytes.to_string() + "," +
    "\"sqlite_graph_adapter_nodes\":" + b.sqlite_graph_adapter_nodes.to_string() + "," +
    "\"sqlite_graph_adapter_edges\":" + b.sqlite_graph_adapter_edges.to_string() + "," +
    "\"sqlite_graph_adapter_kg_nodes\":" + b.sqlite_graph_adapter_kg_nodes.to_string() + "," +
    "\"sqlite_graph_adapter_kg_edges\":" + b.sqlite_graph_adapter_kg_edges.to_string() + "," +
    "\"sqlite_graph_adapter_live_queries_executed\":" + b.sqlite_graph_adapter_live_queries.to_string() + "," +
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

  // arm_summaries (5 live arms A, B, C, D, E)
  sb.write_string("  \"arm_summaries\": {\n")
  for i = 0; i < r.arm_summaries.length(); i = i + 1 {
    let pair = r.arm_summaries[i]
    let comma = if i + 1 < r.arm_summaries.length() { ",\n" } else { "\n" }
    sb.write_string("    " + json_escape(pair.0) + ": " + arm_summary_to_json(pair.1) + comma)
  }
  sb.write_string("  },\n")

  // measured_retrieval_contrasts
  sb.write_string("  \"measured_retrieval_contrasts\": [\n")
  for i = 0; i < r.measured_contrasts.length(); i = i + 1 {
    sb.write_string("    " + measured_contrast_to_json(r.measured_contrasts[i]))
    sb.write_string(if i + 1 < r.measured_contrasts.length() { ",\n" } else { "\n" })
  }
  sb.write_string("  ],\n")

  // live_landing_scope + live_landing (Prepared-Plan Live CLI Landing Arm B3)
  sb.write_string("  \"live_landing_scope\": " + live_landing_scope_to_json() + ",\n")
  sb.write_string("  \"live_landing\": " + live_landing_to_json(r.live_landing) + ",\n")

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
/// Generate Markdown report (`BENCHMARK-REPORT.md`) with strictly live-measured retrieval (Arms A-E)
/// and Prepared-Plan Live CLI Landing Arm (B3) results.
pub fn benchmark_report_to_markdown(r : BenchmarkFullReport) -> String {
  let sb = StringBuilder()
  let unique_retrievals = r.arm_summaries.length() * r.n_tasks
  let obs_per_arm = r.n_tasks * r.n_repeats
  sb.write_string("# Selûne Paired A–E Retrieval & Prepared-Plan Live CLI Landing Benchmark Report\n\n")
  sb.write_string("- **Runner**: `pure-moonbit-1.0-rc1-native` (`benchmark/mbt`, zero Python)\n")
  sb.write_string("- **Schema**: `moonbit-benchmark-results/4`\n")
  sb.write_string(
    "- **Retrieval Design**: **" +
    r.raw_trials.length().to_string() +
    "** live timed retrieval observations = **" +
    unique_retrievals.to_string() +
    " unique `(arm, task)` lookups** (`" +
    r.arm_summaries.length().to_string() +
    " live arms A–E × " +
    r.n_tasks.to_string() +
    " LedgerFlow tasks`) × **" +
    r.n_repeats.to_string() +
    " independent timed repeats** (`" +
    obs_per_arm.to_string() +
    "` observations per arm)\n",
  )
  sb.write_string(
    "- **Prepared-Plan Live CLI Landing Arm (B3)**: **" +
    r.live_landing.attempted_tasks.to_string() +
    "** canonical LedgerFlow tasks executed end-to-end through `agentic context build -> propose -> validate -> commit` on an isolated scratch Git copy using prepared semantic edit plans, plus **1 negative-control stale-read edit**. Measures deterministic CLI landing throughput, context pack bytes, and stale-read rejection; stochastic live-LLM agent task completion and multi-turn token spend require an external model driver outside deterministic CI.\n",
  )
  sb.write_string("- **Timing & Honesty**: Every latency, byte count, precision/recall score, and CLI landing verdict is measured live on this host (`MEASURED_LIVE`), alongside mechanical byte-derived token estimates (`ESTIMATED_FROM_BYTES`).\n")
  sb.write_string("- **Repo Content Digest**: `" + r.repo_content_digest + "`\n")
  sb.write_string("- **Toolchain Digest**: `" + r.toolchain_digest + "`\n")
  sb.write_string("- **Bootstrap**: `B = " + r.n_boot.to_string() + "` task-clustered resamples (`clustered_by = task_id`), process-independent SHA-256 PRNG (`master_seed = " + r.master_seed.to_string() + "`)\n\n")

  sb.write_string("## 1. Provenance Registry\n\n")
  sb.write_string("| Provenance Tag | Scope |\n|---|---|\n")
  sb.write_string("| `MEASURED_LIVE` | Host wall/CPU timings, serialized UTF-8 payload & shared-prefix bytes, retrieval precision/recall/F1, missed dependencies, and Prepared-Plan Live CLI Landing Arm (B3) outcomes |\n")
  sb.write_string("| `ESTIMATED_FROM_BYTES` | Mechanical byte-to-token conversions (`3.7 B/tok` for retrieval payloads; `(bytes + 3) / 4` for B3 context packs) |\n\n")

  let b = r.baseline
  sb.write_string("## 2. Live Host Baseline Telemetry (`MEASURED_LIVE`)\n\n")
  sb.write_string("| Signal | Value | Provenance |\n|---|---:|---|\n")
  sb.write_string("| `moon check` (full workspace) | `" + format_fixed(b.full_check_ms, 2) + " ms` | `MEASURED_LIVE` |\n")
  sb.write_string("| `moon test` (full workspace) | `" + format_fixed(b.full_test_ms, 2) + " ms` | `MEASURED_LIVE` |\n")
  sb.write_string("| SQLite fact store build | `" + format_fixed(b.fact_index_build_ms, 2) + " ms` (" + b.code_facts_count.to_string() + " facts, " + b.compiler_edges_count.to_string() + " compiler edges, " + b.parser_edges_count.to_string() + " parser edges, " + b.fact_db_bytes.to_string() + " B) | `MEASURED_LIVE` |\n")
  sb.write_string("| SQLite incremental 1-package update | `" + format_fixed(b.fact_incremental_update_ms, 2) + " ms` | `MEASURED_LIVE` |\n")
  sb.write_string("| SQLite Graph Adapter (`WITH RECURSIVE` CTE tables) | `" + format_fixed(b.sqlite_graph_adapter_build_ms, 2) + " ms` (" + b.sqlite_graph_adapter_nodes.to_string() + " graph nodes, " + b.sqlite_graph_adapter_edges.to_string() + " graph edges, " + b.sqlite_graph_adapter_kg_nodes.to_string() + " doc nodes, " + b.sqlite_graph_adapter_kg_edges.to_string() + " doc edges, " + b.sqlite_graph_adapter_bytes.to_string() + " B, " + b.sqlite_graph_adapter_live_queries.to_string() + " live CTE queries) | `MEASURED_LIVE` |\n")
  sb.write_string("| Production `libs/context` `shared_prefix` bytes | `" + b.shared_prefix_bytes.to_string() + " B` (~" + b.shared_prefix_estimated_tokens.to_string() + " est. tok) | `MEASURED_LIVE` / `ESTIMATED_FROM_BYTES` |\n")
  sb.write_string("| Non-code document knowledge corpus build | `" + format_fixed(b.knowledge_graphify_build_ms, 2) + " ms` (" + b.doc_nodes_count.to_string() + " docs, " + b.graphify_describes_edges.to_string() + " DESCRIBES edges, " + b.knowledge_graphify_bytes.to_string() + " B) | `MEASURED_LIVE` |\n\n")

  sb.write_string("## 3. Retrieval Arm Summaries (Arms A–E, `MEASURED_LIVE`)\n\n")
  sb.write_string("| Arm | Lookup | Payload B (`MEASURED_LIVE`) | Shared Prefix B (`MEASURED_LIVE`) | Ret Wall ms (`MEASURED_LIVE`) | Precision | Recall | F1 | Missed Deps (mean / total) | Est Tok (`ESTIMATED_FROM_BYTES`) |\n")
  sb.write_string("|---|---|---:|---:|---:|---:|---:|---:|---:|---:|\n")
  for pair in r.arm_summaries {
    let s = pair.1
    sb.write_string(
      "| **Arm " + pair.0 + "** | " +
      arm_configuration_label(pair.0) + " | " +
      format_fixed(s.mean_retrieval_payload_bytes, 1) + " | " +
      format_fixed(s.mean_shared_prefix_bytes, 1) + " | " +
      format_fixed(s.mean_retrieval_wall_ms, 3) + " | " +
      format_fixed(s.retrieval_precision, 3) + " | " +
      format_fixed(s.retrieval_recall, 3) + " | " +
      format_fixed(s.retrieval_f1, 3) + " | " +
      format_fixed(s.mean_missed_dependencies, 2) + " / " + s.total_missed_dependencies.to_string() + " | " +
      format_fixed(s.mean_retrieval_estimated_tokens, 1) + " |\n",
    )
  }
  sb.write_string("\n")

  sb.write_string("## 4. Paired Retrieval Contrasts (`MEASURED_LIVE`, Task-Clustered 95% Bootstrap CI)\n\n")
  sb.write_string("| Contrast | Delta Payload B (95% CI) | Delta Wall ms (95% CI) | Delta Precision | Delta Recall (95% CI) | Delta Missed Deps |\n|---|---:|---:|---:|---:|---:|\n")
  for c in r.measured_contrasts {
    let ci_b = match (c.delta_payload_bytes_ci95_low, c.delta_payload_bytes_ci95_high) {
      (Some(lo), Some(hi)) => "[" + format_fixed(lo, 1) + ", " + format_fixed(hi, 1) + "]"
      _ => "[null, null]"
    }
    let ci_w = match (c.delta_wall_ms_ci95_low, c.delta_wall_ms_ci95_high) {
      (Some(lo), Some(hi)) => "[" + format_fixed(lo, 3) + ", " + format_fixed(hi, 3) + "]"
      _ => "[null, null]"
    }
    let ci_r = match (c.delta_recall_ci95_low, c.delta_recall_ci95_high) {
      (Some(lo), Some(hi)) => "[" + format_fixed(lo, 4) + ", " + format_fixed(hi, 4) + "]"
      _ => "[null, null]"
    }
    sb.write_string(
      "| `" + c.contrast_name + "` (" + c.arm_with + " vs " + c.arm_without + ") | " +
      format_fixed(c.delta_payload_bytes, 1) + " " + ci_b + " | " +
      format_fixed(c.delta_wall_ms, 3) + " " + ci_w + " | " +
      format_fixed(c.delta_precision, 4) + " | " +
      format_fixed(c.delta_recall, 4) + " " + ci_r + " | " +
      format_fixed(c.delta_missed_deps, 3) + " |\n",
    )
  }
  sb.write_string("\n")

  let ll = r.live_landing
  let nc = ll.negative_control
  sb.write_string("## 5. Prepared-Plan Live CLI Landing Arm (B3)\n\n")
  sb.write_string("- **Scope & Disclosure**: Measures deterministic end-to-end `agentic context build -> propose -> validate -> commit` landing throughput, context pack bytes, and fail-closed stale-read rejection on the 9 canonical LedgerFlow tasks using prepared semantic edit plans. Stochastic live-LLM agent task completion, autonomous patch synthesis, per-approach agent landing rates, and multi-turn token spend are not measured here and require an external model driver outside deterministic CI.\n")
  sb.write_string(
    "- **Landed**: **" +
    ll.landed_tasks.to_string() +
    " / " +
    ll.attempted_tasks.to_string() +
    "** (`land_rate = " +
    format_fixed(ll.land_rate * 100.0, 1) +
    "%`)\n",
  )
  sb.write_string(
    "- **Negative Control (`" +
    nc.control_name +
    "`, `" +
    nc.kind +
    "`)**: rejected=`" +
    (if ll.negative_control_rejected { "true" } else { "false" }) +
    "` (`propose_ok=" +
    (if nc.propose_ok { "true" } else { "false" }) +
    "`, `landed=" +
    (if nc.landed { "true" } else { "false" }) +
    "`, `status=" +
    nc.status +
    "`, `conflict_reason=" +
    nc.conflict_reason +
    "`, `head_unchanged=" +
    (if nc.head_unchanged { "true" } else { "false" }) +
    "`, `" +
    format_fixed(nc.wall_ms, 1) +
    " ms`)\n",
  )
  sb.write_string(
    "- **Aggregate**: mean context `" +
    format_fixed(ll.mean_context_bytes, 1) +
    " B` (`~" +
    format_fixed(ll.mean_estimated_tokens, 1) +
    " est. tok` at `(bytes + 3) / 4`), mean wall `" +
    format_fixed(ll.mean_total_wall_ms, 1) +
    " ms` (`total = " +
    format_fixed(ll.total_wall_ms, 1) +
    " ms`)\n\n",
  )
  sb.write_string("| Task | Target | Op | Context B | Est Tok | Context ms | Propose ms | Validate ms | Commit ms | Total ms | Verdict | Evidence ID | Commit SHA |\n")
  sb.write_string("|---|---|---|---:|---:|---:|---:|---:|---:|---:|---|---|---|\n")
  for t in ll.tasks {
    let ev_short = if t.evidence_id.length() > 22 {
      t.evidence_id.clamped_view(start=0, end=22).to_owned()
    } else {
      t.evidence_id
    }
    let sha_short = if t.commit_sha.length() > 12 {
      t.commit_sha.clamped_view(start=0, end=12).to_owned()
    } else {
      t.commit_sha
    }
    sb.write_string(
      "| `" + t.task_id + "` | `" + t.target_symbol + "` | `" + t.edit_op + "` | " +
      t.context_bytes.to_string() + " | " +
      t.estimated_tokens.to_string() + " | " +
      format_fixed(t.context_ms, 1) + " | " +
      format_fixed(t.propose_ms, 1) + " | " +
      format_fixed(t.validate_ms, 1) + " | " +
      format_fixed(t.commit_ms, 1) + " | " +
      format_fixed(t.total_wall_ms, 1) + " | **" + t.verdict + "** | `" + ev_short + "` | `" + sha_short + "` |\n",
    )
  }
  sb.write_string(
    "| **Mean / Aggregate** | `" + ll.landed_tasks.to_string() + "/" + ll.attempted_tasks.to_string() + " landed` | — | " +
    format_fixed(ll.mean_context_bytes, 1) + " | " +
    format_fixed(ll.mean_estimated_tokens, 1) + " | " +
    format_fixed(ll.mean_context_ms, 1) + " | " +
    format_fixed(ll.mean_propose_ms, 1) + " | " +
    format_fixed(ll.mean_validate_ms, 1) + " | " +
    format_fixed(ll.mean_commit_ms, 1) + " | " +
    format_fixed(ll.mean_total_wall_ms, 1) + " | **" +
    format_fixed(ll.land_rate * 100.0, 1) + "%** | — | — |\n",
  )
  sb.to_string()
}
