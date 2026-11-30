///|
/// Dual-channel chunk-stored lighting (`SC2-013`):
/// - Low nibble (`& 0x0F`): BFS emissive block light (`0..15`) from Lantern (15), Torch (14),
///   Tears Crystal (13), Lit Furnace (13), and Glow Cactus (6).
/// - High nibble (`>> 4`): vertical + BFS sky light (`0..15`).
///
/// Local relighting strictly operates inside the touched chunk and its 8 immediate
/// neighbor chunks (`[cx-1..cx+1, cz-1..cz+1]`), marking only chunks whose light changed dirty.

///|
/// Read packed light byte (`low nibble = block light`, `high nibble = sky light`) in one lookup.
/// Out-of-bounds coordinates return `0xF0` (block_light=0, sky_light=15).
pub fn World::get_light_byte(self : World, x : Int, y : Int, z : Int) -> Int {
  if x < 0 || x >= WORLD_W || y < 0 || y >= WORLD_H || z < 0 || z >= WORLD_D {
    return 0xF0
  }
  self.chunks[(z >> 4) * WORLD_CHUNKS_X + (x >> 4)].light[(y << 8) |
  ((z & 15) << 4) |
  (x & 15)].to_int()
}

///|
/// Read propagated emissive block light (`0..15`) at world coordinates `(x, y, z)`.
pub fn World::get_block_light(self : World, x : Int, y : Int, z : Int) -> Int {
  if x < 0 || x >= WORLD_W || y < 0 || y >= WORLD_H || z < 0 || z >= WORLD_D {
    return 0
  }
  self.chunks[(z >> 4) * WORLD_CHUNKS_X + (x >> 4)].light[(y << 8) |
  ((z & 15) << 4) |
  (x & 15)].to_int() &
  0x0F
}

///|
/// Read propagated sky light (`0..15`) at world coordinates `(x, y, z)`.
/// Coordinates above `WORLD_H - 1` have unobstructed sky light `15`.
pub fn World::get_sky_light(self : World, x : Int, y : Int, z : Int) -> Int {
  if y >= WORLD_H {
    return 15
  }
  if x < 0 || x >= WORLD_W || y < 0 || z < 0 || z >= WORLD_D {
    return 15
  }
  (self.chunks[(z >> 4) * WORLD_CHUNKS_X + (x >> 4)].light[(y << 8) |
  ((z & 15) << 4) |
  (x & 15)].to_int() >>
  4) &
  0x0F
}

///|
/// Combined effective light level (`max(block_light, sky_light)`) for spawning/gameplay queries.
pub fn World::get_max_light(self : World, x : Int, y : Int, z : Int) -> Int {
  let b = self.get_light_byte(x, y, z)
  let bl = b & 0x0F
  let sl = (b >> 4) & 0x0F
  if bl > sl { bl } else { sl }
}

///|
fn World::set_block_light_raw(
  self : World,
  x : Int,
  y : Int,
  z : Int,
  lv : Int,
) -> Unit {
  let ch = self.chunks[(z >> 4) * WORLD_CHUNKS_X + (x >> 4)]
  let lidx = (y << 8) | ((z & 15) << 4) | (x & 15)
  let cur = ch.light[lidx].to_int()
  ch.light[lidx] = ((cur & 0xF0) | (lv & 0x0F)).to_byte()
}

///|
fn World::set_sky_light_raw(
  self : World,
  x : Int,
  y : Int,
  z : Int,
  lv : Int,
) -> Unit {
  let ch = self.chunks[(z >> 4) * WORLD_CHUNKS_X + (x >> 4)]
  let lidx = (y << 8) | ((z & 15) << 4) | (x & 15)
  let cur = ch.light[lidx].to_int()
  ch.light[lidx] = ((cur & 0x0F) | ((lv & 0x0F) << 4)).to_byte()
}

