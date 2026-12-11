///|
/// Canonical dual-backend WGSL and GLSL ES 3.00 parallax shader emitter,
/// dedicated post-composition single-encode sRGB display-transfer shaders,
/// 64-byte layer uniform packer, and v5 render ABI validator
/// (`SWBP-037`, `SWBP-039`, `P2D-R1-H06`).

///|
fn push_u32_le(out : Array[Byte], v : UInt) -> Unit {
  out.push((v & 0xFFU).to_byte())
  out.push(((v >> 8) & 0xFFU).to_byte())
  out.push(((v >> 16) & 0xFFU).to_byte())
  out.push(((v >> 24) & 0xFFU).to_byte())
}

///|
fn push_f32_le(
  out : Array[Byte],
  field : String,
  v : Double,
) -> Result[Unit, ParallaxError] {
  match @v5_shader.canonical_f32_from_double(field, v) {
    Err(_) => Err(NonFiniteInput(field~))
    Ok(f) => {
      push_u32_le(out, f.reinterpret_as_uint())
      Ok(())
    }
  }
}

///|
/// Packs one 64-byte (`4 x vec4<f32>`) `ParallaxLayerUniforms` record in
/// little-endian IEEE 754 float32 matching both WGSL group(1)/binding(0) and
/// GLSL ES 3.00 std140 UBO binding point 4 (`v5_shader` ABI).
pub fn pack_parallax_layer_ubo(
  local_x : Double,
  local_y : Double,
  draw_w : Double,
  draw_h : Double,
  uv_off_x : Double,
  uv_off_y : Double,
  uv_scale_x : Double,
  uv_scale_y : Double,
  haze_amount : Double,
  haze_mist : Double,
  haze_strength : Double,
  haze_mode : HazeRowMode,
  art_top : Int,
  art_bottom : Int,
  art_height : Int,
  repeat_flags : Int,
) -> Result[Bytes, ParallaxError] {
  let out : Array[Byte] = []
  let vals : Array[(String, Double)] = [
    ("local_x", local_x),
    ("local_y", local_y),
    ("draw_w", draw_w),
    ("draw_h", draw_h),
    ("uv_off_x", uv_off_x),
    ("uv_off_y", uv_off_y),
    ("uv_scale_x", uv_scale_x),
    ("uv_scale_y", uv_scale_y),
    ("haze_amount", haze_amount),
    ("haze_mist", haze_mist),
    ("haze_strength", haze_strength),
    ("haze_mode", haze_mode.code().to_double()),
    ("art_top", art_top.to_double()),
    ("art_bottom", art_bottom.to_double()),
    ("art_height", art_height.to_double()),
    ("repeat_flags", repeat_flags.to_double()),
  ]
  for pair in vals {
    let (name, v) = pair
    match push_f32_le(out, name, v) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
  }
  Ok(Bytes::from_array(out))
}

///|
fn wgsl_parallax_vertex_source() -> String {
  let src =
    #|// Jenevelle v5 Parallax Layer Vertex Shader (WGSL, linear working space, v5 ABI)
    #|struct ParallaxFrameUniforms {
    #|  viewport_inv : vec4<f32>, // (width, height, 1/width, 1/height)
    #|  sky_meta : vec4<f32>,     // (sky_lut_height, origin_v_flip, reserved_linear_only, clip_z)
    #|  reserved0 : vec4<f32>,
    #|  reserved1 : vec4<f32>,
    #|};
    #|struct ParallaxLayerUniforms {
    #|  quad_rect_px : vec4<f32>,   // offset 0: (local_x, local_y, draw_w, draw_h)
    #|  uv_phase_scale : vec4<f32>, // offset 16: (uv_off_x, uv_off_y, uv_scale_x, uv_scale_y)
    #|  haze_params : vec4<f32>,    // offset 32: (amount, mist, strength, mode_code)
    #|  bounds_flags : vec4<f32>,   // offset 48: (art_top, art_bottom, art_height, repeat_flags)
    #|};
    #|@group(0) @binding(0) var<uniform> u_frame : ParallaxFrameUniforms;
    #|@group(1) @binding(0) var<uniform> u_layer : ParallaxLayerUniforms;
    #|struct VsOut {
    #|  @builtin(position) pos : vec4<f32>,
    #|  @location(0) local_uv : vec2<f32>,
    #|  @location(1) screen_px : vec2<f32>,
    #|};
    #|@vertex
    #|fn vs_main(@builtin(vertex_index) vid : u32) -> VsOut {
    #|  var corners = array<vec2<f32>, 6>(
    #|    vec2<f32>(0.0, 0.0), vec2<f32>(1.0, 0.0), vec2<f32>(0.0, 1.0),
    #|    vec2<f32>(0.0, 1.0), vec2<f32>(1.0, 0.0), vec2<f32>(1.0, 1.0)
    #|  );
    #|  let c = corners[vid];
    #|  let px = u_layer.quad_rect_px.xy + c * u_layer.quad_rect_px.zw;
    #|  let ndc_x = (px.x * u_frame.viewport_inv.z) * 2.0 - 1.0;
    #|  let ndc_y = 1.0 - (px.y * u_frame.viewport_inv.w) * 2.0;
    #|  var out : VsOut;
    #|  out.pos = vec4<f32>(ndc_x, ndc_y, u_frame.sky_meta.w, 1.0);
    #|  out.local_uv = c;
    #|  out.screen_px = px;
    #|  return out;
    #|}
  src
}

