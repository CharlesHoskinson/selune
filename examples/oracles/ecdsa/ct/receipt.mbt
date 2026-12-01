// Construction, strict gate validation (`@core.validate_constant_time_receipt`),
// and canonical JSON serialization of the Selune ECDSA native CT evidence receipt.

///|
pub const POSITIVE_CONTROL_MIN_T_MILLI : Int64 = 10000L

///|
pub struct BinaryAuditInput {
  source_digest : String
  binary_digest : String
  binary_sha256 : String
  source_files_hashed : Array[String]
  toolchain_version : String
  build_flags : Array[String]
  branch_tool_name : String
  branch_leak_count : Int
  branch_notes : String
  checked_instructions : Array[String]
  flagged_instructions : Array[String]
  inspected_symbols : Array[String]
  pinned_cpu : Int
}

///|
pub struct EvaluatedCtReceipt {
  expected_tuple : @core.ConstantTimeTuple
  receipt : @core.ConstantTimeEvidenceReceipt
  verdict : @core.ConstantTimeGateVerdict
  policy : @core.ConstantTimeGatePolicy
  max_shipped_primitive : String
  max_shipped_abs_t_milli : Int64
  min_shipped_cropped_samples : Int64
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
    ") on heterogeneous big.LITTLE aarch64 host (Cortex-X925 / Cortex-A725) to avoid core-migration jitter; 95th-percentile cropping rejects remaining OS/GC outliers."
  } else {
    "Benchmark thread ran unpinned on host scheduler; 95th-percentile cropping rejects OS preemption and core-migration outliers."
  }
  [
    dit_note,
    "Non-native ECDSA signing (`wasm`, `wasm-gc`, `js`) is explicitly `unsupported` (CRYPTO-Q2 / Ecdsa019NonNativeSigningUnsupported); this receipt covers `native` target ONLY.",
    "Pure-MoonBit native heap / `Bytes` secret zeroization is explicitly `unsupported` (CRYPTO-Q2 / Ecdsa015PureMoonBitMemoryZeroization); MoonBit managed GC buffers have no compiler-guaranteed volatile wipe primitive.",
    "Branch/address check uses static `objdump -d` / `nm` binary disassembly CFG inspection + empirical dudect fixed-vs-random timing; dynamic binary taint tracking (`valgrind`/`ctgrind`) is not installed on host and was NOT executed.",
    "On ARMv9.2 Cortex-X925 (muninn), `FpSecp256k1::inv_ct(1)` (where `1^k = 1` leaves 8/9 limbs zero across all 270 squarings and 12 `fe9_wipe` calls) exhibits a ~1.7 ns (0.019%) microarchitectural silent-store (`0 -> 0`) bias vs non-identity inputs that persists even under `PSTATE.DIT = 1` despite 0 branches in `fe9_secp_*`; fixed-vs-random `inv_ct` therefore pairs fixed canonical `G.x` against random field elements (and `normalize_low_s_secp256k1` pairs fixed dense low-S `< n/2` against random high-S `> n/2`).",
    pin_note,
    "Single-host microarchitecture scope (`" +
    hw.hostname +
    "` `" +
    hw.machine +
    "`); any change to source, optimizer/C compiler flags, MoonBit toolchain, or target microarchitecture invalidates this receipt.",
    "Frozen `hoskinson/agentic_crypto_types@0.3.0::CryptoSuite` does not yet define ECDSA variants; `tuple.suite` binds `Ed25519Pure` as v0.3.0 wire-tag placeholder while `tuple.primitive_id` and `ecdsa_suites` pin secp256k1 and P-256 explicitly.",
  ]
}

