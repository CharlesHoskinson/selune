///|
/// Paletted 16x16x16 subchunks with minimal bit width and zero-index single-value storage
/// (`SC3-B-001`, `SC3-B-002`).

///|
pub const SUBCHUNK_SIDE : Int32 = 16

///|
pub const SUBCHUNK_VOXELS : Int32 = 4096

///|
pub const SUBCHUNKS_PER_CHUNK : Int32 = 3

///|
/// Smallest index bit width needed for `n` distinct palette entries.
/// Returns `0` for `n <= 1` (single-value subchunk with empty index array),
/// and `ceil(log2(n))` (at least `1`) for `n >= 2`.
pub fn bits_for(n : Int32) -> Int32 {
  if n <= 1 {
    return 0
  }
  let mut bits = 1
  let mut cap = 2
  while cap < n {
    bits = bits + 1
    cap = cap << 1
  }
  bits
}

///|
fn subchunk_voxel_index(x : Int32, y : Int32, z : Int32) -> Int32 {
  (y << 8) | (z << 4) | x
}

///|
fn subchunk_byte_len(bits : Int32) -> Int32 {
  if bits <= 0 {
    0
  } else {
    (SUBCHUNK_VOXELS * bits + 7) >> 3
  }
}

///|
fn read_packed_bits(buf : FixedArray[Byte], bit_pos : Int32, width : Int32) -> Int32 {
  let mut out = 0
  for k in 0..<width {
    let p = bit_pos + k
    let byte_i = p >> 3
    let bit_i = p & 7
    let b = (buf[byte_i].to_int() >> bit_i) & 1
    out = out | (b << k)
  }
  out
}

///|
fn write_packed_bits(
  buf : FixedArray[Byte],
  bit_pos : Int32,
  width : Int32,
  val : Int32,
) -> Unit {
  for k in 0..<width {
    let p = bit_pos + k
    let byte_i = p >> 3
    let bit_i = p & 7
    let cur = buf[byte_i].to_int()
    let bit = (val >> k) & 1
    let mask = 1 << bit_i
    let next = if bit != 0 { cur | mask } else { cur & (0xFF ^ mask) }
    buf[byte_i] = next.to_byte()
  }
}

///|
/// A 16x16x16 voxel subchunk storing `(block_id, meta)` pairs via a compact palette
/// and tightly bit-packed index array (`indices.length() == 0` when uniform).
pub struct PalettedSubchunk {
  mut palette : Array[(Byte, Byte)]
  mut counts : Array[Int32]
  mut bits : Int32
  mut indices : FixedArray[Byte]
}

///|
pub fn PalettedSubchunk::filled(id : Byte, meta : Byte) -> PalettedSubchunk {
  {
    palette: [(id, meta)],
    counts: [SUBCHUNK_VOXELS],
    bits: 0,
    indices: FixedArray::make(0, b'\x00'),
  }
}

///|
pub fn PalettedSubchunk::empty() -> PalettedSubchunk {
  PalettedSubchunk::filled(b'\x00', b'\x00')
}

///|
pub fn PalettedSubchunk::bit_width(self : PalettedSubchunk) -> Int32 {
  self.bits
}

///|
pub fn PalettedSubchunk::palette_len(self : PalettedSubchunk) -> Int32 {
  self.palette.length()
}

///|
pub fn PalettedSubchunk::indices_len(self : PalettedSubchunk) -> Int32 {
  self.indices.length()
}

///|
pub fn PalettedSubchunk::is_single_value(self : PalettedSubchunk) -> Bool {
  self.palette.length() == 1 && self.bits == 0 && self.indices.length() == 0
}

///|
pub fn PalettedSubchunk::palette_entries(
  self : PalettedSubchunk,
) -> Array[(Byte, Byte)] {
  let out : Array[(Byte, Byte)] = []
  for entry in self.palette {
    out.push(entry)
  }
  out
}

///|
fn PalettedSubchunk::read_raw_index(self : PalettedSubchunk, vi : Int32) -> Int32 {
  if self.bits == 0 {
    0
  } else {
    read_packed_bits(self.indices, vi * self.bits, self.bits)
  }
}

