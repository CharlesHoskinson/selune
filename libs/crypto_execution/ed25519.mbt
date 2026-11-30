///|
/// Pure portable MoonBit FIPS 180-4 SHA-512 and RFC 8032 PureEdDSA (Ed25519)
/// signature generation and strict verification (`SCR-008`, `SCR-026`, `RB-24`).
/// Zero FFI or ambient I/O so `native`, `wasm`, `wasm-gc`, and `js` agree bit-for-bit.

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
/// FIPS 180-4 SHA-512 returning exact 64-byte digest.
pub fn sha512_bytes(data : Bytes) -> Bytes {
  let msg_len = data.length()
  let bit_len_lo : UInt64 = msg_len.to_uint64() * 8UL
  let bit_len_hi : UInt64 = msg_len.to_uint64() >> 61
  let rem = (msg_len + 1 + 16) % 128
  let pad_zeros = if rem == 0 { 0 } else { 128 - rem }
  let total = msg_len + 1 + pad_zeros + 16
  let padded : FixedArray[Byte] = FixedArray::make(total, b'\x00')
  for i = 0; i < msg_len; i = i + 1 {
    padded[i] = data[i]
  }
  padded[msg_len] = b'\x80'
  for i = 0; i < 8; i = i + 1 {
    let shift = (7 - i) * 8
    padded[total - 16 + i] = ((bit_len_hi >> shift) & 0xffUL).to_byte()
    padded[total - 8 + i] = ((bit_len_lo >> shift) & 0xffUL).to_byte()
  }

  let mut h0 : UInt64 = 0x6a09e667f3bcc908UL
  let mut h1 : UInt64 = 0xbb67ae8584caa73bUL
  let mut h2 : UInt64 = 0x3c6ef372fe94f82bUL
  let mut h3 : UInt64 = 0xa54ff53a5f1d36f1UL
  let mut h4 : UInt64 = 0x510e527fade682d1UL
  let mut h5 : UInt64 = 0x9b05688c2b3e6c1fUL
  let mut h6 : UInt64 = 0x1f83d9abfb41bd6bUL
  let mut h7 : UInt64 = 0x5be0cd19137e2179UL

  let w : FixedArray[UInt64] = FixedArray::make(80, 0UL)
  let mut off = 0
  while off < total {
    for i = 0; i < 16; i = i + 1 {
      let j = off + i * 8
      w[i] = (padded[j].to_uint64() << 56) |
        (padded[j + 1].to_uint64() << 48) |
        (padded[j + 2].to_uint64() << 40) |
        (padded[j + 3].to_uint64() << 32) |
        (padded[j + 4].to_uint64() << 24) |
        (padded[j + 5].to_uint64() << 16) |
        (padded[j + 6].to_uint64() << 8) |
        padded[j + 7].to_uint64()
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
    off = off + 128
  }

  let hs : FixedArray[UInt64] = [h0, h1, h2, h3, h4, h5, h6, h7]
  let out : FixedArray[Byte] = FixedArray::make(64, b'\x00')
  for i = 0; i < 8; i = i + 1 {
    let v = hs[i]
    for k = 0; k < 8; k = k + 1 {
      let shift = (7 - k) * 8
      out[i * 8 + k] = ((v >> shift) & 0xffUL).to_byte()
    }
  }
  Bytes::from_array(out)
}

///|
/// Constant-time byte slice equality.
pub fn ct_bytes_eq(a : Bytes, b : Bytes) -> Bool {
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
fn ed_concat_bytes(parts : Array[Bytes]) -> Bytes {
  let mut total = 0
  for p in parts {
    total = total + p.length()
  }
  let out : FixedArray[Byte] = FixedArray::make(total, b'\x00')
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
fn ed_slice_bytes(data : Bytes, start : Int, len : Int) -> Bytes {
  let out : FixedArray[Byte] = FixedArray::make(len, b'\x00')
  for i = 0; i < len; i = i + 1 {
    out[i] = data[start + i]
  }
  Bytes::from_array(out)
}

///|
fn hex_nibble_char(v : Int) -> Char {
  if v < 10 {
    Int::unsafe_to_char(48 + v)
  } else {
    Int::unsafe_to_char(87 + v)
  }
}

///|
/// Encode bytes as lowercase hexadecimal string.
pub fn bytes_to_hex(data : Bytes) -> String {
  let sb = StringBuilder(capacity=data.length() * 2)
  for i = 0; i < data.length(); i = i + 1 {
    let b = data[i].to_int()
    sb.write_char(hex_nibble_char((b >> 4) & 0x0f))
    sb.write_char(hex_nibble_char(b & 0x0f))
  }
  sb.to_string()
}

///|
fn decode_hex_nibble_lower(code : Int) -> Int {
  if code >= 48 && code <= 57 {
    code - 48
  } else if code >= 97 && code <= 102 {
    code - 87
  } else {
    -1
  }
}

///|
/// Strict lowercase hexadecimal decoder rejecting uppercase or malformed input.
pub fn hex_to_bytes_strict(hex : String) -> Bytes? {
  let n = hex.length()
  if n % 2 != 0 {
    return None
  }
  let out : FixedArray[Byte] = FixedArray::make(n / 2, b'\x00')
  for i = 0; i < n / 2; i = i + 1 {
    let hi = decode_hex_nibble_lower(hex[i * 2].to_int())
    let lo = decode_hex_nibble_lower(hex[i * 2 + 1].to_int())
    if hi < 0 || lo < 0 {
      return None
    }
    out[i] = ((hi << 4) | lo).to_byte()
  }
  Some(Bytes::from_array(out))
}

///|
priv struct Gf {
  limbs : FixedArray[Int64]
}

///|
priv struct EdPoint {
  x : Gf
  y : Gf
  z : Gf
  t : Gf
}

///|
fn gf_zero() -> Gf {
  { limbs: FixedArray::make(16, 0L) }
}

///|
fn gf_one() -> Gf {
  let l = FixedArray::make(16, 0L)
  l[0] = 1L
  { limbs: l }
}

///|
fn gf_copy(a : Gf) -> Gf {
  let l = FixedArray::make(16, 0L)
  for i = 0; i < 16; i = i + 1 {
    l[i] = a.limbs[i]
  }
  { limbs: l }
}

///|
let gf_d : Gf = {
  limbs: [
    0x78a3L, 0x1359L, 0x4dcaL, 0x75ebL, 0xd8abL, 0x4141L, 0x0a4dL, 0x0070L,
    0xe898L, 0x7779L, 0x4079L, 0x8cc7L, 0xfe73L, 0x2b6fL, 0x6ceeL, 0x5203L,
  ],
}

///|
let gf_d2 : Gf = {
  limbs: [
    0xf159L, 0x26b2L, 0x9b94L, 0xebd6L, 0xb156L, 0x8283L, 0x149aL, 0x00e0L,
    0xd130L, 0xeef3L, 0x80f2L, 0x198eL, 0xfce7L, 0x56dfL, 0xd9dcL, 0x2406L,
  ],
}

///|
let gf_bx : Gf = {
  limbs: [
    0xd51aL, 0x8f25L, 0x2d60L, 0xc956L, 0xa7b2L, 0x9525L, 0xc760L, 0x692cL,
    0xdc5cL, 0xfdd6L, 0xe231L, 0xc0a4L, 0x53feL, 0xcd6eL, 0x36d3L, 0x2169L,
  ],
}

///|
let gf_by : Gf = {
  limbs: [
    0x6658L, 0x6666L, 0x6666L, 0x6666L, 0x6666L, 0x6666L, 0x6666L, 0x6666L,
    0x6666L, 0x6666L, 0x6666L, 0x6666L, 0x6666L, 0x6666L, 0x6666L, 0x6666L,
  ],
}

///|
let gf_sqrt_m1 : Gf = {
  limbs: [
    0xa0b0L, 0x4a0eL, 0x1b27L, 0xc4eeL, 0xe478L, 0xad2fL, 0x1806L, 0x2f43L,
    0xd7a7L, 0x3dfbL, 0x0099L, 0x2b4dL, 0xdf0bL, 0x4fc1L, 0x2480L, 0x2b83L,
  ],
}

///|
let ed25519_l_bytes : FixedArray[Int] = [
  0xed, 0xd3, 0xf5, 0x5c, 0x1a, 0x63, 0x12, 0x58, 0xd6, 0x9c, 0xf7, 0xa2, 0xde,
  0xf9, 0xde, 0x14, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
  0x00, 0x00, 0x00, 0x00, 0x00, 0x10,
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
  { limbs: o }
}

///|
fn gf_sub(a : Gf, b : Gf) -> Gf {
  let o = FixedArray::make(16, 0L)
  for i = 0; i < 16; i = i + 1 {
    o[i] = a.limbs[i] - b.limbs[i]
  }
  { limbs: o }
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
  let o : Gf = { limbs: FixedArray::make(16, 0L) }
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
  let out : FixedArray[Byte] = FixedArray::make(32, b'\x00')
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
  { limbs: l }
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
fn gf_parity(a : Gf) -> Int {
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
  { x: gf_zero(), y: gf_one(), z: gf_one(), t: gf_zero() }
}

///|
fn point_base() -> EdPoint {
  let x = gf_copy(gf_bx)
  let y = gf_copy(gf_by)
  { x, y, z: gf_one(), t: gf_mul(x, y) }
}

///|
fn point_cswap(p : EdPoint, q : EdPoint, b : Int64) -> Unit {
  gf_sel(p.x, q.x, b)
  gf_sel(p.y, q.y, b)
  gf_sel(p.z, q.z, b)
  gf_sel(p.t, q.t, b)
}

///|
fn point_add(p : EdPoint, q : EdPoint) -> EdPoint {
  let a = gf_mul(gf_sub(p.y, p.x), gf_sub(q.y, q.x))
  let b = gf_mul(gf_add(p.y, p.x), gf_add(q.y, q.x))
  let c = gf_mul(gf_mul(p.t, q.t), gf_d2)
  let d = gf_mul(gf_add(p.z, p.z), q.z)
  let e = gf_sub(b, a)
  let f = gf_sub(d, c)
  let g = gf_add(d, c)
  let h = gf_add(b, a)
  { x: gf_mul(e, f), y: gf_mul(g, h), z: gf_mul(f, g), t: gf_mul(e, h) }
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
  let out : FixedArray[Byte] = FixedArray::make(32, b'\x00')
  for i = 0; i < 32; i = i + 1 {
    out[i] = encoded[i]
  }
  out[31] = (out[31].to_int() ^ (gf_parity(tx) << 7)).to_byte()
  Bytes::from_array(out)
}

///|
fn point_decode_strict(b : Bytes) -> Result[EdPoint, String] {
  if b.length() != 32 {
    return Err("Ed25519 point must be 32 bytes")
  }
  if !y_is_canonical_field(b) {
    return Err("non-canonical Ed25519 y coordinate >= p")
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
      return Err("Ed25519 point not on curve")
    }
  }
  if gf_is_zero(x) {
    if sign_bit == 1 {
      return Err("non-canonical Ed25519 negative zero x")
    }
  } else if gf_parity(x) != sign_bit {
    x = gf_sub(gf_zero(), x)
  }
  Ok({ x, y, z: gf_one(), t: gf_mul(x, y) })
}

///|
fn point_is_small_order(p : EdPoint) -> Bool {
  let p2 = point_double(p)
  let p4 = point_double(p2)
  let p8 = point_double(p4)
  point_eq(p8, point_identity())
}

///|
fn scalar_is_canonical(s : Bytes) -> Bool {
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
fn mod_l(x : FixedArray[Int64]) -> Bytes {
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
  let raw : FixedArray[Int] = FixedArray::make(32, 0)
  for i = 0; i < 32; i = i + 1 {
    if i < 31 {
      x[i + 1] = x[i + 1] + (x[i] >> 8)
    }
    raw[i] = (x[i] & 255L).to_int()
  }
  let sub : FixedArray[Int] = FixedArray::make(32, 0)
  let mut borrow = 0
  for i = 0; i < 32; i = i + 1 {
    let diff = raw[i] - ed25519_l_bytes[i] - borrow
    sub[i] = diff & 255
    borrow = (diff >> 8) & 1
  }
  let mask = borrow - 1
  let out : FixedArray[Byte] = FixedArray::make(32, b'\x00')
  for i = 0; i < 32; i = i + 1 {
    out[i] = ((raw[i] & mask.lnot()) | (sub[i] & mask)).to_byte()
  }
  Bytes::from_array(out)
}

///|
fn scalar_reduce64(h : Bytes) -> Bytes {
  let x = FixedArray::make(64, 0L)
  for i = 0; i < 64; i = i + 1 {
    x[i] = h[i].to_int64()
  }
  mod_l(x)
}

///|
fn clamp_scalar(h : Bytes) -> Bytes {
  let out : FixedArray[Byte] = FixedArray::make(32, b'\x00')
  for i = 0; i < 32; i = i + 1 {
    out[i] = h[i]
  }
  out[0] = (out[0].to_int() & 248).to_byte()
  out[31] = ((out[31].to_int() & 127) | 64).to_byte()
  Bytes::from_array(out)
}

///|
/// Validates that `public_key` is a strictly canonical, non-small-order 32-byte Ed25519 public key.
pub fn ed25519_validate_public_key(public_key : Bytes) -> Result[Unit, String] {
  match point_decode_strict(public_key) {
    Err(e) => Err(e)
    Ok(pt) =>
      if point_is_small_order(pt) {
        Err("small-order Ed25519 public key rejected")
      } else {
        Ok(())
      }
  }
}

///|
/// Derives the 32-byte Ed25519 public key from a 32-byte RFC 8032 private seed.
pub fn ed25519_public_key_from_seed(seed : Bytes) -> Result[Bytes, String] {
  if seed.length() != 32 {
    return Err("Ed25519 seed must be 32 bytes")
  }
  let h = sha512_bytes(seed)
  let a = clamp_scalar(h)
  let pk = point_encode(point_scalar_mult(point_base(), a))
  Ok(pk)
}

///|
/// Deterministic RFC 8032 PureEdDSA signing over raw `message` using a 32-byte seed.
pub fn ed25519_sign(seed : Bytes, message : Bytes) -> Result[Bytes, String] {
  if seed.length() != 32 {
    return Err("Ed25519 seed must be 32 bytes")
  }
  let h = sha512_bytes(seed)
  let a = clamp_scalar(h)
  let prefix = ed_slice_bytes(h, 32, 32)
  let pk = point_encode(point_scalar_mult(point_base(), a))

  let r_digest = sha512_bytes(ed_concat_bytes([prefix, message]))
  let r = scalar_reduce64(r_digest)
  let cap_r = point_encode(point_scalar_mult(point_base(), r))

  let k_digest = sha512_bytes(ed_concat_bytes([cap_r, pk, message]))
  let k = scalar_reduce64(k_digest)

  let acc = FixedArray::make(64, 0L)
  for i = 0; i < 32; i = i + 1 {
    acc[i] = r[i].to_int64()
  }
  for i = 0; i < 32; i = i + 1 {
    let ki = k[i].to_int64()
    for j = 0; j < 32; j = j + 1 {
      acc[i + j] = acc[i + j] + ki * a[j].to_int64()
    }
  }
  let s = mod_l(acc)
  Ok(ed_concat_bytes([cap_r, s]))
}

///|
/// Strict RFC 8032 PureEdDSA verification rejecting non-canonical A/R,
/// small-order A/R, and non-canonical S >= L.
pub fn ed25519_verify_strict(
  public_key : Bytes,
  message : Bytes,
  signature : Bytes,
) -> Result[Unit, String] {
  if public_key.length() != 32 {
    return Err("Ed25519 public key must be 32 bytes")
  }
  if signature.length() != 64 {
    return Err("Ed25519 signature must be 64 bytes")
  }
  let cap_r_bytes = ed_slice_bytes(signature, 0, 32)
  let s_bytes = ed_slice_bytes(signature, 32, 32)
  if !scalar_is_canonical(s_bytes) {
    return Err("non-canonical Ed25519 signature scalar S >= L")
  }
  let pt_a = match point_decode_strict(public_key) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  if point_is_small_order(pt_a) {
    return Err("small-order Ed25519 public key rejected")
  }
  let pt_r = match point_decode_strict(cap_r_bytes) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  if point_is_small_order(pt_r) {
    return Err("small-order Ed25519 signature point R rejected")
  }
  let k_digest = sha512_bytes(ed_concat_bytes([cap_r_bytes, public_key, message]))
  let k = scalar_reduce64(k_digest)
  let lhs = point_scalar_mult(point_base(), s_bytes)
  let rhs = point_add(pt_r, point_scalar_mult(pt_a, k))
  if point_eq(lhs, rhs) {
    Ok(())
  } else {
    Err("Ed25519 signature verification failed")
  }
}

///|
/// Derives a deterministic 32-byte test/fixture Ed25519 seed from a label.
pub fn derive_ed25519_seed(label : String) -> Bytes {
  sha256_domain("selune.v030.ed25519_fixture_seed.v1", [@utf8.encode(label)]).to_bytes()
}
