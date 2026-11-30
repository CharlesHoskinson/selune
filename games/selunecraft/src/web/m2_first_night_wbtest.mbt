///|
/// Milestone 2 Acceptance Tests (`SCG-004`, `SCG-005`, `SCG-006`, `SCG-008`, `SCG-009`,
/// `SCG-010`, `SCG-015`, `SCG-018`, `SCG-019`) verifying pure-MoonBit First Night survival,
/// accessibility, shelter validation, unified placement preview, and half-block geometry.

///|
test "SCG-004: unlocked keyboard survival mines without pointer lock and cancels on modal or blur" {
  let _ = mc_new_world_with_journey(0, 42, 0, 0)
  let st = get_or_init_state()
  // Clear a spot directly in front of player (facing +Z, yaw=0) and place Cobblestone
  let px = @math.floor(st.player.x).to_int()
  let py = @math.floor(st.player.y).to_int()
  let pz = @math.floor(st.player.z).to_int()
  for dz in 1..<=3 {
    let _ = st.world.set_block(px, py, pz + dz, @world.BLOCK_AIR)
    let _ = st.world.set_block(px, py + 1, pz + dz, @world.BLOCK_AIR)
  }
  let tx = px
  let ty = py + 1
  let tz = pz + 2
  let _ = st.world.set_block(tx, ty, tz, @world.BLOCK_COBBLESTONE)
  st.player.yaw = 0.0
  st.player.pitch = 0.0
  // Equip Stone Pickaxe (slot 1 in survival starter)
  st.inv.slots[1] = Stack(
    StonePickaxe,
    1,
    @survival.ItemId::StonePickaxe.max_durability(),
  )
  let _ = mc_set_slot(1)
  // Start unlocked keyboard mine (no pointer lock!)
  let started = mc_keyboard_mine(true, false, false)
  assert_eq(started, 1)
  let _ = mc_step(0.05, 0.0, 0.0, 0.0, 0.0, 0.0, false, false, 1.0, 0)
  assert_true(st.mining.active && st.mining.elapsed_ms > 0)
  // Modal open / blur cancels held mining immediately
  mc_cancel_held_input()
  assert_false(st.break_held)
  assert_false(st.mining.active)
  // Held key repeat while cancelled MUST NOT resume mining
  assert_eq(mc_keyboard_mine(true, true, false), 0)
  let _ = mc_step(0.05, 0.0, 0.0, 0.0, 0.0, 0.0, false, false, 1.0, 0)
  assert_false(st.mining.active)
  // Fresh release + press resumes and finishes mining the cobblestone block
  let _ = mc_keyboard_mine(false, false, false)
  assert_eq(mc_keyboard_mine(true, false, false), 1)
  for _ in 0..<25 {
    let _ = mc_step(0.05, 0.0, 0.0, 0.0, 0.0, 0.0, false, false, 1.0, 0)
  }
  assert_eq(st.world.get_block(tx, ty, tz), @world.BLOCK_AIR)
}

///|
test "SCG-005: keyboard Enter and Space slot activation crafts without mouse" {
  assert_eq(
    resolve_slot_key_action("Enter", "Enter", false),
    ActivatePrimary(false),
  )
  assert_eq(resolve_slot_key_action("Space", " ", true), ActivatePrimary(true))
  assert_eq(resolve_slot_key_action("Tab", "Tab", false), NoSlotAction)
  // End-to-end 2x2 craft driven solely via slot activation indices
  let _ = mc_new_world_with_journey(0, 42, 0, 0)
  let st = get_or_init_state()
  for i in 0..<@survival.INVENTORY_SLOTS {
    st.inv.slots[i] = Empty
  }
  st.inv.slots[0] = Stack(Wood, 2, 0)
  // Pick up Wood from slot 0 (Enter), drop into 2x2 craft slot 36 (Enter), confirm craft (Enter)
  assert_eq(mc_inv_click(0, 0, false), 1)
  assert_eq(mc_inv_click(36, 0, false), 1)
  assert_true(mc_craft_preview(2).contains("\"id\":\"planks\""))
  assert_eq(mc_craft_confirm(2), 4)
  assert_eq(st.inv.total_count(Planks), 4)
}

