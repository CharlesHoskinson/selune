///|
/// Pure portable FIPS 180-4 SHA-256 and canonical length-prefixed framing
/// shared across all 4 targets (`native`, `wasm`, `wasm-gc`, `js`) with
/// bit-for-bit identical digests.

///|
let sha256_k : FixedArray[UInt] = [
  0x428a2f98U, 0x71374491U, 0xb5c0fbcfU, 0xe9b5dba5U, 0x3956c25bU, 0x59f111f1U, 0x923f82a4U,
  0xab1c5ed5U, 0xd807aa98U, 0x12835b01U, 0x243185beU, 0x550c7dc3U, 0x72be5d74U, 0x80deb1feU,
  0x9bdc06a7U, 0xc19bf174U, 0xe49b69c1U, 0xefbe4786U, 0x0fc19dc6U, 0x240ca1ccU, 0x2de92c6fU,
  0x4a7484aaU, 0x5cb0a9dcU, 0x76f988daU, 0x983e5152U, 0xa831c66dU, 0xb00327c8U, 0xbf597fc7U,
  0xc6e00bf3U, 0xd5a79147U, 0x06ca6351U, 0x14292967U, 0x27b70a85U, 0x2e1b2138U, 0x4d2c6dfcU,
  0x53380d13U, 0x650a7354U, 0x766a0abbU, 0x81c2c92eU, 0x92722c85U, 0xa2bfe8a1U, 0xa81a664bU,
  0xc24b8b70U, 0xc76c51a3U, 0xd192e819U, 0xd6990624U, 0xf40e3585U, 0x106aa070U, 0x19a4c116U,
  0x1e376c08U, 0x2748774cU, 0x34b0bcb5U, 0x391c0cb3U, 0x4ed8aa4aU, 0x5b9cca4fU, 0x682e6ff3U,
  0x748f82eeU, 0x78a5636fU, 0x84c87814U, 0x8cc70208U, 0x90befffaU, 0xa4506cebU, 0xbef9a3f7U,
  0xc67178f2U,
]

///|
fn rotr32(x : UInt, n : Int) -> UInt {
  (x >> n) | (x << (32 - n))
}

