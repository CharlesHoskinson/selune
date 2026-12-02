///|
/// Strict 256-byte entropy gate and bounded rejection sampling for secp256k1
/// signing, key derivation, and key generation (`WASM-SIGN-012`, `015`, `016`, `017`, `050`).
///
/// Compiles ONLY on `["wasm", "native"]`. Zero deterministic/fixed entropy fallback.

///|
/// Opaque additive private-key share in `F_n` that explicitly admits `0` (`d0 == 0`
/// from 1-based candidate `1`, or `d1 == 0` when `d0 == d`).
/// Intentionally omits `Show`, `Debug`, and `Eq`.
pub struct ZeroShareScalar {
  priv inner : @field.FnSecp256k1
}

///|
/// Sample a uniform `ZeroShareScalar` in `[0, n - 1]` from a 1-based candidate
/// `1 <= cand <= n` by subtracting `1`.
/// Rejects `cand == 0` (respecting the all-zero entropy check) and `cand > n`.
/// Accepts `cand == 1` mapping to `d0 == 0` and `cand == n` mapping to `d0 == n - 1`.
pub fn ZeroShareScalar::from_one_based_u256(
  cand : @core.U256,
) -> ZeroShareScalar? {
  let n = @field.secp256k1_n()
  let is_zero = @core.ct_is_zero_u256(cand).to_bool()
  let is_gt_n = @core.ct_lt_u256(n, cand).to_bool()
  if is_zero || is_gt_n {
    return None
  }
  let shifted = cand.sbb(@core.U256::one(), 0UL).value
  match @field.FnSecp256k1::from_u256_checked(shifted) {
    Ok(fn_val) => Some({ inner: fn_val })
    Err(_) => None
  }
}

///|
fn ZeroShareScalar::from_fn(inner : @field.FnSecp256k1) -> ZeroShareScalar {
  { inner, }
}

///|
pub fn ZeroShareScalar::is_zero_choice(self : ZeroShareScalar) -> @core.Choice {
  self.inner.is_zero_choice()
}

///|
fn ZeroShareScalar::to_fn_internal(self : ZeroShareScalar) -> @field.FnSecp256k1 {
  self.inner
}

///|
/// Bounded fallback cursor over `entropy[176..256)` using proved `rejection_pool_draw_step`.
priv struct FallbackCursor {
  mut pos : Int
}

///|
fn FallbackCursor::new() -> FallbackCursor {
  { pos: @prove.ENTROPY_FALLBACK_OFFSET }
}

///|
fn draw_fallback_32(
  entropy : FixedArray[Byte],
  cursor : FallbackCursor,
) -> Result[Int, Int] {
  let (ok, next_pos) = @prove.rejection_pool_draw_step(
    cursor.pos,
    32,
    WS_ENTROPY_LEN,
  )
  if !ok {
    return Err(ERR_ENTROPY_INVALID)
  }
  let off = cursor.pos
  cursor.pos = next_pos
  if ct_is_all_zero_slice(entropy, off, 32) {
    return Err(ERR_ENTROPY_INVALID)
  }
  Ok(off)
}

///|
/// Parse 16 big-endian bytes into 4 little-endian 32-bit limbs (`1 <= r1 < 2^128`).
fn parse_r1_16_be(
  entropy : FixedArray[Byte],
  off : Int,
) -> Result[FixedArray[UInt], Int] {
  if ct_is_all_zero_slice(entropy, off, 16) {
    return Err(ERR_ENTROPY_INVALID)
  }
  let hi64 = read_u64_be_fixed(entropy, off)
  let lo64 = read_u64_be_fixed(entropy, off + 8)
  if !@prove.r1_candidate_admitted(lo64, hi64) {
    return Err(ERR_ENTROPY_INVALID)
  }
  let limbs : FixedArray[UInt] = [
    (lo64 & 0xFFFF_FFFFUL).to_uint(),
    ((lo64 >> 32) & 0xFFFF_FFFFUL).to_uint(),
    (hi64 & 0xFFFF_FFFFUL).to_uint(),
    ((hi64 >> 32) & 0xFFFF_FFFFUL).to_uint(),
  ]
  Ok(limbs)
}

