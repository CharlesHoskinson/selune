///|
/// Deterministic fixed-step simulation (`SWB4-007`) and bounded CCD IK with
/// single root-motion extraction (`SWB4-008`).
///
/// Uses pure IEEE-754 arithmetic (`+`, `-`, `*`, `/`, `sqrt`) and pinned
/// polynomial trigonometry (`det_sin`, `det_cos`, `det_atan2`) so native, JS,
/// and WasmGC produce bit-exact canonical replay hashes and exact `UInt32`
/// voxel mesh outputs matching the Phase 0 profile (`phase0-decision.json`).

///|
/// Per-joint angular limits in radians (`SWB4-008`).
#derive(Eq, @debug.Debug)
pub(all) struct JointConstraint {
  min_angle_rad : Double
  max_angle_rad : Double
}

///|
/// Pinned bounded IK solver profile (`SWB4-008`).
#derive(Eq, @debug.Debug)
pub(all) struct IkChainProfile {
  bone_lengths : Array[Double]
  constraints : Array[JointConstraint]
  max_iterations : Int
  tolerance : Double
}

///|
/// Output of bounded CCD IK evaluation (`SWB4-008`).
#derive(Eq, @debug.Debug)
pub(all) struct IkResult {
  joint_positions : Array[Vec3]
  joint_angles_rad : Array[Double]
  iterations_used : Int
  final_error : Double
  reached : Bool
  within_constraints : Bool
}

///|
/// Combined bounded IK + single root-motion extraction result (`SWB4-008`).
#derive(Eq, @debug.Debug)
pub(all) struct MotionEvalResult {
  ik : IkResult
  character_world_root : Vec3
  extracted_delta : Vec3
  local_skeleton_root : Vec3
  root_motion_applications : Int
}

///|
fn wrap_angle_pi(angle : Double) -> Double {
  let mut a = angle
  while a > DET_PI {
    a = a - DET_TWO_PI
  }
  while a < -DET_PI {
    a = a + DET_TWO_PI
  }
  a
}

///|
fn clamp_double(v : Double, lo : Double, hi : Double) -> Double {
  if v < lo {
    lo
  } else if v > hi {
    hi
  } else {
    v
  }
}

///|
fn fk_chain_positions(
  root : Vec3,
  bone_lengths : Array[Double],
  angles : Array[Double],
) -> Array[Vec3] {
  let n = bone_lengths.length()
  let pts : Array[Vec3] = [root]
  let mut cur = root
  let mut cum_angle = 0.0
  for i = 0; i < n; i = i + 1 {
    cum_angle = cum_angle + angles[i]
    let len = bone_lengths[i]
    cur = {
      x: cur.x + len * det_cos(cum_angle),
      y: cur.y + len * det_sin(cum_angle),
      z: cur.z,
    }
    pts.push(cur)
  }
  pts
}

///|
/// Validates an `IkChainProfile` before solver execution (`SWB4-008`).
pub fn validate_ik_profile(
  profile : IkChainProfile,
) -> Result[Unit, AnimationError] {
  let n = profile.bone_lengths.length()
  if n == 0 || n != profile.constraints.length() {
    return Err(
      InvalidIkProfile("bone_lengths and constraints must be non-empty and equal length"),
    )
  }
  if profile.max_iterations < 1 {
    return Err(InvalidIkProfile("max_iterations must be >= 1"))
  }
  if !double_is_finite(profile.tolerance) || profile.tolerance <= 0.0 {
    return Err(InvalidIkProfile("tolerance must be positive finite"))
  }
  for i = 0; i < n; i = i + 1 {
    let l = profile.bone_lengths[i]
    if !double_is_finite(l) || l <= 0.0 {
      return Err(InvalidIkProfile("bone length must be positive finite"))
    }
    let c = profile.constraints[i]
    if !double_is_finite(c.min_angle_rad) ||
      !double_is_finite(c.max_angle_rad) ||
      c.min_angle_rad > c.max_angle_rad {
      return Err(InvalidIkProfile("invalid joint constraint range"))
    }
  }
  Ok(())
}

