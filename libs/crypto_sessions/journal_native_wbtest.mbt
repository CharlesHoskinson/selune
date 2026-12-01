///|
/// Native POSIX atomic fsynced file-backed `DurableJournalStore::open_file` restart
/// durability, exclusive `flock(2)` Probe H defense, Probe S rollback defense,
/// random `lineage_id`, on-disk divergence guard, and file-only `restore_latest`
/// tests (compiled on `native` target only).

///|
#borrow(path_buf)
extern "c" fn ffi_csess_wal_unlink_test(
  path_buf : Bytes,
  path_len : Int32,
) -> Int32 = "csess_wal_unlink"

///|
fn wal_io_unlink(path : String) -> Unit raise SessionError {
  let path_bytes = Bytes::from_array(utf8_bytes(path))
  let rc = ffi_csess_wal_unlink_test(path_bytes, path_bytes.length())
  if rc != 0 {
    raise JournalPersistFailed(
      "unlink failed for durable journal file: " + path,
    )
  }
}

///|
fn wal_cleanup(path : String) -> Unit raise SessionError {
  wal_io_unlink(path)
  wal_io_unlink(path + ".lock")
}

///|
test "RB-22 (native POSIX WAL): restart-durable open_file defeats probe S rollback and restores purely from disk" {
  assert_true(native_durable_file_wal_available())
  let wal_path = "/tmp/selune-v030-sessions-probe-s.wal"
  wal_cleanup(wal_path)

  let ceiling = @ct.ResourceCeiling::default_v030()
  let profile = ThresholdProfile::frost_ed25519(
    "frost-posix-wal-2of3",
    2,
    3,
    RequireFullSigningSetOrRetry,
    ceiling,
  )
  let dealt = deal_threshold_keys(
    seed32("posix-wal-probe-s-dealer"),
    2,
    "coord-1",
    ["alice", "bob", "carol"],
    1L,
  )
  let msg = sha256_utf8("posix-wal-probe-s-msg")
  let c1 = CoordinatorSession::new(
    dealt.coordinator_credentials(),
    profile,
    "sess-probe-s",
    1,
    msg,
    dealt.group_keys(),
  )
  let c2 = CoordinatorSession::new(
    dealt.coordinator_credentials(),
    profile,
    "sess-probe-s",
    1,
    msg,
    dealt.group_keys(),
  )

  let creds_a = dealt.credentials_for("alice")
  let creds_b = dealt.credentials_for("bob")
  let creds_c = dealt.credentials_for("carol")
  let n_a = make_nonce(creds_a.key_id(), 1L, "posix-nonce-a0")

  // Process run #1: open real exclusively locked, fsynced POSIX WAL file on disk.
  let store_a_run1 = DurableJournalStore::open_file(wal_path)
  assert_true(store_a_run1.is_file_backed())
  assert_false(store_a_run1.is_closed())
  assert_eq(store_a_run1.high_water_seq(), 0L)
  let orig_lineage = store_a_run1.lineage_id()

  let prov_a1 = SessionProvider::new(
    creds_a,
    [("a0", n_a), ("a0-rec", n_a)],
    [dealt.policy_for("alice")],
    ceiling,
    store_a_run1,
  )
  let prov_b = SessionProvider::new(
    creds_b,
    [("b0", make_nonce(creds_b.key_id(), 1L, "posix-b0"))],
    [dealt.policy_for("bob")],
    ceiling,
    DurableJournalStore::new(),
  )
  let prov_c = SessionProvider::new(
    creds_c,
    [("c0", make_nonce(creds_c.key_id(), 1L, "posix-c0"))],
    [dealt.policy_for("carol")],
    ceiling,
    DurableJournalStore::new(),
  )

  let ctx_a = c1.signer_context("alice")
  let s_a = prov_a1.reserve("a0", ctx_a) // seq 1 written & fsynced
  let cmt_a = s_a.publish() // seq 2 written & fsynced
  let older_snap = prov_a1.export_journal() // seq 2, phase Committed
  assert_eq(older_snap.seq, 2L)

  let s_b = prov_b.reserve("b0", c1.signer_context("bob"))
  let s_c = prov_c.reserve("c0", c2.signer_context("carol"))
  assert_eq(c1.receive_commitment(cmt_a), Accepted)
  assert_eq(c1.receive_commitment(s_b.publish()), Accepted)
  assert_eq(c2.receive_commitment(cmt_a), Accepted)
  assert_eq(c2.receive_commitment(s_c.publish()), Accepted)

  let pkgs_c1 = c1.begin_round2()
  let _pkgs_c2 = c2.begin_round2()

  // Alice begins & completes Share #1 under c1 ({alice, bob}): seq 3, seq 4 atomically fsynced!
  let pkg_a1 = find_pkg(pkgs_c1, "alice")
  let req_a1 = s_a.begin(pkg_a1)
  let snap_pending = prov_a1.export_journal() // seq 3, phase Pending
  let out1 = s_a.complete(req_a1)
  let snap_spent = prov_a1.export_journal() // seq 4, phase Spent
  assert_eq(store_a_run1.high_water_seq(), 4L)
  assert_false(out1.idempotent_replay)

  // Process run #1 exits cleanly (releases exclusive flock on <wal_path>.lock).
  store_a_run1.close()
  assert_true(store_a_run1.is_closed())

  // Process restart #2: reopen purely from POSIX file on disk (ZERO in-memory snapshot needed!).
  let store_a_run2 = DurableJournalStore::open_file(wal_path)
  assert_eq(store_a_run2.lineage_id(), orig_lineage)
  assert_eq(store_a_run2.high_water_seq(), 4L)
  assert_eq(store_a_run2.last_checksum(), snap_spent.checksum)
  assert_true(store_a_run2.latest_snapshot() is Some(_))

  // Probe S attack 1: restoring older_snap (seq 2) onto reopened POSIX file -> RollbackRejected!
  let mut err_old_file = false
  try {
    let _ = SessionProvider::restore_from_journal(
      creds_a, older_snap, store_a_run2,
    )
  } catch {
    RollbackRejected(_) => err_old_file = true
    _ => fail("expected RollbackRejected on reopened POSIX file for seq 2")
  }
  assert_true(err_old_file)

  // Probe S attack 2: restoring snap_pending (seq 3) onto reopened POSIX file -> RollbackRejected!
  let mut err_pending_file = false
  try {
    let _ = SessionProvider::restore_from_journal(
      creds_a, snap_pending, store_a_run2,
    )
  } catch {
    RollbackRejected(_) => err_pending_file = true
    _ => fail("expected RollbackRejected on reopened POSIX file for seq 3")
  }
  assert_true(err_pending_file)

  // Probe S attack 3: restoring older_snap onto a brand-new empty DurableJournalStore::new() -> RollbackRejected!
  let mut err_fresh_mem = false
  try {
    let _ = SessionProvider::restore_from_journal(
      creds_a,
      older_snap,
      DurableJournalStore::new(),
    )
  } catch {
    RollbackRejected(_) => err_fresh_mem = true
    _ => fail("expected RollbackRejected for lineage mismatch on fresh store")
  }
  assert_true(err_fresh_mem)

  // Real file-only restart via `restore_latest` (ZERO in-memory snapshot passed!):
  // Recovers Spent state directly from disk and replays exact share idempotently!
  let prov_a2 = SessionProvider::restore_latest(creds_a, store_a_run2)
  let s_a2 = prov_a2.recover_signer("a0-rec", ctx_a)
  let replay = s_a2.finish_or_recover_share()
  assert_true(replay.idempotent_replay)
  assert_eq(replay.receipt, out1.receipt)
  store_a_run2.close()

  // On-disk corruption detection: flip 1 byte in the POSIX WAL file -> CorruptedJournal!
  let raw_on_disk = wal_io_read_file(wal_path).unwrap()
  wal_io_atomic_write(wal_path, flip_bit(raw_on_disk, 60, 1))
  let mut err_corrupt_file = false
  try {
    let _ = DurableJournalStore::open_file(wal_path)
  } catch {
    CorruptedJournal(_) => err_corrupt_file = true
    _ => fail("expected CorruptedJournal on corrupted POSIX WAL file")
  }
  assert_true(err_corrupt_file)

  wal_cleanup(wal_path)
}

