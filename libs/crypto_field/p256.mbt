///|
/// `P-256` (`secp256r1`) base field (`FpP256`), scalar field (`FnP256`),
/// guaranteed non-zero scalars (`NonZeroScalarP256`), and opaque secret
/// scalars (`SecretScalarP256`) with encapsulated CIOS Montgomery representation
/// (`ECDSA-002`, `ECDSA-003`, `ECDSA-004`, `CRYPTO-Q2`, `ALG-Q3`, `ALG-F2`, `ALG-Q4`).
///
/// Representation invariant:
/// - `FpP256.mont = (x * 2^256) mod p` strictly in `[0, p - 1]` with `-p^{-1} mod 2^64 = 1`.
/// - `FnP256.mont = (x * 2^256) mod n` strictly in `[0, n - 1]` with `-n^{-1} mod 2^64 = 0xccd1c8aaee00bc4f`.
/// - Canonical normal form is exposed ONLY at `from_u256_checked`/`to_u256`/`from_be_bytes`/`to_be_bytes`/`to_hex_be` boundaries.

///|
/// Base-field element of `P-256` in encapsulated CIOS Montgomery form.
#derive(Debug)
pub struct FpP256 {
  priv mont : @core.U256
}

///|
/// Scalar-field element of `P-256` in encapsulated CIOS Montgomery form.
#derive(Debug)
pub struct FnP256 {
  priv mont : @core.U256
}

///|
/// Guaranteed non-zero `P-256` scalar (`1 <= x < n`).
#derive(Debug)
pub struct NonZeroScalarP256 {
  priv inner : FnP256
}

///|
/// Opaque secret `P-256` scalar (`1 <= inner < n`, `CRYPTO-Q2`).
/// Stored in canonical normal form internally; deliberately omits `Debug`, `Show`,
/// `Eq`, `to_hex_be`, `to_be_bytes`, and `to_u256`.
pub struct SecretScalarP256 {
  priv inner : @core.U256
}

// ============================================================================
// Total U512 Reducers (`ALG-Q3`, `ALG-F2`)
// ============================================================================

///|
/// Total branchless reduction of ANY `U512` (up to `2^512 - 1`) modulo P-256 `p`,
/// returning encapsulated Montgomery `FpP256`.
pub fn reduce_u512_mod_p_p256(x : @core.U512) -> FpP256 {
  {
    mont: mont_reduce_u512_total(x, p256_p_mont_r2(), p256_p(), P256_P_M0INV),
  }
}

///|
/// Total branchless reduction of ANY `U512` (up to `2^512 - 1`) modulo P-256 `n`,
/// returning encapsulated Montgomery `FnP256`.
pub fn reduce_u512_mod_n_p256(x : @core.U512) -> FnP256 {
  {
    mont: mont_reduce_u512_total(x, p256_n_mont_r2(), p256_n(), P256_N_M0INV),
  }
}

// ============================================================================
// FpP256
// ============================================================================

///|
pub fn FpP256::zero() -> FpP256 {
  { mont: @core.U256::zero() }
}

///|
pub fn FpP256::one() -> FpP256 {
  { mont: p256_p_mont_r() }
}

///|
pub fn FpP256::from_u64(v : UInt64) -> FpP256 {
  {
    mont: mont_from_normal(
      @core.U256::from_u64(v),
      p256_p_mont_r2(),
      p256_p(),
      P256_P_M0INV,
    ),
  }
}

///|
/// Construct canonical `FpP256` from normal-form `U256`, rejecting `v >= p`.
pub fn FpP256::from_u256_checked(
  v : @core.U256,
) -> Result[FpP256, @crypto_types.ProtocolErrorCode] {
  if @core.ct_lt_u256(v, p256_p()).to_bool() {
    Ok({ mont: mont_from_normal(v, p256_p_mont_r2(), p256_p(), P256_P_M0INV) })
  } else {
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
  }
}

