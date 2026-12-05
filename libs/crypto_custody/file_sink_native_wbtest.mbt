// Native POSIX single-file crash-consistent FileJournalSink tests + Round-3 Probe CF:
// - Close + reopen blocks rollback (Probe A), fork (Probe C), re-init (Probe D), nonce reuse
// - Stale crash-interrupted `journal.v3.tmp.*` file cleaned up on reopen with zero data loss
// - Corrupt on-disk `journal.v3` causes `read_anchor()` and `open()` to return Err (never None)
// - Round-3 Probe CF: forging a descendant at `hw + 1` against unseeded native provider
//   (whose MAC key comes from OS `getrandom(32)`) is DENIED with `missing_journal_auth_seed` /
//   `journal_snapshot_hmac_mismatch`!

///|
#borrow(path)
extern "c" fn wb_ffi_custody_file_size(path : Bytes, path_len : Int32) -> Int32 = "custody_fs_file_size"

///|
#borrow(path, out_buf)
extern "c" fn wb_ffi_custody_read_file(
  path : Bytes,
  path_len : Int32,
  out_buf : FixedArray[Byte],
  cap : Int32,
) -> Int32 = "custody_fs_read_file"

///|
#borrow(path, data)
extern "c" fn wb_ffi_custody_atomic_write(
  path : Bytes,
  path_len : Int32,
  data : Bytes,
  data_len : Int32,
) -> Int32 = "custody_fs_atomic_write"

///|
#borrow(path)
extern "c" fn wb_libc_chmod(path : Bytes, mode : UInt32) -> Int32 = "chmod"

///|
fn wbtest_chmod(path : String, mode : UInt32) -> Int32 {
  let cstr = @utf8.encode(path + "\u{0000}")
  wb_libc_chmod(cstr, mode)
}

///|
fn native_read_all_opt(path : String) -> Bytes? raise CustodyError {
  let pbytes = @utf8.encode(path)
  let sz = wb_ffi_custody_file_size(pbytes, pbytes.length())
  if sz == CUSTODY_FS_ERR_NOT_FOUND {
    return None
  }
  if sz < 0 {
    raise CustodyError::sink_failure("file_size_failed_or_symlink:" + path)
  }
  if sz == 0 {
    return Some(b"")
  }
  let buf : FixedArray[Byte] = FixedArray::make(sz, b'\x00')
  let n = wb_ffi_custody_read_file(pbytes, pbytes.length(), buf, sz)
  if n != sz {
    raise CustodyError::sink_failure("file_read_short_or_failed:" + path)
  }
  Some(Bytes::from_array(buf))
}

///|
fn native_atomic_write(path : String, data : Bytes) -> Unit raise CustodyError {
  let pbytes = @utf8.encode(path)
  let rc = wb_ffi_custody_atomic_write(
    pbytes,
    pbytes.length(),
    data,
    data.length(),
  )
  if rc == CUSTODY_FS_ERR_AMBIGUOUS {
    raise CustodyError::sink_failure(
      "ambiguous_post_rename_sync_failure:" + path,
    )
  }
  if rc != CUSTODY_FS_OK {
    raise CustodyError::sink_failure("atomic_write_pre_rename_failed:" + path)
  }
}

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
extern "c" fn ffi_custody_test_set_fail_wal_short_write(count : Int32) -> Unit = "custody_fs_test_set_fail_wal_short_write"

///|
extern "c" fn ffi_custody_test_set_fail_wal_rollback_ftruncate(
  count : Int32,
) -> Unit = "custody_fs_test_set_fail_wal_rollback_ftruncate"

///|
extern "c" fn ffi_custody_test_set_fail_wal_rollback_fdatasync(
  count : Int32,
) -> Unit = "custody_fs_test_set_fail_wal_rollback_fdatasync"

///|
extern "c" fn ffi_custody_test_set_fail_wal_rollback_verify(
  count : Int32,
) -> Unit = "custody_fs_test_set_fail_wal_rollback_verify"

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
#borrow(old_path, new_path)
extern "c" fn ffi_custody_test_rename_path(
  old_path : Bytes,
  old_path_len : Int32,
  new_path : Bytes,
  new_path_len : Int32,
) -> Int32 = "custody_fs_test_rename_path"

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
  let saved_pre_revoke = j.fork_detached_copy_for_test()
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
  let saved3 = j.fork_detached_copy_for_test()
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
  let saved4 = j2.fork_detached_copy_for_test()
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

///|
fn wb_wal_nonce_hex(idx : Int) -> String {
  sha256_digest32(@utf8.encode("r8-wal-nonce-" + idx.to_string())).to_hex()
}

///|
fn wb_wal_digest(label : String, idx : Int) -> @crypto_types.Digest32 {
  sha256_digest32(@utf8.encode(label + "-" + idx.to_string()))
}

///|
/// R8-WAL-01: O(1) append-only binary WAL (`wal.v3`) durability, verified anchor cache,
/// live snapshot decode parity, clean shutdown `.anchor` pinning, and automatic periodic
/// compaction across `WAL_COMPACT_INTERVAL` (256 records).
test "R8 native POSIX WAL: append durability, live decode parity, clean close anchor pin, and 256-record periodic compaction" {
  let dir = "/tmp/selune-v030-custody-r8-wal-compact"
  cleanup_test_custody_dir(dir)
  let seed = wb_seed(b'\x81')
  let phys = compute_key_material_fingerprint(
    @utf8.encode("R8_WAL_COMPACTION_KEY_MATERIAL32"),
  ).to_hex()
  let pub_hex = "031b84c5567b126440995d3ed5aaba0565d71e1834604819ff9c17f5e9d5dd078f"

  let sink1 = FileJournalSink::open(dir)
  let j1 = CustodyJournal::new_with_seed(seed)
  j1.upsert_key_meta_with_binding(
    "wal-k1",
    phys,
    1L,
    false,
    curve=Some("secp256k1"),
    public_key_hex=Some(pub_hex),
    allow_prehashed=Some(true),
  )
  j1.flush_to_sink(sink1)
  // Initial checkpoint creates journal.v3 + .anchor with no wal.v3 yet
  assert_true(native_read_all_opt(dir + "/journal.v3") is Some(_))
  assert_true(native_read_all_opt(dir + "/journal.v3.anchor") is Some(_))
  assert_true(native_read_all_opt(dir + "/wal.v3") is None)

  // Run 40 signing cycles (80 WAL flushes: record_pending + mark_resolved)
  for i = 0; i < 40; i = i + 1 {
    let rid = "wal-req-" + i.to_string()
    let idig = wb_wal_digest("wal-intent", i)
    let odig = wb_wal_digest("wal-out", i)
    let nhex = wb_wal_nonce_hex(i)
    j1.record_pending(
      { request_id: rid, intent_digest: idig, key_id: "wal-k1", key_epoch: 1L },
      @crypto_types.Sign,
      Some({ key_id: "wal-k1", key_epoch: 1L, nonce_hex: nhex }),
      phys,
      1L,
      "ecdsa-custody-signer",
    )
    j1.flush_to_sink(sink1, key_id="wal-k1", request_id=rid)
    let _ = j1.mark_resolved(rid, odig)
    j1.flush_to_sink(sink1, key_id="wal-k1", request_id=rid)
  }
  // wal.v3 MUST be present and non-empty; live snapshot MUST decode with all 40 entries
  let wal_raw_40 = native_read_all_opt(dir + "/wal.v3").unwrap()
  assert_true(wal_raw_40.length() > 0)
  let live_snap = sink1.latest_snapshot().unwrap()
  let live_anchor = sink1.read_anchor().unwrap().unwrap()
  assert_eq(live_anchor.high_water_seq, j1.sequence_u64())
  assert_eq(live_anchor.last_snapshot_digest, sha256_digest32(live_snap))
  assert_eq(live_anchor.last_snapshot_digest, sha256_digest32(j1.export_framed_bytes()))
  let live_dec = CustodyJournal::import_framed_bytes(live_snap, seed)
  assert_eq(live_dec.entry_count(), 40)
  assert_eq(live_dec.sequence_u64(), j1.sequence_u64())

  // Clean close pins `.anchor` to exact WAL tip
  sink1.close()
  let sink2 = FileJournalSink::open(dir)
  let ext_after_close = sink2.read_external_anchor().unwrap().unwrap()
  assert_eq(ext_after_close.seq_no, j1.sequence_u64())
  assert_eq(ext_after_close.chain_head_sha256, live_anchor.last_snapshot_digest)

  let j2 = CustodyJournal::restore_from_sink(sink2, seed)
  assert_eq(j2.entry_count(), 40)
  assert_eq(j2.sequence_u64(), j1.sequence_u64())
  // Duplicate nonce reuse from WAL-recovered history MUST fail closed
  let mut dup_denied = false
  try {
    j2.record_pending(
      {
        request_id: "wal-dup-0",
        intent_digest: wb_wal_digest("wal-dup", 0),
        key_id: "wal-k1",
        key_epoch: 1L,
      },
      @crypto_types.Sign,
      Some({ key_id: "wal-k1", key_epoch: 1L, nonce_hex: wb_wal_nonce_hex(0) }),
      phys,
      1L,
      "ecdsa-custody-signer",
    )
  } catch {
    err => dup_denied = err.error_code() == @crypto_types.NonceAlreadyReserved
  }
  assert_true(dup_denied)

  // Continue for 110 more signing cycles (220 flushes -> total 300 > 256 WAL_COMPACT_INTERVAL)
  for i = 40; i < 150; i = i + 1 {
    let rid = "wal-req-" + i.to_string()
    let idig = wb_wal_digest("wal-intent", i)
    let odig = wb_wal_digest("wal-out", i)
    let nhex = wb_wal_nonce_hex(i)
    j2.record_pending(
      { request_id: rid, intent_digest: idig, key_id: "wal-k1", key_epoch: 1L },
      @crypto_types.Sign,
      Some({ key_id: "wal-k1", key_epoch: 1L, nonce_hex: nhex }),
      phys,
      1L,
      "ecdsa-custody-signer",
    )
    j2.flush_to_sink(sink2, key_id="wal-k1", request_id=rid)
    let _ = j2.mark_resolved(rid, odig)
    j2.flush_to_sink(sink2, key_id="wal-k1", request_id=rid)
  }
  // Compaction at record 256 rotated journal.v3 + .anchor forward (well above seq 1)
  let ext_post_compact = sink2.read_external_anchor().unwrap().unwrap()
  assert_true(ext_post_compact.seq_no > live_anchor.high_water_seq)
  let expected_final_seq = j2.sequence_u64()
  sink2.close()

  // Cold reopen after periodic compaction recovers all 150 records + nonces bit-for-bit
  let sink3 = FileJournalSink::open(dir)
  let j3 = CustodyJournal::restore_from_sink(sink3, seed)
  assert_eq(j3.entry_count(), 150)
  assert_eq(j3.reserved_nonce_count(), 150)
  assert_eq(j3.sequence_u64(), expected_final_seq)
  let r149 = j3.lookup_request("wal-req-149").unwrap()
  assert_eq(r149.outcome, @crypto_types.Resolved(wb_wal_digest("wal-out", 149)))
  sink3.close()
  cleanup_test_custody_dir(dir)
}

///|
/// R8-WAL-02: Crash recovery on WAL (`Pending` promoted to `Unresolved`), crash before `.anchor`
/// sync (healed after HMAC verification), and crash between compaction rename and `unlink(wal.v3)`.
test "R8 native POSIX WAL: mid-sign crash recovery, unpinned-anchor heal, and superseded wal.v3 cleanup" {
  let dir = "/tmp/selune-v030-custody-r8-wal-crash"
  cleanup_test_custody_dir(dir)
  let seed = wb_seed(b'\x82')
  let phys = compute_key_material_fingerprint(
    @utf8.encode("R8_WAL_CRASH_RECOVER_KEY_MAT_32B"),
  ).to_hex()

  let sink1 = FileJournalSink::open(dir)
  let j1 = CustodyJournal::new_with_seed(seed)
  j1.upsert_key_meta("crash-k1", phys, 1L, false)
  j1.flush_to_sink(sink1)
  let base_journal_file = native_read_all_opt(dir + "/journal.v3").unwrap()
  let base_anchor_file = native_read_all_opt(dir + "/journal.v3.anchor").unwrap()

  // Commit 2 resolved cycles to WAL
  for i = 0; i < 2; i = i + 1 {
    let rid = "cr-req-" + i.to_string()
    j1.record_pending(
      {
        request_id: rid,
        intent_digest: wb_wal_digest("cr-int", i),
        key_id: "crash-k1",
        key_epoch: 1L,
      },
      @crypto_types.Sign,
      Some({ key_id: "crash-k1", key_epoch: 1L, nonce_hex: wb_wal_nonce_hex(100 + i) }),
      phys,
      1L,
      "ecdsa-custody-signer",
    )
    j1.flush_to_sink(sink1)
    let _ = j1.mark_resolved(rid, wb_wal_digest("cr-out", i))
    j1.flush_to_sink(sink1)
  }
  let wal_resolved_only = native_read_all_opt(dir + "/wal.v3").unwrap()
  let seq_after_resolved = j1.sequence_u64()

  // Now commit a Pending reservation to WAL (simulate SIGKILL before mark_resolved!)
  j1.record_pending(
    {
      request_id: "cr-req-inflight",
      intent_digest: wb_wal_digest("cr-int", 99),
      key_id: "crash-k1",
      key_epoch: 1L,
    },
    @crypto_types.Sign,
    Some({ key_id: "crash-k1", key_epoch: 1L, nonce_hex: wb_wal_nonce_hex(199) }),
    phys,
    1L,
    "ecdsa-custody-signer",
  )
  j1.flush_to_sink(sink1)
  let wal_with_pending = native_read_all_opt(dir + "/wal.v3").unwrap()
  let seq_with_pending = j1.sequence_u64()
  sink1.close()

  // Case A: Simulate abrupt crash right after WAL Pending flush (anchor still at base_anchor_file)
  native_atomic_write(dir + "/journal.v3", base_journal_file)
  native_atomic_write(dir + "/journal.v3.anchor", base_anchor_file)
  native_atomic_write(dir + "/wal.v3", wal_with_pending)
  let sink_a = FileJournalSink::open(dir)
  assert_eq(sink_a.read_anchor().unwrap().unwrap().high_water_seq, seq_with_pending)
  assert_eq(sink_a.read_external_anchor().unwrap().unwrap().seq_no, 1UL)
  let j_a = CustodyJournal::restore_from_sink(sink_a, seed)
  assert_eq(j_a.unresolved_count(), 1)
  let inflight_rec = j_a.lookup_request("cr-req-inflight").unwrap()
  assert_eq(
    inflight_rec.outcome,
    @crypto_types.Unresolved("crash_recovered_pending"),
  )
  // Promoting pending flushed a full checkpoint -> wal.v3 unlinked & `.anchor` synced!
  assert_true(native_read_all_opt(dir + "/wal.v3") is None)
  assert_eq(sink_a.read_external_anchor().unwrap().unwrap().seq_no, j_a.sequence_u64())
  sink_a.close()

  // Case B: Simulate crash after WAL resolved flushes (zero pending, anchor still at base)
  native_atomic_write(dir + "/journal.v3", base_journal_file)
  native_atomic_write(dir + "/journal.v3.anchor", base_anchor_file)
  native_atomic_write(dir + "/wal.v3", wal_resolved_only)
  let sink_b = FileJournalSink::open(dir)
  assert_eq(sink_b.read_external_anchor().unwrap().unwrap().seq_no, 1UL)
  let j_b = CustodyJournal::restore_from_sink(sink_b, seed)
  assert_eq(j_b.sequence_u64(), seq_after_resolved)
  assert_eq(j_b.unresolved_count(), 0)
  // Authenticated restore healed external `.anchor` forward to seq_after_resolved!
  assert_eq(
    sink_b.read_external_anchor().unwrap().unwrap().seq_no,
    seq_after_resolved,
  )

  // Case C: Revoke key (triggers immediate full checkpoint + unlink of wal.v3), then
  //         drop the superseded `wal_resolved_only` back on disk to simulate crash
  //         between compaction rename and unlink(wal.v3).
  j_b.revoke_physical_key(phys)
  j_b.flush_to_sink(sink_b)
  assert_true(native_read_all_opt(dir + "/wal.v3") is None)
  let post_revoke_seq = j_b.sequence_u64()
  sink_b.close()

  native_atomic_write(dir + "/wal.v3", wal_resolved_only)
  let sink_c = FileJournalSink::open(dir)
  // R1-04: Superseded WAL stays on disk until AFTER keyed authentication in restore_from_sink!
  assert_true(native_read_all_opt(dir + "/wal.v3") is Some(_))
  let j_c = CustodyJournal::restore_from_sink(sink_c, seed)
  assert_true(native_read_all_opt(dir + "/wal.v3") is None)
  assert_eq(j_c.sequence_u64(), post_revoke_seq)
  assert_true(j_c.is_physical_key_revoked(phys))
  sink_c.close()
  cleanup_test_custody_dir(dir)
}

