///|
/// Silverfire v1.0.0 Q13 Six-Stage Pipeline Controller types, ABBA benchmark
/// structures, stop-trigger types, and canonical `ReceiptV2` helpers
/// (`Q13-01`..`Q13-48`, Errata E2 & E3).

///|
pub const PIPELINE_PPM_SCALE : Int64 = 1000000L

///|
pub const PIPELINE_MIN_SAMPLE_COUNT : Int32 = 21

///|
pub const PIPELINE_MIN_RUN_MS : Int32 = 10

///|
pub const PIPELINE_DEFAULT_PLATEAU_K : Int32 = 3

///|
pub const PIPELINE_MAX_RETRIES : Int32 = 2

///|
pub const PIPELINE_E2_CONSECUTIVE_CANDIDATES : Int32 = 3

///|
pub const PIPELINE_JASMINC_PIN : String = "2026.09.1"

///|
/// Typed six-stage Silverfire pipeline states (plus RunOpen entry and Complete exit).
#derive(Eq, Debug)
pub(all) enum PipelineStage {
  RunOpen
  Stage1
  Stage2
  Stage3
  Stage4a
  Stage4b
  Stage5
  Stage6
  Complete
}

///|
pub fn PipelineStage::code(self : PipelineStage) -> Int32 {
  match self {
    RunOpen => 0
    Stage1 => 1
    Stage2 => 2
    Stage3 => 3
    Stage4a => 4
    Stage4b => 5
    Stage5 => 6
    Stage6 => 7
    Complete => 8
  }
}

///|
pub fn PipelineStage::from_code(code : Int32) -> PipelineStage? {
  match code {
    0 => Some(RunOpen)
    1 => Some(Stage1)
    2 => Some(Stage2)
    3 => Some(Stage3)
    4 => Some(Stage4a)
    5 => Some(Stage4b)
    6 => Some(Stage5)
    7 => Some(Stage6)
    8 => Some(Complete)
    _ => None
  }
}

///|
pub fn PipelineStage::to_tag(self : PipelineStage) -> String {
  match self {
    RunOpen => "run-open"
    Stage1 => "stage-1"
    Stage2 => "stage-2"
    Stage3 => "stage-3"
    Stage4a => "stage-4a"
    Stage4b => "stage-4b"
    Stage5 => "stage-5"
    Stage6 => "stage-6"
    Complete => "complete"
  }
}

///|
pub fn PipelineStage::from_tag(tag : String) -> PipelineStage? {
  match tag {
    "run-open" => Some(RunOpen)
    "stage-1" => Some(Stage1)
    "stage-2" => Some(Stage2)
    "stage-3" => Some(Stage3)
    "stage-4a" => Some(Stage4a)
    "stage-4b" => Some(Stage4b)
    "stage-5" => Some(Stage5)
    "stage-6" => Some(Stage6)
    "complete" => Some(Complete)
    _ => None
  }
}

///|
/// Pipeline search stop triggers in canonical precedence order (`Q13-35`..`Q13-39`).
#derive(Eq, Debug)
pub(all) enum StopTrigger {
  StopSoundnessBlock
  StopDone
  StopTargetMet
  StopBudget
  StopPlateau
}

///|
pub fn StopTrigger::code(self : StopTrigger) -> Int32 {
  match self {
    StopSoundnessBlock => 1
    StopDone => 2
    StopTargetMet => 3
    StopBudget => 4
    StopPlateau => 5
  }
}

///|
pub fn StopTrigger::from_code(code : Int32) -> StopTrigger? {
  match code {
    1 => Some(StopSoundnessBlock)
    2 => Some(StopDone)
    3 => Some(StopTargetMet)
    4 => Some(StopBudget)
    5 => Some(StopPlateau)
    _ => None
  }
}

///|
pub fn StopTrigger::to_tag(self : StopTrigger) -> String {
  match self {
    StopSoundnessBlock => "soundness block"
    StopDone => "done"
    StopTargetMet => "target met"
    StopBudget => "budget"
    StopPlateau => "plateau"
  }
}

///|
pub fn StopTrigger::from_tag(tag : String) -> StopTrigger? {
  match tag {
    "soundness block" => Some(StopSoundnessBlock)
    "done" => Some(StopDone)
    "target met" => Some(StopTargetMet)
    "budget" => Some(StopBudget)
    "plateau" => Some(StopPlateau)
    _ => None
  }
}

