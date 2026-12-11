///|
/// Pure IEEE-754 `Float` (f32) and `UInt` deterministic math utilities for Phase 0
/// benchmarks (`SWB4-061`, `SWB4-062`). Avoids host libm transcendental drift by
/// using pinned polynomial trig over `+`, `-`, `*`, `/`, and IEEE `sqrt`.

///|
pub fn xorshift32(state : UInt32) -> UInt32 {
  let mut x = if state == 0U { 0x9E3779B9U } else { state }
  x = x ^ (x << 13)
  x = x ^ (x >> 17)
  x = x ^ (x << 5)
  x
}

///|
/// Maps a `UInt` deterministically into `[0.0, 1.0)` as `Float` (24-bit mantissa).
pub fn u32_to_unit_f32(u : UInt32) -> Float {
  let m = (u >> 8).reinterpret_as_int()
  Float::from_int(m) * Float::from_double(1.0 / 16777216.0)
}

///|
/// Maps a `UInt` deterministically into `[-1.0, 1.0)` as `Float`.
pub fn u32_to_signed_f32(u : UInt32) -> Float {
  u32_to_unit_f32(u) * (2.0 : Float) - (1.0 : Float)
}

///|
/// Deterministic 7th-order minimax sine in pure `Float` arithmetic (max err < 5e-6).
pub fn fast_sin_f32(x : Float) -> Float {
  let inv_two_pi : Float = Float::from_double(0.15915494309189535)
  let two_pi : Float = Float::from_double(6.283185307179586)
  let pi : Float = Float::from_double(3.141592653589793)
  let half_pi : Float = Float::from_double(1.5707963267948966)
  let scaled = x * inv_two_pi
  let k = if scaled >= (0.0 : Float) {
    (scaled + (0.5 : Float)).trunc()
  } else {
    (scaled - (0.5 : Float)).trunc()
  }
  let mut r = x - k * two_pi
  if r > half_pi {
    r = pi - r
  } else if r < -half_pi {
    r = -pi - r
  }
  let r2 = r * r
  let c3 : Float = Float::from_double(-0.1666666716337204)
  let c5 : Float = Float::from_double(0.008333333767950535)
  let c7 : Float = Float::from_double(-0.00019841270113829523)
  r * ((1.0 : Float) + r2 * (c3 + r2 * (c5 + r2 * c7)))
}

///|
/// Deterministic cosine in pure `Float` arithmetic.
pub fn fast_cos_f32(x : Float) -> Float {
  let half_pi : Float = Float::from_double(1.5707963267948966)
  fast_sin_f32(x + half_pi)
}

///|
/// Writes a column-major 4x4 TRS matrix `T * R(quat) * S` into `dst[off..off+16]`.
/// Caller supplies a normalized quaternion `(qx, qy, qz, qw)`.
pub fn mat4_from_trs_into(
  dst : FixedArray[Float],
  off : Int32,
  tx : Float,
  ty : Float,
  tz : Float,
  qx : Float,
  qy : Float,
  qz : Float,
  qw : Float,
  sx : Float,
  sy : Float,
  sz : Float,
) -> Unit {
  let x2 = qx + qx
  let y2 = qy + qy
  let z2 = qz + qz
  let xx = qx * x2
  let xy = qx * y2
  let xz = qx * z2
  let yy = qy * y2
  let yz = qy * z2
  let zz = qz * z2
  let wx = qw * x2
  let wy = qw * y2
  let wz = qw * z2
  let one : Float = 1.0
  let zero : Float = 0.0
  dst[off + 0] = (one - (yy + zz)) * sx
  dst[off + 1] = (xy + wz) * sx
  dst[off + 2] = (xz - wy) * sx
  dst[off + 3] = zero
  dst[off + 4] = (xy - wz) * sy
  dst[off + 5] = (one - (xx + zz)) * sy
  dst[off + 6] = (yz + wx) * sy
  dst[off + 7] = zero
  dst[off + 8] = (xz + wy) * sz
  dst[off + 9] = (yz - wx) * sz
  dst[off + 10] = (one - (xx + yy)) * sz
  dst[off + 11] = zero
  dst[off + 12] = tx
  dst[off + 13] = ty
  dst[off + 14] = tz
  dst[off + 15] = one
}

