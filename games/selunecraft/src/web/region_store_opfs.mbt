///|
/// Authoritative OPFS 32x32 chunk region file storage (`SC3-A-011`).
/// Persists modified chunks in binary region files with per-entry CRC32 integrity
/// checks and non-destructive quarantine for damaged entries.

///|
pub const REGION_DIM : Int32 = 32

///|
pub const REGION_SLOTS : Int32 = 1024

///|
pub const REGION_HEADER_BYTES : Int32 = 16

///|
pub const REGION_SLOT_ENTRY_BYTES : Int32 = 24

///|
pub const REGION_TABLE_BYTES : Int32 = 24576

///|
pub const REGION_FORMAT_VERSION : Int32 = 1

///|
fn floor_div_32(v : Int32) -> Int32 {
  if v >= 0 {
    v / REGION_DIM
  } else {
    let q = v / REGION_DIM
    let r = v % REGION_DIM
    if r == 0 {
      q
    } else {
      q - 1
    }
  }
}

///|
/// Maps signed chunk coordinates `(cx, cz)` to their 32x32 region coordinates
/// using true floor division so negative coordinates map cleanly.
pub fn region_of(cx : Int32, cz : Int32) -> (Int32, Int32) {
  (floor_div_32(cx), floor_div_32(cz))
}

///|
/// Maps signed chunk coordinates `(cx, cz)` to their local slot index `0..1023`
/// inside their 32x32 region file.
pub fn region_local_slot(cx : Int32, cz : Int32) -> Int32 {
  let lx = (cx % REGION_DIM + REGION_DIM) % REGION_DIM
  let lz = (cz % REGION_DIM + REGION_DIM) % REGION_DIM
  lz * REGION_DIM + lx
}

///|
/// Reconstructs the signed `StoreChunkKey` for `(rx, rz)` and local `slot` (`0..1023`).
pub fn region_slot_to_chunk_key(
  rx : Int32,
  rz : Int32,
  slot : Int32,
) -> StoreChunkKey {
  let lx = slot % REGION_DIM
  let lz = slot / REGION_DIM
  { cx: rx * REGION_DIM + lx, cz: rz * REGION_DIM + lz }
}

///|
/// Standard IEEE 802.3 CRC32 over `data`.
pub fn region_crc32(data : Bytes) -> UInt32 {
  let mut crc : UInt32 = 0xFFFFFFFFU
  for i in 0..<data.length() {
    crc = crc ^ data[i].to_uint()
    for _ in 0..<8 {
      if (crc & 1U) != 0U {
        crc = (crc >> 1) ^ 0xEDB88320U
      } else {
        crc = crc >> 1
      }
    }
  }
  crc ^ 0xFFFFFFFFU
}

///|
fn crc32_update_byte(crc : UInt32, b : Byte) -> UInt32 {
  let mut c = crc ^ b.to_uint()
  for _ in 0..<8 {
    if (c & 1U) != 0U {
      c = (c >> 1) ^ 0xEDB88320U
    } else {
      c = c >> 1
    }
  }
  c
}

///|
fn crc32_update_u32le(crc : UInt32, v : UInt32) -> UInt32 {
  let c0 = crc32_update_byte(crc, (v & 0xFFU).to_byte())
  let c1 = crc32_update_byte(c0, ((v >> 8) & 0xFFU).to_byte())
  let c2 = crc32_update_byte(c1, ((v >> 16) & 0xFFU).to_byte())
  crc32_update_byte(c2, ((v >> 24) & 0xFFU).to_byte())
}

///|
fn crc32_update_i64le(crc : UInt32, v : Int64) -> UInt32 {
  let u = v.reinterpret_as_uint64()
  let lo = (u & 0xFFFFFFFFUL).to_uint()
  let hi = ((u >> 32) & 0xFFFFFFFFUL).to_uint()
  let c1 = crc32_update_u32le(crc, lo)
  crc32_update_u32le(c1, hi)
}

///|
fn region_entry_checksum(
  rev : Int64,
  format_version : Int32,
  generator_version : Int32,
  payload : Bytes,
) -> UInt32 {
  let mut crc : UInt32 = 0xFFFFFFFFU
  crc = crc32_update_i64le(crc, rev)
  crc = crc32_update_u32le(crc, format_version.reinterpret_as_uint())
  crc = crc32_update_u32le(crc, generator_version.reinterpret_as_uint())
  for i in 0..<payload.length() {
    crc = crc32_update_byte(crc, payload[i])
  }
  crc ^ 0xFFFFFFFFU
}

