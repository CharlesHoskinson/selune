///|
test "sha256: NIST FIPS 180-4 vectors and canonical byte helpers" {
  // Empty string
  assert_eq(
    sha256_utf8("").to_hex(),
    "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
  )
  // "abc"
  assert_eq(
    sha256_utf8("abc").to_hex(),
    "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
  )
  // 448-bit standard vector (56 bytes -> forces second padding block)
  assert_eq(
    sha256_utf8("abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq").to_hex(),
    "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1",
  )
  // 896-bit standard vector (112 bytes -> two full message blocks + padding block)
  assert_eq(
    sha256_utf8(
      "abcdefghbcdefghicdefghijdefghijkefghijklfghijklmghijklmnhijklmnoijklmnopjklmnopqklmnopqrlmnopqrsmnopqrstnopqrstu",
    ).to_hex(),
    "cf5b16a778af8380036ce59e7b0492370b249b11e8f07a51afac45037afee9d1",
  )
  // Hex roundtrip and strict rejection
  let d = sha256_utf8("selune-v030")
  assert_eq(hex_to_digest32(d.to_hex()), Some(d))
  assert_eq(hex_to_digest32("short"), None)
  assert_eq(hex_to_bytes("abc"), None)
  assert_eq(hex_to_bytes("zzzz"), None)
}

///|
test "smt: domain framing, empty hashes, and insertion order independence" {
  let empty_leaf = smt_empty_hash_at_height(0)
  let empty_root = smt_empty_root()
  assert_true(empty_leaf != empty_root)
  // Height binding: internal hash at height 1 differs from height 2 even with same children
  let h1 = smt_hash_internal(1, empty_leaf, empty_leaf)
  let h2 = smt_hash_internal(2, empty_leaf, empty_leaf)
  assert_true(h1 != h2)
  assert_eq(h1, smt_empty_hash_at_height(1))
  // Domain separation: leaf hash != internal hash != key path != value hash
  let p = smt_key_path(b"k1")
  let vh = smt_hash_value(b"k1")
  assert_true(p != vh)
  let lh = smt_hash_leaf(p, vh)
  assert_true(lh != smt_hash_internal(1, p, vh))

  // Order independence across 3 distinct insertion orders (10 keys)
  let pairs : Array[(Bytes, Bytes)] = [
    (b"acct:alice", b"1000"),
    (b"acct:bob", b"2500"),
    (b"acct:carol", b"42"),
    (b"acct:dave", b"0"),
    (b"acct:eve", b"999999"),
    (b"cfg:fee", b"15"),
    (b"cfg:gas_limit", b"10000000"),
    (b"nonce:alice", b"7"),
    (b"nonce:bob", b"3"),
    (b"utxo:0001", b"spent"),
  ]
  let t1 = SparseMerkleTree::empty()
  for pair in pairs {
    let _ = t1.put(pair.0, pair.1)
  }
  let t2 = SparseMerkleTree::empty()
  let mut i = pairs.length() - 1
  while i >= 0 {
    let _ = t2.put(pairs[i].0, pairs[i].1)
    i = i - 1
  }
  let t3 = SparseMerkleTree::empty()
  for idx in [5, 2, 9, 0, 7, 3, 8, 1, 6, 4] {
    let _ = t3.put(pairs[idx].0, pairs[idx].1)
  }
  assert_eq(t1.root(), t2.root())
  assert_eq(t2.root(), t3.root())
  assert_eq(t1.len(), 10)
  assert_eq(t1.verify_integrity(t1.root()), Ok(()))

  // Deleting all inserted keys restores exact empty root
  for pair in pairs {
    let (deleted, _) = t1.delete(pair.0)
    assert_true(deleted)
  }
  assert_eq(t1.len(), 0)
  assert_eq(t1.root(), smt_empty_root())
}

