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

  // Chest & Furnace bridge open/click/close (backed by real reachable blocks, P1-2)
  let cx = @math.floor(st.player.x).to_int() + 1
  let cy = @math.floor(st.player.y).to_int()
  let cz = @math.floor(st.player.z).to_int()
  let _ = st.world.set_block(cx, cy, cz, @world.BLOCK_CHEST)
  let _ = st.world.set_block(cx + 1, cy, cz, @world.BLOCK_FURNACE)
  let chest_json = parse_obj(mc_chest_open(cx, cy, cz))
  assert_true(chest_json.contains("slots"))
  assert_eq(mc_chest_click(27 + 5, 0, true), 1) // shift-move slot 5 (Wood) into chest
  mc_close_container()

  let furn_json = parse_obj(mc_furnace_state(cx + 1, cy, cz))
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

///|
test "P0-3: full item pool refuses manual drop without destroying item and merges compatible stacks" {
  ignore(mc_new_world(0, 42, 0, 0))
  let st = get_or_init_state()
  st.inv.slots[8] = Stack(Wood, 5, 0)
  assert_eq(mc_set_slot(8), @world.BLOCK_WOOD)
  // Fill all 256 world item slots with unrelated Stone far away
  for _i in 0..<@entities.MAX_ITEMS {
    assert_true(
      st.entities.spawn_item({
        item: Stone,
        count: 64,
        durability: 0,
        x: 10.5,
        y: 30.0,
        z: 10.5,
      }) >=
      0,
    )
  }
  assert_eq(st.entities.item_count, 256)
  // Manual drop MUST be refused (returns 0) and keep all 5 Wood in slot 8!
  assert_eq(mc_drop_selected(false), 0)
  assert_eq(st.inv.slots[8], Stack(Wood, 5, 0))
  // Replace slot 0 of item pool with a nearby compatible Wood(10) stack -> manual drop merges cleanly!
  st.entities.items[0] = None
  st.entities.item_count = st.entities.item_count - 1
  let (dx, _, dz) = look_dir(st.player.yaw, 0.0)
  assert_true(
    st.entities.spawn_item({
      item: Wood,
      count: 10,
      durability: 0,
      x: st.player.x + dx * 1.2,
      y: st.player.y + 1.1,
      z: st.player.z + dz * 1.2,
    }) >=
    0,
  )
  assert_eq(st.entities.item_count, 256)
  assert_eq(mc_drop_selected(false), 1)
  assert_eq(st.inv.slots[8], Stack(Wood, 4, 0))
  assert_eq(st.entities.world_item_count(Wood), 11)
}

///|
test "P1-2 & P1-3: container APIs validate block type/session and 3x3 crafting requires active Crafting Table" {
  ignore(mc_new_world(0, 42, 0, 0))
  let st = get_or_init_state()
  let bx = @math.floor(st.player.x).to_int() + 1
  let by = @math.floor(st.player.y).to_int()
  let bz = @math.floor(st.player.z).to_int()

  // P1-2: Air/Stone voxel cannot open/create phantom chest or furnace
  let _ = st.world.set_block(bx, by, bz, @world.BLOCK_STONE)
  assert_eq(mc_chest_open(bx, by, bz), "")
  assert_eq(mc_furnace_state(bx, by, bz), "")
  assert_true(st.chests.chests.get({ x: bx, y: by, z: bz }) is None)
  assert_true(st.furnaces.furnaces.get({ x: bx, y: by, z: bz }) is None)

  // Cross-screen protection: open real Chest -> mc_furnace_click MUST fail and never create a furnace!
  let _ = st.world.set_block(bx, by, bz, @world.BLOCK_CHEST)
  assert_true(mc_chest_open(bx, by, bz) != "")
  assert_eq(mc_furnace_click(3, 0, true), 0)
  assert_true(st.furnaces.furnaces.get({ x: bx, y: by, z: bz }) is None)
  mc_close_container()

  // P1-3: Away from a Crafting Table, slots 40..44 and 3x3 preview/confirm are refused!
  st.inv.slots[5] = Stack(Cobblestone, 8, 0)
  assert_eq(mc_inv_click(5, 0, false), 1)
  assert_eq(mc_inv_click(40, 1, false), 0) // slot 40 (3x3 only) refused without table!
  assert_eq(mc_inv_click(5, 0, false), 1) // return cursor
  assert_eq(mc_craft_preview(3), "")
  assert_eq(mc_craft_confirm(3), 0)

  // Place a real Crafting Table nearby, open crafting session, and verify 3x3 crafting succeeds!
  let _ = st.world.set_block(bx, by, bz, @world.BLOCK_CRAFTING_TABLE)
  st.open_screen = "crafting"
  st.open_pos = Some({ x: bx, y: by, z: bz })
  st.inv.craft_grid[0] = Stack(Cobblestone, 1, 0)
  st.inv.craft_grid[1] = Stack(Cobblestone, 1, 0)
  st.inv.craft_grid[2] = Stack(Cobblestone, 1, 0)
  st.inv.craft_grid[3] = Stack(Cobblestone, 1, 0)
  st.inv.craft_grid[5] = Stack(Cobblestone, 1, 0)
  st.inv.craft_grid[6] = Stack(Cobblestone, 1, 0)
  st.inv.craft_grid[7] = Stack(Cobblestone, 1, 0)
  st.inv.craft_grid[8] = Stack(Cobblestone, 1, 0)
  let prev3 = parse_obj(mc_craft_preview(3))
  match prev3.get("id") {
    Some(String(id)) => assert_eq(id, "furnace")
    _ => abort("expected furnace preview at crafting table")
  }
  assert_eq(mc_craft_confirm(3), 1)
  assert_eq(st.inv.total_count(Furnace), 1)
}

