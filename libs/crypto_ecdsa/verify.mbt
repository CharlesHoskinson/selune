///|
/// Pure deterministic 4-target ECDSA verification (`native`, `wasm`, `wasm-gc`, `js`)
/// covering `secp256k1`, `P-256`, Cardano CIP-49 (`Cip49VerifyOutcome`), BIP-66/BIP-146,
/// Wycheproof v1, and all 8 profiles in `profile-matrix.md`
/// (`ECDSA-008`, `ECDSA-009`, `ECDSA-010`, `ECDSA-013`, `ECDSA-014`, `CRYPTO-Q1`, `SCR-008`).

///|
/// Core mathematical ECDSA verification outcome.
#derive(Eq, Debug)
pub(all) enum EcdsaVerifyOutcome {
  Valid
  Invalid(String)
}

///|
/// Typed Cardano CIP-49 / Plutus V3 `verifyEcdsaSecp256k1Signature` outcome (`CRYPTO-Q1`).
/// Separates Plutus `false` (`InvalidSignature`) from Plutus builtin evaluation error
/// (`MalformedInputError`).
#derive(Eq, Debug)
pub(all) enum Cip49VerifyOutcome {
  Valid
  InvalidSignature(String)
  MalformedInputError(@crypto_types.ProtocolErrorCode, String)
}

///|
/// Unified profile verification outcome matching `site/ecdsa-lab/ecdsa-lab.js`.
#derive(Eq, Debug)
pub(all) enum ProfileVerifyOutcome {
  Valid
  InvalidSignature
  MalformedInputError
}

///|
/// Structured profile verification result with stable `@crypto_types.ProtocolErrorCode`.
#derive(Eq, Debug)
pub(all) struct ProfileVerifyResult {
  outcome : ProfileVerifyOutcome
  code : @crypto_types.ProtocolErrorCode
  reason : String
}

