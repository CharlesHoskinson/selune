///|
/// Native-only blackbox acceptance & adversarial tests (`F-01`, `F-02`, `SOL-02`,
/// `SOL-03`, `CR-02`, `CR-07`) exercising ONLY the public API surface of
/// `hoskinson/agentic_crypto_ecdsa` and `hoskinson/agentic_crypto_custody`.

///|
#borrow(path)
extern "c" fn ffi_bb_cleanup_dir(path : Bytes, path_len : Int) -> Int = "custody_fs_cleanup_test_dir"

///|
fn bb_ascii_bytes(s : String) -> Bytes {
  let out : FixedArray[Byte] = FixedArray::make(s.length(), b'\x00')
  for i = 0; i < s.length(); i = i + 1 {
    out[i] = (s.code_unit_at(i).to_int() & 0xFF).to_byte()
  }
  Bytes::from_array(out)
}

///|
fn bb_cleanup_dir(dir : String) -> Unit {
  let b = bb_ascii_bytes(dir)
  let _ = ffi_bb_cleanup_dir(b, b.length())
}

///|
/// F-01 & F-02 blackbox gate:
/// - `GuardedSecretVault::open_native_strict()` is the sole public vault constructor
///   (all fields are `priv`) and reports strict 0x1E policy flags on native.
/// - ALL FOUR public sink-accepting constructors (`with_journal_sink`,
///   `with_journal_sink_and_prehash_authority`, `recover_from_sink`,
///   `recover_from_sink_with_prehash_authority`) reject `MemoryJournalSink::new()`
///   with `Err(ForbiddenCapability)` and release ZERO signatures.
/// - Volatile `EcdsaCustodySigner::new` / `new_with_prehash_authority` (`sink: None`)
///   fails closed on `sign_transcript` and `sign_prehashed` even with a real strict vault.
test "F-01 & F-02 blackbox: MemoryJournalSink rejected on all 4 constructors, sealed open_native_strict enforced, and volatile sink=None fails closed" {
  let seed = @codec.hex_to_bytes(
    "3132333435363738393a3b3c3d3e3f404142434445464748494a4b4c4d4e4f50",
  )
  let d_k1 = @core.U256::from_u64(5UL).to_be_bytes()
  let d_p2 = @core.U256::from_u64(11UL).to_be_bytes()

  // F-02: open real sealed native strict vault
  let vault = @agentic_crypto_ecdsa.GuardedSecretVault::open_native_strict().unwrap()
  assert_true(vault.has_strict_policy())

  // F-01: MemoryJournalSink MUST be rejected with ForbiddenCapability on ALL 4 public constructors
  let mem_sink_fresh = @custody.MemoryJournalSink::new()
  assert_false(mem_sink_fresh.is_persistent_storage())
  assert_true(
    @agentic_crypto_ecdsa.EcdsaCustodySigner::with_journal_sink(
      @crypto_types.TargetArch::Native,
      seed,
      mem_sink_fresh,
      vault~,
    )
      is Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
  )
  assert_true(
    @agentic_crypto_ecdsa.EcdsaCustodySigner::with_journal_sink_and_prehash_authority(
      @crypto_types.TargetArch::Native,
      seed,
      mem_sink_fresh,
      "bb-mem-auth",
      vault~,
    )
      is Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
  )

  // Even a pre-populated MemoryJournalSink with a valid flushed CustodyJournal snapshot MUST be rejected on recover_from_sink*
  let mem_sink_populated = @custody.MemoryJournalSink::new()
  let populated_journal = try! @custody.CustodyJournal::new_with_seed(seed)
  try! populated_journal.flush_to_sink(mem_sink_populated)
  assert_true(mem_sink_populated.latest_snapshot() is Some(_))
  assert_true(
    @agentic_crypto_ecdsa.EcdsaCustodySigner::recover_from_sink(
      @crypto_types.TargetArch::Native,
      seed,
      mem_sink_populated,
      vault~,
    )
      is Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
  )
  assert_true(
    @agentic_crypto_ecdsa.EcdsaCustodySigner::recover_from_sink_with_prehash_authority(
      @crypto_types.TargetArch::Native,
      seed,
      mem_sink_populated,
      "bb-mem-rec-auth",
      vault~,
    )
      is Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
  )

  // Real POSIX FileJournalSink IS accepted by with_journal_sink & recover_from_sink
  let dir_sink = "/tmp/selune-v030-custody-ecdsa-bb-fsink"
  bb_cleanup_dir(dir_sink)
  let fsink1 = try! @custody.FileJournalSink::open(dir_sink)
  assert_true(fsink1.is_persistent_storage())
  let s_fs1 = @agentic_crypto_ecdsa.EcdsaCustodySigner::with_journal_sink(
    @crypto_types.TargetArch::Native,
    seed,
    fsink1,
    vault~,
  ).unwrap()
  let h_fs1 = s_fs1.import_secp256k1_key("fs-k1", "phys-fs-k1", 1L, d_k1).unwrap()
  assert_eq(h_fs1.curve(), @vocab.EcdsaCurve::Secp256k1)
  let tr_fs = @codec.Transcript::new({
    protocol_id: "selune.ecdsa.v1",
    version: 1,
    suite: @crypto_types.CryptoSuite::Sha256,
    role: "custody-signer",
    message_type: "selune.ecdsa.f01-fsink-test",
  })
  tr_fs.append_bytes("payload", b"real-file-sink-sign")
  let sig_fs = s_fs1.sign_transcript(h_fs1, "Secp256k1Cip49", tr_fs).unwrap()
  assert_eq(sig_fs.retry_idx, 0)
  assert_eq(s_fs1.close(), Ok(()))
  fsink1.close()

  let fsink2 = try! @custody.FileJournalSink::open(dir_sink)
  let s_fs2 = @agentic_crypto_ecdsa.EcdsaCustodySigner::recover_from_sink(
    @crypto_types.TargetArch::Native,
    seed,
    fsink2,
    vault~,
  ).unwrap()
  assert_eq(s_fs2.journal_entry_count(), 1)
  assert_eq(s_fs2.close(), Ok(()))
  fsink2.close()
  bb_cleanup_dir(dir_sink)

  // SOL-02: volatile (sink: None) signer with valid sealed strict vault MUST fail closed on every sign
  let (vol_signer, vol_auth) = @agentic_crypto_ecdsa.EcdsaCustodySigner::new_with_prehash_authority(
    @crypto_types.TargetArch::Native,
    seed,
    "vol-neg-control",
    vault=Some(vault),
  ).unwrap()
  let h_vol_k1 = vol_signer.import_secp256k1_key_with_policy(
    "vol-k1",
    "phys-vol-k1",
    1L,
    d_k1,
    @agentic_crypto_ecdsa.EcdsaKeyImportPolicy::with_prehashed(),
  ).unwrap()
  let h_vol_p2 = vol_signer.import_p256_key_with_policy(
    "vol-p2",
    "phys-vol-p2",
    1L,
    d_p2,
    @agentic_crypto_ecdsa.EcdsaKeyImportPolicy::with_prehashed(),
  ).unwrap()
  let cap_vol_k1 = vol_signer.authorize_prehashed_cap(vol_auth, h_vol_k1, "vol-k1").unwrap()
  let cap_vol_p2 = vol_signer.authorize_prehashed_cap(vol_auth, h_vol_p2, "vol-p2").unwrap()

  let tr = @codec.Transcript::new({
    protocol_id: "selune.ecdsa.v1",
    version: 1,
    suite: @crypto_types.CryptoSuite::Sha256,
    role: "custody-signer",
    message_type: "selune.ecdsa.sol02-vol-test",
  })
  tr.append_bytes("payload", b"must-not-sign-without-durable-sink")
  let dig = @codec.sha256_digest(b"sol02-volatile-prehash")

  assert_eq(
    vol_signer.sign_transcript(h_vol_k1, "Secp256k1Cip49", tr),
    Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
  )
  assert_eq(
    vol_signer.sign_transcript(h_vol_p2, "P256FipsCustody", tr),
    Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
  )
  assert_eq(
    vol_signer.sign_prehashed(h_vol_k1, "Secp256k1Cip49", dig, cap_vol_k1),
    Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
  )
  assert_eq(
    vol_signer.sign_prehashed(h_vol_p2, "P256FipsCustody", dig, cap_vol_p2),
    Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
  )
  assert_eq(vol_signer.close(), Ok(()))
}

