///|
/// Six-parameter 3D climate sampling and nearest-neighbour biome routing (`SC3-A-003`).
/// Uses pure 64-bit integer fixed-point arithmetic so `native`, `js`, and `wasm-gc`
/// produce bit-identical climate vectors and biome IDs everywhere in the signed 32-bit chunk domain.

///|
#derive(Eq, Compare, Hash, Debug)
pub(all) struct BiomeId(Int32)

///|
pub const BIOME_ID_MOONMEADOW : Int32 = 0

///|
pub const BIOME_ID_SILVERPINE : Int32 = 1

///|
pub const BIOME_ID_STARLIGHT_CANYON : Int32 = 2

///|
pub const BIOME_ID_LUNAR_GROTTO : Int32 = 3

///|
pub const BIOME_ID_CRYSTAL_CAVERN : Int32 = 4

///|
#derive(Eq, Compare, Hash, Debug)
pub(all) struct Climate {
  continentalness : Int32
  erosion : Int32
  peaks : Int32
  temperature : Int32
  humidity : Int32
  depth : Int32
}

///|
#derive(Eq, Compare, Debug)
pub(all) struct BiomeTableEntry {
  id : BiomeId
  name : String
  target : Climate
}

///|
#derive(Eq, Debug)
pub(all) struct BiomeTable {
  entries : Array[BiomeTableEntry]
}

///|
/// Default v3 biome table with surface and underground cave biomes.
pub fn default_biome_table() -> BiomeTable {
  {
    entries: [
      {
        id: BiomeId(BIOME_ID_MOONMEADOW),
        name: "Moonmeadow",
        target: {
          continentalness: 1000,
          erosion: 2000,
          peaks: -1500,
          temperature: 500,
          humidity: 1500,
          depth: 0,
        },
      },
      {
        id: BiomeId(BIOME_ID_SILVERPINE),
        name: "Silverpine",
        target: {
          continentalness: 4500,
          erosion: -2500,
          peaks: 4500,
          temperature: -4000,
          humidity: 2500,
          depth: 0,
        },
      },
      {
        id: BiomeId(BIOME_ID_STARLIGHT_CANYON),
        name: "StarlightCanyon",
        target: {
          continentalness: 3000,
          erosion: -1500,
          peaks: 2000,
          temperature: 5000,
          humidity: -4500,
          depth: 0,
        },
      },
      {
        id: BiomeId(BIOME_ID_LUNAR_GROTTO),
        name: "LunarGrotto",
        target: {
          continentalness: 0,
          erosion: 0,
          peaks: 0,
          temperature: -500,
          humidity: 2000,
          depth: 7500,
        },
      },
      {
        id: BiomeId(BIOME_ID_CRYSTAL_CAVERN),
        name: "CrystalCavern",
        target: {
          continentalness: 1500,
          erosion: -1000,
          peaks: 1000,
          temperature: -2000,
          humidity: 6000,
          depth: 9000,
        },
      },
    ],
  }
}

///|
fn hash2d_i64(seed : UInt64, x : Int64, z : Int64) -> UInt64 {
  let h1 = splitmix64(seed ^ (x.reinterpret_as_uint64() * 0xD1B54A32D192ED03UL))
  splitmix64(h1 ^ (z.reinterpret_as_uint64() * 0x94D049BB133111EBUL))
}

///|
fn hash3d_i64(seed : UInt64, x : Int64, y : Int64, z : Int64) -> UInt64 {
  let h1 = hash2d_i64(seed, x, z)
  splitmix64(h1 ^ (y.reinterpret_as_uint64() * 0xBF58476D1CE4E5B9UL))
}

///|
fn clamp_i32(v : Int32, lo : Int32, hi : Int32) -> Int32 {
  if v < lo {
    lo
  } else if v > hi {
    hi
  } else {
    v
  }
}

///|
fn smoothstep_q10(t : Int64) -> Int64 {
  // t in [0, 1024]; returns (3*t^2 - 2*t^3) in [0, 1024]
  (t * t * (3072L - 2L * t)) >> 20
}

///|
fn lerp_q10(a : Int64, b : Int64, t : Int64) -> Int64 {
  a + (((b - a) * t) >> 10)
}

///|
fn hash_to_signed_10k(h : UInt64) -> Int64 {
  (h % 20001UL).reinterpret_as_int64() - 10000L
}

