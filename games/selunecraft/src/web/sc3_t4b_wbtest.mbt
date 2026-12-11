///|
/// White-box verification suite for Track T4B:
/// Authoritative Chunk Storage, OPFS Regions, IDB Fallback, Revision Serialization,
/// v2 Migration, Day-Length Save Loader, and Lunar-Phase Midnight Round-Trip
/// (`SC3-A-011`, `SC3-A-013`, `SC3-A-014`, `SC3-A-015`, `SC3-A-018`,
///  `SC3-A-021`, `SC3-A-022`, `SC3-A-024`, `SC3-A-025`,
///  `SC3-C-007`, `SC3-C-015`, `SC3-C-016`).

///|
fn must_parse_json(raw : String) -> Json {
  let parsed : Result[Json, String] = Result::Ok(@json.parse(raw)) catch {
    e => Result::Err(e.to_string())
  }
  match parsed {
    Result::Ok(j) => j
    Result::Err(e) => abort("failed to parse JSON: " + e)
  }
}

///|
fn make_payload(tag : Int32, seed : Int32) -> Bytes {
  let buf : FixedArray[Byte] = FixedArray::make(32, b'\x00')
  for i in 0..<32 {
    buf[i] = ((tag * 31 + seed * 17 + i * 7) & 0xFF).to_byte()
  }
  Bytes::from_array(buf)
}

///|
fn flip_byte_at(raw : Bytes, idx : Int32) -> Bytes {
  let out : FixedArray[Byte] = FixedArray::make(raw.length(), b'\x00')
  for i in 0..<raw.length() {
    out[i] = raw[i]
  }
  out[idx] = (out[idx].to_int() ^ 0xFF).to_byte()
  Bytes::from_array(out)
}

///|
test "SC3-A-011 region_of floor division, 1024-chunk single region file reload, and corrupt entry quarantine" {
  // Verify true floor division across positive and negative boundaries
  assert_eq(region_of(0, 0), (0, 0))
  assert_eq(region_of(31, 31), (0, 0))
  assert_eq(region_of(32, 0), (1, 0))
  assert_eq(region_of(-1, -1), (-1, -1))
  assert_eq(region_of(-32, -32), (-1, -1))
  assert_eq(region_of(-33, -33), (-2, -2))
  assert_eq(region_local_slot(-1, -1), 1023)
  assert_eq(region_local_slot(-32, -32), 0)
  assert_eq(region_local_slot(-33, -33), 1023)
  assert_eq(region_local_slot(0, 0), 0)
  assert_eq(region_local_slot(31, 31), 1023)

  // Save all 1,024 modified chunks of negative region (-1, -1): cx in -32..-1, cz in -32..-1
  let opfs = OpfsRegionStore::new("world-opfs-1")
  for cz in -32..<0 {
    for cx in -32..<0 {
      let key : StoreChunkKey = { cx, cz }
      let slot = region_local_slot(cx, cz)
      let payload = make_payload(slot, 1)
      assert_eq(opfs.write_chunk(key, 1L, 3, 3, payload), Ok(()))
    }
  }
  // All 1,024 chunks live in exactly ONE region file
  assert_eq(opfs.region_file_count(), 1)
  let raw_file = match opfs.region_file_bytes(-1, -1) {
    Some(b) => b
    None => abort("expected persisted region file (-1, -1)")
  }

  // Simulate page reload into a fresh OpfsRegionStore from that one region file
  let reloaded = OpfsRegionStore::new("world-opfs-1")
  reloaded.put_raw_region_file(-1, -1, raw_file)
  let report = reloaded.reload_from_files()
  assert_eq(report.loaded_count, 1024)
  assert_eq(report.quarantined.length(), 0)
  for cz in -32..<0 {
    for cx in -32..<0 {
      let key : StoreChunkKey = { cx, cz }
      let slot = region_local_slot(cx, cz)
      let expected = make_payload(slot, 1)
      match reloaded.read_chunk(key) {
        Some(entry) => {
          assert_eq(entry.rev, 1L)
          assert_eq(entry.bytes, expected)
        }
        None => abort("missing chunk after single-region reload")
      }
    }
  }

  // Negative control: corrupt ONE chunk entry (slot 517) inside the region file
  let damaged_slot : Int32 = 517
  let damaged_key = region_slot_to_chunk_key(-1, -1, damaged_slot)
  let pay_off = match region_payload_offset(raw_file, damaged_slot) {
    Some(o) => o
    None => abort("missing payload offset for slot 517")
  }
  let corrupted_file = flip_byte_at(raw_file, pay_off + 3)
  let recovery_store = OpfsRegionStore::new("world-opfs-1")
  recovery_store.put_raw_region_file(-1, -1, corrupted_file)
  let bad_report = recovery_store.reload_from_files()

  // The other 1,023 chunks load cleanly; damaged entry is quarantined, reported, and NOT regenerated
  assert_eq(bad_report.loaded_count, 1023)
  assert_eq(bad_report.quarantined.length(), 1)
  assert_eq(bad_report.quarantined[0].key, damaged_key)
  assert_eq(bad_report.quarantined[0].slot, damaged_slot)
  assert_true(bad_report.quarantined[0].raw_bytes.length() == 32)
  assert_true(recovery_store.is_quarantined(damaged_key))
  assert_true(recovery_store.read_chunk(damaged_key) is None)
  // Spot-check an intact neighbor still loads unchanged
  let intact_key = region_slot_to_chunk_key(-1, -1, 518)
  match recovery_store.read_chunk(intact_key) {
    Some(e) => assert_eq(e.bytes, make_payload(518, 1))
    None => abort("intact chunk 518 should load")
  }
}

