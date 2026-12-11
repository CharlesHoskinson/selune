///|
/// Blackbox cross-target acceptance and negative-control test suite for
/// `hoskinson/jenevelle/v4_scene` (`SWB4-001`..`SWB4-009`) across `js`, `native`,
/// and `wasm-gc`.

///|
fn approx_eq(a : Double, b : Double, tol : Double) -> Bool {
  (a - b).abs() <= tol
}

///|
fn vec3_approx_eq(a : @v4_scene.Vec3, b : @v4_scene.Vec3, tol : Double) -> Bool {
  a.distance(b) <= tol
}

///|
fn quat_approx_eq(a : @v4_scene.Quat, b : @v4_scene.Quat, tol : Double) -> Bool {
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
fn make_axis_quat(axis : @v4_scene.Vec3, angle : Double) -> @v4_scene.Quat {
  match @v4_scene.Quat::from_axis_angle(axis, angle) {
    Some(q) => q
    None => @v4_scene.Quat::identity()
  }
}

///|
test "SWB4-001 acceptance: transactional reparent of leaf under sibling commits one revision" {
  let id_trs = @v4_scene.Trs::identity()
  let snap : @v4_scene.SceneSnapshot = {
    revision: 0,
    node_ids: [100, 200, 300],
    parent_indices: [-1, 0, 0],
    local_trs: [id_trs, id_trs, id_trs],
  }
  assert_true(@v4_scene.v4_scene_snapshot_valid(snap))
  assert_true(@v4_scene.v4_scene_hierarchy_acyclic(snap.parent_indices))
  assert_true(@v4_scene.v4_scene_parent_index_valid(0, -1, 3))
  assert_true(@v4_scene.v4_scene_parent_index_valid(2, 1, 3))

  let graph = match @v4_scene.SceneGraph::from_snapshot(snap) {
    Ok(g) => g
    Err(e) => fail("unexpected snapshot error: " + @debug.to_string(e))
  }
  assert_eq(graph.revision(), 0)
  assert_true(
    @v4_scene.v4_scene_topo_order_valid(
      graph.snapshot().parent_indices,
      graph.topo_order(),
    ),
  )

  // Reparent leaf (300) under known sibling (200) -> commits exactly one revision (0 -> 1).
  let rev1 = match
    graph.apply_edit(@v4_scene.Reparent(node_id=300, new_parent_id=Some(200))) {
    Ok(r) => r
    Err(e) => fail("expected valid reparent, got: " + @debug.to_string(e))
  }
  assert_eq(rev1, 1)
  assert_eq(graph.revision(), 1)
  let after = graph.snapshot()
  assert_eq(after.node_ids, [100, 200, 300])
  assert_eq(after.parent_indices, [-1, 0, 1])
  assert_true(
    @v4_scene.v4_scene_topo_order_valid(after.parent_indices, graph.topo_order()),
  )

  // Transactional batch edit commits strictly one new revision (1 -> 2).
  let rev2 = match
    graph.apply_batch([
      @v4_scene.AddNode(node_id=400, parent_id=Some(300), trs=id_trs),
      @v4_scene.SetLocalTrs(
        node_id=200,
        trs=@v4_scene.Trs::new(
          @v4_scene.Vec3::new(1.0, 2.0, 3.0),
          @v4_scene.Quat::identity(),
          @v4_scene.Vec3::one(),
        ),
      ),
    ]) {
    Ok(r) => r
    Err(e) => fail("batch edit failed: " + @debug.to_string(e))
  }
  assert_eq(rev2, 2)
  assert_eq(graph.node_count(), 4)
}

///|
test "SWB4-001 negative control: cycle, self-parent, and unknown parent leave prior graph intact" {
  let id_trs = @v4_scene.Trs::identity()
  let initial : @v4_scene.SceneSnapshot = {
    revision: 0,
    node_ids: [10, 20],
    parent_indices: [-1, 0],
    local_trs: [id_trs, id_trs],
  }
  let graph = match @v4_scene.SceneGraph::from_snapshot(initial) {
    Ok(g) => g
    Err(e) => fail("init failed: " + @debug.to_string(e))
  }
  let before = graph.snapshot()

  // Reparent root A (10) beneath child B (20) -> 2-node cycle rejected.
  match graph.apply_edit(@v4_scene.Reparent(node_id=10, new_parent_id=Some(20))) {
    Err(@v4_scene.CycleDetected(_)) => ()
    other => fail("expected CycleDetected, got: " + @debug.to_string(other))
  }
  assert_eq(graph.revision(), 0)
  assert_eq(graph.snapshot(), before)

  // Self-parent rejected.
  match graph.apply_edit(@v4_scene.Reparent(node_id=20, new_parent_id=Some(20))) {
    Err(@v4_scene.SelfParent(node_idx=1)) => ()
    other => fail("expected SelfParent, got: " + @debug.to_string(other))
  }
  assert_eq(graph.revision(), 0)
  assert_eq(graph.snapshot(), before)

  // Unknown parent ID rejected.
  match
    graph.apply_edit(@v4_scene.Reparent(node_id=20, new_parent_id=Some(999))) {
    Err(@v4_scene.UnknownParent(node_idx=1, parent_idx=_)) => ()
    other => fail("expected UnknownParent, got: " + @debug.to_string(other))
  }
  assert_eq(graph.revision(), 0)
  assert_eq(graph.snapshot(), before)

  // Unknown parent index rejected.
  match
    graph.apply_edit(@v4_scene.ReparentByIndex(node_idx=1, new_parent_idx=77)) {
    Err(@v4_scene.UnknownParent(node_idx=1, parent_idx=77)) => ()
    other => fail("expected UnknownParent(77), got: " + @debug.to_string(other))
  }
  assert_eq(graph.revision(), 0)
  assert_eq(graph.snapshot(), before)

  // Pure predicates reject cycles and invalid parent indices directly.
  assert_false(@v4_scene.v4_scene_parent_index_valid(1, 1, 2))
  assert_false(@v4_scene.v4_scene_parent_index_valid(1, 99, 2))
  assert_false(@v4_scene.v4_scene_hierarchy_acyclic([1, 0]))
  assert_false(@v4_scene.v4_scene_hierarchy_acyclic([2, 0, 1]))
}

///|
test "SWB4-002 acceptance: parent-before-child world transforms, out-of-order storage, and dirty propagation" {
  // Store nodes intentionally out of topological order:
  // idx 0 = leaf (parent = 2), idx 1 = root (parent = -1), idx 2 = mid (parent = 1), idx 3 = sibling (parent = 1)
  let t_root = @v4_scene.Trs::new(
    @v4_scene.Vec3::new(1.0, 2.0, 0.0),
    make_axis_quat(@v4_scene.Vec3::new(0.0, 0.0, 1.0), @v4_scene.DET_HALF_PI),
    @v4_scene.Vec3::one(),
  )
  let t_mid = @v4_scene.Trs::new(
    @v4_scene.Vec3::new(3.0, 0.0, 0.0),
    make_axis_quat(@v4_scene.Vec3::new(1.0, 0.0, 0.0), @v4_scene.DET_HALF_PI),
    @v4_scene.Vec3::new(1.0, 2.0, 1.0),
  )
  let t_leaf = @v4_scene.Trs::new(
    @v4_scene.Vec3::new(0.0, 4.0, 5.0),
    make_axis_quat(@v4_scene.Vec3::new(0.0, 1.0, 0.0), 0.75),
    @v4_scene.Vec3::new(0.5, 0.5, 0.5),
  )
  let t_sib = @v4_scene.Trs::new(
    @v4_scene.Vec3::new(-2.0, 1.0, 0.5),
    @v4_scene.Quat::identity(),
    @v4_scene.Vec3::one(),
  )
  let snap : @v4_scene.SceneSnapshot = {
    revision: 0,
    node_ids: [30, 10, 20, 40],
    parent_indices: [2, -1, 1, 1],
    local_trs: [t_leaf, t_root, t_mid, t_sib],
  }
  let graph = match @v4_scene.SceneGraph::from_snapshot(snap) {
    Ok(g) => g
    Err(e) => fail("from_snapshot failed: " + @debug.to_string(e))
  }
  let worlds = match graph.evaluate_world_transforms() {
    Ok(w) => w
    Err(e) => fail("evaluate_world_transforms failed: " + @debug.to_string(e))
  }

  // Independent parent * local oracle
  let m_root = @v4_scene.Mat4::from_trs(t_root).unwrap()
  let m_mid = @v4_scene.Mat4::from_trs(t_mid).unwrap()
  let m_leaf = @v4_scene.Mat4::from_trs(t_leaf).unwrap()
  let m_sib = @v4_scene.Mat4::from_trs(t_sib).unwrap()
  let oracle_root = m_root
  let oracle_mid = @v4_scene.Mat4::mul(oracle_root, m_mid)
  let oracle_leaf = @v4_scene.Mat4::mul(oracle_mid, m_leaf)
  let oracle_sib = @v4_scene.Mat4::mul(oracle_root, m_sib)

  assert_true(@v4_scene.compare_mat4(worlds[1], oracle_root, abs_tol=1.0e-9).equivalent)
  assert_true(@v4_scene.compare_mat4(worlds[2], oracle_mid, abs_tol=1.0e-9).equivalent)
  assert_true(@v4_scene.compare_mat4(worlds[0], oracle_leaf, abs_tol=1.0e-9).equivalent)
  assert_true(@v4_scene.compare_mat4(worlds[3], oracle_sib, abs_tol=1.0e-9).equivalent)

  // Packed f32 buffer determinism and finiteness
  let packed = @v4_scene.pack_world_matrices_f32(worlds)
  assert_eq(packed.length(), 64)
  for i = 0; i < packed.length(); i = i + 1 {
    assert_true(@v4_scene.float_is_finite(packed[i]))
  }
  assert_eq(graph.dirty_flags(), [false, false, false, false])

  // Editing mid (id 20, idx 2) must propagate dirty ONLY to mid (idx 2) and leaf (idx 0), NOT root (idx 1) or sibling (idx 3).
  let t_mid_2 = @v4_scene.Trs::new(
    @v4_scene.Vec3::new(6.0, -1.0, 2.0),
    t_mid.rotation,
    t_mid.scale,
  )
  let _ = graph.apply_edit(@v4_scene.SetLocalTrs(node_id=20, trs=t_mid_2)).unwrap()
  assert_eq(graph.dirty_flags(), [true, false, true, false])

  let worlds2 = graph.evaluate_world_transforms().unwrap()
  let oracle_mid2 = @v4_scene.Mat4::mul(
    oracle_root,
    @v4_scene.Mat4::from_trs(t_mid_2).unwrap(),
  )
  let oracle_leaf2 = @v4_scene.Mat4::mul(oracle_mid2, m_leaf)
  assert_true(@v4_scene.compare_mat4(worlds2[0], oracle_leaf2, abs_tol=1.0e-9).equivalent)
  assert_true(@v4_scene.compare_mat4(worlds2[3], oracle_sib, abs_tol=1.0e-9).equivalent)
}

///|
test "SWB4-002 negative control: multiplication-order mutant (local * parent) detected" {
  let t_root = @v4_scene.Trs::new(
    @v4_scene.Vec3::new(1.0, 2.0, 0.0),
    make_axis_quat(@v4_scene.Vec3::new(0.0, 0.0, 1.0), @v4_scene.DET_HALF_PI),
    @v4_scene.Vec3::one(),
  )
  let t_mid = @v4_scene.Trs::new(
    @v4_scene.Vec3::new(3.0, 0.0, 0.0),
    make_axis_quat(@v4_scene.Vec3::new(1.0, 0.0, 0.0), @v4_scene.DET_HALF_PI),
    @v4_scene.Vec3::one(),
  )
  let t_leaf = @v4_scene.Trs::new(
    @v4_scene.Vec3::new(0.0, 4.0, 0.0),
    @v4_scene.Quat::identity(),
    @v4_scene.Vec3::one(),
  )
  let snap : @v4_scene.SceneSnapshot = {
    revision: 0,
    node_ids: [1, 2, 3],
    parent_indices: [-1, 0, 1],
    local_trs: [t_root, t_mid, t_leaf],
  }
  let valid_worlds = @v4_scene.evaluate_world_transforms_snapshot(snap).unwrap()

  // Mutant: computes local * parent_world instead of parent_world * local
  let m0 = @v4_scene.Mat4::from_trs(t_root).unwrap()
  let m1 = @v4_scene.Mat4::from_trs(t_mid).unwrap()
  let m2 = @v4_scene.Mat4::from_trs(t_leaf).unwrap()
  let mutant_mid = @v4_scene.Mat4::mul(m1, m0)
  let mutant_leaf = @v4_scene.Mat4::mul(m2, mutant_mid)

  let cmp = @v4_scene.compare_mat4(
    valid_worlds[2],
    mutant_leaf,
    abs_tol=@v4_scene.PHASE0_F32_ABS_TOL,
  )
  assert_false(cmp.equivalent)
  assert_true(cmp.mismatch_count > 0)
  assert_true(cmp.max_abs_diff > 1.0)
}

///|
test "SWB4-003 acceptance: rational time-indexed STEP, LINEAR, and CUBICSPLINE sampling" {
  let t0 = @v4_scene.RationalClock::new(0L, 1L)
  let t_half = @v4_scene.RationalClock::new(1L, 2L)
  let t1 = @v4_scene.RationalClock::new(1L, 1L)
  let q_id = @v4_scene.Quat::identity()
  let q_z90 = make_axis_quat(
    @v4_scene.Vec3::new(0.0, 0.0, 1.0),
    @v4_scene.DET_HALF_PI,
  )
  let q_z45 = make_axis_quat(
    @v4_scene.Vec3::new(0.0, 0.0, 1.0),
    @v4_scene.DET_HALF_PI * 0.5,
  )

  let clip : @v4_scene.AnimationClip = {
    clip_id: "pinned_modes",
    duration: t1,
    translation_tracks: [
      {
        node_idx: 0,
        mode: @v4_scene.Step,
        times: [t0, t_half, t1],
        values: [
          @v4_scene.Vec3::new(0.0, 0.0, 0.0),
          @v4_scene.Vec3::new(10.0, 0.0, 0.0),
          @v4_scene.Vec3::new(20.0, 0.0, 0.0),
        ],
      },
      {
        node_idx: 1,
        mode: @v4_scene.Linear,
        times: [t0, t_half, t1],
        values: [
          @v4_scene.Vec3::new(0.0, 0.0, 0.0),
          @v4_scene.Vec3::new(4.0, 2.0, 0.0),
          @v4_scene.Vec3::new(4.0, 8.0, 0.0),
        ],
      },
      {
        node_idx: 2,
        mode: @v4_scene.CubicSpline,
        times: [t0, t1],
        // (in0, v0, out0, in1, v1, out1)
        values: [
          @v4_scene.Vec3::zero(),
          @v4_scene.Vec3::new(0.0, 0.0, 0.0),
          @v4_scene.Vec3::new(4.0, 0.0, 0.0),
          @v4_scene.Vec3::new(0.0, 2.0, 0.0),
          @v4_scene.Vec3::new(2.0, 4.0, 0.0),
          @v4_scene.Vec3::zero(),
        ],
      },
    ],
    rotation_tracks: [
      {
        node_idx: 1,
        mode: @v4_scene.Linear,
        times: [t0, t1],
        values: [q_id, q_z90],
      },
    ],
    scale_tracks: [],
  }
  let rest = [
    @v4_scene.Trs::identity(),
    @v4_scene.Trs::identity(),
    @v4_scene.Trs::identity(),
  ]

  // Frame-indexed rational clock binding (@v4_proofs.v4_rational_valid)
  assert_true(@v4_scene.v4_rational_frame_valid(6, 0, 24, 24, 1))
  let t_qtr = @v4_scene.RationalClock::from_frame(6, 24, 1).unwrap() // 6/24 = 0.25s

  // Sample at start (0s), quarter (0.25s), midpoint (0.5s), and end (1.0s)
  let p_start = @v4_scene.sample_clip(clip, rest, t0).unwrap()
  assert_true(vec3_approx_eq(p_start.local_trs[0].translation, @v4_scene.Vec3::zero(), 1.0e-9))
  assert_true(vec3_approx_eq(p_start.local_trs[2].translation, @v4_scene.Vec3::zero(), 1.0e-9))

  let p_qtr = @v4_scene.sample_clip(clip, rest, t_qtr).unwrap()
  // STEP holds key 0 (0.0) across [0, 0.5)
  assert_true(vec3_approx_eq(p_qtr.local_trs[0].translation, @v4_scene.Vec3::zero(), 1.0e-9))
  // LINEAR midpoint between (0,0,0) and (4,2,0) -> (2,1,0)
  assert_true(vec3_approx_eq(p_qtr.local_trs[1].translation, @v4_scene.Vec3::new(2.0, 1.0, 0.0), 1.0e-9))
  // CUBICSPLINE at s = 0.25, dt = 1.0:
  // h00 = 0.84375, h10 = 0.140625, h01 = 0.15625, h11 = -0.046875
  // x = 0.140625 * 4 + 0.15625 * 2 = 0.875
  // y = 0.15625 * 4 + (-0.046875) * 2 = 0.53125
  assert_true(
    vec3_approx_eq(
      p_qtr.local_trs[2].translation,
      @v4_scene.Vec3::new(0.875, 0.53125, 0.0),
      1.0e-9,
    ),
  )

  let p_mid = @v4_scene.sample_clip(clip, rest, t_half).unwrap()
  assert_true(vec3_approx_eq(p_mid.local_trs[0].translation, @v4_scene.Vec3::new(10.0, 0.0, 0.0), 1.0e-9))
  assert_true(vec3_approx_eq(p_mid.local_trs[1].translation, @v4_scene.Vec3::new(4.0, 2.0, 0.0), 1.0e-9))
  assert_true(quat_approx_eq(p_mid.local_trs[1].rotation, q_z45, 1.0e-6))
  assert_true(approx_eq(p_mid.local_trs[1].rotation.norm_sq(), 1.0, 1.0e-9))
  // CUBICSPLINE at s = 0.5: h00=0.5, h10=0.125, h01=0.5, h11=-0.125 -> x=1.5, y=1.75
  assert_true(
    vec3_approx_eq(
      p_mid.local_trs[2].translation,
      @v4_scene.Vec3::new(1.5, 1.75, 0.0),
      1.0e-9,
    ),
  )

  let p_end = @v4_scene.sample_clip(clip, rest, t1).unwrap()
  assert_true(vec3_approx_eq(p_end.local_trs[0].translation, @v4_scene.Vec3::new(20.0, 0.0, 0.0), 1.0e-9))
  assert_true(vec3_approx_eq(p_end.local_trs[1].translation, @v4_scene.Vec3::new(4.0, 8.0, 0.0), 1.0e-9))
  assert_true(quat_approx_eq(p_end.local_trs[1].rotation, q_z90, 1.0e-6))
  assert_true(vec3_approx_eq(p_end.local_trs[2].translation, @v4_scene.Vec3::new(2.0, 4.0, 0.0), 1.0e-9))
}

///|
test "SWB4-003 negative control: replacing STEP with LINEAR detected at midpoint" {
  let times = [
    @v4_scene.RationalClock::new(0L, 1L),
    @v4_scene.RationalClock::new(1L, 2L),
  ]
  let vals = [
    @v4_scene.Vec3::new(0.0, 0.0, 0.0),
    @v4_scene.Vec3::new(10.0, 0.0, 0.0),
  ]
  let step_clip : @v4_scene.AnimationClip = {
    clip_id: "step_ref",
    duration: @v4_scene.RationalClock::new(1L, 2L),
    translation_tracks: [
      { node_idx: 0, mode: @v4_scene.Step, times, values: vals },
    ],
    rotation_tracks: [],
    scale_tracks: [],
  }
  let linear_mutant_clip : @v4_scene.AnimationClip = {
    clip_id: "step_mutated_to_linear",
    duration: @v4_scene.RationalClock::new(1L, 2L),
    translation_tracks: [
      { node_idx: 0, mode: @v4_scene.Linear, times, values: vals },
    ],
    rotation_tracks: [],
    scale_tracks: [],
  }
  let rest = [@v4_scene.Trs::identity()]
  let mid = @v4_scene.RationalClock::new(1L, 4L)
  let p_step = @v4_scene.sample_clip(step_clip, rest, mid).unwrap()
  let p_mut = @v4_scene.sample_clip(linear_mutant_clip, rest, mid).unwrap()
  let dist = p_step.local_trs[0].translation.distance(
    p_mut.local_trs[0].translation,
  )
  assert_true(approx_eq(p_step.local_trs[0].translation.x, 0.0, 1.0e-9))
  assert_true(approx_eq(p_mut.local_trs[0].translation.x, 5.0, 1.0e-9))
  assert_true(dist > @v4_scene.PHASE0_F32_ABS_TOL)
}

///|
test "SWB4-004 acceptance: guarded animation transition follows declared blend curve" {
  let t0 = @v4_scene.RationalClock::new(0L, 1L)
  let t2 = @v4_scene.RationalClock::new(2L, 1L)
  let q_id = @v4_scene.Quat::identity()
  let q_y90 = make_axis_quat(
    @v4_scene.Vec3::new(0.0, 1.0, 0.0),
    @v4_scene.DET_HALF_PI,
  )
  let q_y45 = make_axis_quat(
    @v4_scene.Vec3::new(0.0, 1.0, 0.0),
    @v4_scene.DET_HALF_PI * 0.5,
  )
  let idle_clip : @v4_scene.AnimationClip = {
    clip_id: "idle",
    duration: t2,
    translation_tracks: [
      {
        node_idx: 0,
        mode: @v4_scene.Step,
        times: [t0],
        values: [@v4_scene.Vec3::new(0.0, 0.0, 0.0)],
      },
    ],
    rotation_tracks: [
      { node_idx: 0, mode: @v4_scene.Step, times: [t0], values: [q_id] },
    ],
    scale_tracks: [],
  }
  let run_clip : @v4_scene.AnimationClip = {
    clip_id: "run",
    duration: t2,
    translation_tracks: [
      {
        node_idx: 0,
        mode: @v4_scene.Step,
        times: [t0],
        values: [@v4_scene.Vec3::new(4.0, 0.0, 0.0)],
      },
    ],
    rotation_tracks: [
      { node_idx: 0, mode: @v4_scene.Step, times: [t0], values: [q_y90] },
    ],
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
      guard_name: "start_run",
      duration: @v4_scene.RationalClock::new(1L, 2L),
    },
  ]
  let graph = @v4_scene.AnimationGraph::new(
    "idle",
    clips,
    rules,
    [@v4_scene.Trs::identity()],
  ).unwrap()

  // Guard false at t=0 -> stays in idle
  let g_false : Map[String, Bool] = Map([("start_run", false)])
  let p0 = graph.evaluate(g_false, @v4_scene.RationalClock::new(0L, 1L)).unwrap()
  assert_eq(graph.active_state(), "idle")
  assert_true(graph.active_transition() is None)
  assert_true(vec3_approx_eq(p0.local_trs[0].translation, @v4_scene.Vec3::zero(), 1.0e-9))

  // Guard becomes true at t=1/2 -> transition starts, exact source endpoint at start_time
  let g_true : Map[String, Bool] = Map([("start_run", true)])
  let p_start = graph.evaluate(g_true, @v4_scene.RationalClock::new(1L, 2L)).unwrap()
  assert_true(graph.active_transition() is Some(_))
  assert_true(vec3_approx_eq(p_start.local_trs[0].translation, @v4_scene.Vec3::zero(), 1.0e-9))

  // Midpoint at t=3/4 (alpha = 0.5) -> translation (2,0,0), rotation 45-deg Y
  let p_mid = graph.evaluate(g_true, @v4_scene.RationalClock::new(3L, 4L)).unwrap()
  assert_true(vec3_approx_eq(p_mid.local_trs[0].translation, @v4_scene.Vec3::new(2.0, 0.0, 0.0), 1.0e-9))
  assert_true(quat_approx_eq(p_mid.local_trs[0].rotation, q_y45, 1.0e-6))

  // End at t=1/1 (alpha = 1.0) -> completes into "run" with exact target endpoint
  let p_end = graph.evaluate(g_true, @v4_scene.RationalClock::new(1L, 1L)).unwrap()
  assert_eq(graph.active_state(), "run")
  assert_true(graph.active_transition() is None)
  assert_true(vec3_approx_eq(p_end.local_trs[0].translation, @v4_scene.Vec3::new(4.0, 0.0, 0.0), 1.0e-9))
  assert_true(quat_approx_eq(p_end.local_trs[0].rotation, q_y90, 1.0e-6))
}

