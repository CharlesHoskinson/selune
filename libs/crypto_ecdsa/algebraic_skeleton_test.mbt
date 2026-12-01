///|
/// Executable 5-Bone Algebraic Skeleton Test Vector Suite (`P11`, `docs/ALGEBRAIC-CRYPTO-SKELETON.md`)
/// Runs identically across ALL 4 targets (`native`, `wasm`, `wasm-gc`, `js`), checking Silverfire's
/// production ECDSA types and operations against all five algebraic bones:
///   Bone 1: Distinct Prime Fields (`Fp != Fn`) & Non-Additive Crossing (`can_p mod n`, exhaustive `p=79, n=67`)
///   Bone 2: Curve Equalizer (`E(Fp) -> Fp x Fp => Fp`) & Projective RCB Commuting Square
///   Bone 3: Products & Sealed Typed Coproducts (`EcdsaRejectReason`, `ProfileVerifyTyped`, `Cip49TypedOutcome`)
///   Bone 4: Split Quotient Section (`LowSScalar*`, `Q = X / C_2`, exhaustive `n=67` + secp256k1/P-256)
///   Bone 5: Substructural Single-Use Nonce Leases & EcdsaCustodySigner `NonceAlreadyReserved` Negative Control (`D10`)

///|
/// Independent textbook affine Weierstrass group addition on `secp256k1` (`y^2 = x^3 + 7`, `a = 0`)
/// used as the right-hand side of the Bone 2 commuting square `pi o RCB_add = (+) o (pi x pi)`.
fn textbook_affine_add_secp256k1(
  p_opt : @curve.AffinePointSecp256k1?,
  q_opt : @curve.AffinePointSecp256k1?,
) -> @curve.AffinePointSecp256k1? {
  match (p_opt, q_opt) {
    (None, q) => q
    (p, None) => p
    (Some(p), Some(q)) => {
      let x1 = p.x()
      let y1 = p.y()
      let x2 = q.x()
      let y2 = q.y()
      if x1 == x2 {
        if y1 != y2 || y1 == @field.FpSecp256k1::zero() {
          return None
        }
        let num = x1.sqr().mul(@field.FpSecp256k1::from_u64(3UL))
        let den = y1.add(y1)
        let lam = num.mul(den.inv_ct())
        let x3 = lam.sqr().sub(x1).sub(x2)
        let y3 = lam.mul(x1.sub(x3)).sub(y1)
        Some(@curve.AffinePointSecp256k1::from_coords_checked(x3, y3).unwrap())
      } else {
        let lam = y2.sub(y1).mul(x2.sub(x1).inv_ct())
        let x3 = lam.sqr().sub(x1).sub(x2)
        let y3 = lam.mul(x1.sub(x3)).sub(y1)
        Some(@curve.AffinePointSecp256k1::from_coords_checked(x3, y3).unwrap())
      }
    }
  }
}

///|
/// Independent textbook affine Weierstrass group addition on `P-256` (`y^2 = x^3 - 3x + b`, `a = -3`)
/// used as the right-hand side of the Bone 2 commuting square `pi o RCB_add = (+) o (pi x pi)`.
fn textbook_affine_add_p256(
  p_opt : @curve.AffinePointP256?,
  q_opt : @curve.AffinePointP256?,
) -> @curve.AffinePointP256? {
  match (p_opt, q_opt) {
    (None, q) => q
    (p, None) => p
    (Some(p), Some(q)) => {
      let x1 = p.x()
      let y1 = p.y()
      let x2 = q.x()
      let y2 = q.y()
      if x1 == x2 {
        if y1 != y2 || y1 == @field.FpP256::zero() {
          return None
        }
        let three = @field.FpP256::from_u64(3UL)
        let num = x1.sqr().mul(three).sub(three)
        let den = y1.add(y1)
        let lam = num.mul(den.inv_ct())
        let x3 = lam.sqr().sub(x1).sub(x2)
        let y3 = lam.mul(x1.sub(x3)).sub(y1)
        Some(@curve.AffinePointP256::from_coords_checked(x3, y3).unwrap())
      } else {
        let lam = y2.sub(y1).mul(x2.sub(x1).inv_ct())
        let x3 = lam.sqr().sub(x1).sub(x2)
        let y3 = lam.mul(x1.sub(x3)).sub(y1)
        Some(@curve.AffinePointP256::from_coords_checked(x3, y3).unwrap())
      }
    }
  }
}

///|
/// Exhaustive consumer of `EcdsaRejectReason` proving every one of the 5 typed variants is distinct
/// and compiles cleanly under `--deny-warn` with zero wildcard arms.
fn classify_reject_tag(r : @agentic_crypto_ecdsa.EcdsaRejectReason) -> Int {
  match r {
    @agentic_crypto_ecdsa.EcdsaRejectReason::ZeroComponent => 1
    @agentic_crypto_ecdsa.EcdsaRejectReason::OutOfRangeComponent => 2
    @agentic_crypto_ecdsa.EcdsaRejectReason::HighSRejected => 3
    @agentic_crypto_ecdsa.EcdsaRejectReason::InfinityResult => 4
    @agentic_crypto_ecdsa.EcdsaRejectReason::VerifyEquationFailed => 5
  }
}