///|
fn PalettedSubchunk::find_palette_entry(
  self : PalettedSubchunk,
  id : Byte,
  meta : Byte,
) -> Int32 {
  for i in 0..<self.palette.length() {
    let (pid, pmeta) = self.palette[i]
    if pid == id && pmeta == meta {
      return i
    }
  }
  -1
}

///|
fn PalettedSubchunk::repack(self : PalettedSubchunk, new_bits : Int32) -> Unit {
  if new_bits == self.bits {
    return
  }
  if new_bits == 0 {
    self.bits = 0
    self.indices = FixedArray::make(0, b'\x00')
    return
  }
  let old_bits = self.bits
  let old_indices = self.indices
  let next_buf = FixedArray::make(subchunk_byte_len(new_bits), b'\x00')
  if old_bits > 0 {
    for vi in 0..<SUBCHUNK_VOXELS {
      let idx = read_packed_bits(old_indices, vi * old_bits, old_bits)
      write_packed_bits(next_buf, vi * new_bits, new_bits, idx)
    }
  }
  // When old_bits == 0, every voxel had index 0 and next_buf is already zero-filled.
  self.bits = new_bits
  self.indices = next_buf
}

///|
/// Compact the palette to drop zero-count entries and shrink `bits` (to 0 if uniform).
pub fn PalettedSubchunk::compact(self : PalettedSubchunk) -> Unit {
  let old_len = self.palette.length()
  let mut live = 0
  for i in 0..<old_len {
    if self.counts[i] > 0 {
      live = live + 1
    }
  }
  if live == old_len {
    let target_bits = bits_for(live)
    if target_bits != self.bits {
      self.repack(target_bits)
    }
    return
  }
  if live <= 1 {
    let mut keep_entry = (b'\x00', b'\x00')
    for i in 0..<old_len {
      if self.counts[i] > 0 {
        keep_entry = self.palette[i]
        break
      }
    }
    self.palette = [keep_entry]
    self.counts = [SUBCHUNK_VOXELS]
    self.bits = 0
    self.indices = FixedArray::make(0, b'\x00')
    return
  }
  let remap = FixedArray::make(old_len, 0)
  let new_palette : Array[(Byte, Byte)] = []
  let new_counts : Array[Int32] = []
  for i in 0..<old_len {
    if self.counts[i] > 0 {
      remap[i] = new_palette.length()
      new_palette.push(self.palette[i])
      new_counts.push(self.counts[i])
    }
  }
  let new_bits = bits_for(new_palette.length())
  let old_bits = self.bits
  let old_indices = self.indices
  let next_buf = FixedArray::make(subchunk_byte_len(new_bits), b'\x00')
  for vi in 0..<SUBCHUNK_VOXELS {
    let old_idx = if old_bits == 0 {
      0
    } else {
      read_packed_bits(old_indices, vi * old_bits, old_bits)
    }
    write_packed_bits(next_buf, vi * new_bits, new_bits, remap[old_idx])
  }
  self.palette = new_palette
  self.counts = new_counts
  self.bits = new_bits
  self.indices = next_buf
}

///|
pub fn PalettedSubchunk::get(
  self : PalettedSubchunk,
  x : Int32,
  y : Int32,
  z : Int32,
) -> (Byte, Byte) {
  if x < 0 || x >= SUBCHUNK_SIDE || y < 0 || y >= SUBCHUNK_SIDE || z < 0 || z >= SUBCHUNK_SIDE {
    return (b'\x00', b'\x00')
  }
  let idx = self.read_raw_index(subchunk_voxel_index(x, y, z))
  self.palette[idx]
}

