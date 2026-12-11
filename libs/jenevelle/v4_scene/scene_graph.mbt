///|
/// Transactional scene graph (`SWB4-001`) and parent-before-child topological
/// world transform evaluator with dirty propagation (`SWB4-002`).
///
/// Validation binds directly to the formally proved kernels in `v4_proofs`
/// (`v4_parent_valid`, `v4_topo_step_valid`) and `proofs` (`v3_next_revision`).

///|
/// Flat-array immutable scene snapshot with revision and stable node IDs (`SWB4-001`).
#derive(Eq, @debug.Debug)
pub(all) struct SceneSnapshot {
  revision : Int
  node_ids : Array[Int]
  parent_indices : Array[Int]
  local_trs : Array[Trs]
}

///|
/// Atomic edit operations applied transactionally to `SceneGraph`.
#derive(Eq, @debug.Debug)
pub(all) enum SceneEdit {
  Reparent(node_id~ : Int, new_parent_id~ : Int?)
  ReparentByIndex(node_idx~ : Int, new_parent_idx~ : Int)
  SetLocalTrs(node_id~ : Int, trs~ : Trs)
  AddNode(node_id~ : Int, parent_id~ : Int?, trs~ : Trs)
}

///|
/// Computes a deterministic parent-before-child topological ordering of `[0, n)`
/// from `parent_indices`. Rejects out-of-range parents, self-parents, and cycles.
pub fn compute_topological_order(
  parent_indices : Array[Int],
) -> Result[Array[Int], SceneError] {
  let n = parent_indices.length()
  if n == 0 {
    return Ok([])
  }
  if n > MAX_SCENE_NODES {
    return Err(NodeCountExceeded(n))
  }
  let children : Array[Array[Int]] = []
  for _i = 0; _i < n; _i = _i + 1 {
    children.push([])
  }
  let roots : Array[Int] = []
  for i = 0; i < n; i = i + 1 {
    let p = parent_indices[i]
    if p == i {
      return Err(SelfParent(node_idx=i))
    }
    if !v4_scene_parent_index_valid(i, p, n) {
      return Err(UnknownParent(node_idx=i, parent_idx=p))
    }
    if p == -1 {
      roots.push(i)
    } else {
      children[p].push(i)
    }
  }
  let order : Array[Int] = []
  let visited : FixedArray[Bool] = FixedArray::make(n, false)
  let queue : Array[Int] = []
  for r in roots {
    queue.push(r)
  }
  let mut head = 0
  while head < queue.length() {
    let u = queue[head]
    head = head + 1
    if visited[u] {
      continue
    }
    visited[u] = true
    order.push(u)
    for child in children[u] {
      if !visited[child] {
        queue.push(child)
      }
    }
  }
  if order.length() != n {
    for i = 0; i < n; i = i + 1 {
      if !visited[i] {
        return Err(CycleDetected(node_idx=i))
      }
    }
    return Err(CycleDetected(node_idx=0))
  }
  if !v4_scene_topo_order_valid(parent_indices, order) {
    return Err(CycleDetected(node_idx=0))
  }
  Ok(order)
}

///|
fn validate_node_ids_unique(node_ids : Array[Int]) -> Result[Unit, SceneError] {
  let seen : Map[Int, Int] = Map([])
  for i = 0; i < node_ids.length(); i = i + 1 {
    let id = node_ids[i]
    match seen.get(id) {
      Some(_) => return Err(DuplicateNodeId(id))
      None => seen.set(id, i)
    }
  }
  Ok(())
}

///|
fn validate_trs_array(local_trs : Array[Trs]) -> Result[Unit, SceneError] {
  for i = 0; i < local_trs.length(); i = i + 1 {
    let t = local_trs[i]
    if !t.translation.is_finite() ||
      !t.rotation.is_finite() ||
      !t.scale.is_finite() {
      return Err(NonFiniteTransform(node_idx=i))
    }
    let n2 = t.rotation.norm_sq()
    if !double_is_finite(n2) || n2 <= 1.0e-16 {
      return Err(ZeroQuaternion(node_idx=i))
    }
  }
  Ok(())
}

///|
/// Pure validation predicate for a complete `SceneSnapshot` (`SWB4-001` / N04 export).
pub fn v4_scene_snapshot_valid(snapshot : SceneSnapshot) -> Bool {
  let n = snapshot.node_ids.length()
  if snapshot.revision < 0 ||
    snapshot.parent_indices.length() != n ||
    snapshot.local_trs.length() != n ||
    n > MAX_SCENE_NODES {
    return false
  }
  match validate_node_ids_unique(snapshot.node_ids) {
    Err(_) => return false
    Ok(_) => ()
  }
  match validate_trs_array(snapshot.local_trs) {
    Err(_) => return false
    Ok(_) => ()
  }
  v4_scene_hierarchy_acyclic(snapshot.parent_indices)
}

///|
fn find_node_index(node_ids : Array[Int], node_id : Int) -> Int? {
  for i = 0; i < node_ids.length(); i = i + 1 {
    if node_ids[i] == node_id {
      return Some(i)
    }
  }
  None
}

