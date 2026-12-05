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
/// Implements redacted `Debug` and `Show` (`CAG-22` / `D5`) so scalar material cannot leak via logs.
pub struct FnP256 {
  priv mont : @core.U256
}

///|
pub impl @debug.Debug for FnP256 with to_repr(_self) {
  @debug.Repr::ctor("FnP256", [(None, @debug.Repr::string("<redacted>"))])
}

///|
pub impl Show for FnP256 with output(_self, logger) {
  logger.write_string("<redacted>")
}

///|
/// Guaranteed non-zero `P-256` scalar (`1 <= x < n`).
/// Implements redacted `Debug` and `Show` (`CAG-22` / `D5`) so scalar material cannot leak via logs.
pub struct NonZeroScalarP256 {
  priv inner : FnP256
}

///|
pub impl @debug.Debug for NonZeroScalarP256 with to_repr(_self) {
  @debug.Repr::ctor("NonZeroScalarP256", [
    (None, @debug.Repr::string("<redacted>")),
  ])
}

///|
pub impl Show for NonZeroScalarP256 with output(_self, logger) {
  logger.write_string("<redacted>")
}

///|
/// Canonical low-S `P-256` scalar (`1 <= inner <= floor(n / 2)`, `ECDSA-010`, Bone 4a).
/// Represents the split quotient `Q = F_n^* / C_2` via the canonical section `j : Q -> F_n^*`.
/// Private backing guarantees only `from_nonzero_checked`, `from_u256_checked`, `from_be_bytes`,
/// or `normalize_low_s_typed_p256` can construct a value, enforcing `q ∘ j = id` in the types.
#derive(Debug)
pub struct LowSScalarP256 {
  priv inner : NonZeroScalarP256
}

///|
/// Opaque secret `P-256` scalar (`1 <= inner < n`, `CRYPTO-Q2`, Bone 5a).
/// Stored in canonical normal form internally; deliberately omits `Debug`, `Show`,
/// `Eq`, `to_hex_be`, `to_be_bytes`, `to_u256`, and `inv_public`; exposes
/// constant-time secret operations only.
pub struct SecretScalarP256 {
  priv inner : @core.U256
}