///|
/// Strictly linear-space premultiplied output (`P2D-R1-H06`): NEVER applies
/// sRGB transfer before source-over alpha composition.
fn wgsl_parallax_fragment_source() -> String {
  let src =
    #|// Jenevelle v5 Parallax Layer Fragment Shader (WGSL, strictly linear premultiplied output)
    #|struct ParallaxFrameUniforms {
    #|  viewport_inv : vec4<f32>,
    #|  sky_meta : vec4<f32>,
    #|  reserved0 : vec4<f32>,
    #|  reserved1 : vec4<f32>,
    #|};
    #|struct ParallaxLayerUniforms {
    #|  quad_rect_px : vec4<f32>,
    #|  uv_phase_scale : vec4<f32>,
    #|  haze_params : vec4<f32>,
    #|  bounds_flags : vec4<f32>,
    #|};
    #|@group(0) @binding(0) var<uniform> u_frame : ParallaxFrameUniforms;
    #|@group(1) @binding(0) var<uniform> u_layer : ParallaxLayerUniforms;
    #|@group(2) @binding(0) var t_layer : texture_2d<f32>;
    #|@group(2) @binding(1) var s_nearest : sampler;
    #|@group(2) @binding(2) var t_sky_lut : texture_2d<f32>;
    #|@group(2) @binding(3) var s_sky_nearest : sampler;
    #|@fragment
    #|fn fs_main(@location(0) local_uv : vec2<f32>, @location(1) screen_px : vec2<f32>) -> @location(0) vec4<f32> {
    #|  let flags = i32(u_layer.bounds_flags.w + 0.5);
    #|  var uv = u_layer.uv_phase_scale.xy + local_uv * u_layer.uv_phase_scale.zw;
    #|  if ((flags & 1) != 0) { uv.x = uv.x - floor(uv.x); }
    #|  if ((flags & 2) != 0) { uv.y = uv.y - floor(uv.y); }
    #|  let src = textureSampleLevel(t_layer, s_nearest, uv, 0.0);
    #|  let mode = i32(u_layer.haze_params.w + 0.5);
    #|  var rgb = src.rgb;
    #|  if (mode != 0) {
    #|    let art_top = u_layer.bounds_flags.x;
    #|    let art_bottom = max(u_layer.bounds_flags.y, art_top + 1.0);
    #|    let art_h = max(u_layer.bounds_flags.z, 1.0);
    #|    let art_row_v = select(clamp(local_uv.y, 0.0, 0.999999), clamp(uv.y, 0.0, 0.999999), (flags & 2) != 0);
    #|    let art_row = floor(art_row_v * art_h);
    #|    let y_grad = clamp((art_row + 0.5 - art_top) / (art_bottom - art_top), 0.0, 1.0);
    #|    let amount = clamp(u_layer.haze_params.x, 0.0, 1.0);
    #|    let mist = clamp(u_layer.haze_params.y, 0.0, 1.0);
    #|    let strength = clamp(u_layer.haze_params.z, 0.0, 1.0);
    #|    let k = strength * clamp(amount + mist * y_grad, 0.0, 1.0);
    #|    if (k > 0.0) {
    #|      let sky_h = max(u_frame.sky_meta.x, 1.0);
    #|      let sky_row = select(art_row, floor(clamp(screen_px.y, 0.0, sky_h - 1.0)), mode == 2);
    #|      let sky_v = (clamp(sky_row, 0.0, sky_h - 1.0) + 0.5) / sky_h;
    #|      let sky_rgb = textureSampleLevel(t_sky_lut, s_sky_nearest, vec2<f32>(0.5, sky_v), 0.0).rgb;
    #|      if ((amount >= 1.0 && strength >= 1.0) || k >= 1.0) {
    #|        rgb = sky_rgb;
    #|      } else {
    #|        rgb = mix(src.rgb, sky_rgb, k);
    #|      }
    #|    }
    #|  }
    #|  return vec4<f32>(rgb * src.a, src.a);
    #|}
  src
}

