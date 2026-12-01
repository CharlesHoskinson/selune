///|
/// Complete `P-256` (`secp256r1`) elliptic curve group law (`y^2 = x^3 - 3x + b mod p`),
/// SEC 1 v2.0 §2.3.3/§2.3.4 codecs, Renes–Costello–Batina Algorithms 4–6 (`a = -3`),
/// and constant-time 4-bit fixed-window base-point multiplication
/// (`ECDSA-005`, `ECDSA-006`, `ECDSA-007`, `ALG-Q2`, `ALG-F1`, `ALG-Q5`).

///|
/// Validated finite affine point on `P-256` (`y^2 == x^3 - 3x + b mod p`).
/// Private fields enforce that no off-curve or infinity point can be constructed externally.
#derive(Debug)
pub struct AffinePointP256 {
  priv x : @field.FpP256
  priv y : @field.FpP256
}

///|
/// Homogeneous projective point on `P-256` (`Y^2 * Z == X^3 - 3 * X * Z^2 + b * Z^3 mod p`).
/// Identity (point at infinity) is `(0 : 1 : 0)` (`Z == 0`).
#derive(Debug)
pub struct ProjectivePointP256 {
  priv x : @field.FpP256
  priv y : @field.FpP256
  priv z : @field.FpP256
}

///|
let k_p256_b : @field.FpP256 = @field.FpP256::from_u256_checked(
  @core.U256::from_limbs(
    0x3BCE_3C3E_27D2_604BUL,
    0x651D_06B0_CC53_B0F6UL,
    0xB3EB_BD55_7698_86BCUL,
    0x5AC6_35D8_AA3A_93E7UL,
  ),
).unwrap()

///|
/// Pinned `b3 = 3 * b mod p` from `curve-params.json`.
let k_p256_b3 : @field.FpP256 = @field.FpP256::from_u256_checked(
  @core.U256::from_limbs(
    0xB36A_B4BA_7777_20E2UL,
    0x2F57_1411_64FB_12E2UL,
    0x1BC3_3800_63C9_9435UL,
    0x1052_A18A_FEAF_BBB6UL,
  ),
).unwrap()

///|
fn p256_b() -> @field.FpP256 {
  k_p256_b
}

///|
fn p256_b3() -> @field.FpP256 {
  k_p256_b3
}

///|
fn p256_rhs(x : @field.FpP256) -> @field.FpP256 {
  let x3 = x.sqr().mul(x)
  let three_x = x.add(x).add(x)
  x3.sub(three_x).add(p256_b())
}

///|
let k_p256_generator : AffinePointP256 = {
  x: @field.FpP256::from_u256_checked(
    @core.U256::from_limbs(
      0xF4A1_3945_D898_C296UL,
      0x7703_7D81_2DEB_33A0UL,
      0xF8BC_E6E5_63A4_40F2UL,
      0x6B17_D1F2_E12C_4247UL,
    ),
  ).unwrap(),
  y: @field.FpP256::from_u256_checked(
    @core.U256::from_limbs(
      0xCBB6_4068_37BF_51F5UL,
      0x2BCE_3357_6B31_5ECEUL,
      0x8EE7_EB4A_7C0F_9E16UL,
      0x4FE3_42E2_FE1A_7F9BUL,
    ),
  ).unwrap(),
}

///|
/// Pinned generator `G` of `P-256` (`SEC 2 v2.0 §2.4.2`, `FIPS 186-5`, `curve-params.json`).
pub fn generator_p256() -> AffinePointP256 {
  k_p256_generator
}

///|
/// Construct a validated finite `P-256` affine point, rejecting off-curve coordinates.
pub fn AffinePointP256::from_coords_checked(
  x : @field.FpP256,
  y : @field.FpP256,
) -> Result[AffinePointP256, @crypto_types.ProtocolErrorCode] {
  if y.sqr().ct_eq(p256_rhs(x)).to_bool() {
    Ok({ x, y })
  } else {
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
  }
}

///|
pub fn AffinePointP256::x(self : AffinePointP256) -> @field.FpP256 {
  self.x
}

///|
pub fn AffinePointP256::y(self : AffinePointP256) -> @field.FpP256 {
  self.y
}

///|
pub fn AffinePointP256::neg(self : AffinePointP256) -> AffinePointP256 {
  { x: self.x, y: self.y.neg() }
}

///|
pub fn AffinePointP256::ct_eq(
  self : AffinePointP256,
  other : AffinePointP256,
) -> @core.Choice {
  self.x.ct_eq(other.x).bit_and(self.y.ct_eq(other.y))
}

///|
pub impl Eq for AffinePointP256 with equal(self, other) {
  self.ct_eq(other).to_bool()
}

