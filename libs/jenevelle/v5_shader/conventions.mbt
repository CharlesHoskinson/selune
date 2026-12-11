///|
/// Backend coordinate, clip-space Z, projection, depth reconstruction,
/// render-target V-flip, cube-face orientation, and shadow depth format conventions
/// (`design.md` lines 120..133, `SWB5-029`, `SWB5-122`).
///
/// Right-handed world and view coordinates, camera looks down view `-Z`,
/// column vectors (`M * v`), ordinary forward Z (`near < far`, `near > 0`).

///|
pub const DEPTH_CLEAR_VALUE : Double = 1.0

///|
pub const WEBGPU_CLIP_Z_MIN : Double = 0.0

///|
pub const WEBGPU_CLIP_Z_MAX : Double = 1.0

///|
pub const WEBGL2_CLIP_Z_MIN : Double = -1.0

///|
pub const WEBGL2_CLIP_Z_MAX : Double = 1.0

///|
pub const WEBGPU_SHADOW_DEPTH_FORMAT : String = "depth32float"

///|
pub const WEBGL2_SHADOW_DEPTH_FORMAT : String = "DEPTH_COMPONENT24"

///|
pub const WEBGPU_DEPTH_COMPARE_OP : String = "less-equal"

///|
pub const WEBGL2_DEPTH_COMPARE_OP : String = "LEQUAL"

///|
#derive(Eq, Debug)
pub(all) enum CubeFace {
  PosX
  NegX
  PosY
  NegY
  PosZ
  NegZ
}

///|
#derive(Eq, Debug)
pub(all) enum ConventionError {
  InvalidFrustum(reason~ : String)
  NonFiniteInput(field~ : String)
  InvalidImageHeight(height~ : Int)
  InvalidRowIndex(row~ : Int, height~ : Int)
  WrongClipZConvention(backend~ : BackendApi, z_ndc~ : Double)
  ExtraRenderTargetVFlip(expected_v~ : Double, actual_v~ : Double)
}

///|
/// Column-major 4x4 matrix stored as 16 elements: `m[col * 4 + row]`.
#derive(Eq, Debug)
pub(all) struct Mat4 {
  m : FixedArray[Double]
}

///|
#derive(Eq, Debug)
pub(all) struct Vec3 {
  x : Double
  y : Double
  z : Double
}

///|
#derive(Eq, Debug)
pub(all) struct Vec4 {
  x : Double
  y : Double
  z : Double
  w : Double
}

///|
#derive(Eq, Debug)
pub(all) struct BackendConventionProfile {
  backend : BackendApi
  handedness : String
  camera_forward_axis : String
  clip_z_min : Double
  clip_z_max : Double
  depth_clear : Double
  depth_compare_op : String
  render_target_origin : String
  render_target_sample_v_flips : Int
  readback_reorders_rows : Bool
  material_uv_v_flips : Int
  cube_face_order : Array[String]
  shadow_depth_format : String
  shadow_depth_bits : Int
  shadow_comparison_sampled : Bool
}

///|
/// Returns the frozen convention profile for `WebGpu` or `WebGl2`.
pub fn backend_convention_profile(
  backend : BackendApi,
) -> BackendConventionProfile {
  let faces = ["+X", "-X", "+Y", "-Y", "+Z", "-Z"]
  match backend {
    WebGpu =>
      {
        backend: WebGpu,
        handedness: "right-handed",
        camera_forward_axis: "-Z",
        clip_z_min: WEBGPU_CLIP_Z_MIN,
        clip_z_max: WEBGPU_CLIP_Z_MAX,
        depth_clear: DEPTH_CLEAR_VALUE,
        depth_compare_op: WEBGPU_DEPTH_COMPARE_OP,
        render_target_origin: "top-left",
        render_target_sample_v_flips: 0,
        readback_reorders_rows: false,
        material_uv_v_flips: 0,
        cube_face_order: faces,
        shadow_depth_format: WEBGPU_SHADOW_DEPTH_FORMAT,
        shadow_depth_bits: 32,
        shadow_comparison_sampled: true,
      }
    WebGl2 =>
      {
        backend: WebGl2,
        handedness: "right-handed",
        camera_forward_axis: "-Z",
        clip_z_min: WEBGL2_CLIP_Z_MIN,
        clip_z_max: WEBGL2_CLIP_Z_MAX,
        depth_clear: DEPTH_CLEAR_VALUE,
        depth_compare_op: WEBGL2_DEPTH_COMPARE_OP,
        render_target_origin: "lower-left",
        render_target_sample_v_flips: 1,
        readback_reorders_rows: true,
        material_uv_v_flips: 0,
        cube_face_order: faces,
        shadow_depth_format: WEBGL2_SHADOW_DEPTH_FORMAT,
        shadow_depth_bits: 24,
        shadow_comparison_sampled: true,
      }
  }
}

