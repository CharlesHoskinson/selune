///|
/// SelûneCraft v2 Chunk Mesher (`SC2-011`, `SC2-013`).
/// Packed vertex stride: 11 floats per vertex:
/// [x, y, z, u, v, tile_id, face_shade, ao, emissive, block_light, sky_light]
/// where `block_light` and `sky_light` are in `0..15` (66 floats per quad).
/// Emits 4 render-pass buffers: `solid`, `water`, `glass`, and `cutout`
/// (leaves, cross-quad torches/flowers/crops, thin-box doors).
pub const VERTEX_FLOATS : Int = 11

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
const FACE_TOP : Int = 0 // +Y

///|
const FACE_BOTTOM : Int = 1 // -Y

///|
const FACE_EAST : Int = 2 // +X

///|
const FACE_WEST : Int = 3 // -X

///|
const FACE_SOUTH : Int = 4 // +Z

///|
const FACE_NORTH : Int = 5 // -Z

///|
/// Packed mesh buffers for one 16x48x16 chunk (solid, water, glass, and alpha-tested cutout passes).
pub(all) struct ChunkMesh {
  cx : Int
  cz : Int
  solid : Array[Double]
  water : Array[Double]
  glass : Array[Double]
  cutout : Array[Double]
  glass_quads : Int
  cutout_quads : Int
  quad_count : Int
}