///|
test "smt: inclusion, empty-branch non-inclusion, different-leaf non-inclusion, and proof codec" {
  // 1. Empty tree non-inclusion proof
  let empty = SparseMerkleTree::empty()
  let p_empty = empty.prove(b"absent:empty")
  assert_eq(verify_smt_proof(empty.root(), p_empty), Ok(None))
  match p_empty.kind {
    NonInclusion(EmptyBranch) => ()
    _ => fail("expected EmptyBranch non-inclusion on empty tree")
  }

  // 2. Single-leaf tree: guaranteed DifferentLeaf non-inclusion witness!
  let single = SparseMerkleTree::empty()
  let _ = single.put(b"only:key", b"only:val")
  let root1 = single.root()
  let inc1 = single.prove(b"only:key")
  assert_eq(verify_smt_proof(root1, inc1), Ok(Some(b"only:val")))
  let non1 = single.prove(b"other:absent:key")
  match non1.kind {
    NonInclusion(DifferentLeaf(_, _, d)) => assert_true(d >= 0 && d < 256)
    _ => fail("expected DifferentLeaf non-inclusion on single-leaf tree")
  }
  assert_eq(verify_smt_proof(root1, non1), Ok(None))

  // 3. Multi-key tree: verify inclusion + non-inclusion + update + delete (including empty key & empty value)
  let tree = SparseMerkleTree::empty()
  let keys : Array[(Bytes, Bytes)] = [
    (b"", b""),
    (b"k0", b"v0"),
    (b"k1", b"v1"),
    (b"k2", b""),
    (b"k3", b"longer-binary-\x00\x01\xff-value"),
    (b"k4", b"v4"),
    (b"k5", b"v5"),
    (b"k6", b"v6"),
    (b"k7", b"v7"),
  ]
  for kv in keys {
    let _ = tree.put(kv.0, kv.1)
  }
  let r_full = tree.root()
  for kv in keys {
    let (v_opt, proof) = tree.get_verified(kv.0, r_full).unwrap()
    assert_eq(v_opt, Some(kv.1))
    // Canonical codec round-trip must reproduce exact bytes & verify cleanly
    let encoded = encode_smt_proof(proof)
    let decoded = decode_smt_proof(encoded).unwrap()
    assert_eq(decoded, proof)
    assert_eq(encode_smt_proof(decoded), encoded)
    assert_eq(verify_smt_proof(r_full, decoded), Ok(Some(kv.1)))
  }
  for absent in [b"missing:0", b"missing:1", b"missing:2", b"k8", b"k999"] {
    let (v_opt, proof) = tree.get_verified(absent, r_full).unwrap()
    assert_eq(v_opt, None)
    let encoded = encode_smt_proof(proof)
    let decoded = decode_smt_proof(encoded).unwrap()
    assert_eq(verify_smt_proof(r_full, decoded), Ok(None))
  }

  // Update k1 and verify old value fails against new root while new value succeeds
  let old_proof_k1 = tree.prove(b"k1")
  let r_updated = tree.put(b"k1", b"v1-updated")
  assert_true(r_updated != r_full)
  assert_eq(verify_smt_proof(r_updated, old_proof_k1), Err(InvalidProof))
  assert_eq(verify_smt_proof(r_full, old_proof_k1), Ok(Some(b"v1")))
  let new_proof_k1 = tree.prove(b"k1")
  assert_eq(verify_smt_proof(r_updated, new_proof_k1), Ok(Some(b"v1-updated")))

  // Delete k3 and prove non-inclusion
  let (deleted, r_del) = tree.delete(b"k3")
  assert_true(deleted)
  let del_proof = tree.prove(b"k3")
  assert_eq(verify_smt_proof(r_del, del_proof), Ok(None))
  assert_eq(verify_smt_proof(r_updated, del_proof), Err(InvalidProof))
}

