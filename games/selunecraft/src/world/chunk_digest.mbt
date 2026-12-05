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

  data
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
