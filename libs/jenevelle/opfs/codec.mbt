///|
/// Canonical 32x32 `SCR3`/`SCC3` region codec, signed floor-division mapping,
/// CRC32 integrity verification, proved revision guard (`@proofs.v3_next_revision`),
/// and per-slot + whole-region corruption quarantine (`SWB3-033`, `SWB3-034`, `SWB3-035`).

///|
fn make_crc32_table() -> FixedArray[UInt] {
  let table : FixedArray[UInt] = FixedArray::make(256, 0U)
  for i = 0; i < 256; i = i + 1 {
    let mut c = i.reinterpret_as_uint()
    for _k = 0; _k < 8; _k = _k + 1 {
      if (c & 1U) != 0U {
        c = 0xEDB88320U ^ (c >> 1)
      } else {
        c = c >> 1
      }
    }
    table[i] = c
  }
  table
}

///|
let crc32_table : FixedArray[UInt] = make_crc32_table()

///|
/// IEEE 802.3 CRC-32 over `bytes[start ..< start + length]`.
pub fn crc32_range(bytes : Bytes, start : Int, length : Int) -> UInt {
  let mut c = 0xFFFFFFFFU
  let end = start + length
  for i = start; i < end; i = i + 1 {
    let b = bytes[i].to_uint()
    let idx = ((c ^ b) & 0xFFU).reinterpret_as_int()
    c = crc32_table[idx] ^ (c >> 8)
  }
  c ^ 0xFFFFFFFFU
}

///|
/// IEEE 802.3 CRC-32 over the full `Bytes` buffer.
pub fn crc32(bytes : Bytes) -> UInt {
  crc32_range(bytes, 0, bytes.length())
}

///|
/// Exact byte-slice equality helper.
pub fn bytes_equal(a : Bytes, b : Bytes) -> Bool {
  if a.length() != b.length() {
    return false
  }
  for i = 0; i < a.length(); i = i + 1 {
    if a[i] != b[i] {
      return false
    }
  }
  true
}

///|
/// Proved monotonic revision guard backed by `@proofs.v3_next_revision`.
/// Refuses revision advancement past `ceiling` instead of silently overflowing.
pub fn next_chunk_revision(
  durable : UInt64,
  ceiling? : Int = DEFAULT_REVISION_CEILING,
) -> Result[UInt64, OpfsError] {
  let max_ceil = if ceiling < 0 { 0 } else { ceiling }
  let ceil_u64 = max_ceil.to_uint64()
  if durable >= ceil_u64 {
    return Err(RevisionExhausted(durable))
  }
  let (admit, next_i) = @proofs.v3_next_revision(durable.to_int(), max_ceil)
  if !admit {
    return Err(RevisionExhausted(durable))
  }
  Ok(next_i.to_uint64())
}

///|
/// Signed 32-bit floor division by 32 (`SWB3-034`), safe at `Int::min_value` (-2147483648).
pub fn floor_div_32(v : Int) -> Int {
  v >> 5
}

///|
/// Maps signed 32-bit chunk coordinates to their 32x32 region coordinates (`SWB3-034`).
pub fn region_of(cx : Int, cz : Int) -> RegionCoord {
  { rx: floor_div_32(cx), rz: floor_div_32(cz) }
}

///|
/// Maps signed 32-bit chunk coordinates to local `[0, 31] x [0, 31]` slot coordinates (`SWB3-034`).
pub fn local_coords_of(cx : Int, cz : Int) -> (Int, Int) {
  (cx & 31, cz & 31)
}

///|
/// Linear slot index in `[0, 1023]` for `(cx, cz)` within its 32x32 region.
pub fn chunk_slot_index(cx : Int, cz : Int) -> Int {
  let (lx, lz) = local_coords_of(cx, cz)
  lz * REGION_SIZE + lx
}

///|
/// Canonical region file name `r.<rx>.<rz>.screg`.
pub fn region_file_name(rx : Int, rz : Int) -> String {
  "r." + rx.to_string() + "." + rz.to_string() + ".screg"
}

///|
/// Canonical chunk coordinate map key `"<cx>,<cz>"`.
pub fn chunk_coord_key(cx : Int, cz : Int) -> String {
  cx.to_string() + "," + cz.to_string()
}

///|
/// Canonical world+region lock key `"<scope>:<world_id>:<rx>:<rz>"` (`SWB3-035`).
pub fn canonical_lock_key(
  world_id : String,
  rx : Int,
  rz : Int,
  scope? : String = "opfs",
) -> String {
  scope + ":" + world_id + ":" + rx.to_string() + ":" + rz.to_string()
}

