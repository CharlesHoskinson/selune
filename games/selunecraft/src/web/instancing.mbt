///|
/// Instanced entity batching (`SC3-B-006`).
/// Groups visible mobs, items, gear/orbs, particles, and shard meshes by
/// `batch_key(mesh, material, pass)` into preallocated fixed slots so each
/// populated key emits exactly one instanced draw call with zero per-frame
/// heap allocation.

///|
pub const INST_MOB_CAPACITY : Int32 = 256

///|
pub const INST_ITEM_CAPACITY : Int32 = 384

///|
pub const INST_GEAR_CAPACITY : Int32 = 256

///|
pub const INST_PARTICLE_CAPACITY : Int32 = 2048

///|
pub const INST_MOB_FLOATS : Int32 = 11

///|
pub const INST_ITEM_FLOATS : Int32 = 6

///|
pub const INST_GEAR_FLOATS : Int32 = 5

///|
pub const INST_PARTICLE_FLOATS : Int32 = 8

///|
pub const INST_MAX_BATCHES : Int32 = 128

///|
const INST_HASH_SIZE : Int32 = 256

///|
const INST_HASH_MASK : Int32 = 255

///|
pub const INST_TOTAL_CAPACITY : Int32 = 256 + 384 + 256 + 2048

///|
pub const INST_PASS_OPAQUE : Int32 = 0

///|
pub const INST_PASS_CUTOUT : Int32 = 1

///|
pub const INST_PASS_WATER : Int32 = 2

///|
pub const INST_PASS_ADDITIVE : Int32 = 3

///|
#derive(Eq, Debug)
pub(all) enum InstanceKind {
  Mob
  Item
  GearOrOrb
  Particle
}

///|
/// Deterministic packed batch key combining `(mesh, material, pass)`.
/// Layout: bits 0..11 mesh (0..4095), bits 12..23 material (0..4095),
/// bits 24..29 pass (0..63). Non-negative for all valid inputs.
pub fn batch_key(mesh : Int32, material : Int32, pass : Int32) -> Int32 {
  let m = mesh & 0xFFF
  let mat = material & 0xFFF
  let p = pass & 0x3F
  (p << 24) | (mat << 12) | m
}

///|
pub fn batch_key_mesh(key : Int32) -> Int32 {
  key & 0xFFF
}

///|
pub fn batch_key_material(key : Int32) -> Int32 {
  (key >> 12) & 0xFFF
}

///|
pub fn batch_key_pass(key : Int32) -> Int32 {
  (key >> 24) & 0x3F
}

///|
/// Preallocated instanced batcher owning fixed-capacity instance buffers and
/// O(1) hash-indexed batch tables reused across frames without allocation.
pub struct InstanceBatcher {
  mob_buf : FixedArray[Float]
  item_buf : FixedArray[Float]
  gear_buf : FixedArray[Float]
  particle_buf : FixedArray[Float]
  mut mob_count : Int32
  mut item_count : Int32
  mut gear_count : Int32
  mut particle_count : Int32
  slot_batch : FixedArray[Int32]
  slot_instance_id : FixedArray[Int32]
  mut submitted_total : Int32
  batch_keys : FixedArray[Int32]
  batch_counts : FixedArray[Int32]
  batch_offsets : FixedArray[Int32]
  batch_write_cursor : FixedArray[Int32]
  batch_hash_slots : FixedArray[Int32]
  hash_keys : FixedArray[Int32]
  hash_batch_idx : FixedArray[Int32]
  ordered_ids : FixedArray[Int32]
  mut batch_count : Int32
  mut finalized : Bool
}

