///|
/// Phase 0 pinned benchmark workloads (`SWB4-061`, `SWB4-062`, `SWB4-063`, `SWB4-067`):
///   - W1: 10,000-node hierarchy transform propagation (parent-before-child mat4)
///   - W2: 100 skinned rigs × 64 joints (keyframe clip blend + world * invBind)
///   - W3: 64^3 deterministic voxel chunk mesher (packed vertices + indices + AO)
///   - W4: 100,000 fixed-step particle updates (deterministic PRNG + packed vec4)
///
/// Every workload preallocates flat `FixedArray` workspaces in `init` so per-frame
/// execution performs zero heap allocations and writes packed bytes cleanly into
/// the target host-visible staging slab.

///|
pub const SLAB_DEFAULT_BYTES : Int32 = 4194304

///|
pub const W1_NODE_COUNT : Int32 = 10000

///|
pub const W1_OUT_FLOATS : Int32 = 160000

///|
pub const W1_OUT_BYTES : Int32 = 640000

///|
pub const W1_SEED : UInt32 = 0x57314A56U

///|
pub const W2_RIG_COUNT : Int32 = 100

///|
pub const W2_JOINTS_PER_RIG : Int32 = 64

///|
pub const W2_KEYFRAME_COUNT : Int32 = 8

///|
pub const W2_OUT_FLOATS : Int32 = 102400

///|
pub const W2_OUT_BYTES : Int32 = 409600

///|
pub const W2_SEED : UInt32 = 0x57324A56U

///|
pub const W3_DIM : Int32 = 64

///|
pub const W3_VOLUME : Int32 = 262144

///|
pub const W3_MAX_QUADS : Int32 = 65536

///|
pub const W3_SEED : UInt32 = 0x57334A56U

///|
pub const W4_PARTICLE_COUNT : Int32 = 100000

///|
pub const W4_STRIDE_FLOATS : Int32 = 4

///|
pub const W4_OUT_FLOATS : Int32 = 400000

///|
pub const W4_OUT_BYTES : Int32 = 1600000

///|
pub const W4_SEED : UInt32 = 0x57344A56U

///|
/// Canonical output comparison verdict returned by `compare_f32_outputs` / `compare_u32_outputs`.
#derive(Eq, Debug)
pub struct CompareResult {
  equivalent : Bool
  non_finite_count : Int32
  mismatch_count : Int32
  max_abs_err : Float
  first_mismatch_idx : Int32
}

///|
/// Compares two `Float` slices under pinned absolute tolerance and strict finiteness.
/// Any NaN/Inf or element with `|a - b| > abs_tol` fails equivalence (`SWB4-061`).
pub fn compare_f32_arrays(
  a : FixedArray[Float],
  b : FixedArray[Float],
  count : Int32,
  abs_tol : Float,
) -> CompareResult {
  if count < 0 || count > a.length() || count > b.length() {
    return {
      equivalent: false,
      non_finite_count: 0,
      mismatch_count: 1,
      max_abs_err: Float::from_double(1.0e30),
      first_mismatch_idx: 0,
    }
  }
  let mut non_finite = 0
  let mut mismatches = 0
  let mut max_err : Float = 0.0
  let mut first_idx = -1
  for i = 0; i < count; i = i + 1 {
    let va = a[i]
    let vb = b[i]
    if !va.is_finite() || !vb.is_finite() {
      non_finite = non_finite + 1
      mismatches = mismatches + 1
      if first_idx < 0 {
        first_idx = i
      }
    } else {
      let diff = (va - vb).abs()
      if diff > max_err {
        max_err = diff
      }
      if diff > abs_tol {
        mismatches = mismatches + 1
        if first_idx < 0 {
          first_idx = i
        }
      }
    }
  }
  {
    equivalent: non_finite == 0 && mismatches == 0,
    non_finite_count: non_finite,
    mismatch_count: mismatches,
    max_abs_err: max_err,
    first_mismatch_idx: first_idx,
  }
}

///|
/// Compares two `UInt` slices for exact bit-for-bit equality (`W3` voxel mesher).
pub fn compare_u32_arrays(
  a : FixedArray[UInt32],
  b : FixedArray[UInt32],
  count : Int32,
) -> CompareResult {
  if count < 0 || count > a.length() || count > b.length() {
    return {
      equivalent: false,
      non_finite_count: 0,
      mismatch_count: 1,
      max_abs_err: (1.0 : Float),
      first_mismatch_idx: 0,
    }
  }
  let mut mismatches = 0
  let mut first_idx = -1
  for i = 0; i < count; i = i + 1 {
    if a[i] != b[i] {
      mismatches = mismatches + 1
      if first_idx < 0 {
        first_idx = i
      }
    }
  }
  {
    equivalent: mismatches == 0,
    non_finite_count: 0,
    mismatch_count: mismatches,
    max_abs_err: if mismatches > 0 {
      (1.0 : Float)
    } else {
      (0.0 : Float)
    },
    first_mismatch_idx: first_idx,
  }
}

// ============================================================================
// W1: 10,000-node hierarchy transform propagation
// ============================================================================

///|
priv struct W1State {
  mut ready : Bool
  local_buf : FixedArray[Float]
}

///|
let w1_state : W1State = {
  ready: false,
  local_buf: FixedArray::make(16, (0.0 : Float)),
}

///|
let w1_parent_ref : Ref[FixedArray[Int32]] = { val: FixedArray::make(0, -1), }

///|
let w1_tx_ref : Ref[FixedArray[Float]] = {
  val: FixedArray::make(0, (0.0 : Float)),
}

///|
let w1_ty_ref : Ref[FixedArray[Float]] = {
  val: FixedArray::make(0, (0.0 : Float)),
}

///|
let w1_tz_ref : Ref[FixedArray[Float]] = {
  val: FixedArray::make(0, (0.0 : Float)),
}

///|
let w1_rx_ref : Ref[FixedArray[Float]] = {
  val: FixedArray::make(0, (0.0 : Float)),
}

///|
let w1_ry_ref : Ref[FixedArray[Float]] = {
  val: FixedArray::make(0, (0.0 : Float)),
}

///|
let w1_rz_ref : Ref[FixedArray[Float]] = {
  val: FixedArray::make(0, (0.0 : Float)),
}

///|
let w1_sx_ref : Ref[FixedArray[Float]] = {
  val: FixedArray::make(0, (1.0 : Float)),
}

///|
let w1_sy_ref : Ref[FixedArray[Float]] = {
  val: FixedArray::make(0, (1.0 : Float)),
}

///|
let w1_sz_ref : Ref[FixedArray[Float]] = {
  val: FixedArray::make(0, (1.0 : Float)),
}

///|
let w1_world_ref : Ref[FixedArray[Float]] = {
  val: FixedArray::make(0, (0.0 : Float)),
}

