///|
/// Pure deterministic 4-target ECDSA verification (`native`, `wasm`, `wasm-gc`, `js`)
/// covering `secp256k1`, `P-256`, Cardano CIP-49 (`Cip49TypedOutcome` / `Cip49VerifyOutcome`),
/// BIP-66/BIP-146, Wycheproof v1, and all explicit curve-tagged profiles in `profile-matrix.md`
/// (`ECDSA-008`, `ECDSA-009`, `ECDSA-010`, `ECDSA-013`, `ECDSA-014`, `CRYPTO-Q1`, `SCR-008`).

///|
/// Typed low-S malleability enforcement policy (`Bone 3`, `Bone 4`).
/// Replaces bare `Bool` parameters across core verification and signing APIs.
#derive(Eq, Debug)
pub(all) enum LowSPolicy {
  /// Require canonical low-S (`1 <= s <= floor(n/2)`), rejecting high-S with `HighSRejected`.
  StrictLowS
  /// Permit both low-S and high-S signatures (SEC 1 / Wycheproof / FIPS 186-5 verify).
  AllowHighS
}

///|
pub fn LowSPolicy::requires_low_s(self : LowSPolicy) -> Bool {
  match self {
    StrictLowS => true
    AllowHighS => false
  }
}

///|
/// Typed ECDSA verification and signing profile (`Bone 3`).
/// Every variant pins one explicit curve, wire encoding, and `LowSPolicy`.
/// Curve-ambiguous untagged profiles are unrepresentable.
#derive(Eq, Debug)
pub(all) enum EcdsaProfile {
  Cip49Secp256k1
  BitcoinDerSecp256k1
  DerSecp256k1
  P1363Secp256k1
  DerP256
  P1363P256
  FipsCustodyP256
  Rfc6979RawTeachingSecp256k1
  Rfc6979RawTeachingP256
}

///|
/// Parse a wire profile identifier string into a typed `EcdsaProfile`.
/// Rejects the legacy bare `"Rfc6979RawTeaching"` ID and all unknown IDs with
/// `Err(UnknownProfile)` strictly before any curve operation.
pub fn EcdsaProfile::parse(
  profile_id : String,
) -> Result[EcdsaProfile, EcdsaMalformedCause] {
  match profile_id {
    "Secp256k1Cip49" => Ok(Cip49Secp256k1)
    "Secp256k1BitcoinDer" => Ok(BitcoinDerSecp256k1)
    "Secp256k1Der" => Ok(DerSecp256k1)
    "Secp256k1P1363" => Ok(P1363Secp256k1)
    "P256Der" => Ok(DerP256)
    "P256P1363" => Ok(P1363P256)
    "P256FipsCustody" => Ok(FipsCustodyP256)
    "Rfc6979RawTeachingSecp256k1" => Ok(Rfc6979RawTeachingSecp256k1)
    "Rfc6979RawTeachingP256" => Ok(Rfc6979RawTeachingP256)
    _ => Err(UnknownProfile)
  }
}

///|
/// Canonical wire identifier string for boundary serialization and journal records.
pub fn EcdsaProfile::profile_id(self : EcdsaProfile) -> String {
  match self {
    Cip49Secp256k1 => "Secp256k1Cip49"
    BitcoinDerSecp256k1 => "Secp256k1BitcoinDer"
    DerSecp256k1 => "Secp256k1Der"
    P1363Secp256k1 => "Secp256k1P1363"
    DerP256 => "P256Der"
    P1363P256 => "P256P1363"
    FipsCustodyP256 => "P256FipsCustody"
    Rfc6979RawTeachingSecp256k1 => "Rfc6979RawTeachingSecp256k1"
    Rfc6979RawTeachingP256 => "Rfc6979RawTeachingP256"
  }
}

///|
/// Elliptic curve bound to this profile.
pub fn EcdsaProfile::curve(self : EcdsaProfile) -> @vocab.EcdsaCurve {
  match self {
    Cip49Secp256k1
    | BitcoinDerSecp256k1
    | DerSecp256k1
    | P1363Secp256k1
    | Rfc6979RawTeachingSecp256k1 => @vocab.EcdsaCurve::Secp256k1
    DerP256
    | P1363P256
    | FipsCustodyP256
    | Rfc6979RawTeachingP256 => @vocab.EcdsaCurve::P256
  }
}

///|
/// Low-S malleability policy bound to this profile (`P256FipsCustody` remains `AllowHighS`).
pub fn EcdsaProfile::low_s_policy(self : EcdsaProfile) -> LowSPolicy {
  match self {
    Cip49Secp256k1 | BitcoinDerSecp256k1 => StrictLowS
    DerSecp256k1
    | P1363Secp256k1
    | DerP256
    | P1363P256
    | FipsCustodyP256
    | Rfc6979RawTeachingSecp256k1
    | Rfc6979RawTeachingP256 => AllowHighS
  }
}

///|
/// Whether this profile is permitted for production custody signing (teaching profiles are verify-only).
pub fn EcdsaProfile::is_custody_signing_profile(self : EcdsaProfile) -> Bool {
  match self {
    Rfc6979RawTeachingSecp256k1 | Rfc6979RawTeachingP256 => false
    _ => true
  }
}

///|
/// Exact 5-variant typed rejection cause for well-formed inputs that fail ECDSA verification (`Bone 3`).
/// Malformed inputs live separately in `EcdsaMalformedCause` / `MalformedInputDetail`.
/// Wire strings are emitted ONLY at boundary encoders via `reason_code()` / `Show`.
#derive(Eq, Debug)
pub(all) enum EcdsaRejectReason {
  ZeroComponent
  OutOfRangeComponent
  HighSRejected
  InfinityResult
  VerifyEquationFailed
}

///|
/// Render exact stable external wire label for boundary serialization ONLY.
pub fn EcdsaRejectReason::reason_code(self : EcdsaRejectReason) -> String {
  match self {
    ZeroComponent => "ZeroComponent"
    OutOfRangeComponent => "OutOfRangeComponent"
    HighSRejected => "HighSRejected"
    InfinityResult => "InfinityResult"
    VerifyEquationFailed => "VerifyEquationFailed"
  }
}

///|
pub impl Show for EcdsaRejectReason with output(self, logger) {
  logger.write_string(self.reason_code())
}

///|
/// Typed malformed-input cause preserving exact external wire labels (`Bone 3`).
#derive(Eq, Debug)
pub(all) enum EcdsaMalformedCause {
  MalformedPubkey33
  MalformedPubkey
  MalformedDigest32
  MalformedSig64
  MalformedDerSignature
  HighSDerSignature
  MalformedPubkeyHex
  MalformedDigestHex
  MalformedSigHex
  UnknownProfile
}

///|
/// Render exact stable external malformed-input wire label for boundary serialization ONLY.
pub fn EcdsaMalformedCause::reason_code(self : EcdsaMalformedCause) -> String {
  match self {
    MalformedPubkey33 => "MalformedPubkey33"
    MalformedPubkey => "MalformedPubkey"
    MalformedDigest32 => "MalformedDigest32"
    MalformedSig64 => "MalformedSig64"
    MalformedDerSignature => "MalformedDerSignature"
    HighSDerSignature => "HighSDerSignature"
    MalformedPubkeyHex => "MalformedPubkeyHex"
    MalformedDigestHex => "MalformedDigestHex"
    MalformedSigHex => "MalformedSigHex"
    UnknownProfile => "UnknownProfile"
  }
}