///|
/// Validates whether `bytes` matches the canonical 24,588-byte `SC3C` chunk payload envelope.
pub fn is_canonical_sc3c_payload(bytes : Bytes) -> Bool {
  if bytes.length() != CANONICAL_CHUNK_BYTES {
    return false
  }
  read_u32_le(bytes, 0) == SC3C_MAGIC
}

///|
fn write_u32_le(buf : FixedArray[Byte], off : Int, v : UInt) -> Unit {
  buf[off] = (v & 0xFFU).to_byte()
  buf[off + 1] = ((v >> 8) & 0xFFU).to_byte()
  buf[off + 2] = ((v >> 16) & 0xFFU).to_byte()
  buf[off + 3] = ((v >> 24) & 0xFFU).to_byte()
}

///|
fn write_i32_le(buf : FixedArray[Byte], off : Int, v : Int) -> Unit {
  write_u32_le(buf, off, v.reinterpret_as_uint())
}

///|
fn write_u64_le(buf : FixedArray[Byte], off : Int, v : UInt64) -> Unit {
  let lo = (v & 0xFFFFFFFFUL).to_uint()
  let hi = ((v >> 32) & 0xFFFFFFFFUL).to_uint()
  write_u32_le(buf, off, lo)
  write_u32_le(buf, off + 4, hi)
}

///|
fn read_u32_le(bytes : Bytes, off : Int) -> UInt {
  let b0 = bytes[off].to_uint()
  let b1 = bytes[off + 1].to_uint()
  let b2 = bytes[off + 2].to_uint()
  let b3 = bytes[off + 3].to_uint()
  b0 | (b1 << 8) | (b2 << 16) | (b3 << 24)
}

///|
fn read_i32_le(bytes : Bytes, off : Int) -> Int {
  read_u32_le(bytes, off).reinterpret_as_int()
}

///|
fn read_u64_le(bytes : Bytes, off : Int) -> UInt64 {
  let lo = read_u32_le(bytes, off).to_uint64()
  let hi = read_u32_le(bytes, off + 4).to_uint64()
  lo | (hi << 32)
}

///|
fn slice_bytes(bytes : Bytes, start : Int, length : Int) -> Bytes {
  let arr : FixedArray[Byte] = FixedArray::make(length, b'\x00')
  for i = 0; i < length; i = i + 1 {
    arr[i] = bytes[start + i]
  }
  Bytes::from_array(arr)
}

///|
fn crc32_fixed_range(buf : FixedArray[Byte], start : Int, length : Int) -> UInt {
  let mut c = 0xFFFFFFFFU
  let end = start + length
  for i = start; i < end; i = i + 1 {
    let b = buf[i].to_uint()
    let idx = ((c ^ b) & 0xFFU).reinterpret_as_int()
    c = crc32_table[idx] ^ (c >> 8)
  }
  c ^ 0xFFFFFFFFU
}

///|
priv enum SlotEntry {
  Normal(ChunkRecord)
  RawQuarantined(QuarantinedSlot)
}

