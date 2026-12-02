///|
/// Portable Silverfire CT configuration, workload specification, honest target-support
/// classification, `@core.ConstantTimeEvidenceReceipt` construction & admission gate,
/// and canonical JSON serialization (builds on all 4 targets).

///|
/// Default maximum allowed `|t|` statistic in milli-units (`4500L` == `4.500`).
pub const DEFAULT_MAX_ABS_T_MILLI : Int64 = 4500L

///|
/// Default minimum `|t|` statistic required from the built-in leaky positive control (`10000L` == `10.000`).
pub const DEFAULT_MIN_LEAKY_CONTROL_T_MILLI : Int64 = 10000L

///|
/// Default ECDSA suite identifier emitted in Silverfire ECDSA CT receipts.
pub const DEFAULT_ECDSA_SUITE_NAME : String = "SilverfireEcdsa"

///|
/// Configuration for a Silverfire dudect constant-time measurement batch.
#derive(Eq, Debug)
pub(all) struct CtBatchConfig {
  samples_per_class : Int
  warmup_iters : Int
  crop_percentile : Int
  inner_reps : Int
  seed : UInt64
  max_abs_t_milli : Int64
  min_leaky_control_t_milli : Int64
  pin_to_current_cpu : Bool
}

///|
/// Default v0.3.0 batch configuration:
/// 6,000 samples per class (12,000 raw -> ~11,400 p95-cropped >= 10,000 policy floor),
/// 512 warmup iterations, p95 cropping, `|t| < 4.500`, leaky positive control `|t| >= 10.000`.
pub fn CtBatchConfig::default() -> CtBatchConfig {
  {
    samples_per_class: 6000,
    warmup_iters: 512,
    crop_percentile: 95,
    inner_reps: 64,
    seed: 0x5346_4354_2026_0300UL,
    max_abs_t_milli: DEFAULT_MAX_ABS_T_MILLI,
    min_leaky_control_t_milli: DEFAULT_MIN_LEAKY_CONTROL_T_MILLI,
    pin_to_current_cpu: true,
  }
}

///|
/// Role of a timed workload inside a Silverfire CT verification suite.
#derive(Eq, Debug)
pub(all) enum CtWorkloadRole {
  CleanBaseline
  LeakyPositiveControl
  CandidatePrimitive
}

///|
/// Declarative specification of a constant-time test workload.
#derive(Eq, Debug)
pub(all) struct CtWorkloadSpec {
  name : String
  description : String
  role : CtWorkloadRole
  inner_reps : Int
}

///|
/// Completed empirical timing report for a single workload.
#derive(Eq, Debug)
pub(all) struct CtMeasurementReport {
  spec : CtWorkloadSpec
  wall_ns : UInt64
  stats : WelchTResult
  outcome : CtTimingOutcome
  passed : Bool
  sink_acc : UInt64
}

///|
/// Observed host hardware & cycle-timer resolution metadata recorded in the CT receipt.
/// `timer_freq_hz` reports the measured effective tick rate (e.g. ~62.5 MHz on
/// aarch64 Cortex-X925 when `cntvct_el0` steps by 16 ticks at 1 GHz `cntfrq_el0`).
#derive(Eq, Debug)
pub(all) struct CtHardwareMetadata {
  hostname : String
  arch : String
  kernel_release : String
  timer_source : String
  timer_freq_hz : UInt64
  nominal_timer_freq_hz : UInt64
  timer_tick_step_ticks : UInt64
  timer_step_ns_milli : Int64
  hwcap_dit : Bool
  pstate_dit : Int
  pinned_cpu : Int
  cpu_features : Array[String]
}

///|
/// Profile selecting mandatory linked-binary symbol families for `build_ct_receipt`
/// (`V032-H-004`). Omitting any required family fails receipt admission even if all
/// reported symbols pass instruction checks.
#derive(Eq, Debug)
pub(all) enum CtReceiptProfile {
  GenericPrimitive
  EcdsaHarness
  ShippedSigner
  SafeGcd30
  Custom(Array[(String, Array[String])])
}

///|
/// Return the mandatory `(family_name, candidate_patterns)` table for a receipt profile.
pub fn required_symbol_families_for_profile(
  profile : CtReceiptProfile,
) -> Array[(String, Array[String])] {
  match profile {
    GenericPrimitive => []
    EcdsaHarness => default_required_ecdsa_symbol_families()
    ShippedSigner => default_required_shipped_signer_symbol_families()
    SafeGcd30 => default_required_safegcd30_symbol_families()
    Custom(fams) => fams
  }
}