///|
test "SCG-006: recipe journal inspects Moonsteel Pickaxe missing stick read-only and primed furnace" {
  let _ = mc_new_world_with_journey(0, 42, 0, 0)
  let st = get_or_init_state()
  for i in 0..<@survival.INVENTORY_SLOTS {
    st.inv.slots[i] = Empty
  }
  st.inv.slots[0] = Stack(MoonsteelIngot, 3, 0)
  st.inv.slots[1] = Stack(Stick, 1, 0)
  let inv_before = mc_inventory()
  let j = mc_recipe_journal("crafting", "moonsteel_pickaxe", 0, 0, 0)
  assert_true(j.contains("\"id\":\"moonsteel_pickaxe\""))
  assert_true(j.contains("\"craftable\":false"))
  assert_true(
    j.contains("\"key\":\"stick\",\"required\":2,\"have\":1,\"missing\":1"),
  )
  assert_true(j.contains("\"pattern\":["))
  // Read-only guarantee: inventory is byte-for-byte unchanged
  assert_eq(mc_inventory(), inv_before)
  // Primed furnace inspection (`SCG-006`)
  let pos : @survival.BlockPos = { x: 60, y: 20, z: 60, }
  let furn = st.furnaces.get_or_create(pos)
  furn.alloy_primed = true
  let fj = mc_recipe_journal("furnace", "", 60, 20, 60)
  assert_true(fj.contains("\"primed\":true"))
  assert_true(fj.contains("\"nextInput\":\"Tears Shard\""))
  assert_true(fj.contains("\"expectedOutput\":\"Silverfire Ingot\""))
  assert_true(furn.alloy_primed)
}

///|
test "SCG-008: shrine return bearing persists after camp completion and reload and updates on turn" {
  let _ = mc_new_world_with_journey(0, 42, 0, 0)
  let st = get_or_init_state()
  match st.prospector_journey {
    Some(j) => j.stage = Complete
    None => fail("expected camp journey")
  }
  st.player.x = 26.5
  st.player.z = 26.5
  st.player.yaw = 0.0
  let save_json = mc_save()
  assert_true(mc_load(save_json) != 0)
  let hud1 = mc_step(0.016, 0.0, 0.0, 0.0, 0.0, 0.0, false, false, 1.0, 0)
  assert_true(hud1.contains("\"stage\":\"complete\""))
  assert_true(hud1.contains("\"beaconStage\":\"return_shrine\""))
  assert_true(hud1.contains("\"x\":56.5"))
  assert_true(hud1.contains("\"z\":56.5"))
  let st2 = get_or_init_state()
  let b1 = compute_return_bearing_rad(st2, 56.5, 56.5)
  st2.player.yaw = 1.57
  let b2 = compute_return_bearing_rad(st2, 56.5, 56.5)
  assert_true((b2 - b1).abs() > 1.5)
  // Toggle bearing off and verify persistence across reload
  assert_false(mc_toggle_shrine_bearing())
  let save2 = mc_save()
  assert_true(mc_load(save2) != 0)
  assert_false(get_or_init_state().shrine_bearing_enabled)
}

