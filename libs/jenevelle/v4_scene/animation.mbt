///|
/// Explicit rational-time pose sampling (`SWB4-003`), guarded animation transition
/// state machine (`SWB4-004`), declared-order skinning palette evaluation (`SWB4-005`),
/// and typed invalid animation input refusal (`SWB4-006`).

///|
/// glTF 2.0 animation interpolation modes (`SWB4-003`).
#derive(Eq, @debug.Debug)
pub(all) enum InterpolationMode {
  Step
  Linear
  CubicSpline
}

///|
/// Keyframed `Vec3` track (translation or scale).
/// - `Step` / `Linear`: `values.length() == times.length()`
/// - `CubicSpline`: `values.length() == 3 * times.length()` laid out as
///   `(in_tangent_k, value_k, out_tangent_k)` per keyframe `k`.
#derive(Eq, @debug.Debug)
pub(all) struct Vec3Track {
  node_idx : Int
  mode : InterpolationMode
  times : Array[RationalClock]
  values : Array[Vec3]
}

///|
/// Keyframed `Quat` rotation track.
/// - `Step` / `Linear`: `values.length() == times.length()`
/// - `CubicSpline`: `values.length() == 3 * times.length()` laid out as
///   `(in_tangent_k, value_k, out_tangent_k)` per keyframe `k`.
#derive(Eq, @debug.Debug)
pub(all) struct QuatTrack {
  node_idx : Int
  mode : InterpolationMode
  times : Array[RationalClock]
  values : Array[Quat]
}

///|
/// Animation clip binding tracks to node indices over a rational duration.
#derive(Eq, @debug.Debug)
pub(all) struct AnimationClip {
  clip_id : String
  duration : RationalClock
  translation_tracks : Array[Vec3Track]
  rotation_tracks : Array[QuatTrack]
  scale_tracks : Array[Vec3Track]
}

///|
/// Sampled finite pose at an explicit rational sample clock.
#derive(Eq, @debug.Debug)
pub(all) struct Pose {
  clip_id : String
  sample_time : RationalClock
  local_trs : Array[Trs]
}

///|
/// Declared guarded transition between two animation graph states (`SWB4-004`).
#derive(Eq, @debug.Debug)
pub(all) struct TransitionRule {
  from_state : String
  to_state : String
  guard_name : String
  duration : RationalClock
}

///|
/// In-flight blend trajectory pinned by explicit rational start clock and duration (`SWB4-004`).
#derive(Eq, @debug.Debug)
pub(all) struct ActiveTransition {
  from_state : String
  to_state : String
  guard_name : String
  start_time : RationalClock
  duration : RationalClock
}

///|
/// Declared skin binding mapping joint slots to scene nodes and inverse bind matrices (`SWB4-005`).
#derive(Eq, @debug.Debug)
pub(all) struct SkinBinding {
  skin_id : String
  joint_node_indices : Array[Int]
  inverse_bind_matrices : Array[Mat4]
}

///|
/// Evaluated joint palette in exact declared joint order with deterministic packed f32 span (`SWB4-005`).
#derive(Eq, @debug.Debug)
pub(all) struct SkinPalette {
  skin_id : String
  joint_count : Int
  matrices : Array[Mat4]
  packed_f32 : FixedArray[Float]
}

///|
/// Validates an explicit `RationalClock` sample time (`SWB4-006`).
pub fn validate_sample_time(
  clock : RationalClock,
) -> Result[Unit, AnimationError] {
  if clock.den <= 0L {
    return Err(InvalidClockDenominator(clock.den))
  }
  if clock.num < 0L {
    return Err(NegativeSampleTime(clock.num, clock.den))
  }
  Ok(())
}

///|
/// Validates a floating-point sample timestamp, rejecting NaN, Inf, `-Inf`, and negatives (`SWB4-006`).
pub fn validate_sample_time_f64(t : Double) -> Result[Unit, AnimationError] {
  if !double_is_finite(t) {
    return Err(NonFiniteSampleTime)
  }
  if t < 0.0 {
    return Err(NegativeSampleTime(-1L, 1L))
  }
  Ok(())
}