///|
test "P1-9, P1-15 & P1-16: door upper/close overlap checks, respawn requires death, and negative time_speed pauses physics" {
  ignore(mc_new_world(0, 42, 0, 0))
  let st = get_or_init_state()
  let p = st.player

  // P1-16: Negative time_speed pauses physics consistently with vitals!
  let x_before = p.x
  let y_before = p.y
  let z_before = p.z
  ignore(mc_step(0.05, 1.0, 0.0, 0.0, 0.0, 0.0, true, false, -1.0, 0))
  assert_eq(p.x, x_before)
  assert_eq(p.y, y_before)
  assert_eq(p.z, z_before)

  // P1-15: mc_respawn while alive MUST NOT teleport, heal, clear hostiles, or spawn a free sword!
  p.x = 30.5
  p.y = 32.0
  p.z = 30.5
  st.vitals.health = 10
  st.inv.slots[0] = Empty
  let _ = mc_respawn()
  assert_eq(st.vitals.health, 10)
  assert_true((p.x - 30.5).abs() < 0.01)
  assert_eq(st.inv.slots[0], Empty)
  // Once dead, mc_respawn teleports to shrine, restores 20 health, and restores starter sword!
  st.vitals.health = 0
  st.vitals.dead = true
  let resp = parse_obj(mc_respawn())
  match resp.get("health") {
    Some(Number(h, ..)) => assert_eq(h.to_int(), 20)
    _ => abort("expected health 20 after dead respawn")
  }
  assert_false(st.vitals.dead)
  assert_true((p.x - 56.5).abs() < 0.1)
  match st.inv.slots[0] {
    Stack(MoonsteelSword, 1, _) => ()
    _ => abort("expected MoonsteelSword restored on dead respawn")
  }

  // P1-9: Closing an open door while player overlaps either lower or upper half is refused!
  let px = @math.floor(p.x).to_int()
  let py = @math.floor(p.y).to_int()
  let pz = @math.floor(p.z).to_int()
  let _ = st.world.set_block(px, py - 1, pz, @world.BLOCK_STONE)
  let _ = st.world.set_block(px, py, pz, @world.BLOCK_AIR)
  let _ = st.world.set_block(px, py + 1, pz, @world.BLOCK_AIR)
  assert_true(st.world.place_door(px, py, pz, 0))
  assert_true(st.world.toggle_door(px, py, pz)) // now open (non-solid)
  // Stand right inside the open doorway looking down at the door
  p.x = px.to_double() + 0.5
  p.y = py.to_double()
  p.z = pz.to_double() + 0.5
  p.pitch = -1.0
  // Closing must be refused while player overlaps the doorway!
  assert_eq(mc_use(), 0)
  assert_false(st.world.is_solid_at(px, py, pz))

  // P1-6: mc_break() zero-time Survival start after switching to a faster tool never breaks silently!
  let _ = st.world.set_block(px, py, pz + 2, @world.BLOCK_STONE)
  let _ = st.world.set_block(px, py + 1, pz + 1, @world.BLOCK_AIR)
  let _ = st.world.set_block(px, py, pz + 1, @world.BLOCK_AIR)
  p.x = px.to_double() + 0.5
  p.y = py.to_double()
  p.z = pz.to_double() + 0.5
  p.yaw = 0.0
  p.pitch = -0.35
  st.inv.slots[0] = Empty
  st.inv.slots[1] = Stack(
    MoonsteelPickaxe,
    1,
    @survival.ItemId::MoonsteelPickaxe.max_durability(),
  )
  let _ = mc_set_slot(0)
  let _ = mc_break()
  // Advance 2000 ms by hand (not enough to break stone by hand, > MoonsteelPickaxe break time)
  for _t in 0..<40 {
    ignore(mc_step(0.05, 0.0, 0.0, 0.0, 0.0, -0.35, false, false, 0.0, 0))
  }
  assert_eq(st.world.get_block(px, py, pz + 2), @world.BLOCK_STONE)
  let _ = mc_set_slot(1)
  let _ = mc_break()
  // Stone MUST still be intact (not silently broken with lost drops)!
  assert_eq(st.world.get_block(px, py, pz + 2), @world.BLOCK_STONE)
}

///|
test "each inventory item resolves to a distinct icon through the slot bridge" {
  let items : Array[@survival.ItemId] = [
    Grass, Dirt, Stone, Sand, Wood, Leaves, Marble, Glass, Lantern, TearsCrystal,
    Cobblestone, Planks, MoonwoodSlab, CoalOre, IronOre, MoonsteelOre,
    CraftingTable, Furnace, Chest, Torch, Door, Snow, SilverpineLog,
    SilverpineLeaves, CanyonSandstone, StarlightSand, GlowCactus, Moonflower,
    StarrootBlock, GlowWool, Stick, Coal, RawIron, IronIngot, RawMoonsteel,
    MoonsteelIngot, TearsShard, SilverfireIngot, WispDust, UmbraGel, ShadeBone,
    RawGlowMutton, GlowMutton, Moonberry, Starroot, StarrootCutting,
    BakedStarroot, WoodPickaxe, WoodAxe, WoodShovel, WoodSword, StonePickaxe,
    StoneAxe, StoneShovel, StoneSword, IronPickaxe, MoonsteelPickaxe,
    MoonsteelAxe, MoonsteelShovel, MoonsteelSword, SilverfirePickaxe,
    SilverfireAxe, SilverfireShovel, SilverfireSword,
  ]
  let fallback = @atlas.atlas_checksum(
    @atlas.synthesize_item_sprite_rgba("unknown"),
  )
  let seen : Map[UInt32, String] = Map([])
  for item in items {
    let key = item.to_key()
    let icon = mc_atlas_slot_rgba(item.placeable_block(), item.tile_id(), key)
    assert_eq(icon.length(), @atlas.TILE_BYTE_LEN)
    let bytes = FixedArray::makei(icon.length(), i => icon.get(i).to_byte())
    let hash = @atlas.atlas_checksum(bytes)
    assert_true(hash != fallback, msg="Placeholder icon for " + key)
    if seen.get(hash) is Some(other) {
      fail("Identical inventory icons for " + key + " and " + other)
    }
    seen[hash] = key
  }
}

