///|
/// Held-out black-box acceptance suite for SC2-009 (and SC2-011 dynamic block
/// simulation): hold-to-break hardness/4 crack stages, tier-gated drops & 5x
/// slow under-tier, durability wear monotonicity, water/sand/doors/torches.

///|
fn make_hit(bx : Int, by : Int, bz : Int, block_id : Int) -> @physics.RayHit {
  {
    hit: true,
    bx,
    by,
    bz,
    px: bx,
    py: by + 1,
    pz: bz,
    block_id,
    dist: 2.0,
  }
}

///|
test "sc2_009_stone_pickaxe_mines_iron_ore_through_4_crack_stages_and_wears_durability" {
  let w = @world.World::generate(42UL)
  let bx = 56
  let by = 28
  let bz = 58
  assert_true(w.set_block(bx, by, bz, @world.BLOCK_IRON_ORE))
  let inv = @survival.Inventory::new()
  inv.set_slot(0, Stack(StonePickaxe, 1, 132))
  let (req_ms, can_harvest) = @survival.calc_break_time(
    @world.BLOCK_IRON_ORE,
    inv.get_slot(0),
  )
  assert_true(can_harvest)
  assert_true(req_ms > 0)
  let expected_req = @world.block_hardness_ms(@world.BLOCK_IRON_ORE) / 4
  assert_eq(req_ms, expected_req)
  // Verify crack stages across 25%, 50%, 75%, 100%
  assert_eq(@survival.crack_stage(0, req_ms), 0)
  assert_eq(@survival.crack_stage(req_ms / 4, req_ms), 1)
  assert_eq(@survival.crack_stage(req_ms / 2, req_ms), 2)
  assert_eq(@survival.crack_stage((req_ms * 3) / 4, req_ms), 3)
  assert_eq(@survival.crack_stage(req_ms, req_ms), 4)
  // Step hold-to-break in small increments and observe stages 1..3 before breaking
  let bp = @survival.BreakProgress::new()
  let hit = make_hit(bx, by, bz, @world.BLOCK_IRON_ORE)
  let rng = @world.Xorshift64::new(11UL)
  let mut saw_stage1 = false
  let mut saw_stage2 = false
  let mut saw_stage3 = false
  let mut broken_id = 0
  let mut final_drops : Array[@survival.ItemDrop] = []
  let dt = 25
  for _ in 0..<200 {
    let (b, drops) = @survival.step_mining(
      bp,
      w,
      inv,
      0,
      Survival,
      true,
      hit,
      dt,
      rng,
    )
    if bp.stage == 1 {
      saw_stage1 = true
    } else if bp.stage == 2 {
      saw_stage2 = true
    } else if bp.stage == 3 {
      saw_stage3 = true
    }
    if b != 0 {
      broken_id = b
      final_drops = drops
      break
    }
  }
  assert_true(saw_stage1 && saw_stage2 && saw_stage3)
  assert_eq(broken_id, @world.BLOCK_IRON_ORE)
  assert_eq(w.get_block(bx, by, bz), @world.BLOCK_AIR)
  assert_eq(final_drops.length(), 1)
  assert_eq(final_drops[0].item, RawIron)
  assert_eq(final_drops[0].count, 1)
  // StonePickaxe durability decreased by exactly 1: 132 -> 131
  assert_eq(inv.get_slot(0), Stack(StonePickaxe, 1, 131))
}