///|
fn validate_key_times(
  times : Array[RationalClock],
  label : String,
) -> Result[Unit, AnimationError] {
  let n = times.length()
  if n == 0 {
    return Err(EmptyTrack(label))
  }
  for i = 0; i < n; i = i + 1 {
    match validate_sample_time(times[i]) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
    if i > 0 && RationalClock::compare(times[i - 1], times[i]) >= 0 {
      return Err(NonMonotonicKeyTimes(label))
    }
  }
  Ok(())
}

///|
fn validate_vec3_track(
  track : Vec3Track,
  node_count : Int,
  label : String,
) -> Result[Unit, AnimationError] {
  if track.node_idx < 0 || track.node_idx >= node_count {
    return Err(NonFiniteTransform(label + ": node_idx out of bounds"))
  }
  match validate_key_times(track.times, label) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let n = track.times.length()
  match track.mode {
    Step | Linear =>
      if track.values.length() != n {
        return Err(
          InvalidCubicSplineValues(label + ": value count != key count"),
        )
      }
    CubicSpline =>
      if track.values.length() != n * 3 {
        return Err(
          InvalidCubicSplineValues(label + ": cubic spline requires 3 * keys"),
        )
      }
  }
  for v in track.values {
    if !v.is_finite() {
      return Err(NonFiniteTransform(label))
    }
  }
  Ok(())
}

///|
fn validate_quat_track(
  track : QuatTrack,
  node_count : Int,
  label : String,
) -> Result[Unit, AnimationError] {
  if track.node_idx < 0 || track.node_idx >= node_count {
    return Err(NonFiniteTransform(label + ": node_idx out of bounds"))
  }
  match validate_key_times(track.times, label) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let n = track.times.length()
  match track.mode {
    Step | Linear => {
      if track.values.length() != n {
        return Err(
          InvalidCubicSplineValues(label + ": value count != key count"),
        )
      }
      for q in track.values {
        if !q.is_finite() {
          return Err(NonFiniteTransform(label))
        }
        let n2 = q.norm_sq()
        if !double_is_finite(n2) || n2 <= 1.0e-16 {
          return Err(ZeroQuaternion(label))
        }
      }
    }
    CubicSpline => {
      if track.values.length() != n * 3 {
        return Err(
          InvalidCubicSplineValues(label + ": cubic spline requires 3 * keys"),
        )
      }
      for i = 0; i < track.values.length(); i = i + 1 {
        let q = track.values[i]
        if !q.is_finite() {
          return Err(NonFiniteTransform(label))
        }
        // Keyframe value entries sit at indices 3*k + 1 and must have non-zero norm.
        if i % 3 == 1 {
          let n2 = q.norm_sq()
          if !double_is_finite(n2) || n2 <= 1.0e-16 {
            return Err(ZeroQuaternion(label))
          }
        }
      }
    }
  }
  Ok(())
}

