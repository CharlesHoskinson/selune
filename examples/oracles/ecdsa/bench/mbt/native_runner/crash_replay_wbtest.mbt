///|
/// Whitebox-test-only `V032-H-031` (`JasminSf016`) custody crash-replay suite (`B-20`).
/// Keeps all `custody_fs_test_set_fail_*` fault-injection hooks compiled OUT of the
/// production `native_runner.exe` binary (`nm` `custody_fs_test_` == 0), while still
/// exercising all 7 durability/crash boundaries across `secp256k1` and `P-256` when
/// tested under `MOON_CC_WRAPPER=.../libs/crypto_custody/scripts/test_cc_wrapper.sh`.

///|
extern "c" fn bench_custody_test_set_fail_pre_rename_write(count : Int) -> Unit = "custody_fs_test_set_fail_pre_rename_write"

///|
extern "c" fn bench_custody_test_set_fail_anchor_write(count : Int) -> Unit = "custody_fs_test_set_fail_anchor_write"

///|
extern "c" fn bench_custody_test_set_fail_wal_short_write(count : Int) -> Unit = "custody_fs_test_set_fail_wal_short_write"

///|
extern "c" fn bench_custody_test_set_fail_wal_rollback_ftruncate(
  count : Int,
) -> Unit = "custody_fs_test_set_fail_wal_rollback_ftruncate"

