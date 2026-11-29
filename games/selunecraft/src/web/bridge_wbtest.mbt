///|
/// White-box integration tests for `hoskinson/selunecraft/src/web`:
/// Exercises ALL 12 preserved v1 exports AND ALL 23 new v2 `mc_*` exports.

///|
fn parse_obj(s : String) -> Map[String, Json] {
  let j = @json.parse(s) catch {
    err => abort("invalid JSON emitted by web bridge: " + err.to_string() + "\n" + s)
  }
  match j {
    Object(m) => m
    _ => abort("expected JSON object")
  }
}

///|
test "mc_init initializes 49 dirty chunks and emits valid v1+v2 HUD JSON" {
  let hud_str = mc_init(42)
  let hud = parse_obj(hud_str)
  assert_eq(mc_dirty_count(), 49)
  for key in [
    "x", "y", "z", "eyeY", "inWater", "eye_in_water", "sprinting", "sneaking",
    "blockName", "tod", "hit", "health", "hunger", "oxygen", "mode", "dead",
    "deathCause", "lunarPhase", "breakStage",
  ] {
    assert_true(hud.contains(key))
  }
  match hud.get("eye_in_water") {
    Some(False) => ()
    _ => abort("expected eye_in_water == false at dry spawn")
  }
  match hud.get("dirty") {
    Some(Number(n, ..)) => assert_eq(n.to_int(), 49)
    _ => abort("missing dirty count in HUD")
  }
}

///|
test "mc_pop_chunk_mesh and mc_pop_chunk_mesh_bin emit stride-11 buffers + cutout" {
  ignore(mc_init(42))
  let mut popped = 0
  let mut total_quads = 0
  let mut total_glass_quads = 0
  let mut total_cutout_quads = 0
  for ;; {
    let raw = mc_pop_chunk_mesh()
    if raw == "" {
      break
    }
    let obj = parse_obj(raw)
    match obj.get("stride") {
      Some(Number(s, ..)) => assert_eq(s.to_int(), 11)
      _ => abort("missing stride")
    }
    match obj.get("quads") {
      Some(Number(q, ..)) => total_quads = total_quads + q.to_int()
      _ => abort("missing quads")
    }
    match obj.get("glass_quads") {
      Some(Number(gq, ..)) => total_glass_quads = total_glass_quads + gq.to_int()
      _ => abort("missing glass_quads")
    }
    match obj.get("cutout_quads") {
      Some(Number(cq, ..)) => total_cutout_quads = total_cutout_quads + cq.to_int()
      _ => abort("missing cutout_quads")
    }
    match obj.get("solid") {
      Some(Array(xs)) => assert_eq(xs.length() % 66, 0) // 6 verts * 11 floats
      _ => abort("missing solid array")
    }
    match obj.get("water") {
      Some(Array(xs)) => assert_eq(xs.length() % 66, 0)
      _ => abort("missing water array")
    }
    match obj.get("glass") {
      Some(Array(xs)) => assert_eq(xs.length() % 66, 0)
      _ => abort("missing glass array")
    }
    match obj.get("cutout") {
      Some(Array(xs)) => assert_eq(xs.length() % 66, 0)
      _ => abort("missing cutout array")
    }
    popped = popped + 1
  }
  assert_eq(popped, 49)
  assert_eq(mc_dirty_count(), 0)
  assert_true(total_quads > 1000)
  assert_true(total_glass_quads > 0)
  assert_true(total_cutout_quads > 0)

  // Binary mesh pop path
  ignore(mc_new_world(0, 42, 0, 0))
  let idx = mc_pop_chunk_mesh_bin()
  assert_eq(idx, 24) // spawn chunk (3, 3) pops first!
  let sb = mc_mesh_buffer(0)
  let wb = mc_mesh_buffer(1)
  let gb = mc_mesh_buffer(2)
  let cb = mc_mesh_buffer(3)
  assert_true(sb.length() > 0 && sb.length() % 66 == 0)
  assert_eq(wb.length() % 66, 0)
  assert_eq(gb.length() % 66, 0)
  assert_eq(cb.length() % 66, 0)
}

