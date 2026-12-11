///|
/// Unbounded signed 32-bit chunk coordinates and 64-bit block coordinate mapping (`SC3-A-001`).

///|
pub const CHUNK_COORD_MIN : Int32 = -2147483648

///|
pub const CHUNK_COORD_MAX : Int32 = 2147483647

///|
pub const CHUNK_COORD_MIN_I64 : Int64 = -2147483648L

///|
pub const CHUNK_COORD_MAX_I64 : Int64 = 2147483647L

///|
#derive(Eq, Compare, Hash, Debug)
pub(all) struct ChunkKey {
  cx : Int32
  cz : Int32
}

///|
pub fn ChunkKey::new(cx : Int32, cz : Int32) -> ChunkKey {
  { cx, cz }
}

///|
/// Return the 64-bit world block origin `(cx * 16, cz * 16)` without 32-bit overflow.
pub fn ChunkKey::block_origin(self : ChunkKey) -> (Int64, Int64) {
  (self.cx.to_int64() * 16L, self.cz.to_int64() * 16L)
}

///|
/// Floor division of a 64-bit integer by 16 using exact arithmetic.
pub fn floor_div_16(v : Int64) -> Int64 {
  v >> 4
}

///|
/// True mathematical modulo 16 in `[0, 15]` for any signed 64-bit coordinate.
pub fn floor_mod_16(v : Int64) -> Int32 {
  (v & 15L).to_int()
}

///|
/// Map a 64-bit world block coordinate `(x, z)` to its containing `ChunkKey`
/// using true floor division (so `-1` maps to chunk `-1`, `-16` maps to `-1`, `-17` maps to `-2`).
pub fn chunk_of_block(x : Int64, z : Int64) -> ChunkKey {
  let cx = floor_div_16(x)
  let cz = floor_div_16(z)
  let clamped_cx = if cx < CHUNK_COORD_MIN_I64 {
    CHUNK_COORD_MIN
  } else if cx > CHUNK_COORD_MAX_I64 {
    CHUNK_COORD_MAX
  } else {
    cx.to_int()
  }
  let clamped_cz = if cz < CHUNK_COORD_MIN_I64 {
    CHUNK_COORD_MIN
  } else if cz > CHUNK_COORD_MAX_I64 {
    CHUNK_COORD_MAX
  } else {
    cz.to_int()
  }
  { cx: clamped_cx, cz: clamped_cz }
}

///|
/// Map a 64-bit world block coordinate `(x, z)` to its chunk-local `(lx, lz)` in `0..15`.
pub fn local_of_block(x : Int64, z : Int64) -> (Int32, Int32) {
  (floor_mod_16(x), floor_mod_16(z))
}

///|
/// Check whether 64-bit chunk coordinates lie within the signed 32-bit chunk domain.
pub fn chunk_coords_in_domain(cx : Int64, cz : Int64) -> Bool {
  cx >= CHUNK_COORD_MIN_I64 &&
  cx <= CHUNK_COORD_MAX_I64 &&
  cz >= CHUNK_COORD_MIN_I64 &&
  cz <= CHUNK_COORD_MAX_I64
}

///|
/// Check whether 64-bit world block coordinates `(x, z)` map into the signed 32-bit chunk domain.
pub fn block_coords_in_domain(x : Int64, z : Int64) -> Bool {
  chunk_coords_in_domain(floor_div_16(x), floor_div_16(z))
}

///|
/// Domain-checked mapping from 64-bit world block coordinates `(x, z)` to `ChunkKey`.
/// Explicitly rejects out-of-range block coordinates instead of silently clamping.
pub fn try_chunk_of_block(x : Int64, z : Int64) -> Result[ChunkKey, String] {
  let cx = floor_div_16(x)
  let cz = floor_div_16(z)
  if !chunk_coords_in_domain(cx, cz) {
    return Err(
      "block coordinates (\{x}, \{z}) map outside signed 32-bit chunk domain: (\{cx}, \{cz})",
    )
  }
  Ok({ cx: cx.to_int(), cz: cz.to_int() })
}