///|
/// V032-H-031 (`JasminSf016`): deterministic implementation crash-replay suite covering
/// reserve -> sign -> stored-Q check -> terminal flush -> restart -> >31 compaction
/// across BOTH native curve configurations (`secp256k1` and `P-256`).
fn run_curve_crash_replay_json(curve_name : String, is_p256 : Bool) -> (Bool, String) {
  let profile = if is_p256 { "P256Der" } else { "Secp256k1BitcoinDer" }
  let secret = if is_p256 { @bench.p256_priv_bytes } else { @bench.k1_priv_bytes }
  let base_digest = if is_p256 { @bench.p256_digest } else { @bench.k1_digest }
  let digests = make_sign_digests(base_digest, 64)
  let seed = bench_seed32(if is_p256 { 82 } else { 81 })
  let key_id = "jasminsf016-" + curve_name
  let phys_id = "phys-jasminsf016-" + curve_name
  let ts = now_ns().to_string()
  let dir_base = "/tmp/selune-v030-custody-js016-" + curve_name + "-" + ts

  // Boundary 1: Reserve -> Sign -> Stored-Q self-verify -> Terminal flush -> Cold restart
  let dir1 = dir_base + "-b1"
  cleanup_bench_journal_dir(dir1)
  let (s1, a1) = @ecdsa_vault.new_durable_signer_with_prehash_authority(
    dir1, seed, "js016-auth",
  ).unwrap()
  let h1 = if is_p256 {
    s1.import_p256_key_with_policy(
      key_id,
      phys_id,
      1L,
      secret,
      @ecdsa.EcdsaKeyImportPolicy::with_prehashed(),
    ).unwrap()
  } else {
    s1.import_secp256k1_key_with_policy(
      key_id,
      phys_id,
      1L,
      secret,
      @ecdsa.EcdsaKeyImportPolicy::with_prehashed(),
    ).unwrap()
  }
  let stored_q1 = s1.stored_public_key(h1).unwrap()
  let stored_q1_hex = match stored_q1 {
    @ecdsa.EcdsaStoredPublicKey::Secp256k1(pt) =>
      @codec.bytes_to_hex(pt.to_sec1_compressed())
    @ecdsa.EcdsaStoredPublicKey::P256(pt) =>
      @codec.bytes_to_hex(pt.to_sec1_compressed())
  }
  let cap1 = s1.authorize_prehashed_cap(a1, h1, "js016").unwrap()
  let out1 = s1.sign_prehashed(h1, profile, digests[0], cap1).unwrap()
  let v1 = @ecdsa.verify_profile_hex_json(
    profile,
    stored_q1_hex,
    digests[0].to_hex(),
    @codec.bytes_to_hex(out1.der_bytes),
  )
  let b1_verify_ok = v1.contains("\"outcome\":\"Valid\"")
  s1.close().unwrap()
  let (s1_re, a1_re) = @ecdsa_vault.recover_durable_signer_with_prehash_authority(
    dir1, seed, "js016-auth",
  ).unwrap()
  let h1_re = if is_p256 {
    s1_re.reload_recovered_p256_key(
      key_id,
      phys_id,
      1L,
      secret,
      policy=@ecdsa.EcdsaKeyImportPolicy::with_prehashed(),
    ).unwrap()
  } else {
    s1_re.reload_recovered_secp256k1_key(
      key_id,
      phys_id,
      1L,
      secret,
      policy=@ecdsa.EcdsaKeyImportPolicy::with_prehashed(),
    ).unwrap()
  }
  // Confirm spent RFC 6979 digest[0] cannot reuse the same nonce after cold restart!
  let cap1_dup = s1_re.authorize_prehashed_cap(a1_re, h1_re, "js016").unwrap()
  let dup_res = s1_re.sign_prehashed(h1_re, profile, digests[0], cap1_dup)
  let b1_replay_blocked = match dup_res {
    Err(@crypto_types.ProtocolErrorCode::NonceAlreadyReserved) => true
    _ => false
  }
  let b1_ok = b1_verify_ok && b1_replay_blocked
  close_and_cleanup_signer(s1_re, dir1)

  // Boundary 2: Definite pre-commit failure on Phase 1 reserve -> no fence, retry succeeds
  let dir2 = dir_base + "-b2"
  cleanup_bench_journal_dir(dir2)
  let (s2, a2) = @ecdsa_vault.new_durable_signer_with_prehash_authority(
    dir2, seed, "js016-auth",
  ).unwrap()
  let h2 = if is_p256 {
    s2.import_p256_key_with_policy(
      key_id,
      phys_id,
      1L,
      secret,
      @ecdsa.EcdsaKeyImportPolicy::with_prehashed(),
    ).unwrap()
  } else {
    s2.import_secp256k1_key_with_policy(
      key_id,
      phys_id,
      1L,
      secret,
      @ecdsa.EcdsaKeyImportPolicy::with_prehashed(),
    ).unwrap()
  }
  let cap2a = s2.authorize_prehashed_cap(a2, h2, "js016").unwrap()
  bench_custody_test_set_fail_pre_rename_write(1)
  let b2_pre_fail = s2.sign_prehashed(h2, profile, digests[1], cap2a) is Err(_)
  bench_custody_test_set_fail_pre_rename_write(0)
  let b2_unfenced = !s2.is_fenced()
  // Clean retry on a fresh digest succeeds (signer remains unfenced after definite pre-commit error)
  let cap2b = s2.authorize_prehashed_cap(a2, h2, "js016").unwrap()
  let b2_retry_ok = s2.sign_prehashed(h2, profile, digests[2], cap2b) is Ok(_)
  let b2_ok = b2_pre_fail && b2_unfenced && b2_retry_ok
  close_and_cleanup_signer(s2, dir2)

  // Boundary 3: Ambiguous crash AFTER Phase 1 WAL fdatasync, BEFORE `.anchor` commit
  let dir3 = dir_base + "-b3"
  cleanup_bench_journal_dir(dir3)
  let (s3, a3) = @ecdsa_vault.new_durable_signer_with_prehash_authority(
    dir3, seed, "js016-auth",
  ).unwrap()
  let h3 = if is_p256 {
    s3.import_p256_key_with_policy(
      key_id,
      phys_id,
      1L,
      secret,
      @ecdsa.EcdsaKeyImportPolicy::with_prehashed(),
    ).unwrap()
  } else {
    s3.import_secp256k1_key_with_policy(
      key_id,
      phys_id,
      1L,
      secret,
      @ecdsa.EcdsaKeyImportPolicy::with_prehashed(),
    ).unwrap()
  }
  let cap3a = s3.authorize_prehashed_cap(a3, h3, "js016").unwrap()
  let cap3b = s3.authorize_prehashed_cap(a3, h3, "js016").unwrap()
  bench_custody_test_set_fail_anchor_write(1)
  let b3_res = s3.sign_prehashed(h3, profile, digests[3], cap3a)
  bench_custody_test_set_fail_anchor_write(0)
  let b3_fenced = match b3_res {
    Err(@crypto_types.ProtocolErrorCode::UnresolvedProviderOutcome) => s3.is_fenced()
    _ => false
  }
  // Both fresh capability minting and follow-up sign MUST stay blocked while fenced
  let b3_cap_blocked = match s3.authorize_prehashed_cap(a3, h3, "js016-post-fence") {
    Err(@crypto_types.ProtocolErrorCode::UnresolvedProviderOutcome) => true
    _ => false
  }
  let b3_sign_blocked = match s3.sign_prehashed(h3, profile, digests[4], cap3b) {
    Err(@crypto_types.ProtocolErrorCode::UnresolvedProviderOutcome) => true
    _ => false
  }
  let b3_follow_blocked = b3_sign_blocked && b3_cap_blocked
  s3.close().unwrap()
  // Cold restart heals `.anchor` forward and promotes durable Pending -> Unresolved
  let (s3_re, a3_re) = @ecdsa_vault.recover_durable_signer_with_prehash_authority(
    dir3, seed, "js016-auth",
  ).unwrap()
  let h3_re = if is_p256 {
    s3_re.reload_recovered_p256_key(
      key_id,
      phys_id,
      1L,
      secret,
      policy=@ecdsa.EcdsaKeyImportPolicy::with_prehashed(),
    ).unwrap()
  } else {
    s3_re.reload_recovered_secp256k1_key(
      key_id,
      phys_id,
      1L,
      secret,
      policy=@ecdsa.EcdsaKeyImportPolicy::with_prehashed(),
    ).unwrap()
  }
  let cap3_dup = s3_re.authorize_prehashed_cap(a3_re, h3_re, "js016").unwrap()
  let b3_promoted_fenced = match s3_re.sign_prehashed(h3_re, profile, digests[3], cap3_dup) {
    Err(@crypto_types.ProtocolErrorCode::NonceAlreadyReserved)
    | Err(@crypto_types.ProtocolErrorCode::UnresolvedProviderOutcome) => true
    _ => false
  }
  let b3_ok = b3_fenced && b3_follow_blocked && b3_promoted_fenced
  close_and_cleanup_signer(s3_re, dir3)

  // Boundary 4: Short-write WAL + ftruncate rollback failure (-2) -> fenced + fail-closed cold open
  let dir4 = dir_base + "-b4"
  cleanup_bench_journal_dir(dir4)
  let (s4, a4) = @ecdsa_vault.new_durable_signer_with_prehash_authority(
    dir4, seed, "js016-auth",
  ).unwrap()
  let h4 = if is_p256 {
    s4.import_p256_key_with_policy(
      key_id,
      phys_id,
      1L,
      secret,
      @ecdsa.EcdsaKeyImportPolicy::with_prehashed(),
    ).unwrap()
  } else {
    s4.import_secp256k1_key_with_policy(
      key_id,
      phys_id,
      1L,
      secret,
      @ecdsa.EcdsaKeyImportPolicy::with_prehashed(),
    ).unwrap()
  }
  // Seed one valid sign so wal.v3 exists
  let cap4_seed = s4.authorize_prehashed_cap(a4, h4, "js016").unwrap()
  let _ = s4.sign_prehashed(h4, profile, digests[5], cap4_seed).unwrap()
  let cap4_fail = s4.authorize_prehashed_cap(a4, h4, "js016").unwrap()
  bench_custody_test_set_fail_wal_short_write(1)
  bench_custody_test_set_fail_wal_rollback_ftruncate(1)
  let b4_res = s4.sign_prehashed(h4, profile, digests[6], cap4_fail)
  bench_custody_test_set_fail_wal_short_write(0)
  bench_custody_test_set_fail_wal_rollback_ftruncate(0)
  let b4_fenced = match b4_res {
    Err(@crypto_types.ProtocolErrorCode::UnresolvedProviderOutcome) => s4.is_fenced()
    _ => false
  }
  s4.close().unwrap()
  // Torn WAL left on disk MUST fail closed on cold reopen
  let b4_reopen_rejected = @ecdsa_vault.recover_durable_signer_with_prehash_authority(
    dir4, seed, "js016-auth",
  ) is Err(_)
  let b4_ok = b4_fenced && b4_reopen_rejected
  cleanup_bench_journal_dir(dir4)

  // Boundary 5: Phase 2 terminal flush crash (Phase 1 reserve + WAL fdatasync + `.anchor` #1
  // + real C11 guarded vault sign ALL succeed; Phase 2 WAL fdatasync succeeds while Phase 2
  // `.anchor` write #2 fails!). Signature MUST be withheld and sink/journal permanently fenced;
  // cold restart heals `.anchor` forward and keeps the spent nonce reserved (`B-19`/`B-20`).
  let dir5 = dir_base + "-b5"
  cleanup_bench_journal_dir(dir5)
  let b5_phase2_ok = try {
    let sink5 = @custody.FileJournalSink::open(dir5)
    let j5 = @custody.CustodyJournal::new_with_seed(seed)
    j5.flush_to_sink(sink5)
    let b5_req_id = "js016-b5-" + curve_name
    let b5_nonce : @crypto_types.NonceIdentity = {
      key_id,
      key_epoch: 1L,
      nonce_hex: @codec.bytes_to_hex(digests[7].to_bytes()),
    }
    let b5_req : @crypto_types.RequestIdentity = {
      request_id: b5_req_id,
      intent_digest: digests[7],
      key_id,
      key_epoch: 1L,
    }
    // Phase 1: durable reservation WAL + `.anchor` #1
    j5.record_pending(
      b5_req,
      @crypto_types.KeyOperation::Sign,
      Some(b5_nonce),
      key_id,
      1L,
      "ecdsa-custody-signer",
    )
    j5.flush_to_sink(sink5, key_id~, request_id=b5_req_id)
    // Real C11 mlocked guarded vault signing inside Phase 1..2 window
    let cid : UInt = if is_p256 { 2U } else { 1U }
    let tok_out : FixedArray[UInt64] = FixedArray::make(1, 0UL)
    let gen_out : FixedArray[UInt64] = FixedArray::make(1, 0UL)
    let alloc_st = bench_vault_handle_alloc_strict(
      cid,
      secret,
      secret.length(),
      tok_out,
      gen_out,
    )
    let r_out : FixedArray[Byte] = FixedArray::make(32, b'\x00')
    let s_out : FixedArray[Byte] = FixedArray::make(32, b'\x00')
    let high_out : FixedArray[Int] = FixedArray::make(1, 0)
    let sign_st = bench_vault_handle_sign_attempt_rfc6979_ct(
      cid,
      tok_out[0],
      gen_out[0],
      digests[7].to_bytes(),
      32,
      0U,
      if is_p256 { 0 } else { 1 },
      r_out,
      32,
      s_out,
      32,
      high_out,
    )
    ignore(bench_vault_handle_free(cid, tok_out[0], gen_out[0]))
    let sig_buf : Array[Byte] = []
    for i = 0; i < 32; i = i + 1 {
      sig_buf.push(r_out[i])
    }
    for i = 0; i < 32; i = i + 1 {
      sig_buf.push(s_out[i])
    }
    let out_dig = @crypto_types.Digest32::from_bytes(
      @codec.sha256_bytes(Bytes::from_array(sig_buf)),
    ).unwrap()
    let signed_ok = (alloc_st >> 32) == 0UL && (sign_st >> 32) == 0UL
    // Phase 2: mark_resolved -> WAL fdatasync succeeds, `.anchor` write #2 fails -> withhold + fence!
    let _ = j5.mark_resolved(b5_req_id, out_dig)
    let seq_before_p2_crash = j5.sequence_u64()
    bench_custody_test_set_fail_anchor_write(1)
    let p2_withheld_fenced = try {
      j5.flush_to_sink(sink5, key_id~, request_id=b5_req_id)
      false
    } catch {
      e =>
        e.error_code() == @crypto_types.ProtocolErrorCode::UnresolvedProviderOutcome &&
        sink5.is_fenced()
    }
    bench_custody_test_set_fail_anchor_write(0)
    sink5.close()
    // Cold restart heals `.anchor` forward to seq_before_p2_crash and keeps spent nonce reserved
    let sink5_re = @custody.FileJournalSink::open(dir5)
    let j5_re = @custody.CustodyJournal::restore_from_sink(sink5_re, seed)
    let anchor_healed = match sink5_re.read_anchor() {
      Ok(Some(anc)) => anc.high_water_seq == seq_before_p2_crash
      _ => false
    }
    let nonce_still_held = j5_re.is_nonce_reserved(key_id, b5_nonce)
    let dup_rejected = try {
      j5_re.record_pending(
        {
          request_id: b5_req_id + "-dup",
          intent_digest: digests[7],
          key_id,
          key_epoch: 1L,
        },
        @crypto_types.KeyOperation::Sign,
        Some(b5_nonce),
        key_id,
        1L,
        "ecdsa-custody-signer",
      )
      false
    } catch {
      e => e.error_code() == @crypto_types.ProtocolErrorCode::NonceAlreadyReserved
    }
    sink5_re.close()
    signed_ok && p2_withheld_fenced && anchor_healed && nonce_still_held && dup_rejected
  } catch {
    _ => false
  }
  cleanup_bench_journal_dir(dir5)

  // Boundary 6: Offline journal-only rollback (restore old journal.v3 + wal.v3 while `.anchor` stays at sign #2)
  let dir6 = dir_base + "-b6"
  cleanup_bench_journal_dir(dir6)
  let (s6, a6) = @ecdsa_vault.new_durable_signer_with_prehash_authority(
    dir6, seed, "js016-auth",
  ).unwrap()
  let h6 = if is_p256 {
    s6.import_p256_key_with_policy(
      key_id,
      phys_id,
      1L,
      secret,
      @ecdsa.EcdsaKeyImportPolicy::with_prehashed(),
    ).unwrap()
  } else {
    s6.import_secp256k1_key_with_policy(
      key_id,
      phys_id,
      1L,
      secret,
      @ecdsa.EcdsaKeyImportPolicy::with_prehashed(),
    ).unwrap()
  }
  let cap6a = s6.authorize_prehashed_cap(a6, h6, "js016").unwrap()
  let _ = s6.sign_prehashed(h6, profile, digests[7], cap6a).unwrap()
  let j_pre = @fs.read_file_to_bytes(dir6 + "/journal.v3") catch { _ => b"" }
  let w_pre = @fs.read_file_to_bytes(dir6 + "/wal.v3") catch { _ => b"" }
  let cap6b = s6.authorize_prehashed_cap(a6, h6, "js016").unwrap()
  let _ = s6.sign_prehashed(h6, profile, digests[8], cap6b).unwrap()
  s6.close().unwrap()
  let _ = try {
    @fs.write_bytes_to_file(dir6 + "/journal.v3", j_pre)
    @fs.write_bytes_to_file(dir6 + "/wal.v3", w_pre)
  } catch {
    _ => ()
  }
  let b6_rollback_rejected = @ecdsa_vault.recover_durable_signer_with_prehash_authority(
    dir6, seed, "js016-auth",
  ) is Err(_)
  cleanup_bench_journal_dir(dir6)

  // Boundary 7: >31 WAL compaction recovery (18 full signs = 36 WAL records -> compact -> crash before wal unlink)
  let dir7 = dir_base + "-b7"
  cleanup_bench_journal_dir(dir7)
  let (s7, a7) = @ecdsa_vault.new_durable_signer_with_prehash_authority(
    dir7, seed, "js016-auth",
  ).unwrap()
  let h7 = if is_p256 {
    s7.import_p256_key_with_policy(
      key_id,
      phys_id,
      1L,
      secret,
      @ecdsa.EcdsaKeyImportPolicy::with_prehashed(),
    ).unwrap()
  } else {
    s7.import_secp256k1_key_with_policy(
      key_id,
      phys_id,
      1L,
      secret,
      @ecdsa.EcdsaKeyImportPolicy::with_prehashed(),
    ).unwrap()
  }
  for i = 0; i < 18; i = i + 1 {
    let c = s7.authorize_prehashed_cap(a7, h7, "js016").unwrap()
    let _ = s7.sign_prehashed(h7, profile, digests[10 + i], c).unwrap()
  }
  // Save the 36-record wal.v3 BEFORE compaction unlinks it
  let wal_36 = @fs.read_file_to_bytes(dir7 + "/wal.v3") catch { _ => b"" }
  let comp_ok = s7.compact_journal() is Ok(_)
  s7.close().unwrap()
  // Re-drop the genuine superseded 36-record WAL on disk -> cold restart MUST validate WALSUPER & recover!
  let _ = try { @fs.write_bytes_to_file(dir7 + "/wal.v3", wal_36) } catch { _ => () }
  let re7 = @ecdsa_vault.recover_durable_signer_with_prehash_authority(
    dir7, seed, "js016-auth",
  )
  let b7_accept_ok = match re7 {
    Ok((s7_re, _)) => {
      let ok = !@fs.path_exists(dir7 + "/wal.v3")
      s7_re.close().unwrap()
      ok
    }
    Err(_) => false
  }
  // Negative control on superseded >31 WAL: flip 1 byte and re-drop -> MUST fail closed!
  let bad_arr = FixedArray::make(wal_36.length(), b'\x00')
  for i = 0; i < wal_36.length(); i = i + 1 {
    bad_arr[i] = wal_36[i]
  }
  if bad_arr.length() > 100 {
    bad_arr[100] = (bad_arr[100].to_int() ^ 0xFF).to_byte()
  }
  let _ = try {
    @fs.write_bytes_to_file(dir7 + "/wal.v3", Bytes::from_array(bad_arr))
  } catch {
    _ => ()
  }
  let b7_tamper_rejected = @ecdsa_vault.recover_durable_signer_with_prehash_authority(
    dir7, seed, "js016-auth",
  ) is Err(_)
  let b7_ok = comp_ok && wal_36.length() > 0 && b7_accept_ok && b7_tamper_rejected
  cleanup_bench_journal_dir(dir7)

  let all_ok = b1_ok &&
    b2_ok &&
    b3_ok &&
    b4_ok &&
    b5_phase2_ok &&
    b6_rollback_rejected &&
    b7_ok
  let json = "    \"" +
    curve_name +
    "\": {\"profile\": \"" +
    profile +
    "\", \"all_passed\": " +
    all_ok.to_string() +
    ", \"boundaries\": {" +
    "\"reserve_sign_stored_q_terminal_flush_restart\": " +
    b1_ok.to_string() +
    ", \"pre_commit_write_fault_retry\": " +
    b2_ok.to_string() +
    ", \"reserve_wal_fdatasync_pre_anchor_crash_fence\": " +
    b3_ok.to_string() +
    ", \"wal_short_write_rollback_fail_fence\": " +
    b4_ok.to_string() +
    ", \"terminal_flush_post_sign_pre_anchor_crash_withhold_and_heal\": " +
    b5_phase2_ok.to_string() +
    ", \"offline_journal_only_rollback_rejected\": " +
    b6_rollback_rejected.to_string() +
    ", \"compaction_gt31_superseded_wal_recovery_and_tamper_reject\": " +
    b7_ok.to_string() +
    "}}"
  (all_ok, json)
}

///|
test "V032-H-031 JasminSf016 custody crash replay across secp256k1 and P-256" {
  let (k1_ok, k1_json) = run_curve_crash_replay_json("secp256k1", false)
  let (p256_ok, p256_json) = run_curve_crash_replay_json("p256", true)
  assert_true(k1_ok)
  assert_true(p256_ok)
  assert_true(k1_json.contains("\"all_passed\": true"))
  assert_true(p256_json.contains("\"all_passed\": true"))
}
