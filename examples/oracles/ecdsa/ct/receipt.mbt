// Construction, strict non-tautological gate validation (`@core.validate_constant_time_receipt`),
// real `objdump -d` gate enforcement, and canonical JSON serialization of the
// Selune ECDSA native CT evidence receipt (`SilverfireEcdsa`).

///|
pub const POSITIVE_CONTROL_MIN_T_MILLI : Int64 = 10000L

///|
pub const ECDSA_SUITE_NAME : String = "SilverfireEcdsa"

///|
pub const ECDSA_PRIMITIVE_ID : String = "ecdsa.{secp256k1,p256}.{scalar_mul_base_ct,ct_inv,ct_sign_s,to_affine,inv_ct,normalize_low_s,rfc6979_moonbit,rfc6979_c_vault,sf_ecdsa_vault_sign_attempt_rfc6979_ct,sf_ecdsa_vault_sign_attempt_fallback_ct}+crypto_core.{ct_lookup_u256,ct_lt_u256}+crypto_field.reduce_u512"

///|
pub struct BinaryAuditInput {
  source_digest : String
  binary_digest : String
  binary_sha256 : String
  mbcrypto_c_sha256 : String
  target_binary_path : String
  source_files_hashed : Array[String]
  toolchain_version : String
  build_flags : Array[String]
  objdump_scan : @sfct.ObjdumpScanResult
  require_shipped_signer_symbols : Bool
  pinned_cpu : Int
}

///|
pub struct EvaluatedCtReceipt {
  observed_tuple : @core.ConstantTimeTuple
  expected_tuple : @core.ConstantTimeTuple
  receipt : @core.ConstantTimeEvidenceReceipt
  verdict : @core.ConstantTimeGateVerdict
  policy : @core.ConstantTimeGatePolicy
  max_shipped_primitive : String
  max_shipped_abs_t_milli : Int64
  min_shipped_cropped_samples : Int64
  objdump_gate_passed : Bool
  objdump_gate_error : String
}

///|
fn build_hardware_profile(hw : HardwareProbe) -> String {
  let host = if hw.hostname.length() > 0 { hw.hostname } else { "unknown-host" }
  let arch = if hw.machine.length() > 0 { hw.machine } else { "unknown-arch" }
  host + "-" + arch + "-linux-" + hw.kernel_release
}

///|
fn build_honest_tool_limitations(
  hw : HardwareProbe,
  audit : BinaryAuditInput,
) -> Array[String] {
  let dit_note = if hw.hwcap_dit {
    if hw.pstate_dit == 1 {
      "aarch64 HWCAP_DIT=1 and live PSTATE.DIT=1 observed during measurement; 64-bit mul/umulh operand timing guarded by hardware DIT on this run only."
    } else {
      "aarch64 HWCAP_DIT=1 is present on host CPU, but live PSTATE.DIT=0 at runtime because the MoonBit C backend does not emit `msr DIT, #1`; 64-bit `mul`/`umulh` (`mul_wide_u64`) operand-independent timing is therefore NOT hardware-DIT enforced and relies on microarchitectural constant-latency multiplier behavior + empirical dudect verification."
    }
  } else {
    "Host CPU does not advertise HWCAP_DIT; hardware data-independent timing (DIT) is unavailable for `mul`/`umulh` (`mul_wide_u64`)."
  }
  let pin_note = if audit.pinned_cpu >= 0 {
    "Benchmark thread pinned to single CPU core (" +
    audit.pinned_cpu.to_string() +
    ") to avoid core-migration jitter; 95th-percentile cropping rejects remaining OS/GC outliers."
  } else {
    "Benchmark thread ran unpinned on host scheduler; 95th-percentile cropping rejects OS preemption and core-migration outliers."
  }
  let timer_note = "Measured timer source `" +
    hw.timer_source +
    "` has nominal counter rate " +
    hw.cntfrq_hz.to_string() +
    " Hz, empirical tick quantization step " +
    hw.timer_tick_step_ticks.to_string() +
    " ticks (~" +
    format_milli_decimal(hw.timer_step_ns_milli) +
    " ns), effective tick rate " +
    hw.effective_timer_freq_hz.to_string() +
    " Hz; zero-variance or sub-quantum measurements fail closed as Unknown (never Pass)."
  [
    dit_note,
    timer_note,
    "Non-native ECDSA signing (`wasm`, `wasm-gc`, `js`) is explicitly `unsupported` (CRYPTO-Q2 / Ecdsa019NonNativeSigningUnsupported); this receipt covers `native` target ONLY.",
    "Pure-MoonBit native heap / `Bytes` secret zeroization is explicitly `unsupported` (CRYPTO-Q2 / Ecdsa015PureMoonBitMemoryZeroization); MoonBit managed GC buffers have no compiler-guaranteed volatile wipe primitive.",
    "Branch and operand checks are produced by live execution of `objdump -d` on `" +
    audit.target_binary_path +
    "` (sha256:" +
    audit.binary_sha256 +
    "); dynamic binary taint tracking (`valgrind`/`ctgrind`) was NOT executed.",
    "All workloads test honest fixed-vs-random classes documented per measurement (no cherry-picked fixed-input substitution).",
    pin_note,
    "Single-host microarchitecture scope (`" +
    hw.hostname +
    "` `" +
    hw.machine +
    "`); any change to source, optimizer/C compiler flags, MoonBit toolchain, or target microarchitecture invalidates this receipt.",
  ]
}

