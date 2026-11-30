///|
/// Single 16x48x16 voxel chunk (`12,288` voxels) with per-voxel `blocks`, `meta`, and packed `light`.
/// - `meta`: low nibble = water flow level (`0=source, 1..7=flowing`) or door state (`bit 0=open, bit 1=upper`)
///           or furnace lit (`bit 0=lit`); high nibble = block facing (`0..3`).
///           Torches use `8..12` for the attached face.
/// - `light`: low nibble = block light (`0..15`), high nibble = sky light (`0..15`).
pub(all) struct Chunk {
  cx : Int32
  cz : Int32
  blocks : FixedArray[Byte]
  meta : FixedArray[Byte]
  light : FixedArray[Byte]
  mut dirty : Bool
}

///|
/// Event emitted by the block-update queue when an unsupported gravity block detaches.
/// `src/web` routes these events to `src/entities` so `src/world` never imports `src/entities`.
pub(all) struct FallingBlockSpawn {
  x : Int32
  y : Int32
  z : Int32
  block_id : Int32
  meta : Int32
}

///|
/// Full 7x7 chunk world (`112 x 48 x 112` = `602,112` voxels) with chunk-local
/// `meta` + `light` bytes, per-chunk monotonic voxel-edit generations, and bounded
/// scheduled block-update queue.
pub(all) struct World {
  seed : UInt64
  chunks : Array[Chunk]
  mut dirty_list : Array[Int32]
  update_queue : Array[Int32]
  mut update_head : Int32
  update_queued : Map[Int32, Bool]
  chunk_edit_gen : FixedArray[Int32]
  mut voxel_edit_epoch : Int32
}

///|
pub const CHUNK_VOXEL_COUNT : Int32 = 12288

///|
pub const WORLD_VOXEL_COUNT : Int32 = 602112

///|
pub fn world_voxel_index(x : Int32, y : Int32, z : Int32) -> Int32 {
  (y * WORLD_D + z) * WORLD_W + x
}

///|
pub fn unpack_voxel_index(idx : Int32) -> (Int32, Int32, Int32) {
  let x = idx % WORLD_W
  let rem = idx / WORLD_W
  let z = rem % WORLD_D
  let y = rem / WORLD_D
  (x, y, z)
}

///|
fn pack_coord(x : Int32, y : Int32, z : Int32) -> Int32 {
  (y << 14) | (z << 7) | x
}

///|
pub fn World::chunk_index(cx : Int32, cz : Int32) -> Int32 {
  cz * WORLD_CHUNKS_X + cx
}

///|
pub fn chunk_local_index(lx : Int32, y : Int32, lz : Int32) -> Int32 {
  (y << 8) | (lz << 4) | lx
}

///|
///|
/// Monotonically advances the world voxel-edit epoch and stamps `chunk_edit_gen[cidx]`
/// so incremental dirty-chunk autosaves only hash chunks whose voxels actually changed.
pub fn World::record_chunk_voxel_edit(self : World, cidx : Int32) -> Unit {
  if cidx >= 0 && cidx < self.chunk_edit_gen.length() {
    self.voxel_edit_epoch = self.voxel_edit_epoch + 1
    self.chunk_edit_gen[cidx] = self.voxel_edit_epoch
  }
}