///|
pub fn InstanceBatcher::new() -> InstanceBatcher {
  {
    mob_buf: FixedArray::make(INST_MOB_CAPACITY * INST_MOB_FLOATS, 0.0F),
    item_buf: FixedArray::make(INST_ITEM_CAPACITY * INST_ITEM_FLOATS, 0.0F),
    gear_buf: FixedArray::make(INST_GEAR_CAPACITY * INST_GEAR_FLOATS, 0.0F),
    particle_buf: FixedArray::make(
      INST_PARTICLE_CAPACITY * INST_PARTICLE_FLOATS,
      0.0F,
    ),
    mob_count: 0,
    item_count: 0,
    gear_count: 0,
    particle_count: 0,
    slot_batch: FixedArray::make(INST_TOTAL_CAPACITY, 0),
    slot_instance_id: FixedArray::make(INST_TOTAL_CAPACITY, 0),
    submitted_total: 0,
    batch_keys: FixedArray::make(INST_MAX_BATCHES, 0),
    batch_counts: FixedArray::make(INST_MAX_BATCHES, 0),
    batch_offsets: FixedArray::make(INST_MAX_BATCHES, 0),
    batch_write_cursor: FixedArray::make(INST_MAX_BATCHES, 0),
    batch_hash_slots: FixedArray::make(INST_MAX_BATCHES, 0),
    hash_keys: FixedArray::make(INST_HASH_SIZE, -1),
    hash_batch_idx: FixedArray::make(INST_HASH_SIZE, -1),
    ordered_ids: FixedArray::make(INST_TOTAL_CAPACITY, 0),
    batch_count: 0,
    finalized: false,
  }
}

///|
pub fn InstanceBatcher::begin_frame(self : InstanceBatcher) -> Unit {
  for i in 0..<self.batch_count {
    let h = self.batch_hash_slots[i]
    self.hash_keys[h] = -1
    self.hash_batch_idx[h] = -1
    self.batch_counts[i] = 0
    self.batch_offsets[i] = 0
    self.batch_write_cursor[i] = 0
  }
  self.mob_count = 0
  self.item_count = 0
  self.gear_count = 0
  self.particle_count = 0
  self.submitted_total = 0
  self.batch_count = 0
  self.finalized = false
}

///|
fn hash_batch_key(key : Int32) -> Int32 {
  let mixed = (key ^ (key >> 11) ^ (key >> 22)) * 265443576
  (mixed ^ (mixed >> 16)) & INST_HASH_MASK
}

///|
fn InstanceBatcher::find_or_insert_batch(
  self : InstanceBatcher,
  key : Int32,
) -> Int32 {
  let mut slot = hash_batch_key(key)
  for _ in 0..<INST_HASH_SIZE {
    let existing_idx = self.hash_batch_idx[slot]
    if existing_idx < 0 {
      if self.batch_count >= INST_MAX_BATCHES {
        return -1
      }
      let b = self.batch_count
      self.batch_count = b + 1
      self.batch_keys[b] = key
      self.batch_counts[b] = 0
      self.batch_hash_slots[b] = slot
      self.hash_keys[slot] = key
      self.hash_batch_idx[slot] = b
      return b
    }
    if self.hash_keys[slot] == key {
      return existing_idx
    }
    slot = (slot + 1) & INST_HASH_MASK
  }
  -1
}

///|
pub fn InstanceBatcher::find_batch(self : InstanceBatcher, key : Int32) -> Int32 {
  let mut slot = hash_batch_key(key)
  for _ in 0..<INST_HASH_SIZE {
    let existing_idx = self.hash_batch_idx[slot]
    if existing_idx < 0 {
      return -1
    }
    if self.hash_keys[slot] == key {
      return existing_idx
    }
    slot = (slot + 1) & INST_HASH_MASK
  }
  -1
}

///|
fn InstanceBatcher::record_instance_slot(
  self : InstanceBatcher,
  instance_id : Int32,
  mesh : Int32,
  material : Int32,
  pass : Int32,
) -> Bool {
  if self.submitted_total >= INST_TOTAL_CAPACITY {
    return false
  }
  let key = batch_key(mesh, material, pass)
  let b = self.find_or_insert_batch(key)
  if b < 0 {
    return false
  }
  let idx = self.submitted_total
  self.submitted_total = idx + 1
  self.slot_batch[idx] = b
  self.slot_instance_id[idx] = instance_id
  self.batch_counts[b] = self.batch_counts[b] + 1
  self.finalized = false
  true
}

