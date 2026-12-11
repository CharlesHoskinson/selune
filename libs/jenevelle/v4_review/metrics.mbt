///|
/// Capture sequence validation (`SWB4-127`), deterministic motion metric
/// evaluation (`SWB4-122`), canonical walk-cycle fixture, and defect injectors.

///|
fn is_finite(v : Double) -> Bool {
  !v.is_nan() && !v.is_inf()
}

///|
fn check_vec3_finite(
  frame_index : Int,
  joint_index : Int,
  v : Vec3,
) -> Result[Unit, ReviewError] {
  if !is_finite(v.x) {
    return Err(NonFiniteCoordinate(frame_index, joint_index, "x"))
  }
  if !is_finite(v.y) {
    return Err(NonFiniteCoordinate(frame_index, joint_index, "y"))
  }
  if !is_finite(v.z) {
    return Err(NonFiniteCoordinate(frame_index, joint_index, "z"))
  }
  Ok(())
}

///|
/// Validate every sample in a capture sequence before metric evaluation or
/// rendering (`SWB4-127`). Refuses negative frames, out-of-range frames,
/// invalid denominators, out-of-interval or non-monotonic timestamps,
/// non-finite coordinates, and mismatched joint counts.
pub fn validate_capture_sequence(
  ctx : ReviewContext,
  samples : Array[PoseSample],
) -> Result[Unit, ReviewError] {
  if samples.length() == 0 {
    return Err(EmptyCaptureSequence)
  }
  if ctx.frame_count <= 0 {
    return Err(FrameOutOfRange(0, ctx.frame_count))
  }
  let reduced_rate = match RationalRate::new(ctx.rate.num, ctx.rate.den) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  let max_time = match frame_time(ctx.frame_count - 1, reduced_rate) {
    Ok(t) => t
    Err(e) => return Err(e)
  }
  let zero_time = RationalTime::zero()
  let expected_joints = samples[0].joints.length()
  if expected_joints <= 0 {
    return Err(MismatchedJointCount(samples[0].frame_index, 1, 0))
  }
  for i = 0; i < samples.length(); i = i + 1 {
    let s = samples[i]
    if s.frame_index < 0 {
      return Err(NegativeFrameIndex(s.frame_index))
    }
    if s.frame_index >= ctx.frame_count {
      return Err(FrameOutOfRange(s.frame_index, ctx.frame_count))
    }
    if s.sample_time.den <= 0 {
      return Err(InvalidDenominator(s.sample_time.den))
    }
    let expected_time = match frame_time(s.frame_index, reduced_rate) {
      Ok(t) => t
      Err(e) => return Err(e)
    }
    if s.sample_time.compare_exact(zero_time) < 0 ||
      s.sample_time.compare_exact(max_time) > 0 ||
      !v4_rational_time_equal(
        s.sample_time.num,
        s.sample_time.den,
        expected_time.num,
        expected_time.den,
      ) {
      return Err(TimestampOutOfInterval(i))
    }
    if i > 0 &&
      s.sample_time.compare_exact(samples[i - 1].sample_time) <= 0 {
      return Err(NonMonotonicTimestamp(i))
    }
    match check_vec3_finite(s.frame_index, -1, s.root_position) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
    let jlen = s.joints.length()
    if jlen != expected_joints {
      return Err(MismatchedJointCount(s.frame_index, expected_joints, jlen))
    }
    for j = 0; j < jlen; j = j + 1 {
      match check_vec3_finite(s.frame_index, j, s.joints[j].position) {
        Ok(_) => ()
        Err(e) => return Err(e)
      }
    }
  }
  Ok(())
}

///|
/// Explicit motion metric thresholds and units (`SWB4-122`).
#derive(Eq, Debug)
pub(all) struct MetricThresholds {
  max_velocity_mps : Double
  max_acceleration_mps2 : Double
  max_jerk_mps3 : Double
  max_foot_slide_mps : Double
  max_ground_penetration_m : Double
  ground_y_m : Double
  max_root_drift_m : Double
  max_discontinuity_m : Double
  is_looping : Bool
  transition_frames : Array[Int]
}

