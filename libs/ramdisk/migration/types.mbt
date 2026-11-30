///|
/// Shared types, pure-MoonBit FIPS 180-4 SHA-256, strict identifier/secret
/// validators, structured exit-code diagnostics (`DMT-018`), and tenant-scoped
/// audit receipt chaining (`DMT-020`) for Dreamscape v0.3.0 migration, cutover,
/// direct-CLI deployment guard, and native vault CLI workflow (`DMT-021`,
/// `DMT-022`, `DMT-029`, `DMT-030`).

///|
pub const DEFAULT_TENANT_ID : String = "default"

///|
pub const FORMAT_VERSION_V020 : String = "0.2.0"

///|
pub const FORMAT_VERSION_V030 : String = "0.3.0"

///|
pub const FORMAT_MARKER_PATH : String = "format_version.v030.marker"

///|
pub const FORMAT_MARKER_TMP_PATH : String = ".format_version.v030.marker.tmp"

///|
pub const SHADOW_ROOT_DIR : String = ".migration_shadow_v030"

///|
pub const SHADOW_MANIFEST_PATH : String = ".migration_shadow_v030/manifest.json"

///|
pub const SHADOW_INTENT_PATH : String = ".migration_shadow_v030/intent.digest"

///|
pub const K15_GENESIS_PARENT_SENTINEL : String = "0000000000000000000000000000000000000000000000000000000000000000"

///|
pub const MAX_TENANT_LABEL_LEN : Int = 32

///|
pub const MAX_WORKSPACE_ID_LEN : Int = 64

///|
pub const PROJECTION_MODE_READONLY_OCTAL : Int = 0o400

///|
pub const MOUNT_CUTOVER_PCT : Int = 80

// ============================================================================
// Pure-MoonBit FIPS 180-4 SHA-256 & Constant-Time Comparison
// ============================================================================

///|
let sha256_k : FixedArray[UInt] = [
  0x428a2f98U, 0x71374491U, 0xb5c0fbcfU, 0xe9b5dba5U, 0x3956c25bU, 0x59f111f1U,
  0x923f82a4U, 0xab1c5ed5U, 0xd807aa98U, 0x12835b01U, 0x243185beU, 0x550c7dc3U,
  0x72be5d74U, 0x80deb1feU, 0x9bdc06a7U, 0xc19bf174U, 0xe49b69c1U, 0xefbe4786U,
  0x0fc19dc6U, 0x240ca1ccU, 0x2de92c6fU, 0x4a7484aaU, 0x5cb0a9dcU, 0x76f988daU,
  0x983e5152U, 0xa831c66dU, 0xb00327c8U, 0xbf597fc7U, 0xc6e00bf3U, 0xd5a79147U,
  0x06ca6351U, 0x14292967U, 0x27b70a85U, 0x2e1b2138U, 0x4d2c6dfcU, 0x53380d13U,
  0x650a7354U, 0x766a0abbU, 0x81c2c92eU, 0x92722c85U, 0xa2bfe8a1U, 0xa81a664bU,
  0xc24b8b70U, 0xc76c51a3U, 0xd192e819U, 0xd6990624U, 0xf40e3585U, 0x106aa070U,
  0x19a4c116U, 0x1e376c08U, 0x2748774cU, 0x34b0bcb5U, 0x391c0cb3U, 0x4ed8aa4aU,
  0x5b9cca4fU, 0x682e6ff3U, 0x748f82eeU, 0x78a5636fU, 0x84c87814U, 0x8cc70208U,
  0x90befffaU, 0xa4506cebU, 0xbef9a3f7U, 0xc67178f2U,
]

///|
let hex_chars : FixedArray[Char] = [
  '0', '1', '2', '3', '4', '5', '6', '7', '8', '9', 'a', 'b', 'c', 'd', 'e', 'f',
]

///|
fn rotr32(x : UInt, n : Int) -> UInt {
  (x >> n) | (x << (32 - n))
}

///|
pub fn str_to_utf8(s : String) -> Bytes {
  @utf8.encode(s[:])
}

