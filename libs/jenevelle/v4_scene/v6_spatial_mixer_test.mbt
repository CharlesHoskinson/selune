///|
/// Blackbox acceptance and negative-control test suite for Jenevelle v6 spatial
/// math, counted dirty transforms, per-view culling, layer-filtered raycasting,
/// dynamic BVH, LOD selection, draw sorting, animation mixer, and conservative
/// posed bounds (`SWB6-001`..`SWB6-009`, `SWB6-064`, `SWB6-065`, `SWB6-069`).

///|
fn v6_approx(a : Double, b : Double, tol : Double) -> Bool {
  (a - b).abs() <= tol
}

///|
fn v6_vec3_approx(a : @v4_scene.Vec3, b : @v4_scene.Vec3, tol : Double) -> Bool {
  a.distance(b) <= tol
}

///|
fn v6_quat_approx(a : @v4_scene.Quat, b : @v4_scene.Quat, tol : Double) -> Bool {
  let d_pos = (a.x - b.x).abs() +
    (a.y - b.y).abs() +
    (a.z - b.z).abs() +
    (a.w - b.w).abs()
  let d_neg = (a.x + b.x).abs() +
    (a.y + b.y).abs() +
    (a.z + b.z).abs() +
    (a.w + b.w).abs()
  let best = if d_pos < d_neg { d_pos } else { d_neg }
  best <= tol
}

///|
test "SWB6-001: apply_edit_batch rolls back mixed valid+cyclic and missing-node batches atomically" {
  let id_trs = @v4_scene.Trs::identity()
  let child_trs = @v4_scene.Trs::new(
    @v4_scene.Vec3::new(2.0, 0.0, 0.0),
    @v4_scene.Quat::identity(),
    @v4_scene.Vec3::one(),
  )
  let leaf_trs = @v4_scene.Trs::new(
    @v4_scene.Vec3::new(0.0, 3.0, 0.0),
    @v4_scene.Quat::identity(),
    @v4_scene.Vec3::one(),
  )
  let snap : @v4_scene.SceneSnapshot = {
    revision: 5,
    node_ids: [10, 20, 30],
    parent_indices: [-1, 0, 1],
    local_trs: [id_trs, child_trs, leaf_trs],
  }
  let graph = match @v4_scene.SceneGraph::from_snapshot(snap) {
    Ok(g) => g
    Err(_) => fail("from_snapshot failed")
  }
  let before_worlds = match graph.evaluate_world_transforms() {
    Ok(w) => w
    Err(_) => fail("initial evaluate failed")
  }
  let before_snap = graph.snapshot()

  // Mixed batch: valid SetLocalTrs on node 20 followed by cyclic reparent 10 -> 30.
  let moved_trs = @v4_scene.Trs::new(
    @v4_scene.Vec3::new(99.0, 42.0, -7.0),
    @v4_scene.Quat::identity(),
    @v4_scene.Vec3::one(),
  )
  let cyclic_res = @v4_scene.apply_edit_batch(graph, [
    SetLocalTrs(node_id=20, trs=moved_trs),
    Reparent(node_id=10, new_parent_id=Some(30)),
  ])
  match cyclic_res {
    Err(CycleDetected(_)) => ()
    _ => fail("expected CycleDetected on mixed valid+cyclic batch")
  }
  assert_true(
    @v4_scene.verify_atomic_batch_rollback(before_snap, before_worlds, graph),
  )

  // Mixed batch: valid AddNode + valid SetLocalTrs followed by missing node reference.
  let missing_res = graph.apply_edit_batch([
    AddNode(node_id=40, parent_id=Some(20), trs=id_trs),
    SetLocalTrs(node_id=20, trs=moved_trs),
    Reparent(node_id=999, new_parent_id=Some(10)),
  ])
  match missing_res {
    Err(UnknownNodeId(999)) => ()
    _ => fail("expected UnknownNodeId(999) on missing node reference")
  }
  assert_true(
    @v4_scene.verify_atomic_batch_rollback(before_snap, before_worlds, graph),
  )

  // Out-of-range parent index after valid edit also rolls back atomically.
  let bad_idx_res = graph.apply_edit_batch([
    SetLocalTrs(node_id=30, trs=moved_trs),
    ReparentByIndex(node_idx=1, new_parent_idx=77),
  ])
  match bad_idx_res {
    Err(UnknownParent(_)) => ()
    _ => fail("expected UnknownParent on out-of-range parent index")
  }
  assert_true(
    @v4_scene.verify_atomic_batch_rollback(before_snap, before_worlds, graph),
  )

  // Negative control: a valid batch commits and diverges from prior snapshot, so rollback check fails.
  let ok_rev = match
    graph.apply_edit_batch([SetLocalTrs(node_id=20, trs=moved_trs)]) {
    Ok(r) => r
    Err(_) => fail("valid batch failed")
  }
  assert_eq(ok_rev, 6)
  assert_false(
    @v4_scene.verify_atomic_batch_rollback(before_snap, before_worlds, graph),
  )
}