///|
/// Dedicated post-composition display transfer vertex shader (WGSL, `P2D-R1-H06`).
fn wgsl_parallax_display_vertex_source() -> String {
  let src =
    #|// Jenevelle v5 Parallax Final Display-Transfer Vertex Shader (WGSL)
    #|struct DispOut {
    #|  @builtin(position) pos : vec4<f32>,
    #|  @location(0) uv : vec2<f32>,
    #|};
    #|@vertex
    #|fn vs_display(@builtin(vertex_index) vid : u32) -> DispOut {
    #|  var corners = array<vec2<f32>, 6>(
    #|    vec2<f32>(0.0, 0.0), vec2<f32>(1.0, 0.0), vec2<f32>(0.0, 1.0),
    #|    vec2<f32>(0.0, 1.0), vec2<f32>(1.0, 0.0), vec2<f32>(1.0, 1.0)
    #|  );
    #|  let c = corners[vid];
    #|  var out : DispOut;
    #|  out.pos = vec4<f32>(c.x * 2.0 - 1.0, 1.0 - c.y * 2.0, 0.0, 1.0);
    #|  out.uv = c;
    #|  return out;
    #|}
  src
}

///|
/// Dedicated post-composition single-encode sRGB display fragment shader (WGSL, `SWBP-037`, `P2D-R1-H06`).
fn wgsl_parallax_display_fragment_source() -> String {
  let src =
    #|// Jenevelle v5 Parallax Final Display-Transfer Fragment Shader (WGSL, single sRGB encode)
    #|@group(0) @binding(0) var t_linear_scene : texture_2d<f32>;
    #|@group(0) @binding(1) var s_linear_nearest : sampler;
    #|fn linear_to_srgb_ch(c : f32) -> f32 {
    #|  let x = clamp(c, 0.0, 1.0);
    #|  if (x <= 0.0031308) { return x * 12.92; }
    #|  return 1.055 * pow(x, 1.0 / 2.4) - 0.055;
    #|}
    #|@fragment
    #|fn fs_display(@location(0) uv : vec2<f32>) -> @location(0) vec4<f32> {
    #|  let lin = textureSampleLevel(t_linear_scene, s_linear_nearest, uv, 0.0);
    #|  return vec4<f32>(
    #|    linear_to_srgb_ch(lin.r),
    #|    linear_to_srgb_ch(lin.g),
    #|    linear_to_srgb_ch(lin.b),
    #|    clamp(lin.a, 0.0, 1.0)
    #|  );
    #|}
  src
}

