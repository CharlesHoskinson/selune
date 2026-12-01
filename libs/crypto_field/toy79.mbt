///|
/// Prime fields `Fp79` (`p = 79`) and `Fn67` (`n = 67`, `half_n = 33`) for the
/// pedagogical exhaustive-test curve `E(F_79): y^2 = x^3 + 7` (`curve-params.json`,
/// `ECDSA-001`, `ECDSA-002`, `ALG-Q1`).
///
/// Implemented with zero `/` and zero `%` using branchless shift-and-subtract
/// modular reduction and fixed-sequence Fermat exponentiation.

///|
pub const TOY79_P : UInt64 = 79UL

///|
pub const TOY67_N : UInt64 = 67UL

///|
pub const TOY67_HALF_N : UInt64 = 33UL

///|
/// Branchless reduction of `0 <= x < 128 * m` modulo small modulus `m` (zero `/` or `%`).
/// For `m = 79` or `m = 67`, `128 * 67 = 8576 > 78 * 78 = 6084`, covering all pairwise products.
fn ct_mod_small_u64(x : UInt64, m : UInt64) -> UInt64 {
  let mut r = x
  for shift = 6; shift >= 0; shift = shift - 1 {
    let shifted = m << shift
    let d = @core.sbb_u64(r, shifted, 0UL)
    let ge = @core.Choice::from_bit(d.borrow).not()
    r = @core.ct_select_u64(ge, d.value, r)
  }
  r
}

///|
/// Base-field element of `F_79` (`0 <= inner < 79`).
#derive(Debug)
pub struct Fp79 {
  priv inner : UInt64
}

///|
/// Scalar-field element of `F_67` (`0 <= inner < 67`).
#derive(Debug)
pub struct Fn67 {
  priv inner : UInt64
}

///|
/// Guaranteed non-zero scalar of `F_67` (`1 <= inner < 67`).
#derive(Debug)
pub struct NonZeroScalar67 {
  priv inner : Fn67
}

// ============================================================================
// Fp79
// ============================================================================

///|
pub fn Fp79::zero() -> Fp79 {
  { inner: 0UL }
}

///|
pub fn Fp79::one() -> Fp79 {
  { inner: 1UL }
}

///|
pub fn Fp79::from_u64_checked(
  v : UInt64,
) -> Result[Fp79, @crypto_types.ProtocolErrorCode] {
  if @core.ct_lt_u64(v, TOY79_P).to_bool() {
    Ok({ inner: v })
  } else {
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
  }
}

///|
pub fn Fp79::from_int_checked(
  v : Int,
) -> Result[Fp79, @crypto_types.ProtocolErrorCode] {
  if v >= 0 && v < 79 {
    Ok({ inner: v.to_uint64() })
  } else {
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
  }
}

///|
pub fn Fp79::to_u64(self : Fp79) -> UInt64 {
  self.inner
}

///|
pub fn Fp79::to_int(self : Fp79) -> Int {
  self.inner.to_int()
}

///|
pub fn Fp79::ct_eq(self : Fp79, other : Fp79) -> @core.Choice {
  @core.ct_eq_u64(self.inner, other.inner)
}

///|
pub impl Eq for Fp79 with equal(self, other) {
  self.ct_eq(other).to_bool()
}

///|
pub fn Fp79::ct_select(
  choice : @core.Choice,
  if_true : Fp79,
  if_false : Fp79,
) -> Fp79 {
  { inner: @core.ct_select_u64(choice, if_true.inner, if_false.inner) }
}

///|
pub fn Fp79::is_zero_choice(self : Fp79) -> @core.Choice {
  @core.ct_is_zero_u64(self.inner)
}

///|
pub fn Fp79::is_odd_choice(self : Fp79) -> @core.Choice {
  @core.Choice::from_bit(self.inner)
}

///|
pub fn Fp79::add(self : Fp79, other : Fp79) -> Fp79 {
  let sum = self.inner + other.inner
  let d = @core.sbb_u64(sum, TOY79_P, 0UL)
  let ge = @core.Choice::from_bit(d.borrow).not()
  { inner: @core.ct_select_u64(ge, d.value, sum) }
}

///|
pub fn Fp79::sub(self : Fp79, other : Fp79) -> Fp79 {
  let d = @core.sbb_u64(self.inner, other.inner, 0UL)
  let adj = d.value + TOY79_P
  { inner: @core.ct_select_u64(@core.Choice::from_bit(d.borrow), adj, d.value) }
}