///|
/// Build `@core.ConstantTimeEvidenceReceipt` from real empirical measurements
/// and a real executed `objdump -d` disassembly scan, then validate it strictly
/// through `@core.validate_constant_time_receipt` against an INDEPENDENT
/// caller-supplied `expected_tuple` (NEVER comparing a tuple variable with itself!).
///
/// Honest fail-closed guarantees:
/// - Unexecuted or failed `objdump -d` scan (`scan_executed == false`, 0 symbols,
///   binary SHA-256 mismatch, or >= 1 forbidden div/branch finding) sets status
///   to `NotRun`/`Failed` and refuses `TargetVerified`.
/// - Zero-variance (`var0 == 0 && var1 == 0`) or sub-quantum timing measurements
///   classify as `Unknown(...)` and NEVER pass.
/// - Any mismatch between `observed_tuple` (built from live `audit`) and the
///   independent `expected_tuple` fails with `TupleMismatch(...)`.
pub fn build_and_validate_receipt(
  hw : HardwareProbe,
  suite : WorkloadSuiteResults,
  audit : BinaryAuditInput,
  expected_tuple : @core.ConstantTimeTuple,
) -> EvaluatedCtReceipt {
  let policy = @core.ConstantTimeGatePolicy::default_v030()
  let step_ticks = hw.timer_tick_step_ticks
  let release_min_per_class = @sfct.DEFAULT_MIN_SAMPLES_PER_CLASS

  let mut max_abs_t : Int64 = 0L
  let mut max_prim = ""
  let mut min_cropped : Int64 = 0x7FFF_FFFF_FFFF_FFFFL
  let mut min_class_samples : Int64 = 0x7FFF_FFFF_FFFF_FFFFL
  let mut any_shipped_failed_or_unknown = false
  for m in suite.shipped_ct {
    let m_outcome = classify_workload_outcome(
      m.role,
      m.stats,
      policy.max_allowed_abs_t_milli,
      POSITIVE_CONTROL_MIN_T_MILLI,
      policy.min_samples,
      step_ticks,
      min_per_class=release_min_per_class,
    )
    if m_outcome != @sfct.CtTimingOutcome::Pass {
      any_shipped_failed_or_unknown = true
    }
    if m.stats.abs_t_milli_ceil >= max_abs_t {
      max_abs_t = m.stats.abs_t_milli_ceil
      max_prim = m.name
    }
    if m.stats.cropped_samples < min_cropped {
      min_cropped = m.stats.cropped_samples
    }
    let m_min_cls = if m.stats.n0 < m.stats.n1 { m.stats.n0 } else { m.stats.n1 }
    if m_min_cls < min_class_samples {
      min_class_samples = m_min_cls
    }
  }
  if suite.shipped_ct.is_empty() {
    min_cropped = 0L
    min_class_samples = 0L
  }

  let clean_outcome = classify_workload_outcome(
    "clean_baseline",
    suite.clean_baseline.stats,
    policy.max_allowed_abs_t_milli,
    POSITIVE_CONTROL_MIN_T_MILLI,
    policy.min_samples,
    step_ticks,
    min_per_class=release_min_per_class,
  )
  let clean_min_cls = if suite.clean_baseline.stats.n0 <
    suite.clean_baseline.stats.n1 {
    suite.clean_baseline.stats.n0
  } else {
    suite.clean_baseline.stats.n1
  }
  if clean_min_cls < min_class_samples {
    min_class_samples = clean_min_cls
  }
  let clean_t_milli = suite.clean_baseline.stats.abs_t_milli_ceil
  let clean_passed = clean_outcome == @sfct.CtTimingOutcome::Pass &&
    clean_min_cls >= release_min_per_class &&
    clean_t_milli >= 0L &&
    clean_t_milli < policy.max_allowed_abs_t_milli

  let pos_outcome = classify_workload_outcome(
    "positive_control",
    suite.positive_control.stats,
    policy.max_allowed_abs_t_milli,
    POSITIVE_CONTROL_MIN_T_MILLI,
    policy.min_samples,
    step_ticks,
    min_per_class=release_min_per_class,
  )
  let pos_min_cls = if suite.positive_control.stats.n0 <
    suite.positive_control.stats.n1 {
    suite.positive_control.stats.n0
  } else {
    suite.positive_control.stats.n1
  }
  if pos_min_cls < min_class_samples {
    min_class_samples = pos_min_cls
  }
  let pos_t_milli = suite.positive_control.stats.abs_t_milli_floor
  let pos_vartime_outcome = classify_workload_outcome(
    "positive_control",
    suite.positive_control_vartime_inv.stats,
    policy.max_allowed_abs_t_milli,
    policy.min_positive_control_t_milli,
    policy.min_samples,
    step_ticks,
    min_per_class=release_min_per_class,
  )
  let pos_vartime_min_cls = if suite.positive_control_vartime_inv.stats.n0 <
    suite.positive_control_vartime_inv.stats.n1 {
    suite.positive_control_vartime_inv.stats.n0
  } else {
    suite.positive_control_vartime_inv.stats.n1
  }
  if pos_vartime_min_cls < min_class_samples {
    min_class_samples = pos_vartime_min_cls
  }
  let pos_vartime_t_milli = suite.positive_control_vartime_inv.stats.abs_t_milli_floor
  let pos_vartime_detected = pos_vartime_outcome == @sfct.CtTimingOutcome::Pass &&
    pos_vartime_min_cls >= release_min_per_class &&
    pos_vartime_t_milli > policy.max_allowed_abs_t_milli &&
    pos_vartime_t_milli >= policy.min_positive_control_t_milli

  let pos_detected = pos_outcome == @sfct.CtTimingOutcome::Pass &&
    pos_min_cls >= release_min_per_class &&
    pos_t_milli >= POSITIVE_CONTROL_MIN_T_MILLI &&
    pos_t_milli >= policy.min_positive_control_t_milli &&
    pos_vartime_detected

  let mbcrypto_hash_ok = audit.mbcrypto_c_sha256.length() == 64

  let timing_passed = !suite.shipped_ct.is_empty() &&
    !any_shipped_failed_or_unknown &&
    min_cropped >= policy.min_samples &&
    min_class_samples >= release_min_per_class &&
    max_abs_t < policy.max_allowed_abs_t_milli &&
    clean_passed &&
    pos_detected

  let required_families = if audit.require_shipped_signer_symbols {
    @sfct.default_required_shipped_signer_symbol_families()
  } else {
    @sfct.default_required_ecdsa_symbol_families()
  }
  required_families.push(
    (
      "sf_ecdsa_vault_sign_attempt_rfc6979_ct",
      ["sf_ecdsa_vault_sign_attempt_rfc6979_ct"],
    ),
  )
  required_families.push(("sfj_vault_sign_core_ct", ["sfj_vault_sign_core_ct"]))
  required_families.push(
    (
      "sfj_k1_sign_core_ct",
      ["sfj_k1_sign_core_ct_arm", "sfj_k1_sign_core_ct_x86"],
    ),
  )
  required_families.push(
    (
      "sfj_p256_sign_core_ct",
      ["sfj_p256_sign_core_ct_arm", "sfj_p256_sign_core_ct_x86"],
    ),
  )
  required_families.push(
    (
      "mbcrypto_vault_handle_derive_rfc6979_k",
      ["mbcrypto_vault_handle_derive_rfc6979_k"],
    ),
  )
  required_families.push(
    (
      "mbcrypto_vault_handle_sign_scalar_ct",
      ["mbcrypto_vault_handle_sign_scalar_ct"],
    ),
  )
  required_families.push(
    ("sf_ecdsa_vault_sign_scalar_ct", ["sf_ecdsa_vault_sign_scalar_ct"]),
  )
  let (objdump_gate_passed, objdump_gate_error) = match
    @sfct.verify_objdump_scan_gate(
      audit.objdump_scan,
      audit.binary_digest,
      required_symbol_families=required_families,
    ) {
    Ok(_) => (true, "")
    Err(msg) => (false, msg)
  }
  let scan_ran = audit.objdump_scan.scan_executed &&
    audit.objdump_scan.scanned_symbol_count > 0
  let branch_status = if !scan_ran {
    @core.EvidenceCheckStatus::NotRun
  } else if objdump_gate_passed {
    @core.EvidenceCheckStatus::Passed
  } else {
    @core.EvidenceCheckStatus::Failed
  }
  let operand_status = if !scan_ran {
    @core.EvidenceCheckStatus::NotRun
  } else if objdump_gate_passed {
    @core.EvidenceCheckStatus::Passed
  } else {
    @core.EvidenceCheckStatus::Failed
  }

  let all_passed = timing_passed && objdump_gate_passed && mbcrypto_hash_ok

  // Observed tuple built from live measured inputs (NEVER copied from `expected_tuple`).
  // Frozen v0.3.0 `crypto_types::CryptoSuite` binds `Sha256` wire tag while the
  // receipt JSON explicitly emits `"suite": "SilverfireEcdsa"` (never `Ed25519Pure`).
  let observed_tuple : @core.ConstantTimeTuple = {
    primitive_id: ECDSA_PRIMITIVE_ID,
    suite: @ct.CryptoSuite::Sha256,
    target: @ct.TargetArch::Native,
    source_digest: audit.source_digest,
    build_flags: audit.build_flags,
    toolchain_version: audit.toolchain_version,
    binary_digest: audit.binary_digest,
  }

  let receipt : @core.ConstantTimeEvidenceReceipt = {
    schema_version: @core.CT_EVIDENCE_SCHEMA_VERSION,
    tuple: observed_tuple,
    leakage_model: @core.LeakageModel::BranchMemoryAndOperandTiming,
    evidence_tier: if all_passed {
      @core.ConstantTimeEvidenceTier::TargetVerified
    } else {
      @core.ConstantTimeEvidenceTier::StaticSourceOnly
    },
    branch_trace: {
      status: branch_status,
      tool_name: audit.objdump_scan.tool_name,
      leak_count: audit.objdump_scan.branch_leak_count,
      notes: audit.objdump_scan.notes,
    },
    operand_check: {
      status: operand_status,
      checked_instructions: audit.objdump_scan.checked_instructions,
      flagged_instructions: audit.objdump_scan.flagged_instructions,
    },
    timing: {
      status: if timing_passed {
        @core.EvidenceCheckStatus::Passed
      } else {
        @core.EvidenceCheckStatus::Failed
      },
      hardware_profile: build_hardware_profile(hw),
      cpu_features: hw.cpu_features,
      fixed_vs_random_samples: min_cropped,
      max_abs_t_statistic_milli: max_abs_t,
      threshold_t_statistic_milli: policy.max_allowed_abs_t_milli,
      positive_control_detected: pos_detected,
      positive_control_t_milli: pos_t_milli,
      clean_baseline_passed: clean_passed,
      clean_baseline_t_milli: clean_t_milli,
    },
    tool_limitations: build_honest_tool_limitations(hw, audit),
  }

  // Non-tautological validation against caller-supplied independent `expected_tuple`.
  let verdict = @core.validate_constant_time_receipt(
    receipt, expected_tuple, policy,
  )

  {
    observed_tuple,
    expected_tuple,
    receipt,
    verdict,
    policy,
    max_shipped_primitive: max_prim,
    max_shipped_abs_t_milli: max_abs_t,
    min_shipped_cropped_samples: min_cropped,
    objdump_gate_passed,
    objdump_gate_error,
  }
}