///|
/// Initializes W1's 10,000-node deterministic topological hierarchy and reserves
/// the staging slab. Safe to call multiple times (reinitializes deterministically).
pub fn w1_init() -> Int32 {
  let base = raw_slab_reserve(SLAB_DEFAULT_BYTES)
  if base < 0 {
    return -1
  }
  let n = W1_NODE_COUNT
  if w1_parent_ref.val.length() != n {
    w1_parent_ref.val = FixedArray::make(n, -1)
    w1_tx_ref.val = FixedArray::make(n, (0.0 : Float))
    w1_ty_ref.val = FixedArray::make(n, (0.0 : Float))
    w1_tz_ref.val = FixedArray::make(n, (0.0 : Float))
    w1_rx_ref.val = FixedArray::make(n, (0.0 : Float))
    w1_ry_ref.val = FixedArray::make(n, (0.0 : Float))
    w1_rz_ref.val = FixedArray::make(n, (0.0 : Float))
    w1_sx_ref.val = FixedArray::make(n, (1.0 : Float))
    w1_sy_ref.val = FixedArray::make(n, (1.0 : Float))
    w1_sz_ref.val = FixedArray::make(n, (1.0 : Float))
    w1_world_ref.val = FixedArray::make(W1_OUT_FLOATS, (0.0 : Float))
  }
  let parent = w1_parent_ref.val
  let tx = w1_tx_ref.val
  let ty = w1_ty_ref.val
  let tz = w1_tz_ref.val
  let rx = w1_rx_ref.val
  let ry = w1_ry_ref.val
  let rz = w1_rz_ref.val
  let sx = w1_sx_ref.val
  let sy = w1_sy_ref.val
  let sz = w1_sz_ref.val

  let mut rng = W1_SEED
  let two : Float = 2.0
  let half : Float = 0.5
  let s_base : Float = Float::from_double(0.95)
  let s_span : Float = Float::from_double(0.10)
  for i = 0; i < n; i = i + 1 {
    parent[i] = if i < 10 { -1 } else { (i - 1) / 3 }
    rng = xorshift32(rng)
    tx[i] = u32_to_signed_f32(rng) * two
    rng = xorshift32(rng)
    ty[i] = u32_to_signed_f32(rng) * two
    rng = xorshift32(rng)
    tz[i] = u32_to_signed_f32(rng) * two
    rng = xorshift32(rng)
    rx[i] = u32_to_signed_f32(rng) * half
    rng = xorshift32(rng)
    ry[i] = u32_to_signed_f32(rng) * half
    rng = xorshift32(rng)
    rz[i] = u32_to_signed_f32(rng) * half
    rng = xorshift32(rng)
    let sc = s_base + u32_to_unit_f32(rng) * s_span
    sx[i] = sc
    sy[i] = sc
    sz[i] = sc
  }
  w1_state.ready = true
  W1_NODE_COUNT
}

///|
/// Computes 10,000 world matrices in strict parent-before-child order into `w1_world_ref`.
pub fn w1_compute(frame_idx : Int32) -> Int32 {
  if !w1_state.ready {
    if w1_init() < 0 {
      return -1
    }
  }
  let parent = w1_parent_ref.val
  let btx = w1_tx_ref.val
  let bty = w1_ty_ref.val
  let btz = w1_tz_ref.val
  let brx = w1_rx_ref.val
  let bry = w1_ry_ref.val
  let brz = w1_rz_ref.val
  let bsx = w1_sx_ref.val
  let bsy = w1_sy_ref.val
  let bsz = w1_sz_ref.val
  let local_m = w1_state.local_buf
  let world = w1_world_ref.val

  let fmod = (frame_idx % 600 + 600) % 600
  let t = Float::from_int(fmod) * Float::from_double(1.0 / 60.0)
  let amp : Float = Float::from_double(0.15)
  let half : Float = 0.5
  let one : Float = 1.0
  let eps : Float = Float::from_double(1.0e-12)

  for i = 0; i < W1_NODE_COUNT; i = i + 1 {
    let phase = t + Float::from_int(i & 255) * Float::from_double(0.025)
    let s = fast_sin_f32(phase)
    let tx = btx[i] + s * amp
    let ty = bty[i] + fast_cos_f32(phase) * amp
    let tz = btz[i]

    let ax = brx[i] * t + Float::from_double(0.1)
    let ay = bry[i] * t + Float::from_double(0.2)
    let az = brz[i] * t
    let angle = (ax * ax + ay * ay + az * az).sqrt()
    let half_a = angle * half
    let sin_h = fast_sin_f32(half_a)
    let cos_h = fast_cos_f32(half_a)
    let inv_a = if angle > eps { one / angle } else { (0.0 : Float) }
    let mut qx = ax * inv_a * sin_h
    let mut qy = ay * inv_a * sin_h
    let mut qz = az * inv_a * sin_h
    let mut qw = cos_h
    let qlen = (qx * qx + qy * qy + qz * qz + qw * qw).sqrt()
    let inv_q = if qlen > eps { one / qlen } else { one }
    qx = qx * inv_q
    qy = qy * inv_q
    qz = qz * inv_q
    qw = qw * inv_q

    let p = parent[i]
    let d_off = i * 16
    if p < 0 {
      mat4_from_trs_into(
        world,
        d_off,
        tx,
        ty,
        tz,
        qx,
        qy,
        qz,
        qw,
        bsx[i],
        bsy[i],
        bsz[i],
      )
    } else {
      mat4_from_trs_into(
        local_m,
        0,
        tx,
        ty,
        tz,
        qx,
        qy,
        qz,
        qw,
        bsx[i],
        bsy[i],
        bsz[i],
      )
      mat4_mul_into(world, d_off, world, p * 16, local_m, 0)
    }
  }
  W1_OUT_FLOATS
}

///|
/// Packs `w1_world_ref` (`160,000` f32s = `640,000` bytes) into the staging slab at offset 0.
pub fn w1_pack() -> Int32 {
  let base = raw_slab_base()
  let cap = raw_slab_capacity()
  if cap < W1_OUT_BYTES || w1_world_ref.val.length() < W1_OUT_FLOATS {
    return -1
  }
  let world = w1_world_ref.val
  for i = 0; i < W1_OUT_FLOATS; i = i + 1 {
    raw_slab_write_f32(base + i * 4, world[i])
  }
  W1_OUT_BYTES
}

///|
/// Fused W1 compute + pack in a single boundary crossing. Returns packed byte count.
pub fn w1_step(frame_idx : Int32) -> Int32 {
  if w1_compute(frame_idx) < 0 {
    return -1
  }
  w1_pack()
}

// ============================================================================
// W2: 100 skinned rigs × 64 joints palette composition with inverse bind matrices
// ============================================================================

///|
let w2_ready : Ref[Bool] = { val: false, }

///|
let w2_joint_parent : Ref[FixedArray[Int32]] = { val: FixedArray::make(0, -1), }

///|
let w2_bind_world : Ref[FixedArray[Float]] = {
  val: FixedArray::make(0, (0.0 : Float)),
}

///|
let w2_inv_bind : Ref[FixedArray[Float]] = {
  val: FixedArray::make(0, (0.0 : Float)),
}

