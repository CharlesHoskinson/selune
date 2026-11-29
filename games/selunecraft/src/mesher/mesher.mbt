///|
/// Packed vertex stride: 10 floats per vertex:
/// [x, y, z, u, v, tile_id, face_shade, ao, emissive, block_light]
pub const VERTEX_FLOATS : Int = 10

///|
/// Texture atlas tile IDs matching GAME-CONTRACT.md (4x4 procedural 64x64 atlas).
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
/// Face direction indices.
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
/// Packed mesh buffers for one 16x48x16 chunk (solid, water, and translucent glass passes).
pub(all) struct ChunkMesh {
  cx : Int
  cz : Int
  solid : Array[Double]
  water : Array[Double]
  glass : Array[Double]
  glass_quads : Int
  quad_count : Int
}

///|
/// Maps `(block_id, face_dir)` to its procedural atlas tile ID (`0..14`).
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
        // Accent shrine marble pillars with Moonglow Rune Marble adjacent to emissives or alternating bands.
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
/// `side1 && side2` forces full occlusion (0.45); otherwise 3 - (side1 + side2 + corner).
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
/// Computes Minecraft corner AO at voxel `(x, y, z)` along outward face normal `(nx, ny, nz)`
/// and two tangent offsets `(t1x, t1y, t1z)` and `(t2x, t2y, t2z)`.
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
/// Samples normalized BFS emissive block light (`0.0..1.0`) for an emitted face.
/// Emissive blocks self-illuminate (`1.0`); non-opaque blocks (water, glass, leaves) take the max
/// of their outward neighbor and own cell light so translucent faces never go dark against solids.
fn sample_face_block_light(
  world : @world.World,
  wx : Int,
  ly : Int,
  wz : Int,
  nx : Int,
  ny : Int,
  nz : Int,
  id : Int,
  is_em : Bool,
) -> Double {
  if is_em {
    return 1.0
  }
  let nb_l = world.get_block_light(wx + nx, ly + ny, wz + nz)
  let lv = if !@world.block_is_opaque(id) {
    let self_l = world.get_block_light(wx, ly, wz)
    if self_l > nb_l { self_l } else { nb_l }
  } else {
    nb_l
  }
  lv.to_double() / 15.0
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
}

///|
/// Emits 2 CCW triangles (6 vertices = 60 floats) for a quad `(0,1,2,3)` with
/// automatic Minecraft diagonal flip when `ao0 + ao2 < ao1 + ao3` to eliminate
/// ambient occlusion interpolation anisotropy.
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
) -> Unit {
  if ao0 + ao2 < ao1 + ao3 {
    // Flip diagonal to connect bright corners (1-3): tris (1,2,3) and (1,3,0)
    push_vertex(buf, x1, y1, z1, u1, v1, tile, shade, ao1, emissive, block_light)
    push_vertex(buf, x2, y2, z2, u2, v2, tile, shade, ao2, emissive, block_light)
    push_vertex(buf, x3, y3, z3, u3, v3, tile, shade, ao3, emissive, block_light)
    push_vertex(buf, x1, y1, z1, u1, v1, tile, shade, ao1, emissive, block_light)
    push_vertex(buf, x3, y3, z3, u3, v3, tile, shade, ao3, emissive, block_light)
    push_vertex(buf, x0, y0, z0, u0, v0, tile, shade, ao0, emissive, block_light)
  } else {
    // Default diagonal (0-2): tris (0,1,2) and (0,2,3)
    push_vertex(buf, x0, y0, z0, u0, v0, tile, shade, ao0, emissive, block_light)
    push_vertex(buf, x1, y1, z1, u1, v1, tile, shade, ao1, emissive, block_light)
    push_vertex(buf, x2, y2, z2, u2, v2, tile, shade, ao2, emissive, block_light)
    push_vertex(buf, x0, y0, z0, u0, v0, tile, shade, ao0, emissive, block_light)
    push_vertex(buf, x2, y2, z2, u2, v2, tile, shade, ao2, emissive, block_light)
    push_vertex(buf, x3, y3, z3, u3, v3, tile, shade, ao3, emissive, block_light)
  }
}

