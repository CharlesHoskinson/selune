///|
/// SEC 1 / Ethereum `ecrecover` public-key recovery for `secp256k1` ECDSA.
///
/// Given a 32-byte message hash `z`, signature `(r, s)` with `1 <= r, s < n`,
/// and recovery ID `recid in 0..=3`:
///   - bit 0 (`recid & 1`): parity of `R.y` (`0` = even, `1` = odd)
///   - bit 1 (`recid & 2`): overflow `x_R = r + n` (`0` = `r`, `1` = `r + n < p`)
/// Recovers `Q = r^{-1} * (s * R - z * G) = (-z * r^{-1}) * G + (s * r^{-1}) * R`.

///|
/// Recover the `secp256k1` signer public key from `(digest_32, r_32, s_32, recovery_id)`.
pub fn ecrecover_secp256k1(
  digest_32 : Bytes,
  r_32 : Bytes,
  s_32 : Bytes,
  recovery_id : Int,
) -> Result[@curve.AffinePointSecp256k1, @crypto_types.ProtocolErrorCode] {
  if digest_32.length() != 32 ||
    r_32.length() != 32 ||
    s_32.length() != 32 ||
    recovery_id < 0 ||
    recovery_id > 3 {
    return Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
  }
  let digest = match @crypto_types.Digest32::from_bytes(digest_32) {
    Some(d) => d
    None => return Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
  }
  let r_nz = match @field.NonZeroScalarSecp256k1::from_be_bytes(r_32) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let s_nz = match @field.NonZeroScalarSecp256k1::from_be_bytes(s_32) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let x_u256 = if (recovery_id & 2) != 0 {
    let added = r_nz.to_u256().adc(@field.secp256k1_n(), 0UL)
    if added.carry != 0UL {
      return Err(@crypto_types.ProtocolErrorCode::InvalidProof)
    }
    added.value
  } else {
    r_nz.to_u256()
  }
  let x_fp = match @field.FpSecp256k1::from_u256_checked(x_u256) {
    Ok(fp) => fp
    Err(_) => return Err(@crypto_types.ProtocolErrorCode::InvalidProof)
  }
  let y_is_odd = (recovery_id & 1) != 0
  let r_pt = match @curve.AffinePointSecp256k1::from_x_with_parity(x_fp, y_is_odd) {
    Some(pt) => pt
    None => return Err(@crypto_types.ProtocolErrorCode::InvalidProof)
  }
  let z = @field.bits2int_mod_n_secp256k1(digest)
  let r_inv = r_nz.inv_public().to_fn()
  let u1 = z.neg().mul(r_inv)
  let u2 = s_nz.to_fn().mul(r_inv)
  let q_proj = @curve.verify_linear_comb_secp256k1(u1, u2, r_pt)
  match q_proj.to_affine() {
    Some(q) => Ok(q)
    None => Err(@crypto_types.ProtocolErrorCode::InvalidProof)
  }
}

///|
/// Ethereum `ecrecover` entrypoint accepting `v in {0, 1, 27, 28}`.
/// When `enforce_low_s=true`, enforces EIP-2 (`1 <= s <= floor(n / 2)`).
pub fn ecrecover_ethereum(
  digest_32 : Bytes,
  r_32 : Bytes,
  s_32 : Bytes,
  v : Int,
  enforce_low_s? : Bool = false,
) -> Result[@curve.AffinePointSecp256k1, @crypto_types.ProtocolErrorCode] {
  let recid = if v == 0 || v == 27 {
    0
  } else if v == 1 || v == 28 {
    1
  } else {
    return Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
  }
  if enforce_low_s {
    let s_nz = match @field.NonZeroScalarSecp256k1::from_be_bytes(s_32) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    if !@field.is_low_s_secp256k1(s_nz) {
      return Err(@crypto_types.ProtocolErrorCode::InvalidProof)
    }
  }
  ecrecover_secp256k1(digest_32, r_32, s_32, recid)
}

///|
/// Ethereum `ecrecover` over a 65-byte `r || s || v` signature blob.
pub fn ecrecover_ethereum_65(
  digest_32 : Bytes,
  sig_65 : Bytes,
  enforce_low_s? : Bool = false,
) -> Result[@curve.AffinePointSecp256k1, @crypto_types.ProtocolErrorCode] {
  if sig_65.length() != 65 {
    return Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
  }
  let r_32 = slice_bytes_ecdsa(sig_65, 0, 32)
  let s_32 = slice_bytes_ecdsa(sig_65, 32, 32)
  let v = sig_65[64].to_int()
  ecrecover_ethereum(digest_32, r_32, s_32, v, enforce_low_s~)
}
