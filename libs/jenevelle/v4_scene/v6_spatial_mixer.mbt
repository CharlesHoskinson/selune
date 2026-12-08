///|
/// Jenevelle v6 spatial math, counted dirty transforms, per-view frustum
/// culling, layer-filtered raycasting with dynamic BVH, LOD selection,
/// deterministic draw sorting, multi-action animation mixer, and conservative
/// posed bounds (`SWB6-001`..`SWB6-009`, `SWB6-064`, `SWB6-065`, `SWB6-069`).

///|
/// Maximum morph target count admitted by the v6 vertex deformation contract.
pub const V6_MAX_MORPH_TARGETS : Int = 32

///|
/// Active GPU backend clip-space depth convention (`SWB6-003`).
#derive(Eq, @debug.Debug)
pub(all) enum ClipDepthBackend {
  OpenGlNegOneToOne
  WebGpuZeroToOne
}

///|
/// Typed refusal errors for v6 spatial, projection, raycasting, LOD, and posed-bounds operations.
#derive(Eq, @debug.Debug)
pub(all) enum SpatialError {
  NonFiniteInput(String)
  InvalidProjectionParams(String)
  InvalidMatrix(String)
  InvalidBounds(String)
  InvalidRay(String)
  InvalidLodConfig(String)
  InvalidDrawItem(String)
  InvalidMorphConfig(String)
}

///|
/// Axis-aligned bounding box in 3D space (`SWB6-004`, `SWB6-006`, `SWB6-069`).
#derive(Eq, @debug.Debug)
pub(all) struct Aabb {
  min : Vec3
  max : Vec3
}

///|
pub fn Aabb::new(min : Vec3, max : Vec3) -> Result[Aabb, SpatialError] {
  if !min.is_finite() || !max.is_finite() {
    return Err(NonFiniteInput("Aabb::new"))
  }
  if min.x > max.x || min.y > max.y || min.z > max.z {
    return Err(InvalidBounds("Aabb min must be <= max on all axes"))
  }
  Ok({ min, max })
}

///|
pub fn Aabb::is_valid(self : Aabb) -> Bool {
  self.min.is_finite() &&
  self.max.is_finite() &&
  self.min.x <= self.max.x &&
  self.min.y <= self.max.y &&
  self.min.z <= self.max.z
}

///|
pub fn Aabb::union(self : Aabb, other : Aabb) -> Aabb {
  {
    min: {
      x: if self.min.x < other.min.x { self.min.x } else { other.min.x },
      y: if self.min.y < other.min.y { self.min.y } else { other.min.y },
      z: if self.min.z < other.min.z { self.min.z } else { other.min.z },
    },
    max: {
      x: if self.max.x > other.max.x { self.max.x } else { other.max.x },
      y: if self.max.y > other.max.y { self.max.y } else { other.max.y },
      z: if self.max.z > other.max.z { self.max.z } else { other.max.z },
    },
  }
}

///|
pub fn Aabb::intersects(self : Aabb, other : Aabb) -> Bool {
  self.min.x <= other.max.x &&
  self.max.x >= other.min.x &&
  self.min.y <= other.max.y &&
  self.max.y >= other.min.y &&
  self.min.z <= other.max.z &&
  self.max.z >= other.min.z
}

///|
pub fn Aabb::contains_point(self : Aabb, p : Vec3, tol? : Double = 1.0e-9) -> Bool {
  p.x >= self.min.x - tol &&
  p.x <= self.max.x + tol &&
  p.y >= self.min.y - tol &&
  p.y <= self.max.y + tol &&
  p.z >= self.min.z - tol &&
  p.z <= self.max.z + tol
}

///|
pub fn Aabb::center(self : Aabb) -> Vec3 {
  {
    x: 0.5 * (self.min.x + self.max.x),
    y: 0.5 * (self.min.y + self.max.y),
    z: 0.5 * (self.min.z + self.max.z),
  }
}

///|
pub fn Aabb::from_points(points : Array[Vec3]) -> Result[Aabb, SpatialError] {
  if points.length() == 0 {
    return Err(InvalidBounds("Aabb::from_points requires at least one point"))
  }
  let p0 = points[0]
  if !p0.is_finite() {
    return Err(NonFiniteInput("Aabb::from_points"))
  }
  let mut min_x = p0.x
  let mut min_y = p0.y
  let mut min_z = p0.z
  let mut max_x = p0.x
  let mut max_y = p0.y
  let mut max_z = p0.z
  for i = 1; i < points.length(); i = i + 1 {
    let p = points[i]
    if !p.is_finite() {
      return Err(NonFiniteInput("Aabb::from_points"))
    }
    if p.x < min_x {
      min_x = p.x
    }
    if p.x > max_x {
      max_x = p.x
    }
    if p.y < min_y {
      min_y = p.y
    }
    if p.y > max_y {
      max_y = p.y
    }
    if p.z < min_z {
      min_z = p.z
    }
    if p.z > max_z {
      max_z = p.z
    }
  }
  Ok({ min: Vec3::new(min_x, min_y, min_z), max: Vec3::new(max_x, max_y, max_z) })
}

///|
/// Computes the conservative axis-aligned bounding box enclosing all 8 transformed corners.
pub fn Aabb::transform_by_mat4(
  self : Aabb,
  mat : Mat4,
) -> Result[Aabb, SpatialError] {
  if !self.is_valid() {
    return Err(InvalidBounds("Aabb::transform_by_mat4 received invalid Aabb"))
  }
  if !v4_mat4_finite(mat) {
    return Err(InvalidMatrix("Aabb::transform_by_mat4 received non-finite Mat4"))
  }
  let xs = [self.min.x, self.max.x]
  let ys = [self.min.y, self.max.y]
  let zs = [self.min.z, self.max.z]
  let mut initialized = false
  let mut min_x = 0.0
  let mut min_y = 0.0
  let mut min_z = 0.0
  let mut max_x = 0.0
  let mut max_y = 0.0
  let mut max_z = 0.0
  for ix = 0; ix < 2; ix = ix + 1 {
    for iy = 0; iy < 2; iy = iy + 1 {
      for iz = 0; iz < 2; iz = iz + 1 {
        let p = mat.transform_point(Vec3::new(xs[ix], ys[iy], zs[iz]))
        if !p.is_finite() {
          return Err(NonFiniteInput("transformed AABB corner non-finite"))
        }
        if !initialized {
          min_x = p.x
          max_x = p.x
          min_y = p.y
          max_y = p.y
          min_z = p.z
          max_z = p.z
          initialized = true
        } else {
          if p.x < min_x {
            min_x = p.x
          }
          if p.x > max_x {
            max_x = p.x
          }
          if p.y < min_y {
            min_y = p.y
          }
          if p.y > max_y {
            max_y = p.y
          }
          if p.z < min_z {
            min_z = p.z
          }
          if p.z > max_z {
            max_z = p.z
          }
        }
      }
    }
  }
  Ok({ min: Vec3::new(min_x, min_y, min_z), max: Vec3::new(max_x, max_y, max_z) })
}

///|
fn vec3_cross(a : Vec3, b : Vec3) -> Vec3 {
  {
    x: a.y * b.z - a.z * b.y,
    y: a.z * b.x - a.x * b.z,
    z: a.x * b.y - a.y * b.x,
  }
}

///|
fn vec3_normalize_checked(v : Vec3) -> Vec3? {
  if !v.is_finite() {
    return None
  }
  let len_sq = v.length_sq()
  if !double_is_finite(len_sq) || len_sq <= 1.0e-24 {
    return None
  }
  let inv = 1.0 / len_sq.sqrt()
  let out = v.scale(inv)
  if out.is_finite() {
    Some(out)
  } else {
    None
  }
}

///|
// ============================================================================
// SWB6-001: Atomic Batch Graph Edits & SWB6-002: Counted Dirty Recomputation
// ============================================================================

///|
/// Detailed report returned by `evaluate_dirty_transforms_detailed` (`SWB6-002`).
#derive(Eq, @debug.Debug)
pub(all) struct DirtyTransformEvalReport {
  world_matrices : Array[Mat4]
  matrix_mul_count : Int
  recomputed_count : Int
  recomputed_node_indices : Array[Int]
  per_node_mul_counts : Array[Int]
}

///|
/// Returns a copy of the graph's committed cached world matrices without mutating dirty flags.
pub fn SceneGraph::cached_world_transforms(self : SceneGraph) -> Array[Mat4] {
  copy_mat4_array(self.cached_world)
}

///|
/// Atomically applies a batch of scene edits (`SWB6-001`).
/// If any edit creates a parent cycle, self-parent, duplicate node ID, invalid
/// parent/node reference, or non-finite transform, the entire batch (including
/// any valid edits preceding the failing edit) is rolled back and the prior
/// committed snapshot, revision, dirty flags, and cached world transforms remain
/// byte-for-byte identical.
pub fn SceneGraph::apply_edit_batch(
  self : SceneGraph,
  edits : Array[SceneEdit],
) -> Result[Int, SceneError] {
  self.apply_batch(edits)
}

///|
/// Top-level convenience wrapper for atomic batch graph edits (`SWB6-001`).
pub fn apply_edit_batch(
  graph : SceneGraph,
  edits : Array[SceneEdit],
) -> Result[Int, SceneError] {
  graph.apply_edit_batch(edits)
}

///|
/// Verifies that a failed batch left the graph's revision, snapshot, and packed
/// world transforms bit-for-bit identical to the preceding committed state (`SWB6-001`).
pub fn verify_atomic_batch_rollback(
  before_snapshot : SceneSnapshot,
  before_worlds : Array[Mat4],
  graph : SceneGraph,
) -> Bool {
  if graph.revision() != before_snapshot.revision {
    return false
  }
  if graph.snapshot() != before_snapshot {
    return false
  }
  let after_worlds = graph.cached_world_transforms()
  if after_worlds.length() != before_worlds.length() {
    return false
  }
  let before_packed = pack_world_matrices_f32(before_worlds)
  let after_packed = pack_world_matrices_f32(after_worlds)
  if before_packed.length() != after_packed.length() {
    return false
  }
  for i = 0; i < before_packed.length(); i = i + 1 {
    if before_packed[i].reinterpret_as_uint() !=
      after_packed[i].reinterpret_as_uint() {
      return false
    }
  }
  true
}

///|
/// Evaluates world matrices for dirty nodes and affected descendants only (`SWB6-002`),
/// returning `(world_matrices, matrix_mul_count)` plus per-node multiplication counts
/// so callers can verify clean sibling subtrees incur exactly `0` matrix multiplications.
pub fn SceneGraph::evaluate_dirty_transforms_detailed(
  self : SceneGraph,
) -> Result[DirtyTransformEvalReport, SceneError] {
  let n = self.snapshot.node_ids.length()
  propagate_dirty_in_topo_order(
    self.snapshot.parent_indices,
    self.topo_order,
    self.dirty,
  )
  let mut dirty_count = 0
  let mut clean_count = 0
  for i = 0; i < n; i = i + 1 {
    if self.dirty[i] {
      dirty_count = dirty_count + 1
    } else {
      clean_count = clean_count + 1
    }
  }
  let (budget_ok, expected_dirty_nodes, expected_clean_muls) = @v6p.dirty_subtree_mul_budget(
    n, dirty_count, clean_count,
  )
  if !budget_ok {
    return Err(NodeCountExceeded(n))
  }
  let staged_world = copy_mat4_array(self.cached_world)
  let per_node_mul_counts = Array::make(n, 0)
  let recomputed_node_indices : Array[Int] = []
  let mut matrix_mul_count = 0
  for u in self.topo_order {
    if !self.dirty[u] {
      continue
    }
    let local_m = match Mat4::from_trs(self.snapshot.local_trs[u]) {
      Some(m) => m
      None => return Err(NonFiniteTransform(node_idx=u))
    }
    let p = self.snapshot.parent_indices[u]
    let world_m = if p == -1 {
      local_m
    } else {
      matrix_mul_count = matrix_mul_count + 1
      per_node_mul_counts[u] = 1
      Mat4::mul(staged_world[p], local_m)
    }
    if !v4_mat4_finite(world_m) {
      return Err(NonFiniteTransform(node_idx=u))
    }
    staged_world[u] = world_m
    recomputed_node_indices.push(u)
  }
  if recomputed_node_indices.length() != expected_dirty_nodes ||
    matrix_mul_count > expected_dirty_nodes {
    return Err(ArrayLengthMismatch("dirty_subtree_mul_budget invariant violated"))
  }
  for i = 0; i < n; i = i + 1 {
    if !self.dirty[i] && per_node_mul_counts[i] != expected_clean_muls {
      return Err(
        ArrayLengthMismatch("clean sibling incurred non-zero matrix multiplies"),
      )
    }
  }
  for i = 0; i < n; i = i + 1 {
    self.cached_world[i] = staged_world[i]
    self.dirty[i] = false
  }
  Ok({
    world_matrices: copy_mat4_array(self.cached_world),
    matrix_mul_count,
    recomputed_count: recomputed_node_indices.length(),
    recomputed_node_indices,
    per_node_mul_counts,
  })
}

