///|
/// Silverfire v1.0.0 Q04 Uniform Auditor / Backend Plugin Interface
/// (`Q04-01`, `Q04-02`, `Q04-03`, `Q04-07`, `Q04-08`).
///
/// Core cap-clamping, receipt-kind prohibition, and cleanliness invariants are
/// delegated directly to the dual-prelude `moon prove` kernel in
/// `hoskinson/formal_bridge/proofs` (zero drift, WD-SF-007 / WD-SF-008).
///
/// Preserves 100% backward compatibility with existing `libs/formal_bridge`
/// (`ImplProofReceipt`, `EvidenceLevel { L2; L3 }`, `ReleaseManifest`, etc.).

///|
pub const SILVERFIRE_EVIDENCE_SCHEMA_V2 : String = "silverfire-evidence/2"

///|
pub const COORDINATOR_NEEDS_RUN_STATUS : String = "NEEDS-RUN"

///|
/// Four-tier non-upgradable Silverfire evidence lattice (`L0`..`L3`).
/// Coexists alongside legacy `EvidenceLevel { L2; L3 }` in `bundle.mbt` for
/// 100% API compatibility.
#derive(Eq, Debug)
pub(all) enum LatticeLevel {
  TierL0
  TierL1
  TierL2
  TierL3
}

///|
pub fn LatticeLevel::to_rank(self : LatticeLevel) -> Int {
  match self {
    TierL0 => 0
    TierL1 => 1
    TierL2 => 2
    TierL3 => 3
  }
}

///|
pub fn LatticeLevel::from_rank(rank : Int) -> LatticeLevel {
  if rank >= 3 {
    TierL3
  } else if rank == 2 {
    TierL2
  } else if rank == 1 {
    TierL1
  } else {
    TierL0
  }
}

///|
pub fn LatticeLevel::as_str(self : LatticeLevel) -> String {
  match self {
    TierL0 => "L0"
    TierL1 => "L1"
    TierL2 => "L2"
    TierL3 => "L3"
  }
}

///|
pub fn LatticeLevel::from_legacy_level(lvl : EvidenceLevel) -> LatticeLevel {
  match lvl {
    EvidenceLevel::L2 => LatticeLevel::TierL2
    EvidenceLevel::L3 => LatticeLevel::TierL3
  }
}

///|
/// Strict 10-word Silverfire EvidenceVerdict vocabulary (`Q01`, `Q02`, `Q04`).
/// `NEEDS-RUN` is strictly a coordinator status word and NEVER an EvidenceVerdict.
#derive(Eq, Debug)
pub(all) enum EvidenceVerdict {
  VerdictProved
  VerdictPassed
  VerdictFailed
  VerdictDisproved
  VerdictCounterexample
  VerdictTimeout
  VerdictUnknown
  VerdictUnsupported
  VerdictCancelled
  VerdictToolError
}

///|
pub fn EvidenceVerdict::as_str(self : EvidenceVerdict) -> String {
  match self {
    VerdictProved => "proved"
    VerdictPassed => "passed"
    VerdictFailed => "failed"
    VerdictDisproved => "disproved"
    VerdictCounterexample => "counterexample"
    VerdictTimeout => "timeout"
    VerdictUnknown => "unknown"
    VerdictUnsupported => "unsupported"
    VerdictCancelled => "cancelled"
    VerdictToolError => "tool-error"
  }
}

///|
pub fn EvidenceVerdict::code(self : EvidenceVerdict) -> Int {
  match self {
    VerdictProved => 0
    VerdictPassed => 1
    VerdictFailed => 2
    VerdictDisproved => 3
    VerdictCounterexample => 4
    VerdictTimeout => 5
    VerdictUnknown => 6
    VerdictUnsupported => 7
    VerdictCancelled => 8
    VerdictToolError => 9
  }
}

///|
/// Only `proved` and `passed` are passing verdicts.
/// `timeout`, `unknown`, `unsupported`, `cancelled`, and `tool-error` are NEVER passing.
pub fn EvidenceVerdict::is_passing(self : EvidenceVerdict) -> Bool {
  match self {
    VerdictProved | VerdictPassed => true
    _ => false
  }
}

///|
/// Receipt issuer kind (`silverfire-evidence/2`).
/// The Backend interface permits ONLY `Evidence` (Q04-07).
#derive(Eq, Debug)
pub(all) enum BackendReceiptKind {
  Evidence
  Gate
  RunOpen
}

///|
pub fn BackendReceiptKind::as_str(self : BackendReceiptKind) -> String {
  match self {
    Evidence => "evidence"
    Gate => "gate"
    RunOpen => "run-open"
  }
}

///|
pub fn BackendReceiptKind::code(self : BackendReceiptKind) -> Int {
  match self {
    Evidence => 0
    Gate => 1
    RunOpen => 2
  }
}

///|
/// Receipt issuer role (`silverfire-evidence/2`).
#derive(Eq, Debug)
pub(all) enum BackendIssuerRole {
  BackendLane
  MasterCoordinator
}

///|
pub fn BackendIssuerRole::as_str(self : BackendIssuerRole) -> String {
  match self {
    BackendLane => "backend-lane"
    MasterCoordinator => "master-coordinator"
  }
}

///|
pub fn BackendIssuerRole::code(self : BackendIssuerRole) -> Int {
  match self {
    BackendLane => 0
    MasterCoordinator => 1
  }
}

///|
/// Declared Backend taxonomy aligned 1-to-1 with Q02 Backend caps.
#derive(Eq, Debug)
pub(all) enum BackendFamily {
  FamilyLean
  FamilyVeil
  FamilyLeanBvDecide
  FamilyMoonProve
  FamilyEasyCrypt
  FamilyLlvmCtSmt
  FamilyCbmc
  FamilyBinsecRel
  FamilyCryptoline
  FamilySaw
  FamilyBitwuzla
  FamilyQuint
  FamilyJasminCt
  FamilyJasminChecksafety
  FamilyUnitTest
  FamilyDifferentialTest
  FamilyFuzz
  FamilyDudect
  FamilyAsan
  FamilyBenchmark
  FamilyEmpiricalOther(String)
}

///|
pub fn BackendFamily::canonical_name(self : BackendFamily) -> String {
  match self {
    FamilyLean => "lean"
    FamilyVeil => "veil"
    FamilyLeanBvDecide => "lean_bv_decide"
    FamilyMoonProve => "moon_prove"
    FamilyEasyCrypt => "easycrypt"
    FamilyLlvmCtSmt => "llvm_ct_smt"
    FamilyCbmc => "cbmc"
    FamilyBinsecRel => "binsec_rel"
    FamilyCryptoline => "cryptoline"
    FamilySaw => "saw"
    FamilyBitwuzla => "bitwuzla"
    FamilyQuint => "quint"
    FamilyJasminCt => "jasmin-ct"
    FamilyJasminChecksafety => "jasmin-checksafety"
    FamilyUnitTest => "unit-test"
    FamilyDifferentialTest => "differential-test"
    FamilyFuzz => "fuzz"
    FamilyDudect => "dudect"
    FamilyAsan => "asan"
    FamilyBenchmark => "benchmark"
    FamilyEmpiricalOther(name) => name
  }
}

///|
/// Family code matching `hoskinson/formal_bridge/proofs` and Q02:
/// 0=empirical (L0), 1=quint/jasmin-ct/checksafety (L1), 2=SMT/BMC (L1/L2),
/// 3=moon_prove/easycrypt (L2), 4=lean_bv_decide (L2), 5=strict lean/veil (L3).
pub fn BackendFamily::family_code(self : BackendFamily) -> Int {
  match self {
    FamilyLean | FamilyVeil => 5
    FamilyLeanBvDecide => 4
    FamilyMoonProve | FamilyEasyCrypt => 3
    FamilyLlvmCtSmt
    | FamilyCbmc
    | FamilyBinsecRel
    | FamilyCryptoline
    | FamilySaw
    | FamilyBitwuzla => 2
    FamilyQuint | FamilyJasminCt | FamilyJasminChecksafety => 1
    FamilyUnitTest
    | FamilyDifferentialTest
    | FamilyFuzz
    | FamilyDudect
    | FamilyAsan
    | FamilyBenchmark
    | FamilyEmpiricalOther(_) => 0
  }
}

///|
/// Supported execution modes declared on a Backend plugin manifest (Q04-02).
#derive(Eq, Debug)
pub(all) enum BackendMode {
  ModeExhaustive
  ModeBounded
  ModeSimulation
  ModeWitnessReachability
  ModeMutantRefutation
  ModeEmpirical
}

///|
pub fn BackendMode::as_str(self : BackendMode) -> String {
  match self {
    ModeExhaustive => "exhaustive"
    ModeBounded => "bounded"
    ModeSimulation => "simulation"
    ModeWitnessReachability => "witness-reachability"
    ModeMutantRefutation => "mutant-refutation"
    ModeEmpirical => "empirical"
  }
}

///|
/// Canonical integer mode code aligned with `hoskinson/formal_bridge/proofs`:
/// 0 = empirical, 1 = simulation/witness/mutant, 2 = bounded, 3 = exhaustive.
pub fn BackendMode::mode_code(self : BackendMode) -> Int {
  match self {
    ModeExhaustive => 3
    ModeBounded => 2
    ModeSimulation | ModeWitnessReachability | ModeMutantRefutation => 1
    ModeEmpirical => 0
  }
}

