///|
/// Silverfire v1.0.0 Q01 Receipt Envelope (`silverfire-evidence/2`) core types,
/// closed 10-word `EvidenceVerdict` synced with `hoskinson/agentic_protocol_vocab`,
/// closed 3-word `ReceiptKind`, issuer roles, trust metadata, and typed extensions.
///
/// Core invariants delegate directly to the dual-prelude `moon prove` kernel in
/// `hoskinson/agentic_evidence/proofs` (`@proofs`).

///|
pub const SCHEMA_EVIDENCE_V2 : String = "silverfire-evidence/2"

///|
pub const SCHEMA_AUDIT_APPROVAL_V1 : String = "silverfire-audit-approval/1"

///|
/// Typed errors raised by `silverfire-evidence/2` receipt creation, parsing,
/// attachment verification, gate ingestion, replay issuance, chain validation,
/// and read-set cache invalidation.
#derive(Eq, Debug)
pub(all) enum ReceiptError {
  InvalidReceiptSchema(String)
  InvalidReceiptKind(String)
  InvalidVerdictWord(String)
  InvalidEvidenceLevel(String)
  InvalidIssuerRole(String)
  MissingRequiredField(String)
  InvalidFieldValue(field~ : String, detail~ : String)
  ForbiddenAllowAssumptionsFlag
  MalformedReferenceSubject(String)
  UntypedExtensionSlot(key~ : String, detail~ : String)
  DuplicateExtensionKey(String)
  InvalidJson(String)
  UnauthorizedIssuer(issuer_id~ : String, role~ : String, kind~ : String)
  EnvelopeDigestMismatch(expected~ : String, actual~ : String)
  ReceiptSelfDigestMismatch(expected~ : String, actual~ : String)
  AttachmentMissing(String)
  AttachmentDigestMismatch(
    name~ : String,
    expected~ : String,
    actual~ : String
  )
  AttachmentLengthMismatch(name~ : String, expected~ : Int, actual~ : Int)
  ReadUnavailable(String)
  ReadDigestMismatch(path~ : String, expected~ : String, actual~ : String)
  UnverifiedProseRejected(String)
  UndeclaredAxiom(goal~ : String, axiom~ : String)
  UndeclaredAssumption(goal~ : String, assumption~ : String)
  EvidenceNotAllowedAsGateVerdict(String)
  RunOpenNotAllowedAsGateVerdict(String)
  ReplayMismatch(field~ : String, expected~ : String, actual~ : String)
  InvalidAuditDecision(String)
  AuditApprovalRejected(String)
  AuditApprovalMismatch(field~ : String, expected~ : String, actual~ : String)
  GateIssuanceRejected(String)
  InvalidParentChain(String)
  CacheNonServableVerdict(String)
  CacheUnhashedRead(String)
  CacheIncompleteReadSet(String)
  CacheReadChanged(path~ : String, expected~ : String, actual~ : String)
  VerdictUpgradeForbidden(from~ : EvidenceVerdict, to~ : EvidenceVerdict)
}

///|
/// Closed exact 10-word evidence verdict vocabulary (Q01-10),
/// aliased to `EvidenceStatus` for 100% backward compatibility with `libs/validate`
/// and `libs/cache` while synced wire-for-wire with
/// `hoskinson/agentic_protocol_vocab::EvidenceVerdict`.
/// `NEEDS-RUN` is a coordinator status for an absent Receipt, never a Receipt result word.
pub type EvidenceVerdict = EvidenceStatus

///|
pub fn EvidenceStatus::to_wire_string(self : EvidenceVerdict) -> String {
  self.as_str()
}

///|
pub fn EvidenceStatus::code(self : EvidenceVerdict) -> Int {
  match self {
    Proved => 0
    Passed => 1
    Failed => 2
    Disproved => 3
    Counterexample => 4
    Timeout => 5
    Unknown => 6
    Unsupported => 7
    Cancelled => 8
    ToolError => 9
  }
}

///|
/// Parse strictly from the closed 10-word vocabulary; rejects `NEEDS-RUN`, `skipped`, `ok`, etc.
pub fn parse_evidence_verdict_v2(
  s : String,
) -> Result[EvidenceVerdict, ReceiptError] {
  match EvidenceStatus::parse(s) {
    Ok(v) => Ok(v)
    Err(_) => Err(InvalidVerdictWord(s))
  }
}