///|
/// Evaluates dirty nodes and descendants only, returning `(world_matrices, matrix_mul_count)` (`SWB6-002`).
pub fn SceneGraph::evaluate_dirty_transforms(
  self : SceneGraph,
) -> Result[(Array[Mat4], Int), SceneError] {
  match self.evaluate_dirty_transforms_detailed() {
    Ok(rep) => Ok((rep.world_matrices, rep.matrix_mul_count))
    Err(e) => Err(e)
  }
}

///|
/// Top-level convenience wrapper for counted dirty-subtree transform evaluation (`SWB6-002`).
pub fn evaluate_dirty_transforms(
  graph : SceneGraph,
) -> Result[(Array[Mat4], Int), SceneError] {
  graph.evaluate_dirty_transforms()
}

///|
// ============================================================================
// SWB6-003: Backend Clip-Depth Projection (OpenGL [-1, 1] and WebGPU [0, 1])
// ============================================================================

///|
/// Projects a 3D point `(p.x, p.y, p.z, 1.0)` through a projective 4x4 matrix,
/// returning `(ndc, clip_w)` when `clip_w` is finite and non-zero.
pub fn Mat4::transform_point_projective(
  self : Mat4,
  p : Vec3,
) -> (Vec3, Double)? {
  if !v4_mat4_finite(self) || !p.is_finite() {
    return None
  }
  let a = self.m
  let cx = a[0] * p.x + a[4] * p.y + a[8] * p.z + a[12]
  let cy = a[1] * p.x + a[5] * p.y + a[9] * p.z + a[13]
  let cz = a[2] * p.x + a[6] * p.y + a[10] * p.z + a[14]
  let cw = a[3] * p.x + a[7] * p.y + a[11] * p.z + a[15]
  if !double_is_finite(cw) || cw.abs() <= 1.0e-12 {
    return None
  }
  let inv_w = 1.0 / cw
  let ndc = Vec3::new(cx * inv_w, cy * inv_w, cz * inv_w)
  if ndc.is_finite() {
    Some((ndc, cw))
  } else {
    None
  }
}

///|
/// General 4x4 column-major matrix inversion via Gaussian elimination with partial pivoting.
/// Supports projective (view-projection) matrices for screen-ray unprojection.
pub fn Mat4::invert(self : Mat4) -> Mat4? {
  if !v4_mat4_finite(self) {
    return None
  }
  // Augmented 4x8 row-major matrix [A | I].
  let aug = FixedArray::make(32, 0.0)
  for row = 0; row < 4; row = row + 1 {
    for col = 0; col < 4; col = col + 1 {
      aug[row * 8 + col] = self.m[col * 4 + row]
    }
    aug[row * 8 + 4 + row] = 1.0
  }
  for col = 0; col < 4; col = col + 1 {
    let mut pivot_row = col
    let mut best_abs = aug[col * 8 + col].abs()
    for r = col + 1; r < 4; r = r + 1 {
      let cand = aug[r * 8 + col].abs()
      if cand > best_abs {
        best_abs = cand
        pivot_row = r
      }
    }
    if !double_is_finite(best_abs) || best_abs <= 1.0e-14 {
      return None
    }
    if pivot_row != col {
      for k = 0; k < 8; k = k + 1 {
        let tmp = aug[col * 8 + k]
        aug[col * 8 + k] = aug[pivot_row * 8 + k]
        aug[pivot_row * 8 + k] = tmp
      }
    }
    let inv_pivot = 1.0 / aug[col * 8 + col]
    for k = 0; k < 8; k = k + 1 {
      aug[col * 8 + k] = aug[col * 8 + k] * inv_pivot
    }
    for r = 0; r < 4; r = r + 1 {
      if r == col {
        continue
      }
      let factor = aug[r * 8 + col]
      if factor != 0.0 {
        for k = 0; k < 8; k = k + 1 {
          aug[r * 8 + k] = aug[r * 8 + k] - factor * aug[col * 8 + k]
        }
      }
    }
  }
  let out = Array::make(16, 0.0)
  for col = 0; col < 4; col = col + 1 {
    for row = 0; row < 4; row = row + 1 {
      let v = aug[row * 8 + 4 + col]
      if !double_is_finite(v) {
        return None
      }
      out[col * 4 + row] = v
    }
  }
  Some({ m: out })
}

///|
/// Right-handed camera view matrix looking from `eye` toward `target` (down `-Z`).
pub fn look_at_view_matrix(
  eye : Vec3,
  target : Vec3,
  up : Vec3,
) -> Result[Mat4, SpatialError] {
  if !eye.is_finite() || !target.is_finite() || !up.is_finite() {
    return Err(NonFiniteInput("look_at_view_matrix"))
  }
  let forward = match vec3_normalize_checked(target.sub(eye)) {
    Some(v) => v
    None =>
      return Err(
        InvalidProjectionParams("look_at eye and target must be distinct"),
      )
  }
  let up_n = match vec3_normalize_checked(up) {
    Some(v) => v
    None => return Err(InvalidProjectionParams("look_at up must be non-zero"))
  }
  let side = match vec3_normalize_checked(vec3_cross(forward, up_n)) {
    Some(v) => v
    None =>
      return Err(
        InvalidProjectionParams("look_at up must not be collinear with forward"),
      )
  }
  let true_up = vec3_cross(side, forward)
  let m = Array::make(16, 0.0)
  m[0] = side.x
  m[4] = side.y
  m[8] = side.z
  m[12] = -side.dot(eye)
  m[1] = true_up.x
  m[5] = true_up.y
  m[9] = true_up.z
  m[13] = -true_up.dot(eye)
  m[2] = -forward.x
  m[6] = -forward.y
  m[10] = -forward.z
  m[14] = forward.dot(eye)
  m[15] = 1.0
  Ok({ m, })
}

///|
/// Builds a right-handed perspective projection matrix mapping view-space
/// `z in [-near, -far]` to `[-1, +1]` on OpenGL or `[0, +1]` on WebGPU (`SWB6-003`).
/// Uses deterministic pure-arithmetic trig (`det_sin`/`det_cos`) for cross-target parity.
pub fn perspective_projection(
  fov_y_rad : Double,
  aspect : Double,
  near : Double,
  far : Double,
  backend : ClipDepthBackend,
) -> Result[Mat4, SpatialError] {
  if !double_is_finite(fov_y_rad) ||
    !double_is_finite(aspect) ||
    !double_is_finite(near) ||
    !double_is_finite(far) {
    return Err(NonFiniteInput("perspective_projection"))
  }
  if fov_y_rad <= 0.0 ||
    fov_y_rad >= DET_PI ||
    aspect <= 0.0 ||
    near <= 0.0 ||
    far <= near {
    return Err(
      InvalidProjectionParams(
        "perspective_projection requires 0 < fov_y < PI, aspect > 0, 0 < near < far",
      ),
    )
  }
  let half = fov_y_rad * 0.5
  let s = det_sin(half)
  let c = det_cos(half)
  if s.abs() <= 1.0e-12 {
    return Err(InvalidProjectionParams("perspective fov_y too small"))
  }
  let f = c / s
  let inv_range = 1.0 / (far - near)
  let m = Array::make(16, 0.0)
  m[0] = f / aspect
  m[5] = f
  m[11] = -1.0
  match backend {
    OpenGlNegOneToOne => {
      m[10] = -(far + near) * inv_range
      m[14] = -(2.0 * far * near) * inv_range
    }
    WebGpuZeroToOne => {
      m[10] = -far * inv_range
      m[14] = -(far * near) * inv_range
    }
  }
  let mat : Mat4 = { m, }
  if !v4_mat4_finite(mat) {
    return Err(InvalidMatrix("perspective_projection overflow"))
  }
  Ok(mat)
}

///|
/// Builds a right-handed orthographic projection matrix mapping view-space
/// `z in [-near, -far]` to `[-1, +1]` on OpenGL or `[0, +1]` on WebGPU (`SWB6-003`).
pub fn orthographic_projection(
  left : Double,
  right : Double,
  bottom : Double,
  top : Double,
  near : Double,
  far : Double,
  backend : ClipDepthBackend,
) -> Result[Mat4, SpatialError] {
  if !double_is_finite(left) ||
    !double_is_finite(right) ||
    !double_is_finite(bottom) ||
    !double_is_finite(top) ||
    !double_is_finite(near) ||
    !double_is_finite(far) {
    return Err(NonFiniteInput("orthographic_projection"))
  }
  if right <= left || top <= bottom || far <= near {
    return Err(
      InvalidProjectionParams(
        "orthographic_projection requires left < right, bottom < top, near < far",
      ),
    )
  }
  let inv_w = 1.0 / (right - left)
  let inv_h = 1.0 / (top - bottom)
  let inv_d = 1.0 / (far - near)
  let m = Array::make(16, 0.0)
  m[0] = 2.0 * inv_w
  m[5] = 2.0 * inv_h
  m[12] = -(right + left) * inv_w
  m[13] = -(top + bottom) * inv_h
  m[15] = 1.0
  match backend {
    OpenGlNegOneToOne => {
      m[10] = -2.0 * inv_d
      m[14] = -(far + near) * inv_d
    }
    WebGpuZeroToOne => {
      m[10] = -inv_d
      m[14] = -near * inv_d
    }
  }
  let mat : Mat4 = { m, }
  if !v4_mat4_finite(mat) {
    return Err(InvalidMatrix("orthographic_projection overflow"))
  }
  Ok(mat)
}

///|
/// Projects a point through `view_proj` into normalized device coordinates (`SWB6-003`).
pub fn project_point_to_ndc(
  view_proj : Mat4,
  point : Vec3,
) -> Result[Vec3, SpatialError] {
  match view_proj.transform_point_projective(point) {
    Some((ndc, _)) => Ok(ndc)
    None =>
      Err(
        InvalidProjectionParams(
          "project_point_to_ndc produced degenerate or non-finite projection",
        ),
      )
  }
}

///|
// ============================================================================
// SWB6-004: Per-View Frustum Culling (Camera or Shadow Cascade/Spot View)
// ============================================================================

///|
/// Inward-pointing normalized frustum clip plane (`dot(normal, p) + d >= 0` is inside).
#derive(Eq, @debug.Debug)
pub(all) struct FrustumPlane {
  normal : Vec3
  d : Double
}

///|
/// Six clip planes extracted from any camera or shadow view-projection matrix (`SWB6-004`).
/// Plane order: `[Left, Right, Bottom, Top, Near, Far]`.
#derive(Eq, @debug.Debug)
pub(all) struct ViewFrustum {
  planes : Array[FrustumPlane]
}

///|
/// Candidate world-space renderable tested against a view frustum (`SWB6-004`).
#derive(Eq, @debug.Debug)
pub(all) struct CullCandidate {
  object_id : Int
  world_bounds : Aabb
  layer_mask : UInt
}

///|
fn normalize_frustum_plane(
  a : Double,
  b : Double,
  c : Double,
  d : Double,
) -> Result[FrustumPlane, SpatialError] {
  let len_sq = a * a + b * b + c * c
  if !double_is_finite(len_sq) || !double_is_finite(d) || len_sq <= 1.0e-24 {
    return Err(InvalidMatrix("degenerate frustum plane in view-projection matrix"))
  }
  let inv = 1.0 / len_sq.sqrt()
  Ok({ normal: Vec3::new(a * inv, b * inv, c * inv), d: d * inv })
}

