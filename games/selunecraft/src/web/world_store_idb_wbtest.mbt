///|
/// Comprehensive deterministic white-box tests for SelûneCraft's transactional
/// IndexedDB World Storage (`SCJ-001`–`SCJ-009`), running identically across
/// `native`, `js`, and `wasm-gc`.

///|
fn open_mock_store_unwrap(
  port : @idb.MockIndexedDbPort,
  schema? : @idb.IdbSchema,
) -> WorldStoreIdb {
  let out : Ref[Result[WorldStoreIdb, WorldStoreError]?] = { val: None }
  let _ = WorldStoreIdb::open_mock(port, schema?, fn(r) { out.val = Some(r) })
  match out.val {
    Some(Ok(st)) => st
    Some(Err(_)) => abort("expected open_mock ok")
    None => abort("open_mock callback did not fire")
  }
}

///|
fn list_slots_unwrap(store : WorldStoreIdb) -> WorldSlotDirectory {
  let out : Ref[Result[WorldSlotDirectory, WorldStoreError]?] = { val: None }
  let _ = store.list_slots(fn(r) { out.val = Some(r) })
  match out.val {
    Some(Ok(d)) => d
    Some(Err(_)) => abort("list_slots failed")
    None => abort("list_slots callback did not fire")
  }
}

///|
fn save_world_sync(
  store : WorldStoreIdb,
  req : WorldSaveRequest,
) -> Result[WorldSaveOutcome, WorldStoreError] {
  let out : Ref[Result[WorldSaveOutcome, WorldStoreError]?] = { val: None }
  let _ = store.save_world(req, fn(r) { out.val = Some(r) })
  match out.val {
    Some(r) => r
    None => abort("save_world callback did not fire")
  }
}

///|
fn load_world_sync(
  store : WorldStoreIdb,
  world_id : String,
) -> Result[WorldLoadOutcome, WorldStoreError] {
  let out : Ref[Result[WorldLoadOutcome, WorldStoreError]?] = { val: None }
  let _ = store.load_world(world_id, fn(r) { out.val = Some(r) })
  match out.val {
    Some(r) => r
    None => abort("load_world callback did not fire")
  }
}

///|
fn make_valid_extended_chunk(variant : Int32) -> Bytes {
  let vc = @world.CHUNK_VOXEL_COUNT
  let blocks = FixedArray::make(vc, @world.BLOCK_AIR.to_byte())
  let meta = FixedArray::make(vc, b'\x00')
  let fill_blk = (variant % @world.MAX_BLOCK_ID + 1).to_byte()
  for i = 0; i < vc; i = i + 1 {
    if (i & 3) == 0 {
      blocks[i] = fill_blk
      meta[i] = ((i + variant) & 255).to_byte()
    }
  }
  match encode_raw_chunk_binary(blocks, meta) {
    Ok(b) => b
    Err(m) => abort("make_valid_extended_chunk failed: " + m)
  }
}

///|
/// Prepares a rich edited Survival Depth world in live engine state and returns
/// `(world_hash, snapshot)` with deterministic edits across blocks, containers,
/// furnaces, entities, inventory, cursor, crafting grid, outposts, and progression.
fn build_rich_survival_snapshot(
  world_id : String,
  world_name : String,
  seed : Int32,
  marker_block : Int32,
  health : Int32,
) -> (UInt64, WorldSnapshot) {
  ignore(mc_new_world(0, seed, 0, 1))
  let st = get_or_init_state()
  st.world_id = world_id
  st.world_name = world_name
  st.save_rev = 0
  st.sky.tod = 0.375
  st.sky.lunar_phase = 3
  st.vitals.health = health
  st.vitals.hunger = 15
  st.vitals.oxygen = 8
  st.inv.slots[0] = Stack(MoonsteelPickaxe, 1, 240)
  st.inv.slots[3] = Stack(StarrootCutting, 12, 0)
  st.inv.cursor = Stack(Coal, 5, 0)
  st.inv.craft_grid[0] = Stack(Wood, 4, 0)
  let _ = st.world.set_block(18, 22, 18, marker_block)
  let _ = st.world.set_block(48, 23, 48, @world.BLOCK_LANTERN)
  let cpos : @survival.BlockPos = { x: 40, y: 20, z: 41 }
  st.chests.get_or_create(cpos).slots[0] = Stack(RawIron, 9, 0)
  let fpos : @survival.BlockPos = { x: 42, y: 20, z: 41 }
  let furn = st.furnaces.get_or_create(fpos)
  furn.input = Stack(RawIron, 4, 0)
  furn.fuel = Stack(Coal, 2, 0)
  furn.burn_left_ms = 32000
  furn.progress_ms = 2100
  furn.alloy_primed = true
  furn.state = Burning
  for i in 0..<@entities.MAX_MOBS {
    st.entities.mobs[i] = None
  }
  st.entities.mob_count = 0
  let _ = st.entities.spawn_mob(GlowSheep, 59.5, 20.0, 57.5, health=6)
  let _ = st.entities.restore_item(TearsShard, 3, 0, 58.0, 21.0, 58.0, 400)
  st.outposts.push({ name: "Astral Watch", x: 35, y: 21, z: 36 })
  st.discoveries_claimed = 7
  st.shrine_workshop_restored = true
  let h = st.world.world_hash()
  let snap = capture_active_world_snapshot(only_changed_chunks=true)
  (h, snap)
}

///|
fn make_save_req(
  snap : WorldSnapshot,
  expected_rev : Int32?,
  replace_all_chunks? : Bool = true,
) -> WorldSaveRequest {
  {
    meta: snap.meta,
    state_json: snap.state_json,
    changed_chunks: snap.chunks,
    removed_chunks: [],
    replace_all_chunks,
    expected_rev,
    set_active: true,
  }
}

///|
fn active_chunk_sentinel(cidx : Int32) -> (Byte, Byte) {
  (
    (cidx % @world.MAX_BLOCK_ID + 1).to_byte(),
    ((cidx * 19 + 5) & 255).to_byte(),
  )
}

///|
fn region_chunk_sentinel_a(seed_id : Int32) -> (Byte, Byte) {
  (
    ((seed_id + 1) % @world.MAX_BLOCK_ID + 1).to_byte(),
    ((seed_id * 37 + 13) & 255).to_byte(),
  )
}

///|
fn region_chunk_sentinel_b(seed_id : Int32) -> (Byte, Byte) {
  (
    ((seed_id * 3 + 5) % @world.MAX_BLOCK_ID + 1).to_byte(),
    ((seed_id * 53 + 7) & 255).to_byte(),
  )
}

///|
fn make_decoded_region_chunk(
  cx : Int32,
  cz : Int32,
  seed_id : Int32,
) -> @world.Chunk {
  let vc = @world.CHUNK_VOXEL_COUNT
  let blocks = FixedArray::make(vc, @world.BLOCK_AIR.to_byte())
  let meta = FixedArray::make(vc, b'\x00')
  let light = FixedArray::make(vc, b'\x00')
  let fill_blk = (seed_id % @world.MAX_BLOCK_ID + 1).to_byte()
  for i = 0; i < vc; i = i + 4 {
    blocks[i] = fill_blk
    meta[i] = ((i + seed_id) & 255).to_byte()
  }
  let (ba, ma) = region_chunk_sentinel_a(seed_id)
  let lidx_a = @world.chunk_local_index(3, 12, 5)
  blocks[lidx_a] = ba
  meta[lidx_a] = ma
  let (bb, mb) = region_chunk_sentinel_b(seed_id)
  let lidx_b = @world.chunk_local_index(11, 27, 9)
  blocks[lidx_b] = bb
  meta[lidx_b] = mb
  { cx, cz, blocks, meta, light, dirty: true }
}

///|
fn assert_over_8mib_chunks_restored(st : EngineState) -> Unit {
  if st.saved_region_chunks.length() != 350 {
    abort(
      "expected 350 decoded region chunks, got " +
      st.saved_region_chunks.length().to_string(),
    )
  }
  // Verify ALL 49 active-grid chunks are game-readable with exact sentinel block + meta
  for cz = 0; cz < @world.WORLD_CHUNKS_Z; cz = cz + 1 {
    for cx = 0; cx < @world.WORLD_CHUNKS_X; cx = cx + 1 {
      let cidx = @world.World::chunk_index(cx, cz)
      match world_chunk_at(cx, cz) {
        Some(ch) =>
          if ch.cx != cx || ch.cz != cz {
            abort("active chunk coordinate mismatch")
          }
        None => abort("missing active chunk")
      }
      if world_get_restored_block(cx, cz, 2, 35, 2) !=
        Some(active_chunk_sentinel(cidx)) {
        abort("active chunk sentinel mismatch at cidx=" + cidx.to_string())
      }
    }
  }
  // Verify ALL 350 decoded region chunks are game-readable `@world.Chunk` instances with exact sentinels
  for i = 0; i < 350; i = i + 1 {
    let cx = 7 + i % 25
    let cz = i / 25
    match world_chunk_at(cx, cz) {
      Some(ch) =>
        if ch.cx != cx || ch.cz != cz {
          abort("decoded region chunk coordinate mismatch")
        }
      None => abort("missing decoded region chunk at i=" + i.to_string())
    }
    if world_get_restored_block(cx, cz, 3, 12, 5) !=
      Some(region_chunk_sentinel_a(i)) {
      abort("region chunk sentinel A mismatch at i=" + i.to_string())
    }
    if world_get_restored_block(cx, cz, 11, 27, 9) !=
      Some(region_chunk_sentinel_b(i)) {
      abort("region chunk sentinel B mismatch at i=" + i.to_string())
    }
  }
}

///|
fn build_over_8mib_snapshot(
  world_id : String,
  world_name : String,
  seed : Int32,
) -> (UInt64, WorldSnapshot, Int32) {
  let (_base_h, _base_snap) = build_rich_survival_snapshot(
    world_id,
    world_name,
    seed,
    @world.BLOCK_MARBLE,
    18,
  )
  let st = get_or_init_state()
  // Stamp distinct sentinel voxel block + metadata into ALL 49 active-grid chunks
  let active_lidx = @world.chunk_local_index(2, 35, 2)
  for cz = 0; cz < @world.WORLD_CHUNKS_Z; cz = cz + 1 {
    for cx = 0; cx < @world.WORLD_CHUNKS_X; cx = cx + 1 {
      let cidx = @world.World::chunk_index(cx, cz)
      let (sb, sm) = active_chunk_sentinel(cidx)
      st.world.chunks[cidx].blocks[active_lidx] = sb
      st.world.chunks[cidx].meta[active_lidx] = sm
      st.world.chunks[cidx].dirty = true
    }
  }
  // Populate 350 valid in-range decoded `@world.Chunk` region chunks strictly inside
  // `[-64..=63, -64..=63]` (`cx in 7..=31, cz in 0..=13`) with distinct sentinel voxels
  // and metadata so all 399 chunks (9.8 MiB) round-trip as game-readable `@world.Chunk`s!
  let extra_count = 350
  for i = 0; i < extra_count; i = i + 1 {
    let cx = 7 + i % 25
    let cz = i / 25
    st.saved_region_chunks[(cx, cz)] = make_decoded_region_chunk(cx, cz, i)
  }
  let h = engine_world_hash(st)
  if h == st.world.world_hash() {
    abort("expected engine_world_hash to incorporate saved_region_chunks")
  }
  let snap = capture_active_world_snapshot(only_changed_chunks=true)
  let mut total_bytes = 0
  for ch in snap.chunks {
    total_bytes = total_bytes + ch.bytes.length()
  }
  if total_bytes < 8388608 {
    abort("expected >= 8 MiB chunks")
  }
  (h, snap, total_bytes)
}

// ============================================================================
// SCJ-001: Versioned Schema, Chunk Keying & v1 -> v2 Upgrade Migration
// ============================================================================

