///|
/// Seed-deterministic chunk generation and canonical SHA-256 chunk digest (`SC3-A-002`).
/// Pure MoonBit FIPS 180-4 SHA-256 and pure integer/dyadic generation guarantee
/// byte-identical canonical digests across `native`, `js`, and `wasm-gc` in any request order.

///|
pub const GEN_VERSION_V3 : Int32 = 1

///|
pub const DEFAULT_DATAPACK_DIGEST : String = "builtin-v3"

///|
pub(all) struct GenParams {
  seed : UInt64
  generator_version : Int32
  datapack_digest : String
  biomes : BiomeTable
  density : DensityGraph
  structures : Array[StructureDef]
  enable_noise_caves : Bool
  enable_tunnels : Bool
  enable_aquifers : Bool
}

///|
pub fn GenParams::default(seed : UInt64) -> GenParams {
  {
    seed,
    generator_version: GEN_VERSION_V3,
    datapack_digest: DEFAULT_DATAPACK_DIGEST,
    biomes: default_biome_table(),
    density: DensityGraph::default_overworld(seed),
    structures: default_structure_defs(),
    enable_noise_caves: true,
    enable_tunnels: true,
    enable_aquifers: true,
  }
}

///|
pub fn GenParams::from_datapack(seed : UInt64, pack : DataPack) -> GenParams {
  {
    seed,
    generator_version: GEN_VERSION_V3,
    datapack_digest: pack.digest,
    biomes: pack.biomes,
    density: pack.density.with_seed(seed),
    structures: pack.structures,
    enable_noise_caves: true,
    enable_tunnels: true,
    enable_aquifers: true,
  }
}

///|
fn write_density_fingerprint(sb : StringBuilder, d : DensityGraph) -> Unit {
  sb.write_string("root=")
  sb.write_string(d.root.to_string())
  sb.write_string(";nodes=")
  for node in d.nodes {
    match node {
      Constant(v) => {
        sb.write_string("C:")
        sb.write_string(v.reinterpret_as_uint64().to_string())
      }
      Noise(i) => {
        sb.write_string("N:")
        sb.write_string(i.to_string())
      }
      Spline(i) => {
        sb.write_string("S:")
        sb.write_string(i.to_string())
      }
      Add(a, b) => {
        sb.write_string("A:")
        sb.write_string(a.to_string())
        sb.write_string(",")
        sb.write_string(b.to_string())
      }
      Mul(a, b) => {
        sb.write_string("M:")
        sb.write_string(a.to_string())
        sb.write_string(",")
        sb.write_string(b.to_string())
      }
      Clamp(n, lo, hi) => {
        sb.write_string("K:")
        sb.write_string(n.to_string())
        sb.write_string(",")
        sb.write_string(lo.reinterpret_as_uint64().to_string())
        sb.write_string(",")
        sb.write_string(hi.reinterpret_as_uint64().to_string())
      }
      YGradient(y0, y1) => {
        sb.write_string("Y:")
        sb.write_string(y0.to_string())
        sb.write_string(",")
        sb.write_string(y1.to_string())
      }
      Cache(n) => {
        sb.write_string("H:")
        sb.write_string(n.to_string())
      }
    }
    sb.write_string("|")
  }
  sb.write_string(";noises=")
  for nc in d.noises {
    sb.write_string(nc.salt.to_string())
    sb.write_string(",")
    sb.write_string(nc.cell_shift.to_string())
    sb.write_string(",")
    sb.write_string(nc.octaves.to_string())
    sb.write_string(",")
    sb.write_string(if nc.is_3d { "1" } else { "0" })
    sb.write_string("|")
  }
  sb.write_string(";splines=")
  for sp in d.splines {
    sb.write_string(sp.input_node.to_string())
    sb.write_string("[")
    for pt in sp.points {
      sb.write_string(pt.location.reinterpret_as_uint64().to_string())
      sb.write_string(":")
      sb.write_string(pt.value.reinterpret_as_uint64().to_string())
      sb.write_string(",")
    }
    sb.write_string("]|")
  }
}

///|
/// Canonical SHA-256 hex digest of `GenParams` configuration, folding
/// `datapack_digest`, the structural `density` graph, and the cave/tunnel/aquifer
/// feature flags so mutating any generator parameter changes the effective digest.
pub fn GenParams::effective_digest(self : GenParams) -> String {
  let sb = StringBuilder()
  sb.write_string("pack=")
  sb.write_string(self.datapack_digest)
  sb.write_string(";caves=")
  sb.write_string(if self.enable_noise_caves { "1" } else { "0" })
  sb.write_string(";tunnels=")
  sb.write_string(if self.enable_tunnels { "1" } else { "0" })
  sb.write_string(";aquifers=")
  sb.write_string(if self.enable_aquifers { "1" } else { "0" })
  sb.write_string(";density=")
  write_density_fingerprint(sb, self.density)
  sha256_utf8_hex(sb.to_string())
}

