///|
/// Unified implementation-proof receipt lattice, pure-MoonBit FIPS 180-4 SHA-256
/// digest helper, canonical deterministic JSON serializer, and fail-closed verifier.

///|
#derive(Eq, Debug)
pub(all) enum ImplProofBackend {
  LeanBvDecide
  LlvmCtSmt
  Cbmc
  BinsecRel
  CryptoLine
  Saw
  Bitwuzla
}

///|
#derive(Eq, Debug)
pub(all) enum ImplProofStatus {
  Proved
  Refuted(String)
  Unsupported(String)
  ToolUnavailable(String)
  BudgetExceeded(String)
}

///|
#derive(Eq, Debug)
pub(all) struct ImplProofReceipt {
  obligation_id : String
  backend : ImplProofBackend
  status : ImplProofStatus
  target_path : String
  target_sha256 : String
  solver_version : String
  property_kind : String
  counterexample_summary : String
  timestamp_utc : String
}

///|
pub fn ImplProofBackend::canonical_name(self : ImplProofBackend) -> String {
  match self {
    LeanBvDecide => "lean_bv_decide"
    LlvmCtSmt => "llvm_ct_smt"
    Cbmc => "cbmc"
    BinsecRel => "binsec_rel"
    CryptoLine => "cryptoline"
    Saw => "saw"
    Bitwuzla => "bitwuzla"
  }
}

///|
/// Return true iff `tag` is one of the 10 canonical evidence vocabulary words.
pub fn is_canonical_evidence_word(tag : String) -> Bool {
  tag == "proved" ||
  tag == "passed" ||
  tag == "failed" ||
  tag == "disproved" ||
  tag == "counterexample" ||
  tag == "timeout" ||
  tag == "unknown" ||
  tag == "unsupported" ||
  tag == "cancelled" ||
  tag == "tool-error"
}

///|
/// Normalized canonical evidence status strictly within the 10-word vocabulary:
/// `proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`,
/// `unknown`, `unsupported`, `cancelled`, `tool-error`.
pub fn ImplProofStatus::canonical_tag(self : ImplProofStatus) -> String {
  match self {
    Proved => "proved"
    Refuted(_) => "disproved"
    Unsupported(_) => "unsupported"
    ToolUnavailable(_) => "tool-error"
    BudgetExceeded(_) => "timeout"
  }
}

///|
/// Legacy receipt status string preserved in `raw_status` for replay back-compat.
pub fn ImplProofStatus::legacy_tag(self : ImplProofStatus) -> String {
  match self {
    Proved => "proved"
    Refuted(_) => "refuted"
    Unsupported(_) => "unsupported"
    ToolUnavailable(_) => "tool_unavailable"
    BudgetExceeded(_) => "budget_exceeded"
  }
}

///|
pub fn ImplProofStatus::detail(self : ImplProofStatus) -> String {
  match self {
    Proved => ""
    Refuted(msg) => msg
    Unsupported(msg) => msg
    ToolUnavailable(msg) => msg
    BudgetExceeded(msg) => msg
  }
}

///|
pub fn ImplProofStatus::is_proved(self : ImplProofStatus) -> Bool {
  match self {
    Proved => true
    _ => false
  }
}

///|
fn is_valid_sha256_hex(s : String) -> Bool {
  if s.length() != 64 {
    return false
  }
  for i = 0; i < 64; i = i + 1 {
    let cu = s.code_unit_at(i).to_int()
    let is_digit = cu >= 48 && cu <= 57
    let is_lower_hex = cu >= 97 && cu <= 102
    if !(is_digit || is_lower_hex) {
      return false
    }
  }
  true
}

///|
fn is_blank_string(s : String) -> Bool {
  let len = s.length()
  for i = 0; i < len; i = i + 1 {
    let cu = s.code_unit_at(i).to_int()
    if cu != 32 && cu != 9 && cu != 10 && cu != 13 {
      return false
    }
  }
  true
}

///|
fn hex_nibble_char(n : Int) -> Char {
  let v = n & 0xF
  if v < 10 {
    Int::unsafe_to_char(48 + v)
  } else {
    Int::unsafe_to_char(87 + v)
  }
}

