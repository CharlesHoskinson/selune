///|
/// Silverfire v1.0.0 Q01 content-addressed attachment store, canonical JSON encoder,
/// strict schema validator, and parser for `silverfire-evidence/2` Receipts.

///|
/// Content-addressed SHA-256 attachment store (Q01-02).
/// Every stored blob is keyed by its lowercase 64-char SHA-256 hex digest.
pub struct AttachmentStore {
  priv blobs : Map[String, Bytes]
}

///|
pub fn AttachmentStore::new() -> AttachmentStore {
  { blobs: Map([]) }
}

///|
/// Store raw bytes under their SHA-256 digest and return the content-addressed reference.
pub fn AttachmentStore::store_bytes(
  self : AttachmentStore,
  name~ : String,
  media_type~ : String,
  data : Bytes,
) -> AttachmentRef {
  let digest = fixed_bytes_to_hex(sha256_bytes(data))
  self.blobs[digest] = data
  { name, media_type, sha256: digest, byte_length: data.length() }
}

///|
/// Encode UTF-8 string bytes and store under their SHA-256 digest (Q01-02).
pub fn AttachmentStore::store_utf8(
  self : AttachmentStore,
  name~ : String,
  media_type~ : String,
  text : String,
) -> AttachmentRef {
  self.store_bytes(name~, media_type~, @utf8.encode(text))
}

///|
/// Look up raw bytes by lowercase 64-char SHA-256 hex digest (without verifying against a ref).
pub fn AttachmentStore::get_raw(
  self : AttachmentStore,
  sha256 : String,
) -> Bytes? {
  self.blobs.get(extract_sha256_hex(sha256))
}

///|
/// Insert arbitrary bytes under a caller-supplied digest key (used for storage
/// corruption / tamper negative-control testing; `verify_ref` detects mismatches).
pub fn AttachmentStore::put_unverified_raw(
  self : AttachmentStore,
  sha256_key : String,
  data : Bytes,
) -> Unit {
  self.blobs[extract_sha256_hex(sha256_key)] = data
}

///|
/// Verify that supplied bytes match an `AttachmentRef` digest and byte length (Q01-02, Q01-08).
pub fn verify_attachment_bytes(
  att : AttachmentRef,
  data : Bytes,
) -> Result[Unit, ReceiptError] {
  let expected_hex = extract_sha256_hex(att.sha256)
  if !is_raw_sha256_hex(expected_hex) {
    return Err(
      InvalidFieldValue(
        field="attachments.sha256",
        detail="invalid sha256 hex for attachment " + att.name,
      ),
    )
  }
  if att.byte_length < 0 {
    return Err(
      InvalidFieldValue(
        field="attachments.byte_length",
        detail="negative byte length for attachment " + att.name,
      ),
    )
  }
  if data.length() != att.byte_length {
    return Err(
      AttachmentLengthMismatch(
        name=att.name,
        expected=att.byte_length,
        actual=data.length(),
      ),
    )
  }
  let actual_hex = fixed_bytes_to_hex(sha256_bytes(data))
  if !constant_time_eq_bytes(
      @utf8.encode(expected_hex),
      @utf8.encode(actual_hex),
    ) {
    return Err(
      AttachmentDigestMismatch(
        name=att.name,
        expected=expected_hex,
        actual=actual_hex,
      ),
    )
  }
  Ok(())
}

///|
/// Retrieve and cryptographically verify an attachment from the store (Q01-02, Q01-08).
pub fn AttachmentStore::verify_ref(
  self : AttachmentStore,
  att : AttachmentRef,
) -> Result[Bytes, ReceiptError] {
  let key = extract_sha256_hex(att.sha256)
  let raw = match self.blobs.get(key) {
    Some(b) => b
    None => return Err(AttachmentMissing(att.name + ":" + att.sha256))
  }
  match verify_attachment_bytes(att, raw) {
    Ok(_) => Ok(raw)
    Err(e) => Err(e)
  }
}

///|
/// Compute lowercase 64-char SHA-256 hex digest of raw bytes.
pub fn sha256_bytes_hex(data : Bytes) -> String {
  fixed_bytes_to_hex(sha256_bytes(data))
}

///|
/// Trusted byte store for verifying declared Receipt `reads` by computing SHA-256
/// directly over stored bytes (Q01-04, Q01-08).
pub struct ReadStore {
  priv files : Map[String, Bytes]
}

///|
pub fn ReadStore::new() -> ReadStore {
  { files: Map([]) }
}

///|
/// Store raw file bytes under `path` and return its content-addressed `ReadEntry`.
pub fn ReadStore::store_bytes(
  self : ReadStore,
  path~ : String,
  data : Bytes,
) -> ReadEntry {
  self.files[path] = data
  { path, sha256: sha256_bytes_hex(data) }
}

///|
/// Encode UTF-8 text and store under `path`, returning its `ReadEntry`.
pub fn ReadStore::store_utf8(
  self : ReadStore,
  path~ : String,
  text : String,
) -> ReadEntry {
  self.store_bytes(path~, @utf8.encode(text))
}

///|
/// Look up raw bytes for `path` without verifying against a `ReadEntry`.
pub fn ReadStore::get_raw(self : ReadStore, path : String) -> Bytes? {
  self.files.get(path)
}

///|
/// Overwrite raw bytes at `path` directly (for tamper / mutation negative controls;
/// `verify_entry` detects any SHA-256 mismatch).
pub fn ReadStore::put_unverified_raw(
  self : ReadStore,
  path : String,
  data : Bytes,
) -> Unit {
  self.files[path] = data
}

///|
/// Return canonically sorted `ReadEntry` snapshots hashed from stored bytes.
pub fn ReadStore::to_read_entries(self : ReadStore) -> Array[ReadEntry] {
  let out : Array[ReadEntry] = []
  for path, data in self.files {
    out.push({ path, sha256: sha256_bytes_hex(data) })
  }
  sort_reads_canonical(out)
}

///|
/// Verify that supplied raw file bytes match a declared `ReadEntry` SHA-256 digest (Q01-08).
pub fn verify_read_bytes(
  entry : ReadEntry,
  data : Bytes,
) -> Result[Unit, ReceiptError] {
  if entry.path.length() == 0 {
    return Err(
      InvalidFieldValue(field="reads.path", detail="read path must be non-empty"),
    )
  }
  let expected_hex = extract_sha256_hex(entry.sha256)
  let fmt_ok = is_raw_sha256_hex(entry.sha256) ||
    (entry.sha256.has_prefix("sha256:") && is_raw_sha256_hex(expected_hex))
  if !fmt_ok {
    return Err(
      InvalidFieldValue(
        field="reads.sha256",
        detail="invalid sha256 hex for read " + entry.path,
      ),
    )
  }
  let actual_hex = sha256_bytes_hex(data)
  if !constant_time_eq_bytes(
      @utf8.encode(expected_hex),
      @utf8.encode(actual_hex),
    ) {
    return Err(
      ReadDigestMismatch(
        path=entry.path,
        expected=expected_hex,
        actual=actual_hex,
      ),
    )
  }
  Ok(())
}

///|
/// Retrieve and cryptographically verify raw bytes for a declared `ReadEntry` (Q01-08).
/// Fails closed with `ReadUnavailable` if the read path is missing from the store.
pub fn ReadStore::verify_entry(
  self : ReadStore,
  entry : ReadEntry,
) -> Result[Bytes, ReceiptError] {
  if entry.path.length() == 0 {
    return Err(
      InvalidFieldValue(field="reads.path", detail="read path must be non-empty"),
    )
  }
  let raw = match self.files.get(entry.path) {
    Some(b) => b
    None => return Err(ReadUnavailable(entry.path))
  }
  match verify_read_bytes(entry, raw) {
    Ok(_) => Ok(raw)
    Err(e) => Err(e)
  }
}

///|
/// Validate all structural fields of a structured `AuditApprovalRecord` (Q01-13).
pub fn AuditApprovalRecord::validate(
  self : AuditApprovalRecord,
) -> Result[Unit, ReceiptError] {
  if self.approval_id.length() == 0 {
    return Err(
      InvalidFieldValue(
        field="audit_approval.approval_id",
        detail="approval_id must be non-empty",
      ),
    )
  }
  if self.subject.length() == 0 {
    return Err(
      InvalidFieldValue(
        field="audit_approval.subject",
        detail="subject must be non-empty",
      ),
    )
  }
  if !is_valid_tree_sha(self.tree_oid) {
    return Err(
      InvalidFieldValue(
        field="audit_approval.tree_oid",
        detail="tree_oid must be 40-char or 64-char lowercase git tree SHA: " +
        self.tree_oid,
      ),
    )
  }
  if self.auditor_id.length() == 0 {
    return Err(
      InvalidFieldValue(
        field="audit_approval.auditor_id",
        detail="auditor_id must be non-empty",
      ),
    )
  }
  if self.round < 1 {
    return Err(
      InvalidFieldValue(
        field="audit_approval.round",
        detail="audit round must be >= 1",
      ),
    )
  }
  let report_hex = extract_sha256_hex(self.report_sha256)
  let report_fmt_ok = is_raw_sha256_hex(self.report_sha256) ||
    (self.report_sha256.has_prefix("sha256:") && is_raw_sha256_hex(report_hex))
  if !report_fmt_ok {
    return Err(
      InvalidFieldValue(
        field="audit_approval.report_sha256",
        detail="invalid report_sha256: " + self.report_sha256,
      ),
    )
  }
  Ok(())
}