///|
test "thin host bridge: pre-init safe singletons across all 7 MoonBit packages" {
  // Explicitly clear engine_state to prove Node ESM import safety before mc_init(42)
  engine_state.val = None

  // 1. Atlas + Uint8Buf
  let rgba = mc_atlas_rgba()
  assert_eq(rgba.length(), 256 * 256 * 4)
  assert_eq(mc_atlas_tile_rgba(10).length(), 16 * 16 * 4)
  assert_eq(mc_atlas_item_rgba("moonsteel_sword").length(), 16 * 16 * 4)
  assert_eq(mc_block_name(9), "Starlight Glass")
  let meta = parse_obj(mc_atlas_meta())
  assert_true(meta.contains("blockNames"))
  assert_true(meta.contains("hotbarItems"))
  assert_true(meta.contains("faceTiles"))

  // 2. Render-sky 12 GLSL shaders & packed 32-float sky uniforms
  for name in [
    "sky_vs", "sky_fs", "chunk_vs", "chunk_fs", "mob_vs", "mob_fs",
    "item_vs", "item_fs", "wireframe_vs", "wireframe_fs", "particle_vs", "particle_fs",
  ] {
    let src = mc_shader_source(name)
    assert_true(src.contains("#version 300 es"))
  }
  let sky_u = mc_sky_uniforms(0.25, 4, -1.0, false, 96.0, 1.5)
  assert_eq(sky_u.length(), 32)
  assert_eq(mc_lunar_phase_name(4), "Full Selûne")

  // 3. Render-math matrices, frustum & camera controller
  mc_cam_set_angles(0.25, -0.15)
  assert_true((mc_cam_yaw() - 0.25).abs() < 1.0e-9)
  mc_cam_pointer_lock(true, 100.0)
  // First locked move is dropped by pointer-lock spike guard
  assert_false(mc_cam_mouse_delta(10.0, 5.0, true, 120.0, 1.0, false))
  assert_true(mc_cam_mouse_delta(12.0, -4.0, true, 220.0, 1.0, false))
  let cam_f = mc_cam_step(0.016, true, true, false, false, true, 5.0, 0.0, 72.0)
  assert_eq(cam_f.length(), 4)
  let mats = mc_view_proj_mat4(56.5, 22.0, 56.5, mc_cam_yaw(), mc_cam_pitch(), 72.0, 1.777, 0.0, 0.0)
  assert_eq(mats.length(), 35)
  assert_eq(mc_model_mvp_mat4(56.0, 20.0, 56.0).length(), 16)
  assert_eq(mc_viewmodel_mvp_mat4(1.777, 0.0, 0.0, 0.5, 0.0).length(), 16)
  assert_true(mc_chunk_visible(3, 3, 0.0, 64.0))

  // 4. Particles
  mc_particles_clear()
  mc_particles_spawn_break(56.0, 20.0, 56.0, 3, 12)
  let alive = mc_particles_step(0.016)
  assert_eq(alive, 12)
  assert_eq(mc_particles_pack().length(), 12 * 8)
  mc_particles_clear()
  assert_eq(mc_particles_pack().length(), 0)

  // 5. Audio kernel + 10-track OST state machine
  let ainit = parse_obj(mc_audio_init())
  assert_true(ainit.contains("cues"))
  assert_true(mc_audio_register_cue("ui_click", "ui_click.mp3", "ui", "sfx", false, false, -18.0) > 0.0)
  let vols = mc_audio_set_volumes(1.0, 0.75, 0.8, 0.9, 0.04)
  assert_eq(vols.length(), 5)
  let pose = mc_audio_listener_pose(56.5, 22.0, 56.5, 0.0, 0.0)
  assert_eq(pose.length(), 9)
  let amb = parse_obj(
    mc_audio_update_ambient(5.0, false, 0.25, false, 20.0, 15, "Moonmeadow", "", false, false, "", true, 1.0, 1000.0, 1.0, 0.0),
  )
  assert_true(amb.contains("ambience"))
  let cue = parse_obj(mc_audio_plan_cue("ui_click", "", 0, 1.0, 1.0, false, 0.0, 0.0, 0.0))
  assert_true(cue.contains("cueId"))
  let stride = @audio_kernel.FOOTSTEP_STRIDE_BLOCKS
  assert_eq(
    mc_audio_footstep(stride / 2.0, false, true, false, 1, true, 1000.0, false, false),
    "",
  )
  let step_cue = parse_obj(
    mc_audio_footstep(stride, false, true, false, 1, true, 1600.0, false, false),
  )
  assert_true(step_cue.contains("cueId"))
  let ost_step = parse_obj(mc_audio_ost_cmd("step", "", 1, false, 0.0))
  assert_true(ost_step.contains("info"))
  assert_true(mc_audio_rms_db(0.0) <= -119.0)

  // 6. Host kernel (launch params, settings, telemetry, microbench, reset guard)
  let lp = parse_obj(mc_parse_launch("?seed=77&mode=creative&tod=night&bench=1&autostart=1"))
  match lp.get("seed") {
    Some(Number(n, ..)) => assert_eq(n.to_int(), 77)
    _ => abort("expected seed=77")
  }
  let cfg = parse_obj(mc_clamp_settings("{\"fov\":150,\"volMaster\":120}"))
  match cfg.get("fov") {
    Some(Number(n, ..)) => assert_eq(n.to_int(), 100)
    _ => abort("expected clamped fov=100")
  }
  mc_telemetry_push(0, 16.6)
  mc_telemetry_push(1, 3.2)
  mc_telemetry_push(1, 3.4)
  mc_telemetry_push(2, 0.5)
  mc_telemetry_push(2, 0.6)
  let snap = parse_obj(mc_telemetry_snapshot(500.0, true, 49, 12000, 100000))
  assert_true(snap.contains("spark"))
  let mb = parse_obj(mc_telemetry_microbench(12000, "[2.0,2.5,2.2]", "[4.0,4.2,4.1]", "[1.5,1.6,1.4]", 420, 0.96))
  assert_true(mb.contains("raycasts_per_sec"))
  let rg1 = parse_obj(mc_reset_guard(1000.0, true, 42, 0.5))
  match rg1.get("confirmed") {
    Some(False) => ()
    _ => abort("expected first R press armed not confirmed")
  }

  // 7. UI VM + SVGs (verify engine_state is still None before mc_ui_frame_vm!)
  assert_true(engine_state.val is None)
  let vit = parse_obj(mc_ui_vitals_html(17.0, 14.0, 8.0, true, false))
  assert_true(vit.contains("heartsHtml"))
  let lun = parse_obj(mc_ui_lunar_html(4, ""))
  assert_true(lun.contains("svg"))
  let min_vm = parse_obj(mc_ui_mining_vm(true, 500, 1000, 2))
  assert_true(min_vm.contains("width"))
  assert_eq(mc_ui_durability_color(0.8), "#38E8C6")

  // Finally test mc_ui_frame_vm, mc_static_mesh, and mc_pack_entities with initialized world
  ignore(mc_new_world(0, 42, 0, 0))
  let frame_vm = parse_obj(mc_ui_frame_vm("inventory", 0, 0, 0, false, ""))
  assert_true(frame_vm.contains("hotbar"))
  assert_true(frame_vm.contains("inventory"))
  assert_eq(mc_static_mesh(0, 0).length(), 36 * 6)
  assert_eq(mc_static_mesh(5, 60).length(), 36 * 11)
  assert_eq(mc_static_mesh(6, 1).length(), 36 * 11)
  mc_pack_entities(1.25)
  assert_true(mc_entity_buf(0).length() % 11 == 0)
  assert_true(mc_entity_buf(1).length() % 6 == 0)
}

