///|
/// Native SQLite3 WAL + FULL synchronous durability, concurrent snapshot,
/// `SQLITE_BUSY`, lost-ack idempotency, rollback, and tamper-detection tests (`SCR-018`, `SCR-032`).

///|
fn exec_raw_sql_wb(store : SqliteWalStore, sql : String) -> Int {
  sql_exec_str(store.db_id, sql)
}

///|
test "sqlite_wal: real WAL+FULL contract, durability across reopen, lost-ack idempotency, SQLITE_BUSY, concurrent reader, and tamper rejection" {
  assert_true(native_sqlite_wal_available())
  let dir = "/tmp/selune-v030-crypto-store-wbtest"
  assert_true(sqlite_ensure_dir(dir))
  let db_path = dir + "/authenticated_state.db"
  sqlite_remove_db_files(db_path)

  // 1. Open fresh DB and verify live PRAGMA WAL + FULL(2) durability contract
  let store = SqliteWalStore::open_verified(db_path, busy_timeout_ms=0).unwrap()
  assert_eq(store.durability.journal_mode, "wal")
  assert_eq(store.durability.synchronous_level, 2L)
  assert_eq(store.durability.foreign_keys, 1L)
  let genesis = store.load_head().unwrap()
  assert_eq(genesis.height, 0L)
  assert_eq(genesis.state_root, smt_empty_root())

  // 2. Publish Block 1 atomically and compare root with pure portable AuthenticatedStore
  let portable = AuthenticatedStore::new()
  let b1_req : BlockPublicationRequest = {
    block_id: sha256_utf8("sql-block-1"),
    parent_root: genesis.state_root,
    parent_height: 0L,
    mutations: [Put(b"acct:alice", b"1000"), Put(b"acct:bob", b"2000")],
    expected_state_root: None,
    receipt_commitment: sha256_utf8("sql-rcpt-1"),
    cursor: 100L,
  }
  let p_b1 = match portable.publish_block(b1_req) {
    Ok(Committed(r)) => r
    _ => fail("portable block 1 failed")
  }
  let s_b1 = match store.publish_block(b1_req) {
    Ok(Committed(r)) => r
    _ => fail("sqlite block 1 failed")
  }
  assert_eq(s_b1.state_root, p_b1.state_root)
  assert_eq(s_b1.height, 1L)
  assert_eq(s_b1.cursor, 100L)

  // 3. Stale parent rejected on live SQLite WAL store
  match
    store.publish_block({
      block_id: sha256_utf8("sql-stale"),
      parent_root: genesis.state_root,
      parent_height: 0L,
      mutations: [Put(b"z", b"9")],
      expected_state_root: None,
      receipt_commitment: sha256_utf8("sql-rcpt-stale"),
      cursor: 200L,
    }) {
    Err(Rejected(StaleParent, _)) => ()
    _ => fail("expected StaleParent on sqlite store")
  }

  // 4. Real SQLITE_BUSY active transaction distinction using second connection
  let blocker = SqliteWalStore::open_verified(db_path, busy_timeout_ms=0).unwrap()
  assert_eq(exec_raw_sql_wb(blocker, "BEGIN IMMEDIATE;"), 0)
  let b2_req : BlockPublicationRequest = {
    block_id: sha256_utf8("sql-block-2"),
    parent_root: s_b1.state_root,
    parent_height: 1L,
    mutations: [Put(b"acct:alice", b"750"), Put(b"acct:carol", b"250")],
    expected_state_root: None,
    receipt_commitment: sha256_utf8("sql-rcpt-2"),
    cursor: 200L,
  }
  match store.publish_block(b2_req) {
    Err(BusyActiveTransaction(_)) => ()
    _ => fail("expected BusyActiveTransaction while blocker holds BEGIN IMMEDIATE")
  }
  assert_eq(exec_raw_sql_wb(blocker, "ROLLBACK;"), 0)

  // 5. Real SQLite rollback on SyncError / AfterSyncBeforePublish leaves height 1 intact
  match store.publish_block(b2_req, crash_point=SyncError) {
    Err(SyncFailed(_)) => ()
    _ => fail("expected SyncFailed")
  }
  assert_eq(store.load_head().unwrap().state_root, s_b1.state_root)
  match store.publish_block(b2_req, crash_point=AfterSyncBeforePublish) {
    Err(CrashedBeforePublish(AfterSyncBeforePublish, _)) => ()
    _ => fail("expected CrashedBeforePublish")
  }
  assert_eq(store.load_head().unwrap().state_root, s_b1.state_root)

  // 6. Concurrent WAL snapshot reader pinned at height 1 while writer commits height 2 (with lost ack!)
  assert_eq(exec_raw_sql_wb(blocker, "BEGIN DEFERRED;"), 0)
  // Trigger snapshot acquisition on reader BEFORE writer commits height 2
  let reader_h1 = blocker.load_head().unwrap()
  assert_eq(reader_h1.height, 1L)

  // Writer commits Block 2 atomically, then simulates lost ack right after SQLite COMMIT
  let s_b2 = match store.publish_block(b2_req, crash_point=AfterPublishBeforeAck) {
    Err(LostSuccessAck(r, _)) => r
    _ => fail("expected LostSuccessAck after real SQLite COMMIT")
  }
  assert_eq(s_b2.height, 2L)

  // Concurrent WAL reader STILL sees exact height 1 state & verified height-1 proof!
  let (r_alice, r_proof) = blocker.read_verified(b"acct:alice").unwrap()
  assert_eq(r_alice, Some(b"1000"))
  assert_eq(verify_smt_proof(s_b1.state_root, r_proof), Ok(Some(b"1000")))
  assert_eq(exec_raw_sql_wb(blocker, "COMMIT;"), 0)
  // After ending its snapshot tx, reader sees height 2 cleanly
  assert_eq(blocker.load_head().unwrap().height, 2L)
  blocker.close()
  store.close()

  // 7. Simulate full restart: reopen DB, verify root matches durable SMT, resolve retry idempotently!
  let reopened = SqliteWalStore::open_verified(db_path, busy_timeout_ms=0).unwrap()
  assert_eq(reopened.load_head().unwrap(), s_b2)
  match reopened.publish_block(b2_req) {
    Ok(IdempotentAlreadyCommitted(r)) => assert_eq(r, s_b2)
    _ => fail("expected IdempotentAlreadyCommitted after restart")
  }
  // Conflicting retry with same block_id rejected with ConflictDetected
  match reopened.publish_block({ ..b2_req, cursor: 201L }) {
    Err(Rejected(ConflictDetected, _)) => ()
    _ => fail("expected ConflictDetected on conflicting retry after restart")
  }
  let (v_carol, p_carol) = reopened.read_verified(b"acct:carol").unwrap()
  assert_eq(v_carol, Some(b"250"))
  assert_eq(verify_smt_proof(s_b2.state_root, p_carol), Ok(Some(b"250")))

  // 7b. Verify historical version opening (height 0, 1, 2) against declared roots (SCR-018)
  let (h0_rec, h0_tree) = reopened.load_version_verified(0L).unwrap()
  assert_eq(h0_rec.state_root, smt_empty_root())
  assert_eq(h0_tree.len(), 0)
  let (h1_rec, h1_tree) = reopened.load_version_verified(1L).unwrap()
  assert_eq(h1_rec.state_root, s_b1.state_root)
  assert_eq(
    h1_tree.get_verified(b"acct:alice", h1_rec.state_root).unwrap().0,
    Some(b"1000"),
  )
  assert_eq(
    h1_tree.get_verified(b"acct:carol", h1_rec.state_root).unwrap().0,
    None,
  )
  let (h2_rec, h2_tree) = reopened.load_version_verified(2L).unwrap()
  assert_eq(h2_rec.state_root, s_b2.state_root)
  assert_eq(
    h2_tree.get_verified(b"acct:carol", h2_rec.state_root).unwrap().0,
    Some(b"250"),
  )

  // Tamper historical kv_versions row -> load_version_verified(1L) MUST reject with InvalidProof!
  let alice_hex = bytes_to_hex(b"acct:alice")
  let evil_hex = bytes_to_hex(b"9999999")
  assert_eq(
    exec_raw_sql_wb(
      reopened,
      "UPDATE kv_versions SET val_hex = '" +
      evil_hex +
      "' WHERE height = 1 AND key_hex = '" +
      alice_hex +
      "';",
    ),
    0,
  )
  match reopened.load_version_verified(1L) {
    Err(InvalidProof) => ()
    _ => fail("expected load_version_verified(1L) to reject tampered historical row")
  }

  // 8. Tamper directly with durable kv_state row -> reopening MUST detect root mismatch and reject (SCR-018)!
  assert_eq(
    exec_raw_sql_wb(
      reopened,
      "UPDATE kv_state SET val_hex = '" +
      evil_hex +
      "' WHERE key_hex = '" +
      alice_hex +
      "';",
    ),
    0,
  )
  reopened.close()
  match SqliteWalStore::open_verified(db_path, busy_timeout_ms=0) {
    Err(Rejected(InvalidProof, _)) => ()
    _ => fail("expected open_verified to reject tampered SQLite state with InvalidProof")
  }

  // Cleanup temp test DB files
  sqlite_remove_db_files(db_path)
}

