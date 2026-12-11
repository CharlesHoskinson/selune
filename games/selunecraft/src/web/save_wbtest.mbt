///|
/// White-box tests for deterministic `selunecraft-save/2` persistence (`SC2-014`).

///|
test "fresh world saves as selunecraft-save/2 in under 2 KiB with empty voxel_delta" {
  ignore(mc_new_world(0, 20261128, 0, 0))
  let raw = mc_save()
  assert_true(raw.length() < 2048)
  let obj = parse_obj(raw)
  match obj.get("schema") {
    Some(String(s)) => assert_eq(s, "selunecraft-save/2")
    _ => abort("missing schema")
  }
  match obj.get("seed") {
    Some(String(s)) => assert_eq(s, "20261128")
    _ => abort("missing decimal string seed")
  }
  match obj.get("voxel_delta") {
    Some(Array(xs)) => assert_eq(xs.length(), 0)
    _ => abort("expected empty voxel_delta on fresh world")
  }
}

///|
test "mc_load rejects wrong schemas and invalid JSON" {
  assert_eq(mc_load("not json"), 0)
  assert_eq(mc_load("{\"schema\":\"selunecraft-save/1\",\"seed\":\"42\"}"), 0)
  assert_eq(mc_load("{\"seed\":\"42\"}"), 0)
}

///|
test "save/load round-trip preserves sorted voxel_delta, identical world_hash, inventory, chests, furnaces & entities" {
  ignore(mc_new_world(0, 20261128, 0, 1))
  let st = get_or_init_state()
  st.sky.tod = 0.625
  st.sky.lunar_phase = 4
  st.vitals.health = 14
  st.vitals.hunger = 11
  st.vitals.oxygen = 7
  st.inv.slots[0] = Stack(StonePickaxe, 1, 131)
  st.inv.slots[4] = Stack(Coal, 18, 0)

  // Out-of-order voxel edits at indices 900, 12, and 450 + a door with meta
  let (x1, y1, z1) = @world.unpack_voxel_index(900)
  let (x2, y2, z2) = @world.unpack_voxel_index(12)
  let (x3, y3, z3) = @world.unpack_voxel_index(450)
  let _ = st.world.set_block(x1, y1, z1, @world.BLOCK_MARBLE)
  let _ = st.world.set_block(x2, y2, z2, @world.BLOCK_STONE)
  let _ = st.world.set_block(x3, y3, z3, @world.BLOCK_LANTERN)
  // Chest and Furnace state
  let cpos : @survival.BlockPos = { x: 40, y: 20, z: 41 }
  let chest = st.chests.get_or_create(cpos)
  chest.slots[0] = Stack(RawIron, 12, 0)
  let fpos : @survival.BlockPos = { x: 42, y: 20, z: 41 }
  let furn = st.furnaces.get_or_create(fpos)
  furn.input = Stack(RawIron, 5, 0)
  furn.fuel = Stack(Coal, 2, 0)
  furn.burn_left_ms = 55000
  furn.progress_ms = 3200
  furn.state = Burning
  // Clear auto-spawned mobs and spawn 1 known Glow-Sheep
  for i in 0..<@entities.MAX_MOBS {
    st.entities.mobs[i] = None
  }
  st.entities.mob_count = 0
  let _ = st.entities.spawn_mob(GlowSheep, 60.2, 19.0, 58.7, health=6)

  let hash_before = st.world.world_hash()
  let saved = mc_save()
  let obj = parse_obj(saved)

  // Verify voxel_delta is strictly sorted ascending by index!
  match obj.get("voxel_delta") {
    Some(Array(deltas)) => {
      assert_true(deltas.length() >= 3)
      let mut prev_idx = -1
      for d in deltas {
        match d {
          Array(triple) =>
            match triple[0] {
              Number(n, ..) => {
                let idx = n.to_int()
                assert_true(idx > prev_idx)
                prev_idx = idx
              }
              _ => abort("invalid delta index")
            }
          _ => abort("invalid delta entry")
        }
      }
    }
    _ => abort("missing voxel_delta")
  }

  // Overwrite live state with a different world, then load saved JSON
  ignore(mc_new_world(0, 999, 1, 0))
  let loaded_hash_lo = mc_load(saved)
  assert_true(loaded_hash_lo != 0)
  let st2 = get_or_init_state()
  assert_eq(st2.world.world_hash(), hash_before)
  assert_eq(st2.sky.lunar_phase, 4)
  assert_true((st2.sky.tod - 0.625).abs() < 0.01)
  assert_eq(st2.vitals.health, 14)
  assert_eq(st2.vitals.hunger, 11)
  assert_eq(st2.vitals.oxygen, 7)
  assert_eq(st2.difficulty, Astral)
  assert_eq(st2.inv.slots[0], Stack(StonePickaxe, 1, 131))
  assert_eq(st2.inv.slots[4], Stack(Coal, 18, 0))
  assert_eq(st2.chests.get_or_create(cpos).slots[0], Stack(RawIron, 12, 0))
  let furn2 = st2.furnaces.get_or_create(fpos)
  assert_eq(furn2.input, Stack(RawIron, 5, 0))
  assert_eq(furn2.burn_left_ms, 55000)
  assert_eq(furn2.progress_ms, 3200)
  assert_eq(furn2.state, Burning)
  assert_eq(st2.entities.mob_count, 1)
}