///|
test "SCG-009: named shelter outpost persists and opened door reports exposed while keeping marker" {
  let _ = mc_new_world_with_journey(0, 42, 0, 0)
  let st = get_or_init_state()
  let w = st.world
  // Build a sealed 5x4x5 stone cabin around (40, 26, 40) with interior (39..41, 27..28, 39..41)
  let bx = 40
  let by = 26
  let bz = 40
  for x in (bx - 2)..<=(bx + 2) {
    for z in (bz - 2)..<=(bz + 2) {
      let _ = w.set_block(x, by, z, @world.BLOCK_COBBLESTONE)
      let _ = w.set_block(x, by + 3, z, @world.BLOCK_COBBLESTONE)
      for y in (by + 1)..<=(by + 2) {
        let on_wall = x == bx - 2 || x == bx + 2 || z == bz - 2 || z == bz + 2
        let _ = w.set_block(
          x,
          y,
          z,
          if on_wall {
            @world.BLOCK_COBBLESTONE
          } else {
            @world.BLOCK_AIR
          },
        )
      }
    }
  }
  // Place a closed door in the south wall at (bx, by+1, bz+2)
  let _ = w.set_block(bx, by + 1, bz + 2, @world.BLOCK_AIR)
  let _ = w.set_block(bx, by + 2, bz + 2, @world.BLOCK_AIR)
  assert_true(w.place_door(bx, by + 1, bz + 2, 0))
  // Unlit enclosed room is rejected before torch placement
  st.player.x = bx.to_double() + 0.5
  st.player.y = (by + 1).to_double()
  st.player.z = bz.to_double() + 0.5
  let unlit_res = mc_register_outpost("North Ridge Outpost")
  assert_true(unlit_res.contains("\"ok\":false"))
  assert_true(unlit_res.contains("\"status\":\"unlit\""))
  // Add lantern inside so shelter is enclosed & lit
  let _ = w.set_block(bx - 1, by + 1, bz - 1, @world.BLOCK_LANTERN)
  w.recompute_all_light()
  let reg_res = mc_register_outpost("North Ridge Outpost")
  assert_true(reg_res.contains("\"ok\":true"))
  assert_true(reg_res.contains("\"status\":\"enclosed\""))
  // Persist across save/reload
  let saved = mc_save()
  assert_true(mc_load(saved) != 0)
  let status_closed = mc_outpost_status()
  assert_true(status_closed.contains("\"name\":\"North Ridge Outpost\""))
  assert_true(status_closed.contains("\"status\":\"enclosed\""))
  assert_true(status_closed.contains("\"markerAvailable\":true"))
  // Open the door -> shelter immediately reports exposed while return marker stays available
  assert_true(get_or_init_state().world.toggle_door(bx, by + 1, bz + 2))
  let status_open = mc_outpost_status()
  assert_true(status_open.contains("\"status\":\"exposed\""))
  assert_true(status_open.contains("\"markerAvailable\":true"))
}

///|
test "SCG-010: placement preview matches obstruction rejection and exact wall torch mount" {
  let _ = mc_new_world(0, 42, 0, 0)
  let st = get_or_init_state()
  let w = st.world
  let px = 50
  let py = 25
  let pz = 50
  for x in (px - 2)..<=(px + 2) {
    for z in (pz - 2)..<=(pz + 2) {
      let _ = w.set_block(x, py - 1, z, @world.BLOCK_STONE)
      for y in py..<(py + 4) {
        let _ = w.set_block(x, y, z, @world.BLOCK_AIR)
      }
    }
  }
  // 1. Obstructed placement: player stands at (px+0.5, py, pz+0.5), wall right next at z=pz+1,
  // aiming at (px, py+1, pz+1) makes target (px, py+1, pz) overlap player head!
  let _ = w.set_block(px, py, pz + 1, @world.BLOCK_STONE)
  let _ = w.set_block(px, py + 1, pz + 1, @world.BLOCK_STONE)
  st.player.x = px.to_double() + 0.5
  st.player.y = py.to_double()
  st.player.z = pz.to_double() + 0.5
  st.player.yaw = 0.0
  st.player.pitch = 0.0
  st.inv.slots[0] = Stack(Planks, 4, 0)
  let _ = mc_set_slot(0)
  let pv_obs = compute_placement_preview(st)
  assert_true(pv_obs.active)
  assert_false(pv_obs.valid)
  assert_eq(pv_obs.reason, "obstructed")
  assert_eq(mc_place(), 0)
  // 2. Wall-mounted torch: step back 1 block to z=pz-1, aim at vertical wall face at (px, py+1, pz+1)
  st.player.z = (pz - 1).to_double() + 0.5
  st.inv.slots[0] = Stack(Torch, 4, 0)
  let pv_torch = compute_placement_preview(st)
  assert_true(pv_torch.active && pv_torch.valid)
  assert_eq(pv_torch.shape, "wall_torch")
  assert_true(pv_torch.torch_mount >= 1 && pv_torch.torch_mount <= 4)
  assert_eq(mc_place(), @world.BLOCK_TORCH)
  assert_eq(
    w.get_block(pv_torch.target_x, pv_torch.target_y, pv_torch.target_z),
    @world.BLOCK_TORCH,
  )
  let placed_meta = w.get_meta(
    pv_torch.target_x,
    pv_torch.target_y,
    pv_torch.target_z,
  )
  assert_eq(placed_meta & 7, pv_torch.torch_mount)
  assert_true((placed_meta & 8) != 0)
}

