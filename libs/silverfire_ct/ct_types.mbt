///|
/// Self-contained, domain-neutral constant-time evidence types, gate validator,
/// and 256-bit branchless constant-time primitives (`CtChoice`, `CtWord4`) for
/// `hoskinson/silverfire_ct` (`Q10-07`).
///
/// Pure portable MoonBit with zero crypto or Cardano package imports so all 4
/// targets (`native`, `wasm`, `wasm-gc`, `js`) agree bit-for-bit.

///|
pub const CT_EVIDENCE_SCHEMA_VERSION : Int = 1

///|
/// Default maximum allowed Welch's `|t|` statistic in milli-units (`4500L` == `4.500`).
pub const DEFAULT_MAX_ABS_T_STAT_MILLI : Int64 = 4500L

///|
/// Default minimum sample count for empirical fixed-vs-random timing checks.
pub const DEFAULT_MIN_TIMING_SAMPLES : Int64 = 10000L

///|
/// Compilation target architecture for constant-time evidence binding.
#derive(Eq, Debug)
pub(all) enum TargetArch {
  Native
  Wasm
  WasmGc
  Js
}

///|
pub fn TargetArch::wire_tag(self : TargetArch) -> Int {
  match self {
    Native => 1
    Wasm => 2
    WasmGc => 3
    Js => 4
  }
}

///|
/// Domain-neutral constant-time workload suite tag.
#derive(Eq, Debug)
pub(all) enum CtSuite {
  Generic
  Digest
  Signature
  Aead
  KeyExchange
  Threshold
  Custom(String)
}

///|
pub fn CtSuite::wire_tag(self : CtSuite) -> Int {
  match self {
    Generic => 0
    Digest => 1
    Signature => 2
    Aead => 3
    KeyExchange => 4
    Threshold => 5
    Custom(_) => 6
  }
}

///|
pub fn CtSuite::label(self : CtSuite) -> String {
  match self {
    Generic => "Generic"
    Digest => "Digest"
    Signature => "Signature"
    Aead => "Aead"
    KeyExchange => "KeyExchange"
    Threshold => "Threshold"
    Custom(name) => name
  }
}

///|
/// Stable cross-target error codes for constant-time gate verdicts.
#derive(Eq, Debug)
pub(all) enum CtErrorCode {
  Ok
  InvalidEncoding
  InvalidProof
  BoundaryMismatch
}

///|
pub fn CtErrorCode::code(self : CtErrorCode) -> Int {
  match self {
    Ok => 0
    InvalidEncoding => 1001
    InvalidProof => 4003
    BoundaryMismatch => 5001
  }
}