///|
pub impl Show for EcdsaMalformedCause with output(self, logger) {
  logger.write_string(self.reason_code())
}

///|
/// Sealed malformed-input payload binding a typed `EcdsaMalformedCause` with a non-`Ok`
/// `@crypto_types.ProtocolErrorCode` (`Bone 3`).
/// External packages can inspect via getters but CANNOT construct directly (error `4036`).
#derive(Eq, Debug)
pub struct MalformedInputDetail {
  priv code : @crypto_types.ProtocolErrorCode
  priv cause : EcdsaMalformedCause
}

///|
fn MalformedInputDetail::new(
  code : @crypto_types.ProtocolErrorCode,
  cause : EcdsaMalformedCause,
) -> MalformedInputDetail {
  let effective_code = if code == @crypto_types.ProtocolErrorCode::Ok {
    @crypto_types.ProtocolErrorCode::InvalidEncoding
  } else {
    code
  }
  { code: effective_code, cause }
}

///|
pub fn MalformedInputDetail::code(
  self : MalformedInputDetail,
) -> @crypto_types.ProtocolErrorCode {
  self.code
}

///|
pub fn MalformedInputDetail::cause(
  self : MalformedInputDetail,
) -> EcdsaMalformedCause {
  self.cause
}

///|
pub fn MalformedInputDetail::reason_code(self : MalformedInputDetail) -> String {
  self.cause.reason_code()
}

///|
/// Sealed read-only core mathematical ECDSA verification outcome (`Bone 3`).
/// External callers can exhaustively pattern-match under `--deny-warn` and CANNOT
/// construct variants externally (compile error `4036`).
#derive(Eq, Debug)
pub enum EcdsaVerifyOutcome {
  Valid
  Invalid(EcdsaRejectReason)
}

///|
pub fn EcdsaVerifyOutcome::is_valid(self : EcdsaVerifyOutcome) -> Bool {
  match self {
    Valid => true
    Invalid(_) => false
  }
}

///|
pub fn EcdsaVerifyOutcome::reject_reason(
  self : EcdsaVerifyOutcome,
) -> EcdsaRejectReason? {
  match self {
    Valid => None
    Invalid(reason) => Some(reason)
  }
}

///|
/// Sealed read-only typed Cardano CIP-49 / Plutus V3 `verifyEcdsaSecp256k1Signature`
/// outcome (`Bone 3`, `CRYPTO-Q1`).
/// Separates Plutus `false` (`InvalidSignature(EcdsaRejectReason)`) from Plutus builtin
/// evaluation error (`MalformedInputError(MalformedInputDetail)`).
#derive(Eq, Debug)
pub enum Cip49TypedOutcome {
  Valid
  InvalidSignature(EcdsaRejectReason)
  MalformedInputError(MalformedInputDetail)
}

///|
pub fn Cip49TypedOutcome::is_valid(self : Cip49TypedOutcome) -> Bool {
  match self {
    Valid => true
    InvalidSignature(_) | MalformedInputError(_) => false
  }
}

///|
/// Wire-compatible Cardano CIP-49 / Plutus V3 `verifyEcdsaSecp256k1Signature` outcome (`CRYPTO-Q1`).
/// Preserves string-reason wire compatibility for downstream consumers (`libs/cardano_ledger`,
/// `libs/silverfire_mt`, `libs/silverfire_mt_web`). Derived strictly from `Cip49TypedOutcome`.
#derive(Eq, Debug)
pub(all) enum Cip49VerifyOutcome {
  Valid
  InvalidSignature(String)
  MalformedInputError(@crypto_types.ProtocolErrorCode, String)
}

///|
pub fn Cip49TypedOutcome::to_wire_outcome(
  self : Cip49TypedOutcome,
) -> Cip49VerifyOutcome {
  match self {
    Valid => Cip49VerifyOutcome::Valid
    InvalidSignature(reason) =>
      Cip49VerifyOutcome::InvalidSignature(reason.reason_code())
    MalformedInputError(detail) =>
      Cip49VerifyOutcome::MalformedInputError(
        detail.code(),
        detail.reason_code(),
      )
  }
}

///|
pub fn Cip49TypedOutcome::to_profile_typed(
  self : Cip49TypedOutcome,
) -> ProfileVerifyTyped {
  match self {
    Valid => ProfileVerifyTyped::Valid
    InvalidSignature(reason) => ProfileVerifyTyped::InvalidSignature(reason)
    MalformedInputError(detail) =>
      ProfileVerifyTyped::MalformedInputError(detail)
  }
}

///|
pub fn Cip49TypedOutcome::to_profile_result(
  self : Cip49TypedOutcome,
) -> ProfileVerifyResult {
  ProfileVerifyResult::from_typed(self.to_profile_typed())
}

///|
/// Unified profile verification status tag matching `site/ecdsa-lab/ecdsa-lab.js`.
#derive(Eq, Debug)
pub(all) enum ProfileVerifyOutcome {
  Valid
  InvalidSignature
  MalformedInputError
}

///|
/// Canonical sealed read-only profile verification coproduct (`Bone 3`).
/// External packages can pattern-match exhaustively under `--deny-warn`,
/// and get compile error `4036` if they attempt to forge any variant.
/// Contradictory states such as `Valid` with an error code are unrepresentable.
#derive(Eq, Debug)
pub enum ProfileVerifyTyped {
  Valid
  InvalidSignature(EcdsaRejectReason)
  MalformedInputError(MalformedInputDetail)
}

///|
pub fn ProfileVerifyTyped::is_valid(self : ProfileVerifyTyped) -> Bool {
  match self {
    Valid => true
    InvalidSignature(_) | MalformedInputError(_) => false
  }
}

///|
pub fn ProfileVerifyTyped::status_outcome(
  self : ProfileVerifyTyped,
) -> ProfileVerifyOutcome {
  match self {
    Valid => ProfileVerifyOutcome::Valid
    InvalidSignature(_) => ProfileVerifyOutcome::InvalidSignature
    MalformedInputError(_) => ProfileVerifyOutcome::MalformedInputError
  }
}

///|
pub fn ProfileVerifyTyped::protocol_code(
  self : ProfileVerifyTyped,
) -> @crypto_types.ProtocolErrorCode {
  match self {
    Valid => @crypto_types.ProtocolErrorCode::Ok
    InvalidSignature(_) => @crypto_types.ProtocolErrorCode::InvalidProof
    MalformedInputError(detail) => detail.code()
  }
}

///|
pub fn ProfileVerifyTyped::reason_code(self : ProfileVerifyTyped) -> String {
  match self {
    Valid => "Valid"
    InvalidSignature(reason) => reason.reason_code()
    MalformedInputError(detail) => detail.reason_code()
  }
}

///|
pub fn ProfileVerifyTyped::reject_reason(
  self : ProfileVerifyTyped,
) -> EcdsaRejectReason? {
  match self {
    InvalidSignature(reason) => Some(reason)
    Valid | MalformedInputError(_) => None
  }
}