///|
/// Default calibrated thresholds matching frozen `shot-brief-01.json` for the
/// canonical 24 fps humanoid walk cycle (`SWB4-122`).
pub fn MetricThresholds::default_walk_cycle() -> MetricThresholds {
  {
    max_velocity_mps: 6.0,
    max_acceleration_mps2: 35.0,
    max_jerk_mps3: 180.0,
    max_foot_slide_mps: 0.04,
    max_ground_penetration_m: 0.005,
    ground_y_m: 0.0,
    max_root_drift_m: 0.02,
    max_discontinuity_m: 0.008,
    is_looping: true,
    transition_frames: [12],
  }
}

///|
/// Structured per-metric evaluation finding with units, threshold, sample interval,
/// triggering frame indices, per-frame series, and exact verdict (`SWB4-122`).
#derive(Eq, Debug)
pub(all) struct MetricFinding {
  metric_id : String
  label : String
  unit : String
  measured_peak : Double
  threshold : Double
  sample_interval_start : Int
  sample_interval_end : Int
  sample_rate_str : String
  triggering_frames : Array[Int]
  verdict : Verdict
  per_frame_values : Array[Double]
}

///|
/// Complete motion metric evaluation report for a pinned capture sequence (`SWB4-122`).
#derive(Eq, Debug)
pub(all) struct MotionMetricReport {
  context : ReviewContext
  sample_interval_start : Int
  sample_interval_end : Int
  sample_count : Int
  findings : Array[MetricFinding]
  overall_verdict : Verdict
  failing_metrics : Array[String]
}

///|
fn vec3_sub(a : Vec3, b : Vec3) -> Vec3 {
  { x: a.x - b.x, y: a.y - b.y, z: a.z - b.z }
}

///|
fn vec3_scale(a : Vec3, s : Double) -> Vec3 {
  { x: a.x * s, y: a.y * s, z: a.z * s }
}

///|
fn vec3_norm(v : Vec3) -> Double {
  (v.x * v.x + v.y * v.y + v.z * v.z).sqrt()
}

///|
fn double_max(a : Double, b : Double) -> Double {
  if a >= b {
    a
  } else {
    b
  }
}

///|
fn push_unique_int(arr : Array[Int], v : Int) -> Unit {
  for x in arr {
    if x == v {
      return
    }
  }
  arr.push(v)
}