///|
/// Typed fail-closed error enumeration for the Q04 Backend plugin interface.
#derive(Eq, Debug)
pub(all) enum BackendError {
  InvalidSchema(String)
  InvalidManifest(String)
  MissingMaxEvidenceLevel(String)
  InvalidEvidenceLevel(String)
  InvalidBackendFamily(String)
  InvalidBackendMode(String)
  DuplicatePlugin(String)
  PluginNotRegistered(String)
  PluginCapViolation(String)
  EvidenceLevelExceedsCap(claimed~ : LatticeLevel, effective_cap~ : LatticeLevel)
  InvalidVerdictWord(String)
  NeedsRunForbiddenInReceipt
  ForbiddenReceiptKind(kind~ : String, issuer_role~ : String)
  NonConformingResponse(String)
  RequestReceiptMismatch(field~ : String, expected~ : String, actual~ : String)
  InvalidField(field~ : String, detail~ : String)
  DigestMismatch(expected~ : String, actual~ : String)
  DirtyTreeRejected(dirty_count~ : Int, dirty_paths~ : Array[String])
  MissingPlannedRequest(row~ : String, backend_tool_id~ : String)
  CoordinatorAuditFailed(String)
  QuintConfigInvalid(String)
  LegacyQuintRunnerRejected(String)
  InvalidJson(String)
}

///|
pub fn BackendError::to_string(self : BackendError) -> String {
  match self {
    InvalidSchema(s) => "invalid schema: " + s
    InvalidManifest(s) => "invalid manifest: " + s
    MissingMaxEvidenceLevel(tool) =>
      "plugin manifest missing required max_evidence_level: " + tool
    InvalidEvidenceLevel(s) => "invalid evidence level: " + s
    InvalidBackendFamily(s) => "invalid backend family: " + s
    InvalidBackendMode(s) => "invalid backend mode: " + s
    DuplicatePlugin(id) => "duplicate backend plugin id: " + id
    PluginNotRegistered(id) => "backend plugin not registered: " + id
    PluginCapViolation(s) => "plugin cap clamping violation: " + s
    EvidenceLevelExceedsCap(claimed~, effective_cap~) =>
      "receipt evidence_level " +
      claimed.as_str() +
      " exceeds clamped effective cap " +
      effective_cap.as_str()
    InvalidVerdictWord(w) => "invalid 10-word verdict: " + w
    NeedsRunForbiddenInReceipt =>
      "NEEDS-RUN is a coordinator report status and is forbidden as a Receipt result word"
    ForbiddenReceiptKind(kind~, issuer_role~) =>
      "Backend interface prohibits receipt kind=" +
      kind +
      " issuer_role=" +
      issuer_role +
      " (only kind=evidence from backend-lane is permitted)"
    NonConformingResponse(s) => "non-conforming Backend response: " + s
    RequestReceiptMismatch(field~, expected~, actual~) =>
      "Backend receipt mismatch on " +
      field +
      ": expected " +
      expected +
      ", got " +
      actual
    InvalidField(field~, detail~) => "invalid field " + field + ": " + detail
    DigestMismatch(expected~, actual~) =>
      "receipt_sha256 mismatch: expected " + expected + ", got " + actual
    DirtyTreeRejected(dirty_count~, dirty_paths~) =>
      "release Gate rejected dirty tree receipt: dirty_count=" +
      dirty_count.to_string() +
      ", dirty_paths=" +
      dirty_paths.length().to_string()
    MissingPlannedRequest(row~, backend_tool_id~) =>
      "missing-planned-request (unplanned-receipt-refused): row=" +
      row +
      ", backend_tool_id=" +
      backend_tool_id
    CoordinatorAuditFailed(s) => "coordinator audit failed: " + s
    QuintConfigInvalid(s) => "invalid Quint plugin configuration: " + s
    LegacyQuintRunnerRejected(s) => "legacy Quint runner rejected: " + s
    InvalidJson(s) => "invalid JSON: " + s
  }
}

///|
pub fn parse_lattice_level(s : String) -> Result[LatticeLevel, BackendError] {
  match s {
    "L0" => Ok(TierL0)
    "L1" => Ok(TierL1)
    "L2" => Ok(TierL2)
    "L3" => Ok(TierL3)
    _ => Err(InvalidEvidenceLevel(s))
  }
}

///|
/// Parse a strict 10-word Silverfire EvidenceVerdict.
/// Explicitly rejects `"NEEDS-RUN"` with `NeedsRunForbiddenInReceipt` (Q04-05).
pub fn parse_evidence_verdict_strict(
  s : String,
) -> Result[EvidenceVerdict, BackendError] {
  if s == COORDINATOR_NEEDS_RUN_STATUS {
    return Err(NeedsRunForbiddenInReceipt)
  }
  match s {
    "proved" => Ok(VerdictProved)
    "passed" => Ok(VerdictPassed)
    "failed" => Ok(VerdictFailed)
    "disproved" => Ok(VerdictDisproved)
    "counterexample" => Ok(VerdictCounterexample)
    "timeout" => Ok(VerdictTimeout)
    "unknown" => Ok(VerdictUnknown)
    "unsupported" => Ok(VerdictUnsupported)
    "cancelled" => Ok(VerdictCancelled)
    "tool-error" => Ok(VerdictToolError)
    _ => Err(InvalidVerdictWord(s))
  }
}

///|
pub fn parse_backend_receipt_kind(
  s : String,
) -> Result[BackendReceiptKind, BackendError] {
  match s {
    "evidence" => Ok(Evidence)
    "gate" => Ok(Gate)
    "run-open" => Ok(RunOpen)
    _ => Err(InvalidField(field="kind", detail="unknown receipt kind: " + s))
  }
}

///|
pub fn parse_backend_issuer_role(
  s : String,
) -> Result[BackendIssuerRole, BackendError] {
  match s {
    "backend-lane" => Ok(BackendLane)
    "master-coordinator" => Ok(MasterCoordinator)
    _ =>
      Err(
        InvalidField(field="issuer.role", detail="unknown issuer role: " + s),
      )
  }
}

///|
pub fn parse_backend_family_strict(
  s : String,
) -> Result[BackendFamily, BackendError] {
  match s {
    "lean" | "lean4" => Ok(FamilyLean)
    "veil" | "veil-through-lean" => Ok(FamilyVeil)
    "lean_bv_decide" => Ok(FamilyLeanBvDecide)
    "moon_prove" | "moon-prove" => Ok(FamilyMoonProve)
    "easycrypt" | "jasmin2ec" => Ok(FamilyEasyCrypt)
    "llvm_ct_smt" | "llvm-ct-smt" => Ok(FamilyLlvmCtSmt)
    "cbmc" => Ok(FamilyCbmc)
    "binsec_rel" | "binsec" => Ok(FamilyBinsecRel)
    "cryptoline" => Ok(FamilyCryptoline)
    "saw" => Ok(FamilySaw)
    "bitwuzla" => Ok(FamilyBitwuzla)
    "quint" => Ok(FamilyQuint)
    "jasmin-ct" | "jasmin_ct" => Ok(FamilyJasminCt)
    "jasmin-checksafety" | "jasmin_checksafety" => Ok(FamilyJasminChecksafety)
    "test" | "unit-test" | "native-test" | "conformance" | "oracle-replay" =>
      Ok(FamilyUnitTest)
    "differential" | "differential-test" | "sim-parity" =>
      Ok(FamilyDifferentialTest)
    "fuzz" => Ok(FamilyFuzz)
    "dudect" | "ct-receipt" => Ok(FamilyDudect)
    "asan" | "c-asan" | "c11-asan-canary" => Ok(FamilyAsan)
    "benchmark" | "measurement" | "dual-host-scaling" => Ok(FamilyBenchmark)
    "empirical" => Ok(FamilyEmpiricalOther("empirical"))
    _ => Err(InvalidBackendFamily(s))
  }
}

///|
pub fn parse_backend_mode(s : String) -> Result[BackendMode, BackendError] {
  match s {
    "exhaustive" => Ok(ModeExhaustive)
    "bounded" => Ok(ModeBounded)
    "simulation" => Ok(ModeSimulation)
    "witness-reachability" => Ok(ModeWitnessReachability)
    "mutant-refutation" => Ok(ModeMutantRefutation)
    "empirical" => Ok(ModeEmpirical)
    _ => Err(InvalidBackendMode(s))
  }
}

///|
pub fn is_valid_git_tree_sha(s : String) -> Bool {
  let n = s.length()
  if n != 40 && n != 64 {
    return false
  }
  let mut all_zero = true
  for i = 0; i < n; i = i + 1 {
    let cu = s.code_unit_at(i).to_int()
    let is_digit = cu >= 0x30 && cu <= 0x39
    let is_lower_hex = cu >= 0x61 && cu <= 0x66
    if !is_digit && !is_lower_hex {
      return false
    }
    if cu != 0x30 {
      all_zero = false
    }
  }
  !all_zero
}

///|
fn is_valid_row_key(row : String) -> Bool {
  if is_blank_string(row) {
    return false
  }
  // Reject multi-row comma/semicolon/newline aggregations in a single row key (Q04-01)
  for i = 0; i < row.length(); i = i + 1 {
    let cu = row.code_unit_at(i).to_int()
    if cu == 0x2C || cu == 0x3B || cu == 0x0A || cu == 0x0D || cu == 0x20 {
      return false
    }
  }
  true
}

///|
fn lex_compare_utf8_fb(a : String, b : String) -> Int {
  let ba = @utf8.encode(a)
  let bb = @utf8.encode(b)
  let min_len = if ba.length() < bb.length() { ba.length() } else { bb.length() }
  for i = 0; i < min_len; i = i + 1 {
    let xa = ba[i].to_int()
    let xb = bb[i].to_int()
    if xa < xb {
      return -1
    } else if xa > xb {
      return 1
    }
  }
  if ba.length() < bb.length() {
    -1
  } else if ba.length() > bb.length() {
    1
  } else {
    0
  }
}