///|
pub fn ProfileVerifyTyped::malformed_detail(
  self : ProfileVerifyTyped,
) -> MalformedInputDetail? {
  match self {
    MalformedInputError(detail) => Some(detail)
    Valid | InvalidSignature(_) => None
  }
}

///|
pub fn ProfileVerifyTyped::to_result(
  self : ProfileVerifyTyped,
) -> ProfileVerifyResult {
  ProfileVerifyResult::from_typed(self)
}

///|
pub fn ProfileVerifyTyped::to_json_string(self : ProfileVerifyTyped) -> String {
  ProfileVerifyResult::from_typed(self).to_json_string()
}

///|
/// Sealed read-only compatibility wrapper around `ProfileVerifyTyped` (`Bone 3`).
/// External callers can read `.outcome`, `.code`, `.reason`, and named accessors
/// (preserving downstream `silverfire_mt` / `silverfire_mt_web` compatibility),
/// and get compile error `4036` if they attempt direct construction or update.
/// Every value is derived uniquely from `ProfileVerifyTyped`, making `Valid` paired
/// with an error code (or a rejection paired with `Ok`) impossible to construct.
#derive(Eq, Debug)
pub struct ProfileVerifyResult {
  outcome : ProfileVerifyOutcome
  code : @crypto_types.ProtocolErrorCode
  reason : String
  priv typed : ProfileVerifyTyped
}

///|
fn ProfileVerifyResult::from_typed(
  typed : ProfileVerifyTyped,
) -> ProfileVerifyResult {
  {
    outcome: typed.status_outcome(),
    code: typed.protocol_code(),
    reason: typed.reason_code(),
    typed,
  }
}

///|
pub fn ProfileVerifyResult::is_valid(self : ProfileVerifyResult) -> Bool {
  self.typed.is_valid()
}

///|
pub fn ProfileVerifyResult::outcome(
  self : ProfileVerifyResult,
) -> ProfileVerifyOutcome {
  self.outcome
}

///|
pub fn ProfileVerifyResult::code(
  self : ProfileVerifyResult,
) -> @crypto_types.ProtocolErrorCode {
  self.code
}

///|
pub fn ProfileVerifyResult::reason_code(self : ProfileVerifyResult) -> String {
  self.reason
}

///|
pub fn ProfileVerifyResult::as_typed(
  self : ProfileVerifyResult,
) -> ProfileVerifyTyped {
  self.typed
}

///|
pub fn ProfileVerifyResult::reject_reason(
  self : ProfileVerifyResult,
) -> EcdsaRejectReason? {
  self.typed.reject_reason()
}

///|
pub fn ProfileVerifyResult::malformed_detail(
  self : ProfileVerifyResult,
) -> MalformedInputDetail? {
  self.typed.malformed_detail()
}

///|
fn slice_bytes_ecdsa(src : Bytes, offset : Int, len : Int) -> Bytes {
  let out = FixedArray::make(len, b'\x00')
  for i = 0; i < len; i = i + 1 {
    out[i] = src[offset + i]
  }
  Bytes::from_array(out)
}

///|
/// Package-private verification stage counters (`V032-H-010`, `V032-H-013`, `A2-03`).
/// Track compressed-key `sqrt` decompressions, terminal native verify outcomes
/// (`native_valid_calls`, `native_reject_calls`, and their sum `native_verify_calls`),
/// dispatcher fallback dispatches (`portable_fallback_calls`), full portable
/// re-verifications (`portable_reverify_calls`), and single-pass infinity
/// disambiguations (`infinity_disambig_calls`).
#warnings("-unused_value")
let ecdsa_stage_decompress_calls : Ref[Int] = { val: 0 }

///|
#warnings("-unused_value")
let ecdsa_stage_native_verify_calls : Ref[Int] = { val: 0 }

///|
#warnings("-unused_value")
let ecdsa_stage_native_valid_calls : Ref[Int] = { val: 0 }

///|
#warnings("-unused_value")
let ecdsa_stage_native_reject_calls : Ref[Int] = { val: 0 }

///|
#warnings("-unused_value")
let ecdsa_stage_portable_fallback_calls : Ref[Int] = { val: 0 }

///|
#warnings("-unused_value")
let ecdsa_stage_portable_reverify_calls : Ref[Int] = { val: 0 }

///|
#warnings("-unused_value")
let ecdsa_stage_infinity_disambig_calls : Ref[Int] = { val: 0 }

///|
/// Read-only snapshot of public ECDSA verification stage counters (`V032-H-010`, `A2-03`).
#derive(Eq)
pub(all) struct VerifyStageSnapshot {
  decompress_calls : Int
  native_verify_calls : Int
  native_valid_calls : Int
  native_reject_calls : Int
  portable_fallback_calls : Int
  portable_reverify_calls : Int
  infinity_disambig_calls : Int
}

///|
/// Reset public ECDSA verification stage telemetry counters to zero.
pub fn verify_stage_counters_reset() -> Unit {
  ecdsa_stage_decompress_calls.val = 0
  ecdsa_stage_native_verify_calls.val = 0
  ecdsa_stage_native_valid_calls.val = 0
  ecdsa_stage_native_reject_calls.val = 0
  ecdsa_stage_portable_fallback_calls.val = 0
  ecdsa_stage_portable_reverify_calls.val = 0
  ecdsa_stage_infinity_disambig_calls.val = 0
}

///|
/// Snapshot current public ECDSA verification stage telemetry counters.
pub fn verify_stage_counters_snapshot() -> VerifyStageSnapshot {
  {
    decompress_calls: ecdsa_stage_decompress_calls.val,
    native_verify_calls: ecdsa_stage_native_verify_calls.val,
    native_valid_calls: ecdsa_stage_native_valid_calls.val,
    native_reject_calls: ecdsa_stage_native_reject_calls.val,
    portable_fallback_calls: ecdsa_stage_portable_fallback_calls.val,
    portable_reverify_calls: ecdsa_stage_portable_reverify_calls.val,
    infinity_disambig_calls: ecdsa_stage_infinity_disambig_calls.val,
  }
}

///|
let k_verify_p256_p_be : Bytes = @field.p256_p().to_be_bytes()

///|
fn compressed_x_is_lt_modulus_be(pub_33 : Bytes, mod_be : Bytes) -> Bool {
  for i = 0; i < 32; i = i + 1 {
    let a = pub_33[1 + i].to_int()
    let b = mod_be[i].to_int()
    if a < b {
      return true
    }
    if a > b {
      return false
    }
  }
  false
}

///|
fn decode_sec1_secp256k1_counted(
  pub_bytes : Bytes,
) -> Result[@curve.AffinePointSecp256k1, @crypto_types.ProtocolErrorCode] {
  if pub_bytes.length() == 33 &&
    (pub_bytes[0] == b'\x02' || pub_bytes[0] == b'\x03') {
    let x = match
      @field.FpSecp256k1::from_be_bytes(slice_bytes_ecdsa(pub_bytes, 1, 32)) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    ecdsa_stage_decompress_calls.val = ecdsa_stage_decompress_calls.val + 1
    match
      @curve.AffinePointSecp256k1::from_x_with_parity(
        x,
        pub_bytes[0] == b'\x03',
      ) {
      Some(pt) => Ok(pt)
      None => Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
    }
  } else {
    @curve.AffinePointSecp256k1::from_sec1_bytes(pub_bytes)
  }
}