///|
pub fn Fp79::neg(self : Fp79) -> Fp79 {
  Fp79::zero().sub(self)
}

///|
pub fn Fp79::mul(self : Fp79, other : Fp79) -> Fp79 {
  { inner: ct_mod_small_u64(self.inner * other.inner, TOY79_P) }
}

///|
pub fn Fp79::sqr(self : Fp79) -> Fp79 {
  self.mul(self)
}

///|
/// Constant-time Fermat inverse `x^77 mod 79` (`77 = 64 + 8 + 4 + 1`).
/// Returns `0` on `0` in constant time.
pub fn Fp79::inv_ct(self : Fp79) -> Fp79 {
  let x2 = self.sqr()
  let x4 = x2.sqr()
  let x8 = x4.sqr()
  let x12 = x8.mul(x4)
  let x13 = x12.mul(self)
  let x16 = x8.sqr()
  let x32 = x16.sqr()
  let x64 = x32.sqr()
  x64.mul(x13)
}

///|
/// Square root `alpha^((79 + 1) / 4) = alpha^20 mod 79`, verified via `y^2 == alpha`.
pub fn Fp79::sqrt_opt(self : Fp79) -> Fp79? {
  // 20 = 16 + 4
  let x2 = self.sqr()
  let x4 = x2.sqr()
  let x8 = x4.sqr()
  let x16 = x8.sqr()
  let y = x16.mul(x4)
  if y.sqr().ct_eq(self).to_bool() {
    Some(y)
  } else {
    None
  }
}

// ============================================================================
// Fn67 & NonZeroScalar67
// ============================================================================

///|
pub fn Fn67::zero() -> Fn67 {
  { inner: 0UL }
}

///|
pub fn Fn67::one() -> Fn67 {
  { inner: 1UL }
}

///|
pub fn Fn67::from_u64_checked(
  v : UInt64,
) -> Result[Fn67, @crypto_types.ProtocolErrorCode] {
  if @core.ct_lt_u64(v, TOY67_N).to_bool() {
    Ok({ inner: v })
  } else {
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
  }
}

///|
pub fn Fn67::from_int_checked(
  v : Int,
) -> Result[Fn67, @crypto_types.ProtocolErrorCode] {
  if v >= 0 && v < 67 {
    Ok({ inner: v.to_uint64() })
  } else {
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
  }
}

///|
pub fn Fn67::to_u64(self : Fn67) -> UInt64 {
  self.inner
}

///|
pub fn Fn67::to_int(self : Fn67) -> Int {
  self.inner.to_int()
}

///|
pub fn Fn67::ct_eq(self : Fn67, other : Fn67) -> @core.Choice {
  @core.ct_eq_u64(self.inner, other.inner)
}

///|
pub impl Eq for Fn67 with equal(self, other) {
  self.ct_eq(other).to_bool()
}

///|
pub fn Fn67::ct_select(
  choice : @core.Choice,
  if_true : Fn67,
  if_false : Fn67,
) -> Fn67 {
  { inner: @core.ct_select_u64(choice, if_true.inner, if_false.inner) }
}

///|
pub fn Fn67::is_zero_choice(self : Fn67) -> @core.Choice {
  @core.ct_is_zero_u64(self.inner)
}

///|
pub fn Fn67::is_odd_choice(self : Fn67) -> @core.Choice {
  @core.Choice::from_bit(self.inner)
}

///|
pub fn Fn67::add(self : Fn67, other : Fn67) -> Fn67 {
  let sum = self.inner + other.inner
  let d = @core.sbb_u64(sum, TOY67_N, 0UL)
  let ge = @core.Choice::from_bit(d.borrow).not()
  { inner: @core.ct_select_u64(ge, d.value, sum) }
}

///|
pub fn Fn67::sub(self : Fn67, other : Fn67) -> Fn67 {
  let d = @core.sbb_u64(self.inner, other.inner, 0UL)
  let adj = d.value + TOY67_N
  { inner: @core.ct_select_u64(@core.Choice::from_bit(d.borrow), adj, d.value) }
}

///|
pub fn Fn67::neg(self : Fn67) -> Fn67 {
  Fn67::zero().sub(self)
}

///|
pub fn Fn67::mul(self : Fn67, other : Fn67) -> Fn67 {
  { inner: ct_mod_small_u64(self.inner * other.inner, TOY67_N) }
}