///|
test "SC3-A-013 IndexedDB fallback persists 1024 chunks, keeps authority when OPFS returns, and detects uncommitted tx" {
  let idb = IdbChunkStore::new()
  let opfs = OpfsRegionStore::new("world-idb-1")
  // Created when OPFS is unavailable -> IndexedDB is chosen as permanent authority
  let store = ChunkStore::create_with_backends(
    "world-idb-1",
    false,
    true,
    Some(opfs),
    Some(idb),
  )
  assert_eq(store.persistence(), Idb)
  for i in 0..<1024 {
    let key : StoreChunkKey = { cx: i % 32 - 16, cz: i / 32 - 16 }
    assert_eq(store.write(key, 1L, make_payload(i, 2)), Durable)
  }
  assert_eq(idb.committed_count("world-idb-1"), 1024)
  assert_eq(opfs.region_file_count(), 0)

  // Page reloads later when OPFS IS available: authority MUST stay Idb and all 1,024 chunks reload unchanged
  let reopened = match
    ChunkStore::open_with_backends(
      "world-idb-1",
      Idb,
      true,
      true,
      Some(opfs),
      Some(idb),
    ) {
    Ok(s) => s
    Err(e) => abort("unexpected reopen failure: " + e)
  }
  assert_eq(reopened.persistence(), Idb)
  assert_eq(reopened.stored_chunk_count(), 1024)
  for i in 0..<1024 {
    let key : StoreChunkKey = { cx: i % 32 - 16, cz: i / 32 - 16 }
    match reopened.read(key) {
      Some(rec) => {
        assert_eq(rec.rev, 1L)
        assert_eq(rec.bytes, make_payload(i, 2))
      }
      None => abort("missing chunk after IDB reload")
    }
  }

  // Negative control: IDB fallback that writes without committing its transaction loses edits on reload
  let buggy_idb = IdbChunkStore::new()
  buggy_idb.set_auto_commit(false)
  let buggy_store = ChunkStore::create_with_backends(
    "world-idb-uncommitted",
    false,
    true,
    None,
    Some(buggy_idb),
  )
  for i in 0..<1024 {
    let key : StoreChunkKey = { cx: i % 32, cz: i / 32 }
    assert_eq(buggy_store.write(key, 1L, make_payload(i, 9)), Durable)
  }
  let after_reload = match
    ChunkStore::open_with_backends(
      "world-idb-uncommitted",
      Idb,
      false,
      true,
      None,
      Some(buggy_idb),
    ) {
    Ok(s) => s
    Err(e) => abort(e)
  }
  // Uncommitted edits are missing after reload
  assert_eq(after_reload.stored_chunk_count(), 0)
}