///|
/// Native blackbox regression test for `CR-02` / `CR-07` / `D1-F1` / `MED-01` / `F-01` / `F-02`
/// backed exclusively by real POSIX `FileJournalSink` + sealed `GuardedSecretVault::open_native_strict()`.
test "CR-02 & CR-07 native blackbox: PrehashAuthority + per-key opt-in + stale/revoked/wrong-key/lineage cap enforcement on real FileJournalSink & sealed vault" {
  let seed_a = @codec.hex_to_bytes(
    "2122232425262728292a2b2c2d2e2f303132333435363738393a3b3c3d3e3f40",
  )
  let seed_b = @codec.hex_to_bytes(
    "a1a2a3a4a5a6a7a8a9aaabacadaeafb0b1b2b3b4b5b6b7b8b9babbbcbdbebfc0",
  )
  let d_std = @core.U256::from_u64(5UL).to_be_bytes()
  let d1 = @core.U256::from_u64(7UL).to_be_bytes()
  let d2 = @core.U256::from_u64(13UL).to_be_bytes()
  let d_rot = @core.U256::from_u64(17UL).to_be_bytes()
  let d_p2 = @core.U256::from_u64(11UL).to_be_bytes()

  let vault = @agentic_crypto_ecdsa.GuardedSecretVault::open_native_strict().unwrap()
  let dir_a = "/tmp/selune-v030-custody-ecdsa-bb-cr07-a"
  let dir_b = "/tmp/selune-v030-custody-ecdsa-bb-cr07-b"
  let dir_blank = "/tmp/selune-v030-custody-ecdsa-bb-cr07-blank"
  bb_cleanup_dir(dir_a)
  bb_cleanup_dir(dir_b)
  bb_cleanup_dir(dir_blank)

  // Blank authority_id rejected
  assert_true(
    @agentic_crypto_ecdsa.EcdsaCustodySigner::new_durable_with_prehash_authority(
      dir_blank,
      seed_a,
      "   \t",
      vault~,
    )
      is Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
  )

  let (signer_a, auth_a) = @agentic_crypto_ecdsa.EcdsaCustodySigner::new_durable_with_prehash_authority(
    dir_a,
    seed_a,
    "custody-hsm-policy-a",
    vault~,
  ).unwrap()
  assert_eq(auth_a.authority_id(), "custody-hsm-policy-a")
  let (signer_b, auth_b) = @agentic_crypto_ecdsa.EcdsaCustodySigner::new_durable_with_prehash_authority(
    dir_b,
    seed_b,
    "custody-hsm-policy-b",
    vault~,
  ).unwrap()

  // 1. Standard import_secp256k1_key / import_p256_key (allow_prehashed=false) MUST fail closed
  let h_std_k1 = signer_a.import_secp256k1_key("std-k1", "phys-std-k1", 1L, d_std).unwrap()
  let h_std_p2 = signer_a.import_p256_key("std-p2", "phys-std-p2", 1L, d_p2).unwrap()
  assert_true(
    signer_a.authorize_prehashed_cap(auth_a, h_std_k1, "should-fail-std-k1")
      is Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
  )
  assert_true(
    signer_a.authorize_prehashed_cap(auth_a, h_std_p2, "should-fail-std-p2")
      is Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
  )
  // Finding #2: re-importing the same standard key material under a new label with with_prehashed() MUST fail closed
  assert_eq(
    signer_a.import_secp256k1_key_with_policy(
      "std-k1-bypass",
      "phys-std-k1-bypass",
      1L,
      d_std,
      @agentic_crypto_ecdsa.EcdsaKeyImportPolicy::with_prehashed(),
    ),
    Err(@crypto_types.ProtocolErrorCode::ConflictDetected),
  )

  // 2. Explicit opt-in key + matching PrehashAuthority succeeds; cross-signer PrehashAuthority fails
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

  assert_true(
    signer_a.authorize_prehashed_cap(auth_b, h_opt_k1, "cross-lineage")
      is Err(@crypto_types.ProtocolErrorCode::UnauthorizedOperation),
  )
  assert_true(
    signer_a.authorize_prehashed_cap(auth_a, h_opt_k1, " \n ")
      is Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
  )

  let cap_a = signer_a.authorize_prehashed_cap(auth_a, h_opt_k1, "cip49-utxo").unwrap()
  let cap_b = signer_b.authorize_prehashed_cap(auth_b, h_opt_b, "cip49-utxo").unwrap()
  let dig1 = @codec.sha256_digest(b"cr07-blackbox-msg-1")
  let dig2 = @codec.sha256_digest(b"cr07-blackbox-msg-2")

  assert_eq(
    signer_a.sign_prehashed(h_opt_k1_other, "Secp256k1Cip49", dig1, cap_a),
    Err(@crypto_types.ProtocolErrorCode::UnauthorizedOperation),
  )
  assert_eq(
    signer_a.sign_prehashed(h_opt_k1, "Secp256k1Cip49", dig1, cap_b),
    Err(@crypto_types.ProtocolErrorCode::UnauthorizedOperation),
  )

  // Valid cap exercises real sealed native guarded vault & verifies cleanly; D9 single-use rejects replay
  let cap_a_pre_rot = signer_a.authorize_prehashed_cap(auth_a, h_opt_k1, "cip49-pre-rot").unwrap()
  let sig_out = signer_a.sign_prehashed(h_opt_k1, "Secp256k1Cip49", dig1, cap_a).unwrap()
  assert_eq(sig_out.retry_idx, 0)
  assert_eq(
    signer_a.sign_prehashed(h_opt_k1, "Secp256k1Cip49", dig2, cap_a),
    Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
  )

  // 3. Rotate key to epoch 2 (standard policy): old epoch-1 handle freed & rejected
  let h_opt_k1_e2 = signer_a.import_secp256k1_key("opt-k1", "phys-opt-k1", 2L, d_rot).unwrap()
  assert_eq(
    signer_a.sign_prehashed(h_opt_k1, "Secp256k1Cip49", dig2, cap_a_pre_rot),
    Err(@crypto_types.ProtocolErrorCode::StaleKeyHandle),
  )
  assert_eq(
    signer_a.sign_prehashed(h_opt_k1_e2, "Secp256k1Cip49", dig2, cap_a_pre_rot),
    Err(@crypto_types.ProtocolErrorCode::UnauthorizedOperation),
  )
  assert_true(
    signer_a.authorize_prehashed_cap(auth_a, h_opt_k1_e2, "after-downgrade-to-standard")
      is Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
  )
  assert_eq(
    signer_a.stored_public_key(h_opt_k1),
    Err(@crypto_types.ProtocolErrorCode::StaleKeyHandle),
  )

  // 4. Revoke key: frees guarded vault slot & blocks sign/authorize/stored_public_key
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

  assert_eq(signer_a.close(), Ok(()))
  assert_eq(signer_b.close(), Ok(()))
  bb_cleanup_dir(dir_a)
  bb_cleanup_dir(dir_b)
  bb_cleanup_dir(dir_blank)
}