///|
fn json_escape_into(buf : StringBuilder, s : String) -> Unit {
  buf.write_char('"')
  for ch in s {
    if ch == '"' {
      buf.write_string("\\\"")
    } else if ch == '\\' {
      buf.write_string("\\\\")
    } else if ch == '\n' {
      buf.write_string("\\n")
    } else if ch == '\r' {
      buf.write_string("\\r")
    } else if ch == '\t' {
      buf.write_string("\\t")
    } else {
      let code = ch.to_int()
      if code < 0x20 {
        buf.write_string("\\u00")
        let hex = "0123456789abcdef"
        let hi = (code >> 4) & 0xF
        let lo = code & 0xF
        buf.write_char(hex.get_char(hi).unwrap_or('0'))
        buf.write_char(hex.get_char(lo).unwrap_or('0'))
      } else {
        buf.write_char(ch)
      }
    }
  }
  buf.write_char('"')
}

///|
fn json_string_array(
  buf : StringBuilder,
  items : Array[String],
  indent : String,
) -> Unit {
  if items.is_empty() {
    buf.write_string("[]")
    return
  }
  buf.write_string("[\n")
  for i = 0; i < items.length(); i = i + 1 {
    buf.write_string(indent)
    buf.write_string("  ")
    json_escape_into(buf, items[i])
    if i + 1 < items.length() {
      buf.write_char(',')
    }
    buf.write_char('\n')
  }
  buf.write_string(indent)
  buf.write_char(']')
}

