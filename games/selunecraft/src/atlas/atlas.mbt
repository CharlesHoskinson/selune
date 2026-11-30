///|
/// SelûneCraft v2 Procedural Pixel-Art Texture Atlas (256x256 RGBA8, 8x8 grid of padded 32x32 cells).
///
/// Each 16x16 tile sits centered inside a 32x32 cell with an 8-texel edge-clamped
/// (or wrapped for Water) gutter on every side for crisp WebGL2 mipmaps with zero bleed.
///
/// Synchronized 1:1 with `src/world/blocks.mbt` (32 Block IDs 0..31) & `src/mesher/mesher.mbt`:
///   0..14  v1 tiles (Grass, Dirt, Stone, Sand, Water, Wood, Leaves, Marble, Glass, Lantern,
///          Tears Crystal, Bedrock, Marble Rune)
///   15..43 v2 block tiles (Cobblestone, Planks, Coal/Iron/Moonsteel Ore, Crafting Table,
///          Furnace Idle/Lit/Side/Top, Chest Front/Side/Top, Torch, Door Lower/Upper, Snow,
///          Silverpine Log/Leaves, Canyon Sandstone, Starlight Sand, Glow Cactus, Moonflower,
///          Starroot, Glow Wool)
///   44..59 Reserved / decorative astral tiles
///   60..63 4-stage block break crack decals (25%, 50%, 75%, 100%)
pub const TILE_SIZE : Int32 = 16

///|
pub const TILE_PAD : Int32 = 8

///|
pub const TILE_CELL : Int32 = 32

///|
pub const TILES_PER_ROW : Int32 = 8

///|
pub const ATLAS_SIZE : Int32 = 256

///|
pub const TOTAL_TILES : Int32 = 64

///|
pub const TILE_CRACK_BASE : Int32 = 60

///|
pub const ATLAS_BYTE_LEN : Int32 = 262144

///|
pub const TILE_BYTE_LEN : Int32 = 1024

///|
const PI : Double = 3.141592653589793

///|
/// Default hotbar entry metadata (9 starter slots).
#derive(Eq, Debug)
pub struct HotbarItem {
  slot : Int32
  block_id : Int32
  tile_id : Int32
  name : String
}

///|
/// Per-block face tile mapping and render flags (synchronized with `web/atlas.js`).
#derive(Eq, Debug)
pub struct BlockFaceMeta {
  top : Int32
  side : Int32
  bottom : Int32
  emissive : Double
  translucent : Bool
  cutout : Bool
}

///|
/// Human-readable display name for block IDs `0..31` (matching `BLOCK_NAMES`).
pub fn block_display_name(block_id : Int32) -> String {
  match block_id {
    0 => "Air"
    1 => "Grass"
    2 => "Dirt"
    3 => "Stone"
    4 => "Sand"
    5 => "Water"
    6 => "Moonwood Log"
    7 => "Leaves"
    8 => "Moon Marble"
    9 => "Starlight Glass"
    10 => "Silverfire Lantern"
    11 => "Tears Crystal"
    12 => "Bedrock"
    13 => "Cobblestone"
    14 => "Moonwood Planks"
    15 => "Coal Ore"
    16 => "Iron Ore"
    17 => "Moonsteel Ore"
    18 => "Moonstone Crafting Table"
    19 => "Silverfire Furnace"
    20 => "Moonstone Chest"
    21 => "Torch"
    22 => "Moonwood Door"
    23 => "Snow"
    24 => "Silverpine Log"
    25 => "Silverpine Leaves"
    26 => "Canyon Sandstone"
    27 => "Starlight Sand"
    28 => "Glow Cactus"
    29 => "Moonflower"
    30 => "Starroot"
    31 => "Glow Wool"
    _ => "Block#\{block_id}"
  }
}

///|
/// Returns the 9 default creative/HUD hotbar entries.
pub fn hotbar_items() -> Array[HotbarItem] {
  [
    { slot: 0, block_id: 1, tile_id: 1, name: "Grass", },
    { slot: 1, block_id: 2, tile_id: 2, name: "Dirt", },
    { slot: 2, block_id: 3, tile_id: 3, name: "Stone", },
    { slot: 3, block_id: 8, tile_id: 9, name: "Moon Marble", },
    { slot: 4, block_id: 6, tile_id: 6, name: "Moonwood Log", },
    { slot: 5, block_id: 7, tile_id: 8, name: "Leaves", },
    { slot: 6, block_id: 9, tile_id: 10, name: "Starlight Glass", },
    { slot: 7, block_id: 10, tile_id: 11, name: "Silverfire Lantern", },
    { slot: 8, block_id: 11, tile_id: 12, name: "Tears Crystal", },
  ]
}

///|
/// Normalized RGB particle tint (`0.0..1.0`) for block break / footstep particles (`1..31`).
pub fn block_particle_rgb(block_id : Int32) -> (Double, Double, Double) {
  match block_id {
    1 => (0.36, 0.62, 0.28)
    2 => (0.49, 0.35, 0.23)
    3 => (0.50, 0.52, 0.56)
    4 => (0.85, 0.78, 0.58)
    5 => (0.16, 0.56, 0.78)
    6 => (0.44, 0.31, 0.19)
    7 => (0.22, 0.52, 0.25)
    8 => (0.90, 0.93, 0.97)
    9 => (0.64, 0.85, 0.96)
    10 => (0.36, 0.82, 0.98)
    11 => (0.28, 0.92, 0.82)
    12 => (0.20, 0.22, 0.26)
    13 => (0.46, 0.48, 0.52)
    14 => (0.68, 0.53, 0.35)
    15 => (0.26, 0.28, 0.32)
    16 => (0.68, 0.56, 0.48)
    17 => (0.66, 0.78, 0.95)
    18 => (0.62, 0.48, 0.36)
    19 => (0.44, 0.48, 0.56)
    20 => (0.56, 0.44, 0.32)
    21 => (0.96, 0.84, 0.42)
    22 => (0.60, 0.44, 0.28)
    23 => (0.92, 0.96, 1.0)
    24 => (0.36, 0.40, 0.48)
    25 => (0.26, 0.48, 0.54)
    26 => (0.66, 0.34, 0.44)
    27 => (0.76, 0.64, 0.84)
    28 => (0.22, 0.74, 0.62)
    29 => (0.46, 0.94, 0.88)
    30 => (0.72, 0.54, 0.92)
    31 => (0.80, 0.96, 0.92)
    _ => (0.50, 0.50, 0.50)
  }
}

///|
/// Per-block face tile indices and transparency/emissive flags (`1..31`).
pub fn block_face_meta(block_id : Int32) -> BlockFaceMeta {
  match block_id {
    1 =>
      {
        top: 0,
        side: 1,
        bottom: 2,
        emissive: 0.0,
        translucent: false,
        cutout: false,
      }
    2 =>
      {
        top: 2,
        side: 2,
        bottom: 2,
        emissive: 0.0,
        translucent: false,
        cutout: false,
      }
    3 =>
      {
        top: 3,
        side: 3,
        bottom: 3,
        emissive: 0.0,
        translucent: false,
        cutout: false,
      }
    4 =>
      {
        top: 4,
        side: 4,
        bottom: 4,
        emissive: 0.0,
        translucent: false,
        cutout: false,
      }
    5 =>
      {
        top: 5,
        side: 5,
        bottom: 5,
        emissive: 0.0,
        translucent: true,
        cutout: false,
      }
    6 =>
      {
        top: 7,
        side: 6,
        bottom: 7,
        emissive: 0.0,
        translucent: false,
        cutout: false,
      }
    7 =>
      {
        top: 8,
        side: 8,
        bottom: 8,
        emissive: 0.0,
        translucent: false,
        cutout: true,
      }
    8 =>
      {
        top: 9,
        side: 14,
        bottom: 9,
        emissive: 0.0,
        translucent: false,
        cutout: false,
      }
    9 =>
      {
        top: 10,
        side: 10,
        bottom: 10,
        emissive: 0.0,
        translucent: true,
        cutout: false,
      }
    10 =>
      {
        top: 11,
        side: 11,
        bottom: 11,
        emissive: 1.0,
        translucent: false,
        cutout: false,
      }
    11 =>
      {
        top: 12,
        side: 12,
        bottom: 12,
        emissive: 1.0,
        translucent: false,
        cutout: false,
      }
    12 =>
      {
        top: 13,
        side: 13,
        bottom: 13,
        emissive: 0.0,
        translucent: false,
        cutout: false,
      }
    13 =>
      {
        top: 15,
        side: 15,
        bottom: 15,
        emissive: 0.0,
        translucent: false,
        cutout: false,
      }
    14 =>
      {
        top: 16,
        side: 16,
        bottom: 16,
        emissive: 0.0,
        translucent: false,
        cutout: false,
      }
    15 =>
      {
        top: 17,
        side: 17,
        bottom: 17,
        emissive: 0.0,
        translucent: false,
        cutout: false,
      }
    16 =>
      {
        top: 18,
        side: 18,
        bottom: 18,
        emissive: 0.0,
        translucent: false,
        cutout: false,
      }
    17 =>
      {
        top: 19,
        side: 19,
        bottom: 19,
        emissive: 0.35,
        translucent: false,
        cutout: false,
      }
    18 =>
      {
        top: 20,
        side: 21,
        bottom: 16,
        emissive: 0.0,
        translucent: false,
        cutout: false,
      }
    19 =>
      {
        top: 25,
        side: 22,
        bottom: 25,
        emissive: 0.0,
        translucent: false,
        cutout: false,
      }
    20 =>
      {
        top: 28,
        side: 26,
        bottom: 28,
        emissive: 0.0,
        translucent: false,
        cutout: false,
      }
    21 =>
      {
        top: 29,
        side: 29,
        bottom: 29,
        emissive: 1.0,
        translucent: false,
        cutout: true,
      }
    22 =>
      {
        top: 30,
        side: 31,
        bottom: 30,
        emissive: 0.0,
        translucent: false,
        cutout: true,
      }
    23 =>
      {
        top: 32,
        side: 32,
        bottom: 32,
        emissive: 0.0,
        translucent: false,
        cutout: false,
      }
    24 =>
      {
        top: 34,
        side: 33,
        bottom: 34,
        emissive: 0.0,
        translucent: false,
        cutout: false,
      }
    25 =>
      {
        top: 35,
        side: 35,
        bottom: 35,
        emissive: 0.0,
        translucent: false,
        cutout: true,
      }
    26 =>
      {
        top: 36,
        side: 37,
        bottom: 36,
        emissive: 0.0,
        translucent: false,
        cutout: false,
      }
    27 =>
      {
        top: 38,
        side: 38,
        bottom: 38,
        emissive: 0.0,
        translucent: false,
        cutout: false,
      }
    28 =>
      {
        top: 40,
        side: 39,
        bottom: 40,
        emissive: 0.3,
        translucent: false,
        cutout: false,
      }
    29 =>
      {
        top: 41,
        side: 41,
        bottom: 41,
        emissive: 0.6,
        translucent: false,
        cutout: true,
      }
    30 =>
      {
        top: 42,
        side: 42,
        bottom: 42,
        emissive: 0.25,
        translucent: false,
        cutout: true,
      }
    31 =>
      {
        top: 43,
        side: 43,
        bottom: 43,
        emissive: 0.2,
        translucent: false,
        cutout: false,
      }
    _ =>
      {
        top: 0,
        side: 0,
        bottom: 0,
        emissive: 0.0,
        translucent: false,
        cutout: false,
      }
  }
}

