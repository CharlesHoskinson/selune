///|
/// Subchunk greedy face mesher for SelûneCraft v3 (`SC3-B-003`).
///
/// Merges adjacent visible coplanar faces ONLY when `(pass, material, tiling,
/// shade, emissive, corner AO, block_light, sky_light)` all match and corner AO
/// is invariant along the merge axis so decoded per-face attributes are exact.

///|
pub const SUBCHUNK_DIM : Int32 = 16

///|
const PADDED_DIM : Int32 = 18

///|
const PADDED_AREA : Int32 = 324

///|
const PADDED_VOL : Int32 = 5832

///|
#derive(Eq, Debug)
pub(all) struct VoxelCell {
  block_id : Int32
  material : Int32
  pass : Int32
  tiling : Int32
  shade : Int32
  emissive : Int32
  block_light : Int32
  sky_light : Int32
}

///|
pub fn VoxelCell::air(
  block_light? : Int32 = 0,
  sky_light? : Int32 = 15,
) -> VoxelCell {
  {
    block_id: 0,
    material: 0,
    pass: PASS_OPAQUE,
    tiling: 0,
    shade: 0,
    emissive: 0,
    block_light,
    sky_light,
  }
}

///|
pub fn VoxelCell::block(
  block_id : Int32,
  material : Int32,
  pass? : Int32 = PASS_OPAQUE,
  tiling? : Int32 = 0,
  shade? : Int32 = 0,
  emissive? : Int32 = 0,
  block_light? : Int32 = 0,
  sky_light? : Int32 = 0,
) -> VoxelCell {
  {
    block_id,
    material,
    pass,
    tiling,
    shade,
    emissive,
    block_light,
    sky_light,
  }
}

///|
/// Self-contained 16×16×16 subchunk sampler with a 1-voxel neighbor border
/// (`-1..<=16` on each axis) for exact boundary culling, lighting, and AO.
pub struct SubchunkView {
  cells : FixedArray[VoxelCell]
  default_sky_light : Int32
}

///|
fn padded_index(x : Int32, y : Int32, z : Int32) -> Int32 {
  (y + 1) * PADDED_AREA + (z + 1) * PADDED_DIM + (x + 1)
}

///|
pub fn SubchunkView::new(default_sky_light? : Int32 = 15) -> SubchunkView {
  let empty = VoxelCell::air(sky_light=default_sky_light)
  { cells: FixedArray::make(PADDED_VOL, empty), default_sky_light }
}

///|
pub fn SubchunkView::get(
  self : SubchunkView,
  x : Int32,
  y : Int32,
  z : Int32,
) -> VoxelCell {
  if x < -1 || x > 16 || y < -1 || y > 16 || z < -1 || z > 16 {
    VoxelCell::air(sky_light=self.default_sky_light)
  } else {
    self.cells[padded_index(x, y, z)]
  }
}

///|
pub fn SubchunkView::set(
  self : SubchunkView,
  x : Int32,
  y : Int32,
  z : Int32,
  cell : VoxelCell,
) -> Unit {
  if x >= -1 && x <= 16 && y >= -1 && y <= 16 && z >= -1 && z <= 16 {
    self.cells[padded_index(x, y, z)] = cell
  }
}

///|
/// Updates only the light sample at `(x, y, z)` (typically an air or transparent
/// cell adjacent to a visible block face).
pub fn SubchunkView::set_light(
  self : SubchunkView,
  x : Int32,
  y : Int32,
  z : Int32,
  block_light : Int32,
  sky_light : Int32,
) -> Unit {
  if x >= -1 && x <= 16 && y >= -1 && y <= 16 && z >= -1 && z <= 16 {
    let idx = padded_index(x, y, z)
    let cur = self.cells[idx]
    self.cells[idx] = { ..cur, block_light, sky_light }
  }
}

///|
#derive(Eq, Debug)
pub(all) struct FaceSample {
  pass : Int32
  material : Int32
  tiling : Int32
  shade : Int32
  emissive : Int32
  ao00 : Int32
  ao10 : Int32
  ao11 : Int32
  ao01 : Int32
  block_light : Int32
  sky_light : Int32
}