///|
fn glsl_parallax_vertex_source() -> String {
  let src =
    #|#version 300 es
    #|precision highp float;
    #|// Jenevelle v5 Parallax Layer Vertex Shader (GLSL ES 3.00, linear working space, v5 ABI)
    #|layout(std140) uniform ParallaxFrameUniforms {
    #|  vec4 u_viewport_inv; // (width, height, 1/width, 1/height)
    #|  vec4 u_sky_meta;     // (sky_lut_height, origin_v_flip, reserved_linear_only, clip_z)
    #|  vec4 u_reserved0;
    #|  vec4 u_reserved1;
    #|};
    #|layout(std140) uniform ParallaxLayerUniforms {
    #|  vec4 u_quad_rect_px;   // offset 0: (local_x, local_y, draw_w, draw_h)
    #|  vec4 u_uv_phase_scale; // offset 16: (uv_off_x, uv_off_y, uv_scale_x, uv_scale_y)
    #|  vec4 u_haze_params;    // offset 32: (amount, mist, strength, mode_code)
    #|  vec4 u_bounds_flags;   // offset 48: (art_top, art_bottom, art_height, repeat_flags)
    #|};
    #|out vec2 v_local_uv;
    #|out vec2 v_screen_px;
    #|void main() {
    #|  vec2 corners[6] = vec2[6](
    #|    vec2(0.0, 0.0), vec2(1.0, 0.0), vec2(0.0, 1.0),
    #|    vec2(0.0, 1.0), vec2(1.0, 0.0), vec2(1.0, 1.0)
    #|  );
    #|  vec2 c = corners[gl_VertexID];
    #|  vec2 px = u_quad_rect_px.xy + c * u_quad_rect_px.zw;
    #|  float ndc_x = (px.x * u_viewport_inv.z) * 2.0 - 1.0;
    #|  float ndc_y = 1.0 - (px.y * u_viewport_inv.w) * 2.0;
    #|  gl_Position = vec4(ndc_x, ndc_y, u_sky_meta.w, 1.0);
    #|  v_local_uv = c;
    #|  v_screen_px = px;
    #|}
  src
}

///|
/// Strictly linear-space premultiplied output (`P2D-R1-H06`): NEVER applies
/// sRGB transfer before source-over alpha composition.
fn glsl_parallax_fragment_source() -> String {
  let src =
    #|#version 300 es
    #|precision highp float;
    #|// Jenevelle v5 Parallax Layer Fragment Shader (GLSL ES 3.00, strictly linear premultiplied output)
    #|layout(std140) uniform ParallaxFrameUniforms {
    #|  vec4 u_viewport_inv;
    #|  vec4 u_sky_meta;
    #|  vec4 u_reserved0;
    #|  vec4 u_reserved1;
    #|};
    #|layout(std140) uniform ParallaxLayerUniforms {
    #|  vec4 u_quad_rect_px;
    #|  vec4 u_uv_phase_scale;
    #|  vec4 u_haze_params;
    #|  vec4 u_bounds_flags;
    #|};
    #|uniform sampler2D u_layer_tex;   // unit 0, nearest
    #|uniform sampler2D u_sky_lut_tex; // unit 1, 1px linear RGB LUT, nearest
    #|in vec2 v_local_uv;
    #|in vec2 v_screen_px;
    #|out vec4 fragColor;
    #|void main() {
    #|  int flags = int(u_bounds_flags.w + 0.5);
    #|  vec2 uv = u_uv_phase_scale.xy + v_local_uv * u_uv_phase_scale.zw;
    #|  if ((flags & 1) != 0) { uv.x = uv.x - floor(uv.x); }
    #|  if ((flags & 2) != 0) { uv.y = uv.y - floor(uv.y); }
    #|  vec4 src = texture(u_layer_tex, uv);
    #|  int mode = int(u_haze_params.w + 0.5);
    #|  vec3 rgb = src.rgb;
    #|  if (mode != 0) {
    #|    float art_top = u_bounds_flags.x;
    #|    float art_bottom = max(u_bounds_flags.y, art_top + 1.0);
    #|    float art_h = max(u_bounds_flags.z, 1.0);
    #|    float art_row_v = ((flags & 2) != 0) ? clamp(uv.y, 0.0, 0.999999) : clamp(v_local_uv.y, 0.0, 0.999999);
    #|    float art_row = floor(art_row_v * art_h);
    #|    float y_grad = clamp((art_row + 0.5 - art_top) / (art_bottom - art_top), 0.0, 1.0);
    #|    float amount = clamp(u_haze_params.x, 0.0, 1.0);
    #|    float mist = clamp(u_haze_params.y, 0.0, 1.0);
    #|    float strength = clamp(u_haze_params.z, 0.0, 1.0);
    #|    float k = strength * clamp(amount + mist * y_grad, 0.0, 1.0);
    #|    if (k > 0.0) {
    #|      float sky_h = max(u_sky_meta.x, 1.0);
    #|      float sky_row = (mode == 2) ? floor(clamp(v_screen_px.y, 0.0, sky_h - 1.0)) : art_row;
    #|      float sky_v = (clamp(sky_row, 0.0, sky_h - 1.0) + 0.5) / sky_h;
    #|      vec3 sky_rgb = texture(u_sky_lut_tex, vec2(0.5, sky_v)).rgb;
    #|      if ((amount >= 1.0 && strength >= 1.0) || k >= 1.0) {
    #|        rgb = sky_rgb;
    #|      } else {
    #|        rgb = mix(src.rgb, sky_rgb, k);
    #|      }
    #|    }
    #|  }
    #|  fragColor = vec4(rgb * src.a, src.a);
    #|}
  src
}

