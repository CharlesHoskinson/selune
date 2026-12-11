///|
/// Pure-MoonBit Voxel Texture Atlas & Icon Provider (`SWB3-058`).
/// Retires `games/selunecraft/web/atlas.js` (`72` LOC) with zero JS Canvas 2D drawing:
/// delegates procedural `256x256` RGBA8 synthesis and `16x16` icon sprites to
/// `hoskinson/selunecraft/src/atlas` and stages bytes directly into Jenevelle's
/// zero-copy `StagingArena` for WebGL2 texture upload.

///|
pub const TILE_SIZE : Int32 = @core_atlas.TILE_SIZE

///|
pub const TILE_PAD : Int32 = @core_atlas.TILE_PAD

///|
pub const TILE_CELL : Int32 = @core_atlas.TILE_CELL

///|
pub const TILES_PER_ROW : Int32 = @core_atlas.TILES_PER_ROW

///|
pub const ATLAS_SIZE : Int32 = @core_atlas.ATLAS_SIZE

///|
pub const TOTAL_TILES : Int32 = @core_atlas.TOTAL_TILES

///|
pub const TILE_CRACK_BASE : Int32 = @core_atlas.TILE_CRACK_BASE

///|
pub const ATLAS_BYTE_LEN : Int32 = @core_atlas.ATLAS_BYTE_LEN

///|
pub const TILE_BYTE_LEN : Int32 = @core_atlas.TILE_BYTE_LEN

///|
pub struct AtlasV3 {
  priv pixels : FixedArray[Byte]
  priv checksum : UInt32
  priv tile_cache : FixedArray[FixedArray[Byte]?]
  priv slot_cache : Map[String, FixedArray[Byte]]
}

///|
pub fn AtlasV3::build() -> AtlasV3 {
  let pixels = @core_atlas.synthesize_atlas_rgba()
  let checksum = @core_atlas.atlas_checksum(pixels)
  let tile_cache : FixedArray[FixedArray[Byte]?] = FixedArray::make(
    TOTAL_TILES,
    None,
  )
  { pixels, checksum, tile_cache, slot_cache: Map([]) }
}

///|
pub fn AtlasV3::pixels(self : AtlasV3) -> FixedArray[Byte] {
  self.pixels
}

///|
pub fn AtlasV3::byte_len(self : AtlasV3) -> Int {
  self.pixels.length()
}

///|
pub fn AtlasV3::checksum(self : AtlasV3) -> UInt32 {
  self.checksum
}

///|
/// Stages the complete `256x256` RGBA8 atlas (`262,144` bytes) directly into
/// `arena` at `rel_off` with zero per-frame JS/Wasm allocations (`SWB3-018`, `SWB3-058`).
pub fn AtlasV3::stage_atlas_into_arena(
  self : AtlasV3,
  arena : @arena.StagingArena,
  rel_off? : Int = @arena.ARENA_BULK_OFFSET,
) -> Result[Int, @arena.ArenaError] {
  let n = self.pixels.length()
  match arena.validate_slice(rel_off, n) {
    Err(e) => Err(e)
    Ok(_) => {
      for i = 0; i < n; i = i + 1 {
        match arena.write_u8(rel_off + i, self.pixels[i]) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
      }
      Ok(n)
    }
  }
}

///|
/// Returns the cached `16x16` RGBA8 tile icon (`1,024` bytes) for `tile_id` (`0..63`).
pub fn AtlasV3::tile_rgba(self : AtlasV3, tile_id : Int32) -> FixedArray[Byte] {
  let safe_id = if tile_id < 0 {
    0
  } else if tile_id >= TOTAL_TILES {
    TOTAL_TILES - 1
  } else {
    tile_id
  }
  match self.tile_cache[safe_id] {
    Some(cached) => cached
    None => {
      let rgba = @core_atlas.tile_icon_rgba(self.pixels, safe_id)
      self.tile_cache[safe_id] = Some(rgba)
      rgba
    }
  }
}

///|
/// Stages one `16x16` RGBA8 tile (`1,024` bytes) into `arena` at `rel_off`.
pub fn AtlasV3::stage_tile_into_arena(
  self : AtlasV3,
  arena : @arena.StagingArena,
  tile_id : Int32,
  rel_off : Int,
) -> Result[Int, @arena.ArenaError] {
  let rgba = self.tile_rgba(tile_id)
  let n = rgba.length()
  match arena.validate_slice(rel_off, n) {
    Err(e) => Err(e)
    Ok(_) => {
      for i = 0; i < n; i = i + 1 {
        match arena.write_u8(rel_off + i, rgba[i]) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
      }
      Ok(n)
    }
  }
}

///|
/// Returns cached `16x16` RGBA8 icon bytes for a hotbar/inventory slot, replacing
/// `web/atlas.js::renderItemIconDataUrl` without JS `<canvas>` drawing.
pub fn AtlasV3::slot_icon_rgba(
  self : AtlasV3,
  block_id : Int32,
  tile_id : Int32,
  item_key : String,
) -> FixedArray[Byte] {
  let cache_key = if block_id > 0 {
    "block:" +
    block_id.to_string() +
    ":" +
    tile_id.to_string() +
    ":" +
    item_key
  } else {
    "item:" + item_key
  }
  match self.slot_cache.get(cache_key) {
    Some(cached) => cached
    None => {
      let face = @core_atlas.block_face_meta(block_id)
      let rgba = @core_atlas.item_icon_rgba(
        self.pixels,
        block_id,
        tile_id,
        face.cutout,
        face.translucent,
        item_key,
      )
      self.slot_cache[cache_key] = rgba
      rgba
    }
  }
}

///|
pub fn block_name(block_id : Int32) -> String {
  @core_atlas.block_display_name(block_id)
}

///|
pub fn hotbar_items() -> Array[@core_atlas.HotbarItem] {
  @core_atlas.hotbar_items()
}

///|
pub fn face_meta(block_id : Int32) -> @core_atlas.BlockFaceMeta {
  @core_atlas.block_face_meta(block_id)
}

///|
pub fn particle_rgb(block_id : Int32) -> (Double, Double, Double) {
  @core_atlas.block_particle_rgb(block_id)
}

///|
/// Deterministic 64-bit FNV-1a digest hex of the `256x256` RGBA8 atlas bytes for parity fixtures.
pub fn AtlasV3::fnv1a_64_hex(self : AtlasV3) -> String {
  let mut h : UInt64 = 0xcbf29ce484222325UL
  let prime : UInt64 = 0x100000001b3UL
  for i = 0; i < self.pixels.length(); i = i + 1 {
    h = h ^ (self.pixels[i].to_int() & 0xFF).to_uint64()
    h = h * prime
  }
  let hex = "0123456789abcdef"
  let sb = StringBuilder(capacity=16)
  let mut shift = 60
  while shift >= 0 {
    let nib = ((h >> shift) & 0xFUL).to_int()
    sb.write_char(hex[nib].to_int().unsafe_to_char())
    shift = shift - 4
  }
  sb.to_string()
}