///|
/// R8-WAL-03: Adversarial WAL tampering, truncation, deletion, live stat-cache invalidation,
/// forged-HMAC rejection, orphan WAL rejection, and WAL fault-injection crash matrix.
test "R8 native POSIX WAL: tamper, truncation, rollback, forged HMAC, live cache invalidation, and WAL crash faults" {
  let dir = "/tmp/selune-v030-custody-r8-wal-tamper"
  cleanup_test_custody_dir(dir)
  let seed = wb_seed(b'\x83')
  let wrong_seed = wb_seed(b'\xEE')
  let phys = compute_key_material_fingerprint(
    @utf8.encode("R8_WAL_TAMPER_TEST_KEY_MATERIAL3"),
  ).to_hex()

  let sink1 = FileJournalSink::open(dir)
  let j1 = CustodyJournal::new_with_seed(seed)
  j1.upsert_key_meta("tamp-k1", phys, 1L, false)
  j1.flush_to_sink(sink1)
  let seq_base = j1.sequence_u64()

  // Fault 1: pre-commit write failure on 1st WAL append -> sink NOT fenced, no empty wal.v3!
  let saved_f1 = j1.clone_snapshot()
  j1.record_pending(
    {
      request_id: "f1-req",
      intent_digest: wb_wal_digest("f1", 1),
      key_id: "tamp-k1",
      key_epoch: 1L,
    },
    @crypto_types.Sign,
    Some({ key_id: "tamp-k1", key_epoch: 1L, nonce_hex: wb_wal_nonce_hex(301) }),
    phys,
    1L,
    "ecdsa-custody-signer",
  )
  ffi_custody_test_set_fail_pre_rename_write(1)
  let mut f1_err = false
  try {
    j1.flush_to_sink(sink1)
  } catch {
    err => f1_err = err.error_code() == @crypto_types.UnresolvedProviderOutcome
  }
  ffi_custody_test_set_fail_pre_rename_write(0)
  assert_true(f1_err)
  assert_false(sink1.is_fenced())
  assert_true(native_read_all_opt(dir + "/wal.v3") is None)
  assert_eq(sink1.read_anchor().unwrap().unwrap().high_water_seq, seq_base)
  j1.restore_snapshot(saved_f1)

  // Fault 2: file fsync failure on 1st WAL append -> ftruncate + unlink, sink NOT fenced!
  let saved_f2 = j1.clone_snapshot()
  j1.record_pending(
    {
      request_id: "f2-req",
      intent_digest: wb_wal_digest("f2", 2),
      key_id: "tamp-k1",
      key_epoch: 1L,
    },
    @crypto_types.Sign,
    Some({ key_id: "tamp-k1", key_epoch: 1L, nonce_hex: wb_wal_nonce_hex(302) }),
    phys,
    1L,
    "ecdsa-custody-signer",
  )
  ffi_custody_test_set_fail_file_fsync(1)
  let mut f2_err = false
  try {
    j1.flush_to_sink(sink1)
  } catch {
    err => f2_err = err.error_code() == @crypto_types.UnresolvedProviderOutcome
  }
  ffi_custody_test_set_fail_file_fsync(0)
  assert_true(f2_err)
  assert_false(sink1.is_fenced())
  assert_true(native_read_all_opt(dir + "/wal.v3") is None)
  assert_eq(sink1.read_anchor().unwrap().unwrap().high_water_seq, seq_base)
  j1.restore_snapshot(saved_f2)

  // Normal WAL append succeeds cleanly!
  j1.record_pending(
    {
      request_id: "ok-req-1",
      intent_digest: wb_wal_digest("ok", 1),
      key_id: "tamp-k1",
      key_epoch: 1L,
    },
    @crypto_types.Sign,
    Some({ key_id: "tamp-k1", key_epoch: 1L, nonce_hex: wb_wal_nonce_hex(303) }),
    phys,
    1L,
    "ecdsa-custody-signer",
  )
  j1.flush_to_sink(sink1)
  let _ = j1.mark_resolved("ok-req-1", wb_wal_digest("ok-out", 1))
  j1.flush_to_sink(sink1)
  let good_wal = native_read_all_opt(dir + "/wal.v3").unwrap()
  let good_journal = native_read_all_opt(dir + "/journal.v3").unwrap()
  let seq_after_ok = j1.sequence_u64()

  // Live attack A: bit-flip in `wal.v3` while sink1 is LIVE -> stat cache invalidates & fails closed!
  let flipped_arr : FixedArray[Byte] = bytes_to_fixed(good_wal)
  flipped_arr[flipped_arr.length() - 1] = (flipped_arr[flipped_arr.length() - 1].to_int() ^ 0xFF).to_byte()
  native_atomic_write(dir + "/wal.v3", Bytes::from_array(flipped_arr))
  assert_true(sink1.read_anchor() is Err(_))

  // Live attack B: delete `wal.v3` while sink1 is LIVE (`.anchor` still at seq_base) -> rejected!
  remove_test_custody_file(dir + "/wal.v3")
  let mut live_del_rejected = false
  match sink1.read_anchor() {
    Err(err) => live_del_rejected = err.error_code() == @crypto_types.StaleTicket
    _ => ()
  }
  assert_true(live_del_rejected)

  // Restore valid WAL, then test Fault 3: ambiguous post-sync failure on WAL -> sink FENCED!
  native_atomic_write(dir + "/wal.v3", good_wal)
  assert_eq(sink1.read_anchor().unwrap().unwrap().high_water_seq, seq_after_ok)
  let saved_f3 = j1.fork_detached_copy_for_test()
  j1.record_pending(
    {
      request_id: "f3-req",
      intent_digest: wb_wal_digest("f3", 3),
      key_id: "tamp-k1",
      key_epoch: 1L,
    },
    @crypto_types.Sign,
    Some({ key_id: "tamp-k1", key_epoch: 1L, nonce_hex: wb_wal_nonce_hex(304) }),
    phys,
    1L,
    "ecdsa-custody-signer",
  )
  ffi_custody_test_set_fail_post_rename_fsync(1)
  let mut f3_err = false
  try {
    j1.flush_to_sink(sink1)
  } catch {
    err => f3_err = err.error_code() == @crypto_types.UnresolvedProviderOutcome
  }
  ffi_custody_test_set_fail_post_rename_fsync(0)
  assert_true(f3_err)
  assert_true(sink1.is_fenced())
  // Stale write blocked while fenced
  let mut fenced_blocked = false
  try {
    saved_f3.flush_to_sink(sink1)
  } catch {
    err =>
      fenced_blocked = err.error_code() == @crypto_types.UnresolvedProviderOutcome
  }
  assert_true(fenced_blocked)
  sink1.close()

  // Cold reopen recovers the fdatasync-committed WAL record (`f3-req` promoted to Unresolved)!
  let sink2 = FileJournalSink::open(dir)
  let j2 = CustodyJournal::restore_from_sink(sink2, seed)
  assert_eq(j2.unresolved_count(), 1)
  assert_true(j2.lookup_request("f3-req") is Some(_))
  // Add one more WAL record and close cleanly so `.anchor` pins the WAL tip!
  j2.record_pending(
    {
      request_id: "ok-req-2",
      intent_digest: wb_wal_digest("ok", 2),
      key_id: "tamp-k1",
      key_epoch: 1L,
    },
    @crypto_types.Sign,
    Some({ key_id: "tamp-k1", key_epoch: 1L, nonce_hex: wb_wal_nonce_hex(305) }),
    phys,
    1L,
    "ecdsa-custody-signer",
  )
  j2.flush_to_sink(sink2)
  let pinned_wal = native_read_all_opt(dir + "/wal.v3").unwrap()
  let pinned_anchor = native_read_all_opt(dir + "/journal.v3.anchor").unwrap()
  sink2.close()
  let pinned_anchor_after_close = native_read_all_opt(dir + "/journal.v3.anchor").unwrap()
  let _ = pinned_anchor

  // Cold attack 1: delete `wal.v3` after clean close -> rollback detected against `.anchor`!
  remove_test_custody_file(dir + "/wal.v3")
  let mut post_close_del_rejected = false
  try {
    let _ = FileJournalSink::open(dir)
  } catch {
    err => post_close_del_rejected = err.error_code() == @crypto_types.StaleTicket
  }
  assert_true(post_close_del_rejected)

  // Cold attack 2: 0-byte truncated `wal.v3` -> rejected fail-closed!
  native_atomic_write(dir + "/wal.v3", b"")
  let mut empty_wal_rejected = false
  try {
    let _ = FileJournalSink::open(dir)
  } catch {
    err => empty_wal_rejected = err.error_code() == @crypto_types.StaleTicket
  }
  assert_true(empty_wal_rejected)

  // Cold attack 3: mid-record truncated `wal.v3` -> rejected fail-closed!
  let half_wal = bytes_slice_copy(pinned_wal, 0, pinned_wal.length() / 2)
  native_atomic_write(dir + "/wal.v3", half_wal)
  let mut trunc_wal_rejected = false
  try {
    let _ = FileJournalSink::open(dir)
  } catch {
    err => trunc_wal_rejected = err.error_code() == @crypto_types.InvalidEncoding
  }
  assert_true(trunc_wal_rejected)

  // Cold attack 4: trailing garbage appended to valid `wal.v3` -> rejected fail-closed!
  native_atomic_write(
    dir + "/wal.v3",
    concat_chunks([pinned_wal, b"trailing-garbage"]),
  )
  let mut trail_wal_rejected = false
  try {
    let _ = FileJournalSink::open(dir)
  } catch {
    err => trail_wal_rejected = err.error_code() == @crypto_types.InvalidEncoding
  }
  assert_true(trail_wal_rejected)

  // Cold attack 5: forged WAL record (valid SHA-256 & chain link, WRONG HMAC key!) ->
  //                restore_from_sink MUST reject with `InvalidProof: wal_record_hmac_mismatch`!
  let base_snap_j = CustodyJournal::import_framed_bytes(
    parse_journal_file_v3_internal(good_journal, true).snapshot_bytes,
    seed,
  )
  let base_snap_bytes = base_snap_j.export_framed_bytes()
  let base_dig = sha256_digest32(base_snap_bytes)
  let wrong_key = derive_standalone_journal_auth_key(wrong_seed)
  let (w_in, w_out) = build_hmac_base_states(
    wrong_key,
    @utf8.encode("selune:custody:wal-mac:v3:"),
  )
  let forged_wal = encode_wal_record_fast(
    digest32_from_hex(base_snap_j.lineage_id()).unwrap().to_bytes(),
    w_in,
    w_out,
    base_snap_j.sequence_u64() + 1UL,
    base_snap_j.revocation_count(),
    base_dig,
    [
      WalOpRecordPending(
        {
          request_id: "forged-req",
          intent_digest: wb_wal_digest("forged", 1),
          key_id: "tamp-k1",
          key_epoch: 1L,
        },
        @crypto_types.Sign,
        None,
        phys,
        1L,
        "ecdsa-custody-signer",
      ),
    ],
  )
  zeroize_fixed(wrong_key)
  let forged_dir = "/tmp/selune-v030-custody-r8-wal-forged"
  cleanup_test_custody_dir(forged_dir)
  let fs0 = FileJournalSink::open(forged_dir)
  assert_true(
    DurableJournalSink::persist_snapshot(
      fs0,
      base_snap_bytes,
      base_snap_j.sequence_u64(),
    )
      is Ok(_),
  )
  fs0.close()
  native_atomic_write(forged_dir + "/wal.v3", forged_wal)
  let fs1 = FileJournalSink::open(forged_dir)
  let mut forged_hmac_rejected = false
  try {
    let _ = CustodyJournal::restore_from_sink(fs1, seed)
  } catch {
    CustodyRejected(code~, reason~, ..) =>
      forged_hmac_rejected = code == @crypto_types.InvalidProof &&
        reason == "wal_record_hmac_mismatch"
    _ => ()
  }
  assert_true(forged_hmac_rejected)
  fs1.close()

  // Cold attack 6: orphan `wal.v3` in empty directory -> fails closed!
  let orphan_dir = "/tmp/selune-v030-custody-r8-wal-orphan"
  cleanup_test_custody_dir(orphan_dir)
  let os0 = FileJournalSink::open(orphan_dir)
  os0.close()
  native_atomic_write(orphan_dir + "/wal.v3", pinned_wal)
  let mut orphan_rejected = false
  try {
    let _ = FileJournalSink::open(orphan_dir)
  } catch {
    err => orphan_rejected = err.error_code() == @crypto_types.StaleTicket
  }
  assert_true(orphan_rejected)

  // Restore valid state in `dir` and confirm recovery still passes cleanly
  native_atomic_write(dir + "/journal.v3.anchor", pinned_anchor_after_close)
  native_atomic_write(dir + "/wal.v3", pinned_wal)
  let sink_ok = FileJournalSink::open(dir)
  let j_ok = CustodyJournal::restore_from_sink(sink_ok, seed)
  assert_true(j_ok.lookup_request("ok-req-2") is Some(_))
  sink_ok.close()

  cleanup_test_custody_dir(orphan_dir)
  cleanup_test_custody_dir(forged_dir)
  cleanup_test_custody_dir(dir)
}

///|
/// Simulates an abrupt process termination (`SIGKILL`): drops `wal_fd` and releases
/// the OS `flock` WITHOUT calling `FileJournalSink::close()`, so no shutdown-only
/// anchor synchronization occurs.
fn wb_simulate_unclean_stop(sink : FileJournalSink) -> Unit {
  if sink.wal_fd >= 0 {
    let _ = ffi_custody_wal_close(sink.wal_fd)
    sink.wal_fd = -1
  }
  if sink.lock_fd >= 0 {
    let _ = ffi_custody_release_flock(sink.lock_fd)
    sink.lock_fd = -1
  }
  sink.closed = true
}

///|
/// R1-H1 (a & b): Durable WAL appends MUST advance the separate external anti-rollback
/// `.anchor` file BEFORE `persist_wal_record` returns `Ok(())`. Even after an immediate
/// unclean stop (no `close()`), restoring pre-reservation OR pre-resolution journal+WAL
/// files while keeping the separate external anchor MUST be rejected fail-closed.
test "R1-H1 native POSIX WAL: external anchor synced immediately before signature release defeats SIGKILL journal-only rollback" {
  let dir_a = "/tmp/selune-v030-custody-r1h1-res-journal"
  let anc_dir_a = "/tmp/selune-v030-custody-r1h1-res-anchor"
  let anchor_path_a = anc_dir_a + "/external.anchor"
  cleanup_test_custody_dir(dir_a)
  cleanup_test_custody_dir(anc_dir_a)

  let seed = wb_seed(b'\x91')
  let phys = compute_key_material_fingerprint(
    @utf8.encode("R1_H1_EXTERNAL_ANCHOR_SYNC_KEY32"),
  ).to_hex()

  // (a) Journal-only rollback after Pending reservation + immediate unclean stop
  let sink1 = FileJournalSink::open_with_anchor_path(dir_a, anchor_path_a)
  let j1 = CustodyJournal::new_with_seed(seed)
  j1.upsert_key_meta("r1h1-k1", phys, 1L, false)
  j1.flush_to_sink(sink1)
  let pre_res_journal = native_read_all_opt(dir_a + "/journal.v3").unwrap()
  assert_true(native_read_all_opt(dir_a + "/wal.v3") is None)
  assert_eq(sink1.read_external_anchor().unwrap().unwrap().seq_no, 1UL)

  j1.record_pending(
    {
      request_id: "r1h1-res-1",
      intent_digest: wb_wal_digest("r1h1-int", 1),
      key_id: "r1h1-k1",
      key_epoch: 1L,
    },
    @crypto_types.Sign,
    Some({ key_id: "r1h1-k1", key_epoch: 1L, nonce_hex: wb_wal_nonce_hex(501) }),
    phys,
    1L,
    "ecdsa-custody-signer",
  )
  j1.flush_to_sink(sink1, key_id="r1h1-k1", request_id="r1h1-res-1")
  let seq_after_res = j1.sequence_u64()
  let post_res_wal = native_read_all_opt(dir_a + "/wal.v3").unwrap()
  // External anchor MUST already be durably synced on disk BEFORE any `close()` AND cache stays warm!
  assert_true(sink1.cache.valid)
  let on_disk_ext_res = parse_external_anchor_v1(
    native_read_all_opt(anchor_path_a).unwrap(),
  )
  assert_eq(on_disk_ext_res.seq_no, seq_after_res)
  assert_eq(
    sink1.read_external_anchor().unwrap().unwrap().seq_no,
    seq_after_res,
  )

  // Abrupt SIGKILL stop (NO `close()`) + journal-only rollback (pre-reservation journal, no wal.v3)
  wb_simulate_unclean_stop(sink1)
  native_atomic_write(dir_a + "/journal.v3", pre_res_journal)
  remove_test_custody_file(dir_a + "/wal.v3")
  let mut res_rollback_rejected = false
  try {
    let _ = FileJournalSink::open_with_anchor_path(dir_a, anchor_path_a)
  } catch {
    CustodyRejected(code~, reason~, ..) =>
      res_rollback_rejected = code == @crypto_types.StaleTicket &&
        reason == "journal_rollback_detected_against_external_anchor"
    _ => ()
  }
  assert_true(res_rollback_rejected)

  // (b) Journal-only rollback after resolution commit + immediate unclean stop
  // Restore post-reservation WAL so the chain is valid again, reopen, and commit resolution
  native_atomic_write(dir_a + "/wal.v3", post_res_wal)
  let sink2 = FileJournalSink::open_with_anchor_path(dir_a, anchor_path_a)
  let j2 = CustodyJournal::restore_from_sink(sink2, seed)
  // Pending reservation promoted to Unresolved; run a fresh reservation + resolution cycle on WAL
  j2.record_pending(
    {
      request_id: "r1h1-res-2",
      intent_digest: wb_wal_digest("r1h1-int", 2),
      key_id: "r1h1-k1",
      key_epoch: 1L,
    },
    @crypto_types.Sign,
    Some({ key_id: "r1h1-k1", key_epoch: 1L, nonce_hex: wb_wal_nonce_hex(502) }),
    phys,
    1L,
    "ecdsa-custody-signer",
  )
  j2.flush_to_sink(sink2, key_id="r1h1-k1", request_id="r1h1-res-2")
  let pre_resolve_journal = native_read_all_opt(dir_a + "/journal.v3").unwrap()
  let pre_resolve_wal = native_read_all_opt(dir_a + "/wal.v3").unwrap()
  let seq_pre_resolve = j2.sequence_u64()

  let _ = j2.mark_resolved("r1h1-res-2", wb_wal_digest("r1h1-out", 2))
  j2.flush_to_sink(sink2, key_id="r1h1-k1", request_id="r1h1-res-2")
  let seq_after_resolve = j2.sequence_u64()
  let post_resolve_wal = native_read_all_opt(dir_a + "/wal.v3").unwrap()
  assert_true(seq_after_resolve > seq_pre_resolve)
  assert_true(sink2.cache.valid)
  let on_disk_ext_resolved = parse_external_anchor_v1(
    native_read_all_opt(anchor_path_a).unwrap(),
  )
  assert_eq(on_disk_ext_resolved.seq_no, seq_after_resolve)

  // Abrupt SIGKILL stop (NO `close()`) + journal-only rollback to pre-resolution WAL
  wb_simulate_unclean_stop(sink2)
  native_atomic_write(dir_a + "/journal.v3", pre_resolve_journal)
  native_atomic_write(dir_a + "/wal.v3", pre_resolve_wal)
  let mut resolve_rollback_rejected = false
  try {
    let _ = FileJournalSink::open_with_anchor_path(dir_a, anchor_path_a)
  } catch {
    CustodyRejected(code~, reason~, ..) =>
      resolve_rollback_rejected = code == @crypto_types.StaleTicket &&
        reason == "journal_rollback_detected_against_external_anchor"
    _ => ()
  }
  assert_true(resolve_rollback_rejected)

  // Restoring genuine post-resolution WAL recovers cleanly; tampering before `close()` fences sink!
  native_atomic_write(dir_a + "/wal.v3", post_resolve_wal)
  let sink3 = FileJournalSink::open_with_anchor_path(dir_a, anchor_path_a)
  let j3 = CustodyJournal::restore_from_sink(sink3, seed)
  assert_eq(j3.sequence_u64(), seq_after_resolve)
  assert_eq(
    j3.lookup_request("r1h1-res-2").unwrap().outcome,
    @crypto_types.Resolved(wb_wal_digest("r1h1-out", 2)),
  )
  // Trigger a WAL append in sink3, then externally roll back `.anchor` before `close()` ->
  // `close()` MUST NOT silently discard the mismatch (must record fenced_reason)!
  j3.record_pending(
    {
      request_id: "r1h1-res-3",
      intent_digest: wb_wal_digest("r1h1-int", 3),
      key_id: "r1h1-k1",
      key_epoch: 1L,
    },
    @crypto_types.Sign,
    Some({ key_id: "r1h1-k1", key_epoch: 1L, nonce_hex: wb_wal_nonce_hex(503) }),
    phys,
    1L,
    "ecdsa-custody-signer",
  )
  j3.flush_to_sink(sink3, key_id="r1h1-k1", request_id="r1h1-res-3")
  native_atomic_write(anchor_path_a, format_external_anchor_v1(on_disk_ext_res))
  sink3.close()
  assert_true(sink3.is_fenced())
  assert_eq(sink3.fenced_reason(), Some("close_anchor_stat_mismatch"))

  cleanup_test_custody_dir(dir_a)
  cleanup_test_custody_dir(anc_dir_a)
}

