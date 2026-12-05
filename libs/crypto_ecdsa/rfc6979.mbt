///|
/// RFC 6979 §3.2 deterministic nonce derivation using HMAC-SHA-256 (`ECDSA-011`, `ECDSA-012`)
/// for `secp256k1` and `P-256` (`qlen = hlen = 256`, `rlen = 32`), paired with
/// single-use nonce leases (`Bone 5b`) and sealed read-only raw signature outputs (`Bone 4b`).

///|
/// Default inclusive retry ceiling for RFC 6979 zero-component (`r == 0` or `s == 0`) retries
/// (`ECDSA-012`, `A6`, `B1`): bound directly to the proved `@proof_kernels.RFC6979_CANONICAL_MAX_RETRIES`.
pub const MAX_RFC6979_RETRIES : Int = @proof_kernels.RFC6979_CANONICAL_MAX_RETRIES

///|
/// Typed zero-component (`r == 0` or `s == 0`) handling policy (`ECDSA-012`, `profile-matrix.md`).
#derive(Eq, Debug)
pub(all) enum ZeroComponentPolicy {
  /// Advance RFC 6979 DRBG state up to `max_retries` (clamped by `MAX_RFC6979_RETRIES`).
  Rfc6979Retry(Int)
  /// FIPS 186-5 §6.4.1 fail-closed: abort without releasing or retrying.
  FipsFailClosed
}

///|
/// Typed fail-closed error for single-use ECDSA nonce lease consumption (`Bone 5b`).
#derive(Eq, Debug)
pub(all) enum NonceLeaseError {
  /// The nonce lease has already been consumed; any second use attempt fails closed.
  NonceAlreadyConsumed
  /// Signing with this nonce produced `r == 0` or `s == 0`; the lease remains consumed.
  ZeroSignatureComponent
  /// Underlying nonce derivation or vault operation failed.
  DerivationFailed(@crypto_types.ProtocolErrorCode)
}

///|
fn wipe_byte_array(buf : FixedArray[Byte]) -> Unit {
  for i = 0; i < buf.length(); i = i + 1 {
    buf[i] = b'\x00'
  }
}

///|
/// Teaching/test RFC 6979 §3.2 nonce derivation exit for `secp256k1` (`D1`, `D10`, `A6`, `B1`).
/// Marked `#internal(nonce_exit, ...)` so external modules fail `--deny-warn` unless
/// explicitly opted in. Enforces the proved inclusive retry fence `0 <= retry_idx <= MAX_RFC6979_RETRIES`
/// via `@proof_kernels.rfc6979_retry_allowed` / `rfc6979_retry_exhausted`.
/// Production callers MUST use `EcdsaCustodySigner` (`GuardedSecretVault`).
#internal(nonce_exit, "teaching/test RFC 6979 nonce exit only")
pub fn derive_k_secp256k1(
  d : @field.SecretScalarSecp256k1,
  digest : @crypto_types.Digest32,
  retry_idx? : Int = 0,
) -> Result[@field.SecretScalarSecp256k1, @crypto_types.ProtocolErrorCode] {
  if retry_idx < 0 {
    return Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
  }
  if !@proof_kernels.rfc6979_retry_allowed(retry_idx, MAX_RFC6979_RETRIES) ||
    @proof_kernels.rfc6979_retry_exhausted(retry_idx, MAX_RFC6979_RETRIES) {
    return Err(@crypto_types.ProtocolErrorCode::SizeLimitExceeded)
  }
  d.derive_rfc6979_k(digest, retry_idx~)
}

