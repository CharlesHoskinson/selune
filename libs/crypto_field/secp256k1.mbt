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
/// Implements redacted `Debug` and `Show` (`CAG-22` / `D5`) so scalar material cannot leak via logs.
pub struct FnSecp256k1 {
  priv inner : @core.U256
}

///|
pub impl @debug.Debug for FnSecp256k1 with to_repr(_self) {
  @debug.Repr::ctor("FnSecp256k1", [(None, @debug.Repr::string("<redacted>"))])
}

///|
pub impl Show for FnSecp256k1 with output(_self, logger) {
  logger.write_string("<redacted>")
}

///|
/// Guaranteed non-zero `secp256k1` scalar (`1 <= inner < n`).
/// Implements redacted `Debug` and `Show` (`CAG-22` / `D5`) so scalar material cannot leak via logs.
pub struct NonZeroScalarSecp256k1 {
  priv inner : FnSecp256k1
}

///|
pub impl @debug.Debug for NonZeroScalarSecp256k1 with to_repr(_self) {
  @debug.Repr::ctor("NonZeroScalarSecp256k1", [
    (None, @debug.Repr::string("<redacted>")),
  ])
}

///|
pub impl Show for NonZeroScalarSecp256k1 with output(_self, logger) {
  logger.write_string("<redacted>")
}

///|
/// Canonical low-S `secp256k1` scalar (`1 <= inner <= floor(n / 2)`, `ECDSA-010`, Bone 4a).
/// Represents the split quotient `Q = F_n^* / C_2` via the canonical section `j : Q -> F_n^*`.
/// Private backing guarantees only `from_nonzero_checked`, `from_u256_checked`, `from_be_bytes`,
/// or `normalize_low_s_typed_secp256k1` can construct a value, enforcing `q ∘ j = id` in the types.
#derive(Debug)
pub struct LowSScalarSecp256k1 {
  priv inner : NonZeroScalarSecp256k1
}

///|
/// Opaque secret `secp256k1` scalar (`1 <= inner < n`, `CRYPTO-Q2`, Bone 5a).
/// Deliberately omits `Debug`, `Show`, `Eq`, `to_hex_be`, `to_be_bytes`, `to_u256`,
/// and `inv_public`; exposes constant-time secret operations only.
pub struct SecretScalarSecp256k1 {
  priv inner : @core.U256
}

///|
/// Opaque secret `secp256k1` scalar residue (`0 <= inner < n`, may be zero, Bone 5a).
/// Output of `ct_add_mod_n` on secret operands; supports masked zero check (`is_zero_choice`)
/// and constant-time secret multiplication without exposing `Debug`, `Show`, `Eq`, `to_u256`,
/// `to_be_bytes`, `to_hex_be`, or `inv_public`.
pub struct SecretResidueSecp256k1 {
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
/// - Since `s4 < 2^256 < 2n`, the first CT conditional subtraction of `n` already guarantees
///   canonical output in `[0, n - 1]`; the second subtraction is an idempotent defensive guard.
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

  // Since s4 < 2^256 < 2n, r1 is already in [0, n - 1]; r2 is an idempotent defensive guard.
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
/// Explicit domain erasure: export canonical `FpSecp256k1` integer in `[0, p - 1]`.
/// For ECDSA `x_R mod n` reduction, prefer the named crossing `fp_to_fn_secp256k1`.
pub fn FpSecp256k1::to_u256(self : FpSecp256k1) -> @core.U256 {
  self.inner
}

///|
/// Explicit domain erasure: serialize canonical `FpSecp256k1` as 32 big-endian bytes.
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
  let a = fe9_secp_zero()
  let b = fe9_secp_zero()
  fe9_secp_from_fp(a, self)
  fe9_secp_from_fp(b, other)
  fe9_secp_mul(a, a, b)
  { inner: fe9_secp_to_u256(a) }
}

///|
pub fn FpSecp256k1::sqr(self : FpSecp256k1) -> FpSecp256k1 {
  let a = fe9_secp_zero()
  fe9_secp_from_fp(a, self)
  fe9_secp_sqr(a, a)
  { inner: fe9_secp_to_u256(a) }
}