///|
test "SC3-A-014 failed quota chunk write stays queued in retry_queue and succeeds on retry" {
  let opfs = OpfsRegionStore::new("world-retry")
  let store = ChunkStore::create_with_backends(
    "world-retry",
    true,
    true,
    Some(opfs),
    None,
  )
  let key : StoreChunkKey = { cx: -3, cz: 7 }
  let edited = make_payload(42, 3)

  // Fail the first write with a quota error
  store.set_fail_next_write(Some("QuotaExceededError: disk quota full"))
  match store.write(key, 1L, edited) {
    Failed(msg) => assert_true(msg.contains("QuotaExceededError"))
    _ => abort("expected Failed on quota error")
  }
  // Edit remains queued in retry_queue and not yet durable
  assert_eq(store.retry_queue_len(), 1)
  assert_true(store.has_pending_retry(key))
  assert_eq(store.durable_revision(key), 0L)

  // Retry succeeds and clears retry_queue
  let retry_results = store.retry_pending()
  assert_eq(retry_results.length(), 1)
  assert_eq(retry_results[0], (key, Durable))
  assert_eq(store.retry_queue_len(), 0)
  assert_eq(store.durable_revision(key), 1L)

  // Reload confirms the edit persisted durably
  let reloaded = match
    ChunkStore::open_with_backends("world-retry", Opfs, true, true, Some(opfs), None) {
    Ok(s) => s
    Err(e) => abort(e)
  }
  match reloaded.read(key) {
    Some(rec) => {
      assert_eq(rec.rev, 1L)
      assert_eq(rec.bytes, edited)
    }
    None => abort("expected edited chunk after retry and reload")
  }
}

///|
test "SC3-A-015 unsaved world marker when neither OPFS nor IDB is available" {
  let store = ChunkStore::create("world-ephemeral", false, false)
  assert_eq(store.persistence(), Unsaved)
  assert_true(store.is_unsaved())
  assert_true(store.save_menu_status().contains("Unsaved"))
  assert_true(store.save_menu_status().contains("nothing is stored"))

  let key : StoreChunkKey = { cx: 0, cz: 0 }
  match store.write(key, 1L, make_payload(1, 1)) {
    Failed(_) => ()
    _ => abort("unsaved world must not claim durable storage")
  }
  assert_eq(store.stored_chunk_count(), 0)
  assert_eq(store.durable_revision(key), 0L)

  // Reopening an Unsaved world stays marked Unsaved
  let reopened = match ChunkStore::open("world-ephemeral", Unsaved, false, false) {
    Ok(s) => s
    Err(e) => abort(e)
  }
  assert_eq(reopened.persistence(), Unsaved)
  assert_true(reopened.is_unsaved())
}

///|
test "SC3-A-018 v2 save migration preserves terrain edits inventory position, retains source on interrupt, detects v3 regen" {
  // Build a real v2 save with edits, inventory, and custom player position
  ignore(mc_new_world(0, 20261128, 0, 1))
  let st = get_or_init_state()
  st.player.x = 41.25
  st.player.y = 22.5
  st.player.z = 59.75
  st.sky.tod = 0.625
  st.sky.lunar_phase = 5
  st.inv.slots[0] = Stack(StonePickaxe, 1, 120)
  st.inv.slots[3] = Stack(Coal, 14, 0)
  let mut expected_inv_count : Int32 = 0
  for i in 0..<@survival.INVENTORY_SLOTS {
    match st.inv.slots[i] {
      Empty => ()
      _ => expected_inv_count = expected_inv_count + 1
    }
  }
  let (ex1, ey1, ez1) = @world.unpack_voxel_index(900)
  let (ex2, ey2, ez2) = @world.unpack_voxel_index(12)
  ignore(st.world.set_block(ex1, ey1, ez1, @world.BLOCK_MARBLE))
  ignore(st.world.set_block(ex2, ey2, ez2, @world.BLOCK_LANTERN))
  let expected_hash = st.world.world_hash()
  let sample_x = 17
  let sample_y = 10
  let sample_z = 23
  let expected_v2_terrain_block = st.world.get_block(
    sample_x,
    sample_y,
    sample_z,
  )
  let v2_json_str = mc_save()
  let v2_json = must_parse_json(v2_json_str)

  // Acceptance: migrate_v2 preserves every v2 block, player position, and inventory
  let migrated = match migrate_v2(v2_json) {
    Ok(m) => m
    Err(e) => abort("migrate_v2 failed: " + e)
  }
  assert_true(migrated.validated)
  assert_eq(migrated.chunks.length(), 49)
  assert_eq(migrated.world_hash, expected_hash)
  assert_eq(migrated.get_block(ex1, ey1, ez1), Some(@world.BLOCK_MARBLE))
  assert_eq(migrated.get_block(ex2, ey2, ez2), Some(@world.BLOCK_LANTERN))
  assert_eq(
    migrated.get_block(sample_x, sample_y, sample_z),
    Some(expected_v2_terrain_block),
  )
  assert_true((migrated.player.x - 41.25).abs() < 0.01)
  assert_true((migrated.player.y - 22.5).abs() < 0.01)
  assert_true((migrated.player.z - 59.75).abs() < 0.01)
  assert_eq(migrated.inventory.length(), expected_inv_count)
  let mut found_pickaxe = false
  let mut found_coal = false
  for item in migrated.inventory {
    if item.slot == 0 && item.count == 1 && item.durability == 120 {
      found_pickaxe = true
    }
    if item.slot == 3 && item.count == 14 {
      found_coal = true
    }
  }
  assert_true(found_pickaxe)
  assert_true(found_coal)

  // Crash-safety: interrupted migration keeps source save intact and reopens prior committed rev
  let opfs_interrupted = OpfsRegionStore::new(migrated.world_id)
  let dest_interrupted = ChunkStore::create_with_backends(
    migrated.world_id,
    true,
    true,
    Some(opfs_interrupted),
    None,
  )
  let session = V2MigrationSession::new(v2_json, 7L)
  assert_true(session.source_intact())
  match session.run(dest_interrupted, interrupt_after_chunks=10) {
    Err(msg) => assert_true(msg.contains("interrupted"))
    Ok(_) => abort("expected interrupted migration error")
  }
  assert_true(session.source_intact())
  assert_true(!session.destination_validated())
  assert_eq(session.active_committed_rev(), 7L)

  // Full migration completes, validates destination, and advances committed rev
  let opfs_ok = OpfsRegionStore::new(migrated.world_id)
  let dest_ok = ChunkStore::create_with_backends(
    migrated.world_id,
    true,
    true,
    Some(opfs_ok),
    None,
  )
  let receipt = match session.run(dest_ok) {
    Ok(r) => r
    Err(e) => abort("full migration failed: " + e)
  }
  assert_eq(receipt.migrated_chunks, 49)
  assert_eq(receipt.committed_rev, 8L)
  assert_eq(receipt.world_hash, expected_hash)
  assert_true(receipt.source_released)
  assert_true(session.destination_validated())
  assert_eq(session.active_committed_rev(), 8L)

  // Negative control: regenerating terrain with a different (v3) generator diverges from v2 hash
  let mutated_v3_world = @world.World::generate(migrated.seed ^ 0x9E3779B97F4A7C15UL)
  assert_true(mutated_v3_world.world_hash() != migrated.world_hash)
}