///|
test "SWB4-004 negative control: false guard refuses jump and audit detects unguarded transition" {
  let t0 = @v4_scene.RationalClock::new(0L, 1L)
  let t1 = @v4_scene.RationalClock::new(1L, 1L)
  let idle_clip : @v4_scene.AnimationClip = {
    clip_id: "idle",
    duration: t1,
    translation_tracks: [],
    rotation_tracks: [],
    scale_tracks: [],
  }
  let run_clip : @v4_scene.AnimationClip = {
    clip_id: "run",
    duration: t1,
    translation_tracks: [],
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
      guard_name: "start_run",
      duration: @v4_scene.RationalClock::new(1L, 2L),
    },
  ]
  let graph = @v4_scene.AnimationGraph::new(
    "idle",
    clips,
    rules,
    [@v4_scene.Trs::identity()],
  ).unwrap()

  let g_false : Map[String, Bool] = Map([("start_run", false)])
  // Explicit unguarded transition request refused leaving active state intact
  match graph.request_transition("run", g_false, t0) {
    Err(@v4_scene.UnguardedTransition(from_state="idle", to_state="run")) => ()
    other => fail("expected UnguardedTransition, got: " + @debug.to_string(other))
  }
  assert_eq(graph.active_state(), "idle")
  assert_true(graph.active_transition() is None)

  // Undeclared transition target refused even when guard map has true flags
  let g_true : Map[String, Bool] = Map([("start_run", true)])
  match graph.request_transition("undeclared_jump", g_true, t0) {
    Err(
      @v4_scene.UnguardedTransition(
        from_state="idle",
        to_state="undeclared_jump",
      )
    ) => ()
    other => fail("expected UnguardedTransition, got: " + @debug.to_string(other))
  }

  // State-machine control detects injected unguarded entry into target state "run"
  let mutant_next_state = "run"
  match
    @v4_scene.audit_animation_transition("idle", mutant_next_state, rules, g_false) {
    Err(@v4_scene.UnguardedTransition(from_state="idle", to_state="run")) => ()
    other => fail("audit failed to catch unguarded jump: " + @debug.to_string(other))
  }
}