///|
pub fn sha256_bytes(msg : Bytes) -> Bytes {
  let msg_len = msg.length()
  let bit_len = msg_len.to_int64().reinterpret_as_uint64() * 8UL
  let rem = (msg_len + 9) % 64
  let pad_len = if rem == 0 { 0 } else { 64 - rem }
  let total = msg_len + 1 + pad_len + 8
  let padded : FixedArray[Byte] = FixedArray::make(total, b'\x00')
  for i = 0; i < msg_len; i = i + 1 {
    padded[i] = msg[i]
  }
  padded[msg_len] = b'\x80'
  for i = 0; i < 8; i = i + 1 {
    let shift = (7 - i) * 8
    padded[total - 8 + i] = ((bit_len >> shift) & 0xFFUL).to_byte()
  }

  let mut h0 = 0x6a09e667U
  let mut h1 = 0xbb67ae85U
  let mut h2 = 0x3c6ef372U
  let mut h3 = 0xa54ff53aU
  let mut h4 = 0x510e527fU
  let mut h5 = 0x9b05688cU
  let mut h6 = 0x1f83d9abU
  let mut h7 = 0x5be0cd19U

  let w : FixedArray[UInt] = FixedArray::make(64, 0U)
  let mut off = 0
  while off < total {
    for i = 0; i < 16; i = i + 1 {
      let idx = off + i * 4
      w[i] = (padded[idx].to_uint() << 24) |
        (padded[idx + 1].to_uint() << 16) |
        (padded[idx + 2].to_uint() << 8) |
        padded[idx + 3].to_uint()
    }
    for i = 16; i < 64; i = i + 1 {
      let s0 = rotr32(w[i - 15], 7) ^ rotr32(w[i - 15], 18) ^ (w[i - 15] >> 3)
      let s1 = rotr32(w[i - 2], 17) ^ rotr32(w[i - 2], 19) ^ (w[i - 2] >> 10)
      w[i] = w[i - 16] + s0 + w[i - 7] + s1
    }
    let mut a = h0
    let mut b = h1
    let mut c = h2
    let mut d = h3
    let mut e = h4
    let mut f = h5
    let mut g = h6
    let mut h = h7
    for i = 0; i < 64; i = i + 1 {
      let s1 = rotr32(e, 6) ^ rotr32(e, 11) ^ rotr32(e, 25)
      let ch = (e & f) ^ (e.lnot() & g)
      let temp1 = h + s1 + ch + sha256_k[i] + w[i]
      let s0 = rotr32(a, 2) ^ rotr32(a, 13) ^ rotr32(a, 22)
      let maj = (a & b) ^ (a & c) ^ (b & c)
      let temp2 = s0 + maj
      h = g
      g = f
      f = e
      e = d + temp1
      d = c
      c = b
      b = a
      a = temp1 + temp2
    }
    h0 = h0 + a
    h1 = h1 + b
    h2 = h2 + c
    h3 = h3 + d
    h4 = h4 + e
    h5 = h5 + f
    h6 = h6 + g
    h7 = h7 + h
    off = off + 64
  }

  let hs : FixedArray[UInt] = [h0, h1, h2, h3, h4, h5, h6, h7]
  Bytes::makei(32, fn(i) {
    let word = hs[i / 4]
    let shift = (3 - (i % 4)) * 8
    ((word >> shift) & 0xFFU).to_byte()
  })
}

///|
pub fn bytes_to_hex(bs : Bytes) -> String {
  let sb = StringBuilder(capacity=bs.length() * 2)
  for i = 0; i < bs.length(); i = i + 1 {
    let v = bs[i].to_int()
    sb.write_char(hex_chars[(v >> 4) & 0xF])
    sb.write_char(hex_chars[v & 0xF])
  }
  sb.to_string()
}

///|
pub fn sha256_hex(s : String) -> String {
  bytes_to_hex(sha256_bytes(str_to_utf8(s)))
}

///|
pub fn constant_time_eq_str(a : String, b : String) -> Bool {
  let ab = str_to_utf8(a)
  let bb = str_to_utf8(b)
  if ab.length() != bb.length() {
    return false
  }
  let mut diff = 0
  for i = 0; i < ab.length(); i = i + 1 {
    diff = diff | (ab[i].to_int() ^ bb[i].to_int())
  }
  diff == 0
}

