///|
/// Core value types, Phase 0 benchmark profile contract constants, typed refusal
/// errors, deterministic IEEE-754 arithmetic utilities, and canonical buffer
/// comparators for `hoskinson/jenevelle/v4_scene` (`SWB4-001`..`SWB4-009`).

///|
/// Frozen Phase 0 decision digest consumed by Wave A (`libs/jenevelle/v4_bench/phase0-decision.json`).
pub const PHASE0_DECISION_SHA256 : String = "002fcbb7a6a942644bab3e6c55af0fc9fd4d47d9585aea5f4e43e48f9caef910"

///|
/// Phase 0 selected execution target for hierarchy, skinning, voxel meshing, and particles.
pub const PHASE0_SELECTED_BACKEND : String = "moonbit_wasm_gc"

///|
/// Phase 0 byte producer contract for GPU-bound packed spans.
pub const PHASE0_BYTE_PRODUCER : String = "wasm_gc_exported_linear_memory_slab"

///|
/// Phase 0 canonical float32 comparator absolute tolerance (`abs_tol = 1e-4`).
pub const PHASE0_F32_ABS_TOL : Double = 0.0001

///|
/// Phase 0 advisory ULP ceiling for float32 cross-backend comparisons.
pub const PHASE0_MAX_ULP_ADVISORY : Int = 64

///|
/// Phase 0 voxel mesher comparator requires exact `UInt32` equality (`abs_tol = 0`).
pub const PHASE0_MESHER_EXACT_U32 : Bool = true

///|
/// Upper bound on scene node count aligned with `@v4_proofs.v4_parent_valid`.
pub const MAX_SCENE_NODES : Int = 1000000

///|
/// Default monotonic scene revision ceiling aligned with `@proofs.v3_next_revision`.
pub const DEFAULT_SCENE_REVISION_CEILING : Int = 2147483647

///|
/// Dedicated v4 asset storage namespace kept separate from v3 OPFS save storage.
pub const V4_ASSET_STORAGE_NAMESPACE : String = "v4_assets"

///|
pub const DET_PI : Double = 3.14159265358979323846

///|
pub const DET_HALF_PI : Double = 1.57079632679489661923

///|
pub const DET_TWO_PI : Double = 6.28318530717958647692

///|
#derive(Eq, @debug.Debug)
pub(all) struct Vec3 {
  x : Double
  y : Double
  z : Double
}

///|
pub fn Vec3::new(x : Double, y : Double, z : Double) -> Vec3 {
  { x, y, z }
}

///|
pub fn Vec3::zero() -> Vec3 {
  { x: 0.0, y: 0.0, z: 0.0 }
}

///|
pub fn Vec3::one() -> Vec3 {
  { x: 1.0, y: 1.0, z: 1.0 }
}

///|
pub fn Vec3::add(self : Vec3, other : Vec3) -> Vec3 {
  { x: self.x + other.x, y: self.y + other.y, z: self.z + other.z }
}

///|
pub fn Vec3::sub(self : Vec3, other : Vec3) -> Vec3 {
  { x: self.x - other.x, y: self.y - other.y, z: self.z - other.z }
}

///|
pub fn Vec3::scale(self : Vec3, s : Double) -> Vec3 {
  { x: self.x * s, y: self.y * s, z: self.z * s }
}

///|
pub fn Vec3::dot(self : Vec3, other : Vec3) -> Double {
  self.x * other.x + self.y * other.y + self.z * other.z
}

///|
pub fn Vec3::length_sq(self : Vec3) -> Double {
  self.dot(self)
}

///|
pub fn Vec3::length(self : Vec3) -> Double {
  self.length_sq().sqrt()
}

///|
pub fn Vec3::distance(self : Vec3, other : Vec3) -> Double {
  self.sub(other).length()
}

///|
pub fn Vec3::lerp(self : Vec3, other : Vec3, t : Double) -> Vec3 {
  let inv = 1.0 - t
  {
    x: self.x * inv + other.x * t,
    y: self.y * inv + other.y * t,
    z: self.z * inv + other.z * t,
  }
}

