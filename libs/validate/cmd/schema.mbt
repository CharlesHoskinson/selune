///| Strict Draft 2020-12 structural validator and parser for moonbit-evidence/1,
/// DSSE in-toto/SLSA envelope verification, and whole-program freshness gate (P0-04 / P0-07).

///|
fn is_lower_hex_str(s : String, expected_len : Int) -> Bool {
  if s.length() != expected_len {
    return false
  }
  for i = 0; i < expected_len; i = i + 1 {
    let c = s.code_unit_at(i).to_int()
    let ok = (c >= 48 && c <= 57) || (c >= 97 && c <= 102)
    if !ok {
      return false
    }
  }
  true
}

///|
fn matches_prefixed_hex64(s : String, prefix : String) -> Bool {
  if !s.has_prefix(prefix) {
    return false
  }
  is_lower_hex_str(str_slice(s, prefix.length(), s.length()), 64)
}

///|
fn is_valid_candidate_id(s : String) -> Bool {
  if !s.has_prefix("cand:") || s.length() <= 5 {
    return false
  }
  for i = 5; i < s.length(); i = i + 1 {
    let c = s.code_unit_at(i).to_int()
    let ok = (c >= 65 && c <= 90) ||
      (c >= 97 && c <= 122) ||
      (c >= 48 && c <= 57) ||
      c == 95 ||
      c == 46 ||
      c == 58 ||
      c == 45
    if !ok {
      return false
    }
  }
  true
}

///|
/// Matches `^def:[A-Za-z0-9_.-]+(/[A-Za-z0-9_.-]+)+/[A-Za-z0-9_.:@$-]+$`.
fn is_valid_logical_def_id(s : String) -> Bool {
  if !s.has_prefix("def:") || s.length() <= 4 {
    return false
  }
  let body = str_slice(s, 4, s.length())
  let segs : Array[String] = []
  let buf = StringBuilder()
  for i = 0; i < body.length(); i = i + 1 {
    let c = body.code_unit_at(i).to_int()
    if c == 47 {
      segs.push(buf.to_string())
      buf.reset()
    } else {
      buf.write_char(c.unsafe_to_char())
    }
  }
  segs.push(buf.to_string())
  if segs.length() < 3 {
    return false
  }
  for idx = 0; idx < segs.length(); idx = idx + 1 {
    let seg = segs[idx]
    if seg.length() == 0 {
      return false
    }
    let is_last = idx == segs.length() - 1
    for j = 0; j < seg.length(); j = j + 1 {
      let c = seg.code_unit_at(j).to_int()
      let basic = (c >= 65 && c <= 90) ||
        (c >= 97 && c <= 122) ||
        (c >= 48 && c <= 57) ||
        c == 95 ||
        c == 46 ||
        c == 45
      let last_extra = c == 58 || c == 64 || c == 36
      if !basic && !(is_last && last_extra) {
        return false
      }
    }
  }
  true
}