///|
/// Effective seed incorporating `seed`, `generator_version`, `datapack_digest`,
/// `density` graph structure, and cave/tunnel/aquifer feature flags.
pub fn GenParams::effective_seed(self : GenParams) -> UInt64 {
  let eff_digest = self.effective_digest()
  if self.generator_version == GEN_VERSION_V3 &&
    self.datapack_digest == DEFAULT_DATAPACK_DIGEST &&
    self.enable_noise_caves &&
    self.enable_tunnels &&
    self.enable_aquifers &&
    eff_digest == GenParams::default(0UL).effective_digest() {
    return self.seed
  }
  let digest = sha256_bytes(@utf8.encode(eff_digest))
  let mut d_lo = 0UL
  for i in 0..<8 {
    d_lo = (d_lo << 8) | digest[i].to_int().to_uint64()
  }
  splitmix64(
    self.seed ^
    (self.generator_version.to_int64().reinterpret_as_uint64() * 0x9E3779B97F4A7C15UL) ^
    d_lo,
  )
}

///|
/// Chunk block storage composed of three 16x16x16 `PalettedSubchunk`s (`y in 0..47`).
pub struct ChunkData {
  key : ChunkKey
  subchunks : FixedArray[PalettedSubchunk]
}

///|
pub fn ChunkData::empty(key : ChunkKey) -> ChunkData {
  {
    key,
    subchunks: [
      PalettedSubchunk::empty(),
      PalettedSubchunk::empty(),
      PalettedSubchunk::empty(),
    ],
  }
}

///|
pub fn ChunkData::chunk_key(self : ChunkData) -> ChunkKey {
  self.key
}

///|
pub fn ChunkData::subchunk(self : ChunkData, sy : Int32) -> PalettedSubchunk {
  let clamped = clamp_i32(sy, 0, SUBCHUNKS_PER_CHUNK - 1)
  self.subchunks[clamped]
}

///|
pub fn ChunkData::get(
  self : ChunkData,
  lx : Int32,
  y : Int32,
  lz : Int32,
) -> (Byte, Byte) {
  if lx < 0 || lx >= CHUNK_W || y < 0 || y >= CHUNK_H || lz < 0 || lz >= CHUNK_D {
    return (b'\x00', b'\x00')
  }
  let sy = y >> 4
  let ly = y & 15
  self.subchunks[sy].get(lx, ly, lz)
}

///|
pub fn ChunkData::set(
  self : ChunkData,
  lx : Int32,
  y : Int32,
  lz : Int32,
  id : Byte,
  meta : Byte,
) -> Unit {
  if lx < 0 || lx >= CHUNK_W || y < 0 || y >= CHUNK_H || lz < 0 || lz >= CHUNK_D {
    return
  }
  let sy = y >> 4
  let ly = y & 15
  self.subchunks[sy].set(lx, ly, lz, id, meta)
}

///|
fn surface_blocks_for_biome(biome : BiomeId) -> (Byte, Byte) {
  match biome.0 {
    1 => (BLOCK_SNOW.to_byte(), BLOCK_DIRT.to_byte())
    2 => (BLOCK_CANYON_SANDSTONE.to_byte(), BLOCK_STARLIGHT_SAND.to_byte())
    _ => (BLOCK_GRASS.to_byte(), BLOCK_DIRT.to_byte())
  }
}

