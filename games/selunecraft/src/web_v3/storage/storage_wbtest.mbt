///|
/// 3-target (`native`/`js`/`wasm-gc`) verification tests for `games/selunecraft/src/web_v3/storage`
/// covering `SWB3-061`, `SWB3-033`..`SWB3-047`, `SC3-A-013`, `SC3-A-018` / `D1`,
/// and all GA Council storage closure fixes.

///|
fn make_canonical_sc3c(tag : Byte) -> Bytes {
  let buf : FixedArray[Byte] = FixedArray::make(
    @jopfs.CANONICAL_CHUNK_BYTES,
    tag,
  )
  buf[0] = b'\x43'
  buf[1] = b'\x33'
  buf[2] = b'\x43'
  buf[3] = b'\x53'
  Bytes::from_array(buf)
}

///|
fn sample_v2_save_json() -> Json {
  let _ = @scweb.mc_init(42)
  let raw = @scweb.mc_save()
  @json.parse(raw) catch {
    _ => abort("failed to parse live v2 mc_save json")
  }
}

///|
test "SWB3-061 Save->Reload->Resume canonical 24588-byte SC3C round-trip and hydration hit" {
  let cluster = @jopfs.MockOpfsCluster::new()
  let idb = @jidb.MockIndexedDbPort::new(client_id="sc3-save-reload")

  let store1 = V3RegionStore::new(cluster.open_handle("tab-1"), idb)
  let opened1 : Ref[Result[@jopfs.StorageAuthority, @jopfs.OpfsError]?] = {
    val: None,
  }
  let _ = store1.open_world("world-save-1", create_new=true, fn(r) {
    opened1.val = Some(r)
  })
  assert_eq(opened1.val, Some(Ok(OpfsAuthority)))

  let payload = make_canonical_sc3c(b'\x5A')
  let wr : Ref[@jopfs.ChunkWriteOutcome?] = { val: None }
  let _ = store1.write_chunk(
    "world-save-1",
    -1,
    3,
    1UL,
    payload,
    require_canonical=true,
    fn(o) { wr.val = Some(o) },
  )
  assert_eq(wr.val, Some(Durable(revision=1UL, unchanged=false)))

  let bad_wr : Ref[@jopfs.ChunkWriteOutcome?] = { val: None }
  let _ = store1.write_chunk(
    "world-save-1",
    -1,
    3,
    2UL,
    b"too-short",
    require_canonical=true,
    fn(o) { bad_wr.val = Some(o) },
  )
  match bad_wr.val {
    Some(Failed(CorruptRegion(_))) => ()
    other => fail("expected CorruptRegion, got " + @debug.to_string(other))
  }

  // Fresh store with EMPTY in-memory AuthorityRegistry simulates full page reload!
  let store2 = V3RegionStore::new(cluster.open_handle("tab-2"), idb)
  let sess2 = V3HydrationSession::new(store2, "world-save-1")
  let op2 : Ref[Result[@jopfs.StorageAuthority, @jopfs.OpfsError]?] = {
    val: None,
  }
  let _ = sess2.open_active_world(0L, fn(r) { op2.val = Some(r) })
  assert_eq(op2.val, Some(Ok(OpfsAuthority)))

  let hyd : Ref[HydrationResult?] = { val: None }
  let _ = sess2.hydrate_chunk(-1, 3, fn(r) { hyd.val = Some(r) })
  match hyd.val {
    Some(HydratedFromStorage(rec)) => {
      assert_eq(rec.revision, 1UL)
      assert_eq(rec.payload.length(), @jopfs.CANONICAL_CHUNK_BYTES)
      assert_true(@jopfs.bytes_equal(rec.payload, payload))
    }
    other => fail("expected HydratedFromStorage, got " + @debug.to_string(other))
  }

  let miss : Ref[HydrationResult?] = { val: None }
  let _ = sess2.hydrate_chunk(9, 9, fn(r) { miss.val = Some(r) })
  assert_eq(miss.val, Some(NeedsWorkerGeneration))
}