///|
pub fn ProfileVerifyResult::is_valid(self : ProfileVerifyResult) -> Bool {
  self.outcome == Valid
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
/// Pure core `secp256k1` ECDSA verification (`ECDSA-013`).
pub fn verify_core_secp256k1(
  q : @curve.AffinePointSecp256k1,
  digest : @crypto_types.Digest32,
  r : @field.FnSecp256k1,
  s : @field.FnSecp256k1,
  low_s : Bool,
) -> EcdsaVerifyOutcome {
  let r_nz = match r.to_nonzero() {
    Some(v) => v
    None => return Invalid("ZeroComponent")
  }
  let s_nz = match s.to_nonzero() {
    Some(v) => v
    None => return Invalid("ZeroComponent")
  }
  if low_s && !@field.is_low_s_secp256k1(s_nz) {
    return Invalid("HighSRejected")
  }
  let z = @field.bits2int_mod_n_secp256k1(digest)
  let w = s_nz.inv_public().to_fn()
  let u1 = z.mul(w)
  let u2 = r_nz.to_fn().mul(w)
  match @curve.verify_x_matches_r_secp256k1(u1, u2, q, r_nz) {
    InfinityResult => Invalid("InfinityResult")
    Matches => Valid
    Mismatch => Invalid("VerifyEquationFailed")
  }
}

///|
/// Pure core `P-256` ECDSA verification (`ECDSA-013`).
pub fn verify_core_p256(
  q : @curve.AffinePointP256,
  digest : @crypto_types.Digest32,
  r : @field.FnP256,
  s : @field.FnP256,
  low_s : Bool,
) -> EcdsaVerifyOutcome {
  let r_nz = match r.to_nonzero() {
    Some(v) => v
    None => return Invalid("ZeroComponent")
  }
  let s_nz = match s.to_nonzero() {
    Some(v) => v
    None => return Invalid("ZeroComponent")
  }
  if low_s && !@field.is_low_s_p256(s_nz) {
    return Invalid("HighSRejected")
  }
  let z = @field.bits2int_mod_n_p256(digest)
  let w = s_nz.inv_public().to_fn()
  let u1 = z.mul(w)
  let u2 = r_nz.to_fn().mul(w)
  match @curve.verify_x_matches_r_p256(u1, u2, q, r_nz) {
    InfinityResult => Invalid("InfinityResult")
    Matches => Valid
    Mismatch => Invalid("VerifyEquationFailed")
  }
}

///|
/// Cardano CIP-49 / Plutus V3 `verifyEcdsaSecp256k1Signature` (`CRYPTO-Q1`, `ECDSA-009`, `ECDSA-010`).
/// - Rejects `pubkey_33.len != 33`, non-compressed tag, invalid/off-curve pubkey,
///   `digest_32.len != 32`, or `sig_64.len != 64` as `MalformedInputError` (Plutus builtin error).
/// - Rejects `r/s == 0`, `r/s >= n`, high-S (`s > floor(n/2)`), `R == O`, or equation failure
///   as `InvalidSignature` (Plutus `false`).
pub fn verify_secp256k1_cip49(
  pubkey_33 : Bytes,
  digest_32 : Bytes,
  sig_64 : Bytes,
) -> Cip49VerifyOutcome {
  if pubkey_33.length() < 33 {
    return MalformedInputError(
      @crypto_types.ProtocolErrorCode::InvalidEncoding,
      "MalformedPubkey33",
    )
  }
  if pubkey_33.length() > 33 {
    return MalformedInputError(
      @crypto_types.ProtocolErrorCode::TrailingBytes,
      "MalformedPubkey33",
    )
  }
  if pubkey_33[0] != b'\x02' && pubkey_33[0] != b'\x03' {
    return MalformedInputError(
      @crypto_types.ProtocolErrorCode::InvalidEncoding,
      "MalformedPubkey33",
    )
  }
  let q = match @curve.AffinePointSecp256k1::from_sec1_bytes(pubkey_33) {
    Ok(pt) => pt
    Err(e) => return MalformedInputError(e, "MalformedPubkey33")
  }
  if digest_32.length() < 32 {
    return MalformedInputError(
      @crypto_types.ProtocolErrorCode::InvalidEncoding,
      "MalformedDigest32",
    )
  }
  if digest_32.length() > 32 {
    return MalformedInputError(
      @crypto_types.ProtocolErrorCode::TrailingBytes,
      "MalformedDigest32",
    )
  }
  let digest = match @crypto_types.Digest32::from_bytes(digest_32) {
    Some(d) => d
    None =>
      return MalformedInputError(
        @crypto_types.ProtocolErrorCode::InvalidEncoding,
        "MalformedDigest32",
      )
  }
  if sig_64.length() < 64 {
    return MalformedInputError(
      @crypto_types.ProtocolErrorCode::InvalidEncoding,
      "MalformedSig64",
    )
  }
  if sig_64.length() > 64 {
    return MalformedInputError(
      @crypto_types.ProtocolErrorCode::TrailingBytes,
      "MalformedSig64",
    )
  }
  let r = match @field.FnSecp256k1::from_be_bytes(slice_bytes_ecdsa(sig_64, 0, 32)) {
    Ok(v) => v
    Err(_) => return InvalidSignature("OutOfRangeComponent")
  }
  let s = match @field.FnSecp256k1::from_be_bytes(slice_bytes_ecdsa(sig_64, 32, 32)) {
    Ok(v) => v
    Err(_) => return InvalidSignature("OutOfRangeComponent")
  }
  match verify_core_secp256k1(q, digest, r, s, true) {
    Valid => Valid
    Invalid(reason) => InvalidSignature(reason)
  }
}

///|
fn cip49_to_profile_result(o : Cip49VerifyOutcome) -> ProfileVerifyResult {
  match o {
    Valid => { outcome: Valid, code: @crypto_types.ProtocolErrorCode::Ok, reason: "Valid" }
    InvalidSignature(reason) =>
      {
        outcome: InvalidSignature,
        code: @crypto_types.ProtocolErrorCode::InvalidProof,
        reason,
      }
    MalformedInputError(code, reason) =>
      { outcome: MalformedInputError, code, reason }
  }
}

///|
fn decode_digest_32(
  digest_32 : Bytes,
) -> Result[@crypto_types.Digest32, ProfileVerifyResult] {
  if digest_32.length() < 32 {
    return Err({
      outcome: MalformedInputError,
      code: @crypto_types.ProtocolErrorCode::InvalidEncoding,
      reason: "MalformedDigest32",
    })
  }
  if digest_32.length() > 32 {
    return Err({
      outcome: MalformedInputError,
      code: @crypto_types.ProtocolErrorCode::TrailingBytes,
      reason: "MalformedDigest32",
    })
  }
  match @crypto_types.Digest32::from_bytes(digest_32) {
    Some(d) => Ok(d)
    None =>
      Err({
        outcome: MalformedInputError,
        code: @crypto_types.ProtocolErrorCode::InvalidEncoding,
        reason: "MalformedDigest32",
      })
  }
}

///|
fn verify_secp256k1_der_internal(
  pub_bytes : Bytes,
  digest_32 : Bytes,
  der_sig : Bytes,
  low_s : Bool,
) -> ProfileVerifyResult {
  let q = match @curve.AffinePointSecp256k1::from_sec1_bytes(pub_bytes) {
    Ok(pt) => pt
    Err(code) => return { outcome: MalformedInputError, code, reason: "MalformedPubkey" }
  }
  let digest = match decode_digest_32(digest_32) {
    Ok(d) => d
    Err(r) => return r
  }
  let raw = try {
    @codec.decode_ecdsa_der_strict(der_sig)
  } catch {
    e =>
      return {
        outcome: MalformedInputError,
        code: e.code(),
        reason: "MalformedDerSignature",
      }
  }
  let r = match @field.FnSecp256k1::from_be_bytes(raw.r) {
    Ok(v) => v
    Err(_) =>
      return {
        outcome: InvalidSignature,
        code: @crypto_types.ProtocolErrorCode::InvalidProof,
        reason: "OutOfRangeComponent",
      }
  }
  let s = match @field.FnSecp256k1::from_be_bytes(raw.s) {
    Ok(v) => v
    Err(_) =>
      return {
        outcome: InvalidSignature,
        code: @crypto_types.ProtocolErrorCode::InvalidProof,
        reason: "OutOfRangeComponent",
      }
  }
  match verify_core_secp256k1(q, digest, r, s, low_s) {
    Valid => { outcome: Valid, code: @crypto_types.ProtocolErrorCode::Ok, reason: "Valid" }
    Invalid(reason) =>
      {
        outcome: InvalidSignature,
        code: @crypto_types.ProtocolErrorCode::InvalidProof,
        reason,
      }
  }
}

///|
fn verify_p256_der_internal(
  pub_bytes : Bytes,
  digest_32 : Bytes,
  der_sig : Bytes,
  low_s : Bool,
) -> ProfileVerifyResult {
  let q = match @curve.AffinePointP256::from_sec1_bytes(pub_bytes) {
    Ok(pt) => pt
    Err(code) => return { outcome: MalformedInputError, code, reason: "MalformedPubkey" }
  }
  let digest = match decode_digest_32(digest_32) {
    Ok(d) => d
    Err(r) => return r
  }
  let raw = try {
    @codec.decode_ecdsa_der_strict(der_sig)
  } catch {
    e =>
      return {
        outcome: MalformedInputError,
        code: e.code(),
        reason: "MalformedDerSignature",
      }
  }
  let r = match @field.FnP256::from_be_bytes(raw.r) {
    Ok(v) => v
    Err(_) =>
      return {
        outcome: InvalidSignature,
        code: @crypto_types.ProtocolErrorCode::InvalidProof,
        reason: "OutOfRangeComponent",
      }
  }
  let s = match @field.FnP256::from_be_bytes(raw.s) {
    Ok(v) => v
    Err(_) =>
      return {
        outcome: InvalidSignature,
        code: @crypto_types.ProtocolErrorCode::InvalidProof,
        reason: "OutOfRangeComponent",
      }
  }
  match verify_core_p256(q, digest, r, s, low_s) {
    Valid => { outcome: Valid, code: @crypto_types.ProtocolErrorCode::Ok, reason: "Valid" }
    Invalid(reason) =>
      {
        outcome: InvalidSignature,
        code: @crypto_types.ProtocolErrorCode::InvalidProof,
        reason,
      }
  }
}

///|
/// `Secp256k1BitcoinDer`: BIP-66 strict DER + BIP-146 relay low-S policy.
pub fn verify_secp256k1_bitcoin_der(
  pub_bytes : Bytes,
  digest_32 : Bytes,
  der_sig : Bytes,
) -> ProfileVerifyResult {
  verify_secp256k1_der_internal(pub_bytes, digest_32, der_sig, true)
}

///|
/// `Secp256k1Der`: strict DER, high-S permitted (SEC 1 / Wycheproof).
pub fn verify_secp256k1_der(
  pub_bytes : Bytes,
  digest_32 : Bytes,
  der_sig : Bytes,
) -> ProfileVerifyResult {
  verify_secp256k1_der_internal(pub_bytes, digest_32, der_sig, false)
}

///|
/// `Secp256k1P1363`: 64-byte raw `r || s`, high-S permitted (Wycheproof).
pub fn verify_secp256k1_p1363(
  pub_bytes : Bytes,
  digest_32 : Bytes,
  sig_64 : Bytes,
) -> ProfileVerifyResult {
  let q = match @curve.AffinePointSecp256k1::from_sec1_bytes(pub_bytes) {
    Ok(pt) => pt
    Err(code) => return { outcome: MalformedInputError, code, reason: "MalformedPubkey" }
  }
  let digest = match decode_digest_32(digest_32) {
    Ok(d) => d
    Err(r) => return r
  }
  let raw = try {
    @codec.decode_ecdsa_p1363_exact(sig_64)
  } catch {
    e =>
      return {
        outcome: MalformedInputError,
        code: e.code(),
        reason: "MalformedSig64",
      }
  }
  let r = match @field.FnSecp256k1::from_be_bytes(raw.r) {
    Ok(v) => v
    Err(_) =>
      return {
        outcome: InvalidSignature,
        code: @crypto_types.ProtocolErrorCode::InvalidProof,
        reason: "OutOfRangeComponent",
      }
  }
  let s = match @field.FnSecp256k1::from_be_bytes(raw.s) {
    Ok(v) => v
    Err(_) =>
      return {
        outcome: InvalidSignature,
        code: @crypto_types.ProtocolErrorCode::InvalidProof,
        reason: "OutOfRangeComponent",
      }
  }
  match verify_core_secp256k1(q, digest, r, s, false) {
    Valid => { outcome: Valid, code: @crypto_types.ProtocolErrorCode::Ok, reason: "Valid" }
    Invalid(reason) =>
      {
        outcome: InvalidSignature,
        code: @crypto_types.ProtocolErrorCode::InvalidProof,
        reason,
      }
  }
}

///|
/// `P256Der`: strict DER, high-S permitted (SEC 1 / Wycheproof / FIPS ACVP).
pub fn verify_p256_der(
  pub_bytes : Bytes,
  digest_32 : Bytes,
  der_sig : Bytes,
) -> ProfileVerifyResult {
  verify_p256_der_internal(pub_bytes, digest_32, der_sig, false)
}

///|
/// `P256P1363`: 64-byte raw `r || s`, high-S permitted (Wycheproof).
pub fn verify_p256_p1363(
  pub_bytes : Bytes,
  digest_32 : Bytes,
  sig_64 : Bytes,
) -> ProfileVerifyResult {
  let q = match @curve.AffinePointP256::from_sec1_bytes(pub_bytes) {
    Ok(pt) => pt
    Err(code) => return { outcome: MalformedInputError, code, reason: "MalformedPubkey" }
  }
  let digest = match decode_digest_32(digest_32) {
    Ok(d) => d
    Err(r) => return r
  }
  let raw = try {
    @codec.decode_ecdsa_p1363_exact(sig_64)
  } catch {
    e =>
      return {
        outcome: MalformedInputError,
        code: e.code(),
        reason: "MalformedSig64",
      }
  }
  let r = match @field.FnP256::from_be_bytes(raw.r) {
    Ok(v) => v
    Err(_) =>
      return {
        outcome: InvalidSignature,
        code: @crypto_types.ProtocolErrorCode::InvalidProof,
        reason: "OutOfRangeComponent",
      }
  }
  let s = match @field.FnP256::from_be_bytes(raw.s) {
    Ok(v) => v
    Err(_) =>
      return {
        outcome: InvalidSignature,
        code: @crypto_types.ProtocolErrorCode::InvalidProof,
        reason: "OutOfRangeComponent",
      }
  }
  match verify_core_p256(q, digest, r, s, false) {
    Valid => { outcome: Valid, code: @crypto_types.ProtocolErrorCode::Ok, reason: "Valid" }
    Invalid(reason) =>
      {
        outcome: InvalidSignature,
        code: @crypto_types.ProtocolErrorCode::InvalidProof,
        reason,
      }
  }
}

///|
/// `P256FipsCustody`: FIPS 186-5 verify (strict DER, high-S accepted per ACVP).
pub fn verify_p256_fips_custody(
  pub_bytes : Bytes,
  digest_32 : Bytes,
  der_sig : Bytes,
) -> ProfileVerifyResult {
  verify_p256_der(pub_bytes, digest_32, der_sig)
}

///|
/// Unified profile dispatcher matching all 8 profile IDs from `profile-matrix.md`
/// and `site/ecdsa-lab/ecdsa-lab.js`.
pub fn verify_profile(
  profile_id : String,
  pub_bytes : Bytes,
  digest_32 : Bytes,
  sig_bytes : Bytes,
) -> ProfileVerifyResult {
  match profile_id {
    "Secp256k1Cip49" =>
      cip49_to_profile_result(
        verify_secp256k1_cip49(pub_bytes, digest_32, sig_bytes),
      )
    "Secp256k1BitcoinDer" =>
      verify_secp256k1_bitcoin_der(pub_bytes, digest_32, sig_bytes)
    "Secp256k1Der" => verify_secp256k1_der(pub_bytes, digest_32, sig_bytes)
    "Secp256k1P1363" => verify_secp256k1_p1363(pub_bytes, digest_32, sig_bytes)
    "P256Der" => verify_p256_der(pub_bytes, digest_32, sig_bytes)
    "P256P1363" => verify_p256_p1363(pub_bytes, digest_32, sig_bytes)
    "P256FipsCustody" => verify_p256_fips_custody(pub_bytes, digest_32, sig_bytes)
    "Rfc6979RawTeachingSecp256k1" =>
      verify_secp256k1_p1363(pub_bytes, digest_32, sig_bytes)
    "Rfc6979RawTeachingP256" =>
      verify_p256_p1363(pub_bytes, digest_32, sig_bytes)
    "Rfc6979RawTeaching" => {
      // Teaching-only raw (r, s) profile supports secp256k1 or P-256.
      // Compressed 33-byte x-coordinates can land on both curves (~50% chance),
      // so check secp256k1 first and fall back to P-256 when not Valid.
      let k1 = verify_secp256k1_p1363(pub_bytes, digest_32, sig_bytes)
      if k1.is_valid() {
        k1
      } else {
        let p256 = verify_p256_p1363(pub_bytes, digest_32, sig_bytes)
        if p256.is_valid() {
          p256
        } else {
          k1
        }
      }
    }
    _ =>
      {
        outcome: MalformedInputError,
        code: @crypto_types.ProtocolErrorCode::InvalidEncoding,
        reason: "UnknownProfile",
      }
  }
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
      return ({
        outcome: MalformedInputError,
        code: e.code(),
        reason: "MalformedPubkeyHex",
      } : ProfileVerifyResult).to_json_string()
  }
  let digest_bytes = try {
    @codec.hex_to_bytes(digest_hex)
  } catch {
    e =>
      return ({
        outcome: MalformedInputError,
        code: e.code(),
        reason: "MalformedDigestHex",
      } : ProfileVerifyResult).to_json_string()
  }
  let sig_bytes = try {
    @codec.hex_to_bytes(sig_hex)
  } catch {
    e =>
      return ({
        outcome: MalformedInputError,
        code: e.code(),
        reason: "MalformedSigHex",
      } : ProfileVerifyResult).to_json_string()
  }
  verify_profile(profile_id, pub_bytes, digest_bytes, sig_bytes).to_json_string()
}
