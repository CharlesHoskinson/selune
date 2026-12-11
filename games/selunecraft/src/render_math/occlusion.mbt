///|
/// Portal-based cave occlusion culling for SelûneCraft v3 (`SC3-B-005`, `SC3-B-011`).
///
/// Each 16×16×16 subchunk stores either:
/// - `Known(mask)`: a 21-bit symmetric 6×6 face-connectivity bitmask where
///   bits `0..5` record whether each face is open to the subchunk interior and
///   bits `6..20` record the 15 unordered face-to-face pass-through pairs.
/// - `Unknown`: portal connectivity is not yet known (e.g. unloaded neighbor),
///   which is treated conservatively so affected already-meshed subchunks remain
///   candidates for frustum culling rather than being falsely culled.

///|
pub const FACE_POS_X : Int32 = 0

///|
pub const FACE_NEG_X : Int32 = 1

///|
pub const FACE_POS_Y : Int32 = 2

///|
pub const FACE_NEG_Y : Int32 = 3

///|
pub const FACE_POS_Z : Int32 = 4

///|
pub const FACE_NEG_Z : Int32 = 5

///|
pub const PORTAL_NONE : UInt32 = 0U

///|
pub const PORTAL_ALL_OPEN : UInt32 = 0x1FFFFFU

///|
#derive(Eq, Compare, Hash, Debug)
pub(all) struct SubchunkKey {
  cx : Int32
  cy : Int32
  cz : Int32
}

///|
#derive(Eq, Debug)
pub(all) enum PortalState {
  Known(UInt32)
  Unknown
}

///|
pub struct PortalGraph {
  states : Map[SubchunkKey, PortalState]
  meshed : Map[SubchunkKey, Bool]
}

///|
pub fn PortalGraph::new() -> PortalGraph {
  { states: Map([]), meshed: Map([]) }
}

///|
pub fn PortalGraph::set_portal(
  self : PortalGraph,
  key : SubchunkKey,
  state : PortalState,
  meshed? : Bool = true,
) -> Unit {
  self.states.set(key, state)
  self.meshed.set(key, meshed)
}

///|
pub fn PortalGraph::state_of(
  self : PortalGraph,
  key : SubchunkKey,
) -> PortalState {
  match self.states.get(key) {
    Some(st) => st
    None => Unknown
  }
}

///|
pub fn PortalGraph::is_meshed(self : PortalGraph, key : SubchunkKey) -> Bool {
  match self.meshed.get(key) {
    Some(v) => v
    None => false
  }
}

///|
pub fn opposite_face(face : Int32) -> Int32 {
  match face {
    0 => 1
    1 => 0
    2 => 3
    3 => 2
    4 => 5
    _ => 4
  }
}

///|
pub fn neighbor_subchunk(key : SubchunkKey, face : Int32) -> SubchunkKey {
  match face {
    0 => { cx: key.cx + 1, cy: key.cy, cz: key.cz }
    1 => { cx: key.cx - 1, cy: key.cy, cz: key.cz }
    2 => { cx: key.cx, cy: key.cy + 1, cz: key.cz }
    3 => { cx: key.cx, cy: key.cy - 1, cz: key.cz }
    4 => { cx: key.cx, cy: key.cy, cz: key.cz + 1 }
    _ => { cx: key.cx, cy: key.cy, cz: key.cz - 1 }
  }
}

///|
/// Returns the single bit in the 21-bit 6×6 symmetric connectivity bitmask for
/// face pair `(a, b)`. Bits `0..5` encode diagonal entries `(f, f)` (face open
/// to the interior) and bits `6..20` encode unordered pairs `{a, b}` (`a != b`).
pub fn portal_pair_bit(a : Int32, b : Int32) -> UInt32 {
  if a < 0 || a > 5 || b < 0 || b > 5 {
    return 0U
  }
  if a == b {
    1U << a
  } else {
    let (lo, hi) = if a < b { (a, b) } else { (b, a) }
    let bit_idx = 6 + lo * (11 - lo) / 2 + (hi - lo - 1)
    1U << bit_idx
  }
}

///|
/// Marks a single boundary face as open to the interior of the subchunk.
pub fn portal_mask_open_face(mask : UInt32, face : Int32) -> UInt32 {
  mask | portal_pair_bit(face, face)
}

///|
/// Connects two boundary faces `a` and `b` in the portal mask (and marks both
/// faces open to the interior).
pub fn portal_mask_connect(mask : UInt32, a : Int32, b : Int32) -> UInt32 {
  mask |
  portal_pair_bit(a, b) |
  portal_pair_bit(a, a) |
  portal_pair_bit(b, b)
}