///|
#derive(Eq, Debug)
pub(all) struct GreedyQuad {
  normal : Int32
  slice : Int32
  u0 : Int32
  v0 : Int32
  width : Int32
  height : Int32
  pass : Int32
  material : Int32
  tiling : Int32
  shade : Int32
  emissive : Int32
  ao00 : Int32
  ao10 : Int32
  ao11 : Int32
  ao01 : Int32
  block_light : Int32
  sky_light : Int32
}

///|
#derive(Eq, Debug)
pub(all) struct GreedyMesh {
  opaque_quads : Array[GreedyQuad]
  cutout_quads : Array[GreedyQuad]
  water_quads : Array[GreedyQuad]
}

///|
pub fn GreedyMesh::total_quads(self : GreedyMesh) -> Int32 {
  self.opaque_quads.length() +
  self.cutout_quads.length() +
  self.water_quads.length()
}

///|
pub fn GreedyMesh::all_quads(self : GreedyMesh) -> Array[GreedyQuad] {
  let out : Array[GreedyQuad] = Array(capacity=self.total_quads())
  for q in self.opaque_quads {
    out.push(q)
  }
  for q in self.cutout_quads {
    out.push(q)
  }
  for q in self.water_quads {
    out.push(q)
  }
  out
}

///|
fn face_coord(
  normal : Int32,
  slice : Int32,
  u : Int32,
  v : Int32,
) -> (Int32, Int32, Int32) {
  match normal {
    0 => (slice, v, u) // +X: u = z, v = y
    1 => (slice, v, u) // -X: u = z, v = y
    2 => (u, slice, v) // +Y: u = x, v = z
    3 => (u, slice, v) // -Y: u = x, v = z
    4 => (u, v, slice) // +Z: u = x, v = y
    _ => (u, v, slice) // -Z: u = x, v = y
  }
}

///|
fn face_normal_delta(normal : Int32) -> (Int32, Int32, Int32) {
  match normal {
    0 => (1, 0, 0)
    1 => (-1, 0, 0)
    2 => (0, 1, 0)
    3 => (0, -1, 0)
    4 => (0, 0, 1)
    _ => (0, 0, -1)
  }
}

///|
fn face_plane_vertex_pos(
  normal : Int32,
  slice : Int32,
  u : Int32,
  v : Int32,
) -> (Int32, Int32, Int32) {
  match normal {
    0 => (slice + 1, v, u)
    1 => (slice, v, u)
    2 => (u, slice + 1, v)
    3 => (u, slice, v)
    4 => (u, v, slice + 1)
    _ => (u, v, slice)
  }
}

///|
fn is_ao_occluder(cell : VoxelCell) -> Bool {
  cell.block_id != 0 && cell.pass == PASS_OPAQUE
}

///|
fn face_visible(cell : VoxelCell, nb : VoxelCell) -> Bool {
  if cell.block_id == 0 {
    return false
  }
  if cell.pass == PASS_OPAQUE {
    nb.block_id == 0 || nb.pass != PASS_OPAQUE
  } else if cell.pass == PASS_WATER {
    nb.block_id == 0 ||
    nb.pass == PASS_CUTOUT ||
    (nb.pass == PASS_WATER && nb.material != cell.material)
  } else {
    // Cutout: visible against air, water, or different cutout material
    nb.block_id == 0 ||
    nb.pass == PASS_WATER ||
    (nb.pass == PASS_CUTOUT && nb.material != cell.material)
  }
}

///|
fn clamp_light(v : Int32) -> Int32 {
  if v < 0 {
    0
  } else if v > 15 {
    15
  } else {
    v
  }
}

///|
fn neighbor_occ(
  sub : SubchunkView,
  normal : Int32,
  nb_slice : Int32,
  u : Int32,
  v : Int32,
) -> Bool {
  let (x, y, z) = face_coord(normal, nb_slice, u, v)
  is_ao_occluder(sub.get(x, y, z))
}