///|
/// R1-H1 (c): Injected external anchor write failure during `persist_wal_record`
/// (on BOTH reservation and resolution WAL appends) MUST fail closed: sink fenced,
/// live accepted tip and external anchor NOT advanced, signature NOT released,
/// subsequent writes blocked, and cold recovery preserves the durable WAL record.
test "R1-H1 native POSIX WAL: anchor write failure during persist_wal_record fences sink and blocks signature release" {
  let dir = "/tmp/selune-v030-custody-r1h1-anchor-fail"
  let anc_dir = "/tmp/selune-v030-custody-r1h1-anchor-fail-ext"
  let anchor_path = anc_dir + "/external.anchor"
  cleanup_test_custody_dir(dir)
  cleanup_test_custody_dir(anc_dir)

  let seed = wb_seed(b'\x92')
  let phys = compute_key_material_fingerprint(
    @utf8.encode("R1_H1_ANCHOR_FAIL_WAL_KEY_MAT_32"),
  ).to_hex()

  let sink1 = FileJournalSink::open_with_anchor_path(dir, anchor_path)
  let j1 = CustodyJournal::new_with_seed(seed)
  j1.upsert_key_meta("af-k1", phys, 1L, false)
  j1.flush_to_sink(sink1)

  // Commit 1 normal WAL cycle so `wal.v3` is active
  j1.record_pending(
    {
      request_id: "af-ok-1",
      intent_digest: wb_wal_digest("af-int", 1),
      key_id: "af-k1",
      key_epoch: 1L,
    },
    @crypto_types.Sign,
    Some({ key_id: "af-k1", key_epoch: 1L, nonce_hex: wb_wal_nonce_hex(601) }),
    phys,
    1L,
    "ecdsa-custody-signer",
  )
  j1.flush_to_sink(sink1, key_id="af-k1", request_id="af-ok-1")
  let _ = j1.mark_resolved("af-ok-1", wb_wal_digest("af-out", 1))
  j1.flush_to_sink(sink1, key_id="af-k1", request_id="af-ok-1")
  let seq_before = j1.sequence_u64()
  assert_false(sink1.is_fenced())
  assert_eq(sink1.read_external_anchor().unwrap().unwrap().seq_no, seq_before)

  // Inject anchor write failure during reservation `persist_wal_record`
  let saved_pre_fail = j1.fork_detached_copy_for_test()
  let mut sig_released = false
  let mut fail_code : @crypto_types.ProtocolErrorCode? = None
  let mut fail_reason = ""
  j1.record_pending(
    {
      request_id: "af-fail-pend",
      intent_digest: wb_wal_digest("af-int", 2),
      key_id: "af-k1",
      key_epoch: 1L,
    },
    @crypto_types.Sign,
    Some({ key_id: "af-k1", key_epoch: 1L, nonce_hex: wb_wal_nonce_hex(602) }),
    phys,
    1L,
    "ecdsa-custody-signer",
  )
  ffi_custody_test_set_fail_anchor_write(1)
  try {
    j1.flush_to_sink(sink1, key_id="af-k1", request_id="af-fail-pend")
    sig_released = true
  } catch {
    CustodyRejected(code~, reason~, ..) => {
      fail_code = Some(code)
      fail_reason = reason
    }
    _ => ()
  }
  ffi_custody_test_set_fail_anchor_write(0)

  // MUST fail closed: signature NOT released, sink FENCED, tip & external anchor NOT advanced!
  assert_false(sig_released)
  assert_eq(fail_code, Some(@crypto_types.UnresolvedProviderOutcome))
  assert_true(
    fail_reason.contains("ambiguous_anchor_commit_failed_after_wal_append"),
  )
  assert_true(sink1.is_fenced())
  assert_eq(
    sink1.fenced_reason(),
    Some("anchor_commit_failed_after_wal_append"),
  )
  assert_false(sink1.cache.valid)
  assert_eq(sink1.last_accepted_anchor.unwrap().high_water_seq, seq_before)
  assert_eq(sink1.read_external_anchor().unwrap().unwrap().seq_no, seq_before)
  assert_eq(
    parse_external_anchor_v1(native_read_all_opt(anchor_path).unwrap()).seq_no,
    seq_before,
  )

  // Any subsequent write on the fenced sink MUST be blocked!
  saved_pre_fail.record_pending(
    {
      request_id: "af-after-fence",
      intent_digest: wb_wal_digest("af-int", 3),
      key_id: "af-k1",
      key_epoch: 1L,
    },
    @crypto_types.Sign,
    Some({ key_id: "af-k1", key_epoch: 1L, nonce_hex: wb_wal_nonce_hex(603) }),
    phys,
    1L,
    "ecdsa-custody-signer",
  )
  let mut blocked_after_fence = false
  try {
    saved_pre_fail.flush_to_sink(sink1)
  } catch {
    err =>
      blocked_after_fence = err.error_code() ==
        @crypto_types.UnresolvedProviderOutcome
  }
  assert_true(blocked_after_fence)
  sink1.close()

  // Cold recovery sees the fdatasync-committed WAL pending reservation, promotes it to Unresolved,
  // permanently reserves nonce 602, and heals external anchor forward!
  let sink2 = FileJournalSink::open_with_anchor_path(dir, anchor_path)
  assert_false(sink2.is_fenced())
  let j2 = CustodyJournal::restore_from_sink(sink2, seed)
  assert_eq(j2.unresolved_count(), 1)
  assert_eq(
    j2.lookup_request("af-fail-pend").unwrap().outcome,
    @crypto_types.Unresolved("crash_recovered_pending"),
  )
  assert_eq(
    sink2.read_external_anchor().unwrap().unwrap().seq_no,
    j2.sequence_u64(),
  )

  // Also verify anchor write failure on resolution WAL append fences sink & blocks signature release
  j2.record_pending(
    {
      request_id: "af-fail-res",
      intent_digest: wb_wal_digest("af-int", 4),
      key_id: "af-k1",
      key_epoch: 1L,
    },
    @crypto_types.Sign,
    Some({ key_id: "af-k1", key_epoch: 1L, nonce_hex: wb_wal_nonce_hex(604) }),
    phys,
    1L,
    "ecdsa-custody-signer",
  )
  j2.flush_to_sink(sink2, key_id="af-k1", request_id="af-fail-res")
  let seq_before_res = j2.sequence_u64()
  let _ = j2.mark_resolved("af-fail-res", wb_wal_digest("af-out", 4))
  let mut res_sig_released = false
  ffi_custody_test_set_fail_anchor_write(1)
  try {
    j2.flush_to_sink(sink2, key_id="af-k1", request_id="af-fail-res")
    res_sig_released = true
  } catch {
    _ => ()
  }
  ffi_custody_test_set_fail_anchor_write(0)
  assert_false(res_sig_released)
  assert_true(sink2.is_fenced())
  assert_eq(sink2.last_accepted_anchor.unwrap().high_water_seq, seq_before_res)
  assert_eq(
    sink2.read_external_anchor().unwrap().unwrap().seq_no,
    seq_before_res,
  )
  sink2.close()

  cleanup_test_custody_dir(dir)
  cleanup_test_custody_dir(anc_dir)
}

