///|
/// SelûneCraft v2 Chunk Mesher (`SC2-011`, `SC2-013`).
/// Packed vertex stride: 11 floats per vertex:
/// [x, y, z, u, v, tile_id, face_shade, ao, emissive, block_light, sky_light]
/// where `block_light` and `sky_light` are in `0..15` (66 floats per quad).
/// Emits 4 render-pass buffers: `solid`, `water`, `glass`, and `cutout`
/// (leaves, cross-quad torches/flowers/crops, thin-box doors).
pub const VERTEX_FLOATS : Int32 = 11

///|
/// Texture atlas tile IDs (8x8 grid, `0..43`, keeping v1 `0..14` unchanged; cracks `60..63`).
pub const TILE_GRASS_TOP : Double = 0.0

///|
pub const TILE_GRASS_SIDE : Double = 1.0

///|
pub const TILE_DIRT : Double = 2.0

///|
pub const TILE_STONE : Double = 3.0

///|
pub const TILE_SAND : Double = 4.0

///|
pub const TILE_WATER : Double = 5.0

///|
pub const TILE_WOOD_SIDE : Double = 6.0

///|
pub const TILE_WOOD_TOP : Double = 7.0

///|
pub const TILE_LEAVES : Double = 8.0

///|
pub const TILE_MARBLE : Double = 9.0

///|
pub const TILE_GLASS : Double = 10.0

///|
pub const TILE_LANTERN : Double = 11.0

///|
pub const TILE_TEARS_CRYSTAL : Double = 12.0

///|
pub const TILE_BEDROCK : Double = 13.0

///|
pub const TILE_MARBLE_RUNE : Double = 14.0

///|
pub const TILE_COBBLESTONE : Double = 15.0

///|
pub const TILE_PLANKS : Double = 16.0

///|
pub const TILE_COAL_ORE : Double = 17.0

///|
pub const TILE_IRON_ORE : Double = 18.0

///|
pub const TILE_MOONSTEEL_ORE : Double = 19.0

///|
pub const TILE_CRAFT_TOP : Double = 20.0

///|
pub const TILE_CRAFT_SIDE : Double = 21.0

///|
pub const TILE_FURNACE_IDLE : Double = 22.0

///|
pub const TILE_FURNACE_LIT : Double = 23.0

///|
pub const TILE_FURNACE_SIDE : Double = 24.0

///|
pub const TILE_FURNACE_TOP : Double = 25.0

///|
pub const TILE_CHEST_FRONT : Double = 26.0

///|
pub const TILE_CHEST_SIDE : Double = 27.0

///|
pub const TILE_CHEST_TOP : Double = 28.0

///|
pub const TILE_TORCH : Double = 29.0

///|
pub const TILE_DOOR_LOWER : Double = 30.0

///|
pub const TILE_DOOR_UPPER : Double = 31.0

///|
pub const TILE_SNOW : Double = 32.0

///|
pub const TILE_SILVERPINE_SIDE : Double = 33.0

///|
pub const TILE_SILVERPINE_TOP : Double = 34.0

///|
pub const TILE_SILVERPINE_LEAVES : Double = 35.0

///|
pub const TILE_SANDSTONE_TOP : Double = 36.0

///|
pub const TILE_SANDSTONE_SIDE : Double = 37.0

///|
pub const TILE_STARLIGHT_SAND : Double = 38.0

///|
pub const TILE_CACTUS_SIDE : Double = 39.0

///|
pub const TILE_CACTUS_TOP : Double = 40.0

///|
pub const TILE_MOONFLOWER : Double = 41.0

///|
pub const TILE_STARROOT : Double = 42.0

///|
pub const TILE_GLOW_WOOL : Double = 43.0

///|
const FACE_TOP : Int32 = 0 // +Y

///|
const FACE_BOTTOM : Int32 = 1 // -Y

///|
const FACE_EAST : Int32 = 2 // +X

///|
const FACE_WEST : Int32 = 3 // -X

///|
const FACE_SOUTH : Int32 = 4 // +Z

///|
const FACE_NORTH : Int32 = 5 // -Z

///|
/// Packed mesh buffers for one 16x48x16 chunk (solid, water, glass, and alpha-tested cutout passes).
pub(all) struct ChunkMesh {
  cx : Int32
  cz : Int32
  solid : Array[Double]
  water : Array[Double]
  glass : Array[Double]
  cutout : Array[Double]
  glass_quads : Int32
  cutout_quads : Int32
  quad_count : Int32
}

///|
/// Converts facing `0..3` to front face index (`0=South +Z, 1=West -X, 2=North -Z, 3=East +X`).
fn facing_to_face(facing : Int32) -> Int32 {
  match facing & 3 {
    0 => FACE_SOUTH
    1 => FACE_WEST
    2 => FACE_NORTH
    _ => FACE_EAST
  }
}