///|
/// Homogeneous matrix mapping GL clip-space Z `[-w, +w]` to WebGPU clip-space Z `[0, w]`
/// (`z' = (z + w) / 2`, preserving `x`, `y`, `w`).
pub fn gl_to_wgpu_z_matrix() -> Mat4 {
  let m : FixedArray[Double] = FixedArray::make(16, 0.0)
  // Col 0
  m[0] = 1.0
  // Col 1
  m[5] = 1.0
  // Col 2
  m[10] = 0.5
  // Col 3
  m[14] = 0.5
  m[15] = 1.0
  { m, }
}

///|
/// Multiplies two column-major 4x4 matrices `a * b`.
pub fn mat4_mul(a : Mat4, b : Mat4) -> Mat4 {
  let out : FixedArray[Double] = FixedArray::make(16, 0.0)
  for col = 0; col < 4; col = col + 1 {
    for row = 0; row < 4; row = row + 1 {
      let mut sum = 0.0
      for k = 0; k < 4; k = k + 1 {
        sum = sum + a.m[k * 4 + row] * b.m[col * 4 + k]
      }
      out[col * 4 + row] = sum
    }
  }
  { m: out }
}

///|
/// Transforms a column vector `(x, y, z, w)` by column-major matrix `mat`.
pub fn mat4_mul_vec4(mat : Mat4, v : Vec4) -> Vec4 {
  let x = mat.m[0] * v.x + mat.m[4] * v.y + mat.m[8] * v.z + mat.m[12] * v.w
  let y = mat.m[1] * v.x + mat.m[5] * v.y + mat.m[9] * v.z + mat.m[13] * v.w
  let z = mat.m[2] * v.x + mat.m[6] * v.y + mat.m[10] * v.z + mat.m[14] * v.w
  let w = mat.m[3] * v.x + mat.m[7] * v.y + mat.m[11] * v.z + mat.m[15] * v.w
  { x, y, z, w }
}

///|
/// Projects a view-space point `(x, y, z, 1)` to NDC `(x/w, y/w, z/w)`.
pub fn project_view_point_to_ndc(mat : Mat4, p : Vec3) -> Result[Vec3, ConventionError] {
  let clip = mat4_mul_vec4(mat, { x: p.x, y: p.y, z: p.z, w: 1.0 })
  if clip.w == 0.0 || !double_is_finite(clip.w) {
    return Err(InvalidFrustum(reason="zero or non-finite clip W"))
  }
  Ok({ x: clip.x / clip.w, y: clip.y / clip.w, z: clip.z / clip.w })
}

///|
/// Pure algebraic right-handed perspective projection given `tan_half_fov_y = tan(fov_y / 2)`.
///
/// - `WebGl2`: maps view `-near` -> NDC Z `-1`, view `-far` -> NDC Z `+1`.
/// - `WebGpu`: maps view `-near` -> NDC Z `0`, view `-far` -> NDC Z `+1`
///   (exact product `gl_to_wgpu_z_matrix() * P_gl`).
pub fn perspective_matrix_from_tan_half_fov(
  backend : BackendApi,
  tan_half_fov_y : Double,
  aspect : Double,
  near : Double,
  far : Double,
) -> Result[Mat4, ConventionError] {
  if !double_is_finite(tan_half_fov_y) || tan_half_fov_y <= 0.0 {
    return Err(InvalidFrustum(reason="tan_half_fov_y must be finite and > 0"))
  }
  if !double_is_finite(aspect) || aspect <= 0.0 {
    return Err(InvalidFrustum(reason="aspect must be finite and > 0"))
  }
  if !double_is_finite(near) || !double_is_finite(far) || near <= 0.0 || far <= near {
    return Err(InvalidFrustum(reason="perspective requires 0 < near < far"))
  }
  let f = 1.0 / tan_half_fov_y
  let inv_range = 1.0 / (far - near)
  let m : FixedArray[Double] = FixedArray::make(16, 0.0)
  m[0] = f / aspect
  m[5] = f
  m[11] = -1.0
  match backend {
    WebGl2 => {
      m[10] = -(far + near) * inv_range
      m[14] = -(2.0 * far * near) * inv_range
    }
    WebGpu => {
      m[10] = -far * inv_range
      m[14] = -(far * near) * inv_range
    }
  }
  Ok({ m, })
}