///|
test "smt: tamper rejection across every proof field and canonical decoder errors (SCR-018)" {
  let tree = SparseMerkleTree::empty()
  let _ = tree.put(b"alpha", b"100")
  let _ = tree.put(b"beta", b"200")
  let _ = tree.put(b"gamma", b"300")
  let root = tree.root()
  let valid_inc = tree.prove(b"alpha")
  assert_eq(verify_smt_proof(root, valid_inc), Ok(Some(b"100")))

  // 1. Stale/wrong root
  assert_eq(verify_smt_proof(smt_empty_root(), valid_inc), Err(InvalidProof))
  // 2. Wrong proof version
  assert_eq(
    verify_smt_proof(root, { ..valid_inc, version: 2 }),
    Err(InvalidProof),
  )
  // 3. Tampered value in inclusion proof
  assert_eq(
    verify_smt_proof(root, { ..valid_inc, kind: Inclusion(b"101") }),
    Err(InvalidProof),
  )
  // 4. Tampered key (path mismatch)
  assert_eq(
    verify_smt_proof(root, { ..valid_inc, key: b"alphb" }),
    Err(InvalidProof),
  )
  // 5. Forging inclusion proof as NonInclusion(EmptyBranch)
  assert_eq(
    verify_smt_proof(root, { ..valid_inc, kind: NonInclusion(EmptyBranch) }),
    Err(InvalidProof),
  )
  // 6. Tampered sibling hash
  assert_true(valid_inc.non_empty_siblings.length() > 0)
  let bad_sibs = valid_inc.non_empty_siblings.copy()
  bad_sibs[0] = sha256_utf8("tampered-sibling")
  assert_eq(
    verify_smt_proof(root, { ..valid_inc, non_empty_siblings: bad_sibs }),
    Err(InvalidProof),
  )
  // 7. Extra trailing sibling hash (bitmap count mismatch)
  let extra_sibs = valid_inc.non_empty_siblings.copy()
  extra_sibs.push(sha256_utf8("extra"))
  assert_eq(
    verify_smt_proof(root, { ..valid_inc, non_empty_siblings: extra_sibs }),
    Err(InvalidProof),
  )
  // 8. Flipped bit in bitmap
  let bm = FixedArray::make(32, b'\x00')
  for i = 0; i < 32; i = i + 1 {
    bm[i] = valid_inc.non_empty_bitmap[i]
  }
  bm[31] = (bm[31].to_int() ^ 1).to_byte()
  assert_eq(
    verify_smt_proof(
      root,
      { ..valid_inc, non_empty_bitmap: Bytes::from_array(bm) },
    ),
    Err(InvalidProof),
  )
  // 9. DifferentLeaf tamper (single-leaf tree)
  let t_one = SparseMerkleTree::empty()
  let _ = t_one.put(b"sole", b"val")
  let r_one = t_one.root()
  let non_one = t_one.prove(b"absent")
  match non_one.kind {
    NonInclusion(DifferentLeaf(op, ovh, dd)) => {
      // Wrong diverge depth
      assert_eq(
        verify_smt_proof(
          r_one,
          { ..non_one, kind: NonInclusion(DifferentLeaf(op, ovh, dd + 1)) },
        ),
        Err(InvalidProof),
      )
      // Wrong other_value_hash
      assert_eq(
        verify_smt_proof(
          r_one,
          {
            ..non_one,
            kind: NonInclusion(DifferentLeaf(op, sha256_utf8("wrong"), dd)),
          },
        ),
        Err(InvalidProof),
      )
      // Claiming other_path == key_path
      assert_eq(
        verify_smt_proof(
          r_one,
          {
            ..non_one,
            kind: NonInclusion(DifferentLeaf(non_one.key_path, ovh, dd)),
          },
        ),
        Err(InvalidProof),
      )
    }
    _ => fail("expected DifferentLeaf witness")
  }
  // 10. Canonical decoder rejects trailing bytes, truncated input, and oversize payload
  let encoded = encode_smt_proof(valid_inc)
  let with_trailing = FixedArray::make(encoded.length() + 1, b'\x00')
  for i = 0; i < encoded.length(); i = i + 1 {
    with_trailing[i] = encoded[i]
  }
  with_trailing[encoded.length()] = b'\xAA'
  assert_eq(
    decode_smt_proof(Bytes::from_array(with_trailing)),
    Err(TrailingBytes),
  )
  assert_eq(
    decode_smt_proof(slice_bytes(encoded, 0, encoded.length() - 5)),
    Err(InvalidEncoding),
  )
  assert_eq(
    decode_smt_proof(encoded, max_bytes=16),
    Err(SizeLimitExceeded),
  )
  // 11. Corrupted declared root caught by verify_integrity
  let corrupted = tree.clone()
  corrupted.declared_root_override = Some(sha256_utf8("forged-root"))
  assert_eq(corrupted.verify_integrity(corrupted.root()), Err(InvalidProof))
}

