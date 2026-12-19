///|
/// Silverfire v1.0.0 Q03 Sentence Layer & Shared Requirement Identity Library
/// (`Q03-01`..`Q03-15`).
///
/// Single authoritative MoonBit implementation of:
/// - Requirement `uid` (lowercase RFC 4122 UUIDv4)
/// - DrWatt heading slug computation
/// - `sha256-ears-utf8-v1:<64-hex>` UTF-8 byte digest (`@utf8.encode`, NEVER UTF-16)
/// - Requirement field classification (priority & runner fields excluded from digest)
/// - Authoritative identity governance (`Q03-01`)

///|
pub const EARS_DIGEST_PREFIX : String = "sha256-ears-utf8-v1:"

///|
pub const EARS_DIGEST_DOMAIN : String = "drwatt:requirement-statement:v1"

///|
pub const MAX_NEW_REQUIREMENT_TEXT_CHARS : Int = 500

///|
pub const CONFORMANCE_VECTORS_SCHEMA : String = "silverfire-ears-identity-vectors/1"

///|
pub const AUTHORITATIVE_IDENTITY_PACKAGE : String = "hoskinson/agentic_identity"

///|
/// Structured diagnostics for Q03 sentence-layer validation, rendering,
/// conformance gating, migration, and fail-closed spec gate checks.
#derive(Debug, Eq)
pub(all) enum SentenceError {
  InvalidUuidV4(String)
  InvalidEarsDigest(String)
  EmptyStatement
  MultilineStatement(String)
  StatementDigestMismatch(String, String, String)
  UnauthorizedIdentityImplementation(String)
  InvalidConformanceVectors(String)
  ReaderConformanceRejected(String)
  ExactSentenceCopyMismatch(String, String, String)
  InvalidPriorityParagraph(String, String, String)
  OverlongNewRequirement(String, Int, Int)
  InvalidLegacyMigration(String)
  InvalidRunnerFields(String)
  UnresolvedAnchor(String, String)
  AmbiguousAnchor(String, String)
  StrictOpenSpecFailed(String)
  ValidatorReceiptRejected(String)
  ValidatorBinaryPinRejected(String)
}

///|
pub impl Show for SentenceError with fn output(self, logger) {
  match self {
    InvalidUuidV4(raw) =>
      logger.write_string("InvalidUuidV4(" + raw + ")")
    InvalidEarsDigest(raw) =>
      logger.write_string("InvalidEarsDigest(" + raw + ")")
    EmptyStatement => logger.write_string("EmptyStatement")
    MultilineStatement(id) =>
      logger.write_string("MultilineStatement(" + id + ")")
    StatementDigestMismatch(id, stored, computed) =>
      logger.write_string(
        "StatementDigestMismatch(" +
        id +
        ", stored=" +
        stored +
        ", computed=" +
        computed +
        ")",
      )
    UnauthorizedIdentityImplementation(msg) =>
      logger.write_string("UnauthorizedIdentityImplementation(" + msg + ")")
    InvalidConformanceVectors(msg) =>
      logger.write_string("InvalidConformanceVectors(" + msg + ")")
    ReaderConformanceRejected(msg) =>
      logger.write_string("ReaderConformanceRejected(" + msg + ")")
    ExactSentenceCopyMismatch(id, expected, observed) =>
      logger.write_string(
        "ExactSentenceCopyMismatch(" +
        id +
        ", expected=" +
        expected +
        ", observed=" +
        observed +
        ")",
      )
    InvalidPriorityParagraph(id, expected, observed) =>
      logger.write_string(
        "InvalidPriorityParagraph(" +
        id +
        ", expected=" +
        expected +
        ", observed=" +
        observed +
        ")",
      )
    OverlongNewRequirement(id, actual, limit) =>
      logger.write_string(
        "OverlongNewRequirement(" +
        id +
        ", actual=" +
        actual.to_string() +
        ", limit=" +
        limit.to_string() +
        ")",
      )
    InvalidLegacyMigration(msg) =>
      logger.write_string("InvalidLegacyMigration(" + msg + ")")
    InvalidRunnerFields(msg) =>
      logger.write_string("InvalidRunnerFields(" + msg + ")")
    UnresolvedAnchor(id, spec) =>
      logger.write_string("UnresolvedAnchor(" + id + ", " + spec + ")")
    AmbiguousAnchor(id, spec) =>
      logger.write_string("AmbiguousAnchor(" + id + ", " + spec + ")")
    StrictOpenSpecFailed(msg) =>
      logger.write_string("StrictOpenSpecFailed(" + msg + ")")
    ValidatorReceiptRejected(msg) =>
      logger.write_string("ValidatorReceiptRejected(" + msg + ")")
    ValidatorBinaryPinRejected(msg) =>
      logger.write_string("ValidatorBinaryPinRejected(" + msg + ")")
  }
}