///|
/// Write canonical JSON for `AuditApprovalRecord` with strict UTF-8 alphabetical keys:
/// `approval_id`, `auditor_id`, `decision`, `report_sha256`, `round`, `schema`, `subject`, `tree_oid`.
fn write_audit_approval_json(
  buf : StringBuilder,
  rec : AuditApprovalRecord,
) -> Unit {
  buf.write_string("{\"approval_id\":")
  buf.write_string(json_string(rec.approval_id))
  buf.write_string(",\"auditor_id\":")
  buf.write_string(json_string(rec.auditor_id))
  buf.write_string(",\"decision\":")
  buf.write_string(json_string(rec.decision.as_str()))
  buf.write_string(",\"report_sha256\":")
  buf.write_string(json_string(rec.report_sha256))
  buf.write_string(",\"round\":")
  buf.write_string(rec.round.to_string())
  buf.write_string(",\"schema\":")
  buf.write_string(json_string(SCHEMA_AUDIT_APPROVAL_V1))
  buf.write_string(",\"subject\":")
  buf.write_string(json_string(rec.subject))
  buf.write_string(",\"tree_oid\":")
  buf.write_string(json_string(rec.tree_oid))
  buf.write_char('}')
}

///|
/// Canonical UTF-8 JSON representation of an `AuditApprovalRecord` (Q01-13).
pub fn AuditApprovalRecord::to_canonical_json(
  self : AuditApprovalRecord,
) -> String {
  let buf = StringBuilder()
  write_audit_approval_json(buf, self)
  buf.to_string()
}

///|
/// Canonical UTF-8 bytes of an `AuditApprovalRecord`.
pub fn AuditApprovalRecord::to_canonical_bytes(
  self : AuditApprovalRecord,
) -> Bytes {
  @utf8.encode(self.to_canonical_json())
}

///|
/// Content-addressed lowercase 64-char SHA-256 hex digest of canonical `AuditApprovalRecord` bytes.
pub fn AuditApprovalRecord::digest_sha256(
  self : AuditApprovalRecord,
) -> String {
  sha256_utf8_hex(self.to_canonical_json())
}

