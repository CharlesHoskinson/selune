///|
/// `secp256k1` base field (`FpSecp256k1`), scalar field (`FnSecp256k1`),
/// guaranteed non-zero scalars (`NonZeroScalarSecp256k1`), and opaque secret
/// scalars (`SecretScalarSecp256k1`) (`ECDSA-002`, `ECDSA-003`, `ECDSA-004`,
/// `CRYPTO-Q2`, `ALG-Q3`, `ALG-Q4`).
///
/// Pure portable MoonBit: zero `/`, zero `%`, zero secret-dependent branches.

///|
/// Base-field element of `secp256k1` (`0 <= inner < p`).
#derive(Debug)
pub struct FpSecp256k1 {
  priv inner : @core.U256
}

///|
/// Scalar-field element of `secp256k1` (`0 <= inner < n`).
#derive(Debug)
pub struct FnSecp256k1 {
  priv inner : @core.U256
}

///|
/// Guaranteed non-zero `secp256k1` scalar (`1 <= inner < n`).
#derive(Debug)
pub struct NonZeroScalarSecp256k1 {
  priv inner : FnSecp256k1
}

///|
/// Opaque secret `secp256k1` scalar (`1 <= inner < n`, `CRYPTO-Q2`).
/// Deliberately omits `Debug`, `Show`, `Eq`, `to_hex_be`, `to_be_bytes`, and `to_u256`.
pub struct SecretScalarSecp256k1 {
  priv inner : @core.U256
}

// ============================================================================
// Total U512 Reducers (`ALG-Q3`, `ALG-F2`)
// ============================================================================

///|
/// Total branchless 3-fold reduction of ANY `U512` (up to `2^512 - 1`) modulo
/// `secp256k1` prime `p = 2^256 - c` where `c = 0x1000003D1`.
///
/// Intermediate bounds:
/// - Fold 1: `hi * c = p_hi * 2^256 + p_lo` with `p_hi <= c - 1`; `t1 = p_hi + s1.carry <= c < 2^33`.
/// - Fold 2: `t1 * c <= c^2 < 2^65` (`t1_c.hi <= 1`); `s2 = s1.value + t1_c`, `s2.carry <= 1`.
/// - Fold 3: if `s2.carry == 1`, `s2.value < t1_c < 2^65`, so `s2.value + c < 2^66 << 2^256` (`s3.carry == 0`).
/// - Final CT subtraction of `p`: `s3.value < 2^256 < 2p` => result strictly in `[0, p - 1]`.
pub fn reduce_u512_mod_p_secp256k1(x : @core.U512) -> FpSecp256k1 {
  // Fold 1: lo + hi * c
  let (p_lo, p_hi) = x.hi.mul_u64(SECP256K1_P_C)
  let s1 = x.lo.adc(p_lo, 0UL)
  let t1 = p_hi + s1.carry

  // Fold 2: s1.value + t1 * c
  let t1_c = @core.mul_wide_u64(t1, SECP256K1_P_C)
  let s2 = s1.value.adc(@core.U256::from_limbs(t1_c.lo, t1_c.hi, 0UL, 0UL), 0UL)

  // Fold 3: fold s2.carry in {0, 1} (guaranteed carry-out == 0)
  let add_c = @core.ct_select_u64(
    @core.Choice::from_bit(s2.carry),
    SECP256K1_P_C,
    0UL,
  )
  let s3 = s2.value.adc(@core.U256::from_u64(add_c), 0UL)

  // Final CT conditional subtraction of p
  { inner: ct_sub_if_ge(s3.value, secp256k1_p()) }
}

