///|
/// Production `src/web` integration tests for Twin Moonglows (`SC3-C-017`..`SC3-C-020`).
/// Exercises `mc_new_world`, `mc_save`/`mc_load`, `mc_respawn`, `mc_step`, `mc_attack`,
/// and HUD JSON `moonglowSolar` / `moonglowLunar` emission.

///|
fn parse_hud_pose(hud_json : String, key : String) -> Array[Double]? {
  let parsed : Json? = try Some(@json.parse(hud_json)) catch {
    _ => None
  }
  let root = match parsed {
    Some(Object(obj)) => obj
    _ => return None
  }
  match root.get(key) {
    Some(Array(items)) => {
      if items.length() != 5 {
        return None
      }
      let out : Array[Double] = []
      for item in items {
        match item {
          Number(v, ..) => out.push(v)
          _ => return None
        }
      }
      Some(out)
    }
    _ => None
  }
}

///|
fn dist3(
  ax : Double,
  ay : Double,
  az : Double,
  bx : Double,
  by : Double,
  bz : Double,
) -> Double {
  let dx = ax - bx
  let dy = ay - by
  let dz = az - bz
  (dx * dx + dy * dy + dz * dz).sqrt()
}

///|
fn moonglow_spawn_acceptance_holds(
  st : EngineState,
  hud_json : String,
) -> Bool {
  if !st.moonglows.visible {
    return false
  }
  if st.moonglows.distance_to(st.player.x, st.player.y, st.player.z) >
    @entities.MOONGLOW_SPAWN_RADIUS {
    return false
  }
  match
    (
      parse_hud_pose(hud_json, "moonglowSolar"),
      parse_hud_pose(hud_json, "moonglowLunar"),
    ) {
    (Some(s), Some(l)) =>
      dist3(s[0], s[1], s[2], st.player.x, st.player.y, st.player.z) <= 2.0 &&
      dist3(l[0], l[1], l[2], st.player.x, st.player.y, st.player.z) <= 2.0
    _ => false
  }
}

///|
test "SC3-C-017: production new-world, save-load, and respawn place both Moonglows within 2 blocks" {
  // 1. Production new-world path
  let hud_new = mc_new_world(0, 777, 0, 0)
  let st_new = get_or_init_state()
  assert_true(moonglow_spawn_acceptance_holds(st_new, hud_new))

  // 2. Production save-load path: move player away, save, move Moonglows far, reload
  st_new.player.x = 64.5
  st_new.player.y = 40.0
  st_new.player.z = 62.5
  let saved = mc_save()
  st_new.moonglows.cx = 5.0
  st_new.moonglows.cy = 5.0
  st_new.moonglows.cz = 5.0
  let loaded_hash = mc_load(saved)
  assert_true(loaded_hash != 0)
  let st_loaded = get_or_init_state()
  let hud_loaded = mc_step(0.016, 0.0, 0.0, 0.0, 0.0, 0.0, false, false, 0.0, 0)
  assert_true(moonglow_spawn_acceptance_holds(st_loaded, hud_loaded))

  // 3. Production respawn path: leave Moonglows far behind, mark player dead, respawn
  st_loaded.moonglows.cx = 10.0
  st_loaded.moonglows.cy = 10.0
  st_loaded.moonglows.cz = 10.0
  st_loaded.vitals.dead = true
  st_loaded.vitals.health = 0
  let hud_respawn = mc_respawn()
  let st_respawn = get_or_init_state()
  assert_true(!st_respawn.vitals.dead)
  assert_true(moonglow_spawn_acceptance_holds(st_respawn, hud_respawn))
}