///|
fn decode_sec1_p256_counted(
  pub_bytes : Bytes,
) -> Result[@curve.AffinePointP256, @crypto_types.ProtocolErrorCode] {
  if pub_bytes.length() == 33 &&
    (pub_bytes[0] == b'\x02' || pub_bytes[0] == b'\x03') {
    if !compressed_x_is_lt_modulus_be(pub_bytes, k_verify_p256_p_be) {
      return Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
    }
    ecdsa_stage_decompress_calls.val = ecdsa_stage_decompress_calls.val + 1
  }
  @curve.AffinePointP256::from_sec1_bytes(pub_bytes)
}

///|
/// Direct pure-MoonBit fallback used ONLY when the native verify backend is
/// unavailable or returns an error/retry code (`rc` outside `{0, 1}`).
/// Calls `@curve.verify_linear_comb_secp256k1` directly so it NEVER re-enters
/// native FFI (eliminating the 3-pass native -> portable -> native -> portable loop).
#warnings("-unused_value")
fn verify_core_secp256k1_portable_no_ffi(
  q : @curve.AffinePointSecp256k1,
  digest : @crypto_types.Digest32,
  r_nz : @field.NonZeroScalarSecp256k1,
  s_nz : @field.NonZeroScalarSecp256k1,
) -> EcdsaVerifyOutcome {
  ecdsa_stage_portable_reverify_calls.val = ecdsa_stage_portable_reverify_calls.val +
    1
  let z = @field.bits2int_mod_n_secp256k1(digest)
  let w = s_nz.inv_public().to_fn()
  let u1 = z.mul(w)
  let u2 = r_nz.to_fn().mul(w)
  let r_proj = @curve.verify_linear_comb_secp256k1(u1, u2, q)
  match r_proj.to_affine() {
    None => Invalid(InfinityResult)
    Some(pt) =>
      if @field.fp_to_fn_secp256k1(pt.x()) == r_nz.to_fn() {
        Valid
      } else {
        Invalid(VerifyEquationFailed)
      }
  }
}

///|
/// Dispatch a native 4-code ECDSA status (`0 = SFJ_OK`, `1 = SFJ_INVALID`,
/// `2 = SFJ_RETRY`, `3 = SFJ_ERROR`, `-1 = backend unavailable`) per
/// `receipts/verification-precedence-v032.json` (`V032-H-010`, `C02-F02`, `C03-R8`,
/// `A2-01`, `A2-03`).
/// Preserves internal native ABI codes `0..3` without allocating any new code:
/// - `rc == 0`: terminal `Valid` (`native_valid_calls += 1`, `native_verify_calls += 1`,
///   `0` fallback passes). ONLY `rc == 0` is accepted natively as `Valid`.
/// - `rc == 1`: terminal native reject (`native_reject_calls += 1`, `native_verify_calls += 1`,
///   NEVER `Valid`). Returns `VerifyEquationFailed` immediately when `z == 0` (`0` fallback
///   and `0` disambig passes); otherwise executes at most ONE single-point comb infinity
///   disambiguation `[-z * r^-1 mod n]G == Q` (ZERO second native call, ZERO portable fallback).
/// - `rc == -1 | 2 | 3`: documented ambiguous/unavailable/retry/error status; increments
///   `portable_fallback_calls += 1` (NEVER `native_verify_calls`) and runs ONE direct portable
///   fallback without re-entering native FFI.
/// - `_` (unknown/out-of-range status): increments `portable_fallback_calls += 1`, classifies
///   reject reason via portable check, and ALWAYS fails closed (NEVER returns `Valid`).
/// Kept pure-MoonBit for 4-target whitebox verification.
#warnings("-unused_value")
fn dispatch_native_ecdsa_status_secp256k1(
  rc : Int,
  q : @curve.AffinePointSecp256k1,
  digest : @crypto_types.Digest32,
  r_nz : @field.NonZeroScalarSecp256k1,
  s_nz : @field.NonZeroScalarSecp256k1,
) -> EcdsaVerifyOutcome {
  match rc {
    0 => {
      ecdsa_stage_native_valid_calls.val = ecdsa_stage_native_valid_calls.val + 1
      ecdsa_stage_native_verify_calls.val = ecdsa_stage_native_verify_calls.val +
        1
      Valid
    }
    1 => {
      ecdsa_stage_native_reject_calls.val = ecdsa_stage_native_reject_calls.val +
        1
      ecdsa_stage_native_verify_calls.val = ecdsa_stage_native_verify_calls.val +
        1
      let z = @field.bits2int_mod_n_secp256k1(digest)
      if z.to_nonzero() is None {
        return Invalid(VerifyEquationFailed)
      }
      ecdsa_stage_infinity_disambig_calls.val = ecdsa_stage_infinity_disambig_calls.val +
        1
      let k_inf = z.mul(r_nz.inv_public().to_fn()).neg()
      if @curve.scalar_mul_base_public_secp256k1(k_inf) ==
        @curve.ProjectivePointSecp256k1::from_affine(q) {
        Invalid(InfinityResult)
      } else {
        Invalid(VerifyEquationFailed)
      }
    }
    -1 | 2 | 3 => {
      ecdsa_stage_portable_fallback_calls.val = ecdsa_stage_portable_fallback_calls.val +
        1
      verify_core_secp256k1_portable_no_ffi(q, digest, r_nz, s_nz)
    }
    _ => {
      ecdsa_stage_portable_fallback_calls.val = ecdsa_stage_portable_fallback_calls.val +
        1
      match verify_core_secp256k1_portable_no_ffi(q, digest, r_nz, s_nz) {
        Invalid(reason) => Invalid(reason)
        Valid => Invalid(VerifyEquationFailed)
      }
    }
  }
}

///|
#warnings("-unused_value")
fn verify_core_secp256k1_portable(
  q : @curve.AffinePointSecp256k1,
  digest : @crypto_types.Digest32,
  r_nz : @field.NonZeroScalarSecp256k1,
  s_nz : @field.NonZeroScalarSecp256k1,
) -> EcdsaVerifyOutcome {
  ecdsa_stage_portable_reverify_calls.val = ecdsa_stage_portable_reverify_calls.val +
    1
  let z = @field.bits2int_mod_n_secp256k1(digest)
  let w = s_nz.inv_public().to_fn()
  let u1 = z.mul(w)
  let u2 = r_nz.to_fn().mul(w)
  match @curve.verify_x_matches_r_secp256k1(u1, u2, q, r_nz) {
    InfinityResult => Invalid(InfinityResult)
    Matches => Valid
    Mismatch => Invalid(VerifyEquationFailed)
  }
}

