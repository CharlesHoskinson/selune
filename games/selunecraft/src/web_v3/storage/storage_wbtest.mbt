///|
/// 3-target (`native`/`js`/`wasm-gc`) verification tests for `games/selunecraft/src/web_v3/storage`
/// covering `SWB3-061`, `SWB3-033`..`SWB3-047`, `SC3-A-013`, and `SC3-A-018` / `D1`.

///|
fn make_canonical_sc3c(tag : Byte) -> Bytes {
  let buf : FixedArray[Byte] = FixedArray::make(
    @jopfs.CANONICAL_CHUNK_BYTES,
    tag,
  )
  // "SC3C" little-endian (0x53433343)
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
  let auth_reg = AuthorityRegistry::new()

  // Session 1: open world (OPFS), write canonical 24588-byte SC3C payload
  let store1 = V3RegionStore::new(
    cluster.open_handle("tab-1"),
    idb,
    authorities=auth_reg,
  )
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

  // Negative control: non-canonical payload rejected when require_canonical=true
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

  // Session 2 (Reload / Resume on fresh handle): hydrate_chunk hits OPFS directly!
  let store2 = V3RegionStore::new(
    cluster.open_handle("tab-2"),
    idb,
    authorities=auth_reg,
  )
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

  // Missing chunk returns NeedsWorkerGeneration (and marks key hydrated)
  let miss : Ref[HydrationResult?] = { val: None }
  let _ = sess2.hydrate_chunk(9, 9, fn(r) { miss.val = Some(r) })
  assert_eq(miss.val, Some(NeedsWorkerGeneration))
}

///|
test "SWB3-040 SWB3-041 SWB3-042 hydrated stale/conflict reconcile-and-retry vs un-hydrated disk preservation" {
  let cluster = @jopfs.MockOpfsCluster::new()
  let idb = @jidb.MockIndexedDbPort::new(client_id="sc3-reconcile")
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

  // 1. Hydrate (2,-2) at rev 3, then external tab advances disk to rev 6 -> local edit reconciles & persists at rev 7!
  let _ = sess.hydrate_chunk(2, -2, fn(_r) { () })
  let _ = ext_store.write_chunk("world-rec", 2, -2, 6UL, b"ext-rev-6", fn(_o) {
    ()
  })
  let p_res : Ref[PersistResult?] = { val: None }
  let _ = sess.persist_edit(2, -2, b"local-reconciled-7", 100L, fn(r) {
    p_res.val = Some(r)
  })
  assert_eq(p_res.val, Some(ReconciledAndPersisted(7UL, attempts=2)))
  assert_false(sess.is_chunk_pinned_dirty(2, -2))
  assert_false(sess.unsaved_indicator_visible())

  let rd1 : Ref[Result[@jopfs.ChunkReadOutcome, @jopfs.OpfsError]?] = {
    val: None,
  }
  let _ = ext_store.read_chunk("world-rec", 2, -2, fn(r) { rd1.val = Some(r) })
  match rd1.val {
    Some(Ok(Found(rec))) => {
      assert_eq(rec.revision, 7UL)
      assert_true(@jopfs.bytes_equal(rec.payload, b"local-reconciled-7"))
    }
    other => fail("expected rev 7 on disk, got " + @debug.to_string(other))
  }

  // 2. Un-hydrated chunk (7,7): disk has rev 4 -> local edit tries rev 1 -> PreservedDiskConflict, disk untouched!
  let u_res : Ref[PersistResult?] = { val: None }
  let _ = sess.persist_edit(7, 7, b"blind-overwrite-attempt", 200L, fn(r) {
    u_res.val = Some(r)
  })
  assert_eq(u_res.val, Some(PreservedDiskConflict(4UL)))
  assert_true(sess.unsaved_indicator_visible())

  let rd2 : Ref[Result[@jopfs.ChunkReadOutcome, @jopfs.OpfsError]?] = {
    val: None,
  }
  let _ = ext_store.read_chunk("world-rec", 7, 7, fn(r) { rd2.val = Some(r) })
  match rd2.val {
    Some(Ok(Found(rec))) => {
      assert_eq(rec.revision, 4UL)
      assert_true(@jopfs.bytes_equal(rec.payload, b"disk-protected"))
    }
    other => fail("expected protected disk rev 4, got " + @debug.to_string(other))
  }
}