///|
/// Converts facing `0..3` to front face index (`0=South +Z, 1=West -X, 2=North -Z, 3=East +X`).
fn facing_to_face(facing : Int) -> Int {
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
  x : Int,
  y : Int,
  z : Int,
  block_id : Int,
  face : Int,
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
        let near_emissive = @world.block_is_emissive(world.get_block(x, y + 1, z)) ||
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
fn face_shade(face : Int) -> Double {
  match face {
    0 => 1.0 // +Y top
    1 => 0.55 // -Y bottom
    2 | 3 => 0.85 // +/-X
    _ => 0.75 // +/-Z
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
fn is_ao_occluder(world : @world.World, x : Int, y : Int, z : Int) -> Bool {
  @world.block_is_opaque(world.get_block(x, y, z))
}

///|
fn sample_corner_ao(
  world : @world.World,
  x : Int,
  y : Int,
  z : Int,
  nx : Int,
  ny : Int,
  nz : Int,
  t1x : Int,
  t1y : Int,
  t1z : Int,
  t2x : Int,
  t2y : Int,
  t2z : Int,
  emissive : Bool,
) -> Double {
  if emissive {
    return 1.0
  }
  let fx = x + nx
  let fy = y + ny
  let fz = z + nz
  let s1 = is_ao_occluder(world, fx + t1x, fy + t1y, fz + t1z)
  let s2 = is_ao_occluder(world, fx + t2x, fy + t2y, fz + t2z)
  let c = is_ao_occluder(
    world,
    fx + t1x + t2x,
    fy + t1y + t2y,
    fz + t1z + t2z,
  )
  vertex_ao(s1, s2, c)
}

///|
/// Samples raw block light (`0.0..15.0`) and sky light (`0.0..15.0`) for an emitted face.
fn sample_face_lights(
  world : @world.World,
  wx : Int,
  ly : Int,
  wz : Int,
  nx : Int,
  ny : Int,
  nz : Int,
  id : Int,
  em_level : Int,
) -> (Double, Double) {
  let nb_b = world.get_block_light(wx + nx, ly + ny, wz + nz)
  let bl = if em_level > 0 {
    em_level
  } else if !@world.block_is_opaque(id) {
    let self_b = world.get_block_light(wx, ly, wz)
    if self_b > nb_b { self_b } else { nb_b }
  } else {
    nb_b
  }
  let nb_s = world.get_sky_light(wx + nx, ly + ny, wz + nz)
  let sl = if !@world.block_is_opaque(id) {
    let self_s = world.get_sky_light(wx, ly, wz)
    if self_s > nb_s { self_s } else { nb_s }
  } else {
    nb_s
  }
  (bl.to_double(), sl.to_double())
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
    push_vertex(buf, x1, y1, z1, u1, v1, tile, shade, ao1, emissive, block_light, sky_light)
    push_vertex(buf, x2, y2, z2, u2, v2, tile, shade, ao2, emissive, block_light, sky_light)
    push_vertex(buf, x3, y3, z3, u3, v3, tile, shade, ao3, emissive, block_light, sky_light)
    push_vertex(buf, x1, y1, z1, u1, v1, tile, shade, ao1, emissive, block_light, sky_light)
    push_vertex(buf, x3, y3, z3, u3, v3, tile, shade, ao3, emissive, block_light, sky_light)
    push_vertex(buf, x0, y0, z0, u0, v0, tile, shade, ao0, emissive, block_light, sky_light)
  } else {
    push_vertex(buf, x0, y0, z0, u0, v0, tile, shade, ao0, emissive, block_light, sky_light)
    push_vertex(buf, x1, y1, z1, u1, v1, tile, shade, ao1, emissive, block_light, sky_light)
    push_vertex(buf, x2, y2, z2, u2, v2, tile, shade, ao2, emissive, block_light, sky_light)
    push_vertex(buf, x0, y0, z0, u0, v0, tile, shade, ao0, emissive, block_light, sky_light)
    push_vertex(buf, x2, y2, z2, u2, v2, tile, shade, ao2, emissive, block_light, sky_light)
    push_vertex(buf, x3, y3, z3, u3, v3, tile, shade, ao3, emissive, block_light, sky_light)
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
) -> Int {
  let pad = 0.15
  let x0 = fx + pad
  let x1 = fx + 1.0 - pad
  let z0 = fz + pad
  let z1 = fz + 1.0 - pad
  let y0 = fy
  let y1 = fy + 0.92
  // Diagonal A front + back
  emit_quad(buf, x0, y0, z0, 0.0, 1.0, 1.0, x1, y0, z1, 1.0, 1.0, 1.0, x1, y1, z1, 1.0, 0.0, 1.0, x0, y1, z0, 0.0, 0.0, 1.0, tile, 0.95, em, bl, sl)
  emit_quad(buf, x1, y0, z1, 0.0, 1.0, 1.0, x0, y0, z0, 1.0, 1.0, 1.0, x0, y1, z0, 1.0, 0.0, 1.0, x1, y1, z1, 0.0, 0.0, 1.0, tile, 0.95, em, bl, sl)
  // Diagonal B front + back
  emit_quad(buf, x0, y0, z1, 0.0, 1.0, 1.0, x1, y0, z0, 1.0, 1.0, 1.0, x1, y1, z0, 1.0, 0.0, 1.0, x0, y1, z1, 0.0, 0.0, 1.0, tile, 0.88, em, bl, sl)
  emit_quad(buf, x1, y0, z0, 0.0, 1.0, 1.0, x0, y0, z1, 1.0, 1.0, 1.0, x0, y1, z1, 1.0, 0.0, 1.0, x1, y1, z0, 0.0, 0.0, 1.0, tile, 0.88, em, bl, sl)
  4
}

///|
/// Lean a wall torch out from its support, starting its shaft at the wall.
fn lean_wall_torch(
  buf : Array[Double],
  start : Int,
  dx : Int,
  dz : Int,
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
  meta : Int,
  tile : Double,
  bl : Double,
  sl : Double,
) -> Int {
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
  emit_quad(buf, x0, y1, z1, 0.0, 1.0, 1.0, x1, y1, z1, 1.0, 1.0, 1.0, x1, y1, z0, 1.0, 0.0, 1.0, x0, y1, z0, 0.0, 0.0, 1.0, tile, 1.0, 0.0, bl, sl)
  // -Y Bottom
  emit_quad(buf, x0, y0, z0, 0.0, 0.0, 1.0, x1, y0, z0, 1.0, 0.0, 1.0, x1, y0, z1, 1.0, 1.0, 1.0, x0, y0, z1, 0.0, 1.0, 1.0, tile, 0.55, 0.0, bl, sl)
  // +X East
  emit_quad(buf, x1, y0, z1, 0.0, 1.0, 1.0, x1, y0, z0, 1.0, 1.0, 1.0, x1, y1, z0, 1.0, 0.0, 1.0, x1, y1, z1, 0.0, 0.0, 1.0, tile, 0.85, 0.0, bl, sl)
  // -X West
  emit_quad(buf, x0, y0, z0, 0.0, 1.0, 1.0, x0, y0, z1, 1.0, 1.0, 1.0, x0, y1, z1, 1.0, 0.0, 1.0, x0, y1, z0, 0.0, 0.0, 1.0, tile, 0.85, 0.0, bl, sl)
  // +Z South
  emit_quad(buf, x0, y0, z1, 0.0, 1.0, 1.0, x1, y0, z1, 1.0, 1.0, 1.0, x1, y1, z1, 1.0, 0.0, 1.0, x0, y1, z1, 0.0, 0.0, 1.0, tile, 0.75, 0.0, bl, sl)
  // -Z North
  emit_quad(buf, x1, y0, z0, 0.0, 1.0, 1.0, x0, y0, z0, 1.0, 1.0, 1.0, x0, y1, z0, 1.0, 0.0, 1.0, x1, y1, z0, 0.0, 0.0, 1.0, tile, 0.75, 0.0, bl, sl)
  6
}

///|
fn should_emit_face(block_id : Int, nb_id : Int) -> Bool {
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
pub fn mesh_chunk(world : @world.World, chunk_idx : Int) -> ChunkMesh {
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
  let cx = chunk.cx
  let cz = chunk.cz
  let base_x = cx * @world.CHUNK_W
  let base_z = cz * @world.CHUNK_D
  let solid : Array[Double] = []
  let water : Array[Double] = []
  let glass : Array[Double] = []
  let cutout : Array[Double] = []
  let mut glass_quads = 0
  let mut cutout_quads = 0
  let mut quads = 0

  for ly = 0; ly < @world.CHUNK_H; ly = ly + 1 {
    for lz = 0; lz < @world.CHUNK_D; lz = lz + 1 {
      let wz = base_z + lz
      for lx = 0; lx < @world.CHUNK_W; lx = lx + 1 {
        let wx = base_x + lx
        let id = world.get_block(wx, ly, wz)
        if id == @world.BLOCK_AIR {
          continue
        }
        let meta = world.get_meta(wx, ly, wz)
        let em_level = @world.block_emission_with_meta(id, meta)
        let is_em = em_level > 0
        let em = if is_em { 1.0 } else { 0.0 }
        let fx = wx.to_double()
        let fy = ly.to_double()
        let fz = wz.to_double()

        // Cross-quad cutout geometry (Torch, Moonflower, Starroot)
        if @world.block_is_cross_quad(id) {
          let tile = block_face_tile(world, wx, ly, wz, id, FACE_SOUTH)
          let bl = if is_em {
            em_level.to_double()
          } else {
            world.get_block_light(wx, ly, wz).to_double()
          }
          let sl = world.get_sky_light(wx, ly, wz).to_double()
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
          let tile = block_face_tile(world, wx, ly, wz, id, FACE_SOUTH)
          let bl = world.get_block_light(wx, ly, wz).to_double()
          let sl = world.get_sky_light(wx, ly, wz).to_double()
          let emitted = emit_thin_box(cutout, fx, fy, fz, meta, tile, bl, sl)
          cutout_quads = cutout_quads + emitted
          quads = quads + emitted
          continue
        }

        let is_water = id == @world.BLOCK_WATER
        let is_glass = id == @world.BLOCK_GLASS
        let is_cutout = @world.block_is_cutout(id)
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
        let fz1 = fz + 1.0
        // Flowing water surface height descends smoothly with flow level nibble (0..7).
        let fy1 = if is_water && world.get_block(wx, ly + 1, wz) != @world.BLOCK_WATER {
          let lv = meta & 7
          let h = 0.88 - lv.to_double() * 0.10
          fy + (if h < 0.15 { 0.15 } else { h })
        } else {
          fy + 1.0
        }

        // +Y Top face
        let nb_top = world.get_block(wx, ly + 1, wz)
        if should_emit_face(id, nb_top) {
          let tile = block_face_tile(world, wx, ly, wz, id, FACE_TOP)
          let sh = face_shade(FACE_TOP)
          let (bl, sl) = sample_face_lights(world, wx, ly, wz, 0, 1, 0, id, em_level)
          let ao0 = if is_water { 1.0 } else { sample_corner_ao(world, wx, ly, wz, 0, 1, 0, -1, 0, 0, 0, 0, 1, is_em) }
          let ao1 = if is_water { 1.0 } else { sample_corner_ao(world, wx, ly, wz, 0, 1, 0, 1, 0, 0, 0, 0, 1, is_em) }
          let ao2 = if is_water { 1.0 } else { sample_corner_ao(world, wx, ly, wz, 0, 1, 0, 1, 0, 0, 0, 0, -1, is_em) }
          let ao3 = if is_water { 1.0 } else { sample_corner_ao(world, wx, ly, wz, 0, 1, 0, -1, 0, 0, 0, 0, -1, is_em) }
          emit_quad(
            buf,
            fx, fy1, fz1, 0.0, 1.0, ao0,
            fx1, fy1, fz1, 1.0, 1.0, ao1,
            fx1, fy1, fz, 1.0, 0.0, ao2,
            fx, fy1, fz, 0.0, 0.0, ao3,
            tile, sh, em, bl, sl,
          )
          quads = quads + 1
          if is_glass { glass_quads = glass_quads + 1 }
          if is_cutout { cutout_quads = cutout_quads + 1 }
        }

        // -Y Bottom face
        if ly > 0 {
          let nb_bot = world.get_block(wx, ly - 1, wz)
          if should_emit_face(id, nb_bot) {
            let tile = block_face_tile(world, wx, ly, wz, id, FACE_BOTTOM)
            let sh = face_shade(FACE_BOTTOM)
            let (bl, sl) = sample_face_lights(world, wx, ly, wz, 0, -1, 0, id, em_level)
            let ao0 = if is_water { 1.0 } else { sample_corner_ao(world, wx, ly, wz, 0, -1, 0, -1, 0, 0, 0, 0, -1, is_em) }
            let ao1 = if is_water { 1.0 } else { sample_corner_ao(world, wx, ly, wz, 0, -1, 0, 1, 0, 0, 0, 0, -1, is_em) }
            let ao2 = if is_water { 1.0 } else { sample_corner_ao(world, wx, ly, wz, 0, -1, 0, 1, 0, 0, 0, 0, 1, is_em) }
            let ao3 = if is_water { 1.0 } else { sample_corner_ao(world, wx, ly, wz, 0, -1, 0, -1, 0, 0, 0, 0, 1, is_em) }
            emit_quad(
              buf,
              fx, fy, fz, 0.0, 0.0, ao0,
              fx1, fy, fz, 1.0, 0.0, ao1,
              fx1, fy, fz1, 1.0, 1.0, ao2,
              fx, fy, fz1, 0.0, 1.0, ao3,
              tile, sh, em, bl, sl,
            )
            quads = quads + 1
            if is_glass { glass_quads = glass_quads + 1 }
            if is_cutout { cutout_quads = cutout_quads + 1 }
          }
        }

        // +X East face
        let nb_east = world.get_block(wx + 1, ly, wz)
        if should_emit_face(id, nb_east) {
          let tile = block_face_tile(world, wx, ly, wz, id, FACE_EAST)
          let sh = face_shade(FACE_EAST)
          let (bl, sl) = sample_face_lights(world, wx, ly, wz, 1, 0, 0, id, em_level)
          let ao0 = if is_water { 1.0 } else { sample_corner_ao(world, wx, ly, wz, 1, 0, 0, 0, -1, 0, 0, 0, 1, is_em) }
          let ao1 = if is_water { 1.0 } else { sample_corner_ao(world, wx, ly, wz, 1, 0, 0, 0, -1, 0, 0, 0, -1, is_em) }
          let ao2 = if is_water { 1.0 } else { sample_corner_ao(world, wx, ly, wz, 1, 0, 0, 0, 1, 0, 0, 0, -1, is_em) }
          let ao3 = if is_water { 1.0 } else { sample_corner_ao(world, wx, ly, wz, 1, 0, 0, 0, 1, 0, 0, 0, 1, is_em) }
          emit_quad(
            buf,
            fx1, fy, fz1, 0.0, 1.0, ao0,
            fx1, fy, fz, 1.0, 1.0, ao1,
            fx1, fy1, fz, 1.0, 0.0, ao2,
            fx1, fy1, fz1, 0.0, 0.0, ao3,
            tile, sh, em, bl, sl,
          )
          quads = quads + 1
          if is_glass { glass_quads = glass_quads + 1 }
          if is_cutout { cutout_quads = cutout_quads + 1 }
        }

        // -X West face
        let nb_west = world.get_block(wx - 1, ly, wz)
        if should_emit_face(id, nb_west) {
          let tile = block_face_tile(world, wx, ly, wz, id, FACE_WEST)
          let sh = face_shade(FACE_WEST)
          let (bl, sl) = sample_face_lights(world, wx, ly, wz, -1, 0, 0, id, em_level)
          let ao0 = if is_water { 1.0 } else { sample_corner_ao(world, wx, ly, wz, -1, 0, 0, 0, -1, 0, 0, 0, -1, is_em) }
          let ao1 = if is_water { 1.0 } else { sample_corner_ao(world, wx, ly, wz, -1, 0, 0, 0, -1, 0, 0, 0, 1, is_em) }
          let ao2 = if is_water { 1.0 } else { sample_corner_ao(world, wx, ly, wz, -1, 0, 0, 0, 1, 0, 0, 0, 1, is_em) }
          let ao3 = if is_water { 1.0 } else { sample_corner_ao(world, wx, ly, wz, -1, 0, 0, 0, 1, 0, 0, 0, -1, is_em) }
          emit_quad(
            buf,
            fx, fy, fz, 0.0, 1.0, ao0,
            fx, fy, fz1, 1.0, 1.0, ao1,
            fx, fy1, fz1, 1.0, 0.0, ao2,
            fx, fy1, fz, 0.0, 0.0, ao3,
            tile, sh, em, bl, sl,
          )
          quads = quads + 1
          if is_glass { glass_quads = glass_quads + 1 }
          if is_cutout { cutout_quads = cutout_quads + 1 }
        }

        // +Z South face
        let nb_south = world.get_block(wx, ly, wz + 1)
        if should_emit_face(id, nb_south) {
          let tile = block_face_tile(world, wx, ly, wz, id, FACE_SOUTH)
          let sh = face_shade(FACE_SOUTH)
          let (bl, sl) = sample_face_lights(world, wx, ly, wz, 0, 0, 1, id, em_level)
          let ao0 = if is_water { 1.0 } else { sample_corner_ao(world, wx, ly, wz, 0, 0, 1, -1, 0, 0, 0, -1, 0, is_em) }
          let ao1 = if is_water { 1.0 } else { sample_corner_ao(world, wx, ly, wz, 0, 0, 1, 1, 0, 0, 0, -1, 0, is_em) }
          let ao2 = if is_water { 1.0 } else { sample_corner_ao(world, wx, ly, wz, 0, 0, 1, 1, 0, 0, 0, 1, 0, is_em) }
          let ao3 = if is_water { 1.0 } else { sample_corner_ao(world, wx, ly, wz, 0, 0, 1, -1, 0, 0, 0, 1, 0, is_em) }
          emit_quad(
            buf,
            fx, fy, fz1, 0.0, 1.0, ao0,
            fx1, fy, fz1, 1.0, 1.0, ao1,
            fx1, fy1, fz1, 1.0, 0.0, ao2,
            fx, fy1, fz1, 0.0, 0.0, ao3,
            tile, sh, em, bl, sl,
          )
          quads = quads + 1
          if is_glass { glass_quads = glass_quads + 1 }
          if is_cutout { cutout_quads = cutout_quads + 1 }
        }

        // -Z North face
        let nb_north = world.get_block(wx, ly, wz - 1)
        if should_emit_face(id, nb_north) {
          let tile = block_face_tile(world, wx, ly, wz, id, FACE_NORTH)
          let sh = face_shade(FACE_NORTH)
          let (bl, sl) = sample_face_lights(world, wx, ly, wz, 0, 0, -1, id, em_level)
          let ao0 = if is_water { 1.0 } else { sample_corner_ao(world, wx, ly, wz, 0, 0, -1, 1, 0, 0, 0, -1, 0, is_em) }
          let ao1 = if is_water { 1.0 } else { sample_corner_ao(world, wx, ly, wz, 0, 0, -1, -1, 0, 0, 0, -1, 0, is_em) }
          let ao2 = if is_water { 1.0 } else { sample_corner_ao(world, wx, ly, wz, 0, 0, -1, -1, 0, 0, 0, 1, 0, is_em) }
          let ao3 = if is_water { 1.0 } else { sample_corner_ao(world, wx, ly, wz, 0, 0, -1, 1, 0, 0, 0, 1, 0, is_em) }
          emit_quad(
            buf,
            fx1, fy, fz, 0.0, 1.0, ao0,
            fx, fy, fz, 1.0, 1.0, ao1,
            fx, fy1, fz, 1.0, 0.0, ao2,
            fx1, fy1, fz, 0.0, 0.0, ao3,
            tile, sh, em, bl, sl,
          )
          quads = quads + 1
          if is_glass { glass_quads = glass_quads + 1 }
          if is_cutout { cutout_quads = cutout_quads + 1 }
        }
      }
    }
  }

  { cx, cz, solid, water, glass, cutout, glass_quads, cutout_quads, quad_count: quads }
}