///|
test "RB-22 (native POSIX WAL): real file-only crash BEFORE spend resumes via restore_latest and persists seq 5" {
  let wal_path = "/tmp/selune-v030-sessions-pre-spend.wal"
  wal_cleanup(wal_path)

  let ceiling = @ct.ResourceCeiling::default_v030()
  let profile = ThresholdProfile::frost_ed25519(
    "frost-posix-pre-spend",
    2,
    3,
    AllowThresholdSubset,
    ceiling,
  )
  let dealt = deal_threshold_keys(
    seed32("posix-pre-spend-dealer"),
    2,
    "coord-1",
    ["alice", "bob", "carol"],
    1L,
  )
  let msg = sha256_utf8("posix-pre-spend-msg")
  let coord = CoordinatorSession::new(
    dealt.coordinator_credentials(),
    profile,
    "sess-pre-spend",
    1,
    msg,
    dealt.group_keys(),
  )
  let creds_a = dealt.credentials_for("alice")
  let creds_b = dealt.credentials_for("bob")
  let n_a = make_nonce(creds_a.key_id(), 1L, "pre-a0")

  let store1 = DurableJournalStore::open_file(wal_path)
  let prov_a1 = SessionProvider::new(
    creds_a,
    [("a0", n_a)],
    [dealt.policy_for("alice")],
    ceiling,
    store1,
  )
  let prov_b = SessionProvider::new(
    creds_b,
    [("b0", make_nonce(creds_b.key_id(), 1L, "pre-b0"))],
    [dealt.policy_for("bob")],
    ceiling,
    DurableJournalStore::new(),
  )
  let ctx_a = coord.signer_context("alice")
  let s_a = prov_a1.reserve("a0", ctx_a)
  let s_b = prov_b.reserve("b0", coord.signer_context("bob"))
  assert_eq(coord.receive_commitment(s_a.publish()), Accepted)
  assert_eq(coord.receive_commitment(s_b.publish()), Accepted)
  let pkgs = coord.begin_round2()
  let _lost_req = s_a.begin(find_pkg(pkgs, "alice"))
  let snap_pending_stale = prov_a1.export_journal() // seq 3 (only kept to test rollback block later)
  assert_eq(snap_pending_stale.seq, 3L)
  // Simulate crash: close run-1 store, discard prov_a1 & volatile handles completely!
  store1.close()

  // Restart #2 purely from the POSIX WAL file on disk via `restore_latest`!
  let store2 = DurableJournalStore::open_file(wal_path)
  assert_eq(store2.high_water_seq(), 3L)
  let prov_a2 = SessionProvider::restore_latest(creds_a, store2)
  let s_a2 = prov_a2.recover_signer("a0", ctx_a)
  let out_a = match s_a2.reconcile_after_crash() {
    ResumePending(req) => s_a2.complete(req) // restore_request (seq 4) + complete (seq 5)
    _ => fail("expected ResumePending from on-disk WAL restart")
  }
  assert_false(out_a.idempotent_replay)
  assert_eq(store2.high_water_seq(), 5L)
  // Verify sealed_nonce_salt was wiped when transitioning to Spent.
  let spent_entry = prov_a2.entry_snapshot(n_a).unwrap()
  assert_eq(spent_entry.phase, Spent)
  assert_eq(spent_entry.sealed_nonce_salt.length(), 0)
  store2.close()

  // Restart #3 from disk: high_water_seq is 5, snap_pending_stale (seq 3) is permanently blocked,
  // and `restore_latest` recovers AlreadySpent idempotently!
  let store3 = DurableJournalStore::open_file(wal_path)
  assert_eq(store3.high_water_seq(), 5L)
  let mut blocked = false
  try {
    let _ = SessionProvider::restore_from_journal(
      creds_a, snap_pending_stale, store3,
    )
  } catch {
    RollbackRejected(_) => blocked = true
    _ => fail("expected RollbackRejected after post-recovery completion")
  }
  assert_true(blocked)
  let prov_a3 = SessionProvider::restore_latest(creds_a, store3)
  let s_a3 = prov_a3.recover_signer("a0", ctx_a)
  match s_a3.reconcile_after_crash() {
    AlreadySpent(rcpt) => assert_eq(rcpt, out_a.receipt)
    _ => fail("expected AlreadySpent on restart #3")
  }
  store3.close()

  let out_b = s_b.complete(s_b.begin(find_pkg(pkgs, "bob")))
  assert_eq(coord.receive_share(out_a.receipt), Accepted)
  assert_eq(coord.receive_share(out_b.receipt), Accepted)
  let sig = coord.try_finalize()
  sig.verify()
  ed25519_verify_strict(
    dealt.group_keys().group_public_key(),
    msg.to_bytes(),
    sig.signature_bytes,
  )

  wal_cleanup(wal_path)
}