///|
/// Infer a default `CtReceiptProfile` from `primitive_id` when the caller omits
/// an explicit `profile` argument so ECDSA / shipped-signer / SafeGCD30 receipts
/// fail closed on missing required symbol families (`V032-H-004`).
pub fn infer_ct_receipt_profile(primitive_id : String) -> CtReceiptProfile {
  let lower = ascii_lower(primitive_id)
  if lower.contains("shipped_signer") || lower.contains("shipped-signer") {
    ShippedSigner
  } else if lower.contains("ecdsa") {
    EcdsaHarness
  } else if lower.contains("safegcd30") || lower.contains("sg30") {
    SafeGcd30
  } else {
    GenericPrimitive
  }
}

///|
/// Non-timing binary/source audit inputs bound into `@core.ConstantTimeEvidenceReceipt`.
/// `objdump_scan` MUST represent a real executed `objdump -d` scan bound to the
/// target binary's live SHA-256 — unexecuted scans never promote to `TargetVerified`.
#derive(Eq, Debug)
pub(all) struct CtAuditMetadata {
  suite_name : String
  tuple : @core.ConstantTimeTuple
  leakage_model : @core.LeakageModel
  objdump_scan : ObjdumpScanResult
  tool_limitations : Array[String]
}

///|
/// Complete Silverfire CT suite output including baseline, leaky positive control,
/// candidate workloads, `@core.ConstantTimeEvidenceReceipt`, and strict gate verdict.
#derive(Eq, Debug)
pub(all) struct CtSuiteReport {
  suite_name : String
  config : CtBatchConfig
  hardware : CtHardwareMetadata
  objdump_scan : ObjdumpScanResult
  expected_tuple : @core.ConstantTimeTuple
  clean_baseline : CtMeasurementReport
  leaky_control : CtMeasurementReport
  workloads : Array[CtMeasurementReport]
  max_workload_name : String
  max_workload_abs_t_milli : Int64
  min_workload_cropped_samples : Int64
  receipt : @core.ConstantTimeEvidenceReceipt
  policy : @core.ConstantTimeGatePolicy
  verdict : @core.ConstantTimeGateVerdict
}

///|
/// Honest target-level constant-time support posture (`SCR-002`, `CRYPTO-Q2`).
/// Admits ONLY `TargetArch::Native`; rejects `Wasm`, `WasmGc`, and `Js` as `Unsupported`.
pub fn check_target_ct_supported(
  target : @crypto_types.TargetArch,
) -> @core.EvidenceCheckStatus {
  match target {
    @crypto_types.TargetArch::Native => @core.EvidenceCheckStatus::Passed
    @crypto_types.TargetArch::Wasm => @core.EvidenceCheckStatus::Unsupported
    @crypto_types.TargetArch::WasmGc => @core.EvidenceCheckStatus::Unsupported
    @crypto_types.TargetArch::Js => @core.EvidenceCheckStatus::Unsupported
  }
}

///|
/// Boolean convenience helper for `check_target_ct_supported`.
pub fn is_target_ct_supported(target : @crypto_types.TargetArch) -> Bool {
  check_target_ct_supported(target) == @core.EvidenceCheckStatus::Passed
}

///|
/// Evaluate a single timing measurement into `Pass`, `Fail`, or `Unknown(reason)`.
/// Enforces post-crop per-class sample floor (`>= max(min_per_class, 2)`, default
/// `DEFAULT_MIN_SAMPLES_PER_CLASS = 100` for release admission), zero-variance
/// rejection, and timer-resolution checks. Degenerate cropped classes and
/// zero-variance/unresolved measurements ALWAYS return `Unknown(_)`, NEVER `Pass`.
pub fn evaluate_measurement_outcome(
  role : CtWorkloadRole,
  stats : WelchTResult,
  cfg : CtBatchConfig,
  min_samples : Int64,
  timer_step_ticks? : UInt64 = 0UL,
  min_per_class? : Int64 = DEFAULT_MIN_SAMPLES_PER_CLASS,
) -> CtTimingOutcome {
  let is_leaky = match role {
    LeakyPositiveControl => true
    CleanBaseline | CandidatePrimitive => false
  }
  classify_welch_outcome(
    is_leaky,
    stats,
    cfg.max_abs_t_milli,
    cfg.min_leaky_control_t_milli,
    min_samples,
    timer_step_ticks~,
    min_per_class~,
  )
}

///|
/// Evaluate whether a single measurement strictly passes its role threshold under `cfg`.
/// Returns `false` for both `Fail` and `Unknown(_)` (including degenerate cropped
/// classes and zero-variance runs).
pub fn evaluate_measurement_passed(
  role : CtWorkloadRole,
  stats : WelchTResult,
  cfg : CtBatchConfig,
  min_samples : Int64,
  timer_step_ticks? : UInt64 = 0UL,
  min_per_class? : Int64 = DEFAULT_MIN_SAMPLES_PER_CLASS,
) -> Bool {
  evaluate_measurement_outcome(
    role,
    stats,
    cfg,
    min_samples,
    timer_step_ticks~,
    min_per_class~,
  ) ==
  CtTimingOutcome::Pass
}

