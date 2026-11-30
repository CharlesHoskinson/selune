///|
/// Pure MoonBit PureEdDSA (Ed25519) implementation per RFC 8032 & RFC 8410.
/// Constant-time field arithmetic in GF(2^255 - 19) using 16x16-bit signed Int64 limbs,
/// complete twisted Edwards extended-coordinate formulas, and strict canonical RFC 8032
/// verification rejecting non-canonical field encodings, -0 sign bits, small-order A/R,
/// and non-canonical S >= L. Zero OpenSSL or external subprocess dependencies.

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
/// Twisted Edwards curve constant d = -121665/121666 mod (2^255 - 19).
let gf_d : Gf = {
  limbs: [
    0x78a3L, 0x1359L, 0x4dcaL, 0x75ebL, 0xd8abL, 0x4141L, 0x0a4dL, 0x0070L,
    0xe898L, 0x7779L, 0x4079L, 0x8cc7L, 0xfe73L, 0x2b6fL, 0x6ceeL, 0x5203L,
  ],
}

///|
/// 2 * d mod (2^255 - 19).
let gf_d2 : Gf = {
  limbs: [
    0xf159L, 0x26b2L, 0x9b94L, 0xebd6L, 0xb156L, 0x8283L, 0x149aL, 0x00e0L,
    0xd130L, 0xeef3L, 0x80f2L, 0x198eL, 0xfce7L, 0x56dfL, 0xd9dcL, 0x2406L,
  ],
}

///|
/// Base point B_x.
let gf_bx : Gf = {
  limbs: [
    0xd51aL, 0x8f25L, 0x2d60L, 0xc956L, 0xa7b2L, 0x9525L, 0xc760L, 0x692cL,
    0xdc5cL, 0xfdd6L, 0xe231L, 0xc0a4L, 0x53feL, 0xcd6eL, 0x36d3L, 0x2169L,
  ],
}

///|
/// Base point B_y = 4/5 mod p.
let gf_by : Gf = {
  limbs: [
    0x6658L, 0x6666L, 0x6666L, 0x6666L, 0x6666L, 0x6666L, 0x6666L, 0x6666L,
    0x6666L, 0x6666L, 0x6666L, 0x6666L, 0x6666L, 0x6666L, 0x6666L, 0x6666L,
  ],
}

///|
/// sqrt(-1) = 2^((p - 1) / 4) mod (2^255 - 19).
let gf_sqrt_m1 : Gf = {
  limbs: [
    0xa0b0L, 0x4a0eL, 0x1b27L, 0xc4eeL, 0xe478L, 0xad2fL, 0x1806L, 0x2f43L,
    0xd7a7L, 0x3dfbL, 0x0099L, 0x2b4dL, 0xdf0bL, 0x4fc1L, 0x2480L, 0x2b83L,
  ],
}

///|
/// Group order L = 2^252 + 27742317777372353535851937790883648493 (little-endian bytes).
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
/// Check whether 255-bit little-endian y (with top bit masked off) is strictly `< 2^255 - 19`.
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
/// Compute a^(p-2) mod p (modular inverse for non-zero a).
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
/// Compute a^((p - 5) / 8) = a^(2^252 - 3) mod p.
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
  let out : FixedArray[Byte] = FixedArray::make(32, b'\x00')
  for i = 0; i < 32; i = i + 1 {
    out[i] = encoded[i]
  }
  out[31] = (out[31].to_int() ^ (gf_parity(tx) << 7)).to_byte()
  Bytes::from_array(out)
}

///|
/// Strict RFC 8032 point decoding: rejects non-canonical `y >= p`, off-curve points, and `-0`.
fn point_decode_strict(b : Bytes) -> Result[EdPoint, PkiError] {
  if b.length() != 32 {
    return Err(PkiError::SignatureInvalid("Ed25519 point must be 32 bytes"))
  }
  if !y_is_canonical_field(b) {
    return Err(
      PkiError::SignatureInvalid("non-canonical Ed25519 y coordinate >= p"),
    )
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
      return Err(PkiError::SignatureInvalid("Ed25519 point not on curve"))
    }
  }
  if gf_is_zero(x) {
    if sign_bit == 1 {
      return Err(
        PkiError::SignatureInvalid("non-canonical Ed25519 negative zero x"),
      )
    }
  } else if gf_parity(x) != sign_bit {
    x = gf_sub(gf_zero(), x)
  }
  Ok({ x, y, z: gf_one(), t: gf_mul(x, y) })
}

