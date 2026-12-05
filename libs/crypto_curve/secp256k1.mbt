///|
/// Complete `secp256k1` elliptic curve group law (`y^2 = x^3 + 7 mod p`),
/// SEC 1 v2.0 §2.3.3/§2.3.4 codecs, Renes–Costello–Batina Algorithms 7–9,
/// and constant-time 4-bit fixed-window base-point multiplication
/// (`ECDSA-005`, `ECDSA-006`, `ECDSA-007`, `ALG-Q2`, `ALG-F1`, `ALG-Q5`).

///|
/// Validated finite affine point on `secp256k1` (`y^2 == x^3 + 7 mod p`).
/// Private fields enforce that no off-curve or infinity point can be constructed externally.
#derive(Debug)
pub struct AffinePointSecp256k1 {
  priv x : @field.FpSecp256k1
  priv y : @field.FpSecp256k1
}

///|
/// Homogeneous projective point on `secp256k1` (`Y^2 * Z == X^3 + 7 * Z^3 mod p`).
/// Identity (point at infinity) is `(0 : 1 : 0)` (`Z == 0`).
#derive(Debug)
pub struct ProjectivePointSecp256k1 {
  priv x : @field.FpSecp256k1
  priv y : @field.FpSecp256k1
  priv z : @field.FpSecp256k1
}

///|
/// Internal curve-parameter bundle for `y^2 = x^3 + b mod p_secp256k1` (`a = 0`).
/// Allows exhaustive small-subgroup testing over the real 256-bit base field with
/// zero runtime overhead on production fast paths (`C6`).
priv struct CurveParamsSecp256k1 {
  b : @field.FpSecp256k1
  b3 : @field.FpSecp256k1
  b3_small : UInt64
  g : AffinePointSecp256k1
  n : @core.U256
}

///|
let k_secp256k1_b : @field.FpSecp256k1 = @field.FpSecp256k1::from_u64(7UL)

///|
let k_secp256k1_b3 : @field.FpSecp256k1 = @field.FpSecp256k1::from_u64(21UL)

///|
let k_secp256k1_generator : AffinePointSecp256k1 = {
  x: @field.FpSecp256k1::from_u256_checked(
    @core.U256::from_limbs(
      0x59F2_815B_16F8_1798UL,
      0x029B_FCDB_2DCE_28D9UL,
      0x55A0_6295_CE87_0B07UL,
      0x79BE_667E_F9DC_BBACUL,
    ),
  ).unwrap(),
  y: @field.FpSecp256k1::from_u256_checked(
    @core.U256::from_limbs(
      0x9C47_D08F_FB10_D4B8UL,
      0xFD17_B448_A685_5419UL,
      0x5DA4_FBFC_0E11_08A8UL,
      0x483A_DA77_26A3_C465UL,
    ),
  ).unwrap(),
}

///|
let k_secp256k1_params : CurveParamsSecp256k1 = {
  b: k_secp256k1_b,
  b3: k_secp256k1_b3,
  b3_small: 21UL,
  g: k_secp256k1_generator,
  n: @field.secp256k1_n(),
}

///|
fn secp256k1_b() -> @field.FpSecp256k1 {
  k_secp256k1_params.b
}

///|
fn secp256k1_b3() -> @field.FpSecp256k1 {
  k_secp256k1_params.b3
}

///|
fn secp256k1_rhs_with_b(
  x : @field.FpSecp256k1,
  b : @field.FpSecp256k1,
) -> @field.FpSecp256k1 {
  x.sqr().mul(x).add(b)
}

///|
fn secp256k1_rhs(x : @field.FpSecp256k1) -> @field.FpSecp256k1 {
  secp256k1_rhs_with_b(x, secp256k1_b())
}

///|
fn slice_bytes(src : Bytes, offset : Int, len : Int) -> Bytes {
  let out = FixedArray::make(len, b'\x00')
  for i = 0; i < len; i = i + 1 {
    out[i] = src[offset + i]
  }
  Bytes::from_array(out)
}

///|
/// Pinned generator `G` of `secp256k1` (`SEC 2 v2.0 §2.4.1`, `curve-params.json`).
pub fn generator_secp256k1() -> AffinePointSecp256k1 {
  k_secp256k1_params.g
}