///|
test "Audit2: 64-bit seed preservation, mc_mark_all_chunks_dirty, groundBlock, and finite view-proj" {
  // 1. Exact 64-bit seed (> 32-bit, e.g. 4294967338 == (1<<32)+42) via mc_new_world_seed_str + save/load
  let hud1 = parse_obj(mc_new_world_seed_str("4294967338", 0, 0))
  match hud1.get("seed") {
    Some(String(s)) => assert_eq(s, "4294967338")
    _ => abort("expected exact 64-bit decimal seed string in HUD")
  }
  let st1 = get_or_init_state()
  assert_eq(st1.world.seed, 4294967338UL)
  let expected_hash = st1.world.world_hash()
  mc_set_time(0.75)
  let saved = mc_save()
  assert_true(saved.contains("\"seed\":\"4294967338\""))

  // Switch to a completely different seed (42), then load the 64-bit save back
  let _ = mc_new_world(0, 42, 0, 0)
  assert_eq(get_or_init_state().world.seed, 42UL)
  let load_h = mc_load(saved)
  assert_true(load_h != 0)
  let st_loaded = get_or_init_state()
  assert_eq(st_loaded.world.seed, 4294967338UL)
  assert_eq(st_loaded.world.world_hash(), expected_hash)
  let hud_loaded = parse_obj(mc_step(0.0, 0.0, 0.0, 0.0, 0.0, 0.0, false, false, -1.0, 0))
  match hud_loaded.get("seed") {
    Some(String(s)) => assert_eq(s, "4294967338")
    _ => abort("expected reloaded 64-bit seed in HUD")
  }

  // 2. WebGL context restore: mc_mark_all_chunks_dirty re-dirties all 49 chunks WITHOUT resetting world state
  while mc_pop_chunk_mesh_bin() >= 0 {
    ()
  }
  assert_eq(mc_dirty_count(), 0)
  let dirty_after = mc_mark_all_chunks_dirty()
  assert_eq(dirty_after, 49)
  assert_eq(get_or_init_state().world.seed, 4294967338UL)
  assert_true((get_or_init_state().sky.tod - 0.75).abs() < 0.01)

  // 3. groundBlock HUD export reflects actual supporting voxel material
  let st = get_or_init_state()
  let px = @math.floor(st.player.x).to_int()
  let pz = @math.floor(st.player.z).to_int()
  let py = 30
  let _ = st.world.set_block(px, py - 1, pz, @world.BLOCK_SAND)
  let _ = st.world.set_block(px, py, pz, @world.BLOCK_AIR)
  let _ = st.world.set_block(px, py + 1, pz, @world.BLOCK_AIR)
  st.player.x = px.to_double() + 0.5
  st.player.y = py.to_double()
  st.player.z = pz.to_double() + 0.5
  let hud_sand = parse_obj(mc_step(0.0, 0.0, 0.0, 0.0, 0.0, 0.0, false, false, -1.0, 0))
  match hud_sand.get("groundBlock") {
    Some(Number(n, ..)) => assert_eq(n.to_int(), @world.BLOCK_SAND)
    _ => abort("expected groundBlock == BLOCK_SAND")
  }
  let _ = st.world.set_block(px, py - 1, pz, @world.BLOCK_MARBLE)
  let hud_marble = parse_obj(mc_step(0.0, 0.0, 0.0, 0.0, 0.0, 0.0, false, false, -1.0, 0))
  match hud_marble.get("groundBlock") {
    Some(Number(n, ..)) => assert_eq(n.to_int(), @world.BLOCK_MARBLE)
    _ => abort("expected groundBlock == BLOCK_MARBLE")
  }

  // 4. mc_view_proj_mat4, mc_model_mvp_mat4, mc_viewmodel_mvp_mat4 reject NaN/Inf cleanly
  let nan = 0.0 / 0.0
  let pos_inf = 1.0 / 0.0
  let neg_inf = -1.0 / 0.0
  let vp_bad = mc_view_proj_mat4(nan, pos_inf, neg_inf, nan, pos_inf, nan, pos_inf, nan, neg_inf)
  assert_eq(vp_bad.length(), 35)
  for i in 0..<35 {
    let f = vp_bad.get(i).to_double()
    assert_false(f.is_nan() || f.is_inf())
  }
  let mvp_bad = mc_model_mvp_mat4(nan, pos_inf, neg_inf)
  assert_eq(mvp_bad.length(), 16)
  for i in 0..<16 {
    let f = mvp_bad.get(i).to_double()
    assert_false(f.is_nan() || f.is_inf())
  }
  let vm_bad = mc_viewmodel_mvp_mat4(pos_inf, nan, neg_inf, nan, pos_inf)
  assert_eq(vm_bad.length(), 16)
  for i in 0..<16 {
    let f = vm_bad.get(i).to_double()
    assert_false(f.is_nan() || f.is_inf())
  }
}