///|
/// Extracts 6 normalized inward-pointing frustum planes from any column-major
/// view-projection matrix (camera view OR shadow cascade/spot view independently)
/// respecting the backend clip-Z convention (`SWB6-004`).
pub fn extract_frustum_planes(
  view_proj : Mat4,
  backend : ClipDepthBackend,
) -> Result[ViewFrustum, SpatialError] {
  if !v4_mat4_finite(view_proj) {
    return Err(InvalidMatrix("extract_frustum_planes received non-finite Mat4"))
  }
  let m = view_proj.m
  // Rows of column-major matrix M:
  let r0x = m[0]
  let r0y = m[4]
  let r0z = m[8]
  let r0w = m[12]
  let r1x = m[1]
  let r1y = m[5]
  let r1z = m[9]
  let r1w = m[13]
  let r2x = m[2]
  let r2y = m[6]
  let r2z = m[10]
  let r2w = m[14]
  let r3x = m[3]
  let r3y = m[7]
  let r3z = m[11]
  let r3w = m[15]

  let left = match
    normalize_frustum_plane(r3x + r0x, r3y + r0y, r3z + r0z, r3w + r0w) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  let right = match
    normalize_frustum_plane(r3x - r0x, r3y - r0y, r3z - r0z, r3w - r0w) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  let bottom = match
    normalize_frustum_plane(r3x + r1x, r3y + r1y, r3z + r1z, r3w + r1w) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  let top = match
    normalize_frustum_plane(r3x - r1x, r3y - r1y, r3z - r1z, r3w - r1w) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  let near = match backend {
    OpenGlNegOneToOne =>
      match
        normalize_frustum_plane(r3x + r2x, r3y + r2y, r3z + r2z, r3w + r2w) {
        Ok(p) => p
        Err(e) => return Err(e)
      }
    WebGpuZeroToOne =>
      match normalize_frustum_plane(r2x, r2y, r2z, r2w) {
        Ok(p) => p
        Err(e) => return Err(e)
      }
  }
  let far = match
    normalize_frustum_plane(r3x - r2x, r3y - r2y, r3z - r2z, r3w - r2w) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  Ok({ planes: [left, right, bottom, top, near, far] })
}

///|
/// Conservative world-space AABB vs frustum test (`SWB6-004`).
/// Returns `false` only if the entire AABB lies strictly outside at least one plane.
pub fn ViewFrustum::intersects_aabb(self : ViewFrustum, aabb : Aabb) -> Bool {
  if !aabb.is_valid() {
    return false
  }
  for plane in self.planes {
    let px = if plane.normal.x >= 0.0 { aabb.max.x } else { aabb.min.x }
    let py = if plane.normal.y >= 0.0 { aabb.max.y } else { aabb.min.y }
    let pz = if plane.normal.z >= 0.0 { aabb.max.z } else { aabb.min.z }
    let signed_dist = plane.normal.x * px +
      plane.normal.y * py +
      plane.normal.z * pz +
      plane.d
    if signed_dist < -1.0e-9 {
      return false
    }
  }
  true
}

///|
/// Independently culls candidates for any view (camera pass, directional CSM cascade,
/// or spot shadow pass) using extracted frustum planes and an optional visibility mask (`SWB6-004`).
pub fn cull_candidates_for_view(
  view_proj : Mat4,
  backend : ClipDepthBackend,
  candidates : Array[CullCandidate],
  active_layer_mask? : UInt = 0xFFFFFFFFU,
) -> Result[Array[Int], SpatialError] {
  let frustum = match extract_frustum_planes(view_proj, backend) {
    Ok(f) => f
    Err(e) => return Err(e)
  }
  let visible : Array[Int] = []
  for c in candidates {
    if !c.world_bounds.is_valid() {
      return Err(InvalidBounds("cull candidate has invalid world_bounds"))
    }
    if (c.layer_mask & active_layer_mask) == 0U {
      continue
    }
    if frustum.intersects_aabb(c.world_bounds) {
      visible.push(c.object_id)
    }
  }
  Ok(visible)
}

///|
// ============================================================================
// SWB6-005 & SWB6-006: Layer-Filtered World Raycaster & Dynamic BVH
// ============================================================================

///|
/// Normalized world-space ray bounded by `[t_min, t_max]` (`SWB6-005`, `SWB6-006`).
#derive(Eq, @debug.Debug)
pub(all) struct Ray {
  origin : Vec3
  direction : Vec3
  t_min : Double
  t_max : Double
}

///|
pub fn Ray::new(
  origin : Vec3,
  direction : Vec3,
  t_min? : Double = 0.0,
  t_max? : Double = 1.0e30,
) -> Result[Ray, SpatialError] {
  if !origin.is_finite() ||
    !direction.is_finite() ||
    !double_is_finite(t_min) ||
    !double_is_finite(t_max) {
    return Err(NonFiniteInput("Ray::new"))
  }
  if t_min < 0.0 || t_max < t_min {
    return Err(InvalidRay("Ray requires 0 <= t_min <= t_max"))
  }
  let dir = match vec3_normalize_checked(direction) {
    Some(d) => d
    None => return Err(InvalidRay("Ray direction must be non-zero"))
  }
  Ok({ origin, direction: dir, t_min, t_max })
}

///|
/// Unprojects a normalized device coordinate `(ndc_x, ndc_y)` through an inverse
/// view-projection matrix into a normalized world-space ray (`SWB6-005`).
pub fn unproject_screen_ray(
  ndc_x : Double,
  ndc_y : Double,
  inv_view_proj : Mat4,
  backend : ClipDepthBackend,
) -> Result[Ray, SpatialError] {
  if !double_is_finite(ndc_x) || !double_is_finite(ndc_y) {
    return Err(NonFiniteInput("unproject_screen_ray"))
  }
  let near_z = match backend {
    OpenGlNegOneToOne => -1.0
    WebGpuZeroToOne => 0.0
  }
  let near_pt = match
    inv_view_proj.transform_point_projective(Vec3::new(ndc_x, ndc_y, near_z)) {
    Some((p, _)) => p
    None =>
      return Err(InvalidMatrix("unproject_screen_ray failed on near point"))
  }
  let far_pt = match
    inv_view_proj.transform_point_projective(Vec3::new(ndc_x, ndc_y, 1.0)) {
    Some((p, _)) => p
    None =>
      return Err(InvalidMatrix("unproject_screen_ray failed on far point"))
  }
  Ray::new(near_pt, far_pt.sub(near_pt))
}

///|
/// Distance-ordered ray intersection hit record (`SWB6-005`, `SWB6-006`).
#derive(Eq, @debug.Debug)
pub(all) struct RayHit {
  object_id : Int
  primitive_id : Int
  instance_id : Int
  distance : Double
  point : Vec3
}

///|
/// World-space triangle primitive carrying stable object, primitive, instance, and layer identifiers.
#derive(Eq, @debug.Debug)
pub(all) struct RayTrianglePrimitive {
  object_id : Int
  primitive_id : Int
  instance_id : Int
  layer_mask : UInt
  v0 : Vec3
  v1 : Vec3
  v2 : Vec3
}

///|
pub fn RayTrianglePrimitive::bounds(self : RayTrianglePrimitive) -> Aabb {
  let min_x = if self.v0.x < self.v1.x {
    if self.v0.x < self.v2.x { self.v0.x } else { self.v2.x }
  } else if self.v1.x < self.v2.x {
    self.v1.x
  } else {
    self.v2.x
  }
  let min_y = if self.v0.y < self.v1.y {
    if self.v0.y < self.v2.y { self.v0.y } else { self.v2.y }
  } else if self.v1.y < self.v2.y {
    self.v1.y
  } else {
    self.v2.y
  }
  let min_z = if self.v0.z < self.v1.z {
    if self.v0.z < self.v2.z { self.v0.z } else { self.v2.z }
  } else if self.v1.z < self.v2.z {
    self.v1.z
  } else {
    self.v2.z
  }
  let max_x = if self.v0.x > self.v1.x {
    if self.v0.x > self.v2.x { self.v0.x } else { self.v2.x }
  } else if self.v1.x > self.v2.x {
    self.v1.x
  } else {
    self.v2.x
  }
  let max_y = if self.v0.y > self.v1.y {
    if self.v0.y > self.v2.y { self.v0.y } else { self.v2.y }
  } else if self.v1.y > self.v2.y {
    self.v1.y
  } else {
    self.v2.y
  }
  let max_z = if self.v0.z > self.v1.z {
    if self.v0.z > self.v2.z { self.v0.z } else { self.v2.z }
  } else if self.v1.z > self.v2.z {
    self.v1.z
  } else {
    self.v2.z
  }
  { min: Vec3::new(min_x, min_y, min_z), max: Vec3::new(max_x, max_y, max_z) }
}

///|
pub fn RayTrianglePrimitive::centroid(self : RayTrianglePrimitive) -> Vec3 {
  let inv3 = 1.0 / 3.0
  {
    x: (self.v0.x + self.v1.x + self.v2.x) * inv3,
    y: (self.v0.y + self.v1.y + self.v2.y) * inv3,
    z: (self.v0.z + self.v1.z + self.v2.z) * inv3,
  }
}

///|
/// Transforms triangle primitives by a world matrix (e.g., on pose or transform revision commit).
pub fn transform_triangles_by_mat4(
  primitives : Array[RayTrianglePrimitive],
  mat : Mat4,
) -> Array[RayTrianglePrimitive] {
  let out : Array[RayTrianglePrimitive] = []
  for p in primitives {
    out.push({
      ..p,
      v0: mat.transform_point(p.v0),
      v1: mat.transform_point(p.v1),
      v2: mat.transform_point(p.v2),
    })
  }
  out
}

///|
/// Slab-method ray-AABB intersection returning `Some(t_enter)` within `[ray.t_min, ray.t_max]`.
/// Uses a conservative `1e-9` pad so triangles lying directly on AABB faces are never clipped.
pub fn ray_intersects_aabb(ray : Ray, aabb : Aabb) -> Double? {
  let eps = 1.0e-9
  let mut tmin = ray.t_min
  let mut tmax = ray.t_max
  let mins = [aabb.min.x - eps, aabb.min.y - eps, aabb.min.z - eps]
  let maxs = [aabb.max.x + eps, aabb.max.y + eps, aabb.max.z + eps]
  let orig = [ray.origin.x, ray.origin.y, ray.origin.z]
  let dir = [ray.direction.x, ray.direction.y, ray.direction.z]
  for axis = 0; axis < 3; axis = axis + 1 {
    let d = dir[axis]
    if d.abs() <= 1.0e-15 {
      if orig[axis] < mins[axis] || orig[axis] > maxs[axis] {
        return None
      }
    } else {
      let inv_d = 1.0 / d
      let mut t0 = (mins[axis] - orig[axis]) * inv_d
      let mut t1 = (maxs[axis] - orig[axis]) * inv_d
      if t0 > t1 {
        let tmp = t0
        t0 = t1
        t1 = tmp
      }
      if t0 > tmin {
        tmin = t0
      }
      if t1 < tmax {
        tmax = t1
      }
      if tmax < tmin {
        return None
      }
    }
  }
  Some(tmin)
}

///|
/// Double-sided Möller-Trumbore ray-triangle intersection returning `Some((distance, point))`.
pub fn ray_intersects_triangle(
  ray : Ray,
  v0 : Vec3,
  v1 : Vec3,
  v2 : Vec3,
) -> (Double, Vec3)? {
  let e1 = v1.sub(v0)
  let e2 = v2.sub(v0)
  let h = vec3_cross(ray.direction, e2)
  let det = e1.dot(h)
  if det.abs() <= 1.0e-12 {
    return None
  }
  let inv_det = 1.0 / det
  let s = ray.origin.sub(v0)
  let u = inv_det * s.dot(h)
  if u < -1.0e-9 || u > 1.0 + 1.0e-9 {
    return None
  }
  let q = vec3_cross(s, e1)
  let v = inv_det * ray.direction.dot(q)
  if v < -1.0e-9 || u + v > 1.0 + 1.0e-9 {
    return None
  }
  let t = inv_det * e2.dot(q)
  if !double_is_finite(t) || t < ray.t_min || t > ray.t_max {
    return None
  }
  let pt = ray.origin.add(ray.direction.scale(t))
  if !pt.is_finite() {
    return None
  }
  Some((t, pt))
}

///|
fn ray_hit_comes_before(a : RayHit, b : RayHit) -> Bool {
  if a.distance != b.distance {
    return a.distance < b.distance
  }
  if a.object_id != b.object_id {
    return a.object_id < b.object_id
  }
  if a.instance_id != b.instance_id {
    return a.instance_id < b.instance_id
  }
  a.primitive_id < b.primitive_id
}

///|
fn sort_ray_hits_deterministic(hits : Array[RayHit]) -> Unit {
  let n = hits.length()
  for i = 1; i < n; i = i + 1 {
    let key = hits[i]
    let mut j = i
    while j > 0 && ray_hit_comes_before(key, hits[j - 1]) {
      hits[j] = hits[j - 1]
      j = j - 1
    }
    hits[j] = key
  }
}

///|
/// Exhaustive layer-filtered ray-triangle intersection oracle returning hits in
/// deterministic non-decreasing distance order (`SWB6-005`, `SWB6-006`).
pub fn raycast_exhaustive(
  ray : Ray,
  primitives : Array[RayTrianglePrimitive],
  active_layer_mask : UInt,
) -> Array[RayHit] {
  let hits : Array[RayHit] = []
  for p in primitives {
    if (p.layer_mask & active_layer_mask) == 0U {
      continue
    }
    match ray_intersects_triangle(ray, p.v0, p.v1, p.v2) {
      Some((dist, pt)) =>
        hits.push({
          object_id: p.object_id,
          primitive_id: p.primitive_id,
          instance_id: p.instance_id,
          distance: dist,
          point: pt,
        })
      None => ()
    }
  }
  sort_ray_hits_deterministic(hits)
  hits
}