///|
fn build_hardware_profile_string(hw : CtHardwareMetadata) -> String {
  let host = if hw.hostname.length() > 0 { hw.hostname } else { "unknown-host" }
  let arch = if hw.arch.length() > 0 { hw.arch } else { "unknown-arch" }
  let kern = if hw.kernel_release.length() > 0 {
    hw.kernel_release
  } else {
    "unknown-kernel"
  }
  host + "-" + arch + "-" + kern
}

///|
fn is_outcome_unknown(o : CtTimingOutcome) -> Bool {
  match o {
    Unknown(_) => true
    _ => false
  }
}

///|
/// Construct a `@core.ConstantTimeEvidenceReceipt` from real empirical reports
/// and validate it strictly through `@core.validate_constant_time_receipt`
/// against an INDEPENDENT caller-supplied `expected_tuple` (never comparing a
/// tuple variable with itself!).
///
/// Honest fail-closed guarantees:
/// - Non-native targets (`Wasm`, `WasmGc`, `Js`) record `timing.status = Unsupported`
///   and `evidence_tier = StaticSourceOnly`, failing closed as `Rejected`.
/// - Any workload with `zero_variance` or `Unknown(TimerResolutionInsufficient)`
///   fails closed (`StaticSourceOnly` -> `Rejected`); zero variance NEVER passes.
/// - Unexecuted or mismatched `objdump` scan (`scan_executed == false`, 0 symbols,
///   binary SHA-256 mismatch, or >= 1 forbidden branch/div finding) refuses to
///   promote to `TargetVerified` (`branch_trace.status = NotRun`/`Failed`).
/// - Any field difference between `audit.tuple` (observed) and `expected_tuple`
///   is caught by `@core.validate_constant_time_receipt` (`TupleMismatch`).
pub fn build_ct_receipt(
  cfg : CtBatchConfig,
  hardware : CtHardwareMetadata,
  audit : CtAuditMetadata,
  expected_tuple : @core.ConstantTimeTuple,
  clean_baseline : CtMeasurementReport,
  leaky_control : CtMeasurementReport,
  workloads : Array[CtMeasurementReport],
  policy? : @core.ConstantTimeGatePolicy = @core.ConstantTimeGatePolicy::default_v030(),
  profile? : CtReceiptProfile? = None,
  required_symbol_families? : Array[(String, Array[String])] = [],
) -> CtSuiteReport {
  let target_supported = is_target_ct_supported(audit.tuple.target)
  let step_ticks = hardware.timer_tick_step_ticks
  let release_min_per_class = DEFAULT_MIN_SAMPLES_PER_CLASS

  let mut max_abs_t : Int64 = 0L
  let mut max_name = ""
  let mut min_cropped : Int64 = 0x7FFF_FFFF_FFFF_FFFFL
  let mut min_class_samples : Int64 = 0x7FFF_FFFF_FFFF_FFFFL
  let mut any_workload_failed_or_unknown = false
  let checked_workloads : Array[CtMeasurementReport] = Array(
    capacity=workloads.length(),
  )
  for w in workloads {
    let w_outcome = evaluate_measurement_outcome(
      CandidatePrimitive,
      w.stats,
      cfg,
      policy.min_samples,
      timer_step_ticks=step_ticks,
      min_per_class=release_min_per_class,
    )
    let w_passed = w_outcome == CtTimingOutcome::Pass
    if !w_passed {
      any_workload_failed_or_unknown = true
    }
    checked_workloads.push({ ..w, outcome: w_outcome, passed: w_passed })
    if w.stats.abs_t_milli_ceil >= max_abs_t {
      max_abs_t = w.stats.abs_t_milli_ceil
      max_name = w.spec.name
    }
    if w.stats.cropped_samples < min_cropped {
      min_cropped = w.stats.cropped_samples
    }
    let w_min_cls = if w.stats.n0 < w.stats.n1 { w.stats.n0 } else { w.stats.n1 }
    if w_min_cls < min_class_samples {
      min_class_samples = w_min_cls
    }
  }
  if workloads.is_empty() {
    min_cropped = 0L
    min_class_samples = 0L
  }

  let clean_outcome = evaluate_measurement_outcome(
    CleanBaseline,
    clean_baseline.stats,
    cfg,
    policy.min_samples,
    timer_step_ticks=step_ticks,
    min_per_class=release_min_per_class,
  )
  let clean_min_cls = if clean_baseline.stats.n0 < clean_baseline.stats.n1 {
    clean_baseline.stats.n0
  } else {
    clean_baseline.stats.n1
  }
  if clean_min_cls < min_class_samples {
    min_class_samples = clean_min_cls
  }
  let clean_t = clean_baseline.stats.abs_t_milli_ceil
  let clean_passed = target_supported &&
    clean_outcome == CtTimingOutcome::Pass &&
    clean_min_cls >= release_min_per_class &&
    clean_t >= 0L &&
    clean_t < cfg.max_abs_t_milli &&
    clean_t < policy.max_allowed_abs_t_milli
  let checked_clean : CtMeasurementReport = {
    ..clean_baseline,
    outcome: clean_outcome,
    passed: clean_passed,
  }

  let leaky_outcome = evaluate_measurement_outcome(
    LeakyPositiveControl,
    leaky_control.stats,
    cfg,
    policy.min_samples,
    timer_step_ticks=step_ticks,
    min_per_class=release_min_per_class,
  )
  let leaky_min_cls = if leaky_control.stats.n0 < leaky_control.stats.n1 {
    leaky_control.stats.n0
  } else {
    leaky_control.stats.n1
  }
  if leaky_min_cls < min_class_samples {
    min_class_samples = leaky_min_cls
  }
  let leaky_t = leaky_control.stats.abs_t_milli_floor
  let leaky_detected = target_supported &&
    leaky_outcome == CtTimingOutcome::Pass &&
    leaky_min_cls >= release_min_per_class &&
    leaky_t >= cfg.min_leaky_control_t_milli &&
    leaky_t >= policy.min_positive_control_t_milli
  let checked_leaky : CtMeasurementReport = {
    ..leaky_control,
    outcome: leaky_outcome,
    passed: leaky_detected,
  }

  let timing_passed = target_supported &&
    !workloads.is_empty() &&
    !any_workload_failed_or_unknown &&
    min_cropped >= policy.min_samples &&
    min_class_samples >= release_min_per_class &&
    cfg.max_abs_t_milli > 0L &&
    cfg.max_abs_t_milli <= policy.max_allowed_abs_t_milli &&
    max_abs_t >= 0L &&
    max_abs_t < cfg.max_abs_t_milli &&
    max_abs_t < policy.max_allowed_abs_t_milli &&
    clean_passed &&
    leaky_detected

  let resolved_profile = match profile {
    Some(p) => p
    None => infer_ct_receipt_profile(audit.tuple.primitive_id)
  }
  let effective_required_families : Array[(String, Array[String])] = []
  let seen_family_names : Array[String] = []
  for fam in required_symbol_families_for_profile(resolved_profile) {
    let (fname, _) = fam
    if !array_contains_str(seen_family_names, fname) {
      seen_family_names.push(fname)
      effective_required_families.push(fam)
    }
  }
  for fam in required_symbol_families {
    let (fname, _) = fam
    if !array_contains_str(seen_family_names, fname) {
      seen_family_names.push(fname)
      effective_required_families.push(fam)
    }
  }

  let (objdump_gate_ok, objdump_gate_error) = match
    verify_objdump_scan_gate(
      audit.objdump_scan,
      audit.tuple.binary_digest,
      required_symbol_families=effective_required_families,
    ) {
    Ok(_) => (true, "")
    Err(msg) => (false, msg)
  }
  let scan_ran = audit.objdump_scan.scan_executed &&
    audit.objdump_scan.scanned_symbol_count > 0
  let branch_status = if !scan_ran {
    @core.EvidenceCheckStatus::NotRun
  } else if objdump_gate_ok {
    @core.EvidenceCheckStatus::Passed
  } else {
    @core.EvidenceCheckStatus::Failed
  }
  let operand_status = if !scan_ran {
    @core.EvidenceCheckStatus::NotRun
  } else if objdump_gate_ok {
    @core.EvidenceCheckStatus::Passed
  } else {
    @core.EvidenceCheckStatus::Failed
  }
  let branch_notes = if objdump_gate_error.length() > 0 {
    audit.objdump_scan.notes + " | gate_error: " + objdump_gate_error
  } else {
    audit.objdump_scan.notes
  }

  let all_passed = target_supported && timing_passed && objdump_gate_ok

  let timing_status = if !target_supported {
    @core.EvidenceCheckStatus::Unsupported
  } else if timing_passed {
    @core.EvidenceCheckStatus::Passed
  } else if is_outcome_unknown(clean_outcome) || is_outcome_unknown(leaky_outcome) {
    @core.EvidenceCheckStatus::Failed
  } else {
    @core.EvidenceCheckStatus::Failed
  }

  let receipt : @core.ConstantTimeEvidenceReceipt = {
    schema_version: @core.CT_EVIDENCE_SCHEMA_VERSION,
    tuple: audit.tuple,
    leakage_model: audit.leakage_model,
    evidence_tier: if all_passed {
      @core.ConstantTimeEvidenceTier::TargetVerified
    } else {
      @core.ConstantTimeEvidenceTier::StaticSourceOnly
    },
    branch_trace: {
      status: branch_status,
      tool_name: audit.objdump_scan.tool_name,
      leak_count: audit.objdump_scan.branch_leak_count,
      notes: branch_notes,
    },
    operand_check: {
      status: operand_status,
      checked_instructions: audit.objdump_scan.checked_instructions,
      flagged_instructions: audit.objdump_scan.flagged_instructions,
    },
    timing: {
      status: timing_status,
      hardware_profile: build_hardware_profile_string(hardware),
      cpu_features: hardware.cpu_features,
      fixed_vs_random_samples: min_cropped,
      max_abs_t_statistic_milli: max_abs_t,
      threshold_t_statistic_milli: cfg.max_abs_t_milli,
      positive_control_detected: leaky_detected,
      positive_control_t_milli: leaky_t,
      clean_baseline_passed: clean_passed,
      clean_baseline_t_milli: clean_t,
    },
    tool_limitations: audit.tool_limitations,
  }

  // Non-tautological validation: compares observed `receipt.tuple` against
  // caller-supplied independent `expected_tuple`.
  let verdict = @core.validate_constant_time_receipt(
    receipt,
    expected_tuple,
    policy,
  )

  let suite_name = if audit.suite_name.length() > 0 {
    audit.suite_name
  } else {
    DEFAULT_ECDSA_SUITE_NAME
  }

  {
    suite_name,
    config: cfg,
    hardware,
    objdump_scan: audit.objdump_scan,
    expected_tuple,
    clean_baseline: checked_clean,
    leaky_control: checked_leaky,
    workloads: checked_workloads,
    max_workload_name: max_name,
    max_workload_abs_t_milli: max_abs_t,
    min_workload_cropped_samples: min_cropped,
    receipt,
    policy,
    verdict,
  }
}