///|
test "SC3-A-021 unavailable authoritative OPFS backend never switches to IDB and resumes when OPFS returns" {
  let opfs = OpfsRegionStore::new("world-opfs-pinned")
  let idb = IdbChunkStore::new()
  let store = ChunkStore::create_with_backends(
    "world-opfs-pinned",
    true,
    true,
    Some(opfs),
    Some(idb),
  )
  assert_eq(store.persistence(), Opfs)
  let k0 : StoreChunkKey = { cx: 2, cz: -4 }
  assert_eq(store.write(k0, 1L, make_payload(10, 1)), Durable)
  assert_eq(idb.write_count(), 0)

  // Reopen while OPFS is unavailable and IDB IS available: must fail and write nothing to IDB
  match
    ChunkStore::open_with_backends(
      "world-opfs-pinned",
      Opfs,
      false,
      true,
      Some(opfs),
      Some(idb),
    ) {
    Err(msg) => assert_true(msg.contains("unavailable"))
    Ok(_) => abort("must not open OPFS-authoritative world by falling back to IDB")
  }
  assert_eq(idb.write_count(), 0)
  assert_eq(idb.committed_count("world-opfs-pinned"), 0)

  // Later OPFS returns: world reopens cleanly and resumes saving in OPFS region files
  let resumed = match
    ChunkStore::open_with_backends(
      "world-opfs-pinned",
      Opfs,
      true,
      true,
      Some(opfs),
      Some(idb),
    ) {
    Ok(s) => s
    Err(e) => abort("expected OPFS resume to succeed: " + e)
  }
  assert_eq(resumed.persistence(), Opfs)
  assert_eq(resumed.durable_revision(k0), 1L)
  let k1 : StoreChunkKey = { cx: 3, cz: -4 }
  assert_eq(resumed.write(k1, 1L, make_payload(11, 1)), Durable)
  assert_eq(idb.write_count(), 0)
  assert_eq(resumed.stored_chunk_count(), 2)
}