///|
/// Returns `true` if `face` is open to the interior of a subchunk with `mask`
/// (either explicitly via `(face, face)` or via any pair containing `face`).
pub fn portal_mask_face_open(mask : UInt32, face : Int32) -> Bool {
  if face < 0 || face > 5 {
    return false
  }
  if (mask & portal_pair_bit(face, face)) != 0U {
    return true
  }
  for other = 0; other < 6; other = other + 1 {
    if other != face && (mask & portal_pair_bit(face, other)) != 0U {
      return true
    }
  }
  false
}

///|
/// Returns `true` if sight entering through `enter_face` can exit through `exit_face`.
pub fn portal_mask_can_pass(
  mask : UInt32,
  enter_face : Int32,
  exit_face : Int32,
) -> Bool {
  if enter_face < 0 || enter_face > 5 || exit_face < 0 || exit_face > 5 {
    return false
  }
  (mask & portal_pair_bit(enter_face, exit_face)) != 0U
}

///|
/// Builds the exact 21-bit 6×6 portal connectivity bitmask for a 16×16×16
/// subchunk by flood-filling connected non-opaque voxel components.
pub fn portal_mask_from_voxels(
  is_opaque : (Int32, Int32, Int32) -> Bool,
) -> UInt32 {
  let visited : FixedArray[Bool] = FixedArray::make(4096, false)
  let queue : FixedArray[Int32] = FixedArray::make(4096, 0)
  let mut mask = PORTAL_NONE
  for start_y = 0; start_y < 16; start_y = start_y + 1 {
    for start_z = 0; start_z < 16; start_z = start_z + 1 {
      for start_x = 0; start_x < 16; start_x = start_x + 1 {
        let start_idx = (start_y << 8) | (start_z << 4) | start_x
        if visited[start_idx] || is_opaque(start_x, start_y, start_z) {
          continue
        }
        visited[start_idx] = true
        queue[0] = start_idx
        let mut head = 0
        let mut tail = 1
        let mut touched_faces = 0U
        while head < tail {
          let cur = queue[head]
          head = head + 1
          let x = cur & 15
          let z = (cur >> 4) & 15
          let y = (cur >> 8) & 15
          if x == 15 {
            touched_faces = touched_faces | (1U << FACE_POS_X)
          }
          if x == 0 {
            touched_faces = touched_faces | (1U << FACE_NEG_X)
          }
          if y == 15 {
            touched_faces = touched_faces | (1U << FACE_POS_Y)
          }
          if y == 0 {
            touched_faces = touched_faces | (1U << FACE_NEG_Y)
          }
          if z == 15 {
            touched_faces = touched_faces | (1U << FACE_POS_Z)
          }
          if z == 0 {
            touched_faces = touched_faces | (1U << FACE_NEG_Z)
          }
          if x + 1 < 16 {
            let ni = cur + 1
            if !visited[ni] && !is_opaque(x + 1, y, z) {
              visited[ni] = true
              queue[tail] = ni
              tail = tail + 1
            }
          }
          if x - 1 >= 0 {
            let ni = cur - 1
            if !visited[ni] && !is_opaque(x - 1, y, z) {
              visited[ni] = true
              queue[tail] = ni
              tail = tail + 1
            }
          }
          if z + 1 < 16 {
            let ni = cur + 16
            if !visited[ni] && !is_opaque(x, y, z + 1) {
              visited[ni] = true
              queue[tail] = ni
              tail = tail + 1
            }
          }
          if z - 1 >= 0 {
            let ni = cur - 16
            if !visited[ni] && !is_opaque(x, y, z - 1) {
              visited[ni] = true
              queue[tail] = ni
              tail = tail + 1
            }
          }
          if y + 1 < 16 {
            let ni = cur + 256
            if !visited[ni] && !is_opaque(x, y + 1, z) {
              visited[ni] = true
              queue[tail] = ni
              tail = tail + 1
            }
          }
          if y - 1 >= 0 {
            let ni = cur - 256
            if !visited[ni] && !is_opaque(x, y - 1, z) {
              visited[ni] = true
              queue[tail] = ni
              tail = tail + 1
            }
          }
        }
        if touched_faces != 0U {
          for a = 0; a < 6; a = a + 1 {
            if (touched_faces & (1U << a)) != 0U {
              mask = portal_mask_open_face(mask, a)
              for b = a + 1; b < 6; b = b + 1 {
                if (touched_faces & (1U << b)) != 0U {
                  mask = portal_mask_connect(mask, a, b)
                }
              }
            }
          }
        }
      }
    }
  }
  mask
}

