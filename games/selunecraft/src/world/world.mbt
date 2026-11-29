///|
/// Single 16x48x16 voxel chunk (`12,288` voxels).
pub(all) struct Chunk {
  cx : Int
  cz : Int
  blocks : FixedArray[Byte]
  mut dirty : Bool
}

///|
/// Full 7x7 chunk world (`112 x 48 x 112` = `602,112` voxels) with per-voxel BFS block light (`0..15`).
pub(all) struct World {
  seed : UInt64
  chunks : Array[Chunk]
  mut dirty_list : Array[Int]
  block_light : FixedArray[Int]
}

///|
pub const CHUNK_VOXEL_COUNT : Int = 12288

///|
pub const WORLD_VOXEL_COUNT : Int = 602112

///|
fn world_voxel_index(x : Int, y : Int, z : Int) -> Int {
  (y * WORLD_D + z) * WORLD_W + x
}

///|
fn pack_coord(x : Int, y : Int, z : Int) -> Int {
  (y << 14) | (z << 7) | x
}

///|
/// Read propagated emissive block light (`0..15`) at world coordinates `(x, y, z)`.
pub fn World::get_block_light(self : World, x : Int, y : Int, z : Int) -> Int {
  if x < 0 || x >= WORLD_W || y < 0 || y >= WORLD_H || z < 0 || z >= WORLD_D {
    return 0
  }
  self.block_light[world_voxel_index(x, y, z)]
}

///|
/// Full-world 6-neighbor BFS emissive block-light propagation (`0..15`), seeded from
/// `BLOCK_LANTERN` (15) and `BLOCK_TEARS_CRYSTAL` (13), attenuating by 1 per non-opaque step.
pub fn World::recompute_all_block_light(self : World) -> Unit {
  for i in 0..<WORLD_VOXEL_COUNT {
    self.block_light[i] = 0
  }
  let queue : Array[Int] = []
  for y in 0..<WORLD_H {
    for z in 0..<WORLD_D {
      for x in 0..<WORLD_W {
        let em = block_emission(self.get_block(x, y, z))
        if em > 0 {
          self.block_light[world_voxel_index(x, y, z)] = em
          queue.push(pack_coord(x, y, z))
        }
      }
    }
  }
  let mut head = 0
  while head < queue.length() {
    let p = queue[head]
    head = head + 1
    let x = p & 127
    let z = (p >> 7) & 127
    let y = p >> 14
    let lv = self.block_light[world_voxel_index(x, y, z)]
    if lv <= 1 {
      continue
    }
    let next_lv = lv - 1
    if x + 1 < WORLD_W {
      let nidx = world_voxel_index(x + 1, y, z)
      if next_lv > self.block_light[nidx] &&
        block_transmits_light(self.get_block(x + 1, y, z)) {
        self.block_light[nidx] = next_lv
        queue.push(pack_coord(x + 1, y, z))
      }
    }
    if x > 0 {
      let nidx = world_voxel_index(x - 1, y, z)
      if next_lv > self.block_light[nidx] &&
        block_transmits_light(self.get_block(x - 1, y, z)) {
        self.block_light[nidx] = next_lv
        queue.push(pack_coord(x - 1, y, z))
      }
    }
    if y + 1 < WORLD_H {
      let nidx = world_voxel_index(x, y + 1, z)
      if next_lv > self.block_light[nidx] &&
        block_transmits_light(self.get_block(x, y + 1, z)) {
        self.block_light[nidx] = next_lv
        queue.push(pack_coord(x, y + 1, z))
      }
    }
    if y > 0 {
      let nidx = world_voxel_index(x, y - 1, z)
      if next_lv > self.block_light[nidx] &&
        block_transmits_light(self.get_block(x, y - 1, z)) {
        self.block_light[nidx] = next_lv
        queue.push(pack_coord(x, y - 1, z))
      }
    }
    if z + 1 < WORLD_D {
      let nidx = world_voxel_index(x, y, z + 1)
      if next_lv > self.block_light[nidx] &&
        block_transmits_light(self.get_block(x, y, z + 1)) {
        self.block_light[nidx] = next_lv
        queue.push(pack_coord(x, y, z + 1))
      }
    }
    if z > 0 {
      let nidx = world_voxel_index(x, y, z - 1)
      if next_lv > self.block_light[nidx] &&
        block_transmits_light(self.get_block(x, y, z - 1)) {
        self.block_light[nidx] = next_lv
        queue.push(pack_coord(x, y, z - 1))
      }
    }
  }
}

///|
fn World::mark_light_dirty_voxel(self : World, x : Int, z : Int) -> Unit {
  let cx = x / CHUNK_W
  let cz = z / CHUNK_D
  let lx = x % CHUNK_W
  let lz = z % CHUNK_D
  self.mark_chunk_dirty(cx, cz)
  if lx == 0 && cx > 0 {
    self.mark_chunk_dirty(cx - 1, cz)
  }
  if lx == CHUNK_W - 1 && cx + 1 < WORLD_CHUNKS_X {
    self.mark_chunk_dirty(cx + 1, cz)
  }
  if lz == 0 && cz > 0 {
    self.mark_chunk_dirty(cx, cz - 1)
  }
  if lz == CHUNK_D - 1 && cz + 1 < WORLD_CHUNKS_Z {
    self.mark_chunk_dirty(cx, cz + 1)
  }
}