///|
/// Evaluate all 7 required motion metrics deterministically on a validated capture
/// sequence (`SWB4-122`): velocity, acceleration, jerk, foot contact velocity
/// (foot slide), ground penetration, root drift, and loop/transition discontinuity.
pub fn evaluate_motion_metrics(
  ctx : ReviewContext,
  samples : Array[PoseSample],
  thresholds : MetricThresholds,
) -> Result[MotionMetricReport, ReviewError] {
  match validate_capture_sequence(ctx, samples) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let n = samples.length()
  let j_count = samples[0].joints.length()
  // Track points = root (index 0) + joints (1..j_count).
  let p_count = j_count + 1
  let positions : Array[Array[Vec3]] = []
  for i = 0; i < n; i = i + 1 {
    let row : Array[Vec3] = [samples[i].root_position]
    for j = 0; j < j_count; j = j + 1 {
      row.push(samples[i].joints[j].position)
    }
    positions.push(row)
  }

  let zero_vec : Vec3 = { x: 0.0, y: 0.0, z: 0.0 }
  let velocities : Array[Array[Vec3]] = []
  let accelerations : Array[Array[Vec3]] = []
  let vel_series : Array[Double] = []
  let acc_series : Array[Double] = []
  let jerk_series : Array[Double] = []
  let slide_series : Array[Double] = []
  let pen_series : Array[Double] = []
  let drift_series : Array[Double] = []
  let disc_series : Array[Double] = []

  let vel_triggers : Array[Int] = []
  let acc_triggers : Array[Int] = []
  let jerk_triggers : Array[Int] = []
  let slide_triggers : Array[Int] = []
  let pen_triggers : Array[Int] = []
  let drift_triggers : Array[Int] = []
  let disc_triggers : Array[Int] = []

  let mut vel_peak = 0.0
  let mut acc_peak = 0.0
  let mut jerk_peak = 0.0
  let mut slide_peak = 0.0
  let mut pen_peak = 0.0
  let mut drift_peak = 0.0
  let mut disc_peak = 0.0

  let root0 = samples[0].root_position
  let root_last = samples[n - 1].root_position

  for i = 0; i < n; i = i + 1 {
    let frame_id = samples[i].frame_index
    let v_row : Array[Vec3] = []
    let a_row : Array[Vec3] = []
    let mut frame_vel = 0.0
    let mut frame_acc = 0.0
    let mut frame_jerk = 0.0
    let mut frame_slide = 0.0
    let mut frame_pen = 0.0
    let mut frame_disc = 0.0

    let dt = if i > 0 {
      samples[i].sample_time.delta_seconds_f64(samples[i - 1].sample_time)
    } else {
      ctx.rate.frame_duration_seconds()
    }
    let inv_dt = 1.0 / dt

    for p = 0; p < p_count; p = p + 1 {
      let v = if i == 0 {
        zero_vec
      } else {
        vec3_scale(vec3_sub(positions[i][p], positions[i - 1][p]), inv_dt)
      }
      v_row.push(v)
      let speed = vec3_norm(v)
      if speed > frame_vel {
        frame_vel = speed
      }

      let a = if i < 2 {
        zero_vec
      } else {
        vec3_scale(vec3_sub(v, velocities[i - 1][p]), inv_dt)
      }
      a_row.push(a)
      let amag = vec3_norm(a)
      if amag > frame_acc {
        frame_acc = amag
      }

      if i >= 3 {
        let jv = vec3_scale(vec3_sub(a, accelerations[i - 1][p]), inv_dt)
        let jmag = vec3_norm(jv)
        if jmag > frame_jerk {
          frame_jerk = jmag
        }
        // Third-difference C2 continuity jump: measures sudden step/velocity/accel discontinuity.
        let d_curr = vec3_sub(positions[i][p], positions[i - 1][p])
        let d_prev = vec3_sub(positions[i - 1][p], positions[i - 2][p])
        let d_prev2 = vec3_sub(positions[i - 2][p], positions[i - 3][p])
        let dd_curr = vec3_sub(d_curr, d_prev)
        let dd_prev = vec3_sub(d_prev, d_prev2)
        let jump = vec3_norm(vec3_sub(dd_curr, dd_prev))
        if jump > frame_disc {
          frame_disc = jump
        }
      }
    }
    velocities.push(v_row)
    accelerations.push(a_row)

    // Foot contact velocity (foot slide) & ground penetration across joints.
    for j = 0; j < j_count; j = j + 1 {
      let curr_j = samples[i].joints[j]
      let pen = thresholds.ground_y_m - curr_j.position.y
      if pen > frame_pen {
        frame_pen = pen
      }
      if i > 0 {
        let prev_j = samples[i - 1].joints[j]
        if prev_j.in_contact && curr_j.in_contact {
          let cvel = vec3_norm(vec3_sub(curr_j.position, prev_j.position)) *
            inv_dt
          if cvel > frame_slide {
            frame_slide = cvel
          }
        }
      }
    }

    // Root drift: for looping clips measure horizontal XZ drift from initial root;
    // for non-looping clips measure lateral/vertical deviation from straight line root0 -> root_last.
    let frame_drift = if thresholds.is_looping || n <= 1 {
      let dx = samples[i].root_position.x - root0.x
      let dz = samples[i].root_position.z - root0.z
      (dx * dx + dz * dz).sqrt()
    } else {
      let frac = i.to_double() / (n - 1).to_double()
      let exp_x = root0.x + (root_last.x - root0.x) * frac
      let exp_z = root0.z + (root_last.z - root0.z) * frac
      let dx = samples[i].root_position.x - exp_x
      let dz = samples[i].root_position.z - exp_z
      (dx * dx + dz * dz).sqrt()
    }

    vel_series.push(frame_vel)
    acc_series.push(frame_acc)
    jerk_series.push(frame_jerk)
    slide_series.push(frame_slide)
    pen_series.push(frame_pen)
    drift_series.push(frame_drift)
    disc_series.push(frame_disc)

    vel_peak = double_max(vel_peak, frame_vel)
    acc_peak = double_max(acc_peak, frame_acc)
    jerk_peak = double_max(jerk_peak, frame_jerk)
    slide_peak = double_max(slide_peak, frame_slide)
    pen_peak = double_max(pen_peak, frame_pen)
    drift_peak = double_max(drift_peak, frame_drift)
    disc_peak = double_max(disc_peak, frame_disc)

    if frame_vel > thresholds.max_velocity_mps {
      push_unique_int(vel_triggers, frame_id)
    }
    if frame_acc > thresholds.max_acceleration_mps2 {
      push_unique_int(acc_triggers, frame_id)
    }
    if frame_jerk > thresholds.max_jerk_mps3 {
      push_unique_int(jerk_triggers, frame_id)
    }
    if frame_slide > thresholds.max_foot_slide_mps {
      push_unique_int(slide_triggers, frame_id)
    }
    if frame_pen > thresholds.max_ground_penetration_m {
      push_unique_int(pen_triggers, frame_id)
    }
    if frame_drift > thresholds.max_root_drift_m {
      push_unique_int(drift_triggers, frame_id)
    }
    if frame_disc > thresholds.max_discontinuity_m {
      push_unique_int(disc_triggers, frame_id)
    }
  }

  // Loop wrap seam discontinuity check (last frames -> first frames).
  if thresholds.is_looping && n >= 4 {
    let mut wrap_jump = 0.0
    for p = 0; p < p_count; p = p + 1 {
      let w0 = vec3_sub(positions[0][p], positions[n - 1][p])
      let w1 = vec3_sub(positions[n - 1][p], positions[n - 2][p])
      let w2 = vec3_sub(positions[n - 2][p], positions[n - 3][p])
      let jump0 = vec3_norm(vec3_sub(vec3_sub(w0, w1), vec3_sub(w1, w2)))
      if jump0 > wrap_jump {
        wrap_jump = jump0
      }
      let w_next = vec3_sub(positions[1][p], positions[0][p])
      let jump1 = vec3_norm(vec3_sub(vec3_sub(w_next, w0), vec3_sub(w0, w1)))
      if jump1 > wrap_jump {
        wrap_jump = jump1
      }
    }
    if wrap_jump > disc_series[n - 1] {
      disc_series[n - 1] = wrap_jump
    }
    disc_peak = double_max(disc_peak, wrap_jump)
    if wrap_jump > thresholds.max_discontinuity_m {
      push_unique_int(disc_triggers, samples[n - 1].frame_index)
      push_unique_int(disc_triggers, samples[0].frame_index)
    }
  }

  let start_f = samples[0].frame_index
  let end_f = samples[n - 1].frame_index
  let rate_str = "\{ctx.rate.num}/\{ctx.rate.den} fps"

  let make_finding = fn(
    metric_id : String,
    label : String,
    unit : String,
    measured_peak : Double,
    threshold : Double,
    triggers : Array[Int],
    series : Array[Double],
  ) -> MetricFinding {
    let verdict : Verdict = if triggers.length() == 0 {
      Passed
    } else {
      Failed
    }
    {
      metric_id,
      label,
      unit,
      measured_peak,
      threshold,
      sample_interval_start: start_f,
      sample_interval_end: end_f,
      sample_rate_str: rate_str,
      triggering_frames: triggers,
      verdict,
      per_frame_values: series,
    }
  }

  let findings : Array[MetricFinding] = [
    make_finding(
      "velocity",
      "Peak Joint Velocity",
      "m/s",
      vel_peak,
      thresholds.max_velocity_mps,
      vel_triggers,
      vel_series,
    ),
    make_finding(
      "acceleration",
      "Peak Joint Acceleration",
      "m/s^2",
      acc_peak,
      thresholds.max_acceleration_mps2,
      acc_triggers,
      acc_series,
    ),
    make_finding(
      "jerk",
      "Peak Joint Jerk",
      "m/s^3",
      jerk_peak,
      thresholds.max_jerk_mps3,
      jerk_triggers,
      jerk_series,
    ),
    make_finding(
      "foot_slide",
      "Foot Contact Velocity (Foot Slide)",
      "m/s",
      slide_peak,
      thresholds.max_foot_slide_mps,
      slide_triggers,
      slide_series,
    ),
    make_finding(
      "ground_penetration",
      "Ground Penetration Depth",
      "m",
      pen_peak,
      thresholds.max_ground_penetration_m,
      pen_triggers,
      pen_series,
    ),
    make_finding(
      "root_drift",
      "Root Trajectory Drift",
      "m",
      drift_peak,
      thresholds.max_root_drift_m,
      drift_triggers,
      drift_series,
    ),
    make_finding(
      "discontinuity",
      "Loop / Transition Discontinuity",
      "m",
      disc_peak,
      thresholds.max_discontinuity_m,
      disc_triggers,
      disc_series,
    ),
  ]

  let failing_metrics : Array[String] = []
  for f in findings {
    if !f.verdict.is_positive_pass() {
      failing_metrics.push(f.metric_id)
    }
  }
  let overall_verdict : Verdict = if failing_metrics.length() == 0 {
    Passed
  } else {
    Failed
  }

  Ok({
    context: ctx,
    sample_interval_start: start_f,
    sample_interval_end: end_f,
    sample_count: n,
    findings,
    overall_verdict,
    failing_metrics,
  })
}

