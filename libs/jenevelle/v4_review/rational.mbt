///|
/// Exact reduced rational frame clocks, renderer-boundary rounding records,
/// pinned sample request validation, and Blender <-> browser capture comparison
/// (`SWB4-121`, `SWB4-127`).

///|
fn gcd_i64(a : Int64, b : Int64) -> Int64 {
  let mut x = if a < 0L { -a } else { a }
  let mut y = if b < 0L { -b } else { b }
  while y != 0L {
    let r = x % y
    x = y
    y = r
  }
  if x == 0L {
    1L
  } else {
    x
  }
}

///|
/// Construct a canonical reduced `RationalTime` (`den > 0`, `gcd(|num|, den) == 1`).
/// Refuses non-positive denominators and 32-bit overflow.
pub fn RationalTime::new(num : Int, den : Int) -> Result[RationalTime, ReviewError] {
  if den <= 0 {
    return Err(InvalidDenominator(den))
  }
  if num == 0 {
    return Ok({ num: 0, den: 1 })
  }
  let n64 = num.to_int64()
  let d64 = den.to_int64()
  let g = gcd_i64(n64, d64)
  let rn = n64 / g
  let rd = d64 / g
  if rn < int32_min_i64 || rn > int32_max_i64 || rd <= 0L || rd > int32_max_i64 {
    return Err(ArithmeticOverflow("rational-time-reduce"))
  }
  Ok({ num: rn.to_int(), den: rd.to_int() })
}

///|
pub fn RationalTime::zero() -> RationalTime {
  { num: 0, den: 1 }
}

///|
/// Exact ordering on rational times without floating-point rounding.
pub fn RationalTime::compare_exact(self : RationalTime, other : RationalTime) -> Int {
  let lhs = self.num.to_int64() * other.den.to_int64()
  let rhs = other.num.to_int64() * self.den.to_int64()
  if lhs < rhs {
    -1
  } else if lhs > rhs {
    1
  } else {
    0
  }
}

///|
/// Exact canonical string representation `num/den`.
pub fn RationalTime::to_canonical_string(self : RationalTime) -> String {
  "\{self.num}/\{self.den}"
}

///|
/// Exact seconds as `Double`, invoked only for renderer boundary conversion or display.
pub fn RationalTime::to_seconds_f64(self : RationalTime) -> Double {
  self.num.to_double() / self.den.to_double()
}

///|
/// Exact rational subtraction `self - other` in seconds as `Double` (used for finite-difference dt).
pub fn RationalTime::delta_seconds_f64(
  self : RationalTime,
  other : RationalTime,
) -> Double {
  let num = self.num.to_int64() * other.den.to_int64() -
    other.num.to_int64() * self.den.to_int64()
  let den = self.den.to_int64() * other.den.to_int64()
  num.to_double() / den.to_double()
}

///|
/// Construct a canonical reduced positive `RationalRate` (`num > 0`, `den > 0`).
pub fn RationalRate::new(num : Int, den : Int) -> Result[RationalRate, ReviewError] {
  if num <= 0 {
    return Err(InvalidNumerator(num))
  }
  if den <= 0 {
    return Err(InvalidDenominator(den))
  }
  let n64 = num.to_int64()
  let d64 = den.to_int64()
  let g = gcd_i64(n64, d64)
  let rn = n64 / g
  let rd = d64 / g
  if rn <= 0L || rn > int32_max_i64 || rd <= 0L || rd > int32_max_i64 {
    return Err(ArithmeticOverflow("rational-rate-reduce"))
  }
  Ok({ num: rn.to_int(), den: rd.to_int() })
}

///|
pub fn RationalRate::canonical_eq(self : RationalRate, other : RationalRate) -> Bool {
  v4_rational_rate_valid(self.num, self.den) &&
  v4_rational_rate_valid(other.num, other.den) &&
  v4_rational_time_equal(self.num, self.den, other.num, other.den)
}

///|
pub fn RationalRate::to_canonical_string(self : RationalRate) -> String {
  "\{self.num}/\{self.den}"
}