///|
/// Clip keyframe tables: `2 clips * 8 keyframes * 64 joints * 10 floats (tx,ty,tz,qx,qy,qz,qw,sx,sy,sz)`.
let w2_clips : Ref[FixedArray[Float]] = {
  val: FixedArray::make(0, (0.0 : Float)),
}

///|
let w2_rig_phase : Ref[FixedArray[Float]] = {
  val: FixedArray::make(0, (0.0 : Float)),
}

///|
let w2_rig_blend : Ref[FixedArray[Float]] = {
  val: FixedArray::make(0, (0.0 : Float)),
}

///|
let w2_scratch_local : FixedArray[Float] = FixedArray::make(16, (0.0 : Float))

///|
let w2_scratch_world : Ref[FixedArray[Float]] = {
  val: FixedArray::make(0, (0.0 : Float)),
}

///|
let w2_palette_out : Ref[FixedArray[Float]] = {
  val: FixedArray::make(0, (0.0 : Float)),
}

///|
/// Initializes W2's 64-joint skeleton topology, exact inverse bind matrices,
/// 2 animation clips × 8 keyframes, and 100 rig parameters.
pub fn w2_init() -> Int32 {
  let base = raw_slab_reserve(SLAB_DEFAULT_BYTES)
  if base < 0 {
    return -1
  }
  let joints = W2_JOINTS_PER_RIG
  let clip_floats = 2 * W2_KEYFRAME_COUNT * joints * 10
  if w2_joint_parent.val.length() != joints {
    w2_joint_parent.val = FixedArray::make(joints, -1)
    w2_bind_world.val = FixedArray::make(joints * 16, (0.0 : Float))
    w2_inv_bind.val = FixedArray::make(joints * 16, (0.0 : Float))
    w2_clips.val = FixedArray::make(clip_floats, (0.0 : Float))
    w2_rig_phase.val = FixedArray::make(W2_RIG_COUNT, (0.0 : Float))
    w2_rig_blend.val = FixedArray::make(W2_RIG_COUNT, (0.0 : Float))
    w2_scratch_world.val = FixedArray::make(joints * 16, (0.0 : Float))
    w2_palette_out.val = FixedArray::make(W2_OUT_FLOATS, (0.0 : Float))
  }
  let jp = w2_joint_parent.val
  for j = 0; j < joints; j = j + 1 {
    jp[j] = if j == 0 {
      -1
    } else if j <= 5 {
      j - 1
    } else if j == 6 {
      0
    } else if j < 18 {
      j - 1
    } else if j == 18 {
      0
    } else if j < 30 {
      j - 1
    } else if j == 30 {
      5
    } else if j < 46 {
      j - 1
    } else if j == 46 {
      5
    } else if j < 62 {
      j - 1
    } else if j == 62 {
      5
    } else {
      62
    }
  }

  let bind_w = w2_bind_world.val
  let inv_b = w2_inv_bind.val
  let loc = w2_scratch_local
  let mut rng = W2_SEED
  let eps : Float = Float::from_double(1.0e-12)
  let one : Float = 1.0
  let step_len : Float = Float::from_double(0.18)

  // Compute bind pose world matrices and exact affine inverses
  for j = 0; j < joints; j = j + 1 {
    rng = xorshift32(rng)
    let bx = u32_to_signed_f32(rng) * Float::from_double(0.08)
    rng = xorshift32(rng)
    let by = step_len + u32_to_unit_f32(rng) * Float::from_double(0.06)
    rng = xorshift32(rng)
    let bz = u32_to_signed_f32(rng) * Float::from_double(0.08)
    rng = xorshift32(rng)
    let qx = u32_to_signed_f32(rng) * Float::from_double(0.15)
    rng = xorshift32(rng)
    let qy = u32_to_signed_f32(rng) * Float::from_double(0.15)
    rng = xorshift32(rng)
    let qz = u32_to_signed_f32(rng) * Float::from_double(0.15)
    let qw : Float = 1.0
    let ql = (qx * qx + qy * qy + qz * qz + qw * qw).sqrt()
    let iq = if ql > eps { one / ql } else { one }
    let p = jp[j]
    if p < 0 {
      mat4_from_trs_into(
        bind_w,
        j * 16,
        bx,
        by,
        bz,
        qx * iq,
        qy * iq,
        qz * iq,
        qw * iq,
        one,
        one,
        one,
      )
    } else {
      mat4_from_trs_into(
        loc,
        0,
        bx,
        by,
        bz,
        qx * iq,
        qy * iq,
        qz * iq,
        qw * iq,
        one,
        one,
        one,
      )
      mat4_mul_into(bind_w, j * 16, bind_w, p * 16, loc, 0)
    }
    if !mat4_invert_affine_into(inv_b, j * 16, bind_w, j * 16) {
      return -2
    }
  }

  // Generate 2 clips × 8 keyframes × 64 joints
  let clips = w2_clips.val
  for c = 0; c < 2; c = c + 1 {
    for k = 0; k < W2_KEYFRAME_COUNT; k = k + 1 {
      let kf_phase = Float::from_int(k) * Float::from_double(0.7853981633974483)
      for j = 0; j < joints; j = j + 1 {
        let off = ((c * W2_KEYFRAME_COUNT + k) * joints + j) * 10
        let j_f = Float::from_int(j + 1) * Float::from_double(0.07)
        let c_sign : Float = if c == 0 { 1.0 } else { -1.0 }
        let tx = fast_sin_f32(kf_phase + j_f) *
          Float::from_double(0.05) *
          c_sign
        let ty = step_len +
          fast_cos_f32(kf_phase + j_f) * Float::from_double(0.03)
        let tz = fast_sin_f32(kf_phase * (2.0 : Float) - j_f) *
          Float::from_double(0.04)
        let rx = fast_sin_f32(kf_phase + j_f * (1.3 : Float)) *
          Float::from_double(0.28) *
          c_sign
        let ry = fast_cos_f32(kf_phase - j_f * (0.9 : Float)) *
          Float::from_double(0.22)
        let rz = fast_sin_f32(kf_phase * (0.5 : Float) + j_f) *
          Float::from_double(0.18)
        let rw : Float = 1.0
        let rl = (rx * rx + ry * ry + rz * rz + rw * rw).sqrt()
        let ir = if rl > eps { one / rl } else { one }
        let sc = one + fast_sin_f32(kf_phase) * Float::from_double(0.02)
        clips[off + 0] = tx
        clips[off + 1] = ty
        clips[off + 2] = tz
        clips[off + 3] = rx * ir
        clips[off + 4] = ry * ir
        clips[off + 5] = rz * ir
        clips[off + 6] = rw * ir
        clips[off + 7] = sc
        clips[off + 8] = sc
        clips[off + 9] = sc
      }
    }
  }

  let r_phase = w2_rig_phase.val
  let r_blend = w2_rig_blend.val
  for r = 0; r < W2_RIG_COUNT; r = r + 1 {
    rng = xorshift32(rng)
    r_phase[r] = u32_to_unit_f32(rng) * Float::from_int(W2_KEYFRAME_COUNT)
    rng = xorshift32(rng)
    r_blend[r] = u32_to_unit_f32(rng)
  }

  w2_ready.val = true
  W2_RIG_COUNT * W2_JOINTS_PER_RIG
}