///|
/// Release obligation node in the Stage 2 row graph (`Q13-07`, `Q13-08`, `Q13-10`, `Q13-11`, `Q13-12`).
#derive(Eq, Debug)
pub(all) struct PipelineObligationNode {
  row_id : String
  symbol_name : String
  backend : String
  backend_cap : @ev.EvidenceLevel
  pack_floor : @ev.EvidenceLevel
  plain_uses : Array[String]
  uses_any_groups : Array[Array[String]]
  is_named_assumption : Bool
  is_provisional_stage5_foreign : Bool
  requires_proved : Bool
  observed_verdict : @ev.EvidenceStatus
  observed_level : @ev.EvidenceLevel
  polarity_matches : Bool
  contract_digest : String
}

///|
/// Computed Stage 2 attainable target for a single release obligation row.
#derive(Eq, Debug)
pub(all) struct Stage2RowTarget {
  row_id : String
  excluded_named_assumption : Bool
  attainable_target : @ev.EvidenceLevel
  pack_floor : @ev.EvidenceLevel
  feasible : Bool
  failure_reason : String
}

///|
/// Aggregate Stage 2 attainable-target & pack-floor feasibility gate report (`Q13-07`..`Q13-11`).
#derive(Eq, Debug)
pub(all) struct Stage2GateReport {
  passed : Bool
  verdict : @ev.EvidenceStatus
  row_targets : Array[Stage2RowTarget]
  excluded_assumptions : Array[String]
  l0_failed_rows : Array[String]
  floor_exceeded_rows : Array[String]
}

///|
/// Authoritative Stage 2 link/evidence receipt expectation (`W3-03`, `Q13-08`).
/// Requires exact agreement on target, tree, toolchain, provenance, evidence level,
/// named assumptions, unsatisfied paths, leftover premises, contract digests, and
/// canonical graph digest before any named assumption may be excluded at Stage 2.
#derive(Eq, Debug)
pub(all) struct Stage2LinkExpectation {
  release_target : String
  tree_oid : String
  toolchain_digest : String
  expected_evidence_level : @ev.EvidenceLevel
  expected_named_assumptions : Array[String]
  expected_unsatisfied_paths : Array[String]
  expected_leftover_premises : Array[String]
  expected_contract_digests : Array[(String, String)]
  expected_symbol_contracts : Array[(String, String)]
  expected_method_name : String
  expected_backend : String
  expected_tool : String
}

///|
/// Structured CLI verification result for Stage 2 MARS release link receipt checking (`W3-03`).
#derive(Eq, Debug)
pub(all) struct Stage2LinkCliResult {
  receipt_sha256 : String
  release_target : String
  tree : String
  evidence_level : String
  stage2_graph_sha256 : String
  excluded_assumptions : Array[String]
  row_count : Int
  report : Stage2GateReport
}

///|
/// Hill-climb candidate snapshot evaluated in Stage 4a, 4b, or 6 (`Q13-12`..`Q13-20`, `Q13-42`).
#derive(Eq, Debug)
pub(all) struct HillClimbCandidate {
  candidate_id : String
  tree_oid : String
  obligations : Array[PipelineObligationNode]
  axioms : Array[String]
  security_gate_results : Array[(String, @ev.EvidenceStatus)]
  contract_digests : Array[(String, String)]
  latency_ns : Int64
}

///|
/// Decision returned by the hill-climb monotonicity & contract-digest gate.
#derive(Eq, Debug)
pub(all) struct HillClimbAdmissibility {
  admissible : Bool
  verdict_regressed : Bool
  level_regressed : Bool
  added_axiom : Bool
  security_gate_failed : Bool
  contract_digest_changed : Bool
  route_stage : PipelineStage
  reasons : Array[String]
}

///|
/// Sealed benchmark session configuration (`Q13-21`, `Q13-22`, `Q13-23`).
#derive(Eq, Debug)
pub(all) struct BenchmarkConfig {
  host_id : String
  cpu_model : String
  freq_policy : String
  core_affinity : String
  compiler_flags : String
  clock_source : String
  warmup_pairs_w : Int32
  sample_count_n : Int32
  calls_per_run_c : Int32
  min_run_ms : Int32
}