///|
/// Rejection-sample a uniform nonzero field element `lambda in F_p*` (`1 <= lambda < p_secp256k1`).
fn sample_nonzero_fp_secp256k1(
  entropy : FixedArray[Byte],
  primary_off : Int,
  cursor : FallbackCursor,
) -> Result[@field.FpSecp256k1, Int] {
  if ct_is_all_zero_slice(entropy, primary_off, 32) {
    return Err(ERR_ENTROPY_INVALID)
  }
  let p = @field.secp256k1_p()
  let mut off = primary_off
  for _attempt = 0; _attempt < 4; _attempt = _attempt + 1 {
    let cand = u256_from_be_fixed(entropy, off)
    let is_zero = @core.ct_is_zero_u256(cand).to_bool()
    let is_lt_p = @core.ct_lt_u256(cand, p).to_bool()
    if @prove.nonzero_mask_candidate_admitted(is_zero, is_lt_p) {
      match @field.FpSecp256k1::from_u256_checked(cand) {
        Ok(fp) => return Ok(fp)
        Err(_) => return Err(ERR_ENTROPY_INVALID)
      }
    }
    match draw_fallback_32(entropy, cursor) {
      Ok(next_off) => off = next_off
      Err(e) => return Err(e)
    }
  }
  Err(ERR_ENTROPY_INVALID)
}

///|
/// Rejection-sample a uniform nonzero scalar `b in F_n*` (`1 <= b < n_secp256k1`).
fn sample_nonzero_fn_secp256k1(
  entropy : FixedArray[Byte],
  primary_off : Int,
  cursor : FallbackCursor,
) -> Result[@field.NonZeroScalarSecp256k1, Int] {
  if ct_is_all_zero_slice(entropy, primary_off, 32) {
    return Err(ERR_ENTROPY_INVALID)
  }
  let n = @field.secp256k1_n()
  let mut off = primary_off
  for _attempt = 0; _attempt < 4; _attempt = _attempt + 1 {
    let cand = u256_from_be_fixed(entropy, off)
    let is_zero = @core.ct_is_zero_u256(cand).to_bool()
    let is_lt_n = @core.ct_lt_u256(cand, n).to_bool()
    if @prove.nonzero_mask_candidate_admitted(is_zero, is_lt_n) {
      match @field.NonZeroScalarSecp256k1::from_u256_checked(cand) {
        Ok(sc) => return Ok(sc)
        Err(_) => return Err(ERR_ENTROPY_INVALID)
      }
    }
    match draw_fallback_32(entropy, cursor) {
      Ok(next_off) => off = next_off
      Err(e) => return Err(e)
    }
  }
  Err(ERR_ENTROPY_INVALID)
}

///|
/// Rejection-sample a uniform additive private-key share `d0 in F_n` (`0 <= d0 < n`,
/// explicitly admitting `d0 == 0` via 1-based candidate `1 <= cand <= n` minus `1`).
fn sample_zero_share_secp256k1(
  entropy : FixedArray[Byte],
  primary_off : Int,
  cursor : FallbackCursor,
) -> Result[ZeroShareScalar, Int] {
  if ct_is_all_zero_slice(entropy, primary_off, 32) {
    return Err(ERR_ENTROPY_INVALID)
  }
  let mut off = primary_off
  for _attempt = 0; _attempt < 4; _attempt = _attempt + 1 {
    let cand = u256_from_be_fixed(entropy, off)
    match ZeroShareScalar::from_one_based_u256(cand) {
      Some(share) => return Ok(share)
      None => ()
    }
    match draw_fallback_32(entropy, cursor) {
      Ok(next_off) => off = next_off
      Err(e) => return Err(e)
    }
  }
  Err(ERR_ENTROPY_INVALID)
}

///|
/// Validated per-attempt blinding draws extracted from `ENTROPY_PTR[0..256)`.
/// All secret slices live in mutable arrays wiped immediately at attempt end.
priv struct SigningBlindingDraws {
  hedging_a : FixedArray[Byte]
  r1_limbs : FixedArray[UInt]
  lambda1 : @field.FpSecp256k1
  lambda2 : @field.FpSecp256k1
  inv_mask_b : @field.NonZeroScalarSecp256k1
  share_d0 : ZeroShareScalar
}

///|
fn SigningBlindingDraws::wipe(self : SigningBlindingDraws) -> Unit {
  wipe_bytes(self.hedging_a)
  wipe_u32s(self.r1_limbs)
}

