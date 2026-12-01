///|
/// Pure portable MoonBit cryptographic primitives for distributed threshold signing:
/// - FIPS 180-4 SHA-512
/// - Constant-time GF(2^255 - 19) field arithmetic & complete twisted Edwards Curve25519
/// - Scalar arithmetic modulo prime subgroup order L (including Fermat inversion & Lagrange interpolation)
/// - Strict RFC 8032 PureEdDSA signing & verification
/// - FROST / Schnorr t-of-n verifiable secret sharing, individual share verification,
///   and aggregate Ed25519 signature verification (`[S]B == R + [c]Y`).
/// Zero ambient I/O or FFI; deterministic bit-for-bit across `native`, `wasm`, `wasm-gc`, and `js`.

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
fn rotr64(x : UInt64, n : Int32) -> UInt64 {
  (x >> n) | (x << (64 - n))
}

///|
/// Pure portable FIPS 180-4 SHA-512 returning 64 raw bytes.
pub fn sha512(data : Bytes) -> Bytes {
  let msg_len = data.length()
  let bit_len = msg_len.to_uint64() * 8UL
  let rem = (msg_len + 17) % 128
  let pad_zeros = if rem == 0 { 0 } else { 128 - rem }
  let total_len = msg_len + 1 + pad_zeros + 16
  let buf = FixedArray::make(total_len, b'\x00')
  for i = 0; i < msg_len; i = i + 1 {
    buf[i] = data[i]
  }
  buf[msg_len] = b'\x80'
  // High 64 bits of 128-bit bit length are 0 for byte lengths < 2^61.
  for i = 0; i < 8; i = i + 1 {
    let shift = (7 - i) * 8
    buf[total_len - 8 + i] = ((bit_len >> shift) & 0xFFUL).to_byte()
  }

  let mut h0 : UInt64 = 0x6a09e667f3bcc908UL
  let mut h1 : UInt64 = 0xbb67ae8584caa73bUL
  let mut h2 : UInt64 = 0x3c6ef372fe94f82bUL
  let mut h3 : UInt64 = 0xa54ff53a5f1d36f1UL
  let mut h4 : UInt64 = 0x510e527fade682d1UL
  let mut h5 : UInt64 = 0x9b05688c2b3e6c1fUL
  let mut h6 : UInt64 = 0x1f83d9abfb41bd6bUL
  let mut h7 : UInt64 = 0x5be0cd19137e2179UL

  let w = FixedArray::make(80, 0UL)
  let mut offset = 0
  while offset < total_len {
    for i = 0; i < 16; i = i + 1 {
      let idx = offset + i * 8
      w[i] = (buf[idx].to_uint64() << 56) |
        (buf[idx + 1].to_uint64() << 48) |
        (buf[idx + 2].to_uint64() << 40) |
        (buf[idx + 3].to_uint64() << 32) |
        (buf[idx + 4].to_uint64() << 24) |
        (buf[idx + 5].to_uint64() << 16) |
        (buf[idx + 6].to_uint64() << 8) |
        buf[idx + 7].to_uint64()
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
      let ch = (e & f) ^ (e.lnot() & g)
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
    offset = offset + 128
  }

  let out = FixedArray::make(64, b'\x00')
  let hs : FixedArray[UInt64] = [h0, h1, h2, h3, h4, h5, h6, h7]
  for i = 0; i < 8; i = i + 1 {
    let v = hs[i]
    for j = 0; j < 8; j = j + 1 {
      let shift = (7 - j) * 8
      out[i * 8 + j] = ((v >> shift) & 0xFFUL).to_byte()
    }
  }
  Bytes::from_array(out)
}

///|
fn ct_bytes_eq(a : Bytes, b : Bytes) -> Bool {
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
fn slice_bytes(src : Bytes, start : Int32, len : Int32) -> Bytes {
  let out = FixedArray::make(len, b'\x00')
  for i = 0; i < len; i = i + 1 {
    out[i] = src[start + i]
  }
  Bytes::from_array(out)
}

///|
fn concat_bytes(parts : Array[Bytes]) -> Bytes {
  let mut total = 0
  for p in parts {
    total = total + p.length()
  }
  let out = FixedArray::make(total, b'\x00')
  let mut pos = 0
  for p in parts {
    for i = 0; i < p.length(); i = i + 1 {
      out[pos] = p[i]
      pos = pos + 1
    }
  }
  Bytes::from_array(out)
}

///|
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
fn hex_nibble(ch : Int32) -> Int32? {
  if ch >= '0'.to_int() && ch <= '9'.to_int() {
    Some(ch - '0'.to_int())
  } else if ch >= 'a'.to_int() && ch <= 'f'.to_int() {
    Some(ch - 'a'.to_int() + 10)
  } else if ch >= 'A'.to_int() && ch <= 'F'.to_int() {
    Some(ch - 'A'.to_int() + 10)
  } else {
    None
  }
}

///|
pub fn hex_to_bytes(hex : String) -> Bytes? {
  let chars : Array[Int32] = []
  for ch in hex {
    chars.push(ch.to_int())
  }
  if chars.length() % 2 != 0 {
    return None
  }
  let n = chars.length() / 2
  let out = FixedArray::make(n, b'\x00')
  for i = 0; i < n; i = i + 1 {
    match (hex_nibble(chars[2 * i]), hex_nibble(chars[2 * i + 1])) {
      (Some(hi), Some(lo)) => out[i] = ((hi << 4) | lo).to_byte()
      _ => return None
    }
  }
  Some(Bytes::from_array(out))
}

///|
/// Field element in GF(2^255 - 19): 16 signed 64-bit limbs, radix 2^16.
priv struct Gf {
  limbs : FixedArray[Int64]
}

///|
/// Extended homogeneous twisted Edwards point (X : Y : Z : T) with x=X/Z, y=Y/Z, xy=T/Z.
priv struct EdPoint {
  x : Gf
  y : Gf
  z : Gf
  t : Gf
}

///|
fn gf_zero() -> Gf {
  { limbs: FixedArray::make(16, 0L), }
}

///|
fn gf_one() -> Gf {
  let l = FixedArray::make(16, 0L)
  l[0] = 1L
  { limbs: l, }
}

///|
fn gf_copy(a : Gf) -> Gf {
  let l = FixedArray::make(16, 0L)
  for i = 0; i < 16; i = i + 1 {
    l[i] = a.limbs[i]
  }
  { limbs: l, }
}

///|
let gf_d : Gf = {
  limbs: [
    0x78a3L, 0x1359L, 0x4dcaL, 0x75ebL, 0xd8abL, 0x4141L, 0x0a4dL, 0x0070L, 0xe898L,
    0x7779L, 0x4079L, 0x8cc7L, 0xfe73L, 0x2b6fL, 0x6ceeL, 0x5203L,
  ],
}

///|
let gf_d2 : Gf = {
  limbs: [
    0xf159L, 0x26b2L, 0x9b94L, 0xebd6L, 0xb156L, 0x8283L, 0x149aL, 0x00e0L, 0xd130L,
    0xeef3L, 0x80f2L, 0x198eL, 0xfce7L, 0x56dfL, 0xd9dcL, 0x2406L,
  ],
}

///|
let gf_bx : Gf = {
  limbs: [
    0xd51aL, 0x8f25L, 0x2d60L, 0xc956L, 0xa7b2L, 0x9525L, 0xc760L, 0x692cL, 0xdc5cL,
    0xfdd6L, 0xe231L, 0xc0a4L, 0x53feL, 0xcd6eL, 0x36d3L, 0x2169L,
  ],
}

///|
let gf_by : Gf = {
  limbs: [
    0x6658L, 0x6666L, 0x6666L, 0x6666L, 0x6666L, 0x6666L, 0x6666L, 0x6666L, 0x6666L,
    0x6666L, 0x6666L, 0x6666L, 0x6666L, 0x6666L, 0x6666L, 0x6666L,
  ],
}

///|
let gf_sqrt_m1 : Gf = {
  limbs: [
    0xa0b0L, 0x4a0eL, 0x1b27L, 0xc4eeL, 0xe478L, 0xad2fL, 0x1806L, 0x2f43L, 0xd7a7L,
    0x3dfbL, 0x0099L, 0x2b4dL, 0xdf0bL, 0x4fc1L, 0x2480L, 0x2b83L,
  ],
}

///|
/// Prime subgroup order L = 2^252 + 27742317777372353535851937790883648493 (little-endian bytes).
let ed25519_l_bytes : FixedArray[Int32] = [
  0xed, 0xd3, 0xf5, 0x5c, 0x1a, 0x63, 0x12, 0x58, 0xd6, 0x9c, 0xf7, 0xa2, 0xde, 0xf9,
  0xde, 0x14, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
  0x00, 0x00, 0x00, 0x10,
]

///|
/// L - 2 (little-endian bytes) for Fermat modular inversion `a^(L - 2) mod L`.
let ed25519_l_minus_2_bytes : FixedArray[Int32] = [
  0xeb, 0xd3, 0xf5, 0x5c, 0x1a, 0x63, 0x12, 0x58, 0xd6, 0x9c, 0xf7, 0xa2, 0xde, 0xf9,
  0xde, 0x14, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
  0x00, 0x00, 0x00, 0x10,
]

///|
fn car25519(o : Gf) -> Unit {
  for i = 0; i < 16; i = i + 1 {
    o.limbs[i] = o.limbs[i] + 65536L
    let c = o.limbs[i] >> 16
    if i < 15 {
      o.limbs[i + 1] = o.limbs[i + 1] + c - 1L
    } else {
      o.limbs[0] = o.limbs[0] + 38L * (c - 1L)
    }
    o.limbs[i] = o.limbs[i] - (c << 16)
  }
}

///|
fn gf_sel(p : Gf, q : Gf, b : Int64) -> Unit {
  let c = b - 1L
  let mask = c.lnot()
  for i = 0; i < 16; i = i + 1 {
    let t = mask & (p.limbs[i] ^ q.limbs[i])
    p.limbs[i] = p.limbs[i] ^ t
    q.limbs[i] = q.limbs[i] ^ t
  }
}

///|
fn gf_add(a : Gf, b : Gf) -> Gf {
  let o = FixedArray::make(16, 0L)
  for i = 0; i < 16; i = i + 1 {
    o[i] = a.limbs[i] + b.limbs[i]
  }
  { limbs: o, }
}

///|
fn gf_sub(a : Gf, b : Gf) -> Gf {
  let o = FixedArray::make(16, 0L)
  for i = 0; i < 16; i = i + 1 {
    o[i] = a.limbs[i] - b.limbs[i]
  }
  { limbs: o, }
}

///|
fn gf_mul(a : Gf, b : Gf) -> Gf {
  let t = FixedArray::make(31, 0L)
  for i = 0; i < 16; i = i + 1 {
    let ai = a.limbs[i]
    for j = 0; j < 16; j = j + 1 {
      t[i + j] = t[i + j] + ai * b.limbs[j]
    }
  }
  for i = 0; i < 15; i = i + 1 {
    t[i] = t[i] + 38L * t[i + 16]
  }
  let o : Gf = { limbs: FixedArray::make(16, 0L), }
  for i = 0; i < 16; i = i + 1 {
    o.limbs[i] = t[i]
  }
  car25519(o)
  car25519(o)
  o
}

///|
fn gf_sq(a : Gf) -> Gf {
  gf_mul(a, a)
}

///|
fn gf_to_bytes(n : Gf) -> Bytes {
  let t = gf_copy(n)
  car25519(t)
  car25519(t)
  car25519(t)
  let m = gf_zero()
  for _j = 0; _j < 2; _j = _j + 1 {
    m.limbs[0] = t.limbs[0] - 0xffedL
    for i = 1; i < 15; i = i + 1 {
      m.limbs[i] = t.limbs[i] - 0xffffL - ((m.limbs[i - 1] >> 16) & 1L)
      m.limbs[i - 1] = m.limbs[i - 1] & 0xffffL
    }
    m.limbs[15] = t.limbs[15] - 0x7fffL - ((m.limbs[14] >> 16) & 1L)
    let b = (m.limbs[15] >> 16) & 1L
    m.limbs[14] = m.limbs[14] & 0xffffL
    gf_sel(t, m, 1L - b)
  }
  let out = FixedArray::make(32, b'\x00')
  for i = 0; i < 16; i = i + 1 {
    out[2 * i] = (t.limbs[i] & 0xffL).to_byte()
    out[2 * i + 1] = ((t.limbs[i] >> 8) & 0xffL).to_byte()
  }
  Bytes::from_array(out)
}

///|
fn gf_from_bytes(b : Bytes) -> Gf {
  let l = FixedArray::make(16, 0L)
  for i = 0; i < 16; i = i + 1 {
    l[i] = b[2 * i].to_int64() + (b[2 * i + 1].to_int64() << 8)
  }
  l[15] = l[15] & 0x7fffL
  { limbs: l, }
}

///|
fn y_is_canonical_field(b : Bytes) -> Bool {
  let b31 = b[31].to_int() & 0x7f
  if b31 < 0x7f {
    return true
  }
  for i = 30; i >= 1; i = i - 1 {
    if b[i].to_int() < 0xff {
      return true
    }
  }
  b[0].to_int() < 0xed
}

///|
fn gf_eq(a : Gf, b : Gf) -> Bool {
  ct_bytes_eq(gf_to_bytes(a), gf_to_bytes(b))
}

///|
fn gf_is_zero(a : Gf) -> Bool {
  let bytes = gf_to_bytes(a)
  let mut acc = 0
  for i = 0; i < 32; i = i + 1 {
    acc = acc | bytes[i].to_int()
  }
  acc == 0
}

///|
fn gf_parity(a : Gf) -> Int32 {
  gf_to_bytes(a)[0].to_int() & 1
}

///|
fn gf_inv(i : Gf) -> Gf {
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
fn gf_pow2523(i : Gf) -> Gf {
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
fn point_identity() -> EdPoint {
  { x: gf_zero(), y: gf_one(), z: gf_one(), t: gf_zero(), }
}

///|
fn point_base() -> EdPoint {
  let x = gf_copy(gf_bx)
  let y = gf_copy(gf_by)
  { x, y, z: gf_one(), t: gf_mul(x, y), }
}

///|
fn point_cswap(p : EdPoint, q : EdPoint, b : Int64) -> Unit {
  gf_sel(p.x, q.x, b)
  gf_sel(p.y, q.y, b)
  gf_sel(p.z, q.z, b)
  gf_sel(p.t, q.t, b)
}

///|
/// Complete twisted Edwards extended-coordinate addition (Hisil et al. 2008).
fn point_add(p : EdPoint, q : EdPoint) -> EdPoint {
  let a = gf_mul(gf_sub(p.y, p.x), gf_sub(q.y, q.x))
  let b = gf_mul(gf_add(p.y, p.x), gf_add(q.y, q.x))
  let c = gf_mul(gf_mul(p.t, q.t), gf_d2)
  let d = gf_mul(gf_add(p.z, p.z), q.z)
  let e = gf_sub(b, a)
  let f = gf_sub(d, c)
  let g = gf_add(d, c)
  let h = gf_add(b, a)
  { x: gf_mul(e, f), y: gf_mul(g, h), z: gf_mul(f, g), t: gf_mul(e, h), }
}

///|
fn point_double(p : EdPoint) -> EdPoint {
  point_add(p, p)
}

///|
fn point_eq(p : EdPoint, q : EdPoint) -> Bool {
  gf_eq(gf_mul(p.x, q.z), gf_mul(q.x, p.z)) &&
  gf_eq(gf_mul(p.y, q.z), gf_mul(q.y, p.z))
}

///|
/// Constant-time scalar multiplication `[s]Q` for 32-byte little-endian scalar `s`.
fn point_scalar_mult(q : EdPoint, s : Bytes) -> EdPoint {
  let mut r = point_identity()
  let mut p = {
    x: gf_copy(q.x),
    y: gf_copy(q.y),
    z: gf_copy(q.z),
    t: gf_copy(q.t),
  }
  for i = 255; i >= 0; i = i - 1 {
    let bit = ((s[i / 8].to_int() >> (i & 7)) & 1).to_int64()
    point_cswap(r, p, bit)
    p = point_add(p, r)
    r = point_double(r)
    point_cswap(r, p, bit)
  }
  r
}

///|
fn point_encode(p : EdPoint) -> Bytes {
  let zi = gf_inv(p.z)
  let tx = gf_mul(p.x, zi)
  let ty = gf_mul(p.y, zi)
  let encoded = gf_to_bytes(ty)
  let out = FixedArray::make(32, b'\x00')
  for i = 0; i < 32; i = i + 1 {
    out[i] = encoded[i]
  }
  out[31] = (out[31].to_int() ^ (gf_parity(tx) << 7)).to_byte()
  Bytes::from_array(out)
}

///|
/// Strict RFC 8032 point decoding rejecting non-canonical `y >= p`, off-curve points, and `-0`.
fn point_decode_strict(b : Bytes) -> EdPoint raise SessionError {
  if b.length() != 32 {
    raise AuthenticationFailed("Ed25519 point must be 32 bytes")
  }
  if !y_is_canonical_field(b) {
    raise AuthenticationFailed("non-canonical Ed25519 y coordinate >= p")
  }
  let sign_bit = (b[31].to_int() >> 7) & 1
  let y = gf_from_bytes(b)
  let y2 = gf_sq(y)
  let u = gf_sub(y2, gf_one())
  let v = gf_add(gf_mul(y2, gf_d), gf_one())
  let v2 = gf_sq(v)
  let v3 = gf_mul(v2, v)
  let v4 = gf_sq(v2)
  let v7 = gf_mul(v4, v3)
  let uv7 = gf_mul(u, v7)
  let mut x = gf_mul(gf_mul(u, v3), gf_pow2523(uv7))
  let vx2 = gf_mul(v, gf_sq(x))
  if !gf_eq(vx2, u) {
    let neg_u = gf_sub(gf_zero(), u)
    if gf_eq(vx2, neg_u) {
      x = gf_mul(x, gf_sqrt_m1)
    } else {
      raise AuthenticationFailed("Ed25519 point not on curve")
    }
  }
  if gf_is_zero(x) {
    if sign_bit == 1 {
      raise AuthenticationFailed("non-canonical Ed25519 negative zero x")
    }
  } else if gf_parity(x) != sign_bit {
    x = gf_sub(gf_zero(), x)
  }
  { x, y, z: gf_one(), t: gf_mul(x, y), }
}

///|
fn point_is_small_order(p : EdPoint) -> Bool {
  let p2 = point_double(p)
  let p4 = point_double(p2)
  let p8 = point_double(p4)
  point_eq(p8, point_identity())
}

///|
fn ed25519_l_scalar_bytes() -> Bytes {
  let out = FixedArray::make(32, b'\x00')
  for i = 0; i < 32; i = i + 1 {
    out[i] = ed25519_l_bytes[i].to_byte()
  }
  Bytes::from_array(out)
}

///|
/// Exact prime-order subgroup check for Ed25519 / RFC 9591 Section 6.1:
/// returns true iff `p != identity` and `[L]p == identity`.
/// Rejects both small-order torsion points AND mixed-order points `[k]B + T`
/// (where `T != identity` has order 2, 4, or 8, since `L == 5 (mod 8)`).
fn point_is_prime_order_non_identity(p : EdPoint) -> Bool {
  if point_eq(p, point_identity()) {
    return false
  }
  point_eq(point_scalar_mult(p, ed25519_l_scalar_bytes()), point_identity())
}

///|
/// Check whether 32-byte little-endian scalar `s` is strictly `< L`.
pub fn scalar_is_canonical(s : Bytes) -> Bool {
  if s.length() != 32 {
    return false
  }
  for i = 31; i >= 0; i = i - 1 {
    let sv = s[i].to_int()
    let lv = ed25519_l_bytes[i]
    if sv < lv {
      return true
    }
    if sv > lv {
      return false
    }
  }
  false
}

///|
pub fn scalar_is_zero(s : Bytes) -> Bool {
  if s.length() != 32 {
    return false
  }
  let mut acc = 0
  for i = 0; i < 32; i = i + 1 {
    acc = acc | s[i].to_int()
  }
  acc == 0
}

///|
/// Reduces a 64-element little-endian non-negative integer array modulo `L` into 32 canonical bytes.
/// Pre-normalizes carries across all 64 limbs so arbitrary schoolbook products (`< 2^512`) reduce cleanly.
fn mod_l(x : FixedArray[Int64]) -> Bytes {
  // Normalize upward carries first so every limb x[0..63] is in [0, 255].
  let mut up_carry = 0L
  for i = 0; i < 64; i = i + 1 {
    let v = x[i] + up_carry
    x[i] = v & 255L
    up_carry = v >> 8
  }
  // Reduce high bytes 63 down to 32 using 2^256 == -16 * (L - 2^252) mod L.
  for i = 63; i >= 32; i = i - 1 {
    let mut carry = 0L
    let xi = x[i]
    for j = i - 32; j < i - 12; j = j + 1 {
      x[j] = x[j] + carry - 16L * xi * ed25519_l_bytes[j - (i - 32)].to_int64()
      carry = (x[j] + 128L) >> 8
      x[j] = x[j] - (carry << 8)
    }
    x[i - 12] = x[i - 12] + carry
    x[i] = 0L
  }
  // Propagate signed carries across bytes 0..31 so x[0..30] are in [0, 255] before estimating q.
  let mut norm_carry = 0L
  for j = 0; j < 31; j = j + 1 {
    let v = x[j] + norm_carry
    x[j] = v & 255L
    norm_carry = v >> 8
  }
  x[31] = x[31] + norm_carry

  let q = x[31] >> 4
  let mut carry = 0L
  for j = 0; j < 32; j = j + 1 {
    x[j] = x[j] + carry - q * ed25519_l_bytes[j].to_int64()
    carry = x[j] >> 8
    x[j] = x[j] & 255L
  }
  for j = 0; j < 32; j = j + 1 {
    x[j] = x[j] - carry * ed25519_l_bytes[j].to_int64()
  }
  let raw = FixedArray::make(32, 0)
  for i = 0; i < 32; i = i + 1 {
    if i < 31 {
      x[i + 1] = x[i + 1] + (x[i] >> 8)
    }
    raw[i] = (x[i] & 255L).to_int()
  }
  // Constant-time final conditional subtraction of L so result is strictly in [0, L - 1].
  let sub = FixedArray::make(32, 0)
  let mut borrow = 0
  for i = 0; i < 32; i = i + 1 {
    let diff = raw[i] - ed25519_l_bytes[i] - borrow
    sub[i] = diff & 255
    borrow = (diff >> 8) & 1
  }
  let mask = borrow - 1
  let out = FixedArray::make(32, b'\x00')
  for i = 0; i < 32; i = i + 1 {
    out[i] = ((raw[i] & mask.lnot()) | (sub[i] & mask)).to_byte()
  }
  Bytes::from_array(out)
}

///|
pub fn scalar_reduce64(h : Bytes) -> Bytes {
  let x = FixedArray::make(64, 0L)
  for i = 0; i < 64; i = i + 1 {
    x[i] = h[i].to_int64()
  }
  mod_l(x)
}

///|
pub fn scalar_from_int(n : Int32) -> Bytes {
  let x = FixedArray::make(64, 0L)
  let mut v = n.to_int64()
  if v < 0L {
    // Convert small negative integers mod L via L + v.
    for i = 0; i < 32; i = i + 1 {
      x[i] = ed25519_l_bytes[i].to_int64()
    }
    x[0] = x[0] + v
    let mut borrow = 0L
    for i = 0; i < 32; i = i + 1 {
      let d = x[i] + borrow
      x[i] = d & 255L
      borrow = d >> 8
    }
    return mod_l(x)
  }
  let mut i = 0
  while v > 0L && i < 8 {
    x[i] = v & 255L
    v = v >> 8
    i = i + 1
  }
  mod_l(x)
}

///|
pub fn scalar_add(a : Bytes, b : Bytes) -> Bytes {
  let x = FixedArray::make(64, 0L)
  for i = 0; i < 32; i = i + 1 {
    x[i] = a[i].to_int64() + b[i].to_int64()
  }
  mod_l(x)
}

///|
pub fn scalar_sub(a : Bytes, b : Bytes) -> Bytes {
  // Compute (a + L - b) >= 0 so mod_l receives non-negative limbs.
  let x = FixedArray::make(64, 0L)
  let mut borrow = 0L
  for i = 0; i < 32; i = i + 1 {
    let v = a[i].to_int64() +
      ed25519_l_bytes[i].to_int64() -
      b[i].to_int64() +
      borrow
    x[i] = v & 255L
    borrow = v >> 8
  }
  if borrow > 0L {
    x[32] = borrow
  }
  mod_l(x)
}

///|
pub fn scalar_mul(a : Bytes, b : Bytes) -> Bytes {
  let acc = FixedArray::make(64, 0L)
  for i = 0; i < 32; i = i + 1 {
    let ai = a[i].to_int64()
    for j = 0; j < 32; j = j + 1 {
      acc[i + j] = acc[i + j] + ai * b[j].to_int64()
    }
  }
  mod_l(acc)
}

///|
/// Computes `a^(-1) mod L` using Fermat's little theorem `a^(L - 2) mod L`.
pub fn scalar_inv(a : Bytes) -> Bytes raise SessionError {
  if !scalar_is_canonical(a) || scalar_is_zero(a) {
    raise InvalidConfig("cannot invert zero or non-canonical scalar mod L")
  }
  let mut res = scalar_from_int(1)
  for bit_idx = 252; bit_idx >= 0; bit_idx = bit_idx - 1 {
    res = scalar_mul(res, res)
    let bit = (ed25519_l_minus_2_bytes[bit_idx / 8] >> (bit_idx & 7)) & 1
    if bit == 1 {
      res = scalar_mul(res, a)
    }
  }
  res
}

///|
/// Computes the Lagrange interpolation coefficient at `x_eval` for `target_idx` over `indices`.
/// When `x_eval == 0`, computes standard FROST threshold coefficient `prod_{j != i} (j / (j - i)) mod L`.
pub fn lagrange_coefficient_at(
  x_eval : Int32,
  target_idx : Int32,
  indices : Array[Int32],
) -> Bytes raise SessionError {
  if indices.is_empty() {
    raise InvalidConfig("Lagrange index set must be non-empty")
  }
  let x_s = scalar_from_int(x_eval)
  let t_s = scalar_from_int(target_idx)
  let mut num = scalar_from_int(1)
  let mut den = scalar_from_int(1)
  let mut found = false
  for j in indices {
    if j <= 0 {
      raise InvalidConfig("participant index must be positive")
    }
    if j == target_idx {
      if found {
        raise InvalidConfig("duplicate participant index in Lagrange set")
      }
      found = true
    } else {
      let j_s = scalar_from_int(j)
      num = scalar_mul(num, scalar_sub(x_s, j_s))
      den = scalar_mul(den, scalar_sub(t_s, j_s))
    }
  }
  if !found {
    raise InvalidConfig("target participant index missing from Lagrange set")
  }
  scalar_mul(num, scalar_inv(den))
}

///|
/// Standard FROST Lagrange coefficient at 0: `lambda_i = prod_{j in S, j != i} (j / (j - i)) mod L`.
pub fn lagrange_coefficient(
  target_idx : Int32,
  active_indices : Array[Int32],
) -> Bytes raise SessionError {
  lagrange_coefficient_at(0, target_idx, active_indices)
}

///|
fn clamp_scalar(h : Bytes) -> Bytes {
  let out = FixedArray::make(32, b'\x00')
  for i = 0; i < 32; i = i + 1 {
    out[i] = h[i]
  }
  out[0] = (out[0].to_int() & 248).to_byte()
  out[31] = ((out[31].to_int() & 127) | 64).to_byte()
  Bytes::from_array(out)
}

///|
/// Validates that `public_key` is a strictly canonical, non-small-order 32-byte Ed25519 point.
pub fn ed25519_validate_point(public_key : Bytes) -> Unit raise SessionError {
  let pt = point_decode_strict(public_key)
  if point_is_small_order(pt) {
    raise AuthenticationFailed("small-order Ed25519 point rejected")
  }
}

///|
/// Validates that `point_bytes` is a strictly canonical 32-byte Ed25519 point belonging
/// to the non-identity prime-order subgroup `E[L] \ {O}` (RFC 9591 Section 6.1).
/// Rejects identity, all 8 small-order torsion points, and all mixed-order points `[k]B + T`.
pub fn frost_validate_prime_order_point(
  point_bytes : Bytes,
) -> Unit raise SessionError {
  let pt = point_decode_strict(point_bytes)
  if !point_is_prime_order_non_identity(pt) {
    raise InvalidShareSignature(
      "Ed25519 point not in non-identity prime-order subgroup",
    )
  }
}

///|
/// Computes `[scalar]B` as a 32-byte canonical Ed25519 compressed point.
pub fn point_base_mult_bytes(scalar : Bytes) -> Bytes raise SessionError {
  if !scalar_is_canonical(scalar) || scalar_is_zero(scalar) {
    raise InvalidConfig("scalar must be canonical and non-zero")
  }
  point_encode(point_scalar_mult(point_base(), scalar))
}

///|
/// Derives the 32-byte Ed25519 public key from a 32-byte RFC 8032 private seed.
pub fn ed25519_public_key_from_seed(seed : Bytes) -> Bytes raise SessionError {
  if seed.length() != 32 {
    raise InvalidConfig("Ed25519 seed must be 32 bytes")
  }
  let h = sha512(seed)
  let a = clamp_scalar(h)
  point_encode(point_scalar_mult(point_base(), a))
}

///|
/// Deterministic RFC 8032 PureEdDSA signing over raw `message` using a 32-byte seed.
pub fn ed25519_sign(seed : Bytes, message : Bytes) -> Bytes raise SessionError {
  if seed.length() != 32 {
    raise InvalidConfig("Ed25519 seed must be 32 bytes")
  }
  let h = sha512(seed)
  let a = clamp_scalar(h)
  let prefix = slice_bytes(h, 32, 32)
  let pk = point_encode(point_scalar_mult(point_base(), a))

  let r_digest = sha512(concat_bytes([prefix, message]))
  let r = scalar_reduce64(r_digest)
  let cap_r = point_encode(point_scalar_mult(point_base(), r))

  let k_digest = sha512(concat_bytes([cap_r, pk, message]))
  let k = scalar_reduce64(k_digest)

  let s = scalar_add(r, scalar_mul(k, a))
  concat_bytes([cap_r, s])
}

///|
/// Strict RFC 8032 PureEdDSA verification over raw `message`.
/// Rejects wrong lengths, non-canonical A/R, small-order A/R, non-canonical S >= L,
/// and verifies exact cofactorless equation `[S]B == R + [c]A`.
pub fn ed25519_verify_strict(
  public_key : Bytes,
  message : Bytes,
  signature : Bytes,
) -> Unit raise SessionError {
  if public_key.length() != 32 {
    raise AuthenticationFailed("Ed25519 public key must be 32 bytes")
  }
  if signature.length() != 64 {
    raise AuthenticationFailed("Ed25519 signature must be 64 bytes")
  }
  let cap_r_bytes = slice_bytes(signature, 0, 32)
  let s_bytes = slice_bytes(signature, 32, 32)
  if !scalar_is_canonical(s_bytes) {
    raise AuthenticationFailed("non-canonical Ed25519 signature scalar S >= L")
  }
  let pt_a = point_decode_strict(public_key)
  if point_is_small_order(pt_a) {
    raise AuthenticationFailed("small-order Ed25519 public key rejected")
  }
  let pt_r = point_decode_strict(cap_r_bytes)
  if point_is_small_order(pt_r) {
    raise AuthenticationFailed("small-order Ed25519 signature point R rejected")
  }
  let k_digest = sha512(concat_bytes([cap_r_bytes, public_key, message]))
  let k = scalar_reduce64(k_digest)
  let lhs = point_scalar_mult(point_base(), s_bytes)
  let rhs = point_add(pt_r, point_scalar_mult(pt_a, k))
  if !point_eq(lhs, rhs) {
    raise AuthenticationFailed("Ed25519 signature verification failed")
  }
}

///|
/// RFC 9591 Section 6.1 ciphersuite context string for FROST(Ed25519, SHA-512).
pub const FROST_ED25519_CONTEXT : String = "FROST-ED25519-SHA512-v1"

///|
fn frost_ctx_tag(tag : String) -> Bytes {
  Bytes::from_array(utf8_bytes(FROST_ED25519_CONTEXT + tag))
}

///|
/// RFC 9591 Section 6.1 H1(m) = SHA-512(contextString || "rho" || m) mod L.
pub fn frost_h1(input : Bytes) -> Bytes {
  scalar_reduce64(sha512(concat_bytes([frost_ctx_tag("rho"), input])))
}

///|
/// RFC 9591 Section 6.1 H2(m) = SHA-512(m) mod L (standard RFC 8032 Ed25519 challenge).
pub fn frost_h2(input : Bytes) -> Bytes {
  scalar_reduce64(sha512(input))
}

///|
/// RFC 9591 Section 6.1 H3(m) = SHA-512(contextString || "nonce" || m) mod L.
pub fn frost_h3(input : Bytes) -> Bytes {
  scalar_reduce64(sha512(concat_bytes([frost_ctx_tag("nonce"), input])))
}

///|
/// RFC 9591 Section 6.1 H4(m) = SHA-512(contextString || "msg" || m) (64 bytes).
pub fn frost_h4(msg : Bytes) -> Bytes {
  sha512(concat_bytes([frost_ctx_tag("msg"), msg]))
}

///|
/// RFC 9591 Section 6.1 H5(m) = SHA-512(contextString || "com" || m) (64 bytes).
pub fn frost_h5(encoded_commitments : Bytes) -> Bytes {
  sha512(concat_bytes([frost_ctx_tag("com"), encoded_commitments]))
}

///|
/// RFC 9591 Section 4.1 `nonce_generate(secret)`:
/// Computes `H3(random_bytes_32 || secret_share)` where `random_bytes_32` is 32 bytes
/// of fresh randomness and `secret_share` is the 32-byte canonical LE scalar `x_i`.
pub fn frost_nonce_generate(
  secret_share : Bytes,
  random_bytes_32 : Bytes,
) -> Bytes raise SessionError {
  if random_bytes_32.length() != 32 {
    raise InvalidConfig("RFC 9591 nonce_generate requires 32 random bytes")
  }
  if !scalar_is_canonical(secret_share) || scalar_is_zero(secret_share) {
    raise InvalidConfig("secret share x_i must be canonical and non-zero")
  }
  frost_h3(concat_bytes([random_bytes_32, secret_share]))
}

///|
/// RFC 9591 Section 4.3 `encode_group_commitment_list`:
/// Sorts active commitments by ascending `participant_index`, validates every `(D_j, E_j)`
/// point pair strictly in the non-identity prime-order subgroup `E[L] \ {O}`, and encodes
/// `serialize_scalar(index_j) || D_j || E_j`.
pub fn frost_encode_commitment_list(
  commitments : Array[ParticipantCommitment],
) -> Bytes raise SessionError {
  if commitments.is_empty() {
    raise InvalidConfig("cannot encode empty FROST commitment list")
  }
  let sorted = commitments.copy()
  sorted.sort_by(fn(a, b) {
    if a.participant_index < b.participant_index {
      -1
    } else if a.participant_index > b.participant_index {
      1
    } else {
      0
    }
  })
  let parts : Array[Bytes] = []
  for i = 0; i < sorted.length(); i = i + 1 {
    let pc = sorted[i]
    if pc.participant_index <= 0 {
      raise InvalidConfig("FROST participant_index must be positive")
    }
    if i > 0 && pc.participant_index == sorted[i - 1].participant_index {
      raise InvalidConfig(
        "duplicate participant_index in FROST commitment list",
      )
    }
    frost_validate_prime_order_point(pc.hiding_point)
    frost_validate_prime_order_point(pc.binding_point)
    parts.push(scalar_from_int(pc.participant_index))
    parts.push(pc.hiding_point)
    parts.push(pc.binding_point)
  }
  concat_bytes(parts)
}

///|
/// RFC 9591 Section 4.4 `compute_binding_factors`:
/// Computes per-signer binding factor
/// `rho_i = H1(group_public_key || H4(msg) || H5(encode_group_commitment_list(B)) || serialize_scalar(i))`.
pub fn frost_binding_factor(
  participant_index : Int32,
  group_public_key : Bytes,
  message : Bytes,
  active_commitments : Array[ParticipantCommitment],
) -> Bytes raise SessionError {
  if participant_index <= 0 {
    raise InvalidConfig("participant_index must be positive")
  }
  frost_validate_prime_order_point(group_public_key)
  let mut found = false
  for pc in active_commitments {
    if pc.participant_index == participant_index {
      found = true
    }
  }
  if !found {
    raise UnknownParticipant(
      "participant_index missing from active FROST commitment list",
    )
  }
  let msg_hash = frost_h4(message)
  let encoded_list = frost_encode_commitment_list(active_commitments)
  let encoded_list_hash = frost_h5(encoded_list)
  let rho_input = concat_bytes([
    group_public_key,
    msg_hash,
    encoded_list_hash,
    scalar_from_int(participant_index),
  ])
  frost_h1(rho_input)
}

///|
/// RFC 9591 Section 4.5 effective signer commitment `R_i = D_i + [rho_i]E_i`.
/// Enforces prime-order subgroup membership on `D_i`, `E_i`, and `R_i`.
pub fn frost_effective_commitment(
  hiding_point : Bytes,
  binding_point : Bytes,
  binding_factor : Bytes,
) -> Bytes raise SessionError {
  if !scalar_is_canonical(binding_factor) {
    raise InvalidShareSignature("non-canonical binding factor rho_i >= L")
  }
  let pt_d = point_decode_strict(hiding_point)
  if !point_is_prime_order_non_identity(pt_d) {
    raise InvalidShareSignature(
      "hiding commitment point D_i not in prime-order subgroup",
    )
  }
  let pt_e = point_decode_strict(binding_point)
  if !point_is_prime_order_non_identity(pt_e) {
    raise InvalidShareSignature(
      "binding commitment point E_i not in prime-order subgroup",
    )
  }
  let pt_r_i = point_add(pt_d, point_scalar_mult(pt_e, binding_factor))
  if !point_is_prime_order_non_identity(pt_r_i) {
    raise InvalidShareSignature(
      "effective commitment point R_i not in prime-order subgroup",
    )
  }
  point_encode(pt_r_i)
}

///|
/// RFC 9591 Section 4.5 `compute_group_commitment`:
/// Computes `R = sum_{j in S} (D_j + [rho_j]E_j)` enforcing prime-order subgroup
/// membership on every `D_j`, `E_j`, `R_j`, and `R` (RFC 9591 Section 6.1).
pub fn frost_group_commitment(
  group_public_key : Bytes,
  message : Bytes,
  active_commitments : Array[ParticipantCommitment],
) -> Bytes raise SessionError {
  if active_commitments.is_empty() {
    raise InvalidConfig("cannot compute group commitment from empty list")
  }
  frost_validate_prime_order_point(group_public_key)
  let msg_hash = frost_h4(message)
  let encoded_list = frost_encode_commitment_list(active_commitments)
  let encoded_list_hash = frost_h5(encoded_list)
  let mut acc = point_identity()
  for pc in active_commitments {
    let rho_j = frost_h1(
      concat_bytes([
        group_public_key,
        msg_hash,
        encoded_list_hash,
        scalar_from_int(pc.participant_index),
      ]),
    )
    let pt_d = point_decode_strict(pc.hiding_point)
    let pt_e = point_decode_strict(pc.binding_point)
    let pt_r_j = point_add(pt_d, point_scalar_mult(pt_e, rho_j))
    if point_eq(pt_r_j, point_identity()) {
      raise InvalidShareSignature("effective commitment R_j is identity point")
    }
    acc = point_add(acc, pt_r_j)
  }
  if !point_is_prime_order_non_identity(acc) {
    raise InvalidShareSignature(
      "group commitment point R not in prime-order subgroup",
    )
  }
  point_encode(acc)
}

///|
/// Standard RFC 9591 Section 6.1 / RFC 8032 Ed25519 challenge scalar
/// `c = H2(R || Y || msg) = SHA-512(R || Y || msg) mod L`.
pub fn frost_challenge(
  group_r_bytes : Bytes,
  group_public_key : Bytes,
  message : Bytes,
) -> Bytes raise SessionError {
  frost_validate_prime_order_point(group_r_bytes)
  frost_validate_prime_order_point(group_public_key)
  frost_h2(concat_bytes([group_r_bytes, group_public_key, message]))
}

///|
/// RFC 9591 Section 5.2 signer signature share:
/// `s_i = (d_i + e_i * rho_i + c * lambda_i * x_i) mod L`.
pub fn frost_compute_share(
  hiding_nonce : Bytes,
  binding_nonce : Bytes,
  binding_factor : Bytes,
  secret_share : Bytes,
  challenge : Bytes,
  lambda_i : Bytes,
) -> Bytes raise SessionError {
  if !scalar_is_canonical(hiding_nonce) || scalar_is_zero(hiding_nonce) {
    raise InvalidConfig("hiding nonce d_i must be canonical and non-zero")
  }
  if !scalar_is_canonical(binding_nonce) || scalar_is_zero(binding_nonce) {
    raise InvalidConfig("binding nonce e_i must be canonical and non-zero")
  }
  if !scalar_is_canonical(binding_factor) {
    raise InvalidConfig("binding factor rho_i must be canonical")
  }
  if !scalar_is_canonical(secret_share) || scalar_is_zero(secret_share) {
    raise InvalidConfig("secret share x_i must be canonical and non-zero")
  }
  let eff_nonce = scalar_add(
    hiding_nonce,
    scalar_mul(binding_nonce, binding_factor),
  )
  let cl = scalar_mul(challenge, lambda_i)
  scalar_add(eff_nonce, scalar_mul(cl, secret_share))
}

///|
/// RFC 9591 Section 5.3 individual FROST signature share verification:
/// `[s_i]B == D_i + [rho_i]E_i + [(c * lambda_i) mod L]Y_i`.
/// Enforces prime-order subgroup membership on `D_i`, `E_i`, `R_i`, and `Y_i`.
pub fn frost_verify_share(
  share_scalar : Bytes,
  hiding_point : Bytes,
  binding_point : Bytes,
  binding_factor : Bytes,
  verifying_share : Bytes,
  challenge : Bytes,
  lambda_i : Bytes,
) -> Unit raise SessionError {
  if !scalar_is_canonical(share_scalar) {
    raise InvalidShareSignature("non-canonical share scalar s_i >= L")
  }
  if !scalar_is_canonical(binding_factor) {
    raise InvalidShareSignature("non-canonical binding factor rho_i >= L")
  }
  let pt_d_i = point_decode_strict(hiding_point)
  if !point_is_prime_order_non_identity(pt_d_i) {
    raise InvalidShareSignature("hiding point D_i not in prime-order subgroup")
  }
  let pt_e_i = point_decode_strict(binding_point)
  if !point_is_prime_order_non_identity(pt_e_i) {
    raise InvalidShareSignature("binding point E_i not in prime-order subgroup")
  }
  let pt_r_i = point_add(pt_d_i, point_scalar_mult(pt_e_i, binding_factor))
  if point_eq(pt_r_i, point_identity()) {
    raise InvalidShareSignature("effective commitment R_i is identity point")
  }
  let pt_y_i = point_decode_strict(verifying_share)
  if !point_is_prime_order_non_identity(pt_y_i) {
    raise InvalidShareSignature(
      "verifying share Y_i not in prime-order subgroup",
    )
  }
  let cl = scalar_mul(challenge, lambda_i)
  let lhs = point_scalar_mult(point_base(), share_scalar)
  let rhs = point_add(pt_r_i, point_scalar_mult(pt_y_i, cl))
  if !point_eq(lhs, rhs) {
    raise InvalidShareSignature(
      "FROST share failed algebraic equation [s_i]B == D_i + [rho_i]E_i + [c * lambda_i]Y_i",
    )
  }
}

///|
/// Aggregates verified share scalars `S = sum_i s_i mod L` into a 64-byte standard Ed25519
/// signature `(R, S)` and verifies `[S]B == R + [c]Y` via strict RFC 8032 verification.
pub fn frost_aggregate_and_verify(
  group_r_bytes : Bytes,
  group_public_key : Bytes,
  message : Bytes,
  share_scalars : Array[Bytes],
) -> (Bytes, Bytes) raise SessionError {
  if share_scalars.is_empty() {
    raise InvalidShareSignature("cannot aggregate empty share list")
  }
  frost_validate_prime_order_point(group_r_bytes)
  frost_validate_prime_order_point(group_public_key)
  let mut s_agg = scalar_from_int(0)
  for s_i in share_scalars {
    if !scalar_is_canonical(s_i) {
      raise InvalidShareSignature("non-canonical share scalar s_i")
    }
    s_agg = scalar_add(s_agg, s_i)
  }
  let sig_bytes = concat_bytes([group_r_bytes, s_agg])
  ed25519_verify_strict(group_public_key, message, sig_bytes)
  (s_agg, sig_bytes)
}

///|
/// Verifies that `group_public_key` and all `n` participant `verifying_share` points lie
/// in the prime-order subgroup `E[L] \ {O}` on a single consistent degree `<= threshold - 1`
/// polynomial with constant term `Y`.
pub fn verify_threshold_group_keys(
  threshold : Int32,
  group_public_key : Bytes,
  participants : Array[ParticipantPublicKey],
) -> Unit raise SessionError {
  if threshold <= 0 || participants.length() < threshold {
    raise InvalidConfig("group key participant count below threshold")
  }
  let pt_group = point_decode_strict(group_public_key)
  if !point_is_prime_order_non_identity(pt_group) {
    raise InvalidConfig(
      "group_public_key is not in non-identity prime-order subgroup",
    )
  }
  let basis_indices : Array[Int32] = []
  let basis_points : Array[EdPoint] = []
  for i = 0; i < participants.length(); i = i + 1 {
    let p = participants[i]
    if p.participant_index <= 0 {
      raise InvalidConfig("participant_index must be positive")
    }
    let _ = ed25519_validate_point(p.identity_public_key)
    let pt_y = point_decode_strict(p.verifying_share)
    if !point_is_prime_order_non_identity(pt_y) {
      raise InvalidConfig(
        "participant verifying_share is not in non-identity prime-order subgroup",
      )
    }
    // Check uniqueness of participant_index.
    for j = 0; j < i; j = j + 1 {
      if participants[j].participant_index == p.participant_index {
        raise InvalidConfig("duplicate participant_index in group keys")
      }
    }
    if i < threshold {
      basis_indices.push(p.participant_index)
      basis_points.push(pt_y)
    }
  }
  // Check Y == sum_{i < t} [lambda_i(0)] Y_i.
  let mut recon_y = point_identity()
  for i = 0; i < threshold; i = i + 1 {
    let lam = lagrange_coefficient_at(0, basis_indices[i], basis_indices)
    recon_y = point_add(recon_y, point_scalar_mult(basis_points[i], lam))
  }
  if !point_eq(recon_y, pt_group) {
    raise InvalidConfig(
      "group_public_key does not match Lagrange interpolation of participant verifying shares",
    )
  }
  // Check every additional participant k >= t lies on the exact same degree <= t-1 polynomial.
  for k = threshold; k < participants.length(); k = k + 1 {
    let target_x = participants[k].participant_index
    let pt_yk = point_decode_strict(participants[k].verifying_share)
    let mut expected_yk = point_identity()
    for i = 0; i < threshold; i = i + 1 {
      let lam = lagrange_coefficient_at(
        target_x,
        basis_indices[i],
        basis_indices,
      )
      expected_yk = point_add(
        expected_yk,
        point_scalar_mult(basis_points[i], lam),
      )
    }
    if !point_eq(expected_yk, pt_yk) {
      raise InvalidConfig(
        "participant verifying_share inconsistent with degree-(t-1) polynomial",
      )
    }
  }
}

///|
fn derive_nonzero_scalar(domain : String, seed : Bytes, index : Int32) -> Bytes {
  let mut ctr = 0
  while true {
    let buf : Array[Byte] = []
    push_str(buf, domain)
    for i = 0; i < seed.length(); i = i + 1 {
      buf.push(seed[i])
    }
    push_u32_be(buf, index)
    push_u32_be(buf, ctr)
    let sc = scalar_reduce64(sha512(Bytes::from_array(buf)))
    if !scalar_is_zero(sc) {
      return sc
    }
    ctr = ctr + 1
  }
  scalar_from_int(1)
}

///|
fn derive_seed32(domain : String, seed : Bytes, label : String) -> Bytes {
  let buf : Array[Byte] = []
  push_str(buf, domain)
  for i = 0; i < seed.length(); i = i + 1 {
    buf.push(seed[i])
  }
  push_str(buf, label)
  sha256_bytes(buf).to_bytes()
}

///|
/// Result of trusted t-of-n Shamir/FROST key generation (`deal_threshold_keys`).
pub struct DealtThresholdKeys {
  priv group_keys : GroupKeyConfig
  priv coordinator_credentials : CoordinatorCredentials
  priv participant_credentials : Map[String, ParticipantCredentials]
  priv participant_policies : Map[String, @ct.KeyPolicy]
}

///|
pub fn DealtThresholdKeys::group_keys(
  self : DealtThresholdKeys,
) -> GroupKeyConfig {
  self.group_keys
}

///|
pub fn DealtThresholdKeys::coordinator_credentials(
  self : DealtThresholdKeys,
) -> CoordinatorCredentials {
  self.coordinator_credentials
}

///|
pub fn DealtThresholdKeys::credentials_for(
  self : DealtThresholdKeys,
  signer_id : String,
) -> ParticipantCredentials raise SessionError {
  match self.participant_credentials.get(signer_id) {
    Some(c) => c
    None => raise UnknownParticipant("no dealt credentials for: " + signer_id)
  }
}

///|
pub fn DealtThresholdKeys::policy_for(
  self : DealtThresholdKeys,
  signer_id : String,
) -> @ct.KeyPolicy raise SessionError {
  match self.participant_policies.get(signer_id) {
    Some(p) => p
    None => raise UnknownParticipant("no dealt key policy for: " + signer_id)
  }
}

///|
/// Deterministically deals a real t-of-n FROST/Shamir Ed25519 key set over Curve25519 order L,
/// along with distinct Ed25519 transport identity keys for the coordinator and every participant.
pub fn deal_threshold_keys(
  dealer_seed : Bytes,
  threshold : Int32,
  coordinator_id : String,
  roster : Array[String],
  key_epoch : Int64,
) -> DealtThresholdKeys raise SessionError {
  if dealer_seed.length() != 32 {
    raise InvalidConfig("dealer_seed must be 32 bytes")
  }
  if coordinator_id.length() == 0 {
    raise InvalidConfig("coordinator_id must be non-empty")
  }
  let canonical_roster = canonicalize_roster(roster)
  if threshold <= 0 || canonical_roster.length() < threshold {
    raise InvalidConfig("invalid threshold for roster size")
  }
  if roster_contains(canonical_roster, coordinator_id) {
    raise InvalidConfig("coordinator_id must not appear in signer roster")
  }

  // Generate polynomial coefficients a_0 .. a_{t-1} in Z_L*.
  let coeffs : Array[Bytes] = []
  for deg = 0; deg < threshold; deg = deg + 1 {
    coeffs.push(derive_nonzero_scalar("selune.frost.poly.v1", dealer_seed, deg))
  }
  let group_public_key = point_base_mult_bytes(coeffs[0])

  // Coordinator transport identity keypair.
  let coord_seed = derive_seed32(
    "selune.frost.coord-id.v1", dealer_seed, coordinator_id,
  )
  let coord_creds = CoordinatorCredentials::from_seed(
    coordinator_id, coord_seed,
  )

  let pub_participants : Array[ParticipantPublicKey] = []
  let participant_credentials : Map[String, ParticipantCredentials] = Map([])
  let participant_policies : Map[String, @ct.KeyPolicy] = Map([])

  for i = 0; i < canonical_roster.length(); i = i + 1 {
    let sid = canonical_roster[i]
    let pidx = i + 1
    let x_eval = scalar_from_int(pidx)
    // Evaluate f(pidx) = sum_{d=0}^{t-1} a_d * pidx^d mod L using Horner's rule.
    let mut share_scalar = coeffs[threshold - 1]
    for deg = threshold - 2; deg >= 0; deg = deg - 1 {
      share_scalar = scalar_add(scalar_mul(share_scalar, x_eval), coeffs[deg])
    }
    if scalar_is_zero(share_scalar) {
      raise InvalidConfig("degenerate zero secret share; choose another seed")
    }
    let verifying_share = point_base_mult_bytes(share_scalar)

    let id_seed = derive_seed32("selune.frost.signer-id.v1", dealer_seed, sid)
    let nonce_seed = derive_seed32(
      "selune.frost.nonce-seed.v1", dealer_seed, sid,
    )
    let id_pub = ed25519_public_key_from_seed(id_seed)
    let key_id = "frost-key:" + sid

    pub_participants.push({
      signer_id: sid,
      participant_index: pidx,
      identity_public_key: id_pub,
      verifying_share,
    })

    let creds = ParticipantCredentials::new(
      sid, pidx, key_id, key_epoch, id_seed, nonce_seed, share_scalar,
    )
    participant_credentials.set(sid, creds)
    participant_policies.set(sid, {
      key_id,
      suite: @ct.CryptoSuite::FrostEd25519,
      key_epoch,
      exportable: false,
      revoked: false,
      allowed_ops: [
        @ct.KeyOperation::ThresholdCommit,
        @ct.KeyOperation::ThresholdSign,
      ],
    })
  }

  let group_keys = GroupKeyConfig::new(
    threshold,
    group_public_key,
    coord_creds.public_key(),
    pub_participants,
  )
  {
    group_keys,
    coordinator_credentials: coord_creds,
    participant_credentials,
    participant_policies,
  }
}