///|
pub fn BenchmarkConfig::canonical_digest(self : BenchmarkConfig) -> String {
  let sb = StringBuilder()
  sb.write_string("{\"calls_per_run_c\":")
  sb.write_string(self.calls_per_run_c.to_string())
  sb.write_string(",\"clock_source\":")
  sb.write_string(@ev.json_string(self.clock_source))
  sb.write_string(",\"compiler_flags\":")
  sb.write_string(@ev.json_string(self.compiler_flags))
  sb.write_string(",\"core_affinity\":")
  sb.write_string(@ev.json_string(self.core_affinity))
  sb.write_string(",\"cpu_model\":")
  sb.write_string(@ev.json_string(self.cpu_model))
  sb.write_string(",\"freq_policy\":")
  sb.write_string(@ev.json_string(self.freq_policy))
  sb.write_string(",\"host_id\":")
  sb.write_string(@ev.json_string(self.host_id))
  sb.write_string(",\"min_run_ms\":")
  sb.write_string(self.min_run_ms.to_string())
  sb.write_string(",\"sample_count_n\":")
  sb.write_string(self.sample_count_n.to_string())
  sb.write_string(",\"warmup_pairs_w\":")
  sb.write_string(self.warmup_pairs_w.to_string())
  sb.write_char('}')
  "sha256:" + @ev.sha256_utf8_hex(sb.to_string())
}

///|
/// One timed run entry inside an ABBA benchmark execution log (`Q13-23`, `Q13-24`).
#derive(Eq, Debug)
pub(all) struct AbbaRunEntry {
  slot_label : String // "A" (baseline) or "B" (candidate)
  is_warmup : Bool
  host_id : String
  total_ns : Int64
  calls_c : Int32
  sample_ns_per_call : Int64
  outputs_checked : Int32
  all_outputs_matched : Bool
}

///|
/// Paired ABBA benchmark measurement log (`Q13-23`..`Q13-28`).
#derive(Eq, Debug)
pub(all) struct AbbaBenchmarkSession {
  config_receipt_bytes : Bytes
  config_digest : String
  baseline_id : String
  candidate_id : String
  entries : Array[AbbaRunEntry]
  timed_baseline_samples : Array[Int64]
  timed_candidate_samples : Array[Int64]
  gain_ppm : Int64
  baseline_p95_ns : Int64
  candidate_p95_ns : Int64
}

///|
/// Recomputed & verified ABBA session metrics derived strictly from verified timed entries (`W3-11`).
#derive(Eq, Debug)
pub(all) struct VerifiedAbbaSessionSummary {
  host_id : String
  config_digest : String
  config_tree : String
  config_toolchain_digest : String
  gain_ppm : Int64
  baseline_p95_ns : Int64
  candidate_p95_ns : Int64
}

///|
/// A/A baseline-against-baseline noise floor measurement (`Q13-25`).
#derive(Eq, Debug)
pub(all) struct BenchmarkNoiseFloor {
  config_digest : String
  aa_receipt_bytes : Bytes
  sample_count_n : Int32
  nf_ppm : Int64
  median_ratio_ppm : Int64
  mad_ppm : Int64
}

///|
/// Outcome of ABBA candidate selector (`Q13-26`..`Q13-31`).
#derive(Eq, Debug)
pub(all) struct AbbaSelectorDecision {
  accepted : Bool
  used_incumbent_baseline : Bool
  gain_ppm : Int64
  nf_ppm : Int64
  baseline_p95_ns : Int64
  candidate_p95_ns : Int64
  reject_reason : String
}

///|
/// Per-candidate attempt & retry trace (`Q13-32`, `Q13-33`, `W3-12`).
#derive(Eq, Debug)
pub(all) struct CandidateRetryResult {
  candidate_id : String
  attempts_run : Int32
  retries_used : Int32
  final_verdict : @ev.EvidenceStatus
  rejected_retry_exhausted : Bool
  finished_with_tool_error : Bool
  attempt_outcomes : Array[@ev.EvidenceStatus]
}

///|
/// Stop-trigger evaluation result (`Q13-35`..`Q13-40`).
#derive(Eq, Debug)
pub(all) struct StopTriggerEvaluation {
  stage : PipelineStage
  holding_triggers : Array[StopTrigger]
  applied : StopTrigger?
}

///|
/// Stage 5 EasyCrypt foreign contract discharge entry (`Q13-17`).
#derive(Eq, Debug)
pub(all) struct ForeignContractDischarge {
  contract_id : String
  contract_digest : String
  discharge_receipt_bytes : Bytes
}