///|
/// Full-world 6-neighbor BFS emissive block-light propagation (`0..15`).
pub fn World::recompute_all_block_light(self : World) -> Unit {
  let queue : Array[Int] = Array(capacity=256)
  for ch in self.chunks {
    let blocks = ch.blocks
    let metas = ch.meta
    let lights = ch.light
    let base_x = ch.cx << 4
    let base_z = ch.cz << 4
    for y = 0; y < WORLD_H; y = y + 1 {
      let y_off = y << 8
      for lz = 0; lz < CHUNK_D; lz = lz + 1 {
        let yz_off = y_off | (lz << 4)
        let wz = base_z + lz
        for lx = 0; lx < CHUNK_W; lx = lx + 1 {
          let lidx = yz_off | lx
          let id = blocks[lidx].to_int()
          let cur_sky = lights[lidx].to_int() & 0xF0
          if id == BLOCK_AIR {
            lights[lidx] = cur_sky.to_byte()
            continue
          }
          let em = if id == BLOCK_FURNACE {
            if (metas[lidx].to_int() & 1) != 0 { 13 } else { 0 }
          } else if block_is_emissive(id) {
            block_emission(id)
          } else {
            0
          }
          if em > 0 {
            lights[lidx] = (cur_sky | em).to_byte()
            queue.push(pack_coord(base_x + lx, y, wz))
          } else {
            lights[lidx] = cur_sky.to_byte()
          }
        }
      }
    }
  }
  self.propagate_block_light_bfs(queue, 0, WORLD_W - 1, 0, WORLD_H - 1, 0, WORLD_D - 1)
}

///|
/// Full-world vertical sky-shaft + 6-neighbor BFS sky-light propagation (`0..15`).
pub fn World::recompute_all_sky_light(self : World) -> Unit {
  // Pass 1: direct chunk-local vertical sky-shaft fill (clears old sky nibble in-place).
  for ch in self.chunks {
    let blocks = ch.blocks
    let lights = ch.light
    for lz = 0; lz < CHUNK_D; lz = lz + 1 {
      let z_off = lz << 4
      for lx = 0; lx < CHUNK_W; lx = lx + 1 {
        let col_off = z_off | lx
        let mut sky = 15
        for y = WORLD_H - 1; y >= 0; y = y - 1 {
          let lidx = (y << 8) | col_off
          let id = blocks[lidx].to_int()
          let cur_bl = lights[lidx].to_int() & 0x0F
          if block_is_opaque(id) {
            sky = 0
            lights[lidx] = cur_bl.to_byte()
          } else if sky > 0 {
            let att = block_sky_attenuation(id)
            if att > 0 {
              sky = if sky > att { sky - att } else { 0 }
            }
            lights[lidx] = (cur_bl | (sky << 4)).to_byte()
          } else {
            lights[lidx] = cur_bl.to_byte()
          }
        }
      }
    }
  }
  // Pass 2: seed BFS queue ONLY with sky-lit cells bordering a darker light-transmitting neighbor.
  // Open-air sky columns (where all neighbors already have sky >= next_lv) are skipped completely.
  let queue : Array[Int] = Array(capacity=4096)
  for ch in self.chunks {
    let lights = ch.light
    let base_x = ch.cx << 4
    let base_z = ch.cz << 4
    for y = 0; y < WORLD_H; y = y + 1 {
      let y_off = y << 8
      for lz = 0; lz < CHUNK_D; lz = lz + 1 {
        let yz_off = y_off | (lz << 4)
        let wz = base_z + lz
        for lx = 0; lx < CHUNK_W; lx = lx + 1 {
          let sky = (lights[yz_off | lx].to_int() >> 4) & 0x0F
          if sky <= 1 {
            continue
          }
          let wx = base_x + lx
          let next_lv = sky - 1
          let needs_prop = (wx + 1 < WORLD_W &&
              next_lv > self.get_sky_light(wx + 1, y, wz) &&
              block_transmits_light(self.get_block(wx + 1, y, wz))) ||
            (wx > 0 &&
              next_lv > self.get_sky_light(wx - 1, y, wz) &&
              block_transmits_light(self.get_block(wx - 1, y, wz))) ||
            (wz + 1 < WORLD_D &&
              next_lv > self.get_sky_light(wx, y, wz + 1) &&
              block_transmits_light(self.get_block(wx, y, wz + 1))) ||
            (wz > 0 &&
              next_lv > self.get_sky_light(wx, y, wz - 1) &&
              block_transmits_light(self.get_block(wx, y, wz - 1))) ||
            (y + 1 < WORLD_H &&
              next_lv > self.get_sky_light(wx, y + 1, wz) &&
              block_transmits_light(self.get_block(wx, y + 1, wz))) ||
            (y > 0 &&
              next_lv > self.get_sky_light(wx, y - 1, wz) &&
              block_transmits_light(self.get_block(wx, y - 1, wz)))
          if needs_prop {
            queue.push(pack_coord(wx, y, wz))
          }
        }
      }
    }
  }
  self.propagate_sky_light_bfs(queue, 0, WORLD_W - 1, 0, WORLD_H - 1, 0, WORLD_D - 1)
}

