///|
/// Cardano CIP-49 / Plutus V3 `verifySchnorrSecp256k1Signature` and BIP-340
/// Schnorr signatures over `secp256k1` (`y^2 = x^3 + 7`).
///
/// Uses Selûne's fast `Fe9` `secp256k1` curve engine (`verify_schnorr_r_secp256k1`
/// with 4-way GLV Joint Straus wNAF and inversion-free x-coordinate check).

///|
/// Precomputed `SHA256("BIP0340/challenge")`:
/// `7bb52d7a9fef58323eb1bf7a407db382d2f3f2d81bb1224f49fe518f6d48d37c`.
let k_bip340_tag_challenge : Bytes = [
  b'\x7b', b'\xb5', b'\x2d', b'\x7a', b'\x9f', b'\xef', b'\x58', b'\x32',
  b'\x3e', b'\xb1', b'\xbf', b'\x7a', b'\x40', b'\x7d', b'\xb3', b'\x82',
  b'\xd2', b'\xf3', b'\xf2', b'\xd8', b'\x1b', b'\xb1', b'\x22', b'\x4f',
  b'\x49', b'\xfe', b'\x51', b'\x8f', b'\x6d', b'\x48', b'\xd3', b'\x7c',
]

///|
/// Precomputed `SHA256("BIP0340/aux")`:
/// `f1ef4e5ec063cada6d94cafa9d987ea069265839ecc11f972d77a52ed8c1cc90`.
let k_bip340_tag_aux : Bytes = [
  b'\xf1', b'\xef', b'\x4e', b'\x5e', b'\xc0', b'\x63', b'\xca', b'\xda',
  b'\x6d', b'\x94', b'\xca', b'\xfa', b'\x9d', b'\x98', b'\x7e', b'\xa0',
  b'\x69', b'\x26', b'\x58', b'\x39', b'\xec', b'\xc1', b'\x1f', b'\x97',
  b'\x2d', b'\x77', b'\xa5', b'\x2e', b'\xd8', b'\xc1', b'\xcc', b'\x90',
]

///|
/// Precomputed `SHA256("BIP0340/nonce")`:
/// `07497734a79bcb355b9b8c7d034f121cf434d73ef72dda19870061fb52bfeb2f`.
let k_bip340_tag_nonce : Bytes = [
  b'\x07', b'\x49', b'\x77', b'\x34', b'\xa7', b'\x9b', b'\xcb', b'\x35',
  b'\x5b', b'\x9b', b'\x8c', b'\x7d', b'\x03', b'\x4f', b'\x12', b'\x1c',
  b'\xf4', b'\x34', b'\xd7', b'\x3e', b'\xf7', b'\x2d', b'\xda', b'\x19',
  b'\x87', b'\x00', b'\x61', b'\xfb', b'\x52', b'\xbf', b'\xeb', b'\x2f',
]

///|
fn bip340_tagged_hash(tag_hash : Bytes, parts : Array[Bytes]) -> Bytes {
  let hasher = @codec.Sha256Hasher::new()
  hasher.update(tag_hash)
  hasher.update(tag_hash)
  for part in parts {
    hasher.update(part)
  }
  hasher.finalize_bytes()
}