///|
pub fn sha256_bytes(data : Bytes) -> @ct.Digest32 {
  let msg_len = data.length()
  let bit_len : UInt64 = msg_len.to_uint64() * 8UL
  let rem = (msg_len + 9) % 64
  let pad_zeros = if rem == 0 { 0 } else { 64 - rem }
  let total_len = msg_len + 1 + pad_zeros + 8
  let buf = FixedArray::make(total_len, b'\x00')
  for i = 0; i < msg_len; i = i + 1 {
    buf[i] = data[i]
  }
  buf[msg_len] = b'\x80'
  for i = 0; i < 8; i = i + 1 {
    let shift = (7 - i) * 8
    buf[total_len - 8 + i] = ((bit_len >> shift) & 0xFFUL).to_byte()
  }

  let mut h0 = 0x6a09e667U
  let mut h1 = 0xbb67ae85U
  let mut h2 = 0x3c6ef372U
  let mut h3 = 0xa54ff53aU
  let mut h4 = 0x510e527fU
  let mut h5 = 0x9b05688cU
  let mut h6 = 0x1f83d9abU
  let mut h7 = 0x5be0cd19U

  let w = FixedArray::make(64, 0U)
  for offset = 0; offset < total_len; offset = offset + 64 {
    for i = 0; i < 16; i = i + 1 {
      let idx = offset + i * 4
      w[i] = (buf[idx].to_uint() << 24) |
        (buf[idx + 1].to_uint() << 16) |
        (buf[idx + 2].to_uint() << 8) |
        buf[idx + 3].to_uint()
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
      let big_s1 = rotr32(e, 6) ^ rotr32(e, 11) ^ rotr32(e, 25)
      let ch = (e & f) ^ ((e ^ 0xFFFFFFFFU) & g)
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

    h0 = h0 + a
    h1 = h1 + b
    h2 = h2 + c
    h3 = h3 + d
    h4 = h4 + e
    h5 = h5 + f
    h6 = h6 + g
    h7 = h7 + h
  }

  let out = FixedArray::make(32, b'\x00')
  let hs : FixedArray[UInt] = [h0, h1, h2, h3, h4, h5, h6, h7]
  for i = 0; i < 8; i = i + 1 {
    let v = hs[i]
    out[i * 4] = ((v >> 24) & 0xFFU).to_byte()
    out[i * 4 + 1] = ((v >> 16) & 0xFFU).to_byte()
    out[i * 4 + 2] = ((v >> 8) & 0xFFU).to_byte()
    out[i * 4 + 3] = (v & 0xFFU).to_byte()
  }
  @ct.Digest32::from_fixed(out).unwrap()
}

///|
pub fn sha256_utf8(input : String) -> @ct.Digest32 {
  sha256_bytes(@utf8.encode(input))
}

///|
pub fn sha256_utf8_hex(input : String) -> String {
  sha256_utf8(input).to_hex()
}

///|
/// Length-prefixed domain-separated canonical field writer for unambiguous digests.
pub struct CanonicalEncoder {
  buf : StringBuilder
}

///|
pub fn CanonicalEncoder::new(domain : String) -> CanonicalEncoder {
  let sb = StringBuilder(capacity=256)
  sb.write_string("selune-v030-alg:")
  sb.write_string(domain.length().to_string())
  sb.write_char(':')
  sb.write_string(domain)
  sb.write_char('|')
  { buf: sb }
}

///|
pub fn CanonicalEncoder::field(
  self : CanonicalEncoder,
  tag : String,
  value : String,
) -> Unit {
  self.buf.write_string(tag)
  self.buf.write_char('=')
  self.buf.write_string(value.length().to_string())
  self.buf.write_char(':')
  self.buf.write_string(value)
  self.buf.write_char(';')
}

///|
pub fn CanonicalEncoder::int_field(
  self : CanonicalEncoder,
  tag : String,
  value : Int,
) -> Unit {
  self.field(tag, value.to_string())
}

///|
pub fn CanonicalEncoder::int64_field(
  self : CanonicalEncoder,
  tag : String,
  value : Int64,
) -> Unit {
  self.field(tag, value.to_string())
}

///|
pub fn CanonicalEncoder::bool_field(
  self : CanonicalEncoder,
  tag : String,
  value : Bool,
) -> Unit {
  self.field(tag, if value { "1" } else { "0" })
}

///|
pub fn CanonicalEncoder::list_field(
  self : CanonicalEncoder,
  tag : String,
  values : Array[String],
) -> Unit {
  self.buf.write_string(tag)
  self.buf.write_char('[')
  self.buf.write_string(values.length().to_string())
  self.buf.write_char(']')
  for v in values {
    self.buf.write_string(v.length().to_string())
    self.buf.write_char(':')
    self.buf.write_string(v)
    self.buf.write_char(',')
  }
  self.buf.write_char(';')
}

///|
pub fn CanonicalEncoder::to_string(self : CanonicalEncoder) -> String {
  self.buf.to_string()
}

///|
pub fn CanonicalEncoder::digest(self : CanonicalEncoder) -> @ct.Digest32 {
  sha256_utf8(self.buf.to_string())
}

///|
/// Deterministic lexicographic insertion sort for canonical key ordering.
pub fn sort_strings(items : Array[String]) -> Array[String] {
  let out = items.copy()
  let n = out.length()
  for i = 1; i < n; i = i + 1 {
    let key = out[i]
    let mut j = i - 1
    while j >= 0 && out[j] > key {
      out[j + 1] = out[j]
      j = j - 1
    }
    out[j + 1] = key
  }
  out
}

///|
pub fn suite_label(suite : @ct.CryptoSuite) -> String {
  match suite {
    @ct.CryptoSuite::Sha256 => "Sha256"
    @ct.CryptoSuite::Ed25519Pure => "Ed25519Pure"
    @ct.CryptoSuite::ChaCha20Poly1305 => "ChaCha20Poly1305"
    @ct.CryptoSuite::X25519Wrap => "X25519Wrap"
    @ct.CryptoSuite::FrostEd25519 => "FrostEd25519"
  }
}

///|
/// Canonicalize ASCII uppercase hex digits (`A`..`F`) to lowercase (`a`..`f`)
/// so identical physical nonce bytes cannot bypass collision checks via case (`RB-28`).
pub fn canonicalize_hex_lower(s : String) -> String {
  let sb = StringBuilder(capacity=s.length())
  for ch in s {
    if ch >= 'A' && ch <= 'Z' {
      let lower_code = ch.to_int() + ('a'.to_int() - 'A'.to_int())
      sb.write_char(Int::unsafe_to_char(lower_code))
    } else {
      sb.write_char(ch)
    }
  }
  sb.to_string()
}

///|
/// Return true iff `s` is a canonical 64-character lowercase hexadecimal SHA-256 digest.
pub fn is_valid_sha256_hex(s : String) -> Bool {
  if s.length() != 64 {
    return false
  }
  for ch in s {
    let ok = (ch >= '0' && ch <= '9') || (ch >= 'a' && ch <= 'f')
    if !ok {
      return false
    }
  }
  true
}

///|
pub fn nonce_identity_key(nonce : @ct.NonceIdentity) -> String {
  let enc = CanonicalEncoder::new("nonce-id")
  enc.field("key_id", nonce.key_id)
  enc.int64_field("key_epoch", nonce.key_epoch)
  enc.field("nonce_hex", canonicalize_hex_lower(nonce.nonce_hex))
  enc.to_string()
}