///|
pub fn PalettedSubchunk::set(
  self : PalettedSubchunk,
  x : Int32,
  y : Int32,
  z : Int32,
  id : Byte,
  meta : Byte,
) -> Unit {
  if x < 0 || x >= SUBCHUNK_SIDE || y < 0 || y >= SUBCHUNK_SIDE || z < 0 || z >= SUBCHUNK_SIDE {
    return
  }
  let vi = subchunk_voxel_index(x, y, z)
  let old_idx = self.read_raw_index(vi)
  let (old_id, old_meta) = self.palette[old_idx]
  if old_id == id && old_meta == meta {
    return
  }
  self.counts[old_idx] = self.counts[old_idx] - 1
  let existing = self.find_palette_entry(id, meta)
  if existing >= 0 {
    self.counts[existing] = self.counts[existing] + 1
    if self.counts[existing] == SUBCHUNK_VOXELS {
      self.palette = [(id, meta)]
      self.counts = [SUBCHUNK_VOXELS]
      self.bits = 0
      self.indices = FixedArray::make(0, b'\x00')
      return
    }
    if self.bits > 0 {
      write_packed_bits(self.indices, vi * self.bits, self.bits, existing)
    }
    if self.counts[old_idx] == 0 {
      self.compact()
    }
    return
  }
  if self.counts[old_idx] == 0 {
    // Old entry was only used at this single voxel; reuse its slot in-place.
    self.palette[old_idx] = (id, meta)
    self.counts[old_idx] = 1
    return
  }
  let new_idx = self.palette.length()
  self.palette.push((id, meta))
  self.counts.push(1)
  let needed_bits = bits_for(self.palette.length())
  if needed_bits != self.bits {
    self.repack(needed_bits)
  }
  write_packed_bits(self.indices, vi * self.bits, self.bits, new_idx)
}

///|
/// Serialize this subchunk to a canonical binary representation:
/// `[palette_len_u16be, bits_u8, palette_entries (id, meta)..., indices_bytes...]`.
pub fn PalettedSubchunk::encode(self : PalettedSubchunk) -> Bytes {
  let plen = self.palette.length()
  let ilen = self.indices.length()
  let total = 3 + plen * 2 + ilen
  let out = FixedArray::make(total, b'\x00')
  out[0] = ((plen >> 8) & 0xFF).to_byte()
  out[1] = (plen & 0xFF).to_byte()
  out[2] = (self.bits & 0xFF).to_byte()
  let mut pos = 3
  for i in 0..<plen {
    let (id, meta) = self.palette[i]
    out[pos] = id
    out[pos + 1] = meta
    pos = pos + 2
  }
  for i in 0..<ilen {
    out[pos + i] = self.indices[i]
  }
  Bytes::from_array(out)
}

///|
/// Deserialize a subchunk encoded by `PalettedSubchunk::encode`, verifying palette length,
/// minimal bit width, index byte count, and index bounds.
pub fn PalettedSubchunk::decode(data : Bytes) -> Result[PalettedSubchunk, String] {
  if data.length() < 3 {
    return Err("paletted subchunk truncated header")
  }
  let plen = (data[0].to_int() << 8) | data[1].to_int()
  let bits = data[2].to_int()
  if plen <= 0 || plen > SUBCHUNK_VOXELS {
    return Err("paletted subchunk invalid palette length")
  }
  let expected_bits = bits_for(plen)
  if bits != expected_bits {
    return Err(
      "paletted subchunk bit width mismatch: expected " +
      expected_bits.to_string() +
      ", got " +
      bits.to_string(),
    )
  }
  let expected_ilen = subchunk_byte_len(bits)
  let expected_total = 3 + plen * 2 + expected_ilen
  if data.length() != expected_total {
    return Err("paletted subchunk byte length mismatch")
  }
  let palette : Array[(Byte, Byte)] = []
  let counts : Array[Int32] = []
  let mut pos = 3
  for _ in 0..<plen {
    palette.push((data[pos], data[pos + 1]))
    counts.push(0)
    pos = pos + 2
  }
  let indices = FixedArray::make(expected_ilen, b'\x00')
  for i in 0..<expected_ilen {
    indices[i] = data[pos + i]
  }
  if bits == 0 {
    counts[0] = SUBCHUNK_VOXELS
  } else {
    for vi in 0..<SUBCHUNK_VOXELS {
      let idx = read_packed_bits(indices, vi * bits, bits)
      if idx < 0 || idx >= plen {
        return Err("paletted subchunk index out of palette range")
      }
      counts[idx] = counts[idx] + 1
    }
  }
  Ok({ palette, counts, bits, indices })
}
