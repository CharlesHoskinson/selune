///|
/// Shared post-graph variant IR -> WGSL and GLSL ES 3.00 production fragment
/// shader emitters + pure MoonBit FIPS 180-4 SHA-256 digests
/// (`SWB5-064`..`SWB5-067`, `SWB6-037`, `SWB6-056`..`SWB6-063`).
///
/// Enforces:
/// - Real Horizon-Based GTAO (view-space depth reconstruction, multi-angle
///   horizon search against view normals, open-plane preservation, crevice
///   darkening; zero constant-1.0 stubs).
/// - Selective masked linear HDR bloom (Karis firefly clamp, 13-tap downsample,
///   9-tap separable H/V Gaussian blur, 9-tap tent upsample; strictly disabled
///   on 8-bit RGBA8 LDR fallbacks).
/// - Three-pass SMAA (luma/color edge detect, area/search weight lookup,
///   neighborhood blend).
/// - Temporal AA / TRAA (closest-depth velocity dilation, reprojection, 3x3
///   YCoCg variance clamping, camera-cut/resize/disocclusion history reset).
/// - Screen-Space Reflections / SSR (view-space depth raymarch, binary
///   refinement, smooth falloff to planar/IBL fallback on ray misses).
/// - Depth of Field / DOF (physical thin-lens CoC from linearized depth,
///   foreground/background bokeh separation).
/// - Stable-ID Silhouette Outline (Sobel/neighbor ID-edge detection at declared
///   pixel width with depth-gated exclusion of unselected foreground instances).
/// - 3D Color Grading LUT (explicit 8-tap trilinear sampling in declared color
///   domain).
/// - Single-encode AgX / ACESFilmic / Neutral / Reinhard / Cineon / Linear tone
///   mapping + FXAA 3.11 Quality.
/// - Canonical top-left V on WebGPU/WGSL and single `1.0 - v_uv.y` render-target
///   V conversion on WebGL2/GLSL ES 3.00.
/// - Single-sample GTAO/SSAO replay texture bindings (never multisampled depth)
///   and Group 3 / Pass UBO texture limits `<= 4`.

///|
fn wgsl_tonemap_body(op : ToneMapOperator) -> String {
  match op {
    Linear =>
      "fn apply_tonemap(c: vec3<f32>, exposure: f32) -> vec3<f32> { return clamp(c * exposure, vec3<f32>(0.0), vec3<f32>(1.0)); }\n"
    Reinhard =>
      "fn apply_tonemap(c: vec3<f32>, exposure: f32) -> vec3<f32> { let x = max(c * exposure, vec3<f32>(0.0)); return clamp(x / (vec3<f32>(1.0) + x), vec3<f32>(0.0), vec3<f32>(1.0)); }\n"
    Cineon =>
      "fn apply_tonemap(c: vec3<f32>, exposure: f32) -> vec3<f32> { let x = max(c * exposure - vec3<f32>(0.004), vec3<f32>(0.0)); let a = x * (6.2 * x + vec3<f32>(0.5)); let b = x * (6.2 * x + vec3<f32>(1.7)) + vec3<f32>(0.06); return pow(max(a / b, vec3<f32>(0.0)), vec3<f32>(2.2)); }\n"
    ACESFilmic =>
      "fn rrt_odt_fit(v: vec3<f32>) -> vec3<f32> { return (v * (v + vec3<f32>(0.0245786)) - vec3<f32>(0.000090537)) / (v * (0.983729 * v + vec3<f32>(0.4329510)) + vec3<f32>(0.238081)); }\nfn apply_tonemap(c: vec3<f32>, exposure: f32) -> vec3<f32> { let in_m = mat3x3<f32>(vec3<f32>(0.59719, 0.07600, 0.02840), vec3<f32>(0.35458, 0.90834, 0.13383), vec3<f32>(0.04823, 0.01566, 0.83777)); let out_m = mat3x3<f32>(vec3<f32>(1.60475, -0.10208, -0.00327), vec3<f32>(-0.53108, 1.10813, -0.07276), vec3<f32>(-0.07367, -0.00605, 1.07602)); return clamp(out_m * rrt_odt_fit(in_m * (c * (exposure / 0.6))), vec3<f32>(0.0), vec3<f32>(1.0)); }\n"
    AgX =>
      "fn agx_contrast(x: vec3<f32>) -> vec3<f32> { let x2 = x * x; let x4 = x2 * x2; return 15.5 * x4 * x2 - 40.14 * x4 * x + 31.96 * x4 - 6.868 * x2 * x + 0.4298 * x2 + 0.1191 * x - vec3<f32>(0.00232); }\nfn apply_tonemap(c: vec3<f32>, exposure: f32) -> vec3<f32> { let s2r = mat3x3<f32>(vec3<f32>(0.6274, 0.0691, 0.0164), vec3<f32>(0.3293, 0.9195, 0.0880), vec3<f32>(0.0433, 0.0113, 0.8956)); let r2s = mat3x3<f32>(vec3<f32>(1.6605, -0.1246, -0.0182), vec3<f32>(-0.5876, 1.1329, -0.1006), vec3<f32>(-0.0728, -0.0083, 1.1187)); let inset = mat3x3<f32>(vec3<f32>(0.85662715, 0.13731897, 0.11189821), vec3<f32>(0.09512124, 0.76124199, 0.07679942), vec3<f32>(0.04825161, 0.10143904, 0.81130237)); let outset = mat3x3<f32>(vec3<f32>(1.12710058, -0.14132976, -0.14132976), vec3<f32>(-0.11060664, 1.15782370, -0.11060664), vec3<f32>(-0.01649394, -0.01649394, 1.25193641)); var v = inset * (s2r * (c * exposure)); v = clamp((log2(max(v, vec3<f32>(1e-10))) - vec3<f32>(-12.47393)) / vec3<f32>(16.499999), vec3<f32>(0.0), vec3<f32>(1.0)); v = outset * agx_contrast(v); return clamp(r2s * pow(max(v, vec3<f32>(0.0)), vec3<f32>(2.2)), vec3<f32>(0.0), vec3<f32>(1.0)); }\n"
    Neutral =>
      "fn apply_tonemap(c: vec3<f32>, exposure: f32) -> vec3<f32> { var v = c * exposure; let x = min(v.r, min(v.g, v.b)); let off = select(0.04, x - 6.25 * x * x, x < 0.08); v = v - vec3<f32>(off); let peak = max(v.r, max(v.g, v.b)); if (peak < 0.76) { return clamp(v, vec3<f32>(0.0), vec3<f32>(1.0)); } let d = 0.24; let np = 1.0 - (d * d) / (peak + d - 0.76); v = v * (np / peak); let g = 1.0 - 1.0 / (0.15 * (peak - np) + 1.0); return clamp(mix(v, vec3<f32>(np), g), vec3<f32>(0.0), vec3<f32>(1.0)); }\n"
  }
}

///|
fn glsl_tonemap_body(op : ToneMapOperator) -> String {
  match op {
    Linear =>
      "vec3 apply_tonemap(vec3 c, float exposure) { return clamp(c * exposure, 0.0, 1.0); }\n"
    Reinhard =>
      "vec3 apply_tonemap(vec3 c, float exposure) { vec3 x = max(c * exposure, vec3(0.0)); return clamp(x / (vec3(1.0) + x), 0.0, 1.0); }\n"
    Cineon =>
      "vec3 apply_tonemap(vec3 c, float exposure) { vec3 x = max(c * exposure - 0.004, vec3(0.0)); return pow(max((x * (6.2 * x + 0.5)) / (x * (6.2 * x + 1.7) + 0.06), vec3(0.0)), vec3(2.2)); }\n"
    ACESFilmic =>
      "vec3 rrt_odt_fit(vec3 v) { return (v * (v + 0.0245786) - 0.000090537) / (v * (0.983729 * v + 0.4329510) + 0.238081); }\nvec3 apply_tonemap(vec3 c, float exposure) { const mat3 in_m = mat3(vec3(0.59719, 0.07600, 0.02840), vec3(0.35458, 0.90834, 0.13383), vec3(0.04823, 0.01566, 0.83777)); const mat3 out_m = mat3(vec3(1.60475, -0.10208, -0.00327), vec3(-0.53108, 1.10813, -0.07276), vec3(-0.07367, -0.00605, 1.07602)); return clamp(out_m * rrt_odt_fit(in_m * (c * (exposure / 0.6))), 0.0, 1.0); }\n"
    AgX =>
      "vec3 agx_contrast(vec3 x) { vec3 x2 = x * x; vec3 x4 = x2 * x2; return 15.5 * x4 * x2 - 40.14 * x4 * x + 31.96 * x4 - 6.868 * x2 * x + 0.4298 * x2 + 0.1191 * x - 0.00232; }\nvec3 apply_tonemap(vec3 c, float exposure) { const mat3 s2r = mat3(vec3(0.6274, 0.0691, 0.0164), vec3(0.3293, 0.9195, 0.0880), vec3(0.0433, 0.0113, 0.8956)); const mat3 r2s = mat3(vec3(1.6605, -0.1246, -0.0182), vec3(-0.5876, 1.1329, -0.1006), vec3(-0.0728, -0.0083, 1.1187)); const mat3 inset = mat3(vec3(0.85662715, 0.13731897, 0.11189821), vec3(0.09512124, 0.76124199, 0.07679942), vec3(0.04825161, 0.10143904, 0.81130237)); const mat3 outset = mat3(vec3(1.12710058, -0.14132976, -0.14132976), vec3(-0.11060664, 1.15782370, -0.11060664), vec3(-0.01649394, -0.01649394, 1.25193641)); vec3 v = inset * (s2r * (c * exposure)); v = clamp((log2(max(v, vec3(1e-10))) - (-12.47393)) / 16.499999, 0.0, 1.0); v = outset * agx_contrast(v); return clamp(r2s * pow(max(v, vec3(0.0)), vec3(2.2)), 0.0, 1.0); }\n"
    Neutral =>
      "vec3 apply_tonemap(vec3 c, float exposure) { vec3 v = c * exposure; float x = min(v.r, min(v.g, v.b)); float off = x < 0.08 ? x - 6.25 * x * x : 0.04; v -= off; float peak = max(v.r, max(v.g, v.b)); if (peak < 0.76) return clamp(v, 0.0, 1.0); float d = 0.24; float np = 1.0 - (d * d) / (peak + d - 0.76); v *= np / peak; float g = 1.0 - 1.0 / (0.15 * (peak - np) + 1.0); return clamp(mix(v, vec3(np), g), 0.0, 1.0); }\n"
  }
}

///|
/// Production Horizon-Based GTAO WGSL fragment shader (`SWB6-037`).
/// Reconstructs right-handed view-space position from single-sample depth,
/// evaluates 4 azimuth slices x 4 bidirectional radial steps against view-space
/// normals with smooth distance falloff, darkens crevices, and preserves flat
/// open planes at AO = 1.0.
fn emit_wgsl_gtao_shader() -> String {
  "// Jenevelle v6 WGSL Horizon-Based GTAO Pass (SWB6-037, SPEC-R2-L01 single-sample depth)\n" +
  "@group(3) @binding(0) var u_ssao_depth: texture_2d<f32>;\n" +
  "@group(3) @binding(1) var u_ssao_normal: texture_2d<f32>;\n" +
  "@group(3) @binding(2) var u_ssao_sampler: sampler;\n" +
  "struct GtaoParams {\n" +
  "  proj_info: vec4<f32>,\n" +
  "  ao_params: vec4<f32>,\n" +
  "  inv_resolution: vec4<f32>,\n" +
  "};\n" +
  "@group(3) @binding(3) var<uniform> u_gtao: GtaoParams;\n" +
  "const GTAO_PI: f32 = 3.14159265;\n" +
  "const GTAO_HALF_PI: f32 = 1.57079633;\n" +
  "const GTAO_SLICES: i32 = 4;\n" +
  "const GTAO_STEPS: i32 = 4;\n" +
  "fn linearize_depth(raw_depth: f32, near_z: f32, far_z: f32) -> f32 {\n" +
  "  let z_ndc = clamp(raw_depth, 0.0, 1.0);\n" +
  "  return (near_z * far_z) / max(far_z - z_ndc * (far_z - near_z), 1e-5);\n" +
  "}\n" +
  "fn reconstruct_view_pos(uv: vec2<f32>, raw_depth: f32) -> vec3<f32> {\n" +
  "  let view_z = linearize_depth(raw_depth, u_gtao.proj_info.z, u_gtao.proj_info.w);\n" +
  "  let ndc_x = uv.x * 2.0 - 1.0;\n" +
  "  let ndc_y = (0.5 - uv.y) * 2.0;\n" +
  "  return vec3<f32>(ndc_x * u_gtao.proj_info.x * view_z, ndc_y * u_gtao.proj_info.y * view_z, -view_z);\n" +
  "}\n" +
  "fn gtao_spatial_noise(pixel_xy: vec2<f32>, frame_idx: f32) -> vec2<f32> {\n" +
  "  let p = pixel_xy + vec2<f32>(frame_idx * 5.588238, frame_idx * 11.176476);\n" +
  "  let phi = fract(52.9829189 * fract(dot(p, vec2<f32>(0.06711056, 0.00583715))));\n" +
  "  let jitter = fract(dot(p, vec2<f32>(0.38196601, 0.61803399)));\n" +
  "  return vec2<f32>(phi, jitter);\n" +
  "}\n" +
  "fn gtao_integrate_slice(h1: f32, h2: f32, n_angle: f32) -> f32 {\n" +
  "  let cos_n = cos(n_angle);\n" +
  "  let sin_n = sin(n_angle);\n" +
  "  let v1 = 0.25 * (-cos(2.0 * h1 - n_angle) + cos_n + 2.0 * h1 * sin_n);\n" +
  "  let v2 = 0.25 * (-cos(2.0 * h2 - n_angle) + cos_n + 2.0 * h2 * sin_n);\n" +
  "  return max(v1 + v2, 0.0);\n" +
  "}\n" +
  "@fragment fn fs_ssao(@location(0) uv: vec2<f32>) -> @location(0) vec4<f32> {\n" +
  "  let raw_d = textureSampleLevel(u_ssao_depth, u_ssao_sampler, uv, 0.0).r;\n" +
  "  if (raw_d >= 0.9999) {\n" +
  "    return vec4<f32>(1.0, 1.0, 1.0, 1.0);\n" +
  "  }\n" +
  "  let view_pos = reconstruct_view_pos(uv, raw_d);\n" +
  "  let view_dir = normalize(-view_pos);\n" +
  "  let raw_n = textureSampleLevel(u_ssao_normal, u_ssao_sampler, uv, 0.0).xyz;\n" +
  "  let view_normal = normalize(raw_n + vec3<f32>(0.0, 0.0, 1e-6));\n" +
  "  let radius = max(u_gtao.ao_params.x, 0.05);\n" +
  "  let bias = max(u_gtao.ao_params.y, 0.001);\n" +
  "  let falloff_start = clamp(u_gtao.ao_params.z, 0.0, radius * 0.95);\n" +
  "  let intensity = max(u_gtao.ao_params.w, 0.01);\n" +
  "  let inv_res = u_gtao.inv_resolution.xy;\n" +
  "  let pixel_xy = uv / max(inv_res, vec2<f32>(1e-6));\n" +
  "  let noise = gtao_spatial_noise(pixel_xy, u_gtao.inv_resolution.z);\n" +
  "  let view_z = max(-view_pos.z, 1e-4);\n" +
  "  let screen_radius_px = clamp((radius / max(u_gtao.proj_info.y * view_z, 1e-4)) * (0.5 / max(inv_res.y, 1e-6)), 2.0, max(u_gtao.inv_resolution.w, 4.0));\n" +
  "  var visibility_acc: f32 = 0.0;\n" +
  "  for (var s: i32 = 0; s < GTAO_SLICES; s = s + 1) {\n" +
  "    let theta = (f32(s) + noise.x) * (GTAO_PI / f32(GTAO_SLICES));\n" +
  "    let omega = vec2<f32>(cos(theta), sin(theta));\n" +
  "    let slice_dir = vec3<f32>(omega.x, -omega.y, 0.0);\n" +
  "    let ortho_axis = normalize(cross(slice_dir, view_dir));\n" +
  "    let proj_n = view_normal - ortho_axis * dot(view_normal, ortho_axis);\n" +
  "    let proj_n_len = max(length(proj_n), 1e-5);\n" +
  "    let ortho_dir = slice_dir - view_dir * dot(slice_dir, view_dir);\n" +
  "    let sign_n = select(-1.0, 1.0, dot(proj_n, ortho_dir) >= 0.0);\n" +
  "    let n_angle = sign_n * acos(clamp(dot(proj_n / proj_n_len, view_dir), -1.0, 1.0));\n" +
  "    var max_cos_pos: f32 = -1.0;\n" +
  "    var max_cos_neg: f32 = -1.0;\n" +
  "    for (var step_i: i32 = 0; step_i < GTAO_STEPS; step_i = step_i + 1) {\n" +
  "      let frac = (f32(step_i) + 0.5 + 0.5 * noise.y) / f32(GTAO_STEPS);\n" +
  "      let step_uv = omega * (frac * frac * screen_radius_px) * inv_res;\n" +
  "      let uv_pos = clamp(uv + step_uv, vec2<f32>(0.001), vec2<f32>(0.999));\n" +
  "      let d_pos = textureSampleLevel(u_ssao_depth, u_ssao_sampler, uv_pos, 0.0).r;\n" +
  "      let h_vec_pos = reconstruct_view_pos(uv_pos, d_pos) - view_pos;\n" +
  "      let dist_pos = length(h_vec_pos);\n" +
  "      let fall_pos = clamp((radius - dist_pos) / max(radius - falloff_start, 1e-4), 0.0, 1.0);\n" +
  "      let cos_pos = dot(h_vec_pos / max(dist_pos, 1e-5), view_dir) - bias;\n" +
  "      max_cos_pos = max(max_cos_pos, mix(-1.0, cos_pos, fall_pos));\n" +
  "      let uv_neg = clamp(uv - step_uv, vec2<f32>(0.001), vec2<f32>(0.999));\n" +
  "      let d_neg = textureSampleLevel(u_ssao_depth, u_ssao_sampler, uv_neg, 0.0).r;\n" +
  "      let h_vec_neg = reconstruct_view_pos(uv_neg, d_neg) - view_pos;\n" +
  "      let dist_neg = length(h_vec_neg);\n" +
  "      let fall_neg = clamp((radius - dist_neg) / max(radius - falloff_start, 1e-4), 0.0, 1.0);\n" +
  "      let cos_neg = dot(h_vec_neg / max(dist_neg, 1e-5), view_dir) - bias;\n" +
  "      max_cos_neg = max(max_cos_neg, mix(-1.0, cos_neg, fall_neg));\n" +
  "    }\n" +
  "    let h1 = n_angle + max(-acos(clamp(max_cos_neg, -1.0, 1.0)) - n_angle, -GTAO_HALF_PI);\n" +
  "    let h2 = n_angle + min(acos(clamp(max_cos_pos, -1.0, 1.0)) - n_angle, GTAO_HALF_PI);\n" +
  "    visibility_acc = visibility_acc + proj_n_len * gtao_integrate_slice(h1, h2, n_angle);\n" +
  "  }\n" +
  "  let ao = pow(clamp(visibility_acc / f32(GTAO_SLICES), 0.0, 1.0), intensity);\n" +
  "  return vec4<f32>(ao, ao, ao, 1.0);\n" +
  "}\n"
}