///|
/// Exhaustive layer-filtered ray-AABB intersection returning distance-ordered hits (`SWB6-005`).
pub fn raycast_aabb_exhaustive(
  ray : Ray,
  candidates : Array[CullCandidate],
  active_layer_mask : UInt,
) -> Array[RayHit] {
  let hits : Array[RayHit] = []
  for c in candidates {
    if (c.layer_mask & active_layer_mask) == 0U || !c.world_bounds.is_valid() {
      continue
    }
    match ray_intersects_aabb(ray, c.world_bounds) {
      Some(dist) =>
        hits.push({
          object_id: c.object_id,
          primitive_id: 0,
          instance_id: 0,
          distance: dist,
          point: ray.origin.add(ray.direction.scale(dist)),
        })
      None => ()
    }
  }
  sort_ray_hits_deterministic(hits)
  hits
}

///|
#derive(Eq, @debug.Debug)
struct BvhNode {
  bounds : Aabb
  left : Int
  right : Int
  start : Int
  count : Int
  layer_mask_union : UInt
}

///|
/// Dynamic bounding-volume hierarchy supporting deterministic top-down builds,
/// O(N) bottom-up refits, full rebuilds, and layer-masked raycasting matching
/// `raycast_exhaustive` identically across pose and geometry edits (`SWB6-005`, `SWB6-006`).
pub struct DynamicBvh {
  priv mut primitives : Array[RayTrianglePrimitive]
  priv mut nodes : Array[BvhNode]
  priv mut prim_order : Array[Int]
  priv mut revision : Int
}

///|
fn copy_triangles(
  src : Array[RayTrianglePrimitive],
) -> Array[RayTrianglePrimitive] {
  let out : Array[RayTrianglePrimitive] = []
  for p in src {
    out.push(p)
  }
  out
}

///|
fn centroid_axis_value(c : Vec3, axis : Int) -> Double {
  if axis == 0 {
    c.x
  } else if axis == 1 {
    c.y
  } else {
    c.z
  }
}

///|
fn sort_prim_slice_by_axis(
  prim_order : Array[Int],
  centroids : Array[Vec3],
  start : Int,
  end : Int,
  axis : Int,
) -> Unit {
  for i = start + 1; i < end; i = i + 1 {
    let key_idx = prim_order[i]
    let key_val = centroid_axis_value(centroids[key_idx], axis)
    let mut j = i
    while j > start {
      let prev_idx = prim_order[j - 1]
      let prev_val = centroid_axis_value(centroids[prev_idx], axis)
      let comes_before = if key_val != prev_val {
        key_val < prev_val
      } else {
        key_idx < prev_idx
      }
      if !comes_before {
        break
      }
      prim_order[j] = prev_idx
      j = j - 1
    }
    prim_order[j] = key_idx
  }
}

///|
fn build_bvh_recursive(
  primitives : Array[RayTrianglePrimitive],
  prim_bounds : Array[Aabb],
  centroids : Array[Vec3],
  prim_order : Array[Int],
  nodes : Array[BvhNode],
  start : Int,
  end : Int,
) -> Int {
  let node_idx = nodes.length()
  let count = end - start
  let first_p = prim_order[start]
  let mut bounds = prim_bounds[first_p]
  let mut mask_union = primitives[first_p].layer_mask
  let c0 = centroids[first_p]
  let mut cmin_x = c0.x
  let mut cmin_y = c0.y
  let mut cmin_z = c0.z
  let mut cmax_x = c0.x
  let mut cmax_y = c0.y
  let mut cmax_z = c0.z
  for i = start + 1; i < end; i = i + 1 {
    let pi = prim_order[i]
    bounds = bounds.union(prim_bounds[pi])
    mask_union = mask_union | primitives[pi].layer_mask
    let c = centroids[pi]
    if c.x < cmin_x {
      cmin_x = c.x
    }
    if c.x > cmax_x {
      cmax_x = c.x
    }
    if c.y < cmin_y {
      cmin_y = c.y
    }
    if c.y > cmax_y {
      cmax_y = c.y
    }
    if c.z < cmin_z {
      cmin_z = c.z
    }
    if c.z > cmax_z {
      cmax_z = c.z
    }
  }
  // Reserve preorder slot so parent index < child indices for bottom-up refit.
  nodes.push({
    bounds,
    left: -1,
    right: -1,
    start,
    count,
    layer_mask_union: mask_union,
  })
  if count <= 2 {
    return node_idx
  }
  let ex = cmax_x - cmin_x
  let ey = cmax_y - cmin_y
  let ez = cmax_z - cmin_z
  let axis = if ex >= ey && ex >= ez {
    0
  } else if ey >= ez {
    1
  } else {
    2
  }
  sort_prim_slice_by_axis(prim_order, centroids, start, end, axis)
  let mid = start + count / 2
  let left = build_bvh_recursive(
    primitives, prim_bounds, centroids, prim_order, nodes, start, mid,
  )
  let right = build_bvh_recursive(
    primitives, prim_bounds, centroids, prim_order, nodes, mid, end,
  )
  nodes[node_idx] = {
    bounds,
    left,
    right,
    start: 0,
    count: 0,
    layer_mask_union: mask_union,
  }
  node_idx
}

///|
/// Builds a deterministic dynamic BVH over `primitives` at `revision` (`SWB6-006`).
pub fn DynamicBvh::build(
  primitives : Array[RayTrianglePrimitive],
  revision? : Int = 0,
) -> DynamicBvh {
  let copied = copy_triangles(primitives)
  let n = copied.length()
  let nodes : Array[BvhNode] = []
  let prim_order : Array[Int] = []
  if n > 0 {
    let prim_bounds : Array[Aabb] = []
    let centroids : Array[Vec3] = []
    for i = 0; i < n; i = i + 1 {
      prim_order.push(i)
      prim_bounds.push(copied[i].bounds())
      centroids.push(copied[i].centroid())
    }
    ignore(
      build_bvh_recursive(
        copied, prim_bounds, centroids, prim_order, nodes, 0, n,
      ),
    )
  }
  { primitives: copied, nodes, prim_order, revision }
}

///|
pub fn DynamicBvh::revision(self : DynamicBvh) -> Int {
  self.revision
}

///|
pub fn DynamicBvh::primitive_count(self : DynamicBvh) -> Int {
  self.primitives.length()
}

///|
pub fn DynamicBvh::node_count(self : DynamicBvh) -> Int {
  self.nodes.length()
}

///|
/// Fully rebuilds the BVH for updated geometry or pose revision (`SWB6-006`).
pub fn DynamicBvh::rebuild(
  self : DynamicBvh,
  updated_primitives : Array[RayTrianglePrimitive],
  new_revision : Int,
) -> Unit {
  let fresh = DynamicBvh::build(updated_primitives, revision=new_revision)
  self.primitives = fresh.primitives
  self.nodes = fresh.nodes
  self.prim_order = fresh.prim_order
  self.revision = fresh.revision
}

///|
/// Refits existing BVH bounds and layer masks bottom-up after vertex/pose edits (`SWB6-006`).
/// Automatically falls back to a full rebuild if the primitive count changed.
pub fn DynamicBvh::refit(
  self : DynamicBvh,
  updated_primitives : Array[RayTrianglePrimitive],
  new_revision : Int,
) -> Unit {
  if updated_primitives.length() != self.primitives.length() {
    self.rebuild(updated_primitives, new_revision)
    return
  }
  self.primitives = copy_triangles(updated_primitives)
  self.revision = new_revision
  let node_count = self.nodes.length()
  if node_count == 0 {
    return
  }
  // Because build_bvh_recursive allocates nodes in preorder, children always have
  // strictly larger indices than their parent; scanning in reverse refits bottom-up.
  let mut idx = node_count - 1
  while idx >= 0 {
    let node = self.nodes[idx]
    if node.count > 0 {
      let p0 = self.prim_order[node.start]
      let mut b = self.primitives[p0].bounds()
      let mut m = self.primitives[p0].layer_mask
      for k = 1; k < node.count; k = k + 1 {
        let pk = self.prim_order[node.start + k]
        b = b.union(self.primitives[pk].bounds())
        m = m | self.primitives[pk].layer_mask
      }
      self.nodes[idx] = { ..node, bounds: b, layer_mask_union: m }
    } else {
      let ln = self.nodes[node.left]
      let rn = self.nodes[node.right]
      self.nodes[idx] = {
        ..node,
        bounds: ln.bounds.union(rn.bounds),
        layer_mask_union: ln.layer_mask_union | rn.layer_mask_union,
      }
    }
    idx = idx - 1
  }
}

///|
/// Queries the BVH with a layer-filtered world ray, returning distance-ordered hits
/// identical to `raycast_exhaustive` (`SWB6-005`, `SWB6-006`).
pub fn DynamicBvh::raycast(
  self : DynamicBvh,
  ray : Ray,
  active_layer_mask : UInt,
) -> Array[RayHit] {
  let hits : Array[RayHit] = []
  if self.nodes.length() == 0 {
    return hits
  }
  let stack : Array[Int] = [0]
  while stack.length() > 0 {
    let idx = stack.pop().unwrap()
    let node = self.nodes[idx]
    if (node.layer_mask_union & active_layer_mask) == 0U {
      continue
    }
    match ray_intersects_aabb(ray, node.bounds) {
      None => continue
      Some(_) => ()
    }
    if node.count > 0 {
      for k = 0; k < node.count; k = k + 1 {
        let p = self.primitives[self.prim_order[node.start + k]]
        if (p.layer_mask & active_layer_mask) == 0U {
          continue
        }
        match ray_intersects_triangle(ray, p.v0, p.v1, p.v2) {
          Some((dist, pt)) =>
            hits.push({
              object_id: p.object_id,
              primitive_id: p.primitive_id,
              instance_id: p.instance_id,
              distance: dist,
              point: pt,
            })
          None => ()
        }
      }
    } else {
      stack.push(node.right)
      stack.push(node.left)
    }
  }
  sort_ray_hits_deterministic(hits)
  hits
}

///|
// ============================================================================
// SWB6-007: Layers & Distance LOD Selection
// ============================================================================

///|
/// Configured level-of-detail tier with activation distance threshold and 32-bit layer mask (`SWB6-007`).
#derive(Eq, @debug.Debug)
pub(all) struct LodTier {
  tier_id : Int
  min_distance : Double
  layer_mask : UInt
}

///|
/// Selects the configured visible LOD tier for `view_distance` and `active_layer_mask`,
/// skipping any tier whose visibility layer mask is disabled in the active view (`SWB6-007`).
/// Tiers must be provided with non-negative finite `min_distance` in non-decreasing order.
pub fn select_lod_tier(
  tiers : Array[LodTier],
  view_distance : Double,
  active_layer_mask : UInt,
) -> Result[LodTier?, SpatialError] {
  if !double_is_finite(view_distance) || view_distance < 0.0 {
    return Err(
      InvalidLodConfig("view_distance must be finite and >= 0.0"),
    )
  }
  for i = 0; i < tiers.length(); i = i + 1 {
    let t = tiers[i]
    if !double_is_finite(t.min_distance) || t.min_distance < 0.0 {
      return Err(
        InvalidLodConfig("LodTier min_distance must be finite and >= 0.0"),
      )
    }
    if i > 0 && t.min_distance < tiers[i - 1].min_distance {
      return Err(
        InvalidLodConfig("LodTier list must be ordered by non-decreasing min_distance"),
      )
    }
  }
  let mut selected : LodTier? = None
  for tier in tiers {
    if tier.min_distance > view_distance {
      break
    }
    if (tier.layer_mask & active_layer_mask) == 0U {
      continue
    }
    match selected {
      None => selected = Some(tier)
      Some(cur) =>
        if tier.min_distance > cur.min_distance ||
          (tier.min_distance == cur.min_distance && tier.tier_id < cur.tier_id) {
          selected = Some(tier)
        }
    }
  }
  Ok(selected)
}

///|
/// Evaluates distance between `camera_pos` and `object_pos`, applies `object_layer_mask`,
/// and resolves the active visible LOD tier (`SWB6-007`).
pub fn select_lod_tier_for_positions(
  tiers : Array[LodTier],
  object_layer_mask : UInt,
  camera_pos : Vec3,
  object_pos : Vec3,
  active_layer_mask : UInt,
) -> Result[LodTier?, SpatialError] {
  if !camera_pos.is_finite() || !object_pos.is_finite() {
    return Err(NonFiniteInput("select_lod_tier_for_positions"))
  }
  if (object_layer_mask & active_layer_mask) == 0U {
    return Ok(None)
  }
  let dist = camera_pos.distance(object_pos)
  select_lod_tier(tiers, dist, active_layer_mask)
}

