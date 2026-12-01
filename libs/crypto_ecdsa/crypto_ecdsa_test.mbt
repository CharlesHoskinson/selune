///|
test "public_api_ecdsa_verify_and_custody_blackbox" {
  // Exercise all blackbox test imports cleanly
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
  assert_true(high_json.contains("\"reason\":\"HighSRejected\""))

  let bad_json = @agentic_crypto_ecdsa.verify_profile_hex_json(
    "Secp256k1Cip49",
    "00",
    dig_hex,
    r_hex + s_low_hex,
  )
  assert_true(bad_json.contains("\"outcome\":\"MalformedInputError\""))

  // Verify derive_k public entrypoints & basic field/curve/core/vocab/types roundtrip
  let priv_bytes = @core.U256::one().to_be_bytes()
  let d = @field.SecretScalarSecp256k1::from_be_bytes(priv_bytes).unwrap()
  let dig = @crypto_types.Digest32::from_bytes(@codec.hex_to_bytes(dig_hex)).unwrap()
  let k = @agentic_crypto_ecdsa.derive_k_secp256k1(d, dig).unwrap()
  let pt = @curve.scalar_mul_base_ct_secp256k1(k).to_affine().unwrap()
  assert_eq(@codec.bytes_to_hex(@field.fp_to_fn_secp256k1(pt.x()).to_be_bytes()), r_hex)

  let seed = @codec.hex_to_bytes(
    "1112131415161718191a1b1c1d1e1f202122232425262728292a2b2c2d2e2f30",
  )
  let signer = @agentic_crypto_ecdsa.EcdsaCustodySigner::new(
    @crypto_types.TargetArch::Native,
    seed,
  ).unwrap()
  let handle = signer.import_secp256k1_key("bb-k1", "phys-bb-1", 1L, d).unwrap()
  assert_eq(handle.curve(), @vocab.EcdsaCurve::Secp256k1)
  assert_eq(handle.key_id(), "bb-k1")
  assert_eq(handle.key_epoch(), 1L)
}