///|
test "SC3-C-017 negative control: bypassing each of the 3 production spawn hooks fails acceptance" {
  // Hook 1 bypassed (new-world hook disabled via scoped defer guard, zero global leak)
  let hud1 = @entities.with_moonglow_spawn_hook_disabled(fn() {
    mc_new_world(0, 777, 0, 0)
  })
  assert_true(@entities.moonglow_spawn_hook_is_enabled())
  let st1 = get_or_init_state()
  assert_false(st1.moonglows.visible)
  assert_false(moonglow_spawn_acceptance_holds(st1, hud1))
  match
    (
      parse_hud_pose(hud1, "moonglowSolar"),
      parse_hud_pose(hud1, "moonglowLunar"),
    ) {
    (Some(s), Some(l)) => {
      assert_true(
        dist3(s[0], s[1], s[2], st1.player.x, st1.player.y, st1.player.z) > 2.0,
      )
      assert_true(
        dist3(l[0], l[1], l[2], st1.player.x, st1.player.y, st1.player.z) > 2.0,
      )
    }
    _ => fail("expected solar and lunar HUD poses in hook-1 negative control")
  }

  // Hook 2 bypassed (save-load hook disabled via scoped defer guard during mc_load)
  let _ = mc_new_world(0, 777, 0, 0)
  let st_save = get_or_init_state()
  st_save.player.x = 64.5
  st_save.player.y = 40.0
  st_save.player.z = 62.5
  let saved = mc_save()
  let load_rc = @entities.with_moonglow_spawn_hook_disabled(fn() {
    mc_load(saved)
  })
  assert_true(@entities.moonglow_spawn_hook_is_enabled())
  assert_true(load_rc != 0)
  let st2 = get_or_init_state()
  let hud2 = mc_step(0.016, 0.0, 0.0, 0.0, 0.0, 0.0, false, false, 0.0, 0)
  assert_false(st2.moonglows.visible)
  assert_false(moonglow_spawn_acceptance_holds(st2, hud2))
  match
    (
      parse_hud_pose(hud2, "moonglowSolar"),
      parse_hud_pose(hud2, "moonglowLunar"),
    ) {
    (Some(s), Some(l)) => {
      assert_true(
        dist3(s[0], s[1], s[2], st2.player.x, st2.player.y, st2.player.z) > 2.0,
      )
      assert_true(
        dist3(l[0], l[1], l[2], st2.player.x, st2.player.y, st2.player.z) > 2.0,
      )
    }
    _ => fail("expected solar and lunar HUD poses in hook-2 negative control")
  }

  // Hook 3 bypassed (respawn hook disabled via scoped defer guard during mc_respawn)
  let _ = mc_new_world(0, 777, 0, 0)
  let st_dead = get_or_init_state()
  st_dead.vitals.dead = true
  st_dead.vitals.health = 0
  let hud3 = @entities.with_moonglow_spawn_hook_disabled(fn() { mc_respawn() })
  assert_true(@entities.moonglow_spawn_hook_is_enabled())
  let st3 = get_or_init_state()
  assert_false(st3.moonglows.visible)
  assert_false(moonglow_spawn_acceptance_holds(st3, hud3))
  match
    (
      parse_hud_pose(hud3, "moonglowSolar"),
      parse_hud_pose(hud3, "moonglowLunar"),
    ) {
    (Some(s), Some(l)) => {
      assert_true(
        dist3(s[0], s[1], s[2], st3.player.x, st3.player.y, st3.player.z) > 2.0,
      )
      assert_true(
        dist3(l[0], l[1], l[2], st3.player.x, st3.player.y, st3.player.z) > 2.0,
      )
    }
    _ => fail("expected solar and lunar HUD poses in hook-3 negative control")
  }
}

