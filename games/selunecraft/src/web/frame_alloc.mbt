///|
/// Allocation-free warmed frame submission buffers and instrumented render
/// allocation counter (`SC3-B-009`).

///|
pub const FRAME_TERRAIN_DRAW_CAPACITY : Int32 = 512

///|
pub const FRAME_TERRAIN_DRAW_FLOATS : Int32 = 8

///|
pub const FRAME_MOONGLOW_CAPACITY : Int32 = 2

///|
pub const FRAME_GLOW_QUAD_CAPACITY : Int32 = 64

///|
pub const FRAME_GLOW_QUAD_FLOATS : Int32 = 8

///|
pub const FRAME_UNIFORM_FLOATS : Int32 = 32

///|
let render_alloc_counter : Ref[Int32] = { val: 0 }

///|
let render_submission_depth : Ref[Int32] = { val: 0 }

///|
/// Return the number of instrumented allocations recorded inside the render
/// submission path since the last reset.
#export_name("mc_render_alloc_count")
pub fn mc_render_alloc_count() -> Int32 {
  render_alloc_counter.val
}

///|
/// Reset the instrumented render submission allocation counter to zero.
#export_name("mc_render_alloc_reset")
pub fn mc_render_alloc_reset() -> Unit {
  render_alloc_counter.val = 0
}

///|
/// Enter the instrumented render submission scope.
pub fn render_alloc_begin_scope() -> Unit {
  render_submission_depth.val = render_submission_depth.val + 1
}

///|
/// Exit the instrumented render submission scope.
pub fn render_alloc_end_scope() -> Unit {
  if render_submission_depth.val > 0 {
    render_submission_depth.val = render_submission_depth.val - 1
  }
}

///|
/// Record `count` heap allocations if currently inside render submission.
pub fn render_alloc_record(count : Int32) -> Unit {
  if render_submission_depth.val > 0 && count > 0 {
    render_alloc_counter.val = render_alloc_counter.val + count
  }
}

///|
/// Instrumented `FixedArray[Float]` allocation helper. Any allocation invoked
/// while inside render submission increments `mc_render_alloc_count()`.
pub fn render_alloc_fixed_floats(len : Int32, init : Float) -> FixedArray[Float] {
  render_alloc_record(1)
  FixedArray::make(len, init)
}

///|
/// Instrumented `FixedArray[Int32]` allocation helper for steady-state render tracking.
pub fn render_alloc_fixed_ints(len : Int32, init : Int32) -> FixedArray[Int32] {
  render_alloc_record(1)
  FixedArray::make(len, init)
}

///|
/// Instrumented `FixedArray[Byte]` allocation helper for steady-state render tracking.
pub fn render_alloc_bytes(len : Int32) -> FixedArray[Byte] {
  render_alloc_record(1)
  FixedArray::make(len, b'\x00')
}

///|
/// Preallocated frame submission staging buffer reused across frames with zero
/// heap allocations in the warmed render submission path.
pub struct FrameSubmissionBuffer {
  uniforms : FixedArray[Float]
  terrain_draws : FixedArray[Float]
  mob_instances : FixedArray[Float]
  item_instances : FixedArray[Float]
  gear_instances : FixedArray[Float]
  moonglow_instances : FixedArray[Float]
  glow_quads : FixedArray[Float]
  mut terrain_draw_count : Int32
  mut mob_count : Int32
  mut item_count : Int32
  mut gear_count : Int32
  mut moonglow_count : Int32
  mut glow_quad_count : Int32
  mut submitted_frames : Int32
}