///|
/// Decides whether a face between `block_id` and neighbor `nb_id` should be emitted.
fn should_emit_face(block_id : Int, nb_id : Int) -> Bool {
  if block_id == @world.BLOCK_WATER {
    // Water faces emitted strictly when adjacent to AIR.
    nb_id == @world.BLOCK_AIR
  } else if block_id == @world.BLOCK_GLASS {
    // Translucent glass culls internal glass-to-glass faces, but emits against air, water, leaves, and solid.
    nb_id != @world.BLOCK_GLASS
  } else if block_id == @world.BLOCK_LEAVES {
    // Leaves cull internal leaf-to-leaf and opaque-adjacent faces.
    nb_id != @world.BLOCK_LEAVES && !@world.block_is_opaque(nb_id)
  } else {
    // Opaque solid blocks emit faces whenever neighbor is non-opaque (AIR, WATER, LEAVES, GLASS).
    !@world.block_is_opaque(nb_id)
  }
}

///|
/// Generates packed `solid`, `water`, and `glass` triangle meshes (stride 10 floats/vertex)
/// for chunk `chunk_idx`, performing cross-chunk neighbor face culling, Minecraft 4-corner
/// smooth AO with anisotropy diagonal flip, directional face shading, emissive tagging, and
/// BFS emissive `block_light`.
pub fn mesh_chunk(world : @world.World, chunk_idx : Int) -> ChunkMesh {
  if chunk_idx < 0 || chunk_idx >= world.chunks.length() {
    return {
      cx: 0,
      cz: 0,
      solid: [],
      water: [],
      glass: [],
      glass_quads: 0,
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
  let mut glass_quads = 0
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
        let is_water = id == @world.BLOCK_WATER
        let is_glass = id == @world.BLOCK_GLASS
        let buf = if is_water { water } else if is_glass { glass } else { solid }
        let is_em = @world.block_is_emissive(id)
        let em = if is_em { 1.0 } else { 0.0 }
        let fx = wx.to_double()
        let fy = ly.to_double()
        let fz = wz.to_double()
        let fx1 = fx + 1.0
        let fz1 = fz + 1.0
        // Slightly lower exposed top water surface for authentic recessed lakes.
        let fy1 = if is_water && world.get_block(wx, ly + 1, wz) == @world.BLOCK_AIR {
          fy + 0.88
        } else {
          fy + 1.0
        }

        // +Y Top face
        let nb_top = world.get_block(wx, ly + 1, wz)
        if should_emit_face(id, nb_top) {
          let tile = block_face_tile(world, wx, ly, wz, id, FACE_TOP)
          let sh = face_shade(FACE_TOP)
          let bl = sample_face_block_light(world, wx, ly, wz, 0, 1, 0, id, is_em)
          let ao0 = if is_water {
            1.0
          } else {
            sample_corner_ao(world, wx, ly, wz, 0, 1, 0, -1, 0, 0, 0, 0, 1, is_em)
          }
          let ao1 = if is_water {
            1.0
          } else {
            sample_corner_ao(world, wx, ly, wz, 0, 1, 0, 1, 0, 0, 0, 0, 1, is_em)
          }
          let ao2 = if is_water {
            1.0
          } else {
            sample_corner_ao(world, wx, ly, wz, 0, 1, 0, 1, 0, 0, 0, 0, -1, is_em)
          }
          let ao3 = if is_water {
            1.0
          } else {
            sample_corner_ao(world, wx, ly, wz, 0, 1, 0, -1, 0, 0, 0, 0, -1, is_em)
          }
          emit_quad(
            buf,
            fx, fy1, fz1, 0.0, 1.0, ao0,
            fx1, fy1, fz1, 1.0, 1.0, ao1,
            fx1, fy1, fz, 1.0, 0.0, ao2,
            fx, fy1, fz, 0.0, 0.0, ao3,
            tile, sh, em, bl,
          )
          quads = quads + 1
          if is_glass {
            glass_quads = glass_quads + 1
          }
        }

        // -Y Bottom face (skip bedrock underside at y == 0 since unreachable)
        if ly > 0 {
          let nb_bot = world.get_block(wx, ly - 1, wz)
          if should_emit_face(id, nb_bot) {
            let tile = block_face_tile(world, wx, ly, wz, id, FACE_BOTTOM)
            let sh = face_shade(FACE_BOTTOM)
            let bl = sample_face_block_light(world, wx, ly, wz, 0, -1, 0, id, is_em)
            let ao0 = if is_water {
              1.0
            } else {
              sample_corner_ao(world, wx, ly, wz, 0, -1, 0, -1, 0, 0, 0, 0, -1, is_em)
            }
            let ao1 = if is_water {
              1.0
            } else {
              sample_corner_ao(world, wx, ly, wz, 0, -1, 0, 1, 0, 0, 0, 0, -1, is_em)
            }
            let ao2 = if is_water {
              1.0
            } else {
              sample_corner_ao(world, wx, ly, wz, 0, -1, 0, 1, 0, 0, 0, 0, 1, is_em)
            }
            let ao3 = if is_water {
              1.0
            } else {
              sample_corner_ao(world, wx, ly, wz, 0, -1, 0, -1, 0, 0, 0, 0, 1, is_em)
            }
            emit_quad(
              buf,
              fx, fy, fz, 0.0, 0.0, ao0,
              fx1, fy, fz, 1.0, 0.0, ao1,
              fx1, fy, fz1, 1.0, 1.0, ao2,
              fx, fy, fz1, 0.0, 1.0, ao3,
              tile, sh, em, bl,
            )
            quads = quads + 1
            if is_glass {
              glass_quads = glass_quads + 1
            }
          }
        }

        // +X East face
        let nb_east = world.get_block(wx + 1, ly, wz)
        if should_emit_face(id, nb_east) {
          let tile = block_face_tile(world, wx, ly, wz, id, FACE_EAST)
          let sh = face_shade(FACE_EAST)
          let bl = sample_face_block_light(world, wx, ly, wz, 1, 0, 0, id, is_em)
          let ao0 = if is_water {
            1.0
          } else {
            sample_corner_ao(world, wx, ly, wz, 1, 0, 0, 0, -1, 0, 0, 0, 1, is_em)
          }
          let ao1 = if is_water {
            1.0
          } else {
            sample_corner_ao(world, wx, ly, wz, 1, 0, 0, 0, -1, 0, 0, 0, -1, is_em)
          }
          let ao2 = if is_water {
            1.0
          } else {
            sample_corner_ao(world, wx, ly, wz, 1, 0, 0, 0, 1, 0, 0, 0, -1, is_em)
          }
          let ao3 = if is_water {
            1.0
          } else {
            sample_corner_ao(world, wx, ly, wz, 1, 0, 0, 0, 1, 0, 0, 0, 1, is_em)
          }
          emit_quad(
            buf,
            fx1, fy, fz1, 0.0, 1.0, ao0,
            fx1, fy, fz, 1.0, 1.0, ao1,
            fx1, fy1, fz, 1.0, 0.0, ao2,
            fx1, fy1, fz1, 0.0, 0.0, ao3,
            tile, sh, em, bl,
          )
          quads = quads + 1
          if is_glass {
            glass_quads = glass_quads + 1
          }
        }

        // -X West face
        let nb_west = world.get_block(wx - 1, ly, wz)
        if should_emit_face(id, nb_west) {
          let tile = block_face_tile(world, wx, ly, wz, id, FACE_WEST)
          let sh = face_shade(FACE_WEST)
          let bl = sample_face_block_light(world, wx, ly, wz, -1, 0, 0, id, is_em)
          let ao0 = if is_water {
            1.0
          } else {
            sample_corner_ao(world, wx, ly, wz, -1, 0, 0, 0, -1, 0, 0, 0, -1, is_em)
          }
          let ao1 = if is_water {
            1.0
          } else {
            sample_corner_ao(world, wx, ly, wz, -1, 0, 0, 0, -1, 0, 0, 0, 1, is_em)
          }
          let ao2 = if is_water {
            1.0
          } else {
            sample_corner_ao(world, wx, ly, wz, -1, 0, 0, 0, 1, 0, 0, 0, 1, is_em)
          }
          let ao3 = if is_water {
            1.0
          } else {
            sample_corner_ao(world, wx, ly, wz, -1, 0, 0, 0, 1, 0, 0, 0, -1, is_em)
          }
          emit_quad(
            buf,
            fx, fy, fz, 0.0, 1.0, ao0,
            fx, fy, fz1, 1.0, 1.0, ao1,
            fx, fy1, fz1, 1.0, 0.0, ao2,
            fx, fy1, fz, 0.0, 0.0, ao3,
            tile, sh, em, bl,
          )
          quads = quads + 1
          if is_glass {
            glass_quads = glass_quads + 1
          }
        }

        // +Z South face
        let nb_south = world.get_block(wx, ly, wz + 1)
        if should_emit_face(id, nb_south) {
          let tile = block_face_tile(world, wx, ly, wz, id, FACE_SOUTH)
          let sh = face_shade(FACE_SOUTH)
          let bl = sample_face_block_light(world, wx, ly, wz, 0, 0, 1, id, is_em)
          let ao0 = if is_water {
            1.0
          } else {
            sample_corner_ao(world, wx, ly, wz, 0, 0, 1, -1, 0, 0, 0, -1, 0, is_em)
          }
          let ao1 = if is_water {
            1.0
          } else {
            sample_corner_ao(world, wx, ly, wz, 0, 0, 1, 1, 0, 0, 0, -1, 0, is_em)
          }
          let ao2 = if is_water {
            1.0
          } else {
            sample_corner_ao(world, wx, ly, wz, 0, 0, 1, 1, 0, 0, 0, 1, 0, is_em)
          }
          let ao3 = if is_water {
            1.0
          } else {
            sample_corner_ao(world, wx, ly, wz, 0, 0, 1, -1, 0, 0, 0, 1, 0, is_em)
          }
          emit_quad(
            buf,
            fx, fy, fz1, 0.0, 1.0, ao0,
            fx1, fy, fz1, 1.0, 1.0, ao1,
            fx1, fy1, fz1, 1.0, 0.0, ao2,
            fx, fy1, fz1, 0.0, 0.0, ao3,
            tile, sh, em, bl,
          )
          quads = quads + 1
          if is_glass {
            glass_quads = glass_quads + 1
          }
        }

        // -Z North face
        let nb_north = world.get_block(wx, ly, wz - 1)
        if should_emit_face(id, nb_north) {
          let tile = block_face_tile(world, wx, ly, wz, id, FACE_NORTH)
          let sh = face_shade(FACE_NORTH)
          let bl = sample_face_block_light(world, wx, ly, wz, 0, 0, -1, id, is_em)
          let ao0 = if is_water {
            1.0
          } else {
            sample_corner_ao(world, wx, ly, wz, 0, 0, -1, 1, 0, 0, 0, -1, 0, is_em)
          }
          let ao1 = if is_water {
            1.0
          } else {
            sample_corner_ao(world, wx, ly, wz, 0, 0, -1, -1, 0, 0, 0, -1, 0, is_em)
          }
          let ao2 = if is_water {
            1.0
          } else {
            sample_corner_ao(world, wx, ly, wz, 0, 0, -1, -1, 0, 0, 0, 1, 0, is_em)
          }
          let ao3 = if is_water {
            1.0
          } else {
            sample_corner_ao(world, wx, ly, wz, 0, 0, -1, 1, 0, 0, 0, 1, 0, is_em)
          }
          emit_quad(
            buf,
            fx1, fy, fz, 0.0, 1.0, ao0,
            fx, fy, fz, 1.0, 1.0, ao1,
            fx, fy1, fz, 1.0, 0.0, ao2,
            fx1, fy1, fz, 0.0, 0.0, ao3,
            tile, sh, em, bl,
          )
          quads = quads + 1
          if is_glass {
            glass_quads = glass_quads + 1
          }
        }
      }
    }
  }

  { cx, cz, solid, water, glass, glass_quads, quad_count: quads }
}
