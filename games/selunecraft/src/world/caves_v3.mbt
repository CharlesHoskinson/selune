///|
/// 3D noise cave carving separate from tunnel carvers (`SC3-A-005`).
/// Pure integer 3D noise fields guarantee cross-target determinism.

///|
fn is_carvable_terrain(id : Byte) -> Bool {
  let b = id.to_int()
  b == BLOCK_STONE ||
  b == BLOCK_DIRT ||
  b == BLOCK_GRASS ||
  b == BLOCK_SAND ||
  b == BLOCK_CANYON_SANDSTONE ||
  b == BLOCK_MARBLE ||
  b == BLOCK_SNOW ||
  b == BLOCK_STARLIGHT_SAND
}

///|
/// Evaluate the 3D cave noise field at world coordinate `(wx, y, wz)`.
/// Returns `true` when either the cheese cave chamber field or the spaghetti ribbon field
/// opens a cave volume at this voxel.
pub fn noise_cave_open_at(
  seed : UInt64,
  wx : Int64,
  y : Int32,
  wz : Int64,
) -> Bool {
  if y <= 1 || y >= CHUNK_H - 2 {
    return false
  }
  let y64 = y.to_int64()
  // Cheese chamber field: low-frequency 3D noise opens caverns when strongly positive.
  let cheese = fixed_value_noise_3d(seed ^ 0xCAFE0001C4EE5E01UL, wx, y64, wz, 3)
  if cheese > 5200L {
    return true
  }
  // Spaghetti field: intersection of two independent 3D zero-level sheets.
  let s1 = fixed_value_noise_3d(seed ^ 0xCAFE00025BA6E771UL, wx, y64, wz, 3)
  let s2 = fixed_value_noise_3d(seed ^ 0xCAFE00035BA6E772UL, wx, y64, wz, 3)
  let r2 = s1 * s1 + s2 * s2
  r2 < 2250000L // radius < 1500 out of 10000
}

///|
/// Carve 3D noise caves (cheese + spaghetti) into `data` for chunk `key`.
/// Controlled by `params.enable_noise_caves` and separate from `carve_tunnels`.
pub fn carve_noise_caves(
  params : GenParams,
  key : ChunkKey,
  data : ChunkData,
) -> Unit {
  if !params.enable_noise_caves {
    return
  }
  let (ox, oz) = key.block_origin()
  for y in 2..<(CHUNK_H - 2) {
    for lz in 0..<CHUNK_D {
      let wz = oz + lz.to_int64()
      for lx in 0..<CHUNK_W {
        let wx = ox + lx.to_int64()
        let (id, _) = data.get(lx, y, lz)
        if is_carvable_terrain(id) && noise_cave_open_at(params.seed, wx, y, wz) {
          data.set(lx, y, lz, BLOCK_AIR.to_byte(), b'\x00')
        }
      }
    }
  }
}

///|
/// Carve classic worm-style tunnel carvers into `data` for chunk `key`.
/// Kept strictly separate from `carve_noise_caves` so fixtures can disable tunnels independently.
pub fn carve_tunnels(
  params : GenParams,
  key : ChunkKey,
  data : ChunkData,
) -> Unit {
  if !params.enable_tunnels {
    return
  }
  let (ox, oz) = key.block_origin()
  // Check local 3x3 chunk neighbourhood for tunnel origins (using Int64 offsets to avoid overflow).
  let cx64 = key.cx.to_int64()
  let cz64 = key.cz.to_int64()
  for dcz in -1L..<=1L {
    for dcx in -1L..<=1L {
      let ncx = cx64 + dcx
      let ncz = cz64 + dcz
      let h = hash2d_i64(params.seed ^ 0x70AA310000000001UL, ncx, ncz)
      if (h & 3UL) != 0UL {
        continue
      }
      let start_x = ncx * 16L + ((h >> 4) & 15UL).reinterpret_as_int64()
      let start_z = ncz * 16L + ((h >> 8) & 15UL).reinterpret_as_int64()
      let start_y = 6 + ((h >> 12) % 14UL).to_int()
      let dir_x = ((h >> 16) % 3UL).reinterpret_as_int64() - 1L
      let dir_z = ((h >> 20) % 3UL).reinterpret_as_int64() - 1L
      let eff_dx = if dir_x == 0L && dir_z == 0L { 1L } else { dir_x }
      for step in 0..<18 {
        let sx = start_x + eff_dx * step.to_int64()
        let sz = start_z + dir_z * step.to_int64()
        let sy = clamp_i32(start_y + ((step % 5) - 2) / 2, 3, CHUNK_H - 6)
        for dy in -1..<=1 {
          let wy = sy + dy
          if wy <= 1 || wy >= CHUNK_H - 2 {
            continue
          }
          for dz in -1..<=1 {
            let wz = sz + dz.to_int64()
            let lz = (wz - oz).to_int()
            if lz < 0 || lz >= CHUNK_D {
              continue
            }
            for dx in -1..<=1 {
              let wx = sx + dx.to_int64()
              let lx = (wx - ox).to_int()
              if lx < 0 || lx >= CHUNK_W {
                continue
              }
              if dx * dx + dy * dy + dz * dz <= 2 {
                let (id, _) = data.get(lx, wy, lz)
                if is_carvable_terrain(id) {
                  data.set(lx, wy, lz, BLOCK_AIR.to_byte(), b'\x00')
                }
              }
            }
          }
        }
      }
    }
  }
}