///|
test "SCJ-001: versioned IDB schema, chunk key parsing & v1 -> v2 upgrade preserving records" {
  let s1 = selunecraft_idb_schema_v1()
  let s2 = selunecraft_idb_schema()
  assert_true(@idb.validate_schema(s1) is Ok(_))
  assert_true(@idb.validate_schema(s2) is Ok(_))
  assert_eq(s2.version, 2)
  assert_eq(s2.stores.length(), 4)

  // Chunk key round-trip & prefix collision isolation
  assert_eq(world_chunk_key("w-42-1", 3, 5), "w-42-1:3:5")
  assert_eq(parse_world_chunk_key("w-42-1:3:5", "w-42-1"), Some((3, 5)))
  assert_eq(parse_world_chunk_key("w-42-1:-12:34", "w-42-1"), Some((-12, 34)))
  assert_eq(parse_world_chunk_key("w-42-1:0:0:0", "w-42-1"), None)
  assert_eq(parse_world_chunk_key("w-42-10:3:5", "w-42-1"), None)

  // Open v1 schema and persist two worlds with binary chunks
  let port = @idb.MockIndexedDbPort::new(client_id="tab-upgrade")
  let store_v1 = open_mock_store_unwrap(port, schema=s1)
  assert_eq(store_v1.schema_version(), 1)
  let (h1, snap1) = build_rich_survival_snapshot(
    "w-v1-a",
    "V1 Citadel",
    20261128,
    @world.BLOCK_MARBLE,
    17,
  )
  let (h2, snap2) = build_rich_survival_snapshot(
    "w-v1-b",
    "V1 Outpost",
    1337,
    @world.BLOCK_LANTERN,
    15,
  )
  assert_true(save_world_sync(store_v1, make_save_req(snap1, Some(0))) is Ok(_))
  assert_true(save_world_sync(store_v1, make_save_req(snap2, Some(0))) is Ok(_))
  store_v1.close()

  // Reopen at v2 -> verify non-destructive schema upgrade preserved all records + added indexes!
  let reloaded = port.simulate_reload(client_id="tab-v2")
  let store_v2 = open_mock_store_unwrap(reloaded)
  assert_eq(store_v2.schema_version(), 2)
  assert_eq(store_v2.upgraded_from(), Some(1))

  let dir = list_slots_unwrap(store_v2)
  assert_eq(dir.slots.length(), 2)
  match load_world_sync(store_v2, "w-v1-a") {
    Ok(loaded) => {
      assert_eq(loaded.snapshot.meta.name, "V1 Citadel")
      assert_eq(loaded.snapshot.meta.world_hash, h1.to_string())
      assert_eq(loaded.snapshot.chunks.length(), snap1.chunks.length())
      assert_eq(apply_world_snapshot_to_engine(loaded.snapshot), Ok(h1))
    }
    Err(_) => abort("v1->v2 load w-v1-a failed")
  }
  match load_world_sync(store_v2, "w-v1-b") {
    Ok(loaded) => {
      assert_eq(loaded.snapshot.meta.name, "V1 Outpost")
      assert_eq(loaded.snapshot.meta.world_hash, h2.to_string())
      assert_eq(apply_world_snapshot_to_engine(loaded.snapshot), Ok(h2))
    }
    Err(_) => abort("v1->v2 load w-v1-b failed")
  }

  // Verify v2 secondary index `by_seed` works on upgraded v1 records
  let idx_page : Ref[Result[@idb.RangePage, @idb.IdbError]?] = { val: None }
  let _ = @idb.IndexedDbPort::read_range(
    reloaded,
    {
      store: IDB_STORE_WORLD_META,
      index: Some("by_seed"),
      range: @idb.Only(@idb.StringKey("1337")),
      direction: @idb.Next,
      limit: 10,
      continuation: None,
    },
    fn(r) { idx_page.val = Some(r) },
  )
  match idx_page.val {
    Some(Ok(page)) => {
      assert_eq(page.records.length(), 1)
      assert_eq(page.records[0].primary_key, @idb.StringKey("w-v1-b"))
    }
    _ => abort("expected v2 by_seed secondary index to return upgraded v1 record")
  }

  // Version downgrade (v2 -> v1) must be cleanly rejected
  store_v2.close()
  let downgrade_res : Ref[Result[WorldStoreIdb, WorldStoreError]?] = { val: None }
  let _ = WorldStoreIdb::open_mock(reloaded, schema=s1, fn(r) {
    downgrade_res.val = Some(r)
  })
  assert_true(downgrade_res.val is Some(Err(StoreUnavailable(_))))
}

// ============================================================================
// SCJ-002: Atomic Single-Transaction Commit >= 8 MiB + Abort & Quota Rollback
// ============================================================================

///|
test "SCJ-002: >= 8 MiB single-tx world commit, delta save, abort & quota rollback" {
  let port = @idb.MockIndexedDbPort::new(client_id="tab-large")
  let store = open_mock_store_unwrap(port)
  let (expected_hash, big_snap, expected_bytes) = build_over_8mib_snapshot(
    "w-big-8mib",
    "Grand Moon Spire",
    20261128,
  )
  assert_true(expected_bytes >= 8388608)

  // Rev 1: atomic commit of >= 8 MiB binary chunks + world_meta + slot_index
  match save_world_sync(store, make_save_req(big_snap, Some(0))) {
    Ok(out) => {
      assert_eq(out.world_id, "w-big-8mib")
      assert_eq(out.committed_rev, 1)
      assert_eq(out.chunks_written, big_snap.chunks.length())
      assert_true(out.bytes_written >= 8388608)
    }
    Err(_) => fail("8 MiB save_world failed")
  }

  // Simulate full reload and verify exact 8+ MiB round-trip + world hash + Survival Depth state
  let reloaded_port = port.simulate_reload(client_id="tab-large-reloaded")
  let store2 = open_mock_store_unwrap(reloaded_port)
  let loaded_rev1 = match load_world_sync(store2, "w-big-8mib") {
    Ok(l) => l
    Err(_) => abort("8 MiB reload failed")
  }
  assert_eq(loaded_rev1.snapshot.meta.rev, 1)
  assert_eq(loaded_rev1.snapshot.meta.world_hash, expected_hash.to_string())
  assert_eq(loaded_rev1.snapshot.chunks.length(), big_snap.chunks.length())
  assert_eq(
    loaded_rev1.snapshot.meta.chunks_sha256,
    big_snap.meta.chunks_sha256,
  )
  // Restore into engine (overwriting a different active world) and check full Survival state
  ignore(mc_new_world(0, 999, 1, 0))
  assert_eq(
    apply_world_snapshot_to_engine(loaded_rev1.snapshot),
    Ok(expected_hash),
  )
  let st = get_or_init_state()
  assert_eq(engine_world_hash(st), expected_hash)
  assert_true(expected_hash != st.world.world_hash())
  assert_over_8mib_chunks_restored(st)
  assert_eq(st.vitals.health, 18)
  assert_eq(st.inv.slots[0], Stack(MoonsteelPickaxe, 1, 240))
  assert_eq(st.inv.cursor, Stack(Coal, 5, 0))
  assert_eq(st.discoveries_claimed, 7)
  assert_eq(st.shrine_workshop_restored, true)

  // Single-voxel alteration in ANY restored region chunk MUST change read-back block & engine_world_hash!
  let tampered_chunks = loaded_rev1.snapshot.chunks.copy()
  let last_ch = tampered_chunks[tampered_chunks.length() - 1]
  let mut_bytes = FixedArray::make(last_ch.bytes.length(), b'\x00')
  for i = 0; i < last_ch.bytes.length(); i = i + 1 {
    mut_bytes[i] = last_ch.bytes[i]
  }
  let sentinel_lidx = @world.chunk_local_index(3, 12, 5)
  let flip_idx = WORLD_CHUNK_HEADER_BYTES + sentinel_lidx
  let orig_blk = mut_bytes[flip_idx].to_int() & 0xFF
  let alt_blk = if orig_blk == 1 { (2).to_byte() } else { (1).to_byte() }
  mut_bytes[flip_idx] = alt_blk
  tampered_chunks[tampered_chunks.length() - 1] = {
    cx: last_ch.cx,
    cz: last_ch.cz,
    bytes: Bytes::from_array(mut_bytes),
  }
  assert_true(
    apply_world_snapshot_to_engine({
      ..loaded_rev1.snapshot,
      chunks: tampered_chunks,
    })
    is Err(_),
  )
  // Decoding tampered chunk directly (bypassing hash check) proves the single voxel flip alters
  // BOTH the game-readable block at (3, 12, 5) AND engine_world_hash!
  match
    apply_world_snapshot_to_engine({
      ..loaded_rev1.snapshot,
      meta: { ..loaded_rev1.snapshot.meta, world_hash: "" },
      chunks: tampered_chunks,
    }) {
    Ok(tampered_hash) => {
      assert_true(tampered_hash != expected_hash)
      let (_, expected_meta) = region_chunk_sentinel_a(349)
      assert_eq(
        world_get_restored_block(last_ch.cx, last_ch.cz, 3, 12, 5),
        Some((alt_blk, expected_meta)),
      )
    }
    Err(_) => fail("expected tampered chunk with empty hash to decode")
  }
  // Restore clean rev 1 state before delta test
  assert_eq(
    apply_world_snapshot_to_engine(loaded_rev1.snapshot),
    Ok(expected_hash),
  )
  let st_clean = get_or_init_state()

  // Out-of-bounds chunk coordinates MUST be rejected on save!
  let oob_save_req : WorldSaveRequest = {
    meta: loaded_rev1.snapshot.meta,
    state_json: loaded_rev1.snapshot.state_json,
    changed_chunks: [{ cx: 100, cz: 0, bytes: make_valid_extended_chunk(3) }],
    removed_chunks: [],
    replace_all_chunks: false,
    expected_rev: Some(1),
    set_active: true,
  }
  assert_true(save_world_sync(store2, oob_save_req) is Err(ValidationError(_)))

  // Rev 2: incremental delta save modifying 1 decoded region chunk (10, 0) and removing (11, 0)
  let updated_region_ch = make_decoded_region_chunk(10, 0, 777)
  let updated_bytes = encode_chunk_binary(updated_region_ch)
  let updated_chunk : WorldChunkRecord = {
    cx: 10,
    cz: 0,
    bytes: updated_bytes,
  }
  st_clean.saved_region_chunks[(10, 0)] = updated_region_ch
  st_clean.saved_region_chunks.remove((11, 0))
  let expected_hash_rev2 = engine_world_hash(st_clean)
  assert_true(expected_hash_rev2 != expected_hash)
  let delta_req : WorldSaveRequest = {
    meta: {
      ..loaded_rev1.snapshot.meta,
      name: "Grand Moon Spire II",
      world_hash: expected_hash_rev2.to_string(),
    },
    state_json: loaded_rev1.snapshot.state_json,
    changed_chunks: [updated_chunk],
    removed_chunks: [(11, 0)],
    replace_all_chunks: false,
    expected_rev: Some(1),
    set_active: true,
  }
  match save_world_sync(store2, delta_req) {
    Ok(out2) => {
      assert_eq(out2.committed_rev, 2)
      assert_eq(out2.chunks_written, 1)
      assert_eq(out2.chunks_removed, 1)
    }
    Err(_) => abort("delta save rev 2 failed")
  }
  let loaded_rev2 = match load_world_sync(store2, "w-big-8mib") {
    Ok(l) => l
    Err(_) => abort("load rev 2 failed")
  }
  assert_eq(loaded_rev2.snapshot.meta.rev, 2)
  assert_eq(loaded_rev2.snapshot.meta.name, "Grand Moon Spire II")
  assert_eq(loaded_rev2.snapshot.chunks.length(), big_snap.chunks.length() - 1)
  ignore(mc_new_world(0, 777, 1, 0))
  assert_eq(
    apply_world_snapshot_to_engine(loaded_rev2.snapshot),
    Ok(expected_hash_rev2),
  )
  assert_eq(get_or_init_state().saved_region_chunks.length(), 349)
  assert_eq(
    world_get_restored_block(10, 0, 3, 12, 5),
    Some(region_chunk_sentinel_a(777)),
  )
  assert_eq(
    world_get_restored_block(10, 0, 11, 27, 9),
    Some(region_chunk_sentinel_b(777)),
  )
  assert_true(world_chunk_at(11, 0) is None)

  // Injected transaction abort on rev 3 -> rev 2 remains intact and readable!
  reloaded_port.inject_fault(
    @idb.CommitAbortAfterWrite("simulated_power_loss_abort"),
  )
  let rev3_req : WorldSaveRequest = {
    meta: { ..loaded_rev2.snapshot.meta, name: "ABORTED NAME" },
    state_json: loaded_rev2.snapshot.state_json,
    changed_chunks: [{ cx: 10, cz: 0, bytes: make_valid_extended_chunk(30) }],
    removed_chunks: [],
    replace_all_chunks: false,
    expected_rev: Some(2),
    set_active: true,
  }
  assert_true(save_world_sync(store2, rev3_req) is Err(TxAborted(_)))
  let after_abort = match load_world_sync(store2, "w-big-8mib") {
    Ok(l) => l
    Err(_) => abort("load after abort failed")
  }
  assert_eq(after_abort.snapshot.meta.rev, 2)
  assert_eq(after_abort.snapshot.meta.name, "Grand Moon Spire II")
  assert_eq(after_abort.snapshot.meta.world_hash, expected_hash_rev2.to_string())

  // Injected commit-time quota failure on rev 3 -> QuotaExceeded with offer_export=true, rev 2 intact!
  reloaded_port.inject_fault(@idb.QuotaExceededAtCommit("origin_quota_full"))
  match save_world_sync(store2, rev3_req) {
    Err(QuotaExceeded(world_id~, offer_export~, ..)) => {
      assert_eq(world_id, "w-big-8mib")
      assert_eq(offer_export, true)
    }
    _ => abort("expected QuotaExceeded")
  }
  let after_quota = match load_world_sync(store2, "w-big-8mib") {
    Ok(l) => l
    Err(_) => abort("load after quota failure failed")
  }
  assert_eq(after_quota.snapshot.meta.rev, 2)
  assert_eq(after_quota.snapshot.meta.name, "Grand Moon Spire II")

  // Real byte quota ceiling enforcement -> QuotaExceeded, rev 2 intact!
  reloaded_port.set_quota_limit_bytes(8500000L)
  let huge_delta : WorldSaveRequest = {
    meta: loaded_rev2.snapshot.meta,
    state_json: loaded_rev2.snapshot.state_json,
    changed_chunks: [
      { cx: 40, cz: 0, bytes: make_valid_extended_chunk(5) },
      { cx: 41, cz: 0, bytes: make_valid_extended_chunk(6) },
      { cx: 42, cz: 0, bytes: make_valid_extended_chunk(7) },
      { cx: 43, cz: 0, bytes: make_valid_extended_chunk(8) },
      { cx: 44, cz: 0, bytes: make_valid_extended_chunk(9) },
    ],
    removed_chunks: [],
    replace_all_chunks: false,
    expected_rev: Some(2),
    set_active: true,
  }
  assert_true(
    save_world_sync(store2, huge_delta)
    is Err(QuotaExceeded(world_id="w-big-8mib", offer_export=true, ..)),
  )
  assert_eq(
    load_world_sync(store2, "w-big-8mib").unwrap().snapshot.meta.rev,
    2,
  )
}