///|
// ============================================================================
// SWB6-008: Deterministic Rational Frame Timeline Clock
// ============================================================================

///|
fn abs_i64(v : Int64) -> Int64 {
  if v < 0L { -v } else { v }
}

///|
fn gcd_i64(a : Int64, b : Int64) -> Int64 {
  let mut x = abs_i64(a)
  let mut y = abs_i64(b)
  while y != 0L {
    let r = x % y
    x = y
    y = r
  }
  if x == 0L { 1L } else { x }
}

///|
/// Reduces a positive-denominator rational clock to lowest terms to prevent `Int64` overflow.
pub fn normalize_rational_clock(
  clock : RationalClock,
) -> Result[RationalClock, AnimationError] {
  if clock.den <= 0L {
    return Err(InvalidClockDenominator(clock.den))
  }
  if clock.num < 0L {
    return Err(NegativeSampleTime(clock.num, clock.den))
  }
  if clock.num == 0L {
    return Ok(RationalClock::zero())
  }
  let g = gcd_i64(clock.num, clock.den)
  Ok({ num: clock.num / g, den: clock.den / g })
}

///|
/// Deterministic rational timeline supporting fractional tick increments, pause/resume,
/// and exact seek without reading any host wall clock (`SWB6-008`).
pub struct RationalTimelineClock {
  priv mut current : RationalClock
  priv mut paused : Bool
  priv mut tick_revision : Int
}

///|
pub fn RationalTimelineClock::new() -> RationalTimelineClock {
  { current: RationalClock::zero(), paused: false, tick_revision: 0 }
}

///|
pub fn RationalTimelineClock::current_time(
  self : RationalTimelineClock,
) -> RationalClock {
  self.current
}

///|
pub fn RationalTimelineClock::is_paused(self : RationalTimelineClock) -> Bool {
  self.paused
}

///|
pub fn RationalTimelineClock::revision(self : RationalTimelineClock) -> Int {
  self.tick_revision
}

///|
pub fn RationalTimelineClock::pause(self : RationalTimelineClock) -> Unit {
  self.paused = true
}

///|
pub fn RationalTimelineClock::resume_clock(
  self : RationalTimelineClock,
) -> Unit {
  self.paused = false
}

///|
///|
/// Checked deterministic rational tick advance delegating directly to the proved
/// `v6_proofs::rational_tick_advance_checked` kernel (`SWB6-008`).
pub fn advance_rational_tick_checked(
  tick_num : Int,
  tick_den : Int,
  step : Int,
) -> Result[RationalClock, AnimationError] {
  let (ok, next_num, next_den) = @v6p.rational_tick_advance_checked(
    tick_num, tick_den, step,
  )
  if !ok {
    if tick_den <= 0 {
      return Err(InvalidClockDenominator(tick_den.to_int64()))
    }
    return Err(NegativeSampleTime(tick_num.to_int64(), tick_den.to_int64()))
  }
  normalize_rational_clock(
    RationalClock::new(next_num.to_int64(), next_den.to_int64()),
  )
}

///|
pub fn RationalTimelineClock::advance(
  self : RationalTimelineClock,
  dt : RationalClock,
) -> Result[RationalClock, AnimationError] {
  let ndt = match normalize_rational_clock(dt) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if self.paused {
    return Ok(self.current)
  }
  let g = gcd_i64(self.current.den, ndt.den)
  let cur_scale = ndt.den / g
  let dt_scale = self.current.den / g
  let common_den = dt_scale * ndt.den
  let cur_num_scaled = self.current.num * cur_scale
  let step_scaled = ndt.num * dt_scale
  let i32_max = 2147483647L
  let summed = if cur_num_scaled >= 0L &&
    cur_num_scaled <= i32_max &&
    common_den > 0L &&
    common_den <= i32_max &&
    step_scaled >= 0L &&
    step_scaled <= i32_max {
    let (ok, next_num, next_den) = @v6p.rational_tick_advance_checked(
      cur_num_scaled.to_int(),
      common_den.to_int(),
      step_scaled.to_int(),
    )
    if ok {
      RationalClock::new(next_num.to_int64(), next_den.to_int64())
    } else {
      RationalClock::add(self.current, ndt)
    }
  } else {
    RationalClock::add(self.current, ndt)
  }
  let reduced = match normalize_rational_clock(summed) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  self.current = reduced
  self.tick_revision = self.tick_revision + 1
  Ok(self.current)
}

///|
pub fn RationalTimelineClock::seek(
  self : RationalTimelineClock,
  target : RationalClock,
) -> Result[RationalClock, AnimationError] {
  let reduced = match normalize_rational_clock(target) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  self.current = reduced
  self.tick_revision = self.tick_revision + 1
  Ok(self.current)
}

///|
// ============================================================================
// SWB6-009: Deterministic Draw Sorting & Steady-State GPU State Cache
// ============================================================================

///|
/// Draw pass ordering class (`SWB6-009`).
#derive(Eq, @debug.Debug)
pub(all) enum DrawPassKind {
  Opaque
  Blended
}

///|
/// Draw call descriptor sorted deterministically prior to GPU submission (`SWB6-009`).
#derive(Eq, @debug.Debug)
pub(all) struct DrawSortItem {
  stable_id : Int
  pass_kind : DrawPassKind
  view_depth : Double
  pipeline_key : Int
  material_key : Int
}

///|
fn draw_item_comes_before(a : DrawSortItem, b : DrawSortItem) -> Bool {
  match (a.pass_kind, b.pass_kind) {
    (Opaque, Blended) => true
    (Blended, Opaque) => false
    (Opaque, Opaque) =>
      if a.view_depth != b.view_depth {
        a.view_depth < b.view_depth
      } else {
        a.stable_id < b.stable_id
      }
    (Blended, Blended) =>
      if a.view_depth != b.view_depth {
        a.view_depth > b.view_depth
      } else {
        a.stable_id < b.stable_id
      }
  }
}

///|
/// Deterministically sorts draw calls (`SWB6-009`):
/// - Opaque draws before blended draws
/// - Opaque draws sorted front-to-back (`view_depth` ascending)
/// - Blended draws sorted back-to-front (`view_depth` descending)
/// - Equal-depth ties broken deterministically by `stable_id` ascending.
pub fn sort_draw_items(
  items : Array[DrawSortItem],
) -> Result[Array[DrawSortItem], SpatialError] {
  let out : Array[DrawSortItem] = []
  for item in items {
    if !double_is_finite(item.view_depth) {
      return Err(
        InvalidDrawItem(
          "draw item " + item.stable_id.to_string() + " has non-finite view_depth",
        ),
      )
    }
    out.push(item)
  }
  let n = out.length()
  for i = 1; i < n; i = i + 1 {
    let key = out[i]
    let mut j = i
    while j > 0 && draw_item_comes_before(key, out[j - 1]) {
      out[j] = out[j - 1]
      j = j - 1
    }
    out[j] = key
  }
  Ok(out)
}

///|
/// Telemetry returned by submitting sorted draws through `DrawStateCache` (`SWB6-009`).
#derive(Eq, @debug.Debug)
pub(all) struct DrawSubmitStats {
  draws_submitted : Int
  state_calls_emitted : Int
  state_calls_elided : Int
}

///|
/// Tracks active pipeline/material bindings to elide redundant state calls in steady state (`SWB6-009`).
pub struct DrawStateCache {
  priv mut bound_pipeline : Int?
  priv mut bound_material : Int?
}

///|
pub fn DrawStateCache::new() -> DrawStateCache {
  { bound_pipeline: None, bound_material: None }
}

///|
pub fn DrawStateCache::invalidate(self : DrawStateCache) -> Unit {
  self.bound_pipeline = None
  self.bound_material = None
}

///|
/// Submits `items`, emitting state transitions only when pipeline or material bindings change.
pub fn DrawStateCache::submit_frame(
  self : DrawStateCache,
  items : Array[DrawSortItem],
) -> DrawSubmitStats {
  let mut emitted = 0
  let mut elided = 0
  for item in items {
    match self.bound_pipeline {
      Some(p) if p == item.pipeline_key => elided = elided + 1
      _ => {
        self.bound_pipeline = Some(item.pipeline_key)
        emitted = emitted + 1
      }
    }
    match self.bound_material {
      Some(m) if m == item.material_key => elided = elided + 1
      _ => {
        self.bound_material = Some(item.material_key)
        emitted = emitted + 1
      }
    }
  }
  {
    draws_submitted: items.length(),
    state_calls_emitted: emitted,
    state_calls_elided: elided,
  }
}

///|
/// Audits whether the cache matches external live GPU bindings (`SWB6-009` negative control).
pub fn DrawStateCache::verify_synchronized(
  self : DrawStateCache,
  live_pipeline : Int?,
  live_material : Int?,
) -> Bool {
  self.bound_pipeline == live_pipeline && self.bound_material == live_material
}

///|
// ============================================================================
// SWB6-064 & SWB6-065: TRS Clip Sampling & Multi-Action Animation Mixer
// ============================================================================

///|
/// Playback loop mode for animation clips and mixer actions (`SWB6-065`).
#derive(Eq, @debug.Debug)
pub(all) enum LoopMode {
  ClampOnce
  Repeat
  PingPong
}

///|
/// Maps an arbitrary non-negative rational time onto `[0, duration]` according to `loop_mode`.
pub fn map_clip_time(
  sample_time : RationalClock,
  duration : RationalClock,
  loop_mode : LoopMode,
) -> Result[RationalClock, AnimationError] {
  let t = match normalize_rational_clock(sample_time) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let d = match normalize_rational_clock(duration) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if d.num == 0L {
    return Ok(RationalClock::zero())
  }
  let t_scaled = t.num * d.den
  let d_scaled = d.num * t.den
  let common_den = t.den * d.den
  match loop_mode {
    ClampOnce =>
      if t_scaled <= 0L {
        Ok(RationalClock::zero())
      } else if t_scaled >= d_scaled {
        Ok(d)
      } else {
        Ok(t)
      }
    Repeat => {
      let rem = t_scaled % d_scaled
      normalize_rational_clock({ num: rem, den: common_den })
    }
    PingPong => {
      let two_d = d_scaled * 2L
      let rem = t_scaled % two_d
      let mapped = if rem <= d_scaled { rem } else { two_d - rem }
      normalize_rational_clock({ num: mapped, den: common_den })
    }
  }
}

///|
fn eval_quat_track_v6(
  track : QuatTrack,
  sample_time : RationalClock,
) -> Result[Quat, AnimationError] {
  let n = track.times.length()
  if RationalClock::compare(sample_time, track.times[0]) <= 0 {
    let raw = match track.mode {
      CubicSpline => track.values[1]
      Step | Linear => track.values[0]
    }
    return match raw.normalize() {
      Some(q) => Ok(q)
      None => Err(ZeroQuaternion("v6 quat track start"))
    }
  }
  if RationalClock::compare(sample_time, track.times[n - 1]) >= 0 {
    let raw = match track.mode {
      CubicSpline => track.values[(n - 1) * 3 + 1]
      Step | Linear => track.values[n - 1]
    }
    return match raw.normalize() {
      Some(q) => Ok(q)
      None => Err(ZeroQuaternion("v6 quat track end"))
    }
  }
  let k = find_segment_index(track.times, sample_time)
  let t0_clk = track.times[k]
  let t1_clk = track.times[k + 1]
  if RationalClock::compare(sample_time, t0_clk) == 0 {
    let raw = match track.mode {
      CubicSpline => track.values[k * 3 + 1]
      Step | Linear => track.values[k]
    }
    return match raw.normalize() {
      Some(q) => Ok(q)
      None => Err(ZeroQuaternion("v6 quat track key"))
    }
  }
  match track.mode {
    Step =>
      match track.values[k].normalize() {
        Some(q) => Ok(q)
        None => Err(ZeroQuaternion("v6 quat step key"))
      }
    Linear => {
      let t0 = t0_clk.to_seconds()
      let t1 = t1_clk.to_seconds()
      let dt = t1 - t0
      let raw_s = (sample_time.to_seconds() - t0) / dt
      let s = if raw_s < 0.0 {
        0.0
      } else if raw_s > 1.0 {
        1.0
      } else {
        raw_s
      }
      // Quat::slerp enforces shortest-arc hemisphere alignment on antipodal sign flips.
      match Quat::slerp(track.values[k], track.values[k + 1], s) {
        Some(q) => Ok(q)
        None => Err(ZeroQuaternion("v6 quat slerp degenerate"))
      }
    }
    CubicSpline => {
      let t0 = t0_clk.to_seconds()
      let t1 = t1_clk.to_seconds()
      let dt = t1 - t0
      let raw_s = (sample_time.to_seconds() - t0) / dt
      let s = if raw_s < 0.0 {
        0.0
      } else if raw_s > 1.0 {
        1.0
      } else {
        raw_s
      }
      let s2 = s * s
      let s3 = s2 * s
      let h00 = 2.0 * s3 - 3.0 * s2 + 1.0
      let h10 = (s3 - 2.0 * s2 + s) * dt
      let h01 = -2.0 * s3 + 3.0 * s2
      let h11 = (s3 - s2) * dt
      let vk = track.values[k * 3 + 1]
      let bk = track.values[k * 3 + 2]
      let an0 = track.values[(k + 1) * 3 + 0]
      let vn0 = track.values[(k + 1) * 3 + 1]
      // Shortest-arc hemisphere alignment prevents long-arc spin on antipodal sign flips.
      let dot_v = vk.x * vn0.x + vk.y * vn0.y + vk.z * vn0.z + vk.w * vn0.w
      let (vn, an) = if dot_v < 0.0 {
        (
          Quat::new(-vn0.x, -vn0.y, -vn0.z, -vn0.w),
          Quat::new(-an0.x, -an0.y, -an0.z, -an0.w),
        )
      } else {
        (vn0, an0)
      }
      let raw : Quat = {
        x: h00 * vk.x + h10 * bk.x + h01 * vn.x + h11 * an.x,
        y: h00 * vk.y + h10 * bk.y + h01 * vn.y + h11 * an.y,
        z: h00 * vk.z + h10 * bk.z + h01 * vn.z + h11 * an.z,
        w: h00 * vk.w + h10 * bk.w + h01 * vn.w + h11 * an.w,
      }
      match raw.normalize() {
        Some(q) => Ok(q)
        None => Err(ZeroQuaternion("v6 quat cubicspline degenerate"))
      }
    }
  }
}