///|
fn sort_strings_utf8_fb(xs : Array[String], dedup? : Bool = false) -> Array[String] {
  let out : Array[String] = []
  for s in xs {
    out.push(s)
  }
  for i = 1; i < out.length(); i = i + 1 {
    let key = out[i]
    let mut j = i - 1
    while j >= 0 && lex_compare_utf8_fb(out[j], key) > 0 {
      out[j + 1] = out[j]
      j = j - 1
    }
    out[j + 1] = key
  }
  if !dedup {
    return out
  }
  let uniq : Array[String] = []
  for s in out {
    if uniq.length() == 0 || uniq[uniq.length() - 1] != s {
      uniq.push(s)
    }
  }
  uniq
}

///|
fn write_quoted_json_str(sb : StringBuilder, s : String) -> Unit {
  json_escape_into(sb, s)
}

///|
fn write_compact_str_array(sb : StringBuilder, xs : Array[String]) -> Unit {
  sb.write_char('[')
  for i = 0; i < xs.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    write_quoted_json_str(sb, xs[i])
  }
  sb.write_char(']')
}

///|
/// Q04-02 Backend Plugin Manifest.
/// Every Backend plugin manifest MUST declare `max_evidence_level` (`L0`..`L3`),
/// its `backend_family`, `tool_id`, and `supported_modes`.
#derive(Eq, Debug)
pub(all) struct BackendPluginManifest {
  tool_id : String
  backend_family : BackendFamily
  max_evidence_level : LatticeLevel?
  supported_modes : Array[BackendMode]
  plugin_version : String
}

///|
pub fn BackendPluginManifest::to_canonical_json(
  self : BackendPluginManifest,
) -> String {
  let sb = StringBuilder()
  sb.write_string("{\"backend_family\":")
  write_quoted_json_str(sb, self.backend_family.canonical_name())
  match self.max_evidence_level {
    Some(lvl) => {
      sb.write_string(",\"max_evidence_level\":")
      write_quoted_json_str(sb, lvl.as_str())
    }
    None => ()
  }
  sb.write_string(",\"plugin_version\":")
  write_quoted_json_str(sb, self.plugin_version)
  sb.write_string(",\"supported_modes\":[")
  for i = 0; i < self.supported_modes.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    write_quoted_json_str(sb, self.supported_modes[i].as_str())
  }
  sb.write_string("],\"tool_id\":")
  write_quoted_json_str(sb, self.tool_id)
  sb.write_char('}')
  sb.to_string()
}

///|
/// Parse and validate a JSON Backend plugin manifest (`Q04-02`).
/// Rejects manifests omitting `max_evidence_level` or declaring unknown levels,
/// unknown backend families, or empty tool ids.
pub fn parse_backend_plugin_manifest_json(
  json_text : String,
) -> Result[BackendPluginManifest, BackendError] {
  let root = match parse_json_strict(json_text) {
    Ok(v) => v
    Err(e) => return Err(InvalidJson(e))
  }
  let obj = match root {
    JObj(m) => m
    _ => return Err(InvalidManifest("plugin manifest root must be a JSON object"))
  }
  let tool_id = match obj_get_str(obj, "tool_id") {
    Ok(s) =>
      if is_blank_string(s) {
        return Err(InvalidManifest("tool_id must be non-empty"))
      } else {
        s
      }
    Err(e) => return Err(InvalidManifest(e))
  }
  let family_str = match obj_get_str(obj, "backend_family") {
    Ok(s) => s
    Err(e) => return Err(InvalidManifest(e))
  }
  let backend_family = match parse_backend_family_strict(family_str) {
    Ok(f) => f
    Err(e) => return Err(e)
  }
  let max_lvl_val = match obj.get("max_evidence_level") {
    Some(JStr(s)) =>
      match parse_lattice_level(s) {
        Ok(lvl) => lvl
        Err(e) => return Err(e)
      }
    Some(_) =>
      return Err(
        InvalidEvidenceLevel("max_evidence_level must be a string (L0..L3)"),
      )
    None => return Err(MissingMaxEvidenceLevel(tool_id))
  }
  let mode_strs = match parse_string_array(obj, "supported_modes") {
    Ok(arr) => arr
    Err(e) => return Err(InvalidManifest(e))
  }
  if mode_strs.length() == 0 {
    return Err(InvalidManifest("supported_modes must contain at least one mode"))
  }
  let modes : Array[BackendMode] = []
  for m in mode_strs {
    match parse_backend_mode(m) {
      Ok(bm) => modes.push(bm)
      Err(e) => return Err(e)
    }
  }
  let plugin_version = match obj.get("plugin_version") {
    Some(JStr(v)) =>
      if is_blank_string(v) {
        return Err(InvalidManifest("plugin_version must be non-empty"))
      } else {
        v
      }
    None => "1.0.0"
    Some(_) =>
      return Err(InvalidManifest("plugin_version must be a string"))
  }
  Ok({
    tool_id,
    backend_family,
    max_evidence_level: Some(max_lvl_val),
    supported_modes: modes,
    plugin_version,
  })
}

///|
/// Core-validated and Q02-clamped Backend plugin registration (`Q04-02`, `Q04-03`).
#derive(Eq, Debug)
pub(all) struct RegisteredBackendPlugin {
  manifest : BackendPluginManifest
  declared_max : LatticeLevel
  core_cap : LatticeLevel
  effective_max : LatticeLevel
  was_clamped : Bool
}

///|
fn manifest_supports_exhaustive(modes : Array[BackendMode]) -> Bool {
  for m in modes {
    if m == ModeExhaustive {
      return true
    }
  }
  false
}

///|
/// Validate a Backend plugin manifest (`Q04-02`) and unconditionally clamp its
/// `max_evidence_level` to the Q02 core cap of its declared `BackendFamily`
/// (`Q04-03`) via the dual-prelude proved kernel `hoskinson/formal_bridge/proofs`.
pub fn validate_and_clamp_plugin_manifest(
  manifest : BackendPluginManifest,
) -> Result[RegisteredBackendPlugin, BackendError] {
  if is_blank_string(manifest.tool_id) {
    return Err(InvalidManifest("tool_id must be non-empty"))
  }
  if is_blank_string(manifest.plugin_version) {
    return Err(InvalidManifest("plugin_version must be non-empty"))
  }
  if manifest.supported_modes.length() == 0 {
    return Err(InvalidManifest("supported_modes must not be empty"))
  }
  let declared_max = match manifest.max_evidence_level {
    Some(lvl) => lvl
    None => return Err(MissingMaxEvidenceLevel(manifest.tool_id))
  }
  let fam_code = manifest.backend_family.family_code()
  let supports_exh = manifest_supports_exhaustive(manifest.supported_modes)
  let core_cap_rank = @proofs.core_backend_cap_rank(
    fam_code,
    supports_exh,
    true,
    true,
  )
  let eff_rank = @proofs.effective_plugin_registration_cap(
    fam_code,
    declared_max.to_rank(),
    supports_exh,
  )
  let core_cap = LatticeLevel::from_rank(core_cap_rank)
  let effective_max = LatticeLevel::from_rank(eff_rank)
  let was_clamped = eff_rank < declared_max.to_rank()
  Ok({ manifest, declared_max, core_cap, effective_max, was_clamped })
}

///|
/// Audit check (`Q04-03` negative control): verifies that a registered plugin
/// entry did NOT bypass Q02 core clamping (`effective_max == min(declared_max, core_cap)`).
pub fn verify_registered_plugin_cap(
  reg : RegisteredBackendPlugin,
) -> Result[Unit, BackendError] {
  let expected = match validate_and_clamp_plugin_manifest(reg.manifest) {
    Ok(e) => e
    Err(err) => return Err(err)
  }
  if reg.effective_max.to_rank() > expected.core_cap.to_rank() {
    return Err(
      PluginCapViolation(
        "plugin " +
        reg.manifest.tool_id +
        " effective_max " +
        reg.effective_max.as_str() +
        " exceeds Q02 core cap " +
        expected.core_cap.as_str(),
      ),
    )
  }
  if reg.effective_max != expected.effective_max {
    return Err(
      PluginCapViolation(
        "plugin " +
        reg.manifest.tool_id +
        " effective_max " +
        reg.effective_max.as_str() +
        " != clamped cap " +
        expected.effective_max.as_str(),
      ),
    )
  }
  Ok(())
}

///|
/// Typed extension slot matching `silverfire-evidence/2`.
#derive(Eq, Debug)
pub(all) enum BackendExtensionValue {
  ExtString(String)
  ExtInt(Int)
  ExtBool(Bool)
  ExtStringArray(Array[String])
}

///|
#derive(Eq, Debug)
pub(all) struct BackendExtensionSlot {
  key : String
  value : BackendExtensionValue
}

///|
#derive(Eq, Debug)
pub(all) struct BackendReadEntry {
  path : String
  sha256 : String
}

///|
#derive(Eq, Debug)
pub(all) struct BackendAttachmentRef {
  name : String
  media_type : String
  sha256 : String
  byte_length : Int
}

///|
#derive(Eq, Debug)
pub(all) struct BackendGoalAxioms {
  goal : String
  axioms : Array[String]
}

///|
#derive(Eq, Debug)
pub(all) struct BackendLimits {
  timeout_s : Int
  memory_mb : Int?
  cpu_cores : Int?
}

///|
#derive(Eq, Debug)
pub(all) struct BackendIssuer {
  id : String
  role : BackendIssuerRole
}

///|
#derive(Eq, Debug)
pub(all) struct BackendProvenance {
  started_at : String
  finished_at : String
  exit_code : Int
  tool : String
  command : Array[String]
  host : String
}