///|
/// Validate the 256-byte entropy block and draw all independent blinding factors
/// for one secp256k1 ECDSA or BIP-340 signing attempt (`ABI-CONTRACT.md` §2).
fn draw_signing_blinding(
  entropy : FixedArray[Byte],
) -> Result[SigningBlindingDraws, Int] {
  if entropy.length() != WS_ENTROPY_LEN {
    return Err(ERR_ENTROPY_INVALID)
  }
  // [0..32): hedging entropy `a` or BIP-340 `aux_rand` (must not be all-zero).
  if ct_is_all_zero_slice(entropy, 0, 32) {
    return Err(ERR_ENTROPY_INVALID)
  }
  let hedging_a = FixedArray::make(32, b'\x00')
  copy_fixed_slice(hedging_a, 0, entropy, 0, 32)
  let cursor = FallbackCursor::new()
  // [32..48): 16-byte r1 in [1, 2^128).
  let r1_limbs = match parse_r1_16_be(entropy, 32) {
    Ok(v) => v
    Err(e) => {
      wipe_bytes(hedging_a)
      return Err(e)
    }
  }
  // [48..80): primary lambda1 in F_p*.
  let lambda1 = match sample_nonzero_fp_secp256k1(entropy, 48, cursor) {
    Ok(v) => v
    Err(e) => {
      wipe_bytes(hedging_a)
      wipe_u32s(r1_limbs)
      return Err(e)
    }
  }
  // [80..112): independent lambda2 in F_p* before affine conversion.
  let lambda2 = match sample_nonzero_fp_secp256k1(entropy, 80, cursor) {
    Ok(v) => v
    Err(e) => {
      wipe_bytes(hedging_a)
      wipe_u32s(r1_limbs)
      return Err(e)
    }
  }
  // [112..144): multiplicative inversion mask b in F_n*.
  let inv_mask_b = match sample_nonzero_fn_secp256k1(entropy, 112, cursor) {
    Ok(v) => v
    Err(e) => {
      wipe_bytes(hedging_a)
      wipe_u32s(r1_limbs)
      return Err(e)
    }
  }
  // [144..176): uniform additive private-key share d0 in F_n (including 0!).
  let share_d0 = match sample_zero_share_secp256k1(entropy, 144, cursor) {
    Ok(v) => v
    Err(e) => {
      wipe_bytes(hedging_a)
      wipe_u32s(r1_limbs)
      return Err(e)
    }
  }
  Ok({ hedging_a, r1_limbs, lambda1, lambda2, inv_mask_b, share_d0 })
}

///|
/// Validated blinding draws for `ws_derive_pubkey` (`[d]G` with 384-bit scalar
/// blinding + homogeneous RCB projective randomization).
priv struct PubkeyBlindingDraws {
  r1_limbs : FixedArray[UInt]
  lambda1 : @field.FpSecp256k1
  lambda2 : @field.FpSecp256k1
}

///|
fn PubkeyBlindingDraws::wipe(self : PubkeyBlindingDraws) -> Unit {
  wipe_u32s(self.r1_limbs)
}

///|
fn draw_pubkey_blinding(
  entropy : FixedArray[Byte],
) -> Result[PubkeyBlindingDraws, Int] {
  if entropy.length() != WS_ENTROPY_LEN {
    return Err(ERR_ENTROPY_INVALID)
  }
  if ct_is_all_zero_slice(entropy, 0, 32) {
    return Err(ERR_ENTROPY_INVALID)
  }
  let cursor = FallbackCursor::new()
  let r1_limbs = match parse_r1_16_be(entropy, 32) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let lambda1 = match sample_nonzero_fp_secp256k1(entropy, 48, cursor) {
    Ok(v) => v
    Err(e) => {
      wipe_u32s(r1_limbs)
      return Err(e)
    }
  }
  let lambda2 = match sample_nonzero_fp_secp256k1(entropy, 80, cursor) {
    Ok(v) => v
    Err(e) => {
      wipe_u32s(r1_limbs)
      return Err(e)
    }
  }
  Ok({ r1_limbs, lambda1, lambda2 })
}

///|
/// Draw a fresh secret scalar `1 <= d < n` and pubkey-derivation blinding factors
/// from the 256-byte entropy buffer for `ws_keygen_secp256k1`.
fn draw_keygen_scalar_and_blinding(
  entropy : FixedArray[Byte],
) -> Result[(@field.NonZeroScalarSecp256k1, PubkeyBlindingDraws), Int] {
  if entropy.length() != WS_ENTROPY_LEN {
    return Err(ERR_ENTROPY_INVALID)
  }
  let cursor = FallbackCursor::new()
  let d = match sample_nonzero_fn_secp256k1(entropy, 0, cursor) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let r1_limbs = match parse_r1_16_be(entropy, 32) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let lambda1 = match sample_nonzero_fp_secp256k1(entropy, 48, cursor) {
    Ok(v) => v
    Err(e) => {
      wipe_u32s(r1_limbs)
      return Err(e)
    }
  }
  let lambda2 = match sample_nonzero_fp_secp256k1(entropy, 80, cursor) {
    Ok(v) => v
    Err(e) => {
      wipe_u32s(r1_limbs)
      return Err(e)
    }
  }
  Ok((d, { r1_limbs, lambda1, lambda2 }))
}