///|
/// Allocate all fixed staging arrays once during initialization / warmup.
pub fn FrameSubmissionBuffer::new() -> FrameSubmissionBuffer {
  {
    uniforms: render_alloc_fixed_floats(FRAME_UNIFORM_FLOATS, 0.0F),
    terrain_draws: render_alloc_fixed_floats(
      FRAME_TERRAIN_DRAW_CAPACITY * FRAME_TERRAIN_DRAW_FLOATS,
      0.0F,
    ),
    mob_instances: render_alloc_fixed_floats(
      INST_MOB_CAPACITY * INST_MOB_FLOATS,
      0.0F,
    ),
    item_instances: render_alloc_fixed_floats(
      INST_ITEM_CAPACITY * INST_ITEM_FLOATS,
      0.0F,
    ),
    gear_instances: render_alloc_fixed_floats(
      INST_GEAR_CAPACITY * INST_GEAR_FLOATS,
      0.0F,
    ),
    moonglow_instances: render_alloc_fixed_floats(
      FRAME_MOONGLOW_CAPACITY * INST_GEAR_FLOATS,
      0.0F,
    ),
    glow_quads: render_alloc_fixed_floats(
      FRAME_GLOW_QUAD_CAPACITY * FRAME_GLOW_QUAD_FLOATS,
      0.0F,
    ),
    terrain_draw_count: 0,
    mob_count: 0,
    item_count: 0,
    gear_count: 0,
    moonglow_count: 0,
    glow_quad_count: 0,
    submitted_frames: 0,
  }
}

///|
/// Begin a warmed frame submission by resetting cursor indices in place.
pub fn FrameSubmissionBuffer::begin_frame(
  self : FrameSubmissionBuffer,
) -> Unit {
  render_alloc_begin_scope()
  self.terrain_draw_count = 0
  self.mob_count = 0
  self.item_count = 0
  self.gear_count = 0
  self.moonglow_count = 0
  self.glow_quad_count = 0
}

///|
/// Write core per-frame camera/time/bloom uniforms into the preallocated buffer.
pub fn FrameSubmissionBuffer::write_frame_uniforms(
  self : FrameSubmissionBuffer,
  cam_x : Float,
  cam_y : Float,
  cam_z : Float,
  yaw : Float,
  pitch : Float,
  time_s : Float,
  bloom_flag : Float,
) -> Unit {
  self.uniforms[0] = cam_x
  self.uniforms[1] = cam_y
  self.uniforms[2] = cam_z
  self.uniforms[3] = yaw
  self.uniforms[4] = pitch
  self.uniforms[5] = time_s
  self.uniforms[6] = bloom_flag
}

///|
/// Stage a terrain chunk draw descriptor without allocation.
pub fn FrameSubmissionBuffer::push_terrain_draw(
  self : FrameSubmissionBuffer,
  cx : Float,
  cy : Float,
  cz : Float,
  pass : Float,
  vert_offset : Float,
  vert_count : Float,
  lod : Float,
  flags : Float,
) -> Bool {
  if self.terrain_draw_count >= FRAME_TERRAIN_DRAW_CAPACITY {
    return false
  }
  let off = self.terrain_draw_count * FRAME_TERRAIN_DRAW_FLOATS
  self.terrain_draws[off] = cx
  self.terrain_draws[off + 1] = cy
  self.terrain_draws[off + 2] = cz
  self.terrain_draws[off + 3] = pass
  self.terrain_draws[off + 4] = vert_offset
  self.terrain_draws[off + 5] = vert_count
  self.terrain_draws[off + 6] = lod
  self.terrain_draws[off + 7] = flags
  self.terrain_draw_count = self.terrain_draw_count + 1
  true
}

///|
/// Stage a mob instance (11 floats) into the preallocated mob buffer.
pub fn FrameSubmissionBuffer::push_mob_instance(
  self : FrameSubmissionBuffer,
  x : Float,
  y : Float,
  z : Float,
  sx : Float,
  sy : Float,
  sz : Float,
  yaw : Float,
  pitch : Float,
  roll : Float,
  tint : Float,
  alpha : Float,
) -> Bool {
  if self.mob_count >= INST_MOB_CAPACITY {
    return false
  }
  let off = self.mob_count * INST_MOB_FLOATS
  self.mob_instances[off] = x
  self.mob_instances[off + 1] = y
  self.mob_instances[off + 2] = z
  self.mob_instances[off + 3] = sx
  self.mob_instances[off + 4] = sy
  self.mob_instances[off + 5] = sz
  self.mob_instances[off + 6] = yaw
  self.mob_instances[off + 7] = pitch
  self.mob_instances[off + 8] = roll
  self.mob_instances[off + 9] = tint
  self.mob_instances[off + 10] = alpha
  self.mob_count = self.mob_count + 1
  true
}