///|
fn sample_face(
  sub : SubchunkView,
  normal : Int32,
  slice : Int32,
  u : Int32,
  v : Int32,
) -> FaceSample? {
  let (x, y, z) = face_coord(normal, slice, u, v)
  let cell = sub.get(x, y, z)
  if cell.block_id == 0 {
    return None
  }
  let (dx, dy, dz) = face_normal_delta(normal)
  let nb = sub.get(x + dx, y + dy, z + dz)
  if !face_visible(cell, nb) {
    return None
  }
  let nb_slice = match normal {
    0 => slice + 1
    1 => slice - 1
    2 => slice + 1
    3 => slice - 1
    4 => slice + 1
    _ => slice - 1
  }
  let (ao00, ao10, ao11, ao01) = if cell.emissive != 0 ||
    cell.pass == PASS_WATER {
    (3, 3, 3, 3)
  } else {
    let um = neighbor_occ(sub, normal, nb_slice, u - 1, v)
    let up = neighbor_occ(sub, normal, nb_slice, u + 1, v)
    let vm = neighbor_occ(sub, normal, nb_slice, u, v - 1)
    let vp = neighbor_occ(sub, normal, nb_slice, u, v + 1)
    let c00 = neighbor_occ(sub, normal, nb_slice, u - 1, v - 1)
    let c10 = neighbor_occ(sub, normal, nb_slice, u + 1, v - 1)
    let c11 = neighbor_occ(sub, normal, nb_slice, u + 1, v + 1)
    let c01 = neighbor_occ(sub, normal, nb_slice, u - 1, v + 1)
    (
      vertex_ao_level(um, vm, c00),
      vertex_ao_level(up, vm, c10),
      vertex_ao_level(up, vp, c11),
      vertex_ao_level(um, vp, c01),
    )
  }
  let raw_bl = if cell.emissive != 0 && cell.block_light > nb.block_light {
    cell.block_light
  } else {
    nb.block_light
  }
  let raw_sl = if cell.pass != PASS_OPAQUE && cell.sky_light > nb.sky_light {
    cell.sky_light
  } else {
    nb.sky_light
  }
  Some({
    pass: cell.pass,
    material: cell.material,
    tiling: cell.tiling,
    shade: cell.shade,
    emissive: cell.emissive,
    ao00,
    ao10,
    ao11,
    ao01,
    block_light: clamp_light(raw_bl),
    sky_light: clamp_light(raw_sl),
  })
}

///|
fn can_merge_u(s : FaceSample) -> Bool {
  s.ao00 == s.ao10 && s.ao01 == s.ao11
}

///|
fn can_merge_v(s : FaceSample) -> Bool {
  s.ao00 == s.ao01 && s.ao10 == s.ao11
}

///|
fn push_quad(
  opaque_quads : Array[GreedyQuad],
  cutout_quads : Array[GreedyQuad],
  water_quads : Array[GreedyQuad],
  quad : GreedyQuad,
) -> Unit {
  if quad.pass == PASS_WATER {
    water_quads.push(quad)
  } else if quad.pass == PASS_CUTOUT {
    cutout_quads.push(quad)
  } else {
    opaque_quads.push(quad)
  }
}

