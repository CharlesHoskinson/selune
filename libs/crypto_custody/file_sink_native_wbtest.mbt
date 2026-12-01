// Native POSIX single-file crash-consistent FileJournalSink tests + Round-3 Probe CF:
// - Close + reopen blocks rollback (Probe A), fork (Probe C), re-init (Probe D), nonce reuse
// - Stale crash-interrupted `journal.v3.tmp.*` file cleaned up on reopen with zero data loss
// - Corrupt on-disk `journal.v3` causes `read_anchor()` and `open()` to return Err (never None)
// - Round-3 Probe CF: forging a descendant at `hw + 1` against unseeded native provider
//   (whose MAC key comes from OS `getrandom(32)`) is DENIED with `missing_journal_auth_seed` /
//   `journal_snapshot_hmac_mismatch`!

///|
#borrow(path)
extern "c" fn ffi_custody_cleanup_test_dir(
  path : Bytes,
  path_len : Int32,
) -> Int32 = "custody_fs_cleanup_test_dir"

///|
#borrow(path)
extern "c" fn ffi_custody_remove_test_file(
  path : Bytes,
  path_len : Int32,
) -> Int32 = "custody_fs_remove_test_file"

///|
fn cleanup_test_custody_dir(dir_path : String) -> Unit {
  let p = @utf8.encode(dir_path)
  let _ = ffi_custody_cleanup_test_dir(p, p.length())
}

///|
fn remove_test_custody_file(file_path : String) -> Unit {
  let p = @utf8.encode(file_path)
  let rc = ffi_custody_remove_test_file(p, p.length())
  if rc != 0 {
    abort("failed to remove test file: " + file_path)
  }
}