///|
test "P0-1, P1-1, P1-2 & P2-7: mc_load rejects out-of-range coords, illegal stacks, invalid containers, and overflowing u64 seeds" {
  ignore(mc_new_world(0, 42, 0, 0))
  let before_save = mc_save()

  // P0-1: out-of-range player position (would previously hang collision detection)
  assert_eq(
    mc_load(
      "{\"schema\":\"selunecraft-save/2\",\"seed\":\"42\",\"player\":{\"x\":1e20,\"y\":20,\"z\":56.5}}",
    ),
    0,
  )
  assert_eq(
    mc_load(
      "{\"schema\":\"selunecraft-save/2\",\"seed\":\"42\",\"player\":{\"x\":56.5,\"y\":999,\"z\":56.5}}",
    ),
    0,
  )
  // P0-1: out-of-range mob position
  assert_eq(
    mc_load(
      "{\"schema\":\"selunecraft-save/2\",\"seed\":\"42\",\"entities\":[[\"glow_sheep\",1e18,20,56.5,8]]}",
    ),
    0,
  )

  // P1-1: oversized count (Int32 max) and illegal durability rejected before publishing
  assert_eq(
    mc_load(
      "{\"schema\":\"selunecraft-save/2\",\"seed\":\"42\",\"inventory\":[[0,\"cobblestone\",2147483647,0]]}",
    ),
    0,
  )
  assert_eq(
    mc_load(
      "{\"schema\":\"selunecraft-save/2\",\"seed\":\"42\",\"inventory\":[[0,\"stone_pickaxe\",2,100]]}",
    ),
    0,
  )
  assert_eq(
    mc_load(
      "{\"schema\":\"selunecraft-save/2\",\"seed\":\"42\",\"inventory\":[[0,\"stone_pickaxe\",1,999]]}",
    ),
    0,
  )
  assert_eq(
    mc_load(
      "{\"schema\":\"selunecraft-save/2\",\"seed\":\"42\",\"inventory\":[[0,\"dirt\",5,12]]}",
    ),
    0,
  )

  // P1-2: out-of-bounds, bedrock, or overlapping chest/furnace records rejected
  assert_eq(
    mc_load(
      "{\"schema\":\"selunecraft-save/2\",\"seed\":\"42\",\"containers\":[[[999,20,41],[[0,\"coal\",1,0]]]]}",
    ),
    0,
  )
  assert_eq(
    mc_load(
      "{\"schema\":\"selunecraft-save/2\",\"seed\":\"42\",\"containers\":[[[40,0,41],[[0,\"coal\",1,0]]]]}",
    ),
    0,
  )
  assert_eq(
    mc_load(
      "{\"schema\":\"selunecraft-save/2\",\"seed\":\"42\",\"containers\":[[[40,20,41],[[0,\"coal\",1,0]]]],\"furnaces\":[[[40,20,41],{\"input\":null,\"fuel\":null,\"output\":null,\"burn_left_ms\":0,\"progress_ms\":0}]]}",
    ),
    0,
  )

  // P2-7: overflowing decimal UInt64 seed rejected, while max UInt64 accepted!
  assert_eq(
    mc_load(
      "{\"schema\":\"selunecraft-save/2\",\"seed\":\"18446744073709551616\"}",
    ),
    0,
  )
  assert_eq(
    mc_load(
      "{\"schema\":\"selunecraft-save/2\",\"seed\":\"99999999999999999999999\"}",
    ),
    0,
  )
  // Live state must remain completely untouched by all failed loads!
  assert_eq(mc_save(), before_save)

  // Exact UInt64 max seed ("18446744073709551615") loads cleanly!
  assert_true(
    mc_load(
      "{\"schema\":\"selunecraft-save/2\",\"seed\":\"18446744073709551615\"}",
    ) !=
    0,
  )
}

