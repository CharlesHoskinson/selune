///|
/// SEC 1 / Ethereum `ecrecover` public-key recovery for `secp256k1` ECDSA.
///
/// Recovery ID conventions (explicitly separated to avoid silent malleability or
/// contract ambiguity — PR #8 `8.4/8-4`):
///
/// 1. **SEC 1 compact recovery (`ecrecover_secp256k1`, `recovery_id in 0..=3`)**:
///    - bit 0 (`recovery_id & 1`): parity of `R.y` (`0` = even, `1` = odd).
///    - bit 1 (`recovery_id & 2`): x-coordinate overflow (`0` => `x_R = r`,
///      `1` => `x_R = r + n`, strictly checked `< p` with no 256-bit wrap).
///    - Generic SEC 1 mathematical core: accepts both low-S and high-S signatures
///      (`1 <= r, s < n`) and computes
///      `Q = r^{-1} * (s * R - z * G) = (-z * r^{-1}) * G + (s * r^{-1}) * R`.
///    - Rejects `r == 0`, `s == 0`, `r >= n`, `s >= n`, `x_R >= p`, non-liftable `x_R`,
///      and `Q == O` (point at infinity).
///
/// 2. **Ethereum precompile / EIP-2 contract (`ecrecover_ethereum`, `ecrecover_ethereum_65`)**:
///    - Ethereum Yellow Paper precompile `ecRecover` (`0x01`) defines `v in {27, 28}`
///      (no overflow recovery bit; `recid = v - 27 in {0, 1}`). Modern typed transactions
///      (EIP-2718 / EIP-2930 / EIP-1559) transmit `yParity in {0, 1}` directly.
///      Both `{27, 28}` and `{0, 1}` map onto non-overflow `recid in {0, 1}`; any other
///      `v` (including `2`, `3`, `26`, `29`) is rejected with `InvalidEncoding`.
///    - **No silent malleable default**: callers MUST pass an explicit `LowSPolicy`:
///      - `LowSPolicy::StrictLowS` enforces EIP-2 (`1 <= s <= floor(n / 2)`), rejecting
///        high-S malleable counterparts with `Err(InvalidProof)`.
///      - `LowSPolicy::AllowHighS` matches the raw Yellow Paper `0x01` precompile which
///        accepts both low-S and high-S (where `(r, n - s, v ^ 1)` recovers the same `Q`).

///|
/// Recover the `secp256k1` signer public key from `(digest_32, r_32, s_32, recovery_id)`
/// using the full 4-state SEC 1 compact recovery convention (`recovery_id in 0..=3`).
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
/// Ethereum `ecrecover` entrypoint accepting `v in {0, 1, 27, 28}` with an explicit
/// `low_s_policy : LowSPolicy` (`StrictLowS` for EIP-2 canonical transactions, or
/// `AllowHighS` for raw Yellow Paper precompile `0x01` compatibility).
pub fn ecrecover_ethereum(
  digest_32 : Bytes,
  r_32 : Bytes,
  s_32 : Bytes,
  v : Int,
  low_s_policy : LowSPolicy,
) -> Result[@curve.AffinePointSecp256k1, @crypto_types.ProtocolErrorCode] {
  let recid = if v == 0 || v == 27 {
    0
  } else if v == 1 || v == 28 {
    1
  } else {
    return Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
  }
  if low_s_policy.requires_low_s() {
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
/// Ethereum `ecrecover` over a 65-byte `r || s || v` signature blob with an explicit
/// `low_s_policy : LowSPolicy` (no silent malleable default).
pub fn ecrecover_ethereum_65(
  digest_32 : Bytes,
  sig_65 : Bytes,
  low_s_policy : LowSPolicy,
) -> Result[@curve.AffinePointSecp256k1, @crypto_types.ProtocolErrorCode] {
  if sig_65.length() != 65 {
    return Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
  }
  let r_32 = slice_bytes_ecdsa(sig_65, 0, 32)
  let s_32 = slice_bytes_ecdsa(sig_65, 32, 32)
  let v = sig_65[64].to_int()
  ecrecover_ethereum(digest_32, r_32, s_32, v, low_s_policy)
}
