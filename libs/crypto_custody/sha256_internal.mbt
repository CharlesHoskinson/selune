// Pure portable SHA-256, HMAC-SHA256, canonical framing, and nonce normalization
// internal to crypto_custody. Deterministic bit-for-bit across native, js, wasm,
// and wasm-gc (`SCR-008`, `SCR-017`).

///|
let sha256_k : FixedArray[UInt32] = [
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
fn rotr32(x : UInt32, n : Int32) -> UInt32 {
  (x >> n) | (x << (32 - n))
}

///|
fn sha256_fixed(data : FixedArray[Byte]) -> FixedArray[Byte] {
  let len = data.length()
  let bit_len : UInt64 = len.to_uint64() * 8UL
  let rem = (len + 9) & 63
  let pad_zeros = if rem == 0 { 0 } else { 64 - rem }
  let total = len + 1 + pad_zeros + 8
  let padded : FixedArray[Byte] = FixedArray::make(total, b'\x00')
  for i = 0; i < len; i = i + 1 {
    padded[i] = data[i]
  }
  padded[len] = b'\x80'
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

  let w : FixedArray[UInt32] = FixedArray::make(64, 0U)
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

  let out : FixedArray[Byte] = FixedArray::make(32, b'\x00')
  let hs : FixedArray[UInt32] = [h0, h1, h2, h3, h4, h5, h6, h7]
  for i = 0; i < 8; i = i + 1 {
    let v = hs[i]
    out[i * 4] = ((v >> 24) & 0xFFU).to_byte()
    out[i * 4 + 1] = ((v >> 16) & 0xFFU).to_byte()
    out[i * 4 + 2] = ((v >> 8) & 0xFFU).to_byte()
    out[i * 4 + 3] = (v & 0xFFU).to_byte()
  }
  // Explicitly wipe mutable scratch arrays (`SOL-03`, `CAG-24/25`)
  zeroize_fixed(padded)
  for i = 0; i < 64; i = i + 1 {
    w[i] = 0U
  }
  for i = 0; i < 8; i = i + 1 {
    hs[i] = 0U
  }
  out
}

///|
fn bytes_to_fixed(src : Bytes) -> FixedArray[Byte] {
  let out = FixedArray::make(src.length(), b'\x00')
  for i = 0; i < src.length(); i = i + 1 {
    out[i] = src[i]
  }
  out
}

///|
fn sha256_bytes(src : Bytes) -> FixedArray[Byte] {
  let tmp = bytes_to_fixed(src)
  let res = sha256_fixed(tmp)
  zeroize_fixed(tmp)
  res
}

///|
fn sha256_digest32(src : Bytes) -> @crypto_types.Digest32 {
  @crypto_types.Digest32::from_fixed(sha256_bytes(src)).unwrap()
}

///|
fn zeroize_fixed(buf : FixedArray[Byte]) -> Unit {
  for i = 0; i < buf.length(); i = i + 1 {
    buf[i] = b'\x00'
  }
}

///|
fn hmac_sha256_internal(
  key : FixedArray[Byte],
  msg : Bytes,
) -> FixedArray[Byte] {
  let k0 : FixedArray[Byte] = FixedArray::make(64, b'\x00')
  if key.length() > 64 {
    let hk = sha256_fixed(key)
    for i = 0; i < 32; i = i + 1 {
      k0[i] = hk[i]
    }
    zeroize_fixed(hk)
  } else {
    for i = 0; i < key.length(); i = i + 1 {
      k0[i] = key[i]
    }
  }
  let inner_buf : FixedArray[Byte] = FixedArray::make(
    64 + msg.length(),
    b'\x00',
  )
  let outer_buf : FixedArray[Byte] = FixedArray::make(64 + 32, b'\x00')
  for i = 0; i < 64; i = i + 1 {
    inner_buf[i] = (k0[i].to_int() ^ 0x36).to_byte()
    outer_buf[i] = (k0[i].to_int() ^ 0x5c).to_byte()
  }
  for i = 0; i < msg.length(); i = i + 1 {
    inner_buf[64 + i] = msg[i]
  }
  let inner_hash = sha256_fixed(inner_buf)
  for i = 0; i < 32; i = i + 1 {
    outer_buf[64 + i] = inner_hash[i]
  }
  let mac = sha256_fixed(outer_buf)
  zeroize_fixed(k0)
  zeroize_fixed(inner_buf)
  zeroize_fixed(outer_buf)
  zeroize_fixed(inner_hash)
  mac
}

///|
fn ct_equal_bytes_internal(a : Bytes, b : Bytes) -> Bool {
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
fn concat_chunks(chunks : Array[Bytes]) -> Bytes {
  let mut total = 0
  for c in chunks {
    total = total + c.length()
  }
  let out : FixedArray[Byte] = FixedArray::make(total, b'\x00')
  let mut pos = 0
  for c in chunks {
    for i = 0; i < c.length(); i = i + 1 {
      out[pos] = c[i]
      pos = pos + 1
    }
  }
  let res = Bytes::from_array(out)
  zeroize_fixed(out)
  res
}

///|
fn encode_u32_be(v : Int32) -> Bytes {
  let u = v.reinterpret_as_uint()
  let out : FixedArray[Byte] = [
    ((u >> 24) & 0xFFU).to_byte(),
    ((u >> 16) & 0xFFU).to_byte(),
    ((u >> 8) & 0xFFU).to_byte(),
    (u & 0xFFU).to_byte(),
  ]
  let res = Bytes::from_array(out)
  zeroize_fixed(out)
  res
}

///|
fn encode_i64_be(v : Int64) -> Bytes {
  let u = v.reinterpret_as_uint64()
  let out : FixedArray[Byte] = FixedArray::make(8, b'\x00')
  for i = 0; i < 8; i = i + 1 {
    let shift = (7 - i) * 8
    out[i] = ((u >> shift) & 0xFFUL).to_byte()
  }
  let res = Bytes::from_array(out)
  zeroize_fixed(out)
  res
}

///|
fn length_prefixed(src : Bytes) -> Bytes {
  concat_chunks([encode_u32_be(src.length()), src])
}

///|
fn hex_nibble(c : Char) -> Int32? {
  match c {
    '0' => Some(0)
    '1' => Some(1)
    '2' => Some(2)
    '3' => Some(3)
    '4' => Some(4)
    '5' => Some(5)
    '6' => Some(6)
    '7' => Some(7)
    '8' => Some(8)
    '9' => Some(9)
    'a' | 'A' => Some(10)
    'b' | 'B' => Some(11)
    'c' | 'C' => Some(12)
    'd' | 'D' => Some(13)
    'e' | 'E' => Some(14)
    'f' | 'F' => Some(15)
    _ => None
  }
}

///|
fn lower_hex_char(c : Char) -> Char? {
  match c {
    '0' | '1' | '2' | '3' | '4' | '5' | '6' | '7' | '8' | '9' => Some(c)
    'a' | 'A' => Some('a')
    'b' | 'B' => Some('b')
    'c' | 'C' => Some('c')
    'd' | 'D' => Some('d')
    'e' | 'E' => Some('e')
    'f' | 'F' => Some('f')
    _ => None
  }
}

///|
/// Validates and normalizes a cryptographic nonce hex string to canonical lowercase hex.
/// Enforces even length in `[24, 64]` hex characters (12..32 bytes) and strictly ASCII hex digits
/// so uppercase/mixed-case variants of the same nonce bytes always collide (`RB-17`, `SCR-035`).
pub fn canonicalize_nonce_hex(raw : String) -> String raise CustodyError {
  let mut count = 0
  let sb = StringBuilder(capacity=raw.length())
  for ch in raw {
    match lower_hex_char(ch) {
      Some(lc) => {
        sb.write_char(lc)
        count = count + 1
      }
      None =>
        raise CustodyRejected(
          code=@crypto_types.InvalidEncoding,
          key_id="",
          request_id="",
          reason="nonce_hex_contains_non_hex_char",
        )
    }
  }
  if count < 24 || count > 64 || (count & 1) != 0 {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id="",
      request_id="",
      reason="nonce_hex_invalid_length",
    )
  }
  sb.to_string()
}

///|
fn digest32_from_hex(hex : String) -> @crypto_types.Digest32? {
  if hex.length() != 64 {
    return None
  }
  let out : FixedArray[Byte] = FixedArray::make(32, b'\x00')
  for i = 0; i < 32; i = i + 1 {
    let hi_ch = match hex.get_char(i * 2) {
      Some(c) => c
      None => return None
    }
    let lo_ch = match hex.get_char(i * 2 + 1) {
      Some(c) => c
      None => return None
    }
    let hi = match hex_nibble(hi_ch) {
      Some(v) => v
      None => return None
    }
    let lo = match hex_nibble(lo_ch) {
      Some(v) => v
      None => return None
    }
    out[i] = ((hi << 4) | lo).to_byte()
  }
  @crypto_types.Digest32::from_fixed(out)
}

///|
/// Computes the canonical SHA-256 intent digest bound to exact operation parameters:
/// `(operation_tag, key_id, key_epoch, canonical_nonce, payload_bytes)` (`RB-18`, `SCR-022`).
/// Every field is length-prefixed so boundary shifts cannot collide (`SCR-017`).
pub fn compute_operation_intent_digest(
  op : @crypto_types.KeyOperation,
  key_id : String,
  key_epoch : Int64,
  nonce : @crypto_types.NonceIdentity?,
  payload : Bytes,
) -> @crypto_types.Digest32 raise CustodyError {
  let (has_nonce, canon_nonce_bytes) = match nonce {
    Some(n) => {
      if n.key_id != key_id || n.key_epoch != key_epoch {
        raise CustodyRejected(
          code=@crypto_types.BoundaryMismatch,
          key_id~,
          request_id="",
          reason="nonce_identity_mismatch_in_intent_digest",
        )
      }
      let canon = canonicalize_nonce_hex(n.nonce_hex)
      (b"\x01", @utf8.encode(canon))
    }
    None => (b"\x00", b"")
  }
  let framed = concat_chunks([
    @utf8.encode("selune:custody:intent:v2"),
    length_prefixed(@utf8.encode(op_to_wire(op))),
    length_prefixed(@utf8.encode(key_id)),
    encode_i64_be(key_epoch),
    has_nonce,
    length_prefixed(canon_nonce_bytes),
    length_prefixed(payload),
  ])
  sha256_digest32(framed)
}

///|
fn canonicalize_hex_bytes_opt(raw : String) -> String? {
  let len = raw.length()
  if len < 2 || len > 512 || (len & 1) != 0 {
    return None
  }
  let sb = StringBuilder(capacity=len)
  for ch in raw {
    match lower_hex_char(ch) {
      Some(lc) => sb.write_char(lc)
      None => return None
    }
  }
  Some(sb.to_string())
}

///|
fn canonicalize_physical_hex_opt(raw : String) -> String? {
  match digest32_from_hex(raw) {
    Some(d) => Some(d.to_hex())
    None => None
  }
}

///|
/// Internal physical key fingerprint: never exposes raw key bytes, survives key reimport.
fn physical_key_fingerprint(
  secret : FixedArray[Byte],
) -> @crypto_types.Digest32 {
  let prefix = @utf8.encode("selune:custody:physical-key:v1:")
  let buf : FixedArray[Byte] = FixedArray::make(
    prefix.length() + secret.length(),
    b'\x00',
  )
  for i = 0; i < prefix.length(); i = i + 1 {
    buf[i] = prefix[i]
  }
  for i = 0; i < secret.length(); i = i + 1 {
    buf[prefix.length() + i] = secret[i]
  }
  let digest = sha256_fixed(buf)
  zeroize_fixed(buf)
  @crypto_types.Digest32::from_fixed(digest).unwrap()
}

///|
/// Computes the canonical domain-separated SHA-256 fingerprint for raw key material
/// (public key or secret material) used to bind revocation across key_id aliases.
pub fn compute_key_material_fingerprint(
  material : Bytes,
) -> @crypto_types.Digest32 {
  let buf = bytes_to_fixed(material)
  let digest = physical_key_fingerprint(buf)
  zeroize_fixed(buf)
  digest
}
