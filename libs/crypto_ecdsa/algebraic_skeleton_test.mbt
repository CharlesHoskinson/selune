///|
/// Executable 5-Bone Algebraic Skeleton Test Vector Suite (`P11`, `docs/ALGEBRAIC-CRYPTO-SKELETON.md`)
/// Runs identically across ALL 4 targets (`native`, `wasm`, `wasm-gc`, `js`), proving Silverfire's
/// production ECDSA types and operations obey all five algebraic bones:
///   Bone 1: Distinct Prime Fields (`Fp != Fn`) & Non-Additive Crossing (`can_p mod n`)
///   Bone 2: Curve Equalizer (`E(Fp) -> Fp x Fp => Fp`) & Projective RCB Commuting Square
///   Bone 3: Products (`struct RawEcdsaSignature`) & Coproducts (`Cip49VerifyResult` / `EcdsaVerifyReport`)
///   Bone 4: Split Quotient Section (`Q = X / C_2`, `q o j = id_Q`, `j o q = normalize_low_s`)
///   Bone 5: Substructural Nonce-Reuse Key Extraction & RFC 6979 Nonce Uniqueness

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
        // Tangent doubling: lambda = (3 * x1^2) / (2 * y1)
        let num = x1.sqr().mul(@field.FpSecp256k1::from_u64(3UL))
        let den = y1.add(y1)
        let lam = num.mul(den.inv_ct())
        let x3 = lam.sqr().sub(x1).sub(x2)
        let y3 = lam.mul(x1.sub(x3)).sub(y1)
        Some(@curve.AffinePointSecp256k1::from_coords_checked(x3, y3).unwrap())
      } else {
        // Chord addition: lambda = (y2 - y1) / (x2 - x1)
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
        // Tangent doubling: lambda = (3 * x1^2 - 3) / (2 * y1)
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
test "Bone 1: Distinct prime fields (Fp != Fn) and non-additive crossing can_p mod n on toy E(F_79), secp256k1, and P-256" {
  // 1. Exact toy-curve vector from docs/ALGEBRAIC-CRYPTO-SKELETON.md: E(F_79), n = 67
  let p_toy = 79
  let n_toy = 67
  let add_then_cross = (78 + 1) % p_toy % n_toy
  let cross_then_add = (78 % n_toy + 1 % n_toy) % n_toy
  assert_eq(78 % n_toy, 11)
  assert_eq(add_then_cross, 0)
  assert_eq(cross_then_add, 12)
  assert_true(add_then_cross != cross_then_add)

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

  // Equalizer boundary accepts on-curve points and rejects off-curve pairs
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

  // Commuting square: pi(RCB_add(lift(P), lift(Q))) == affine_add(P, Q)
  let s_id = @curve.ProjectivePointSecp256k1::identity()
  let s_lift_g = @curve.ProjectivePointSecp256k1::from_affine(sg)
  let s_lift_2g = s_lift_g.double() // non-trivial Z != 1
  let s_lift_3g = s_lift_2g.add(s_lift_g)
  // Distinct P + Q (2G + 3G)
  assert_eq(
    s_lift_2g.add(s_lift_3g).to_affine(),
    textbook_affine_add_secp256k1(Some(s2g), Some(s3g)),
  )
  // Doubling P + P (2G + 2G and G + G)
  assert_eq(
    s_lift_g.add(s_lift_g).to_affine(),
    textbook_affine_add_secp256k1(Some(sg), Some(sg)),
  )
  assert_eq(
    s_lift_2g.add(s_lift_2g).to_affine(),
    textbook_affine_add_secp256k1(Some(s2g), Some(s2g)),
  )
  // Inverse P + (-P) = O
  assert_eq(
    s_lift_2g.add(s_lift_2g.neg()).to_affine(),
    textbook_affine_add_secp256k1(Some(s2g), Some(s2g.neg())),
  )
  assert_true(s_lift_2g.add(s_lift_2g.neg()).is_identity())
  // Identity P + O = P, O + P = P, O + O = O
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
test "Bone 3: Products (struct RawEcdsaSignature) and Coproducts (typed verify result separation)" {
  let pub_hex = "0279be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798"
  let dig_hex = "af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf"
  let r_hex = "58db657bcd631038bea07b4941172f0167aca98f12b55e3176bd1c35435d6501"
  let s_low_hex = "3a78e73d8ff8ab554e13c10f6390d81a882f91945d6275493882676170b53a57"
  let s_high_hex = "c58718c2700754aab1ec3ef09c6f27e4327f4b5251e62af2874ff72b5f8106ea"

  // 1. Product universal property: projections (sig.r, sig.s) uniquely reconstruct sig across codecs
  let r_bytes = @codec.hex_to_bytes(r_hex)
  let s_bytes = @codec.hex_to_bytes(s_low_hex)
  let sig : @codec.RawEcdsaSignature = { r: r_bytes, s: s_bytes }
  let reconstructed : @codec.RawEcdsaSignature = { r: sig.r, s: sig.s }
  assert_eq(reconstructed, sig)
  let p1363 = @codec.encode_ecdsa_p1363(sig)
  let der = @codec.encode_ecdsa_der(sig)
  assert_eq(@codec.decode_ecdsa_p1363_exact(p1363), sig)
  assert_eq(@codec.decode_ecdsa_der_strict(der), sig)

  // 2. Coproduct separation: distinct failure causes NEVER collapse into a bare Bool
  let pub_c = @codec.hex_to_bytes(pub_hex)
  let dig = @codec.hex_to_bytes(dig_hex)
  let bad_dig = @codec.hex_to_bytes(
    "bf2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf",
  )

  // Valid
  let v_ok = @agentic_crypto_ecdsa.verify_secp256k1_cip49(pub_c, dig, p1363)
  assert_eq(v_ok, @agentic_crypto_ecdsa.Cip49VerifyOutcome::Valid)

  // High-S rejection (distinct variant + reason)
  let v_high = @agentic_crypto_ecdsa.verify_secp256k1_cip49(
    pub_c,
    dig,
    @codec.hex_to_bytes(r_hex + s_high_hex),
  )
  assert_eq(
    v_high,
    @agentic_crypto_ecdsa.Cip49VerifyOutcome::InvalidSignature("HighSRejected"),
  )

  // Algebraic equation mismatch (distinct reason from HighSRejected)
  let v_mismatch = @agentic_crypto_ecdsa.verify_secp256k1_cip49(
    pub_c,
    bad_dig,
    p1363,
  )
  assert_eq(
    v_mismatch,
    @agentic_crypto_ecdsa.Cip49VerifyOutcome::InvalidSignature("VerifyEquationFailed"),
  )

  // Off-curve / infinity public key -> MalformedInputError
  let sg = @curve.generator_secp256k1()
  let offcurve_uncomp = FixedArray::make(65, b'\x00')
  offcurve_uncomp[0] = b'\x04'
  let sg_x_b = sg.x().to_be_bytes()
  let bad_y_b = sg.y().add(@field.FpSecp256k1::one()).to_be_bytes()
  for i = 0; i < 32; i = i + 1 {
    offcurve_uncomp[1 + i] = sg_x_b[i]
    offcurve_uncomp[33 + i] = bad_y_b[i]
  }
  let v_offcurve = @agentic_crypto_ecdsa.verify_secp256k1_der(
    Bytes::from_array(offcurve_uncomp),
    dig,
    der,
  )
  assert_eq(v_offcurve.outcome, @agentic_crypto_ecdsa.ProfileVerifyOutcome::MalformedInputError)

  // Malformed DER (trailing garbage byte) -> MalformedInputError with distinct reason
  let der_trailing = FixedArray::make(der.length() + 1, b'\x00')
  for i = 0; i < der.length(); i = i + 1 {
    der_trailing[i] = der[i]
  }
  let v_bad_der = @agentic_crypto_ecdsa.verify_secp256k1_der(
    pub_c,
    dig,
    Bytes::from_array(der_trailing),
  )
  assert_eq(v_bad_der.outcome, @agentic_crypto_ecdsa.ProfileVerifyOutcome::MalformedInputError)
  assert_true(v_bad_der.reason != v_offcurve.reason)
  assert_true(v_high != v_mismatch)
  assert_true(v_ok != v_high)
}

///|
test "Bone 4: Split quotient section Q = X / C_2 (q o j = id_Q, j o q = normalize_low_s) on secp256k1 and P-256" {
  // ---- secp256k1 ----
  let k1_d = @field.SecretScalarSecp256k1::from_be_bytes(
    @core.U256::from_u64(42UL).to_be_bytes(),
  ).unwrap()
  let k1_q = @curve.scalar_mul_base_ct_secp256k1(k1_d).to_affine().unwrap()
  let k1_dig = @codec.sha256_digest(b"bone4-secp256k1-quotient-section")
  let k1_k = @agentic_crypto_ecdsa.derive_k_secp256k1(k1_d, k1_dig).unwrap()
  let k1_big_r = @curve.scalar_mul_base_ct_secp256k1(k1_k).to_affine().unwrap()
  let k1_r = @field.fp_to_fn_secp256k1(k1_big_r.x()).to_nonzero().unwrap()
  let k1_z = @field.bits2int_mod_n_secp256k1(k1_dig)
  let k1_s_raw = k1_k.to_nonzero_for_signing().inv().to_fn()
    .mul(k1_z.add(k1_r.to_fn().mul(k1_d.to_nonzero_for_signing().to_fn())))
    .to_nonzero()
    .unwrap()
  let (k1_s_low, _) = @field.normalize_low_s_secp256k1(k1_s_raw)
  let k1_s_high = k1_s_low.to_fn().neg().to_nonzero().unwrap()

  // Section property (q o j = id_Q): low-S is fixed with was_high == false
  let (k1_fixed, k1_fixed_high) = @field.normalize_low_s_secp256k1(k1_s_low)
  assert_eq(k1_fixed, k1_s_low)
  assert_false(k1_fixed_high)
  // C_2 orbit invariance: (r, s) and (r, n - s) map to the exact same canonical low-S representative
  let (k1_from_high, k1_was_high) = @field.normalize_low_s_secp256k1(k1_s_high)
  assert_eq(k1_from_high, k1_s_low)
  assert_true(k1_was_high)
  // Idempotence: normalize(normalize(s)) == normalize(s)
  assert_eq(@field.normalize_low_s_secp256k1(k1_from_high).0, k1_s_low)
  // Strict half-order bounds: low_s <= n/2, high_s > n/2
  assert_true(@field.is_low_s_secp256k1(k1_s_low))
  assert_false(@field.is_low_s_secp256k1(k1_s_high))

  // Verifier separation: raw verifier accepts BOTH twins in X; strict CIP-49 & Bitcoin-DER accept low-S ONLY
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
  assert_true(@agentic_crypto_ecdsa.verify_secp256k1_der(k1_pub, k1_dig.to_bytes(), k1_low_der).is_valid())
  assert_true(@agentic_crypto_ecdsa.verify_secp256k1_der(k1_pub, k1_dig.to_bytes(), k1_high_der).is_valid())
  assert_eq(
    @agentic_crypto_ecdsa.verify_secp256k1_cip49(k1_pub, k1_dig.to_bytes(), k1_low_p1363),
    @agentic_crypto_ecdsa.Cip49VerifyOutcome::Valid,
  )
  assert_eq(
    @agentic_crypto_ecdsa.verify_secp256k1_cip49(k1_pub, k1_dig.to_bytes(), k1_high_p1363),
    @agentic_crypto_ecdsa.Cip49VerifyOutcome::InvalidSignature("HighSRejected"),
  )
  assert_true(@agentic_crypto_ecdsa.verify_secp256k1_bitcoin_der(k1_pub, k1_dig.to_bytes(), k1_low_der).is_valid())
  assert_eq(
    @agentic_crypto_ecdsa.verify_secp256k1_bitcoin_der(k1_pub, k1_dig.to_bytes(), k1_high_der).reason,
    "HighSRejected",
  )

  // ---- P-256 ----
  let p2_d = @field.SecretScalarP256::from_be_bytes(
    @core.U256::from_u64(42UL).to_be_bytes(),
  ).unwrap()
  let p2_q = @curve.scalar_mul_base_ct_p256(p2_d).to_affine().unwrap()
  let p2_dig = @codec.sha256_digest(b"bone4-p256-quotient-section")
  let p2_k = @agentic_crypto_ecdsa.derive_k_p256(p2_d, p2_dig).unwrap()
  let p2_big_r = @curve.scalar_mul_base_ct_p256(p2_k).to_affine().unwrap()
  let p2_r = @field.fp_to_fn_p256(p2_big_r.x()).to_nonzero().unwrap()
  let p2_z = @field.bits2int_mod_n_p256(p2_dig)
  let p2_s_raw = p2_k.to_nonzero_for_signing().inv().to_fn()
    .mul(p2_z.add(p2_r.to_fn().mul(p2_d.to_nonzero_for_signing().to_fn())))
    .to_nonzero()
    .unwrap()
  let (p2_s_low, _) = @field.normalize_low_s_p256(p2_s_raw)
  let p2_s_high = p2_s_low.to_fn().neg().to_nonzero().unwrap()

  let (p2_fixed, p2_fixed_high) = @field.normalize_low_s_p256(p2_s_low)
  assert_eq(p2_fixed, p2_s_low)
  assert_false(p2_fixed_high)
  let (p2_from_high, p2_was_high) = @field.normalize_low_s_p256(p2_s_high)
  assert_eq(p2_from_high, p2_s_low)
  assert_true(p2_was_high)
  assert_eq(@field.normalize_low_s_p256(p2_from_high).0, p2_s_low)
  assert_true(@field.is_low_s_p256(p2_s_low))
  assert_false(@field.is_low_s_p256(p2_s_high))

  let p2_pub = p2_q.to_sec1_compressed()
  let p2_low_der = @codec.encode_ecdsa_der({
    r: p2_r.to_be_bytes(),
    s: p2_s_low.to_be_bytes(),
  })
  let p2_high_der = @codec.encode_ecdsa_der({
    r: p2_r.to_be_bytes(),
    s: p2_s_high.to_be_bytes(),
  })
  assert_true(@agentic_crypto_ecdsa.verify_p256_der(p2_pub, p2_dig.to_bytes(), p2_low_der).is_valid())
  assert_true(@agentic_crypto_ecdsa.verify_p256_der(p2_pub, p2_dig.to_bytes(), p2_high_der).is_valid())
  assert_eq(
    @agentic_crypto_ecdsa.verify_core_p256(p2_q, p2_dig, p2_r.to_fn(), p2_s_low.to_fn(), true),
    @agentic_crypto_ecdsa.EcdsaVerifyOutcome::Valid,
  )
  assert_eq(
    @agentic_crypto_ecdsa.verify_core_p256(p2_q, p2_dig, p2_r.to_fn(), p2_s_high.to_fn(), true),
    @agentic_crypto_ecdsa.EcdsaVerifyOutcome::Invalid("HighSRejected"),
  )
}

///|
test "Bone 5: Substructural nonce-reuse key extraction d = (s2*z1 - s1*z2)*(r*(s1 - s2))^-1 mod n and RFC 6979 nonce distinctness" {
  let dig1 = @codec.sha256_digest(b"bone5-message-alpha")
  let dig2 = @codec.sha256_digest(b"bone5-message-beta")

  // ---- secp256k1 ----
  let d_k1_bytes = @codec.hex_to_bytes(
    "4b39c58e2f0a17d4c6b8910e5f23a46798c1d2e3f405162738495a6b7c8d9e0f",
  )
  let d_k1 = @field.SecretScalarSecp256k1::from_be_bytes(d_k1_bytes).unwrap()
  let d_k1_fn = d_k1.to_nonzero_for_signing().to_fn()
  let q_k1 = @curve.scalar_mul_base_ct_secp256k1(d_k1).to_affine().unwrap()

  // Simulate catastrophic nonce reuse (same k for dig1 and dig2)
  let k_reused_k1 = @agentic_crypto_ecdsa.derive_k_secp256k1(d_k1, dig1).unwrap()
  let r_pt_k1 = @curve.scalar_mul_base_ct_secp256k1(k_reused_k1).to_affine().unwrap()
  let r_k1 = @field.fp_to_fn_secp256k1(r_pt_k1.x()).to_nonzero().unwrap()
  let z1_k1 = @field.bits2int_mod_n_secp256k1(dig1)
  let z2_k1 = @field.bits2int_mod_n_secp256k1(dig2)
  let kinv_k1 = k_reused_k1.to_nonzero_for_signing().inv().to_fn()
  let s1_k1 = kinv_k1.mul(z1_k1.add(r_k1.to_fn().mul(d_k1_fn)))
  let s2_k1 = kinv_k1.mul(z2_k1.add(r_k1.to_fn().mul(d_k1_fn)))
  assert_eq(
    @agentic_crypto_ecdsa.verify_core_secp256k1(q_k1, dig1, r_k1.to_fn(), s1_k1, false),
    @agentic_crypto_ecdsa.EcdsaVerifyOutcome::Valid,
  )
  assert_eq(
    @agentic_crypto_ecdsa.verify_core_secp256k1(q_k1, dig2, r_k1.to_fn(), s2_k1, false),
    @agentic_crypto_ecdsa.EcdsaVerifyOutcome::Valid,
  )
  // Exact modular extraction: d = (s2*z1 - s1*z2) * (r*(s1 - s2))^-1 mod n
  let num_k1 = s2_k1.mul(z1_k1).sub(s1_k1.mul(z2_k1))
  let den_k1 = r_k1.to_fn().mul(s1_k1.sub(s2_k1)).to_nonzero().unwrap()
  let d_recovered_k1 = num_k1.mul(den_k1.inv().to_fn())
  assert_eq(d_recovered_k1, d_k1_fn)
  assert_eq(d_recovered_k1.to_be_bytes(), d_k1_bytes)

  // RFC 6979 produces distinct nonces k1 != k2 (and distinct r1 != r2) for distinct digests
  let k1_rfc_k1 = @agentic_crypto_ecdsa.derive_k_secp256k1(d_k1, dig1).unwrap()
  let k2_rfc_k1 = @agentic_crypto_ecdsa.derive_k_secp256k1(d_k1, dig2).unwrap()
  assert_true(
    k1_rfc_k1.to_nonzero_for_signing().to_be_bytes() !=
    k2_rfc_k1.to_nonzero_for_signing().to_be_bytes(),
  )
  let r1_rfc_k1 = @curve.scalar_mul_base_ct_secp256k1(k1_rfc_k1).to_affine().unwrap().x()
  let r2_rfc_k1 = @curve.scalar_mul_base_ct_secp256k1(k2_rfc_k1).to_affine().unwrap().x()
  assert_true(@field.fp_to_fn_secp256k1(r1_rfc_k1) != @field.fp_to_fn_secp256k1(r2_rfc_k1))

  // ---- P-256 ----
  let d_p2_bytes = @codec.hex_to_bytes(
    "c9afa9d845ba75166b5c215767b1d6934e50c3db36e89b127b8a622b120f6721",
  )
  let d_p2 = @field.SecretScalarP256::from_be_bytes(d_p2_bytes).unwrap()
  let d_p2_fn = d_p2.to_nonzero_for_signing().to_fn()
  let q_p2 = @curve.scalar_mul_base_ct_p256(d_p2).to_affine().unwrap()

  let k_reused_p2 = @agentic_crypto_ecdsa.derive_k_p256(d_p2, dig1).unwrap()
  let r_pt_p2 = @curve.scalar_mul_base_ct_p256(k_reused_p2).to_affine().unwrap()
  let r_p2 = @field.fp_to_fn_p256(r_pt_p2.x()).to_nonzero().unwrap()
  let z1_p2 = @field.bits2int_mod_n_p256(dig1)
  let z2_p2 = @field.bits2int_mod_n_p256(dig2)
  let kinv_p2 = k_reused_p2.to_nonzero_for_signing().inv().to_fn()
  let s1_p2 = kinv_p2.mul(z1_p2.add(r_p2.to_fn().mul(d_p2_fn)))
  let s2_p2 = kinv_p2.mul(z2_p2.add(r_p2.to_fn().mul(d_p2_fn)))
  assert_eq(
    @agentic_crypto_ecdsa.verify_core_p256(q_p2, dig1, r_p2.to_fn(), s1_p2, false),
    @agentic_crypto_ecdsa.EcdsaVerifyOutcome::Valid,
  )
  assert_eq(
    @agentic_crypto_ecdsa.verify_core_p256(q_p2, dig2, r_p2.to_fn(), s2_p2, false),
    @agentic_crypto_ecdsa.EcdsaVerifyOutcome::Valid,
  )
  let num_p2 = s2_p2.mul(z1_p2).sub(s1_p2.mul(z2_p2))
  let den_p2 = r_p2.to_fn().mul(s1_p2.sub(s2_p2)).to_nonzero().unwrap()
  let d_recovered_p2 = num_p2.mul(den_p2.inv().to_fn())
  assert_eq(d_recovered_p2, d_p2_fn)
  assert_eq(d_recovered_p2.to_be_bytes(), d_p2_bytes)

  let k1_rfc_p2 = @agentic_crypto_ecdsa.derive_k_p256(d_p2, dig1).unwrap()
  let k2_rfc_p2 = @agentic_crypto_ecdsa.derive_k_p256(d_p2, dig2).unwrap()
  assert_true(
    k1_rfc_p2.to_nonzero_for_signing().to_be_bytes() !=
    k2_rfc_p2.to_nonzero_for_signing().to_be_bytes(),
  )
  let r1_rfc_p2 = @curve.scalar_mul_base_ct_p256(k1_rfc_p2).to_affine().unwrap().x()
  let r2_rfc_p2 = @curve.scalar_mul_base_ct_p256(k2_rfc_p2).to_affine().unwrap().x()
  assert_true(@field.fp_to_fn_p256(r1_rfc_p2) != @field.fp_to_fn_p256(r2_rfc_p2))
}