///|
/// Pure integer 2D value noise over arbitrary 64-bit world coordinates, returning `[-10000, 10000]`.
pub fn fixed_value_noise_2d(
  seed : UInt64,
  x : Int64,
  z : Int64,
  cell_shift : Int32,
) -> Int64 {
  let shift = clamp_i32(cell_shift, 1, 10)
  let gx = x >> shift
  let gz = z >> shift
  let mask = (1L << shift) - 1L
  let fx = ((x & mask) << 10) >> shift
  let fz = ((z & mask) << 10) >> shift
  let u = smoothstep_q10(fx)
  let v = smoothstep_q10(fz)
  let n00 = hash_to_signed_10k(hash2d_i64(seed, gx, gz))
  let n10 = hash_to_signed_10k(hash2d_i64(seed, gx + 1L, gz))
  let n01 = hash_to_signed_10k(hash2d_i64(seed, gx, gz + 1L))
  let n11 = hash_to_signed_10k(hash2d_i64(seed, gx + 1L, gz + 1L))
  let nx0 = lerp_q10(n00, n10, u)
  let nx1 = lerp_q10(n01, n11, u)
  lerp_q10(nx0, nx1, v)
}

///|
/// Pure integer 3D value noise over arbitrary 64-bit world coordinates, returning `[-10000, 10000]`.
pub fn fixed_value_noise_3d(
  seed : UInt64,
  x : Int64,
  y : Int64,
  z : Int64,
  cell_shift : Int32,
) -> Int64 {
  let shift = clamp_i32(cell_shift, 1, 10)
  let gx = x >> shift
  let gy = y >> shift
  let gz = z >> shift
  let mask = (1L << shift) - 1L
  let fx = ((x & mask) << 10) >> shift
  let fy = ((y & mask) << 10) >> shift
  let fz = ((z & mask) << 10) >> shift
  let u = smoothstep_q10(fx)
  let v = smoothstep_q10(fy)
  let w = smoothstep_q10(fz)
  let c000 = hash_to_signed_10k(hash3d_i64(seed, gx, gy, gz))
  let c100 = hash_to_signed_10k(hash3d_i64(seed, gx + 1L, gy, gz))
  let c010 = hash_to_signed_10k(hash3d_i64(seed, gx, gy + 1L, gz))
  let c110 = hash_to_signed_10k(hash3d_i64(seed, gx + 1L, gy + 1L, gz))
  let c001 = hash_to_signed_10k(hash3d_i64(seed, gx, gy, gz + 1L))
  let c101 = hash_to_signed_10k(hash3d_i64(seed, gx + 1L, gy, gz + 1L))
  let c011 = hash_to_signed_10k(hash3d_i64(seed, gx, gy + 1L, gz + 1L))
  let c111 = hash_to_signed_10k(hash3d_i64(seed, gx + 1L, gy + 1L, gz + 1L))
  let x00 = lerp_q10(c000, c100, u)
  let x10 = lerp_q10(c010, c110, u)
  let x01 = lerp_q10(c001, c101, u)
  let x11 = lerp_q10(c011, c111, u)
  let y0 = lerp_q10(x00, x10, v)
  let y1 = lerp_q10(x01, x11, v)
  lerp_q10(y0, y1, w)
}

///|
fn fixed_fbm_2d(
  seed : UInt64,
  x : Int64,
  z : Int64,
  base_shift : Int32,
  octaves : Int32,
) -> Int32 {
  let mut sum = 0L
  let mut norm = 0L
  let mut weight = 1024L
  let mut shift = base_shift
  for o in 0..<octaves {
    let s = seed ^ (o.to_uint64() * 0x9E3779B97F4A7C15UL)
    sum = sum + fixed_value_noise_2d(s, x, z, shift) * weight
    norm = norm + weight
    weight = weight >> 1
    if shift > 1 {
      shift = shift - 1
    }
  }
  if norm == 0L {
    0
  } else {
    clamp_i32((sum / norm).to_int(), -10000, 10000)
  }
}

///|
fn fixed_fbm_3d(
  seed : UInt64,
  x : Int64,
  y : Int64,
  z : Int64,
  base_shift : Int32,
  octaves : Int32,
) -> Int32 {
  let mut sum = 0L
  let mut norm = 0L
  let mut weight = 1024L
  let mut shift = base_shift
  for o in 0..<octaves {
    let s = seed ^ (o.to_uint64() * 0xBF58476D1CE4E5B9UL)
    sum = sum + fixed_value_noise_3d(s, x, y, z, shift) * weight
    norm = norm + weight
    weight = weight >> 1
    if shift > 1 {
      shift = shift - 1
    }
  }
  if norm == 0L {
    0
  } else {
    clamp_i32((sum / norm).to_int(), -10000, 10000)
  }
}