///|
/// Maps `(block_id, face_dir)` (and metadata for furnace/chest/door) to atlas tile ID (`0..43`).
pub fn block_face_tile(
  world : @world.World,
  x : Int32,
  y : Int32,
  z : Int32,
  block_id : Int32,
  face : Int32,
) -> Double {
  match block_id {
    1 =>
      if face == FACE_TOP {
        TILE_GRASS_TOP
      } else if face == FACE_BOTTOM {
        TILE_DIRT
      } else {
        TILE_GRASS_SIDE
      }
    2 => TILE_DIRT
    3 => TILE_STONE
    4 => TILE_SAND
    5 => TILE_WATER
    6 =>
      if face == FACE_TOP || face == FACE_BOTTOM {
        TILE_WOOD_TOP
      } else {
        TILE_WOOD_SIDE
      }
    7 => TILE_LEAVES
    8 =>
      if face != FACE_TOP && face != FACE_BOTTOM {
        let near_emissive = @world.block_is_emissive(
            world.get_block(x, y + 1, z),
          ) ||
          @world.block_is_emissive(world.get_block(x, y - 1, z)) ||
          @world.block_is_emissive(world.get_block(x + 1, y, z)) ||
          @world.block_is_emissive(world.get_block(x - 1, y, z)) ||
          @world.block_is_emissive(world.get_block(x, y, z + 1)) ||
          @world.block_is_emissive(world.get_block(x, y, z - 1))
        if near_emissive {
          TILE_MARBLE_RUNE
        } else {
          TILE_MARBLE
        }
      } else {
        TILE_MARBLE
      }
    9 => TILE_GLASS
    10 => TILE_LANTERN
    11 => TILE_TEARS_CRYSTAL
    12 => TILE_BEDROCK
    13 => TILE_COBBLESTONE
    14 => TILE_PLANKS
    15 => TILE_COAL_ORE
    16 => TILE_IRON_ORE
    17 => TILE_MOONSTEEL_ORE
    18 =>
      if face == FACE_TOP {
        TILE_CRAFT_TOP
      } else if face == FACE_BOTTOM {
        TILE_PLANKS
      } else {
        TILE_CRAFT_SIDE
      }
    19 => {
      let meta = world.get_meta(x, y, z)
      let front = facing_to_face((meta >> 4) & 3)
      if face == FACE_TOP || face == FACE_BOTTOM {
        TILE_FURNACE_TOP
      } else if face == front {
        if (meta & 1) != 0 {
          TILE_FURNACE_LIT
        } else {
          TILE_FURNACE_IDLE
        }
      } else {
        TILE_FURNACE_SIDE
      }
    }
    20 => {
      let meta = world.get_meta(x, y, z)
      let front = facing_to_face((meta >> 4) & 3)
      if face == FACE_TOP || face == FACE_BOTTOM {
        TILE_CHEST_TOP
      } else if face == front {
        TILE_CHEST_FRONT
      } else {
        TILE_CHEST_SIDE
      }
    }
    21 => TILE_TORCH
    22 =>
      if (world.get_meta(x, y, z) & 2) != 0 {
        TILE_DOOR_UPPER
      } else {
        TILE_DOOR_LOWER
      }
    23 => TILE_SNOW
    24 =>
      if face == FACE_TOP || face == FACE_BOTTOM {
        TILE_SILVERPINE_TOP
      } else {
        TILE_SILVERPINE_SIDE
      }
    25 => TILE_SILVERPINE_LEAVES
    26 =>
      if face == FACE_TOP || face == FACE_BOTTOM {
        TILE_SANDSTONE_TOP
      } else {
        TILE_SANDSTONE_SIDE
      }
    27 => TILE_STARLIGHT_SAND
    28 =>
      if face == FACE_TOP || face == FACE_BOTTOM {
        TILE_CACTUS_TOP
      } else {
        TILE_CACTUS_SIDE
      }
    29 => TILE_MOONFLOWER
    30 => TILE_STARROOT
    31 => TILE_GLOW_WOOL
    _ => TILE_STONE
  }
}

///|
/// Minecraft 4-corner smooth ambient occlusion lookup table.
pub fn vertex_ao(side1 : Bool, side2 : Bool, corner : Bool) -> Double {
  if side1 && side2 {
    0.45
  } else {
    let occ = (if side1 { 1 } else { 0 }) +
      (if side2 { 1 } else { 0 }) +
      (if corner { 1 } else { 0 })
    match 3 - occ {
      3 => 1.0
      2 => 0.82
      1 => 0.65
      _ => 0.45
    }
  }
}

///|
fn push_vertex(
  buf : Array[Double],
  x : Double,
  y : Double,
  z : Double,
  u : Double,
  v : Double,
  tile : Double,
  shade : Double,
  ao : Double,
  emissive : Double,
  block_light : Double,
  sky_light : Double,
) -> Unit {
  buf.push(x)
  buf.push(y)
  buf.push(z)
  buf.push(u)
  buf.push(v)
  buf.push(tile)
  buf.push(shade)
  buf.push(ao)
  buf.push(emissive)
  buf.push(block_light)
  buf.push(sky_light)
}

///|
/// Emits 2 CCW triangles (6 vertices = 66 floats) for a quad `(0,1,2,3)` with
/// diagonal flip when `ao0 + ao2 < ao1 + ao3`.
fn emit_quad(
  buf : Array[Double],
  x0 : Double,
  y0 : Double,
  z0 : Double,
  u0 : Double,
  v0 : Double,
  ao0 : Double,
  x1 : Double,
  y1 : Double,
  z1 : Double,
  u1 : Double,
  v1 : Double,
  ao1 : Double,
  x2 : Double,
  y2 : Double,
  z2 : Double,
  u2 : Double,
  v2 : Double,
  ao2 : Double,
  x3 : Double,
  y3 : Double,
  z3 : Double,
  u3 : Double,
  v3 : Double,
  ao3 : Double,
  tile : Double,
  shade : Double,
  emissive : Double,
  block_light : Double,
  sky_light : Double,
) -> Unit {
  if ao0 + ao2 < ao1 + ao3 {
    push_vertex(
      buf, x1, y1, z1, u1, v1, tile, shade, ao1, emissive, block_light, sky_light,
    )
    push_vertex(
      buf, x2, y2, z2, u2, v2, tile, shade, ao2, emissive, block_light, sky_light,
    )
    push_vertex(
      buf, x3, y3, z3, u3, v3, tile, shade, ao3, emissive, block_light, sky_light,
    )
    push_vertex(
      buf, x1, y1, z1, u1, v1, tile, shade, ao1, emissive, block_light, sky_light,
    )
    push_vertex(
      buf, x3, y3, z3, u3, v3, tile, shade, ao3, emissive, block_light, sky_light,
    )
    push_vertex(
      buf, x0, y0, z0, u0, v0, tile, shade, ao0, emissive, block_light, sky_light,
    )
  } else {
    push_vertex(
      buf, x0, y0, z0, u0, v0, tile, shade, ao0, emissive, block_light, sky_light,
    )
    push_vertex(
      buf, x1, y1, z1, u1, v1, tile, shade, ao1, emissive, block_light, sky_light,
    )
    push_vertex(
      buf, x2, y2, z2, u2, v2, tile, shade, ao2, emissive, block_light, sky_light,
    )
    push_vertex(
      buf, x0, y0, z0, u0, v0, tile, shade, ao0, emissive, block_light, sky_light,
    )
    push_vertex(
      buf, x2, y2, z2, u2, v2, tile, shade, ao2, emissive, block_light, sky_light,
    )
    push_vertex(
      buf, x3, y3, z3, u3, v3, tile, shade, ao3, emissive, block_light, sky_light,
    )
  }
}