///|
test "SC3-C-018: production mc_step follows at <= 3.0 m/s, trails behind, and settles at 2.5 blocks" {
  let _ = mc_new_world(0, 778, 1, 0)
  let st = get_or_init_state()
  st.player.flying = true
  st.player.x = 30.0
  st.player.y = 50.0
  st.player.z = 56.0
  st.moonglows = @entities.Moonglows::spawn_at(30.0, 50.0, 56.0)

  // Move player 20 blocks at 5.4 m/s across production mc_step ticks (50 ms each)
  let dt = 0.05
  let steps = 74 // ~3.7 s * 5.4 m/s ≈ 20 m
  let mut max_speed = 0.0
  for _ in 0..<steps {
    st.player.x = st.player.x + 5.4 * dt
    let bx = st.moonglows.cx
    let by = st.moonglows.cy
    let bz = st.moonglows.cz
    let _ = mc_step(dt, 0.0, 0.0, 0.0, 0.0, 0.0, false, false, 0.0, 0)
    let moved = dist3(
      st.moonglows.cx,
      st.moonglows.cy,
      st.moonglows.cz,
      bx,
      by,
      bz,
    )
    let speed = moved / dt
    if speed > max_speed {
      max_speed = speed
    }
  }
  assert_true(max_speed <= @entities.MOONGLOW_FOLLOW_SPEED + 1.0e-6)
  // Fell behind during walk
  let behind_dist = st.moonglows.distance_to(
    st.player.x,
    st.player.y,
    st.player.z,
  )
  assert_true(behind_dist > @entities.MOONGLOW_TRAIL)

  // Stand still for 15 further seconds -> settles at 2.5 blocks even at slow serene follow speed
  for _ in 0..<300 {
    let _ = mc_step(dt, 0.0, 0.0, 0.0, 0.0, 0.0, false, false, 0.0, 0)
  }
  let settled = st.moonglows.distance_to(
    st.player.x,
    st.player.y,
    st.player.z,
  )
  assert_true((settled - @entities.MOONGLOW_TRAIL).abs() <= 1.0e-5)

  // Boundary check: pair at exactly 24.0 blocks follows normally without snapping
  st.moonglows.cx = st.player.x - 24.0
  st.moonglows.cy = st.player.y
  st.moonglows.cz = st.player.z
  let _ = mc_step(0.1, 0.0, 0.0, 0.0, 0.0, 0.0, false, false, 0.0, 0)
  let after_24 = st.moonglows.distance_to(
    st.player.x,
    st.player.y,
    st.player.z,
  )
  let expected_after_24 = 24.0 - @entities.MOONGLOW_FOLLOW_SPEED * 0.1
  assert_true((after_24 - expected_after_24).abs() <= 1.0e-5)
}

///|
test "SC3-C-019: production mc_step catches up within 2 blocks whenever distance exceeds 24 blocks" {
  let _ = mc_new_world(0, 779, 1, 0)
  let st = get_or_init_state()
  st.player.flying = true
  st.player.x = 56.0
  st.player.y = 55.0
  st.player.z = 56.0

  // Case 1: Placed 24.1 blocks away -> returns within 2 blocks on the next tick
  st.moonglows.cx = st.player.x - 24.1
  st.moonglows.cy = st.player.y
  st.moonglows.cz = st.player.z
  let hud = mc_step(0.05, 0.0, 0.0, 0.0, 0.0, 0.0, false, false, 0.0, 0)
  assert_true(
    st.moonglows.distance_to(st.player.x, st.player.y, st.player.z) <=
    @entities.MOONGLOW_SPAWN_RADIUS,
  )
  match
    (
      parse_hud_pose(hud, "moonglowSolar"),
      parse_hud_pose(hud, "moonglowLunar"),
    ) {
    (Some(s), Some(l)) => {
      assert_true(
        dist3(s[0], s[1], s[2], st.player.x, st.player.y, st.player.z) <= 2.0,
      )
      assert_true(
        dist3(l[0], l[1], l[2], st.player.x, st.player.y, st.player.z) <= 2.0,
      )
    }
    _ => fail("expected solar and lunar poses after catch-up")
  }

  // Case 2: Player drops 40 blocks vertically -> catches up within <= 2 blocks
  st.moonglows.cx = st.player.x
  st.moonglows.cy = st.player.y + 1.0
  st.moonglows.cz = st.player.z
  st.player.y = st.player.y - 40.0
  let _ = mc_step(0.05, 0.0, 0.0, 0.0, 0.0, 0.0, false, false, 0.0, 0)
  assert_true(
    st.moonglows.distance_to(st.player.x, st.player.y, st.player.z) <=
    @entities.MOONGLOW_SPAWN_RADIUS,
  )
}