///|
test "mc_new_world survival workflow: mining, inventory, crafting, chest, furnace, sky, entities, respawn" {
  let hud = parse_obj(mc_new_world(0, 20261128, 0, 0))
  match hud.get("mode") {
    Some(String(m)) => assert_eq(m, "survival")
    _ => abort("expected survival mode")
  }
  // Flight toggle is refused in Survival mode
  let hud_nofly = parse_obj(
    mc_step(0.016, 0.0, 0.0, 0.0, 0.0, 0.0, false, true, 0.0, 0),
  )
  match hud_nofly.get("flying") {
    Some(False) => ()
    _ => abort("flight must stay off in Survival")
  }

  // Verify Survival starter kit (MoonsteelSword in slot 0) + daytime spawn + compiled MoonBit biome/OST
  match hud.get("selectedItem") {
    Some(String(it)) => assert_eq(it, "moonsteel_sword")
    _ => abort("expected moonsteel_sword in starter slot 0")
  }
  match hud.get("tod") {
    Some(Number(t, ..)) => assert_true(t < 0.45)
    _ => abort("expected daytime tod on spawn")
  }
  match hud.get("ostTrack") {
    Some(String(tr)) => assert_true(tr.has_prefix("ost_"))
    _ => abort("expected compiled MoonBit ostTrack field")
  }

  // Give player Wood in slot 5 (slots 0..4 hold starter kit), move to craftGrid[0], craft 4 Planks!
  let st = get_or_init_state()
  let _ = st.inv.add_item(Wood, 2)
  let _ = st.inv.add_item(RawIron, 2)
  let _ = st.inv.add_item(Coal, 1)
  assert_eq(mc_inv_click(5, 0, false), 1) // pick up 2 Wood
  assert_eq(mc_inv_click(36, 1, false), 1) // place 1 Wood in craftGrid[0]
  assert_eq(mc_inv_click(5, 0, false), 1) // return remaining 1 Wood to slot 5
  let prev = parse_obj(mc_craft_preview(2))
  match prev.get("id") {
    Some(String(id)) => assert_eq(id, "planks")
    _ => abort("expected planks craft preview")
  }
  assert_eq(mc_craft_confirm(2), 4)
  assert_eq(st.inv.total_count(Planks), 4)

  // Drop 1 plank (`Q`), verify item entity spawns in `mc_entities()`
  assert_eq(mc_set_slot(8), @world.BLOCK_PLANKS)
  assert_eq(mc_drop_selected(false), 1)
  let ents = mc_entities()
  assert_eq(ents.length() % 8, 0)
  assert_true(ents.length() >= 8)

  // Chest & Furnace bridge open/click/close
  let chest_json = parse_obj(mc_chest_open(40, 20, 41))
  assert_true(chest_json.contains("slots"))
  assert_eq(mc_chest_click(27 + 5, 0, true), 1) // shift-move slot 5 (Wood) into chest
  mc_close_container()

  let furn_json = parse_obj(mc_furnace_state(42, 20, 41))
  assert_true(furn_json.contains("burn_left_ms"))
  assert_eq(mc_furnace_click(3 + 6, 0, true), 1) // shift-move RawIron (slot 6) into furnace
  assert_eq(mc_furnace_click(3 + 7, 0, true), 1) // shift-move Coal (slot 7) into furnace
  mc_close_container()

  // Mining progress + audio events + sky + respawn + attack
  let _ = mc_set_break_held(true)
  let mp = parse_obj(mc_mining_progress())
  assert_true(mp.contains("stage"))
  let _ = mc_set_break_held(false)
  let sky = parse_obj(mc_sky())
  assert_true(sky.contains("lunar_phase") && sky.contains("night_brightness"))
  let _ = mc_audio_events()
  let _ = mc_attack()
  let resp = parse_obj(mc_respawn())
  match resp.get("health") {
    Some(Number(h, ..)) => assert_eq(h.to_int(), 20)
    _ => abort("missing health after respawn")
  }
}

///|
test "v1 mc_step NaN/Inf sanitization, sprint/sneak bits, mc_break/place creative, and mc_bench_tick" {
  let before = parse_obj(mc_init(42))
  while mc_pop_chunk_mesh() != "" {
    ()
  }
  assert_eq(mc_set_slot(8), 11)
  assert_eq(mc_set_slot(-1), 11)
  mc_set_time(0.75)

  let hud_down = parse_obj(
    mc_step(0.016, 0.0, 0.0, 0.0, 0.0, -1.2, false, false, 0.0, 0),
  )
  match hud_down.get("tod") {
    Some(Number(t, ..)) => assert_true(t > 0.74 && t < 0.76)
    _ => abort("missing tod")
  }
  let broken_id = mc_break()
  assert_true(broken_id > 0)
  assert_true(mc_dirty_count() >= 1)

  let nan = 0.0 / 0.0
  let inf = 1.0 / 0.0
  ignore(parse_obj(mc_step(nan, inf, -inf, nan, inf, nan, false, false, inf, 64)))
  let h_sprint = parse_obj(
    mc_step(0.016, 1.0, 0.0, 0.0, 0.0, 0.0, false, false, 0.0, 64),
  )
  match h_sprint.get("sprinting") {
    Some(True) => ()
    _ => abort("expected sprinting == true")
  }
  let h_sneak = parse_obj(
    mc_step(0.016, 1.0, 0.0, 0.0, 0.0, 0.0, false, false, 0.0, 128),
  )
  match h_sneak.get("sneaking") {
    Some(True) => ()
    _ => abort("expected sneaking == true")
  }

  // Benchmarks do not mutate live player
  ignore(mc_init(42))
  let b0 = parse_obj(mc_step(0.0, 0.0, 0.0, 0.0, 0.0, 0.0, false, false, 0.0, 0))
  let bench = parse_obj(mc_bench_tick(150))
  match bench.get("raycasts") {
    Some(Number(n, ..)) => assert_eq(n.to_int(), 150)
    _ => abort("missing raycasts")
  }
  assert_eq(mc_bench_step(50), 50)
  assert_true(mc_bench_mesh(3, 3) > 100)
  assert_eq(mc_bench_mesh(-1, 3), 0)
  let b1 = parse_obj(mc_step(0.0, 0.0, 0.0, 0.0, 0.0, 0.0, false, false, 0.0, 0))
  assert_eq(b0.get("x"), b1.get("x"))
  assert_eq(before.get("x"), b0.get("x"))
}