///|
/// Stage 5 exit gate inputs (`Q13-15`, `Q13-17`).
#derive(Eq, Debug)
pub(all) struct Stage5GateInputs {
  stage4b_gate_receipt_bytes : Bytes
  jazz_sources : Array[String]
  jasminc_version : String
  safe_x86_reference_sha256 : String
  q12_observations_sha256 : String
  linked_artifact_manifest_sha256 : String
  required_foreign_contracts : Array[(String, String)]
  discharges : Array[ForeignContractDischarge]
}

///|
/// Stage 4b fallback decision (`Q13-16`, `Q13-48`, Erratum E3).
#derive(Eq, Debug)
pub(all) struct Stage4bFallbackResult {
  advance_to_stage5 : Bool
  selected_tree_oid : String
  used_stage4a_fallback : Bool
  reason : String
}

///|
/// Stage 6 fallback decision (`Q13-43`).
#derive(Eq, Debug)
pub(all) struct Stage6FallbackResult {
  applicable : Bool
  kept_stage5_reference : Bool
  selected_artifact_sha256 : String
  stage4a_tree_preserved : Bool
  search_log_preserved : Bool
  reason : String
}

///|
/// Stage-2 sealed proof requirement for a single non-assumption,
/// non-provisional-foreign release obligation (`W3-09`).
#derive(Eq, Debug)
pub(all) struct SealedObligationRequirement {
  row_id : String
  contract_digest : String
  required_level : @ev.EvidenceLevel
  requires_proved : Bool
}

///|
/// Mutable six-stage pipeline controller state (`Q13-01`..`Q13-48`).
#derive(Eq, Debug)
pub(all) struct PipelineRunState {
  run_id : String
  tree_oid : String
  toolchain_digest : String
  current_stage : PipelineStage
  run_open_receipt_sha256 : String
  run_open_envelope_sha256 : String
  last_gate_digest : String
  stage_gate_receipt_bytes : Array[Bytes]
  stage4a_tree_oid : String
  stage5_reference_sha256 : String
  incumbent_id : String
  incumbent_tree_oid : String
  stage_start_reference_id : String
  reference_gain_g_ppm : Int64
  consecutive_checker_tool_errors : Int32
  recorded_checker_outcomes : Array[(String, String, Bool)]
  checker_error_streak_candidates : Array[(String, String)]
  soundness_ledger : @ev.SoundnessRecordLedger
  used_backends : Array[String]
  sealed_obligations : Array[String]
  verified_obligation_ids : Array[String]
  sealed_obligation_requirements : Array[SealedObligationRequirement]
  sealed_contract_digests : Array[(String, String)]
  sealed_foreign_contracts : Array[(String, String)]
  stage2_sealed : Bool
  contract_epoch : Int32
  invalidated_gate_digests : Array[String]
  benchmark_config_digest : String
  benchmark_host_id : String
  accepted_in_current_stage : Int32
}

///|
/// Independent controller stop-state inputs used by `pipeline-check` (`W3-10`)
/// to recompute the complete holding-trigger set and precedence-applied stop
/// reason instead of trusting the receipt's own `x-pipeline.holding-triggers`.
#derive(Eq, Debug)
pub(all) struct IndependentStopState {
  soundness_block : Bool
  unsatisfied_u : Int32
  target_met : Bool
  budget_exhausted : Bool
  plateau_holds : Bool
  unsatisfied_rows : Array[String]
}

///|
/// Structured verification result returned by `verify_pipeline_check_gate_receipt`
/// for both `coordinator pipeline-check` and `agentic pipeline-check` (`W3-10`).
#derive(Eq, Debug)
pub(all) struct PipelineGateCheckResult {
  receipt_sha256 : String
  kind : String
  tree : String
  stage : String
  advancing : Bool
  applied_stop_reason : String
  holding_triggers : Array[String]
  chain_digests : Array[String]
}

///|
/// Standard structured report for executable Q13 fixtures and CLI subcommands.
#derive(Eq, Debug)
pub(all) struct PipelineFixtureReport {
  fixture_id : String
  requirement_ids : Array[String]
  passed : Bool
  verdict : @ev.EvidenceStatus
  applied_stop_reason : String
  holding_triggers : Array[String]
  stage_reached : String
  receipt_digests : Array[String]
  detail : String
}