///|
fn abs_i64(v : Int64) -> Int64 {
  if v < 0L {
    -v
  } else {
    v
  }
}

///|
fn fixed_ridged_2d(
  seed : UInt64,
  x : Int64,
  z : Int64,
  base_shift : Int32,
  octaves : Int32,
) -> Int32 {
  let mut sum = 0L
  let mut norm = 0L
  let mut weight = 1024L
  let mut shift = base_shift
  for o in 0..<octaves {
    let s = seed ^ (o.to_uint64() * 0x94D049BB133111EBUL)
    let raw = fixed_value_noise_2d(s, x, z, shift)
    // Map |raw| in [0, 10000] to ridge in [-10000, 10000]
    let ridge = 10000L - abs_i64(raw) * 2L
    sum = sum + ridge * weight
    norm = norm + weight
    weight = weight >> 1
    if shift > 1 {
      shift = shift - 1
    }
  }
  if norm == 0L {
    0
  } else {
    clamp_i32((sum / norm).to_int(), -10000, 10000)
  }
}

///|
/// Sample the six quantized climate parameters at 3D world coordinate `(x, y, z)`.
/// Note: v2 `climate_at(UInt64, Int32, Int32) -> (Double, Double)` stays intact for backwards compatibility;
/// use `climate_at_v3(params, x, y, z)` or `params.climate_at(x, y, z)` for v3 6-parameter climate.
pub fn climate_at_v3(
  params : GenParams,
  x : Int64,
  y : Int32,
  z : Int64,
) -> Climate {
  let seed = params.seed
  let continentalness = fixed_fbm_2d(seed ^ 0xC0A71AE000000001UL, x, z, 7, 3)
  let erosion = fixed_fbm_2d(seed ^ 0xE20510A000000002UL, x, z, 6, 3)
  let peaks = fixed_ridged_2d(seed ^ 0xBEA4500000000003UL, x, z, 6, 3)
  let temperature = fixed_fbm_3d(
    seed ^ 0x7EAB000000000004UL,
    x,
    y.to_int64(),
    z,
    6,
    2,
  )
  let humidity = fixed_fbm_3d(
    seed ^ 0x40A1D00000000005UL,
    x,
    y.to_int64(),
    z,
    6,
    2,
  )
  // Depth increases monotonically below estimated surface height (~24) so shallow points
  // route to surface biomes and deep underground points route to cave biomes.
  let surface_est = 22 + (continentalness / 2500) + (peaks / 2500) - (erosion / 3000)
  let depth = if y >= surface_est {
    0
  } else {
    clamp_i32((surface_est - y) * 550, 0, 10000)
  }
  { continentalness, erosion, peaks, temperature, humidity, depth }
}

///|
/// Method alias on `GenParams` for v3 six-parameter climate sampling (`SC3-A-003`).
pub fn GenParams::climate_at(
  self : GenParams,
  x : Int64,
  y : Int32,
  z : Int64,
) -> Climate {
  climate_at_v3(self, x, y, z)
}

///|
/// Squared Euclidean distance in 6-parameter climate space (exact `Int64`, zero overflow).
pub fn climate_distance_sq(a : Climate, b : Climate) -> Int64 {
  let dc = (a.continentalness - b.continentalness).to_int64()
  let de = (a.erosion - b.erosion).to_int64()
  let dp = (a.peaks - b.peaks).to_int64()
  let dt = (a.temperature - b.temperature).to_int64()
  let dh = (a.humidity - b.humidity).to_int64()
  let dd = (a.depth - b.depth).to_int64()
  dc * dc + de * de + dp * dp + dt * dt + dh * dh + dd * dd
}

///|
/// Route a 6-parameter climate sample to the nearest biome in `table`.
/// On an exact distance tie, selects the entry with the lower `BiomeId`.
pub fn route_biome(table : BiomeTable, c : Climate) -> BiomeId {
  if table.entries.is_empty() {
    return BiomeId(BIOME_ID_MOONMEADOW)
  }
  let mut best_id = table.entries[0].id
  let mut best_dist = climate_distance_sq(c, table.entries[0].target)
  for i in 1..<table.entries.length() {
    let entry = table.entries[i]
    let d = climate_distance_sq(c, entry.target)
    if d < best_dist || (d == best_dist && entry.id.0 < best_id.0) {
      best_dist = d
      best_id = entry.id
    }
  }
  best_id
}
