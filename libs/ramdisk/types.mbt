///|
/// Shared Domain Types, Errors, Cryptography (FIPS 180-4 SHA-256 & RFC 4231 HMAC-SHA-256),
/// and Path/JSON Helpers for Dreamscape (`hoskinson/agentic_ramdisk`).

///|
#derive(Eq, Debug)
pub(all) enum DreamscapeError {
  InvalidInput(String)
  OwnerActionRequired(String)
  AuthorizationDenied(String)
  AdmissionDenied(String)
  CapacityExceeded(String)
  MountInvalid(String)
  WorkspaceScopeError(String)
  StaleGeneration(String)
  ReceiptConflict(String)
  AuthorityConflict(String)
  PinnedBudgetOverflow(String)
  LeaseExpired(String)
  LeaseTampered(String)
  OntologyValidationFailed(String)
  CycleDetected(String)
  CorruptStorage(String)
  StorageError(String)
  HostCommandError(String)
  UnsupportedOperation(String)
}

///|
pub fn DreamscapeError::code(self : DreamscapeError) -> String {
  match self {
    InvalidInput(_) => "INVALID_INPUT"
    OwnerActionRequired(_) => "OWNER_ACTION_REQUIRED"
    AuthorizationDenied(_) => "AUTHORIZATION_DENIED"
    AdmissionDenied(_) => "ADMISSION_DENIED"
    CapacityExceeded(_) => "CAPACITY_EXCEEDED"
    MountInvalid(_) => "MOUNT_INVALID"
    WorkspaceScopeError(_) => "WORKSPACE_SCOPE_ERROR"
    StaleGeneration(_) => "STALE_GENERATION"
    ReceiptConflict(_) => "RECEIPT_CONFLICT"
    AuthorityConflict(_) => "AUTHORITY_CONFLICT"
    PinnedBudgetOverflow(_) => "PINNED_BUDGET_OVERFLOW"
    LeaseExpired(_) => "LEASE_EXPIRED"
    LeaseTampered(_) => "LEASE_TAMPERED"
    OntologyValidationFailed(_) => "ONTOLOGY_VALIDATION_FAILED"
    CycleDetected(_) => "CYCLE_DETECTED"
    CorruptStorage(_) => "CORRUPT_STORAGE"
    StorageError(_) => "STORAGE_ERROR"
    HostCommandError(_) => "HOST_COMMAND_ERROR"
    UnsupportedOperation(_) => "UNSUPPORTED_OPERATION"
  }
}

///|
pub fn DreamscapeError::message(self : DreamscapeError) -> String {
  match self {
    InvalidInput(m)
    | OwnerActionRequired(m)
    | AuthorizationDenied(m)
    | AdmissionDenied(m)
    | CapacityExceeded(m)
    | MountInvalid(m)
    | WorkspaceScopeError(m)
    | StaleGeneration(m)
    | ReceiptConflict(m)
    | AuthorityConflict(m)
    | PinnedBudgetOverflow(m)
    | LeaseExpired(m)
    | LeaseTampered(m)
    | OntologyValidationFailed(m)
    | CycleDetected(m)
    | CorruptStorage(m)
    | StorageError(m)
    | HostCommandError(m)
    | UnsupportedOperation(m) => m
  }
}

///|
#derive(Eq, Debug)
pub(all) enum Severity {
  Healthy
  Warning
  Critical
}

///|
pub fn Severity::label(self : Severity) -> String {
  match self {
    Healthy => "healthy"
    Warning => "warning"
    Critical => "critical"
  }
}

///|
#derive(Eq, Debug)
pub(all) enum ContextTier {
  Tier0Authority
  Tier1Workflow
  Tier2Compaction
  Tier3Evidence
}

///|
pub fn ContextTier::to_int(self : ContextTier) -> Int {
  match self {
    Tier0Authority => 0
    Tier1Workflow => 1
    Tier2Compaction => 2
    Tier3Evidence => 3
  }
}

///|
#derive(Eq, Debug)
pub(all) enum TrustClass {
  OwnerAuthenticated
  VerifiedReceipt
  SystemCheckpoint
  UntrustedEvidence
  Quarantined
}

///|
pub fn TrustClass::label(self : TrustClass) -> String {
  match self {
    OwnerAuthenticated => "owner_authenticated"
    VerifiedReceipt => "verified_receipt"
    SystemCheckpoint => "system_checkpoint"
    UntrustedEvidence => "untrusted_evidence"
    Quarantined => "quarantined"
  }
}