///|
test "SWB4-005 acceptance: skinning palette in declared joint order and skinned vertices match oracle" {
  // 3-node skeleton in bind pose with non-identity transforms
  let bind_trs = [
    @v4_scene.Trs::new(
      @v4_scene.Vec3::new(0.0, 1.0, 0.0),
      @v4_scene.Quat::identity(),
      @v4_scene.Vec3::one(),
    ),
    @v4_scene.Trs::new(
      @v4_scene.Vec3::new(1.0, 0.0, 0.0),
      make_axis_quat(@v4_scene.Vec3::new(0.0, 0.0, 1.0), 0.3),
      @v4_scene.Vec3::one(),
    ),
    @v4_scene.Trs::new(
      @v4_scene.Vec3::new(0.0, 2.0, 0.0),
      make_axis_quat(@v4_scene.Vec3::new(0.0, 1.0, 0.0), -0.4),
      @v4_scene.Vec3::one(),
    ),
  ]
  let bind_snap : @v4_scene.SceneSnapshot = {
    revision: 0,
    node_ids: [1, 2, 3],
    parent_indices: [-1, 0, 1],
    local_trs: bind_trs,
  }
  let bind_worlds = @v4_scene.evaluate_world_transforms_snapshot(bind_snap).unwrap()
  // Declared joint order is non-trivial: [2, 0, 1]
  let declared_joints = [2, 0, 1]
  let inv_binds = [
    bind_worlds[2].invert_affine().unwrap(),
    bind_worlds[0].invert_affine().unwrap(),
    bind_worlds[1].invert_affine().unwrap(),
  ]
  let skin : @v4_scene.SkinBinding = {
    skin_id: "arm_skin",
    joint_node_indices: declared_joints,
    inverse_bind_matrices: inv_binds,
  }

  // At bind pose, palette must equal identity for every joint slot
  let rest_pal = @v4_scene.evaluate_skinning_palette(bind_worlds, skin).unwrap()
  for j = 0; j < 3; j = j + 1 {
    assert_true(
      @v4_scene.compare_mat4(rest_pal.matrices[j], @v4_scene.Mat4::identity(), abs_tol=1.0e-9).equivalent,
    )
  }

  // Now pose skeleton at a pinned animated frame
  let posed_trs = [
    @v4_scene.Trs::new(
      @v4_scene.Vec3::new(0.5, 1.25, -0.5),
      make_axis_quat(@v4_scene.Vec3::new(0.0, 1.0, 0.0), 0.5),
      @v4_scene.Vec3::one(),
    ),
    @v4_scene.Trs::new(
      @v4_scene.Vec3::new(1.0, 0.0, 0.0),
      make_axis_quat(@v4_scene.Vec3::new(0.0, 0.0, 1.0), 1.1),
      @v4_scene.Vec3::one(),
    ),
    @v4_scene.Trs::new(
      @v4_scene.Vec3::new(0.0, 2.0, 0.0),
      make_axis_quat(@v4_scene.Vec3::new(1.0, 0.0, 0.0), 0.7),
      @v4_scene.Vec3::one(),
    ),
  ]
  let posed_snap : @v4_scene.SceneSnapshot = {
    revision: 1,
    node_ids: [1, 2, 3],
    parent_indices: [-1, 0, 1],
    local_trs: posed_trs,
  }
  let posed_worlds = @v4_scene.evaluate_world_transforms_snapshot(posed_snap).unwrap()
  let palette = @v4_scene.evaluate_skinning_palette(posed_worlds, skin).unwrap()
  assert_eq(palette.joint_count, 3)
  assert_eq(palette.packed_f32.length(), 48)

  // Verify each palette entry matches independent oracle in exact declared joint order
  for j = 0; j < 3; j = j + 1 {
    let oracle_j = @v4_scene.Mat4::mul(
      posed_worlds[declared_joints[j]],
      inv_binds[j],
    )
    assert_true(
      @v4_scene.compare_mat4(palette.matrices[j], oracle_j, abs_tol=1.0e-9).equivalent,
    )
  }

  // Verify linear blend skinning vertex position against independent oracle
  let v = @v4_scene.Vec3::new(0.75, 2.25, 0.5)
  let skinned = @v4_scene.skin_vertex(v, (0, 2, 1, 0), (0.6, 0.4, 0.0, 0.0), palette).unwrap()
  let oracle_v = palette.matrices[0]
    .transform_point(v)
    .scale(0.6)
    .add(palette.matrices[2].transform_point(v).scale(0.4))
  assert_true(vec3_approx_eq(skinned, oracle_v, 1.0e-9))
}