///|
/// Dedicated post-composition display transfer vertex shader (GLSL ES 3.00, `P2D-R1-H06`).
fn glsl_parallax_display_vertex_source() -> String {
  let src =
    #|#version 300 es
    #|precision highp float;
    #|// Jenevelle v5 Parallax Final Display-Transfer Vertex Shader (GLSL ES 3.00)
    #|out vec2 v_uv;
    #|void main() {
    #|  vec2 corners[6] = vec2[6](
    #|    vec2(0.0, 0.0), vec2(1.0, 0.0), vec2(0.0, 1.0),
    #|    vec2(0.0, 1.0), vec2(1.0, 0.0), vec2(1.0, 1.0)
    #|  );
    #|  vec2 c = corners[gl_VertexID];
    #|  gl_Position = vec4(c.x * 2.0 - 1.0, c.y * 2.0 - 1.0, 0.0, 1.0);
    #|  v_uv = c;
    #|}
  src
}

///|
/// Dedicated post-composition single-encode sRGB display fragment shader (GLSL ES 3.00, `SWBP-037`, `P2D-R1-H06`).
fn glsl_parallax_display_fragment_source() -> String {
  let src =
    #|#version 300 es
    #|precision highp float;
    #|// Jenevelle v5 Parallax Final Display-Transfer Fragment Shader (GLSL ES 3.00, single sRGB encode)
    #|uniform sampler2D u_linear_scene;
    #|in vec2 v_uv;
    #|out vec4 fragColor;
    #|float linear_to_srgb_ch(float c) {
    #|  float x = clamp(c, 0.0, 1.0);
    #|  if (x <= 0.0031308) { return x * 12.92; }
    #|  return 1.055 * pow(x, 1.0 / 2.4) - 0.055;
    #|}
    #|void main() {
    #|  vec4 lin = texture(u_linear_scene, v_uv);
    #|  fragColor = vec4(
    #|    linear_to_srgb_ch(lin.r),
    #|    linear_to_srgb_ch(lin.g),
    #|    linear_to_srgb_ch(lin.b),
    #|    clamp(lin.a, 0.0, 1.0)
    #|  );
    #|}
  src
}

///|
/// `SWBP-039`: Emits the canonical WGSL or GLSL ES 3.00 linear parallax layer
/// shaders plus the single-encode post-composition display transfer shaders.
pub fn emit_parallax_shader_program(
  backend : @v5_shader.BackendApi,
  limits : @v5_shader.ObservedStageLimits,
) -> Result[EmittedParallaxShaders, ParallaxError] {
  match @v5_shader.validate_observed_stage_limits(limits) {
    Err(_) =>
      return Err(
        ShaderAbiViolation("observed stage limits below portable v5 floor"),
      )
    Ok((max_tex, max_samp)) =>
      if PARALLAX_FRAGMENT_TEXTURES > max_tex ||
        PARALLAX_FRAGMENT_SAMPLERS > max_samp {
        return Err(
          ShaderAbiViolation("parallax fragment units exceed stage limits"),
        )
      }
  }
  let (vs, fs, dvs, dfs) = match backend {
    @v5_shader.WebGpu =>
      (
        wgsl_parallax_vertex_source(),
        wgsl_parallax_fragment_source(),
        wgsl_parallax_display_vertex_source(),
        wgsl_parallax_display_fragment_source(),
      )
    @v5_shader.WebGl2 =>
      (
        glsl_parallax_vertex_source(),
        glsl_parallax_fragment_source(),
        glsl_parallax_display_vertex_source(),
        glsl_parallax_display_fragment_source(),
      )
  }
  let emitted : EmittedParallaxShaders = {
    backend,
    abi_descriptor_sha256: @v5_shader.ABI_DESCRIPTOR_SHA256,
    frame_ubo_bytes: PARALLAX_FRAME_UBO_BYTES,
    layer_ubo_bytes: PARALLAX_LAYER_UBO_BYTES,
    layer_ubo_wgsl_group: @v5_shader.MATERIAL_UBO_WGSL_GROUP,
    layer_ubo_wgsl_binding: @v5_shader.MATERIAL_UBO_WGSL_BINDING,
    layer_ubo_glsl_point: @v5_shader.MATERIAL_UBO_GLSL_BINDING_POINT,
    texture_count: PARALLAX_FRAGMENT_TEXTURES,
    sampler_count: PARALLAX_FRAGMENT_SAMPLERS,
    vertex_source: vs,
    fragment_source: fs,
    vertex_sha256: @v5_shader.sha256_string_hex(vs),
    fragment_sha256: @v5_shader.sha256_string_hex(fs),
    display_vertex_source: dvs,
    display_fragment_source: dfs,
    display_vertex_sha256: @v5_shader.sha256_string_hex(dvs),
    display_fragment_sha256: @v5_shader.sha256_string_hex(dfs),
  }
  match validate_parallax_shader_program(emitted) {
    Err(e) => Err(e)
    Ok(_) => Ok(emitted)
  }
}