///|
/// Stage an item instance (6 floats) into the preallocated item buffer.
pub fn FrameSubmissionBuffer::push_item_instance(
  self : FrameSubmissionBuffer,
  x : Float,
  y : Float,
  z : Float,
  scale : Float,
  yaw : Float,
  tile : Float,
) -> Bool {
  if self.item_count >= INST_ITEM_CAPACITY {
    return false
  }
  let off = self.item_count * INST_ITEM_FLOATS
  self.item_instances[off] = x
  self.item_instances[off + 1] = y
  self.item_instances[off + 2] = z
  self.item_instances[off + 3] = scale
  self.item_instances[off + 4] = yaw
  self.item_instances[off + 5] = tile
  self.item_count = self.item_count + 1
  true
}

///|
/// Stage a gear/shard instance (5 floats) into the preallocated gear buffer.
pub fn FrameSubmissionBuffer::push_gear_instance(
  self : FrameSubmissionBuffer,
  x : Float,
  y : Float,
  z : Float,
  scale : Float,
  yaw : Float,
) -> Bool {
  if self.gear_count >= INST_GEAR_CAPACITY {
    return false
  }
  let off = self.gear_count * INST_GEAR_FLOATS
  self.gear_instances[off] = x
  self.gear_instances[off + 1] = y
  self.gear_instances[off + 2] = z
  self.gear_instances[off + 3] = scale
  self.gear_instances[off + 4] = yaw
  self.gear_count = self.gear_count + 1
  true
}

///|
/// Stage a Moonglow twin orb pose (5 floats: x, y, z, scale, yaw).
pub fn FrameSubmissionBuffer::push_moonglow_orb(
  self : FrameSubmissionBuffer,
  x : Float,
  y : Float,
  z : Float,
  scale : Float,
  yaw : Float,
) -> Bool {
  if self.moonglow_count >= FRAME_MOONGLOW_CAPACITY {
    return false
  }
  let off = self.moonglow_count * INST_GEAR_FLOATS
  self.moonglow_instances[off] = x
  self.moonglow_instances[off + 1] = y
  self.moonglow_instances[off + 2] = z
  self.moonglow_instances[off + 3] = scale
  self.moonglow_instances[off + 4] = yaw
  self.moonglow_count = self.moonglow_count + 1
  true
}

///|
/// Stage an additive glow quad (8 floats: x, y, z, radius, r, g, b, intensity).
pub fn FrameSubmissionBuffer::push_glow_quad(
  self : FrameSubmissionBuffer,
  x : Float,
  y : Float,
  z : Float,
  radius : Float,
  r : Float,
  g : Float,
  b : Float,
  intensity : Float,
) -> Bool {
  if self.glow_quad_count >= FRAME_GLOW_QUAD_CAPACITY {
    return false
  }
  let off = self.glow_quad_count * FRAME_GLOW_QUAD_FLOATS
  self.glow_quads[off] = x
  self.glow_quads[off + 1] = y
  self.glow_quads[off + 2] = z
  self.glow_quads[off + 3] = radius
  self.glow_quads[off + 4] = r
  self.glow_quads[off + 5] = g
  self.glow_quads[off + 6] = b
  self.glow_quads[off + 7] = intensity
  self.glow_quad_count = self.glow_quad_count + 1
  true
}