// ============================================================================
// Strict Identifier, Path, Hex, and Secret-Hygiene Validators
// ============================================================================

///|
fn has_ctrl_chars(s : String) -> Bool {
  for c in s.to_array() {
    let code = c.to_int()
    if code < 0x20 || code == 0x7F {
      return true
    }
  }
  false
}

///|
/// Tenant label: lowercase DNS label of 1..=32 ASCII characters
/// (`SOL-MULTITENANT-CA-DESIGN.md` Section 2).
pub fn is_valid_tenant_label(label : String) -> Bool {
  let chars = label.to_array()
  let n = chars.length()
  if n == 0 || n > MAX_TENANT_LABEL_LEN {
    return false
  }
  if chars[0] == '-' || chars[n - 1] == '-' {
    return false
  }
  for c in chars {
    let is_lower = c >= 'a' && c <= 'z'
    let is_digit = c >= '0' && c <= '9'
    let is_dash = c == '-'
    if !(is_lower || is_digit || is_dash) {
      return false
    }
  }
  true
}

///|
/// Workspace / resource ID: ASCII `[A-Za-z0-9_-][A-Za-z0-9_.-]{0,63}`
/// (`SOL-MULTITENANT-CA-DESIGN.md` Section 2).
pub fn is_valid_workspace_id(ws_id : String) -> Bool {
  let chars = ws_id.to_array()
  let n = chars.length()
  if n == 0 || n > MAX_WORKSPACE_ID_LEN {
    return false
  }
  let c0 = chars[0]
  let first_ok = (c0 >= 'a' && c0 <= 'z') ||
    (c0 >= 'A' && c0 <= 'Z') ||
    (c0 >= '0' && c0 <= '9') ||
    c0 == '_' ||
    c0 == '-'
  if !first_ok {
    return false
  }
  for i = 1; i < n; i = i + 1 {
    let c = chars[i]
    let ok = (c >= 'a' && c <= 'z') ||
      (c >= 'A' && c <= 'Z') ||
      (c >= '0' && c <= '9') ||
      c == '_' ||
      c == '-' ||
      c == '.'
    if !ok {
      return false
    }
  }
  true
}

///|
pub fn is_valid_hex_len(s : String, expected_len : Int) -> Bool {
  let chars = s.to_array()
  if chars.length() != expected_len {
    return false
  }
  for c in chars {
    let ok = (c >= '0' && c <= '9') || (c >= 'a' && c <= 'f')
    if !ok {
      return false
    }
  }
  true
}

///|
pub fn is_valid_sha256_hex(s : String) -> Bool {
  is_valid_hex_len(s, 64)
}

///|
pub fn is_valid_hex128(s : String) -> Bool {
  is_valid_hex_len(s, 32)
}

///|
pub fn is_valid_abs_path(path : String) -> Bool {
  let chars = path.to_array()
  if chars.length() < 2 || chars[0] != '/' {
    return false
  }
  if has_ctrl_chars(path) {
    return false
  }
  let mut idx = 0
  for part in path.split("/") {
    let seg = part.to_owned()
    if idx == 0 {
      // leading empty before first '/'
      if seg.length() != 0 {
        return false
      }
    } else if seg.length() == 0 || seg == "." || seg == ".." {
      return false
    }
    idx = idx + 1
  }
  true
}

///|
fn str_contains_substr(haystack : String, needle : String) -> Bool {
  let h = haystack.to_array()
  let n = needle.to_array()
  if n.length() == 0 {
    return true
  }
  if n.length() > h.length() {
    return false
  }
  for i = 0; i <= h.length() - n.length(); i = i + 1 {
    let mut matched = true
    for j = 0; j < n.length(); j = j + 1 {
      if h[i + j] != n[j] {
        matched = false
        break
      }
    }
    if matched {
      return true
    }
  }
  false
}