///|
/// Independent release-gate policy for constant-time admission.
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
/// Stated leakage model under which a secret primitive is audited.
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
/// Exact release tuple bound to a constant-time evidence receipt.
/// Any mutation to source, build flags, toolchain, target, or binary invalidates the receipt.
#derive(Eq, Debug)
pub(all) struct ConstantTimeTuple {
  primitive_id : String
  suite : CtSuite
  target : TargetArch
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
/// Empirical fixed-vs-random timing evaluation on declared hardware.
/// All t-statistics are encoded in fixed-point milli-units (`4500L` == `4.500`).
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
/// Complete target-specific constant-time release evidence receipt.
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
/// Strict release gate verdict with stable `CtErrorCode`.
#derive(Eq, Debug)
pub(all) enum ConstantTimeGateVerdict {
  Admitted
  Rejected(CtErrorCode, Array[ConstantTimeRejectionReason])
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
) -> CtErrorCode {
  match self {
    Admitted => CtErrorCode::Ok
    Rejected(code, _) => code
  }
}

///|
fn ct_push_u32_le(buf : Array[Byte], v : UInt) -> Unit {
  buf.push((v & 0xFFU).to_byte())
  buf.push(((v >> 8) & 0xFFU).to_byte())
  buf.push(((v >> 16) & 0xFFU).to_byte())
  buf.push(((v >> 24) & 0xFFU).to_byte())
}

///|
fn ct_push_lp_string(buf : Array[Byte], s : String) -> Unit {
  let len = s.length()
  ct_push_u32_le(buf, len.reinterpret_as_uint())
  for i = 0; i < len; i = i + 1 {
    let cu = s.code_unit_at(i).to_uint()
    buf.push((cu & 0xFFU).to_byte())
    buf.push(((cu >> 8) & 0xFFU).to_byte())
  }
}

///|
/// Canonical, length-prefixed, domain-separated byte encoding of a `ConstantTimeTuple`.
pub fn ConstantTimeTuple::canonical_bytes(self : ConstantTimeTuple) -> Bytes {
  let buf : Array[Byte] = []
  ct_push_lp_string(buf, "selune.ct.tuple.v1")
  ct_push_u32_le(buf, CT_EVIDENCE_SCHEMA_VERSION.reinterpret_as_uint())
  ct_push_lp_string(buf, self.primitive_id)
  ct_push_u32_le(buf, self.suite.wire_tag().reinterpret_as_uint())
  match self.suite {
    Custom(name) => ct_push_lp_string(buf, name)
    _ => ()
  }
  ct_push_u32_le(buf, self.target.wire_tag().reinterpret_as_uint())
  ct_push_lp_string(buf, self.source_digest)
  ct_push_u32_le(buf, self.build_flags.length().reinterpret_as_uint())
  for flag in self.build_flags {
    ct_push_lp_string(buf, flag)
  }
  ct_push_lp_string(buf, self.toolchain_version)
  ct_push_lp_string(buf, self.binary_digest)
  Bytes::from_array(buf)
}

///|
fn ct_string_arrays_equal(a : Array[String], b : Array[String]) -> Bool {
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

///|
fn ct_has_nonempty_entry(items : Array[String]) -> Bool {
  for s in items {
    if s.length() > 0 {
      return true
    }
  }
  false
}

///|
/// Strict release gate validator for constant-time evidence receipts.
///
/// Enforces an explicit, independent `policy : ConstantTimeGatePolicy` — pass
/// thresholds are NEVER taken from the receipt under judgment (no self-attestation).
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
  if !ct_string_arrays_equal(t.build_flags, expected.build_flags) {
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

  if receipt.evidence_tier != TargetVerified {
    reasons.push(InsufficientEvidenceTier)
  }

  if receipt.branch_trace.status != Passed ||
    receipt.branch_trace.tool_name.length() == 0 ||
    receipt.branch_trace.leak_count != 0 {
    reasons.push(BranchOrAddressLeakDetected)
  }

  if receipt.operand_check.status != Passed ||
    !ct_has_nonempty_entry(receipt.operand_check.checked_instructions) ||
    !receipt.operand_check.flagged_instructions.is_empty() {
    reasons.push(OperandSensitiveInstructionFlagged)
  }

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

  if !ct_has_nonempty_entry(tm.cpu_features) ||
    !ct_has_nonempty_entry(receipt.tool_limitations) {
    reasons.push(MissingHardwareOrLimitations)
  }

  if reasons.is_empty() {
    Admitted
  } else {
    let code = if has_encoding_error {
      CtErrorCode::InvalidEncoding
    } else if has_tuple_mismatch {
      CtErrorCode::BoundaryMismatch
    } else {
      CtErrorCode::InvalidProof
    }
    Rejected(code, reasons)
  }
}

///|
/// Constant-time boolean choice encoded as `0UL` (false) or `1UL` (true).
#derive(Eq, Debug)
pub struct CtChoice {
  priv bit : UInt64
}

///|
pub fn CtChoice::from_bit(raw : UInt64) -> CtChoice {
  { bit: raw & 1UL }
}

///|
pub fn CtChoice::from_bool(flag : Bool) -> CtChoice {
  { bit: if flag { 1UL } else { 0UL } }
}

///|
pub fn CtChoice::to_u64(self : CtChoice) -> UInt64 {
  self.bit
}

///|
pub fn CtChoice::to_bool(self : CtChoice) -> Bool {
  self.bit != 0UL
}

///|
pub fn CtChoice::to_mask(self : CtChoice) -> UInt64 {
  0UL - self.bit
}

///|
pub fn CtChoice::bit_and(self : CtChoice, other : CtChoice) -> CtChoice {
  { bit: self.bit & other.bit }
}

///|
pub fn CtChoice::bit_or(self : CtChoice, other : CtChoice) -> CtChoice {
  { bit: self.bit | other.bit }
}

///|
pub fn CtChoice::bit_not(self : CtChoice) -> CtChoice {
  { bit: self.bit ^ 1UL }
}

///|
/// Constant-time zero test for `UInt64` using arithmetic bit-folding (no branch).
pub fn ct_is_zero_u64(x : UInt64) -> CtChoice {
  let nz = (x | (0UL - x)) >> 63
  { bit: nz ^ 1UL }
}

///|
/// Constant-time equality for `UInt`.
pub fn ct_eq_u32(a : UInt, b : UInt) -> CtChoice {
  ct_is_zero_u64((a ^ b).to_uint64())
}

///|
/// Constant-time select for `UInt64`: returns `if_true` when `choice == 1`, else `if_false`.
pub fn ct_select_u64(
  choice : CtChoice,
  if_true : UInt64,
  if_false : UInt64,
) -> UInt64 {
  let mask = choice.to_mask()
  if_false ^ (mask & (if_true ^ if_false))
}

///|
/// Self-contained domain-neutral 256-bit constant-time word (`4 x UInt64` limbs).
#derive(Debug)
pub(all) struct CtWord4 {
  l0 : UInt64
  l1 : UInt64
  l2 : UInt64
  l3 : UInt64
}

///|
pub fn CtWord4::zero() -> CtWord4 {
  { l0: 0UL, l1: 0UL, l2: 0UL, l3: 0UL }
}

///|
pub fn CtWord4::from_u64(v : UInt64) -> CtWord4 {
  { l0: v, l1: 0UL, l2: 0UL, l3: 0UL }
}

///|
pub fn CtWord4::from_limbs(
  l0 : UInt64,
  l1 : UInt64,
  l2 : UInt64,
  l3 : UInt64,
) -> CtWord4 {
  { l0, l1, l2, l3 }
}

///|
/// Branchless constant-time equality across all 4 limbs of `CtWord4`.
pub fn ct_eq_word4(a : CtWord4, b : CtWord4) -> CtChoice {
  let diff = (a.l0 ^ b.l0) | (a.l1 ^ b.l1) | (a.l2 ^ b.l2) | (a.l3 ^ b.l3)
  ct_is_zero_u64(diff)
}

///|
pub impl Eq for CtWord4 with equal(self, other) {
  ct_eq_word4(self, other).to_bool()
}

///|
/// Branchless constant-time conditional select for `CtWord4`.
pub fn ct_select_word4(
  choice : CtChoice,
  if_true : CtWord4,
  if_false : CtWord4,
) -> CtWord4 {
  let mask = choice.to_mask()
  {
    l0: if_false.l0 ^ (mask & (if_true.l0 ^ if_false.l0)),
    l1: if_false.l1 ^ (mask & (if_true.l1 ^ if_false.l1)),
    l2: if_false.l2 ^ (mask & (if_true.l2 ^ if_false.l2)),
    l3: if_false.l3 ^ (mask & (if_true.l3 ^ if_false.l3)),
  }
}

///|
/// Branchless constant-time conditional swap for `CtWord4` pairs.
pub fn ct_swap_word4(
  choice : CtChoice,
  a : CtWord4,
  b : CtWord4,
) -> (CtWord4, CtWord4) {
  let mask = choice.to_mask()
  let d0 = mask & (a.l0 ^ b.l0)
  let d1 = mask & (a.l1 ^ b.l1)
  let d2 = mask & (a.l2 ^ b.l2)
  let d3 = mask & (a.l3 ^ b.l3)
  (
    { l0: a.l0 ^ d0, l1: a.l1 ^ d1, l2: a.l2 ^ d2, l3: a.l3 ^ d3 },
    { l0: b.l0 ^ d0, l1: b.l1 ^ d1, l2: b.l2 ^ d2, l3: b.l3 ^ d3 },
  )
}

///|
/// Constant-time linear table lookup over `FixedArray[CtWord4]`.
/// Scans every entry unconditionally so memory access pattern is secret-independent.
pub fn ct_lookup_word4(table : FixedArray[CtWord4], index : UInt) -> CtWord4 {
  let mut r0 = 0UL
  let mut r1 = 0UL
  let mut r2 = 0UL
  let mut r3 = 0UL
  for i = 0; i < table.length(); i = i + 1 {
    let hit = ct_eq_u32(i.reinterpret_as_uint(), index)
    let mask = hit.to_mask()
    let entry = table[i]
    r0 = r0 ^ (mask & (entry.l0 ^ r0))
    r1 = r1 ^ (mask & (entry.l1 ^ r1))
    r2 = r2 ^ (mask & (entry.l2 ^ r2))
    r3 = r3 ^ (mask & (entry.l3 ^ r3))
  }
  { l0: r0, l1: r1, l2: r2, l3: r3 }
}