///|
/// Total branchless 3-fold reduction of ANY `U512` (up to `2^512 - 1`) modulo
/// `secp256k1` order `n = 2^256 - n_c` where `n_c = 0x14551231950b75fc4402da1732fc9bebf`.
///
/// Intermediate bounds:
/// - Fold 1: `p1 = hi * n_c < 2^385`, `h1 = p1.hi + s1.carry <= n_c < 2^129`.
/// - Fold 2: `p2 = h1 * n_c <= n_c^2 < 1.62 * 2^256 < 2 * 2^256`, so `p2.hi.l0 <= 1`, `c2 = p2.hi.l0 + s2.carry <= 2`.
/// - Fold 3: `c2 * n_c < 2^130`, `s3 = s2.value + c2 * n_c` (`s3.carry <= 1`); folding `s3.carry` yields `s4 < 2^256 < 2n`.
/// - Final 2 CT conditional subtractions of `n` guarantee canonical output in `[0, n - 1]`.
pub fn reduce_u512_mod_n_secp256k1(x : @core.U512) -> FnSecp256k1 {
  let nc = secp256k1_n_c()
  let n = secp256k1_n()

  // Fold 1: lo + hi * n_c
  let p1 = x.hi.mul_wide(nc)
  let s1 = x.lo.adc(p1.lo, 0UL)
  let h1 = p1.hi.adc(@core.U256::from_u64(s1.carry), 0UL)

  // Fold 2: s1.value + h1 * n_c
  let p2 = h1.value.mul_wide(nc)
  let s2 = s1.value.adc(p2.lo, 0UL)
  let c2 = p2.hi.l0 + s2.carry

  // Fold 3: s2.value + c2 * n_c, then fold final 1-bit carry
  let (c2_lo, _c2_hi) = nc.mul_u64(c2)
  let s3 = s2.value.adc(c2_lo, 0UL)
  let extra = @core.ct_select_u256(
    @core.Choice::from_bit(s3.carry),
    nc,
    @core.U256::zero(),
  )
  let s4 = s3.value.adc(extra, 0UL)

  // 2 CT conditional subtractions of n
  let r1 = ct_sub_if_ge(s4.value, n)
  let r2 = ct_sub_if_ge(r1, n)
  { inner: r2 }
}

// ============================================================================
// FpSecp256k1
// ============================================================================

///|
pub fn FpSecp256k1::zero() -> FpSecp256k1 {
  { inner: @core.U256::zero() }
}

///|
pub fn FpSecp256k1::one() -> FpSecp256k1 {
  { inner: @core.U256::one() }
}

///|
pub fn FpSecp256k1::from_u64(v : UInt64) -> FpSecp256k1 {
  { inner: @core.U256::from_u64(v) }
}

///|
/// Construct canonical `FpSecp256k1`, rejecting `v >= p` with `InvalidEncoding`.
pub fn FpSecp256k1::from_u256_checked(
  v : @core.U256,
) -> Result[FpSecp256k1, @crypto_types.ProtocolErrorCode] {
  if @core.ct_lt_u256(v, secp256k1_p()).to_bool() {
    Ok({ inner: v })
  } else {
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
  }
}

///|
/// Decode canonical 32-byte big-endian `FpSecp256k1`, rejecting wrong length or `x >= p`.
pub fn FpSecp256k1::from_be_bytes(
  src : Bytes,
) -> Result[FpSecp256k1, @crypto_types.ProtocolErrorCode] {
  match @core.U256::from_be_bytes(src) {
    Ok(v) => FpSecp256k1::from_u256_checked(v)
    Err(e) => Err(e)
  }
}

///|
pub fn FpSecp256k1::to_u256(self : FpSecp256k1) -> @core.U256 {
  self.inner
}

///|
pub fn FpSecp256k1::to_be_bytes(self : FpSecp256k1) -> Bytes {
  self.inner.to_be_bytes()
}

///|
pub fn FpSecp256k1::to_hex_be(self : FpSecp256k1) -> String {
  self.inner.to_hex_be()
}

///|
pub fn FpSecp256k1::ct_eq(
  self : FpSecp256k1,
  other : FpSecp256k1,
) -> @core.Choice {
  @core.ct_eq_u256(self.inner, other.inner)
}

///|
pub impl Eq for FpSecp256k1 with equal(self, other) {
  self.ct_eq(other).to_bool()
}

///|
pub fn FpSecp256k1::ct_select(
  choice : @core.Choice,
  if_true : FpSecp256k1,
  if_false : FpSecp256k1,
) -> FpSecp256k1 {
  { inner: @core.ct_select_u256(choice, if_true.inner, if_false.inner) }
}

///|
pub fn FpSecp256k1::is_zero_choice(self : FpSecp256k1) -> @core.Choice {
  @core.ct_is_zero_u256(self.inner)
}

///|
pub fn FpSecp256k1::is_odd_choice(self : FpSecp256k1) -> @core.Choice {
  @core.Choice::from_bit(self.inner.l0)
}