///|
/// Computes 100 skinned rig joint palettes (`6,400` mat4s = `102,400` floats).
pub fn w2_compute(frame_idx : Int32) -> Int32 {
  if !w2_ready.val {
    if w2_init() < 0 {
      return -1
    }
  }
  let jp = w2_joint_parent.val
  let inv_b = w2_inv_bind.val
  let clips = w2_clips.val
  let r_phase = w2_rig_phase.val
  let r_blend = w2_rig_blend.val
  let world = w2_scratch_world.val
  let loc = w2_scratch_local
  let out = w2_palette_out.val

  let joints = W2_JOINTS_PER_RIG
  let kf_cnt = W2_KEYFRAME_COUNT
  let kf_f = Float::from_int(kf_cnt)
  let clip_stride = kf_cnt * joints * 10
  let fmod = (frame_idx % 600 + 600) % 600
  let t_base = Float::from_int(fmod) * Float::from_double(0.125)
  let one : Float = 1.0
  let eps : Float = Float::from_double(1.0e-12)

  for r = 0; r < W2_RIG_COUNT; r = r + 1 {
    // Rational sample time wrapped into [0, kf_cnt)
    let raw_t = t_base + r_phase[r]
    let wraps = (raw_t / kf_f).floor()
    let mut sample_t = raw_t - wraps * kf_f
    if sample_t < (0.0 : Float) {
      sample_t = sample_t + kf_f
    }
    let k0_raw = sample_t.floor().to_int()
    let k0 = (k0_raw % kf_cnt + kf_cnt) % kf_cnt
    let k1 = (k0 + 1) % kf_cnt
    let alpha = sample_t - Float::from_int(k0_raw)

    // Guarded clip blend weight clamped to [0, 1]
    let bw_raw = r_blend[r] +
      fast_sin_f32(
        t_base * Float::from_double(0.25) +
        Float::from_int(r) * Float::from_double(0.1),
      ) *
      Float::from_double(0.25)
    let bw = bw_raw.clamp(min=(0.0 : Float), max=one)
    let inv_bw = one - bw
    let inv_a = one - alpha

    let a0_base = k0 * joints * 10
    let a1_base = k1 * joints * 10
    let b0_base = clip_stride + a0_base
    let b1_base = clip_stride + a1_base
    let rig_out_base = r * joints * 16

    for j = 0; j < joints; j = j + 1 {
      let j10 = j * 10
      let oa0 = a0_base + j10
      let oa1 = a1_base + j10
      let ob0 = b0_base + j10
      let ob1 = b1_base + j10

      // Sample Clip A (nlerp with shortest-arc hemisphere check)
      let atx = clips[oa0 + 0] * inv_a + clips[oa1 + 0] * alpha
      let aty = clips[oa0 + 1] * inv_a + clips[oa1 + 1] * alpha
      let atz = clips[oa0 + 2] * inv_a + clips[oa1 + 2] * alpha
      let dot_a = clips[oa0 + 3] * clips[oa1 + 3] +
        clips[oa0 + 4] * clips[oa1 + 4] +
        clips[oa0 + 5] * clips[oa1 + 5] +
        clips[oa0 + 6] * clips[oa1 + 6]
      let sa : Float = if dot_a < (0.0 : Float) { -alpha } else { alpha }
      let mut aqx = clips[oa0 + 3] * inv_a + clips[oa1 + 3] * sa
      let mut aqy = clips[oa0 + 4] * inv_a + clips[oa1 + 4] * sa
      let mut aqz = clips[oa0 + 5] * inv_a + clips[oa1 + 5] * sa
      let mut aqw = clips[oa0 + 6] * inv_a + clips[oa1 + 6] * sa
      let al = (aqx * aqx + aqy * aqy + aqz * aqz + aqw * aqw).sqrt()
      let ial = if al > eps { one / al } else { one }
      aqx = aqx * ial
      aqy = aqy * ial
      aqz = aqz * ial
      aqw = aqw * ial
      let asx = clips[oa0 + 7] * inv_a + clips[oa1 + 7] * alpha
      let asy = clips[oa0 + 8] * inv_a + clips[oa1 + 8] * alpha
      let asz = clips[oa0 + 9] * inv_a + clips[oa1 + 9] * alpha

      // Sample Clip B (nlerp with shortest-arc hemisphere check)
      let btx = clips[ob0 + 0] * inv_a + clips[ob1 + 0] * alpha
      let bty = clips[ob0 + 1] * inv_a + clips[ob1 + 1] * alpha
      let btz = clips[ob0 + 2] * inv_a + clips[ob1 + 2] * alpha
      let dot_b = clips[ob0 + 3] * clips[ob1 + 3] +
        clips[ob0 + 4] * clips[ob1 + 4] +
        clips[ob0 + 5] * clips[ob1 + 5] +
        clips[ob0 + 6] * clips[ob1 + 6]
      let sb : Float = if dot_b < (0.0 : Float) { -alpha } else { alpha }
      let mut bqx = clips[ob0 + 3] * inv_a + clips[ob1 + 3] * sb
      let mut bqy = clips[ob0 + 4] * inv_a + clips[ob1 + 4] * sb
      let mut bqz = clips[ob0 + 5] * inv_a + clips[ob1 + 5] * sb
      let mut bqw = clips[ob0 + 6] * inv_a + clips[ob1 + 6] * sb
      let bl = (bqx * bqx + bqy * bqy + bqz * bqz + bqw * bqw).sqrt()
      let ibl = if bl > eps { one / bl } else { one }
      bqx = bqx * ibl
      bqy = bqy * ibl
      bqz = bqz * ibl
      bqw = bqw * ibl
      let bsx = clips[ob0 + 7] * inv_a + clips[ob1 + 7] * alpha
      let bsy = clips[ob0 + 8] * inv_a + clips[ob1 + 8] * alpha
      let bsz = clips[ob0 + 9] * inv_a + clips[ob1 + 9] * alpha

      // Blend Clip A and Clip B
      let tx = atx * inv_bw + btx * bw
      let ty = aty * inv_bw + bty * bw
      let tz = atz * inv_bw + btz * bw
      let dot_ab = aqx * bqx + aqy * bqy + aqz * bqz + aqw * bqw
      let sbw : Float = if dot_ab < (0.0 : Float) { -bw } else { bw }
      let mut qx = aqx * inv_bw + bqx * sbw
      let mut qy = aqy * inv_bw + bqy * sbw
      let mut qz = aqz * inv_bw + bqz * sbw
      let mut qw = aqw * inv_bw + bqw * sbw
      let ql = (qx * qx + qy * qy + qz * qz + qw * qw).sqrt()
      let iql = if ql > eps { one / ql } else { one }
      qx = qx * iql
      qy = qy * iql
      qz = qz * iql
      qw = qw * iql
      let sx = asx * inv_bw + bsx * bw
      let sy = asy * inv_bw + bsy * bw
      let sz = asz * inv_bw + bsz * bw

      let j16 = j * 16
      let p = jp[j]
      if p < 0 {
        mat4_from_trs_into(world, j16, tx, ty, tz, qx, qy, qz, qw, sx, sy, sz)
      } else {
        mat4_from_trs_into(loc, 0, tx, ty, tz, qx, qy, qz, qw, sx, sy, sz)
        mat4_mul_into(world, j16, world, p * 16, loc, 0)
      }
      // Skinning matrix = world[j] * inv_bind[j]
      mat4_mul_into(out, rig_out_base + j16, world, j16, inv_b, j16)
    }
  }
  W2_OUT_FLOATS
}