///|
/// Pure core `secp256k1` ECDSA verification (`ECDSA-013`, `Bone 3`).
pub fn verify_core_secp256k1(
  q : @curve.AffinePointSecp256k1,
  digest : @crypto_types.Digest32,
  r : @field.FnSecp256k1,
  s : @field.FnSecp256k1,
  low_s : LowSPolicy,
) -> EcdsaVerifyOutcome {
  let r_nz = match r.to_nonzero() {
    Some(v) => v
    None => return Invalid(ZeroComponent)
  }
  let s_nz = match s.to_nonzero() {
    Some(v) => v
    None => return Invalid(ZeroComponent)
  }
  match low_s {
    StrictLowS =>
      if !@field.is_low_s_secp256k1(s_nz) {
        return Invalid(HighSRejected)
      }
    AllowHighS => ()
  }
  verify_core_secp256k1_fast(q, digest, r_nz, s_nz)
}

///|
/// Direct pure-MoonBit P-256 fallback used ONLY when the native verify backend is
/// unavailable or returns an error/retry code (`rc` outside `{0, 1}`).
/// Never re-enters native FFI.
#warnings("-unused_value")
fn verify_core_p256_portable_no_ffi(
  q : @curve.AffinePointP256,
  digest : @crypto_types.Digest32,
  r_nz : @field.NonZeroScalarP256,
  s_nz : @field.NonZeroScalarP256,
) -> EcdsaVerifyOutcome {
  ecdsa_stage_portable_reverify_calls.val = ecdsa_stage_portable_reverify_calls.val +
    1
  let z = @field.bits2int_mod_n_p256(digest)
  let w = s_nz.inv_public().to_fn()
  let u1 = z.mul(w)
  let u2 = r_nz.to_fn().mul(w)
  let r_proj = @curve.verify_linear_comb_p256(u1, u2, q)
  match r_proj.to_affine() {
    None => Invalid(InfinityResult)
    Some(pt) =>
      if @field.fp_to_fn_p256(pt.x()) == r_nz.to_fn() {
        Valid
      } else {
        Invalid(VerifyEquationFailed)
      }
  }
}

///|
/// Dispatch a native 4-code P-256 ECDSA status (`0..3`, `-1`) per
/// `receipts/verification-precedence-v032.json` (`V032-H-010`, `C02-F02`, `C03-R8`,
/// `A2-01`, `A2-03`).
/// Mirrors `dispatch_native_ecdsa_status_secp256k1`: ONLY `rc == 0` yields native
/// `Valid`, `rc == 1` disambiguates `InfinityResult` vs `VerifyEquationFailed`
/// without portable fallback, `rc in {-1, 2, 3}` performs ONE direct portable
/// fallback (`portable_fallback_calls += 1`, `native_verify_calls` unchanged), and
/// any unknown/out-of-range `rc` fails closed (NEVER returns `Valid`).
/// Kept pure-MoonBit for 4-target whitebox verification.
#warnings("-unused_value")
fn dispatch_native_ecdsa_status_p256(
  rc : Int,
  q : @curve.AffinePointP256,
  digest : @crypto_types.Digest32,
  r_nz : @field.NonZeroScalarP256,
  s_nz : @field.NonZeroScalarP256,
) -> EcdsaVerifyOutcome {
  match rc {
    0 => {
      ecdsa_stage_native_valid_calls.val = ecdsa_stage_native_valid_calls.val + 1
      ecdsa_stage_native_verify_calls.val = ecdsa_stage_native_verify_calls.val +
        1
      Valid
    }
    1 => {
      ecdsa_stage_native_reject_calls.val = ecdsa_stage_native_reject_calls.val +
        1
      ecdsa_stage_native_verify_calls.val = ecdsa_stage_native_verify_calls.val +
        1
      let z = @field.bits2int_mod_n_p256(digest)
      if z.to_nonzero() is None {
        return Invalid(VerifyEquationFailed)
      }
      ecdsa_stage_infinity_disambig_calls.val = ecdsa_stage_infinity_disambig_calls.val +
        1
      let k_inf = z.mul(r_nz.inv_public().to_fn()).neg()
      if @curve.scalar_mul_base_public_p256(k_inf) ==
        @curve.ProjectivePointP256::from_affine(q) {
        Invalid(InfinityResult)
      } else {
        Invalid(VerifyEquationFailed)
      }
    }
    -1 | 2 | 3 => {
      ecdsa_stage_portable_fallback_calls.val = ecdsa_stage_portable_fallback_calls.val +
        1
      verify_core_p256_portable_no_ffi(q, digest, r_nz, s_nz)
    }
    _ => {
      ecdsa_stage_portable_fallback_calls.val = ecdsa_stage_portable_fallback_calls.val +
        1
      match verify_core_p256_portable_no_ffi(q, digest, r_nz, s_nz) {
        Invalid(reason) => Invalid(reason)
        Valid => Invalid(VerifyEquationFailed)
      }
    }
  }
}

///|
#warnings("-unused_value")
fn verify_core_p256_portable(
  q : @curve.AffinePointP256,
  digest : @crypto_types.Digest32,
  r_nz : @field.NonZeroScalarP256,
  s_nz : @field.NonZeroScalarP256,
) -> EcdsaVerifyOutcome {
  ecdsa_stage_portable_reverify_calls.val = ecdsa_stage_portable_reverify_calls.val +
    1
  let z = @field.bits2int_mod_n_p256(digest)
  let w = s_nz.inv_public().to_fn()
  let u1 = z.mul(w)
  let u2 = r_nz.to_fn().mul(w)
  match @curve.verify_x_matches_r_p256(u1, u2, q, r_nz) {
    InfinityResult => Invalid(InfinityResult)
    Matches => Valid
    Mismatch => Invalid(VerifyEquationFailed)
  }
}

///|
/// Pure core `P-256` ECDSA verification (`ECDSA-013`, `Bone 3`).
pub fn verify_core_p256(
  q : @curve.AffinePointP256,
  digest : @crypto_types.Digest32,
  r : @field.FnP256,
  s : @field.FnP256,
  low_s : LowSPolicy,
) -> EcdsaVerifyOutcome {
  let r_nz = match r.to_nonzero() {
    Some(v) => v
    None => return Invalid(ZeroComponent)
  }
  let s_nz = match s.to_nonzero() {
    Some(v) => v
    None => return Invalid(ZeroComponent)
  }
  match low_s {
    StrictLowS =>
      if !@field.is_low_s_p256(s_nz) {
        return Invalid(HighSRejected)
      }
    AllowHighS => ()
  }
  verify_core_p256_fast(q, digest, r_nz, s_nz)
}