///|
pub fn SentenceError::to_string(self : SentenceError) -> String {
  Show::to_string(self)
}

///|
fn is_lower_hex_unit(c : Int) -> Bool {
  (c >= 48 && c <= 57) || (c >= 97 && c <= 102)
}

///|
/// Validate strict lowercase RFC 4122 UUIDv4 (`xxxxxxxx-xxxx-4xxx-[89ab]xxx-xxxxxxxxxxxx`).
pub fn is_valid_uuidv4(raw : String) -> Bool {
  if raw.length() != 36 {
    return false
  }
  for i = 0; i < 36; i = i + 1 {
    let c = raw[i].to_int()
    if i == 8 || i == 13 || i == 18 || i == 23 {
      if c != 45 {
        return false
      }
    } else if i == 14 {
      // Version 4 nibble
      if c != 52 {
        return false
      }
    } else if i == 19 {
      // RFC 4122 variant nibble: '8', '9', 'a', 'b'
      if !(c == 56 || c == 57 || c == 97 || c == 98) {
        return false
      }
    } else if !is_lower_hex_unit(c) {
      return false
    }
  }
  true
}

///|
/// Stable requirement identity UUIDv4 (`Q03-01`).
#derive(Debug, Eq, Hash, Compare)
pub struct RequirementUid {
  raw : String
}

///|
pub fn RequirementUid::parse(raw : String) -> RequirementUid? {
  if is_valid_uuidv4(raw) {
    Some({ raw, })
  } else {
    None
  }
}

///|
pub fn RequirementUid::to_string(self : RequirementUid) -> String {
  self.raw
}

///|
pub impl Show for RequirementUid with fn output(self, logger) {
  logger.write_string(self.raw)
}

///|
/// Validate `"sha256-ears-utf8-v1:<64 lowercase hex>"` (total length 84).
pub fn is_valid_ears_statement_digest(raw : String) -> Bool {
  if raw.length() != 84 || !raw.has_prefix(EARS_DIGEST_PREFIX) {
    return false
  }
  is_valid_sha256_hex(raw[20:].to_owned())
}

///|
/// Canonical EARS requirement statement digest (`"sha256-ears-utf8-v1:<64-hex>"`).
#derive(Debug, Eq, Hash, Compare)
pub struct EarsStatementDigest {
  raw : String
}

///|
pub fn EarsStatementDigest::from_hex(hex : String) -> EarsStatementDigest? {
  if is_valid_sha256_hex(hex) {
    Some({ raw: EARS_DIGEST_PREFIX + hex })
  } else {
    None
  }
}

///|
pub fn EarsStatementDigest::parse(raw : String) -> EarsStatementDigest? {
  if is_valid_ears_statement_digest(raw) {
    Some({ raw, })
  } else {
    None
  }
}

///|
pub fn EarsStatementDigest::to_string(self : EarsStatementDigest) -> String {
  self.raw
}

///|
pub fn EarsStatementDigest::hex(self : EarsStatementDigest) -> String {
  self.raw[20:].to_owned()
}

///|
pub impl Show for EarsStatementDigest with fn output(self, logger) {
  logger.write_string(self.raw)
}