///|
test "Audit2: chest and furnace break preflight prevents item loss at 256-slot capacity and emits HUD message" {
  let _ = mc_new_world(0, 777, 1, 0) // Creative for instant mc_break test
  let st = get_or_init_state()
  let bx = 30
  let by = 31
  let bz = 32
  for y in 30..<=34 {
    let _ = st.world.set_block(bx, y, bz - 2, if y == 30 { @world.BLOCK_STONE } else { @world.BLOCK_AIR })
    let _ = st.world.set_block(bx, y, bz - 1, if y == 30 { @world.BLOCK_STONE } else { @world.BLOCK_AIR })
    let _ = st.world.set_block(bx, y, bz, if y == 30 { @world.BLOCK_STONE } else { @world.BLOCK_AIR })
  }
  let _ = st.world.set_block(bx, by, bz, @world.BLOCK_CHEST)
  let chest = st.chests.get_or_create({ x: bx, y: by, z: bz })
  chest.slots[0] = @survival.Stack(MoonsteelIngot, 12, 0)
  chest.slots[1] = @survival.Stack(TearsCrystal, 5, 0)

  // Position player looking directly at the chest at (30, 31, 32) (eye_y = 30.0 + 1.52 = 31.52)
  st.player.x = bx.to_double() + 0.5
  st.player.y = by.to_double() - 1.0
  st.player.z = bz.to_double() - 1.5
  st.player.yaw = 0.0
  st.player.pitch = 0.0

  // Fill ALL 36 inventory slots with full incompatible Cobblestone(64)
  for i in 0..<@survival.INVENTORY_SLOTS {
    st.inv.slots[i] = @survival.Stack(Cobblestone, 64, 0)
  }
  // Fill ALL 256 world item slots with incompatible faraway Stone(64)
  for i in 0..<@entities.MAX_ITEMS {
    assert_true(
      st.entities.spawn_item({
        item: Stone,
        count: 64,
        durability: 0,
        x: 90.5,
        y: 31.5,
        z: 90.5 + (i % 4).to_double(),
      }) >= 0,
    )
  }
  assert_eq(st.entities.item_count, @entities.MAX_ITEMS)

  // Breaking the chest MUST be refused (returns 0), keep block + contents intact, and emit hudMessage!
  assert_eq(mc_break(), 0)
  assert_eq(st.world.get_block(bx, by, bz), @world.BLOCK_CHEST)
  assert_eq(st.chests.get_or_create({ x: bx, y: by, z: bz }).total_count(MoonsteelIngot), 12)
  assert_eq(st.chests.get_or_create({ x: bx, y: by, z: bz }).total_count(TearsCrystal), 5)
  let hud_refused = parse_obj(mc_step(0.0, 0.0, 0.0, 0.0, 0.0, 0.0, false, false, -1.0, 0))
  match hud_refused.get("hudMessage") {
    Some(String(msg)) => assert_true(msg.contains("Cannot break chest"))
    _ => abort("expected clear HUD message on refused chest break")
  }

  // Free 2 inventory slots -> breaking succeeds and spills ALL chest contents into inventory with zero loss!
  st.inv.slots[34] = Empty
  st.inv.slots[35] = Empty
  assert_eq(mc_break(), @world.BLOCK_CHEST)
  assert_eq(st.world.get_block(bx, by, bz), @world.BLOCK_AIR)
  assert_eq(st.inv.total_count(MoonsteelIngot), 12)
  assert_eq(st.inv.total_count(TearsCrystal), 5)

  // Now test furnace at full capacity: refused without deleting input/fuel/output!
  let _ = st.world.set_block(bx, by, bz, @world.BLOCK_FURNACE)
  let furn = st.furnaces.get_or_create({ x: bx, y: by, z: bz })
  furn.input = @survival.Stack(RawIron, 8, 0)
  furn.fuel = @survival.Stack(Coal, 4, 0)
  st.inv.slots[34] = @survival.Stack(Cobblestone, 64, 0)
  st.inv.slots[35] = @survival.Stack(Cobblestone, 64, 0)
  assert_eq(mc_break(), 0)
  assert_eq(st.world.get_block(bx, by, bz), @world.BLOCK_FURNACE)
  assert_true(st.furnaces.furnaces.get({ x: bx, y: by, z: bz }) is Some(_))
  let hud_f = parse_obj(mc_step(0.0, 0.0, 0.0, 0.0, 0.0, 0.0, false, false, -1.0, 0))
  match hud_f.get("hudMessage") {
    Some(String(msg)) => assert_true(msg.contains("Cannot break furnace"))
    _ => abort("expected clear HUD message on refused furnace break")
  }
}

///|
test "Audit3 P0-3: legacy save with hostile inside shrine loads and expels hostile outside sanctuary" {
  let _ = mc_new_world(0, 42, 0, 0)
  let legacy_hostile_save = "{\"schema\":\"selunecraft-save/2\",\"seed\":\"42\",\"mode\":\"survival\",\"tod\":0.75,\"lunar_phase\":0,\"player\":{\"x\":56.5,\"y\":25.0,\"z\":56.5,\"yaw\":0.0,\"pitch\":0.0,\"health\":20,\"hunger\":20,\"oxygen\":10,\"difficulty\":\"moonmeadow\"},\"inventory\":[],\"containers\":[],\"furnaces\":[],\"entities\":[[\"shadow_stalker\",56.5,25.0,56.5,20]],\"voxel_delta\":[]}"
  assert_true(mc_load(legacy_hostile_save) != 0)
  let st = get_or_init_state()
  assert_eq(st.entities.mob_count, 1)
  for slot in st.entities.mobs {
    match slot {
      Some(m) if m.kind.is_hostile() =>
        assert_false(@entities.is_in_shrine_sanctuary(m.x, m.z))
      _ => ()
    }
  }

  // Passive mob at shrine center + hostile mob strictly outside 18-block sanctuary loads cleanly!
  let good_save = "{\"schema\":\"selunecraft-save/2\",\"seed\":\"42\",\"mode\":\"survival\",\"tod\":0.75,\"lunar_phase\":0,\"player\":{\"x\":56.5,\"y\":25.0,\"z\":56.5,\"yaw\":0.0,\"pitch\":0.0,\"health\":20,\"hunger\":20,\"oxygen\":10,\"difficulty\":\"moonmeadow\"},\"inventory\":[],\"containers\":[],\"furnaces\":[],\"entities\":[[\"glow_sheep\",56.5,25.0,56.5,8],[\"shadow_stalker\",80.5,25.0,56.5,20]],\"voxel_delta\":[]}"
  assert_true(mc_load(good_save) != 0)
  assert_eq(get_or_init_state().entities.mob_count, 2)
}

///|
test "Audit3 P0-4: death at 256 world + 36 inv capacity preserves cursor and crafting-grid items" {
  let _ = mc_new_world(0, 42, 0, 0)
  let st = get_or_init_state()
  // Fill all 256 world item slots with distinct non-stackable swords
  for i in 0..<@entities.MAX_ITEMS {
    let _ = st.entities.spawn_item({
      item: @survival.MoonsteelSword,
      count: 1,
      durability: 100 + i,
      x: 10.0,
      y: 25.0,
      z: 10.0,
    })
  }
  assert_eq(st.entities.item_count, @entities.MAX_ITEMS)
  // Fill all 36 main inventory slots with non-stackable swords
  for i in 0..<@survival.INVENTORY_SLOTS {
    st.inv.slots[i] = @survival.Stack(@survival.StoneSword, 1, 50 + i)
  }
  // Place distinct carried items in cursor and crafting grid
  st.inv.cursor = @survival.Stack(@survival.SilverfireSword, 1, 512)
  st.inv.craft_grid[0] = @survival.Stack(@survival.TearsCrystal, 7, 0)
  st.inv.craft_grid[1] = @survival.Stack(@survival.Torch, 3, 0)
  let before_swords = st.inv.total_count(@survival.StoneSword)
  let before_silverfire = st.inv.total_count(@survival.SilverfireSword)
  let before_crystal = st.inv.total_count(@survival.TearsCrystal)
  let before_torch = st.inv.total_count(@survival.Torch)
  // Trigger survival death
  let _ = st.vitals.damage(99, "Test fatal", @survival.Survival)
  let drops = st.inv.drain_all_as_drops(st.player.x, st.player.y + 0.5, st.player.z)
  let rem = emit_drops_conserving(st, drops, true)
  assert_eq(rem.length(), 0)
  assert_eq(st.inv.total_count(@survival.StoneSword), before_swords)
  assert_eq(st.inv.total_count(@survival.SilverfireSword), before_silverfire)
  assert_eq(st.inv.total_count(@survival.TearsCrystal), before_crystal)
  assert_eq(st.inv.total_count(@survival.Torch), before_torch)
}