///|
/// Verifies that every joint angle in `result` obeys `profile.constraints`,
/// `iterations_used <= max_iterations`, and every joint position is finite (`SWB4-008`).
pub fn verify_ik_constraints(
  profile : IkChainProfile,
  result : IkResult,
) -> Bool {
  let n = profile.bone_lengths.length()
  if result.joint_angles_rad.length() != n ||
    result.joint_positions.length() != n + 1 {
    return false
  }
  if result.iterations_used < 0 ||
    result.iterations_used > profile.max_iterations {
    return false
  }
  if !double_is_finite(result.final_error) || result.final_error < 0.0 {
    return false
  }
  for p in result.joint_positions {
    if !p.is_finite() {
      return false
    }
  }
  let eps = 1.0e-9
  for i = 0; i < n; i = i + 1 {
    let a = result.joint_angles_rad[i]
    let c = profile.constraints[i]
    if !double_is_finite(a) ||
      a < c.min_angle_rad - eps ||
      a > c.max_angle_rad + eps {
      return false
    }
  }
  true
}

///|
/// Deterministic bounded CCD IK solver (`SWB4-008`).
/// Clamps every joint to its declared `[min_angle_rad, max_angle_rad]` at every step,
/// terminates within `profile.max_iterations`, and returns a finite constrained pose
/// even when `target` is unreachable.
pub fn solve_bounded_ik(
  profile : IkChainProfile,
  root : Vec3,
  rest_angles_rad : Array[Double],
  target : Vec3,
) -> Result[IkResult, AnimationError] {
  match validate_ik_profile(profile) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if !root.is_finite() || !target.is_finite() {
    return Err(NonFiniteTransform("solve_bounded_ik root or target"))
  }
  let n = profile.bone_lengths.length()
  if rest_angles_rad.length() != n {
    return Err(InvalidIkProfile("rest_angles_rad length mismatch"))
  }
  let angles : Array[Double] = []
  for i = 0; i < n; i = i + 1 {
    let a = rest_angles_rad[i]
    if !double_is_finite(a) {
      return Err(NonFiniteTransform("solve_bounded_ik rest angle"))
    }
    let c = profile.constraints[i]
    angles.push(clamp_double(a, c.min_angle_rad, c.max_angle_rad))
  }

  let mut pts = fk_chain_positions(root, profile.bone_lengths, angles)
  let mut err = pts[n].distance(target)
  let mut iters = 0

  while iters < profile.max_iterations && err > profile.tolerance {
    iters = iters + 1
    let mut i = n - 1
    while i >= 0 {
      let joint_pos = pts[i]
      let eff_pos = pts[n]
      let ex = eff_pos.x - joint_pos.x
      let ey = eff_pos.y - joint_pos.y
      let tx = target.x - joint_pos.x
      let ty = target.y - joint_pos.y
      let e_sq = ex * ex + ey * ey
      let t_sq = tx * tx + ty * ty
      if e_sq > 1.0e-14 && t_sq > 1.0e-14 {
        let cur_dir = det_atan2(ey, ex)
        let tgt_dir = det_atan2(ty, tx)
        let delta = wrap_angle_pi(tgt_dir - cur_dir)
        let c = profile.constraints[i]
        angles[i] = clamp_double(
          angles[i] + delta,
          c.min_angle_rad,
          c.max_angle_rad,
        )
        pts = fk_chain_positions(root, profile.bone_lengths, angles)
      }
      i = i - 1
    }
    err = pts[n].distance(target)
  }

  if !double_is_finite(err) {
    return Err(NonFiniteTransform("solve_bounded_ik final error"))
  }
  for p in pts {
    if !p.is_finite() {
      return Err(NonFiniteTransform("solve_bounded_ik joint position"))
    }
  }
  let res : IkResult = {
    joint_positions: pts,
    joint_angles_rad: angles,
    iterations_used: iters,
    final_error: err,
    reached: err <= profile.tolerance,
    within_constraints: true,
  }
  let ok_limits = verify_ik_constraints(profile, res)
  Ok({ ..res, within_constraints: ok_limits })
}

