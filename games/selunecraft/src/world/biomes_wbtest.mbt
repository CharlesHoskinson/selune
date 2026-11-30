///|
test "SC2-OST-002: biome hysteresis holds prev inside inclusive ±0.045 deadband and switches cleanly outside" {
  // Silverpine Highlands seam around temp = 0.360 (±0.045 -> [0.315, 0.405])
  // From Moonmeadow: inclusive edge 0.315 holds Moonmeadow; 0.314 enters Silverpine
  assert_eq(effective_ost_biome_from_climate(0.360, 0.50, Moonmeadow), Moonmeadow)
  assert_eq(effective_ost_biome_from_climate(0.330, 0.50, Moonmeadow), Moonmeadow)
  assert_eq(effective_ost_biome_from_climate(0.315, 0.50, Moonmeadow), Moonmeadow)
  assert_eq(
    effective_ost_biome_from_climate(0.314, 0.50, Moonmeadow),
    SilverpineHighlands,
  )

  // From SilverpineHighlands: inclusive edge 0.405 holds Silverpine; 0.406 exits to Moonmeadow
  assert_eq(
    effective_ost_biome_from_climate(0.360, 0.50, SilverpineHighlands),
    SilverpineHighlands,
  )
  assert_eq(
    effective_ost_biome_from_climate(0.390, 0.50, SilverpineHighlands),
    SilverpineHighlands,
  )
  assert_eq(
    effective_ost_biome_from_climate(0.405, 0.50, SilverpineHighlands),
    SilverpineHighlands,
  )
  assert_eq(
    effective_ost_biome_from_climate(0.406, 0.50, SilverpineHighlands),
    Moonmeadow,
  )

  // Starlight Canyon seam around temp = 0.640 (±0.045 -> [0.595, 0.685]) and moist = 0.540 (±0.045 -> [0.495, 0.585])
  // From Moonmeadow: requires temp > 0.685 AND moist < 0.495
  assert_eq(effective_ost_biome_from_climate(0.685, 0.400, Moonmeadow), Moonmeadow)
  assert_eq(effective_ost_biome_from_climate(0.700, 0.495, Moonmeadow), Moonmeadow)
  assert_eq(
    effective_ost_biome_from_climate(0.686, 0.494, Moonmeadow),
    StarlightCanyon,
  )

  // From StarlightCanyon: holds while temp >= 0.595 && moist <= 0.585; exits outside
  assert_eq(
    effective_ost_biome_from_climate(0.640, 0.540, StarlightCanyon),
    StarlightCanyon,
  )
  assert_eq(
    effective_ost_biome_from_climate(0.595, 0.585, StarlightCanyon),
    StarlightCanyon,
  )
  assert_eq(
    effective_ost_biome_from_climate(0.594, 0.500, StarlightCanyon),
    Moonmeadow,
  )
  assert_eq(
    effective_ost_biome_from_climate(0.700, 0.586, StarlightCanyon),
    Moonmeadow,
  )

  // Oscillate across both raw biome seams inside ±0.045 for 60 samples -> zero spurious switches
  let mut cur_sp = SilverpineHighlands
  let mut cur_mm = Moonmeadow
  for i in 0..<60 {
    let t = if i % 2 == 0 { 0.345 } else { 0.385 }
    cur_sp = effective_ost_biome_from_climate(t, 0.55, cur_sp)
    cur_mm = effective_ost_biome_from_climate(t, 0.55, cur_mm)
    assert_eq(cur_sp, SilverpineHighlands)
    assert_eq(cur_mm, Moonmeadow)
  }

  let mut cur_sc = StarlightCanyon
  let mut cur_mm2 = Moonmeadow
  for i in 0..<60 {
    let t = if i % 2 == 0 { 0.610 } else { 0.670 }
    let m = if i % 2 == 0 { 0.565 } else { 0.510 }
    cur_sc = effective_ost_biome_from_climate(t, m, cur_sc)
    cur_mm2 = effective_ost_biome_from_climate(t, m, cur_mm2)
    assert_eq(cur_sc, StarlightCanyon)
    assert_eq(cur_mm2, Moonmeadow)
  }
}