///|
test "store: atomic publication, stale-parent rejection, crash before/after ack, and idempotent retry (SCR-015, SCR-032)" {
  let store = AuthenticatedStore::new()
  let genesis = store.head()
  assert_eq(genesis.height, 0L)
  assert_eq(genesis.state_root, smt_empty_root())

  // Block 1: normal atomic publish
  let b1_id = sha256_utf8("block-1")
  let b1_rcpt = sha256_utf8("rcpt-1")
  let b1_req : BlockPublicationRequest = {
    block_id: b1_id,
    parent_root: genesis.state_root,
    parent_height: 0L,
    mutations: [Put(b"acct:alice", b"500"), Put(b"acct:bob", b"300")],
    expected_state_root: None,
    receipt_commitment: b1_rcpt,
    cursor: 10L,
  }
  let b1_rec = match store.publish_block(b1_req) {
    Ok(Committed(r)) => r
    _ => fail("expected fresh Committed for block 1")
  }
  assert_eq(b1_rec.height, 1L)
  assert_eq(b1_rec.cursor, 10L)
  assert_eq(b1_rec.receipt_commitment, b1_rcpt)

  // Stale parent rejection (wrong parent_root and wrong parent_height)
  let stale_req : BlockPublicationRequest = {
    block_id: sha256_utf8("block-stale"),
    parent_root: genesis.state_root,
    parent_height: 0L,
    mutations: [Put(b"x", b"1")],
    expected_state_root: None,
    receipt_commitment: sha256_utf8("rcpt-stale"),
    cursor: 20L,
  }
  match store.publish_block(stale_req) {
    Err(Rejected(StaleParent, _)) => ()
    _ => fail("expected StaleParent rejection")
  }

  // Non-monotonic cursor rejection
  let bad_cursor_req : BlockPublicationRequest = {
    block_id: sha256_utf8("block-bad-cursor"),
    parent_root: b1_rec.state_root,
    parent_height: 1L,
    mutations: [Put(b"x", b"1")],
    expected_state_root: None,
    receipt_commitment: sha256_utf8("rcpt-bad"),
    cursor: 10L,
  }
  match store.publish_block(bad_cursor_req) {
    Err(Rejected(BoundaryMismatch, _)) => ()
    _ => fail("expected BoundaryMismatch rejection for non-monotonic cursor")
  }

  // Block 2: exercise every pre-publish crash & fault point -> old root preserved!
  let b2_id = sha256_utf8("block-2")
  let b2_rcpt = sha256_utf8("rcpt-2")
  let b2_req : BlockPublicationRequest = {
    block_id: b2_id,
    parent_root: b1_rec.state_root,
    parent_height: 1L,
    mutations: [Put(b"acct:alice", b"400"), Put(b"acct:bob", b"400")],
    expected_state_root: None,
    receipt_commitment: b2_rcpt,
    cursor: 20L,
  }
  // 1) SQLITE_BUSY active tx -> clearly distinguished
  match store.publish_block(b2_req, crash_point=SqliteBusyActiveTx) {
    Err(BusyActiveTransaction(_)) => ()
    _ => fail("expected BusyActiveTransaction")
  }
  assert_eq(store.head(), b1_rec)
  // 2) BeforeJournalWrite
  match store.publish_block(b2_req, crash_point=BeforeJournalWrite) {
    Err(CrashedBeforePublish(BeforeJournalWrite, _)) => ()
    _ => fail("expected CrashedBeforePublish(BeforeJournalWrite)")
  }
  assert_eq(store.recover_after_crash().unwrap().outcome, CleanNoJournal)
  assert_eq(store.head(), b1_rec)
  // 3) AfterJournalWriteBeforeSync
  match store.publish_block(b2_req, crash_point=AfterJournalWriteBeforeSync) {
    Err(CrashedBeforePublish(AfterJournalWriteBeforeSync, _)) => ()
    _ => fail("expected CrashedBeforePublish(AfterJournalWriteBeforeSync)")
  }
  let rec_unsynced = store.recover_after_crash().unwrap()
  assert_eq(rec_unsynced.outcome, RecoveredOldState)
  assert_true(rec_unsynced.journal_discarded)
  assert_true(rec_unsynced.root_verified)
  assert_eq(store.head(), b1_rec)
  // 4) TornJournalWrite
  match store.publish_block(b2_req, crash_point=TornJournalWrite) {
    Err(CrashedBeforePublish(TornJournalWrite, _)) => ()
    _ => fail("expected CrashedBeforePublish(TornJournalWrite)")
  }
  let rec_torn = store.recover_after_crash().unwrap()
  assert_eq(rec_torn.outcome, RecoveredOldState)
  assert_true(rec_torn.journal_discarded)
  assert_eq(store.head(), b1_rec)
  // 5) SyncError (distinct from BusyActiveTransaction and LostSuccessAck)
  match store.publish_block(b2_req, crash_point=SyncError) {
    Err(SyncFailed(_)) => ()
    _ => fail("expected SyncFailed")
  }
  let rec_sync = store.recover_after_crash().unwrap()
  assert_eq(rec_sync.outcome, RecoveredOldState)
  assert_eq(store.head(), b1_rec)
  // 6) AfterSyncBeforePublish
  match store.publish_block(b2_req, crash_point=AfterSyncBeforePublish) {
    Err(CrashedBeforePublish(AfterSyncBeforePublish, _)) => ()
    _ => fail("expected CrashedBeforePublish(AfterSyncBeforePublish)")
  }
  let rec_prepub = store.recover_after_crash().unwrap()
  assert_eq(rec_prepub.outcome, RecoveredOldState)
  assert_eq(store.head(), b1_rec)

  // 7) Crash IMMEDIATELY AFTER publish BEFORE ack (ambiguous commit!)
  let b2_committed_rec = match
    store.publish_block(b2_req, crash_point=AfterPublishBeforeAck) {
    Err(LostSuccessAck(r, _)) => r
    _ => fail("expected LostSuccessAck")
  }
  assert_eq(b2_committed_rec.height, 2L)
  assert_eq(b2_committed_rec.cursor, 20L)
  let rec_postpub = store.recover_after_crash().unwrap()
  assert_eq(rec_postpub.outcome, RecoveredNewState)
  assert_false(rec_postpub.journal_discarded)
  assert_true(rec_postpub.root_verified)
  assert_eq(store.head(), b2_committed_rec)

  // 8) Resubmit EXACT same b2_req after ambiguous crash -> idempotent resolution WITHOUT double-apply!
  match store.publish_block(b2_req) {
    Ok(IdempotentAlreadyCommitted(r)) => assert_eq(r, b2_committed_rec)
    _ => fail("expected IdempotentAlreadyCommitted on retry after lost ack")
  }
  // Confirm state & tx_sequence did not advance a second time
  assert_eq(store.head(), b2_committed_rec)
  let (alice_v, _) = store.read_verified(b"acct:alice").unwrap()
  assert_eq(alice_v, Some(b"400"))

  // 9) Conflicting resubmission with same block_id but altered payload -> ConflictDetected!
  let b2_conflict = { ..b2_req, cursor: 21L }
  match store.publish_block(b2_conflict) {
    Err(Rejected(ConflictDetected, _)) => ()
    _ => fail("expected ConflictDetected for conflicting same block_id")
  }
  let b2_conflict_muts = {
    ..b2_req,
    mutations: [Put(b"acct:alice", b"999")],
  }
  match store.publish_block(b2_conflict_muts) {
    Err(Rejected(ConflictDetected, _)) => ()
    _ => fail("expected ConflictDetected for altered mutations under same block_id")
  }
}

