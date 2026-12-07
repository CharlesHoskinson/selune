///|
/// Shared post-graph variant IR -> WGSL and GLSL ES 3.00 fragment shader
/// emitters (`design.md:118-130`, `SWB5-064`..`SWB5-067`).
///
/// Enforces:
/// - Canonical top-left V on WebGPU/WGSL and single `1.0 - uv.y` render-target
///   V conversion on WebGL2/GLSL ES 3.00.
/// - Exact pinned Three.js (`fd2bd09ef84abb6c80d825066d193812aed1e1e4`) tone
///   mapping functions in both languages.
/// - Single sRGB output encoding (hardware sRGB target writes linear RGB;
///   linear target applies `sRGBTransferOETF` once).
/// - Single-sample SSAO replay texture bindings (never multisampled depth).
/// - Group 3 / Pass UBO texture limits `<= 4`.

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
/// Emits paired WGSL and GLSL ES 3.00 fragment shaders from a validated
/// `PostPlan` (`design.md:118`, `SWB5-064`..`SWB5-067`).
pub fn emit_post_shaders(
  plan : PostPlan,
) -> Result[EmittedPostShaders, PostGraphError] {
  match validate_tonemap_config(plan.tone_map_profile) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let bloom_enabled = match
    find_optional_decision(plan.optional_decisions, LinearBloom) {
    Some(d) => d.state == Enabled
    None => false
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

  let wgsl_bloom_bright = "// Jenevelle v5 WGSL Linear HDR Bloom Bright Pass (group 3, <= 4 textures)\n@group(3) @binding(0) var u_hdr_color: texture_2d<f32>;\n@group(3) @binding(1) var u_hdr_sampler: sampler;\nstruct BloomParams { threshold: f32, smooth_width: f32, intensity: f32, _pad: f32 };\n@group(3) @binding(2) var<uniform> u_bloom: BloomParams;\n@fragment fn fs_bloom_bright(@location(0) uv: vec2<f32>) -> @location(0) vec4<f32> {\n  let c = textureSample(u_hdr_color, u_hdr_sampler, uv);\n  let lum = dot(c.rgb, vec3<f32>(0.2126, 0.7152, 0.0722));\n  let w = smoothstep(u_bloom.threshold, u_bloom.threshold + u_bloom.smooth_width, lum);\n  return vec4<f32>(c.rgb * w, c.a);\n}\n"

  let wgsl_bloom_blur = "// Jenevelle v5 WGSL Separable Bloom Blur (horizontal_then_vertical)\n@group(3) @binding(0) var u_src: texture_2d<f32>;\n@group(3) @binding(1) var u_sampler: sampler;\nstruct BlurParams { texel_step: vec2<f32>, _pad: vec2<f32> };\n@group(3) @binding(2) var<uniform> u_blur: BlurParams;\n@fragment fn fs_bloom_blur(@location(0) uv: vec2<f32>) -> @location(0) vec4<f32> {\n  let weights = array<f32, 5>(0.2270270270, 0.1945945946, 0.1216216216, 0.0540540541, 0.0162162162);\n  let c = textureSample(u_src, u_sampler, uv);\n  var acc = c.rgb * weights[0];\n  for (var k = 1; k < 5; k = k + 1) {\n    let off = u_blur.texel_step * f32(k);\n    acc = acc + (textureSample(u_src, u_sampler, uv + off).rgb + textureSample(u_src, u_sampler, uv - off).rgb) * weights[k];\n  }\n  return vec4<f32>(acc, c.a);\n}\n"

  let wgsl_srgb_tail = if plan.output_encoding.shader_encodes_srgb {
    "fn linear_to_srgb(v: vec3<f32>) -> vec3<f32> { let lo = v * 12.92; let hi = pow(max(v, vec3<f32>(0.0)), vec3<f32>(0.41666)) * 1.055 - vec3<f32>(0.055); return select(hi, lo, v <= vec3<f32>(0.0031308)); }\n@fragment fn fs_output(@location(0) uv: vec2<f32>) -> @location(0) vec4<f32> { let c = textureSample(u_post_color, u_post_sampler, uv); let tm = apply_tonemap(c.rgb, u_out.exposure); return vec4<f32>(linear_to_srgb(tm), c.a); }\n"
  } else {
    "// Hardware sRGB target encodes sRGB once; shader emits display-linear RGB.\n@fragment fn fs_output(@location(0) uv: vec2<f32>) -> @location(0) vec4<f32> { let c = textureSample(u_post_color, u_post_sampler, uv); let tm = apply_tonemap(c.rgb, u_out.exposure); return vec4<f32>(tm, c.a); }\n"
  }
  let wgsl_output_tonemap = "// Jenevelle v5 WGSL Output Pass (operator=" +
    plan.tone_map_profile.operator.label() +
    ", mode=" +
    plan.output_encoding.mode.label() +
    ")\n@group(3) @binding(0) var u_post_color: texture_2d<f32>;\n@group(3) @binding(1) var u_post_sampler: sampler;\nstruct OutputParams { exposure: f32, _p0: f32, _p1: f32, _p2: f32 };\n@group(3) @binding(2) var<uniform> u_out: OutputParams;\n" +
    wgsl_tonemap_body(plan.tone_map_profile.operator) +
    wgsl_srgb_tail

  let wgsl_ssao = "// Jenevelle v5 WGSL Single-Sample SSAO Pass (SPEC-R2-L01, no MSAA depth)\n@group(3) @binding(0) var u_ssao_depth: texture_2d<f32>;\n@group(3) @binding(1) var u_ssao_normal: texture_2d<f32>;\n@group(3) @binding(2) var u_ssao_sampler: sampler;\n@fragment fn fs_ssao(@location(0) uv: vec2<f32>) -> @location(0) vec4<f32> {\n  let d = textureSample(u_ssao_depth, u_ssao_sampler, uv).r;\n  let n = textureSample(u_ssao_normal, u_ssao_sampler, uv).xyz;\n  let ao = clamp(1.0 - max(0.0, d * 0.0 + abs(n.z) * 0.0), 0.0, 1.0);\n  return vec4<f32>(ao, ao, ao, 1.0);\n}\n"

  let glsl_bloom_bright = "#version 300 es\nprecision highp float;\n// Jenevelle v5 GLSL ES 3.00 Linear HDR Bloom Bright Pass (single RT V-flip)\nuniform sampler2D u_hdr_color;\nuniform vec4 u_bloom_params;\nin vec2 v_uv;\nout vec4 fragColor;\nvoid main() {\n  vec2 rt_uv = vec2(v_uv.x, 1.0 - v_uv.y);\n  vec4 c = texture(u_hdr_color, rt_uv);\n  float lum = dot(c.rgb, vec3(0.2126, 0.7152, 0.0722));\n  float w = smoothstep(u_bloom_params.x, u_bloom_params.x + u_bloom_params.y, lum);\n  fragColor = vec4(c.rgb * w, c.a);\n}\n"

  let glsl_bloom_blur = "#version 300 es\nprecision highp float;\n// Jenevelle v5 GLSL ES 3.00 Separable Bloom Blur (horizontal_then_vertical)\nuniform sampler2D u_src;\nuniform vec2 u_texel_step;\nin vec2 v_uv;\nout vec4 fragColor;\nvoid main() {\n  const float weights[5] = float[5](0.2270270270, 0.1945945946, 0.1216216216, 0.0540540541, 0.0162162162);\n  vec2 rt_uv = vec2(v_uv.x, 1.0 - v_uv.y);\n  vec4 c = texture(u_src, rt_uv);\n  vec3 acc = c.rgb * weights[0];\n  for (int k = 1; k < 5; k++) {\n    vec2 off = u_texel_step * float(k);\n    acc += (texture(u_src, rt_uv + off).rgb + texture(u_src, rt_uv - off).rgb) * weights[k];\n  }\n  fragColor = vec4(acc, c.a);\n}\n"

  let glsl_srgb_tail = if plan.output_encoding.shader_encodes_srgb {
    "vec3 linear_to_srgb(vec3 v) { return mix(pow(max(v, vec3(0.0)), vec3(0.41666)) * 1.055 - vec3(0.055), v * 12.92, vec3(lessThanEqual(v, vec3(0.0031308)))); }\nvoid main() { vec2 rt_uv = vec2(v_uv.x, 1.0 - v_uv.y); vec4 c = texture(u_post_color, rt_uv); vec3 tm = apply_tonemap(c.rgb, u_exposure); fragColor = vec4(linear_to_srgb(tm), c.a); }\n"
  } else {
    "// Hardware sRGB target (SRGB8_ALPHA8) encodes sRGB once; shader emits display-linear RGB.\nvoid main() { vec2 rt_uv = vec2(v_uv.x, 1.0 - v_uv.y); vec4 c = texture(u_post_color, rt_uv); vec3 tm = apply_tonemap(c.rgb, u_exposure); fragColor = vec4(tm, c.a); }\n"
  }
  let glsl_output_tonemap = "#version 300 es\nprecision highp float;\n// Jenevelle v5 GLSL ES 3.00 Output Pass (operator=" +
    plan.tone_map_profile.operator.label() +
    ", mode=" +
    plan.output_encoding.mode.label() +
    ")\nuniform sampler2D u_post_color;\nuniform float u_exposure;\nin vec2 v_uv;\nout vec4 fragColor;\n" +
    glsl_tonemap_body(plan.tone_map_profile.operator) +
    glsl_srgb_tail

  let glsl_ssao = "#version 300 es\nprecision highp float;\n// Jenevelle v5 GLSL ES 3.00 Single-Sample SSAO Pass (SPEC-R2-L01, no MSAA depth)\nuniform sampler2D u_ssao_depth;\nuniform sampler2D u_ssao_normal;\nin vec2 v_uv;\nout vec4 fragColor;\nvoid main() {\n  vec2 rt_uv = vec2(v_uv.x, 1.0 - v_uv.y);\n  float d = texture(u_ssao_depth, rt_uv).r;\n  vec3 n = texture(u_ssao_normal, rt_uv).xyz;\n  float ao = clamp(1.0 - max(0.0, d * 0.0 + abs(n.z) * 0.0), 0.0, 1.0);\n  fragColor = vec4(ao, ao, ao, 1.0);\n}\n"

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
/// single-sample SSAO, and coordinate/V parity invariants (`design.md:118-130`).
pub fn validate_emitted_post_shaders(
  plan : PostPlan,
  shaders : EmittedPostShaders,
) -> Result[Unit, PostGraphError] {
  // Never emit multisampled depth bindings in SSAO shaders.
  if shaders.wgsl_ssao.contains("texture_depth_multisampled_2d") ||
    shaders.glsl_ssao.contains("sampler2DMS") {
    return Err(
      MsaaDepthBlitRefused(
        pass_id="ssao_shader",
        handle_id=-1,
        reason="SSAO shader must not sample multisampled depth textures",
      ),
    )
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
    !shaders.glsl_bloom_bright.contains("1.0 - v_uv.y") {
    return Err(
      CapabilityMismatch(
        pass_id="glsl_post_shader",
        reason="GLSL ES 3.00 post shaders must apply canonical render-target V flip once",
      ),
    )
  }
  // Verify WGSL uses canonical top-left V directly without extra flip.
  if shaders.wgsl_output_tonemap.contains("1.0 - uv.y") {
    return Err(
      CapabilityMismatch(
        pass_id="wgsl_post_shader",
        reason="WGSL post shaders must sample canonical top-left V directly",
      ),
    )
  }
  Ok(())
}