///|
/// Samples a glTF `AnimationClip` (STEP, LINEAR, CUBICSPLINE, including unnamed clips)
/// at rational time `sample_time` under `loop_mode` with shortest-arc antipodal quaternion handling (`SWB6-064`).
pub fn sample_clip_v6(
  clip : AnimationClip,
  rest_trs : Array[Trs],
  sample_time : RationalClock,
  loop_mode? : LoopMode = ClampOnce,
) -> Result[Pose, AnimationError] {
  match validate_sample_time(sample_time) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let n = rest_trs.length()
  let out_trs : Array[Trs] = []
  for i = 0; i < n; i = i + 1 {
    let r = rest_trs[i]
    if !r.translation.is_finite() ||
      !r.rotation.is_finite() ||
      !r.scale.is_finite() {
      return Err(NonFiniteTransform("rest_trs[" + i.to_string() + "]"))
    }
    let nq = match r.rotation.normalize() {
      Some(q) => q
      None => return Err(ZeroQuaternion("rest_trs[" + i.to_string() + "]"))
    }
    out_trs.push({ translation: r.translation, rotation: nq, scale: r.scale })
  }
  match validate_clip(clip, n) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let mapped_time = match map_clip_time(sample_time, clip.duration, loop_mode) {
    Ok(mt) => mt
    Err(e) => return Err(e)
  }
  for t in clip.translation_tracks {
    let v = match eval_vec3_track(t, mapped_time) {
      Ok(val) => val
      Err(e) => return Err(e)
    }
    let cur = out_trs[t.node_idx]
    out_trs[t.node_idx] = { ..cur, translation: v }
  }
  for t in clip.rotation_tracks {
    let q = match eval_quat_track_v6(t, mapped_time) {
      Ok(val) => val
      Err(e) => return Err(e)
    }
    let cur = out_trs[t.node_idx]
    out_trs[t.node_idx] = { ..cur, rotation: q }
  }
  for t in clip.scale_tracks {
    let v = match eval_vec3_track(t, mapped_time) {
      Ok(val) => val
      Err(e) => return Err(e)
    }
    let cur = out_trs[t.node_idx]
    out_trs[t.node_idx] = { ..cur, scale: v }
  }
  for i = 0; i < n; i = i + 1 {
    if !v4_trs_valid(out_trs[i]) {
      return Err(NonFiniteTransform("sampled v6 pose[" + i.to_string() + "]"))
    }
  }
  Ok({ clip_id: clip.clip_id, sample_time: mapped_time, local_trs: out_trs })
}

///|
fn canonical_quat_hemisphere(q : Quat) -> Quat {
  // Enforce canonical sign (first non-zero component positive) so antipodal +q and -q
  // serialize to bit-identical pose bytes across targets.
  let flip = if q.w.abs() > 1.0e-12 {
    q.w < 0.0
  } else if q.z.abs() > 1.0e-12 {
    q.z < 0.0
  } else if q.y.abs() > 1.0e-12 {
    q.y < 0.0
  } else {
    q.x < 0.0
  }
  if flip {
    { x: -q.x, y: -q.y, z: -q.z, w: -q.w }
  } else {
    q
  }
}

///|
fn write_f32_le_bytes(buf : FixedArray[Byte], off : Int, v : Double) -> Unit {
  let bits = canonical_f32(Float::from_double(v)).reinterpret_as_uint()
  buf[off] = (bits & 0xFFU).to_byte()
  buf[off + 1] = ((bits >> 8) & 0xFFU).to_byte()
  buf[off + 2] = ((bits >> 16) & 0xFFU).to_byte()
  buf[off + 3] = ((bits >> 24) & 0xFFU).to_byte()
}

///|
/// Packs a validated `Pose` into canonical little-endian IEEE-754 float32 bytes
/// (40 bytes per node: translation xyz, canonical-hemisphere quat xyzw, scale xyz) (`SWB6-065`).
pub fn pack_pose_canonical_bytes(pose : Pose) -> Bytes {
  let n = pose.local_trs.length()
  let buf = FixedArray::make(n * 40, b'\x00')
  for i = 0; i < n; i = i + 1 {
    let trs = pose.local_trs[i]
    let q = canonical_quat_hemisphere(trs.rotation)
    let base = i * 40
    write_f32_le_bytes(buf, base + 0, trs.translation.x)
    write_f32_le_bytes(buf, base + 4, trs.translation.y)
    write_f32_le_bytes(buf, base + 8, trs.translation.z)
    write_f32_le_bytes(buf, base + 12, q.x)
    write_f32_le_bytes(buf, base + 16, q.y)
    write_f32_le_bytes(buf, base + 20, q.z)
    write_f32_le_bytes(buf, base + 24, q.w)
    write_f32_le_bytes(buf, base + 28, trs.scale.x)
    write_f32_le_bytes(buf, base + 32, trs.scale.y)
    write_f32_le_bytes(buf, base + 36, trs.scale.z)
  }
  Bytes::from_array(buf)
}

///|
/// Blends multiple weighted poses with unity-normalized weights (`sum == 1.0`) (`SWB6-065`).
/// Uses exact shortest-arc `Quat::slerp` for 2-pose crossfades and hemisphere-aligned
/// normalized weighted blending for 3+ concurrent actions.
pub fn blend_weighted_poses(
  inputs : Array[(Pose, Double)],
  blend_clip_id : String,
  sample_time : RationalClock,
) -> Result[(Pose, Array[Double]), AnimationError] {
  match validate_sample_time(sample_time) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if inputs.length() == 0 {
    return Err(EmptyTrack("blend_weighted_poses requires at least one pose"))
  }
  let mut weight_sum = 0.0
  let node_count = inputs[0].0.local_trs.length()
  for entry in inputs {
    let (pose, w) = entry
    if pose.local_trs.length() != node_count {
      return Err(NonFiniteTransform("blend_weighted_poses node count mismatch"))
    }
    if !double_is_finite(w) || w < 0.0 {
      return Err(NonFiniteSampleTime)
    }
    weight_sum = weight_sum + w
  }
  if !double_is_finite(weight_sum) || weight_sum <= 1.0e-15 {
    return Err(NonFiniteSampleTime)
  }
  let norm_weights : Array[Double] = []
  let active_indices : Array[Int] = []
  for i = 0; i < inputs.length(); i = i + 1 {
    let nw = inputs[i].1 / weight_sum
    norm_weights.push(nw)
    if nw > 0.0 {
      active_indices.push(i)
    }
  }
  if active_indices.length() == 1 {
    let idx = active_indices[0]
    let p = inputs[idx].0
    return Ok((
      { clip_id: blend_clip_id, sample_time, local_trs: copy_trs_array(p.local_trs) },
      norm_weights,
    ))
  }
  if active_indices.length() == 2 {
    let i0 = active_indices[0]
    let i1 = active_indices[1]
    let alpha = norm_weights[i1]
    let blended = match
      blend_poses(inputs[i0].0, inputs[i1].0, alpha, blend_clip_id, sample_time) {
      Ok(p) => p
      Err(e) => return Err(e)
    }
    return Ok((blended, norm_weights))
  }
  let blended_trs : Array[Trs] = []
  for node = 0; node < node_count; node = node + 1 {
    let mut tx = 0.0
    let mut ty = 0.0
    let mut tz = 0.0
    let mut sx = 0.0
    let mut sy = 0.0
    let mut sz = 0.0
    let ref_q = inputs[active_indices[0]].0.local_trs[node].rotation
    let mut qx = 0.0
    let mut qy = 0.0
    let mut qz = 0.0
    let mut qw = 0.0
    for idx in active_indices {
      let w = norm_weights[idx]
      let trs = inputs[idx].0.local_trs[node]
      tx = tx + trs.translation.x * w
      ty = ty + trs.translation.y * w
      tz = tz + trs.translation.z * w
      sx = sx + trs.scale.x * w
      sy = sy + trs.scale.y * w
      sz = sz + trs.scale.z * w
      let q = trs.rotation
      let dot = ref_q.x * q.x + ref_q.y * q.y + ref_q.z * q.z + ref_q.w * q.w
      let sign = if dot < 0.0 { -1.0 } else { 1.0 }
      qx = qx + q.x * sign * w
      qy = qy + q.y * sign * w
      qz = qz + q.z * sign * w
      qw = qw + q.w * sign * w
    }
    let rot = match Quat::new(qx, qy, qz, qw).normalize() {
      Some(nq) => nq
      None =>
        return Err(
          ZeroQuaternion("blend_weighted_poses[" + node.to_string() + "]"),
        )
    }
    let trs : Trs = {
      translation: Vec3::new(tx, ty, tz),
      rotation: rot,
      scale: Vec3::new(sx, sy, sz),
    }
    if !v4_trs_valid(trs) {
      return Err(
        NonFiniteTransform("blend_weighted_poses[" + node.to_string() + "]"),
      )
    }
    blended_trs.push(trs)
  }
  Ok(({ clip_id: blend_clip_id, sample_time, local_trs: blended_trs }, norm_weights))
}

///|
/// Declarative configuration for a secondary/overlay action layer in `AnimationMixer` (`SWB6-065`).
#derive(Eq, @debug.Debug)
pub(all) struct MixerActionConfig {
  action_id : String
  state_name : String
  loop_mode : LoopMode
  weight : Double
  start_time : RationalClock
}

///|
/// Deterministic evaluation result from `AnimationMixer::evaluate` (`SWB6-065`).
#derive(Eq, @debug.Debug)
pub(all) struct MixerEvalResult {
  pose : Pose
  sample_time : RationalClock
  active_state : String
  normalized_weights : Array[(String, Double)]
  weight_sum : Double
  pose_bytes : Bytes
  pose_hash_sha256 : String
}

///|
/// Multi-action animation mixer supporting `loop`, `pause`/`resume`, forward and backward
/// `seek` (including mid-crossfade with bit-exact replay), guarded state-graph transitions
/// refusing undeclared edges, and unity-normalized crossfade/overlay weights (`SWB6-064`, `SWB6-065`).
pub struct AnimationMixer {
  priv clips : Map[String, AnimationClip]
  priv state_loop_modes : Map[String, LoopMode]
  priv transitions : Array[TransitionRule]
  priv rest_trs : Array[Trs]
  priv mut current_time : RationalClock
  priv mut paused : Bool
  priv mut active_state : String
  priv mut active_transition : ActiveTransition?
  priv extra_actions : Array[MixerActionConfig]
}