///|
/// Construct a validated finite `secp256k1` affine point, rejecting off-curve coordinates.
pub fn AffinePointSecp256k1::from_coords_checked(
  x : @field.FpSecp256k1,
  y : @field.FpSecp256k1,
) -> Result[AffinePointSecp256k1, @crypto_types.ProtocolErrorCode] {
  if y.sqr().ct_eq(secp256k1_rhs(x)).to_bool() {
    Ok({ x, y })
  } else {
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
  }
}

///|
pub fn AffinePointSecp256k1::x(
  self : AffinePointSecp256k1,
) -> @field.FpSecp256k1 {
  self.x
}

///|
pub fn AffinePointSecp256k1::y(
  self : AffinePointSecp256k1,
) -> @field.FpSecp256k1 {
  self.y
}

///|
pub fn AffinePointSecp256k1::neg(
  self : AffinePointSecp256k1,
) -> AffinePointSecp256k1 {
  { x: self.x, y: self.y.neg() }
}

///|
pub fn AffinePointSecp256k1::ct_select(
  choice : @core.Choice,
  if_true : AffinePointSecp256k1,
  if_false : AffinePointSecp256k1,
) -> AffinePointSecp256k1 {
  {
    x: @field.FpSecp256k1::ct_select(choice, if_true.x, if_false.x),
    y: @field.FpSecp256k1::ct_select(choice, if_true.y, if_false.y),
  }
}

///|
pub fn AffinePointSecp256k1::ct_eq(
  self : AffinePointSecp256k1,
  other : AffinePointSecp256k1,
) -> @core.Choice {
  self.x.ct_eq(other.x).bit_and(self.y.ct_eq(other.y))
}

///|
pub impl Eq for AffinePointSecp256k1 with equal(self, other) {
  self.ct_eq(other).to_bool()
}

///|
fn k1_decompress_y_portable(
  x : @field.FpSecp256k1,
  y_is_odd : Bool,
) -> @field.FpSecp256k1? {
  let alpha = secp256k1_rhs(x)
  let y_cand = match alpha.sqrt_opt() {
    Some(y) => y
    None => return None
  }
  let want_odd = @core.Choice::from_bit(if y_is_odd { 1UL } else { 0UL })
  let need_neg = y_cand.is_odd_choice().bit_xor(want_odd)
  Some(@field.FpSecp256k1::ct_select(need_neg, y_cand.neg(), y_cand))
}

///|
/// Recover a validated finite `secp256k1` affine point from its x-coordinate and y-parity.
pub fn AffinePointSecp256k1::from_x_with_parity(
  x : @field.FpSecp256k1,
  y_is_odd : Bool,
) -> AffinePointSecp256k1? {
  let y = match k1_decompress_y_fast(x, y_is_odd) {
    Some(v) => v
    None => return None
  }
  match AffinePointSecp256k1::from_coords_checked(x, y) {
    Ok(pt) => Some(pt)
    Err(_) => None
  }
}

///|
/// BIP-340 `lift_x(x)`: recover the unique curve point with even `y` for `x in [0, p - 1]`.
pub fn AffinePointSecp256k1::lift_x(
  x : @field.FpSecp256k1,
) -> AffinePointSecp256k1? {
  AffinePointSecp256k1::from_x_with_parity(x, false)
}

///|
/// Decode a 32-byte BIP-340 x-only public key into a finite curve point with even `y`.
/// Rejects wrong length (`InvalidEncoding` / `TrailingBytes`), `x >= p`, and off-curve `x`.
pub fn AffinePointSecp256k1::from_xonly_bytes(
  src : Bytes,
) -> Result[AffinePointSecp256k1, @crypto_types.ProtocolErrorCode] {
  if src.length() < 32 {
    return Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
  }
  if src.length() > 32 {
    return Err(@crypto_types.ProtocolErrorCode::TrailingBytes)
  }
  let x = match @field.FpSecp256k1::from_be_bytes(src) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  match AffinePointSecp256k1::lift_x(x) {
    Some(pt) => Ok(pt)
    None => Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
  }
}

///|
/// Encode as 32-byte BIP-340 x-only public key (`X` in big-endian).
pub fn AffinePointSecp256k1::to_xonly_bytes(
  self : AffinePointSecp256k1,
) -> Bytes {
  self.x.to_be_bytes()
}