///|
test "store: bounded staging queue, cancellation resource release, concurrent snapshots, and corruption guard (SCR-015, SCR-018, SCR-032)" {
  let tight_ceiling : @ct.ResourceCeiling = {
    max_items: 2,
    max_bytes: 1024,
    max_depth: 32,
    max_snapshots: 2,
    max_work_units: 1000L,
    max_gas: 10000L,
  }
  let store = AuthenticatedStore::new(ceiling=tight_ceiling)
  let g = store.head()

  // Publish height 1
  let b1_req : BlockPublicationRequest = {
    block_id: sha256_utf8("snap-b1"),
    parent_root: g.state_root,
    parent_height: 0L,
    mutations: [Put(b"k", b"v1"), Put(b"shared", b"init")],
    expected_state_root: None,
    receipt_commitment: sha256_utf8("snap-r1"),
    cursor: 1L,
  }
  let b1 = match store.publish_block(b1_req) {
    Ok(Committed(r)) => r
    _ => fail("expected block 1 commit")
  }

  // Open concurrent pinned snapshot at height 1
  let snap1 = store.open_snapshot().unwrap()
  let snap1_dup = store.open_snapshot().unwrap()
  assert_eq(store.active_snapshot_count(), 2)
  // Backpressure: 3rd snapshot exceeds max_snapshots = 2
  match store.open_snapshot() {
    Err(SizeLimitExceeded) => ()
    _ => fail("expected SizeLimitExceeded when max_snapshots reached")
  }

  // Stage 2 pending commits against height 1 (hits max_items = 2)
  let t1 = store.stage_block({
    block_id: sha256_utf8("staged-1"),
    parent_root: b1.state_root,
    parent_height: 1L,
    mutations: [Put(b"k", b"v2-from-t1")],
    expected_state_root: None,
    receipt_commitment: sha256_utf8("sr-1"),
    cursor: 2L,
  }).unwrap()
  let t2 = store.stage_block({
    block_id: sha256_utf8("staged-2"),
    parent_root: b1.state_root,
    parent_height: 1L,
    mutations: [Put(b"k", b"v2-from-t2")],
    expected_state_root: None,
    receipt_commitment: sha256_utf8("sr-2"),
    cursor: 2L,
  }).unwrap()
  assert_eq(store.pending_commit_count(), 2)
  // 3rd staged commit rejected by queue bound backpressure
  match
    store.stage_block({
      block_id: sha256_utf8("staged-3"),
      parent_root: b1.state_root,
      parent_height: 1L,
      mutations: [Put(b"k", b"v2-from-t3")],
      expected_state_root: None,
      receipt_commitment: sha256_utf8("sr-3"),
      cursor: 2L,
    }) {
    Err(Rejected(SizeLimitExceeded, _)) => ()
    _ => fail("expected SizeLimitExceeded queue backpressure")
  }

  // Cancel t2 -> frees queue slot immediately without mutating head
  assert_eq(store.cancel_staged(t2), Ok(()))
  assert_eq(store.pending_commit_count(), 1)
  assert_eq(store.head(), b1)

  // Stage a competing t3 now that slot is free, commit t1, then verify t3 fails with StaleParent!
  let t3 = store.stage_block({
    block_id: sha256_utf8("staged-3-after-cancel"),
    parent_root: b1.state_root,
    parent_height: 1L,
    mutations: [Put(b"k", b"v2-from-t3")],
    expected_state_root: None,
    receipt_commitment: sha256_utf8("sr-3"),
    cursor: 2L,
  }).unwrap()
  let b2 = match store.commit_staged(t1) {
    Ok(Committed(r)) => r
    _ => fail("expected t1 commit")
  }
  assert_eq(b2.height, 2L)
  match store.commit_staged(t3) {
    Err(Rejected(StaleParent, _)) => ()
    _ => fail("expected t3 to fail with StaleParent after t1 committed")
  }
  assert_eq(store.pending_commit_count(), 0)

  // Pinned concurrent snapshot at height 1 STILL observes "v1" with valid height-1 proof!
  let (s1_val, s1_proof) = snap1.read_verified(b"k").unwrap()
  assert_eq(s1_val, Some(b"v1"))
  assert_eq(verify_smt_proof(b1.state_root, s1_proof), Ok(Some(b"v1")))
  assert_eq(verify_smt_proof(b2.state_root, s1_proof), Err(InvalidProof))
  // Head observes "v2-from-t1" with valid height-2 proof!
  let (h2_val, h2_proof) = store.read_verified(b"k").unwrap()
  assert_eq(h2_val, Some(b"v2-from-t1"))
  assert_eq(verify_smt_proof(b2.state_root, h2_proof), Ok(Some(b"v2-from-t1")))

  // Closing snapshots frees quota cleanly
  assert_true(store.close_snapshot(snap1.snapshot_id))
  assert_true(store.close_snapshot(snap1_dup.snapshot_id))
  assert_eq(store.active_snapshot_count(), 0)
  let snap_hist = store.open_version_snapshot(1L).unwrap()
  assert_eq(snap_hist.verify_root(), Ok(()))
  assert_true(store.close_snapshot(snap_hist.snapshot_id))

  // Corrupted state caught by recover_after_crash (SCR-018)
  store.current_tree.declared_root_override = Some(sha256_utf8("corrupted-disk"))
  assert_eq(store.recover_after_crash(), Err(InvalidProof))
}