///|
/// Emits 2 intersecting diagonal double-sided quads (4 quads total) for torches, flowers & crops.
fn emit_cross_quad(
  buf : Array[Double],
  fx : Double,
  fy : Double,
  fz : Double,
  tile : Double,
  em : Double,
  bl : Double,
  sl : Double,
) -> Int32 {
  let pad = 0.15
  let x0 = fx + pad
  let x1 = fx + 1.0 - pad
  let z0 = fz + pad
  let z1 = fz + 1.0 - pad
  let y0 = fy
  let y1 = fy + 0.92
  // Diagonal A front + back
  emit_quad(
    buf, x0, y0, z0, 0.0, 1.0, 1.0, x1, y0, z1, 1.0, 1.0, 1.0, x1, y1, z1, 1.0, 0.0,
    1.0, x0, y1, z0, 0.0, 0.0, 1.0, tile, 0.95, em, bl, sl,
  )
  emit_quad(
    buf, x1, y0, z1, 0.0, 1.0, 1.0, x0, y0, z0, 1.0, 1.0, 1.0, x0, y1, z0, 1.0, 0.0,
    1.0, x1, y1, z1, 0.0, 0.0, 1.0, tile, 0.95, em, bl, sl,
  )
  // Diagonal B front + back
  emit_quad(
    buf, x0, y0, z1, 0.0, 1.0, 1.0, x1, y0, z0, 1.0, 1.0, 1.0, x1, y1, z0, 1.0, 0.0,
    1.0, x0, y1, z1, 0.0, 0.0, 1.0, tile, 0.88, em, bl, sl,
  )
  emit_quad(
    buf, x1, y0, z0, 0.0, 1.0, 1.0, x0, y0, z1, 1.0, 1.0, 1.0, x0, y1, z1, 1.0, 0.0,
    1.0, x1, y1, z0, 0.0, 0.0, 1.0, tile, 0.88, em, bl, sl,
  )
  4
}

///|
/// Lean a wall torch out from its support, starting its shaft at the wall.
fn lean_wall_torch(
  buf : Array[Double],
  start : Int32,
  dx : Int32,
  dz : Int32,
) -> Unit {
  for i = start; i < buf.length(); i = i + VERTEX_FLOATS {
    let v = buf[i + 4]
    let shift = 0.15 + v * 0.33
    buf[i] = buf[i] + dx.to_double() * shift
    buf[i + 1] = buf[i + 1] + v * 0.25
    buf[i + 2] = buf[i + 2] + dz.to_double() * shift
  }
}

///|
/// Emits a 6-faced thin-box (thickness `0.1875`) for a Moonwood Door half,
/// swinging 90 degrees around its hinge edge when open (`meta & 1 != 0`).
fn emit_thin_box(
  buf : Array[Double],
  fx : Double,
  fy : Double,
  fz : Double,
  meta : Int32,
  tile : Double,
  bl : Double,
  sl : Double,
) -> Int32 {
  let thick = 0.1875
  let base_facing = (meta >> 4) & 3
  let is_open = (meta & 1) != 0
  let eff = if is_open { (base_facing + 1) & 3 } else { base_facing }
  let (x0, x1, z0, z1) = match eff {
    0 => (fx, fx + 1.0, fz, fz + thick) // North/South slab at z0
    1 => (fx + 1.0 - thick, fx + 1.0, fz, fz + 1.0) // East slab
    2 => (fx, fx + 1.0, fz + 1.0 - thick, fz + 1.0) // South slab
    _ => (fx, fx + thick, fz, fz + 1.0) // West slab
  }
  let y0 = fy
  let y1 = fy + 1.0
  // +Y Top
  emit_quad(
    buf, x0, y1, z1, 0.0, 1.0, 1.0, x1, y1, z1, 1.0, 1.0, 1.0, x1, y1, z0, 1.0, 0.0,
    1.0, x0, y1, z0, 0.0, 0.0, 1.0, tile, 1.0, 0.0, bl, sl,
  )
  // -Y Bottom
  emit_quad(
    buf, x0, y0, z0, 0.0, 0.0, 1.0, x1, y0, z0, 1.0, 0.0, 1.0, x1, y0, z1, 1.0, 1.0,
    1.0, x0, y0, z1, 0.0, 1.0, 1.0, tile, 0.55, 0.0, bl, sl,
  )
  // +X East
  emit_quad(
    buf, x1, y0, z1, 0.0, 1.0, 1.0, x1, y0, z0, 1.0, 1.0, 1.0, x1, y1, z0, 1.0, 0.0,
    1.0, x1, y1, z1, 0.0, 0.0, 1.0, tile, 0.85, 0.0, bl, sl,
  )
  // -X West
  emit_quad(
    buf, x0, y0, z0, 0.0, 1.0, 1.0, x0, y0, z1, 1.0, 1.0, 1.0, x0, y1, z1, 1.0, 0.0,
    1.0, x0, y1, z0, 0.0, 0.0, 1.0, tile, 0.85, 0.0, bl, sl,
  )
  // +Z South
  emit_quad(
    buf, x0, y0, z1, 0.0, 1.0, 1.0, x1, y0, z1, 1.0, 1.0, 1.0, x1, y1, z1, 1.0, 0.0,
    1.0, x0, y1, z1, 0.0, 0.0, 1.0, tile, 0.75, 0.0, bl, sl,
  )
  // -Z North
  emit_quad(
    buf, x1, y0, z0, 0.0, 1.0, 1.0, x0, y0, z0, 1.0, 1.0, 1.0, x0, y1, z0, 1.0, 0.0,
    1.0, x1, y1, z0, 0.0, 0.0, 1.0, tile, 0.75, 0.0, bl, sl,
  )
  6
}