///|
pub fn parse_evidence_verdict(s : String) -> EvidenceVerdict? {
  match EvidenceStatus::parse(s) {
    Ok(v) => Some(v)
    Err(_) => None
  }
}

///|
pub fn all_evidence_verdicts() -> Array[EvidenceVerdict] {
  all_statuses()
}

///|
/// True iff this verdict is passing (`Proved` or `Passed`), backed by `@proofs`.
/// `timeout`, `unknown`, `unsupported`, `cancelled`, and `tool-error` are NEVER passing.
pub fn EvidenceStatus::is_passing(self : EvidenceVerdict) -> Bool {
  @proofs.q01_verdict_is_passing(self.code())
}

///|
/// True iff this verdict is one of the 5 inconclusive non-verdict words.
pub fn EvidenceStatus::is_inconclusive(self : EvidenceVerdict) -> Bool {
  !@proofs.q01_verdict_is_cache_servable(self.code())
}

///|
/// Enforce no-upgrade over the closed 10-word verdict set via proved `@proofs` kernel.
pub fn verify_verdict_no_upgrade(
  from : EvidenceVerdict,
  to : EvidenceVerdict,
) -> Result[Unit, ReceiptError] {
  if @proofs.q01_verdict_no_upgrade(from.code(), to.code()) {
    Ok(())
  } else {
    Err(VerdictUpgradeForbidden(from~, to~))
  }
}

///|
/// Four-tier non-upgradable evidence lattice (`L0`..`L3`).
#derive(Eq, Debug)
pub(all) enum EvidenceLevel {
  L0
  L1
  L2
  L3
}

///|
pub fn EvidenceLevel::as_str(self : EvidenceLevel) -> String {
  match self {
    L0 => "L0"
    L1 => "L1"
    L2 => "L2"
    L3 => "L3"
  }
}

///|
pub fn EvidenceLevel::to_rank(self : EvidenceLevel) -> Int {
  match self {
    L0 => 0
    L1 => 1
    L2 => 2
    L3 => 3
  }
}

///|
pub fn EvidenceLevel::parse(s : String) -> Result[EvidenceLevel, ReceiptError] {
  match s {
    "L0" => Ok(L0)
    "L1" => Ok(L1)
    "L2" => Ok(L2)
    "L3" => Ok(L3)
    _ => Err(InvalidEvidenceLevel(s))
  }
}

///|
/// Closed 3-word Receipt kind enumeration (Q01-06).
#derive(Eq, Debug)
pub(all) enum ReceiptKind {
  Evidence
  Gate
  RunOpen
}

///|
pub fn ReceiptKind::as_str(self : ReceiptKind) -> String {
  match self {
    Evidence => "evidence"
    Gate => "gate"
    RunOpen => "run-open"
  }
}

///|
pub fn ReceiptKind::code(self : ReceiptKind) -> Int {
  match self {
    Evidence => 0
    Gate => 1
    RunOpen => 2
  }
}

///|
pub fn ReceiptKind::parse(s : String) -> Result[ReceiptKind, ReceiptError] {
  match s {
    "evidence" => Ok(Evidence)
    "gate" => Ok(Gate)
    "run-open" => Ok(RunOpen)
    _ => Err(InvalidReceiptKind(s))
  }
}

///|
pub fn all_receipt_kinds() -> Array[ReceiptKind] {
  [Evidence, Gate, RunOpen]
}

///|
/// Authorized issuer roles (Q01-07).
#derive(Eq, Debug)
pub(all) enum IssuerRole {
  BackendLane
  MasterCoordinator
}

///|
pub fn IssuerRole::as_str(self : IssuerRole) -> String {
  match self {
    BackendLane => "backend-lane"
    MasterCoordinator => "master-coordinator"
  }
}

///|
pub fn IssuerRole::code(self : IssuerRole) -> Int {
  match self {
    BackendLane => 0
    MasterCoordinator => 1
  }
}

///|
pub fn IssuerRole::parse(s : String) -> Result[IssuerRole, ReceiptError] {
  match s {
    "backend-lane" => Ok(BackendLane)
    "master-coordinator" => Ok(MasterCoordinator)
    _ => Err(InvalidIssuerRole(s))
  }
}

