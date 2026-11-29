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
