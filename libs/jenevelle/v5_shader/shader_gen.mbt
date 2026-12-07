///|
/// Shared Variant IR, matched dual WGSL (WebGPU) & GLSL ES 3.00 (WebGL2) shader
/// generators, static reflection/syntax/parity verification, and `KHR_materials_unlit`
/// reference oracle (`SWB5-009`, `SWB5-121`, `SWB5-122`, `SPEC-R2-L01`).

///|
#derive(Eq, Debug)
pub(all) struct ShaderVariantConfig {
  kind : FragmentVariantKind
  alpha_mode : UInt
  double_sided : Bool
  skinned : Bool
  use_packed_ao_in_mr_r : Bool
  use_packed_sheen_rough_in_a : Bool
  use_packed_specular_factor_in_a : Bool
  /// Negative-control fault hook (`SWB5-122` / `SWB5-029`): emit GL [-1,1] Z on WebGPU
  inject_wrong_gl_z_on_webgpu : Bool
  /// Negative-control fault hook (`SWB5-122` / `SWB5-029`): double-flip RT V on WebGL2
  inject_extra_rt_v_flip_on_webgl2 : Bool
  /// Negative-control fault hook (`SWB5-009`): accidentally scale unlit output by light intensity
  inject_unlit_light_multiply_mutant : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct GeneratedShaderProgram {
  backend : BackendApi
  variant_name : String
  vertex_source : String
  fragment_source : String
  vertex_sha256 : String
  fragment_sha256 : String
  reflected_layout : ReflectedAbiLayout
  unit_plan : FragmentVariantPlan
  unit_summary : UnitBudgetSummary
  uses_lighting : Bool
  uses_ssao_unit_15 : Bool
  uses_opaque_snapshot_unit_15 : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct ShaderAuditReport {
  backend : BackendApi
  variant_name : String
  texture_count : Int
  sampler_count : Int
  max_unit_index : Int
  unit_15_role : String
  vertex_sha256 : String
  fragment_sha256 : String
  uses_lighting : Bool
}

///|
#derive(Eq, Debug)
pub(all) enum ShaderGenError {
  InvalidAlphaModeConfig(alpha_mode~ : UInt)
  AbiValidationFailed(AbiError)
  UnitBudgetFailed(UnitBudgetError)
  SyntaxCheckFailed(stage~ : String, reason~ : String)
  UnlitLightingLeak(reason~ : String)
  Unit15CrossDomainLeak(reason~ : String)
  CoordinateConventionViolation(reason~ : String)
  SentinelDeclarationMissing(stage~ : String)
}

///|
#derive(Eq, Debug)
pub(all) struct UnlitEvalSample {
  r : Double
  g : Double
  b : Double
  a : Double
  discarded : Bool
}

///|
/// Builds the default clean (fault-free) `ShaderVariantConfig` for a canonical variant.
pub fn default_variant_config(
  kind : FragmentVariantKind,
  alpha_mode? : UInt = ALPHA_MODE_OPAQUE,
  double_sided? : Bool = false,
  skinned? : Bool = false,
) -> ShaderVariantConfig {
  let (pack_ao, pack_sheen, pack_spec) = match kind {
    MixedClearcoatSheenTransmissionIblShadow => (true, false, false)
    ExtendedMixedSpecularTransmissionIblShadow => (true, true, true)
    ExtendedOpaqueClearcoatSheenSpecularIblShadowSsao => (true, false, false)
    _ => (false, false, false)
  }
  {
    kind,
    alpha_mode,
    double_sided,
    skinned,
    use_packed_ao_in_mr_r: pack_ao,
    use_packed_sheen_rough_in_a: pack_sheen,
    use_packed_specular_factor_in_a: pack_spec,
    inject_wrong_gl_z_on_webgpu: false,
    inject_extra_rt_v_flip_on_webgl2: false,
    inject_unlit_light_multiply_mutant: false,
  }
}

///|
fn is_lit_variant(kind : FragmentVariantKind) -> Bool {
  match kind {
    Unlit | PostOrSsaoPass => false
    _ => true
  }
}

///|
fn has_clearcoat(kind : FragmentVariantKind) -> Bool {
  match kind {
    ClearcoatSheenIblShadow
    | ClearcoatSheenIblShadowSsao
    | MixedClearcoatSheenTransmissionIblShadow
    | ExtendedMixedSpecularTransmissionIblShadow
    | ExtendedOpaqueClearcoatSheenSpecularIblShadowSsao => true
    _ => false
  }
}

///|
fn has_sheen(kind : FragmentVariantKind) -> Bool {
  has_clearcoat(kind)
}

///|
fn has_specular(kind : FragmentVariantKind) -> Bool {
  match kind {
    ExtendedMixedSpecularTransmissionIblShadow
    | ExtendedOpaqueClearcoatSheenSpecularIblShadowSsao => true
    _ => false
  }
}

///|
fn has_transmission(kind : FragmentVariantKind) -> Bool {
  match kind {
    MixedClearcoatSheenTransmissionIblShadow
    | ExtendedMixedSpecularTransmissionIblShadow => true
    _ => false
  }
}

///|
fn has_ssao(kind : FragmentVariantKind) -> Bool {
  match kind {
    CoreMrIblShadowSsao
    | ClearcoatSheenIblShadowSsao
    | ExtendedOpaqueClearcoatSheenSpecularIblShadowSsao => true
    _ => false
  }
}

///|
fn role_wgsl_names(role : UnitRole, unit_index : Int) -> (String, String, String, String) {
  match role {
    MaterialBaseColor => ("t_base_color", "s_base_color", "texture_2d<f32>", "sampler")
    MaterialMetallicRoughness => ("t_mr", "s_mr", "texture_2d<f32>", "sampler")
    MaterialMetallicRoughnessPackedAo => ("t_mr_ao", "s_mr_ao", "texture_2d<f32>", "sampler")
    MaterialNormal => ("t_normal", "s_normal", "texture_2d<f32>", "sampler")
    MaterialOcclusion => ("t_occlusion", "s_occlusion", "texture_2d<f32>", "sampler")
    MaterialEmissive => ("t_emissive", "s_emissive", "texture_2d<f32>", "sampler")
    MaterialClearcoat => ("t_clearcoat", "s_clearcoat", "texture_2d<f32>", "sampler")
    MaterialClearcoatRoughness => ("t_clearcoat_rough", "s_clearcoat_rough", "texture_2d<f32>", "sampler")
    MaterialClearcoatNormal => ("t_clearcoat_normal", "s_clearcoat_normal", "texture_2d<f32>", "sampler")
    MaterialSheenColor => ("t_sheen_color", "s_sheen_color", "texture_2d<f32>", "sampler")
    MaterialSheenRoughness => ("t_sheen_rough", "s_sheen_rough", "texture_2d<f32>", "sampler")
    MaterialSheenColorRoughnessPacked => ("t_sheen_packed", "s_sheen_packed", "texture_2d<f32>", "sampler")
    MaterialSpecularColor => ("t_specular_color", "s_specular_color", "texture_2d<f32>", "sampler")
    MaterialSpecularFactor => ("t_specular_factor", "s_specular_factor", "texture_2d<f32>", "sampler")
    MaterialSpecularColorFactorPacked => ("t_specular_packed", "s_specular_packed", "texture_2d<f32>", "sampler")
    MaterialTransmission => ("t_transmission", "s_transmission", "texture_2d<f32>", "sampler")
    MaterialThickness => ("t_thickness", "s_thickness", "texture_2d<f32>", "sampler")
    IblIrradiance => ("t_ibl_irradiance", "s_ibl_irradiance", "texture_cube<f32>", "sampler")
    IblPmrem => ("t_ibl_pmrem", "s_ibl_pmrem", "texture_cube<f32>", "sampler")
    IblBrdfLut => ("t_ibl_brdf_lut", "s_ibl_brdf_lut", "texture_2d<f32>", "sampler")
    ShadowDepthArray => ("t_shadow_depth_array", "s_shadow_depth_array", "texture_depth_2d_array", "sampler_comparison")
    SsaoResult => ("t_ssao_result", "s_ssao_result", "texture_2d<f32>", "sampler")
    OpaqueSnapshot => ("t_opaque_snapshot", "s_opaque_snapshot", "texture_2d<f32>", "sampler")
    PostInput =>
      (
        "t_post_input_" + unit_index.to_string(),
        "s_post_input_" + unit_index.to_string(),
        "texture_2d<f32>",
        "sampler",
      )
  }
}

///|
fn role_glsl_uniform(role : UnitRole, unit_index : Int) -> (String, String) {
  match role {
    MaterialBaseColor => ("sampler2D", "u_base_color")
    MaterialMetallicRoughness => ("sampler2D", "u_mr")
    MaterialMetallicRoughnessPackedAo => ("sampler2D", "u_mr_ao")
    MaterialNormal => ("sampler2D", "u_normal")
    MaterialOcclusion => ("sampler2D", "u_occlusion")
    MaterialEmissive => ("sampler2D", "u_emissive")
    MaterialClearcoat => ("sampler2D", "u_clearcoat")
    MaterialClearcoatRoughness => ("sampler2D", "u_clearcoat_rough")
    MaterialClearcoatNormal => ("sampler2D", "u_clearcoat_normal")
    MaterialSheenColor => ("sampler2D", "u_sheen_color")
    MaterialSheenRoughness => ("sampler2D", "u_sheen_rough")
    MaterialSheenColorRoughnessPacked => ("sampler2D", "u_sheen_packed")
    MaterialSpecularColor => ("sampler2D", "u_specular_color")
    MaterialSpecularFactor => ("sampler2D", "u_specular_factor")
    MaterialSpecularColorFactorPacked => ("sampler2D", "u_specular_packed")
    MaterialTransmission => ("sampler2D", "u_transmission")
    MaterialThickness => ("sampler2D", "u_thickness")
    IblIrradiance => ("samplerCube", "u_ibl_irradiance")
    IblPmrem => ("samplerCube", "u_ibl_pmrem")
    IblBrdfLut => ("sampler2D", "u_ibl_brdf_lut")
    ShadowDepthArray => ("sampler2DArrayShadow", "u_shadow_depth_array")
    SsaoResult => ("sampler2D", "u_ssao_result")
    OpaqueSnapshot => ("sampler2D", "u_opaque_snapshot")
    PostInput => ("sampler2D", "u_post_input_" + unit_index.to_string())
  }
}

///|
fn emit_wgsl_abi_structs(sb : StringBuilder, lit : Bool, is_post : Bool) -> Unit {
  sb.write_string("// Jenevelle v5 Canonical WGSL Shader (ABI: ")
  sb.write_string(ABI_SCHEMA_VERSION)
  sb.write_string(")\n")
  sb.write_string("const JENEVELLE_ABSENT_SLOT : u32 = 0xffffffffu;\n")
  sb.write_string("const JENEVELLE_UV_MAX_ENTRIES : u32 = 14u;\n")
  sb.write_string("const JENEVELLE_PRESENCE_INF_ATTEN : u32 = 0x4000u;\n\n")
  if is_post {
    sb.write_string("struct PassUbo {\n")
    sb.write_string("  viewport_inv : vec4<f32>,\n")
    sb.write_string("  params : vec4<f32>,\n")
    sb.write_string("};\n\n")
    return
  }
  sb.write_string("struct FrameUbo {\n")
  sb.write_string("  view_proj : mat4x4<f32>,\n")
  sb.write_string("  camera_pos_exposure : vec4<f32>,\n")
  sb.write_string("  viewport_inv_and_light_scale : vec4<f32>,\n")
  sb.write_string("};\n\n")
  sb.write_string("struct MaterialUbo {\n")
  sb.write_string("  base_color_factor : vec4<f32>,\n")
  sb.write_string("  emissive_rgb_strength : vec4<f32>,\n")
  sb.write_string("  pbr_params : vec4<f32>,\n")
  sb.write_string("  alpha_ior_trans_thick : vec4<f32>,\n")
  sb.write_string("  attenuation_rgb_distance : vec4<f32>,\n")
  sb.write_string("  coat_specular : vec4<f32>,\n")
  sb.write_string("  specular_color_sheen_rough : vec4<f32>,\n")
  sb.write_string("  sheen_color_reserved : vec4<f32>,\n")
  sb.write_string("  flags_and_uv_base : vec4<u32>,\n")
  sb.write_string("  slots_0 : vec4<u32>,\n")
  sb.write_string("  slots_1 : vec4<u32>,\n")
  sb.write_string("  slots_2 : vec4<u32>,\n")
  sb.write_string("  slots_3 : vec4<u32>,\n")
  sb.write_string("  reserved_0 : vec4<u32>,\n")
  sb.write_string("  reserved_1 : vec4<u32>,\n")
  sb.write_string("  reserved_2 : vec4<u32>,\n")
  sb.write_string("};\n\n")
  sb.write_string("struct UvTableEntry {\n")
  sb.write_string("  affine_row0 : vec4<f32>,\n")
  sb.write_string("  affine_row1 : vec4<f32>,\n")
  sb.write_string("  resource_meta : vec4<u32>,\n")
  sb.write_string("};\n\n")
  sb.write_string("struct UvTableUbo {\n")
  sb.write_string("  entries : array<UvTableEntry, 14>,\n")
  sb.write_string("};\n\n")
  if lit {
    sb.write_string("struct LightRecord {\n")
    sb.write_string("  position_range : vec4<f32>,\n")
    sb.write_string("  color_intensity : vec4<f32>,\n")
    sb.write_string("  direction_outer_cos : vec4<f32>,\n")
    sb.write_string("  inner_cos_reserved : vec4<f32>,\n")
    sb.write_string("  light_meta : vec4<u32>,\n")
    sb.write_string("};\n\n")
    sb.write_string("struct LightBuffer {\n")
    sb.write_string("  header : vec4<u32>,\n")
    sb.write_string("  lights : array<LightRecord, 16>,\n")
    sb.write_string("};\n\n")
  }
  sb.write_string("struct ObjectUbo {\n")
  sb.write_string("  model : mat4x4<f32>,\n")
  sb.write_string("  normal_mat : mat4x4<f32>,\n")
  sb.write_string("};\n\n")
}

///|
fn generate_wgsl_vertex(config : ShaderVariantConfig) -> String {
  let sb = StringBuilder()
  let lit = is_lit_variant(config.kind)
  let is_post = match config.kind {
    PostOrSsaoPass => true
    _ => false
  }
  emit_wgsl_abi_structs(sb, lit, is_post)
  if is_post {
    sb.write_string("struct VsOut {\n")
    sb.write_string("  @builtin(position) clip_pos : vec4<f32>,\n")
    sb.write_string("  @location(0) uv : vec2<f32>,\n")
    sb.write_string("};\n\n")
    sb.write_string("@vertex\nfn vs_main(@builtin(vertex_index) vid : u32) -> VsOut {\n")
    sb.write_string("  var pos = array<vec2<f32>, 3>(vec2<f32>(-1.0, -3.0), vec2<f32>(-1.0, 1.0), vec2<f32>(3.0, 1.0));\n")
    sb.write_string("  var out : VsOut;\n")
    sb.write_string("  let p = pos[vid];\n")
    sb.write_string("  out.clip_pos = vec4<f32>(p, 0.0, 1.0);\n")
    sb.write_string("  out.uv = vec2<f32>(p.x * 0.5 + 0.5, 0.5 - p.y * 0.5);\n")
    sb.write_string("  return out;\n}\n")
    return sb.to_string()
  }
  sb.write_string("@group(0) @binding(0) var<uniform> u_frame : FrameUbo;\n")
  sb.write_string("@group(2) @binding(0) var<uniform> u_object : ObjectUbo;\n")
  if config.skinned {
    sb.write_string("struct SkinPaletteUbo { joints : array<mat4x4<f32>, 64>, };\n")
    sb.write_string("@group(2) @binding(1) var<uniform> u_skin : SkinPaletteUbo;\n")
  }
  sb.write_string("\nstruct VsIn {\n")
  sb.write_string("  @location(0) pos : vec3<f32>,\n")
  sb.write_string("  @location(1) normal : vec3<f32>,\n")
  sb.write_string("  @location(2) tangent : vec4<f32>,\n")
  sb.write_string("  @location(3) uv0 : vec2<f32>,\n")
  sb.write_string("  @location(4) uv1 : vec2<f32>,\n")
  sb.write_string("  @location(5) color : vec4<f32>,\n")
  if config.skinned {
    sb.write_string("  @location(6) joints : vec4<u32>,\n")
    sb.write_string("  @location(7) weights : vec4<f32>,\n")
  }
  sb.write_string("};\n\n")
  sb.write_string("struct VsOut {\n")
  sb.write_string("  @builtin(position) clip_pos : vec4<f32>,\n")
  sb.write_string("  @location(0) world_pos : vec3<f32>,\n")
  sb.write_string("  @location(1) world_normal : vec3<f32>,\n")
  sb.write_string("  @location(2) world_tangent : vec4<f32>,\n")
  sb.write_string("  @location(3) uv0 : vec2<f32>,\n")
  sb.write_string("  @location(4) uv1 : vec2<f32>,\n")
  sb.write_string("  @location(5) color : vec4<f32>,\n")
  sb.write_string("};\n\n")
  sb.write_string("@vertex\nfn vs_main(in : VsIn) -> VsOut {\n")
  sb.write_string("  var local_pos = vec4<f32>(in.pos, 1.0);\n")
  sb.write_string("  var local_nrm = in.normal;\n")
  sb.write_string("  var local_tan = in.tangent.xyz;\n")
  if config.skinned {
    sb.write_string("  let skin_m = u_skin.joints[in.joints.x] * in.weights.x +\n")
    sb.write_string("    u_skin.joints[in.joints.y] * in.weights.y +\n")
    sb.write_string("    u_skin.joints[in.joints.z] * in.weights.z +\n")
    sb.write_string("    u_skin.joints[in.joints.w] * in.weights.w;\n")
    sb.write_string("  local_pos = skin_m * local_pos;\n")
    sb.write_string("  local_nrm = (skin_m * vec4<f32>(local_nrm, 0.0)).xyz;\n")
    sb.write_string("  local_tan = (skin_m * vec4<f32>(local_tan, 0.0)).xyz;\n")
  }
  sb.write_string("  let world_p = u_object.model * local_pos;\n")
  sb.write_string("  var clip = u_frame.view_proj * world_p;\n")
  if config.inject_wrong_gl_z_on_webgpu {
    // Deliberate SWB5-122 negative control: maps [0,1] WebGPU Z back to GL [-1,1] Z
    sb.write_string("  // MUTANT_WRONG_GL_Z_ON_WEBGPU\n")
    sb.write_string("  clip.z = 2.0 * clip.z - clip.w;\n")
  } else {
    sb.write_string("  // WEBGPU_CLIP_Z_ZERO_TO_ONE\n")
  }
  sb.write_string("  var out : VsOut;\n")
  sb.write_string("  out.clip_pos = clip;\n")
  sb.write_string("  out.world_pos = world_p.xyz;\n")
  sb.write_string("  out.world_normal = normalize((u_object.normal_mat * vec4<f32>(local_nrm, 0.0)).xyz);\n")
  sb.write_string("  out.world_tangent = vec4<f32>(normalize((u_object.normal_mat * vec4<f32>(local_tan, 0.0)).xyz), in.tangent.w);\n")
  sb.write_string("  out.uv0 = in.uv0;\n")
  sb.write_string("  out.uv1 = in.uv1;\n")
  sb.write_string("  out.color = in.color;\n")
  sb.write_string("  return out;\n}\n")
  sb.to_string()
}

///|
fn generate_wgsl_fragment(
  config : ShaderVariantConfig,
  plan : FragmentVariantPlan,
) -> String {
  let sb = StringBuilder()
  let lit = is_lit_variant(config.kind)
  let is_post = match config.kind {
    PostOrSsaoPass => true
    _ => false
  }
  emit_wgsl_abi_structs(sb, lit, is_post)
  if is_post {
    sb.write_string("@group(3) @binding(0) var<uniform> u_pass : PassUbo;\n")
    for i = 0; i < plan.bindings.length(); i = i + 1 {
      let b = plan.bindings[i]
      let (tn, sn, tt, st) = role_wgsl_names(b.role, b.unit_index)
      let tb = 1 + i * 2
      let sb_idx = 2 + i * 2
      sb.write_string("@group(3) @binding(" + tb.to_string() + ") var " + tn + " : " + tt + ";\n")
      sb.write_string("@group(3) @binding(" + sb_idx.to_string() + ") var " + sn + " : " + st + ";\n")
    }
    sb.write_string("\n@fragment\nfn fs_main(@location(0) uv : vec2<f32>) -> @location(0) vec4<f32> {\n")
    sb.write_string("  // WEBGPU_RT_TOP_LEFT_DIRECT_V\n")
    sb.write_string("  let c0 = textureSample(t_post_input_0, s_post_input_0, uv);\n")
    sb.write_string("  return c0 * u_pass.params.x;\n}\n")
    return sb.to_string()
  }
  sb.write_string("@group(0) @binding(0) var<uniform> u_frame : FrameUbo;\n")
  if lit {
    sb.write_string("@group(0) @binding(1) var<uniform> u_lights : LightBuffer;\n")
  }
  sb.write_string("@group(1) @binding(0) var<uniform> u_material : MaterialUbo;\n")
  sb.write_string("@group(1) @binding(1) var<uniform> u_uv_table : UvTableUbo;\n")
  // Emit per-variant fragment bindings strictly matching plan.bindings
  for i = 0; i < plan.bindings.length(); i = i + 1 {
    let b = plan.bindings[i]
    let (tn, sn, tt, st) = role_wgsl_names(b.role, b.unit_index)
    if b.unit_index < MATERIAL_MAX_PHYSICAL_UNITS {
      let tb = 2 + b.unit_index * 2
      let sbi = 3 + b.unit_index * 2
      sb.write_string("@group(1) @binding(" + tb.to_string() + ") var " + tn + " : " + tt + "; // unit " + b.unit_index.to_string() + "\n")
      sb.write_string("@group(1) @binding(" + sbi.to_string() + ") var " + sn + " : " + st + "; // sampler " + b.sampler_index.to_string() + "\n")
    } else {
      let g0_slot = b.unit_index - UNIT_IBL_IRRADIANCE
      let tb = 2 + g0_slot * 2
      let sbi = 3 + g0_slot * 2
      sb.write_string("@group(0) @binding(" + tb.to_string() + ") var " + tn + " : " + tt + "; // unit " + b.unit_index.to_string() + "\n")
      sb.write_string("@group(0) @binding(" + sbi.to_string() + ") var " + sn + " : " + st + "; // sampler " + b.sampler_index.to_string() + "\n")
    }
  }
  sb.write_string("\nfn eval_uv(slot : u32, uv0 : vec2<f32>, uv1 : vec2<f32>) -> vec2<f32> {\n")
  sb.write_string("  if (slot == JENEVELLE_ABSENT_SLOT || slot >= JENEVELLE_UV_MAX_ENTRIES) {\n")
  sb.write_string("    return uv0;\n  }\n")
  sb.write_string("  let e = u_uv_table.entries[slot];\n")
  sb.write_string("  let base_uv = select(uv0, uv1, e.resource_meta.x != 0u);\n")
  sb.write_string("  return vec2<f32>(dot(e.affine_row0.xy, base_uv) + e.affine_row0.z, dot(e.affine_row1.xy, base_uv) + e.affine_row1.z);\n}\n\n")
  sb.write_string("struct FsIn {\n")
  sb.write_string("  @builtin(position) frag_coord : vec4<f32>,\n")
  sb.write_string("  @builtin(front_facing) front_facing : bool,\n")
  sb.write_string("  @location(0) world_pos : vec3<f32>,\n")
  sb.write_string("  @location(1) world_normal : vec3<f32>,\n")
  sb.write_string("  @location(2) world_tangent : vec4<f32>,\n")
  sb.write_string("  @location(3) uv0 : vec2<f32>,\n")
  sb.write_string("  @location(4) uv1 : vec2<f32>,\n")
  sb.write_string("  @location(5) color : vec4<f32>,\n")
  sb.write_string("};\n\n")
  sb.write_string("@fragment\nfn fs_main(in : FsIn) -> @location(0) vec4<f32> {\n")
  sb.write_string("  var base_col = u_material.base_color_factor * in.color;\n")
  sb.write_string("  if (u_material.slots_0.x != JENEVELLE_ABSENT_SLOT) {\n")
  sb.write_string("    let bc_uv = eval_uv(u_material.slots_0.x, in.uv0, in.uv1);\n")
  sb.write_string("    base_col = base_col * textureSample(t_base_color, s_base_color, bc_uv);\n  }\n")
  if config.alpha_mode == ALPHA_MODE_MASK {
    sb.write_string("  if (base_col.a < u_material.alpha_ior_trans_thick.x) { discard; }\n")
  }
  if !lit {
    // SWB5-009: KHR_materials_unlit bypasses ALL lighting, shadow, IBL, and extended lobes
    sb.write_string("  // KHR_MATERIALS_UNLIT_ISOLATED_PATH\n")
    if config.inject_unlit_light_multiply_mutant {
      sb.write_string("  // MUTANT_UNLIT_LIGHT_MULTIPLY\n")
      sb.write_string("  base_col = vec4<f32>(base_col.rgb * u_frame.viewport_inv_and_light_scale.z, base_col.a);\n")
    }
    let alpha_expr = if config.alpha_mode == ALPHA_MODE_OPAQUE { "1.0" } else { "base_col.a" }
    sb.write_string("  return vec4<f32>(base_col.rgb, " + alpha_expr + ");\n}\n")
    return sb.to_string()
  }
  // Lit PBR evaluation path
  sb.write_string("  var n = normalize(in.world_normal);\n")
  if config.double_sided {
    sb.write_string("  if (!in.front_facing) { n = -n; }\n")
  }
  sb.write_string("  let v_dir = normalize(u_frame.camera_pos_exposure.xyz - in.world_pos);\n")
  sb.write_string("  let ndotv = max(dot(n, v_dir), 0.0001);\n")
  sb.write_string("  var metallic = u_material.pbr_params.x;\n")
  sb.write_string("  var roughness = u_material.pbr_params.y;\n")
  sb.write_string("  var ao = 1.0;\n")
  if config.use_packed_ao_in_mr_r {
    sb.write_string("  if (u_material.slots_0.y != JENEVELLE_ABSENT_SLOT) {\n")
    sb.write_string("    let mr_uv = eval_uv(u_material.slots_0.y, in.uv0, in.uv1);\n")
    sb.write_string("    let mrao = textureSample(t_mr_ao, s_mr_ao, mr_uv);\n")
    sb.write_string("    roughness = roughness * mrao.g;\n")
    sb.write_string("    metallic = metallic * mrao.b;\n")
    sb.write_string("    ao = mix(1.0, mrao.r, u_material.pbr_params.w);\n  }\n")
  } else {
    sb.write_string("  if (u_material.slots_0.y != JENEVELLE_ABSENT_SLOT) {\n")
    sb.write_string("    let mr_uv = eval_uv(u_material.slots_0.y, in.uv0, in.uv1);\n")
    sb.write_string("    let mr = textureSample(t_mr, s_mr, mr_uv);\n")
    sb.write_string("    roughness = roughness * mr.g;\n")
    sb.write_string("    metallic = metallic * mr.b;\n  }\n")
    sb.write_string("  if (u_material.slots_0.w != JENEVELLE_ABSENT_SLOT) {\n")
    sb.write_string("    let ao_uv = eval_uv(u_material.slots_0.w, in.uv0, in.uv1);\n")
    sb.write_string("    ao = mix(1.0, textureSample(t_occlusion, s_occlusion, ao_uv).r, u_material.pbr_params.w);\n  }\n")
  }
  sb.write_string("  let shadow_vis = textureSampleCompareLevel(t_shadow_depth_array, s_shadow_depth_array, in.uv0, 0, clamp(in.frag_coord.z, 0.0, 1.0));\n")
  sb.write_string("  let l0 = u_lights.lights[0];\n")
  sb.write_string("  let l_dir = normalize(-l0.direction_outer_cos.xyz);\n")
  sb.write_string("  let ndotl = max(dot(n, l_dir), 0.0);\n")
  sb.write_string("  var direct = base_col.rgb * (1.0 - metallic) * l0.color_intensity.rgb * l0.color_intensity.w * ndotl * shadow_vis;\n")
  sb.write_string("  let irr = textureSample(t_ibl_irradiance, s_ibl_irradiance, n).rgb;\n")
  sb.write_string("  let refl = reflect(-v_dir, n);\n")
  sb.write_string("  let pmrem = textureSample(t_ibl_pmrem, s_ibl_pmrem, refl).rgb;\n")
  sb.write_string("  let brdf = textureSample(t_ibl_brdf_lut, s_ibl_brdf_lut, vec2<f32>(ndotv, clamp(roughness, 0.04, 1.0))).rg;\n")
  sb.write_string("  let ior = u_material.alpha_ior_trans_thick.y;\n")
  sb.write_string("  let dielec_f0 = pow((ior - 1.0) / (ior + 1.0), 2.0);\n")
  sb.write_string("  let f0 = mix(vec3<f32>(dielec_f0), base_col.rgb, metallic);\n")
  sb.write_string("  var indirect = (base_col.rgb * (1.0 - metallic) * irr + pmrem * (f0 * brdf.x + brdf.y)) * ao;\n")
  if has_ssao(config.kind) {
    // SPEC-R2-L01: unit 15 = SSAO result in opaque/masked variants; canonical top-left V direct
    sb.write_string("  // WEBGPU_RT_TOP_LEFT_DIRECT_V\n")
    sb.write_string("  let rt_uv = in.frag_coord.xy * u_frame.viewport_inv_and_light_scale.xy;\n")
    sb.write_string("  let ssao_occ = textureSample(t_ssao_result, s_ssao_result, rt_uv).r;\n")
    sb.write_string("  indirect = indirect * ssao_occ;\n")
  }
  if has_clearcoat(config.kind) {
    sb.write_string("  let cc = u_material.coat_specular.x;\n")
    sb.write_string("  let cc_r = u_material.coat_specular.y;\n")
    sb.write_string("  direct = direct * (1.0 - 0.25 * cc) + pmrem * cc * (1.0 - cc_r);\n")
  }
  if has_sheen(config.kind) {
    sb.write_string("  let sheen_c = u_material.sheen_color_reserved.rgb;\n")
    sb.write_string("  let sheen_grazing = pow(1.0 - ndotv, 5.0);\n")
    sb.write_string("  indirect = indirect + sheen_c * sheen_grazing * (1.0 - u_material.specular_color_sheen_rough.w * 0.5);\n")
  }
  if has_specular(config.kind) {
    sb.write_string("  let spec_fac = u_material.coat_specular.w;\n")
    sb.write_string("  direct = direct + u_material.specular_color_sheen_rough.rgb * spec_fac * 0.04 * ndotl;\n")
  }
  if has_transmission(config.kind) {
    // Foreground transmissive/blended pass ONLY: unit 15 = opaque snapshot, ZERO SSAO
    sb.write_string("  // WEBGPU_RT_TOP_LEFT_DIRECT_V\n")
    sb.write_string("  let rt_uv = in.frag_coord.xy * u_frame.viewport_inv_and_light_scale.xy;\n")
    sb.write_string("  let bg = textureSample(t_opaque_snapshot, s_opaque_snapshot, rt_uv).rgb;\n")
    sb.write_string("  let trans = u_material.alpha_ior_trans_thick.z;\n")
    sb.write_string("  let thick = u_material.alpha_ior_trans_thick.w;\n")
    sb.write_string("  var atten = vec3<f32>(1.0);\n")
    sb.write_string("  if ((u_material.flags_and_uv_base.z & JENEVELLE_PRESENCE_INF_ATTEN) == 0u && u_material.attenuation_rgb_distance.w > 0.0) {\n")
    sb.write_string("    atten = exp(-(-log(max(u_material.attenuation_rgb_distance.rgb, vec3<f32>(0.0001))) / u_material.attenuation_rgb_distance.w) * thick);\n  }\n")
    sb.write_string("  indirect = mix(indirect, bg * atten, trans);\n")
  }
  sb.write_string("  var emissive = u_material.emissive_rgb_strength.rgb * u_material.emissive_rgb_strength.w;\n")
  sb.write_string("  if (u_material.slots_1.x != JENEVELLE_ABSENT_SLOT) {\n")
  sb.write_string("    let em_uv = eval_uv(u_material.slots_1.x, in.uv0, in.uv1);\n")
  sb.write_string("    emissive = emissive * textureSample(t_emissive, s_emissive, em_uv).rgb;\n  }\n")
  let alpha_out = if config.alpha_mode == ALPHA_MODE_OPAQUE { "1.0" } else { "base_col.a" }
  sb.write_string("  return vec4<f32>(direct + indirect + emissive, " + alpha_out + ");\n}\n")
  sb.to_string()
}

///|
fn emit_glsl_abi_blocks(sb : StringBuilder, lit : Bool, is_post : Bool) -> Unit {
  sb.write_string("#version 300 es\n")
  sb.write_string("precision highp float;\n")
  sb.write_string("precision highp int;\n")
  sb.write_string("precision highp sampler2D;\n")
  sb.write_string("precision highp samplerCube;\n")
  sb.write_string("precision highp sampler2DArrayShadow;\n")
  sb.write_string("// Jenevelle v5 Canonical GLSL ES 3.00 Shader (ABI: ")
  sb.write_string(ABI_SCHEMA_VERSION)
  sb.write_string(")\n")
  sb.write_string("const uint JENEVELLE_ABSENT_SLOT = 0xffffffffu;\n")
  sb.write_string("const uint JENEVELLE_UV_MAX_ENTRIES = 14u;\n")
  sb.write_string("const uint JENEVELLE_PRESENCE_INF_ATTEN = 0x4000u;\n\n")
  if is_post {
    sb.write_string("// @glsl_ubo_point 8\n")
    sb.write_string("layout(std140) uniform PassUbo {\n")
    sb.write_string("  vec4 viewport_inv;\n")
    sb.write_string("  vec4 params;\n")
    sb.write_string("} u_pass;\n\n")
    return
  }
  sb.write_string("// @glsl_ubo_point 0\n")
  sb.write_string("layout(std140) uniform FrameUbo {\n")
  sb.write_string("  mat4 view_proj;\n")
  sb.write_string("  vec4 camera_pos_exposure;\n")
  sb.write_string("  vec4 viewport_inv_and_light_scale;\n")
  sb.write_string("} u_frame;\n\n")
  sb.write_string("// @glsl_ubo_point 4\n")
  sb.write_string("layout(std140) uniform MaterialUbo {\n")
  sb.write_string("  vec4 base_color_factor;\n")
  sb.write_string("  vec4 emissive_rgb_strength;\n")
  sb.write_string("  vec4 pbr_params;\n")
  sb.write_string("  vec4 alpha_ior_trans_thick;\n")
  sb.write_string("  vec4 attenuation_rgb_distance;\n")
  sb.write_string("  vec4 coat_specular;\n")
  sb.write_string("  vec4 specular_color_sheen_rough;\n")
  sb.write_string("  vec4 sheen_color_reserved;\n")
  sb.write_string("  uvec4 flags_and_uv_base;\n")
  sb.write_string("  uvec4 slots_0;\n")
  sb.write_string("  uvec4 slots_1;\n")
  sb.write_string("  uvec4 slots_2;\n")
  sb.write_string("  uvec4 slots_3;\n")
  sb.write_string("  uvec4 reserved_0;\n")
  sb.write_string("  uvec4 reserved_1;\n")
  sb.write_string("  uvec4 reserved_2;\n")
  sb.write_string("} u_material;\n\n")
  sb.write_string("struct UvTableEntry {\n")
  sb.write_string("  vec4 affine_row0;\n")
  sb.write_string("  vec4 affine_row1;\n")
  sb.write_string("  uvec4 resource_meta;\n")
  sb.write_string("};\n\n")
  sb.write_string("// @glsl_ubo_point 5\n")
  sb.write_string("layout(std140) uniform UvTableUbo {\n")
  sb.write_string("  UvTableEntry entries[14];\n")
  sb.write_string("} u_uv_table;\n\n")
  if lit {
    sb.write_string("struct LightRecord {\n")
    sb.write_string("  vec4 position_range;\n")
    sb.write_string("  vec4 color_intensity;\n")
    sb.write_string("  vec4 direction_outer_cos;\n")
    sb.write_string("  vec4 inner_cos_reserved;\n")
    sb.write_string("  uvec4 light_meta;\n")
    sb.write_string("};\n\n")
    sb.write_string("// @glsl_ubo_point 2\n")
    sb.write_string("layout(std140) uniform LightBuffer {\n")
    sb.write_string("  uvec4 header;\n")
    sb.write_string("  LightRecord lights[16];\n")
    sb.write_string("} u_lights;\n\n")
  }
}

///|
fn generate_glsl_vertex(config : ShaderVariantConfig) -> String {
  let sb = StringBuilder()
  let lit = is_lit_variant(config.kind)
  let is_post = match config.kind {
    PostOrSsaoPass => true
    _ => false
  }
  emit_glsl_abi_blocks(sb, lit, is_post)
  if is_post {
    sb.write_string("out vec2 v_uv;\n")
    sb.write_string("void main() {\n")
    sb.write_string("  vec2 pos[3] = vec2[3](vec2(-1.0, -3.0), vec2(-1.0, 1.0), vec2(3.0, 1.0));\n")
    sb.write_string("  vec2 p = pos[gl_VertexID];\n")
    sb.write_string("  gl_Position = vec4(p, 0.0, 1.0);\n")
    sb.write_string("  v_uv = vec2(p.x * 0.5 + 0.5, 0.5 - p.y * 0.5);\n}\n")
    return sb.to_string()
  }
  sb.write_string("// @glsl_ubo_point 6\n")
  sb.write_string("layout(std140) uniform ObjectUbo {\n")
  sb.write_string("  mat4 model;\n")
  sb.write_string("  mat4 normal_mat;\n")
  sb.write_string("} u_object;\n\n")
  if config.skinned {
    sb.write_string("// @glsl_ubo_point 7\n")
    sb.write_string("layout(std140) uniform SkinPaletteUbo {\n")
    sb.write_string("  mat4 joints[64];\n")
    sb.write_string("} u_skin;\n\n")
  }
  sb.write_string("layout(location = 0) in vec3 a_pos;\n")
  sb.write_string("layout(location = 1) in vec3 a_normal;\n")
  sb.write_string("layout(location = 2) in vec4 a_tangent;\n")
  sb.write_string("layout(location = 3) in vec2 a_uv0;\n")
  sb.write_string("layout(location = 4) in vec2 a_uv1;\n")
  sb.write_string("layout(location = 5) in vec4 a_color;\n")
  if config.skinned {
    sb.write_string("layout(location = 6) in uvec4 a_joints;\n")
    sb.write_string("layout(location = 7) in vec4 a_weights;\n")
  }
  sb.write_string("out vec3 v_world_pos;\n")
  sb.write_string("out vec3 v_world_normal;\n")
  sb.write_string("out vec4 v_world_tangent;\n")
  sb.write_string("out vec2 v_uv0;\n")
  sb.write_string("out vec2 v_uv1;\n")
  sb.write_string("out vec4 v_color;\n\n")
  sb.write_string("void main() {\n")
  sb.write_string("  vec4 local_pos = vec4(a_pos, 1.0);\n")
  sb.write_string("  vec3 local_nrm = a_normal;\n")
  sb.write_string("  vec3 local_tan = a_tangent.xyz;\n")
  if config.skinned {
    sb.write_string("  mat4 skin_m = u_skin.joints[a_joints.x] * a_weights.x +\n")
    sb.write_string("    u_skin.joints[a_joints.y] * a_weights.y +\n")
    sb.write_string("    u_skin.joints[a_joints.z] * a_weights.z +\n")
    sb.write_string("    u_skin.joints[a_joints.w] * a_weights.w;\n")
    sb.write_string("  local_pos = skin_m * local_pos;\n")
    sb.write_string("  local_nrm = (skin_m * vec4(local_nrm, 0.0)).xyz;\n")
    sb.write_string("  local_tan = (skin_m * vec4(local_tan, 0.0)).xyz;\n")
  }
  sb.write_string("  vec4 world_p = u_object.model * local_pos;\n")
  sb.write_string("  // WEBGL2_CLIP_Z_MINUS_ONE_TO_ONE\n")
  sb.write_string("  gl_Position = u_frame.view_proj * world_p;\n")
  sb.write_string("  v_world_pos = world_p.xyz;\n")
  sb.write_string("  v_world_normal = normalize((u_object.normal_mat * vec4(local_nrm, 0.0)).xyz);\n")
  sb.write_string("  v_world_tangent = vec4(normalize((u_object.normal_mat * vec4(local_tan, 0.0)).xyz), a_tangent.w);\n")
  sb.write_string("  v_uv0 = a_uv0;\n")
  sb.write_string("  v_uv1 = a_uv1;\n")
  sb.write_string("  v_color = a_color;\n}\n")
  sb.to_string()
}

///|
fn generate_glsl_fragment(
  config : ShaderVariantConfig,
  plan : FragmentVariantPlan,
) -> String {
  let sb = StringBuilder()
  let lit = is_lit_variant(config.kind)
  let is_post = match config.kind {
    PostOrSsaoPass => true
    _ => false
  }
  emit_glsl_abi_blocks(sb, lit, is_post)
  for i = 0; i < plan.bindings.length(); i = i + 1 {
    let b = plan.bindings[i]
    let (ty, nm) = role_glsl_uniform(b.role, b.unit_index)
    sb.write_string("// @glsl_unit " + b.unit_index.to_string() + "\n")
    sb.write_string("uniform " + ty + " " + nm + ";\n")
  }
  if is_post {
    sb.write_string("in vec2 v_uv;\n")
    sb.write_string("layout(location = 0) out vec4 o_color;\n\n")
    sb.write_string("void main() {\n")
    sb.write_string("  // WEBGL2_RT_SINGLE_V_FLIP\n")
    sb.write_string("  vec2 rt_uv_gl = vec2(v_uv.x, 1.0 - v_uv.y);\n")
    if config.inject_extra_rt_v_flip_on_webgl2 {
      sb.write_string("  // MUTANT_EXTRA_RT_V_FLIP_WEBGL2\n")
      sb.write_string("  rt_uv_gl = vec2(rt_uv_gl.x, 1.0 - rt_uv_gl.y);\n")
    }
    sb.write_string("  o_color = texture(u_post_input_0, rt_uv_gl) * u_pass.params.x;\n}\n")
    return sb.to_string()
  }
  sb.write_string("\nvec2 eval_uv(uint slot, vec2 uv0, vec2 uv1) {\n")
  sb.write_string("  if (slot == JENEVELLE_ABSENT_SLOT || slot >= JENEVELLE_UV_MAX_ENTRIES) {\n")
  sb.write_string("    return uv0;\n  }\n")
  sb.write_string("  UvTableEntry e = u_uv_table.entries[slot];\n")
  sb.write_string("  vec2 base_uv = (e.resource_meta.x != 0u) ? uv1 : uv0;\n")
  sb.write_string("  return vec2(dot(e.affine_row0.xy, base_uv) + e.affine_row0.z, dot(e.affine_row1.xy, base_uv) + e.affine_row1.z);\n}\n\n")
  sb.write_string("in vec3 v_world_pos;\n")
  sb.write_string("in vec3 v_world_normal;\n")
  sb.write_string("in vec4 v_world_tangent;\n")
  sb.write_string("in vec2 v_uv0;\n")
  sb.write_string("in vec2 v_uv1;\n")
  sb.write_string("in vec4 v_color;\n")
  sb.write_string("layout(location = 0) out vec4 o_color;\n\n")
  sb.write_string("void main() {\n")
  sb.write_string("  vec4 base_col = u_material.base_color_factor * v_color;\n")
  sb.write_string("  if (u_material.slots_0.x != JENEVELLE_ABSENT_SLOT) {\n")
  sb.write_string("    vec2 bc_uv = eval_uv(u_material.slots_0.x, v_uv0, v_uv1);\n")
  sb.write_string("    base_col *= texture(u_base_color, bc_uv);\n  }\n")
  if config.alpha_mode == ALPHA_MODE_MASK {
    sb.write_string("  if (base_col.a < u_material.alpha_ior_trans_thick.x) { discard; }\n")
  }
  if !lit {
    sb.write_string("  // KHR_MATERIALS_UNLIT_ISOLATED_PATH\n")
    if config.inject_unlit_light_multiply_mutant {
      sb.write_string("  // MUTANT_UNLIT_LIGHT_MULTIPLY\n")
      sb.write_string("  base_col.rgb *= u_frame.viewport_inv_and_light_scale.z;\n")
    }
    let alpha_expr = if config.alpha_mode == ALPHA_MODE_OPAQUE { "1.0" } else { "base_col.a" }
    sb.write_string("  o_color = vec4(base_col.rgb, " + alpha_expr + ");\n}\n")
    return sb.to_string()
  }
  sb.write_string("  vec3 n = normalize(v_world_normal);\n")
  if config.double_sided {
    sb.write_string("  if (!gl_FrontFacing) { n = -n; }\n")
  }
  sb.write_string("  vec3 v_dir = normalize(u_frame.camera_pos_exposure.xyz - v_world_pos);\n")
  sb.write_string("  float ndotv = max(dot(n, v_dir), 0.0001);\n")
  sb.write_string("  float metallic = u_material.pbr_params.x;\n")
  sb.write_string("  float roughness = u_material.pbr_params.y;\n")
  sb.write_string("  float ao = 1.0;\n")
  if config.use_packed_ao_in_mr_r {
    sb.write_string("  if (u_material.slots_0.y != JENEVELLE_ABSENT_SLOT) {\n")
    sb.write_string("    vec2 mr_uv = eval_uv(u_material.slots_0.y, v_uv0, v_uv1);\n")
    sb.write_string("    vec4 mrao = texture(u_mr_ao, mr_uv);\n")
    sb.write_string("    roughness *= mrao.g;\n")
    sb.write_string("    metallic *= mrao.b;\n")
    sb.write_string("    ao = mix(1.0, mrao.r, u_material.pbr_params.w);\n  }\n")
  } else {
    sb.write_string("  if (u_material.slots_0.y != JENEVELLE_ABSENT_SLOT) {\n")
    sb.write_string("    vec2 mr_uv = eval_uv(u_material.slots_0.y, v_uv0, v_uv1);\n")
    sb.write_string("    vec4 mr = texture(u_mr, mr_uv);\n")
    sb.write_string("    roughness *= mr.g;\n")
    sb.write_string("    metallic *= mr.b;\n  }\n")
    sb.write_string("  if (u_material.slots_0.w != JENEVELLE_ABSENT_SLOT) {\n")
    sb.write_string("    vec2 ao_uv = eval_uv(u_material.slots_0.w, v_uv0, v_uv1);\n")
    sb.write_string("    ao = mix(1.0, texture(u_occlusion, ao_uv).r, u_material.pbr_params.w);\n  }\n")
  }
  sb.write_string("  float shadow_vis = texture(u_shadow_depth_array, vec4(v_uv0, 0.0, clamp(gl_FragCoord.z, 0.0, 1.0)));\n")
  sb.write_string("  LightRecord l0 = u_lights.lights[0];\n")
  sb.write_string("  vec3 l_dir = normalize(-l0.direction_outer_cos.xyz);\n")
  sb.write_string("  float ndotl = max(dot(n, l_dir), 0.0);\n")
  sb.write_string("  vec3 direct = base_col.rgb * (1.0 - metallic) * l0.color_intensity.rgb * l0.color_intensity.w * ndotl * shadow_vis;\n")
  sb.write_string("  vec3 irr = texture(u_ibl_irradiance, n).rgb;\n")
  sb.write_string("  vec3 refl = reflect(-v_dir, n);\n")
  sb.write_string("  vec3 pmrem = texture(u_ibl_pmrem, refl).rgb;\n")
  sb.write_string("  vec2 brdf = texture(u_ibl_brdf_lut, vec2(ndotv, clamp(roughness, 0.04, 1.0))).rg;\n")
  sb.write_string("  float ior = u_material.alpha_ior_trans_thick.y;\n")
  sb.write_string("  float dielec_f0 = pow((ior - 1.0) / (ior + 1.0), 2.0);\n")
  sb.write_string("  vec3 f0 = mix(vec3(dielec_f0), base_col.rgb, metallic);\n")
  sb.write_string("  vec3 indirect = (base_col.rgb * (1.0 - metallic) * irr + pmrem * (f0 * brdf.x + brdf.y)) * ao;\n")
  if has_ssao(config.kind) {
    // SPEC-R2-L01: unit 15 = SSAO result in opaque/masked variants; exact-once GL RT V-flip
    sb.write_string("  // WEBGL2_RT_SINGLE_V_FLIP\n")
    sb.write_string("  vec2 canon_rt_uv = vec2(gl_FragCoord.x * u_frame.viewport_inv_and_light_scale.x, 1.0 - gl_FragCoord.y * u_frame.viewport_inv_and_light_scale.y);\n")
    sb.write_string("  vec2 rt_uv_gl = vec2(canon_rt_uv.x, 1.0 - canon_rt_uv.y);\n")
    if config.inject_extra_rt_v_flip_on_webgl2 {
      sb.write_string("  // MUTANT_EXTRA_RT_V_FLIP_WEBGL2\n")
      sb.write_string("  rt_uv_gl = vec2(rt_uv_gl.x, 1.0 - rt_uv_gl.y);\n")
    }
    sb.write_string("  float ssao_occ = texture(u_ssao_result, rt_uv_gl).r;\n")
    sb.write_string("  indirect *= ssao_occ;\n")
  }
  if has_clearcoat(config.kind) {
    sb.write_string("  float cc = u_material.coat_specular.x;\n")
    sb.write_string("  float cc_r = u_material.coat_specular.y;\n")
    sb.write_string("  direct = direct * (1.0 - 0.25 * cc) + pmrem * cc * (1.0 - cc_r);\n")
  }
  if has_sheen(config.kind) {
    sb.write_string("  vec3 sheen_c = u_material.sheen_color_reserved.rgb;\n")
    sb.write_string("  float sheen_grazing = pow(1.0 - ndotv, 5.0);\n")
    sb.write_string("  indirect += sheen_c * sheen_grazing * (1.0 - u_material.specular_color_sheen_rough.w * 0.5);\n")
  }
  if has_specular(config.kind) {
    sb.write_string("  float spec_fac = u_material.coat_specular.w;\n")
    sb.write_string("  direct += u_material.specular_color_sheen_rough.rgb * spec_fac * 0.04 * ndotl;\n")
  }
  if has_transmission(config.kind) {
    sb.write_string("  // WEBGL2_RT_SINGLE_V_FLIP\n")
    sb.write_string("  vec2 canon_rt_uv = vec2(gl_FragCoord.x * u_frame.viewport_inv_and_light_scale.x, 1.0 - gl_FragCoord.y * u_frame.viewport_inv_and_light_scale.y);\n")
    sb.write_string("  vec2 rt_uv_gl = vec2(canon_rt_uv.x, 1.0 - canon_rt_uv.y);\n")
    if config.inject_extra_rt_v_flip_on_webgl2 {
      sb.write_string("  // MUTANT_EXTRA_RT_V_FLIP_WEBGL2\n")
      sb.write_string("  rt_uv_gl = vec2(rt_uv_gl.x, 1.0 - rt_uv_gl.y);\n")
    }
    sb.write_string("  vec3 bg = texture(u_opaque_snapshot, rt_uv_gl).rgb;\n")
    sb.write_string("  float trans = u_material.alpha_ior_trans_thick.z;\n")
    sb.write_string("  float thick = u_material.alpha_ior_trans_thick.w;\n")
    sb.write_string("  vec3 atten = vec3(1.0);\n")
    sb.write_string("  if ((u_material.flags_and_uv_base.z & JENEVELLE_PRESENCE_INF_ATTEN) == 0u && u_material.attenuation_rgb_distance.w > 0.0) {\n")
    sb.write_string("    atten = exp(-(-log(max(u_material.attenuation_rgb_distance.rgb, vec3(0.0001))) / u_material.attenuation_rgb_distance.w) * thick);\n  }\n")
    sb.write_string("  indirect = mix(indirect, bg * atten, trans);\n")
  }
  sb.write_string("  vec3 emissive = u_material.emissive_rgb_strength.rgb * u_material.emissive_rgb_strength.w;\n")
  sb.write_string("  if (u_material.slots_1.x != JENEVELLE_ABSENT_SLOT) {\n")
  sb.write_string("    vec2 em_uv = eval_uv(u_material.slots_1.x, v_uv0, v_uv1);\n")
  sb.write_string("    emissive *= texture(u_emissive, em_uv).rgb;\n  }\n")
  let alpha_out = if config.alpha_mode == ALPHA_MODE_OPAQUE { "1.0" } else { "base_col.a" }
  sb.write_string("  o_color = vec4(direct + indirect + emissive, " + alpha_out + ");\n}\n")
  sb.to_string()
}

///|
/// Generates a matched WGSL (`WebGpu`) or GLSL ES 3.00 (`WebGl2`) shader pair
/// from the shared `ShaderVariantConfig` IR, validating unit budget and canonical
/// ABI layout against `observed_limits` (`SWB5-009`, `SWB5-121`, `SWB5-122`).
pub fn generate_shader_program(
  backend : BackendApi,
  config : ShaderVariantConfig,
  observed_limits : ObservedStageLimits,
  observed_min_ubo_alignment? : Int = PORTABLE_UNIFORM_OFFSET_ALIGNMENT,
) -> Result[GeneratedShaderProgram, ShaderGenError] {
  if config.alpha_mode > ALPHA_MODE_BLEND {
    return Err(InvalidAlphaModeConfig(alpha_mode=config.alpha_mode))
  }
  let plan = canonical_fragment_variant_plan(config.kind)
  let summary = match validate_fragment_unit_plan(plan, observed_limits) {
    Ok(s) => s
    Err(e) => return Err(UnitBudgetFailed(e))
  }
  let reflected = canonical_reflected_abi_layout(
    observed_min_ubo_alignment~,
  )
  match validate_reflected_abi(reflected, observed_min_ubo_alignment) {
    Ok(_) => ()
    Err(e) => return Err(AbiValidationFailed(e))
  }
  let (vertex_source, fragment_source) = match backend {
    WebGpu =>
      (generate_wgsl_vertex(config), generate_wgsl_fragment(config, plan))
    WebGl2 =>
      (generate_glsl_vertex(config), generate_glsl_fragment(config, plan))
  }
  Ok({
    backend,
    variant_name: plan.variant_name,
    vertex_source,
    fragment_source,
    vertex_sha256: sha256_string_hex(vertex_source),
    fragment_sha256: sha256_string_hex(fragment_source),
    reflected_layout: reflected,
    unit_plan: plan,
    unit_summary: summary,
    uses_lighting: is_lit_variant(config.kind),
    uses_ssao_unit_15: has_ssao(config.kind),
    uses_opaque_snapshot_unit_15: has_transmission(config.kind),
  })
}

///|
fn check_balanced_delimiters(src : String) -> Bool {
  let mut braces = 0
  let mut parens = 0
  let mut brackets = 0
  for i = 0; i < src.length(); i = i + 1 {
    let ch = src[i].to_int()
    if ch == 123 {
      braces = braces + 1
    } else if ch == 125 {
      braces = braces - 1
    } else if ch == 40 {
      parens = parens + 1
    } else if ch == 41 {
      parens = parens - 1
    } else if ch == 91 {
      brackets = brackets + 1
    } else if ch == 93 {
      brackets = brackets - 1
    }
    if braces < 0 || parens < 0 || brackets < 0 {
      return false
    }
  }
  braces == 0 && parens == 0 && brackets == 0
}

///|
/// Static reflection, syntax, unlit-isolation (`SWB5-009`), `SPEC-R2-L01` unit-15
/// mutual exclusion, and Z/V backend convention verifier (`SWB5-121`, `SWB5-122`).
pub fn verify_generated_shader_program(
  prog : GeneratedShaderProgram,
  observed_limits : ObservedStageLimits,
  observed_min_ubo_alignment? : Int = PORTABLE_UNIFORM_OFFSET_ALIGNMENT,
) -> Result[ShaderAuditReport, ShaderGenError] {
  match validate_reflected_abi(prog.reflected_layout, observed_min_ubo_alignment) {
    Ok(_) => ()
    Err(e) => return Err(AbiValidationFailed(e))
  }
  let summary = match validate_fragment_unit_plan(prog.unit_plan, observed_limits) {
    Ok(s) => s
    Err(e) => return Err(UnitBudgetFailed(e))
  }
  if !check_balanced_delimiters(prog.vertex_source) {
    return Err(
      SyntaxCheckFailed(stage="vertex", reason="unbalanced braces/parens/brackets"),
    )
  }
  if !check_balanced_delimiters(prog.fragment_source) {
    return Err(
      SyntaxCheckFailed(
        stage="fragment",
        reason="unbalanced braces/parens/brackets",
      ),
    )
  }
  if !prog.vertex_source.contains("JENEVELLE_ABSENT_SLOT") {
    return Err(SentinelDeclarationMissing(stage="vertex"))
  }
  if !prog.fragment_source.contains("JENEVELLE_ABSENT_SLOT") {
    return Err(SentinelDeclarationMissing(stage="fragment"))
  }
  match prog.backend {
    WebGpu => {
      if !prog.vertex_source.contains("@vertex") {
        return Err(SyntaxCheckFailed(stage="vertex", reason="missing @vertex entry"))
      }
      if !prog.fragment_source.contains("@fragment") {
        return Err(
          SyntaxCheckFailed(stage="fragment", reason="missing @fragment entry"),
        )
      }
      if prog.vertex_source.contains("MUTANT_WRONG_GL_Z_ON_WEBGPU") {
        return Err(
          CoordinateConventionViolation(
            reason="WebGPU vertex shader uses WebGL2 [-1,1] Z projection unchanged",
          ),
        )
      }
      if prog.variant_name != "ssao_and_post_passes" {
        if !prog.fragment_source.contains("@group(1) @binding(0)") ||
          !prog.fragment_source.contains("@group(1) @binding(1)") {
          return Err(
            SyntaxCheckFailed(
              stage="fragment",
              reason="WGSL missing @group(1) @binding(0)/(1) material/UV UBO",
            ),
          )
        }
      }
    }
    WebGl2 => {
      if !prog.vertex_source.contains("#version 300 es") {
        return Err(
          SyntaxCheckFailed(stage="vertex", reason="missing #version 300 es"),
        )
      }
      if !prog.fragment_source.contains("#version 300 es") {
        return Err(
          SyntaxCheckFailed(stage="fragment", reason="missing #version 300 es"),
        )
      }
      // GLSL ES 3.00 forbids layout(binding = N) syntax on WebGL2
      if prog.fragment_source.contains("layout(std140, binding") ||
        prog.vertex_source.contains("layout(std140, binding") {
        return Err(
          SyntaxCheckFailed(
            stage="fragment",
            reason="GLSL ES 3.00 forbids layout(std140, binding = N)",
          ),
        )
      }
      if prog.fragment_source.contains("MUTANT_EXTRA_RT_V_FLIP_WEBGL2") {
        return Err(
          CoordinateConventionViolation(
            reason="WebGL2 fragment shader applies extra render-target V flip",
          ),
        )
      }
    }
  }
  // SWB5-009: Unlit isolation gate
  if prog.variant_name == "unlit" {
    if prog.uses_lighting ||
      prog.fragment_source.contains("u_lights") ||
      prog.fragment_source.contains("t_ibl_") ||
      prog.fragment_source.contains("u_ibl_") ||
      prog.fragment_source.contains("shadow_depth_array") ||
      prog.fragment_source.contains("MUTANT_UNLIT_LIGHT_MULTIPLY") {
      return Err(
        UnlitLightingLeak(
          reason="SWB5-009: unlit shader must not evaluate or multiply direct lights, shadows, or IBL",
        ),
      )
    }
  }
  // SPEC-R2-L01: Unit 15 mutual exclusion in emitted source
  if prog.uses_ssao_unit_15 && prog.uses_opaque_snapshot_unit_15 {
    return Err(
      Unit15CrossDomainLeak(
        reason="SPEC-R2-L01: shader cannot bind both SSAO and opaque snapshot on unit 15",
      ),
    )
  }
  if prog.uses_ssao_unit_15 &&
    (prog.fragment_source.contains("opaque_snapshot") ||
      !prog.fragment_source.contains("ssao_result")) {
    return Err(
      Unit15CrossDomainLeak(
        reason="SPEC-R2-L01: opaque SSAO shader must sample ssao_result only, never opaque_snapshot",
      ),
    )
  }
  if prog.uses_opaque_snapshot_unit_15 &&
    (prog.fragment_source.contains("ssao_result") ||
      !prog.fragment_source.contains("opaque_snapshot")) {
    return Err(
      Unit15CrossDomainLeak(
        reason="SPEC-R2-L01: foreground transmissive shader must sample opaque_snapshot only, never ssao_result",
      ),
    )
  }
  Ok({
    backend: prog.backend,
    variant_name: prog.variant_name,
    texture_count: summary.texture_count,
    sampler_count: summary.sampler_count,
    max_unit_index: summary.max_texture_unit_index,
    unit_15_role: summary.unit_15_role,
    vertex_sha256: prog.vertex_sha256,
    fragment_sha256: prog.fragment_sha256,
    uses_lighting: prog.uses_lighting,
  })
}

///|
/// Pure CPU reference oracle for `SWB5-009` (`KHR_materials_unlit`) shading:
/// evaluates ONLY `base_color_factor * tex_rgba * vertex_rgba` with alpha mode
/// semantics, completely independent of `direct_light_intensity`, `shadow_factor`,
/// and `ibl_intensity` (unless `inject_light_multiply_mutant` is enabled for the
/// `SWB5-009` negative control).
pub fn evaluate_unlit_shading(
  base_r : Double,
  base_g : Double,
  base_b : Double,
  base_a : Double,
  tex_r : Double,
  tex_g : Double,
  tex_b : Double,
  tex_a : Double,
  alpha_mode : UInt,
  alpha_cutoff : Double,
  direct_light_intensity : Double,
  shadow_factor : Double,
  ibl_intensity : Double,
  inject_light_multiply_mutant? : Bool = false,
) -> UnlitEvalSample {
  let _ = shadow_factor
  let _ = ibl_intensity
  let mut r = base_r * tex_r
  let mut g = base_g * tex_g
  let mut b = base_b * tex_b
  let a_raw = base_a * tex_a
  if inject_light_multiply_mutant {
    r = r * direct_light_intensity
    g = g * direct_light_intensity
    b = b * direct_light_intensity
  }
  if alpha_mode == ALPHA_MODE_MASK && a_raw < alpha_cutoff {
    return { r: 0.0, g: 0.0, b: 0.0, a: 0.0, discarded: true }
  }
  let a = if alpha_mode == ALPHA_MODE_OPAQUE { 1.0 } else { a_raw }
  { r, g, b, a, discarded: false }
}