///|
/// Strict SEC 1 v2.0 §2.3.4 public key decoder for `secp256k1`.
/// Accepts 33-byte compressed (`0x02`/`0x03`) and 65-byte uncompressed (`0x04`) points only.
/// Strictly rejects `0x00` infinity, hybrid `0x06`/`0x07`, coordinates `>= p`,
/// off-curve/quadratic-twist points, short inputs (`InvalidEncoding`), and trailing bytes (`TrailingBytes`).
pub fn AffinePointSecp256k1::from_sec1_bytes(
  src : Bytes,
) -> Result[AffinePointSecp256k1, @crypto_types.ProtocolErrorCode] {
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
    let x = match @field.FpSecp256k1::from_be_bytes(slice_bytes(src, 1, 32)) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    match AffinePointSecp256k1::from_x_with_parity(x, tag == b'\x03') {
      Some(pt) => Ok(pt)
      None => Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
    }
  } else if tag == b'\x04' {
    if src.length() < 65 {
      return Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
    }
    if src.length() > 65 {
      return Err(@crypto_types.ProtocolErrorCode::TrailingBytes)
    }
    let x = match @field.FpSecp256k1::from_be_bytes(slice_bytes(src, 1, 32)) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let y = match @field.FpSecp256k1::from_be_bytes(slice_bytes(src, 33, 32)) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    AffinePointSecp256k1::from_coords_checked(x, y)
  } else {
    // Rejects 0x00 infinity, 0x06/0x07 hybrid, and any unknown tag.
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
  }
}