///|
fn is_valid_evidence_method(m : String) -> Bool {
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
fn json_int_strict(v : Json) -> Int? {
  match v {
    Number(d, repr~) => {
      match repr {
        Some(r) =>
          if r.contains(".") || r.contains("e") || r.contains("E") {
            return None
          }
        None => ()
      }
      let iv = d.to_int()
      if iv.to_double() == d {
        Some(iv)
      } else {
        None
      }
    }
    _ => None
  }
}

///|
/// Strict Draft 2020-12 structural validator and parser matching `schemas/moonbit-evidence.v1.schema.json`.
/// Parses JSON, enforces all required/additionalProperties/pattern/type/allOf constraints,
/// reconstructs `@ev.EvidenceRecord`, and verifies exact SHA-256 `evidence_id` integrity.
fn parse_and_validate_evidence_json(
  raw_json : String,
) -> Result[@ev.EvidenceRecord, String] {
  let parsed = @json.parse(raw_json) catch {
    e => return Err("Invalid evidence JSON: " + e.to_string())
  }
  let obj = match parsed {
    Object(m) => m
    _ => return Err("Evidence record must be a JSON object")
  }
  let required = [
    "schema", "evidence_id", "subject", "claim", "method", "toolchain_digest", "limits",
    "assumptions", "result", "receipt_digest",
  ]
  for k in required {
    if !obj.contains(k) {
      return Err("Missing required evidence field: " + k)
    }
  }
  let mut bad_extra : String? = None
  obj.each(fn(k, _v) {
    let ok = match k {
      "schema"
      | "evidence_id"
      | "subject"
      | "claim"
      | "method"
      | "toolchain_digest"
      | "limits"
      | "assumptions"
      | "result"
      | "receipt_digest"
      | "cache_key"
      | "cacheable"
      | "superseded"
      | "superseded_by"
      | "sarif_digest"
      | "attestation" => true
      _ => false
    }
    if !ok {
      bad_extra = Some(k)
    }
  })
  match bad_extra {
    Some(k) => return Err("Unexpected additional evidence field: " + k)
    None => ()
  }

  let schema_v = match obj.get("schema") {
    Some(String(s)) if s == @ev.SCHEMA_EVIDENCE_V1 => s
    _ => return Err("Invalid schema (expected moonbit-evidence/1)")
  }
  ignore(schema_v)

  let ev_id = match obj.get("evidence_id") {
    Some(String(s)) if matches_prefixed_hex64(s, "ev:sha256:") => s
    _ => return Err("Invalid evidence_id format")
  }

  let subj_obj = match obj.get("subject") {
    Some(Object(m)) => m
    _ => return Err("Invalid subject object structure")
  }
  if subj_obj.length() != 3 ||
    !subj_obj.contains("candidate") ||
    !subj_obj.contains("closure_digest") ||
    !subj_obj.contains("definitions") {
    return Err("Invalid subject object keys")
  }
  let candidate = match subj_obj.get("candidate") {
    Some(String(s)) if is_valid_candidate_id(s) => s
    _ => return Err("Invalid subject.candidate")
  }
  let closure_digest = match subj_obj.get("closure_digest") {
    Some(String(s)) if matches_prefixed_hex64(s, "cl:sha256:") => s
    _ => return Err("Invalid subject.closure_digest")
  }
  let defs_arr = match subj_obj.get("definitions") {
    Some(Array(a)) if a.length() >= 1 => a
    _ => return Err("subject.definitions must be a non-empty array")
  }
  let definitions : Array[String] = []
  let seen_defs : Map[String, Bool] = Map([])
  for item in defs_arr {
    match item {
      String(d) if is_valid_logical_def_id(d) => {
        if seen_defs.contains(d) {
          return Err("subject.definitions must contain unique items")
        }
        seen_defs[d] = true
        definitions.push(d)
      }
      _ => return Err("Invalid LogicalDefId in subject.definitions")
    }
  }

  let claim_obj = match obj.get("claim") {
    Some(Object(m)) => m
    _ => return Err("Invalid claim object structure")
  }
  if claim_obj.length() != 2 ||
    !claim_obj.contains("obligation") ||
    !claim_obj.contains("specification_digest") {
    return Err("Invalid claim object keys")
  }
  let obligation = match claim_obj.get("obligation") {
    Some(String(s)) if s.length() >= 1 && s.length() <= 256 => s
    _ => return Err("Invalid claim.obligation")
  }
  let spec_digest = match claim_obj.get("specification_digest") {
    Some(String(s)) if matches_prefixed_hex64(s, "spec:sha256:") ||
      matches_prefixed_hex64(s, "sha256:") => s
    _ => return Err("Invalid claim.specification_digest")
  }

  let method_name = match obj.get("method") {
    Some(String(s)) if is_valid_evidence_method(s) => s
    _ => return Err("Invalid method")
  }
  let toolchain_digest = match obj.get("toolchain_digest") {
    Some(String(s)) if matches_prefixed_hex64(s, "tc:sha256:") => s
    _ => return Err("Invalid toolchain_digest")
  }

  let limits_obj = match obj.get("limits") {
    Some(Object(m)) => m
    _ => return Err("Invalid limits object")
  }
  let mut bad_limit_key : String? = None
  limits_obj.each(fn(k, _v) {
    match k {
      "timeout_s" | "memory_mb" | "max_steps" | "seed" => ()
      _ => bad_limit_key = Some(k)
    }
  })
  match bad_limit_key {
    Some(k) => return Err("Unexpected field in limits: " + k)
    None => ()
  }
  let timeout_s = match limits_obj.get("timeout_s") {
    Some(v) =>
      match json_int_strict(v) {
        Some(n) if n >= 1 => n
        _ => return Err("Invalid limits.timeout_s")
      }
    None => return Err("Missing limits.timeout_s")
  }
  let memory_mb : Int? = match limits_obj.get("memory_mb") {
    Some(v) =>
      match json_int_strict(v) {
        Some(n) if n >= 1 => Some(n)
        _ => return Err("Invalid limits.memory_mb")
      }
    None => None
  }

  let assumptions_arr = match obj.get("assumptions") {
    Some(Array(a)) => a
    _ => return Err("assumptions must be an array")
  }
  let assumptions : Array[String] = []
  for item in assumptions_arr {
    match item {
      String(s) if s.length() >= 1 && s.length() <= 512 => assumptions.push(s)
      _ => return Err("Invalid assumption item")
    }
  }

  let result_str = match obj.get("result") {
    Some(String(s)) => s
    _ => return Err("Invalid result field")
  }
  let result_status = match @ev.EvidenceStatus::parse(result_str) {
    Ok(st) => st
    Err(_) => return Err("Invalid evidence status: " + result_str)
  }

  let receipt_digest = match obj.get("receipt_digest") {
    Some(String(s)) if matches_prefixed_hex64(s, "sha256:") => s
    _ => return Err("Invalid receipt_digest")
  }

  // Enforce Draft 2020-12 allOf rule: timeout/tool-error/cancelled cannot have cacheable=true
  match obj.get("cacheable") {
    Some(True) =>
      match result_status {
        @ev.Timeout | @ev.ToolError | @ev.Cancelled =>
          return Err(
            "Status '" + result_str + "' cannot have cacheable=true",
          )
        _ => ()
      }
    Some(False) | None => ()
    Some(_) => return Err("cacheable must be a boolean")
  }

  // Reconstruct canonical EvidenceRecord and enforce exact content-addressed evidence_id
  let record = @ev.EvidenceRecord::create(
    subject=@ev.EvidenceSubject::new(candidate, closure_digest, definitions),
    claim=@ev.EvidenceClaim::new(obligation, spec_digest),
    method_name~,
    toolchain_digest~,
    limits=@ev.EvidenceLimits::new(timeout_s, memory_mb~),
    assumptions~,
    result=result_status,
    receipt_digest~,
  )
  if record.evidence_id() != ev_id {
    return Err(
      "Evidence ID digest mismatch: expected " +
      record.evidence_id() +
      ", got " +
      ev_id,
    )
  }
  match record.validate_schema_v1() {
    Ok(_) => Ok(record)
    Err(_) => Err("Core EvidenceRecord::validate_schema_v1 failed")
  }
}

///|
/// Validate an already-constructed EvidenceRecord against Draft 2020-12 schema constraints.
fn validate_evidence_record_strict(
  record : @ev.EvidenceRecord,
) -> Result[Unit, String] {
  match parse_and_validate_evidence_json(record.to_canonical_json()) {
    Ok(_) => Ok(())
    Err(e) => Err(e)
  }
}

///|
/// Enforce P0-04: whole-program acceptance gates may NEVER accept a cache-skipped record.
fn verify_whole_program_fresh_execution(
  record : @ev.EvidenceRecord,
) -> Result[Unit, String] {
  match validate_evidence_record_strict(record) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if record.is_cache_derived() {
    return Err(
      "Whole-program check cannot accept cache-derived evidence " +
      record.evidence_id(),
    )
  }
  Ok(())
}

///|
/// Parse a DSSE envelope JSON string into `@ev.DsseEnvelope`.
fn parse_dsse_envelope_json(raw_json : String) -> Result[@ev.DsseEnvelope, String] {
  let parsed = @json.parse(raw_json) catch {
    e => return Err("Invalid DSSE JSON: " + e.to_string())
  }
  let obj = match parsed {
    Object(m) => m
    _ => return Err("DSSE envelope must be a JSON object")
  }
  let payload_type = match obj.get("payloadType") {
    Some(String(s)) => s
    _ => return Err("Missing DSSE payloadType")
  }
  let payload = match obj.get("payload") {
    Some(String(s)) => s
    _ => return Err("Missing DSSE payload")
  }
  let sigs_arr = match obj.get("signatures") {
    Some(Array(a)) => a
    _ => return Err("Missing DSSE signatures array")
  }
  let sigs : Array[@ev.DsseSignature] = []
  for item in sigs_arr {
    match item {
      Object(sm) => {
        let kid = match sm.get("keyid") {
          Some(String(s)) => s
          _ => return Err("Missing keyid in DSSE signature")
        }
        let sig = match sm.get("sig") {
          Some(String(s)) => s
          _ => return Err("Missing sig in DSSE signature")
        }
        sigs.push({ keyid: kid, sig })
      }
      _ => return Err("DSSE signature entry must be an object")
    }
  }
  Ok({ payload_type, payload, signatures: sigs })
}

///|
/// Verify a DSSE in-toto Statement v1 / SLSA Provenance v1 envelope and return the
/// schema-validated embedded `@ev.EvidenceRecord`.
fn verify_intoto_slsa_envelope(
  envelope : @ev.DsseEnvelope,
  signing_key : Bytes,
) -> Result[@ev.EvidenceRecord, String] {
  if signing_key.length() < MIN_KEY_BYTES {
    return Err(
      "Verification signing_key must be >= " + MIN_KEY_BYTES.to_string() + " bytes",
    )
  }
  let stmt_json = match @ev.verify_intoto_slsa(envelope, signing_key) {
    Ok(s) => s
    Err(@ev.AttestationError(m)) => return Err(m)
    Err(_) => return Err("DSSE signature verification failed")
  }
  let parsed = @json.parse(stmt_json) catch {
    e => return Err("Invalid in-toto statement JSON: " + e.to_string())
  }
  let stmt = match parsed {
    Object(m) => m
    _ => return Err("in-toto statement must be a JSON object")
  }
  match stmt.get("_type") {
    Some(String(t)) if t == @ev.IN_TOTO_STATEMENT_V1 => ()
    _ => return Err("Unexpected in-toto statement _type")
  }
  let pred = match stmt.get("predicate") {
    Some(Object(m)) => m
    _ => return Err("Missing predicate object in statement")
  }
  let ev_val = match pred.get("evidence") {
    Some(v) => v
    None => return Err("Missing predicate.evidence in statement")
  }
  parse_and_validate_evidence_json(ev_val.stringify())
}
