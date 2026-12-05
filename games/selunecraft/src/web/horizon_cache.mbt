///|
pub const DEFAULT_FULL_DETAIL_DISTANCE : Int32 = 8

///|
pub const DEFAULT_HORIZON_DISTANCE : Int32 = 32

///|
pub const HORIZON_CELLS_PER_AXIS : Int32 = 4

///|
pub const HORIZON_VERTS_PER_AXIS : Int32 = 5

///|
/// Number of floats in a reduced-detail horizon chunk mesh:
/// 4x4 quads * 2 triangles * 3 vertices * 3 floats (x, y, z) = 288.
pub const HORIZON_MESH_FLOATS : Int32 = 288

///|
priv struct HorizonEntry {
  mesh : Float32Buf
  west_border : FixedArray[Float]
  east_border : FixedArray[Float]
  north_border : FixedArray[Float]
  south_border : FixedArray[Float]
}

///|
/// Distant level-of-detail mesh cache kept independent from full-detail chunk
/// residency so chunks in the horizon band `(full_detail_distance, horizon_distance]`
/// continue drawing with matching border heights after full-detail eviction.
pub struct HorizonCache {
  priv full_detail_distance : Int32
  priv horizon_distance : Int32
  priv entries : Map[StreamChunkKey, HorizonEntry]
}

///|
pub fn HorizonCache::new(
  full_detail_distance? : Int32 = DEFAULT_FULL_DETAIL_DISTANCE,
  horizon_distance? : Int32 = DEFAULT_HORIZON_DISTANCE,
) -> HorizonCache {
  let eff_full = if full_detail_distance < 0 { 0 } else { full_detail_distance }
  let eff_horizon = if horizon_distance < eff_full {
    eff_full
  } else {
    horizon_distance
  }
  {
    full_detail_distance: eff_full,
    horizon_distance: eff_horizon,
    entries: Map([]),
  }
}

///|
pub fn HorizonCache::full_detail_distance(self : HorizonCache) -> Int32 {
  self.full_detail_distance
}

///|
pub fn HorizonCache::horizon_distance(self : HorizonCache) -> Int32 {
  self.horizon_distance
}

///|
pub fn HorizonCache::cached_count(self : HorizonCache) -> Int32 {
  self.entries.length()
}

///|
/// Returns `true` when `key` lies strictly beyond `full_detail_distance` and
/// within `horizon_distance` (default band `9..=32` chunks) of `player`.
pub fn HorizonCache::in_horizon_band(
  self : HorizonCache,
  player : StreamChunkKey,
  key : StreamChunkKey,
) -> Bool {
  let d = key.chebyshev_dist(player)
  d > self.full_detail_distance.to_int64() &&
  d <= self.horizon_distance.to_int64()
}

///|
fn is_finite_float(v : Float) -> Bool {
  let d = v.to_double()
  !d.is_nan() && !d.is_inf()
}

///|
fn sample_axis_index(step : Int32, grid_size : Int32) -> Int32 {
  if step <= 0 {
    0
  } else if step >= HORIZON_CELLS_PER_AXIS {
    grid_size - 1
  } else {
    step * (grid_size - 1) / HORIZON_CELLS_PER_AXIS
  }
}

