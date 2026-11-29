///|
pub const SCHEMA_EVIDENCE_V1 : String = "moonbit-evidence/1"

///|
pub const SCHEMA_SUPERSESSION_V1 : String = "moonbit-evidence-supersession/1"

///|
/// Scoped subject of an evidence record (exact candidate, closure, and definitions).
#derive(Eq, Debug)
pub struct EvidenceSubject {
  priv candidate : String
  priv closure_digest : String
  priv definitions : Array[String]
}

///|
pub fn EvidenceSubject::new(
  candidate : String,
  closure_digest : String,
  definitions : Array[String],
) -> EvidenceSubject {
  let sorted = sorted_strings(definitions)
  let unique : Array[String] = []
  for d in sorted {
    if unique.length() == 0 || unique[unique.length() - 1] != d {
      unique.push(d)
    }
  }
  { candidate, closure_digest, definitions: unique }
}

///|
pub fn EvidenceSubject::candidate(self : EvidenceSubject) -> String {
  self.candidate
}

///|
pub fn EvidenceSubject::closure_digest(self : EvidenceSubject) -> String {
  self.closure_digest
}

///|
pub fn EvidenceSubject::definitions(self : EvidenceSubject) -> Array[String] {
  let out : Array[String] = []
  for d in self.definitions {
    out.push(d)
  }
  out
}

///|
pub fn EvidenceSubject::to_canonical_json(self : EvidenceSubject) -> String {
  // Alphabetical keys: candidate, closure_digest, definitions
  let buf = StringBuilder()
  buf.write_string("{\"candidate\":")
  buf.write_string(json_string(self.candidate))
  buf.write_string(",\"closure_digest\":")
  buf.write_string(json_string(self.closure_digest))
  buf.write_string(",\"definitions\":")
  buf.write_string(json_string_array(self.definitions))
  buf.write_char('}')
  buf.to_string()
}

///|
/// Obligation claim checked by the evidence record.
#derive(Eq, Debug)
pub struct EvidenceClaim {
  priv obligation : String
  priv specification_digest : String
}

///|
pub fn EvidenceClaim::new(
  obligation : String,
  specification_digest : String,
) -> EvidenceClaim {
  { obligation, specification_digest }
}

///|
pub fn EvidenceClaim::obligation(self : EvidenceClaim) -> String {
  self.obligation
}

///|
pub fn EvidenceClaim::specification_digest(self : EvidenceClaim) -> String {
  self.specification_digest
}

///|
pub fn EvidenceClaim::to_canonical_json(self : EvidenceClaim) -> String {
  // Alphabetical keys: obligation, specification_digest
  let buf = StringBuilder()
  buf.write_string("{\"obligation\":")
  buf.write_string(json_string(self.obligation))
  buf.write_string(",\"specification_digest\":")
  buf.write_string(json_string(self.specification_digest))
  buf.write_char('}')
  buf.to_string()
}

///|
/// Execution limits enforced by the sandboxed validator.
#derive(Eq, Debug)
pub struct EvidenceLimits {
  priv timeout_s : Int
  priv memory_mb : Int?
}

///|
pub fn EvidenceLimits::new(
  timeout_s : Int,
  memory_mb? : Int? = None,
) -> EvidenceLimits {
  { timeout_s, memory_mb }
}

///|
pub fn EvidenceLimits::timeout_s(self : EvidenceLimits) -> Int {
  self.timeout_s
}

///|
pub fn EvidenceLimits::memory_mb(self : EvidenceLimits) -> Int? {
  self.memory_mb
}

///|
pub fn EvidenceLimits::to_canonical_json(self : EvidenceLimits) -> String {
  // Alphabetical keys: memory_mb (if present), timeout_s
  let buf = StringBuilder()
  buf.write_char('{')
  match self.memory_mb {
    Some(mb) => {
      buf.write_string("\"memory_mb\":")
      buf.write_string(mb.to_string())
      buf.write_string(",\"timeout_s\":")
      buf.write_string(self.timeout_s.to_string())
    }
    None => {
      buf.write_string("\"timeout_s\":")
      buf.write_string(self.timeout_s.to_string())
    }
  }
  buf.write_char('}')
  buf.to_string()
}