///|
/// Production Horizon-Based GTAO GLSL ES 3.00 fragment shader (`SWB6-037`).
fn emit_glsl_gtao_shader() -> String {
  "#version 300 es\n" +
  "precision highp float;\n" +
  "// Jenevelle v6 GLSL ES 3.00 Horizon-Based GTAO Pass (SWB6-037, SPEC-R2-L01 single-sample depth, single RT V-flip)\n" +
  "uniform sampler2D u_ssao_depth;\n" +
  "uniform sampler2D u_ssao_normal;\n" +
  "uniform vec4 u_proj_info;\n" +
  "uniform vec4 u_ao_params;\n" +
  "uniform vec4 u_inv_resolution;\n" +
  "in vec2 v_uv;\n" +
  "out vec4 fragColor;\n" +
  "const float GTAO_PI = 3.14159265;\n" +
  "const float GTAO_HALF_PI = 1.57079633;\n" +
  "const int GTAO_SLICES = 4;\n" +
  "const int GTAO_STEPS = 4;\n" +
  "float linearize_depth(float raw_depth, float near_z, float far_z) {\n" +
  "  float z_ndc = clamp(raw_depth, 0.0, 1.0);\n" +
  "  return (near_z * far_z) / max(far_z - z_ndc * (far_z - near_z), 1e-5);\n" +
  "}\n" +
  "vec3 reconstruct_view_pos(vec2 uv, float raw_depth) {\n" +
  "  float view_z = linearize_depth(raw_depth, u_proj_info.z, u_proj_info.w);\n" +
  "  float ndc_x = uv.x * 2.0 - 1.0;\n" +
  "  float ndc_y = (0.5 - uv.y) * 2.0;\n" +
  "  return vec3(ndc_x * u_proj_info.x * view_z, ndc_y * u_proj_info.y * view_z, -view_z);\n" +
  "}\n" +
  "vec2 gtao_spatial_noise(vec2 pixel_xy, float frame_idx) {\n" +
  "  vec2 p = pixel_xy + vec2(frame_idx * 5.588238, frame_idx * 11.176476);\n" +
  "  float phi = fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715))));\n" +
  "  float jitter = fract(dot(p, vec2(0.38196601, 0.61803399)));\n" +
  "  return vec2(phi, jitter);\n" +
  "}\n" +
  "float gtao_integrate_slice(float h1, float h2, float n_angle) {\n" +
  "  float cos_n = cos(n_angle);\n" +
  "  float sin_n = sin(n_angle);\n" +
  "  float v1 = 0.25 * (-cos(2.0 * h1 - n_angle) + cos_n + 2.0 * h1 * sin_n);\n" +
  "  float v2 = 0.25 * (-cos(2.0 * h2 - n_angle) + cos_n + 2.0 * h2 * sin_n);\n" +
  "  return max(v1 + v2, 0.0);\n" +
  "}\n" +
  "void main() {\n" +
  "  vec2 rt_uv = vec2(v_uv.x, 1.0 - v_uv.y);\n" +
  "  float raw_d = texture(u_ssao_depth, rt_uv).r;\n" +
  "  if (raw_d >= 0.9999) {\n" +
  "    fragColor = vec4(1.0, 1.0, 1.0, 1.0);\n" +
  "    return;\n" +
  "  }\n" +
  "  vec3 view_pos = reconstruct_view_pos(v_uv, raw_d);\n" +
  "  vec3 view_dir = normalize(-view_pos);\n" +
  "  vec3 raw_n = texture(u_ssao_normal, rt_uv).xyz;\n" +
  "  vec3 view_normal = normalize(raw_n + vec3(0.0, 0.0, 1e-6));\n" +
  "  float radius = max(u_ao_params.x, 0.05);\n" +
  "  float bias = max(u_ao_params.y, 0.001);\n" +
  "  float falloff_start = clamp(u_ao_params.z, 0.0, radius * 0.95);\n" +
  "  float intensity = max(u_ao_params.w, 0.01);\n" +
  "  vec2 inv_res = u_inv_resolution.xy;\n" +
  "  vec2 pixel_xy = v_uv / max(inv_res, vec2(1e-6));\n" +
  "  vec2 noise = gtao_spatial_noise(pixel_xy, u_inv_resolution.z);\n" +
  "  float view_z = max(-view_pos.z, 1e-4);\n" +
  "  float screen_radius_px = clamp((radius / max(u_proj_info.y * view_z, 1e-4)) * (0.5 / max(inv_res.y, 1e-6)), 2.0, max(u_inv_resolution.w, 4.0));\n" +
  "  float visibility_acc = 0.0;\n" +
  "  for (int s = 0; s < GTAO_SLICES; s++) {\n" +
  "    float theta = (float(s) + noise.x) * (GTAO_PI / float(GTAO_SLICES));\n" +
  "    vec2 omega = vec2(cos(theta), sin(theta));\n" +
  "    vec3 slice_dir = vec3(omega.x, -omega.y, 0.0);\n" +
  "    vec3 ortho_axis = normalize(cross(slice_dir, view_dir));\n" +
  "    vec3 proj_n = view_normal - ortho_axis * dot(view_normal, ortho_axis);\n" +
  "    float proj_n_len = max(length(proj_n), 1e-5);\n" +
  "    vec3 ortho_dir = slice_dir - view_dir * dot(slice_dir, view_dir);\n" +
  "    float sign_n = dot(proj_n, ortho_dir) >= 0.0 ? 1.0 : -1.0;\n" +
  "    float n_angle = sign_n * acos(clamp(dot(proj_n / proj_n_len, view_dir), -1.0, 1.0));\n" +
  "    float max_cos_pos = -1.0;\n" +
  "    float max_cos_neg = -1.0;\n" +
  "    for (int step_i = 0; step_i < GTAO_STEPS; step_i++) {\n" +
  "      float frac = (float(step_i) + 0.5 + 0.5 * noise.y) / float(GTAO_STEPS);\n" +
  "      vec2 step_uv = omega * (frac * frac * screen_radius_px) * inv_res;\n" +
  "      vec2 uv_pos = clamp(v_uv + step_uv, vec2(0.001), vec2(0.999));\n" +
  "      float d_pos = texture(u_ssao_depth, vec2(uv_pos.x, 1.0 - uv_pos.y)).r;\n" +
  "      vec3 h_vec_pos = reconstruct_view_pos(uv_pos, d_pos) - view_pos;\n" +
  "      float dist_pos = length(h_vec_pos);\n" +
  "      float fall_pos = clamp((radius - dist_pos) / max(radius - falloff_start, 1e-4), 0.0, 1.0);\n" +
  "      float cos_pos = dot(h_vec_pos / max(dist_pos, 1e-5), view_dir) - bias;\n" +
  "      max_cos_pos = max(max_cos_pos, mix(-1.0, cos_pos, fall_pos));\n" +
  "      vec2 uv_neg = clamp(v_uv - step_uv, vec2(0.001), vec2(0.999));\n" +
  "      float d_neg = texture(u_ssao_depth, vec2(uv_neg.x, 1.0 - uv_neg.y)).r;\n" +
  "      vec3 h_vec_neg = reconstruct_view_pos(uv_neg, d_neg) - view_pos;\n" +
  "      float dist_neg = length(h_vec_neg);\n" +
  "      float fall_neg = clamp((radius - dist_neg) / max(radius - falloff_start, 1e-4), 0.0, 1.0);\n" +
  "      float cos_neg = dot(h_vec_neg / max(dist_neg, 1e-5), view_dir) - bias;\n" +
  "      max_cos_neg = max(max_cos_neg, mix(-1.0, cos_neg, fall_neg));\n" +
  "    }\n" +
  "    float h1 = n_angle + max(-acos(clamp(max_cos_neg, -1.0, 1.0)) - n_angle, -GTAO_HALF_PI);\n" +
  "    float h2 = n_angle + min(acos(clamp(max_cos_pos, -1.0, 1.0)) - n_angle, GTAO_HALF_PI);\n" +
  "    visibility_acc += proj_n_len * gtao_integrate_slice(h1, h2, n_angle);\n" +
  "  }\n" +
  "  float ao = pow(clamp(visibility_acc / float(GTAO_SLICES), 0.0, 1.0), intensity);\n" +
  "  fragColor = vec4(ao, ao, ao, 1.0);\n" +
  "}\n"
}

///|
/// Selective Masked Linear HDR Bloom Bright Pass (`SWB6-056`) - WGSL.
/// Restricts halo emission strictly to masked emitters with Karis firefly suppression.
fn emit_wgsl_bloom_masked_bright() -> String {
  "// Jenevelle v6 WGSL Selective Masked Linear HDR Bloom Bright Pass (SWB6-056, group 3, <= 4 textures)\n" +
  "@group(3) @binding(0) var u_hdr_color: texture_2d<f32>;\n" +
  "@group(3) @binding(1) var u_bloom_mask: texture_2d<f32>;\n" +
  "@group(3) @binding(2) var u_hdr_sampler: sampler;\n" +
  "struct BloomParams { threshold: f32, smooth_width: f32, max_lum: f32, mask_gain: f32, src_texel: vec2<f32>, _pad: vec2<f32> };\n" +
  "@group(3) @binding(3) var<uniform> u_bloom: BloomParams;\n" +
  "fn bloom_luma(c: vec3<f32>) -> f32 { return dot(c, vec3<f32>(0.2126, 0.7152, 0.0722)); }\n" +
  "fn karis_masked_sample(uv: vec2<f32>, max_lum: f32, mask_gain: f32) -> vec3<f32> {\n" +
  "  let mask_w = clamp(textureSample(u_bloom_mask, u_hdr_sampler, uv).r * mask_gain, 0.0, 1.0);\n" +
  "  var c = max(textureSample(u_hdr_color, u_hdr_sampler, uv).rgb, vec3<f32>(0.0)) * mask_w;\n" +
  "  let l = bloom_luma(c);\n" +
  "  if (l > max_lum && max_lum > 0.0) { c = c * (max_lum / l); }\n" +
  "  return c;\n" +
  "}\n" +
  "@fragment fn fs_bloom_bright(@location(0) uv: vec2<f32>) -> @location(0) vec4<f32> {\n" +
  "  let h = u_bloom.src_texel * 0.5;\n" +
  "  let s0 = karis_masked_sample(uv + vec2<f32>(-h.x, -h.y), u_bloom.max_lum, u_bloom.mask_gain);\n" +
  "  let s1 = karis_masked_sample(uv + vec2<f32>( h.x, -h.y), u_bloom.max_lum, u_bloom.mask_gain);\n" +
  "  let s2 = karis_masked_sample(uv + vec2<f32>(-h.x,  h.y), u_bloom.max_lum, u_bloom.mask_gain);\n" +
  "  let s3 = karis_masked_sample(uv + vec2<f32>( h.x,  h.y), u_bloom.max_lum, u_bloom.mask_gain);\n" +
  "  let w0 = 1.0 / (1.0 + bloom_luma(s0));\n" +
  "  let w1 = 1.0 / (1.0 + bloom_luma(s1));\n" +
  "  let w2 = 1.0 / (1.0 + bloom_luma(s2));\n" +
  "  let w3 = 1.0 / (1.0 + bloom_luma(s3));\n" +
  "  let c = (s0 * w0 + s1 * w1 + s2 * w2 + s3 * w3) / max(w0 + w1 + w2 + w3, 1e-5);\n" +
  "  let lum = bloom_luma(c);\n" +
  "  let knee = max(u_bloom.smooth_width, 0.001);\n" +
  "  let w = smoothstep(u_bloom.threshold, u_bloom.threshold + knee, lum);\n" +
  "  return vec4<f32>(c * w, 1.0);\n" +
  "}\n"
}

///|
/// Selective Masked Linear HDR Bloom Bright Pass (`SWB6-056`) - GLSL ES 3.00.
fn emit_glsl_bloom_masked_bright() -> String {
  "#version 300 es\n" +
  "precision highp float;\n" +
  "// Jenevelle v6 GLSL ES 3.00 Selective Masked Linear HDR Bloom Bright Pass (SWB6-056, single RT V-flip)\n" +
  "uniform sampler2D u_hdr_color;\n" +
  "uniform sampler2D u_bloom_mask;\n" +
  "uniform vec2 u_src_texel;\n" +
  "uniform vec4 u_bloom_params;\n" +
  "in vec2 v_uv;\n" +
  "out vec4 fragColor;\n" +
  "float bloom_luma(vec3 c) { return dot(c, vec3(0.2126, 0.7152, 0.0722)); }\n" +
  "vec3 karis_masked_sample(vec2 uv, float max_lum, float mask_gain) {\n" +
  "  float mask_w = clamp(texture(u_bloom_mask, uv).r * mask_gain, 0.0, 1.0);\n" +
  "  vec3 c = max(texture(u_hdr_color, uv).rgb, vec3(0.0)) * mask_w;\n" +
  "  float l = bloom_luma(c);\n" +
  "  if (l > max_lum && max_lum > 0.0) { c *= (max_lum / l); }\n" +
  "  return c;\n" +
  "}\n" +
  "void main() {\n" +
  "  vec2 rt_uv = vec2(v_uv.x, 1.0 - v_uv.y);\n" +
  "  vec2 h = u_src_texel * 0.5;\n" +
  "  float max_lum = u_bloom_params.z;\n" +
  "  float mask_gain = max(u_bloom_params.w, 1.0);\n" +
  "  vec3 s0 = karis_masked_sample(rt_uv + vec2(-h.x, -h.y), max_lum, mask_gain);\n" +
  "  vec3 s1 = karis_masked_sample(rt_uv + vec2( h.x, -h.y), max_lum, mask_gain);\n" +
  "  vec3 s2 = karis_masked_sample(rt_uv + vec2(-h.x,  h.y), max_lum, mask_gain);\n" +
  "  vec3 s3 = karis_masked_sample(rt_uv + vec2( h.x,  h.y), max_lum, mask_gain);\n" +
  "  float w0 = 1.0 / (1.0 + bloom_luma(s0));\n" +
  "  float w1 = 1.0 / (1.0 + bloom_luma(s1));\n" +
  "  float w2 = 1.0 / (1.0 + bloom_luma(s2));\n" +
  "  float w3 = 1.0 / (1.0 + bloom_luma(s3));\n" +
  "  vec3 c = (s0 * w0 + s1 * w1 + s2 * w2 + s3 * w3) / max(w0 + w1 + w2 + w3, 1e-5);\n" +
  "  float lum = bloom_luma(c);\n" +
  "  float knee = max(u_bloom_params.y, 0.001);\n" +
  "  float w = smoothstep(u_bloom_params.x, u_bloom_params.x + knee, lum);\n" +
  "  fragColor = vec4(c * w, 1.0);\n" +
  "}\n"
}

///|
/// Progressive 13-tap Bloom Downsample (`SWB6-056`) - WGSL.
fn emit_wgsl_bloom_downsample() -> String {
  "// Jenevelle v6 WGSL 13-Tap Progressive HDR Bloom Downsample (SWB6-056)\n" +
  "@group(3) @binding(0) var u_src: texture_2d<f32>;\n" +
  "@group(3) @binding(1) var u_sampler: sampler;\n" +
  "struct DownsampleParams { src_texel: vec2<f32>, _pad: vec2<f32> };\n" +
  "@group(3) @binding(2) var<uniform> u_down: DownsampleParams;\n" +
  "@fragment fn fs_bloom_downsample(@location(0) uv: vec2<f32>) -> @location(0) vec4<f32> {\n" +
  "  let d = u_down.src_texel;\n" +
  "  let a = textureSample(u_src, u_sampler, uv + vec2<f32>(-2.0 * d.x,  2.0 * d.y)).rgb;\n" +
  "  let b = textureSample(u_src, u_sampler, uv + vec2<f32>( 0.0,        2.0 * d.y)).rgb;\n" +
  "  let c = textureSample(u_src, u_sampler, uv + vec2<f32>( 2.0 * d.x,  2.0 * d.y)).rgb;\n" +
  "  let d0 = textureSample(u_src, u_sampler, uv + vec2<f32>(-2.0 * d.x, 0.0)).rgb;\n" +
  "  let e = textureSample(u_src, u_sampler, uv).rgb;\n" +
  "  let f = textureSample(u_src, u_sampler, uv + vec2<f32>( 2.0 * d.x,  0.0)).rgb;\n" +
  "  let g = textureSample(u_src, u_sampler, uv + vec2<f32>(-2.0 * d.x, -2.0 * d.y)).rgb;\n" +
  "  let h = textureSample(u_src, u_sampler, uv + vec2<f32>( 0.0,       -2.0 * d.y)).rgb;\n" +
  "  let i = textureSample(u_src, u_sampler, uv + vec2<f32>( 2.0 * d.x, -2.0 * d.y)).rgb;\n" +
  "  let j = textureSample(u_src, u_sampler, uv + vec2<f32>(-d.x,  d.y)).rgb;\n" +
  "  let k = textureSample(u_src, u_sampler, uv + vec2<f32>( d.x,  d.y)).rgb;\n" +
  "  let l = textureSample(u_src, u_sampler, uv + vec2<f32>(-d.x, -d.y)).rgb;\n" +
  "  let m = textureSample(u_src, u_sampler, uv + vec2<f32>( d.x, -d.y)).rgb;\n" +
  "  let out_rgb = e * 0.125 + (a + c + g + i) * 0.03125 + (b + d0 + f + h) * 0.0625 + (j + k + l + m) * 0.125;\n" +
  "  return vec4<f32>(max(out_rgb, vec3<f32>(0.0)), 1.0);\n" +
  "}\n"
}

///|
/// Progressive 13-tap Bloom Downsample (`SWB6-056`) - GLSL ES 3.00.
fn emit_glsl_bloom_downsample() -> String {
  "#version 300 es\n" +
  "precision highp float;\n" +
  "// Jenevelle v6 GLSL ES 3.00 13-Tap Progressive HDR Bloom Downsample (SWB6-056, single RT V-flip)\n" +
  "uniform sampler2D u_src;\n" +
  "uniform vec2 u_src_texel;\n" +
  "in vec2 v_uv;\n" +
  "out vec4 fragColor;\n" +
  "void main() {\n" +
  "  vec2 rt_uv = vec2(v_uv.x, 1.0 - v_uv.y);\n" +
  "  vec2 d = u_src_texel;\n" +
  "  vec3 a = texture(u_src, rt_uv + vec2(-2.0 * d.x,  2.0 * d.y)).rgb;\n" +
  "  vec3 b = texture(u_src, rt_uv + vec2( 0.0,        2.0 * d.y)).rgb;\n" +
  "  vec3 c = texture(u_src, rt_uv + vec2( 2.0 * d.x,  2.0 * d.y)).rgb;\n" +
  "  vec3 d0 = texture(u_src, rt_uv + vec2(-2.0 * d.x, 0.0)).rgb;\n" +
  "  vec3 e = texture(u_src, rt_uv).rgb;\n" +
  "  vec3 f = texture(u_src, rt_uv + vec2( 2.0 * d.x,  0.0)).rgb;\n" +
  "  vec3 g = texture(u_src, rt_uv + vec2(-2.0 * d.x, -2.0 * d.y)).rgb;\n" +
  "  vec3 h = texture(u_src, rt_uv + vec2( 0.0,       -2.0 * d.y)).rgb;\n" +
  "  vec3 i = texture(u_src, rt_uv + vec2( 2.0 * d.x, -2.0 * d.y)).rgb;\n" +
  "  vec3 j = texture(u_src, rt_uv + vec2(-d.x,  d.y)).rgb;\n" +
  "  vec3 k = texture(u_src, rt_uv + vec2( d.x,  d.y)).rgb;\n" +
  "  vec3 l = texture(u_src, rt_uv + vec2(-d.x, -d.y)).rgb;\n" +
  "  vec3 m = texture(u_src, rt_uv + vec2( d.x, -d.y)).rgb;\n" +
  "  vec3 out_rgb = e * 0.125 + (a + c + g + i) * 0.03125 + (b + d0 + f + h) * 0.0625 + (j + k + l + m) * 0.125;\n" +
  "  fragColor = vec4(max(out_rgb, vec3(0.0)), 1.0);\n" +
  "}\n"
}

///|
/// Separable 9-tap Gaussian Bloom Blur - WGSL.
fn emit_wgsl_bloom_blur() -> String {
  "// Jenevelle v6 WGSL Separable Bloom Blur (horizontal_then_vertical)\n" +
  "@group(3) @binding(0) var u_src: texture_2d<f32>;\n" +
  "@group(3) @binding(1) var u_sampler: sampler;\n" +
  "struct BlurParams { texel_step: vec2<f32>, _pad: vec2<f32> };\n" +
  "@group(3) @binding(2) var<uniform> u_blur: BlurParams;\n" +
  "@fragment fn fs_bloom_blur(@location(0) uv: vec2<f32>) -> @location(0) vec4<f32> {\n" +
  "  let weights = array<f32, 5>(0.2270270270, 0.1945945946, 0.1216216216, 0.0540540541, 0.0162162162);\n" +
  "  let c = textureSampleLevel(u_src, u_sampler, uv, 0.0);\n" +
  "  var acc = c.rgb * weights[0];\n" +
  "  for (var k = 1; k < 5; k = k + 1) {\n" +
  "    let off = u_blur.texel_step * f32(k);\n" +
  "    acc = acc + (textureSampleLevel(u_src, u_sampler, uv + off, 0.0).rgb + textureSampleLevel(u_src, u_sampler, uv - off, 0.0).rgb) * weights[k];\n" +
  "  }\n" +
  "  return vec4<f32>(acc, c.a);\n" +
  "}\n"
}

///|
/// Separable 9-tap Gaussian Bloom Blur - GLSL ES 3.00.
fn emit_glsl_bloom_blur() -> String {
  "#version 300 es\n" +
  "precision highp float;\n" +
  "// Jenevelle v6 GLSL ES 3.00 Separable Bloom Blur (horizontal_then_vertical, single RT V-flip)\n" +
  "uniform sampler2D u_src;\n" +
  "uniform vec2 u_texel_step;\n" +
  "in vec2 v_uv;\n" +
  "out vec4 fragColor;\n" +
  "void main() {\n" +
  "  const float weights[5] = float[5](0.2270270270, 0.1945945946, 0.1216216216, 0.0540540541, 0.0162162162);\n" +
  "  vec2 rt_uv = vec2(v_uv.x, 1.0 - v_uv.y);\n" +
  "  vec4 c = texture(u_src, rt_uv);\n" +
  "  vec3 acc = c.rgb * weights[0];\n" +
  "  for (int k = 1; k < 5; k++) {\n" +
  "    vec2 off = u_texel_step * float(k);\n" +
  "    acc += (texture(u_src, rt_uv + off).rgb + texture(u_src, rt_uv - off).rgb) * weights[k];\n" +
  "  }\n" +
  "  fragColor = vec4(acc, c.a);\n" +
  "}\n"
}