///|
fn json_escape(s : String) -> String {
  let sb = StringBuilder(capacity=s.length() + 8)
  for c in s {
    if c == '"' {
      sb.write_string("\\\"")
    } else if c == '\\' {
      sb.write_string("\\\\")
    } else if c == '\n' {
      sb.write_string("\\n")
    } else if c == '\r' {
      sb.write_string("\\r")
    } else if c == '\t' {
      sb.write_string("\\t")
    } else {
      sb.write_char(c)
    }
  }
  sb.to_string()
}

///|
fn json_str_quoted(s : String) -> String {
  "\"" + json_escape(s) + "\""
}

///|
fn json_str_array(items : Array[String]) -> String {
  let sb = StringBuilder(capacity=items.length() * 24 + 4)
  sb.write_char('[')
  for i = 0; i < items.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    sb.write_string(json_str_quoted(items[i]))
  }
  sb.write_char(']')
  sb.to_string()
}

///|
fn role_label(r : CtWorkloadRole) -> String {
  match r {
    CleanBaseline => "clean_baseline"
    LeakyPositiveControl => "leaky_positive_control"
    CandidatePrimitive => "candidate_primitive"
  }
}

///|
fn outcome_label(o : CtTimingOutcome) -> String {
  match o {
    Pass => "Pass"
    Fail => "Fail"
    Unknown(ZeroVariance) => "Unknown(ZeroVariance)"
    Unknown(TimerResolutionInsufficient) => "Unknown(TimerResolutionInsufficient)"
    Unknown(InsufficientSamples) => "Unknown(InsufficientSamples)"
  }
}