///|
test "P0-2: save/load preserves cursor, craft_grid, dropped_items, falling_blocks & resumes pending water/sand updates" {
  ignore(mc_new_world(0, 20261128, 0, 0))
  let st = get_or_init_state()
  st.inv.cursor = Stack(MoonsteelIngot, 7, 0)
  st.inv.craft_grid[0] = Stack(Wood, 3, 0)
  st.inv.craft_grid[3] = Stack(Stick, 5, 0)
  let _ = st.entities.restore_item(RawIron, 9, 0, 58.5, 22.0, 58.5, 1250)
  // Prepare an air column for a falling sand block AND a pending unsupported sand block
  let _ = st.world.set_block(72, 24, 72, @world.BLOCK_STONE)
  for y in 25..<=30 {
    let _ = st.world.set_block(72, y, 72, @world.BLOCK_AIR)
  }
  assert_true(
    st.entities.restore_falling_block(@world.BLOCK_SAND, 0, 72, 28, 72, 20),
  )
  // Also place a water source on a flat stone shelf (74, 30, 74) with Air next to it at (75, 30, 74)
  let _ = st.world.set_block(74, 29, 74, @world.BLOCK_STONE)
  let _ = st.world.set_block(75, 29, 74, @world.BLOCK_STONE)
  let _ = st.world.set_block(74, 30, 74, @world.BLOCK_WATER)
  let _ = st.world.set_block(75, 30, 74, @world.BLOCK_AIR)

  let saved = mc_save()
  ignore(mc_new_world(0, 123, 1, 0))
  assert_true(mc_load(saved) != 0)
  let st2 = get_or_init_state()
  assert_eq(st2.inv.cursor, Stack(MoonsteelIngot, 7, 0))
  assert_eq(st2.inv.craft_grid[0], Stack(Wood, 3, 0))
  assert_eq(st2.inv.craft_grid[3], Stack(Stick, 5, 0))
  assert_eq(st2.entities.world_item_count(RawIron), 9)
  assert_eq(st2.entities.falling_count, 1)
  assert_eq(st2.entities.falling[0].unwrap().y, 28)
  assert_eq(st2.entities.falling[0].unwrap().tick_acc_ms, 20)
  // Water at (74, 30, 74) was deterministically re-scheduled on load and spreads on step!
  assert_true(st2.world.pending_update_count() > 0)
  let _ = st2.world.step_block_updates()
  assert_eq(st2.world.get_block(75, 30, 74), @world.BLOCK_WATER)
}

