///|
/// Held-out black-box acceptance suite for SC2-014:
/// selunecraft-save/2 versioned JSON delta < 2 KiB for fresh world, sorted
/// voxel_delta, identical world_hash round-trip across 300 edits/chests/furnaces/
/// inventory/entities/time/seed, and rejection of invalid schemas.

///|
fn parse_obj(s : String) -> Map[String, Json] raise {
  match @json.parse(s) {
    Object(m) => m
    _ => fail("expected JSON object")
  }
}

///|
fn json_str(obj : Map[String, Json], key : String) -> String raise {
  match obj.get(key) {
    Some(String(v)) => v
    _ => fail("missing string field: " + key)
  }
}

///|
fn json_num(obj : Map[String, Json], key : String) -> Double raise {
  match obj.get(key) {
    Some(Number(v, ..)) => v
    _ => fail("missing number field: " + key)
  }
}

///|
fn json_arr(obj : Map[String, Json], key : String) -> Array[Json] raise {
  match obj.get(key) {
    Some(Array(a)) => a
    _ => fail("missing array field: " + key)
  }
}

///|
fn apply_delta_to_world(
  seed : UInt64,
  delta : Array[Json],
) -> @world.World raise {
  let w = @world.World::generate(seed)
  for entry in delta {
    match entry {
      Array(triple) => {
        assert_eq(triple.length(), 3)
        let idx = match triple[0] {
          Number(v, ..) => v.to_int()
          _ => fail("voxel_delta[0] must be number")
        }
        let id = match triple[1] {
          Number(v, ..) => v.to_int()
          _ => fail("voxel_delta[1] must be number")
        }
        let meta = match triple[2] {
          Number(v, ..) => v.to_int()
          _ => fail("voxel_delta[2] must be number")
        }
        assert_true(w.apply_saved_voxel(idx, id, meta))
      }
      _ => fail("voxel_delta entry must be [index, id, meta] array")
    }
  }
  w
}

///|
test "sc2_014_fresh_world_save_under_2kib_and_empty_voxel_delta" {
  assert_eq(@web.SAVE_SCHEMA, "selunecraft-save/2")
  let _ = @web.mc_new_world(0, 20261128, 0, 0)
  let save = @web.mc_save()
  assert_true(save.length() < 2048)
  let obj = parse_obj(save)
  assert_eq(json_str(obj, "schema"), "selunecraft-save/2")
  assert_eq(json_str(obj, "seed"), "20261128")
  assert_eq(json_str(obj, "mode"), "survival")
  let delta = json_arr(obj, "voxel_delta")
  assert_eq(delta.length(), 0)
  assert_true(obj.contains("tod"))
  assert_true(obj.contains("lunar_phase"))
  assert_true(obj.contains("player"))
  assert_true(obj.contains("inventory"))
  assert_true(obj.contains("containers"))
  assert_true(obj.contains("furnaces"))
  assert_true(obj.contains("entities"))
  // Round-trip fresh world matches World::generate(20261128UL).world_hash() low 32 bits
  let expected_w = @world.World::generate(20261128UL)
  let expected_h32 = (expected_w.world_hash() & 0xFFFFFFFFUL).to_int()
  let _ = @web.mc_new_world(0, 999, 1, 1)
  let loaded_h32 = @web.mc_load(save)
  assert_true(loaded_h32 != 0)
  assert_eq(loaded_h32, expected_h32)
}