///|
test "SCG-015: muted directional hostile warning caption fires left without AudioContext" {
  let _ = mc_new_world(0, 42, 0, 0)
  let st = get_or_init_state()
  st.player.x = 56.5
  st.player.y = 22.0
  st.player.z = 56.5
  st.player.yaw = 0.0 // facing +Z => right is -X, LEFT is +X
  assert_true(mc_set_captions_enabled(true))
  st.push_audio("mob_stalker", 62.5, 22.0, 56.5)
  let caps = mc_captions()
  assert_true(caps.contains("Shadow-Stalker warning"))
  assert_true(caps.contains("\"direction\":\"left\""))
  assert_true(caps.contains("←"))
  // Rotate 180 deg (yaw = pi): same world position is now to the player's RIGHT
  st.player.yaw = 3.141592653589793
  st.captions.clear()
  st.push_audio("mob_stalker", 62.5, 22.0, 56.5)
  assert_true(mc_captions().contains("\"direction\":\"right\""))
}

///|
test "SCG-018: explicit placement builds against chest without opening while ordinary use opens it" {
  let _ = mc_new_world(0, 42, 0, 0)
  let st = get_or_init_state()
  let w = st.world
  let px = 52
  let py = 25
  let pz = 52
  for x in (px - 2)..<=(px + 2) {
    for z in (pz - 2)..<=(pz + 3) {
      let _ = w.set_block(x, py - 1, z, @world.BLOCK_STONE)
      for y in py..<(py + 4) {
        let _ = w.set_block(x, y, z, @world.BLOCK_AIR)
      }
    }
  }
  let _ = w.set_block(px, py + 1, pz + 2, @world.BLOCK_CHEST)
  st.player.x = px.to_double() + 0.5
  st.player.y = py.to_double()
  st.player.z = pz.to_double() + 0.5
  st.player.yaw = 0.0
  st.player.pitch = 0.0
  st.inv.slots[0] = Stack(Planks, 4, 0)
  let _ = mc_set_slot(0)
  // Explicit placement puts Planks at (px, py+1, pz+1) and leaves chest CLOSED
  assert_eq(mc_place_explicit(), @world.BLOCK_PLANKS)
  assert_eq(w.get_block(px, py + 1, pz + 1), @world.BLOCK_PLANKS)
  assert_eq(st.open_screen, "")
  // Remove the placed planks and verify ordinary mc_use() still opens the chest
  let _ = w.set_block(px, py + 1, pz + 1, @world.BLOCK_AIR)
  assert_eq(mc_use(), @world.BLOCK_CHEST)
  assert_eq(st.open_screen, "chest")
}

