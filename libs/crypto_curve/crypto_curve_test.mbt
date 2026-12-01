///|
/// Blackbox public-API contract tests for `hoskinson/agentic_crypto_curve`.

///|
test "public API smoke: secp256k1 & P-256 SEC 1, CT scalar mul, and verify_linear_comb" {
  // secp256k1
  let g1 = @agentic_crypto_curve.generator_secp256k1()
  let c1 = g1.to_sec1_compressed()
  assert_eq(c1.length(), 33)
  assert_eq(@agentic_crypto_curve.AffinePointSecp256k1::from_sec1_bytes(c1), Ok(g1))
  let sk1 = @field.SecretScalarSecp256k1::from_be_bytes(
    @core.U256::one().to_be_bytes(),
  ).unwrap()
  assert_eq(
    @agentic_crypto_curve.ProjectivePointSecp256k1::scalar_mul_base_ct(sk1).to_affine(),
    Some(g1),
  )
  assert_eq(
    @agentic_crypto_curve.verify_linear_comb_secp256k1(
      @field.FnSecp256k1::one(),
      @field.FnSecp256k1::one(),
      g1.neg(),
    ).to_affine(),
    None,
  )

  // P-256
  let g2 = @agentic_crypto_curve.generator_p256()
  let c2 = g2.to_sec1_uncompressed()
  assert_eq(c2.length(), 65)
  assert_eq(@agentic_crypto_curve.AffinePointP256::from_sec1_bytes(c2), Ok(g2))
  let sk2 = @field.SecretScalarP256::from_be_bytes(
    @core.U256::one().to_be_bytes(),
  ).unwrap()
  assert_eq(
    @agentic_crypto_curve.ProjectivePointP256::scalar_mul_base_ct(sk2).to_affine(),
    Some(g2),
  )
  assert_eq(
    @agentic_crypto_curve.verify_linear_comb_p256(
      @field.FnP256::one(),
      @field.FnP256::one(),
      g2.neg(),
    ).to_affine(),
    None,
  )
  assert_eq(
    @agentic_crypto_curve.AffinePointP256::from_sec1_bytes(b"\x00"),
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
  )

  // End-to-end CT sign + LowSScalar* quotient + verify with zero raw scalar escape
  let d1 = @field.SecretScalarSecp256k1::from_be_bytes(
    @core.U256::from_u64(37UL).to_be_bytes(),
  ).unwrap()
  let k1 = @field.SecretScalarSecp256k1::from_be_bytes(
    @core.U256::from_u64(53UL).to_be_bytes(),
  ).unwrap()
  let q1 = @agentic_crypto_curve.scalar_mul_base_ct_secp256k1(d1)
    .to_affine()
    .unwrap()
  let r1_pt = @agentic_crypto_curve.scalar_mul_base_ct_secp256k1(k1)
    .to_affine()
    .unwrap()
  let r1 = @field.fp_to_fn_secp256k1(r1_pt.x()).to_nonzero().unwrap()
  let z1 = @field.FnSecp256k1::from_u64(12345UL)
  let s1_raw = @field.SecretScalarSecp256k1::ct_sign_s(k1, r1, d1, z1).unwrap()
  let (s1_low, _) = @field.normalize_low_s_typed_secp256k1(s1_raw)
  let w1 = s1_low.as_nonzero().inv_public().to_fn()
  assert_eq(
    @agentic_crypto_curve.verify_x_matches_r_secp256k1(
      z1.mul(w1),
      r1.to_fn().mul(w1),
      q1,
      r1,
    ),
    @agentic_crypto_curve.VerifyXOutcome::Matches,
  )

  let d2 = @field.SecretScalarP256::from_be_bytes(
    @core.U256::from_u64(41UL).to_be_bytes(),
  ).unwrap()
  let k2 = @field.SecretScalarP256::from_be_bytes(
    @core.U256::from_u64(59UL).to_be_bytes(),
  ).unwrap()
  let q2 = @agentic_crypto_curve.scalar_mul_base_ct_p256(d2)
    .to_affine()
    .unwrap()
  let r2_pt = @agentic_crypto_curve.scalar_mul_base_ct_p256(k2)
    .to_affine()
    .unwrap()
  let r2 = @field.fp_to_fn_p256(r2_pt.x()).to_nonzero().unwrap()
  let z2 = @field.FnP256::from_u64(67890UL)
  let s2_raw = @field.SecretScalarP256::ct_sign_s(k2, r2, d2, z2).unwrap()
  let (s2_low, _) = @field.normalize_low_s_typed_p256(s2_raw)
  let w2 = s2_low.as_nonzero().inv_public().to_fn()
  assert_eq(
    @agentic_crypto_curve.verify_x_matches_r_p256(
      z2.mul(w2),
      r2.to_fn().mul(w2),
      q2,
      r2,
    ),
    @agentic_crypto_curve.VerifyXOutcome::Matches,
  )
}