///|
/// Builds and caches a reduced-detail 4x4-quad horizon mesh from a
/// `grid_size x grid_size` height grid (default 17x17 covering corners `0..=16`),
/// preserving exact border vertex heights on all four chunk edges.
pub fn HorizonCache::put_height_grid(
  self : HorizonCache,
  key : StreamChunkKey,
  heights : Array[Float],
  grid_size? : Int32 = 17,
) -> Bool {
  if grid_size < 2 || heights.length() != grid_size * grid_size {
    return false
  }
  for h in heights {
    if !is_finite_float(h) {
      return false
    }
  }
  let sampled = FixedArray::make(
    HORIZON_VERTS_PER_AXIS * HORIZON_VERTS_PER_AXIS,
    0.0F,
  )
  for gz in 0..<HORIZON_VERTS_PER_AXIS {
    let sz = sample_axis_index(gz, grid_size)
    for gx in 0..<HORIZON_VERTS_PER_AXIS {
      let sx = sample_axis_index(gx, grid_size)
      sampled[gz * HORIZON_VERTS_PER_AXIS + gx] = heights[sz * grid_size + sx]
    }
  }
  let west_border = FixedArray::make(HORIZON_VERTS_PER_AXIS, 0.0F)
  let east_border = FixedArray::make(HORIZON_VERTS_PER_AXIS, 0.0F)
  let north_border = FixedArray::make(HORIZON_VERTS_PER_AXIS, 0.0F)
  let south_border = FixedArray::make(HORIZON_VERTS_PER_AXIS, 0.0F)
  for i in 0..<HORIZON_VERTS_PER_AXIS {
    west_border[i] = sampled[i * HORIZON_VERTS_PER_AXIS]
    east_border[i] = sampled[i * HORIZON_VERTS_PER_AXIS + HORIZON_CELLS_PER_AXIS]
    north_border[i] = sampled[i]
    south_border[i] = sampled[HORIZON_CELLS_PER_AXIS * HORIZON_VERTS_PER_AXIS + i]
  }
  let verts = FixedArray::make(HORIZON_MESH_FLOATS, 0.0F)
  let base_x = key.cx.to_double() * 16.0
  let base_z = key.cz.to_double() * 16.0
  let mut cursor = 0
  for qz in 0..<HORIZON_CELLS_PER_AXIS {
    let z0 = Float::from_double(base_z + qz.to_double() * 4.0)
    let z1 = Float::from_double(base_z + (qz + 1).to_double() * 4.0)
    for qx in 0..<HORIZON_CELLS_PER_AXIS {
      let x0 = Float::from_double(base_x + qx.to_double() * 4.0)
      let x1 = Float::from_double(base_x + (qx + 1).to_double() * 4.0)
      let h00 = sampled[qz * HORIZON_VERTS_PER_AXIS + qx]
      let h10 = sampled[qz * HORIZON_VERTS_PER_AXIS + (qx + 1)]
      let h01 = sampled[(qz + 1) * HORIZON_VERTS_PER_AXIS + qx]
      let h11 = sampled[(qz + 1) * HORIZON_VERTS_PER_AXIS + (qx + 1)]
      // Triangle 1: (00, 01, 11)
      verts[cursor] = x0
      verts[cursor + 1] = h00
      verts[cursor + 2] = z0
      verts[cursor + 3] = x0
      verts[cursor + 4] = h01
      verts[cursor + 5] = z1
      verts[cursor + 6] = x1
      verts[cursor + 7] = h11
      verts[cursor + 8] = z1
      // Triangle 2: (00, 11, 10)
      verts[cursor + 9] = x0
      verts[cursor + 10] = h00
      verts[cursor + 11] = z0
      verts[cursor + 12] = x1
      verts[cursor + 13] = h11
      verts[cursor + 14] = z1
      verts[cursor + 15] = x1
      verts[cursor + 16] = h10
      verts[cursor + 17] = z0
      cursor += 18
    }
  }
  self.entries[key] = {
    mesh: float32_buf_from_fixed(verts),
    west_border,
    east_border,
    north_border,
    south_border,
  }
  true
}

///|
/// Returns the cached reduced-detail mesh for `key`, independent of full-detail
/// chunk residency.
pub fn HorizonCache::mesh_for(
  self : HorizonCache,
  key : StreamChunkKey,
) -> Float32Buf? {
  match self.entries.get(key) {
    Some(entry) => Some(entry.mesh)
    None => None
  }
}

///|
/// Removes a single entry from the horizon cache.
pub fn HorizonCache::remove(
  self : HorizonCache,
  key : StreamChunkKey,
) -> Unit {
  self.entries.remove(key)
}

///|
/// Prunes cached horizon meshes strictly beyond `horizon_distance` from `player`.
pub fn HorizonCache::prune_beyond_horizon(
  self : HorizonCache,
  player : StreamChunkKey,
) -> Int32 {
  let max_d = self.horizon_distance.to_int64()
  let stale : Array[StreamChunkKey] = []
  for key, _ in self.entries {
    if key.chebyshev_dist(player) > max_d {
      stale.push(key)
    }
  }
  for key in stale {
    self.entries.remove(key)
  }
  stale.length()
}

///|
/// Verifies that two orthogonally adjacent cached horizon chunks have identical
/// border heights along their shared edge (both in metadata and in emitted mesh vertices).
pub fn HorizonCache::border_heights_match(
  self : HorizonCache,
  a : StreamChunkKey,
  b : StreamChunkKey,
) -> Bool {
  let (ea, eb) = match (self.entries.get(a), self.entries.get(b)) {
    (Some(x), Some(y)) => (x, y)
    _ => return false
  }
  let dx = b.cx.to_int64() - a.cx.to_int64()
  let dz = b.cz.to_int64() - a.cz.to_int64()
  if dx == 1L && dz == 0L {
    let mesh_a = horizon_mesh_edge_heights(ea.mesh, 1)
    let mesh_b = horizon_mesh_edge_heights(eb.mesh, 0)
    for i in 0..<HORIZON_VERTS_PER_AXIS {
      if ea.east_border[i] != eb.west_border[i] ||
        mesh_a[i] != mesh_b[i] ||
        mesh_a[i] != ea.east_border[i] {
        return false
      }
    }
    true
  } else if dx == -1L && dz == 0L {
    self.border_heights_match(b, a)
  } else if dx == 0L && dz == 1L {
    let mesh_a = horizon_mesh_edge_heights(ea.mesh, 3)
    let mesh_b = horizon_mesh_edge_heights(eb.mesh, 2)
    for i in 0..<HORIZON_VERTS_PER_AXIS {
      if ea.south_border[i] != eb.north_border[i] ||
        mesh_a[i] != mesh_b[i] ||
        mesh_a[i] != ea.south_border[i] {
        return false
      }
    }
    true
  } else if dx == 0L && dz == -1L {
    self.border_heights_match(b, a)
  } else {
    false
  }
}