///|
test "sc2_014_sorted_voxel_delta_and_300_edits_roundtrip_world_hash" {
  // Build a valid selunecraft-save/2 payload with unsorted voxel_delta entries
  // plus 300 distinct voxel edits, 2 chests, 1 furnace, damaged tool in inventory,
  // 1 entity, tod = 0.31, lunar_phase = 3.
  let seed = 20261128UL
  let base_w = @world.World::generate(seed)
  let edits : Array[(Int, Int, Int)] = []
  // Intentionally insert 3 key indices out of order first (900, 12, 450) using valid block changes
  let seed_indices : Array[Int] = [900, 12, 450]
  for idx in seed_indices {
    let (x, y, z) = @world.unpack_voxel_index(idx)
    let cur = base_w.get_block(x, y, z)
    let next_id = if cur == @world.BLOCK_MARBLE {
      @world.BLOCK_STONE
    } else {
      @world.BLOCK_MARBLE
    }
    edits.push((idx, next_id, 0))
  }
  // Add 297 more edits at distinct indices > 1000 (total 300 edits), in descending order
  for i in 0..<297 {
    let x = 20 + i % 30
    let z = 20 + i / 30
    let y = 30
    let idx = @world.world_voxel_index(x, y, z)
    let cur = base_w.get_block(x, y, z)
    let next_id = if cur == @world.BLOCK_COBBLESTONE {
      @world.BLOCK_PLANKS
    } else {
      @world.BLOCK_COBBLESTONE
    }
    edits.push((idx, next_id, i % 4))
  }
  // Serialize voxel_delta JSON array (intentionally unsorted input to test mc_save sorting)
  let sb = StringBuilder()
  sb.write_string("{\"schema\":\"selunecraft-save/2\",\"seed\":\"20261128\",")
  sb.write_string("\"mode\":\"survival\",\"tod\":0.31,\"lunar_phase\":3,")
  sb.write_string(
    "\"player\":{\"x\":56.5,\"y\":25.1,\"z\":56.5,\"yaw\":0.5,\"pitch\":-0.1,\"health\":18,\"hunger\":15,\"oxygen\":9,\"difficulty\":\"moonmeadow\"},",
  )
  sb.write_string(
    "\"inventory\":[[0,\"stone_pickaxe\",1,131],[1,\"cobblestone\",42,0]],",
  )
  sb.write_string(
    "\"containers\":[[[40,20,41],[[0,\"raw_iron\",12,0]]],[[41,20,41],[[0,\"coal\",32,0]]]],",
  )
  sb.write_string(
    "\"furnaces\":[[[42,20,41],{\"input\":[\"raw_iron\",4,0],\"fuel\":[\"coal\",1,0],\"output\":[\"iron_ingot\",2,0],\"burn_left_ms\":25000,\"progress_ms\":4000}]],",
  )
  sb.write_string("\"entities\":[[\"glow_sheep\",60.2,19.0,58.7,8]],")
  sb.write_string("\"voxel_delta\":[")
  for i in 0..<edits.length() {
    if i > 0 {
      sb.write_char(',')
    }
    let (idx, id, meta) = edits[i]
    sb.write_string("[\{idx},\{id},\{meta}]")
  }
  sb.write_string("]}")
  let input_save = sb.to_string()
  // Load into engine
  let h1 = @web.mc_load(input_save)
  assert_true(h1 != 0)
  // Verify sky state restored (tod ~ 0.31, lunar_phase == 3)
  let sky_obj = parse_obj(@web.mc_sky())
  assert_true((json_num(sky_obj, "tod") - 0.31).abs() < 0.001)
  assert_eq(json_num(sky_obj, "lunar_phase").to_int(), 3)
  // Verify chest at (40, 20, 41) has 12 raw_iron
  let chest_json = @web.mc_chest_open(40, 20, 41)
  assert_true(chest_json.contains("raw_iron"))
  assert_true(chest_json.contains("12"))
  // Verify furnace at (42, 20, 41) restored burn/progress state
  let furn_obj = parse_obj(@web.mc_furnace_state(42, 20, 41))
  assert_eq(json_num(furn_obj, "progress_ms").to_int(), 4000)
  assert_eq(json_num(furn_obj, "burn_left_ms").to_int(), 25000)
  // Verify inventory restored stone_pickaxe durability 131
  let inv_json = @web.mc_inventory()
  assert_true(inv_json.contains("stone_pickaxe"))
  assert_true(inv_json.contains("131"))
  // Save back out and check voxel_delta is strictly sorted and has all 300 edits
  let resaved = @web.mc_save()
  let resaved_obj = parse_obj(resaved)
  assert_eq(json_str(resaved_obj, "schema"), "selunecraft-save/2")
  let out_delta = json_arr(resaved_obj, "voxel_delta")
  assert_eq(out_delta.length(), 300)
  let mut prev_idx = -1
  let mut saw_12 = false
  let mut saw_450 = false
  let mut saw_900 = false
  for entry in out_delta {
    match entry {
      Array(triple) => {
        let idx = match triple[0] {
          Number(v, ..) => v.to_int()
          _ => fail("expected numeric index in resaved voxel_delta")
        }
        assert_true(idx > prev_idx)
        prev_idx = idx
        if idx == 12 {
          saw_12 = true
        } else if idx == 450 {
          saw_450 = true
        } else if idx == 900 {
          saw_900 = true
        }
      }
      _ => fail("expected triple array in resaved voxel_delta")
    }
  }
  assert_true(saw_12 && saw_450 && saw_900)
  // Wipe state by generating a different world, then reload resaved JSON -> identical world hash!
  let _ = @web.mc_new_world(0, 777, 1, 0)
  let h2 = @web.mc_load(resaved)
  assert_eq(h2, h1)
  // Independently verify world_hash matches World::generate + apply_saved_voxel
  let reconstructed = apply_delta_to_world(seed, out_delta)
  let reconstructed_h32 = (reconstructed.world_hash() & 0xFFFFFFFFUL).to_int()
  assert_eq(h2, reconstructed_h32)
}