///|
/// Compute the sole authoritative `sha256-ears-utf8-v1` digest over exact UTF-8 bytes:
/// `sha256(utf8("drwatt:requirement-statement:v1") || 0x00 || utf8(statement))`
/// prefixed with `"sha256-ears-utf8-v1:"` (`Q03-01`).
///
/// Strictly encodes `String` with `@utf8.encode` (NEVER UTF-16 code units),
/// builds the canonical hash input via the shared dual-prelude `moon prove`-verified
/// projection `@proofs.q03_project_digest_input_bytes`, and passes that exact
/// byte buffer directly to `@crypto.sha256`.
///
/// Proved scope: projection correctness and excluded-field independence over
/// `domain_bytes || 0x00 || utf8(statement)`; does NOT claim a formal proof of
/// SHA-256 cryptographic collision resistance.
pub fn compute_ears_statement_digest(statement : String) -> EarsStatementDigest {
  let empty = Bytes::make(0, b'\x00')
  let projected = @proofs.q03_project_digest_input_bytes(
    @utf8.encode(EARS_DIGEST_DOMAIN),
    @utf8.encode(statement),
    0,
    empty,
    empty,
    0,
    empty,
  )
  let hex = @crypto.bytes_to_hex_string(@crypto.sha256(projected))
  { raw: EARS_DIGEST_PREFIX + hex }
}

///|
/// Compute canonical DrWatt 0.3.0 Markdown heading slug (`Q03-01`, `Q03-12`):
/// 1. Lowercase ASCII `A-Z` -> `a-z`.
/// 2. Retain ONLY ASCII `a-z`, `0-9`, `-`, and ASCII whitespace (` `, `\t`, `\r`, `\n`).
///    Delete all other characters (punctuation `:`, `_`, `.`, `&`, backticks, and non-ASCII).
/// 3. Trim leading and trailing whitespace after character filtering.
/// 4. Replace each contiguous run of whitespace with a single `-`.
pub fn compute_drwatt_slug(heading_text : String) -> String {
  let filtered : Array[Char] = []
  for ch in heading_text {
    let code = ch.to_int()
    if code >= 65 && code <= 90 {
      filtered.push((code + 32).unsafe_to_char())
    } else if (code >= 97 && code <= 122) ||
      (code >= 48 && code <= 57) ||
      code == 45 {
      filtered.push(ch)
    } else if code == 32 || code == 9 || code == 10 || code == 13 {
      filtered.push(' ')
    }
  }
  let mut start = 0
  while start < filtered.length() && filtered[start] == ' ' {
    start = start + 1
  }
  let mut end = filtered.length()
  while end > start && filtered[end - 1] == ' ' {
    end = end - 1
  }
  let sb = StringBuilder()
  let mut in_space = false
  for i = start; i < end; i = i + 1 {
    let ch = filtered[i]
    if ch == ' ' {
      if !in_space {
        sb.write_char('-')
        in_space = true
      }
    } else {
      sb.write_char(ch)
      in_space = false
    }
  }
  sb.to_string()
}

///|
/// Canonical requirement heading text (`"Requirement: <ID> <Title>"`).
pub fn compute_requirement_heading(id : String, title : String) -> String {
  "Requirement: " + id + " " + title
}

///|
/// Canonical DrWatt slug for a requirement heading `### Requirement: <ID> <Title>`.
pub fn compute_requirement_slug(id : String, title : String) -> String {
  compute_drwatt_slug(compute_requirement_heading(id, title))
}