///|
test "SWB6-002: evaluate_dirty_transforms skips clean sibling subtree with 0 matrix multiplications" {
  let id = @v4_scene.Trs::identity()
  let shift_a = @v4_scene.Trs::new(
    @v4_scene.Vec3::new(1.0, 0.0, 0.0),
    @v4_scene.Quat::identity(),
    @v4_scene.Vec3::one(),
  )
  let shift_b = @v4_scene.Trs::new(
    @v4_scene.Vec3::new(0.0, 5.0, 0.0),
    @v4_scene.Quat::identity(),
    @v4_scene.Vec3::one(),
  )
  // Tree: root(0) -> A1(1)->A2(2)->A3(3) and B1(4)->B2(5)->B3(6)
  let snap : @v4_scene.SceneSnapshot = {
    revision: 0,
    node_ids: [0, 1, 2, 3, 4, 5, 6],
    parent_indices: [-1, 0, 1, 2, 0, 4, 5],
    local_trs: [id, shift_a, shift_a, shift_a, shift_b, shift_b, shift_b],
  }
  let graph = match @v4_scene.SceneGraph::from_snapshot(snap) {
    Ok(g) => g
    Err(_) => fail("from_snapshot failed")
  }
  let (worlds0, muls0) = match @v4_scene.evaluate_dirty_transforms(graph) {
    Ok(res) => res
    Err(_) => fail("initial dirty eval failed")
  }
  assert_eq(muls0, 6)

  // Clean re-evaluation incurs 0 matrix multiplications.
  let (_, muls_clean) = match graph.evaluate_dirty_transforms() {
    Ok(res) => res
    Err(_) => fail("clean eval failed")
  }
  assert_eq(muls_clean, 0)

  // Mutate only parent A1(1); sibling subtree B1(4), B2(5), B3(6) stays clean.
  let moved_a1 = @v4_scene.Trs::new(
    @v4_scene.Vec3::new(10.0, 0.0, 0.0),
    @v4_scene.Quat::identity(),
    @v4_scene.Vec3::one(),
  )
  match graph.apply_edit_batch([SetLocalTrs(node_id=1, trs=moved_a1)]) {
    Ok(_) => ()
    Err(_) => fail("edit A1 failed")
  }
  let detailed = match graph.evaluate_dirty_transforms_detailed() {
    Ok(r) => r
    Err(_) => fail("detailed eval failed")
  }
  assert_eq(detailed.matrix_mul_count, 3)
  assert_eq(detailed.recomputed_count, 3)
  // Root and sibling subtree B incurred strictly 0 matrix multiplications.
  assert_eq(detailed.per_node_mul_counts[0], 0)
  assert_eq(detailed.per_node_mul_counts[4], 0)
  assert_eq(detailed.per_node_mul_counts[5], 0)
  assert_eq(detailed.per_node_mul_counts[6], 0)
  // Mutated subtree A incurred 1 mul per node.
  assert_eq(detailed.per_node_mul_counts[1], 1)
  assert_eq(detailed.per_node_mul_counts[2], 1)
  assert_eq(detailed.per_node_mul_counts[3], 1)
  // World position of A3 updated from x=3 to x=12, while B3 stayed identically y=15.
  let a3 = detailed.world_matrices[3].transform_point(@v4_scene.Vec3::zero())
  let b3 = detailed.world_matrices[6].transform_point(@v4_scene.Vec3::zero())
  assert_true(v6_vec3_approx(a3, @v4_scene.Vec3::new(12.0, 0.0, 0.0), 1.0e-9))
  assert_true(v6_vec3_approx(b3, @v4_scene.Vec3::new(0.0, 15.0, 0.0), 1.0e-9))
  assert_eq(detailed.world_matrices[4], worlds0[4])
  assert_eq(detailed.world_matrices[5], worlds0[5])
  assert_eq(detailed.world_matrices[6], worlds0[6])
}

///|
test "SWB6-003: perspective and orthographic clip-Z projection parity for OpenGL [-1,1] and WebGPU [0,1]" {
  let near = 0.5
  let far = 50.0
  let aspect = 2.0
  let fov = @v4_scene.DET_HALF_PI // 90 deg -> tan(45 deg) = 1.0

  let p_gl = match
    @v4_scene.perspective_projection(fov, aspect, near, far, OpenGlNegOneToOne) {
    Ok(m) => m
    Err(_) => fail("p_gl failed")
  }
  let p_wgpu = match
    @v4_scene.perspective_projection(fov, aspect, near, far, WebGpuZeroToOne) {
    Ok(m) => m
    Err(_) => fail("p_wgpu failed")
  }
  let near_pt = @v4_scene.Vec3::new(0.0, 0.0, -near)
  let far_pt = @v4_scene.Vec3::new(0.0, 0.0, -far)
  // Top-right corner on near plane: y = near * tan(45) = 0.5, x = aspect * y = 1.0
  let corner_near = @v4_scene.Vec3::new(aspect * near, near, -near)

  let gl_near = match @v4_scene.project_point_to_ndc(p_gl, near_pt) {
    Ok(v) => v
    Err(_) => fail("gl_near failed")
  }
  let gl_far = match @v4_scene.project_point_to_ndc(p_gl, far_pt) {
    Ok(v) => v
    Err(_) => fail("gl_far failed")
  }
  let gl_corner = match @v4_scene.project_point_to_ndc(p_gl, corner_near) {
    Ok(v) => v
    Err(_) => fail("gl_corner failed")
  }
  assert_true(v6_approx(gl_near.z, -1.0, 1.0e-9))
  assert_true(v6_approx(gl_far.z, 1.0, 1.0e-9))
  assert_true(
    v6_vec3_approx(gl_corner, @v4_scene.Vec3::new(1.0, 1.0, -1.0), 1.0e-9),
  )

  let wgpu_near = match @v4_scene.project_point_to_ndc(p_wgpu, near_pt) {
    Ok(v) => v
    Err(_) => fail("wgpu_near failed")
  }
  let wgpu_far = match @v4_scene.project_point_to_ndc(p_wgpu, far_pt) {
    Ok(v) => v
    Err(_) => fail("wgpu_far failed")
  }
  let wgpu_corner = match @v4_scene.project_point_to_ndc(p_wgpu, corner_near) {
    Ok(v) => v
    Err(_) => fail("wgpu_corner failed")
  }
  assert_true(v6_approx(wgpu_near.z, 0.0, 1.0e-9))
  assert_true(v6_approx(wgpu_far.z, 1.0, 1.0e-9))
  assert_true(
    v6_vec3_approx(wgpu_corner, @v4_scene.Vec3::new(1.0, 1.0, 0.0), 1.0e-9),
  )

  // Negative control: swapped backend fails near-plane clip-Z target.
  assert_false(v6_approx(gl_near.z, 0.0, 0.1))
  assert_false(v6_approx(wgpu_near.z, -1.0, 0.1))

  // Orthographic projections on both backends.
  let o_gl = match
    @v4_scene.orthographic_projection(
      -10.0,
      10.0,
      -5.0,
      5.0,
      1.0,
      101.0,
      OpenGlNegOneToOne,
    ) {
    Ok(m) => m
    Err(_) => fail("o_gl failed")
  }
  let o_wgpu = match
    @v4_scene.orthographic_projection(
      -10.0,
      10.0,
      -5.0,
      5.0,
      1.0,
      101.0,
      WebGpuZeroToOne,
    ) {
    Ok(m) => m
    Err(_) => fail("o_wgpu failed")
  }
  let o_gl_near = match
    @v4_scene.project_point_to_ndc(o_gl, @v4_scene.Vec3::new(-10.0, -5.0, -1.0)) {
    Ok(v) => v
    Err(_) => fail("o_gl_near")
  }
  let o_gl_far = match
    @v4_scene.project_point_to_ndc(o_gl, @v4_scene.Vec3::new(10.0, 5.0, -101.0)) {
    Ok(v) => v
    Err(_) => fail("o_gl_far")
  }
  let o_wgpu_near = match
    @v4_scene.project_point_to_ndc(o_wgpu, @v4_scene.Vec3::new(-10.0, -5.0, -1.0)) {
    Ok(v) => v
    Err(_) => fail("o_wgpu_near")
  }
  let o_wgpu_far = match
    @v4_scene.project_point_to_ndc(o_wgpu, @v4_scene.Vec3::new(10.0, 5.0, -101.0)) {
    Ok(v) => v
    Err(_) => fail("o_wgpu_far")
  }
  assert_true(
    v6_vec3_approx(o_gl_near, @v4_scene.Vec3::new(-1.0, -1.0, -1.0), 1.0e-9),
  )
  assert_true(
    v6_vec3_approx(o_gl_far, @v4_scene.Vec3::new(1.0, 1.0, 1.0), 1.0e-9),
  )
  assert_true(
    v6_vec3_approx(o_wgpu_near, @v4_scene.Vec3::new(-1.0, -1.0, 0.0), 1.0e-9),
  )
  assert_true(
    v6_vec3_approx(o_wgpu_far, @v4_scene.Vec3::new(1.0, 1.0, 1.0), 1.0e-9),
  )
}