///|
/// Opaque secret `P-256` scalar residue (`0 <= inner < n`, may be zero, Bone 5a).
/// Stored in canonical normal form internally; output of `ct_add_mod_n` on secret
/// operands supporting masked zero check (`is_zero_choice`) and constant-time secret
/// multiplication without exposing `Debug`, `Show`, `Eq`, `to_u256`, `to_be_bytes`,
/// `to_hex_be`, or `inv_public`.
pub struct SecretResidueP256 {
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
/// Explicit domain erasure: convert internal Montgomery representation to canonical
/// normal-form `U256` in `[0, p - 1]`. For ECDSA `x_R mod n` reduction, prefer
/// the named crossing `fp_to_fn_p256`.
pub fn FpP256::to_u256(self : FpP256) -> @core.U256 {
  mont_to_normal(self.mont, p256_p(), P256_P_M0INV)
}

///|
/// Explicit domain erasure: serialize canonical `FpP256` as 32 big-endian bytes.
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
/// Checked constant-time modular inverse over `FpP256` returning
/// `(inv, valid_choice)` (`SFC-022`):
/// - `0 -> (0, Choice::true_())` (legitimate zero convention)
/// - converged nonzero `x -> (x^{-1}, Choice::true_())`
/// - non-convergent/faulted -> `(0, Choice::false_())` (explicit failure distinct from `0 -> 0`).
pub fn FpP256::inv_ct_checked(self : FpP256) -> (FpP256, @core.Choice) {
  let a = fe9_p256_zero()
  let out = fe9_p256_zero()
  fe9_p256_from_fp(a, self)
  let valid_mask = safegcd30_fe9_p256_inv_ct_checked(out.limbs, a.limbs)
  let raw = fe9_p256_to_fp(out)
  fe9_p256_wipe(a)
  fe9_p256_wipe(out)
  let m = sg30_valid_mask_to_u64(valid_mask)
  let masked : @core.U256 = {
    l0: raw.mont.l0 & m,
    l1: raw.mont.l1 & m,
    l2: raw.mont.l2 & m,
    l3: raw.mont.l3 & m,
  }
  ({ mont: masked }, sg30_valid_mask_to_choice(valid_mask))
}

///|
/// Constant-time modular inverse `x^{-1} mod p` via 30-bit Bernstein-Yang SafeGCD
/// (`ECDSA-004`, `ALG-Q4`). Returns `0` when `self == 0` in constant time; masks
/// any unverified result to `0` branchlessly (`SFC-022`).
pub fn FpP256::inv_ct(self : FpP256) -> FpP256 {
  let (res, _valid_choice) = self.inv_ct_checked()
  res
}

///|
/// Square root `alpha^((p + 1) / 4) mod p`, verified via `y^2 == alpha`.
/// Returns `None` for quadratic non-residues.
pub fn FpP256::sqrt_opt(self : FpP256) -> FpP256? {
  let a = fe9_p256_zero()
  let out = fe9_p256_zero()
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
/// Package-private checked constant-time modular inverse over `FnP256`
/// returning `(inv, valid_mask)` (`SFC-022`):
/// `valid_mask == -1` iff verified (`0 -> (0, -1)`), `0` iff faulted (`(0, 0)`).
fn FnP256::inv_ct_checked(self : FnP256) -> (FnP256, Int) {
  let (inv_xr, valid_mask) = safegcd30_p256_n_inv_ct(self.mont)
  let out_mont = mont_mul_u256(
    inv_xr, k_p256_n_mont_r3, k_p256_n, P256_N_M0INV,
  )
  let m = sg30_valid_mask_to_u64(valid_mask)
  let masked : @core.U256 = {
    l0: out_mont.l0 & m,
    l1: out_mont.l1 & m,
    l2: out_mont.l2 & m,
    l3: out_mont.l3 & m,
  }
  ({ mont: masked }, valid_mask)
}

///|
/// Constant-time modular inverse `x^{-1} mod n` via 30-bit Bernstein-Yang SafeGCD
/// (`divsteps_30`, fixed 600 steps, zero secret branches/indexing, `ECDSA-004`).
/// Exploits `(x * R)^{-1} * R^3 * R^{-1} = x^{-1} * R mod n` (single Montgomery mul!).
/// Returns `0` when `self == 0` in constant time.
pub fn FnP256::inv_ct(self : FnP256) -> FnP256 {
  let (res, _valid_mask) = self.inv_ct_checked()
  res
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
/// Fast public modular inverse `x^{-1} mod n` via pure-portable 30-bit Bernstein-Yang SafeGCD
/// (zero `/` or `%`, single Montgomery mul via `R^3 mod n`).
/// SECURITY: Public verification inputs ONLY (e.g. ECDSA signature `s`), NEVER secret `k` or `d`.
#internal(vartime, "variable-time inversion; allowed only for public verification")
pub fn NonZeroScalarP256::inv_public(
  self : NonZeroScalarP256,
) -> NonZeroScalarP256 {
  let inv_xr = safegcd30_p256_n_inv_public(self.inner.mont)
  {
    inner: {
      mont: mont_mul_u256(inv_xr, k_p256_n_mont_r3, k_p256_n, P256_N_M0INV),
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
/// Package-private checked constant-time modular inverse returning BOTH the masked
/// inverse AND the `SFC-022` convergence validity mask (`-1` iff verified, `0` iff faulted).
fn SecretScalarP256::ct_inv_checked(
  self : SecretScalarP256,
) -> (SecretScalarP256, Int) {
  let (inv, valid_mask) = safegcd30_p256_n_inv_ct(self.inner)
  ({ inner: inv }, valid_mask)
}

///|
/// Constant-time modular inverse `self^{-1} mod n` directly on `SecretScalarP256` (Bone 5a).
/// Uses constant-time 30-bit Bernstein-Yang SafeGCD ONLY — NEVER `inv_public`.
pub fn SecretScalarP256::ct_inv(self : SecretScalarP256) -> SecretScalarP256 {
  let (inv, _valid_mask) = safegcd30_p256_n_inv_ct(self.inner)
  { inner: inv }
}

///|
/// Constant-time scalar multiplication `self * other mod n` keeping the result
/// strictly inside `SecretScalarP256` (Bone 5a). Uses single-pass CIOS multiplication
/// of normal `self.inner` with Montgomery `other.inner.mont` (`a * (b*R) * R^{-1} = a*b mod n`).
pub fn SecretScalarP256::ct_mul_mod_n(
  self : SecretScalarP256,
  other : NonZeroScalarP256,
) -> SecretScalarP256 {
  { inner: mont_mul_u256(self.inner, other.inner.mont, k_p256_n, P256_N_M0INV) }
}

///|
/// Constant-time secret-by-secret modular multiplication `self * other mod n`
/// staying inside `SecretScalarP256` (Bone 5a).
pub fn SecretScalarP256::ct_mul_secret(
  self : SecretScalarP256,
  other : SecretScalarP256,
) -> SecretScalarP256 {
  let t = mont_mul_u256(self.inner, other.inner, k_p256_n, P256_N_M0INV)
  { inner: mont_mul_u256(t, k_p256_n_mont_r2, k_p256_n, P256_N_M0INV) }
}

///|
/// Constant-time modular addition `self + other mod n` returning an opaque
/// `SecretResidueP256` (Bone 5a). Because modular addition can yield `0`,
/// the result is represented as a secret residue with a masked zero check rather
/// than an unchecked nonzero scalar.
pub fn SecretScalarP256::ct_add_mod_n(
  self : SecretScalarP256,
  other : FnP256,
) -> SecretResidueP256 {
  let other_norm = mont_to_normal(other.mont, k_p256_n, P256_N_M0INV)
  { inner: self.inner.add_mod(other_norm, k_p256_n) }
}

///|
/// Constant-time masked zero check on `SecretResidueP256` returning `@core.Choice`.
pub fn SecretResidueP256::is_zero_choice(
  self : SecretResidueP256,
) -> @core.Choice {
  @core.ct_is_zero_u256(self.inner)
}

///|
/// Constant-time equality over secret residues returning `@core.Choice` only.
pub fn SecretResidueP256::ct_eq(
  self : SecretResidueP256,
  other : SecretResidueP256,
) -> @core.Choice {
  @core.ct_eq_u256(self.inner, other.inner)
}

///|
/// Constant-time selection over secret residues.
pub fn SecretResidueP256::ct_select(
  choice : @core.Choice,
  if_true : SecretResidueP256,
  if_false : SecretResidueP256,
) -> SecretResidueP256 {
  { inner: @core.ct_select_u256(choice, if_true.inner, if_false.inner) }
}

///|
/// Constant-time modular addition `self + other mod n` on secret residues.
pub fn SecretResidueP256::ct_add_mod_n(
  self : SecretResidueP256,
  other : FnP256,
) -> SecretResidueP256 {
  let other_norm = mont_to_normal(other.mont, k_p256_n, P256_N_M0INV)
  { inner: self.inner.add_mod(other_norm, k_p256_n) }
}

///|
/// Constant-time multiplication of a secret residue by a secret scalar modulo `n`.
pub fn SecretResidueP256::ct_mul_secret(
  self : SecretResidueP256,
  other : SecretScalarP256,
) -> SecretResidueP256 {
  let t = mont_mul_u256(self.inner, other.inner, k_p256_n, P256_N_M0INV)
  { inner: mont_mul_u256(t, k_p256_n_mont_r2, k_p256_n, P256_N_M0INV) }
}

///|
/// Checked promotion from a non-zero `SecretResidueP256` to `SecretScalarP256`.
/// Returns `None` iff the masked zero check reports zero.
pub fn SecretResidueP256::ct_to_secret_scalar(
  self : SecretResidueP256,
) -> SecretScalarP256? {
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
fn SecretScalarP256::ct_sign_s_from_inv(
  k_inv : SecretScalarP256,
  inv_valid_mask : Int,
  r_scalar : NonZeroScalarP256,
  d_secret : SecretScalarP256,
  z_scalar : FnP256,
) -> NonZeroScalarP256? {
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
    Some({
      inner: {
        mont: mont_from_normal(
          masked_s,
          k_p256_n_mont_r2,
          k_p256_n,
          P256_N_M0INV,
        ),
      },
    })
  } else {
    None
  }
}

///|
/// Constant-time ECDSA signing core `s = k^{-1} * (z + r * d) mod n` for `P-256` (Bone 5a).
/// Composes `ct_inv_checked`, `ct_mul_mod_n`, `ct_add_mod_n`, `ct_mul_secret`, and masked
/// `SFC-022` validity + zero folding so `k`, `d`, `k^{-1}`, `r * d`, and `z + r * d` remain
/// inside opaque secret types until the final public signature scalar `s`.
/// Returns `None` iff `s == 0 mod n` OR the `SFC-022` convergence guard rejects `k^{-1}`.
pub fn SecretScalarP256::ct_sign_s(
  k_secret : SecretScalarP256,
  r_scalar : NonZeroScalarP256,
  d_secret : SecretScalarP256,
  z_scalar : FnP256,
) -> NonZeroScalarP256? {
  let (k_inv, inv_valid_mask) = k_secret.ct_inv_checked()
  SecretScalarP256::ct_sign_s_from_inv(
    k_inv, inv_valid_mask, r_scalar, d_secret, z_scalar,
  )
}

///|
/// Constant-time 16×16 Comb lookup consuming `SecretScalarP256` directly (Bone 5a).
/// Extracts the secret 4-bit nibble for public `(phase, group_idx)`, scans all 15
/// entries of same-curve `(comb_x, comb_y)` into `(out_x, out_y)` branchlessly, and
/// returns the selection mask (`0xFFFF_FFFF_FFFF_FFFFUL` if `nib != 0`, else `0UL`).
pub fn SecretScalarP256::ct_comb_lookup(
  self : SecretScalarP256,
  comb_x : Fe9TableP256,
  comb_y : Fe9TableP256,
  phase : Int,
  group_idx : Int,
  out_x : Fe9P256,
  out_y : Fe9P256,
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
  if !Fe9TableP256::ct_lookup_comb_pair(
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

///|
/// Pure-MoonBit RFC 6979 §3.2 deterministic nonce derivation directly on
/// `SecretScalarP256` (Gate 5A). Secret scalar octets remain inside private
/// wiped staging buffers and never escape `SecretScalarP256`.
pub fn SecretScalarP256::derive_rfc6979_k(
  self : SecretScalarP256,
  digest : @crypto_types.Digest32,
  retry_idx? : Int = 0,
) -> Result[SecretScalarP256, @crypto_types.ProtocolErrorCode] {
  match secret_derive_rfc6979_u256(self.inner, digest, k_p256_n, retry_idx) {
    Ok(k_u256) => Ok({ inner: k_u256 })
    Err(e) => Err(e)
  }
}

///|
/// Domain-separated one-way cryptographic commitment
/// `SHA-256("silverfire.key_material_fp.v1" || 32-byte secret)` for revocation and
/// cross-curve key-reuse tracking without exposing the secret scalar.
pub fn SecretScalarP256::key_material_fingerprint(
  self : SecretScalarP256,
) -> Bytes {
  secret_key_material_fingerprint(self.inner)
}

// ============================================================================
// LowSScalarP256 — Split Quotient Q = F_n^* / C_2 (`ECDSA-010`, Bone 4a)
// ============================================================================

///|
/// Checked constructor enforcing `1 <= s <= floor(n / 2)`.
/// Returns `None` for any high-S scalar (`s > floor(n / 2)`).
pub fn LowSScalarP256::from_nonzero_checked(
  s : NonZeroScalarP256,
) -> LowSScalarP256? {
  if is_low_s_choice_p256(s).to_bool() {
    Some({ inner: s })
  } else {
    None
  }
}

///|
/// Checked constructor from `U256`, rejecting `0`, `> floor(n / 2)`, or `>= n`.
pub fn LowSScalarP256::from_u256_checked(
  v : @core.U256,
) -> Result[LowSScalarP256, @crypto_types.ProtocolErrorCode] {
  match NonZeroScalarP256::from_u256_checked(v) {
    Ok(nz) =>
      match LowSScalarP256::from_nonzero_checked(nz) {
        Some(low) => Ok(low)
        None => Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
      }
    Err(e) => Err(e)
  }
}

///|
/// Decode 32-byte big-endian canonical low-S scalar (`1 <= s <= floor(n / 2)`).
pub fn LowSScalarP256::from_be_bytes(
  src : Bytes,
) -> Result[LowSScalarP256, @crypto_types.ProtocolErrorCode] {
  match @core.U256::from_be_bytes(src) {
    Ok(v) => LowSScalarP256::from_u256_checked(v)
    Err(e) => Err(e)
  }
}

///|
/// Canonical section embedding `j : LowSScalarP256 -> NonZeroScalarP256`.
pub fn LowSScalarP256::as_nonzero(self : LowSScalarP256) -> NonZeroScalarP256 {
  self.inner
}

///|
pub fn LowSScalarP256::to_fn(self : LowSScalarP256) -> FnP256 {
  self.inner.to_fn()
}

///|
pub fn LowSScalarP256::to_u256(self : LowSScalarP256) -> @core.U256 {
  self.inner.to_u256()
}

///|
pub fn LowSScalarP256::to_be_bytes(self : LowSScalarP256) -> Bytes {
  self.inner.to_be_bytes()
}

///|
pub fn LowSScalarP256::to_hex_be(self : LowSScalarP256) -> String {
  self.inner.to_hex_be()
}

///|
/// Witness predicate `1 <= self <= floor(n / 2)` (always `true` by construction invariant).
pub fn LowSScalarP256::is_low_s(self : LowSScalarP256) -> Bool {
  is_low_s_p256(self.inner)
}

///|
pub fn LowSScalarP256::ct_eq(
  self : LowSScalarP256,
  other : LowSScalarP256,
) -> @core.Choice {
  self.inner.ct_eq(other.inner)
}

///|
pub impl Eq for LowSScalarP256 with equal(self, other) {
  self.ct_eq(other).to_bool()
}

///|
pub fn LowSScalarP256::ct_select(
  choice : @core.Choice,
  if_true : LowSScalarP256,
  if_false : LowSScalarP256,
) -> LowSScalarP256 {
  { inner: NonZeroScalarP256::ct_select(choice, if_true.inner, if_false.inner) }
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
  @proof_kernels.low_s_is_canonical(
    @core.ct_lt_u256(p256_half_n(), s.to_u256()).to_bool(),
  )
}

///|
/// Branchless typed quotient map `q : NonZeroScalarP256 -> (LowSScalarP256, Bool)`
/// for `P-256` (`ECDSA-010`, Bone 4a). Satisfies `q(j(x)) = (x, false)` for every
/// `x : LowSScalarP256`, and `j(q(s).0) == normalize_low_s_p256(s).0`.
pub fn normalize_low_s_typed_p256(
  s : NonZeroScalarP256,
) -> (LowSScalarP256, Bool) {
  let is_high = @core.ct_lt_u256(p256_half_n(), s.to_u256())
  let cmp_bit = is_high.to_u64()
  let negated = s.neg()
  let raw_m = s.inner.mont
  let neg_m = negated.inner.mont
  let norm_m = @core.U256::from_limbs(
    @proof_kernels.low_s_select_u64_limb(cmp_bit, raw_m.l0, neg_m.l0),
    @proof_kernels.low_s_select_u64_limb(cmp_bit, raw_m.l1, neg_m.l1),
    @proof_kernels.low_s_select_u64_limb(cmp_bit, raw_m.l2, neg_m.l2),
    @proof_kernels.low_s_select_u64_limb(cmp_bit, raw_m.l3, neg_m.l3),
  )
  let norm : NonZeroScalarP256 = { inner: { mont: norm_m } }
  ({ inner: norm }, @proof_kernels.low_s_needs_negation(is_high.to_bool()))
}

///|
/// Branchless low-S normalization for `P-256` (`ECDSA-010`), delegating through
/// the typed quotient `normalize_low_s_typed_p256` (`j ∘ q`).
/// Returns `(s_low, was_high)` where `1 <= s_low <= floor(n / 2)`.
pub fn normalize_low_s_p256(
  s : NonZeroScalarP256,
) -> (NonZeroScalarP256, Bool) {
  let (low, was_high) = normalize_low_s_typed_p256(s)
  (low.as_nonzero(), was_high)
}
