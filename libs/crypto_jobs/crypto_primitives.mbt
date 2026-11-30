///|
/// Pure portable cryptographic primitives for `hoskinson/agentic_crypto_jobs` (`SCR-036`):
/// - FIPS 180-4 SHA-256 & SHA-512
/// - RFC 2104 HMAC-SHA256 & RFC 5869 HKDF-SHA256
/// - RFC 8439 ChaCha20-Poly1305 AEAD
/// - RFC 7748 X25519 ECDH (constant-time Montgomery ladder over F_{2^255-19})
/// - RFC 8032 Ed25519 PureEdDSA (strict canonical verification)
/// - Canonical length-prefixed encoding, explicit UTF-8 lexicographical comparator,
///   and constant-time byte comparison.
/// Zero FFI and zero ambient I/O so `native`, `wasm`, `wasm-gc`, and `js` match bit-for-bit.

///|
/// Explicit UTF-8 byte-order lexicographical string comparator.
/// Required because MoonBit `String::compare` is shortlex (length-first).
pub fn lex_compare(a : String, b : String) -> Int {
  let ab = @utf8.encode(a)
  let bb = @utf8.encode(b)
  let min_len = if ab.length() < bb.length() { ab.length() } else { bb.length() }
  for i = 0; i < min_len; i = i + 1 {
    let ai = ab[i].to_int()
    let bi = bb[i].to_int()
    if ai < bi {
      return -1
    }
    if ai > bi {
      return 1
    }
  }
  if ab.length() < bb.length() {
    -1
  } else if ab.length() > bb.length() {
    1
  } else {
    0
  }
}

///|
/// Constant-time equality over two byte slices (length mismatch returns false immediately;
/// equal-length slices accumulate XOR across all bytes without early exit).
pub fn ct_equal_bytes(a : Bytes, b : Bytes) -> Bool {
  if a.length() != b.length() {
    return false
  }
  let mut diff = 0
  for i = 0; i < a.length(); i = i + 1 {
    diff = diff | (a[i].to_int() ^ b[i].to_int())
  }
  diff == 0
}

///|
/// Constant-time equality over two fixed byte arrays.
pub fn ct_equal_fixed(a : FixedArray[Byte], b : FixedArray[Byte]) -> Bool {
  if a.length() != b.length() {
    return false
  }
  let mut diff = 0
  for i = 0; i < a.length(); i = i + 1 {
    diff = diff | (a[i].to_int() ^ b[i].to_int())
  }
  diff == 0
}

///|
/// Constant-time check for an all-zero fixed byte array.
pub fn ct_is_all_zero_fixed(a : FixedArray[Byte]) -> Bool {
  let mut acc = 0
  for i = 0; i < a.length(); i = i + 1 {
    acc = acc | a[i].to_int()
  }
  acc == 0
}

///|
/// Encode bytes as lowercase hex string.
pub fn bytes_to_hex(src : Bytes) -> String {
  let lut = "0123456789abcdef"
  let sb = StringBuilder(capacity=src.length() * 2)
  for i = 0; i < src.length(); i = i + 1 {
    let b = src[i].to_int()
    sb.write_char(lut.get_char((b >> 4) & 0xF).unwrap())
    sb.write_char(lut.get_char(b & 0xF).unwrap())
  }
  sb.to_string()
}

///|
/// Encode fixed byte array as lowercase hex string.
pub fn fixed_to_hex(src : FixedArray[Byte]) -> String {
  bytes_to_hex(Bytes::from_array(src))
}

///|
fn hex_nibble(code : Int) -> Int {
  if code >= 48 && code <= 57 {
    code - 48
  } else if code >= 97 && code <= 102 {
    code - 97 + 10
  } else if code >= 65 && code <= 70 {
    code - 65 + 10
  } else {
    -1
  }
}

///|
/// Decode hex string (case-insensitive) into bytes. Returns `None` on odd length or invalid char.
pub fn hex_to_bytes(hex : String) -> Bytes? {
  if hex.length() % 2 != 0 {
    return None
  }
  let n = hex.length() / 2
  let out = FixedArray::make(n, b'\x00')
  for i = 0; i < n; i = i + 1 {
    let hi = hex_nibble(hex[i * 2].to_int())
    let lo = hex_nibble(hex[i * 2 + 1].to_int())
    if hi < 0 || lo < 0 {
      return None
    }
    out[i] = ((hi << 4) | lo).to_byte()
  }
  Some(Bytes::from_array(out))
}

///|
/// Decode hex string into an exact-length `FixedArray[Byte]`.
pub fn hex_to_fixed(hex : String, expected_len : Int) -> FixedArray[Byte]? {
  match hex_to_bytes(hex) {
    None => None
    Some(b) => {
      if b.length() != expected_len {
        return None
      }
      let out = FixedArray::make(expected_len, b'\x00')
      for i = 0; i < expected_len; i = i + 1 {
        out[i] = b[i]
      }
      Some(out)
    }
  }
}

///|
/// Copy a `FixedArray[Byte]` defensively so callers cannot alias internal key material.
pub fn clone_fixed(src : FixedArray[Byte]) -> FixedArray[Byte] {
  let out = FixedArray::make(src.length(), b'\x00')
  for i = 0; i < src.length(); i = i + 1 {
    out[i] = src[i]
  }
  out
}

///|
/// Overwrite every byte of a mutable `FixedArray[Byte]` with zero bytes to scrub ephemeral key material.
pub fn zeroize_fixed(buf : FixedArray[Byte]) -> Unit {
  for i = 0; i < buf.length(); i = i + 1 {
    buf[i] = b'\x00'
  }
}

///|
/// Convert `Bytes` of exact expected length into a freshly copied `FixedArray[Byte]`.
pub fn bytes_to_fixed(src : Bytes, expected_len : Int) -> FixedArray[Byte]? {
  if src.length() != expected_len {
    return None
  }
  let out = FixedArray::make(expected_len, b'\x00')
  for i = 0; i < expected_len; i = i + 1 {
    out[i] = src[i]
  }
  Some(out)
}

///|
/// Canonical binary encoder with explicit big-endian length-prefixed framing so
/// concatenated fields are unambiguously domain-separated.
pub struct CanonicalEncoder {
  buf : Array[Byte]
}

///|
pub fn CanonicalEncoder::new() -> CanonicalEncoder {
  { buf: [] }
}

///|
pub fn CanonicalEncoder::write_u32_be(self : CanonicalEncoder, v : Int) -> Unit {
  let u = v.reinterpret_as_uint()
  self.buf.push(((u >> 24) & 0xFFU).to_byte())
  self.buf.push(((u >> 16) & 0xFFU).to_byte())
  self.buf.push(((u >> 8) & 0xFFU).to_byte())
  self.buf.push((u & 0xFFU).to_byte())
}

///|
pub fn CanonicalEncoder::write_i64_be(self : CanonicalEncoder, v : Int64) -> Unit {
  let u = v.reinterpret_as_uint64()
  for shift = 56; shift >= 0; shift = shift - 8 {
    self.buf.push(((u >> shift) & 0xFFUL).to_byte())
  }
}

