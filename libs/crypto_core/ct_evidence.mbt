///|
/// Target-specific constant-time and leakage evidence metadata hooks (`SCR-002`, `SCR-008`).
///
/// Enforces Selune's Non-Upgradable Evidence rule:
/// - Portable branch-free MoonBit source alone is classified `StaticSourceOnly`
///   and NEVER passes the release gate on its own.
/// - Changing any field of the build tuple (source digest, build/optimizer flags,
///   toolchain version, target architecture, or shipped binary digest) invalidates
///   the receipt and forces a fresh target-specific evidence receipt.
/// - All timing statistics use integer milli-units (fixed-point `Int64`) rather
///   than floating point so gate verdicts and canonical encodings are bit-identical
///   across `native`, `wasm`, `wasm-gc`, and `js` (`SCR-008`).

///|
pub const CT_EVIDENCE_SCHEMA_VERSION : Int = 1

///|
/// Default maximum allowed Welch's `|t|` statistic in milli-units (`4500L` == `4.500`).
pub const DEFAULT_MAX_ABS_T_STAT_MILLI : Int64 = 4500L

///|
/// Default minimum sample count for empirical fixed-vs-random timing checks.
pub const DEFAULT_MIN_TIMING_SAMPLES : Int64 = 10000L

///|
/// Independent release-gate policy for `SCR-002` constant-time admission.
/// Supplied by the release gate — NEVER derived from the receipt under judgment.
/// All t-statistic bounds are fixed-point integer milli-units (`4500L` == `4.500`).
#derive(Eq, Debug)
pub(all) struct ConstantTimeGatePolicy {
  max_allowed_abs_t_milli : Int64
  min_positive_control_t_milli : Int64
  min_samples : Int64
}

///|
/// Strict v0.3.0 release-gate timing policy (`|t| < 4.500`, positive control `|t| >= 4.500`, `>= 10,000` samples).
pub fn ConstantTimeGatePolicy::default_v030() -> ConstantTimeGatePolicy {
  {
    max_allowed_abs_t_milli: DEFAULT_MAX_ABS_T_STAT_MILLI,
    min_positive_control_t_milli: DEFAULT_MAX_ABS_T_STAT_MILLI,
    min_samples: DEFAULT_MIN_TIMING_SAMPLES,
  }
}

///|
/// Stated leakage model under which a secret primitive is audited (`SCR-002`).
#derive(Eq, Debug)
pub(all) enum LeakageModel {
  BranchAndMemoryAddress
  BranchMemoryAndOperandTiming
  Custom(String)
}

///|
/// Non-upgradable constant-time assurance tier.
#derive(Eq, Debug)
pub(all) enum ConstantTimeEvidenceTier {
  NotClaimed
  StaticSourceOnly
  TargetVerified
}

///|
/// Explicit status of an individual constant-time verification check.
#derive(Eq, Debug)
pub(all) enum EvidenceCheckStatus {
  NotRun
  Passed
  Failed
  Unsupported
}

///|
/// Exact release tuple bound to a constant-time evidence receipt (`SCR-002`).
/// Any mutation to source, build flags, toolchain, target, or binary invalidates the receipt.
#derive(Eq, Debug)
pub(all) struct ConstantTimeTuple {
  primitive_id : String
  suite : @ct.CryptoSuite
  target : @ct.TargetArch
  source_digest : String
  build_flags : Array[String]
  toolchain_version : String
  binary_digest : String
}

///|
/// Secret-dependent branch and memory-address trace inspection record.
#derive(Eq, Debug)
pub(all) struct BranchAddressTraceCheck {
  status : EvidenceCheckStatus
  tool_name : String
  leak_count : Int
  notes : String
}

///|
/// Target operand-sensitive instruction audit record (e.g. variable-time div/mul, DIT).
#derive(Eq, Debug)
pub(all) struct OperandInstructionCheck {
  status : EvidenceCheckStatus
  checked_instructions : Array[String]
  flagged_instructions : Array[String]
}