///|
/// Canonical `shot-brief-01.json` compatible review context (`rev-0001`,
/// `walk_cycle_01`, `24/1` fps, `24` frames, criteria `"1.0.0"`).
pub fn canonical_shot_context() -> ReviewContext {
  {
    scene_revision: "rev-0001",
    artifact_digest: "sha256:0001rev0001walkcycle01artifact0000000000000000000000000000000001",
    clip_id: "walk_cycle_01",
    rate: { num: 24, den: 1 },
    frame_count: 24,
    criteria_version: "1.0.0",
  }
}

///|
/// Deterministic smooth periodic 24-frame bipedal walk cycle fixture (`SWB4-121`, `SWB4-122`).
/// Zero foot slide while planted, zero ground penetration, zero horizontal root drift,
/// smooth C1 periodic closure at loop seam `23 -> 0`.
pub fn build_clean_walk_cycle_fixture(ctx : ReviewContext) -> Array[PoseSample] {
  let pi = 3.141592653589793
  let total = if ctx.frame_count > 0 { ctx.frame_count } else { 24 }
  let out : Array[PoseSample] = []
  for k = 0; k < total; k = k + 1 {
    let phase = k.to_double() / total.to_double()
    let theta = 2.0 * pi * phase
    let t = match frame_time(k, ctx.rate) {
      Ok(rt) => rt
      Err(_) => RationalTime::zero()
    }
    let bob = 0.012 * @math.cos(2.0 * theta)
    let root_pos : Vec3 = { x: 0.0, y: 0.95 + bob, z: 0.0 }

    // Left foot: planted frames 0..10 (normalized phase [0, 10/24]), smooth C2 swing on remaining frames.
    let stance_end = (total * 10) / 24
    let swing_span = total - stance_end
    let (lf_y, lf_z, lf_contact) = if k <= stance_end {
      (0.0, 0.0, true)
    } else {
      let u = (k - stance_end).to_double() / swing_span.to_double()
      let s = @math.sin(pi * u)
      let s3 = s * s * s
      (0.06 * s3, 0.08 * s3, false)
    }

    // Right foot: half-cycle shifted from left foot.
    let k_shift = (k + total / 2) % total
    let (rf_y, rf_z, rf_contact) = if k_shift <= stance_end {
      (0.0, 0.0, true)
    } else {
      let u = (k_shift - stance_end).to_double() / swing_span.to_double()
      let s = @math.sin(pi * u)
      let s3 = s * s * s
      (0.06 * s3, 0.08 * s3, false)
    }

    let joints : Array[JointSample] = [
      { name: "pelvis", position: root_pos, in_contact: false },
      {
        name: "chest",
        position: { x: 0.0, y: 1.38 + bob, z: 0.015 * @math.sin(theta) },
        in_contact: false,
      },
      {
        name: "head",
        position: { x: 0.0, y: 1.68 + 0.8 * bob, z: 0.015 * @math.sin(theta) },
        in_contact: false,
      },
      {
        name: "left_foot",
        position: { x: -0.12, y: lf_y, z: lf_z },
        in_contact: lf_contact,
      },
      {
        name: "right_foot",
        position: { x: 0.12, y: rf_y, z: rf_z },
        in_contact: rf_contact,
      },
      {
        name: "left_hand",
        position: {
          x: -0.28,
          y: 1.05 + bob,
          z: -0.10 * @math.sin(theta),
        },
        in_contact: false,
      },
      {
        name: "right_hand",
        position: {
          x: 0.28,
          y: 1.05 + bob,
          z: 0.10 * @math.sin(theta),
        },
        in_contact: false,
      },
    ]
    out.push({
      frame_index: k,
      sample_time: t,
      root_position: root_pos,
      joints,
    })
  }
  out
}