///|
fn mesh_subchunk_impl(sub : SubchunkView, merge : Bool) -> GreedyMesh {
  let opaque_quads : Array[GreedyQuad] = []
  let cutout_quads : Array[GreedyQuad] = []
  let water_quads : Array[GreedyQuad] = []
  let mask : FixedArray[FaceSample?] = FixedArray::make(256, None)
  let done : FixedArray[Bool] = FixedArray::make(256, false)

  for normal = 0; normal < 6; normal = normal + 1 {
    for slice = 0; slice < SUBCHUNK_DIM; slice = slice + 1 {
      for v = 0; v < SUBCHUNK_DIM; v = v + 1 {
        let row_off = v * SUBCHUNK_DIM
        for u = 0; u < SUBCHUNK_DIM; u = u + 1 {
          mask[row_off + u] = sample_face(sub, normal, slice, u, v)
          done[row_off + u] = false
        }
      }
      for v = 0; v < SUBCHUNK_DIM; v = v + 1 {
        for u = 0; u < SUBCHUNK_DIM; u = u + 1 {
          let idx = v * SUBCHUNK_DIM + u
          if done[idx] {
            continue
          }
          match mask[idx] {
            None => continue
            Some(base) => {
              let mut w = 1
              let mut h = 1
              if merge {
                if can_merge_u(base) {
                  while u + w < SUBCHUNK_DIM {
                    let nidx = v * SUBCHUNK_DIM + (u + w)
                    if done[nidx] {
                      break
                    }
                    match mask[nidx] {
                      Some(other) if other == base => w = w + 1
                      _ => break
                    }
                  }
                }
                if can_merge_v(base) {
                  while v + h < SUBCHUNK_DIM {
                    let mut row_ok = true
                    for du = 0; du < w; du = du + 1 {
                      let nidx = (v + h) * SUBCHUNK_DIM + (u + du)
                      if done[nidx] {
                        row_ok = false
                        break
                      }
                      match mask[nidx] {
                        Some(other) if other == base => ()
                        _ => {
                          row_ok = false
                          break
                        }
                      }
                    }
                    if row_ok {
                      h = h + 1
                    } else {
                      break
                    }
                  }
                }
              }
              for dv = 0; dv < h; dv = dv + 1 {
                for du = 0; du < w; du = du + 1 {
                  done[(v + dv) * SUBCHUNK_DIM + (u + du)] = true
                }
              }
              let quad : GreedyQuad = {
                normal,
                slice,
                u0: u,
                v0: v,
                width: w,
                height: h,
                pass: base.pass,
                material: base.material,
                tiling: base.tiling,
                shade: base.shade,
                emissive: base.emissive,
                ao00: base.ao00,
                ao10: base.ao10,
                ao11: base.ao11,
                ao01: base.ao01,
                block_light: base.block_light,
                sky_light: base.sky_light,
              }
              push_quad(opaque_quads, cutout_quads, water_quads, quad)
            }
          }
        }
      }
    }
  }
  { opaque_quads, cutout_quads, water_quads }
}

///|
/// Greedy-meshes a 16×16×16 subchunk, merging adjacent coplanar faces only when
/// `(pass, material, tiling, shade, emissive, ao, block_light, sky_light)` match
/// and corner AO stays invariant across the merged span.
pub fn greedy_mesh(sub : SubchunkView) -> GreedyMesh {
  mesh_subchunk_impl(sub, true)
}

///|
/// Reference unmerged mesher over the exact same face extraction rules as
/// `greedy_mesh`, emitting one 1×1 quad per visible voxel face.
pub fn unmerged_mesh(sub : SubchunkView) -> GreedyMesh {
  mesh_subchunk_impl(sub, false)
}

///|
/// Computes the effective 12-bit packed atlas `tile` (`0..4095`) preserving both
/// `material` and `tiling` (`tiling == 0` maps directly to `material`; non-zero
/// `tiling` in `1..15` with `material` in `0..255` encodes `(tiling << 8) | material`).
pub fn GreedyQuad::effective_tile(self : GreedyQuad) -> Int32 {
  if self.tiling <= 0 {
    self.material
  } else if self.material >= 0 && self.material < 256 && self.tiling <= 15 {
    (self.tiling << 8) | self.material
  } else {
    (self.material + self.tiling) & 0xFFF
  }
}

///|
/// Computes the effective 2-bit vertex shade/AO level (`0..3`) combining
/// corner ambient occlusion with the quad's `shade` offset.
pub fn GreedyQuad::effective_ao(self : GreedyQuad, corner_ao : Int32) -> Int32 {
  let v = corner_ao - self.shade
  if v < 0 {
    0
  } else if v > 3 {
    3
  } else {
    v
  }
}