///|
/// Decode canonical 32-byte big-endian `FpP256`, rejecting wrong length or `x >= p`.
pub fn FpP256::from_be_bytes(
  src : Bytes,
) -> Result[FpP256, @crypto_types.ProtocolErrorCode] {
  match @core.U256::from_be_bytes(src) {
    Ok(v) => FpP256::from_u256_checked(v)
    Err(e) => Err(e)
  }
}

///|
/// Convert internal Montgomery representation to canonical normal-form `U256` in `[0, p - 1]`.
pub fn FpP256::to_u256(self : FpP256) -> @core.U256 {
  mont_to_normal(self.mont, p256_p(), P256_P_M0INV)
}

///|
pub fn FpP256::to_be_bytes(self : FpP256) -> Bytes {
  self.to_u256().to_be_bytes()
}

///|
pub fn FpP256::to_hex_be(self : FpP256) -> String {
  self.to_u256().to_hex_be()
}

///|
pub fn FpP256::ct_eq(self : FpP256, other : FpP256) -> @core.Choice {
  // Montgomery representation is canonical bijection on `[0, p - 1]`.
  @core.ct_eq_u256(self.mont, other.mont)
}

///|
pub impl Eq for FpP256 with equal(self, other) {
  self.ct_eq(other).to_bool()
}

///|
pub fn FpP256::ct_select(
  choice : @core.Choice,
  if_true : FpP256,
  if_false : FpP256,
) -> FpP256 {
  { mont: @core.ct_select_u256(choice, if_true.mont, if_false.mont) }
}

///|
pub fn FpP256::is_zero_choice(self : FpP256) -> @core.Choice {
  @core.ct_is_zero_u256(self.mont)
}

///|
/// Parity of canonical normal-form field element (converts out of Montgomery form first).
pub fn FpP256::is_odd_choice(self : FpP256) -> @core.Choice {
  @core.Choice::from_bit(self.to_u256().l0)
}

///|
pub fn FpP256::add(self : FpP256, other : FpP256) -> FpP256 {
  { mont: self.mont.add_mod(other.mont, p256_p()) }
}

///|
pub fn FpP256::sub(self : FpP256, other : FpP256) -> FpP256 {
  { mont: self.mont.sub_mod(other.mont, p256_p()) }
}

///|
pub fn FpP256::neg(self : FpP256) -> FpP256 {
  { mont: @core.U256::zero().sub_mod(self.mont, p256_p()) }
}

///|
pub fn FpP256::mul(self : FpP256, other : FpP256) -> FpP256 {
  { mont: mont_mul_u256(self.mont, other.mont, p256_p(), P256_P_M0INV) }
}

///|
pub fn FpP256::sqr(self : FpP256) -> FpP256 {
  self.mul(self)
}

///|
/// Constant-time Fermat modular inverse `x^(p - 2) mod p` (`ECDSA-004`, `ALG-Q4`).
/// Returns `0` when `self == 0` in constant time.
pub fn FpP256::inv_ct(self : FpP256) -> FpP256 {
  let a = fe9_zero()
  let out = fe9_zero()
  fe9_p256_from_fp(a, self)
  fe9_p256_inv_ct(out, a)
  let res = fe9_p256_to_fp(out)
  fe9_wipe(a)
  fe9_wipe(out)
  res
}

///|
/// Square root `alpha^((p + 1) / 4) mod p`, verified via `y^2 == alpha`.
/// Returns `None` for quadratic non-residues.
pub fn FpP256::sqrt_opt(self : FpP256) -> FpP256? {
  let a = fe9_zero()
  let out = fe9_zero()
  fe9_p256_from_fp(a, self)
  if fe9_p256_sqrt_opt(out, a) {
    Some(fe9_p256_to_fp(out))
  } else {
    None
  }
}

// ============================================================================
// FnP256
// ============================================================================

///|
pub fn FnP256::zero() -> FnP256 {
  { mont: @core.U256::zero() }
}

///|
pub fn FnP256::one() -> FnP256 {
  { mont: p256_n_mont_r() }
}

///|
pub fn FnP256::from_u64(v : UInt64) -> FnP256 {
  {
    mont: mont_from_normal(
      @core.U256::from_u64(v),
      p256_n_mont_r2(),
      p256_n(),
      P256_N_M0INV,
    ),
  }
}