///|
/// R1-M1 (S:F-06 + F:F-07): In `custody_fs_wal_append`, once ANY byte has been
/// written (`off > 0`, or injected pre-sync fault after writes), rollback MUST
/// perform `ftruncate(wal_fd, old_size)` -> `fdatasync(wal_fd)` -> `fstat`
/// size verification. Failure of ANY step returns `-2` so the caller MUST fence
/// the sink; restart/replay stays strictly consistent.
test "R1-M1 native POSIX WAL: short write rollback ftruncate/fdatasync/fstat fencing and replay consistency" {
  let seed = wb_seed(b'\x93')
  let phys = compute_key_material_fingerprint(
    @utf8.encode("R1_M1_WAL_ROLLBACK_FENCE_KEY_32B"),
  ).to_hex()

  // Scenario 1: Short write + clean rollback (`ftruncate` + `fdatasync` + `fstat` succeed) ->
  // definite pre-commit failure (`-1`), sink NOT fenced, WAL size restored to `old_size`,
  // subsequent appends and cold replay remain 100% consistent!
  let dir1 = "/tmp/selune-v030-custody-r1m1-clean-rb"
  cleanup_test_custody_dir(dir1)
  let sink1 = FileJournalSink::open(dir1)
  let j1 = CustodyJournal::new_with_seed(seed)
  j1.upsert_key_meta("m1-k1", phys, 1L, false)
  j1.flush_to_sink(sink1)
  j1.record_pending(
    {
      request_id: "m1-ok-1",
      intent_digest: wb_wal_digest("m1-int", 1),
      key_id: "m1-k1",
      key_epoch: 1L,
    },
    @crypto_types.Sign,
    Some({ key_id: "m1-k1", key_epoch: 1L, nonce_hex: wb_wal_nonce_hex(701) }),
    phys,
    1L,
    "ecdsa-custody-signer",
  )
  j1.flush_to_sink(sink1)
  let _ = j1.mark_resolved("m1-ok-1", wb_wal_digest("m1-out", 1))
  j1.flush_to_sink(sink1)
  let wal_size_before = native_read_all_opt(dir1 + "/wal.v3").unwrap().length()
  let seq_before = j1.sequence_u64()

  let saved_s1 = j1.clone_snapshot()
  j1.record_pending(
    {
      request_id: "m1-short-clean",
      intent_digest: wb_wal_digest("m1-int", 2),
      key_id: "m1-k1",
      key_epoch: 1L,
    },
    @crypto_types.Sign,
    Some({ key_id: "m1-k1", key_epoch: 1L, nonce_hex: wb_wal_nonce_hex(702) }),
    phys,
    1L,
    "ecdsa-custody-signer",
  )
  ffi_custody_test_set_fail_wal_short_write(1)
  let mut s1_err = false
  try {
    j1.flush_to_sink(sink1)
  } catch {
    err => s1_err = err.error_code() == @crypto_types.UnresolvedProviderOutcome
  }
  ffi_custody_test_set_fail_wal_short_write(0)
  assert_true(s1_err)
  assert_false(sink1.is_fenced())
  assert_eq(
    native_read_all_opt(dir1 + "/wal.v3").unwrap().length(),
    wal_size_before,
  )
  assert_eq(sink1.read_anchor().unwrap().unwrap().high_water_seq, seq_before)
  j1.restore_snapshot(saved_s1)

  // Normal append succeeds after clean rollback
  j1.record_pending(
    {
      request_id: "m1-ok-2",
      intent_digest: wb_wal_digest("m1-int", 3),
      key_id: "m1-k1",
      key_epoch: 1L,
    },
    @crypto_types.Sign,
    Some({ key_id: "m1-k1", key_epoch: 1L, nonce_hex: wb_wal_nonce_hex(703) }),
    phys,
    1L,
    "ecdsa-custody-signer",
  )
  j1.flush_to_sink(sink1)
  let _ = j1.mark_resolved("m1-ok-2", wb_wal_digest("m1-out", 3))
  j1.flush_to_sink(sink1)
  sink1.close()

  let sink1_rec = FileJournalSink::open(dir1)
  let j1_rec = CustodyJournal::restore_from_sink(sink1_rec, seed)
  assert_eq(j1_rec.entry_count(), 2)
  assert_true(j1_rec.lookup_request("m1-short-clean") is None)
  assert_true(j1_rec.lookup_request("m1-ok-2") is Some(_))
  sink1_rec.close()
  cleanup_test_custody_dir(dir1)

  // Scenario 2: Short write + `ftruncate` failure -> returns `-2`, sink FENCED,
  // subsequent writes blocked, partial bytes remain in WAL so cold reopen FAILS CLOSED!
  let dir2 = "/tmp/selune-v030-custody-r1m1-ftrunc-fail"
  cleanup_test_custody_dir(dir2)
  let sink2 = FileJournalSink::open(dir2)
  let j2 = CustodyJournal::new_with_seed(seed)
  j2.upsert_key_meta("m1-k2", phys, 1L, false)
  j2.flush_to_sink(sink2)
  j2.record_pending(
    {
      request_id: "m1-s2-ok",
      intent_digest: wb_wal_digest("m1-s2", 1),
      key_id: "m1-k2",
      key_epoch: 1L,
    },
    @crypto_types.Sign,
    Some({ key_id: "m1-k2", key_epoch: 1L, nonce_hex: wb_wal_nonce_hex(711) }),
    phys,
    1L,
    "ecdsa-custody-signer",
  )
  j2.flush_to_sink(sink2)
  let _ = j2.mark_resolved("m1-s2-ok", wb_wal_digest("m1-s2-out", 1))
  j2.flush_to_sink(sink2)
  let wal_size_s2 = native_read_all_opt(dir2 + "/wal.v3").unwrap().length()
  let seq_s2 = j2.sequence_u64()
  let saved_s2 = j2.fork_detached_copy_for_test()

  j2.record_pending(
    {
      request_id: "m1-s2-fail",
      intent_digest: wb_wal_digest("m1-s2", 2),
      key_id: "m1-k2",
      key_epoch: 1L,
    },
    @crypto_types.Sign,
    Some({ key_id: "m1-k2", key_epoch: 1L, nonce_hex: wb_wal_nonce_hex(712) }),
    phys,
    1L,
    "ecdsa-custody-signer",
  )
  ffi_custody_test_set_fail_wal_short_write(1)
  ffi_custody_test_set_fail_wal_rollback_ftruncate(1)
  let mut s2_err = false
  try {
    j2.flush_to_sink(sink2)
  } catch {
    err => s2_err = err.error_code() == @crypto_types.UnresolvedProviderOutcome
  }
  ffi_custody_test_set_fail_wal_short_write(0)
  ffi_custody_test_set_fail_wal_rollback_ftruncate(0)
  assert_true(s2_err)
  assert_true(sink2.is_fenced())
  // Partial bytes were written and NOT truncated away; external anchor stayed at seq_s2
  assert_true(
    native_read_all_opt(dir2 + "/wal.v3").unwrap().length() > wal_size_s2,
  )
  assert_eq(
    parse_external_anchor_v1(
      native_read_all_opt(dir2 + "/journal.v3.anchor").unwrap(),
    ).seq_no,
    seq_s2,
  )
  // Subsequent writes while fenced MUST be blocked
  saved_s2.record_pending(
    {
      request_id: "m1-s2-blocked",
      intent_digest: wb_wal_digest("m1-s2", 3),
      key_id: "m1-k2",
      key_epoch: 1L,
    },
    @crypto_types.Sign,
    Some({ key_id: "m1-k2", key_epoch: 1L, nonce_hex: wb_wal_nonce_hex(713) }),
    phys,
    1L,
    "ecdsa-custody-signer",
  )
  let mut s2_blocked = false
  try {
    saved_s2.flush_to_sink(sink2)
  } catch {
    err => s2_blocked = err.error_code() == @crypto_types.UnresolvedProviderOutcome
  }
  assert_true(s2_blocked)
  sink2.close()

  // Cold reopen sees the truncated partial tail and FAILS CLOSED (never silently accepts corrupt WAL!)
  let mut s2_reopen_rejected = false
  try {
    let _ = FileJournalSink::open(dir2)
  } catch {
    err => s2_reopen_rejected = err.error_code() == @crypto_types.InvalidEncoding
  }
  assert_true(s2_reopen_rejected)
  cleanup_test_custody_dir(dir2)

  // Scenario 3: Short write + rollback `fdatasync` failure -> returns `-2`, sink FENCED,
  // `ftruncate` already restored WAL to `old_size`, so cold restart/replay cleanly recovers
  // the exact pre-fault committed state!
  let dir3 = "/tmp/selune-v030-custody-r1m1-fsync-fail"
  cleanup_test_custody_dir(dir3)
  let sink3 = FileJournalSink::open(dir3)
  let j3 = CustodyJournal::new_with_seed(seed)
  j3.upsert_key_meta("m1-k3", phys, 1L, false)
  j3.flush_to_sink(sink3)
  j3.record_pending(
    {
      request_id: "m1-s3-ok",
      intent_digest: wb_wal_digest("m1-s3", 1),
      key_id: "m1-k3",
      key_epoch: 1L,
    },
    @crypto_types.Sign,
    Some({ key_id: "m1-k3", key_epoch: 1L, nonce_hex: wb_wal_nonce_hex(721) }),
    phys,
    1L,
    "ecdsa-custody-signer",
  )
  j3.flush_to_sink(sink3)
  let _ = j3.mark_resolved("m1-s3-ok", wb_wal_digest("m1-s3-out", 1))
  j3.flush_to_sink(sink3)
  let seq_s3 = j3.sequence_u64()
  let wal_size_s3 = native_read_all_opt(dir3 + "/wal.v3").unwrap().length()
  let saved_s3 = j3.fork_detached_copy_for_test()

  j3.record_pending(
    {
      request_id: "m1-s3-fail",
      intent_digest: wb_wal_digest("m1-s3", 2),
      key_id: "m1-k3",
      key_epoch: 1L,
    },
    @crypto_types.Sign,
    Some({ key_id: "m1-k3", key_epoch: 1L, nonce_hex: wb_wal_nonce_hex(722) }),
    phys,
    1L,
    "ecdsa-custody-signer",
  )
  ffi_custody_test_set_fail_wal_short_write(1)
  ffi_custody_test_set_fail_wal_rollback_fdatasync(1)
  let mut s3_err = false
  try {
    j3.flush_to_sink(sink3)
  } catch {
    err => s3_err = err.error_code() == @crypto_types.UnresolvedProviderOutcome
  }
  ffi_custody_test_set_fail_wal_short_write(0)
  ffi_custody_test_set_fail_wal_rollback_fdatasync(0)
  assert_true(s3_err)
  assert_true(sink3.is_fenced())
  assert_eq(
    native_read_all_opt(dir3 + "/wal.v3").unwrap().length(),
    wal_size_s3,
  )
  // Stale write blocked while fenced
  let mut s3_blocked = false
  try {
    saved_s3.record_pending(
      {
        request_id: "m1-s3-blocked",
        intent_digest: wb_wal_digest("m1-s3", 3),
        key_id: "m1-k3",
        key_epoch: 1L,
      },
      @crypto_types.Sign,
      Some({ key_id: "m1-k3", key_epoch: 1L, nonce_hex: wb_wal_nonce_hex(723) }),
      phys,
      1L,
      "ecdsa-custody-signer",
    )
    saved_s3.flush_to_sink(sink3)
  } catch {
    err => s3_blocked = err.error_code() == @crypto_types.UnresolvedProviderOutcome
  }
  assert_true(s3_blocked)
  sink3.close()

  // Cold restart & replay cleanly recovers exact pre-fault committed state
  let sink3_rec = FileJournalSink::open(dir3)
  assert_false(sink3_rec.is_fenced())
  let j3_rec = CustodyJournal::restore_from_sink(sink3_rec, seed)
  assert_eq(j3_rec.sequence_u64(), seq_s3)
  assert_eq(j3_rec.entry_count(), 1)
  assert_true(j3_rec.lookup_request("m1-s3-ok") is Some(_))
  assert_true(j3_rec.lookup_request("m1-s3-fail") is None)

  // Scenario 4: Pre-sync fault (after full pwrite) + rollback `fdatasync` failure AND
  // rollback `fstat` verification failure -> BOTH MUST fence sink and preserve replay consistency!
  j3_rec.record_pending(
    {
      request_id: "m1-s4-fail",
      intent_digest: wb_wal_digest("m1-s4", 1),
      key_id: "m1-k3",
      key_epoch: 1L,
    },
    @crypto_types.Sign,
    Some({ key_id: "m1-k3", key_epoch: 1L, nonce_hex: wb_wal_nonce_hex(731) }),
    phys,
    1L,
    "ecdsa-custody-signer",
  )
  ffi_custody_test_set_fail_file_fsync(1)
  ffi_custody_test_set_fail_wal_rollback_fdatasync(1)
  let mut s4_err = false
  try {
    j3_rec.flush_to_sink(sink3_rec)
  } catch {
    err => s4_err = err.error_code() == @crypto_types.UnresolvedProviderOutcome
  }
  ffi_custody_test_set_fail_file_fsync(0)
  ffi_custody_test_set_fail_wal_rollback_fdatasync(0)
  assert_true(s4_err)
  assert_true(sink3_rec.is_fenced())
  sink3_rec.close()

  let sink4_rec = FileJournalSink::open(dir3)
  let j4_rec = CustodyJournal::restore_from_sink(sink4_rec, seed)
  assert_eq(j4_rec.sequence_u64(), seq_s3)
  assert_true(j4_rec.lookup_request("m1-s4-fail") is None)

  // Rollback `fstat` verify failure -> fenced & consistent replay
  j4_rec.record_pending(
    {
      request_id: "m1-s5-fail",
      intent_digest: wb_wal_digest("m1-s5", 1),
      key_id: "m1-k3",
      key_epoch: 1L,
    },
    @crypto_types.Sign,
    Some({ key_id: "m1-k3", key_epoch: 1L, nonce_hex: wb_wal_nonce_hex(741) }),
    phys,
    1L,
    "ecdsa-custody-signer",
  )
  ffi_custody_test_set_fail_wal_short_write(1)
  ffi_custody_test_set_fail_wal_rollback_verify(1)
  let mut s5_err = false
  try {
    j4_rec.flush_to_sink(sink4_rec)
  } catch {
    err => s5_err = err.error_code() == @crypto_types.UnresolvedProviderOutcome
  }
  ffi_custody_test_set_fail_wal_short_write(0)
  ffi_custody_test_set_fail_wal_rollback_verify(0)
  assert_true(s5_err)
  assert_true(sink4_rec.is_fenced())
  sink4_rec.close()

  let sink5_rec = FileJournalSink::open(dir3)
  let j5_rec = CustodyJournal::restore_from_sink(sink5_rec, seed)
  assert_eq(j5_rec.sequence_u64(), seq_s3)
  assert_eq(j5_rec.entry_count(), 1)
  assert_true(j5_rec.lookup_request("m1-s5-fail") is None)
  sink5_rec.close()
  cleanup_test_custody_dir(dir3)
}

///|
/// Rebuilds a tampered WAL frame with flipped HMAC byte and valid unkeyed `record_sha256`
/// to verify that authenticated `WALSUPER` lineage rejects forged superseded WALs.
fn wb_tamper_wal_first_hmac_recompute_sha(raw : Bytes) -> Bytes {
  let rec = parse_and_verify_wal_record_at(raw, 0) catch { _ => abort("valid wal expected") }
  let arr : FixedArray[Byte] = FixedArray::make(raw.length(), b'\x00')
  for i = 0; i < raw.length(); i = i + 1 {
    arr[i] = raw[i]
  }
  // Flip one bit inside `hmac_tag` (`[rec.total_len - 64, rec.total_len - 32)`).
  let hmac_idx = rec.total_len - 64
  arr[hmac_idx] = (arr[hmac_idx].to_int() ^ 0x01).to_byte()
  // Recompute unkeyed `record_sha256` over `"selune:custody:wal-rec:v3:" || frame[0..total_len-32)`
  let st = Sha256StreamState::new()
  st.update_bytes(@utf8.encode("selune:custody:wal-rec:v3:"))
  st.update_fixed_slice(arr, 0, rec.total_len - 32)
  let dig = st.finalize_digest().to_bytes()
  for i = 0; i < 32; i = i + 1 {
    arr[rec.total_len - 32 + i] = dig[i]
  }
  Bytes::from_array(arr)
}

///|
/// V032-H-027: Authenticated compaction recovery across 31, 32 (>31), and multi-compaction
/// windows, plus negative controls rejecting forged, tampered, or unlinked superseded WALs.
test "V032-H-027: authenticated compaction recovery at 31, 32, and multi-compaction windows with negative controls" {
  let dir = "/tmp/selune-v030-custody-v032-h027-compaction"
  cleanup_test_custody_dir(dir)
  let seed = wb_seed(b'\x91')
  let phys = compute_key_material_fingerprint(
    @utf8.encode("V032_H027_COMPACTION_KEY_MATERIAL"),
  ).to_hex()

  // Window 1: exactly 31 WAL records (15 complete pending+resolved pairs = 30, plus 1 pending = 31)
  let sink1 = FileJournalSink::open(dir)
  let j1 = CustodyJournal::new_with_seed(seed)
  j1.upsert_key_meta("h027-k1", phys, 1L, false)
  j1.flush_to_sink(sink1)
  let mut req_idx = 0
  for i = 0; i < 15; i = i + 1 {
    req_idx = req_idx + 1
    let rid = "h027-w1-r-" + req_idx.to_string()
    j1.record_pending(
      {
        request_id: rid,
        intent_digest: wb_wal_digest("w1", req_idx),
        key_id: "h027-k1",
        key_epoch: 1L,
      },
      @crypto_types.Sign,
      Some({ key_id: "h027-k1", key_epoch: 1L, nonce_hex: wb_wal_nonce_hex(1000 + req_idx) }),
      phys,
      1L,
      "ecdsa-custody-signer",
    )
    j1.flush_to_sink(sink1)
    let _ = j1.mark_resolved(rid, wb_wal_digest("w1-out", req_idx))
    j1.flush_to_sink(sink1)
  }
  // 31st WAL record (pending -> resolved in same record? No, one pending record makes 31)
  req_idx = req_idx + 1
  let rid31 = "h027-w1-r-" + req_idx.to_string()
  j1.record_pending(
    {
      request_id: rid31,
      intent_digest: wb_wal_digest("w1", req_idx),
      key_id: "h027-k1",
      key_epoch: 1L,
    },
    @crypto_types.Sign,
    Some({ key_id: "h027-k1", key_epoch: 1L, nonce_hex: wb_wal_nonce_hex(1000 + req_idx) }),
    phys,
    1L,
    "ecdsa-custody-signer",
  )
  j1.flush_to_sink(sink1)
  let wal_31 = native_read_all_opt(dir + "/wal.v3").unwrap()
  let _ = j1.compact()
  j1.flush_to_sink(sink1)
  let seq_after_31 = j1.sequence_u64()
  assert_true(native_read_all_opt(dir + "/wal.v3") is None)
  sink1.close()

  // Simulate crash right after compaction rename, before unlink(wal.v3) at exactly 31 records
  // R1-04: Superseded WAL MUST remain on disk during `open()` and only be unlinked
  // AFTER keyed HMAC + lineage authentication succeeds inside `restore_from_sink`.
  native_atomic_write(dir + "/wal.v3", wal_31)
  let sink_r31 = FileJournalSink::open(dir)
  assert_true(native_read_all_opt(dir + "/wal.v3") is Some(_))
  let j_r31 = CustodyJournal::restore_from_sink(sink_r31, seed)
  assert_true(native_read_all_opt(dir + "/wal.v3") is None)
  assert_eq(j_r31.sequence_u64(), seq_after_31 + 1UL) // 1 Pending promoted to Unresolved
  assert_eq(j_r31.unresolved_count(), 1)
  assert_eq(j_r31.compaction_count(), 1)

  // Window 2: 32 WAL records (16 complete pending+resolved pairs = 32 -> crosses >31 boundary!)
  for i = 0; i < 16; i = i + 1 {
    req_idx = req_idx + 1
    let rid = "h027-w2-r-" + req_idx.to_string()
    j_r31.record_pending(
      {
        request_id: rid,
        intent_digest: wb_wal_digest("w2", req_idx),
        key_id: "h027-k1",
        key_epoch: 1L,
      },
      @crypto_types.Sign,
      Some({ key_id: "h027-k1", key_epoch: 1L, nonce_hex: wb_wal_nonce_hex(2000 + req_idx) }),
      phys,
      1L,
      "ecdsa-custody-signer",
    )
    j_r31.flush_to_sink(sink_r31)
    let _ = j_r31.mark_resolved(rid, wb_wal_digest("w2-out", req_idx))
    j_r31.flush_to_sink(sink_r31)
  }
  let wal_32 = native_read_all_opt(dir + "/wal.v3").unwrap()
  let _ = j_r31.compact()
  j_r31.flush_to_sink(sink_r31)
  let seq_after_32 = j_r31.sequence_u64()
  assert_true(native_read_all_opt(dir + "/wal.v3") is None)
  sink_r31.close()

  // Acceptance at 32 (>31): drop superseded 32-record WAL back on disk and reopen
  native_atomic_write(dir + "/wal.v3", wal_32)
  let sink_r32 = FileJournalSink::open(dir)
  assert_true(native_read_all_opt(dir + "/wal.v3") is Some(_))
  let j_r32 = CustodyJournal::restore_from_sink(sink_r32, seed)
  assert_true(native_read_all_opt(dir + "/wal.v3") is None)
  assert_eq(j_r32.sequence_u64(), seq_after_32)
  assert_eq(j_r32.compaction_count(), 2)
  assert_true(
    j_r32.is_nonce_reserved(
      phys,
      { key_id: "h027-k1", key_epoch: 1L, nonce_hex: wb_wal_nonce_hex(2000 + req_idx) },
    ),
  )

  // Window 3 (multi-compaction >31): 40 more WAL records -> compact -> drop superseded wal_40
  for i = 0; i < 20; i = i + 1 {
    req_idx = req_idx + 1
    let rid = "h027-w3-r-" + req_idx.to_string()
    j_r32.record_pending(
      {
        request_id: rid,
        intent_digest: wb_wal_digest("w3", req_idx),
        key_id: "h027-k1",
        key_epoch: 1L,
      },
      @crypto_types.Sign,
      Some({ key_id: "h027-k1", key_epoch: 1L, nonce_hex: wb_wal_nonce_hex(3000 + req_idx) }),
      phys,
      1L,
      "ecdsa-custody-signer",
    )
    j_r32.flush_to_sink(sink_r32)
    let _ = j_r32.mark_resolved(rid, wb_wal_digest("w3-out", req_idx))
    j_r32.flush_to_sink(sink_r32)
  }
  let wal_40 = native_read_all_opt(dir + "/wal.v3").unwrap()
  let _ = j_r32.compact()
  j_r32.flush_to_sink(sink_r32)
  let seq_after_40 = j_r32.sequence_u64()
  sink_r32.close()

  // Negative Control 1: unlinked superseded WAL from Window 1 dropped next to Window 3 replacement
  native_atomic_write(dir + "/wal.v3", wal_31)
  let mut nc1_rejected = false
  try {
    let bad = FileJournalSink::open(dir)
    bad.close()
  } catch {
    err => nc1_rejected = err.error_code() == @crypto_types.InvalidProof
  }
  assert_true(nc1_rejected)
  assert_true(native_read_all_opt(dir + "/wal.v3") is Some(_))

  // Negative Control 2: forged HMAC in superseded WAL (even with recomputed valid unkeyed record_sha256!)
  let tampered_hmac_wal = wb_tamper_wal_first_hmac_recompute_sha(wal_40)
  native_atomic_write(dir + "/wal.v3", tampered_hmac_wal)
  let mut nc2_rejected = false
  try {
    let bad = FileJournalSink::open(dir)
    bad.close()
  } catch {
    err => nc2_rejected = err.error_code() == @crypto_types.InvalidProof
  }
  assert_true(nc2_rejected)
  assert_true(native_read_all_opt(dir + "/wal.v3") is Some(_))

  // Negative Control 3: truncated superseded WAL (dropping trailing records)
  let first_rec_40 = parse_and_verify_wal_record_at(wal_40, 0)
  let trunc_wal = bytes_slice_copy(wal_40, 0, first_rec_40.total_len)
  native_atomic_write(dir + "/wal.v3", trunc_wal)
  let mut nc3_rejected = false
  try {
    let bad = FileJournalSink::open(dir)
    bad.close()
  } catch {
    err => nc3_rejected = err.error_code() == @crypto_types.InvalidProof
  }
  assert_true(nc3_rejected)

  // Acceptance on genuine Window 3 40-record superseded WAL
  native_atomic_write(dir + "/wal.v3", wal_40)
  let sink_r40 = FileJournalSink::open(dir)
  assert_true(native_read_all_opt(dir + "/wal.v3") is Some(_))
  let j_r40 = CustodyJournal::restore_from_sink(sink_r40, seed)
  assert_true(native_read_all_opt(dir + "/wal.v3") is None)
  assert_eq(j_r40.sequence_u64(), seq_after_40)
  assert_eq(j_r40.compaction_count(), 3)

  // Negative Control 4: unlinked superseded WAL injected while sink is LIVE -> fences sink
  native_atomic_write(dir + "/wal.v3", wal_32)
  let live_res = sink_r40.read_anchor()
  assert_true(live_res is Err(_))
  assert_true(sink_r40.is_fenced())
  sink_r40.close()
  cleanup_test_custody_dir(dir)
}