///|
/// Encodes a 32x32 region into the canonical `SCR3` binary format (`SWB3-033`).
pub fn encode_region(
  rx : Int,
  rz : Int,
  chunks : Array[ChunkRecord],
  quarantined? : Array[QuarantinedSlot] = [],
) -> Result[Bytes, OpfsError] {
  let slots : FixedArray[SlotEntry?] = FixedArray::make(CHUNKS_PER_REGION, None)
  for i = 0; i < chunks.length(); i = i + 1 {
    let rec = chunks[i]
    let rc = region_of(rec.cx, rec.cz)
    if rc.rx != rx || rc.rz != rz {
      return Err(
        CorruptRegion(
          "chunk (" +
          rec.cx.to_string() +
          "," +
          rec.cz.to_string() +
          ") belongs to region (" +
          rc.rx.to_string() +
          "," +
          rc.rz.to_string() +
          "), not (" +
          rx.to_string() +
          "," +
          rz.to_string() +
          ")",
        ),
      )
    }
    let slot = chunk_slot_index(rec.cx, rec.cz)
    slots[slot] = Some(Normal(rec))
  }
  for i = 0; i < quarantined.length(); i = i + 1 {
    let q = quarantined[i]
    if q.slot >= 0 && q.slot < CHUNKS_PER_REGION {
      if slots[q.slot] is None {
        slots[q.slot] = Some(RawQuarantined(q))
      }
    }
  }
  let mut total_bytes = DATA_START_OFFSET
  for slot = 0; slot < CHUNKS_PER_REGION; slot = slot + 1 {
    match slots[slot] {
      None => ()
      Some(Normal(rec)) =>
        total_bytes = total_bytes + CHUNK_HEADER_BYTES + rec.payload.length()
      Some(RawQuarantined(q)) =>
        total_bytes = total_bytes + q.raw_bytes.length()
    }
  }
  let out : FixedArray[Byte] = FixedArray::make(total_bytes, b'\x00')
  write_u32_le(out, 0, REGION_MAGIC)
  write_u32_le(out, 4, REGION_FORMAT_VERSION)
  write_i32_le(out, 8, rx)
  write_i32_le(out, 12, rz)
  let mut cursor = DATA_START_OFFSET
  for slot = 0; slot < CHUNKS_PER_REGION; slot = slot + 1 {
    let slot_off = REGION_HEADER_BYTES + slot * SLOT_ENTRY_BYTES
    match slots[slot] {
      None => ()
      Some(RawQuarantined(q)) => {
        let len = q.raw_bytes.length()
        for k = 0; k < len; k = k + 1 {
          out[cursor + k] = q.raw_bytes[k]
        }
        let checksum = crc32_fixed_range(out, cursor, len)
        write_u64_le(out, slot_off, q.revision)
        write_u32_le(out, slot_off + 8, cursor.reinterpret_as_uint())
        write_u32_le(out, slot_off + 12, len.reinterpret_as_uint())
        write_u32_le(out, slot_off + 16, checksum)
        write_u32_le(out, slot_off + 20, FLAG_QUARANTINED)
        cursor = cursor + len
      }
      Some(Normal(rec)) => {
        let payload_len = rec.payload.length()
        let rec_len = CHUNK_HEADER_BYTES + payload_len
        write_u32_le(out, cursor, CHUNK_ENTRY_MAGIC)
        write_i32_le(out, cursor + 4, rec.cx)
        write_i32_le(out, cursor + 8, rec.cz)
        write_u64_le(out, cursor + 12, rec.revision)
        write_u32_le(out, cursor + 20, payload_len.reinterpret_as_uint())
        for k = 0; k < payload_len; k = k + 1 {
          out[cursor + CHUNK_HEADER_BYTES + k] = rec.payload[k]
        }
        let checksum = crc32_fixed_range(out, cursor, rec_len)
        write_u64_le(out, slot_off, rec.revision)
        write_u32_le(out, slot_off + 8, cursor.reinterpret_as_uint())
        write_u32_le(out, slot_off + 12, payload_len.reinterpret_as_uint())
        write_u32_le(out, slot_off + 16, checksum)
        write_u32_le(out, slot_off + 20, FLAG_NORMAL)
        cursor = cursor + rec_len
      }
    }
  }
  Ok(Bytes::from_array(out))
}