///|
test "native POSIX single-file FileJournalSink: restart, stale .tmp crash recovery, fail-closed read_anchor, and Probes A/C/D" {
  assert_true(FileJournalSink::is_native_supported())
  let dir = "/tmp/selune-v030-custody-file-probe-a"
  cleanup_test_custody_dir(dir)

  let auth_seed = wb_seed(b'\xA1')
  let raw_key = @utf8.encode("POSIX_DURABLE_AEAD_KEY_MATERIAL_")
  let pol = wb_policy("posix-aead", @crypto_types.ChaCha20Poly1305, [
    @crypto_types.Seal,
    @crypto_types.Open,
  ])
  let auth = ProviderImportAuthority::issue("posix-prov", "ops-posix")

  let sink1 = FileJournalSink::open(dir)
  assert_true(sink1.is_persistent_storage())
  let sink1_trait : &DurableJournalSink = sink1
  assert_true(sink1_trait.is_persistent_storage())
  // Concurrent flock from a second opener on the same live directory MUST fail
  let mut concurrent_lock_rejected = false
  try {
    let _ = FileJournalSink::open(dir)
  } catch {
    err =>
      concurrent_lock_rejected = err.error_code() ==
        @crypto_types.ConflictDetected
  }
  assert_true(concurrent_lock_rejected)

  let prov1 = KeyProvider::new_software(
    "posix-prov",
    "posix-node-1",
    sink1,
    auth_seed=Some(auth_seed),
  )
  let h1 = prov1.import_key_material(
    auth,
    KeyImportEnvelope::seal_for_import(pol, raw_key),
  )
  let s0 = prov1.export_journal_snapshot()
  let seq0 = prov1.journal_sequence_u64()

  let m1 = @utf8.encode("posix-message-one")
  let nonce_n : @crypto_types.NonceIdentity = {
    key_id: "posix-aead",
    key_epoch: 1L,
    nonce_hex: "aabbccdd0011223344556677",
  }
  let _ = prov1.execute_operation(
    h1,
    {
      request_id: "posix-req-1",
      intent_digest: compute_operation_intent_digest(
        @crypto_types.Seal,
        "posix-aead",
        1L,
        Some(nonce_n),
        m1,
      ),
      key_id: "posix-aead",
      key_epoch: 1L,
    },
    @crypto_types.Seal,
    m1,
    SoftwareKeyUse,
    nonce=Some(nonce_n),
  )
  let anchor_after_m1 = match sink1.read_anchor() {
    Ok(Some(a)) => a
    _ => abort("expected committed anchor")
  }
  assert_true(anchor_after_m1.high_water_seq > seq0)
  sink1.close()

  // Closed sink read_anchor() MUST return Err (never Ok(None))!
  assert_true(sink1.read_anchor() is Err(_))

  // Simulate crash mid-write: drop a stale partial `journal.v3.tmp.99999.1` alongside `journal.v3`!
  let stale_tmp = dir + "/journal.v3.tmp.99999.1"
  native_atomic_write(stale_tmp, b"partial-torn-temp-bytes-from-killed-writer")
  assert_true(native_read_all_opt(stale_tmp) is Some(_))

  // Build fork snapshot from s0 on an independent sink (Probe C)
  let fork_sink = MemoryJournalSink::new()
  let fork = KeyProvider::import_journal_snapshot(
    "posix-prov",
    "posix-node-1",
    SoftwareSimulated,
    s0,
    fork_sink,
    auth_seed=Some(auth_seed),
  )
  let hf = fork.import_key_material(
    auth,
    KeyImportEnvelope::seal_for_import(pol, raw_key),
  )
  let n_f1 : @crypto_types.NonceIdentity = {
    key_id: "posix-aead",
    key_epoch: 1L,
    nonce_hex: "000000000000000000000001",
  }
  let n_f2 : @crypto_types.NonceIdentity = {
    key_id: "posix-aead",
    key_epoch: 1L,
    nonce_hex: "000000000000000000000002",
  }
  let _ = fork.execute_operation(
    hf,
    {
      request_id: "rf1",
      intent_digest: compute_operation_intent_digest(
        @crypto_types.Seal,
        "posix-aead",
        1L,
        Some(n_f1),
        b"x",
      ),
      key_id: "posix-aead",
      key_epoch: 1L,
    },
    @crypto_types.Seal,
    b"x",
    SoftwareKeyUse,
    nonce=Some(n_f1),
  )
  let _ = fork.execute_operation(
    hf,
    {
      request_id: "rf2",
      intent_digest: compute_operation_intent_digest(
        @crypto_types.Seal,
        "posix-aead",
        1L,
        Some(n_f2),
        b"x",
      ),
      key_id: "posix-aead",
      key_epoch: 1L,
    },
    @crypto_types.Seal,
    b"x",
    SoftwareKeyUse,
    nonce=Some(n_f2),
  )
  assert_true(fork.journal_sequence_u64() > anchor_after_m1.high_water_seq)
  let fork_snap = fork.export_journal_snapshot()

  // Crash recovery reopen: cleans stale `.tmp`, reloads committed `journal.v3` intact with zero loss!
  let sink2 = FileJournalSink::open(dir)
  assert_true(native_read_all_opt(stale_tmp) is None)
  assert_eq(sink2.read_anchor(), Ok(Some(anchor_after_m1)))

  // 1) Probe D: fresh new_software on already-initialized disk sink MUST fail
  let mut reinit_denied = false
  try {
    let _ = KeyProvider::new_software(
      "posix-prov",
      "posix-node-1",
      sink2,
      auth_seed=Some(auth_seed),
    )
  } catch {
    err => reinit_denied = err.error_code() == @crypto_types.ConflictDetected
  }
  assert_true(reinit_denied)

  // 2) Probe A rollback: importing older snapshot s0 against reopened disk sink MUST fail
  let mut rollback_denied = false
  try {
    let _ = KeyProvider::import_journal_snapshot(
      "posix-prov",
      "posix-node-1",
      SoftwareSimulated,
      s0,
      sink2,
      auth_seed=Some(auth_seed),
    )
  } catch {
    err => rollback_denied = err.error_code() == @crypto_types.StaleTicket
  }
  assert_true(rollback_denied)
  // Witness B2 (10 M09): direct sink-level persist_snapshot rollback below high_water_seq MUST fail
  let w10_a0 = extract_anchor_from_snapshot_bytes(s0).unwrap()
  assert_true(w10_a0.high_water_seq < anchor_after_m1.high_water_seq)
  assert_true(
    DurableJournalSink::persist_snapshot(sink2, s0, w10_a0.high_water_seq)
      is Err(_),
  )

  // 3) Probe C fork: importing higher-seq forked snapshot against reopened disk sink MUST fail
  let mut fork_denied = false
  try {
    let _ = KeyProvider::import_journal_snapshot(
      "posix-prov",
      "posix-node-1",
      SoftwareSimulated,
      fork_snap,
      sink2,
      auth_seed=Some(auth_seed),
    )
  } catch {
    err => fork_denied = err.error_code() == @crypto_types.ConflictDetected
  }
  assert_true(fork_denied)

  // 4) Legitimate restart from single-file `journal.v3` rejects reusing nonce N (lower OR upper!)
  let disk_snap = sink2.latest_snapshot().unwrap()
  let prov2 = KeyProvider::import_journal_snapshot(
    "posix-prov",
    "posix-node-1",
    SoftwareSimulated,
    disk_snap,
    sink2,
    auth_seed=Some(auth_seed),
  )
  let h2 = prov2.import_key_material(
    auth,
    KeyImportEnvelope::seal_for_import(pol, raw_key),
  )
  let m2 = @utf8.encode("posix-message-two-forbidden-reuse")
  for n_hex in ["aabbccdd0011223344556677", "AABBCCDD0011223344556677"] {
    let n_dup : @crypto_types.NonceIdentity = {
      key_id: "posix-aead",
      key_epoch: 1L,
      nonce_hex: n_hex,
    }
    let mut reuse_denied = false
    try {
      let _ = prov2.execute_operation(
        h2,
        {
          request_id: "posix-req-dup-" + n_hex,
          intent_digest: compute_operation_intent_digest(
            @crypto_types.Seal,
            "posix-aead",
            1L,
            Some(n_dup),
            m2,
          ),
          key_id: "posix-aead",
          key_epoch: 1L,
        },
        @crypto_types.Seal,
        m2,
        SoftwareKeyUse,
        nonce=Some(n_dup),
      )
    } catch {
      err =>
        reuse_denied = err.error_code() == @crypto_types.NonceAlreadyReserved
    }
    assert_true(reuse_denied)
  }

  // 5) Corrupted single-file `journal.v3`: read_anchor() MUST return Err (NOT Ok(None)),
  //    and reopen MUST fail closed!
  native_atomic_write(dir + "/journal.v3", b"corrupted-single-file-payload")
  assert_true(sink2.read_anchor() is Err(_))
  sink2.close()
  let mut tamper_detected = false
  try {
    let _ = FileJournalSink::open(dir)
  } catch {
    err => tamper_detected = err.error_code() == @crypto_types.InvalidEncoding
  }
  assert_true(tamper_detected)

  cleanup_test_custody_dir(dir)
}