///|
fn write_u32le(buf : FixedArray[Byte], off : Int32, v : UInt32) -> Unit {
  buf[off] = (v & 0xFFU).to_byte()
  buf[off + 1] = ((v >> 8) & 0xFFU).to_byte()
  buf[off + 2] = ((v >> 16) & 0xFFU).to_byte()
  buf[off + 3] = ((v >> 24) & 0xFFU).to_byte()
}

///|
fn write_i32le(buf : FixedArray[Byte], off : Int32, v : Int32) -> Unit {
  write_u32le(buf, off, v.reinterpret_as_uint())
}

///|
fn write_i64le(buf : FixedArray[Byte], off : Int32, v : Int64) -> Unit {
  let u = v.reinterpret_as_uint64()
  write_u32le(buf, off, (u & 0xFFFFFFFFUL).to_uint())
  write_u32le(buf, off + 4, ((u >> 32) & 0xFFFFFFFFUL).to_uint())
}

///|
fn read_u32le(data : Bytes, off : Int32) -> UInt32 {
  let b0 = data[off].to_uint()
  let b1 = data[off + 1].to_uint()
  let b2 = data[off + 2].to_uint()
  let b3 = data[off + 3].to_uint()
  b0 | (b1 << 8) | (b2 << 16) | (b3 << 24)
}

///|
fn read_i32le(data : Bytes, off : Int32) -> Int32 {
  read_u32le(data, off).reinterpret_as_int()
}

///|
fn read_i64le(data : Bytes, off : Int32) -> Int64 {
  let lo = read_u32le(data, off).to_uint64()
  let hi = read_u32le(data, off + 4).to_uint64()
  (lo | (hi << 32)).reinterpret_as_int64()
}

///|
fn slice_bytes(data : Bytes, start : Int32, len : Int32) -> Bytes {
  let out : FixedArray[Byte] = FixedArray::make(len, b'\x00')
  for i in 0..<len {
    out[i] = data[start + i]
  }
  Bytes::from_array(out)
}

///|
#derive(Eq, Debug)
pub(all) struct RegionChunkEntry {
  key : StoreChunkKey
  rev : Int64
  format_version : Int32
  generator_version : Int32
  bytes : Bytes
}

///|
#derive(Eq, Debug)
pub(all) struct QuarantinedEntry {
  world_id : String
  region_x : Int32
  region_z : Int32
  slot : Int32
  key : StoreChunkKey
  raw_bytes : Bytes
  reason : String
}

///|
#derive(Eq, Debug)
pub(all) struct RegionLoadReport {
  loaded_count : Int32
  quarantined : Array[QuarantinedEntry]
}

///|
/// Returns the byte offset of the payload for `slot` (`0..1023`) inside a
/// serialized region binary file, or `None` if the slot is empty or out of bounds.
pub fn region_payload_offset(raw : Bytes, slot : Int32) -> Int32? {
  if slot < 0 || slot >= REGION_SLOTS {
    return None
  }
  let min_len = REGION_HEADER_BYTES + REGION_TABLE_BYTES
  if raw.length() < min_len {
    return None
  }
  let entry_off = REGION_HEADER_BYTES + slot * REGION_SLOT_ENTRY_BYTES
  let payload_off = read_i32le(raw, entry_off)
  if payload_off <= 0 {
    None
  } else {
    Some(payload_off)
  }
}

///|
fn serialize_region_slots(
  rx : Int32,
  rz : Int32,
  slots : FixedArray[RegionChunkEntry?],
) -> Bytes {
  let mut payload_total : Int32 = 0
  for i in 0..<REGION_SLOTS {
    match slots[i] {
      Some(entry) => payload_total = payload_total + entry.bytes.length()
      None => ()
    }
  }
  let data_start = REGION_HEADER_BYTES + REGION_TABLE_BYTES
  let total_len = data_start + payload_total
  let out : FixedArray[Byte] = FixedArray::make(total_len, b'\x00')
  // Header: magic "SLNR", version, rx, rz
  out[0] = b'S'
  out[1] = b'L'
  out[2] = b'N'
  out[3] = b'R'
  write_i32le(out, 4, REGION_FORMAT_VERSION)
  write_i32le(out, 8, rx)
  write_i32le(out, 12, rz)
  let mut cursor = data_start
  for slot in 0..<REGION_SLOTS {
    match slots[slot] {
      None => ()
      Some(entry) => {
        let entry_off = REGION_HEADER_BYTES + slot * REGION_SLOT_ENTRY_BYTES
        let plen = entry.bytes.length()
        let crc = region_entry_checksum(
          entry.rev,
          entry.format_version,
          entry.generator_version,
          entry.bytes,
        )
        write_i32le(out, entry_off, cursor)
        write_i32le(out, entry_off + 4, plen)
        write_u32le(out, entry_off + 8, crc)
        write_i64le(out, entry_off + 12, entry.rev)
        // Pack format_version (low 16) and generator_version (high 16) in final 4 bytes
        let ver_word = (entry.format_version.reinterpret_as_uint() & 0xFFFFU) |
          ((entry.generator_version.reinterpret_as_uint() & 0xFFFFU) << 16)
        write_u32le(out, entry_off + 20, ver_word)
        for j in 0..<plen {
          out[cursor + j] = entry.bytes[j]
        }
        cursor = cursor + plen
      }
    }
  }
  Bytes::from_array(out)
}

