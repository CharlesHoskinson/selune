///|
/// Core signing, P-256 post-processing, keygen, pubkey derivation, and
/// independent candidate verification for all 6 closed `SigningProfile` values
/// (`WASM-SIGN-005`, `012`..`019`, `028`, `037`, `050`).
///
/// Compiles ONLY on `["wasm", "native"]`.

///|
/// Encode `(r, s)` as 64-byte IEEE P1363 (`r_be || s_be`).
fn encode_p1363_64(r_be : Bytes, s_be : Bytes) -> Bytes {
  let out = FixedArray::make(64, b'\x00')
  for i = 0; i < 32; i = i + 1 {
    out[i] = r_be[i]
    out[32 + i] = s_be[i]
  }
  Bytes::from_array(out)
}

///|
/// Encode `(r, s)` as strict minimal ASN.1 DER and immediately verify round-trip
/// decoding via `@codec.decode_ecdsa_der_strict` (`WASM-SIGN-005`, `018`).
fn encode_strict_der_checked(
  r_be : Bytes,
  s_be : Bytes,
) -> Result[Bytes, Int] {
  let raw : @codec.RawEcdsaSignature = { r: r_be, s: s_be }
  let der = @codec.encode_ecdsa_der(raw) catch {
    _ => return Err(ERR_ENCODING_FAILED)
  }
  let decoded = @codec.decode_ecdsa_der_strict(der) catch {
    _ => return Err(ERR_ENCODING_FAILED)
  }
  if decoded.r != r_be || decoded.s != s_be {
    return Err(ERR_ENCODING_FAILED)
  }
  Ok(der)
}

///|
/// Independent verification of an encoded candidate signature against a registered
/// public key and exact approved input (`ws_verify_candidate` & mandatory post-sign
/// self-verify gate `WASM-SIGN-018`).
pub fn verify_candidate_bytes(
  profile : SigningProfile,
  pubkey : Bytes,
  input : Bytes,
  sig : Bytes,
) -> Int {
  match profile {
    P256TranscriptP1363 | P256TranscriptStrictDer => {
      if pubkey.length() != 33 && pubkey.length() != 65 {
        return ERR_INVALID_REQUEST
      }
      if !@prove.abi_transcript_len_ok(input.length()) {
        return ERR_INVALID_REQUEST
      }
      let pk_pt = match @curve.AffinePointP256::from_sec1_bytes(pubkey) {
        Ok(pt) => pt
        Err(_) => return ERR_INVALID_REQUEST
      }
      let raw_sig = if profile.uses_strict_der() {
        @codec.decode_ecdsa_der_strict(sig) catch {
          _ => return ERR_ENCODING_FAILED
        }
      } else {
        if sig.length() != 64 {
          return ERR_INVALID_REQUEST
        }
        @codec.decode_ecdsa_p1363_exact(sig) catch {
          _ => return ERR_INVALID_REQUEST
        }
      }
      let r_fn = match @field.FnP256::from_be_bytes(raw_sig.r) {
        Ok(v) => v
        Err(_) => return ERR_VERIFY_FAILED
      }
      let s_fn = match @field.FnP256::from_be_bytes(raw_sig.s) {
        Ok(v) => v
        Err(_) => return ERR_VERIFY_FAILED
      }
      let digest = @codec.sha256_digest(input)
      let outcome = @ecdsa.verify_core_p256(
        pk_pt,
        digest,
        r_fn,
        s_fn,
        @ecdsa.LowSPolicy::StrictLowS,
      )
      if outcome.is_valid() {
        WS_OK
      } else {
        ERR_VERIFY_FAILED
      }
    }
    Secp256k1TranscriptP1363 | Secp256k1TranscriptStrictDer => {
      if pubkey.length() != 33 {
        return ERR_INVALID_REQUEST
      }
      if !@prove.abi_transcript_len_ok(input.length()) {
        return ERR_INVALID_REQUEST
      }
      let pk_pt = match @curve.AffinePointSecp256k1::from_sec1_bytes(pubkey) {
        Ok(pt) => pt
        Err(_) => return ERR_INVALID_REQUEST
      }
      let raw_sig = if profile.uses_strict_der() {
        @codec.decode_ecdsa_der_strict(sig) catch {
          _ => return ERR_ENCODING_FAILED
        }
      } else {
        if sig.length() != 64 {
          return ERR_INVALID_REQUEST
        }
        @codec.decode_ecdsa_p1363_exact(sig) catch {
          _ => return ERR_INVALID_REQUEST
        }
      }
      let r_fn = match @field.FnSecp256k1::from_be_bytes(raw_sig.r) {
        Ok(v) => v
        Err(_) => return ERR_VERIFY_FAILED
      }
      let s_fn = match @field.FnSecp256k1::from_be_bytes(raw_sig.s) {
        Ok(v) => v
        Err(_) => return ERR_VERIFY_FAILED
      }
      let digest = @codec.sha256_digest(input)
      let outcome = @ecdsa.verify_core_secp256k1(
        pk_pt,
        digest,
        r_fn,
        s_fn,
        @ecdsa.LowSPolicy::StrictLowS,
      )
      if outcome.is_valid() {
        WS_OK
      } else {
        ERR_VERIFY_FAILED
      }
    }
    Secp256k1Cip49Digest => {
      if pubkey.length() != 33 || input.length() != 32 || sig.length() != 64 {
        return ERR_INVALID_REQUEST
      }
      let outcome = @ecdsa.verify_secp256k1_cip49_typed(pubkey, input, sig)
      if outcome.is_valid() {
        WS_OK
      } else {
        ERR_VERIFY_FAILED
      }
    }
    Bip340Message32 => {
      if pubkey.length() != 32 || input.length() != 32 || sig.length() != 64 {
        return ERR_INVALID_REQUEST
      }
      let outcome = @ecdsa.verify_schnorr_secp256k1(pubkey, input, sig)
      if outcome.is_valid() {
        WS_OK
      } else {
        ERR_VERIFY_FAILED
      }
    }
  }
}