///|
/// Submit a visible mob or rigid-part creature instance (11 floats:
/// x, y, z, sx, sy, sz, yaw, pitch, roll, tint_r, alpha_flags).
pub fn InstanceBatcher::submit_mob(
  self : InstanceBatcher,
  instance_id : Int32,
  mesh : Int32,
  material : Int32,
  pass : Int32,
  visible : Bool,
  x : Float,
  y : Float,
  z : Float,
  sx : Float,
  sy : Float,
  sz : Float,
  yaw : Float,
  pitch : Float,
  roll : Float,
  tint : Float,
  alpha : Float,
) -> Bool {
  if !visible || self.mob_count >= INST_MOB_CAPACITY {
    return false
  }
  if !self.record_instance_slot(instance_id, mesh, material, pass) {
    return false
  }
  let off = self.mob_count * INST_MOB_FLOATS
  self.mob_buf[off] = x
  self.mob_buf[off + 1] = y
  self.mob_buf[off + 2] = z
  self.mob_buf[off + 3] = sx
  self.mob_buf[off + 4] = sy
  self.mob_buf[off + 5] = sz
  self.mob_buf[off + 6] = yaw
  self.mob_buf[off + 7] = pitch
  self.mob_buf[off + 8] = roll
  self.mob_buf[off + 9] = tint
  self.mob_buf[off + 10] = alpha
  self.mob_count = self.mob_count + 1
  true
}

///|
/// Submit a visible world item / shard instance (6 floats: x, y, z, scale, yaw, tile).
pub fn InstanceBatcher::submit_item(
  self : InstanceBatcher,
  instance_id : Int32,
  mesh : Int32,
  material : Int32,
  pass : Int32,
  visible : Bool,
  x : Float,
  y : Float,
  z : Float,
  scale : Float,
  yaw : Float,
  tile : Float,
) -> Bool {
  if !visible || self.item_count >= INST_ITEM_CAPACITY {
    return false
  }
  if !self.record_instance_slot(instance_id, mesh, material, pass) {
    return false
  }
  let off = self.item_count * INST_ITEM_FLOATS
  self.item_buf[off] = x
  self.item_buf[off + 1] = y
  self.item_buf[off + 2] = z
  self.item_buf[off + 3] = scale
  self.item_buf[off + 4] = yaw
  self.item_buf[off + 5] = tile
  self.item_count = self.item_count + 1
  true
}

///|
/// Submit a visible gear, shard mesh, or Moonglow orb instance (5 floats: x, y, z, scale, yaw).
pub fn InstanceBatcher::submit_gear(
  self : InstanceBatcher,
  instance_id : Int32,
  mesh : Int32,
  material : Int32,
  pass : Int32,
  visible : Bool,
  x : Float,
  y : Float,
  z : Float,
  scale : Float,
  yaw : Float,
) -> Bool {
  if !visible || self.gear_count >= INST_GEAR_CAPACITY {
    return false
  }
  if !self.record_instance_slot(instance_id, mesh, material, pass) {
    return false
  }
  let off = self.gear_count * INST_GEAR_FLOATS
  self.gear_buf[off] = x
  self.gear_buf[off + 1] = y
  self.gear_buf[off + 2] = z
  self.gear_buf[off + 3] = scale
  self.gear_buf[off + 4] = yaw
  self.gear_count = self.gear_count + 1
  true
}

///|
/// Submit a visible particle instance (8 floats: x, y, z, size, r, g, b, a).
pub fn InstanceBatcher::submit_particle(
  self : InstanceBatcher,
  instance_id : Int32,
  mesh : Int32,
  material : Int32,
  pass : Int32,
  visible : Bool,
  x : Float,
  y : Float,
  z : Float,
  size : Float,
  r : Float,
  g : Float,
  b : Float,
  a : Float,
) -> Bool {
  if !visible || self.particle_count >= INST_PARTICLE_CAPACITY {
    return false
  }
  if !self.record_instance_slot(instance_id, mesh, material, pass) {
    return false
  }
  let off = self.particle_count * INST_PARTICLE_FLOATS
  self.particle_buf[off] = x
  self.particle_buf[off + 1] = y
  self.particle_buf[off + 2] = z
  self.particle_buf[off + 3] = size
  self.particle_buf[off + 4] = r
  self.particle_buf[off + 5] = g
  self.particle_buf[off + 6] = b
  self.particle_buf[off + 7] = a
  self.particle_count = self.particle_count + 1
  true
}