///|
/// Packs `w2_palette_out` (`102,400` f32s = `409,600` bytes) into staging slab at offset 0.
pub fn w2_pack() -> Int32 {
  let base = raw_slab_base()
  let cap = raw_slab_capacity()
  if cap < W2_OUT_BYTES || w2_palette_out.val.length() < W2_OUT_FLOATS {
    return -1
  }
  let out = w2_palette_out.val
  for i = 0; i < W2_OUT_FLOATS; i = i + 1 {
    raw_slab_write_f32(base + i * 4, out[i])
  }
  W2_OUT_BYTES
}

///|
/// Fused W2 compute + pack. Returns packed byte count.
pub fn w2_step(frame_idx : Int32) -> Int32 {
  if w2_compute(frame_idx) < 0 {
    return -1
  }
  w2_pack()
}

// ============================================================================
// W3: 64^3 deterministic voxel chunk mesher (pure integer, bit-exact)
// ============================================================================

///|
let w3_ready : Ref[Bool] = { val: false, }

///|
let w3_voxels : Ref[FixedArray[Byte]] = { val: FixedArray::make(0, b'\x00'), }

///|
let w3_verts : Ref[FixedArray[UInt32]] = { val: FixedArray::make(0, 0U), }

///|
let w3_indices : Ref[FixedArray[UInt32]] = { val: FixedArray::make(0, 0U), }

///|
let w3_last_quads : Ref[Int32] = { val: 0, }

///|
fn voxel_hash(x : Int32, y : Int32, z : Int32, seed : UInt32) -> UInt32 {
  let mut h = seed ^ (x.reinterpret_as_uint() * 374761393U)
  h = h ^ (y.reinterpret_as_uint() * 668265263U)
  h = h ^ (z.reinterpret_as_uint() * 2147483647U)
  h = (h ^ (h >> 13)) * 1274126177U
  h ^ (h >> 16)
}

///|
fn w3_solid_i(
  voxels : FixedArray[Byte],
  x : Int32,
  y : Int32,
  z : Int32,
) -> Int32 {
  if x < 0 || x >= W3_DIM || y < 0 || y >= W3_DIM || z < 0 || z >= W3_DIM {
    return 0
  }
  if voxels[(y << 12) | (z << 6) | x] != b'\x00' {
    1
  } else {
    0
  }
}

///|
/// Initializes the deterministic `64^3` voxel chunk and flat vertex/index workspaces.
pub fn w3_init() -> Int32 {
  let base = raw_slab_reserve(SLAB_DEFAULT_BYTES)
  if base < 0 {
    return -1
  }
  if w3_voxels.val.length() != W3_VOLUME {
    w3_voxels.val = FixedArray::make(W3_VOLUME, b'\x00')
    w3_verts.val = FixedArray::make(W3_MAX_QUADS * 8, 0U)
    w3_indices.val = FixedArray::make(W3_MAX_QUADS * 6, 0U)
  }
  let vox = w3_voxels.val
  for z = 0; z < W3_DIM; z = z + 1 {
    for x = 0; x < W3_DIM; x = x + 1 {
      // Deterministic terraced heightfield in [18, 42]
      let h1 = ((x * 3 + z * 5) & 15) - 7
      let h2 = ((x * 7 - z * 3) & 7) - 3
      let ridge = (voxel_hash(x >> 2, 0, z >> 2, W3_SEED) & 7U).reinterpret_as_int()
      let mut height = 24 + (h1 >> 1) + (h2 >> 1) + ridge
      if height < 14 {
        height = 14
      } else if height > 48 {
        height = 48
      }
      for y = 0; y < W3_DIM; y = y + 1 {
        let idx = (y << 12) | (z << 6) | x
        if y > height {
          vox[idx] = b'\x00'
        } else if y >= 6 &&
          y <= 26 &&
          (voxel_hash(x >> 1, y >> 1, z >> 1, W3_SEED ^ 0xA5A5U) & 15U) == 0U {
          // Deterministic 2x2x2 cave chambers
          vox[idx] = b'\x00'
        } else if y == height {
          vox[idx] = b'\x03' // grass
        } else if y >= height - 3 {
          vox[idx] = b'\x02' // dirt
        } else if (voxel_hash(x, y, z, W3_SEED) & 31U) == 0U {
          vox[idx] = b'\x04' // ore
        } else {
          vox[idx] = b'\x01' // stone
        }
      }
    }
  }
  w3_ready.val = true
  W3_VOLUME
}

///|
/// Emits 1 quad (4 packed 64-bit vertices + 6 u32 indices) in canonical order.
fn w3_emit_quad(
  verts : FixedArray[UInt32],
  indices : FixedArray[UInt32],
  q : Int32,
  x : Int32,
  y : Int32,
  z : Int32,
  face : Int32,
  block_id : Int32,
  ao0 : Int32,
  ao1 : Int32,
  ao2 : Int32,
  ao3 : Int32,
) -> Unit {
  // 4 corner offsets per face (+X, -X, +Y, -Y, +Z, -Z)
  let (c0x, c0y, c0z, c1x, c1y, c1z, c2x, c2y, c2z, c3x, c3y, c3z) = match
    face {
    0 => (x + 1, y, z, x + 1, y + 1, z, x + 1, y + 1, z + 1, x + 1, y, z + 1)
    1 => (x, y, z + 1, x, y + 1, z + 1, x, y + 1, z, x, y, z)
    2 => (x, y + 1, z, x, y + 1, z + 1, x + 1, y + 1, z + 1, x + 1, y + 1, z)
    3 => (x, y, z + 1, x, y, z, x + 1, y, z, x + 1, y, z + 1)
    4 => (x, y, z + 1, x + 1, y, z + 1, x + 1, y + 1, z + 1, x, y + 1, z + 1)
    _ => (x + 1, y, z, x, y, z, x, y + 1, z, x + 1, y + 1, z)
  }
  let v_base = q * 8
  let f_bits = (face & 7) << 21
  let b_u = (block_id & 0xFFFF).reinterpret_as_uint()
  verts[v_base + 0] = ((c0x & 0x7F) |
  ((c0y & 0x7F) << 7) |
  ((c0z & 0x7F) << 14) |
  f_bits |
  ((ao0 & 3) << 24)).reinterpret_as_uint()
  verts[v_base + 1] = b_u | (0U << 16)
  verts[v_base + 2] = ((c1x & 0x7F) |
  ((c1y & 0x7F) << 7) |
  ((c1z & 0x7F) << 14) |
  f_bits |
  ((ao1 & 3) << 24)).reinterpret_as_uint()
  verts[v_base + 3] = b_u | (1U << 16)
  verts[v_base + 4] = ((c2x & 0x7F) |
  ((c2y & 0x7F) << 7) |
  ((c2z & 0x7F) << 14) |
  f_bits |
  ((ao2 & 3) << 24)).reinterpret_as_uint()
  verts[v_base + 5] = b_u | (2U << 16)
  verts[v_base + 6] = ((c3x & 0x7F) |
  ((c3y & 0x7F) << 7) |
  ((c3z & 0x7F) << 14) |
  f_bits |
  ((ao3 & 3) << 24)).reinterpret_as_uint()
  verts[v_base + 7] = b_u | (3U << 16)

  let i_base = q * 6
  let v0 = (q * 4).reinterpret_as_uint()
  if ao0 + ao2 > ao1 + ao3 {
    indices[i_base + 0] = v0
    indices[i_base + 1] = v0 + 1U
    indices[i_base + 2] = v0 + 2U
    indices[i_base + 3] = v0
    indices[i_base + 4] = v0 + 2U
    indices[i_base + 5] = v0 + 3U
  } else {
    indices[i_base + 0] = v0 + 1U
    indices[i_base + 1] = v0 + 2U
    indices[i_base + 2] = v0 + 3U
    indices[i_base + 3] = v0 + 1U
    indices[i_base + 4] = v0 + 3U
    indices[i_base + 5] = v0
  }
}