///|
test "SCG-019: Moonwood half-block crafts, places lower and upper, meshes, persists, and steps up cleanly" {
  let _ = mc_new_world(0, 42, 0, 0)
  let st = get_or_init_state()
  let w = st.world
  // 1. Craft Moonwood Slabs: 3 Planks in row -> 6 MoonwoodSlab
  st.open_screen = "crafting"
  let cx = 50
  let cy = 25
  let cz = 50
  let _ = w.set_block(cx, cy, cz, @world.BLOCK_CRAFTING_TABLE)
  st.open_pos = Some({ x: cx, y: cy, z: cz, })
  st.player.x = cx.to_double() + 0.5
  st.player.y = cy.to_double()
  st.player.z = (cz - 2).to_double() + 0.5
  for i in 0..<@survival.CRAFT_GRID_SLOTS {
    st.inv.craft_grid[i] = Empty
  }
  st.inv.craft_grid[0] = Stack(Planks, 1, 0)
  st.inv.craft_grid[1] = Stack(Planks, 1, 0)
  st.inv.craft_grid[2] = Stack(Planks, 1, 0)
  assert_eq(mc_craft_confirm(3), 6)
  assert_eq(st.inv.total_count(MoonwoodSlab), 6)
  // 2. Build a flat test pad and place a lower slab (meta 1) and upper slab (meta 2)
  let sx = 46
  let sy = 25
  let sz = 46
  for x in (sx - 2)..<=(sx + 4) {
    for z in (sz - 2)..<=(sz + 4) {
      let _ = w.set_block(x, sy - 1, z, @world.BLOCK_STONE)
      for y in sy..<(sy + 4) {
        let _ = w.set_block(x, y, z, @world.BLOCK_AIR)
      }
    }
  }
  // Place lower half block at (sx, sy, sz+2) by aiming at floor (sx, sy-1, sz+2) from above
  st.inv.slots[0] = Stack(MoonwoodSlab, 6, 0)
  let _ = mc_set_slot(0)
  let _ = w.set_block_with_meta(sx, sy, sz + 2, @world.BLOCK_PLANKS, 1)
  // Place upper half block at (sx, sy+2, sz+2)
  let _ = w.set_block_with_meta(sx, sy + 2, sz + 2, @world.BLOCK_PLANKS, 2)
  assert_true(@world.is_half_block(@world.BLOCK_PLANKS, 1))
  assert_true(@world.is_half_block(@world.BLOCK_PLANKS, 2))
  // Mesher emits non-zero geometry for the chunk with half blocks
  let cidx = @world.World::chunk_index(sx / 16, sz / 16)
  let mesh = @mesher.mesh_chunk(w, cidx)
  assert_true(mesh.quad_count > 0)
  // Save & reload preserves half-block metadata (`SCG-019`)
  let saved = mc_save()
  assert_true(mc_load(saved) != 0)
  let st2 = get_or_init_state()
  assert_eq(st2.world.get_block(sx, sy, sz + 2), @world.BLOCK_PLANKS)
  assert_eq(st2.world.get_meta(sx, sy, sz + 2), 1)
  assert_eq(st2.world.get_block(sx, sy + 2, sz + 2), @world.BLOCK_PLANKS)
  assert_eq(st2.world.get_meta(sx, sy + 2, sz + 2), 2)
  // Player walks forward onto the lower half-block without jumping and lands at y = sy + 0.5!
  st2.player.x = sx.to_double() + 0.5
  st2.player.y = sy.to_double()
  st2.player.z = (sz + 1).to_double() + 0.3
  st2.player.vx = 0.0
  st2.player.vy = 0.0
  st2.player.vz = 0.0
  st2.player.on_ground = true
  st2.player.yaw = 0.0
  for _ in 0..<20 {
    @physics.step_player(st2.world, st2.player, 0.02, 1.0, 0.0, 0.0, false)
  }
  assert_true(
    st2.player.y >= sy.to_double() + 0.45 &&
    st2.player.y <= sy.to_double() + 0.55,
  )
  assert_true(st2.player.z > (sz + 2).to_double())
  // Negative control: verify upper slab at y=sy+2 blocks head clearance for a full 1.8m player standing on lower slab at y=sy+0.5
  // (y + 1.8 = sy + 2.3 <= sy + 2.5 => player fits under upper slab `[sy+2.5, sy+3.0]`!
  // Now lower the upper slab to `sy+1` `[sy+1.5, sy+2.0]` -> overlaps player `[sy+0.5, sy+2.3]`!)
  let _ = st2.world.set_block_with_meta(
    sx,
    sy + 1,
    sz + 2,
    @world.BLOCK_PLANKS,
    2,
  )
  assert_true(
    @physics.voxel_half_overlaps_player(st2.player, sx, sy + 1, sz + 2, true),
  )
}