///|
pub fn FpSecp256k1::add(self : FpSecp256k1, other : FpSecp256k1) -> FpSecp256k1 {
  { inner: self.inner.add_mod(other.inner, secp256k1_p()) }
}

///|
pub fn FpSecp256k1::sub(self : FpSecp256k1, other : FpSecp256k1) -> FpSecp256k1 {
  { inner: self.inner.sub_mod(other.inner, secp256k1_p()) }
}

///|
pub fn FpSecp256k1::neg(self : FpSecp256k1) -> FpSecp256k1 {
  { inner: @core.U256::zero().sub_mod(self.inner, secp256k1_p()) }
}

///|
pub fn FpSecp256k1::mul(self : FpSecp256k1, other : FpSecp256k1) -> FpSecp256k1 {
  let a = fe9_zero()
  let b = fe9_zero()
  fe9_secp_from_fp(a, self)
  fe9_secp_from_fp(b, other)
  fe9_secp_mul(a, a, b)
  { inner: fe9_to_u256(a) }
}

///|
pub fn FpSecp256k1::sqr(self : FpSecp256k1) -> FpSecp256k1 {
  let a = fe9_zero()
  fe9_secp_from_fp(a, self)
  fe9_secp_sqr(a, a)
  { inner: fe9_to_u256(a) }
}

///|
/// Constant-time Fermat modular inverse `x^(p - 2) mod p` (`ECDSA-004`, `ALG-Q4`).
/// Returns `0` when `self == 0` in constant time.
pub fn FpSecp256k1::inv_ct(self : FpSecp256k1) -> FpSecp256k1 {
  let a = fe9_zero()
  let out = fe9_zero()
  fe9_secp_from_fp(a, self)
  fe9_secp_inv_ct(out, a)
  let res = fe9_secp_to_fp(out)
  fe9_wipe(a)
  fe9_wipe(out)
  res
}

///|
/// Square root `alpha^((p + 1) / 4) mod p`, verified via `y^2 == alpha`.
/// Returns `None` for quadratic non-residues.
pub fn FpSecp256k1::sqrt_opt(self : FpSecp256k1) -> FpSecp256k1? {
  let a = fe9_zero()
  let out = fe9_zero()
  fe9_secp_from_fp(a, self)
  if fe9_secp_sqrt_opt(out, a) {
    Some(fe9_secp_to_fp(out))
  } else {
    None
  }
}

// ============================================================================
// FnSecp256k1
// ============================================================================

///|
pub fn FnSecp256k1::zero() -> FnSecp256k1 {
  { inner: @core.U256::zero() }
}

///|
pub fn FnSecp256k1::one() -> FnSecp256k1 {
  { inner: @core.U256::one() }
}

///|
pub fn FnSecp256k1::from_u64(v : UInt64) -> FnSecp256k1 {
  { inner: @core.U256::from_u64(v) }
}

///|
/// Construct canonical `FnSecp256k1`, rejecting `v >= n` with `InvalidEncoding`.
pub fn FnSecp256k1::from_u256_checked(
  v : @core.U256,
) -> Result[FnSecp256k1, @crypto_types.ProtocolErrorCode] {
  if @core.ct_lt_u256(v, secp256k1_n()).to_bool() {
    Ok({ inner: v })
  } else {
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
  }
}

///|
/// Decode canonical 32-byte big-endian `FnSecp256k1`, rejecting wrong length or `x >= n`.
pub fn FnSecp256k1::from_be_bytes(
  src : Bytes,
) -> Result[FnSecp256k1, @crypto_types.ProtocolErrorCode] {
  match @core.U256::from_be_bytes(src) {
    Ok(v) => FnSecp256k1::from_u256_checked(v)
    Err(e) => Err(e)
  }
}

///|
pub fn FnSecp256k1::to_u256(self : FnSecp256k1) -> @core.U256 {
  self.inner
}

///|
pub fn FnSecp256k1::to_be_bytes(self : FnSecp256k1) -> Bytes {
  self.inner.to_be_bytes()
}

///|
pub fn FnSecp256k1::to_hex_be(self : FnSecp256k1) -> String {
  self.inner.to_hex_be()
}

///|
pub fn FnSecp256k1::ct_eq(
  self : FnSecp256k1,
  other : FnSecp256k1,
) -> @core.Choice {
  @core.ct_eq_u256(self.inner, other.inner)
}