///|
/// Exact localized radius-16 BFS block-light update around `(bx0, by0, bz0)`.
/// Marks every chunk (and adjacent border chunk) whose lighting changed dirty.
fn World::recompute_block_light_local(
  self : World,
  bx0 : Int,
  by0 : Int,
  bz0 : Int,
  old_id : Int,
  new_id : Int,
) -> Unit {
  // Fast O(1) skip when neither block is emissive and no light exists in the 7-voxel neighborhood.
  if block_emission(old_id) == 0 && block_emission(new_id) == 0 {
    let any_light = self.get_block_light(bx0, by0, bz0) > 0 ||
      self.get_block_light(bx0 + 1, by0, bz0) > 0 ||
      self.get_block_light(bx0 - 1, by0, bz0) > 0 ||
      self.get_block_light(bx0, by0 + 1, bz0) > 0 ||
      self.get_block_light(bx0, by0 - 1, bz0) > 0 ||
      self.get_block_light(bx0, by0, bz0 + 1) > 0 ||
      self.get_block_light(bx0, by0, bz0 - 1) > 0
    if !any_light {
      return
    }
  }
  let x0 = if bx0 - 16 < 0 { 0 } else { bx0 - 16 }
  let x1 = if bx0 + 16 >= WORLD_W { WORLD_W - 1 } else { bx0 + 16 }
  let y0 = if by0 - 16 < 0 { 0 } else { by0 - 16 }
  let y1 = if by0 + 16 >= WORLD_H { WORLD_H - 1 } else { by0 + 16 }
  let z0 = if bz0 - 16 < 0 { 0 } else { bz0 - 16 }
  let z1 = if bz0 + 16 >= WORLD_D { WORLD_D - 1 } else { bz0 + 16 }
  let sx = x1 - x0 + 1
  let sy = y1 - y0 + 1
  let sz = z1 - z0 + 1
  let old_light = FixedArray::make(sx * sy * sz, 0)
  let queue : Array[Int] = []

  // 1. Snapshot prior light, reset box, and seed internal emissive blocks.
  for y in y0..<=y1 {
    let ly = y - y0
    for z in z0..<=z1 {
      let lz = z - z0
      for x in x0..<=x1 {
        let lx = x - x0
        let vidx = world_voxel_index(x, y, z)
        old_light[(ly * sz + lz) * sx + lx] = self.block_light[vidx]
        let em = block_emission(self.get_block(x, y, z))
        self.block_light[vidx] = em
        if em > 0 {
          queue.push(pack_coord(x, y, z))
        }
      }
    }
  }

  // 2. Seed light flowing inward from outer boundary cells (at distance 16, unaffected by edit).
  let seed_inward = fn(ox : Int, oy : Int, oz : Int, ix : Int, iy : Int, iz : Int) {
    let out_l = self.block_light[world_voxel_index(ox, oy, oz)]
    if out_l > 1 {
      let cand = out_l - 1
      let idx = world_voxel_index(ix, iy, iz)
      if cand > self.block_light[idx] && block_transmits_light(self.get_block(ix, iy, iz)) {
        self.block_light[idx] = cand
        queue.push(pack_coord(ix, iy, iz))
      }
    }
  }
  if x0 > 0 {
    for y in y0..<=y1 {
      for z in z0..<=z1 {
        seed_inward(x0 - 1, y, z, x0, y, z)
      }
    }
  }
  if x1 + 1 < WORLD_W {
    for y in y0..<=y1 {
      for z in z0..<=z1 {
        seed_inward(x1 + 1, y, z, x1, y, z)
      }
    }
  }
  if y0 > 0 {
    for z in z0..<=z1 {
      for x in x0..<=x1 {
        seed_inward(x, y0 - 1, z, x, y0, z)
      }
    }
  }
  if y1 + 1 < WORLD_H {
    for z in z0..<=z1 {
      for x in x0..<=x1 {
        seed_inward(x, y1 + 1, z, x, y1, z)
      }
    }
  }
  if z0 > 0 {
    for y in y0..<=y1 {
      for x in x0..<=x1 {
        seed_inward(x, y, z0 - 1, x, y, z0)
      }
    }
  }
  if z1 + 1 < WORLD_D {
    for y in y0..<=y1 {
      for x in x0..<=x1 {
        seed_inward(x, y, z1 + 1, x, y, z1)
      }
    }
  }

  // 3. Propagate BFS strictly inside [x0..x1, y0..y1, z0..z1].
  let mut head = 0
  while head < queue.length() {
    let p = queue[head]
    head = head + 1
    let x = p & 127
    let z = (p >> 7) & 127
    let y = p >> 14
    let lv = self.block_light[world_voxel_index(x, y, z)]
    if lv <= 1 {
      continue
    }
    let next_lv = lv - 1
    if x + 1 <= x1 {
      let nidx = world_voxel_index(x + 1, y, z)
      if next_lv > self.block_light[nidx] &&
        block_transmits_light(self.get_block(x + 1, y, z)) {
        self.block_light[nidx] = next_lv
        queue.push(pack_coord(x + 1, y, z))
      }
    }
    if x - 1 >= x0 {
      let nidx = world_voxel_index(x - 1, y, z)
      if next_lv > self.block_light[nidx] &&
        block_transmits_light(self.get_block(x - 1, y, z)) {
        self.block_light[nidx] = next_lv
        queue.push(pack_coord(x - 1, y, z))
      }
    }
    if y + 1 <= y1 {
      let nidx = world_voxel_index(x, y + 1, z)
      if next_lv > self.block_light[nidx] &&
        block_transmits_light(self.get_block(x, y + 1, z)) {
        self.block_light[nidx] = next_lv
        queue.push(pack_coord(x, y + 1, z))
      }
    }
    if y - 1 >= y0 {
      let nidx = world_voxel_index(x, y - 1, z)
      if next_lv > self.block_light[nidx] &&
        block_transmits_light(self.get_block(x, y - 1, z)) {
        self.block_light[nidx] = next_lv
        queue.push(pack_coord(x, y - 1, z))
      }
    }
    if z + 1 <= z1 {
      let nidx = world_voxel_index(x, y, z + 1)
      if next_lv > self.block_light[nidx] &&
        block_transmits_light(self.get_block(x, y, z + 1)) {
        self.block_light[nidx] = next_lv
        queue.push(pack_coord(x, y, z + 1))
      }
    }
    if z - 1 >= z0 {
      let nidx = world_voxel_index(x, y, z - 1)
      if next_lv > self.block_light[nidx] &&
        block_transmits_light(self.get_block(x, y, z - 1)) {
        self.block_light[nidx] = next_lv
        queue.push(pack_coord(x, y, z - 1))
      }
    }
  }

  // 4. Mark every chunk whose voxel lighting changed (plus border neighbors) dirty.
  for y in y0..<=y1 {
    let ly = y - y0
    for z in z0..<=z1 {
      let lz = z - z0
      for x in x0..<=x1 {
        let lx = x - x0
        if self.block_light[world_voxel_index(x, y, z)] !=
          old_light[(ly * sz + lz) * sx + lx] {
          self.mark_light_dirty_voxel(x, z)
        }
      }
    }
  }
}