///|
/// Frustum-visibility check for a 16×16×16 subchunk at `key`.
/// Uses `Int64` before multiplying by 16 so signed chunk coordinates past `±2^27`
/// do not wrap in `Int32`.
pub fn subchunk_visible(f : Frustum, key : SubchunkKey) -> Bool {
  let x0 = (key.cx.to_int64() * 16L).to_double()
  let y0 = (key.cy.to_int64() * 16L).to_double()
  let z0 = (key.cz.to_int64() * 16L).to_double()
  aabb_visible(f, x0, y0, z0, x0 + 16.0, y0 + 16.0, z0 + 16.0)
}

///|
/// Computes the sorted list of visible meshed subchunks from `camera` against
/// frustum `f` using BFS over portals (`SC3-B-005`, `SC3-B-011`).
///
/// Any subchunk provably unreachable through known closed portals is skipped.
/// Whenever BFS reaches an `Unknown` portal (`SC3-B-011`), that subchunk is
/// treated locally as conservatively open (`PORTAL_ALL_OPEN`) within the graph
/// bounds so affected in-frustum subchunks remain visible without disabling
/// portal culling for sealed regions behind known closed portals.
pub fn visible_subchunks(
  g : PortalGraph,
  camera : SubchunkKey,
  f : Frustum,
) -> Array[SubchunkKey] {
  if !f.valid {
    return []
  }

  let mut min_cx = camera.cx
  let mut max_cx = camera.cx
  let mut min_cy = camera.cy
  let mut max_cy = camera.cy
  let mut min_cz = camera.cz
  let mut max_cz = camera.cz
  for key, _ in g.states {
    if key.cx < min_cx {
      min_cx = key.cx
    }
    if key.cx > max_cx {
      max_cx = key.cx
    }
    if key.cy < min_cy {
      min_cy = key.cy
    }
    if key.cy > max_cy {
      max_cy = key.cy
    }
    if key.cz < min_cz {
      min_cz = key.cz
    }
    if key.cz > max_cz {
      max_cz = key.cz
    }
  }
  for key, _ in g.meshed {
    if key.cx < min_cx {
      min_cx = key.cx
    }
    if key.cx > max_cx {
      max_cx = key.cx
    }
    if key.cy < min_cy {
      min_cy = key.cy
    }
    if key.cy > max_cy {
      max_cy = key.cy
    }
    if key.cz < min_cz {
      min_cz = key.cz
    }
    if key.cz > max_cz {
      max_cz = key.cz
    }
  }

  let reachable : Map[SubchunkKey, Bool] = Map([])
  let visited_enter : Map[SubchunkKey, UInt32] = Map([])
  let queue : Array[(SubchunkKey, Int32)] = []
  let mut head = 0

  reachable.set(camera, true)
  match g.state_of(camera) {
    Unknown => {
      visited_enter.set(camera, 0x7FU)
      queue.push((camera, -1))
    }
    Known(_) => {
      visited_enter.set(camera, 1U << 6)
      queue.push((camera, -1))
    }
  }

  while head < queue.length() {
    let (cur, enter_face) = queue[head]
    head = head + 1
    let mask = match g.state_of(cur) {
      Unknown => PORTAL_ALL_OPEN
      Known(m) => m
    }
    for exit_face = 0; exit_face < 6; exit_face = exit_face + 1 {
      let can_exit = if enter_face < 0 {
        portal_mask_face_open(mask, exit_face)
      } else {
        exit_face != enter_face &&
        portal_mask_can_pass(mask, enter_face, exit_face)
      }
      if !can_exit {
        continue
      }
      let nb = neighbor_subchunk(cur, exit_face)
      if nb.cx < min_cx ||
        nb.cx > max_cx ||
        nb.cy < min_cy ||
        nb.cy > max_cy ||
        nb.cz < min_cz ||
        nb.cz > max_cz {
        continue
      }
      if !subchunk_visible(f, nb) {
        continue
      }
      reachable.set(nb, true)
      match g.state_of(nb) {
        Unknown => {
          let prev_bits = match visited_enter.get(nb) {
            Some(b) => b
            None => 0U
          }
          if (prev_bits & (1U << 6)) == 0U {
            visited_enter.set(nb, 0x7FU)
            queue.push((nb, -1))
          }
        }
        Known(_) => {
          let nb_enter = opposite_face(exit_face)
          let prev_bits = match visited_enter.get(nb) {
            Some(b) => b
            None => 0U
          }
          let bit = 1U << nb_enter
          if (prev_bits & bit) == 0U {
            visited_enter.set(nb, prev_bits | bit)
            queue.push((nb, nb_enter))
          }
        }
      }
    }
  }

  let out : Array[SubchunkKey] = []
  for key, _ in reachable {
    if g.is_meshed(key) && subchunk_visible(f, key) {
      out.push(key)
    }
  }
  out.sort()
  out
}