///|
pub fn AnimationMixer::new(
  initial_state : String,
  clips : Map[String, AnimationClip],
  transitions : Array[TransitionRule],
  rest_trs : Array[Trs],
  state_loop_modes? : Map[String, LoopMode] = Map([]),
) -> Result[AnimationMixer, AnimationError] {
  match clips.get(initial_state) {
    None => return Err(UnknownState(initial_state))
    Some(_) => ()
  }
  let n = rest_trs.length()
  for i = 0; i < n; i = i + 1 {
    if !v4_trs_valid(rest_trs[i]) {
      return Err(NonFiniteTransform("mixer rest_trs[" + i.to_string() + "]"))
    }
  }
  for _name, clip in clips {
    match validate_clip(clip, n) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
  }
  for rule in transitions {
    match clips.get(rule.from_state) {
      None => return Err(UnknownState(rule.from_state))
      Some(_) => ()
    }
    match clips.get(rule.to_state) {
      None => return Err(UnknownState(rule.to_state))
      Some(_) => ()
    }
    if rule.duration.den <= 0L || rule.duration.num <= 0L {
      return Err(
        InvalidTransitionDuration(rule.duration.num, rule.duration.den),
      )
    }
  }
  let rules_copy : Array[TransitionRule] = []
  for r in transitions {
    rules_copy.push(r)
  }
  Ok({
    clips,
    state_loop_modes,
    transitions: rules_copy,
    rest_trs: copy_trs_array(rest_trs),
    current_time: RationalClock::zero(),
    paused: false,
    active_state: initial_state,
    active_transition: None,
    extra_actions: [],
  })
}

///|
pub fn AnimationMixer::current_time(self : AnimationMixer) -> RationalClock {
  self.current_time
}

///|
pub fn AnimationMixer::is_paused(self : AnimationMixer) -> Bool {
  self.paused
}

///|
pub fn AnimationMixer::active_state(self : AnimationMixer) -> String {
  self.active_state
}

///|
pub fn AnimationMixer::active_transition(
  self : AnimationMixer,
) -> ActiveTransition? {
  self.active_transition
}

///|
pub fn AnimationMixer::pause(self : AnimationMixer) -> Unit {
  self.paused = true
}

///|
pub fn AnimationMixer::resume_playback(self : AnimationMixer) -> Unit {
  self.paused = false
}

///|
/// Sets the playback loop mode (`ClampOnce`, `Repeat`, `PingPong`) for a declared clip state.
pub fn AnimationMixer::set_state_loop_mode(
  self : AnimationMixer,
  state_name : String,
  mode : LoopMode,
) -> Result[Unit, AnimationError] {
  match self.clips.get(state_name) {
    None => Err(UnknownState(state_name))
    Some(_) => {
      self.state_loop_modes.set(state_name, mode)
      Ok(())
    }
  }
}

///|
/// Adds or updates a concurrent weighted action layer on the mixer (`SWB6-065`).
pub fn AnimationMixer::set_action(
  self : AnimationMixer,
  action : MixerActionConfig,
) -> Result[Unit, AnimationError] {
  match self.clips.get(action.state_name) {
    None => return Err(UnknownState(action.state_name))
    Some(_) => ()
  }
  if !double_is_finite(action.weight) || action.weight < 0.0 {
    return Err(NonFiniteSampleTime)
  }
  let norm_start = match normalize_rational_clock(action.start_time) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let clean : MixerActionConfig = { ..action, start_time: norm_start }
  for i = 0; i < self.extra_actions.length(); i = i + 1 {
    if self.extra_actions[i].action_id == clean.action_id {
      self.extra_actions[i] = clean
      return Ok(())
    }
  }
  self.extra_actions.push(clean)
  Ok(())
}

///|
/// Removes a concurrent action layer by `action_id`.
pub fn AnimationMixer::remove_action(
  self : AnimationMixer,
  action_id : String,
) -> Bool {
  for i = 0; i < self.extra_actions.length(); i = i + 1 {
    if self.extra_actions[i].action_id == action_id {
      ignore(self.extra_actions.remove(i))
      return true
    }
  }
  false
}

///|
/// Advances the mixer's rational clock by `dt` unless paused (`SWB6-065`).
pub fn AnimationMixer::advance(
  self : AnimationMixer,
  dt : RationalClock,
) -> Result[RationalClock, AnimationError] {
  let ndt = match normalize_rational_clock(dt) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if self.paused {
    return Ok(self.current_time)
  }
  let next_t = match
    normalize_rational_clock(RationalClock::add(self.current_time, ndt)) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  self.current_time = next_t
  Ok(self.current_time)
}

///|
/// Seeks the mixer's rational clock forward or backward (including mid-crossfade)
/// while preserving transition trajectory state so re-evaluating prior ticks
/// emits bit-identical pose bytes without drift (`SWB6-065`).
pub fn AnimationMixer::seek(
  self : AnimationMixer,
  target_time : RationalClock,
) -> Result[RationalClock, AnimationError] {
  let nt = match normalize_rational_clock(target_time) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  self.current_time = nt
  match self.active_transition {
    Some(tr) =>
      if RationalClock::compare(nt, tr.start_time) < 0 {
        self.active_state = tr.from_state
      }
    None => ()
  }
  Ok(self.current_time)
}

///|
/// Requests a guarded crossfade transition at the mixer's current rational clock (`SWB6-065`).
/// Refuses any undeclared edge or false guard without mutating mixer state.
pub fn AnimationMixer::request_transition(
  self : AnimationMixer,
  target_state : String,
  guards : Map[String, Bool],
) -> Result[Unit, AnimationError] {
  let from_state = match self.active_transition {
    Some(tr) => {
      let end_time = RationalClock::add(tr.start_time, tr.duration)
      if RationalClock::compare(self.current_time, end_time) >= 0 {
        tr.to_state
      } else {
        self.active_state
      }
    }
    None => self.active_state
  }
  let mut matched : TransitionRule? = None
  for rule in self.transitions {
    if rule.from_state == from_state && rule.to_state == target_state {
      matched = Some(rule)
      break
    }
  }
  let rule = match matched {
    Some(r) => r
    None =>
      return Err(UnguardedTransition(from_state~, to_state=target_state))
  }
  let guard_val = match guards.get(rule.guard_name) {
    Some(b) => b
    None => false
  }
  if !v4_transition_guard_admissible(
      from_state,
      rule.from_state,
      guard_val,
      rule.duration,
    ) {
    return Err(UnguardedTransition(from_state~, to_state=target_state))
  }
  self.active_state = from_state
  self.active_transition = Some({
    from_state: rule.from_state,
    to_state: rule.to_state,
    guard_name: rule.guard_name,
    start_time: self.current_time,
    duration: rule.duration,
  })
  Ok(())
}

///|
fn AnimationMixer::loop_mode_for(
  self : AnimationMixer,
  state_name : String,
) -> LoopMode {
  match self.state_loop_modes.get(state_name) {
    Some(m) => m
    None => Repeat
  }
}

///|
/// Evaluates the mixer at its current rational clock, normalizing all active blend
/// weights to unity (`sum == 1.0`) and returning deterministic pose bytes + SHA-256 hash (`SWB6-065`).
pub fn AnimationMixer::evaluate(
  self : AnimationMixer,
) -> Result[MixerEvalResult, AnimationError] {
  let now = self.current_time
  let weighted_inputs : Array[(Pose, Double)] = []
  let raw_labels : Array[String] = []
  let mut resolved_state = self.active_state
  let mut blend_label = self.active_state

  match self.active_transition {
    None => {
      let clip = match self.clips.get(self.active_state) {
        Some(c) => c
        None => return Err(UnknownClip(self.active_state))
      }
      let pose = match
        sample_clip_v6(
          clip,
          self.rest_trs,
          now,
          loop_mode=self.loop_mode_for(self.active_state),
        ) {
        Ok(p) => p
        Err(e) => return Err(e)
      }
      weighted_inputs.push((pose, 1.0))
      raw_labels.push(self.active_state)
    }
    Some(tr) => {
      let end_time = RationalClock::add(tr.start_time, tr.duration)
      let from_clip = match self.clips.get(tr.from_state) {
        Some(c) => c
        None => return Err(UnknownClip(tr.from_state))
      }
      let to_clip = match self.clips.get(tr.to_state) {
        Some(c) => c
        None => return Err(UnknownClip(tr.to_state))
      }
      if RationalClock::compare(now, tr.start_time) <= 0 {
        let p = match
          sample_clip_v6(
            from_clip,
            self.rest_trs,
            now,
            loop_mode=self.loop_mode_for(tr.from_state),
          ) {
          Ok(val) => val
          Err(e) => return Err(e)
        }
        resolved_state = tr.from_state
        blend_label = tr.from_state
        weighted_inputs.push((p, 1.0))
        raw_labels.push(tr.from_state)
      } else if RationalClock::compare(now, end_time) >= 0 {
        let p = match
          sample_clip_v6(
            to_clip,
            self.rest_trs,
            now,
            loop_mode=self.loop_mode_for(tr.to_state),
          ) {
          Ok(val) => val
          Err(e) => return Err(e)
        }
        resolved_state = tr.to_state
        blend_label = tr.to_state
        self.active_state = tr.to_state
        weighted_inputs.push((p, 1.0))
        raw_labels.push(tr.to_state)
      } else {
        // Compute exact rational crossfade fraction alpha in (0, 1).
        let elapsed = RationalClock::sub(now, tr.start_time)
        let raw_alpha = (elapsed.num * tr.duration.den).to_double() /
          (elapsed.den * tr.duration.num).to_double()
        let alpha = if raw_alpha < 0.0 {
          0.0
        } else if raw_alpha > 1.0 {
          1.0
        } else {
          raw_alpha
        }
        let src_pose = match
          sample_clip_v6(
            from_clip,
            self.rest_trs,
            now,
            loop_mode=self.loop_mode_for(tr.from_state),
          ) {
          Ok(p) => p
          Err(e) => return Err(e)
        }
        let dst_pose = match
          sample_clip_v6(
            to_clip,
            self.rest_trs,
            now,
            loop_mode=self.loop_mode_for(tr.to_state),
          ) {
          Ok(p) => p
          Err(e) => return Err(e)
        }
        blend_label = tr.from_state + "->" + tr.to_state
        weighted_inputs.push((src_pose, 1.0 - alpha))
        raw_labels.push(tr.from_state)
        weighted_inputs.push((dst_pose, alpha))
        raw_labels.push(tr.to_state)
      }
    }
  }

  for act in self.extra_actions {
    if act.weight <= 0.0 {
      continue
    }
    if RationalClock::compare(now, act.start_time) < 0 {
      continue
    }
    let clip = match self.clips.get(act.state_name) {
      Some(c) => c
      None => return Err(UnknownClip(act.state_name))
    }
    let rel_time = match
      normalize_rational_clock(RationalClock::sub(now, act.start_time)) {
      Ok(rt) => rt
      Err(e) => return Err(e)
    }
    let pose = match
      sample_clip_v6(clip, self.rest_trs, rel_time, loop_mode=act.loop_mode) {
      Ok(p) => p
      Err(e) => return Err(e)
    }
    weighted_inputs.push((pose, act.weight))
    raw_labels.push(act.action_id)
  }

  let (blended_pose, norm_ws) = match
    blend_weighted_poses(weighted_inputs, blend_label, now) {
    Ok(res) => res
    Err(e) => return Err(e)
  }
  let normalized_weights : Array[(String, Double)] = []
  let mut w_sum = 0.0
  for i = 0; i < raw_labels.length(); i = i + 1 {
    normalized_weights.push((raw_labels[i], norm_ws[i]))
    w_sum = w_sum + norm_ws[i]
  }
  let pose_bytes = pack_pose_canonical_bytes(blended_pose)
  let pose_hash_sha256 = @idb.sha256_bytes(pose_bytes)
  Ok({
    pose: blended_pose,
    sample_time: now,
    active_state: resolved_state,
    normalized_weights,
    weight_sum: w_sum,
    pose_bytes,
    pose_hash_sha256,
  })
}

///|
// ============================================================================
// SWB6-069: Conservative Posed World AABB from Joint & Morph Transforms
// ============================================================================

///|
/// Per-morph-target minimum and maximum vertex position deltas in local bind space (`SWB6-069`).
#derive(Eq, @debug.Debug)
pub(all) struct MorphTargetDeltaBounds {
  min_delta : Vec3
  max_delta : Vec3
}

///|
/// Conservative deformed world AABB tied to a committed pose revision (`SWB6-069`).
#derive(Eq, @debug.Debug)
pub(all) struct PosedBoundsResult {
  pose_revision : Int
  bind_world_aabb : Aabb
  morphed_local_aabb : Aabb
  posed_world_aabb : Aabb
  expanded_beyond_bind : Bool
}