// ============================================================================
// SCJ-003: Non-Destructive Legacy localStorage Migration + Abort & Retry
// ============================================================================

///|
test "SCJ-003: non-destructive legacy migration covers v2, v3, commit records, A/B fallback, corrupt slots & abort-retry" {
  let ls = @browser.MockStorage::new(quota_bytes=4000000)
  let ls_port = @browser.StoragePort::Mock(ls)

  // Build valid legacy `selunecraft-save/2` payloads for 5 distinct slots
  ignore(mc_new_world(0, 1001, 0, 0))
  let s1 = get_or_init_state()
  s1.world_id = "slot-ok"
  s1.world_name = "Old Index World"
  s1.save_rev = 2
  let _ = s1.world.set_block(20, 22, 20, @world.BLOCK_STONE)
  let payload_ok_old = mc_save()

  s1.world_name = "Commit Winner World"
  s1.save_rev = 4
  let _ = s1.world.set_block(20, 22, 20, @world.BLOCK_MARBLE)
  let payload_ok_commit = mc_save()

  ignore(mc_new_world(0, 2002, 0, 0))
  let s2 = get_or_init_state()
  s2.world_id = "slot-ab-fallback"
  s2.world_name = "AB Fallback Keep"
  s2.save_rev = 3
  let _ = s2.world.set_block(22, 22, 22, @world.BLOCK_LANTERN)
  let hash_ab = s2.world.world_hash()
  let payload_ab = mc_save()

  ignore(mc_new_world(0, 3003, 0, 0))
  let s3 = get_or_init_state()
  s3.world_id = "slot-commit-only"
  s3.world_name = "Commit Only Valley"
  s3.save_rev = 5
  let _ = s3.world.set_block(24, 22, 24, @world.BLOCK_GLASS)
  let hash_commit_only = s3.world.world_hash()
  let payload_commit_only = mc_save()

  ignore(mc_new_world(0, 4004, 0, 0))
  let s4 = get_or_init_state()
  s4.world_id = "orphan-ab"
  s4.world_name = "Orphan AB Sanctuary"
  s4.save_rev = 2
  let _ = s4.world.set_block(26, 22, 26, @world.BLOCK_WOOD)
  let hash_orphan_ab = s4.world.world_hash()
  let payload_orphan_ab = mc_save()

  ignore(mc_new_world(0, 5005, 0, 0))
  let s5 = get_or_init_state()
  s5.world_id = "legacy-5005"
  s5.world_name = "Classic V2 World"
  s5.save_rev = 1
  let _ = s5.world.set_block(28, 22, 28, @world.BLOCK_MARBLE)
  let hash_v2 = s5.world.world_hash()
  let payload_v2 = mc_save()

  // Populate legacy localStorage with ALL legacy formats simultaneously
  let ok_old_key = slot_write_buf_key("slot-ok", 2, "n1")
  let ok_commit_buf = slot_write_buf_key("slot-ok", 4, "n2")
  let ok_commit_key = slot_commit_key("slot-ok", 4, "n2")
  let co_buf = slot_write_buf_key("slot-commit-only", 5, "n3")
  let co_commit_key = slot_commit_key("slot-commit-only", 5, "n3")
  let ab_bad_primary = slot_write_buf_key("slot-ab-fallback", 3, "corrupt")
  let ab_fallback_key = slot_buf_key("slot-ab-fallback", 1)
  let bad_slot_key = slot_write_buf_key("slot-corrupt", 1, "bad")

  let _ = ls.set_item(ok_old_key, payload_ok_old)
  let _ = ls.set_item(ok_commit_buf, payload_ok_commit)
  let _ = ls.set_item(
    ok_commit_key,
    "{\"id\":\"slot-ok\",\"name\":\"Commit Winner World\",\"seed\":\"1001\",\"mode\":\"survival\",\"difficulty\":\"moonmeadow\",\"activeBuf\":0,\"activeKey\":\"" +
    ok_commit_buf +
    "\",\"rev\":4,\"updatedMs\":1000,\"voxelEdits\":1,\"invItems\":0}",
  )
  let _ = ls.set_item(co_buf, payload_commit_only)
  let _ = ls.set_item(
    co_commit_key,
    "{\"id\":\"slot-commit-only\",\"name\":\"Commit Only Valley\",\"seed\":\"3003\",\"mode\":\"survival\",\"difficulty\":\"moonmeadow\",\"activeBuf\":1,\"activeKey\":\"" +
    co_buf +
    "\",\"rev\":5,\"updatedMs\":1100,\"voxelEdits\":1,\"invItems\":0}",
  )
  // Primary key of slot-ab-fallback is corrupt JSON -> MUST fall back to `:b` A/B key!
  let _ = ls.set_item(ab_bad_primary, "{corrupt json")
  let _ = ls.set_item(ab_fallback_key, payload_ab)
  // Corrupt slot with illegal inventory stack -> MUST be reported in unreadable_slots & kept in LS!
  let _ = ls.set_item(
    bad_slot_key,
    "{\"schema\":\"selunecraft-save/2\",\"seed\":\"99\",\"inventory\":[[0,\"cobblestone\",2147483647,0]]}",
  )
  // Standalone orphaned A/B slot
  let _ = ls.set_item(slot_buf_key("orphan-ab", 0), payload_orphan_ab)
  // Legacy selunecraft-save-v2 key (WORLD_MIGRATED_KEY intentionally unset)
  let _ = ls.set_item(LEGACY_SAVE_KEY, payload_v2)

  // v3 index with activeId = "slot-ab-fallback"
  let v3_idx : WorldIndex = {
    version: 1,
    active_id: "slot-ab-fallback",
    next_seq: 6,
    slots: [
      {
        id: "slot-ok",
        name: "Old Index World",
        seed: "1001",
        mode: "survival",
        difficulty: "moonmeadow",
        active_buf: 0,
        active_key: ok_old_key,
        rev: 2,
        updated_ms: 900.0,
        voxel_edits: 1,
        inv_items: 0,
      },
      {
        id: "slot-ab-fallback",
        name: "AB Fallback Keep",
        seed: "2002",
        mode: "survival",
        difficulty: "moonmeadow",
        active_buf: 0,
        active_key: ab_bad_primary,
        rev: 3,
        updated_ms: 950.0,
        voxel_edits: 1,
        inv_items: 0,
      },
      {
        id: "slot-corrupt",
        name: "Corrupt Slot",
        seed: "99",
        mode: "survival",
        difficulty: "moonmeadow",
        active_buf: 0,
        active_key: bad_slot_key,
        rev: 1,
        updated_ms: 960.0,
        voxel_edits: 0,
        inv_items: 0,
      },
    ],
  }
  let _ = ls.set_item(WORLD_INDEX_KEY, serialize_world_index_json(v3_idx))

  // Snapshot ALL localStorage keys & reset write counter so we prove ZERO writes/deletes!
  let ls_snapshot_before : Array[(String, String)] = []
  for k in @idb.sort_strings_lexical(ls.keys()) {
    ls_snapshot_before.push((k, ls.get_item(k).unwrap()))
  }
  ls.write_attempts = 0

  let port = @idb.MockIndexedDbPort::new(client_id="tab-mig")
  let store = open_mock_store_unwrap(port)

  // Attempt 1: inject transaction abort during migration -> NOTHING committed!
  port.inject_fault(@idb.CommitAbortAfterWrite("migration_tx_crash"))
  let mig1 : Ref[Result[LegacyMigrationReport, WorldStoreError]?] = { val: None }
  let _ = store.migrate_legacy_snapshots(ls_port, fn(r) { mig1.val = Some(r) })
  assert_true(mig1.val is Some(Err(TxAborted(_))))
  assert_eq(list_slots_unwrap(store).slots.length(), 0)
  assert_eq(ls.write_attempts, 0)

  // Before retrying migration, save a NEWER IndexedDB version of `slot-ok` directly!
  let (newer_hash, newer_snap) = build_rich_survival_snapshot(
    "slot-ok",
    "Newer IDB Slot Ok",
    1001,
    @world.BLOCK_TEARS_CRYSTAL,
    20,
  )
  assert_true(
    save_world_sync(store, make_save_req(newer_snap, Some(0))) is Ok(_),
  )
  // Clear active_id check: notice `slot-ok` is now active in IDB with rev 1
  // Retry migration after restart (`simulate_reload`) -> must NOT duplicate or overwrite `slot-ok`!
  let port2 = port.simulate_reload(client_id="tab-mig-retry")
  let store2 = open_mock_store_unwrap(port2)
  let mig2 : Ref[Result[LegacyMigrationReport, WorldStoreError]?] = { val: None }
  let _ = store2.migrate_legacy_snapshots(ls_port, fn(r) { mig2.val = Some(r) })
  let report = match mig2.val {
    Some(Ok(rep)) => rep
    _ => abort("expected migration retry ok")
  }
  assert_eq(report.already_completed, false)
  // `slot-ok` was skipped (never overwritten or duplicated!)
  assert_eq(report.skipped_existing_ids, ["slot-ok"])
  // All 4 remaining valid legacy slots migrated!
  assert_eq(report.migrated_ids.length(), 4)
  // Unreadable `slot-corrupt` reported!
  assert_eq(report.unreadable_slots.length(), 1)
  assert_eq(report.unreadable_slots[0].world_id, "slot-corrupt")

  // Verify ZERO writes/deletes to localStorage — every key & value 100% preserved!
  assert_eq(ls.write_attempts, 0)
  let ls_snapshot_after : Array[(String, String)] = []
  for k in @idb.sort_strings_lexical(ls.keys()) {
    ls_snapshot_after.push((k, ls.get_item(k).unwrap()))
  }
  assert_eq(ls_snapshot_after, ls_snapshot_before)

  // Verify newer IDB `slot-ok` stayed untouched AND all 4 migrated worlds match exact hashes!
  let dir = list_slots_unwrap(store2)
  assert_eq(dir.slots.length(), 5)
  let loaded_ok = load_world_sync(store2, "slot-ok").unwrap()
  assert_eq(loaded_ok.snapshot.meta.name, "Newer IDB Slot Ok")
  assert_eq(loaded_ok.snapshot.meta.world_hash, newer_hash.to_string())
  let loaded_ab = load_world_sync(store2, "slot-ab-fallback").unwrap()
  assert_eq(loaded_ab.snapshot.meta.name, "AB Fallback Keep")
  assert_eq(loaded_ab.snapshot.meta.rev, 3)
  assert_eq(loaded_ab.snapshot.meta.world_hash, hash_ab.to_string())
  let loaded_co = load_world_sync(store2, "slot-commit-only").unwrap()
  assert_eq(loaded_co.snapshot.meta.rev, 5)
  assert_eq(loaded_co.snapshot.meta.world_hash, hash_commit_only.to_string())
  let loaded_orphan = load_world_sync(store2, "orphan-ab").unwrap()
  assert_eq(loaded_orphan.snapshot.meta.world_hash, hash_orphan_ab.to_string())
  let loaded_v2 = load_world_sync(store2, "legacy-5005").unwrap()
  assert_eq(loaded_v2.snapshot.meta.name, "Classic V2 World")
  assert_eq(loaded_v2.snapshot.meta.world_hash, hash_v2.to_string())

  // Attempt 3: migration already completed -> idempotent no-op with zero duplicates!
  let mig3 : Ref[Result[LegacyMigrationReport, WorldStoreError]?] = { val: None }
  let _ = store2.migrate_legacy_snapshots(ls_port, fn(r) { mig3.val = Some(r) })
  match mig3.val {
    Some(Ok(rep3)) => {
      assert_eq(rep3.already_completed, true)
      assert_eq(rep3.migrated_ids.length(), 0)
    }
    _ => abort("expected idempotent migration report")
  }
  assert_eq(list_slots_unwrap(store2).slots.length(), 5)
}