///|
/// 9-tap 3x3 Tent Filter Bloom Upsample (`SWB6-056`) - WGSL.
fn emit_wgsl_bloom_upsample() -> String {
  "// Jenevelle v6 WGSL 9-Tap Tent HDR Bloom Upsample (SWB6-056)\n" +
  "@group(3) @binding(0) var u_src: texture_2d<f32>;\n" +
  "@group(3) @binding(1) var u_sampler: sampler;\n" +
  "struct UpsampleParams { src_texel: vec2<f32>, weight: f32, _pad: f32 };\n" +
  "@group(3) @binding(2) var<uniform> u_up: UpsampleParams;\n" +
  "@fragment fn fs_bloom_upsample(@location(0) uv: vec2<f32>) -> @location(0) vec4<f32> {\n" +
  "  let d = u_up.src_texel;\n" +
  "  var acc = textureSample(u_src, u_sampler, uv + vec2<f32>(-d.x, -d.y)).rgb * 1.0;\n" +
  "  acc = acc + textureSample(u_src, u_sampler, uv + vec2<f32>( 0.0, -d.y)).rgb * 2.0;\n" +
  "  acc = acc + textureSample(u_src, u_sampler, uv + vec2<f32>( d.x, -d.y)).rgb * 1.0;\n" +
  "  acc = acc + textureSample(u_src, u_sampler, uv + vec2<f32>(-d.x,  0.0)).rgb * 2.0;\n" +
  "  acc = acc + textureSample(u_src, u_sampler, uv).rgb * 4.0;\n" +
  "  acc = acc + textureSample(u_src, u_sampler, uv + vec2<f32>( d.x,  0.0)).rgb * 2.0;\n" +
  "  acc = acc + textureSample(u_src, u_sampler, uv + vec2<f32>(-d.x,  d.y)).rgb * 1.0;\n" +
  "  acc = acc + textureSample(u_src, u_sampler, uv + vec2<f32>( 0.0,  d.y)).rgb * 2.0;\n" +
  "  acc = acc + textureSample(u_src, u_sampler, uv + vec2<f32>( d.x,  d.y)).rgb * 1.0;\n" +
  "  return vec4<f32>(acc * (u_up.weight / 16.0), 1.0);\n" +
  "}\n"
}

///|
/// 9-tap 3x3 Tent Filter Bloom Upsample (`SWB6-056`) - GLSL ES 3.00.
fn emit_glsl_bloom_upsample() -> String {
  "#version 300 es\n" +
  "precision highp float;\n" +
  "// Jenevelle v6 GLSL ES 3.00 9-Tap Tent HDR Bloom Upsample (SWB6-056, single RT V-flip)\n" +
  "uniform sampler2D u_src;\n" +
  "uniform vec2 u_src_texel;\n" +
  "uniform float u_weight;\n" +
  "in vec2 v_uv;\n" +
  "out vec4 fragColor;\n" +
  "void main() {\n" +
  "  vec2 rt_uv = vec2(v_uv.x, 1.0 - v_uv.y);\n" +
  "  vec2 d = u_src_texel;\n" +
  "  vec3 acc = vec3(0.0);\n" +
  "  acc += texture(u_src, rt_uv + vec2(-d.x, -d.y)).rgb * 1.0;\n" +
  "  acc += texture(u_src, rt_uv + vec2( 0.0, -d.y)).rgb * 2.0;\n" +
  "  acc += texture(u_src, rt_uv + vec2( d.x, -d.y)).rgb * 1.0;\n" +
  "  acc += texture(u_src, rt_uv + vec2(-d.x,  0.0)).rgb * 2.0;\n" +
  "  acc += texture(u_src, rt_uv).rgb * 4.0;\n" +
  "  acc += texture(u_src, rt_uv + vec2( d.x,  0.0)).rgb * 2.0;\n" +
  "  acc += texture(u_src, rt_uv + vec2(-d.x,  d.y)).rgb * 1.0;\n" +
  "  acc += texture(u_src, rt_uv + vec2( 0.0,  d.y)).rgb * 2.0;\n" +
  "  acc += texture(u_src, rt_uv + vec2( d.x,  d.y)).rgb * 1.0;\n" +
  "  fragColor = vec4(acc * (u_weight / 16.0), 1.0);\n" +
  "}\n"
}

///|
/// SMAA Pass 1: Luma + Color Edge Detection (`SWB6-057`) - WGSL.
fn emit_wgsl_smaa_edge_detect() -> String {
  "// Jenevelle v6 WGSL SMAA Pass 1: Luma/Color Edge Detection (SWB6-057)\n" +
  "@group(3) @binding(0) var u_color: texture_2d<f32>;\n" +
  "@group(3) @binding(1) var u_sampler: sampler;\n" +
  "struct SmaaEdgeParams { inv_resolution: vec2<f32>, threshold: f32, local_contrast_factor: f32 };\n" +
  "@group(3) @binding(2) var<uniform> u_smaa: SmaaEdgeParams;\n" +
  "fn smaa_delta(a: vec3<f32>, b: vec3<f32>) -> f32 {\n" +
  "  let diff = abs(a - b);\n" +
  "  let color_d = max(diff.r, max(diff.g, diff.b));\n" +
  "  let luma_d = abs(dot(a, vec3<f32>(0.2126, 0.7152, 0.0722)) - dot(b, vec3<f32>(0.2126, 0.7152, 0.0722)));\n" +
  "  return max(color_d, luma_d);\n" +
  "}\n" +
  "@fragment fn fs_smaa_edge(@location(0) uv: vec2<f32>) -> @location(0) vec4<f32> {\n" +
  "  let px = u_smaa.inv_resolution;\n" +
  "  let c = textureSample(u_color, u_sampler, uv).rgb;\n" +
  "  let c_left = textureSample(u_color, u_sampler, uv + vec2<f32>(-px.x, 0.0)).rgb;\n" +
  "  let c_top = textureSample(u_color, u_sampler, uv + vec2<f32>(0.0, -px.y)).rgb;\n" +
  "  let c_right = textureSample(u_color, u_sampler, uv + vec2<f32>(px.x, 0.0)).rgb;\n" +
  "  let c_bottom = textureSample(u_color, u_sampler, uv + vec2<f32>(0.0, px.y)).rgb;\n" +
  "  let c_left2 = textureSample(u_color, u_sampler, uv + vec2<f32>(-2.0 * px.x, 0.0)).rgb;\n" +
  "  let c_top2 = textureSample(u_color, u_sampler, uv + vec2<f32>(0.0, -2.0 * px.y)).rgb;\n" +
  "  let d_left = smaa_delta(c, c_left);\n" +
  "  let d_top = smaa_delta(c, c_top);\n" +
  "  let d_right = smaa_delta(c, c_right);\n" +
  "  let d_bottom = smaa_delta(c, c_bottom);\n" +
  "  let d_left2 = smaa_delta(c_left, c_left2);\n" +
  "  let d_top2 = smaa_delta(c_top, c_top2);\n" +
  "  let max_d = max(max(max(d_left, d_top), max(d_right, d_bottom)), max(d_left2, d_top2));\n" +
  "  let th = max(u_smaa.threshold, 0.05);\n" +
  "  let adapt = max_d / max(u_smaa.local_contrast_factor, 1.5);\n" +
  "  let edge_h = select(0.0, 1.0, d_left >= th && d_left >= adapt);\n" +
  "  let edge_v = select(0.0, 1.0, d_top >= th && d_top >= adapt);\n" +
  "  return vec4<f32>(edge_h, edge_v, 0.0, 1.0);\n" +
  "}\n"
}

///|
/// SMAA Pass 1: Luma + Color Edge Detection (`SWB6-057`) - GLSL ES 3.00.
fn emit_glsl_smaa_edge_detect() -> String {
  "#version 300 es\n" +
  "precision highp float;\n" +
  "// Jenevelle v6 GLSL ES 3.00 SMAA Pass 1: Luma/Color Edge Detection (SWB6-057, single RT V-flip)\n" +
  "uniform sampler2D u_color;\n" +
  "uniform vec4 u_smaa_params;\n" +
  "in vec2 v_uv;\n" +
  "out vec4 fragColor;\n" +
  "float smaa_delta(vec3 a, vec3 b) {\n" +
  "  vec3 diff = abs(a - b);\n" +
  "  float color_d = max(diff.r, max(diff.g, diff.b));\n" +
  "  float luma_d = abs(dot(a, vec3(0.2126, 0.7152, 0.0722)) - dot(b, vec3(0.2126, 0.7152, 0.0722)));\n" +
  "  return max(color_d, luma_d);\n" +
  "}\n" +
  "void main() {\n" +
  "  vec2 rt_uv = vec2(v_uv.x, 1.0 - v_uv.y);\n" +
  "  vec2 px = u_smaa_params.xy;\n" +
  "  vec3 c = texture(u_color, rt_uv).rgb;\n" +
  "  vec3 c_left = texture(u_color, rt_uv + vec2(-px.x, 0.0)).rgb;\n" +
  "  vec3 c_top = texture(u_color, rt_uv + vec2(0.0, px.y)).rgb;\n" +
  "  vec3 c_right = texture(u_color, rt_uv + vec2(px.x, 0.0)).rgb;\n" +
  "  vec3 c_bottom = texture(u_color, rt_uv + vec2(0.0, -px.y)).rgb;\n" +
  "  vec3 c_left2 = texture(u_color, rt_uv + vec2(-2.0 * px.x, 0.0)).rgb;\n" +
  "  vec3 c_top2 = texture(u_color, rt_uv + vec2(0.0, 2.0 * px.y)).rgb;\n" +
  "  float d_left = smaa_delta(c, c_left);\n" +
  "  float d_top = smaa_delta(c, c_top);\n" +
  "  float d_right = smaa_delta(c, c_right);\n" +
  "  float d_bottom = smaa_delta(c, c_bottom);\n" +
  "  float d_left2 = smaa_delta(c_left, c_left2);\n" +
  "  float d_top2 = smaa_delta(c_top, c_top2);\n" +
  "  float max_d = max(max(max(d_left, d_top), max(d_right, d_bottom)), max(d_left2, d_top2));\n" +
  "  float th = max(u_smaa_params.z, 0.05);\n" +
  "  float adapt = max_d / max(u_smaa_params.w, 1.5);\n" +
  "  float edge_h = (d_left >= th && d_left >= adapt) ? 1.0 : 0.0;\n" +
  "  float edge_v = (d_top >= th && d_top >= adapt) ? 1.0 : 0.0;\n" +
  "  fragColor = vec4(edge_h, edge_v, 0.0, 1.0);\n" +
  "}\n"
}

///|
/// SMAA Pass 2: Area/Search Texture Weight Lookup (`SWB6-057`) - WGSL.
fn emit_wgsl_smaa_blend_weights() -> String {
  "// Jenevelle v6 WGSL SMAA Pass 2: Area & Search Weight Lookup (SWB6-057, 3 textures <= 4)\n" +
  "@group(3) @binding(0) var u_edges: texture_2d<f32>;\n" +
  "@group(3) @binding(1) var u_area_tex: texture_2d<f32>;\n" +
  "@group(3) @binding(2) var u_search_tex: texture_2d<f32>;\n" +
  "@group(3) @binding(3) var u_sampler: sampler;\n" +
  "struct SmaaWeightParams { inv_resolution: vec2<f32>, max_search_steps: f32, area_max_dist: f32 };\n" +
  "@group(3) @binding(4) var<uniform> u_w: SmaaWeightParams;\n" +
  "fn smaa_search_length(e: vec2<f32>, bias: f32) -> f32 {\n" +
  "  let scale = vec2<f32>(0.5, -1.0);\n" +
  "  let off = vec2<f32>(bias, 1.0);\n" +
  "  let coord = (scale * e + off) * vec2<f32>(64.0 / 66.0, 16.0 / 33.0) + vec2<f32>(0.5 / 66.0, 0.5 / 33.0);\n" +
  "  return 255.0 * textureSampleLevel(u_search_tex, u_sampler, clamp(coord, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).r;\n" +
  "}\n" +
  "fn smaa_area(dist: vec2<f32>, e1: f32, e2: f32) -> vec2<f32> {\n" +
  "  let max_dist = max(u_w.area_max_dist, 16.0);\n" +
  "  let texcoord = vec2<f32>(max_dist, max_dist) * round(4.0 * vec2<f32>(e1, e2)) + dist;\n" +
  "  let uv = (texcoord + vec2<f32>(0.5)) / vec2<f32>(160.0, 560.0);\n" +
  "  return textureSampleLevel(u_area_tex, u_sampler, clamp(uv, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rg;\n" +
  "}\n" +
  "fn search_x_span(start_uv: vec2<f32>, dir: f32, max_steps: i32) -> f32 {\n" +
  "  var p = start_uv;\n" +
  "  var steps: f32 = 0.0;\n" +
  "  for (var i: i32 = 0; i < 16; i = i + 1) {\n" +
  "    if (i >= max_steps) { break; }\n" +
  "    let e = textureSampleLevel(u_edges, u_sampler, p, 0.0).rg;\n" +
  "    if (e.g < 0.8281 || e.r > 0.0) {\n" +
  "      return steps + smaa_search_length(e, select(0.5, 0.0, dir < 0.0));\n" +
  "    }\n" +
  "    p.x = p.x + dir * 2.0 * u_w.inv_resolution.x;\n" +
  "    steps = steps + 2.0;\n" +
  "  }\n" +
  "  return steps;\n" +
  "}\n" +
  "fn search_y_span(start_uv: vec2<f32>, dir: f32, max_steps: i32) -> f32 {\n" +
  "  var p = start_uv;\n" +
  "  var steps: f32 = 0.0;\n" +
  "  for (var i: i32 = 0; i < 16; i = i + 1) {\n" +
  "    if (i >= max_steps) { break; }\n" +
  "    let e = textureSampleLevel(u_edges, u_sampler, p, 0.0).rg;\n" +
  "    if (e.r < 0.8281 || e.g > 0.0) {\n" +
  "      return steps + smaa_search_length(e.gr, select(0.5, 0.0, dir < 0.0));\n" +
  "    }\n" +
  "    p.y = p.y + dir * 2.0 * u_w.inv_resolution.y;\n" +
  "    steps = steps + 2.0;\n" +
  "  }\n" +
  "  return steps;\n" +
  "}\n" +
  "@fragment fn fs_smaa_weights(@location(0) uv: vec2<f32>) -> @location(0) vec4<f32> {\n" +
  "  let px = u_w.inv_resolution;\n" +
  "  let e = textureSampleLevel(u_edges, u_sampler, uv, 0.0).rg;\n" +
  "  let max_steps = i32(clamp(u_w.max_search_steps, 4.0, 16.0));\n" +
  "  var weights = vec4<f32>(0.0);\n" +
  "  if (e.g > 0.0) {\n" +
  "    let d_l = search_x_span(uv + vec2<f32>(-px.x, 0.0), -1.0, max_steps);\n" +
  "    let d_r = search_x_span(uv + vec2<f32>(px.x, 0.0), 1.0, max_steps);\n" +
  "    let e1 = textureSampleLevel(u_edges, u_sampler, uv + vec2<f32>(-d_l * px.x, -0.25 * px.y), 0.0).r;\n" +
  "    let e2 = textureSampleLevel(u_edges, u_sampler, uv + vec2<f32>((d_r + 1.0) * px.x, -0.25 * px.y), 0.0).r;\n" +
  "    let area_rg = smaa_area(sqrt(vec2<f32>(d_l, d_r)), e1, e2);\n" +
  "    weights.r = area_rg.r;\n" +
  "    weights.g = area_rg.g;\n" +
  "  }\n" +
  "  if (e.r > 0.0) {\n" +
  "    let d_u = search_y_span(uv + vec2<f32>(0.0, -px.y), -1.0, max_steps);\n" +
  "    let d_d = search_y_span(uv + vec2<f32>(0.0, px.y), 1.0, max_steps);\n" +
  "    let e1 = textureSampleLevel(u_edges, u_sampler, uv + vec2<f32>(-0.25 * px.x, -d_u * px.y), 0.0).g;\n" +
  "    let e2 = textureSampleLevel(u_edges, u_sampler, uv + vec2<f32>(-0.25 * px.x, (d_d + 1.0) * px.y), 0.0).g;\n" +
  "    let area_ba = smaa_area(sqrt(vec2<f32>(d_u, d_d)), e1, e2);\n" +
  "    weights.b = area_ba.r;\n" +
  "    weights.a = area_ba.g;\n" +
  "  }\n" +
  "  return weights;\n" +
  "}\n"
}

///|
/// SMAA Pass 2: Area/Search Texture Weight Lookup (`SWB6-057`) - GLSL ES 3.00.
fn emit_glsl_smaa_blend_weights() -> String {
  "#version 300 es\n" +
  "precision highp float;\n" +
  "// Jenevelle v6 GLSL ES 3.00 SMAA Pass 2: Area & Search Weight Lookup (SWB6-057, single RT V-flip)\n" +
  "uniform sampler2D u_edges;\n" +
  "uniform sampler2D u_area_tex;\n" +
  "uniform sampler2D u_search_tex;\n" +
  "uniform vec4 u_smaa_weight_params;\n" +
  "in vec2 v_uv;\n" +
  "out vec4 fragColor;\n" +
  "float smaa_search_length(vec2 e, float bias) {\n" +
  "  vec2 coord = (vec2(0.5, -1.0) * e + vec2(bias, 1.0)) * vec2(64.0 / 66.0, 16.0 / 33.0) + vec2(0.5 / 66.0, 0.5 / 33.0);\n" +
  "  return 255.0 * texture(u_search_tex, clamp(coord, vec2(0.0), vec2(1.0))).r;\n" +
  "}\n" +
  "vec2 smaa_area(vec2 dist, float e1, float e2) {\n" +
  "  float max_dist = max(u_smaa_weight_params.w, 16.0);\n" +
  "  vec2 texcoord = vec2(max_dist) * floor(4.0 * vec2(e1, e2) + 0.5) + dist;\n" +
  "  vec2 uv = (texcoord + vec2(0.5)) / vec2(160.0, 560.0);\n" +
  "  return texture(u_area_tex, clamp(uv, vec2(0.0), vec2(1.0))).rg;\n" +
  "}\n" +
  "float search_x_span(vec2 start_uv, float dir, int max_steps) {\n" +
  "  vec2 p = start_uv;\n" +
  "  float steps = 0.0;\n" +
  "  for (int i = 0; i < 16; i++) {\n" +
  "    if (i >= max_steps) break;\n" +
  "    vec2 e = texture(u_edges, p).rg;\n" +
  "    if (e.g < 0.8281 || e.r > 0.0) {\n" +
  "      return steps + smaa_search_length(e, dir < 0.0 ? 0.0 : 0.5);\n" +
  "    }\n" +
  "    p.x += dir * 2.0 * u_smaa_weight_params.x;\n" +
  "    steps += 2.0;\n" +
  "  }\n" +
  "  return steps;\n" +
  "}\n" +
  "float search_y_span(vec2 start_uv, float dir, int max_steps) {\n" +
  "  vec2 p = start_uv;\n" +
  "  float steps = 0.0;\n" +
  "  for (int i = 0; i < 16; i++) {\n" +
  "    if (i >= max_steps) break;\n" +
  "    vec2 e = texture(u_edges, p).rg;\n" +
  "    if (e.r < 0.8281 || e.g > 0.0) {\n" +
  "      return steps + smaa_search_length(e.gr, dir < 0.0 ? 0.0 : 0.5);\n" +
  "    }\n" +
  "    p.y += dir * 2.0 * u_smaa_weight_params.y;\n" +
  "    steps += 2.0;\n" +
  "  }\n" +
  "  return steps;\n" +
  "}\n" +
  "void main() {\n" +
  "  vec2 rt_uv = vec2(v_uv.x, 1.0 - v_uv.y);\n" +
  "  vec2 px = u_smaa_weight_params.xy;\n" +
  "  vec2 e = texture(u_edges, rt_uv).rg;\n" +
  "  int max_steps = int(clamp(u_smaa_weight_params.z, 4.0, 16.0));\n" +
  "  vec4 weights = vec4(0.0);\n" +
  "  if (e.g > 0.0) {\n" +
  "    float d_l = search_x_span(rt_uv + vec2(-px.x, 0.0), -1.0, max_steps);\n" +
  "    float d_r = search_x_span(rt_uv + vec2(px.x, 0.0), 1.0, max_steps);\n" +
  "    float e1 = texture(u_edges, rt_uv + vec2(-d_l * px.x, 0.25 * px.y)).r;\n" +
  "    float e2 = texture(u_edges, rt_uv + vec2((d_r + 1.0) * px.x, 0.25 * px.y)).r;\n" +
  "    weights.rg = smaa_area(sqrt(vec2(d_l, d_r)), e1, e2);\n" +
  "  }\n" +
  "  if (e.r > 0.0) {\n" +
  "    float d_u = search_y_span(rt_uv + vec2(0.0, px.y), 1.0, max_steps);\n" +
  "    float d_d = search_y_span(rt_uv + vec2(0.0, -px.y), -1.0, max_steps);\n" +
  "    float e1 = texture(u_edges, rt_uv + vec2(-0.25 * px.x, d_u * px.y)).g;\n" +
  "    float e2 = texture(u_edges, rt_uv + vec2(-0.25 * px.x, -(d_d + 1.0) * px.y)).g;\n" +
  "    weights.ba = smaa_area(sqrt(vec2(d_u, d_d)), e1, e2);\n" +
  "  }\n" +
  "  fragColor = weights;\n" +
  "}\n"
}