///|
/// Empirical fixed-vs-random timing evaluation on declared hardware (`SCR-002`).
/// All t-statistics are encoded in fixed-point milli-units (`4500L` == `4.500`)
/// to avoid cross-target floating-point divergence (`SCR-008`).
#derive(Eq, Debug)
pub(all) struct EmpiricalTimingCheck {
  status : EvidenceCheckStatus
  hardware_profile : String
  cpu_features : Array[String]
  fixed_vs_random_samples : Int64
  max_abs_t_statistic_milli : Int64
  threshold_t_statistic_milli : Int64
  positive_control_detected : Bool
  positive_control_t_milli : Int64
  clean_baseline_passed : Bool
  clean_baseline_t_milli : Int64
}

///|
/// Complete target-specific constant-time release evidence receipt (`SCR-002`).
#derive(Eq, Debug)
pub(all) struct ConstantTimeEvidenceReceipt {
  schema_version : Int
  tuple : ConstantTimeTuple
  leakage_model : LeakageModel
  evidence_tier : ConstantTimeEvidenceTier
  branch_trace : BranchAddressTraceCheck
  operand_check : OperandInstructionCheck
  timing : EmpiricalTimingCheck
  tool_limitations : Array[String]
}

///|
/// Explicit, structured rejection reasons for the constant-time release gate.
#derive(Eq, Debug)
pub(all) enum ConstantTimeRejectionReason {
  UnsupportedSchemaVersion
  InvalidGatePolicy
  EmptyTupleField(String)
  TupleMismatch(String)
  InsufficientEvidenceTier
  BranchOrAddressLeakDetected
  OperandSensitiveInstructionFlagged
  PermissiveReceiptThreshold
  EmpiricalTimingFailed
  MissingPositiveControl
  MissingCleanBaseline
  MissingHardwareOrLimitations
}

///|
/// Strict release gate verdict with stable `@ct.ProtocolErrorCode`.
#derive(Eq, Debug)
pub(all) enum ConstantTimeGateVerdict {
  Admitted
  Rejected(@ct.ProtocolErrorCode, Array[ConstantTimeRejectionReason])
}

///|
pub fn ConstantTimeGateVerdict::is_admitted(
  self : ConstantTimeGateVerdict,
) -> Bool {
  match self {
    Admitted => true
    Rejected(_, _) => false
  }
}

///|
pub fn ConstantTimeGateVerdict::error_code(
  self : ConstantTimeGateVerdict,
) -> @ct.ProtocolErrorCode {
  match self {
    Admitted => @ct.ProtocolErrorCode::Ok
    Rejected(code, _) => code
  }
}

///|
/// Static source metadata hook describing a `crypto_core` scalar primitive.
#derive(Eq, Debug)
pub(all) struct PrimitiveCtDescriptor {
  symbol : String
  branch_free_source : Bool
  secret_memory_indexing : Bool
  uses_integer_multiply : Bool
  uses_integer_division : Bool
  default_evidence_tier : ConstantTimeEvidenceTier
}

///|
/// Default target-specific constant-time posture and honest tool limitations.
#derive(Eq, Debug)
pub(all) struct TargetCtPosture {
  target : @ct.TargetArch
  default_tier : ConstantTimeEvidenceTier
  requires_target_receipt_for_secret_ops : Bool
  known_limitations : Array[String]
}