///|
/// Immutable content-addressed `moonbit-evidence/1` record.
/// All fields are `priv` (read via accessors only) so external callers cannot
/// forge records or mutate/upgrade `result` in place.
#derive(Eq, Debug)
pub struct EvidenceRecord {
  priv schema : String
  priv evidence_id : String
  priv subject : EvidenceSubject
  priv claim : EvidenceClaim
  priv method_name : String
  priv toolchain_digest : String
  priv limits : EvidenceLimits
  priv assumptions : Array[String]
  priv result : EvidenceStatus
  priv receipt_digest : String
}

///|
fn canonical_body_json(
  schema : String,
  subject : EvidenceSubject,
  claim : EvidenceClaim,
  method_name : String,
  toolchain_digest : String,
  limits : EvidenceLimits,
  assumptions : Array[String],
  result : EvidenceStatus,
  receipt_digest : String,
) -> String {
  // Strictly alphabetical top-level keys (without evidence_id):
  // assumptions, claim, limits, method, receipt_digest, result, schema, subject, toolchain_digest
  let buf = StringBuilder()
  buf.write_string("{\"assumptions\":")
  buf.write_string(json_string_array(assumptions))
  buf.write_string(",\"claim\":")
  buf.write_string(claim.to_canonical_json())
  buf.write_string(",\"limits\":")
  buf.write_string(limits.to_canonical_json())
  buf.write_string(",\"method\":")
  buf.write_string(json_string(method_name))
  buf.write_string(",\"receipt_digest\":")
  buf.write_string(json_string(receipt_digest))
  buf.write_string(",\"result\":")
  buf.write_string(json_string(result.as_str()))
  buf.write_string(",\"schema\":")
  buf.write_string(json_string(schema))
  buf.write_string(",\"subject\":")
  buf.write_string(subject.to_canonical_json())
  buf.write_string(",\"toolchain_digest\":")
  buf.write_string(json_string(toolchain_digest))
  buf.write_char('}')
  buf.to_string()
}

///|
/// Create a new immutable, content-addressed `moonbit-evidence/1` record.
pub fn EvidenceRecord::create(
  subject~ : EvidenceSubject,
  claim~ : EvidenceClaim,
  method_name~ : String,
  toolchain_digest~ : String,
  limits~ : EvidenceLimits,
  assumptions~ : Array[String],
  result~ : EvidenceStatus,
  receipt_digest~ : String,
) -> EvidenceRecord {
  let frozen_assumptions : Array[String] = []
  for a in assumptions {
    frozen_assumptions.push(a)
  }
  let body = canonical_body_json(
    SCHEMA_EVIDENCE_V1,
    subject,
    claim,
    method_name,
    toolchain_digest,
    limits,
    frozen_assumptions,
    result,
    receipt_digest,
  )
  let evidence_id = "ev:sha256:" + sha256_utf8_hex(body)
  {
    schema: SCHEMA_EVIDENCE_V1,
    evidence_id,
    subject,
    claim,
    method_name,
    toolchain_digest,
    limits,
    assumptions: frozen_assumptions,
    result,
    receipt_digest,
  }
}

///|
pub fn EvidenceRecord::schema(self : EvidenceRecord) -> String {
  self.schema
}

///|
pub fn EvidenceRecord::evidence_id(self : EvidenceRecord) -> String {
  self.evidence_id
}

///|
pub fn EvidenceRecord::subject(self : EvidenceRecord) -> EvidenceSubject {
  self.subject
}

///|
pub fn EvidenceRecord::claim(self : EvidenceRecord) -> EvidenceClaim {
  self.claim
}

///|
pub fn EvidenceRecord::method_name(self : EvidenceRecord) -> String {
  self.method_name
}

///|
pub fn EvidenceRecord::toolchain_digest(self : EvidenceRecord) -> String {
  self.toolchain_digest
}

///|
pub fn EvidenceRecord::limits(self : EvidenceRecord) -> EvidenceLimits {
  self.limits
}

///|
pub fn EvidenceRecord::assumptions(self : EvidenceRecord) -> Array[String] {
  let out : Array[String] = []
  for a in self.assumptions {
    out.push(a)
  }
  out
}

///|
pub fn EvidenceRecord::result(self : EvidenceRecord) -> EvidenceStatus {
  self.result
}