///|
/// Strict SEC 1 v2.0 §2.3.4 public key decoder for `P-256`.
/// Accepts 33-byte compressed (`0x02`/`0x03`) and 65-byte uncompressed (`0x04`) points only.
/// Strictly rejects `0x00` infinity, hybrid `0x06`/`0x07`, coordinates `>= p`,
/// off-curve/quadratic-twist points, short inputs (`InvalidEncoding`), and trailing bytes (`TrailingBytes`).
pub fn AffinePointP256::from_sec1_bytes(
  src : Bytes,
) -> Result[AffinePointP256, @crypto_types.ProtocolErrorCode] {
  if src.length() == 0 {
    return Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
  }
  let tag = src[0]
  if tag == b'\x02' || tag == b'\x03' {
    if src.length() < 33 {
      return Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
    }
    if src.length() > 33 {
      return Err(@crypto_types.ProtocolErrorCode::TrailingBytes)
    }
    let x = match @field.FpP256::from_be_bytes(slice_bytes(src, 1, 32)) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let alpha = p256_rhs(x)
    let y_cand = match alpha.sqrt_opt() {
      Some(y) => y
      None => return Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
    }
    let want_odd = @core.ct_eq_byte(tag, b'\x03')
    let need_neg = y_cand.is_odd_choice().bit_xor(want_odd)
    let y = @field.FpP256::ct_select(need_neg, y_cand.neg(), y_cand)
    AffinePointP256::from_coords_checked(x, y)
  } else if tag == b'\x04' {
    if src.length() < 65 {
      return Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
    }
    if src.length() > 65 {
      return Err(@crypto_types.ProtocolErrorCode::TrailingBytes)
    }
    let x = match @field.FpP256::from_be_bytes(slice_bytes(src, 1, 32)) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let y = match @field.FpP256::from_be_bytes(slice_bytes(src, 33, 32)) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    AffinePointP256::from_coords_checked(x, y)
  } else {
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
  }
}

///|
/// Encode as 33-byte SEC 1 v2.0 §2.3.3 compressed point (`0x02`/`0x03 || X`).
pub fn AffinePointP256::to_sec1_compressed(self : AffinePointP256) -> Bytes {
  let out = FixedArray::make(33, b'\x00')
  out[0] = @core.ct_select_byte(self.y.is_odd_choice(), b'\x03', b'\x02')
  let xb = self.x.to_be_bytes()
  for i = 0; i < 32; i = i + 1 {
    out[1 + i] = xb[i]
  }
  Bytes::from_array(out)
}

///|
/// Encode as 65-byte SEC 1 v2.0 §2.3.3 uncompressed point (`0x04 || X || Y`).
pub fn AffinePointP256::to_sec1_uncompressed(self : AffinePointP256) -> Bytes {
  let out = FixedArray::make(65, b'\x00')
  out[0] = b'\x04'
  let xb = self.x.to_be_bytes()
  let yb = self.y.to_be_bytes()
  for i = 0; i < 32; i = i + 1 {
    out[1 + i] = xb[i]
    out[33 + i] = yb[i]
  }
  Bytes::from_array(out)
}

// ============================================================================
// ProjectivePointP256 (Renes–Costello–Batina Algorithms 4, 5, 6 for a = -3)
// ============================================================================

///|
let k_p256_identity : ProjectivePointP256 = {
  x: @field.FpP256::zero(),
  y: @field.FpP256::one(),
  z: @field.FpP256::zero(),
}

///|
/// Identity (point at infinity) `(0 : 1 : 0)`.
pub fn ProjectivePointP256::identity() -> ProjectivePointP256 {
  k_p256_identity
}

///|
pub fn ProjectivePointP256::generator() -> ProjectivePointP256 {
  ProjectivePointP256::from_affine(generator_p256())
}

///|
pub fn ProjectivePointP256::from_affine(
  p : AffinePointP256,
) -> ProjectivePointP256 {
  { x: p.x, y: p.y, z: @field.FpP256::one() }
}

///|
pub fn ProjectivePointP256::is_identity_choice(
  self : ProjectivePointP256,
) -> @core.Choice {
  self.z.is_zero_choice()
}

///|
pub fn ProjectivePointP256::is_identity(self : ProjectivePointP256) -> Bool {
  self.is_identity_choice().to_bool()
}

///|
pub fn ProjectivePointP256::neg(
  self : ProjectivePointP256,
) -> ProjectivePointP256 {
  { x: self.x, y: self.y.neg(), z: self.z }
}

///|
pub fn ProjectivePointP256::ct_select(
  choice : @core.Choice,
  if_true : ProjectivePointP256,
  if_false : ProjectivePointP256,
) -> ProjectivePointP256 {
  {
    x: @field.FpP256::ct_select(choice, if_true.x, if_false.x),
    y: @field.FpP256::ct_select(choice, if_true.y, if_false.y),
    z: @field.FpP256::ct_select(choice, if_true.z, if_false.z),
  }
}