///|
test "SC3-C-020: Moonglows are excluded from EntityWorld 64-mob cap, production attacks, and block collision" {
  let _ = mc_new_world(0, 780, 0, 0)
  let st = get_or_init_state()
  // Clear auto-spawned mobs and fill exactly 63 counted mobs while Moonglows are live
  for i in 0..<@entities.MAX_MOBS {
    st.entities.mobs[i] = None
  }
  st.entities.mob_count = 0
  assert_true(st.moonglows.visible)
  for i in 0..<63 {
    let slot = st.entities.spawn_mob(
      GlowSheep,
      56.5 + (i % 8).to_double(),
      35.0,
      56.5 + (i / 8).to_double(),
    )
    assert_true(slot >= 0)
  }
  assert_eq(st.entities.mob_count, 63)

  // 64th mob succeeds even though both Moonglows are active; 65th fails at cap
  let slot64 = st.entities.spawn_mob(GlowSheep, 56.5, 35.0, 56.5)
  assert_true(slot64 >= 0)
  assert_eq(st.entities.mob_count, @entities.MAX_MOBS)
  let slot65 = st.entities.spawn_mob(GlowSheep, 56.5, 35.0, 56.5)
  assert_eq(slot65, -1)

  // Production attack directly toward Moonglows cannot damage or remove them
  for i in 0..<@entities.MAX_MOBS {
    st.entities.mobs[i] = None
  }
  st.entities.mob_count = 0
  st.moonglows.cx = st.player.x
  st.moonglows.cy = st.player.y + EYE_HEIGHT
  st.moonglows.cz = st.player.z + 1.5
  st.player.yaw = 0.0
  st.player.pitch = 0.0
  let hit = mc_attack()
  assert_eq(hit, 0)
  assert_true(st.moonglows.visible)
  assert_true(!st.moonglows.takes_damage(999))

  // Path completely through a solid stone wall succeeds with zero block collision.
  // Place player in creative flight at x = wall_x - 4.0, solid stone wall across x = wall_x ([wall_x, wall_x + 1]),
  // and Moonglows at x = wall_x + 4.0 (distance 8.0 <= 24.0 so smooth 3.0 m/s follow crosses the wall).
  let _ = mc_new_world(0, 781, 1, 0)
  let st_w = get_or_init_state()
  st_w.player.flying = true
  st_w.player.vx = 0.0
  st_w.player.vy = 0.0
  st_w.player.vz = 0.0
  let wall_x = 56
  let wall_y = 36
  let wall_z = 56
  st_w.player.x = (wall_x - 4).to_double()
  st_w.player.y = wall_y.to_double()
  st_w.player.z = wall_z.to_double()
  for dy in -2..<=3 {
    for dz in -2..<=2 {
      let _ = st_w.world.set_block(wall_x, wall_y + dy, wall_z + dz, @world.BLOCK_STONE)
    }
  }
  assert_eq(st_w.world.get_block(wall_x, wall_y, wall_z), @world.BLOCK_STONE)
  st_w.moonglows.cx = (wall_x + 4).to_double()
  st_w.moonglows.cy = wall_y.to_double()
  st_w.moonglows.cz = wall_z.to_double()
  assert_true(st_w.moonglows.cx > (wall_x + 1).to_double())

  let mut passed_through_wall = false
  for _ in 0..<120 {
    let _ = mc_step(0.05, 0.0, 0.0, 0.0, 0.0, 0.0, false, false, 0.0, 0)
    if st_w.moonglows.cx >= wall_x.to_double() &&
      st_w.moonglows.cx <= (wall_x + 1).to_double() {
      passed_through_wall = true
    }
  }
  // Moonglows genuinely passed through the solid stone wall and emerged completely on the player's side
  assert_true(passed_through_wall)
  assert_true(st_w.moonglows.cx < wall_x.to_double() - 1.0)
  assert_true(
    (st_w.moonglows.distance_to(st_w.player.x, st_w.player.y, st_w.player.z) -
    @entities.MOONGLOW_TRAIL).abs() <=
    1.0e-5,
  )
  assert_eq(st_w.world.get_block(wall_x, wall_y, wall_z), @world.BLOCK_STONE)
  assert_false(st_w.moonglows.damageable)
  assert_false(st_w.moonglows.collides)
  assert_false(st_w.moonglows.takes_damage(999))
  assert_false(st_w.moonglows.collides_with_block(@world.BLOCK_STONE))

  // Negative controls on real entity flags (MEDIUM-9): flipping damageable / collides
  // genuinely flips takes_damage() and collides_with_block() against solid blocks.
  let mutant_mg = @entities.Moonglows::spawn_at(0.0, 10.0, 0.0)
  mutant_mg.damageable = true
  assert_true(mutant_mg.takes_damage(5))
  assert_false(mutant_mg.takes_damage(0))
  mutant_mg.collides = true
  assert_true(mutant_mg.collides_with_block(@world.BLOCK_STONE))
  assert_false(mutant_mg.collides_with_block(@world.BLOCK_AIR))
}