///|
test "SWB3-043 SWB3-044 SWB3-045 SWB3-047 pre-open edit queue, world-switch fence, and reopen refusal" {
  let cluster = @jopfs.MockOpfsCluster::new()
  let idb = @jidb.MockIndexedDbPort::new(client_id="sc3-auth")
  let auth_reg = AuthorityRegistry::new()
  let store = V3RegionStore::new(
    cluster.open_handle("tab-1"),
    idb,
    authorities=auth_reg,
  )
  let sess = V3HydrationSession::new(store, "world-preopen")

  // Queue edit while store is still opening (`SWB3-043`)
  let q_res : Ref[PersistResult?] = { val: None }
  let _ = sess.persist_edit(0, 0, b"queued-edit", 10L, fn(r) { q_res.val = Some(r) })
  assert_eq(q_res.val, Some(QueuedWhileOpening))
  assert_true(sess.is_chunk_pinned_dirty(0, 0))

  // Open completes -> queued edit flushes automatically to OPFS!
  let op : Ref[Result[@jopfs.StorageAuthority, @jopfs.OpfsError]?] = {
    val: None,
  }
  let _ = sess.open_active_world(20L, fn(r) { op.val = Some(r) })
  assert_eq(op.val, Some(Ok(OpfsAuthority)))
  assert_false(sess.is_chunk_pinned_dirty(0, 0))

  let rd : Ref[Result[@jopfs.ChunkReadOutcome, @jopfs.OpfsError]?] = {
    val: None,
  }
  let _ = store.read_chunk("world-preopen", 0, 0, fn(r) { rd.val = Some(r) })
  match rd.val {
    Some(Ok(Found(rec))) => assert_true(@jopfs.bytes_equal(rec.payload, b"queued-edit"))
    other => fail("expected pre-open edit flushed, got " + @debug.to_string(other))
  }

  // Reopen world when recorded OPFS authority becomes unavailable -> refused (`SWB3-045`)
  cluster.set_opfs_available(false)
  let sess2 = V3HydrationSession::new(store, "world-preopen")
  let op2 : Ref[Result[@jopfs.StorageAuthority, @jopfs.OpfsError]?] = {
    val: None,
  }
  let _ = sess2.open_active_world(30L, fn(r) { op2.val = Some(r) })
  match op2.val {
    Some(Err(AuthorityUnavailable(_))) => ()
    other => fail("expected AuthorityUnavailable on reopen, got " + @debug.to_string(other))
  }
  assert_true(sess2.is_writable_refused())
  assert_true(sess2.unsaved_indicator_visible())

  let ref_res : Ref[PersistResult?] = { val: None }
  let _ = sess2.persist_edit(1, 1, b"blocked", 40L, fn(r) { ref_res.val = Some(r) })
  match ref_res.val {
    Some(PersistRefused(AuthorityUnavailable(_))) => ()
    other => fail("expected PersistRefused, got " + @debug.to_string(other))
  }
}

///|
test "SC3-A-013 SWB3-044 IndexedDB fallback retains >= 1024 chunks through V3RegionStore when OPFS unavailable" {
  let cluster = @jopfs.MockOpfsCluster::new()
  cluster.set_opfs_available(false)
  let idb = @jidb.MockIndexedDbPort::new(client_id="sc3-idb-1024")
  idb.set_revision_limit(10000)
  let auth_reg = AuthorityRegistry::new()
  let store = V3RegionStore::new(
    cluster.open_handle("tab-idb"),
    idb,
    authorities=auth_reg,
  )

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

  let spot : Ref[Result[@jopfs.ChunkReadOutcome, @jopfs.OpfsError]?] = {
    val: None,
  }
  let _ = store.read_chunk("world-idb-only", 15, 15, fn(r) { spot.val = Some(r) })
  match spot.val {
    Some(Ok(Found(rec))) => {
      assert_eq(rec.revision, 1UL)
      assert_true(
        @jopfs.bytes_equal(
          rec.payload,
          @jidb.string_to_utf8_bytes("idb-chunk-1023"),
        ),
      )
    }
    other => fail("expected chunk 1023 readback, got " + @debug.to_string(other))
  }
}

///|
test "SC3-A-018 D1 atomic staged v2->v3 migration commits with full readback and preserves source on mid-flight interrupt" {
  let cluster = @jopfs.MockOpfsCluster::new()
  let idb = @jidb.MockIndexedDbPort::new(client_id="sc3-migrate")
  let auth_reg = AuthorityRegistry::new()
  let store = V3RegionStore::new(
    cluster.open_handle("tab-mig"),
    idb,
    authorities=auth_reg,
  )
  let save_json = sample_v2_save_json()
  let wid = match @scweb.migrate_v2(save_json) {
    Ok(m) => m.world_id
    Err(e) => fail("unexpected migrate_v2 error: " + e)
  }
  let _ = store.open_world(wid, fn(_r) { () })

  // 1. Mid-flight interruption after 2 chunks: source stays intact & prior rev 4 stays active!
  let interrupted = V3StagedMigrator::new(save_json, 4UL)
  let res_int : Ref[Result[StagedMigrationReceipt, String]?] = { val: None }
  interrupted.run(store, interrupt_after_chunks=2, fn(r) { res_int.val = Some(r) })
  match res_int.val {
    Some(Err(_)) => ()
    other => fail("expected interrupted error, got " + @debug.to_string(other))
  }
  assert_true(interrupted.source_intact())
  assert_false(interrupted.destination_validated())
  assert_eq(interrupted.active_committed_rev(), 4UL)
  assert_eq(interrupted.source_save(), save_json)

  // 2. Full migration retry succeeds: all 49 chunks written & readback-verified, active rev advances 4 -> 5!
  let full = V3StagedMigrator::new(save_json, 4UL)
  let res_ok : Ref[Result[StagedMigrationReceipt, String]?] = { val: None }
  full.run(store, fn(r) { res_ok.val = Some(r) })
  match res_ok.val {
    Some(Ok(rcpt)) => {
      assert_eq(rcpt.world_id, wid)
      assert_eq(rcpt.committed_rev, 5UL)
      assert_eq(rcpt.migrated_chunks, 49)
      assert_eq(rcpt.verified_readbacks, 49)
      assert_true(rcpt.destination_validated)
      assert_true(rcpt.source_intact)
    }
    other => fail("expected migration receipt, got " + @debug.to_string(other))
  }
  assert_true(full.destination_validated())
  assert_eq(full.active_committed_rev(), 5UL)
}