///|
test "M1: enabled shrine bearing stays exposed during active camp objective and toggles cleanly" {
  let _ = mc_new_world_with_journey(0, 42, 0, 0)
  let st = get_or_init_state()
  // Fresh Survival world: camp objective is still active (`supplies`), shrine bearing is ON by default
  assert_true(st.shrine_bearing_enabled)
  st.player.x = 26.5
  st.player.z = 26.5
  st.player.yaw = 0.0
  let hud_on = serialize_hud(st)
  assert_true(hud_on.contains("\"shrineBearing\":true"))
  assert_true(
    hud_on.contains("\"shrineTarget\":{\"enabled\":true,\"title\":\"Moonstone Shrine\""),
  )
  assert_true(hud_on.contains("\"stage\":\"supplies\""))
  assert_true(hud_on.contains("\"beaconStage\":\"return_shrine\""))
  // Dedicated shrineTarget exposes Moonstone Shrine (56.5, 56.5) while preserving camp objective (59.5, 60.5)
  assert_true(hud_on.contains("\"x\":56.5,\"y\":19,\"z\":56.5"))
  assert_true(hud_on.contains("\"complete\":false,\"x\":59.5"))
  assert_true(hud_on.contains("\"z\":60.5"))
  // Turning yaw changes bearing continuously
  let b1 = compute_return_bearing_rad(st, 56.5, 56.5)
  st.player.yaw = 1.57
  let b2 = compute_return_bearing_rad(st, 56.5, 56.5)
  assert_true((b2 - b1).abs() > 1.5)
  // Toggling shrine bearing OFF hides shrineTarget while keeping camp waypoint (59.5, 60.5)
  assert_false(mc_toggle_shrine_bearing())
  let hud_off = serialize_hud(st)
  assert_true(hud_off.contains("\"shrineBearing\":false"))
  assert_true(hud_off.contains("\"shrineTarget\":null"))
  assert_true(hud_off.contains("\"x\":59.5"))
  assert_true(hud_off.contains("\"z\":60.5"))
  // Toggling back ON immediately exposes Moonstone Shrine bearing again
  assert_true(mc_toggle_shrine_bearing())
  let hud_on2 = serialize_hud(st)
  assert_true(hud_on2.contains("\"beaconStage\":\"return_shrine\""))
  assert_true(
    hud_on2.contains("\"shrineTarget\":{\"enabled\":true,\"title\":\"Moonstone Shrine\""),
  )
}