///|
test "SWB4-005 negative control: swapped joint palette entries and invalid joint bounds detected" {
  let bind_worlds = [
    @v4_scene.Mat4::from_trs(
      @v4_scene.Trs::new(
        @v4_scene.Vec3::new(0.0, 0.0, 0.0),
        @v4_scene.Quat::identity(),
        @v4_scene.Vec3::one(),
      ),
    ).unwrap(),
    @v4_scene.Mat4::from_trs(
      @v4_scene.Trs::new(
        @v4_scene.Vec3::new(3.0, 1.0, 0.0),
        make_axis_quat(@v4_scene.Vec3::new(0.0, 0.0, 1.0), 0.8),
        @v4_scene.Vec3::one(),
      ),
    ).unwrap(),
  ]
  let posed_worlds = [
    @v4_scene.Mat4::from_trs(
      @v4_scene.Trs::new(
        @v4_scene.Vec3::new(0.0, 2.0, 0.0),
        make_axis_quat(@v4_scene.Vec3::new(0.0, 1.0, 0.0), 0.6),
        @v4_scene.Vec3::one(),
      ),
    ).unwrap(),
    @v4_scene.Mat4::from_trs(
      @v4_scene.Trs::new(
        @v4_scene.Vec3::new(4.0, 3.0, -1.0),
        make_axis_quat(@v4_scene.Vec3::new(0.0, 0.0, 1.0), 1.4),
        @v4_scene.Vec3::one(),
      ),
    ).unwrap(),
  ]
  let inv0 = bind_worlds[0].invert_affine().unwrap()
  let inv1 = bind_worlds[1].invert_affine().unwrap()
  let skin : @v4_scene.SkinBinding = {
    skin_id: "two_joint_skin",
    joint_node_indices: [0, 1],
    inverse_bind_matrices: [inv0, inv1],
  }
  let valid_pal = @v4_scene.evaluate_skinning_palette(posed_worlds, skin).unwrap()
  let swapped_pal : @v4_scene.SkinPalette = {
    skin_id: valid_pal.skin_id,
    joint_count: 2,
    matrices: [valid_pal.matrices[1], valid_pal.matrices[0]],
    packed_f32: valid_pal.packed_f32,
  }
  let v = @v4_scene.Vec3::new(2.0, 1.0, 0.5)
  let p_valid = @v4_scene.skin_vertex(v, (0, 1, 0, 0), (0.75, 0.25, 0.0, 0.0), valid_pal).unwrap()
  let p_swap = @v4_scene.skin_vertex(v, (0, 1, 0, 0), (0.75, 0.25, 0.0, 0.0), swapped_pal).unwrap()
  assert_true(p_valid.distance(p_swap) > 0.5)

  // Out-of-bounds joint index refused
  let bad_skin : @v4_scene.SkinBinding = {
    skin_id: "bad_skin",
    joint_node_indices: [0, 9],
    inverse_bind_matrices: [inv0, inv1],
  }
  match @v4_scene.evaluate_skinning_palette(posed_worlds, bad_skin) {
    Err(@v4_scene.InvalidSkinJoint(joint_slot=1, node_idx=9)) => ()
    other => fail("expected InvalidSkinJoint, got: " + @debug.to_string(other))
  }
}

