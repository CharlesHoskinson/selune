///|
/// Single 16x48x16 voxel chunk (`12,288` voxels) with per-voxel `blocks`, `meta`, and packed `light`.
/// - `meta`: low nibble = water flow level (`0=source, 1..7=flowing`) or door state (`bit 0=open, bit 1=upper`)
///           or furnace lit (`bit 0=lit`); high nibble = block facing (`0..3`).
///           Torches use `8..12` for the attached face.
/// - `light`: low nibble = block light (`0..15`), high nibble = sky light (`0..15`).
pub(all) struct Chunk {
  cx : Int
  cz : Int
  blocks : FixedArray[Byte]
  meta : FixedArray[Byte]
  light : FixedArray[Byte]
  mut dirty : Bool
}

///|
/// Event emitted by the block-update queue when an unsupported gravity block detaches.
/// `src/web` routes these events to `src/entities` so `src/world` never imports `src/entities`.
pub(all) struct FallingBlockSpawn {
  x : Int
  y : Int
  z : Int
  block_id : Int
  meta : Int
}

///|
/// Full 7x7 chunk world (`112 x 48 x 112` = `602,112` voxels) with chunk-local
/// `meta` + `light` bytes and bounded scheduled block-update queue.
pub(all) struct World {
  seed : UInt64
  chunks : Array[Chunk]
  mut dirty_list : Array[Int]
  update_queue : Array[Int]
  mut update_head : Int
  update_queued : Map[Int, Bool]
}

///|
pub const CHUNK_VOXEL_COUNT : Int = 12288

///|
pub const WORLD_VOXEL_COUNT : Int = 602112

///|
pub fn world_voxel_index(x : Int, y : Int, z : Int) -> Int {
  (y * WORLD_D + z) * WORLD_W + x
}

///|
pub fn unpack_voxel_index(idx : Int) -> (Int, Int, Int) {
  let x = idx % WORLD_W
  let rem = idx / WORLD_W
  let z = rem % WORLD_D
  let y = rem / WORLD_D
  (x, y, z)
}