///|
/// Construct canonical `FnP256` from normal-form `U256`, rejecting `v >= n`.
pub fn FnP256::from_u256_checked(
  v : @core.U256,
) -> Result[FnP256, @crypto_types.ProtocolErrorCode] {
  if @core.ct_lt_u256(v, p256_n()).to_bool() {
    Ok({ mont: mont_from_normal(v, p256_n_mont_r2(), p256_n(), P256_N_M0INV) })
  } else {
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
  }
}

///|
/// Decode canonical 32-byte big-endian `FnP256`, rejecting wrong length or `x >= n`.
pub fn FnP256::from_be_bytes(
  src : Bytes,
) -> Result[FnP256, @crypto_types.ProtocolErrorCode] {
  match @core.U256::from_be_bytes(src) {
    Ok(v) => FnP256::from_u256_checked(v)
    Err(e) => Err(e)
  }
}

///|
/// Convert internal Montgomery representation to canonical normal-form `U256` in `[0, n - 1]`.
pub fn FnP256::to_u256(self : FnP256) -> @core.U256 {
  mont_to_normal(self.mont, p256_n(), P256_N_M0INV)
}

///|
pub fn FnP256::to_be_bytes(self : FnP256) -> Bytes {
  self.to_u256().to_be_bytes()
}

///|
pub fn FnP256::to_hex_be(self : FnP256) -> String {
  self.to_u256().to_hex_be()
}

///|
pub fn FnP256::ct_eq(self : FnP256, other : FnP256) -> @core.Choice {
  @core.ct_eq_u256(self.mont, other.mont)
}

///|
pub impl Eq for FnP256 with equal(self, other) {
  self.ct_eq(other).to_bool()
}

///|
pub fn FnP256::ct_select(
  choice : @core.Choice,
  if_true : FnP256,
  if_false : FnP256,
) -> FnP256 {
  { mont: @core.ct_select_u256(choice, if_true.mont, if_false.mont) }
}

///|
pub fn FnP256::is_zero_choice(self : FnP256) -> @core.Choice {
  @core.ct_is_zero_u256(self.mont)
}

///|
/// Parity of canonical normal-form scalar (converts out of Montgomery form first).
pub fn FnP256::is_odd_choice(self : FnP256) -> @core.Choice {
  @core.Choice::from_bit(self.to_u256().l0)
}

///|
pub fn FnP256::add(self : FnP256, other : FnP256) -> FnP256 {
  { mont: self.mont.add_mod(other.mont, p256_n()) }
}

///|
pub fn FnP256::sub(self : FnP256, other : FnP256) -> FnP256 {
  { mont: self.mont.sub_mod(other.mont, p256_n()) }
}

///|
pub fn FnP256::neg(self : FnP256) -> FnP256 {
  { mont: @core.U256::zero().sub_mod(self.mont, p256_n()) }
}

///|
pub fn FnP256::mul(self : FnP256, other : FnP256) -> FnP256 {
  { mont: mont_mul_u256(self.mont, other.mont, p256_n(), P256_N_M0INV) }
}

///|
pub fn FnP256::sqr(self : FnP256) -> FnP256 {
  self.mul(self)
}

///|
fn eval_chain_fn_p256(x : FnP256, chain : AdditionChain) -> FnP256 {
  let slots = FixedArray::make(18, FnP256::zero())
  slots[0] = x
  for op in chain.ops {
    match op {
      Sqr(dst, src, count) => {
        let mut acc = slots[src]
        for _i = 0; _i < count; _i = _i + 1 {
          acc = acc.sqr()
        }
        slots[dst] = acc
      }
      Mul(dst, lhs, rhs) => slots[dst] = slots[lhs].mul(slots[rhs])
    }
  }
  slots[chain.out_slot]
}

///|
/// Constant-time Fermat modular inverse `x^(n - 2) mod n` (`ECDSA-004`, `ALG-Q4`).
/// Returns `0` when `self == 0` in constant time.
pub fn FnP256::inv_ct(self : FnP256) -> FnP256 {
  eval_chain_fn_p256(self, p256_n_inv_chain())
}