///|
fn clone_samples(samples : Array[PoseSample]) -> Array[PoseSample] {
  let out : Array[PoseSample] = []
  for s in samples {
    let joints : Array[JointSample] = []
    for j in s.joints {
      joints.push({
        name: j.name,
        position: { x: j.position.x, y: j.position.y, z: j.position.z },
        in_contact: j.in_contact,
      })
    }
    out.push({
      frame_index: s.frame_index,
      sample_time: s.sample_time,
      root_position: {
        x: s.root_position.x,
        y: s.root_position.y,
        z: s.root_position.z,
      },
      joints,
    })
  }
  out
}

///|
/// Negative-control defect injector (`SWB4-122`): injects horizontal foot slide
/// on grounded `left_foot` (joint 3) during `[frame_start, frame_end]`.
pub fn inject_foot_slide(
  samples : Array[PoseSample],
  frame_start : Int,
  frame_end : Int,
  slide_per_frame_m : Double,
) -> Array[PoseSample] {
  let out = clone_samples(samples)
  let mut accum = 0.0
  for i = 0; i < out.length(); i = i + 1 {
    let f = out[i].frame_index
    if out[i].joints.length() > 3 {
      let old = out[i].joints[3]
      if f >= frame_start && f <= frame_end {
        accum = accum + slide_per_frame_m
        out[i].joints[3] = {
          name: old.name,
          position: {
            x: old.position.x,
            y: old.position.y,
            z: old.position.z + accum,
          },
          in_contact: true,
        }
      } else if f > frame_end && old.in_contact && accum != 0.0 {
        out[i].joints[3] = {
          name: old.name,
          position: {
            x: old.position.x,
            y: old.position.y,
            z: old.position.z + accum,
          },
          in_contact: true,
        }
      }
    }
  }
  out
}