///|
pub fn CanonicalEncoder::write_raw(self : CanonicalEncoder, data : Bytes) -> Unit {
  for i = 0; i < data.length(); i = i + 1 {
    self.buf.push(data[i])
  }
}

///|
pub fn CanonicalEncoder::write_raw_fixed(
  self : CanonicalEncoder,
  data : FixedArray[Byte],
) -> Unit {
  for i = 0; i < data.length(); i = i + 1 {
    self.buf.push(data[i])
  }
}

///|
pub fn CanonicalEncoder::write_bytes(self : CanonicalEncoder, data : Bytes) -> Unit {
  self.write_u32_be(data.length())
  self.write_raw(data)
}

///|
pub fn CanonicalEncoder::write_fixed(
  self : CanonicalEncoder,
  data : FixedArray[Byte],
) -> Unit {
  self.write_u32_be(data.length())
  self.write_raw_fixed(data)
}

///|
pub fn CanonicalEncoder::write_string(self : CanonicalEncoder, s : String) -> Unit {
  let utf8 = @utf8.encode(s)
  self.write_bytes(utf8)
}

///|
pub fn CanonicalEncoder::to_bytes(self : CanonicalEncoder) -> Bytes {
  Bytes::from_array(self.buf)
}

// ============================================================================
// FIPS 180-4 SHA-256
// ============================================================================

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
fn load_be32(src : FixedArray[Byte], off : Int) -> UInt {
  (src[off].to_uint() << 24) |
  (src[off + 1].to_uint() << 16) |
  (src[off + 2].to_uint() << 8) |
  src[off + 3].to_uint()
}

///|
fn store_be32(dst : FixedArray[Byte], off : Int, v : UInt) -> Unit {
  dst[off] = ((v >> 24) & 0xFFU).to_byte()
  dst[off + 1] = ((v >> 16) & 0xFFU).to_byte()
  dst[off + 2] = ((v >> 8) & 0xFFU).to_byte()
  dst[off + 3] = (v & 0xFFU).to_byte()
}