///|
test "SWB4-006 acceptance: finite clip and valid sample time admitted" {
  let clip : @v4_scene.AnimationClip = {
    clip_id: "valid_ref",
    duration: @v4_scene.RationalClock::new(1L, 1L),
    translation_tracks: [
      {
        node_idx: 0,
        mode: @v4_scene.Linear,
        times: [
          @v4_scene.RationalClock::new(0L, 1L),
          @v4_scene.RationalClock::new(1L, 1L),
        ],
        values: [
          @v4_scene.Vec3::new(0.0, 0.0, 0.0),
          @v4_scene.Vec3::new(2.0, 4.0, 6.0),
        ],
      },
    ],
    rotation_tracks: [],
    scale_tracks: [],
  }
  let rest = [@v4_scene.Trs::identity()]
  let pose = @v4_scene.sample_clip(
    clip,
    rest,
    @v4_scene.RationalClock::new(1L, 4L),
  ).unwrap()
  assert_true(@v4_scene.v4_trs_valid(pose.local_trs[0]))
  assert_true(
    vec3_approx_eq(
      pose.local_trs[0].translation,
      @v4_scene.Vec3::new(0.5, 1.0, 1.5),
      1.0e-9,
    ),
  )
  let pose_sec = @v4_scene.sample_clip_at_seconds(clip, rest, 0.5).unwrap()
  assert_true(
    vec3_approx_eq(
      pose_sec.local_trs[0].translation,
      @v4_scene.Vec3::new(1.0, 2.0, 3.0),
      1.0e-5,
    ),
  )
}