///|
test "SCJ-002 binary chunk codec validates framing and preserves full Survival Depth world_hash & state" {
  ignore(mc_new_world(0, 20261128, 0, 1))
  let st = get_or_init_state()
  st.world_id = "w-binary-codec-1"
  st.world_name = "Binary Codec Citadel"
  st.save_rev = 7
  st.sky.tod = 0.42
  st.sky.lunar_phase = 5
  st.vitals.health = 16
  st.vitals.hunger = 13
  st.vitals.oxygen = 9
  st.inv.slots[0] = Stack(IronPickaxe, 1, 180)
  st.inv.slots[2] = Stack(MoonsteelIngot, 11, 0)
  st.inv.cursor = Stack(Torch, 4, 0)
  st.inv.craft_grid[1] = Stack(Planks, 6, 0)
  let _ = st.world.set_block(20, 22, 20, @world.BLOCK_MARBLE)
  let _ = st.world.set_block(74, 29, 74, @world.BLOCK_STONE)
  let _ = st.world.set_block(75, 29, 74, @world.BLOCK_STONE)
  let _ = st.world.set_block(74, 30, 74, @world.BLOCK_WATER)
  let _ = st.world.set_block(75, 30, 74, @world.BLOCK_AIR)
  let cpos : @survival.BlockPos = { x: 40, y: 20, z: 41 }
  st.chests.get_or_create(cpos).slots[1] = Stack(TearsShard, 7, 0)
  let fpos : @survival.BlockPos = { x: 42, y: 20, z: 41 }
  let furn = st.furnaces.get_or_create(fpos)
  furn.input = Stack(RawIron, 3, 0)
  furn.fuel = Stack(Coal, 1, 0)
  furn.burn_left_ms = 24000
  furn.progress_ms = 4100
  furn.alloy_primed = true
  furn.state = Burning
  st.outposts.push({ name: "North Beacon", x: 30, y: 20, z: 30 })
  st.discoveries_claimed = 5
  st.shrine_workshop_restored = true
  let hash_before = st.world.world_hash()

  let snap = capture_active_world_snapshot(only_changed_chunks=true)
  assert_true(snap.chunks.length() >= 2)
  assert_eq(snap.meta.world_hash, hash_before.to_string())
  for ch in snap.chunks {
    assert_eq(ch.bytes.length(), WORLD_CHUNK_BINARY_BYTES)
    assert_true(validate_chunk_binary(ch.bytes) is Ok(_))
  }

  // Corrupt chunk rejections (length, magic, version, invalid block ID > MAX_BLOCK_ID)
  assert_true(validate_chunk_binary(Bytes::from_array([b'S', b'L'])) is Err(_))
  let bad_magic = FixedArray::make(WORLD_CHUNK_BINARY_BYTES, b'\x00')
  bad_magic[0] = b'X'
  assert_true(validate_chunk_binary(Bytes::from_array(bad_magic)) is Err(_))
  let bad_block_arr = FixedArray::make(@world.CHUNK_VOXEL_COUNT, b'\x00')
  let empty_meta = FixedArray::make(@world.CHUNK_VOXEL_COUNT, b'\x00')
  bad_block_arr[10] = (@world.MAX_BLOCK_ID + 1).to_byte()
  assert_true(encode_raw_chunk_binary(bad_block_arr, empty_meta) is Err(_))

  // Overwrite engine with another world, then apply binary snapshot
  ignore(mc_new_world(0, 777, 1, 0))
  let applied = apply_world_snapshot_to_engine(snap)
  assert_eq(applied, Ok(hash_before))
  let st2 = get_or_init_state()
  assert_eq(st2.world.world_hash(), hash_before)
  assert_eq(st2.world_id, "w-binary-codec-1")
  assert_eq(st2.world_name, "Binary Codec Citadel")
  assert_eq(st2.save_rev, 7)
  assert_eq(st2.vitals.health, 16)
  assert_eq(st2.inv.slots[0], Stack(IronPickaxe, 1, 180))
  assert_eq(st2.inv.cursor, Stack(Torch, 4, 0))
  assert_eq(st2.chests.get_or_create(cpos).slots[1], Stack(TearsShard, 7, 0))
  assert_eq(st2.furnaces.get_or_create(fpos).alloy_primed, true)
  assert_eq(st2.discoveries_claimed, 5)
  assert_eq(st2.shrine_workshop_restored, true)
  assert_eq(st2.outposts.length(), 1)
  assert_eq(st2.world.get_block(20, 22, 20), @world.BLOCK_MARBLE)
  // Water update deterministically rescheduled on binary chunk load (`P0-2`)
  assert_true(st2.world.pending_update_count() > 0)
  let _ = st2.world.step_block_updates()
  assert_eq(st2.world.get_block(75, 30, 74), @world.BLOCK_WATER)

  // Tampered world_hash rejected without mutating live engine state
  let hash_after_step = st2.world.world_hash()
  let tampered : WorldSnapshot = {
    ..snap,
    meta: { ..snap.meta, world_hash: "123456789" },
  }
  assert_true(apply_world_snapshot_to_engine(tampered) is Err(_))
  assert_eq(get_or_init_state().world.world_hash(), hash_after_step)
}