///|
test "GA Council: persisted authority never silently flips IDB->OPFS or OPFS->IDB across reloads; UnsavedAuthority returns Unsaved" {
  // 1. World created while OPFS unavailable -> persists IndexedDbAuthority.
  //    On reload with FRESH AuthorityRegistry when OPFS IS now available, world MUST stay on IndexedDbAuthority!
  let cluster = @jopfs.MockOpfsCluster::new()
  cluster.set_opfs_available(false)
  let idb = @jidb.MockIndexedDbPort::new(client_id="sc3-persist-auth")

  let store1 = V3RegionStore::new(cluster.open_handle("tab-1"), idb)
  let op1 : Ref[Result[@jopfs.StorageAuthority, @jopfs.OpfsError]?] = {
    val: None,
  }
  let _ = store1.open_world("world-stay-idb", create_new=true, fn(r) {
    op1.val = Some(r)
  })
  assert_eq(op1.val, Some(Ok(IndexedDbAuthority)))

  // Now OPFS comes online, and a fresh reload opens with an EMPTY in-memory AuthorityRegistry!
  cluster.set_opfs_available(true)
  let store2 = V3RegionStore::new(cluster.open_handle("tab-2"), idb)
  let op2 : Ref[Result[@jopfs.StorageAuthority, @jopfs.OpfsError]?] = {
    val: None,
  }
  let _ = store2.open_world("world-stay-idb", fn(r) { op2.val = Some(r) })
  assert_eq(op2.val, Some(Ok(IndexedDbAuthority)))

  // 2. World created on OPFS -> on reload with FRESH AuthorityRegistry when OPFS is unavailable -> MUST refuse (never flip OPFS->IDB)!
  let store3 = V3RegionStore::new(cluster.open_handle("tab-3"), idb)
  let op3 : Ref[Result[@jopfs.StorageAuthority, @jopfs.OpfsError]?] = {
    val: None,
  }
  let _ = store3.open_world("world-stay-opfs", create_new=true, fn(r) {
    op3.val = Some(r)
  })
  assert_eq(op3.val, Some(Ok(OpfsAuthority)))

  cluster.set_opfs_available(false)
  let store4 = V3RegionStore::new(cluster.open_handle("tab-4"), idb)
  let op4 : Ref[Result[@jopfs.StorageAuthority, @jopfs.OpfsError]?] = {
    val: None,
  }
  let _ = store4.open_world("world-stay-opfs", fn(r) { op4.val = Some(r) })
  match op4.val {
    Some(Err(AuthorityUnavailable(_))) => ()
    other => fail("expected AuthorityUnavailable on OPFS reload loss, got " + @debug.to_string(other))
  }

  // 3. Existing-world reopen when BOTH OPFS and IDB are unavailable (create_new=false) FAILS CLOSED (`Audit P0-2`)!
  let store_closed = V3RegionStore::new(cluster.open_handle("tab-closed"), idb)
  store_closed.set_idb_available(false)
  let op_c : Ref[Result[@jopfs.StorageAuthority, @jopfs.OpfsError]?] = {
    val: None,
  }
  let _ = store_closed.open_world("world-existing-no-meta", fn(r) {
    op_c.val = Some(r)
  })
  match op_c.val {
    Some(Err(AuthorityMetadataUnavailable(_))) => ()
    other =>
      fail(
        "expected AuthorityMetadataUnavailable on reopen without metadata, got " +
        @debug.to_string(other),
      )
  }

  // 4. Explicit new-world UnsavedAuthority (create_new=true, both OPFS and IDB unavailable)
  //    MUST return Unsaved (NEVER Durable!) and keep unsaved indicator ON!
  let store_mem = V3RegionStore::new(cluster.open_handle("tab-mem"), idb)
  store_mem.set_idb_available(false)
  let sess_mem = V3HydrationSession::new(store_mem, "world-mem-only")
  let op_m : Ref[Result[@jopfs.StorageAuthority, @jopfs.OpfsError]?] = {
    val: None,
  }
  let _ = sess_mem.open_active_world(0L, create_new=true, fn(r) {
    op_m.val = Some(r)
  })
  assert_eq(op_m.val, Some(Ok(UnsavedAuthority)))
  assert_true(sess_mem.unsaved_indicator_visible())

  let raw_wr : Ref[@jopfs.ChunkWriteOutcome?] = { val: None }
  let _ = store_mem.write_chunk("world-mem-only", 0, 0, 1UL, b"mem-1", fn(o) {
    raw_wr.val = Some(o)
  })
  assert_eq(raw_wr.val, Some(Unsaved(revision=1UL, unchanged=false)))

  let p_mem : Ref[PersistResult?] = { val: None }
  let _ = sess_mem.persist_edit(1, 0, b"mem-2", 10L, fn(r) { p_mem.val = Some(r) })
  assert_eq(p_mem.val, Some(PersistedUnsaved(1UL)))
  assert_true(sess_mem.unsaved_indicator_visible())
}

///|
test "RC13 Audit P0-2 + Audit P2-15: OPFS-restored / IDB-denied fails closed; new-world authority published ONLY after metadata commit" {
  // Exact inverse scenario (`Audit P0-2`):
  // 1. Create world on IndexedDbAuthority (OPFS unavailable, IDB ok) and persist chunk (3, -1).
  let cluster = @jopfs.MockOpfsCluster::new()
  cluster.set_opfs_available(false)
  let idb = @jidb.MockIndexedDbPort::new(client_id="sc3-p0-2-inverse")

  let store1 = V3RegionStore::new(cluster.open_handle("tab-1"), idb)
  let op1 : Ref[Result[@jopfs.StorageAuthority, @jopfs.OpfsError]?] = {
    val: None,
  }
  let _ = store1.open_world("world-idb-saved", create_new=true, fn(r) {
    op1.val = Some(r)
  })
  assert_eq(op1.val, Some(Ok(IndexedDbAuthority)))

  let wr1 : Ref[@jopfs.ChunkWriteOutcome?] = { val: None }
  let _ = store1.write_chunk(
    "world-idb-saved",
    3,
    -1,
    1UL,
    b"precious-idb-chunk",
    fn(o) { wr1.val = Some(o) },
  )
  assert_eq(wr1.val, Some(Durable(revision=1UL, unchanged=false)))

  // 2. Reload with EMPTY in-memory AuthorityRegistry when OPFS IS restored AND IDB is DENIED!
  //    MUST fail closed with AuthorityMetadataUnavailable (NEVER silently pick OPFS and return found=false!).
  cluster.set_opfs_available(true)
  let store2 = V3RegionStore::new(cluster.open_handle("tab-2"), idb)
  store2.set_idb_available(false)
  let op2 : Ref[Result[@jopfs.StorageAuthority, @jopfs.OpfsError]?] = {
    val: None,
  }
  let _ = store2.open_world("world-idb-saved", fn(r) { op2.val = Some(r) })
  match op2.val {
    Some(Err(AuthorityMetadataUnavailable(_))) => ()
    other =>
      fail(
        "Audit P0-2 violation: expected AuthorityMetadataUnavailable when OPFS restored & IDB denied, got " +
        @debug.to_string(other),
      )
  }
  assert_eq(store2.active_authority(), None)
  assert_eq(store2.authority_for("world-idb-saved"), None)

  // Attempting to read a chunk through the refused store MUST also fail closed (never Missing/found=false!).
  let rd2 : Ref[Result[@jopfs.ChunkReadOutcome, @jopfs.OpfsError]?] = {
    val: None,
  }
  let _ = store2.read_chunk("world-idb-saved", 3, -1, fn(r) { rd2.val = Some(r) })
  match rd2.val {
    Some(Err(AuthorityUnavailable(_))) => ()
    other =>
      fail(
        "expected read_chunk refusal on unopened world, got " +
        @debug.to_string(other),
      )
  }

  // 3. New-world creation commit gate (`Audit P2-15`):
  //    If persisting the new world's authority metadata fails, open_world MUST fail closed
  //    and MUST NOT publish the authority into AuthorityRegistry!
  let store3 = V3RegionStore::new(cluster.open_handle("tab-3"), idb)
  store3.set_fail_next_authority_write(true)
  let op3 : Ref[Result[@jopfs.StorageAuthority, @jopfs.OpfsError]?] = {
    val: None,
  }
  let _ = store3.open_world("world-meta-write-fail", create_new=true, fn(r) {
    op3.val = Some(r)
  })
  match op3.val {
    Some(Err(AuthorityMetadataUnavailable(_))) => ()
    other =>
      fail(
        "Audit P2-15 violation: expected AuthorityMetadataUnavailable on metadata commit failure, got " +
        @debug.to_string(other),
      )
  }
  assert_eq(store3.authority_for("world-meta-write-fail"), None)
  assert_eq(store3.active_authority(), None)
}