///|
/// SMAA Pass 3: Neighborhood Blending (`SWB6-057`) - WGSL.
fn emit_wgsl_smaa_neighborhood_blend() -> String {
  "// Jenevelle v6 WGSL SMAA Pass 3: Neighborhood Blend (SWB6-057)\n" +
  "@group(3) @binding(0) var u_color: texture_2d<f32>;\n" +
  "@group(3) @binding(1) var u_blend_weights: texture_2d<f32>;\n" +
  "@group(3) @binding(2) var u_sampler: sampler;\n" +
  "struct SmaaBlendParams { inv_resolution: vec2<f32>, _pad: vec2<f32> };\n" +
  "@group(3) @binding(3) var<uniform> u_blend: SmaaBlendParams;\n" +
  "@fragment fn fs_smaa_blend(@location(0) uv: vec2<f32>) -> @location(0) vec4<f32> {\n" +
  "  let px = u_blend.inv_resolution;\n" +
  "  let w_right = textureSampleLevel(u_blend_weights, u_sampler, uv + vec2<f32>(px.x, 0.0), 0.0).a;\n" +
  "  let w_bottom = textureSampleLevel(u_blend_weights, u_sampler, uv + vec2<f32>(0.0, px.y), 0.0).g;\n" +
  "  let w_center = textureSampleLevel(u_blend_weights, u_sampler, uv, 0.0).xz;\n" +
  "  let a = vec4<f32>(w_right, w_bottom, w_center.x, w_center.y);\n" +
  "  if (dot(a, vec4<f32>(1.0)) < 1e-5) {\n" +
  "    return textureSampleLevel(u_color, u_sampler, uv, 0.0);\n" +
  "  }\n" +
  "  let horiz = max(a.x, a.z) > max(a.y, a.w);\n" +
  "  let blending_offset = select(vec2<f32>(0.0, a.y), vec2<f32>(a.x, 0.0), horiz);\n" +
  "  let blending_offset_neg = select(vec2<f32>(0.0, a.w), vec2<f32>(a.z, 0.0), horiz);\n" +
  "  var bw = select(vec2<f32>(a.y, a.w), vec2<f32>(a.x, a.z), horiz);\n" +
  "  bw = bw / max(bw.x + bw.y, 1e-5);\n" +
  "  let c_pos = textureSampleLevel(u_color, u_sampler, uv + blending_offset * px, 0.0);\n" +
  "  let c_neg = textureSampleLevel(u_color, u_sampler, uv - blending_offset_neg * px, 0.0);\n" +
  "  return c_pos * bw.x + c_neg * bw.y;\n" +
  "}\n"
}

///|
/// SMAA Pass 3: Neighborhood Blending (`SWB6-057`) - GLSL ES 3.00.
fn emit_glsl_smaa_neighborhood_blend() -> String {
  "#version 300 es\n" +
  "precision highp float;\n" +
  "// Jenevelle v6 GLSL ES 3.00 SMAA Pass 3: Neighborhood Blend (SWB6-057, single RT V-flip)\n" +
  "uniform sampler2D u_color;\n" +
  "uniform sampler2D u_blend_weights;\n" +
  "uniform vec2 u_inv_resolution;\n" +
  "in vec2 v_uv;\n" +
  "out vec4 fragColor;\n" +
  "void main() {\n" +
  "  vec2 rt_uv = vec2(v_uv.x, 1.0 - v_uv.y);\n" +
  "  vec2 px = u_inv_resolution;\n" +
  "  float w_right = texture(u_blend_weights, rt_uv + vec2(px.x, 0.0)).a;\n" +
  "  float w_bottom = texture(u_blend_weights, rt_uv + vec2(0.0, -px.y)).g;\n" +
  "  vec2 w_center = texture(u_blend_weights, rt_uv).xz;\n" +
  "  vec4 a = vec4(w_right, w_bottom, w_center.x, w_center.y);\n" +
  "  if (dot(a, vec4(1.0)) < 1e-5) {\n" +
  "    fragColor = texture(u_color, rt_uv);\n" +
  "    return;\n" +
  "  }\n" +
  "  bool horiz = max(a.x, a.z) > max(a.y, a.w);\n" +
  "  vec2 off_pos = horiz ? vec2(a.x, 0.0) : vec2(0.0, -a.y);\n" +
  "  vec2 off_neg = horiz ? vec2(a.z, 0.0) : vec2(0.0, -a.w);\n" +
  "  vec2 bw = horiz ? vec2(a.x, a.z) : vec2(a.y, a.w);\n" +
  "  bw /= max(bw.x + bw.y, 1e-5);\n" +
  "  vec4 c_pos = texture(u_color, rt_uv + off_pos * px);\n" +
  "  vec4 c_neg = texture(u_color, rt_uv - off_neg * px);\n" +
  "  fragColor = c_pos * bw.x + c_neg * bw.y;\n" +
  "}\n"
}

///|
/// Temporal Reprojection Anti-Aliasing (TRAA) (`SWB6-058`) - WGSL.
/// Uses 3x3 closest-depth velocity dilation, velocity-vector reprojection,
/// 3x3 YCoCg variance neighborhood clamping, and disocclusion/camera-cut/resize reset.
fn emit_wgsl_traa() -> String {
  "// Jenevelle v6 WGSL Temporal Reprojection AA (TRAA, SWB6-058, 4 textures <= 4)\n" +
  "@group(3) @binding(0) var u_current_color: texture_2d<f32>;\n" +
  "@group(3) @binding(1) var u_history_color: texture_2d<f32>;\n" +
  "@group(3) @binding(2) var u_velocity: texture_2d<f32>;\n" +
  "@group(3) @binding(3) var u_depth: texture_2d<f32>;\n" +
  "@group(3) @binding(4) var u_sampler: sampler;\n" +
  "struct TraaParams {\n" +
  "  inv_resolution: vec2<f32>,\n" +
  "  blend_alpha: f32,\n" +
  "  reset_history: f32,\n" +
  "  variance_gamma: f32,\n" +
  "  disocclusion_thresh: f32,\n" +
  "  _pad: vec2<f32>,\n" +
  "};\n" +
  "@group(3) @binding(5) var<uniform> u_traa: TraaParams;\n" +
  "fn rgb_to_ycocg(c: vec3<f32>) -> vec3<f32> {\n" +
  "  let y = dot(c, vec3<f32>(0.25, 0.5, 0.25));\n" +
  "  let co = dot(c, vec3<f32>(0.5, 0.0, -0.5));\n" +
  "  let cg = dot(c, vec3<f32>(-0.25, 0.5, -0.25));\n" +
  "  return vec3<f32>(y, co, cg);\n" +
  "}\n" +
  "fn ycocg_to_rgb(ycc: vec3<f32>) -> vec3<f32> {\n" +
  "  let r = ycc.x + ycc.y - ycc.z;\n" +
  "  let g = ycc.x + ycc.z;\n" +
  "  let b = ycc.x - ycc.y - ycc.z;\n" +
  "  return max(vec3<f32>(r, g, b), vec3<f32>(0.0));\n" +
  "}\n" +
  "@fragment fn fs_traa(@location(0) uv: vec2<f32>) -> @location(0) vec4<f32> {\n" +
  "  let px = u_traa.inv_resolution;\n" +
  "  let cur = textureSampleLevel(u_current_color, u_sampler, uv, 0.0);\n" +
  "  var closest_uv = uv;\n" +
  "  var closest_depth = textureSampleLevel(u_depth, u_sampler, uv, 0.0).r;\n" +
  "  var m1 = vec3<f32>(0.0);\n" +
  "  var m2 = vec3<f32>(0.0);\n" +
  "  for (var dy: i32 = -1; dy <= 1; dy = dy + 1) {\n" +
  "    for (var dx: i32 = -1; dx <= 1; dx = dx + 1) {\n" +
  "      let sample_uv = clamp(uv + vec2<f32>(f32(dx), f32(dy)) * px, vec2<f32>(0.0), vec2<f32>(1.0));\n" +
  "      let s_d = textureSampleLevel(u_depth, u_sampler, sample_uv, 0.0).r;\n" +
  "      if (s_d < closest_depth) {\n" +
  "        closest_depth = s_d;\n" +
  "        closest_uv = sample_uv;\n" +
  "      }\n" +
  "      let ycc = rgb_to_ycocg(textureSampleLevel(u_current_color, u_sampler, sample_uv, 0.0).rgb);\n" +
  "      m1 = m1 + ycc;\n" +
  "      m2 = m2 + ycc * ycc;\n" +
  "    }\n" +
  "  }\n" +
  "  let vel = textureSampleLevel(u_velocity, u_sampler, closest_uv, 0.0).xy;\n" +
  "  let prev_uv = uv - vel;\n" +
  "  let out_of_bounds = prev_uv.x < 0.0 || prev_uv.x > 1.0 || prev_uv.y < 0.0 || prev_uv.y > 1.0;\n" +
  "  if (u_traa.reset_history > 0.5 || out_of_bounds) {\n" +
  "    return vec4<f32>(cur.rgb, 1.0);\n" +
  "  }\n" +
  "  let mu = m1 / 9.0;\n" +
  "  let sigma = sqrt(max(m2 / 9.0 - mu * mu, vec3<f32>(0.0)));\n" +
  "  let gamma = max(u_traa.variance_gamma, 0.75);\n" +
  "  let box_min = mu - sigma * gamma;\n" +
  "  let box_max = mu + sigma * gamma;\n" +
  "  let hist_raw = textureSampleLevel(u_history_color, u_sampler, prev_uv, 0.0).rgb;\n" +
  "  let hist_ycc = rgb_to_ycocg(hist_raw);\n" +
  "  let clamped_ycc = clamp(hist_ycc, box_min, box_max);\n" +
  "  let clamped_hist = ycocg_to_rgb(clamped_ycc);\n" +
  "  let clamp_delta = length(hist_ycc - clamped_ycc);\n" +
  "  let disoccluded = clamp_delta > max(u_traa.disocclusion_thresh, 0.25);\n" +
  "  let alpha = select(clamp(u_traa.blend_alpha, 0.05, 1.0), 1.0, disoccluded);\n" +
  "  let resolved = mix(clamped_hist, cur.rgb, alpha);\n" +
  "  return vec4<f32>(resolved, cur.a);\n" +
  "}\n"
}

///|
/// Temporal Reprojection Anti-Aliasing (TRAA) (`SWB6-058`) - GLSL ES 3.00.
fn emit_glsl_traa() -> String {
  "#version 300 es\n" +
  "precision highp float;\n" +
  "// Jenevelle v6 GLSL ES 3.00 Temporal Reprojection AA (TRAA, SWB6-058, single RT V-flip)\n" +
  "uniform sampler2D u_current_color;\n" +
  "uniform sampler2D u_history_color;\n" +
  "uniform sampler2D u_velocity;\n" +
  "uniform sampler2D u_depth;\n" +
  "uniform vec4 u_traa_params0;\n" +
  "uniform vec4 u_traa_params1;\n" +
  "in vec2 v_uv;\n" +
  "out vec4 fragColor;\n" +
  "vec3 rgb_to_ycocg(vec3 c) {\n" +
  "  return vec3(dot(c, vec3(0.25, 0.5, 0.25)), dot(c, vec3(0.5, 0.0, -0.5)), dot(c, vec3(-0.25, 0.5, -0.25)));\n" +
  "}\n" +
  "vec3 ycocg_to_rgb(vec3 ycc) {\n" +
  "  return max(vec3(ycc.x + ycc.y - ycc.z, ycc.x + ycc.z, ycc.x - ycc.y - ycc.z), vec3(0.0));\n" +
  "}\n" +
  "void main() {\n" +
  "  vec2 rt_uv = vec2(v_uv.x, 1.0 - v_uv.y);\n" +
  "  vec2 px = u_traa_params0.xy;\n" +
  "  vec4 cur = texture(u_current_color, rt_uv);\n" +
  "  vec2 closest_uv = rt_uv;\n" +
  "  float closest_depth = texture(u_depth, rt_uv).r;\n" +
  "  vec3 m1 = vec3(0.0);\n" +
  "  vec3 m2 = vec3(0.0);\n" +
  "  for (int dy = -1; dy <= 1; dy++) {\n" +
  "    for (int dx = -1; dx <= 1; dx++) {\n" +
  "      vec2 sample_uv = clamp(rt_uv + vec2(float(dx), float(dy)) * px, vec2(0.0), vec2(1.0));\n" +
  "      float s_d = texture(u_depth, sample_uv).r;\n" +
  "      if (s_d < closest_depth) {\n" +
  "        closest_depth = s_d;\n" +
  "        closest_uv = sample_uv;\n" +
  "      }\n" +
  "      vec3 ycc = rgb_to_ycocg(texture(u_current_color, sample_uv).rgb);\n" +
  "      m1 += ycc;\n" +
  "      m2 += ycc * ycc;\n" +
  "    }\n" +
  "  }\n" +
  "  vec2 vel = texture(u_velocity, closest_uv).xy;\n" +
  "  vec2 prev_uv = rt_uv - vec2(vel.x, -vel.y);\n" +
  "  bool out_of_bounds = prev_uv.x < 0.0 || prev_uv.x > 1.0 || prev_uv.y < 0.0 || prev_uv.y > 1.0;\n" +
  "  if (u_traa_params0.w > 0.5 || out_of_bounds) {\n" +
  "    fragColor = vec4(cur.rgb, 1.0);\n" +
  "    return;\n" +
  "  }\n" +
  "  vec3 mu = m1 / 9.0;\n" +
  "  vec3 sigma = sqrt(max(m2 / 9.0 - mu * mu, vec3(0.0)));\n" +
  "  float gamma = max(u_traa_params1.x, 0.75);\n" +
  "  vec3 box_min = mu - sigma * gamma;\n" +
  "  vec3 box_max = mu + sigma * gamma;\n" +
  "  vec3 hist_raw = texture(u_history_color, prev_uv).rgb;\n" +
  "  vec3 hist_ycc = rgb_to_ycocg(hist_raw);\n" +
  "  vec3 clamped_ycc = clamp(hist_ycc, box_min, box_max);\n" +
  "  vec3 clamped_hist = ycocg_to_rgb(clamped_ycc);\n" +
  "  float clamp_delta = length(hist_ycc - clamped_ycc);\n" +
  "  bool disoccluded = clamp_delta > max(u_traa_params1.y, 0.25);\n" +
  "  float alpha = disoccluded ? 1.0 : clamp(u_traa_params0.z, 0.05, 1.0);\n" +
  "  fragColor = vec4(mix(clamped_hist, cur.rgb, alpha), cur.a);\n" +
  "}\n"
}

///|
/// Screen-Space Reflections (SSR) with binary refinement, roughness/Fresnel
/// weighting & scene-color compositing (`SWB6-059`) - WGSL.
fn emit_wgsl_ssr() -> String {
  "// Jenevelle v6 WGSL Screen-Space Reflections with Scene Composite & Planar/IBL Fallback (SWB6-059, 4 textures <= 4)\n" +
  "@group(3) @binding(0) var u_scene_color: texture_2d<f32>;\n" +
  "@group(3) @binding(1) var u_scene_depth: texture_2d<f32>;\n" +
  "@group(3) @binding(2) var u_view_normal: texture_2d<f32>;\n" +
  "@group(3) @binding(3) var u_fallback_env: texture_2d<f32>;\n" +
  "@group(3) @binding(4) var u_sampler: sampler;\n" +
  "struct SsrParams {\n" +
  "  proj_info: vec4<f32>,\n" +
  "  ray_params: vec4<f32>,\n" +
  "};\n" +
  "@group(3) @binding(5) var<uniform> u_ssr: SsrParams;\n" +
  "fn ssr_linearize_depth(raw_d: f32, near_z: f32, far_z: f32) -> f32 {\n" +
  "  return (near_z * far_z) / max(far_z - clamp(raw_d, 0.0, 1.0) * (far_z - near_z), 1e-5);\n" +
  "}\n" +
  "fn ssr_reconstruct_view(uv: vec2<f32>, raw_d: f32) -> vec3<f32> {\n" +
  "  let vz = ssr_linearize_depth(raw_d, u_ssr.proj_info.z, u_ssr.proj_info.w);\n" +
  "  return vec3<f32>((uv.x * 2.0 - 1.0) * u_ssr.proj_info.x * vz, ((0.5 - uv.y) * 2.0) * u_ssr.proj_info.y * vz, -vz);\n" +
  "}\n" +
  "fn ssr_project_uv(view_p: vec3<f32>) -> vec2<f32> {\n" +
  "  let inv_z = 1.0 / max(-view_p.z, 1e-4);\n" +
  "  let ndc_x = (view_p.x * inv_z) / max(u_ssr.proj_info.x, 1e-4);\n" +
  "  let ndc_y = (view_p.y * inv_z) / max(u_ssr.proj_info.y, 1e-4);\n" +
  "  return vec2<f32>(ndc_x * 0.5 + 0.5, 0.5 - ndc_y * 0.5);\n" +
  "}\n" +
  "@fragment fn fs_ssr(@location(0) uv: vec2<f32>) -> @location(0) vec4<f32> {\n" +
  "  let scene_color = textureSampleLevel(u_scene_color, u_sampler, uv, 0.0);\n" +
  "  let fallback = textureSampleLevel(u_fallback_env, u_sampler, uv, 0.0).rgb;\n" +
  "  let raw_d = textureSampleLevel(u_scene_depth, u_sampler, uv, 0.0).r;\n" +
  "  if (raw_d >= 0.9999) {\n" +
  "    return scene_color;\n" +
  "  }\n" +
  "  let normal_rough = textureSampleLevel(u_view_normal, u_sampler, uv, 0.0);\n" +
  "  let normal_len = length(normal_rough.xyz);\n" +
  "  if (normal_len < 0.1) {\n" +
  "    return scene_color;\n" +
  "  }\n" +
  "  let roughness = clamp(normal_rough.a, 0.0, 1.0);\n" +
  "  let smoothness = 1.0 - smoothstep(0.05, 0.55, roughness);\n" +
  "  if (smoothness <= 0.001) {\n" +
  "    return scene_color;\n" +
  "  }\n" +
  "  let view_pos = ssr_reconstruct_view(uv, raw_d);\n" +
  "  let view_dir = normalize(-view_pos);\n" +
  "  let view_n = normal_rough.xyz / normal_len;\n" +
  "  let ndotv = clamp(dot(view_n, view_dir), 0.0, 1.0);\n" +
  "  let mirror_boost = 1.0 - smoothstep(0.04, 0.25, roughness);\n" +
  "  let base_f0 = mix(0.04, 0.72, mirror_boost);\n" +
  "  let fresnel = base_f0 + (1.0 - base_f0) * pow(1.0 - ndotv, 5.0);\n" +
  "  let refl_dir = normalize(reflect(-view_dir, view_n));\n" +
  "  let max_dist = max(u_ssr.ray_params.x, 1.0);\n" +
  "  let thickness = max(u_ssr.ray_params.y, 0.02);\n" +
  "  let edge_fade_band = clamp(u_ssr.ray_params.z, 0.02, 0.45);\n" +
  "  let max_steps = select(clamp(i32(u_ssr.ray_params.w + 0.5), 4, 64), 32, u_ssr.ray_params.w < 1.0);\n" +
  "  let back_fade = clamp(1.0 - max(refl_dir.z, 0.0) * 2.0, 0.0, 1.0);\n" +
  "  if (back_fade <= 0.001) {\n" +
  "    return scene_color;\n" +
  "  }\n" +
  "  let step_size = max_dist / f32(max_steps);\n" +
  "  let coarse_thickness = max(thickness, step_size * 1.15);\n" +
  "  let ray_origin = view_pos + view_n * 0.02;\n" +
  "  var prev_pos = ray_origin;\n" +
  "  var hit = false;\n" +
  "  var hit_pos = prev_pos;\n" +
  "  var hit_uv = uv;\n" +
  "  for (var i: i32 = 1; i <= 64; i = i + 1) {\n" +
  "    if (i > max_steps) { break; }\n" +
  "    let curr_pos = ray_origin + refl_dir * (f32(i) * step_size);\n" +
  "    if (curr_pos.z >= -u_ssr.proj_info.z) { break; }\n" +
  "    let cand_uv = ssr_project_uv(curr_pos);\n" +
  "    if (cand_uv.x <= 0.0 || cand_uv.x >= 1.0 || cand_uv.y <= 0.0 || cand_uv.y >= 1.0) { break; }\n" +
  "    let cand_raw_d = textureSampleLevel(u_scene_depth, u_sampler, cand_uv, 0.0).r;\n" +
  "    if (cand_raw_d < 0.9999) {\n" +
  "      let scene_z = ssr_linearize_depth(cand_raw_d, u_ssr.proj_info.z, u_ssr.proj_info.w);\n" +
  "      let dz = (-curr_pos.z) - scene_z;\n" +
  "      if (dz > 0.0 && dz < coarse_thickness) {\n" +
  "        hit = true;\n" +
  "        hit_pos = curr_pos;\n" +
  "        hit_uv = cand_uv;\n" +
  "        break;\n" +
  "      }\n" +
  "    }\n" +
  "    prev_pos = curr_pos;\n" +
  "  }\n" +
  "  if (!hit) {\n" +
  "    return scene_color;\n" +
  "  }\n" +
  "  var lo = prev_pos;\n" +
  "  var hi = hit_pos;\n" +
  "  for (var b: i32 = 0; b < 6; b = b + 1) {\n" +
  "    let mid = (lo + hi) * 0.5;\n" +
  "    let mid_uv = clamp(ssr_project_uv(mid), vec2<f32>(0.0), vec2<f32>(1.0));\n" +
  "    let mid_scene_z = ssr_linearize_depth(textureSampleLevel(u_scene_depth, u_sampler, mid_uv, 0.0).r, u_ssr.proj_info.z, u_ssr.proj_info.w);\n" +
  "    if (-mid.z > mid_scene_z) {\n" +
  "      hi = mid;\n" +
  "      hit_uv = mid_uv;\n" +
  "    } else {\n" +
  "      lo = mid;\n" +
  "    }\n" +
  "  }\n" +
  "  let final_raw_d = textureSampleLevel(u_scene_depth, u_sampler, hit_uv, 0.0).r;\n" +
  "  let final_scene_z = ssr_linearize_depth(final_raw_d, u_ssr.proj_info.z, u_ssr.proj_info.w);\n" +
  "  if (final_raw_d >= 0.9999 || abs((-hi.z) - final_scene_z) > max(thickness * 2.5, step_size * 0.5)) {\n" +
  "    return scene_color;\n" +
  "  }\n" +
  "  let border = min(min(hit_uv.x, 1.0 - hit_uv.x), min(hit_uv.y, 1.0 - hit_uv.y));\n" +
  "  let edge_fade = smoothstep(0.0, edge_fade_band, border);\n" +
  "  let dist_fade = 1.0 - clamp(length(hi - view_pos) / max_dist, 0.0, 1.0);\n" +
  "  let confidence = clamp(edge_fade * dist_fade * back_fade, 0.0, 1.0);\n" +
  "  let hit_color = textureSampleLevel(u_scene_color, u_sampler, hit_uv, 0.0).rgb;\n" +
  "  let refl_color = mix(fallback, hit_color, confidence);\n" +
  "  let refl_weight = clamp(confidence * smoothness * fresnel, 0.0, 0.85);\n" +
  "  return vec4<f32>(mix(scene_color.rgb, refl_color, refl_weight), scene_color.a);\n" +
  "}\n"
}