///|
/// `silverfire-evidence/2`-compatible Receipt returned by the uniform Backend interface.
#derive(Eq, Debug)
pub(all) struct BackendReceipt {
  schema : String
  kind : BackendReceiptKind
  result : EvidenceVerdict
  evidence_level : LatticeLevel
  tree : String
  dirty_count : Int
  dirty_paths : Array[String]
  row : String
  method_name : String
  backend : String
  checker_digest : String
  toolchain_digest : String
  limits : BackendLimits
  reads : Array[BackendReadEntry]
  attachments : Array[BackendAttachmentRef]
  per_goal_axioms : Array[BackendGoalAxioms]
  named_assumptions : Array[String]
  issuer : BackendIssuer
  provenance : BackendProvenance
  extensions : Array[BackendExtensionSlot]
  receipt_sha256 : String
}

///|
fn sort_reads_canonical_fb(
  reads : Array[BackendReadEntry],
) -> Array[BackendReadEntry] {
  let out : Array[BackendReadEntry] = []
  for r in reads {
    out.push(r)
  }
  for i = 1; i < out.length(); i = i + 1 {
    let key = out[i]
    let mut j = i - 1
    while j >= 0 &&
      (lex_compare_utf8_fb(out[j].path, key.path) > 0 ||
        (out[j].path == key.path &&
          lex_compare_utf8_fb(out[j].sha256, key.sha256) > 0)) {
      out[j + 1] = out[j]
      j = j - 1
    }
    out[j + 1] = key
  }
  out
}

///|
fn sort_attachments_canonical_fb(
  atts : Array[BackendAttachmentRef],
) -> Array[BackendAttachmentRef] {
  let out : Array[BackendAttachmentRef] = []
  for a in atts {
    out.push(a)
  }
  for i = 1; i < out.length(); i = i + 1 {
    let key = out[i]
    let mut j = i - 1
    while j >= 0 &&
      (lex_compare_utf8_fb(out[j].name, key.name) > 0 ||
        (out[j].name == key.name &&
          lex_compare_utf8_fb(out[j].sha256, key.sha256) > 0)) {
      out[j + 1] = out[j]
      j = j - 1
    }
    out[j + 1] = key
  }
  out
}

///|
fn sort_goal_axioms_canonical_fb(
  goals : Array[BackendGoalAxioms],
) -> Array[BackendGoalAxioms] {
  let out : Array[BackendGoalAxioms] = []
  for g in goals {
    out.push({ goal: g.goal, axioms: sort_strings_utf8_fb(g.axioms, dedup=true) })
  }
  for i = 1; i < out.length(); i = i + 1 {
    let key = out[i]
    let mut j = i - 1
    while j >= 0 && lex_compare_utf8_fb(out[j].goal, key.goal) > 0 {
      out[j + 1] = out[j]
      j = j - 1
    }
    out[j + 1] = key
  }
  out
}

///|
fn sort_extensions_canonical_fb(
  exts : Array[BackendExtensionSlot],
) -> Result[Array[BackendExtensionSlot], BackendError] {
  let out : Array[BackendExtensionSlot] = []
  for e in exts {
    if !e.key.has_prefix("x-") || e.key.length() <= 2 {
      return Err(
        InvalidField(
          field="extensions",
          detail="extension key must start with 'x-' and be non-empty: " + e.key,
        ),
      )
    }
    out.push(e)
  }
  for i = 1; i < out.length(); i = i + 1 {
    let key = out[i]
    let mut j = i - 1
    while j >= 0 && lex_compare_utf8_fb(out[j].key, key.key) > 0 {
      out[j + 1] = out[j]
      j = j - 1
    }
    out[j + 1] = key
  }
  for i = 1; i < out.length(); i = i + 1 {
    if out[i].key == out[i - 1].key {
      return Err(
        InvalidField(
          field="extensions",
          detail="duplicate extension key: " + out[i].key,
        ),
      )
    }
  }
  Ok(out)
}

///|
fn write_backend_ext_val(sb : StringBuilder, val : BackendExtensionValue) -> Unit {
  match val {
    ExtString(s) => {
      sb.write_string("{\"type\":\"string\",\"value\":")
      write_quoted_json_str(sb, s)
      sb.write_char('}')
    }
    ExtInt(n) => {
      sb.write_string("{\"type\":\"int\",\"value\":")
      sb.write_string(n.to_string())
      sb.write_char('}')
    }
    ExtBool(b) => {
      sb.write_string("{\"type\":\"bool\",\"value\":")
      sb.write_string(if b { "true" } else { "false" })
      sb.write_char('}')
    }
    ExtStringArray(arr) => {
      sb.write_string("{\"type\":\"string_array\",\"value\":")
      write_compact_str_array(sb, arr)
      sb.write_char('}')
    }
  }
}

///|
fn serialize_backend_receipt_json(
  schema : String,
  kind : BackendReceiptKind,
  result : EvidenceVerdict,
  evidence_level : LatticeLevel,
  tree : String,
  dirty_count : Int,
  row : String,
  method_name : String,
  backend : String,
  checker_digest : String,
  toolchain_digest : String,
  limits : BackendLimits,
  reads : Array[BackendReadEntry],
  attachments : Array[BackendAttachmentRef],
  per_goal_axioms : Array[BackendGoalAxioms],
  named_assumptions : Array[String],
  issuer : BackendIssuer,
  provenance : BackendProvenance,
  extensions : Array[BackendExtensionSlot],
  receipt_sha256_opt : String?,
) -> String {
  // Exact alphabetical top-level key order matching `silverfire-evidence/2` (`libs/evidence`).
  let sb = StringBuilder()
  sb.write_string("{\"attachments\":[")
  for i = 0; i < attachments.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    let a = attachments[i]
    sb.write_string("{\"byte_length\":")
    sb.write_string(a.byte_length.to_string())
    sb.write_string(",\"media_type\":")
    write_quoted_json_str(sb, a.media_type)
    sb.write_string(",\"name\":")
    write_quoted_json_str(sb, a.name)
    sb.write_string(",\"sha256\":")
    write_quoted_json_str(sb, a.sha256)
    sb.write_char('}')
  }
  sb.write_string("],\"backend\":")
  write_quoted_json_str(sb, backend)
  sb.write_string(",\"checker_digest\":")
  write_quoted_json_str(sb, checker_digest)
  sb.write_string(",\"dirty_count\":")
  sb.write_string(dirty_count.to_string())
  sb.write_string(",\"evidence_level\":")
  write_quoted_json_str(sb, evidence_level.as_str())
  sb.write_string(",\"extensions\":{")
  for i = 0; i < extensions.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    write_quoted_json_str(sb, extensions[i].key)
    sb.write_char(':')
    write_backend_ext_val(sb, extensions[i].value)
  }
  sb.write_string("},\"issuer\":{\"id\":")
  write_quoted_json_str(sb, issuer.id)
  sb.write_string(",\"role\":")
  write_quoted_json_str(sb, issuer.role.as_str())
  sb.write_string("},\"kind\":")
  write_quoted_json_str(sb, kind.as_str())
  sb.write_string(",\"limits\":{")
  let mut lim_comma = false
  match limits.cpu_cores {
    Some(c) => {
      sb.write_string("\"cpu_cores\":")
      sb.write_string(c.to_string())
      lim_comma = true
    }
    None => ()
  }
  match limits.memory_mb {
    Some(m) => {
      if lim_comma {
        sb.write_char(',')
      }
      sb.write_string("\"memory_mb\":")
      sb.write_string(m.to_string())
      lim_comma = true
    }
    None => ()
  }
  if lim_comma {
    sb.write_char(',')
  }
  sb.write_string("\"timeout_s\":")
  sb.write_string(limits.timeout_s.to_string())
  sb.write_string("},\"method\":")
  write_quoted_json_str(sb, method_name)
  sb.write_string(",\"named_assumptions\":")
  write_compact_str_array(sb, named_assumptions)
  sb.write_string(",\"parent_digests\":[],\"per_goal_axioms\":[")
  for i = 0; i < per_goal_axioms.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    let g = per_goal_axioms[i]
    sb.write_string("{\"axioms\":")
    write_compact_str_array(sb, g.axioms)
    sb.write_string(",\"goal\":")
    write_quoted_json_str(sb, g.goal)
    sb.write_char('}')
  }
  sb.write_string("],\"provenance\":{\"command\":")
  write_compact_str_array(sb, provenance.command)
  sb.write_string(",\"exit_code\":")
  sb.write_string(provenance.exit_code.to_string())
  sb.write_string(",\"finished_at\":")
  write_quoted_json_str(sb, provenance.finished_at)
  sb.write_string(",\"host\":")
  write_quoted_json_str(sb, provenance.host)
  sb.write_string(",\"started_at\":")
  write_quoted_json_str(sb, provenance.started_at)
  sb.write_string(",\"tool\":")
  write_quoted_json_str(sb, provenance.tool)
  sb.write_string("},\"reads\":[")
  for i = 0; i < reads.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    sb.write_string("{\"path\":")
    write_quoted_json_str(sb, reads[i].path)
    sb.write_string(",\"sha256\":")
    write_quoted_json_str(sb, reads[i].sha256)
    sb.write_char('}')
  }
  sb.write_char(']')
  match receipt_sha256_opt {
    Some(d) => {
      sb.write_string(",\"receipt_sha256\":")
      write_quoted_json_str(sb, d)
    }
    None => ()
  }
  sb.write_string(",\"result\":")
  write_quoted_json_str(sb, result.as_str())
  sb.write_string(",\"row\":")
  write_quoted_json_str(sb, row)
  sb.write_string(",\"schema\":")
  write_quoted_json_str(sb, schema)
  sb.write_string(",\"toolchain_digest\":")
  write_quoted_json_str(sb, toolchain_digest)
  sb.write_string(",\"tree\":")
  write_quoted_json_str(sb, tree)
  sb.write_char('}')
  sb.to_string()
}