///|
/// Emits a 6-faced half-height Moonwood slab (`SCG-019`):
/// `meta & 3 == 2` is upper half `[fy + 0.5, fy + 1.0]`, otherwise lower half `[fy, fy + 0.5]`.
fn emit_half_block(
  buf : Array[Double],
  fx : Double,
  fy : Double,
  fz : Double,
  meta : Int32,
  tile : Double,
  bl : Double,
  sl : Double,
) -> Int32 {
  let x0 = fx
  let x1 = fx + 1.0
  let z0 = fz
  let z1 = fz + 1.0
  let (y0, y1) = if (meta & 3) == 2 {
    (fy + 0.5, fy + 1.0)
  } else {
    (fy, fy + 0.5)
  }
  emit_quad(
    buf, x0, y1, z1, 0.0, 1.0, 1.0, x1, y1, z1, 1.0, 1.0, 1.0, x1, y1, z0, 1.0, 0.0,
    1.0, x0, y1, z0, 0.0, 0.0, 1.0, tile, 1.0, 0.0, bl, sl,
  )
  emit_quad(
    buf, x0, y0, z0, 0.0, 0.0, 1.0, x1, y0, z0, 1.0, 0.0, 1.0, x1, y0, z1, 1.0, 1.0,
    1.0, x0, y0, z1, 0.0, 1.0, 1.0, tile, 0.55, 0.0, bl, sl,
  )
  emit_quad(
    buf, x1, y0, z1, 0.0, 1.0, 1.0, x1, y0, z0, 1.0, 1.0, 1.0, x1, y1, z0, 1.0, 0.5,
    1.0, x1, y1, z1, 0.0, 0.5, 1.0, tile, 0.85, 0.0, bl, sl,
  )
  emit_quad(
    buf, x0, y0, z0, 0.0, 1.0, 1.0, x0, y0, z1, 1.0, 1.0, 1.0, x0, y1, z1, 1.0, 0.5,
    1.0, x0, y1, z0, 0.0, 0.5, 1.0, tile, 0.85, 0.0, bl, sl,
  )
  emit_quad(
    buf, x0, y0, z1, 0.0, 1.0, 1.0, x1, y0, z1, 1.0, 1.0, 1.0, x1, y1, z1, 1.0, 0.5,
    1.0, x0, y1, z1, 0.0, 0.5, 1.0, tile, 0.75, 0.0, bl, sl,
  )
  emit_quad(
    buf, x1, y0, z0, 0.0, 1.0, 1.0, x0, y0, z0, 1.0, 1.0, 1.0, x0, y1, z0, 1.0, 0.5,
    1.0, x1, y1, z0, 0.0, 0.5, 1.0, tile, 0.75, 0.0, bl, sl,
  )
  6
}

///|
fn get_block_fast(
  world : @world.World,
  blocks : FixedArray[Byte],
  base_x : Int32,
  base_z : Int32,
  x : Int32,
  y : Int32,
  z : Int32,
) -> Int32 {
  let lx = x - base_x
  let lz = z - base_z
  if lx >= 0 && lx < 16 && lz >= 0 && lz < 16 && y >= 0 && y < 48 {
    blocks[(y << 8) | (lz << 4) | lx].to_int()
  } else {
    world.get_block(x, y, z)
  }
}

///|
fn block_face_tile_fast(
  world : @world.World,
  blocks : FixedArray[Byte],
  base_x : Int32,
  base_z : Int32,
  x : Int32,
  y : Int32,
  z : Int32,
  block_id : Int32,
  meta : Int32,
  face : Int32,
) -> Double {
  match block_id {
    1 =>
      if face == FACE_TOP {
        TILE_GRASS_TOP
      } else if face == FACE_BOTTOM {
        TILE_DIRT
      } else {
        TILE_GRASS_SIDE
      }
    2 => TILE_DIRT
    3 => TILE_STONE
    4 => TILE_SAND
    5 => TILE_WATER
    6 =>
      if face == FACE_TOP || face == FACE_BOTTOM {
        TILE_WOOD_TOP
      } else {
        TILE_WOOD_SIDE
      }
    7 => TILE_LEAVES
    8 =>
      if face != FACE_TOP && face != FACE_BOTTOM {
        let near_emissive = @world.block_is_emissive(
            get_block_fast(world, blocks, base_x, base_z, x, y + 1, z),
          ) ||
          @world.block_is_emissive(
            get_block_fast(world, blocks, base_x, base_z, x, y - 1, z),
          ) ||
          @world.block_is_emissive(
            get_block_fast(world, blocks, base_x, base_z, x + 1, y, z),
          ) ||
          @world.block_is_emissive(
            get_block_fast(world, blocks, base_x, base_z, x - 1, y, z),
          ) ||
          @world.block_is_emissive(
            get_block_fast(world, blocks, base_x, base_z, x, y, z + 1),
          ) ||
          @world.block_is_emissive(
            get_block_fast(world, blocks, base_x, base_z, x, y, z - 1),
          )
        if near_emissive {
          TILE_MARBLE_RUNE
        } else {
          TILE_MARBLE
        }
      } else {
        TILE_MARBLE
      }
    9 => TILE_GLASS
    10 => TILE_LANTERN
    11 => TILE_TEARS_CRYSTAL
    12 => TILE_BEDROCK
    13 => TILE_COBBLESTONE
    14 => TILE_PLANKS
    15 => TILE_COAL_ORE
    16 => TILE_IRON_ORE
    17 => TILE_MOONSTEEL_ORE
    18 =>
      if face == FACE_TOP {
        TILE_CRAFT_TOP
      } else if face == FACE_BOTTOM {
        TILE_PLANKS
      } else {
        TILE_CRAFT_SIDE
      }
    19 => {
      let front = facing_to_face((meta >> 4) & 3)
      if face == FACE_TOP || face == FACE_BOTTOM {
        TILE_FURNACE_TOP
      } else if face == front {
        if (meta & 1) != 0 {
          TILE_FURNACE_LIT
        } else {
          TILE_FURNACE_IDLE
        }
      } else {
        TILE_FURNACE_SIDE
      }
    }
    20 => {
      let front = facing_to_face((meta >> 4) & 3)
      if face == FACE_TOP || face == FACE_BOTTOM {
        TILE_CHEST_TOP
      } else if face == front {
        TILE_CHEST_FRONT
      } else {
        TILE_CHEST_SIDE
      }
    }
    21 => TILE_TORCH
    22 => if (meta & 2) != 0 { TILE_DOOR_UPPER } else { TILE_DOOR_LOWER }
    23 => TILE_SNOW
    24 =>
      if face == FACE_TOP || face == FACE_BOTTOM {
        TILE_SILVERPINE_TOP
      } else {
        TILE_SILVERPINE_SIDE
      }
    25 => TILE_SILVERPINE_LEAVES
    26 =>
      if face == FACE_TOP || face == FACE_BOTTOM {
        TILE_SANDSTONE_TOP
      } else {
        TILE_SANDSTONE_SIDE
      }
    27 => TILE_STARLIGHT_SAND
    28 =>
      if face == FACE_TOP || face == FACE_BOTTOM {
        TILE_CACTUS_TOP
      } else {
        TILE_CACTUS_SIDE
      }
    29 => TILE_MOONFLOWER
    30 => TILE_STARROOT
    31 => TILE_GLOW_WOOL
    _ => TILE_STONE
  }
}