///|
/// Deterministic 2D integer hash returning a uniform double in `[0.0, 1.0]`.
/// Bit-exact 32-bit mixing identical to `web/atlas.js::hash2d`.
pub fn hash2d(x : Int32, y : Int32, seed : Int32) -> Double {
  let mut h : UInt32 = x.reinterpret_as_uint() * 374761393U +
    y.reinterpret_as_uint() * 668265263U +
    seed.reinterpret_as_uint() * 1442695041U
  h = (h ^ (h >> 13)) * 1274126177U
  h = h ^ (h >> 16)
  h.to_double() / 4294967295.0
}

///|
fn clamp_byte(v : Double) -> Byte {
  if v <= 0.0 {
    b'\x00'
  } else if v >= 255.0 {
    b'\xFF'
  } else {
    v.to_int().to_byte()
  }
}

///|
fn clamp_byte_i(v : Int32) -> Byte {
  if v <= 0 {
    b'\x00'
  } else if v >= 255 {
    b'\xFF'
  } else {
    v.to_byte()
  }
}

///|
fn clamp_int(v : Int32, lo : Int32, hi : Int32) -> Int32 {
  if v < lo {
    lo
  } else if v > hi {
    hi
  } else {
    v
  }
}

///|
fn tile_pixel_index(tile_id : Int32, x : Int32, y : Int32) -> Int32 {
  let tx = tile_id % TILES_PER_ROW * TILE_CELL + TILE_PAD
  let ty = tile_id / TILES_PER_ROW * TILE_CELL + TILE_PAD
  ((ty + y) * ATLAS_SIZE + (tx + x)) * 4
}

///|
fn set_px(
  data : FixedArray[Byte],
  tile_id : Int32,
  x : Int32,
  y : Int32,
  r : Double,
  g : Double,
  b : Double,
  a : Double,
) -> Unit {
  if x < 0 || x >= TILE_SIZE || y < 0 || y >= TILE_SIZE {
    return
  }
  let idx = tile_pixel_index(tile_id, x, y)
  data[idx] = clamp_byte(r)
  data[idx + 1] = clamp_byte(g)
  data[idx + 2] = clamp_byte(b)
  data[idx + 3] = clamp_byte(a)
}

///|
fn set_px_i(
  data : FixedArray[Byte],
  tile_id : Int32,
  x : Int32,
  y : Int32,
  r : Int32,
  g : Int32,
  b : Int32,
  a : Int32,
) -> Unit {
  if x < 0 || x >= TILE_SIZE || y < 0 || y >= TILE_SIZE {
    return
  }
  let idx = tile_pixel_index(tile_id, x, y)
  data[idx] = clamp_byte_i(r)
  data[idx + 1] = clamp_byte_i(g)
  data[idx + 2] = clamp_byte_i(b)
  data[idx + 3] = clamp_byte_i(a)
}

///|
/// Tile 0: Grass Top
fn paint_grass_top(data : FixedArray[Byte]) -> Unit {
  for y in 0..<16 {
    for x in 0..<16 {
      let n = hash2d(x, y, 101)
      let blade = hash2d(x, y, 202)
      let mut r = 82.0 + (n - 0.5) * 26.0
      let mut g = 148.0 + (n - 0.5) * 34.0
      let mut b = 68.0 + (n - 0.5) * 20.0
      if blade > 0.84 {
        r = r + 16.0
        g = g + 24.0
        b = b + 10.0
      } else if blade < 0.14 {
        r = r - 14.0
        g = g - 18.0
        b = b - 10.0
      }
      set_px(data, 0, x, y, r, g, b, 255.0)
    }
  }
}

///|
/// Tile 2 (and grass side underlayer): Dirt
fn paint_dirt(data : FixedArray[Byte], tile_id : Int32) -> Unit {
  for y in 0..<16 {
    for x in 0..<16 {
      let n = hash2d(x, y, 303)
      let peb = hash2d(x, y, 404)
      let mut r = 122.0 + (n - 0.5) * 28.0
      let mut g = 86.0 + (n - 0.5) * 22.0
      let mut b = 56.0 + (n - 0.5) * 16.0
      if peb > 0.9 {
        r = 148.0
        g = 136.0
        b = 122.0
      } else if peb < 0.1 {
        r = r - 24.0
        g = g - 18.0
        b = b - 12.0
      }
      set_px(data, tile_id, x, y, r, g, b, 255.0)
    }
  }
}

///|
/// Tile 1: Grass Side
fn paint_grass_side(data : FixedArray[Byte]) -> Unit {
  paint_dirt(data, 1)
  for x in 0..<16 {
    let overhang = 3 + @math.floor(hash2d(x, 0, 505) * 4.0).to_int()
    for y in 0..<overhang {
      let n = hash2d(x, y, 606)
      let shade = if y == overhang - 1 { -14.0 } else { 0.0 }
      set_px(
        data,
        1,
        x,
        y,
        78.0 + (n - 0.5) * 22.0 + shade,
        144.0 + (n - 0.5) * 28.0 + shade,
        66.0 + (n - 0.5) * 18.0 + shade,
        255.0,
      )
    }
    if overhang < 16 {
      let idx = tile_pixel_index(1, x, overhang)
      data[idx] = clamp_byte_i(data[idx].to_int() - 20)
      data[idx + 1] = clamp_byte_i(data[idx + 1].to_int() - 16)
      data[idx + 2] = clamp_byte_i(data[idx + 2].to_int() - 12)
    }
  }
}

///|
/// Tile 3 (and ore base): Stone
fn paint_stone_base(
  data : FixedArray[Byte],
  tile_id : Int32,
  seed_offset : Int32,
) -> Unit {
  for y in 0..<16 {
    let band = ((y >> 2) % 2 * 6).to_double()
    for x in 0..<16 {
      let n = hash2d(x, y, 707 + seed_offset)
      let crack = hash2d(x >> 1, y, 808 + seed_offset)
      let mottling = (hash2d(x >> 2, y >> 2, 819 + seed_offset) - 0.5) * 18.0
      let mut v = 122.0 + band + mottling + (n - 0.5) * 26.0
      if (y % 4 == 0 && crack > 0.45) ||
        (x % 7 == (y >> 2) * 3 % 7 && crack > 0.65) {
        v = v - 28.0
      } else if n > 0.88 {
        v = v + 18.0
      }
      set_px(data, tile_id, x, y, v - 3.0, v, v + 7.0, 255.0)
    }
  }
}

///|
/// Tile 4: Sand
fn paint_sand(data : FixedArray[Byte]) -> Unit {
  for y in 0..<16 {
    let wave = @math.sin(y.to_double() / 16.0 * PI * 4.0) * 7.0
    for x in 0..<16 {
      let n = hash2d(x, y, 909)
      let speck = hash2d(x, y, 910)
      let dune = (hash2d(x >> 2, y >> 1, 913) - 0.5) * 14.0
      let mut r = 216.0 + wave + dune + (n - 0.5) * 18.0
      let mut g = 198.0 + wave + dune * 0.9 + (n - 0.5) * 16.0
      let mut b = 148.0 + wave * 0.6 + dune * 0.7 + (n - 0.5) * 14.0
      if speck > 0.91 {
        r = r + 18.0
        g = g + 15.0
        b = b + 12.0
      } else if speck < 0.09 {
        r = r - 24.0
        g = g - 20.0
        b = b - 15.0
      }
      set_px(data, 4, x, y, r, g, b, 255.0)
    }
  }
}