///|
/// Pure deterministic chunk generator producing a `ChunkData` from `(params, key)` alone.
pub fn generate_chunk(params : GenParams, key : ChunkKey) -> ChunkData {
  let eff_seed = params.effective_seed()
  let eff_density = params.density.with_seed(eff_seed)
  let eff_params : GenParams = {
    seed: eff_seed,
    generator_version: GEN_VERSION_V3,
    datapack_digest: DEFAULT_DATAPACK_DIGEST,
    biomes: params.biomes,
    density: eff_density,
    structures: params.structures,
    enable_noise_caves: params.enable_noise_caves,
    enable_tunnels: params.enable_tunnels,
    enable_aquifers: params.enable_aquifers,
  }
  let data = ChunkData::empty(key)
  let (ox, oz) = key.block_origin()
  let node_n = eff_density.node_count()
  let scratch_vals = FixedArray::make(node_n, 0.0)
  let scratch_valid = FixedArray::make(node_n, false)

  // Stage 1: Evaluate density graph and surface blocks per (lx, lz) column.
  let solid_col = FixedArray::make(CHUNK_H, false)
  for lz in 0..<CHUNK_D {
    let wz = oz + lz.to_int64()
    for lx in 0..<CHUNK_W {
      let wx = ox + lx.to_int64()
      let mut top_solid = 0
      solid_col[0] = true
      for y in 1..<CHUNK_H {
        let d = eff_density.sample_with_scratch(
          wx,
          y,
          wz,
          scratch_vals,
          scratch_valid,
        )
        let is_solid = d > 0.0
        solid_col[y] = is_solid
        if is_solid {
          top_solid = y
        }
      }
      let surface_climate = climate_at_v3(eff_params, wx, top_solid, wz)
      let surface_biome = route_biome(eff_params.biomes, surface_climate)
      let (top_block, sub_block) = surface_blocks_for_biome(surface_biome)
      data.set(lx, 0, lz, BLOCK_BEDROCK.to_byte(), b'\x00')
      for y in 1..<CHUNK_H {
        if solid_col[y] {
          let bid = if y == top_solid {
            top_block
          } else if y >= top_solid - 2 {
            sub_block
          } else {
            BLOCK_STONE.to_byte()
          }
          data.set(lx, y, lz, bid, b'\x00')
        }
      }
    }
  }

  // Stage 2: 3D noise caves (separate from tunnel carvers).
  if eff_params.enable_noise_caves {
    carve_noise_caves(eff_params, key, data)
  }

  // Stage 3: Tunnel carvers.
  if eff_params.enable_tunnels {
    carve_tunnels(eff_params, key, data)
  }

  // Stage 4: Local aquifers.
  if eff_params.enable_aquifers {
    fill_aquifers(eff_params, key, data)
  }

  // Stage 5: Deterministic surface features & Moonstone Shrine.
  // Gated on `structures.length() > 0` and at least one terrain-feature stage
  // enabled so flat density-only unit packs (`caves=tunnels=aquifers=false`)
  // remain byte-unchanged; zero neighbor chunk coupling.
  if eff_params.structures.length() > 0 &&
    (eff_params.enable_noise_caves ||
    eff_params.enable_tunnels ||
    eff_params.enable_aquifers) {
    decorate_surface_features(eff_params, key, data)
  }

  data
}

///|
const SURFACE_SEA_LEVEL : Int32 = 15

///|
fn get_blk(data : ChunkData, lx : Int32, y : Int32, lz : Int32) -> Int32 {
  let (id, _) = data.get(lx, y, lz)
  id.to_int()
}

///|
fn set_blk(
  data : ChunkData,
  lx : Int32,
  y : Int32,
  lz : Int32,
  id : Int32,
) -> Unit {
  data.set(lx, y, lz, id.to_byte(), b'\x00')
}

///|
fn fill_col(
  data : ChunkData,
  lx : Int32,
  lz : Int32,
  y0 : Int32,
  y1 : Int32,
  id : Int32,
) -> Unit {
  let lo = clamp_i32(y0, 0, CHUNK_H - 1)
  let hi = clamp_i32(y1, 0, CHUNK_H - 1)
  let b = id.to_byte()
  for y = lo; y <= hi; y = y + 1 {
    data.set(lx, y, lz, b, b'\x00')
  }
}

///|
fn set_air_only(
  data : ChunkData,
  lx : Int32,
  y : Int32,
  lz : Int32,
  id : Int32,
) -> Unit {
  if get_blk(data, lx, y, lz) == BLOCK_AIR {
    set_blk(data, lx, y, lz, id)
  }
}

///|
fn top_solid_in_col(data : ChunkData, lx : Int32, lz : Int32) -> Int32 {
  for y = CHUNK_H - 1; y >= 0; y = y - 1 {
    if block_is_solid(get_blk(data, lx, y, lz)) {
      return y
    }
  }
  0
}

///|
fn is_spawn_raycast_corridor(key : ChunkKey, lx : Int32, lz : Int32) -> Bool {
  key.cx == 3 && key.cz == 3 && lx >= 7 && lx <= 10 && lz >= 7 && lz <= 13
}

///|
fn is_shrine_protected_block(id : Int32) -> Bool {
  id == BLOCK_MARBLE ||
  id == BLOCK_LANTERN ||
  id == BLOCK_TEARS_CRYSTAL ||
  id == BLOCK_GLASS ||
  id == BLOCK_WATER
}