///|
test "native RB-17 Probe CF: unseeded new_software uses OS getrandom(32) key and forged descendant at hw+1 is DENIED" {
  let dir = "/tmp/selune-v030-custody-file-probe-cf"
  cleanup_test_custody_dir(dir)
  let sink = FileJournalSink::open(dir)

  // Unseeded provider on native auto-generates an ephemeral OS CSPRNG 32-byte key!
  let prov = KeyProvider::new_software("prov-cf", "s", sink)
  let auth = ProviderImportAuthority::issue("prov-cf", "ops-cf")
  let raw_key = @utf8.encode("PROBE_CF_FIXED_32BYTE_KEY_MAT_01")
  let pol = wb_policy("cf-key", @crypto_types.ChaCha20Poly1305, [
    @crypto_types.Seal,
  ])
  let h = prov.import_key_material(
    auth,
    KeyImportEnvelope::seal_for_import(pol, raw_key),
  )
  let s0 = prov.export_journal_snapshot()
  let n : @crypto_types.NonceIdentity = {
    key_id: "cf-key",
    key_epoch: 1L,
    nonce_hex: "aabbccdd0011223344556677",
  }
  let _ = prov.execute_operation(
    h,
    {
      request_id: "r1",
      intent_digest: compute_operation_intent_digest(
        @crypto_types.Seal,
        "cf-key",
        1L,
        Some(n),
        b"m1",
      ),
      key_id: "cf-key",
      key_epoch: 1L,
    },
    @crypto_types.Seal,
    b"m1",
    SoftwareKeyUse,
    nonce=Some(n),
  )
  let anchor = match sink.read_anchor() {
    Ok(Some(a)) => a
    _ => abort("expected anchor after m1")
  }

  // Attacker attempts Probe CF using the old public pepper string as a seed
  let old_public_pepper = sha256_digest32(
    @utf8.encode("selune:custody:provider-journal-hmac-pepper:v3"),
  ).to_bytes()
  let forged_key = derive_journal_auth_key_from_seed(
    "prov-cf",
    "s",
    SoftwareSimulated,
    old_public_pepper,
  )
  // Step 1: attacker cannot even authenticate s0 with the old public pepper!
  let mut s0_auth_failed = false
  try {
    let _ = CustodyJournal::import_framed_bytes_authenticated(s0, forged_key)
  } catch {
    err => s0_auth_failed = err.error_code() == @crypto_types.InvalidProof
  }
  assert_true(s0_auth_failed)

  // Step 2: attacker constructs a forged descendant at hw+1 chaining anchor.last_snapshot_digest
  //         signed with the old public pepper -> MUST fail both unseeded AND with guessed seed!
  let forged_j = CustodyJournal::new_authenticated(
    anchor.lineage_id,
    forged_key,
  )
  forged_j.chain_history.push({
    seq: anchor.high_water_seq,
    snapshot_digest_hex: anchor.last_snapshot_digest.to_hex(),
  })
  forged_j.prev_snapshot_digest = anchor.last_snapshot_digest
  forged_j.journal_seq = anchor.high_water_seq + 1UL
  let forged_bytes = @utf8.encode(forged_j.build_next_snapshot_text())

  // Import without auth_seed -> DENIED with missing_journal_auth_seed!
  let mut unseeded_import_denied = false
  try {
    let _ = KeyProvider::import_journal_snapshot(
      "prov-cf",
      "s",
      SoftwareSimulated,
      forged_bytes,
      sink,
    )
  } catch {
    CustodyRejected(code~, reason~, ..) =>
      unseeded_import_denied = code == @crypto_types.ForbiddenCapability &&
        reason == "missing_journal_auth_seed"
    _ => ()
  }
  assert_true(unseeded_import_denied)

  // Import of real disk snapshot with guessed seed -> DENIED with journal_snapshot_hmac_mismatch!
  let mut guessed_import_denied = false
  try {
    let _ = KeyProvider::import_journal_snapshot(
      "prov-cf",
      "s",
      SoftwareSimulated,
      sink.latest_snapshot().unwrap(),
      sink,
      auth_seed=Some(old_public_pepper),
    )
  } catch {
    CustodyRejected(code~, reason~, ..) =>
      guessed_import_denied = code == @crypto_types.InvalidProof &&
        reason == "journal_snapshot_hmac_mismatch"
    _ => ()
  }
  assert_true(guessed_import_denied)

  sink.close()
  cleanup_test_custody_dir(dir)
}