///|
pub impl Eq for FnSecp256k1 with equal(self, other) {
  self.ct_eq(other).to_bool()
}

///|
pub fn FnSecp256k1::ct_select(
  choice : @core.Choice,
  if_true : FnSecp256k1,
  if_false : FnSecp256k1,
) -> FnSecp256k1 {
  { inner: @core.ct_select_u256(choice, if_true.inner, if_false.inner) }
}

///|
pub fn FnSecp256k1::is_zero_choice(self : FnSecp256k1) -> @core.Choice {
  @core.ct_is_zero_u256(self.inner)
}

///|
pub fn FnSecp256k1::is_odd_choice(self : FnSecp256k1) -> @core.Choice {
  @core.Choice::from_bit(self.inner.l0)
}

///|
pub fn FnSecp256k1::add(self : FnSecp256k1, other : FnSecp256k1) -> FnSecp256k1 {
  { inner: self.inner.add_mod(other.inner, secp256k1_n()) }
}

///|
pub fn FnSecp256k1::sub(self : FnSecp256k1, other : FnSecp256k1) -> FnSecp256k1 {
  { inner: self.inner.sub_mod(other.inner, secp256k1_n()) }
}

///|
pub fn FnSecp256k1::neg(self : FnSecp256k1) -> FnSecp256k1 {
  { inner: @core.U256::zero().sub_mod(self.inner, secp256k1_n()) }
}

///|
fn compute_secp_n_m0inv32() -> UInt64 {
  // Exact Hensel lift for `-n^{-1} mod 2^32` (zero `/` or `%`)
  let n0 = k_secp256k1_n.l0 & 0xFFFF_FFFFUL
  let mut inv = 1UL
  for _i = 0; _i < 5; _i = _i + 1 {
    inv = (inv * (2UL - n0 * inv)) & 0xFFFF_FFFFUL
  }
  (0UL - inv) & 0xFFFF_FFFFUL
}

///|
let k_secp256k1_n_m0inv : UInt64 = compute_secp_n_m0inv32()

///|
let k_secp256k1_n_mont_r2 : @core.U256 = reduce_u512_mod_n_secp256k1(
  k_secp256k1_n_c.square_wide(),
).inner

///|
pub fn FnSecp256k1::mul(self : FnSecp256k1, other : FnSecp256k1) -> FnSecp256k1 {
  // Zero-alloc 8×32 CIOS: mont_mul(mont_mul(a, b), r2) = a * b * R^{-1} * R^2 * R^{-1} = a * b mod n
  let t = mont_mul_u256(self.inner, other.inner, k_secp256k1_n, k_secp256k1_n_m0inv)
  { inner: mont_mul_u256(t, k_secp256k1_n_mont_r2, k_secp256k1_n, k_secp256k1_n_m0inv) }
}

///|
pub fn FnSecp256k1::sqr(self : FnSecp256k1) -> FnSecp256k1 {
  self.mul(self)
}

///|
fn eval_chain_fn_secp256k1(
  x : FnSecp256k1,
  chain : AdditionChain,
) -> FnSecp256k1 {
  // Enter Montgomery form ONCE, run pinned chain with zero-alloc CIOS, exit ONCE!
  let n = k_secp256k1_n
  let m0inv = k_secp256k1_n_m0inv
  let slots = FixedArray::make(18, @core.U256::zero())
  slots[0] = mont_from_normal(x.inner, k_secp256k1_n_mont_r2, n, m0inv)
  for op in chain.ops {
    match op {
      Sqr(dst, src, count) => {
        let mut acc = slots[src]
        for _i = 0; _i < count; _i = _i + 1 {
          acc = mont_mul_u256(acc, acc, n, m0inv)
        }
        slots[dst] = acc
      }
      Mul(dst, lhs, rhs) =>
        slots[dst] = mont_mul_u256(slots[lhs], slots[rhs], n, m0inv)
    }
  }
  { inner: mont_to_normal(slots[chain.out_slot], n, m0inv) }
}

///|
/// Constant-time Fermat modular inverse `x^(n - 2) mod n` (`ECDSA-004`, `ALG-Q4`).
/// Returns `0` when `self == 0` in constant time.
pub fn FnSecp256k1::inv_ct(self : FnSecp256k1) -> FnSecp256k1 {
  eval_chain_fn_secp256k1(self, secp256k1_n_inv_chain())
}