///|
fn try_place_chunk_tree(
  data : ChunkData,
  key : ChunkKey,
  tx : Int32,
  tz : Int32,
  trunk_h : Int32,
  conical : Bool,
) -> Bool {
  if tx < 2 || tx > 13 || tz < 2 || tz > 13 || (key.cx == 3 && key.cz == 4) ||
    (key.cx == 3 && key.cz == 3 &&
      ((tx >= 5 && tx <= 12 && tz >= 5) || (tx >= 3 && tx <= 13 && tz <= 10))) {
    return false
  }
  let base_y = top_solid_in_col(data, tx, tz)
  if base_y < SURFACE_SEA_LEVEL || base_y + trunk_h + 3 >= CHUNK_H {
    return false
  }
  let g = get_blk(data, tx, base_y, tz)
  if (g != BLOCK_GRASS && g != BLOCK_DIRT && g != BLOCK_SNOW) ||
    get_blk(data, tx, base_y + 1, tz) != BLOCK_AIR {
    return false
  }
  let log_id = if conical { BLOCK_SILVERPINE_LOG } else { BLOCK_WOOD }
  let leaf_id = if conical { BLOCK_SILVERPINE_LEAVES } else { BLOCK_LEAVES }
  fill_col(data, tx, tz, base_y + 1, base_y + trunk_h, log_id)
  let top_y = base_y + trunk_h
  for dy = -2; dy <= 2; dy = dy + 1 {
    if !conical && dy == -2 {
      continue
    }
    let rad = if dy <= 0 && (!conical || dy == -2) {
      2
    } else if dy <= 1 {
      1
    } else {
      0
    }
    let max_m = if dy == 1 || (conical && dy == 0) { 1 } else { 3 }
    for dz = -rad; dz <= rad; dz = dz + 1 {
      for dx = -rad; dx <= rad; dx = dx + 1 {
        if !(dx == 0 && dz == 0 && dy < 0) && dx.abs() + dz.abs() <= max_m {
          set_air_only(data, tx + dx, top_y + dy, tz + dz, leaf_id)
        }
      }
    }
  }
  true
}

///|
fn clear_marble_pad(
  data : ChunkData,
  lx : Int32,
  lz : Int32,
  th : Int32,
  base_y : Int32,
  depth : Int32,
  clear_h : Int32,
) -> Unit {
  let lo = clamp_i32(if th < base_y - depth { th } else { base_y - depth }, 1, base_y)
  fill_col(data, lx, lz, lo, base_y, BLOCK_MARBLE)
  fill_col(data, lx, lz, base_y + 1, base_y + clear_h, BLOCK_AIR)
}

///|
fn build_v3_moonstone_shrine(
  data : ChunkData,
  heights : FixedArray[Int32],
) -> Unit {
  let sx = 8
  let sz = 6
  let base_y = clamp_i32(heights[sz * CHUNK_W + sx], 16, 34)
  for dz = -4; dz <= 4; dz = dz + 1 {
    for dx = -4; dx <= 4; dx = dx + 1 {
      let adx = dx.abs()
      let adz = dz.abs()
      if adx == 4 && adz == 4 {
        continue
      }
      let lx = sx + dx
      let lz = sz + dz
      clear_marble_pad(data, lx, lz, heights[lz * CHUNK_W + lx], base_y, 4, 10)
      if (adx == 2) != (adz == 2) {
        set_blk(data, lx, base_y, lz, BLOCK_WATER)
      }
      if adx == 3 && adz == 3 {
        fill_col(data, lx, lz, base_y + 1, base_y + 5, BLOCK_MARBLE)
        set_blk(data, lx, base_y + 6, lz, BLOCK_LANTERN)
        set_blk(data, lx, base_y + 7, lz, BLOCK_MARBLE)
      } else if (adx == 3 && adz <= 3) || (adz == 3 && adx <= 3) {
        set_blk(data, lx, base_y + 6, lz, BLOCK_MARBLE)
      } else if (adx == 2 && adz <= 2) || (adz == 2 && adx <= 2) {
        set_blk(data, lx, base_y + 7, lz, BLOCK_GLASS)
      }
    }
  }
  for d = -1; d <= 1; d = d + 1 {
    set_blk(data, sx + d, base_y + 1, sz, BLOCK_MARBLE)
    set_blk(data, sx, base_y + 1, sz + d, BLOCK_MARBLE)
  }
  fill_col(data, sx, sz, base_y + 2, base_y + 3, BLOCK_TEARS_CRYSTAL)
  set_blk(data, sx, base_y + 4, sz, BLOCK_LANTERN)
  set_blk(data, sx - 2, base_y + 1, sz - 4, BLOCK_TEARS_CRYSTAL)
  set_blk(data, sx + 2, base_y + 1, sz - 4, BLOCK_TEARS_CRYSTAL)
}

///|
fn build_v3_spawn_courtyard(
  data : ChunkData,
  heights : FixedArray[Int32],
) -> Unit {
  let spawn_y = clamp_i32(heights[8 * CHUNK_W + 8], 16, 36)
  for lz = 4; lz <= 8; lz = lz + 1 {
    for lx = 6; lx <= 10; lx = lx + 1 {
      if lz == 8 && (lx < 7 || lx > 9) {
        continue
      }
      clear_marble_pad(data, lx, lz, heights[lz * CHUNK_W + lx], spawn_y, 3, 6)
    }
  }
  set_blk(data, 8, spawn_y + 1, 4, BLOCK_MARBLE)
  set_blk(data, 8, spawn_y + 2, 4, BLOCK_TEARS_CRYSTAL)
  set_blk(data, 8, spawn_y + 3, 4, BLOCK_LANTERN)
  for gx = 4; gx <= 12; gx = gx + 8 {
    let gy = top_solid_in_col(data, gx, 12)
    if gy >= 15 && gy + 6 < CHUNK_H {
      fill_col(data, gx, 12, gy, gy + 3, BLOCK_MARBLE)
      set_blk(data, gx, gy + 4, 12, BLOCK_LANTERN)
      set_blk(data, gx, gy + 5, 12, BLOCK_TEARS_CRYSTAL)
    }
  }
}