///|
test "native Finding #4: external anti-rollback .anchor rejects older journal copy after revocation, deleted journal, truncated journal, and missing anchor" {
  let dir = "/tmp/selune-v030-custody-ext-anchor-rollback"
  cleanup_test_custody_dir(dir)

  let auth_seed = wb_seed(b'\xC1')
  let raw_key = @utf8.encode("EXT_ANCHOR_REVOCATION_KEY_32BYTE")
  let pol = wb_policy("ext-k1", @crypto_types.Ed25519Pure, [
    @crypto_types.Sign,
    @crypto_types.Verify,
  ])
  let auth = ProviderImportAuthority::issue("ext-prov", "ops-ext")

  // 1) Create durable provider, import key, snapshot raw journal.v3 BEFORE revocation
  let sink1 = FileJournalSink::open(dir)
  assert_eq(sink1.anchor_file_path(), dir + "/journal.v3.anchor")
  assert_eq(sink1.read_external_anchor(), Ok(None))

  let prov1 = KeyProvider::new_software(
    "ext-prov",
    "ext-node-1",
    sink1,
    auth_seed=Some(auth_seed),
  )
  let h1 = prov1.import_key_material(
    auth,
    KeyImportEnvelope::seal_for_import(pol, raw_key),
  )
  let anchor_before_revoke = match sink1.read_external_anchor() {
    Ok(Some(a)) => a
    _ => abort("expected external anchor before revocation")
  }
  assert_eq(anchor_before_revoke.revocation_count, 0)
  let pre_revoke_journal_file = native_read_all_opt(dir + "/journal.v3").unwrap()
  let pre_revoke_anchor_file = native_read_all_opt(dir + "/journal.v3.anchor").unwrap()

  // 2) Revoke key -> both journal.v3 and journal.v3.anchor advance seq_no & revocation_count=1
  prov1.revoke_key(h1)
  let anchor_after_revoke = match sink1.read_external_anchor() {
    Ok(Some(a)) => a
    _ => abort("expected external anchor after revocation")
  }
  assert_true(anchor_after_revoke.seq_no > anchor_before_revoke.seq_no)
  assert_eq(anchor_after_revoke.revocation_count, 1)
  let post_revoke_journal_file = native_read_all_opt(dir + "/journal.v3").unwrap()
  let post_revoke_anchor_file = native_read_all_opt(dir + "/journal.v3.anchor").unwrap()
  sink1.close()

  // (a) ATTACK: copy older authentic pre-revocation journal.v3 over current journal.v3
  //     while journal.v3.anchor remains at post-revocation state!
  native_atomic_write(dir + "/journal.v3", pre_revoke_journal_file)
  let mut open_rollback_rejected = false
  try {
    let _ = FileJournalSink::open(dir)
  } catch {
    CustodyRejected(code~, reason~, ..) =>
      open_rollback_rejected = code == @crypto_types.StaleTicket &&
        reason == "journal_rollback_detected_against_external_anchor"
    _ => ()
  }
  assert_true(open_rollback_rejected)

  // Also prove that an ALREADY-OPEN sink detects external overwrite on read_anchor/restore_from_sink!
  native_atomic_write(dir + "/journal.v3", post_revoke_journal_file)
  let sink_live = FileJournalSink::open(dir)
  native_atomic_write(dir + "/journal.v3", pre_revoke_journal_file)
  let mut live_read_rollback = false
  match sink_live.read_anchor() {
    Err(CustodyRejected(code~, ..)) =>
      live_read_rollback = code == @crypto_types.StaleTicket
    _ => ()
  }
  assert_true(live_read_rollback)
  assert_true(sink_live.latest_snapshot() is None)
  let mut restore_rollback = false
  try {
    let _ = CustodyJournal::restore_from_sink(sink_live, auth_seed)
  } catch {
    err => restore_rollback = err.error_code() == @crypto_types.StaleTicket
  }
  assert_true(restore_rollback)
  sink_live.close()

  // (b) ATTACK: delete journal.v3 completely while journal.v3.anchor remains!
  //     MUST fail closed with rollback error (NEVER silently start a fresh empty journal!).
  remove_test_custody_file(dir + "/journal.v3")
  assert_true(native_read_all_opt(dir + "/journal.v3") is None)
  assert_true(native_read_all_opt(dir + "/journal.v3.anchor") is Some(_))
  let mut deleted_journal_rejected = false
  try {
    let _ = FileJournalSink::open(dir)
  } catch {
    CustodyRejected(code~, reason~, ..) =>
      deleted_journal_rejected = code == @crypto_types.StaleTicket &&
        reason == "journal_deleted_with_existing_anchor"
    _ => ()
  }
  assert_true(deleted_journal_rejected)

  // (c) ATTACK: truncate journal.v3 to 0 bytes AND mid-payload while .anchor remains!
  native_atomic_write(dir + "/journal.v3", b"")
  let mut empty_trunc_rejected = false
  try {
    let _ = FileJournalSink::open(dir)
  } catch {
    CustodyRejected(code~, reason~, ..) =>
      empty_trunc_rejected = code == @crypto_types.StaleTicket &&
        reason == "journal_truncated_with_existing_anchor"
    _ => ()
  }
  assert_true(empty_trunc_rejected)

  let half_len = post_revoke_journal_file.length() / 2
  let trunc_arr : FixedArray[Byte] = FixedArray::make(half_len, b'\x00')
  for i = 0; i < half_len; i = i + 1 {
    trunc_arr[i] = post_revoke_journal_file[i]
  }
  native_atomic_write(dir + "/journal.v3", Bytes::from_array(trunc_arr))
  let mut partial_trunc_rejected = false
  try {
    let _ = FileJournalSink::open(dir)
  } catch {
    CustodyRejected(code~, reason~, ..) =>
      partial_trunc_rejected = code == @crypto_types.StaleTicket &&
        reason == "journal_truncated_with_existing_anchor"
    _ => ()
  }
  assert_true(partial_trunc_rejected)

  // (d) ATTACK: delete journal.v3.anchor while journal.v3 remains -> MUST fail closed!
  native_atomic_write(dir + "/journal.v3", post_revoke_journal_file)
  remove_test_custody_file(dir + "/journal.v3.anchor")
  let mut missing_anchor_rejected = false
  try {
    let _ = FileJournalSink::open(dir)
  } catch {
    CustodyRejected(code~, reason~, ..) =>
      missing_anchor_rejected = code == @crypto_types.StaleTicket &&
        reason == "external_anchor_missing_for_existing_journal"
    _ => ()
  }
  assert_true(missing_anchor_rejected)

  // (e) ATTACK: corrupt external .anchor checksum -> MUST fail closed with InvalidProof!
  let bad_anchor = @utf8.decode(post_revoke_anchor_file).replace(
    old="|1|",
    new="|0|",
  )
  native_atomic_write(dir + "/journal.v3.anchor", @utf8.encode(bad_anchor))
  let mut bad_anchor_checksum_rejected = false
  try {
    let _ = FileJournalSink::open(dir)
  } catch {
    CustodyRejected(code~, reason~, ..) =>
      bad_anchor_checksum_rejected = code == @crypto_types.InvalidProof &&
        reason == "external_anchor_checksum_mismatch"
    _ => ()
  }
  assert_true(bad_anchor_checksum_rejected)

  // (f) CRASH RECOVERY: simulate crash right after atomic journal.v3 rename and BEFORE
  //     updating journal.v3.anchor (journal.v3 is valid forward descendant of .anchor).
  //     open() allows reading, restore_from_sink verifies HMAC + chain link, and syncs .anchor!
  native_atomic_write(dir + "/journal.v3", post_revoke_journal_file)
  native_atomic_write(dir + "/journal.v3.anchor", pre_revoke_anchor_file)
  // Drop stale anchor temp file too and confirm open() cleans it up
  let stale_anchor_tmp = dir + "/journal.v3.anchor.tmp.88888.1"
  native_atomic_write(stale_anchor_tmp, b"partial-anchor-tmp")
  let sink_crash = FileJournalSink::open(dir)
  assert_true(native_read_all_opt(stale_anchor_tmp) is None)
  // Before HMAC-authenticated import, external anchor has NOT been advanced blindly!
  assert_eq(sink_crash.read_external_anchor(), Ok(Some(anchor_before_revoke)))
  let recovered_prov = KeyProvider::import_journal_snapshot(
    "ext-prov",
    "ext-node-1",
    SoftwareSimulated,
    sink_crash.latest_snapshot().unwrap(),
    sink_crash,
    auth_seed=Some(auth_seed),
  )
  // After authenticated recovery, .anchor IS advanced to post_revoke!
  assert_eq(sink_crash.read_external_anchor(), Ok(Some(anchor_after_revoke)))
  // And re-importing the revoked key material under a brand-new key_id STILL fails closed!
  let mut fresh_id_denied = false
  try {
    let _ = recovered_prov.import_key_material(
      auth,
      KeyImportEnvelope::seal_for_import(
        wb_policy("ext-k-fresh-after-recovery", @crypto_types.Ed25519Pure, [
          @crypto_types.Sign,
        ]),
        raw_key,
      ),
    )
  } catch {
    err => fresh_id_denied = err.error_code() == @crypto_types.RevokedKey
  }
  assert_true(fresh_id_denied)
  sink_crash.close()
  cleanup_test_custody_dir(dir)
}