///|
test "SC3-A-022 stale chunk write rejected while newer durable revision survives disconnect during retry" {
  let opfs = OpfsRegionStore::new("world-stale")
  let store = ChunkStore::create_with_backends(
    "world-stale",
    true,
    true,
    Some(opfs),
    None,
  )
  let key : StoreChunkKey = { cx: -8, cz: 12 }
  let rev1_bytes = make_payload(1, 10)
  let rev2_bytes = make_payload(2, 20)
  let rev3_bytes = make_payload(3, 30)

  // Delayed rev 1 ticket created before rev 2 commits
  let delayed_rev1 = store.begin_write(key, 1L, rev1_bytes)
  assert_eq(store.write(key, 2L, rev2_bytes), Durable)
  // Releasing delayed rev 1 must be rejected as stale
  assert_eq(store.commit_staged(delayed_rev1), RejectedStale)
  assert_eq(store.durable_revision(key), 2L)

  // Direct stale write is also rejected
  assert_eq(store.write(key, 1L, rev1_bytes), RejectedStale)

  // Disconnect during rev 3 write: edit survives in retry_queue across disconnect
  store.set_disconnected(true)
  match store.write(key, 3L, rev3_bytes) {
    Failed(_) => ()
    _ => abort("expected Failed during disconnect")
  }
  assert_true(store.has_pending_retry(key))
  // Retry while still disconnected keeps rev 3 in queue
  let failed_retry = store.retry_pending()
  assert_eq(failed_retry.length(), 1)
  assert_true(store.has_pending_retry(key))
  // Durable store still holds rev 2 cleanly
  assert_eq(store.durable_revision(key), 2L)

  // Reconnect: retry commits rev 3 durably and reload sees rev 3
  store.set_disconnected(false)
  let ok_retry = store.retry_pending()
  assert_eq(ok_retry, [(key, Durable)])
  assert_eq(store.retry_queue_len(), 0)

  let reloaded = match
    ChunkStore::open_with_backends("world-stale", Opfs, true, true, Some(opfs), None) {
    Ok(s) => s
    Err(e) => abort(e)
  }
  match reloaded.read(key) {
    Some(rec) => {
      assert_eq(rec.rev, 3L)
      assert_eq(rec.bytes, rev3_bytes)
    }
    None => abort("expected rev 3 on reload")
  }
}