///|
pub fn World::chunk_index(cx : Int, cz : Int) -> Int {
  cz * WORLD_CHUNKS_X + cx
}

///|
pub fn chunk_local_index(lx : Int, y : Int, lz : Int) -> Int {
  (y * CHUNK_D + lz) * CHUNK_W + lx
}

///|
fn World::mark_chunk_dirty(self : World, cx : Int, cz : Int) -> Unit {
  if cx < 0 || cx >= WORLD_CHUNKS_X || cz < 0 || cz >= WORLD_CHUNKS_Z {
    return
  }
  let idx = World::chunk_index(cx, cz)
  let ch = self.chunks[idx]
  if !ch.dirty {
    ch.dirty = true
    self.dirty_list.push(idx)
  }
}

///|
/// Fast internal voxel setter used during world generation (no dirty-list churn).
fn World::set_raw(self : World, x : Int, y : Int, z : Int, id : Int) -> Unit {
  if x < 0 || x >= WORLD_W || y < 0 || y >= WORLD_H || z < 0 || z >= WORLD_D {
    return
  }
  let cx = x / CHUNK_W
  let cz = z / CHUNK_D
  let lx = x % CHUNK_W
  let lz = z % CHUNK_D
  let ch = self.chunks[World::chunk_index(cx, cz)]
  ch.blocks[chunk_local_index(lx, y, lz)] = id.to_byte()
}

///|
/// Read block ID at world coordinates `(x, y, z)`. Returns `BLOCK_AIR` out of bounds.
pub fn World::get_block(self : World, x : Int, y : Int, z : Int) -> Int {
  if x < 0 || x >= WORLD_W || y < 0 || y >= WORLD_H || z < 0 || z >= WORLD_D {
    return BLOCK_AIR
  }
  let cx = x / CHUNK_W
  let cz = z / CHUNK_D
  let lx = x % CHUNK_W
  let lz = z % CHUNK_D
  self.chunks[World::chunk_index(cx, cz)].blocks[chunk_local_index(lx, y, lz)].to_int()
}