///|
/// Finish the current frame submission and close the allocation scope.
pub fn FrameSubmissionBuffer::end_frame(self : FrameSubmissionBuffer) -> Int32 {
  self.submitted_frames = self.submitted_frames + 1
  render_alloc_end_scope()
  self.terrain_draw_count +
  self.mob_count +
  self.item_count +
  self.gear_count +
  self.moonglow_count +
  self.glow_quad_count
}

///|
pub fn FrameSubmissionBuffer::submitted_frames(
  self : FrameSubmissionBuffer,
) -> Int32 {
  self.submitted_frames
}

///|
pub fn FrameSubmissionBuffer::terrain_draw_count(
  self : FrameSubmissionBuffer,
) -> Int32 {
  self.terrain_draw_count
}

///|
pub fn FrameSubmissionBuffer::mob_count(self : FrameSubmissionBuffer) -> Int32 {
  self.mob_count
}

///|
pub fn FrameSubmissionBuffer::item_count(self : FrameSubmissionBuffer) -> Int32 {
  self.item_count
}

///|
pub fn FrameSubmissionBuffer::gear_count(self : FrameSubmissionBuffer) -> Int32 {
  self.gear_count
}

///|
pub fn FrameSubmissionBuffer::moonglow_count(
  self : FrameSubmissionBuffer,
) -> Int32 {
  self.moonglow_count
}

///|
pub fn FrameSubmissionBuffer::glow_quad_count(
  self : FrameSubmissionBuffer,
) -> Int32 {
  self.glow_quad_count
}

///|
pub fn FrameSubmissionBuffer::uniform_at(
  self : FrameSubmissionBuffer,
  idx : Int32,
) -> Float {
  self.uniforms[idx]
}

///|
/// Steady-state frame submission allocation tracker usable directly inside
/// `EngineState` / `mc_step` (`SC3-B-009`). Reuses a preallocated
/// `FrameSubmissionBuffer` across frames and fails any checked step in which
/// an instrumented allocation occurs.
pub struct SteadyStateAllocTracker {
  submission : FrameSubmissionBuffer
  priv mut baseline_allocs : Int32
  priv mut last_frame_allocs : Int32
  priv mut max_frame_allocs : Int32
  priv mut checked_frames : Int32
  priv mut failed_frames : Int32
  priv mut active : Bool
}

///|
pub fn SteadyStateAllocTracker::new() -> SteadyStateAllocTracker {
  {
    submission: FrameSubmissionBuffer::new(),
    baseline_allocs: 0,
    last_frame_allocs: 0,
    max_frame_allocs: 0,
    checked_frames: 0,
    failed_frames: 0,
    active: false,
  }
}

///|
/// Begin a steady-state frame allocation check, opening the instrumented
/// submission scope and resetting preallocated scratch buffers in place.
pub fn SteadyStateAllocTracker::begin_frame_alloc_check(
  self : SteadyStateAllocTracker,
) -> Unit {
  self.baseline_allocs = render_alloc_counter.val
  self.active = true
  self.submission.begin_frame()
}

///|
/// End a steady-state frame allocation check. Returns `true` iff zero
/// allocations occurred during the checked frame, and `false` (recording a
/// failed frame) if any allocation was triggered inside the step.
pub fn SteadyStateAllocTracker::end_frame_alloc_check(
  self : SteadyStateAllocTracker,
) -> Bool {
  if !self.active {
    return false
  }
  let _ = self.submission.end_frame()
  let delta = render_alloc_counter.val - self.baseline_allocs
  self.last_frame_allocs = delta
  if delta > self.max_frame_allocs {
    self.max_frame_allocs = delta
  }
  self.checked_frames = self.checked_frames + 1
  self.active = false
  if delta > 0 {
    self.failed_frames = self.failed_frames + 1
    false
  } else {
    true
  }
}

///|
pub fn SteadyStateAllocTracker::last_frame_allocs(
  self : SteadyStateAllocTracker,
) -> Int32 {
  self.last_frame_allocs
}