///|
/// Meshes the `64^3` voxel chunk deterministically (`y, z, x`, faces `0..5`).
/// `variant` selects an optional single-block deterministic mutation (`0` = canonical).
/// Returns emitted quad count.
pub fn w3_compute(variant : Int32) -> Int32 {
  if !w3_ready.val {
    if w3_init() < 0 {
      return -1
    }
  }
  let vox = w3_voxels.val
  let verts = w3_verts.val
  let indices = w3_indices.val

  // Apply deterministic single-voxel toggle if variant > 0 (restored after meshing)
  let mut saved_idx = -1
  let mut saved_val = b'\x00'
  if variant > 0 {
    let vx = (variant * 13) & 63
    let vz = (variant * 29) & 63
    let vy = 20 + (variant & 7)
    saved_idx = (vy << 12) | (vz << 6) | vx
    saved_val = vox[saved_idx]
    vox[saved_idx] = if saved_val == b'\x00' { b'\x05' } else { b'\x00' }
  }

  let mut q = 0
  for y = 0; y < W3_DIM; y = y + 1 {
    let y_off = y << 12
    for z = 0; z < W3_DIM; z = z + 1 {
      let yz_off = y_off | (z << 6)
      for x = 0; x < W3_DIM; x = x + 1 {
        let blk = vox[yz_off | x].to_int()
        if blk == 0 {
          continue
        }
        // Face 0: +X
        if q < W3_MAX_QUADS && (x == 63 || vox[yz_off | (x + 1)] == b'\x00') {
          let a0 = w3_solid_i(vox, x + 1, y - 1, z) +
            w3_solid_i(vox, x + 1, y, z - 1)
          let a1 = w3_solid_i(vox, x + 1, y + 1, z) +
            w3_solid_i(vox, x + 1, y, z - 1)
          let a2 = w3_solid_i(vox, x + 1, y + 1, z) +
            w3_solid_i(vox, x + 1, y, z + 1)
          let a3 = w3_solid_i(vox, x + 1, y - 1, z) +
            w3_solid_i(vox, x + 1, y, z + 1)
          w3_emit_quad(
            verts,
            indices,
            q,
            x,
            y,
            z,
            0,
            blk,
            3 - a0,
            3 - a1,
            3 - a2,
            3 - a3,
          )
          q = q + 1
        }
        // Face 1: -X
        if q < W3_MAX_QUADS && (x == 0 || vox[yz_off | (x - 1)] == b'\x00') {
          let a0 = w3_solid_i(vox, x - 1, y - 1, z) +
            w3_solid_i(vox, x - 1, y, z + 1)
          let a1 = w3_solid_i(vox, x - 1, y + 1, z) +
            w3_solid_i(vox, x - 1, y, z + 1)
          let a2 = w3_solid_i(vox, x - 1, y + 1, z) +
            w3_solid_i(vox, x - 1, y, z - 1)
          let a3 = w3_solid_i(vox, x - 1, y - 1, z) +
            w3_solid_i(vox, x - 1, y, z - 1)
          w3_emit_quad(
            verts,
            indices,
            q,
            x,
            y,
            z,
            1,
            blk,
            3 - a0,
            3 - a1,
            3 - a2,
            3 - a3,
          )
          q = q + 1
        }
        // Face 2: +Y
        if q < W3_MAX_QUADS &&
          (y == 63 || vox[((y + 1) << 12) | (z << 6) | x] == b'\x00') {
          let a0 = w3_solid_i(vox, x - 1, y + 1, z) +
            w3_solid_i(vox, x, y + 1, z - 1)
          let a1 = w3_solid_i(vox, x - 1, y + 1, z) +
            w3_solid_i(vox, x, y + 1, z + 1)
          let a2 = w3_solid_i(vox, x + 1, y + 1, z) +
            w3_solid_i(vox, x, y + 1, z + 1)
          let a3 = w3_solid_i(vox, x + 1, y + 1, z) +
            w3_solid_i(vox, x, y + 1, z - 1)
          w3_emit_quad(
            verts,
            indices,
            q,
            x,
            y,
            z,
            2,
            blk,
            3 - a0,
            3 - a1,
            3 - a2,
            3 - a3,
          )
          q = q + 1
        }
        // Face 3: -Y
        if q < W3_MAX_QUADS &&
          (y == 0 || vox[((y - 1) << 12) | (z << 6) | x] == b'\x00') {
          let a0 = w3_solid_i(vox, x - 1, y - 1, z) +
            w3_solid_i(vox, x, y - 1, z + 1)
          let a1 = w3_solid_i(vox, x - 1, y - 1, z) +
            w3_solid_i(vox, x, y - 1, z - 1)
          let a2 = w3_solid_i(vox, x + 1, y - 1, z) +
            w3_solid_i(vox, x, y - 1, z - 1)
          let a3 = w3_solid_i(vox, x + 1, y - 1, z) +
            w3_solid_i(vox, x, y - 1, z + 1)
          w3_emit_quad(
            verts,
            indices,
            q,
            x,
            y,
            z,
            3,
            blk,
            3 - a0,
            3 - a1,
            3 - a2,
            3 - a3,
          )
          q = q + 1
        }
        // Face 4: +Z
        if q < W3_MAX_QUADS &&
          (z == 63 || vox[y_off | ((z + 1) << 6) | x] == b'\x00') {
          let a0 = w3_solid_i(vox, x - 1, y, z + 1) +
            w3_solid_i(vox, x, y - 1, z + 1)
          let a1 = w3_solid_i(vox, x + 1, y, z + 1) +
            w3_solid_i(vox, x, y - 1, z + 1)
          let a2 = w3_solid_i(vox, x + 1, y, z + 1) +
            w3_solid_i(vox, x, y + 1, z + 1)
          let a3 = w3_solid_i(vox, x - 1, y, z + 1) +
            w3_solid_i(vox, x, y + 1, z + 1)
          w3_emit_quad(
            verts,
            indices,
            q,
            x,
            y,
            z,
            4,
            blk,
            3 - a0,
            3 - a1,
            3 - a2,
            3 - a3,
          )
          q = q + 1
        }
        // Face 5: -Z
        if q < W3_MAX_QUADS &&
          (z == 0 || vox[y_off | ((z - 1) << 6) | x] == b'\x00') {
          let a0 = w3_solid_i(vox, x + 1, y, z - 1) +
            w3_solid_i(vox, x, y - 1, z - 1)
          let a1 = w3_solid_i(vox, x - 1, y, z - 1) +
            w3_solid_i(vox, x, y - 1, z - 1)
          let a2 = w3_solid_i(vox, x - 1, y, z - 1) +
            w3_solid_i(vox, x, y + 1, z - 1)
          let a3 = w3_solid_i(vox, x + 1, y, z - 1) +
            w3_solid_i(vox, x, y + 1, z - 1)
          w3_emit_quad(
            verts,
            indices,
            q,
            x,
            y,
            z,
            5,
            blk,
            3 - a0,
            3 - a1,
            3 - a2,
            3 - a3,
          )
          q = q + 1
        }
      }
    }
  }

  if saved_idx >= 0 {
    vox[saved_idx] = saved_val
  }
  w3_last_quads.val = q
  q
}