///|
/// Extracts the 5 corner vertex heights along one border of a horizon `Float32Buf`:
/// `edge = 0` west (`x=0`), `1` east (`x=16`), `2` north (`z=0`), `3` south (`z=16`).
pub fn horizon_mesh_edge_heights(
  mesh : Float32Buf,
  edge : Int32,
) -> Array[Float] {
  let out : Array[Float] = []
  if mesh.length() < HORIZON_MESH_FLOATS {
    return out
  }
  if edge == 0 {
    // West edge (qx = 0): qz=0..3 vertex 00 (offset +1), plus qz=3 vertex 01 (offset +4)
    for qz in 0..<HORIZON_CELLS_PER_AXIS {
      let quad_off = (qz * HORIZON_CELLS_PER_AXIS) * 18
      out.push(mesh.get(quad_off + 1))
    }
    let last_off = ((HORIZON_CELLS_PER_AXIS - 1) * HORIZON_CELLS_PER_AXIS) * 18
    out.push(mesh.get(last_off + 4))
  } else if edge == 1 {
    // East edge (qx = 3): qz=0..3 vertex 10 (offset +16), plus qz=3 vertex 11 (offset +7)
    for qz in 0..<HORIZON_CELLS_PER_AXIS {
      let quad_off = (qz * HORIZON_CELLS_PER_AXIS + (HORIZON_CELLS_PER_AXIS - 1)) *
        18
      out.push(mesh.get(quad_off + 16))
    }
    let last_off = ((HORIZON_CELLS_PER_AXIS - 1) * HORIZON_CELLS_PER_AXIS +
      (HORIZON_CELLS_PER_AXIS - 1)) *
      18
    out.push(mesh.get(last_off + 7))
  } else if edge == 2 {
    // North edge (qz = 0): qx=0..3 vertex 00 (offset +1), plus qx=3 vertex 10 (offset +16)
    for qx in 0..<HORIZON_CELLS_PER_AXIS {
      let quad_off = qx * 18
      out.push(mesh.get(quad_off + 1))
    }
    let last_off = (HORIZON_CELLS_PER_AXIS - 1) * 18
    out.push(mesh.get(last_off + 16))
  } else if edge == 3 {
    // South edge (qz = 3): qx=0..3 vertex 01 (offset +4), plus qx=3 vertex 11 (offset +7)
    for qx in 0..<HORIZON_CELLS_PER_AXIS {
      let quad_off = ((HORIZON_CELLS_PER_AXIS - 1) * HORIZON_CELLS_PER_AXIS + qx) *
        18
      out.push(mesh.get(quad_off + 4))
    }
    let last_off = ((HORIZON_CELLS_PER_AXIS - 1) * HORIZON_CELLS_PER_AXIS +
      (HORIZON_CELLS_PER_AXIS - 1)) *
      18
    out.push(mesh.get(last_off + 7))
  }
  out
}

///|
/// Returns all cached horizon chunks lying in the reduced-detail band
/// `(full_detail_distance, horizon_distance]` around `player` that are not
/// drawn at full detail.
pub fn HorizonCache::draw_list_for_frame(
  self : HorizonCache,
  player : StreamChunkKey,
  is_full_detail_resident : (StreamChunkKey) -> Bool,
) -> Array[(StreamChunkKey, Float32Buf)] {
  let keys : Array[StreamChunkKey] = []
  for key, _ in self.entries {
    if self.in_horizon_band(player, key) && !is_full_detail_resident(key) {
      keys.push(key)
    }
  }
  keys.sort_by((a, b) => Compare::compare(a, b))
  let out : Array[(StreamChunkKey, Float32Buf)] = []
  for key in keys {
    match self.entries.get(key) {
      Some(entry) => out.push((key, entry.mesh))
      None => ()
    }
  }
  out
}