///|
/// Recomputes both block light and sky light across the entire world.
pub fn World::recompute_all_light(self : World) -> Unit {
  self.recompute_all_block_light()
  self.recompute_all_sky_light()
}

///|
fn World::propagate_block_light_bfs(
  self : World,
  queue : Array[Int],
  x0 : Int,
  x1 : Int,
  y0 : Int,
  y1 : Int,
  z0 : Int,
  z1 : Int,
) -> Unit {
  let mut head = 0
  while head < queue.length() {
    let p = queue[head]
    head = head + 1
    let x = p & 127
    let z = (p >> 7) & 127
    let y = p >> 14
    let lv = self.get_block_light(x, y, z)
    if lv <= 1 {
      continue
    }
    let next_lv = lv - 1
    if x + 1 <= x1 {
      if next_lv > self.get_block_light(x + 1, y, z) &&
        block_transmits_light(self.get_block(x + 1, y, z)) {
        self.set_block_light_raw(x + 1, y, z, next_lv)
        queue.push(pack_coord(x + 1, y, z))
      }
    }
    if x - 1 >= x0 {
      if next_lv > self.get_block_light(x - 1, y, z) &&
        block_transmits_light(self.get_block(x - 1, y, z)) {
        self.set_block_light_raw(x - 1, y, z, next_lv)
        queue.push(pack_coord(x - 1, y, z))
      }
    }
    if y + 1 <= y1 {
      if next_lv > self.get_block_light(x, y + 1, z) &&
        block_transmits_light(self.get_block(x, y + 1, z)) {
        self.set_block_light_raw(x, y + 1, z, next_lv)
        queue.push(pack_coord(x, y + 1, z))
      }
    }
    if y - 1 >= y0 {
      if next_lv > self.get_block_light(x, y - 1, z) &&
        block_transmits_light(self.get_block(x, y - 1, z)) {
        self.set_block_light_raw(x, y - 1, z, next_lv)
        queue.push(pack_coord(x, y - 1, z))
      }
    }
    if z + 1 <= z1 {
      if next_lv > self.get_block_light(x, y, z + 1) &&
        block_transmits_light(self.get_block(x, y, z + 1)) {
        self.set_block_light_raw(x, y, z + 1, next_lv)
        queue.push(pack_coord(x, y, z + 1))
      }
    }
    if z - 1 >= z0 {
      if next_lv > self.get_block_light(x, y, z - 1) &&
        block_transmits_light(self.get_block(x, y, z - 1)) {
        self.set_block_light_raw(x, y, z - 1, next_lv)
        queue.push(pack_coord(x, y, z - 1))
      }
    }
  }
}