///|
/// Teaching/test RFC 6979 §3.2 nonce derivation exit for `P-256` (`D1`, `D10`, `A6`, `B1`).
/// Marked `#internal(nonce_exit, ...)` so external modules fail `--deny-warn` unless
/// explicitly opted in. Enforces the proved inclusive retry fence `0 <= retry_idx <= MAX_RFC6979_RETRIES`
/// via `@proof_kernels.rfc6979_retry_allowed` / `rfc6979_retry_exhausted`.
/// Production callers MUST use `EcdsaCustodySigner` (`GuardedSecretVault`).
#internal(nonce_exit, "teaching/test RFC 6979 nonce exit only")
pub fn derive_k_p256(
  d : @field.SecretScalarP256,
  digest : @crypto_types.Digest32,
  retry_idx? : Int = 0,
) -> Result[@field.SecretScalarP256, @crypto_types.ProtocolErrorCode] {
  if retry_idx < 0 {
    return Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
  }
  if !@proof_kernels.rfc6979_retry_allowed(retry_idx, MAX_RFC6979_RETRIES) ||
    @proof_kernels.rfc6979_retry_exhausted(retry_idx, MAX_RFC6979_RETRIES) {
    return Err(@crypto_types.ProtocolErrorCode::SizeLimitExceeded)
  }
  d.derive_rfc6979_k(digest, retry_idx~)
}

///|
/// Package-sealed single-use `secp256k1` ECDSA nonce lease (`Bone 5b`).
/// - All fields are `priv` (cannot be forged or copied externally).
/// - Intentionally omits `Debug`, `Show`, and `Eq` so the secret nonce cannot leak.
/// - Any second consumption attempt fails closed with `Err(NonceAlreadyConsumed)`.
pub struct NonceLeaseSecp256k1 {
  priv mut secret : @field.SecretScalarSecp256k1?
  priv mut consumed : Bool
}

///|
fn NonceLeaseSecp256k1::issue(
  k : @field.SecretScalarSecp256k1,
) -> NonceLeaseSecp256k1 {
  { secret: Some(k), consumed: false }
}

///|
pub fn NonceLeaseSecp256k1::is_consumed(self : NonceLeaseSecp256k1) -> Bool {
  self.consumed
}

///|
fn NonceLeaseSecp256k1::consume_once(
  self : NonceLeaseSecp256k1,
) -> Result[@field.SecretScalarSecp256k1, NonceLeaseError] {
  if self.consumed {
    return Err(NonceAlreadyConsumed)
  }
  match self.secret {
    None => {
      self.consumed = true
      Err(NonceAlreadyConsumed)
    }
    Some(k) => {
      self.consumed = true
      self.secret = None
      Ok(k)
    }
  }
}

///|
/// Consume this single-use `secp256k1` nonce lease once to derive the public
/// nonce commitment `r = x(k * G) mod n` without exposing `k`.
/// Any subsequent call on the same lease fails closed with `Err(NonceAlreadyConsumed)`.
pub fn NonceLeaseSecp256k1::consume_for_r(
  self : NonceLeaseSecp256k1,
) -> Result[@field.FnSecp256k1, NonceLeaseError] {
  let k_sec = match self.consume_once() {
    Ok(k) => k
    Err(e) => return Err(e)
  }
  let r_opt = @curve.scalar_mul_base_ct_secp256k1(k_sec).to_affine_ct()
  let r_pt = r_opt.unwrap_or(@curve.generator_secp256k1())
  if !r_opt.is_some() {
    Err(ZeroSignatureComponent)
  } else {
    Ok(@field.fp_to_fn_secp256k1(r_pt.x()))
  }
}