///|
/// Blackbox regression test for `CR-02` / `CR-07` / `D1-F1` / `MED-01` / `D1-F3`:
/// - External callers have NO `PrehashedSignCap::issue` and NO `PrehashAuthority` constructor.
/// - Standard `import_*_key` keys (`allow_prehashed = false`) CANNOT be granted a `PrehashedSignCap`
///   (`ForbiddenCapability`) even when presenting a valid `PrehashAuthority`.
/// - Only an explicit `PrehashAuthority` + `EcdsaKeyImportPolicy::with_prehashed()` key can mint
///   a physically-bound `PrehashedSignCap`.
/// - Caps from stale epochs, revoked keys, wrong keys, or a different signer lineage fail closed.
/// - Compile-time target posture (`current_target_capability`) enforces signing on Native ONLY.
test "CR-02 & CR-07 blackbox: PrehashAuthority + per-key opt-in policy + stale/revoked/wrong-key/lineage cap enforcement" {
  let seed_a = @codec.hex_to_bytes(
    "2122232425262728292a2b2c2d2e2f303132333435363738393a3b3c3d3e3f40",
  )
  let seed_b = @codec.hex_to_bytes(
    "a1a2a3a4a5a6a7a8a9aaabacadaeafb0b1b2b3b4b5b6b7b8b9babbbcbdbebfc0",
  )
  let d1 = @field.SecretScalarSecp256k1::from_be_bytes(
    @core.U256::from_u64(5UL).to_be_bytes(),
  ).unwrap()
  let d2 = @field.SecretScalarSecp256k1::from_be_bytes(
    @core.U256::from_u64(7UL).to_be_bytes(),
  ).unwrap()
  let d_p2 = @field.SecretScalarP256::from_be_bytes(
    @core.U256::from_u64(11UL).to_be_bytes(),
  ).unwrap()

  // Blank authority_id rejected
  assert_true(
    @agentic_crypto_ecdsa.EcdsaCustodySigner::new_with_prehash_authority(
      @crypto_types.TargetArch::Native,
      seed_a,
      "   \t",
    )
      is Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
  )

  let (signer_a, auth_a) = @agentic_crypto_ecdsa.EcdsaCustodySigner::new_with_prehash_authority(
    @crypto_types.TargetArch::Native,
    seed_a,
    "custody-hsm-policy-a",
  ).unwrap()
  assert_eq(auth_a.authority_id(), "custody-hsm-policy-a")
  let (signer_b, auth_b) = @agentic_crypto_ecdsa.EcdsaCustodySigner::new_with_prehash_authority(
    @crypto_types.TargetArch::Native,
    seed_b,
    "custody-hsm-policy-b",
  ).unwrap()

  // 1. Standard import_secp256k1_key / import_p256_key (allow_prehashed=false) MUST fail closed with ForbiddenCapability!
  let h_std_k1 = signer_a.import_secp256k1_key("std-k1", "phys-std-k1", 1L, d1).unwrap()
  let h_std_p2 = signer_a.import_p256_key("std-p2", "phys-std-p2", 1L, d_p2).unwrap()
  assert_true(
    signer_a.authorize_prehashed_cap(auth_a, h_std_k1, "should-fail-std-k1")
      is Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
  )
  assert_true(
    signer_a.authorize_prehashed_cap(auth_a, h_std_p2, "should-fail-std-p2")
      is Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
  )

  // 2. Explicit opt-in key + matching PrehashAuthority succeeds; cross-signer PrehashAuthority fails!
  let h_opt_k1 = signer_a.import_secp256k1_key_with_policy(
    "opt-k1",
    "phys-opt-k1",
    1L,
    d1,
    @agentic_crypto_ecdsa.EcdsaKeyImportPolicy::with_prehashed(),
  ).unwrap()
  let h_opt_k1_other = signer_a.import_secp256k1_key_with_policy(
    "opt-k1-other",
    "phys-opt-k1-other",
    1L,
    d2,
    @agentic_crypto_ecdsa.EcdsaKeyImportPolicy::with_prehashed(),
  ).unwrap()
  let h_opt_b = signer_b.import_secp256k1_key_with_policy(
    "opt-k1",
    "phys-opt-k1",
    1L,
    d1,
    @agentic_crypto_ecdsa.EcdsaKeyImportPolicy::with_prehashed(),
  ).unwrap()

  // Wrong signer's PrehashAuthority cannot authorize on signer_a
  assert_true(
    signer_a.authorize_prehashed_cap(auth_b, h_opt_k1, "cross-lineage")
      is Err(@crypto_types.ProtocolErrorCode::UnauthorizedOperation),
  )
  // Blank reason rejected
  assert_true(
    signer_a.authorize_prehashed_cap(auth_a, h_opt_k1, " \n ")
      is Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
  )

  let cap_a = signer_a.authorize_prehashed_cap(auth_a, h_opt_k1, "cip49-utxo").unwrap()
  let cap_b = signer_b.authorize_prehashed_cap(auth_b, h_opt_b, "cip49-utxo").unwrap()
  let dig1 = @codec.sha256_digest(b"cr07-blackbox-msg-1")
  let dig2 = @codec.sha256_digest(b"cr07-blackbox-msg-2")

  // Wrong-key cap rejected (`UnauthorizedOperation`)
  assert_eq(
    signer_a.sign_prehashed(h_opt_k1_other, "Secp256k1Cip49", dig1, cap_a),
    Err(@crypto_types.ProtocolErrorCode::UnauthorizedOperation),
  )
  // Cross-signer lineage cap rejected (`UnauthorizedOperation`) even with identical key_id/physical_key_id/epoch!
  assert_eq(
    signer_a.sign_prehashed(h_opt_k1, "Secp256k1Cip49", dig1, cap_b),
    Err(@crypto_types.ProtocolErrorCode::UnauthorizedOperation),
  )

  // Valid cap obeys compile-time target posture (Native -> Ok, managed targets -> ForbiddenCapability)
  if @agentic_crypto_ecdsa.current_target_capability().sign_supported {
    let sig_out = signer_a.sign_prehashed(h_opt_k1, "Secp256k1Cip49", dig1, cap_a).unwrap()
    assert_eq(sig_out.retry_idx, 0)
  } else {
    assert_eq(
      signer_a.sign_prehashed(h_opt_k1, "Secp256k1Cip49", dig1, cap_a),
      Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
    )
  }

  // 3. Rotate key to epoch 2 (standard policy): old epoch-1 cap + old handle rejected (`StaleKeyHandle`),
  //    old epoch-1 cap + new handle rejected (`UnauthorizedOperation`), new handle cannot re-mint cap (`ForbiddenCapability`)!
  let h_opt_k1_e2 = signer_a.import_secp256k1_key("opt-k1", "phys-opt-k1", 2L, d2).unwrap()
  assert_eq(
    signer_a.sign_prehashed(h_opt_k1, "Secp256k1Cip49", dig2, cap_a),
    Err(@crypto_types.ProtocolErrorCode::StaleKeyHandle),
  )
  assert_eq(
    signer_a.sign_prehashed(h_opt_k1_e2, "Secp256k1Cip49", dig2, cap_a),
    Err(@crypto_types.ProtocolErrorCode::UnauthorizedOperation),
  )
  assert_true(
    signer_a.authorize_prehashed_cap(auth_a, h_opt_k1_e2, "after-downgrade-to-standard")
      is Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
  )
  // stored_public_key rejects stale handle (`D1-F9`)
  assert_eq(
    signer_a.stored_public_key(h_opt_k1),
    Err(@crypto_types.ProtocolErrorCode::StaleKeyHandle),
  )

  // 4. Revoke key: pre-existing cap, authorize_prehashed_cap, and stored_public_key ALL fail closed with RevokedKey!
  let cap_other = signer_a.authorize_prehashed_cap(auth_a, h_opt_k1_other, "before-revoke").unwrap()
  assert_eq(signer_a.revoke_key(h_opt_k1_other), Ok(()))
  assert_eq(
    signer_a.sign_prehashed(h_opt_k1_other, "Secp256k1Cip49", dig2, cap_other),
    Err(@crypto_types.ProtocolErrorCode::RevokedKey),
  )
  assert_true(
    signer_a.authorize_prehashed_cap(auth_a, h_opt_k1_other, "after-revoke")
      is Err(@crypto_types.ProtocolErrorCode::RevokedKey),
  )
  assert_eq(
    signer_a.stored_public_key(h_opt_k1_other),
    Err(@crypto_types.ProtocolErrorCode::RevokedKey),
  )
}