///|
/// Construct a canonical `silverfire-evidence/2` `BackendReceipt` with verified
/// SHA-256 self-digest. Automatically encodes any non-empty `dirty_paths` under
/// extension `"x-q04.dirty_paths"` so wire JSON stays 100% `silverfire-evidence/2` compatible.
pub fn BackendReceipt::create(
  kind~ : BackendReceiptKind,
  result~ : EvidenceVerdict,
  evidence_level~ : LatticeLevel,
  tree~ : String,
  dirty_count~ : Int,
  dirty_paths? : Array[String] = [],
  row~ : String,
  method_name~ : String,
  backend~ : String,
  checker_digest~ : String,
  toolchain_digest~ : String,
  limits~ : BackendLimits,
  reads? : Array[BackendReadEntry] = [],
  attachments? : Array[BackendAttachmentRef] = [],
  per_goal_axioms? : Array[BackendGoalAxioms] = [],
  named_assumptions? : Array[String] = [],
  issuer~ : BackendIssuer,
  provenance~ : BackendProvenance,
  extensions? : Array[BackendExtensionSlot] = [],
) -> Result[BackendReceipt, BackendError] {
  if !is_valid_git_tree_sha(tree) {
    return Err(
      InvalidField(
        field="tree",
        detail="must be a 40- or 64-char lowercase hex git tree SHA: " + tree,
      ),
    )
  }
  if dirty_count < 0 {
    return Err(
      InvalidField(
        field="dirty_count",
        detail="dirty_count must be >= 0",
      ),
    )
  }
  if !is_valid_row_key(row) {
    return Err(
      InvalidField(
        field="row",
        detail="must be a single non-empty obligation row id without delimiters: " +
          row,
      ),
    )
  }
  if is_blank_string(method_name) {
    return Err(InvalidField(field="method", detail="must be non-empty"))
  }
  if is_blank_string(backend) {
    return Err(InvalidField(field="backend", detail="must be non-empty"))
  }
  if !is_valid_sha256_hex(checker_digest) {
    return Err(
      InvalidField(
        field="checker_digest",
        detail="must be 64-char lowercase hex sha256",
      ),
    )
  }
  if !is_valid_sha256_hex(toolchain_digest) {
    return Err(
      InvalidField(
        field="toolchain_digest",
        detail="must be 64-char lowercase hex sha256",
      ),
    )
  }
  if limits.timeout_s <= 0 {
    return Err(InvalidField(field="limits.timeout_s", detail="must be > 0"))
  }
  if is_blank_string(issuer.id) {
    return Err(InvalidField(field="issuer.id", detail="must be non-empty"))
  }
  if is_blank_string(provenance.tool) || is_blank_string(provenance.host) {
    return Err(
      InvalidField(field="provenance", detail="tool and host must be non-empty"),
    )
  }
  let canon_dirty_paths = sort_strings_utf8_fb(dirty_paths, dedup=true)
  let eff_dirty_count = if canon_dirty_paths.length() > dirty_count {
    canon_dirty_paths.length()
  } else {
    dirty_count
  }
  let all_exts : Array[BackendExtensionSlot] = []
  let mut has_dirty_ext = false
  for e in extensions {
    if e.key == "x-q04.dirty_paths" {
      has_dirty_ext = true
    }
    all_exts.push(e)
  }
  if canon_dirty_paths.length() > 0 && !has_dirty_ext {
    all_exts.push({
      key: "x-q04.dirty_paths",
      value: ExtStringArray(canon_dirty_paths),
    })
  }
  let canon_exts = match sort_extensions_canonical_fb(all_exts) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let canon_reads = sort_reads_canonical_fb(reads)
  let canon_atts = sort_attachments_canonical_fb(attachments)
  let canon_axioms = sort_goal_axioms_canonical_fb(per_goal_axioms)
  let canon_assumptions = sort_strings_utf8_fb(named_assumptions, dedup=true)
  let body = serialize_backend_receipt_json(
    SILVERFIRE_EVIDENCE_SCHEMA_V2,
    kind,
    result,
    evidence_level,
    tree,
    eff_dirty_count,
    row,
    method_name,
    backend,
    checker_digest,
    toolchain_digest,
    limits,
    canon_reads,
    canon_atts,
    canon_axioms,
    canon_assumptions,
    issuer,
    provenance,
    canon_exts,
    None,
  )
  let digest = sha256_utf8_hex(body)
  Ok({
    schema: SILVERFIRE_EVIDENCE_SCHEMA_V2,
    kind,
    result,
    evidence_level,
    tree,
    dirty_count: eff_dirty_count,
    dirty_paths: canon_dirty_paths,
    row,
    method_name,
    backend,
    checker_digest,
    toolchain_digest,
    limits,
    reads: canon_reads,
    attachments: canon_atts,
    per_goal_axioms: canon_axioms,
    named_assumptions: canon_assumptions,
    issuer,
    provenance,
    extensions: canon_exts,
    receipt_sha256: digest,
  })
}

///|
pub fn BackendReceipt::to_canonical_body_json(self : BackendReceipt) -> String {
  serialize_backend_receipt_json(
    self.schema,
    self.kind,
    self.result,
    self.evidence_level,
    self.tree,
    self.dirty_count,
    self.row,
    self.method_name,
    self.backend,
    self.checker_digest,
    self.toolchain_digest,
    self.limits,
    self.reads,
    self.attachments,
    self.per_goal_axioms,
    self.named_assumptions,
    self.issuer,
    self.provenance,
    self.extensions,
    None,
  )
}

///|
pub fn BackendReceipt::to_canonical_json(self : BackendReceipt) -> String {
  serialize_backend_receipt_json(
    self.schema,
    self.kind,
    self.result,
    self.evidence_level,
    self.tree,
    self.dirty_count,
    self.row,
    self.method_name,
    self.backend,
    self.checker_digest,
    self.toolchain_digest,
    self.limits,
    self.reads,
    self.attachments,
    self.per_goal_axioms,
    self.named_assumptions,
    self.issuer,
    self.provenance,
    self.extensions,
    Some(self.receipt_sha256),
  )
}

///|
pub fn BackendReceipt::verify_self_digest(
  self : BackendReceipt,
) -> Result[Unit, BackendError] {
  if self.schema != SILVERFIRE_EVIDENCE_SCHEMA_V2 {
    return Err(InvalidSchema(self.schema))
  }
  let expected = sha256_utf8_hex(self.to_canonical_body_json())
  if expected != self.receipt_sha256 {
    return Err(DigestMismatch(expected~, actual=self.receipt_sha256))
  }
  Ok(())
}