///|
/// Validate, low-S normalize, encode (P1363 or strict DER with round-trip check),
/// and self-verify a 64-byte WebCrypto P-256 P1363 signature (`WASM-SIGN-005`, `018`).
pub fn postprocess_p256_signature(
  profile : SigningProfile,
  pubkey : Bytes,
  transcript : Bytes,
  raw_sig64 : Bytes,
) -> Result[Bytes, Int] {
  if !profile.is_p256() {
    return Err(ERR_UNSUPPORTED_PROFILE)
  }
  if (pubkey.length() != 33 && pubkey.length() != 65) ||
    raw_sig64.length() != 64 ||
    !@prove.abi_transcript_len_ok(transcript.length()) {
    return Err(ERR_INVALID_REQUEST)
  }
  let r_arr = FixedArray::make(32, b'\x00')
  let s_arr = FixedArray::make(32, b'\x00')
  for i = 0; i < 32; i = i + 1 {
    r_arr[i] = raw_sig64[i]
    s_arr[i] = raw_sig64[32 + i]
  }
  let r_u = u256_from_be_fixed(r_arr, 0)
  let s_u = u256_from_be_fixed(s_arr, 0)
  if @core.ct_is_zero_u256(r_u).to_bool() ||
    @core.ct_is_zero_u256(s_u).to_bool() {
    return Err(ERR_ZERO_COMPONENT)
  }
  let r_nz = match @field.NonZeroScalarP256::from_u256_checked(r_u) {
    Ok(v) => v
    Err(_) => return Err(ERR_INVALID_REQUEST)
  }
  let s_nz = match @field.NonZeroScalarP256::from_u256_checked(s_u) {
    Ok(v) => v
    Err(_) => return Err(ERR_INVALID_REQUEST)
  }
  let (s_low, _was_high) = @field.normalize_low_s_p256(s_nz)
  let r_be = r_nz.to_be_bytes()
  let s_be = s_low.to_be_bytes()
  let out_sig = if profile.uses_strict_der() {
    match encode_strict_der_checked(r_be, s_be) {
      Ok(b) => b
      Err(e) => return Err(e)
    }
  } else {
    encode_p1363_64(r_be, s_be)
  }
  let vrc = verify_candidate_bytes(profile, pubkey, transcript, out_sig)
  if vrc != WS_OK {
    return Err(vrc)
  }
  Ok(out_sig)
}