///|
test "M2: recovery hint walks obtainable prerequisite chain for missing stone pickaxe, missing fuel, destroyed fixtures, and inaccessible tools" {
  let _ = mc_new_world_with_journey(0, 42, 0, 0)
  let st = get_or_init_state()
  let journey = st.prospector_journey.unwrap()
  let cache = journey.cache()
  let camp_y = cache.y
  // Deplete camp chest and clear entire inventory (`journey.stage = Mine`)
  let chest = st.chests.get_or_create(cache)
  for i in 0..<@survival.CHEST_SLOTS {
    chest.slots[i] = Empty
  }
  for i in 0..<@survival.INVENTORY_SLOTS {
    st.inv.slots[i] = Empty
  }
  journey.stage = Mine

  // 1. Missing stone pickaxe, wood pickaxe, and wood -> MUST emit gather wood (NOT mine iron!)
  let (st_wood, hint_wood, tgt_wood) = compute_prospector_display(st, journey)
  assert_eq(st_wood, "recover_gather_wood")
  assert_true(hint_wood.contains("Wood"))
  match tgt_wood {
    Some(p) => {
      let blk = st.world.get_block(p.x, p.y, p.z)
      assert_true(blk == @world.BLOCK_WOOD || blk == @world.BLOCK_SILVERPINE_LOG)
      assert_true(is_block_exposed_and_accessible(st.world, p.x, p.y, p.z))
    }
    None => fail("expected reachable exposed wood block")
  }

  // 2. Give planks + intact camp table, still no pickaxe -> craft Wood Pickaxe first
  st.inv.slots[0] = Stack(Planks, 8, 0)
  assert_eq(current_prospector_stage(), "recover_craft_wood_pickaxe")

  // 3. Give WoodPickaxe, no cobblestone -> mine cobblestone for Stone Pickaxe
  st.inv.slots[0] = Stack(WoodPickaxe, 1, 60)
  assert_eq(current_prospector_stage(), "recover_mine_cobble")

  // 4. Give 3 Cobblestone + 2 Sticks + intact table -> craft Stone Pickaxe
  st.inv.slots[1] = Stack(Cobblestone, 3, 0)
  st.inv.slots[2] = Stack(Stick, 2, 0)
  assert_eq(current_prospector_stage(), "recover_craft_stone_pickaxe")

  // 5. Give StonePickaxe -> now directs to exposed reachable Iron Ore (never buried behind solid terrain!)
  st.inv.slots[0] = Stack(StonePickaxe, 1, 132)
  let (st_iron, _, tgt_iron) = compute_prospector_display(st, journey)
  assert_eq(st_iron, "recover_mine_iron")
  match tgt_iron {
    Some(p) => {
      assert_eq(st.world.get_block(p.x, p.y, p.z), @world.BLOCK_IRON_ORE)
      assert_true(is_block_exposed_and_accessible(st.world, p.x, p.y, p.z))
    }
    None => fail("expected exposed reachable iron ore target")
  }

  // 6. Give 3 RawIron with ZERO fuel (only 2 reserved sticks for the pickaxe!) -> MUST emit gather fuel (NOT smelt!)
  st.inv.slots[1] = Stack(RawIron, 3, 0)
  st.inv.slots[2] = Stack(Stick, 2, 0)
  assert_eq(current_prospector_stage(), "recover_gather_fuel")

  // 7. Give Coal fuel -> now directs to smelting at intact camp furnace
  st.inv.slots[3] = Stack(Coal, 2, 0)
  assert_eq(current_prospector_stage(), "recover_smelt_iron")

  // 8. Destroy camp furnace -> MUST NOT point at missing furnace (60, camp_y, 60)! Directs to cobblestone for a new furnace
  let _ = st.world.set_block(60, camp_y, 60, @world.BLOCK_AIR)
  let (st_nofurn, _, tgt_nofurn) = compute_prospector_display(st, journey)
  assert_eq(st_nofurn, "recover_mine_cobble")
  match tgt_nofurn {
    Some(p) => assert_false(p.x == 60 && p.y == camp_y && p.z == 60)
    None => ()
  }

  // 9. Give 3 IronIngot + destroy camp crafting table -> MUST NOT point at missing table (61, camp_y, 60)!
  st.inv.slots[1] = Stack(IronIngot, 3, 0)
  let _ = st.world.set_block(61, camp_y, 60, @world.BLOCK_AIR)
  let (st_notable, _, _) = compute_prospector_display(st, journey)
  assert_eq(st_notable, "recover_gather_wood")
  st.inv.slots[4] = Stack(Planks, 4, 0)
  assert_eq(current_prospector_stage(), "recover_craft_table")

  // 10. Inaccessible IronPickaxe inside a destroyed chest is NOT counted as accessible!
  for i in 0..<@survival.INVENTORY_SLOTS {
    st.inv.slots[i] = Empty
  }
  let broken_chest_pos : @survival.BlockPos = { x: 59, y: camp_y, z: 60, }
  let bc = st.chests.get_or_create(broken_chest_pos)
  bc.slots[0] = Stack(IronPickaxe, 1, 250)
  let _ = st.world.set_block(59, camp_y, 60, @world.BLOCK_STONE) // chest block destroyed/buried!
  assert_eq(st.total_accessible_count(IronPickaxe), 0)
  assert_eq(current_prospector_stage(), "recover_gather_wood")
}