///|
fn target_label(t : @crypto_types.TargetArch) -> String {
  match t {
    @crypto_types.TargetArch::Native => "native"
    @crypto_types.TargetArch::Wasm => "wasm"
    @crypto_types.TargetArch::WasmGc => "wasm-gc"
    @crypto_types.TargetArch::Js => "js"
  }
}

///|
fn status_label(s : @core.EvidenceCheckStatus) -> String {
  match s {
    @core.EvidenceCheckStatus::NotRun => "NotRun"
    @core.EvidenceCheckStatus::Passed => "Passed"
    @core.EvidenceCheckStatus::Failed => "Failed"
    @core.EvidenceCheckStatus::Unsupported => "Unsupported"
  }
}

///|
fn tier_label(t : @core.ConstantTimeEvidenceTier) -> String {
  match t {
    @core.ConstantTimeEvidenceTier::NotClaimed => "NotClaimed"
    @core.ConstantTimeEvidenceTier::StaticSourceOnly => "StaticSourceOnly"
    @core.ConstantTimeEvidenceTier::TargetVerified => "TargetVerified"
  }
}

///|
fn rejection_reason_label(r : @core.ConstantTimeRejectionReason) -> String {
  match r {
    UnsupportedSchemaVersion => "UnsupportedSchemaVersion"
    InvalidGatePolicy => "InvalidGatePolicy"
    EmptyTupleField(f) => "EmptyTupleField:" + f
    TupleMismatch(f) => "TupleMismatch:" + f
    InsufficientEvidenceTier => "InsufficientEvidenceTier"
    BranchOrAddressLeakDetected => "BranchOrAddressLeakDetected"
    OperandSensitiveInstructionFlagged => "OperandSensitiveInstructionFlagged"
    PermissiveReceiptThreshold => "PermissiveReceiptThreshold"
    EmpiricalTimingFailed => "EmpiricalTimingFailed"
    MissingPositiveControl => "MissingPositiveControl"
    MissingCleanBaseline => "MissingCleanBaseline"
    MissingHardwareOrLimitations => "MissingHardwareOrLimitations"
  }
}