///|
/// Core blinded secp256k1 ECDSA signing for profiles 3, 4, and 5 (`WASM-SIGN-012`..`019`, `050`).
/// Executes key validation + pubkey match check, `HedgedRfc6979Sha256V1`, 384-bit scalar
/// blinding, homogeneous RCB projective randomization, multiplicative inversion blinding +
/// additive private-key sharing, low-S normalization, strict DER round-trip (profile 4),
/// and mandatory post-sign self-verification before returning.
pub fn sign_secp256k1_ecdsa_blinded(
  profile : SigningProfile,
  secret_key32 : FixedArray[Byte],
  entropy256 : FixedArray[Byte],
  expected_pubkey33 : Bytes,
  input : Bytes,
) -> Result[Bytes, Int] {
  match profile {
    Secp256k1TranscriptP1363
    | Secp256k1TranscriptStrictDer
    | Secp256k1Cip49Digest => ()
    _ => return Err(ERR_UNSUPPORTED_PROFILE)
  }
  if secret_key32.length() != WS_SECRET_KEY_LEN {
    return Err(ERR_KEY_MISMATCH)
  }
  if expected_pubkey33.length() != 33 {
    return Err(ERR_INVALID_REQUEST)
  }
  if profile.uses_digest_input() {
    if input.length() != 32 {
      return Err(ERR_INVALID_REQUEST)
    }
  } else if !@prove.abi_transcript_len_ok(input.length()) {
    return Err(ERR_INVALID_REQUEST)
  }

  let d_u = u256_from_be_fixed(secret_key32, 0)
  let d_nz = match @field.NonZeroScalarSecp256k1::from_u256_checked(d_u) {
    Ok(v) => v
    Err(_) => return Err(ERR_KEY_MISMATCH)
  }
  let draws = match draw_signing_blinding(entropy256) {
    Ok(v) => v
    Err(e) => return Err(e)
  }

  // Recompute Q = [d]G using independent pubkey blinds (r1_pub, lambda1_pub, lambda2_pub)
  // and reject pubkey mismatch BEFORE any nonce derivation or signing.
  let q_pt = match
    scalar_mul_base_widened_384_blinded_fe9(
      d_u,
      draws.r1_pub_limbs,
      draws.lambda1_pub,
      draws.lambda2_pub,
    ) {
    Ok(pt) => pt
    Err(e) => {
      draws.wipe()
      return Err(e)
    }
  }
  let q_comp = q_pt.to_sec1_compressed()
  if !@core.ct_eq_bytes(q_comp, expected_pubkey33).to_bool() {
    draws.wipe()
    return Err(ERR_KEY_MISMATCH)
  }

  // Compute or load exact 32-byte digest (profile 5 consumes prehash directly; profiles 3/4 hash transcript).
  let digest_bytes = if profile.uses_digest_input() {
    input
  } else {
    @codec.sha256_bytes(input)
  }
  let digest32 = FixedArray::make(32, b'\x00')
  for i = 0; i < 32; i = i + 1 {
    digest32[i] = digest_bytes[i]
  }
  let digest_obj = match @crypto_types.Digest32::from_bytes(digest_bytes) {
    Some(v) => v
    None => {
      wipe_bytes(digest32)
      draws.wipe()
      return Err(ERR_INVALID_REQUEST)
    }
  }

  // Named hedged nonce: HedgedRfc6979Sha256V1 (mandatory fresh 32B `a`).
  let k_u = match
    derive_hedged_rfc6979_sha256_v1(d_u, digest32, draws.hedging_a) {
    Ok(v) => v
    Err(e) => {
      wipe_bytes(digest32)
      draws.wipe()
      return Err(e)
    }
  }
  wipe_bytes(digest32)

  let k_nz = match @field.NonZeroScalarSecp256k1::from_u256_checked(k_u) {
    Ok(v) => v
    Err(_) => {
      draws.wipe()
      return Err(ERR_ZERO_COMPONENT)
    }
  }

  // R = [k + r1_nonce*n]G using independent nonce blinds (r1_nonce, lambda1_nonce, lambda2_nonce).
  let r_pt = match
    scalar_mul_base_widened_384_blinded_fe9(
      k_u,
      draws.r1_nonce_limbs,
      draws.lambda1_nonce,
      draws.lambda2_nonce,
    ) {
    Ok(pt) => pt
    Err(e) => {
      draws.wipe()
      return Err(e)
    }
  }
  let r_nz = match @field.fp_to_fn_secp256k1(r_pt.x()).to_nonzero() {
    Some(v) => v
    None => {
      draws.wipe()
      return Err(ERR_ZERO_COMPONENT)
    }
  }

  // Multiplicative inversion blinding + additive private-key sharing:
  // s = b * (v * (z + r * d0) + (v * r) * d1) mod n where v = (b * k mod n)^(-1).
  let z = @field.bits2int_mod_n_secp256k1(digest_obj)
  let inv_mask_b = match draws.load_inv_mask_b() {
    Ok(v) => v
    Err(e) => {
      draws.wipe()
      return Err(e)
    }
  }
  let share_d0 = match draws.load_share_d0() {
    Ok(v) => v
    Err(e) => {
      draws.wipe()
      return Err(e)
    }
  }
  let s_nz = match
    compute_masked_ecdsa_s(k_nz, d_nz, z, r_nz, inv_mask_b, share_d0) {
    Ok(v) => v
    Err(e) => {
      draws.wipe()
      return Err(e)
    }
  }
  draws.wipe()

  // Canonical low-S normalization (s > n/2 => n - s).
  let (s_low, _was_high) = @field.normalize_low_s_secp256k1(s_nz)
  let r_be = r_nz.to_be_bytes()
  let s_be = s_low.to_be_bytes()
  let out_sig = if profile.uses_strict_der() {
    match encode_strict_der_checked(r_be, s_be) {
      Ok(b) => b
      Err(e) => return Err(e)
    }
  } else {
    encode_p1363_64(r_be, s_be)
  }

  // Mandatory post-sign self-verify against registered pubkey & exact approved input.
  let vrc = verify_candidate_bytes(profile, expected_pubkey33, input, out_sig)
  if vrc != WS_OK {
    return Err(vrc)
  }
  Ok(out_sig)
}