///|
test "SCJ-003: fresh migration preserves legacy v3 active slot and commit-record revision" {
  let ls = @browser.MockStorage::new(quota_bytes=2000000)
  let ls_port = @browser.StoragePort::Mock(ls)
  ignore(mc_new_world(0, 888, 0, 0))
  let st = get_or_init_state()
  st.world_id = "w-main"
  st.world_name = "Main Realm"
  st.save_rev = 6
  let _ = st.world.set_block(19, 22, 19, @world.BLOCK_MARBLE)
  let h = st.world.world_hash()
  let p = mc_save()
  let buf_key = slot_write_buf_key("w-main", 6, "n6")
  let _ = ls.set_item(buf_key, p)
  let idx : WorldIndex = {
    version: 1,
    active_id: "w-main",
    next_seq: 4,
    slots: [
      {
        id: "w-main",
        name: "Main Realm",
        seed: "888",
        mode: "survival",
        difficulty: "moonmeadow",
        active_buf: 0,
        active_key: buf_key,
        rev: 6,
        updated_ms: 2000.0,
        voxel_edits: 1,
        inv_items: 0,
      },
    ],
  }
  let _ = ls.set_item(WORLD_INDEX_KEY, serialize_world_index_json(idx))
  ls.write_attempts = 0

  let port = @idb.MockIndexedDbPort::new(client_id="tab-fresh-mig")
  let store = open_mock_store_unwrap(port)
  let res : Ref[Result[LegacyMigrationReport, WorldStoreError]?] = { val: None }
  let _ = store.migrate_legacy_snapshots(ls_port, fn(r) { res.val = Some(r) })
  let rep = res.val.unwrap().unwrap()
  assert_eq(rep.already_completed, false)
  assert_eq(rep.migrated_ids, ["w-main"])
  assert_eq(rep.preserved_active_id, "w-main")
  assert_eq(ls.write_attempts, 0)
  assert_eq(list_slots_unwrap(store).active_id, "w-main")
  let loaded = load_world_sync(store, "w-main").unwrap()
  assert_eq(loaded.snapshot.meta.rev, 6)
  assert_eq(loaded.snapshot.meta.world_hash, h.to_string())
}

// ============================================================================
// SCJ-004 & SCJ-005: Multi-Tab Locks, Revision CAS, Notices & Dropped-Notice CAS
// ============================================================================

///|
test "SCJ-004: two-tab Web Lock serialization, in-tx CAS, stale tab recovery, rename/delete & same-seed IDs" {
  let port_a = @idb.MockIndexedDbPort::new(client_id="tab-a")
  let port_b = port_a.fork_client("tab-b")
  let store_a = open_mock_store_unwrap(port_a)
  let store_b = open_mock_store_unwrap(port_b)

  // Seed rev 1 on Tab A
  let (_h1, snap1) = build_rich_survival_snapshot(
    "w-shared",
    "Shared Realm",
    20261128,
    @world.BLOCK_STONE,
    20,
  )
  assert_eq(
    save_world_sync(store_a, make_save_req(snap1, Some(0))).unwrap().committed_rev,
    1,
  )

  // Both Tab A and Tab B load rev 1 and make conflicting in-memory edits
  let (h_a2, snap_a2) = build_rich_survival_snapshot(
    "w-shared",
    "Shared Realm (Tab A)",
    20261128,
    @world.BLOCK_MARBLE,
    19,
  )
  let (h_b2, snap_b2) = build_rich_survival_snapshot(
    "w-shared",
    "Shared Realm (Tab B Unsaved)",
    20261128,
    @world.BLOCK_TEARS_CRYSTAL,
    12,
  )
  assert_true(h_a2 != h_b2)

  // Defer Tab A's commit so Tab A holds the exclusive Web Lock while Tab B tries to save!
  port_a.set_defer_commits(true)
  let res_a : Ref[Result[WorldSaveOutcome, WorldStoreError]?] = { val: None }
  let res_b : Ref[Result[WorldSaveOutcome, WorldStoreError]?] = { val: None }
  let _ = store_a.save_world(make_save_req(snap_a2, Some(1)), fn(r) {
    res_a.val = Some(r)
  })
  // Tab A holds lock, tx is staged, not yet committed
  assert_eq(res_a.val, None)
  assert_eq(port_a.pending_commit_count(IDB_DB_NAME), 1)

  // Tab B attempts to save from the same rev 1 -> queued on shared Web Lock!
  let _ = store_b.save_world(make_save_req(snap_b2, Some(1)), fn(r) {
    res_b.val = Some(r)
  })
  assert_eq(res_b.val, None)
  assert_true(port_a.canonical_transcript().contains("lock_queued"))

  // Flush Tab A's commit -> Tab A commits rev 2, releases lock -> Tab B runs CAS & gets RevisionConflict!
  let flushed = port_a.flush_pending_commits(IDB_DB_NAME)
  assert_eq(flushed, 1)
  port_a.set_defer_commits(false)

  match res_a.val {
    Some(Ok(out_a)) => assert_eq(out_a.committed_rev, 2)
    _ => abort("expected Tab A commit rev 2")
  }
  match res_b.val {
    Some(Err(RevisionConflict(world_id~, expected_rev~, actual_rev~))) => {
      assert_eq(world_id, "w-shared")
      assert_eq(expected_rev, 1)
      assert_eq(actual_rev, 2)
    }
    _ => abort("expected Tab B RevisionConflict(1 vs 2)")
  }

  // Tab B still has its unsaved in-memory edits (`snap_b2`) and can export OR reload Tab A's rev 2!
  let exported_b = WorldStoreIdb::export_snapshot_bytes(snap_b2).unwrap()
  assert_eq(exported_b.world_hash, h_b2.to_string())
  let reloaded_from_b = load_world_sync(store_b, "w-shared").unwrap()
  assert_eq(reloaded_from_b.snapshot.meta.rev, 2)
  assert_eq(reloaded_from_b.snapshot.meta.world_hash, h_a2.to_string())

  // Rename & delete enforce lock + expected_rev CAS
  let ren_stale : Ref[Result[WorldRecordMeta, WorldStoreError]?] = { val: None }
  let _ = store_b.rename_slot("w-shared", "Stale Name", expected_rev=1, fn(r) {
    ren_stale.val = Some(r)
  })
  assert_true(
    ren_stale.val
    is Some(Err(RevisionConflict(world_id="w-shared", expected_rev=1, actual_rev=2))),
  )
  let ren_ok : Ref[Result[WorldRecordMeta, WorldStoreError]?] = { val: None }
  let _ = store_b.rename_slot("w-shared", "Moon Citadel", expected_rev=2, fn(r) {
    ren_ok.val = Some(r)
  })
  assert_eq(ren_ok.val.unwrap().unwrap().rev, 3)
  assert_eq(load_world_sync(store_a, "w-shared").unwrap().snapshot.meta.name, "Moon Citadel")

  // Same-seed worlds retain distinct IDs and independent storage
  let dir_now = list_slots_unwrap(store_a)
  let (same_id1, same_name1) = WorldStoreIdb::allocate_slot_id(
    dir_now,
    "20261128",
    "survival",
  )
  let (hs1, same_snap1) = build_rich_survival_snapshot(
    same_id1,
    same_name1,
    20261128,
    @world.BLOCK_SNOW,
    18,
  )
  assert_true(
    save_world_sync(store_a, make_save_req(same_snap1, Some(0))) is Ok(_),
  )
  let dir_after1 = list_slots_unwrap(store_a)
  let (same_id2, same_name2) = WorldStoreIdb::allocate_slot_id(
    dir_after1,
    "20261128",
    "survival",
  )
  assert_true(same_id1 != same_id2)
  let (hs2, same_snap2) = build_rich_survival_snapshot(
    same_id2,
    same_name2,
    20261128,
    @world.BLOCK_SAND,
    14,
  )
  assert_true(
    save_world_sync(store_a, make_save_req(same_snap2, Some(0))) is Ok(_),
  )
  assert_eq(
    load_world_sync(store_b, same_id1).unwrap().snapshot.meta.world_hash,
    hs1.to_string(),
  )
  assert_eq(
    load_world_sync(store_b, same_id2).unwrap().snapshot.meta.world_hash,
    hs2.to_string(),
  )

  // Stale delete rejected; valid delete removes world + chunks while preserving sibling worlds
  let del_stale : Ref[Result[WorldSlotDirectory, WorldStoreError]?] = {
    val: None,
  }
  let _ = store_a.delete_slot("w-shared", expected_rev=2, fn(r) {
    del_stale.val = Some(r)
  })
  assert_true(
    del_stale.val
    is Some(Err(RevisionConflict(world_id="w-shared", expected_rev=2, actual_rev=3))),
  )
  let del_ok : Ref[Result[WorldSlotDirectory, WorldStoreError]?] = { val: None }
  let _ = store_a.delete_slot("w-shared", expected_rev=3, fn(r) {
    del_ok.val = Some(r)
  })
  assert_eq(del_ok.val.unwrap().unwrap().slots.length(), 2)
  assert_true(load_world_sync(store_b, "w-shared") is Err(NotFound(_)))
  assert_true(load_world_sync(store_b, same_id1) is Ok(_))
}

///|
test "SCJ-005: BroadcastChannel revision notices, duplicate/stale filtering, dropped-notice CAS & focus reconcile" {
  let port_a = @idb.MockIndexedDbPort::new(client_id="tab-writer")
  let port_b = port_a.fork_client("tab-reader")
  let store_a = open_mock_store_unwrap(port_a)
  let store_b = open_mock_store_unwrap(port_b)

  let notices : Array[WorldRevisionEvent] = []
  let sub = store_b.subscribe_revisions(fn(ev) { notices.push(ev) })

  // Commit rev 1 on Tab A -> Tab B receives notice and re-reads committed state
  let (_h1, snap1) = build_rich_survival_snapshot(
    "w-sync",
    "Sync World",
    4242,
    @world.BLOCK_STONE,
    18,
  )
  assert_eq(
    save_world_sync(store_a, make_save_req(snap1, Some(0))).unwrap().committed_rev,
    1,
  )
  assert_eq(notices.length(), 1)
  assert_eq(notices[0].sender_id, "tab-writer")
  assert_eq(load_world_sync(store_b, "w-sync").unwrap().snapshot.meta.rev, 1)

  // Duplicate broadcast notice -> filtered monotonically so Tab B sees exactly 1 new notice!
  port_a.inject_fault(@idb.DuplicateBroadcastNotice)
  let (_h2, snap2) = build_rich_survival_snapshot(
    "w-sync",
    "Sync World v2",
    4242,
    @world.BLOCK_MARBLE,
    17,
  )
  assert_eq(
    save_world_sync(store_a, make_save_req(snap2, Some(1))).unwrap().committed_rev,
    2,
  )
  assert_eq(notices.length(), 2)

  // Malformed broadcast notice -> ignored cleanly!
  port_a.inject_fault(@idb.MalformedBroadcastNotice)
  let (_h3, snap3) = build_rich_survival_snapshot(
    "w-sync",
    "Sync World v3",
    4242,
    @world.BLOCK_LANTERN,
    16,
  )
  assert_eq(
    save_world_sync(store_a, make_save_req(snap3, Some(2))).unwrap().committed_rev,
    3,
  )
  assert_eq(notices.length(), 2)

  // Drop broadcast notice completely -> Tab B receives NO notice, yet transaction CAS STILL rejects stale write!
  port_a.inject_fault(@idb.DropBroadcastNotice)
  let (h4, snap4) = build_rich_survival_snapshot(
    "w-sync",
    "Sync World v4",
    4242,
    @world.BLOCK_GLASS,
    15,
  )
  assert_eq(
    save_world_sync(store_a, make_save_req(snap4, Some(3))).unwrap().committed_rev,
    4,
  )
  assert_eq(notices.length(), 2) // Notice was dropped!

  // Stale writer on Tab B thinks world is at rev 2 -> transaction CAS rejects it cleanly!
  let stale_res = save_world_sync(store_b, make_save_req(snap2, Some(2)))
  assert_true(
    stale_res
    is Err(RevisionConflict(world_id="w-sync", expected_rev=2, actual_rev=4)),
  )

  // Tab B reconciles on window focus -> discovers changed=true and fresh rev 4!
  let rec1 : Ref[Result[(Bool, WorldSlotDirectory), WorldStoreError]?] = {
    val: None,
  }
  let _ = store_b.reconcile_on_focus(fn(r) { rec1.val = Some(r) })
  let (changed1, dir1) = rec1.val.unwrap().unwrap()
  assert_eq(changed1, true)
  assert_eq(dir1.slots[0].rev, 4)
  assert_eq(dir1.slots[0].world_hash, h4.to_string())

  // Second focus reconcile with no new commits -> changed == false
  let rec2 : Ref[Result[(Bool, WorldSlotDirectory), WorldStoreError]?] = {
    val: None,
  }
  let _ = store_b.reconcile_on_focus(fn(r) { rec2.val = Some(r) })
  assert_eq(rec2.val.unwrap().unwrap().0, false)
  sub.abort()
}

// ============================================================================
// SCJ-006: Offline-First Reload, Unavailable IDB & Lock Failure Fallback
// ============================================================================