///|
test "SC2-OST-002: real seed-42 world coordinates hold prev across biome seams and switch outside ±0.045 without altering biome_at" {
  let seed = 42UL
  let mut found_sp_seam = false
  let mut found_sp_deep = false
  let mut found_sc_seam = false
  let mut found_sc_deep = false
  let mut sp_seam_a : (Int, Int) = (56, 56)
  let mut sp_seam_b : (Int, Int) = (56, 56)
  let mut sp_deep : (Int, Int) = (56, 56)
  let mut sc_seam_a : (Int, Int) = (56, 56)
  let mut sc_seam_b : (Int, Int) = (56, 56)
  let mut sc_deep : (Int, Int) = (56, 56)

  for z in 0..<WORLD_D {
    for x in 0..<WORLD_W {
      let (t, m) = climate_at(seed, x, z)
      let raw = biome_at(seed, x, z)
      if !found_sp_deep && t < 0.300 {
        sp_deep = (x, z)
        found_sp_deep = true
        assert_eq(raw, SilverpineHighlands)
      }
      if !found_sc_deep && t > 0.700 && m < 0.480 {
        sc_deep = (x, z)
        found_sc_deep = true
        assert_eq(raw, StarlightCanyon)
      }
      if !found_sp_seam && raw == SilverpineHighlands && t >= 0.316 {
        let nbrs : Array[(Int, Int)] = [
          (x + 1, z),
          (x - 1, z),
          (x, z + 1),
          (x, z - 1),
        ]
        for pair in nbrs {
          let (nx, nz) = pair
          if nx >= 0 && nx < WORLD_W && nz >= 0 && nz < WORLD_D {
            let (t2, _m2) = climate_at(seed, nx, nz)
            if biome_at(seed, nx, nz) == Moonmeadow && t2 <= 0.404 {
              sp_seam_a = (x, z)
              sp_seam_b = (nx, nz)
              found_sp_seam = true
              break
            }
          }
        }
      }
      if !found_sc_seam &&
        raw == StarlightCanyon &&
        t >= 0.596 &&
        m <= 0.584 &&
        !(t > 0.684 && m < 0.496) {
        let nbrs : Array[(Int, Int)] = [
          (x + 1, z),
          (x - 1, z),
          (x, z + 1),
          (x, z - 1),
        ]
        for pair in nbrs {
          let (nx, nz) = pair
          if nx >= 0 && nx < WORLD_W && nz >= 0 && nz < WORLD_D {
            let (t2, m2) = climate_at(seed, nx, nz)
            if biome_at(seed, nx, nz) == Moonmeadow &&
              t2 >= 0.596 &&
              m2 <= 0.584 &&
              !(t2 > 0.684 && m2 < 0.496) {
              sc_seam_a = (x, z)
              sc_seam_b = (nx, nz)
              found_sc_seam = true
              break
            }
          }
        }
      }
    }
  }

  assert_true(found_sp_deep)
  assert_true(found_sc_deep)
  assert_true(found_sp_seam)
  assert_true(found_sc_seam)

  // Deep interior points switch cleanly from Moonmeadow
  let (spx, spz) = sp_deep
  assert_eq(effective_ost_biome(seed, spx, spz, Moonmeadow), SilverpineHighlands)
  let (scx, scz) = sc_deep
  assert_eq(effective_ost_biome(seed, scx, scz, Moonmeadow), StarlightCanyon)
  // Spawn plaza switches back cleanly to Moonmeadow
  assert_eq(effective_ost_biome(seed, 56, 56, SilverpineHighlands), Moonmeadow)
  assert_eq(effective_ost_biome(seed, 56, 56, StarlightCanyon), Moonmeadow)

  // Oscillating back and forth across a real seam inside ±0.045 holds prev without churn
  if found_sp_seam {
    let (ax, az) = sp_seam_a
    let (bx, bz) = sp_seam_b
    let mut cur = Moonmeadow
    for i in 0..<20 {
      let (qx, qz) = if i % 2 == 0 { (ax, az) } else { (bx, bz) }
      cur = effective_ost_biome(seed, qx, qz, cur)
      assert_eq(cur, Moonmeadow)
    }
    let mut cur_hi = SilverpineHighlands
    for i in 0..<20 {
      let (qx, qz) = if i % 2 == 0 { (ax, az) } else { (bx, bz) }
      cur_hi = effective_ost_biome(seed, qx, qz, cur_hi)
      assert_eq(cur_hi, SilverpineHighlands)
    }
  }
  if found_sc_seam {
    let (ax, az) = sc_seam_a
    let (bx, bz) = sc_seam_b
    let mut cur = Moonmeadow
    for i in 0..<20 {
      let (qx, qz) = if i % 2 == 0 { (ax, az) } else { (bx, bz) }
      cur = effective_ost_biome(seed, qx, qz, cur)
      assert_eq(cur, Moonmeadow)
    }
    let mut cur_ca = StarlightCanyon
    for i in 0..<20 {
      let (qx, qz) = if i % 2 == 0 { (ax, az) } else { (bx, bz) }
      cur_ca = effective_ost_biome(seed, qx, qz, cur_ca)
      assert_eq(cur_ca, StarlightCanyon)
    }
  }
}