///|
pub fn FnP256::to_nonzero(self : FnP256) -> NonZeroScalarP256? {
  NonZeroScalarP256::from_fn(self)
}

// ============================================================================
// NonZeroScalarP256 & SecretScalarP256
// ============================================================================

///|
pub fn NonZeroScalarP256::from_fn(x : FnP256) -> NonZeroScalarP256? {
  if x.is_zero_choice().to_bool() {
    None
  } else {
    Some({ inner: x })
  }
}

///|
pub fn NonZeroScalarP256::from_u256_checked(
  v : @core.U256,
) -> Result[NonZeroScalarP256, @crypto_types.ProtocolErrorCode] {
  match FnP256::from_u256_checked(v) {
    Ok(f) =>
      match NonZeroScalarP256::from_fn(f) {
        Some(nz) => Ok(nz)
        None => Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
      }
    Err(e) => Err(e)
  }
}

///|
pub fn NonZeroScalarP256::from_be_bytes(
  src : Bytes,
) -> Result[NonZeroScalarP256, @crypto_types.ProtocolErrorCode] {
  match @core.U256::from_be_bytes(src) {
    Ok(v) => NonZeroScalarP256::from_u256_checked(v)
    Err(e) => Err(e)
  }
}

///|
pub fn NonZeroScalarP256::to_fn(self : NonZeroScalarP256) -> FnP256 {
  self.inner
}

///|
pub fn NonZeroScalarP256::to_u256(self : NonZeroScalarP256) -> @core.U256 {
  self.inner.to_u256()
}

///|
pub fn NonZeroScalarP256::to_be_bytes(self : NonZeroScalarP256) -> Bytes {
  self.inner.to_be_bytes()
}

///|
pub fn NonZeroScalarP256::to_hex_be(self : NonZeroScalarP256) -> String {
  self.inner.to_hex_be()
}

///|
pub fn NonZeroScalarP256::ct_eq(
  self : NonZeroScalarP256,
  other : NonZeroScalarP256,
) -> @core.Choice {
  self.inner.ct_eq(other.inner)
}

///|
pub impl Eq for NonZeroScalarP256 with equal(self, other) {
  self.ct_eq(other).to_bool()
}

///|
pub fn NonZeroScalarP256::ct_select(
  choice : @core.Choice,
  if_true : NonZeroScalarP256,
  if_false : NonZeroScalarP256,
) -> NonZeroScalarP256 {
  { inner: FnP256::ct_select(choice, if_true.inner, if_false.inner) }
}

///|
pub fn NonZeroScalarP256::neg(self : NonZeroScalarP256) -> NonZeroScalarP256 {
  { inner: self.inner.neg() }
}

///|
pub fn NonZeroScalarP256::mul(
  self : NonZeroScalarP256,
  other : NonZeroScalarP256,
) -> NonZeroScalarP256 {
  { inner: self.inner.mul(other.inner) }
}

///|
/// Constant-time modular inverse guaranteed non-zero (`1 <= x^{-1} < n`).
pub fn NonZeroScalarP256::inv(self : NonZeroScalarP256) -> NonZeroScalarP256 {
  { inner: self.inner.inv_ct() }
}

///|
/// Fast public modular inverse `x^{-1} mod n` via pure-portable Binary Extended GCD
/// (zero `/` or `%`, zero intermediate allocations).
/// SECURITY: Public verification inputs ONLY (e.g. ECDSA signature `s`), NEVER secret `k` or `d`.
pub fn NonZeroScalarP256::inv_public(
  self : NonZeroScalarP256,
) -> NonZeroScalarP256 {
  let norm = mont_to_normal(self.inner.mont, k_p256_n, P256_N_M0INV)
  let inv_norm = inv_mod_odd_u256_public(norm, k_p256_n)
  {
    inner: {
      mont: mont_from_normal(
        inv_norm,
        k_p256_n_mont_r2,
        k_p256_n,
        P256_N_M0INV,
      ),
    },
  }
}