///|
test "Bone 1: Distinct prime fields (Fp != Fn) and exhaustive non-additive crossing can_p mod n on toy E(F_79), n=67, secp256k1, and P-256" {
  // 1. Exhaustive property loop over toy curve E(F_79), n = 67 (`C13`):
  //    checks EVERY (a, b) in F_79 x F_79 (6,241 pairs) and all 79 crossings x -> x mod 67.
  let p_toy = 79
  let n_toy = 67
  let defect = p_toy - n_toy // 12
  let mut wrap_mismatch_count = 0
  let mut no_wrap_match_count = 0
  for a = 0; a < p_toy; a = a + 1 {
    for b = 0; b < p_toy; b = b + 1 {
      let add_then_cross = (a + b) % p_toy % n_toy
      let cross_then_add = (a % n_toy + b % n_toy) % n_toy
      if a + b < p_toy {
        assert_eq(add_then_cross, cross_then_add)
        no_wrap_match_count = no_wrap_match_count + 1
      } else {
        // Exact non-additive crossing defect: ((a + b) mod p) mod n == ((a mod n + b mod n) - (p - n)) mod n
        assert_true(add_then_cross != cross_then_add)
        assert_eq((add_then_cross + defect) % n_toy, cross_then_add)
        wrap_mismatch_count = wrap_mismatch_count + 1
      }
    }
  }
  assert_eq(no_wrap_match_count, 3160) // 79 * 80 / 2
  assert_eq(wrap_mismatch_count, 3081) // 79 * 78 / 2
  // Exact canonical crossing collisions on x in 0..79: 12 collision pairs x vs x + 67
  let mut collision_pairs = 0
  for x = 0; x < defect; x = x + 1 {
    assert_eq(x % n_toy, (x + n_toy) % n_toy)
    assert_true(x + n_toy < p_toy)
    collision_pairs = collision_pairs + 1
  }
  assert_eq(collision_pairs, defect)
  assert_eq((78 + 1) % p_toy % n_toy, 0)
  assert_eq((78 % n_toy + 1 % n_toy) % n_toy, 12)

  // 2. Real production secp256k1 opaque FpSecp256k1 -> FnSecp256k1 non-additive crossing
  let k1_pm1 = @field.FpSecp256k1::zero().sub(@field.FpSecp256k1::one())
  let k1_one = @field.FpSecp256k1::one()
  let k1_add_then_cross = @field.fp_to_fn_secp256k1(k1_pm1.add(k1_one))
  let k1_cross_then_add = @field.fp_to_fn_secp256k1(k1_pm1).add(
    @field.fp_to_fn_secp256k1(k1_one),
  )
  assert_eq(k1_add_then_cross, @field.FnSecp256k1::zero())
  let k1_p_minus_n = @field.secp256k1_p().sbb(@field.secp256k1_n(), 0UL).value
  assert_eq(k1_cross_then_add.to_u256(), k1_p_minus_n)
  assert_true(k1_add_then_cross != k1_cross_then_add)

  // 3. Real production P-256 opaque FpP256 -> FnP256 non-additive crossing
  let p2_pm1 = @field.FpP256::zero().sub(@field.FpP256::one())
  let p2_one = @field.FpP256::one()
  let p2_add_then_cross = @field.fp_to_fn_p256(p2_pm1.add(p2_one))
  let p2_cross_then_add = @field.fp_to_fn_p256(p2_pm1).add(
    @field.fp_to_fn_p256(p2_one),
  )
  assert_eq(p2_add_then_cross, @field.FnP256::zero())
  let p2_p_minus_n = @field.p256_p().sbb(@field.p256_n(), 0UL).value
  assert_eq(p2_cross_then_add.to_u256(), p2_p_minus_n)
  assert_true(p2_add_then_cross != p2_cross_then_add)
}

///|
test "Bone 2: Curve equalizer E(Fp) -> Fp x Fp => Fp and projective RCB commuting square on secp256k1 and P-256" {
  // ---- secp256k1 ----
  let sg = @curve.generator_secp256k1()
  let s2g = @curve.scalar_mul_base_public_secp256k1(@field.FnSecp256k1::from_u64(2UL))
    .to_affine()
    .unwrap()
  let s3g = @curve.scalar_mul_base_public_secp256k1(@field.FnSecp256k1::from_u64(3UL))
    .to_affine()
    .unwrap()

  assert_eq(
    @curve.AffinePointSecp256k1::from_coords_checked(sg.x(), sg.y()),
    Ok(sg),
  )
  assert_eq(
    @curve.AffinePointSecp256k1::from_coords_checked(s2g.x(), s2g.y()),
    Ok(s2g),
  )
  assert_eq(
    @curve.AffinePointSecp256k1::from_coords_checked(s3g.x(), s3g.y()),
    Ok(s3g),
  )
  assert_eq(
    @curve.AffinePointSecp256k1::from_coords_checked(
      @field.FpSecp256k1::zero(),
      @field.FpSecp256k1::zero(),
    ),
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
  )
  assert_eq(
    @curve.AffinePointSecp256k1::from_coords_checked(
      sg.x(),
      sg.y().add(@field.FpSecp256k1::one()),
    ),
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
  )

  let s_id = @curve.ProjectivePointSecp256k1::identity()
  let s_lift_g = @curve.ProjectivePointSecp256k1::from_affine(sg)
  let s_lift_2g = s_lift_g.double()
  let s_lift_3g = s_lift_2g.add(s_lift_g)
  assert_eq(
    s_lift_2g.add(s_lift_3g).to_affine(),
    textbook_affine_add_secp256k1(Some(s2g), Some(s3g)),
  )
  assert_eq(
    s_lift_g.add(s_lift_g).to_affine(),
    textbook_affine_add_secp256k1(Some(sg), Some(sg)),
  )
  assert_eq(
    s_lift_2g.add(s_lift_2g).to_affine(),
    textbook_affine_add_secp256k1(Some(s2g), Some(s2g)),
  )
  assert_eq(
    s_lift_2g.add(s_lift_2g.neg()).to_affine(),
    textbook_affine_add_secp256k1(Some(s2g), Some(s2g.neg())),
  )
  assert_true(s_lift_2g.add(s_lift_2g.neg()).is_identity())
  assert_eq(
    s_lift_3g.add(s_id).to_affine(),
    textbook_affine_add_secp256k1(Some(s3g), None),
  )
  assert_eq(
    s_id.add(s_lift_3g).to_affine(),
    textbook_affine_add_secp256k1(None, Some(s3g)),
  )
  assert_eq(s_id.add(s_id).to_affine(), textbook_affine_add_secp256k1(None, None))

  // ---- P-256 ----
  let pg = @curve.generator_p256()
  let p2g = @curve.scalar_mul_base_public_p256(@field.FnP256::from_u64(2UL))
    .to_affine()
    .unwrap()
  let p3g = @curve.scalar_mul_base_public_p256(@field.FnP256::from_u64(3UL))
    .to_affine()
    .unwrap()

  assert_eq(@curve.AffinePointP256::from_coords_checked(pg.x(), pg.y()), Ok(pg))
  assert_eq(@curve.AffinePointP256::from_coords_checked(p2g.x(), p2g.y()), Ok(p2g))
  assert_eq(@curve.AffinePointP256::from_coords_checked(p3g.x(), p3g.y()), Ok(p3g))
  assert_eq(
    @curve.AffinePointP256::from_coords_checked(
      @field.FpP256::zero(),
      @field.FpP256::zero(),
    ),
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
  )
  assert_eq(
    @curve.AffinePointP256::from_coords_checked(
      pg.x(),
      pg.y().add(@field.FpP256::one()),
    ),
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
  )

  let p_id = @curve.ProjectivePointP256::identity()
  let p_lift_g = @curve.ProjectivePointP256::from_affine(pg)
  let p_lift_2g = p_lift_g.double()
  let p_lift_3g = p_lift_2g.add(p_lift_g)
  assert_eq(
    p_lift_2g.add(p_lift_3g).to_affine(),
    textbook_affine_add_p256(Some(p2g), Some(p3g)),
  )
  assert_eq(
    p_lift_g.add(p_lift_g).to_affine(),
    textbook_affine_add_p256(Some(pg), Some(pg)),
  )
  assert_eq(
    p_lift_2g.add(p_lift_2g).to_affine(),
    textbook_affine_add_p256(Some(p2g), Some(p2g)),
  )
  assert_eq(
    p_lift_2g.add(p_lift_2g.neg()).to_affine(),
    textbook_affine_add_p256(Some(p2g), Some(p2g.neg())),
  )
  assert_true(p_lift_2g.add(p_lift_2g.neg()).is_identity())
  assert_eq(
    p_lift_3g.add(p_id).to_affine(),
    textbook_affine_add_p256(Some(p3g), None),
  )
  assert_eq(
    p_id.add(p_lift_3g).to_affine(),
    textbook_affine_add_p256(None, Some(p3g)),
  )
  assert_eq(p_id.add(p_id).to_affine(), textbook_affine_add_p256(None, None))
}