///|
/// Authoritative OPFS region-file store for one world (`SC3-A-011`).
/// Maintains serialized 32x32 binary region files and quarantines damaged entries
/// on reload without silently regenerating them.
pub struct OpfsRegionStore {
  world_id : String
  priv region_files : Map[(Int32, Int32), Bytes]
  priv region_slots : Map[(Int32, Int32), FixedArray[RegionChunkEntry?]]
  priv entries : Map[StoreChunkKey, RegionChunkEntry]
  priv quarantined : Array[QuarantinedEntry]
  priv quarantined_keys : Map[StoreChunkKey, Bool]
  priv mut fail_next_write : String?
}

///|
pub fn OpfsRegionStore::new(world_id : String) -> OpfsRegionStore {
  {
    world_id,
    region_files: Map([]),
    region_slots: Map([]),
    entries: Map([]),
    quarantined: [],
    quarantined_keys: Map([]),
    fail_next_write: None,
  }
}

///|
pub fn OpfsRegionStore::world_id(self : OpfsRegionStore) -> String {
  self.world_id
}

///|
pub fn OpfsRegionStore::region_file_count(self : OpfsRegionStore) -> Int32 {
  self.region_files.length()
}

///|
pub fn OpfsRegionStore::loaded_chunk_count(self : OpfsRegionStore) -> Int32 {
  self.entries.length()
}

///|
pub fn OpfsRegionStore::region_file_bytes(
  self : OpfsRegionStore,
  rx : Int32,
  rz : Int32,
) -> Bytes? {
  self.region_files.get((rx, rz))
}

///|
/// Injects or replaces raw persisted region-file bytes for `(rx, rz)`
/// (used for reload simulation and corruption testing).
pub fn OpfsRegionStore::put_raw_region_file(
  self : OpfsRegionStore,
  rx : Int32,
  rz : Int32,
  raw : Bytes,
) -> Unit {
  self.region_files.set((rx, rz), raw)
}

///|
pub fn OpfsRegionStore::set_fail_next_write(
  self : OpfsRegionStore,
  err : String?,
) -> Unit {
  self.fail_next_write = err
}

///|
/// Persists a single chunk into its 32x32 region file atomically.
pub fn OpfsRegionStore::write_chunk(
  self : OpfsRegionStore,
  key : StoreChunkKey,
  rev : Int64,
  format_version : Int32,
  generator_version : Int32,
  bytes : Bytes,
) -> Result[Unit, String] {
  match self.fail_next_write {
    Some(err) => {
      self.fail_next_write = None
      return Err(err)
    }
    None => ()
  }
  let (rx, rz) = region_of(key.cx, key.cz)
  let slot = region_local_slot(key.cx, key.cz)
  let slots = match self.region_slots.get((rx, rz)) {
    Some(s) => s
    None => {
      let fresh : FixedArray[RegionChunkEntry?] = FixedArray::make(
        REGION_SLOTS,
        None,
      )
      self.region_slots.set((rx, rz), fresh)
      fresh
    }
  }
  let entry : RegionChunkEntry = {
    key,
    rev,
    format_version,
    generator_version,
    bytes,
  }
  slots[slot] = Some(entry)
  let serialized = serialize_region_slots(rx, rz, slots)
  self.region_files.set((rx, rz), serialized)
  self.entries.set(key, entry)
  self.quarantined_keys.remove(key)
  Ok(())
}

///|
pub fn OpfsRegionStore::read_chunk(
  self : OpfsRegionStore,
  key : StoreChunkKey,
) -> RegionChunkEntry? {
  self.entries.get(key)
}

///|
pub fn OpfsRegionStore::all_entries(
  self : OpfsRegionStore,
) -> Array[RegionChunkEntry] {
  let out : Array[RegionChunkEntry] = []
  for pair in self.entries {
    out.push(pair.1)
  }
  out
}

///|
pub fn OpfsRegionStore::quarantined_entries(
  self : OpfsRegionStore,
) -> Array[QuarantinedEntry] {
  self.quarantined.copy()
}