///|
/// Tile 5: Translucent Water (alpha = 196)
fn paint_water(data : FixedArray[Byte]) -> Unit {
  for y in 0..<16 {
    for x in 0..<16 {
      let n = hash2d(x, y, 1001)
      let ripple = @math.sin(
        (x.to_double() + y.to_double() * 0.5) / 16.0 * PI * 2.0,
      )
      let foam = if ripple > 0.72 && n > 0.45 { 36.0 } else { 0.0 }
      set_px(
        data,
        5,
        x,
        y,
        24.0 + foam + (n - 0.5) * 10.0,
        126.0 + foam + ripple * 16.0 + (n - 0.5) * 14.0,
        192.0 + foam * 0.6 + ripple * 14.0 + (n - 0.5) * 14.0,
        196.0,
      )
    }
  }
}

///|
/// Tiles 6 & 33: Wood / Silverpine Log Side
fn paint_wood_side(
  data : FixedArray[Byte],
  tile_id : Int32,
  base_r : Double,
  base_g : Double,
  base_b : Double,
  seed_off : Int32,
) -> Unit {
  for y in 0..<16 {
    for x in 0..<16 {
      let stripe = hash2d(x, 0, 1101 + seed_off)
      let grain = hash2d(x, y, 1102 + seed_off)
      let mut r = base_r + (stripe - 0.5) * 32.0 + (grain - 0.5) * 16.0
      let mut g = base_g + (stripe - 0.5) * 24.0 + (grain - 0.5) * 12.0
      let mut b = base_b + (stripe - 0.5) * 16.0 + (grain - 0.5) * 8.0
      if x % 4 == 0 && grain > 0.35 {
        r = r - 24.0
        g = g - 18.0
        b = b - 12.0
      }
      set_px(data, tile_id, x, y, r, g, b, 255.0)
    }
  }
}

///|
/// Tiles 7 & 34: Wood / Silverpine Log Top
fn paint_wood_top(
  data : FixedArray[Byte],
  tile_id : Int32,
  bark_r : Double,
  bark_g : Double,
  bark_b : Double,
  core_r : Double,
  core_g : Double,
  core_b : Double,
  seed_off : Int32,
) -> Unit {
  for y in 0..<16 {
    for x in 0..<16 {
      let border = x == 0 || x == 15 || y == 0 || y == 15
      let n = hash2d(x, y, 1201 + seed_off)
      if border {
        set_px(
          data,
          tile_id,
          x,
          y,
          bark_r + (n - 0.5) * 14.0,
          bark_g + (n - 0.5) * 10.0,
          bark_b,
          255.0,
        )
      } else {
        let dx = x.to_double() - 7.5
        let dy = y.to_double() - 7.5
        let dist = (dx * dx + dy * dy).sqrt()
        let ring = if @math.sin(dist * 2.2) > 0.25 { -18.0 } else { 10.0 }
        set_px(
          data,
          tile_id,
          x,
          y,
          core_r + ring + (n - 0.5) * 16.0,
          core_g + ring * 0.8 + (n - 0.5) * 14.0,
          core_b + ring * 0.6 + (n - 0.5) * 10.0,
          255.0,
        )
      }
    }
  }
}

///|
/// Tiles 8 & 35: Cutout Leaves / Silverpine Leaves (alpha=0 pores)
fn paint_leaves(
  data : FixedArray[Byte],
  tile_id : Int32,
  base_r : Double,
  base_g : Double,
  base_b : Double,
  pore_r : Int32,
  pore_g : Int32,
  pore_b : Int32,
  seed_off : Int32,
) -> Unit {
  for y in 0..<16 {
    for x in 0..<16 {
      let n = hash2d(x, y, 1301 + seed_off)
      let hole = hash2d(x, y, 1302 + seed_off)
      if hole < 0.13 {
        set_px_i(data, tile_id, x, y, pore_r, pore_g, pore_b, 0)
        continue
      }
      let hi = if hole > 0.78 {
        22.0
      } else if hole < 0.34 {
        -20.0
      } else {
        0.0
      }
      set_px(
        data,
        tile_id,
        x,
        y,
        base_r + hi + (n - 0.5) * 18.0,
        base_g + hi + (n - 0.5) * 28.0,
        base_b + hi * 0.5 + (n - 0.5) * 16.0,
        255.0,
      )
    }
  }
}

///|
/// Tile 9 (and rune base): Moon Marble
fn paint_marble(data : FixedArray[Byte], tile_id : Int32) -> Unit {
  for y in 0..<16 {
    for x in 0..<16 {
      let border = x == 0 || x == 15 || y == 0 || y == 15
      let n = hash2d(x, y, 1401)
      let vein = @math.sin(
        x.to_double() * 0.42 + y.to_double() * 0.31 + n * 0.6,
      ).abs()
      let mut r = 232.0 + (n - 0.5) * 12.0
      let mut g = 238.0 + (n - 0.5) * 10.0
      let mut b = 248.0 + (n - 0.5) * 8.0
      if vein < 0.14 {
        r = r - 24.0
        g = g - 16.0
        b = b - 10.0
      }
      if border {
        let bevel = if x == 0 || y == 0 { 10.0 } else { -24.0 }
        r = r + bevel
        g = g + bevel
        b = b + bevel * 0.8
      }
      set_px(data, tile_id, x, y, r, g, b, 255.0)
    }
  }
}

///|
/// Tile 10: Translucent Starlight Glass (rim=236, glint=206, innerRim=108, pane=56)
fn paint_glass(data : FixedArray[Byte]) -> Unit {
  for y in 0..<16 {
    for x in 0..<16 {
      let rim = x == 0 || x == 15 || y == 0 || y == 15
      let inner_rim = x == 1 || x == 14 || y == 1 || y == 14
      let glint = (x + y == 6 && x >= 2 && x <= 4) ||
        (x + y == 7 && x >= 3 && x <= 5) ||
        (x + y == 22 && x >= 11 && x <= 12)
      if rim {
        set_px_i(data, 10, x, y, 198, 224, 248, 236)
      } else if glint {
        set_px_i(data, 10, x, y, 244, 250, 255, 206)
      } else if inner_rim {
        set_px_i(data, 10, x, y, 134, 194, 230, 108)
      } else {
        set_px_i(data, 10, x, y, 148, 212, 242, 56)
      }
    }
  }
}

///|
/// Tile 11: Silverfire Lantern
fn paint_lantern(data : FixedArray[Byte]) -> Unit {
  for y in 0..<16 {
    for x in 0..<16 {
      let frame = x <= 1 ||
        x >= 14 ||
        y <= 1 ||
        y >= 14 ||
        ((x == 2 || x == 13) && (y == 2 || y == 13))
      let rib = (x == 7 || x == 8) && (y == 2 || y == 13)
      if frame || rib {
        let edge = x == 1 || x == 14 || y == 1 || y == 14
        set_px_i(
          data,
          11,
          x,
          y,
          if edge {
            62
          } else {
            24
          },
          if edge {
            90
          } else {
            38
          },
          if edge {
            132
          } else {
            66
          },
          255,
        )
      } else {
        let dx = (x.to_double() - 7.5) / 6.0
        let dy = (y.to_double() - 7.5) / 6.0
        let raw_d = (dx * dx + dy * dy).sqrt()
        let d = if raw_d > 1.0 { 1.0 } else { raw_d }
        set_px(
          data,
          11,
          x,
          y,
          244.0 * (1.0 - d * 0.78) + 56.0 * (d * 0.78),
          250.0 * (1.0 - d * 0.25) + 189.0 * (d * 0.25),
          255.0,
          255.0,
        )
      }
    }
  }
}

///|
/// Tile 12: Tears Crystal
fn paint_tears_crystal(data : FixedArray[Byte]) -> Unit {
  for y in 0..<16 {
    for x in 0..<16 {
      let dx = (x.to_double() - 7.5).abs()
      let dy = (y.to_double() - 7.5).abs()
      let diamond = dx + dy
      let facet = ((x * 3 + y * 5) % 7).to_double() / 7.0
      let n = hash2d(x, y, 1601)
      let mut r = 46.0 + facet * 44.0
      let mut g = 216.0 + (n - 0.5) * 32.0
      let mut b = 194.0 + facet * 42.0
      if diamond < 3.6 {
        r = 210.0
        g = 255.0
        b = 248.0
      } else if diamond > 10.5 {
        r = 72.0 + facet * 50.0
        g = 110.0 + facet * 30.0
        b = 186.0 + facet * 40.0
      } else if (x == y || x + y == 15) && diamond < 9.5 {
        r = r + 70.0
        g = g + 38.0
        b = b + 44.0
      }
      set_px(data, 12, x, y, r, g, b, 255.0)
    }
  }
}

///|
/// Tile 13: Bedrock
fn paint_bedrock(data : FixedArray[Byte]) -> Unit {
  for y in 0..<16 {
    for x in 0..<16 {
      let n = hash2d(x, y, 1701)
      let patch = hash2d(x >> 1, y >> 1, 1702)
      let v = if patch > 0.65 { 58.0 + n * 24.0 } else { 18.0 + n * 22.0 }
      set_px(data, 13, x, y, v, v + 2.0, v + 8.0, 255.0)
    }
  }
}

///|
/// Tile 14: Moon Marble Rune
fn paint_marble_rune(data : FixedArray[Byte]) -> Unit {
  paint_marble(data, 14)
  let rune_coords : Array[(Int32, Int32)] = [
    (5, 3),
    (6, 3),
    (7, 3),
    (8, 3),
    (4, 4),
    (5, 4),
    (3, 5),
    (4, 5),
    (3, 6),
    (4, 6),
    (3, 7),
    (4, 7),
    (3, 8),
    (4, 8),
    (3, 9),
    (4, 9),
    (4, 10),
    (5, 10),
    (5, 11),
    (6, 11),
    (7, 11),
    (8, 11),
    (10, 6),
    (10, 7),
    (10, 8),
    (9, 7),
    (11, 7),
  ]
  for pt in rune_coords {
    set_px_i(data, 14, pt.0, pt.1, 56, 232, 198, 255)
  }
}