///|
test "GA Council: RejectedConflict reads disk and preserves ConflictSnapshot; superseded edit A never overwrites edit B" {
  let cluster = @jopfs.MockOpfsCluster::new()
  let idb = @jidb.MockIndexedDbPort::new(client_id="sc3-conflict-seq")
  let auth_reg = AuthorityRegistry::new()

  let ext_store = V3RegionStore::new(
    cluster.open_handle("ext"),
    idb,
    authorities=auth_reg,
  )
  let _ = ext_store.open_world("world-rec", create_new=true, fn(_r) { () })
  let _ = ext_store.write_chunk("world-rec", 2, -2, 3UL, b"disk-rev-3", fn(_o) {
    ()
  })
  let _ = ext_store.write_chunk("world-rec", 7, 7, 4UL, b"disk-protected", fn(
    _o,
  ) {
    ()
  })

  let local_store = V3RegionStore::new(
    cluster.open_handle("local"),
    idb,
    authorities=auth_reg,
  )
  let sess = V3HydrationSession::new(local_store, "world-rec")
  let _ = sess.open_active_world(0L, fn(_r) { () })

  // 1. Hydrate (2,-2) at rev 3, then external tab writes DIFFERENT bytes at rev 4 ->
  //    local edit tries rev 4 -> RejectedConflict -> MUST preserve PreservedDiskConflict(4)
  //    with ConflictSnapshot populated and disk untouched (NEVER silently overwrite!).
  let _ = sess.hydrate_chunk(2, -2, fn(_r) { () })
  let _ = ext_store.write_chunk("world-rec", 2, -2, 4UL, b"ext-conflict-4", fn(
    _o,
  ) {
    ()
  })
  let p_res : Ref[PersistResult?] = { val: None }
  let _ = sess.persist_edit(2, -2, b"local-divergent-edit", 100L, fn(r) {
    p_res.val = Some(r)
  })
  assert_eq(p_res.val, Some(PreservedDiskConflict(4UL)))
  assert_true(sess.is_chunk_pinned_dirty(2, -2))
  assert_true(sess.has_conflicts())
  assert_eq(sess.conflict_count(), 1)
  assert_eq(sess.active_non_conflicted_pending_count(), 0)
  assert_true(sess.unsaved_indicator_visible())
  // Follow-up persist_edit on conflicted chunk MUST preserve conflict and NOT overwrite disk (`Audit P1-2`, `Audit P1-1`)!
  let p_res2 : Ref[PersistResult?] = { val: None }
  let _ = sess.persist_edit(2, -2, b"second-local-attempt", 110L, fn(r) {
    p_res2.val = Some(r)
  })
  assert_eq(p_res2.val, Some(PreservedDiskConflict(4UL)))
  assert_true(sess.has_conflicts())
  assert_eq(sess.active_non_conflicted_pending_count(), 0)
  // flush_due_retries MUST skip conflict-blocked edits (0 dispatched!)
  assert_eq(sess.flush_due_retries(999999L, fn(_x, _z, _r) { () }), 0)
  match sess.conflict_snapshot(2, -2) {
    Some(snap) => {
      assert_eq(snap.disk_revision, 4UL)
      assert_true(@jopfs.bytes_equal(snap.disk_payload, b"ext-conflict-4"))
      assert_true(@jopfs.bytes_equal(snap.local_payload, b"local-divergent-edit"))
    }
    None => fail("expected ConflictSnapshot preserved after RejectedConflict")
  }
  // Verify disk bytes were NOT overwritten!
  let rd_ext : Ref[Result[@jopfs.ChunkReadOutcome, @jopfs.OpfsError]?] = {
    val: None,
  }
  let _ = ext_store.read_chunk("world-rec", 2, -2, fn(r) { rd_ext.val = Some(r) })
  match rd_ext.val {
    Some(Ok(Found(rec))) => {
      assert_eq(rec.revision, 4UL)
      assert_true(@jopfs.bytes_equal(rec.payload, b"ext-conflict-4"))
    }
    other => fail("expected ext disk bytes untouched, got " + @debug.to_string(other))
  }

  // Explicit overwrite resolution deliberately advances to rev 5 with FRESH live payload (`Audit P1-3`)!
  let ov_res : Ref[PersistResult?] = { val: None }
  let _ = sess.resolve_conflict_overwrite(
    2,
    -2,
    b"fresh-live-engine-v5",
    150L,
    fn(r) { ov_res.val = Some(r) },
  )
  assert_eq(ov_res.val, Some(PersistedDurable(5UL)))
  assert_eq(sess.conflict_snapshot(2, -2), None)
  let rd_ov : Ref[Result[@jopfs.ChunkReadOutcome, @jopfs.OpfsError]?] = {
    val: None,
  }
  let _ = ext_store.read_chunk("world-rec", 2, -2, fn(r) { rd_ov.val = Some(r) })
  match rd_ov.val {
    Some(Ok(Found(rec))) => {
      assert_eq(rec.revision, 5UL)
      assert_true(@jopfs.bytes_equal(rec.payload, b"fresh-live-engine-v5"))
    }
    other => fail("expected fresh overwrite payload on disk, got " + @debug.to_string(other))
  }

  // 2. Hydrated RejectedStale (external tab jumped ahead to rev 8) with differing bytes ->
  //    ALSO preserves PreservedDiskConflict(8) + ConflictSnapshot (`Audit P1-3`, `Audit P2-13`)!
  let _ = ext_store.write_chunk("world-rec", 2, -2, 8UL, b"ext-jumped-8", fn(
    _o,
  ) {
    ()
  })
  let stale_res : Ref[PersistResult?] = { val: None }
  let _ = sess.persist_edit(2, -2, b"local-stale-6", 170L, fn(r) {
    stale_res.val = Some(r)
  })
  assert_eq(stale_res.val, Some(PreservedDiskConflict(8UL)))
  match sess.conflict_snapshot(2, -2) {
    Some(snap) => {
      assert_eq(snap.disk_revision, 8UL)
      assert_true(@jopfs.bytes_equal(snap.disk_payload, b"ext-jumped-8"))
      assert_true(@jopfs.bytes_equal(snap.local_payload, b"local-stale-6"))
    }
    None => fail("expected ConflictSnapshot preserved after RejectedStale")
  }
  match sess.resolve_conflict_keep_disk(2, -2) {
    Some((kept_rev, kept_bytes)) => {
      assert_eq(kept_rev, 8UL)
      assert_true(@jopfs.bytes_equal(kept_bytes, b"ext-jumped-8"))
    }
    None => fail("expected Some((8, disk_payload)) from resolve_conflict_keep_disk")
  }
  assert_eq(sess.conflict_snapshot(2, -2), None)
  assert_false(sess.is_chunk_pinned_dirty(2, -2))

  // 3. Un-hydrated chunk (7,7): disk has rev 4 -> local edit tries rev 1 -> PreservedDiskConflict, disk untouched!
  let u_res : Ref[PersistResult?] = { val: None }
  let _ = sess.persist_edit(7, 7, b"blind-overwrite-attempt", 200L, fn(r) {
    u_res.val = Some(r)
  })
  assert_eq(u_res.val, Some(PreservedDiskConflict(4UL)))
  assert_true(sess.unsaved_indicator_visible())

  // 4. Superseded edit A paused in OPFS while edit B arrives ->
  //    flush_due_retries skips in-flight edit (`Audit P1-8`), and edit A MUST NOT overwrite edit B!
  let _ = sess.hydrate_chunk(4, 4, fn(_r) { () })
  cluster.pause_next_before_commit(true)
  let res_a : Ref[PersistResult?] = { val: None }
  let _ = sess.persist_edit(4, 4, b"edit-A-older", 300L, fn(r) { res_a.val = Some(r) })
  assert_eq(res_a.val, None)
  assert_eq(sess.in_flight_persist_count(), 1)
  assert_true(sess.is_edit_in_flight(4, 4))
  // Repeated 4ms pump ticks while edit A is in flight MUST dispatch 0 duplicate writes (`Audit P1-8`)!
  let dispatched_during_flight = sess.flush_due_retries(304L, fn(_x, _z, _r) {
    ()
  })
  assert_eq(dispatched_during_flight, 0)
  assert_eq(sess.in_flight_persist_count(), 1)

  let idle_done : Ref[Bool] = { val: false }
  sess.when_persists_idle(fn() { idle_done.val = true })
  assert_false(idle_done.val)

  // Edit B arrives 100ms after edit A; advance 14900ms so A hits 15000ms pre-commit timeout while B (< 15000ms wait) gets promoted and commits!
  cluster.advance_time(100L)
  let res_b : Ref[PersistResult?] = { val: None }
  let _ = sess.persist_edit(4, 4, b"edit-B-latest", 310L, fn(r) { res_b.val = Some(r) })
  cluster.advance_time(14900L)
  assert_eq(res_a.val, Some(PersistSuperseded))
  assert_eq(res_b.val, Some(PersistedDurable(2UL)))
  assert_true(idle_done.val)
  assert_eq(sess.in_flight_persist_count(), 0)

  let rd_b : Ref[Result[@jopfs.ChunkReadOutcome, @jopfs.OpfsError]?] = {
    val: None,
  }
  let _ = ext_store.read_chunk("world-rec", 4, 4, fn(r) { rd_b.val = Some(r) })
  match rd_b.val {
    Some(Ok(Found(rec))) => {
      assert_eq(rec.revision, 2UL)
      assert_true(@jopfs.bytes_equal(rec.payload, b"edit-B-latest"))
    }
    other => fail("expected latest edit B on disk, got " + @debug.to_string(other))
  }
}