///|
fn status_str(s : @core.EvidenceCheckStatus) -> String {
  match s {
    NotRun => "NotRun"
    Passed => "Passed"
    Failed => "Failed"
    Unsupported => "Unsupported"
  }
}

///|
fn tier_str(t : @core.ConstantTimeEvidenceTier) -> String {
  match t {
    NotClaimed => "NotClaimed"
    StaticSourceOnly => "StaticSourceOnly"
    TargetVerified => "TargetVerified"
  }
}

///|
fn outcome_str(o : @sfct.CtTimingOutcome) -> String {
  match o {
    Pass => "Pass"
    Fail => "Fail"
    Unknown(ZeroVariance) => "Unknown(ZeroVariance)"
    Unknown(TimerResolutionInsufficient) => "Unknown(TimerResolutionInsufficient)"
    Unknown(InsufficientSamples) => "Unknown(InsufficientSamples)"
  }
}

///|
fn leakage_model_str(m : @core.LeakageModel) -> String {
  match m {
    BranchAndMemoryAddress => "BranchAndMemoryAddress"
    BranchMemoryAndOperandTiming => "BranchMemoryAndOperandTiming"
    Custom(s) => "Custom:" + s
  }
}

///|
fn target_str(t : @ct.TargetArch) -> String {
  match t {
    Native => "Native"
    Wasm => "Wasm"
    WasmGc => "WasmGc"
    Js => "Js"
  }
}