///|
test "native Finding #4 & #5: separate-directory external anchor + chain-head divergence detection + persistent curve/pubkey/prehash round-trip" {
  let jdir = "/tmp/selune-v030-custody-sep-jdir"
  let adir = "/tmp/selune-v030-custody-sep-adir"
  cleanup_test_custody_dir(jdir)
  cleanup_test_custody_dir(adir)
  let anchor_path = adir + "/custody-external.anchor"

  let seed = wb_seed(b'\xC2')
  let sink1 = FileJournalSink::open_with_anchor_path(jdir, anchor_path)
  assert_eq(sink1.anchor_file_path(), anchor_path)

  let j1 = CustodyJournal::new_with_seed(seed)
  let phys_k1 = compute_key_material_fingerprint(
    @utf8.encode("SEPARATE_ANCHOR_ECDSA_SECRET_32B"),
  ).to_hex()
  let pub_k1 = "031b84c5567b126440995d3ed5aaba0565d71e1834604819ff9c17f5e9d5dd078f"
  j1.upsert_key_meta_with_binding(
    "ecdsa-sep-1",
    phys_k1,
    1L,
    false,
    curve=Some("secp256k1"),
    public_key_hex=Some(pub_k1),
    allow_prehashed=Some(false),
  )
  j1.flush_to_sink(sink1)
  let saved_j1_bytes = native_read_all_opt(jdir + "/journal.v3").unwrap()
  let saved_anchor1 = sink1.read_external_anchor().unwrap().unwrap()
  sink1.close()

  // Construct a divergent authentic journal at the EXACT SAME seq_no=1 (different chain head!)
  let j_div = CustodyJournal::new_with_seed(seed)
  j_div.upsert_key_meta_with_binding(
    "ecdsa-sep-1",
    phys_k1,
    1L,
    false,
    curve=Some("p256"),
    public_key_hex=Some(pub_k1),
    allow_prehashed=Some(true),
  )
  let div_snap = j_div.export_framed_bytes()
  let div_anchor = extract_anchor_from_snapshot_bytes(div_snap).unwrap()
  let div_container = format_journal_file_v3(div_anchor, div_snap)
  // Overwrite journal.v3 with divergent snapshot while separate-dir .anchor remains intact
  native_atomic_write(jdir + "/journal.v3", div_container)
  let mut div_rejected = false
  try {
    let _ = FileJournalSink::open_with_anchor_path(jdir, anchor_path)
  } catch {
    err => div_rejected = err.error_code() == @crypto_types.StaleTicket
  }
  assert_true(div_rejected)

  // Restore authentic journal.v3 -> open + restore_from_sink succeeds & verifies all 3 bindings!
  native_atomic_write(jdir + "/journal.v3", saved_j1_bytes)
  let sink2 = FileJournalSink::open_with_anchor_path(jdir, anchor_path)
  assert_eq(sink2.read_external_anchor(), Ok(Some(saved_anchor1)))
  let j2 = CustodyJournal::restore_from_sink(sink2, seed)
  let verified = j2.verify_key_reload_binding(
    "ecdsa-sep-1", phys_k1, "secp256k1", pub_k1, false,
  )
  assert_eq(verified.curve, Some("secp256k1"))
  assert_eq(verified.public_key_hex, Some(pub_k1))
  assert_eq(verified.allow_prehashed, Some(false))

  // Cross-curve reload fails closed after native disk restart
  let mut curve_fail = false
  try {
    let _ = j2.verify_key_reload_binding(
      "ecdsa-sep-1", phys_k1, "p256", pub_k1, false,
    )
  } catch {
    err => curve_fail = err.error_code() == @crypto_types.ConflictDetected
  }
  assert_true(curve_fail)

  sink2.close()
  cleanup_test_custody_dir(jdir)
  cleanup_test_custody_dir(adir)
}