///|
/// Construct opaque `SecretScalarP256` from 32-byte big-endian secret (`1 <= d < n`).
pub fn SecretScalarP256::from_be_bytes(
  src : Bytes,
) -> Result[SecretScalarP256, @crypto_types.ProtocolErrorCode] {
  match NonZeroScalarP256::from_be_bytes(src) {
    Ok(nz) => Ok({ inner: nz.to_u256() })
    Err(e) => Err(e)
  }
}

///|
/// Construct opaque `SecretScalarP256` from a validated `NonZeroScalarP256`.
pub fn SecretScalarP256::from_nonzero(
  s : NonZeroScalarP256,
) -> SecretScalarP256 {
  { inner: s.to_u256() }
}

///|
/// Explicit boundary conversion into `NonZeroScalarP256` for signing core only.
pub fn SecretScalarP256::to_nonzero_for_signing(
  self : SecretScalarP256,
) -> NonZeroScalarP256 {
  {
    inner: {
      mont: mont_from_normal(
        self.inner,
        p256_n_mont_r2(),
        p256_n(),
        P256_N_M0INV,
      ),
    },
  }
}

///|
/// Constant-time equality over secret scalars returning `@core.Choice` only.
pub fn SecretScalarP256::ct_eq(
  self : SecretScalarP256,
  other : SecretScalarP256,
) -> @core.Choice {
  @core.ct_eq_u256(self.inner, other.inner)
}

///|
/// Constant-time selection over secret scalars.
pub fn SecretScalarP256::ct_select(
  choice : @core.Choice,
  if_true : SecretScalarP256,
  if_false : SecretScalarP256,
) -> SecretScalarP256 {
  { inner: @core.ct_select_u256(choice, if_true.inner, if_false.inner) }
}

// ============================================================================
// Named Crossings & ECDSA Scalar Helpers (`ECDSA-002`, `ECDSA-010`, `ECDSA-013`)
// ============================================================================

///|
/// Named crossing `Fp -> Fn` for `P-256` (`x_R mod n`).
/// Converts out of `Fp` Montgomery form, conditionally subtracts `n` (since `n < p < 2n`),
/// and enters `Fn` Montgomery form.
pub fn fp_to_fn_p256(x : FpP256) -> FnP256 {
  let reduced = ct_sub_if_ge(x.to_u256(), p256_n())
  { mont: mont_from_normal(reduced, p256_n_mont_r2(), p256_n(), P256_N_M0INV) }
}

///|
/// RFC 6979 `bits2int(digest) mod n` for 256-bit SHA-256 digests on `P-256`.
/// Exact via single branchless conditional subtraction because `2^256 < 2n`.
pub fn bits2int_mod_n_p256(digest : @crypto_types.Digest32) -> FnP256 {
  let z = @core.U256::from_digest32_be(digest)
  let reduced = ct_sub_if_ge(z, p256_n())
  { mont: mont_from_normal(reduced, p256_n_mont_r2(), p256_n(), P256_N_M0INV) }
}

///|
/// Constant-time predicate `s <= floor(n / 2)` for `P-256` (`ECDSA-010`).
pub fn is_low_s_choice_p256(s : NonZeroScalarP256) -> @core.Choice {
  @core.ct_lt_u256(p256_half_n(), s.to_u256()).not()
}

///|
/// Public low-S check `1 <= s <= floor(n / 2)` for `P-256`.
pub fn is_low_s_p256(s : NonZeroScalarP256) -> Bool {
  is_low_s_choice_p256(s).to_bool()
}

///|
/// Branchless low-S normalization for `P-256` (`ECDSA-010`).
/// Returns `(s_low, was_high)` where `1 <= s_low <= floor(n / 2)`.
pub fn normalize_low_s_p256(
  s : NonZeroScalarP256,
) -> (NonZeroScalarP256, Bool) {
  let is_high = @core.ct_lt_u256(p256_half_n(), s.to_u256())
  let negated = s.neg()
  let norm = NonZeroScalarP256::ct_select(is_high, negated, s)
  (norm, is_high.to_bool())
}