///|
test "sc2_009_moving_crosshair_or_releasing_resets_break_progress" {
  let w = @world.World::generate(42UL)
  assert_true(w.set_block(50, 28, 50, @world.BLOCK_STONE))
  assert_true(w.set_block(51, 28, 50, @world.BLOCK_STONE))
  let inv = @survival.Inventory::new()
  inv.set_slot(0, Stack(WoodPickaxe, 1, 60))
  let (req_ms, _) = @survival.calc_break_time(
    @world.BLOCK_STONE,
    inv.get_slot(0),
  )
  let bp = @survival.BreakProgress::new()
  let rng = @world.Xorshift64::new(13UL)
  let hit1 = make_hit(50, 28, 50, @world.BLOCK_STONE)
  let hit2 = make_hit(51, 28, 50, @world.BLOCK_STONE)
  // Advance to 60% on block 1
  let sixty_pct = (req_ms * 60) / 100
  let (b1, _) = @survival.step_mining(
    bp,
    w,
    inv,
    0,
    Survival,
    true,
    hit1,
    sixty_pct,
    rng,
  )
  assert_eq(b1, 0)
  assert_eq(bp.elapsed_ms, sixty_pct)
  // Move crosshair to block 2: elapsed starts fresh at 0 + dt (50ms), NOT 60% + 50ms
  let (b2, _) = @survival.step_mining(
    bp,
    w,
    inv,
    0,
    Survival,
    true,
    hit2,
    50,
    rng,
  )
  assert_eq(b2, 0)
  assert_eq(bp.bx, 51)
  assert_eq(bp.elapsed_ms, 50)
  // Releasing break button resets progress completely
  let _ = @survival.step_mining(bp, w, inv, 0, Survival, false, hit2, 50, rng)
  assert_false(bp.active)
  assert_eq(bp.elapsed_ms, 0)
}

///|
test "sc2_009_under_tier_tool_is_5x_slower_and_drops_nothing" {
  let w = @world.World::generate(42UL)
  let bx = 52
  let by = 28
  let bz = 52
  assert_true(w.set_block(bx, by, bz, @world.BLOCK_MOONSTEEL_ORE))
  let (wood_ms, wood_ok) = @survival.calc_break_time(
    @world.BLOCK_MOONSTEEL_ORE,
    Stack(WoodPickaxe, 1, 60),
  )
  let (ms_ms, ms_ok) = @survival.calc_break_time(
    @world.BLOCK_MOONSTEEL_ORE,
    Stack(MoonsteelPickaxe, 1, 251),
  )
  assert_false(wood_ok)
  assert_true(ms_ok)
  // Under-tier takes 5x longer (ratio >= 5x relative to base hardness or tier-matched speed)
  let base_ms = @world.block_hardness_ms(@world.BLOCK_MOONSTEEL_ORE)
  assert_true(wood_ms == base_ms * 5 || wood_ms >= ms_ms * 5)
  // Breaking Moonsteel Ore with Wood Pickaxe breaks the block after wood_ms and drops nothing
  let inv = @survival.Inventory::new()
  inv.set_slot(0, Stack(WoodPickaxe, 1, 60))
  let bp = @survival.BreakProgress::new()
  let hit = make_hit(bx, by, bz, @world.BLOCK_MOONSTEEL_ORE)
  let rng = @world.Xorshift64::new(17UL)
  // Just before wood_ms it has NOT broken yet
  let (b_pre, _) = @survival.step_mining(
    bp,
    w,
    inv,
    0,
    Survival,
    true,
    hit,
    wood_ms - 1,
    rng,
  )
  assert_eq(b_pre, 0)
  assert_eq(w.get_block(bx, by, bz), @world.BLOCK_MOONSTEEL_ORE)
  // Completing the remaining 1 ms breaks the block with ZERO drops
  let (b_done, drops) = @survival.step_mining(
    bp,
    w,
    inv,
    0,
    Survival,
    true,
    hit,
    1,
    rng,
  )
  assert_eq(b_done, @world.BLOCK_MOONSTEEL_ORE)
  assert_eq(w.get_block(bx, by, bz), @world.BLOCK_AIR)
  assert_eq(drops.length(), 0)
}

