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
  let _ = store1.open_world("world-save-1", fn(r) { opened1.val = Some(r) })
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
  let _ = store1.open_world("world-stay-idb", fn(r) { op1.val = Some(r) })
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
  let _ = store3.open_world("world-stay-opfs", fn(r) { op3.val = Some(r) })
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

  // 3. UnsavedAuthority (both OPFS and IDB unavailable) MUST return Unsaved (NEVER Durable!) and keep unsaved indicator ON!
  let store_mem = V3RegionStore::new(cluster.open_handle("tab-mem"), idb)
  store_mem.set_idb_available(false)
  let sess_mem = V3HydrationSession::new(store_mem, "world-mem-only")
  let op_m : Ref[Result[@jopfs.StorageAuthority, @jopfs.OpfsError]?] = {
    val: None,
  }
  let _ = sess_mem.open_active_world(0L, fn(r) { op_m.val = Some(r) })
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
test "GA Council: RejectedConflict reads disk and preserves ConflictSnapshot; superseded edit A never overwrites edit B" {
  let cluster = @jopfs.MockOpfsCluster::new()
  let idb = @jidb.MockIndexedDbPort::new(client_id="sc3-conflict-seq")
  let auth_reg = AuthorityRegistry::new()

  let ext_store = V3RegionStore::new(
    cluster.open_handle("ext"),
    idb,
    authorities=auth_reg,
  )
  let _ = ext_store.open_world("world-rec", fn(_r) { () })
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
  //    local edit tries rev 4 -> RejectedConflict -> reads disk rev 4, records ConflictSnapshot, reconciles at rev 5!
  let _ = sess.hydrate_chunk(2, -2, fn(_r) { () })
  let _ = ext_store.write_chunk("world-rec", 2, -2, 4UL, b"ext-conflict-4", fn(
    _o,
  ) {
    ()
  })
  let p_res : Ref[PersistResult?] = { val: None }
  let _ = sess.persist_edit(2, -2, b"local-reconciled-5", 100L, fn(r) {
    p_res.val = Some(r)
  })
  assert_eq(p_res.val, Some(ReconciledAndPersisted(5UL, attempts=2)))
  match sess.conflict_snapshot(2, -2) {
    Some(snap) => {
      assert_eq(snap.disk_revision, 4UL)
      assert_true(@jopfs.bytes_equal(snap.disk_payload, b"ext-conflict-4"))
      assert_true(@jopfs.bytes_equal(snap.local_payload, b"local-reconciled-5"))
    }
    None => fail("expected ConflictSnapshot preserved after RejectedConflict")
  }

  // 2. Un-hydrated chunk (7,7): disk has rev 4 -> local edit tries rev 1 -> PreservedDiskConflict, disk untouched!
  let u_res : Ref[PersistResult?] = { val: None }
  let _ = sess.persist_edit(7, 7, b"blind-overwrite-attempt", 200L, fn(r) {
    u_res.val = Some(r)
  })
  assert_eq(u_res.val, Some(PreservedDiskConflict(4UL)))
  assert_true(sess.unsaved_indicator_visible())

  // 3. Superseded edit A paused in OPFS while edit B arrives -> edit A MUST NOT overwrite edit B!
  let _ = sess.hydrate_chunk(4, 4, fn(_r) { () })
  cluster.pause_next_before_commit(true)
  let res_a : Ref[PersistResult?] = { val: None }
  let _ = sess.persist_edit(4, 4, b"edit-A-older", 300L, fn(r) { res_a.val = Some(r) })
  assert_eq(res_a.val, None)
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
  let _ = store.open_world("world-idb-only", fn(r) { opened.val = Some(r) })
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
  let _ = store.open_world(wid, fn(_r) { () })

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
