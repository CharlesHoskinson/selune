///|
/// Frozen profiles, pure scene-linear light evaluators, 80 B ABI packing,
/// deterministic bounded `LightList` selection, 3-cascade CSM practical splits,
/// backend-specific projections (`WebGpu` `[0,1]` vs `WebGl2` `[-1,1]`),
/// per-format bias/PCF classification, and dependency-ordered `ShadowPlan`
/// validation for `hoskinson/jenevelle/v5_lighting` (`SWB5-021`..`SWB5-029`).

///|
pub fn double_is_finite(x : Double) -> Bool {
  !x.is_nan() && !x.is_inf()
}

///|
pub fn canonical_f32(x : Double) -> Float {
  let f = Float::from_double(x)
  if f == (0.0 : Float) {
    (0.0 : Float)
  } else {
    f
  }
}

///|
fn clamp(x : Double, lo : Double, hi : Double) -> Double {
  if x < lo {
    lo
  } else if x > hi {
    hi
  } else {
    x
  }
}

///|
fn clamp01(x : Double) -> Double {
  clamp(x, 0.0, 1.0)
}

///|
fn is_power_of_two(n : Int) -> Bool {
  n > 0 && (n & (n - 1)) == 0
}

///|
pub fn vec3(x : Double, y : Double, z : Double) -> Vec3 {
  { x, y, z }
}

///|
pub fn vec3_zero() -> Vec3 {
  { x: 0.0, y: 0.0, z: 0.0 }
}

///|
pub fn vec3_is_finite(v : Vec3) -> Bool {
  double_is_finite(v.x) && double_is_finite(v.y) && double_is_finite(v.z)
}

///|
pub fn vec3_add(a : Vec3, b : Vec3) -> Vec3 {
  { x: a.x + b.x, y: a.y + b.y, z: a.z + b.z }
}

///|
pub fn vec3_sub(a : Vec3, b : Vec3) -> Vec3 {
  { x: a.x - b.x, y: a.y - b.y, z: a.z - b.z }
}

///|
pub fn vec3_scale(v : Vec3, s : Double) -> Vec3 {
  { x: v.x * s, y: v.y * s, z: v.z * s }
}

///|
pub fn vec3_dot(a : Vec3, b : Vec3) -> Double {
  a.x * b.x + a.y * b.y + a.z * b.z
}

///|
pub fn vec3_cross(a : Vec3, b : Vec3) -> Vec3 {
  {
    x: a.y * b.z - a.z * b.y,
    y: a.z * b.x - a.x * b.z,
    z: a.x * b.y - a.y * b.x,
  }
}

///|
pub fn vec3_length_sq(v : Vec3) -> Double {
  vec3_dot(v, v)
}

///|
pub fn vec3_length(v : Vec3) -> Double {
  vec3_length_sq(v).sqrt()
}

///|
pub fn vec3_normalize(v : Vec3) -> Result[Vec3, LightingError] {
  if !vec3_is_finite(v) {
    return Err(NonFiniteInput("vec3"))
  }
  let len_sq = vec3_length_sq(v)
  if len_sq <= 1.0e-24 {
    return Err(ZeroLengthVector("vec3"))
  }
  let inv = 1.0 / len_sq.sqrt()
  Ok({ x: v.x * inv, y: v.y * inv, z: v.z * inv })
}

///|
pub fn vec3_lerp(a : Vec3, b : Vec3, t : Double) -> Vec3 {
  {
    x: a.x + (b.x - a.x) * t,
    y: a.y + (b.y - a.y) * t,
    z: a.z + (b.z - a.z) * t,
  }
}

///|
pub fn aabb_is_valid(b : Aabb) -> Bool {
  vec3_is_finite(b.min) &&
  vec3_is_finite(b.max) &&
  b.min.x <= b.max.x &&
  b.min.y <= b.max.y &&
  b.min.z <= b.max.z
}

///|
pub fn aabb_union(a : Aabb, b : Aabb) -> Aabb {
  {
    min: {
      x: if a.min.x < b.min.x { a.min.x } else { b.min.x },
      y: if a.min.y < b.min.y { a.min.y } else { b.min.y },
      z: if a.min.z < b.min.z { a.min.z } else { b.min.z },
    },
    max: {
      x: if a.max.x > b.max.x { a.max.x } else { b.max.x },
      y: if a.max.y > b.max.y { a.max.y } else { b.max.y },
      z: if a.max.z > b.max.z { a.max.z } else { b.max.z },
    },
  }
}

///|
pub fn aabb_intersects(a : Aabb, b : Aabb) -> Bool {
  a.min.x <= b.max.x &&
  a.max.x >= b.min.x &&
  a.min.y <= b.max.y &&
  a.max.y >= b.min.y &&
  a.min.z <= b.max.z &&
  a.max.z >= b.min.z
}