///|
test "SCJ-006: unavailable IDB reporting, lock failure preserves last save & allows in-memory export" {
  // On non-browser test hosts (native, node js, wasm-gc), open_browser reports StoreUnavailable cleanly
  if !@idb.BrowserIndexedDb::is_supported() {
    let open_res : Ref[Result[WorldStoreIdb, WorldStoreError]?] = { val: None }
    let _ = WorldStoreIdb::open_browser(fn(r) { open_res.val = Some(r) })
    assert_true(open_res.val is Some(Err(StoreUnavailable(_))))
  }

  let port = @idb.MockIndexedDbPort::new(client_id="tab-offline")
  let store = open_mock_store_unwrap(port)
  let (h1, snap1) = build_rich_survival_snapshot(
    "w-offline",
    "Offline Sanctuary",
    7777,
    @world.BLOCK_MARBLE,
    19,
  )
  assert_eq(
    save_world_sync(store, make_save_req(snap1, Some(0))).unwrap().committed_rev,
    1,
  )

  // Disable Web Locks -> save reports LockUnavailable, prior rev 1 stays readable, in-memory export works!
  port.set_locks_available(false)
  let (h2, snap2) = build_rich_survival_snapshot(
    "w-offline",
    "Offline Sanctuary (Unsaved Edits)",
    7777,
    @world.BLOCK_TEARS_CRYSTAL,
    11,
  )
  assert_true(
    save_world_sync(store, make_save_req(snap2, Some(1)))
    is Err(LockUnavailable(_)),
  )
  // Last committed save untouched
  let last_saved = load_world_sync(store, "w-offline").unwrap()
  assert_eq(last_saved.snapshot.meta.rev, 1)
  assert_eq(last_saved.snapshot.meta.world_hash, h1.to_string())

  // In-memory edits export cleanly even while Web Locks are unavailable!
  let exp_res : Ref[Result[WorldBackupExport, WorldStoreError]?] = { val: None }
  let _ = store.export_world_backup(InMemorySnapshot(snap2), fn(r) {
    exp_res.val = Some(r)
  })
  let exported = exp_res.val.unwrap().unwrap()
  assert_eq(exported.world_hash, h2.to_string())
  assert_eq(exported.sha256.length(), 64)

  // Re-enable locks and confirm offline storage loss is cleanly reported
  port.set_locks_available(true)
  port.simulate_storage_loss(IDB_DB_NAME)
  assert_true(load_world_sync(store, "w-offline") is Err(StorageLost(_)))
}

// ============================================================================
// SCJ-007 & SCJ-008: SHA-256 World Export (>= 8 MiB, 64 MiB limit) & Scoped Import
// ============================================================================

///|
test "SCJ-007 & SCJ-008: >= 8 MiB SHA-256 backup export/import, 64 MiB limit, scoped replace, legacy v2 import & corrupt rejection" {
  let port = @idb.MockIndexedDbPort::new(client_id="tab-backup")
  let store = open_mock_store_unwrap(port)

  // Save an unrelated sibling world first to prove scoped import NEVER touches it
  let (h_other, snap_other) = build_rich_survival_snapshot(
    "w-unrelated",
    "Unrelated Kingdom",
    555,
    @world.BLOCK_SNOW,
    20,
  )
  assert_true(
    save_world_sync(store, make_save_req(snap_other, Some(0))) is Ok(_),
  )

  // Save an >= 8 MiB world
  let (h_big, big_snap, _raw_bytes) = build_over_8mib_snapshot(
    "w-big-src",
    "8 MiB Moon Archive",
    20261128,
  )
  assert_true(
    save_world_sync(store, make_save_req(big_snap, Some(0))) is Ok(_),
  )

  // Export stored revision -> >= 8 MiB versioned SHA-256 backup
  let exp_stored : Ref[Result[WorldBackupExport, WorldStoreError]?] = {
    val: None,
  }
  let _ = store.export_world_backup(StoredWorld("w-big-src"), fn(r) {
    exp_stored.val = Some(r)
  })
  let big_backup = exp_stored.val.unwrap().unwrap()
  assert_true(big_backup.byte_len >= 8388608)
  assert_eq(big_backup.world_hash, h_big.to_string())
  assert_eq(big_backup.sha256.length(), 64)

  // Default import creates a NEW distinct slot, preserves original & unrelated slots, matches exact world_hash!
  let imp_new : Ref[Result[WorldImportOutcome, WorldStoreError]?] = { val: None }
  let _ = store.import_world_backup(big_backup.encoded, fn(r) {
    imp_new.val = Some(r)
  })
  let imp_out = imp_new.val.unwrap().unwrap()
  assert_true(imp_out.world_id != "w-big-src")
  assert_true(imp_out.world_id != "w-unrelated")
  assert_eq(imp_out.replaced_existing, false)
  assert_eq(imp_out.source_format, IDB_BACKUP_FORMAT)
  assert_eq(imp_out.world_hash, h_big.to_string())
  assert_eq(imp_out.chunk_count, big_snap.chunks.length())

  let imported_loaded = load_world_sync(store, imp_out.world_id).unwrap()
  assert_eq(imported_loaded.snapshot.meta.world_hash, h_big.to_string())
  assert_eq(
    imported_loaded.snapshot.meta.chunks_sha256,
    big_snap.meta.chunks_sha256,
  )
  // Restore re-imported >= 8 MiB world into a completely fresh engine state and verify ALL 399 chunks!
  ignore(mc_new_world(0, 777, 1, 0))
  assert_eq(
    apply_world_snapshot_to_engine(imported_loaded.snapshot),
    Ok(h_big),
  )
  let restored_big = get_or_init_state()
  assert_over_8mib_chunks_restored(restored_big)
  assert_eq(engine_world_hash(restored_big), h_big)
  // Re-capturing from the restored engine preserves ALL 49 active + 350 region chunks and exact world_hash!
  let recapped = capture_active_world_snapshot(only_changed_chunks=true)
  assert_eq(recapped.chunks.length(), big_snap.chunks.length())
  assert_eq(recapped.meta.world_hash, h_big.to_string())

  // Enforce 64 MiB size limit BEFORE handing out an incomplete file (using valid in-range coords)!
  let over_64_chunks : Array[WorldChunkRecord] = []
  let shared_chunk = make_valid_extended_chunk(1)
  // 2800 * 24,592 = 68,857,600 bytes > 67,108,864 (64 MiB default ceiling)
  for i = 0; i < 2800; i = i + 1 {
    over_64_chunks.push({ cx: 7 + i % 56, cz: i / 56, bytes: shared_chunk })
  }
  let huge_snap : WorldSnapshot = {
    meta: { ..snap_other.meta, chunk_count: over_64_chunks.length() },
    state_json: snap_other.state_json,
    chunks: over_64_chunks,
  }
  assert_true(
    WorldStoreIdb::export_snapshot_bytes(huge_snap) is Err(BackupTooLarge(..)),
  )

  // Export distinct in-memory snapshot and verify explicit ReplaceExistingSlot CAS
  let (h_rep, snap_rep) = build_rich_survival_snapshot(
    "w-rep-mem",
    "Replacement World",
    9090,
    @world.BLOCK_LANTERN,
    13,
  )
  let rep_backup = WorldStoreIdb::export_snapshot_bytes(snap_rep).unwrap()

  // Wrong expected_rev rejected cleanly without modifying target slot!
  let rep_stale : Ref[Result[WorldImportOutcome, WorldStoreError]?] = {
    val: None,
  }
  let _ = store.import_world_backup(
    rep_backup.encoded,
    target=WorldImportTarget::replace(imp_out.world_id, 99),
    fn(r) { rep_stale.val = Some(r) },
  )
  assert_true(
    rep_stale.val
    is Some(
      Err(
        RevisionConflict(
          world_id=_,
          expected_rev=99,
          actual_rev=1,
        ),
      ),
    ),
  )

  // Missing replacement target rejected with NotFound!
  let rep_missing : Ref[Result[WorldImportOutcome, WorldStoreError]?] = {
    val: None,
  }
  let _ = store.import_world_backup(
    rep_backup.encoded,
    target=WorldImportTarget::replace("no-such-slot", 1),
    fn(r) { rep_missing.val = Some(r) },
  )
  assert_true(rep_missing.val is Some(Err(NotFound(_))))

  // Valid explicit replacement with matching expected_rev=1 succeeds & cleans old chunks!
  let rep_ok : Ref[Result[WorldImportOutcome, WorldStoreError]?] = { val: None }
  let _ = store.import_world_backup(
    rep_backup.encoded,
    target=WorldImportTarget::replace(imp_out.world_id, 1),
    fn(r) { rep_ok.val = Some(r) },
  )
  let rep_out = rep_ok.val.unwrap().unwrap()
  assert_eq(rep_out.replaced_existing, true)
  assert_eq(rep_out.committed_rev, 2)
  assert_eq(rep_out.world_hash, h_rep.to_string())
  let replaced_loaded = load_world_sync(store, imp_out.world_id).unwrap()
  assert_eq(replaced_loaded.snapshot.meta.world_hash, h_rep.to_string())
  assert_eq(replaced_loaded.snapshot.chunks.length(), snap_rep.chunks.length())

  // Valid legacy `selunecraft-save/2` JSON file import (`SCJ-008`)
  ignore(mc_new_world(0, 6161, 0, 0))
  let lst = get_or_init_state()
  lst.world_name = "Legacy Exported Save"
  let _ = lst.world.set_block(25, 22, 25, @world.BLOCK_MARBLE)
  let h_legacy_file = lst.world.world_hash()
  let legacy_bytes = @idb.string_to_utf8_bytes(mc_save())
  let imp_leg : Ref[Result[WorldImportOutcome, WorldStoreError]?] = { val: None }
  let _ = store.import_world_backup(legacy_bytes, fn(r) { imp_leg.val = Some(r) })
  let leg_out = imp_leg.val.unwrap().unwrap()
  assert_eq(leg_out.source_format, SAVE_SCHEMA)
  assert_eq(leg_out.replaced_existing, false)
  assert_eq(leg_out.world_hash, h_legacy_file.to_string())

  // Corrupt, tampered-digest, oversized, unsupported-version & disallowed-store inputs leave storage UNTOUCHED!
  let rev_before_bad = store.current_db_revision()
  let dir_before_bad = list_slots_unwrap(store)

  // 1. Empty file
  let bad1 : Ref[Result[WorldImportOutcome, WorldStoreError]?] = { val: None }
  let _ = store.import_world_backup(Bytes::from_array([]), fn(r) {
    bad1.val = Some(r)
  })
  assert_true(bad1.val is Some(Err(InvalidBackup(_))))

  // 2. Single-byte tampered SHA-256 payload
  let tampered_arr = FixedArray::make(rep_backup.encoded.length(), b'\x00')
  for i = 0; i < rep_backup.encoded.length(); i = i + 1 {
    tampered_arr[i] = rep_backup.encoded[i]
  }
  let last_idx = tampered_arr.length() - 1
  tampered_arr[last_idx] = ((tampered_arr[last_idx].to_int() ^ 0xFF) & 0xFF).to_byte()
  let bad2 : Ref[Result[WorldImportOutcome, WorldStoreError]?] = { val: None }
  let _ = store.import_world_backup(Bytes::from_array(tampered_arr), fn(r) {
    bad2.val = Some(r)
  })
  assert_true(bad2.val is Some(Err(InvalidBackup(_))))

  // 3. Unsupported backup format version (99)
  let bad_ver_arr = FixedArray::make(rep_backup.encoded.length(), b'\x00')
  for i = 0; i < rep_backup.encoded.length(); i = i + 1 {
    bad_ver_arr[i] = rep_backup.encoded[i]
  }
  bad_ver_arr[8] = (99).to_byte()
  let bad3 : Ref[Result[WorldImportOutcome, WorldStoreError]?] = { val: None }
  let _ = store.import_world_backup(Bytes::from_array(bad_ver_arr), fn(r) {
    bad3.val = Some(r)
  })
  assert_true(bad3.val is Some(Err(UnsupportedBackupVersion(99))))

  // 4. Oversized file (> max_bytes)
  let bad4 : Ref[Result[WorldImportOutcome, WorldStoreError]?] = { val: None }
  let _ = store.import_world_backup(
    rep_backup.encoded,
    max_bytes=128,
    fn(r) { bad4.val = Some(r) },
  )
  assert_true(bad4.val is Some(Err(BackupTooLarge(..))))

  // 5. Disallowed store (`slot_index`) inside a syntactically valid SLNBK envelope
  let db_wide = @idb.encode_backup_envelope(
    IDB_DB_NAME,
    IDB_SCHEMA_VERSION,
    @idb.RevisionToken::initial(),
    [
      {
        name: IDB_STORE_SLOT_INDEX,
        records: [
          {
            key: @idb.StringKey(IDB_SLOT_INDEX_KEY),
            value: @idb.JsonVal(Json::object(Map([]))),
          },
        ],
      },
    ],
  )
  let bad5 : Ref[Result[WorldImportOutcome, WorldStoreError]?] = { val: None }
  let _ = store.import_world_backup(db_wide.encoded, fn(r) { bad5.val = Some(r) })
  assert_true(bad5.val is Some(Err(InvalidBackup(_))))

  // 6. Invalid legacy JSON (wrong schema & out-of-range coords)
  let bad6 : Ref[Result[WorldImportOutcome, WorldStoreError]?] = { val: None }
  let _ = store.import_world_backup(
    @idb.string_to_utf8_bytes(
      "{\"schema\":\"selunecraft-save/2\",\"seed\":\"42\",\"player\":{\"x\":1e20,\"y\":20,\"z\":56.5}}",
    ),
    fn(r) { bad6.val = Some(r) },
  )
  assert_true(bad6.val is Some(Err(InvalidBackup(_))))

  // 7. Invalid UTF-8 garbage bytes
  let bad7 : Ref[Result[WorldImportOutcome, WorldStoreError]?] = { val: None }
  let _ = store.import_world_backup(
    Bytes::from_array([b'{', b'\xFF', b'\xFE', b'}']),
    fn(r) { bad7.val = Some(r) },
  )
  assert_true(bad7.val is Some(Err(InvalidBackup(_))))

  // 8. Syntactically valid SLNBK backup with out-of-bounds chunk coordinate (cx=100, cz=0) MUST be rejected!
  let oob_meta_rec : @idb.BackupRecord = {
    key: @idb.StringKey("w-oob-test"),
    value: @idb.JsonVal(
      encode_world_meta_record_json(
        {
          ..snap_other.meta,
          id: "w-oob-test",
          world_hash: "",
          chunks_sha256: "",
          chunk_count: 1,
        },
        snap_other.state_json,
        [(100, 0)],
        IDB_SCHEMA_VERSION,
      ),
    ),
  }
  let oob_chunk_rec : @idb.BackupRecord = {
    key: @idb.StringKey(world_chunk_key("w-oob-test", 100, 0)),
    value: @idb.BytesVal(make_valid_extended_chunk(3)),
  }
  let oob_env = @idb.encode_backup_envelope(
    IDB_DB_NAME,
    IDB_SCHEMA_VERSION,
    @idb.RevisionToken::initial(),
    [
      { name: IDB_STORE_WORLD_META, records: [oob_meta_rec] },
      { name: IDB_STORE_WORLD_CHUNKS, records: [oob_chunk_rec] },
    ],
  )
  let bad8 : Ref[Result[WorldImportOutcome, WorldStoreError]?] = { val: None }
  let _ = store.import_world_backup(oob_env.encoded, fn(r) { bad8.val = Some(r) })
  assert_true(bad8.val is Some(Err(InvalidBackup(_))))

  // Storage MUST be 100% untouched after all 7 rejected imports, and unrelated slot intact!
  assert_eq(store.current_db_revision(), rev_before_bad)
  assert_eq(list_slots_unwrap(store), dir_before_bad)
  assert_eq(
    load_world_sync(store, "w-unrelated").unwrap().snapshot.meta.world_hash,
    h_other.to_string(),
  )
}