///|
/// Canonical typed Cardano CIP-49 / Plutus V3 `verifyEcdsaSecp256k1Signature`
/// (`Bone 3`, `CRYPTO-Q1`, `ECDSA-009`, `ECDSA-010`).
/// - Rejects `pubkey_33.len != 33`, non-compressed tag, invalid/off-curve pubkey,
///   `digest_32.len != 32`, `sig_64.len != 64`, OR `r >= n` / `s >= n` (per `libsecp256k1`
///   `secp256k1_ecdsa_signature_parse_compact` and Plutus `builtins3.tex`) as
///   `MalformedInputError` (Plutus Phase-2 evaluation error), preserving exact decision
///   order, protocol codes (`1001`/`1002`), and typed `EcdsaMalformedCause`.
/// - Rejects `r == 0`, `s == 0`, high-S (`floor(n/2) < s < n`), `R == O`, or equation
///   failure as `InvalidSignature(EcdsaRejectReason)` (catchable Plutus `false`).
pub fn verify_secp256k1_cip49_typed(
  pubkey_33 : Bytes,
  digest_32 : Bytes,
  sig_64 : Bytes,
) -> Cip49TypedOutcome {
  if pubkey_33.length() < 33 {
    return MalformedInputError(
      MalformedInputDetail::new(
        @crypto_types.ProtocolErrorCode::InvalidEncoding,
        MalformedPubkey33,
      ),
    )
  }
  if pubkey_33.length() > 33 {
    return MalformedInputError(
      MalformedInputDetail::new(
        @crypto_types.ProtocolErrorCode::TrailingBytes,
        MalformedPubkey33,
      ),
    )
  }
  if pubkey_33[0] != b'\x02' && pubkey_33[0] != b'\x03' {
    return MalformedInputError(
      MalformedInputDetail::new(
        @crypto_types.ProtocolErrorCode::InvalidEncoding,
        MalformedPubkey33,
      ),
    )
  }
  let q = match decode_sec1_secp256k1_counted(pubkey_33) {
    Ok(pt) => pt
    Err(e) =>
      return MalformedInputError(
        MalformedInputDetail::new(e, MalformedPubkey33),
      )
  }
  if digest_32.length() < 32 {
    return MalformedInputError(
      MalformedInputDetail::new(
        @crypto_types.ProtocolErrorCode::InvalidEncoding,
        MalformedDigest32,
      ),
    )
  }
  if digest_32.length() > 32 {
    return MalformedInputError(
      MalformedInputDetail::new(
        @crypto_types.ProtocolErrorCode::TrailingBytes,
        MalformedDigest32,
      ),
    )
  }
  let digest = match @crypto_types.Digest32::from_bytes(digest_32) {
    Some(d) => d
    None =>
      return MalformedInputError(
        MalformedInputDetail::new(
          @crypto_types.ProtocolErrorCode::InvalidEncoding,
          MalformedDigest32,
        ),
      )
  }
  if sig_64.length() < 64 {
    return MalformedInputError(
      MalformedInputDetail::new(
        @crypto_types.ProtocolErrorCode::InvalidEncoding,
        MalformedSig64,
      ),
    )
  }
  if sig_64.length() > 64 {
    return MalformedInputError(
      MalformedInputDetail::new(
        @crypto_types.ProtocolErrorCode::TrailingBytes,
        MalformedSig64,
      ),
    )
  }
  // Per libsecp256k1 `secp256k1_ecdsa_signature_parse_compact` and Cardano `builtins3.tex`:
  // r >= n or s >= n is a signature parse error -> Plutus evaluation error (`MalformedInputError`).
  // r == 0 or s == 0 parses cleanly (0 < n) and fails verification -> Plutus `False` (`InvalidSignature`).
  let r = match
    @field.FnSecp256k1::from_be_bytes(slice_bytes_ecdsa(sig_64, 0, 32)) {
    Ok(v) => v
    Err(_) =>
      return MalformedInputError(
        MalformedInputDetail::new(
          @crypto_types.ProtocolErrorCode::InvalidEncoding,
          MalformedSig64,
        ),
      )
  }
  let s = match
    @field.FnSecp256k1::from_be_bytes(slice_bytes_ecdsa(sig_64, 32, 32)) {
    Ok(v) => v
    Err(_) =>
      return MalformedInputError(
        MalformedInputDetail::new(
          @crypto_types.ProtocolErrorCode::InvalidEncoding,
          MalformedSig64,
        ),
      )
  }
  match verify_core_secp256k1(q, digest, r, s, StrictLowS) {
    Valid => Valid
    Invalid(reason) => InvalidSignature(reason)
  }
}

///|
/// Wire-compatible Cardano CIP-49 / Plutus V3 `verifyEcdsaSecp256k1Signature`
/// (`CRYPTO-Q1`, `ECDSA-009`, `ECDSA-010`).
/// Thin boundary adapter over `verify_secp256k1_cip49_typed`.
pub fn verify_secp256k1_cip49(
  pubkey_33 : Bytes,
  digest_32 : Bytes,
  sig_64 : Bytes,
) -> Cip49VerifyOutcome {
  verify_secp256k1_cip49_typed(pubkey_33, digest_32, sig_64).to_wire_outcome()
}

///|
fn decode_digest_32_typed(
  digest_32 : Bytes,
) -> Result[@crypto_types.Digest32, ProfileVerifyTyped] {
  if digest_32.length() < 32 {
    return Err(
      MalformedInputError(
        MalformedInputDetail::new(
          @crypto_types.ProtocolErrorCode::InvalidEncoding,
          MalformedDigest32,
        ),
      ),
    )
  }
  if digest_32.length() > 32 {
    return Err(
      MalformedInputError(
        MalformedInputDetail::new(
          @crypto_types.ProtocolErrorCode::TrailingBytes,
          MalformedDigest32,
        ),
      ),
    )
  }
  match @crypto_types.Digest32::from_bytes(digest_32) {
    Some(d) => Ok(d)
    None =>
      Err(
        MalformedInputError(
          MalformedInputDetail::new(
            @crypto_types.ProtocolErrorCode::InvalidEncoding,
            MalformedDigest32,
          ),
        ),
      )
  }
}

///|
/// Decode a BIP-66 ASN.1 DER ECDSA signature matching Bitcoin Core `IsValidSignatureEncoding`
/// via the shared `@proof_kernels`-verified framing kernel in `@codec.decode_ecdsa_der_bip66`
/// (`V032-H-011`, `C02-F03`). Accepts canonical zero integers `02 01 00` so scalar range,
/// BIP-146 high-S, and `ZeroComponent` policies apply at the `BitcoinDerSecp256k1` boundary.
fn decode_bitcoin_bip66_der(
  der : Bytes,
) -> Result[@codec.RawEcdsaSignature, @crypto_types.ProtocolErrorCode] {
  try {
    Ok(@codec.decode_ecdsa_der_bip66(der))
  } catch {
    e => Err(e.code())
  }
}

