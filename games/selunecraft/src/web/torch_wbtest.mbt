///|
test "mc_place uses the targeted torch face and consumes items only on success" {
  ignore(mc_new_world(0, 42, 0, 0))
  let st = get_or_init_state()
  let w = st.world
  let p = st.player
  p.x = 24.5
  p.y = 42.5 - @physics.PLAYER_EYE_HEIGHT
  p.z = 22.5
  p.yaw = 0.0
  p.pitch = 0.0
  st.inv.slots[0] = Stack(Torch, 3, 0)
  let initial_torches = st.inv.total_count(Torch)
  assert_eq(mc_set_slot(0), @world.BLOCK_TORCH)
  assert_true(w.set_block(24, 42, 26, @world.BLOCK_STONE))
  assert_true(w.set_block(24, 42, 25, @world.BLOCK_WATER))
  assert_eq(mc_place(), 0)
  assert_eq(st.inv.total_count(Torch), initial_torches)
  assert_eq(p.blocks_placed, 0)

  assert_true(w.set_block(24, 42, 25, @world.BLOCK_AIR))
  assert_eq(mc_place(), @world.BLOCK_TORCH)
  let wall_meta = w.get_meta(24, 42, 25)
  assert_eq(@world.torch_support_offset(wall_meta), Some((0, 0, 1)))
  assert_eq(st.inv.total_count(Torch), initial_torches - 1)
  assert_eq(p.blocks_placed, 1)

  assert_true(w.set_block_with_meta(30, 42, 25, @world.BLOCK_TORCH, 48))
  let saved = mc_save()
  assert_true(mc_load(saved) != 0)
  let loaded = get_or_init_state().world
  assert_eq(loaded.get_meta(24, 42, 25), wall_meta)
  assert_eq(loaded.get_block_light(24, 42, 25), 14)
  assert_eq(loaded.get_meta(30, 42, 25), 48)
  assert_eq(@world.torch_support_offset(48), None)
  assert_eq(loaded.get_block_light(30, 42, 25), 14)
}

///|
test "mining torch support drops each attachment and preserves adjacent light sources" {
  ignore(mc_new_world(0, 42, 0, 0))
  let st = get_or_init_state()
  let w = st.world
  let p = st.player
  p.x = 24.5
  p.y = 40.0
  p.z = 29.5
  p.yaw = @math.PI
  p.pitch = 0.0
  assert_true(w.set_block(24, 39, 29, @world.BLOCK_STONE))
  assert_true(w.set_block(24, 41, 26, @world.BLOCK_STONE))
  assert_true(w.place_torch(24, 41, 25, 24, 41, 26))
  assert_true(w.place_torch(24, 42, 26, 24, 41, 26))
  assert_true(w.set_block(26, 41, 26, @world.BLOCK_LANTERN))
  st.inv.slots[0] = Stack(MoonsteelPickaxe, 1, 50)
  ignore(mc_set_slot(0))
  assert_eq(mc_break(), @world.BLOCK_STONE)
  for _ in 0..<20 {
    ignore(mc_step(0.1, 0.0, 0.0, 0.0, @math.PI, 0.0, false, false, 0.0, 0))
    if p.blocks_broken > 0 {
      break
    }
  }
  assert_eq(p.blocks_broken, 1)
  assert_eq(w.get_block(24, 41, 26), @world.BLOCK_AIR)
  assert_eq(w.get_block(24, 41, 25), @world.BLOCK_AIR)
  assert_eq(w.get_block(24, 42, 26), @world.BLOCK_AIR)
  assert_eq(w.get_block(26, 41, 26), @world.BLOCK_LANTERN)
  assert_eq(w.get_block_light(26, 41, 26), 15)
  assert_eq(w.get_block_light(24, 41, 25), 12)
  assert_eq(st.entities.world_item_count(Torch), 2)
  assert_eq(st.entities.world_item_count(Cobblestone), 1)
}

///|
test "container capacity check reserves space for attached torch loot" {
  ignore(mc_new_world(0, 42, 0, 0))
  let st = get_or_init_state()
  assert_true(st.world.set_block(24, 42, 26, @world.BLOCK_CHEST))
  assert_true(st.world.place_torch(24, 43, 26, 24, 42, 26))
  for i in 0..<@survival.INVENTORY_SLOTS {
    st.inv.slots[i] = Stack(Cobblestone, 64, 0)
  }
  for _ in 1..<@entities.MAX_ITEMS {
    assert_true(
      st.entities.spawn_item({
        item: Dirt,
        count: 64,
        durability: 0,
        x: 90.5,
        y: 31.5,
        z: 90.5,
      }) >=
      0,
    )
  }
  assert_false(can_break_container_safely(st, @world.BLOCK_CHEST, 24, 42, 26))
  st.inv.slots[0] = Empty
  assert_true(can_break_container_safely(st, @world.BLOCK_CHEST, 24, 42, 26))
}