///|
/// Consume this single-use `secp256k1` nonce lease once to produce a sealed
/// `RawSignedSecp256k1` under `low_s` policy without exposing `k`.
/// Any subsequent call on the same lease fails closed with `Err(NonceAlreadyConsumed)`.
pub fn NonceLeaseSecp256k1::consume_sign_raw(
  self : NonceLeaseSecp256k1,
  d : @field.SecretScalarSecp256k1,
  digest : @crypto_types.Digest32,
  low_s : LowSPolicy,
) -> Result[RawSignedSecp256k1, NonceLeaseError] {
  let k_sec = match self.consume_once() {
    Ok(k) => k
    Err(e) => return Err(e)
  }
  let r_opt = @curve.scalar_mul_base_ct_secp256k1(k_sec).to_affine_ct()
  let r_pt = r_opt.unwrap_or(@curve.generator_secp256k1())
  let r_fn = @field.FnSecp256k1::ct_select(
    r_opt.is_some_choice(),
    @field.fp_to_fn_secp256k1(r_pt.x()),
    @field.FnSecp256k1::zero(),
  )
  let r_nz = match r_fn.to_nonzero() {
    Some(v) => v
    None => return Err(ZeroSignatureComponent)
  }
  let z = @field.bits2int_mod_n_secp256k1(digest)
  let s_nz = match
    @field.SecretScalarSecp256k1::ct_sign_s(k_sec, r_nz, d, z) {
    Some(v) => v
    None => return Err(ZeroSignatureComponent)
  }
  Ok(RawSignedSecp256k1::from_raw_components(r_nz, s_nz, low_s, 0))
}

///|
/// Derive a single-use RFC 6979 §3.2 `NonceLeaseSecp256k1` for deterministic vector checks.
/// The underlying secret nonce `k` is sealed inside the lease and cannot be extracted or reused.
pub fn derive_nonce_lease_secp256k1(
  d : @field.SecretScalarSecp256k1,
  digest : @crypto_types.Digest32,
  retry_idx? : Int = 0,
) -> Result[NonceLeaseSecp256k1, @crypto_types.ProtocolErrorCode] {
  match derive_k_secp256k1(d, digest, retry_idx~) {
    Ok(k) => Ok(NonceLeaseSecp256k1::issue(k))
    Err(e) => Err(e)
  }
}

///|
/// Package-sealed single-use `P-256` ECDSA nonce lease (`Bone 5b`).
/// - All fields are `priv` (cannot be forged or copied externally).
/// - Intentionally omits `Debug`, `Show`, and `Eq` so the secret nonce cannot leak.
/// - Any second consumption attempt fails closed with `Err(NonceAlreadyConsumed)`.
pub struct NonceLeaseP256 {
  priv mut secret : @field.SecretScalarP256?
  priv mut consumed : Bool
}

///|
fn NonceLeaseP256::issue(k : @field.SecretScalarP256) -> NonceLeaseP256 {
  { secret: Some(k), consumed: false }
}

///|
pub fn NonceLeaseP256::is_consumed(self : NonceLeaseP256) -> Bool {
  self.consumed
}

///|
fn NonceLeaseP256::consume_once(
  self : NonceLeaseP256,
) -> Result[@field.SecretScalarP256, NonceLeaseError] {
  if self.consumed {
    return Err(NonceAlreadyConsumed)
  }
  match self.secret {
    None => {
      self.consumed = true
      Err(NonceAlreadyConsumed)
    }
    Some(k) => {
      self.consumed = true
      self.secret = None
      Ok(k)
    }
  }
}

///|
/// Consume this single-use `P-256` nonce lease once to derive the public
/// nonce commitment `r = x(k * G) mod n` without exposing `k`.
/// Any subsequent call on the same lease fails closed with `Err(NonceAlreadyConsumed)`.
pub fn NonceLeaseP256::consume_for_r(
  self : NonceLeaseP256,
) -> Result[@field.FnP256, NonceLeaseError] {
  let k_sec = match self.consume_once() {
    Ok(k) => k
    Err(e) => return Err(e)
  }
  let r_opt = @curve.scalar_mul_base_ct_p256(k_sec).to_affine_ct()
  let r_pt = r_opt.unwrap_or(@curve.generator_p256())
  if !r_opt.is_some() {
    Err(ZeroSignatureComponent)
  } else {
    Ok(@field.fp_to_fn_p256(r_pt.x()))
  }
}