///|
/// Bitcoin Core BIP-66 + BIP-146 (`SCRIPT_VERIFY_DERSIG | SCRIPT_VERIFY_LOW_S`) verifier:
/// - BIP-66 structural DER errors -> `MalformedInputError(_, MalformedDerSignature)`
/// - BIP-66 canonical zero integer `02 01 00` (with non-high `s`) -> `InvalidSignature(ZeroComponent)` (CHECKSIG `false`)
/// - BIP-146 high-S (`floor(n/2) < s < n`) -> `MalformedInputError(InvalidEncoding, HighSDerSignature)` (`SCRIPT_ERR_SIG_HIGH_S`)
/// - `r >= n` or `s >= n` -> `InvalidSignature(OutOfRangeComponent)` (CHECKSIG `false`)
fn verify_secp256k1_bitcoin_der_typed(
  pub_bytes : Bytes,
  digest_32 : Bytes,
  der_sig : Bytes,
) -> ProfileVerifyTyped {
  let q = match decode_sec1_secp256k1_counted(pub_bytes) {
    Ok(pt) => pt
    Err(code) =>
      return MalformedInputError(
        MalformedInputDetail::new(code, MalformedPubkey),
      )
  }
  let digest = match decode_digest_32_typed(digest_32) {
    Ok(d) => d
    Err(r) => return r
  }
  let raw = match decode_bitcoin_bip66_der(der_sig) {
    Ok(v) => v
    Err(code) =>
      return MalformedInputError(
        MalformedInputDetail::new(code, MalformedDerSignature),
      )
  }
  let r = match @field.FnSecp256k1::from_be_bytes(raw.r) {
    Ok(v) => v
    Err(_) => return InvalidSignature(OutOfRangeComponent)
  }
  let s = match @field.FnSecp256k1::from_be_bytes(raw.s) {
    Ok(v) => v
    Err(_) => return InvalidSignature(OutOfRangeComponent)
  }
  // BIP-146 `IsLowDERSignature` runs before `secp256k1_ecdsa_verify`:
  // high-S is an encoding error (`SCRIPT_ERR_SIG_HIGH_S` -> `MalformedInputError`),
  // whereas `s == 0` is not high-S and falls through to `InvalidSignature(ZeroComponent)`.
  match s.to_nonzero() {
    Some(s_nz) =>
      if !@field.is_low_s_secp256k1(s_nz) {
        return MalformedInputError(
          MalformedInputDetail::new(
            @crypto_types.ProtocolErrorCode::InvalidEncoding,
            HighSDerSignature,
          ),
        )
      }
    None => ()
  }
  match verify_core_secp256k1(q, digest, r, s, StrictLowS) {
    Valid => Valid
    Invalid(reason) => InvalidSignature(reason)
  }
}

///|
fn verify_secp256k1_der_typed(
  pub_bytes : Bytes,
  digest_32 : Bytes,
  der_sig : Bytes,
  low_s : LowSPolicy,
) -> ProfileVerifyTyped {
  let q = match decode_sec1_secp256k1_counted(pub_bytes) {
    Ok(pt) => pt
    Err(code) =>
      return MalformedInputError(
        MalformedInputDetail::new(code, MalformedPubkey),
      )
  }
  let digest = match decode_digest_32_typed(digest_32) {
    Ok(d) => d
    Err(r) => return r
  }
  let raw = try {
    @codec.decode_ecdsa_der_strict(der_sig)
  } catch {
    e =>
      return MalformedInputError(
        MalformedInputDetail::new(e.code(), MalformedDerSignature),
      )
  }
  let r = match @field.FnSecp256k1::from_be_bytes(raw.r) {
    Ok(v) => v
    Err(_) => return InvalidSignature(OutOfRangeComponent)
  }
  let s = match @field.FnSecp256k1::from_be_bytes(raw.s) {
    Ok(v) => v
    Err(_) => return InvalidSignature(OutOfRangeComponent)
  }
  match verify_core_secp256k1(q, digest, r, s, low_s) {
    Valid => Valid
    Invalid(reason) => InvalidSignature(reason)
  }
}

///|
fn verify_p256_der_typed(
  pub_bytes : Bytes,
  digest_32 : Bytes,
  der_sig : Bytes,
  low_s : LowSPolicy,
) -> ProfileVerifyTyped {
  let q = match decode_sec1_p256_counted(pub_bytes) {
    Ok(pt) => pt
    Err(code) =>
      return MalformedInputError(
        MalformedInputDetail::new(code, MalformedPubkey),
      )
  }
  let digest = match decode_digest_32_typed(digest_32) {
    Ok(d) => d
    Err(r) => return r
  }
  let raw = try {
    @codec.decode_ecdsa_der_strict(der_sig)
  } catch {
    e =>
      return MalformedInputError(
        MalformedInputDetail::new(e.code(), MalformedDerSignature),
      )
  }
  let r = match @field.FnP256::from_be_bytes(raw.r) {
    Ok(v) => v
    Err(_) => return InvalidSignature(OutOfRangeComponent)
  }
  let s = match @field.FnP256::from_be_bytes(raw.s) {
    Ok(v) => v
    Err(_) => return InvalidSignature(OutOfRangeComponent)
  }
  match verify_core_p256(q, digest, r, s, low_s) {
    Valid => Valid
    Invalid(reason) => InvalidSignature(reason)
  }
}

///|
fn verify_secp256k1_p1363_typed(
  pub_bytes : Bytes,
  digest_32 : Bytes,
  sig_64 : Bytes,
) -> ProfileVerifyTyped {
  let q = match decode_sec1_secp256k1_counted(pub_bytes) {
    Ok(pt) => pt
    Err(code) =>
      return MalformedInputError(
        MalformedInputDetail::new(code, MalformedPubkey),
      )
  }
  let digest = match decode_digest_32_typed(digest_32) {
    Ok(d) => d
    Err(r) => return r
  }
  let raw = try {
    @codec.decode_ecdsa_p1363_exact(sig_64)
  } catch {
    e =>
      return MalformedInputError(
        MalformedInputDetail::new(e.code(), MalformedSig64),
      )
  }
  let r = match @field.FnSecp256k1::from_be_bytes(raw.r) {
    Ok(v) => v
    Err(_) => return InvalidSignature(OutOfRangeComponent)
  }
  let s = match @field.FnSecp256k1::from_be_bytes(raw.s) {
    Ok(v) => v
    Err(_) => return InvalidSignature(OutOfRangeComponent)
  }
  match verify_core_secp256k1(q, digest, r, s, AllowHighS) {
    Valid => Valid
    Invalid(reason) => InvalidSignature(reason)
  }
}

///|
fn verify_p256_p1363_typed(
  pub_bytes : Bytes,
  digest_32 : Bytes,
  sig_64 : Bytes,
) -> ProfileVerifyTyped {
  let q = match decode_sec1_p256_counted(pub_bytes) {
    Ok(pt) => pt
    Err(code) =>
      return MalformedInputError(
        MalformedInputDetail::new(code, MalformedPubkey),
      )
  }
  let digest = match decode_digest_32_typed(digest_32) {
    Ok(d) => d
    Err(r) => return r
  }
  let raw = try {
    @codec.decode_ecdsa_p1363_exact(sig_64)
  } catch {
    e =>
      return MalformedInputError(
        MalformedInputDetail::new(e.code(), MalformedSig64),
      )
  }
  let r = match @field.FnP256::from_be_bytes(raw.r) {
    Ok(v) => v
    Err(_) => return InvalidSignature(OutOfRangeComponent)
  }
  let s = match @field.FnP256::from_be_bytes(raw.s) {
    Ok(v) => v
    Err(_) => return InvalidSignature(OutOfRangeComponent)
  }
  match verify_core_p256(q, digest, r, s, AllowHighS) {
    Valid => Valid
    Invalid(reason) => InvalidSignature(reason)
  }
}