///|
#derive(Eq, Debug)
pub(all) enum StorageOrigin {
  RamTmpfsProjection
  SsdAuthoritativeFallback
  SsdDirect
}

///|
pub fn StorageOrigin::label(self : StorageOrigin) -> String {
  match self {
    RamTmpfsProjection => "ram_tmpfs_projection"
    SsdAuthoritativeFallback => "ssd_authoritative_fallback"
    SsdDirect => "ssd_direct"
  }
}

///|
/// Kernel-verified 80% occupancy check (re-exported for shared use across modules).
pub fn is_mount_over_cutover(size : Int64, used : Int64) -> Bool {
  @proofs.scratch_cutover(size, used)
}

// ============================================================================
// Operating Profile Constants (`proposal.md` & `research-synthesis.md`)
// ============================================================================

///|
pub const GIB : Int64 = 1_073_741_824L

///|
pub const MIB : Int64 = 1_048_576L

///|
pub const DEFAULT_MOUNT_MAX_BYTES : Int64 = 34_359_738_368L // 32 GiB

///|
pub const DEFAULT_CONTEXT_RAM_CAP_BYTES : Int64 = 536_870_912L // 512 MiB

///|
pub const DEFAULT_WORKSPACE_RAM_CAP_BYTES : Int64 = 67_108_864L // 64 MiB

///|
pub const DEFAULT_PACKET_TOKEN_LIMIT : Int = 8192

///|
pub const DEFAULT_TIER0_TOKEN_LIMIT : Int = 4096

///|
pub const DEFAULT_TIER1_TOKEN_LIMIT : Int = 1536

///|
pub const DEFAULT_TIER2_TOKEN_LIMIT : Int = 1024

///|
pub const DEFAULT_TIER3_TOKEN_LIMIT : Int = 1024

///|
pub const DEFAULT_FRAMING_TOKEN_LIMIT : Int = 512

///|
pub const DEFAULT_LEASE_MAX_TURNS : Int64 = 30L

///|
pub const DEFAULT_LEASE_MAX_TOKENS : Int64 = 64_000L

///|
pub const DEFAULT_LEASE_MAX_AGE_MS : Int64 = 1_800_000L // 30 minutes

///|
pub const DEFAULT_HOT_GRAPH_MAX_HOPS : Int64 = 4L

///|
pub const DEFAULT_HOT_GRAPH_MAX_VISITED : Int64 = 128L

///|
pub const DEFAULT_HOT_GRAPH_MAX_EDGES : Int64 = 512L

///|
pub const DEFAULT_HOT_GRAPH_MAX_RESULTS : Int = 64

// ============================================================================
// Pure-MoonBit FIPS 180-4 SHA-256 & RFC 4231 HMAC-SHA-256 (Zero External Deps)
// ============================================================================

///|
let sha256_k : FixedArray[UInt] = [
  0x428a2f98U, 0x71374491U, 0xb5c0fbcfU, 0xe9b5dba5U, 0x3956c25bU, 0x59f111f1U, 0x923f82a4U, 0xab1c5ed5U,
  0xd807aa98U, 0x12835b01U, 0x243185beU, 0x550c7dc3U, 0x72be5d74U, 0x80deb1feU, 0x9bdc06a7U, 0xc19bf174U,
  0xe49b69c1U, 0xefbe4786U, 0x0fc19dc6U, 0x240ca1ccU, 0x2de92c6fU, 0x4a7484aaU, 0x5cb0a9dcU, 0x76f988daU,
  0x983e5152U, 0xa831c66dU, 0xb00327c8U, 0xbf597fc7U, 0xc6e00bf3U, 0xd5a79147U, 0x06ca6351U, 0x14292967U,
  0x27b70a85U, 0x2e1b2138U, 0x4d2c6dfcU, 0x53380d13U, 0x650a7354U, 0x766a0abbU, 0x81c2c92eU, 0x92722c85U,
  0xa2bfe8a1U, 0xa81a664bU, 0xc24b8b70U, 0xc76c51a3U, 0xd192e819U, 0xd6990624U, 0xf40e3585U, 0x106aa070U,
  0x19a4c116U, 0x1e376c08U, 0x2748774cU, 0x34b0bcb5U, 0x391c0cb3U, 0x4ed8aa4aU, 0x5b9cca4fU, 0x682e6ff3U,
  0x748f82eeU, 0x78a5636fU, 0x84c87814U, 0x8cc70208U, 0x90befffaU, 0xa4506cebU, 0xbef9a3f7U, 0xc67178f2U,
]