///|
/// Constant-time projective equivalence check (handles all scalings and infinity).
pub fn ProjectivePointP256::ct_eq(
  self : ProjectivePointP256,
  other : ProjectivePointP256,
) -> @core.Choice {
  let z1_zero = self.z.is_zero_choice()
  let z2_zero = other.z.is_zero_choice()
  let both_inf = z1_zero.bit_and(z2_zero)
  let neither_inf = z1_zero.not().bit_and(z2_zero.not())
  let x_eq = self.x.mul(other.z).ct_eq(other.x.mul(self.z))
  let y_eq = self.y.mul(other.z).ct_eq(other.y.mul(self.z))
  both_inf.bit_or(neither_inf.bit_and(x_eq).bit_and(y_eq))
}

///|
pub impl Eq for ProjectivePointP256 with equal(self, other) {
  self.ct_eq(other).to_bool()
}

///|
/// Recover canonical affine coordinates `(X * Z^{-1}, Y * Z^{-1})`.
/// Strictly checks `Z != 0` BEFORE calling `inv_ct` (`ALG-Q2`).
pub fn ProjectivePointP256::to_affine(
  self : ProjectivePointP256,
) -> AffinePointP256? {
  if self.is_identity_choice().to_bool() {
    return None
  }
  let z_inv = self.z.inv_ct()
  let x = self.x.mul(z_inv)
  let y = self.y.mul(z_inv)
  Some({ x, y })
}

///|
fn mul3_p256(x : @field.FpP256) -> @field.FpP256 {
  x.add(x).add(x)
}

///|
/// Complete homogeneous projective addition for `P-256` (`a = -3`, pinned `b3 = 3b mod p`).
/// Exact Renes–Costello–Batina Algorithm 4 (ePrint 2015/1060): zero exceptional cases
/// for `P == Q`, `P == -Q`, or `P, Q == O`.
pub fn ProjectivePointP256::add(
  self : ProjectivePointP256,
  other : ProjectivePointP256,
) -> ProjectivePointP256 {
  let b3 = p256_b3()
  let x1 = self.x
  let y1 = self.y
  let z1 = self.z
  let x2 = other.x
  let y2 = other.y
  let z2 = other.z

  let t0 = x1.mul(x2)
  let t1 = y1.mul(y2)
  let t2 = z1.mul(z2)
  let t3 = x1.add(y1).mul(x2.add(y2)).sub(t0.add(t1))
  let t4 = y1.add(z1).mul(y2.add(z2)).sub(t1.add(t2))
  let u = x1.add(z1).mul(x2.add(z2)).sub(t0.add(t2))

  // At a = -3:
  //   s          = 3*u - b3*t2 = -(a*u + b3*t2)
  //   plus_term  = t1 - s      = t1 + a*u + b3*t2
  //   minus_term = t1 + s      = t1 - a*u - b3*t2
  //   p_term     = b3*u - 3*(t0 + 3*t2) = a*t0 + b3*u - a^2*t2
  //   q_term     = 3*(t0 - t2)          = 3*t0 + a*t2
  let s = mul3_p256(u).sub(b3.mul(t2))
  let plus_term = t1.sub(s)
  let minus_term = t1.add(s)
  let p_term = b3.mul(u).sub(mul3_p256(t0.add(mul3_p256(t2))))
  let q_term = mul3_p256(t0.sub(t2))

  let x3 = t3.mul(minus_term).sub(t4.mul(p_term))
  let y3 = plus_term.mul(minus_term).add(q_term.mul(p_term))
  let z3 = t4.mul(plus_term).add(t3.mul(q_term))
  { x: x3, y: y3, z: z3 }
}

///|
/// Complete mixed projective + finite affine addition for `P-256` (`a = -3`, pinned `b3`).
/// Exact Renes–Costello–Batina Algorithm 5 (ePrint 2015/1060).
/// Type signature strictly requires validated finite `AffinePointP256` (`Z2 = 1`).
pub fn ProjectivePointP256::add_mixed(
  self : ProjectivePointP256,
  other : AffinePointP256,
) -> ProjectivePointP256 {
  let b3 = p256_b3()
  let x1 = self.x
  let y1 = self.y
  let z1 = self.z
  let x2 = other.x
  let y2 = other.y

  let t0 = x1.mul(x2)
  let t1 = y1.mul(y2)
  let t3 = x1.add(y1).mul(x2.add(y2)).sub(t0.add(t1))
  let t4 = y1.add(y2.mul(z1))
  let u = x1.add(x2.mul(z1))

  let s = mul3_p256(u).sub(b3.mul(z1))
  let plus_term = t1.sub(s)
  let minus_term = t1.add(s)
  let p_term = b3.mul(u).sub(mul3_p256(t0.add(mul3_p256(z1))))
  let q_term = mul3_p256(t0.sub(z1))

  let x3 = t3.mul(minus_term).sub(t4.mul(p_term))
  let y3 = plus_term.mul(minus_term).add(q_term.mul(p_term))
  let z3 = t4.mul(plus_term).add(t3.mul(q_term))
  { x: x3, y: y3, z: z3 }
}