///|
/// V032-H-028: Bounded O(1) per-attempt undo records, indexed lookup, zero `auth_key` copies,
/// and fail-closed fencing on ambiguous I/O with zero unauthenticated rollback.
test "V032-H-028: bounded O(1) undo hot path, indexed lookup, zero auth_key copies, and ambiguous I/O fence" {
  let dir = "/tmp/selune-v030-custody-v032-h028-hotpath"
  cleanup_test_custody_dir(dir)
  let seed = wb_seed(b'\x92')
  let phys = compute_key_material_fingerprint(
    @utf8.encode("V032_H028_HOTPATH_KEY_MATERIAL32"),
  ).to_hex()

  let sink = FileJournalSink::open(dir)
  let j = CustodyJournal::new_with_seed(seed)
  j.upsert_key_meta("h028-k1", phys, 1L, false)
  j.flush_to_sink(sink)

  // Populate a long journal (120 complete attempts = 240 WAL records) using clone_snapshot hot path
  let (_, _, auth_copies_before_wal) = j.hot_path_stats_for_test()
  // B-18 positive control: initial full checkpoint flush MUST have incremented real `stat_auth_key_copies`.
  assert_true(auth_copies_before_wal >= 1)
  for i = 1; i <= 120; i = i + 1 {
    let rid = "h028-req-" + i.to_string()
    let nhex = wb_wal_nonce_hex(4000 + i)
    let saved1 = j.clone_snapshot()
    j.record_pending(
      {
        request_id: rid,
        intent_digest: wb_wal_digest("h028", i),
        key_id: "h028-k1",
        key_epoch: 1L,
      },
      @crypto_types.Sign,
      Some({ key_id: "h028-k1", key_epoch: 1L, nonce_hex: nhex }),
      phys,
      1L,
      "ecdsa-custody-signer",
    )
    j.flush_to_sink(sink)
    ignore(saved1)
    let saved2 = j.clone_snapshot()
    let _ = j.mark_resolved(rid, wb_wal_digest("h028-sig", i))
    j.flush_to_sink(sink)
    ignore(saved2)
  }

  let (undo_snaps, full_clones, auth_copies) = j.hot_path_stats_for_test()
  assert_eq(undo_snaps, 240)
  assert_eq(full_clones, 0)
  assert_eq(auth_copies - auth_copies_before_wal, 0)

  // Verify O(1) indexed lookups match exact entries and nonces
  assert_true(j.lookup_request("h028-req-1") is Some(_))
  assert_true(j.lookup_request("h028-req-120") is Some(_))
  assert_true(j.lookup_request("h028-missing") is None)
  assert_true(
    j.is_nonce_reserved(
      phys,
      { key_id: "h028-k1", key_epoch: 1L, nonce_hex: wb_wal_nonce_hex(4120) },
    ),
  )
  assert_false(
    j.is_nonce_reserved(
      phys,
      { key_id: "h028-k1", key_epoch: 1L, nonce_hex: wb_wal_nonce_hex(9999) },
    ),
  )

  // Verify definite pre-commit rollback restores both arrays and O(1) maps cleanly
  let seq_before_rb = j.sequence_u64()
  let saved_rb = j.clone_snapshot()
  j.record_pending(
    {
      request_id: "h028-rollback-req",
      intent_digest: wb_wal_digest("h028-rb", 1),
      key_id: "h028-k1",
      key_epoch: 1L,
    },
    @crypto_types.Sign,
    Some({ key_id: "h028-k1", key_epoch: 1L, nonce_hex: wb_wal_nonce_hex(4999) }),
    phys,
    1L,
    "ecdsa-custody-signer",
  )
  ffi_custody_test_set_fail_pre_rename_write(1)
  let mut pre_err = false
  try {
    j.flush_to_sink(sink)
  } catch {
    _ => pre_err = true
  }
  ffi_custody_test_set_fail_pre_rename_write(0)
  assert_true(pre_err)
  assert_false(j.is_ambiguous_io_fenced())
  j.restore_snapshot(saved_rb)
  assert_eq(j.sequence_u64(), seq_before_rb)
  assert_true(j.lookup_request("h028-rollback-req") is None)
  assert_false(
    j.is_nonce_reserved(
      phys,
      { key_id: "h028-k1", key_epoch: 1L, nonce_hex: wb_wal_nonce_hex(4999) },
    ),
  )
  let (_, full_clones_after_rb, auth_copies_after_rb) = j.hot_path_stats_for_test()
  assert_eq(full_clones_after_rb, 0)
  assert_eq(auth_copies_after_rb - auth_copies_before_wal, 0)

  // Negative Control: ambiguous I/O fault fences the journal and blocks unauthenticated rollback!
  let saved_ambig = j.clone_snapshot()
  j.record_pending(
    {
      request_id: "h028-ambig-req",
      intent_digest: wb_wal_digest("h028-ambig", 1),
      key_id: "h028-k1",
      key_epoch: 1L,
    },
    @crypto_types.Sign,
    Some({ key_id: "h028-k1", key_epoch: 1L, nonce_hex: wb_wal_nonce_hex(5001) }),
    phys,
    1L,
    "ecdsa-custody-signer",
  )
  ffi_custody_test_set_fail_anchor_write(1)
  let mut ambig_failed = false
  try {
    j.flush_to_sink(sink)
  } catch {
    err => ambig_failed = err.error_code() == @crypto_types.UnresolvedProviderOutcome
  }
  ffi_custody_test_set_fail_anchor_write(0)
  assert_true(ambig_failed)
  assert_true(sink.is_fenced())
  assert_true(j.is_ambiguous_io_fenced())
  // Attempting restore_snapshot after ambiguous I/O MUST NOT roll back the reserved nonce/entry!
  j.restore_snapshot(saved_ambig)
  assert_true(j.lookup_request("h028-ambig-req") is Some(_))
  assert_true(
    j.is_nonce_reserved(
      phys,
      { key_id: "h028-k1", key_epoch: 1L, nonce_hex: wb_wal_nonce_hex(5001) },
    ),
  )
  // Follow-up mutations on fenced journal MUST fail closed
  let mut follow_fenced = false
  try {
    j.record_pending(
      {
        request_id: "h028-after-fence",
        intent_digest: wb_wal_digest("h028-after", 1),
        key_id: "h028-k1",
        key_epoch: 1L,
      },
      @crypto_types.Sign,
      Some({ key_id: "h028-k1", key_epoch: 1L, nonce_hex: wb_wal_nonce_hex(5002) }),
      phys,
      1L,
      "ecdsa-custody-signer",
    )
  } catch {
    err => follow_fenced = err.error_code() == @crypto_types.UnresolvedProviderOutcome
  }
  assert_true(follow_fenced)
  sink.close()
  cleanup_test_custody_dir(dir)
}

///|
/// V032-H-029: Filesystem `KeyProvider` routes mutations through qualified O(1) WAL path,
/// guards ambiguous I/O without unauthenticated rollback, and binds all file operations to
/// lock-pinned directory identity (`dirfd` / `dev+ino`), failing closed on directory swap.
test "V032-H-029: KeyProvider WAL path, ambiguous fence, and lock-pinned dirfd identity negative controls" {
  let dir = "/tmp/selune-v030-custody-v032-h029-prov"
  let dir_moved = "/tmp/selune-v030-custody-v032-h029-prov-moved"
  let anc_dir = "/tmp/selune-v030-custody-v032-h029-anc"
  let anc_moved = "/tmp/selune-v030-custody-v032-h029-anc-moved"
  cleanup_test_custody_dir(dir)
  cleanup_test_custody_dir(dir_moved)
  cleanup_test_custody_dir(anc_dir)
  cleanup_test_custody_dir(anc_moved)

  let seed = wb_seed(b'\x93')
  let sink = FileJournalSink::open(dir)
  let prov = KeyProvider::new_software(
    "prov-h029",
    "signer-1",
    sink,
    auth_seed=Some(seed),
  )
  let auth = ProviderImportAuthority::issue("prov-h029", "boot")
  let kp_policy : KeyCustodyPolicy = {
    policy: {
      key_id: "h029-key-1",
      suite: @crypto_types.ChaCha20Poly1305,
      key_epoch: 1L,
      exportable: false,
      revoked: false,
      allowed_ops: [@crypto_types.Seal],
    },
    purpose: NodeIdentitySign,
    key_version: 1,
    required_capability: AnyAuthorized,
    recovery_policy: RefuseAutomaticRedispatch,
    exclusive_share_epoch: false,
  }
  let handle = prov.import_key_material(
    auth,
    KeyImportEnvelope::seal_for_import(
      kp_policy,
      @utf8.encode("V032_H029_PROV_KEY_ENTROPY_32B!!"),
    ),
  )
  // Execute 6 provider mutations and confirm `wal.v3` is used on the O(1) WAL path!
  for i = 1; i <= 6; i = i + 1 {
    let rid = "h029-op-" + i.to_string()
    let payload = @utf8.encode("v032-h029-payload-" + i.to_string())
    let nonce : @crypto_types.NonceIdentity = {
      key_id: handle.key_id,
      key_epoch: handle.key_epoch,
      nonce_hex: wb_wal_nonce_hex(6000 + i),
    }
    let req : @crypto_types.RequestIdentity = {
      request_id: rid,
      intent_digest: compute_operation_intent_digest(
        @crypto_types.Seal,
        handle.key_id,
        handle.key_epoch,
        Some(nonce),
        payload,
      ),
      key_id: handle.key_id,
      key_epoch: handle.key_epoch,
    }
    let _ = prov.execute_operation(
      handle,
      req,
      @crypto_types.Seal,
      payload,
      SoftwareKeyUse,
      nonce=Some(nonce),
    )
  }
  assert_true(native_read_all_opt(dir + "/wal.v3") is Some(_))
  let seq_after_ops = prov.journal.sequence_u64()
  sink.close()

  // Cold restart via KeyProvider::import_journal_snapshot replays WAL cleanly
  let sink_re = FileJournalSink::open(dir)
  let snap_bytes = sink_re.latest_snapshot().unwrap()
  let prov_re = KeyProvider::import_journal_snapshot(
    "prov-h029",
    "signer-1",
    SoftwareSimulated,
    snap_bytes,
    sink_re,
    auth_seed=Some(seed),
  )
  assert_eq(prov_re.journal.sequence_u64(), seq_after_ops)
  assert_true(
    prov_re.journal.lookup_request("h029-op-6") is Some(_),
  )

  // Negative Control A: swap journal directory under live FileJournalSink -> fail closed!
  let old_b = @utf8.encode(dir)
  let mov_b = @utf8.encode(dir_moved)
  assert_eq(
    ffi_custody_test_rename_path(old_b, old_b.length(), mov_b, mov_b.length()),
    0,
  )
  assert_eq(ffi_custody_mkdir_p(old_b, old_b.length(), 0o700), 0)
  let read_after_swap = sink_re.read_anchor()
  assert_true(read_after_swap is Err(_))
  match read_after_swap {
    Err(err) => assert_eq(err.error_code(), @crypto_types.ConflictDetected)
    Ok(_) => abort("expected ConflictDetected after dir swap")
  }
  // Attempting a KeyProvider mutation against the swapped directory MUST fail closed
  // and write ZERO files into the replacement directory!
  let mut swap_blocked = false
  try {
    let _ = prov_re.import_key_material(
      auth,
      KeyImportEnvelope::seal_for_import(
        {
          ..kp_policy,
          policy: { ..kp_policy.policy, key_id: "h029-key-blocked" },
        },
        @utf8.encode("V032_H029_PROV_KEY_BLOCKED_32B!!"),
      ),
    )
  } catch {
    err => swap_blocked = err.error_code() == @crypto_types.ConflictDetected
  }
  assert_true(swap_blocked)
  assert_true(native_read_all_opt(dir + "/journal.v3") is None)
  assert_true(native_read_all_opt(dir + "/wal.v3") is None)
  sink_re.close()
  cleanup_test_custody_dir(dir)
  cleanup_test_custody_dir(dir_moved)

  // Negative Control A2: KeyProvider ambiguous pre-dispatch I/O fault fences provider & blocks rollback!
  let sink_amb = FileJournalSink::open(dir)
  let prov_amb = KeyProvider::new_software(
    "prov-h029-amb",
    "signer-amb",
    sink_amb,
    auth_seed=Some(seed),
  )
  let auth_amb = ProviderImportAuthority::issue("prov-h029-amb", "boot")
  let h_amb = prov_amb.import_key_material(
    auth_amb,
    KeyImportEnvelope::seal_for_import(
      kp_policy,
      @utf8.encode("V032_H029_PROV_AMB_KEY_MAT_32B!!"),
    ),
  )
  let amb_payload = @utf8.encode("v032-h029-amb-payload")
  let amb_nonce : @crypto_types.NonceIdentity = {
    key_id: h_amb.key_id,
    key_epoch: h_amb.key_epoch,
    nonce_hex: wb_wal_nonce_hex(6201),
  }
  let amb_req : @crypto_types.RequestIdentity = {
    request_id: "h029-amb-op",
    intent_digest: compute_operation_intent_digest(
      @crypto_types.Seal,
      h_amb.key_id,
      h_amb.key_epoch,
      Some(amb_nonce),
      amb_payload,
    ),
    key_id: h_amb.key_id,
    key_epoch: h_amb.key_epoch,
  }
  ffi_custody_test_set_fail_anchor_write(1)
  let mut amb_op_err = false
  try {
    let _ = prov_amb.execute_operation(
      h_amb,
      amb_req,
      @crypto_types.Seal,
      amb_payload,
      SoftwareKeyUse,
      nonce=Some(amb_nonce),
    )
  } catch {
    err => amb_op_err = err.error_code() == @crypto_types.UnresolvedProviderOutcome
  }
  ffi_custody_test_set_fail_anchor_write(0)
  assert_true(amb_op_err)
  assert_true(sink_amb.is_fenced())
  assert_true(prov_amb.journal.is_ambiguous_io_fenced())
  // In-memory state was NOT silently rolled back!
  assert_true(prov_amb.journal.lookup_request("h029-amb-op") is Some(_))
  sink_amb.close()
  cleanup_test_custody_dir(dir)

  // Negative Control B: separate external anchor directory swap fails closed!
  let sink_sep = FileJournalSink::open_with_anchor_path(
    dir,
    anc_dir + "/ext.anchor",
  )
  let j_sep = CustodyJournal::new_with_seed(seed)
  let phys_sep = compute_key_material_fingerprint(
    @utf8.encode("V032_H029_SEP_ANCHOR_KEY_MAT32!!"),
  ).to_hex()
  j_sep.upsert_key_meta("h029-sep-k", phys_sep, 1L, false)
  j_sep.flush_to_sink(sink_sep)
  let aold_b = @utf8.encode(anc_dir)
  let amov_b = @utf8.encode(anc_moved)
  assert_eq(
    ffi_custody_test_rename_path(aold_b, aold_b.length(), amov_b, amov_b.length()),
    0,
  )
  assert_eq(ffi_custody_mkdir_p(aold_b, aold_b.length(), 0o700), 0)
  j_sep.record_pending(
    {
      request_id: "h029-sep-req",
      intent_digest: wb_wal_digest("h029-sep", 1),
      key_id: "h029-sep-k",
      key_epoch: 1L,
    },
    @crypto_types.Sign,
    Some({ key_id: "h029-sep-k", key_epoch: 1L, nonce_hex: wb_wal_nonce_hex(6501) }),
    phys_sep,
    1L,
    "ecdsa-custody-signer",
  )
  let mut sep_swap_blocked = false
  try {
    j_sep.flush_to_sink(sink_sep)
  } catch {
    err => sep_swap_blocked = err.error_code() == @crypto_types.ConflictDetected
  }
  assert_true(sep_swap_blocked)
  assert_true(native_read_all_opt(anc_dir + "/ext.anchor") is None)
  sink_sep.close()
  cleanup_test_custody_dir(dir)
  cleanup_test_custody_dir(anc_dir)
  cleanup_test_custody_dir(anc_moved)
}