///|
/// Tile 15: Cobblestone
fn paint_cobblestone(data : FixedArray[Byte]) -> Unit {
  for y in 0..<16 {
    for x in 0..<16 {
      let row = y >> 2
      let off = row % 2 * 3
      let bx = (x + off) % 6
      let by = y % 4
      let mortar = bx == 0 || by == 0
      let cell_id = hash2d((x + off) / 6, row, 2101)
      let n = hash2d(x, y, 2102)
      let mut v = if mortar {
        68.0 + n * 16.0
      } else {
        108.0 + cell_id * 38.0 + (n - 0.5) * 18.0
      }
      if !mortar && (bx == 1 || by == 1) {
        v = v + 12.0
      }
      set_px(data, 15, x, y, v - 2.0, v, v + 6.0, 255.0)
    }
  }
}

///|
/// Tile 16 (and crafting table base): Moonwood Planks
fn paint_planks(data : FixedArray[Byte], tile_id : Int32) -> Unit {
  for y in 0..<16 {
    let seam_y = y % 4 == 0
    let plank = y >> 2
    let tint = (hash2d(plank, 0, 2201) - 0.5) * 16.0
    for x in 0..<16 {
      let joint_x = (x + plank * 5) % 8 == 0
      let n = hash2d(x, y, 2202)
      let mut r = 172.0 + tint + (n - 0.5) * 16.0
      let mut g = 136.0 + tint * 0.85 + (n - 0.5) * 14.0
      let mut b = 88.0 + tint * 0.65 + (n - 0.5) * 10.0
      if seam_y || joint_x {
        r = r - 42.0
        g = g - 34.0
        b = b - 24.0
      } else if y % 4 == 1 {
        r = r + 10.0
        g = g + 8.0
        b = b + 6.0
      }
      set_px(data, tile_id, x, y, r, g, b, 255.0)
    }
  }
}

///|
/// Tiles 17..19: Coal / Iron / Moonsteel Ore on Stone
fn paint_ore(
  data : FixedArray[Byte],
  tile_id : Int32,
  vein_pixels : Array[(Int32, Int32, Int32)],
  ore_r : Int32,
  ore_g : Int32,
  ore_b : Int32,
  hi_r : Int32,
  hi_g : Int32,
  hi_b : Int32,
  seed_off : Int32,
) -> Unit {
  paint_stone_base(data, tile_id, seed_off)
  for px in vein_pixels {
    if px.2 != 0 {
      set_px_i(data, tile_id, px.0, px.1, hi_r, hi_g, hi_b, 255)
    } else {
      set_px_i(data, tile_id, px.0, px.1, ore_r, ore_g, ore_b, 255)
    }
  }
}

///|
/// Tiles 20 & 21: Crafting Table Top & Side
fn paint_crafting_table(data : FixedArray[Byte]) -> Unit {
  // Tile 20: Crafting Table Top (3x3 lunar silver grid on dark walnut/moonwood)
  paint_planks(data, 20)
  for y in 0..<16 {
    for x in 0..<16 {
      let rim = x == 0 || x == 15 || y == 0 || y == 15
      let grid_line = x == 5 || x == 10 || y == 5 || y == 10
      if rim {
        set_px_i(data, 20, x, y, 88, 62, 42, 255)
      } else if grid_line {
        set_px_i(data, 20, x, y, 198, 220, 242, 255)
      } else {
        let idx = tile_pixel_index(20, x, y)
        data[idx] = clamp_byte(data[idx].to_int().to_double() * 0.85)
        data[idx + 1] = clamp_byte(data[idx + 1].to_int().to_double() * 0.82)
        data[idx + 2] = clamp_byte(data[idx + 2].to_int().to_double() * 0.86)
      }
    }
  }
  for pt in [(1, 1), (14, 1), (1, 14), (14, 14)] {
    set_px_i(data, 20, pt.0, pt.1, 56, 232, 198, 255)
  }

  // Tile 21: Crafting Table Side (planks + framed moonstone band + tool icons)
  paint_planks(data, 21)
  for x in 0..<16 {
    set_px_i(data, 21, x, 0, 74, 52, 34, 255)
    set_px_i(data, 21, x, 1, 108, 78, 52, 255)
    set_px_i(data, 21, x, 2, 186, 214, 236, 255)
    set_px_i(data, 21, x, 15, 74, 52, 34, 255)
  }
  for y in 5..<=11 {
    set_px_i(data, 21, 4, y, 78, 54, 34, 255)
    set_px_i(data, 21, 11, y, 182, 198, 216, 255)
  }
  for x in 3..<=6 {
    set_px_i(data, 21, x, 5, 196, 212, 228, 255)
  }
  set_px_i(data, 21, 10, 6, 182, 198, 216, 255)
  set_px_i(data, 21, 10, 8, 182, 198, 216, 255)
  set_px_i(data, 21, 10, 10, 182, 198, 216, 255)
}

///|
/// Tiles 22..25: Silverfire Furnace (Idle Front, Lit Front, Side, Top)
fn paint_furnace(data : FixedArray[Byte]) -> Unit {
  for tid in [24, 25, 22, 23] {
    for y in 0..<16 {
      for x in 0..<16 {
        let rim = x == 0 || x == 15 || y == 0 || y == 15
        let seam = if tid == 25 {
          x == 7 || y == 7
        } else {
          y == 5 || y == 11 || (x + (y >> 2) * 4) % 8 == 0
        }
        let n = hash2d(x, y, 2500 + tid)
        let v = if rim {
          76.0
        } else if seam {
          82.0
        } else {
          114.0 + (n - 0.5) * 20.0
        }
        set_px(data, tid, x, y, v - 4.0, v, v + 10.0, 255.0)
      }
    }
  }

  // Tile 22: Furnace Idle front (upper grate + dark lower hearth)
  for y in 3..<=6 {
    for x in 3..<=12 {
      let bar = x == 6 || x == 9
      set_px_i(
        data,
        22,
        x,
        y,
        if bar {
          78
        } else {
          26
        },
        if bar {
          84
        } else {
          30
        },
        if bar {
          96
        } else {
          42
        },
        255,
      )
    }
  }
  for y in 9..<=13 {
    for x in 4..<=11 {
      let arch = y == 9 && (x == 4 || x == 11)
      if !arch {
        set_px_i(data, 22, x, y, 20, 24, 34, 255)
      }
    }
  }

  // Tile 23: Furnace Lit front (burning silverfire cyan + gold embers)
  for y in 3..<=6 {
    for x in 3..<=12 {
      let bar = x == 6 || x == 9
      set_px_i(
        data,
        23,
        x,
        y,
        if bar {
          86
        } else {
          44
        },
        if bar {
          96
        } else {
          126
        },
        if bar {
          116
        } else {
          158
        },
        255,
      )
    }
  }
  for y in 9..<=13 {
    for x in 4..<=11 {
      let arch = y == 9 && (x == 4 || x == 11)
      if arch {
        continue
      }
      let center = 1.0 - (x.to_double() - 7.5).abs() / 4.2
      if y >= 12 {
        set_px(data, 23, x, y, 252.0, 186.0 + center * 45.0, 72.0, 255.0)
      } else if y == 11 {
        set_px(data, 23, x, y, 90.0 + center * 140.0, 230.0, 248.0, 255.0)
      } else {
        set_px(data, 23, x, y, 56.0, 214.0 + center * 35.0, 250.0, 255.0)
      }
    }
  }
}

///|
/// Tiles 26..28: Moonstone Chest (Front, Side, Top)
fn paint_chest(data : FixedArray[Byte]) -> Unit {
  for tid in [26, 27, 28] {
    for y in 0..<16 {
      for x in 0..<16 {
        let rim = x <= 1 || x >= 14 || y <= 1 || y >= 14
        let n = hash2d(x, y, 2700 + tid)
        if rim {
          set_px(
            data,
            tid,
            x,
            y,
            132.0 + (n - 0.5) * 18.0,
            148.0 + (n - 0.5) * 18.0,
            174.0 + (n - 0.5) * 18.0,
            255.0,
          )
        } else {
          let plank_line = if tid == 28 {
            y % 4 == 0
          } else {
            y == 5 || y % 4 == 0
          }
          let mut r = 148.0 + (n - 0.5) * 16.0
          let mut g = 104.0 + (n - 0.5) * 14.0
          let mut b = 62.0 + (n - 0.5) * 10.0
          if plank_line {
            r = r - 34.0
            g = g - 24.0
            b = b - 16.0
          }
          set_px(data, tid, x, y, r, g, b, 255.0)
        }
      }
    }
  }
  for x in 1..<=14 {
    set_px_i(data, 26, x, 5, 42, 48, 66, 255)
  }
  for y in 4..<=7 {
    for x in 6..<=9 {
      let inner = x >= 7 && x <= 8 && y >= 5 && y <= 6
      set_px_i(
        data,
        26,
        x,
        y,
        if inner {
          56
        } else {
          210
        },
        if inner {
          232
        } else {
          226
        },
        if inner {
          198
        } else {
          244
        },
        255,
      )
    }
  }
}