// ============================================================================
// SCJ-009: StorageManager Quota & Explicit Persistence Request
// ============================================================================

///|
test "SCJ-009: StorageManager quota status, granted/denied/unavailable persistence & quota exhaustion export" {
  let port = @idb.MockIndexedDbPort::new(client_id="tab-quota")
  let store = open_mock_store_unwrap(port)

  // Initial query shows quota estimate and NotPersisted without auto-requesting persistence
  let st0 : Ref[StorageStatus?] = { val: None }
  let _ = store.query_storage_status(fn(s) { st0.val = Some(s) })
  let init_status = st0.val.unwrap()
  assert_eq(init_status.persistence, NotPersisted)
  assert_eq(init_status.saves_usable, true)
  assert_true(init_status.estimate is @idb.EstimateAvailable(..))

  // 1. Explicit persistence request -> Granted
  port.set_persistence_outcome(@idb.PersistenceGranted)
  let st1 : Ref[StorageStatus?] = { val: None }
  let _ = store.request_storage_persistence(fn(s) { st1.val = Some(s) })
  assert_eq(st1.val.unwrap().persistence, Persisted)
  assert_eq(st1.val.unwrap().saves_usable, true)

  // 2. Explicit persistence request -> Denied -> saves MUST stay usable!
  port.inject_fault(@idb.PersistenceDenied)
  let st2 : Ref[StorageStatus?] = { val: None }
  let _ = store.request_storage_persistence(fn(s) { st2.val = Some(s) })
  assert_eq(st2.val.unwrap().persistence, PersistenceDenied)
  assert_eq(st2.val.unwrap().saves_usable, true)

  let (h1, snap1) = build_rich_survival_snapshot(
    "w-after-deny",
    "Usable After Deny",
    31415,
    @world.BLOCK_MARBLE,
    18,
  )
  assert_eq(
    save_world_sync(store, make_save_req(snap1, Some(0))).unwrap().committed_rev,
    1,
  )
  assert_eq(
    load_world_sync(store, "w-after-deny").unwrap().snapshot.meta.world_hash,
    h1.to_string(),
  )

  // 3. Explicit persistence request -> Unavailable -> saves STILL usable!
  port.inject_fault(@idb.PersistenceUnavailable("storage.persist unsupported"))
  let st3 : Ref[StorageStatus?] = { val: None }
  let _ = store.request_storage_persistence(fn(s) { st3.val = Some(s) })
  assert_true(st3.val.unwrap().persistence is PersistenceUnavailable(_))
  assert_eq(st3.val.unwrap().saves_usable, true)

  // 4. Estimate unavailable reported cleanly
  port.inject_fault(@idb.EstimateUnavailable("storage.estimate unavailable"))
  let st4 : Ref[StorageStatus?] = { val: None }
  let _ = store.query_storage_status(fn(s) { st4.val = Some(s) })
  assert_true(st4.val.unwrap().estimate is @idb.EstimateUnavailable(_))
  assert_eq(st4.val.unwrap().saves_usable, true)

  // 5. Quota exhaustion identifies exact failed world_id, sets offer_export=true & allows immediate export!
  let (h2, snap2) = build_rich_survival_snapshot(
    "w-after-deny",
    "Quota Exhausted Edits",
    31415,
    @world.BLOCK_LANTERN,
    14,
  )
  port.inject_fault(@idb.QuotaExceededAtCommit("disk_quota_exhausted"))
  match save_world_sync(store, make_save_req(snap2, Some(1))) {
    Err(QuotaExceeded(world_id~, reason~, offer_export~)) => {
      assert_eq(world_id, "w-after-deny")
      assert_eq(reason, "disk_quota_exhausted")
      assert_eq(offer_export, true)
    }
    _ => abort("expected QuotaExceeded")
  }
  // Previous committed rev 1 preserved, AND unsaved snap2 exports cleanly!
  assert_eq(
    load_world_sync(store, "w-after-deny").unwrap().snapshot.meta.world_hash,
    h1.to_string(),
  )
  let emergency_export = WorldStoreIdb::export_snapshot_bytes(snap2).unwrap()
  assert_eq(emergency_export.world_hash, h2.to_string())
}

///|
test "SCJ-002 SCJ-003 SCJ-004 SCJ-008: active-engine helper, v2-only legacy migration, lock contention on rename/import & forged-envelope rejection" {
  // 1. Wave-2 active engine capture helper end-to-end round-trip
  let port = @idb.MockIndexedDbPort::new(client_id="tab-extra")
  let store = open_mock_store_unwrap(port)
  ignore(mc_new_world(0, 2026, 0, 0))
  let st = get_or_init_state()
  st.world_id = "w-active-helper"
  st.world_name = "Active Helper Realm"
  st.save_rev = 0
  let _ = st.world.set_block(21, 22, 21, @world.BLOCK_MARBLE)
  let h_act = st.world.world_hash()
  let req = capture_active_world_save_request()
  assert_eq(save_world_sync(store, req).unwrap().committed_rev, 1)
  ignore(mc_new_world(0, 9999, 1, 0))
  let loaded = load_world_sync(store, "w-active-helper").unwrap()
  assert_eq(apply_world_snapshot_to_engine(loaded.snapshot), Ok(h_act))
  assert_eq(get_or_init_state().save_rev, 1)

  // 2. Pure selunecraft-save-v2-only migration (no v3 index) + corrupt v2 reporting
  let ls_v2 = @browser.MockStorage::new(quota_bytes=2000000)
  ignore(mc_new_world(0, 7070, 0, 0))
  let st_v2 = get_or_init_state()
  st_v2.world_id = "legacy-7070"
  st_v2.world_name = "Lone Legacy World"
  st_v2.save_rev = 2
  let _ = st_v2.world.set_block(23, 22, 23, @world.BLOCK_LANTERN)
  let h_v2_only = st_v2.world.world_hash()
  let _ = ls_v2.set_item(LEGACY_SAVE_KEY, mc_save())
  ls_v2.write_attempts = 0
  let port_v2 = @idb.MockIndexedDbPort::new(client_id="tab-v2-only")
  let store_v2 = open_mock_store_unwrap(port_v2)
  let mig_v2 : Ref[Result[LegacyMigrationReport, WorldStoreError]?] = {
    val: None,
  }
  let _ = store_v2.migrate_legacy_snapshots(@browser.StoragePort::Mock(ls_v2), fn(
    r,
  ) {
    mig_v2.val = Some(r)
  })
  let rep_v2 = mig_v2.val.unwrap().unwrap()
  assert_eq(rep_v2.migrated_ids, ["legacy-7070"])
  assert_eq(rep_v2.preserved_active_id, "legacy-7070")
  assert_eq(ls_v2.write_attempts, 0)
  assert_true(ls_v2.get_item(LEGACY_SAVE_KEY) is Some(_))
  assert_eq(
    load_world_sync(store_v2, "legacy-7070").unwrap().snapshot.meta.world_hash,
    h_v2_only.to_string(),
  )

  // Corrupt selunecraft-save-v2 reported in unreadable_slots while raw key stays intact
  let ls_bad = @browser.MockStorage::new(quota_bytes=2000000)
  let _ = ls_bad.set_item(LEGACY_SAVE_KEY, "{\"schema\":\"selunecraft-save/1\"}")
  ls_bad.write_attempts = 0
  let port_bad = @idb.MockIndexedDbPort::new(client_id="tab-v2-bad")
  let store_bad = open_mock_store_unwrap(port_bad)
  let mig_bad : Ref[Result[LegacyMigrationReport, WorldStoreError]?] = {
    val: None,
  }
  let _ = store_bad.migrate_legacy_snapshots(
    @browser.StoragePort::Mock(ls_bad),
    fn(r) { mig_bad.val = Some(r) },
  )
  let rep_bad = mig_bad.val.unwrap().unwrap()
  assert_eq(rep_bad.migrated_ids.length(), 0)
  assert_eq(rep_bad.unreadable_slots.length(), 1)
  assert_eq(rep_bad.unreadable_slots[0].source_key, LEGACY_SAVE_KEY)
  assert_eq(ls_bad.write_attempts, 0)
  assert_eq(
    ls_bad.get_item(LEGACY_SAVE_KEY),
    Some("{\"schema\":\"selunecraft-save/1\"}"),
  )

  // 3. Shared Web Lock queues import_world_backup and rename_slot behind an active save!
  let port_b = port.fork_client("tab-extra-b")
  let store_b = open_mock_store_unwrap(port_b)
  let backup_valid = WorldStoreIdb::export_snapshot_bytes(loaded.snapshot).unwrap()
  port.set_defer_commits(true)
  let ren_q : Ref[Result[WorldRecordMeta, WorldStoreError]?] = { val: None }
  let imp_q : Ref[Result[WorldImportOutcome, WorldStoreError]?] = { val: None }
  let _ = store.rename_slot("w-active-helper", "Queued Rename", expected_rev=1, fn(
    r,
  ) {
    ren_q.val = Some(r)
  })
  assert_eq(ren_q.val, None)
  let _ = store_b.import_world_backup(backup_valid.encoded, fn(r) {
    imp_q.val = Some(r)
  })
  assert_eq(imp_q.val, None)
  assert_eq(port.flush_pending_commits(IDB_DB_NAME), 1)
  port.set_defer_commits(false)
  assert_eq(ren_q.val.unwrap().unwrap().rev, 2)
  assert_eq(imp_q.val.unwrap().unwrap().committed_rev, 1)

  // 4. Forged-but-SHA256-valid backup with missing declared chunk OR foreign chunk key rejected before tx!
  let rev_before = store.current_db_revision()
  let forged_missing_chunk = @idb.encode_backup_envelope(
    IDB_DB_NAME,
    IDB_SCHEMA_VERSION,
    @idb.RevisionToken::initial(),
    [
      {
        name: IDB_STORE_WORLD_META,
        records: [
          {
            key: @idb.StringKey("w-forged"),
            value: @idb.JsonVal(
              encode_world_meta_record_json(
                { ..loaded.snapshot.meta, id: "w-forged" },
                loaded.snapshot.state_json,
                [(0, 0)],
                IDB_SCHEMA_VERSION,
              ),
            ),
          },
        ],
      },
      { name: IDB_STORE_WORLD_CHUNKS, records: [] },
    ],
  )
  let f1 : Ref[Result[WorldImportOutcome, WorldStoreError]?] = { val: None }
  let _ = store.import_world_backup(forged_missing_chunk.encoded, fn(r) {
    f1.val = Some(r)
  })
  assert_true(f1.val is Some(Err(InvalidBackup(_))))

  let forged_foreign_chunk = @idb.encode_backup_envelope(
    IDB_DB_NAME,
    IDB_SCHEMA_VERSION,
    @idb.RevisionToken::initial(),
    [
      {
        name: IDB_STORE_WORLD_META,
        records: [
          {
            key: @idb.StringKey("w-forged"),
            value: @idb.JsonVal(
              encode_world_meta_record_json(
                { ..loaded.snapshot.meta, id: "w-forged" },
                loaded.snapshot.state_json,
                [(0, 0)],
                IDB_SCHEMA_VERSION,
              ),
            ),
          },
        ],
      },
      {
        name: IDB_STORE_WORLD_CHUNKS,
        records: [
          {
            key: @idb.StringKey(world_chunk_key("w-other-victim", 0, 0)),
            value: @idb.BytesVal(make_valid_extended_chunk(2)),
          },
        ],
      },
    ],
  )
  let f2 : Ref[Result[WorldImportOutcome, WorldStoreError]?] = { val: None }
  let _ = store.import_world_backup(forged_foreign_chunk.encoded, fn(r) {
    f2.val = Some(r)
  })
  assert_true(f2.val is Some(Err(InvalidBackup(_))))
  assert_eq(store.current_db_revision(), rev_before)
}