///|
/// Checked constant-time modular inverse over `FpSecp256k1` returning
/// `(inv, valid_choice)` (`SFC-022`):
/// - `0 -> (0, Choice::true_())` (legitimate zero convention)
/// - converged nonzero `x -> (x^{-1}, Choice::true_())`
/// - non-convergent/faulted -> `(0, Choice::false_())` (explicit failure distinct from `0 -> 0`).
pub fn FpSecp256k1::inv_ct_checked(
  self : FpSecp256k1,
) -> (FpSecp256k1, @core.Choice) {
  let a = fe9_secp_zero()
  let out = fe9_secp_zero()
  fe9_secp_from_fp(a, self)
  let valid_mask = safegcd30_fe9_secp_inv_ct_checked(out.limbs, a.limbs)
  let raw = fe9_secp_to_fp(out)
  fe9_secp_wipe(a)
  fe9_secp_wipe(out)
  let m = sg30_valid_mask_to_u64(valid_mask)
  let masked : @core.U256 = {
    l0: raw.inner.l0 & m,
    l1: raw.inner.l1 & m,
    l2: raw.inner.l2 & m,
    l3: raw.inner.l3 & m,
  }
  ({ inner: masked }, sg30_valid_mask_to_choice(valid_mask))
}

///|
/// Constant-time modular inverse `x^{-1} mod p` via 30-bit Bernstein-Yang SafeGCD
/// (`ECDSA-004`, `ALG-Q4`). Returns `0` when `self == 0` in constant time; masks
/// any unverified result to `0` branchlessly (`SFC-022`).
pub fn FpSecp256k1::inv_ct(self : FpSecp256k1) -> FpSecp256k1 {
  let (res, _valid_choice) = self.inv_ct_checked()
  res
}