///|
fn World::propagate_sky_light_bfs(
  self : World,
  queue : Array[Int],
  x0 : Int,
  x1 : Int,
  y0 : Int,
  y1 : Int,
  z0 : Int,
  z1 : Int,
) -> Unit {
  let mut head = 0
  while head < queue.length() {
    let p = queue[head]
    head = head + 1
    let x = p & 127
    let z = (p >> 7) & 127
    let y = p >> 14
    let lv = self.get_sky_light(x, y, z)
    if lv <= 1 {
      continue
    }
    let next_lv = lv - 1
    if x + 1 <= x1 {
      if next_lv > self.get_sky_light(x + 1, y, z) &&
        block_transmits_light(self.get_block(x + 1, y, z)) {
        self.set_sky_light_raw(x + 1, y, z, next_lv)
        queue.push(pack_coord(x + 1, y, z))
      }
    }
    if x - 1 >= x0 {
      if next_lv > self.get_sky_light(x - 1, y, z) &&
        block_transmits_light(self.get_block(x - 1, y, z)) {
        self.set_sky_light_raw(x - 1, y, z, next_lv)
        queue.push(pack_coord(x - 1, y, z))
      }
    }
    if y + 1 <= y1 {
      if next_lv > self.get_sky_light(x, y + 1, z) &&
        block_transmits_light(self.get_block(x, y + 1, z)) {
        self.set_sky_light_raw(x, y + 1, z, next_lv)
        queue.push(pack_coord(x, y + 1, z))
      }
    }
    if y - 1 >= y0 {
      let below_id = self.get_block(x, y - 1, z)
      if block_transmits_light(below_id) {
        let down_lv = if lv == 15 && block_sky_attenuation(below_id) == 0 {
          15
        } else {
          next_lv
        }
        if down_lv > self.get_sky_light(x, y - 1, z) {
          self.set_sky_light_raw(x, y - 1, z, down_lv)
          queue.push(pack_coord(x, y - 1, z))
        }
      }
    }
    if z + 1 <= z1 {
      if next_lv > self.get_sky_light(x, y, z + 1) &&
        block_transmits_light(self.get_block(x, y, z + 1)) {
        self.set_sky_light_raw(x, y, z + 1, next_lv)
        queue.push(pack_coord(x, y, z + 1))
      }
    }
    if z - 1 >= z0 {
      if next_lv > self.get_sky_light(x, y, z - 1) &&
        block_transmits_light(self.get_block(x, y, z - 1)) {
        self.set_sky_light_raw(x, y, z - 1, next_lv)
        queue.push(pack_coord(x, y, z - 1))
      }
    }
  }
}