///|
/// Return the honest default constant-time posture for each supported Selune target.
/// None of the 4 targets are admitted without a fresh `TargetVerified` receipt (`SCR-002`).
pub fn target_default_ct_posture(target : @ct.TargetArch) -> TargetCtPosture {
  match target {
    @ct.TargetArch::Native =>
      {
        target,
        default_tier: StaticSourceOnly,
        requires_target_receipt_for_secret_ops: true,
        known_limitations: [
          "C/LLVM lowering may introduce branches or variable-time mul unless verified on exact binary",
          "Requires hardware DIT/CPU feature record and dudect/ctgrind/valgrind-class positive control",
        ],
      }
    @ct.TargetArch::Wasm =>
      {
        target,
        default_tier: StaticSourceOnly,
        requires_target_receipt_for_secret_ops: true,
        known_limitations: [
          "Linear-memory Wasm engine JIT lowering is target- and runtime-dependent",
          "Requires engine-pinned binary trace and empirical timing receipt before secret admission",
        ],
      }
    @ct.TargetArch::WasmGc =>
      {
        target,
        default_tier: StaticSourceOnly,
        requires_target_receipt_for_secret_ops: true,
        known_limitations: [
          "Wasm-GC runtime introduces managed allocation and GC pause timing variance",
          "Not admitted for native secret custody without dedicated engine-specific CT evidence",
        ],
      }
    @ct.TargetArch::Js =>
      {
        target,
        default_tier: NotClaimed,
        requires_target_receipt_for_secret_ops: true,
        known_limitations: [
          "JavaScript JIT speculative optimization and deoptimization do not preserve constant-time guarantees",
          "Use JS target for public verification/differential parity unless engine-specific CT evidence passes",
        ],
      }
  }
}

///|
/// Metadata catalog of every core arithmetic and constant-time primitive in `libs/crypto_core`.
/// Explicitly marks `default_evidence_tier = StaticSourceOnly` and honestly flags integer multiply usage.
pub fn core_primitive_catalog() -> Array[PrimitiveCtDescriptor] {
  [
    {
      symbol: "crypto_core.mul_wide_u32",
      branch_free_source: true,
      secret_memory_indexing: false,
      uses_integer_multiply: true,
      uses_integer_division: false,
      default_evidence_tier: StaticSourceOnly,
    },
    {
      symbol: "crypto_core.mul_wide_u64",
      branch_free_source: true,
      secret_memory_indexing: false,
      uses_integer_multiply: true,
      uses_integer_division: false,
      default_evidence_tier: StaticSourceOnly,
    },
    {
      symbol: "crypto_core.adc_u32",
      branch_free_source: true,
      secret_memory_indexing: false,
      uses_integer_multiply: false,
      uses_integer_division: false,
      default_evidence_tier: StaticSourceOnly,
    },
    {
      symbol: "crypto_core.sbb_u32",
      branch_free_source: true,
      secret_memory_indexing: false,
      uses_integer_multiply: false,
      uses_integer_division: false,
      default_evidence_tier: StaticSourceOnly,
    },
    {
      symbol: "crypto_core.adc_u64",
      branch_free_source: true,
      secret_memory_indexing: false,
      uses_integer_multiply: false,
      uses_integer_division: false,
      default_evidence_tier: StaticSourceOnly,
    },
    {
      symbol: "crypto_core.sbb_u64",
      branch_free_source: true,
      secret_memory_indexing: false,
      uses_integer_multiply: false,
      uses_integer_division: false,
      default_evidence_tier: StaticSourceOnly,
    },
    {
      symbol: "crypto_core.mac_u64",
      branch_free_source: true,
      secret_memory_indexing: false,
      uses_integer_multiply: true,
      uses_integer_division: false,
      default_evidence_tier: StaticSourceOnly,
    },
    {
      symbol: "crypto_core.ct_select_u64",
      branch_free_source: true,
      secret_memory_indexing: false,
      uses_integer_multiply: false,
      uses_integer_division: false,
      default_evidence_tier: StaticSourceOnly,
    },
    {
      symbol: "crypto_core.ct_swap_u64",
      branch_free_source: true,
      secret_memory_indexing: false,
      uses_integer_multiply: false,
      uses_integer_division: false,
      default_evidence_tier: StaticSourceOnly,
    },
    {
      symbol: "crypto_core.ct_eq_u64",
      branch_free_source: true,
      secret_memory_indexing: false,
      uses_integer_multiply: false,
      uses_integer_division: false,
      default_evidence_tier: StaticSourceOnly,
    },
    {
      symbol: "crypto_core.ct_lt_u64",
      branch_free_source: true,
      secret_memory_indexing: false,
      uses_integer_multiply: false,
      uses_integer_division: false,
      default_evidence_tier: StaticSourceOnly,
    },
    {
      symbol: "crypto_core.ct_eq_bytes",
      branch_free_source: true,
      secret_memory_indexing: false,
      uses_integer_multiply: false,
      uses_integer_division: false,
      default_evidence_tier: StaticSourceOnly,
    },
    {
      symbol: "crypto_core.u256_adc",
      branch_free_source: true,
      secret_memory_indexing: false,
      uses_integer_multiply: false,
      uses_integer_division: false,
      default_evidence_tier: StaticSourceOnly,
    },
    {
      symbol: "crypto_core.u256_sbb",
      branch_free_source: true,
      secret_memory_indexing: false,
      uses_integer_multiply: false,
      uses_integer_division: false,
      default_evidence_tier: StaticSourceOnly,
    },
    {
      symbol: "crypto_core.u256_mul_wide",
      branch_free_source: true,
      secret_memory_indexing: false,
      uses_integer_multiply: true,
      uses_integer_division: false,
      default_evidence_tier: StaticSourceOnly,
    },
    {
      symbol: "crypto_core.u256_add_mod",
      branch_free_source: true,
      secret_memory_indexing: false,
      uses_integer_multiply: false,
      uses_integer_division: false,
      default_evidence_tier: StaticSourceOnly,
    },
    {
      symbol: "crypto_core.u256_sub_mod",
      branch_free_source: true,
      secret_memory_indexing: false,
      uses_integer_multiply: false,
      uses_integer_division: false,
      default_evidence_tier: StaticSourceOnly,
    },
    {
      symbol: "crypto_core.u256_ct_select",
      branch_free_source: true,
      secret_memory_indexing: false,
      uses_integer_multiply: false,
      uses_integer_division: false,
      default_evidence_tier: StaticSourceOnly,
    },
    {
      symbol: "crypto_core.u256_ct_swap",
      branch_free_source: true,
      secret_memory_indexing: false,
      uses_integer_multiply: false,
      uses_integer_division: false,
      default_evidence_tier: StaticSourceOnly,
    },
    {
      symbol: "crypto_core.u256_ct_lookup",
      branch_free_source: true,
      secret_memory_indexing: false,
      uses_integer_multiply: false,
      uses_integer_division: false,
      default_evidence_tier: StaticSourceOnly,
    },
  ]
}