///|
/// Computes the conservative posed world AABB enclosing all morph-target position deltas
/// (applied pre-skinning) and all joint matrices in `skin_palette` (or `mesh_world_matrix`
/// for non-skinned meshes), shared across color, shadow, depth, reflection, velocity, and
/// ray-picking passes (`SWB6-069`).
pub fn compute_conservative_posed_world_aabb(
  bind_local_aabb : Aabb,
  mesh_world_matrix : Mat4,
  skin_palette : SkinPalette?,
  morph_bounds : Array[MorphTargetDeltaBounds],
  morph_weights : Array[Double],
  pose_revision? : Int = 0,
) -> Result[PosedBoundsResult, SpatialError] {
  if !bind_local_aabb.is_valid() {
    return Err(InvalidBounds("bind_local_aabb is invalid"))
  }
  if !v4_mat4_finite(mesh_world_matrix) {
    return Err(InvalidMatrix("mesh_world_matrix is non-finite"))
  }
  if morph_bounds.length() != morph_weights.length() {
    return Err(
      InvalidMorphConfig("morph_bounds and morph_weights length mismatch"),
    )
  }
  if morph_bounds.length() > V6_MAX_MORPH_TARGETS {
    return Err(
      InvalidMorphConfig(
        "morph target count exceeds V6_MAX_MORPH_TARGETS (32)",
      ),
    )
  }
  let bind_world_aabb = match bind_local_aabb.transform_by_mat4(mesh_world_matrix) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let mut m_min_x = bind_local_aabb.min.x
  let mut m_min_y = bind_local_aabb.min.y
  let mut m_min_z = bind_local_aabb.min.z
  let mut m_max_x = bind_local_aabb.max.x
  let mut m_max_y = bind_local_aabb.max.y
  let mut m_max_z = bind_local_aabb.max.z
  for i = 0; i < morph_bounds.length(); i = i + 1 {
    let mb = morph_bounds[i]
    let w = morph_weights[i]
    if !mb.min_delta.is_finite() ||
      !mb.max_delta.is_finite() ||
      !double_is_finite(w) {
      return Err(NonFiniteInput("morph target delta or weight non-finite"))
    }
    if mb.min_delta.x > mb.max_delta.x ||
      mb.min_delta.y > mb.max_delta.y ||
      mb.min_delta.z > mb.max_delta.z {
      return Err(InvalidMorphConfig("morph min_delta must be <= max_delta"))
    }
    let dx0 = w * mb.min_delta.x
    let dx1 = w * mb.max_delta.x
    let dy0 = w * mb.min_delta.y
    let dy1 = w * mb.max_delta.y
    let dz0 = w * mb.min_delta.z
    let dz1 = w * mb.max_delta.z
    m_min_x = m_min_x + (if dx0 < dx1 { dx0 } else { dx1 })
    m_max_x = m_max_x + (if dx0 > dx1 { dx0 } else { dx1 })
    m_min_y = m_min_y + (if dy0 < dy1 { dy0 } else { dy1 })
    m_max_y = m_max_y + (if dy0 > dy1 { dy0 } else { dy1 })
    m_min_z = m_min_z + (if dz0 < dz1 { dz0 } else { dz1 })
    m_max_z = m_max_z + (if dz0 > dz1 { dz0 } else { dz1 })
  }
  let morphed_local_aabb = match
    Aabb::new(
      Vec3::new(m_min_x, m_min_y, m_min_z),
      Vec3::new(m_max_x, m_max_y, m_max_z),
    ) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let posed_world_aabb = match skin_palette {
    None =>
      match morphed_local_aabb.transform_by_mat4(mesh_world_matrix) {
        Ok(b) => b
        Err(e) => return Err(e)
      }
    Some(pal) => {
      if pal.matrices.length() == 0 {
        return Err(InvalidBounds("skin_palette has zero joint matrices"))
      }
      let mut acc = match morphed_local_aabb.transform_by_mat4(pal.matrices[0]) {
        Ok(b) => b
        Err(e) => return Err(e)
      }
      for j = 1; j < pal.matrices.length(); j = j + 1 {
        let jb = match morphed_local_aabb.transform_by_mat4(pal.matrices[j]) {
          Ok(b) => b
          Err(e) => return Err(e)
        }
        acc = acc.union(jb)
      }
      acc
    }
  }
  let eps = 1.0e-7
  let expanded_beyond_bind = posed_world_aabb.min.x < bind_world_aabb.min.x - eps ||
    posed_world_aabb.min.y < bind_world_aabb.min.y - eps ||
    posed_world_aabb.min.z < bind_world_aabb.min.z - eps ||
    posed_world_aabb.max.x > bind_world_aabb.max.x + eps ||
    posed_world_aabb.max.y > bind_world_aabb.max.y + eps ||
    posed_world_aabb.max.z > bind_world_aabb.max.z + eps
  Ok({
    pose_revision,
    bind_world_aabb,
    morphed_local_aabb,
    posed_world_aabb,
    expanded_beyond_bind,
  })
}

///|
/// Deforms a single vertex with pre-skinning morph target deltas followed by 4-influence skinning,
/// used to verify that every exact deformed vertex lies inside `compute_conservative_posed_world_aabb` (`SWB6-069`).
pub fn deform_vertex_morph_then_skin(
  base_position : Vec3,
  morph_deltas : Array[Vec3],
  morph_weights : Array[Double],
  joint_slots : (Int, Int, Int, Int),
  joint_weights : (Double, Double, Double, Double),
  skin_palette : SkinPalette,
) -> Result[Vec3, AnimationError] {
  if !base_position.is_finite() {
    return Err(NonFiniteTransform("deform_vertex base_position"))
  }
  if morph_deltas.length() != morph_weights.length() {
    return Err(NonFiniteTransform("deform_vertex morph length mismatch"))
  }
  let mut px = base_position.x
  let mut py = base_position.y
  let mut pz = base_position.z
  for i = 0; i < morph_deltas.length(); i = i + 1 {
    let d = morph_deltas[i]
    let w = morph_weights[i]
    if !d.is_finite() || !double_is_finite(w) {
      return Err(NonFiniteTransform("deform_vertex morph delta/weight"))
    }
    px = px + d.x * w
    py = py + d.y * w
    pz = pz + d.z * w
  }
  skin_vertex(Vec3::new(px, py, pz), joint_slots, joint_weights, skin_palette)
}

///|
// ============================================================================
// SWB6-010 & SWB6-014: Checked Interleaved Vertex Layouts & Procedural Grids
// ============================================================================

///|
/// Interleaved vertex attribute descriptor checked against a backing vertex buffer (`SWB6-010`).
#derive(Eq, @debug.Debug)
pub(all) struct VertexAttributeDesc {
  name : String
  location : Int
  offset : Int
  elem_bytes : Int
  divisor : Int
}

///|
/// Verified interleaved vertex buffer layout summary (`SWB6-010`).
#derive(Eq, @debug.Debug)
pub(all) struct VertexLayoutValidation {
  stride : Int
  vertex_count : Int
  buffer_bytes : Int
  max_end_byte : Int
  attribute_end_bytes : Array[Int]
}

///|
/// Validates an interleaved vertex attribute layout against `vertex_count` and `buffer_bytes`
/// via the formally proved `v6_proofs::vertex_layout_bounds_checked` kernel (`SWB6-010`).
pub fn validate_interleaved_vertex_layout(
  stride : Int,
  attributes : Array[VertexAttributeDesc],
  vertex_count : Int,
  buffer_bytes : Int,
) -> Result[VertexLayoutValidation, SpatialError] {
  if attributes.is_empty() {
    return Err(InvalidBounds("vertex layout must declare at least one attribute"))
  }
  let seen_locations : Array[Int] = []
  let attribute_end_bytes : Array[Int] = Array(capacity=attributes.length())
  let mut max_end_byte = 0
  for attr in attributes {
    if attr.location < 0 {
      return Err(
        InvalidBounds(
          "vertex attribute '\{attr.name}' has negative location \{attr.location}",
        ),
      )
    }
    if attr.divisor < 0 {
      return Err(
        InvalidBounds(
          "vertex attribute '\{attr.name}' has negative divisor \{attr.divisor}",
        ),
      )
    }
    for prev in seen_locations {
      if prev == attr.location {
        return Err(
          InvalidBounds("duplicate vertex attribute location \{attr.location}"),
        )
      }
    }
    seen_locations.push(attr.location)
    let (ok, end_byte) = @v6p.vertex_layout_bounds_checked(
      stride,
      attr.offset,
      attr.elem_bytes,
      vertex_count,
      buffer_bytes,
    )
    if !ok {
      return Err(
        InvalidBounds(
          "vertex attribute '\{attr.name}' exceeds stride/buffer bounds (stride=\{stride}, offset=\{attr.offset}, elem=\{attr.elem_bytes}, count=\{vertex_count}, buf=\{buffer_bytes})",
        ),
      )
    }
    attribute_end_bytes.push(end_byte)
    if end_byte > max_end_byte {
      max_end_byte = end_byte
    }
  }
  Ok({
    stride,
    vertex_count,
    buffer_bytes,
    max_end_byte,
    attribute_end_bytes,
  })
}

///|
/// Indexed procedural grid mesh generated after passing `v6_proofs::procedural_mesh_budget_checked` (`SWB6-014`).
#derive(Eq, @debug.Debug)
pub(all) struct ProceduralGridMesh {
  segments_u : Int
  segments_v : Int
  vertex_count : Int
  index_count : Int
  positions : Array[Double]
  normals : Array[Double]
  uvs : Array[Double]
  indices : Array[Int]
  bounds : Aabb
}

///|
/// Validates a procedural grid's `(segments_u + 1) * (segments_v + 1)` vertex budget
/// via the formally proved `v6_proofs::procedural_mesh_budget_checked` kernel (`SWB6-014`).
pub fn validate_procedural_grid_budget(
  segments_u : Int,
  segments_v : Int,
  max_verts? : Int = 65536,
) -> Result[Int, SpatialError] {
  let (ok, vertex_count) = @v6p.procedural_mesh_budget_checked(
    segments_u, segments_v, max_verts,
  )
  if !ok {
    return Err(
      InvalidBounds(
        "procedural mesh grid (\{segments_u}x\{segments_v}) exceeds or violates vertex budget \{max_verts}",
      ),
    )
  }
  Ok(vertex_count)
}

///|
/// Generates an indexed CCW plane grid in the XY plane with unit `+Z` normals,
/// `[0, 1]` UVs, and enclosing `Aabb`, gating allocation through `v6_proofs::procedural_mesh_budget_checked` (`SWB6-014`).
pub fn build_procedural_plane_grid(
  width : Double,
  height : Double,
  segments_u : Int,
  segments_v : Int,
  max_verts? : Int = 65536,
) -> Result[ProceduralGridMesh, SpatialError] {
  if !double_is_finite(width) ||
    !double_is_finite(height) ||
    width <= 0.0 ||
    height <= 0.0 {
    return Err(
      InvalidBounds("procedural plane width and height must be finite and > 0"),
    )
  }
  let vertex_count = match
    validate_procedural_grid_budget(segments_u, segments_v, max_verts~) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let cols = segments_u + 1
  let rows = segments_v + 1
  let positions : Array[Double] = Array(capacity=vertex_count * 3)
  let normals : Array[Double] = Array(capacity=vertex_count * 3)
  let uvs : Array[Double] = Array(capacity=vertex_count * 2)
  let half_w = width * 0.5
  let half_h = height * 0.5
  let inv_u = 1.0 / segments_u.to_double()
  let inv_v = 1.0 / segments_v.to_double()
  for iy = 0; iy < rows; iy = iy + 1 {
    let v = iy.to_double() * inv_v
    let y = half_h - v * height
    for ix = 0; ix < cols; ix = ix + 1 {
      let u = ix.to_double() * inv_u
      let x = u * width - half_w
      positions.push(x)
      positions.push(y)
      positions.push(0.0)
      normals.push(0.0)
      normals.push(0.0)
      normals.push(1.0)
      uvs.push(u)
      uvs.push(1.0 - v)
    }
  }
  let index_count = segments_u * segments_v * 6
  let indices : Array[Int] = Array(capacity=index_count)
  for iy = 0; iy < segments_v; iy = iy + 1 {
    for ix = 0; ix < segments_u; ix = ix + 1 {
      let a = iy * cols + ix
      let b = (iy + 1) * cols + ix
      let c = (iy + 1) * cols + (ix + 1)
      let d = iy * cols + (ix + 1)
      indices.push(a)
      indices.push(b)
      indices.push(d)
      indices.push(b)
      indices.push(c)
      indices.push(d)
    }
  }
  let bounds = match
    Aabb::new(
      Vec3::new(-half_w, -half_h, 0.0),
      Vec3::new(half_w, half_h, 0.0),
    ) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  Ok({
    segments_u,
    segments_v,
    vertex_count,
    index_count,
    positions,
    normals,
    uvs,
    indices,
    bounds,
  })
}