///|
fn rotr32(x : UInt, n : Int) -> UInt {
  (x >> n) | (x << (32 - n))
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
let hex_chars : FixedArray[Char] = [
  '0', '1', '2', '3', '4', '5', '6', '7', '8', '9', 'a', 'b', 'c', 'd', 'e', 'f',
]

///|
pub fn bytes_to_hex(bs : Bytes) -> String {
  let sb = StringBuilder()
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
pub fn hmac_sha256_bytes(key : Bytes, msg : Bytes) -> Bytes {
  let k_block : FixedArray[Byte] = FixedArray::make(64, b'\x00')
  let eff_key = if key.length() > 64 { sha256_bytes(key) } else { key }
  for i = 0; i < eff_key.length(); i = i + 1 {
    k_block[i] = eff_key[i]
  }
  let inner_buf : FixedArray[Byte] = FixedArray::make(64 + msg.length(), b'\x00')
  for i = 0; i < 64; i = i + 1 {
    inner_buf[i] = (k_block[i].to_int() ^ 0x36).to_byte()
  }
  for i = 0; i < msg.length(); i = i + 1 {
    inner_buf[64 + i] = msg[i]
  }
  let inner_hash = sha256_bytes(Bytes::makei(inner_buf.length(), fn(i) { inner_buf[i] }))
  let outer_buf : FixedArray[Byte] = FixedArray::make(96, b'\x00')
  for i = 0; i < 64; i = i + 1 {
    outer_buf[i] = (k_block[i].to_int() ^ 0x5c).to_byte()
  }
  for i = 0; i < 32; i = i + 1 {
    outer_buf[64 + i] = inner_hash[i]
  }
  sha256_bytes(Bytes::makei(96, fn(i) { outer_buf[i] }))
}

///|
pub fn hmac_sha256_hex(key : String, msg : String) -> String {
  bytes_to_hex(hmac_sha256_bytes(str_to_utf8(key), str_to_utf8(msg)))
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
// Path & JSON Utility Helpers
// ============================================================================

///|
pub fn parent_dir(path : String) -> String {
  let chars : Array[Char] = path.to_array()
  let mut end = chars.length()
  while end > 1 && chars[end - 1] == '/' {
    end = end - 1
  }
  let mut i = end - 1
  while i >= 0 {
    if chars[i] == '/' {
      if i == 0 {
        return "/"
      }
      let sb = StringBuilder()
      for j = 0; j < i; j = j + 1 {
        sb.write_char(chars[j])
      }
      return sb.to_string()
    }
    i = i - 1
  }
  "."
}

///|
pub fn path_join(a : String, b : String) -> String {
  if a.length() == 0 {
    return b
  }
  if b.length() == 0 {
    return a
  }
  let ac = a.to_array()
  if ac[ac.length() - 1] == '/' {
    a + b
  } else {
    a + "/" + b
  }
}

///|
pub fn is_safe_relative_path(rel : String) -> Bool {
  if rel.length() == 0 {
    return false
  }
  let chars = rel.to_array()
  if chars[0] == '/' {
    return false
  }
  for c in chars {
    if c == '\u0000' {
      return false
    }
  }
  for part in rel.split("/") {
    let s = part.to_owned()
    if s == ".." || s == "." {
      return false
    }
  }
  true
}

///|
pub fn json_quote(s : String) -> String {
  let sb = StringBuilder()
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
  let sb = StringBuilder()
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
  let sb = StringBuilder()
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
/// Return the native command exit status for a typed failure.
pub fn DreamscapeError::cli_exit_code(err : DreamscapeError) -> Int {
  match err {
    InvalidInput(_) => 2
    OwnerActionRequired(_) | AuthorizationDenied(_) => 3
    AdmissionDenied(_) | CapacityExceeded(_) | PinnedBudgetOverflow(_) =>
      4
    LeaseExpired(_) | LeaseTampered(_) => 5
    MountInvalid(_)
    | WorkspaceScopeError(_)
    | StaleGeneration(_)
    | ReceiptConflict(_)
    | AuthorityConflict(_)
    | OntologyValidationFailed(_)
    | CycleDetected(_)
    | CorruptStorage(_)
    | StorageError(_)
    | HostCommandError(_)
    | UnsupportedOperation(_) => 1
  }
}

///|
pub fn DreamscapeError::cli_diagnostic_json(err : DreamscapeError) -> String {
  let code = err.cli_exit_code()
  let err_obj = json_kv_obj([
    ("code", json_quote(err.code())),
    ("exit_code", code.to_string()),
    ("message", json_quote(err.message())),
  ])
  json_kv_obj([("ok", "false"), ("error", err_obj)])
}