///|
/// Stage 5: Deterministic chunk-local surface water ponds, sandy shores,
/// Moonstone Shrine, Moonbirch & Silverpine trees, underground ores & Crystal
/// Cavern crystals, stone outcrops, glowing beacons, and meadow/snow flora.
fn decorate_surface_features(
  eff_params : GenParams,
  key : ChunkKey,
  data : ChunkData,
) -> Unit {
  let heights = FixedArray::make(CHUNK_W * CHUNK_D, 0)
  for lz = 0; lz < CHUNK_D; lz = lz + 1 {
    for lx = 0; lx < CHUNK_W; lx = lx + 1 {
      heights[lz * CHUNK_W + lx] = top_solid_in_col(data, lx, lz)
    }
  }

  // 5a. Surface water ponds & sandy shores (y <= SURFACE_SEA_LEVEL).
  for lz = 0; lz < CHUNK_D; lz = lz + 1 {
    for lx = 0; lx < CHUNK_W; lx = lx + 1 {
      if is_spawn_raycast_corridor(key, lx, lz) {
        continue
      }
      let h = heights[lz * CHUNK_W + lx]
      if h >= 1 && h < SURFACE_SEA_LEVEL {
        let bed = get_blk(data, lx, h, lz)
        if bed == BLOCK_GRASS || bed == BLOCK_DIRT || bed == BLOCK_STONE {
          set_blk(data, lx, h, lz, BLOCK_SAND)
        }
        for y = h + 1; y <= SURFACE_SEA_LEVEL; y = y + 1 {
          set_air_only(data, lx, y, lz, BLOCK_WATER)
        }
      } else if h == SURFACE_SEA_LEVEL || h == SURFACE_SEA_LEVEL + 1 {
        let near_w = (lx > 0 && heights[lz * CHUNK_W + lx - 1] < SURFACE_SEA_LEVEL) ||
          (lx + 1 < CHUNK_W && heights[lz * CHUNK_W + lx + 1] < SURFACE_SEA_LEVEL) ||
          (lz > 0 && heights[(lz - 1) * CHUNK_W + lx] < SURFACE_SEA_LEVEL) ||
          (lz + 1 < CHUNK_D && heights[(lz + 1) * CHUNK_W + lx] < SURFACE_SEA_LEVEL)
        let tb = get_blk(data, lx, h, lz)
        if near_w && (tb == BLOCK_GRASS || tb == BLOCK_DIRT) {
          set_blk(data, lx, h, lz, BLOCK_SAND)
        }
      }
    }
  }

  // 5b. Moonstone Shrine (3,4) & Spawn Courtyard (3,3).
  if key.cx == 3 && key.cz == 4 {
    build_v3_moonstone_shrine(data, heights)
  } else if key.cx == 3 && key.cz == 3 {
    build_v3_spawn_courtyard(data, heights)
  }

  // 5c. Deterministic chunk-local trees & desert glow cacti (lx, lz in [2..13]).
  let tree_seed = hash2d_u64(eff_params.seed ^ 0x54524545UL, key.cx, key.cz)
  let placed = FixedArray::make(12, 0)
  let mut n_placed = 0
  let presets : FixedArray[Int32] = if key.cx == 3 && key.cz == 3 {
    [2, 10, 5, 0, 2, 3, 5, 1]
  } else if (key.cx == 2 || key.cx == 4) && (key.cz == 3 || key.cz == 4) {
    [4, 5, 5, 0, 11, 11, 6, 1, 5, 12, 5, 0]
  } else {
    []
  }
  for k = 0; k < presets.length(); k = k + 4 {
    let tx = presets[k]
    let tz = presets[k + 1]
    if try_place_chunk_tree(data, key, tx, tz, presets[k + 2], presets[k + 3] != 0) {
      placed[n_placed] = (tx << 4) | tz
      n_placed = n_placed + 1
    }
  }

  let mut h_cur = tree_seed
  let target_trees = 2 + (tree_seed & 3UL).to_int()
  for i = 0; i < target_trees; i = i + 1 {
    h_cur = hash3d_u64(h_cur, key.cx, i, key.cz)
    let tx = 2 + ((h_cur >> 4) % 12UL).to_int()
    let tz = 2 + ((h_cur >> 12) % 12UL).to_int()
    let mut near = false
    for j = 0; j < n_placed; j = j + 1 {
      let p = placed[j]
      if (tx - (p >> 4)).abs() < 4 && (tz - (p & 15)).abs() < 4 {
        near = true
        break
      }
    }
    if near {
      continue
    }
    let gy = top_solid_in_col(data, tx, tz)
    if gy < SURFACE_SEA_LEVEL || gy + 9 >= CHUNK_H {
      continue
    }
    let g = get_blk(data, tx, gy, tz)
    if g == BLOCK_SAND || g == BLOCK_STARLIGHT_SAND || g == BLOCK_CANYON_SANDSTONE {
      if get_blk(data, tx, gy + 1, tz) == BLOCK_AIR && !is_spawn_raycast_corridor(key, tx, tz) {
        fill_col(data, tx, tz, gy + 1, gy + 2 + ((h_cur >> 20) & 1UL).to_int(), BLOCK_GLOW_CACTUS)
        placed[n_placed] = (tx << 4) | tz
        n_placed = n_placed + 1
      }
    } else if (g == BLOCK_GRASS || g == BLOCK_SNOW || g == BLOCK_DIRT) &&
      try_place_chunk_tree(data, key, tx, tz, 4 + ((h_cur >> 24) % 4UL).to_int(), g == BLOCK_SNOW || ((h_cur >> 21) & 1UL) == 1UL) {
      placed[n_placed] = (tx << 4) | tz
      n_placed = n_placed + 1
    }
  }

  // 5d. Surface rocks, glowing Moonstone crystals, & meadow/snow flora.
  let feat_seed = hash2d_u64(eff_params.seed ^ 0x43525953UL, key.cx, key.cz)
  let mut rf = feat_seed
  for i = 0; i < 1 + (feat_seed & 1UL).to_int(); i = i + 1 {
    rf = hash3d_u64(rf, key.cx, 100 + i, key.cz)
    let rx = 2 + ((rf >> 4) % 12UL).to_int()
    let rz = 2 + ((rf >> 12) % 12UL).to_int()
    let gy = top_solid_in_col(data, rx, rz)
    if !is_spawn_raycast_corridor(key, rx, rz) && gy >= SURFACE_SEA_LEVEL && gy + 3 < CHUNK_H &&
      get_blk(data, rx, gy + 1, rz) == BLOCK_AIR {
      let g = get_blk(data, rx, gy, rz)
      if !is_shrine_protected_block(g) && g != BLOCK_WOOD && g != BLOCK_LEAVES &&
        g != BLOCK_SILVERPINE_LOG && g != BLOCK_SILVERPINE_LEAVES {
        fill_col(data, rx, rz, gy + 1, gy + 1 + ((rf >> 20) & 1UL).to_int(), BLOCK_COBBLESTONE)
      }
    }
  }

  let spawn_c = key.cx == 3 && key.cz == 3
  if spawn_c || ((feat_seed >> 2) & 1UL) == 1UL {
    let px = if spawn_c { 13 } else { 2 + ((feat_seed >> 16) % 12UL).to_int() }
    let pz = if spawn_c { 13 } else { 2 + ((feat_seed >> 24) % 12UL).to_int() }
    let gy = top_solid_in_col(data, px, pz)
    if !is_spawn_raycast_corridor(key, px, pz) && gy >= SURFACE_SEA_LEVEL && gy + 4 < CHUNK_H &&
      !is_shrine_protected_block(get_blk(data, px, gy, pz)) &&
      get_blk(data, px, gy + 1, pz) == BLOCK_AIR {
      set_blk(data, px, gy + 1, pz, BLOCK_MARBLE)
      set_blk(data, px, gy + 2, pz, BLOCK_TEARS_CRYSTAL)
      if spawn_c || ((feat_seed >> 30) & 1UL) == 1UL {
        set_blk(data, px, gy + 3, pz, BLOCK_LANTERN)
      }
    }
  }

  let mut ff = feat_seed ^ 0x464C4F57UL
  for i = 0; i < 5; i = i + 1 {
    ff = hash3d_u64(ff, key.cx, 200 + i, key.cz)
    let fx = 1 + ((ff >> 4) % 14UL).to_int()
    let fz = 1 + ((ff >> 12) % 14UL).to_int()
    let gy = top_solid_in_col(data, fx, fz)
    if !is_spawn_raycast_corridor(key, fx, fz) && gy >= SURFACE_SEA_LEVEL && gy + 1 < CHUNK_H &&
      get_blk(data, fx, gy + 1, fz) == BLOCK_AIR {
      let g = get_blk(data, fx, gy, fz)
      if g == BLOCK_GRASS {
        set_blk(data, fx, gy + 1, fz, if ((ff >> 20) & 1UL) == 0UL { BLOCK_MOONFLOWER } else { BLOCK_STARROOT })
      } else if g == BLOCK_SNOW {
        set_blk(data, fx, gy + 1, fz, BLOCK_STARROOT)
      }
    }
  }

  // 5e. Underground ore veins (Coal/Iron/Moonsteel) & Crystal Cavern Tears Crystals.
  let (ox, oz) = key.block_origin()
  let ore_seed = eff_params.seed ^ 0x4F524553UL
  for y = 2; y <= 13; y = y + 1 {
    for lz = 0; lz < CHUNK_D; lz = lz + 1 {
      let iz = key.cz * CHUNK_D + lz
      for lx = 0; lx < CHUNK_W; lx = lx + 1 {
        let cid = get_blk(data, lx, y, lz)
        let oh = hash3d_u64(ore_seed, key.cx * CHUNK_W + lx, y, iz)
        if cid == BLOCK_STONE {
          let rem = oh & 63UL
          if rem <= 1UL {
            set_blk(data, lx, y, lz, BLOCK_COAL_ORE)
          } else if rem == 2UL {
            set_blk(data, lx, y, lz, BLOCK_IRON_ORE)
          } else if rem == 3UL && y <= 10 {
            set_blk(data, lx, y, lz, BLOCK_MOONSTEEL_ORE)
          }
        } else if cid == BLOCK_AIR && y <= 10 && (oh & 31UL) == 7UL &&
          get_blk(data, lx, y - 1, lz) == BLOCK_STONE &&
          route_biome(eff_params.biomes, climate_at_v3(eff_params, ox + lx.to_int64(), y, oz + lz.to_int64())).0 == BIOME_ID_CRYSTAL_CAVERN {
          set_blk(data, lx, y, lz, BLOCK_TEARS_CRYSTAL)
        }
      }
    }
  }
}