///|
test "Bone 3: Products and sealed typed coproducts (EcdsaRejectReason, ProfileVerifyTyped, explicit curves, zero string comparisons)" {
  let pub_hex = "0279be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798"
  let dig_hex = "af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf"
  let r_hex = "58db657bcd631038bea07b4941172f0167aca98f12b55e3176bd1c35435d6501"
  let s_low_hex = "3a78e73d8ff8ab554e13c10f6390d81a882f91945d6275493882676170b53a57"
  let s_high_hex = "c58718c2700754aab1ec3ef09c6f27e4327f4b5251e62af2874ff72b5f8106ea"
  let zero32_hex = "0000000000000000000000000000000000000000000000000000000000000000"
  let n_k1_hex = "fffffffffffffffffffffffffffffffebaaedce6af48a03bbfd25e8cd0364141"

  // 1. Product universal property on wire codec RawEcdsaSignature
  let r_bytes = @codec.hex_to_bytes(r_hex)
  let s_bytes = @codec.hex_to_bytes(s_low_hex)
  let sig : @codec.RawEcdsaSignature = { r: r_bytes, s: s_bytes }
  let reconstructed : @codec.RawEcdsaSignature = { r: sig.r, s: sig.s }
  assert_eq(reconstructed, sig)
  let p1363 = @codec.encode_ecdsa_p1363(sig)
  let der = @codec.encode_ecdsa_der(sig)
  assert_eq(@codec.decode_ecdsa_p1363_exact(p1363), sig)
  assert_eq(@codec.decode_ecdsa_der_strict(der), sig)

  // 2. Typed coproduct separation across ALL 5 EcdsaRejectReason variants (ZERO string literals)
  let pub_c = @codec.hex_to_bytes(pub_hex)
  let dig = @codec.hex_to_bytes(dig_hex)
  let bad_dig = @codec.hex_to_bytes(
    "bf2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf",
  )

  // Valid
  let v_ok = @agentic_crypto_ecdsa.verify_secp256k1_cip49_typed(pub_c, dig, p1363)
  assert_true(v_ok.is_valid())
  match v_ok {
    @agentic_crypto_ecdsa.Cip49TypedOutcome::Valid => ()
    @agentic_crypto_ecdsa.Cip49TypedOutcome::InvalidSignature(_)
    | @agentic_crypto_ecdsa.Cip49TypedOutcome::MalformedInputError(_) =>
      abort("expected Valid")
  }

  // (a) ZeroComponent
  let v_zero = @agentic_crypto_ecdsa.verify_secp256k1_cip49_typed(
    pub_c,
    dig,
    @codec.hex_to_bytes(zero32_hex + s_low_hex),
  )
  let tag_zero = match v_zero {
    @agentic_crypto_ecdsa.Cip49TypedOutcome::InvalidSignature(r) =>
      classify_reject_tag(r)
    @agentic_crypto_ecdsa.Cip49TypedOutcome::Valid
    | @agentic_crypto_ecdsa.Cip49TypedOutcome::MalformedInputError(_) =>
      abort("expected ZeroComponent")
  }
  assert_eq(tag_zero, 1)

  // (b) OutOfRangeComponent (on P1363Secp256k1 -> InvalidSignature(OutOfRangeComponent);
  //     on CIP-49 -> MalformedInputError(MalformedSig64) per libsecp256k1 parse_compact / builtins3.tex)
  let v_oor_p1363 = @agentic_crypto_ecdsa.verify_profile_typed(
    @agentic_crypto_ecdsa.EcdsaProfile::P1363Secp256k1,
    pub_c,
    dig,
    @codec.hex_to_bytes(n_k1_hex + s_low_hex),
  )
  let tag_oor = match v_oor_p1363 {
    @agentic_crypto_ecdsa.ProfileVerifyTyped::InvalidSignature(r) =>
      classify_reject_tag(r)
    @agentic_crypto_ecdsa.ProfileVerifyTyped::Valid
    | @agentic_crypto_ecdsa.ProfileVerifyTyped::MalformedInputError(_) =>
      abort("expected OutOfRangeComponent on P1363Secp256k1")
  }
  assert_eq(tag_oor, 2)
  let v_oor_cip49 = @agentic_crypto_ecdsa.verify_secp256k1_cip49_typed(
    pub_c,
    dig,
    @codec.hex_to_bytes(n_k1_hex + s_low_hex),
  )
  match v_oor_cip49 {
    @agentic_crypto_ecdsa.Cip49TypedOutcome::MalformedInputError(d) => {
      assert_eq(d.code(), @crypto_types.ProtocolErrorCode::InvalidEncoding)
      assert_eq(d.cause(), @agentic_crypto_ecdsa.EcdsaMalformedCause::MalformedSig64)
    }
    @agentic_crypto_ecdsa.Cip49TypedOutcome::Valid
    | @agentic_crypto_ecdsa.Cip49TypedOutcome::InvalidSignature(_) =>
      abort("expected CIP-49 r >= n to return MalformedInputError(MalformedSig64)")
  }

  // (c) HighSRejected
  let v_high = @agentic_crypto_ecdsa.verify_secp256k1_cip49_typed(
    pub_c,
    dig,
    @codec.hex_to_bytes(r_hex + s_high_hex),
  )
  let tag_high = match v_high {
    @agentic_crypto_ecdsa.Cip49TypedOutcome::InvalidSignature(r) =>
      classify_reject_tag(r)
    @agentic_crypto_ecdsa.Cip49TypedOutcome::Valid
    | @agentic_crypto_ecdsa.Cip49TypedOutcome::MalformedInputError(_) =>
      abort("expected HighSRejected")
  }
  assert_eq(tag_high, 3)

  // (d) InfinityResult: choose Q = -G, digest z = 1, r = 1, s = 1 => u1*G + u2*Q = 1*G + 1*(-G) = O
  let sg = @curve.generator_secp256k1()
  let dig_one = @crypto_types.Digest32::from_bytes(
    @core.U256::one().to_be_bytes(),
  ).unwrap()
  let v_inf = @agentic_crypto_ecdsa.verify_core_secp256k1(
    sg.neg(),
    dig_one,
    @field.FnSecp256k1::one(),
    @field.FnSecp256k1::one(),
    @agentic_crypto_ecdsa.LowSPolicy::StrictLowS,
  )
  let tag_inf = match v_inf {
    @agentic_crypto_ecdsa.EcdsaVerifyOutcome::Invalid(r) =>
      classify_reject_tag(r)
    @agentic_crypto_ecdsa.EcdsaVerifyOutcome::Valid =>
      abort("expected InfinityResult")
  }
  assert_eq(tag_inf, 4)

  // (e) VerifyEquationFailed
  let v_mismatch = @agentic_crypto_ecdsa.verify_secp256k1_cip49_typed(
    pub_c,
    bad_dig,
    p1363,
  )
  let tag_mismatch = match v_mismatch {
    @agentic_crypto_ecdsa.Cip49TypedOutcome::InvalidSignature(r) =>
      classify_reject_tag(r)
    @agentic_crypto_ecdsa.Cip49TypedOutcome::Valid
    | @agentic_crypto_ecdsa.Cip49TypedOutcome::MalformedInputError(_) =>
      abort("expected VerifyEquationFailed")
  }
  assert_eq(tag_mismatch, 5)

  // 3. Separate typed MalformedInputDetail causes (off-curve pubkey vs malformed DER vs unknown profile)
  let offcurve_uncomp = FixedArray::make(65, b'\x00')
  offcurve_uncomp[0] = b'\x04'
  let sg_x_b = sg.x().to_be_bytes()
  let bad_y_b = sg.y().add(@field.FpSecp256k1::one()).to_be_bytes()
  for i = 0; i < 32; i = i + 1 {
    offcurve_uncomp[1 + i] = sg_x_b[i]
    offcurve_uncomp[33 + i] = bad_y_b[i]
  }
  let v_offcurve = @agentic_crypto_ecdsa.verify_profile_typed(
    @agentic_crypto_ecdsa.EcdsaProfile::DerSecp256k1,
    Bytes::from_array(offcurve_uncomp),
    dig,
    der,
  )
  let offcurve_cause = match v_offcurve {
    @agentic_crypto_ecdsa.ProfileVerifyTyped::MalformedInputError(detail) => {
      assert_true(detail.code() != @crypto_types.ProtocolErrorCode::Ok)
      detail.cause()
    }
    @agentic_crypto_ecdsa.ProfileVerifyTyped::Valid
    | @agentic_crypto_ecdsa.ProfileVerifyTyped::InvalidSignature(_) =>
      abort("expected MalformedInputError for off-curve pubkey")
  }
  assert_eq(offcurve_cause, @agentic_crypto_ecdsa.EcdsaMalformedCause::MalformedPubkey)

  let der_trailing = FixedArray::make(der.length() + 1, b'\x00')
  for i = 0; i < der.length(); i = i + 1 {
    der_trailing[i] = der[i]
  }
  let v_bad_der = @agentic_crypto_ecdsa.verify_profile_typed(
    @agentic_crypto_ecdsa.EcdsaProfile::DerSecp256k1,
    pub_c,
    dig,
    Bytes::from_array(der_trailing),
  )
  let bad_der_cause = match v_bad_der {
    @agentic_crypto_ecdsa.ProfileVerifyTyped::MalformedInputError(detail) => {
      assert_eq(detail.code(), @crypto_types.ProtocolErrorCode::TrailingBytes)
      detail.cause()
    }
    @agentic_crypto_ecdsa.ProfileVerifyTyped::Valid
    | @agentic_crypto_ecdsa.ProfileVerifyTyped::InvalidSignature(_) =>
      abort("expected MalformedInputError for trailing DER byte")
  }
  assert_eq(
    bad_der_cause,
    @agentic_crypto_ecdsa.EcdsaMalformedCause::MalformedDerSignature,
  )
  assert_true(bad_der_cause != offcurve_cause)

  // 4. Gate 3C: explicit curve selection on Rfc6979RawTeaching* — NO cross-curve fallback!
  // Find a compressed 33-byte pubkey that parses on BOTH secp256k1 and P-256 (same x-coordinate),
  // sign under secp256k1, and verify secp256k1 succeeds while P-256 fails and bare ID rejects UnknownProfile.
  let mut dual_priv_u = 1UL
  let mut dual_found = false
  for i = 1UL; i <= 64UL && !dual_found; i = i + 1UL {
    let cand_pt = @curve.scalar_mul_base_public_secp256k1(
      @field.FnSecp256k1::from_u64(i),
    )
      .to_affine()
      .unwrap()
    let cand_comp = cand_pt.to_sec1_compressed()
    match @curve.AffinePointP256::from_sec1_bytes(cand_comp) {
      Ok(_) => {
        dual_priv_u = i
        dual_found = true
      }
      Err(_) => ()
    }
  }
  assert_true(dual_found)
  let dual_d_k1 = @field.SecretScalarSecp256k1::from_be_bytes(
    @core.U256::from_u64(dual_priv_u).to_be_bytes(),
  ).unwrap()
  let dual_pub_c = @curve.scalar_mul_base_ct_secp256k1(dual_d_k1)
    .to_affine()
    .unwrap()
    .to_sec1_compressed()
  assert_true(@curve.AffinePointSecp256k1::from_sec1_bytes(dual_pub_c) is Ok(_))
  assert_true(@curve.AffinePointP256::from_sec1_bytes(dual_pub_c) is Ok(_))
  let dual_dig = @codec.sha256_digest(b"gate-3c-explicit-curve-check")
  let dual_sig = @agentic_crypto_ecdsa.derive_nonce_lease_secp256k1(
    dual_d_k1,
    dual_dig,
  )
    .unwrap()
    .consume_sign_raw(
      dual_d_k1,
      dual_dig,
      @agentic_crypto_ecdsa.LowSPolicy::AllowHighS,
    )
    .unwrap()
  let dual_p1363 = @codec.encode_ecdsa_p1363({
    r: dual_sig.r().to_be_bytes(),
    s: dual_sig.s().to_be_bytes(),
  })
  assert_true(
    @agentic_crypto_ecdsa.verify_profile_typed(
      @agentic_crypto_ecdsa.EcdsaProfile::Rfc6979RawTeachingSecp256k1,
      dual_pub_c,
      dual_dig.to_bytes(),
      dual_p1363,
    ).is_valid(),
  )
  // Same dual-parseable key + signature on explicit P-256 MUST fail (no fallback!)
  let cross_curve_res = @agentic_crypto_ecdsa.verify_profile_typed(
    @agentic_crypto_ecdsa.EcdsaProfile::Rfc6979RawTeachingP256,
    dual_pub_c,
    dual_dig.to_bytes(),
    dual_p1363,
  )
  assert_false(cross_curve_res.is_valid())
  // Bare legacy "Rfc6979RawTeaching" fails closed with UnknownProfile before any curve op
  let bare_res = @agentic_crypto_ecdsa.verify_profile(
    "Rfc6979RawTeaching",
    dual_pub_c,
    dual_dig.to_bytes(),
    dual_p1363,
  )
  assert_eq(
    bare_res.outcome(),
    @agentic_crypto_ecdsa.ProfileVerifyOutcome::MalformedInputError,
  )
  assert_eq(bare_res.code(), @crypto_types.ProtocolErrorCode::InvalidEncoding)
  assert_eq(
    bare_res.malformed_detail().unwrap().cause(),
    @agentic_crypto_ecdsa.EcdsaMalformedCause::UnknownProfile,
  )
}