///|
test "SC3-A-024 serialized chunk publication: pre-step pause stale rejection, in-step wait and abort paths, and unserialized mutant" {
  // Case A: pause rev 1 after preliminary check and BEFORE serialized validate-and-publish step.
  // Commit rev 2, then release rev 1 -> rev 1 MUST be rejected as stale and reload returns rev 2.
  let opfs_a = OpfsRegionStore::new("world-ser-a")
  let store_a = ChunkStore::create_with_backends(
    "world-ser-a",
    true,
    true,
    Some(opfs_a),
    None,
  )
  let key : StoreChunkKey = { cx: 5, cz: -5 }
  let bytes_v1 = make_payload(1, 100)
  let bytes_v2 = make_payload(2, 200)

  let t1_a = store_a.begin_write(key, 1L, bytes_v1)
  assert_true(t1_a.prelim_ok)
  assert_true(!store_a.is_locked(key))
  // Rev 2 commits while rev 1 is paused before the serialized step
  assert_eq(store_a.write(key, 2L, bytes_v2), Durable)
  // Release rev 1 into the serialized step -> re-validated and rejected as stale!
  assert_eq(store_a.commit_staged(t1_a), RejectedStale)
  assert_eq(store_a.publish_log(key), [2L])

  let reload_a = match
    ChunkStore::open_with_backends("world-ser-a", Opfs, true, true, Some(opfs_a), None) {
    Ok(s) => s
    Err(e) => abort(e)
  }
  match reload_a.read(key) {
    Some(rec) => {
      assert_eq(rec.rev, 2L)
      assert_eq(rec.bytes, bytes_v2)
    }
    None => abort("expected rev 2 after Case A reload")
  }

  // Case B1 (wait path): pause rev 1 INSIDE serialized step; overlapping rev 2 waits.
  // When rev 1 finishes, rev 1 publishes BEFORE rev 2, then rev 2 publishes;
  // NO older write publishes after rev 2, and reload returns rev 2.
  let opfs_b1 = OpfsRegionStore::new("world-ser-b1")
  let store_b1 = ChunkStore::create_with_backends(
    "world-ser-b1",
    true,
    true,
    Some(opfs_b1),
    None,
  )
  let t1_b1 = store_b1.begin_write(key, 1L, bytes_v1)
  assert_eq(store_b1.enter_serialized_step(t1_b1), Ok(true))
  assert_true(store_b1.is_locked(key))

  // Overlapping rev 2 arrives while rev 1 holds the lock -> must wait!
  let rev2_ticket_id = match store_b1.write_overlapping(key, 2L, bytes_v2) {
    Waiting(t2) => t2.id
    Completed(_) => abort("overlapping rev 2 must wait while rev 1 holds lock")
  }
  assert_eq(store_b1.waiter_count(key), 1)
  // Release rev 1 -> publishes rev 1, releases lock, immediately executes waiting rev 2
  let (r1_res, drained_b1) = store_b1.finish_serialized_step(t1_b1)
  assert_eq(r1_res, Durable)
  assert_eq(drained_b1, [(rev2_ticket_id, Durable)])
  assert_true(!store_b1.is_locked(key))
  // Strict monotonic publish order: [1, 2], never [2, 1]
  assert_eq(store_b1.publish_log(key), [1L, 2L])

  let reload_b1 = match
    ChunkStore::open_with_backends("world-ser-b1", Opfs, true, true, Some(opfs_b1), None) {
    Ok(s) => s
    Err(e) => abort(e)
  }
  match reload_b1.read(key) {
    Some(rec) => {
      assert_eq(rec.rev, 2L)
      assert_eq(rec.bytes, bytes_v2)
    }
    None => abort("expected rev 2 after Case B1 reload")
  }

  // Case B2 (abort path): pause rev 1 INSIDE serialized step; overlapping rev 2 arrives;
  // rev 1 aborts -> rev 2 immediately commits; any late finish of rev 1 is rejected.
  let opfs_b2 = OpfsRegionStore::new("world-ser-b2")
  let store_b2 = ChunkStore::create_with_backends(
    "world-ser-b2",
    true,
    true,
    Some(opfs_b2),
    None,
  )
  let t1_b2 = store_b2.begin_write(key, 1L, bytes_v1)
  assert_eq(store_b2.enter_serialized_step(t1_b2), Ok(true))
  let t2_b2_id = match store_b2.write_overlapping(key, 2L, bytes_v2) {
    Waiting(t2) => t2.id
    Completed(_) => abort("overlapping rev 2 must wait until rev 1 finishes or aborts")
  }
  let drained_b2 = store_b2.abort_serialized_step(t1_b2)
  assert_eq(drained_b2, [(t2_b2_id, Durable)])
  // Late attempt to commit aborted rev 1 is rejected as stale
  assert_eq(store_b2.commit_staged(t1_b2), RejectedStale)
  assert_eq(store_b2.publish_log(key), [2L])

  let reload_b2 = match
    ChunkStore::open_with_backends("world-ser-b2", Opfs, true, true, Some(opfs_b2), None) {
    Ok(s) => s
    Err(e) => abort(e)
  }
  match reload_b2.read(key) {
    Some(rec) => {
      assert_eq(rec.rev, 2L)
      assert_eq(rec.bytes, bytes_v2)
    }
    None => abort("expected rev 2 after Case B2 reload")
  }

  // Negative control: unserialized backend writes in arrival order allow stale rev 1 to clobber rev 2
  let unserialized = OpfsRegionStore::new("world-unserialized")
  assert_eq(unserialized.write_chunk(key, 2L, 1, 1, bytes_v2), Ok(()))
  assert_eq(unserialized.write_chunk(key, 1L, 1, 1, bytes_v1), Ok(()))
  match unserialized.read_chunk(key) {
    Some(e) => assert_eq(e.rev, 1L)
    None => abort("expected unserialized write to demonstrate overwrite defect")
  }

  // Regression (M2): write() hitting pause_after_validation must track its ticket
  // so resume_after_validation releases the lock, and commit_staged while locked
  // must enqueue a retry so edits are never silently dropped.
  let opfs_p = OpfsRegionStore::new("world-paused-retry")
  let store_p = ChunkStore::create_with_backends(
    "world-paused-retry",
    true,
    true,
    Some(opfs_p),
    None,
  )
  store_p.pause_after_validation(key)
  match store_p.write(key, 1L, bytes_v1) {
    Failed(_) => ()
    _ => abort("expected paused write to return Failed while paused")
  }
  assert_true(store_p.is_locked(key))
  assert_true(store_p.paused_ticket(key) is Some(_))

  // Staged rev 2 arriving while locked fails immediately AND is queued for retry
  let staged_v2 = store_p.begin_write(key, 2L, bytes_v2)
  match store_p.commit_staged(staged_v2) {
    Failed(_) => ()
    _ => abort("expected commit_staged while locked to fail and enqueue retry")
  }
  assert_true(store_p.has_pending_retry(key))

  // Resume completes paused rev 1 and releases the lock (zero lock leak)
  store_p.resume_after_validation(key)
  assert_true(!store_p.is_locked(key))
  assert_true(store_p.paused_ticket(key) is None)
  assert_eq(store_p.durable_revision(key), 1L)

  // Retry commits queued rev 2 cleanly
  assert_eq(store_p.retry_pending(), [(key, Durable)])
  assert_eq(store_p.retry_queue_len(), 0)
  assert_eq(store_p.durable_revision(key), 2L)
  assert_eq(store_p.publish_log(key), [1L, 2L])

  // Abort path on a write()-paused ticket also releases the lock without publishing
  let opfs_pa = OpfsRegionStore::new("world-paused-abort")
  let store_pa = ChunkStore::create_with_backends(
    "world-paused-abort",
    true,
    true,
    Some(opfs_pa),
    None,
  )
  store_pa.pause_after_validation(key)
  let _ = store_pa.write(key, 1L, bytes_v1)
  assert_true(store_pa.is_locked(key))
  let paused_t = match store_pa.paused_ticket(key) {
    Some(t) => t
    None => abort("expected paused ticket to be tracked")
  }
  let _ = store_pa.abort_serialized_step(paused_t)
  assert_true(!store_pa.is_locked(key))
  assert_true(store_pa.paused_ticket(key) is None)
  assert_eq(store_pa.durable_revision(key), 0L)
  store_pa.resume_after_validation(key)
  assert_eq(store_pa.write(key, 2L, bytes_v2), Durable)
  assert_eq(store_pa.durable_revision(key), 2L)
}