///|
pub fn SteadyStateAllocTracker::max_frame_allocs(
  self : SteadyStateAllocTracker,
) -> Int32 {
  self.max_frame_allocs
}

///|
pub fn SteadyStateAllocTracker::checked_frames(
  self : SteadyStateAllocTracker,
) -> Int32 {
  self.checked_frames
}

///|
pub fn SteadyStateAllocTracker::failed_frames(
  self : SteadyStateAllocTracker,
) -> Int32 {
  self.failed_frames
}

///|
pub fn SteadyStateAllocTracker::is_clean(
  self : SteadyStateAllocTracker,
) -> Bool {
  self.checked_frames > 0 && self.failed_frames == 0
}

///|
pub fn SteadyStateAllocTracker::reset_stats(
  self : SteadyStateAllocTracker,
) -> Unit {
  self.last_frame_allocs = 0
  self.max_frame_allocs = 0
  self.checked_frames = 0
  self.failed_frames = 0
}

///|
/// Package-level entry point for entering a steady-state frame allocation check.
pub fn begin_frame_alloc_check(tracker : SteadyStateAllocTracker) -> Unit {
  tracker.begin_frame_alloc_check()
}

///|
/// Package-level entry point for finishing a steady-state frame allocation check.
pub fn end_frame_alloc_check(tracker : SteadyStateAllocTracker) -> Bool {
  tracker.end_frame_alloc_check()
}

///|
/// Zero-allocation in-place 4x4 identity matrix writer (`SC3-B-009`).
pub fn mat4_write_identity(out : FixedArray[Double]) -> Unit {
  for i in 0..<16 {
    out[i] = 0.0
  }
  out[0] = 1.0
  out[5] = 1.0
  out[10] = 1.0
  out[15] = 1.0
}

///|
/// Zero-allocation in-place perspective projection matrix matching
/// `@render_math.Mat4::perspective` bit-for-bit without allocating a temporary array.
pub fn mat4_write_perspective(
  out : FixedArray[Double],
  fovy_rad : Double,
  aspect : Double,
  near : Double,
  far : Double,
) -> Unit {
  if fovy_rad.is_nan() ||
    fovy_rad.is_inf() ||
    aspect.is_nan() ||
    aspect.is_inf() ||
    near.is_nan() ||
    near.is_inf() ||
    far.is_nan() ||
    far.is_inf() ||
    fovy_rad <= 0.0 ||
    fovy_rad >= @math.PI ||
    aspect <= 0.0 ||
    near <= 0.0 ||
    far <= near {
    mat4_write_identity(out)
    return
  }
  let tan_half = @math.tan(fovy_rad * 0.5)
  if tan_half.abs() < 1.0e-12 || (near - far).abs() < 1.0e-12 {
    mat4_write_identity(out)
    return
  }
  let f = 1.0 / tan_half
  let nf = 1.0 / (near - far)
  for i in 0..<16 {
    out[i] = 0.0
  }
  out[0] = f / aspect
  out[5] = f
  out[10] = (far + near) * nf
  out[11] = -1.0
  out[14] = 2.0 * far * near * nf
}

///|
/// Zero-allocation in-place analytical FPS view matrix matching
/// `@render_math.Mat4::look_at_fps` bit-for-bit.
pub fn mat4_write_look_at_fps(
  out : FixedArray[Double],
  eye_x : Double,
  eye_y : Double,
  eye_z : Double,
  yaw : Double,
  pitch : Double,
) -> Unit {
  let sy = @math.sin(yaw)
  let cy = @math.cos(yaw)
  let sp = @math.sin(pitch)
  let cp = @math.cos(pitch)
  let xx = -cy
  let xz = sy
  let yx = -sy * sp
  let yy = cp
  let yz = -cy * sp
  let zx = -sy * cp
  let zy = -sp
  let zz = -cy * cp
  out[0] = xx
  out[1] = yx
  out[2] = zx
  out[3] = 0.0
  out[4] = 0.0
  out[5] = yy
  out[6] = zy
  out[7] = 0.0
  out[8] = xz
  out[9] = yz
  out[10] = zz
  out[11] = 0.0
  out[12] = -(xx * eye_x + xz * eye_z)
  out[13] = -(yx * eye_x + yy * eye_y + yz * eye_z)
  out[14] = -(zx * eye_x + zy * eye_y + zz * eye_z)
  out[15] = 1.0
}