///|
test "SWB6-004: per-view frustum culling separates camera pass and shadow view independently" {
  let cam_view = match
    @v4_scene.look_at_view_matrix(
      @v4_scene.Vec3::new(0.0, 0.0, 0.0),
      @v4_scene.Vec3::new(0.0, 0.0, -10.0),
      @v4_scene.Vec3::new(0.0, 1.0, 0.0),
    ) {
    Ok(m) => m
    Err(_) => fail("cam_view")
  }
  let shadow_view = match
    @v4_scene.look_at_view_matrix(
      @v4_scene.Vec3::new(0.0, 20.0, 0.0),
      @v4_scene.Vec3::new(0.0, 0.0, 0.0),
      @v4_scene.Vec3::new(0.0, 0.0, -1.0),
    ) {
    Ok(m) => m
    Err(_) => fail("shadow_view")
  }
  let candidates : Array[@v4_scene.CullCandidate] = [
    // Camera-visible object in front of camera at z = -5
    {
      object_id: 1,
      world_bounds: {
        min: @v4_scene.Vec3::new(-1.0, -1.0, -6.0),
        max: @v4_scene.Vec3::new(1.0, 1.0, -4.0),
      },
      layer_mask: 0x1U,
    },
    // Shadow-only caster BEHIND camera at z = +8, still inside shadow ortho volume
    {
      object_id: 2,
      world_bounds: {
        min: @v4_scene.Vec3::new(-1.0, -1.0, 7.0),
        max: @v4_scene.Vec3::new(1.0, 1.0, 9.0),
      },
      layer_mask: 0x1U,
    },
    // Far off-frustum mesh outside both views
    {
      object_id: 3,
      world_bounds: {
        min: @v4_scene.Vec3::new(500.0, 500.0, 500.0),
        max: @v4_scene.Vec3::new(502.0, 502.0, 502.0),
      },
      layer_mask: 0x1U,
    },
  ]
  for backend in [@v4_scene.ClipDepthBackend::OpenGlNegOneToOne, WebGpuZeroToOne] {
    let cam_proj = match
      @v4_scene.perspective_projection(
        @v4_scene.DET_HALF_PI,
        1.0,
        1.0,
        20.0,
        backend,
      ) {
      Ok(m) => m
      Err(_) => fail("cam_proj")
    }
    let shadow_proj = match
      @v4_scene.orthographic_projection(
        -15.0,
        15.0,
        -15.0,
        15.0,
        1.0,
        40.0,
        backend,
      ) {
      Ok(m) => m
      Err(_) => fail("shadow_proj")
    }
    let cam_vp = @v4_scene.Mat4::mul(cam_proj, cam_view)
    let shadow_vp = @v4_scene.Mat4::mul(shadow_proj, shadow_view)

    let cam_vis = match
      @v4_scene.cull_candidates_for_view(cam_vp, backend, candidates) {
      Ok(v) => v
      Err(_) => fail("cam cull")
    }
    let shadow_vis = match
      @v4_scene.cull_candidates_for_view(shadow_vp, backend, candidates) {
      Ok(v) => v
      Err(_) => fail("shadow cull")
    }
    assert_eq(cam_vis, [1])
    assert_eq(shadow_vis, [1, 2])

    // Negative control: inverting a frustum plane normal drops camera-visible object 1.
    let frustum = match @v4_scene.extract_frustum_planes(cam_vp, backend) {
      Ok(f) => f
      Err(_) => fail("extract_frustum_planes")
    }
    let p4 = frustum.planes[4]
    let broken_planes : Array[@v4_scene.FrustumPlane] = [
      frustum.planes[0],
      frustum.planes[1],
      frustum.planes[2],
      frustum.planes[3],
      { normal: p4.normal.scale(-1.0), d: -p4.d },
      frustum.planes[5],
    ]
    let broken_frustum : @v4_scene.ViewFrustum = { planes: broken_planes }
    assert_false(broken_frustum.intersects_aabb(candidates[0].world_bounds))
  }
}