///|
/// Defense-in-depth detector rejecting prohibited private keys, legacy HMAC
/// secrets, nonces, and raw bearer tokens from entering v0.3.0 durable state,
/// issuer configs, or scoped audit receipts.
pub fn contains_prohibited_secret_material(s : String) -> Bool {
  let needles : Array[String] = [
    "BEGIN PRIVATE KEY",
    "BEGIN OPENSSH PRIVATE KEY",
    "BEGIN EC PRIVATE KEY",
    "BEGIN RSA PRIVATE KEY",
    "PRIVATE_KEY_BYTES:",
    "owner_auth/signing.key",
    "broker/broker.key",
    "consumed_nonces.json",
    "owner_hmac_key",
    "legacy_hmac_secret",
    "store_mac_hex",
    "--owner-ack",
    "dreamscape-init.py",
  ]
  for needle in needles {
    if str_contains_substr(s, needle) {
      return true
    }
  }
  false
}

///|
pub fn len_prefixed(s : String) -> String {
  let b = str_to_utf8(s)
  b.length().to_string() + ":" + s
}

// ============================================================================
// Deterministic Canonical JSON Builders
// ============================================================================

///|
pub fn json_quote(s : String) -> String {
  let sb = StringBuilder(capacity=s.length() + 2)
  sb.write_char('"')
  for c in s.to_array() {
    let code = c.to_int()
    if c == '"' {
      sb.write_string("\\\"")
    } else if c == '\\' {
      sb.write_string("\\\\")
    } else if c == '\n' {
      sb.write_string("\\n")
    } else if c == '\r' {
      sb.write_string("\\r")
    } else if c == '\t' {
      sb.write_string("\\t")
    } else if code < 0x20 {
      sb.write_string("\\u00")
      sb.write_char(hex_chars[(code >> 4) & 0xF])
      sb.write_char(hex_chars[code & 0xF])
    } else {
      sb.write_char(c)
    }
  }
  sb.write_char('"')
  sb.to_string()
}

///|
pub fn json_kv_obj(pairs : Array[(String, String)]) -> String {
  let sb = StringBuilder(capacity=pairs.length() * 24 + 2)
  sb.write_char('{')
  for i = 0; i < pairs.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    sb.write_string(json_quote(pairs[i].0))
    sb.write_char(':')
    sb.write_string(pairs[i].1)
  }
  sb.write_char('}')
  sb.to_string()
}

///|
pub fn json_str_array(items : Array[String]) -> String {
  let sb = StringBuilder(capacity=items.length() * 16 + 2)
  sb.write_char('[')
  for i = 0; i < items.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    sb.write_string(json_quote(items[i]))
  }
  sb.write_char(']')
  sb.to_string()
}

///|
pub fn json_bool(v : Bool) -> String {
  if v {
    "true"
  } else {
    "false"
  }
}

// ============================================================================
// Structured Error Contract (`DMT-018`)
// ============================================================================

///|
#derive(Eq, Debug)
pub(all) struct MigrationError {
  denial_code : @contracts.DenialCode
  code : String
  message : String
}

///|
pub fn MigrationError::exit_code(self : MigrationError) -> Int {
  self.denial_code.exit_code()
}

///|
pub fn MigrationError::to_diagnostic_json(self : MigrationError) -> String {
  let err_obj = json_kv_obj([
    ("code", json_quote(self.code)),
    ("exit_code", self.exit_code().to_string()),
    ("message", json_quote(self.message)),
  ])
  json_kv_obj([("ok", "false"), ("error", err_obj)])
}

///|
pub fn err_runtime(code : String, message : String) -> MigrationError {
  { denial_code: @contracts.DenialCode::RuntimeUnavailable, code, message }
}

///|
pub fn err_invalid(code : String, message : String) -> MigrationError {
  { denial_code: @contracts.DenialCode::InvalidInput, code, message }
}

///|
pub fn err_auth(code : String, message : String) -> MigrationError {
  { denial_code: @contracts.DenialCode::AuthorizationDenied, code, message }
}

///|
pub fn err_quota(code : String, message : String) -> MigrationError {
  { denial_code: @contracts.DenialCode::QuotaExceeded, code, message }
}

///|
pub fn err_lease(code : String, message : String) -> MigrationError {
  { denial_code: @contracts.DenialCode::LeaseFreshnessDenied, code, message }
}