///|
/// Write block ID at world coordinates `(x, y, z)`, recompute localized BFS block light,
/// and mark owning + adjacent chunks dirty whenever geometry or lighting changes across borders.
pub fn World::set_block(
  self : World,
  x : Int,
  y : Int,
  z : Int,
  id : Int,
) -> Bool {
  if x < 0 ||
    x >= WORLD_W ||
    y < 0 ||
    y >= WORLD_H ||
    z < 0 ||
    z >= WORLD_D ||
    id < 0 ||
    id > BLOCK_BEDROCK {
    return false
  }
  let cx = x / CHUNK_W
  let cz = z / CHUNK_D
  let lx = x % CHUNK_W
  let lz = z % CHUNK_D
  let idx = World::chunk_index(cx, cz)
  let lidx = chunk_local_index(lx, y, lz)
  let old_id = self.chunks[idx].blocks[lidx].to_int()
  self.chunks[idx].blocks[lidx] = id.to_byte()
  self.mark_chunk_dirty(cx, cz)
  if lx == 0 && cx > 0 {
    self.mark_chunk_dirty(cx - 1, cz)
  }
  if lx == CHUNK_W - 1 && cx + 1 < WORLD_CHUNKS_X {
    self.mark_chunk_dirty(cx + 1, cz)
  }
  if lz == 0 && cz > 0 {
    self.mark_chunk_dirty(cx, cz - 1)
  }
  if lz == CHUNK_D - 1 && cz + 1 < WORLD_CHUNKS_Z {
    self.mark_chunk_dirty(cx, cz + 1)
  }
  self.recompute_block_light_local(x, y, z, old_id, id)
  true
}

///|
/// Returns the highest solid block `y + 1` at `(x, z)` so entities spawn safely above ground.
pub fn World::spawn_height(self : World, x : Int, z : Int) -> Int {
  let clamped_x = if x < 0 {
    0
  } else if x >= WORLD_W {
    WORLD_W - 1
  } else {
    x
  }
  let clamped_z = if z < 0 {
    0
  } else if z >= WORLD_D {
    WORLD_D - 1
  } else {
    z
  }
  let mut y = WORLD_H - 1
  for ;; {
    if y < 0 {
      break
    }
    if block_is_solid(self.get_block(clamped_x, y, clamped_z)) {
      return y + 1
    }
    y = y - 1
  }
  WATER_LEVEL + 1
}

///|
/// Pop the next dirty chunk index (`0..48`), clearing its `dirty` flag, or `-1` if none.
pub fn World::pop_dirty_chunk(self : World) -> Int {
  match self.dirty_list.pop() {
    Some(idx) => {
      self.chunks[idx].dirty = false
      idx
    }
    None => -1
  }
}

///|
pub fn World::dirty_count(self : World) -> Int {
  self.dirty_list.length()
}