///|
/// Validates an `AnimationClip` against `node_count` (`SWB4-006`).
pub fn validate_clip(
  clip : AnimationClip,
  node_count : Int,
) -> Result[Unit, AnimationError] {
  match validate_sample_time(clip.duration) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  for t in clip.translation_tracks {
    match validate_vec3_track(t, node_count, clip.clip_id + ".translation") {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
  }
  for t in clip.rotation_tracks {
    match validate_quat_track(t, node_count, clip.clip_id + ".rotation") {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
  }
  for t in clip.scale_tracks {
    match validate_vec3_track(t, node_count, clip.clip_id + ".scale") {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
  }
  Ok(())
}

///|
fn find_segment_index(
  times : Array[RationalClock],
  sample_time : RationalClock,
) -> Int {
  let n = times.length()
  let mut k = 0
  while k + 1 < n - 1 && RationalClock::compare(times[k + 1], sample_time) <= 0 {
    k = k + 1
  }
  k
}

///|
fn eval_vec3_track(
  track : Vec3Track,
  sample_time : RationalClock,
) -> Result[Vec3, AnimationError] {
  let n = track.times.length()
  if RationalClock::compare(sample_time, track.times[0]) <= 0 {
    let v = match track.mode {
      CubicSpline => track.values[1]
      Step | Linear => track.values[0]
    }
    return Ok(v)
  }
  if RationalClock::compare(sample_time, track.times[n - 1]) >= 0 {
    let v = match track.mode {
      CubicSpline => track.values[(n - 1) * 3 + 1]
      Step | Linear => track.values[n - 1]
    }
    return Ok(v)
  }
  let k = find_segment_index(track.times, sample_time)
  let t0_clk = track.times[k]
  let t1_clk = track.times[k + 1]
  if RationalClock::compare(sample_time, t0_clk) == 0 {
    let v = match track.mode {
      CubicSpline => track.values[k * 3 + 1]
      Step | Linear => track.values[k]
    }
    return Ok(v)
  }
  match track.mode {
    Step => Ok(track.values[k])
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
      let out = track.values[k].lerp(track.values[k + 1], s)
      if !out.is_finite() {
        return Err(NonFiniteTransform("linear vec3 interpolation overflow"))
      }
      Ok(out)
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
      let an = track.values[(k + 1) * 3 + 0]
      let vn = track.values[(k + 1) * 3 + 1]
      let out : Vec3 = {
        x: h00 * vk.x + h10 * bk.x + h01 * vn.x + h11 * an.x,
        y: h00 * vk.y + h10 * bk.y + h01 * vn.y + h11 * an.y,
        z: h00 * vk.z + h10 * bk.z + h01 * vn.z + h11 * an.z,
      }
      if !out.is_finite() {
        return Err(NonFiniteTransform("cubicspline vec3 interpolation overflow"))
      }
      Ok(out)
    }
  }
}

///|
fn eval_quat_track(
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
      None => Err(ZeroQuaternion("quat track start"))
    }
  }
  if RationalClock::compare(sample_time, track.times[n - 1]) >= 0 {
    let raw = match track.mode {
      CubicSpline => track.values[(n - 1) * 3 + 1]
      Step | Linear => track.values[n - 1]
    }
    return match raw.normalize() {
      Some(q) => Ok(q)
      None => Err(ZeroQuaternion("quat track end"))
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
      None => Err(ZeroQuaternion("quat track key"))
    }
  }
  match track.mode {
    Step =>
      match track.values[k].normalize() {
        Some(q) => Ok(q)
        None => Err(ZeroQuaternion("quat step key"))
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
      match Quat::slerp(track.values[k], track.values[k + 1], s) {
        Some(q) => Ok(q)
        None => Err(ZeroQuaternion("quat slerp degenerate"))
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
      let an = track.values[(k + 1) * 3 + 0]
      let vn = track.values[(k + 1) * 3 + 1]
      let raw : Quat = {
        x: h00 * vk.x + h10 * bk.x + h01 * vn.x + h11 * an.x,
        y: h00 * vk.y + h10 * bk.y + h01 * vn.y + h11 * an.y,
        z: h00 * vk.z + h10 * bk.z + h01 * vn.z + h11 * an.z,
        w: h00 * vk.w + h10 * bk.w + h01 * vn.w + h11 * an.w,
      }
      match raw.normalize() {
        Some(q) => Ok(q)
        None => Err(ZeroQuaternion("quat cubicspline degenerate"))
      }
    }
  }
}

///|
/// Samples `clip` at explicit rational time `sample_time` starting from `rest_trs`
/// (`SWB4-003`, `SWB4-006`). Refuses invalid timestamps, non-finite inputs, or
/// zero-length quaternions without publishing a pose.
pub fn sample_clip(
  clip : AnimationClip,
  rest_trs : Array[Trs],
  sample_time : RationalClock,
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
  for t in clip.translation_tracks {
    let v = match eval_vec3_track(t, sample_time) {
      Ok(val) => val
      Err(e) => return Err(e)
    }
    let cur = out_trs[t.node_idx]
    out_trs[t.node_idx] = { ..cur, translation: v }
  }
  for t in clip.rotation_tracks {
    let q = match eval_quat_track(t, sample_time) {
      Ok(val) => val
      Err(e) => return Err(e)
    }
    let cur = out_trs[t.node_idx]
    out_trs[t.node_idx] = { ..cur, rotation: q }
  }
  for t in clip.scale_tracks {
    let v = match eval_vec3_track(t, sample_time) {
      Ok(val) => val
      Err(e) => return Err(e)
    }
    let cur = out_trs[t.node_idx]
    out_trs[t.node_idx] = { ..cur, scale: v }
  }
  for i = 0; i < n; i = i + 1 {
    if !v4_trs_valid(out_trs[i]) {
      return Err(NonFiniteTransform("sampled pose[" + i.to_string() + "]"))
    }
  }
  Ok({ clip_id: clip.clip_id, sample_time, local_trs: out_trs })
}

///|
/// Samples `clip` at a floating-point timestamp converted to microsecond rational clock,
/// explicitly refusing NaN, Inf, `-Inf`, and negative seconds (`SWB4-006`).
pub fn sample_clip_at_seconds(
  clip : AnimationClip,
  rest_trs : Array[Trs],
  seconds : Double,
) -> Result[Pose, AnimationError] {
  match validate_sample_time_f64(seconds) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if seconds > 1.0e9 {
    return Err(NonFiniteSampleTime)
  }
  let micros = (seconds * 1000000.0 + 0.5).to_int64()
  sample_clip(clip, rest_trs, RationalClock::new(micros, 1000000L))
}

///|
/// Blends two validated poses at normalized factor `alpha` in `[0.0, 1.0]`
/// using linear translation/scale and shortest-arc normalized quaternion `slerp`.
pub fn blend_poses(
  src : Pose,
  dst : Pose,
  alpha : Double,
  blend_clip_id : String,
  sample_time : RationalClock,
) -> Result[Pose, AnimationError] {
  if !double_is_finite(alpha) || alpha < 0.0 || alpha > 1.0 {
    return Err(NonFiniteSampleTime)
  }
  match validate_sample_time(sample_time) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if src.local_trs.length() != dst.local_trs.length() {
    return Err(NonFiniteTransform("pose node count mismatch"))
  }
  let n = src.local_trs.length()
  let blended : Array[Trs] = []
  for i = 0; i < n; i = i + 1 {
    let a = src.local_trs[i]
    let b = dst.local_trs[i]
    let t = a.translation.lerp(b.translation, alpha)
    let r = match Quat::slerp(a.rotation, b.rotation, alpha) {
      Some(q) => q
      None => return Err(ZeroQuaternion("blend_poses[" + i.to_string() + "]"))
    }
    let s = a.scale.lerp(b.scale, alpha)
    let trs : Trs = { translation: t, rotation: r, scale: s }
    if !v4_trs_valid(trs) {
      return Err(NonFiniteTransform("blend_poses[" + i.to_string() + "]"))
    }
    blended.push(trs)
  }
  Ok({ clip_id: blend_clip_id, sample_time, local_trs: blended })
}

///|
/// Guarded animation state machine producing explicit clock-indexed blend
/// trajectories (`SWB4-004`). Rejects unconfigured or unguarded jumps.
pub struct AnimationGraph {
  priv clips : Map[String, AnimationClip]
  priv transitions : Array[TransitionRule]
  priv rest_trs : Array[Trs]
  priv mut active_state : String
  priv mut active_transition : ActiveTransition?
}

///|
pub fn AnimationGraph::new(
  initial_state : String,
  clips : Map[String, AnimationClip],
  transitions : Array[TransitionRule],
  rest_trs : Array[Trs],
) -> Result[AnimationGraph, AnimationError] {
  match clips.get(initial_state) {
    None => return Err(UnknownState(initial_state))
    Some(_) => ()
  }
  let n = rest_trs.length()
  for i = 0; i < n; i = i + 1 {
    if !v4_trs_valid(rest_trs[i]) {
      return Err(NonFiniteTransform("graph rest_trs[" + i.to_string() + "]"))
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
    transitions: rules_copy,
    rest_trs: copy_trs_array(rest_trs),
    active_state: initial_state,
    active_transition: None,
  })
}

///|
pub fn AnimationGraph::active_state(self : AnimationGraph) -> String {
  self.active_state
}

///|
pub fn AnimationGraph::active_transition(
  self : AnimationGraph,
) -> ActiveTransition? {
  self.active_transition
}

///|
/// Explicitly requests a transition into `target_state` at sample clock `now`.
/// Refuses unconfigured or guard-false transitions leaving active state intact (`SWB4-004`).
pub fn AnimationGraph::request_transition(
  self : AnimationGraph,
  target_state : String,
  guards : Map[String, Bool],
  now : RationalClock,
) -> Result[Unit, AnimationError] {
  match validate_sample_time(now) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let mut matched : TransitionRule? = None
  for rule in self.transitions {
    if rule.from_state == self.active_state && rule.to_state == target_state {
      matched = Some(rule)
      break
    }
  }
  let rule = match matched {
    Some(r) => r
    None =>
      return Err(
        UnguardedTransition(from_state=self.active_state, to_state=target_state),
      )
  }
  let guard_val = match guards.get(rule.guard_name) {
    Some(b) => b
    None => false
  }
  if !v4_transition_guard_admissible(
      self.active_state,
      rule.from_state,
      guard_val,
      rule.duration,
    ) {
    return Err(
      UnguardedTransition(from_state=self.active_state, to_state=target_state),
    )
  }
  self.active_transition = Some({
    from_state: rule.from_state,
    to_state: rule.to_state,
    guard_name: rule.guard_name,
    start_time: now,
    duration: rule.duration,
  })
  Ok(())
}

///|
/// Advances the animation graph at explicit sample clock `now` with current guard values (`SWB4-004`).
/// Initiates a declared transition only when its guard evaluates to `true`, and returns
/// the exact blended pose along the configured trajectory.
pub fn AnimationGraph::evaluate(
  self : AnimationGraph,
  guards : Map[String, Bool],
  now : RationalClock,
) -> Result[Pose, AnimationError] {
  match validate_sample_time(now) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  // If idle (no in-flight transition), check declared outgoing transitions in order.
  if self.active_transition is None {
    for rule in self.transitions {
      if rule.from_state == self.active_state {
        let g = match guards.get(rule.guard_name) {
          Some(b) => b
          None => false
        }
        if v4_transition_guard_admissible(
            self.active_state,
            rule.from_state,
            g,
            rule.duration,
          ) {
          self.active_transition = Some({
            from_state: rule.from_state,
            to_state: rule.to_state,
            guard_name: rule.guard_name,
            start_time: now,
            duration: rule.duration,
          })
          break
        }
      }
    }
  }
  match self.active_transition {
    None => {
      let clip = match self.clips.get(self.active_state) {
        Some(c) => c
        None => return Err(UnknownClip(self.active_state))
      }
      sample_clip(clip, self.rest_trs, now)
    }
    Some(tr) => {
      if RationalClock::compare(now, tr.start_time) < 0 {
        return Err(NegativeSampleTime(now.num, now.den))
      }
      let end_time = RationalClock::add(tr.start_time, tr.duration)
      let from_clip = match self.clips.get(tr.from_state) {
        Some(c) => c
        None => return Err(UnknownClip(tr.from_state))
      }
      let to_clip = match self.clips.get(tr.to_state) {
        Some(c) => c
        None => return Err(UnknownClip(tr.to_state))
      }
      if RationalClock::compare(now, tr.start_time) == 0 {
        return sample_clip(from_clip, self.rest_trs, now)
      }
      if RationalClock::compare(now, end_time) >= 0 {
        self.active_state = tr.to_state
        self.active_transition = None
        return sample_clip(to_clip, self.rest_trs, now)
      }
      let elapsed = now.to_seconds() - tr.start_time.to_seconds()
      let dur = tr.duration.to_seconds()
      let raw_alpha = elapsed / dur
      let alpha = if raw_alpha < 0.0 {
        0.0
      } else if raw_alpha > 1.0 {
        1.0
      } else {
        raw_alpha
      }
      let src_pose = match sample_clip(from_clip, self.rest_trs, now) {
        Ok(p) => p
        Err(e) => return Err(e)
      }
      let dst_pose = match sample_clip(to_clip, self.rest_trs, now) {
        Ok(p) => p
        Err(e) => return Err(e)
      }
      blend_poses(
        src_pose,
        dst_pose,
        alpha,
        tr.from_state + "->" + tr.to_state,
        now,
      )
    }
  }
}

///|
/// Audits whether a state transition `prev_state -> next_state` was legally permitted
/// by declared rules and current guard values (`SWB4-004` negative-control verifier).
pub fn audit_animation_transition(
  prev_state : String,
  next_state : String,
  transitions : Array[TransitionRule],
  guards : Map[String, Bool],
) -> Result[Unit, AnimationError] {
  if prev_state == next_state {
    return Ok(())
  }
  for rule in transitions {
    if rule.from_state == prev_state && rule.to_state == next_state {
      let g = match guards.get(rule.guard_name) {
        Some(b) => b
        None => false
      }
      if v4_transition_guard_admissible(
          prev_state,
          rule.from_state,
          g,
          rule.duration,
        ) {
        return Ok(())
      }
    }
  }
  Err(UnguardedTransition(from_state=prev_state, to_state=next_state))
}

///|
/// Evaluates the joint skinning palette in exact declared joint order (`SWB4-005`):
/// `palette[j] = world_matrices[skin.joint_node_indices[j]] * skin.inverse_bind_matrices[j]`.
pub fn evaluate_skinning_palette(
  world_matrices : Array[Mat4],
  skin : SkinBinding,
) -> Result[SkinPalette, AnimationError] {
  let jc = skin.joint_node_indices.length()
  if jc != skin.inverse_bind_matrices.length() || jc == 0 {
    return Err(
      InverseBindCountMismatch(
        joints=jc,
        inv_binds=skin.inverse_bind_matrices.length(),
      ),
    )
  }
  let node_count = world_matrices.length()
  if !v4_skin_joints_valid(
      skin.joint_node_indices,
      skin.inverse_bind_matrices.length(),
      node_count,
    ) {
    for j = 0; j < jc; j = j + 1 {
      let idx = skin.joint_node_indices[j]
      if idx < 0 || idx >= node_count {
        return Err(InvalidSkinJoint(joint_slot=j, node_idx=idx))
      }
    }
    return Err(InvalidSkinJoint(joint_slot=0, node_idx=-1))
  }
  let matrices : Array[Mat4] = []
  let packed : FixedArray[Float] = FixedArray::make(jc * 16, (0.0 : Float))
  for j = 0; j < jc; j = j + 1 {
    let node_idx = skin.joint_node_indices[j]
    let world_m = world_matrices[node_idx]
    let inv_bind = skin.inverse_bind_matrices[j]
    if !v4_mat4_finite(world_m) {
      return Err(NonFiniteTransform("skin world[" + node_idx.to_string() + "]"))
    }
    if !v4_mat4_finite(inv_bind) {
      return Err(NonFiniteInverseBind(joint_slot=j))
    }
    let joint_m = Mat4::mul(world_m, inv_bind)
    if !v4_mat4_finite(joint_m) {
      return Err(NonFiniteTransform("skin palette[" + j.to_string() + "]"))
    }
    matrices.push(joint_m)
    joint_m.write_f32_into(packed, j * 16)
  }
  Ok({ skin_id: skin.skin_id, joint_count: jc, matrices, packed_f32: packed })
}

///|
/// Applies core 4-influence linear blend skinning to a vertex position (`SWB4-005`).
pub fn skin_vertex(
  position : Vec3,
  joint_slots : (Int, Int, Int, Int),
  weights : (Double, Double, Double, Double),
  palette : SkinPalette,
) -> Result[Vec3, AnimationError] {
  if !position.is_finite() {
    return Err(NonFiniteTransform("skin_vertex position"))
  }
  let (j0, j1, j2, j3) = joint_slots
  let (w0, w1, w2, w3) = weights
  if !double_is_finite(w0) ||
    !double_is_finite(w1) ||
    !double_is_finite(w2) ||
    !double_is_finite(w3) {
    return Err(NonFiniteTransform("skin_vertex weights"))
  }
  let slots = [j0, j1, j2, j3]
  let ws = [w0, w1, w2, w3]
  let mut rx = 0.0
  let mut ry = 0.0
  let mut rz = 0.0
  for k = 0; k < 4; k = k + 1 {
    let w = ws[k]
    if w == 0.0 {
      continue
    }
    let slot = slots[k]
    if slot < 0 || slot >= palette.joint_count {
      return Err(InvalidSkinJoint(joint_slot=slot, node_idx=-1))
    }
    let tp = palette.matrices[slot].transform_point(position)
    rx = rx + tp.x * w
    ry = ry + tp.y * w
    rz = rz + tp.z * w
  }
  let out = Vec3::new(rx, ry, rz)
  if !out.is_finite() {
    return Err(NonFiniteTransform("skin_vertex output"))
  }
  Ok(out)
}
