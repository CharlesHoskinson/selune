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
}