///|
/// Decodes a canonical `SCR3` 32x32 region file, quarantining corrupt slots
/// while returning all healthy chunks intact (`SWB3-033`).
pub fn decode_region(
  bytes : Bytes,
  expected_rx? : Int? = None,
  expected_rz? : Int? = None,
) -> Result[DecodedRegion, OpfsError] {
  if bytes.length() < DATA_START_OFFSET {
    return Err(
      CorruptRegion(
        "region file truncated: " +
        bytes.length().to_string() +
        " < " +
        DATA_START_OFFSET.to_string(),
      ),
    )
  }
  let magic = read_u32_le(bytes, 0)
  if magic != REGION_MAGIC {
    return Err(CorruptRegion("invalid region magic"))
  }
  let version = read_u32_le(bytes, 4)
  if version != REGION_FORMAT_VERSION {
    return Err(
      CorruptRegion("unsupported region format version: " + version.to_string()),
    )
  }
  let rx = read_i32_le(bytes, 8)
  let rz = read_i32_le(bytes, 12)
  match expected_rx {
    Some(erx) =>
      if erx != rx {
        return Err(CorruptRegion("region rx header mismatch"))
      }
    None => ()
  }
  match expected_rz {
    Some(erz) =>
      if erz != rz {
        return Err(CorruptRegion("region rz header mismatch"))
      }
    None => ()
  }
  let chunks : Array[ChunkRecord] = []
  let quarantined : Array[QuarantinedSlot] = []
  for slot = 0; slot < CHUNKS_PER_REGION; slot = slot + 1 {
    let slot_off = REGION_HEADER_BYTES + slot * SLOT_ENTRY_BYTES
    let slot_rev = read_u64_le(bytes, slot_off)
    let data_off_u = read_u32_le(bytes, slot_off + 8)
    let payload_len_u = read_u32_le(bytes, slot_off + 12)
    let stored_crc = read_u32_le(bytes, slot_off + 16)
    let flags = read_u32_le(bytes, slot_off + 20)
    if data_off_u == 0U && payload_len_u == 0U && slot_rev == 0UL && flags == 0U {
      continue
    }
    let lx = slot & 31
    let lz = slot >> 5
    let slot_cx = rx * REGION_SIZE + lx
    let slot_cz = rz * REGION_SIZE + lz
    let data_off = data_off_u.reinterpret_as_int()
    let payload_len = payload_len_u.reinterpret_as_int()
    if flags == FLAG_QUARANTINED {
      let raw = if data_off >= DATA_START_OFFSET &&
        payload_len >= 0 &&
        data_off + payload_len <= bytes.length() {
        slice_bytes(bytes, data_off, payload_len)
      } else {
        b""
      }
      quarantined.push({
        slot,
        cx: slot_cx,
        cz: slot_cz,
        revision: slot_rev,
        raw_bytes: raw,
        reason: "quarantined_slot",
      })
      continue
    }
    if flags != FLAG_NORMAL {
      quarantined.push({
        slot,
        cx: slot_cx,
        cz: slot_cz,
        revision: slot_rev,
        raw_bytes: b"",
        reason: "unknown_slot_flags",
      })
      continue
    }
    let rec_len = CHUNK_HEADER_BYTES + payload_len
    if data_off < DATA_START_OFFSET ||
      payload_len < 0 ||
      data_off + rec_len > bytes.length() {
      quarantined.push({
        slot,
        cx: slot_cx,
        cz: slot_cz,
        revision: slot_rev,
        raw_bytes: b"",
        reason: "record_out_of_bounds",
      })
      continue
    }
    let actual_crc = crc32_range(bytes, data_off, rec_len)
    if actual_crc != stored_crc {
      quarantined.push({
        slot,
        cx: slot_cx,
        cz: slot_cz,
        revision: slot_rev,
        raw_bytes: slice_bytes(bytes, data_off, rec_len),
        reason: "crc32_mismatch",
      })
      continue
    }
    let rec_magic = read_u32_le(bytes, data_off)
    let rec_cx = read_i32_le(bytes, data_off + 4)
    let rec_cz = read_i32_le(bytes, data_off + 8)
    let rec_rev = read_u64_le(bytes, data_off + 12)
    let rec_len_field = read_u32_le(bytes, data_off + 20)
    if rec_magic != CHUNK_ENTRY_MAGIC ||
      rec_cx != slot_cx ||
      rec_cz != slot_cz ||
      rec_rev != slot_rev ||
      rec_len_field != payload_len_u {
      quarantined.push({
        slot,
        cx: slot_cx,
        cz: slot_cz,
        revision: slot_rev,
        raw_bytes: slice_bytes(bytes, data_off, rec_len),
        reason: "chunk_header_mismatch",
      })
      continue
    }
    let payload = slice_bytes(bytes, data_off + CHUNK_HEADER_BYTES, payload_len)
    chunks.push({ cx: rec_cx, cz: rec_cz, revision: rec_rev, payload })
  }
  Ok({ rx, rz, chunks, quarantined })
}

///|
/// Decodes a region file, or quarantines the entire corrupt file (bad header/magic/
/// version/coords/truncation) while returning an empty clean `DecodedRegion` so
/// subsequent writes can safely rewrite a fresh valid `SCR3` region file.
pub fn decode_region_or_quarantine_whole(
  bytes : Bytes,
  expected_rx : Int,
  expected_rz : Int,
) -> (DecodedRegion, WholeRegionQuarantine?) {
  if bytes.length() == 0 {
    return ({ rx: expected_rx, rz: expected_rz, chunks: [], quarantined: [] }, None)
  }
  match
    decode_region(
      bytes,
      expected_rx=Some(expected_rx),
      expected_rz=Some(expected_rz),
    ) {
    Ok(reg) => (reg, None)
    Err(CorruptRegion(reason)) =>
      (
        { rx: expected_rx, rz: expected_rz, chunks: [], quarantined: [] },
        Some({ rx: expected_rx, rz: expected_rz, raw_bytes: bytes, reason }),
      )
    Err(other) =>
      (
        { rx: expected_rx, rz: expected_rz, chunks: [], quarantined: [] },
        Some({
          rx: expected_rx,
          rz: expected_rz,
          raw_bytes: bytes,
          reason: @debug.to_string(other),
        }),
      )
  }
}
