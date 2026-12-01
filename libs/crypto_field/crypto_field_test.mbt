///|
/// Blackbox public-API contract tests verifying nominal type isolation,
/// `SecretScalar` encapsulation, and cross-package consumption (`ECDSA-002`).

///|
test "public API smoke: secp256k1, P-256, Fp79/Fn67, and opaque SecretScalar" {
  // secp256k1 Fp & Fn
  let a = @agentic_crypto_field.FpSecp256k1::from_u64(13UL)
  let a_inv = a.inv_ct()
  assert_eq(a.mul(a_inv), @agentic_crypto_field.FpSecp256k1::one())
  assert_eq(
    @agentic_crypto_field.FpSecp256k1::zero().inv_ct(),
    @agentic_crypto_field.FpSecp256k1::zero(),
  )

  let s_hi = @agentic_crypto_field.NonZeroScalarSecp256k1::from_u256_checked(
    @agentic_crypto_field.secp256k1_half_n().wrapping_add(@core.U256::one()),
  ).unwrap()
  assert_false(@agentic_crypto_field.is_low_s_secp256k1(s_hi))
  let (s_lo, flipped) = @agentic_crypto_field.normalize_low_s_secp256k1(s_hi)
  assert_true(flipped)
  assert_true(@agentic_crypto_field.is_low_s_secp256k1(s_lo))

  // SecretScalarSecp256k1 roundtrip through explicit signing gate
  let sk = @agentic_crypto_field.SecretScalarSecp256k1::from_be_bytes(
    s_lo.to_be_bytes(),
  ).unwrap()
  assert_eq(sk.to_nonzero_for_signing(), s_lo)
  assert_true(sk.ct_eq(sk).to_bool())

  // P-256 Fp & Fn (CIOS Montgomery hidden behind canonical boundary)
  let p_a = @agentic_crypto_field.FpP256::from_u64(17UL)
  assert_eq(p_a.mul(p_a.inv_ct()), @agentic_crypto_field.FpP256::one())
  assert_eq(p_a.to_u256(), @core.U256::from_u64(17UL))
  let p_s = @agentic_crypto_field.NonZeroScalarP256::from_u256_checked(
    @agentic_crypto_field.p256_half_n().wrapping_add(@core.U256::one()),
  ).unwrap()
  let (p_lo, p_flipped) = @agentic_crypto_field.normalize_low_s_p256(p_s)
  assert_true(p_flipped)
  assert_true(@agentic_crypto_field.is_low_s_p256(p_lo))
  let p_sk = @agentic_crypto_field.SecretScalarP256::from_nonzero(p_lo)
  assert_eq(p_sk.to_nonzero_for_signing(), p_lo)

  // Digest32 bits2int crossing
  let z = @crypto_types.Digest32::zero()
  assert_eq(
    @agentic_crypto_field.bits2int_mod_n_secp256k1(z),
    @agentic_crypto_field.FnSecp256k1::zero(),
  )
  assert_eq(
    @agentic_crypto_field.bits2int_mod_n_p256(z),
    @agentic_crypto_field.FnP256::zero(),
  )

  // Toy Fp79 / Fn67
  let x75 = @agentic_crypto_field.Fp79::from_int_checked(75).unwrap()
  assert_eq(@agentic_crypto_field.fp79_to_fn67(x75).to_int(), 8)
}
