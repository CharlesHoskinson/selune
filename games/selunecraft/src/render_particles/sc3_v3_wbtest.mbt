///|
/// SelûneCraft v3 Track T3 unit tests for `src/render_particles` (4 requirements:
/// SC3-D-007, SC3-D-008, SC3-D-013, SC3-D-014).

///|
test "SC3-D-007 VFX effect budgets and overdraw limits with uncapped negative control" {
  // Acceptance: Moonglow wake plays for 10 seconds (200 ticks @ 0.05s) within cap & overdraw
  let pool = ParticlePool::new(7001UL)
  for _tick in 0..<200 {
    pool.step(0.05)
    let _ = pool.emit_effect(VFX_MOONGLOW_WAKE, 2, 0.0, 2.0, 0.0, 0.75)
    let stats = pool.effect_stats(VFX_MOONGLOW_WAKE)
    assert_true(stats.live_count <= stats.cap)
    assert_true(stats.cap == 30)
    assert_true(stats.peak_overdraw <= VFX_MAX_EFFECT_OVERDRAW)
  }

  // Negative control: uncapped emitter stacking particles exceeds both count cap and overdraw
  let bad_pool = ParticlePool::new(7002UL)
  let _ = bad_pool.emit_effect(
    VFX_MOONGLOW_WAKE,
    45,
    0.0,
    2.0,
    0.0,
    2.0,
    enforce_cap=false,
    spread=0.0,
  )
  let bad_stats = bad_pool.effect_stats(VFX_MOONGLOW_WAKE)
  assert_true(bad_stats.live_count > bad_stats.cap)
  assert_true(bad_stats.peak_overdraw > VFX_MAX_EFFECT_OVERDRAW)
}

///|
test "SC3-D-008 emissive bloom luminance threshold 0.85" {
  assert_eq(BLOOM_LUMINANCE_THRESHOLD, 0.85)

  // Acceptance: ONLY Moonglow & shrine emissives exceed 0.85; terrain/water/ambient stay below
  assert_true(emissive_bloom_mask(EMISSIVE_MOONGLOW_SOLAR))
  assert_true(emissive_bloom_mask(EMISSIVE_MOONGLOW_LUNAR))
  assert_true(emissive_bloom_mask(EMISSIVE_SHRINE_BEACON))
  assert_true(emissive_bloom_mask(EMISSIVE_SHRINE_MOONSTONE))
  assert_false(emissive_bloom_mask(EMISSIVE_TERRAIN))
  assert_false(emissive_bloom_mask(EMISSIVE_WATER))
  assert_false(emissive_bloom_mask(EMISSIVE_AMBIENT))

  // Negative control: terrain material with emissive strength 1.0 exceeds bloom threshold
  assert_false(material_exceeds_bloom(0.9, 0.9, 0.9, 0.5))
  assert_true(material_exceeds_bloom(0.95, 0.95, 0.95, 1.0))
}

///|
test "SC3-D-013 Moonglow orbit stays 180 degrees apart over 60 seconds" {
  // Acceptance: varying frame times across 60 seconds maintain exact 180° phase separation
  let mut t = 0.0
  let dts : Array[Double] = [0.016, 0.033, 0.05, 0.011, 0.025]
  let mut step_idx = 0
  while t <= 60.0 {
    let (solar, lunar) = moonglow_orbit(t)
    let (sx, sy, sz) = solar
    let (lx, ly, lz) = lunar
    assert_true(!sx.is_nan() && !sy.is_nan() && !sz.is_nan())
    assert_true(!lx.is_nan() && !ly.is_nan() && !lz.is_nan())
    // Exact counter-phase helical antipodes
    assert_true((sx + lx).abs() < 1.0e-12)
    assert_true((sy + ly).abs() < 1.0e-12)
    assert_true((sz + lz).abs() < 1.0e-12)
    let diff = orbit_phase_diff_deg(solar, lunar)
    assert_true((diff - 180.0).abs() < 0.001)
    t = t + dts[step_idx % dts.length()]
    step_idx = step_idx + 1
  }

  // Negative control: one orb clock skewed by one frame (16.7 ms) breaks 180° separation
  let (solar_now, _) = moonglow_orbit(10.0)
  let (_, lunar_skewed) = moonglow_orbit(10.0 + 0.0167)
  let skewed_diff = orbit_phase_diff_deg(solar_now, lunar_skewed)
  assert_true((skewed_diff - 180.0).abs() > 1.0)
}