///|
pub fn RationalRate::frame_duration_seconds(self : RationalRate) -> Double {
  self.den.to_double() / self.num.to_double()
}

///|
/// Exact rational time `frame_index / rate = (frame_index * rate.den) / rate.num`.
/// Refuses negative frames, invalid rates, and 32-bit numerator/denominator overflow.
pub fn frame_time(
  frame_index : Int,
  rate : RationalRate,
) -> Result[RationalTime, ReviewError] {
  if frame_index < 0 {
    return Err(NegativeFrameIndex(frame_index))
  }
  if rate.num <= 0 {
    return Err(InvalidNumerator(rate.num))
  }
  if rate.den <= 0 {
    return Err(InvalidDenominator(rate.den))
  }
  let raw_num = frame_index.to_int64() * rate.den.to_int64()
  let raw_den = rate.num.to_int64()
  if raw_num < 0L || raw_num > int32_max_i64 {
    return Err(ArithmeticOverflow("frame_index*rate_den"))
  }
  let g = gcd_i64(raw_num, raw_den)
  let rn = raw_num / g
  let rd = raw_den / g
  if rn < 0L || rn > int32_max_i64 || rd <= 0L || rd > int32_max_i64 {
    return Err(ArithmeticOverflow("frame_time_reduce"))
  }
  Ok({ num: rn.to_int(), den: rd.to_int() })
}

///|
/// Recorded numeric conversion performed strictly at the renderer boundary (`SWB4-121`).
#derive(Eq, Debug)
pub(all) struct RendererTimeConversion {
  exact_time : RationalTime
  seconds_f64 : Double
  milliseconds_rounded : Int64
  rounding_mode : String
}

///|
/// Convert exact rational time to floating-point/rounded ms at the renderer boundary.
pub fn record_renderer_conversion(t : RationalTime) -> RendererTimeConversion {
  let secs = t.to_seconds_f64()
  let ms = (secs * 1000.0).round().to_int64()
  {
    exact_time: t,
    seconds_f64: secs,
    milliseconds_rounded: ms,
    rounding_mode: "round-half-up-renderer-boundary",
  }
}

///|
/// Pinned capture request for one frame (`SWB4-121`, `SWB4-127`).
#derive(Eq, Debug)
pub(all) struct SampleRequest {
  scene_revision : String
  artifact_digest : String
  clip_id : String
  frame_index : Int
  frame_count : Int
  rate : RationalRate
  clock_mode : ClockMode
  source : CaptureSource
}

///|
/// Canonical cross-renderer equivalence key (`SWB4-121`):
/// `(scene_revision, artifact_digest, clip_id, frame_index, rate_num, rate_den, exact_time)`.
#derive(Eq, Debug)
pub(all) struct FrameCaptureKey {
  scene_revision : String
  artifact_digest : String
  clip_id : String
  frame_index : Int
  rate_num : Int
  rate_den : Int
  exact_time : RationalTime
}

///|
/// Captured frame artifact emitted by Blender or WebBrowser (`SWB4-121`).
#derive(Eq, Debug)
pub(all) struct CapturedFrame {
  key : FrameCaptureKey
  source : CaptureSource
  clock_mode : ClockMode
  capture_digest : String
  renderer_time : RendererTimeConversion
  pose : PoseSample
}

///|
/// Result of comparing a Blender frame against a WebBrowser frame (`SWB4-121`).
#derive(Eq, Debug)
pub(all) struct CapturePairComparison {
  key : FrameCaptureKey
  blender_capture_digest : String
  browser_capture_digest : String
  max_joint_delta_m : Double
  tolerance_m : Double
  verdict : Verdict
}

