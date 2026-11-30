///|
/// Biome classification and height synthesis from 2D temperature and moisture noise (`SC2-010`).

///|
#derive(Eq, Debug)
pub(all) enum Biome {
  Moonmeadow
  SilverpineHighlands
  StarlightCanyon
}

///|
pub fn Biome::name(self : Biome) -> String {
  match self {
    Moonmeadow => "Moonmeadow"
    SilverpineHighlands => "Silverpine Highlands"
    StarlightCanyon => "Starlight Canyon"
  }
}

///|
/// Deterministic seed-derived unit vector rotating climate bands so every seed gets
/// all 3 biomes in distinct scenic orientations around the central Moonmeadow plaza.
fn climate_axis(seed : UInt64) -> (Double, Double) {
  let h = hash2d_u64(seed ^ 0xB10AE001C11AA7E0UL, 11, 23)
  let quadrant = (h & 3UL).to_int()
  match quadrant {
    0 => (0.8660254, 0.5)
    1 => (-0.5, 0.8660254)
    2 => (-0.8660254, -0.5)
    _ => (0.5, -0.8660254)
  }
}

///|
/// Smooth 2D temperature and moisture fields in `[0.0, 1.0]`.
pub fn climate_at(seed : UInt64, x : Int, z : Int) -> (Double, Double) {
  let fx = x.to_double()
  let fz = z.to_double()
  let (ax, az) = climate_axis(seed)
  let dx = (fx - 56.0) / 56.0
  let dz = (fz - 56.0) / 56.0
  let along = dx * ax + dz * az
  let across = -dx * az + dz * ax
  let temp_noise = fbm_2d(
    seed ^ 0x7E0A123456789ABCUL,
    fx * 0.022,
    fz * 0.022,
    3,
    persistence=0.5,
  )
  let moist_noise = fbm_2d(
    seed ^ 0xA015709876543210UL,
    fx * 0.024,
    fz * 0.024,
    3,
    persistence=0.5,
  )
  // Blend regional gradient with fBm noise so all 3 biomes appear cleanly on every 112x112 world.
  let mut temp = 0.50 + along * 0.44 + (temp_noise - 0.5) * 0.42
  let mut moist = 0.52 - along * 0.28 + across * 0.14 + (moist_noise - 0.5) * 0.40
  // Keep central spawn plaza & Moonstone Shrine gently temperate (Moonmeadow).
  let sp_d2 = (fx - 56.0) * (fx - 56.0) + (fz - 59.0) * (fz - 59.0)
  if sp_d2 < 324.0 {
    let blend = 1.0 - sp_d2.sqrt() / 18.0
    let sb = blend * blend * (3.0 - 2.0 * blend)
    temp = temp * (1.0 - sb) + 0.50 * sb
    moist = moist * (1.0 - sb) + 0.58 * sb
  }
  let tc = if temp < 0.0 { 0.0 } else if temp > 1.0 { 1.0 } else { temp }
  let mc = if moist < 0.0 { 0.0 } else if moist > 1.0 { 1.0 } else { moist }
  (tc, mc)
}

///|
/// Classifies column `(x, z)` into one of the 3 v2 biomes from temperature and moisture noise.
pub fn biome_at(seed : UInt64, x : Int, z : Int) -> Biome {
  let (temp, moist) = climate_at(seed, x, z)
  if temp < 0.36 {
    SilverpineHighlands
  } else if temp > 0.64 && moist < 0.54 {
    StarlightCanyon
  } else {
    Moonmeadow
  }
}

///|
fn biome_to_kernel_id(b : Biome) -> Int {
  match b {
    Moonmeadow => 0
    SilverpineHighlands => 1
    StarlightCanyon => 2
  }
}

///|
fn biome_from_kernel_id(id : Int) -> Biome {
  match id {
    1 => SilverpineHighlands
    2 => StarlightCanyon
    _ => Moonmeadow
  }
}

///|
fn unit_to_milli(v : Double) -> Int {
  let c = if v.is_nan() || v.is_inf() || v < 0.0 {
    0.0
  } else if v > 1.0 {
    1.0
  } else {
    v
  }
  let m = (c * 1000.0 + 0.5).to_int()
  if m < 0 {
    0
  } else if m > 1000 {
    1000
  } else {
    m
  }
}

///|
fn effective_ost_biome_from_climate(
  temp : Double,
  moist : Double,
  prev : Biome,
) -> Biome {
  let temp_milli = unit_to_milli(temp)
  let moist_milli = unit_to_milli(moist)
  let next_id = @formal_kernels.biome_hysteresis_step(
    temp_milli,
    moist_milli,
    biome_to_kernel_id(prev),
  )
  biome_from_kernel_id(next_id)
}