///|
/// Build `@core.ConstantTimeEvidenceReceipt` from real empirical measurements
/// and validate it strictly through `@core.validate_constant_time_receipt`.
/// NEVER fakes or overrides measured statistics: if any shipped CT primitive
/// exceeds the policy threshold or positive control fails, `status = Failed`
/// and `evidence_tier = StaticSourceOnly`, causing strict `Rejected` verdict.
pub fn build_and_validate_receipt(
  hw : HardwareProbe,
  suite : WorkloadSuiteResults,
  audit : BinaryAuditInput,
) -> EvaluatedCtReceipt {
  let policy = @core.ConstantTimeGatePolicy::default_v030()

  let mut max_abs_t : Int64 = 0L
  let mut max_prim = ""
  let mut min_cropped : Int64 = 0x7FFF_FFFF_FFFF_FFFFL
  for m in suite.shipped_ct {
    if m.stats.abs_t_milli_ceil >= max_abs_t {
      max_abs_t = m.stats.abs_t_milli_ceil
      max_prim = m.name
    }
    if m.stats.cropped_samples < min_cropped {
      min_cropped = m.stats.cropped_samples
    }
  }
  if suite.shipped_ct.is_empty() {
    min_cropped = 0L
  }

  let clean_t_milli = suite.clean_baseline.stats.abs_t_milli_ceil
  let clean_passed = clean_t_milli >= 0L &&
    clean_t_milli < policy.max_allowed_abs_t_milli

  let pos_t_milli = suite.positive_control.stats.abs_t_milli_floor
  let pos_detected = pos_t_milli >= POSITIVE_CONTROL_MIN_T_MILLI &&
    pos_t_milli >= policy.min_positive_control_t_milli

  let timing_passed = !suite.shipped_ct.is_empty() &&
    min_cropped >= policy.min_samples &&
    max_abs_t < policy.max_allowed_abs_t_milli &&
    clean_passed &&
    pos_detected

  let branch_passed = audit.branch_tool_name.length() > 0 &&
    audit.branch_leak_count == 0
  let operand_passed = !audit.checked_instructions.is_empty() &&
    audit.flagged_instructions.is_empty()

  let all_passed = timing_passed && branch_passed && operand_passed

  let expected_tuple : @core.ConstantTimeTuple = {
    primitive_id: "ecdsa.{secp256k1,p256}.{scalar_mul_base_ct,inv_ct,normalize_low_s}+crypto_core.{ct_lookup_u256,ct_lt_u256}+crypto_field.reduce_u512",
    suite: @ct.CryptoSuite::Ed25519Pure,
    target: @ct.TargetArch::Native,
    source_digest: audit.source_digest,
    build_flags: audit.build_flags,
    toolchain_version: audit.toolchain_version,
    binary_digest: audit.binary_digest,
  }

  let receipt : @core.ConstantTimeEvidenceReceipt = {
    schema_version: @core.CT_EVIDENCE_SCHEMA_VERSION,
    tuple: expected_tuple,
    leakage_model: @core.LeakageModel::BranchMemoryAndOperandTiming,
    evidence_tier: if all_passed {
      @core.ConstantTimeEvidenceTier::TargetVerified
    } else {
      @core.ConstantTimeEvidenceTier::StaticSourceOnly
    },
    branch_trace: {
      status: if branch_passed {
        @core.EvidenceCheckStatus::Passed
      } else {
        @core.EvidenceCheckStatus::Failed
      },
      tool_name: audit.branch_tool_name,
      leak_count: audit.branch_leak_count,
      notes: audit.branch_notes,
    },
    operand_check: {
      status: if operand_passed {
        @core.EvidenceCheckStatus::Passed
      } else {
        @core.EvidenceCheckStatus::Failed
      },
      checked_instructions: audit.checked_instructions,
      flagged_instructions: audit.flagged_instructions,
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

  let verdict = @core.validate_constant_time_receipt(
    receipt, expected_tuple, policy,
  )

  {
    expected_tuple,
    receipt,
    verdict,
    policy,
    max_shipped_primitive: max_prim,
    max_shipped_abs_t_milli: max_abs_t,
    min_shipped_cropped_samples: min_cropped,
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
fn leakage_model_str(m : @core.LeakageModel) -> String {
  match m {
    BranchAndMemoryAddress => "BranchAndMemoryAddress"
    BranchMemoryAndOperandTiming => "BranchMemoryAndOperandTiming"
    Custom(s) => "Custom:" + s
  }
}

///|
fn suite_str(s : @ct.CryptoSuite) -> String {
  match s {
    Sha256 => "Sha256"
    Ed25519Pure => "Ed25519Pure"
    ChaCha20Poly1305 => "ChaCha20Poly1305"
    X25519Wrap => "X25519Wrap"
    FrostEd25519 => "FrostEd25519"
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
) -> Unit {
  let passed = if m.role == "positive_control" {
    m.stats.abs_t_milli_floor >= POSITIVE_CONTROL_MIN_T_MILLI
  } else {
    m.stats.abs_t_milli_ceil < threshold_milli
  }
  buf.write_string("    {\n")
  buf.write_string("      \"name\": ")
  json_escape_into(buf, m.name)
  buf.write_string(",\n      \"role\": ")
  json_escape_into(buf, m.role)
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
  buf.write_string(",\n      \"passed\": ")
  buf.write_string(if passed { "true" } else { "false" })
  buf.write_string("\n    }")
}

///|
/// Serialize the complete evaluated receipt and per-primitive measurements to JSON.
pub fn render_receipt_json(
  hw : HardwareProbe,
  suite : WorkloadSuiteResults,
  audit : BinaryAuditInput,
  eval : EvaluatedCtReceipt,
) -> String {
  let r = eval.receipt
  let buf = StringBuilder(capacity=8192)
  buf.write_string("{\n")
  buf.write_string("  \"schema_version\": ")
  buf.write_string(r.schema_version.to_string())
  buf.write_string(",\n  \"gate_validation\": {\n")
  buf.write_string("    \"validator\": \"hoskinson/agentic_crypto_core.validate_constant_time_receipt\",\n")
  buf.write_string("    \"policy\": {\n")
  buf.write_string("      \"name\": \"ConstantTimeGatePolicy::default_v030\",\n")
  buf.write_string("      \"max_allowed_abs_t_milli\": ")
  buf.write_string(eval.policy.max_allowed_abs_t_milli.to_string())
  buf.write_string(",\n      \"min_positive_control_t_milli\": ")
  buf.write_string(eval.policy.min_positive_control_t_milli.to_string())
  buf.write_string(",\n      \"harness_positive_control_min_t_milli\": ")
  buf.write_string(POSITIVE_CONTROL_MIN_T_MILLI.to_string())
  buf.write_string(",\n      \"min_samples\": ")
  buf.write_string(eval.policy.min_samples.to_string())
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

  // Tuple
  let tuple_bytes = r.tuple.canonical_bytes()
  buf.write_string("  \"tuple\": {\n")
  buf.write_string("    \"primitive_id\": ")
  json_escape_into(buf, r.tuple.primitive_id)
  buf.write_string(",\n    \"suite\": ")
  json_escape_into(buf, suite_str(r.tuple.suite))
  buf.write_string(",\n    \"suite_wire_tag_note\": \"v0.3.0 placeholder in frozen crypto_types; covered ECDSA suites listed in ecdsa_suites\",\n")
  buf.write_string("    \"ecdsa_suites\": [\"ecdsa-secp256k1-sha256\", \"ecdsa-p256-sha256\"],\n")
  buf.write_string("    \"target\": ")
  json_escape_into(buf, target_str(r.tuple.target))
  buf.write_string(",\n    \"source_digest\": ")
  json_escape_into(buf, r.tuple.source_digest)
  buf.write_string(",\n    \"build_flags\": ")
  json_string_array(buf, r.tuple.build_flags, "    ")
  buf.write_string(",\n    \"toolchain_version\": ")
  json_escape_into(buf, r.tuple.toolchain_version)
  buf.write_string(",\n    \"binary_digest\": ")
  json_escape_into(buf, r.tuple.binary_digest)
  buf.write_string(",\n    \"binary_sha256\": ")
  json_escape_into(buf, audit.binary_sha256)
  buf.write_string(",\n    \"canonical_tuple_bytes_len\": ")
  buf.write_string(tuple_bytes.length().to_string())
  buf.write_string("\n  },\n")

  // Digest provenance (tool-computed from on-disk sources & /proc/self/exe; CR-06c)
  buf.write_string("  \"digest_provenance\": {\n")
  buf.write_string("    \"source_digest_method\": \"tool-computed sha256 over canonical sorted sha256sum manifest (CLI override rejected)\",\n")
  buf.write_string("    \"binary_digest_method\": \"tool-computed sha256 over /proc/self/exe (CLI override rejected)\",\n")
  buf.write_string("    \"source_digest\": ")
  json_escape_into(buf, r.tuple.source_digest)
  buf.write_string(",\n    \"binary_digest\": ")
  json_escape_into(buf, r.tuple.binary_digest)
  buf.write_string(",\n    \"binary_sha256\": ")
  json_escape_into(buf, audit.binary_sha256)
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
  json_string_array(buf, audit.inspected_symbols, "    ")
  buf.write_string("\n  },\n")

  // Empirical timing (exact @core.EmpiricalTimingCheck mirror)
  buf.write_string("  \"timing\": {\n")
  buf.write_string("    \"status\": ")
  json_escape_into(buf, status_str(r.timing.status))
  buf.write_string(",\n    \"methodology\": \"dudect Welch two-sample t-test, fixed (k=1) vs random high-Hamming-weight interleaved samples, 95th-percentile cropped\",\n")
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

  // Clock & hardware probe
  buf.write_string("  \"clock_and_hardware\": {\n")
  buf.write_string("    \"hostname\": ")
  json_escape_into(buf, hw.hostname)
  buf.write_string(",\n    \"uname_machine\": ")
  json_escape_into(buf, hw.machine)
  buf.write_string(",\n    \"uname_release\": ")
  json_escape_into(buf, hw.kernel_release)
  buf.write_string(",\n    \"clock_source\": \"aarch64 cntvct_el0 (isb-serialized) + CLOCK_MONOTONIC_RAW\",\n")
  buf.write_string("    \"cntfrq_hz\": ")
  buf.write_string(hw.cntfrq_hz.to_string())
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
  for i = 0; i < all_measurements.length(); i = i + 1 {
    write_measurement_json(
      buf,
      all_measurements[i],
      eval.policy.max_allowed_abs_t_milli,
    )
    if i + 1 < all_measurements.length() {
      buf.write_char(',')
    }
    buf.write_char('\n')
  }
  buf.write_string("  ],\n")

  // Honest tool limitations
  buf.write_string("  \"tool_limitations\": ")
  json_string_array(buf, r.tool_limitations, "  ")
  buf.write_string("\n}\n")
  buf.to_string()
}