///|
/// Validate a pinned capture sample request before any render or publication starts
/// (`SWB4-121`, `SWB4-127`).
pub fn validate_sample_request(
  req : SampleRequest,
) -> Result[FrameCaptureKey, ReviewError] {
  match req.clock_mode {
    WallClock => return Err(WallClockNotPinned)
    PinnedRational => ()
  }
  if req.scene_revision == "" {
    return Err(EmptyEvidenceDigest("scene_revision"))
  }
  if req.artifact_digest == "" {
    return Err(EmptyEvidenceDigest("artifact_digest"))
  }
  if req.clip_id == "" {
    return Err(EmptyEvidenceDigest("clip_id"))
  }
  if req.frame_index < 0 {
    return Err(NegativeFrameIndex(req.frame_index))
  }
  if req.frame_count <= 0 || req.frame_index >= req.frame_count {
    return Err(FrameOutOfRange(req.frame_index, req.frame_count))
  }
  let reduced_rate = match RationalRate::new(req.rate.num, req.rate.den) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  if !v4_rational_valid(
    req.frame_index,
    req.frame_count,
    reduced_rate.num,
    reduced_rate.den,
  ) {
    return Err(ArithmeticOverflow("v4_rational_valid"))
  }
  let exact_time = match frame_time(req.frame_index, reduced_rate) {
    Ok(t) => t
    Err(e) => return Err(e)
  }
  Ok({
    scene_revision: req.scene_revision,
    artifact_digest: req.artifact_digest,
    clip_id: req.clip_id,
    frame_index: req.frame_index,
    rate_num: reduced_rate.num,
    rate_den: reduced_rate.den,
    exact_time,
  })
}

///|
/// Emit a deterministic captured frame for a validated pinned sample request.
pub fn capture_frame(
  req : SampleRequest,
  pose : PoseSample,
  capture_digest : String,
) -> Result[CapturedFrame, ReviewError] {
  if capture_digest == "" {
    return Err(EmptyEvidenceDigest("capture_digest"))
  }
  let key = match validate_sample_request(req) {
    Ok(k) => k
    Err(e) => return Err(e)
  }
  if pose.frame_index != key.frame_index {
    return Err(ClockDriftDetected(key.frame_index, pose.frame_index))
  }
  if !v4_rational_time_equal(
    pose.sample_time.num,
    pose.sample_time.den,
    key.exact_time.num,
    key.exact_time.den,
  ) {
    return Err(TimestampOutOfInterval(pose.frame_index))
  }
  let renderer_time = record_renderer_conversion(key.exact_time)
  Ok({
    key,
    source: req.source,
    clock_mode: req.clock_mode,
    capture_digest,
    renderer_time,
    pose,
  })
}

///|
/// Exact Blender <-> browser frame key equivalence predicate (`SWB4-121`).
pub fn capture_keys_equivalent(
  a : FrameCaptureKey,
  b : FrameCaptureKey,
) -> Bool {
  a.scene_revision == b.scene_revision &&
  a.artifact_digest == b.artifact_digest &&
  a.clip_id == b.clip_id &&
  a.frame_index == b.frame_index &&
  a.rate_num == b.rate_num &&
  a.rate_den == b.rate_den &&
  v4_rational_time_equal(
    a.exact_time.num,
    a.exact_time.den,
    b.exact_time.num,
    b.exact_time.den,
  )
}

///|
fn vec3_distance(a : Vec3, b : Vec3) -> Double {
  let dx = a.x - b.x
  let dy = a.y - b.y
  let dz = a.z - b.z
  (dx * dx + dy * dy + dz * dz).sqrt()
}