///|
/// Negative-control defect injector (`SWB4-122`): injects ground penetration on
/// `right_foot` (joint 4) during `[frame_start, frame_end]`.
pub fn inject_ground_penetration(
  samples : Array[PoseSample],
  frame_start : Int,
  frame_end : Int,
  depth_m : Double,
) -> Array[PoseSample] {
  let out = clone_samples(samples)
  for i = 0; i < out.length(); i = i + 1 {
    let f = out[i].frame_index
    if f >= frame_start && f <= frame_end && out[i].joints.length() > 4 {
      let old = out[i].joints[4]
      out[i].joints[4] = {
        name: old.name,
        position: { x: old.position.x, y: -depth_m, z: old.position.z },
        in_contact: old.in_contact,
      }
    }
  }
  out
}

///|
/// Negative-control defect injector (`SWB4-122`): injects a pose discontinuity
/// jump on `left_hand` (joint 5) at `frame_index`.
pub fn inject_discontinuity(
  samples : Array[PoseSample],
  frame_index : Int,
  jump_m : Double,
) -> Array[PoseSample] {
  let out = clone_samples(samples)
  for i = 0; i < out.length(); i = i + 1 {
    if out[i].frame_index == frame_index && out[i].joints.length() > 5 {
      let old = out[i].joints[5]
      out[i].joints[5] = {
        name: old.name,
        position: {
          x: old.position.x,
          y: old.position.y + jump_m,
          z: old.position.z + jump_m,
        },
        in_contact: old.in_contact,
      }
    }
  }
  out
}

///|
/// Negative-control defect injector (`SWB4-122`): injects lateral root drift
/// starting at `frame_start`.
pub fn inject_root_drift(
  samples : Array[PoseSample],
  frame_start : Int,
  drift_x_m : Double,
) -> Array[PoseSample] {
  let out = clone_samples(samples)
  for i = 0; i < out.length(); i = i + 1 {
    if out[i].frame_index >= frame_start {
      let r = out[i].root_position
      out[i] = {
        frame_index: out[i].frame_index,
        sample_time: out[i].sample_time,
        root_position: { x: r.x + drift_x_m, y: r.y, z: r.z },
        joints: out[i].joints,
      }
    }
  }
  out
}