///|
fn copy_int_array(src : Array[Int]) -> Array[Int] {
  let dst : Array[Int] = []
  for v in src {
    dst.push(v)
  }
  dst
}

///|
fn copy_trs_array(src : Array[Trs]) -> Array[Trs] {
  let dst : Array[Trs] = []
  for v in src {
    dst.push(v)
  }
  dst
}

///|
fn copy_bool_array(src : Array[Bool]) -> Array[Bool] {
  let dst : Array[Bool] = []
  for v in src {
    dst.push(v)
  }
  dst
}

///|
fn copy_mat4_array(src : Array[Mat4]) -> Array[Mat4] {
  let dst : Array[Mat4] = []
  for v in src {
    dst.push(v)
  }
  dst
}

///|
/// Transactional scene graph runtime maintaining validated `SceneSnapshot`,
/// cached topological order, dirty flags, and cached world matrices.
pub struct SceneGraph {
  priv mut snapshot : SceneSnapshot
  priv mut topo_order : Array[Int]
  priv mut dirty : Array[Bool]
  priv mut cached_world : Array[Mat4]
  priv revision_ceiling : Int
}

///|
pub fn SceneGraph::from_snapshot(
  snapshot : SceneSnapshot,
  revision_ceiling? : Int = DEFAULT_SCENE_REVISION_CEILING,
) -> Result[SceneGraph, SceneError] {
  let n = snapshot.node_ids.length()
  if snapshot.parent_indices.length() != n || snapshot.local_trs.length() != n {
    return Err(
      ArrayLengthMismatch(
        "node_ids, parent_indices, and local_trs must have equal length",
      ),
    )
  }
  if snapshot.revision < 0 || snapshot.revision > revision_ceiling {
    return Err(RevisionExhausted(snapshot.revision))
  }
  match validate_node_ids_unique(snapshot.node_ids) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match validate_trs_array(snapshot.local_trs) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let order = match compute_topological_order(snapshot.parent_indices) {
    Ok(o) => o
    Err(e) => return Err(e)
  }
  let dirty = Array::make(n, true)
  let cached_world : Array[Mat4] = []
  for _i = 0; _i < n; _i = _i + 1 {
    cached_world.push(Mat4::identity())
  }
  let clean_snapshot : SceneSnapshot = {
    revision: snapshot.revision,
    node_ids: copy_int_array(snapshot.node_ids),
    parent_indices: copy_int_array(snapshot.parent_indices),
    local_trs: copy_trs_array(snapshot.local_trs),
  }
  Ok({
    snapshot: clean_snapshot,
    topo_order: order,
    dirty,
    cached_world,
    revision_ceiling,
  })
}

///|
pub fn SceneGraph::snapshot(self : SceneGraph) -> SceneSnapshot {
  {
    revision: self.snapshot.revision,
    node_ids: copy_int_array(self.snapshot.node_ids),
    parent_indices: copy_int_array(self.snapshot.parent_indices),
    local_trs: copy_trs_array(self.snapshot.local_trs),
  }
}

///|
pub fn SceneGraph::revision(self : SceneGraph) -> Int {
  self.snapshot.revision
}

///|
pub fn SceneGraph::node_count(self : SceneGraph) -> Int {
  self.snapshot.node_ids.length()
}

///|
pub fn SceneGraph::topo_order(self : SceneGraph) -> Array[Int] {
  copy_int_array(self.topo_order)
}

///|
pub fn SceneGraph::dirty_flags(self : SceneGraph) -> Array[Bool] {
  copy_bool_array(self.dirty)
}

///|
fn propagate_dirty_in_topo_order(
  parent_indices : Array[Int],
  topo_order : Array[Int],
  dirty : Array[Bool],
) -> Unit {
  for u in topo_order {
    let p = parent_indices[u]
    if p != -1 && dirty[p] {
      dirty[u] = true
    }
  }
}