///|
test "Audit3 P2-1: mc_view_proj_mat4 rejects Float32 overflow from finite 1e39 Double input" {
  let _ = mc_new_world(0, 42, 0, 0)
  let buf = mc_view_proj_mat4(1.0e39, 20.0, 56.5, 0.0, 0.0, 72.0, 1.5, 0.0, 0.0)
  assert_eq(buf.length(), 35)
  for i in 0..<35 {
    let v = buf.get(i).to_double()
    assert_false(v.is_nan())
    assert_false(v.is_inf())
  }
}

///|
test "Audit Seat 3: mc_cam_step applies full raw mouse look immediately with zero lag" {
  mc_cam_set_angles(0.0, 0.0)
  mc_cam_pointer_lock(true, 1000.0)
  // SC2-NAV-012: zero packets do not spend first-nonzero guard; first nonzero in 180 ms grace is dropped, next nonzero accepted
  assert_false(mc_cam_mouse_delta(0.0, 0.0, true, 1001.0, 1.0, false))
  assert_false(mc_cam_mouse_delta(12.0, 4.0, true, 1050.0, 1.0, false))
  assert_true(mc_cam_mouse_delta(50.0, -20.0, true, 1090.0, 1.0, false))
  let _ = mc_cam_step(0.016, true, true, false, false, false, 4.0, 0.0, 72.0)
  assert_eq(mc_cam_yaw(), mc_cam_target_yaw())
  assert_eq(mc_cam_pitch(), mc_cam_target_pitch())
}