///|
pub fn Vec3::is_finite(self : Vec3) -> Bool {
  double_is_finite(self.x) &&
  double_is_finite(self.y) &&
  double_is_finite(self.z)
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct Quat {
  x : Double
  y : Double
  z : Double
  w : Double
}

///|
pub fn Quat::new(x : Double, y : Double, z : Double, w : Double) -> Quat {
  { x, y, z, w }
}

///|
pub fn Quat::identity() -> Quat {
  { x: 0.0, y: 0.0, z: 0.0, w: 1.0 }
}

///|
pub fn Quat::norm_sq(self : Quat) -> Double {
  self.x * self.x + self.y * self.y + self.z * self.z + self.w * self.w
}

///|
pub fn Quat::is_finite(self : Quat) -> Bool {
  double_is_finite(self.x) &&
  double_is_finite(self.y) &&
  double_is_finite(self.z) &&
  double_is_finite(self.w)
}

///|
/// Normalizes a quaternion, returning `None` if any component is non-finite or
/// the squared norm is below `1e-16` (`SWB4-003`, `SWB4-006`).
pub fn Quat::normalize(self : Quat) -> Quat? {
  if !self.is_finite() {
    return None
  }
  let n2 = self.norm_sq()
  if !double_is_finite(n2) || n2 <= 1.0e-16 {
    return None
  }
  let inv = 1.0 / n2.sqrt()
  let q : Quat = {
    x: self.x * inv,
    y: self.y * inv,
    z: self.z * inv,
    w: self.w * inv,
  }
  if q.is_finite() {
    Some(q)
  } else {
    None
  }
}

///|
/// Constructs a unit quaternion for a rotation around axis `(ax, ay, az)` by `angle_rad`
/// using pure deterministic polynomial trig (bit-exact across native, JS, wasm-gc).
pub fn Quat::from_axis_angle(axis : Vec3, angle_rad : Double) -> Quat? {
  if !axis.is_finite() || !double_is_finite(angle_rad) {
    return None
  }
  let len_sq = axis.length_sq()
  if !double_is_finite(len_sq) || len_sq <= 1.0e-16 {
    return None
  }
  let inv = 1.0 / len_sq.sqrt()
  let half = angle_rad * 0.5
  let s = det_sin(half)
  let c = det_cos(half)
  { x: axis.x * inv * s, y: axis.y * inv * s, z: axis.z * inv * s, w: c }.normalize()
}

///|
/// Shortest-arc spherical linear interpolation (`slerp`) between two quaternions
/// using pure deterministic arithmetic (`+`, `-`, `*`, `/`, `sqrt`) so native, JS,
/// and WasmGC produce identical unit quaternions.
pub fn Quat::slerp(a : Quat, b : Quat, t : Double) -> Quat? {
  if !double_is_finite(t) {
    return None
  }
  let qa = match a.normalize() {
    Some(q) => q
    None => return None
  }
  let qb0 = match b.normalize() {
    Some(q) => q
    None => return None
  }
  let mut dot = qa.x * qb0.x + qa.y * qb0.y + qa.z * qb0.z + qa.w * qb0.w
  let qb = if dot < 0.0 {
    dot = -dot
    { x: -qb0.x, y: -qb0.y, z: -qb0.z, w: -qb0.w }
  } else {
    qb0
  }
  if dot > 0.9995 {
    let inv = 1.0 - t
    return {
      x: qa.x * inv + qb.x * t,
      y: qa.y * inv + qb.y * t,
      z: qa.z * inv + qb.z * t,
      w: qa.w * inv + qb.w * t,
    }.normalize()
  }
  let clamped_dot = if dot > 1.0 { 1.0 } else if dot < -1.0 { -1.0 } else { dot }
  let theta = det_acos(clamped_dot)
  let sin_theta = det_sin(theta)
  if sin_theta.abs() <= 1.0e-12 {
    let inv = 1.0 - t
    return {
      x: qa.x * inv + qb.x * t,
      y: qa.y * inv + qb.y * t,
      z: qa.z * inv + qb.z * t,
      w: qa.w * inv + qb.w * t,
    }.normalize()
  }
  let w0 = det_sin((1.0 - t) * theta) / sin_theta
  let w1 = det_sin(t * theta) / sin_theta
  {
    x: qa.x * w0 + qb.x * w1,
    y: qa.y * w0 + qb.y * w1,
    z: qa.z * w0 + qb.z * w1,
    w: qa.w * w0 + qb.w * w1,
  }.normalize()
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct Trs {
  translation : Vec3
  rotation : Quat
  scale : Vec3
}

///|
pub fn Trs::identity() -> Trs {
  { translation: Vec3::zero(), rotation: Quat::identity(), scale: Vec3::one() }
}

///|
pub fn Trs::new(translation : Vec3, rotation : Quat, scale : Vec3) -> Trs {
  { translation, rotation, scale }
}

///|
/// Column-major 4x4 matrix stored in 16 `Double` entries (`m[col * 4 + row]`).
#derive(Eq, @debug.Debug)
pub(all) struct Mat4 {
  m : Array[Double]
}

///|
pub fn Mat4::identity() -> Mat4 {
  {
    m: [
      1.0, 0.0, 0.0, 0.0,
      0.0, 1.0, 0.0, 0.0,
      0.0, 0.0, 1.0, 0.0,
      0.0, 0.0, 0.0, 1.0,
    ],
  }
}

///|
pub fn Mat4::from_column_major(entries : Array[Double]) -> Mat4? {
  if entries.length() != 16 {
    return None
  }
  let copied : Array[Double] = []
  for v in entries {
    if !double_is_finite(v) {
      return None
    }
    copied.push(v)
  }
  Some({ m: copied })
}

///|
/// Builds column-major `T * R(quat) * S` matrix from a validated `Trs`.
pub fn Mat4::from_trs(trs : Trs) -> Mat4? {
  if !trs.translation.is_finite() || !trs.scale.is_finite() {
    return None
  }
  let q = match trs.rotation.normalize() {
    Some(nq) => nq
    None => return None
  }
  let x2 = q.x + q.x
  let y2 = q.y + q.y
  let z2 = q.z + q.z
  let xx = q.x * x2
  let xy = q.x * y2
  let xz = q.x * z2
  let yy = q.y * y2
  let yz = q.y * z2
  let zz = q.z * z2
  let wx = q.w * x2
  let wy = q.w * y2
  let wz = q.w * z2
  let sx = trs.scale.x
  let sy = trs.scale.y
  let sz = trs.scale.z
  let entries : Array[Double] = [
    (1.0 - (yy + zz)) * sx,
    (xy + wz) * sx,
    (xz - wy) * sx,
    0.0,
    (xy - wz) * sy,
    (1.0 - (xx + zz)) * sy,
    (yz + wx) * sy,
    0.0,
    (xz + wy) * sz,
    (yz - wx) * sz,
    (1.0 - (xx + yy)) * sz,
    0.0,
    trs.translation.x,
    trs.translation.y,
    trs.translation.z,
    1.0,
  ]
  for v in entries {
    if !double_is_finite(v) {
      return None
    }
  }
  Some({ m: entries })
}

///|
/// Column-major 4x4 matrix product `a * b`.
pub fn Mat4::mul(a : Mat4, b : Mat4) -> Mat4 {
  let am = a.m
  let bm = b.m
  let out = Array::make(16, 0.0)
  for c = 0; c < 4; c = c + 1 {
    let b0 = bm[c * 4 + 0]
    let b1 = bm[c * 4 + 1]
    let b2 = bm[c * 4 + 2]
    let b3 = bm[c * 4 + 3]
    out[c * 4 + 0] = am[0] * b0 + am[4] * b1 + am[8] * b2 + am[12] * b3
    out[c * 4 + 1] = am[1] * b0 + am[5] * b1 + am[9] * b2 + am[13] * b3
    out[c * 4 + 2] = am[2] * b0 + am[6] * b1 + am[10] * b2 + am[14] * b3
    out[c * 4 + 3] = am[3] * b0 + am[7] * b1 + am[11] * b2 + am[15] * b3
  }
  { m: out }
}

///|
/// Transforms a 3D point `(p.x, p.y, p.z, 1.0)` by column-major affine/projective `self`.
pub fn Mat4::transform_point(self : Mat4, p : Vec3) -> Vec3 {
  let a = self.m
  {
    x: a[0] * p.x + a[4] * p.y + a[8] * p.z + a[12],
    y: a[1] * p.x + a[5] * p.y + a[9] * p.z + a[13],
    z: a[2] * p.x + a[6] * p.y + a[10] * p.z + a[14],
  }
}

///|
/// Exact inverse of an affine column-major 4x4 matrix (bottom row `[0, 0, 0, 1]`).
pub fn Mat4::invert_affine(self : Mat4) -> Mat4? {
  if self.m.length() != 16 {
    return None
  }
  let s = self.m
  let m00 = s[0]
  let m10 = s[1]
  let m20 = s[2]
  let m01 = s[4]
  let m11 = s[5]
  let m21 = s[6]
  let m02 = s[8]
  let m12 = s[9]
  let m22 = s[10]
  let tx = s[12]
  let ty = s[13]
  let tz = s[14]
  let c00 = m11 * m22 - m12 * m21
  let c01 = m12 * m20 - m10 * m22
  let c02 = m10 * m21 - m11 * m20
  let det = m00 * c00 + m01 * c01 + m02 * c02
  if !double_is_finite(det) || det.abs() < 1.0e-12 {
    return None
  }
  let inv_det = 1.0 / det
  let r00 = c00 * inv_det
  let r01 = (m02 * m21 - m01 * m22) * inv_det
  let r02 = (m01 * m12 - m02 * m11) * inv_det
  let r10 = c01 * inv_det
  let r11 = (m00 * m22 - m02 * m20) * inv_det
  let r12 = (m02 * m10 - m00 * m12) * inv_det
  let r20 = c02 * inv_det
  let r21 = (m01 * m20 - m00 * m21) * inv_det
  let r22 = (m00 * m11 - m01 * m10) * inv_det
  let entries : Array[Double] = [
    r00,
    r10,
    r20,
    0.0,
    r01,
    r11,
    r21,
    0.0,
    r02,
    r12,
    r22,
    0.0,
    -(r00 * tx + r01 * ty + r02 * tz),
    -(r10 * tx + r11 * ty + r12 * tz),
    -(r20 * tx + r21 * ty + r22 * tz),
    1.0,
  ]
  for v in entries {
    if !double_is_finite(v) {
      return None
    }
  }
  Some({ m: entries })
}

///|
/// Packs a `Mat4` into 16 contiguous `Float` (f32) elements at `dst[off ..< off + 16]`.
pub fn Mat4::write_f32_into(
  self : Mat4,
  dst : FixedArray[Float],
  off : Int,
) -> Unit {
  for i = 0; i < 16; i = i + 1 {
    dst[off + i] = canonical_f32(Float::from_double(self.m[i]))
  }
}

///|
/// Rational sample clock `num / den` seconds with strictly positive denominator (`SWB4-003`, `SWB4-006`).
#derive(Eq, @debug.Debug)
pub(all) struct RationalClock {
  num : Int64
  den : Int64
}

///|
pub fn RationalClock::new(num : Int64, den : Int64) -> RationalClock {
  { num, den }
}

///|
pub fn RationalClock::zero() -> RationalClock {
  { num: 0L, den: 1L }
}

///|
/// Constructs a validated rational clock from a frame index and rational FPS (`fps_num / fps_den`).
/// Time in seconds is `(frame_index * fps_den) / fps_num`.
pub fn RationalClock::from_frame(
  frame_index : Int,
  fps_num : Int,
  fps_den : Int,
) -> Result[RationalClock, AnimationError] {
  if fps_num <= 0 {
    return Err(InvalidClockDenominator(fps_num.to_int64()))
  }
  if fps_den <= 0 {
    return Err(InvalidClockDenominator(fps_den.to_int64()))
  }
  if frame_index < 0 {
    return Err(NegativeSampleTime(frame_index.to_int64(), fps_num.to_int64()))
  }
  let num = frame_index.to_int64() * fps_den.to_int64()
  let den = fps_num.to_int64()
  Ok({ num, den })
}

///|
pub fn RationalClock::to_seconds(self : RationalClock) -> Double {
  self.num.to_double() / self.den.to_double()
}

///|
/// Exact cross-multiplied comparison for valid positive-denominator rational clocks.
/// Returns `-1` if `a < b`, `0` if `a == b`, `1` if `a > b`.
pub fn RationalClock::compare(a : RationalClock, b : RationalClock) -> Int {
  let lhs = a.num * b.den
  let rhs = b.num * a.den
  if lhs < rhs {
    -1
  } else if lhs > rhs {
    1
  } else {
    0
  }
}

///|
pub fn RationalClock::sub(
  a : RationalClock,
  b : RationalClock,
) -> RationalClock {
  let num = a.num * b.den - b.num * a.den
  let den = a.den * b.den
  { num, den }
}

///|
pub fn RationalClock::add(
  a : RationalClock,
  b : RationalClock,
) -> RationalClock {
  let num = a.num * b.den + b.num * a.den
  let den = a.den * b.den
  { num, den }
}

///|
/// Typed refusal errors for scene graph construction, edits, and transform evaluation.
#derive(Eq, @debug.Debug)
pub(all) enum SceneError {
  DuplicateNodeId(Int)
  UnknownParent(node_idx~ : Int, parent_idx~ : Int)
  SelfParent(node_idx~ : Int)
  CycleDetected(node_idx~ : Int)
  NonFiniteTransform(node_idx~ : Int)
  ZeroQuaternion(node_idx~ : Int)
  ArrayLengthMismatch(String)
  UnknownNodeId(Int)
  RevisionExhausted(Int)
  NodeCountExceeded(Int)
}

///|
/// Typed refusal errors for pose sampling, animation transitions, skinning, IK, and simulation.
#derive(Eq, @debug.Debug)
pub(all) enum AnimationError {
  InvalidClockDenominator(Int64)
  NegativeSampleTime(Int64, Int64)
  NonFiniteSampleTime
  NonFiniteTransform(String)
  ZeroQuaternion(String)
  EmptyTrack(String)
  NonMonotonicKeyTimes(String)
  InvalidCubicSplineValues(String)
  UnknownClip(String)
  UnknownState(String)
  UnguardedTransition(from_state~ : String, to_state~ : String)
  InvalidTransitionDuration(Int64, Int64)
  InvalidSkinJoint(joint_slot~ : Int, node_idx~ : Int)
  InverseBindCountMismatch(joints~ : Int, inv_binds~ : Int)
  NonFiniteInverseBind(joint_slot~ : Int)
  InvalidIkProfile(String)
  InvalidSimulationConfig(String)
}

///|
/// Canonical output comparison report aligned with Phase 0 (`abs_tol = 1e-4` for f32, exact for u32).
#derive(Eq, @debug.Debug)
pub(all) struct CompareReport {
  equivalent : Bool
  mismatch_count : Int
  non_finite_count : Int
  max_abs_diff : Double
  first_mismatch_idx : Int
}

///|
pub fn double_is_finite(v : Double) -> Bool {
  !v.is_nan() && !v.is_inf()
}

///|
pub fn float_is_finite(v : Float) -> Bool {
  !v.is_nan() && !v.is_inf()
}

///|
/// Canonicalizes `-0.0` to `+0.0` so IEEE-754 bit packing is deterministic across targets.
pub fn canonical_f32(v : Float) -> Float {
  if v == (0.0 : Float) {
    (0.0 : Float)
  } else {
    v
  }
}

///|
/// Deterministic pure-arithmetic `sin(x)` in `Double` using 11th-order minimax/Taylor
/// expansion over `[-pi/2, pi/2]` using only `+`, `-`, `*`, `/` (max error < 1e-11,
/// zero host libm transcendental drift across `native`, `js`, and `wasm-gc`).
pub fn det_sin(x : Double) -> Double {
  let inv_two_pi = 1.0 / DET_TWO_PI
  let scaled = x * inv_two_pi
  let k = if scaled >= 0.0 {
    (scaled + 0.5).trunc()
  } else {
    (scaled - 0.5).trunc()
  }
  let mut r = x - k * DET_TWO_PI
  if r > DET_HALF_PI {
    r = DET_PI - r
  } else if r < -DET_HALF_PI {
    r = -DET_PI - r
  }
  let r2 = r * r
  let c3 = -1.0 / 6.0
  let c5 = 1.0 / 120.0
  let c7 = -1.0 / 5040.0
  let c9 = 1.0 / 362880.0
  let c11 = -1.0 / 39916800.0
  let c13 = 1.0 / 6227020800.0
  r * (1.0 + r2 * (c3 + r2 * (c5 + r2 * (c7 + r2 * (c9 + r2 * (c11 + r2 * c13))))))
}

///|
/// Deterministic pure-arithmetic `cos(x)` in `Double`.
pub fn det_cos(x : Double) -> Double {
  det_sin(x + DET_HALF_PI)
}

///|
/// Deterministic pure-arithmetic `atan(x)` in `Double` using argument reduction
/// `atan(x) = 2 * atan(x / (1 + sqrt(1 + x^2)))` twice so `|u| <= tan(pi/8) ~ 0.414`,
/// followed by a convergent odd polynomial (error < 1e-11 across all real inputs).
pub fn det_atan(x : Double) -> Double {
  let sign = if x < 0.0 { -1.0 } else { 1.0 }
  let ax = if x < 0.0 { -x } else { x }
  // Two half-angle reductions bring any ax >= 0 into [0, tan(pi/8)] <= 0.4142136
  let u1 = ax / (1.0 + (1.0 + ax * ax).sqrt())
  let u = u1 / (1.0 + (1.0 + u1 * u1).sqrt())
  let u2 = u * u
  let poly = u *
    (
      1.0 +
      u2 *
      (
        -1.0 / 3.0 +
        u2 *
        (
          1.0 / 5.0 +
          u2 *
          (
            -1.0 / 7.0 +
            u2 *
            (
              1.0 / 9.0 +
              u2 *
              (
                -1.0 / 11.0 +
                u2 *
                (
                  1.0 / 13.0 +
                  u2 *
                  (
                    -1.0 / 15.0 +
                    u2 * (1.0 / 17.0 + u2 * (-1.0 / 19.0 + u2 * (1.0 / 21.0)))
                  )
                )
              )
            )
          )
        )
      )
    )
  sign * 4.0 * poly
}

///|
/// Deterministic pure-arithmetic `atan2(y, x)` in `[-pi, pi]`.
pub fn det_atan2(y : Double, x : Double) -> Double {
  if x > 0.0 {
    det_atan(y / x)
  } else if x < 0.0 {
    if y >= 0.0 {
      det_atan(y / x) + DET_PI
    } else {
      det_atan(y / x) - DET_PI
    }
  } else if y > 0.0 {
    DET_HALF_PI
  } else if y < 0.0 {
    -DET_HALF_PI
  } else {
    0.0
  }
}

///|
/// Deterministic pure-arithmetic `acos(x)` for `x in [-1, 1]` using `atan2(sqrt(1 - x^2), x)`.
pub fn det_acos(x : Double) -> Double {
  let c = if x > 1.0 { 1.0 } else if x < -1.0 { -1.0 } else { x }
  let s2 = 1.0 - c * c
  let s = if s2 <= 0.0 { 0.0 } else { s2.sqrt() }
  det_atan2(s, c)
}

///|
/// Deterministic XorShift32 PRNG matching Phase 0 `v4_bench/math.mbt`.
pub fn xorshift32(state : UInt) -> UInt {
  let mut x = if state == 0U { 0x9E3779B9U } else { state }
  x = x ^ (x << 13)
  x = x ^ (x >> 17)
  x = x ^ (x << 5)
  x
}

///|
/// Maps a `UInt` deterministically into `[0.0, 1.0)` using 24-bit mantissa precision.
pub fn u32_to_unit_f64(u : UInt) -> Double {
  let m = (u >> 8).reinterpret_as_int()
  m.to_double() / 16777216.0
}

///|
/// Maps a `UInt` deterministically into `[-1.0, 1.0)`.
pub fn u32_to_signed_f64(u : UInt) -> Double {
  u32_to_unit_f64(u) * 2.0 - 1.0
}

///|
/// Compares two `Float` (f32) buffers using Phase 0's canonical comparator rule
/// (`abs_tol = 1e-4` default; any non-finite element fails equivalence).
pub fn compare_f32_buffers(
  a : FixedArray[Float],
  b : FixedArray[Float],
  abs_tol? : Double = PHASE0_F32_ABS_TOL,
) -> CompareReport {
  let len_a = a.length()
  let len_b = b.length()
  if len_a != len_b {
    return {
      equivalent: false,
      mismatch_count: if len_a > len_b { len_a - len_b } else { len_b - len_a },
      non_finite_count: 0,
      max_abs_diff: 0.0,
      first_mismatch_idx: if len_a < len_b { len_a } else { len_b },
    }
  }
  let mut mismatch_count = 0
  let mut non_finite_count = 0
  let mut max_abs_diff = 0.0
  let mut first_mismatch_idx = -1
  for i = 0; i < len_a; i = i + 1 {
    let va = a[i]
    let vb = b[i]
    if !float_is_finite(va) || !float_is_finite(vb) {
      non_finite_count = non_finite_count + 1
      mismatch_count = mismatch_count + 1
      if first_mismatch_idx == -1 {
        first_mismatch_idx = i
      }
      continue
    }
    let diff = (va.to_double() - vb.to_double()).abs()
    if diff > max_abs_diff {
      max_abs_diff = diff
    }
    if diff > abs_tol {
      mismatch_count = mismatch_count + 1
      if first_mismatch_idx == -1 {
        first_mismatch_idx = i
      }
    }
  }
  {
    equivalent: mismatch_count == 0 && non_finite_count == 0,
    mismatch_count,
    non_finite_count,
    max_abs_diff,
    first_mismatch_idx,
  }
}

///|
/// Compares two `UInt` (u32) buffers for exact equality (`abs_tol = 0`, Phase 0 mesher rule).
pub fn compare_u32_buffers(
  a : FixedArray[UInt],
  b : FixedArray[UInt],
) -> CompareReport {
  let len_a = a.length()
  let len_b = b.length()
  if len_a != len_b {
    return {
      equivalent: false,
      mismatch_count: if len_a > len_b { len_a - len_b } else { len_b - len_a },
      non_finite_count: 0,
      max_abs_diff: 0.0,
      first_mismatch_idx: if len_a < len_b { len_a } else { len_b },
    }
  }
  let mut mismatch_count = 0
  let mut first_mismatch_idx = -1
  for i = 0; i < len_a; i = i + 1 {
    if a[i] != b[i] {
      mismatch_count = mismatch_count + 1
      if first_mismatch_idx == -1 {
        first_mismatch_idx = i
      }
    }
  }
  {
    equivalent: mismatch_count == 0,
    mismatch_count,
    non_finite_count: 0,
    max_abs_diff: if mismatch_count == 0 { 0.0 } else { 1.0 },
    first_mismatch_idx,
  }
}

///|
/// Compares two `Mat4` values element-wise within `abs_tol` (failing on any non-finite entry).
pub fn compare_mat4(
  a : Mat4,
  b : Mat4,
  abs_tol? : Double = PHASE0_F32_ABS_TOL,
) -> CompareReport {
  if a.m.length() != 16 || b.m.length() != 16 {
    return {
      equivalent: false,
      mismatch_count: 16,
      non_finite_count: 0,
      max_abs_diff: 0.0,
      first_mismatch_idx: 0,
    }
  }
  let mut mismatch_count = 0
  let mut non_finite_count = 0
  let mut max_abs_diff = 0.0
  let mut first_mismatch_idx = -1
  for i = 0; i < 16; i = i + 1 {
    let va = a.m[i]
    let vb = b.m[i]
    if !double_is_finite(va) || !double_is_finite(vb) {
      non_finite_count = non_finite_count + 1
      mismatch_count = mismatch_count + 1
      if first_mismatch_idx == -1 {
        first_mismatch_idx = i
      }
      continue
    }
    let d = (va - vb).abs()
    if d > max_abs_diff {
      max_abs_diff = d
    }
    if d > abs_tol {
      mismatch_count = mismatch_count + 1
      if first_mismatch_idx == -1 {
        first_mismatch_idx = i
      }
    }
  }
  {
    equivalent: mismatch_count == 0 && non_finite_count == 0,
    mismatch_count,
    non_finite_count,
    max_abs_diff,
    first_mismatch_idx,
  }
}

///|
/// Computes canonical SHA-256 hex digest over little-endian encoded `Float` + `UInt` spans.
pub fn hash_canonical_buffers_sha256(
  f32_spans : Array[FixedArray[Float]],
  u32_spans : Array[FixedArray[UInt]],
) -> String {
  let mut total_words = 0
  for s in f32_spans {
    total_words = total_words + s.length()
  }
  for s in u32_spans {
    total_words = total_words + s.length()
  }
  let raw : FixedArray[Byte] = FixedArray::make(total_words * 4, b'\x00')
  let mut off = 0
  for s in f32_spans {
    for i = 0; i < s.length(); i = i + 1 {
      let bits = canonical_f32(s[i]).reinterpret_as_uint()
      raw[off] = (bits & 0xFFU).to_byte()
      raw[off + 1] = ((bits >> 8) & 0xFFU).to_byte()
      raw[off + 2] = ((bits >> 16) & 0xFFU).to_byte()
      raw[off + 3] = ((bits >> 24) & 0xFFU).to_byte()
      off = off + 4
    }
  }
  for s in u32_spans {
    for i = 0; i < s.length(); i = i + 1 {
      let bits = s[i]
      raw[off] = (bits & 0xFFU).to_byte()
      raw[off + 1] = ((bits >> 8) & 0xFFU).to_byte()
      raw[off + 2] = ((bits >> 16) & 0xFFU).to_byte()
      raw[off + 3] = ((bits >> 24) & 0xFFU).to_byte()
      off = off + 4
    }
  }
  @idb.sha256_bytes(Bytes::from_array(raw))
}

///|
/// Computes canonical 32-bit FNV-1a digest over little-endian encoded `Float` + `UInt` spans.
pub fn hash_canonical_buffers_fnv32(
  f32_spans : Array[FixedArray[Float]],
  u32_spans : Array[FixedArray[UInt]],
) -> UInt {
  let mut h : UInt = 2166136261U
  let prime : UInt = 16777619U
  for s in f32_spans {
    for i = 0; i < s.length(); i = i + 1 {
      let bits = canonical_f32(s[i]).reinterpret_as_uint()
      h = (h ^ (bits & 0xFFU)) * prime
      h = (h ^ ((bits >> 8) & 0xFFU)) * prime
      h = (h ^ ((bits >> 16) & 0xFFU)) * prime
      h = (h ^ ((bits >> 24) & 0xFFU)) * prime
    }
  }
  for s in u32_spans {
    for i = 0; i < s.length(); i = i + 1 {
      let bits = s[i]
      h = (h ^ (bits & 0xFFU)) * prime
      h = (h ^ ((bits >> 8) & 0xFFU)) * prime
      h = (h ^ ((bits >> 16) & 0xFFU)) * prime
      h = (h ^ ((bits >> 24) & 0xFFU)) * prime
    }
  }
  h
}