///|
test "sc2_014_wrong_schema_and_malformed_saves_rejected_without_corrupting_world" {
  let _ = @web.mc_new_world(0, 42, 0, 0)
  @web.mc_set_time(0.42)
  let before_save = @web.mc_save()
  // Wrong schema version (v1) rejected
  assert_eq(
    @web.mc_load("{\"schema\":\"selunecraft-save/1\",\"seed\":\"42\"}"),
    0,
  )
  // Unknown schema rejected
  assert_eq(@web.mc_load("{\"schema\":\"other/99\",\"seed\":\"42\"}"), 0)
  // Missing schema rejected
  assert_eq(@web.mc_load("{\"seed\":\"42\"}"), 0)
  // Malformed JSON rejected
  assert_eq(@web.mc_load("{not valid json"), 0)
  assert_eq(@web.mc_load(""), 0)
  // Current world remains intact after rejected loads
  let after_save = @web.mc_save()
  assert_eq(after_save, before_save)
}

///|
test "sc2_014_full_64bit_seed_roundtrip" {
  // Non-zero high 32 bits verify full 64-bit decimal seed string round-trip
  let hi = 0x01020304
  let lo = 0x05060708
  let seed64 = (hi.to_uint64() << 32) | (lo.to_uint64() & 0xFFFFFFFFUL)
  let _ = @web.mc_new_world(hi, lo, 1, 1)
  let save = @web.mc_save()
  let obj = parse_obj(save)
  assert_eq(json_str(obj, "seed"), seed64.to_string())
  assert_eq(json_str(obj, "mode"), "creative")
  let expected_h32 = (@world.World::generate(seed64).world_hash() & 0xFFFFFFFFUL).to_int()
  let _ = @web.mc_new_world(0, 1, 0, 0)
  let loaded_h32 = @web.mc_load(save)
  assert_eq(loaded_h32, expected_h32)
}

///|
test "sc2_001_bridge_flight_toggle_and_live_edit_save_roundtrip" {
  // Survival refuses toggle_fly=true; Creative accepts toggle_fly=true
  let _ = @web.mc_new_world(0, 42, 0, 0)
  let hud_surv = parse_obj(
    @web.mc_step(0.05, 0.0, 0.0, 0.0, 0.0, 0.0, false, true, 0.0, 0),
  )
  assert_eq(hud_surv.get("flying"), Some(Json::boolean(false)))
  let _ = @web.mc_new_world(0, 42, 1, 0)
  let hud_crea = parse_obj(
    @web.mc_step(0.05, 0.0, 0.0, 0.0, 0.0, 0.0, false, true, 0.0, 0),
  )
  assert_eq(hud_crea.get("flying"), Some(Json::boolean(true)))
  // Aim down in Creative and break a block, verify save records sorted non-empty voxel_delta
  let _ = @web.mc_step(0.05, 0.0, 0.0, 0.0, 0.0, -1.4, false, false, 0.0, 0)
  let broken = @web.mc_break()
  assert_true(broken > 0)
  let save_after_break = @web.mc_save()
  let obj = parse_obj(save_after_break)
  let delta = json_arr(obj, "voxel_delta")
  assert_true(delta.length() >= 1)
  let expected_w = apply_delta_to_world(42UL, delta)
  let expected_h32 = (expected_w.world_hash() & 0xFFFFFFFFUL).to_int()
  let _ = @web.mc_new_world(0, 1337, 0, 0)
  assert_eq(@web.mc_load(save_after_break), expected_h32)
}