///|
/// Compact submitted instance IDs into contiguous per-batch slices in-place
/// with zero heap allocation. Returns the exact number of instanced draw calls
/// (one per populated `batch_key`).
pub fn InstanceBatcher::finalize_batches(self : InstanceBatcher) -> Int32 {
  let mut cursor : Int32 = 0
  for b in 0..<self.batch_count {
    self.batch_offsets[b] = cursor
    self.batch_write_cursor[b] = cursor
    cursor = cursor + self.batch_counts[b]
  }
  for i in 0..<self.submitted_total {
    let b = self.slot_batch[i]
    let pos = self.batch_write_cursor[b]
    self.ordered_ids[pos] = self.slot_instance_id[i]
    self.batch_write_cursor[b] = pos + 1
  }
  self.finalized = true
  self.batch_count
}

///|
pub fn InstanceBatcher::draw_call_count(self : InstanceBatcher) -> Int32 {
  if self.finalized {
    self.batch_count
  } else {
    0
  }
}

///|
pub fn InstanceBatcher::batch_count(self : InstanceBatcher) -> Int32 {
  self.batch_count
}

///|
pub fn InstanceBatcher::submitted_total(self : InstanceBatcher) -> Int32 {
  self.submitted_total
}

///|
pub fn InstanceBatcher::mob_count(self : InstanceBatcher) -> Int32 {
  self.mob_count
}

///|
pub fn InstanceBatcher::item_count(self : InstanceBatcher) -> Int32 {
  self.item_count
}

///|
pub fn InstanceBatcher::gear_count(self : InstanceBatcher) -> Int32 {
  self.gear_count
}

///|
pub fn InstanceBatcher::particle_count(self : InstanceBatcher) -> Int32 {
  self.particle_count
}

///|
pub fn InstanceBatcher::mob_capacity(self : InstanceBatcher) -> Int32 {
  self.mob_buf.length() / INST_MOB_FLOATS
}

///|
pub fn InstanceBatcher::item_capacity(self : InstanceBatcher) -> Int32 {
  self.item_buf.length() / INST_ITEM_FLOATS
}

///|
pub fn InstanceBatcher::gear_capacity(self : InstanceBatcher) -> Int32 {
  self.gear_buf.length() / INST_GEAR_FLOATS
}

///|
pub fn InstanceBatcher::particle_capacity(self : InstanceBatcher) -> Int32 {
  self.particle_buf.length() / INST_PARTICLE_FLOATS
}

///|
pub fn InstanceBatcher::batch_key_at(
  self : InstanceBatcher,
  batch_idx : Int32,
) -> Int32 {
  self.batch_keys[batch_idx]
}

///|
pub fn InstanceBatcher::batch_instance_count(
  self : InstanceBatcher,
  batch_idx : Int32,
) -> Int32 {
  self.batch_counts[batch_idx]
}

///|
pub fn InstanceBatcher::batch_instance_id_at(
  self : InstanceBatcher,
  batch_idx : Int32,
  local_idx : Int32,
) -> Int32 {
  self.ordered_ids[self.batch_offsets[batch_idx] + local_idx]
}

///|
/// Debug / test-mode accessor returning the submitted instance IDs for a batch key.
pub fn InstanceBatcher::batch_submitted_ids(
  self : InstanceBatcher,
  key : Int32,
) -> Array[Int32] {
  let out : Array[Int32] = []
  let b = self.find_batch(key)
  if b < 0 || !self.finalized {
    return out
  }
  let base = self.batch_offsets[b]
  let count = self.batch_counts[b]
  for i in 0..<count {
    out.push(self.ordered_ids[base + i])
  }
  out
}

///|
/// Verify exact multiset equality between a batch's submitted instance IDs and
/// the expected visible instance IDs (zero loss, zero duplicate).
pub fn verify_batch_instance_ids(
  batcher : InstanceBatcher,
  key : Int32,
  expected_visible_ids : Array[Int32],
) -> Bool {
  let submitted = batcher.batch_submitted_ids(key)
  if submitted.length() != expected_visible_ids.length() {
    return false
  }
  let expected_sorted = expected_visible_ids.copy()
  submitted.sort()
  expected_sorted.sort()
  for i in 0..<submitted.length() {
    if submitted[i] != expected_sorted[i] {
      return false
    }
  }
  true
}