///|
/// Parse a strict `silverfire-evidence/2` JSON envelope returned by a Backend plugin.
/// Fail-closed: rejects bespoke verdict objects, aggregated multi-row payloads
/// (e.g. `"rows"` / `"verdicts"`), `"NEEDS-RUN"` result words, missing keys, or
/// tampered `receipt_sha256` digests (`Q04-01`, `Q04-05`).
pub fn parse_backend_receipt_json(
  raw_json : String,
) -> Result[BackendReceipt, BackendError] {
  let root = match parse_json_strict(raw_json) {
    Ok(v) => v
    Err(e) => return Err(InvalidJson(e))
  }
  let obj = match root {
    JObj(m) => m
    _ => return Err(NonConformingResponse("receipt root must be a JSON object"))
  }
  // Reject bespoke or multi-row aggregate shapes immediately (Q04-01 negative control)
  if obj.contains("rows") || obj.contains("verdicts") || obj.contains("verdict") ||
    obj.contains("aggregate_status") {
    return Err(
      NonConformingResponse(
        "bespoke verdict object or multi-row aggregation is forbidden; must return one silverfire-evidence/2 Receipt per row",
      ),
    )
  }
  let schema = match obj_get_str(obj, "schema") {
    Ok(s) => s
    Err(_) => return Err(InvalidSchema("missing schema field"))
  }
  if schema != SILVERFIRE_EVIDENCE_SCHEMA_V2 {
    return Err(InvalidSchema(schema))
  }
  let kind_str = match obj_get_str(obj, "kind") {
    Ok(s) => s
    Err(e) => return Err(InvalidField(field="kind", detail=e))
  }
  let kind = match parse_backend_receipt_kind(kind_str) {
    Ok(k) => k
    Err(e) => return Err(e)
  }
  let result_str = match obj_get_str(obj, "result") {
    Ok(s) => s
    Err(e) => return Err(InvalidField(field="result", detail=e))
  }
  let result = match parse_evidence_verdict_strict(result_str) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let level_str = match obj_get_str(obj, "evidence_level") {
    Ok(s) => s
    Err(e) => return Err(InvalidField(field="evidence_level", detail=e))
  }
  let evidence_level = match parse_lattice_level(level_str) {
    Ok(l) => l
    Err(e) => return Err(e)
  }
  let tree = match obj_get_str(obj, "tree") {
    Ok(s) => s
    Err(e) => return Err(InvalidField(field="tree", detail=e))
  }
  let dirty_count = match obj_get_int(obj, "dirty_count") {
    Ok(n) => n
    Err(e) => return Err(InvalidField(field="dirty_count", detail=e))
  }
  let row = match obj_get_str(obj, "row") {
    Ok(s) => s
    Err(e) => return Err(InvalidField(field="row", detail=e))
  }
  let method_name = match obj_get_str(obj, "method") {
    Ok(s) => s
    Err(e) => return Err(InvalidField(field="method", detail=e))
  }
  let backend = match obj_get_str(obj, "backend") {
    Ok(s) => s
    Err(e) => return Err(InvalidField(field="backend", detail=e))
  }
  let checker_digest = match obj_get_str(obj, "checker_digest") {
    Ok(s) => s
    Err(e) => return Err(InvalidField(field="checker_digest", detail=e))
  }
  let toolchain_digest = match obj_get_str(obj, "toolchain_digest") {
    Ok(s) => s
    Err(e) => return Err(InvalidField(field="toolchain_digest", detail=e))
  }
  let claimed_sha = match obj_get_str(obj, "receipt_sha256") {
    Ok(s) => s
    Err(e) => return Err(InvalidField(field="receipt_sha256", detail=e))
  }
  let issuer_obj = match obj_get_obj(obj, "issuer") {
    Ok(m) => m
    Err(e) => return Err(InvalidField(field="issuer", detail=e))
  }
  let issuer_id = match obj_get_str(issuer_obj, "id") {
    Ok(s) => s
    Err(e) => return Err(InvalidField(field="issuer.id", detail=e))
  }
  let issuer_role_str = match obj_get_str(issuer_obj, "role") {
    Ok(s) => s
    Err(e) => return Err(InvalidField(field="issuer.role", detail=e))
  }
  let issuer_role = match parse_backend_issuer_role(issuer_role_str) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  let limits_obj = match obj_get_obj(obj, "limits") {
    Ok(m) => m
    Err(e) => return Err(InvalidField(field="limits", detail=e))
  }
  let timeout_s = match obj_get_int(limits_obj, "timeout_s") {
    Ok(n) => n
    Err(e) => return Err(InvalidField(field="limits.timeout_s", detail=e))
  }
  let memory_mb : Int? = match limits_obj.get("memory_mb") {
    Some(JInt(n)) => Some(n)
    None => None
    _ =>
      return Err(
        InvalidField(field="limits.memory_mb", detail="must be integer"),
      )
  }
  let cpu_cores : Int? = match limits_obj.get("cpu_cores") {
    Some(JInt(n)) => Some(n)
    None => None
    _ =>
      return Err(
        InvalidField(field="limits.cpu_cores", detail="must be integer"),
      )
  }
  let prov_obj = match obj_get_obj(obj, "provenance") {
    Ok(m) => m
    Err(e) => return Err(InvalidField(field="provenance", detail=e))
  }
  let prov_cmd = match parse_string_array(prov_obj, "command") {
    Ok(a) => a
    Err(e) => return Err(InvalidField(field="provenance.command", detail=e))
  }
  let prov_exit = match obj_get_int(prov_obj, "exit_code") {
    Ok(n) => n
    Err(e) => return Err(InvalidField(field="provenance.exit_code", detail=e))
  }
  let prov_started = match obj_get_str(prov_obj, "started_at") {
    Ok(s) => s
    Err(e) => return Err(InvalidField(field="provenance.started_at", detail=e))
  }
  let prov_finished = match obj_get_str(prov_obj, "finished_at") {
    Ok(s) => s
    Err(e) => return Err(InvalidField(field="provenance.finished_at", detail=e))
  }
  let prov_tool = match obj_get_str(prov_obj, "tool") {
    Ok(s) => s
    Err(e) => return Err(InvalidField(field="provenance.tool", detail=e))
  }
  let prov_host = match obj_get_str(prov_obj, "host") {
    Ok(s) => s
    Err(e) => return Err(InvalidField(field="provenance.host", detail=e))
  }
  let reads_arr = match obj_get_arr(obj, "reads") {
    Ok(a) => a
    Err(e) => return Err(InvalidField(field="reads", detail=e))
  }
  let reads : Array[BackendReadEntry] = []
  for item in reads_arr {
    match item {
      JObj(rm) => {
        let p = match obj_get_str(rm, "path") {
          Ok(s) => s
          Err(e) => return Err(InvalidField(field="reads.path", detail=e))
        }
        let h = match obj_get_str(rm, "sha256") {
          Ok(s) => s
          Err(e) => return Err(InvalidField(field="reads.sha256", detail=e))
        }
        reads.push({ path: p, sha256: h })
      }
      _ => return Err(InvalidField(field="reads", detail="entry must be object"))
    }
  }
  let atts_arr = match obj_get_arr(obj, "attachments") {
    Ok(a) => a
    Err(e) => return Err(InvalidField(field="attachments", detail=e))
  }
  let attachments : Array[BackendAttachmentRef] = []
  for item in atts_arr {
    match item {
      JObj(am) => {
        let n = match obj_get_str(am, "name") {
          Ok(s) => s
          Err(e) => return Err(InvalidField(field="attachments.name", detail=e))
        }
        let mt = match obj_get_str(am, "media_type") {
          Ok(s) => s
          Err(e) =>
            return Err(InvalidField(field="attachments.media_type", detail=e))
        }
        let h = match obj_get_str(am, "sha256") {
          Ok(s) => s
          Err(e) =>
            return Err(InvalidField(field="attachments.sha256", detail=e))
        }
        let bl = match obj_get_int(am, "byte_length") {
          Ok(v) => v
          Err(e) =>
            return Err(InvalidField(field="attachments.byte_length", detail=e))
        }
        attachments.push({ name: n, media_type: mt, sha256: h, byte_length: bl })
      }
      _ =>
        return Err(
          InvalidField(field="attachments", detail="entry must be object"),
        )
    }
  }
  let axioms_arr = match obj_get_arr(obj, "per_goal_axioms") {
    Ok(a) => a
    Err(e) => return Err(InvalidField(field="per_goal_axioms", detail=e))
  }
  let per_goal_axioms : Array[BackendGoalAxioms] = []
  for item in axioms_arr {
    match item {
      JObj(gm) => {
        let g = match obj_get_str(gm, "goal") {
          Ok(s) => s
          Err(e) =>
            return Err(InvalidField(field="per_goal_axioms.goal", detail=e))
        }
        let ax = match parse_string_array(gm, "axioms") {
          Ok(a) => a
          Err(e) =>
            return Err(InvalidField(field="per_goal_axioms.axioms", detail=e))
        }
        per_goal_axioms.push({ goal: g, axioms: ax })
      }
      _ =>
        return Err(
          InvalidField(field="per_goal_axioms", detail="entry must be object"),
        )
    }
  }
  let named_assumptions = match parse_string_array(obj, "named_assumptions") {
    Ok(a) => a
    Err(e) => return Err(InvalidField(field="named_assumptions", detail=e))
  }
  let exts_obj = match obj_get_obj(obj, "extensions") {
    Ok(m) => m
    Err(e) => return Err(InvalidField(field="extensions", detail=e))
  }
  let extensions : Array[BackendExtensionSlot] = []
  let dirty_paths : Array[String] = []
  for k, v in exts_obj {
    match v {
      JObj(vm) => {
        let typ = match obj_get_str(vm, "type") {
          Ok(s) => s
          Err(e) =>
            return Err(InvalidField(field="extensions." + k + ".type", detail=e))
        }
        let ev : BackendExtensionValue = match typ {
          "string" =>
            match obj_get_str(vm, "value") {
              Ok(s) => ExtString(s)
              Err(e) => return Err(InvalidField(field="extensions." + k, detail=e))
            }
          "int" =>
            match obj_get_int(vm, "value") {
              Ok(n) => ExtInt(n)
              Err(e) => return Err(InvalidField(field="extensions." + k, detail=e))
            }
          "bool" =>
            match obj_get_bool(vm, "value") {
              Ok(b) => ExtBool(b)
              Err(e) => return Err(InvalidField(field="extensions." + k, detail=e))
            }
          "string_array" =>
            match parse_string_array(vm, "value") {
              Ok(arr) => {
                if k == "x-q04.dirty_paths" {
                  for p in arr {
                    dirty_paths.push(p)
                  }
                }
                ExtStringArray(arr)
              }
              Err(e) => return Err(InvalidField(field="extensions." + k, detail=e))
            }
          _ =>
            return Err(
              InvalidField(
                field="extensions." + k,
                detail="unknown typed extension value kind: " + typ,
              ),
            )
        }
        extensions.push({ key: k, value: ev })
      }
      _ =>
        return Err(
          InvalidField(
            field="extensions." + k,
            detail="extension value must be typed object",
          ),
        )
    }
  }
  let rec = match
    BackendReceipt::create(
      kind~,
      result~,
      evidence_level~,
      tree~,
      dirty_count~,
      dirty_paths~,
      row~,
      method_name~,
      backend~,
      checker_digest~,
      toolchain_digest~,
      limits={ timeout_s, memory_mb, cpu_cores },
      reads~,
      attachments~,
      per_goal_axioms~,
      named_assumptions~,
      issuer={ id: issuer_id, role: issuer_role },
      provenance={
        started_at: prov_started,
        finished_at: prov_finished,
        exit_code: prov_exit,
        tool: prov_tool,
        command: prov_cmd,
        host: prov_host,
      },
      extensions~,
    ) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  if rec.receipt_sha256 != claimed_sha {
    return Err(DigestMismatch(expected=rec.receipt_sha256, actual=claimed_sha))
  }
  Ok(rec)
}

///|
/// Uniform per-row Backend invocation request (`Q04-01`).
#derive(Eq, Debug)
pub(all) struct BackendRequest {
  row : String
  backend_tool_id : String
  tree : String
  dirty_count : Int
  dirty_paths : Array[String]
  method_name : String
  mode : BackendMode
  checker_digest : String
  toolchain_digest : String
  target_path : String
  limits : BackendLimits
  reads : Array[BackendReadEntry]
}

///|
/// Validated outcome of one uniform Backend invocation (`Q04-01`).
#derive(Eq, Debug)
pub(all) struct BackendInvocationResult {
  row : String
  backend_tool_id : String
  tree : String
  receipt : BackendReceipt
  effective_cap : LatticeLevel
}

