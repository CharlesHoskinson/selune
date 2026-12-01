// Native POSIX single-file crash-consistent FileJournalSink tests + Round-3 Probe CF:
// - Close + reopen blocks rollback (Probe A), fork (Probe C), re-init (Probe D), nonce reuse
// - Stale crash-interrupted `journal.v3.tmp.*` file cleaned up on reopen with zero data loss
// - Corrupt on-disk `journal.v3` causes `read_anchor()` and `open()` to return Err (never None)
// - Round-3 Probe CF: forging a descendant at `hw + 1` against unseeded native provider
//   (whose MAC key comes from OS `getrandom(32)`) is DENIED with `missing_journal_auth_seed` /
//   `journal_snapshot_hmac_mismatch`!

///|
#borrow(path)
extern "c" fn ffi_custody_cleanup_test_dir(path : Bytes, path_len : Int) -> Int = "custody_fs_cleanup_test_dir"

///|
fn cleanup_test_custody_dir(dir_path : String) -> Unit {
  let p = @utf8.encode(dir_path)
  let _ = ffi_custody_cleanup_test_dir(p, p.length())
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
    "prov-cf", "s", SoftwareSimulated, old_public_pepper,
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
      "prov-cf", "s", SoftwareSimulated, forged_bytes, sink,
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