///|
pub fn FnSecp256k1::to_nonzero(self : FnSecp256k1) -> NonZeroScalarSecp256k1? {
  NonZeroScalarSecp256k1::from_fn(self)
}

// ============================================================================
// NonZeroScalarSecp256k1 & SecretScalarSecp256k1
// ============================================================================

///|
pub fn NonZeroScalarSecp256k1::from_fn(
  x : FnSecp256k1,
) -> NonZeroScalarSecp256k1? {
  if x.is_zero_choice().to_bool() {
    None
  } else {
    Some({ inner: x })
  }
}

///|
pub fn NonZeroScalarSecp256k1::from_u256_checked(
  v : @core.U256,
) -> Result[NonZeroScalarSecp256k1, @crypto_types.ProtocolErrorCode] {
  match FnSecp256k1::from_u256_checked(v) {
    Ok(f) =>
      match NonZeroScalarSecp256k1::from_fn(f) {
        Some(nz) => Ok(nz)
        None => Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
      }
    Err(e) => Err(e)
  }
}

///|
pub fn NonZeroScalarSecp256k1::from_be_bytes(
  src : Bytes,
) -> Result[NonZeroScalarSecp256k1, @crypto_types.ProtocolErrorCode] {
  match @core.U256::from_be_bytes(src) {
    Ok(v) => NonZeroScalarSecp256k1::from_u256_checked(v)
    Err(e) => Err(e)
  }
}

///|
pub fn NonZeroScalarSecp256k1::to_fn(
  self : NonZeroScalarSecp256k1,
) -> FnSecp256k1 {
  self.inner
}

///|
pub fn NonZeroScalarSecp256k1::to_u256(
  self : NonZeroScalarSecp256k1,
) -> @core.U256 {
  self.inner.to_u256()
}

///|
pub fn NonZeroScalarSecp256k1::to_be_bytes(
  self : NonZeroScalarSecp256k1,
) -> Bytes {
  self.inner.to_be_bytes()
}

///|
pub fn NonZeroScalarSecp256k1::to_hex_be(
  self : NonZeroScalarSecp256k1,
) -> String {
  self.inner.to_hex_be()
}

///|
pub fn NonZeroScalarSecp256k1::ct_eq(
  self : NonZeroScalarSecp256k1,
  other : NonZeroScalarSecp256k1,
) -> @core.Choice {
  self.inner.ct_eq(other.inner)
}

///|
pub impl Eq for NonZeroScalarSecp256k1 with equal(self, other) {
  self.ct_eq(other).to_bool()
}

///|
pub fn NonZeroScalarSecp256k1::ct_select(
  choice : @core.Choice,
  if_true : NonZeroScalarSecp256k1,
  if_false : NonZeroScalarSecp256k1,
) -> NonZeroScalarSecp256k1 {
  { inner: FnSecp256k1::ct_select(choice, if_true.inner, if_false.inner) }
}

///|
pub fn NonZeroScalarSecp256k1::neg(
  self : NonZeroScalarSecp256k1,
) -> NonZeroScalarSecp256k1 {
  // Since `1 <= self < n`, `1 <= n - self < n` is guaranteed non-zero.
  { inner: self.inner.neg() }
}

///|
pub fn NonZeroScalarSecp256k1::mul(
  self : NonZeroScalarSecp256k1,
  other : NonZeroScalarSecp256k1,
) -> NonZeroScalarSecp256k1 {
  // Since `n` is prime, the product of two non-zero elements in F_n is non-zero.
  { inner: self.inner.mul(other.inner) }
}

///|
/// Constant-time modular inverse guaranteed non-zero (`1 <= x^{-1} < n`).
pub fn NonZeroScalarSecp256k1::inv(
  self : NonZeroScalarSecp256k1,
) -> NonZeroScalarSecp256k1 {
  { inner: self.inner.inv_ct() }
}

///|
/// Fast public modular inverse `x^{-1} mod n` via pure-portable Binary Extended GCD
/// (zero `/` or `%`, zero intermediate allocations).
/// SECURITY: Public verification inputs ONLY (e.g. ECDSA signature `s`), NEVER secret `k` or `d`.
pub fn NonZeroScalarSecp256k1::inv_public(
  self : NonZeroScalarSecp256k1,
) -> NonZeroScalarSecp256k1 {
  { inner: { inner: inv_mod_odd_u256_public(self.inner.inner, k_secp256k1_n) } }
}