///|
/// Canonical deterministic byte stream for `ChunkData`:
/// 4-byte ASCII header `"SC3C"`, 4-byte big-endian `cx`, 4-byte big-endian `cz`,
/// followed by all `16 * 48 * 16 = 12288` `(id, meta)` pairs in `(y, z, x)` order.
pub fn ChunkData::canonical_bytes(self : ChunkData) -> Bytes {
  let total = 12 + CHUNK_VOXEL_COUNT * 2
  let buf = FixedArray::make(total, b'\x00')
  let magic = @utf8.encode("SC3C")
  for i in 0..<4 {
    buf[i] = magic[i]
  }
  let ucx = self.key.cx.reinterpret_as_uint()
  let ucz = self.key.cz.reinterpret_as_uint()
  buf[4] = ((ucx >> 24) & 0xFFU).to_byte()
  buf[5] = ((ucx >> 16) & 0xFFU).to_byte()
  buf[6] = ((ucx >> 8) & 0xFFU).to_byte()
  buf[7] = (ucx & 0xFFU).to_byte()
  buf[8] = ((ucz >> 24) & 0xFFU).to_byte()
  buf[9] = ((ucz >> 16) & 0xFFU).to_byte()
  buf[10] = ((ucz >> 8) & 0xFFU).to_byte()
  buf[11] = (ucz & 0xFFU).to_byte()
  let mut pos = 12
  for y in 0..<CHUNK_H {
    let sy = y >> 4
    let ly = y & 15
    let sub = self.subchunks[sy]
    for lz in 0..<CHUNK_D {
      for lx in 0..<CHUNK_W {
        let (id, meta) = sub.get(lx, ly, lz)
        buf[pos] = id
        buf[pos + 1] = meta
        pos = pos + 2
      }
    }
  }
  Bytes::from_array(buf)
}