///|
/// Packs W3's contiguous vertex span (`quads * 32` B) followed immediately by
/// its index span (`quads * 24` B) into the staging slab at offset 0.
pub fn w3_pack() -> Int32 {
  let q = w3_last_quads.val
  let vert_words = q * 8
  let idx_words = q * 6
  let total_bytes = (vert_words + idx_words) * 4
  let base = raw_slab_base()
  let cap = raw_slab_capacity()
  if total_bytes < 0 || total_bytes > cap {
    return -1
  }
  let verts = w3_verts.val
  let indices = w3_indices.val
  for i = 0; i < vert_words; i = i + 1 {
    raw_slab_write_u32(base + i * 4, verts[i].reinterpret_as_int())
  }
  let idx_byte_base = base + vert_words * 4
  for i = 0; i < idx_words; i = i + 1 {
    raw_slab_write_u32(idx_byte_base + i * 4, indices[i].reinterpret_as_int())
  }
  total_bytes
}

///|
/// Fused W3 compute + pack. Returns packed byte count.
pub fn w3_step(variant : Int32) -> Int32 {
  if w3_compute(variant) < 0 {
    return -1
  }
  w3_pack()
}

///|
pub fn w3_quad_count() -> Int32 {
  w3_last_quads.val
}

// ============================================================================
// W4: 100,000 fixed-step particle updates (deterministic PRNG + packed float buffer)
// ============================================================================

///|
let w4_ready : Ref[Bool] = { val: false, }

///|
let w4_px : Ref[FixedArray[Float]] = {
  val: FixedArray::make(0, (0.0 : Float)),
}

///|
let w4_py : Ref[FixedArray[Float]] = {
  val: FixedArray::make(0, (0.0 : Float)),
}

///|
let w4_pz : Ref[FixedArray[Float]] = {
  val: FixedArray::make(0, (0.0 : Float)),
}

///|
let w4_vx : Ref[FixedArray[Float]] = {
  val: FixedArray::make(0, (0.0 : Float)),
}

///|
let w4_vy : Ref[FixedArray[Float]] = {
  val: FixedArray::make(0, (0.0 : Float)),
}

///|
let w4_vz : Ref[FixedArray[Float]] = {
  val: FixedArray::make(0, (0.0 : Float)),
}

///|
let w4_age : Ref[FixedArray[Float]] = {
  val: FixedArray::make(0, (0.0 : Float)),
}

///|
let w4_max_life : Ref[FixedArray[Float]] = {
  val: FixedArray::make(0, (1.0 : Float)),
}

///|
let w4_out : Ref[FixedArray[Float]] = {
  val: FixedArray::make(0, (0.0 : Float)),
}

///|
let w4_rng : Ref[UInt32] = { val: W4_SEED, }

///|
/// Initializes / resets all 100,000 particles deterministically from `seed`.
pub fn w4_init(seed : UInt32) -> Int32 {
  let base = raw_slab_reserve(SLAB_DEFAULT_BYTES)
  if base < 0 {
    return -1
  }
  let n = W4_PARTICLE_COUNT
  if w4_px.val.length() != n {
    w4_px.val = FixedArray::make(n, (0.0 : Float))
    w4_py.val = FixedArray::make(n, (0.0 : Float))
    w4_pz.val = FixedArray::make(n, (0.0 : Float))
    w4_vx.val = FixedArray::make(n, (0.0 : Float))
    w4_vy.val = FixedArray::make(n, (0.0 : Float))
    w4_vz.val = FixedArray::make(n, (0.0 : Float))
    w4_age.val = FixedArray::make(n, (0.0 : Float))
    w4_max_life.val = FixedArray::make(n, (1.0 : Float))
    w4_out.val = FixedArray::make(W4_OUT_FLOATS, (0.0 : Float))
  }
  let px = w4_px.val
  let py = w4_py.val
  let pz = w4_pz.val
  let vx = w4_vx.val
  let vy = w4_vy.val
  let vz = w4_vz.val
  let age = w4_age.val
  let max_life = w4_max_life.val

  let mut rng = if seed == 0U { W4_SEED } else { seed }
  let two : Float = 2.0
  let three : Float = 3.0
  let four : Float = 4.0
  let five : Float = 5.0
  let one : Float = 1.0
  for i = 0; i < n; i = i + 1 {
    rng = xorshift32(rng)
    px[i] = u32_to_signed_f32(rng) * two
    rng = xorshift32(rng)
    py[i] = u32_to_unit_f32(rng) * four
    rng = xorshift32(rng)
    pz[i] = u32_to_signed_f32(rng) * two
    rng = xorshift32(rng)
    vx[i] = u32_to_signed_f32(rng) * three
    rng = xorshift32(rng)
    vy[i] = two + u32_to_unit_f32(rng) * five
    rng = xorshift32(rng)
    vz[i] = u32_to_signed_f32(rng) * three
    rng = xorshift32(rng)
    let ml = one + u32_to_unit_f32(rng) * three
    max_life[i] = ml
    rng = xorshift32(rng)
    age[i] = u32_to_unit_f32(rng) * ml
  }
  w4_rng.val = rng
  w4_ready.val = true
  n
}

