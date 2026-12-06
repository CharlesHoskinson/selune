///|
/// Pure, side-effect-free scene graph, pose, rational-clock, animation transition,
/// skinning, and IK bound predicates exported for formal verification (Worker N04)
/// and directly executed by `hoskinson/jenevelle/v4_scene` production paths.
///
/// Directly binds to the formally proved L2 kernels:
/// - `@v4_proofs.v4_parent_valid` (`SWB4-001`)
/// - `@v4_proofs.v4_topo_step_valid` (`SWB4-001` / `SWB4-002`)
/// - `@v4_proofs.v4_rational_valid` (`SWB4-003` / `SWB4-006`)
/// - `@proofs.v3_next_revision` (monotonic revision ceiling guard)

///|
/// Pure parent-index validity predicate (`SWB4-001`):
/// returns `true` iff `1 <= node_count <= MAX_SCENE_NODES`, `0 <= node_idx < node_count`,
/// and `parent_idx == -1` (root) OR `(0 <= parent_idx < node_count && parent_idx != node_idx)`.
/// Delegates directly to `@v4_proofs.v4_parent_valid`.
pub fn v4_scene_parent_index_valid(
  node_idx : Int,
  parent_idx : Int,
  node_count : Int,
) -> Bool {
  if node_count < 1 || node_count > MAX_SCENE_NODES {
    return false
  }
  if node_idx < 0 || node_idx >= node_count {
    return false
  }
  if parent_idx < -1 {
    return false
  }
  @v4_proofs.v4_parent_valid(node_idx, parent_idx, node_count)
}

///|
/// Pure topological-order verification predicate (`SWB4-001` / `SWB4-002`):
/// checks that `topo_order` is a bijection over `[0, n)` and that every node `u`
/// satisfies `@v4_proofs.v4_topo_step_valid(parent_order, child_order, n)` so every
/// parent strictly precedes its children and the graph is acyclic.
pub fn v4_scene_topo_order_valid(
  parent_indices : Array[Int],
  topo_order : Array[Int],
) -> Bool {
  let n = parent_indices.length()
  if n == 0 {
    return topo_order.length() == 0
  }
  if n > MAX_SCENE_NODES || topo_order.length() != n {
    return false
  }
  let pos : FixedArray[Int] = FixedArray::make(n, -1)
  for order_idx = 0; order_idx < n; order_idx = order_idx + 1 {
    let node_idx = topo_order[order_idx]
    if node_idx < 0 || node_idx >= n {
      return false
    }
    if pos[node_idx] != -1 {
      return false
    }
    pos[node_idx] = order_idx
  }
  for node_idx = 0; node_idx < n; node_idx = node_idx + 1 {
    let p = parent_indices[node_idx]
    if !v4_scene_parent_index_valid(node_idx, p, n) {
      return false
    }
    let child_ord = pos[node_idx]
    let parent_ord = if p == -1 { -1 } else { pos[p] }
    if !@v4_proofs.v4_topo_step_valid(parent_ord, child_ord, n) {
      return false
    }
  }
  true
}

///|
/// Pure acyclicity and parent-bounds predicate over a flat `parent_indices` table (`SWB4-001`).
/// Returns `true` iff every parent index is valid and no cycle exists.
pub fn v4_scene_hierarchy_acyclic(parent_indices : Array[Int]) -> Bool {
  let n = parent_indices.length()
  if n == 0 {
    return true
  }
  if n > MAX_SCENE_NODES {
    return false
  }
  for i = 0; i < n; i = i + 1 {
    if !v4_scene_parent_index_valid(i, parent_indices[i], n) {
      return false
    }
  }
  // 0 = unvisited, 1 = visiting (on current ancestor chain), 2 = verified acyclic
  let state : FixedArray[Int] = FixedArray::make(n, 0)
  for start = 0; start < n; start = start + 1 {
    if state[start] == 2 {
      continue
    }
    let mut cur = start
    while cur != -1 && state[cur] == 0 {
      state[cur] = 1
      cur = parent_indices[cur]
    }
    if cur != -1 && state[cur] == 1 {
      return false
    }
    let mut mark = start
    while mark != cur {
      state[mark] = 2
      mark = parent_indices[mark]
    }
  }
  true
}

