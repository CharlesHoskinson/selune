///|
/// Pure MoonBit FIPS 180-4 SHA-256, FIPS 180-4 SHA-512, constant-time compare,
/// and strict RFC 8032 PureEdDSA (Ed25519) signing and verification.

///|
let svc_hex_digits : FixedArray[Char] = [
  '0', '1', '2', '3', '4', '5', '6', '7', '8', '9', 'a', 'b', 'c', 'd', 'e', 'f',
]

///|
pub fn bytes_to_hex(bs : Bytes) -> String {
  let sb = StringBuilder(capacity=bs.length() * 2)
  for i = 0; i < bs.length(); i = i + 1 {
    let v = bs[i].to_int()
    sb.write_char(svc_hex_digits[(v >> 4) & 0xF])
    sb.write_char(svc_hex_digits[v & 0xF])
  }
  sb.to_string()
}

///|
fn hex_nibble(c : Char) -> Int {
  let v = c.to_int()
  if v >= 48 && v <= 57 {
    v - 48
  } else if v >= 97 && v <= 102 {
    v - 97 + 10
  } else if v >= 65 && v <= 70 {
    v - 65 + 10
  } else {
    -1
  }
}

///|
pub fn hex_to_bytes(hex : String) -> Result[Bytes, String] {
  let chars = hex.to_array()
  if chars.length() % 2 != 0 {
    return Err("odd hex length")
  }
  let out_len = chars.length() / 2
  let arr : FixedArray[Byte] = FixedArray::make(out_len, b'\x00')
  for i = 0; i < out_len; i = i + 1 {
    let hi = hex_nibble(chars[i * 2])
    let lo = hex_nibble(chars[i * 2 + 1])
    if hi < 0 || lo < 0 {
      return Err("invalid hex character")
    }
    arr[i] = ((hi << 4) | lo).to_byte()
  }
  Ok(Bytes::makei(out_len, fn(i) { arr[i] }))
}