///|
/// Format signed integer milli-units (e.g. `4500L` -> `"4.500"`, `-123L` -> `"-0.123"`).
pub fn format_milli_i64(v : Int64) -> String {
  let neg = v < 0L
  let abs_v = if neg { -v } else { v }
  let whole = abs_v / 1000L
  let frac = abs_v % 1000L
  let frac_str = if frac < 10L {
    "00" + frac.to_string()
  } else if frac < 100L {
    "0" + frac.to_string()
  } else {
    frac.to_string()
  }
  (if neg { "-" } else { "" }) + whole.to_string() + "." + frac_str
}

///|
fn measurement_to_json(m : CtMeasurementReport) -> String {
  let sb = StringBuilder(capacity=384)
  sb.write_string("{\"name\":")
  sb.write_string(json_str_quoted(m.spec.name))
  sb.write_string(",\"role\":")
  sb.write_string(json_str_quoted(role_label(m.spec.role)))
  sb.write_string(",\"description\":")
  sb.write_string(json_str_quoted(m.spec.description))
  sb.write_string(",\"inner_reps\":")
  sb.write_string(m.spec.inner_reps.to_string())
  sb.write_string(",\"wall_ns\":")
  sb.write_string(m.wall_ns.to_string())
  sb.write_string(",\"raw_samples\":")
  sb.write_string(m.stats.raw_samples.to_string())
  sb.write_string(",\"cropped_samples\":")
  sb.write_string(m.stats.cropped_samples.to_string())
  sb.write_string(",\"n0\":")
  sb.write_string(m.stats.n0.to_string())
  sb.write_string(",\"n1\":")
  sb.write_string(m.stats.n1.to_string())
  sb.write_string(",\"p95_cutoff_ticks\":")
  sb.write_string(m.stats.p95_cutoff.to_string())
  sb.write_string(",\"zero_variance\":")
  sb.write_string(if m.stats.zero_variance { "true" } else { "false" })
  sb.write_string(",\"distinct_tick_values\":")
  sb.write_string(m.stats.distinct_tick_values.to_string())
  sb.write_string(",\"min_nonzero_tick_delta\":")
  sb.write_string(m.stats.min_nonzero_tick_delta.to_string())
  sb.write_string(",\"t_milli\":")
  sb.write_string(m.stats.t_milli.to_string())
  sb.write_string(",\"abs_t_milli\":")
  sb.write_string(m.stats.abs_t_milli.to_string())
  sb.write_string(",\"abs_t_milli_floor\":")
  sb.write_string(m.stats.abs_t_milli_floor.to_string())
  sb.write_string(",\"abs_t_formatted\":")
  sb.write_string(json_str_quoted(format_milli_i64(m.stats.abs_t_milli)))
  sb.write_string(",\"outcome\":")
  sb.write_string(json_str_quoted(outcome_label(m.outcome)))
  sb.write_string(",\"passed\":")
  sb.write_string(if m.passed { "true" } else { "false" })
  sb.write_char('}')
  sb.to_string()
}

///|
fn symbol_ct_policy_label(p : SymbolCtPolicy) -> String {
  match p {
    StrictBranchless => "StrictBranchless"
    PublicCountedLoop => "PublicCountedLoop"
    DivisionFreeCt => "DivisionFreeCt"
    Excluded => "Excluded"
  }
}

///|
fn audited_range_to_json(r : AuditedSymbolRange) -> String {
  let sb = StringBuilder(capacity=192)
  sb.write_string("{\"symbol\":")
  sb.write_string(json_str_quoted(r.symbol))
  sb.write_string(",\"canonical_name\":")
  sb.write_string(json_str_quoted(r.canonical_name))
  sb.write_string(",\"start_addr\":\"0x")
  sb.write_string(format_hex_u64(r.start_addr))
  sb.write_string("\",\"end_addr\":\"0x")
  sb.write_string(format_hex_u64(r.end_addr))
  sb.write_string("\",\"instruction_count\":")
  sb.write_string(r.instruction_count.to_string())
  sb.write_string(",\"policy\":")
  sb.write_string(json_str_quoted(symbol_ct_policy_label(r.policy)))
  sb.write_string(",\"passed\":")
  sb.write_string(if r.passed { "true" } else { "false" })
  sb.write_string(",\"inlined_into\":")
  sb.write_string(json_str_quoted(r.inlined_into))
  sb.write_char('}')
  sb.to_string()
}