///|
test "RC10-SAVE-001: v3_mode far coords & 64-bit v3_chests round-trip while rejecting malformed saves" {
  // 1. Default v2 save omits v3_mode and v3_chests and rejects far coordinates
  let _ = mc_init(42)
  let v2_json = mc_save()
  assert_false(v2_json.contains("\"v3_mode\""))
  assert_false(v2_json.contains("\"v3_chests\""))
  assert_false(is_valid_save_coord(1608.5, 26.0, 1604.25, v3_mode=false))
  assert_true(is_valid_save_coord(1608.5, 26.0, 1604.25, v3_mode=true))
  assert_false(is_valid_save_coord(0.0 / 0.0, 26.0, 1604.25, v3_mode=true))
  assert_false(is_valid_save_coord(1.0 / 0.0, 26.0, 1604.25, v3_mode=true))
  assert_false(is_valid_save_coord(1608.5, 9999.0, 1604.25, v3_mode=true))

  // 2. v3 save with chunk (100, 100) player + dropped item + 64-bit v3_chests round-trips cleanly
  let st = get_or_init_state()
  st.v3_mode_enabled = true
  st.player.x = 1608.5
  st.player.y = 26.0
  st.player.z = 1604.25
  let _ = st.entities.restore_item(
    Cobblestone,
    4,
    0,
    1609.0,
    26.5,
    1604.5,
    100,
    pickup_delay_ms=0,
  )
  let cpos : V3BlockPos = { x: 2147483656L, y: 24, z: -1600L }
  let cont = @survival.Container::new()
  cont.slots[3] = Stack(TearsShard, 9, 0)
  st.v3_chests[cpos] = cont

  let v3_json = mc_save()
  assert_true(v3_json.contains("\"v3_mode\":true"))
  assert_true(v3_json.contains("\"v3_chests\":["))
  assert_true(v3_json.contains("\"2147483656\""))

  // Reset engine to a different world, then load v3 save
  let _ = mc_init(99)
  assert_false(get_or_init_state().v3_mode_enabled)
  assert_true(mc_load(v3_json) != 0)
  let loaded = get_or_init_state()
  assert_true(loaded.v3_mode_enabled)
  assert_true((loaded.player.x - 1608.5).abs() < 0.01)
  assert_true((loaded.player.y - 26.0).abs() < 0.01)
  assert_true((loaded.player.z - 1604.25).abs() < 0.01)
  assert_eq(loaded.entities.item_count, 1)
  match loaded.v3_chests.get(cpos) {
    Some(c) => assert_eq(c.slots[3], Stack(TearsShard, 9, 0))
    None => abort("expected 64-bit v3 chest to persist across save/load")
  }
}