///|
pub fn constant_time_eq_bytes(a : Bytes, b : Bytes) -> Bool {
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
pub fn constant_time_eq_str(a : String, b : String) -> Bool {
  constant_time_eq_bytes(str_to_utf8(a), str_to_utf8(b))
}

///|
pub fn concat_bytes(parts : Array[Bytes]) -> Bytes {
  let mut total = 0
  for p in parts {
    total = total + p.length()
  }
  let out : FixedArray[Byte] = FixedArray::make(total, b'\x00')
  let mut off = 0
  for p in parts {
    for i = 0; i < p.length(); i = i + 1 {
      out[off + i] = p[i]
    }
    off = off + p.length()
  }
  Bytes::makei(total, fn(i) { out[i] })
}

///|
pub fn slice_bytes(bs : Bytes, start : Int, len : Int) -> Bytes {
  Bytes::makei(len, fn(i) { bs[start + i] })
}

// ============================================================================
// FIPS 180-4 SHA-256
// ============================================================================

///|
let svc_sha256_k : FixedArray[UInt] = [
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
fn svc_rotr32(x : UInt, n : Int) -> UInt {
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
      let s0 = svc_rotr32(w[i - 15], 7) ^ svc_rotr32(w[i - 15], 18) ^ (w[i - 15] >> 3)
      let s1 = svc_rotr32(w[i - 2], 17) ^ svc_rotr32(w[i - 2], 19) ^ (w[i - 2] >> 10)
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
      let s1 = svc_rotr32(e, 6) ^ svc_rotr32(e, 11) ^ svc_rotr32(e, 25)
      let ch = (e & f) ^ (e.lnot() & g)
      let temp1 = h + s1 + ch + svc_sha256_k[i] + w[i]
      let s0 = svc_rotr32(a, 2) ^ svc_rotr32(a, 13) ^ svc_rotr32(a, 22)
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
pub fn sha256_hex(s : String) -> String {
  bytes_to_hex(sha256_bytes(str_to_utf8(s)))
}

///|
pub fn sha256_bytes_hex(bs : Bytes) -> String {
  bytes_to_hex(sha256_bytes(bs))
}

// ============================================================================
// FIPS 180-4 SHA-512 (for RFC 8032 PureEdDSA)
// ============================================================================

///|
let svc_sha512_k : FixedArray[UInt64] = [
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
fn svc_rotr64(x : UInt64, n : Int) -> UInt64 {
  (x >> n) | (x << (64 - n))
}

///|
pub fn sha512_bytes(msg : Bytes) -> Bytes {
  let msg_len = msg.length()
  let bit_len = msg_len.to_int64().reinterpret_as_uint64() * 8UL
  let rem = (msg_len + 17) % 128
  let pad_len = if rem == 0 { 0 } else { 128 - rem }
  let total = msg_len + 1 + pad_len + 16
  let padded : FixedArray[Byte] = FixedArray::make(total, b'\x00')
  for i = 0; i < msg_len; i = i + 1 {
    padded[i] = msg[i]
  }
  padded[msg_len] = b'\x80'
  for i = 0; i < 8; i = i + 1 {
    let shift = (7 - i) * 8
    padded[total - 8 + i] = ((bit_len >> shift) & 0xFFUL).to_byte()
  }

  let mut h0 = 0x6a09e667f3bcc908UL
  let mut h1 = 0xbb67ae8584caa73bUL
  let mut h2 = 0x3c6ef372fe94f82bUL
  let mut h3 = 0xa54ff53a5f1d36f1UL
  let mut h4 = 0x510e527fade682d1UL
  let mut h5 = 0x9b05688c2b3e6c1fUL
  let mut h6 = 0x1f83d9abfb41bd6bUL
  let mut h7 = 0x5be0cd19137e2179UL

  let w : FixedArray[UInt64] = FixedArray::make(80, 0UL)
  let mut off = 0
  while off < total {
    for i = 0; i < 16; i = i + 1 {
      let idx = off + i * 8
      w[i] = (padded[idx].to_uint64() << 56) |
        (padded[idx + 1].to_uint64() << 48) |
        (padded[idx + 2].to_uint64() << 40) |
        (padded[idx + 3].to_uint64() << 32) |
        (padded[idx + 4].to_uint64() << 24) |
        (padded[idx + 5].to_uint64() << 16) |
        (padded[idx + 6].to_uint64() << 8) |
        padded[idx + 7].to_uint64()
    }
    for i = 16; i < 80; i = i + 1 {
      let s0 = svc_rotr64(w[i - 15], 1) ^ svc_rotr64(w[i - 15], 8) ^ (w[i - 15] >> 7)
      let s1 = svc_rotr64(w[i - 2], 19) ^ svc_rotr64(w[i - 2], 61) ^ (w[i - 2] >> 6)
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
      let s1 = svc_rotr64(e, 14) ^ svc_rotr64(e, 18) ^ svc_rotr64(e, 41)
      let ch = (e & f) ^ (e.lnot() & g)
      let temp1 = h + s1 + ch + svc_sha512_k[i] + w[i]
      let s0 = svc_rotr64(a, 28) ^ svc_rotr64(a, 34) ^ svc_rotr64(a, 39)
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
  let hs : FixedArray[UInt64] = [h0, h1, h2, h3, h4, h5, h6, h7]
  Bytes::makei(64, fn(i) {
    let word = hs[i / 8]
    let shift = (7 - (i % 8)) * 8
    ((word >> shift) & 0xFFUL).to_byte()
  })
}

// ============================================================================
// RFC 8032 PureEdDSA (Ed25519) — Strict Canonical Verification & Signing
// ============================================================================

///|
let ed_zero : @bigint.BigInt = 0N

///|
let ed_one : @bigint.BigInt = 1N

///|
let ed_two : @bigint.BigInt = 2N

///|
let ed_p : @bigint.BigInt = 57896044618658097711785492504343953926634992332820282019728792003956564819949N

///|
let ed_l : @bigint.BigInt = 7237005577332262213973186563042994240857116359379907606001950938285454250989N

///|
let ed_d : @bigint.BigInt = 37095705934669439343138083508754565189542113879843219016388785533085940283555N

///|
let ed_d2 : @bigint.BigInt = (ed_d + ed_d) % ed_p

///|
let ed_sqrt_m1 : @bigint.BigInt = 19681161376707505956807079304988542015446066515923890162744021073123829784752N

///|
let ed_bx : @bigint.BigInt = 15112221349535400772501151409588531511454012693041857206046113283949847762202N

///|
let ed_by : @bigint.BigInt = 46316835694926478169428394003475163141307993866256225615783033603165251855960N

///|
let ed_p_minus_2 : @bigint.BigInt = ed_p - ed_two

///|
let ed_p_minus_5_div_8 : @bigint.BigInt = (ed_p - @bigint.BigInt::from_int(5)) /
  @bigint.BigInt::from_int(8)

///|
fn ed_mod_p(x : @bigint.BigInt) -> @bigint.BigInt {
  let r = x % ed_p
  if r < ed_zero {
    r + ed_p
  } else {
    r
  }
}

///|
fn ed_mod_l(x : @bigint.BigInt) -> @bigint.BigInt {
  let r = x % ed_l
  if r < ed_zero {
    r + ed_l
  } else {
    r
  }
}

///|
fn ed_pow_mod_p(
  base : @bigint.BigInt,
  exp : @bigint.BigInt,
) -> @bigint.BigInt {
  let mut result = ed_one
  let mut b = ed_mod_p(base)
  let mut e = exp
  while e > ed_zero {
    if (e & ed_one) == ed_one {
      result = (result * b) % ed_p
    }
    b = (b * b) % ed_p
    e = e >> 1
  }
  result
}

///|
fn ed_inv(x : @bigint.BigInt) -> @bigint.BigInt {
  ed_pow_mod_p(x, ed_p_minus_2)
}

///|
priv struct EdPoint {
  x : @bigint.BigInt
  y : @bigint.BigInt
  z : @bigint.BigInt
  t : @bigint.BigInt
}

///|
fn ed_identity() -> EdPoint {
  { x: ed_zero, y: ed_one, z: ed_one, t: ed_zero }
}

///|
fn ed_base_point() -> EdPoint {
  { x: ed_bx, y: ed_by, z: ed_one, t: (ed_bx * ed_by) % ed_p }
}

///|
fn ed_point_add(p1 : EdPoint, p2 : EdPoint) -> EdPoint {
  let a = ed_mod_p((p1.y - p1.x) * (p2.y - p2.x))
  let b = ed_mod_p((p1.y + p1.x) * (p2.y + p2.x))
  let c = ed_mod_p(ed_d2 * p1.t * p2.t)
  let d = ed_mod_p(ed_two * p1.z * p2.z)
  let e = ed_mod_p(b - a)
  let f = ed_mod_p(d - c)
  let g = ed_mod_p(d + c)
  let h = ed_mod_p(b + a)
  {
    x: (e * f) % ed_p,
    y: (g * h) % ed_p,
    t: (e * h) % ed_p,
    z: (f * g) % ed_p,
  }
}

///|
fn ed_scalar_mul(scalar : @bigint.BigInt, pt : EdPoint) -> EdPoint {
  let mut acc = ed_identity()
  let mut addend = pt
  let mut k = scalar
  while k > ed_zero {
    if (k & ed_one) == ed_one {
      acc = ed_point_add(acc, addend)
    }
    addend = ed_point_add(addend, addend)
    k = k >> 1
  }
  acc
}

///|
fn ed_point_eq(p1 : EdPoint, p2 : EdPoint) -> Bool {
  let x1z2 = (p1.x * p2.z) % ed_p
  let x2z1 = (p2.x * p1.z) % ed_p
  if x1z2 != x2z1 {
    return false
  }
  let y1z2 = (p1.y * p2.z) % ed_p
  let y2z1 = (p2.y * p1.z) % ed_p
  y1z2 == y2z1
}

///|
fn ed_is_identity(pt : EdPoint) -> Bool {
  ed_point_eq(pt, ed_identity())
}

///|
fn ed_le_bytes_to_bigint(bs : Bytes) -> @bigint.BigInt {
  let mut acc = ed_zero
  let mut i = bs.length() - 1
  while i >= 0 {
    acc = (acc << 8) + @bigint.BigInt::from_int(bs[i].to_int())
    i = i - 1
  }
  acc
}

///|
fn ed_bigint_to_le32(n : @bigint.BigInt) -> Bytes {
  let out : FixedArray[Byte] = FixedArray::make(32, b'\x00')
  let mut v = n
  let mask = @bigint.BigInt::from_int(255)
  for i = 0; i < 32; i = i + 1 {
    out[i] = (v & mask).to_int().to_byte()
    v = v >> 8
  }
  Bytes::makei(32, fn(i) { out[i] })
}

///|
fn ed_encode_point(pt : EdPoint) -> Bytes {
  let zi = ed_inv(pt.z)
  let x = (pt.x * zi) % ed_p
  let y = (pt.y * zi) % ed_p
  let raw = ed_bigint_to_le32(y)
  let sign_bit = if (x & ed_one) == ed_one { 0x80 } else { 0x00 }
  Bytes::makei(32, fn(i) {
    if i == 31 {
      (raw[31].to_int() | sign_bit).to_byte()
    } else {
      raw[i]
    }
  })
}

///|
fn ed_decode_point_strict(enc : Bytes) -> Result[EdPoint, String] {
  if enc.length() != 32 {
    return Err("Ed25519 point must be 32 bytes")
  }
  let sign = (enc[31].to_int() >> 7) & 1
  let y_bytes = Bytes::makei(32, fn(i) {
    if i == 31 {
      (enc[31].to_int() & 0x7F).to_byte()
    } else {
      enc[i]
    }
  })
  let y = ed_le_bytes_to_bigint(y_bytes)
  if y >= ed_p {
    return Err("non-canonical Ed25519 point encoding (y >= p)")
  }
  let y2 = (y * y) % ed_p
  let u = ed_mod_p(y2 - ed_one)
  let v = ed_mod_p(ed_d * y2 + ed_one)
  let v3 = (v * v % ed_p) * v % ed_p
  let v7 = (v3 * v3 % ed_p) * v % ed_p
  let mut x = (u * v3 % ed_p) * ed_pow_mod_p(u * v7 % ed_p, ed_p_minus_5_div_8) % ed_p
  let vx2 = (v * x % ed_p) * x % ed_p
  if vx2 != u {
    if vx2 == ed_mod_p(ed_zero - u) {
      x = (x * ed_sqrt_m1) % ed_p
    } else {
      return Err("Ed25519 point not on curve")
    }
  }
  if x == ed_zero && sign == 1 {
    return Err("non-canonical Ed25519 zero x with sign=1")
  }
  let x_parity = (x & ed_one).to_int()
  if x_parity != sign {
    x = ed_mod_p(ed_zero - x)
  }
  Ok({ x, y, z: ed_one, t: (x * y) % ed_p })
}

///|
/// Ed25519 keypair (seed stays private to signer / test fixture; service only stores public key).
#derive(Eq, Debug)
pub(all) struct Ed25519Keypair {
  seed : Bytes
  public_key : Bytes
}

///|
pub fn ed25519_keypair_from_seed(seed : Bytes) -> Result[Ed25519Keypair, String] {
  if seed.length() != 32 {
    return Err("Ed25519 seed must be 32 bytes")
  }
  let h = sha512_bytes(seed)
  let clamped : FixedArray[Byte] = FixedArray::make(32, b'\x00')
  for i = 0; i < 32; i = i + 1 {
    clamped[i] = h[i]
  }
  clamped[0] = (clamped[0].to_int() & 248).to_byte()
  clamped[31] = ((clamped[31].to_int() & 127) | 64).to_byte()
  let s = ed_le_bytes_to_bigint(Bytes::makei(32, fn(i) { clamped[i] }))
  let pub_bytes = ed_encode_point(ed_scalar_mul(s, ed_base_point()))
  Ok({ seed, public_key: pub_bytes })
}

///|
pub fn ed25519_sign(seed : Bytes, msg : Bytes) -> Result[Bytes, String] {
  if seed.length() != 32 {
    return Err("Ed25519 seed must be 32 bytes")
  }
  let h = sha512_bytes(seed)
  let clamped : FixedArray[Byte] = FixedArray::make(32, b'\x00')
  for i = 0; i < 32; i = i + 1 {
    clamped[i] = h[i]
  }
  clamped[0] = (clamped[0].to_int() & 248).to_byte()
  clamped[31] = ((clamped[31].to_int() & 127) | 64).to_byte()
  let s = ed_le_bytes_to_bigint(Bytes::makei(32, fn(i) { clamped[i] }))
  let prefix = slice_bytes(h, 32, 32)
  let pub_bytes = ed_encode_point(ed_scalar_mul(s, ed_base_point()))

  let r_hash = sha512_bytes(concat_bytes([prefix, msg]))
  let r = ed_mod_l(ed_le_bytes_to_bigint(r_hash))
  let r_bytes = ed_encode_point(ed_scalar_mul(r, ed_base_point()))

  let k_hash = sha512_bytes(concat_bytes([r_bytes, pub_bytes, msg]))
  let k = ed_mod_l(ed_le_bytes_to_bigint(k_hash))
  let s_val = ed_mod_l(r + k * s)
  let s_bytes = ed_bigint_to_le32(s_val)
  Ok(concat_bytes([r_bytes, s_bytes]))
}

///|
/// Strict RFC 8032 PureEdDSA verification:
/// - rejects non-canonical point encodings for both A and R
/// - rejects small-order public keys (8*A == identity)
/// - rejects malleable scalars S >= L
/// - checks exact [S]B == R + [k]A
pub fn ed25519_verify_strict(
  public_key : Bytes,
  msg : Bytes,
  signature : Bytes,
) -> Bool {
  if public_key.length() != 32 || signature.length() != 64 {
    return false
  }
  let a_pt = match ed_decode_point_strict(public_key) {
    Ok(p) => p
    Err(_) => return false
  }
  if ed_is_identity(ed_scalar_mul(@bigint.BigInt::from_int(8), a_pt)) {
    return false
  }
  let r_bytes = slice_bytes(signature, 0, 32)
  let r_pt = match ed_decode_point_strict(r_bytes) {
    Ok(p) => p
    Err(_) => return false
  }
  let s_bytes = slice_bytes(signature, 32, 32)
  let s_val = ed_le_bytes_to_bigint(s_bytes)
  if s_val >= ed_l {
    return false
  }
  let k_hash = sha512_bytes(concat_bytes([r_bytes, public_key, msg]))
  let k = ed_mod_l(ed_le_bytes_to_bigint(k_hash))
  let lhs = ed_scalar_mul(s_val, ed_base_point())
  let rhs = ed_point_add(r_pt, ed_scalar_mul(k, a_pt))
  ed_point_eq(lhs, rhs)
}

///|
/// Standard ASN.1 DER SubjectPublicKeyInfo prefix for Ed25519 (OID 1.3.101.112).
pub fn ed25519_spki_der(public_key : Bytes) -> Result[Bytes, String] {
  if public_key.length() != 32 {
    return Err("Ed25519 public key must be 32 bytes")
  }
  let hdr : Bytes = b"\x30\x2a\x30\x05\x06\x03\x2b\x65\x70\x03\x21\x00"
  Ok(concat_bytes([hdr, public_key]))
}