///|
/// Canonical typed profile dispatcher (`Bone 3`).
/// Every `EcdsaProfile` pins one explicit curve from parsing through point decoding
/// and the ECDSA equation check — ZERO cross-curve fallback.
pub fn verify_profile_typed(
  profile : EcdsaProfile,
  pub_bytes : Bytes,
  digest_32 : Bytes,
  sig_bytes : Bytes,
) -> ProfileVerifyTyped {
  match profile {
    Cip49Secp256k1 =>
      verify_secp256k1_cip49_typed(pub_bytes, digest_32, sig_bytes).to_profile_typed()
    BitcoinDerSecp256k1 =>
      verify_secp256k1_bitcoin_der_typed(pub_bytes, digest_32, sig_bytes)
    DerSecp256k1 =>
      verify_secp256k1_der_typed(pub_bytes, digest_32, sig_bytes, AllowHighS)
    P1363Secp256k1 | Rfc6979RawTeachingSecp256k1 =>
      verify_secp256k1_p1363_typed(pub_bytes, digest_32, sig_bytes)
    DerP256 | FipsCustodyP256 =>
      verify_p256_der_typed(pub_bytes, digest_32, sig_bytes, AllowHighS)
    P1363P256 | Rfc6979RawTeachingP256 =>
      verify_p256_p1363_typed(pub_bytes, digest_32, sig_bytes)
  }
}

///|
/// `Secp256k1BitcoinDer`: BIP-66 strict DER + BIP-146 relay low-S policy.
pub fn verify_secp256k1_bitcoin_der(
  pub_bytes : Bytes,
  digest_32 : Bytes,
  der_sig : Bytes,
) -> ProfileVerifyResult {
  ProfileVerifyResult::from_typed(
    verify_profile_typed(BitcoinDerSecp256k1, pub_bytes, digest_32, der_sig),
  )
}

///|
/// `Secp256k1Der`: strict DER, high-S permitted (SEC 1 / Wycheproof).
pub fn verify_secp256k1_der(
  pub_bytes : Bytes,
  digest_32 : Bytes,
  der_sig : Bytes,
) -> ProfileVerifyResult {
  ProfileVerifyResult::from_typed(
    verify_profile_typed(DerSecp256k1, pub_bytes, digest_32, der_sig),
  )
}

///|
/// `Secp256k1P1363`: 64-byte raw `r || s`, high-S permitted (Wycheproof).
pub fn verify_secp256k1_p1363(
  pub_bytes : Bytes,
  digest_32 : Bytes,
  sig_64 : Bytes,
) -> ProfileVerifyResult {
  ProfileVerifyResult::from_typed(
    verify_profile_typed(P1363Secp256k1, pub_bytes, digest_32, sig_64),
  )
}

///|
/// `P256Der`: strict DER, high-S permitted (SEC 1 / Wycheproof / FIPS ACVP).
pub fn verify_p256_der(
  pub_bytes : Bytes,
  digest_32 : Bytes,
  der_sig : Bytes,
) -> ProfileVerifyResult {
  ProfileVerifyResult::from_typed(
    verify_profile_typed(DerP256, pub_bytes, digest_32, der_sig),
  )
}

///|
/// `P256P1363`: 64-byte raw `r || s`, high-S permitted (Wycheproof).
pub fn verify_p256_p1363(
  pub_bytes : Bytes,
  digest_32 : Bytes,
  sig_64 : Bytes,
) -> ProfileVerifyResult {
  ProfileVerifyResult::from_typed(
    verify_profile_typed(P1363P256, pub_bytes, digest_32, sig_64),
  )
}

///|
/// `P256FipsCustody`: FIPS 186-5 verify (strict DER, high-S accepted per ACVP).
pub fn verify_p256_fips_custody(
  pub_bytes : Bytes,
  digest_32 : Bytes,
  der_sig : Bytes,
) -> ProfileVerifyResult {
  ProfileVerifyResult::from_typed(
    verify_profile_typed(FipsCustodyP256, pub_bytes, digest_32, der_sig),
  )
}

///|
/// String-boundary profile dispatcher adapter over `EcdsaProfile::parse` + `verify_profile_typed`.
/// Rejects bare `"Rfc6979RawTeaching"` and unknown profile IDs with `MalformedInputError`
/// (`InvalidEncoding = 1001`, `"UnknownProfile"`) strictly before any curve operation.
pub fn verify_profile(
  profile_id : String,
  pub_bytes : Bytes,
  digest_32 : Bytes,
  sig_bytes : Bytes,
) -> ProfileVerifyResult {
  let typed : ProfileVerifyTyped = match EcdsaProfile::parse(profile_id) {
    Ok(profile) => verify_profile_typed(profile, pub_bytes, digest_32, sig_bytes)
    Err(cause) =>
      MalformedInputError(
        MalformedInputDetail::new(
          @crypto_types.ProtocolErrorCode::InvalidEncoding,
          cause,
        ),
      )
  }
  ProfileVerifyResult::from_typed(typed)
}

///|
fn outcome_label(o : ProfileVerifyOutcome) -> String {
  match o {
    Valid => "Valid"
    InvalidSignature => "InvalidSignature"
    MalformedInputError => "MalformedInputError"
  }
}

///|
fn json_escape_ascii(s : String) -> String {
  let sb = StringBuilder(capacity=s.length() + 4)
  for c in s {
    if c == '"' {
      sb.write_string("\\\"")
    } else if c == '\\' {
      sb.write_string("\\\\")
    } else {
      sb.write_char(c)
    }
  }
  sb.to_string()
}

///|
/// Format `ProfileVerifyResult` as exact JSON expected by `site/ecdsa-lab/ecdsa-lab.js:610-635`.
/// Preserves exact keys (`outcome`, `code`, `reason`), values, and order.
pub fn ProfileVerifyResult::to_json_string(self : ProfileVerifyResult) -> String {
  let sb = StringBuilder(capacity=96)
  sb.write_string("{\"outcome\":\"")
  sb.write_string(outcome_label(self.outcome))
  sb.write_string("\",\"code\":")
  sb.write_string(self.code.code().to_string())
  sb.write_string(",\"reason\":\"")
  sb.write_string(json_escape_ascii(self.reason))
  sb.write_string("\"}")
  sb.to_string()
}

///|
/// Hex-input JSON entrypoint exported to `site/ecdsa-lab/ecdsa_mbt.mjs`.
pub fn verify_profile_hex_json(
  profile_id : String,
  pub_hex : String,
  digest_hex : String,
  sig_hex : String,
) -> String {
  let pub_bytes = try {
    @codec.hex_to_bytes(pub_hex)
  } catch {
    e =>
      return ProfileVerifyTyped::MalformedInputError(
        MalformedInputDetail::new(e.code(), MalformedPubkeyHex),
      ).to_json_string()
  }
  let digest_bytes = try {
    @codec.hex_to_bytes(digest_hex)
  } catch {
    e =>
      return ProfileVerifyTyped::MalformedInputError(
        MalformedInputDetail::new(e.code(), MalformedDigestHex),
      ).to_json_string()
  }
  let sig_bytes = try {
    @codec.hex_to_bytes(sig_hex)
  } catch {
    e =>
      return ProfileVerifyTyped::MalformedInputError(
        MalformedInputDetail::new(e.code(), MalformedSigHex),
      ).to_json_string()
  }
  verify_profile(profile_id, pub_bytes, digest_bytes, sig_bytes).to_json_string()
}