///|
/// Return true if `p` is one of the 8 small-order torsion points (`8 * p == identity`).
fn point_is_small_order(p : EdPoint) -> Bool {
  let p2 = point_double(p)
  let p4 = point_double(p2)
  let p8 = point_double(p4)
  point_eq(p8, point_identity())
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
/// Reduce 64-element little-endian signed integer array modulo `L` into 32 canonical bytes.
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
  // Constant-time final conditional subtraction of L so result is strictly in [0, L - 1].
  let sub : FixedArray[Int] = FixedArray::make(32, 0)
  let mut borrow = 0
  for i = 0; i < 32; i = i + 1 {
    let diff = raw[i] - ed25519_l_bytes[i] - borrow
    sub[i] = diff & 255
    borrow = (diff >> 8) & 1
  }
  // If borrow == 0 then raw >= L, so select sub; else select raw.
  let mask = borrow - 1 // -1 (all 1s) if borrow == 0, else 0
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
/// Validate that `public_key` is a strictly canonical, non-small-order 32-byte Ed25519 public key.
pub fn ed25519_validate_public_key(public_key : Bytes) -> Result[Unit, PkiError] {
  match point_decode_strict(public_key) {
    Err(e) => Err(e)
    Ok(pt) =>
      if point_is_small_order(pt) {
        Err(PkiError::SignatureInvalid("small-order Ed25519 public key rejected"))
      } else {
        Ok(())
      }
  }
}

///|
/// Derive the 32-byte Ed25519 public key from a 32-byte RFC 8032 private seed.
pub fn ed25519_public_key_from_seed(seed : Bytes) -> Result[Bytes, PkiError] {
  if seed.length() != 32 {
    return Err(PkiError::InvalidInput("Ed25519 seed must be 32 bytes"))
  }
  let h = sha512(seed)
  let a = clamp_scalar(h)
  let pk = point_encode(point_scalar_mult(point_base(), a))
  Ok(pk)
}

///|
/// Deterministic RFC 8032 PureEdDSA signing over raw `message` using a 32-byte seed.
pub fn ed25519_sign(seed : Bytes, message : Bytes) -> Result[Bytes, PkiError] {
  if seed.length() != 32 {
    return Err(PkiError::InvalidInput("Ed25519 seed must be 32 bytes"))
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
  Ok(concat_bytes([cap_r, s]))
}

///|
/// Strict RFC 8032 PureEdDSA verification over raw `message`.
/// Rejects wrong lengths, non-canonical A/R, small-order A/R, non-canonical S >= L,
/// and checks exact cofactorless equation `[S]B == R + [k]A`.
pub fn ed25519_verify_strict(
  public_key : Bytes,
  message : Bytes,
  signature : Bytes,
) -> Result[Unit, PkiError] {
  if public_key.length() != 32 {
    return Err(PkiError::SignatureInvalid("Ed25519 public key must be 32 bytes"))
  }
  if signature.length() != 64 {
    return Err(PkiError::SignatureInvalid("Ed25519 signature must be 64 bytes"))
  }
  let cap_r_bytes = slice_bytes(signature, 0, 32)
  let s_bytes = slice_bytes(signature, 32, 32)
  if !scalar_is_canonical(s_bytes) {
    return Err(
      PkiError::SignatureInvalid("non-canonical Ed25519 signature scalar S >= L"),
    )
  }
  let pt_a = match point_decode_strict(public_key) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  if point_is_small_order(pt_a) {
    return Err(
      PkiError::SignatureInvalid("small-order Ed25519 public key rejected"),
    )
  }
  let pt_r = match point_decode_strict(cap_r_bytes) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  if point_is_small_order(pt_r) {
    return Err(
      PkiError::SignatureInvalid("small-order Ed25519 signature point R rejected"),
    )
  }
  let k_digest = sha512(concat_bytes([cap_r_bytes, public_key, message]))
  let k = scalar_reduce64(k_digest)
  let lhs = point_scalar_mult(point_base(), s_bytes)
  let rhs = point_add(pt_r, point_scalar_mult(pt_a, k))
  if point_eq(lhs, rhs) {
    Ok(())
  } else {
    Err(PkiError::SignatureInvalid("Ed25519 signature verification failed"))
  }
}

///|
/// Boolean convenience wrapper around strict PureEdDSA verification.
pub fn ed25519_verify(
  public_key : Bytes,
  message : Bytes,
  signature : Bytes,
) -> Bool {
  match ed25519_verify_strict(public_key, message, signature) {
    Ok(_) => true
    Err(_) => false
  }
}