///|
test "Bone 5 Part C (D10, native): real EcdsaCustodySigner reservation reuse returns NonceAlreadyReserved across curves and profiles" {
  let d_k1_bytes = @codec.hex_to_bytes(
    "4b39c58e2f0a17d4c6b8910e5f23a46798c1d2e3f405162738495a6b7c8d9e0f",
  )
  let d_p2_bytes = @codec.hex_to_bytes(
    "c9afa9d845ba75166b5c215767b1d6934e50c3db36e89b127b8a622b120f6721",
  )
  let seed = @codec.hex_to_bytes(
    "6162636465666768696a6b6c6d6e6f707172737475767778797a7b7c7d7e7f80",
  )
  let dir = "/tmp/selune-v030-custody-ecdsa-bb-bone5-d10"
  bb_cleanup_dir(dir)

  let vault = @agentic_crypto_ecdsa.GuardedSecretVault::open_native_strict().unwrap()
  let signer = @agentic_crypto_ecdsa.EcdsaCustodySigner::new_durable(
    dir,
    seed,
    vault~,
  ).unwrap()
  let h_k1 = signer.import_secp256k1_key(
    "bone5-d10-k1",
    "phys-bone5-d10-k1",
    1L,
    d_k1_bytes,
  ).unwrap()
  let h_p2 = signer.import_p256_key(
    "bone5-d10-p2",
    "phys-bone5-d10-p2",
    1L,
    d_p2_bytes,
  ).unwrap()

  let hdr : @crypto_types.TranscriptHeader = {
    protocol_id: "selune.bone5.d10",
    version: 1,
    suite: @crypto_types.CryptoSuite::Sha256,
    role: "signer",
    message_type: "nonce-reuse-negative",
  }
  let tr_k1 = @codec.Transcript::new(hdr)
  tr_k1.append_bytes("msg", b"bone5-d10-secp256k1-payload")
  let out_k1 = signer.sign_transcript(h_k1, "Secp256k1Cip49", tr_k1).unwrap()
  assert_eq(out_k1.p1363_bytes.length(), 64)
  // Exact same reservation key MUST fail closed with NonceAlreadyReserved
  assert_eq(
    signer.sign_transcript(h_k1, "Secp256k1Cip49", tr_k1),
    Err(@crypto_types.ProtocolErrorCode::NonceAlreadyReserved),
  )
  // Cross-profile reuse of the same key+digest reservation MUST also fail with NonceAlreadyReserved
  assert_eq(
    signer.sign_transcript(h_k1, "Secp256k1BitcoinDer", tr_k1),
    Err(@crypto_types.ProtocolErrorCode::NonceAlreadyReserved),
  )

  let tr_p2 = @codec.Transcript::new(hdr)
  tr_p2.append_bytes("msg", b"bone5-d10-p256-payload")
  let out_p2 = signer.sign_transcript(h_p2, "P256Der", tr_p2).unwrap()
  assert_eq(out_p2.p1363_bytes.length(), 64)
  assert_eq(
    signer.sign_transcript(h_p2, "P256Der", tr_p2),
    Err(@crypto_types.ProtocolErrorCode::NonceAlreadyReserved),
  )
  assert_eq(
    signer.sign_transcript(h_p2, "P256FipsCustody", tr_p2),
    Err(@crypto_types.ProtocolErrorCode::NonceAlreadyReserved),
  )

  assert_eq(signer.close(), Ok(()))
  bb_cleanup_dir(dir)
}