///|
test "SC3-A-013 SWB3-044 IndexedDB fallback retains >= 1024 chunks through V3RegionStore when OPFS unavailable" {
  let cluster = @jopfs.MockOpfsCluster::new()
  cluster.set_opfs_available(false)
  let idb = @jidb.MockIndexedDbPort::new(client_id="sc3-idb-1024")
  idb.set_revision_limit(10000)
  let store = V3RegionStore::new(cluster.open_handle("tab-idb"), idb)

  let opened : Ref[Result[@jopfs.StorageAuthority, @jopfs.OpfsError]?] = {
    val: None,
  }
  let _ = store.open_world("world-idb-only", create_new=true, fn(r) {
    opened.val = Some(r)
  })
  assert_eq(opened.val, Some(Ok(IndexedDbAuthority)))

  for i = 0; i < @jidb.CHUNK_V3_MIN_RETENTION; i = i + 1 {
    let cx = (i % 32) - 16
    let cz = (i / 32) - 16
    let payload = @jidb.string_to_utf8_bytes("idb-chunk-" + i.to_string())
    let wr : Ref[@jopfs.ChunkWriteOutcome?] = { val: None }
    let _ = store.write_chunk("world-idb-only", cx, cz, 1UL, payload, fn(o) {
      wr.val = Some(o)
    })
    assert_eq(wr.val, Some(Durable(revision=1UL, unchanged=false)))
  }

  let cnt : Ref[Result[Int, @jopfs.OpfsError]?] = { val: None }
  let _ = store.count_idb_chunks(fn(r) { cnt.val = Some(r) })
  assert_eq(cnt.val, Some(Ok(1024)))
}