///|
/// Zero-allocation in-place TRS (YXZ) matrix matching `@render_math.Mat4::trs`.
pub fn mat4_write_trs(
  out : FixedArray[Double],
  tx : Double,
  ty : Double,
  tz : Double,
  rx : Double,
  ry : Double,
  rz : Double,
  sx : Double,
  sy : Double,
  sz : Double,
) -> Unit {
  let cx = @math.cos(rx)
  let sxr = @math.sin(rx)
  let cy = @math.cos(ry)
  let syr = @math.sin(ry)
  let cz = @math.cos(rz)
  let szr = @math.sin(rz)
  let r00 = cy * cz + syr * sxr * szr
  let r01 = cz * syr * sxr - cy * szr
  let r02 = cx * syr
  let r10 = cx * szr
  let r11 = cx * cz
  let r12 = -sxr
  let r20 = cy * sxr * szr - cz * syr
  let r21 = syr * szr + cy * cz * sxr
  let r22 = cy * cx
  out[0] = r00 * sx
  out[1] = r10 * sx
  out[2] = r20 * sx
  out[3] = 0.0
  out[4] = r01 * sy
  out[5] = r11 * sy
  out[6] = r21 * sy
  out[7] = 0.0
  out[8] = r02 * sz
  out[9] = r12 * sz
  out[10] = r22 * sz
  out[11] = 0.0
  out[12] = tx
  out[13] = ty
  out[14] = tz
  out[15] = 1.0
}

///|
/// Zero-allocation 4x4 matrix multiplication `a * b` writing directly into
/// a preallocated `Float32Buf` (eliminates temporary JS `Array` allocations).
pub fn mat4_mul_into_f32buf(
  dst : Float32Buf,
  a : FixedArray[Double],
  b : FixedArray[Double],
) -> Float32Buf {
  for col in 0..<4 {
    let c = col * 4
    let b0 = b[c]
    let b1 = b[c + 1]
    let b2 = b[c + 2]
    let b3 = b[c + 3]
    float32_buf_set_double(
      dst,
      c,
      a[0] * b0 + a[4] * b1 + a[8] * b2 + a[12] * b3,
    )
    float32_buf_set_double(
      dst,
      c + 1,
      a[1] * b0 + a[5] * b1 + a[9] * b2 + a[13] * b3,
    )
    float32_buf_set_double(
      dst,
      c + 2,
      a[2] * b0 + a[6] * b1 + a[10] * b2 + a[14] * b3,
    )
    float32_buf_set_double(
      dst,
      c + 3,
      a[3] * b0 + a[7] * b1 + a[11] * b2 + a[15] * b3,
    )
  }
  dst
}

///|
/// Zero-allocation 4x4 matrix multiplication `a * b` writing into `out`.
pub fn mat4_mul_into(
  out : FixedArray[Double],
  a : FixedArray[Double],
  b : FixedArray[Double],
) -> Unit {
  for col in 0..<4 {
    let c = col * 4
    let b0 = b[c]
    let b1 = b[c + 1]
    let b2 = b[c + 2]
    let b3 = b[c + 3]
    out[c] = a[0] * b0 + a[4] * b1 + a[8] * b2 + a[12] * b3
    out[c + 1] = a[1] * b0 + a[5] * b1 + a[9] * b2 + a[13] * b3
    out[c + 2] = a[2] * b0 + a[6] * b1 + a[10] * b2 + a[14] * b3
    out[c + 3] = a[3] * b0 + a[7] * b1 + a[11] * b2 + a[15] * b3
  }
}