///|
/// Classifies the effective OST soundtrack biome at `(x, z)` with `±0.045` climate
/// hysteresis via `@formal_kernels.biome_hysteresis_step` (`SC2-OST-002`).
/// Terrain generation (`biome_at`) remains completely unchanged.
pub fn effective_ost_biome(
  seed : UInt64,
  x : Int,
  z : Int,
  prev : Biome,
) -> Biome {
  let (temp, moist) = climate_at(seed, x, z)
  effective_ost_biome_from_climate(temp, moist, prev)
}

///|
/// Deterministic seed-varied scenic lake basin center kept clear of the N-S shrine axis (`x = 56`).
pub fn lake_center(seed : UInt64) -> (Double, Double) {
  let h1 = hash2d_u64(seed ^ 0x4C414B455F43454EUL, 1, 2)
  let h2 = hash2d_u64(seed ^ 0x53454C554E455F4CUL, 3, 4)
  let h3 = hash2d_u64(seed ^ 0x4D4F4F4E5F504F4CUL, 5, 6)
  let side = if (h1 & 1UL) == 0UL { -1.0 } else { 1.0 }
  let dx = side * (17.0 + u64_to_unit_double(h2) * 9.0)
  let dz = (u64_to_unit_double(h3) - 0.5) * 24.0
  (56.0 + dx, 61.0 + dz)
}

///|
fn smoothstep(edge0 : Double, edge1 : Double, x : Double) -> Double {
  let t0 = (x - edge0) / (edge1 - edge0)
  let t = if t0 < 0.0 { 0.0 } else if t0 > 1.0 { 1.0 } else { t0 }
  t * t * (3.0 - 2.0 * t)
}

///|
/// Computes smoothly blended terrain height (`4..45`) across all 3 biomes:
/// - Moonmeadow: gentle rolling hills (`12..24`) with scenic lake basin
/// - Silverpine Highlands: alpine peaks (`20..45`) reaching snow caps above `y = 38`
/// - Starlight Canyon: dramatic ridged mesas and gorges (`6..40`)
pub fn terrain_height(
  seed : UInt64,
  x : Int,
  z : Int,
  lake_cx : Double,
  lake_cz : Double,
) -> Int {
  let fx = x.to_double()
  let fz = z.to_double()
  let (temp, moist) = climate_at(seed, x, z)
  let macro_n = fbm_2d(seed, fx * 0.022, fz * 0.022, 4, persistence=0.52)
  let ridge_n = ridged_fbm_2d(
    seed ^ 0x52494447455F3244UL,
    fx * 0.028,
    fz * 0.028,
    3,
    persistence=0.52,
  )
  let detail_n = fbm_2d(
    seed ^ 0xA5A5A5A5A5A5A5A5UL,
    fx * 0.075,
    fz * 0.075,
    2,
    persistence=0.45,
  )

  // Per-biome target heights
  let h_meadow = 12.0 + macro_n * 10.5 + (detail_n - 0.5) * 3.0
  let h_highlands = 22.0 + macro_n * 11.5 + ridge_n * 13.5 + (detail_n - 0.5) * 3.5
  let h_canyon = 6.5 + ridge_n * 31.0 + (detail_n - 0.5) * 4.0

  // Smooth climate blending weights
  let w_high = 1.0 - smoothstep(0.28, 0.42, temp)
  let w_canyon = smoothstep(0.58, 0.70, temp) * (1.0 - smoothstep(0.46, 0.62, moist))
  let w_meadow_raw = 1.0 - w_high - w_canyon
  let w_meadow = if w_meadow_raw < 0.0 { 0.0 } else { w_meadow_raw }
  let w_sum = w_high + w_canyon + w_meadow
  let mut h = if w_sum > 0.0001 {
    (h_meadow * w_meadow + h_highlands * w_high + h_canyon * w_canyon) / w_sum
  } else {
    h_meadow
  }

  // Carve seed-varied scenic lake basin near Moonmeadow flank so water vistas remain clear
  let lake_dx = fx - lake_cx
  let lake_dz = fz - lake_cz
  let lake_dist_sq = lake_dx * lake_dx + lake_dz * lake_dz
  if lake_dist_sq < 256.0 {
    let t = 1.0 - lake_dist_sq / 256.0
    h = h - t * t * 11.0
  }

  // Smoothly blend spawn plaza (56, 56), Moonstone Shrine (56, 67), and beacon (56, 48)
  let sp_dx = fx - 56.0
  let sp_dz = fz - 59.0
  let sp_dist_sq = sp_dx * sp_dx + sp_dz * sp_dz
  if sp_dist_sq < 324.0 {
    let dist = sp_dist_sq.sqrt()
    let blend = 1.0 - dist / 18.0
    let smooth_b = blend * blend * (3.0 - 2.0 * blend)
    h = h * (1.0 - smooth_b) + 18.0 * smooth_b
  }

  let hi = h.to_int()
  if hi < 4 {
    4
  } else if hi > 44 {
    44
  } else {
    hi
  }
}