///|
test "SCJ-002/007/008: engine_world_hash preserves Confirm2 SLNEXTRA wire hash over decoded region chunks" {
  let (expected_hash, snap, _) = build_over_8mib_snapshot(
    "w-confirm2-compat", "Confirm2 Compat Spire", 20261129,
  )
  let st = match
    decode_engine_state_internal(snap.state_json, Some(snap.chunks)) {
    Some(s) => s
    None => fail("expected over-8MiB snapshot to decode cleanly")
  }
  // Independently compute Confirm2's exact wire formula: base world_hash + "SLNEXTRA"
  // + sorted extra chunk coords + every byte of each encoded SLNC binary chunk record.
  let prime : UInt64 = 1099511628211UL
  let extra : Array[WorldChunkRecord] = []
  for ch in snap.chunks {
    if !(ch.cx >= 0 &&
      ch.cx < @world.WORLD_CHUNKS_X &&
      ch.cz >= 0 &&
      ch.cz < @world.WORLD_CHUNKS_Z) {
      extra.push(ch)
    }
  }
  extra.sort_by(fn(a, b) { compare_chunk_coords(a.cx, a.cz, b.cx, b.cz) })
  let mut confirm2_h = st.world.world_hash()
  confirm2_h = (confirm2_h ^ 0x534C4E4558545241UL) * prime
  confirm2_h = (confirm2_h ^ extra.length().to_uint64()) * prime
  for ch in extra {
    confirm2_h = (confirm2_h ^ ch.cx.to_int64().reinterpret_as_uint64()) * prime
    confirm2_h = (confirm2_h ^ ch.cz.to_int64().reinterpret_as_uint64()) * prime
    for i = 0; i < ch.bytes.length(); i = i + 1 {
      confirm2_h = (confirm2_h ^ (ch.bytes[i].to_int() & 0xFF).to_uint64()) *
        prime
    }
  }
  assert_eq(expected_hash, confirm2_h)
  assert_eq(engine_world_hash(st), confirm2_h)
  assert_eq(snap.meta.world_hash, confirm2_h.to_string())
  // Verify round-trip export & import under Confirm2's exact world_hash
  let exported = match WorldStoreIdb::export_snapshot_bytes(snap) {
    Ok(e) => e
    Err(_) => fail("expected export_snapshot_bytes to succeed")
  }
  assert_eq(exported.world_hash, confirm2_h.to_string())
  match
    validate_import_backup_bytes(
      selunecraft_idb_schema(),
      exported.encoded,
      @idb.default_max_backup_bytes,
    ) {
    Ok(parsed) =>
      assert_eq(parsed.snapshot.meta.world_hash, confirm2_h.to_string())
    Err(_) => fail("expected Confirm2-hashed backup to pass validation")
  }
}

///|
test "SOL-R2-01 / Fable N-1: legacy v0.2.0 (2aa69a7) seed-42 & seed-7070 snapshots and backups load, migrate hash, and reject tampered hashes" {
  // 1. Seed 42: exact v0.2.0 (2aa69a7) single-pass world_hash MUST equal 15857381855850969916
  //    while current per-chunk-folded hash equals 17823272070858958795.
  let _ = mc_init(42)
  let st42 = get_or_init_state()
  let legacy_h42 = engine_legacy_world_hash(st42).to_string()
  let new_h42 = engine_world_hash(st42).to_string()
  assert_eq(legacy_h42, "15857381855850969916")
  assert_eq(new_h42, "17823272070858958795")
  let snap42_cur = capture_active_world_snapshot(only_changed_chunks=true)
  let snap42_legacy : WorldSnapshot = {
    ..snap42_cur,
    meta: { ..snap42_cur.meta, world_hash: legacy_h42 },
  }
  // Apply legacy-hashed snapshot directly (IDB load path)
  match apply_world_snapshot_to_engine(snap42_legacy) {
    Ok(h) => assert_eq(h.to_string(), new_h42)
    Err(e) => fail("expected legacy v0.2.0 seed-42 snapshot to load: " + e)
  }
  // Export legacy-hashed snapshot (migrates digest to new chunk-folded hash)
  let exp42 = match WorldStoreIdb::export_snapshot_bytes(snap42_legacy) {
    Ok(e) => e
    Err(_) => fail("expected legacy v0.2.0 seed-42 export to succeed")
  }
  assert_eq(exp42.world_hash, new_h42)
  // Build a genuine legacy-hashed backup envelope (meta.world_hash == 15857381855850969916)
  // with a valid IDB envelope SHA-256, and verify parse/import accepts it and migrates meta.world_hash!
  let make_backup_with_hash = fn(h_str : String) -> Bytes {
    let chunks_sha = compute_chunks_sha256(snap42_cur.chunks)
    let m : WorldRecordMeta = {
      ..snap42_cur.meta,
      world_hash: h_str,
      chunks_sha256: chunks_sha,
      chunk_count: snap42_cur.chunks.length(),
    }
    let coords : Array[(Int32, Int32)] = []
    let crecs : Array[@idb.BackupRecord] = []
    for ch in snap42_cur.chunks {
      coords.push((ch.cx, ch.cz))
      crecs.push({
        key: @idb.StringKey(world_chunk_key(m.id, ch.cx, ch.cz)),
        value: @idb.BytesVal(ch.bytes),
      })
    }
    let schema = selunecraft_idb_schema()
    let mrec : @idb.BackupRecord = {
      key: @idb.StringKey(m.id),
      value: @idb.JsonVal(
        encode_world_meta_record_json(
          m,
          snap42_cur.state_json,
          coords,
          schema.version,
        ),
      ),
    }
    let stores : Array[@idb.BackupStoreSnapshot] = [
      { name: IDB_STORE_WORLD_META, records: [mrec] },
      { name: IDB_STORE_WORLD_CHUNKS, records: crecs },
    ]
    match
      @idb.encode_backup_envelope_bounded(
        schema.db_name,
        schema.version,
        @idb.RevisionToken::initial(),
        stores,
        max_bytes=@idb.default_max_backup_bytes,
        max_records=@idb.default_max_backup_records,
      ) {
      Ok(enc) => enc.encoded
      Err(_) => abort("failed to build test backup envelope")
    }
  }
  let legacy_backup_bytes = make_backup_with_hash(legacy_h42)
  match
    validate_import_backup_bytes(
      selunecraft_idb_schema(),
      legacy_backup_bytes,
      @idb.default_max_backup_bytes,
    ) {
    Ok(parsed) => assert_eq(parsed.snapshot.meta.world_hash, new_h42)
    Err(_) => fail("expected legacy v0.2.0 seed-42 backup file to pass import")
  }

  // 2. Seed 7070: verify legacy v0.2.0 snapshot load + transparent migration
  let _ = mc_init(7070)
  let st7070 = get_or_init_state()
  let legacy_h7070 = engine_legacy_world_hash(st7070).to_string()
  let new_h7070 = engine_world_hash(st7070).to_string()
  assert_true(legacy_h7070 != new_h7070)
  let snap7070_cur = capture_active_world_snapshot(only_changed_chunks=true)
  let snap7070_legacy : WorldSnapshot = {
    ..snap7070_cur,
    meta: { ..snap7070_cur.meta, world_hash: legacy_h7070 },
  }
  match apply_world_snapshot_to_engine(snap7070_legacy) {
    Ok(h) => assert_eq(h.to_string(), new_h7070)
    Err(e) => fail("expected legacy v0.2.0 seed-7070 snapshot to load: " + e)
  }

  // 3. Negative control: tampered/corrupted hash MUST STILL BE REJECTED on load, export, AND backup import!
  let tampered_snap : WorldSnapshot = {
    ..snap42_cur,
    meta: { ..snap42_cur.meta, world_hash: "9999999999999999999" },
  }
  assert_true(apply_world_snapshot_to_engine(tampered_snap) is Err(_))
  assert_true(WorldStoreIdb::export_snapshot_bytes(tampered_snap) is Err(_))
  let tampered_backup_bytes = make_backup_with_hash("9999999999999999999")
  assert_true(
    validate_import_backup_bytes(
      selunecraft_idb_schema(),
      tampered_backup_bytes,
      @idb.default_max_backup_bytes,
    )
    is Err(_),
  )
}

///|
test "SOL-R1-04: WorldGenStepper matches World::generate bit-for-bit across all 49 chunks" {
  // Hardcoded golden hashes pinned to pre-stepper Round 4 (`0a8b714`) world generation (`Fable R5-3`).
  let golden : Array[(UInt64, UInt64, UInt64, UInt64, UInt64)] = [
    (
      42UL,
      17823272070858958795UL,
      8893268894880746260UL,
      2350608047263816440UL,
      16501558243623661194UL,
    ),
    (
      7070UL,
      6218239939890473456UL,
      3103851008463734791UL,
      11552375802849424431UL,
      14778673897274639151UL,
    ),
  ]
  for entry in golden {
    let (seed, exp_world_h, exp_c0, exp_c24, exp_c48) = entry
    let full = @world.World::generate(seed)
    assert_eq(full.world_hash(), exp_world_h)
    assert_eq(@world.World::chunk_hash(full.chunks[0]), exp_c0)
    assert_eq(@world.World::chunk_hash(full.chunks[24]), exp_c24)
    assert_eq(@world.World::chunk_hash(full.chunks[48]), exp_c48)
    let stepper = @world.WorldGenStepper::new(seed, compute_light=false)
    let mut steps = 0
    while stepper.step_unit() {
      steps = steps + 1
    }
    assert_true(steps >= 2000)
    let stepped = stepper.into_world()
    assert_eq(stepped.chunks.length(), 49)
    assert_eq(stepped.world_hash(), exp_world_h)
    for c = 0; c < 49; c = c + 1 {
      assert_eq(
        @world.World::chunk_hash(stepped.chunks[c]),
        @world.World::chunk_hash(full.chunks[c]),
      )
    }
  }
}