///|
test "SC3-A-018 D1 atomic staged v2->v3 migration commits chunks + player/inventory/tod/moon metadata and resumes after interrupt" {
  let cluster = @jopfs.MockOpfsCluster::new()
  let idb = @jidb.MockIndexedDbPort::new(client_id="sc3-migrate")
  let store = V3RegionStore::new(cluster.open_handle("tab-mig"), idb)
  let save_json = sample_v2_save_json()
  let wid = match @scweb.migrate_v2(save_json) {
    Ok(m) => m.world_id
    Err(e) => fail("unexpected migrate_v2 error: " + e)
  }
  let _ = store.open_world(wid, migrate_legacy=true, fn(_r) { () })

  // 1. Mid-flight interruption after 2 chunks: metadata NOT committed, source stays intact & prior rev 4 stays active!
  let migrator = V3StagedMigrator::new(save_json, 4UL)
  let res_int : Ref[Result[StagedMigrationReceipt, String]?] = { val: None }
  migrator.run(store, interrupt_after_chunks=2, fn(r) { res_int.val = Some(r) })
  match res_int.val {
    Some(Err(_)) => ()
    other => fail("expected interrupted error, got " + @debug.to_string(other))
  }
  assert_true(migrator.source_intact())
  assert_false(migrator.destination_validated())
  assert_eq(migrator.active_committed_rev(), 4UL)
  assert_eq(migrator.committed_meta(), None)
  assert_eq(migrator.source_save(), save_json)

  // 2. Resume migration on the SAME session: all 49 chunks + player/inventory/tod/moon metadata verified & committed at rev 5!
  let res_ok : Ref[Result[StagedMigrationReceipt, String]?] = { val: None }
  migrator.run(store, fn(r) { res_ok.val = Some(r) })
  match res_ok.val {
    Some(Ok(rcpt)) => {
      assert_eq(rcpt.world_id, wid)
      assert_eq(rcpt.committed_rev, 5UL)
      assert_eq(rcpt.migrated_chunks, 49)
      assert_eq(rcpt.verified_readbacks, 49)
      assert_true(rcpt.meta_verified)
      assert_eq(rcpt.meta.committed_rev, 5UL)
      assert_true(rcpt.destination_validated)
      assert_true(rcpt.source_intact)
    }
    other => fail("expected migration receipt, got " + @debug.to_string(other))
  }
  assert_true(migrator.destination_validated())
  assert_eq(migrator.active_committed_rev(), 5UL)
  assert_true(migrator.committed_meta() is Some(_))
}