///|
/// Construct opaque `SecretScalarSecp256k1` from 32-byte big-endian secret (`1 <= d < n`).
pub fn SecretScalarSecp256k1::from_be_bytes(
  src : Bytes,
) -> Result[SecretScalarSecp256k1, @crypto_types.ProtocolErrorCode] {
  match NonZeroScalarSecp256k1::from_be_bytes(src) {
    Ok(nz) => Ok({ inner: nz.to_u256() })
    Err(e) => Err(e)
  }
}

///|
/// Construct opaque `SecretScalarSecp256k1` from a validated `NonZeroScalarSecp256k1`.
pub fn SecretScalarSecp256k1::from_nonzero(
  s : NonZeroScalarSecp256k1,
) -> SecretScalarSecp256k1 {
  { inner: s.to_u256() }
}

///|
/// Explicit boundary conversion into `NonZeroScalarSecp256k1` for signing core only.
pub fn SecretScalarSecp256k1::to_nonzero_for_signing(
  self : SecretScalarSecp256k1,
) -> NonZeroScalarSecp256k1 {
  { inner: { inner: self.inner } }
}

///|
/// Constant-time equality over secret scalars returning `@core.Choice` only.
pub fn SecretScalarSecp256k1::ct_eq(
  self : SecretScalarSecp256k1,
  other : SecretScalarSecp256k1,
) -> @core.Choice {
  @core.ct_eq_u256(self.inner, other.inner)
}

///|
/// Constant-time selection over secret scalars.
pub fn SecretScalarSecp256k1::ct_select(
  choice : @core.Choice,
  if_true : SecretScalarSecp256k1,
  if_false : SecretScalarSecp256k1,
) -> SecretScalarSecp256k1 {
  { inner: @core.ct_select_u256(choice, if_true.inner, if_false.inner) }
}

// ============================================================================
// Named Crossings & ECDSA Scalar Helpers (`ECDSA-002`, `ECDSA-010`, `ECDSA-013`)
// ============================================================================

///|
/// Named crossing `Fp -> Fn` for `secp256k1` (`x_R mod n`).
/// Exact via single branchless conditional subtraction because `n < p < 2n`.
pub fn fp_to_fn_secp256k1(x : FpSecp256k1) -> FnSecp256k1 {
  { inner: ct_sub_if_ge(x.inner, secp256k1_n()) }
}

///|
/// RFC 6979 `bits2int(digest) mod n` for 256-bit SHA-256 digests on `secp256k1`.
/// Exact via single branchless conditional subtraction because `2^256 < 2n`.
pub fn bits2int_mod_n_secp256k1(digest : @crypto_types.Digest32) -> FnSecp256k1 {
  let z = @core.U256::from_digest32_be(digest)
  { inner: ct_sub_if_ge(z, secp256k1_n()) }
}

///|
/// Constant-time predicate `s <= floor(n / 2)` for `secp256k1` (`ECDSA-010`).
pub fn is_low_s_choice_secp256k1(s : NonZeroScalarSecp256k1) -> @core.Choice {
  // `s <= half_n` iff `!(half_n < s)`
  @core.ct_lt_u256(secp256k1_half_n(), s.to_u256()).not()
}

///|
/// Public low-S check `1 <= s <= floor(n / 2)` for `secp256k1`.
pub fn is_low_s_secp256k1(s : NonZeroScalarSecp256k1) -> Bool {
  is_low_s_choice_secp256k1(s).to_bool()
}

///|
/// Branchless low-S normalization for `secp256k1` (`ECDSA-010`).
/// Returns `(s_low, was_high)` where `1 <= s_low <= floor(n / 2)`.
pub fn normalize_low_s_secp256k1(
  s : NonZeroScalarSecp256k1,
) -> (NonZeroScalarSecp256k1, Bool) {
  let is_high = @core.ct_lt_u256(secp256k1_half_n(), s.to_u256())
  let negated = s.neg()
  let norm = NonZeroScalarSecp256k1::ct_select(is_high, negated, s)
  (norm, is_high.to_bool())
}