///|
test "sc2_009_tool_breaks_at_zero_durability_monotonic_wear_and_drop_table" {
  let w = @world.World::generate(42UL)
  assert_true(w.set_block(54, 28, 54, @world.BLOCK_STONE))
  let inv = @survival.Inventory::new()
  // WoodPickaxe with durability 1 breaks 1 Stone -> slot becomes Empty and drops 1 Cobblestone
  inv.set_slot(0, Stack(WoodPickaxe, 1, 1))
  let (req_ms, can_harvest) = @survival.calc_break_time(
    @world.BLOCK_STONE,
    inv.get_slot(0),
  )
  assert_true(can_harvest)
  let bp = @survival.BreakProgress::new()
  let hit = make_hit(54, 28, 54, @world.BLOCK_STONE)
  let rng = @world.Xorshift64::new(19UL)
  let (b, drops) = @survival.step_mining(
    bp,
    w,
    inv,
    0,
    Survival,
    true,
    hit,
    req_ms,
    rng,
  )
  assert_eq(b, @world.BLOCK_STONE)
  assert_eq(inv.get_slot(0), Empty)
  assert_eq(drops.length(), 1)
  assert_eq(drops[0].item, Cobblestone)
  assert_eq(drops[0].count, 1)
  // Monotonic durability wear down to removal
  inv.set_slot(1, Stack(WoodPickaxe, 1, 5))
  let mut prev_dur = 5
  for _ in 0..<5 {
    @survival.wear_held_tool(inv, 1)
    match inv.get_slot(1) {
      Stack(WoodPickaxe, 1, dur) => {
        assert_eq(dur, prev_dur - 1)
        assert_true(dur > 0)
        prev_dur = dur
      }
      Empty => {
        assert_eq(prev_dur, 1)
        prev_dur = 0
      }
      _ => fail("unexpected slot state during tool wear")
    }
  }
  assert_eq(inv.get_slot(1), Empty)
  // Drop table checks
  let r2 = @world.Xorshift64::new(23UL)
  assert_eq(
    @survival.block_break_drops(@world.BLOCK_GRASS, true, 0, 0, 0, r2)[0].item,
    Dirt,
  )
  assert_eq(
    @survival.block_break_drops(@world.BLOCK_COAL_ORE, true, 0, 0, 0, r2)[0].item,
    Coal,
  )
  assert_eq(
    @survival.block_break_drops(@world.BLOCK_MOONSTEEL_ORE, true, 0, 0, 0, r2)[0].item,
    RawMoonsteel,
  )
  assert_eq(
    @survival.block_break_drops(@world.BLOCK_GLASS, true, 0, 0, 0, r2).length(),
    0,
  )
  // Tears Crystal drops 1..3 TearsShard
  for _ in 0..<30 {
    let td = @survival.block_break_drops(
      @world.BLOCK_TEARS_CRYSTAL,
      true,
      0,
      0,
      0,
      r2,
    )
    assert_eq(td.length(), 1)
    assert_eq(td[0].item, TearsShard)
    assert_true(td[0].count >= 1 && td[0].count <= 3)
  }
  // Leaves 5% Moonberry chance over 400 trials
  let mut berry_hits = 0
  for _ in 0..<400 {
    let ld = @survival.block_break_drops(@world.BLOCK_LEAVES, true, 0, 0, 0, r2)
    if ld.length() > 0 {
      assert_eq(ld[0].item, Moonberry)
      berry_hits += 1
    }
  }
  assert_true(berry_hits >= 5 && berry_hits <= 60)
  // Bedrock is unbreakable
  assert_false(@world.block_is_breakable(@world.BLOCK_BEDROCK))
  let bp_br = @survival.BreakProgress::new()
  let hit_br = make_hit(56, 0, 56, @world.BLOCK_BEDROCK)
  let (b_br, _) = @survival.step_mining(
    bp_br,
    w,
    inv,
    0,
    Survival,
    true,
    hit_br,
    999999,
    r2,
  )
  assert_eq(b_br, 0)
  assert_eq(w.get_block(56, 0, 56), @world.BLOCK_BEDROCK)
}