///|
pub fn EvidenceRecord::receipt_digest(self : EvidenceRecord) -> String {
  self.receipt_digest
}

///|
/// Canonical JSON representation (all keys sorted lexicographically),
/// byte-for-byte identical to Python sandbox_runner.canonical_json(record).
pub fn EvidenceRecord::to_canonical_json(self : EvidenceRecord) -> String {
  let buf = StringBuilder()
  buf.write_string("{\"assumptions\":")
  buf.write_string(json_string_array(self.assumptions))
  buf.write_string(",\"claim\":")
  buf.write_string(self.claim.to_canonical_json())
  buf.write_string(",\"evidence_id\":")
  buf.write_string(json_string(self.evidence_id))
  buf.write_string(",\"limits\":")
  buf.write_string(self.limits.to_canonical_json())
  buf.write_string(",\"method\":")
  buf.write_string(json_string(self.method_name))
  buf.write_string(",\"receipt_digest\":")
  buf.write_string(json_string(self.receipt_digest))
  buf.write_string(",\"result\":")
  buf.write_string(json_string(self.result.as_str()))
  buf.write_string(",\"schema\":")
  buf.write_string(json_string(self.schema))
  buf.write_string(",\"subject\":")
  buf.write_string(self.subject.to_canonical_json())
  buf.write_string(",\"toolchain_digest\":")
  buf.write_string(json_string(self.toolchain_digest))
  buf.write_char('}')
  buf.to_string()
}

///|
/// Recompute and verify schema version and content-addressed evidence_id.
pub fn EvidenceRecord::verify_integrity(
  self : EvidenceRecord,
) -> Result[Unit, EvidenceError] {
  if self.schema != SCHEMA_EVIDENCE_V1 {
    return Err(InvalidSchema(self.schema))
  }
  let body = canonical_body_json(
    self.schema,
    self.subject,
    self.claim,
    self.method_name,
    self.toolchain_digest,
    self.limits,
    self.assumptions,
    self.result,
    self.receipt_digest,
  )
  let expected = "ev:sha256:" + sha256_utf8_hex(body)
  if self.evidence_id != expected {
    return Err(EvidenceIdMismatch(expected~, actual=self.evidence_id))
  }
  Ok(())
}

///|
/// Enforce candidate and closure scoping (Sec 8, Sec 15 Inv 3, Sec 22).
pub fn verify_subject_binding(
  record : EvidenceRecord,
  expected_candidate : String,
  expected_closure_digest : String,
) -> Result[Unit, EvidenceError] {
  if record.subject.candidate != expected_candidate {
    return Err(
      SubjectCandidateMismatch(
        expected=expected_candidate,
        actual=record.subject.candidate,
      ),
    )
  }
  if record.subject.closure_digest != expected_closure_digest {
    return Err(
      SubjectClosureMismatch(
        expected=expected_closure_digest,
        actual=record.subject.closure_digest,
      ),
    )
  }
  Ok(())
}