///|
/// Map a `@pki.PkiError` deterministically to a structured `MigrationError`
/// preserving the frozen `@contracts.DenialCode` exit code contract (`DMT-018`).
pub fn pki_err_to_migration(e : @pki.PkiError) -> MigrationError {
  let denial_code = e.denial_code()
  match e {
    @pki.PkiError::VaultLocked(m) =>
      { denial_code, code: "VAULT_LOCKED", message: m }
    @pki.PkiError::RuntimeUnavailable(m) =>
      { denial_code, code: "PKI_RUNTIME_UNAVAILABLE", message: m }
    @pki.PkiError::DerMalformed(m) =>
      { denial_code, code: "DER_MALFORMED", message: m }
    @pki.PkiError::DerNonCanonical(m) =>
      { denial_code, code: "DER_NON_CANONICAL", message: m }
    @pki.PkiError::CborNonCanonical(m) =>
      { denial_code, code: "CBOR_NON_CANONICAL", message: m }
    @pki.PkiError::PemMalformed(m) =>
      { denial_code, code: "PEM_MALFORMED", message: m }
    @pki.PkiError::InvalidInput(m) =>
      { denial_code, code: "PKI_INVALID_INPUT", message: m }
    @pki.PkiError::SizeLimitExceeded(m) =>
      { denial_code, code: "PKI_SIZE_LIMIT_EXCEEDED", message: m }
    @pki.PkiError::SignatureInvalid(m) =>
      { denial_code, code: "SIGNATURE_INVALID", message: m }
    @pki.PkiError::UnpinnedAnchor(m) =>
      { denial_code, code: "UNPINNED_ANCHOR", message: m }
    @pki.PkiError::WrongIssuer(m) =>
      { denial_code, code: "WRONG_ISSUER", message: m }
    @pki.PkiError::DuplicateExtension(m) =>
      { denial_code, code: "DUPLICATE_EXTENSION", message: m }
    @pki.PkiError::UnknownCriticalExtension(m) =>
      { denial_code, code: "UNKNOWN_CRITICAL_EXTENSION", message: m }
    @pki.PkiError::WrongEku(m) => { denial_code, code: "WRONG_EKU", message: m }
    @pki.PkiError::ExcessPathLen(m) =>
      { denial_code, code: "EXCESS_PATH_LEN", message: m }
    @pki.PkiError::InvalidRoleOrder(m) =>
      { denial_code, code: "INVALID_ROLE_ORDER", message: m }
    @pki.PkiError::AttenuationViolation(m) =>
      { denial_code, code: "ATTENUATION_VIOLATION", message: m }
    @pki.PkiError::NameConstraintViolation(m) =>
      { denial_code, code: "NAME_CONSTRAINT_VIOLATION", message: m }
    @pki.PkiError::CertificateExpired(m) =>
      { denial_code, code: "CERTIFICATE_EXPIRED", message: m }
    @pki.PkiError::ClockRollback(m) =>
      { denial_code, code: "CLOCK_ROLLBACK", message: m }
    @pki.PkiError::TicketReplayed(m) =>
      { denial_code, code: "ENROLLMENT_TICKET_REPLAYED", message: m }
    @pki.PkiError::LaunchRevoked(m) =>
      { denial_code, code: "ENROLLMENT_TICKET_REVOKED_OR_EXPIRED", message: m }
    @pki.PkiError::PeerMismatch(m) =>
      { denial_code, code: "PEER_MISMATCH", message: m }
    @pki.PkiError::KeyMismatch(m) =>
      { denial_code, code: "KEY_MISMATCH", message: m }
    @pki.PkiError::QuorumInsufficient(m) =>
      { denial_code, code: "QUORUM_INSUFFICIENT", message: m }
    @pki.PkiError::UnauthorizedCaller(m) =>
      { denial_code, code: "UNAUTHORIZED_CALLER", message: m }
    @pki.PkiError::TrustEpochRollback(m) =>
      { denial_code, code: "TRUST_EPOCH_ROLLBACK", message: m }
    @pki.PkiError::HolderChanged(m) =>
      { denial_code, code: "HOLDER_CHANGED", message: m }
    @pki.PkiError::UnsupportedProvider(m) =>
      { denial_code, code: "UNSUPPORTED_PROVIDER", message: m }
    @pki.PkiError::BootstrapConflict(m) =>
      { denial_code, code: "BOOTSTRAP_CONFLICT", message: m }
    @pki.PkiError::SessionRevokedOrClosed(m) =>
      { denial_code, code: "SESSION_REVOKED_OR_CLOSED", message: m }
  }
}