///|
/// Screen-Space Reflections (SSR) with binary refinement, roughness/Fresnel
/// weighting & scene-color compositing (`SWB6-059`) - GLSL ES 3.00.
fn emit_glsl_ssr() -> String {
  "#version 300 es\n" +
  "precision highp float;\n" +
  "// Jenevelle v6 GLSL ES 3.00 Screen-Space Reflections with Scene Composite & Planar/IBL Fallback (SWB6-059, single RT V-flip)\n" +
  "uniform sampler2D u_scene_color;\n" +
  "uniform sampler2D u_scene_depth;\n" +
  "uniform sampler2D u_view_normal;\n" +
  "uniform sampler2D u_fallback_env;\n" +
  "uniform vec4 u_proj_info;\n" +
  "uniform vec4 u_ray_params;\n" +
  "in vec2 v_uv;\n" +
  "out vec4 fragColor;\n" +
  "float ssr_linearize_depth(float raw_d, float near_z, float far_z) {\n" +
  "  return (near_z * far_z) / max(far_z - clamp(raw_d, 0.0, 1.0) * (far_z - near_z), 1e-5);\n" +
  "}\n" +
  "vec3 ssr_reconstruct_view(vec2 uv, float raw_d) {\n" +
  "  float vz = ssr_linearize_depth(raw_d, u_proj_info.z, u_proj_info.w);\n" +
  "  return vec3((uv.x * 2.0 - 1.0) * u_proj_info.x * vz, ((0.5 - uv.y) * 2.0) * u_proj_info.y * vz, -vz);\n" +
  "}\n" +
  "vec2 ssr_project_uv(vec3 view_p) {\n" +
  "  float inv_z = 1.0 / max(-view_p.z, 1e-4);\n" +
  "  float ndc_x = (view_p.x * inv_z) / max(u_proj_info.x, 1e-4);\n" +
  "  float ndc_y = (view_p.y * inv_z) / max(u_proj_info.y, 1e-4);\n" +
  "  return vec2(ndc_x * 0.5 + 0.5, 0.5 - ndc_y * 0.5);\n" +
  "}\n" +
  "void main() {\n" +
  "  vec2 rt_uv = vec2(v_uv.x, 1.0 - v_uv.y);\n" +
  "  vec4 scene_color = texture(u_scene_color, rt_uv);\n" +
  "  vec3 fallback = texture(u_fallback_env, rt_uv).rgb;\n" +
  "  float raw_d = texture(u_scene_depth, rt_uv).r;\n" +
  "  if (raw_d >= 0.9999) {\n" +
  "    fragColor = scene_color;\n" +
  "    return;\n" +
  "  }\n" +
  "  vec4 normal_rough = texture(u_view_normal, rt_uv);\n" +
  "  float normal_len = length(normal_rough.xyz);\n" +
  "  if (normal_len < 0.1) {\n" +
  "    fragColor = scene_color;\n" +
  "    return;\n" +
  "  }\n" +
  "  float roughness = clamp(normal_rough.a, 0.0, 1.0);\n" +
  "  float smoothness = 1.0 - smoothstep(0.05, 0.55, roughness);\n" +
  "  if (smoothness <= 0.001) {\n" +
  "    fragColor = scene_color;\n" +
  "    return;\n" +
  "  }\n" +
  "  vec3 view_pos = ssr_reconstruct_view(v_uv, raw_d);\n" +
  "  vec3 view_dir = normalize(-view_pos);\n" +
  "  vec3 view_n = normal_rough.xyz / normal_len;\n" +
  "  float ndotv = clamp(dot(view_n, view_dir), 0.0, 1.0);\n" +
  "  float mirror_boost = 1.0 - smoothstep(0.04, 0.25, roughness);\n" +
  "  float base_f0 = mix(0.04, 0.72, mirror_boost);\n" +
  "  float fresnel = base_f0 + (1.0 - base_f0) * pow(1.0 - ndotv, 5.0);\n" +
  "  vec3 refl_dir = normalize(reflect(-view_dir, view_n));\n" +
  "  float max_dist = max(u_ray_params.x, 1.0);\n" +
  "  float thickness = max(u_ray_params.y, 0.02);\n" +
  "  float edge_fade_band = clamp(u_ray_params.z, 0.02, 0.45);\n" +
  "  int max_steps = u_ray_params.w < 1.0 ? 32 : clamp(int(u_ray_params.w + 0.5), 4, 64);\n" +
  "  float back_fade = clamp(1.0 - max(refl_dir.z, 0.0) * 2.0, 0.0, 1.0);\n" +
  "  if (back_fade <= 0.001) {\n" +
  "    fragColor = scene_color;\n" +
  "    return;\n" +
  "  }\n" +
  "  float step_size = max_dist / float(max_steps);\n" +
  "  float coarse_thickness = max(thickness, step_size * 1.15);\n" +
  "  vec3 ray_origin = view_pos + view_n * 0.02;\n" +
  "  vec3 prev_pos = ray_origin;\n" +
  "  bool hit = false;\n" +
  "  vec3 hit_pos = prev_pos;\n" +
  "  vec2 hit_uv = v_uv;\n" +
  "  for (int i = 1; i <= 64; i++) {\n" +
  "    if (i > max_steps) break;\n" +
  "    vec3 curr_pos = ray_origin + refl_dir * (float(i) * step_size);\n" +
  "    if (curr_pos.z >= -u_proj_info.z) break;\n" +
  "    vec2 cand_uv = ssr_project_uv(curr_pos);\n" +
  "    if (cand_uv.x <= 0.0 || cand_uv.x >= 1.0 || cand_uv.y <= 0.0 || cand_uv.y >= 1.0) break;\n" +
  "    float cand_raw_d = texture(u_scene_depth, vec2(cand_uv.x, 1.0 - cand_uv.y)).r;\n" +
  "    if (cand_raw_d < 0.9999) {\n" +
  "      float scene_z = ssr_linearize_depth(cand_raw_d, u_proj_info.z, u_proj_info.w);\n" +
  "      float dz = (-curr_pos.z) - scene_z;\n" +
  "      if (dz > 0.0 && dz < coarse_thickness) {\n" +
  "        hit = true;\n" +
  "        hit_pos = curr_pos;\n" +
  "        hit_uv = cand_uv;\n" +
  "        break;\n" +
  "      }\n" +
  "    }\n" +
  "    prev_pos = curr_pos;\n" +
  "  }\n" +
  "  if (!hit) {\n" +
  "    fragColor = scene_color;\n" +
  "    return;\n" +
  "  }\n" +
  "  vec3 lo = prev_pos;\n" +
  "  vec3 hi = hit_pos;\n" +
  "  for (int b = 0; b < 6; b++) {\n" +
  "    vec3 mid = (lo + hi) * 0.5;\n" +
  "    vec2 mid_uv = clamp(ssr_project_uv(mid), vec2(0.0), vec2(1.0));\n" +
  "    float mid_scene_z = ssr_linearize_depth(texture(u_scene_depth, vec2(mid_uv.x, 1.0 - mid_uv.y)).r, u_proj_info.z, u_proj_info.w);\n" +
  "    if (-mid.z > mid_scene_z) {\n" +
  "      hi = mid;\n" +
  "      hit_uv = mid_uv;\n" +
  "    } else {\n" +
  "      lo = mid;\n" +
  "    }\n" +
  "  }\n" +
  "  float final_raw_d = texture(u_scene_depth, vec2(hit_uv.x, 1.0 - hit_uv.y)).r;\n" +
  "  float final_scene_z = ssr_linearize_depth(final_raw_d, u_proj_info.z, u_proj_info.w);\n" +
  "  if (final_raw_d >= 0.9999 || abs((-hi.z) - final_scene_z) > max(thickness * 2.5, step_size * 0.5)) {\n" +
  "    fragColor = scene_color;\n" +
  "    return;\n" +
  "  }\n" +
  "  float border = min(min(hit_uv.x, 1.0 - hit_uv.x), min(hit_uv.y, 1.0 - hit_uv.y));\n" +
  "  float edge_fade = smoothstep(0.0, edge_fade_band, border);\n" +
  "  float dist_fade = 1.0 - clamp(length(hi - view_pos) / max_dist, 0.0, 1.0);\n" +
  "  float confidence = clamp(edge_fade * dist_fade * back_fade, 0.0, 1.0);\n" +
  "  vec3 hit_color = texture(u_scene_color, vec2(hit_uv.x, 1.0 - hit_uv.y)).rgb;\n" +
  "  vec3 refl_color = mix(fallback, hit_color, confidence);\n" +
  "  float refl_weight = clamp(confidence * smoothness * fresnel, 0.0, 0.85);\n" +
  "  fragColor = vec4(mix(scene_color.rgb, refl_color, refl_weight), scene_color.a);\n" +
  "}\n"
}

///|
/// Depth of Field Pass 1: Physical Circle of Confusion from linearized depth
/// (`SWB6-060`) - WGSL.
fn emit_wgsl_dof_coc() -> String {
  "// Jenevelle v6 WGSL Depth of Field Physical Circle-of-Confusion Pass (SWB6-060)\n" +
  "@group(3) @binding(0) var u_scene_depth: texture_2d<f32>;\n" +
  "@group(3) @binding(1) var u_sampler: sampler;\n" +
  "struct DofCocParams {\n" +
  "  near_z: f32,\n" +
  "  far_z: f32,\n" +
  "  focus_distance: f32,\n" +
  "  focal_length: f32,\n" +
  "  aperture: f32,\n" +
  "  max_coc_px: f32,\n" +
  "  _pad: vec2<f32>,\n" +
  "};\n" +
  "@group(3) @binding(2) var<uniform> u_dof: DofCocParams;\n" +
  "fn dof_linearize_depth(raw_d: f32, near_z: f32, far_z: f32) -> f32 {\n" +
  "  return (near_z * far_z) / max(far_z - clamp(raw_d, 0.0, 1.0) * (far_z - near_z), 1e-5);\n" +
  "}\n" +
  "@fragment fn fs_dof_coc(@location(0) uv: vec2<f32>) -> @location(0) vec4<f32> {\n" +
  "  let raw_d = textureSample(u_scene_depth, u_sampler, uv).r;\n" +
  "  let depth = dof_linearize_depth(raw_d, u_dof.near_z, u_dof.far_z);\n" +
  "  let f_dist = max(u_dof.focus_distance, u_dof.focal_length + 0.01);\n" +
  "  let signed_coc = (u_dof.aperture * u_dof.focal_length * (depth - f_dist)) / max(depth * (f_dist - u_dof.focal_length), 1e-4);\n" +
  "  let clamped_coc = clamp(signed_coc, -u_dof.max_coc_px, u_dof.max_coc_px);\n" +
  "  let fg_coc = max(-clamped_coc, 0.0);\n" +
  "  let bg_coc = max(clamped_coc, 0.0);\n" +
  "  return vec4<f32>(clamped_coc, fg_coc, bg_coc, depth);\n" +
  "}\n"
}

///|
/// Depth of Field Pass 1: Physical Circle of Confusion (`SWB6-060`) - GLSL ES 3.00.
fn emit_glsl_dof_coc() -> String {
  "#version 300 es\n" +
  "precision highp float;\n" +
  "// Jenevelle v6 GLSL ES 3.00 Depth of Field Physical Circle-of-Confusion Pass (SWB6-060, single RT V-flip)\n" +
  "uniform sampler2D u_scene_depth;\n" +
  "uniform vec4 u_dof_optics;\n" +
  "uniform vec2 u_dof_limits;\n" +
  "in vec2 v_uv;\n" +
  "out vec4 fragColor;\n" +
  "float dof_linearize_depth(float raw_d, float near_z, float far_z) {\n" +
  "  return (near_z * far_z) / max(far_z - clamp(raw_d, 0.0, 1.0) * (far_z - near_z), 1e-5);\n" +
  "}\n" +
  "void main() {\n" +
  "  vec2 rt_uv = vec2(v_uv.x, 1.0 - v_uv.y);\n" +
  "  float raw_d = texture(u_scene_depth, rt_uv).r;\n" +
  "  float depth = dof_linearize_depth(raw_d, u_dof_optics.x, u_dof_optics.y);\n" +
  "  float f_dist = max(u_dof_optics.z, u_dof_optics.w + 0.01);\n" +
  "  float signed_coc = (u_dof_limits.x * u_dof_optics.w * (depth - f_dist)) / max(depth * (f_dist - u_dof_optics.w), 1e-4);\n" +
  "  float clamped_coc = clamp(signed_coc, -u_dof_limits.y, u_dof_limits.y);\n" +
  "  float fg_coc = max(-clamped_coc, 0.0);\n" +
  "  float bg_coc = max(clamped_coc, 0.0);\n" +
  "  fragColor = vec4(clamped_coc, fg_coc, bg_coc, depth);\n" +
  "}\n"
}

///|
/// Depth of Field Pass 2: Foreground/Background Separated Bokeh Gather
/// (`SWB6-060`) - WGSL.
fn emit_wgsl_dof_bokeh() -> String {
  "// Jenevelle v6 WGSL Depth of Field Foreground/Background Separated Bokeh Pass (SWB6-060)\n" +
  "@group(3) @binding(0) var u_scene_color: texture_2d<f32>;\n" +
  "@group(3) @binding(1) var u_coc_tex: texture_2d<f32>;\n" +
  "@group(3) @binding(2) var u_sampler: sampler;\n" +
  "struct DofBokehParams { inv_resolution: vec2<f32>, max_coc_px: f32, sharp_eps: f32 };\n" +
  "@group(3) @binding(3) var<uniform> u_bokeh: DofBokehParams;\n" +
  "@fragment fn fs_dof_bokeh(@location(0) uv: vec2<f32>) -> @location(0) vec4<f32> {\n" +
  "  let center_c = textureSampleLevel(u_scene_color, u_sampler, uv, 0.0);\n" +
  "  let center_coc = textureSampleLevel(u_coc_tex, u_sampler, uv, 0.0);\n" +
  "  let px = u_bokeh.inv_resolution;\n" +
  "  let max_r = max(u_bokeh.max_coc_px, 1.0);\n" +
  "  var bg_acc = center_c.rgb;\n" +
  "  var bg_w: f32 = 1.0;\n" +
  "  var fg_acc = vec3<f32>(0.0);\n" +
  "  var fg_w: f32 = 0.0;\n" +
  "  let golden_angle: f32 = 2.39996323;\n" +
  "  for (var i: i32 = 0; i < 16; i = i + 1) {\n" +
  "    let r_norm = sqrt((f32(i) + 0.5) / 16.0);\n" +
  "    let ang = f32(i) * golden_angle;\n" +
  "    let tap_r = r_norm * max_r;\n" +
  "    let off = vec2<f32>(cos(ang), sin(ang)) * tap_r * px;\n" +
  "    let tap_uv = clamp(uv + off, vec2<f32>(0.0), vec2<f32>(1.0));\n" +
  "    let tap_color = textureSampleLevel(u_scene_color, u_sampler, tap_uv, 0.0).rgb;\n" +
  "    let tap_coc = textureSampleLevel(u_coc_tex, u_sampler, tap_uv, 0.0);\n" +
  "    let bg_r = min(tap_coc.b, center_coc.b);\n" +
  "    if (bg_r >= tap_r && bg_r > u_bokeh.sharp_eps) {\n" +
  "      let w_b = smoothstep(tap_r - 0.5, tap_r + 0.5, bg_r);\n" +
  "      bg_acc = bg_acc + tap_color * w_b;\n" +
  "      bg_w = bg_w + w_b;\n" +
  "    }\n" +
  "    let fg_r = tap_coc.g;\n" +
  "    if (fg_r >= tap_r && fg_r > u_bokeh.sharp_eps) {\n" +
  "      let w_f = smoothstep(tap_r - 0.5, tap_r + 0.5, fg_r);\n" +
  "      fg_acc = fg_acc + tap_color * w_f;\n" +
  "      fg_w = fg_w + w_f;\n" +
  "    }\n" +
  "  }\n" +
  "  let bg_resolved = select(bg_acc / max(bg_w, 1e-5), center_c.rgb, center_coc.b <= u_bokeh.sharp_eps);\n" +
  "  let fg_alpha = clamp(fg_w / 16.0, 0.0, 1.0);\n" +
  "  let fg_resolved = select(bg_resolved, fg_acc / max(fg_w, 1e-5), fg_w > 1e-4);\n" +
  "  let out_rgb = mix(bg_resolved, fg_resolved, fg_alpha);\n" +
  "  return vec4<f32>(out_rgb, center_c.a);\n" +
  "}\n"
}

///|
/// Depth of Field Pass 2: Foreground/Background Separated Bokeh Gather
/// (`SWB6-060`) - GLSL ES 3.00.
fn emit_glsl_dof_bokeh() -> String {
  "#version 300 es\n" +
  "precision highp float;\n" +
  "// Jenevelle v6 GLSL ES 3.00 Depth of Field Foreground/Background Separated Bokeh Pass (SWB6-060, single RT V-flip)\n" +
  "uniform sampler2D u_scene_color;\n" +
  "uniform sampler2D u_coc_tex;\n" +
  "uniform vec4 u_bokeh_params;\n" +
  "in vec2 v_uv;\n" +
  "out vec4 fragColor;\n" +
  "void main() {\n" +
  "  vec2 rt_uv = vec2(v_uv.x, 1.0 - v_uv.y);\n" +
  "  vec4 center_c = texture(u_scene_color, rt_uv);\n" +
  "  vec4 center_coc = texture(u_coc_tex, rt_uv);\n" +
  "  vec2 px = u_bokeh_params.xy;\n" +
  "  float max_r = max(u_bokeh_params.z, 1.0);\n" +
  "  float sharp_eps = max(u_bokeh_params.w, 0.005);\n" +
  "  vec3 bg_acc = center_c.rgb;\n" +
  "  float bg_w = 1.0;\n" +
  "  vec3 fg_acc = vec3(0.0);\n" +
  "  float fg_w = 0.0;\n" +
  "  const float golden_angle = 2.39996323;\n" +
  "  for (int i = 0; i < 16; i++) {\n" +
  "    float r_norm = sqrt((float(i) + 0.5) / 16.0);\n" +
  "    float ang = float(i) * golden_angle;\n" +
  "    float tap_r = r_norm * max_r;\n" +
  "    vec2 tap_uv = clamp(rt_uv + vec2(cos(ang), sin(ang)) * tap_r * px, vec2(0.0), vec2(1.0));\n" +
  "    vec3 tap_color = texture(u_scene_color, tap_uv).rgb;\n" +
  "    vec4 tap_coc = texture(u_coc_tex, tap_uv);\n" +
  "    float bg_r = min(tap_coc.b, center_coc.b);\n" +
  "    if (bg_r >= tap_r && bg_r > sharp_eps) {\n" +
  "      float w_b = smoothstep(tap_r - 0.5, tap_r + 0.5, bg_r);\n" +
  "      bg_acc += tap_color * w_b;\n" +
  "      bg_w += w_b;\n" +
  "    }\n" +
  "    float fg_r = tap_coc.g;\n" +
  "    if (fg_r >= tap_r && fg_r > sharp_eps) {\n" +
  "      float w_f = smoothstep(tap_r - 0.5, tap_r + 0.5, fg_r);\n" +
  "      fg_acc += tap_color * w_f;\n" +
  "      fg_w += w_f;\n" +
  "    }\n" +
  "  }\n" +
  "  vec3 bg_resolved = center_coc.b <= sharp_eps ? center_c.rgb : (bg_acc / max(bg_w, 1e-5));\n" +
  "  float fg_alpha = clamp(fg_w / 16.0, 0.0, 1.0);\n" +
  "  vec3 fg_resolved = fg_w > 1e-4 ? (fg_acc / max(fg_w, 1e-5)) : bg_resolved;\n" +
  "  fragColor = vec4(mix(bg_resolved, fg_resolved, fg_alpha), center_c.a);\n" +
  "}\n"
}