///|
fn json_escape_into(sb : StringBuilder, s : String) -> Unit {
  sb.write_char('"')
  let len = s.length()
  for i = 0; i < len; i = i + 1 {
    let cu = s.code_unit_at(i).to_int()
    match cu {
      34 => sb.write_string("\\\"")
      92 => sb.write_string("\\\\")
      8 => sb.write_string("\\b")
      12 => sb.write_string("\\f")
      10 => sb.write_string("\\n")
      13 => sb.write_string("\\r")
      9 => sb.write_string("\\t")
      _ =>
        if cu < 32 {
          sb.write_string("\\u00")
          sb.write_char(hex_nibble_char(cu >> 4))
          sb.write_char(hex_nibble_char(cu & 0xF))
        } else {
          sb.write_char(Int::unsafe_to_char(cu))
        }
    }
  }
  sb.write_char('"')
}

///|
/// Deterministic canonical JSON encoding with sorted top-level keys and escaped strings.
pub fn ImplProofReceipt::to_canonical_json(self : ImplProofReceipt) -> String {
  let sb = StringBuilder(capacity=512)
  sb.write_string("{\"backend\":")
  json_escape_into(sb, self.backend.canonical_name())
  sb.write_string(",\"counterexample_summary\":")
  json_escape_into(sb, self.counterexample_summary)
  sb.write_string(",\"obligation_id\":")
  json_escape_into(sb, self.obligation_id)
  sb.write_string(",\"property_kind\":")
  json_escape_into(sb, self.property_kind)
  sb.write_string(",\"raw_status\":")
  json_escape_into(sb, self.status.legacy_tag())
  sb.write_string(",\"solver_version\":")
  json_escape_into(sb, self.solver_version)
  sb.write_string(",\"status\":")
  json_escape_into(sb, self.status.canonical_tag())
  sb.write_string(",\"status_detail\":")
  json_escape_into(sb, self.status.detail())
  sb.write_string(",\"target_path\":")
  json_escape_into(sb, self.target_path)
  sb.write_string(",\"target_sha256\":")
  json_escape_into(sb, self.target_sha256)
  sb.write_string(",\"timestamp_utc\":")
  json_escape_into(sb, self.timestamp_utc)
  sb.write_char('}')
  sb.to_string()
}

fn is_all_zero_hex(s : String) -> Bool {
  if s.length() != 64 {
    return false
  }
  for i = 0; i < 64; i = i + 1 {
    if s.code_unit_at(i).to_int() != 48 {
      return false
    }
  }
  true
}

///|
/// Fail-closed implementation proof receipt verifier.
/// Rejects any non-`Proved` status (including `Unsupported`, `Refuted`,
/// `ToolUnavailable`, `BudgetExceeded`), target SHA-256 mismatch, all-zero or
/// malformed digest, empty solver version, or empty metadata fields.
pub fn verify_impl_proof_receipt(
  receipt : ImplProofReceipt,
  expected_target_sha256 : String,
) -> Result[Unit, String] {
  if is_blank_string(receipt.obligation_id) {
    return Err("receipt rejected: empty obligation_id")
  }
  if is_blank_string(receipt.target_path) {
    return Err("receipt rejected: empty target_path")
  }
  if is_blank_string(receipt.property_kind) {
    return Err("receipt rejected: empty property_kind")
  }
  if is_blank_string(receipt.solver_version) {
    return Err("receipt rejected: empty solver_version")
  }
  if is_blank_string(receipt.timestamp_utc) {
    return Err("receipt rejected: empty timestamp_utc")
  }
  if !is_valid_sha256_hex(expected_target_sha256) || is_all_zero_hex(expected_target_sha256) {
    return Err("receipt rejected: expected_target_sha256 is malformed or all-zero")
  }
  if !is_valid_sha256_hex(receipt.target_sha256) || is_all_zero_hex(receipt.target_sha256) {
    return Err("receipt rejected: receipt target_sha256 is malformed or all-zero")
  }
  if receipt.target_sha256 != expected_target_sha256 {
    return Err(
      "receipt rejected: target_sha256 mismatch (got \{receipt.target_sha256}, expected \{expected_target_sha256})",
    )
  }
  match receipt.status {
    Proved => Ok(())
    Refuted(reason) => Err("receipt rejected: obligation refuted: \{reason}")
    Unsupported(reason) =>
      Err("receipt rejected: unsupported target construct (fail-closed): \{reason}")
    ToolUnavailable(reason) =>
      Err("receipt rejected: tool unavailable (fail-closed): \{reason}")
    BudgetExceeded(reason) =>
      Err("receipt rejected: solver budget exceeded: \{reason}")
  }
}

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
fn rotr32(x : UInt, n : Int) -> UInt {
  (x >> n) | (x << (32 - n))
}