///|
pub fn PipelineFixtureReport::to_json(self : PipelineFixtureReport) -> String {
  let sb = StringBuilder()
  sb.write_string("{\"execution_mode\":\"simulated-fixture\",\"fixture_id\":")
  sb.write_string(@ev.json_string(self.fixture_id))
  sb.write_string(",\"requirement_ids\":")
  sb.write_string(@ev.json_string_array(self.requirement_ids))
  sb.write_string(",\"passed\":")
  sb.write_string(if self.passed { "true" } else { "false" })
  sb.write_string(",\"verdict\":")
  sb.write_string(@ev.json_string(self.verdict.as_str()))
  sb.write_string(",\"applied_stop_reason\":")
  sb.write_string(@ev.json_string(self.applied_stop_reason))
  sb.write_string(",\"holding_triggers\":")
  sb.write_string(@ev.json_string_array(self.holding_triggers))
  sb.write_string(",\"stage_reached\":")
  sb.write_string(@ev.json_string(self.stage_reached))
  sb.write_string(",\"receipt_digests\":")
  sb.write_string(@ev.json_string_array(self.receipt_digests))
  sb.write_string(",\"detail\":")
  sb.write_string(@ev.json_string(self.detail))
  sb.write_char('}')
  sb.to_string()
}

///|
/// Helper: look up a typed `x-*` string extension slot on a decoded `@ev.ReceiptV2`.
pub fn receipt_ext_string(r : @ev.ReceiptV2, key : String) -> String? {
  for slot in r.extensions() {
    if slot.key == key {
      match slot.value {
        @ev.ExtString(v) => return Some(v)
        _ => return None
      }
    }
  }
  None
}

///|
/// Helper: look up a typed `x-*` bool extension slot on a decoded `@ev.ReceiptV2`.
pub fn receipt_ext_bool(r : @ev.ReceiptV2, key : String) -> Bool? {
  for slot in r.extensions() {
    if slot.key == key {
      match slot.value {
        @ev.ExtBool(v) => return Some(v)
        _ => return None
      }
    }
  }
  None
}

///|
/// Helper: look up a typed `x-*` int extension slot on a decoded `@ev.ReceiptV2`.
pub fn receipt_ext_int(r : @ev.ReceiptV2, key : String) -> Int32? {
  for slot in r.extensions() {
    if slot.key == key {
      match slot.value {
        @ev.ExtInt(v) => return Some(v)
        _ => return None
      }
    }
  }
  None
}

///|
/// Helper: look up a typed `x-*` string-array extension slot on a decoded `@ev.ReceiptV2`.
pub fn receipt_ext_string_array(
  r : @ev.ReceiptV2,
  key : String,
) -> Array[String]? {
  for slot in r.extensions() {
    if slot.key == key {
      match slot.value {
        @ev.ExtStringArray(v) => return Some(v)
        _ => return None
      }
    }
  }
  None
}

///|
/// Canonical list of all 20 Q13 dual-prelude proved kernels called directly by
/// production code in `libs/coordinator/q13_pipeline.mbt` (`WD-SF-007`, `WD-SF-008`).
pub let proved_q13_kernels : Array[String] = [
  "@proofs.q13_stage_order_valid",
  "@proofs.q13_gate_receipt_issuable",
  "@proofs.q13_stage_advance_allowed",
  "@proofs.q13_stage2_attainable_target",
  "@proofs.q13_stage2_gate_admissible",
  "@proofs.q13_stage4a_done_eligible",
  "@proofs.q13_stage4a_candidate_accepts",
  "@proofs.q13_stage5_discharges_foreign_contracts",
  "@proofs.q13_candidate_monotonic_admissible",
  "@proofs.q13_benchmark_sample_count_valid",
  "@proofs.q13_abba_selector_accepts",
  "@proofs.q13_retry_decision",
  "@proofs.q13_next_checker_tool_error_streak",
  "@proofs.q13_checker_fault_should_open",
  "@proofs.q13_plateau_holds",
  "@proofs.q13_resolve_stop_trigger_code",
  "@proofs.q13_non_done_4a_return_stage",
  "@proofs.q13_contract_digest_route",
  "@proofs.q13_stage4b_fallback_decision",
  "@proofs.q13_stage6_fallback_decision",
]