///|
test "RC13 Audit P1-5 + Audit P2-14: V3StagedMigrator accepts v3_mode snake_case and refuses non-durable metadata verification" {
  // 1. Snake-case v3_mode detection (`Audit P1-5`, matching save.mbt:80)
  let v2_json = sample_v2_save_json()
  assert_false(is_v3_save_json(v2_json))
  assert_true(needs_v2_migration(v2_json))

  let v3_snake_json = @json.parse(
    "{\"schema\":\"selunecraft-save/2\",\"world_id\":\"w-v3\",\"v3_mode\":true}",
  ) catch {
    _ => fail("failed to parse v3_mode sample")
  }
  assert_true(is_v3_save_json(v3_snake_json))
  assert_false(needs_v2_migration(v3_snake_json))

  let cluster = @jopfs.MockOpfsCluster::new()
  let idb = @jidb.MockIndexedDbPort::new(client_id="sc3-mig-p2-14")
  let store = V3RegionStore::new(cluster.open_handle("tab-mig-v3"), idb)
  let _ = store.open_world("w-v3", create_new=true, fn(_r) { () })

  // V3StagedMigrator skips/refuses already-v3 save (`v3_mode: true`)
  let mig_v3 = V3StagedMigrator::new(v3_snake_json, 1UL)
  let r_v3 : Ref[Result[StagedMigrationReceipt, String]?] = { val: None }
  mig_v3.run(store, fn(r) { r_v3.val = Some(r) })
  match r_v3.val {
    Some(Err(_)) => ()
    other => fail("expected v3_mode save migration skip, got " + @debug.to_string(other))
  }
  assert_false(mig_v3.destination_validated())

  // 2. Durable destination requirement (`Audit P2-14`):
  //    a) Unopened destination store -> MUST fail closed
  let unopened = V3RegionStore::new(cluster.open_handle("tab-unopen"), idb)
  let mig_unopen = V3StagedMigrator::new(v2_json, 0UL)
  let r_unopen : Ref[Result[StagedMigrationReceipt, String]?] = { val: None }
  mig_unopen.run(unopened, fn(r) { r_unopen.val = Some(r) })
  match r_unopen.val {
    Some(Err(_)) => ()
    other => fail("expected unopened destination failure, got " + @debug.to_string(other))
  }
  assert_false(mig_unopen.destination_validated())

  //    b) UnsavedAuthority destination store -> MUST fail closed (never fake durable readback!)
  let cluster_off = @jopfs.MockOpfsCluster::new()
  cluster_off.set_opfs_available(false)
  let unsaved_store = V3RegionStore::new(cluster_off.open_handle("tab-unsaved"), idb)
  unsaved_store.set_idb_available(false)
  let wid = match @scweb.migrate_v2(v2_json) {
    Ok(m) => m.world_id
    Err(e) => fail("unexpected migrate_v2 error: " + e)
  }
  let _ = unsaved_store.open_world(wid, create_new=true, fn(_r) { () })
  assert_eq(unsaved_store.active_authority(), Some(UnsavedAuthority))
  let mig_unsaved = V3StagedMigrator::new(v2_json, 0UL)
  let r_unsaved : Ref[Result[StagedMigrationReceipt, String]?] = { val: None }
  mig_unsaved.run(unsaved_store, fn(r) { r_unsaved.val = Some(r) })
  match r_unsaved.val {
    Some(Err(_)) => ()
    other => fail("expected UnsavedAuthority migration refusal, got " + @debug.to_string(other))
  }
  assert_false(mig_unsaved.destination_validated())

  //    c) OPFS open but IDB metadata store goes unavailable before metadata commit ->
  //       MUST fail closed (NEVER verify metadata in a memory-only map!).
  let store_no_idb_meta = V3RegionStore::new(cluster.open_handle("tab-no-meta"), idb)
  let _ = store_no_idb_meta.open_world(wid, migrate_legacy=true, fn(_r) { () })
  store_no_idb_meta.set_idb_available(false)
  let mig_no_meta = V3StagedMigrator::new(v2_json, 0UL)
  let r_no_meta : Ref[Result[StagedMigrationReceipt, String]?] = { val: None }
  mig_no_meta.run(store_no_idb_meta, fn(r) { r_no_meta.val = Some(r) })
  match r_no_meta.val {
    Some(Err(_)) => ()
    other =>
      fail(
        "Audit P2-14 violation: expected metadata write/readback failure when IDB unavailable, got " +
        @debug.to_string(other),
      )
  }
  assert_false(mig_no_meta.destination_validated())
  assert_eq(mig_no_meta.committed_meta(), None)
}