///|
fn is_ao_occluder_fast(
  world : @world.World,
  blocks : FixedArray[Byte],
  base_x : Int32,
  base_z : Int32,
  x : Int32,
  y : Int32,
  z : Int32,
) -> Bool {
  @world.block_is_opaque(get_block_fast(world, blocks, base_x, base_z, x, y, z))
}

///|
fn eval_corner_ao(
  s1 : Bool,
  s2 : Bool,
  world : @world.World,
  blocks : FixedArray[Byte],
  base_x : Int32,
  base_z : Int32,
  cx : Int32,
  cy : Int32,
  cz : Int32,
) -> Double {
  if s1 && s2 {
    0.45
  } else {
    let c = is_ao_occluder_fast(world, blocks, base_x, base_z, cx, cy, cz)
    let occ = (if s1 { 1 } else { 0 }) +
      (if s2 { 1 } else { 0 }) +
      (if c { 1 } else { 0 })
    match occ {
      0 => 1.0
      1 => 0.82
      2 => 0.65
      _ => 0.45
    }
  }
}

///|
fn sample_face_lights_packed(
  world : @world.World,
  lights : FixedArray[Byte],
  lx : Int32,
  ly : Int32,
  lz : Int32,
  wx : Int32,
  wz : Int32,
  nx : Int32,
  ny : Int32,
  nz : Int32,
  is_opaque : Bool,
  em_level : Int32,
  self_light : Int32,
) -> Int32 {
  let nlx = lx + nx
  let nly = ly + ny
  let nlz = lz + nz
  let nb_byte = if nlx >= 0 && nlx < 16 && nlz >= 0 && nlz < 16 {
    if nly >= 0 && nly < 48 {
      lights[(nly << 8) | (nlz << 4) | nlx].to_int()
    } else {
      0xF0
    }
  } else {
    world.get_light_byte(wx + nx, nly, wz + nz)
  }
  let nb_b = nb_byte & 0x0F
  let bl = if em_level > 0 {
    em_level
  } else if !is_opaque {
    let self_b = self_light & 0x0F
    if self_b > nb_b { self_b } else { nb_b }
  } else {
    nb_b
  }
  let nb_s = (nb_byte >> 4) & 0x0F
  let sl = if !is_opaque {
    let self_s = (self_light >> 4) & 0x0F
    if self_s > nb_s { self_s } else { nb_s }
  } else {
    nb_s
  }
  (sl << 4) | bl
}

///|
fn should_emit_face_fast(
  world : @world.World,
  blocks : FixedArray[Byte],
  metas : FixedArray[Byte],
  block_id : Int32,
  lx : Int32,
  ly : Int32,
  lz : Int32,
  wx : Int32,
  wz : Int32,
  dx : Int32,
  dy : Int32,
  dz : Int32,
) -> Bool {
  let nlx = lx + dx
  let nly = ly + dy
  let nlz = lz + dz
  if nlx >= 0 && nlx < 16 && nlz >= 0 && nlz < 16 {
    if nly < 0 || nly >= 48 {
      return should_emit_face(block_id, @world.BLOCK_AIR)
    }
    let nidx = (nly << 8) | (nlz << 4) | nlx
    let nb_id = blocks[nidx].to_int()
    if nb_id == @world.BLOCK_PLANKS &&
      @world.is_half_block(nb_id, metas[nidx].to_int()) {
      return true
    }
    should_emit_face(block_id, nb_id)
  } else {
    let nb_id = world.get_block(wx + dx, nly, wz + dz)
    if nb_id == @world.BLOCK_PLANKS &&
      @world.is_half_block(nb_id, world.get_meta(wx + dx, nly, wz + dz)) {
      return true
    }
    should_emit_face(block_id, nb_id)
  }
}

///|
fn should_emit_face(block_id : Int32, nb_id : Int32) -> Bool {
  if block_id == @world.BLOCK_WATER {
    nb_id == @world.BLOCK_AIR || @world.block_is_cross_quad(nb_id)
  } else if block_id == @world.BLOCK_GLASS {
    nb_id != @world.BLOCK_GLASS
  } else if block_id == @world.BLOCK_LEAVES ||
    block_id == @world.BLOCK_SILVERPINE_LEAVES {
    nb_id != block_id && !@world.block_is_opaque(nb_id)
  } else {
    !@world.block_is_opaque(nb_id)
  }
}