///|
test "SWB4-006 negative control: NaN/Inf transforms, zero quaternion, and invalid timestamps refused" {
  let nan = 0.0 / 0.0
  let pos_inf = 1.0 / 0.0
  let rest = [@v4_scene.Trs::identity()]
  let t0 = @v4_scene.RationalClock::new(0L, 1L)
  let t1 = @v4_scene.RationalClock::new(1L, 1L)

  // 1. Clip with NaN transform refused without publishing a pose
  let nan_clip : @v4_scene.AnimationClip = {
    clip_id: "nan_clip",
    duration: t1,
    translation_tracks: [
      {
        node_idx: 0,
        mode: @v4_scene.Linear,
        times: [t0, t1],
        values: [@v4_scene.Vec3::zero(), @v4_scene.Vec3::new(nan, 1.0, 0.0)],
      },
    ],
    rotation_tracks: [],
    scale_tracks: [],
  }
  match @v4_scene.sample_clip(nan_clip, rest, t0) {
    Err(@v4_scene.NonFiniteTransform(_)) => ()
    other => fail("expected NonFiniteTransform(NaN), got: " + @debug.to_string(other))
  }

  // 2. Clip with +Inf scale refused
  let inf_clip : @v4_scene.AnimationClip = {
    clip_id: "inf_clip",
    duration: t1,
    translation_tracks: [],
    rotation_tracks: [],
    scale_tracks: [
      {
        node_idx: 0,
        mode: @v4_scene.Step,
        times: [t0],
        values: [@v4_scene.Vec3::new(1.0, pos_inf, 1.0)],
      },
    ],
  }
  match @v4_scene.sample_clip(inf_clip, rest, t0) {
    Err(@v4_scene.NonFiniteTransform(_)) => ()
    other => fail("expected NonFiniteTransform(Inf), got: " + @debug.to_string(other))
  }

  // 3. Clip with zero-length quaternion refused
  let zero_q_clip : @v4_scene.AnimationClip = {
    clip_id: "zero_q_clip",
    duration: t1,
    translation_tracks: [],
    rotation_tracks: [
      {
        node_idx: 0,
        mode: @v4_scene.Step,
        times: [t0],
        values: [@v4_scene.Quat::new(0.0, 0.0, 0.0, 0.0)],
      },
    ],
    scale_tracks: [],
  }
  match @v4_scene.sample_clip(zero_q_clip, rest, t0) {
    Err(@v4_scene.ZeroQuaternion(_)) => ()
    other => fail("expected ZeroQuaternion, got: " + @debug.to_string(other))
  }

  // 4. Invalid timestamps: negative rational, zero denominator, negative denominator, NaN/Inf/negative f64
  let valid_clip : @v4_scene.AnimationClip = {
    clip_id: "valid",
    duration: t1,
    translation_tracks: [],
    rotation_tracks: [],
    scale_tracks: [],
  }
  match
    @v4_scene.sample_clip(valid_clip, rest, @v4_scene.RationalClock::new(-1L, 24L)) {
    Err(@v4_scene.NegativeSampleTime(-1L, 24L)) => ()
    other => fail("expected NegativeSampleTime, got: " + @debug.to_string(other))
  }
  match
    @v4_scene.sample_clip(valid_clip, rest, @v4_scene.RationalClock::new(1L, 0L)) {
    Err(@v4_scene.InvalidClockDenominator(0L)) => ()
    other => fail("expected InvalidClockDenominator(0), got: " + @debug.to_string(other))
  }
  match
    @v4_scene.sample_clip(valid_clip, rest, @v4_scene.RationalClock::new(1L, -24L)) {
    Err(@v4_scene.InvalidClockDenominator(-24L)) => ()
    other => fail("expected InvalidClockDenominator(-24), got: " + @debug.to_string(other))
  }
  match @v4_scene.sample_clip_at_seconds(valid_clip, rest, nan) {
    Err(@v4_scene.NonFiniteSampleTime) => ()
    other => fail("expected NonFiniteSampleTime(NaN), got: " + @debug.to_string(other))
  }
  match @v4_scene.sample_clip_at_seconds(valid_clip, rest, pos_inf) {
    Err(@v4_scene.NonFiniteSampleTime) => ()
    other => fail("expected NonFiniteSampleTime(Inf), got: " + @debug.to_string(other))
  }
  match @v4_scene.sample_clip_at_seconds(valid_clip, rest, -0.25) {
    Err(@v4_scene.NegativeSampleTime(_, _)) => ()
    other => fail("expected NegativeSampleTime(-0.25), got: " + @debug.to_string(other))
  }
  assert_false(@v4_scene.v4_rational_clock_valid(@v4_scene.RationalClock::new(-1L, 1L)))
  assert_false(@v4_scene.v4_rational_clock_valid(@v4_scene.RationalClock::new(1L, 0L)))
}

///|
test "SWB4-007 acceptance: deterministic fixed-step simulation replay reproduces canonical hash" {
  let run1 = @v4_scene.canonical_swb4_007_fixture_run().unwrap()
  let run2 = @v4_scene.canonical_swb4_007_fixture_run().unwrap()
  assert_eq(run1.ticks_executed, 20)
  assert_true(run1.voxel_mesh_u32.length() > 0)
  assert_eq(run1.canonical_hash_sha256.length(), 64)

  let cmp = @v4_scene.compare_sim_outputs(run1, run2)
  assert_true(cmp.equivalent)
  assert_true(cmp.hashes_equal)
  assert_eq(cmp.springs_report.mismatch_count, 0)
  assert_eq(cmp.ik_report.mismatch_count, 0)
  assert_eq(cmp.particles_report.mismatch_count, 0)
  assert_eq(cmp.voxel_mesh_report.mismatch_count, 0)
  assert_eq(run1.canonical_hash_sha256, run2.canonical_hash_sha256)
  assert_eq(run1.canonical_hash_fnv32, run2.canonical_hash_fnv32)
  assert_eq(
    run1.canonical_hash_sha256,
    "e69303660b4bb84b15680b83b018df31736e29328e4b4b03cf4cd96cad608415",
  )
  assert_eq(run1.canonical_hash_fnv32, 78561896U)
  println(
    "SWB4-007-REPLAY-HASH sha256=" +
    run1.canonical_hash_sha256 +
    " fnv32=" +
    run1.canonical_hash_fnv32.to_string(),
  )
}