///|
test "RB-22 (native POSIX WAL, Probe H + Note 9): exclusive flock blocks concurrent handle, random lineage, and on-disk divergence guard" {
  let wal_path = "/tmp/selune-v030-sessions-probe-h.wal"
  wal_cleanup(wal_path)

  let ceiling = @ct.ResourceCeiling::default_v030()
  let profile = ThresholdProfile::frost_ed25519(
    "frost-posix-probe-h",
    2,
    3,
    AllowThresholdSubset,
    ceiling,
  )
  let dealt = deal_threshold_keys(
    seed32("posix-probe-h-dealer"),
    2,
    "coord-1",
    ["alice", "bob", "carol"],
    1L,
  )
  let msg = sha256_utf8("posix-probe-h-msg")
  let coord = CoordinatorSession::new(
    dealt.coordinator_credentials(),
    profile,
    "sess-probe-h",
    1,
    msg,
    dealt.group_keys(),
  )
  let creds_a = dealt.credentials_for("alice")
  let creds_b = dealt.credentials_for("bob")
  let n_a = make_nonce(creds_a.key_id(), 1L, "probe-h-a0")

  // 1. Open primary handle holding exclusive flock(LOCK_EX | LOCK_NB) on <wal_path>.lock.
  let store1 = DurableJournalStore::open_file(wal_path)
  let lineage1 = store1.lineage_id()

  // 2. Probe H attack: concurrent second open_file(same_path) MUST immediately fail
  //    with JournalLockedByActiveProcess (ProtocolErrorCode::ConflictDetected)!
  let mut locked_err = false
  try {
    let _ = DurableJournalStore::open_file(wal_path)
  } catch {
    JournalLockedByActiveProcess(_) as e => {
      assert_eq(e.error_code(), @ct.ProtocolErrorCode::ConflictDetected)
      locked_err = true
    }
    _ =>
      fail(
        "expected JournalLockedByActiveProcess on concurrent open_file (Probe H)",
      )
  }
  assert_true(locked_err)

  // 3. Primary handle continues normally through seq 1 (Reserved) and seq 2 (Committed).
  let prov_a = SessionProvider::new(
    creds_a,
    [("a0", n_a)],
    [dealt.policy_for("alice")],
    ceiling,
    store1,
  )
  let prov_b = SessionProvider::new(
    creds_b,
    [("b0", make_nonce(creds_b.key_id(), 1L, "probe-h-b0"))],
    [dealt.policy_for("bob")],
    ceiling,
    DurableJournalStore::new(),
  )
  let s_a = prov_a.reserve("a0", coord.signer_context("alice")) // seq 1
  let raw_seq1 = wal_io_read_file(wal_path).unwrap()
  let cmt_a = s_a.publish() // seq 2
  assert_eq(store1.high_water_seq(), 2L)
  let s_b = prov_b.reserve("b0", coord.signer_context("bob"))
  assert_eq(coord.receive_commitment(cmt_a), Accepted)
  assert_eq(coord.receive_commitment(s_b.publish()), Accepted)
  let pkgs = coord.begin_round2()

  // 4. On-disk divergence defense-in-depth: even if an out-of-band process rolls the WAL file
  //    on disk back to seq 1 while store1 is open at seq 2, persist_snapshot re-reads disk
  //    and refuses with RollbackRejected BEFORE advancing or issuing any share!
  let raw_seq2 = wal_io_read_file(wal_path).unwrap()
  wal_io_atomic_write(wal_path, raw_seq1)
  let mut disk_div_err = false
  try {
    let _ = s_a.begin(find_pkg(pkgs, "alice"))
  } catch {
    RollbackRejected(_) => disk_div_err = true
    _ => fail("expected RollbackRejected when on-disk WAL diverged to seq 1")
  }
  assert_true(disk_div_err)
  assert_eq(s_a.phase(), Committed)

  // Restore genuine seq 2 file on disk, then close store1 and verify closed-handle denial.
  wal_io_atomic_write(wal_path, raw_seq2)
  store1.close()
  assert_true(store1.is_closed())
  let mut closed_write_err = false
  try {
    let _ = s_a.begin(find_pkg(pkgs, "alice"))
  } catch {
    JournalPersistFailed(_) => closed_write_err = true
    _ => fail("expected JournalPersistFailed writing to closed store")
  }
  assert_true(closed_write_err)

  // 5. After store1.close(), reopening the SAME file now succeeds and recovers seq 2!
  let store2 = DurableJournalStore::open_file(wal_path)
  assert_eq(store2.lineage_id(), lineage1)
  assert_eq(store2.high_water_seq(), 2L)
  store2.close()

  // 6. Note 9 random lineage_id: deleting and recreating a fresh WAL at the same path
  //    produces a fresh OS-random lineage_id distinct from lineage1!
  wal_cleanup(wal_path)
  let store_fresh = DurableJournalStore::open_file(wal_path)
  assert_not_eq(store_fresh.lineage_id(), lineage1)
  store_fresh.close()

  wal_cleanup(wal_path)
}