///|
test "Bone 4: Split quotient section LowSScalar* (q o j = id_Q, j o q = normalize_low_s) and sealed RawSigned* on secp256k1 and P-256" {
  // ---- secp256k1 boundary checks: 1, floor(n/2), floor(n/2)+1, n-1 ----
  let k1_one = @field.NonZeroScalarSecp256k1::from_u256_checked(@core.U256::one()).unwrap()
  let k1_half = @field.NonZeroScalarSecp256k1::from_u256_checked(
    @field.secp256k1_half_n(),
  ).unwrap()
  let k1_half_plus1 = @field.NonZeroScalarSecp256k1::from_u256_checked(
    @field.secp256k1_half_n().adc(@core.U256::one(), 0UL).value,
  ).unwrap()
  let k1_nm1 = @field.NonZeroScalarSecp256k1::from_u256_checked(
    @field.secp256k1_n().sbb(@core.U256::one(), 0UL).value,
  ).unwrap()
  let (k1_q1, k1_f1) = @field.normalize_low_s_typed_secp256k1(k1_one)
  let (k1_qh, k1_fh) = @field.normalize_low_s_typed_secp256k1(k1_half)
  let (k1_qhp1, k1_fhp1) = @field.normalize_low_s_typed_secp256k1(k1_half_plus1)
  let (k1_qnm1, k1_fnm1) = @field.normalize_low_s_typed_secp256k1(k1_nm1)
  assert_false(k1_f1)
  assert_false(k1_fh)
  assert_true(k1_fhp1)
  assert_true(k1_fnm1)
  assert_eq(k1_q1, k1_qnm1)
  assert_eq(k1_qh, k1_qhp1)
  assert_true(
    @field.LowSScalarSecp256k1::from_nonzero_checked(k1_half) is Some(_),
  )
  assert_true(
    @field.LowSScalarSecp256k1::from_nonzero_checked(k1_half_plus1) is None,
  )

  // ---- secp256k1 signing & verifier separation via sealed NonceLease + RawSignedSecp256k1 ----
  let k1_d = @field.SecretScalarSecp256k1::from_be_bytes(
    @core.U256::from_u64(42UL).to_be_bytes(),
  ).unwrap()
  let k1_q = @curve.scalar_mul_base_ct_secp256k1(k1_d).to_affine().unwrap()
  let k1_dig = @codec.sha256_digest(b"bone4-secp256k1-quotient-section")
  let k1_strict = @agentic_crypto_ecdsa.derive_nonce_lease_secp256k1(
    k1_d,
    k1_dig,
  )
    .unwrap()
    .consume_sign_raw(
      k1_d,
      k1_dig,
      @agentic_crypto_ecdsa.LowSPolicy::StrictLowS,
    )
    .unwrap()
  assert_true(k1_strict.is_low_s_enforced())
  let k1_low_typed = k1_strict.low_s().unwrap()
  let k1_r = k1_strict.r()
  let k1_s_low = k1_low_typed.as_nonzero()
  let k1_s_high = k1_s_low.to_fn().neg().to_nonzero().unwrap()

  // Section law q(j(x)) = (x, false) and orbit invariance q(s) = q(n - s)
  let (k1_fixed, k1_fixed_high) = @field.normalize_low_s_typed_secp256k1(
    k1_low_typed.as_nonzero(),
  )
  assert_eq(k1_fixed, k1_low_typed)
  assert_false(k1_fixed_high)
  let (k1_from_high, k1_was_high) = @field.normalize_low_s_typed_secp256k1(
    k1_s_high,
  )
  assert_eq(k1_from_high, k1_low_typed)
  assert_true(k1_was_high)
  assert_true(k1_low_typed.is_low_s())
  assert_false(@field.is_low_s_secp256k1(k1_s_high))

  let k1_low_p1363 = @codec.encode_ecdsa_p1363({
    r: k1_r.to_be_bytes(),
    s: k1_s_low.to_be_bytes(),
  })
  let k1_high_p1363 = @codec.encode_ecdsa_p1363({
    r: k1_r.to_be_bytes(),
    s: k1_s_high.to_be_bytes(),
  })
  let k1_low_der = @codec.encode_ecdsa_der({
    r: k1_r.to_be_bytes(),
    s: k1_s_low.to_be_bytes(),
  })
  let k1_high_der = @codec.encode_ecdsa_der({
    r: k1_r.to_be_bytes(),
    s: k1_s_high.to_be_bytes(),
  })
  let k1_pub = k1_q.to_sec1_compressed()
  assert_true(
    @agentic_crypto_ecdsa.verify_secp256k1_der(
      k1_pub,
      k1_dig.to_bytes(),
      k1_low_der,
    ).is_valid(),
  )
  assert_true(
    @agentic_crypto_ecdsa.verify_secp256k1_der(
      k1_pub,
      k1_dig.to_bytes(),
      k1_high_der,
    ).is_valid(),
  )
  assert_true(
    @agentic_crypto_ecdsa.verify_secp256k1_cip49_typed(
      k1_pub,
      k1_dig.to_bytes(),
      k1_low_p1363,
    ).is_valid(),
  )
  match
    @agentic_crypto_ecdsa.verify_secp256k1_cip49_typed(
      k1_pub,
      k1_dig.to_bytes(),
      k1_high_p1363,
    ) {
    @agentic_crypto_ecdsa.Cip49TypedOutcome::InvalidSignature(
      @agentic_crypto_ecdsa.EcdsaRejectReason::HighSRejected,
    ) => ()
    _ => abort("CIP-49 must reject high-S with typed HighSRejected")
  }
  assert_true(
    @agentic_crypto_ecdsa.verify_secp256k1_bitcoin_der(
      k1_pub,
      k1_dig.to_bytes(),
      k1_low_der,
    ).is_valid(),
  )
  let btc_high_res = @agentic_crypto_ecdsa.verify_secp256k1_bitcoin_der(
    k1_pub,
    k1_dig.to_bytes(),
    k1_high_der,
  )
  assert_eq(
    btc_high_res.outcome,
    @agentic_crypto_ecdsa.ProfileVerifyOutcome::MalformedInputError,
  )
  assert_eq(
    btc_high_res.malformed_detail().unwrap().cause(),
    @agentic_crypto_ecdsa.EcdsaMalformedCause::HighSDerSignature,
  )

  // ---- P-256 boundary checks: 1, floor(n/2), floor(n/2)+1, n-1 ----
  let p2_one = @field.NonZeroScalarP256::from_u256_checked(@core.U256::one()).unwrap()
  let p2_half = @field.NonZeroScalarP256::from_u256_checked(
    @field.p256_half_n(),
  ).unwrap()
  let p2_half_plus1 = @field.NonZeroScalarP256::from_u256_checked(
    @field.p256_half_n().adc(@core.U256::one(), 0UL).value,
  ).unwrap()
  let p2_nm1 = @field.NonZeroScalarP256::from_u256_checked(
    @field.p256_n().sbb(@core.U256::one(), 0UL).value,
  ).unwrap()
  let (p2_q1, p2_f1) = @field.normalize_low_s_typed_p256(p2_one)
  let (p2_qh, p2_fh) = @field.normalize_low_s_typed_p256(p2_half)
  let (p2_qhp1, p2_fhp1) = @field.normalize_low_s_typed_p256(p2_half_plus1)
  let (p2_qnm1, p2_fnm1) = @field.normalize_low_s_typed_p256(p2_nm1)
  assert_false(p2_f1)
  assert_false(p2_fh)
  assert_true(p2_fhp1)
  assert_true(p2_fnm1)
  assert_eq(p2_q1, p2_qnm1)
  assert_eq(p2_qh, p2_qhp1)
  assert_true(@field.LowSScalarP256::from_nonzero_checked(p2_half) is Some(_))
  assert_true(
    @field.LowSScalarP256::from_nonzero_checked(p2_half_plus1) is None,
  )

  // ---- P-256 signing & verifier separation via sealed NonceLease + RawSignedP256 ----
  let p2_d = @field.SecretScalarP256::from_be_bytes(
    @core.U256::from_u64(42UL).to_be_bytes(),
  ).unwrap()
  let p2_q = @curve.scalar_mul_base_ct_p256(p2_d).to_affine().unwrap()
  let p2_dig = @codec.sha256_digest(b"bone4-p256-quotient-section")
  let p2_strict = @agentic_crypto_ecdsa.derive_nonce_lease_p256(p2_d, p2_dig)
    .unwrap()
    .consume_sign_raw(
      p2_d,
      p2_dig,
      @agentic_crypto_ecdsa.LowSPolicy::StrictLowS,
    )
    .unwrap()
  assert_true(p2_strict.is_low_s_enforced())
  let p2_low_typed = p2_strict.low_s().unwrap()
  let p2_r = p2_strict.r()
  let p2_s_low = p2_low_typed.as_nonzero()
  let p2_s_high = p2_s_low.to_fn().neg().to_nonzero().unwrap()

  let (p2_fixed, p2_fixed_high) = @field.normalize_low_s_typed_p256(
    p2_low_typed.as_nonzero(),
  )
  assert_eq(p2_fixed, p2_low_typed)
  assert_false(p2_fixed_high)
  let (p2_from_high, p2_was_high) = @field.normalize_low_s_typed_p256(p2_s_high)
  assert_eq(p2_from_high, p2_low_typed)
  assert_true(p2_was_high)

  let p2_pub = p2_q.to_sec1_compressed()
  let p2_low_der = @codec.encode_ecdsa_der({
    r: p2_r.to_be_bytes(),
    s: p2_s_low.to_be_bytes(),
  })
  let p2_high_der = @codec.encode_ecdsa_der({
    r: p2_r.to_be_bytes(),
    s: p2_s_high.to_be_bytes(),
  })
  assert_true(
    @agentic_crypto_ecdsa.verify_p256_der(p2_pub, p2_dig.to_bytes(), p2_low_der).is_valid(),
  )
  assert_true(
    @agentic_crypto_ecdsa.verify_p256_der(
      p2_pub,
      p2_dig.to_bytes(),
      p2_high_der,
    ).is_valid(),
  )
  assert_true(
    @agentic_crypto_ecdsa.verify_core_p256(
      p2_q,
      p2_dig,
      p2_r.to_fn(),
      p2_s_low.to_fn(),
      @agentic_crypto_ecdsa.LowSPolicy::StrictLowS,
    ).is_valid(),
  )
  assert_eq(
    @agentic_crypto_ecdsa.verify_core_p256(
      p2_q,
      p2_dig,
      p2_r.to_fn(),
      p2_s_high.to_fn(),
      @agentic_crypto_ecdsa.LowSPolicy::StrictLowS,
    ).reject_reason(),
    Some(@agentic_crypto_ecdsa.EcdsaRejectReason::HighSRejected),
  )

  // ---- Exhaustive n = 67 split quotient property loop (`C13`) ----
  // Iterates over EVERY nonzero scalar s in 1..=66 (`half_n = 33`), verifying:
  //   - canonical section q(j(x)) == x for all x in 1..=33
  //   - idempotence q(q(s)) == q(s)
  //   - C_2 orbit invariance q(s) == q(n - s)
  //   - strict partition of F_67* into 33 low-S and 33 high-S elements
  let n67 = 67
  let half67 = n67 / 2
  fn q67(s : Int) -> Int {
    if s <= half67 { s } else { n67 - s }
  }
  let mut low_count = 0
  let mut high_count = 0
  for s = 1; s < n67; s = s + 1 {
    let qs = q67(s)
    let neg_s = n67 - s
    assert_true(qs >= 1 && qs <= half67)
    assert_eq(q67(qs), qs) // idempotence j o q o j o q == j o q
    assert_eq(q67(neg_s), qs) // C_2 orbit invariance q(n - s) == q(s)
    if s <= half67 {
      assert_eq(qs, s) // section law q o j == id_Q
      assert_true(neg_s > half67)
      low_count = low_count + 1
    } else {
      assert_eq(qs, neg_s)
      assert_true(neg_s <= half67)
      high_count = high_count + 1
    }
  }
  assert_eq(low_count, 33)
  assert_eq(high_count, 33)
}

