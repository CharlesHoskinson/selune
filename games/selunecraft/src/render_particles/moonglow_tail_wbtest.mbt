///|
/// Flies both orbs on the game's idle orbit (radius 1.91 m, 0.30 rad/s) for `frames` 60 Hz steps.
fn fly_orbit(pool : MoonglowTailPool, frames : Int) -> Double {
  let mut t = 0.0
  for f = 0; f < frames; f = f + 1 {
    t = t + 1.0 / 60.0
    let c = @math.cos(t * 0.30) * 1.91
    let s = @math.sin(t * 0.30) * 1.91
    pool.step(t, 10.0 + c, 24.0 + 0.05 * @math.sin(t), 10.0 + s, 10.0 - c, 24.0, 10.0 - s)
  }
  t
}

///|
test "moonglow tail is deterministic and finite, and ignores non-finite input" {
  let a = MoonglowTailPool::new()
  let b = MoonglowTailPool::new()
  let t = fly_orbit(a, 600)
  let _ = fly_orbit(b, 600)
  assert_eq(a.count(), MOONGLOW_TAIL_TOTAL)
  assert_eq(MOONGLOW_TAIL_PER_ORB, MOONGLOW_TAIL_PLUMES + MOONGLOW_TAIL_SPARKS)
  for i = 0; i < MOONGLOW_TAIL_TOTAL; i = i + 1 {
    assert_true(a.x(i) == b.x(i) && a.y(i) == b.y(i) && a.z(i) == b.z(i))
    assert_true(a.yaw(i) == b.yaw(i) && a.pitch(i) == b.pitch(i) && a.roll(i) == b.roll(i))
    let sum = a.x(i) + a.y(i) + a.z(i) + a.scale(i) + a.yaw(i) + a.pitch(i) +
      a.roll(i) + a.r(i) + a.g(i) + a.b(i) + a.a(i) + a.glow(i)
    assert_true(sum == sum && sum.abs() < 1.0e6)
    assert_true(a.a(i) >= 0.0 && a.a(i) <= 1.0)
  }
  let before = a.x(0)
  let active = a.active_count()
  a.step(t + 0.016, 0.0 / 0.0, 1.0, 1.0, 1.0, 1.0, 1.0)
  assert_true(a.x(0) == before)
  assert_eq(a.active_count(), active)
  assert_eq(a.reset_count(), 0)
  // Out-of-range slots read as idle.
  assert_true(a.a(-1) == 0.0 && a.a(MOONGLOW_TAIL_TOTAL) == 0.0)
}

///|
test "idle orbit shows all 9 plume segments per orb: chained, tapered and aimed at the orb" {
  let pool = MoonglowTailPool::new()
  let t = fly_orbit(pool, 1200)
  let c = @math.cos(t * 0.30) * 1.91
  let s = @math.sin(t * 0.30) * 1.91
  for orb = 0; orb < 2; orb = orb + 1 {
    let ox = if orb == 0 { 10.0 + c } else { 10.0 - c }
    let oy = if orb == 0 { 24.0 + 0.05 * @math.sin(t) } else { 24.0 }
    let oz = if orb == 0 { 10.0 + s } else { 10.0 - s }
    let base = orb * MOONGLOW_TAIL_PER_ORB
    let mut prev_dist = 0.0
    let mut prev_scale = 1.0
    for j = 0; j < MOONGLOW_TAIL_PLUMES; j = j + 1 {
      let i = base + j
      assert_eq(pool.kind(i), MOONGLOW_TAIL_KIND_PLUME)
      assert_eq(pool.orb(i), orb)
      assert_true(pool.a(i) > 0.3)
      let dx = ox - pool.x(i)
      let dy = oy - pool.y(i)
      let dz = oz - pool.z(i)
      let dist = (dx * dx + dy * dy + dz * dz).sqrt()
      // Each segment sits further down the wake and is smaller than the one before.
      assert_true(dist > prev_dist && dist < 1.4)
      assert_true(pool.scale(i) < prev_scale)
      prev_dist = dist
      prev_scale = pool.scale(i)
      // Model +Z after yaw/pitch (Ry * Rx): it must point from the segment toward the orb.
      let fx = @math.sin(pool.yaw(i)) * @math.cos(pool.pitch(i))
      let fy = -@math.sin(pool.pitch(i))
      let fz = @math.cos(pool.yaw(i)) * @math.cos(pool.pitch(i))
      assert_true((fx * dx + fy * dy + fz * dz) / dist > 0.85)
    }
    assert_true(pool.scale(base) <= MOONGLOW_TAIL_PLUME_SCALE_HEAD + 1.0e-9)
    assert_true(pool.scale(base) > 0.30)
    assert_true(pool.scale(base + MOONGLOW_TAIL_PLUMES - 1) >= MOONGLOW_TAIL_PLUME_SCALE_TIP * 0.6)
    assert_true(pool.scale(base + MOONGLOW_TAIL_PLUMES - 1) <= MOONGLOW_TAIL_PLUME_SCALE_TIP + 1.0e-9)
    assert_true((pool.glow(base) - 1.25).abs() < 1.0e-9)
    assert_true((pool.glow(base + MOONGLOW_TAIL_PLUMES - 1) - 0.55).abs() < 1.0e-9)
    // Neighbouring segments overlap: centre spacing is below the mean of their lengths.
    for j = 1; j < MOONGLOW_TAIL_PLUMES; j = j + 1 {
      let p = base + j - 1
      let q = base + j
      let ddx = pool.x(q) - pool.x(p)
      let ddy = pool.y(q) - pool.y(p)
      let ddz = pool.z(q) - pool.z(p)
      let gap = (ddx * ddx + ddy * ddy + ddz * ddz).sqrt()
      assert_true(gap < 0.5 * (pool.scale(p) + pool.scale(q)))
    }
    // Sparks: 17 slots, at least 10 alive, all small and near the orb.
    let mut live = 0
    for j = 0; j < MOONGLOW_TAIL_SPARKS; j = j + 1 {
      let i = base + MOONGLOW_TAIL_PLUMES + j
      assert_eq(pool.kind(i), MOONGLOW_TAIL_KIND_SPARK)
      if pool.a(i) > 0.0 {
        live = live + 1
        assert_true(pool.scale(i) > 0.0 && pool.scale(i) <= 0.115 + 1.0e-9)
        let dx = ox - pool.x(i)
        let dz = oz - pool.z(i)
        assert_true(dx * dx + dz * dz < 4.0)
      }
    }
    assert_true(live >= 10)
  }
  // The two tails are tinted differently at the tip (amber against sapphire).
  let tip0 = MOONGLOW_TAIL_PLUMES - 1
  let tip1 = MOONGLOW_TAIL_PER_ORB + MOONGLOW_TAIL_PLUMES - 1
  assert_true(pool.r(tip0) > pool.b(tip0) + 0.3)
  assert_true(pool.b(tip1) > pool.r(tip1) + 0.3)
}