///|
fn World::mark_chunk_dirty(self : World, cx : Int32, cz : Int32) -> Unit {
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
fn World::mark_voxel_dirty(self : World, x : Int32, z : Int32) -> Unit {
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
fn World::set_raw(
  self : World,
  x : Int32,
  y : Int32,
  z : Int32,
  id : Int32,
) -> Unit {
  if x < 0 || x >= WORLD_W || y < 0 || y >= WORLD_H || z < 0 || z >= WORLD_D {
    return
  }
  let ch = self.chunks[(z >> 4) * WORLD_CHUNKS_X + (x >> 4)]
  let lidx = (y << 8) | ((z & 15) << 4) | (x & 15)
  ch.blocks[lidx] = id.to_byte()
  ch.meta[lidx] = b'\x00'
}

///|
/// Read block ID at world coordinates `(x, y, z)`. Returns `BLOCK_AIR` out of bounds.
pub fn World::get_block(self : World, x : Int32, y : Int32, z : Int32) -> Int32 {
  if x < 0 || x >= WORLD_W || y < 0 || y >= WORLD_H || z < 0 || z >= WORLD_D {
    return BLOCK_AIR
  }
  self.chunks[(z >> 4) * WORLD_CHUNKS_X + (x >> 4)].blocks[(y << 8) |
  ((z & 15) << 4) |
  (x & 15)].to_int()
}

///|
/// Read per-voxel metadata byte (`0..255`) at world coordinates `(x, y, z)`.
pub fn World::get_meta(self : World, x : Int32, y : Int32, z : Int32) -> Int32 {
  if x < 0 || x >= WORLD_W || y < 0 || y >= WORLD_H || z < 0 || z >= WORLD_D {
    return 0
  }
  self.chunks[(z >> 4) * WORLD_CHUNKS_X + (x >> 4)].meta[(y << 8) |
  ((z & 15) << 4) |
  (x & 15)].to_int()
}

///|
/// Whether the voxel at `(x, y, z)` collides with entity/player AABBs (respects open doors).
pub fn World::is_solid_at(
  self : World,
  x : Int32,
  y : Int32,
  z : Int32,
) -> Bool {
  if x < 0 || x >= WORLD_W || y < 0 || y >= WORLD_H || z < 0 || z >= WORLD_D {
    return false
  }
  let ch = self.chunks[(z >> 4) * WORLD_CHUNKS_X + (x >> 4)]
  let lidx = (y << 8) | ((z & 15) << 4) | (x & 15)
  let id = ch.blocks[lidx].to_int()
  if id == BLOCK_DOOR {
    (ch.meta[lidx].to_int() & 1) == 0
  } else {
    block_is_solid(id)
  }
}

///|
/// Write block ID and metadata byte at `(x, y, z)`, perform localized relighting
/// (touched chunk + neighbors only), mark dirty chunks, and schedule block updates.
pub fn World::set_block_with_meta(
  self : World,
  x : Int32,
  y : Int32,
  z : Int32,
  id : Int32,
  meta : Int32,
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
  self.record_chunk_voxel_edit(idx)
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
  x : Int32,
  y : Int32,
  z : Int32,
  id : Int32,
) -> Bool {
  self.set_block_with_meta(x, y, z, id, 0)
}

///|
/// Update only the metadata byte at `(x, y, z)` (e.g., furnace lit flag or door open toggle).
pub fn World::set_meta(
  self : World,
  x : Int32,
  y : Int32,
  z : Int32,
  meta : Int32,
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
  self.record_chunk_voxel_edit(idx)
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
  idx : Int32,
  id : Int32,
  meta : Int32,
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
  self.record_chunk_voxel_edit(cidx)
  self.mark_voxel_dirty(x, z)
  true
}

///|
/// Places a 2-block-tall Moonwood Door at `(x, y, z)` and `(x, y + 1, z)` (`SCG-017`).
/// Validates solid floor support below `(x, y, z)` and unobstructed lower/upper cells
/// via `@formal_kernels.door_placement_valid` before writing either cell.
/// Meta layout: low bit 0 = open (`0=closed, 1=open`), bit 1 = upper half (`0=lower, 2=upper`),
/// high nibble = facing (`0..3`).
pub fn World::place_door(
  self : World,
  x : Int32,
  y : Int32,
  z : Int32,
  facing : Int32,
) -> Bool {
  if x < 0 || x >= WORLD_W || y < 1 || y + 1 >= WORLD_H || z < 0 || z >= WORLD_D {
    return false
  }
  let floor_id = self.get_block(x, y - 1, z)
  let floor_meta = self.get_meta(x, y - 1, z)
  let floor_solid = if block_supports_door(floor_id, floor_meta) {
    1
  } else {
    0
  }
  let low_cur = self.get_block(x, y, z)
  let high_cur = self.get_block(x, y + 1, z)
  let lower_open = if low_cur == BLOCK_AIR || low_cur == BLOCK_WATER {
    1
  } else {
    0
  }
  let upper_open = if high_cur == BLOCK_AIR || high_cur == BLOCK_WATER {
    1
  } else {
    0
  }
  if @formal_kernels.door_placement_valid(
      floor_solid,
      lower_open,
      upper_open,
      y,
      WORLD_H,
    ) ==
    0 {
    return false
  }
  let f = (facing & 3) << 4
  let ok1 = self.set_block_with_meta(x, y, z, BLOCK_DOOR, f)
  let ok2 = self.set_block_with_meta(x, y + 1, z, BLOCK_DOOR, f | 2)
  ok1 && ok2
}

///|
/// True if a lower door half rests directly on top of `(x, y, z)` (`SCG-017`).
pub fn World::supported_door_above(
  self : World,
  x : Int32,
  y : Int32,
  z : Int32,
) -> Bool {
  if x < 0 || x >= WORLD_W || y < 0 || y + 1 >= WORLD_H || z < 0 || z >= WORLD_D {
    return false
  }
  self.get_block(x, y + 1, z) == BLOCK_DOOR &&
  (self.get_meta(x, y + 1, z) & 2) == 0
}

///|
/// Finds the nearest block matching `target_id` within `radius` horizontally around `(cx, cy, cz)`.
/// Used by `SCG-007` to guide blocked objectives to reachable iron ore veins.
pub fn World::find_nearest_block(
  self : World,
  cx : Int32,
  cy : Int32,
  cz : Int32,
  target_id : Int32,
  radius : Int32,
) -> (Int32, Int32, Int32)? {
  let min_x = (cx - radius).max(1)
  let max_x = (cx + radius).min(WORLD_W - 2)
  let min_z = (cz - radius).max(1)
  let max_z = (cz + radius).min(WORLD_D - 2)
  let mut best : (Int32, Int32, Int32)? = None
  let mut best_d2 = 1_000_000_000
  for z in min_z..<=max_z {
    for x in min_x..<=max_x {
      for y in 1..<(WORLD_H - 1) {
        if self.get_block(x, y, z) == target_id {
          let dx = x - cx
          let dy = y - cy
          let dz = z - cz
          let d2 = dx * dx + dy * dy + dz * dz
          if d2 < best_d2 {
            best_d2 = d2
            best = Some((x, y, z))
          }
        }
      }
    }
  }
  best
}

///|
/// Toggles a 2-tall Moonwood Door at `(x, y, z)` between closed and open (both halves synchronized).
pub fn World::toggle_door(
  self : World,
  x : Int32,
  y : Int32,
  z : Int32,
) -> Bool {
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
pub fn World::break_door_pair(
  self : World,
  x : Int32,
  y : Int32,
  z : Int32,
) -> Unit {
  if self.get_block(x, y, z) != BLOCK_DOOR {
    return
  }
  let meta = self.get_meta(x, y, z)
  let is_upper = (meta & 2) != 0
  let other_y = if is_upper { y - 1 } else { y + 1 }
  let _ = self.set_block(x, y, z, BLOCK_AIR)
  if other_y >= 0 &&
    other_y < WORLD_H &&
    self.get_block(x, other_y, z) == BLOCK_DOOR {
    let _ = self.set_block(x, other_y, z, BLOCK_AIR)
  }
}

///|
/// Returns the highest solid block `y + 1` at `(x, z)` so entities spawn safely above ground.
pub fn World::spawn_height(self : World, x : Int32, z : Int32) -> Int32 {
  let clamped_x = if x < 0 { 0 } else if x >= WORLD_W { WORLD_W - 1 } else { x }
  let clamped_z = if z < 0 { 0 } else if z >= WORLD_D { WORLD_D - 1 } else { z }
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
pub fn World::pop_dirty_chunk(self : World) -> Int32 {
  match self.dirty_list.pop() {
    Some(idx) => {
      self.chunks[idx].dirty = false
      idx
    }
    None => -1
  }
}

///|
pub fn World::dirty_count(self : World) -> Int32 {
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
/// Deep-clones a freshly generated baseline `World` (copying all 49 chunks'
/// `blocks`, `meta`, and `light` arrays and `dirty_list`) without re-running
/// procedural terrain generation or full-world lighting BFS.
pub fn World::clone_clean(self : World) -> World {
  let chunks : Array[Chunk] = Array(capacity=self.chunks.length())
  for ch in self.chunks {
    chunks.push({
      cx: ch.cx,
      cz: ch.cz,
      blocks: ch.blocks.copy(),
      meta: ch.meta.copy(),
      light: ch.light.copy(),
      dirty: true,
    })
  }
  {
    seed: self.seed,
    chunks,
    dirty_list: self.dirty_list.copy(),
    update_queue: [],
    update_head: 0,
    update_queued: {},
    chunk_edit_gen: self.chunk_edit_gen.copy(),
    voxel_edit_epoch: self.voxel_edit_epoch,
  }
}

///|
/// Incremental FNV-1a 64-bit step over a bounded voxel slice `[start_i, end_i)` of a
/// single chunk (`R6-1`). Folding `[0, CHUNK_VOXEL_COUNT)` from `14695981039346656037UL`
/// produces the exact bit-for-bit `World::chunk_hash`.
pub fn World::chunk_hash_step(
  h_init : UInt64,
  ch : Chunk,
  start_i : Int,
  end_i : Int,
) -> UInt64 {
  let mut h : UInt64 = h_init
  let prime : UInt64 = 1099511628211UL
  let blocks = ch.blocks
  let meta = ch.meta
  let hi = if end_i > CHUNK_VOXEL_COUNT { CHUNK_VOXEL_COUNT } else { end_i }
  for i in start_i..<hi {
    h = (h ^ blocks[i].to_int().to_uint64()) * prime
    h = (h ^ meta[i].to_int().to_uint64()) * prime
  }
  h
}

///|
/// Deterministic FNV-1a 64-bit digest over a single chunk's 12,288 block IDs and
/// 12,288 metadata bytes (`SC2-NAV-013`).
pub fn World::chunk_hash(ch : Chunk) -> UInt64 {
  World::chunk_hash_step(14695981039346656037UL, ch, 0, CHUNK_VOXEL_COUNT)
}

///|
/// Folds the 49 independent per-chunk hashes with `seed` into the exact `World::world_hash`
/// in O(49) operations, enabling O(dirty_chunks) incremental saves (`SC2-NAV-013`).
pub fn World::fold_chunk_hashes(
  seed : UInt64,
  chunk_hashes : FixedArray[UInt64],
) -> UInt64 {
  let mut h : UInt64 = 14695981039346656037UL ^ seed
  let prime : UInt64 = 1099511628211UL
  for i in 0..<chunk_hashes.length() {
    h = (h ^ chunk_hashes[i]) * prime
  }
  h
}

///|
/// Deterministic FNV-1a 64-bit digest over world seed, all 602,112 block IDs, and
/// all 602,112 meta bytes folded from independent per-chunk hashes (`SC2-010`, `SC2-014`, `SC2-NAV-013`).
pub fn World::world_hash(self : World) -> UInt64 {
  let mut h : UInt64 = 14695981039346656037UL ^ self.seed
  let prime : UInt64 = 1099511628211UL
  for ch in self.chunks {
    h = (h ^ World::chunk_hash(ch)) * prime
  }
  h
}

///|
/// Legacy v0.2.0 single-pass FNV-1a 64-bit digest over world seed, all 602,112 block IDs,
/// and all 602,112 meta bytes (exact `2aa69a7` format) retained for validating existing
/// IndexedDB world slots and backup files before transparent migration (`SOL-R2-01`).
pub fn World::legacy_world_hash(self : World) -> UInt64 {
  let mut h : UInt64 = 14695981039346656037UL ^ self.seed
  let prime : UInt64 = 1099511628211UL
  for ch in self.chunks {
    let blocks = ch.blocks
    let meta = ch.meta
    for i in 0..<CHUNK_VOXEL_COUNT {
      h = (h ^ blocks[i].to_int().to_uint64()) * prime
      h = (h ^ meta[i].to_int().to_uint64()) * prime
    }
  }
  h
}

///|
/// Returns `true` iff `stored` matches either the current per-chunk-folded `world_hash`
/// or the legacy v0.2.0 single-pass `legacy_world_hash`.
pub fn World::matches_saved_world_hash(self : World, stored : String) -> Bool {
  if stored.length() == 0 {
    return true
  }
  stored == self.world_hash().to_string() ||
  stored == self.legacy_world_hash().to_string()
}