///|
pub fn OpfsRegionStore::is_quarantined(
  self : OpfsRegionStore,
  key : StoreChunkKey,
) -> Bool {
  match self.quarantined_keys.get(key) {
    Some(true) => true
    _ => false
  }
}

///|
/// Clears in-memory chunk caches and reloads all persisted region files from
/// `region_files`, verifying header magic and per-slot CRC32 checksums.
/// Any damaged entry is quarantined, reported, and preserved for recovery
/// without regenerating it, while all intact entries load normally.
pub fn OpfsRegionStore::reload_from_files(
  self : OpfsRegionStore,
) -> RegionLoadReport {
  self.entries.clear()
  self.region_slots.clear()
  self.quarantined.clear()
  self.quarantined_keys.clear()
  let mut loaded : Int32 = 0
  let min_len = REGION_HEADER_BYTES + REGION_TABLE_BYTES
  for pair in self.region_files {
    let ((rx, rz), raw) = pair
    if raw.length() < min_len ||
      raw[0] != b'S' ||
      raw[1] != b'L' ||
      raw[2] != b'N' ||
      raw[3] != b'R' {
      let key = region_slot_to_chunk_key(rx, rz, 0)
      let q : QuarantinedEntry = {
        world_id: self.world_id,
        region_x: rx,
        region_z: rz,
        slot: -1,
        key,
        raw_bytes: raw,
        reason: "corrupt region header or truncated region file",
      }
      self.quarantined.push(q)
      self.quarantined_keys.set(key, true)
      continue
    }
    let fmt = read_i32le(raw, 4)
    let hdr_rx = read_i32le(raw, 8)
    let hdr_rz = read_i32le(raw, 12)
    if fmt != REGION_FORMAT_VERSION || hdr_rx != rx || hdr_rz != rz {
      let key = region_slot_to_chunk_key(rx, rz, 0)
      let q : QuarantinedEntry = {
        world_id: self.world_id,
        region_x: rx,
        region_z: rz,
        slot: -1,
        key,
        raw_bytes: raw,
        reason: "region header version or coordinate mismatch",
      }
      self.quarantined.push(q)
      self.quarantined_keys.set(key, true)
      continue
    }
    let slots : FixedArray[RegionChunkEntry?] = FixedArray::make(
      REGION_SLOTS,
      None,
    )
    for slot in 0..<REGION_SLOTS {
      let entry_off = REGION_HEADER_BYTES + slot * REGION_SLOT_ENTRY_BYTES
      let payload_off = read_i32le(raw, entry_off)
      let payload_len = read_i32le(raw, entry_off + 4)
      let stored_crc = read_u32le(raw, entry_off + 8)
      let rev = read_i64le(raw, entry_off + 12)
      let ver_word = read_u32le(raw, entry_off + 20)
      let chunk_fmt = (ver_word & 0xFFFFU).reinterpret_as_int()
      let chunk_gen = ((ver_word >> 16) & 0xFFFFU).reinterpret_as_int()
      if payload_off == 0 && payload_len == 0 && rev == 0L {
        continue
      }
      let key = region_slot_to_chunk_key(rx, rz, slot)
      if payload_off < min_len ||
        payload_len < 0 ||
        payload_off + payload_len > raw.length() {
        let q : QuarantinedEntry = {
          world_id: self.world_id,
          region_x: rx,
          region_z: rz,
          slot,
          key,
          raw_bytes: slice_bytes(raw, entry_off, REGION_SLOT_ENTRY_BYTES),
          reason: "corrupt slot bounds in region table",
        }
        self.quarantined.push(q)
        self.quarantined_keys.set(key, true)
        continue
      }
      let payload = slice_bytes(raw, payload_off, payload_len)
      let actual_crc = region_entry_checksum(rev, chunk_fmt, chunk_gen, payload)
      if actual_crc != stored_crc {
        let q : QuarantinedEntry = {
          world_id: self.world_id,
          region_x: rx,
          region_z: rz,
          slot,
          key,
          raw_bytes: payload,
          reason: "checksum mismatch: expected " +
          stored_crc.to_string() +
          " got " +
          actual_crc.to_string(),
        }
        self.quarantined.push(q)
        self.quarantined_keys.set(key, true)
        continue
      }
      let entry : RegionChunkEntry = {
        key,
        rev,
        format_version: chunk_fmt,
        generator_version: chunk_gen,
        bytes: payload,
      }
      slots[slot] = Some(entry)
      self.entries.set(key, entry)
      loaded = loaded + 1
    }
    self.region_slots.set((rx, rz), slots)
  }
  { loaded_count: loaded, quarantined: self.quarantined.copy() }
}