///|
test "RC14 Audit P0-1 + Audit P2-6: existing-world reopen fails closed on missing OR malformed authority record" {
  // 1. Exact "successful missing authority record on reopen" scenario (`Audit P0-1`):
  //    IDB is healthy and returns Ok(None) (key absent), OPFS is also available,
  //    create_new=false & migrate_legacy=false -> MUST fail closed leaving BOTH OPFS and IDB untouched!
  let cluster = @jopfs.MockOpfsCluster::new()
  let idb = @jidb.MockIndexedDbPort::new(client_id="sc3-p0-1-missing")
  let store1 = V3RegionStore::new(cluster.open_handle("tab-reopen"), idb)
  let r_missing : Ref[Result[@jopfs.StorageAuthority, @jopfs.OpfsError]?] = {
    val: None,
  }
  let _ = store1.open_world("world-missing-auth", fn(r) { r_missing.val = Some(r) })
  match r_missing.val {
    Some(Err(AuthorityMetadataUnavailable(_))) => ()
    other =>
      fail(
        "Audit P0-1 violation: expected AuthorityMetadataUnavailable on missing authority record, got " +
        @debug.to_string(other),
      )
  }
  assert_eq(store1.active_authority(), None)
  assert_eq(store1.authority_for("world-missing-auth"), None)
  assert_eq(cluster.recorded_authority("world-missing-auth"), None)

  // Explicit migrate_legacy=true initializes authority cleanly when migrating a legacy v2 world
  let r_mig : Ref[Result[@jopfs.StorageAuthority, @jopfs.OpfsError]?] = {
    val: None,
  }
  let _ = store1.open_world("world-missing-auth", migrate_legacy=true, fn(r) {
    r_mig.val = Some(r)
  })
  assert_eq(r_mig.val, Some(Ok(OpfsAuthority)))
  assert_eq(cluster.recorded_authority("world-missing-auth"), Some(OpfsAuthority))

  // 2. Malformed persisted authority record (`Audit P2-6`):
  //    Unrecognized TextVal tag -> MUST fail closed with AuthorityMetadataMalformed (never Ok(None)!)
  let put_bad_tag = @jidb.TxPlan::new(
    [@jidb.CHUNK_V3_PROBE_STORE_NAME],
    ReadWrite,
    [
      Put(
        store=@jidb.CHUNK_V3_PROBE_STORE_NAME,
        key=@jidb.StringKey("authority:world-malformed-tag"),
        value=@jidb.TextVal("corrupted_backend_v99"),
      ),
      Put(
        store=@jidb.CHUNK_V3_PROBE_STORE_NAME,
        key=@jidb.StringKey("authority:world-malformed-bin"),
        value=@jidb.BytesVal(b"not-text"),
      ),
    ],
    durability=StrictDurability,
  )
  let _ = @jidb.IndexedDbPort::run_tx(idb, put_bad_tag, fn(_r) { () })

  let store_bad1 = V3RegionStore::new(cluster.open_handle("tab-bad1"), idb)
  let r_bad1 : Ref[Result[@jopfs.StorageAuthority, @jopfs.OpfsError]?] = {
    val: None,
  }
  let _ = store_bad1.open_world("world-malformed-tag", create_new=true, fn(r) {
    r_bad1.val = Some(r)
  })
  match r_bad1.val {
    Some(Err(AuthorityMetadataMalformed(_))) => ()
    other =>
      fail(
        "Audit P2-6 violation: expected AuthorityMetadataMalformed for unrecognized tag, got " +
        @debug.to_string(other),
      )
  }
  assert_eq(store_bad1.active_authority(), None)

  let store_bad2 = V3RegionStore::new(cluster.open_handle("tab-bad2"), idb)
  let r_bad2 : Ref[Result[@jopfs.StorageAuthority, @jopfs.OpfsError]?] = {
    val: None,
  }
  let _ = store_bad2.open_world("world-malformed-bin", fn(r) {
    r_bad2.val = Some(r)
  })
  match r_bad2.val {
    Some(Err(AuthorityMetadataMalformed(_))) => ()
    other =>
      fail(
        "Audit P2-6 violation: expected AuthorityMetadataMalformed for non-text record, got " +
        @debug.to_string(other),
      )
  }
  assert_eq(store_bad2.active_authority(), None)
}

///|
test "RC14 Audit P1-3: retry cap MAX_RETRY_ATTEMPTS=5 transitions to terminal PersistFailed without hanging idle count" {
  let cluster = @jopfs.MockOpfsCluster::new()
  cluster.set_opfs_available(false)
  let idb = @jidb.MockIndexedDbPort::new(client_id="sc3-retry-cap")
  let store = V3RegionStore::new(cluster.open_handle("tab-cap"), idb)
  let sess = V3HydrationSession::new(store, "world-cap")
  let opened : Ref[Result[@jopfs.StorageAuthority, @jopfs.OpfsError]?] = {
    val: None,
  }
  let _ = sess.open_active_world(0L, create_new=true, fn(r) {
    opened.val = Some(r)
  })
  assert_eq(opened.val, Some(Ok(IndexedDbAuthority)))

  // Force persistent IDB write failures
  store.set_idb_available(false)

  let last_res : Ref[PersistResult?] = { val: None }
  let _ = sess.persist_edit(3, 4, b"doomed-chunk", 100L, fn(r) {
    last_res.val = Some(r)
  })
  match last_res.val {
    Some(DeferredRetry(retry_count=1, ..)) => ()
    other => fail("expected DeferredRetry(1), got " + @debug.to_string(other))
  }
  assert_eq(sess.active_non_conflicted_pending_count(), 1)
  assert_false(sess.has_terminal_failures())

  // Pump retries 2..5
  for attempt = 2; attempt <= @jopfs.MAX_RETRY_ATTEMPTS; attempt = attempt + 1 {
    last_res.val = None
    let dispatched = sess.flush_due_retries(
      100L + attempt.to_int64() * 10000L,
      fn(_x, _z, r) { last_res.val = Some(r) },
    )
    assert_eq(dispatched, 1)
    if attempt < @jopfs.MAX_RETRY_ATTEMPTS {
      match last_res.val {
        Some(DeferredRetry(retry_count=rc, ..)) => assert_eq(rc, attempt)
        other =>
          fail("expected DeferredRetry(" + attempt.to_string() + "), got " + @debug.to_string(other))
      }
      assert_eq(sess.active_non_conflicted_pending_count(), 1)
    } else {
      match last_res.val {
        Some(PersistFailed(_)) => ()
        other =>
          fail("expected terminal PersistFailed on retry 5, got " + @debug.to_string(other))
      }
      assert_eq(sess.active_non_conflicted_pending_count(), 0)
      assert_true(sess.has_terminal_failures())
      assert_eq(sess.terminal_failure_count(), 1)
      assert_true(sess.unsaved_indicator_visible())
      assert_eq(sess.in_flight_persist_count(), 0)
    }
  }

  // Subsequent retry ticks dispatch 0 (settled terminally!)
  assert_eq(sess.flush_due_retries(9999999L, fn(_x, _z, _r) { () }), 0)
}

