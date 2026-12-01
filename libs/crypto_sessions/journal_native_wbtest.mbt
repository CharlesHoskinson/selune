///|
/// Native POSIX atomic fsynced file-backed `DurableJournalStore::open_file` restart
/// durability and `RB-22` probe S rollback-defense tests (compiled on `native` target only).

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
test "RB-22 (native POSIX WAL): restart-durable open_file defeats probe S rollback across process restarts" {
  assert_true(native_durable_file_wal_available())
  let wal_path = "/tmp/selune-v030-sessions-probe-s.wal"
  wal_io_unlink(wal_path)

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

  // Process run #1: open real fsynced POSIX WAL file on disk.
  let store_a_run1 = DurableJournalStore::open_file(wal_path)
  assert_true(store_a_run1.is_file_backed())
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

  // Process restart #2: reopen purely from POSIX file on disk (discarding run #1 objects).
  let store_a_run2 = DurableJournalStore::open_file(wal_path)
  assert_eq(store_a_run2.lineage_id(), orig_lineage)
  assert_eq(store_a_run2.high_water_seq(), 4L)
  assert_eq(store_a_run2.last_checksum(), snap_spent.checksum)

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

  // Legitimate restart recovery at seq 4 succeeds and returns exact Spent share idempotently!
  let prov_a2 = SessionProvider::restore_from_journal(
    creds_a, snap_spent, store_a_run2,
  )
  let s_a2 = prov_a2.recover_signer("a0-rec", ctx_a)
  let replay = s_a2.finish_or_recover_share()
  assert_true(replay.idempotent_replay)
  assert_eq(replay.receipt, out1.receipt)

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

  wal_io_unlink(wal_path)
}

///|
test "RB-22 (native POSIX WAL): crash BEFORE spend resumes once across restart and persists seq 4" {
  let wal_path = "/tmp/selune-v030-sessions-pre-spend.wal"
  wal_io_unlink(wal_path)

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
  let snap_pending = prov_a1.export_journal() // seq 3
  assert_eq(snap_pending.seq, 3L)

  // Crash and restart from disk!
  let store2 = DurableJournalStore::open_file(wal_path)
  assert_eq(store2.high_water_seq(), 3L)
  let prov_a2 = SessionProvider::restore_from_journal(
    creds_a, snap_pending, store2,
  )
  let s_a2 = prov_a2.recover_signer("a0", ctx_a)
  let out_a = s_a2.finish_or_recover_share() // restore_request (seq 4) + complete (seq 5)
  assert_false(out_a.idempotent_replay)
  assert_eq(store2.high_water_seq(), 5L)

  // Second restart from disk: high_water_seq is 5, so snap_pending (seq 3) is permanently blocked!
  let store3 = DurableJournalStore::open_file(wal_path)
  assert_eq(store3.high_water_seq(), 5L)
  let mut blocked = false
  try {
    let _ = SessionProvider::restore_from_journal(creds_a, snap_pending, store3)
  } catch {
    RollbackRejected(_) => blocked = true
    _ => fail("expected RollbackRejected after post-recovery completion")
  }
  assert_true(blocked)

  let out_b = s_b.complete(s_b.begin(find_pkg(pkgs, "bob")))
  assert_eq(coord.receive_share(out_a.receipt), Accepted)
  assert_eq(coord.receive_share(out_b.receipt), Accepted)
  coord.try_finalize().verify()

  wal_io_unlink(wal_path)
}
