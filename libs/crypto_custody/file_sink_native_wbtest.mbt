// Native POSIX FileJournalSink durability, restart, rollback, fork, flock,
// and on-disk tamper detection tests (RB-17 Probe A / C / D on real filesystem).

///|
#borrow(path)
extern "c" fn ffi_custody_cleanup_test_dir(path : Bytes, path_len : Int) -> Int = "custody_fs_cleanup_test_dir"

///|
fn cleanup_test_custody_dir(dir_path : String) -> Unit {
  let p = @utf8.encode(dir_path)
  let _ = ffi_custody_cleanup_test_dir(p, p.length())
}

///|
test "native POSIX FileJournalSink: close+reopen restart blocks rollback (Probe A), fork (Probe C), re-init (Probe D), nonce reuse, concurrent flock, and disk tamper" {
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

  // Process 1: open real POSIX FileJournalSink, import key, capture s0, seal m1 under nonce N
  let sink1 = FileJournalSink::open(dir)
  // Concurrent flock from a second opener on the same live directory MUST fail!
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
  let anchor_after_m1 = sink1.read_anchor().unwrap()
  assert_true(anchor_after_m1.high_water_seq > seq0)
  // Simulate full process shutdown: close POSIX sink
  sink1.close()

  // Also build a forged-lineage fork from s0 on an independent in-memory sink (Probe C)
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

  // Process 2: reopen fresh FileJournalSink from the same directory on disk!
  let sink2 = FileJournalSink::open(dir)
  assert_eq(sink2.read_anchor(), Some(anchor_after_m1))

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

  // 2) Probe A rollback: importing pre-seal snapshot s0 against reopened disk sink MUST fail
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

  // 4) Legitimate restart from disk snapshot succeeds and rejects reusing nonce N (lower OR upper!)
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

  // 5) On-disk tamper detection: overwrite journal.snap with corrupted bytes -> reopen MUST fail closed!
  sink2.close()
  native_atomic_write(dir + "/journal.snap", b"tampered-on-disk")
  let mut tamper_detected = false
  try {
    let _ = FileJournalSink::open(dir)
  } catch {
    err => tamper_detected = err.error_code() == @crypto_types.InvalidProof
  }
  assert_true(tamper_detected)

  cleanup_test_custody_dir(dir)
}
