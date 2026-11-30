///|
/// Scoped, Hash-Chained, Secret-Free Audit Receipts (`DMT-020`) and
/// Sensitive Data Redaction (`DMT-018`).

///|
pub const AUDIT_HASH_DOMAIN : String = "dreamscape.audit.v1"

///|
pub const AUDIT_GENESIS_PREV_HASH : String = "0000000000000000000000000000000000000000000000000000000000000000"

///|
/// Forbidden secret / raw-context patterns that MUST never appear in audit receipts or errors.
let forbidden_secret_markers : FixedArray[String] = [
  "BEGIN PRIVATE KEY",
  "BEGIN ENCRYPTED PRIVATE KEY",
  "BEGIN OPENSSH PRIVATE KEY",
  "BEGIN CERTIFICATE",
  "vault://secret",
  "vault://raw-secret",
  "secret://",
  "Bearer ",
  "RAW_CONTEXT:",
  "PRIVATE_SEED:",
  "sk-live-",
  "id_ed25519",
]

///|
pub fn contains_forbidden_secret_material(s : String) -> Bool {
  for marker in forbidden_secret_markers {
    if s.contains(marker) {
      return true
    }
  }
  false
}

///|
/// Redact any accidental secret, certificate body, or raw context marker from
/// structured error or audit text before leaving the service boundary.
pub fn redact_sensitive_text(s : String) -> String {
  if contains_forbidden_secret_material(s) {
    "[REDACTED_SENSITIVE_MATERIAL]"
  } else if s.length() > 256 {
    let cs = s.to_array()
    let sb = StringBuilder(capacity=256)
    for i = 0; i < 240; i = i + 1 {
      sb.write_char(cs[i])
    }
    sb.write_string("...[TRUNCATED]")
    sb.to_string()
  } else {
    s
  }
}

///|
/// Hash-chained durable audit entry wrapping `@contracts.ScopedAuditReceipt`.
#derive(Eq, Debug)
pub(all) struct AuditRecord {
  receipt : @contracts.ScopedAuditReceipt
  principal_uid : Int64
  cert_fingerprint_hex : String
  policy_digest_hex : String
  effect_digest_hex : String
  recorded_utc_s : Int64
  prev_entry_hash_hex : String
  entry_hash_hex : String
}

///|
pub fn compute_audit_entry_hash(
  receipt : @contracts.ScopedAuditReceipt,
  principal_uid : Int64,
  cert_fingerprint_hex : String,
  policy_digest_hex : String,
  effect_digest_hex : String,
  recorded_utc_s : Int64,
  prev_entry_hash_hex : String,
) -> String {
  let sb = StringBuilder(capacity=512)
  sb.write_string(AUDIT_HASH_DOMAIN)
  sb.write_char('\u0000')
  sb.write_string(prev_entry_hash_hex)
  sb.write_char('|')
  sb.write_string(receipt.receipt_id)
  sb.write_char('|')
  sb.write_string(receipt.tenant_id)
  sb.write_char('|')
  sb.write_string(receipt.workspace_id)
  sb.write_char('|')
  sb.write_string(receipt.sequence.to_string())
  sb.write_char('|')
  sb.write_string(receipt.trust_epoch.to_string())
  sb.write_char('|')
  sb.write_string(receipt.holder_epoch.to_string())
  sb.write_char('|')
  sb.write_string(receipt.revocation_epoch.to_string())
  sb.write_char('|')
  sb.write_string(receipt.action)
  sb.write_char('|')
  sb.write_string(receipt.request_digest_hex)
  sb.write_char('|')
  sb.write_string(receipt.outcome_code.to_string())
  sb.write_char('|')
  sb.write_string(principal_uid.to_string())
  sb.write_char('|')
  sb.write_string(cert_fingerprint_hex)
  sb.write_char('|')
  sb.write_string(policy_digest_hex)
  sb.write_char('|')
  sb.write_string(effect_digest_hex)
  sb.write_char('|')
  sb.write_string(recorded_utc_s.to_string())
  sha256_hex(sb.to_string())
}

///|
/// Verify an audit record contains no secret/context material and its hash matches.
pub fn verify_audit_record(
  rec : AuditRecord,
  expected_sequence : Int64,
  expected_prev_hash : String,
) -> Result[Unit, ServiceDenial] {
  if rec.receipt.sequence != expected_sequence {
    return Err(
      make_denial(
        @contracts.DenialCode::RuntimeUnavailable,
        "AUDIT_SEQUENCE_GAP",
        "audit receipt sequence out of order",
      ),
    )
  }
  if rec.prev_entry_hash_hex != expected_prev_hash {
    return Err(
      make_denial(
        @contracts.DenialCode::RuntimeUnavailable,
        "AUDIT_CHAIN_BROKEN",
        "audit receipt hash chain mismatch",
      ),
    )
  }
  if contains_forbidden_secret_material(rec.receipt.action) ||
    contains_forbidden_secret_material(rec.receipt.workspace_id) ||
    contains_forbidden_secret_material(rec.receipt.receipt_id) ||
    contains_forbidden_secret_material(rec.receipt.request_digest_hex) ||
    contains_forbidden_secret_material(rec.cert_fingerprint_hex) ||
    contains_forbidden_secret_material(rec.effect_digest_hex) {
    return Err(
      make_denial(
        @contracts.DenialCode::RuntimeUnavailable,
        "AUDIT_SECRET_LEAK_DETECTED",
        "secret or raw context marker detected in audit record",
      ),
    )
  }
  let recomputed = compute_audit_entry_hash(
    rec.receipt,
    rec.principal_uid,
    rec.cert_fingerprint_hex,
    rec.policy_digest_hex,
    rec.effect_digest_hex,
    rec.recorded_utc_s,
    rec.prev_entry_hash_hex,
  )
  if !constant_time_eq_str(recomputed, rec.entry_hash_hex) {
    return Err(
      make_denial(
        @contracts.DenialCode::RuntimeUnavailable,
        "AUDIT_DIGEST_TAMPERED",
        "audit entry digest does not match canonical fields",
      ),
    )
  }
  Ok(())
}

///|
/// Verify a full per-tenant chain of audit records from sequence 1 to head.
pub fn verify_tenant_audit_chain(
  records : Array[AuditRecord],
) -> Result[String, ServiceDenial] {
  let mut expected_seq = 1L
  let mut prev_hash = AUDIT_GENESIS_PREV_HASH
  for rec in records {
    match verify_audit_record(rec, expected_seq, prev_hash) {
      Ok(_) => {
        expected_seq = expected_seq + 1L
        prev_hash = rec.entry_hash_hex
      }
      Err(e) => return Err(e)
    }
  }
  Ok(prev_hash)
}