///|
/// Pure monotonic scene revision advance backed by `@proofs.v3_next_revision` (`SWB4-001`).
pub fn v4_scene_next_revision(
  current_rev : Int,
  ceiling? : Int = DEFAULT_SCENE_REVISION_CEILING,
) -> Result[Int, SceneError] {
  let max_ceil = if ceiling < 0 { 0 } else { ceiling }
  if current_rev < 0 || current_rev >= max_ceil {
    return Err(RevisionExhausted(current_rev))
  }
  let (admit, next_rev) = @proofs.v3_next_revision(current_rev, max_ceil)
  if !admit {
    return Err(RevisionExhausted(current_rev))
  }
  Ok(next_rev)
}

///|
/// Pure TRS finiteness and non-zero quaternion predicate (`SWB4-002`, `SWB4-006`).
pub fn v4_trs_valid(trs : Trs) -> Bool {
  if !trs.translation.is_finite() ||
    !trs.rotation.is_finite() ||
    !trs.scale.is_finite() {
    return false
  }
  let n2 = trs.rotation.norm_sq()
  double_is_finite(n2) && n2 > 1.0e-16
}

///|
/// Pure 4x4 matrix finiteness predicate (`SWB4-002`, `SWB4-005`).
pub fn v4_mat4_finite(mat : Mat4) -> Bool {
  if mat.m.length() != 16 {
    return false
  }
  for v in mat.m {
    if !double_is_finite(v) {
      return false
    }
  }
  true
}

///|
/// Pure rational sample clock predicate (`SWB4-003`, `SWB4-006`):
/// requires strictly positive denominator and non-negative numerator.
pub fn v4_rational_clock_valid(clock : RationalClock) -> Bool {
  clock.den > 0L && clock.num >= 0L
}

///|
/// Pure frame-indexed rational clip admission predicate (`SWB4-003`, `SWB4-006`).
/// Delegates directly to `@v4_proofs.v4_rational_valid`.
pub fn v4_rational_frame_valid(
  frame_index : Int,
  clip_start : Int,
  clip_end : Int,
  fps_num : Int,
  fps_den : Int,
) -> Bool {
  @v4_proofs.v4_rational_valid(frame_index, clip_start, clip_end, fps_num, fps_den)
}

///|
/// Pure animation transition admission predicate (`SWB4-004`):
/// a transition may fire iff `active_state == from_state`, the declared `guard_value`
/// is `true`, and `duration` is strictly positive (`duration.den > 0 && duration.num > 0`).
pub fn v4_transition_guard_admissible(
  active_state : String,
  from_state : String,
  guard_value : Bool,
  duration : RationalClock,
) -> Bool {
  active_state == from_state &&
  guard_value &&
  duration.den > 0L &&
  duration.num > 0L
}

///|
/// Pure skinning joint-index bounds and inverse-bind count predicate (`SWB4-005`).
pub fn v4_skin_joints_valid(
  joint_node_indices : Array[Int],
  inverse_bind_count : Int,
  scene_node_count : Int,
) -> Bool {
  let n = joint_node_indices.length()
  if n == 0 || n != inverse_bind_count || scene_node_count <= 0 {
    return false
  }
  for idx in joint_node_indices {
    if idx < 0 || idx >= scene_node_count {
      return false
    }
  }
  true
}

///|
/// Pure bounded-IK and single root-motion extraction invariant (`SWB4-008`):
/// ensures iteration budget is positive, executed iterations stay within cap,
/// and root displacement is applied strictly once (`root_motion_applications == 1`).
pub fn v4_ik_bound_and_root_motion_valid(
  iterations_used : Int,
  max_iterations : Int,
  root_motion_applications : Int,
) -> Bool {
  max_iterations >= 1 &&
  iterations_used >= 0 &&
  iterations_used <= max_iterations &&
  root_motion_applications == 1
}

///|
/// Pure v3-vs-v4 storage namespace isolation predicate (`SWB4-009`):
/// verifies a v4 asset storage key is strictly confined to `v4_assets/` and cannot
/// collide with v3 OPFS region files (`r.*.screg`) or v3 app namespace (`jenevelle-opfs`).
pub fn v4_scene_asset_namespace_isolated(
  v3_app_namespace : String,
  v4_asset_key : String,
) -> Bool {
  v3_app_namespace == @opfs.DEFAULT_APP_NAMESPACE &&
  v4_asset_key.has_prefix(V4_ASSET_STORAGE_NAMESPACE + "/") &&
  !v4_asset_key.contains("..") &&
  !v4_asset_key.has_prefix(v3_app_namespace + "/") &&
  !v4_asset_key.has_suffix(".screg")
}