///|
/// FIPS 180-4 SHA-256 returning 32 raw bytes.
pub fn sha256_raw(msg : Bytes) -> FixedArray[Byte] {
  let msg_len = msg.length()
  let rem = (msg_len + 9) % 64
  let pad_zeros = if rem == 0 { 0 } else { 64 - rem }
  let total_len = msg_len + 1 + pad_zeros + 8
  let padded = FixedArray::make(total_len, b'\x00')
  for i = 0; i < msg_len; i = i + 1 {
    padded[i] = msg[i]
  }
  padded[msg_len] = b'\x80'
  let bit_len = msg_len.to_uint64() * 8UL
  for i = 0; i < 8; i = i + 1 {
    padded[total_len - 8 + i] = ((bit_len >> ((7 - i) * 8)) & 0xFFUL).to_byte()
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
  let mut off = 0
  while off < total_len {
    for i = 0; i < 16; i = i + 1 {
      w[i] = load_be32(padded, off + i * 4)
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
      let ch = (e & f) ^ ((e ^ 0xFFFFFFFFU) & g)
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

  let out = FixedArray::make(32, b'\x00')
  store_be32(out, 0, h0)
  store_be32(out, 4, h1)
  store_be32(out, 8, h2)
  store_be32(out, 12, h3)
  store_be32(out, 16, h4)
  store_be32(out, 20, h5)
  store_be32(out, 24, h6)
  store_be32(out, 28, h7)
  out
}

///|
/// FIPS 180-4 SHA-256 returning `@ct.Digest32`.
pub fn sha256_digest(msg : Bytes) -> @ct.Digest32 {
  @ct.Digest32::from_fixed(sha256_raw(msg)).unwrap()
}

// ============================================================================
// RFC 2104 HMAC-SHA256 & RFC 5869 HKDF-SHA256
// ============================================================================

///|
/// RFC 2104 HMAC-SHA256.
pub fn hmac_sha256(key : Bytes, msg : Bytes) -> FixedArray[Byte] {
  let k_block = FixedArray::make(64, b'\x00')
  if key.length() > 64 {
    let kh = sha256_raw(key)
    for i = 0; i < 32; i = i + 1 {
      k_block[i] = kh[i]
    }
  } else {
    for i = 0; i < key.length(); i = i + 1 {
      k_block[i] = key[i]
    }
  }
  let inner = FixedArray::make(64 + msg.length(), b'\x00')
  for i = 0; i < 64; i = i + 1 {
    inner[i] = (k_block[i].to_int() ^ 0x36).to_byte()
  }
  for i = 0; i < msg.length(); i = i + 1 {
    inner[64 + i] = msg[i]
  }
  let inner_hash = sha256_raw(Bytes::from_array(inner))
  let outer = FixedArray::make(64 + 32, b'\x00')
  for i = 0; i < 64; i = i + 1 {
    outer[i] = (k_block[i].to_int() ^ 0x5c).to_byte()
  }
  for i = 0; i < 32; i = i + 1 {
    outer[64 + i] = inner_hash[i]
  }
  sha256_raw(Bytes::from_array(outer))
}

///|
/// RFC 5869 HKDF-SHA256 (Extract + Expand). Returns `None` if `out_len < 0` or `out_len > 255 * 32`.
pub fn hkdf_sha256(
  ikm : Bytes,
  salt : Bytes,
  info : Bytes,
  out_len : Int,
) -> Bytes? {
  if out_len < 0 || out_len > 255 * 32 {
    return None
  }
  let actual_salt = if salt.length() == 0 {
    Bytes::from_array(FixedArray::make(32, b'\x00'))
  } else {
    salt
  }
  let prk = Bytes::from_array(hmac_sha256(actual_salt, ikm))
  let n_blocks = (out_len + 31) / 32
  let okm : Array[Byte] = []
  let mut prev : Array[Byte] = []
  for block_idx = 1; block_idx <= n_blocks; block_idx = block_idx + 1 {
    let inp : Array[Byte] = []
    for b in prev {
      inp.push(b)
    }
    for i = 0; i < info.length(); i = i + 1 {
      inp.push(info[i])
    }
    inp.push(block_idx.to_byte())
    let t = hmac_sha256(prk, Bytes::from_array(inp))
    prev = []
    for i = 0; i < 32; i = i + 1 {
      prev.push(t[i])
      if okm.length() < out_len {
        okm.push(t[i])
      }
    }
  }
  Some(Bytes::from_array(okm))
}

// ============================================================================
// FIPS 180-4 SHA-512 (required by RFC 8032 PureEdDSA / Ed25519)
// ============================================================================

///|
let sha512_k : FixedArray[UInt64] = [
  0x428a2f98d728ae22UL, 0x7137449123ef65cdUL, 0xb5c0fbcfec4d3b2fUL, 0xe9b5dba58189dbbcUL,
  0x3956c25bf348b538UL, 0x59f111f1b605d019UL, 0x923f82a4af194f9bUL, 0xab1c5ed5da6d8118UL,
  0xd807aa98a3030242UL, 0x12835b0145706fbeUL, 0x243185be4ee4b28cUL, 0x550c7dc3d5ffb4e2UL,
  0x72be5d74f27b896fUL, 0x80deb1fe3b1696b1UL, 0x9bdc06a725c71235UL, 0xc19bf174cf692694UL,
  0xe49b69c19ef14ad2UL, 0xefbe4786384f25e3UL, 0x0fc19dc68b8cd5b5UL, 0x240ca1cc77ac9c65UL,
  0x2de92c6f592b0275UL, 0x4a7484aa6ea6e483UL, 0x5cb0a9dcbd41fbd4UL, 0x76f988da831153b5UL,
  0x983e5152ee66dfabUL, 0xa831c66d2db43210UL, 0xb00327c898fb213fUL, 0xbf597fc7beef0ee4UL,
  0xc6e00bf33da88fc2UL, 0xd5a79147930aa725UL, 0x06ca6351e003826fUL, 0x142929670a0e6e70UL,
  0x27b70a8546d22ffcUL, 0x2e1b21385c26c926UL, 0x4d2c6dfc5ac42aedUL, 0x53380d139d95b3dfUL,
  0x650a73548baf63deUL, 0x766a0abb3c77b2a8UL, 0x81c2c92e47edaee6UL, 0x92722c851482353bUL,
  0xa2bfe8a14cf10364UL, 0xa81a664bbc423001UL, 0xc24b8b70d0f89791UL, 0xc76c51a30654be30UL,
  0xd192e819d6ef5218UL, 0xd69906245565a910UL, 0xf40e35855771202aUL, 0x106aa07032bbd1b8UL,
  0x19a4c116b8d2d0c8UL, 0x1e376c085141ab53UL, 0x2748774cdf8eeb99UL, 0x34b0bcb5e19b48a8UL,
  0x391c0cb3c5c95a63UL, 0x4ed8aa4ae3418acbUL, 0x5b9cca4f7763e373UL, 0x682e6ff3d6b2b8a3UL,
  0x748f82ee5defb2fcUL, 0x78a5636f43172f60UL, 0x84c87814a1f0ab72UL, 0x8cc702081a6439ecUL,
  0x90befffa23631e28UL, 0xa4506cebde82bde9UL, 0xbef9a3f7b2c67915UL, 0xc67178f2e372532bUL,
  0xca273eceea26619cUL, 0xd186b8c721c0c207UL, 0xeada7dd6cde0eb1eUL, 0xf57d4f7fee6ed178UL,
  0x06f067aa72176fbaUL, 0x0a637dc5a2c898a6UL, 0x113f9804bef90daeUL, 0x1b710b35131c471bUL,
  0x28db77f523047d84UL, 0x32caab7b40c72493UL, 0x3c9ebe0a15c9bebcUL, 0x431d67c49c100d4cUL,
  0x4cc5d4becb3e42b6UL, 0x597f299cfc657e2aUL, 0x5fcb6fab3ad6faecUL, 0x6c44198c4a475817UL,
]

///|
fn rotr64(x : UInt64, n : Int) -> UInt64 {
  (x >> n) | (x << (64 - n))
}

///|
fn load_be64(src : FixedArray[Byte], off : Int) -> UInt64 {
  let mut v = 0UL
  for i = 0; i < 8; i = i + 1 {
    v = (v << 8) | src[off + i].to_uint64()
  }
  v
}

///|
fn store_be64(dst : FixedArray[Byte], off : Int, v : UInt64) -> Unit {
  for i = 0; i < 8; i = i + 1 {
    dst[off + i] = ((v >> ((7 - i) * 8)) & 0xFFUL).to_byte()
  }
}

///|
/// FIPS 180-4 SHA-512 returning 64 raw bytes.
pub fn sha512_raw(msg : Bytes) -> FixedArray[Byte] {
  let msg_len = msg.length()
  let rem = (msg_len + 17) % 128
  let pad_zeros = if rem == 0 { 0 } else { 128 - rem }
  let total_len = msg_len + 1 + pad_zeros + 16
  let padded = FixedArray::make(total_len, b'\x00')
  for i = 0; i < msg_len; i = i + 1 {
    padded[i] = msg[i]
  }
  padded[msg_len] = b'\x80'
  let bit_len = msg_len.to_uint64() * 8UL
  store_be64(padded, total_len - 8, bit_len)

  let mut h0 = 0x6a09e667f3bcc908UL
  let mut h1 = 0xbb67ae8584caa73bUL
  let mut h2 = 0x3c6ef372fe94f82bUL
  let mut h3 = 0xa54ff53a5f1d36f1UL
  let mut h4 = 0x510e527fade682d1UL
  let mut h5 = 0x9b05688c2b3e6c1fUL
  let mut h6 = 0x1f83d9abfb41bd6bUL
  let mut h7 = 0x5be0cd19137e2179UL

  let w = FixedArray::make(80, 0UL)
  let mut off = 0
  while off < total_len {
    for i = 0; i < 16; i = i + 1 {
      w[i] = load_be64(padded, off + i * 8)
    }
    for i = 16; i < 80; i = i + 1 {
      let s0 = rotr64(w[i - 15], 1) ^ rotr64(w[i - 15], 8) ^ (w[i - 15] >> 7)
      let s1 = rotr64(w[i - 2], 19) ^ rotr64(w[i - 2], 61) ^ (w[i - 2] >> 6)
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
    for i = 0; i < 80; i = i + 1 {
      let s1 = rotr64(e, 14) ^ rotr64(e, 18) ^ rotr64(e, 41)
      let ch = (e & f) ^ ((e ^ 0xFFFFFFFFFFFFFFFFUL) & g)
      let temp1 = h + s1 + ch + sha512_k[i] + w[i]
      let s0 = rotr64(a, 28) ^ rotr64(a, 34) ^ rotr64(a, 39)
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
    off = off + 128
  }

  let out = FixedArray::make(64, b'\x00')
  store_be64(out, 0, h0)
  store_be64(out, 8, h1)
  store_be64(out, 16, h2)
  store_be64(out, 24, h3)
  store_be64(out, 32, h4)
  store_be64(out, 40, h5)
  store_be64(out, 48, h6)
  store_be64(out, 56, h7)
  out
}

// ============================================================================
// RFC 8439 ChaCha20-Poly1305 AEAD
// ============================================================================

///|
fn rotl32(x : UInt, n : Int) -> UInt {
  (x << n) | (x >> (32 - n))
}

///|
fn load_le32_fixed(src : FixedArray[Byte], off : Int) -> UInt {
  src[off].to_uint() |
  (src[off + 1].to_uint() << 8) |
  (src[off + 2].to_uint() << 16) |
  (src[off + 3].to_uint() << 24)
}

///|
fn store_le32_fixed(dst : FixedArray[Byte], off : Int, v : UInt) -> Unit {
  dst[off] = (v & 0xFFU).to_byte()
  dst[off + 1] = ((v >> 8) & 0xFFU).to_byte()
  dst[off + 2] = ((v >> 16) & 0xFFU).to_byte()
  dst[off + 3] = ((v >> 24) & 0xFFU).to_byte()
}

///|
fn chacha_qr(s : FixedArray[UInt], a : Int, b : Int, c : Int, d : Int) -> Unit {
  s[a] = s[a] + s[b]
  s[d] = rotl32(s[d] ^ s[a], 16)
  s[c] = s[c] + s[d]
  s[b] = rotl32(s[b] ^ s[c], 12)
  s[a] = s[a] + s[b]
  s[d] = rotl32(s[d] ^ s[a], 8)
  s[c] = s[c] + s[d]
  s[b] = rotl32(s[b] ^ s[c], 7)
}

///|
fn chacha20_block(
  key : FixedArray[Byte],
  counter : UInt,
  nonce : FixedArray[Byte],
) -> FixedArray[Byte] {
  let init = FixedArray::make(16, 0U)
  init[0] = 0x61707865U
  init[1] = 0x3320646eU
  init[2] = 0x79622d32U
  init[3] = 0x6b206574U
  for i = 0; i < 8; i = i + 1 {
    init[4 + i] = load_le32_fixed(key, i * 4)
  }
  init[12] = counter
  init[13] = load_le32_fixed(nonce, 0)
  init[14] = load_le32_fixed(nonce, 4)
  init[15] = load_le32_fixed(nonce, 8)

  let st = FixedArray::make(16, 0U)
  for i = 0; i < 16; i = i + 1 {
    st[i] = init[i]
  }
  for _r = 0; _r < 10; _r = _r + 1 {
    chacha_qr(st, 0, 4, 8, 12)
    chacha_qr(st, 1, 5, 9, 13)
    chacha_qr(st, 2, 6, 10, 14)
    chacha_qr(st, 3, 7, 11, 15)
    chacha_qr(st, 0, 5, 10, 15)
    chacha_qr(st, 1, 6, 11, 12)
    chacha_qr(st, 2, 7, 8, 13)
    chacha_qr(st, 3, 4, 9, 14)
  }
  let out = FixedArray::make(64, b'\x00')
  for i = 0; i < 16; i = i + 1 {
    store_le32_fixed(out, i * 4, st[i] + init[i])
  }
  out
}

///|
fn chacha20_xor(
  key : FixedArray[Byte],
  counter_start : UInt,
  nonce : FixedArray[Byte],
  input : Bytes,
) -> Bytes {
  let n = input.length()
  let out = FixedArray::make(n, b'\x00')
  let mut ctr = counter_start
  let mut off = 0
  while off < n {
    let ks = chacha20_block(key, ctr, nonce)
    let chunk = if n - off < 64 { n - off } else { 64 }
    for i = 0; i < chunk; i = i + 1 {
      out[off + i] = (input[off + i].to_int() ^ ks[i].to_int()).to_byte()
    }
    ctr = ctr + 1U
    off = off + chunk
  }
  Bytes::from_array(out)
}

///|
fn poly1305_mac(otk : FixedArray[Byte], msg : Bytes) -> FixedArray[Byte] {
  let t0 = load_le32_fixed(otk, 0).to_uint64()
  let t1 = load_le32_fixed(otk, 4).to_uint64()
  let t2 = load_le32_fixed(otk, 8).to_uint64()
  let t3 = load_le32_fixed(otk, 12).to_uint64()

  let r0 = t0 & 0x3ffffffUL
  let r1 = ((t0 >> 26) | (t1 << 6)) & 0x3ffff03UL
  let r2 = ((t1 >> 20) | (t2 << 12)) & 0x3ffc0ffUL
  let r3 = ((t2 >> 14) | (t3 << 18)) & 0x3f03fffUL
  let r4 = (t3 >> 8) & 0x00fffffUL

  let s1 = r1 * 5UL
  let s2 = r2 * 5UL
  let s3 = r3 * 5UL
  let s4 = r4 * 5UL

  let mut h0 = 0UL
  let mut h1 = 0UL
  let mut h2 = 0UL
  let mut h3 = 0UL
  let mut h4 = 0UL

  let n = msg.length()
  let mut off = 0
  while off < n {
    let blk = FixedArray::make(17, b'\x00')
    let rem = if n - off < 16 { n - off } else { 16 }
    for i = 0; i < rem; i = i + 1 {
      blk[i] = msg[off + i]
    }
    blk[rem] = b'\x01'
    let b0 = load_le32_fixed(blk, 0).to_uint64()
    let b1 = load_le32_fixed(blk, 4).to_uint64()
    let b2 = load_le32_fixed(blk, 8).to_uint64()
    let b3 = load_le32_fixed(blk, 12).to_uint64()
    let b4 = blk[16].to_uint64()

    h0 = h0 + (b0 & 0x3ffffffUL)
    h1 = h1 + (((b0 >> 26) | (b1 << 6)) & 0x3ffffffUL)
    h2 = h2 + (((b1 >> 20) | (b2 << 12)) & 0x3ffffffUL)
    h3 = h3 + (((b2 >> 14) | (b3 << 18)) & 0x3ffffffUL)
    h4 = h4 + ((b3 >> 8) | (b4 << 24))

    let d0 = h0 * r0 + h1 * s4 + h2 * s3 + h3 * s2 + h4 * s1
    let mut d1 = h0 * r1 + h1 * r0 + h2 * s4 + h3 * s3 + h4 * s2
    let mut d2 = h0 * r2 + h1 * r1 + h2 * r0 + h3 * s4 + h4 * s3
    let mut d3 = h0 * r3 + h1 * r2 + h2 * r1 + h3 * r0 + h4 * s4
    let mut d4 = h0 * r4 + h1 * r3 + h2 * r2 + h3 * r1 + h4 * r0

    let mut c = d0 >> 26
    h0 = d0 & 0x3ffffffUL
    d1 = d1 + c
    c = d1 >> 26
    h1 = d1 & 0x3ffffffUL
    d2 = d2 + c
    c = d2 >> 26
    h2 = d2 & 0x3ffffffUL
    d3 = d3 + c
    c = d3 >> 26
    h3 = d3 & 0x3ffffffUL
    d4 = d4 + c
    c = d4 >> 26
    h4 = d4 & 0x3ffffffUL
    h0 = h0 + c * 5UL
    c = h0 >> 26
    h0 = h0 & 0x3ffffffUL
    h1 = h1 + c

    off = off + rem
  }

  let mut c = h1 >> 26
  h1 = h1 & 0x3ffffffUL
  h2 = h2 + c
  c = h2 >> 26
  h2 = h2 & 0x3ffffffUL
  h3 = h3 + c
  c = h3 >> 26
  h3 = h3 & 0x3ffffffUL
  h4 = h4 + c
  c = h4 >> 26
  h4 = h4 & 0x3ffffffUL
  h0 = h0 + c * 5UL
  c = h0 >> 26
  h0 = h0 & 0x3ffffffUL
  h1 = h1 + c

  // Constant-time conditional subtraction of p = 2^130 - 5
  let mut g0 = h0 + 5UL
  c = g0 >> 26
  g0 = g0 & 0x3ffffffUL
  let mut g1 = h1 + c
  c = g1 >> 26
  g1 = g1 & 0x3ffffffUL
  let mut g2 = h2 + c
  c = g2 >> 26
  g2 = g2 & 0x3ffffffUL
  let mut g3 = h3 + c
  c = g3 >> 26
  g3 = g3 & 0x3ffffffUL
  let g4 = h4 + c - (1UL << 26)

  // If g4 top bit is 1, h < p so select h; else select g
  let mut mask = (g4 >> 63) - 1UL // 0xFFFF... if h >= p else 0
  g0 = g0 & mask
  g1 = g1 & mask
  g2 = g2 & mask
  g3 = g3 & mask
  let g4_masked = g4 & mask
  mask = mask ^ 0xFFFFFFFFFFFFFFFFUL
  h0 = (h0 & mask) | g0
  h1 = (h1 & mask) | g1
  h2 = (h2 & mask) | g2
  h3 = (h3 & mask) | g3
  h4 = (h4 & mask) | g4_masked

  // Pack h into 4x32-bit words and add s = otk[16..32] mod 2^128
  let f0 = ((h0 | (h1 << 26)) & 0xFFFFFFFFUL) + load_le32_fixed(otk, 16).to_uint64()
  let f1 = (((h1 >> 6) | (h2 << 20)) & 0xFFFFFFFFUL) +
    load_le32_fixed(otk, 20).to_uint64() +
    (f0 >> 32)
  let f2 = (((h2 >> 12) | (h3 << 14)) & 0xFFFFFFFFUL) +
    load_le32_fixed(otk, 24).to_uint64() +
    (f1 >> 32)
  let f3 = (((h3 >> 18) | (h4 << 8)) & 0xFFFFFFFFUL) +
    load_le32_fixed(otk, 28).to_uint64() +
    (f2 >> 32)

  let tag = FixedArray::make(16, b'\x00')
  store_le32_fixed(tag, 0, (f0 & 0xFFFFFFFFUL).to_uint())
  store_le32_fixed(tag, 4, (f1 & 0xFFFFFFFFUL).to_uint())
  store_le32_fixed(tag, 8, (f2 & 0xFFFFFFFFUL).to_uint())
  store_le32_fixed(tag, 12, (f3 & 0xFFFFFFFFUL).to_uint())
  tag
}

///|
fn build_poly1305_aead_input(aad : Bytes, ciphertext : Bytes) -> Bytes {
  let aad_pad = (16 - aad.length() % 16) % 16
  let ct_pad = (16 - ciphertext.length() % 16) % 16
  let total = aad.length() + aad_pad + ciphertext.length() + ct_pad + 16
  let out = FixedArray::make(total, b'\x00')
  let mut pos = 0
  for i = 0; i < aad.length(); i = i + 1 {
    out[pos] = aad[i]
    pos = pos + 1
  }
  pos = pos + aad_pad
  for i = 0; i < ciphertext.length(); i = i + 1 {
    out[pos] = ciphertext[i]
    pos = pos + 1
  }
  pos = pos + ct_pad
  let aad_len64 = aad.length().to_uint64()
  let ct_len64 = ciphertext.length().to_uint64()
  for i = 0; i < 8; i = i + 1 {
    out[pos + i] = ((aad_len64 >> (i * 8)) & 0xFFUL).to_byte()
    out[pos + 8 + i] = ((ct_len64 >> (i * 8)) & 0xFFUL).to_byte()
  }
  Bytes::from_array(out)
}

///|
/// RFC 8439 IETF ChaCha20-Poly1305 AEAD seal.
/// Requires 32-byte key and 12-byte nonce; returns `(ciphertext, tag16)`.
pub fn chacha20_poly1305_seal(
  key : FixedArray[Byte],
  nonce : FixedArray[Byte],
  aad : Bytes,
  plaintext : Bytes,
) -> (Bytes, FixedArray[Byte])? {
  if key.length() != 32 || nonce.length() != 12 {
    return None
  }
  let otk_block = chacha20_block(key, 0U, nonce)
  let otk = FixedArray::make(32, b'\x00')
  for i = 0; i < 32; i = i + 1 {
    otk[i] = otk_block[i]
  }
  let ciphertext = chacha20_xor(key, 1U, nonce, plaintext)
  let mac_input = build_poly1305_aead_input(aad, ciphertext)
  let tag = poly1305_mac(otk, mac_input)
  Some((ciphertext, tag))
}

///|
/// RFC 8439 IETF ChaCha20-Poly1305 AEAD open with constant-time tag verification.
pub fn chacha20_poly1305_open(
  key : FixedArray[Byte],
  nonce : FixedArray[Byte],
  aad : Bytes,
  ciphertext : Bytes,
  tag : FixedArray[Byte],
) -> Bytes? {
  if key.length() != 32 || nonce.length() != 12 || tag.length() != 16 {
    return None
  }
  let otk_block = chacha20_block(key, 0U, nonce)
  let otk = FixedArray::make(32, b'\x00')
  for i = 0; i < 32; i = i + 1 {
    otk[i] = otk_block[i]
  }
  let mac_input = build_poly1305_aead_input(aad, ciphertext)
  let expected_tag = poly1305_mac(otk, mac_input)
  if !ct_equal_fixed(expected_tag, tag) {
    return None
  }
  Some(chacha20_xor(key, 1U, nonce, ciphertext))
}

// ============================================================================
// Constant-Time Field Arithmetic over F_{2^255 - 19} (16 x 16-bit Int64 limbs)
// ============================================================================

///|
fn gf_zero() -> FixedArray[Int64] {
  FixedArray::make(16, 0L)
}

///|
fn gf_one() -> FixedArray[Int64] {
  let r = FixedArray::make(16, 0L)
  r[0] = 1L
  r
}

///|
fn gf_copy(a : FixedArray[Int64]) -> FixedArray[Int64] {
  let r = FixedArray::make(16, 0L)
  for i = 0; i < 16; i = i + 1 {
    r[i] = a[i]
  }
  r
}

///|
fn gf_add(a : FixedArray[Int64], b : FixedArray[Int64]) -> FixedArray[Int64] {
  let o = FixedArray::make(16, 0L)
  for i = 0; i < 16; i = i + 1 {
    o[i] = a[i] + b[i]
  }
  o
}

///|
fn gf_sub(a : FixedArray[Int64], b : FixedArray[Int64]) -> FixedArray[Int64] {
  let o = FixedArray::make(16, 0L)
  for i = 0; i < 16; i = i + 1 {
    o[i] = a[i] - b[i]
  }
  o
}

///|
fn car25519(o : FixedArray[Int64]) -> Unit {
  for i = 0; i < 16; i = i + 1 {
    o[i] = o[i] + (1L << 16)
    let c = o[i] >> 16
    if i < 15 {
      o[i + 1] = o[i + 1] + c - 1L
    } else {
      o[0] = o[0] + 38L * (c - 1L)
    }
    o[i] = o[i] - (c << 16)
  }
}

///|
fn gf_sel(p : FixedArray[Int64], q : FixedArray[Int64], b : Int64) -> Unit {
  let c = -(b & 1L)
  for i = 0; i < 16; i = i + 1 {
    let t = c & (p[i] ^ q[i])
    p[i] = p[i] ^ t
    q[i] = q[i] ^ t
  }
}

///|
fn gf_mul(a : FixedArray[Int64], b : FixedArray[Int64]) -> FixedArray[Int64] {
  let t = FixedArray::make(31, 0L)
  for i = 0; i < 16; i = i + 1 {
    for j = 0; j < 16; j = j + 1 {
      t[i + j] = t[i + j] + a[i] * b[j]
    }
  }
  for i = 0; i < 15; i = i + 1 {
    t[i] = t[i] + 38L * t[i + 16]
  }
  let o = FixedArray::make(16, 0L)
  for i = 0; i < 16; i = i + 1 {
    o[i] = t[i]
  }
  car25519(o)
  car25519(o)
  o
}

///|
fn gf_sq(a : FixedArray[Int64]) -> FixedArray[Int64] {
  gf_mul(a, a)
}

///|
fn gf_inv(i : FixedArray[Int64]) -> FixedArray[Int64] {
  let mut c = gf_copy(i)
  for a = 253; a >= 0; a = a - 1 {
    c = gf_sq(c)
    if a != 2 && a != 4 {
      c = gf_mul(c, i)
    }
  }
  c
}

///|
fn gf_pow2523(i : FixedArray[Int64]) -> FixedArray[Int64] {
  let mut c = gf_copy(i)
  for a = 250; a >= 0; a = a - 1 {
    c = gf_sq(c)
    if a != 1 {
      c = gf_mul(c, i)
    }
  }
  c
}

///|
fn gf_pack(n : FixedArray[Int64]) -> FixedArray[Byte] {
  let t = gf_copy(n)
  car25519(t)
  car25519(t)
  car25519(t)
  let m = FixedArray::make(16, 0L)
  for _j = 0; _j < 2; _j = _j + 1 {
    m[0] = t[0] - 0xffedL
    for i = 1; i < 15; i = i + 1 {
      m[i] = t[i] - 0xffffL - ((m[i - 1] >> 16) & 1L)
      m[i - 1] = m[i - 1] & 0xffffL
    }
    m[15] = t[15] - 0x7fffL - ((m[14] >> 16) & 1L)
    let b = (m[15] >> 16) & 1L
    m[14] = m[14] & 0xffffL
    gf_sel(t, m, 1L - b)
  }
  let out = FixedArray::make(32, b'\x00')
  for i = 0; i < 16; i = i + 1 {
    out[2 * i] = (t[i] & 0xffL).to_byte()
    out[2 * i + 1] = ((t[i] >> 8) & 0xffL).to_byte()
  }
  out
}

///|
fn gf_unpack_masked(src : FixedArray[Byte]) -> FixedArray[Int64] {
  let o = FixedArray::make(16, 0L)
  for i = 0; i < 16; i = i + 1 {
    o[i] = src[2 * i].to_int64() + (src[2 * i + 1].to_int64() << 8)
  }
  o[15] = o[15] & 0x7fffL
  o
}

///|
fn gf_is_canonical_255(limbs : FixedArray[Int64]) -> Bool {
  // Check integer represented by 16 unsigned 16-bit limbs (with top bit masked) < 2^255 - 19
  // Equal or greater iff limb[15] == 0x7fff, limb[1..14] == 0xffff, and limb[0] >= 0xffed.
  if limbs[15] < 0x7fffL {
    return true
  }
  if limbs[15] > 0x7fffL {
    return false
  }
  for i = 14; i >= 1; i = i - 1 {
    if limbs[i] < 0xffffL {
      return true
    }
    if limbs[i] > 0xffffL {
      return false
    }
  }
  limbs[0] < 0xffedL
}

///|
fn gf_neq(a : FixedArray[Int64], b : FixedArray[Int64]) -> Bool {
  !ct_equal_fixed(gf_pack(a), gf_pack(b))
}

///|
fn gf_parity(a : FixedArray[Int64]) -> Int {
  gf_pack(a)[0].to_int() & 1
}

// ============================================================================
// RFC 7748 X25519
// ============================================================================

///|
/// RFC 7748 X25519 scalar multiplication.
/// Rejects wrong lengths and rejects low-order all-zero shared secrets (`None`).
pub fn x25519_scalarmult(
  scalar : FixedArray[Byte],
  u_coord : FixedArray[Byte],
) -> FixedArray[Byte]? {
  if scalar.length() != 32 || u_coord.length() != 32 {
    return None
  }
  let k = clone_fixed(scalar)
  k[0] = (k[0].to_int() & 248).to_byte()
  k[31] = ((k[31].to_int() & 127) | 64).to_byte()

  let x1 = gf_unpack_masked(u_coord)
  let mut x2 = gf_one()
  let mut z2 = gf_zero()
  let mut x3 = gf_copy(x1)
  let mut z3 = gf_one()

  let a24 = gf_zero()
  a24[0] = 0xdb41L
  a24[1] = 1L // 121665 = 1 * 65536 + 56129 (0xdb41)

  let mut swap = 0L
  for t = 254; t >= 0; t = t - 1 {
    let kt = ((k[t >> 3].to_int() >> (t & 7)) & 1).to_int64()
    swap = swap ^ kt
    gf_sel(x2, x3, swap)
    gf_sel(z2, z3, swap)
    swap = kt

    let a = gf_add(x2, z2)
    let aa = gf_sq(a)
    let b = gf_sub(x2, z2)
    let bb = gf_sq(b)
    let e = gf_sub(aa, bb)
    let c = gf_add(x3, z3)
    let d = gf_sub(x3, z3)
    let da = gf_mul(d, a)
    let cb = gf_mul(c, b)

    let x3_next = gf_sq(gf_add(da, cb))
    let z3_next = gf_mul(x1, gf_sq(gf_sub(da, cb)))
    let x2_next = gf_mul(aa, bb)
    let z2_next = gf_mul(e, gf_add(aa, gf_mul(a24, e)))

    x2 = x2_next
    z2 = z2_next
    x3 = x3_next
    z3 = z3_next
  }
  gf_sel(x2, x3, swap)
  gf_sel(z2, z3, swap)

  let out = gf_pack(gf_mul(x2, gf_inv(z2)))
  if ct_is_all_zero_fixed(out) {
    return None
  }
  Some(out)
}

///|
/// Derive X25519 32-byte public key from 32-byte secret key (basepoint u = 9).
pub fn x25519_public_key(secret : FixedArray[Byte]) -> FixedArray[Byte]? {
  let base = FixedArray::make(32, b'\x00')
  base[0] = b'\x09'
  x25519_scalarmult(secret, base)
}

// ============================================================================
// RFC 8032 Ed25519 (PureEdDSA)
// ============================================================================

///|
fn ed_d() -> FixedArray[Int64] {
  [
    0x78a3L, 0x1359L, 0x4dcaL, 0x75ebL, 0xd8abL, 0x4141L, 0x0a4dL, 0x0070L,
    0xe898L, 0x7779L, 0x4079L, 0x8cc7L, 0xfe73L, 0x2b6fL, 0x6ceeL, 0x5203L,
  ]
}

///|
fn ed_i() -> FixedArray[Int64] {
  [
    0xa0b0L, 0x4a0eL, 0x1b27L, 0xc4eeL, 0xe478L, 0xad2fL, 0x1806L, 0x2f43L,
    0xd7a7L, 0x3dfbL, 0x0099L, 0x2b4dL, 0xdf0bL, 0x4fc1L, 0x2480L, 0x2b83L,
  ]
}

///|
fn ed_bx() -> FixedArray[Int64] {
  [
    0xd51aL, 0x8f25L, 0x2d60L, 0xc956L, 0xa7b2L, 0x9525L, 0xc760L, 0x692cL,
    0xdc5cL, 0xfdd6L, 0xe231L, 0xc0a4L, 0x53feL, 0xcd6eL, 0x36d3L, 0x2169L,
  ]
}

///|
fn ed_by() -> FixedArray[Int64] {
  [
    0x6658L, 0x6666L, 0x6666L, 0x6666L, 0x6666L, 0x6666L, 0x6666L, 0x6666L,
    0x6666L, 0x6666L, 0x6666L, 0x6666L, 0x6666L, 0x6666L, 0x6666L, 0x6666L,
  ]
}

///|
let ed_l : FixedArray[Int64] = [
  0xedL, 0xd3L, 0xf5L, 0x5cL, 0x1aL, 0x63L, 0x12L, 0x58L, 0xd6L, 0x9cL, 0xf7L,
  0xa2L, 0xdeL, 0xf9L, 0xdeL, 0x14L, 0x00L, 0x00L, 0x00L, 0x00L, 0x00L, 0x00L,
  0x00L, 0x00L, 0x00L, 0x00L, 0x00L, 0x00L, 0x00L, 0x00L, 0x00L, 0x10L,
]

///|
priv struct EdPoint {
  x : FixedArray[Int64]
  y : FixedArray[Int64]
  z : FixedArray[Int64]
  t : FixedArray[Int64]
}

///|
fn ed_neutral() -> EdPoint {
  { x: gf_zero(), y: gf_one(), z: gf_one(), t: gf_zero() }
}

///|
fn ed_basepoint() -> EdPoint {
  let bx = ed_bx()
  let by = ed_by()
  { x: bx, y: by, z: gf_one(), t: gf_mul(bx, by) }
}

///|
fn ed_cswap(p : EdPoint, q : EdPoint, b : Int64) -> Unit {
  gf_sel(p.x, q.x, b)
  gf_sel(p.y, q.y, b)
  gf_sel(p.z, q.z, b)
  gf_sel(p.t, q.t, b)
}

///|
fn ed_add(p : EdPoint, q : EdPoint) -> EdPoint {
  let d2 = gf_add(ed_d(), ed_d())
  let a = gf_mul(gf_sub(p.y, p.x), gf_sub(q.y, q.x))
  let b = gf_mul(gf_add(p.y, p.x), gf_add(q.y, q.x))
  let c = gf_mul(gf_mul(p.t, q.t), d2)
  let zz = gf_mul(p.z, q.z)
  let d = gf_add(zz, zz)
  let e = gf_sub(b, a)
  let f = gf_sub(d, c)
  let g = gf_add(d, c)
  let h = gf_add(b, a)
  {
    x: gf_mul(e, f),
    y: gf_mul(g, h),
    z: gf_mul(f, g),
    t: gf_mul(e, h),
  }
}

///|
fn ed_scalarmult(point : EdPoint, scalar : FixedArray[Byte]) -> EdPoint {
  let mut p = ed_neutral()
  let mut q : EdPoint = {
    x: gf_copy(point.x),
    y: gf_copy(point.y),
    z: gf_copy(point.z),
    t: gf_copy(point.t),
  }
  for i = 255; i >= 0; i = i - 1 {
    let b = ((scalar[i >> 3].to_int() >> (i & 7)) & 1).to_int64()
    ed_cswap(p, q, b)
    q = ed_add(q, p)
    p = ed_add(p, p)
    ed_cswap(p, q, b)
  }
  p
}

///|
fn ed_pack(p : EdPoint) -> FixedArray[Byte] {
  let zi = gf_inv(p.z)
  let tx = gf_mul(p.x, zi)
  let ty = gf_mul(p.y, zi)
  let out = gf_pack(ty)
  out[31] = (out[31].to_int() ^ (gf_parity(tx) << 7)).to_byte()
  out
}

///|
/// Strict RFC 8032 Ed25519 point decompression.
/// Rejects non-canonical y >= p, off-curve points, and negative zero (x == 0 && sign == 1).
fn ed_unpack_strict(src : FixedArray[Byte]) -> EdPoint? {
  if src.length() != 32 {
    return None
  }
  let y = gf_unpack_masked(src)
  if !gf_is_canonical_255(y) {
    return None
  }
  let sign = (src[31].to_int() >> 7) & 1
  let y2 = gf_sq(y)
  let num = gf_sub(y2, gf_one())
  let den = gf_add(gf_mul(ed_d(), y2), gf_one())
  let den2 = gf_sq(den)
  let den4 = gf_sq(den2)
  let den7 = gf_mul(gf_mul(den4, den2), den)
  let mut x = gf_mul(gf_mul(num, gf_mul(den2, den)), gf_pow2523(gf_mul(num, den7)))
  let chk = gf_mul(gf_sq(x), den)
  if gf_neq(chk, num) {
    x = gf_mul(x, ed_i())
    if gf_neq(gf_mul(gf_sq(x), den), num) {
      return None
    }
  }
  let x_packed = gf_pack(x)
  let x_is_zero = ct_is_all_zero_fixed(x_packed)
  if x_is_zero && sign == 1 {
    return None
  }
  if gf_parity(x) != sign {
    x = gf_sub(gf_zero(), x)
  }
  Some({ x, y, z: gf_one(), t: gf_mul(x, y) })
}

///|
/// Reduce a 64-byte little-endian integer modulo L (Ed25519 subgroup order).
fn ed_mod_l(x_in : FixedArray[Int64]) -> FixedArray[Byte] {
  let x = FixedArray::make(64, 0L)
  for i = 0; i < 64; i = i + 1 {
    x[i] = x_in[i]
  }
  for i = 63; i >= 32; i = i - 1 {
    let mut carry = 0L
    for j = i - 32; j < i - 12; j = j + 1 {
      x[j] = x[j] + carry - 16L * x[i] * ed_l[j - (i - 32)]
      carry = (x[j] + 128L) >> 8
      x[j] = x[j] - (carry << 8)
    }
    x[i - 12] = x[i - 12] + carry
    x[i] = 0L
  }
  let mut carry = 0L
  for j = 0; j < 32; j = j + 1 {
    x[j] = x[j] + carry - (x[31] >> 4) * ed_l[j]
    carry = x[j] >> 8
    x[j] = x[j] & 255L
  }
  for j = 0; j < 32; j = j + 1 {
    x[j] = x[j] - carry * ed_l[j]
  }
  let out = FixedArray::make(32, b'\x00')
  for i = 0; i < 32; i = i + 1 {
    if i < 31 {
      x[i + 1] = x[i + 1] + (x[i] >> 8)
    }
    out[i] = (x[i] & 255L).to_byte()
  }
  out
}

///|
fn ed_reduce_64bytes_mod_l(h : FixedArray[Byte]) -> FixedArray[Byte] {
  let x = FixedArray::make(64, 0L)
  for i = 0; i < 64; i = i + 1 {
    x[i] = h[i].to_int64()
  }
  ed_mod_l(x)
}

///|
/// Check strictly whether 32-byte little-endian scalar `s < L` (rejects malleable signatures).
fn ed_scalar_is_canonical(s : FixedArray[Byte]) -> Bool {
  if s.length() != 32 {
    return false
  }
  for i = 31; i >= 0; i = i - 1 {
    let si = s[i].to_int64()
    let li = ed_l[i]
    if si < li {
      return true
    }
    if si > li {
      return false
    }
  }
  false
}

///|
/// Derive RFC 8032 Ed25519 32-byte public key from 32-byte seed.
pub fn ed25519_public_key(seed : FixedArray[Byte]) -> FixedArray[Byte]? {
  if seed.length() != 32 {
    return None
  }
  let d = sha512_raw(Bytes::from_array(seed))
  let scalar = FixedArray::make(32, b'\x00')
  for i = 0; i < 32; i = i + 1 {
    scalar[i] = d[i]
  }
  scalar[0] = (scalar[0].to_int() & 248).to_byte()
  scalar[31] = ((scalar[31].to_int() & 127) | 64).to_byte()
  Some(ed_pack(ed_scalarmult(ed_basepoint(), scalar)))
}

///|
/// RFC 8032 PureEdDSA deterministic signature (64 bytes = R || S).
pub fn ed25519_sign(seed : FixedArray[Byte], msg : Bytes) -> FixedArray[Byte]? {
  if seed.length() != 32 {
    return None
  }
  let d = sha512_raw(Bytes::from_array(seed))
  let a_scalar = FixedArray::make(32, b'\x00')
  for i = 0; i < 32; i = i + 1 {
    a_scalar[i] = d[i]
  }
  a_scalar[0] = (a_scalar[0].to_int() & 248).to_byte()
  a_scalar[31] = ((a_scalar[31].to_int() & 127) | 64).to_byte()
  let pub_bytes = ed_pack(ed_scalarmult(ed_basepoint(), a_scalar))

  // r = SHA-512(prefix || msg) mod L
  let r_in = FixedArray::make(32 + msg.length(), b'\x00')
  for i = 0; i < 32; i = i + 1 {
    r_in[i] = d[32 + i]
  }
  for i = 0; i < msg.length(); i = i + 1 {
    r_in[32 + i] = msg[i]
  }
  let r_scalar = ed_reduce_64bytes_mod_l(sha512_raw(Bytes::from_array(r_in)))
  let r_bytes = ed_pack(ed_scalarmult(ed_basepoint(), r_scalar))

  // h = SHA-512(R || A || msg) mod L
  let h_in = FixedArray::make(64 + msg.length(), b'\x00')
  for i = 0; i < 32; i = i + 1 {
    h_in[i] = r_bytes[i]
    h_in[32 + i] = pub_bytes[i]
  }
  for i = 0; i < msg.length(); i = i + 1 {
    h_in[64 + i] = msg[i]
  }
  let h_scalar = ed_reduce_64bytes_mod_l(sha512_raw(Bytes::from_array(h_in)))

  // S = (r + h * a) mod L
  let acc = FixedArray::make(64, 0L)
  for i = 0; i < 32; i = i + 1 {
    acc[i] = r_scalar[i].to_int64()
  }
  for i = 0; i < 32; i = i + 1 {
    for j = 0; j < 32; j = j + 1 {
      acc[i + j] = acc[i + j] + h_scalar[i].to_int64() * a_scalar[j].to_int64()
    }
  }
  let s_bytes = ed_mod_l(acc)

  let sig = FixedArray::make(64, b'\x00')
  for i = 0; i < 32; i = i + 1 {
    sig[i] = r_bytes[i]
    sig[32 + i] = s_bytes[i]
  }
  Some(sig)
}

///|
fn ed_is_small_order(pt : EdPoint) -> Bool {
  let p2 = ed_add(pt, pt)
  let p4 = ed_add(p2, p2)
  let p8 = ed_add(p4, p4)
  ct_equal_fixed(ed_pack(p8), ed_pack(ed_neutral()))
}

///|
/// Strict RFC 8032 PureEdDSA verification (enforces canonical S < L, canonical R & A,
/// rejects small-order A or R, and verifies strict cofactorless equation [S]B == R + [k]A).
pub fn ed25519_verify(
  pub_key : FixedArray[Byte],
  msg : Bytes,
  sig : FixedArray[Byte],
) -> Bool {
  if pub_key.length() != 32 || sig.length() != 64 {
    return false
  }
  let r_bytes = FixedArray::make(32, b'\x00')
  let s_bytes = FixedArray::make(32, b'\x00')
  for i = 0; i < 32; i = i + 1 {
    r_bytes[i] = sig[i]
    s_bytes[i] = sig[32 + i]
  }
  if !ed_scalar_is_canonical(s_bytes) {
    return false
  }
  let a_point = match ed_unpack_strict(pub_key) {
    None => return false
    Some(pt) => pt
  }
  let r_point = match ed_unpack_strict(r_bytes) {
    None => return false
    Some(pt) => pt
  }
  if ed_is_small_order(a_point) || ed_is_small_order(r_point) {
    return false
  }
  let h_in = FixedArray::make(64 + msg.length(), b'\x00')
  for i = 0; i < 32; i = i + 1 {
    h_in[i] = r_bytes[i]
    h_in[32 + i] = pub_key[i]
  }
  for i = 0; i < msg.length(); i = i + 1 {
    h_in[64 + i] = msg[i]
  }
  let k_scalar = ed_reduce_64bytes_mod_l(sha512_raw(Bytes::from_array(h_in)))

  let lhs = ed_pack(ed_scalarmult(ed_basepoint(), s_bytes))
  let rhs = ed_pack(ed_add(r_point, ed_scalarmult(a_point, k_scalar)))
  ct_equal_fixed(lhs, rhs)
}