///|
/// Right-handed perspective projection given vertical field-of-view `fov_y_rad` in `(0, pi)`.
pub fn perspective_matrix(
  backend : BackendApi,
  fov_y_rad : Double,
  aspect : Double,
  near : Double,
  far : Double,
) -> Result[Mat4, ConventionError] {
  if !double_is_finite(fov_y_rad) || fov_y_rad <= 0.0 || fov_y_rad >= @math.PI {
    return Err(InvalidFrustum(reason="fov_y_rad must be in (0, pi)"))
  }
  let t = @math.tan(fov_y_rad * 0.5)
  perspective_matrix_from_tan_half_fov(backend, t, aspect, near, far)
}

///|
/// Right-handed orthographic projection mapping view `-near` and `-far` to
/// `[-1, +1]` on `WebGl2` and `[0, +1]` on `WebGpu` (`gl_to_wgpu_z_matrix() * O_gl`).
pub fn orthographic_matrix(
  backend : BackendApi,
  left : Double,
  right : Double,
  bottom : Double,
  top : Double,
  near : Double,
  far : Double,
) -> Result[Mat4, ConventionError] {
  if !double_is_finite(left) ||
    !double_is_finite(right) ||
    !double_is_finite(bottom) ||
    !double_is_finite(top) ||
    !double_is_finite(near) ||
    !double_is_finite(far) {
    return Err(NonFiniteInput(field="orthographic_bounds"))
  }
  if right <= left || top <= bottom || far <= near {
    return Err(
      InvalidFrustum(
        reason="orthographic requires left < right, bottom < top, near < far",
      ),
    )
  }
  let inv_rl = 1.0 / (right - left)
  let inv_tb = 1.0 / (top - bottom)
  let inv_fn = 1.0 / (far - near)
  let m : FixedArray[Double] = FixedArray::make(16, 0.0)
  m[0] = 2.0 * inv_rl
  m[5] = 2.0 * inv_tb
  m[12] = -(right + left) * inv_rl
  m[13] = -(top + bottom) * inv_tb
  m[15] = 1.0
  match backend {
    WebGl2 => {
      m[10] = -2.0 * inv_fn
      m[14] = -(far + near) * inv_fn
    }
    WebGpu => {
      m[10] = -1.0 * inv_fn
      m[14] = -near * inv_fn
    }
  }
  Ok({ m, })
}

///|
/// Returns true iff `z_ndc` lies inside the backend's clip-space Z volume:
/// `[0, 1]` on WebGPU, `[-1, 1]` on WebGL2.
pub fn is_in_clip_z_volume(backend : BackendApi, z_ndc : Double) -> Bool {
  if !double_is_finite(z_ndc) {
    return false
  }
  match backend {
    WebGpu => z_ndc >= WEBGPU_CLIP_Z_MIN && z_ndc <= WEBGPU_CLIP_Z_MAX
    WebGl2 => z_ndc >= WEBGL2_CLIP_Z_MIN && z_ndc <= WEBGL2_CLIP_Z_MAX
  }
}

///|
/// Maps clip-space NDC Z to stored window depth `[0, 1]`.
pub fn clip_z_to_window_depth(
  backend : BackendApi,
  z_ndc : Double,
) -> Result[Double, ConventionError] {
  if !is_in_clip_z_volume(backend, z_ndc) {
    return Err(WrongClipZConvention(backend~, z_ndc~))
  }
  match backend {
    WebGpu => Ok(z_ndc)
    WebGl2 => Ok(0.5 * (z_ndc + 1.0))
  }
}