///|
/// Compare a Blender capture against a WebBrowser capture at the same pinned sample key
/// (`SWB4-121`). Detects wall-clock mode, frame drift, mismatched identity, joint mismatch,
/// and pose drift exceeding `pose_tolerance_m`.
pub fn compare_source_captures(
  blender : CapturedFrame,
  web : CapturedFrame,
  pose_tolerance_m : Double,
) -> Result[CapturePairComparison, ReviewError] {
  if blender.source != Blender {
    return Err(InvalidSourcePair("left-source-must-be-blender"))
  }
  if web.source != WebBrowser {
    return Err(InvalidSourcePair("right-source-must-be-web-browser"))
  }
  if blender.clock_mode != PinnedRational || web.clock_mode != PinnedRational {
    return Err(WallClockNotPinned)
  }
  if blender.key.scene_revision != web.key.scene_revision {
    return Err(
      StaleSceneRevision(blender.key.scene_revision, web.key.scene_revision),
    )
  }
  if blender.key.artifact_digest != web.key.artifact_digest {
    return Err(
      StaleArtifactDigest(blender.key.artifact_digest, web.key.artifact_digest),
    )
  }
  if blender.key.clip_id != web.key.clip_id {
    return Err(StaleClipId(blender.key.clip_id, web.key.clip_id))
  }
  if blender.key.frame_index != web.key.frame_index {
    return Err(
      ClockDriftDetected(blender.key.frame_index, web.key.frame_index),
    )
  }
  if !capture_keys_equivalent(blender.key, web.key) {
    return Err(
      StaleSampleClock(
        "\{blender.key.rate_num}/\{blender.key.rate_den}",
        "\{web.key.rate_num}/\{web.key.rate_den}",
      ),
    )
  }
  let n_b = blender.pose.joints.length()
  let n_w = web.pose.joints.length()
  if n_b != n_w {
    return Err(MismatchedJointCount(blender.key.frame_index, n_b, n_w))
  }
  let mut max_delta = vec3_distance(
    blender.pose.root_position,
    web.pose.root_position,
  )
  for i = 0; i < n_b; i = i + 1 {
    let d = vec3_distance(
      blender.pose.joints[i].position,
      web.pose.joints[i].position,
    )
    if d > max_delta {
      max_delta = d
    }
  }
  if max_delta > pose_tolerance_m {
    return Err(
      PoseDriftDetected(
        blender.key.frame_index,
        "max_delta=\{max_delta},tol=\{pose_tolerance_m}",
      ),
    )
  }
  Ok({
    key: blender.key,
    blender_capture_digest: blender.capture_digest,
    browser_capture_digest: web.capture_digest,
    max_joint_delta_m: max_delta,
    tolerance_m: pose_tolerance_m,
    verdict: Passed,
  })
}

///|
/// Negative-control helper (`SWB4-121`): simulates a browser capture driven by
/// wall-clock scheduling with a delay `delay_ms`, causing frame/pose drift.
/// Even if the caller stamps `clock_mode = PinnedRational` falsely, the drifted
/// frame index or pose causes `compare_source_captures` to detect the drift.
pub fn simulate_wall_clock_capture(
  ctx : ReviewContext,
  clip_poses : Array[PoseSample],
  requested_frame : Int,
  delay_ms : Int,
  capture_digest : String,
  claim_pinned : Bool,
) -> CapturedFrame {
  let frame_ms = (ctx.rate.frame_duration_seconds() * 1000.0).round().to_int()
  let safe_frame_ms = if frame_ms <= 0 { 1 } else { frame_ms }
  let frame_shift = if delay_ms <= 0 { 0 } else { (delay_ms + safe_frame_ms - 1) / safe_frame_ms }
  let total = clip_poses.length()
  let drifted_idx = if total == 0 {
    requested_frame
  } else {
    let raw = requested_frame + frame_shift
    if raw >= total {
      total - 1
    } else if raw < 0 {
      0
    } else {
      raw
    }
  }
  let drifted_pose = clip_poses[drifted_idx]
  let key_time = match frame_time(requested_frame, ctx.rate) {
    Ok(t) => t
    Err(_) => RationalTime::zero()
  }
  let reported_frame = if claim_pinned { requested_frame } else { drifted_idx }
  let reported_time = if claim_pinned {
    key_time
  } else {
    drifted_pose.sample_time
  }
  let key : FrameCaptureKey = {
    scene_revision: ctx.scene_revision,
    artifact_digest: ctx.artifact_digest,
    clip_id: ctx.clip_id,
    frame_index: reported_frame,
    rate_num: ctx.rate.num,
    rate_den: ctx.rate.den,
    exact_time: reported_time,
  }
  {
    key,
    source: WebBrowser,
    clock_mode: if claim_pinned { PinnedRational } else { WallClock },
    capture_digest,
    renderer_time: record_renderer_conversion(reported_time),
    pose: drifted_pose,
  }
}