///|
test "SC3-A-025 same-revision identical retry succeeds without mutation and different bytes return RejectedConflict" {
  let opfs = OpfsRegionStore::new("world-same-rev")
  let store = ChunkStore::create_with_backends(
    "world-same-rev",
    true,
    true,
    Some(opfs),
    None,
  )
  let key : StoreChunkKey = { cx: 10, cz: -10 }
  let rev3_a = make_payload(3, 55)
  let rev3_b = make_payload(3, 99)
  assert_true(rev3_a != rev3_b)

  // Commit durable rev 3
  assert_eq(store.write(key, 3L, rev3_a), Durable)
  assert_eq(store.publish_log(key), [3L])

  // Identical retry of rev 3 -> Durable without re-publishing or mutating
  assert_eq(store.write(key, 3L, rev3_a), Durable)
  assert_eq(store.publish_log(key), [3L])

  // Different bytes at durable rev 3 -> RejectedConflict and stored bytes stay rev3_a
  assert_eq(store.write(key, 3L, rev3_b), RejectedConflict)
  match store.read(key) {
    Some(rec) => {
      assert_eq(rec.rev, 3L)
      assert_eq(rec.bytes, rev3_a)
    }
    None => abort("expected rev 3 record intact")
  }
}

///|
test "SC3-C-007 eight-phase lunar cycle across 16 midnights and 16 day wraps plus save/reload before and after midnight" {
  // Start at day 0, New Moon (phase 0), tod = 0.0
  let sky = @survival.SkyState::new(tod=0.0, lunar_phase=0, day_length_s=1200)
  let observed : Array[Int32] = []
  for _ in 0..<16 {
    // Advance from 0.0 to 0.74 (before midnight): phase must NOT change
    let phase_before_mid = sky.lunar_phase
    sky.step(0.74 * 1200.0)
    assert_eq(sky.lunar_phase, phase_before_mid)
    // Cross midnight (0.74 -> 0.76): phase MUST advance by exactly 1
    sky.step(0.02 * 1200.0)
    assert_eq(sky.lunar_phase, (phase_before_mid + 1) % 8)
    observed.push(sky.lunar_phase)
    // Cross day wrap (0.76 -> 0.00): phase MUST NOT advance
    let phase_after_mid = sky.lunar_phase
    sky.step(0.24 * 1200.0)
    assert_eq(sky.lunar_phase, phase_after_mid)
  }
  // Sequence repeats 8-phase cycle exactly twice across 16 midnights
  assert_eq(
    observed,
    [1, 2, 3, 4, 5, 6, 7, 0, 1, 2, 3, 4, 5, 6, 7, 0],
  )

  // Save/reload right BEFORE midnight (tick 17999 -> tod < 0.75) and right AFTER midnight (tick 18001 -> tod > 0.75)
  let before_mid_ticks : Int32 = 17999
  let after_mid_ticks : Int32 = 18001
  assert_eq(
    save_load_lunar_phase_roundtrip(3, before_mid_ticks),
    Ok((3, before_mid_ticks)),
  )
  assert_eq(
    save_load_lunar_phase_roundtrip(4, after_mid_ticks),
    Ok((4, after_mid_ticks)),
  )

  // Advance reloaded pre-midnight clock across midnight: must advance by exactly 1 (3 -> 4), never 2
  let (p_pre, t_pre) = match save_load_lunar_phase_roundtrip(3, before_mid_ticks) {
    Ok(v) => v
    Err(e) => abort(e)
  }
  let sky_pre = @survival.SkyState::new(
    tod=t_pre.to_double() / @survival.DAY_TICKS.to_double(),
    lunar_phase=p_pre,
    day_length_s=1200,
  )
  sky_pre.step_tick()
  sky_pre.step_tick()
  assert_eq(sky_pre.lunar_phase, 4)

  // Live production mc_save() / mc_load() round-trip on both sides of midnight
  let (eng_pre_phase, eng_pre_tod) = match
    save_load_lunar_phase_via_engine(3, 0.745) {
    Ok(v) => v
    Err(e) => abort(e)
  }
  assert_eq(eng_pre_phase, 3)
  assert_true(eng_pre_tod < @survival.MIDNIGHT_TOD)
  let (eng_post_phase, eng_post_tod) = match
    save_load_lunar_phase_via_engine(4, 0.755) {
    Ok(v) => v
    Err(e) => abort(e)
  }
  assert_eq(eng_post_phase, 4)
  assert_true(eng_post_tod > @survival.MIDNIGHT_TOD)
}