///|
/// Applies a batch of edits transactionally (`SWB4-001`):
/// validates all parent indices, node IDs, TRS finiteness, acyclicity, and monotonic
/// revision advance BEFORE committing. Any error leaves prior snapshot and revision
/// completely untouched.
pub fn SceneGraph::apply_batch(
  self : SceneGraph,
  edits : Array[SceneEdit],
) -> Result[Int, SceneError] {
  let cand_ids = copy_int_array(self.snapshot.node_ids)
  let cand_parents = copy_int_array(self.snapshot.parent_indices)
  let cand_trs = copy_trs_array(self.snapshot.local_trs)
  let cand_dirty = copy_bool_array(self.dirty)
  let cand_world = copy_mat4_array(self.cached_world)

  for edit in edits {
    match edit {
      Reparent(node_id~, new_parent_id~) => {
        let idx = match find_node_index(cand_ids, node_id) {
          Some(i) => i
          None => return Err(UnknownNodeId(node_id))
        }
        let parent_idx = match new_parent_id {
          None => -1
          Some(pid) =>
            match find_node_index(cand_ids, pid) {
              Some(pi) => pi
              None => return Err(UnknownParent(node_idx=idx, parent_idx=-2))
            }
        }
        cand_parents[idx] = parent_idx
        cand_dirty[idx] = true
      }
      ReparentByIndex(node_idx~, new_parent_idx~) => {
        let n = cand_ids.length()
        if node_idx < 0 || node_idx >= n {
          return Err(UnknownNodeId(node_idx))
        }
        cand_parents[node_idx] = new_parent_idx
        cand_dirty[node_idx] = true
      }
      SetLocalTrs(node_id~, trs~) => {
        let idx = match find_node_index(cand_ids, node_id) {
          Some(i) => i
          None => return Err(UnknownNodeId(node_id))
        }
        cand_trs[idx] = trs
        cand_dirty[idx] = true
      }
      AddNode(node_id~, parent_id~, trs~) => {
        let new_idx = cand_ids.length()
        if new_idx >= MAX_SCENE_NODES {
          return Err(NodeCountExceeded(new_idx + 1))
        }
        let parent_idx = match parent_id {
          None => -1
          Some(pid) =>
            match find_node_index(cand_ids, pid) {
              Some(pi) => pi
              None => return Err(UnknownParent(node_idx=new_idx, parent_idx=-2))
            }
        }
        cand_ids.push(node_id)
        cand_parents.push(parent_idx)
        cand_trs.push(trs)
        cand_dirty.push(true)
        cand_world.push(Mat4::identity())
      }
    }
  }

  match validate_node_ids_unique(cand_ids) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match validate_trs_array(cand_trs) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let cand_order = match compute_topological_order(cand_parents) {
    Ok(o) => o
    Err(e) => return Err(e)
  }
  let next_rev = match
    v4_scene_next_revision(self.snapshot.revision, ceiling=self.revision_ceiling) {
    Ok(r) => r
    Err(e) => return Err(e)
  }

  // Propagate dirtiness top-down to all descendants before committing.
  propagate_dirty_in_topo_order(cand_parents, cand_order, cand_dirty)

  self.snapshot = {
    revision: next_rev,
    node_ids: cand_ids,
    parent_indices: cand_parents,
    local_trs: cand_trs,
  }
  self.topo_order = cand_order
  self.dirty = cand_dirty
  self.cached_world = cand_world
  Ok(next_rev)
}

///|
/// Applies a single scene edit transactionally (`SWB4-001`).
pub fn SceneGraph::apply_edit(
  self : SceneGraph,
  edit : SceneEdit,
) -> Result[Int, SceneError] {
  self.apply_batch([edit])
}

///|
/// Evaluates world matrices in strict parent-before-child topological order (`SWB4-002`):
/// `world[u] = world[parent[u]] * local[u]` (or `local[u]` for roots), propagating
/// dirtiness to descendants and verifying finiteness of every output matrix.
pub fn SceneGraph::evaluate_world_transforms(
  self : SceneGraph,
) -> Result[Array[Mat4], SceneError] {
  let n = self.snapshot.node_ids.length()
  propagate_dirty_in_topo_order(
    self.snapshot.parent_indices,
    self.topo_order,
    self.dirty,
  )
  let staged_world = copy_mat4_array(self.cached_world)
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
      Mat4::mul(staged_world[p], local_m)
    }
    if !v4_mat4_finite(world_m) {
      return Err(NonFiniteTransform(node_idx=u))
    }
    staged_world[u] = world_m
  }
  for i = 0; i < n; i = i + 1 {
    self.cached_world[i] = staged_world[i]
    self.dirty[i] = false
  }
  Ok(copy_mat4_array(self.cached_world))
}

///|
/// Stateless evaluation of a `SceneSnapshot` into parent-before-child world matrices (`SWB4-002`).
pub fn evaluate_world_transforms_snapshot(
  snapshot : SceneSnapshot,
) -> Result[Array[Mat4], SceneError] {
  let graph = match SceneGraph::from_snapshot(snapshot) {
    Ok(g) => g
    Err(e) => return Err(e)
  }
  graph.evaluate_world_transforms()
}

///|
/// Packs world matrices in deterministic node-index order (`0 ..< n`) into a
/// contiguous `16 * n` column-major `Float` (f32) buffer (`SWB4-002`).
pub fn pack_world_matrices_f32(worlds : Array[Mat4]) -> FixedArray[Float] {
  let n = worlds.length()
  let out : FixedArray[Float] = FixedArray::make(n * 16, (0.0 : Float))
  for i = 0; i < n; i = i + 1 {
    worlds[i].write_f32_into(out, i * 16)
  }
  out
}

///|
/// Evaluates dirty nodes and returns the deterministic packed f32 world matrix buffer (`SWB4-002`).
pub fn SceneGraph::evaluate_world_transforms_packed(
  self : SceneGraph,
) -> Result[FixedArray[Float], SceneError] {
  let worlds = match self.evaluate_world_transforms() {
    Ok(w) => w
    Err(e) => return Err(e)
  }
  Ok(pack_world_matrices_f32(worlds))
}