///|
/// Consume this single-use `P-256` nonce lease once to produce a sealed
/// `RawSignedP256` under `low_s` policy without exposing `k`.
/// Any subsequent call on the same lease fails closed with `Err(NonceAlreadyConsumed)`.
pub fn NonceLeaseP256::consume_sign_raw(
  self : NonceLeaseP256,
  d : @field.SecretScalarP256,
  digest : @crypto_types.Digest32,
  low_s : LowSPolicy,
) -> Result[RawSignedP256, NonceLeaseError] {
  let k_sec = match self.consume_once() {
    Ok(k) => k
    Err(e) => return Err(e)
  }
  let r_opt = @curve.scalar_mul_base_ct_p256(k_sec).to_affine_ct()
  let r_pt = r_opt.unwrap_or(@curve.generator_p256())
  let r_fn = @field.FnP256::ct_select(
    r_opt.is_some_choice(),
    @field.fp_to_fn_p256(r_pt.x()),
    @field.FnP256::zero(),
  )
  let r_nz = match r_fn.to_nonzero() {
    Some(v) => v
    None => return Err(ZeroSignatureComponent)
  }
  let z = @field.bits2int_mod_n_p256(digest)
  let s_nz = match @field.SecretScalarP256::ct_sign_s(k_sec, r_nz, d, z) {
    Some(v) => v
    None => return Err(ZeroSignatureComponent)
  }
  Ok(RawSignedP256::from_raw_components(r_nz, s_nz, low_s, 0))
}

///|
/// Derive a single-use RFC 6979 §3.2 `NonceLeaseP256` for deterministic vector checks.
/// The underlying secret nonce `k` is sealed inside the lease and cannot be extracted or reused.
pub fn derive_nonce_lease_p256(
  d : @field.SecretScalarP256,
  digest : @crypto_types.Digest32,
  retry_idx? : Int = 0,
) -> Result[NonceLeaseP256, @crypto_types.ProtocolErrorCode] {
  match derive_k_p256(d, digest, retry_idx~) {
    Ok(k) => Ok(NonceLeaseP256::issue(k))
    Err(e) => Err(e)
  }
}

///|
#derive(Eq, Debug)
priv enum SignedSSecp256k1 {
  StrictNormalized(@field.LowSScalarSecp256k1)
  RawAllowed(@field.NonZeroScalarSecp256k1)
}

///|
/// Sealed read-only raw `(r, s, retry_idx_used, was_high_s)` output of core `secp256k1` signing (`Bone 4b`).
/// All fields are private and values are constructed strictly through `from_raw_components`,
/// computing `was_high_s` from the original `s` once via `normalize_low_s_typed_secp256k1`,
/// carrying typed `@field.LowSScalarSecp256k1` under `StrictLowS` and preserving raw `s` under `AllowHighS`.
#derive(Eq, Debug)
pub struct RawSignedSecp256k1 {
  priv r : @field.NonZeroScalarSecp256k1
  priv s_val : SignedSSecp256k1
  priv retry_idx_used : Int
  priv was_high_s : Bool
}

///|
fn RawSignedSecp256k1::from_raw_components(
  r : @field.NonZeroScalarSecp256k1,
  s_raw : @field.NonZeroScalarSecp256k1,
  low_s_policy : LowSPolicy,
  retry_idx_used : Int,
) -> RawSignedSecp256k1 {
  let (s_low, was_high) = @field.normalize_low_s_typed_secp256k1(s_raw)
  let s_val : SignedSSecp256k1 = match low_s_policy {
    StrictLowS => StrictNormalized(s_low)
    AllowHighS => RawAllowed(s_raw)
  }
  { r, s_val, retry_idx_used, was_high_s: was_high }
}

///|
pub fn RawSignedSecp256k1::r(
  self : RawSignedSecp256k1,
) -> @field.NonZeroScalarSecp256k1 {
  self.r
}

///|
pub fn RawSignedSecp256k1::s(
  self : RawSignedSecp256k1,
) -> @field.NonZeroScalarSecp256k1 {
  match self.s_val {
    StrictNormalized(low) => low.as_nonzero()
    RawAllowed(raw) => raw
  }
}