///|
fn pack_coord(x : Int, y : Int, z : Int) -> Int {
  (y << 14) | (z << 7) | x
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
fn World::mark_voxel_dirty(self : World, x : Int, z : Int) -> Unit {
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
  // Dirty diagonal chunk neighbor for corner ambient occlusion (`P2-4`)
  if lx == 0 && cx > 0 && lz == 0 && cz > 0 {
    self.mark_chunk_dirty(cx - 1, cz - 1)
  }
  if lx == 0 && cx > 0 && lz == CHUNK_D - 1 && cz + 1 < WORLD_CHUNKS_Z {
    self.mark_chunk_dirty(cx - 1, cz + 1)
  }
  if lx == CHUNK_W - 1 && cx + 1 < WORLD_CHUNKS_X && lz == 0 && cz > 0 {
    self.mark_chunk_dirty(cx + 1, cz - 1)
  }
  if lx == CHUNK_W - 1 &&
    cx + 1 < WORLD_CHUNKS_X &&
    lz == CHUNK_D - 1 &&
    cz + 1 < WORLD_CHUNKS_Z {
    self.mark_chunk_dirty(cx + 1, cz + 1)
  }
}

///|
/// Fast internal voxel setter used during world generation (no dirty-list or light churn).
fn World::set_raw(self : World, x : Int, y : Int, z : Int, id : Int) -> Unit {
  if x < 0 || x >= WORLD_W || y < 0 || y >= WORLD_H || z < 0 || z >= WORLD_D {
    return
  }
  let cx = x / CHUNK_W
  let cz = z / CHUNK_D
  let lx = x % CHUNK_W
  let lz = z % CHUNK_D
  let ch = self.chunks[World::chunk_index(cx, cz)]
  let lidx = chunk_local_index(lx, y, lz)
  ch.blocks[lidx] = id.to_byte()
  ch.meta[lidx] = b'\x00'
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
/// Read per-voxel metadata byte (`0..255`) at world coordinates `(x, y, z)`.
pub fn World::get_meta(self : World, x : Int, y : Int, z : Int) -> Int {
  if x < 0 || x >= WORLD_W || y < 0 || y >= WORLD_H || z < 0 || z >= WORLD_D {
    return 0
  }
  let cx = x / CHUNK_W
  let cz = z / CHUNK_D
  let lx = x % CHUNK_W
  let lz = z % CHUNK_D
  self.chunks[World::chunk_index(cx, cz)].meta[chunk_local_index(lx, y, lz)].to_int()
}

///|
/// Whether the voxel at `(x, y, z)` collides with entity/player AABBs (respects open doors).
pub fn World::is_solid_at(self : World, x : Int, y : Int, z : Int) -> Bool {
  if x < 0 || x >= WORLD_W || y < 0 || y >= WORLD_H || z < 0 || z >= WORLD_D {
    return false
  }
  let id = self.get_block(x, y, z)
  if id == BLOCK_DOOR {
    (self.get_meta(x, y, z) & 1) == 0
  } else {
    block_is_solid(id)
  }
}

///|
/// Write block ID and metadata byte at `(x, y, z)`, perform localized relighting
/// (touched chunk + neighbors only), mark dirty chunks, and schedule block updates.
pub fn World::set_block_with_meta(
  self : World,
  x : Int,
  y : Int,
  z : Int,
  id : Int,
  meta : Int,
) -> Bool {
  if x < 0 ||
    x >= WORLD_W ||
    y < 0 ||
    y >= WORLD_H ||
    z < 0 ||
    z >= WORLD_D ||
    id < 0 ||
    id > MAX_BLOCK_ID {
    return false
  }
  let cx = x / CHUNK_W
  let cz = z / CHUNK_D
  let lx = x % CHUNK_W
  let lz = z % CHUNK_D
  let idx = World::chunk_index(cx, cz)
  let lidx = chunk_local_index(lx, y, lz)
  let old_id = self.chunks[idx].blocks[lidx].to_int()
  let old_meta = self.chunks[idx].meta[lidx].to_int()
  let m = meta & 255
  if block_supports_torch(old_id) && !block_supports_torch(id) {
    for coords in self.attached_torches(x, y, z) {
      let (tx, ty, tz) = coords
      let _ = self.set_block(tx, ty, tz, BLOCK_AIR)
    }
  }
  self.chunks[idx].blocks[lidx] = id.to_byte()
  self.chunks[idx].meta[lidx] = m.to_byte()
  self.mark_voxel_dirty(x, z)
  self.recompute_light_local(x, y, z, old_id, id, old_meta, m)
  // Schedule fluid/gravity updates when relevant blocks are edited or adjacent.
  if id == BLOCK_WATER ||
    block_is_gravity(id) ||
    old_id == BLOCK_WATER ||
    id == BLOCK_AIR {
    self.schedule_block_update(x, y, z)
    self.schedule_neighbors(x, y, z)
  }
  true
}

///|
/// Write block ID at world coordinates `(x, y, z)` with metadata `0`.
pub fn World::set_block(
  self : World,
  x : Int,
  y : Int,
  z : Int,
  id : Int,
) -> Bool {
  self.set_block_with_meta(x, y, z, id, 0)
}

///|
/// Update only the metadata byte at `(x, y, z)` (e.g., furnace lit flag or door open toggle).
pub fn World::set_meta(
  self : World,
  x : Int,
  y : Int,
  z : Int,
  meta : Int,
) -> Bool {
  if x < 0 || x >= WORLD_W || y < 0 || y >= WORLD_H || z < 0 || z >= WORLD_D {
    return false
  }
  let cx = x / CHUNK_W
  let cz = z / CHUNK_D
  let lx = x % CHUNK_W
  let lz = z % CHUNK_D
  let idx = World::chunk_index(cx, cz)
  let lidx = chunk_local_index(lx, y, lz)
  let id = self.chunks[idx].blocks[lidx].to_int()
  let old_meta = self.chunks[idx].meta[lidx].to_int()
  let m = meta & 255
  if old_meta == m {
    return true
  }
  self.chunks[idx].meta[lidx] = m.to_byte()
  self.mark_voxel_dirty(x, z)
  if block_emission_with_meta(id, old_meta) != block_emission_with_meta(id, m) {
    self.recompute_light_local(x, y, z, id, id, old_meta, m)
  }
  true
}

///|
/// Directly apply a block + meta during save loading without scheduling cascading updates.
pub fn World::apply_saved_voxel(
  self : World,
  idx : Int,
  id : Int,
  meta : Int,
) -> Bool {
  if idx < 0 || idx >= WORLD_VOXEL_COUNT || id < 0 || id > MAX_BLOCK_ID {
    return false
  }
  let (x, y, z) = unpack_voxel_index(idx)
  let cx = x / CHUNK_W
  let cz = z / CHUNK_D
  let lx = x % CHUNK_W
  let lz = z % CHUNK_D
  let cidx = World::chunk_index(cx, cz)
  let lidx = chunk_local_index(lx, y, lz)
  self.chunks[cidx].blocks[lidx] = id.to_byte()
  self.chunks[cidx].meta[lidx] = (meta & 255).to_byte()
  self.mark_voxel_dirty(x, z)
  true
}

///|
/// Places a 2-block-tall Moonwood Door at `(x, y, z)` and `(x, y + 1, z)`.
/// Meta layout: low bit 0 = open (`0=closed, 1=open`), bit 1 = upper half (`0=lower, 2=upper`),
/// high nibble = facing (`0..3`).
pub fn World::place_door(
  self : World,
  x : Int,
  y : Int,
  z : Int,
  facing : Int,
) -> Bool {
  if x < 0 ||
    x >= WORLD_W ||
    y < 1 ||
    y + 1 >= WORLD_H ||
    z < 0 ||
    z >= WORLD_D {
    return false
  }
  let low_cur = self.get_block(x, y, z)
  let high_cur = self.get_block(x, y + 1, z)
  if (low_cur != BLOCK_AIR && low_cur != BLOCK_WATER) ||
    (high_cur != BLOCK_AIR && high_cur != BLOCK_WATER) {
    return false
  }
  let f = (facing & 3) << 4
  let ok1 = self.set_block_with_meta(x, y, z, BLOCK_DOOR, f)
  let ok2 = self.set_block_with_meta(x, y + 1, z, BLOCK_DOOR, f | 2)
  ok1 && ok2
}

///|
/// Toggles a 2-tall Moonwood Door at `(x, y, z)` between closed and open (both halves synchronized).
pub fn World::toggle_door(self : World, x : Int, y : Int, z : Int) -> Bool {
  if self.get_block(x, y, z) != BLOCK_DOOR {
    return false
  }
  let meta = self.get_meta(x, y, z)
  let is_upper = (meta & 2) != 0
  let lower_y = if is_upper { y - 1 } else { y }
  let upper_y = lower_y + 1
  let new_open = (meta & 1) ^ 1
  let facing = meta & 0xF0
  if lower_y >= 0 && self.get_block(x, lower_y, z) == BLOCK_DOOR {
    let _ = self.set_meta(x, lower_y, z, facing | new_open)
  }
  if upper_y < WORLD_H && self.get_block(x, upper_y, z) == BLOCK_DOOR {
    let _ = self.set_meta(x, upper_y, z, facing | 2 | new_open)
  }
  true
}

///|
/// Breaks a 2-tall door cleanly by removing both its lower and upper halves.
pub fn World::break_door_pair(self : World, x : Int, y : Int, z : Int) -> Unit {
  if self.get_block(x, y, z) != BLOCK_DOOR {
    return
  }
  let meta = self.get_meta(x, y, z)
  let is_upper = (meta & 2) != 0
  let other_y = if is_upper { y - 1 } else { y + 1 }
  let _ = self.set_block(x, y, z, BLOCK_AIR)
  if other_y >= 0 && other_y < WORLD_H && self.get_block(x, other_y, z) == BLOCK_DOOR {
    let _ = self.set_block(x, other_y, z, BLOCK_AIR)
  }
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
/// Mark every chunk dirty (used after loading a saved world).
pub fn World::mark_all_dirty(self : World) -> Unit {
  for cz in 0..<WORLD_CHUNKS_Z {
    for cx in 0..<WORLD_CHUNKS_X {
      self.mark_chunk_dirty(cx, cz)
    }
  }
}

///|
/// Deterministic FNV-1a 64-bit digest over world seed, all 602,112 block IDs, and all 602,112 meta bytes (`SC2-010`, `SC2-014`).
pub fn World::world_hash(self : World) -> UInt64 {
  let mut h : UInt64 = 14695981039346656037UL ^ self.seed
  let prime : UInt64 = 1099511628211UL
  for ch in self.chunks {
    for i in 0..<CHUNK_VOXEL_COUNT {
      h = (h ^ ch.blocks[i].to_int().to_uint64()) * prime
      h = (h ^ ch.meta[i].to_int().to_uint64()) * prime
    }
  }
  h
}