///|
test "R1-01/02/06/08/12: deployed formal kernel exports, headroom plan, attempt-ID commit, and stale-epoch SFX expiry" {
  // 1. mc_nav_lock_policy -> @formal_kernels.nav_lock_policy
  assert_eq(mc_nav_lock_policy(false, false, false, false, 0, 0), 0)
  assert_eq(mc_nav_lock_policy(true, false, false, true, 0, 0), 0)
  assert_eq(mc_nav_lock_policy(true, false, false, false, 9, 0), 0)
  assert_eq(mc_nav_lock_policy(true, false, false, false, 0, 500), 0)
  assert_eq(mc_nav_lock_policy(true, false, false, false, 2, 0), 1)
  assert_eq(mc_nav_lock_policy(true, true, true, false, 2, 0), 1)
  assert_eq(mc_nav_lock_policy(true, true, false, false, 2, 0), 2)

  // 2. mc_audio_reduce_event -> @formal_kernels.audio_reduce_event
  assert_eq(mc_audio_reduce_event(5, 4, false, false, 1), 0) // stale attempt rejected
  assert_eq(mc_audio_reduce_event(5, 5, false, false, 1), 1 | 4) // ctx running, deck unchanged
  assert_eq(mc_audio_reduce_event(5, 5, true, false, 3), 1 | 2 | 4) // deck playing, ctx unchanged
  assert_eq(mc_audio_reduce_event(5, 5, true, true, 4), 1 | 4) // deck stopped, ctx still running

  // 3. mc_audio_probe_step -> @formal_kernels.audio_probe_step
  assert_eq(mc_audio_probe_step(0, false, true, false, false), 0)
  assert_eq(mc_audio_probe_step(2, true, true, false, false), 3 | 8) // 3rd zero triggers recovery
  assert_eq(mc_audio_probe_step(2, true, true, false, true), 3) // recovery already tried -> bounded
  assert_eq(mc_audio_probe_step(2, true, true, true, false), 0) // positive OST RMS resets

  // 4. mc_audio_next_action -> @formal_kernels.audio_next_action
  assert_eq(mc_audio_next_action(3, 5000, 3000, true, 0, 2), 0) // muted -> Off
  assert_eq(mc_audio_next_action(3, 1000, 3000, false, 0, 2), 3) // pre-deadline preserves phase
  assert_eq(mc_audio_next_action(3, 3000, 3000, false, 0, 2), 6) // deadline -> Retry
  assert_eq(mc_audio_next_action(3, 3000, 3000, false, 2, 2), 1) // retries exhausted -> NeedsGesture

  // 5. mc_audio_prompt_visible -> @formal_kernels.audio_prompt_visible
  assert_false(mc_audio_prompt_visible(false, false, 1, false))
  assert_false(mc_audio_prompt_visible(true, true, 1, false))
  assert_true(mc_audio_prompt_visible(true, false, 4, false)) // DirectUnverified stays reachable
  assert_true(mc_audio_prompt_visible(true, false, 5, false)) // Verified without signal stays reachable
  assert_false(mc_audio_prompt_visible(true, false, 5, true)) // Verified + signal hides prompt

  // 6. Normative headroom plan & equal-power fade weights
  let hr = mc_audio_headroom_plan()
  assert_true(hr.contains("\"limiterThresholdDb\":-1.5"))
  assert_true(hr.contains("\"limiterRatio\":12"))
  assert_true(hr.contains("\"valid\":true"))
  let fw = mc_audio_fade_weights(0.5)
  assert_eq(fw.length(), 2)

  // 7. Authoritative measured LUFS + peak ceiling registration
  let trim_quiet = mc_audio_register_cue_lufs(
    "mine_wood", "mine_wood.mp3", "mining", "sfx", false, false, -15.0, -21.6, -2.8,
  )
  assert_true(trim_quiet > 0.0 && trim_quiet <= 0.95)

  // 8. Frame/epoch listener validation & stale-epoch SFX queue expiration (`R1-08`)
  let ep = mc_audio_advance_epoch(10)
  mc_audio_begin_frame(42, ep)
  let bad_pose = mc_audio_listener_pose_frame(
    0.0 / 0.0, 18.0, 56.0, 0.0, 0.0, 42, ep,
  )
  assert_eq(bad_pose.get(0), 0.0F)
  let ok_pose = mc_audio_listener_pose_frame(56.0, 18.0, 56.0, 0.0, 0.0, 42, ep)
  assert_eq(ok_pose.get(0), 1.0F)
  let q_res = mc_audio_admit_sfx(
    9001, "combat_swing", 1000.0, false, 0.85, 1.0, false, 0.0, 0.0, 0.0,
  )
  assert_true(q_res.contains("\"disposition\":\"Queued\""))
  // Advance epoch before AudioContext resumes -> queued stale-epoch SFX MUST expire!
  ignore(mc_audio_advance_epoch(ep + 1))
  let drained = mc_audio_drain_sfx(1050.0, true)
  assert_true(drained.contains("\"disposition\":\"Expired\""))

  // 9. Strict attempt-ID ownership (`R1-06`): unowned (0) & stale attempt IDs MUST be rejected!
  let _ = mc_audio_ost_cmd("mark_rendered", "ost_02_sunlit_moonmeadow", 0, false, -16.3)
  let _ = mc_audio_ost_cmd("mark_rendered", "ost_09_ripples_at_the_edge_of_sleep", 0, false, -15.1)
  let _ = mc_audio_ost_cmd("mark_stopped", "", 0, false, 0.0)
  let _ = mc_audio_ost_cmd("select_id", "ost_02_sunlit_moonmeadow", 0, false, 0.0)
  let cur_att = audio_mixer.val.ost.issued_start_attempt_id
  assert_true(cur_att > 0)
  // Legacy attempt_id == 0 MUST be rejected!
  let rej_zero = mc_audio_ost_cmd("mark_started", "ost_02_sunlit_moonmeadow", 0, false, 1000.0)
  assert_true(rej_zero.contains("\"accepted\":false"))
  // Wrong attempt_id MUST be rejected!
  let rej_stale = mc_audio_ost_cmd("mark_started", "ost_02_sunlit_moonmeadow", cur_att + 99, false, 1000.0)
  assert_true(rej_stale.contains("\"accepted\":false"))
  // Wrong track_id MUST be rejected!
  let rej_track = mc_audio_ost_cmd("mark_started", "ost_09_ripples_at_the_edge_of_sleep", cur_att, false, 1000.0)
  assert_true(rej_track.contains("\"accepted\":false"))
  // Exact owner attempt_id + track_id MUST be accepted!
  let acc_ok = mc_audio_ost_cmd("mark_started", "ost_02_sunlit_moonmeadow", cur_att, false, 1000.0)
  assert_true(acc_ok.contains("\"accepted\":true"))
  // Late duplicate mark_started for already-committed attempt MUST be rejected!
  let rej_dup = mc_audio_ost_cmd("mark_started", "ost_02_sunlit_moonmeadow", cur_att, false, 1100.0)
  assert_true(rej_dup.contains("\"accepted\":false"))
  // Stale mark_stopped with wrong attempt_id MUST be rejected!
  let rej_stop = mc_audio_ost_cmd("mark_stopped", "ost_02_sunlit_moonmeadow", cur_att + 7, false, 0.0)
  assert_true(rej_stop.contains("\"accepted\":false"))
  // Owned mark_stopped MUST succeed!
  let ok_stop = mc_audio_ost_cmd("mark_stopped", "ost_02_sunlit_moonmeadow", cur_att, false, 0.0)
  assert_true(ok_stop.contains("\"accepted\":true"))

  // 10. Conservative 2-deck + polyphony-normalized headroom plan fields (`R1-02`)
  assert_true(hr.contains("\"sfxMaxConcurrentVoices\":4"))
  assert_true(hr.contains("\"directOstTwoDeckPeakLinear\":0.329"))
  assert_true(hr.contains("\"webaudioWorstCasePeakLinear\":0.547"))
  assert_true(hr.contains("\"combinedPeakLinear\":0.876"))

  // 11. Shared frame_seq DOM accumulation & timestamp tracking (`R1-04` / `N-3`)
  mc_host_reset_pacing_peaks()
  mc_host_report_frame_dom(100, 1.25, 5000.0)
  mc_host_report_frame_dom(100, 2.0, 5002.0)
  mc_host_report_frame_dom(101, 0.75, 5018.0)
  let tel = mc_autosave_telemetry()
  assert_true(tel.contains("\"maxFrameDomMs\":3.25"))
  assert_true(tel.contains("\"maxFrameDomPerfMs\":5002"))
  assert_true(tel.contains("\"currentFrameSeq\":101"))

  // 12. Immutable SFX queue ID & 350 ms deadline across decode-in-flight (`R3-02`)
  let _ = mc_audio_drain_sfx(900000.0, true)
  let q1 = mc_audio_admit_sfx(7001, "mine_stone", 1000.0, false, 1.0, 1.0, false, 0.0, 0.0, 0.0)
  assert_true(q1.contains("\"disposition\":\"Queued\""))
  // Drain at t=1250 while mine_stone is still decoding: MUST stay queued with original ID & deadline!
  let d_hold = mc_audio_drain_sfx_ready(1250.0, true, "mine_stone")
  assert_eq(d_hold, "[]")
  // Drain at t=1500 (> 1000 + 350 ms) after decode finishes: MUST expire original ID and NEVER play!
  let d_exp = mc_audio_drain_sfx_ready(1500.0, true, "")
  assert_true(d_exp.contains("\"id\":7001"))
  assert_true(d_exp.contains("\"disposition\":\"Expired\""))
  assert_false(d_exp.contains("\"disposition\":\"Played\""))
  // Positive control: decode finishes within deadline (t=2250 <= 2000+350) -> plays original ID!
  let q2 = mc_audio_admit_sfx(7002, "step_stone", 2000.0, false, 1.0, 1.0, false, 0.0, 0.0, 0.0)
  assert_true(q2.contains("\"disposition\":\"Queued\""))
  assert_eq(mc_audio_drain_sfx_ready(2150.0, true, "step_stone"), "[]")
  let d_ok = mc_audio_drain_sfx_ready(2250.0, true, "")
  assert_true(d_ok.contains("\"id\":7002"))
  assert_true(d_ok.contains("\"disposition\":\"Played\""))
}