///|
pub fn RawSignedSecp256k1::low_s(
  self : RawSignedSecp256k1,
) -> @field.LowSScalarSecp256k1? {
  match self.s_val {
    StrictNormalized(low) => Some(low)
    RawAllowed(_) => None
  }
}

///|
pub fn RawSignedSecp256k1::retry_idx_used(self : RawSignedSecp256k1) -> Int {
  self.retry_idx_used
}

///|
pub fn RawSignedSecp256k1::was_high_s(self : RawSignedSecp256k1) -> Bool {
  self.was_high_s
}

///|
pub fn RawSignedSecp256k1::low_s_policy(
  self : RawSignedSecp256k1,
) -> LowSPolicy {
  match self.s_val {
    StrictNormalized(_) => StrictLowS
    RawAllowed(_) => AllowHighS
  }
}

///|
pub fn RawSignedSecp256k1::is_low_s_enforced(self : RawSignedSecp256k1) -> Bool {
  self.low_s_policy().requires_low_s()
}

///|
#derive(Eq, Debug)
priv enum SignedSP256 {
  StrictNormalized(@field.LowSScalarP256)
  RawAllowed(@field.NonZeroScalarP256)
}

///|
/// Sealed read-only raw `(r, s, retry_idx_used, was_high_s)` output of core `P-256` signing (`Bone 4b`).
/// All fields are private and values are constructed strictly through `from_raw_components`,
/// computing `was_high_s` from the original `s` once via `normalize_low_s_typed_p256`,
/// carrying typed `@field.LowSScalarP256` under `StrictLowS` and preserving raw `s` under `AllowHighS`
/// (including `P256FipsCustody`).
#derive(Eq, Debug)
pub struct RawSignedP256 {
  priv r : @field.NonZeroScalarP256
  priv s_val : SignedSP256
  priv retry_idx_used : Int
  priv was_high_s : Bool
}

///|
fn RawSignedP256::from_raw_components(
  r : @field.NonZeroScalarP256,
  s_raw : @field.NonZeroScalarP256,
  low_s_policy : LowSPolicy,
  retry_idx_used : Int,
) -> RawSignedP256 {
  let (s_low, was_high) = @field.normalize_low_s_typed_p256(s_raw)
  let s_val : SignedSP256 = match low_s_policy {
    StrictLowS => StrictNormalized(s_low)
    AllowHighS => RawAllowed(s_raw)
  }
  { r, s_val, retry_idx_used, was_high_s: was_high }
}

///|
pub fn RawSignedP256::r(self : RawSignedP256) -> @field.NonZeroScalarP256 {
  self.r
}

///|
pub fn RawSignedP256::s(self : RawSignedP256) -> @field.NonZeroScalarP256 {
  match self.s_val {
    StrictNormalized(low) => low.as_nonzero()
    RawAllowed(raw) => raw
  }
}

///|
pub fn RawSignedP256::low_s(
  self : RawSignedP256,
) -> @field.LowSScalarP256? {
  match self.s_val {
    StrictNormalized(low) => Some(low)
    RawAllowed(_) => None
  }
}

///|
pub fn RawSignedP256::retry_idx_used(self : RawSignedP256) -> Int {
  self.retry_idx_used
}

///|
pub fn RawSignedP256::was_high_s(self : RawSignedP256) -> Bool {
  self.was_high_s
}

///|
pub fn RawSignedP256::low_s_policy(self : RawSignedP256) -> LowSPolicy {
  match self.s_val {
    StrictNormalized(_) => StrictLowS
    RawAllowed(_) => AllowHighS
  }
}

///|
pub fn RawSignedP256::is_low_s_enforced(self : RawSignedP256) -> Bool {
  self.low_s_policy().requires_low_s()
}

///|
priv enum RawAttemptSecp256k1 {
  Signed(RawSignedSecp256k1)
  ZeroR
  ZeroS
}

///|
priv enum RawAttemptP256 {
  Signed(RawSignedP256)
  ZeroR
  ZeroS
}