///|
/// Internal BIP-340 blinded signing core accepting independent pubkey and nonce
/// blinding factors plus `aux_rand32` (separated so `wbtest` can verify official
/// BIP-340 vectors including vector 0 with `aux_rand = 00..00`, while production
/// `sign_bip340_blinded` strictly enforces the 256-byte fresh non-zero entropy
/// gate `WASM-SIGN-012`).
fn sign_bip340_with_draws_internal(
  secret_key32 : FixedArray[Byte],
  expected_pubkey32 : Bytes,
  msg32_bytes : Bytes,
  aux_rand32 : FixedArray[Byte],
  r1_pub_limbs : FixedArray[UInt],
  lambda1_pub : @field.Fe9Secp256k1,
  lambda2_pub : @field.Fe9Secp256k1,
  r1_nonce_limbs : FixedArray[UInt],
  lambda1_nonce : @field.Fe9Secp256k1,
  lambda2_nonce : @field.Fe9Secp256k1,
  share_d0 : ZeroShareScalar,
) -> Result[Bytes, Int] {
  if secret_key32.length() != WS_SECRET_KEY_LEN {
    return Err(ERR_KEY_MISMATCH)
  }
  if expected_pubkey32.length() != 32 || msg32_bytes.length() != 32 {
    return Err(ERR_INVALID_REQUEST)
  }
  let d_prime_u = u256_from_be_fixed(secret_key32, 0)
  let d_prime_nz = match
    @field.NonZeroScalarSecp256k1::from_u256_checked(d_prime_u) {
    Ok(v) => v
    Err(_) => return Err(ERR_KEY_MISMATCH)
  }

  // Compute P = [d']G using independent pubkey blinds (r1_pub, lambda1_pub, lambda2_pub).
  let p_pt = match
    scalar_mul_base_widened_384_blinded_fe9(
      d_prime_u,
      r1_pub_limbs,
      lambda1_pub,
      lambda2_pub,
    ) {
    Ok(pt) => pt
    Err(e) => return Err(e)
  }
  let pk_x_bytes = p_pt.to_xonly_bytes()
  if !@core.ct_eq_bytes(pk_x_bytes, expected_pubkey32).to_bool() {
    return Err(ERR_KEY_MISMATCH)
  }

  // Even-Y private key rule (branchless ct_select on P.y parity).
  let p_y_odd = p_pt.y().is_odd_choice()
  let d_eff = @field.NonZeroScalarSecp256k1::ct_select(
    p_y_odd,
    d_prime_nz.neg(),
    d_prime_nz,
  )

  let d_eff_fixed = FixedArray::make(32, b'\x00')
  u256_to_be_fixed(d_eff.to_u256(), d_eff_fixed, 0)
  let t32 = FixedArray::make(32, b'\x00')
  bip340_derive_masked_d_aux(d_eff_fixed, aux_rand32, t32)
  wipe_bytes(d_eff_fixed)

  let pk_x_fixed = FixedArray::make(32, b'\x00')
  let msg_fixed = FixedArray::make(32, b'\x00')
  for i = 0; i < 32; i = i + 1 {
    pk_x_fixed[i] = pk_x_bytes[i]
    msg_fixed[i] = msg32_bytes[i]
  }

  let k_prime_u = match
    bip340_derive_nonce_k_prime(t32, pk_x_fixed, msg_fixed) {
    Ok(v) => v
    Err(e) => {
      wipe_bytes(t32)
      return Err(e)
    }
  }
  wipe_bytes(t32)

  let k_prime_nz = match
    @field.NonZeroScalarSecp256k1::from_u256_checked(k_prime_u) {
    Ok(v) => v
    Err(_) => return Err(ERR_ZERO_COMPONENT)
  }

  // Compute R = [k' + r1_nonce*n]G using independent nonce blinds (r1_nonce, lambda1_nonce, lambda2_nonce).
  let r_pt = match
    scalar_mul_base_widened_384_blinded_fe9(
      k_prime_u,
      r1_nonce_limbs,
      lambda1_nonce,
      lambda2_nonce,
    ) {
    Ok(pt) => pt
    Err(e) => return Err(e)
  }

  // Select parity from canonical affine Y of R, using ORIGINAL reduced k' or n - k'
  // (NEVER widened K as the signature scalar!).
  let r_y_odd = r_pt.y().is_odd_choice()
  let k_eff = @field.NonZeroScalarSecp256k1::ct_select(
    r_y_odd,
    k_prime_nz.neg(),
    k_prime_nz,
  )

  let rx_bytes = r_pt.x().to_be_bytes()
  let rx_fixed = FixedArray::make(32, b'\x00')
  for i = 0; i < 32; i = i + 1 {
    rx_fixed[i] = rx_bytes[i]
  }
  let e = bip340_derive_challenge_e(rx_fixed, pk_x_fixed, msg_fixed)

  // s = (k_eff + e*d0 + e*d1) mod n; apply NO ECDSA low-S transform!
  let s_fn = compute_shared_bip340_s(k_eff, d_eff, e, share_d0)
  let s_bytes = s_fn.to_be_bytes()
  let sig64 = encode_p1363_64(rx_bytes, s_bytes)

  // Mandatory post-sign self-verify against registered 32B x-only pubkey & exact message.
  let vrc = verify_candidate_bytes(
    Bip340Message32,
    expected_pubkey32,
    msg32_bytes,
    sig64,
  )
  if vrc != WS_OK {
    return Err(vrc)
  }
  Ok(sig64)
}