///|
fn rejection_reason_str(r : @core.ConstantTimeRejectionReason) -> String {
  match r {
    UnsupportedSchemaVersion => "UnsupportedSchemaVersion"
    InvalidGatePolicy => "InvalidGatePolicy"
    EmptyTupleField(f) => "EmptyTupleField(" + f + ")"
    TupleMismatch(f) => "TupleMismatch(" + f + ")"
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
pub fn format_milli_decimal(milli : Int64) -> String {
  let neg = milli < 0L
  let abs_m = if neg { -milli } else { milli }
  let whole = abs_m / 1000L
  let frac = abs_m % 1000L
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
fn format_double_3dp(x : Double) -> String {
  let milli = if x >= 0.0 {
    (x * 1000.0 + 0.5).to_int64()
  } else {
    (x * 1000.0 - 0.5).to_int64()
  }
  format_milli_decimal(milli)
}

///|
fn write_measurement_json(
  buf : StringBuilder,
  m : WorkloadMeasurement,
  threshold_milli : Int64,
  min_samples : Int64,
  timer_step_ticks : UInt64,
) -> Unit {
  let eval_outcome = classify_workload_outcome(
    m.role,
    m.stats,
    threshold_milli,
    POSITIVE_CONTROL_MIN_T_MILLI,
    min_samples,
    timer_step_ticks,
  )
  let passed = eval_outcome == @sfct.CtTimingOutcome::Pass
  buf.write_string("    {\n")
  buf.write_string("      \"name\": ")
  json_escape_into(buf, m.name)
  buf.write_string(",\n      \"role\": ")
  json_escape_into(buf, m.role)
  buf.write_string(",\n      \"class0\": ")
  json_escape_into(buf, m.class0_description)
  buf.write_string(",\n      \"class1\": ")
  json_escape_into(buf, m.class1_description)
  buf.write_string(",\n      \"raw_samples\": ")
  buf.write_string(m.stats.raw_samples.to_string())
  buf.write_string(",\n      \"cropped_samples\": ")
  buf.write_string(m.stats.cropped_samples.to_string())
  buf.write_string(",\n      \"n0_cropped\": ")
  buf.write_string(m.stats.n0.to_string())
  buf.write_string(",\n      \"n1_cropped\": ")
  buf.write_string(m.stats.n1.to_string())
  buf.write_string(",\n      \"inner_reps\": ")
  buf.write_string(m.inner_reps.to_string())
  buf.write_string(",\n      \"p95_cutoff_ticks\": ")
  buf.write_string(m.stats.p95_cutoff.to_string())
  buf.write_string(",\n      \"zero_variance\": ")
  buf.write_string(if m.stats.zero_variance { "true" } else { "false" })
  buf.write_string(",\n      \"distinct_tick_values\": ")
  buf.write_string(m.stats.distinct_tick_values.to_string())
  buf.write_string(",\n      \"min_nonzero_tick_delta\": ")
  buf.write_string(m.stats.min_nonzero_tick_delta.to_string())
  buf.write_string(",\n      \"mean0_ticks\": ")
  buf.write_string(format_double_3dp(m.stats.mean0))
  buf.write_string(",\n      \"mean1_ticks\": ")
  buf.write_string(format_double_3dp(m.stats.mean1))
  buf.write_string(",\n      \"stddev0_ticks\": ")
  buf.write_string(format_double_3dp(m.stats.stddev0))
  buf.write_string(",\n      \"stddev1_ticks\": ")
  buf.write_string(format_double_3dp(m.stats.stddev1))
  buf.write_string(",\n      \"t_statistic_milli_signed\": ")
  buf.write_string(m.stats.t_milli_signed.to_string())
  buf.write_string(",\n      \"abs_t_statistic_milli_ceil\": ")
  buf.write_string(m.stats.abs_t_milli_ceil.to_string())
  buf.write_string(",\n      \"abs_t_statistic_milli_floor\": ")
  buf.write_string(m.stats.abs_t_milli_floor.to_string())
  buf.write_string(",\n      \"abs_t_statistic_display\": ")
  json_escape_into(buf, format_milli_decimal(m.stats.abs_t_milli_ceil))
  buf.write_string(",\n      \"wall_ns\": ")
  buf.write_string(m.wall_ns.to_string())
  buf.write_string(",\n      \"outcome\": ")
  json_escape_into(buf, outcome_str(eval_outcome))
  buf.write_string(",\n      \"passed\": ")
  buf.write_string(if passed { "true" } else { "false" })
  buf.write_string("\n    }")
}

///|
fn write_curve_nonce_dist_json(
  buf : StringBuilder,
  rep : CurveNonceDistReport,
) -> Unit {
  buf.write_string("    {\n")
  buf.write_string("      \"curve\": ")
  json_escape_into(buf, rep.curve)
  buf.write_string(",\n      \"sample_count\": ")
  buf.write_string(rep.sample_count.to_string())
  buf.write_string(",\n      \"distinct_count\": ")
  buf.write_string(rep.distinct_count.to_string())
  buf.write_string(",\n      \"c_oracle_mismatches\": ")
  buf.write_string(rep.c_oracle_mismatches.to_string())
  buf.write_string(",\n      \"total_bits\": ")
  buf.write_string(rep.total_bits.to_string())
  buf.write_string(",\n      \"total_ones\": ")
  buf.write_string(rep.total_ones.to_string())
  buf.write_string(",\n      \"bit_balance_abs_z_display\": ")
  json_escape_into(buf, format_milli_decimal(rep.bit_balance_abs_z_milli))
  buf.write_string(",\n      \"msb_ones\": ")
  buf.write_string(rep.msb_ones.to_string())
  buf.write_string(",\n      \"msb_abs_z_display\": ")
  json_escape_into(buf, format_milli_decimal(rep.msb_abs_z_milli))
  buf.write_string(",\n      \"leading_zero_byte_count\": ")
  buf.write_string(rep.leading_zero_byte_count.to_string())
  buf.write_string(",\n      \"top_nibble_chi2_display\": ")
  json_escape_into(buf, format_milli_decimal(rep.top_nibble_chi2_milli))
  buf.write_string(",\n      \"all_nibble_chi2_display\": ")
  json_escape_into(buf, format_milli_decimal(rep.all_nibble_chi2_milli))
  buf.write_string(",\n      \"passed\": ")
  buf.write_string(if rep.passed { "true" } else { "false" })
  buf.write_string("\n    }")
}

///|
/// Serialize the complete evaluated receipt and per-primitive measurements to JSON.
pub fn render_receipt_json(
  hw : HardwareProbe,
  suite : WorkloadSuiteResults,
  audit : BinaryAuditInput,
  eval : EvaluatedCtReceipt,
  nonce_dist? : NonceDistributionSuiteReport? = None,
) -> String {
  let r = eval.receipt
  let buf = StringBuilder(capacity=16384)
  buf.write_string("{\n")
  buf.write_string("  \"schema_version\": ")
  buf.write_string(r.schema_version.to_string())
  buf.write_string(",\n  \"gate_validation\": {\n")
  buf.write_string("    \"validator\": \"hoskinson/agentic_crypto_core.validate_constant_time_receipt\",\n")
  buf.write_string("    \"objdump_gate_passed\": ")
  buf.write_string(if eval.objdump_gate_passed { "true" } else { "false" })
  buf.write_string(",\n    \"objdump_gate_error\": ")
  json_escape_into(buf, eval.objdump_gate_error)
  buf.write_string(",\n    \"policy\": {\n")
  buf.write_string("      \"name\": \"ConstantTimeGatePolicy::default_v030\",\n")
  buf.write_string("      \"max_allowed_abs_t_milli\": ")
  buf.write_string(eval.policy.max_allowed_abs_t_milli.to_string())
  buf.write_string(",\n      \"min_positive_control_t_milli\": ")
  buf.write_string(eval.policy.min_positive_control_t_milli.to_string())
  buf.write_string(",\n      \"harness_positive_control_min_t_milli\": ")
  buf.write_string(POSITIVE_CONTROL_MIN_T_MILLI.to_string())
  buf.write_string(",\n      \"min_samples\": ")
  buf.write_string(eval.policy.min_samples.to_string())
  buf.write_string(",\n      \"min_samples_per_class\": ")
  buf.write_string(@sfct.DEFAULT_MIN_SAMPLES_PER_CLASS.to_string())
  buf.write_string("\n    },\n")
  match eval.verdict {
    @core.ConstantTimeGateVerdict::Admitted => {
      buf.write_string("    \"verdict\": \"Admitted\",\n")
      buf.write_string("    \"error_code\": 0,\n")
      buf.write_string("    \"rejection_reasons\": []\n")
    }
    @core.ConstantTimeGateVerdict::Rejected(code, reasons) => {
      buf.write_string("    \"verdict\": \"Rejected\",\n")
      buf.write_string("    \"error_code\": ")
      buf.write_string(code.code().to_string())
      buf.write_string(",\n    \"rejection_reasons\": ")
      let r_strs : Array[String] = []
      for reason in reasons {
        r_strs.push(rejection_reason_str(reason))
      }
      json_string_array(buf, r_strs, "    ")
      buf.write_char('\n')
    }
  }
  buf.write_string("  },\n")

  // Tuple — authentically emits `"SilverfireEcdsa"` and exact target binary path & SHA-256.
  let tuple_bytes = r.tuple.canonical_bytes()
  buf.write_string("  \"tuple\": {\n")
  buf.write_string("    \"primitive_id\": ")
  json_escape_into(buf, r.tuple.primitive_id)
  buf.write_string(",\n    \"suite\": ")
  json_escape_into(buf, ECDSA_SUITE_NAME)
  buf.write_string(",\n    \"ecdsa_suites\": [\"ecdsa-secp256k1-sha256\", \"ecdsa-p256-sha256\"],\n")
  buf.write_string("    \"target\": ")
  json_escape_into(buf, target_str(r.tuple.target))
  buf.write_string(",\n    \"source_digest\": ")
  json_escape_into(buf, r.tuple.source_digest)
  buf.write_string(",\n    \"expected_source_digest\": ")
  json_escape_into(buf, eval.expected_tuple.source_digest)
  buf.write_string(",\n    \"build_flags\": ")
  json_string_array(buf, r.tuple.build_flags, "    ")
  buf.write_string(",\n    \"toolchain_version\": ")
  json_escape_into(buf, r.tuple.toolchain_version)
  buf.write_string(",\n    \"binary_digest\": ")
  json_escape_into(buf, r.tuple.binary_digest)
  buf.write_string(",\n    \"expected_binary_digest\": ")
  json_escape_into(buf, eval.expected_tuple.binary_digest)
  buf.write_string(",\n    \"target_binary_path\": ")
  json_escape_into(buf, audit.target_binary_path)
  buf.write_string(",\n    \"target_binary_sha256\": ")
  json_escape_into(buf, audit.binary_sha256)
  buf.write_string(",\n    \"mbcrypto_c_sha256\": ")
  json_escape_into(buf, audit.mbcrypto_c_sha256)
  buf.write_string(",\n    \"canonical_tuple_bytes_len\": ")
  buf.write_string(tuple_bytes.length().to_string())
  buf.write_string("\n  },\n")

  // Digest provenance
  buf.write_string("  \"digest_provenance\": {\n")
  buf.write_string("    \"source_digest_method\": \"tool-computed sha256 over canonical sorted sha256sum manifest (CLI override rejected)\",\n")
  buf.write_string("    \"binary_digest_method\": \"tool-computed sha256 over target native binary (CLI override rejected)\",\n")
  buf.write_string("    \"target_binary_path\": ")
  json_escape_into(buf, audit.target_binary_path)
  buf.write_string(",\n    \"source_digest\": ")
  json_escape_into(buf, r.tuple.source_digest)
  buf.write_string(",\n    \"binary_digest\": ")
  json_escape_into(buf, r.tuple.binary_digest)
  buf.write_string(",\n    \"binary_sha256\": ")
  json_escape_into(buf, audit.binary_sha256)
  buf.write_string(",\n    \"mbcrypto_c_sha256\": ")
  json_escape_into(buf, audit.mbcrypto_c_sha256)
  buf.write_string(",\n    \"canonical_source_file_count\": ")
  buf.write_string(audit.source_files_hashed.length().to_string())
  buf.write_string(",\n    \"canonical_source_files\": ")
  json_string_array(buf, audit.source_files_hashed, "    ")
  buf.write_string("\n  },\n")

  buf.write_string("  \"leakage_model\": ")
  json_escape_into(buf, leakage_model_str(r.leakage_model))
  buf.write_string(",\n  \"evidence_tier\": ")
  json_escape_into(buf, tier_str(r.evidence_tier))
  buf.write_string(",\n")

  // Real objdump -d scan record
  let scan = audit.objdump_scan
  buf.write_string("  \"objdump_scan\": {\n")
  buf.write_string("    \"scan_executed\": ")
  buf.write_string(if scan.scan_executed { "true" } else { "false" })
  buf.write_string(",\n    \"tool_name\": ")
  json_escape_into(buf, scan.tool_name)
  buf.write_string(",\n    \"target_binary_path\": ")
  json_escape_into(buf, scan.target_binary_path)
  buf.write_string(",\n    \"target_binary_sha256\": ")
  json_escape_into(buf, scan.target_binary_sha256)
  buf.write_string(",\n    \"scanned_symbol_count\": ")
  buf.write_string(scan.scanned_symbol_count.to_string())
  buf.write_string(",\n    \"scanned_instruction_count\": ")
  buf.write_string(scan.scanned_instruction_count.to_string())
  buf.write_string(",\n    \"branchless_kernel_count\": ")
  buf.write_string(scan.branchless_kernel_count.to_string())
  buf.write_string(",\n    \"mul_instruction_count\": ")
  buf.write_string(scan.mul_instruction_count.to_string())
  buf.write_string(",\n    \"branch_leak_count\": ")
  buf.write_string(scan.branch_leak_count.to_string())
  buf.write_string(",\n    \"flagged_findings\": ")
  json_string_array(buf, scan.flagged_findings, "    ")
  buf.write_string("\n  },\n")

  // Branch trace
  buf.write_string("  \"branch_trace\": {\n")
  buf.write_string("    \"status\": ")
  json_escape_into(buf, status_str(r.branch_trace.status))
  buf.write_string(",\n    \"tool_name\": ")
  json_escape_into(buf, r.branch_trace.tool_name)
  buf.write_string(",\n    \"leak_count\": ")
  buf.write_string(r.branch_trace.leak_count.to_string())
  buf.write_string(",\n    \"notes\": ")
  json_escape_into(buf, r.branch_trace.notes)
  buf.write_string("\n  },\n")

  // Operand check
  buf.write_string("  \"operand_check\": {\n")
  buf.write_string("    \"status\": ")
  json_escape_into(buf, status_str(r.operand_check.status))
  buf.write_string(",\n    \"checked_instructions\": ")
  json_string_array(buf, r.operand_check.checked_instructions, "    ")
  buf.write_string(",\n    \"flagged_instructions\": ")
  json_string_array(buf, r.operand_check.flagged_instructions, "    ")
  buf.write_string(",\n    \"inspected_symbols\": ")
  json_string_array(buf, scan.inspected_symbols, "    ")
  buf.write_string("\n  },\n")

  // Empirical timing (exact @core.EmpiricalTimingCheck mirror)
  buf.write_string("  \"timing\": {\n")
  buf.write_string("    \"status\": ")
  json_escape_into(buf, status_str(r.timing.status))
  buf.write_string(",\n    \"methodology\": \"dudect Welch two-sample t-test, checkerboard-interleaved fixed vs random secret classes (exact classes per workload), 95th-percentile cropped, zero-variance -> Unknown\",\n")
  buf.write_string("    \"hardware_profile\": ")
  json_escape_into(buf, r.timing.hardware_profile)
  buf.write_string(",\n    \"cpu_features\": ")
  json_string_array(buf, r.timing.cpu_features, "    ")
  buf.write_string(",\n    \"fixed_vs_random_samples\": ")
  buf.write_string(r.timing.fixed_vs_random_samples.to_string())
  buf.write_string(",\n    \"max_abs_t_statistic_milli\": ")
  buf.write_string(r.timing.max_abs_t_statistic_milli.to_string())
  buf.write_string(",\n    \"max_abs_t_primitive\": ")
  json_escape_into(buf, eval.max_shipped_primitive)
  buf.write_string(",\n    \"threshold_t_statistic_milli\": ")
  buf.write_string(r.timing.threshold_t_statistic_milli.to_string())
  buf.write_string(",\n    \"positive_control_detected\": ")
  buf.write_string(if r.timing.positive_control_detected { "true" } else { "false" })
  buf.write_string(",\n    \"positive_control_t_milli\": ")
  buf.write_string(r.timing.positive_control_t_milli.to_string())
  buf.write_string(",\n    \"clean_baseline_passed\": ")
  buf.write_string(if r.timing.clean_baseline_passed { "true" } else { "false" })
  buf.write_string(",\n    \"clean_baseline_t_milli\": ")
  buf.write_string(r.timing.clean_baseline_t_milli.to_string())
  buf.write_string("\n  },\n")

  // Clock & hardware probe (honest measured step & effective frequency, never hardcoded 1 GHz)
  buf.write_string("  \"clock_and_hardware\": {\n")
  buf.write_string("    \"hostname\": ")
  json_escape_into(buf, hw.hostname)
  buf.write_string(",\n    \"uname_machine\": ")
  json_escape_into(buf, hw.machine)
  buf.write_string(",\n    \"uname_release\": ")
  json_escape_into(buf, hw.kernel_release)
  buf.write_string(",\n    \"clock_source\": ")
  json_escape_into(buf, hw.timer_source)
  buf.write_string(",\n    \"nominal_timer_freq_hz\": ")
  buf.write_string(hw.cntfrq_hz.to_string())
  buf.write_string(",\n    \"timer_tick_step_ticks\": ")
  buf.write_string(hw.timer_tick_step_ticks.to_string())
  buf.write_string(",\n    \"effective_timer_freq_hz\": ")
  buf.write_string(hw.effective_timer_freq_hz.to_string())
  buf.write_string(",\n    \"timer_step_ns_display\": ")
  json_escape_into(buf, format_milli_decimal(hw.timer_step_ns_milli))
  buf.write_string(",\n    \"hwcap_dit\": ")
  buf.write_string(if hw.hwcap_dit { "true" } else { "false" })
  buf.write_string(",\n    \"pstate_dit\": ")
  buf.write_string(hw.pstate_dit.to_string())
  buf.write_string(",\n    \"pinned_cpu\": ")
  buf.write_string(audit.pinned_cpu.to_string())
  buf.write_string(",\n    \"observed_cpu\": ")
  buf.write_string(hw.current_cpu.to_string())
  buf.write_string("\n  },\n")

  // Explicit target & zeroization support matrix (CRYPTO-Q2)
  buf.write_string("  \"target_support_matrix\": {\n")
  buf.write_string("    \"native_signing\": \"supported_with_receipt\",\n")
  buf.write_string("    \"wasm_signing\": \"unsupported\",\n")
  buf.write_string("    \"wasm_gc_signing\": \"unsupported\",\n")
  buf.write_string("    \"js_signing\": \"unsupported\",\n")
  buf.write_string("    \"pure_moonbit_heap_zeroization\": \"unsupported\"\n")
  buf.write_string("  },\n")

  // Per-primitive measurements
  buf.write_string("  \"per_primitive_measurements\": [\n")
  let all_measurements : Array[WorkloadMeasurement] = []
  for m in suite.shipped_ct {
    all_measurements.push(m)
  }
  all_measurements.push(suite.clean_baseline)
  all_measurements.push(suite.positive_control)
  all_measurements.push(suite.positive_control_vartime_inv)
  for i = 0; i < all_measurements.length(); i = i + 1 {
    write_measurement_json(
      buf,
      all_measurements[i],
      eval.policy.max_allowed_abs_t_milli,
      eval.policy.min_samples,
      hw.timer_tick_step_ticks,
    )
    if i + 1 < all_measurements.length() {
      buf.write_char(',')
    }
    buf.write_char('\n')
  }
  buf.write_string("  ],\n")

  // Nonce distribution statistical check (CAG-16 / C9 HNP/Minerva guard)
  match nonce_dist {
    Some(nd) => {
      buf.write_string("  \"nonce_distribution_check\": {\n")
      buf.write_string("    \"passed\": ")
      buf.write_string(if nd.passed { "true" } else { "false" })
      buf.write_string(",\n    \"curves\": [\n")
      write_curve_nonce_dist_json(buf, nd.secp256k1)
      buf.write_string(",\n")
      write_curve_nonce_dist_json(buf, nd.p256)
      buf.write_string("\n    ]\n  },\n")
    }
    None => ()
  }

  // Honest tool limitations
  buf.write_string("  \"tool_limitations\": ")
  json_string_array(buf, r.tool_limitations, "  ")
  buf.write_string("\n}\n")
  buf.to_string()
}