///|
/// Strictly parse an `AuditApprovalRecord` from a JSON object (exact keys, exact schema,
/// exact `AuditDecision` wire string — never substring matching!).
fn parse_audit_approval_from_obj(
  m : Map[String, Json],
) -> Result[AuditApprovalRecord, ReceiptError] {
  if m.length() != 8 {
    return Err(
      InvalidFieldValue(
        field="audit_approval",
        detail="audit_approval must contain exactly 8 canonical keys",
      ),
    )
  }
  let schema = match j_req_string(m, "schema") {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  if schema != SCHEMA_AUDIT_APPROVAL_V1 {
    return Err(
      InvalidFieldValue(
        field="audit_approval.schema",
        detail="expected " + SCHEMA_AUDIT_APPROVAL_V1 + ", got " + schema,
      ),
    )
  }
  let approval_id = match j_req_string(m, "approval_id") {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let auditor_id = match j_req_string(m, "auditor_id") {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let decision_s = match j_req_string(m, "decision") {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let decision = match AuditDecision::parse(decision_s) {
    Ok(d) => d
    Err(e) => return Err(e)
  }
  let report_sha256 = match j_req_string(m, "report_sha256") {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let round = match j_req_int_val(m, "round") {
    Ok(n) => n
    Err(e) => return Err(e)
  }
  let subject = match j_req_string(m, "subject") {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let tree_oid = match j_req_string(m, "tree_oid") {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let rec : AuditApprovalRecord = {
    approval_id,
    subject,
    tree_oid,
    decision,
    auditor_id,
    round,
    report_sha256,
  }
  match rec.validate() {
    Ok(_) => Ok(rec)
    Err(e) => Err(e)
  }
}

///|
/// Parse and strictly validate an `AuditApprovalRecord` from JSON text (Q01-13).
pub fn parse_audit_approval_json(
  raw : String,
) -> Result[AuditApprovalRecord, ReceiptError] {
  let parsed = @json.parse(
    raw,
    reject_duplicate_keys=true,
    preserve_number_repr=true,
  ) catch {
    err => return Err(InvalidJson(err.to_string()))
  }
  match parsed {
    Object(m) => parse_audit_approval_from_obj(m)
    _ => Err(InvalidJson("audit approval record must be a JSON object"))
  }
}

///|
/// Parse and strictly validate an `AuditApprovalRecord` from UTF-8 bytes (Q01-13).
pub fn parse_audit_approval_bytes(
  raw_bytes : Bytes,
) -> Result[AuditApprovalRecord, ReceiptError] {
  let raw_str = @utf8.decode(raw_bytes) catch {
    _ => return Err(InvalidJson("audit approval bytes are not valid UTF-8"))
  }
  parse_audit_approval_json(raw_str)
}

///|
/// Validate and store a canonical `AuditApprovalRecord` in `AttachmentStore` under its
/// content-addressed SHA-256 digest (Q01-13).
pub fn AttachmentStore::store_audit_approval(
  self : AttachmentStore,
  record : AuditApprovalRecord,
) -> Result[AttachmentRef, ReceiptError] {
  match record.validate() {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  Ok(
    self.store_bytes(
      name="audit-approval-" + record.approval_id,
      media_type="application/vnd.silverfire.audit-approval+json",
      record.to_canonical_bytes(),
    ),
  )
}

///|
fn sort_reads_canonical(reads : Array[ReadEntry]) -> Array[ReadEntry] {
  let out : Array[ReadEntry] = []
  for r in reads {
    out.push(r)
  }
  for i = 1; i < out.length(); i = i + 1 {
    let key = out[i]
    let mut j = i - 1
    while j >= 0 &&
          (
            lex_compare_utf8(out[j].path, key.path) > 0 ||
            (
              out[j].path == key.path &&
              lex_compare_utf8(out[j].sha256, key.sha256) > 0
            )
          ) {
      out[j + 1] = out[j]
      j = j - 1
    }
    out[j + 1] = key
  }
  out
}

///|
fn sort_attachments_canonical(
  atts : Array[AttachmentRef],
) -> Array[AttachmentRef] {
  let out : Array[AttachmentRef] = []
  for a in atts {
    out.push(a)
  }
  for i = 1; i < out.length(); i = i + 1 {
    let key = out[i]
    let mut j = i - 1
    while j >= 0 &&
          (
            lex_compare_utf8(out[j].name, key.name) > 0 ||
            (
              out[j].name == key.name &&
              lex_compare_utf8(out[j].sha256, key.sha256) > 0
            )
          ) {
      out[j + 1] = out[j]
      j = j - 1
    }
    out[j + 1] = key
  }
  out
}

///|
fn sort_goal_axioms_canonical(
  goals : Array[GoalAxioms],
) -> Array[GoalAxioms] {
  let out : Array[GoalAxioms] = []
  for g in goals {
    out.push({ goal: g.goal, axioms: sort_strings_lex(g.axioms, dedup=true) })
  }
  for i = 1; i < out.length(); i = i + 1 {
    let key = out[i]
    let mut j = i - 1
    while j >= 0 && lex_compare_utf8(out[j].goal, key.goal) > 0 {
      out[j + 1] = out[j]
      j = j - 1
    }
    out[j + 1] = key
  }
  let merged : Array[GoalAxioms] = []
  for g in out {
    if merged.length() > 0 && merged[merged.length() - 1].goal == g.goal {
      let prev = merged[merged.length() - 1]
      let combined : Array[String] = []
      for a in prev.axioms {
        combined.push(a)
      }
      for a in g.axioms {
        combined.push(a)
      }
      merged[merged.length() - 1] = {
        goal: prev.goal,
        axioms: sort_strings_lex(combined, dedup=true),
      }
    } else {
      merged.push(g)
    }
  }
  merged
}

///|
fn sort_extensions_canonical(
  exts : Array[ExtensionSlot],
) -> Result[Array[ExtensionSlot], ReceiptError] {
  let out : Array[ExtensionSlot] = []
  for e in exts {
    if !e.key.has_prefix("x-") || e.key.length() <= 2 {
      return Err(
        UntypedExtensionSlot(
          key=e.key,
          detail="extension key must start with 'x-' and be non-empty",
        ),
      )
    }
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
  for i = 1; i < out.length(); i = i + 1 {
    let key = out[i]
    let mut j = i - 1
    while j >= 0 && lex_compare_utf8(out[j].key, key.key) > 0 {
      out[j + 1] = out[j]
      j = j - 1
    }
    out[j + 1] = key
  }
  for i = 1; i < out.length(); i = i + 1 {
    if out[i].key == out[i - 1].key {
      return Err(DuplicateExtensionKey(out[i].key))
    }
  }
  Ok(out)
}

///|
fn write_limits_json(buf : StringBuilder, limits : ReceiptLimits) -> Unit {
  // Alphabetical keys: cpu_cores (opt), memory_mb (opt), timeout_s
  buf.write_char('{')
  let mut need_comma = false
  match limits.cpu_cores {
    Some(c) => {
      buf.write_string("\"cpu_cores\":")
      buf.write_string(c.to_string())
      need_comma = true
    }
    None => ()
  }
  match limits.memory_mb {
    Some(m) => {
      if need_comma {
        buf.write_char(',')
      }
      buf.write_string("\"memory_mb\":")
      buf.write_string(m.to_string())
      need_comma = true
    }
    None => ()
  }
  if need_comma {
    buf.write_char(',')
  }
  buf.write_string("\"timeout_s\":")
  buf.write_string(limits.timeout_s.to_string())
  buf.write_char('}')
}

///|
fn write_extension_value_json(
  buf : StringBuilder,
  val : ExtensionValue,
) -> Unit {
  match val {
    ExtString(s) => {
      buf.write_string("{\"type\":\"string\",\"value\":")
      buf.write_string(json_string(s))
      buf.write_char('}')
    }
    ExtInt(n) => {
      buf.write_string("{\"type\":\"int\",\"value\":")
      buf.write_string(n.to_string())
      buf.write_char('}')
    }
    ExtBool(b) => {
      buf.write_string("{\"type\":\"bool\",\"value\":")
      buf.write_string(if b { "true" } else { "false" })
      buf.write_char('}')
    }
    ExtStringArray(arr) => {
      buf.write_string("{\"type\":\"string_array\",\"value\":")
      buf.write_string(json_string_array(arr))
      buf.write_char('}')
    }
  }
}

///|
/// Canonical JSON representation of a `ReceiptV2` body (all keys sorted in
/// strict ASCII/UTF-8 alphabetical order, optionally including `receipt_sha256`).
fn serialize_receipt_v2_json(
  schema : String,
  kind : ReceiptKind,
  result : EvidenceVerdict,
  evidence_level : EvidenceLevel,
  tree : String,
  dirty_count : Int,
  row : String,
  method_name : String,
  backend : String,
  checker_digest : String,
  toolchain_digest : String,
  limits : ReceiptLimits,
  reads : Array[ReadEntry],
  attachments : Array[AttachmentRef],
  per_goal_axioms : Array[GoalAxioms],
  named_assumptions : Array[String],
  issuer : ReceiptIssuer,
  provenance : ReceiptProvenance,
  reference_subject : ReferenceSubject?,
  extensions : Array[ExtensionSlot],
  parent_digests : Array[String],
  gate_binding : GateBinding?,
  run_open_binding : RunOpenBinding?,
  receipt_sha256_opt : String?,
) -> String {
  // Alphabetical top-level key order:
  // attachments, backend, checker_digest, dirty_count, evidence_level, extensions,
  // gate_binding (opt), issuer, kind, limits, method, named_assumptions,
  // parent_digests, per_goal_axioms, provenance, reads, receipt_sha256 (opt),
  // reference_subject (opt), result, row, run_open_binding (opt), schema,
  // toolchain_digest, tree
  let buf = StringBuilder()
  buf.write_string("{\"attachments\":[")
  for i = 0; i < attachments.length(); i = i + 1 {
    if i > 0 {
      buf.write_char(',')
    }
    let a = attachments[i]
    buf.write_string("{\"byte_length\":")
    buf.write_string(a.byte_length.to_string())
    buf.write_string(",\"media_type\":")
    buf.write_string(json_string(a.media_type))
    buf.write_string(",\"name\":")
    buf.write_string(json_string(a.name))
    buf.write_string(",\"sha256\":")
    buf.write_string(json_string(a.sha256))
    buf.write_char('}')
  }
  buf.write_string("],\"backend\":")
  buf.write_string(json_string(backend))
  buf.write_string(",\"checker_digest\":")
  buf.write_string(json_string(checker_digest))
  buf.write_string(",\"dirty_count\":")
  buf.write_string(dirty_count.to_string())
  buf.write_string(",\"evidence_level\":")
  buf.write_string(json_string(evidence_level.as_str()))
  buf.write_string(",\"extensions\":{")
  for i = 0; i < extensions.length(); i = i + 1 {
    if i > 0 {
      buf.write_char(',')
    }
    buf.write_string(json_string(extensions[i].key))
    buf.write_char(':')
    write_extension_value_json(buf, extensions[i].value)
  }
  buf.write_char('}')
  match gate_binding {
    Some(gb) => {
      // Exact alphabetical key order: audit_approval, audit_approval_sha256, evidence_digests, replay_log_sha256
      buf.write_string(",\"gate_binding\":{\"audit_approval\":")
      write_audit_approval_json(buf, gb.audit_approval)
      buf.write_string(",\"audit_approval_sha256\":")
      buf.write_string(json_string(gb.audit_approval_sha256))
      buf.write_string(",\"evidence_digests\":")
      buf.write_string(json_string_array(gb.evidence_digests))
      buf.write_string(",\"replay_log_sha256\":")
      buf.write_string(json_string(gb.replay_log_sha256))
      buf.write_char('}')
    }
    None => ()
  }
  buf.write_string(",\"issuer\":{\"id\":")
  buf.write_string(json_string(issuer.id))
  buf.write_string(",\"role\":")
  buf.write_string(json_string(issuer.role.as_str()))
  buf.write_string("},\"kind\":")
  buf.write_string(json_string(kind.as_str()))
  buf.write_string(",\"limits\":")
  write_limits_json(buf, limits)
  buf.write_string(",\"method\":")
  buf.write_string(json_string(method_name))
  buf.write_string(",\"named_assumptions\":")
  buf.write_string(json_string_array(named_assumptions))
  buf.write_string(",\"parent_digests\":")
  buf.write_string(json_string_array(parent_digests))
  buf.write_string(",\"per_goal_axioms\":[")
  for i = 0; i < per_goal_axioms.length(); i = i + 1 {
    if i > 0 {
      buf.write_char(',')
    }
    let ga = per_goal_axioms[i]
    buf.write_string("{\"axioms\":")
    buf.write_string(json_string_array(ga.axioms))
    buf.write_string(",\"goal\":")
    buf.write_string(json_string(ga.goal))
    buf.write_char('}')
  }
  buf.write_string("],\"provenance\":{\"command\":")
  buf.write_string(json_string_array(provenance.command))
  buf.write_string(",\"exit_code\":")
  buf.write_string(provenance.exit_code.to_string())
  buf.write_string(",\"finished_at\":")
  buf.write_string(json_string(provenance.finished_at))
  buf.write_string(",\"host\":")
  buf.write_string(json_string(provenance.host))
  buf.write_string(",\"started_at\":")
  buf.write_string(json_string(provenance.started_at))
  buf.write_string(",\"tool\":")
  buf.write_string(json_string(provenance.tool))
  buf.write_string("},\"reads\":[")
  for i = 0; i < reads.length(); i = i + 1 {
    if i > 0 {
      buf.write_char(',')
    }
    buf.write_string("{\"path\":")
    buf.write_string(json_string(reads[i].path))
    buf.write_string(",\"sha256\":")
    buf.write_string(json_string(reads[i].sha256))
    buf.write_char('}')
  }
  buf.write_char(']')
  match receipt_sha256_opt {
    Some(d) => {
      buf.write_string(",\"receipt_sha256\":")
      buf.write_string(json_string(d))
    }
    None => ()
  }
  match reference_subject {
    Some(rs) => {
      buf.write_string(",\"reference_subject\":{\"artifact_id\":")
      buf.write_string(json_string(rs.artifact_id))
      buf.write_string(",\"kind\":")
      buf.write_string(json_string(rs.kind))
      buf.write_string(",\"sha256\":")
      buf.write_string(json_string(rs.sha256))
      buf.write_char('}')
    }
    None => ()
  }
  buf.write_string(",\"result\":")
  buf.write_string(json_string(result.as_str()))
  buf.write_string(",\"row\":")
  buf.write_string(json_string(row))
  match run_open_binding {
    Some(ro) => {
      buf.write_string(",\"run_open_binding\":{\"budget\":")
      buf.write_string(json_string(ro.budget))
      buf.write_string(",\"claim\":")
      buf.write_string(json_string(ro.claim))
      buf.write_string(",\"min_requirements_sha256\":")
      buf.write_string(json_string(ro.min_requirements_sha256))
      buf.write_string(",\"target\":")
      buf.write_string(json_string(ro.target))
      buf.write_char('}')
    }
    None => ()
  }
  buf.write_string(",\"schema\":")
  buf.write_string(json_string(schema))
  buf.write_string(",\"toolchain_digest\":")
  buf.write_string(json_string(toolchain_digest))
  buf.write_string(",\"tree\":")
  buf.write_string(json_string(tree))
  buf.write_char('}')
  buf.to_string()
}

///|
/// Validate all structural fields of a `silverfire-evidence/2` receipt.
fn validate_receipt_v2_fields(
  schema : String,
  kind : ReceiptKind,
  tree : String,
  dirty_count : Int,
  row : String,
  method_name : String,
  backend : String,
  checker_digest : String,
  toolchain_digest : String,
  limits : ReceiptLimits,
  reads : Array[ReadEntry],
  attachments : Array[AttachmentRef],
  per_goal_axioms : Array[GoalAxioms],
  issuer : ReceiptIssuer,
  provenance : ReceiptProvenance,
  reference_subject : ReferenceSubject?,
  parent_digests : Array[String],
  gate_binding : GateBinding?,
  run_open_binding : RunOpenBinding?,
) -> Result[Unit, ReceiptError] {
  if schema != SCHEMA_EVIDENCE_V2 {
    return Err(InvalidReceiptSchema(schema))
  }
  if !is_valid_tree_sha(tree) {
    return Err(
      InvalidFieldValue(
        field="tree",
        detail="must be 40-char or 64-char lowercase hex git tree sha",
      ),
    )
  }
  if dirty_count < 0 {
    return Err(
      InvalidFieldValue(field="dirty_count", detail="must be non-negative"),
    )
  }
  if row.length() == 0 {
    return Err(MissingRequiredField("row"))
  }
  if method_name.length() == 0 {
    return Err(MissingRequiredField("method"))
  }
  if backend.length() == 0 {
    return Err(MissingRequiredField("backend"))
  }
  if !is_valid_sha256_digest(checker_digest) {
    return Err(
      InvalidFieldValue(
        field="checker_digest",
        detail="invalid sha256 digest: " + checker_digest,
      ),
    )
  }
  if !is_valid_sha256_digest(toolchain_digest) {
    return Err(
      InvalidFieldValue(
        field="toolchain_digest",
        detail="invalid sha256 digest: " + toolchain_digest,
      ),
    )
  }
  if limits.timeout_s < 1 {
    return Err(
      InvalidFieldValue(field="limits.timeout_s", detail="must be >= 1"),
    )
  }
  match limits.memory_mb {
    Some(m) =>
      if m < 1 {
        return Err(
          InvalidFieldValue(field="limits.memory_mb", detail="must be >= 1"),
        )
      }
    None => ()
  }
  match limits.cpu_cores {
    Some(c) =>
      if c < 1 {
        return Err(
          InvalidFieldValue(field="limits.cpu_cores", detail="must be >= 1"),
        )
      }
    None => ()
  }
  if issuer.id.length() == 0 {
    return Err(MissingRequiredField("issuer.id"))
  }
  if provenance.started_at.length() == 0 {
    return Err(MissingRequiredField("provenance.started_at"))
  }
  if provenance.finished_at.length() == 0 {
    return Err(MissingRequiredField("provenance.finished_at"))
  }
  if provenance.tool.length() == 0 {
    return Err(MissingRequiredField("provenance.tool"))
  }
  for r in reads {
    if r.path.length() == 0 {
      return Err(
        InvalidFieldValue(field="reads.path", detail="read path must be non-empty"),
      )
    }
    if !is_raw_sha256_hex(extract_sha256_hex(r.sha256)) {
      return Err(
        InvalidFieldValue(
          field="reads.sha256",
          detail="invalid sha256 for read " + r.path,
        ),
      )
    }
  }
  for a in attachments {
    if a.name.length() == 0 {
      return Err(
        InvalidFieldValue(
          field="attachments.name",
          detail="attachment name must be non-empty",
        ),
      )
    }
    if a.media_type.length() == 0 {
      return Err(
        InvalidFieldValue(
          field="attachments.media_type",
          detail="attachment media_type must be non-empty",
        ),
      )
    }
    if a.byte_length < 0 {
      return Err(
        InvalidFieldValue(
          field="attachments.byte_length",
          detail="attachment byte_length must be >= 0",
        ),
      )
    }
    if !is_raw_sha256_hex(extract_sha256_hex(a.sha256)) {
      return Err(
        InvalidFieldValue(
          field="attachments.sha256",
          detail="invalid sha256 for attachment " + a.name,
        ),
      )
    }
  }
  for ga in per_goal_axioms {
    if ga.goal.length() == 0 {
      return Err(
        InvalidFieldValue(
          field="per_goal_axioms.goal",
          detail="goal name must be non-empty",
        ),
      )
    }
    for ax in ga.axioms {
      if ax.length() == 0 {
        return Err(
          InvalidFieldValue(
            field="per_goal_axioms.axioms",
            detail="axiom name must be non-empty",
          ),
        )
      }
    }
  }
  match reference_subject {
    Some(rs) => {
      if rs.artifact_id.length() == 0 ||
        rs.kind.length() == 0 ||
        !is_raw_sha256_hex(extract_sha256_hex(rs.sha256)) {
        return Err(
          MalformedReferenceSubject(
            "reference_subject requires non-empty artifact_id, kind, and valid sha256",
          ),
        )
      }
    }
    None => ()
  }
  for p in parent_digests {
    if !is_raw_sha256_hex(extract_sha256_hex(p)) {
      return Err(
        InvalidParentChain("parent digest is not valid sha256: " + p),
      )
    }
  }
  match kind {
    Evidence => {
      if parent_digests.length() != 0 {
        return Err(
          InvalidParentChain("evidence receipt must not carry parent_digests"),
        )
      }
      if !(gate_binding is None) {
        return Err(
          InvalidFieldValue(
            field="gate_binding",
            detail="evidence receipt must not carry gate_binding",
          ),
        )
      }
      if !(run_open_binding is None) {
        return Err(
          InvalidFieldValue(
            field="run_open_binding",
            detail="evidence receipt must not carry run_open_binding",
          ),
        )
      }
    }
    Gate => {
      if dirty_count != 0 {
        return Err(
          GateIssuanceRejected("gate receipt requires clean tree (dirty_count == 0)"),
        )
      }
      if parent_digests.length() != 1 {
        return Err(
          InvalidParentChain(
            "gate receipt requires exactly 1 parent digest, got " +
            parent_digests.length().to_string(),
          ),
        )
      }
      if !(run_open_binding is None) {
        return Err(
          InvalidFieldValue(
            field="run_open_binding",
            detail="gate receipt must not carry run_open_binding",
          ),
        )
      }
      match gate_binding {
        None => return Err(MissingRequiredField("gate_binding"))
        Some(gb) => {
          if gb.evidence_digests.length() == 0 {
            return Err(
              InvalidFieldValue(
                field="gate_binding.evidence_digests",
                detail="gate must bind at least one evidence receipt digest",
              ),
            )
          }
          for i = 0; i < gb.evidence_digests.length(); i = i + 1 {
            let d = gb.evidence_digests[i]
            if !is_raw_sha256_hex(extract_sha256_hex(d)) {
              return Err(
                InvalidFieldValue(
                  field="gate_binding.evidence_digests",
                  detail="invalid evidence sha256: " + d,
                ),
              )
            }
            if i > 0 && lex_compare_utf8(gb.evidence_digests[i - 1], d) > 0 {
              return Err(
                InvalidFieldValue(
                  field="gate_binding.evidence_digests",
                  detail="evidence_digests must be sorted in ascending lexicographic order",
                ),
              )
            }
          }
          if !is_raw_sha256_hex(extract_sha256_hex(gb.replay_log_sha256)) {
            return Err(
              InvalidFieldValue(
                field="gate_binding.replay_log_sha256",
                detail="invalid replay_log_sha256",
              ),
            )
          }
          match gb.audit_approval.validate() {
            Ok(_) => ()
            Err(e) => return Err(e)
          }
          if gb.audit_approval.decision != Approved {
            return Err(
              AuditApprovalRejected(
                "gate receipt requires exact AuditDecision::Approved, got " +
                gb.audit_approval.decision.as_str(),
              ),
            )
          }
          if gb.audit_approval.subject != row {
            return Err(
              AuditApprovalMismatch(
                field="subject",
                expected=row,
                actual=gb.audit_approval.subject,
              ),
            )
          }
          if gb.audit_approval.tree_oid != tree {
            return Err(
              AuditApprovalMismatch(
                field="tree_oid",
                expected=tree,
                actual=gb.audit_approval.tree_oid,
              ),
            )
          }
          let expected_approval_sha = gb.audit_approval.digest_sha256()
          let declared_approval_sha = extract_sha256_hex(
            gb.audit_approval_sha256,
          )
          if !is_raw_sha256_hex(declared_approval_sha) ||
            !constant_time_eq_bytes(
              @utf8.encode(expected_approval_sha),
              @utf8.encode(declared_approval_sha),
            ) {
            return Err(
              AuditApprovalMismatch(
                field="audit_approval_sha256",
                expected=expected_approval_sha,
                actual=gb.audit_approval_sha256,
              ),
            )
          }
        }
      }
    }
    RunOpen => {
      if dirty_count != 0 {
        return Err(
          GateIssuanceRejected(
            "run-open receipt requires clean tree (dirty_count == 0)",
          ),
        )
      }
      if parent_digests.length() != 0 {
        return Err(
          InvalidParentChain(
            "run-open is the sole parentless root and must have 0 parent_digests",
          ),
        )
      }
      if !(gate_binding is None) {
        return Err(
          InvalidFieldValue(
            field="gate_binding",
            detail="run-open receipt must not carry gate_binding",
          ),
        )
      }
      match run_open_binding {
        None => return Err(MissingRequiredField("run_open_binding"))
        Some(ro) => {
          if ro.target.length() == 0 ||
            ro.claim.length() == 0 ||
            ro.budget.length() == 0 {
            return Err(
              InvalidFieldValue(
                field="run_open_binding",
                detail="target, claim, and budget must be non-empty",
              ),
            )
          }
          if !is_raw_sha256_hex(extract_sha256_hex(ro.min_requirements_sha256)) {
            return Err(
              InvalidFieldValue(
                field="run_open_binding.min_requirements_sha256",
                detail="invalid sha256",
              ),
            )
          }
        }
      }
    }
  }
  Ok(())
}

///|
/// Construct and validate an immutable `silverfire-evidence/2` Receipt,
/// canonically sorting sets and computing its SHA-256 self-digest (Q01-01..Q01-06).
pub fn ReceiptV2::create(
  kind~ : ReceiptKind,
  result~ : EvidenceVerdict,
  evidence_level~ : EvidenceLevel,
  tree~ : String,
  dirty_count~ : Int,
  row~ : String,
  method_name~ : String,
  backend~ : String,
  checker_digest~ : String,
  toolchain_digest~ : String,
  limits~ : ReceiptLimits,
  reads~ : Array[ReadEntry],
  attachments~ : Array[AttachmentRef],
  per_goal_axioms~ : Array[GoalAxioms],
  named_assumptions~ : Array[String],
  issuer~ : ReceiptIssuer,
  provenance~ : ReceiptProvenance,
  reference_subject? : ReferenceSubject? = None,
  extensions? : Array[ExtensionSlot] = [],
  parent_digests? : Array[String] = [],
  gate_binding? : GateBinding? = None,
  run_open_binding? : RunOpenBinding? = None,
) -> Result[ReceiptV2, ReceiptError] {
  let canon_reads = sort_reads_canonical(reads)
  let canon_atts = sort_attachments_canonical(attachments)
  let canon_axioms = sort_goal_axioms_canonical(per_goal_axioms)
  let canon_assumptions = sort_strings_lex(named_assumptions, dedup=true)
  let canon_exts = match sort_extensions_canonical(extensions) {
    Ok(e) => e
    Err(err) => return Err(err)
  }
  let canon_parents : Array[String] = []
  for p in parent_digests {
    canon_parents.push(extract_sha256_hex(p))
  }
  let canon_gate_binding = match gate_binding {
    None => None
    Some(gb) => {
      let raw_evs : Array[String] = []
      for d in gb.evidence_digests {
        raw_evs.push(extract_sha256_hex(d))
      }
      Some({
        evidence_digests: sort_strings_lex(raw_evs, dedup=true),
        replay_log_sha256: extract_sha256_hex(gb.replay_log_sha256),
        audit_approval: gb.audit_approval,
        audit_approval_sha256: extract_sha256_hex(gb.audit_approval_sha256),
      })
    }
  }
  let canon_prov_cmd : Array[String] = []
  for c in provenance.command {
    canon_prov_cmd.push(c)
  }
  let canon_prov : ReceiptProvenance = {
    started_at: provenance.started_at,
    finished_at: provenance.finished_at,
    exit_code: provenance.exit_code,
    tool: provenance.tool,
    command: canon_prov_cmd,
    host: provenance.host,
  }
  match
    validate_receipt_v2_fields(
      SCHEMA_EVIDENCE_V2,
      kind,
      tree,
      dirty_count,
      row,
      method_name,
      backend,
      checker_digest,
      toolchain_digest,
      limits,
      canon_reads,
      canon_atts,
      canon_axioms,
      issuer,
      canon_prov,
      reference_subject,
      canon_parents,
      canon_gate_binding,
      run_open_binding,
    ) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let body = serialize_receipt_v2_json(
    SCHEMA_EVIDENCE_V2,
    kind,
    result,
    evidence_level,
    tree,
    dirty_count,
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
    canon_prov,
    reference_subject,
    canon_exts,
    canon_parents,
    canon_gate_binding,
    run_open_binding,
    None,
  )
  let digest = sha256_utf8_hex(body)
  Ok({
    schema: SCHEMA_EVIDENCE_V2,
    kind,
    result,
    evidence_level,
    tree,
    dirty_count,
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
    provenance: canon_prov,
    reference_subject,
    extensions: canon_exts,
    parent_digests: canon_parents,
    gate_binding: canon_gate_binding,
    run_open_binding,
    receipt_sha256: digest,
  })
}

///|
/// Canonical JSON body (without `receipt_sha256`) whose UTF-8 SHA-256 equals `receipt_sha256`.
pub fn ReceiptV2::to_canonical_body_json(self : ReceiptV2) -> String {
  serialize_receipt_v2_json(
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
    self.reference_subject,
    self.extensions,
    self.parent_digests,
    self.gate_binding,
    self.run_open_binding,
    None,
  )
}

///|
/// Canonical JSON envelope including `receipt_sha256` (Q01-01, Q01-05).
pub fn ReceiptV2::to_canonical_json(self : ReceiptV2) -> String {
  serialize_receipt_v2_json(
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
    self.reference_subject,
    self.extensions,
    self.parent_digests,
    self.gate_binding,
    self.run_open_binding,
    Some(self.receipt_sha256),
  )
}

///|
/// Canonical UTF-8 wire bytes of this `silverfire-evidence/2` Receipt (Q01-01).
pub fn ReceiptV2::to_canonical_bytes(self : ReceiptV2) -> Bytes {
  @utf8.encode(self.to_canonical_json())
}

///|
/// Recompute and verify this receipt's canonical SHA-256 self-digest (Q01-08).
pub fn ReceiptV2::verify_self_digest(
  self : ReceiptV2,
) -> Result[Unit, ReceiptError] {
  let expected = sha256_utf8_hex(self.to_canonical_body_json())
  if !constant_time_eq_bytes(
      @utf8.encode(expected),
      @utf8.encode(self.receipt_sha256),
    ) {
    return Err(
      ReceiptSelfDigestMismatch(expected~, actual=self.receipt_sha256),
    )
  }
  Ok(())
}

///|
/// Strict integer parser from preserved JSON decimal representation (rejects floats/overflow).
fn parse_json_int_repr(
  raw : String,
  field : String,
) -> Result[Int, ReceiptError] {
  if raw.length() == 0 {
    return Err(InvalidFieldValue(field~, detail="empty integer"))
  }
  let mut start = 0
  let mut neg = false
  if raw.code_unit_at(0).to_int() == 45 {
    neg = true
    start = 1
    if raw.length() == 1 {
      return Err(InvalidFieldValue(field~, detail="dangling minus sign"))
    }
  }
  let mut acc : Int64 = 0L
  for i = start; i < raw.length(); i = i + 1 {
    let d = raw.code_unit_at(i).to_int() - 48
    if d < 0 || d > 9 {
      return Err(
        InvalidFieldValue(field~, detail="expected integer, got " + raw),
      )
    }
    acc = acc * 10L + d.to_int64()
    if !neg && acc > 2147483647L {
      return Err(InvalidFieldValue(field~, detail="integer overflow: " + raw))
    }
    if neg && acc > 2147483648L {
      return Err(InvalidFieldValue(field~, detail="integer underflow: " + raw))
    }
  }
  if neg {
    Ok((-acc).to_int())
  } else {
    Ok(acc.to_int())
  }
}

///|
fn j_req_string(
  obj : Map[String, Json],
  key : String,
) -> Result[String, ReceiptError] {
  match obj.get(key) {
    None => Err(MissingRequiredField(key))
    Some(String(s)) => Ok(s)
    Some(_) => Err(InvalidFieldValue(field=key, detail="expected string"))
  }
}

///|
fn j_req_int_val(
  obj : Map[String, Json],
  key : String,
) -> Result[Int, ReceiptError] {
  match obj.get(key) {
    None => Err(MissingRequiredField(key))
    Some(Number(_, repr=Some(raw))) => parse_json_int_repr(raw, key)
    Some(_) => Err(InvalidFieldValue(field=key, detail="expected integer"))
  }
}

///|
fn j_opt_int_val(
  obj : Map[String, Json],
  key : String,
) -> Result[Int?, ReceiptError] {
  match obj.get(key) {
    None | Some(Null) => Ok(None)
    Some(Number(_, repr=Some(raw))) =>
      match parse_json_int_repr(raw, key) {
        Ok(v) => Ok(Some(v))
        Err(e) => Err(e)
      }
    Some(_) => Err(InvalidFieldValue(field=key, detail="expected integer"))
  }
}

///|
fn j_req_string_array(
  obj : Map[String, Json],
  key : String,
) -> Result[Array[String], ReceiptError] {
  match obj.get(key) {
    None => Err(MissingRequiredField(key))
    Some(Array(items)) => {
      let out : Array[String] = []
      for item in items {
        match item {
          String(s) => out.push(s)
          _ =>
            return Err(
              InvalidFieldValue(field=key, detail="expected array of strings"),
            )
        }
      }
      Ok(out)
    }
    Some(_) => Err(InvalidFieldValue(field=key, detail="expected array"))
  }
}

///|
fn parse_issuer_from_obj(
  root : Map[String, Json],
) -> Result[ReceiptIssuer, ReceiptError] {
  let obj = match root.get("issuer") {
    None => return Err(MissingRequiredField("issuer"))
    Some(Object(m)) => m
    Some(_) =>
      return Err(InvalidFieldValue(field="issuer", detail="expected object"))
  }
  if obj.length() != 2 {
    return Err(
      InvalidFieldValue(
        field="issuer",
        detail="issuer object must contain exactly 'id' and 'role'",
      ),
    )
  }
  let id = match j_req_string(obj, "id") {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let role_s = match j_req_string(obj, "role") {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let role = match IssuerRole::parse(role_s) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  if id.length() == 0 {
    return Err(MissingRequiredField("issuer.id"))
  }
  Ok({ id, role })
}

///|
/// Outer authentication header parsed strictly BEFORE reading payload fields
/// (`result`, `evidence_level`, `reads`, `axioms`, etc.) for Q01-07 & Q01-08.
#derive(Eq, Debug)
pub(all) struct UnverifiedReceiptHeader {
  schema : String
  kind : ReceiptKind
  issuer : ReceiptIssuer
  claimed_receipt_sha256 : String
}

///|
/// Serialize an arbitrary parsed JSON AST in canonical UTF-8 lexicographic key order
/// without interpreting any domain payload fields (`result`, `evidence_level`, etc.).
fn write_canonical_json_value(buf : StringBuilder, val : Json) -> Unit {
  match val {
    Null => buf.write_string("null")
    True => buf.write_string("true")
    False => buf.write_string("false")
    String(s) => buf.write_string(json_string(s))
    Number(d, repr~) =>
      match repr {
        Some(raw) => buf.write_string(raw)
        None => buf.write_string(d.to_string())
      }
    Array(items) => {
      buf.write_char('[')
      for i = 0; i < items.length(); i = i + 1 {
        if i > 0 {
          buf.write_char(',')
        }
        write_canonical_json_value(buf, items[i])
      }
      buf.write_char(']')
    }
    Object(m) => {
      let keys : Array[String] = []
      for k, _ in m {
        keys.push(k)
      }
      let sorted_keys = sort_strings_lex(keys)
      buf.write_char('{')
      for i = 0; i < sorted_keys.length(); i = i + 1 {
        if i > 0 {
          buf.write_char(',')
        }
        let k = sorted_keys[i]
        buf.write_string(json_string(k))
        buf.write_char(':')
        match m.get(k) {
          Some(v) => write_canonical_json_value(buf, v)
          None => buf.write_string("null")
        }
      }
      buf.write_char('}')
    }
  }
}

///|
/// Produce canonical receipt body JSON directly from the raw parsed JSON object
/// by omitting ONLY top-level `receipt_sha256` and sorting object keys in UTF-8
/// byte order — zero interpretation of `result`, `evidence_level`, or other payload fields.
fn canonicalize_receipt_body_from_root(root : Map[String, Json]) -> String {
  let keys : Array[String] = []
  for k, _ in root {
    if k != "receipt_sha256" {
      keys.push(k)
    }
  }
  let sorted_keys = sort_strings_lex(keys)
  let buf = StringBuilder()
  buf.write_char('{')
  for i = 0; i < sorted_keys.length(); i = i + 1 {
    if i > 0 {
      buf.write_char(',')
    }
    let k = sorted_keys[i]
    buf.write_string(json_string(k))
    buf.write_char(':')
    match root.get(k) {
      Some(v) => write_canonical_json_value(buf, v)
      None => buf.write_string("null")
    }
  }
  buf.write_char('}')
  buf.to_string()
}

///|
/// Extract ONLY the outer authentication header (`schema`, `kind`, `issuer`, `receipt_sha256`)
/// from a parsed JSON root without touching payload fields (`result`, `evidence_level`, etc.).
fn extract_structural_header_from_root(
  root : Map[String, Json],
) -> Result[UnverifiedReceiptHeader, ReceiptError] {
  let schema = match j_req_string(root, "schema") {
    Ok(s) => s
    Err(_) => return Err(InvalidReceiptSchema("<missing>"))
  }
  if schema != SCHEMA_EVIDENCE_V2 {
    return Err(InvalidReceiptSchema(schema))
  }
  let kind_s = match j_req_string(root, "kind") {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let kind = match ReceiptKind::parse(kind_s) {
    Ok(k) => k
    Err(e) => return Err(e)
  }
  let issuer = match parse_issuer_from_obj(root) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  let claimed_receipt_sha256 = match j_req_string(root, "receipt_sha256") {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  Ok({ schema, kind, issuer, claimed_receipt_sha256 })
}

///|
/// Parse raw JSON text into `(root, UnverifiedReceiptHeader)` without interpreting payload fields.
fn parse_structural_receipt_json(
  raw_str : String,
) -> Result[(Map[String, Json], UnverifiedReceiptHeader), ReceiptError] {
  let parsed = @json.parse(
    raw_str,
    reject_duplicate_keys=true,
    preserve_number_repr=true,
  ) catch {
    err => return Err(InvalidJson(err.to_string()))
  }
  let root = match parsed {
    Object(m) => m
    _ => return Err(InvalidJson("receipt root must be a JSON object"))
  }
  let header = match extract_structural_header_from_root(root) {
    Ok(h) => h
    Err(e) => return Err(e)
  }
  Ok((root, header))
}

///|
/// Parse raw UTF-8 receipt bytes into `(root, UnverifiedReceiptHeader)` without
/// interpreting payload fields (`result`, `evidence_level`, etc.).
fn parse_structural_receipt_bytes(
  raw_bytes : Bytes,
) -> Result[(Map[String, Json], UnverifiedReceiptHeader), ReceiptError] {
  let raw_str = @utf8.decode(raw_bytes) catch {
    _ => return Err(InvalidJson("receipt bytes are not valid UTF-8"))
  }
  parse_structural_receipt_json(raw_str)
}

///|
/// Verify the canonical `receipt_sha256` self-digest directly over the raw structural
/// JSON body strictly BEFORE decoding `result`, `evidence_level`, or any other payload field.
fn verify_structural_self_digest(
  root : Map[String, Json],
  claimed_sha : String,
) -> Result[String, ReceiptError] {
  let body = canonicalize_receipt_body_from_root(root)
  let recomputed = sha256_utf8_hex(body)
  if !is_raw_sha256_hex(claimed_sha) ||
    !constant_time_eq_bytes(
      @utf8.encode(recomputed),
      @utf8.encode(claimed_sha),
    ) {
    return Err(
      ReceiptSelfDigestMismatch(expected=recomputed, actual=claimed_sha),
    )
  }
  Ok(recomputed)
}

///|
/// Extract ONLY declared `reads` entries structurally prior to payload decoding (Q01-08).
fn extract_structural_reads(
  root : Map[String, Json],
) -> Result[Array[ReadEntry], ReceiptError] {
  let reads : Array[ReadEntry] = []
  match root.get("reads") {
    None => return Err(MissingRequiredField("reads"))
    Some(Array(items)) =>
      for item in items {
        match item {
          Object(m) => {
            let p = match j_req_string(m, "path") {
              Ok(s) => s
              Err(e) => return Err(e)
            }
            let h = match j_req_string(m, "sha256") {
              Ok(s) => s
              Err(e) => return Err(e)
            }
            reads.push({ path: p, sha256: h })
          }
          _ =>
            return Err(
              InvalidFieldValue(field="reads", detail="each read must be object"),
            )
        }
      }
    Some(_) =>
      return Err(InvalidFieldValue(field="reads", detail="expected array"))
  }
  Ok(reads)
}

///|
/// Extract ONLY declared `attachments` refs structurally prior to payload decoding (Q01-02, Q01-08).
fn extract_structural_attachments(
  root : Map[String, Json],
) -> Result[Array[AttachmentRef], ReceiptError] {
  let attachments : Array[AttachmentRef] = []
  match root.get("attachments") {
    None => return Err(MissingRequiredField("attachments"))
    Some(Array(items)) =>
      for item in items {
        match item {
          Object(m) => {
            let name = match j_req_string(m, "name") {
              Ok(s) => s
              Err(e) => return Err(e)
            }
            let media_type = match j_req_string(m, "media_type") {
              Ok(s) => s
              Err(e) => return Err(e)
            }
            let sha256 = match j_req_string(m, "sha256") {
              Ok(s) => s
              Err(e) => return Err(e)
            }
            let byte_length = match j_req_int_val(m, "byte_length") {
              Ok(n) => n
              Err(e) => return Err(e)
            }
            attachments.push({ name, media_type, sha256, byte_length })
          }
          _ =>
            return Err(
              InvalidFieldValue(
                field="attachments",
                detail="each attachment must be object",
              ),
            )
        }
      }
    Some(_) =>
      return Err(
        InvalidFieldValue(field="attachments", detail="expected array"),
      )
  }
  Ok(attachments)
}

///|
/// Extract ONLY `gate_binding.replay_log_sha256` structurally for `Gate` receipts
/// prior to payload decoding (Q01-08).
fn extract_structural_gate_replay_sha(
  root : Map[String, Json],
) -> Result[String, ReceiptError] {
  match root.get("gate_binding") {
    None | Some(Null) => Err(MissingRequiredField("gate_binding"))
    Some(Object(m)) => j_req_string(m, "replay_log_sha256")
    Some(_) =>
      Err(InvalidFieldValue(field="gate_binding", detail="expected object"))
  }
}

///|
/// Extract ONLY `gate_binding.audit_approval_sha256` structurally for `Gate` receipts
/// prior to payload decoding (Q01-08, Q01-13).
fn extract_structural_gate_approval_sha(
  root : Map[String, Json],
) -> Result[String, ReceiptError] {
  match root.get("gate_binding") {
    None | Some(Null) => Err(MissingRequiredField("gate_binding"))
    Some(Object(m)) => j_req_string(m, "audit_approval_sha256")
    Some(_) =>
      Err(InvalidFieldValue(field="gate_binding", detail="expected object"))
  }
}

///|
/// Parse ONLY the outer authentication header (`schema`, `kind`, `issuer`, `receipt_sha256`)
/// from raw receipt bytes without reading or trusting `result` or `evidence_level` (Q01-07).
pub fn parse_unverified_receipt_header(
  raw_bytes : Bytes,
) -> Result[UnverifiedReceiptHeader, ReceiptError] {
  match parse_structural_receipt_bytes(raw_bytes) {
    Ok((_, header)) => Ok(header)
    Err(e) => Err(e)
  }
}

///|
/// Decode and strictly validate payload fields of a `silverfire-evidence/2` receipt
/// AFTER structural header extraction and digest verification have already succeeded.
fn decode_receipt_v2_from_verified_root(
  root : Map[String, Json],
  header : UnverifiedReceiptHeader,
) -> Result[ReceiptV2, ReceiptError] {
  let schema = header.schema
  let kind = header.kind
  let issuer = header.issuer
  let claimed_sha = header.claimed_receipt_sha256
  // Q01-04 negative control: reject legacy boolean allow_assumptions flag unconditionally
  if root.contains("allow_assumptions") {
    return Err(ForbiddenAllowAssumptionsFlag)
  }
  // Q01-10: closed 10-word result (decoded ONLY after digest checks!)
  let result_s = match j_req_string(root, "result") {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let result = match parse_evidence_verdict_v2(result_s) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let level_s = match j_req_string(root, "evidence_level") {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let evidence_level = match EvidenceLevel::parse(level_s) {
    Ok(l) => l
    Err(e) => return Err(e)
  }
  let tree = match j_req_string(root, "tree") {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let dirty_count = match j_req_int_val(root, "dirty_count") {
    Ok(n) => n
    Err(e) => return Err(e)
  }
  let row = match j_req_string(root, "row") {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let method_name = match j_req_string(root, "method") {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let backend = match j_req_string(root, "backend") {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let checker_digest = match j_req_string(root, "checker_digest") {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let toolchain_digest = match j_req_string(root, "toolchain_digest") {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let limits_obj = match root.get("limits") {
    None => return Err(MissingRequiredField("limits"))
    Some(Object(m)) => m
    Some(_) =>
      return Err(InvalidFieldValue(field="limits", detail="expected object"))
  }
  let timeout_s = match j_req_int_val(limits_obj, "timeout_s") {
    Ok(n) => n
    Err(e) => return Err(e)
  }
  let memory_mb = match j_opt_int_val(limits_obj, "memory_mb") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let cpu_cores = match j_opt_int_val(limits_obj, "cpu_cores") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let limits : ReceiptLimits = { timeout_s, memory_mb, cpu_cores }
  // Q01-04: reads array with sha256 (required)
  let reads = match extract_structural_reads(root) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  // Q01-02: attachments
  let attachments = match extract_structural_attachments(root) {
    Ok(a) => a
    Err(e) => return Err(e)
  }
  // Q01-04: per_goal_axioms
  let per_goal_axioms : Array[GoalAxioms] = []
  match root.get("per_goal_axioms") {
    None => return Err(MissingRequiredField("per_goal_axioms"))
    Some(Array(items)) =>
      for item in items {
        match item {
          Object(m) => {
            let goal = match j_req_string(m, "goal") {
              Ok(s) => s
              Err(e) => return Err(e)
            }
            let axioms = match j_req_string_array(m, "axioms") {
              Ok(a) => a
              Err(e) => return Err(e)
            }
            per_goal_axioms.push({ goal, axioms })
          }
          _ =>
            return Err(
              InvalidFieldValue(
                field="per_goal_axioms",
                detail="each entry must be object",
              ),
            )
        }
      }
    Some(_) =>
      return Err(
        InvalidFieldValue(field="per_goal_axioms", detail="expected array"),
      )
  }
  let named_assumptions = match j_req_string_array(root, "named_assumptions") {
    Ok(a) => a
    Err(e) => return Err(e)
  }
  let prov_obj = match root.get("provenance") {
    None => return Err(MissingRequiredField("provenance"))
    Some(Object(m)) => m
    Some(_) =>
      return Err(
        InvalidFieldValue(field="provenance", detail="expected object"),
      )
  }
  let started_at = match j_req_string(prov_obj, "started_at") {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let finished_at = match j_req_string(prov_obj, "finished_at") {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let exit_code = match j_req_int_val(prov_obj, "exit_code") {
    Ok(n) => n
    Err(e) => return Err(e)
  }
  let tool = match j_req_string(prov_obj, "tool") {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let command = match j_req_string_array(prov_obj, "command") {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  let host = match j_req_string(prov_obj, "host") {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let provenance : ReceiptProvenance = {
    started_at,
    finished_at,
    exit_code,
    tool,
    command,
    host,
  }
  // Q01-05: optional reference_subject
  let reference_subject : ReferenceSubject? = match
    root.get("reference_subject") {
    None | Some(Null) => None
    Some(Object(m)) => {
      if m.length() != 3 {
        return Err(
          MalformedReferenceSubject(
            "reference_subject must contain exactly artifact_id, kind, and sha256",
          ),
        )
      }
      let artifact_id = match j_req_string(m, "artifact_id") {
        Ok(s) => s
        Err(_) =>
          return Err(
            MalformedReferenceSubject("missing or non-string artifact_id"),
          )
      }
      let sha256 = match j_req_string(m, "sha256") {
        Ok(s) => s
        Err(_) =>
          return Err(MalformedReferenceSubject("missing or non-string sha256"))
      }
      let rs_kind = match j_req_string(m, "kind") {
        Ok(s) => s
        Err(_) =>
          return Err(MalformedReferenceSubject("missing or non-string kind"))
      }
      Some({ artifact_id, sha256, kind: rs_kind })
    }
    Some(_) =>
      return Err(
        MalformedReferenceSubject("reference_subject must be object or null"),
      )
  }
  // Q01-05: strictly typed x-* extension slots (rejects untyped blobs!)
  let extensions : Array[ExtensionSlot] = []
  match root.get("extensions") {
    None => ()
    Some(Object(m)) =>
      for k, v in m {
        if !k.has_prefix("x-") || k.length() <= 2 {
          return Err(
            UntypedExtensionSlot(
              key=k,
              detail="extension key must start with 'x-'",
            ),
          )
        }
        let slot_obj = match v {
          Object(sm) => sm
          _ =>
            return Err(
              UntypedExtensionSlot(
                key=k,
                detail="extension slot must be typed object {\"type\":...,\"value\":...}",
              ),
            )
        }
        if slot_obj.length() != 2 {
          return Err(
            UntypedExtensionSlot(
              key=k,
              detail="extension slot must have exactly 'type' and 'value' keys",
            ),
          )
        }
        let ty = match j_req_string(slot_obj, "type") {
          Ok(s) => s
          Err(_) =>
            return Err(
              UntypedExtensionSlot(key=k, detail="missing string 'type' tag"),
            )
        }
        let ext_val : ExtensionValue = match ty {
          "string" =>
            match slot_obj.get("value") {
              Some(String(s)) => ExtString(s)
              _ =>
                return Err(
                  UntypedExtensionSlot(
                    key=k,
                    detail="type 'string' requires string value",
                  ),
                )
            }
          "int" =>
            match slot_obj.get("value") {
              Some(Number(_, repr=Some(raw_n))) =>
                match parse_json_int_repr(raw_n, "extensions." + k) {
                  Ok(n) => ExtInt(n)
                  Err(_) =>
                    return Err(
                      UntypedExtensionSlot(
                        key=k,
                        detail="type 'int' requires decimal integer value",
                      ),
                    )
                }
              _ =>
                return Err(
                  UntypedExtensionSlot(
                    key=k,
                    detail="type 'int' requires integer value",
                  ),
                )
            }
          "bool" =>
            match slot_obj.get("value") {
              Some(True) => ExtBool(true)
              Some(False) => ExtBool(false)
              _ =>
                return Err(
                  UntypedExtensionSlot(
                    key=k,
                    detail="type 'bool' requires boolean value",
                  ),
                )
            }
          "string_array" =>
            match j_req_string_array(slot_obj, "value") {
              Ok(arr) => ExtStringArray(arr)
              Err(_) =>
                return Err(
                  UntypedExtensionSlot(
                    key=k,
                    detail="type 'string_array' requires array of strings",
                  ),
                )
            }
          _ =>
            return Err(
              UntypedExtensionSlot(key=k, detail="unknown extension type: " + ty),
            )
        }
        extensions.push({ key: k, value: ext_val })
      }
    Some(_) =>
      return Err(
        UntypedExtensionSlot(
          key="extensions",
          detail="extensions must be a JSON object of typed x-* slots",
        ),
      )
  }
  let parent_digests = match j_req_string_array(root, "parent_digests") {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  let gate_binding : GateBinding? = match root.get("gate_binding") {
    None | Some(Null) => None
    Some(Object(m)) => {
      if m.length() != 4 {
        return Err(
          InvalidFieldValue(
            field="gate_binding",
            detail="gate_binding must contain exactly audit_approval, audit_approval_sha256, evidence_digests, and replay_log_sha256",
          ),
        )
      }
      let evidence_digests = match j_req_string_array(m, "evidence_digests") {
        Ok(d) => d
        Err(e) => return Err(e)
      }
      let replay_log_sha256 = match j_req_string(m, "replay_log_sha256") {
        Ok(s) => s
        Err(e) => return Err(e)
      }
      let audit_approval = match m.get("audit_approval") {
        None => return Err(MissingRequiredField("gate_binding.audit_approval"))
        Some(Object(am)) =>
          match parse_audit_approval_from_obj(am) {
            Ok(a) => a
            Err(e) => return Err(e)
          }
        Some(_) =>
          return Err(
            InvalidFieldValue(
              field="gate_binding.audit_approval",
              detail="expected structured AuditApprovalRecord object",
            ),
          )
      }
      let audit_approval_sha256 = match j_req_string(m, "audit_approval_sha256") {
        Ok(s) => s
        Err(e) => return Err(e)
      }
      Some({
        evidence_digests,
        replay_log_sha256,
        audit_approval,
        audit_approval_sha256,
      })
    }
    Some(_) =>
      return Err(
        InvalidFieldValue(field="gate_binding", detail="expected object"),
      )
  }
  let run_open_binding : RunOpenBinding? = match root.get("run_open_binding") {
    None | Some(Null) => None
    Some(Object(m)) => {
      let target = match j_req_string(m, "target") {
        Ok(s) => s
        Err(e) => return Err(e)
      }
      let claim = match j_req_string(m, "claim") {
        Ok(s) => s
        Err(e) => return Err(e)
      }
      let budget = match j_req_string(m, "budget") {
        Ok(s) => s
        Err(e) => return Err(e)
      }
      let min_requirements_sha256 = match
        j_req_string(m, "min_requirements_sha256") {
        Ok(s) => s
        Err(e) => return Err(e)
      }
      Some({ target, claim, budget, min_requirements_sha256 })
    }
    Some(_) =>
      return Err(
        InvalidFieldValue(field="run_open_binding", detail="expected object"),
      )
  }
  // Reject unknown/untyped top-level keys (including stray untyped x-* blobs outside extensions)
  for k, _ in root {
    let known = match k {
      "attachments"
      | "backend"
      | "checker_digest"
      | "dirty_count"
      | "evidence_level"
      | "extensions"
      | "gate_binding"
      | "issuer"
      | "kind"
      | "limits"
      | "method"
      | "named_assumptions"
      | "parent_digests"
      | "per_goal_axioms"
      | "provenance"
      | "reads"
      | "receipt_sha256"
      | "reference_subject"
      | "result"
      | "row"
      | "run_open_binding"
      | "schema"
      | "toolchain_digest"
      | "tree" => true
      _ => false
    }
    if !known {
      if k.has_prefix("x-") {
        return Err(
          UntypedExtensionSlot(
            key=k,
            detail="x-* extension must live inside typed 'extensions' object",
          ),
        )
      }
      return Err(
        InvalidFieldValue(field=k, detail="unknown top-level receipt field"),
      )
    }
  }
  // Validate structural fields against schema rules (preserving supplied order for gate digest check)
  match
    validate_receipt_v2_fields(
      schema,
      kind,
      tree,
      dirty_count,
      row,
      method_name,
      backend,
      checker_digest,
      toolchain_digest,
      limits,
      reads,
      attachments,
      per_goal_axioms,
      issuer,
      provenance,
      reference_subject,
      parent_digests,
      gate_binding,
      run_open_binding,
    ) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let canon_exts = match sort_extensions_canonical(extensions) {
    Ok(e) => e
    Err(err) => return Err(err)
  }
  let body = serialize_receipt_v2_json(
    schema,
    kind,
    result,
    evidence_level,
    tree,
    dirty_count,
    row,
    method_name,
    backend,
    checker_digest,
    toolchain_digest,
    limits,
    reads,
    attachments,
    per_goal_axioms,
    named_assumptions,
    issuer,
    provenance,
    reference_subject,
    canon_exts,
    parent_digests,
    gate_binding,
    run_open_binding,
    None,
  )
  let recomputed = sha256_utf8_hex(body)
  if !constant_time_eq_bytes(
      @utf8.encode(recomputed),
      @utf8.encode(claimed_sha),
    ) {
    return Err(
      ReceiptSelfDigestMismatch(expected=recomputed, actual=claimed_sha),
    )
  }
  Ok({
    schema,
    kind,
    result,
    evidence_level,
    tree,
    dirty_count,
    row,
    method_name,
    backend,
    checker_digest,
    toolchain_digest,
    limits,
    reads,
    attachments,
    per_goal_axioms,
    named_assumptions,
    issuer,
    provenance,
    reference_subject,
    extensions: canon_exts,
    parent_digests,
    gate_binding,
    run_open_binding,
    receipt_sha256: claimed_sha,
  })
}

///|
/// Parse and strictly validate a `silverfire-evidence/2` Receipt from JSON text (Q01-01..Q01-10).
/// Verifies canonical `receipt_sha256` self-digest over the raw structural JSON body
/// strictly BEFORE decoding payload fields (`result`, `evidence_level`, etc.).
pub fn parse_receipt_v2_json(raw : String) -> Result[ReceiptV2, ReceiptError] {
  let (root, header) = match parse_structural_receipt_json(raw) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  match verify_structural_self_digest(root, header.claimed_receipt_sha256) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  decode_receipt_v2_from_verified_root(root, header)
}

///|
/// Parse and strictly validate a `silverfire-evidence/2` Receipt from UTF-8 bytes.
pub fn parse_receipt_v2_bytes(
  raw_bytes : Bytes,
) -> Result[ReceiptV2, ReceiptError] {
  let raw_str = @utf8.decode(raw_bytes) catch {
    _ => return Err(InvalidJson("receipt bytes are not valid UTF-8"))
  }
  parse_receipt_v2_json(raw_str)
}