///|
test "sc2_011_dynamic_water_sand_doors_and_torches" {
  let w = @world.World::generate(42UL)
  // Prepare a flat enclosed stone trench at y=36 along x=20..40, z=20 (stone floor y=35, walls z=19 & z=21)
  for x in 18..<=42 {
    for z in 19..<=21 {
      let _ = w.set_block(x, 35, z, @world.BLOCK_STONE)
      for y in 36..<=40 {
        if z == 20 && x >= 20 && x <= 40 {
          let _ = w.set_block(x, y, z, @world.BLOCK_AIR)
        } else {
          let _ = w.set_block(x, y, z, @world.BLOCK_STONE)
        }
      }
    }
  }
  // Drain any prior updates
  for _ in 0..<20 {
    let (n, _) = w.step_block_updates()
    if n == 0 {
      break
    }
  }
  // Place 1 water source block at (20, 36, 20) with meta=0
  assert_true(w.set_block_with_meta(20, 36, 20, @world.BLOCK_WATER, 0))
  w.schedule_block_update(20, 36, 20)
  for _ in 0..<30 {
    let (n, _) = w.step_block_updates()
    if n == 0 {
      break
    }
  }
  // Water spreads horizontally to x = 21..27 (levels 1..7) and stops at x = 28 (Air)
  assert_eq(w.get_block(20, 36, 20), @world.BLOCK_WATER)
  assert_eq(w.get_meta(20, 36, 20) & 0x0F, 0)
  for d in 1..<=7 {
    assert_eq(w.get_block(20 + d, 36, 20), @world.BLOCK_WATER)
    assert_eq(w.get_meta(20 + d, 36, 20) & 0x0F, d)
  }
  assert_eq(w.get_block(28, 36, 20), @world.BLOCK_AIR)
  // Unsupported sand schedules a FallingBlockSpawn
  for y in 26..<=31 {
    let _ = w.set_block(60, y, 60, @world.BLOCK_AIR)
  }
  let _ = w.set_block(60, 25, 60, @world.BLOCK_STONE)
  assert_true(w.set_block(60, 30, 60, @world.BLOCK_SAND))
  w.schedule_block_update(60, 30, 60)
  let (_, spawns) = w.step_block_updates()
  let mut found_sand_spawn = false
  for sp in spawns {
    if sp.x == 60 && sp.y == 30 && sp.z == 60 && sp.block_id == @world.BLOCK_SAND {
      found_sand_spawn = true
    }
  }
  assert_true(found_sand_spawn)
  // Door placement, collision toggle, and break pair
  for y in 36..<=39 {
    let _ = w.set_block(70, y, 70, @world.BLOCK_AIR)
  }
  let _ = w.set_block(70, 35, 70, @world.BLOCK_STONE)
  assert_true(w.place_door(70, 36, 70, 0))
  assert_eq(w.get_block(70, 36, 70), @world.BLOCK_DOOR)
  assert_eq(w.get_block(70, 37, 70), @world.BLOCK_DOOR)
  // Closed door collides with player AABB
  assert_true(
    @physics.aabb_collides_world(
      w,
      70.5,
      36.0,
      70.5,
      @physics.PLAYER_HALF_W,
      @physics.PLAYER_HEIGHT,
    ),
  )
  // Toggle door open -> no collision
  assert_true(w.toggle_door(70, 36, 70))
  assert_false(
    @physics.aabb_collides_world(
      w,
      70.5,
      36.0,
      70.5,
      @physics.PLAYER_HALF_W,
      @physics.PLAYER_HEIGHT,
    ),
  )
  // Toggle door closed -> collision restored
  assert_true(w.toggle_door(70, 36, 70))
  assert_true(
    @physics.aabb_collides_world(
      w,
      70.5,
      36.0,
      70.5,
      @physics.PLAYER_HALF_W,
      @physics.PLAYER_HEIGHT,
    ),
  )
  // Torch properties: light emission 14, non-solid, cross-quad cutout
  assert_eq(@world.block_emission(@world.BLOCK_TORCH), 14)
  assert_false(@world.block_is_solid(@world.BLOCK_TORCH))
  assert_true(@world.block_is_cross_quad(@world.BLOCK_TORCH))
  assert_true(@world.block_is_cutout(@world.BLOCK_TORCH))
}