///|
/// Canonical 64-character lowercase SHA-256 hex digest of this chunk's block data.
pub fn ChunkData::canonical_digest(self : ChunkData) -> String {
  sha256_hex(self.canonical_bytes())
}

///|
fn rotr32(x : UInt32, n : Int32) -> UInt32 {
  (x >> n) | (x << (32 - n))
}

///|
let sha256_k : FixedArray[UInt32] = [
  0x428a2f98U, 0x71374491U, 0xb5c0fbcfU, 0xe9b5dba5U, 0x3956c25bU, 0x59f111f1U,
  0x923f82a4U, 0xab1c5ed5U, 0xd807aa98U, 0x12835b01U, 0x243185beU, 0x550c7dc3U,
  0x72be5d74U, 0x80deb1feU, 0x9bdc06a7U, 0xc19bf174U, 0xe49b69c1U, 0xefbe4786U,
  0x0fc19dc6U, 0x240ca1ccU, 0x2de92c6fU, 0x4a7484aaU, 0x5cb0a9dcU, 0x76f988daU,
  0x983e5152U, 0xa831c66dU, 0xb00327c8U, 0xbf597fc7U, 0xc6e00bf3U, 0xd5a79147U,
  0x06ca6351U, 0x14292967U, 0x27b70a85U, 0x2e1b2138U, 0x4d2c6dfcU, 0x53380d13U,
  0x650a7354U, 0x766a0abbU, 0x81c2c92eU, 0x92722c85U, 0xa2bfe8a1U, 0xa81a664bU,
  0xc24b8b70U, 0xc76c51a3U, 0xd192e819U, 0xd6990624U, 0xf40e3585U, 0x106aa070U,
  0x19a4c116U, 0x1e376c08U, 0x2748774cU, 0x34b0bcb5U, 0x391c0cb3U, 0x4ed8aa4aU,
  0x5b9cca4fU, 0x682e6ff3U, 0x748f82eeU, 0x78a5636fU, 0x84c87814U, 0x8cc70208U,
  0x90befffaU, 0xa4506cebU, 0xbef9a3f7U, 0xc67178f2U,
]