///|
/// Tile 29: Cross-quad cutout Torch (alpha=0 background)
fn paint_torch(data : FixedArray[Byte]) -> Unit {
  for y in 0..<16 {
    for x in 0..<16 {
      set_px_i(data, 29, x, y, 240, 220, 140, 0)
    }
  }
  for y in 6..<16 {
    set_px_i(data, 29, 7, y, 138, 96, 56, 255)
    set_px_i(data, 29, 8, y, 108, 74, 42, 255)
  }
  set_px_i(data, 29, 6, 6, 86, 102, 128, 255)
  set_px_i(data, 29, 9, 6, 86, 102, 128, 255)
  set_px_i(data, 29, 7, 2, 232, 252, 255, 255)
  set_px_i(data, 29, 8, 2, 255, 248, 200, 255)
  set_px_i(data, 29, 6, 3, 255, 212, 92, 255)
  set_px_i(data, 29, 7, 3, 255, 252, 224, 255)
  set_px_i(data, 29, 8, 3, 180, 248, 255, 255)
  set_px_i(data, 29, 9, 3, 255, 202, 82, 255)
  set_px_i(data, 29, 6, 4, 252, 174, 62, 255)
  set_px_i(data, 29, 7, 4, 255, 238, 152, 255)
  set_px_i(data, 29, 8, 4, 255, 232, 134, 255)
  set_px_i(data, 29, 9, 4, 244, 156, 54, 255)
  set_px_i(data, 29, 7, 5, 228, 126, 44, 255)
  set_px_i(data, 29, 8, 5, 228, 126, 44, 255)
}

///|
/// Tiles 30 & 31: Moonwood Door Lower & Upper (cutout windows on tile 31)
fn paint_doors(data : FixedArray[Byte]) -> Unit {
  for y in 0..<16 {
    for x in 0..<16 {
      let frame = x <= 1 || x >= 14 || y == 0 || y >= 14
      let n = hash2d(x, y, 3001)
      let v_bar = x == 7 || x == 8
      let r = if frame {
        104.0
      } else if v_bar {
        116.0
      } else {
        154.0 + (n - 0.5) * 14.0
      }
      let g = if frame {
        74.0
      } else if v_bar {
        82.0
      } else {
        114.0 + (n - 0.5) * 12.0
      }
      let b = if frame {
        46.0
      } else if v_bar {
        52.0
      } else {
        70.0 + (n - 0.5) * 10.0
      }
      set_px(data, 30, x, y, r, g, b, 255.0)
    }
  }
  for hy in [3, 4, 11, 12] {
    set_px_i(data, 30, 1, hy, 170, 186, 206, 255)
    set_px_i(data, 30, 2, hy, 140, 156, 176, 255)
  }
  set_px_i(data, 30, 12, 2, 56, 232, 198, 255)
  set_px_i(data, 30, 12, 3, 214, 232, 248, 255)

  for y in 0..<16 {
    for x in 0..<16 {
      let win_left = x >= 3 && x <= 6 && y >= 3 && y <= 11
      let win_right = x >= 9 && x <= 12 && y >= 3 && y <= 11
      if (win_left || win_right) && y != 7 {
        set_px_i(data, 31, x, y, 152, 206, 232, 0)
      } else {
        let frame = x <= 1 || x >= 14 || y <= 1 || y >= 14
        let n = hash2d(x, y, 3101)
        let r = (if frame { 104.0 } else { 152.0 }) + (n - 0.5) * 14.0
        let g = (if frame { 74.0 } else { 112.0 }) + (n - 0.5) * 12.0
        let b = (if frame { 46.0 } else { 68.0 }) + (n - 0.5) * 10.0
        set_px(data, 31, x, y, r, g, b, 255.0)
      }
    }
  }
}

///|
/// Tile 32: Snow
fn paint_snow(data : FixedArray[Byte]) -> Unit {
  for y in 0..<16 {
    for x in 0..<16 {
      let n = hash2d(x, y, 3201)
      let glint = if hash2d(x, y, 3202) > 0.9 { 14.0 } else { 0.0 }
      set_px(
        data,
        32,
        x,
        y,
        226.0 + (n - 0.5) * 16.0 + glint,
        236.0 + (n - 0.5) * 14.0 + glint,
        250.0 + (n - 0.5) * 8.0,
        255.0,
      )
    }
  }
}

///|
/// Tiles 36 & 37: Canyon Sandstone Top & Side (red-violet Starlight Canyon strata)
fn paint_sandstone(data : FixedArray[Byte]) -> Unit {
  for y in 0..<16 {
    for x in 0..<16 {
      let n = hash2d(x, y, 3601)
      set_px(
        data,
        36,
        x,
        y,
        178.0 + (n - 0.5) * 20.0,
        96.0 + (n - 0.5) * 16.0,
        114.0 + (n - 0.5) * 18.0,
        255.0,
      )
    }
  }
  let strata : Array[(Double, Double, Double)] = [
    (186.0, 102.0, 118.0),
    (156.0, 76.0, 104.0),
    (198.0, 122.0, 128.0),
    (134.0, 66.0, 98.0),
  ]
  for y in 0..<16 {
    let col = strata[(y >> 2) % 4]
    for x in 0..<16 {
      let n = hash2d(x, y, 3701)
      let line = if y % 4 == 0 { -16.0 } else { 0.0 }
      set_px(
        data,
        37,
        x,
        y,
        col.0 + line + (n - 0.5) * 16.0,
        col.1 + line * 0.7 + (n - 0.5) * 14.0,
        col.2 + line * 0.7 + (n - 0.5) * 16.0,
        255.0,
      )
    }
  }
}

///|
/// Tile 38: Starlight Sand
fn paint_starlight_sand(data : FixedArray[Byte]) -> Unit {
  for y in 0..<16 {
    let wave = @math.sin(y.to_double() / 16.0 * PI * 4.0) * 6.0
    for x in 0..<16 {
      let n = hash2d(x, y, 3801)
      let star = hash2d(x, y, 3802) > 0.92
      if star {
        set_px_i(data, 38, x, y, 224, 246, 255, 255)
      } else {
        set_px(
          data,
          38,
          x,
          y,
          192.0 + wave + (n - 0.5) * 20.0,
          156.0 + wave + (n - 0.5) * 18.0,
          210.0 + wave + (n - 0.5) * 20.0,
          255.0,
        )
      }
    }
  }
}

///|
/// Tiles 39 & 40: Glow Cactus Side & Top
fn paint_cactus(data : FixedArray[Byte]) -> Unit {
  for y in 0..<16 {
    for x in 0..<16 {
      let rib = x % 4 == 0
      let spine = x % 4 == 2 && y % 5 == 2
      let n = hash2d(x, y, 3901)
      if spine {
        set_px_i(data, 39, x, y, 212, 252, 242, 255)
      } else if rib {
        set_px_i(data, 39, x, y, 26, 118, 96, 255)
      } else {
        set_px(
          data,
          39,
          x,
          y,
          44.0 + (n - 0.5) * 14.0,
          184.0 + (n - 0.5) * 24.0,
          152.0 + (n - 0.5) * 18.0,
          255.0,
        )
      }
    }
  }
  for y in 0..<16 {
    for x in 0..<16 {
      let dx = x.to_double() - 7.5
      let dy = y.to_double() - 7.5
      let d = (dx * dx + dy * dy).sqrt()
      let n = hash2d(x, y, 4001)
      if d < 3.0 {
        set_px_i(data, 40, x, y, 116, 252, 224, 255)
      } else {
        set_px(
          data,
          40,
          x,
          y,
          38.0 + (n - 0.5) * 14.0,
          168.0 + (n - 0.5) * 20.0,
          138.0 + (n - 0.5) * 16.0,
          255.0,
        )
      }
    }
  }
}

///|
/// Tile 41: Cutout Moonflower (alpha=0 background)
fn paint_moonflower(data : FixedArray[Byte]) -> Unit {
  for y in 0..<16 {
    for x in 0..<16 {
      set_px_i(data, 41, x, y, 56, 210, 190, 0)
    }
  }
  for y in 8..<16 {
    set_px_i(data, 41, 7, y, 52, 152, 86, 255)
    set_px_i(data, 41, 8, y, 42, 132, 74, 255)
  }
  set_px_i(data, 41, 6, 11, 62, 174, 98, 255)
  set_px_i(data, 41, 9, 12, 62, 174, 98, 255)
  let petals : Array[(Int32, Int32)] = [
    (7, 3),
    (8, 3),
    (6, 4),
    (9, 4),
    (5, 5),
    (10, 5),
    (5, 6),
    (10, 6),
    (6, 7),
    (9, 7),
    (7, 7),
    (8, 7),
  ]
  for pt in petals {
    set_px_i(data, 41, pt.0, pt.1, 168, 246, 255, 255)
  }
  for pt in [(7, 5), (8, 5), (7, 6), (8, 6), (6, 5), (9, 5), (6, 6), (9, 6)] {
    set_px_i(data, 41, pt.0, pt.1, 56, 232, 198, 255)
  }
  set_px_i(data, 41, 7, 5, 244, 254, 255, 255)
}

///|
/// Tile 42: Cutout Starroot plant (alpha=0 background)
fn paint_starroot(data : FixedArray[Byte]) -> Unit {
  for y in 0..<16 {
    for x in 0..<16 {
      set_px_i(data, 42, x, y, 160, 120, 220, 0)
    }
  }
  for y in 10..<=14 {
    for x in 6..<=9 {
      set_px_i(data, 42, x, y, 174, 114, 226, 255)
    }
  }
  set_px_i(data, 42, 7, 11, 252, 212, 112, 255)
  set_px_i(data, 42, 8, 12, 252, 212, 112, 255)
  let fronds : Array[(Int32, Int32)] = [
    (7, 9),
    (8, 9),
    (6, 8),
    (9, 8),
    (5, 7),
    (10, 7),
    (7, 7),
    (8, 7),
    (7, 6),
    (8, 6),
    (4, 6),
    (11, 6),
    (7, 5),
  ]
  for pt in fronds {
    set_px_i(data, 42, pt.0, pt.1, 74, 186, 134, 255)
  }
}