///|
/// Complete policy verification: checks record integrity, candidate/closure scoping,
/// and whether the recorded status satisfies the obligation requirement.
pub fn evaluate_policy(
  record : EvidenceRecord,
  requirement : ObligationRequirement,
  expected_candidate : String,
  expected_closure_digest : String,
) -> Result[Bool, EvidenceError] {
  match record.verify_integrity() {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match
    verify_subject_binding(record, expected_candidate, expected_closure_digest) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  Ok(requirement.is_satisfied_by(record.result))
}

///|
/// Attempt to re-emit a record under a different status.
/// Enforces the no-upgrade invariant at the API level: any attempt to strengthen
/// the status (e.g. Timeout -> Passed, Passed -> Proved) fails with StatusUpgradeForbidden.
pub fn EvidenceRecord::derive_with_status(
  self : EvidenceRecord,
  next_status : EvidenceStatus,
  note : String,
) -> Result[EvidenceRecord, EvidenceError] {
  match verify_no_upgrade(self.result, next_status) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let next_assumptions = self.assumptions()
  next_assumptions.push("derived_from:" + self.evidence_id + ":" + note)
  Ok(
    EvidenceRecord::create(
      subject=self.subject,
      claim=self.claim,
      method_name=self.method_name,
      toolchain_digest=self.toolchain_digest,
      limits=self.limits,
      assumptions=next_assumptions,
      result=next_status,
      receipt_digest=self.receipt_digest,
    ),
  )
}

///|
/// Bind a cache-hit verdict to a new candidate sharing the EXACT same closure_digest,
/// method, obligation, specification_digest, and toolchain_digest.
/// Preserves the exact result status without ever upgrading it, emits explicit
/// cache-provenance assumptions bound to the original verified evidence/receipt,
/// and computes a deterministic cache-derivation receipt digest (never minting a
/// fake fresh whole-program execution receipt for a skipped command).
pub fn EvidenceRecord::scope_for_cache_reuse(
  self : EvidenceRecord,
  new_candidate : String,
  new_definitions : Array[String],
  cache_key~ : String,
  expected_method~ : String,
  expected_obligation~ : String,
  expected_spec_digest~ : String,
  expected_closure_digest~ : String,
  expected_toolchain_digest~ : String,
  sampled_verified? : Bool = false,
) -> Result[EvidenceRecord, EvidenceError] {
  match self.verify_integrity() {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if self.method_name != expected_method {
    return Err(
      CacheReuseMismatch(
        field="method",
        expected=expected_method,
        actual=self.method_name,
      ),
    )
  }
  if self.claim.obligation != expected_obligation {
    return Err(
      CacheReuseMismatch(
        field="obligation",
        expected=expected_obligation,
        actual=self.claim.obligation,
      ),
    )
  }
  if self.claim.specification_digest != expected_spec_digest {
    return Err(
      CacheReuseMismatch(
        field="specification_digest",
        expected=expected_spec_digest,
        actual=self.claim.specification_digest,
      ),
    )
  }
  if self.subject.closure_digest != expected_closure_digest {
    return Err(
      CacheReuseMismatch(
        field="closure_digest",
        expected=expected_closure_digest,
        actual=self.subject.closure_digest,
      ),
    )
  }
  if self.toolchain_digest != expected_toolchain_digest {
    return Err(
      CacheReuseMismatch(
        field="toolchain_digest",
        expected=expected_toolchain_digest,
        actual=self.toolchain_digest,
      ),
    )
  }
  let next_assumptions = self.assumptions()
  next_assumptions.push("cache_hit:true")
  next_assumptions.push("cache_origin_evidence:" + self.evidence_id)
  next_assumptions.push("cache_origin_receipt:" + self.receipt_digest)
  next_assumptions.push("cache_origin_candidate:" + self.subject.candidate)
  next_assumptions.push("cache_origin_method:" + self.method_name)
  next_assumptions.push("cache_key:" + cache_key)
  next_assumptions.push(
    if sampled_verified {
      "cache_sampled_verified:true"
    } else {
      "cache_sampled_verified:false"
    },
  )
  let new_subject = EvidenceSubject::new(
    new_candidate,
    self.subject.closure_digest,
    new_definitions,
  )
  // Alphabetical canonical JSON for cache derivation receipt (matches Python byte-for-byte)
  let rcpt_buf = StringBuilder()
  rcpt_buf.write_string("{\"cache_key\":")
  rcpt_buf.write_string(json_string(cache_key))
  rcpt_buf.write_string(",\"candidate\":")
  rcpt_buf.write_string(json_string(new_candidate))
  rcpt_buf.write_string(",\"closure_digest\":")
  rcpt_buf.write_string(json_string(self.subject.closure_digest))
  rcpt_buf.write_string(",\"kind\":\"cache_derivation\"")
  rcpt_buf.write_string(",\"origin_evidence_id\":")
  rcpt_buf.write_string(json_string(self.evidence_id))
  rcpt_buf.write_string(",\"origin_method\":")
  rcpt_buf.write_string(json_string(self.method_name))
  rcpt_buf.write_string(",\"origin_receipt_digest\":")
  rcpt_buf.write_string(json_string(self.receipt_digest))
  rcpt_buf.write_char('}')
  let chained_receipt = "sha256:" + sha256_utf8_hex(rcpt_buf.to_string())
  Ok(
    EvidenceRecord::create(
      subject=new_subject,
      claim=self.claim,
      method_name=self.method_name,
      toolchain_digest=self.toolchain_digest,
      limits=self.limits,
      assumptions=next_assumptions,
      result=self.result,
      receipt_digest=chained_receipt,
    ),
  )
}

///|
/// True iff this record was derived from a cache hit rather than executed fresh.
pub fn EvidenceRecord::is_cache_derived(self : EvidenceRecord) -> Bool {
  for a in self.assumptions {
    if a == "cache_hit:true" || a.has_prefix("cache_origin_evidence:") {
      return true
    }
  }
  false
}

///|
fn is_hex64(s : String) -> Bool {
  if s.length() != 64 {
    return false
  }
  for i = 0; i < 64; i = i + 1 {
    let c = s.code_unit_at(i).to_int()
    let ok = (c >= 48 && c <= 57) || (c >= 97 && c <= 102)
    if !ok {
      return false
    }
  }
  true
}

///|
fn is_valid_method(m : String) -> Bool {
  match m {
    "moon-check"
    | "moon-test"
    | "moon-prove"
    | "moon-info"
    | "quickcheck"
    | "quint-verify"
    | "policy-gate"
    | "mutation-test"
    | "held-out-test"
    | "replay-check" => true
    _ => false
  }
}

///|
fn has_prefix_and_hex64(s : String, prefix : String) -> Bool {
  if !s.has_prefix(prefix) {
    return false
  }
  let rest = StringBuilder()
  for i = prefix.length(); i < s.length(); i = i + 1 {
    rest.write_char(s.code_unit_at(i).to_int().unsafe_to_char())
  }
  is_hex64(rest.to_string())
}

///|
/// Validate that this record conforms to schemas/moonbit-evidence.v1.schema.json (Draft 2020-12).
pub fn EvidenceRecord::validate_schema_v1(
  self : EvidenceRecord,
) -> Result[Unit, EvidenceError] {
  match self.verify_integrity() {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if !has_prefix_and_hex64(self.evidence_id, "ev:sha256:") {
    return Err(SchemaValidationFailed("invalid evidence_id format"))
  }
  if !self.subject.candidate.has_prefix("cand:") ||
    self.subject.candidate.length() <= 5 {
    return Err(SchemaValidationFailed("invalid subject.candidate format"))
  }
  if !has_prefix_and_hex64(self.subject.closure_digest, "cl:sha256:") {
    return Err(SchemaValidationFailed("invalid subject.closure_digest format"))
  }
  if self.subject.definitions.length() < 1 {
    return Err(
      SchemaValidationFailed("subject.definitions must have minItems >= 1"),
    )
  }
  for d in self.subject.definitions {
    if !d.has_prefix("def:") || !d.contains("/") {
      return Err(SchemaValidationFailed("invalid LogicalDefId: " + d))
    }
  }
  if self.claim.obligation.length() < 1 || self.claim.obligation.length() > 256 {
    return Err(SchemaValidationFailed("invalid claim.obligation length"))
  }
  let spec_ok = has_prefix_and_hex64(
      self.claim.specification_digest,
      "spec:sha256:",
    ) ||
    has_prefix_and_hex64(self.claim.specification_digest, "sha256:")
  if !spec_ok {
    return Err(
      SchemaValidationFailed("invalid claim.specification_digest format"),
    )
  }
  if !is_valid_method(self.method_name) {
    return Err(SchemaValidationFailed("invalid method: " + self.method_name))
  }
  if !has_prefix_and_hex64(self.toolchain_digest, "tc:sha256:") {
    return Err(SchemaValidationFailed("invalid toolchain_digest format"))
  }
  if self.limits.timeout_s < 1 {
    return Err(SchemaValidationFailed("limits.timeout_s must be >= 1"))
  }
  if !has_prefix_and_hex64(self.receipt_digest, "sha256:") {
    return Err(SchemaValidationFailed("invalid receipt_digest format"))
  }
  Ok(())
}

///|
/// Immutable rollback supersession record (Sec 18: evidence is marked superseded, never deleted).
#derive(Eq, Debug)
pub struct SupersessionRecord {
  priv schema : String
  priv target_evidence_id : String
  priv superseded_by : String
  priv replacement_evidence_id : String?
  priv reason : String
}

///|
pub fn SupersessionRecord::schema(self : SupersessionRecord) -> String {
  self.schema
}

///|
pub fn SupersessionRecord::target_evidence_id(
  self : SupersessionRecord,
) -> String {
  self.target_evidence_id
}

///|
pub fn SupersessionRecord::superseded_by(self : SupersessionRecord) -> String {
  self.superseded_by
}

///|
pub fn SupersessionRecord::replacement_evidence_id(
  self : SupersessionRecord,
) -> String? {
  self.replacement_evidence_id
}

///|
pub fn SupersessionRecord::reason(self : SupersessionRecord) -> String {
  self.reason
}

///|
/// Append-only evidence ledger supporting rollback via `supersede(evidence_id)` without deletion.
pub struct EvidenceLedger {
  priv records : Map[String, EvidenceRecord]
  priv insertion_order : Array[String]
  priv supersessions : Map[String, Array[SupersessionRecord]]
}

///|
pub fn EvidenceLedger::new() -> EvidenceLedger {
  { records: Map([]), insertion_order: [], supersessions: Map([]) }
}

///|
/// Append an immutable evidence record after verifying its integrity.
pub fn EvidenceLedger::append(
  self : EvidenceLedger,
  rec : EvidenceRecord,
) -> Result[Unit, EvidenceError] {
  match rec.verify_integrity() {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if !self.records.contains(rec.evidence_id) {
    self.records[rec.evidence_id] = rec
    self.insertion_order.push(rec.evidence_id)
  }
  Ok(())
}

///|
/// Mark an evidence record as superseded (e.g. during rollback).
/// NEVER deletes or mutates the original record!
pub fn EvidenceLedger::supersede(
  self : EvidenceLedger,
  evidence_id : String,
  superseded_by~ : String,
  replacement_evidence_id? : String? = None,
  reason~ : String,
) -> Result[SupersessionRecord, EvidenceError] {
  if !self.records.contains(evidence_id) {
    return Err(RecordNotFound(evidence_id))
  }
  let srec : SupersessionRecord = {
    schema: SCHEMA_SUPERSESSION_V1,
    target_evidence_id: evidence_id,
    superseded_by,
    replacement_evidence_id,
    reason,
  }
  match self.supersessions.get(evidence_id) {
    Some(list) => list.push(srec)
    None => self.supersessions[evidence_id] = [srec]
  }
  Ok(srec)
}

///|
/// Retrieve any recorded evidence by ID (including superseded records for audit).
pub fn EvidenceLedger::get(
  self : EvidenceLedger,
  evidence_id : String,
) -> EvidenceRecord? {
  self.records.get(evidence_id)
}

///|
pub fn EvidenceLedger::is_superseded(
  self : EvidenceLedger,
  evidence_id : String,
) -> Bool {
  match self.supersessions.get(evidence_id) {
    Some(list) => list.length() > 0
    None => false
  }
}

///|
pub fn EvidenceLedger::supersessions_of(
  self : EvidenceLedger,
  evidence_id : String,
) -> Array[SupersessionRecord] {
  match self.supersessions.get(evidence_id) {
    Some(list) => {
      let out : Array[SupersessionRecord] = []
      for item in list {
        out.push(item)
      }
      out
    }
    None => []
  }
}

///|
/// Total number of stored evidence records (monotonically non-decreasing; never deletes).
pub fn EvidenceLedger::total_count(self : EvidenceLedger) -> Int {
  self.insertion_order.length()
}

///|
/// Active (non-superseded) records matching exact candidate and closure_digest.
pub fn EvidenceLedger::active_for_subject(
  self : EvidenceLedger,
  candidate : String,
  closure_digest : String,
) -> Array[EvidenceRecord] {
  let out : Array[EvidenceRecord] = []
  for id in self.insertion_order {
    if self.is_superseded(id) {
      continue
    }
    match self.records.get(id) {
      Some(rec) =>
        if rec.subject.candidate == candidate &&
          rec.subject.closure_digest == closure_digest {
          out.push(rec)
        }
      None => ()
    }
  }
  out
}

///|
/// Full audit trail (including superseded records) for a candidate.
pub fn EvidenceLedger::all_for_candidate(
  self : EvidenceLedger,
  candidate : String,
) -> Array[EvidenceRecord] {
  let out : Array[EvidenceRecord] = []
  for id in self.insertion_order {
    match self.records.get(id) {
      Some(rec) =>
        if rec.subject.candidate == candidate {
          out.push(rec)
        }
      None => ()
    }
  }
  out
}