///|
/// Steps the gate at 20 Hz from `t0` for `secs` seconds with a fixed zone; returns the end time.
fn gate_hold(
  gate : OstZoneGate,
  t0 : Double,
  secs : Double,
  zone : String,
  x : Double,
) -> Double {
  let n = (secs * 20.0 + 0.5).to_int()
  let mut t = t0
  for i = 0; i < n; i = i + 1 {
    t = t0 + (i + 1).to_double() * 0.05
    let _ = gate.step(t, zone, x, 30.0, 0.0)
  }
  t
}

///|
test "music zone gate: a biome that flips every second for 8 s never switches the music" {
  let meadow = ost_zone_track("Moonmeadow")
  let pine = ost_zone_track("Silverpine Highlands")
  let canyon = ost_zone_track("Starlight Canyon")
  assert_true(meadow != pine && pine != canyon && meadow != canyon)
  let gate = OstZoneGate::new()
  // World entry takes the zone at once.
  assert_eq(gate.step(0.0, meadow, 100.0, 30.0, 0.0), meadow)
  let mut t = 0.0
  for leg = 0; leg < 8; leg = leg + 1 {
    let zone = if leg % 2 == 0 { pine } else { meadow }
    t = gate_hold(gate, t, 1.0, zone, 100.0 + leg.to_double())
    assert_eq(gate.committed, meadow)
  }
  assert_eq(gate.switches, 0)
  // Positive control: the same gate does switch after 5 s of unbroken presence, once.
  let t1 = gate_hold(gate, t, 4.4, pine, 108.0)
  assert_eq(gate.committed, meadow)
  let t2 = gate_hold(gate, t1, 0.6, pine, 108.0)
  assert_eq(gate.committed, pine)
  assert_eq(gate.switches, 1)
  let _ = gate_hold(gate, t2, 3.0, pine, 108.0)
  assert_eq(gate.switches, 1)
}

///|
test "music zone gate: 10 s cooldown after a switch, then the waiting zone takes over" {
  let meadow = ost_zone_track("Moonmeadow")
  let pine = ost_zone_track("Silverpine")
  let gate = OstZoneGate::new()
  let _ = gate.step(0.0, meadow, 0.0, 30.0, 0.0)
  let t1 = gate_hold(gate, 0.0, 5.0, pine, 1.0)
  assert_eq(gate.switches, 1)
  // Back in the meadow for 9 s: dwell is met after 4.5 s but the cooldown still holds.
  let t2 = gate_hold(gate, t1, 9.0, meadow, 2.0)
  assert_eq(gate.committed, pine)
  assert_eq(gate.switches, 1)
  // The cooldown ends 10 s after the switch at about 4.5 s.
  let _ = gate_hold(gate, t2, 1.0, meadow, 2.0)
  assert_eq(gate.committed, meadow)
  assert_eq(gate.switches, 2)
  // The same call repeated changes nothing.
  let before = gate.switches
  let _ = gate.step(gate.last_now, meadow, 2.0, 30.0, 0.0)
  let _ = gate.step(gate.last_now, meadow, 2.0, 30.0, 0.0)
  assert_eq(gate.switches, before)
}

///|
test "music zone gate: teleport, reset and a backwards clock take the place at once; a cave mouth does not flip" {
  let meadow = ost_zone_track("Moonmeadow")
  let pine = ost_zone_track("Silverpine Highlands")
  let canyon = ost_zone_track("Starlight Canyon")
  let gate = OstZoneGate::new()
  let _ = gate.step(0.0, meadow, 0.0, 30.0, 0.0)
  // 23 m is a long stride, not a teleport: the gate still holds.
  assert_eq(gate.step(0.1, pine, 23.0, 30.0, 0.0), meadow)
  // A QA teleport (over 24 m) is immediate and does not count as a place-driven switch.
  assert_eq(gate.step(0.2, pine, 500.0, 30.0, 0.0), pine)
  assert_eq(gate.switches, 0)
  // A straight drop of 25 m into a cave is a teleport too.
  assert_eq(gate.step(0.3, OST_CAVE_TRACK, 500.0, 5.0, 0.0), OST_CAVE_TRACK)
  // New world.
  gate.reset()
  assert_eq(gate.step(0.4, meadow, 500.0, 5.0, 0.0), meadow)
  // Clock restart.
  assert_eq(gate.step(0.1, canyon, 500.0, 5.0, 0.0), canyon)
  assert_eq(gate.switches, 0)
  // Non-finite input leaves the gate as it is.
  assert_eq(gate.step(0.0 / 0.0, meadow, 500.0, 5.0, 0.0), canyon)
  // Walking through a cave mouth and back within 4.5 s does not flip the music.
  let cave_gate = OstZoneGate::new()
  let _ = cave_gate.step(0.0, meadow, 0.0, 30.0, 0.0)
  let mut t = 0.0
  for leg = 0; leg < 4; leg = leg + 1 {
    let zone = if leg % 2 == 0 { OST_CAVE_TRACK } else { meadow }
    t = gate_hold(cave_gate, t, 1.5, zone, leg.to_double())
    assert_eq(cave_gate.committed, meadow)
  }
  assert_eq(cave_gate.switches, 0)
  let _ = gate_hold(cave_gate, t, 5.0, OST_CAVE_TRACK, 4.0)
  assert_eq(cave_gate.committed, OST_CAVE_TRACK)
  assert_eq(cave_gate.switches, 1)
}

///|
test "music zone clock: mc_step advances it by the frame time, capped at 0.25 s, and never backwards" {
  let st = get_or_init_state()
  let t0 = st.ost_clock_sec
  for i = 0; i < 20; i = i + 1 {
    let _ = mc_step(0.05, 0.0, 0.0, 0.0, 0.0, 0.0, false, false, 0.0, 0)
  }
  assert_true((st.ost_clock_sec - t0 - 1.0).abs() < 1.0e-9)
  let _ = mc_step(3.0, 0.0, 0.0, 0.0, 0.0, 0.0, false, false, 0.0, 0)
  assert_true((st.ost_clock_sec - t0 - 1.25).abs() < 1.0e-9)
  let _ = mc_step(-1.0, 0.0, 0.0, 0.0, 0.0, 0.0, false, false, 0.0, 0)
  let _ = mc_step(0.0, 0.0, 0.0, 0.0, 0.0, 0.0, false, false, 0.0, 0)
  assert_true((st.ost_clock_sec - t0 - 1.25).abs() < 1.0e-9)
}