///|
test "smt: 64-key batch insert/update/delete, deep path splits, and cross-target canonical root determinism" {
  let tree = SparseMerkleTree::empty()
  // Insert 64 distinct keys (stresses deep internal splits across MSB prefix collisions)
  for i = 0; i < 64; i = i + 1 {
    let k = utf8_encode("key:" + i.to_string())
    let v = utf8_encode("val:" + (i * 17 + 3).to_string())
    let _ = tree.put(k, v)
  }
  assert_eq(tree.len(), 64)
  let root64 = tree.root()
  assert_eq(tree.verify_integrity(root64), Ok(()))

  // Verify every single inclusion proof + non-inclusion proofs for 16 absent keys
  for i = 0; i < 64; i = i + 1 {
    let k = utf8_encode("key:" + i.to_string())
    let v = utf8_encode("val:" + (i * 17 + 3).to_string())
    let (got, proof) = tree.get_verified(k, root64).unwrap()
    assert_eq(got, Some(v))
    assert_eq(verify_smt_proof(root64, proof), Ok(Some(v)))
  }
  for j = 64; j < 80; j = j + 1 {
    let k = utf8_encode("key:" + j.to_string())
    let (got, proof) = tree.get_verified(k, root64).unwrap()
    assert_eq(got, None)
    assert_eq(verify_smt_proof(root64, proof), Ok(None))
  }

  // Delete all even keys (32 keys), verify remaining 32 odd keys + 32 deleted non-inclusions
  for i = 0; i < 64; i = i + 2 {
    let k = utf8_encode("key:" + i.to_string())
    let (was_present, _) = tree.delete(k)
    assert_true(was_present)
  }
  assert_eq(tree.len(), 32)
  let root32 = tree.root()
  assert_eq(tree.verify_integrity(root32), Ok(()))
  // Rebuild from only odd entries in reverse order -> MUST match root32 bit-for-bit!
  let rev_tree = SparseMerkleTree::empty()
  let mut k_idx = 63
  while k_idx >= 1 {
    let k = utf8_encode("key:" + k_idx.to_string())
    let v = utf8_encode("val:" + (k_idx * 17 + 3).to_string())
    let _ = rev_tree.put(k, v)
    k_idx = k_idx - 2
  }
  assert_eq(rev_tree.root(), root32)
  for i = 0; i < 64; i = i + 1 {
    let k = utf8_encode("key:" + i.to_string())
    let (got, _) = tree.get_verified(k, root32).unwrap()
    if i % 2 == 0 {
      assert_eq(got, None)
    } else {
      assert_eq(got, Some(utf8_encode("val:" + (i * 17 + 3).to_string())))
    }
  }
}

