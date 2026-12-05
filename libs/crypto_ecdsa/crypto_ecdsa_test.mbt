///|
/// 4-target portable blackbox tests exercising ONLY the public API surface of
/// `hoskinson/agentic_crypto_ecdsa`.
///
/// Notice `GuardedSecretVault`, `ProfileVerifyResult`, `ProfileVerifyTyped`,
/// `Cip49TypedOutcome`, `EcdsaVerifyOutcome`, `MalformedInputDetail`,
/// `RawSignedSecp256k1`, `RawSignedP256`, `EcdsaSignedOutput`,
/// `NonceLeaseSecp256k1`, and `NonceLeaseP256` are sealed read-only types, so
/// blackbox callers CANNOT forge outcomes, signed outputs, vaults, or nonces.
test "public_api_ecdsa_verify_and_sealed_vault_posture_4targets" {
  let pub_hex = "0279be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798"
  let dig_hex = "af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf"
  let r_hex = "58db657bcd631038bea07b4941172f0167aca98f12b55e3176bd1c35435d6501"
  let s_low_hex = "3a78e73d8ff8ab554e13c10f6390d81a882f91945d6275493882676170b53a57"
  let s_high_hex = "c58718c2700754aab1ec3ef09c6f27e4327f4b5251e62af2874ff72b5f8106ea"

  let ok_json = @agentic_crypto_ecdsa.verify_profile_hex_json(
    "Secp256k1Cip49",
    pub_hex,
    dig_hex,
    r_hex + s_low_hex,
  )
  assert_eq(ok_json, "{\"outcome\":\"Valid\",\"code\":0,\"reason\":\"Valid\"}")

  let high_json = @agentic_crypto_ecdsa.verify_profile_hex_json(
    "Secp256k1Cip49",
    pub_hex,
    dig_hex,
    r_hex + s_high_hex,
  )
  assert_true(high_json.contains("\"outcome\":\"InvalidSignature\""))
  assert_true(high_json.contains("\"code\":4003"))
  assert_true(high_json.contains("\"reason\":\"HighSRejected\""))

  let bad_json = @agentic_crypto_ecdsa.verify_profile_hex_json(
    "Secp256k1Cip49",
    "00",
    dig_hex,
    r_hex + s_low_hex,
  )
  assert_true(bad_json.contains("\"outcome\":\"MalformedInputError\""))
  assert_true(bad_json.contains("\"code\":1001"))
  assert_true(bad_json.contains("\"reason\":\"MalformedPubkey33\""))

  // Legacy bare "Rfc6979RawTeaching" must fail closed with UnknownProfile (1001)
  let bare_teaching_json = @agentic_crypto_ecdsa.verify_profile_hex_json(
    "Rfc6979RawTeaching",
    pub_hex,
    dig_hex,
    r_hex + s_high_hex,
  )
  assert_eq(
    bare_teaching_json,
    "{\"outcome\":\"MalformedInputError\",\"code\":1001,\"reason\":\"UnknownProfile\"}",
  )

  // Typed profile verification: exhaustive pattern matching over sealed read-only pub enum
  let pub_bytes = @codec.hex_to_bytes(pub_hex)
  let dig_bytes = @codec.hex_to_bytes(dig_hex)
  let sig_low_bytes = @codec.hex_to_bytes(r_hex + s_low_hex)
  let sig_high_bytes = @codec.hex_to_bytes(r_hex + s_high_hex)

  let typed_ok = @agentic_crypto_ecdsa.verify_profile_typed(
    @agentic_crypto_ecdsa.EcdsaProfile::Cip49Secp256k1,
    pub_bytes,
    dig_bytes,
    sig_low_bytes,
  )
  match typed_ok {
    @agentic_crypto_ecdsa.ProfileVerifyTyped::Valid => ()
    @agentic_crypto_ecdsa.ProfileVerifyTyped::InvalidSignature(_)
    | @agentic_crypto_ecdsa.ProfileVerifyTyped::MalformedInputError(_) =>
      abort("expected Valid on typed Cip49Secp256k1")
  }

  let typed_high = @agentic_crypto_ecdsa.verify_profile_typed(
    @agentic_crypto_ecdsa.EcdsaProfile::Cip49Secp256k1,
    pub_bytes,
    dig_bytes,
    sig_high_bytes,
  )
  match typed_high {
    @agentic_crypto_ecdsa.ProfileVerifyTyped::InvalidSignature(
      @agentic_crypto_ecdsa.EcdsaRejectReason::HighSRejected,
    ) => ()
    @agentic_crypto_ecdsa.ProfileVerifyTyped::Valid
    | @agentic_crypto_ecdsa.ProfileVerifyTyped::InvalidSignature(_)
    | @agentic_crypto_ecdsa.ProfileVerifyTyped::MalformedInputError(_) =>
      abort("expected typed HighSRejected")
  }

  // Bone 5b: Single-use NonceLeaseSecp256k1 produces RFC 6979 r once and blocks reuse via alias
  let priv_bytes = @core.U256::one().to_be_bytes()
  let d = @field.SecretScalarSecp256k1::from_be_bytes(priv_bytes).unwrap()
  let dig = @crypto_types.Digest32::from_bytes(dig_bytes).unwrap()
  let lease = @agentic_crypto_ecdsa.derive_nonce_lease_secp256k1(d, dig).unwrap()
  let lease_alias = lease
  assert_false(lease.is_consumed())
  let r_derived = lease.consume_for_r().unwrap()
  assert_eq(@codec.bytes_to_hex(r_derived.to_be_bytes()), r_hex)
  assert_true(lease.is_consumed())
  assert_true(lease_alias.is_consumed())
  assert_eq(
    lease_alias.consume_for_r(),
    Err(@agentic_crypto_ecdsa.NonceLeaseError::NonceAlreadyConsumed),
  )

  // F-02: GuardedSecretVault::open_native_strict() obeys compile-time target posture
  let cap = @agentic_crypto_ecdsa.current_target_capability()
  assert_true(cap.verify_supported)
  if cap.sign_supported {
    let v = @agentic_crypto_ecdsa.GuardedSecretVault::open_native_strict().unwrap()
    assert_true(v.has_strict_policy())
  } else {
    assert_true(
      @agentic_crypto_ecdsa.GuardedSecretVault::open_native_strict()
        is Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
    )
  }

  // F-01: MemoryJournalSink reports non-persistent storage on all 4 targets
  let mem_sink = @custody.MemoryJournalSink::new()
  assert_false(mem_sink.is_persistent_storage())

  // SOL-03: missing vault (None) fails closed on key import across all 4 targets
  let seed = @codec.hex_to_bytes(
    "1112131415161718191a1b1c1d1e1f202122232425262728292a2b2c2d2e2f30",
  )
  let no_vault_signer = @agentic_crypto_ecdsa.EcdsaCustodySigner::new(
    @crypto_types.TargetArch::Native,
    seed,
  ).unwrap()
  assert_eq(
    no_vault_signer.import_secp256k1_key("nv-k1", "phys-nv-k1", 1L, priv_bytes),
    Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
  )
  let d_p2_bytes = @core.U256::from_u64(11UL).to_be_bytes()
  assert_eq(
    no_vault_signer.import_p256_key("nv-p2", "phys-nv-p2", 1L, d_p2_bytes),
    Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
  )
  assert_eq(@vocab.EcdsaCurve::Secp256k1, @vocab.EcdsaCurve::Secp256k1)
}
