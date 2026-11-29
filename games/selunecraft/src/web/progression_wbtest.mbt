///|
fn select_prospector_fixture(x : Int32, y : Int32, z : Int32) -> Unit {
  let player = get_or_init_state().player
  player.x = x.to_double() + 0.5
  player.y = y.to_double()
  player.z = z.to_double() - 1.5
  player.yaw = 0.0
  player.pitch = -0.46
}

///|
fn current_prospector_stage() -> String {
  let hud = parse_obj(serialize_hud(get_or_init_state()))
  match hud.get("progression") {
    Some(Object(progress)) =>
      match progress.get("stage") {
        Some(String(stage)) => stage
        _ => abort("missing progress stage")
      }
    _ => abort("missing prospector journey")
  }
}

///|
fn prospector_inventory_slot(item : @survival.ItemId) -> Int32 {
  for i, slot in get_or_init_state().inv.slots {
    if slot is Stack(actual, _, _) && actual == item {
      return i
    }
  }
  abort("missing item " + item.to_key())
}

///|
test "prospector journey uses survival chest, smelting, recipe and mining and survives save and load" {
  ignore(mc_new_world_with_journey(0, 42, 0, 0))
  let initial = get_or_init_state()
  guard initial.prospector_journey is Some(journey) else {
    abort("missing seed 42 camp")
  }
  let cache = journey.cache()
  assert_eq(current_prospector_stage(), "supplies")
  assert_eq(initial.inv.total_count(RawMoonsteel), 0)
  select_prospector_fixture(cache.x, cache.y, cache.z)
  assert_eq(mc_use(), @world.BLOCK_CHEST)
  for slot in 0..<4 {
    assert_eq(mc_chest_click(slot, 0, true), 1)
  }
  mc_close_container()
  assert_eq(current_prospector_stage(), "smelt")

  let partial_save = mc_save()
  assert_eq(
    mc_load(partial_save),
    (initial.world.world_hash() & 0xFFFFFFFFUL).to_int(),
  )
  assert_eq(current_prospector_stage(), "smelt")
  let loaded = get_or_init_state()
  guard loaded.chests.chests.get(cache) is Some(chest) else {
    abort("missing restored cache")
  }
  assert_eq(chest.total_count(RawMoonsteel), 0)

  select_prospector_fixture(60, cache.y, cache.z)
  assert_eq(mc_use(), @world.BLOCK_FURNACE)
  assert_eq(
    mc_furnace_click(3 + prospector_inventory_slot(RawMoonsteel), 0, true),
    1,
  )
  assert_eq(mc_furnace_click(3 + prospector_inventory_slot(Coal), 0, true), 1)
  for _ in 0..<305 {
    ignore(mc_step(0.1, 0.0, 0.0, 0.0, 0.0, -0.46, false, false, 0.0, 0))
  }
  assert_eq(mc_furnace_click(2, 0, true), 1)
  mc_close_container()
  assert_eq(loaded.inv.total_count(MoonsteelIngot), 3)
  assert_eq(current_prospector_stage(), "craft")

  select_prospector_fixture(61, cache.y, cache.z)
  assert_eq(mc_use(), @world.BLOCK_CRAFTING_TABLE)
  assert_eq(
    mc_inv_click(prospector_inventory_slot(MoonsteelIngot), 0, false),
    1,
  )
  for slot in [36, 37, 38] {
    assert_eq(mc_inv_click(slot, 1, false), 1)
  }
  assert_eq(mc_inv_click(prospector_inventory_slot(Stick), 0, false), 1)
  for slot in [40, 43] {
    assert_eq(mc_inv_click(slot, 1, false), 1)
  }
  assert_eq(mc_craft_confirm(3), 1)
  mc_close_container()
  assert_eq(current_prospector_stage(), "mine")

  let pickaxe = prospector_inventory_slot(MoonsteelPickaxe)
  assert_eq(mc_inv_click(pickaxe, 0, false), 1)
  assert_eq(mc_inv_click(0, 0, false), 1)
  mc_close_container()
  ignore(mc_set_slot(0))
  select_prospector_fixture(63, cache.y, cache.z)
  ignore(mc_set_break_held(true))
  for _ in 0..<9 {
    ignore(mc_step(0.1, 0.0, 0.0, 0.0, 0.0, -0.46, false, false, 0.0, 0))
  }
  ignore(mc_set_break_held(false))
  assert_eq(loaded.world.get_block(63, cache.y, cache.z), @world.BLOCK_AIR)
  assert_eq(current_prospector_stage(), "complete")
  assert_true(mc_load(mc_save()) != 0)
  assert_eq(current_prospector_stage(), "complete")
}

///|
test "legacy survival save and fresh creative world keep their original terrain without a camp" {
  ignore(mc_new_world(0, 42, 0, 0))
  let legacy = mc_save()
  let hash = get_or_init_state().world.world_hash()
  assert_false(parse_obj(legacy).contains("prospector_journey"))
  ignore(mc_new_world_with_journey(0, 42, 0, 0))
  assert_true(get_or_init_state().world.world_hash() != hash)
  assert_true(mc_load(legacy) != 0)
  let restored = get_or_init_state()
  assert_true(restored.prospector_journey is None)
  assert_eq(restored.world.world_hash(), hash)
  assert_eq(get_or_init_state().chests.chests.length(), 0)

  ignore(mc_new_world_with_journey(0, 42, 1, 0))
  let creative = get_or_init_state()
  assert_true(creative.prospector_journey is None)
  assert_eq(creative.world.world_hash(), hash)
}