///|
/// Stable-ID Silhouette Outline Pass (`SWB6-061`) - WGSL.
/// Sobel/neighbor ID-edge detection at declared pixel width; depth-gated so
/// unselected foreground instances occluding a selected object receive zero outline pixels.
fn emit_wgsl_stable_id_outline(border_width_px : Int32) -> String {
  let w_str = border_width_px.to_string()
  "// Jenevelle v6 WGSL Stable-ID Silhouette Outline Pass (SWB6-061, declared_width_px=" +
  w_str +
  ")\n" +
  "@group(3) @binding(0) var u_scene_color: texture_2d<f32>;\n" +
  "@group(3) @binding(1) var u_stable_id: texture_2d<f32>;\n" +
  "@group(3) @binding(2) var u_scene_depth: texture_2d<f32>;\n" +
  "@group(3) @binding(3) var u_sampler: sampler;\n" +
  "struct OutlineParams {\n" +
  "  inv_resolution: vec2<f32>,\n" +
  "  selected_id: f32,\n" +
  "  border_width_px: f32,\n" +
  "  outline_color: vec4<f32>,\n" +
  "};\n" +
  "@group(3) @binding(4) var<uniform> u_outline: OutlineParams;\n" +
  "fn id_is_selected(id_val: f32, target_id: f32) -> f32 {\n" +
  "  return select(0.0, 1.0, target_id > 0.0 && abs(id_val - target_id) < 0.5);\n" +
  "}\n" +
  "@fragment fn fs_stable_id_outline(@location(0) uv: vec2<f32>) -> @location(0) vec4<f32> {\n" +
  "  let base_color = textureSampleLevel(u_scene_color, u_sampler, uv, 0.0);\n" +
  "  let center_id = textureSampleLevel(u_stable_id, u_sampler, uv, 0.0).r;\n" +
  "  let center_depth = textureSampleLevel(u_scene_depth, u_sampler, uv, 0.0).r;\n" +
  "  let center_sel = id_is_selected(center_id, u_outline.selected_id);\n" +
  "  let px = u_outline.inv_resolution;\n" +
  "  let width_i = clamp(i32(round(u_outline.border_width_px)), 1, 8);\n" +
  "  let depth_eps: f32 = 1e-4;\n" +
  "  var sobel_gx: f32 = 0.0;\n" +
  "  var sobel_gy: f32 = 0.0;\n" +
  "  var edge_hit: f32 = 0.0;\n" +
  "  for (var r: i32 = 1; r <= 8; r = r + 1) {\n" +
  "    if (r > width_i) { break; }\n" +
  "    let fr = f32(r);\n" +
  "    let n_tl = id_is_selected(textureSampleLevel(u_stable_id, u_sampler, clamp(uv + vec2<f32>(-fr, -fr) * px, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).r, u_outline.selected_id);\n" +
  "    let n_tc = id_is_selected(textureSampleLevel(u_stable_id, u_sampler, clamp(uv + vec2<f32>( 0.0, -fr) * px, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).r, u_outline.selected_id);\n" +
  "    let n_tr = id_is_selected(textureSampleLevel(u_stable_id, u_sampler, clamp(uv + vec2<f32>( fr, -fr) * px, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).r, u_outline.selected_id);\n" +
  "    let n_ml = id_is_selected(textureSampleLevel(u_stable_id, u_sampler, clamp(uv + vec2<f32>(-fr,  0.0) * px, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).r, u_outline.selected_id);\n" +
  "    let n_mr = id_is_selected(textureSampleLevel(u_stable_id, u_sampler, clamp(uv + vec2<f32>( fr,  0.0) * px, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).r, u_outline.selected_id);\n" +
  "    let n_bl = id_is_selected(textureSampleLevel(u_stable_id, u_sampler, clamp(uv + vec2<f32>(-fr,  fr) * px, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).r, u_outline.selected_id);\n" +
  "    let n_bc = id_is_selected(textureSampleLevel(u_stable_id, u_sampler, clamp(uv + vec2<f32>( 0.0,  fr) * px, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).r, u_outline.selected_id);\n" +
  "    let n_br = id_is_selected(textureSampleLevel(u_stable_id, u_sampler, clamp(uv + vec2<f32>( fr,  fr) * px, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).r, u_outline.selected_id);\n" +
  "    sobel_gx = sobel_gx + (-n_tl - 2.0 * n_ml - n_bl + n_tr + 2.0 * n_mr + n_br);\n" +
  "    sobel_gy = sobel_gy + (-n_tl - 2.0 * n_tc - n_tr + n_bl + 2.0 * n_bc + n_br);\n" +
  "    let neighbor_any_sel = max(max(max(n_tl, n_tc), max(n_tr, n_ml)), max(max(n_mr, n_bl), max(n_bc, n_br)));\n" +
  "    let neighbor_min_d = min(min(textureSampleLevel(u_scene_depth, u_sampler, clamp(uv + vec2<f32>(-fr, 0.0) * px, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).r, textureSampleLevel(u_scene_depth, u_sampler, clamp(uv + vec2<f32>(fr, 0.0) * px, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).r), min(textureSampleLevel(u_scene_depth, u_sampler, clamp(uv + vec2<f32>(0.0, -fr) * px, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).r, textureSampleLevel(u_scene_depth, u_sampler, clamp(uv + vec2<f32>(0.0, fr) * px, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).r));\n" +
  "    let outer_behind_selected = center_sel < 0.5 && neighbor_any_sel > 0.5 && center_depth > neighbor_min_d + depth_eps;\n" +
  "    if (outer_behind_selected) { edge_hit = 1.0; }\n" +
  "  }\n" +
  "  let sobel_mag = clamp(sqrt(sobel_gx * sobel_gx + sobel_gy * sobel_gy), 0.0, 1.0);\n" +
  "  let selected_edge = select(edge_hit, sobel_mag, center_sel > 0.5);\n" +
  "  let outline_alpha = selected_edge * u_outline.outline_color.a;\n" +
  "  let out_rgb = mix(base_color.rgb, u_outline.outline_color.rgb, outline_alpha);\n" +
  "  return vec4<f32>(out_rgb, base_color.a);\n" +
  "}\n"
}

///|
/// Stable-ID Silhouette Outline Pass (`SWB6-061`) - GLSL ES 3.00.
fn emit_glsl_stable_id_outline(border_width_px : Int32) -> String {
  let w_str = border_width_px.to_string()
  "#version 300 es\n" +
  "precision highp float;\n" +
  "// Jenevelle v6 GLSL ES 3.00 Stable-ID Silhouette Outline Pass (SWB6-061, declared_width_px=" +
  w_str +
  ", single RT V-flip)\n" +
  "uniform sampler2D u_scene_color;\n" +
  "uniform sampler2D u_stable_id;\n" +
  "uniform sampler2D u_scene_depth;\n" +
  "uniform vec4 u_outline_params;\n" +
  "uniform vec4 u_outline_color;\n" +
  "in vec2 v_uv;\n" +
  "out vec4 fragColor;\n" +
  "float id_is_selected(float id_val, float target_id) {\n" +
  "  return (target_id > 0.0 && abs(id_val - target_id) < 0.5) ? 1.0 : 0.0;\n" +
  "}\n" +
  "void main() {\n" +
  "  vec2 rt_uv = vec2(v_uv.x, 1.0 - v_uv.y);\n" +
  "  vec4 base_color = texture(u_scene_color, rt_uv);\n" +
  "  float center_id = texture(u_stable_id, rt_uv).r;\n" +
  "  float center_depth = texture(u_scene_depth, rt_uv).r;\n" +
  "  float target_id = u_outline_params.z;\n" +
  "  float center_sel = id_is_selected(center_id, target_id);\n" +
  "  vec2 px = u_outline_params.xy;\n" +
  "  int width_i = int(clamp(floor(u_outline_params.w + 0.5), 1.0, 8.0));\n" +
  "  float depth_eps = 1e-4;\n" +
  "  float sobel_gx = 0.0;\n" +
  "  float sobel_gy = 0.0;\n" +
  "  float edge_hit = 0.0;\n" +
  "  for (int r = 1; r <= 8; r++) {\n" +
  "    if (r > width_i) break;\n" +
  "    float fr = float(r);\n" +
  "    float n_tl = id_is_selected(texture(u_stable_id, clamp(rt_uv + vec2(-fr,  fr) * px, vec2(0.0), vec2(1.0))).r, target_id);\n" +
  "    float n_tc = id_is_selected(texture(u_stable_id, clamp(rt_uv + vec2( 0.0,  fr) * px, vec2(0.0), vec2(1.0))).r, target_id);\n" +
  "    float n_tr = id_is_selected(texture(u_stable_id, clamp(rt_uv + vec2( fr,  fr) * px, vec2(0.0), vec2(1.0))).r, target_id);\n" +
  "    float n_ml = id_is_selected(texture(u_stable_id, clamp(rt_uv + vec2(-fr,  0.0) * px, vec2(0.0), vec2(1.0))).r, target_id);\n" +
  "    float n_mr = id_is_selected(texture(u_stable_id, clamp(rt_uv + vec2( fr,  0.0) * px, vec2(0.0), vec2(1.0))).r, target_id);\n" +
  "    float n_bl = id_is_selected(texture(u_stable_id, clamp(rt_uv + vec2(-fr, -fr) * px, vec2(0.0), vec2(1.0))).r, target_id);\n" +
  "    float n_bc = id_is_selected(texture(u_stable_id, clamp(rt_uv + vec2( 0.0, -fr) * px, vec2(0.0), vec2(1.0))).r, target_id);\n" +
  "    float n_br = id_is_selected(texture(u_stable_id, clamp(rt_uv + vec2( fr, -fr) * px, vec2(0.0), vec2(1.0))).r, target_id);\n" +
  "    sobel_gx += (-n_tl - 2.0 * n_ml - n_bl + n_tr + 2.0 * n_mr + n_br);\n" +
  "    sobel_gy += (-n_tl - 2.0 * n_tc - n_tr + n_bl + 2.0 * n_bc + n_br);\n" +
  "    float neighbor_any_sel = max(max(max(n_tl, n_tc), max(n_tr, n_ml)), max(max(n_mr, n_bl), max(n_bc, n_br)));\n" +
  "    float neighbor_min_d = min(min(texture(u_scene_depth, clamp(rt_uv + vec2(-fr, 0.0) * px, vec2(0.0), vec2(1.0))).r, texture(u_scene_depth, clamp(rt_uv + vec2(fr, 0.0) * px, vec2(0.0), vec2(1.0))).r), min(texture(u_scene_depth, clamp(rt_uv + vec2(0.0, fr) * px, vec2(0.0), vec2(1.0))).r, texture(u_scene_depth, clamp(rt_uv + vec2(0.0, -fr) * px, vec2(0.0), vec2(1.0))).r));\n" +
  "    if (center_sel < 0.5 && neighbor_any_sel > 0.5 && center_depth > neighbor_min_d + depth_eps) {\n" +
  "      edge_hit = 1.0;\n" +
  "    }\n" +
  "  }\n" +
  "  float sobel_mag = clamp(sqrt(sobel_gx * sobel_gx + sobel_gy * sobel_gy), 0.0, 1.0);\n" +
  "  float selected_edge = center_sel > 0.5 ? sobel_mag : edge_hit;\n" +
  "  float outline_alpha = selected_edge * u_outline_color.a;\n" +
  "  fragColor = vec4(mix(base_color.rgb, u_outline_color.rgb, outline_alpha), base_color.a);\n" +
  "}\n"
}

///|
/// 3D Color Grading LUT Pass (`SWB6-062`) - WGSL.
/// Explicit 8-tap trilinear sampling over a declared color domain.
fn emit_wgsl_lut3d(domain : ColorDomain) -> String {
  let domain_map_fn = match domain {
    SceneLinearHdr =>
      "fn map_to_lut_domain(c: vec3<f32>, d_min: f32, d_max: f32) -> vec3<f32> {\n  let lv = log2(max(c, vec3<f32>(1e-5)));\n  return clamp((lv - vec3<f32>(d_min)) / max(d_max - d_min, 1e-4), vec3<f32>(0.0), vec3<f32>(1.0));\n}\n"
    _ =>
      "fn map_to_lut_domain(c: vec3<f32>, d_min: f32, d_max: f32) -> vec3<f32> {\n  return clamp((c - vec3<f32>(d_min)) / max(d_max - d_min, 1e-4), vec3<f32>(0.0), vec3<f32>(1.0));\n}\n"
  }
  "// Jenevelle v6 WGSL 3D Color Grading LUT Pass (SWB6-062, domain=" +
  domain.label() +
  ")\n" +
  "@group(3) @binding(0) var u_color: texture_2d<f32>;\n" +
  "@group(3) @binding(1) var u_lut_3d: texture_3d<f32>;\n" +
  "@group(3) @binding(2) var u_sampler: sampler;\n" +
  "struct Lut3dParams { lut_size: f32, domain_min: f32, domain_max: f32, intensity: f32 };\n" +
  "@group(3) @binding(3) var<uniform> u_lut: Lut3dParams;\n" +
  domain_map_fn +
  "fn sample_lut3d_trilinear(norm_rgb: vec3<f32>, lut_size: f32) -> vec3<f32> {\n" +
  "  let max_idx = max(lut_size - 1.0, 1.0);\n" +
  "  let max_i = i32(max_idx);\n" +
  "  let scaled = clamp(norm_rgb, vec3<f32>(0.0), vec3<f32>(1.0)) * max_idx;\n" +
  "  let p0 = vec3<i32>(floor(scaled));\n" +
  "  let p1 = min(p0 + vec3<i32>(1), vec3<i32>(max_i));\n" +
  "  let f = scaled - vec3<f32>(p0);\n" +
  "  let c000 = textureLoad(u_lut_3d, vec3<i32>(p0.x, p0.y, p0.z), 0).rgb;\n" +
  "  let c100 = textureLoad(u_lut_3d, vec3<i32>(p1.x, p0.y, p0.z), 0).rgb;\n" +
  "  let c010 = textureLoad(u_lut_3d, vec3<i32>(p0.x, p1.y, p0.z), 0).rgb;\n" +
  "  let c110 = textureLoad(u_lut_3d, vec3<i32>(p1.x, p1.y, p0.z), 0).rgb;\n" +
  "  let c001 = textureLoad(u_lut_3d, vec3<i32>(p0.x, p0.y, p1.z), 0).rgb;\n" +
  "  let c101 = textureLoad(u_lut_3d, vec3<i32>(p1.x, p0.y, p1.z), 0).rgb;\n" +
  "  let c011 = textureLoad(u_lut_3d, vec3<i32>(p0.x, p1.y, p1.z), 0).rgb;\n" +
  "  let c111 = textureLoad(u_lut_3d, vec3<i32>(p1.x, p1.y, p1.z), 0).rgb;\n" +
  "  let c00 = mix(c000, c100, f.x);\n" +
  "  let c10 = mix(c010, c110, f.x);\n" +
  "  let c01 = mix(c001, c101, f.x);\n" +
  "  let c11 = mix(c011, c111, f.x);\n" +
  "  return mix(mix(c00, c10, f.y), mix(c01, c11, f.y), f.z);\n" +
  "}\n" +
  "@fragment fn fs_lut3d(@location(0) uv: vec2<f32>) -> @location(0) vec4<f32> {\n" +
  "  let src = textureSample(u_color, u_sampler, uv);\n" +
  "  let norm_c = map_to_lut_domain(src.rgb, u_lut.domain_min, u_lut.domain_max);\n" +
  "  let graded = sample_lut3d_trilinear(norm_c, u_lut.lut_size);\n" +
  "  return vec4<f32>(mix(src.rgb, graded, clamp(u_lut.intensity, 0.0, 1.0)), src.a);\n" +
  "}\n"
}

///|
/// 3D Color Grading LUT Pass (`SWB6-062`) - GLSL ES 3.00.
fn emit_glsl_lut3d(domain : ColorDomain) -> String {
  let domain_map_fn = match domain {
    SceneLinearHdr =>
      "vec3 map_to_lut_domain(vec3 c, float d_min, float d_max) {\n  vec3 lv = log2(max(c, vec3(1e-5)));\n  return clamp((lv - vec3(d_min)) / max(d_max - d_min, 1e-4), 0.0, 1.0);\n}\n"
    _ =>
      "vec3 map_to_lut_domain(vec3 c, float d_min, float d_max) {\n  return clamp((c - vec3(d_min)) / max(d_max - d_min, 1e-4), 0.0, 1.0);\n}\n"
  }
  "#version 300 es\n" +
  "precision highp float;\n" +
  "precision highp sampler3D;\n" +
  "// Jenevelle v6 GLSL ES 3.00 3D Color Grading LUT Pass (SWB6-062, domain=" +
  domain.label() +
  ", single RT V-flip)\n" +
  "uniform sampler2D u_color;\n" +
  "uniform sampler3D u_lut_3d;\n" +
  "uniform vec4 u_lut_params;\n" +
  "in vec2 v_uv;\n" +
  "out vec4 fragColor;\n" +
  domain_map_fn +
  "vec3 sample_lut3d_trilinear(vec3 norm_rgb, float lut_size) {\n" +
  "  float max_idx = max(lut_size - 1.0, 1.0);\n" +
  "  int max_i = int(max_idx);\n" +
  "  vec3 scaled = clamp(norm_rgb, 0.0, 1.0) * max_idx;\n" +
  "  ivec3 p0 = ivec3(floor(scaled));\n" +
  "  ivec3 p1 = min(p0 + ivec3(1), ivec3(max_i));\n" +
  "  vec3 f = scaled - vec3(p0);\n" +
  "  vec3 c000 = texelFetch(u_lut_3d, ivec3(p0.x, p0.y, p0.z), 0).rgb;\n" +
  "  vec3 c100 = texelFetch(u_lut_3d, ivec3(p1.x, p0.y, p0.z), 0).rgb;\n" +
  "  vec3 c010 = texelFetch(u_lut_3d, ivec3(p0.x, p1.y, p0.z), 0).rgb;\n" +
  "  vec3 c110 = texelFetch(u_lut_3d, ivec3(p1.x, p1.y, p0.z), 0).rgb;\n" +
  "  vec3 c001 = texelFetch(u_lut_3d, ivec3(p0.x, p0.y, p1.z), 0).rgb;\n" +
  "  vec3 c101 = texelFetch(u_lut_3d, ivec3(p1.x, p0.y, p1.z), 0).rgb;\n" +
  "  vec3 c011 = texelFetch(u_lut_3d, ivec3(p0.x, p1.y, p1.z), 0).rgb;\n" +
  "  vec3 c111 = texelFetch(u_lut_3d, ivec3(p1.x, p1.y, p1.z), 0).rgb;\n" +
  "  vec3 c00 = mix(c000, c100, f.x);\n" +
  "  vec3 c10 = mix(c010, c110, f.x);\n" +
  "  vec3 c01 = mix(c001, c101, f.x);\n" +
  "  vec3 c11 = mix(c011, c111, f.x);\n" +
  "  return mix(mix(c00, c10, f.y), mix(c01, c11, f.y), f.z);\n" +
  "}\n" +
  "void main() {\n" +
  "  vec2 rt_uv = vec2(v_uv.x, 1.0 - v_uv.y);\n" +
  "  vec4 src = texture(u_color, rt_uv);\n" +
  "  vec3 norm_c = map_to_lut_domain(src.rgb, u_lut_params.y, u_lut_params.z);\n" +
  "  vec3 graded = sample_lut3d_trilinear(norm_c, u_lut_params.x);\n" +
  "  fragColor = vec4(mix(src.rgb, graded, clamp(u_lut_params.w, 0.0, 1.0)), src.a);\n" +
  "}\n"
}