///|
test "Bone 5: Single-use NonceLease + DurableJournalSink + EcdsaCustodySigner custody negative controls (D10)" {
  let dig1 = @codec.sha256_digest(b"bone5-message-alpha")
  let dig2 = @codec.sha256_digest(b"bone5-message-beta")

  // ---- Part A: Positive custody control — NonceLease blocks reuse on BOTH curves (including via alias!) ----
  let d_k1_bytes = @codec.hex_to_bytes(
    "4b39c58e2f0a17d4c6b8910e5f23a46798c1d2e3f405162738495a6b7c8d9e0f",
  )
  let d_k1 = @field.SecretScalarSecp256k1::from_be_bytes(d_k1_bytes).unwrap()
  let q_k1 = @curve.scalar_mul_base_ct_secp256k1(d_k1).to_affine().unwrap()

  let lease_k1 = @agentic_crypto_ecdsa.derive_nonce_lease_secp256k1(d_k1, dig1).unwrap()
  let lease_k1_alias = lease_k1
  assert_false(lease_k1.is_consumed())
  let signed_k1 = lease_k1
    .consume_sign_raw(
      d_k1,
      dig1,
      @agentic_crypto_ecdsa.LowSPolicy::StrictLowS,
    )
    .unwrap()
  assert_true(lease_k1.is_consumed())
  assert_true(lease_k1_alias.is_consumed())
  assert_true(
    @agentic_crypto_ecdsa.verify_core_secp256k1(
      q_k1,
      dig1,
      signed_k1.r().to_fn(),
      signed_k1.s().to_fn(),
      @agentic_crypto_ecdsa.LowSPolicy::StrictLowS,
    ).is_valid(),
  )
  // Second use attempt on the SAME lease or its alias MUST fail closed with NonceAlreadyConsumed
  assert_eq(
    lease_k1_alias.consume_sign_raw(
      d_k1,
      dig2,
      @agentic_crypto_ecdsa.LowSPolicy::StrictLowS,
    ),
    Err(@agentic_crypto_ecdsa.NonceLeaseError::NonceAlreadyConsumed),
  )
  assert_eq(
    lease_k1.consume_for_r(),
    Err(@agentic_crypto_ecdsa.NonceLeaseError::NonceAlreadyConsumed),
  )

  // Distinct digests produce distinct RFC 6979 commitments r1 != r2 without exposing k
  let r1_rfc_k1 = @agentic_crypto_ecdsa.derive_nonce_lease_secp256k1(d_k1, dig1)
    .unwrap()
    .consume_for_r()
    .unwrap()
  let r2_rfc_k1 = @agentic_crypto_ecdsa.derive_nonce_lease_secp256k1(d_k1, dig2)
    .unwrap()
    .consume_for_r()
    .unwrap()
  assert_true(r1_rfc_k1 != r2_rfc_k1)

  let d_p2_bytes = @codec.hex_to_bytes(
    "c9afa9d845ba75166b5c215767b1d6934e50c3db36e89b127b8a622b120f6721",
  )
  let d_p2 = @field.SecretScalarP256::from_be_bytes(d_p2_bytes).unwrap()
  let q_p2 = @curve.scalar_mul_base_ct_p256(d_p2).to_affine().unwrap()

  let lease_p2 = @agentic_crypto_ecdsa.derive_nonce_lease_p256(d_p2, dig1).unwrap()
  let lease_p2_alias = lease_p2
  assert_false(lease_p2.is_consumed())
  let signed_p2 = lease_p2
    .consume_sign_raw(
      d_p2,
      dig1,
      @agentic_crypto_ecdsa.LowSPolicy::StrictLowS,
    )
    .unwrap()
  assert_true(lease_p2.is_consumed())
  assert_true(lease_p2_alias.is_consumed())
  assert_true(
    @agentic_crypto_ecdsa.verify_core_p256(
      q_p2,
      dig1,
      signed_p2.r().to_fn(),
      signed_p2.s().to_fn(),
      @agentic_crypto_ecdsa.LowSPolicy::StrictLowS,
    ).is_valid(),
  )
  assert_eq(
    lease_p2_alias.consume_sign_raw(
      d_p2,
      dig2,
      @agentic_crypto_ecdsa.LowSPolicy::StrictLowS,
    ),
    Err(@agentic_crypto_ecdsa.NonceLeaseError::NonceAlreadyConsumed),
  )
  let r1_rfc_p2 = @agentic_crypto_ecdsa.derive_nonce_lease_p256(d_p2, dig1)
    .unwrap()
    .consume_for_r()
    .unwrap()
  let r2_rfc_p2 = @agentic_crypto_ecdsa.derive_nonce_lease_p256(d_p2, dig2)
    .unwrap()
    .consume_for_r()
    .unwrap()
  assert_true(r1_rfc_p2 != r2_rfc_p2)

  // ---- Part B: DurableJournalSink custody enforcement across all 4 targets ----
  let seed = @codec.hex_to_bytes(
    "5152535455565758595a5b5c5d5e5f606162636465666768696a6b6c6d6e6f70",
  )
  let mem_sink = @custody.MemoryJournalSink::new()
  let journal = try! @custody.CustodyJournal::new_with_seed(seed)
  let rkey : @vocab.EcdsaNonceReservationKey = {
    curve: @vocab.EcdsaCurve::Secp256k1,
    profile_id: "Secp256k1Cip49",
    physical_key_id: "phys-bone5-k1",
    key_epoch: 1L,
    digest_mod_n_hex: @field.bits2int_mod_n_secp256k1(dig1).to_hex_be(),
    retry_idx: 0,
  }
  let nonce_ident = rkey.to_nonce_identity()
  let intent_dig = @codec.sha256_digest(dig1.to_bytes())
  let phys_key_hex = @codec.sha256_hex(b"phys-bone5-k1")
  let req1 : @crypto_types.RequestIdentity = {
    request_id: "bone5-req-1",
    intent_digest: intent_dig,
    key_id: "bone5-k1",
    key_epoch: 1L,
  }
  try! journal.record_pending(
    req1,
    @crypto_types.KeyOperation::Sign,
    Some(nonce_ident),
    phys_key_hex,
    1L,
    "ecdsa-custody-signer",
  )
  try! journal.flush_to_sink(mem_sink)
  // Restored journal from DurableJournalSink retains the reserved nonce and rejects reuse!
  let restored = try! @custody.CustodyJournal::restore_from_sink(mem_sink, seed)
  assert_true(try! restored.is_nonce_reserved(phys_key_hex, nonce_ident))
  let req2 : @crypto_types.RequestIdentity = {
    request_id: "bone5-req-2",
    intent_digest: intent_dig,
    key_id: "bone5-k1",
    key_epoch: 1L,
  }
  let dup_res = try {
    restored.record_pending(
      req2,
      @crypto_types.KeyOperation::Sign,
      Some(nonce_ident),
      phys_key_hex,
      1L,
      "ecdsa-custody-signer",
    )
    Ok(())
  } catch {
    e => Err(e.error_code())
  }
  assert_eq(dup_res, Err(@crypto_types.ProtocolErrorCode::NonceAlreadyReserved))

  // ---- Part C (`D10`): Custody fail-closed control (non-persistent MemoryJournalSink rejected;
  // full native POSIX durable EcdsaCustodySigner NonceAlreadyReserved negative test lives in
  // `crypto_ecdsa_native_test.mbt`) ----
  if @agentic_crypto_ecdsa.current_target_capability().sign_supported {
    let vault = @agentic_crypto_ecdsa.GuardedSecretVault::open_native_strict().unwrap()
    assert_true(
      @agentic_crypto_ecdsa.EcdsaCustodySigner::with_journal_sink(
        @crypto_types.TargetArch::Native,
        seed,
        mem_sink,
        vault~,
      )
        is Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
    )
  }
}