///|
test "SC3-D-014 simultaneous 9-family peak fixture capped at 510 vs uncapped 530" {
  // Acceptance: weather capped at 100 while spells are active -> demand = 510 <= 512,
  // admitted == demand, recycled_live == 0, combined overdraw <= 8
  let pool = ParticlePool::new(14001UL)
  pool.set_weather_spell_cap(true)
  // Run synchronized peak frames across 10 seconds
  for frame in 0..<20 {
    pool.clear()
    pool.begin_frame()
    let ox = frame.to_double() * 0.1
    let _ = pool.emit_effect(VFX_LUNAR_SPELL, 64, ox, 2.0, 0.0, 1.0, spread=8.0)
    let _ = pool.emit_effect(VFX_SOLAR_SPELL, 64, ox + 10.0, 2.0, 0.0, 1.0, spread=8.0)
    let _ = pool.emit_effect(VFX_MOONGLOW_WAKE, 30, ox + 20.0, 2.0, 0.0, 1.0, spread=6.0)
    let _ = pool.emit_effect(VFX_SHRINE_BEACON, 36, ox + 30.0, 2.0, 0.0, 1.0, spread=6.0)
    let _ = pool.emit_effect(VFX_CRYSTAL_RESONANCE, 24, ox + 40.0, 2.0, 0.0, 1.0, spread=6.0)
    let _ = pool.emit_effect(VFX_AMBIENT_MOTE, 64, ox + 50.0, 2.0, 0.0, 1.0, spread=8.0)
    let _ = pool.emit_effect(VFX_WATER_SPLASH, 32, ox + 60.0, 2.0, 0.0, 1.0, spread=6.0)
    let _ = pool.emit_effect(VFX_WEATHER, 120, ox + 70.0, 2.0, 0.0, 1.0, spread=12.0)
    let _ = pool.emit_effect(VFX_MINING_HIT, 96, ox + 80.0, 2.0, 0.0, 1.0, spread=10.0)

    let stats = pool.frame_stats()
    assert_eq(stats.demand, 510)
    assert_eq(stats.admitted, 510)
    assert_eq(stats.recycled_live, 0)
    assert_true(stats.demand <= MAX_PARTICLES)
    assert_true(stats.combined_overdraw <= VFX_MAX_COMBINED_OVERDRAW)
  }

  // Negative control: weather limit during spells removed -> demand = 530 > 512,
  // 18 live slots recycled!
  let uncapped = ParticlePool::new(14002UL)
  uncapped.set_weather_spell_cap(false)
  uncapped.begin_frame()
  let _ = uncapped.emit_effect(VFX_LUNAR_SPELL, 64, 0.0, 2.0, 0.0, 1.0, spread=8.0)
  let _ = uncapped.emit_effect(VFX_SOLAR_SPELL, 64, 10.0, 2.0, 0.0, 1.0, spread=8.0)
  let _ = uncapped.emit_effect(VFX_MOONGLOW_WAKE, 30, 20.0, 2.0, 0.0, 1.0, spread=6.0)
  let _ = uncapped.emit_effect(VFX_SHRINE_BEACON, 36, 30.0, 2.0, 0.0, 1.0, spread=6.0)
  let _ = uncapped.emit_effect(VFX_CRYSTAL_RESONANCE, 24, 40.0, 2.0, 0.0, 1.0, spread=6.0)
  let _ = uncapped.emit_effect(VFX_AMBIENT_MOTE, 64, 50.0, 2.0, 0.0, 1.0, spread=8.0)
  let _ = uncapped.emit_effect(VFX_WATER_SPLASH, 32, 60.0, 2.0, 0.0, 1.0, spread=6.0)
  let _ = uncapped.emit_effect(VFX_WEATHER, 120, 70.0, 2.0, 0.0, 1.0, spread=12.0)
  let _ = uncapped.emit_effect(VFX_MINING_HIT, 96, 80.0, 2.0, 0.0, 1.0, spread=10.0)

  let bad_stats = uncapped.frame_stats()
  assert_eq(bad_stats.demand, 530)
  assert_true(bad_stats.demand > MAX_PARTICLES)
  assert_eq(bad_stats.recycled_live, 18)
}