///|
test "SWB6-005 & SWB6-006: layer-filtered raycaster and dynamic BVH match exhaustive across edits" {
  // Build 18 triangles across layers 0x1, 0x2, 0x4 plus a closer disabled-layer blocker.
  let prims : Array[@v4_scene.RayTrianglePrimitive] = [
    // Closer blocker on layer 0x2 (disabled when active_mask = 0x1) at z = -2
    {
      object_id: 900,
      primitive_id: 0,
      instance_id: 0,
      layer_mask: 0x2U,
      v0: @v4_scene.Vec3::new(-2.0, -2.0, -2.0),
      v1: @v4_scene.Vec3::new(2.0, -2.0, -2.0),
      v2: @v4_scene.Vec3::new(0.0, 2.0, -2.0),
    },
    // Target instanced mesh on layer 0x1 at z = -5 (instance 3) and z = -9 (instance 7)
    {
      object_id: 101,
      primitive_id: 4,
      instance_id: 3,
      layer_mask: 0x1U,
      v0: @v4_scene.Vec3::new(-2.0, -2.0, -5.0),
      v1: @v4_scene.Vec3::new(2.0, -2.0, -5.0),
      v2: @v4_scene.Vec3::new(0.0, 2.0, -5.0),
    },
    {
      object_id: 101,
      primitive_id: 5,
      instance_id: 7,
      layer_mask: 0x1U,
      v0: @v4_scene.Vec3::new(-2.0, -2.0, -9.0),
      v1: @v4_scene.Vec3::new(2.0, -2.0, -9.0),
      v2: @v4_scene.Vec3::new(0.0, 2.0, -9.0),
    },
  ]
  for i = 0; i < 15; i = i + 1 {
    let x0 = (i - 7).to_double() * 2.5
    let z0 = -4.0 - (i % 4).to_double() * 3.0
    let mask = if i % 3 == 0 { 0x1U } else if i % 3 == 1 { 0x4U } else { 0x3U }
    prims.push({
      object_id: 200 + i,
      primitive_id: i * 2,
      instance_id: i % 5,
      layer_mask: mask,
      v0: @v4_scene.Vec3::new(x0 - 0.9, -1.0, z0),
      v1: @v4_scene.Vec3::new(x0 + 0.9, -1.0, z0),
      v2: @v4_scene.Vec3::new(x0, 1.2, z0),
    })
  }
  let bvh = @v4_scene.DynamicBvh::build(prims, revision=1)
  let center_ray = match
    @v4_scene.Ray::new(
      @v4_scene.Vec3::new(0.0, 0.0, 0.0),
      @v4_scene.Vec3::new(0.0, 0.0, -1.0),
    ) {
    Ok(r) => r
    Err(_) => fail("center_ray")
  }
  // Layer 0x1 omits closer layer-0x2 blocker (object 900) and orders instance 3 before instance 7.
  let hits_ex = @v4_scene.raycast_exhaustive(center_ray, prims, 0x1U)
  let hits_bvh = bvh.raycast(center_ray, 0x1U)
  assert_eq(hits_bvh, hits_ex)
  assert_true(hits_bvh.length() >= 2)
  assert_eq(hits_bvh[0].object_id, 101)
  assert_eq(hits_bvh[0].primitive_id, 4)
  assert_eq(hits_bvh[0].instance_id, 3)
  assert_true(v6_approx(hits_bvh[0].distance, 5.0, 1.0e-9))
  assert_eq(hits_bvh[1].object_id, 101)
  assert_eq(hits_bvh[1].instance_id, 7)
  assert_true(hits_bvh[0].distance <= hits_bvh[1].distance)

  // Screen-unprojected ray via inverse view-projection hits the exact same target.
  let view = match
    @v4_scene.look_at_view_matrix(
      @v4_scene.Vec3::zero(),
      @v4_scene.Vec3::new(0.0, 0.0, -1.0),
      @v4_scene.Vec3::new(0.0, 1.0, 0.0),
    ) {
    Ok(m) => m
    Err(_) => fail("view")
  }
  let proj = match
    @v4_scene.perspective_projection(
      @v4_scene.DET_HALF_PI,
      1.0,
      0.5,
      50.0,
      WebGpuZeroToOne,
    ) {
    Ok(m) => m
    Err(_) => fail("proj")
  }
  let inv_vp = match @v4_scene.Mat4::mul(proj, view).invert() {
    Some(m) => m
    None => fail("invert vp failed")
  }
  let screen_ray = match
    @v4_scene.unproject_screen_ray(0.0, 0.0, inv_vp, WebGpuZeroToOne) {
    Ok(r) => r
    Err(_) => fail("unproject_screen_ray")
  }
  let screen_hits = bvh.raycast(screen_ray, 0x1U)
  assert_eq(screen_hits.length(), hits_ex.length())
  assert_eq(screen_hits[0].object_id, 101)

  // Move a triangle far across a BVH split plane to x = +40, z = -6.
  let stale_bvh = @v4_scene.DynamicBvh::build(prims, revision=1)
  let edited : Array[@v4_scene.RayTrianglePrimitive] = []
  for i = 0; i < prims.length(); i = i + 1 {
    if i == 1 {
      edited.push({
        ..prims[i],
        v0: @v4_scene.Vec3::new(39.0, -1.0, -6.0),
        v1: @v4_scene.Vec3::new(41.0, -1.0, -6.0),
        v2: @v4_scene.Vec3::new(40.0, 1.5, -6.0),
      })
    } else {
      edited.push(prims[i])
    }
  }
  let moved_ray = match
    @v4_scene.Ray::new(
      @v4_scene.Vec3::new(40.0, 0.0, 0.0),
      @v4_scene.Vec3::new(0.0, 0.0, -1.0),
    ) {
    Ok(r) => r
    Err(_) => fail("moved_ray")
  }
  // Negative control: stale BVH misses moved triangle while exhaustive hits it.
  let stale_hits = stale_bvh.raycast(moved_ray, 0x1U)
  let edited_ex = @v4_scene.raycast_exhaustive(moved_ray, edited, 0x1U)
  assert_eq(stale_hits.length(), 0)
  assert_eq(edited_ex.length(), 1)

  // Refit restores 100% equivalence across moved triangle and seeded ray corpus.
  bvh.refit(edited, 2)
  assert_eq(bvh.revision(), 2)
  assert_eq(bvh.raycast(moved_ray, 0x1U), edited_ex)
  let mut seed = 1337U
  for _r = 0; _r < 32; _r = _r + 1 {
    seed = @v4_scene.xorshift32(seed)
    let ox = @v4_scene.u32_to_signed_f64(seed) * 18.0
    seed = @v4_scene.xorshift32(seed)
    let oy = @v4_scene.u32_to_signed_f64(seed) * 1.5
    seed = @v4_scene.xorshift32(seed)
    let dx = @v4_scene.u32_to_signed_f64(seed) * 0.25
    let ray = match
      @v4_scene.Ray::new(
        @v4_scene.Vec3::new(ox, oy, 2.0),
        @v4_scene.Vec3::new(dx, 0.0, -1.0),
      ) {
      Ok(r) => r
      Err(_) => fail("seeded ray")
    }
    assert_eq(
      bvh.raycast(ray, 0xFFFFFFFFU),
      @v4_scene.raycast_exhaustive(ray, edited, 0xFFFFFFFFU),
    )
  }
}