///|
test "store: expected_state_root gate, oversize batch rejection, AfterAck recovery, and triple duplicate retry" {
  let ceiling : @ct.ResourceCeiling = {
    max_items: 4,
    max_bytes: 64,
    max_depth: 16,
    max_snapshots: 4,
    max_work_units: 100L,
    max_gas: 1000L,
  }
  let store = AuthenticatedStore::new(ceiling~)
  let g = store.head()

  // Oversize mutation batch rejected with SizeLimitExceeded
  match
    store.publish_block({
      block_id: sha256_utf8("oversize"),
      parent_root: g.state_root,
      parent_height: 0L,
      mutations: [
        Put(
          b"big-key-012345678901234567890123456789",
          b"big-value-012345678901234567890123456789",
        ),
      ],
      expected_state_root: None,
      receipt_commitment: sha256_utf8("r-over"),
      cursor: 1L,
    }) {
    Err(Rejected(SizeLimitExceeded, _)) => ()
    _ => fail("expected SizeLimitExceeded")
  }

  // Wrong expected_state_root rejected with InvalidProof
  match
    store.publish_block({
      block_id: sha256_utf8("wrong-exp-root"),
      parent_root: g.state_root,
      parent_height: 0L,
      mutations: [Put(b"a", b"1")],
      expected_state_root: Some(sha256_utf8("bogus-root")),
      receipt_commitment: sha256_utf8("r-wrong"),
      cursor: 1L,
    }) {
    Err(Rejected(InvalidProof, _)) => ()
    _ => fail("expected InvalidProof for mismatched expected_state_root")
  }

  // Exact expected_state_root + AfterAck crash recovery + triple idempotent retry
  let expected_tree = SparseMerkleTree::empty()
  let expected_r1 = expected_tree.put(b"a", b"1")
  let b1_req : BlockPublicationRequest = {
    block_id: sha256_utf8("exact-b1"),
    parent_root: g.state_root,
    parent_height: 0L,
    mutations: [Put(b"a", b"1")],
    expected_state_root: Some(expected_r1),
    receipt_commitment: sha256_utf8("r-exact"),
    cursor: 5L,
  }
  let r1 = match store.publish_block(b1_req, crash_point=AfterAck) {
    Ok(Committed(r)) => r
    _ => fail("expected Committed on AfterAck")
  }
  assert_eq(r1.state_root, expected_r1)
  let rec = store.recover_after_crash().unwrap()
  assert_eq(rec.outcome, RecoveredNewState)
  assert_true(rec.root_verified)
  // Triple duplicate resubmission resolves idempotently every time with identical tx_sequence
  for _n = 0; _n < 3; _n = _n + 1 {
    match store.publish_block(b1_req) {
      Ok(IdempotentAlreadyCommitted(got)) => assert_eq(got, r1)
      _ => fail("expected IdempotentAlreadyCommitted on duplicate retry")
    }
  }
  // Stale ticket cancellation rejected with StaleTicket
  match store.cancel_staged(9999) {
    Err(Rejected(StaleTicket, _)) => ()
    _ => fail("expected StaleTicket")
  }
}

