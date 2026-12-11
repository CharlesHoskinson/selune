///|
/// Local Voronoi aquifers (`SC3-A-006`).
/// Evaluates purely from world `(x, y, z)` so adjacent chunks always agree on fluid and level
/// across shared faces regardless of chunk generation order, while distinct caves inside a
/// chunk can have independent local aquifer levels.

///|
#derive(Eq, Compare, Hash, Debug)
pub(all) struct AquiferCell {
  fluid : Byte
  level : Int32
}

///|
/// Pure world-space 3D Voronoi aquifer lookup.
/// Grid cells are 8x16x8 blocks, allowing two caves in one 16x48x16 chunk to occupy
/// distinct local aquifer cells while any cell straddling a chunk boundary yields identical
/// `AquiferCell` values on both sides of the shared face.
pub fn aquifer_at(
  params : GenParams,
  x : Int64,
  y : Int32,
  z : Int64,
) -> AquiferCell {
  let y64 = y.to_int64()
  let gx = x >> 3
  let gy = y64 >> 4
  let gz = z >> 3
  let mut best_d2 = 0x7FFFFFFFFFFFFFFFL
  let mut best_cx = gx
  let mut best_cy = gy
  let mut best_cz = gz
  let mut best_hash = 0UL
  for dcy in -1L..<=1L {
    let cy = gy + dcy
    for dcz in -1L..<=1L {
      let cz = gz + dcz
      for dcx in -1L..<=1L {
        let cx = gx + dcx
        let h = hash3d_i64(params.seed ^ 0xA001FE2000000001UL, cx, cy, cz)
        // Jittered Voronoi site strictly inside the 8x16x8 cell.
        let px = cx * 8L + 1L + ((h >> 4) % 6UL).reinterpret_as_int64()
        let py = cy * 16L + 2L + ((h >> 12) % 12UL).reinterpret_as_int64()
        let pz = cz * 8L + 1L + ((h >> 20) % 6UL).reinterpret_as_int64()
        let dx = x - px
        let dy = y64 - py
        let dz = z - pz
        let d2 = dx * dx + dy * dy + dz * dz
        if d2 < best_d2 ||
          (
            d2 == best_d2 &&
            (
              cx < best_cx ||
              (cx == best_cx && (cz < best_cz || (cz == best_cz && cy < best_cy)))
            )
          ) {
          best_d2 = d2
          best_cx = cx
          best_cy = cy
          best_cz = cz
          best_hash = h
        }
      }
    }
  }
  // Local aquifer level spans [4, 21] (independent of global WATER_LEVEL=14).
  let level = 4 + ((best_hash >> 28) % 18UL).to_int()
  // Deep cells occasionally hold mineral spring fluid (`BLOCK_TEARS_CRYSTAL` or `BLOCK_WATER`);
  // standard underground aquifers use `BLOCK_WATER`.
  let fluid : Byte = if (best_hash >> 40) % 11UL == 0UL && level <= 8 {
    BLOCK_TEARS_CRYSTAL.to_byte()
  } else {
    BLOCK_WATER.to_byte()
  }
  { fluid, level }
}

///|
/// Fill carved underground cave air cells below their local aquifer level with the local fluid.
pub fn fill_aquifers(
  params : GenParams,
  key : ChunkKey,
  data : ChunkData,
) -> Unit {
  if !params.enable_aquifers {
    return
  }
  let (ox, oz) = key.block_origin()
  for lz in 0..<CHUNK_D {
    let wz = oz + lz.to_int64()
    for lx in 0..<CHUNK_W {
      let wx = ox + lx.to_int64()
      // Find the highest solid terrain block in this column to distinguish open sky from caves.
      let mut top_solid = 0
      for y = CHUNK_H - 1; y >= 1; y = y - 1 {
        let (id, _) = data.get(lx, y, lz)
        if id != BLOCK_AIR.to_byte() && id != BLOCK_WATER.to_byte() {
          top_solid = y
          break
        }
      }
      // Fill underground cave cavities below their local aquifer level.
      for y in 1..<top_solid {
        let (id, _) = data.get(lx, y, lz)
        if id == BLOCK_AIR.to_byte() {
          let aq = aquifer_at(params, wx, y, wz)
          if aq.fluid != b'\x00' && y <= aq.level {
            data.set(lx, y, lz, aq.fluid, b'\x00')
          }
        }
      }
    }
  }
}