///|
test "SWB6-007: distance and visibility-mask LOD selection skips disabled detail layers" {
  let tiers : Array[@v4_scene.LodTier] = [
    { tier_id: 0, min_distance: 0.0, layer_mask: 0x2U }, // High detail on layer 1
    { tier_id: 1, min_distance: 10.0, layer_mask: 0x1U }, // Mid detail on layer 0
    { tier_id: 2, min_distance: 30.0, layer_mask: 0x1U }, // Low detail on layer 0
  ]
  // Both layers active (0x3): traverses all three thresholds cleanly.
  assert_eq(
    @v4_scene.select_lod_tier(tiers, 4.0, 0x3U),
    Ok(Some(tiers[0])),
  )
  assert_eq(
    @v4_scene.select_lod_tier(tiers, 15.0, 0x3U),
    Ok(Some(tiers[1])),
  )
  assert_eq(
    @v4_scene.select_lod_tier(tiers, 42.0, 0x3U),
    Ok(Some(tiers[2])),
  )

  // Negative control: inside high-detail threshold (4.0) with high-detail layer 0x2 disabled.
  assert_eq(@v4_scene.select_lod_tier(tiers, 4.0, 0x1U), Ok(None))
  // At 15.0 with layer 0x1 active, mid-detail tier 1 activates.
  assert_eq(
    @v4_scene.select_lod_tier(tiers, 15.0, 0x1U),
    Ok(Some(tiers[1])),
  )
  // World-position helper respects object_layer_mask as well.
  assert_eq(
    @v4_scene.select_lod_tier_for_positions(
      tiers,
      0x4U,
      @v4_scene.Vec3::zero(),
      @v4_scene.Vec3::new(15.0, 0.0, 0.0),
      0x1U,
    ),
    Ok(None),
  )
}

///|
test "SWB6-008 & SWB6-009: deterministic rational timeline, draw sorting, and steady-state cache" {
  let clk_a = @v4_scene.RationalTimelineClock::new()
  let clk_b = @v4_scene.RationalTimelineClock::new()
  let steps : Array[(@v4_scene.RationalClock, Bool)] = [
    (@v4_scene.RationalClock::new(1L, 60L), false),
    (@v4_scene.RationalClock::new(1L, 30L), true),
    (@v4_scene.RationalClock::new(1L, 24L), false),
  ]
  for step in steps {
    let (dt, pause_now) = step
    if pause_now {
      clk_a.pause()
      clk_b.pause()
    } else {
      clk_a.resume_clock()
      clk_b.resume_clock()
    }
    let ta = match clk_a.advance(dt) {
      Ok(v) => v
      Err(_) => fail("clk_a advance")
    }
    let tb = match clk_b.advance(dt) {
      Ok(v) => v
      Err(_) => fail("clk_b advance")
    }
    assert_eq(ta, tb)
  }
  assert_eq(clk_a.current_time(), @v4_scene.RationalClock::new(7L, 120L))

  // Draw sorting: opaque front-to-back, blended back-to-front, equal-depth stable_id tie-break.
  let draws : Array[@v4_scene.DrawSortItem] = [
    { stable_id: 20, pass_kind: Blended, view_depth: 5.0, pipeline_key: 2, material_key: 1 },
    { stable_id: 10, pass_kind: Blended, view_depth: 5.0, pipeline_key: 2, material_key: 1 },
    { stable_id: 30, pass_kind: Blended, view_depth: 12.0, pipeline_key: 2, material_key: 1 },
    { stable_id: 4, pass_kind: Opaque, view_depth: 8.0, pipeline_key: 1, material_key: 1 },
    { stable_id: 2, pass_kind: Opaque, view_depth: 3.0, pipeline_key: 1, material_key: 1 },
    { stable_id: 1, pass_kind: Opaque, view_depth: 3.0, pipeline_key: 1, material_key: 1 },
  ]
  let sorted = match @v4_scene.sort_draw_items(draws) {
    Ok(s) => s
    Err(_) => fail("sort_draw_items failed")
  }
  let ids : Array[Int] = []
  for item in sorted {
    ids.push(item.stable_id)
  }
  assert_eq(ids, [1, 2, 4, 30, 10, 20])

  // Steady-state GPU state cache elides redundant binds on consecutive identical frames.
  let cache = @v4_scene.DrawStateCache::new()
  let uniform_frame : Array[@v4_scene.DrawSortItem] = [
    { stable_id: 1, pass_kind: Opaque, view_depth: 1.0, pipeline_key: 7, material_key: 9 },
    { stable_id: 2, pass_kind: Opaque, view_depth: 2.0, pipeline_key: 7, material_key: 9 },
  ]
  let f1 = cache.submit_frame(uniform_frame)
  assert_eq(f1.state_calls_emitted, 2)
  assert_eq(f1.state_calls_elided, 2)
  let f2 = cache.submit_frame(uniform_frame)
  assert_eq(f2.state_calls_emitted, 0)
  assert_eq(f2.state_calls_elided, 4)
  // Negative control: external unresynchronized pipeline mutation detected immediately.
  assert_true(cache.verify_synchronized(Some(7), Some(9)))
  assert_false(cache.verify_synchronized(Some(99), Some(9)))
}