///|
/// Evaluates bounded IK together with single root-motion extraction (`SWB4-008`):
/// extracts root displacement `pose(t_curr).root - pose(t_prev).root` exactly once,
/// advances `character_world_root`, and strips the extracted delta from
/// `local_skeleton_root` so downstream hierarchy evaluation never double-applies it.
pub fn evaluate_motion_with_root_extraction(
  profile : IkChainProfile,
  root_clip : AnimationClip,
  rest_trs : Array[Trs],
  root_node_idx : Int,
  t_prev : RationalClock,
  t_curr : RationalClock,
  prev_world_root : Vec3,
  rest_angles_rad : Array[Double],
  ik_target : Vec3,
) -> Result[MotionEvalResult, AnimationError] {
  if !prev_world_root.is_finite() {
    return Err(NonFiniteTransform("prev_world_root"))
  }
  if root_node_idx < 0 || root_node_idx >= rest_trs.length() {
    return Err(InvalidIkProfile("root_node_idx out of bounds"))
  }
  let pose_prev = match sample_clip(root_clip, rest_trs, t_prev) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  let pose_curr = match sample_clip(root_clip, rest_trs, t_curr) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  let prev_local = pose_prev.local_trs[root_node_idx].translation
  let curr_local = pose_curr.local_trs[root_node_idx].translation
  let extracted_delta = curr_local.sub(prev_local)
  if !extracted_delta.is_finite() {
    return Err(NonFiniteTransform("extracted root motion delta"))
  }
  // Apply root displacement exactly once to character_world_root and strip it from local skeleton root.
  let character_world_root = prev_world_root.add(extracted_delta)
  let local_skeleton_root = curr_local.sub(extracted_delta)
  if !character_world_root.is_finite() || !local_skeleton_root.is_finite() {
    return Err(NonFiniteTransform("root motion application"))
  }
  let ik = match
    solve_bounded_ik(profile, character_world_root, rest_angles_rad, ik_target) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  if !v4_ik_bound_and_root_motion_valid(
      ik.iterations_used,
      profile.max_iterations,
      1,
    ) {
    return Err(InvalidIkProfile("IK bound or single root-motion invariant failed"))
  }
  Ok({
    ik,
    character_world_root,
    extracted_delta,
    local_skeleton_root,
    root_motion_applications: 1,
  })
}

///|
/// Verifies that root motion displacement was applied strictly once and matches `expected_delta` (`SWB4-008`).
pub fn verify_single_root_motion(
  expected_delta : Vec3,
  prev_world_root : Vec3,
  prev_local_root : Vec3,
  result : MotionEvalResult,
  abs_tol? : Double = PHASE0_F32_ABS_TOL,
) -> Bool {
  if result.root_motion_applications != 1 {
    return false
  }
  let world_delta = result.character_world_root.sub(prev_world_root)
  let local_residual = result.local_skeleton_root.sub(prev_local_root)
  let combined_delta = world_delta.add(local_residual)
  world_delta.distance(expected_delta) <= abs_tol &&
  local_residual.length() <= abs_tol &&
  combined_delta.distance(expected_delta) <= abs_tol
}

///|
/// Spring/Verlet secondary motion body (`SWB4-007`).
#derive(Eq, @debug.Debug)
pub(all) struct SpringBody {
  position : Vec3
  prev_position : Vec3
  anchor : Vec3
  stiffness : Double
  damping : Double
}

///|
/// Procedural particle state (`SWB4-007`).
#derive(Eq, @debug.Debug)
pub(all) struct ParticleState {
  position : Vec3
  velocity : Vec3
  age : Double
  lifetime : Double
}

///|
/// Cubic voxel grid updated deterministically and meshed to exact `UInt32` quad words (`SWB4-007`).
#derive(Eq, @debug.Debug)
pub(all) struct VoxelGrid {
  dim : Int
  cells : Array[UInt]
}

///|
/// Per-tick deterministic input sequence (`SWB4-007`).
#derive(Eq, @debug.Debug)
pub(all) struct SimTickInput {
  ik_target : Vec3
  spring_anchor_offset : Vec3
  voxel_edit : (Int, Int, Int, UInt)?
}

///|
/// Fixed-step simulation configuration (`SWB4-007`).
#derive(Eq, @debug.Debug)
pub(all) struct SimConfig {
  seed : UInt
  fixed_dt : RationalClock
  gravity : Vec3
}

