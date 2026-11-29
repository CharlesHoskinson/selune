///|
test "Gear models use independent tool shapes and tier colors" {
  assert_eq(gear_id(WoodPickaxe), 1)
  assert_eq(gear_id(StoneAxe), 6)
  assert_eq(gear_id(MoonsteelShovel), 11)
  assert_eq(gear_id(SilverfireSword), 16)
  assert_eq(gear_id(Torch), GEAR_TORCH)
  assert_eq(gear_id(Moonberry), GEAR_MOONBERRY)
  assert_eq(gear_id(Cobblestone), 0)
  for id in 1..<=GEAR_GLOVE {
    let mesh = mc_gear_mesh(id)
    assert_true(mesh.length() > 36 * 6)
    assert_eq(mesh.length() % 18, 0)
  }
  let pick = mc_gear_mesh(1)
  let axe = mc_gear_mesh(2)
  let silver_pick = mc_gear_mesh(13)
  assert_true(pick.length() != axe.length())
  assert_eq(pick.length(), silver_pick.length())
  let mut colored_differently = false
  for i in 0..<pick.length() {
    if i % 6 < 3 {
      assert_eq(pick.get(i), silver_pick.get(i))
    } else if pick.get(i) != silver_pick.get(i) {
      colored_differently = true
    }
  }
  assert_true(colored_differently)
  assert_eq(mc_gear_mesh(0).length(), 0)
}

///|
test "Gear actions return to the idle grip and use different poses" {
  let rest = mc_gear_mvp_mat4(12, 1.6, 0.0, 0.0, 0.0, 0.0, 5.0, 0)
  let slash = mc_gear_mvp_mat4(12, 1.6, 0.0, 0.0, 0.5, 0.0, 5.0, 1)
  let mine = mc_gear_mvp_mat4(12, 1.6, 0.0, 0.0, 0.5, 0.0, 5.0, 2)
  let use_pose = mc_gear_mvp_mat4(12, 1.6, 0.0, 0.0, 0.5, 0.0, 5.0, 3)
  assert_eq(rest.length(), 16)
  assert_true(slash.get(12) < mine.get(12))
  assert_true(mine.get(13) < rest.get(13))
  assert_true(use_pose.get(13) > rest.get(13))
  for action in 1..<=3 {
    let end = mc_gear_mvp_mat4(12, 1.6, 0.0, 0.0, 1.0, 0.0, 5.0, action)
    for i in 0..<16 {
      assert_eq(end.get(i), rest.get(i))
    }
  }
}

///|
test "Gear rendering reads the live slot and splits real drops by model" {
  let _ = mc_new_world(0, 42, 0, 0)
  let st = get_or_init_state()
  st.inv.slots[0] = Stack(MoonsteelSword, 1, 213)
  st.inv.slots[1] = Stack(StoneAxe, 1, 84)
  st.inv.slots[2] = Stack(Cobblestone, 2, 0)
  let _ = mc_set_slot(0)
  assert_eq(mc_held_gear_id(), 12)
  assert_eq(mc_drop_selected(false), 1)
  assert_eq(mc_held_gear_id(), 0)
  let _ = mc_set_slot(1)
  assert_eq(mc_held_gear_id(), 6)
  assert_eq(mc_drop_selected(false), 1)
  let _ = mc_set_slot(2)
  assert_eq(mc_held_gear_id(), 0)
  assert_eq(mc_drop_selected(false), 1)
  mc_pack_entities(0.0)
  assert_eq(mc_gear_instances(12).length(), 5)
  assert_eq(mc_gear_instances(6).length(), 5)
  assert_eq(mc_gear_instances(1).length(), 0)
  assert_eq(mc_entity_buf(1).length(), 6)
  let before = mc_gear_instances(12).get(4)
  mc_pack_entities(1.0)
  assert_true(mc_gear_instances(12).get(4) > before)
  let _ = mc_new_world(0, 42, 0, 0)
  mc_pack_entities(1.0)
  assert_eq(mc_gear_instances(12).length(), 0)
  assert_eq(mc_gear_instances(6).length(), 0)
}

///|
test "Manual drops avoid walls and keep the pickup delay across saves" {
  let _ = mc_new_world(0, 42, 0, 0)
  let st = get_or_init_state()
  st.player.yaw = 0.0
  st.inv.slots[0] = Stack(MoonsteelSword, 1, 213)
  let block_x = @math.floor(st.player.x).to_int()
  let block_y = @math.floor(st.player.y + 1.1).to_int()
  let wall_z = @math.floor(st.player.z).to_int() + 1
  let _ = st.world.set_block(block_x, block_y, wall_z, @world.BLOCK_STONE)
  let _ = mc_set_slot(0)
  assert_eq(mc_drop_selected(false), 1)
  let drop = st.entities.items[0].unwrap()
  assert_true(drop.z < wall_z.to_double())
  assert_eq(drop.pickup_delay_ms, @entities.MANUAL_DROP_PICKUP_DELAY_MS)
  assert_eq(mc_held_gear_id(), 0)
  let _ = mc_step(0.05, 0.0, 0.0, 0.0, 0.0, 0.0, false, false, 0.0, 0)
  assert_eq(drop.pickup_delay_ms, @entities.MANUAL_DROP_PICKUP_DELAY_MS - 50)
  assert_eq(st.entities.world_item_count(MoonsteelSword), 1)
  let saved = mc_save()
  assert_true(mc_load(saved) != 0)
  let loaded = get_or_init_state()
  let restored = loaded.entities.items[0].unwrap()
  assert_eq(restored.pickup_delay_ms, drop.pickup_delay_ms)
  assert_eq(restored.durability, 213)
  assert_eq(loaded.entities.world_item_count(MoonsteelSword), 1)
  for _ in 0..<24 {
    let _ = mc_step(0.05, 0.0, 0.0, 0.0, 0.0, 0.0, false, false, 0.0, 0)
  }
  assert_eq(loaded.entities.world_item_count(MoonsteelSword), 0)
  assert_eq(loaded.inv.slots[0], Stack(MoonsteelSword, 1, 213))
}