///|
test "plume segments follow a climbing straight path exactly" {
  let pool = MoonglowTailPool::new()
  // Direction (0.6, 0.64, -0.48), unit length, 1 m/s.
  let mut t = 0.0
  for f = 0; f < 300; f = f + 1 {
    t = t + 1.0 / 60.0
    pool.step(t, 0.6 * t, 0.64 * t, -0.48 * t, 50.0, 0.0, 50.0)
  }
  for j = 0; j < MOONGLOW_TAIL_PLUMES; j = j + 1 {
    assert_true(pool.a(j) > 0.0)
    let fx = @math.sin(pool.yaw(j)) * @math.cos(pool.pitch(j))
    let fy = -@math.sin(pool.pitch(j))
    let fz = @math.cos(pool.yaw(j)) * @math.cos(pool.pitch(j))
    assert_true((fx - 0.6).abs() < 1.0e-6)
    assert_true((fy - 0.64).abs() < 1.0e-6)
    assert_true((fz + 0.48).abs() < 1.0e-6)
    // On a straight path nothing is shrunk to fit a bend.
    let u = j.to_double() / (MOONGLOW_TAIL_PLUMES - 1).to_double()
    let want = MOONGLOW_TAIL_PLUME_SCALE_HEAD +
      (MOONGLOW_TAIL_PLUME_SCALE_TIP - MOONGLOW_TAIL_PLUME_SCALE_HEAD) * u
    assert_true((pool.scale(j) - want).abs() < 1.0e-6)
  }
  // The stationary Lunar orb has no plume at all, only sparks.
  for j = 0; j < MOONGLOW_TAIL_PLUMES; j = j + 1 {
    assert_true(pool.a(MOONGLOW_TAIL_PER_ORB + j) == 0.0)
  }
  assert_true(pool.wake_length(1) < 0.01)
  assert_true(pool.wake_length(0) > 2.0 && pool.wake_length(0) < 2.8)
  assert_true(pool.active_count() >= MOONGLOW_TAIL_PLUMES + 20)
}

///|
test "moonglow tail clears on a teleport, a long pause or time running backwards" {
  let pool = MoonglowTailPool::new()
  let t = fly_orbit(pool, 600)
  assert_true(pool.active_count() > 30)
  // 15 m in one step is below the 16 m limit: no reset.
  let c = @math.cos(t * 0.30) * 1.91
  let s = @math.sin(t * 0.30) * 1.91
  pool.step(t + 0.016, 10.0 + c + 15.0, 24.0, 10.0 + s, 10.0 - c, 24.0, 10.0 - s)
  assert_eq(pool.reset_count(), 0)
  // 500 m: both tails clear at once, nothing is left to draw.
  pool.step(t + 0.032, 510.0, 24.0, 510.0, 505.0, 24.0, 505.0)
  assert_eq(pool.reset_count(), 2)
  assert_eq(pool.active_count(), 0)
  assert_true(pool.wake_length(0) == 0.0 && pool.wake_length(1) == 0.0)
  // A 5 s pause clears again; so does time running backwards.
  pool.step(t + 0.048, 510.1, 24.0, 510.0, 505.1, 24.0, 505.0)
  pool.step(t + 5.5, 510.2, 24.0, 510.0, 505.2, 24.0, 505.0)
  assert_eq(pool.reset_count(), 4)
  pool.step(t + 5.0, 510.3, 24.0, 510.0, 505.3, 24.0, 505.0)
  assert_eq(pool.reset_count(), 6)
  assert_eq(pool.active_count(), 0)
}