///|
fn target_arch_wire_tag(t : @ct.TargetArch) -> Int {
  match t {
    @ct.TargetArch::Native => 1
    @ct.TargetArch::Wasm => 2
    @ct.TargetArch::WasmGc => 3
    @ct.TargetArch::Js => 4
  }
}

///|
fn push_u32_le(buf : Array[Byte], v : UInt) -> Unit {
  buf.push((v & 0xFFU).to_byte())
  buf.push(((v >> 8) & 0xFFU).to_byte())
  buf.push(((v >> 16) & 0xFFU).to_byte())
  buf.push(((v >> 24) & 0xFFU).to_byte())
}

///|
fn push_lp_string(buf : Array[Byte], s : String) -> Unit {
  let utf8 = @utf8.encode(s)
  push_u32_le(buf, utf8.length().reinterpret_as_uint())
  for i = 0; i < utf8.length(); i = i + 1 {
    buf.push(utf8[i])
  }
}

///|
/// Canonical, length-prefixed, domain-separated byte encoding of a `ConstantTimeTuple`.
/// Bit-identical across `native`, `wasm`, `wasm-gc`, and `js` (`SCR-002`, `SCR-008`).
pub fn ConstantTimeTuple::canonical_bytes(self : ConstantTimeTuple) -> Bytes {
  let buf : Array[Byte] = []
  push_lp_string(buf, "selune.ct.tuple.v1")
  push_u32_le(buf, CT_EVIDENCE_SCHEMA_VERSION.reinterpret_as_uint())
  push_lp_string(buf, self.primitive_id)
  push_u32_le(buf, self.suite.wire_tag().reinterpret_as_uint())
  push_u32_le(buf, target_arch_wire_tag(self.target).reinterpret_as_uint())
  push_lp_string(buf, self.source_digest)
  push_u32_le(buf, self.build_flags.length().reinterpret_as_uint())
  for flag in self.build_flags {
    push_lp_string(buf, flag)
  }
  push_lp_string(buf, self.toolchain_version)
  push_lp_string(buf, self.binary_digest)
  Bytes::from_array(buf)
}