///|
#derive(Eq, Debug)
pub(all) struct ReceiptIssuer {
  id : String
  role : IssuerRole
}

///|
/// Content-addressed read file entry recorded in `reads` (Q01-04, Q01-15, Q01-16).
#derive(Eq, Debug)
pub(all) struct ReadEntry {
  path : String
  sha256 : String
}

///|
/// Content-addressed tool output attachment reference (Q01-02).
#derive(Eq, Debug)
pub(all) struct AttachmentRef {
  name : String
  media_type : String
  sha256 : String
  byte_length : Int
}

///|
/// Per-goal axiom list recorded on a Receipt (Q01-04, Q01-11).
#derive(Eq, Debug)
pub(all) struct GoalAxioms {
  goal : String
  axioms : Array[String]
}

///|
/// Typed execution limits recorded on a `silverfire-evidence/2` Receipt (Q01-03).
#derive(Eq, Debug)
pub(all) struct ReceiptLimits {
  timeout_s : Int
  memory_mb : Int?
  cpu_cores : Int?
}

///|
/// Execution provenance metadata recorded on a Receipt (Q01-04).
#derive(Eq, Debug)
pub(all) struct ReceiptProvenance {
  started_at : String
  finished_at : String
  exit_code : Int
  tool : String
  command : Array[String]
  host : String
}

///|
/// Optional reference subject for two-artifact equivalence Receipts (Q01-05).
#derive(Eq, Debug)
pub(all) struct ReferenceSubject {
  artifact_id : String
  sha256 : String
  kind : String
}

///|
/// Strictly typed extension values for `x-*` extension slots (Q01-05).
/// Untyped JSON blobs are rejected at parse and validation time.
#derive(Eq, Debug)
pub(all) enum ExtensionValue {
  ExtString(String)
  ExtInt(Int)
  ExtBool(Bool)
  ExtStringArray(Array[String])
}

///|
/// Named typed extension slot whose key MUST start with `x-` (Q01-05).
#derive(Eq, Debug)
pub(all) struct ExtensionSlot {
  key : String
  value : ExtensionValue
}

///|
/// Closed exact audit decision vocabulary for structured gate approval binding (Q01-13).
/// Parsed strictly by exact wire string (`"APPROVED"`, `"CHANGES_REQUESTED"`, `"REJECTED"`);
/// `"NOT_APPROVED"`, `"APPROVED wave1"`, and any ambiguous text are strictly rejected.
#derive(Eq, Debug)
pub(all) enum AuditDecision {
  Approved
  ChangesRequested
  Rejected
}

///|
pub fn AuditDecision::as_str(self : AuditDecision) -> String {
  match self {
    Approved => "APPROVED"
    ChangesRequested => "CHANGES_REQUESTED"
    Rejected => "REJECTED"
  }
}

///|
/// Canonical decision code aligned with `hoskinson/agentic_evidence/proofs`:
/// 1 = APPROVED, 2 = CHANGES_REQUESTED, 3 = REJECTED.
pub fn AuditDecision::code(self : AuditDecision) -> Int {
  match self {
    Approved => 1
    ChangesRequested => 2
    Rejected => 3
  }
}

///|
/// Exact-match parser for `AuditDecision`. Never uses substring search.
pub fn AuditDecision::parse(
  s : String,
) -> Result[AuditDecision, ReceiptError] {
  match s {
    "APPROVED" => Ok(Approved)
    "CHANGES_REQUESTED" => Ok(ChangesRequested)
    "REJECTED" => Ok(Rejected)
    _ => Err(InvalidAuditDecision(s))
  }
}

///|
/// Structured, content-addressed audit approval record bound by SHA-256 digest to an exact
/// gate subject (`row`), exact git `tree_oid`, exact typed `AuditDecision`, auditor identity,
/// audit round, and audit report SHA-256 (Q01-13).
#derive(Eq, Debug)
pub(all) struct AuditApprovalRecord {
  approval_id : String
  subject : String
  tree_oid : String
  decision : AuditDecision
  auditor_id : String
  round : Int
  report_sha256 : String
}

///|
/// Gate binding fields required on `kind == Gate` Receipts (Q01-08, Q01-13, Q01-14).
#derive(Eq, Debug)
pub(all) struct GateBinding {
  evidence_digests : Array[String]
  replay_log_sha256 : String
  audit_approval : AuditApprovalRecord
  audit_approval_sha256 : String
}