///|
/// Encode as 33-byte SEC 1 v2.0 §2.3.3 compressed point (`0x02`/`0x03 || X`).
pub fn AffinePointSecp256k1::to_sec1_compressed(
  self : AffinePointSecp256k1,
) -> Bytes {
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
pub fn AffinePointSecp256k1::to_sec1_uncompressed(
  self : AffinePointSecp256k1,
) -> Bytes {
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
// ProjectivePointSecp256k1 (Renes–Costello–Batina Algorithms 7, 8, 9)
// ============================================================================

///|
let k_secp256k1_identity : ProjectivePointSecp256k1 = {
  x: @field.FpSecp256k1::zero(),
  y: @field.FpSecp256k1::one(),
  z: @field.FpSecp256k1::zero(),
}

///|
/// Identity (point at infinity) `(0 : 1 : 0)`.
pub fn ProjectivePointSecp256k1::identity() -> ProjectivePointSecp256k1 {
  k_secp256k1_identity
}

///|
pub fn ProjectivePointSecp256k1::generator() -> ProjectivePointSecp256k1 {
  ProjectivePointSecp256k1::from_affine(generator_secp256k1())
}

///|
pub fn ProjectivePointSecp256k1::from_affine(
  p : AffinePointSecp256k1,
) -> ProjectivePointSecp256k1 {
  { x: p.x, y: p.y, z: @field.FpSecp256k1::one() }
}

///|
pub fn ProjectivePointSecp256k1::is_identity_choice(
  self : ProjectivePointSecp256k1,
) -> @core.Choice {
  self.z.is_zero_choice()
}

///|
pub fn ProjectivePointSecp256k1::is_identity(
  self : ProjectivePointSecp256k1,
) -> Bool {
  self.is_identity_choice().to_bool()
}

///|
pub fn ProjectivePointSecp256k1::neg(
  self : ProjectivePointSecp256k1,
) -> ProjectivePointSecp256k1 {
  { x: self.x, y: self.y.neg(), z: self.z }
}

///|
pub fn ProjectivePointSecp256k1::ct_select(
  choice : @core.Choice,
  if_true : ProjectivePointSecp256k1,
  if_false : ProjectivePointSecp256k1,
) -> ProjectivePointSecp256k1 {
  {
    x: @field.FpSecp256k1::ct_select(choice, if_true.x, if_false.x),
    y: @field.FpSecp256k1::ct_select(choice, if_true.y, if_false.y),
    z: @field.FpSecp256k1::ct_select(choice, if_true.z, if_false.z),
  }
}

///|
/// Constant-time projective equivalence check (handles all scalings and infinity).
pub fn ProjectivePointSecp256k1::ct_eq(
  self : ProjectivePointSecp256k1,
  other : ProjectivePointSecp256k1,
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
pub impl Eq for ProjectivePointSecp256k1 with equal(self, other) {
  self.ct_eq(other).to_bool()
}

///|
/// Package-private checked affine recovery helper folding a SafeGCD30 inversion
/// result `(z_inv, inv_ok)` with `Z != 0` (`ALG-Q2`, `SFC-022`).
/// Fails closed with `None` if `Z == 0` OR SafeGCD30 reports guard failure.
fn secp_to_affine_with_inv_checked(
  pt : ProjectivePointSecp256k1,
  z_inv : @field.FpSecp256k1,
  inv_ok : @core.Choice,
) -> AffinePointSecp256k1? {
  let z_nonzero = pt.z.is_zero_choice().not()
  let is_valid = z_nonzero.bit_and(inv_ok)
  if !is_valid.to_bool() {
    return None
  }
  let x = pt.x.mul(z_inv)
  let y = pt.y.mul(z_inv)
  Some({ x, y })
}

///|
/// Recover canonical affine coordinates `(X * Z^{-1}, Y * Z^{-1})`.
/// Strictly checks `Z != 0` BEFORE calling `inv_ct_checked` (`ALG-Q2`, `SFC-022`)
/// and fails closed (`None`) if SafeGCD30 reports guard failure.
pub fn ProjectivePointSecp256k1::to_affine(
  self : ProjectivePointSecp256k1,
) -> AffinePointSecp256k1? {
  if self.is_identity_choice().to_bool() {
    return None
  }
  let (z_inv, inv_ok) = self.z.inv_ct_checked()
  secp_to_affine_with_inv_checked(self, z_inv, inv_ok)
}

///|
/// Package-private branchless helper folding a checked SafeGCD30 inversion
/// result `(z_inv, inv_ok)` into `CtOption[AffinePointSecp256k1]` (`D11`, `SFC-022`).
/// Combines `Z != 0` and `inv_ok` via `Choice::bit_and`, selects valid
/// coordinates or dummy `generator_secp256k1()` branchlessly, and pairs any
/// infinity or guard failure with `Choice::false_()`.
fn secp_to_affine_ct_with_inv_checked(
  pt : ProjectivePointSecp256k1,
  z_inv : @field.FpSecp256k1,
  inv_ok : @core.Choice,
) -> CtOption[AffinePointSecp256k1] {
  let z_nonzero = pt.z.is_zero_choice().not()
  let is_valid = z_nonzero.bit_and(inv_ok)
  let cand : AffinePointSecp256k1 = {
    x: pt.x.mul(z_inv),
    y: pt.y.mul(z_inv),
  }
  let aff = AffinePointSecp256k1::ct_select(
    is_valid,
    cand,
    generator_secp256k1(),
  )
  CtOption::new(aff, is_valid)
}

///|
/// Constant-time affine recovery returning `CtOption[AffinePointSecp256k1]` (`D11`, `SFC-022`).
/// Performs zero secret-dependent branches on `Z == 0` or SafeGCD30 convergence:
/// substitutes `1` for `Z` branchlessly before running `inv_ct_checked`, folds
/// `inv_ok` with `Z != 0` via `Choice::bit_and`, selects coordinates via
/// `AffinePointSecp256k1::ct_select`, and guarantees the dummy payload on infinity
/// or SafeGCD30 guard failure remains a valid on-curve point (`generator_secp256k1()`)
/// paired with `Choice::false_()`.
pub fn ProjectivePointSecp256k1::to_affine_ct(
  self : ProjectivePointSecp256k1,
) -> CtOption[AffinePointSecp256k1] {
  let z_is_zero = self.z.is_zero_choice()
  let z_safe = @field.FpSecp256k1::ct_select(
    z_is_zero,
    @field.FpSecp256k1::one(),
    self.z,
  )
  let (z_inv, inv_ok) = z_safe.inv_ct_checked()
  secp_to_affine_ct_with_inv_checked(self, z_inv, inv_ok)
}

///|
/// Parameterized complete homogeneous projective addition for `y^2 = x^3 + b` (`a = 0, b3 = 3*b`).
/// Exact Renes–Costello–Batina Algorithm 7 (ePrint 2015/1060): zero exceptional cases
/// for `P == Q`, `P == -Q`, or `P, Q == O`.
fn secp_rcb_add_with_b3(
  p : ProjectivePointSecp256k1,
  q : ProjectivePointSecp256k1,
  b3 : @field.FpSecp256k1,
) -> ProjectivePointSecp256k1 {
  let x1 = p.x
  let y1 = p.y
  let z1 = p.z
  let x2 = q.x
  let y2 = q.y
  let z2 = q.z

  let mut t0 = x1.mul(x2)
  let mut t1 = y1.mul(y2)
  let mut t2 = z1.mul(z2)
  let mut t3 = x1.add(y1)
  let mut t4 = x2.add(y2)
  t3 = t3.mul(t4)
  t4 = t0.add(t1)
  t3 = t3.sub(t4)
  t4 = y1.add(z1)
  let mut x3 = y2.add(z2)
  t4 = t4.mul(x3)
  x3 = t1.add(t2)
  t4 = t4.sub(x3)
  x3 = x1.add(z1)
  let mut y3 = x2.add(z2)
  x3 = x3.mul(y3)
  y3 = t0.add(t2)
  y3 = x3.sub(y3)
  x3 = t0.add(t0)
  t0 = x3.add(t0)
  t2 = b3.mul(t2)
  let mut z3 = t1.add(t2)
  t1 = t1.sub(t2)
  y3 = b3.mul(y3)
  x3 = t4.mul(y3)
  t2 = t3.mul(t1)
  x3 = t2.sub(x3)
  y3 = y3.mul(t0)
  t1 = t1.mul(z3)
  y3 = t1.add(y3)
  t0 = t0.mul(t3)
  z3 = z3.mul(t4)
  z3 = z3.add(t0)
  { x: x3, y: y3, z: z3 }
}

///|
/// Complete homogeneous projective addition for `secp256k1` (`a = 0, b3 = 21`).
/// Exact Renes–Costello–Batina Algorithm 7 (ePrint 2015/1060): zero exceptional cases
/// for `P == Q`, `P == -Q`, or `P, Q == O`.
pub fn ProjectivePointSecp256k1::add(
  self : ProjectivePointSecp256k1,
  other : ProjectivePointSecp256k1,
) -> ProjectivePointSecp256k1 {
  secp_rcb_add_with_b3(self, other, secp256k1_b3())
}

///|
/// Parameterized complete mixed projective + finite affine addition (`a = 0, b3 = 3*b`).
/// Exact Renes–Costello–Batina Algorithm 8 (ePrint 2015/1060).
fn secp_rcb_add_mixed_with_b3(
  p : ProjectivePointSecp256k1,
  q : AffinePointSecp256k1,
  b3 : @field.FpSecp256k1,
) -> ProjectivePointSecp256k1 {
  let x1 = p.x
  let y1 = p.y
  let z1 = p.z
  let x2 = q.x
  let y2 = q.y

  let mut t0 = x1.mul(x2)
  let mut t1 = y1.mul(y2)
  let mut t3 = x2.add(y2)
  let mut t4 = x1.add(y1)
  t3 = t3.mul(t4)
  t4 = t0.add(t1)
  t3 = t3.sub(t4)
  t4 = y2.mul(z1)
  t4 = t4.add(y1)
  let mut y3 = x2.mul(z1)
  y3 = y3.add(x1)
  let mut x3 = t0.add(t0)
  t0 = x3.add(t0)
  let mut t2 = b3.mul(z1)
  let mut z3 = t1.add(t2)
  t1 = t1.sub(t2)
  y3 = b3.mul(y3)
  x3 = t4.mul(y3)
  t2 = t3.mul(t1)
  x3 = t2.sub(x3)
  y3 = y3.mul(t0)
  t1 = t1.mul(z3)
  y3 = t1.add(y3)
  t0 = t0.mul(t3)
  z3 = z3.mul(t4)
  z3 = z3.add(t0)
  { x: x3, y: y3, z: z3 }
}

///|
/// Complete mixed projective + finite affine addition for `secp256k1` (`a = 0, b3 = 21`).
/// Exact Renes–Costello–Batina Algorithm 8 (ePrint 2015/1060).
/// Type signature strictly requires validated finite `AffinePointSecp256k1` (`Z2 = 1`).
pub fn ProjectivePointSecp256k1::add_mixed(
  self : ProjectivePointSecp256k1,
  other : AffinePointSecp256k1,
) -> ProjectivePointSecp256k1 {
  secp_rcb_add_mixed_with_b3(self, other, secp256k1_b3())
}

///|
/// Parameterized complete homogeneous projective doubling (`a = 0, b3 = 3*b`).
/// Exact Renes–Costello–Batina Algorithm 9 (ePrint 2015/1060).
fn secp_rcb_double_with_b3(
  p : ProjectivePointSecp256k1,
  b3 : @field.FpSecp256k1,
) -> ProjectivePointSecp256k1 {
  let x = p.x
  let y = p.y
  let z = p.z

  let mut t0 = y.sqr()
  let mut z3 = t0.add(t0)
  z3 = z3.add(z3)
  z3 = z3.add(z3)
  let mut t1 = y.mul(z)
  let mut t2 = z.sqr()
  t2 = b3.mul(t2)
  let mut x3 = t2.mul(z3)
  let mut y3 = t0.add(t2)
  z3 = t1.mul(z3)
  t1 = t2.add(t2)
  t2 = t1.add(t2)
  t0 = t0.sub(t2)
  y3 = t0.mul(y3)
  y3 = x3.add(y3)
  t1 = x.mul(y)
  x3 = t0.mul(t1)
  x3 = x3.add(x3)
  { x: x3, y: y3, z: z3 }
}

///|
/// Complete homogeneous projective doubling for `secp256k1` (`a = 0, b3 = 21`).
/// Exact Renes–Costello–Batina Algorithm 9 (ePrint 2015/1060).
pub fn ProjectivePointSecp256k1::double(
  self : ProjectivePointSecp256k1,
) -> ProjectivePointSecp256k1 {
  secp_rcb_double_with_b3(self, secp256k1_b3())
}

// ============================================================================
// Scalar Multiplication & Verification Linear Combination (`ECDSA-007`, `ECDSA-013`)
// ============================================================================

///|
/// Constant-time 16×16 affine Comb base-point multiplication `[k]G` for secret scalars (`ECDSA-007`, Bone 5a).
/// Consumes `SecretScalarSecp256k1` directly via `ct_comb_lookup` (zero raw scalar escape).
/// Uses 12 complete RCB Alg 9 doublings + 64 unconditional 15-entry CT linear scans +
/// 64 complete RCB Alg 8 mixed additions + branchless `fe9_secp_ct_select`: zero secret branches,
/// zero secret array indexing, zero `udiv`/`sdiv`, zero allocations inside the loop.
pub fn scalar_mul_base_ct_secp256k1(
  k : @field.SecretScalarSecp256k1,
) -> ProjectivePointSecp256k1 {
  secp_scalar_mul_base_comb_ct(k)
}

///|
pub fn ProjectivePointSecp256k1::scalar_mul_base_ct(
  k : @field.SecretScalarSecp256k1,
) -> ProjectivePointSecp256k1 {
  scalar_mul_base_ct_secp256k1(k)
}

///|
/// Fast base-point multiplication `[k]G` for public `FnSecp256k1` scalars.
pub fn scalar_mul_base_public_secp256k1(
  k : @field.FnSecp256k1,
) -> ProjectivePointSecp256k1 {
  secp_scalar_mul_base_public_fast(k)
}

///|
pub fn ProjectivePointSecp256k1::scalar_mul_base_public(
  k : @field.FnSecp256k1,
) -> ProjectivePointSecp256k1 {
  scalar_mul_base_public_secp256k1(k)
}

///|
/// Scalar multiplication `[k]Q` for an arbitrary validated `AffinePointSecp256k1`.
pub fn scalar_mul_point_secp256k1(
  k : @field.FnSecp256k1,
  q : AffinePointSecp256k1,
) -> ProjectivePointSecp256k1 {
  verify_linear_comb_secp256k1(@field.FnSecp256k1::zero(), k, q)
}

///|
/// ECDSA verification linear combination `[u1]G + [u2]Q` on `secp256k1` (`ECDSA-013`).
/// Uses 4-way GLV + Joint Straus wNAF in flat `Fe9` Jacobian coordinates with zero inversion.
/// Handles all corner cases (`u1 == 0`, `u2 == 0`, `Q == ±G`, result == O) completely.
pub fn verify_linear_comb_secp256k1(
  u1 : @field.FnSecp256k1,
  u2 : @field.FnSecp256k1,
  q : AffinePointSecp256k1,
) -> ProjectivePointSecp256k1 {
  let ws = SecpWs::new()
  let rx = @field.fe9_secp_zero()
  let ry = @field.fe9_secp_zero()
  let rz = @field.fe9_secp_zero()
  secp_verify_linear_comb_jac(u1, u2, q, rx, ry, rz, ws)
  secp_jac_to_projective(rx, ry, rz, ws)
}