///|
/// Production BIP-340 blinded signing for profile 6 (`WASM-SIGN-012`, `014`, `015`, `016`, `018`).
pub fn sign_bip340_blinded(
  secret_key32 : FixedArray[Byte],
  entropy256 : FixedArray[Byte],
  expected_pubkey32 : Bytes,
  msg32 : Bytes,
) -> Result[Bytes, Int] {
  let draws = match draw_signing_blinding(entropy256) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let share_d0 = match draws.load_share_d0() {
    Ok(v) => v
    Err(e) => {
      draws.wipe()
      return Err(e)
    }
  }
  let res = sign_bip340_with_draws_internal(
    secret_key32,
    expected_pubkey32,
    msg32,
    draws.hedging_a,
    draws.r1_pub_limbs,
    draws.lambda1_pub,
    draws.lambda2_pub,
    draws.r1_nonce_limbs,
    draws.lambda1_nonce,
    draws.lambda2_nonce,
    share_d0,
  )
  draws.wipe()
  res
}

///|
/// Derive a secp256k1 public key from `secret_key32` using blinded 384-bit scalar mul
/// and homogeneous RCB projective randomization (`ws_derive_pubkey`).
/// Returns 33B compressed SEC 1 for profiles 3–5 or 32B x-only for profile 6.
pub fn derive_pubkey_secp256k1_blinded(
  profile : SigningProfile,
  secret_key32 : FixedArray[Byte],
  entropy256 : FixedArray[Byte],
) -> Result[Bytes, Int] {
  if !profile.is_secp256k1() {
    return Err(ERR_UNSUPPORTED_PROFILE)
  }
  if secret_key32.length() != WS_SECRET_KEY_LEN {
    return Err(ERR_KEY_MISMATCH)
  }
  let d_u = u256_from_be_fixed(secret_key32, 0)
  match @field.NonZeroScalarSecp256k1::from_u256_checked(d_u) {
    Ok(_) => ()
    Err(_) => return Err(ERR_KEY_MISMATCH)
  }
  let draws = match draw_pubkey_blinding(entropy256) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let pt = match
    scalar_mul_base_widened_384_blinded_fe9(
      d_u,
      draws.r1_limbs,
      draws.lambda1,
      draws.lambda2,
    ) {
    Ok(p) => p
    Err(e) => {
      draws.wipe()
      return Err(e)
    }
  }
  draws.wipe()
  match profile {
    Bip340Message32 => Ok(pt.to_xonly_bytes())
    _ => Ok(pt.to_sec1_compressed())
  }
}