///|
test "SWB6-064 & SWB6-065: TRS sampling with antipodal sign flip, mixer loop/pause/seek, and guarded transitions" {
  let rest = [@v4_scene.Trs::identity()]
  let q0 = @v4_scene.Quat::identity()
  let q90 = match
    @v4_scene.Quat::from_axis_angle(
      @v4_scene.Vec3::new(0.0, 1.0, 0.0),
      @v4_scene.DET_HALF_PI,
    ) {
    Some(q) => q
    None => fail("q90")
  }
  // Antipodal sign flip (-q90) represents the identical 90-degree rotation.
  let neg_q90 = @v4_scene.Quat::new(-q90.x, -q90.y, -q90.z, -q90.w)
  let q45 = match
    @v4_scene.Quat::from_axis_angle(
      @v4_scene.Vec3::new(0.0, 1.0, 0.0),
      @v4_scene.DET_HALF_PI * 0.5,
    ) {
    Some(q) => q
    None => fail("q45")
  }

  // Unnamed clip (clip_id = "") exercising STEP, LINEAR with antipodal flip, and CUBICSPLINE.
  let unnamed_clip : @v4_scene.AnimationClip = {
    clip_id: "",
    duration: @v4_scene.RationalClock::new(2L, 1L),
    translation_tracks: [
      {
        node_idx: 0,
        mode: CubicSpline,
        times: [
          @v4_scene.RationalClock::new(0L, 1L),
          @v4_scene.RationalClock::new(1L, 2L),
          @v4_scene.RationalClock::new(2L, 1L),
        ],
        values: [
          @v4_scene.Vec3::zero(),
          @v4_scene.Vec3::zero(),
          @v4_scene.Vec3::new(4.0, 0.0, 0.0),
          @v4_scene.Vec3::new(4.0, 0.0, 0.0),
          @v4_scene.Vec3::new(2.0, 0.0, 0.0),
          @v4_scene.Vec3::new(0.0, 0.0, 0.0),
          @v4_scene.Vec3::zero(),
          @v4_scene.Vec3::new(5.0, 0.0, 0.0),
          @v4_scene.Vec3::zero(),
        ],
      },
    ],
    rotation_tracks: [
      {
        node_idx: 0,
        mode: Linear,
        times: [
          @v4_scene.RationalClock::new(0L, 1L),
          @v4_scene.RationalClock::new(1L, 1L),
        ],
        values: [q0, neg_q90],
      },
    ],
    scale_tracks: [
      {
        node_idx: 0,
        mode: Step,
        times: [
          @v4_scene.RationalClock::new(0L, 1L),
          @v4_scene.RationalClock::new(1L, 1L),
        ],
        values: [@v4_scene.Vec3::one(), @v4_scene.Vec3::new(2.0, 2.0, 2.0)],
      },
    ],
  }
  let mid_pose = match
    @v4_scene.sample_clip_v6(
      unnamed_clip,
      rest,
      @v4_scene.RationalClock::new(1L, 2L),
    ) {
    Ok(p) => p
    Err(_) => fail("sample_clip_v6 failed")
  }
  // Shortest-arc slerp lands on +45 deg, NOT long-arc 135 deg spin.
  assert_true(v6_quat_approx(mid_pose.local_trs[0].rotation, q45, 1.0e-6))
  // STEP holds initial scale (1,1,1) at t = 0.5 < 1.0.
  assert_true(
    v6_vec3_approx(mid_pose.local_trs[0].scale, @v4_scene.Vec3::one(), 1.0e-9),
  )

  // CubicSpline rotation track with antipodal flip also avoids long-arc spin / zero quat.
  let spline_rot_clip : @v4_scene.AnimationClip = {
    clip_id: "spline_rot",
    duration: @v4_scene.RationalClock::new(1L, 1L),
    translation_tracks: [],
    rotation_tracks: [
      {
        node_idx: 0,
        mode: CubicSpline,
        times: [
          @v4_scene.RationalClock::new(0L, 1L),
          @v4_scene.RationalClock::new(1L, 1L),
        ],
        values: [
          @v4_scene.Quat::new(0.0, 0.0, 0.0, 0.0),
          q0,
          @v4_scene.Quat::new(0.0, 0.0, 0.0, 0.0),
          @v4_scene.Quat::new(0.0, 0.0, 0.0, 0.0),
          neg_q90,
          @v4_scene.Quat::new(0.0, 0.0, 0.0, 0.0),
        ],
      },
    ],
    scale_tracks: [],
  }
  let spline_mid = match
    @v4_scene.sample_clip_v6(
      spline_rot_clip,
      rest,
      @v4_scene.RationalClock::new(1L, 2L),
    ) {
    Ok(p) => p
    Err(_) => fail("cubicspline antipodal failed")
  }
  assert_true(v6_quat_approx(spline_mid.local_trs[0].rotation, q45, 1.0e-5))

  // Multi-action AnimationMixer: loop, pause, guarded transitions, unity weights, backward seek mid-crossfade.
  let idle_clip : @v4_scene.AnimationClip = {
    clip_id: "idle",
    duration: @v4_scene.RationalClock::new(1L, 1L),
    translation_tracks: [
      {
        node_idx: 0,
        mode: Linear,
        times: [
          @v4_scene.RationalClock::new(0L, 1L),
          @v4_scene.RationalClock::new(1L, 1L),
        ],
        values: [@v4_scene.Vec3::zero(), @v4_scene.Vec3::new(0.0, 2.0, 0.0)],
      },
    ],
    rotation_tracks: [],
    scale_tracks: [],
  }
  let run_clip : @v4_scene.AnimationClip = {
    clip_id: "run",
    duration: @v4_scene.RationalClock::new(1L, 1L),
    translation_tracks: [
      {
        node_idx: 0,
        mode: Linear,
        times: [
          @v4_scene.RationalClock::new(0L, 1L),
          @v4_scene.RationalClock::new(1L, 1L),
        ],
        values: [
          @v4_scene.Vec3::new(10.0, 0.0, 0.0),
          @v4_scene.Vec3::new(20.0, 0.0, 0.0),
        ],
      },
    ],
    rotation_tracks: [],
    scale_tracks: [],
  }
  let clips : Map[String, @v4_scene.AnimationClip] = Map([
    ("idle", idle_clip),
    ("run", run_clip),
  ])
  let rules : Array[@v4_scene.TransitionRule] = [
    {
      from_state: "idle",
      to_state: "run",
      guard_name: "is_moving",
      duration: @v4_scene.RationalClock::new(1L, 1L),
    },
  ]
  let mixer = match @v4_scene.AnimationMixer::new("idle", clips, rules, rest) {
    Ok(m) => m
    Err(_) => fail("AnimationMixer::new failed")
  }
  // Negative control: refuse undeclared transition and guard-false transition.
  match mixer.request_transition("fly", Map([("is_moving", true)])) {
    Err(UnguardedTransition(_)) => ()
    _ => fail("undeclared transition must be refused")
  }
  match mixer.request_transition("run", Map([("is_moving", false)])) {
    Err(UnguardedTransition(_)) => ()
    _ => fail("guard-false transition must be refused")
  }
  // Advance to t = 1/2, pause (verify time freezes), resume, start guarded crossfade.
  ignore(mixer.advance(@v4_scene.RationalClock::new(1L, 2L)))
  mixer.pause()
  ignore(mixer.advance(@v4_scene.RationalClock::new(1L, 4L)))
  assert_eq(mixer.current_time(), @v4_scene.RationalClock::new(1L, 2L))
  mixer.resume_playback()
  match mixer.request_transition("run", Map([("is_moving", true)])) {
    Ok(_) => ()
    Err(_) => fail("guarded transition should succeed")
  }

  // Evaluate mid-crossfade at t = 3/4 (alpha = 0.25).
  ignore(mixer.advance(@v4_scene.RationalClock::new(1L, 4L)))
  let eval_q1 = match mixer.evaluate() {
    Ok(r) => r
    Err(_) => fail("eval at 3/4 failed")
  }
  assert_true(v6_approx(eval_q1.weight_sum, 1.0, 1.0e-12))
  assert_eq(eval_q1.normalized_weights.length(), 2)

  // Advance further to t = 1/1 (alpha = 0.5), then SEEK BACKWARD mid-crossfade to 3/4.
  ignore(mixer.advance(@v4_scene.RationalClock::new(1L, 4L)))
  let eval_mid = match mixer.evaluate() {
    Ok(r) => r
    Err(_) => fail("eval at 1/1 failed")
  }
  assert_true(v6_approx(eval_mid.weight_sum, 1.0, 1.0e-12))
  assert_true(eval_mid.pose_bytes != eval_q1.pose_bytes)

  ignore(mixer.seek(@v4_scene.RationalClock::new(3L, 4L)))
  let eval_q1_replay = match mixer.evaluate() {
    Ok(r) => r
    Err(_) => fail("backward seek replay failed")
  }
  // Exact bit-identical pose bytes after backward seek mid-crossfade!
  assert_eq(eval_q1_replay.pose_bytes, eval_q1.pose_bytes)
  assert_eq(eval_q1_replay.pose_hash_sha256, eval_q1.pose_hash_sha256)

  // Overlay action verifies 3-way multi-action weight normalization to unity.
  match
    mixer.set_action({
      action_id: "overlay_run",
      state_name: "run",
      loop_mode: PingPong,
      weight: 0.5,
      start_time: @v4_scene.RationalClock::zero(),
    }) {
    Ok(_) => ()
    Err(_) => fail("set_action failed")
  }
  let eval_3way = match mixer.evaluate() {
    Ok(r) => r
    Err(_) => fail("3-way blend failed")
  }
  assert_eq(eval_3way.normalized_weights.length(), 3)
  assert_true(v6_approx(eval_3way.weight_sum, 1.0, 1.0e-12))
}