///|
/// R1-04: Superseded WAL MUST NOT be unlinked until AFTER replacement + lineage pass
/// keyed `restore_from_sink` authentication AND anchor continuity checks.
/// Proves a rejected replacement preserves the prior superseded WAL byte-for-byte.
test "R1-04: rejected replacement preserves prior superseded WAL byte-for-byte until keyed auth passes" {
  let dir = "/tmp/selune-v030-custody-r1-04-deferred-unlink"
  cleanup_test_custody_dir(dir)
  let good_seed = wb_seed(b'\xA4')
  let wrong_seed = wb_seed(b'\xB4')
  let phys = compute_key_material_fingerprint(
    @utf8.encode("R1_04_DEFERRED_UNLINK_KEY_MAT32!"),
  ).to_hex()

  let sink1 = FileJournalSink::open(dir)
  let j1 = CustodyJournal::new_with_seed(good_seed)
  j1.upsert_key_meta("r104-k", phys, 1L, false)
  j1.flush_to_sink(sink1)
  for i = 1; i <= 4; i = i + 1 {
    let rid = "r104-req-" + i.to_string()
    j1.record_pending(
      {
        request_id: rid,
        intent_digest: wb_wal_digest("r104", i),
        key_id: "r104-k",
        key_epoch: 1L,
      },
      @crypto_types.Sign,
      Some({ key_id: "r104-k", key_epoch: 1L, nonce_hex: wb_wal_nonce_hex(7100 + i) }),
      phys,
      1L,
      "ecdsa-custody-signer",
    )
    j1.flush_to_sink(sink1)
    let _ = j1.mark_resolved(rid, wb_wal_digest("r104-out", i))
    j1.flush_to_sink(sink1)
  }
  let prior_wal_bytes = native_read_all_opt(dir + "/wal.v3").unwrap()
  let _ = j1.compact()
  j1.flush_to_sink(sink1)
  let saved_good_journal = native_read_all_opt(dir + "/journal.v3").unwrap()
  let saved_good_anchor = native_read_all_opt(dir + "/journal.v3.anchor").unwrap()
  sink1.close()

  // Drop the genuine superseded WAL back on disk (simulating crash before unlink)
  native_atomic_write(dir + "/wal.v3", prior_wal_bytes)

  // Case A: Anchor continuity fails (anchor seq bumped ahead of journal) -> open rejects
  // AND prior superseded WAL MUST remain byte-for-byte untouched!
  let bad_anchor = format_external_anchor_v1({
    lineage_id: j1.lineage_id(),
    seq_no: j1.sequence_u64() + 99UL,
    chain_head_sha256: wb_wal_digest("r104-bad-anc", 1),
    revocation_count: 0,
  })
  native_atomic_write(dir + "/journal.v3.anchor", bad_anchor)
  let mut anc_rejected = false
  try {
    let bad_s = FileJournalSink::open(dir)
    bad_s.close()
  } catch {
    _ => anc_rejected = true
  }
  assert_true(anc_rejected)
  assert_eq(native_read_all_opt(dir + "/wal.v3"), Some(prior_wal_bytes))

  // Restore genuine anchor, then test Case B: wrong auth_seed (keyed HMAC failure) in restore_from_sink
  native_atomic_write(dir + "/journal.v3.anchor", saved_good_anchor)
  let sink_wrong = FileJournalSink::open(dir)
  // Still preserved after open (before keyed auth!)
  assert_eq(native_read_all_opt(dir + "/wal.v3"), Some(prior_wal_bytes))
  let mut hmac_rejected = false
  try {
    let _ = CustodyJournal::restore_from_sink(sink_wrong, wrong_seed)
  } catch {
    err => hmac_rejected = err.error_code() == @crypto_types.InvalidProof
  }
  assert_true(hmac_rejected)
  // CRITICAL R1-04 invariant: rejected replacement MUST preserve prior WAL byte-for-byte!
  assert_eq(native_read_all_opt(dir + "/wal.v3"), Some(prior_wal_bytes))
  sink_wrong.close()

  // Case C: Genuine replacement passes keyed authentication -> NOW superseded WAL is unlinked!
  native_atomic_write(dir + "/journal.v3", saved_good_journal)
  let sink_ok = FileJournalSink::open(dir)
  assert_eq(native_read_all_opt(dir + "/wal.v3"), Some(prior_wal_bytes))
  let j_ok = CustodyJournal::restore_from_sink(sink_ok, good_seed)
  assert_eq(j_ok.sequence_u64(), j1.sequence_u64())
  assert_true(native_read_all_opt(dir + "/wal.v3") is None)
  sink_ok.close()
  cleanup_test_custody_dir(dir)
}

///|
/// R1-05: Failed WAL unlink on cleanup fences sink, refuses subsequent append,
/// validates prior WAL length against authenticated state, and recovers cleanly on reopen.
test "R1-05: deterministic failed WAL unlink fences sink, refuses append, and validates prior WAL length" {
  let dir = "/tmp/selune-v030-custody-r1-05-failed-unlink"
  cleanup_test_custody_dir(dir)
  let seed = wb_seed(b'\xA5')
  let phys = compute_key_material_fingerprint(
    @utf8.encode("R1_05_FAILED_UNLINK_KEY_MAT_32!!"),
  ).to_hex()

  let sink1 = FileJournalSink::open(dir)
  let j1 = CustodyJournal::new_with_seed(seed)
  j1.upsert_key_meta("r105-k", phys, 1L, false)
  j1.flush_to_sink(sink1)
  j1.record_pending(
    {
      request_id: "r105-r1",
      intent_digest: wb_wal_digest("r105", 1),
      key_id: "r105-k",
      key_epoch: 1L,
    },
    @crypto_types.Sign,
    Some({ key_id: "r105-k", key_epoch: 1L, nonce_hex: wb_wal_nonce_hex(7201) }),
    phys,
    1L,
    "ecdsa-custody-signer",
  )
  j1.flush_to_sink(sink1)
  let _ = j1.mark_resolved("r105-r1", wb_wal_digest("r105-out", 1))
  j1.flush_to_sink(sink1)
  let sup_wal = native_read_all_opt(dir + "/wal.v3").unwrap()
  let _ = j1.compact()
  j1.flush_to_sink(sink1)
  sink1.close()

  // Put superseded WAL back and make directory read-only (`0500`) so POSIX `unlinkat` fails with EACCES!
  native_atomic_write(dir + "/wal.v3", sup_wal)
  assert_eq(wbtest_chmod(dir, 0o500U), 0)

  let sink_ro = FileJournalSink::open(dir)
  let mut unlink_failed = false
  try {
    let _ = CustodyJournal::restore_from_sink(sink_ro, seed)
  } catch {
    _ => unlink_failed = true
  }
  assert_true(unlink_failed)
  // Sink MUST be fenced after unlink failure!
  assert_true(sink_ro.is_fenced())
  // Restore dir permissions and prove fenced sink STILL refuses any subsequent append!
  assert_eq(wbtest_chmod(dir, 0o700U), 0)
  assert_eq(native_read_all_opt(dir + "/wal.v3"), Some(sup_wal))
  let mut fenced_refused = false
  try {
    j1.record_pending(
      {
        request_id: "r105-after-fence",
        intent_digest: wb_wal_digest("r105", 2),
        key_id: "r105-k",
        key_epoch: 1L,
      },
      @crypto_types.Sign,
      Some({ key_id: "r105-k", key_epoch: 1L, nonce_hex: wb_wal_nonce_hex(7202) }),
      phys,
      1L,
      "ecdsa-custody-signer",
    )
    j1.flush_to_sink(sink_ro)
  } catch {
    _ => fenced_refused = true
  }
  assert_true(fenced_refused)
  sink_ro.close()

  // Also test direct append refusal on an unfenced sink when superseded WAL was NOT cleaned yet:
  let sink_uncleaned = FileJournalSink::open(dir)
  let j_direct = CustodyJournal::import_framed_bytes(
    sink_uncleaned.latest_snapshot().unwrap(),
    seed,
  )
  j_direct.record_pending(
    {
      request_id: "r105-uncleaned-append",
      intent_digest: wb_wal_digest("r105", 3),
      key_id: "r105-k",
      key_epoch: 1L,
    },
    @crypto_types.Sign,
    Some({ key_id: "r105-k", key_epoch: 1L, nonce_hex: wb_wal_nonce_hex(7203) }),
    phys,
    1L,
    "ecdsa-custody-signer",
  )
  let mut direct_append_refused = false
  try {
    j_direct.flush_to_sink(sink_uncleaned)
  } catch {
    _ => direct_append_refused = true
  }
  assert_true(direct_append_refused)
  assert_true(sink_uncleaned.is_fenced())
  sink_uncleaned.close()

  // Clean reopen after fixing permissions: `restore_from_sink` succeeds, unlinks `wal.v3`,
  // and accepts fresh appends cleanly!
  let sink_ok = FileJournalSink::open(dir)
  let j_ok = CustodyJournal::restore_from_sink(sink_ok, seed)
  assert_true(native_read_all_opt(dir + "/wal.v3") is None)
  j_ok.record_pending(
    {
      request_id: "r105-recovered-ok",
      intent_digest: wb_wal_digest("r105", 4),
      key_id: "r105-k",
      key_epoch: 1L,
    },
    @crypto_types.Sign,
    Some({ key_id: "r105-k", key_epoch: 1L, nonce_hex: wb_wal_nonce_hex(7204) }),
    phys,
    1L,
    "ecdsa-custody-signer",
  )
  j_ok.flush_to_sink(sink_ok)
  sink_ok.close()
  cleanup_test_custody_dir(dir)
}

///|
/// R1-06 & B-09 & B-18: Foreign undo token at equal epoch is rejected before mutation;
/// public snapshot export stays immutable across subsequent appends and compactions;
/// `truncate_entries_to` restores earlier `entry_index` entry for duplicate request_id.
test "R1-06 & B-09 & B-18: owner-bound undo tokens, immutable export across compaction, and entry_index restore" {
  let dir1 = "/tmp/selune-v030-custody-r1-06-j1"
  let dir2 = "/tmp/selune-v030-custody-r1-06-j2"
  cleanup_test_custody_dir(dir1)
  cleanup_test_custody_dir(dir2)
  let seed1 = wb_seed(b'\xA6')
  let seed2 = wb_seed(b'\xB6')
  let phys1 = compute_key_material_fingerprint(
    @utf8.encode("R1_06_JOURNAL_ONE_KEY_MATERIAL32"),
  ).to_hex()
  let phys2 = compute_key_material_fingerprint(
    @utf8.encode("R1_06_JOURNAL_TWO_KEY_MATERIAL32"),
  ).to_hex()

  let s1 = FileJournalSink::open(dir1)
  let s2 = FileJournalSink::open(dir2)
  let j1 = CustodyJournal::new_with_seed(seed1)
  let j2 = CustodyJournal::new_with_seed(seed2)
  j1.upsert_key_meta("k1", phys1, 1L, false)
  j1.flush_to_sink(s1)
  j2.upsert_key_meta("k2", phys2, 1L, false)
  j2.flush_to_sink(s2)

  // Append WAL records on j1, capture public snapshot `snap1` at epoch 1
  j1.record_pending(
    {
      request_id: "r106-pre",
      intent_digest: wb_wal_digest("r106", 1),
      key_id: "k1",
      key_epoch: 1L,
    },
    @crypto_types.Sign,
    Some({ key_id: "k1", key_epoch: 1L, nonce_hex: wb_wal_nonce_hex(7301) }),
    phys1,
    1L,
    "ecdsa-custody-signer",
  )
  j1.flush_to_sink(s1)
  let snap1_epoch1 = j1.clone_snapshot()
  let exported_before_append = snap1_epoch1.export_framed_bytes()
  let text_before_append = snap1_epoch1.export_framed_text()
  assert_true(exported_before_append.length() > 0)
  assert_true(text_before_append.length() > 0)

  // Now append MORE records and COMPACT j1!
  let _ = j1.mark_resolved("r106-pre", wb_wal_digest("r106-out", 1))
  j1.flush_to_sink(s1)
  j1.record_pending(
    {
      request_id: "r106-post",
      intent_digest: wb_wal_digest("r106", 2),
      key_id: "k1",
      key_epoch: 1L,
    },
    @crypto_types.Sign,
    Some({ key_id: "k1", key_epoch: 1L, nonce_hex: wb_wal_nonce_hex(7302) }),
    phys1,
    1L,
    "ecdsa-custody-signer",
  )
  j1.flush_to_sink(s1)
  let _ = j1.compact()
  j1.flush_to_sink(s1)

  // R1-06: Public snapshot export MUST remain bit-for-bit immutable across append & compaction!
  // Create a fresh token before compaction and verify `export_framed_bytes()` called ONLY AFTER compaction!
  j1.record_pending(
    {
      request_id: "r106-lazy-check",
      intent_digest: wb_wal_digest("r106", 3),
      key_id: "k1",
      key_epoch: 1L,
    },
    @crypto_types.Sign,
    Some({ key_id: "k1", key_epoch: 1L, nonce_hex: wb_wal_nonce_hex(7303) }),
    phys1,
    1L,
    "ecdsa-custody-signer",
  )
  j1.flush_to_sink(s1)
  let expected_lazy_bytes = j1.export_framed_bytes()
  let lazy_snap = j1.clone_snapshot()
  let _ = j1.mark_resolved("r106-lazy-check", wb_wal_digest("r106-out", 3))
  j1.flush_to_sink(s1)
  let _ = j1.compact()
  j1.flush_to_sink(s1)
  // Export lazy_snap ONLY AFTER compaction cleared j1's WAL records!
  let exported_after_compaction = lazy_snap.export_framed_bytes()
  assert_eq(exported_after_compaction, expected_lazy_bytes)
  let reimported = CustodyJournal::import_framed_bytes(
    exported_after_compaction,
    seed1,
  )
  assert_true(reimported.lookup_request("r106-lazy-check") is Some(_))
  assert_eq(snap1_epoch1.export_framed_bytes(), exported_before_append)
  assert_eq(snap1_epoch1.export_framed_text(), text_before_append)

  // R1-06: Foreign undo token at EQUAL epoch MUST be rejected BEFORE any mutation!
  let j_a = CustodyJournal::new_with_seed(seed1)
  let j_b = CustodyJournal::new_with_seed(seed2)
  let snap_a = j_a.clone_snapshot() // epoch 1 on j_a
  let snap_b = j_b.clone_snapshot() // epoch 1 on j_b (EQUAL epoch!)
  ignore(snap_a)
  j_a.record_pending(
    {
      request_id: "r106-ja-entry",
      intent_digest: wb_wal_digest("r106-ja", 1),
      key_id: "k1",
      key_epoch: 1L,
    },
    @crypto_types.Sign,
    Some({ key_id: "k1", key_epoch: 1L, nonce_hex: wb_wal_nonce_hex(7310) }),
    phys1,
    1L,
    "ecdsa-custody-signer",
  )
  let seq_a_before = j_a.sequence_u64()
  // Attempt foreign rollback using j_b's epoch-1 snapshot!
  j_a.restore_snapshot(snap_b)
  // MUST have fenced j_a and left j_a's entry, nonce, and seq COMPLETELY UNMUTATED!
  assert_true(j_a.is_ambiguous_io_fenced())
  assert_eq(j_a.sequence_u64(), seq_a_before)
  assert_true(j_a.lookup_request("r106-ja-entry") is Some(_))

  // B-09: `truncate_entries_to` restores previous `entry_index` when duplicate request_id popped
  let j_dup = CustodyJournal::new_with_seed(seed1)
  let rec0 : JournalRecord = {
    identity: {
      request_id: "dup-rid",
      intent_digest: wb_wal_digest("dup", 0),
      key_id: "k1",
      key_epoch: 1L,
    },
    op: @crypto_types.Sign,
    nonce: None,
    physical_key_hex: phys1,
    outcome: @crypto_types.Resolved(wb_wal_digest("dup-out", 0)),
    holder_epoch: 1L,
    provider_id: "p1",
    dispatched: true,
    reconciliation: None,
  }
  let rec1 : JournalRecord = {
    ..rec0,
    outcome: @crypto_types.Pending,
    dispatched: false,
  }
  j_dup.entries.push(rec0)
  j_dup.index_entry_at(0)
  j_dup.entries.push(rec1)
  j_dup.index_entry_at(1)
  j_dup.truncate_entries_to(1)
  match j_dup.lookup_request("dup-rid") {
    Some(r) => assert_eq(r.outcome, rec0.outcome)
    None => fail("B-09 failed: earlier entry with same request_id lost from entry_index")
  }

  s1.close()
  s2.close()
  cleanup_test_custody_dir(dir1)
  cleanup_test_custody_dir(dir2)
}