///|
/// Deterministic FNV-1a 64-bit digest over world seed and all 602,112 voxels.
pub fn World::world_hash(self : World) -> UInt64 {
  let mut h : UInt64 = 14695981039346656037UL ^ self.seed
  let prime : UInt64 = 1099511628211UL
  for ch in self.chunks {
    for i in 0..<CHUNK_VOXEL_COUNT {
      h = (h ^ ch.blocks[i].to_int().to_uint64()) * prime
    }
  }
  h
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
fn terrain_height(
  seed : UInt64,
  x : Int,
  z : Int,
  lake_cx : Double,
  lake_cz : Double,
) -> Int {
  let fx = x.to_double()
  let fz = z.to_double()
  // Rolling macro hills + ridged mountain relief + fine terrain detail
  let macro_n = fbm_2d(seed, fx * 0.020, fz * 0.020, 4, persistence=0.52)
  let ridge_n = ridged_fbm_2d(
    seed ^ 0x52494447455F3244UL,
    fx * 0.024,
    fz * 0.024,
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
  // Carve seed-varied scenic lake basin flanking spawn so water vistas are always visible
  let lake_dx = fx - lake_cx
  let lake_dz = fz - lake_cz
  let lake_dist_sq = lake_dx * lake_dx + lake_dz * lake_dz
  let lake_dip = if lake_dist_sq < 256.0 {
    let t = 1.0 - lake_dist_sq / 256.0
    t * t * 10.5
  } else {
    0.0
  }

  // Amplify ridge peaks slightly toward world margins for dramatic horizon silhouettes
  let edge_dx = (fx - 56.0) / 56.0
  let edge_dz = (fz - 56.0) / 56.0
  let edge_boost = (edge_dx * edge_dx + edge_dz * edge_dz) * 5.0
  let mut h = 7.0 + macro_n * 16.5 + ridge_n * (13.0 + edge_boost) +
    (detail_n - 0.5) * 4.0 - lake_dip

  // Smoothly blend spawn plaza (56, 56), Moonstone Shrine (56, 67), and beacon (56, 48)
  // onto scenic dry walkable high ground (~y=18) overlooking the lake & ridged hills.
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
  } else if hi > 38 {
    38
  } else {
    hi
  }
}

///|
/// Carves 3 deterministic hillside cave mouths that visibly break the surface and descend
/// into deep subterranean caverns with a subtle glowing Tears Crystal marker inside.
fn World::carve_surface_caves(
  self : World,
  heights : FixedArray[Int],
  lake_cx : Double,
  lake_cz : Double,
) -> Unit {
  let rng = Xorshift64::new(self.seed ^ 0xC4FE0001CAFE0002UL)
  // Four outer quadrant candidates; pick the 3 farthest from the scenic lake basin.
  let sectors : Array[(Int, Int)] = [
    (22 + rng.next_int(7) - 3, 22 + rng.next_int(7) - 3),
    (88 + rng.next_int(7) - 3, 22 + rng.next_int(7) - 3),
    (22 + rng.next_int(7) - 3, 88 + rng.next_int(7) - 3),
    (88 + rng.next_int(7) - 3, 88 + rng.next_int(7) - 3),
  ]
  // Identify sector closest to the lake and skip it so all 3 cave mouths stay dry.
  let mut skip_idx = 0
  let mut min_lake_d2 = 1.0e18
  for i in 0..<sectors.length() {
    let (sx, sz) = sectors[i]
    let ddx = sx.to_double() - lake_cx
    let ddz = sz.to_double() - lake_cz
    let d2 = ddx * ddx + ddz * ddz
    if d2 < min_lake_d2 {
      min_lake_d2 = d2
      skip_idx = i
    }
  }

  for i in 0..<sectors.length() {
    if i == skip_idx {
      continue
    }
    let (sx, sz) = sectors[i]
    // Find highest hillside peak in sector to tunnel into.
    let mut peak_x = sx
    let mut peak_z = sz
    let mut peak_h = 0
    for dz in -10..<=10 {
      let wz = sz + dz
      if wz < 14 || wz >= WORLD_D - 14 {
        continue
      }
      for dx in -10..<=10 {
        let wx = sx + dx
        if wx < 14 || wx >= WORLD_W - 14 {
          continue
        }
        let h = heights[wz * WORLD_W + wx]
        if h > peak_h {
          peak_h = h
          peak_x = wx
          peak_z = wz
        }
      }
    }
    // Direction from world center toward hilltop peak so mouth opens facing inward/visible flank.
    let vx0 = (peak_x - 56).to_double()
    let vz0 = (peak_z - 56).to_double()
    let vlen = (vx0 * vx0 + vz0 * vz0).sqrt()
    let dir_x = if vlen > 0.001 { vx0 / vlen } else { 1.0 }
    let dir_z = if vlen > 0.001 { vz0 / vlen } else { 0.0 }
    // Mouth starts ~6 blocks down the flank toward center and bores back into the hill.
    let mx0 = (peak_x.to_double() - dir_x * 6.0).to_int()
    let mz0 = (peak_z.to_double() - dir_z * 6.0).to_int()
    let mx = if mx0 < 10 { 10 } else if mx0 > WORLD_W - 11 { WORLD_W - 11 } else { mx0 }
    let mz = if mz0 < 10 { 10 } else if mz0 > WORLD_D - 11 { WORLD_D - 11 } else { mz0 }
    let mh0 = heights[mz * WORLD_W + mx]
    let mh = if mh0 < WATER_LEVEL + 2 { WATER_LEVEL + 2 } else { mh0 }
    let perp_x = -dir_z
    let perp_z = dir_x
    let sway_sign = if i % 2 == 0 { 1.0 } else { -1.0 }

    let mut deep_x = mx
    let mut deep_y = 6
    let mut deep_z = mz
    for s in 0..<24 {
      let t = s.to_double()
      let wave = ((s % 8) - 4).to_double() * 0.25 * sway_sign
      let cx = mx.to_double() + dir_x * (t * 0.85) + perp_x * wave
      let cz = mz.to_double() + dir_z * (t * 0.85) + perp_z * wave
      let cy_raw = mh.to_double() - 0.5 - t * 0.48
      let cy = if cy_raw < 4.5 { 4.5 } else { cy_raw }
      let rad = if s < 4 { 2.25 } else if s >= 17 { 2.7 } else { 2.05 }
      let r2 = rad * rad
      let icx = cx.to_int()
      let icy = cy.to_int()
      let icz = cz.to_int()
      if s == 20 {
        deep_x = icx
        deep_y = if icy - 2 < 2 { 2 } else { icy - 2 }
        deep_z = icz
      }
      let max_dy = if s < 3 { 4 } else { 2 }
      for dy in -2..<=max_dy {
        let by = icy + dy
        if by < 2 || by >= WORLD_H - 2 {
          continue
        }
        for dz in -3..<=3 {
          let bz = icz + dz
          if bz < 2 || bz >= WORLD_D - 2 {
            continue
          }
          for dx in -3..<=3 {
            let bx = icx + dx
            if bx < 2 || bx >= WORLD_W - 2 {
              continue
            }
            let dxs = bx - 56
            let dzs = bz - 59
            if dxs * dxs + dzs * dzs < 225 {
              continue
            }
            let dxf = dx.to_double()
            let dyf = dy.to_double()
            let dzf = dz.to_double()
            let open_mouth = s < 3 && (dxf * dxf + dzf * dzf) <= 3.6 && dy >= -1
            let inside_sphere = dxf * dxf + dzf * dzf + dyf * dyf * 1.25 <= r2
            if !open_mouth && !inside_sphere {
              continue
            }
            let cur = self.get_block(bx, by, bz)
            let above = self.get_block(bx, by + 1, bz)
            if cur == BLOCK_WATER || above == BLOCK_WATER {
              continue
            }
            self.set_raw(bx, by, bz, BLOCK_AIR)
          }
        }
      }
    }
    // Place a faint glowing Tears Crystal on the cavern floor so cave mouths beckon visually.
    if deep_x >= 3 &&
      deep_x < WORLD_W - 3 &&
      deep_z >= 3 &&
      deep_z < WORLD_D - 3 &&
      deep_y >= 2 &&
      deep_y < WORLD_H - 3 &&
      self.get_block(deep_x, deep_y, deep_z) == BLOCK_AIR {
      self.set_raw(deep_x, deep_y - 1, deep_z, BLOCK_STONE)
      self.set_raw(deep_x, deep_y, deep_z, BLOCK_TEARS_CRYSTAL)
    }
  }
}

///|
fn World::place_tree(
  self : World,
  x : Int,
  ground_y : Int,
  z : Int,
  trunk_h : Int,
) -> Unit {
  if x < 3 || x >= WORLD_W - 3 || z < 3 || z >= WORLD_D - 3 {
    return
  }
  if ground_y + trunk_h + 3 >= WORLD_H {
    return
  }
  // Trunk
  for dy in 1..<=trunk_h {
    self.set_raw(x, ground_y + dy, z, BLOCK_WOOD)
  }
  // Rounded leaf canopy
  let top = ground_y + trunk_h
  for dy in -1..<=2 {
    let radius = if dy == 2 { 1 } else if dy == -1 { 2 } else { 2 }
    for dx in -radius..<=radius {
      for dz in -radius..<=radius {
        if dy == 2 && dx != 0 && dz != 0 {
          continue
        }
        if dy != 2 && (dx == radius || dx == -radius) && (dz == radius || dz == -radius) {
          continue
        }
        let bx = x + dx
        let by = top + dy
        let bz = z + dz
        if self.get_block(bx, by, bz) == BLOCK_AIR {
          self.set_raw(bx, by, bz, BLOCK_LEAVES)
        }
      }
    }
  }
}

///|
/// Build the iconic white-marble Selûne Moonstone Shrine near spawn `(56, *, 67)`
/// with glowing `BLOCK_TEARS_CRYSTAL` altar, reflective moon-pool, glass skylight,
/// and `BLOCK_LANTERN` pillars so the player spawns facing a memorable landmark!
fn World::build_moonstone_shrine(self : World, heights : FixedArray[Int]) -> Unit {
  let cx = 56
  let cz = 67
  let base_y = heights[cz * WORLD_W + cx] + 1
  if base_y + 11 >= WORLD_H {
    return
  }

  // Stepped marble foundation & courtyard (9x9)
  for dx in -4..<=4 {
    for dz in -4..<=4 {
      let wx = cx + dx
      let wz = cz + dz
      let is_corner = (dx == -4 || dx == 4) && (dz == -4 || dz == 4)
      if is_corner {
        continue
      }
      // Solid marble plinth down to terrain so nothing floats
      let th = heights[wz * WORLD_W + wx]
      let start_y = if th < base_y - 4 { th } else { base_y - 4 }
      for y in start_y..<=base_y {
        if y > 0 {
          self.set_raw(wx, y, wz, BLOCK_MARBLE)
        }
      }
      // Clear air above courtyard
      for y in (base_y + 1)..<=(base_y + 10) {
        self.set_raw(wx, y, wz, BLOCK_AIR)
      }
    }
  }

  // Shallow reflective moon-pool ring around central pedestal
  for dx in -2..<=2 {
    for dz in -2..<=2 {
      let abs_dx = if dx < 0 { -dx } else { dx }
      let abs_dz = if dz < 0 { -dz } else { dz }
      if (abs_dx == 2 || abs_dz == 2) && !(abs_dx == 2 && abs_dz == 2) {
        self.set_raw(cx + dx, base_y, cz + dz, BLOCK_WATER)
      }
    }
  }

  // 4 Marble pillars with Silverfire Lantern capitals
  let pillar_offsets : Array[(Int, Int)] = [(-3, -3), (3, -3), (-3, 3), (3, 3)]
  for pos in pillar_offsets {
    let (px, pz) = pos
    for dy in 1..<=5 {
      self.set_raw(cx + px, base_y + dy, cz + pz, BLOCK_MARBLE)
    }
    self.set_raw(cx + px, base_y + 6, cz + pz, BLOCK_LANTERN)
    self.set_raw(cx + px, base_y + 7, cz + pz, BLOCK_MARBLE)
  }

  // Marble cornice + translucent Glass skylight canopy connecting the pillars
  for dx in -3..<=3 {
    self.set_raw(cx + dx, base_y + 6, cz - 3, BLOCK_MARBLE)
    self.set_raw(cx + dx, base_y + 6, cz + 3, BLOCK_MARBLE)
  }
  for dz in -3..<=3 {
    self.set_raw(cx - 3, base_y + 6, cz + dz, BLOCK_MARBLE)
    self.set_raw(cx + 3, base_y + 6, cz + dz, BLOCK_MARBLE)
  }
  for dx in -2..<=2 {
    for dz in -2..<=2 {
      let abs_dx = if dx < 0 { -dx } else { dx }
      let abs_dz = if dz < 0 { -dz } else { dz }
      if abs_dx == 2 || abs_dz == 2 {
        self.set_raw(cx + dx, base_y + 7, cz + dz, BLOCK_GLASS)
      }
    }
  }
  // Keep exact pillar corners as lanterns + marble caps
  for pos in pillar_offsets {
    let (px, pz) = pos
    self.set_raw(cx + px, base_y + 6, cz + pz, BLOCK_LANTERN)
  }

  // Central Moonstone altar + glowing Tears of Selûne crystal spire
  self.set_raw(cx, base_y + 1, cz, BLOCK_MARBLE)
  self.set_raw(cx - 1, base_y + 1, cz, BLOCK_MARBLE)
  self.set_raw(cx + 1, base_y + 1, cz, BLOCK_MARBLE)
  self.set_raw(cx, base_y + 1, cz - 1, BLOCK_MARBLE)
  self.set_raw(cx, base_y + 1, cz + 1, BLOCK_MARBLE)
  self.set_raw(cx, base_y + 2, cz, BLOCK_TEARS_CRYSTAL)
  self.set_raw(cx, base_y + 3, cz, BLOCK_TEARS_CRYSTAL)
  self.set_raw(cx, base_y + 4, cz, BLOCK_LANTERN)

  // Corner Tears crystals flanking the shrine entrance
  self.set_raw(cx - 2, base_y + 1, cz - 4, BLOCK_TEARS_CRYSTAL)
  self.set_raw(cx + 2, base_y + 1, cz - 4, BLOCK_TEARS_CRYSTAL)

  // Marble stepping walkway leading from spawn (56, *, 56) toward the shrine (56, *, 62)
  for wz in 58..<=62 {
    let ty = heights[wz * WORLD_W + cx]
    self.set_raw(cx, ty, wz, BLOCK_MARBLE)
    self.set_raw(cx - 1, ty, wz, BLOCK_MARBLE)
    self.set_raw(cx + 1, ty, wz, BLOCK_MARBLE)
    // Clear headroom along walkway
    for dy in 1..<=4 {
      self.set_raw(cx, ty + dy, wz, BLOCK_AIR)
      self.set_raw(cx - 1, ty + dy, wz, BLOCK_AIR)
      self.set_raw(cx + 1, ty + dy, wz, BLOCK_AIR)
    }
  }

  // Opposite-side Silverfire Lantern beacon at (56, *, 48) so looking -Z also reveals a landmark
  let bx = 56
  let bz = 48
  let by = heights[bz * WORLD_W + bx]
  if by + 6 < WORLD_H && by >= WATER_LEVEL {
    self.set_raw(bx, by + 1, bz, BLOCK_MARBLE)
    self.set_raw(bx, by + 2, bz, BLOCK_MARBLE)
    self.set_raw(bx, by + 3, bz, BLOCK_TEARS_CRYSTAL)
    self.set_raw(bx, by + 4, bz, BLOCK_LANTERN)
  }
}

///|
/// Generate a complete deterministic 7x7 chunk world (`112 x 48 x 112`) from `seed`.
pub fn World::generate(seed : UInt64) -> World {
  let chunks : Array[Chunk] = []
  for cz in 0..<WORLD_CHUNKS_Z {
    for cx in 0..<WORLD_CHUNKS_X {
      chunks.push({
        cx,
        cz,
        blocks: FixedArray::make(CHUNK_VOXEL_COUNT, b'\x00'),
        dirty: true,
      })
    }
  }
  let world : World = {
    seed,
    chunks,
    dirty_list: [],
    block_light: FixedArray::make(WORLD_VOXEL_COUNT, 0),
  }

  // 1. Precompute seed-varied lake basin & ridged surface heights across the 112x112 grid
  let (lake_cx, lake_cz) = lake_center(seed)
  let heights : FixedArray[Int] = FixedArray::make(WORLD_W * WORLD_D, 16)
  for z in 0..<WORLD_D {
    for x in 0..<WORLD_W {
      heights[z * WORLD_W + x] = terrain_height(seed, x, z, lake_cx, lake_cz)
    }
  }

  // 2. Fill strata: bedrock at y==0, stone, subterranean 3D caves, dirt/sand/grass, lakes
  let cave_seed = seed ^ 0xCAFEBABE12345678UL
  for z in 0..<WORLD_D {
    for x in 0..<WORLD_W {
      let h = heights[z * WORLD_W + x]
      let dx_sp = x - 56
      let dz_sp = z - 59
      let near_landmark = dx_sp * dx_sp + dz_sp * dz_sp < 169

      world.set_raw(x, 0, z, BLOCK_BEDROCK)
      for y in 1..<=h {
        let mut block = if y == h {
          if h <= WATER_LEVEL + 1 { BLOCK_SAND } else { BLOCK_GRASS }
        } else if y >= h - 3 {
          if h <= WATER_LEVEL + 1 { BLOCK_SAND } else { BLOCK_DIRT }
        } else {
          BLOCK_STONE
        }
        // Carve smooth subterranean caves well below surface & away from spawn shrine foundation
        if !near_landmark && y >= 2 && y <= h - 4 && y <= 18 {
          let cn = fbm_3d(
            cave_seed,
            x.to_double() * 0.085,
            y.to_double() * 0.11,
            z.to_double() * 0.085,
            2,
          )
          if cn > 0.67 {
            block = BLOCK_AIR
          }
        }
        world.set_raw(x, y, z, block)
      }
      if h < WATER_LEVEL {
        for y in (h + 1)..<=WATER_LEVEL {
          world.set_raw(x, y, z, BLOCK_WATER)
        }
      }
    }
  }

  // 3. Carve 3 deterministic hillside cave mouths that visibly break the surface
  world.carve_surface_caves(heights, lake_cx, lake_cz)

  // 4. Build scenic Selûne Moonstone Shrine & walkways near spawn
  world.build_moonstone_shrine(heights)

  // 5. Deterministically plant trees with jittered Poisson-disc spacing (min distance >= 6)
  //    so canopies form organic meadows & groves with no visible grid rows from above.
  let rng = Xorshift64::new(seed ^ 0x13579BDF2468ACE0UL)
  let forest_seed = seed ^ 0xF0FE57B10AE00001UL
  let grid_w = WORLD_W / 4 + 1
  let grid_d = WORLD_D / 4 + 1
  let occ = FixedArray::make(grid_w * grid_d, -1)
  let tree_xs : Array[Int] = []
  let tree_zs : Array[Int] = []
  let min_dist_sq = 36
  for _attempt in 0..<720 {
    let tx = 4 + rng.next_int(WORLD_W - 8)
    let tz = 4 + rng.next_int(WORLD_D - 8)
    // Keep spawn area, walkway, beacon & Moonstone Shrine clear of trees
    let dx_s = tx - 56
    let dz_s = tz - 59
    if dx_s * dx_s + dz_s * dz_s <= 225 {
      continue
    }
    let h = heights[tz * WORLD_W + tx]
    if h < WATER_LEVEL + 2 || h > WORLD_H - 10 {
      continue
    }
    if world.get_block(tx, h, tz) != BLOCK_GRASS {
      continue
    }
    // Gentle organic grove density modulation (keep meadows open, hills wooded)
    let grove = fbm_2d(forest_seed, tx.to_double() * 0.045, tz.to_double() * 0.045, 2)
    if grove < 0.28 {
      continue
    }
    let gx = tx / 4
    let gz = tz / 4
    let mut too_close = false
    for dgz in -2..<=2 {
      let ngz = gz + dgz
      if ngz < 0 || ngz >= grid_d {
        continue
      }
      for dgx in -2..<=2 {
        let ngx = gx + dgx
        if ngx < 0 || ngx >= grid_w {
          continue
        }
        let ti = occ[ngz * grid_w + ngx]
        if ti >= 0 {
          let ox = tree_xs[ti] - tx
          let oz = tree_zs[ti] - tz
          if ox * ox + oz * oz < min_dist_sq {
            too_close = true
            break
          }
        }
      }
      if too_close {
        break
      }
    }
    if too_close {
      continue
    }
    let idx = tree_xs.length()
    tree_xs.push(tx)
    tree_zs.push(tz)
    occ[gz * grid_w + gx] = idx
    let trunk_h = 4 + rng.next_int(3)
    world.place_tree(tx, h, tz, trunk_h)
  }

  // 6. Compute initial 6-neighbor BFS emissive block-light field (`0..15`)
  world.recompute_all_block_light()

  // 7. Populate dirty_list ordered farthest-to-nearest from spawn chunk (3, 3),
  //    so `pop_dirty_chunk()` streams the spawn chunk (idx 24) and shrine FIRST!
  let chunk_order : Array[(Int, Int)] = []
  for cz in 0..<WORLD_CHUNKS_Z {
    for cx in 0..<WORLD_CHUNKS_X {
      let dx = cx - 3
      let dz = cz - 3
      let dist_sq = dx * dx + dz * dz
      chunk_order.push((dist_sq, World::chunk_index(cx, cz)))
    }
  }
  // Insertion sort descending by dist_sq (farthest at index 0, spawn chunk 24 at end -> popped first!)
  for i in 1..<chunk_order.length() {
    let key = chunk_order[i]
    let mut j = i
    for ;; {
      if j <= 0 {
        break
      }
      let prev = chunk_order[j - 1]
      if prev.0 < key.0 || (prev.0 == key.0 && prev.1 < key.1) {
        chunk_order[j] = prev
        j = j - 1
      } else {
        break
      }
    }
    chunk_order[j] = key
  }
  for item in chunk_order {
    world.dirty_list.push(item.1)
  }

  world
}