///|
/// Returns the 6 triangle vertices (2 CCW outward-facing triangles with AO
/// anisotropy diagonal selection) for a `GreedyQuad`.
pub fn GreedyQuad::triangle_vertices(self : GreedyQuad) -> Array[VertexAttrs] {
  let u1 = self.u0 + self.width
  let v1 = self.v0 + self.height
  let (x00, y00, z00) = face_plane_vertex_pos(
    self.normal,
    self.slice,
    self.u0,
    self.v0,
  )
  let (x10, y10, z10) = face_plane_vertex_pos(
    self.normal,
    self.slice,
    u1,
    self.v0,
  )
  let (x11, y11, z11) = face_plane_vertex_pos(self.normal, self.slice, u1, v1)
  let (x01, y01, z01) = face_plane_vertex_pos(
    self.normal,
    self.slice,
    self.u0,
    v1,
  )
  let eff_tile = self.effective_tile()
  let mk = (x : Int32, y : Int32, z : Int32, u : Int32, v : Int32, ao : Int32) => VertexAttrs::{
    x,
    y,
    z,
    normal: self.normal,
    ao: self.effective_ao(ao),
    u,
    v,
    emissive: self.emissive,
    tile: eff_tile,
    block_light: self.block_light,
    sky_light: self.sky_light,
    pass: self.pass,
  }
  let c00 = mk(x00, y00, z00, 0, 0, self.ao00)
  let c10 = mk(x10, y10, z10, self.width, 0, self.ao10)
  let c11 = mk(x11, y11, z11, self.width, self.height, self.ao11)
  let c01 = mk(x01, y01, z01, 0, self.height, self.ao01)

  // Outward CCW winding order per face normal:
  // +X (0), +Y (2), -Z (5): (c00, c01, c11, c10)
  // -X (1), -Y (3), +Z (4): (c00, c10, c11, c01)
  let (q0, q1, q2, q3) = match self.normal {
    0 | 2 | 5 => (c00, c01, c11, c10)
    _ => (c00, c10, c11, c01)
  }
  if q0.ao + q2.ao < q1.ao + q3.ao {
    [q1, q2, q3, q1, q3, q0]
  } else {
    [q0, q1, q2, q0, q2, q3]
  }
}

///|
/// Packs all quads of a given render pass (`PASS_OPAQUE`, `PASS_CUTOUT`,
/// `PASS_WATER`) into tightly packed 8-byte vertex buffers (`SC3-B-004`).
pub fn GreedyMesh::pack_pass_bytes(self : GreedyMesh, pass : Int32) -> Bytes? {
  let quads = if pass == PASS_WATER {
    self.water_quads
  } else if pass == PASS_CUTOUT {
    self.cutout_quads
  } else {
    self.opaque_quads
  }
  let verts : Array[VertexAttrs] = Array(capacity=quads.length() * 6)
  for q in quads {
    for v in q.triangle_vertices() {
      verts.push(v)
    }
  }
  pack_vertices_bytes(verts)
}

///|
/// Expands all quads in `self` back to per-voxel-face samples keyed by
/// `(normal, slice, u, v)`. Returns `None` if any two quads overlap.
pub fn GreedyMesh::expand_faces(
  self : GreedyMesh,
) -> Map[(Int32, Int32, Int32, Int32), FaceSample]? {
  let expanded : Map[(Int32, Int32, Int32, Int32), FaceSample] = Map([])
  for q in self.all_quads() {
    let sample : FaceSample = {
      pass: q.pass,
      material: q.material,
      tiling: q.tiling,
      shade: q.shade,
      emissive: q.emissive,
      ao00: q.ao00,
      ao10: q.ao10,
      ao11: q.ao11,
      ao01: q.ao01,
      block_light: q.block_light,
      sky_light: q.sky_light,
    }
    for dv = 0; dv < q.height; dv = dv + 1 {
      for du = 0; du < q.width; du = du + 1 {
        let key = (q.normal, q.slice, q.u0 + du, q.v0 + dv)
        if expanded.contains(key) {
          return None
        }
        expanded.set(key, sample)
      }
    }
  }
  Some(expanded)
}