///|
/// Root binding fields required on `kind == RunOpen` Receipts (Q01-06, Q01-14).
#derive(Eq, Debug)
pub(all) struct RunOpenBinding {
  target : String
  claim : String
  budget : String
  min_requirements_sha256 : String
}

///|
/// Byte-order lexicographic UTF-8 string comparison (distinct from MoonBit's shortlex `String::compare`).
pub fn lex_compare_utf8(a : String, b : String) -> Int {
  let ba = @utf8.encode(a)
  let bb = @utf8.encode(b)
  let n = if ba.length() < bb.length() { ba.length() } else { bb.length() }
  for i = 0; i < n; i = i + 1 {
    let x = ba[i].to_int()
    let y = bb[i].to_int()
    if x < y {
      return -1
    } else if x > y {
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
/// Copy and sort strings in deterministic UTF-8 byte order (deduplicating when requested).
pub fn sort_strings_lex(
  items : Array[String],
  dedup? : Bool = false,
) -> Array[String] {
  let out : Array[String] = []
  for item in items {
    out.push(item)
  }
  // Insertion sort preserves determinism and handles UTF-8 byte order cleanly.
  for i = 1; i < out.length(); i = i + 1 {
    let key = out[i]
    let mut j = i - 1
    while j >= 0 && lex_compare_utf8(out[j], key) > 0 {
      out[j + 1] = out[j]
      j = j - 1
    }
    out[j + 1] = key
  }
  if !dedup {
    return out
  }
  let uniq : Array[String] = []
  for item in out {
    if uniq.length() == 0 || uniq[uniq.length() - 1] != item {
      uniq.push(item)
    }
  }
  uniq
}

///|
/// Validate lowercase 64-char SHA-256 hex (raw or prefixed with `sha256:` or `tc:sha256:`).
pub fn is_valid_sha256_digest(s : String) -> Bool {
  if is_hex64(s) {
    return true
  }
  if has_prefix_and_hex64(s, "sha256:") {
    return true
  }
  if has_prefix_and_hex64(s, "tc:sha256:") {
    return true
  }
  false
}

///|
/// Validate strict lowercase 64-char raw SHA-256 hex.
pub fn is_raw_sha256_hex(s : String) -> Bool {
  is_hex64(s)
}

///|
/// Validate git tree SHA (40-char SHA-1 or 64-char SHA-256 lowercase hex).
pub fn is_valid_tree_sha(s : String) -> Bool {
  let len = s.length()
  if len != 40 && len != 64 {
    return false
  }
  for i = 0; i < len; i = i + 1 {
    let c = s.code_unit_at(i).to_int()
    let ok = (c >= 48 && c <= 57) || (c >= 97 && c <= 102)
    if !ok {
      return false
    }
  }
  true
}

///|
/// Immutable, content-addressed `silverfire-evidence/2` Receipt envelope (Q01-01..Q01-14).
/// All fields are `priv` so callers cannot mutate fields or forge self-digests in place.
#derive(Eq, Debug)
pub struct ReceiptV2 {
  priv schema : String
  priv kind : ReceiptKind
  priv result : EvidenceVerdict
  priv evidence_level : EvidenceLevel
  priv tree : String
  priv dirty_count : Int
  priv row : String
  priv method_name : String
  priv backend : String
  priv checker_digest : String
  priv toolchain_digest : String
  priv limits : ReceiptLimits
  priv reads : Array[ReadEntry]
  priv attachments : Array[AttachmentRef]
  priv per_goal_axioms : Array[GoalAxioms]
  priv named_assumptions : Array[String]
  priv issuer : ReceiptIssuer
  priv provenance : ReceiptProvenance
  priv reference_subject : ReferenceSubject?
  priv extensions : Array[ExtensionSlot]
  priv parent_digests : Array[String]
  priv gate_binding : GateBinding?
  priv run_open_binding : RunOpenBinding?
  priv receipt_sha256 : String
}

///|
pub fn ReceiptV2::schema(self : ReceiptV2) -> String {
  self.schema
}

///|
pub fn ReceiptV2::kind(self : ReceiptV2) -> ReceiptKind {
  self.kind
}

///|
pub fn ReceiptV2::result(self : ReceiptV2) -> EvidenceVerdict {
  self.result
}

///|
pub fn ReceiptV2::evidence_level(self : ReceiptV2) -> EvidenceLevel {
  self.evidence_level
}

///|
pub fn ReceiptV2::tree(self : ReceiptV2) -> String {
  self.tree
}

///|
pub fn ReceiptV2::dirty_count(self : ReceiptV2) -> Int {
  self.dirty_count
}

///|
pub fn ReceiptV2::row(self : ReceiptV2) -> String {
  self.row
}

///|
pub fn ReceiptV2::method_name(self : ReceiptV2) -> String {
  self.method_name
}

///|
pub fn ReceiptV2::backend(self : ReceiptV2) -> String {
  self.backend
}

///|
pub fn ReceiptV2::checker_digest(self : ReceiptV2) -> String {
  self.checker_digest
}

///|
pub fn ReceiptV2::toolchain_digest(self : ReceiptV2) -> String {
  self.toolchain_digest
}

///|
pub fn ReceiptV2::limits(self : ReceiptV2) -> ReceiptLimits {
  self.limits
}

///|
pub fn ReceiptV2::reads(self : ReceiptV2) -> Array[ReadEntry] {
  let out : Array[ReadEntry] = []
  for r in self.reads {
    out.push(r)
  }
  out
}

///|
pub fn ReceiptV2::attachments(self : ReceiptV2) -> Array[AttachmentRef] {
  let out : Array[AttachmentRef] = []
  for a in self.attachments {
    out.push(a)
  }
  out
}

///|
pub fn ReceiptV2::per_goal_axioms(self : ReceiptV2) -> Array[GoalAxioms] {
  let out : Array[GoalAxioms] = []
  for g in self.per_goal_axioms {
    let ax : Array[String] = []
    for a in g.axioms {
      ax.push(a)
    }
    out.push({ goal: g.goal, axioms: ax })
  }
  out
}

///|
pub fn ReceiptV2::named_assumptions(self : ReceiptV2) -> Array[String] {
  let out : Array[String] = []
  for a in self.named_assumptions {
    out.push(a)
  }
  out
}

///|
pub fn ReceiptV2::issuer(self : ReceiptV2) -> ReceiptIssuer {
  self.issuer
}

///|
pub fn ReceiptV2::provenance(self : ReceiptV2) -> ReceiptProvenance {
  let cmd : Array[String] = []
  for c in self.provenance.command {
    cmd.push(c)
  }
  {
    started_at: self.provenance.started_at,
    finished_at: self.provenance.finished_at,
    exit_code: self.provenance.exit_code,
    tool: self.provenance.tool,
    command: cmd,
    host: self.provenance.host,
  }
}

///|
pub fn ReceiptV2::reference_subject(self : ReceiptV2) -> ReferenceSubject? {
  self.reference_subject
}

///|
pub fn ReceiptV2::extensions(self : ReceiptV2) -> Array[ExtensionSlot] {
  let out : Array[ExtensionSlot] = []
  for e in self.extensions {
    let val = match e.value {
      ExtString(s) => ExtString(s)
      ExtInt(n) => ExtInt(n)
      ExtBool(b) => ExtBool(b)
      ExtStringArray(arr) => {
        let cp : Array[String] = []
        for s in arr {
          cp.push(s)
        }
        ExtStringArray(cp)
      }
    }
    out.push({ key: e.key, value: val })
  }
  out
}

///|
pub fn ReceiptV2::parent_digests(self : ReceiptV2) -> Array[String] {
  let out : Array[String] = []
  for p in self.parent_digests {
    out.push(p)
  }
  out
}

///|
pub fn ReceiptV2::gate_binding(self : ReceiptV2) -> GateBinding? {
  match self.gate_binding {
    None => None
    Some(gb) => {
      let evs : Array[String] = []
      for d in gb.evidence_digests {
        evs.push(d)
      }
      Some({
        evidence_digests: evs,
        replay_log_sha256: gb.replay_log_sha256,
        audit_approval: gb.audit_approval,
        audit_approval_sha256: gb.audit_approval_sha256,
      })
    }
  }
}

///|
pub fn ReceiptV2::run_open_binding(self : ReceiptV2) -> RunOpenBinding? {
  self.run_open_binding
}

///|
pub fn ReceiptV2::receipt_sha256(self : ReceiptV2) -> String {
  self.receipt_sha256
}