///|
extern "c" fn ffi_custody_mkdir_parent_fsync_count() -> UInt64 = "custody_fs_mkdir_parent_fsync_count"

///|
extern "c" fn ffi_custody_test_set_fail_mkdir_parent_fsync(count : Int32) -> Unit = "custody_fs_test_set_fail_mkdir_parent_fsync"

///|
extern "c" fn ffi_custody_test_set_fail_post_rename_fsync(count : Int32) -> Unit = "custody_fs_test_set_fail_post_rename_fsync"

///|
extern "c" fn ffi_custody_test_set_fail_pre_rename_write(count : Int32) -> Unit = "custody_fs_test_set_fail_pre_rename_write"

///|
extern "c" fn ffi_custody_test_set_fail_file_fsync(count : Int32) -> Unit = "custody_fs_test_set_fail_file_fsync"

///|
extern "c" fn ffi_custody_test_set_fail_anchor_write(count : Int32) -> Unit = "custody_fs_test_set_fail_anchor_write"

///|
#borrow(lock_path, dir_path)
extern "c" fn ffi_custody_test_fork_child_release_keeps_parent_lock(
  lock_path : Bytes,
  lock_path_len : Int32,
  dir_path : Bytes,
  dir_path_len : Int32,
  parent_lock_fd : Int32,
) -> Int32 = "custody_fs_test_fork_child_release_keeps_parent_lock"

///|
/// 07-04: New journal directory creation fsyncs EVERY newly created parent directory
/// and propagates any parent-dir fsync failure fail-closed before accepting the directory.
test "07-04 native POSIX: mkdir_p fsyncs parent directory for every newly created component" {
  let root = "/tmp/selune-v030-custody-0704-root"
  let nested = root + "/nested-journal"
  cleanup_test_custody_dir(nested)
  cleanup_test_custody_dir(root)

  let before = ffi_custody_mkdir_parent_fsync_count()
  let sink1 = FileJournalSink::open(nested)
  let after_create = ffi_custody_mkdir_parent_fsync_count()
  // Both `root` and `nested` were newly created -> at least 2 parent-dir fsyncs!
  assert_eq(after_create - before, 2UL)
  sink1.close()

  // Reopening an existing directory creates 0 new directories -> 0 additional mkdir parent fsyncs.
  let sink2 = FileJournalSink::open(nested)
  assert_eq(ffi_custody_mkdir_parent_fsync_count(), after_create)
  sink2.close()

  // Propagate parent-dir fsync error fail-closed when creating a new journal directory.
  let fail_dir = "/tmp/selune-v030-custody-0704-fsync-fail"
  cleanup_test_custody_dir(fail_dir)
  ffi_custody_test_set_fail_mkdir_parent_fsync(1)
  let mut mkdir_sync_err = false
  try {
    let _ = FileJournalSink::open(fail_dir)
  } catch {
    err => mkdir_sync_err = err.error_code() == @crypto_types.UnresolvedProviderOutcome
  }
  ffi_custody_test_set_fail_mkdir_parent_fsync(0)
  assert_true(mkdir_sync_err)

  cleanup_test_custody_dir(fail_dir)
  cleanup_test_custody_dir(nested)
  cleanup_test_custody_dir(root)
}

///|
/// 07-08: Closing an inherited lock descriptor in a forked child MUST ONLY call `close(fd)`
/// and NEVER call `flock(fd, LOCK_UN)`, preserving the parent's exclusive open-file-description
/// lock, while rejecting any child use via `owner_pid` check.
test "07-08 native POSIX: forked child lock release preserves parent exclusive flock" {
  let dir = "/tmp/selune-v030-custody-0708-fork"
  cleanup_test_custody_dir(dir)

  let seed = wb_seed(b'\x78')
  let sink = FileJournalSink::open(dir)
  let j = CustodyJournal::new_with_seed(seed)
  let phys = compute_key_material_fingerprint(
    @utf8.encode("FORK_SAFE_LOCK_KEY_MATERIAL_32BB"),
  ).to_hex()
  j.upsert_key_meta("fork-k1", phys, 1L, false)
  j.flush_to_sink(sink)

  let lock_bytes = @utf8.encode(dir + "/custody.lock")
  let dir_bytes = @utf8.encode(dir)
  let fork_rc = ffi_custody_test_fork_child_release_keeps_parent_lock(
    lock_bytes,
    lock_bytes.length(),
    dir_bytes,
    dir_bytes.length(),
    sink.lock_fd,
  )
  assert_eq(fork_rc, 0)

  // Parent STILL exclusively holds the lock: a fresh opener MUST fail with ConflictDetected.
  let mut second_open_blocked = false
  try {
    let _ = FileJournalSink::open(dir)
  } catch {
    err => second_open_blocked = err.error_code() == @crypto_types.ConflictDetected
  }
  assert_true(second_open_blocked)

  // Parent can still flush cleanly and release on close.
  j.revoke_physical_key(phys)
  j.flush_to_sink(sink)
  sink.close()

  // After parent closes, a new opener succeeds and observes the durable revocation.
  let sink2 = FileJournalSink::open(dir)
  let j2 = CustodyJournal::restore_from_sink(sink2, seed)
  assert_true(j2.is_physical_key_revoked(phys))
  sink2.close()
  cleanup_test_custody_dir(dir)
}