///|
/// Reconstructs clip-space NDC Z from stored window depth `d` in `[0, 1]`:
/// `d` on WebGPU, `2d - 1` on WebGL2.
pub fn window_depth_to_clip_z(
  backend : BackendApi,
  window_depth : Double,
) -> Result[Double, ConventionError] {
  if !double_is_finite(window_depth) || window_depth < 0.0 || window_depth > 1.0 {
    return Err(NonFiniteInput(field="window_depth"))
  }
  match backend {
    WebGpu => Ok(window_depth)
    WebGl2 => Ok(2.0 * window_depth - 1.0)
  }
}

///|
/// Canonical render-target V coordinate conversion when sampling a completed
/// render target from top-left canonical V (`0` top, `1` bottom):
/// - `WebGpu`: `canonical_v` (0 flips)
/// - `WebGl2`: `1.0 - canonical_v` (exact 1 flip)
pub fn sample_render_target_v(backend : BackendApi, canonical_v : Double) -> Double {
  match backend {
    WebGpu => canonical_v
    WebGl2 => 1.0 - canonical_v
  }
}

///|
/// Verifies that a backend's render-target V transform applied the exact required flip
/// count (`0` on WebGPU, `1` on WebGL2), catching the `SWB5-122` / `SWB5-029` extra-V-flip
/// negative control on asymmetric coordinates (`canonical_v != 0.5`).
pub fn verify_render_target_sample_v(
  backend : BackendApi,
  canonical_v : Double,
  observed_v : Double,
  tolerance? : Double = 0.000001,
) -> Result[Unit, ConventionError] {
  let expected_v = sample_render_target_v(backend, canonical_v)
  let diff = (expected_v - observed_v).abs()
  if diff > tolerance {
    return Err(ExtraRenderTargetVFlip(expected_v~, actual_v=observed_v))
  }
  Ok(())
}

///|
/// Imported glTF material UVs NEVER receive the render-target V-flip rule on either backend.
pub fn sample_material_uv_v(backend : BackendApi, gltf_v : Double) -> Double {
  match backend {
    WebGpu | WebGl2 => gltf_v
  }
}

///|
/// Maps a canonical top-left image row `0..height-1` to the backend's raw readback row
/// (`row` on WebGPU, `height - 1 - row` on WebGL2).
pub fn readback_row_index(
  backend : BackendApi,
  canonical_row : Int,
  height : Int,
) -> Result[Int, ConventionError] {
  if height <= 0 {
    return Err(InvalidImageHeight(height~))
  }
  if canonical_row < 0 || canonical_row >= height {
    return Err(InvalidRowIndex(row=canonical_row, height~))
  }
  match backend {
    WebGpu => Ok(canonical_row)
    WebGl2 => Ok(height - 1 - canonical_row)
  }
}

///|
/// Canonical right-handed cube-face direction vector for face coordinates `s` right
/// and `t` down in `[-1, 1]` (`design.md` line 132):
/// - `+X`: `( 1, -t, -s)`
/// - `-X`: `(-1, -t,  s)`
/// - `+Y`: `( s,  1,  t)`
/// - `-Y`: `( s, -1, -t)`
/// - `+Z`: `( s, -t,  1)`
/// - `-Z`: `(-s, -t, -1)`
pub fn cube_face_direction(face : CubeFace, s : Double, t : Double) -> Vec3 {
  match face {
    PosX => { x: 1.0, y: -t, z: -s }
    NegX => { x: -1.0, y: -t, z: s }
    PosY => { x: s, y: 1.0, z: t }
    NegY => { x: s, y: -1.0, z: -t }
    PosZ => { x: s, y: -t, z: 1.0 }
    NegZ => { x: -s, y: -t, z: -1.0 }
  }
}

///|
/// Returns the canonical 0..5 layer ordinal for each cube face (`+X,-X,+Y,-Y,+Z,-Z`).
pub fn cube_face_ordinal(face : CubeFace) -> Int {
  match face {
    PosX => 0
    NegX => 1
    PosY => 2
    NegY => 3
    PosZ => 4
    NegZ => 5
  }
}

///|
/// Returns the canonical face label (`"+X"`, `"-X"`, `"+Y"`, `"-Y"`, `"+Z"`, `"-Z"`).
pub fn cube_face_name(face : CubeFace) -> String {
  match face {
    PosX => "+X"
    NegX => "-X"
    PosY => "+Y"
    NegY => "-Y"
    PosZ => "+Z"
    NegZ => "-Z"
  }
}