///|
test "SWB6-069: conservative posed world AABB encloses morphed and skinned extended limb" {
  let bind_aabb : @v4_scene.Aabb = {
    min: @v4_scene.Vec3::new(-1.0, 0.0, -1.0),
    max: @v4_scene.Vec3::new(1.0, 2.0, 1.0),
  }
  // Joint 0 stays at origin; Joint 1 animates a limb out to (+6, +3, 0).
  let j0_world = @v4_scene.Mat4::identity()
  let j1_world = match
    @v4_scene.Mat4::from_trs(
      @v4_scene.Trs::new(
        @v4_scene.Vec3::new(6.0, 3.0, 0.0),
        @v4_scene.Quat::identity(),
        @v4_scene.Vec3::one(),
      ),
    ) {
    Some(m) => m
    None => fail("j1_world")
  }
  let skin : @v4_scene.SkinBinding = {
    skin_id: "char_skin",
    joint_node_indices: [0, 1],
    inverse_bind_matrices: [
      @v4_scene.Mat4::identity(),
      @v4_scene.Mat4::identity(),
    ],
  }
  let palette = match
    @v4_scene.evaluate_skinning_palette([j0_world, j1_world], skin) {
    Ok(p) => p
    Err(_) => fail("skin palette")
  }
  let morph_bounds : Array[@v4_scene.MorphTargetDeltaBounds] = [
    {
      min_delta: @v4_scene.Vec3::new(0.0, 0.0, -0.5),
      max_delta: @v4_scene.Vec3::new(1.5, 0.5, 0.5),
    },
  ]
  let morph_weights = [0.8]
  let posed = match
    @v4_scene.compute_conservative_posed_world_aabb(
      bind_aabb,
      @v4_scene.Mat4::identity(),
      Some(palette),
      morph_bounds,
      morph_weights,
      pose_revision=42,
    ) {
    Ok(r) => r
    Err(_) => fail("posed bounds failed")
  }
  assert_eq(posed.pose_revision, 42)
  assert_true(posed.expanded_beyond_bind)

  // Deform a limb-tip vertex (1, 2, 0.5) with morph delta (+1.5, +0.5, +0.5) skinned 100% to joint 1.
  let deformed_tip = match
    @v4_scene.deform_vertex_morph_then_skin(
      @v4_scene.Vec3::new(1.0, 2.0, 0.5),
      [@v4_scene.Vec3::new(1.5, 0.5, 0.5)],
      morph_weights,
      (1, 0, 0, 0),
      (1.0, 0.0, 0.0, 0.0),
      palette,
    ) {
    Ok(v) => v
    Err(_) => fail("deform_vertex failed")
  }
  // Extended limb tip lies strictly inside conservative posed bounds...
  assert_true(posed.posed_world_aabb.contains_point(deformed_tip))
  // ...and OUTSIDE static bind-pose bounds (proving bind-pose control would clip it!).
  assert_false(posed.bind_world_aabb.contains_point(deformed_tip))
}