///|
/// Complete homogeneous projective doubling for `P-256` (`a = -3`, pinned `b3`).
/// Exact Renes–Costello–Batina Algorithm 6 (ePrint 2015/1060).
pub fn ProjectivePointP256::double(
  self : ProjectivePointP256,
) -> ProjectivePointP256 {
  let b3 = p256_b3()
  let x = self.x
  let y = self.y
  let z = self.z

  let t0 = x.sqr()
  let t1 = y.sqr()
  let t2 = z.sqr()
  let xy = x.mul(y)
  let t3 = xy.add(xy) // 2*X*Y
  let xz = x.mul(z)
  let u = xz.add(xz) // 2*X*Z
  let yz = y.mul(z)
  let t4 = yz.add(yz) // 2*Y*Z

  let s = mul3_p256(u).sub(b3.mul(t2))
  let plus_term = t1.sub(s)
  let minus_term = t1.add(s)
  let p_term = b3.mul(u).sub(mul3_p256(t0.add(mul3_p256(t2))))
  let q_term = mul3_p256(t0.sub(t2))

  let x3 = t3.mul(minus_term).sub(t4.mul(p_term))
  let y3 = plus_term.mul(minus_term).add(q_term.mul(p_term))
  // On E(F_p), Z3 = 8 * Y^3 * Z = 4 * Y^2 * (2*Y*Z)
  let t1_2 = t1.add(t1)
  let t1_4 = t1_2.add(t1_2)
  let z3 = t1_4.mul(t4)
  { x: x3, y: y3, z: z3 }
}

// ============================================================================
// Scalar Multiplication & Verification Linear Combination (`ECDSA-007`, `ECDSA-013`)
// ============================================================================

///|
/// Constant-time 16×16 affine Comb base-point multiplication `[k]G` for secret scalars (`ECDSA-007`, Bone 5a).
/// Consumes `SecretScalarP256` directly via `ct_comb_lookup` (zero raw scalar escape).
/// Uses 12 complete RCB Alg 6 doublings + 64 unconditional 15-entry CT linear scans +
/// 64 complete RCB Alg 5 mixed additions + branchless `fe9_p256_ct_select`: zero secret branches,
/// zero secret array indexing, zero `udiv`/`sdiv`, zero allocations inside the loop.
pub fn scalar_mul_base_ct_p256(
  k : @field.SecretScalarP256,
) -> ProjectivePointP256 {
  p256_scalar_mul_base_comb_ct(k)
}

///|
pub fn ProjectivePointP256::scalar_mul_base_ct(
  k : @field.SecretScalarP256,
) -> ProjectivePointP256 {
  scalar_mul_base_ct_p256(k)
}

///|
/// Fast base-point multiplication `[k]G` for public `FnP256` scalars.
pub fn scalar_mul_base_public_p256(
  k : @field.FnP256,
) -> ProjectivePointP256 {
  p256_scalar_mul_base_public_fast(k)
}

///|
pub fn ProjectivePointP256::scalar_mul_base_public(
  k : @field.FnP256,
) -> ProjectivePointP256 {
  scalar_mul_base_public_p256(k)
}

///|
/// Scalar multiplication `[k]Q` for an arbitrary validated `AffinePointP256`.
pub fn scalar_mul_point_p256(
  k : @field.FnP256,
  q : AffinePointP256,
) -> ProjectivePointP256 {
  verify_linear_comb_p256(@field.FnP256::zero(), k, q)
}

///|
/// ECDSA verification linear combination `[u1]G + [u2]Q` on `P-256` (`ECDSA-013`).
/// Uses 2-way Joint Straus wNAF in flat `Fe9` Jacobian coordinates with zero inversion.
pub fn verify_linear_comb_p256(
  u1 : @field.FnP256,
  u2 : @field.FnP256,
  q : AffinePointP256,
) -> ProjectivePointP256 {
  let ws = P256Ws::new()
  let rx = @field.fe9_p256_zero()
  let ry = @field.fe9_p256_zero()
  let rz = @field.fe9_p256_zero()
  p256_verify_linear_comb_jac(u1, u2, q, rx, ry, rz, ws)
  p256_jac_to_projective(rx, ry, rz, ws)
}