///|
test "SC3-C-015 missing day_length defaults to 1200s (20 real minutes) and completes one day within one tick" {
  let raw = "{\"schema\":\"selunecraft-save/2\",\"seed\":\"42\",\"tod\":0.0,\"lunar_phase\":0}"
  let root = must_parse_json(raw)
  let (day_len, diag) = load_day_length(root)
  assert_eq(day_len, DEFAULT_DAY_LENGTH_S)
  assert_eq(day_len, 1200)
  assert_eq(diag, None)

  // Verify 20 real minutes (24,000 ticks at 50 ms) advances exactly one in-game day within 1 tick
  let sky = @survival.SkyState::new(tod=0.0, lunar_phase=0, day_length_s=day_len)
  for _ in 0..<@survival.DAY_TICKS {
    sky.step_tick()
  }
  assert_eq(sky.lunar_phase, 1)
  assert_true(sky.tod < 1.0 / @survival.DAY_TICKS.to_double())

  // Valid stored day_length_s is preserved without diagnostic
  let raw_valid = "{\"schema\":\"selunecraft-save/2\",\"day_length_s\":1800}"
  let root_valid = must_parse_json(raw_valid)
  assert_eq(load_day_length(root_valid), (1800, None))
}

///|
test "SC3-C-016 invalid day_length rejected on live edit (keeps prev) and startup load (defaults to 1200s with error)" {
  // Previous day length = 30 minutes (1800 s)
  let prev : Int32 = 1800

  // Live edits to 0, -5, out-of-range (60, 9999), and "abc" are rejected and keep prev = 1800
  let (v0, err0) = apply_live_day_length_edit(prev, Json::number(0.0))
  assert_eq(v0, 1800)
  assert_true(err0 is Some(_))

  let (vneg, errneg) = apply_live_day_length_edit(prev, Json::number(-5.0))
  assert_eq(vneg, 1800)
  assert_true(errneg is Some(_))

  let (vstr, errstr) = apply_live_day_length_edit(prev, Json::string("abc"))
  assert_eq(vstr, 1800)
  assert_true(errstr is Some(_))

  let (vlow, errlow) = apply_live_day_length_edit(prev, Json::number(60.0))
  assert_eq(vlow, 1800)
  assert_true(errlow is Some(_))

  let (vhigh, errhigh) = apply_live_day_length_edit(prev, Json::number(9999.0))
  assert_eq(vhigh, 1800)
  assert_true(errhigh is Some(_))

  // Valid live edit updates cleanly
  let (vok, errok) = apply_live_day_length_edit(prev, Json::number(2400.0))
  assert_eq(vok, 2400)
  assert_eq(errok, None)

  // Startup load with stored "abc", 0, and -300 falls back to 1200 s AND reports an error string
  let bad_cases = [
    "{\"schema\":\"selunecraft-save/2\",\"day_length_s\":\"abc\"}",
    "{\"schema\":\"selunecraft-save/2\",\"day_length_s\":0}",
    "{\"schema\":\"selunecraft-save/2\",\"day_length_s\":-300}",
    "{\"schema\":\"selunecraft-save/2\",\"day_length_s\":30}",
    "{\"schema\":\"selunecraft-save/2\",\"day_length_s\":10000}",
  ]
  for raw in bad_cases {
    let root = must_parse_json(raw)
    let (loaded, err) = load_day_length(root)
    assert_eq(loaded, DEFAULT_DAY_LENGTH_S)
    assert_true(err is Some(_))
  }
}