///|
/// FXAA 3.11 Quality Pass (`SWB6-063`) - WGSL.
fn emit_wgsl_fxaa_311() -> String {
  "// Jenevelle v6 WGSL Post-Tonemap FXAA 3.11 Quality Pass (SWB6-063)\n" +
  "@group(3) @binding(0) var u_srgb_luma: texture_2d<f32>;\n" +
  "@group(3) @binding(1) var u_sampler: sampler;\n" +
  "struct FxaaParams { inv_resolution: vec2<f32>, _pad: vec2<f32> };\n" +
  "@group(3) @binding(2) var<uniform> u_fxaa: FxaaParams;\n" +
  "fn fxaa_ign_dither(p: vec2<f32>) -> f32 {\n" +
  "  return fract(52.9829189 * fract(dot(p, vec2<f32>(0.06711056, 0.00583715))));\n" +
  "}\n" +
  "@fragment fn fs_fxaa_311(@location(0) uv: vec2<f32>, @builtin(position) frag_coord: vec4<f32>) -> @location(0) vec4<f32> {\n" +
  "  let px = u_fxaa.inv_resolution;\n" +
  "  let c_m = textureSampleLevel(u_srgb_luma, u_sampler, uv, 0.0);\n" +
  "  let l_m = c_m.a;\n" +
  "  let l_n = textureSampleLevel(u_srgb_luma, u_sampler, uv + vec2<f32>(0.0, -px.y), 0.0).a;\n" +
  "  let l_s = textureSampleLevel(u_srgb_luma, u_sampler, uv + vec2<f32>(0.0,  px.y), 0.0).a;\n" +
  "  let l_e = textureSampleLevel(u_srgb_luma, u_sampler, uv + vec2<f32>( px.x, 0.0), 0.0).a;\n" +
  "  let l_w = textureSampleLevel(u_srgb_luma, u_sampler, uv + vec2<f32>(-px.x, 0.0), 0.0).a;\n" +
  "  let l_max = max(l_m, max(max(l_n, l_s), max(l_e, l_w)));\n" +
  "  let l_min = min(l_m, min(min(l_n, l_s), min(l_e, l_w)));\n" +
  "  let l_range = l_max - l_min;\n" +
  "  var out_rgb = c_m.rgb;\n" +
  "  if (l_range >= max(0.0312, l_max * 0.125)) {\n" +
  "    let l_nw = textureSampleLevel(u_srgb_luma, u_sampler, uv + vec2<f32>(-px.x, -px.y), 0.0).a;\n" +
  "    let l_ne = textureSampleLevel(u_srgb_luma, u_sampler, uv + vec2<f32>( px.x, -px.y), 0.0).a;\n" +
  "    let l_sw = textureSampleLevel(u_srgb_luma, u_sampler, uv + vec2<f32>(-px.x,  px.y), 0.0).a;\n" +
  "    let l_se = textureSampleLevel(u_srgb_luma, u_sampler, uv + vec2<f32>( px.x,  px.y), 0.0).a;\n" +
  "    let l_ns = l_n + l_s;\n" +
  "    let l_ew = l_e + l_w;\n" +
  "    let l_avg = (2.0 * (l_ns + l_ew) + l_nw + l_ne + l_sw + l_se) * (1.0 / 12.0);\n" +
  "    var subpix = clamp(abs(l_avg - l_m) / l_range, 0.0, 1.0);\n" +
  "    subpix = (-2.0 * subpix + 3.0) * subpix * subpix;\n" +
  "    let subpix_blend = subpix * subpix * 0.75;\n" +
  "    let edge_h = abs(-2.0 * l_w + l_nw + l_sw) + abs(-2.0 * l_m + l_ns) * 2.0 + abs(-2.0 * l_e + l_ne + l_se);\n" +
  "    let edge_v = abs(-2.0 * l_n + l_nw + l_ne) + abs(-2.0 * l_m + l_ew) * 2.0 + abs(-2.0 * l_s + l_sw + l_se);\n" +
  "    let is_horiz = edge_h >= edge_v;\n" +
  "    let l1 = select(l_w, l_n, is_horiz);\n" +
  "    let l2 = select(l_e, l_s, is_horiz);\n" +
  "    let grad1 = abs(l1 - l_m);\n" +
  "    let grad2 = abs(l2 - l_m);\n" +
  "    let is1_steeper = grad1 >= grad2;\n" +
  "    let grad_scaled = 0.25 * max(grad1, grad2);\n" +
  "    var step_len = select(px.x, px.y, is_horiz);\n" +
  "    var l_local_avg: f32 = 0.5 * (l2 + l_m);\n" +
  "    if (is1_steeper) {\n" +
  "      step_len = -step_len;\n" +
  "      l_local_avg = 0.5 * (l1 + l_m);\n" +
  "    }\n" +
  "    var cur_uv = uv;\n" +
  "    if (is_horiz) { cur_uv.y = cur_uv.y + step_len * 0.5; } else { cur_uv.x = cur_uv.x + step_len * 0.5; }\n" +
  "    let offset = select(vec2<f32>(0.0, px.y), vec2<f32>(px.x, 0.0), is_horiz);\n" +
  "    var uv1 = cur_uv - offset;\n" +
  "    var uv2 = cur_uv + offset;\n" +
  "    var l_end1 = textureSampleLevel(u_srgb_luma, u_sampler, uv1, 0.0).a - l_local_avg;\n" +
  "    var l_end2 = textureSampleLevel(u_srgb_luma, u_sampler, uv2, 0.0).a - l_local_avg;\n" +
  "    var reached1 = abs(l_end1) >= grad_scaled;\n" +
  "    var reached2 = abs(l_end2) >= grad_scaled;\n" +
  "    let steps = array<f32, 7>(1.0, 1.5, 2.0, 2.0, 2.0, 4.0, 8.0);\n" +
  "    for (var i: i32 = 0; i < 7; i = i + 1) {\n" +
  "      if (reached1 && reached2) { break; }\n" +
  "      if (!reached1) { uv1 = uv1 - offset * steps[i]; l_end1 = textureSampleLevel(u_srgb_luma, u_sampler, uv1, 0.0).a - l_local_avg; reached1 = abs(l_end1) >= grad_scaled; }\n" +
  "      if (!reached2) { uv2 = uv2 + offset * steps[i]; l_end2 = textureSampleLevel(u_srgb_luma, u_sampler, uv2, 0.0).a - l_local_avg; reached2 = abs(l_end2) >= grad_scaled; }\n" +
  "    }\n" +
  "    let dist1 = select(uv.y - uv1.y, uv.x - uv1.x, is_horiz);\n" +
  "    let dist2 = select(uv2.y - uv.y, uv2.x - uv.x, is_horiz);\n" +
  "    let is_dir1 = dist1 < dist2;\n" +
  "    let pixel_offset = -min(dist1, dist2) / max(dist1 + dist2, 1e-6) + 0.5;\n" +
  "    let correct_var = (select(l_end2, l_end1, is_dir1) < 0.0) != (l_m < l_local_avg);\n" +
  "    let final_offset = max(select(0.0, pixel_offset, correct_var), subpix_blend);\n" +
  "    var final_uv = uv;\n" +
  "    if (is_horiz) { final_uv.y = final_uv.y + final_offset * step_len; } else { final_uv.x = final_uv.x + final_offset * step_len; }\n" +
  "    out_rgb = textureSampleLevel(u_srgb_luma, u_sampler, final_uv, 0.0).rgb;\n" +
  "  }\n" +
  "  let d = (fxaa_ign_dither(frag_coord.xy) + fxaa_ign_dither(frag_coord.xy + vec2<f32>(17.0, 31.0)) - 1.0) / 255.0;\n" +
  "  return vec4<f32>(clamp(out_rgb + vec3<f32>(d), vec3<f32>(0.0), vec3<f32>(1.0)), 1.0);\n" +
  "}\n"
}

///|
/// FXAA 3.11 Quality Pass (`SWB6-063`) - GLSL ES 3.00.
fn emit_glsl_fxaa_311() -> String {
  "#version 300 es\n" +
  "precision highp float;\n" +
  "// Jenevelle v6 GLSL ES 3.00 Post-Tonemap FXAA 3.11 Quality Pass (SWB6-063, single RT V-flip)\n" +
  "uniform sampler2D u_srgb_luma;\n" +
  "uniform vec2 u_inv_resolution;\n" +
  "in vec2 v_uv;\n" +
  "out vec4 fragColor;\n" +
  "float fxaa_ign_dither(vec2 p) {\n" +
  "  return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715))));\n" +
  "}\n" +
  "void main() {\n" +
  "  vec2 rt_uv = vec2(v_uv.x, 1.0 - v_uv.y);\n" +
  "  vec2 px = u_inv_resolution;\n" +
  "  vec4 c_m = texture(u_srgb_luma, rt_uv);\n" +
  "  float l_m = c_m.a;\n" +
  "  float l_n = texture(u_srgb_luma, rt_uv + vec2(0.0,  px.y)).a;\n" +
  "  float l_s = texture(u_srgb_luma, rt_uv + vec2(0.0, -px.y)).a;\n" +
  "  float l_e = texture(u_srgb_luma, rt_uv + vec2( px.x, 0.0)).a;\n" +
  "  float l_w = texture(u_srgb_luma, rt_uv + vec2(-px.x, 0.0)).a;\n" +
  "  float l_max = max(l_m, max(max(l_n, l_s), max(l_e, l_w)));\n" +
  "  float l_min = min(l_m, min(min(l_n, l_s), min(l_e, l_w)));\n" +
  "  float l_range = l_max - l_min;\n" +
  "  vec3 out_rgb = c_m.rgb;\n" +
  "  if (l_range >= max(0.0312, l_max * 0.125)) {\n" +
  "    float l_nw = texture(u_srgb_luma, rt_uv + vec2(-px.x,  px.y)).a;\n" +
  "    float l_ne = texture(u_srgb_luma, rt_uv + vec2( px.x,  px.y)).a;\n" +
  "    float l_sw = texture(u_srgb_luma, rt_uv + vec2(-px.x, -px.y)).a;\n" +
  "    float l_se = texture(u_srgb_luma, rt_uv + vec2( px.x, -px.y)).a;\n" +
  "    float l_ns = l_n + l_s;\n" +
  "    float l_ew = l_e + l_w;\n" +
  "    float l_avg = (2.0 * (l_ns + l_ew) + l_nw + l_ne + l_sw + l_se) * (1.0 / 12.0);\n" +
  "    float subpix = clamp(abs(l_avg - l_m) / l_range, 0.0, 1.0);\n" +
  "    subpix = (-2.0 * subpix + 3.0) * subpix * subpix;\n" +
  "    float subpix_blend = subpix * subpix * 0.75;\n" +
  "    float edge_h = abs(-2.0 * l_w + l_nw + l_sw) + abs(-2.0 * l_m + l_ns) * 2.0 + abs(-2.0 * l_e + l_ne + l_se);\n" +
  "    float edge_v = abs(-2.0 * l_n + l_nw + l_ne) + abs(-2.0 * l_m + l_ew) * 2.0 + abs(-2.0 * l_s + l_sw + l_se);\n" +
  "    bool is_horiz = edge_h >= edge_v;\n" +
  "    float l1 = is_horiz ? l_s : l_w;\n" +
  "    float l2 = is_horiz ? l_n : l_e;\n" +
  "    float grad1 = abs(l1 - l_m);\n" +
  "    float grad2 = abs(l2 - l_m);\n" +
  "    bool is1_steeper = grad1 >= grad2;\n" +
  "    float grad_scaled = 0.25 * max(grad1, grad2);\n" +
  "    float step_len = is_horiz ? px.y : px.x;\n" +
  "    float l_local_avg = 0.5 * (l2 + l_m);\n" +
  "    if (is1_steeper) {\n" +
  "      step_len = -step_len;\n" +
  "      l_local_avg = 0.5 * (l1 + l_m);\n" +
  "    }\n" +
  "    vec2 cur_uv = rt_uv;\n" +
  "    if (is_horiz) cur_uv.y += step_len * 0.5; else cur_uv.x += step_len * 0.5;\n" +
  "    vec2 offset = is_horiz ? vec2(px.x, 0.0) : vec2(0.0, px.y);\n" +
  "    vec2 uv1 = cur_uv - offset;\n" +
  "    vec2 uv2 = cur_uv + offset;\n" +
  "    float l_end1 = texture(u_srgb_luma, uv1).a - l_local_avg;\n" +
  "    float l_end2 = texture(u_srgb_luma, uv2).a - l_local_avg;\n" +
  "    bool reached1 = abs(l_end1) >= grad_scaled;\n" +
  "    bool reached2 = abs(l_end2) >= grad_scaled;\n" +
  "    const float steps[7] = float[7](1.0, 1.5, 2.0, 2.0, 2.0, 4.0, 8.0);\n" +
  "    for (int i = 0; i < 7; i++) {\n" +
  "      if (reached1 && reached2) break;\n" +
  "      if (!reached1) { uv1 -= offset * steps[i]; l_end1 = texture(u_srgb_luma, uv1).a - l_local_avg; reached1 = abs(l_end1) >= grad_scaled; }\n" +
  "      if (!reached2) { uv2 += offset * steps[i]; l_end2 = texture(u_srgb_luma, uv2).a - l_local_avg; reached2 = abs(l_end2) >= grad_scaled; }\n" +
  "    }\n" +
  "    float dist1 = is_horiz ? (rt_uv.x - uv1.x) : (rt_uv.y - uv1.y);\n" +
  "    float dist2 = is_horiz ? (uv2.x - rt_uv.x) : (uv2.y - rt_uv.y);\n" +
  "    bool is_dir1 = dist1 < dist2;\n" +
  "    float pixel_offset = -min(dist1, dist2) / max(dist1 + dist2, 1e-6) + 0.5;\n" +
  "    bool correct_var = ((is_dir1 ? l_end1 : l_end2) < 0.0) != (l_m < l_local_avg);\n" +
  "    float final_offset = max(correct_var ? pixel_offset : 0.0, subpix_blend);\n" +
  "    vec2 final_uv = rt_uv;\n" +
  "    if (is_horiz) final_uv.y += final_offset * step_len; else final_uv.x += final_offset * step_len;\n" +
  "    out_rgb = texture(u_srgb_luma, final_uv).rgb;\n" +
  "  }\n" +
  "  float d = (fxaa_ign_dither(gl_FragCoord.xy) + fxaa_ign_dither(gl_FragCoord.xy + vec2(17.0, 31.0)) - 1.0) / 255.0;\n" +
  "  fragColor = vec4(clamp(out_rgb + vec3(d), 0.0, 1.0), 1.0);\n" +
  "}\n"
}

///|
fn emit_wgsl_output_tonemap(plan : PostPlan) -> String {
  let wgsl_srgb_tail = if plan.output_encoding.shader_encodes_srgb {
    "fn linear_to_srgb(v: vec3<f32>) -> vec3<f32> { let lo = v * 12.92; let hi = pow(max(v, vec3<f32>(0.0)), vec3<f32>(0.41666)) * 1.055 - vec3<f32>(0.055); return select(hi, lo, v <= vec3<f32>(0.0031308)); }\n@fragment fn fs_output(@location(0) uv: vec2<f32>) -> @location(0) vec4<f32> { let c = textureSample(u_post_color, u_post_sampler, uv); let tm = apply_tonemap(c.rgb, u_out.exposure); let srgb = linear_to_srgb(tm); let luma = dot(srgb, vec3<f32>(0.299, 0.587, 0.114)); return vec4<f32>(srgb, luma); }\n"
  } else {
    "// Hardware sRGB target encodes sRGB once; shader emits display-linear RGB.\n@fragment fn fs_output(@location(0) uv: vec2<f32>) -> @location(0) vec4<f32> { let c = textureSample(u_post_color, u_post_sampler, uv); let tm = apply_tonemap(c.rgb, u_out.exposure); let luma = dot(tm, vec3<f32>(0.299, 0.587, 0.114)); return vec4<f32>(tm, luma); }\n"
  }
  "// Jenevelle v6 WGSL Output Pass (operator=" +
  plan.tone_map_profile.operator.label() +
  ", mode=" +
  plan.output_encoding.mode.label() +
  ")\n@group(3) @binding(0) var u_post_color: texture_2d<f32>;\n@group(3) @binding(1) var u_post_sampler: sampler;\nstruct OutputParams { exposure: f32, _p0: f32, _p1: f32, _p2: f32 };\n@group(3) @binding(2) var<uniform> u_out: OutputParams;\n" +
  wgsl_tonemap_body(plan.tone_map_profile.operator) +
  wgsl_srgb_tail
}

///|
fn emit_glsl_output_tonemap(plan : PostPlan) -> String {
  let glsl_srgb_tail = if plan.output_encoding.shader_encodes_srgb {
    "vec3 linear_to_srgb(vec3 v) { return mix(pow(max(v, vec3(0.0)), vec3(0.41666)) * 1.055 - vec3(0.055), v * 12.92, vec3(lessThanEqual(v, vec3(0.0031308)))); }\nvoid main() { vec2 rt_uv = vec2(v_uv.x, 1.0 - v_uv.y); vec4 c = texture(u_post_color, rt_uv); vec3 tm = apply_tonemap(c.rgb, u_exposure); vec3 srgb = linear_to_srgb(tm); float luma = dot(srgb, vec3(0.299, 0.587, 0.114)); fragColor = vec4(srgb, luma); }\n"
  } else {
    "// Hardware sRGB target (SRGB8_ALPHA8) encodes sRGB once; shader emits display-linear RGB.\nvoid main() { vec2 rt_uv = vec2(v_uv.x, 1.0 - v_uv.y); vec4 c = texture(u_post_color, rt_uv); vec3 tm = apply_tonemap(c.rgb, u_exposure); float luma = dot(tm, vec3(0.299, 0.587, 0.114)); fragColor = vec4(tm, luma); }\n"
  }
  "#version 300 es\nprecision highp float;\n// Jenevelle v6 GLSL ES 3.00 Output Pass (operator=" +
  plan.tone_map_profile.operator.label() +
  ", mode=" +
  plan.output_encoding.mode.label() +
  ")\nuniform sampler2D u_post_color;\nuniform float u_exposure;\nin vec2 v_uv;\nout vec4 fragColor;\n" +
  glsl_tonemap_body(plan.tone_map_profile.operator) +
  glsl_srgb_tail
}

///|
fn build_shader_variant(
  kind : PostShaderVariantKind,
  enabled : Bool,
  wgsl_source : String,
  glsl_source : String,
  texture_binding_count : Int32,
) -> EmittedShaderVariant {
  let variant_id = kind.label()
  let wgsl_sha256 = sha256_utf8_hex(wgsl_source)
  let glsl_sha256 = sha256_utf8_hex(glsl_source)
  let combined_payload = variant_id +
    "|enabled=" +
    (if enabled { "1" } else { "0" }) +
    "|wgsl=" +
    wgsl_sha256 +
    "|glsl=" +
    glsl_sha256
  let combined_sha256 = sha256_utf8_hex(combined_payload)
  {
    variant_id,
    kind,
    enabled,
    wgsl_source,
    wgsl_sha256,
    glsl_source,
    glsl_sha256,
    combined_sha256,
    texture_binding_count,
  }
}

///|
fn check_gtao_not_stub(
  wgsl_src : String,
  glsl_src : String,
) -> Result[Unit, PostGraphError] {
  // Refuse legacy constant-1.0 SSAO stub patterns.
  if wgsl_src.contains("d * 0.0") ||
    wgsl_src.contains("abs(n.z) * 0.0") ||
    glsl_src.contains("d * 0.0") ||
    glsl_src.contains("abs(n.z) * 0.0") {
    return Err(
      ShaderStubRefused(
        variant_id="gtao_horizon_occlusion",
        reason="Constant-1.0 SSAO stub (d * 0.0 / abs(n.z) * 0.0) is forbidden; real Horizon-Based GTAO required",
      ),
    )
  }
  // Require genuine view-space position reconstruction and multi-angle horizon integration.
  if !wgsl_src.contains("reconstruct_view_pos") ||
    !wgsl_src.contains("gtao_integrate_slice") ||
    !glsl_src.contains("reconstruct_view_pos") ||
    !glsl_src.contains("gtao_integrate_slice") {
    return Err(
      ShaderStubRefused(
        variant_id="gtao_horizon_occlusion",
        reason="GTAO shader must reconstruct view-space position from depth and integrate multi-angle horizon occlusion",
      ),
    )
  }
  Ok(())
}

///|
/// Computes deterministic pure MoonBit FIPS 180-4 SHA-256 digests for every
/// shader stage inside `EmittedPostShaders` (`SWB6-037`).
pub fn EmittedPostShaders::digests(
  self : EmittedPostShaders,
) -> EmittedPostShaderDigests {
  let wgsl_bloom_bright_sha256 = sha256_utf8_hex(self.wgsl_bloom_bright)
  let wgsl_bloom_blur_sha256 = sha256_utf8_hex(self.wgsl_bloom_blur)
  let wgsl_output_tonemap_sha256 = sha256_utf8_hex(self.wgsl_output_tonemap)
  let wgsl_ssao_sha256 = sha256_utf8_hex(self.wgsl_ssao)
  let glsl_bloom_bright_sha256 = sha256_utf8_hex(self.glsl_bloom_bright)
  let glsl_bloom_blur_sha256 = sha256_utf8_hex(self.glsl_bloom_blur)
  let glsl_output_tonemap_sha256 = sha256_utf8_hex(self.glsl_output_tonemap)
  let glsl_ssao_sha256 = sha256_utf8_hex(self.glsl_ssao)
  let combined_sha256 = sha256_utf8_hex(
    wgsl_bloom_bright_sha256 +
    "|" +
    wgsl_bloom_blur_sha256 +
    "|" +
    wgsl_output_tonemap_sha256 +
    "|" +
    wgsl_ssao_sha256 +
    "|" +
    glsl_bloom_bright_sha256 +
    "|" +
    glsl_bloom_blur_sha256 +
    "|" +
    glsl_output_tonemap_sha256 +
    "|" +
    glsl_ssao_sha256,
  )
  {
    wgsl_bloom_bright_sha256,
    wgsl_bloom_blur_sha256,
    wgsl_output_tonemap_sha256,
    wgsl_ssao_sha256,
    glsl_bloom_bright_sha256,
    glsl_bloom_blur_sha256,
    glsl_output_tonemap_sha256,
    glsl_ssao_sha256,
    combined_sha256,
  }
}