///|
fn string_arrays_equal(a : Array[String], b : Array[String]) -> Bool {
  if a.length() != b.length() {
    return false
  }
  for i = 0; i < a.length(); i = i + 1 {
    if a[i] != b[i] {
      return false
    }
  }
  true
}

fn has_nonempty_entry(items : Array[String]) -> Bool {
  for s in items {
    if s.length() > 0 {
      return true
    }
  }
  false
}

///|
/// Strict release gate validator for `SCR-002` constant-time evidence receipts.
///
/// Enforces an explicit, independent `policy : ConstantTimeGatePolicy` — pass
/// thresholds are NEVER taken from the receipt under judgment (no self-attestation).
///
/// Checks:
/// 1. Schema version matches `CT_EVIDENCE_SCHEMA_VERSION` and `policy` itself is valid.
/// 2. All tuple identifiers/digests and leakage model are non-empty and match `expected` exactly
///    (any change to primitive, suite, target, source, build flags, toolchain, or binary fails).
/// 3. Evidence tier is strictly `TargetVerified` (`NotClaimed` and `StaticSourceOnly` rejected).
/// 4. Branch and memory-address trace inspection passed with 0 leaks.
/// 5. Operand-sensitive instruction audit passed with 0 flagged instructions.
/// 6. Receipt's declared timing threshold is positive and no looser than `policy.max_allowed_abs_t_milli`.
/// 7. Empirical timing passed on declared hardware against the independent policy:
///    `samples >= policy.min_samples`,
///    `0 <= max_abs_t < policy.max_allowed_abs_t_milli` (and `< declared threshold` if stricter),
///    positive control detected with `positive_control_t >= policy.min_positive_control_t_milli`,
///    clean baseline passed with `0 <= clean_baseline_t < policy.max_allowed_abs_t_milli`,
///    non-empty CPU features, and non-empty tool limitations.
pub fn validate_constant_time_receipt(
  receipt : ConstantTimeEvidenceReceipt,
  expected : ConstantTimeTuple,
  policy : ConstantTimeGatePolicy,
) -> ConstantTimeGateVerdict {
  let reasons : Array[ConstantTimeRejectionReason] = []
  let mut has_encoding_error = false
  let mut has_tuple_mismatch = false

  if receipt.schema_version != CT_EVIDENCE_SCHEMA_VERSION {
    reasons.push(UnsupportedSchemaVersion)
    has_encoding_error = true
  }

  let policy_valid = policy.max_allowed_abs_t_milli > 0L &&
    policy.min_positive_control_t_milli >= policy.max_allowed_abs_t_milli &&
    policy.min_samples > 0L
  if !policy_valid {
    reasons.push(InvalidGatePolicy)
    has_encoding_error = true
  }

  match receipt.leakage_model {
    Custom(name) =>
      if name.length() == 0 {
        reasons.push(EmptyTupleField("leakage_model"))
        has_encoding_error = true
      }
    _ => ()
  }

  // Non-empty required tuple fields
  if expected.primitive_id.length() == 0 {
    reasons.push(EmptyTupleField("primitive_id"))
    has_encoding_error = true
  }
  if expected.source_digest.length() == 0 {
    reasons.push(EmptyTupleField("source_digest"))
    has_encoding_error = true
  }
  if expected.toolchain_version.length() == 0 {
    reasons.push(EmptyTupleField("toolchain_version"))
    has_encoding_error = true
  }
  if expected.binary_digest.length() == 0 {
    reasons.push(EmptyTupleField("binary_digest"))
    has_encoding_error = true
  }

  // Exact tuple binding (`SCR-002` Scenario: Change an optimizer or target)
  let t = receipt.tuple
  if t.primitive_id != expected.primitive_id {
    reasons.push(TupleMismatch("primitive_id"))
    has_tuple_mismatch = true
  }
  if t.suite != expected.suite {
    reasons.push(TupleMismatch("suite"))
    has_tuple_mismatch = true
  }
  if t.target != expected.target {
    reasons.push(TupleMismatch("target"))
    has_tuple_mismatch = true
  }
  if t.source_digest != expected.source_digest {
    reasons.push(TupleMismatch("source_digest"))
    has_tuple_mismatch = true
  }
  if !string_arrays_equal(t.build_flags, expected.build_flags) {
    reasons.push(TupleMismatch("build_flags"))
    has_tuple_mismatch = true
  }
  if t.toolchain_version != expected.toolchain_version {
    reasons.push(TupleMismatch("toolchain_version"))
    has_tuple_mismatch = true
  }
  if t.binary_digest != expected.binary_digest {
    reasons.push(TupleMismatch("binary_digest"))
    has_tuple_mismatch = true
  }

  // Non-upgradable tier check
  if receipt.evidence_tier != TargetVerified {
    reasons.push(InsufficientEvidenceTier)
  }

  // Branch & memory-address trace inspection
  if receipt.branch_trace.status != Passed ||
    receipt.branch_trace.tool_name.length() == 0 ||
    receipt.branch_trace.leak_count != 0 {
    reasons.push(BranchOrAddressLeakDetected)
  }

  // Operand-sensitive instruction audit
  if receipt.operand_check.status != Passed ||
    !has_nonempty_entry(receipt.operand_check.checked_instructions) ||
    !receipt.operand_check.flagged_instructions.is_empty() {
    reasons.push(OperandSensitiveInstructionFlagged)
  }

  // Empirical timing test + positive control + clean baseline evaluated strictly against `policy`
  let tm = receipt.timing
  if tm.threshold_t_statistic_milli <= 0L ||
    (policy_valid &&
    tm.threshold_t_statistic_milli > policy.max_allowed_abs_t_milli) {
    reasons.push(PermissiveReceiptThreshold)
  }
  let timing_exceeds_policy = !policy_valid ||
    tm.fixed_vs_random_samples < policy.min_samples ||
    tm.max_abs_t_statistic_milli >= policy.max_allowed_abs_t_milli
  let timing_contradicts_declared = tm.threshold_t_statistic_milli > 0L &&
    tm.max_abs_t_statistic_milli >= tm.threshold_t_statistic_milli
  if tm.status != Passed ||
    tm.hardware_profile.length() == 0 ||
    tm.fixed_vs_random_samples <= 0L ||
    tm.max_abs_t_statistic_milli < 0L ||
    timing_exceeds_policy ||
    timing_contradicts_declared {
    reasons.push(EmpiricalTimingFailed)
  }
  if !tm.positive_control_detected ||
    !policy_valid ||
    tm.positive_control_t_milli < policy.min_positive_control_t_milli {
    reasons.push(MissingPositiveControl)
  }
  if !tm.clean_baseline_passed ||
    !policy_valid ||
    tm.clean_baseline_t_milli < 0L ||
    tm.clean_baseline_t_milli >= policy.max_allowed_abs_t_milli {
    reasons.push(MissingCleanBaseline)
  }

  // Recorded CPU features & explicit tool limitations
  if !has_nonempty_entry(tm.cpu_features) ||
    !has_nonempty_entry(receipt.tool_limitations) {
    reasons.push(MissingHardwareOrLimitations)
  }

  if reasons.is_empty() {
    Admitted
  } else {
    let code = if has_encoding_error {
      @ct.ProtocolErrorCode::InvalidEncoding
    } else if has_tuple_mismatch {
      @ct.ProtocolErrorCode::BoundaryMismatch
    } else {
      @ct.ProtocolErrorCode::InvalidProof
    }
    Rejected(code, reasons)
  }
}