///|
test "RC15 Audit P2-4 + Audit P1-3: open_active_world Err fails queued edits; Keep Disk returns exact disk_payload and Overwrite writes fresh bytes" {
  // 1. Pre-open queued edits fail cleanly when open_active_world returns Err (`Audit P2-4`)
  let cluster = @jopfs.MockOpfsCluster::new()
  let idb = @jidb.MockIndexedDbPort::new(client_id="sc3-rc15-open-err")
  let store = V3RegionStore::new(cluster.open_handle("tab-fail"), idb)
  let sess = V3HydrationSession::new(store, "world-missing-on-open")

  let cb1_events : Array[PersistResult] = []
  let cb2_events : Array[PersistResult] = []
  let _ = sess.persist_edit(0, 0, b"pre-open-0-0", 10L, fn(r) {
    cb1_events.push(r)
  })
  let _ = sess.persist_edit(1, 0, b"pre-open-1-0", 20L, fn(r) {
    cb2_events.push(r)
  })
  assert_eq(cb1_events, [QueuedWhileOpening])
  assert_eq(cb2_events, [QueuedWhileOpening])
  assert_eq(sess.active_non_conflicted_pending_count(), 2)

  // Opening existing world without persisted authority fails closed -> both queued edits fail terminally!
  let open_res : Ref[Result[@jopfs.StorageAuthority, @jopfs.OpfsError]?] = {
    val: None,
  }
  let _ = sess.open_active_world(30L, create_new=false, fn(r) {
    open_res.val = Some(r)
  })
  match open_res.val {
    Some(Err(AuthorityMetadataUnavailable(_))) => ()
    other =>
      fail(
        "expected AuthorityMetadataUnavailable on missing world open, got " +
        @debug.to_string(other),
      )
  }
  assert_eq(sess.active_non_conflicted_pending_count(), 0)
  assert_true(sess.has_terminal_failures())
  assert_eq(sess.terminal_failure_count(), 2)
  assert_true(sess.unsaved_indicator_visible())
  assert_eq(cb1_events.length(), 2)
  assert_eq(cb2_events.length(), 2)
  match cb1_events[1] {
    PersistFailed(AuthorityMetadataUnavailable(_)) => ()
    other =>
      fail("expected PersistFailed on queued edit 1, got " + @debug.to_string(other))
  }
  match cb2_events[1] {
    PersistFailed(AuthorityMetadataUnavailable(_)) => ()
    other =>
      fail("expected PersistFailed on queued edit 2, got " + @debug.to_string(other))
  }

  // 2. Conflict resolution inspection + Keep Disk exact payload + Overwrite fresh payload (`Audit P1-3`)
  let auth_reg = AuthorityRegistry::new()
  let tab_a = V3RegionStore::new(
    cluster.open_handle("rc15-tab-a"),
    idb,
    authorities=auth_reg,
  )
  let _ = tab_a.open_world("world-rc15-conf", create_new=true, fn(_r) { () })
  let disk_a = make_canonical_sc3c(b'\xA1')
  let disk_b = make_canonical_sc3c(b'\xB2')
  let _ = tab_a.write_chunk("world-rc15-conf", 5, 5, 2UL, disk_a, fn(_o) { () })
  let _ = tab_a.write_chunk("world-rc15-conf", 6, 6, 3UL, disk_b, fn(_o) { () })

  let tab_b_store = V3RegionStore::new(
    cluster.open_handle("rc15-tab-b"),
    idb,
    authorities=auth_reg,
  )
  let tab_b = V3HydrationSession::new(tab_b_store, "world-rc15-conf")
  let _ = tab_b.open_active_world(100L, fn(_r) { () })

  // Trigger divergent conflicts on (5,5) and (6,6)
  let r5 : Ref[PersistResult?] = { val: None }
  let _ = tab_b.persist_edit(5, 5, make_canonical_sc3c(b'\x11'), 110L, fn(r) {
    r5.val = Some(r)
  })
  assert_eq(r5.val, Some(PreservedDiskConflict(2UL)))

  let r6 : Ref[PersistResult?] = { val: None }
  let _ = tab_b.persist_edit(6, 6, make_canonical_sc3c(b'\x22'), 120L, fn(r) {
    r6.val = Some(r)
  })
  assert_eq(r6.val, Some(PreservedDiskConflict(3UL)))
  assert_eq(tab_b.conflict_count(), 2)
  assert_eq(tab_b.all_conflicts().length(), 2)
  assert_true(tab_b.first_conflict() is Some(_))

  // Keep Disk on (5,5) returns exact (2UL, disk_a) so engine can re-hydrate!
  match tab_b.resolve_conflict_keep_disk(5, 5) {
    Some((rev, payload)) => {
      assert_eq(rev, 2UL)
      assert_true(@jopfs.bytes_equal(payload, disk_a))
    }
    None => fail("expected Some((2, disk_a)) from Keep Disk")
  }
  assert_eq(tab_b.conflict_count(), 1)

  // Overwrite on (6,6) with FRESH live canonical bytes writes fresh_b (NOT stale 0x22) at rev 4!
  let fresh_b = make_canonical_sc3c(b'\xF9')
  let ov6 : Ref[PersistResult?] = { val: None }
  let _ = tab_b.resolve_conflict_overwrite(6, 6, fresh_b, 130L, fn(r) {
    ov6.val = Some(r)
  })
  assert_eq(ov6.val, Some(PersistedDurable(4UL)))
  assert_eq(tab_b.conflict_count(), 0)
  assert_eq(tab_b.first_conflict(), None)

  let rd6 : Ref[Result[@jopfs.ChunkReadOutcome, @jopfs.OpfsError]?] = {
    val: None,
  }
  let _ = tab_a.read_chunk("world-rc15-conf", 6, 6, fn(r) { rd6.val = Some(r) })
  match rd6.val {
    Some(Ok(Found(rec))) => {
      assert_eq(rec.revision, 4UL)
      assert_true(@jopfs.bytes_equal(rec.payload, fresh_b))
    }
    other => fail("expected fresh_b at rev 4 on disk, got " + @debug.to_string(other))
  }
}