///|
/// Generates packed `solid`, `water`, `glass`, and `cutout` triangle meshes
/// (stride 11 floats/vertex = 66 floats/quad) for chunk `chunk_idx`.
pub fn mesh_chunk(world : @world.World, chunk_idx : Int32) -> ChunkMesh {
  if chunk_idx < 0 || chunk_idx >= world.chunks.length() {
    return {
      cx: 0,
      cz: 0,
      solid: [],
      water: [],
      glass: [],
      cutout: [],
      glass_quads: 0,
      cutout_quads: 0,
      quad_count: 0,
    }
  }
  let chunk = world.chunks[chunk_idx]
  let blocks = chunk.blocks
  let metas = chunk.meta
  let lights = chunk.light
  let cx = chunk.cx
  let cz = chunk.cz
  let base_x = cx << 4
  let base_z = cz << 4
  let solid : Array[Double] = Array(capacity=32768)
  let water : Array[Double] = Array(capacity=2048)
  let glass : Array[Double] = Array(capacity=256)
  let cutout : Array[Double] = Array(capacity=4096)
  let mut glass_quads = 0
  let mut cutout_quads = 0
  let mut quads = 0

  for ly = 0; ly < @world.CHUNK_H; ly = ly + 1 {
    let y_off = ly << 8
    let fy = ly.to_double()
    for lz = 0; lz < @world.CHUNK_D; lz = lz + 1 {
      let yz_off = y_off | (lz << 4)
      let wz = base_z + lz
      let fz = wz.to_double()
      let fz1 = fz + 1.0
      for lx = 0; lx < @world.CHUNK_W; lx = lx + 1 {
        let lidx = yz_off | lx
        let id = blocks[lidx].to_int()
        if id == @world.BLOCK_AIR {
          continue
        }
        let wx = base_x + lx
        let meta = metas[lidx].to_int()
        let self_light = lights[lidx].to_int()
        let em_level = @world.block_emission_with_meta(id, meta)
        let is_em = em_level > 0
        let em = if is_em { 1.0 } else { 0.0 }
        let fx = wx.to_double()

        // Cross-quad cutout geometry (Torch, Moonflower, Starroot)
        if @world.block_is_cross_quad(id) {
          let tile = block_face_tile_fast(
            world, blocks, base_x, base_z, wx, ly, wz, id, meta, FACE_SOUTH,
          )
          let bl = if is_em {
            em_level.to_double()
          } else {
            (self_light & 0x0F).to_double()
          }
          let sl = ((self_light >> 4) & 0x0F).to_double()
          let start = cutout.length()
          let emitted = emit_cross_quad(cutout, fx, fy, fz, tile, em, bl, sl)
          if id == @world.BLOCK_TORCH {
            match @world.torch_support_offset(meta) {
              Some((dx, 0, dz)) => lean_wall_torch(cutout, start, dx, dz)
              _ => ()
            }
          }
          cutout_quads = cutout_quads + emitted
          quads = quads + emitted
          continue
        }

        // Thin-box cutout geometry (Moonwood Door)
        if id == @world.BLOCK_DOOR {
          let tile = block_face_tile_fast(
            world, blocks, base_x, base_z, wx, ly, wz, id, meta, FACE_SOUTH,
          )
          let bl = (self_light & 0x0F).to_double()
          let sl = ((self_light >> 4) & 0x0F).to_double()
          let emitted = emit_thin_box(cutout, fx, fy, fz, meta, tile, bl, sl)
          cutout_quads = cutout_quads + emitted
          quads = quads + emitted
          continue
        }

        // Half-height solid geometry (Moonwood Half Block, `SCG-019`)
        if id == @world.BLOCK_PLANKS && @world.is_half_block(id, meta) {
          let tile = TILE_PLANKS
          let bl = (self_light & 0x0F).to_double()
          let sl = ((self_light >> 4) & 0x0F).to_double()
          let emitted = emit_half_block(solid, fx, fy, fz, meta, tile, bl, sl)
          quads = quads + emitted
          continue
        }

        let is_water = id == @world.BLOCK_WATER
        let is_glass = id == @world.BLOCK_GLASS
        let is_cutout = @world.block_is_cutout(id)
        let is_opaque = @world.block_is_opaque(id)
        let skip_ao = is_water || is_em
        let buf = if is_water {
          water
        } else if is_glass {
          glass
        } else if is_cutout {
          cutout
        } else {
          solid
        }
        let fx1 = fx + 1.0
        // Flowing water surface height descends smoothly with flow level nibble (0..7).
        let fy1 = if is_water &&
          (ly + 1 >= @world.CHUNK_H ||
            blocks[lidx + 256].to_int() != @world.BLOCK_WATER) {
          let lv = meta & 7
          let h = 0.88 - lv.to_double() * 0.10
          fy + (if h < 0.15 { 0.15 } else { h })
        } else {
          fy + 1.0
        }

        // +Y Top face
        if should_emit_face_fast(
            world, blocks, metas, id, lx, ly, lz, wx, wz, 0, 1, 0,
          ) {
          let tile = block_face_tile_fast(
            world, blocks, base_x, base_z, wx, ly, wz, id, meta, FACE_TOP,
          )
          let lp = sample_face_lights_packed(
            world, lights, lx, ly, lz, wx, wz, 0, 1, 0, is_opaque, em_level, self_light,
          )
          let bl = (lp & 0x0F).to_double()
          let sl = ((lp >> 4) & 0x0F).to_double()
          let mut ao0 = 1.0
          let mut ao1 = 1.0
          let mut ao2 = 1.0
          let mut ao3 = 1.0
          if !skip_ao {
            let ay = ly + 1
            let xm = is_ao_occluder_fast(world, blocks, base_x, base_z, wx - 1, ay, wz)
            let xp = is_ao_occluder_fast(world, blocks, base_x, base_z, wx + 1, ay, wz)
            let zp = is_ao_occluder_fast(world, blocks, base_x, base_z, wx, ay, wz + 1)
            let zm = is_ao_occluder_fast(world, blocks, base_x, base_z, wx, ay, wz - 1)
            ao0 = eval_corner_ao(xm, zp, world, blocks, base_x, base_z, wx - 1, ay, wz + 1)
            ao1 = eval_corner_ao(xp, zp, world, blocks, base_x, base_z, wx + 1, ay, wz + 1)
            ao2 = eval_corner_ao(xp, zm, world, blocks, base_x, base_z, wx + 1, ay, wz - 1)
            ao3 = eval_corner_ao(xm, zm, world, blocks, base_x, base_z, wx - 1, ay, wz - 1)
          }
          emit_quad(
            buf, fx, fy1, fz1, 0.0, 1.0, ao0, fx1, fy1, fz1, 1.0, 1.0, ao1, fx1,
            fy1, fz, 1.0, 0.0, ao2, fx, fy1, fz, 0.0, 0.0, ao3, tile, 1.0, em, bl,
            sl,
          )
          quads = quads + 1
          if is_glass {
            glass_quads = glass_quads + 1
          }
          if is_cutout {
            cutout_quads = cutout_quads + 1
          }
        }

        // -Y Bottom face
        if ly > 0 &&
          should_emit_face_fast(
            world, blocks, metas, id, lx, ly, lz, wx, wz, 0, -1, 0,
          ) {
          let tile = block_face_tile_fast(
            world, blocks, base_x, base_z, wx, ly, wz, id, meta, FACE_BOTTOM,
          )
          let lp = sample_face_lights_packed(
            world, lights, lx, ly, lz, wx, wz, 0, -1, 0, is_opaque, em_level, self_light,
          )
          let bl = (lp & 0x0F).to_double()
          let sl = ((lp >> 4) & 0x0F).to_double()
          let mut ao0 = 1.0
          let mut ao1 = 1.0
          let mut ao2 = 1.0
          let mut ao3 = 1.0
          if !skip_ao {
            let ay = ly - 1
            let xm = is_ao_occluder_fast(world, blocks, base_x, base_z, wx - 1, ay, wz)
            let xp = is_ao_occluder_fast(world, blocks, base_x, base_z, wx + 1, ay, wz)
            let zp = is_ao_occluder_fast(world, blocks, base_x, base_z, wx, ay, wz + 1)
            let zm = is_ao_occluder_fast(world, blocks, base_x, base_z, wx, ay, wz - 1)
            ao0 = eval_corner_ao(xm, zm, world, blocks, base_x, base_z, wx - 1, ay, wz - 1)
            ao1 = eval_corner_ao(xp, zm, world, blocks, base_x, base_z, wx + 1, ay, wz - 1)
            ao2 = eval_corner_ao(xp, zp, world, blocks, base_x, base_z, wx + 1, ay, wz + 1)
            ao3 = eval_corner_ao(xm, zp, world, blocks, base_x, base_z, wx - 1, ay, wz + 1)
          }
          emit_quad(
            buf, fx, fy, fz, 0.0, 0.0, ao0, fx1, fy, fz, 1.0, 0.0, ao1, fx1, fy,
            fz1, 1.0, 1.0, ao2, fx, fy, fz1, 0.0, 1.0, ao3, tile, 0.55, em, bl, sl,
          )
          quads = quads + 1
          if is_glass {
            glass_quads = glass_quads + 1
          }
          if is_cutout {
            cutout_quads = cutout_quads + 1
          }
        }

        // +X East face
        if should_emit_face_fast(
            world, blocks, metas, id, lx, ly, lz, wx, wz, 1, 0, 0,
          ) {
          let tile = block_face_tile_fast(
            world, blocks, base_x, base_z, wx, ly, wz, id, meta, FACE_EAST,
          )
          let lp = sample_face_lights_packed(
            world, lights, lx, ly, lz, wx, wz, 1, 0, 0, is_opaque, em_level, self_light,
          )
          let bl = (lp & 0x0F).to_double()
          let sl = ((lp >> 4) & 0x0F).to_double()
          let mut ao0 = 1.0
          let mut ao1 = 1.0
          let mut ao2 = 1.0
          let mut ao3 = 1.0
          if !skip_ao {
            let ax = wx + 1
            let ym = is_ao_occluder_fast(world, blocks, base_x, base_z, ax, ly - 1, wz)
            let yp = is_ao_occluder_fast(world, blocks, base_x, base_z, ax, ly + 1, wz)
            let zp = is_ao_occluder_fast(world, blocks, base_x, base_z, ax, ly, wz + 1)
            let zm = is_ao_occluder_fast(world, blocks, base_x, base_z, ax, ly, wz - 1)
            ao0 = eval_corner_ao(ym, zp, world, blocks, base_x, base_z, ax, ly - 1, wz + 1)
            ao1 = eval_corner_ao(ym, zm, world, blocks, base_x, base_z, ax, ly - 1, wz - 1)
            ao2 = eval_corner_ao(yp, zm, world, blocks, base_x, base_z, ax, ly + 1, wz - 1)
            ao3 = eval_corner_ao(yp, zp, world, blocks, base_x, base_z, ax, ly + 1, wz + 1)
          }
          emit_quad(
            buf, fx1, fy, fz1, 0.0, 1.0, ao0, fx1, fy, fz, 1.0, 1.0, ao1, fx1, fy1,
            fz, 1.0, 0.0, ao2, fx1, fy1, fz1, 0.0, 0.0, ao3, tile, 0.85, em, bl, sl,
          )
          quads = quads + 1
          if is_glass {
            glass_quads = glass_quads + 1
          }
          if is_cutout {
            cutout_quads = cutout_quads + 1
          }
        }

        // -X West face
        if should_emit_face_fast(
            world, blocks, metas, id, lx, ly, lz, wx, wz, -1, 0, 0,
          ) {
          let tile = block_face_tile_fast(
            world, blocks, base_x, base_z, wx, ly, wz, id, meta, FACE_WEST,
          )
          let lp = sample_face_lights_packed(
            world, lights, lx, ly, lz, wx, wz, -1, 0, 0, is_opaque, em_level, self_light,
          )
          let bl = (lp & 0x0F).to_double()
          let sl = ((lp >> 4) & 0x0F).to_double()
          let mut ao0 = 1.0
          let mut ao1 = 1.0
          let mut ao2 = 1.0
          let mut ao3 = 1.0
          if !skip_ao {
            let ax = wx - 1
            let ym = is_ao_occluder_fast(world, blocks, base_x, base_z, ax, ly - 1, wz)
            let yp = is_ao_occluder_fast(world, blocks, base_x, base_z, ax, ly + 1, wz)
            let zp = is_ao_occluder_fast(world, blocks, base_x, base_z, ax, ly, wz + 1)
            let zm = is_ao_occluder_fast(world, blocks, base_x, base_z, ax, ly, wz - 1)
            ao0 = eval_corner_ao(ym, zm, world, blocks, base_x, base_z, ax, ly - 1, wz - 1)
            ao1 = eval_corner_ao(ym, zp, world, blocks, base_x, base_z, ax, ly - 1, wz + 1)
            ao2 = eval_corner_ao(yp, zp, world, blocks, base_x, base_z, ax, ly + 1, wz + 1)
            ao3 = eval_corner_ao(yp, zm, world, blocks, base_x, base_z, ax, ly + 1, wz - 1)
          }
          emit_quad(
            buf, fx, fy, fz, 0.0, 1.0, ao0, fx, fy, fz1, 1.0, 1.0, ao1, fx, fy1,
            fz1, 1.0, 0.0, ao2, fx, fy1, fz, 0.0, 0.0, ao3, tile, 0.85, em, bl, sl,
          )
          quads = quads + 1
          if is_glass {
            glass_quads = glass_quads + 1
          }
          if is_cutout {
            cutout_quads = cutout_quads + 1
          }
        }

        // +Z South face
        if should_emit_face_fast(
            world, blocks, metas, id, lx, ly, lz, wx, wz, 0, 0, 1,
          ) {
          let tile = block_face_tile_fast(
            world, blocks, base_x, base_z, wx, ly, wz, id, meta, FACE_SOUTH,
          )
          let lp = sample_face_lights_packed(
            world, lights, lx, ly, lz, wx, wz, 0, 0, 1, is_opaque, em_level, self_light,
          )
          let bl = (lp & 0x0F).to_double()
          let sl = ((lp >> 4) & 0x0F).to_double()
          let mut ao0 = 1.0
          let mut ao1 = 1.0
          let mut ao2 = 1.0
          let mut ao3 = 1.0
          if !skip_ao {
            let az = wz + 1
            let xm = is_ao_occluder_fast(world, blocks, base_x, base_z, wx - 1, ly, az)
            let xp = is_ao_occluder_fast(world, blocks, base_x, base_z, wx + 1, ly, az)
            let ym = is_ao_occluder_fast(world, blocks, base_x, base_z, wx, ly - 1, az)
            let yp = is_ao_occluder_fast(world, blocks, base_x, base_z, wx, ly + 1, az)
            ao0 = eval_corner_ao(xm, ym, world, blocks, base_x, base_z, wx - 1, ly - 1, az)
            ao1 = eval_corner_ao(xp, ym, world, blocks, base_x, base_z, wx + 1, ly - 1, az)
            ao2 = eval_corner_ao(xp, yp, world, blocks, base_x, base_z, wx + 1, ly + 1, az)
            ao3 = eval_corner_ao(xm, yp, world, blocks, base_x, base_z, wx - 1, ly + 1, az)
          }
          emit_quad(
            buf, fx, fy, fz1, 0.0, 1.0, ao0, fx1, fy, fz1, 1.0, 1.0, ao1, fx1, fy1,
            fz1, 1.0, 0.0, ao2, fx, fy1, fz1, 0.0, 0.0, ao3, tile, 0.75, em, bl, sl,
          )
          quads = quads + 1
          if is_glass {
            glass_quads = glass_quads + 1
          }
          if is_cutout {
            cutout_quads = cutout_quads + 1
          }
        }

        // -Z North face
        if should_emit_face_fast(
            world, blocks, metas, id, lx, ly, lz, wx, wz, 0, 0, -1,
          ) {
          let tile = block_face_tile_fast(
            world, blocks, base_x, base_z, wx, ly, wz, id, meta, FACE_NORTH,
          )
          let lp = sample_face_lights_packed(
            world, lights, lx, ly, lz, wx, wz, 0, 0, -1, is_opaque, em_level, self_light,
          )
          let bl = (lp & 0x0F).to_double()
          let sl = ((lp >> 4) & 0x0F).to_double()
          let mut ao0 = 1.0
          let mut ao1 = 1.0
          let mut ao2 = 1.0
          let mut ao3 = 1.0
          if !skip_ao {
            let az = wz - 1
            let xm = is_ao_occluder_fast(world, blocks, base_x, base_z, wx - 1, ly, az)
            let xp = is_ao_occluder_fast(world, blocks, base_x, base_z, wx + 1, ly, az)
            let ym = is_ao_occluder_fast(world, blocks, base_x, base_z, wx, ly - 1, az)
            let yp = is_ao_occluder_fast(world, blocks, base_x, base_z, wx, ly + 1, az)
            ao0 = eval_corner_ao(xp, ym, world, blocks, base_x, base_z, wx + 1, ly - 1, az)
            ao1 = eval_corner_ao(xm, ym, world, blocks, base_x, base_z, wx - 1, ly - 1, az)
            ao2 = eval_corner_ao(xm, yp, world, blocks, base_x, base_z, wx - 1, ly + 1, az)
            ao3 = eval_corner_ao(xp, yp, world, blocks, base_x, base_z, wx + 1, ly + 1, az)
          }
          emit_quad(
            buf, fx1, fy, fz, 0.0, 1.0, ao0, fx, fy, fz, 1.0, 1.0, ao1, fx, fy1,
            fz, 1.0, 0.0, ao2, fx1, fy1, fz, 0.0, 0.0, ao3, tile, 0.75, em, bl, sl,
          )
          quads = quads + 1
          if is_glass {
            glass_quads = glass_quads + 1
          }
          if is_cutout {
            cutout_quads = cutout_quads + 1
          }
        }
      }
    }
  }

  {
    cx,
    cz,
    solid,
    water,
    glass,
    cutout,
    glass_quads,
    cutout_quads,
    quad_count: quads,
  }
}