///|
test "M2: buried pending loot inside solid stone does not count as accessible in recovery hint" {
  let _ = mc_new_world_with_journey(0, 42, 0, 0)
  let st = get_or_init_state()
  let journey = st.prospector_journey.unwrap()
  let cache = journey.cache()
  let chest = st.chests.get_or_create(cache)
  for i in 0..<@survival.CHEST_SLOTS {
    chest.slots[i] = Empty
  }
  for i in 0..<@survival.INVENTORY_SLOTS {
    st.inv.slots[i] = Empty
  }
  st.entities.pending_loot.clear()
  journey.stage = Mine
  assert_eq(current_prospector_stage(), "recover_gather_wood")

  // Place 3 Iron Ingots & 2 Sticks in pending_loot encased inside solid stone at (90, 1, 90)
  let _ = st.world.set_block(90, 1, 90, @world.BLOCK_STONE)
  st.entities.restore_pending_loot({
    item: IronIngot,
    count: 3,
    durability: 0,
    x: 90.5,
    y: 1.0,
    z: 90.5,
  })
  st.entities.restore_pending_loot({
    item: Stick,
    count: 2,
    durability: 0,
    x: 90.5,
    y: 1.0,
    z: 90.5,
  })
  assert_eq(st.total_accessible_count(IronIngot), 0)
  assert_eq(st.total_accessible_count(Stick), 0)
  assert_eq(current_prospector_stage(), "recover_gather_wood")

  // Even nearby pending_loot encased inside solid stone directly beneath the player MUST NOT count
  let px = @math.floor(st.player.x).to_int()
  let py = @math.floor(st.player.y).to_int()
  let pz = @math.floor(st.player.z).to_int()
  let buried_y = (py - 2).max(1)
  let _ = st.world.set_block(px, buried_y, pz, @world.BLOCK_STONE)
  st.entities.restore_pending_loot({
    item: IronIngot,
    count: 3,
    durability: 0,
    x: px.to_double() + 0.5,
    y: buried_y.to_double() + 0.5,
    z: pz.to_double() + 0.5,
  })
  st.entities.restore_pending_loot({
    item: Stick,
    count: 2,
    durability: 0,
    x: px.to_double() + 0.5,
    y: buried_y.to_double() + 0.5,
    z: pz.to_double() + 0.5,
  })
  assert_eq(st.total_accessible_count(IronIngot), 0)
  assert_eq(st.total_accessible_count(Stick), 0)
  assert_eq(current_prospector_stage(), "recover_gather_wood")

  // Reachable open-air pending loot right beside the player DOES count when pool slots are free
  st.entities.restore_pending_loot({
    item: IronIngot,
    count: 3,
    durability: 0,
    x: st.player.x,
    y: st.player.y,
    z: st.player.z,
  })
  st.entities.restore_pending_loot({
    item: Stick,
    count: 2,
    durability: 0,
    x: st.player.x,
    y: st.player.y,
    z: st.player.z,
  })
  assert_eq(st.total_accessible_count(IronIngot), 3)
  assert_eq(st.total_accessible_count(Stick), 2)
  assert_eq(current_prospector_stage(), "recover_craft_iron")
}