///|
/// Initial state snapshot for deterministic fixed-step replay (`SWB4-007`).
#derive(Eq, @debug.Debug)
pub(all) struct SimInitialState {
  springs : Array[SpringBody]
  particles : Array[ParticleState]
  voxels : VoxelGrid
  ik_profile : IkChainProfile
  ik_root : Vec3
  ik_rest_angles : Array[Double]
}

///|
/// Ordered simulation output with canonical SHA-256 and FNV-1a replay hashes (`SWB4-007`).
#derive(Eq, @debug.Debug)
pub(all) struct SimOutput {
  ticks_executed : Int
  spring_positions_f32 : FixedArray[Float]
  ik_joint_positions_f32 : FixedArray[Float]
  particle_states_f32 : FixedArray[Float]
  voxel_mesh_u32 : FixedArray[UInt]
  canonical_hash_sha256 : String
  canonical_hash_fnv32 : UInt
}

///|
/// Structured comparison between two `SimOutput` runs under the Phase 0 comparator profile (`SWB4-007`).
#derive(Eq, @debug.Debug)
pub(all) struct SimComparison {
  equivalent : Bool
  hashes_equal : Bool
  springs_report : CompareReport
  ik_report : CompareReport
  particles_report : CompareReport
  voxel_mesh_report : CompareReport
}

///|
/// Deterministic exposed-face voxel mesher producing exact `UInt32` quad records
/// (2 words per exposed quad: packed `(x, y, z, face_dir)` and `material_id`).
pub fn mesh_voxel_grid_exact_u32(grid : VoxelGrid) -> FixedArray[UInt] {
  let d = grid.dim
  let words : Array[UInt] = []
  let dx = [1, -1, 0, 0, 0, 0]
  let dy = [0, 0, 1, -1, 0, 0]
  let dz = [0, 0, 0, 0, 1, -1]
  for z = 0; z < d; z = z + 1 {
    for y = 0; y < d; y = y + 1 {
      for x = 0; x < d; x = x + 1 {
        let mat = grid.cells[(z * d + y) * d + x]
        if mat == 0U {
          continue
        }
        for face = 0; face < 6; face = face + 1 {
          let nx = x + dx[face]
          let ny = y + dy[face]
          let nz = z + dz[face]
          let solid_neighbor = if nx >= 0 &&
            nx < d &&
            ny >= 0 &&
            ny < d &&
            nz >= 0 &&
            nz < d {
            grid.cells[(nz * d + ny) * d + nx] != 0U
          } else {
            false
          }
          if !solid_neighbor {
            let packed = (x.reinterpret_as_uint() & 0xFFU) |
              ((y.reinterpret_as_uint() & 0xFFU) << 8) |
              ((z.reinterpret_as_uint() & 0xFFU) << 16) |
              ((face.reinterpret_as_uint() & 0xFFU) << 24)
            words.push(packed)
            words.push(mat)
          }
        }
      }
    }
  }
  let out : FixedArray[UInt] = FixedArray::make(words.length(), 0U)
  for i = 0; i < words.length(); i = i + 1 {
    out[i] = words[i]
  }
  out
}