///|
/// 07-05: Ambiguous post-rename dir-fsync failure fences `FileJournalSink` so no subsequent
/// write from stale memory can overwrite an on-disk revocation; same-sequence writes with
/// different bytes are also rejected; fresh recovery observes the disk revocation and heals `.anchor`.
test "07-05 native POSIX: ambiguous post-rename sync failure fences FileJournalSink and preserves disk revocation" {
  let dir = "/tmp/selune-v030-custody-0705-sink"
  cleanup_test_custody_dir(dir)

  let seed = wb_seed(b'\x75')
  let sink = FileJournalSink::open(dir)
  let j = CustodyJournal::new_with_seed(seed)
  let phys = compute_key_material_fingerprint(
    @utf8.encode("AMBIGUOUS_COMMIT_KEY_MATERIAL_32"),
  ).to_hex()
  j.upsert_key_meta("k-ambig", phys, 1L, false)
  j.flush_to_sink(sink)
  let saved_pre_revoke = j.clone_snapshot()
  assert_false(sink.is_fenced())

  // Same-sequence write with identical bytes is idempotent; same-sequence with DIFFERENT bytes is rejected.
  let exact_bytes = j.export_framed_bytes()
  assert_true(
    DurableJournalSink::persist_snapshot(sink, exact_bytes, j.sequence_u64())
      is Ok(_),
  )
  let j_alt = CustodyJournal::new_with_seed(seed)
  j_alt.upsert_key_meta("k-alt", phys, 1L, false)
  let alt_bytes = j_alt.export_framed_bytes()
  assert_true(
    DurableJournalSink::persist_snapshot(sink, alt_bytes, j.sequence_u64())
      is Err(_),
  )

  // Revoke key and trigger post-rename directory fsync failure on `journal.v3` (`rc == -2`).
  j.revoke_physical_key(phys)
  ffi_custody_test_set_fail_post_rename_fsync(1)
  let mut ambig_err = false
  try {
    j.flush_to_sink(sink)
  } catch {
    err => ambig_err = err.error_code() == @crypto_types.UnresolvedProviderOutcome
  }
  ffi_custody_test_set_fail_post_rename_fsync(0)
  assert_true(ambig_err)
  assert_true(sink.is_fenced())

  // Subsequent write from stale pre-revocation memory MUST fail closed while fenced!
  saved_pre_revoke.upsert_key_meta("k-stale-overwrite", phys, 2L, false)
  let mut overwrite_blocked = false
  try {
    saved_pre_revoke.flush_to_sink(sink)
  } catch {
    err =>
      overwrite_blocked = err.error_code() ==
        @crypto_types.UnresolvedProviderOutcome
  }
  assert_true(overwrite_blocked)
  sink.close()

  // Fresh recovery establishes the latest on-disk state (with revocation intact) and heals `.anchor`.
  let sink_rec = FileJournalSink::open(dir)
  assert_false(sink_rec.is_fenced())
  let j_rec = CustodyJournal::restore_from_sink(sink_rec, seed)
  assert_true(j_rec.is_physical_key_revoked(phys))
  assert_eq(j_rec.revocation_count(), 1)
  sink_rec.close()
  cleanup_test_custody_dir(dir)
}