///|
/// Emits paired WGSL and GLSL ES 3.00 fragment shaders from a validated
/// `PostPlan` (`SWB5-064`..`SWB5-067`, `SWB6-037`).
pub fn emit_post_shaders(
  plan : PostPlan,
) -> Result[EmittedPostShaders, PostGraphError] {
  match validate_tonemap_config(plan.tone_map_profile) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let bloom_enabled = if !plan.profile.hdr_enabled {
    false
  } else {
    match find_optional_decision(plan.optional_decisions, LinearBloom) {
      Some(d) => d.state == Enabled
      None => false
    }
  }
  let ssao_enabled = match
    find_optional_decision(plan.optional_decisions, Ssao) {
    Some(d) => d.state == Enabled
    None => false
  }
  let sdr_aa_method = match
    find_optional_decision(plan.optional_decisions, SdrAntiAliasing) {
    Some(d) =>
      if d.state == Enabled {
        if d.reason_code == "admitted_sdr_smaa" {
          Smaa
        } else {
          Fxaa
        }
      } else {
        None
      }
    None => None
  }

  let wgsl_bloom_bright = emit_wgsl_bloom_masked_bright()
  let wgsl_bloom_blur = emit_wgsl_bloom_blur()
  let wgsl_output_tonemap = emit_wgsl_output_tonemap(plan)
  let wgsl_ssao = emit_wgsl_gtao_shader()

  let glsl_bloom_bright = emit_glsl_bloom_masked_bright()
  let glsl_bloom_blur = emit_glsl_bloom_blur()
  let glsl_output_tonemap = emit_glsl_output_tonemap(plan)
  let glsl_ssao = emit_glsl_gtao_shader()

  let shaders : EmittedPostShaders = {
    backend: plan.backend,
    tone_map_operator: plan.tone_map_profile.operator,
    output_encoding: plan.output_encoding.mode,
    bloom_enabled,
    ssao_enabled,
    sdr_aa_method,
    wgsl_bloom_bright,
    wgsl_bloom_blur,
    wgsl_output_tonemap,
    wgsl_ssao,
    glsl_bloom_bright,
    glsl_bloom_blur,
    glsl_output_tonemap,
    glsl_ssao,
  }
  match validate_emitted_post_shaders(plan, shaders) {
    Err(e) => Err(e)
    Ok(_) => Ok(shaders)
  }
}

///|
/// Verifies emitted WGSL and GLSL ES 3.00 post shaders obey exact encoding,
/// single-sample Horizon-Based GTAO (no constant-1.0 stub), and coordinate/V
/// parity invariants (`SWB5-064`..`SWB5-067`, `SWB6-037`).
pub fn validate_emitted_post_shaders(
  plan : PostPlan,
  shaders : EmittedPostShaders,
) -> Result[Unit, PostGraphError] {
  // Never emit multisampled depth bindings in GTAO/SSAO shaders.
  if shaders.wgsl_ssao.contains("texture_depth_multisampled_2d") ||
    shaders.glsl_ssao.contains("sampler2DMS") {
    return Err(
      MsaaDepthBlitRefused(
        pass_id="ssao_shader",
        handle_id=-1,
        reason="SSAO/GTAO shader must not sample multisampled depth textures",
      ),
    )
  }
  // Reject constant-1.0 SSAO stubs (SWB6-037).
  match check_gtao_not_stub(shaders.wgsl_ssao, shaders.glsl_ssao) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  // Verify exact single-sRGB encoding alignment with plan.output_encoding.
  let wgsl_has_srgb = shaders.wgsl_output_tonemap.contains("linear_to_srgb(")
  let glsl_has_srgb = shaders.glsl_output_tonemap.contains("linear_to_srgb(")
  if plan.output_encoding.mode == HardwareSrgbTarget &&
    (wgsl_has_srgb || glsl_has_srgb) {
    return Err(
      DoubleSrgbEncodingHazard(target_format=plan.output_encoding.target_format),
    )
  }
  if plan.output_encoding.mode == ExplicitShaderSrgb &&
    (!wgsl_has_srgb || !glsl_has_srgb) {
    return Err(
      MissingSrgbEncodingHazard(
        target_format=plan.output_encoding.target_format,
      ),
    )
  }
  // Verify GLSL ES 3.00 render-target V conversion (`1.0 - v_uv.y`) is present once.
  if !shaders.glsl_output_tonemap.contains("1.0 - v_uv.y") ||
    !shaders.glsl_bloom_bright.contains("1.0 - v_uv.y") ||
    !shaders.glsl_ssao.contains("1.0 - v_uv.y") {
    return Err(
      CapabilityMismatch(
        pass_id="glsl_post_shader",
        reason="GLSL ES 3.00 post shaders must apply canonical render-target V flip once",
      ),
    )
  }
  // Verify WGSL uses canonical top-left V directly without extra flip.
  if shaders.wgsl_output_tonemap.contains("1.0 - uv.y") ||
    shaders.wgsl_ssao.contains("1.0 - uv.y") {
    return Err(
      CapabilityMismatch(
        pass_id="wgsl_post_shader",
        reason="WGSL post shaders must sample canonical top-left V directly",
      ),
    )
  }
  Ok(())
}

///|
fn compute_bundle_manifest_sha256(
  backend : RenderBackend,
  profile_kind : TargetProfileKind,
  tone_map_operator : ToneMapOperator,
  output_encoding : OutputEncodingMode,
  bloom_enabled : Bool,
  bloom_pass_count : Int32,
  variants : Array[EmittedShaderVariant],
) -> String {
  let sb = StringBuilder()
  sb.write_string("jenevelle.v6.postfx.shaders/1|backend=")
  sb.write_string(backend.label())
  sb.write_string("|profile=")
  sb.write_string(profile_kind.label())
  sb.write_string("|tonemap=")
  sb.write_string(tone_map_operator.label())
  sb.write_string("|encoding=")
  sb.write_string(output_encoding.label())
  sb.write_string("|bloom=")
  sb.write_string(if bloom_enabled { "1" } else { "0" })
  sb.write_string("|bloom_passes=")
  sb.write_string(bloom_pass_count.to_string())
  for v in variants {
    sb.write_string("|")
    sb.write_string(v.variant_id)
    sb.write_string(":")
    sb.write_string(if v.enabled { "1" } else { "0" })
    sb.write_string(":")
    sb.write_string(v.combined_sha256)
  }
  sha256_utf8_hex(sb.to_string())
}

///|
/// Emits the full production WGSL + GLSL ES 3.00 post-processing shader bundle
/// with pure MoonBit FIPS 180-4 SHA-256 digests per variant (`SWB6-037`,
/// `SWB6-056`..`SWB6-063`). Strictly refuses bloom on 8-bit `RGBA8` LDR targets.
pub fn emit_post_shader_bundle(
  plan : PostPlan,
  config~ : PostShaderBundleConfig = PostShaderBundleConfig::default_for_plan(
    plan,
  ),
) -> Result[EmittedPostShaderBundle, PostGraphError] {
  match validate_tonemap_config(plan.tone_map_profile) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if plan.output_encoding.srgb_encode_count > 1 {
    return Err(
      DoubleSrgbEncodingHazard(target_format=plan.output_encoding.target_format),
    )
  }
  if plan.output_encoding.srgb_encode_count < 1 {
    return Err(
      MissingSrgbEncodingHazard(
        target_format=plan.output_encoding.target_format,
      ),
    )
  }
  let hdr_enabled = plan.profile.hdr_enabled &&
    plan.profile.color_format.is_hdr_color()
  if !hdr_enabled && config.bloom_enabled {
    return Err(
      BloomOnLdrTargetRefused(
        pass_id="bloom_masked_bright",
        format=plan.profile.color_format,
        reason="Selective HDR bloom is strictly forbidden on 8-bit LDR fallback targets (SWB6-056)",
      ),
    )
  }
  if config.outline_enabled &&
    (config.outline_width_px < 1 || config.outline_width_px > 8) {
    return Err(
      CapabilityMismatch(
        pass_id="stable_id_outline",
        reason="Stable-ID silhouette outline width must be within 1..8 pixels",
      ),
    )
  }
  if config.lut_3d_enabled {
    match config.lut_domain {
      SceneLinearHdr | DisplayLinearSrgb | DisplayEncodedSrgb => ()
      _ =>
        return Err(
          CapabilityMismatch(
            pass_id="color_grading_lut3d",
            reason="3D color grading LUT requires a color domain (scene_linear_hdr, display_linear_srgb, or display_encoded_srgb)",
          ),
        )
    }
  }
  let bloom_enabled = hdr_enabled && config.bloom_enabled
  let variants : Array[EmittedShaderVariant] = []
  // 1. Horizon-Based GTAO (SWB6-037)
  variants.push(
    build_shader_variant(
      GtaoHorizonOcclusion,
      config.gtao_enabled,
      emit_wgsl_gtao_shader(),
      emit_glsl_gtao_shader(),
      2,
    ),
  )
  // 2. Selective Masked Linear HDR Bloom (SWB6-056): strictly 0 passes emitted on RGBA8 LDR!
  let mut bloom_pass_count : Int32 = 0
  if bloom_enabled {
    variants.push(
      build_shader_variant(
        BloomMaskedBright,
        true,
        emit_wgsl_bloom_masked_bright(),
        emit_glsl_bloom_masked_bright(),
        2,
      ),
    )
    variants.push(
      build_shader_variant(
        BloomDownsample,
        true,
        emit_wgsl_bloom_downsample(),
        emit_glsl_bloom_downsample(),
        1,
      ),
    )
    variants.push(
      build_shader_variant(
        BloomSeparableBlur,
        true,
        emit_wgsl_bloom_blur(),
        emit_glsl_bloom_blur(),
        1,
      ),
    )
    variants.push(
      build_shader_variant(
        BloomUpsample,
        true,
        emit_wgsl_bloom_upsample(),
        emit_glsl_bloom_upsample(),
        1,
      ),
    )
    bloom_pass_count = 4
  }
  // 3. Three-Pass SMAA (SWB6-057)
  variants.push(
    build_shader_variant(
      SmaaEdgeDetect,
      config.smaa_enabled,
      emit_wgsl_smaa_edge_detect(),
      emit_glsl_smaa_edge_detect(),
      1,
    ),
  )
  variants.push(
    build_shader_variant(
      SmaaBlendWeights,
      config.smaa_enabled,
      emit_wgsl_smaa_blend_weights(),
      emit_glsl_smaa_blend_weights(),
      3,
    ),
  )
  variants.push(
    build_shader_variant(
      SmaaNeighborhoodBlend,
      config.smaa_enabled,
      emit_wgsl_smaa_neighborhood_blend(),
      emit_glsl_smaa_neighborhood_blend(),
      2,
    ),
  )
  // 4. Temporal AA / TRAA (SWB6-058)
  variants.push(
    build_shader_variant(
      TemporalReprojectionAa,
      config.traa_enabled,
      emit_wgsl_traa(),
      emit_glsl_traa(),
      4,
    ),
  )
  // 5. Screen-Space Reflections / SSR (SWB6-059)
  variants.push(
    build_shader_variant(
      ScreenSpaceReflections,
      config.ssr_enabled,
      emit_wgsl_ssr(),
      emit_glsl_ssr(),
      4,
    ),
  )
  // 6. Depth of Field / DOF (SWB6-060)
  variants.push(
    build_shader_variant(
      DepthOfFieldCoc,
      config.dof_enabled,
      emit_wgsl_dof_coc(),
      emit_glsl_dof_coc(),
      1,
    ),
  )
  variants.push(
    build_shader_variant(
      DepthOfFieldBokeh,
      config.dof_enabled,
      emit_wgsl_dof_bokeh(),
      emit_glsl_dof_bokeh(),
      2,
    ),
  )
  // 7. Stable-ID Silhouette Outline (SWB6-061)
  variants.push(
    build_shader_variant(
      StableIdOutline,
      config.outline_enabled,
      emit_wgsl_stable_id_outline(config.outline_width_px),
      emit_glsl_stable_id_outline(config.outline_width_px),
      3,
    ),
  )
  // 8. 3D Color Grading LUT (SWB6-062)
  variants.push(
    build_shader_variant(
      ColorGradingLut3d,
      config.lut_3d_enabled,
      emit_wgsl_lut3d(config.lut_domain),
      emit_glsl_lut3d(config.lut_domain),
      2,
    ),
  )
  // 9. Single-Encode Tone Mapping + FXAA 3.11 (SWB6-063)
  variants.push(
    build_shader_variant(
      OutputToneMap,
      true,
      emit_wgsl_output_tonemap(plan),
      emit_glsl_output_tonemap(plan),
      1,
    ),
  )
  variants.push(
    build_shader_variant(
      Fxaa311Quality,
      config.fxaa_enabled,
      emit_wgsl_fxaa_311(),
      emit_glsl_fxaa_311(),
      1,
    ),
  )

  let manifest_sha256 = compute_bundle_manifest_sha256(
    plan.backend,
    plan.profile.kind,
    plan.tone_map_profile.operator,
    plan.output_encoding.mode,
    bloom_enabled,
    bloom_pass_count,
    variants,
  )
  let bundle : EmittedPostShaderBundle = {
    backend: plan.backend,
    profile_kind: plan.profile.kind,
    hdr_enabled,
    bloom_enabled,
    bloom_pass_count,
    tone_map_operator: plan.tone_map_profile.operator,
    output_encoding: plan.output_encoding.mode,
    srgb_encode_count: plan.output_encoding.srgb_encode_count,
    lut_domain: config.lut_domain,
    outline_width_px: config.outline_width_px,
    variants,
    manifest_sha256,
  }
  match validate_post_shader_bundle(plan, bundle) {
    Err(e) => Err(e)
    Ok(_) => Ok(bundle)
  }
}

///|
/// Finds a specific emitted shader variant in a production bundle by kind.
pub fn EmittedPostShaderBundle::find_variant(
  self : EmittedPostShaderBundle,
  kind : PostShaderVariantKind,
) -> EmittedShaderVariant? {
  for v in self.variants {
    if v.kind == kind {
      return Some(v)
    }
  }
  None
}

///|
/// Returns the count of enabled shader variants in the bundle.
pub fn EmittedPostShaderBundle::enabled_variant_count(
  self : EmittedPostShaderBundle,
) -> Int32 {
  let mut count : Int32 = 0
  for v in self.variants {
    if v.enabled {
      count = count + 1
    }
  }
  count
}

///|
/// Verifies every variant's WGSL, GLSL, combined, and manifest SHA-256 digests
/// against live recomputation (`SWB6-037`).
pub fn EmittedPostShaderBundle::verify_all_digests(
  self : EmittedPostShaderBundle,
) -> Bool {
  for v in self.variants {
    if !verify_shader_digest(v.wgsl_source, v.wgsl_sha256) {
      return false
    }
    if !verify_shader_digest(v.glsl_source, v.glsl_sha256) {
      return false
    }
    let expected_combined = sha256_utf8_hex(
      v.variant_id +
      "|enabled=" +
      (if v.enabled { "1" } else { "0" }) +
      "|wgsl=" +
      v.wgsl_sha256 +
      "|glsl=" +
      v.glsl_sha256,
    )
    if v.combined_sha256 != expected_combined {
      return false
    }
  }
  let expected_manifest = compute_bundle_manifest_sha256(
    self.backend,
    self.profile_kind,
    self.tone_map_operator,
    self.output_encoding,
    self.bloom_enabled,
    self.bloom_pass_count,
    self.variants,
  )
  self.manifest_sha256 == expected_manifest
}

///|
/// Validates an emitted production post-shader bundle against all `SWB6-037`
/// and `SWB6-056`..`SWB6-063` invariants: live SHA-256 digest identity, GTAO
/// non-stub enforcement, single-sample depth, zero bloom on 8-bit LDR, single
/// sRGB encoding, V-flip parity, and texture binding budget `<= 4`.
pub fn validate_post_shader_bundle(
  plan : PostPlan,
  bundle : EmittedPostShaderBundle,
) -> Result[Unit, PostGraphError] {
  let hdr_enabled = plan.profile.hdr_enabled &&
    plan.profile.color_format.is_hdr_color()
  if !hdr_enabled && (bundle.bloom_enabled || bundle.bloom_pass_count != 0) {
    return Err(
      BloomOnLdrTargetRefused(
        pass_id="bloom_bundle",
        format=plan.profile.color_format,
        reason="Bloom must have 0 passes and remain disabled on 8-bit LDR targets",
      ),
    )
  }
  let mut counted_bloom : Int32 = 0
  let mut saw_gtao = false
  let mut saw_output = false
  for v in bundle.variants {
    if v.texture_binding_count > V5_POSTFX_PASS_DESCRIPTOR_MAX_TEXTURES {
      return Err(
        PassDescriptorTextureBudgetExceeded(
          pass_id=v.variant_id,
          count=v.texture_binding_count,
          limit=V5_POSTFX_PASS_DESCRIPTOR_MAX_TEXTURES,
        ),
      )
    }
    if v.kind.is_bloom_variant() {
      if !hdr_enabled {
        return Err(
          BloomOnLdrTargetRefused(
            pass_id=v.variant_id,
            format=plan.profile.color_format,
            reason="Bloom shader variant emitted on non-HDR LDR target",
          ),
        )
      }
      if v.enabled {
        counted_bloom = counted_bloom + 1
      }
    }
    // Live SHA-256 digest verification (SWB6-037).
    let actual_wgsl = sha256_utf8_hex(v.wgsl_source)
    if !is_valid_sha256_hex(v.wgsl_sha256) || actual_wgsl != v.wgsl_sha256 {
      return Err(
        ShaderDigestMismatch(
          variant_id=v.variant_id + ":wgsl",
          expected_sha256=v.wgsl_sha256,
          actual_sha256=actual_wgsl,
        ),
      )
    }
    let actual_glsl = sha256_utf8_hex(v.glsl_source)
    if !is_valid_sha256_hex(v.glsl_sha256) || actual_glsl != v.glsl_sha256 {
      return Err(
        ShaderDigestMismatch(
          variant_id=v.variant_id + ":glsl",
          expected_sha256=v.glsl_sha256,
          actual_sha256=actual_glsl,
        ),
      )
    }
    let actual_combined = sha256_utf8_hex(
      v.variant_id +
      "|enabled=" +
      (if v.enabled { "1" } else { "0" }) +
      "|wgsl=" +
      v.wgsl_sha256 +
      "|glsl=" +
      v.glsl_sha256,
    )
    if actual_combined != v.combined_sha256 {
      return Err(
        ShaderDigestMismatch(
          variant_id=v.variant_id + ":combined",
          expected_sha256=v.combined_sha256,
          actual_sha256=actual_combined,
        ),
      )
    }
    // V-flip parity on every emitted variant.
    if !v.glsl_source.contains("1.0 - v_uv.y") {
      return Err(
        CapabilityMismatch(
          pass_id=v.variant_id,
          reason="GLSL ES 3.00 post shader missing canonical 1.0 - v_uv.y render-target flip",
        ),
      )
    }
    if v.wgsl_source.contains("1.0 - uv.y") {
      return Err(
        CapabilityMismatch(
          pass_id=v.variant_id,
          reason="WGSL post shader must not apply an extra 1.0 - uv.y flip",
        ),
      )
    }
    // Variant-specific invariants.
    match v.kind {
      GtaoHorizonOcclusion => {
        saw_gtao = true
        if v.wgsl_source.contains("texture_depth_multisampled_2d") ||
          v.glsl_source.contains("sampler2DMS") {
          return Err(
            MsaaDepthBlitRefused(
              pass_id=v.variant_id,
              handle_id=-1,
              reason="GTAO shader must not sample multisampled depth textures",
            ),
          )
        }
        match check_gtao_not_stub(v.wgsl_source, v.glsl_source) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
      }
      OutputToneMap => {
        saw_output = true
        let wgsl_srgb = v.wgsl_source.contains("linear_to_srgb(")
        let glsl_srgb = v.glsl_source.contains("linear_to_srgb(")
        if plan.output_encoding.mode == HardwareSrgbTarget &&
          (wgsl_srgb || glsl_srgb) {
          return Err(
            DoubleSrgbEncodingHazard(
              target_format=plan.output_encoding.target_format,
            ),
          )
        }
        if plan.output_encoding.mode == ExplicitShaderSrgb &&
          (!wgsl_srgb || !glsl_srgb) {
          return Err(
            MissingSrgbEncodingHazard(
              target_format=plan.output_encoding.target_format,
            ),
          )
        }
      }
      _ => ()
    }
  }
  if !saw_gtao || !saw_output {
    return Err(
      CapabilityMismatch(
        pass_id="shader_bundle",
        reason="Production post shader bundle must include GTAO and OutputToneMap variants",
      ),
    )
  }
  if counted_bloom != bundle.bloom_pass_count {
    return Err(
      BloomPyramidHazard(
        pass_id="shader_bundle",
        reason="Declared bloom_pass_count does not match emitted enabled bloom variants",
      ),
    )
  }
  let expected_manifest = compute_bundle_manifest_sha256(
    bundle.backend,
    bundle.profile_kind,
    bundle.tone_map_operator,
    bundle.output_encoding,
    bundle.bloom_enabled,
    bundle.bloom_pass_count,
    bundle.variants,
  )
  if bundle.manifest_sha256 != expected_manifest {
    return Err(
      ShaderDigestMismatch(
        variant_id="post_shader_bundle_manifest",
        expected_sha256=bundle.manifest_sha256,
        actual_sha256=expected_manifest,
      ),
    )
  }
  Ok(())
}