///|
/// R1-07: Pre-commit definite compaction persistence failure inside `flush_to_sink`
/// preserves the outer undo transaction (nested savepoint) so caller's definite rollback
/// restores original pre-pending nonce/request state and remains retryable!
test "R1-07: nested savepoints preserve outer undo across definite pre-commit compaction failure" {
  let dir = "/tmp/selune-v030-custody-r1-07-nested-savepoint"
  cleanup_test_custody_dir(dir)
  let seed = wb_seed(b'\xA7')
  let phys = compute_key_material_fingerprint(
    @utf8.encode("R1_07_NESTED_SAVEPOINT_KEY_MAT32"),
  ).to_hex()

  let sink = FileJournalSink::open(dir)
  let j = CustodyJournal::new_with_seed(seed)
  j.upsert_key_meta("r107-k", phys, 1L, false)
  j.flush_to_sink(sink)

  // Add settled records so full snapshot text exceeds 512-byte compaction threshold
  for i = 1; i <= 6; i = i + 1 {
    let rid = "r107-seed-" + i.to_string()
    j.record_pending(
      {
        request_id: rid,
        intent_digest: wb_wal_digest("r107", i),
        key_id: "r107-k",
        key_epoch: 1L,
      },
      @crypto_types.Sign,
      Some({ key_id: "r107-k", key_epoch: 1L, nonce_hex: wb_wal_nonce_hex(7400 + i) }),
      phys,
      1L,
      "ecdsa-custody-signer",
    )
    j.flush_to_sink(sink)
    let _ = j.mark_resolved(rid, wb_wal_digest("r107-out", i))
    j.flush_to_sink(sink)
  }

  // Configure tight threshold and force next flush onto checkpoint+compaction path
  j.set_compaction_threshold(512)
  let seq_before = j.sequence_u64()
  let comp_before = j.compaction_count()
  let retry_nonce : @crypto_types.NonceIdentity = {
    key_id: "r107-k",
    key_epoch: 1L,
    nonce_hex: wb_wal_nonce_hex(7499),
  }

  // Outer caller captures undo snapshot, records pending + nonce, triggers checkpoint+compaction
  let saved_outer = j.clone_snapshot()
  j.wal_force_checkpoint = true
  j.record_pending(
    {
      request_id: "r107-retry-req",
      intent_digest: wb_wal_digest("r107-retry", 1),
      key_id: "r107-k",
      key_epoch: 1L,
    },
    @crypto_types.Sign,
    Some(retry_nonce),
    phys,
    1L,
    "ecdsa-custody-signer",
  )

  // Inject definite pre-rename failure during compacted checkpoint write!
  ffi_custody_test_set_fail_pre_rename_write(1)
  let mut flush_failed = false
  try {
    j.flush_to_sink(sink)
  } catch {
    _ => flush_failed = true
  }
  ffi_custody_test_set_fail_pre_rename_write(0)
  assert_true(flush_failed)
  assert_false(j.is_ambiguous_io_fenced())
  assert_eq(j.compaction_count(), comp_before)

  // Outer caller restores `saved_outer`: MUST restore pre-pending state cleanly WITHOUT fencing!
  j.restore_snapshot(saved_outer)
  assert_false(j.is_ambiguous_io_fenced())
  assert_eq(j.sequence_u64(), seq_before)
  assert_true(j.lookup_request("r107-retry-req") is None)
  assert_false(j.is_nonce_reserved(phys, retry_nonce))

  // Retry the exact same request + nonce -> MUST SUCCEED and compact durably!
  j.wal_force_checkpoint = true
  j.record_pending(
    {
      request_id: "r107-retry-req",
      intent_digest: wb_wal_digest("r107-retry", 1),
      key_id: "r107-k",
      key_epoch: 1L,
    },
    @crypto_types.Sign,
    Some(retry_nonce),
    phys,
    1L,
    "ecdsa-custody-signer",
  )
  j.flush_to_sink(sink)
  assert_true(j.compaction_count() > comp_before)
  assert_true(j.lookup_request("r107-retry-req") is Some(_))
  assert_true(j.is_nonce_reserved(phys, retry_nonce))
  sink.close()
  cleanup_test_custody_dir(dir)
}

///|
/// B-03, B-11, B-12, R1-27: Unified C error enum (mid-read directory swap -> ConflictDetected,
/// NEVER None), re-pin refusal on mismatched dev/ino, O_NOFOLLOW + owner/mode check on anchor dir,
/// and dirfd-anchored external-anchor stale-temp cleanup with validated configured basename.
test "B-03 & B-11 & B-12 & R1-27: dir swap mid-read ConflictDetected, re-pin refusal, mode check, and dirfd external temp cleanup" {
  let dir = "/tmp/selune-v030-custody-b03-jdir"
  let dir_moved = "/tmp/selune-v030-custody-b03-jdir-moved"
  let adir = "/tmp/selune-v030-custody-b03-adir"
  let adir_moved = "/tmp/selune-v030-custody-b03-adir-moved"
  let adir_other = "/tmp/selune-v030-custody-b03-adir-other"
  cleanup_test_custody_dir(dir)
  cleanup_test_custody_dir(dir_moved)
  cleanup_test_custody_dir(adir)
  cleanup_test_custody_dir(adir_moved)
  cleanup_test_custody_dir(adir_other)

  let seed = wb_seed(b'\xA8')
  let phys = compute_key_material_fingerprint(
    @utf8.encode("B03_R127_DIRFD_AUDIT_KEY_MAT_32!"),
  ).to_hex()

  // 1. B-12: Group/world-writable external anchor dir MUST be rejected!
  let adir_b = @utf8.encode(adir)
  assert_eq(ffi_custody_mkdir_p(adir_b, adir_b.length(), 0o700), 0)
  assert_eq(wbtest_chmod(adir, 0o777U), 0)
  let mut bad_mode_rejected = false
  try {
    let bad = FileJournalSink::open_with_anchor_path(dir, adir + "/custom.anchor")
    bad.close()
  } catch {
    _ => bad_mode_rejected = true
  }
  assert_true(bad_mode_rejected)
  assert_eq(wbtest_chmod(adir, 0o700U), 0)

  // 2. R1-27: Stale-temp cleanup removes ONLY configured basename `<custom.anchor>.tmp.*`
  //    in external anchor dir and leaves unrelated `other.anchor.tmp.*` untouched!
  native_atomic_write(adir + "/custom.anchor.tmp.123.1", b"stale-custom-anchor-tmp")
  native_atomic_write(adir + "/other.anchor.tmp.123.2", b"unrelated-other-tmp")
  let sink = FileJournalSink::open_with_anchor_path(dir, adir + "/custom.anchor")
  assert_true(native_read_all_opt(adir + "/custom.anchor.tmp.123.1") is None)
  assert_true(native_read_all_opt(adir + "/other.anchor.tmp.123.2") is Some(_))

  // 3. B-11: Re-pinning to the SAME `(dev, ino)` succeeds, re-pinning to a DIFFERENT dir
  //    returns `CUSTODY_FS_ERR_IDENTITY` (-4)!
  let adir_other_b = @utf8.encode(adir_other)
  assert_eq(ffi_custody_mkdir_p(adir_other_b, adir_other_b.length(), 0o700), 0)
  assert_eq(
    ffi_custody_pin_anchor_dir(sink.lock_fd, adir_b, adir_b.length(), 0),
    CUSTODY_FS_OK,
  )
  assert_eq(
    ffi_custody_pin_anchor_dir(sink.lock_fd, adir_other_b, adir_other_b.length(), 0),
    CUSTODY_FS_ERR_IDENTITY,
  )
  assert_eq(
    ffi_custody_pin_anchor_dir(sink.lock_fd, adir_b, adir_b.length(), 1),
    CUSTODY_FS_ERR_IDENTITY,
  )

  let j = CustodyJournal::new_with_seed(seed)
  j.upsert_key_meta("b03-k", phys, 1L, false)
  j.flush_to_sink(sink)

  // 4. R1-27 + B-03: Swap external anchor dir -> mid-read MUST return ConflictDetected (NEVER None!)
  //    AND `clean_stale_temps_at` MUST return `CUSTODY_FS_ERR_IDENTITY` (-4) without modifying either dir!
  let amov_b = @utf8.encode(adir_moved)
  assert_eq(ffi_custody_test_rename_path(adir_b, adir_b.length(), amov_b, amov_b.length()), 0)
  assert_eq(ffi_custody_mkdir_p(adir_b, adir_b.length(), 0o700), 0)
  native_atomic_write(adir + "/custom.anchor.tmp.999.1", b"replacement-dir-file")
  native_atomic_write(adir_moved + "/custom.anchor.tmp.999.2", b"original-dir-file")

  let mut read_anc_conflict = false
  try {
    let _ = native_read_all_opt_at(
      sink.lock_fd,
      sink.lock_file_path_bytes,
      sink.dir_path_bytes,
      sink.anchor_rel_bytes,
      true,
      sink.anchor_dir_bytes,
      sink.anchor_file_path,
    )
  } catch {
    err => read_anc_conflict = err.error_code() == @crypto_types.ConflictDetected
  }
  assert_true(read_anc_conflict)
  let clean_anc_rc = ffi_custody_clean_stale_temps_at(
    sink.lock_fd,
    sink.lock_file_path_bytes,
    sink.lock_file_path_bytes.length(),
    sink.dir_path_bytes,
    sink.dir_path_bytes.length(),
    1,
    sink.anchor_dir_bytes,
    sink.anchor_dir_bytes.length(),
    sink.anchor_rel_bytes,
    sink.anchor_rel_bytes.length(),
  )
  assert_eq(clean_anc_rc, CUSTODY_FS_ERR_IDENTITY)
  // Neither original nor replacement directory contents may be touched!
  assert_true(native_read_all_opt(adir + "/custom.anchor.tmp.999.1") is Some(_))
  assert_true(native_read_all_opt(adir_moved + "/custom.anchor.tmp.999.2") is Some(_))

  // 5. B-03: Swap journal dir -> mid-read of `journal.v3` MUST raise ConflictDetected (NEVER None!),
  //    AND WAL-open / WAL-unlink / stale-temp cleanup ALL return `CUSTODY_FS_ERR_IDENTITY` (-4)!
  let dir_b = @utf8.encode(dir)
  let dmov_b = @utf8.encode(dir_moved)
  assert_eq(ffi_custody_test_rename_path(dir_b, dir_b.length(), dmov_b, dmov_b.length()), 0)
  assert_eq(ffi_custody_mkdir_p(dir_b, dir_b.length(), 0o700), 0)
  let mut read_j_conflict = false
  try {
    let _ = native_read_all_opt_at(
      sink.lock_fd,
      sink.lock_file_path_bytes,
      sink.dir_path_bytes,
      sink.journal_rel_bytes,
      false,
      sink.anchor_dir_bytes,
      sink.journal_file_path,
    )
  } catch {
    err => read_j_conflict = err.error_code() == @crypto_types.ConflictDetected
  }
  assert_true(read_j_conflict)
  let dummy_stat : FixedArray[Int64] = FixedArray::make(8, 0L)
  assert_eq(
    ffi_custody_wal_open_at(
      sink.lock_fd,
      sink.lock_file_path_bytes,
      sink.lock_file_path_bytes.length(),
      sink.dir_path_bytes,
      sink.dir_path_bytes.length(),
      sink.wal_file_path_bytes,
      sink.wal_file_path_bytes.length(),
      dummy_stat,
    ),
    CUSTODY_FS_ERR_IDENTITY,
  )
  assert_eq(
    ffi_custody_wal_unlink_at(
      sink.lock_fd,
      sink.lock_file_path_bytes,
      sink.lock_file_path_bytes.length(),
      sink.dir_path_bytes,
      sink.dir_path_bytes.length(),
    ),
    CUSTODY_FS_ERR_IDENTITY,
  )

  sink.close()
  cleanup_test_custody_dir(dir)
  cleanup_test_custody_dir(dir_moved)
  cleanup_test_custody_dir(adir)
  cleanup_test_custody_dir(adir_moved)
  cleanup_test_custody_dir(adir_other)
}

///|
/// R1-04 closure control: submitting an unverified replacement snapshot directly through
/// public `DurableJournalSink::persist_snapshot` MUST fail closed with
/// `UnauthorizedOperation("wal_cleanup_requires_authenticated_compaction_proof")` BEFORE
/// modifying disk or unlinking `wal.v3`, preserving the existing/superseded `wal.v3`
/// byte-for-byte. Legitimate authenticated `restore_from_sink` / `flush_to_sink` mints the
/// package-private `AuthenticatedCompactionProof` and cleans up cleanly.
test "R1-04 native: unverified public persist_snapshot replacement preserves WAL byte-for-byte; authenticated restore cleans up" {
  let dir = "/tmp/selune-v030-custody-r104-compaction-proof"
  cleanup_test_custody_dir(dir)
  let seed = wb_seed(b'\x91')
  let phys = compute_key_material_fingerprint(
    @utf8.encode("R104_COMPACTION_PROOF_KEY_MAT_32"),
  ).to_hex()

  // 1. Establish base checkpoint + active WAL record on disk.
  let sink1 = FileJournalSink::open(dir)
  let j1 = CustodyJournal::new_with_seed(seed)
  j1.upsert_key_meta("k-r104", phys, 1L, false)
  j1.flush_to_sink(sink1)
  j1.record_pending(
    {
      request_id: "r104-req-1",
      intent_digest: wb_wal_digest("r104", 1),
      key_id: "k-r104",
      key_epoch: 1L,
    },
    @crypto_types.Sign,
    Some({ key_id: "k-r104", key_epoch: 1L, nonce_hex: wb_wal_nonce_hex(1) }),
    phys,
    1L,
    "ecdsa-custody-signer",
  )
  j1.flush_to_sink(sink1)
  let wal_before = match native_read_all_opt(dir + "/wal.v3") {
    Some(b) => b
    None => fail("expected active wal.v3 on disk")
  }
  assert_true(wal_before.length() > 0)

  // 2. Construct an unverified checkpoint replacement candidate (valid header & anchor
  //    continuity, but caller bypassed keyed authentication / `AuthenticatedCompactionProof`).
  let forged_j = j1.fork_detached_copy_for_test()
  forged_j.upsert_key_meta("k-r104-unverified", phys, 2L, false)
  let unverified_replacement = forged_j.export_framed_bytes()
  match
    DurableJournalSink::persist_snapshot(
      sink1,
      unverified_replacement,
      forged_j.sequence_u64(),
    ) {
    Err(CustodyRejected(code~, reason~, ..)) => {
      assert_eq(code, @crypto_types.UnauthorizedOperation)
      assert_eq(reason, "wal_cleanup_requires_authenticated_compaction_proof")
    }
    _ => fail("unverified public persist_snapshot replacement MUST be rejected")
  }
  // Verify `wal.v3` is preserved BYTE-FOR-BYTE and sink anchor did not advance!
  let wal_after_unverified = match native_read_all_opt(dir + "/wal.v3") {
    Some(b) => b
    None => fail("unverified persist_snapshot MUST NOT unlink wal.v3")
  }
  assert_eq(wal_after_unverified, wal_before)
  assert_eq(sink1.high_water_sequence(), j1.sequence_u64())

  // 2b. R1-04 full-bundle atomic replacement (`wal_part.length() > 0`):
  //     Construct a valid-ancestor `base_part + wal_part` bundle (both with forged
  //     key and with legitimate key) and submit directly via public `persist_snapshot`
  //     WITHOUT `AuthenticatedCompactionProof`. MUST fail closed BEFORE modifying
  //     disk, preserving `journal.v3`, `wal.v3`, and `journal.v3.anchor` byte-for-byte!
  let journal_before_bundle = match native_read_all_opt(dir + "/journal.v3") {
    Some(b) => b
    None => fail("expected active journal.v3 on disk")
  }
  let anchor_before_bundle = match native_read_all_opt(dir + "/journal.v3.anchor") {
    Some(b) => b
    None => fail("expected active journal.v3.anchor on disk")
  }
  let bundle_base_bytes = forged_j.export_framed_bytes()
  let bundle_base_dig = sha256_digest32(bundle_base_bytes)
  let wrong_bundle_key = derive_standalone_journal_auth_key(wb_seed(b'\x99'))
  let (wb_in, wb_out) = build_hmac_base_states(
    wrong_bundle_key,
    @utf8.encode("selune:custody:wal-mac:v3:"),
  )
  let forged_bundle_wal = encode_wal_record_fast(
    digest32_from_hex(forged_j.lineage_id()).unwrap().to_bytes(),
    wb_in,
    wb_out,
    forged_j.sequence_u64() + 2UL,
    forged_j.revocation_count(),
    bundle_base_dig,
    [
      WalOpRecordPending(
        {
          request_id: "r104-forged-bundle-req",
          intent_digest: wb_wal_digest("r104-bundle", 1),
          key_id: "k-r104",
          key_epoch: 1L,
        },
        @crypto_types.Sign,
        Some({ key_id: "k-r104", key_epoch: 1L, nonce_hex: wb_wal_nonce_hex(9) }),
        phys,
        1L,
        "ecdsa-custody-signer",
      ),
    ],
  )
  zeroize_fixed(wrong_bundle_key)
  let unverified_bundle = Bytes::from_iter(
    bundle_base_bytes.iter().concat(forged_bundle_wal.iter()),
  )
  let unverified_bundle_seq = forged_j.sequence_u64() + 2UL
  match
    DurableJournalSink::persist_snapshot(
      sink1,
      unverified_bundle,
      unverified_bundle_seq,
    ) {
    Err(CustodyRejected(code~, reason~, ..)) => {
      assert_eq(code, @crypto_types.UnauthorizedOperation)
      assert_eq(reason, "wal_cleanup_requires_authenticated_compaction_proof")
    }
    _ => fail("unverified public full-bundle persist_snapshot MUST be rejected")
  }
  // Verify `wal.v3`, `journal.v3`, and `.anchor` are ALL preserved BYTE-FOR-BYTE!
  assert_eq(native_read_all_opt(dir + "/wal.v3"), Some(wal_before))
  assert_eq(native_read_all_opt(dir + "/journal.v3"), Some(journal_before_bundle))
  assert_eq(native_read_all_opt(dir + "/journal.v3.anchor"), Some(anchor_before_bundle))
  assert_eq(sink1.high_water_sequence(), j1.sequence_u64())

  // Also test a validly-HMAC'd full bundle without proof -> still rejected, WAL intact;
  // then verify authenticated `with_authenticated_compaction_proof` admits full-bundle replacement
  // on a fresh copy sink.
  let real_bundle_key = derive_standalone_journal_auth_key(seed)
  let (rb_in, rb_out) = build_hmac_base_states(
    real_bundle_key,
    @utf8.encode("selune:custody:wal-mac:v3:"),
  )
  let valid_bundle_wal = encode_wal_record_fast(
    digest32_from_hex(forged_j.lineage_id()).unwrap().to_bytes(),
    rb_in,
    rb_out,
    forged_j.sequence_u64() + 2UL,
    forged_j.revocation_count(),
    bundle_base_dig,
    [
      WalOpRecordPending(
        {
          request_id: "r104-valid-bundle-req",
          intent_digest: wb_wal_digest("r104-bundle", 2),
          key_id: "k-r104",
          key_epoch: 1L,
        },
        @crypto_types.Sign,
        Some({ key_id: "k-r104", key_epoch: 1L, nonce_hex: wb_wal_nonce_hex(10) }),
        phys,
        1L,
        "ecdsa-custody-signer",
      ),
    ],
  )
  zeroize_fixed(real_bundle_key)
  let valid_bundle = Bytes::from_iter(
    bundle_base_bytes.iter().concat(valid_bundle_wal.iter()),
  )
  match
    DurableJournalSink::persist_snapshot(
      sink1,
      valid_bundle,
      unverified_bundle_seq,
    ) {
    Err(CustodyRejected(code~, reason~, ..)) => {
      assert_eq(code, @crypto_types.UnauthorizedOperation)
      assert_eq(reason, "wal_cleanup_requires_authenticated_compaction_proof")
    }
    _ => fail("unprovenanced public full-bundle persist_snapshot MUST be rejected even with valid MAC")
  }
  assert_eq(native_read_all_opt(dir + "/wal.v3"), Some(wal_before))
  assert_eq(sink1.high_water_sequence(), j1.sequence_u64())

  // Positive control: sealed `AuthenticatedCompactionProof` permits authenticated full-bundle
  // replacement on a dedicated scratch dir with existing WAL!
  let dir_bundle_ok = "/tmp/selune-v030-custody-r104-bundle-proof-ok"
  cleanup_test_custody_dir(dir_bundle_ok)
  let init_bundle_dir = FileJournalSink::open(dir_bundle_ok)
  init_bundle_dir.close()
  native_atomic_write(dir_bundle_ok + "/journal.v3", journal_before_bundle)
  native_atomic_write(dir_bundle_ok + "/wal.v3", wal_before)
  native_atomic_write(dir_bundle_ok + "/journal.v3.anchor", anchor_before_bundle)
  let sink_bundle_ok = FileJournalSink::open(dir_bundle_ok)
  let pre_anc = sink_bundle_ok.read_anchor().unwrap()
  let bundle_proof = j1.verify_and_mint_compaction_proof(
    valid_bundle,
    pre_anc,
    sink_bundle_ok.high_water_sequence(),
  ) catch {
    err => fail("bundle_proof failed: " + err.safe_summary())
  }
  assert_true(
    with_authenticated_compaction_proof(bundle_proof, fn() {
      DurableJournalSink::persist_snapshot(
        sink_bundle_ok,
        valid_bundle,
        unverified_bundle_seq,
      )
    })
      is Ok(_),
  )
  assert_eq(sink_bundle_ok.high_water_sequence(), unverified_bundle_seq)
  assert_eq(native_read_all_opt(dir_bundle_ok + "/wal.v3"), Some(valid_bundle_wal))
  sink_bundle_ok.close()
  cleanup_test_custody_dir(dir_bundle_ok)

  // 3. Crash-style superseded WAL scenario: write compacted `journal.v3` + `.anchor`
  //    while leaving the superseded `wal.v3` on disk, then verify direct public
  //    `persist_snapshot` (same-seq idempotent cleanup) ALSO fails closed without
  //    unlinking the superseded `wal.v3`!
  let j_comp = j1.fork_detached_copy_for_test()
  let _ = j_comp.mark_resolved("r104-req-1", wb_wal_digest("r104-out", 1))
  let _ = j_comp.compact()
  let comp_bytes = j_comp.export_framed_bytes()
  let comp_meta = extract_snapshot_anchor_meta(comp_bytes).unwrap()
  let comp_container = format_journal_file_v3(comp_meta.anchor, comp_bytes)
  let comp_ext_anchor = format_external_anchor_v1({
    lineage_id: comp_meta.anchor.lineage_id,
    seq_no: comp_meta.anchor.high_water_seq,
    chain_head_sha256: comp_meta.anchor.last_snapshot_digest,
    revocation_count: comp_meta.revocation_count,
  })
  sink1.close()
  native_atomic_write(dir + "/journal.v3", comp_container)
  native_atomic_write(dir + "/journal.v3.anchor", comp_ext_anchor)

  let sink2 = FileJournalSink::open(dir)
  // Direct public `persist_snapshot` on the superseded-WAL state MUST fail closed!
  match
    DurableJournalSink::persist_snapshot(
      sink2,
      comp_bytes,
      comp_meta.anchor.high_water_seq,
    ) {
    Err(CustodyRejected(code~, reason~, ..)) => {
      assert_eq(code, @crypto_types.UnauthorizedOperation)
      assert_eq(reason, "wal_cleanup_requires_authenticated_compaction_proof")
    }
    _ => fail("direct public persist_snapshot MUST NOT unlink superseded WAL without proof")
  }
  let wal_still_intact = match native_read_all_opt(dir + "/wal.v3") {
    Some(b) => b
    None => fail("superseded wal.v3 MUST stay byte-for-byte intact without proof")
  }
  assert_eq(wal_still_intact, wal_before)

  // 4. Legitimate keyed-authenticated `restore_from_sink` mints `AuthenticatedCompactionProof`
  //    and cleans up the superseded WAL cleanly!
  let recovered = CustodyJournal::restore_from_sink(sink2, seed)
  assert_eq(recovered.sequence_u64(), comp_meta.anchor.high_water_seq)
  assert_true(native_read_all_opt(dir + "/wal.v3") is None)

  sink2.close()
  cleanup_test_custody_dir(dir)
}