///|
fn sha256_compress(state : FixedArray[UInt], block : FixedArray[Byte]) -> Unit {
  let w = FixedArray::make(64, 0U)
  for i = 0; i < 16; i = i + 1 {
    let o = i * 4
    w[i] = (block[o].to_uint() << 24) |
      (block[o + 1].to_uint() << 16) |
      (block[o + 2].to_uint() << 8) |
      block[o + 3].to_uint()
  }
  for i = 16; i < 64; i = i + 1 {
    let s0 = rotr32(w[i - 15], 7) ^ rotr32(w[i - 15], 18) ^ (w[i - 15] >> 3)
    let s1 = rotr32(w[i - 2], 17) ^ rotr32(w[i - 2], 19) ^ (w[i - 2] >> 10)
    w[i] = w[i - 16] + s0 + w[i - 7] + s1
  }
  let mut a = state[0]
  let mut b = state[1]
  let mut c = state[2]
  let mut d = state[3]
  let mut e = state[4]
  let mut f = state[5]
  let mut g = state[6]
  let mut h = state[7]
  for i = 0; i < 64; i = i + 1 {
    let big_s1 = rotr32(e, 6) ^ rotr32(e, 11) ^ rotr32(e, 25)
    let ch = (e & f) ^ (e.lnot() & g)
    let temp1 = h + big_s1 + ch + sha256_k[i] + w[i]
    let big_s0 = rotr32(a, 2) ^ rotr32(a, 13) ^ rotr32(a, 22)
    let maj = (a & b) ^ (a & c) ^ (b & c)
    let temp2 = big_s0 + maj
    h = g
    g = f
    f = e
    e = d + temp1
    d = c
    c = b
    b = a
    a = temp1 + temp2
  }
  state[0] = state[0] + a
  state[1] = state[1] + b
  state[2] = state[2] + c
  state[3] = state[3] + d
  state[4] = state[4] + e
  state[5] = state[5] + f
  state[6] = state[6] + g
  state[7] = state[7] + h
}

///|
/// Pure portable FIPS 180-4 SHA-256 returning 64 lowercase hexadecimal chars.
pub fn sha256_bytes_hex(data : Bytes) -> String {
  let state : FixedArray[UInt] = [
    0x6a09e667U, 0xbb67ae85U, 0x3c6ef372U, 0xa54ff53aU,
    0x510e527fU, 0x9b05688cU, 0x1f83d9abU, 0x5be0cd19U,
  ]
  let block = FixedArray::make(64, b'\x00')
  let len = data.length()
  let mut offset = 0
  while offset + 64 <= len {
    for i = 0; i < 64; i = i + 1 {
      block[i] = data[offset + i]
    }
    sha256_compress(state, block)
    offset = offset + 64
  }
  let rem = len - offset
  for i = 0; i < 64; i = i + 1 {
    block[i] = b'\x00'
  }
  for i = 0; i < rem; i = i + 1 {
    block[i] = data[offset + i]
  }
  block[rem] = b'\x80'
  if rem >= 56 {
    sha256_compress(state, block)
    for i = 0; i < 64; i = i + 1 {
      block[i] = b'\x00'
    }
  }
  let bit_len = len.to_uint64() * 8UL
  block[56] = ((bit_len >> 56) & 0xFFUL).to_byte()
  block[57] = ((bit_len >> 48) & 0xFFUL).to_byte()
  block[58] = ((bit_len >> 40) & 0xFFUL).to_byte()
  block[59] = ((bit_len >> 32) & 0xFFUL).to_byte()
  block[60] = ((bit_len >> 24) & 0xFFUL).to_byte()
  block[61] = ((bit_len >> 16) & 0xFFUL).to_byte()
  block[62] = ((bit_len >> 8) & 0xFFUL).to_byte()
  block[63] = (bit_len & 0xFFUL).to_byte()
  sha256_compress(state, block)
  let sb = StringBuilder(capacity=64)
  for i = 0; i < 8; i = i + 1 {
    let word = state[i]
    for shift = 28; shift >= 0; shift = shift - 4 {
      let nib = ((word >> shift) & 0xFU).reinterpret_as_int()
      sb.write_char(hex_nibble_char(nib))
    }
  }
  sb.to_string()
}

///|
/// Pure portable UTF-8 SHA-256 digest returning 64 lowercase hexadecimal chars.
pub fn sha256_utf8_hex(text : String) -> String {
  sha256_bytes_hex(@utf8.encode(text))
}