///|
/// Map a `@ramdisk.DreamscapeError` from POSIX file/storage operations to
/// `MigrationError` preserving exit codes.
pub fn ramdisk_err_to_migration(e : @ramdisk.DreamscapeError) -> MigrationError {
  let code = e.code()
  let msg = e.message()
  match e.cli_exit_code() {
    2 => err_invalid(code, msg)
    3 => err_auth(code, msg)
    4 => err_quota(code, msg)
    5 => err_lease(code, msg)
    _ => err_runtime(code, msg)
  }
}

// ============================================================================
// Tenant-Scoped Hash-Chained Audit Receipt Log (`DMT-020`)
// ============================================================================

///|
pub struct AuditReceiptLog {
  priv sequences : Map[String, Int64]
  priv chain_heads : Map[String, String]
  priv receipts : Array[@contracts.ScopedAuditReceipt]
}

///|
pub fn AuditReceiptLog::new() -> AuditReceiptLog {
  { sequences: Map([]), chain_heads: Map([]), receipts: [] }
}

///|
pub fn AuditReceiptLog::emit(
  self : AuditReceiptLog,
  tenant_id : String,
  workspace_id : String,
  trust_epoch : Int64,
  holder_epoch : Int64,
  revocation_epoch : Int64,
  action : String,
  canonical_request : String,
  outcome_code : Int,
) -> @contracts.ScopedAuditReceipt {
  let prev_seq = match self.sequences.get(tenant_id) {
    Some(n) => n
    None => 0L
  }
  let next_seq = prev_seq + 1L
  let prev_head = match self.chain_heads.get(tenant_id) {
    Some(h) => h
    None => K15_GENESIS_PARENT_SENTINEL
  }
  // Hash request payload with previous chain head so raw secret/context bytes
  // never appear in emitted receipts.
  let digest_input = "dreamscape.audit.v030|" +
    len_prefixed(prev_head) +
    "|" +
    len_prefixed(tenant_id) +
    "|" +
    len_prefixed(workspace_id) +
    "|" +
    next_seq.to_string() +
    "|" +
    trust_epoch.to_string() +
    "|" +
    holder_epoch.to_string() +
    "|" +
    revocation_epoch.to_string() +
    "|" +
    len_prefixed(action) +
    "|" +
    outcome_code.to_string() +
    "|" +
    sha256_hex(canonical_request)
  let digest = sha256_hex(digest_input)
  let receipt : @contracts.ScopedAuditReceipt = {
    receipt_id: "rcpt-" + tenant_id + "-" + next_seq.to_string(),
    tenant_id,
    workspace_id,
    sequence: next_seq,
    trust_epoch,
    holder_epoch,
    revocation_epoch,
    action,
    request_digest_hex: digest,
    outcome_code,
  }
  self.sequences.set(tenant_id, next_seq)
  self.chain_heads.set(tenant_id, digest)
  self.receipts.push(receipt)
  receipt
}

///|
pub fn AuditReceiptLog::all_receipts(
  self : AuditReceiptLog,
) -> Array[@contracts.ScopedAuditReceipt] {
  self.receipts.copy()
}

///|
pub fn AuditReceiptLog::receipts_for_tenant(
  self : AuditReceiptLog,
  tenant_id : String,
) -> Array[@contracts.ScopedAuditReceipt] {
  let out : Array[@contracts.ScopedAuditReceipt] = []
  for r in self.receipts {
    if r.tenant_id == tenant_id {
      out.push(r)
    }
  }
  out
}

///|
pub fn AuditReceiptLog::chain_head(
  self : AuditReceiptLog,
  tenant_id : String,
) -> String {
  match self.chain_heads.get(tenant_id) {
    Some(h) => h
    None => K15_GENESIS_PARENT_SENTINEL
  }
}