///|
/// Advances all 100,000 particles by `steps` fixed timesteps (`dt = 1/60`) and writes
/// packed `(px, py, pz, life_ratio)` floats into `w4_out`.
pub fn w4_compute(steps : Int32) -> Int32 {
  if !w4_ready.val {
    if w4_init(W4_SEED) < 0 {
      return -1
    }
  }
  let px = w4_px.val
  let py = w4_py.val
  let pz = w4_pz.val
  let vx = w4_vx.val
  let vy = w4_vy.val
  let vz = w4_vz.val
  let age = w4_age.val
  let max_life = w4_max_life.val
  let out = w4_out.val
  let mut rng = w4_rng.val

  let dt : Float = Float::from_double(1.0 / 60.0)
  let grav_dt : Float = Float::from_double(-9.81) * dt
  let drag : Float = Float::from_double(0.995)
  let bounce : Float = Float::from_double(-0.6)
  let friction : Float = Float::from_double(0.85)
  let zero : Float = 0.0
  let one : Float = 1.0
  let two : Float = 2.0
  let three : Float = 3.0
  let five : Float = 5.0
  let half : Float = 0.5
  let n_steps = if steps <= 0 { 1 } else { steps }

  for s = 0; s < n_steps; s = s + 1 {
    let write_out = s == n_steps - 1
    for i = 0; i < W4_PARTICLE_COUNT; i = i + 1 {
      let a = age[i] + dt
      let ml = max_life[i]
      if a >= ml {
        rng = xorshift32(rng)
        let npx = u32_to_signed_f32(rng) * half
        rng = xorshift32(rng)
        let npz = u32_to_signed_f32(rng) * half
        rng = xorshift32(rng)
        let nvx = u32_to_signed_f32(rng) * three
        rng = xorshift32(rng)
        let nvy = two + u32_to_unit_f32(rng) * five
        rng = xorshift32(rng)
        let nvz = u32_to_signed_f32(rng) * three
        rng = xorshift32(rng)
        let nml = one + u32_to_unit_f32(rng) * three
        px[i] = npx
        py[i] = zero
        pz[i] = npz
        vx[i] = nvx
        vy[i] = nvy
        vz[i] = nvz
        age[i] = zero
        max_life[i] = nml
        if write_out {
          let o = i * 4
          out[o + 0] = npx
          out[o + 1] = zero
          out[o + 2] = npz
          out[o + 3] = one
        }
      } else {
        let mut cvx = vx[i] * drag
        let mut cvy = (vy[i] + grav_dt) * drag
        let mut cvz = vz[i] * drag
        let cpx = px[i] + cvx * dt
        let mut cpy = py[i] + cvy * dt
        let cpz = pz[i] + cvz * dt
        if cpy < zero {
          cpy = zero
          cvy = cvy * bounce
          cvx = cvx * friction
          cvz = cvz * friction
        }
        px[i] = cpx
        py[i] = cpy
        pz[i] = cpz
        vx[i] = cvx
        vy[i] = cvy
        vz[i] = cvz
        age[i] = a
        if write_out {
          let o = i * 4
          out[o + 0] = cpx
          out[o + 1] = cpy
          out[o + 2] = cpz
          out[o + 3] = one - a / ml
        }
      }
    }
  }
  w4_rng.val = rng
  W4_OUT_FLOATS
}

///|
/// Packs `w4_out` (`400,000` f32s = `1,600,000` bytes) into staging slab at offset 0.
pub fn w4_pack() -> Int32 {
  let base = raw_slab_base()
  let cap = raw_slab_capacity()
  if cap < W4_OUT_BYTES || w4_out.val.length() < W4_OUT_FLOATS {
    return -1
  }
  let out = w4_out.val
  for i = 0; i < W4_OUT_FLOATS; i = i + 1 {
    raw_slab_write_f32(base + i * 4, out[i])
  }
  W4_OUT_BYTES
}

///|
/// Fused W4 compute + pack. Returns packed byte count.
pub fn w4_step(steps : Int32) -> Int32 {
  if w4_compute(steps) < 0 {
    return -1
  }
  w4_pack()
}

// ============================================================================
// Staging feasibility probe helpers (SWB4-067)
// ============================================================================

///|
/// Writes a known 256-byte canonical pattern (64 `u32` words) into the staging slab
/// at offset 0 and returns the exact FNV-1a 32-bit checksum for host readback checks.
pub fn probe_staging_write_pattern(word_count : Int32) -> UInt32 {
  let byte_len = word_count * 4
  let base = raw_slab_reserve(
    if byte_len > SLAB_DEFAULT_BYTES {
      byte_len
    } else {
      SLAB_DEFAULT_BYTES
    },
  )
  if base < 0 || word_count <= 0 {
    return 0U
  }
  for i = 0; i < word_count; i = i + 1 {
    let w = (0xA5000000U |
    ((i.reinterpret_as_uint() * 2654435761U) & 0x00FFFFFFU)).reinterpret_as_int()
    raw_slab_write_u32(base + i * 4, w)
  }
  fnv1a_32_slab(0, byte_len)
}

///|
/// Returns a MoonBit managed `FixedArray[Byte]` filled with the canonical probe pattern.
/// On `wasm-gc`, this exposes an opaque WasmGC array reference to JS (NOT a typed byte view),
/// serving as the live negative control for `SWB4-067`.
pub fn probe_opaque_gc_array() -> FixedArray[Byte] {
  let out = FixedArray::make(256, b'\x00')
  for i = 0; i < 64; i = i + 1 {
    let w = 0xA5000000U |
      ((i.reinterpret_as_uint() * 2654435761U) & 0x00FFFFFFU)
    out[i * 4 + 0] = (w & 0xFFU).reinterpret_as_int().to_byte()
    out[i * 4 + 1] = ((w >> 8) & 0xFFU).reinterpret_as_int().to_byte()
    out[i * 4 + 2] = ((w >> 16) & 0xFFU).reinterpret_as_int().to_byte()
    out[i * 4 + 3] = ((w >> 24) & 0xFFU).reinterpret_as_int().to_byte()
  }
  out
}

///|
/// Exposes slab metadata and target ID (`0=native, 1=js, 2=wasm-gc, 3=wasm`).
pub fn slab_base_offset() -> Int32 {
  raw_slab_base()
}

///|
pub fn slab_capacity_bytes() -> Int32 {
  raw_slab_capacity()
}

///|
pub fn slab_target_id() -> Int32 {
  raw_slab_target_id()
}

///|
pub fn slab_read_f32(rel_off : Int32) -> Float {
  raw_slab_read_f32(raw_slab_base() + rel_off)
}

///|
pub fn slab_read_u32(rel_off : Int32) -> UInt32 {
  raw_slab_read_u32(raw_slab_base() + rel_off).reinterpret_as_uint()
}

///|
pub fn slab_reserve_bytes(capacity_bytes : Int32) -> Int32 {
  raw_slab_reserve(capacity_bytes)
}