///|
/// Parse an ATX Markdown heading line (`#`..`######` outside code fences),
/// stripping optional leading indentation (up to 3 spaces) and optional closing `#`s.
pub fn strip_atx_heading(raw_line : String) -> (Int, String)? {
  let line = if raw_line.has_suffix("\r") {
    raw_line[0:raw_line.length() - 1].to_owned()
  } else {
    raw_line
  }
  let n = line.length()
  let mut p = 0
  let mut lead_spaces = 0
  while p < n && line[p] == ' ' && lead_spaces < 4 {
    p = p + 1
    lead_spaces = lead_spaces + 1
  }
  if lead_spaces >= 4 || p >= n || line[p] != '#' {
    return None
  }
  let mut level = 0
  while p < n && line[p] == '#' && level <= 6 {
    p = p + 1
    level = level + 1
  }
  if level == 0 || level > 6 {
    return None
  }
  if p < n && line[p] != ' ' && line[p] != '\t' {
    return None
  }
  // Skip opening spaces/tabs
  while p < n && (line[p] == ' ' || line[p] == '\t') {
    p = p + 1
  }
  // Trim trailing spaces/tabs
  let mut end = n
  while end > p && (line[end - 1] == ' ' || line[end - 1] == '\t') {
    end = end - 1
  }
  // Optional closing ATX '#' sequence if preceded by space/tab or spanning full remainder
  let mut hash_start = end
  while hash_start > p && line[hash_start - 1] == '#' {
    hash_start = hash_start - 1
  }
  if hash_start < end &&
    (hash_start == p ||
    line[hash_start - 1] == ' ' ||
    line[hash_start - 1] == '\t') {
    end = hash_start
    while end > p && (line[end - 1] == ' ' || line[end - 1] == '\t') {
      end = end - 1
    }
  }
  Some((level, line[p:end].to_owned()))
}

///|
/// Count exact Unicode scalar values (`Char`) in a `String` (handles UTF-16
/// surrogate pairs accurately, unlike UTF-16 `.length()`).
pub fn unicode_char_count(s : String) -> Int {
  let mut count = 0
  for _ in s {
    count = count + 1
  }
  count
}

///|
/// Requirement priority (`Q03-05`, `Q03-06`, `Q03-07`).
#derive(Debug, Eq, Hash, Compare)
pub(all) enum RequirementPriority {
  Must
  Should
  May
  Custom(String)
}

///|
fn is_valid_custom_priority_label(p : String) -> Bool {
  if p.is_empty() || p == "MUST" {
    return false
  }
  for ch in p {
    let c = ch.to_int()
    let ok = (c >= 65 && c <= 90) ||
      (c >= 48 && c <= 57) ||
      c == 45 ||
      c == 95
    if !ok {
      return false
    }
  }
  true
}

///|
pub fn RequirementPriority::parse(raw : String) -> RequirementPriority? {
  match raw {
    "MUST" => Some(Must)
    "SHOULD" => Some(Should)
    "MAY" => Some(May)
    other =>
      if is_valid_custom_priority_label(other) {
        Some(Custom(other))
      } else {
        None
      }
  }
}

///|
pub fn RequirementPriority::label(self : RequirementPriority) -> String {
  match self {
    Must => "MUST"
    Should => "SHOULD"
    May => "MAY"
    Custom(p) => p
  }
}

///|
pub fn RequirementPriority::is_mandatory(self : RequirementPriority) -> Bool {
  self == Must
}

///|
pub fn RequirementPriority::code(self : RequirementPriority) -> Int {
  match self {
    Must => 0
    Should => 1
    May => 2
    Custom(p) => if is_valid_custom_priority_label(p) { 3 } else { -1 }
  }
}

///|
pub impl Show for RequirementPriority with fn output(self, logger) {
  logger.write_string(self.label())
}

///|
/// Field classification for requirement schema (`Q03-07`, `Q03-10`).
#derive(Debug, Eq)
pub(all) enum RequirementFieldClass {
  IdentityStatement
  PriorityParagraph
  RunnerCheck
  RunnerTimeout
  RunnerEvidenceCeiling
  SpecAnchorLink
  DisplayLabel
  UnknownField
}

///|
pub fn RequirementFieldClass::code(self : RequirementFieldClass) -> Int {
  match self {
    IdentityStatement => 0
    PriorityParagraph => 1
    RunnerCheck => 2
    RunnerTimeout => 3
    RunnerEvidenceCeiling => 4
    SpecAnchorLink => 5
    DisplayLabel => 6
    UnknownField => -1
  }
}

