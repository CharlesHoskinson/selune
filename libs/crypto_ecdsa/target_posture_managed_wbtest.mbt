///|
/// Compile-time target posture must-fail tests for managed targets (`wasm`, `wasm-gc`, `js`)
/// covering `D1-F3`, `CAG-21/25`, `F-01`, and `F-02`.
test "D1-F3, F-01 & F-02: managed targets refuse open_native_strict, reject MemoryJournalSink, and refuse signing even if caller passes TargetArch::Native" {
  assert_false(compile_time_signing_allowed())
  assert_false(current_target_capability().sign_supported)
  assert_true(current_target_capability().verify_supported)

  // F-02: managed targets unconditionally refuse GuardedSecretVault::open_native_strict()
  assert_true(
    GuardedSecretVault::open_native_strict()
      is Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
  )

  let seed = journal_seed_32()
  let d_k1 = must_hex(
    "4b39c58e2f0a17d4c6b8910e5f23a46798c1d2e3f405162738495a6b7c8d9e0f",
  )
  let d_p256 = must_hex(
    "c9afa9d845ba75166b5c215767b1d6934e50c3db36e89b127b8a622b120f6721",
  )

  // F-01: even with an internal whitebox MockGuardedVault, MemoryJournalSink MUST fail closed
  // with Err(ForbiddenCapability) on ALL 4 public sink-accepting constructors!
  let mv = MockGuardedVault::new()
  let sink = @custody.MemoryJournalSink::new()
  assert_false(sink.is_persistent_storage())
  assert_true(
    EcdsaCustodySigner::with_journal_sink(
      @crypto_types.TargetArch::Native,
      seed,
      sink,
      vault=mv.as_vault(),
    )
      is Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
  )
  assert_true(
    EcdsaCustodySigner::with_journal_sink_and_prehash_authority(
      @crypto_types.TargetArch::Native,
      seed,
      sink,
      "managed-test-authority",
      vault=mv.as_vault(),
    )
      is Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
  )
  assert_true(
    EcdsaCustodySigner::recover_from_sink(
      @crypto_types.TargetArch::Native,
      seed,
      sink,
      vault=mv.as_vault(),
    )
      is Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
  )
  assert_true(
    EcdsaCustodySigner::recover_from_sink_with_prehash_authority(
      @crypto_types.TargetArch::Native,
      seed,
      sink,
      "managed-test-authority",
      vault=mv.as_vault(),
    )
      is Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
  )

  // Even on volatile signer with TargetArch::Native lie + whitebox mock vault on wasm/wasm-gc/js,
  // signing MUST fail closed at compile time!
  let (signer, auth) = EcdsaCustodySigner::new_with_prehash_authority(
    @crypto_types.TargetArch::Native,
    seed,
    "managed-test-authority",
    vault=Some(mv.as_vault()),
  ).unwrap()
  let h_k1 = signer.import_secp256k1_key_with_policy(
    "k1-managed",
    "phys-k1-managed",
    1L,
    d_k1,
    EcdsaKeyImportPolicy::with_prehashed(),
  ).unwrap()
  let h_p2 = signer.import_p256_key_with_policy(
    "p2-managed",
    "phys-p2-managed",
    1L,
    d_p256,
    EcdsaKeyImportPolicy::with_prehashed(),
  ).unwrap()
  let cap_k1 = signer.authorize_prehashed_cap(auth, h_k1, "managed-prehash-check").unwrap()
  let cap_p2 = signer.authorize_prehashed_cap(auth, h_p2, "managed-prehash-check").unwrap()

  let tr = make_test_transcript("selune.ecdsa.managed-must-fail")
  let dig = must_digest("eab5bb243eebe84ea6a4a2bdbd43d1a2768512d7f139368708e9873af83ada33")

  assert_eq(
    signer.sign_transcript(h_k1, "Secp256k1Cip49", tr),
    Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
  )
  assert_eq(
    signer.sign_transcript(h_p2, "P256FipsCustody", tr),
    Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
  )
  assert_eq(
    signer.sign_prehashed(h_k1, "Secp256k1Cip49", dig, cap_k1),
    Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
  )
  assert_eq(
    signer.sign_prehashed(h_p2, "P256FipsCustody", dig, cap_p2),
    Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
  )
  // Durable native file journal constructors also fail closed on managed targets
  assert_true(
    EcdsaCustodySigner::new_durable(
      "/tmp/selune-managed-unused",
      seed,
      vault=mv.as_vault(),
    )
      is Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
  )
  assert_true(
    EcdsaCustodySigner::recover_from_journal(
      "/tmp/selune-managed-unused",
      seed,
      vault=mv.as_vault(),
    )
      is Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
  )
  // Zero journal reservations and zero RFC 6979 derivations occurred
  assert_eq(signer.journal_entry_count(), 0)
  assert_eq(mv.derive_k_count, 0)
  assert_eq(signer.close(), Ok(()))
  assert_eq(mv.slots.length(), 0)

  // PR #8 8.2/8-2: managed targets MUST also refuse BIP-340 Schnorr raw-key signing & seckey derivation
  let sk_bip340 = must_hex(
    "0000000000000000000000000000000000000000000000000000000000000003",
  )
  let zero_32 = Bytes::make(32, b'\x00')
  assert_eq(
    sign_schnorr_secp256k1_typed(sk_bip340, zero_32, zero_32),
    Err(UnsupportedTarget),
  )
  assert_eq(
    sign_schnorr_secp256k1_bip340_with_aux(sk_bip340, zero_32, zero_32),
    Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
  )
  assert_eq(
    bip340_xonly_pubkey_from_seckey(sk_bip340),
    Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
  )
}