///|
pub fn Fn67::sqr(self : Fn67) -> Fn67 {
  self.mul(self)
}

///|
/// Constant-time Fermat inverse `x^65 mod 67` (`65 = 64 + 1`).
/// Returns `0` on `0` in constant time.
pub fn Fn67::inv_ct(self : Fn67) -> Fn67 {
  let x2 = self.sqr()
  let x4 = x2.sqr()
  let x8 = x4.sqr()
  let x16 = x8.sqr()
  let x32 = x16.sqr()
  let x64 = x32.sqr()
  x64.mul(self)
}

///|
pub fn Fn67::to_nonzero(self : Fn67) -> NonZeroScalar67? {
  NonZeroScalar67::from_fn(self)
}

///|
pub fn NonZeroScalar67::from_fn(x : Fn67) -> NonZeroScalar67? {
  if x.is_zero_choice().to_bool() {
    None
  } else {
    Some({ inner: x })
  }
}

///|
pub fn NonZeroScalar67::from_u64_checked(
  v : UInt64,
) -> Result[NonZeroScalar67, @crypto_types.ProtocolErrorCode] {
  match Fn67::from_u64_checked(v) {
    Ok(f) =>
      match NonZeroScalar67::from_fn(f) {
        Some(nz) => Ok(nz)
        None => Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
      }
    Err(e) => Err(e)
  }
}

///|
pub fn NonZeroScalar67::to_fn(self : NonZeroScalar67) -> Fn67 {
  self.inner
}

///|
pub fn NonZeroScalar67::to_u64(self : NonZeroScalar67) -> UInt64 {
  self.inner.to_u64()
}

///|
pub fn NonZeroScalar67::ct_eq(
  self : NonZeroScalar67,
  other : NonZeroScalar67,
) -> @core.Choice {
  self.inner.ct_eq(other.inner)
}

///|
pub impl Eq for NonZeroScalar67 with equal(self, other) {
  self.ct_eq(other).to_bool()
}

///|
pub fn NonZeroScalar67::ct_select(
  choice : @core.Choice,
  if_true : NonZeroScalar67,
  if_false : NonZeroScalar67,
) -> NonZeroScalar67 {
  { inner: Fn67::ct_select(choice, if_true.inner, if_false.inner) }
}

///|
pub fn NonZeroScalar67::neg(self : NonZeroScalar67) -> NonZeroScalar67 {
  { inner: self.inner.neg() }
}

///|
pub fn NonZeroScalar67::mul(
  self : NonZeroScalar67,
  other : NonZeroScalar67,
) -> NonZeroScalar67 {
  { inner: self.inner.mul(other.inner) }
}

///|
pub fn NonZeroScalar67::inv(self : NonZeroScalar67) -> NonZeroScalar67 {
  { inner: self.inner.inv_ct() }
}

///|
/// Named crossing `Fp79 -> Fn67` (`x_R mod 67`, explicitly reducing `67 <= x < 79`).
pub fn fp79_to_fn67(x : Fp79) -> Fn67 {
  let d = @core.sbb_u64(x.inner, TOY67_N, 0UL)
  let ge = @core.Choice::from_bit(d.borrow).not()
  { inner: @core.ct_select_u64(ge, d.value, x.inner) }
}

///|
/// Toy curve `bits2int` (`curve-params.json`): leftmost 7 bits of first digest byte,
/// conditionally subtracted by 67 if `>= 67` (`0 <= top7 < 128 < 2 * 67`).
pub fn bits2int_7bit_mod_67(first_byte : Byte) -> Fn67 {
  let top7 = (first_byte.to_uint64() >> 1) & 0x7FUL
  let d = @core.sbb_u64(top7, TOY67_N, 0UL)
  let ge = @core.Choice::from_bit(d.borrow).not()
  { inner: @core.ct_select_u64(ge, d.value, top7) }
}

///|
pub fn is_low_s_fn67(s : NonZeroScalar67) -> Bool {
  @core.ct_lt_u64(TOY67_HALF_N, s.to_u64()).not().to_bool()
}

///|
pub fn normalize_low_s_fn67(s : NonZeroScalar67) -> (NonZeroScalar67, Bool) {
  let is_high = @core.ct_lt_u64(TOY67_HALF_N, s.to_u64())
  let norm = NonZeroScalar67::ct_select(is_high, s.neg(), s)
  (norm, is_high.to_bool())
}