///|
/// Tile 43: Soft luminescent pale-aquamarine woven Glow Wool
fn paint_glow_wool(data : FixedArray[Byte]) -> Unit {
  for y in 0..<16 {
    for x in 0..<16 {
      let weave = if ((x >> 1) + (y >> 1)) % 2 == 0 { 10.0 } else { -8.0 }
      let n = hash2d(x, y, 4301)
      set_px(
        data,
        43,
        x,
        y,
        206.0 + weave + (n - 0.5) * 14.0,
        240.0 + weave + (n - 0.5) * 12.0,
        236.0 + weave + (n - 0.5) * 12.0,
        255.0,
      )
    }
  }
}

///|
/// Tiles 44..59: Reserved decorative astral checkerboard tiles
fn paint_fallback_reserved(data : FixedArray[Byte]) -> Unit {
  for tid in 44..<TILE_CRACK_BASE {
    for y in 0..<16 {
      for x in 0..<16 {
        let chk = ((x >> 2) + (y >> 2)) % 2 == 0
        set_px_i(
          data,
          tid,
          x,
          y,
          if chk {
            24
          } else {
            48
          },
          if chk {
            38
          } else {
            74
          },
          if chk {
            68
          } else {
            118
          },
          255,
        )
      }
    }
  }
}

///|
/// Tiles 60..63: 4-Stage Break Crack Overlay Decals (25%, 50%, 75%, 100%)
fn paint_crack_decals(data : FixedArray[Byte]) -> Unit {
  let crack_segments : Array[Array[(Int32, Int32)]] = [
    [(7, 7), (8, 7), (8, 8), (7, 8), (6, 6), (9, 8), (7, 9), (9, 9)],
    [
      (5, 5),
      (6, 5),
      (10, 8),
      (11, 9),
      (6, 10),
      (5, 11),
      (8, 5),
      (9, 4),
      (4, 7),
      (11, 6),
    ],
    [
      (4, 4),
      (3, 3),
      (12, 10),
      (13, 11),
      (4, 12),
      (3, 13),
      (10, 3),
      (11, 2),
      (3, 7),
      (2, 8),
      (12, 5),
      (13, 5),
      (8, 11),
      (8, 12),
      (7, 3),
    ],
    [
      (2, 2),
      (1, 2),
      (14, 12),
      (14, 13),
      (2, 14),
      (12, 2),
      (13, 1),
      (1, 9),
      (14, 4),
      (9, 13),
      (10, 14),
      (6, 2),
      (5, 1),
      (1, 5),
      (14, 9),
      (7, 14),
    ],
  ]
  let offsets : Array[(Int32, Int32)] = [(-1, 0), (1, 0), (0, -1), (0, 1)]
  for stage in 0..<4 {
    let tid = TILE_CRACK_BASE + stage
    for y in 0..<16 {
      for x in 0..<16 {
        set_px_i(data, tid, x, y, 8, 12, 22, 0)
      }
    }
    let active_pts : Array[(Int32, Int32)] = []
    for s in 0..<=stage {
      for pt in crack_segments[s] {
        active_pts.push(pt)
      }
    }
    for pt in active_pts {
      for off in offsets {
        let nx = pt.0 + off.0
        let ny = pt.1 + off.1
        if nx >= 0 && nx < 16 && ny >= 0 && ny < 16 {
          let idx = tile_pixel_index(tid, nx, ny)
          if data[idx + 3].to_int() < 120 {
            set_px_i(data, tid, nx, ny, 14, 18, 30, 120 + stage * 22)
          }
        }
      }
    }
    for pt in active_pts {
      set_px_i(data, tid, pt.0, pt.1, 5, 7, 14, 225 + stage * 8)
    }
  }
}

///|
/// Fill each tile's 8-texel surrounding gutter by clamping (or wrapping for Water)
/// edge texels so WebGL2 mipmaps never bleed across neighboring tiles.
fn extrude_tile_gutters(data : FixedArray[Byte]) -> Unit {
  for tile_id in 0..<TOTAL_TILES {
    let cell_x = tile_id % TILES_PER_ROW * TILE_CELL
    let cell_y = tile_id / TILES_PER_ROW * TILE_CELL
    let wrap_tile = tile_id == 5
    for cy in 0..<TILE_CELL {
      let sy = if wrap_tile {
        ((cy - TILE_PAD) % TILE_SIZE + TILE_SIZE) % TILE_SIZE
      } else {
        clamp_int(cy - TILE_PAD, 0, TILE_SIZE - 1)
      }
      for cx in 0..<TILE_CELL {
        if cx >= TILE_PAD &&
          cx < TILE_PAD + TILE_SIZE &&
          cy >= TILE_PAD &&
          cy < TILE_PAD + TILE_SIZE {
          continue
        }
        let sx = if wrap_tile {
          ((cx - TILE_PAD) % TILE_SIZE + TILE_SIZE) % TILE_SIZE
        } else {
          clamp_int(cx - TILE_PAD, 0, TILE_SIZE - 1)
        }
        let src = (
            (cell_y + TILE_PAD + sy) * ATLAS_SIZE + (cell_x + TILE_PAD + sx)
          ) *
          4
        let dst = ((cell_y + cy) * ATLAS_SIZE + (cell_x + cx)) * 4
        data[dst] = data[src]
        data[dst + 1] = data[src + 1]
        data[dst + 2] = data[src + 2]
        data[dst + 3] = data[src + 3]
      }
    }
  }
}

///|
/// Synthesizes the complete deterministic 256x256 RGBA8 procedural pixel-art texture atlas
/// (exact length `262144` bytes = 8x8 grid of 32x32 padded cells with 16x16 inner tiles).
pub fn synthesize_atlas_rgba() -> FixedArray[Byte] {
  let data : FixedArray[Byte] = FixedArray::make(ATLAS_BYTE_LEN, b'\x00')

  // v1 tiles 0..14
  paint_grass_top(data)
  paint_grass_side(data)
  paint_dirt(data, 2)
  paint_stone_base(data, 3, 0)
  paint_sand(data)
  paint_water(data)
  paint_wood_side(data, 6, 104.0, 74.0, 46.0, 0)
  paint_wood_top(data, 7, 84.0, 58.0, 36.0, 176.0, 140.0, 92.0, 0)
  paint_leaves(data, 8, 46.0, 118.0, 56.0, 42, 102, 48, 0)
  paint_marble(data, 9)
  paint_glass(data)
  paint_lantern(data)
  paint_tears_crystal(data)
  paint_bedrock(data)
  paint_marble_rune(data)

  // v2 block tiles 15..43
  paint_cobblestone(data)
  paint_planks(data, 16)
  paint_ore(
    data,
    17,
    [
      (3, 3, 0),
      (4, 3, 1),
      (4, 4, 0),
      (5, 4, 0),
      (10, 5, 0),
      (11, 5, 1),
      (11, 6, 0),
      (6, 10, 0),
      (7, 10, 1),
      (7, 11, 0),
      (8, 11, 0),
      (12, 12, 0),
    ],
    28,
    30,
    36,
    54,
    58,
    66,
    170,
  )
  paint_ore(
    data,
    18,
    [
      (3, 4, 0),
      (4, 4, 1),
      (5, 4, 0),
      (4, 5, 0),
      (10, 3, 0),
      (11, 4, 1),
      (10, 4, 0),
      (6, 9, 0),
      (7, 9, 1),
      (7, 10, 0),
      (11, 11, 1),
      (12, 11, 0),
    ],
    194,
    142,
    112,
    232,
    194,
    158,
    180,
  )
  paint_ore(
    data,
    19,
    [
      (3, 3, 1),
      (4, 4, 0),
      (5, 4, 1),
      (10, 4, 1),
      (11, 5, 0),
      (10, 5, 0),
      (5, 10, 0),
      (6, 10, 1),
      (7, 11, 0),
      (11, 11, 1),
      (12, 12, 0),
    ],
    144,
    178,
    224,
    220,
    240,
    255,
    190,
  )
  paint_crafting_table(data)
  paint_furnace(data)
  paint_chest(data)
  paint_torch(data)
  paint_doors(data)
  paint_snow(data)
  paint_wood_side(data, 33, 86.0, 94.0, 114.0, 330)
  paint_wood_top(data, 34, 66.0, 74.0, 92.0, 164.0, 172.0, 188.0, 340)
  paint_leaves(data, 35, 52.0, 104.0, 124.0, 42, 86, 104, 350)
  paint_sandstone(data)
  paint_starlight_sand(data)
  paint_cactus(data)
  paint_moonflower(data)
  paint_starroot(data)
  paint_glow_wool(data)

  // Reserved astral tiles 44..59 & crack overlays 60..63
  paint_fallback_reserved(data)
  paint_crack_decals(data)

  extrude_tile_gutters(data)
  data
}

///|
/// Extracts the raw 16x16 RGBA8 pixels (`1024` bytes) of `tile_id` (`0..63`, clamped)
/// from the centered region inside its padded 32x32 atlas cell.
pub fn tile_rgba(atlas : FixedArray[Byte], tile_id : Int32) -> FixedArray[Byte] {
  let out : FixedArray[Byte] = FixedArray::make(TILE_BYTE_LEN, b'\x00')
  if atlas.length() < ATLAS_BYTE_LEN {
    return out
  }
  let safe_id = clamp_int(tile_id, 0, TOTAL_TILES - 1)
  let tx = safe_id % TILES_PER_ROW * TILE_CELL + TILE_PAD
  let ty = safe_id / TILES_PER_ROW * TILE_CELL + TILE_PAD
  for y in 0..<TILE_SIZE {
    for x in 0..<TILE_SIZE {
      let src = ((ty + y) * ATLAS_SIZE + (tx + x)) * 4
      let dst = (y * TILE_SIZE + x) * 4
      out[dst] = atlas[src]
      out[dst + 1] = atlas[src + 1]
      out[dst + 2] = atlas[src + 2]
      out[dst + 3] = atlas[src + 3]
    }
  }
  out
}