///|
pub fn mat4_identity() -> Mat4 {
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
/// Column-major matrix product `a * b` for column vectors.
pub fn mat4_mul(a : Mat4, b : Mat4) -> Mat4 {
  let out = FixedArray::make(16, 0.0)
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
/// Transform column vector `v` by column-major matrix `mat`.
pub fn mat4_transform_vec4(mat : Mat4, v : Vec4) -> Vec4 {
  {
    x: mat.m[0] * v.x + mat.m[4] * v.y + mat.m[8] * v.z + mat.m[12] * v.w,
    y: mat.m[1] * v.x + mat.m[5] * v.y + mat.m[9] * v.z + mat.m[13] * v.w,
    z: mat.m[2] * v.x + mat.m[6] * v.y + mat.m[10] * v.z + mat.m[14] * v.w,
    w: mat.m[3] * v.x + mat.m[7] * v.y + mat.m[11] * v.z + mat.m[15] * v.w,
  }
}

///|
/// Right-handed `lookAt` view matrix (camera at `eye` looking toward `target`,
/// viewing direction down `-Z`).
pub fn mat4_look_at(
  eye : Vec3,
  target : Vec3,
  up : Vec3,
) -> Result[Mat4, LightingError] {
  let forward = match vec3_normalize(vec3_sub(target, eye)) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let up_norm = match vec3_normalize(up) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let side = match vec3_normalize(vec3_cross(forward, up_norm)) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let true_up = vec3_cross(side, forward)
  let m = FixedArray::make(16, 0.0)
  // Row 0 = side, Row 1 = true_up, Row 2 = -forward (column-major storage)
  m[0] = side.x
  m[4] = side.y
  m[8] = side.z
  m[12] = -vec3_dot(side, eye)

  m[1] = true_up.x
  m[5] = true_up.y
  m[9] = true_up.z
  m[13] = -vec3_dot(true_up, eye)

  m[2] = -forward.x
  m[6] = -forward.y
  m[10] = -forward.z
  m[14] = vec3_dot(forward, eye)

  m[3] = 0.0
  m[7] = 0.0
  m[11] = 0.0
  m[15] = 1.0
  Ok({ m, })
}

///|
/// Homogeneous clip-space Z conversion matrix (`design.md` line 126):
/// maps GL NDC `z in [-1, 1]` to WebGPU NDC `z' = (z + w) / 2 in [0, 1]`
/// while preserving `x`, `y`, and `w`.
pub fn gl_to_wgpu_clip_z_matrix() -> Mat4 {
  {
    m: [
      1.0, 0.0, 0.0, 0.0,
      0.0, 1.0, 0.0, 0.0,
      0.0, 0.0, 0.5, 0.0,
      0.0, 0.0, 0.5, 1.0,
    ],
  }
}

///|
/// Right-handed OpenGL/WebGL2 orthographic projection mapping `[-near, -far]`
/// in view space to `[-1, +1]` in clip-space Z.
pub fn ortho_gl(
  left : Double,
  right : Double,
  bottom : Double,
  top : Double,
  near : Double,
  far : Double,
) -> Result[Mat4, LightingError] {
  if !double_is_finite(left) ||
    !double_is_finite(right) ||
    !double_is_finite(bottom) ||
    !double_is_finite(top) ||
    !double_is_finite(near) ||
    !double_is_finite(far) {
    return Err(NonFiniteInput("ortho_gl"))
  }
  if right <= left || top <= bottom || far <= near {
    return Err(InvalidRange("ortho_gl bounds must satisfy left<right, bottom<top, near<far"))
  }
  let m = FixedArray::make(16, 0.0)
  m[0] = 2.0 / (right - left)
  m[5] = 2.0 / (top - bottom)
  m[10] = -2.0 / (far - near)
  m[12] = -(right + left) / (right - left)
  m[13] = -(top + bottom) / (top - bottom)
  m[14] = -(far + near) / (far - near)
  m[15] = 1.0
  Ok({ m, })
}

///|
/// Right-handed OpenGL/WebGL2 perspective projection mapping `[-near, -far]`
/// in view space to `[-1, +1]` in clip-space Z.
pub fn perspective_gl(
  fov_y_rad : Double,
  aspect : Double,
  near : Double,
  far : Double,
) -> Result[Mat4, LightingError] {
  if !double_is_finite(fov_y_rad) ||
    !double_is_finite(aspect) ||
    !double_is_finite(near) ||
    !double_is_finite(far) {
    return Err(NonFiniteInput("perspective_gl"))
  }
  if fov_y_rad <= 0.0 || fov_y_rad >= PI || aspect <= 0.0 || near <= 0.0 || far <= near {
    return Err(InvalidRange("perspective_gl requires 0<fov<PI, aspect>0, 0<near<far"))
  }
  let f = 1.0 / @math.tan(fov_y_rad * 0.5)
  let m = FixedArray::make(16, 0.0)
  m[0] = f / aspect
  m[5] = f
  m[10] = -(far + near) / (far - near)
  m[11] = -1.0
  m[14] = -(2.0 * far * near) / (far - near)
  m[15] = 0.0
  Ok({ m, })
}

///|
/// Backend-aware right-handed orthographic projection (`WebGpu` `[0,1]` via
/// exact left-multiplication by `gl_to_wgpu_clip_z_matrix()`, `WebGl2` `[-1,1]`).
pub fn ortho_for_backend(
  left : Double,
  right : Double,
  bottom : Double,
  top : Double,
  near : Double,
  far : Double,
  backend : GraphicsBackend,
) -> Result[Mat4, LightingError] {
  let gl = match ortho_gl(left, right, bottom, top, near, far) {
    Ok(mat) => mat
    Err(e) => return Err(e)
  }
  match backend {
    WebGl2 => Ok(gl)
    WebGpu => Ok(mat4_mul(gl_to_wgpu_clip_z_matrix(), gl))
  }
}

///|
/// Backend-aware right-handed perspective projection (`WebGpu` `[0,1]` via
/// exact left-multiplication by `gl_to_wgpu_clip_z_matrix()`, `WebGl2` `[-1,1]`).
pub fn perspective_for_backend(
  fov_y_rad : Double,
  aspect : Double,
  near : Double,
  far : Double,
  backend : GraphicsBackend,
) -> Result[Mat4, LightingError] {
  let gl = match perspective_gl(fov_y_rad, aspect, near, far) {
    Ok(mat) => mat
    Err(e) => return Err(e)
  }
  match backend {
    WebGl2 => Ok(gl)
    WebGpu => Ok(mat4_mul(gl_to_wgpu_clip_z_matrix(), gl))
  }
}

///|
/// Frozen WebGPU / WGSL coordinate and depth convention (`design.md` lines 124-132).
pub fn BackendConventionProfile::webgpu() -> BackendConventionProfile {
  {
    backend: WebGpu,
    clip_z: ZeroToOne,
    rt_origin: TopLeft,
    flip_rt_v_once: false,
    depth_clear: 1.0,
    depth_compare: LessEqual,
    default_shadow_format: Depth32Float,
    right_handed: true,
    camera_looks_neg_z: true,
  }
}

///|
/// Frozen WebGL2 / GLSL ES 3.00 coordinate and depth convention (`design.md` lines 124-132).
pub fn BackendConventionProfile::webgl2() -> BackendConventionProfile {
  {
    backend: WebGl2,
    clip_z: MinusOneToOne,
    rt_origin: LowerLeft,
    flip_rt_v_once: true,
    depth_clear: 1.0,
    depth_compare: LessEqual,
    default_shadow_format: DepthComponent24,
    right_handed: true,
    camera_looks_neg_z: true,
  }
}

///|
pub fn BackendConventionProfile::for_backend(
  backend : GraphicsBackend,
) -> BackendConventionProfile {
  match backend {
    WebGpu => BackendConventionProfile::webgpu()
    WebGl2 => BackendConventionProfile::webgl2()
  }
}

///|
/// Portable WebGPU resource budget profile (`depth32float`, 2048 px, 24 layers).
pub fn LightBudgetProfile::webgpu_portable() -> LightBudgetProfile {
  {
    profile_id: "webgpu_portable_depth32float",
    backend: WebGpu,
    depth_format: Depth32Float,
    max_lights: 64,
    max_ubo_bytes: 65536,
    max_shadow_layers: 24,
    max_shadow_map_resolution: 2048,
    max_shadow_bytes: 402653184, // 24 * 2048 * 2048 * 4
    max_allocation_bytes: 419430400,
    importance_quant_scale: DEFAULT_IMPORTANCE_QUANT_SCALE,
    retained_lighting_mode: "direct_punctual_and_hemisphere_unshadowed",
  }
}

///|
/// Portable WebGL2 resource budget profile (`DEPTH_COMPONENT24`, 1024 px, 16 layers).
pub fn LightBudgetProfile::webgl2_portable() -> LightBudgetProfile {
  {
    profile_id: "webgl2_portable_depth_component24",
    backend: WebGl2,
    depth_format: DepthComponent24,
    max_lights: 64,
    max_ubo_bytes: 16384,
    max_shadow_layers: 16,
    max_shadow_map_resolution: 1024,
    max_shadow_bytes: 67108864, // 16 * 1024 * 1024 * 4
    max_allocation_bytes: 83886080,
    importance_quant_scale: DEFAULT_IMPORTANCE_QUANT_SCALE,
    retained_lighting_mode: "direct_punctual_and_hemisphere_unshadowed",
  }
}

///|
/// Degraded shadow-disabled profile for `SWB5-027` refusal verification.
pub fn LightBudgetProfile::degraded_no_shadow(
  backend : GraphicsBackend,
) -> LightBudgetProfile {
  let depth_format = match backend {
    WebGpu => Depth32Float
    WebGl2 => DepthComponent24
  }
  {
    profile_id: "degraded_no_shadow",
    backend,
    depth_format,
    max_lights: 16,
    max_ubo_bytes: 4096,
    max_shadow_layers: 0,
    max_shadow_map_resolution: 0,
    max_shadow_bytes: 0,
    max_allocation_bytes: 4096,
    importance_quant_scale: DEFAULT_IMPORTANCE_QUANT_SCALE,
    retained_lighting_mode: "direct_punctual_and_hemisphere_unshadowed",
  }
}

///|
/// Degraded low-budget shadow profile (4 layers, 512 px) for `SWB5-027` tests.
pub fn LightBudgetProfile::degraded_reduced_shadow(
  backend : GraphicsBackend,
) -> LightBudgetProfile {
  let depth_format = match backend {
    WebGpu => Depth32Float
    WebGl2 => DepthComponent24
  }
  {
    profile_id: "degraded_reduced_shadow",
    backend,
    depth_format,
    max_lights: 32,
    max_ubo_bytes: 8192,
    max_shadow_layers: 4,
    max_shadow_map_resolution: 512,
    max_shadow_bytes: 4194304, // 4 * 512 * 512 * 4
    max_allocation_bytes: 8388608,
    importance_quant_scale: DEFAULT_IMPORTANCE_QUANT_SCALE,
    retained_lighting_mode: "direct_punctual_and_hemisphere_unshadowed",
  }
}

///|
/// Frozen 3-cascade CSM practical split (`lambda = 0.5`) profile for WebGPU.
pub fn CsmProfile::default_webgpu() -> CsmProfile {
  {
    profile_id: "csm3_practical_0p5_webgpu_2048",
    backend: WebGpu,
    cascade_count: CSM_DEFAULT_CASCADES,
    split_mode: Practical(CSM_PRACTICAL_LAMBDA),
    camera_near: 0.1,
    camera_far: 100.0,
    max_shadow_distance: 50.0,
    map_resolution: 2048,
    blend_region_fraction: 0.1,
    light_margin: 20.0,
    pcf_footprint_texels: 3,
  }
}

///|
/// Frozen 3-cascade CSM practical split (`lambda = 0.5`) profile for WebGL2.
pub fn CsmProfile::default_webgl2() -> CsmProfile {
  {
    profile_id: "csm3_practical_0p5_webgl2_1024",
    backend: WebGl2,
    cascade_count: CSM_DEFAULT_CASCADES,
    split_mode: Practical(CSM_PRACTICAL_LAMBDA),
    camera_near: 0.1,
    camera_far: 100.0,
    max_shadow_distance: 50.0,
    map_resolution: 1024,
    blend_region_fraction: 0.1,
    light_margin: 20.0,
    pcf_footprint_texels: 3,
  }
}

///|
/// Explicit fixed 3x3 box PCF kernel recorded identically in `shadow-profile.json`.
pub fn PcfKernelProfile::pcf_3x3_fixed() -> PcfKernelProfile {
  let w = 1.0 / 9.0
  {
    kernel_id: "pcf_3x3_box_fixed",
    footprint_texels: 3,
    radius_texels: 1.5,
    taps: [
      { dx: -1.0, dy: -1.0, weight: w },
      { dx: 0.0, dy: -1.0, weight: w },
      { dx: 1.0, dy: -1.0, weight: w },
      { dx: -1.0, dy: 0.0, weight: w },
      { dx: 0.0, dy: 0.0, weight: w },
      { dx: 1.0, dy: 0.0, weight: w },
      { dx: -1.0, dy: 1.0, weight: w },
      { dx: 0.0, dy: 1.0, weight: w },
      { dx: 1.0, dy: 1.0, weight: w },
    ],
  }
}

///|
/// Frozen WebGPU `depth32float` shadow bias, PCF, edge-band, and negative controls.
/// Mirrors `tools/jenevelle-v5-qa/lighting/shadow-profile.json` identically.
pub fn ShadowBiasProfile::webgpu_depth32float() -> ShadowBiasProfile {
  {
    profile_id: "webgpu_depth32float",
    backend: WebGpu,
    depth_format: Depth32Float,
    map_resolution: 2048,
    depth_bias: 0.0005,
    normal_offset_slope_bias: 0.015,
    slope_normal_bias_texels: 1.5,
    min_ndotl_clamp: 0.05,
    pcf_kernel: PcfKernelProfile::pcf_3x3_fixed(),
    edge_band_exclusion_texels: 2.0,
    acne_shadow_threshold: 0.5,
    peter_panning_lit_threshold: 0.5,
    allowed_acne_outside_edge_band: 0,
    allowed_peter_panning_outside_edge_band: 0,
    forced_zero_bias_control: {
      control_id: "webgpu_depth32float_forced_zero_bias_acne",
      fault_kind: "acne",
      forced_depth_bias: 0.0,
      forced_normal_offset_slope_bias: 0.0,
      forced_slope_normal_bias_texels: 0.0,
      min_expected_violations: 1,
    },
    forced_excess_bias_control: {
      control_id: "webgpu_depth32float_forced_excess_bias_peter_panning",
      fault_kind: "peter_panning",
      forced_depth_bias: 0.05,
      forced_normal_offset_slope_bias: 0.35,
      forced_slope_normal_bias_texels: 16.0,
      min_expected_violations: 1,
    },
  }
}

///|
/// Frozen WebGL2 `DEPTH_COMPONENT24` shadow bias, PCF, edge-band, and negative controls.
/// Mirrors `tools/jenevelle-v5-qa/lighting/shadow-profile.json` identically.
pub fn ShadowBiasProfile::webgl2_depth_component24() -> ShadowBiasProfile {
  {
    profile_id: "webgl2_depth_component24",
    backend: WebGl2,
    depth_format: DepthComponent24,
    map_resolution: 1024,
    depth_bias: 0.0008,
    normal_offset_slope_bias: 0.025,
    slope_normal_bias_texels: 1.75,
    min_ndotl_clamp: 0.05,
    pcf_kernel: PcfKernelProfile::pcf_3x3_fixed(),
    edge_band_exclusion_texels: 2.5,
    acne_shadow_threshold: 0.5,
    peter_panning_lit_threshold: 0.5,
    allowed_acne_outside_edge_band: 0,
    allowed_peter_panning_outside_edge_band: 0,
    forced_zero_bias_control: {
      control_id: "webgl2_depth_component24_forced_zero_bias_acne",
      fault_kind: "acne",
      forced_depth_bias: 0.0,
      forced_normal_offset_slope_bias: 0.0,
      forced_slope_normal_bias_texels: 0.0,
      min_expected_violations: 1,
    },
    forced_excess_bias_control: {
      control_id: "webgl2_depth_component24_forced_excess_bias_peter_panning",
      fault_kind: "peter_panning",
      forced_depth_bias: 0.06,
      forced_normal_offset_slope_bias: 0.45,
      forced_slope_normal_bias_texels: 20.0,
      min_expected_violations: 1,
    },
  }
}

///|
/// Frozen WebGPU `depth24plus` shadow bias, PCF, edge-band, and negative controls (`SWB5-026`).
pub fn ShadowBiasProfile::webgpu_depth24plus() -> ShadowBiasProfile {
  {
    profile_id: "webgpu_depth24plus",
    backend: WebGpu,
    depth_format: Depth24Plus,
    map_resolution: 2048,
    depth_bias: 0.0007,
    normal_offset_slope_bias: 0.02,
    slope_normal_bias_texels: 1.65,
    min_ndotl_clamp: 0.05,
    pcf_kernel: PcfKernelProfile::pcf_3x3_fixed(),
    edge_band_exclusion_texels: 2.25,
    acne_shadow_threshold: 0.5,
    peter_panning_lit_threshold: 0.5,
    allowed_acne_outside_edge_band: 0,
    allowed_peter_panning_outside_edge_band: 0,
    forced_zero_bias_control: {
      control_id: "webgpu_depth24plus_forced_zero_bias_acne",
      fault_kind: "acne",
      forced_depth_bias: 0.0,
      forced_normal_offset_slope_bias: 0.0,
      forced_slope_normal_bias_texels: 0.0,
      min_expected_violations: 1,
    },
    forced_excess_bias_control: {
      control_id: "webgpu_depth24plus_forced_excess_bias_peter_panning",
      fault_kind: "peter_panning",
      forced_depth_bias: 0.055,
      forced_normal_offset_slope_bias: 0.4,
      forced_slope_normal_bias_texels: 18.0,
      min_expected_violations: 1,
    },
  }
}

///|
/// Frozen 16-bit `depth16unorm` shadow bias, PCF, edge-band, and negative controls (`SWB5-026`).
pub fn ShadowBiasProfile::depth16unorm(
  backend : GraphicsBackend,
) -> ShadowBiasProfile {
  let id_prefix = backend.label()
  {
    profile_id: id_prefix + "_depth16unorm",
    backend,
    depth_format: Depth16Unorm,
    map_resolution: 1024,
    depth_bias: 0.0022,
    normal_offset_slope_bias: 0.045,
    slope_normal_bias_texels: 2.25,
    min_ndotl_clamp: 0.05,
    pcf_kernel: PcfKernelProfile::pcf_3x3_fixed(),
    edge_band_exclusion_texels: 3.0,
    acne_shadow_threshold: 0.5,
    peter_panning_lit_threshold: 0.5,
    allowed_acne_outside_edge_band: 0,
    allowed_peter_panning_outside_edge_band: 0,
    forced_zero_bias_control: {
      control_id: id_prefix + "_depth16unorm_forced_zero_bias_acne",
      fault_kind: "acne",
      forced_depth_bias: 0.0,
      forced_normal_offset_slope_bias: 0.0,
      forced_slope_normal_bias_texels: 0.0,
      min_expected_violations: 1,
    },
    forced_excess_bias_control: {
      control_id: id_prefix + "_depth16unorm_forced_excess_bias_peter_panning",
      fault_kind: "peter_panning",
      forced_depth_bias: 0.08,
      forced_normal_offset_slope_bias: 0.55,
      forced_slope_normal_bias_texels: 24.0,
      min_expected_violations: 1,
    },
  }
}

///|
/// Return the frozen bias profile for a supported `(backend, depth_format)` pair.
pub fn ShadowBiasProfile::for_pair(
  backend : GraphicsBackend,
  depth_format : ShadowDepthFormat,
) -> Option[ShadowBiasProfile] {
  match (backend, depth_format) {
    (WebGpu, Depth32Float) => Some(ShadowBiasProfile::webgpu_depth32float())
    (WebGpu, Depth24Plus) => Some(ShadowBiasProfile::webgpu_depth24plus())
    (WebGpu, Depth16Unorm) => Some(ShadowBiasProfile::depth16unorm(WebGpu))
    (WebGl2, DepthComponent24) =>
      Some(ShadowBiasProfile::webgl2_depth_component24())
    (WebGl2, Depth16Unorm) => Some(ShadowBiasProfile::depth16unorm(WebGl2))
    _ => None
  }
}

///|
/// Three.js `LightUtils.js` / Frostbite eq. 26 inverse-square attenuation with
/// smooth range cutoff window (`SWB5-021`).
pub fn distance_attenuation(distance : Double, range : Double) -> Double {
  let d = if distance < 0.0 { 0.0 } else { distance }
  let d2 = d * d
  let denom = if d2 > DISTANCE_ATTENUATION_MIN_DIST_SQ {
    d2
  } else {
    DISTANCE_ATTENUATION_MIN_DIST_SQ
  }
  let falloff = 1.0 / denom
  if range > 0.0 {
    let ratio = d / range
    let ratio2 = ratio * ratio
    let ratio4 = ratio2 * ratio2
    let win = clamp01(1.0 - ratio4)
    falloff * win * win
  } else {
    falloff
  }
}

///|
/// Three.js `lights_pars_begin.glsl.js` smoothstep spot cone attenuation (`SWB5-021`).
pub fn spot_cone_attenuation(
  outer_cone_cos : Double,
  inner_cone_cos : Double,
  angle_cos : Double,
) -> Double {
  let span = inner_cone_cos - outer_cone_cos
  if span <= 0.0 {
    if angle_cos >= outer_cone_cos {
      1.0
    } else {
      0.0
    }
  } else {
    let t = clamp01((angle_cos - outer_cone_cos) / span)
    t * t * (3.0 - 2.0 * t)
  }
}

///|
/// Validate all numeric ranges, finiteness, and unit-direction requirements on a `Light`.
pub fn validate_light(light : Light) -> Result[Unit, LightingError] {
  match light {
    Directional(l) => {
      if !vec3_is_finite(l.color_linear) ||
        !double_is_finite(l.intensity) ||
        !vec3_is_finite(l.emission_direction) {
        return Err(NonFiniteInput("DirectionalLight"))
      }
      if l.color_linear.x < 0.0 ||
        l.color_linear.y < 0.0 ||
        l.color_linear.z < 0.0 ||
        l.intensity < 0.0 {
        return Err(InvalidRange("DirectionalLight color and intensity must be >= 0"))
      }
      match vec3_normalize(l.emission_direction) {
        Ok(_) => Ok(())
        Err(e) => Err(e)
      }
    }
    Point(l) => {
      if !vec3_is_finite(l.position) ||
        !vec3_is_finite(l.color_linear) ||
        !double_is_finite(l.intensity) ||
        !double_is_finite(l.range) ||
        !double_is_finite(l.shadow_near) {
        return Err(NonFiniteInput("PointLight"))
      }
      if l.color_linear.x < 0.0 ||
        l.color_linear.y < 0.0 ||
        l.color_linear.z < 0.0 ||
        l.intensity < 0.0 ||
        l.range < 0.0 {
        return Err(InvalidRange("PointLight color, intensity, range must be >= 0"))
      }
      if l.casts_shadow &&
        (l.shadow_near <= 0.0 || (l.range > 0.0 && l.shadow_near >= l.range)) {
        return Err(InvalidRange("PointLight shadow_near must be in (0, range)"))
      }
      Ok(())
    }
    Spot(l) => {
      if !vec3_is_finite(l.position) ||
        !vec3_is_finite(l.emission_direction) ||
        !vec3_is_finite(l.color_linear) ||
        !double_is_finite(l.intensity) ||
        !double_is_finite(l.range) ||
        !double_is_finite(l.inner_cone_angle) ||
        !double_is_finite(l.outer_cone_angle) ||
        !double_is_finite(l.shadow_near) {
        return Err(NonFiniteInput("SpotLight"))
      }
      if l.color_linear.x < 0.0 ||
        l.color_linear.y < 0.0 ||
        l.color_linear.z < 0.0 ||
        l.intensity < 0.0 ||
        l.range < 0.0 {
        return Err(InvalidRange("SpotLight color, intensity, range must be >= 0"))
      }
      if l.inner_cone_angle < 0.0 ||
        l.outer_cone_angle <= l.inner_cone_angle ||
        l.outer_cone_angle > HALF_PI {
        return Err(InvalidConeAngles("SpotLight requires 0 <= inner < outer <= PI/2"))
      }
      if l.casts_shadow &&
        (l.shadow_near <= 0.0 || (l.range > 0.0 && l.shadow_near >= l.range)) {
        return Err(InvalidRange("SpotLight shadow_near must be in (0, range)"))
      }
      match vec3_normalize(l.emission_direction) {
        Ok(_) => Ok(())
        Err(e) => Err(e)
      }
    }
    Ambient(l) => {
      if !vec3_is_finite(l.color_linear) || !double_is_finite(l.intensity) {
        return Err(NonFiniteInput("AmbientLight"))
      }
      if l.color_linear.x < 0.0 ||
        l.color_linear.y < 0.0 ||
        l.color_linear.z < 0.0 ||
        l.intensity < 0.0 {
        return Err(InvalidRange("AmbientLight color and intensity must be >= 0"))
      }
      Ok(())
    }
    Hemisphere(l) => {
      if !vec3_is_finite(l.sky_color_linear) ||
        !vec3_is_finite(l.ground_color_linear) ||
        !double_is_finite(l.intensity) ||
        !vec3_is_finite(l.up_direction) {
        return Err(NonFiniteInput("HemisphereLight"))
      }
      if l.sky_color_linear.x < 0.0 ||
        l.sky_color_linear.y < 0.0 ||
        l.sky_color_linear.z < 0.0 ||
        l.ground_color_linear.x < 0.0 ||
        l.ground_color_linear.y < 0.0 ||
        l.ground_color_linear.z < 0.0 ||
        l.intensity < 0.0 {
        return Err(InvalidRange("HemisphereLight colors and intensity must be >= 0"))
      }
      match vec3_normalize(l.up_direction) {
        Ok(_) => Ok(())
        Err(e) => Err(e)
      }
    }
  }
}

///|
/// Evaluate directional punctual irradiance (distance-independent linear RGB, `SWB5-021`).
pub fn evaluate_directional_irradiance(
  light : DirectionalLight,
  sample_pos : Vec3,
) -> Result[Vec3, LightingError] {
  if !vec3_is_finite(sample_pos) {
    return Err(NonFiniteInput("sample_pos"))
  }
  match validate_light(Directional(light)) {
    Ok(_) => Ok(vec3_scale(light.color_linear, light.intensity))
    Err(e) => Err(e)
  }
}

///|
/// Evaluate point punctual irradiance with Three.js/Frostbite attenuation (`SWB5-021`).
pub fn evaluate_point_irradiance(
  light : PointLight,
  sample_pos : Vec3,
) -> Result[Vec3, LightingError] {
  if !vec3_is_finite(sample_pos) {
    return Err(NonFiniteInput("sample_pos"))
  }
  match validate_light(Point(light)) {
    Ok(_) => {
      let dist = vec3_length(vec3_sub(sample_pos, light.position))
      let atten = distance_attenuation(dist, light.range)
      Ok(vec3_scale(light.color_linear, light.intensity * atten))
    }
    Err(e) => Err(e)
  }
}

///|
/// Evaluate spot punctual irradiance with Three.js smooth range and cone curves (`SWB5-021`).
pub fn evaluate_spot_irradiance(
  light : SpotLight,
  sample_pos : Vec3,
) -> Result[Vec3, LightingError] {
  if !vec3_is_finite(sample_pos) {
    return Err(NonFiniteInput("sample_pos"))
  }
  match validate_light(Spot(light)) {
    Ok(_) => {
      let emit_dir = match vec3_normalize(light.emission_direction) {
        Ok(d) => d
        Err(e) => return Err(e)
      }
      let from_light = vec3_sub(sample_pos, light.position)
      let dist = vec3_length(from_light)
      let dir_to_sample = if dist > 1.0e-12 {
        vec3_scale(from_light, 1.0 / dist)
      } else {
        emit_dir
      }
      let angle_cos = vec3_dot(dir_to_sample, emit_dir)
      let outer_cos = @math.cos(light.outer_cone_angle)
      let inner_cos = @math.cos(light.inner_cone_angle)
      let cone = spot_cone_attenuation(outer_cos, inner_cos, angle_cos)
      let atten = distance_attenuation(dist, light.range) * cone
      Ok(vec3_scale(light.color_linear, light.intensity * atten))
    }
    Err(e) => Err(e)
  }
}

///|
/// Evaluate constant scene-linear ambient diffuse fill (`SWB5-022`).
pub fn evaluate_ambient_fill(
  light : AmbientLight,
) -> Result[Vec3, LightingError] {
  match validate_light(Ambient(light)) {
    Ok(_) => Ok(vec3_scale(light.color_linear, light.intensity))
    Err(e) => Err(e)
  }
}

///|
/// Evaluate hemisphere diffuse fill by signed world normal (`0.5 * dot(n, up) + 0.5`, `SWB5-022`).
pub fn evaluate_hemisphere_fill(
  light : HemisphereLight,
  world_normal : Vec3,
) -> Result[Vec3, LightingError] {
  match validate_light(Hemisphere(light)) {
    Ok(_) => {
      let n = match vec3_normalize(world_normal) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let up = match vec3_normalize(light.up_direction) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let weight = clamp01(0.5 * vec3_dot(n, up) + 0.5)
      let blended = vec3_lerp(
        light.ground_color_linear,
        light.sky_color_linear,
        weight,
      )
      Ok(vec3_scale(blended, light.intensity))
    }
    Err(e) => Err(e)
  }
}

///|
fn put_u32_le(buf : Array[Byte], off : Int, v : UInt) -> Unit {
  buf[off] = (v & 0xFFU).to_byte()
  buf[off + 1] = ((v >> 8) & 0xFFU).to_byte()
  buf[off + 2] = ((v >> 16) & 0xFFU).to_byte()
  buf[off + 3] = ((v >> 24) & 0xFFU).to_byte()
}

///|
fn put_f32_le(buf : Array[Byte], off : Int, v : Double) -> Unit {
  put_u32_le(buf, off, canonical_f32(v).reinterpret_as_uint())
}

///|
fn get_u32_le(bytes : Bytes, off : Int) -> UInt {
  let b0 = bytes[off].to_uint()
  let b1 = bytes[off + 1].to_uint()
  let b2 = bytes[off + 2].to_uint()
  let b3 = bytes[off + 3].to_uint()
  b0 | (b1 << 8) | (b2 << 16) | (b3 << 24)
}

///|
fn get_f32_le(bytes : Bytes, off : Int) -> Float {
  Float::reinterpret_from_uint(get_u32_le(bytes, off))
}

///|
/// Pack one validated `Light` into the canonical 80 B (`5 vec4`) little-endian ABI record.
pub fn pack_light_record_80b(
  light : Light,
  shadow_slot : UInt,
) -> Result[Bytes, LightingError] {
  match validate_light(light) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let buf = Array::make(LIGHT_RECORD_BYTES, b'\x00')
  match light {
    Directional(l) => {
      let dir = match vec3_normalize(l.emission_direction) {
        Ok(d) => d
        Err(e) => return Err(e)
      }
      // Row 0: position(0,0,0), range(0)
      put_f32_le(buf, 0, 0.0)
      put_f32_le(buf, 4, 0.0)
      put_f32_le(buf, 8, 0.0)
      put_f32_le(buf, 12, 0.0)
      // Row 1: color_linear.rgb, intensity
      put_f32_le(buf, 16, l.color_linear.x)
      put_f32_le(buf, 20, l.color_linear.y)
      put_f32_le(buf, 24, l.color_linear.z)
      put_f32_le(buf, 28, l.intensity)
      // Row 2: emission_direction.xyz, outer_cone_cos(0)
      put_f32_le(buf, 32, dir.x)
      put_f32_le(buf, 36, dir.y)
      put_f32_le(buf, 40, dir.z)
      put_f32_le(buf, 44, 0.0)
      // Row 3: inner_cone_cos(0), reserved(0,0,0)
      put_f32_le(buf, 48, 0.0)
      put_f32_le(buf, 52, 0.0)
      put_f32_le(buf, 56, 0.0)
      put_f32_le(buf, 60, 0.0)
      // Row 4: type, stable_id, shadow_slot, flags (matches abi-descriptor.json)
      let mut flags = LIGHT_FLAG_INFINITE_RANGE
      if l.casts_shadow {
        flags = flags | LIGHT_FLAG_CASTS_SHADOW
      }
      if l.csm_enabled {
        flags = flags | LIGHT_FLAG_CSM_ENABLED
      }
      put_u32_le(buf, 64, LIGHT_TYPE_DIRECTIONAL)
      put_u32_le(buf, 68, l.stable_id)
      put_u32_le(buf, 72, shadow_slot)
      put_u32_le(buf, 76, flags)
    }
    Point(l) => {
      put_f32_le(buf, 0, l.position.x)
      put_f32_le(buf, 4, l.position.y)
      put_f32_le(buf, 8, l.position.z)
      put_f32_le(buf, 12, l.range)
      put_f32_le(buf, 16, l.color_linear.x)
      put_f32_le(buf, 20, l.color_linear.y)
      put_f32_le(buf, 24, l.color_linear.z)
      put_f32_le(buf, 28, l.intensity)
      put_f32_le(buf, 32, 0.0)
      put_f32_le(buf, 36, 0.0)
      put_f32_le(buf, 40, 0.0)
      put_f32_le(buf, 44, 0.0)
      put_f32_le(buf, 48, 0.0)
      put_f32_le(buf, 52, 0.0)
      put_f32_le(buf, 56, 0.0)
      put_f32_le(buf, 60, 0.0)
      let mut flags = 0U
      if l.casts_shadow {
        flags = flags | LIGHT_FLAG_CASTS_SHADOW
      }
      if l.range == 0.0 {
        flags = flags | LIGHT_FLAG_INFINITE_RANGE
      }
      put_u32_le(buf, 64, LIGHT_TYPE_POINT)
      put_u32_le(buf, 68, l.stable_id)
      put_u32_le(buf, 72, shadow_slot)
      put_u32_le(buf, 76, flags)
    }
    Spot(l) => {
      let dir = match vec3_normalize(l.emission_direction) {
        Ok(d) => d
        Err(e) => return Err(e)
      }
      let outer_cos = @math.cos(l.outer_cone_angle)
      let inner_cos = @math.cos(l.inner_cone_angle)
      put_f32_le(buf, 0, l.position.x)
      put_f32_le(buf, 4, l.position.y)
      put_f32_le(buf, 8, l.position.z)
      put_f32_le(buf, 12, l.range)
      put_f32_le(buf, 16, l.color_linear.x)
      put_f32_le(buf, 20, l.color_linear.y)
      put_f32_le(buf, 24, l.color_linear.z)
      put_f32_le(buf, 28, l.intensity)
      put_f32_le(buf, 32, dir.x)
      put_f32_le(buf, 36, dir.y)
      put_f32_le(buf, 40, dir.z)
      put_f32_le(buf, 44, outer_cos)
      put_f32_le(buf, 48, inner_cos)
      put_f32_le(buf, 52, 0.0)
      put_f32_le(buf, 56, 0.0)
      put_f32_le(buf, 60, 0.0)
      let mut flags = 0U
      if l.casts_shadow {
        flags = flags | LIGHT_FLAG_CASTS_SHADOW
      }
      if l.range == 0.0 {
        flags = flags | LIGHT_FLAG_INFINITE_RANGE
      }
      put_u32_le(buf, 64, LIGHT_TYPE_SPOT)
      put_u32_le(buf, 68, l.stable_id)
      put_u32_le(buf, 72, shadow_slot)
      put_u32_le(buf, 76, flags)
    }
    Ambient(l) => {
      put_f32_le(buf, 0, 0.0)
      put_f32_le(buf, 4, 0.0)
      put_f32_le(buf, 8, 0.0)
      put_f32_le(buf, 12, 0.0)
      put_f32_le(buf, 16, l.color_linear.x)
      put_f32_le(buf, 20, l.color_linear.y)
      put_f32_le(buf, 24, l.color_linear.z)
      put_f32_le(buf, 28, l.intensity)
      put_f32_le(buf, 32, 0.0)
      put_f32_le(buf, 36, 0.0)
      put_f32_le(buf, 40, 0.0)
      put_f32_le(buf, 44, 0.0)
      put_f32_le(buf, 48, 0.0)
      put_f32_le(buf, 52, 0.0)
      put_f32_le(buf, 56, 0.0)
      put_f32_le(buf, 60, 0.0)
      put_u32_le(buf, 64, LIGHT_TYPE_AMBIENT)
      put_u32_le(buf, 68, l.stable_id)
      put_u32_le(buf, 72, SHADOW_SLOT_NONE)
      put_u32_le(buf, 76, 0U)
    }
    Hemisphere(l) => {
      let up = match vec3_normalize(l.up_direction) {
        Ok(d) => d
        Err(e) => return Err(e)
      }
      // Row 0: ground_color_linear.rgb, 0.0
      put_f32_le(buf, 0, l.ground_color_linear.x)
      put_f32_le(buf, 4, l.ground_color_linear.y)
      put_f32_le(buf, 8, l.ground_color_linear.z)
      put_f32_le(buf, 12, 0.0)
      // Row 1: sky_color_linear.rgb, intensity
      put_f32_le(buf, 16, l.sky_color_linear.x)
      put_f32_le(buf, 20, l.sky_color_linear.y)
      put_f32_le(buf, 24, l.sky_color_linear.z)
      put_f32_le(buf, 28, l.intensity)
      // Row 2: up_direction.xyz, 0.0
      put_f32_le(buf, 32, up.x)
      put_f32_le(buf, 36, up.y)
      put_f32_le(buf, 40, up.z)
      put_f32_le(buf, 44, 0.0)
      // Row 3: reserved(0,0,0,0)
      put_f32_le(buf, 48, 0.0)
      put_f32_le(buf, 52, 0.0)
      put_f32_le(buf, 56, 0.0)
      put_f32_le(buf, 60, 0.0)
      // Row 4: type, stable_id, SHADOW_SLOT_NONE, 0
      put_u32_le(buf, 64, LIGHT_TYPE_HEMISPHERE)
      put_u32_le(buf, 68, l.stable_id)
      put_u32_le(buf, 72, SHADOW_SLOT_NONE)
      put_u32_le(buf, 76, 0U)
    }
  }
  Ok(Bytes::from_array(buf))
}

///|
/// Unpack one 80 B light record from `bytes` starting at `offset`.
pub fn unpack_light_record_80b(
  bytes : Bytes,
  offset : Int,
) -> Result[PackedLightRecord, LightingError] {
  if offset < 0 || offset + LIGHT_RECORD_BYTES > bytes.length() {
    return Err(InvalidRecordLength(bytes.length()))
  }
  Ok({
    row0_x: get_f32_le(bytes, offset + 0),
    row0_y: get_f32_le(bytes, offset + 4),
    row0_z: get_f32_le(bytes, offset + 8),
    row0_w: get_f32_le(bytes, offset + 12),
    row1_x: get_f32_le(bytes, offset + 16),
    row1_y: get_f32_le(bytes, offset + 20),
    row1_z: get_f32_le(bytes, offset + 24),
    row1_w: get_f32_le(bytes, offset + 28),
    row2_x: get_f32_le(bytes, offset + 32),
    row2_y: get_f32_le(bytes, offset + 36),
    row2_z: get_f32_le(bytes, offset + 40),
    row2_w: get_f32_le(bytes, offset + 44),
    row3_x: get_f32_le(bytes, offset + 48),
    row3_y: get_f32_le(bytes, offset + 52),
    row3_z: get_f32_le(bytes, offset + 56),
    row3_w: get_f32_le(bytes, offset + 60),
    light_type: get_u32_le(bytes, offset + 64),
    stable_id: get_u32_le(bytes, offset + 68),
    shadow_slot: get_u32_le(bytes, offset + 72),
    flags: get_u32_le(bytes, offset + 76),
  })
}

///|
/// Quantize a non-negative finite importance score into deterministic integer ticks.
pub fn quantize_importance(
  score : Double,
  scale : Int,
) -> Result[UInt, LightingError] {
  if !double_is_finite(score) || score < 0.0 {
    return Err(InvalidRange("importance_score must be finite and >= 0"))
  }
  if scale <= 0 {
    return Err(InvalidBudgetProfile("importance_quant_scale must be > 0"))
  }
  let capped = clamp(score, 0.0, 65535.0)
  let scaled = (capped * scale.to_double()).floor()
  let max_u32_d = 4294967295.0
  let clamped = if scaled > max_u32_d { max_u32_d } else { scaled }
  Ok(clamped.to_uint())
}

///|
fn sphere_visible_in_frustum(
  frustum : CameraFrustum,
  center : Vec3,
  radius : Double,
) -> Bool {
  for i = 0; i < frustum.planes.length(); i = i + 1 {
    let p = frustum.planes[i]
    let dist = vec3_dot(p.normal, center) + p.d
    if dist < -radius {
      return false
    }
  }
  true
}

///|
fn light_visible_in_frustum(light : Light, frustum : CameraFrustum?) -> Bool {
  match frustum {
    None => true
    Some(f) =>
      match light {
        Directional(_) => true
        Ambient(_) => true
        Hemisphere(_) => true
        Point(l) =>
          if l.range <= 0.0 {
            true
          } else {
            sphere_visible_in_frustum(f, l.position, l.range)
          }
        Spot(l) =>
          if l.range <= 0.0 {
            true
          } else {
            sphere_visible_in_frustum(f, l.position, l.range)
          }
      }
  }
}

///|
/// Total deterministic order for `SelectedLight`:
/// 1. `declared_priority` descending
/// 2. `quantized_importance` descending
/// 3. `stable_id` ascending
pub fn selected_light_comes_before(
  a : SelectedLight,
  b : SelectedLight,
) -> Bool {
  if a.declared_priority != b.declared_priority {
    return a.declared_priority > b.declared_priority
  }
  if a.quantized_importance != b.quantized_importance {
    return a.quantized_importance > b.quantized_importance
  }
  a.light.stable_id() < b.light.stable_id()
}

///|
fn sort_selected_lights_deterministic(items : Array[SelectedLight]) -> Unit {
  let n = items.length()
  for i = 1; i < n; i = i + 1 {
    let key = items[i]
    let mut j = i
    while j > 0 && selected_light_comes_before(key, items[j - 1]) {
      items[j] = items[j - 1]
      j = j - 1
    }
    items[j] = key
  }
}

///|
/// Effective light capacity derived from profile count, UBO size, and observed
/// allocation budget using `v5_proofs::fits_byte_budget` exclusively (`WD-SF-008`).
pub fn compute_effective_light_capacity(
  profile : LightBudgetProfile,
) -> Result[Int, LightingError] {
  if profile.max_lights < 0 || profile.importance_quant_scale <= 0 {
    return Err(InvalidBudgetProfile(profile.profile_id))
  }
  if !@v5_proofs.fits_byte_budget(0, LIGHT_HEADER_BYTES, profile.max_ubo_bytes) ||
    !@v5_proofs.fits_byte_budget(
      0,
      LIGHT_HEADER_BYTES,
      profile.max_allocation_bytes,
    ) {
    return Err(InvalidBudgetProfile(profile.profile_id))
  }
  let mut used = LIGHT_HEADER_BYTES
  let mut cap = 0
  while cap < profile.max_lights &&
    @v5_proofs.fits_byte_budget(used, LIGHT_RECORD_BYTES, profile.max_ubo_bytes) &&
    @v5_proofs.fits_byte_budget(
      used,
      LIGHT_RECORD_BYTES,
      profile.max_allocation_bytes,
    ) {
    used = used + LIGHT_RECORD_BYTES
    cap = cap + 1
  }
  Ok(cap)
}

///|
/// Perform frustum/range culling, deterministic priority/importance/ID ranking,
/// capacity truncation, and aligned 32 B header + 80 B record upload packing
/// under an explicit device/upload generation (`SWB5-023`, `WD-SF-008`).
///
/// Directly delegates byte-budget admission to `v5_proofs::fits_byte_budget`
/// and header/record write-slice disjointness + generation ownership to
/// `v5_proofs::owns_disjoint_slice`.
pub fn select_bounded_light_list_for_generation(
  entries : Array[LightEntry],
  frustum : CameraFrustum?,
  profile : LightBudgetProfile,
  active_generation : Int,
  owner_generation : Int,
) -> Result[LightList, LightingError] {
  let effective_capacity = match compute_effective_light_capacity(profile) {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  // Check light validity and duplicate stable IDs across all candidates.
  let seen_ids : Array[UInt] = []
  for i = 0; i < entries.length(); i = i + 1 {
    let entry = entries[i]
    match validate_light(entry.light) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
    let id = entry.light.stable_id()
    for j = 0; j < seen_ids.length(); j = j + 1 {
      if seen_ids[j] == id {
        return Err(DuplicateStableId(id))
      }
    }
    seen_ids.push(id)
    match quantize_importance(entry.importance_score, profile.importance_quant_scale) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
  }
  // Step 1: Frustum and range culling BEFORE sorting.
  let visible : Array[SelectedLight] = []
  let mut culled_count = 0
  for i = 0; i < entries.length(); i = i + 1 {
    let entry = entries[i]
    if !entry.enabled || !light_visible_in_frustum(entry.light, frustum) {
      culled_count = culled_count + 1
    } else {
      let q = match
        quantize_importance(
          entry.importance_score,
          profile.importance_quant_scale,
        ) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      visible.push({
        light: entry.light,
        declared_priority: entry.declared_priority,
        quantized_importance: q,
        shadow_slot: SHADOW_SLOT_NONE,
      })
    }
  }
  // Step 2: Deterministic total-order sort.
  sort_selected_lights_deterministic(visible)
  // Step 3: Bounded capacity truncation admitted directly via v5_proofs::fits_byte_budget.
  let visible_count = visible.length()
  let mut used_bytes = LIGHT_HEADER_BYTES
  let selected : Array[SelectedLight] = []
  let selected_ids : Array[UInt] = []
  let mut ambient_sum = vec3_zero()
  for i = 0; i < visible_count; i = i + 1 {
    if selected.length() >= profile.max_lights {
      break
    }
    if !@v5_proofs.fits_byte_budget(
      used_bytes,
      LIGHT_RECORD_BYTES,
      profile.max_ubo_bytes,
    ) ||
      !@v5_proofs.fits_byte_budget(
        used_bytes,
        LIGHT_RECORD_BYTES,
        profile.max_allocation_bytes,
      ) {
      break
    }
    let item = visible[i]
    selected.push(item)
    selected_ids.push(item.light.stable_id())
    used_bytes = used_bytes + LIGHT_RECORD_BYTES
    match item.light {
      Ambient(a) =>
        ambient_sum = vec3_add(
          ambient_sum,
          vec3_scale(a.color_linear, a.intensity),
        )
      _ => ()
    }
  }
  let take_count = selected.length()
  let overflow_count = visible_count - take_count
  let total_upload_bytes = used_bytes
  // Step 4: Verify header and record write-slice ownership + disjointness via v5_proofs::owns_disjoint_slice.
  if take_count == 0 {
    if !@v5_proofs.owns_disjoint_slice(
      active_generation,
      owner_generation,
      active_generation,
      0,
      LIGHT_HEADER_BYTES,
      LIGHT_HEADER_BYTES,
      1,
      LIGHT_HEADER_BYTES + 1,
    ) {
      return Err(SliceOwnershipViolation(active_generation, owner_generation))
    }
  } else {
    for i = 0; i < take_count; i = i + 1 {
      let off_i = LIGHT_HEADER_BYTES + i * LIGHT_RECORD_BYTES
      if !@v5_proofs.owns_disjoint_slice(
        active_generation,
        owner_generation,
        owner_generation,
        0,
        LIGHT_HEADER_BYTES,
        off_i,
        LIGHT_RECORD_BYTES,
        total_upload_bytes,
      ) {
        return Err(SliceOwnershipViolation(0, off_i))
      }
      for j = 0; j < i; j = j + 1 {
        let off_j = LIGHT_HEADER_BYTES + j * LIGHT_RECORD_BYTES
        if !@v5_proofs.owns_disjoint_slice(
          active_generation,
          owner_generation,
          owner_generation,
          off_j,
          LIGHT_RECORD_BYTES,
          off_i,
          LIGHT_RECORD_BYTES,
          total_upload_bytes,
        ) {
          return Err(SliceOwnershipViolation(off_j, off_i))
        }
      }
    }
  }
  // Step 5: Pack 32 B header + take_count * 80 B records.
  let buf = Array::make(total_upload_bytes, b'\x00')
  put_u32_le(buf, 0, take_count.reinterpret_as_uint())
  put_u32_le(buf, 4, overflow_count.reinterpret_as_uint())
  put_u32_le(buf, 8, 0U) // shadow_layer_count filled upon shadow plan bind
  put_u32_le(buf, 12, 0U) // header flags reserved 0
  put_f32_le(buf, 16, ambient_sum.x)
  put_f32_le(buf, 20, ambient_sum.y)
  put_f32_le(buf, 24, ambient_sum.z)
  put_f32_le(buf, 28, 0.0)
  for i = 0; i < take_count; i = i + 1 {
    let rec = match pack_light_record_80b(selected[i].light, selected[i].shadow_slot) {
      Ok(b) => b
      Err(e) => return Err(e)
    }
    let dst_base = LIGHT_HEADER_BYTES + i * LIGHT_RECORD_BYTES
    for b = 0; b < LIGHT_RECORD_BYTES; b = b + 1 {
      buf[dst_base + b] = rec[b]
    }
  }
  Ok({
    active_generation,
    owner_generation,
    selected,
    selected_ids,
    effective_capacity,
    visible_count,
    culled_count,
    overflow_count,
    ambient_sum_linear: ambient_sum,
    header_bytes: LIGHT_HEADER_BYTES,
    record_stride_bytes: LIGHT_RECORD_BYTES,
    total_upload_bytes,
    packed_upload: Bytes::from_array(buf),
  })
}

///|
/// Convenience wrapper for `select_bounded_light_list_for_generation` on generation 1.
pub fn select_bounded_light_list(
  entries : Array[LightEntry],
  frustum : CameraFrustum?,
  profile : LightBudgetProfile,
) -> Result[LightList, LightingError] {
  select_bounded_light_list_for_generation(entries, frustum, profile, 1, 1)
}

///|
/// Validate and select static + animated skinned casters for the current pinned
/// rational sample (`SWB5-024`), rejecting bind-pose/stale-sample substitution.
pub fn select_pose_casters(
  casters : Array[ShadowCasterDesc],
  sample_num : Int,
  sample_den : Int,
  cull_aabb : Aabb,
) -> Result[Array[ShadowCasterDesc], LightingError] {
  if sample_den <= 0 || sample_num < 0 {
    return Err(InvalidPoseSample("rational sample requires num>=0, den>0"))
  }
  if !aabb_is_valid(cull_aabb) {
    return Err(InvalidRange("invalid cull_aabb"))
  }
  let surviving : Array[ShadowCasterDesc] = []
  for i = 0; i < casters.length(); i = i + 1 {
    let c = casters[i]
    if c.pose_sample_den <= 0 || c.pose_sample_num < 0 {
      return Err(InvalidPoseSample("caster has invalid rational sample"))
    }
    if c.is_skinned &&
      c.pose_sample_num.to_int64() * sample_den.to_int64() !=
      sample_num.to_int64() * c.pose_sample_den.to_int64() {
      return Err(
        InvalidPoseSample("skinned caster pose sample does not match active frame sample"),
      )
    }
    if c.alpha_mask_enabled &&
      (!double_is_finite(c.alpha_cutoff) ||
      c.alpha_cutoff < 0.0 ||
      c.alpha_cutoff > 1.0) {
      return Err(InvalidRange("masked caster alpha_cutoff must be in [0, 1]"))
    }
    if !aabb_is_valid(c.world_bounds) {
      return Err(InvalidRange("caster world_bounds invalid"))
    }
    if aabb_intersects(c.world_bounds, cull_aabb) {
      surviving.push(c)
    }
  }
  // Canonical ascending caster_id order for stable draw submission.
  let n = surviving.length()
  for i = 1; i < n; i = i + 1 {
    let key = surviving[i]
    let mut j = i
    while j > 0 && key.caster_id < surviving[j - 1].caster_id {
      surviving[j] = surviving[j - 1]
      j = j - 1
    }
    surviving[j] = key
  }
  Ok(surviving)
}

///|
/// Compute Three.js `CSM.js` frustum split distances (`Practical(0.5)`, `Uniform`,
/// or `Logarithmic`), guaranteeing strict monotonicity (`SWB5-025`).
pub fn compute_csm_breaks(
  profile : CsmProfile,
) -> Result[Array[CascadeSplit], LightingError] {
  if profile.cascade_count < 1 || profile.cascade_count > CSM_MAX_CASCADES {
    return Err(InvalidCascadeProfile("cascade_count must be in 1..4"))
  }
  if !double_is_finite(profile.camera_near) ||
    !double_is_finite(profile.camera_far) ||
    !double_is_finite(profile.max_shadow_distance) ||
    !double_is_finite(profile.blend_region_fraction) ||
    !double_is_finite(profile.light_margin) {
    return Err(NonFiniteInput("CsmProfile"))
  }
  if profile.camera_near <= 0.0 ||
    profile.camera_far <= profile.camera_near ||
    profile.max_shadow_distance <= profile.camera_near {
    return Err(InvalidCascadeProfile("near must be > 0 and < min(far, max_shadow_distance)"))
  }
  if !is_power_of_two(profile.map_resolution) || profile.map_resolution < 64 {
    return Err(InvalidCascadeProfile("map_resolution must be power-of-two >= 64"))
  }
  if profile.blend_region_fraction < 0.0 || profile.blend_region_fraction > 0.5 {
    return Err(InvalidCascadeProfile("blend_region_fraction must be in [0, 0.5]"))
  }
  if profile.pcf_footprint_texels < 1 {
    return Err(InvalidCascadeProfile("pcf_footprint_texels must be >= 1"))
  }
  let lambda_val = match profile.split_mode {
    Practical(lam) => {
      if !double_is_finite(lam) || lam < 0.0 || lam > 1.0 {
        return Err(InvalidCascadeProfile("practical lambda must be in [0, 1]"))
      }
      lam
    }
    Uniform => 0.0
    Logarithmic => 1.0
  }
  let near = profile.camera_near
  let far = if profile.camera_far < profile.max_shadow_distance {
    profile.camera_far
  } else {
    profile.max_shadow_distance
  }
  let amount = profile.cascade_count
  let breaks : Array[Double] = []
  for i = 1; i < amount; i = i + 1 {
    let frac = i.to_double() / amount.to_double()
    let uniform_b = (near + (far - near) * frac) / far
    let log_b = (near * @math.pow(far / near, frac)) / far
    let blended = uniform_b + lambda_val * (log_b - uniform_b)
    breaks.push(blended)
  }
  breaks.push(1.0)
  let splits : Array[CascadeSplit] = []
  let mut prev_dist = near
  for i = 0; i < amount; i = i + 1 {
    let brk = breaks[i]
    let far_dist = brk * far
    if far_dist <= prev_dist {
      return Err(InvalidCascadeProfile("non-monotonic cascade split"))
    }
    splits.push({
      cascade_index: i,
      near_distance: prev_dist,
      far_distance: far_dist,
      break_fraction: brk,
    })
    prev_dist = far_dist
  }
  Ok(splits)
}

///|
/// Snap a light-space orthographic center `(cx, cy)` onto the exact shadow-map
/// texel grid (`CSM.js` lines 395-396) to eliminate sub-texel swimming (`SWB5-025`).
pub fn snap_light_space_origin(
  center_x : Double,
  center_y : Double,
  ortho_width : Double,
  map_resolution : Int,
) -> Result[(Double, Double), LightingError] {
  if !double_is_finite(center_x) ||
    !double_is_finite(center_y) ||
    !double_is_finite(ortho_width) ||
    ortho_width <= 0.0 ||
    map_resolution <= 0 {
    return Err(InvalidCascadeProfile("invalid snap_light_space_origin arguments"))
  }
  let texel = ortho_width / map_resolution.to_double()
  let sx = (center_x / texel).floor() * texel
  let sy = (center_y / texel).floor() * texel
  Ok((sx, sy))
}

///|
/// Fit one directional CSM cascade in light space, expanding by visible casters
/// and the PCF footprint, snapping origin to texels, and emitting backend-exact
/// orthographic projection (`SWB5-025`).
pub fn fit_csm_cascade(
  profile : CsmProfile,
  split : CascadeSplit,
  light_dir : Vec3,
  receiver_aabb_light : Aabb,
  caster_aabb_light : Aabb,
  backend : GraphicsBackend,
) -> Result[CascadeFit, LightingError] {
  if !aabb_is_valid(receiver_aabb_light) || !aabb_is_valid(caster_aabb_light) {
    return Err(InvalidRange("invalid light-space receiver or caster AABB"))
  }
  let dir = match vec3_normalize(light_dir) {
    Ok(d) => d
    Err(e) => return Err(e)
  }
  let combined = aabb_union(receiver_aabb_light, caster_aabb_light)
  let dx = combined.max.x - combined.min.x
  let dy = combined.max.y - combined.min.y
  let base_extent = if dx > dy { dx } else { dy }
  let min_extent = if base_extent < 1.0e-3 { 1.0e-3 } else { base_extent }
  // Expand by full PCF footprint + 1 texel snap cushion so snapping never clips receivers.
  let res_d = profile.map_resolution.to_double()
  let pad_texels = profile.pcf_footprint_texels.to_double() + 2.0
  let ortho_width = min_extent * (1.0 + pad_texels / res_d)
  let world_units_per_texel = ortho_width / res_d
  let half_extent = ortho_width * 0.5
  let raw_cx = 0.5 * (combined.min.x + combined.max.x)
  let raw_cy = 0.5 * (combined.min.y + combined.max.y)
  let raw_cz = combined.max.z + profile.light_margin
  let (snapped_x, snapped_y) = match
    snap_light_space_origin(raw_cx, raw_cy, ortho_width, profile.map_resolution) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  let snapped_center = vec3(snapped_x, snapped_y, raw_cz)
  let near_plane = 0.1
  let depth_span = raw_cz - combined.min.z + profile.light_margin
  let far_plane = if depth_span > near_plane + 1.0 {
    depth_span
  } else {
    near_plane + 1.0
  }
  let up_ref = if dir.y.abs() > 0.99 { vec3(0.0, 0.0, 1.0) } else { vec3(0.0, 1.0, 0.0) }
  let view_matrix = match
    mat4_look_at(snapped_center, vec3_add(snapped_center, dir), up_ref) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let projection_matrix = match
    ortho_for_backend(
      -half_extent,
      half_extent,
      -half_extent,
      half_extent,
      near_plane,
      far_plane,
      backend,
    ) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  Ok({
    cascade_index: split.cascade_index,
    split,
    light_space_center_raw: vec3(raw_cx, raw_cy, raw_cz),
    light_space_center_snapped: snapped_center,
    ortho_half_extent: half_extent,
    world_units_per_texel,
    near_plane,
    far_plane,
    view_matrix,
    projection_matrix,
    backend,
  })
}

///|
/// Compute separated `(depth_bias, normal_offset_world)` for a surface slope
/// and world texel size under the pinned `ShadowBiasProfile` (`SWB5-026`).
pub fn compute_effective_shadow_bias(
  profile : ShadowBiasProfile,
  ndotl : Double,
  world_texel_size : Double,
) -> Result[(Double, Double), LightingError] {
  if !double_is_finite(ndotl) ||
    !double_is_finite(world_texel_size) ||
    world_texel_size < 0.0 {
    return Err(NonFiniteInput("compute_effective_shadow_bias"))
  }
  let c = clamp(ndotl, profile.min_ndotl_clamp, 1.0)
  let sin_sq = 1.0 - c * c
  let sin_theta = if sin_sq > 0.0 { sin_sq.sqrt() } else { 0.0 }
  let normal_offset = profile.normal_offset_slope_bias * sin_theta +
    profile.slope_normal_bias_texels * world_texel_size * sin_theta
  Ok((profile.depth_bias, normal_offset))
}

///|
/// Classify acne (unexpected shadow in `LitReceiver`) and peter-panning
/// (unexpected light in `ContactShadow`) outside `EdgeBandExcluded` (`SWB5-026`).
pub fn classify_shadow_mask_violations(
  mask : Array[ShadowMaskPixelClass],
  visibility : Array[Double],
  profile : ShadowBiasProfile,
) -> Result[ShadowClassificationReport, LightingError] {
  if mask.length() != visibility.length() {
    return Err(MaskLengthMismatch(mask.length(), visibility.length()))
  }
  let mut lit_count = 0
  let mut contact_count = 0
  let mut edge_count = 0
  let mut acne = 0
  let mut peter_panning = 0
  for i = 0; i < mask.length(); i = i + 1 {
    let vis = visibility[i]
    if !double_is_finite(vis) {
      return Err(NonFiniteInput("shadow visibility sample"))
    }
    match mask[i] {
      LitReceiver => {
        lit_count = lit_count + 1
        if vis < profile.acne_shadow_threshold {
          acne = acne + 1
        }
      }
      ContactShadow => {
        contact_count = contact_count + 1
        if vis >= profile.peter_panning_lit_threshold {
          peter_panning = peter_panning + 1
        }
      }
      EdgeBandExcluded => edge_count = edge_count + 1
    }
  }
  let ok = acne <= profile.allowed_acne_outside_edge_band &&
    peter_panning <= profile.allowed_peter_panning_outside_edge_band
  Ok({
    profile_id: profile.profile_id,
    total_pixels: mask.length(),
    lit_receiver_pixels: lit_count,
    contact_shadow_pixels: contact_count,
    edge_band_excluded_pixels: edge_count,
    acne_violations: acne,
    peter_panning_violations: peter_panning,
    within_profile_bounds: ok,
  })
}

///|
/// Canonical cube-map direction vectors for `s` right and `t` down in `[-1, 1]`
/// (`design.md` line 132):
/// +X: (1, -t, -s), -X: (-1, -t, s), +Y: (s, 1, t),
/// -Y: (s, -1, -t), +Z: (s, -t, 1), -Z: (-s, -t, -1).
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
/// Inverse projection from a non-zero 3D direction onto `(face, s, t)` matching
/// `cube_face_direction` (`SWB5-029`).
pub fn project_direction_to_cube_face(
  dir : Vec3,
) -> Result[(CubeFace, Double, Double), LightingError] {
  if !vec3_is_finite(dir) {
    return Err(NonFiniteInput("cube direction"))
  }
  let ax = dir.x.abs()
  let ay = dir.y.abs()
  let az = dir.z.abs()
  if ax <= 1.0e-24 && ay <= 1.0e-24 && az <= 1.0e-24 {
    return Err(ZeroLengthVector("cube direction"))
  }
  if ax >= ay && ax >= az {
    if dir.x >= 0.0 {
      Ok((PosX, -dir.z / ax, -dir.y / ax))
    } else {
      Ok((NegX, dir.z / ax, -dir.y / ax))
    }
  } else if ay >= ax && ay >= az {
    if dir.y >= 0.0 {
      Ok((PosY, dir.x / ay, dir.z / ay))
    } else {
      Ok((NegY, dir.x / ay, -dir.z / ay))
    }
  } else if dir.z >= 0.0 {
    Ok((PosZ, dir.x / az, -dir.y / az))
  } else {
    Ok((NegZ, -dir.x / az, -dir.y / az))
  }
}

///|
/// Convert canonical face `(s, t)` in `[-1, 1]` to top-left canonical render-target UV `[0, 1]`.
pub fn canonical_rt_uv(s : Double, t : Double) -> (Double, Double) {
  (0.5 * s + 0.5, 0.5 * t + 0.5)
}

///|
/// Convert canonical top-left render-target V into backend sampler V (`design.md` line 128):
/// WebGPU samples canonical V directly; WebGL2 flips `1 - V` exactly once.
pub fn sample_rt_v_for_backend(
  v_canonical : Double,
  backend : GraphicsBackend,
) -> Double {
  match backend {
    WebGpu => v_canonical
    WebGl2 => 1.0 - v_canonical
  }
}

///|
/// Build canonical outward point-shadow face view matrix so that `x_ndc = s`,
/// `y_ndc = -t`, and `-z_view = major_axis` for every face (`SWB5-029`).
pub fn point_face_view_matrix(face : CubeFace, light_pos : Vec3) -> Mat4 {
  let (x_axis, y_axis, z_axis) = match face {
    PosX => (vec3(0.0, 0.0, -1.0), vec3(0.0, 1.0, 0.0), vec3(-1.0, 0.0, 0.0))
    NegX => (vec3(0.0, 0.0, 1.0), vec3(0.0, 1.0, 0.0), vec3(1.0, 0.0, 0.0))
    PosY => (vec3(1.0, 0.0, 0.0), vec3(0.0, 0.0, -1.0), vec3(0.0, -1.0, 0.0))
    NegY => (vec3(1.0, 0.0, 0.0), vec3(0.0, 0.0, 1.0), vec3(0.0, 1.0, 0.0))
    PosZ => (vec3(1.0, 0.0, 0.0), vec3(0.0, 1.0, 0.0), vec3(0.0, 0.0, -1.0))
    NegZ => (vec3(-1.0, 0.0, 0.0), vec3(0.0, 1.0, 0.0), vec3(0.0, 0.0, 1.0))
  }
  let m = FixedArray::make(16, 0.0)
  m[0] = x_axis.x
  m[4] = x_axis.y
  m[8] = x_axis.z
  m[12] = -vec3_dot(x_axis, light_pos)

  m[1] = y_axis.x
  m[5] = y_axis.y
  m[9] = y_axis.z
  m[13] = -vec3_dot(y_axis, light_pos)

  m[2] = z_axis.x
  m[6] = z_axis.y
  m[10] = z_axis.z
  m[14] = -vec3_dot(z_axis, light_pos)

  m[3] = 0.0
  m[7] = 0.0
  m[11] = 0.0
  m[15] = 1.0
  { m, }
}

///|
/// Build cone-aligned perspective projection for a spot light (`SWB5-029`).
pub fn build_spot_shadow_projection(
  light : SpotLight,
  backend : GraphicsBackend,
) -> Result[SpotShadowProjection, LightingError] {
  match validate_light(Spot(light)) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let dir = match vec3_normalize(light.emission_direction) {
    Ok(d) => d
    Err(e) => return Err(e)
  }
  let near_plane = if light.shadow_near > 0.0 { light.shadow_near } else { 0.1 }
  let far_plane = if light.range > 0.0 { light.range } else { 100.0 }
  if far_plane <= near_plane {
    return Err(InvalidRange("spot shadow far_plane must exceed near_plane"))
  }
  let fov_y_rad = 2.0 * light.outer_cone_angle
  let up_ref = if dir.y.abs() > 0.99 { vec3(0.0, 0.0, 1.0) } else { vec3(0.0, 1.0, 0.0) }
  let view_matrix = match
    mat4_look_at(light.position, vec3_add(light.position, dir), up_ref) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let projection_matrix = match
    perspective_for_backend(fov_y_rad, 1.0, near_plane, far_plane, backend) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  Ok({
    light_stable_id: light.stable_id,
    backend,
    fov_y_rad,
    aspect: 1.0,
    near_plane,
    far_plane,
    view_matrix,
    projection_matrix,
  })
}

///|
/// Build complete 6-face point-light cube shadow projections in canonical
/// `+X, -X, +Y, -Y, +Z, -Z` order (`SWB5-029`).
pub fn build_point_cube_projection(
  light : PointLight,
  backend : GraphicsBackend,
) -> Result[PointCubeProjection, LightingError] {
  match validate_light(Point(light)) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let near_plane = if light.shadow_near > 0.0 { light.shadow_near } else { 0.1 }
  let far_plane = if light.range > 0.0 { light.range } else { 100.0 }
  if far_plane <= near_plane {
    return Err(InvalidRange("point shadow far_plane must exceed near_plane"))
  }
  let proj = match
    perspective_for_backend(HALF_PI, 1.0, near_plane, far_plane, backend) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  let canonical = CubeFace::all_canonical()
  let faces : FixedArray[PointFaceProjection] = FixedArray::makei(
    POINT_SHADOW_FACE_COUNT,
    fn(i) {
      let face = canonical[i]
      {
        face,
        face_index: face.index(),
        view_matrix: point_face_view_matrix(face, light.position),
        projection_matrix: proj,
        winding_flip_required: true,
      }
    },
  )
  Ok({
    light_stable_id: light.stable_id,
    backend,
    near_plane,
    far_plane,
    faces,
  })
}

///|
fn required_slices_for_light(light : Light, csm : CsmProfile) -> Int {
  match light {
    Directional(l) =>
      if l.casts_shadow {
        if l.csm_enabled { csm.cascade_count } else { 1 }
      } else {
        0
      }
    Spot(l) => if l.casts_shadow { 1 } else { 0 }
    Point(l) => if l.casts_shadow { POINT_SHADOW_FACE_COUNT } else { 0 }
    Ambient(_) => 0
    Hemisphere(_) => 0
  }
}

///|
/// Build a deterministic, capability-gated, dependency-ordered `ShadowPlan`
/// under an explicit device generation (`SWB5-024`, `SWB5-027`, `SWB5-028`,
/// `SWB5-029`, `WD-SF-008`).
///
/// Directly delegates shadow layer-count & byte-budget admission to
/// `v5_proofs::fits_byte_budget` and every scheduled depth-array layer slice
/// ownership & disjointness check to `v5_proofs::owns_disjoint_slice`.
pub fn plan_shadow_passes_for_generation(
  light_list : LightList,
  backend : GraphicsBackend,
  budget : LightBudgetProfile,
  csm : CsmProfile,
  casters : Array[ShadowCasterDesc],
  sample_num : Int,
  sample_den : Int,
  scene_bounds : Aabb,
  active_generation : Int,
  owner_generation : Int,
) -> Result[ShadowPlan, ShadowCapabilityRefusal] {
  let make_refusal = fn(
    reason_code : String,
    detail : String,
    req_layers : Int,
    req_res : Int,
    req_bytes : Int,
  ) -> ShadowCapabilityRefusal {
    {
      reason_code,
      detail,
      requested_layers: req_layers,
      max_layers: budget.max_shadow_layers,
      requested_resolution: req_res,
      max_resolution: budget.max_shadow_map_resolution,
      requested_bytes: req_bytes,
      max_bytes: budget.max_shadow_bytes,
      retained_lighting_mode: budget.retained_lighting_mode,
    }
  }
  // Collect shadow-casting lights sorted strictly by stable_id ascending.
  let shadow_lights : Array[Light] = []
  for i = 0; i < light_list.selected.length(); i = i + 1 {
    let l = light_list.selected[i].light
    if l.casts_shadow() {
      shadow_lights.push(l)
    }
  }
  let sn = shadow_lights.length()
  for i = 1; i < sn; i = i + 1 {
    let key = shadow_lights[i]
    let mut j = i
    while j > 0 && key.stable_id() < shadow_lights[j - 1].stable_id() {
      shadow_lights[j] = shadow_lights[j - 1]
      j = j - 1
    }
    shadow_lights[j] = key
  }
  let mut requested_layers = 0
  for i = 0; i < shadow_lights.length(); i = i + 1 {
    requested_layers = requested_layers +
      required_slices_for_light(shadow_lights[i], csm)
  }
  if requested_layers == 0 {
    return Ok({
      active_generation,
      backend,
      depth_format: budget.depth_format,
      map_resolution: 0,
      shadow_array_texture_unit: SHADOW_ARRAY_TEXTURE_UNIT,
      total_layers: 0,
      estimated_shadow_bytes: 0,
      pose_sample_num: sample_num,
      pose_sample_den: sample_den,
      passes: [],
      consumers: [],
      retained_lighting_mode: budget.retained_lighting_mode,
    })
  }
  let map_res = csm.map_resolution
  let bpp = budget.depth_format.aligned_bytes_per_texel()
  if map_res <= 0 ||
    map_res > 8192 ||
    !@v5_proofs.fits_byte_budget(0, map_res, budget.max_shadow_map_resolution) {
    return Err(
      make_refusal(
        "SHADOW_RESOLUTION_EXCEEDS_PROFILE",
        "requested shadow map resolution exceeds active backend budget",
        requested_layers,
        map_res,
        0,
      ),
    )
  }
  let bytes_per_layer = map_res * map_res * bpp
  if !@v5_proofs.fits_byte_budget(0, requested_layers, budget.max_shadow_layers) {
    let est_i64 = requested_layers.to_int64() * bytes_per_layer.to_int64()
    let est_clamped = if est_i64 > 2147483647L { 2147483647 } else { est_i64.to_int() }
    return Err(
      make_refusal(
        "SHADOW_LAYERS_EXCEED_PROFILE",
        "requested shadow array layers exceed active backend budget",
        requested_layers,
        map_res,
        est_clamped,
      ),
    )
  }
  // Admit shadow depth-array bytes layer-by-layer directly via v5_proofs::fits_byte_budget.
  let mut used_shadow_bytes = 0
  for layer_idx = 0; layer_idx < requested_layers; layer_idx = layer_idx + 1 {
    if !@v5_proofs.fits_byte_budget(
      used_shadow_bytes,
      bytes_per_layer,
      budget.max_shadow_bytes,
    ) ||
      !@v5_proofs.fits_byte_budget(
        used_shadow_bytes,
        bytes_per_layer,
        budget.max_allocation_bytes,
      ) {
      let est_i64 = requested_layers.to_int64() * bytes_per_layer.to_int64()
      let est_clamped = if est_i64 > 2147483647L { 2147483647 } else { est_i64.to_int() }
      return Err(
        make_refusal(
          "SHADOW_MEMORY_EXCEEDS_PROFILE",
          "estimated shadow depth array bytes exceed active backend budget",
          requested_layers,
          map_res,
          est_clamped,
        ),
      )
    }
    used_shadow_bytes = used_shadow_bytes + bytes_per_layer
  }
  let pose_casters = match
    select_pose_casters(casters, sample_num, sample_den, scene_bounds) {
    Ok(cs) => cs
    Err(_) =>
      return Err(
        make_refusal(
          "INVALID_POSE_CASTER_SET",
          "caster pose sample mismatch or invalid bounds",
          requested_layers,
          map_res,
          used_shadow_bytes,
        ),
      )
  }
  let caster_ids : Array[UInt] = []
  let mut masked_count = 0
  let mut skinned_count = 0
  for i = 0; i < pose_casters.length(); i = i + 1 {
    caster_ids.push(pose_casters[i].caster_id)
    if pose_casters[i].alpha_mask_enabled {
      masked_count = masked_count + 1
    }
    if pose_casters[i].is_skinned {
      skinned_count = skinned_count + 1
    }
  }
  let splits = match compute_csm_breaks(csm) {
    Ok(s) => s
    Err(_) =>
      return Err(
        make_refusal(
          "INVALID_CSM_PROFILE",
          "failed to compute monotonic CSM splits",
          requested_layers,
          map_res,
          used_shadow_bytes,
        ),
      )
  }
  let passes : Array[ShadowPassDescriptor] = []
  let read_layers : Array[Int] = []
  let dep_indices : Array[Int] = []
  let mut next_layer = 0
  let admit_layer = fn(layer : Int) -> Bool {
    if !@v5_proofs.owns_disjoint_slice(
      active_generation,
      owner_generation,
      active_generation,
      layer,
      1,
      budget.max_shadow_layers,
      1,
      budget.max_shadow_layers + 1,
    ) {
      return false
    }
    for k = 0; k < passes.length(); k = k + 1 {
      if !@v5_proofs.owns_disjoint_slice(
        active_generation,
        passes[k].owner_generation,
        owner_generation,
        passes[k].target_layer,
        1,
        layer,
        1,
        budget.max_shadow_layers,
      ) {
        return false
      }
    }
    true
  }
  for i = 0; i < shadow_lights.length(); i = i + 1 {
    match shadow_lights[i] {
      Directional(l) => {
        let count = if l.csm_enabled { splits.length() } else { 1 }
        for c = 0; c < count; c = c + 1 {
          if !admit_layer(next_layer) {
            return Err(
              make_refusal(
                "SHADOW_SLICE_OWNERSHIP_REFUSED",
                "shadow depth-array slice failed v5_proofs::owns_disjoint_slice admission",
                requested_layers,
                map_res,
                used_shadow_bytes,
              ),
            )
          }
          let fit = match
            fit_csm_cascade(
              csm,
              splits[c],
              l.emission_direction,
              scene_bounds,
              scene_bounds,
              backend,
            ) {
            Ok(f) => f
            Err(_) =>
              return Err(
                make_refusal(
                  "CSM_FIT_FAILED",
                  "failed to fit directional CSM cascade",
                  requested_layers,
                  map_res,
                  used_shadow_bytes,
                ),
              )
          }
          let pass_idx = passes.length()
          passes.push({
            pass_index: pass_idx,
            light_stable_id: l.stable_id,
            kind: DirectionalCascade(c, count),
            owner_generation,
            target_layer: next_layer,
            map_resolution: map_res,
            depth_format: budget.depth_format,
            near_plane: fit.near_plane,
            far_plane: fit.far_plane,
            view_matrix: fit.view_matrix,
            projection_matrix: fit.projection_matrix,
            pose_sample_num: sample_num,
            pose_sample_den: sample_den,
            caster_ids,
            masked_caster_count: masked_count,
            skinned_caster_count: skinned_count,
            depends_on_skin_stage: skinned_count > 0,
          })
          read_layers.push(next_layer)
          dep_indices.push(pass_idx)
          next_layer = next_layer + 1
        }
      }
      Spot(l) => {
        if !admit_layer(next_layer) {
          return Err(
            make_refusal(
              "SHADOW_SLICE_OWNERSHIP_REFUSED",
              "spot shadow slice failed v5_proofs::owns_disjoint_slice admission",
              requested_layers,
              map_res,
              used_shadow_bytes,
            ),
          )
        }
        let proj = match build_spot_shadow_projection(l, backend) {
          Ok(p) => p
          Err(_) =>
            return Err(
              make_refusal(
                "SPOT_PROJECTION_FAILED",
                "failed to build spot shadow projection",
                requested_layers,
                map_res,
                used_shadow_bytes,
              ),
            )
        }
        let pass_idx = passes.length()
        passes.push({
          pass_index: pass_idx,
          light_stable_id: l.stable_id,
          kind: SpotPerspective,
          owner_generation,
          target_layer: next_layer,
          map_resolution: map_res,
          depth_format: budget.depth_format,
          near_plane: proj.near_plane,
          far_plane: proj.far_plane,
          view_matrix: proj.view_matrix,
          projection_matrix: proj.projection_matrix,
          pose_sample_num: sample_num,
          pose_sample_den: sample_den,
          caster_ids,
          masked_caster_count: masked_count,
          skinned_caster_count: skinned_count,
          depends_on_skin_stage: skinned_count > 0,
        })
        read_layers.push(next_layer)
        dep_indices.push(pass_idx)
        next_layer = next_layer + 1
      }
      Point(l) => {
        let cube = match build_point_cube_projection(l, backend) {
          Ok(p) => p
          Err(_) =>
            return Err(
              make_refusal(
                "POINT_PROJECTION_FAILED",
                "failed to build 6-face point shadow projection",
                requested_layers,
                map_res,
                used_shadow_bytes,
              ),
            )
        }
        for f = 0; f < POINT_SHADOW_FACE_COUNT; f = f + 1 {
          if !admit_layer(next_layer) {
            return Err(
              make_refusal(
                "SHADOW_SLICE_OWNERSHIP_REFUSED",
                "point cube-face slice failed v5_proofs::owns_disjoint_slice admission",
                requested_layers,
                map_res,
                used_shadow_bytes,
              ),
            )
          }
          let fp = cube.faces[f]
          let pass_idx = passes.length()
          passes.push({
            pass_index: pass_idx,
            light_stable_id: l.stable_id,
            kind: PointCubeFace(fp.face),
            owner_generation,
            target_layer: next_layer,
            map_resolution: map_res,
            depth_format: budget.depth_format,
            near_plane: cube.near_plane,
            far_plane: cube.far_plane,
            view_matrix: fp.view_matrix,
            projection_matrix: fp.projection_matrix,
            pose_sample_num: sample_num,
            pose_sample_den: sample_den,
            caster_ids,
            masked_caster_count: masked_count,
            skinned_caster_count: skinned_count,
            depends_on_skin_stage: skinned_count > 0,
          })
          read_layers.push(next_layer)
          dep_indices.push(pass_idx)
          next_layer = next_layer + 1
        }
      }
      Ambient(_) | Hemisphere(_) => ()
    }
  }
  let consumers : Array[ShadowConsumerEdge] = [
    {
      consumer_pass_name: "opaque_masked_color",
      consumer_order_index: passes.length(),
      read_layers,
      depends_on_pass_indices: dep_indices,
    },
  ]
  Ok({
    active_generation,
    backend,
    depth_format: budget.depth_format,
    map_resolution: map_res,
    shadow_array_texture_unit: SHADOW_ARRAY_TEXTURE_UNIT,
    total_layers: next_layer,
    estimated_shadow_bytes: used_shadow_bytes,
    pose_sample_num: sample_num,
    pose_sample_den: sample_den,
    passes,
    consumers,
    retained_lighting_mode: budget.retained_lighting_mode,
  })
}

///|
/// Convenience wrapper for `plan_shadow_passes_for_generation` on generation 1.
pub fn plan_shadow_passes(
  light_list : LightList,
  backend : GraphicsBackend,
  budget : LightBudgetProfile,
  csm : CsmProfile,
  casters : Array[ShadowCasterDesc],
  sample_num : Int,
  sample_den : Int,
  scene_bounds : Aabb,
) -> Result[ShadowPlan, ShadowCapabilityRefusal] {
  plan_shadow_passes_for_generation(
    light_list, backend, budget, csm, casters, sample_num, sample_den, scene_bounds,
    1, 1,
  )
}

///|
/// Validate shadow pass dependency order, slice ownership/disjointness via
/// `v5_proofs::owns_disjoint_slice`, complete cascade / 6-face point groups,
/// and producer-before-consumer invariants (`SWB5-027`, `SWB5-028`, `WD-SF-008`).
pub fn validate_shadow_plan(plan : ShadowPlan) -> Result[Unit, ShadowPlanError] {
  let layer_writer : Array[Int] = if plan.total_layers > 0 {
    Array::make(plan.total_layers, -1)
  } else {
    []
  }
  for i = 0; i < plan.passes.length(); i = i + 1 {
    let p = plan.passes[i]
    if p.pass_index != i {
      return Err(NonCanonicalPassOrder(i))
    }
    // Delegate active_generation, owner_generation, and layer bounds exclusively
    // to v5_proofs::owns_disjoint_slice (no duplicated inline bounds/gen guard).
    if !@v5_proofs.owns_disjoint_slice(
      plan.active_generation,
      p.owner_generation,
      plan.active_generation,
      p.target_layer,
      1,
      plan.total_layers,
      1,
      plan.total_layers + 1,
    ) {
      if plan.active_generation < 1 || p.owner_generation != plan.active_generation {
        return Err(StaleGeneration(plan.active_generation, p.owner_generation))
      }
      return Err(LayerOutOfBounds(p.target_layer, plan.total_layers))
    }
    // Delegate pairwise write-slice disjointness exclusively to v5_proofs::owns_disjoint_slice.
    for j = 0; j < i; j = j + 1 {
      let prev_pass = plan.passes[j]
      if !@v5_proofs.owns_disjoint_slice(
        plan.active_generation,
        prev_pass.owner_generation,
        p.owner_generation,
        prev_pass.target_layer,
        1,
        p.target_layer,
        1,
        plan.total_layers,
      ) {
        if prev_pass.target_layer == p.target_layer {
          return Err(DuplicateLayerWrite(p.target_layer))
        }
        return Err(SliceOwnershipOrOverlapViolation(j, i))
      }
    }
    layer_writer[p.target_layer] = i
    if i > 0 {
      let prev = plan.passes[i - 1]
      if p.light_stable_id < prev.light_stable_id {
        return Err(NonCanonicalPassOrder(i))
      }
      if p.light_stable_id == prev.light_stable_id &&
        p.kind.sub_index() <= prev.kind.sub_index() {
        return Err(NonCanonicalPassOrder(i))
      }
    }
  }
  // Verify point-light 6-face completeness & canonical +X,-X,+Y,-Y,+Z,-Z sequence,
  // and directional cascade contiguous indexing from 0.
  let mut idx = 0
  while idx < plan.passes.length() {
    let first = plan.passes[idx]
    let lid = first.light_stable_id
    let mut group_end = idx
    while group_end < plan.passes.length() &&
      plan.passes[group_end].light_stable_id == lid {
      group_end = group_end + 1
    }
    let group_len = group_end - idx
    match first.kind {
      PointCubeFace(_) => {
        if group_len != POINT_SHADOW_FACE_COUNT {
          return Err(
            IncompleteLightSlices(lid, group_len, POINT_SHADOW_FACE_COUNT),
          )
        }
        for f = 0; f < POINT_SHADOW_FACE_COUNT; f = f + 1 {
          let actual_sub = plan.passes[idx + f].kind.sub_index()
          if actual_sub != f {
            return Err(WrongPointFaceOrder(lid, f, actual_sub))
          }
        }
      }
      DirectionalCascade(_, expected_count) => {
        if group_len != expected_count || expected_count < 1 {
          return Err(IncompleteLightSlices(lid, group_len, expected_count))
        }
        for c = 0; c < group_len; c = c + 1 {
          match plan.passes[idx + c].kind {
            DirectionalCascade(sub, exp) =>
              if sub != c || exp != expected_count {
                return Err(NonCanonicalPassOrder(idx + c))
              }
            _ => return Err(NonCanonicalPassOrder(idx + c))
          }
        }
      }
      SpotPerspective =>
        if group_len != 1 {
          return Err(IncompleteLightSlices(lid, group_len, 1))
        }
    }
    idx = group_end
  }
  // Verify every consumer reads only layers written by strictly earlier passes.
  for c = 0; c < plan.consumers.length(); c = c + 1 {
    let edge = plan.consumers[c]
    if edge.read_layers.length() > 0 && plan.total_layers == 0 {
      return Err(EmptyShadowArrayWithConsumer(edge.consumer_pass_name))
    }
    for r = 0; r < edge.read_layers.length(); r = r + 1 {
      let layer = edge.read_layers[r]
      if !@v5_proofs.owns_disjoint_slice(
        plan.active_generation,
        plan.active_generation,
        plan.active_generation,
        layer,
        1,
        plan.total_layers,
        1,
        plan.total_layers + 1,
      ) {
        return Err(LayerOutOfBounds(layer, plan.total_layers))
      }
      let writer_pass = layer_writer[layer]
      if writer_pass < 0 || writer_pass >= edge.consumer_order_index {
        return Err(ReadBeforeWrite(edge.consumer_pass_name, layer))
      }
    }
    for d = 0; d < edge.depends_on_pass_indices.length(); d = d + 1 {
      let dep = edge.depends_on_pass_indices[d]
      if dep < 0 || dep >= plan.passes.length() || dep >= edge.consumer_order_index {
        return Err(ReadBeforeWrite(edge.consumer_pass_name, dep))
      }
    }
  }
  Ok(())
}