///|
/// Serialize a complete `CtSuiteReport` into canonical JSON suitable for
/// persistence as a Silverfire constant-time evidence artifact.
pub fn suite_report_to_json(report : CtSuiteReport) -> String {
  let sb = StringBuilder(capacity=2048)
  sb.write_string("{\"schema\":\"silverfire.ct.receipt.v1\"")
  sb.write_string(",\"schema_version\":")
  sb.write_string(report.receipt.schema_version.to_string())
  sb.write_string(",\"verdict\":")
  match report.verdict {
    @core.ConstantTimeGateVerdict::Admitted => {
      sb.write_string("\"Admitted\",\"verdict_code\":0,\"rejection_reasons\":[]")
    }
    @core.ConstantTimeGateVerdict::Rejected(code, reasons) => {
      sb.write_string("\"Rejected\",\"verdict_code\":")
      sb.write_string(code.code().to_string())
      sb.write_string(",\"rejection_reasons\":")
      let labels : Array[String] = []
      for r in reasons {
        labels.push(rejection_reason_label(r))
      }
      sb.write_string(json_str_array(labels))
    }
  }
  sb.write_string(",\"evidence_tier\":")
  sb.write_string(json_str_quoted(tier_label(report.receipt.evidence_tier)))
  sb.write_string(",\"tuple\":{\"primitive_id\":")
  sb.write_string(json_str_quoted(report.receipt.tuple.primitive_id))
  sb.write_string(",\"suite\":")
  sb.write_string(json_str_quoted(report.suite_name))
  sb.write_string(",\"target\":")
  sb.write_string(json_str_quoted(target_label(report.receipt.tuple.target)))
  sb.write_string(",\"source_digest\":")
  sb.write_string(json_str_quoted(report.receipt.tuple.source_digest))
  sb.write_string(",\"build_flags\":")
  sb.write_string(json_str_array(report.receipt.tuple.build_flags))
  sb.write_string(",\"toolchain_version\":")
  sb.write_string(json_str_quoted(report.receipt.tuple.toolchain_version))
  sb.write_string(",\"binary_digest\":")
  sb.write_string(json_str_quoted(report.receipt.tuple.binary_digest))
  sb.write_string(",\"target_binary_path\":")
  sb.write_string(json_str_quoted(report.objdump_scan.target_binary_path))
  sb.write_string(",\"target_binary_sha256\":")
  sb.write_string(json_str_quoted(report.objdump_scan.target_binary_sha256))
  sb.write_string("}")
  sb.write_string(",\"objdump_scan\":{\"scan_executed\":")
  sb.write_string(if report.objdump_scan.scan_executed { "true" } else { "false" })
  sb.write_string(",\"tool_name\":")
  sb.write_string(json_str_quoted(report.objdump_scan.tool_name))
  sb.write_string(",\"target_binary_path\":")
  sb.write_string(json_str_quoted(report.objdump_scan.target_binary_path))
  sb.write_string(",\"target_binary_sha256\":")
  sb.write_string(json_str_quoted(report.objdump_scan.target_binary_sha256))
  sb.write_string(",\"scanned_symbol_count\":")
  sb.write_string(report.objdump_scan.scanned_symbol_count.to_string())
  sb.write_string(",\"scanned_instruction_count\":")
  sb.write_string(report.objdump_scan.scanned_instruction_count.to_string())
  sb.write_string(",\"branchless_kernel_count\":")
  sb.write_string(report.objdump_scan.branchless_kernel_count.to_string())
  sb.write_string(",\"mul_instruction_count\":")
  sb.write_string(report.objdump_scan.mul_instruction_count.to_string())
  sb.write_string(",\"branch_leak_count\":")
  sb.write_string(report.objdump_scan.branch_leak_count.to_string())
  sb.write_string(",\"flagged_instructions\":")
  sb.write_string(json_str_array(report.objdump_scan.flagged_instructions))
  sb.write_string(",\"flagged_findings\":")
  sb.write_string(json_str_array(report.objdump_scan.flagged_findings))
  sb.write_string(",\"resolution_errors\":")
  sb.write_string(json_str_array(report.objdump_scan.resolution_errors))
  sb.write_string(",\"inspected_symbols\":")
  sb.write_string(json_str_array(report.objdump_scan.inspected_symbols))
  sb.write_string(",\"audited_ranges\":[")
  for i = 0; i < report.objdump_scan.audited_ranges.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    sb.write_string(audited_range_to_json(report.objdump_scan.audited_ranges[i]))
  }
  sb.write_string("]}")
  sb.write_string(",\"hardware\":{\"hostname\":")
  sb.write_string(json_str_quoted(report.hardware.hostname))
  sb.write_string(",\"arch\":")
  sb.write_string(json_str_quoted(report.hardware.arch))
  sb.write_string(",\"kernel_release\":")
  sb.write_string(json_str_quoted(report.hardware.kernel_release))
  sb.write_string(",\"timer_source\":")
  sb.write_string(json_str_quoted(report.hardware.timer_source))
  sb.write_string(",\"timer_freq_hz\":")
  sb.write_string(report.hardware.timer_freq_hz.to_string())
  sb.write_string(",\"nominal_timer_freq_hz\":")
  sb.write_string(report.hardware.nominal_timer_freq_hz.to_string())
  sb.write_string(",\"timer_tick_step_ticks\":")
  sb.write_string(report.hardware.timer_tick_step_ticks.to_string())
  sb.write_string(",\"timer_step_ns_milli\":")
  sb.write_string(report.hardware.timer_step_ns_milli.to_string())
  sb.write_string(",\"hwcap_dit\":")
  sb.write_string(if report.hardware.hwcap_dit { "true" } else { "false" })
  sb.write_string(",\"pstate_dit\":")
  sb.write_string(report.hardware.pstate_dit.to_string())
  sb.write_string(",\"pinned_cpu\":")
  sb.write_string(report.hardware.pinned_cpu.to_string())
  sb.write_string(",\"cpu_features\":")
  sb.write_string(json_str_array(report.hardware.cpu_features))
  sb.write_string("}")
  let mut min_class_samples = if report.clean_baseline.stats.n0 <
    report.clean_baseline.stats.n1 {
    report.clean_baseline.stats.n0
  } else {
    report.clean_baseline.stats.n1
  }
  let leaky_min_cls = if report.leaky_control.stats.n0 <
    report.leaky_control.stats.n1 {
    report.leaky_control.stats.n0
  } else {
    report.leaky_control.stats.n1
  }
  if leaky_min_cls < min_class_samples {
    min_class_samples = leaky_min_cls
  }
  for w in report.workloads {
    let w_min_cls = if w.stats.n0 < w.stats.n1 { w.stats.n0 } else { w.stats.n1 }
    if w_min_cls < min_class_samples {
      min_class_samples = w_min_cls
    }
  }
  if report.workloads.is_empty() {
    min_class_samples = 0L
  }
  sb.write_string(",\"policy\":{\"max_allowed_abs_t_milli\":")
  sb.write_string(report.policy.max_allowed_abs_t_milli.to_string())
  sb.write_string(",\"min_positive_control_t_milli\":")
  sb.write_string(report.policy.min_positive_control_t_milli.to_string())
  sb.write_string(",\"min_samples\":")
  sb.write_string(report.policy.min_samples.to_string())
  sb.write_string(",\"min_samples_per_class\":")
  sb.write_string(DEFAULT_MIN_SAMPLES_PER_CLASS.to_string())
  sb.write_string("}")
  sb.write_string(",\"timing_summary\":{\"status\":")
  sb.write_string(json_str_quoted(status_label(report.receipt.timing.status)))
  sb.write_string(",\"max_workload_name\":")
  sb.write_string(json_str_quoted(report.max_workload_name))
  sb.write_string(",\"max_abs_t_milli\":")
  sb.write_string(report.max_workload_abs_t_milli.to_string())
  sb.write_string(",\"min_cropped_samples\":")
  sb.write_string(report.min_workload_cropped_samples.to_string())
  sb.write_string(",\"min_cropped_class_samples\":")
  sb.write_string(min_class_samples.to_string())
  sb.write_string(",\"clean_baseline_passed\":")
  sb.write_string(if report.receipt.timing.clean_baseline_passed { "true" } else { "false" })
  sb.write_string(",\"positive_control_detected\":")
  sb.write_string(if report.receipt.timing.positive_control_detected { "true" } else { "false" })
  sb.write_string("}")
  sb.write_string(",\"clean_baseline\":")
  sb.write_string(measurement_to_json(report.clean_baseline))
  sb.write_string(",\"leaky_control\":")
  sb.write_string(measurement_to_json(report.leaky_control))
  sb.write_string(",\"workloads\":[")
  for i = 0; i < report.workloads.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    sb.write_string(measurement_to_json(report.workloads[i]))
  }
  sb.write_string("]")
  sb.write_string(",\"tool_limitations\":")
  sb.write_string(json_str_array(report.receipt.tool_limitations))
  sb.write_char('}')
  sb.to_string()
}