///|
test "SWB4-007 negative control: altered seed and wall-clock dt mutant detected by comparator" {
  let baseline = @v4_scene.canonical_swb4_007_fixture_run().unwrap()

  // 1. Altered PRNG seed diverges
  let altered_seed = @v4_scene.canonical_swb4_007_fixture_run(seed=0x5734_0006U).unwrap()
  let cmp_seed = @v4_scene.compare_sim_outputs(baseline, altered_seed)
  assert_false(cmp_seed.equivalent)
  assert_false(cmp_seed.hashes_equal)
  assert_true(
    cmp_seed.particles_report.mismatch_count > 0 ||
    cmp_seed.voxel_mesh_report.mismatch_count > 0,
  )

  // 2. Wall-clock dt mutant (simulates reading host wall-clock schedule: 1/60s vs 17/1000s)
  let dim = 4
  let cells = Array::make(dim * dim * dim, 1U)
  let initial : @v4_scene.SimInitialState = {
    springs: [
      {
        position: @v4_scene.Vec3::new(0.0, 2.0, 0.0),
        prev_position: @v4_scene.Vec3::new(0.0, 2.0, 0.0),
        anchor: @v4_scene.Vec3::new(0.0, 3.0, 0.0),
        stiffness: 20.0,
        damping: 0.95,
      },
    ],
    particles: [
      {
        position: @v4_scene.Vec3::new(0.0, 1.0, 0.0),
        velocity: @v4_scene.Vec3::new(0.5, 2.0, 0.0),
        age: 0.0,
        lifetime: 2.0,
      },
    ],
    voxels: { dim, cells },
    ik_profile: {
      bone_lengths: [1.0, 1.0],
      constraints: [
        { min_angle_rad: -1.5, max_angle_rad: 1.5 },
        { min_angle_rad: -1.5, max_angle_rad: 1.5 },
      ],
      max_iterations: 8,
      tolerance: 0.001,
    },
    ik_root: @v4_scene.Vec3::zero(),
    ik_rest_angles: [0.0, 0.0],
  }
  let ticks : Array[@v4_scene.SimTickInput] = []
  for _t = 0; _t < 15; _t = _t + 1 {
    ticks.push({
      ik_target: @v4_scene.Vec3::new(1.2, 0.8, 0.0),
      spring_anchor_offset: @v4_scene.Vec3::new(0.1, 0.0, 0.0),
      voxel_edit: None,
    })
  }
  let sched_a = @v4_scene.run_deterministic_simulation(
    {
      seed: 42U,
      fixed_dt: @v4_scene.RationalClock::new(1L, 60L),
      gravity: @v4_scene.Vec3::new(0.0, -9.81, 0.0),
    },
    initial,
    ticks,
  ).unwrap()
  let sched_b_wall_jitter = @v4_scene.run_deterministic_simulation(
    {
      seed: 42U,
      fixed_dt: @v4_scene.RationalClock::new(21L, 1000L),
      gravity: @v4_scene.Vec3::new(0.0, -9.81, 0.0),
    },
    initial,
    ticks,
  ).unwrap()
  let cmp_wall = @v4_scene.compare_sim_outputs(sched_a, sched_b_wall_jitter)
  assert_false(cmp_wall.equivalent)
  assert_false(cmp_wall.hashes_equal)
  assert_true(cmp_wall.springs_report.mismatch_count > 0)
  assert_true(cmp_wall.particles_report.mismatch_count > 0)
}

///|
test "SWB4-008 acceptance: bounded IK on unreachable target terminates finite and extracts root motion once" {
  let profile : @v4_scene.IkChainProfile = {
    bone_lengths: [1.0, 0.8, 0.6],
    constraints: [
      { min_angle_rad: -0.6, max_angle_rad: 0.6 },
      { min_angle_rad: 0.0, max_angle_rad: 1.0 },
      { min_angle_rad: -0.5, max_angle_rad: 0.5 },
    ],
    max_iterations: 12,
    tolerance: 0.001,
  }
  let t0 = @v4_scene.RationalClock::new(0L, 1L)
  let t1 = @v4_scene.RationalClock::new(1L, 1L)
  let root_clip : @v4_scene.AnimationClip = {
    clip_id: "walk_root_motion",
    duration: t1,
    translation_tracks: [
      {
        node_idx: 0,
        mode: @v4_scene.Linear,
        times: [t0, t1],
        values: [
          @v4_scene.Vec3::new(0.0, 0.0, 0.0),
          @v4_scene.Vec3::new(2.5, 0.0, -1.0),
        ],
      },
    ],
    rotation_tracks: [],
    scale_tracks: [],
  }
  let rest_trs = [@v4_scene.Trs::identity()]
  let prev_world = @v4_scene.Vec3::new(1.0, 0.0, 2.0)
  let unreachable_target = @v4_scene.Vec3::new(12.0, 7.0, 1.0)

  let res = @v4_scene.evaluate_motion_with_root_extraction(
    profile,
    root_clip,
    rest_trs,
    0,
    t0,
    t1,
    prev_world,
    [0.0, 0.1, 0.0],
    unreachable_target,
  ).unwrap()

  // Bounded termination and finiteness on unreachable target
  assert_true(res.ik.iterations_used <= profile.max_iterations)
  assert_false(res.ik.reached)
  assert_true(res.ik.within_constraints)
  assert_true(@v4_scene.verify_ik_constraints(profile, res.ik))
  assert_true(
    @v4_scene.v4_ik_bound_and_root_motion_valid(
      res.ik.iterations_used,
      profile.max_iterations,
      res.root_motion_applications,
    ),
  )

  // Single root-motion extraction oracle
  let expected_delta = @v4_scene.Vec3::new(2.5, 0.0, -1.0)
  assert_true(
    @v4_scene.verify_single_root_motion(
      expected_delta,
      prev_world,
      @v4_scene.Vec3::zero(),
      res,
    ),
  )
  assert_true(
    vec3_approx_eq(
      res.character_world_root,
      @v4_scene.Vec3::new(3.5, 0.0, 1.0),
      1.0e-9,
    ),
  )
  assert_true(
    vec3_approx_eq(res.local_skeleton_root, @v4_scene.Vec3::zero(), 1.0e-9),
  )

  // Also verify reachable target inside workspace converges within tolerance and constraints
  let reach_profile : @v4_scene.IkChainProfile = { ..profile, max_iterations: 32 }
  let reachable = @v4_scene.solve_bounded_ik(
    reach_profile,
    @v4_scene.Vec3::zero(),
    [0.0, 0.2, 0.0],
    @v4_scene.Vec3::new(2.0, 0.9, 0.0),
  ).unwrap()
  assert_true(reachable.reached)
  assert_true(reachable.final_error <= reach_profile.tolerance)
  assert_true(@v4_scene.verify_ik_constraints(reach_profile, reachable))
}

///|
test "SWB4-008 negative control: joint-limit violation and double root-motion mutants detected" {
  let profile : @v4_scene.IkChainProfile = {
    bone_lengths: [1.0, 0.8, 0.6],
    constraints: [
      { min_angle_rad: -0.6, max_angle_rad: 0.6 },
      { min_angle_rad: 0.0, max_angle_rad: 1.0 },
      { min_angle_rad: -0.5, max_angle_rad: 0.5 },
    ],
    max_iterations: 12,
    tolerance: 0.001,
  }
  let valid_ik = @v4_scene.solve_bounded_ik(
    profile,
    @v4_scene.Vec3::zero(),
    [0.0, 0.2, 0.0],
    @v4_scene.Vec3::new(10.0, 5.0, 0.0),
  ).unwrap()

  // Mutant 1: ignores joint angle limits (joint 1 bends past max_angle_rad = 1.0)
  let limit_mutant : @v4_scene.IkResult = {
    ..valid_ik,
    joint_angles_rad: [0.4, 1.85, 0.2],
  }
  assert_false(@v4_scene.verify_ik_constraints(profile, limit_mutant))

  // Mutant 2: applies root displacement twice (both world root and local skeleton root keep delta)
  let prev_world = @v4_scene.Vec3::new(1.0, 0.0, 2.0)
  let prev_local = @v4_scene.Vec3::zero()
  let expected_delta = @v4_scene.Vec3::new(2.5, 0.0, -1.0)
  let double_root_mutant : @v4_scene.MotionEvalResult = {
    ik: valid_ik,
    character_world_root: prev_world.add(expected_delta),
    extracted_delta: expected_delta,
    local_skeleton_root: prev_local.add(expected_delta),
    root_motion_applications: 1,
  }
  assert_false(
    @v4_scene.verify_single_root_motion(
      expected_delta,
      prev_world,
      prev_local,
      double_root_mutant,
    ),
  )
  assert_false(@v4_scene.v4_ik_bound_and_root_motion_valid(4, 12, 2))
}