///|
/// A9: Comprehensive failure-injecting sink tests covering ALL 4 storage crash points:
/// 1) `writePending` (pre-rename write failure): definite rollback, sink NOT fenced, disk untouched.
/// 2) `fsyncFile` (temp-file fsync failure before rename): definite rollback, temp unlinked, sink NOT fenced.
/// 3) `fsyncDir` (post-rename directory fsync failure): ambiguous commit, sink FENCED, recovery preserves disk state.
/// 4) `anchorWrite` (`.anchor` commit failure after `journal.v3` rename): ambiguous commit, sink FENCED,
///    subsequent stale writes blocked, and fresh reopen heals `.anchor` while preserving committed state!
test "A9 native POSIX: failure-injecting sink covers writePending, fsyncFile, fsyncDir, and anchorWrite crash points" {
  let dir = "/tmp/selune-v030-custody-a9-crash-matrix"
  cleanup_test_custody_dir(dir)
  let seed = wb_seed(b'\xA9')
  let phys1 = compute_key_material_fingerprint(
    @utf8.encode("A9_CRASH_MATRIX_KEY_MATERIAL_001"),
  ).to_hex()
  let phys2 = compute_key_material_fingerprint(
    @utf8.encode("A9_CRASH_MATRIX_KEY_MATERIAL_002"),
  ).to_hex()

  // Initial durable baseline
  let sink1 = FileJournalSink::open(dir)
  let j = CustodyJournal::new_with_seed(seed)
  j.upsert_key_meta("k-a9-1", phys1, 1L, false)
  j.flush_to_sink(sink1)
  let seq_base = j.sequence_u64()

  // Crash Point 1: `writePending` (definite pre-rename write failure)
  let saved1 = j.clone_snapshot()
  j.upsert_key_meta("k-a9-pending-fail", phys2, 1L, false)
  ffi_custody_test_set_fail_pre_rename_write(1)
  let mut write_pending_failed = false
  try {
    j.flush_to_sink(sink1)
  } catch {
    err =>
      write_pending_failed = err.error_code() ==
        @crypto_types.UnresolvedProviderOutcome
  }
  ffi_custody_test_set_fail_pre_rename_write(0)
  assert_true(write_pending_failed)
  // Pre-rename failure is definite: sink is NOT fenced and on-disk sequence stayed at baseline
  assert_false(sink1.is_fenced())
  assert_eq(sink1.read_anchor().unwrap().unwrap().high_water_seq, seq_base)
  j.restore_snapshot(saved1)

  // Crash Point 2: `fsyncFile` (definite pre-rename temp-file fsync failure)
  let saved2 = j.clone_snapshot()
  j.upsert_key_meta("k-a9-fsync-file-fail", phys2, 1L, false)
  ffi_custody_test_set_fail_file_fsync(1)
  let mut fsync_file_failed = false
  try {
    j.flush_to_sink(sink1)
  } catch {
    err =>
      fsync_file_failed = err.error_code() ==
        @crypto_types.UnresolvedProviderOutcome
  }
  ffi_custody_test_set_fail_file_fsync(0)
  assert_true(fsync_file_failed)
  assert_false(sink1.is_fenced())
  assert_eq(sink1.read_anchor().unwrap().unwrap().high_water_seq, seq_base)
  j.restore_snapshot(saved2)

  // Subsequent normal write succeeds cleanly after definite pre-rename failures!
  j.upsert_key_meta("k-a9-2", phys2, 1L, false)
  j.flush_to_sink(sink1)
  let seq_after_k2 = j.sequence_u64()
  assert_true(seq_after_k2 > seq_base)

  // Crash Point 3: `fsyncDir` (ambiguous post-rename parent-directory fsync failure)
  let saved3 = j.clone_snapshot()
  j.revoke_physical_key(phys1)
  ffi_custody_test_set_fail_post_rename_fsync(1)
  let mut fsync_dir_failed = false
  try {
    j.flush_to_sink(sink1)
  } catch {
    err =>
      fsync_dir_failed = err.error_code() ==
        @crypto_types.UnresolvedProviderOutcome
  }
  ffi_custody_test_set_fail_post_rename_fsync(0)
  assert_true(fsync_dir_failed)
  assert_true(sink1.is_fenced())
  // Stale write while fenced MUST fail closed!
  saved3.upsert_key_meta("k-stale-after-fsync-dir", phys2, 2L, false)
  let mut stale_after_dir_blocked = false
  try {
    saved3.flush_to_sink(sink1)
  } catch {
    err =>
      stale_after_dir_blocked = err.error_code() ==
        @crypto_types.UnresolvedProviderOutcome
  }
  assert_true(stale_after_dir_blocked)
  sink1.close()

  // Reopen recovers durable revocation from journal.v3 and heals `.anchor`
  let sink2 = FileJournalSink::open(dir)
  assert_false(sink2.is_fenced())
  let j2 = CustodyJournal::restore_from_sink(sink2, seed)
  assert_true(j2.is_physical_key_revoked(phys1))
  assert_eq(j2.revocation_count(), 1)

  // Crash Point 4: `anchorWrite` (`.anchor` commit fails AFTER `journal.v3` already renamed!)
  let saved4 = j2.clone_snapshot()
  j2.revoke_physical_key(phys2)
  ffi_custody_test_set_fail_anchor_write(1)
  let mut anchor_write_failed = false
  try {
    j2.flush_to_sink(sink2)
  } catch {
    err =>
      anchor_write_failed = err.error_code() ==
        @crypto_types.UnresolvedProviderOutcome
  }
  ffi_custody_test_set_fail_anchor_write(0)
  assert_true(anchor_write_failed)
  assert_true(sink2.is_fenced())
  // Stale pre-revocation write MUST be blocked while fenced!
  saved4.upsert_key_meta("k-stale-after-anchor-fail", phys2, 3L, false)
  let mut stale_after_anchor_blocked = false
  try {
    saved4.flush_to_sink(sink2)
  } catch {
    err =>
      stale_after_anchor_blocked = err.error_code() ==
        @crypto_types.UnresolvedProviderOutcome
  }
  assert_true(stale_after_anchor_blocked)
  sink2.close()

  // Reopen heals `.anchor` forward to match `journal.v3` with BOTH revocations intact!
  let sink3 = FileJournalSink::open(dir)
  assert_false(sink3.is_fenced())
  let j3 = CustodyJournal::restore_from_sink(sink3, seed)
  assert_true(j3.is_physical_key_revoked(phys1))
  assert_true(j3.is_physical_key_revoked(phys2))
  assert_eq(j3.revocation_count(), 2)
  let healed_ext = sink3.read_external_anchor().unwrap().unwrap()
  assert_eq(healed_ext.revocation_count, 2)
  assert_eq(healed_ext.seq_no, j3.sequence_u64())
  sink3.close()
  cleanup_test_custody_dir(dir)
}