///|
test "smt: 4-target bit-identical golden digests (SCR-008, SCR-018)" {
  let empty_hex = smt_empty_root().to_hex()
  let tree = SparseMerkleTree::empty()
  let _ = tree.put(b"acct:alice", b"1000")
  let _ = tree.put(b"acct:bob", b"2000")
  let _ = tree.put(b"acct:carol", b"3000")
  let root_hex = tree.root().to_hex()
  let proof_hex = sha256_bytes(encode_smt_proof(tree.prove(b"acct:bob"))).to_hex()
  let non_proof_hex = sha256_bytes(encode_smt_proof(tree.prove(b"acct:dave"))).to_hex()
  assert_eq(
    empty_hex,
    "1da4c75948271e764dac8184e8851d5e7ca17c24785fa8a2779729166ce374d2",
  )
  assert_eq(
    root_hex,
    "ed5b3edf2d2e2cadd4b2ccaa482123172f12ee609a124ff2e60e0824fbd48580",
  )
  assert_eq(
    proof_hex,
    "5d73b8732ab80d68a6f29b07c1547ad6e4aa0d6cff5e039eac972423099aa2c1",
  )
  assert_eq(
    non_proof_hex,
    "49105f1c4f98e74eced218f997b198d8e8c66b6155660a5ea0deeeb03d662114",
  )
}