///|
/// Localized dual-channel relight strictly bounded to the edited chunk `(cx, cz)`
/// and its immediate neighbor chunks (`[cx-1..cx+1, cz-1..cz+1]`) per `SC2-013`.
fn World::recompute_light_local(
  self : World,
  bx0 : Int,
  by0 : Int,
  bz0 : Int,
  old_id : Int,
  new_id : Int,
  old_meta : Int,
  new_meta : Int,
) -> Unit {
  let ccx = bx0 / CHUNK_W
  let ccz = bz0 / CHUNK_D
  let min_cx = if ccx > 0 { ccx - 1 } else { 0 }
  let max_cx = if ccx + 1 < WORLD_CHUNKS_X { ccx + 1 } else { WORLD_CHUNKS_X - 1 }
  let min_cz = if ccz > 0 { ccz - 1 } else { 0 }
  let max_cz = if ccz + 1 < WORLD_CHUNKS_Z { ccz + 1 } else { WORLD_CHUNKS_Z - 1 }
  let chunk_x0 = min_cx * CHUNK_W
  let chunk_x1 = (max_cx + 1) * CHUNK_W - 1
  let chunk_z0 = min_cz * CHUNK_D
  let chunk_z1 = (max_cz + 1) * CHUNK_D - 1

  // 1. Block-light localized pass (skip O(1) when neither block emits and no neighbor light exists).
  let old_em = block_emission_with_meta(old_id, old_meta)
  let new_em = block_emission_with_meta(new_id, new_meta)
  let need_block = old_em > 0 ||
    new_em > 0 ||
    self.get_block_light(bx0, by0, bz0) > 0 ||
    self.get_block_light(bx0 + 1, by0, bz0) > 0 ||
    self.get_block_light(bx0 - 1, by0, bz0) > 0 ||
    self.get_block_light(bx0, by0 + 1, bz0) > 0 ||
    self.get_block_light(bx0, by0 - 1, bz0) > 0 ||
    self.get_block_light(bx0, by0, bz0 + 1) > 0 ||
    self.get_block_light(bx0, by0, bz0 - 1) > 0

  if need_block {
    let rx0 = if bx0 - 16 < chunk_x0 { chunk_x0 } else { bx0 - 16 }
    let rx1 = if bx0 + 16 > chunk_x1 { chunk_x1 } else { bx0 + 16 }
    let ry0 = if by0 - 16 < 0 { 0 } else { by0 - 16 }
    let ry1 = if by0 + 16 >= WORLD_H { WORLD_H - 1 } else { by0 + 16 }
    let rz0 = if bz0 - 16 < chunk_z0 { chunk_z0 } else { bz0 - 16 }
    let rz1 = if bz0 + 16 > chunk_z1 { chunk_z1 } else { bz0 + 16 }
    let sx = rx1 - rx0 + 1
    let sy = ry1 - ry0 + 1
    let sz = rz1 - rz0 + 1
    let old_bl = FixedArray::make(sx * sy * sz, 0)
    let bq : Array[Int] = []
    for y in ry0..<=ry1 {
      let ly = y - ry0
      for z in rz0..<=rz1 {
        let lz = z - rz0
        for x in rx0..<=rx1 {
          let lx = x - rx0
          old_bl[(ly * sz + lz) * sx + lx] = self.get_block_light(x, y, z)
          let em = block_emission_with_meta(
            self.get_block(x, y, z),
            self.get_meta(x, y, z),
          )
          self.set_block_light_raw(x, y, z, em)
          if em > 0 {
            bq.push(pack_coord(x, y, z))
          }
        }
      }
    }
    let seed_b = fn(ox : Int, oy : Int, oz : Int, ix : Int, iy : Int, iz : Int) {
      let out_l = self.get_block_light(ox, oy, oz)
      if out_l > 1 {
        let cand = out_l - 1
        if cand > self.get_block_light(ix, iy, iz) &&
          block_transmits_light(self.get_block(ix, iy, iz)) {
          self.set_block_light_raw(ix, iy, iz, cand)
          bq.push(pack_coord(ix, iy, iz))
        }
      }
    }
    if rx0 > 0 {
      for y in ry0..<=ry1 {
        for z in rz0..<=rz1 {
          seed_b(rx0 - 1, y, z, rx0, y, z)
        }
      }
    }
    if rx1 + 1 < WORLD_W {
      for y in ry0..<=ry1 {
        for z in rz0..<=rz1 {
          seed_b(rx1 + 1, y, z, rx1, y, z)
        }
      }
    }
    if ry0 > 0 {
      for z in rz0..<=rz1 {
        for x in rx0..<=rx1 {
          seed_b(x, ry0 - 1, z, x, ry0, z)
        }
      }
    }
    if ry1 + 1 < WORLD_H {
      for z in rz0..<=rz1 {
        for x in rx0..<=rx1 {
          seed_b(x, ry1 + 1, z, x, ry1, z)
        }
      }
    }
    if rz0 > 0 {
      for y in ry0..<=ry1 {
        for x in rx0..<=rx1 {
          seed_b(x, y, rz0 - 1, x, y, rz0)
        }
      }
    }
    if rz1 + 1 < WORLD_D {
      for y in ry0..<=ry1 {
        for x in rx0..<=rx1 {
          seed_b(x, y, rz1 + 1, x, y, rz1)
        }
      }
    }
    self.propagate_block_light_bfs(bq, rx0, rx1, ry0, ry1, rz0, rz1)
    for y in ry0..<=ry1 {
      let ly = y - ry0
      for z in rz0..<=rz1 {
        let lz = z - rz0
        for x in rx0..<=rx1 {
          let lx = x - rx0
          if self.get_block_light(x, y, z) != old_bl[(ly * sz + lz) * sx + lx] {
            self.mark_voxel_dirty(x, z)
          }
        }
      }
    }
  }

  // 2. Sky-light localized pass whenever opacity or sky attenuation changed.
  let opacity_changed = block_is_opaque(old_id) != block_is_opaque(new_id) ||
    block_sky_attenuation(old_id) != block_sky_attenuation(new_id)
  if opacity_changed {
    let sx0 = if bx0 - 15 < chunk_x0 { chunk_x0 } else { bx0 - 15 }
    let sx1 = if bx0 + 15 > chunk_x1 { chunk_x1 } else { bx0 + 15 }
    let sz0 = if bz0 - 15 < chunk_z0 { chunk_z0 } else { bz0 - 15 }
    let sz1 = if bz0 + 15 > chunk_z1 { chunk_z1 } else { bz0 + 15 }
    let dx = sx1 - sx0 + 1
    let dz = sz1 - sz0 + 1
    let old_sl = FixedArray::make(WORLD_H * dz * dx, 0)
    let sq : Array[Int] = []
    for z in sz0..<=sz1 {
      let lz = z - sz0
      for x in sx0..<=sx1 {
        let lx = x - sx0
        let mut sky = 15
        let mut y = WORLD_H - 1
        for ;; {
          if y < 0 {
            break
          }
          old_sl[(y * dz + lz) * dx + lx] = self.get_sky_light(x, y, z)
          let id = self.get_block(x, y, z)
          if block_is_opaque(id) {
            sky = 0
            self.set_sky_light_raw(x, y, z, 0)
          } else {
            let att = block_sky_attenuation(id)
            if sky > 0 && att > 0 {
              sky = if sky > att { sky - att } else { 0 }
            }
            self.set_sky_light_raw(x, y, z, sky)
            if sky > 0 {
              sq.push(pack_coord(x, y, z))
            }
          }
          y = y - 1
        }
      }
    }
    let seed_s = fn(ox : Int, oy : Int, oz : Int, ix : Int, iy : Int, iz : Int) {
      let out_l = self.get_sky_light(ox, oy, oz)
      if out_l > 1 {
        let cand = out_l - 1
        if cand > self.get_sky_light(ix, iy, iz) &&
          block_transmits_light(self.get_block(ix, iy, iz)) {
          self.set_sky_light_raw(ix, iy, iz, cand)
          sq.push(pack_coord(ix, iy, iz))
        }
      }
    }
    if sx0 > 0 {
      for y in 0..<WORLD_H {
        for z in sz0..<=sz1 {
          seed_s(sx0 - 1, y, z, sx0, y, z)
        }
      }
    }
    if sx1 + 1 < WORLD_W {
      for y in 0..<WORLD_H {
        for z in sz0..<=sz1 {
          seed_s(sx1 + 1, y, z, sx1, y, z)
        }
      }
    }
    if sz0 > 0 {
      for y in 0..<WORLD_H {
        for x in sx0..<=sx1 {
          seed_s(x, y, sz0 - 1, x, y, sz0)
        }
      }
    }
    if sz1 + 1 < WORLD_D {
      for y in 0..<WORLD_H {
        for x in sx0..<=sx1 {
          seed_s(x, y, sz1 + 1, x, y, sz1)
        }
      }
    }
    self.propagate_sky_light_bfs(sq, sx0, sx1, 0, WORLD_H - 1, sz0, sz1)
    for y in 0..<WORLD_H {
      for z in sz0..<=sz1 {
        let lz = z - sz0
        for x in sx0..<=sx1 {
          let lx = x - sx0
          if self.get_sky_light(x, y, z) != old_sl[(y * dz + lz) * dx + lx] {
            self.mark_voxel_dirty(x, z)
          }
        }
      }
    }
  }
}
