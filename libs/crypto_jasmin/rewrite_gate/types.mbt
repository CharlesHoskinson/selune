///|
/// Core types, verdicts, authoritative out-of-band policies, candidate submissions,
/// search feedback payloads, and check results for Silverfire v1.0.0 Stage 5/6
/// Jasmin Rewrite Gate (`Q12-04`..`Q12-20`).

///|
pub const REQUIRED_REWRITE_TARGET_ARCH : String = "x86-64"

///|
pub const REQUIRED_JASMINC_VERSION : String = "2026.09.1"

///|
/// Explicit rewrite gate disposition status (`Q12-04`, `Q12-13`).
/// `GateNeedsRun` (`"NEEDS-RUN"`) is a gate/coordinator disposition for absent
/// observations and NEVER a `ReceiptV2` verdict word (`Q01-10`).
#derive(Eq, @debug.Debug)
pub(all) enum RewriteGateStatus {
  GateAccepted
  GateNeedsRun
  GateRejected
}

///|
pub fn RewriteGateStatus::as_str(self : RewriteGateStatus) -> String {
  match self {
    GateAccepted => "ACCEPTED"
    GateNeedsRun => "NEEDS-RUN"
    GateRejected => "REJECTED"
  }
}

///|
/// Mandatory out-of-band expected outer envelope SHA-256 digests per receipt slot.
/// Every required receipt slot MUST carry an independent 64-hex expected envelope
/// digest provided by authoritative config; empty/missing digests ALWAYS fail closed
/// (NEVER self-derived from submitted raw JSON bytes).
#derive(Eq, @debug.Debug)
pub(all) struct ExpectedReceiptEnvelopes {
  jasmin2ec_extract : String
  easycrypt_equiv : String
  jasmin_ct_doit : String
  jasmin_ct_sct : String
  jasmin_checksafety : String
  build_1 : String
  build_2 : String
  binary_erasure : String
  hw_diff_test : String
}

///|
pub fn ExpectedReceiptEnvelopes::empty() -> ExpectedReceiptEnvelopes {
  {
    jasmin2ec_extract: "",
    easycrypt_equiv: "",
    jasmin_ct_doit: "",
    jasmin_ct_sct: "",
    jasmin_checksafety: "",
    build_1: "",
    build_2: "",
    binary_erasure: "",
    hw_diff_test: "",
  }
}

///|
/// Out-of-band authoritative reference metadata supplied by the checker/policy.
/// NEVER populated from untrusted candidate submissions.
/// Checker-owned measured bytes (or corresponding ReadStore paths) MUST be
/// provided for the frozen reference `.ec`, reference binary, and pinned tool
/// binaries (`jasminc`, `jasmin2ec`, `easycrypt`) so the checker directly
/// measures their SHA-256 digests rather than trusting well-formed hex strings.
#derive(Eq, @debug.Debug)
pub(all) struct AuthoritativeReferenceConfig {
  target_arch : String
  jasminc_version : String
  pinned_jasminc_sha256 : String
  pinned_jasminc_binary_path : String
  pinned_jasminc_binary_bytes : Bytes?
  pinned_jasmin2ec_sha256 : String
  pinned_jasmin2ec_binary_path : String
  pinned_jasmin2ec_binary_bytes : Bytes?
  pinned_easycrypt_sha256 : String
  pinned_easycrypt_binary_path : String
  pinned_easycrypt_binary_bytes : Bytes?
  expected_tree_oid : String
  expected_toolchain_digest : String
  frozen_reference_jazz_path : String
  frozen_reference_jazz_sha256 : String
  frozen_reference_ec_path : String
  frozen_reference_ec_sha256 : String
  frozen_reference_ec_bytes : Bytes?
  frozen_reference_binary_path : String
  frozen_reference_binary_sha256 : String
  frozen_reference_binary_bytes : Bytes?
  expected_equiv_goal_name : String
  expected_equiv_theorem_sha256 : String
  frozen_reference_jazz_source : String
  frozen_reference_asm_source : String
  reference_stack_zero_mode : String
  reference_compile_flags : Array[String]
  build_env_id : String
  expected_envelopes : ExpectedReceiptEnvelopes
}

///|
/// Untrusted candidate rewrite submission inspected by `evaluate_rewrite_gate`.
#derive(Eq, @debug.Debug)
pub(all) struct CandidateSubmission {
  candidate_id : String
  candidate_jazz_source : String
  candidate_asm_source : String
  candidate_artifact_sha256 : String
  candidate_stack_zero_mode : String
  candidate_compile_flags : Array[String]
  build_env_id_1 : String
  build_artifact_sha256_1 : String
  build_env_id_2 : String
  build_artifact_sha256_2 : String
  build_receipt_1 : Bytes?
  build_receipt_2 : Bytes?
  jasmin2ec_extract_receipt : Bytes?
  easycrypt_equiv_receipt : Bytes?
  jasmin_ct_doit_receipt : Bytes?
  jasmin_ct_sct_receipt : Bytes?
  jasmin_checksafety_receipt : Bytes?
  binary_erasure_receipt : Bytes?
  hw_diff_test_receipt : Bytes?
}