///|
/// Uniform Backend plugin trait (`Q04-01`).
/// Every formal or empirical plugin implements `manifest` and `invoke`,
/// returning one `silverfire-evidence/2` `evidence` `BackendReceipt` per row,
/// Backend, and tree.
pub(open) trait Backend {
  manifest(Self) -> BackendPluginManifest
  invoke(Self, BackendRequest) -> Result[BackendReceipt, BackendError]
}

///|
/// Lookup a boolean extension value across canonical Q04/Q02 prefixes (`W2-01`).
fn fb_ext_bool(
  exts : Array[BackendExtensionSlot],
  key_a : String,
  key_b : String,
) -> Bool? {
  for e in exts {
    if e.key == key_a || e.key == key_b {
      match e.value {
        ExtBool(b) => return Some(b)
        _ => return None
      }
    }
  }
  None
}

///|
/// Lookup an integer extension value across canonical Q04/Q02 prefixes (`W2-01`).
fn fb_ext_int(
  exts : Array[BackendExtensionSlot],
  key_a : String,
  key_b : String,
) -> Int? {
  for e in exts {
    if e.key == key_a || e.key == key_b {
      match e.value {
        ExtInt(n) => return Some(n)
        _ => return None
      }
    }
  }
  None
}

///|
/// Lookup a string extension value across canonical Q04/Q02 prefixes (`W2-01`).
fn fb_ext_str(
  exts : Array[BackendExtensionSlot],
  key_a : String,
  key_b : String,
) -> String? {
  for e in exts {
    if e.key == key_a || e.key == key_b {
      match e.value {
        ExtString(s) => return Some(s)
        _ => return None
      }
    }
  }
  None
}

///|
/// Extract recorded execution mode code from receipt extensions (`W2-01`).
/// Fail-closed: absent or unknown recorded mode returns `0` (NEVER inferred from
/// plugin registration capabilities).
pub fn extract_recorded_mode_code(exts : Array[BackendExtensionSlot]) -> Int {
  match fb_ext_str(exts, "x-q04.recorded_mode", "x-q02.recorded_mode") {
    Some(s) =>
      match parse_backend_mode(s) {
        Ok(m) => m.mode_code()
        Err(_) => 0
      }
    None => 0
  }
}

///|
/// Total per-solver exhaustive predicate aligned 1-to-1 with Q02 (`q02_engine.mbt:818-842`).
/// Fails closed (`false`) if ANY required exhaustive proof field is absent or false.
pub fn eval_backend_exhaustive_predicate(
  family : BackendFamily,
  exts : Array[BackendExtensionSlot],
) -> Bool {
  match family {
    FamilyCbmc =>
      fb_ext_bool(
        exts, "x-q02.unwinding_assertions_enabled", "x-q04.unwinding_assertions_enabled",
      ) ==
      Some(true) &&
      fb_ext_bool(
        exts, "x-q02.unwinding_assertions_passed", "x-q04.unwinding_assertions_passed",
      ) ==
      Some(true)
    FamilyBinsecRel =>
      fb_ext_int(exts, "x-q02.depth_cut_paths", "x-q04.depth_cut_paths") ==
      Some(0) &&
      fb_ext_int(exts, "x-q02.time_cut_paths", "x-q04.time_cut_paths") ==
      Some(0) &&
      fb_ext_int(
        exts, "x-q02.path_budget_cut_paths", "x-q04.path_budget_cut_paths",
      ) ==
      Some(0)
    FamilyLlvmCtSmt | FamilyBitwuzla =>
      fb_ext_bool(exts, "x-q02.all_queries_unsat", "x-q04.all_queries_unsat") ==
      Some(true) &&
      fb_ext_bool(exts, "x-q02.loop_bound_used", "x-q04.loop_bound_used") ==
      Some(false)
    FamilyCryptoline =>
      fb_ext_bool(
        exts, "x-q02.algebraic_goals_proved", "x-q04.algebraic_goals_proved",
      ) ==
      Some(true) &&
      fb_ext_bool(exts, "x-q02.range_goals_proved", "x-q04.range_goals_proved") ==
      Some(true) &&
      fb_ext_bool(
        exts, "x-q02.bounded_option_used", "x-q04.bounded_option_used",
      ) ==
      Some(false)
    FamilySaw =>
      fb_ext_bool(exts, "x-q02.all_goals_proved", "x-q04.all_goals_proved") ==
      Some(true) &&
      fb_ext_bool(
        exts, "x-q02.bounded_unrolling_used", "x-q04.bounded_unrolling_used",
      ) ==
      Some(false)
    _ => false
  }
}

///|
fn fb_is_standard_lean_axiom(ax : String) -> Bool {
  ax == "propext" || ax == "Classical.choice" || ax == "Quot.sound"
}

///|
fn fb_is_scoped_bv_decide_axiom(ax : String, goal : String) -> Bool {
  if is_blank_string(goal) {
    return false
  }
  let prefix = goal + "._native.bv_decide.ax_"
  if !ax.has_prefix(prefix) {
    return false
  }
  let suffix = ax[prefix.length():].to_owned()
  if suffix == "" {
    return false
  }
  for ch in suffix {
    let ok = (ch >= '0' && ch <= '9') ||
      (ch >= 'a' && ch <= 'z') ||
      (ch >= 'A' && ch <= 'Z') ||
      ch == '_'
    if !ok {
      return false
    }
  }
  true
}

///|
/// True iff the receipt records at least one non-blank audited goal (`W2-01`).
pub fn has_nonempty_audited_goals(receipt : BackendReceipt) -> Bool {
  if receipt.per_goal_axioms.length() == 0 {
    return false
  }
  for ga in receipt.per_goal_axioms {
    if is_blank_string(ga.goal) {
      return false
    }
  }
  true
}

///|
/// Evaluate strict Lean / Veil axiom audit from actual receipt fields (`W2-01`, `Q02-29`).
/// Never hardcoded `true`: requires explicit `x-q04.strict_axiom_audit`/`x-q02.strict_axiom_audit`
/// == `true`, non-empty audited goals, zero named assumptions, and standard Lean axioms ONLY.
pub fn eval_strict_lean_axiom_audit(receipt : BackendReceipt) -> Bool {
  let flag_ok = fb_ext_bool(
      receipt.extensions, "x-q04.strict_axiom_audit", "x-q02.strict_axiom_audit",
    ) ==
    Some(true)
  if !flag_ok || !has_nonempty_audited_goals(receipt) {
    return false
  }
  if receipt.named_assumptions.length() > 0 {
    return false
  }
  for ga in receipt.per_goal_axioms {
    for raw_ax in ga.axioms {
      let ax = raw_ax.trim().to_owned()
      if ax == "" {
        continue
      }
      if ax == "sorryAx" ||
        ax == "Lean.ofReduceBool" ||
        ax == "Lean.trustCompiler" ||
        ax.contains("_native.") ||
        ax.contains("._native") ||
        !fb_is_standard_lean_axiom(ax) {
        return false
      }
    }
  }
  true
}

///|
/// Evaluate `lean_bv_decide` lane axiom audit from actual receipt fields (`W2-01`, `Q02-31`..`Q02-35`).
/// Rejects `L3` claims, missing/empty goals, empty axiom lists, `sorryAx`, `native_decide`,
/// `Lean.ofReduceBool`, `Lean.trustCompiler`, and any axiom outside standard + scoped bv_decide.
pub fn eval_lean_bv_decide_axiom_audit(receipt : BackendReceipt) -> Bool {
  if fb_ext_bool(receipt.extensions, "x-q04.bv_axiom_audit", "x-q02.bv_axiom_audit") ==
    Some(false) {
    return false
  }
  if !has_nonempty_audited_goals(receipt) {
    return false
  }
  for ga in receipt.per_goal_axioms {
    let mut count = 0
    for raw_ax in ga.axioms {
      let ax = raw_ax.trim().to_owned()
      if ax == "" {
        continue
      }
      count = count + 1
      if ax == "sorryAx" ||
        ax.contains("_native.native_decide") ||
        ax.contains("native_decide") ||
        ax == "Lean.ofReduceBool" ||
        ax == "Lean.trustCompiler" {
        return false
      }
      if !fb_is_standard_lean_axiom(ax) &&
        !fb_is_scoped_bv_decide_axiom(ax, ga.goal) {
        return false
      }
    }
    if count == 0 {
      return false
    }
  }
  true
}

///|
/// Recompute the effective per-run evidence cap from ALL runtime inputs (`W2-01` /
/// `Q04-02` / `Q04-03` / `Q02-29` / `Q02-37`..`Q02-39`) via the dual-prelude proved
/// kernel `@proofs.effective_run_cap_rank`:
/// 1. planned request mode
/// 2. recorded receipt mode + actual exhaustive proof fields (never inferred from capability bit)
/// 3. actual backend cap predicate
/// 4. actual audited goals & strict/bv axiom-audit evaluation
/// 5. plugin manifest `declared_max` AND core table ceiling (strict minimum of all)
pub fn compute_effective_run_cap(
  reg : RegisteredBackendPlugin,
  plan_mode : BackendMode,
  receipt : BackendReceipt,
) -> LatticeLevel {
  let fam_code = reg.manifest.backend_family.family_code()
  let plan_code = plan_mode.mode_code()
  let rec_code = extract_recorded_mode_code(receipt.extensions)
  let has_exh_fields = eval_backend_exhaustive_predicate(
    reg.manifest.backend_family,
    receipt.extensions,
  )
  let audited_goals_nonempty = has_nonempty_audited_goals(receipt)
  let strict_audit_passed = eval_strict_lean_axiom_audit(receipt)
  let bv_audit_passed = eval_lean_bv_decide_axiom_audit(receipt)
  let run_rank = @proofs.effective_run_cap_rank(
    fam_code,
    plan_code,
    rec_code,
    has_exh_fields,
    strict_audit_passed,
    audited_goals_nonempty,
    bv_audit_passed,
    reg.declared_max.to_rank(),
    reg.core_cap.to_rank(),
  )
  let final_rank = @proofs.clamp_plugin_max_rank(
    run_rank,
    reg.effective_max.to_rank(),
  )
  LatticeLevel::from_rank(final_rank)
}