///|
/// Classify a requirement manifest / schema field name (`Q03-10`).
pub fn classify_requirement_field(field_name : String) -> RequirementFieldClass {
  match field_name {
    "statement" => IdentityStatement
    "priority" | "priority_paragraph" => PriorityParagraph
    "check" => RunnerCheck
    "timeout" => RunnerTimeout
    "evidence_ceiling" => RunnerEvidenceCeiling
    "specification" => SpecAnchorLink
    "id" | "title" | "uid" | "statement_digest" => DisplayLabel
    _ => UnknownField
  }
}

///|
/// Return true iff `field_class` contributes to `sha256-ears-utf8-v1`.
/// Delegates directly to proved kernel `@proofs.q03_field_affects_digest`.
pub fn field_affects_requirement_digest(
  field_class : RequirementFieldClass,
) -> Bool {
  @proofs.q03_field_affects_digest(field_class.code())
}

///|
/// Runner execution fields explicitly classified outside requirement identity (`Q03-10`).
#derive(Debug, Eq)
pub(all) struct RunnerFields {
  check : Array[String]
  timeout : Int
  evidence_ceiling : String?
}

///|
pub fn RunnerFields::is_valid(self : RunnerFields) -> Bool {
  if self.check.is_empty() || self.timeout <= 0 {
    return false
  }
  for arg in self.check {
    if arg.is_empty() {
      return false
    }
  }
  match self.evidence_ceiling {
    None => true
    Some("L0") | Some("L1") | Some("L2") | Some("L3") => true
    Some(_) => false
  }
}

///|
/// Full Silverfire requirement record separating identity sentence from
/// priority and runner fields (`Q03-01`, `Q03-04`..`Q03-10`).
#derive(Debug, Eq)
pub(all) struct RequirementRecord {
  id : String
  title : String
  uid : RequirementUid
  statement : String
  statement_digest : EarsStatementDigest
  specification : String
  priority : RequirementPriority
  runner : RunnerFields
}

///|
/// Governance claim auditing whether a tool obtains requirement `uid`, slug,
/// and `sha256-ears-utf8-v1` exclusively from the shared MoonBit identity library (`Q03-01`).
#derive(Debug, Eq)
pub(all) struct IdentityAuthorityClaim {
  tool_name : String
  implementation_lang : String
  authority_package : String
  conforms_to_vectors : Bool
}

///|
/// Verify single-authority identity library compliance (`Q03-01`).
/// Delegates directly to proved kernel `@proofs.q03_identity_authority_allowed`.
/// Rejects any authoritative Python implementation or divergent non-MoonBit routine.
pub fn verify_identity_authority(
  claim : IdentityAuthorityClaim,
) -> Result[Unit, SentenceError] {
  let lang = claim.implementation_lang.to_lower()
  let is_python = lang == "python" ||
    lang == "py" ||
    lang == "python3" ||
    claim.tool_name.has_suffix(".py")
  let is_authoritative_mbt = lang == "moonbit" &&
    claim.authority_package == AUTHORITATIVE_IDENTITY_PACKAGE
  if @proofs.q03_identity_authority_allowed(
      is_authoritative_mbt,
      is_python,
      claim.conforms_to_vectors,
    ) {
    Ok(())
  } else {
    Err(
      UnauthorizedIdentityImplementation(
        "tool '" +
        claim.tool_name +
        "' (lang=" +
        claim.implementation_lang +
        ", pkg=" +
        claim.authority_package +
        ", conforms=" +
        claim.conforms_to_vectors.to_string() +
        ") is not authorized; sole authority is " +
        AUTHORITATIVE_IDENTITY_PACKAGE,
      ),
    )
  }
}

///|
/// Map exact 10-word EvidenceVerdict string to its closed integer code (`0..9`).
/// Any non-vocabulary string (including `"NEEDS-RUN"` or `""`) returns `-1`.
pub fn q03_verdict_to_code(verdict : String) -> Int {
  match verdict {
    "proved" => 0
    "passed" => 1
    "failed" => 2
    "disproved" => 3
    "counterexample" => 4
    "timeout" => 5
    "unknown" => 6
    "unsupported" => 7
    "cancelled" => 8
    "tool-error" => 9
    _ => -1
  }
}