///|
/// Extracts a 16x16 HUD/inventory icon (`1024` bytes), boosting Starlight Glass (tile 10)
/// minimum alpha to `130` for crisp UI legibility (matching `renderTileIconDataUrl`).
pub fn tile_icon_rgba(
  atlas : FixedArray[Byte],
  tile_id : Int32,
) -> FixedArray[Byte] {
  let safe_id = clamp_int(tile_id, 0, TOTAL_TILES - 1)
  let out = tile_rgba(atlas, safe_id)
  if safe_id == 10 {
    for i in 0..<(TILE_SIZE * TILE_SIZE) {
      let a_idx = i * 4 + 3
      if out[a_idx].to_int() < 130 {
        out[a_idx] = (130).to_byte()
      }
    }
  }
  out
}

///|
fn ascii_lower_code(c : Int32) -> Int32 {
  if c >= 65 && c <= 90 {
    c + 32
  } else {
    c
  }
}

///|
fn ascii_lower_contains(haystack : String, needle : String) -> Bool {
  let hlen = haystack.length()
  let nlen = needle.length()
  if nlen == 0 {
    return true
  }
  if nlen > hlen {
    return false
  }
  let limit = hlen - nlen
  for i in 0..<=limit {
    let mut matched = true
    for j in 0..<nlen {
      if ascii_lower_code(haystack[i + j].to_int()) !=
        ascii_lower_code(needle[j].to_int()) {
        matched = false
        break
      }
    }
    if matched {
      return true
    }
  }
  false
}

///|
fn ascii_lower_eq(a : String, b : String) -> Bool {
  if a.length() != b.length() {
    return false
  }
  for i in 0..<a.length() {
    if ascii_lower_code(a[i].to_int()) != ascii_lower_code(b[i].to_int()) {
      return false
    }
  }
  true
}

///|
fn set_sprite_px(
  buf : FixedArray[Byte],
  x : Int32,
  y : Int32,
  rgb : (Int32, Int32, Int32),
) -> Unit {
  if x < 0 || x >= TILE_SIZE || y < 0 || y >= TILE_SIZE {
    return
  }
  let idx = (y * TILE_SIZE + x) * 4
  buf[idx] = clamp_byte_i(rgb.0)
  buf[idx + 1] = clamp_byte_i(rgb.1)
  buf[idx + 2] = clamp_byte_i(rgb.2)
  buf[idx + 3] = b'\xFF'
}

///|
fn paint_item_shape(
  buf : FixedArray[Byte],
  rows : Array[String],
  palette : Array[(Int32, Int32, Int32)],
) -> Unit {
  for y, row in rows {
    for x in 0..<row.length() {
      let color = row[x].to_int() - '1'.to_int()
      if color >= 0 && color < palette.length() {
        set_sprite_px(buf, x + 2, y + 2, palette[color])
      }
    }
  }
}

///|
/// Synthesizes a procedural 16x16 RGBA8 sprite (`1024` bytes) for tools, materials, and food
/// (matching `drawCustomItemSprite` across wood/stone/moonsteel/silverfire tiers).
pub fn synthesize_item_sprite_rgba(item_id : String) -> FixedArray[Byte] {
  let buf : FixedArray[Byte] = FixedArray::make(TILE_BYTE_LEN, b'\x00')
  let handle = (145, 100, 59)
  let (c1, c2) = if ascii_lower_contains(item_id, "silverfire") {
    ((56, 232, 198), (158, 249, 255))
  } else if ascii_lower_contains(item_id, "moonsteel") {
    ((140, 184, 242), (220, 236, 255))
  } else if ascii_lower_contains(item_id, "iron") {
    ((196, 204, 214), (138, 146, 158))
  } else if ascii_lower_contains(item_id, "stone") {
    ((154, 163, 178), (103, 112, 128))
  } else {
    ((184, 135, 84), (138, 96, 54))
  }

  if ascii_lower_contains(item_id, "pickaxe") {
    for i in 0..<9 {
      set_sprite_px(buf, 3 + i, 12 - i, handle)
    }
    let head_primary : Array[(Int32, Int32)] = [
      (5, 2),
      (6, 2),
      (7, 2),
      (8, 2),
      (9, 2),
      (10, 3),
      (11, 3),
      (12, 4),
      (12, 5),
      (13, 6),
      (13, 7),
      (13, 8),
    ]
    for pt in head_primary {
      set_sprite_px(buf, pt.0, pt.1, c1)
    }
    let head_shade : Array[(Int32, Int32)] = [
      (6, 3),
      (7, 3),
      (8, 3),
      (9, 3),
      (10, 4),
      (11, 4),
      (11, 5),
      (12, 6),
      (12, 7),
    ]
    for pt in head_shade {
      set_sprite_px(buf, pt.0, pt.1, c2)
    }
  } else if ascii_lower_contains(item_id, "axe") {
    // Flared cutting edge, narrow eye, and short poll across the haft.
    paint_item_shape(
      buf,
      [
        ".....22.....",
        "....2211.3..",
        "...22111312.",
        "...21111112.",
        "...211133.2.",
        "...211.34...",
        "....2.34....",
        ".....34.....",
        "....34......",
        "...34.......",
        "..34........",
        ".34.........",
      ],
      [c1, c2, handle, (98, 67, 44)],
    )
  } else if ascii_lower_contains(item_id, "shovel") {
    // A pointed spade with a central ridge and a socket around the shaft.
    paint_item_shape(
      buf,
      [
        "...........2",
        "........2222",
        "......221112",
        "......211122",
        ".......112..",
        "......32....",
        ".....34.....",
        "....34......",
        "...34.......",
        "..34........",
        ".34.........",
        ".4..........",
      ],
      [c1, c2, handle, (98, 67, 44)],
    )
  } else if ascii_lower_contains(item_id, "sword") {
    for i in 0..<9 {
      set_sprite_px(buf, 6 + i, 9 - i, c1)
      if i < 8 {
        set_sprite_px(buf, 6 + i, 8 - i, c2)
      }
    }
    for pt in [(4, 9), (5, 10), (6, 11), (7, 12)] {
      set_sprite_px(buf, pt.0, pt.1, (220, 231, 245))
    }
    set_sprite_px(buf, 4, 11, handle)
    set_sprite_px(buf, 3, 12, handle)
    set_sprite_px(buf, 2, 13, c2)
  } else if ascii_lower_eq(item_id, "stick") {
    // A split length of wood with a pale cut tip and a knot in the grain.
    paint_item_shape(
      buf,
      [
        "..........33",
        ".........321",
        ".........21.",
        "........21..",
        "......221...",
        ".....321....",
        "....321.....",
        "....21......",
        "...21.......",
        "..321.......",
        ".321........",
        ".21.........",
      ],
      [(106, 67, 43), (177, 124, 72), (229, 180, 112)],
    )
  } else if ascii_lower_contains(item_id, "ingot") {
    let (light, face) = if ascii_lower_contains(item_id, "silverfire") {
      ((158, 249, 255), (56, 232, 198))
    } else if ascii_lower_contains(item_id, "moonsteel") {
      ((220, 236, 255), (156, 198, 255))
    } else {
      ((216, 223, 232), (155, 166, 184))
    }
    let end = (face.0 * 2 / 3, face.1 * 2 / 3, face.2 * 2 / 3)
    paint_item_shape(
      buf,
      [
        "",
        "",
        "........111.",
        "......111121",
        "....11112223",
        "..1111222233",
        ".11122223333",
        "12222233333.",
        "122233333...",
        ".333333.....",
        "..333.......",
      ],
      [light, face, end],
    )
  } else if ascii_lower_contains(item_id, "coal") {
    paint_item_shape(
      buf,
      [
        "",
        "......333...",
        "....332223..",
        "...32221223.",
        "...22121221.",
        "..322112111.",
        ".32211112211",
        ".22111222111",
        ".2111221111.",
        "..11111111..",
        "....1111....",
      ],
      [(38, 41, 52), (59, 69, 85), (108, 123, 141)],
    )
  } else if ascii_lower_eq(item_id, "moonberry") {
    paint_item_shape(
      buf,
      [
        "......1.....", "....111.1...", ".....111....", "...2232.....", "..2333224...",
        "..23224334..", "...22432334.", "..422223224.", ".432232444..", ".433224.....",
        "..444.......",
      ],
      [(94, 184, 119), (69, 167, 197), (159, 244, 229), (34, 69, 113)],
    )
  } else if ascii_lower_contains(item_id, "starroot") &&
    ascii_lower_contains(item_id, "baked") {
    // Split roasted skin exposes the golden flesh of the cooked root.
    paint_item_shape(
      buf,
      [
        "",
        "",
        ".......111..",
        ".....122231.",
        "....1244321.",
        "...12443421.",
        "..124434211.",
        ".124334211..",
        ".12334211...",
        ".122211.....",
        "..111.......",
      ],
      [(130, 73, 48), (187, 109, 59), (246, 170, 77), (255, 220, 142)],
    )
  } else if ascii_lower_contains(item_id, "starroot") &&
    ascii_lower_contains(item_id, "cutting") {
    // Young green sprout with two leaves and a pale violet root bulb for planting.
    paint_item_shape(
      buf,
      [
        "",
        "..11....23..",
        ".1231..2321.",
        "..12211221..",
        "....1221....",
        ".....12.....",
        ".....12.....",
        "....121.....",
        "....444.....",
        "...44344....",
        "....414.....",
        ".....4......",
      ],
      [(64, 138, 84), (124, 214, 128), (206, 250, 174), (196, 144, 224)],
    )
  } else if ascii_lower_contains(item_id, "starroot") {
    paint_item_shape(
      buf,
      [
        ".....11..1..", "......111...", "....12331...", "...1233224..", "...2332224..",
        "..2332224...", "..232224....", "..22244.....", ".2244.......", ".244........",
        "44..........",
      ],
      [(104, 143, 99), (190, 127, 214), (245, 195, 250), (108, 62, 148)],
    )
  } else if ascii_lower_contains(item_id, "mutton") {
    let meat = if ascii_lower_contains(item_id, "raw") {
      [(119, 51, 89), (219, 110, 145), (254, 169, 188), (248, 231, 211)]
    } else {
      [(105, 53, 62), (195, 113, 61), (238, 168, 96), (248, 231, 211)]
    }
    paint_item_shape(
      buf,
      [
        ".....111....", "...123321...", "..12332221..", "..122222221.", ".1223212221.",
        ".122222221..", "..1122221...", "...11144....", "....44......", "..444.......",
        "..44........",
      ],
      meat,
    )
  } else if ascii_lower_contains(item_id, "raw_") {
    if ascii_lower_contains(item_id, "moonsteel") {
      paint_item_shape(
        buf,
        [
          "......33....",
          ".....3322...",
          "...3.3222...",
          "..3232211.3.",
          "..3212211323",
          "..2212113221",
          ".31211232211",
          ".3221122211.",
          "..21122111..",
          "...111111...",
        ],
        [(77, 103, 149), (144, 184, 240), (219, 238, 255)],
      )
    } else {
      paint_item_shape(
        buf,
        [
          "",
          "....3332....",
          "...332221...",
          "...322211...",
          ".3321111332.",
          "332223332221",
          "322233222211",
          ".2113222111.",
          "..1122111...",
          "....1111....",
        ],
        [(127, 89, 76), (207, 154, 120), (246, 204, 162)],
      )
    }
  } else if ascii_lower_contains(item_id, "shard") {
    paint_item_shape(
      buf,
      [
        ".........3..",
        "........32..",
        ".......322..",
        "......33221.",
        ".....332211.",
        "....332221..",
        "...3322211..",
        "..3322211...",
        "..322211....",
        "..22211.....",
        "...211......",
      ],
      [(36, 146, 157), (56, 232, 198), (214, 255, 248)],
    )
  } else if ascii_lower_contains(item_id, "wisp") {
    paint_item_shape(
      buf,
      [
        "........2...",
        ".......232..",
        "....3...2...",
        "",
        "..2......3..",
        "......3.....",
        "....2322....",
        "...322123.2.",
        ".232132212..",
        "32212213221.",
        ".121221211.2",
      ],
      [(69, 132, 170), (110, 219, 219), (218, 255, 241)],
    )
  } else if ascii_lower_contains(item_id, "gel") {
    paint_item_shape(
      buf,
      [
        ".......3....",
        "......32....",
        "......321...",
        ".....3221...",
        "....322221..",
        "...34222221.",
        "..344322221.",
        "..343222221.",
        "..322222211.",
        ".32221121121",
        ".1111..1111.",
      ],
      [(89, 48, 155), (142, 81, 214), (195, 156, 242), (239, 220, 255)],
    )
  } else if ascii_lower_contains(item_id, "bone") {
    paint_item_shape(
      buf,
      [
        "........33..",
        ".......332..",
        ".......32233",
        ".......22221",
        "......32111.",
        ".....321....",
        "....321.....",
        ".33321......",
        "33221.......",
        ".22221......",
        "...321......",
        "...11.......",
      ],
      [(134, 143, 173), (208, 219, 235), (247, 242, 229)],
    )
  } else {
    for y in 4..<=11 {
      for x in 4..<=11 {
        set_sprite_px(
          buf,
          x,
          y,
          if (x + y) % 2 == 0 {
            (56, 189, 248)
          } else {
            (30, 50, 84)
          },
        )
      }
    }
  }
  buf
}