///|
/// Executes deterministic fixed-step simulation over springs/Verlet, bounded IK,
/// voxel cells, and procedural particles (`SWB4-007`). Never reads wall-clock time.
pub fn run_deterministic_simulation(
  config : SimConfig,
  initial : SimInitialState,
  ticks : Array[SimTickInput],
) -> Result[SimOutput, AnimationError] {
  if config.fixed_dt.den <= 0L || config.fixed_dt.num <= 0L {
    return Err(
      InvalidSimulationConfig("fixed_dt must be a strictly positive rational"),
    )
  }
  if !config.gravity.is_finite() || !initial.ik_root.is_finite() {
    return Err(NonFiniteTransform("simulation gravity or ik_root"))
  }
  match validate_ik_profile(initial.ik_profile) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let dim = initial.voxels.dim
  if dim < 2 || initial.voxels.cells.length() != dim * dim * dim {
    return Err(InvalidSimulationConfig("voxel grid dimensions invalid"))
  }

  // Clone mutable working state so initial snapshot stays immutable across replays.
  let springs : Array[SpringBody] = []
  for s in initial.springs {
    if !s.position.is_finite() ||
      !s.prev_position.is_finite() ||
      !s.anchor.is_finite() ||
      !double_is_finite(s.stiffness) ||
      !double_is_finite(s.damping) {
      return Err(NonFiniteTransform("initial spring body"))
    }
    springs.push(s)
  }
  let particles : Array[ParticleState] = []
  for p in initial.particles {
    if !p.position.is_finite() ||
      !p.velocity.is_finite() ||
      !double_is_finite(p.age) ||
      !double_is_finite(p.lifetime) ||
      p.lifetime <= 0.0 {
      return Err(NonFiniteTransform("initial particle state"))
    }
    particles.push(p)
  }
  let cells : Array[UInt] = []
  for c in initial.voxels.cells {
    cells.push(c)
  }
  let mut ik_angles : Array[Double] = []
  for a in initial.ik_rest_angles {
    ik_angles.push(a)
  }
  let mut last_ik_positions : Array[Vec3] = fk_chain_positions(
    initial.ik_root,
    initial.ik_profile.bone_lengths,
    ik_angles,
  )

  let dt = config.fixed_dt.to_seconds()
  let dt2 = dt * dt
  let mut rng = if config.seed == 0U { 0x9E3779B9U } else { config.seed }

  for tick_idx = 0; tick_idx < ticks.length(); tick_idx = tick_idx + 1 {
    let inp = ticks[tick_idx]
    if !inp.ik_target.is_finite() || !inp.spring_anchor_offset.is_finite() {
      return Err(NonFiniteTransform("simulation tick input"))
    }

    // 1. Verlet secondary motion springs in deterministic index order.
    for i = 0; i < springs.length(); i = i + 1 {
      let s = springs[i]
      let target_anchor = s.anchor.add(inp.spring_anchor_offset)
      let disp = target_anchor.sub(s.position)
      let acc = disp.scale(s.stiffness).add(config.gravity)
      let vel = s.position.sub(s.prev_position).scale(s.damping)
      let next_pos = s.position.add(vel).add(acc.scale(dt2))
      if !next_pos.is_finite() {
        return Err(NonFiniteTransform("spring verlet step"))
      }
      springs[i] = { ..s, position: next_pos, prev_position: s.position }
    }

    // 2. Bounded IK evaluation in deterministic order.
    let ik_res = match
      solve_bounded_ik(
        initial.ik_profile,
        initial.ik_root,
        ik_angles,
        inp.ik_target,
      ) {
      Ok(r) => r
      Err(e) => return Err(e)
    }
    ik_angles = ik_res.joint_angles_rad
    last_ik_positions = ik_res.joint_positions

    // 3. Deterministic voxel edit + PRNG procedural voxel cell update.
    match inp.voxel_edit {
      Some((vx, vy, vz, mat)) =>
        if vx >= 0 && vx < dim && vy >= 0 && vy < dim && vz >= 0 && vz < dim {
          cells[(vz * dim + vy) * dim + vx] = mat
        }
      None => ()
    }
    rng = xorshift32(rng)
    let rx = (rng % dim.reinterpret_as_uint()).reinterpret_as_int()
    rng = xorshift32(rng)
    let ry = (rng % dim.reinterpret_as_uint()).reinterpret_as_int()
    rng = xorshift32(rng)
    let rz = (rng % dim.reinterpret_as_uint()).reinterpret_as_int()
    let v_idx = (rz * dim + ry) * dim + rx
    let next_mat = ((rng >> 16) % 4U)
    cells[v_idx] = next_mat

    // 4. Deterministic procedural particle advection & respawn.
    for i = 0; i < particles.length(); i = i + 1 {
      let p = particles[i]
      rng = xorshift32(rng)
      let wx = u32_to_signed_f64(rng) * 0.5
      rng = xorshift32(rng)
      let wz = u32_to_signed_f64(rng) * 0.5
      let wind = Vec3::new(wx, 0.0, wz)
      let next_vel = p.velocity.add(config.gravity.add(wind).scale(dt))
      let next_pos = p.position.add(next_vel.scale(dt))
      let next_age = p.age + dt
      if next_age >= p.lifetime {
        rng = xorshift32(rng)
        let sx = u32_to_signed_f64(rng) * 0.25
        rng = xorshift32(rng)
        let sz = u32_to_signed_f64(rng) * 0.25
        particles[i] = {
          position: Vec3::new(sx, 0.5, sz),
          velocity: Vec3::new(sx * 0.5, 2.0, sz * 0.5),
          age: 0.0,
          lifetime: p.lifetime,
        }
      } else {
        if !next_pos.is_finite() || !next_vel.is_finite() {
          return Err(NonFiniteTransform("particle step"))
        }
        particles[i] = {
          position: next_pos,
          velocity: next_vel,
          age: next_age,
          lifetime: p.lifetime,
        }
      }
    }
  }

  let spring_f32 : FixedArray[Float] = FixedArray::make(
    springs.length() * 3,
    (0.0 : Float),
  )
  for i = 0; i < springs.length(); i = i + 1 {
    spring_f32[i * 3 + 0] = canonical_f32(Float::from_double(springs[i].position.x))
    spring_f32[i * 3 + 1] = canonical_f32(Float::from_double(springs[i].position.y))
    spring_f32[i * 3 + 2] = canonical_f32(Float::from_double(springs[i].position.z))
  }

  let ik_f32 : FixedArray[Float] = FixedArray::make(
    last_ik_positions.length() * 3,
    (0.0 : Float),
  )
  for i = 0; i < last_ik_positions.length(); i = i + 1 {
    ik_f32[i * 3 + 0] = canonical_f32(Float::from_double(last_ik_positions[i].x))
    ik_f32[i * 3 + 1] = canonical_f32(Float::from_double(last_ik_positions[i].y))
    ik_f32[i * 3 + 2] = canonical_f32(Float::from_double(last_ik_positions[i].z))
  }

  let particle_f32 : FixedArray[Float] = FixedArray::make(
    particles.length() * 8,
    (0.0 : Float),
  )
  for i = 0; i < particles.length(); i = i + 1 {
    let p = particles[i]
    let base = i * 8
    particle_f32[base + 0] = canonical_f32(Float::from_double(p.position.x))
    particle_f32[base + 1] = canonical_f32(Float::from_double(p.position.y))
    particle_f32[base + 2] = canonical_f32(Float::from_double(p.position.z))
    particle_f32[base + 3] = canonical_f32(Float::from_double(p.velocity.x))
    particle_f32[base + 4] = canonical_f32(Float::from_double(p.velocity.y))
    particle_f32[base + 5] = canonical_f32(Float::from_double(p.velocity.z))
    particle_f32[base + 6] = canonical_f32(Float::from_double(p.age))
    particle_f32[base + 7] = canonical_f32(Float::from_double(p.lifetime))
  }

  let voxel_mesh_u32 = mesh_voxel_grid_exact_u32({ dim, cells })
  let f32_spans = [spring_f32, ik_f32, particle_f32]
  let u32_spans = [voxel_mesh_u32]
  let sha256_hex = hash_canonical_buffers_sha256(f32_spans, u32_spans)
  let fnv32 = hash_canonical_buffers_fnv32(f32_spans, u32_spans)

  Ok({
    ticks_executed: ticks.length(),
    spring_positions_f32: spring_f32,
    ik_joint_positions_f32: ik_f32,
    particle_states_f32: particle_f32,
    voxel_mesh_u32,
    canonical_hash_sha256: sha256_hex,
    canonical_hash_fnv32: fnv32,
  })
}