///|
/// `SWBP-039` / `P2D-R1-H06`: Audits an emitted parallax shader program for
/// ABI digest match, byte sizes, binding parity, strictly linear layer output
/// (no premature sRGB encode in the layer shader), dedicated post-composition
/// single sRGB transfer, and portable fragment unit bounds.
pub fn validate_parallax_shader_program(
  emitted : EmittedParallaxShaders,
) -> Result[Unit, ParallaxError] {
  if emitted.abi_descriptor_sha256 != @v5_shader.ABI_DESCRIPTOR_SHA256 {
    return Err(ShaderAbiViolation("ABI descriptor SHA-256 mismatch"))
  }
  if emitted.frame_ubo_bytes != PARALLAX_FRAME_UBO_BYTES ||
    emitted.layer_ubo_bytes != PARALLAX_LAYER_UBO_BYTES {
    return Err(ShaderAbiViolation("parallax UBO byte layout mismatch"))
  }
  if emitted.layer_ubo_wgsl_group != @v5_shader.MATERIAL_UBO_WGSL_GROUP ||
    emitted.layer_ubo_wgsl_binding != @v5_shader.MATERIAL_UBO_WGSL_BINDING ||
    emitted.layer_ubo_glsl_point != @v5_shader.MATERIAL_UBO_GLSL_BINDING_POINT {
    return Err(ShaderAbiViolation("parallax UBO logical binding mismatch"))
  }
  if emitted.texture_count > @v5_shader.FRAGMENT_MAX_TEXTURES ||
    emitted.sampler_count > @v5_shader.FRAGMENT_MAX_SAMPLERS {
    return Err(ShaderAbiViolation("fragment texture/sampler budget exceeded"))
  }
  // P2D-R1-H06 guard: layer shader MUST stay strictly linear (no sRGB transfer before alpha composition)
  if emitted.fragment_source.contains("linear_to_srgb_ch") {
    return Err(
      ShaderAbiViolation(
        "layer fragment shader must not encode sRGB before alpha composition",
      ),
    )
  }
  match emitted.backend {
    @v5_shader.WebGpu => {
      if !emitted.vertex_source.contains("@group(1) @binding(0)") ||
        !emitted.fragment_source.contains("t_sky_lut") ||
        !emitted.display_fragment_source.contains("linear_to_srgb_ch") {
        return Err(
          ShaderAbiViolation("WGSL parallax shader missing required ABI symbols"),
        )
      }
    }
    @v5_shader.WebGl2 => {
      if !emitted.vertex_source.contains("#version 300 es") ||
        !emitted.fragment_source.contains("#version 300 es") ||
        !emitted.fragment_source.contains("u_sky_lut_tex") ||
        !emitted.display_fragment_source.contains("linear_to_srgb_ch") {
        return Err(
          ShaderAbiViolation(
            "GLSL ES 3.00 parallax shader missing required ABI symbols",
          ),
        )
      }
    }
  }
  Ok(())
}