///|
/// Sample the top and two sides of a block into the same 16px slot as a tile.
fn block_thumbnail(
  atlas : FixedArray[Byte],
  face : BlockFaceMeta,
) -> FixedArray[Byte] {
  let icon = FixedArray::make(TILE_BYTE_LEN, b'\x00')
  for x in 0..<TILE_SIZE {
    let inset = if x < 8 { x } else { 15 - x }
    let side_y = 4 + inset / 2
    for y in ((7 - inset) / 2)..<(side_y + 9) {
      let (tile, u, v, light) = if y < side_y {
        // Invert the 2:1 diamond projection onto the top face.
        let u = clamp_int(x + 2 * y - 6, 0, 15)
        let v = clamp_int(8 + 2 * y - x, 0, 15)
        (face.top, u, v, 100)
      } else {
        let shade = if x < 8 { 90 } else { 70 }
        (face.side, x % 8 * 2, (y - side_y) * 15 / 8, shade)
      }
      let src = tile_pixel_index(tile, u, v)
      let dst = (y * TILE_SIZE + x) * 4
      for c in 0..<3 {
        icon[dst + c] = (atlas[src + c].to_int() * light / 100).to_byte()
      }
      icon[dst + 3] = atlas[src + 3]
    }
  }
  icon
}

///|
/// Sample the top and two half-height sides of a slab block into a 16px slot.
fn slab_thumbnail(
  atlas : FixedArray[Byte],
  face : BlockFaceMeta,
) -> FixedArray[Byte] {
  let icon = FixedArray::make(TILE_BYTE_LEN, b'\x00')
  for x in 0..<TILE_SIZE {
    let inset = if x < 8 { x } else { 15 - x }
    let side_y = 8 + inset / 2
    for y in (4 + (7 - inset) / 2)..<(side_y + 5) {
      let (tile, u, v, light) = if y < side_y {
        let ty = y - 4
        let u = clamp_int(x + 2 * ty - 6, 0, 15)
        let v = clamp_int(8 + 2 * ty - x, 0, 15)
        (face.top, u, v, 100)
      } else {
        let shade = if x < 8 { 90 } else { 70 }
        (face.side, x % 8 * 2, 8 + (y - side_y) * 7 / 4, shade)
      }
      let src = tile_pixel_index(tile, u, v)
      let dst = (y * TILE_SIZE + x) * 4
      for c in 0..<3 {
        icon[dst + c] = (atlas[src + c].to_int() * light / 100).to_byte()
      }
      icon[dst + 3] = atlas[src + 3]
    }
  }
  icon
}

///|
/// Pack the two 16px square door panels into one 8×16 inventory silhouette.
fn door_thumbnail(atlas : FixedArray[Byte]) -> FixedArray[Byte] {
  let icon = FixedArray::make(TILE_BYTE_LEN, b'\x00')
  for y in 0..<16 {
    let tile = if y < 8 { 31 } else { 30 }
    for x in 0..<8 {
      let src = tile_pixel_index(tile, x * 2, y % 8 * 2)
      let dst = (y * TILE_SIZE + x + 4) * 4
      for c in 0..<4 {
        icon[dst + c] = atlas[src + c]
      }
    }
  }
  icon
}

///|
fn lantern_thumbnail() -> FixedArray[Byte] {
  let icon = FixedArray::make(TILE_BYTE_LEN, b'\x00')
  paint_item_shape(
    icon,
    [
      ".....22.....",
      "....2..1....",
      ".....21.....",
      "...222111...",
      "..22222211..",
      "...233332...",
      "...234432...",
      "...244432...",
      "...234432...",
      "...233332...",
      "..22222211..",
      "...111111...",
    ],
    [(50, 70, 101), (112, 148, 176), (73, 207, 241), (223, 252, 255)],
  )
  icon
}

///|
/// Dispatches an inventory slot to a representative block view or a loose item sprite.
pub fn item_icon_rgba(
  atlas : FixedArray[Byte],
  block_id : Int32,
  tile_id : Int32,
  _is_tool : Bool,
  _is_food : Bool,
  item_id : String,
) -> FixedArray[Byte] {
  if block_id <= 0 {
    return synthesize_item_sprite_rgba(item_id)
  }
  let face = block_face_meta(block_id)
  let tile = if tile_id >= 0 {
    tile_id
  } else if block_id <= 31 {
    face.side
  } else {
    1
  }
  if atlas.length() >= ATLAS_BYTE_LEN {
    match block_id {
      // End grain on both logs and the glowing crown on the cactus.
      6 | 24 | 28 if tile == face.side => return block_thumbnail(atlas, face)
      14 if ascii_lower_eq(item_id, "moonwood_slab") &&
        (tile_id < 0 || tile == face.side) => return slab_thumbnail(atlas, face)
      18 if tile_id < 0 || tile == face.top =>
        return block_thumbnail(atlas, face)
      22 if tile_id < 0 || tile == face.bottom => return door_thumbnail(atlas)
      30 if ascii_lower_eq(item_id, "starroot_cutting") &&
        (tile_id < 0 || tile == face.side) =>
        return synthesize_item_sprite_rgba(item_id)
      8 if tile == face.top => return tile_icon_rgba(atlas, face.side) // Moon Marble rune
      10 if tile == face.side => return lantern_thumbnail()
      _ => ()
    }
  }
  tile_icon_rgba(atlas, tile)
}

///|
/// Computes a deterministic 32-bit FNV-1a checksum over the RGBA buffer.
pub fn atlas_checksum(atlas : FixedArray[Byte]) -> UInt32 {
  let mut h : UInt32 = 2166136261U
  for i in 0..<atlas.length() {
    h = (h ^ atlas[i].to_int().reinterpret_as_uint()) * 16777619U
  }
  h
}