///|
test "SOL-R1-04: cold-cache resumable baseline, deferred hot-frame metadata/dirty saves, and mid-yield voxel edit + durable commit + exact reload" {
  let port = @idb.MockIndexedDbPort::new()
  let store = open_mock_store_unwrap(port)
  let prev_store = idb_store.val
  let prev_ready = idb_ready.val
  idb_store.val = Some(store)
  idb_ready.val = true

  let raf_queue : Array[() -> Unit] = []
  autosave_yield_hook.val = Some(fn(cb) { raf_queue.push(cb) })

  let _ = mc_init(42)
  let st = get_or_init_state()
  let wid = st.world_id
  // Make a real initial block edit before first save
  let edit0_x = 56
  let edit0_y = 22
  let edit0_z = 60
  assert_true(st.world.set_block(edit0_x, edit0_y, edit0_z, @world.BLOCK_MARBLE))

  // 1. Cold-cache non-incremental save: clear BOTH base caches so WorldGenStepper MUST run incrementally!
  cached_base_world.val = None
  cached_base_world_seed.val = 0UL
  cached_base_blocks.val = None
  cached_base_blocks_seed.val = 0UL
  mc_host_reset_pacing_peaks()

  let mut fseq = 500
  let mut perf_ms = 10000.0
  mc_host_report_frame_dom(fseq, 1.5, perf_ms)

  let cold_outcome : Ref[Result[WorldSaveOutcome, WorldStoreError]?] = {
    val: None,
  }
  save_active_world_async(silent=true, force=true, immediate=false, on_done=fn(
    r,
  ) {
    cold_outcome.val = Some(r)
  })
  // Cold cache MUST yield instead of generating the entire world synchronously on frame 500!
  assert_true(cold_outcome.val is None)
  assert_eq(raf_queue.length(), 1)

  let mut cold_yields = 0
  while !raf_queue.is_empty() && cold_yields < 2000 {
    let cb = raf_queue.remove(0)
    cold_yields = cold_yields + 1
    fseq = fseq + 1
    perf_ms = perf_ms + 16.6
    mc_host_report_frame_dom(fseq, 1.2, perf_ms)
    cb()
  }
  assert_true(cold_yields >= 20)
  let rev1 = match cold_outcome.val {
    Some(Ok(out)) => out.committed_rev
    _ => abort("expected cold-cache resumable save to commit rev 1")
  }
  assert_eq(rev1, 1)
  assert_true(get_cached_base_blocks_fast(42UL) is Some(_))
  assert_true(max_autosave_slice_ms.val <= 8.0)
  assert_true(max_combined_save_dom_ms.val <= 8.0)
  assert_true(autosave_slice_trace.length() >= 20)
  assert_true(frame_dom_samples_hundredths.length() >= 20)

  // 2. Deferred metadata-only save when frame DOM is already hot (7.2 ms + 1.2 ms = 8.4 ms > 8.0 ms)
  fseq = fseq + 1
  perf_ms = perf_ms + 16.6
  mc_host_report_frame_dom(fseq, 7.2, perf_ms)
  let meta_outcome : Ref[Result[WorldSaveOutcome, WorldStoreError]?] = {
    val: None,
  }
  save_active_world_async(silent=true, force=true, immediate=false, on_done=fn(
    r,
  ) {
    meta_outcome.val = Some(r)
  })
  // MUST defer to next rAF frame rather than exceeding 8 ms on the hot frame!
  assert_true(meta_outcome.val is None)
  assert_eq(raf_queue.length(), 1)
  let cb_meta = raf_queue.remove(0)
  fseq = fseq + 1
  perf_ms = perf_ms + 16.6
  mc_host_report_frame_dom(fseq, 0.8, perf_ms)
  cb_meta()
  let rev2 = match meta_outcome.val {
    Some(Ok(out)) => out.committed_rev
    _ => abort("expected deferred metadata save to commit rev 2")
  }
  assert_eq(rev2, 2)
  assert_true(max_combined_save_dom_ms.val <= 8.0)

  // 3. Deferred dirty save when frame DOM is already hot (7.6 ms)
  assert_true(st.world.set_block(55, 22, 60, @world.BLOCK_GLASS))
  fseq = fseq + 1
  perf_ms = perf_ms + 16.6
  mc_host_report_frame_dom(fseq, 7.6, perf_ms)
  let hot_dirty_outcome : Ref[Result[WorldSaveOutcome, WorldStoreError]?] = {
    val: None,
  }
  save_active_world_async(silent=true, force=true, immediate=false, on_done=fn(
    r,
  ) {
    hot_dirty_outcome.val = Some(r)
  })
  assert_true(hot_dirty_outcome.val is None)
  assert_eq(raf_queue.length(), 1)
  while !raf_queue.is_empty() {
    let cb = raf_queue.remove(0)
    fseq = fseq + 1
    perf_ms = perf_ms + 16.6
    mc_host_report_frame_dom(fseq, 0.9, perf_ms)
    cb()
  }
  let rev3 = match hot_dirty_outcome.val {
    Some(Ok(out)) => out.committed_rev
    _ => abort("expected deferred dirty save to commit rev 3")
  }
  assert_eq(rev3, 3)

  // 4. Real mid-yield concurrent voxel edit across an actual rAF yield -> durable commit -> exact reload!
  //    Dirty 25 distinct chunks so incremental prep MUST slice across multiple frames.
  for cz = 0; cz < 5; cz = cz + 1 {
    for cx = 0; cx < 5; cx = cx + 1 {
      let wx = cx * 16 + 4
      let wz = cz * 16 + 4
      assert_true(st.world.set_block(wx, 20, wz, @world.BLOCK_MARBLE))
    }
  }
  fseq = fseq + 1
  perf_ms = perf_ms + 16.6
  mc_host_report_frame_dom(fseq, 5.5, perf_ms)
  let conc_outcome : Ref[Result[WorldSaveOutcome, WorldStoreError]?] = {
    val: None,
  }
  save_active_world_async(silent=true, force=true, immediate=false, on_done=fn(
    r,
  ) {
    conc_outcome.val = Some(r)
  })
  // Prep MUST have yielded mid-scan (some chunks hashed, remaining queued for next rAF)
  assert_true(conc_outcome.val is None)
  assert_eq(raf_queue.length(), 1)

  // Execute a genuine voxel mutation MID-YIELD on chunk 0 (already scanned in slice 1!)
  let mid_x = 2
  let mid_y = 21
  let mid_z = 2
  assert_true(st.world.set_block(mid_x, mid_y, mid_z, @world.BLOCK_LANTERN))

  // Finish the suspended first save across remaining rAF yields
  let mut conc_yields = 0
  while !raf_queue.is_empty() && conc_yields < 200 {
    let cb = raf_queue.remove(0)
    conc_yields = conc_yields + 1
    fseq = fseq + 1
    perf_ms = perf_ms + 16.6
    mc_host_report_frame_dom(fseq, 1.0, perf_ms)
    cb()
  }
  assert_true(conc_yields >= 1)
  let rev4 = match conc_outcome.val {
    Some(Ok(out)) => out.committed_rev
    _ => abort("expected first concurrent save to commit rev 4")
  }
  assert_eq(rev4, 4)
  assert_true(last_autosave_edited_during_prep.val)
  // SOL-R7-02: rev 4 ITSELF MUST be hash-consistent and reloadable BEFORE any follow-up save!
  let loaded4 = match load_world_sync(store, wid) {
    Ok(l) => l
    Err(_) => abort("expected reload of intermediate rev 4 before follow-up save")
  }
  assert_eq(loaded4.snapshot.meta.rev, 4)
  match decode_engine_state_internal(loaded4.snapshot.state_json, Some(loaded4.snapshot.chunks)) {
    Some(st4) => {
      let h4 = engine_world_hash(st4).to_string()
      assert_true(matches_engine_world_hash(st4, loaded4.snapshot.meta.world_hash, h4))
    }
    None => abort("SOL-R7-02: intermediate rev 4 snapshot failed decode")
  }
  // Chunk 0 MUST remain marked uncommitted so the mid-yield edit is NOT lost!
  assert_true(has_uncommitted_dirty_chunks(st))

  // Commit follow-up save that persists the mid-yield edit durably as rev 5
  let followup_outcome : Ref[Result[WorldSaveOutcome, WorldStoreError]?] = {
    val: None,
  }
  save_active_world_async(silent=true, force=true, immediate=false, on_done=fn(
    r,
  ) {
    followup_outcome.val = Some(r)
  })
  while !raf_queue.is_empty() {
    let cb = raf_queue.remove(0)
    fseq = fseq + 1
    perf_ms = perf_ms + 16.6
    mc_host_report_frame_dom(fseq, 1.0, perf_ms)
    cb()
  }
  let rev5 = match followup_outcome.val {
    Some(Ok(out)) => out.committed_rev
    _ => abort("expected follow-up save to commit rev 5")
  }
  assert_eq(rev5, 5)
  let expected_final_hash = engine_world_hash(st).to_string()
  assert_true(!has_uncommitted_dirty_chunks(st))

  // Wipe live engine state to a completely different seed, then reload from IDB store & verify exact voxel + hash!
  let _ = mc_init(7070)
  let loaded = match load_world_sync(store, wid) {
    Ok(l) => l
    Err(_) => abort("expected reload of saved world from mock store")
  }
  assert_eq(loaded.snapshot.meta.rev, 5)
  assert_eq(loaded.snapshot.meta.world_hash, expected_final_hash)
  match apply_world_snapshot_to_engine(loaded.snapshot) {
    Ok(h) => assert_eq(h.to_string(), expected_final_hash)
    Err(e) => fail("failed to apply reloaded snapshot: " + e)
  }
  let reloaded = get_or_init_state()
  assert_eq(reloaded.world.get_block(edit0_x, edit0_y, edit0_z), @world.BLOCK_MARBLE)
  assert_eq(reloaded.world.get_block(55, 22, 60), @world.BLOCK_GLASS)
  assert_eq(reloaded.world.get_block(mid_x, mid_y, mid_z), @world.BLOCK_LANTERN)

  // Clean up test hooks & store refs
  autosave_yield_hook.val = None
  idb_store.val = prev_store
  idb_ready.val = prev_ready
}

///|
test "SOL-R7-02: mid-chunk-slice prefix voxel edit produces hash-consistent reloadable rev 1 without follow-up save" {
  let port = @idb.MockIndexedDbPort::new()
  let store = open_mock_store_unwrap(port)
  let prev_store = idb_store.val
  let prev_ready = idb_ready.val
  idb_store.val = Some(store)
  idb_ready.val = true

  let raf_queue : Array[() -> Unit] = []
  autosave_yield_hook.val = Some(fn(cb) { raf_queue.push(cb) })

  let _ = mc_init(42)
  let st = get_or_init_state()
  let wid = st.world_id
  // Seed an initial edit in chunk (0, 0) outside the first 1,024-voxel slice (`lidx = (20<<8)|(4<<4)|4 = 5188`)
  assert_true(st.world.set_block(4, 20, 4, @world.BLOCK_MARBLE))
  // Ensure base world is cached so slice 0 immediately starts hashing chunk (0, 0) voxels [0..1024)
  let _ = get_base_world_readonly(42UL)
  mc_host_reset_pacing_peaks()

  let mut fseq = 800
  let mut perf_ms = 20000.0
  // Charge 6.5 ms DOM on every frame so chunk (0, 0) hashes strictly 1,024 voxels per slice and yields!
  mc_host_report_frame_dom(fseq, 6.5, perf_ms)

  let rev1_outcome : Ref[Result[WorldSaveOutcome, WorldStoreError]?] = {
    val: None,
  }
  save_active_world_async(silent=true, force=true, immediate=false, on_done=fn(
    r,
  ) {
    rev1_outcome.val = Some(r)
  })
  // First yield MUST occur after hashing only a prefix of chunk (0, 0)
  assert_true(rev1_outcome.val is None)
  assert_eq(raf_queue.length(), 1)

  // Step 2 more slices (still strictly inside chunk (0, 0), < 12 slices), then mutate voxel (1, 2, 1)
  // whose local index `(2 << 8) | (1 << 4) | 1 = 529` is strictly INSIDE the already-hashed [0..1024) prefix!
  for _s = 0; _s < 2; _s = _s + 1 {
    let cb = raf_queue.remove(0)
    fseq = fseq + 1
    perf_ms = perf_ms + 16.6
    mc_host_report_frame_dom(fseq, 6.5, perf_ms)
    cb()
  }
  assert_true(rev1_outcome.val is None)
  let prev_blk = st.world.get_block(1, 2, 1)
  let target_blk = if prev_blk == @world.BLOCK_LANTERN {
    @world.BLOCK_STONE
  } else {
    @world.BLOCK_LANTERN
  }
  assert_true(st.world.set_block(1, 2, 1, target_blk))

  // Drain ONLY until rev 1 commits; simulate immediate tab close (NO follow-up rev 2)!
  let mut yields = 0
  while rev1_outcome.val is None && !raf_queue.is_empty() && yields < 5000 {
    let cb = raf_queue.remove(0)
    yields = yields + 1
    fseq = fseq + 1
    perf_ms = perf_ms + 16.6
    mc_host_report_frame_dom(fseq, 6.5, perf_ms)
    cb()
  }
  // Drop any queued follow-up autosave callbacks to simulate browser tab crash right after rev 1 commits!
  raf_queue.clear()
  let committed_rev1 = match rev1_outcome.val {
    Some(Ok(out)) => out.committed_rev
    _ => abort("SOL-R7-02: expected first revision commit to succeed")
  }
  assert_eq(committed_rev1, 1)

  // Wipe live state to a different seed and reload rev 1 directly from IDB store!
  let _ = mc_init(7070)
  let loaded1 = match load_world_sync(store, wid) {
    Ok(l) => l
    Err(_) => abort("SOL-R7-02: expected rev 1 load from mock store to succeed")
  }
  assert_eq(loaded1.snapshot.meta.rev, 1)
  match apply_world_snapshot_to_engine(loaded1.snapshot) {
    Ok(h) => assert_eq(h.to_string(), loaded1.snapshot.meta.world_hash)
    Err(e) => fail("SOL-R7-02: rev 1 failed hash validation on reload: " + e)
  }
  let reloaded = get_or_init_state()
  assert_eq(reloaded.world.get_block(4, 20, 4), @world.BLOCK_MARBLE)
  assert_eq(reloaded.world.get_block(1, 2, 1), target_blk)

  // Clean up test hooks & store refs
  autosave_yield_hook.val = None
  idb_store.val = prev_store
  idb_ready.val = prev_ready
}