///|
/// Column-major 4x4 matrix multiplication: `dst[d_off..] = a[a_off..] * b[b_off..]`.
/// Safe when `dst` aliases neither `a[a_off..]` nor `b[b_off..]`, or copies via locals.
pub fn mat4_mul_into(
  dst : FixedArray[Float],
  d_off : Int32,
  a : FixedArray[Float],
  a_off : Int32,
  b : FixedArray[Float],
  b_off : Int32,
) -> Unit {
  let a00 = a[a_off + 0]
  let a10 = a[a_off + 1]
  let a20 = a[a_off + 2]
  let a30 = a[a_off + 3]
  let a01 = a[a_off + 4]
  let a11 = a[a_off + 5]
  let a21 = a[a_off + 6]
  let a31 = a[a_off + 7]
  let a02 = a[a_off + 8]
  let a12 = a[a_off + 9]
  let a22 = a[a_off + 10]
  let a32 = a[a_off + 11]
  let a03 = a[a_off + 12]
  let a13 = a[a_off + 13]
  let a23 = a[a_off + 14]
  let a33 = a[a_off + 15]

  let b00 = b[b_off + 0]
  let b10 = b[b_off + 1]
  let b20 = b[b_off + 2]
  let b30 = b[b_off + 3]
  dst[d_off + 0] = a00 * b00 + a01 * b10 + a02 * b20 + a03 * b30
  dst[d_off + 1] = a10 * b00 + a11 * b10 + a12 * b20 + a13 * b30
  dst[d_off + 2] = a20 * b00 + a21 * b10 + a22 * b20 + a23 * b30
  dst[d_off + 3] = a30 * b00 + a31 * b10 + a32 * b20 + a33 * b30

  let b01 = b[b_off + 4]
  let b11 = b[b_off + 5]
  let b21 = b[b_off + 6]
  let b31 = b[b_off + 7]
  dst[d_off + 4] = a00 * b01 + a01 * b11 + a02 * b21 + a03 * b31
  dst[d_off + 5] = a10 * b01 + a11 * b11 + a12 * b21 + a13 * b31
  dst[d_off + 6] = a20 * b01 + a21 * b11 + a22 * b21 + a23 * b31
  dst[d_off + 7] = a30 * b01 + a31 * b11 + a32 * b21 + a33 * b31

  let b02 = b[b_off + 8]
  let b12 = b[b_off + 9]
  let b22 = b[b_off + 10]
  let b32 = b[b_off + 11]
  dst[d_off + 8] = a00 * b02 + a01 * b12 + a02 * b22 + a03 * b32
  dst[d_off + 9] = a10 * b02 + a11 * b12 + a12 * b22 + a13 * b32
  dst[d_off + 10] = a20 * b02 + a21 * b12 + a22 * b22 + a23 * b32
  dst[d_off + 11] = a30 * b02 + a31 * b12 + a32 * b22 + a33 * b32

  let b03 = b[b_off + 12]
  let b13 = b[b_off + 13]
  let b23 = b[b_off + 14]
  let b33 = b[b_off + 15]
  dst[d_off + 12] = a00 * b03 + a01 * b13 + a02 * b23 + a03 * b33
  dst[d_off + 13] = a10 * b03 + a11 * b13 + a12 * b23 + a13 * b33
  dst[d_off + 14] = a20 * b03 + a21 * b13 + a22 * b23 + a23 * b33
  dst[d_off + 15] = a30 * b03 + a31 * b13 + a32 * b23 + a33 * b33
}

///|
/// Exact inverse of an affine column-major 4x4 matrix (bottom row `[0, 0, 0, 1]`).
/// Returns `true` on success, `false` if determinant is degenerate.
pub fn mat4_invert_affine_into(
  dst : FixedArray[Float],
  d_off : Int32,
  src : FixedArray[Float],
  s_off : Int32,
) -> Bool {
  let m00 = src[s_off + 0]
  let m10 = src[s_off + 1]
  let m20 = src[s_off + 2]
  let m01 = src[s_off + 4]
  let m11 = src[s_off + 5]
  let m21 = src[s_off + 6]
  let m02 = src[s_off + 8]
  let m12 = src[s_off + 9]
  let m22 = src[s_off + 10]
  let tx = src[s_off + 12]
  let ty = src[s_off + 13]
  let tz = src[s_off + 14]

  let c00 = m11 * m22 - m12 * m21
  let c01 = m12 * m20 - m10 * m22
  let c02 = m10 * m21 - m11 * m20
  let det = m00 * c00 + m01 * c01 + m02 * c02
  let eps : Float = Float::from_double(1.0e-12)
  if det.abs() < eps {
    return false
  }
  let inv_det = (1.0 : Float) / det

  let r00 = c00 * inv_det
  let r01 = (m02 * m21 - m01 * m22) * inv_det
  let r02 = (m01 * m12 - m02 * m11) * inv_det
  let r10 = c01 * inv_det
  let r11 = (m00 * m22 - m02 * m20) * inv_det
  let r12 = (m02 * m10 - m00 * m12) * inv_det
  let r20 = c02 * inv_det
  let r21 = (m01 * m20 - m00 * m21) * inv_det
  let r22 = (m00 * m11 - m01 * m10) * inv_det

  let zero : Float = 0.0
  let one : Float = 1.0
  dst[d_off + 0] = r00
  dst[d_off + 1] = r10
  dst[d_off + 2] = r20
  dst[d_off + 3] = zero
  dst[d_off + 4] = r01
  dst[d_off + 5] = r11
  dst[d_off + 6] = r21
  dst[d_off + 7] = zero
  dst[d_off + 8] = r02
  dst[d_off + 9] = r12
  dst[d_off + 10] = r22
  dst[d_off + 11] = zero
  dst[d_off + 12] = -(r00 * tx + r01 * ty + r02 * tz)
  dst[d_off + 13] = -(r10 * tx + r11 * ty + r12 * tz)
  dst[d_off + 14] = -(r20 * tx + r21 * ty + r22 * tz)
  dst[d_off + 15] = one
  true
}

///|
/// Computes a 32-bit FNV-1a checksum over `byte_len` bytes in the staging slab
/// starting at `base + rel_off`. Used for quick in-module parity assertions.
pub fn fnv1a_32_slab(rel_off : Int32, byte_len : Int32) -> UInt32 {
  let base = raw_slab_base()
  let cap = raw_slab_capacity()
  if rel_off < 0 || byte_len < 0 || rel_off > cap || byte_len > cap - rel_off {
    return 0U
  }
  let mut h : UInt32 = 2166136261U
  let prime : UInt32 = 16777619U
  let abs_start = base + rel_off
  for i = 0; i < byte_len; i = i + 1 {
    let b = raw_slab_read_u8(abs_start + i).reinterpret_as_uint() & 0xFFU
    h = (h ^ b) * prime
  }
  h
}