///|
/// Pure MoonBit FIPS 180-4 SHA-256 returning a 32-byte digest.
pub fn sha256_bytes(data : Bytes) -> Bytes {
  let len = data.length()
  let bit_len = len.to_uint64() * 8UL
  // Padded length: len + 1 (0x80) + zeros + 8 (bit_len), multiple of 64.
  let rem = (len + 9) % 64
  let pad_zeros = if rem == 0 { 0 } else { 64 - rem }
  let total = len + 1 + pad_zeros + 8
  let padded = FixedArray::make(total, b'\x00')
  for i in 0..<len {
    padded[i] = data[i]
  }
  padded[len] = b'\x80'
  for i in 0..<8 {
    let shift = (7 - i) * 8
    padded[total - 8 + i] = ((bit_len >> shift) & 0xFFUL).to_byte()
  }

  let mut h0 = 0x6a09e667U
  let mut h1 = 0xbb67ae85U
  let mut h2 = 0x3c6ef372U
  let mut h3 = 0xa54ff53aU
  let mut h4 = 0x510e527fU
  let mut h5 = 0x9b05688cU
  let mut h6 = 0x1f83d9abU
  let mut h7 = 0x5be0cd19U

  let w = FixedArray::make(64, 0U)
  let mut offset = 0
  while offset < total {
    for i in 0..<16 {
      let p = offset + i * 4
      w[i] = (padded[p].to_uint() << 24) |
        (padded[p + 1].to_uint() << 16) |
        (padded[p + 2].to_uint() << 8) |
        padded[p + 3].to_uint()
    }
    for i in 16..<64 {
      let s0 = rotr32(w[i - 15], 7) ^ rotr32(w[i - 15], 18) ^ (w[i - 15] >> 3)
      let s1 = rotr32(w[i - 2], 17) ^ rotr32(w[i - 2], 19) ^ (w[i - 2] >> 10)
      w[i] = w[i - 16] + s0 + w[i - 7] + s1
    }
    let mut a = h0
    let mut b = h1
    let mut c = h2
    let mut d = h3
    let mut e = h4
    let mut f = h5
    let mut g = h6
    let mut h = h7
    for i in 0..<64 {
      let s1 = rotr32(e, 6) ^ rotr32(e, 11) ^ rotr32(e, 25)
      let ch = (e & f) ^ ((e ^ 0xFFFFFFFFU) & g)
      let temp1 = h + s1 + ch + sha256_k[i] + w[i]
      let s0 = rotr32(a, 2) ^ rotr32(a, 13) ^ rotr32(a, 22)
      let maj = (a & b) ^ (a & c) ^ (b & c)
      let temp2 = s0 + maj
      h = g
      g = f
      f = e
      e = d + temp1
      d = c
      c = b
      b = a
      a = temp1 + temp2
    }
    h0 = h0 + a
    h1 = h1 + b
    h2 = h2 + c
    h3 = h3 + d
    h4 = h4 + e
    h5 = h5 + f
    h6 = h6 + g
    h7 = h7 + h
    offset = offset + 64
  }

  let out = FixedArray::make(32, b'\x00')
  let hs : FixedArray[UInt32] = [h0, h1, h2, h3, h4, h5, h6, h7]
  for i in 0..<8 {
    let v = hs[i]
    out[i * 4] = ((v >> 24) & 0xFFU).to_byte()
    out[i * 4 + 1] = ((v >> 16) & 0xFFU).to_byte()
    out[i * 4 + 2] = ((v >> 8) & 0xFFU).to_byte()
    out[i * 4 + 3] = (v & 0xFFU).to_byte()
  }
  Bytes::from_array(out)
}

///|
fn hex_nibble(n : Int32) -> Char {
  if n < 10 {
    (48 + n).unsafe_to_char()
  } else {
    (87 + n).unsafe_to_char()
  }
}

///|
/// Pure MoonBit SHA-256 returning a 64-character lowercase hex string.
pub fn sha256_hex(data : Bytes) -> String {
  let digest = sha256_bytes(data)
  let sb = StringBuilder()
  for i in 0..<32 {
    let b = digest[i].to_int()
    sb.write_char(hex_nibble((b >> 4) & 0xF))
    sb.write_char(hex_nibble(b & 0xF))
  }
  sb.to_string()
}

///|
/// SHA-256 hex digest of a UTF-8 encoded MoonBit string (`@utf8.encode` before hashing).
pub fn sha256_utf8_hex(s : String) -> String {
  sha256_hex(@utf8.encode(s))
}
