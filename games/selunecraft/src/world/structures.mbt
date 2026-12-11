///|
/// Biome-coherent structure placement (`SC3-A-007`).
/// Every structure definition must list at least one allowed biome, and every placed
/// `StructureStart` is verified against the routed biome at its placement coordinates.

///|
#derive(Eq, Compare, Hash, Debug)
pub(all) struct StructureDef {
  kind : Int32
  name : String
  spacing : Int32
  separation : Int32
  allowed_biomes : Array[BiomeId]
}

///|
#derive(Eq, Compare, Hash, Debug)
pub(all) struct StructureStart {
  kind : Int32
  x : Int64
  y : Int32
  z : Int64
}

///|
pub const STRUCTURE_MOON_SHRINE : Int32 = 1

///|
pub const STRUCTURE_CANYON_OBELISK : Int32 = 2

///|
/// Default v3 structure definitions with explicit biome allow-lists.
pub fn default_structure_defs() -> Array[StructureDef] {
  [
    {
      kind: STRUCTURE_MOON_SHRINE,
      name: "moon_shrine",
      spacing: 4,
      separation: 1,
      allowed_biomes: [
        BiomeId(BIOME_ID_MOONMEADOW),
        BiomeId(BIOME_ID_SILVERPINE),
      ],
    },
    {
      kind: STRUCTURE_CANYON_OBELISK,
      name: "canyon_obelisk",
      spacing: 5,
      separation: 1,
      allowed_biomes: [BiomeId(BIOME_ID_STARLIGHT_CANYON)],
    },
  ]
}

///|
/// Validate a structure definition before generation (`SC3-A-007` negative control:
/// rejects any structure definition whose allowed biome list is empty).
pub fn validate_structure_def(def : StructureDef) -> Result[Unit, PackError] {
  if def.name.is_empty() {
    return Err(InvalidField("structure.name"))
  }
  if def.allowed_biomes.is_empty() {
    return Err(EmptyStructureBiomes(def.name))
  }
  if def.spacing <= 0 || def.separation < 0 || def.separation >= def.spacing {
    return Err(InvalidField("structure.spacing:" + def.name))
  }
  Ok(())
}

///|
fn floor_div_i64(a : Int64, b : Int64) -> Int64 {
  let q = a / b
  let r = a % b
  if r != 0L && (a < 0L) != (b < 0L) {
    q - 1L
  } else {
    q
  }
}

///|
fn biome_list_contains(list : Array[BiomeId], target : BiomeId) -> Bool {
  for b in list {
    if b == target {
      return true
    }
  }
  false
}

///|
/// Compute biome-coherent structure starts originating in chunk `key`.
pub fn structure_starts(
  params : GenParams,
  key : ChunkKey,
) -> Array[StructureStart] {
  let out : Array[StructureStart] = []
  let cx64 = key.cx.to_int64()
  let cz64 = key.cz.to_int64()
  let (ox, oz) = key.block_origin()
  for def in params.structures {
    if def.allowed_biomes.is_empty() || def.spacing <= 0 {
      continue
    }
    let sp = def.spacing.to_int64()
    let span = (def.spacing - def.separation).to_int64()
    if span <= 0L {
      continue
    }
    let reg_x = floor_div_i64(cx64, sp)
    let reg_z = floor_div_i64(cz64, sp)
    let h = hash3d_i64(
      params.seed ^ 0x5720C70200000001UL,
      reg_x,
      def.kind.to_int64(),
      reg_z,
    )
    let off_x = (h % span.reinterpret_as_uint64()).reinterpret_as_int64()
    let off_z = ((h >> 16) % span.reinterpret_as_uint64()).reinterpret_as_int64()
    let cand_cx = reg_x * sp + off_x
    let cand_cz = reg_z * sp + off_z
    if cand_cx == cx64 && cand_cz == cz64 {
      let lx = 4 + ((h >> 32) % 8UL).to_int()
      let lz = 4 + ((h >> 40) % 8UL).to_int()
      let wx = ox + lx.to_int64()
      let wz = oz + lz.to_int64()
      // Estimate surface elevation from the density graph at (wx, wz).
      let mut sy = 24
      for y = CHUNK_H - 2; y >= 1; y = y - 1 {
        if params.density.sample(wx, y, wz) > 0.0 {
          sy = y + 1
          break
        }
      }
      let climate = climate_at_v3(params, wx, sy, wz)
      let biome = route_biome(params.biomes, climate)
      if biome_list_contains(def.allowed_biomes, biome) {
        out.push({ kind: def.kind, x: wx, y: sy, z: wz })
      }
    }
  }
  out
}