///|
/// Compares two deterministic simulation outputs using Phase 0 comparators:
/// `abs_tol = 1e-4` for f32 spans and exact `u32_exact` for voxel mesh buffers (`SWB4-007`).
pub fn compare_sim_outputs(
  a : SimOutput,
  b : SimOutput,
  f32_abs_tol? : Double = PHASE0_F32_ABS_TOL,
) -> SimComparison {
  let springs_report = compare_f32_buffers(
    a.spring_positions_f32,
    b.spring_positions_f32,
    abs_tol=f32_abs_tol,
  )
  let ik_report = compare_f32_buffers(
    a.ik_joint_positions_f32,
    b.ik_joint_positions_f32,
    abs_tol=f32_abs_tol,
  )
  let particles_report = compare_f32_buffers(
    a.particle_states_f32,
    b.particle_states_f32,
    abs_tol=f32_abs_tol,
  )
  let voxel_mesh_report = compare_u32_buffers(
    a.voxel_mesh_u32,
    b.voxel_mesh_u32,
  )
  let hashes_equal = a.canonical_hash_sha256 == b.canonical_hash_sha256 &&
    a.canonical_hash_fnv32 == b.canonical_hash_fnv32
  let equivalent = a.ticks_executed == b.ticks_executed &&
    springs_report.equivalent &&
    ik_report.equivalent &&
    particles_report.equivalent &&
    voxel_mesh_report.equivalent
  {
    equivalent,
    hashes_equal,
    springs_report,
    ik_report,
    particles_report,
    voxel_mesh_report,
  }
}