///|
test "sqlite_wal: real OS process-loss (fork + _exit) before and after COMMIT with idempotent recovery (SCR-032)" {
  let dir = "/tmp/selune-v030-crypto-store-wbtest"
  assert_true(sqlite_ensure_dir(dir))
  let db_path = dir + "/process_loss.db"
  sqlite_remove_db_files(db_path)

  // Initialize genesis + block 1
  let s0 = SqliteWalStore::open_verified(db_path, busy_timeout_ms=0).unwrap()
  let g = s0.load_head().unwrap()
  let b1_req : BlockPublicationRequest = {
    block_id: sha256_utf8("pl-block-1"),
    parent_root: g.state_root,
    parent_height: 0L,
    mutations: [Put(b"k:init", b"v:1")],
    expected_state_root: None,
    receipt_commitment: sha256_utf8("pl-rcpt-1"),
    cursor: 10L,
  }
  let b1 = match s0.publish_block(b1_req) {
    Ok(Committed(r)) => r
    _ => fail("expected block 1 commit")
  }
  s0.close()

  // Compute expected Block 2 state & root using portable SMT
  let ref_tree = SparseMerkleTree::empty()
  let _ = ref_tree.put(b"k:init", b"v:1")
  let _ = ref_tree.put(b"k:post_crash", b"v:2")
  let b2_root = ref_tree.root()
  let b2_id = sha256_utf8("pl-block-2")
  let b2_rcpt = sha256_utf8("pl-rcpt-2")
  let b2_muts : Array[StateMutation] = [Put(b"k:post_crash", b"v:2")]
  let b2_md = mutations_commitment(b2_muts)
  let b2_sql =
    "INSERT OR REPLACE INTO kv_state(key_hex, val_hex) VALUES('" +
    bytes_to_hex(b"k:post_crash") +
    "', '" +
    bytes_to_hex(b"v:2") +
    "');" +
    "INSERT INTO blocks(height, block_id, parent_root, state_root, receipt_commitment, cursor, mutations_digest, tx_seq) VALUES(2, '" +
    b2_id.to_hex() +
    "', '" +
    b1.state_root.to_hex() +
    "', '" +
    b2_root.to_hex() +
    "', '" +
    b2_rcpt.to_hex() +
    "', 20, '" +
    b2_md.to_hex() +
    "', 2);"

  // 1) Abrupt OS process kill (_exit 99) BEFORE COMMIT -> parent must recover exact height 1!
  assert_eq(sqlite_inject_process_loss(db_path, b2_sql, false), 99)
  let after_pre = SqliteWalStore::open_verified(db_path, busy_timeout_ms=0).unwrap()
  assert_eq(after_pre.load_head().unwrap(), b1)
  let (absent_v, absent_p) = after_pre.read_verified(b"k:post_crash").unwrap()
  assert_eq(absent_v, None)
  assert_eq(verify_smt_proof(b1.state_root, absent_p), Ok(None))
  after_pre.close()

  // 2) Abrupt OS process kill (_exit 99) IMMEDIATELY AFTER COMMIT (lost ack) -> parent recovers height 2 & retry is idempotent!
  assert_eq(sqlite_inject_process_loss(db_path, b2_sql, true), 99)
  let after_post = SqliteWalStore::open_verified(db_path, busy_timeout_ms=0).unwrap()
  let recovered_h2 = after_post.load_head().unwrap()
  assert_eq(recovered_h2.height, 2L)
  assert_eq(recovered_h2.state_root, b2_root)
  assert_eq(recovered_h2.block_id, b2_id)
  assert_eq(recovered_h2.cursor, 20L)
  // Retry exact Block 2 request after abrupt crash -> idempotent resolution without re-applying!
  let b2_req : BlockPublicationRequest = {
    block_id: b2_id,
    parent_root: b1.state_root,
    parent_height: 1L,
    mutations: b2_muts,
    expected_state_root: Some(b2_root),
    receipt_commitment: b2_rcpt,
    cursor: 20L,
  }
  match after_post.publish_block(b2_req) {
    Ok(IdempotentAlreadyCommitted(r)) => assert_eq(r, recovered_h2)
    _ => fail("expected IdempotentAlreadyCommitted after OS post-COMMIT crash")
  }
  let (present_v, present_p) = after_post.read_verified(b"k:post_crash").unwrap()
  assert_eq(present_v, Some(b"v:2"))
  assert_eq(verify_smt_proof(b2_root, present_p), Ok(Some(b"v:2")))
  after_post.close()
  sqlite_remove_db_files(db_path)
}