///|
/// Full structured decision returned by `evaluate_rewrite_gate` (`Q12-04`..`Q12-14`).
#derive(Eq, @debug.Debug)
pub(all) struct RewriteGateResult {
  accepted : Bool
  status : RewriteGateStatus
  verdict : @ev.EvidenceStatus
  evidence_level : @ev.EvidenceLevel
  candidate_source_sha256 : String
  candidate_artifact_sha256 : String
  missing_observations : Array[String]
  new_instructions : Array[String]
  missing_slh_operators : Array[String]
  diagnostics : Array[String]
}

///|
/// Origin of a rewrite search feedback event (`Q12-15`, `Q12-16`).
#derive(Eq, @debug.Debug)
pub(all) enum FeedbackOrigin {
  DifferentialTest
  EasyCryptProofGoal
  AbstractSolverFailure
  IrreproducibleTrace
}

///|
pub fn FeedbackOrigin::as_str(self : FeedbackOrigin) -> String {
  match self {
    DifferentialTest => "differential-test"
    EasyCryptProofGoal => "easycrypt-proof-goal"
    AbstractSolverFailure => "abstract-solver-failure"
    IrreproducibleTrace => "irreproducible-trace"
  }
}

///|
pub fn FeedbackOrigin::parse(s : String) -> FeedbackOrigin? {
  match s {
    "differential-test" => Some(DifferentialTest)
    "easycrypt-proof-goal" | "proof-goal" => Some(EasyCryptProofGoal)
    "abstract-solver-failure" => Some(AbstractSolverFailure)
    "irreproducible-trace" => Some(IrreproducibleTrace)
    _ => None
  }
}

///|
/// Search service feedback classification (`Q12-15`, `Q12-16`).
#derive(Eq, @debug.Debug)
pub(all) enum FeedbackKind {
  FeedbackCounterexample
  FeedbackDiagnostic
}

///|
pub fn FeedbackKind::as_str(self : FeedbackKind) -> String {
  match self {
    FeedbackCounterexample => "counterexample"
    FeedbackDiagnostic => "diagnostic"
  }
}

///|
pub fn FeedbackKind::parse(s : String) -> FeedbackKind? {
  match s {
    "counterexample" => Some(FeedbackCounterexample)
    "diagnostic" => Some(FeedbackDiagnostic)
    _ => None
  }
}

///|
/// Authoritative out-of-band replay verification context for `Q12-15` bound
/// counterexample replay (`GateVerifier`, `AttachmentStore`, `ReadStore`,
/// expected live tree OID, pinned toolchain digest, and independent expected
/// outer envelope SHA-256 of the replay receipt).
pub(all) struct FeedbackReplayContext {
  verifier : @ev.GateVerifier
  attachment_store : @ev.AttachmentStore
  read_store : @ev.ReadStore
  expected_tree_oid : String
  expected_toolchain_digest : String
  expected_replay_envelope_sha256 : String
}

///|
/// Typed search feedback payload checked by `validate_feedback_payload` (`Q12-15`, `Q12-16`).
/// Concrete counterexamples MUST carry strictly parseable hex inputs/outputs plus
/// independent replay binding (`ref_artifact_sha256`, `cand_artifact_sha256`,
/// `replay_receipt_json`, `expected_replay_envelope_sha256`).
#derive(Eq, @debug.Debug)
pub(all) struct SearchFeedbackPayload {
  origin : FeedbackOrigin
  kind : FeedbackKind
  reproduced : Bool
  input_hex : String
  ref_output_hex : String
  cand_output_hex : String
  ref_artifact_sha256 : String
  cand_artifact_sha256 : String
  replay_receipt_json : String
  expected_replay_envelope_sha256 : String
  target_kernel : String
  detail : String
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct FeedbackValidationResult {
  valid : Bool
  verdict : @ev.EvidenceStatus
  diagnostics : Array[String]
}

///|
/// Internal POSIX read-only probe result (`Q12-17`).
#derive(Eq, @debug.Debug)
struct OsRoProbeResult {
  supported : Bool
  is_dir : Bool
  is_symlink : Bool
  dir_write_bits : Int
  file_write_bits : Int
  write_probe_denied : Bool
  probe_errno : Int
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct CheckerCellCheckResult {
  ok : Bool
  verdict : @ev.EvidenceStatus
  dir_path : String
  dir_write_bits : Int
  file_write_bits : Int
  write_probe_denied : Bool
  probe_errno : Int
  diagnostics : Array[String]
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct ReferenceDigestCheckResult {
  ok : Bool
  verdict : @ev.EvidenceStatus
  actual_jazz_sha256 : String
  actual_ec_sha256 : String
  diagnostics : Array[String]
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct LanePinCheckResult {
  ok : Bool
  verdict : @ev.EvidenceStatus
  target_arch : String
  jasminc_version : String
  actual_jasminc_sha256 : String
  diagnostics : Array[String]
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct Aarch64PackCheckResult {
  ok : Bool
  verdict : @ev.EvidenceStatus
  pack_name : String
  entries_inspected : Int
  aarch64_entries_checked : Int
  diagnostics : Array[String]
}

///|
/// Helper: returns `true` iff any diagnostic starts with `prefix`.
pub fn has_diagnostic_prefix(
  diagnostics : Array[String],
  prefix : String,
) -> Bool {
  for d in diagnostics {
    if d.has_prefix(prefix) {
      return true
    }
  }
  false
}