///|
/// Builds and runs the canonical pinned `SWB4-007` cross-target replay fixture
/// (identical across `native`, `js`, and `wasm-gc`).
pub fn canonical_swb4_007_fixture_run(
  seed? : UInt = 0x5734_0007U,
) -> Result[SimOutput, AnimationError] {
  let dim = 6
  let cells : Array[UInt] = Array::make(dim * dim * dim, 0U)
  for z = 1; z < 5; z = z + 1 {
    for y = 0; y < 3; y = y + 1 {
      for x = 1; x < 5; x = x + 1 {
        cells[(z * dim + y) * dim + x] = ((x + y + z) % 3 + 1).reinterpret_as_uint()
      }
    }
  }
  let springs : Array[SpringBody] = [
    {
      position: Vec3::new(0.0, 2.0, 0.0),
      prev_position: Vec3::new(0.0, 2.0, 0.0),
      anchor: Vec3::new(0.0, 3.0, 0.0),
      stiffness: 18.0,
      damping: 0.94,
    },
    {
      position: Vec3::new(1.0, 1.5, -0.5),
      prev_position: Vec3::new(0.98, 1.5, -0.5),
      anchor: Vec3::new(1.0, 2.5, -0.5),
      stiffness: 24.0,
      damping: 0.92,
    },
  ]
  let particles : Array[ParticleState] = []
  for i = 0; i < 16; i = i + 1 {
    let fi = i.to_double()
    particles.push({
      position: Vec3::new(fi * 0.1 - 0.8, 0.5 + fi * 0.05, -0.4 + fi * 0.04),
      velocity: Vec3::new(0.2, 1.5 + fi * 0.03, -0.1),
      age: fi * 0.02,
      lifetime: 0.65,
    })
  }
  let ik_profile : IkChainProfile = {
    bone_lengths: [1.0, 0.85, 0.65],
    constraints: [
      { min_angle_rad: -1.2, max_angle_rad: 1.2 },
      { min_angle_rad: -1.4, max_angle_rad: 1.4 },
      { min_angle_rad: -1.1, max_angle_rad: 1.1 },
    ],
    max_iterations: 16,
    tolerance: 0.001,
  }
  let initial : SimInitialState = {
    springs,
    particles,
    voxels: { dim, cells },
    ik_profile,
    ik_root: Vec3::zero(),
    ik_rest_angles: [0.1, 0.2, -0.1],
  }
  let ticks : Array[SimTickInput] = []
  for t = 0; t < 20; t = t + 1 {
    let ft = t.to_double() * 0.15
    let edit : (Int, Int, Int, UInt)? = if t % 5 == 0 {
      Some((2, 3, 2, (t % 3 + 1).reinterpret_as_uint()))
    } else {
      None
    }
    ticks.push({
      ik_target: Vec3::new(1.4 + 0.3 * det_cos(ft), 0.7 + 0.4 * det_sin(ft), 0.0),
      spring_anchor_offset: Vec3::new(0.25 * det_sin(ft), 0.1 * det_cos(ft), 0.0),
      voxel_edit: edit,
    })
  }
  let config : SimConfig = {
    seed,
    fixed_dt: RationalClock::new(1L, 60L),
    gravity: Vec3::new(0.0, -9.81, 0.0),
  }
  run_deterministic_simulation(config, initial, ticks)
}