///|
/// R1-06 & B-09 closure control:
/// - Immutable sealed `RollbackToken` (zero public setters) restores state cleanly,
///   preserves `has_superseded_wal_binding` across cold backups, and rejects foreign
///   or stale/already-consumed tokens BEFORE any journal state mutation.
/// - Same-owner `clone_snapshot()` token rejects public mutators (`set_compaction_threshold`,
///   `record_holder_transfer`, `upsert_key_meta`, `compact`), marks token tampered, and
///   causes `restore_snapshot` to reject BEFORE any state mutation on the owner journal.
/// - Direct scalar tampering on a same-owner token and passing a detached mutable clone
///   (`is_undo_token == false`) are BOTH rejected BEFORE any state mutation.
/// - O(1) duplicate-id rollback via `entry_prev_same_id` restores earlier request indices.
test "R1-06 & B-09 native: sealed immutable RollbackToken, same-owner token integrity rejection, cold backup superseded-WAL flag, and O(1) entry index pop" {
  let seed = wb_seed(b'\x92')
  let phys = compute_key_material_fingerprint(
    @utf8.encode("R106_ROLLBACK_TOKEN_KEY_MATER_32"),
  ).to_hex()

  // 1. Sealed `RollbackToken` round-trip + cold backup preserving `has_superseded_wal_binding`
  let j = CustodyJournal::new_with_seed(seed)
  j.upsert_key_meta("k-r106", phys, 1L, false)
  j.has_superseded_wal_binding = true
  let seq_before = j.sequence_u64()
  let tok = j.capture_rollback_token()
  assert_eq(tok.sequence_u64(), seq_before)
  assert_eq(tok.lineage_id(), j.lineage_id())
  assert_true(tok.export_framed_bytes().length() > 0)
  // Trigger a cold backup inside the active savepoint and flip `has_superseded_wal_binding`.
  j.has_superseded_wal_binding = false
  let _ = j.compact()
  assert_false(j.has_superseded_wal_binding)
  assert_true(j.sequence_u64() > seq_before)
  j.restore_rollback_token(tok)
  assert_eq(j.sequence_u64(), seq_before)
  assert_true(j.has_superseded_wal_binding)
  assert_false(j.is_ambiguous_io_fenced())

  // Reusing the already-consumed `RollbackToken` MUST fail closed BEFORE any state mutation!
  j.upsert_key_meta("k-r106-after", phys, 1L, false)
  let seq_after = j.sequence_u64()
  let keys_after = j.key_metas().length()
  j.restore_rollback_token(tok)
  assert_true(j.is_ambiguous_io_fenced())
  assert_eq(j.sequence_u64(), seq_after)
  assert_eq(j.key_metas().length(), keys_after)

  // 2. Same-owner `clone_snapshot()` token mutation negative control (`R1-06`):
  //    calling public mutators on the token fails closed & taints it so `restore_snapshot`
  //    refuses rollback BEFORE any state change on the owning journal!
  let j2 = CustodyJournal::new_with_seed(seed)
  j2.upsert_key_meta("k-owner", phys, 1L, false)
  let saved_tok = j2.clone_snapshot()
  let mut mut_rejected = false
  try {
    saved_tok.set_compaction_threshold(4096)
  } catch {
    CustodyRejected(code~, reason~, ..) =>
      mut_rejected = code == @crypto_types.ForbiddenCapability &&
        reason == "rollback_token_is_immutable"
    _ => ()
  }
  assert_true(mut_rejected)
  let mut transfer_rejected = false
  try {
    let _ = saved_tok.record_holder_transfer(99L)
  } catch {
    CustodyRejected(code~, reason~, ..) =>
      transfer_rejected = code == @crypto_types.ForbiddenCapability &&
        reason == "rollback_token_is_immutable"
    _ => ()
  }
  assert_true(transfer_rejected)
  // Mutate the owner journal, then attempt rollback with the tainted same-owner token.
  j2.record_pending(
    {
      request_id: "r106-live-req",
      intent_digest: wb_wal_digest("r106", 2),
      key_id: "k-owner",
      key_epoch: 1L,
    },
    @crypto_types.Sign,
    None,
    phys,
    1L,
    "ecdsa-custody-signer",
  )
  let live_seq = j2.sequence_u64()
  let live_entries = j2.entry_count()
  j2.restore_snapshot(saved_tok)
  assert_true(j2.is_ambiguous_io_fenced())
  // ZERO state rollback occurred on `j2` before rejection!
  assert_eq(j2.sequence_u64(), live_seq)
  assert_eq(j2.entry_count(), live_entries)
  assert_true(j2.lookup_request("r106-live-req") is Some(_))

  // 3. Direct internal scalar tamper on a same-owner token (without calling a setter)
  //    MUST ALSO be caught by owner-side `UndoCapturedScalars` integrity check!
  let j3 = CustodyJournal::new_with_seed(seed)
  j3.upsert_key_meta("k-owner3", phys, 1L, false)
  let tok3 = j3.clone_snapshot()
  tok3.holder_transfer_epoch = 777L
  j3.record_pending(
    {
      request_id: "r106-j3-req",
      intent_digest: wb_wal_digest("r106", 3),
      key_id: "k-owner3",
      key_epoch: 1L,
    },
    @crypto_types.Sign,
    None,
    phys,
    1L,
    "ecdsa-custody-signer",
  )
  let j3_seq = j3.sequence_u64()
  j3.restore_snapshot(tok3)
  assert_true(j3.is_ambiguous_io_fenced())
  assert_eq(j3.sequence_u64(), j3_seq)
  assert_eq(j3.current_holder_epoch(), 1L)

  // 4. Detached mutable clone (`is_undo_token == false`) MUST be rejected by `restore_snapshot`!
  let j4 = CustodyJournal::new_with_seed(seed)
  j4.upsert_key_meta("k-owner4", phys, 1L, false)
  let detached = j4.fork_detached_copy_for_test()
  j4.upsert_key_meta("k-owner4-next", phys, 2L, false)
  let j4_seq = j4.sequence_u64()
  j4.restore_snapshot(detached)
  assert_true(j4.is_ambiguous_io_fenced())
  assert_eq(j4.sequence_u64(), j4_seq)

  // 5. B-09: O(1) `entry_prev_same_id` index restoration across unique + duplicate request IDs
  let j5 = CustodyJournal::new_with_seed(seed)
  j5.upsert_key_meta("k-b09", phys, 1L, false)
  for k = 0; k < 16; k = k + 1 {
    j5.record_pending(
      {
        request_id: "b09-uniq-" + k.to_string(),
        intent_digest: wb_wal_digest("b09", k),
        key_id: "k-b09",
        key_epoch: 1L,
      },
      @crypto_types.Sign,
      None,
      phys,
      1L,
      "ecdsa-custody-signer",
    )
  }
  let tok5 = j5.capture_rollback_token()
  // Push a duplicate-id entry (simulating replay/import edge) + unique entries, then roll back.
  let dup_idx = j5.entries.length()
  j5.undo_ops.push(UndoTruncateEntries(dup_idx))
  j5.entries.push({ ..j5.entries[3], dispatched: true })
  j5.index_entry_at(dup_idx)
  assert_eq(j5.entry_prev_same_id[dup_idx], 3)
  assert_eq(j5.entry_index.get("b09-uniq-3"), Some(dup_idx))
  j5.record_pending(
    {
      request_id: "b09-post-tok",
      intent_digest: wb_wal_digest("b09", 99),
      key_id: "k-b09",
      key_epoch: 1L,
    },
    @crypto_types.Sign,
    None,
    phys,
    1L,
    "ecdsa-custody-signer",
  )
  j5.restore_rollback_token(tok5)
  assert_eq(j5.entry_count(), 16)
  assert_eq(j5.entry_prev_same_id.length(), 16)
  assert_eq(j5.entry_index.get("b09-uniq-3"), Some(3))
  assert_true(j5.lookup_request("b09-post-tok") is None)
  assert_eq(j5.lookup_request("b09-uniq-3").unwrap().dispatched, false)
}

///|
/// B-03 closure control: mechanically ties every MoonBit `CUSTODY_FS_*` constant to the
/// C `custody_fs_rc_t` enum (including `-8 CUSTODY_FS_ERR_WAL_SIZE`) and verifies negative
/// lengths return `CUSTODY_FS_ERR_IO` (-1) while WAL size mismatch returns `-8`.
test "B-03 native: C enum parity with MoonBit constants, ERR_WAL_SIZE (-8), and negative len -> ERR_IO (-1)" {
  assert_eq(ffi_custody_rc_code(0), CUSTODY_FS_OK)
  assert_eq(ffi_custody_rc_code(1), CUSTODY_FS_ERR_IO)
  assert_eq(ffi_custody_rc_code(2), CUSTODY_FS_ERR_AMBIGUOUS)
  assert_eq(ffi_custody_rc_code(3), CUSTODY_FS_ERR_NOT_FOUND)
  assert_eq(ffi_custody_rc_code(4), CUSTODY_FS_ERR_IDENTITY)
  assert_eq(ffi_custody_rc_code(5), CUSTODY_FS_ERR_FORK)
  assert_eq(ffi_custody_rc_code(6), CUSTODY_FS_ERR_TOO_LARGE)
  assert_eq(ffi_custody_rc_code(7), CUSTODY_FS_ERR_LOCKED)
  assert_eq(ffi_custody_rc_code(8), CUSTODY_FS_ERR_WAL_SIZE)
  assert_eq(CUSTODY_FS_ERR_WAL_SIZE, -8)

  let dir = "/tmp/selune-v030-custody-b03-parity"
  cleanup_test_custody_dir(dir)
  let sink = FileJournalSink::open(dir)
  let dummy = b"12345678"
  // Negative data_len on `atomic_write_at` -> `CUSTODY_FS_ERR_IO` (-1), NOT `-6`
  assert_eq(
    ffi_custody_atomic_write_at(
      sink.lock_fd,
      sink.lock_file_path_bytes,
      sink.lock_file_path_bytes.length(),
      sink.dir_path_bytes,
      sink.dir_path_bytes.length(),
      sink.journal_rel_bytes,
      sink.journal_rel_bytes.length(),
      sink.journal_file_path_bytes,
      sink.journal_file_path_bytes.length(),
      0,
      sink.anchor_dir_bytes,
      sink.anchor_dir_bytes.length(),
      dummy,
      -5,
    ),
    CUSTODY_FS_ERR_IO,
  )
  // Negative cap on `read_file_at` -> `CUSTODY_FS_ERR_IO` (-1), NOT `-6`
  let rbuf : FixedArray[Byte] = FixedArray::make(16, b'\x00')
  let rsz : FixedArray[Int32] = FixedArray::make(1, -1)
  assert_eq(
    ffi_custody_read_file_at(
      sink.lock_fd,
      sink.lock_file_path_bytes,
      sink.lock_file_path_bytes.length(),
      sink.dir_path_bytes,
      sink.dir_path_bytes.length(),
      sink.journal_rel_bytes,
      sink.journal_rel_bytes.length(),
      0,
      sink.anchor_dir_bytes,
      sink.anchor_dir_bytes.length(),
      rbuf,
      -2,
      rsz,
    ),
    CUSTODY_FS_ERR_IO,
  )
  // WAL expected_wal_size mismatch -> `CUSTODY_FS_ERR_WAL_SIZE` (-8)
  let wstat : FixedArray[Int64] = FixedArray::make(8, 0L)
  let wfd = ffi_custody_wal_open_at(
    sink.lock_fd,
    sink.lock_file_path_bytes,
    sink.lock_file_path_bytes.length(),
    sink.dir_path_bytes,
    sink.dir_path_bytes.length(),
    sink.wal_file_path_bytes,
    sink.wal_file_path_bytes.length(),
    wstat,
  )
  assert_true(wfd >= 0)
  assert_eq(
    ffi_custody_wal_append_at(
      sink.lock_fd,
      sink.lock_file_path_bytes,
      sink.lock_file_path_bytes.length(),
      sink.dir_path_bytes,
      sink.dir_path_bytes.length(),
      wfd,
      sink.wal_file_path_bytes,
      sink.wal_file_path_bytes.length(),
      dummy,
      dummy.length(),
      42L,
      wstat,
    ),
    CUSTODY_FS_ERR_WAL_SIZE,
  )
  let _ = ffi_custody_wal_close(wfd)
  sink.close()
  cleanup_test_custody_dir(dir)
}