///|
/// Cardano CIP-49 / Plutus V3 `verifySchnorrSecp256k1Signature` & BIP-340 verification.
/// - Rejects `pubkey_32.len != 32`, `sig_64.len != 64`, `pk >= p`, or off-curve `pk` as
///   `MalformedInputError` (Plutus builtin evaluation failure).
/// - Rejects `r >= p`, `s >= n`, `R = O`, odd `R.y`, or `R.x != r` as
///   `InvalidSignature` (catchable Plutus `false`).
/// - Always reduces the BIP-340 challenge hash `e` modulo `n`.
pub fn verify_schnorr_secp256k1_bip340(
  pubkey_32 : Bytes,
  msg : Bytes,
  sig_64 : Bytes,
) -> Cip49VerifyOutcome {
  if pubkey_32.length() < 32 {
    return MalformedInputError(
      @crypto_types.ProtocolErrorCode::InvalidEncoding,
      "MalformedPubkey32",
    )
  }
  if pubkey_32.length() > 32 {
    return MalformedInputError(
      @crypto_types.ProtocolErrorCode::TrailingBytes,
      "MalformedPubkey32",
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
  let p = match @curve.AffinePointSecp256k1::from_xonly_bytes(pubkey_32) {
    Ok(pt) => pt
    Err(code) => return MalformedInputError(code, "MalformedPubkey32")
  }
  let r_bytes = slice_bytes_ecdsa(sig_64, 0, 32)
  let s_bytes = slice_bytes_ecdsa(sig_64, 32, 32)
  let r_fp = match @field.FpSecp256k1::from_be_bytes(r_bytes) {
    Ok(v) => v
    Err(_) => return InvalidSignature("OutOfRangeR")
  }
  let s_fn = match @field.FnSecp256k1::from_be_bytes(s_bytes) {
    Ok(v) => v
    Err(_) => return InvalidSignature("OutOfRangeS")
  }
  let e_bytes = bip340_tagged_hash(
    k_bip340_tag_challenge,
    [r_bytes, pubkey_32, msg],
  )
  let e_digest = match @crypto_types.Digest32::from_bytes(e_bytes) {
    Some(d) => d
    None =>
      return MalformedInputError(
        @crypto_types.ProtocolErrorCode::InvalidProof,
        "ChallengeDigestLength",
      )
  }
  let e_fn = @field.bits2int_mod_n_secp256k1(e_digest)
  match @curve.verify_schnorr_r_secp256k1(s_fn, e_fn.neg(), p, r_fp) {
    Matches => Valid
    InfinityResult => InvalidSignature("InfinityResult")
    Mismatch => InvalidSignature("VerifyEquationFailed")
  }
}

///|
/// Alias for `verify_schnorr_secp256k1_bip340` matching `verify_secp256k1_cip49`.
pub fn verify_secp256k1_schnorr_cip49(
  pubkey_32 : Bytes,
  msg : Bytes,
  sig_64 : Bytes,
) -> Cip49VerifyOutcome {
  verify_schnorr_secp256k1_bip340(pubkey_32, msg, sig_64)
}

///|
/// Derive the 32-byte BIP-340 x-only public key from a 32-byte secret key (`1 <= d < n`).
pub fn bip340_xonly_pubkey_from_seckey(
  seckey_32 : Bytes,
) -> Result[Bytes, @crypto_types.ProtocolErrorCode] {
  let d0 = match @field.NonZeroScalarSecp256k1::from_be_bytes(seckey_32) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let p_proj = @curve.scalar_mul_base_ct_secp256k1(
    @field.SecretScalarSecp256k1::from_nonzero(d0),
  )
  match p_proj.to_affine() {
    Some(p) => Ok(p.to_xonly_bytes())
    None => Err(@crypto_types.ProtocolErrorCode::InvalidProof)
  }
}

///|
/// Reference deterministic BIP-340 Schnorr signing with explicit 32-byte `aux_rand`.
/// Intended for vector testing and deterministic 4-target signing; production
/// custody-confined signing should route secrets through `GuardedSecretVault`.
pub fn sign_schnorr_secp256k1_bip340_with_aux(
  seckey_32 : Bytes,
  msg : Bytes,
  aux_rand_32 : Bytes,
) -> Result[Bytes, @crypto_types.ProtocolErrorCode] {
  if aux_rand_32.length() != 32 {
    return Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
  }
  let d0 = match @field.NonZeroScalarSecp256k1::from_be_bytes(seckey_32) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let p_pt = match
    @curve.scalar_mul_base_ct_secp256k1(
      @field.SecretScalarSecp256k1::from_nonzero(d0),
    ).to_affine() {
    Some(pt) => pt
    None => return Err(@crypto_types.ProtocolErrorCode::InvalidProof)
  }
  let d_nz = @field.NonZeroScalarSecp256k1::ct_select(
    p_pt.y().is_odd_choice(),
    d0.neg(),
    d0,
  )
  let d_bytes = d_nz.to_be_bytes()
  let aux_hash = bip340_tagged_hash(k_bip340_tag_aux, [aux_rand_32])
  let t_arr = FixedArray::make(32, b'\x00')
  for i = 0; i < 32; i = i + 1 {
    t_arr[i] = (d_bytes[i].to_int() ^ aux_hash[i].to_int()).to_byte()
  }
  let t_bytes = Bytes::from_array(t_arr)
  for i = 0; i < 32; i = i + 1 {
    t_arr[i] = b'\x00'
  }
  let p_bytes = p_pt.to_xonly_bytes()
  let rand_bytes = bip340_tagged_hash(
    k_bip340_tag_nonce,
    [t_bytes, p_bytes, msg],
  )
  let rand_digest = match @crypto_types.Digest32::from_bytes(rand_bytes) {
    Some(d) => d
    None => return Err(@crypto_types.ProtocolErrorCode::InvalidProof)
  }
  let k0_fn = @field.bits2int_mod_n_secp256k1(rand_digest)
  let k0_nz = match k0_fn.to_nonzero() {
    Some(v) => v
    None => return Err(@crypto_types.ProtocolErrorCode::InvalidProof)
  }
  let r_pt = match
    @curve.scalar_mul_base_ct_secp256k1(
      @field.SecretScalarSecp256k1::from_nonzero(k0_nz),
    ).to_affine() {
    Some(pt) => pt
    None => return Err(@crypto_types.ProtocolErrorCode::InvalidProof)
  }
  let k_nz = @field.NonZeroScalarSecp256k1::ct_select(
    r_pt.y().is_odd_choice(),
    k0_nz.neg(),
    k0_nz,
  )
  let r_bytes = r_pt.to_xonly_bytes()
  let e_bytes = bip340_tagged_hash(
    k_bip340_tag_challenge,
    [r_bytes, p_bytes, msg],
  )
  let e_digest = match @crypto_types.Digest32::from_bytes(e_bytes) {
    Some(d) => d
    None => return Err(@crypto_types.ProtocolErrorCode::InvalidProof)
  }
  let e_fn = @field.bits2int_mod_n_secp256k1(e_digest)
  let s_fn = k_nz.to_fn().add(e_fn.mul(d_nz.to_fn()))
  let s_bytes = s_fn.to_be_bytes()

  let sig_arr = FixedArray::make(64, b'\x00')
  for i = 0; i < 32; i = i + 1 {
    sig_arr[i] = r_bytes[i]
    sig_arr[32 + i] = s_bytes[i]
  }
  let sig = Bytes::from_array(sig_arr)
  match verify_schnorr_secp256k1_bip340(p_bytes, msg, sig) {
    Valid => Ok(sig)
    _ => Err(@crypto_types.ProtocolErrorCode::InvalidProof)
  }
}