///|
test "SWB4-009 acceptance: v2 save migrates to v3 OPFS, saves, reloads, resumes, and isolates v4 assets" {
  let cluster = @opfs.MockOpfsCluster::new()
  let tab_save = cluster.open_handle("tab-migrate-save")
  let world_id = "selune-legacy-world-01"
  let controller = @opfs.ChunkEditController::new(world_id)
  let coords = [(0, 0), (-1, 2)]
  let v2 : @v4_scene.V2LegacySave = {
    world_id,
    terrain_seed: 0x5E10_2026U,
    chunk_coords: coords,
    terrain_edits: [
      { cx: 0, cz: 0, x: 4, y: 65, z: 7, block_id: 12U },
      { cx: 0, cz: 0, x: 5, y: 65, z: 7, block_id: 14U },
      { cx: -1, cz: 2, x: 15, y: 40, z: 2, block_id: 33U },
    ],
    inventory: [
      { slot_index: 0, item_id: 101U, count: 64 },
      { slot_index: 1, item_id: 205U, count: 1 },
      { slot_index: 2, item_id: 309U, count: 16 },
    ],
    player_pos: @v4_scene.Vec3::new(-12.5, 68.25, 34.75),
    player_yaw: 1.25,
    player_pitch: -0.25,
  }

  // 1. Migrate v2 save into v3 OPFS authority boundary
  let migrated = @v4_scene.migrate_v2_to_v3_opfs(v2, tab_save, controller, 1000L).unwrap()
  assert_eq(migrated.format_version, 3)
  assert_eq(migrated.origin_version, 2)
  assert_eq(migrated.durable_revision, 1UL)
  assert_eq(cluster.recorded_authority(world_id), Some(@opfs.OpfsAuthority))

  // 2. Perform v3 menu Save with additional edit, inventory update, and new player position
  let updated_edits = [
    ..migrated.terrain_edits,
    { cx: -1, cz: 2, x: 3, y: 41, z: 9, block_id: 44U },
  ]
  let updated_inv : Array[@v4_scene.InventorySlot] = [
    { slot_index: 0, item_id: 101U, count: 63 },
    { slot_index: 1, item_id: 205U, count: 1 },
    { slot_index: 2, item_id: 309U, count: 16 },
  ]
  let pre_save : @v4_scene.V3WorldSnapshot = {
    ..migrated,
    terrain_edits: updated_edits,
    inventory: updated_inv,
    player_pos: @v4_scene.Vec3::new(-10.0, 69.5, 36.0),
    player_yaw: 1.5,
    player_pitch: 0.0,
  }
  let saved_oracle = @v4_scene.v3_menu_save(pre_save, tab_save, controller, 2000L).unwrap()
  assert_eq(saved_oracle.durable_revision, 2UL)

  // 3. Reload and Resume via a fresh tab handle -> normalized state matches v3 oracle exactly
  let tab_reload = cluster.open_handle("tab-reload-resume")
  let resumed = @v4_scene.v3_reload_and_resume(world_id, coords, tab_reload).unwrap()
  assert_eq(resumed, saved_oracle)
  assert_eq(resumed.origin_version, 2)
  assert_eq(resumed.terrain_seed, 0x5E10_2026U)
  assert_eq(resumed.terrain_edits.length(), 4)
  assert_eq(resumed.inventory.length(), 3)
  assert_eq(resumed.durable_revision, 2UL)

  // 4. Separate v4 asset namespace stays isolated from v3 OPFS saves
  assert_true(
    @v4_scene.verify_v4_asset_namespace_isolation(
      world_id,
      ["v4_assets/sha256-abc123.glb", "v4_assets/rig-hero-v4.glb"],
    )
    is Ok(_),
  )
  assert_true(
    @v4_scene.verify_v4_asset_namespace_isolation(
      world_id,
      ["jenevelle-opfs/r.0.0.screg"],
    )
    is Err(@v4_scene.NamespaceCollision(_)),
  )
}

///|
test "SWB4-009 negative control: interrupted OPFS commit and partial multi-chunk publish detected" {
  let cluster = @opfs.MockOpfsCluster::new(pre_commit_deadline_ms=15000L)
  let tab1 = cluster.open_handle("tab-1")
  let world_id = "selune-legacy-neg-01"
  let controller = @opfs.ChunkEditController::new(world_id)
  let coords = [(0, 0), (-1, 2)]
  let v2 : @v4_scene.V2LegacySave = {
    world_id,
    terrain_seed: 991122U,
    chunk_coords: coords,
    terrain_edits: [{ cx: 0, cz: 0, x: 1, y: 2, z: 3, block_id: 7U }],
    inventory: [{ slot_index: 0, item_id: 50U, count: 10 }],
    player_pos: @v4_scene.Vec3::new(0.5, 64.0, 0.5),
    player_yaw: 0.0,
    player_pitch: 0.0,
  }
  let durable_v1 = @v4_scene.migrate_v2_to_v3_opfs(v2, tab1, controller, 1000L).unwrap()
  assert_eq(durable_v1.durable_revision, 1UL)

  // Negative control A: interrupted pre-commit write times out -> OPFS aborts cleanly, last durable v1 stays intact
  cluster.pause_next_before_commit(true)
  match @v4_scene.v3_menu_save(durable_v1, tab1, controller, 2000L) {
    Err(@v4_scene.OpfsFailure(_)) => ()
    other => fail("expected OpfsFailure on paused commit, got: " + @debug.to_string(other))
  }
  cluster.advance_time(15000L)
  assert_eq(cluster.abort_count(), 1)
  let resumed_after_abort = @v4_scene.v3_reload_and_resume(
    world_id,
    coords,
    cluster.open_handle("tab-after-abort"),
  ).unwrap()
  assert_eq(resumed_after_abort, durable_v1)

  // Negative control B: injected partial multi-chunk publish (chunk (0,0) advances to rev 2 while (-1,2) stays at rev 1)
  let partial_payload = @v4_scene.encode_v3_sc3c_chunk_payload(
    2,
    991122U,
    2UL,
    true,
    @v4_scene.Vec3::new(99.0, 70.0, 99.0),
    0.5,
    0.0,
    [{ slot_index: 0, item_id: 50U, count: 9 }],
    [{ cx: 0, cz: 0, x: 1, y: 2, z: 3, block_id: 99U }],
  ).unwrap()
  let write_out : Ref[@opfs.ChunkWriteOutcome?] = { val: None }
  let _ = tab1.write_chunk(world_id, 0, 0, 2UL, partial_payload, fn(o) {
    write_out.val = Some(o)
  })
  assert_eq(write_out.val, Some(@opfs.Durable(revision=2UL, unchanged=false)))

  // Reload/resume MUST detect the partial publish!
  match
    @v4_scene.v3_reload_and_resume(
      world_id,
      coords,
      cluster.open_handle("tab-detect-partial"),
    ) {
    Err(
      @v4_scene.PartialPublishDetected(
        expected_rev=2UL,
        actual_rev=1UL,
        cx=-1,
        cz=2,
      )
    ) => ()
    other =>
      fail(
        "expected PartialPublishDetected(2 vs 1 at (-1,2)), got: " +
        @debug.to_string(other),
      )
  }
}