///|
test "S-14 / SWB6-008/010/014: production v6_proofs callers for rational tick, vertex layout bounds, and procedural grid" {
  // SWB6-008: checked rational tick advance positive and negative controls
  assert_eq(
    @v4_scene.advance_rational_tick_checked(1, 60, 2),
    Ok(@v4_scene.RationalClock::new(1L, 20L)),
  )
  assert_true(
    @v4_scene.advance_rational_tick_checked(0, 0, 1)
    is Err(@v4_scene.InvalidClockDenominator(0L)),
  )
  assert_true(
    @v4_scene.advance_rational_tick_checked(2147483647, 60, 1)
    is Err(@v4_scene.NegativeSampleTime(_, _)),
  )

  // SWB6-010: checked interleaved vertex layout validation
  let attrs : Array[@v4_scene.VertexAttributeDesc] = [
    { name: "position", location: 0, offset: 0, elem_bytes: 12, divisor: 0 },
    { name: "normal", location: 1, offset: 12, elem_bytes: 12, divisor: 0 },
    { name: "uv", location: 2, offset: 24, elem_bytes: 8, divisor: 0 },
    { name: "color", location: 3, offset: 32, elem_bytes: 4, divisor: 0 },
  ]
  match @v4_scene.validate_interleaved_vertex_layout(36, attrs, 16, 576) {
    Ok(v) => {
      assert_eq(v.max_end_byte, 576)
      assert_eq(v.attribute_end_bytes, [552, 564, 572, 576])
    }
    Err(_) => fail("expected valid interleaved vertex layout to admit")
  }
  // Negative controls: truncated buffer and attribute exceeding stride
  assert_true(
    @v4_scene.validate_interleaved_vertex_layout(36, attrs, 16, 572)
    is Err(@v4_scene.InvalidBounds(_)),
  )
  assert_true(
    @v4_scene.validate_interleaved_vertex_layout(
      32,
      [{ name: "bad", location: 0, offset: 28, elem_bytes: 8, divisor: 0 }],
      4,
      256,
    )
    is Err(@v4_scene.InvalidBounds(_)),
  )

  // SWB6-014: checked procedural grid vertex budget and mesh generation
  assert_eq(@v4_scene.validate_procedural_grid_budget(4, 3, max_verts=20), Ok(20))
  assert_true(
    @v4_scene.validate_procedural_grid_budget(4, 3, max_verts=19)
    is Err(@v4_scene.InvalidBounds(_)),
  )
  assert_true(
    @v4_scene.validate_procedural_grid_budget(65536, 65536, max_verts=2147483647)
    is Err(@v4_scene.InvalidBounds(_)),
  )
  match @v4_scene.build_procedural_plane_grid(4.0, 2.0, 4, 3, max_verts=64) {
    Ok(mesh) => {
      assert_eq(mesh.vertex_count, 20)
      assert_eq(mesh.index_count, 72)
      assert_eq(mesh.positions.length(), 60)
      assert_eq(mesh.normals.length(), 60)
      assert_eq(mesh.uvs.length(), 40)
      assert_eq(mesh.indices.length(), 72)
      for idx in mesh.indices {
        assert_true(idx >= 0 && idx < mesh.vertex_count)
      }
      assert_eq(mesh.bounds.min, @v4_scene.Vec3::new(-2.0, -1.0, 0.0))
      assert_eq(mesh.bounds.max, @v4_scene.Vec3::new(2.0, 1.0, 0.0))
    }
    Err(_) => fail("expected valid procedural plane grid")
  }
}