///|
/// Validate a `BackendReceipt` returned from a `Backend` invocation against the
/// originating `BackendRequest` and clamped plugin registration (`Q04-01`, `Q04-03`, `Q04-07`).
pub fn validate_backend_receipt_for_request(
  req : BackendRequest,
  reg : RegisteredBackendPlugin,
  receipt : BackendReceipt,
) -> Result[BackendInvocationResult, BackendError] {
  // 1. Verify schema and canonical self-digest (Q04-01)
  match receipt.verify_self_digest() {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  // 2. Enforce Backend prohibition on gate/run-open receipts via proved kernel (Q04-07)
  if !@proofs.backend_receipt_kind_allowed(
      receipt.kind.code(),
      receipt.issuer.role.code(),
    ) {
    return Err(
      ForbiddenReceiptKind(
        kind=receipt.kind.as_str(),
        issuer_role=receipt.issuer.role.as_str(),
      ),
    )
  }
  // 3. Enforce single-row, exact tool_id, tree, and ALL request inputs (Q04-01, W2-02)
  if req.backend_tool_id != reg.manifest.tool_id {
    return Err(
      RequestReceiptMismatch(
        field="backend_tool_id",
        expected=reg.manifest.tool_id,
        actual=req.backend_tool_id,
      ),
    )
  }
  if !is_valid_row_key(receipt.row) || receipt.row != req.row {
    return Err(
      RequestReceiptMismatch(field="row", expected=req.row, actual=receipt.row),
    )
  }
  if !is_valid_git_tree_sha(req.tree) || receipt.tree != req.tree {
    return Err(
      RequestReceiptMismatch(
        field="tree",
        expected=req.tree,
        actual=receipt.tree,
      ),
    )
  }
  // Exact tool_id match ONLY — NEVER allow family-name alias matching (W2-02)
  if receipt.backend != reg.manifest.tool_id {
    return Err(
      RequestReceiptMismatch(
        field="backend",
        expected=reg.manifest.tool_id,
        actual=receipt.backend,
      ),
    )
  }
  if receipt.method_name != req.method_name {
    return Err(
      RequestReceiptMismatch(
        field="method",
        expected=req.method_name,
        actual=receipt.method_name,
      ),
    )
  }
  if receipt.checker_digest != req.checker_digest {
    return Err(
      RequestReceiptMismatch(
        field="checker_digest",
        expected=req.checker_digest,
        actual=receipt.checker_digest,
      ),
    )
  }
  if receipt.toolchain_digest != req.toolchain_digest {
    return Err(
      RequestReceiptMismatch(
        field="toolchain_digest",
        expected=req.toolchain_digest,
        actual=receipt.toolchain_digest,
      ),
    )
  }
  let canon_req_reads = sort_reads_canonical_fb(req.reads)
  let canon_rec_reads = sort_reads_canonical_fb(receipt.reads)
  if canon_req_reads != canon_rec_reads {
    return Err(
      RequestReceiptMismatch(
        field="reads",
        expected=canon_req_reads.length().to_string() + " reads",
        actual=canon_rec_reads.length().to_string() + " reads",
      ),
    )
  }
  // Reject malformed negative dirty_count and dirty-state mismatch (W2-02, Q04-08)
  if req.dirty_count < 0 || receipt.dirty_count < 0 {
    return Err(
      InvalidField(field="dirty_count", detail="dirty_count must be >= 0"),
    )
  }
  let canon_req_dirty = sort_strings_utf8_fb(req.dirty_paths, dedup=true)
  let canon_rec_dirty = sort_strings_utf8_fb(receipt.dirty_paths, dedup=true)
  let eff_req_dirty = if canon_req_dirty.length() > req.dirty_count {
    canon_req_dirty.length()
  } else {
    req.dirty_count
  }
  let eff_rec_dirty = if canon_rec_dirty.length() > receipt.dirty_count {
    canon_rec_dirty.length()
  } else {
    receipt.dirty_count
  }
  if eff_req_dirty != eff_rec_dirty ||
    receipt.dirty_count != eff_rec_dirty ||
    canon_req_dirty != canon_rec_dirty {
    return Err(
      RequestReceiptMismatch(
        field="dirty_state",
        expected="dirty_count=" +
          eff_req_dirty.to_string() +
          ",paths=" +
          canon_req_dirty.length().to_string(),
        actual="dirty_count=" +
          receipt.dirty_count.to_string() +
          ",paths=" +
          canon_rec_dirty.length().to_string(),
      ),
    )
  }
  // 4. Recompute per-run effective evidence cap via proved kernel (W2-01 / Q04-02 / Q04-03)
  let run_cap = compute_effective_run_cap(reg, req.mode, receipt)
  if !@proofs.receipt_level_within_cap(
      receipt.evidence_level.to_rank(),
      run_cap.to_rank(),
    ) {
    return Err(
      EvidenceLevelExceedsCap(
        claimed=receipt.evidence_level,
        effective_cap=run_cap,
      ),
    )
  }
  Ok({
    row: req.row,
    backend_tool_id: reg.manifest.tool_id,
    tree: req.tree,
    receipt,
    effective_cap: run_cap,
  })
}

///|
/// Validate raw JSON returned by an external or out-of-process Backend plugin
/// against the uniform `Backend` contract (`Q04-01`, `Q04-03`, `Q04-05`, `Q04-07`).
pub fn validate_raw_backend_response_json(
  req : BackendRequest,
  reg : RegisteredBackendPlugin,
  raw_json : String,
) -> Result[BackendInvocationResult, BackendError] {
  let receipt = match parse_backend_receipt_json(raw_json) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  validate_backend_receipt_for_request(req, reg, receipt)
}

///|
/// Core Silverfire Backend plugin registry and uniform dispatcher (`Q04-01`..`Q04-03`, `Q04-07`).
pub struct BackendRegistry {
  priv registrations : Map[String, RegisteredBackendPlugin]
  priv plugins : Map[String, &Backend]
}

///|
pub fn BackendRegistry::new() -> BackendRegistry {
  { registrations: Map([]), plugins: Map([]) }
}

///|
/// Register a `Backend` plugin implementation. Validates its manifest (`Q04-02`)
/// and unconditionally clamps `max_evidence_level` to its Q02 Backend cap (`Q04-03`).
pub fn BackendRegistry::register(
  self : BackendRegistry,
  plugin : &Backend,
) -> Result[RegisteredBackendPlugin, BackendError] {
  let manifest = plugin.manifest()
  let reg = match validate_and_clamp_plugin_manifest(manifest) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  if self.registrations.contains(reg.manifest.tool_id) {
    return Err(DuplicatePlugin(reg.manifest.tool_id))
  }
  self.registrations[reg.manifest.tool_id] = reg
  self.plugins[reg.manifest.tool_id] = plugin
  Ok(reg)
}

///|
/// Register a validated & clamped manifest without an in-process plugin handler
/// (for auditing pre-produced receipts or declaring expected plugins).
pub fn BackendRegistry::register_manifest_only(
  self : BackendRegistry,
  manifest : BackendPluginManifest,
) -> Result[RegisteredBackendPlugin, BackendError] {
  let reg = match validate_and_clamp_plugin_manifest(manifest) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  if self.registrations.contains(reg.manifest.tool_id) {
    return Err(DuplicatePlugin(reg.manifest.tool_id))
  }
  self.registrations[reg.manifest.tool_id] = reg
  Ok(reg)
}

///|
pub fn BackendRegistry::get_registration(
  self : BackendRegistry,
  tool_id : String,
) -> RegisteredBackendPlugin? {
  self.registrations.get(tool_id)
}

///|
pub fn BackendRegistry::has_plugin(
  self : BackendRegistry,
  tool_id : String,
) -> Bool {
  self.plugins.contains(tool_id)
}

///|
pub fn BackendRegistry::registered_tool_ids(
  self : BackendRegistry,
) -> Array[String] {
  let ids : Array[String] = []
  for k, _ in self.registrations {
    ids.push(k)
  }
  sort_strings_utf8_fb(ids)
}

///|
/// Invoke a registered Backend plugin through the single uniform interface (`Q04-01`),
/// enforcing schema, single-row keying, evidence-only kind (`Q04-07`), and clamped cap (`Q04-03`).
pub fn BackendRegistry::invoke(
  self : BackendRegistry,
  req : BackendRequest,
) -> Result[BackendInvocationResult, BackendError] {
  if !is_valid_row_key(req.row) {
    return Err(
      InvalidField(
        field="row",
        detail="request row must be a single non-empty key: " + req.row,
      ),
    )
  }
  if !is_valid_git_tree_sha(req.tree) {
    return Err(
      InvalidField(
        field="tree",
        detail="request tree must be a valid git tree SHA: " + req.tree,
      ),
    )
  }
  let reg = match self.registrations.get(req.backend_tool_id) {
    Some(r) => r
    None => return Err(PluginNotRegistered(req.backend_tool_id))
  }
  let plugin = match self.plugins.get(req.backend_tool_id) {
    Some(p) => p
    None => return Err(PluginNotRegistered(req.backend_tool_id))
  }
  let receipt = match plugin.invoke(req) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  validate_backend_receipt_for_request(req, reg, receipt)
}