///|
/// Square root `alpha^((p + 1) / 4) mod p`, verified via `y^2 == alpha`.
/// Returns `None` for quadratic non-residues.
pub fn FpSecp256k1::sqrt_opt(self : FpSecp256k1) -> FpSecp256k1? {
  let a = fe9_secp_zero()
  let out = fe9_secp_zero()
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
fn compute_secp_n_m0inv64() -> UInt64 {
  // Exact 64-bit Hensel lift for `-n^{-1} mod 2^64` matching `UInt64` (zero `/` or `%`).
  // 6 Newton-Hensel steps double precision 1 -> 2 -> 4 -> 8 -> 16 -> 32 -> 64 bits.
  let n0 = k_secp256k1_n.l0
  let mut inv = 1UL
  for _i = 0; _i < 6; _i = _i + 1 {
    inv = inv * (2UL - n0 * inv)
  }
  0UL - inv
}

///|
let k_secp256k1_n_m0inv : UInt64 = compute_secp_n_m0inv64()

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
/// Package-private checked constant-time modular inverse over `FnSecp256k1`
/// returning `(inv, valid_mask)` (`SFC-022`):
/// `valid_mask == -1` iff verified (`0 -> (0, -1)`), `0` iff faulted (`(0, 0)`).
fn FnSecp256k1::inv_ct_checked(self : FnSecp256k1) -> (FnSecp256k1, Int) {
  let (inv, valid_mask) = safegcd30_secp_n_inv_ct(self.inner)
  ({ inner: inv }, valid_mask)
}

///|
/// Constant-time modular inverse `x^{-1} mod n` via 30-bit Bernstein-Yang SafeGCD
/// (`divsteps_30`, fixed 600 steps, zero secret branches/indexing, `ECDSA-004`).
/// Returns `0` when `self == 0` in constant time.
pub fn FnSecp256k1::inv_ct(self : FnSecp256k1) -> FnSecp256k1 {
  let (res, _valid_mask) = self.inv_ct_checked()
  res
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
/// Fast public modular inverse `x^{-1} mod n` via pure-portable 30-bit Bernstein-Yang SafeGCD
/// (zero `/` or `%`).
/// SECURITY: Public verification inputs ONLY (e.g. ECDSA signature `s`), NEVER secret `k` or `d`.
#internal(vartime, "variable-time inversion; allowed only for public verification")
pub fn NonZeroScalarSecp256k1::inv_public(
  self : NonZeroScalarSecp256k1,
) -> NonZeroScalarSecp256k1 {
  { inner: { inner: safegcd30_secp_n_inv_public(self.inner.inner) } }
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
/// Package-private checked constant-time modular inverse returning BOTH the masked
/// inverse AND the `SFC-022` convergence validity mask (`-1` iff verified, `0` iff faulted).
fn SecretScalarSecp256k1::ct_inv_checked(
  self : SecretScalarSecp256k1,
) -> (SecretScalarSecp256k1, Int) {
  let (inv, valid_mask) = safegcd30_secp_n_inv_ct(self.inner)
  ({ inner: inv }, valid_mask)
}

///|
/// Constant-time modular inverse `self^{-1} mod n` directly on `SecretScalarSecp256k1` (Bone 5a).
/// Uses constant-time 30-bit Bernstein-Yang SafeGCD ONLY — NEVER `inv_public`.
pub fn SecretScalarSecp256k1::ct_inv(
  self : SecretScalarSecp256k1,
) -> SecretScalarSecp256k1 {
  let (inv, _valid_mask) = safegcd30_secp_n_inv_ct(self.inner)
  { inner: inv }
}

///|
/// Constant-time scalar multiplication `self * other mod n` keeping the result
/// strictly inside `SecretScalarSecp256k1` (Bone 5a). Since `1 <= self, other < n`
/// and `n` is prime, the product is guaranteed non-zero.
pub fn SecretScalarSecp256k1::ct_mul_mod_n(
  self : SecretScalarSecp256k1,
  other : NonZeroScalarSecp256k1,
) -> SecretScalarSecp256k1 {
  let prod = ({ inner: self.inner } : FnSecp256k1).mul(other.inner)
  { inner: prod.inner }
}

///|
/// Constant-time secret-by-secret modular multiplication `self * other mod n`
/// staying inside `SecretScalarSecp256k1` (Bone 5a).
pub fn SecretScalarSecp256k1::ct_mul_secret(
  self : SecretScalarSecp256k1,
  other : SecretScalarSecp256k1,
) -> SecretScalarSecp256k1 {
  let prod = ({ inner: self.inner } : FnSecp256k1).mul({ inner: other.inner })
  { inner: prod.inner }
}

///|
/// Constant-time modular addition `self + other mod n` returning an opaque
/// `SecretResidueSecp256k1` (Bone 5a). Because modular addition can yield `0`,
/// the result is represented as a secret residue with a masked zero check rather
/// than an unchecked nonzero scalar.
pub fn SecretScalarSecp256k1::ct_add_mod_n(
  self : SecretScalarSecp256k1,
  other : FnSecp256k1,
) -> SecretResidueSecp256k1 {
  { inner: self.inner.add_mod(other.inner, k_secp256k1_n) }
}

///|
/// Constant-time masked zero check on `SecretResidueSecp256k1` returning `@core.Choice`.
pub fn SecretResidueSecp256k1::is_zero_choice(
  self : SecretResidueSecp256k1,
) -> @core.Choice {
  @core.ct_is_zero_u256(self.inner)
}

///|
/// Constant-time equality over secret residues returning `@core.Choice` only.
pub fn SecretResidueSecp256k1::ct_eq(
  self : SecretResidueSecp256k1,
  other : SecretResidueSecp256k1,
) -> @core.Choice {
  @core.ct_eq_u256(self.inner, other.inner)
}

///|
/// Constant-time selection over secret residues.
pub fn SecretResidueSecp256k1::ct_select(
  choice : @core.Choice,
  if_true : SecretResidueSecp256k1,
  if_false : SecretResidueSecp256k1,
) -> SecretResidueSecp256k1 {
  { inner: @core.ct_select_u256(choice, if_true.inner, if_false.inner) }
}

///|
/// Constant-time modular addition `self + other mod n` on secret residues.
pub fn SecretResidueSecp256k1::ct_add_mod_n(
  self : SecretResidueSecp256k1,
  other : FnSecp256k1,
) -> SecretResidueSecp256k1 {
  { inner: self.inner.add_mod(other.inner, k_secp256k1_n) }
}

///|
/// Constant-time multiplication of a secret residue by a secret scalar modulo `n`.
pub fn SecretResidueSecp256k1::ct_mul_secret(
  self : SecretResidueSecp256k1,
  other : SecretScalarSecp256k1,
) -> SecretResidueSecp256k1 {
  let prod = ({ inner: self.inner } : FnSecp256k1).mul({ inner: other.inner })
  { inner: prod.inner }
}

///|
/// Checked promotion from a non-zero `SecretResidueSecp256k1` to `SecretScalarSecp256k1`.
/// Returns `None` iff the masked zero check reports zero.
pub fn SecretResidueSecp256k1::ct_to_secret_scalar(
  self : SecretResidueSecp256k1,
) -> SecretScalarSecp256k1? {
  if self.is_zero_choice().to_bool() {
    None
  } else {
    Some({ inner: self.inner })
  }
}

///|
/// Package-private checked signing core folding BOTH `s != 0` AND the `SFC-022`
/// SafeGCD30 convergence `inv_valid_mask` branchlessly into the terminal status
/// before declassifying the public signature scalar `s` (`SFC-022`).
fn SecretScalarSecp256k1::ct_sign_s_from_inv(
  k_inv : SecretScalarSecp256k1,
  inv_valid_mask : Int,
  r_scalar : NonZeroScalarSecp256k1,
  d_secret : SecretScalarSecp256k1,
  z_scalar : FnSecp256k1,
) -> NonZeroScalarSecp256k1? {
  let rd = d_secret.ct_mul_mod_n(r_scalar)
  let z_plus_rd = rd.ct_add_mod_n(z_scalar)
  let s_res = z_plus_rd.ct_mul_secret(k_inv)
  let valid_u64 = sg30_valid_mask_to_u64(inv_valid_mask)
  let masked_s : @core.U256 = {
    l0: s_res.inner.l0 & valid_u64,
    l1: s_res.inner.l1 & valid_u64,
    l2: s_res.inner.l2 & valid_u64,
    l3: s_res.inner.l3 & valid_u64,
  }
  let inv_ok = sg30_valid_mask_to_choice(inv_valid_mask)
  let s_nz = @core.ct_is_zero_u256(masked_s).not()
  let ok = inv_ok.bit_and(s_nz)
  if ok.to_bool() {
    Some({ inner: { inner: masked_s } })
  } else {
    None
  }
}

///|
/// Constant-time ECDSA signing core `s = k^{-1} * (z + r * d) mod n` for `secp256k1` (Bone 5a).
/// Composes `ct_inv_checked`, `ct_mul_mod_n`, `ct_add_mod_n`, `ct_mul_secret`, and masked
/// `SFC-022` validity + zero folding so `k`, `d`, `k^{-1}`, `r * d`, and `z + r * d` remain
/// inside opaque secret types until the final public signature scalar `s`.
/// Returns `None` iff `s == 0 mod n` OR the `SFC-022` convergence guard rejects `k^{-1}`.
pub fn SecretScalarSecp256k1::ct_sign_s(
  k_secret : SecretScalarSecp256k1,
  r_scalar : NonZeroScalarSecp256k1,
  d_secret : SecretScalarSecp256k1,
  z_scalar : FnSecp256k1,
) -> NonZeroScalarSecp256k1? {
  let (k_inv, inv_valid_mask) = k_secret.ct_inv_checked()
  SecretScalarSecp256k1::ct_sign_s_from_inv(
    k_inv, inv_valid_mask, r_scalar, d_secret, z_scalar,
  )
}

///|
/// Constant-time 16×16 Comb lookup consuming `SecretScalarSecp256k1` directly (Bone 5a).
/// Extracts the secret 4-bit nibble for public `(phase, group_idx)`, scans all 15
/// entries of same-curve `(comb_x, comb_y)` into `(out_x, out_y)` branchlessly, and
/// returns the selection mask (`0xFFFF_FFFF_FFFF_FFFFUL` if `nib != 0`, else `0UL`).
pub fn SecretScalarSecp256k1::ct_comb_lookup(
  self : SecretScalarSecp256k1,
  comb_x : Fe9TableSecp256k1,
  comb_y : Fe9TableSecp256k1,
  phase : Int,
  group_idx : Int,
  out_x : Fe9Secp256k1,
  out_y : Fe9Secp256k1,
) -> UInt64 {
  if phase < 0 || phase >= 4 || group_idx < 0 || group_idx >= 16 {
    return 0UL
  }
  let limb = match group_idx >> 2 {
    0 => self.inner.l0
    1 => self.inner.l1
    2 => self.inner.l2
    _ => self.inner.l3
  }
  let shift = ((group_idx & 3) << 4) + (phase << 2)
  let nib = (limb >> shift) & 0xFUL
  if !Fe9TableSecp256k1::ct_lookup_comb_pair(
      comb_x,
      comb_y,
      group_idx,
      nib,
      out_x,
      out_y,
    ) {
    return 0UL
  }
  let nib_nz_bit = (nib | (0UL - nib)) >> 63
  0UL - nib_nz_bit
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

///|
/// Pure-MoonBit RFC 6979 §3.2 deterministic nonce derivation directly on
/// `SecretScalarSecp256k1` (Gate 5A). Secret scalar octets remain inside private
/// wiped staging buffers and never escape `SecretScalarSecp256k1`.
pub fn SecretScalarSecp256k1::derive_rfc6979_k(
  self : SecretScalarSecp256k1,
  digest : @crypto_types.Digest32,
  retry_idx? : Int = 0,
) -> Result[SecretScalarSecp256k1, @crypto_types.ProtocolErrorCode] {
  match
    secret_derive_rfc6979_u256(self.inner, digest, k_secp256k1_n, retry_idx) {
    Ok(k_u256) => Ok({ inner: k_u256 })
    Err(e) => Err(e)
  }
}

///|
/// Domain-separated one-way cryptographic commitment
/// `SHA-256("silverfire.key_material_fp.v1" || 32-byte secret)` for revocation and
/// cross-curve key-reuse tracking without exposing the secret scalar.
pub fn SecretScalarSecp256k1::key_material_fingerprint(
  self : SecretScalarSecp256k1,
) -> Bytes {
  secret_key_material_fingerprint(self.inner)
}

// ============================================================================
// LowSScalarSecp256k1 — Split Quotient Q = F_n^* / C_2 (`ECDSA-010`, Bone 4a)
// ============================================================================

///|
/// Checked constructor enforcing `1 <= s <= floor(n / 2)`.
/// Returns `None` for any high-S scalar (`s > floor(n / 2)`).
pub fn LowSScalarSecp256k1::from_nonzero_checked(
  s : NonZeroScalarSecp256k1,
) -> LowSScalarSecp256k1? {
  if is_low_s_choice_secp256k1(s).to_bool() {
    Some({ inner: s })
  } else {
    None
  }
}

///|
/// Checked constructor from `U256`, rejecting `0`, `> floor(n / 2)`, or `>= n`.
pub fn LowSScalarSecp256k1::from_u256_checked(
  v : @core.U256,
) -> Result[LowSScalarSecp256k1, @crypto_types.ProtocolErrorCode] {
  match NonZeroScalarSecp256k1::from_u256_checked(v) {
    Ok(nz) =>
      match LowSScalarSecp256k1::from_nonzero_checked(nz) {
        Some(low) => Ok(low)
        None => Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
      }
    Err(e) => Err(e)
  }
}

///|
/// Decode 32-byte big-endian canonical low-S scalar (`1 <= s <= floor(n / 2)`).
pub fn LowSScalarSecp256k1::from_be_bytes(
  src : Bytes,
) -> Result[LowSScalarSecp256k1, @crypto_types.ProtocolErrorCode] {
  match @core.U256::from_be_bytes(src) {
    Ok(v) => LowSScalarSecp256k1::from_u256_checked(v)
    Err(e) => Err(e)
  }
}

///|
/// Canonical section embedding `j : LowSScalarSecp256k1 -> NonZeroScalarSecp256k1`.
pub fn LowSScalarSecp256k1::as_nonzero(
  self : LowSScalarSecp256k1,
) -> NonZeroScalarSecp256k1 {
  self.inner
}

///|
pub fn LowSScalarSecp256k1::to_fn(self : LowSScalarSecp256k1) -> FnSecp256k1 {
  self.inner.to_fn()
}

///|
pub fn LowSScalarSecp256k1::to_u256(self : LowSScalarSecp256k1) -> @core.U256 {
  self.inner.to_u256()
}

///|
pub fn LowSScalarSecp256k1::to_be_bytes(self : LowSScalarSecp256k1) -> Bytes {
  self.inner.to_be_bytes()
}

///|
pub fn LowSScalarSecp256k1::to_hex_be(self : LowSScalarSecp256k1) -> String {
  self.inner.to_hex_be()
}

///|
/// Witness predicate `1 <= self <= floor(n / 2)` (always `true` by construction invariant).
pub fn LowSScalarSecp256k1::is_low_s(self : LowSScalarSecp256k1) -> Bool {
  is_low_s_secp256k1(self.inner)
}

///|
pub fn LowSScalarSecp256k1::ct_eq(
  self : LowSScalarSecp256k1,
  other : LowSScalarSecp256k1,
) -> @core.Choice {
  self.inner.ct_eq(other.inner)
}

///|
pub impl Eq for LowSScalarSecp256k1 with equal(self, other) {
  self.ct_eq(other).to_bool()
}

///|
pub fn LowSScalarSecp256k1::ct_select(
  choice : @core.Choice,
  if_true : LowSScalarSecp256k1,
  if_false : LowSScalarSecp256k1,
) -> LowSScalarSecp256k1 {
  { inner: NonZeroScalarSecp256k1::ct_select(choice, if_true.inner, if_false.inner) }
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
  @proof_kernels.low_s_is_canonical(
    @core.ct_lt_u256(secp256k1_half_n(), s.to_u256()).to_bool(),
  )
}

///|
/// Branchless typed quotient map `q : NonZeroScalarSecp256k1 -> (LowSScalarSecp256k1, Bool)`
/// for `secp256k1` (`ECDSA-010`, Bone 4a). Satisfies `q(j(x)) = (x, false)` for every
/// `x : LowSScalarSecp256k1`, and `j(q(s).0) == normalize_low_s_secp256k1(s).0`.
pub fn normalize_low_s_typed_secp256k1(
  s : NonZeroScalarSecp256k1,
) -> (LowSScalarSecp256k1, Bool) {
  let is_high = @core.ct_lt_u256(secp256k1_half_n(), s.to_u256())
  let cmp_bit = is_high.to_u64()
  let negated = s.neg()
  let raw_u = s.inner.inner
  let neg_u = negated.inner.inner
  let norm_u = @core.U256::from_limbs(
    @proof_kernels.low_s_select_u64_limb(cmp_bit, raw_u.l0, neg_u.l0),
    @proof_kernels.low_s_select_u64_limb(cmp_bit, raw_u.l1, neg_u.l1),
    @proof_kernels.low_s_select_u64_limb(cmp_bit, raw_u.l2, neg_u.l2),
    @proof_kernels.low_s_select_u64_limb(cmp_bit, raw_u.l3, neg_u.l3),
  )
  let norm : NonZeroScalarSecp256k1 = { inner: { inner: norm_u } }
  ({ inner: norm }, @proof_kernels.low_s_needs_negation(is_high.to_bool()))
}

///|
/// Branchless low-S normalization for `secp256k1` (`ECDSA-010`), delegating through
/// the typed quotient `normalize_low_s_typed_secp256k1` (`j ∘ q`).
/// Returns `(s_low, was_high)` where `1 <= s_low <= floor(n / 2)`.
pub fn normalize_low_s_secp256k1(
  s : NonZeroScalarSecp256k1,
) -> (NonZeroScalarSecp256k1, Bool) {
  let (low, was_high) = normalize_low_s_typed_secp256k1(s)
  (low.as_nonzero(), was_high)
}