///|
/// Rejection-sample a valid secp256k1 secret scalar `1 <= d < n` from `entropy256`,
/// write `d` into `secret_out32`, and return the blinded derived public key (`33B` or `32B`).
pub fn keygen_secp256k1_blinded(
  profile : SigningProfile,
  entropy256 : FixedArray[Byte],
  secret_out32 : FixedArray[Byte],
) -> Result[Bytes, Int] {
  if !profile.is_secp256k1() {
    return Err(ERR_UNSUPPORTED_PROFILE)
  }
  if secret_out32.length() != WS_SECRET_KEY_LEN {
    return Err(ERR_INVALID_REQUEST)
  }
  let (d_nz, draws) = match draw_keygen_scalar_and_blinding(entropy256) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let d_u = d_nz.to_u256()
  let pt = match
    scalar_mul_base_widened_384_blinded_fe9(
      d_u,
      draws.r1_limbs,
      draws.lambda1,
      draws.lambda2,
    ) {
    Ok(p) => p
    Err(e) => {
      draws.wipe()
      return Err(e)
    }
  }
  draws.wipe()
  u256_to_be_fixed(d_u, secret_out32, 0)
  match profile {
    Bip340Message32 => Ok(pt.to_xonly_bytes())
    _ => Ok(pt.to_sec1_compressed())
  }
}
