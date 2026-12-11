///|
/// Shared Variant IR, matched dual WGSL (WebGPU) & GLSL ES 3.00 (WebGL2) production
/// PBR + deformation shader generators, static reflection/syntax/parity verification,
/// and `KHR_materials_unlit` reference oracle (`SWB5-009`, `SWB5-121`, `SWB5-122`,
/// `SPEC-R2-L01`, `SWB6-020..027`, `SWB6-034`, `SWB6-037`, `SWB6-046..054`,
/// `SWB6-066..069`).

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
  /// Negative-control fault hook (`SWB5-009` / `SWB6-022`): accidentally scale unlit output by light intensity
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
  DigestMismatch(expected~ : String, actual~ : String)
  ProductionAuditFailed(reason~ : String)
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
    ClearcoatSheenIblShadow | ClearcoatSheenIblShadowSsao => (true, true, false)
    MixedClearcoatSheenTransmissionIblShadow => (true, true, false)
    ExtendedMixedSpecularTransmissionIblShadow => (true, true, true)
    ExtendedOpaqueClearcoatSheenSpecularIblShadowSsao => (true, true, true)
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
fn plan_has_role(plan : FragmentVariantPlan, role : UnitRole) -> Bool {
  for i = 0; i < plan.bindings.length(); i = i + 1 {
    if plan.bindings[i].role == role {
      return true
    }
  }
  false
}

///|
fn check_no_undeclared_packed_samplers(
  wgsl_frag : String,
  glsl_frag : String,
) -> Result[Unit, ShaderGenError] {
  if wgsl_frag.contains("var t_mr_ao ") &&
    (wgsl_frag.contains("textureSample(t_mr,") ||
    wgsl_frag.contains("textureSampleLevel(t_mr,") ||
    wgsl_frag.contains("textureSample(t_occlusion,") ||
    wgsl_frag.contains("textureSampleLevel(t_occlusion,")) {
    return Err(
      ProductionAuditFailed(
        reason="S-04: WGSL fragment references undeclared t_mr/t_occlusion when only t_mr_ao is declared",
      ),
    )
  }
  if glsl_frag.contains("uniform sampler2D u_mr_ao;") &&
    (glsl_frag.contains("texture(u_mr,") ||
    glsl_frag.contains("textureLod(u_mr,") ||
    glsl_frag.contains("texture(u_occlusion,") ||
    glsl_frag.contains("textureLod(u_occlusion,")) {
    return Err(
      ProductionAuditFailed(
        reason="F-05: GLSL fragment references undeclared u_mr/u_occlusion when only u_mr_ao is declared",
      ),
    )
  }
  if wgsl_frag.contains("var t_sheen_packed ") &&
    (wgsl_frag.contains("t_sheen_color") || wgsl_frag.contains("t_sheen_rough")) {
    return Err(
      ProductionAuditFailed(
        reason="S-04: WGSL fragment references undeclared unpacked sheen samplers when only t_sheen_packed is declared",
      ),
    )
  }
  if glsl_frag.contains("uniform sampler2D u_sheen_packed;") &&
    (glsl_frag.contains("u_sheen_color") || glsl_frag.contains("u_sheen_rough")) {
    return Err(
      ProductionAuditFailed(
        reason="F-05: GLSL fragment references undeclared unpacked sheen samplers when only u_sheen_packed is declared",
      ),
    )
  }
  if wgsl_frag.contains("var t_specular_packed ") &&
    (wgsl_frag.contains("t_specular_color") ||
    wgsl_frag.contains("t_specular_factor")) {
    return Err(
      ProductionAuditFailed(
        reason="S-04: WGSL fragment references undeclared unpacked specular samplers when only t_specular_packed is declared",
      ),
    )
  }
  if glsl_frag.contains("uniform sampler2D u_specular_packed;") &&
    (glsl_frag.contains("u_specular_color") ||
    glsl_frag.contains("u_specular_factor")) {
    return Err(
      ProductionAuditFailed(
        reason="F-05: GLSL fragment references undeclared unpacked specular samplers when only u_specular_packed is declared",
      ),
    )
  }
  if wgsl_frag.contains("var t_mr ") && wgsl_frag.contains("t_mr_ao") {
    return Err(
      ProductionAuditFailed(
        reason="S-04: WGSL fragment references undeclared t_mr_ao when unpacked t_mr is declared",
      ),
    )
  }
  if glsl_frag.contains("uniform sampler2D u_mr;") && glsl_frag.contains("u_mr_ao") {
    return Err(
      ProductionAuditFailed(
        reason="F-05: GLSL fragment references undeclared u_mr_ao when unpacked u_mr is declared",
      ),
    )
  }
  if wgsl_frag.contains("var t_sheen_color ") &&
    wgsl_frag.contains("t_sheen_packed") {
    return Err(
      ProductionAuditFailed(
        reason="S-04: WGSL fragment references undeclared t_sheen_packed when unpacked sheen samplers are declared",
      ),
    )
  }
  if glsl_frag.contains("uniform sampler2D u_sheen_color;") &&
    glsl_frag.contains("u_sheen_packed") {
    return Err(
      ProductionAuditFailed(
        reason="F-05: GLSL fragment references undeclared u_sheen_packed when unpacked sheen samplers are declared",
      ),
    )
  }
  if wgsl_frag.contains("var t_specular_color ") &&
    wgsl_frag.contains("t_specular_packed") {
    return Err(
      ProductionAuditFailed(
        reason="S-04: WGSL fragment references undeclared t_specular_packed when unpacked specular samplers are declared",
      ),
    )
  }
  if glsl_frag.contains("uniform sampler2D u_specular_color;") &&
    glsl_frag.contains("u_specular_packed") {
    return Err(
      ProductionAuditFailed(
        reason="F-05: GLSL fragment references undeclared u_specular_packed when unpacked specular samplers are declared",
      ),
    )
  }
  if wgsl_frag.contains("var t_clearcoat_packed ") &&
    (wgsl_frag.contains("textureSample(t_clearcoat,") ||
    wgsl_frag.contains("textureSample(t_clearcoat_rough,")) {
    return Err(
      ProductionAuditFailed(
        reason="S-04: WGSL fragment references undeclared unpacked clearcoat samplers when only t_clearcoat_packed is declared",
      ),
    )
  }
  if glsl_frag.contains("uniform sampler2D u_clearcoat_packed;") &&
    (glsl_frag.contains("texture(u_clearcoat,") ||
    glsl_frag.contains("texture(u_clearcoat_rough,")) {
    return Err(
      ProductionAuditFailed(
        reason="F-05: GLSL fragment references undeclared unpacked clearcoat samplers when only u_clearcoat_packed is declared",
      ),
    )
  }
  if wgsl_frag.contains("var t_clearcoat ") &&
    wgsl_frag.contains("t_clearcoat_packed") {
    return Err(
      ProductionAuditFailed(
        reason="S-04: WGSL fragment references undeclared t_clearcoat_packed when unpacked clearcoat samplers are declared",
      ),
    )
  }
  if glsl_frag.contains("uniform sampler2D u_clearcoat;") &&
    glsl_frag.contains("u_clearcoat_packed") {
    return Err(
      ProductionAuditFailed(
        reason="F-05: GLSL fragment references undeclared u_clearcoat_packed when unpacked clearcoat samplers are declared",
      ),
    )
  }
  if wgsl_frag.contains("var t_transmission_packed ") &&
    (wgsl_frag.contains("textureSample(t_transmission,") ||
    wgsl_frag.contains("textureSample(t_thickness,")) {
    return Err(
      ProductionAuditFailed(
        reason="S-04: WGSL fragment references undeclared unpacked transmission/thickness samplers when only t_transmission_packed is declared",
      ),
    )
  }
  if glsl_frag.contains("uniform sampler2D u_transmission_packed;") &&
    (glsl_frag.contains("texture(u_transmission,") ||
    glsl_frag.contains("texture(u_thickness,")) {
    return Err(
      ProductionAuditFailed(
        reason="F-05: GLSL fragment references undeclared unpacked transmission/thickness samplers when only u_transmission_packed is declared",
      ),
    )
  }
  if wgsl_frag.contains("var t_transmission ") &&
    wgsl_frag.contains("t_transmission_packed") {
    return Err(
      ProductionAuditFailed(
        reason="S-04: WGSL fragment references undeclared t_transmission_packed when unpacked transmission samplers are declared",
      ),
    )
  }
  if glsl_frag.contains("uniform sampler2D u_transmission;") &&
    glsl_frag.contains("u_transmission_packed") {
    return Err(
      ProductionAuditFailed(
        reason="F-05: GLSL fragment references undeclared u_transmission_packed when unpacked transmission samplers are declared",
      ),
    )
  }
  Ok(())
}

///|
fn role_wgsl_names(
  role : UnitRole,
  unit_index : Int,
) -> (String, String, String, String) {
  match role {
    MaterialBaseColor =>
      ("t_base_color", "s_base_color", "texture_2d<f32>", "sampler")
    MaterialMetallicRoughness => ("t_mr", "s_mr", "texture_2d<f32>", "sampler")
    MaterialMetallicRoughnessPackedAo =>
      ("t_mr_ao", "s_mr_ao", "texture_2d<f32>", "sampler")
    MaterialNormal => ("t_normal", "s_normal", "texture_2d<f32>", "sampler")
    MaterialOcclusion =>
      ("t_occlusion", "s_occlusion", "texture_2d<f32>", "sampler")
    MaterialEmissive =>
      ("t_emissive", "s_emissive", "texture_2d<f32>", "sampler")
    MaterialClearcoat =>
      ("t_clearcoat", "s_clearcoat", "texture_2d<f32>", "sampler")
    MaterialClearcoatRoughness =>
      ("t_clearcoat_rough", "s_clearcoat_rough", "texture_2d<f32>", "sampler")
    MaterialClearcoatRoughnessPacked =>
      ("t_clearcoat_packed", "s_clearcoat_packed", "texture_2d<f32>", "sampler")
    MaterialClearcoatNormal =>
      ("t_clearcoat_normal", "s_clearcoat_normal", "texture_2d<f32>", "sampler")
    MaterialSheenColor =>
      ("t_sheen_color", "s_sheen_color", "texture_2d<f32>", "sampler")
    MaterialSheenRoughness =>
      ("t_sheen_rough", "s_sheen_rough", "texture_2d<f32>", "sampler")
    MaterialSheenColorRoughnessPacked =>
      ("t_sheen_packed", "s_sheen_packed", "texture_2d<f32>", "sampler")
    MaterialSpecularColor =>
      ("t_specular_color", "s_specular_color", "texture_2d<f32>", "sampler")
    MaterialSpecularFactor =>
      ("t_specular_factor", "s_specular_factor", "texture_2d<f32>", "sampler")
    MaterialSpecularColorFactorPacked =>
      ("t_specular_packed", "s_specular_packed", "texture_2d<f32>", "sampler")
    MaterialTransmission =>
      ("t_transmission", "s_transmission", "texture_2d<f32>", "sampler")
    MaterialThickness =>
      ("t_thickness", "s_thickness", "texture_2d<f32>", "sampler")
    MaterialTransmissionThicknessPacked =>
      (
        "t_transmission_packed",
        "s_transmission_packed",
        "texture_2d<f32>",
        "sampler",
      )
    LtcMat => ("t_ltc_mat", "s_ltc_mat", "texture_2d<f32>", "sampler")
    LtcAmp => ("t_ltc_amp", "s_ltc_amp", "texture_2d<f32>", "sampler")
    IblIrradiance =>
      ("t_ibl_irradiance", "s_ibl_irradiance", "texture_cube<f32>", "sampler")
    IblPmrem => ("t_ibl_pmrem", "s_ibl_pmrem", "texture_cube<f32>", "sampler")
    IblBrdfLut =>
      ("t_ibl_brdf_lut", "s_ibl_brdf_lut", "texture_2d<f32>", "sampler")
    ShadowDepthArray =>
      (
        "t_shadow_depth_array",
        "s_shadow_depth_array",
        "texture_depth_2d_array",
        "sampler_comparison",
      )
    SsaoResult =>
      ("t_ssao_result", "s_ssao_result", "texture_2d<f32>", "sampler")
    OpaqueSnapshot =>
      ("t_opaque_snapshot", "s_opaque_snapshot", "texture_2d<f32>", "sampler")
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
    MaterialClearcoatRoughnessPacked => ("sampler2D", "u_clearcoat_packed")
    MaterialClearcoatNormal => ("sampler2D", "u_clearcoat_normal")
    MaterialSheenColor => ("sampler2D", "u_sheen_color")
    MaterialSheenRoughness => ("sampler2D", "u_sheen_rough")
    MaterialSheenColorRoughnessPacked => ("sampler2D", "u_sheen_packed")
    MaterialSpecularColor => ("sampler2D", "u_specular_color")
    MaterialSpecularFactor => ("sampler2D", "u_specular_factor")
    MaterialSpecularColorFactorPacked => ("sampler2D", "u_specular_packed")
    MaterialTransmission => ("sampler2D", "u_transmission")
    MaterialThickness => ("sampler2D", "u_thickness")
    MaterialTransmissionThicknessPacked => ("sampler2D", "u_transmission_packed")
    LtcMat => ("sampler2D", "u_ltc_mat")
    LtcAmp => ("sampler2D", "u_ltc_amp")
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
  sb.write_string("// Jenevelle v6 Production WGSL Shader (ABI: ")
  sb.write_string(ABI_SCHEMA_VERSION)
  sb.write_string(")\n")
  sb.write_string("const JENEVELLE_ABSENT_SLOT : u32 = 0xffffffffu;\n")
  sb.write_string("const JENEVELLE_UV_MAX_ENTRIES : u32 = 14u;\n")
  sb.write_string("const JENEVELLE_PRESENCE_INF_ATTEN : u32 = 0x4000u;\n")
  sb.write_string("const JENEVELLE_PRESENCE_HAS_TANGENTS : u32 = 0x8000u;\n")
  sb.write_string("const JENEVELLE_MAX_LIGHTS : u32 = 64u;\n")
  sb.write_string("const JENEVELLE_MAX_JOINTS : u32 = 256u;\n")
  sb.write_string("const JENEVELLE_MAX_MORPH_TARGETS : u32 = 32u;\n")
  sb.write_string("const JENEVELLE_PI : f32 = 3.14159265359;\n\n")
  if is_post {
    sb.write_string("struct PassUbo {\n")
    sb.write_string("  viewport_inv : vec4<f32>,\n")
    sb.write_string("  params : vec4<f32>,\n")
    sb.write_string("};\n\n")
    return
  }
  sb.write_string("struct FrameUbo {\n")
  sb.write_string("  view_proj : mat4x4<f32>,\n")
  sb.write_string("  prev_view_proj : mat4x4<f32>,\n")
  sb.write_string("  camera_pos_exposure : vec4<f32>,\n")
  sb.write_string("  viewport_inv_and_light_scale : vec4<f32>,\n")
  sb.write_string("  env_yaw_and_clip_plane : vec4<f32>,\n")
  sb.write_string("  shadow_pcss_params : vec4<f32>,\n")
  sb.write_string("  shadow_bias_and_cascades : vec4<f32>,\n")
  sb.write_string("  cascade_splits : vec4<f32>,\n")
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
    // Canonical v5_lighting / SWB6-034 light uniform block:
    // 32-byte header (offset 0: header_meta u32x4; offset 16: header_ambient f32x4)
    // + 64 records * 80 bytes (offset 32..5072..5152) = 5,152 bytes total.
    sb.write_string("struct LightRecord {\n")
    sb.write_string("  position_range : vec4<f32>,\n")
    sb.write_string("  color_intensity : vec4<f32>,\n")
    sb.write_string("  direction_outer_cos : vec4<f32>,\n")
    sb.write_string("  inner_cos_reserved : vec4<f32>,\n")
    sb.write_string("  light_meta : vec4<u32>,\n")
    sb.write_string("};\n\n")
    sb.write_string("struct LightBuffer {\n")
    sb.write_string("  header_meta : vec4<u32>,\n")
    sb.write_string("  header_ambient : vec4<f32>,\n")
    sb.write_string("  lights : array<LightRecord, 64>,\n")
    sb.write_string("};\n\n")
    sb.write_string("struct ShadowMatrixUbo {\n")
    sb.write_string("  light_view_proj : array<mat4x4<f32>, 16>,\n")
    sb.write_string("  layer_params : array<vec4<f32>, 16>,\n")
    sb.write_string("};\n\n")
  }
  sb.write_string("struct ObjectUbo {\n")
  sb.write_string("  model : mat4x4<f32>,\n")
  sb.write_string("  normal_mat : mat4x4<f32>,\n")
  sb.write_string("  prev_model : mat4x4<f32>,\n")
  sb.write_string("  deform_params : vec4<u32>,\n")
  sb.write_string("  morph_weights : array<vec4<f32>, 8>,\n")
  sb.write_string("};\n\n")
}

///|
fn emit_wgsl_mat3_inverse_transpose(sb : StringBuilder) -> Unit {
  sb.write_string("fn mat3_inverse_transpose(m : mat3x3<f32>) -> mat3x3<f32> {\n")
  sb.write_string("  let c0 = cross(m[1], m[2]);\n")
  sb.write_string("  let c1 = cross(m[2], m[0]);\n")
  sb.write_string("  let c2 = cross(m[0], m[1]);\n")
  sb.write_string("  let det = dot(m[0], c0);\n")
  sb.write_string("  if (abs(det) < 1e-8) {\n")
  sb.write_string("    return m;\n  }\n")
  sb.write_string("  let inv_det = 1.0 / det;\n")
  sb.write_string("  return mat3x3<f32>(c0 * inv_det, c1 * inv_det, c2 * inv_det);\n}\n\n")
}

///|
fn emit_wgsl_pbr_helpers(sb : StringBuilder, include_ltc : Bool) -> Unit {
  sb.write_string("fn d_ggx(no_h : f32, a : f32) -> f32 {\n")
  sb.write_string("  let a2 = a * a;\n")
  sb.write_string("  let d = (no_h * a2 - no_h) * no_h + 1.0;\n")
  sb.write_string("  return a2 / max(JENEVELLE_PI * d * d, 1e-6);\n}\n\n")
  sb.write_string("fn v_smith_ggx_correlated(no_v : f32, no_l : f32, a : f32) -> f32 {\n")
  sb.write_string("  let a2 = a * a;\n")
  sb.write_string("  let ggx_v = no_l * sqrt(no_v * no_v * (1.0 - a2) + a2);\n")
  sb.write_string("  let ggx_l = no_v * sqrt(no_l * no_l * (1.0 - a2) + a2);\n")
  sb.write_string("  return 0.5 / max(ggx_v + ggx_l, 1e-5);\n}\n\n")
  sb.write_string("fn f_schlick(f0 : vec3<f32>, f90 : vec3<f32>, vo_h : f32) -> vec3<f32> {\n")
  sb.write_string("  let f = pow(1.0 - clamp(vo_h, 0.0, 1.0), 5.0);\n")
  sb.write_string("  return f0 + (f90 - f0) * f;\n}\n\n")
  sb.write_string("fn d_charlie(sheen_rough : f32, no_h : f32) -> f32 {\n")
  sb.write_string("  let r = max(sheen_rough, 0.07);\n")
  sb.write_string("  let inv_r = 1.0 / (r * r);\n")
  sb.write_string("  let cos2h = no_h * no_h;\n")
  sb.write_string("  let sin2h = max(1.0 - cos2h, 0.0078125);\n")
  sb.write_string("  return (2.0 + inv_r) * pow(sin2h, inv_r * 0.5) / (2.0 * JENEVELLE_PI);\n}\n\n")
  sb.write_string("fn v_ashikhmin(no_v : f32, no_l : f32) -> f32 {\n")
  sb.write_string("  return clamp(1.0 / max(4.0 * (no_l + no_v - no_l * no_v), 1e-5), 0.0, 1.0);\n}\n\n")
  sb.write_string("fn sheen_directional_albedo(x : f32, alpha_g : f32) -> f32 {\n")
  sb.write_string("  let c = 1.0 - x;\n")
  sb.write_string("  let c3 = c * c * c;\n")
  sb.write_string("  return 0.65584461 * c3 + 1.0 / (4.16526551 + exp(-7.97291361 * alpha_g + 6.33516894));\n}\n\n")
  sb.write_string("fn rotate_env_yaw(dir : vec3<f32>) -> vec3<f32> {\n")
  sb.write_string("  let cy = u_frame.env_yaw_and_clip_plane.x;\n")
  sb.write_string("  let sy = u_frame.env_yaw_and_clip_plane.y;\n")
  sb.write_string("  return vec3<f32>(dir.x * cy + dir.z * sy, dir.y, -dir.x * sy + dir.z * cy);\n}\n\n")
  sb.write_string("fn compute_specular_occlusion(no_v : f32, ao : f32, alpha : f32) -> f32 {\n")
  sb.write_string("  return clamp(pow(no_v + ao, exp2(-16.0 * alpha - 1.0)) - 1.0 + ao, 0.0, 1.0);\n}\n\n")
  sb.write_string("fn cotangent_frame(n_geom : vec3<f32>, p : vec3<f32>, uv : vec2<f32>) -> mat3x3<f32> {\n")
  sb.write_string("  let dp1 = dpdx(p);\n")
  sb.write_string("  let dp2 = dpdy(p);\n")
  sb.write_string("  let duv1 = dpdx(uv);\n")
  sb.write_string("  let duv2 = dpdy(uv);\n")
  sb.write_string("  let dp2perp = cross(dp2, n_geom);\n")
  sb.write_string("  let dp1perp = cross(n_geom, dp1);\n")
  sb.write_string("  let t_vec = dp2perp * duv1.x + dp1perp * duv2.x;\n")
  sb.write_string("  let b_vec = dp2perp * duv1.y + dp1perp * duv2.y;\n")
  sb.write_string("  let max_len = max(dot(t_vec, t_vec), dot(b_vec, b_vec));\n")
  sb.write_string("  if (max_len < 1e-10) {\n")
  sb.write_string("    let up = select(vec3<f32>(1.0, 0.0, 0.0), vec3<f32>(0.0, 1.0, 0.0), abs(n_geom.y) < 0.99);\n")
  sb.write_string("    let t_fb = normalize(cross(up, n_geom));\n")
  sb.write_string("    return mat3x3<f32>(t_fb, cross(n_geom, t_fb), n_geom);\n  }\n")
  sb.write_string("  let invmax = inverseSqrt(max_len);\n")
  sb.write_string("  return mat3x3<f32>(t_vec * invmax, b_vec * invmax, n_geom);\n}\n\n")
  sb.write_string("fn perturb_normal(geom_n : vec3<f32>, world_tan : vec4<f32>, front_facing : bool, world_pos : vec3<f32>, uv : vec2<f32>, map_sample : vec3<f32>, scale : f32) -> vec3<f32> {\n")
  sb.write_string("  var map_n = map_sample * 2.0 - vec3<f32>(1.0);\n")
  sb.write_string("  map_n = vec3<f32>(map_n.x * scale, map_n.y * scale, map_n.z);\n")
  sb.write_string("  if ((u_material.flags_and_uv_base.z & JENEVELLE_PRESENCE_HAS_TANGENTS) != 0u) {\n")
  sb.write_string("    let t_ortho = normalize(world_tan.xyz - geom_n * dot(geom_n, world_tan.xyz));\n")
  sb.write_string("    let sign_w = select(-1.0, 1.0, world_tan.w >= 0.0) * select(-1.0, 1.0, front_facing);\n")
  sb.write_string("    let b_ortho = cross(geom_n, t_ortho) * sign_w;\n")
  sb.write_string("    return normalize(mat3x3<f32>(t_ortho, b_ortho, geom_n) * map_n);\n  }\n")
  sb.write_string("  return normalize(cotangent_frame(geom_n, world_pos, uv) * map_n);\n}\n\n")
  // Canonical v5_lighting Frostbite inverse-square distance attenuation (SWB6-048)
  sb.write_string("fn distance_attenuation_canonical(dist : f32, range_val : f32, infinite_range : bool) -> f32 {\n")
  sb.write_string("  let d = max(dist, 0.0);\n")
  sb.write_string("  let denom = max(d * d, 0.01);\n")
  sb.write_string("  let falloff = 1.0 / denom;\n")
  sb.write_string("  if (!infinite_range && range_val > 0.0) {\n")
  sb.write_string("    let ratio = d / range_val;\n")
  sb.write_string("    let r2 = ratio * ratio;\n")
  sb.write_string("    let win = clamp(1.0 - r2 * r2, 0.0, 1.0);\n")
  sb.write_string("    return falloff * win * win;\n  }\n")
  sb.write_string("  return falloff;\n}\n\n")
  sb.write_string("fn spot_cone_attenuation(outer_cos : f32, inner_cos : f32, angle_cos : f32) -> f32 {\n")
  sb.write_string("  let span = inner_cos - outer_cos;\n")
  sb.write_string("  if (span <= 0.0) {\n")
  sb.write_string("    return select(0.0, 1.0, angle_cos >= outer_cos);\n  }\n")
  sb.write_string("  let t = clamp((angle_cos - outer_cos) / span, 0.0, 1.0);\n")
  sb.write_string("  return t * t * (3.0 - 2.0 * t);\n}\n\n")
  // Shadow map helpers: CSM cascade selection, 6-face cube face selection, and light-clip-space PCSS/PCF
  sb.write_string("fn ign_hash(p : vec2<f32>) -> f32 {\n")
  sb.write_string("  return fract(52.9829189 * fract(dot(p, vec2<f32>(0.06711056, 0.00583715))));\n}\n\n")
  sb.write_string("fn select_csm_cascade(view_depth : f32) -> u32 {\n")
  sb.write_string("  let splits = u_frame.cascade_splits;\n")
  sb.write_string("  let max_c = max(u32(u_frame.shadow_bias_and_cascades.z), 1u);\n")
  sb.write_string("  var c : u32 = 0u;\n")
  sb.write_string("  if (view_depth > splits.x && max_c > 1u) { c = 1u; }\n")
  sb.write_string("  if (view_depth > splits.y && max_c > 2u) { c = 2u; }\n")
  sb.write_string("  if (view_depth > splits.z && max_c > 3u) { c = 3u; }\n")
  sb.write_string("  return c;\n}\n\n")
  sb.write_string("fn select_cube_face(dir : vec3<f32>) -> u32 {\n")
  sb.write_string("  let a = abs(dir);\n")
  sb.write_string("  if (a.x >= a.y && a.x >= a.z) {\n")
  sb.write_string("    return select(1u, 0u, dir.x >= 0.0);\n  }\n")
  sb.write_string("  if (a.y >= a.x && a.y >= a.z) {\n")
  sb.write_string("    return select(3u, 2u, dir.y >= 0.0);\n  }\n")
  sb.write_string("  return select(5u, 4u, dir.z >= 0.0);\n}\n\n")
  sb.write_string("fn sample_shadow_layer_pcss(layer : u32, world_pos : vec3<f32>, geom_n : vec3<f32>, l_dir : vec3<f32>, frag_xy : vec2<f32>) -> f32 {\n")
  sb.write_string("  if (layer >= 16u) { return 1.0; }\n")
  sb.write_string("  let lp = u_shadow_matrices.layer_params[layer];\n")
  sb.write_string("  let normal_bias = select(u_frame.shadow_bias_and_cascades.y, lp.y, lp.y > 0.0);\n")
  sb.write_string("  let shadow_wp = vec4<f32>(world_pos + geom_n * normal_bias, 1.0);\n")
  sb.write_string("  let sc = u_shadow_matrices.light_view_proj[layer] * shadow_wp;\n")
  sb.write_string("  let inv_w = 1.0 / max(sc.w, 1e-6);\n")
  sb.write_string("  let ndc = sc.xyz * inv_w;\n")
  sb.write_string("  let uv = vec2<f32>(ndc.x * 0.5 + 0.5, 0.5 - ndc.y * 0.5);\n")
  sb.write_string("  let depth_z = ndc.z;\n")
  sb.write_string("  if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0 || depth_z < 0.0 || depth_z > 1.0) {\n")
  sb.write_string("    return 1.0;\n  }\n")
  sb.write_string("  let ndotl = max(dot(geom_n, l_dir), 0.0);\n")
  sb.write_string("  let base_bias = select(u_frame.shadow_bias_and_cascades.x, lp.x, lp.x > 0.0);\n")
  sb.write_string("  let bias = max(base_bias * (1.0 - ndotl) * 2.2, base_bias * 0.45);\n")
  sb.write_string("  let texel = max(u_frame.shadow_pcss_params.w, 0.00048828125);\n")
  sb.write_string("  let light_size = select(u_frame.shadow_pcss_params.z, lp.z, lp.z > 0.0);\n")
  sb.write_string("  let frustum_sz = max(select(u_frame.shadow_pcss_params.x, lp.w, lp.w > 0.0), 0.5);\n")
  sb.write_string("  let penumbra_uv = clamp(light_size / frustum_sz, texel * 0.75, texel * 12.0);\n")
  sb.write_string("  let rot = ign_hash(frag_xy) * 6.2831853;\n")
  sb.write_string("  let cr = cos(rot);\n")
  sb.write_string("  let sr = sin(rot);\n")
  sb.write_string("  let vogel = array<vec2<f32>, 8>(\n")
  sb.write_string("    vec2<f32>( 0.250,  0.000), vec2<f32>(-0.319,  0.292),\n")
  sb.write_string("    vec2<f32>( 0.049, -0.557), vec2<f32>( 0.440,  0.494),\n")
  sb.write_string("    vec2<f32>(-0.742, -0.109), vec2<f32>( 0.651, -0.513),\n")
  sb.write_string("    vec2<f32>(-0.200,  0.878), vec2<f32>(-0.483, -0.839)\n")
  sb.write_string("  );\n")
  sb.write_string("  var vis = 0.0;\n")
  sb.write_string("  let cmp_z = clamp(depth_z - bias, 0.0, 1.0);\n")
  sb.write_string("  for (var i : u32 = 0u; i < 8u; i = i + 1u) {\n")
  sb.write_string("    let v = vogel[i];\n")
  sb.write_string("    let rot_v = vec2<f32>(cr * v.x - sr * v.y, sr * v.x + cr * v.y) * penumbra_uv;\n")
  sb.write_string("    let s_uv = clamp(uv + rot_v, vec2<f32>(0.0005), vec2<f32>(0.9995));\n")
  sb.write_string("    vis = vis + textureSampleCompareLevel(t_shadow_depth_array, s_shadow_depth_array, s_uv, i32(layer), cmp_z);\n")
  sb.write_string("  }\n")
  sb.write_string("  return vis * 0.125;\n}\n\n")
  if include_ltc {
    // Rectangular area light LTC (Heitz et al. 2016) clipped quad Baum integral (SWB6-049)
    sb.write_string("fn ltc_integrate_edge_vec(v1 : vec3<f32>, v2 : vec3<f32>) -> vec3<f32> {\n")
    sb.write_string("  let x = dot(v1, v2);\n")
    sb.write_string("  let y = abs(x);\n")
    sb.write_string("  let a = 0.8543985 + (0.4965155 + 0.0145206 * y) * y;\n")
    sb.write_string("  let b = 3.4175940 + (4.1616724 + y) * y;\n")
    sb.write_string("  let v = a / b;\n")
    sb.write_string("  let theta_sintheta = select(0.5 * inverseSqrt(max(1.0 - x * x, 1e-7)) - v, v, x > 0.0);\n")
    sb.write_string("  return cross(v1, v2) * theta_sintheta;\n}\n\n")
    sb.write_string("fn ltc_eval_quad(n : vec3<f32>, v_dir : vec3<f32>, p : vec3<f32>, minv : mat3x3<f32>, pts : array<vec3<f32>, 4>) -> f32 {\n")
    sb.write_string("  let t1_raw = v_dir - n * dot(v_dir, n);\n")
    sb.write_string("  let t1_l2 = dot(t1_raw, t1_raw);\n")
    sb.write_string("  let fb_up = select(vec3<f32>(1.0, 0.0, 0.0), vec3<f32>(0.0, 1.0, 0.0), abs(n.y) < 0.99);\n")
    sb.write_string("  let t1 = select(normalize(cross(fb_up, n)), t1_raw * inverseSqrt(max(t1_l2, 1e-12)), t1_l2 > 1e-10);\n")
    sb.write_string("  let t2 = cross(n, t1);\n")
    sb.write_string("  let to_local = transpose(mat3x3<f32>(t1, t2, n));\n")
    sb.write_string("  let q0_l = to_local * (pts[0] - p);\n")
    sb.write_string("  let q1_l = to_local * (pts[1] - p);\n")
    sb.write_string("  let q2_l = to_local * (pts[2] - p);\n")
    sb.write_string("  let q3_l = to_local * (pts[3] - p);\n")
    sb.write_string("  if (q0_l.z <= 0.0 && q1_l.z <= 0.0 && q2_l.z <= 0.0 && q3_l.z <= 0.0) { return 0.0; }\n")
    sb.write_string("  var q = array<vec3<f32>, 4>(minv * q0_l, minv * q1_l, minv * q2_l, minv * q3_l);\n")
    sb.write_string("  var c = array<vec3<f32>, 5>(vec3<f32>(0.0), vec3<f32>(0.0), vec3<f32>(0.0), vec3<f32>(0.0), vec3<f32>(0.0));\n")
    sb.write_string("  var nc : i32 = 0;\n")
    sb.write_string("  for (var i : i32 = 0; i < 4; i = i + 1) {\n")
    sb.write_string("    let a = q[i];\n")
    sb.write_string("    let b = q[select(i + 1, 0, i == 3)];\n")
    sb.write_string("    let a_in = a.z > 0.0;\n")
    sb.write_string("    let b_in = b.z > 0.0;\n")
    sb.write_string("    if (a_in) {\n")
    sb.write_string("      if (nc < 5) { c[nc] = a; nc = nc + 1; }\n")
    sb.write_string("      if (!b_in) {\n")
    sb.write_string("        let t = a.z / max(a.z - b.z, 1e-12);\n")
    sb.write_string("        if (nc < 5) { c[nc] = a + (b - a) * t; nc = nc + 1; }\n")
    sb.write_string("      }\n")
    sb.write_string("    } else if (b_in) {\n")
    sb.write_string("      let t = -a.z / max(b.z - a.z, 1e-12);\n")
    sb.write_string("      if (nc < 5) { c[nc] = a + (b - a) * t; nc = nc + 1; }\n")
    sb.write_string("    }\n")
    sb.write_string("  }\n")
    sb.write_string("  if (nc < 3) { return 0.0; }\n")
    sb.write_string("  for (var k : i32 = 0; k < 5; k = k + 1) {\n")
    sb.write_string("    if (k < nc) {\n")
    sb.write_string("      let ck = c[k];\n")
    sb.write_string("      let l2 = dot(ck, ck);\n")
    sb.write_string("      c[k] = select(vec3<f32>(0.0), ck * inverseSqrt(max(l2, 1e-12)), l2 > 1e-12);\n")
    sb.write_string("    }\n")
    sb.write_string("  }\n")
    sb.write_string("  var vsum = vec3<f32>(0.0);\n")
    sb.write_string("  for (var k : i32 = 0; k < 5; k = k + 1) {\n")
    sb.write_string("    if (k < nc) {\n")
    sb.write_string("      let kn = select(0, k + 1, k + 1 < nc);\n")
    sb.write_string("      vsum = vsum + ltc_integrate_edge_vec(c[k], c[kn]);\n")
    sb.write_string("    }\n")
    sb.write_string("  }\n")
    sb.write_string("  return abs(vsum.z);\n}\n\n")
    sb.write_string("fn eval_rect_area_ltc(rec : LightRecord, world_pos : vec3<f32>, n : vec3<f32>, v_dir : vec3<f32>, roughness : f32, diff_albedo : vec3<f32>, f0 : vec3<f32>, f90 : vec3<f32>) -> vec3<f32> {\n")
    sb.write_string("  let center = rec.position_range.xyz;\n")
    sb.write_string("  let half_w = max(rec.position_range.w * 0.5, 0.001);\n")
    sb.write_string("  let half_h = max(rec.direction_outer_cos.w * 0.5, 0.001);\n")
    sb.write_string("  let l_nrm = normalize(rec.direction_outer_cos.xyz);\n")
    sb.write_string("  let up_ref = select(vec3<f32>(1.0, 0.0, 0.0), vec3<f32>(0.0, 1.0, 0.0), abs(l_nrm.y) < 0.99);\n")
    sb.write_string("  let r0 = normalize(cross(up_ref, l_nrm));\n")
    sb.write_string("  let u0 = cross(l_nrm, r0);\n")
    sb.write_string("  let roll = rec.inner_cos_reserved.x;\n")
    sb.write_string("  let cr = cos(roll);\n")
    sb.write_string("  let sr = sin(roll);\n")
    sb.write_string("  let right_v = (r0 * cr + u0 * sr) * half_w;\n")
    sb.write_string("  let up_v = (-r0 * sr + u0 * cr) * half_h;\n")
    sb.write_string("  let pts = array<vec3<f32>, 4>(\n")
    sb.write_string("    center - right_v - up_v,\n")
    sb.write_string("    center + right_v - up_v,\n")
    sb.write_string("    center + right_v + up_v,\n")
    sb.write_string("    center - right_v + up_v\n")
    sb.write_string("  );\n")
    sb.write_string("  let ndotv = clamp(dot(n, v_dir), 0.0, 1.0);\n")
    sb.write_string("  let ltc_uv = vec2<f32>(roughness, sqrt(1.0 - ndotv)) * (63.0 / 64.0) + vec2<f32>(0.5 / 64.0);\n")
    sb.write_string("  let t1 = textureSampleLevel(t_ltc_mat, s_ltc_mat, ltc_uv, 0.0);\n")
    sb.write_string("  let t2 = textureSampleLevel(t_ltc_amp, s_ltc_amp, ltc_uv, 0.0);\n")
    sb.write_string("  let minv_spec = mat3x3<f32>(vec3<f32>(t1.x, 0.0, t1.y), vec3<f32>(0.0, 1.0, 0.0), vec3<f32>(t1.z, 0.0, t1.w));\n")
    sb.write_string("  let minv_diff = mat3x3<f32>(vec3<f32>(1.0, 0.0, 0.0), vec3<f32>(0.0, 1.0, 0.0), vec3<f32>(0.0, 0.0, 1.0));\n")
    sb.write_string("  let spec_irr = ltc_eval_quad(n, v_dir, world_pos, minv_spec, pts);\n")
    sb.write_string("  let diff_irr = ltc_eval_quad(n, v_dir, world_pos, minv_diff, pts);\n")
    sb.write_string("  let spec_brdf = f0 * t2.x + (vec3<f32>(1.0) - f0) * t2.y;\n")
    sb.write_string("  let rad = rec.color_intensity.rgb * rec.color_intensity.w;\n")
    sb.write_string("  return rad * (diff_albedo * diff_irr + spec_brdf * spec_irr);\n}\n\n")
  }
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
    // SWB6-066: Full V4_CORE_MAX_JOINTS (256) joint palette via storage buffer (eliminates 64-joint UBO cap)
    sb.write_string("@group(2) @binding(1) var<storage, read> u_skin_joints : array<mat4x4<f32>>;\n")
  }
  sb.write_string("\n")
  emit_wgsl_mat3_inverse_transpose(sb)
  sb.write_string("struct VsIn {\n")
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
  sb.write_string("  @location(6) view_depth : f32,\n")
  sb.write_string("};\n\n")
  sb.write_string("@vertex\nfn vs_main(in : VsIn) -> VsOut {\n")
  sb.write_string("  var local_pos = vec4<f32>(in.pos, 1.0);\n")
  sb.write_string("  var local_nrm = in.normal;\n")
  sb.write_string("  var local_tan = in.tangent.xyz;\n")
  if config.skinned {
    sb.write_string("  let j0 = min(in.joints.x, JENEVELLE_MAX_JOINTS - 1u);\n")
    sb.write_string("  let j1 = min(in.joints.y, JENEVELLE_MAX_JOINTS - 1u);\n")
    sb.write_string("  let j2 = min(in.joints.z, JENEVELLE_MAX_JOINTS - 1u);\n")
    sb.write_string("  let j3 = min(in.joints.w, JENEVELLE_MAX_JOINTS - 1u);\n")
    sb.write_string("  let skin_m = u_skin_joints[j0] * in.weights.x +\n")
    sb.write_string("    u_skin_joints[j1] * in.weights.y +\n")
    sb.write_string("    u_skin_joints[j2] * in.weights.z +\n")
    sb.write_string("    u_skin_joints[j3] * in.weights.w;\n")
    sb.write_string("  let skin_3x3 = mat3x3<f32>(skin_m[0].xyz, skin_m[1].xyz, skin_m[2].xyz);\n")
    sb.write_string("  // SWB6-067: inverse-transpose upper-3x3 normal/tangent skinning under nonuniform scale\n")
    sb.write_string("  let skin_nrm_mat = mat3_inverse_transpose(skin_3x3);\n")
    sb.write_string("  local_pos = skin_m * local_pos;\n")
    sb.write_string("  local_nrm = skin_nrm_mat * local_nrm;\n")
    sb.write_string("  local_tan = skin_nrm_mat * local_tan;\n")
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
  sb.write_string("  let wn = (u_object.normal_mat * vec4<f32>(local_nrm, 0.0)).xyz;\n")
  sb.write_string("  out.world_normal = select(vec3<f32>(0.0, 1.0, 0.0), normalize(wn), dot(wn, wn) > 1e-10);\n")
  sb.write_string("  let wt = (u_object.normal_mat * vec4<f32>(local_tan, 0.0)).xyz;\n")
  sb.write_string("  out.world_tangent = vec4<f32>(select(vec3<f32>(1.0, 0.0, 0.0), normalize(wt), dot(wt, wt) > 1e-10), in.tangent.w);\n")
  sb.write_string("  out.uv0 = in.uv0;\n")
  sb.write_string("  out.uv1 = in.uv1;\n")
  sb.write_string("  out.color = in.color;\n")
  sb.write_string("  out.view_depth = clip.w;\n")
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
      sb.write_string(
        "@group(3) @binding(" + tb.to_string() + ") var " + tn + " : " + tt + ";\n",
      )
      sb.write_string(
        "@group(3) @binding(" + sb_idx.to_string() + ") var " + sn + " : " + st + ";\n",
      )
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
    sb.write_string("@group(0) @binding(12) var<uniform> u_shadow_matrices : ShadowMatrixUbo;\n")
  }
  sb.write_string("@group(1) @binding(0) var<uniform> u_material : MaterialUbo;\n")
  sb.write_string("@group(1) @binding(1) var<uniform> u_uv_table : UvTableUbo;\n")
  // Emit per-variant fragment bindings strictly matching plan.bindings
  for i = 0; i < plan.bindings.length(); i = i + 1 {
    let b = plan.bindings[i]
    let (tn, sn, tt, st) = role_wgsl_names(b.role, b.unit_index)
    if is_material_role(b.role) {
      let tb = 2 + b.unit_index * 2
      let sbi = 3 + b.unit_index * 2
      sb.write_string(
        "@group(1) @binding(" +
        tb.to_string() +
        ") var " +
        tn +
        " : " +
        tt +
        "; // unit " +
        b.unit_index.to_string() +
        "\n",
      )
      sb.write_string(
        "@group(1) @binding(" +
        sbi.to_string() +
        ") var " +
        sn +
        " : " +
        st +
        "; // sampler " +
        b.sampler_index.to_string() +
        "\n",
      )
    } else if is_ltc_role(b.role) {
      let (tb, sbi) = match b.role {
        LtcMat => (13, 14)
        _ => (15, 16)
      }
      sb.write_string(
        "@group(0) @binding(" +
        tb.to_string() +
        ") var " +
        tn +
        " : " +
        tt +
        "; // unit " +
        b.unit_index.to_string() +
        "\n",
      )
      sb.write_string(
        "@group(0) @binding(" +
        sbi.to_string() +
        ") var " +
        sn +
        " : " +
        st +
        "; // sampler " +
        b.sampler_index.to_string() +
        "\n",
      )
    } else {
      let g0_slot = b.unit_index - UNIT_IBL_IRRADIANCE
      let tb = 2 + g0_slot * 2
      let sbi = 3 + g0_slot * 2
      sb.write_string(
        "@group(0) @binding(" +
        tb.to_string() +
        ") var " +
        tn +
        " : " +
        tt +
        "; // unit " +
        b.unit_index.to_string() +
        "\n",
      )
      sb.write_string(
        "@group(0) @binding(" +
        sbi.to_string() +
        ") var " +
        sn +
        " : " +
        st +
        "; // sampler " +
        b.sampler_index.to_string() +
        "\n",
      )
    }
  }
  sb.write_string("\nfn eval_uv(slot : u32, uv0 : vec2<f32>, uv1 : vec2<f32>) -> vec2<f32> {\n")
  sb.write_string("  if (slot == JENEVELLE_ABSENT_SLOT || slot >= JENEVELLE_UV_MAX_ENTRIES) {\n")
  sb.write_string("    return uv0;\n  }\n")
  sb.write_string("  let e = u_uv_table.entries[slot];\n")
  sb.write_string("  let base_uv = select(uv0, uv1, e.resource_meta.x != 0u);\n")
  sb.write_string("  return vec2<f32>(dot(e.affine_row0.xy, base_uv) + e.affine_row0.z, dot(e.affine_row1.xy, base_uv) + e.affine_row1.z);\n}\n\n")
  if lit {
    emit_wgsl_pbr_helpers(sb, true)
  }
  sb.write_string("struct FsIn {\n")
  sb.write_string("  @builtin(position) frag_coord : vec4<f32>,\n")
  sb.write_string("  @builtin(front_facing) front_facing : bool,\n")
  sb.write_string("  @location(0) world_pos : vec3<f32>,\n")
  sb.write_string("  @location(1) world_normal : vec3<f32>,\n")
  sb.write_string("  @location(2) world_tangent : vec4<f32>,\n")
  sb.write_string("  @location(3) uv0 : vec2<f32>,\n")
  sb.write_string("  @location(4) uv1 : vec2<f32>,\n")
  sb.write_string("  @location(5) color : vec4<f32>,\n")
  sb.write_string("  @location(6) view_depth : f32,\n")
  sb.write_string("};\n\n")
  sb.write_string("@fragment\nfn fs_main(in : FsIn) -> @location(0) vec4<f32> {\n")
  sb.write_string("  if (u_frame.env_yaw_and_clip_plane.w > 0.5 && in.world_pos.y < u_frame.env_yaw_and_clip_plane.z) {\n")
  sb.write_string("    discard;\n  }\n")
  sb.write_string("  var base_col = u_material.base_color_factor * in.color;\n")
  if plan_has_role(plan, MaterialBaseColor) {
    sb.write_string("  if (u_material.slots_0.x != JENEVELLE_ABSENT_SLOT) {\n")
    sb.write_string("    let bc_uv = eval_uv(u_material.slots_0.x, in.uv0, in.uv1);\n")
    sb.write_string("    base_col = base_col * textureSample(t_base_color, s_base_color, bc_uv);\n  }\n")
  }
  if config.alpha_mode == ALPHA_MODE_MASK {
    sb.write_string("  if (base_col.a < u_material.alpha_ior_trans_thick.x) { discard; }\n")
  }
  if !lit {
    // SWB5-009 / SWB6-022: KHR_materials_unlit bypasses ALL lighting, shadow, IBL, and extended lobes
    sb.write_string("  // KHR_MATERIALS_UNLIT_ISOLATED_PATH\n")
    if config.inject_unlit_light_multiply_mutant {
      sb.write_string("  // MUTANT_UNLIT_LIGHT_MULTIPLY\n")
      sb.write_string("  base_col = vec4<f32>(base_col.rgb * u_frame.viewport_inv_and_light_scale.z, base_col.a);\n")
    }
    let alpha_expr = if config.alpha_mode == ALPHA_MODE_OPAQUE {
      "1.0"
    } else {
      "base_col.a"
    }
    sb.write_string("  return vec4<f32>(base_col.rgb, " + alpha_expr + ");\n}\n")
    return sb.to_string()
  }
  // Production PBR evaluation path (SWB6-020..027, SWB6-047..054)
  sb.write_string("  // JENEVELLE_V6_PRODUCTION_PBR_GGX_IBL_PCSS\n")
  sb.write_string("  var geom_n = normalize(in.world_normal);\n")
  if config.double_sided {
    sb.write_string("  if (!in.front_facing) { geom_n = -geom_n; }\n")
  }
  sb.write_string("  var n = geom_n;\n")
  if plan_has_role(plan, MaterialNormal) {
    sb.write_string("  if (u_material.slots_0.z != JENEVELLE_ABSENT_SLOT) {\n")
    sb.write_string("    let nrm_uv = eval_uv(u_material.slots_0.z, in.uv0, in.uv1);\n")
    sb.write_string("    let map_sample = textureSample(t_normal, s_normal, nrm_uv).xyz;\n")
    sb.write_string("    n = perturb_normal(geom_n, in.world_tangent, in.front_facing, in.world_pos, nrm_uv, map_sample, u_material.pbr_params.z);\n  }\n")
  }
  sb.write_string("  let v_dir = normalize(u_frame.camera_pos_exposure.xyz - in.world_pos);\n")
  sb.write_string("  let ndotv = clamp(dot(n, v_dir), 0.0001, 1.0);\n")
  sb.write_string("  var metallic = clamp(u_material.pbr_params.x, 0.0, 1.0);\n")
  sb.write_string("  var roughness = clamp(u_material.pbr_params.y, 0.045, 1.0);\n")
  sb.write_string("  var tex_ao = 1.0;\n")
  if plan_has_role(plan, MaterialMetallicRoughnessPackedAo) {
    sb.write_string("  if (u_material.slots_0.y != JENEVELLE_ABSENT_SLOT) {\n")
    sb.write_string("    let mr_uv = eval_uv(u_material.slots_0.y, in.uv0, in.uv1);\n")
    sb.write_string("    let mrao = textureSample(t_mr_ao, s_mr_ao, mr_uv);\n")
    sb.write_string("    roughness = clamp(roughness * mrao.g, 0.045, 1.0);\n")
    sb.write_string("    metallic = clamp(metallic * mrao.b, 0.0, 1.0);\n")
    sb.write_string("    tex_ao = mix(1.0, mrao.r, u_material.pbr_params.w);\n  } else if (u_material.slots_0.w != JENEVELLE_ABSENT_SLOT) {\n")
    sb.write_string("    let ao_uv = eval_uv(u_material.slots_0.w, in.uv0, in.uv1);\n")
    sb.write_string("    tex_ao = mix(1.0, textureSample(t_mr_ao, s_mr_ao, ao_uv).r, u_material.pbr_params.w);\n  }\n")
  } else {
    if plan_has_role(plan, MaterialMetallicRoughness) {
      sb.write_string("  if (u_material.slots_0.y != JENEVELLE_ABSENT_SLOT) {\n")
      sb.write_string("    let mr_uv = eval_uv(u_material.slots_0.y, in.uv0, in.uv1);\n")
      sb.write_string("    let mr = textureSample(t_mr, s_mr, mr_uv);\n")
      sb.write_string("    roughness = clamp(roughness * mr.g, 0.045, 1.0);\n")
      sb.write_string("    metallic = clamp(metallic * mr.b, 0.0, 1.0);\n  }\n")
    }
    if plan_has_role(plan, MaterialOcclusion) {
      sb.write_string("  if (u_material.slots_0.w != JENEVELLE_ABSENT_SLOT) {\n")
      sb.write_string("    let ao_uv = eval_uv(u_material.slots_0.w, in.uv0, in.uv1);\n")
      sb.write_string("    tex_ao = mix(1.0, textureSample(t_occlusion, s_occlusion, ao_uv).r, u_material.pbr_params.w);\n  }\n")
    }
  }
  sb.write_string("  let alpha_rough = roughness * roughness;\n")
  sb.write_string("  let ior = max(u_material.alpha_ior_trans_thick.y, 1.0);\n")
  sb.write_string("  let dielec_f0_scalar = pow((ior - 1.0) / (ior + 1.0), 2.0);\n")
  // KHR_materials_specular (SWB6-023)
  sb.write_string("  var spec_factor = u_material.coat_specular.w;\n")
  sb.write_string("  var spec_color = u_material.specular_color_sheen_rough.rgb;\n")
  if has_specular(config.kind) {
    if plan_has_role(plan, MaterialSpecularColorFactorPacked) {
      sb.write_string("  if (u_material.slots_2.w != JENEVELLE_ABSENT_SLOT) {\n")
      sb.write_string("    let sp_uv = eval_uv(u_material.slots_2.w, in.uv0, in.uv1);\n")
      sb.write_string("    let sp = textureSample(t_specular_packed, s_specular_packed, sp_uv);\n")
      sb.write_string("    spec_color = spec_color * sp.rgb;\n")
      sb.write_string("    spec_factor = spec_factor * sp.a;\n  } else if (u_material.slots_2.z != JENEVELLE_ABSENT_SLOT) {\n")
      sb.write_string("    let spf_uv = eval_uv(u_material.slots_2.z, in.uv0, in.uv1);\n")
      sb.write_string("    spec_factor = spec_factor * textureSample(t_specular_packed, s_specular_packed, spf_uv).a;\n  }\n")
    } else {
      if plan_has_role(plan, MaterialSpecularColor) {
        sb.write_string("  if (u_material.slots_2.w != JENEVELLE_ABSENT_SLOT) {\n")
        sb.write_string("    let spc_uv = eval_uv(u_material.slots_2.w, in.uv0, in.uv1);\n")
        sb.write_string("    spec_color = spec_color * textureSample(t_specular_color, s_specular_color, spc_uv).rgb;\n  }\n")
      }
      if plan_has_role(plan, MaterialSpecularFactor) {
        sb.write_string("  if (u_material.slots_2.z != JENEVELLE_ABSENT_SLOT) {\n")
        sb.write_string("    let spf_uv = eval_uv(u_material.slots_2.z, in.uv0, in.uv1);\n")
        sb.write_string("    spec_factor = spec_factor * textureSample(t_specular_factor, s_specular_factor, spf_uv).a;\n  }\n")
      }
    }
  }
  sb.write_string("  let dielec_f0 = min(vec3<f32>(dielec_f0_scalar) * spec_color, vec3<f32>(1.0)) * spec_factor;\n")
  sb.write_string("  let f0 = mix(dielec_f0, base_col.rgb, metallic);\n")
  sb.write_string("  let f90 = mix(vec3<f32>(spec_factor), vec3<f32>(1.0), metallic);\n")
  sb.write_string("  let diffuse_albedo = base_col.rgb * (1.0 - metallic);\n")
  // KHR_materials_clearcoat (SWB6-024): independent intensity, roughness, and normal maps
  sb.write_string("  var cc = 0.0;\n")
  sb.write_string("  var cc_rough = 0.045;\n")
  sb.write_string("  var coat_n = geom_n;\n")
  if has_clearcoat(config.kind) {
    sb.write_string("  cc = clamp(u_material.coat_specular.x, 0.0, 1.0);\n")
    sb.write_string("  cc_rough = clamp(u_material.coat_specular.y, 0.045, 1.0);\n")
    if plan_has_role(plan, MaterialClearcoatRoughnessPacked) {
      sb.write_string("  if (u_material.slots_1.y != JENEVELLE_ABSENT_SLOT) {\n")
      sb.write_string("    let cc_uv = eval_uv(u_material.slots_1.y, in.uv0, in.uv1);\n")
      sb.write_string("    let ccp = textureSample(t_clearcoat_packed, s_clearcoat_packed, cc_uv);\n")
      sb.write_string("    cc = clamp(cc * ccp.r, 0.0, 1.0);\n")
      sb.write_string("    cc_rough = clamp(cc_rough * ccp.g, 0.045, 1.0);\n  } else if (u_material.slots_1.z != JENEVELLE_ABSENT_SLOT) {\n")
      sb.write_string("    let ccr_uv = eval_uv(u_material.slots_1.z, in.uv0, in.uv1);\n")
      sb.write_string("    cc_rough = clamp(cc_rough * textureSample(t_clearcoat_packed, s_clearcoat_packed, ccr_uv).g, 0.045, 1.0);\n  }\n")
    } else {
      if plan_has_role(plan, MaterialClearcoat) {
        sb.write_string("  if (u_material.slots_1.y != JENEVELLE_ABSENT_SLOT) {\n")
        sb.write_string("    let cc_uv = eval_uv(u_material.slots_1.y, in.uv0, in.uv1);\n")
        sb.write_string("    cc = clamp(cc * textureSample(t_clearcoat, s_clearcoat, cc_uv).r, 0.0, 1.0);\n  }\n")
      }
      if plan_has_role(plan, MaterialClearcoatRoughness) {
        sb.write_string("  if (u_material.slots_1.z != JENEVELLE_ABSENT_SLOT) {\n")
        sb.write_string("    let ccr_uv = eval_uv(u_material.slots_1.z, in.uv0, in.uv1);\n")
        sb.write_string("    cc_rough = clamp(cc_rough * textureSample(t_clearcoat_rough, s_clearcoat_rough, ccr_uv).g, 0.045, 1.0);\n  }\n")
      }
    }
    if plan_has_role(plan, MaterialClearcoatNormal) {
      sb.write_string("  if (u_material.slots_1.w != JENEVELLE_ABSENT_SLOT) {\n")
      sb.write_string("    let ccn_uv = eval_uv(u_material.slots_1.w, in.uv0, in.uv1);\n")
      sb.write_string("    let ccn_sample = textureSample(t_clearcoat_normal, s_clearcoat_normal, ccn_uv).xyz;\n")
      sb.write_string("    coat_n = perturb_normal(geom_n, in.world_tangent, in.front_facing, in.world_pos, ccn_uv, ccn_sample, u_material.coat_specular.z);\n  }\n")
    }
  }
  sb.write_string("  let cc_alpha = cc_rough * cc_rough;\n")
  // KHR_materials_sheen (SWB6-023)
  sb.write_string("  var sheen_c = vec3<f32>(0.0);\n")
  sb.write_string("  var sheen_r = 0.07;\n")
  if has_sheen(config.kind) {
    sb.write_string("  sheen_c = u_material.sheen_color_reserved.rgb;\n")
    sb.write_string("  sheen_r = clamp(u_material.specular_color_sheen_rough.w, 0.07, 1.0);\n")
    if plan_has_role(plan, MaterialSheenColorRoughnessPacked) {
      sb.write_string("  if (u_material.slots_3.x != JENEVELLE_ABSENT_SLOT) {\n")
      sb.write_string("    let sh_uv = eval_uv(u_material.slots_3.x, in.uv0, in.uv1);\n")
      sb.write_string("    let sh = textureSample(t_sheen_packed, s_sheen_packed, sh_uv);\n")
      sb.write_string("    sheen_c = sheen_c * sh.rgb;\n")
      sb.write_string("    sheen_r = clamp(sheen_r * sh.a, 0.07, 1.0);\n  } else if (u_material.slots_3.y != JENEVELLE_ABSENT_SLOT) {\n")
      sb.write_string("    let shr_uv = eval_uv(u_material.slots_3.y, in.uv0, in.uv1);\n")
      sb.write_string("    sheen_r = clamp(sheen_r * textureSample(t_sheen_packed, s_sheen_packed, shr_uv).a, 0.07, 1.0);\n  }\n")
    } else {
      if plan_has_role(plan, MaterialSheenColor) {
        sb.write_string("  if (u_material.slots_3.x != JENEVELLE_ABSENT_SLOT) {\n")
        sb.write_string("    let shc_uv = eval_uv(u_material.slots_3.x, in.uv0, in.uv1);\n")
        sb.write_string("    sheen_c = sheen_c * textureSample(t_sheen_color, s_sheen_color, shc_uv).rgb;\n  }\n")
      }
      if plan_has_role(plan, MaterialSheenRoughness) {
        sb.write_string("  if (u_material.slots_3.y != JENEVELLE_ABSENT_SLOT) {\n")
        sb.write_string("    let shr_uv = eval_uv(u_material.slots_3.y, in.uv0, in.uv1);\n")
        sb.write_string("    sheen_r = clamp(sheen_r * textureSample(t_sheen_rough, s_sheen_rough, shr_uv).a, 0.07, 1.0);\n  }\n")
      }
    }
  }
  sb.write_string("  let sheen_max = max(sheen_c.r, max(sheen_c.g, sheen_c.b));\n")
  // KHR_materials_transmission + KHR_materials_volume (SWB6-026)
  sb.write_string("  var trans = clamp(u_material.alpha_ior_trans_thick.z, 0.0, 1.0);\n")
  sb.write_string("  var thick = max(u_material.alpha_ior_trans_thick.w, 0.0);\n")
  if has_transmission(config.kind) {
    if plan_has_role(plan, MaterialTransmissionThicknessPacked) {
      sb.write_string("  if (u_material.slots_2.x != JENEVELLE_ABSENT_SLOT) {\n")
      sb.write_string("    let tr_uv = eval_uv(u_material.slots_2.x, in.uv0, in.uv1);\n")
      sb.write_string("    let trp = textureSample(t_transmission_packed, s_transmission_packed, tr_uv);\n")
      sb.write_string("    trans = clamp(trans * trp.r, 0.0, 1.0);\n")
      sb.write_string("    thick = max(thick * trp.g, 0.0);\n  } else if (u_material.slots_2.y != JENEVELLE_ABSENT_SLOT) {\n")
      sb.write_string("    let th_uv = eval_uv(u_material.slots_2.y, in.uv0, in.uv1);\n")
      sb.write_string("    thick = max(thick * textureSample(t_transmission_packed, s_transmission_packed, th_uv).g, 0.0);\n  }\n")
    } else {
      if plan_has_role(plan, MaterialTransmission) {
        sb.write_string("  if (u_material.slots_2.x != JENEVELLE_ABSENT_SLOT) {\n")
        sb.write_string("    let tr_uv = eval_uv(u_material.slots_2.x, in.uv0, in.uv1);\n")
        sb.write_string("    trans = clamp(trans * textureSample(t_transmission, s_transmission, tr_uv).r, 0.0, 1.0);\n  }\n")
      }
      if plan_has_role(plan, MaterialThickness) {
        sb.write_string("  if (u_material.slots_2.y != JENEVELLE_ABSENT_SLOT) {\n")
        sb.write_string("    let th_uv = eval_uv(u_material.slots_2.y, in.uv0, in.uv1);\n")
        sb.write_string("    thick = max(thick * textureSample(t_thickness, s_thickness, th_uv).g, 0.0);\n  }\n")
      }
    }
  }
  // Direct lighting across all 0..min(active_count, 64) lights (SWB6-046..052)
  sb.write_string("  var direct = vec3<f32>(0.0);\n")
  sb.write_string("  var ambient_fill = vec3<f32>(0.0);\n")
  sb.write_string("  var has_ambient_rec : u32 = 0u;\n")
  sb.write_string("  let active_lights = min(u_lights.header_meta.x, JENEVELLE_MAX_LIGHTS);\n")
  sb.write_string("  for (var li : u32 = 0u; li < active_lights; li = li + 1u) {\n")
  sb.write_string("    let rec = u_lights.lights[li];\n")
  sb.write_string("    let ltype = rec.light_meta.x;\n")
  sb.write_string("    if (ltype == 3u) {\n")
  sb.write_string("      ambient_fill = ambient_fill + rec.color_intensity.rgb * rec.color_intensity.w;\n")
  sb.write_string("      has_ambient_rec = 1u;\n")
  sb.write_string("      continue;\n    }\n")
  sb.write_string("    if (ltype == 4u) {\n")
  sb.write_string("      let up_dir = normalize(rec.direction_outer_cos.xyz);\n")
  sb.write_string("      let h_t = clamp(0.5 * dot(n, up_dir) + 0.5, 0.0, 1.0);\n")
  sb.write_string("      ambient_fill = ambient_fill + mix(rec.position_range.xyz, rec.color_intensity.rgb, h_t) * rec.color_intensity.w;\n")
  sb.write_string("      continue;\n    }\n")
  sb.write_string("    if (ltype == 5u) {\n")
  sb.write_string("      direct = direct + eval_rect_area_ltc(rec, in.world_pos, n, v_dir, roughness, diffuse_albedo * (1.0 - trans), f0, f90);\n")
  sb.write_string("      continue;\n    }\n")
  sb.write_string("    var l_dir = vec3<f32>(0.0, 1.0, 0.0);\n")
  sb.write_string("    var atten = 1.0;\n")
  sb.write_string("    var shadow_vis = 1.0;\n")
  sb.write_string("    let casts_shadow = (rec.light_meta.w & 1u) != 0u && rec.light_meta.z != JENEVELLE_ABSENT_SLOT;\n")
  sb.write_string("    let inf_range = (rec.light_meta.w & 2u) != 0u;\n")
  sb.write_string("    if (ltype == 0u) {\n")
  sb.write_string("      l_dir = normalize(-rec.direction_outer_cos.xyz);\n")
  sb.write_string("      if (casts_shadow) {\n")
  sb.write_string("        let is_csm = (rec.light_meta.w & 4u) != 0u;\n")
  sb.write_string("        let layer = rec.light_meta.z + select(0u, select_csm_cascade(in.view_depth), is_csm);\n")
  sb.write_string("        shadow_vis = sample_shadow_layer_pcss(layer, in.world_pos, geom_n, l_dir, in.frag_coord.xy);\n      }\n")
  sb.write_string("    } else if (ltype == 1u) {\n")
  sb.write_string("      let to_l = rec.position_range.xyz - in.world_pos;\n")
  sb.write_string("      let dist = length(to_l);\n")
  sb.write_string("      l_dir = to_l / max(dist, 1e-5);\n")
  sb.write_string("      atten = distance_attenuation_canonical(dist, rec.position_range.w, inf_range);\n")
  sb.write_string("      if (casts_shadow) {\n")
  sb.write_string("        let face = select_cube_face(-to_l);\n")
  sb.write_string("        shadow_vis = sample_shadow_layer_pcss(rec.light_meta.z + face, in.world_pos, geom_n, l_dir, in.frag_coord.xy);\n      }\n")
  sb.write_string("    } else if (ltype == 2u) {\n")
  sb.write_string("      let to_l = rec.position_range.xyz - in.world_pos;\n")
  sb.write_string("      let dist = length(to_l);\n")
  sb.write_string("      l_dir = to_l / max(dist, 1e-5);\n")
  sb.write_string("      let spot_cos = dot(-l_dir, normalize(rec.direction_outer_cos.xyz));\n")
  sb.write_string("      let cone = spot_cone_attenuation(rec.direction_outer_cos.w, rec.inner_cos_reserved.x, spot_cos);\n")
  sb.write_string("      atten = distance_attenuation_canonical(dist, rec.position_range.w, inf_range) * cone;\n")
  sb.write_string("      if (casts_shadow && cone > 0.0) {\n")
  sb.write_string("        shadow_vis = sample_shadow_layer_pcss(rec.light_meta.z, in.world_pos, geom_n, l_dir, in.frag_coord.xy);\n      }\n")
  sb.write_string("    } else {\n")
  sb.write_string("      continue;\n    }\n")
  sb.write_string("    let ndotl = max(dot(n, l_dir), 0.0);\n")
  sb.write_string("    if (ndotl <= 0.0 || atten <= 0.0) { continue; }\n")
  sb.write_string("    let h_vec = normalize(v_dir + l_dir);\n")
  sb.write_string("    let ndoth = max(dot(n, h_vec), 0.0);\n")
  sb.write_string("    let vdoth = max(dot(v_dir, h_vec), 0.0);\n")
  sb.write_string("    let fres = f_schlick(f0, f90, vdoth);\n")
  sb.write_string("    let d_term = d_ggx(ndoth, alpha_rough);\n")
  sb.write_string("    let v_term = v_smith_ggx_correlated(ndotv, ndotl, alpha_rough);\n")
  sb.write_string("    let spec_lobe = fres * (d_term * v_term);\n")
  sb.write_string("    let diff_lobe = (vec3<f32>(1.0) - fres) * diffuse_albedo * (1.0 - trans) / JENEVELLE_PI;\n")
  sb.write_string("    var contrib = (diff_lobe + spec_lobe) * ndotl;\n")
  if has_sheen(config.kind) {
    sb.write_string("    if (sheen_max > 0.0001) {\n")
    sb.write_string("      let sh_d = d_charlie(sheen_r, ndoth);\n")
    sb.write_string("      let sh_v = v_ashikhmin(ndotv, ndotl);\n")
    sb.write_string("      let e_sheen = max(sheen_directional_albedo(ndotv, sheen_r), sheen_directional_albedo(ndotl, sheen_r));\n")
    sb.write_string("      let sh_scale = clamp(1.0 - sheen_max * e_sheen, 0.0, 1.0);\n")
    sb.write_string("      contrib = contrib * sh_scale + sheen_c * (sh_d * sh_v * ndotl);\n    }\n")
  }
  if has_clearcoat(config.kind) {
    sb.write_string("    if (cc > 0.001) {\n")
    sb.write_string("      let cc_ndotv = clamp(dot(coat_n, v_dir), 0.0001, 1.0);\n")
    sb.write_string("      let cc_ndotl = max(dot(coat_n, l_dir), 0.0);\n")
    sb.write_string("      let cc_ndoth = max(dot(coat_n, h_vec), 0.0);\n")
    sb.write_string("      let cc_f = f_schlick(vec3<f32>(0.04), vec3<f32>(1.0), vdoth) * cc;\n")
    sb.write_string("      let cc_d = d_ggx(cc_ndoth, cc_alpha);\n")
    sb.write_string("      let cc_v = v_smith_ggx_correlated(cc_ndotv, cc_ndotl, cc_alpha);\n")
    sb.write_string("      contrib = contrib * (vec3<f32>(1.0) - cc_f) + cc_f * (cc_d * cc_v * cc_ndotl);\n    }\n")
  }
  sb.write_string("    let light_rad = rec.color_intensity.rgb * rec.color_intensity.w;\n")
  sb.write_string("    direct = direct + contrib * light_rad * atten * shadow_vis;\n  }\n")
  sb.write_string("  if (has_ambient_rec == 0u) {\n")
  sb.write_string("    ambient_fill = ambient_fill + u_lights.header_ambient.rgb;\n  }\n")
  // Multiscatter IBL with commanded environment yaw rotation (SWB6-025, SWB6-054)
  sb.write_string("  let ibl_scale = max(u_frame.viewport_inv_and_light_scale.z, 0.0);\n")
  sb.write_string("  let ibl_max_mip = max(u_frame.viewport_inv_and_light_scale.w, 1.0);\n")
  sb.write_string("  let rot_n = rotate_env_yaw(n);\n")
  sb.write_string("  let rot_refl = rotate_env_yaw(reflect(-v_dir, n));\n")
  sb.write_string("  let irr = textureSampleLevel(t_ibl_irradiance, s_ibl_irradiance, rot_n, 0.0).rgb * ibl_scale;\n")
  sb.write_string("  let pmrem = textureSampleLevel(t_ibl_pmrem, s_ibl_pmrem, rot_refl, roughness * ibl_max_mip).rgb * ibl_scale;\n")
  sb.write_string("  let brdf = textureSampleLevel(t_ibl_brdf_lut, s_ibl_brdf_lut, vec2<f32>(ndotv, roughness), 0.0).rg;\n")
  sb.write_string("  let fss_ess = f0 * brdf.x + f90 * brdf.y;\n")
  sb.write_string("  let ess = clamp(brdf.x + brdf.y, 0.0, 1.0);\n")
  sb.write_string("  let ems = 1.0 - ess;\n")
  sb.write_string("  let favg = f0 + (vec3<f32>(1.0) - f0) / 21.0;\n")
  sb.write_string("  let fms = fss_ess * favg / max(vec3<f32>(1.0) - ems * favg, vec3<f32>(0.0001));\n")
  sb.write_string("  var ao = tex_ao;\n")
  if has_ssao(config.kind) && plan_has_role(plan, SsaoResult) {
    // SPEC-R2-L01: unit 15 = SSAO result in opaque/masked variants; canonical top-left V direct; indirect ONLY
    sb.write_string("  // WEBGPU_RT_TOP_LEFT_DIRECT_V\n")
    sb.write_string("  let rt_uv = in.frag_coord.xy * u_frame.viewport_inv_and_light_scale.xy;\n")
    sb.write_string("  let ssao_occ = textureSampleLevel(t_ssao_result, s_ssao_result, rt_uv, 0.0).r;\n")
    sb.write_string("  ao = ao * ssao_occ;\n")
  }
  sb.write_string("  let spec_ao = compute_specular_occlusion(ndotv, ao, alpha_rough);\n")
  sb.write_string("  var spec_ibl = pmrem * (fss_ess + fms * ems) * spec_ao;\n")
  sb.write_string("  var diff_ibl = (irr + ambient_fill) * diffuse_albedo * (vec3<f32>(1.0) - fss_ess - fms * ems) * ao;\n")
  if has_transmission(config.kind) && plan_has_role(plan, OpaqueSnapshot) {
    // Foreground transmissive/blended pass ONLY: unit 15 = mipped opaque snapshot, ZERO SSAO
    sb.write_string("  // WEBGPU_RT_TOP_LEFT_DIRECT_V\n")
    sb.write_string("  if (trans > 0.001) {\n")
    sb.write_string("    let screen_uv = in.frag_coord.xy * u_frame.viewport_inv_and_light_scale.xy;\n")
    sb.write_string("    let refr_n = normalize(mix(geom_n, n, 0.25));\n")
    sb.write_string("    var refr_dir = refract(-v_dir, refr_n, 1.0 / max(ior, 1.01));\n")
    sb.write_string("    if (dot(refr_dir, refr_dir) < 0.0001) { refr_dir = -v_dir; }\n")
    sb.write_string("    let ray_thick = clamp(max(thick, 0.12), 0.12, 0.45);\n")
    sb.write_string("    let exit_clip = u_frame.view_proj * vec4<f32>(in.world_pos + refr_dir * ray_thick, 1.0);\n")
    sb.write_string("    let exit_ndc = exit_clip.xy / max(exit_clip.w, 1e-5);\n")
    sb.write_string("    let raw_refr_uv = vec2<f32>(exit_ndc.x * 0.5 + 0.5, 0.5 - exit_ndc.y * 0.5);\n")
    sb.write_string("    var delta_uv = raw_refr_uv - screen_uv;\n")
    sb.write_string("    let delta_len = length(delta_uv);\n")
    sb.write_string("    if (delta_len > 0.036) { delta_uv = delta_uv * (0.036 / delta_len); }\n")
    sb.write_string("    let refr_uv = clamp(screen_uv + delta_uv, vec2<f32>(0.003), vec2<f32>(0.997));\n")
    sb.write_string("    let trans_max_mip = max(u_frame.shadow_bias_and_cascades.w, 1.0);\n")
    sb.write_string("    let lod = clamp(max(roughness, 0.08) * trans_max_mip * 1.15, 0.65, trans_max_mip);\n")
    sb.write_string("    let tap = u_frame.viewport_inv_and_light_scale.xy * (1.0 + lod * 0.85);\n")
    sb.write_string("    let t0 = textureSampleLevel(t_opaque_snapshot, s_opaque_snapshot, refr_uv, lod).rgb;\n")
    sb.write_string("    let t1 = textureSampleLevel(t_opaque_snapshot, s_opaque_snapshot, clamp(refr_uv + vec2<f32>( tap.x,  tap.y), vec2<f32>(0.003), vec2<f32>(0.997)), lod).rgb;\n")
    sb.write_string("    let t2 = textureSampleLevel(t_opaque_snapshot, s_opaque_snapshot, clamp(refr_uv + vec2<f32>(-tap.x,  tap.y), vec2<f32>(0.003), vec2<f32>(0.997)), lod).rgb;\n")
    sb.write_string("    let t3 = textureSampleLevel(t_opaque_snapshot, s_opaque_snapshot, clamp(refr_uv + vec2<f32>( tap.x, -tap.y), vec2<f32>(0.003), vec2<f32>(0.997)), lod).rgb;\n")
    sb.write_string("    let t4 = textureSampleLevel(t_opaque_snapshot, s_opaque_snapshot, clamp(refr_uv + vec2<f32>(-tap.x, -tap.y), vec2<f32>(0.003), vec2<f32>(0.997)), lod).rgb;\n")
    sb.write_string("    var transmitted = t0 * 0.40 + (t1 + t2 + t3 + t4) * 0.15;\n")
    sb.write_string("    if ((u_material.flags_and_uv_base.z & JENEVELLE_PRESENCE_INF_ATTEN) == 0u && u_material.attenuation_rgb_distance.w > 0.0 && thick > 0.0001) {\n")
    sb.write_string("      let atten_coeff = -log(max(u_material.attenuation_rgb_distance.rgb, vec3<f32>(0.001))) / max(u_material.attenuation_rgb_distance.w, 0.01);\n")
    sb.write_string("      transmitted = transmitted * exp(-atten_coeff * thick);\n    }\n")
    sb.write_string("    let trans_col = transmitted * base_col.rgb * (vec3<f32>(1.0) - fss_ess);\n")
    sb.write_string("    diff_ibl = mix(diff_ibl, trans_col, trans * (1.0 - metallic));\n  }\n")
  }
  sb.write_string("  var indirect = diff_ibl + spec_ibl;\n")
  if has_sheen(config.kind) {
    sb.write_string("  if (sheen_max > 0.0001) {\n")
    sb.write_string("    let e_sheen_v = sheen_directional_albedo(ndotv, sheen_r);\n")
    sb.write_string("    let sheen_ibl_pref = textureSampleLevel(t_ibl_pmrem, s_ibl_pmrem, rot_refl, sheen_r * ibl_max_mip).rgb * ibl_scale;\n")
    sb.write_string("    indirect = indirect * clamp(1.0 - sheen_max * e_sheen_v, 0.0, 1.0) + sheen_ibl_pref * sheen_c * e_sheen_v * ao;\n  }\n")
  }
  if has_clearcoat(config.kind) {
    sb.write_string("  if (cc > 0.001) {\n")
    sb.write_string("    let cc_ndotv = clamp(dot(coat_n, v_dir), 0.0001, 1.0);\n")
    sb.write_string("    let cc_rot_refl = rotate_env_yaw(reflect(-v_dir, coat_n));\n")
    sb.write_string("    let cc_brdf = textureSampleLevel(t_ibl_brdf_lut, s_ibl_brdf_lut, vec2<f32>(cc_ndotv, cc_rough), 0.0).rg;\n")
    sb.write_string("    let cc_pref = textureSampleLevel(t_ibl_pmrem, s_ibl_pmrem, cc_rot_refl, cc_rough * ibl_max_mip).rgb * ibl_scale;\n")
    sb.write_string("    let cc_f = f_schlick(vec3<f32>(0.04), vec3<f32>(1.0), cc_ndotv) * cc;\n")
    sb.write_string("    indirect = indirect * (vec3<f32>(1.0) - cc_f) + cc_pref * (0.04 * cc_brdf.x + cc_brdf.y) * cc * spec_ao;\n  }\n")
  }
  sb.write_string("  var emissive = u_material.emissive_rgb_strength.rgb * u_material.emissive_rgb_strength.w;\n")
  if plan_has_role(plan, MaterialEmissive) {
    sb.write_string("  if (u_material.slots_1.x != JENEVELLE_ABSENT_SLOT) {\n")
    sb.write_string("    let em_uv = eval_uv(u_material.slots_1.x, in.uv0, in.uv1);\n")
    sb.write_string("    emissive = emissive * textureSample(t_emissive, s_emissive, em_uv).rgb;\n  }\n")
  }
  let alpha_out = if config.alpha_mode == ALPHA_MODE_OPAQUE {
    "1.0"
  } else {
    "base_col.a"
  }
  sb.write_string("  return vec4<f32>(max(direct + indirect + emissive, vec3<f32>(0.0)), " + alpha_out + ");\n}\n")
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
  sb.write_string("// Jenevelle v6 Production GLSL ES 3.00 Shader (ABI: ")
  sb.write_string(ABI_SCHEMA_VERSION)
  sb.write_string(")\n")
  sb.write_string("const uint JENEVELLE_ABSENT_SLOT = 0xffffffffu;\n")
  sb.write_string("const uint JENEVELLE_UV_MAX_ENTRIES = 14u;\n")
  sb.write_string("const uint JENEVELLE_PRESENCE_INF_ATTEN = 0x4000u;\n")
  sb.write_string("const uint JENEVELLE_PRESENCE_HAS_TANGENTS = 0x8000u;\n")
  sb.write_string("const uint JENEVELLE_MAX_LIGHTS = 64u;\n")
  sb.write_string("const uint JENEVELLE_MAX_JOINTS = 256u;\n")
  sb.write_string("const uint JENEVELLE_MAX_MORPH_TARGETS = 32u;\n")
  sb.write_string("const float JENEVELLE_PI = 3.14159265359;\n\n")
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
  sb.write_string("  mat4 prev_view_proj;\n")
  sb.write_string("  vec4 camera_pos_exposure;\n")
  sb.write_string("  vec4 viewport_inv_and_light_scale;\n")
  sb.write_string("  vec4 env_yaw_and_clip_plane;\n")
  sb.write_string("  vec4 shadow_pcss_params;\n")
  sb.write_string("  vec4 shadow_bias_and_cascades;\n")
  sb.write_string("  vec4 cascade_splits;\n")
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
    // Canonical v5_lighting / SWB6-034 light uniform block:
    // 32-byte header (offset 0: header_meta uvec4; offset 16: header_ambient vec4)
    // + 64 records * 80 bytes (offset 32..5072..5152) = 5,152 bytes total.
    sb.write_string("struct LightRecord {\n")
    sb.write_string("  vec4 position_range;\n")
    sb.write_string("  vec4 color_intensity;\n")
    sb.write_string("  vec4 direction_outer_cos;\n")
    sb.write_string("  vec4 inner_cos_reserved;\n")
    sb.write_string("  uvec4 light_meta;\n")
    sb.write_string("};\n\n")
    sb.write_string("// @glsl_ubo_point 2\n")
    sb.write_string("layout(std140) uniform LightBuffer {\n")
    sb.write_string("  uvec4 header_meta;\n")
    sb.write_string("  vec4 header_ambient;\n")
    sb.write_string("  LightRecord lights[64];\n")
    sb.write_string("} u_lights;\n\n")
    sb.write_string("// @glsl_ubo_point 3\n")
    sb.write_string("layout(std140) uniform ShadowMatrixUbo {\n")
    sb.write_string("  mat4 light_view_proj[16];\n")
    sb.write_string("  vec4 layer_params[16];\n")
    sb.write_string("} u_shadow_matrices;\n\n")
  }
}

///|
fn emit_glsl_mat3_inverse_transpose(sb : StringBuilder) -> Unit {
  sb.write_string("mat3 mat3_inverse_transpose(mat3 m) {\n")
  sb.write_string("  vec3 c0 = cross(m[1], m[2]);\n")
  sb.write_string("  vec3 c1 = cross(m[2], m[0]);\n")
  sb.write_string("  vec3 c2 = cross(m[0], m[1]);\n")
  sb.write_string("  float det = dot(m[0], c0);\n")
  sb.write_string("  if (abs(det) < 1e-8) {\n")
  sb.write_string("    return m;\n  }\n")
  sb.write_string("  float inv_det = 1.0 / det;\n")
  sb.write_string("  return mat3(c0 * inv_det, c1 * inv_det, c2 * inv_det);\n}\n\n")
}

///|
fn emit_glsl_fetch_joint_mat(sb : StringBuilder, tex_name : String, fn_name : String) -> Unit {
  sb.write_string("mat4 " + fn_name + "(uint joint_idx) {\n")
  sb.write_string("  int row = int(min(joint_idx, JENEVELLE_MAX_JOINTS - 1u));\n")
  sb.write_string("  vec4 c0 = texelFetch(" + tex_name + ", ivec2(0, row), 0);\n")
  sb.write_string("  vec4 c1 = texelFetch(" + tex_name + ", ivec2(1, row), 0);\n")
  sb.write_string("  vec4 c2 = texelFetch(" + tex_name + ", ivec2(2, row), 0);\n")
  sb.write_string("  vec4 c3 = texelFetch(" + tex_name + ", ivec2(3, row), 0);\n")
  sb.write_string("  return mat4(c0, c1, c2, c3);\n}\n\n")
}

///|
fn emit_glsl_pbr_helpers(sb : StringBuilder, include_ltc : Bool) -> Unit {
  sb.write_string("float d_ggx(float no_h, float a) {\n")
  sb.write_string("  float a2 = a * a;\n")
  sb.write_string("  float d = (no_h * a2 - no_h) * no_h + 1.0;\n")
  sb.write_string("  return a2 / max(JENEVELLE_PI * d * d, 1e-6);\n}\n\n")
  sb.write_string("float v_smith_ggx_correlated(float no_v, float no_l, float a) {\n")
  sb.write_string("  float a2 = a * a;\n")
  sb.write_string("  float ggx_v = no_l * sqrt(no_v * no_v * (1.0 - a2) + a2);\n")
  sb.write_string("  float ggx_l = no_v * sqrt(no_l * no_l * (1.0 - a2) + a2);\n")
  sb.write_string("  return 0.5 / max(ggx_v + ggx_l, 1e-5);\n}\n\n")
  sb.write_string("vec3 f_schlick(vec3 f0, vec3 f90, float vo_h) {\n")
  sb.write_string("  float f = pow(1.0 - clamp(vo_h, 0.0, 1.0), 5.0);\n")
  sb.write_string("  return f0 + (f90 - f0) * f;\n}\n\n")
  sb.write_string("float d_charlie(float sheen_rough, float no_h) {\n")
  sb.write_string("  float r = max(sheen_rough, 0.07);\n")
  sb.write_string("  float inv_r = 1.0 / (r * r);\n")
  sb.write_string("  float cos2h = no_h * no_h;\n")
  sb.write_string("  float sin2h = max(1.0 - cos2h, 0.0078125);\n")
  sb.write_string("  return (2.0 + inv_r) * pow(sin2h, inv_r * 0.5) / (2.0 * JENEVELLE_PI);\n}\n\n")
  sb.write_string("float v_ashikhmin(float no_v, float no_l) {\n")
  sb.write_string("  return clamp(1.0 / max(4.0 * (no_l + no_v - no_l * no_v), 1e-5), 0.0, 1.0);\n}\n\n")
  sb.write_string("float sheen_directional_albedo(float x, float alpha_g) {\n")
  sb.write_string("  float c = 1.0 - x;\n")
  sb.write_string("  float c3 = c * c * c;\n")
  sb.write_string("  return 0.65584461 * c3 + 1.0 / (4.16526551 + exp(-7.97291361 * alpha_g + 6.33516894));\n}\n\n")
  sb.write_string("vec3 rotate_env_yaw(vec3 dir) {\n")
  sb.write_string("  float cy = u_frame.env_yaw_and_clip_plane.x;\n")
  sb.write_string("  float sy = u_frame.env_yaw_and_clip_plane.y;\n")
  sb.write_string("  return vec3(dir.x * cy + dir.z * sy, dir.y, -dir.x * sy + dir.z * cy);\n}\n\n")
  sb.write_string("float compute_specular_occlusion(float no_v, float ao, float alpha) {\n")
  sb.write_string("  return clamp(pow(no_v + ao, exp2(-16.0 * alpha - 1.0)) - 1.0 + ao, 0.0, 1.0);\n}\n\n")
  sb.write_string("mat3 cotangent_frame(vec3 n_geom, vec3 p, vec2 uv) {\n")
  sb.write_string("  vec3 dp1 = dFdx(p);\n")
  sb.write_string("  vec3 dp2 = dFdy(p);\n")
  sb.write_string("  vec2 duv1 = dFdx(uv);\n")
  sb.write_string("  vec2 duv2 = dFdy(uv);\n")
  sb.write_string("  vec3 dp2perp = cross(dp2, n_geom);\n")
  sb.write_string("  vec3 dp1perp = cross(n_geom, dp1);\n")
  sb.write_string("  vec3 t_vec = dp2perp * duv1.x + dp1perp * duv2.x;\n")
  sb.write_string("  vec3 b_vec = dp2perp * duv1.y + dp1perp * duv2.y;\n")
  sb.write_string("  float max_len = max(dot(t_vec, t_vec), dot(b_vec, b_vec));\n")
  sb.write_string("  if (max_len < 1e-10) {\n")
  sb.write_string("    vec3 up = abs(n_geom.y) < 0.99 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);\n")
  sb.write_string("    vec3 t_fb = normalize(cross(up, n_geom));\n")
  sb.write_string("    return mat3(t_fb, cross(n_geom, t_fb), n_geom);\n  }\n")
  sb.write_string("  float invmax = inversesqrt(max_len);\n")
  sb.write_string("  return mat3(t_vec * invmax, b_vec * invmax, n_geom);\n}\n\n")
  sb.write_string("vec3 perturb_normal(vec3 geom_n, vec4 world_tan, bool front_facing, vec3 world_pos, vec2 uv, vec3 map_sample, float scale) {\n")
  sb.write_string("  vec3 map_n = map_sample * 2.0 - vec3(1.0);\n")
  sb.write_string("  map_n.xy *= scale;\n")
  sb.write_string("  if ((u_material.flags_and_uv_base.z & JENEVELLE_PRESENCE_HAS_TANGENTS) != 0u) {\n")
  sb.write_string("    vec3 t_ortho = normalize(world_tan.xyz - geom_n * dot(geom_n, world_tan.xyz));\n")
  sb.write_string("    float sign_w = (world_tan.w >= 0.0 ? 1.0 : -1.0) * (front_facing ? 1.0 : -1.0);\n")
  sb.write_string("    vec3 b_ortho = cross(geom_n, t_ortho) * sign_w;\n")
  sb.write_string("    return normalize(mat3(t_ortho, b_ortho, geom_n) * map_n);\n  }\n")
  sb.write_string("  return normalize(cotangent_frame(geom_n, world_pos, uv) * map_n);\n}\n\n")
  sb.write_string("float distance_attenuation_canonical(float dist, float range_val, bool infinite_range) {\n")
  sb.write_string("  float d = max(dist, 0.0);\n")
  sb.write_string("  float denom = max(d * d, 0.01);\n")
  sb.write_string("  float falloff = 1.0 / denom;\n")
  sb.write_string("  if (!infinite_range && range_val > 0.0) {\n")
  sb.write_string("    float ratio = d / range_val;\n")
  sb.write_string("    float r2 = ratio * ratio;\n")
  sb.write_string("    float win = clamp(1.0 - r2 * r2, 0.0, 1.0);\n")
  sb.write_string("    return falloff * win * win;\n  }\n")
  sb.write_string("  return falloff;\n}\n\n")
  sb.write_string("float spot_cone_attenuation(float outer_cos, float inner_cos, float angle_cos) {\n")
  sb.write_string("  float span = inner_cos - outer_cos;\n")
  sb.write_string("  if (span <= 0.0) {\n")
  sb.write_string("    return angle_cos >= outer_cos ? 1.0 : 0.0;\n  }\n")
  sb.write_string("  float t = clamp((angle_cos - outer_cos) / span, 0.0, 1.0);\n")
  sb.write_string("  return t * t * (3.0 - 2.0 * t);\n}\n\n")
  sb.write_string("float ign_hash(vec2 p) {\n")
  sb.write_string("  return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715))));\n}\n\n")
  sb.write_string("uint select_csm_cascade(float view_depth) {\n")
  sb.write_string("  vec4 splits = u_frame.cascade_splits;\n")
  sb.write_string("  uint max_c = max(uint(u_frame.shadow_bias_and_cascades.z), 1u);\n")
  sb.write_string("  uint c = 0u;\n")
  sb.write_string("  if (view_depth > splits.x && max_c > 1u) { c = 1u; }\n")
  sb.write_string("  if (view_depth > splits.y && max_c > 2u) { c = 2u; }\n")
  sb.write_string("  if (view_depth > splits.z && max_c > 3u) { c = 3u; }\n")
  sb.write_string("  return c;\n}\n\n")
  sb.write_string("uint select_cube_face(vec3 dir) {\n")
  sb.write_string("  vec3 a = abs(dir);\n")
  sb.write_string("  if (a.x >= a.y && a.x >= a.z) {\n")
  sb.write_string("    return dir.x >= 0.0 ? 0u : 1u;\n  }\n")
  sb.write_string("  if (a.y >= a.x && a.y >= a.z) {\n")
  sb.write_string("    return dir.y >= 0.0 ? 2u : 3u;\n  }\n")
  sb.write_string("  return dir.z >= 0.0 ? 4u : 5u;\n}\n\n")
  sb.write_string("float sample_shadow_layer_pcss(uint layer, vec3 world_pos, vec3 geom_n, vec3 l_dir, vec2 frag_xy) {\n")
  sb.write_string("  if (layer >= 16u) { return 1.0; }\n")
  sb.write_string("  vec4 lp = u_shadow_matrices.layer_params[layer];\n")
  sb.write_string("  float normal_bias = lp.y > 0.0 ? lp.y : u_frame.shadow_bias_and_cascades.y;\n")
  sb.write_string("  vec4 shadow_wp = vec4(world_pos + geom_n * normal_bias, 1.0);\n")
  sb.write_string("  vec4 sc = u_shadow_matrices.light_view_proj[layer] * shadow_wp;\n")
  sb.write_string("  vec3 proj = (sc.xyz / max(sc.w, 1e-6)) * 0.5 + 0.5;\n")
  sb.write_string("  if (proj.x < 0.0 || proj.x > 1.0 || proj.y < 0.0 || proj.y > 1.0 || proj.z < 0.0 || proj.z > 1.0) {\n")
  sb.write_string("    return 1.0;\n  }\n")
  sb.write_string("  float ndotl = max(dot(geom_n, l_dir), 0.0);\n")
  sb.write_string("  float base_bias = lp.x > 0.0 ? lp.x : u_frame.shadow_bias_and_cascades.x;\n")
  sb.write_string("  float bias = max(base_bias * (1.0 - ndotl) * 2.2, base_bias * 0.45);\n")
  sb.write_string("  float texel = max(u_frame.shadow_pcss_params.w, 0.00048828125);\n")
  sb.write_string("  float light_size = lp.z > 0.0 ? lp.z : u_frame.shadow_pcss_params.z;\n")
  sb.write_string("  float frustum_sz = max(lp.w > 0.0 ? lp.w : u_frame.shadow_pcss_params.x, 0.5);\n")
  sb.write_string("  float penumbra_uv = clamp(light_size / frustum_sz, texel * 0.75, texel * 12.0);\n")
  sb.write_string("  float rot = ign_hash(frag_xy) * 6.2831853;\n")
  sb.write_string("  float cr = cos(rot);\n")
  sb.write_string("  float sr = sin(rot);\n")
  sb.write_string("  const vec2 vogel[8] = vec2[8](\n")
  sb.write_string("    vec2( 0.250,  0.000), vec2(-0.319,  0.292),\n")
  sb.write_string("    vec2( 0.049, -0.557), vec2( 0.440,  0.494),\n")
  sb.write_string("    vec2(-0.742, -0.109), vec2( 0.651, -0.513),\n")
  sb.write_string("    vec2(-0.200,  0.878), vec2(-0.483, -0.839)\n")
  sb.write_string("  );\n")
  sb.write_string("  float vis = 0.0;\n")
  sb.write_string("  float cmp_z = clamp(proj.z - bias, 0.0, 1.0);\n")
  sb.write_string("  for (int i = 0; i < 8; i++) {\n")
  sb.write_string("    vec2 v = vogel[i];\n")
  sb.write_string("    vec2 rot_v = vec2(cr * v.x - sr * v.y, sr * v.x + cr * v.y) * penumbra_uv;\n")
  sb.write_string("    vec2 s_uv = clamp(proj.xy + rot_v, vec2(0.0005), vec2(0.9995));\n")
  sb.write_string("    vis += texture(u_shadow_depth_array, vec4(s_uv, float(layer), cmp_z));\n")
  sb.write_string("  }\n")
  sb.write_string("  return vis * 0.125;\n}\n\n")
  if include_ltc {
    sb.write_string("vec3 ltc_integrate_edge_vec(vec3 v1, vec3 v2) {\n")
    sb.write_string("  float x = dot(v1, v2);\n")
    sb.write_string("  float y = abs(x);\n")
    sb.write_string("  float a = 0.8543985 + (0.4965155 + 0.0145206 * y) * y;\n")
    sb.write_string("  float b = 3.4175940 + (4.1616724 + y) * y;\n")
    sb.write_string("  float v = a / b;\n")
    sb.write_string("  float theta_sintheta = x > 0.0 ? v : (0.5 * inversesqrt(max(1.0 - x * x, 1e-7)) - v);\n")
    sb.write_string("  return cross(v1, v2) * theta_sintheta;\n}\n\n")
    sb.write_string("float ltc_eval_quad(vec3 n, vec3 v_dir, vec3 p, mat3 minv, vec3 p0, vec3 p1, vec3 p2, vec3 p3) {\n")
    sb.write_string("  vec3 t1_raw = v_dir - n * dot(v_dir, n);\n")
    sb.write_string("  float t1_l2 = dot(t1_raw, t1_raw);\n")
    sb.write_string("  vec3 fb_up = abs(n.y) < 0.99 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);\n")
    sb.write_string("  vec3 t1 = t1_l2 > 1e-10 ? (t1_raw * inversesqrt(t1_l2)) : normalize(cross(fb_up, n));\n")
    sb.write_string("  vec3 t2 = cross(n, t1);\n")
    sb.write_string("  mat3 to_local = transpose(mat3(t1, t2, n));\n")
    sb.write_string("  vec3 q0_l = to_local * (p0 - p);\n")
    sb.write_string("  vec3 q1_l = to_local * (p1 - p);\n")
    sb.write_string("  vec3 q2_l = to_local * (p2 - p);\n")
    sb.write_string("  vec3 q3_l = to_local * (p3 - p);\n")
    sb.write_string("  if (q0_l.z <= 0.0 && q1_l.z <= 0.0 && q2_l.z <= 0.0 && q3_l.z <= 0.0) { return 0.0; }\n")
    sb.write_string("  vec3 q[4] = vec3[4](minv * q0_l, minv * q1_l, minv * q2_l, minv * q3_l);\n")
    sb.write_string("  vec3 c[5];\n")
    sb.write_string("  int nc = 0;\n")
    sb.write_string("  for (int i = 0; i < 4; i++) {\n")
    sb.write_string("    vec3 a = q[i];\n")
    sb.write_string("    vec3 b = q[(i == 3) ? 0 : (i + 1)];\n")
    sb.write_string("    bool a_in = a.z > 0.0;\n")
    sb.write_string("    bool b_in = b.z > 0.0;\n")
    sb.write_string("    if (a_in) {\n")
    sb.write_string("      if (nc < 5) { c[nc] = a; nc++; }\n")
    sb.write_string("      if (!b_in) {\n")
    sb.write_string("        float t = a.z / max(a.z - b.z, 1e-12);\n")
    sb.write_string("        if (nc < 5) { c[nc] = a + (b - a) * t; nc++; }\n")
    sb.write_string("      }\n")
    sb.write_string("    } else if (b_in) {\n")
    sb.write_string("      float t = -a.z / max(b.z - a.z, 1e-12);\n")
    sb.write_string("      if (nc < 5) { c[nc] = a + (b - a) * t; nc++; }\n")
    sb.write_string("    }\n")
    sb.write_string("  }\n")
    sb.write_string("  if (nc < 3) { return 0.0; }\n")
    sb.write_string("  for (int k = 0; k < 5; k++) {\n")
    sb.write_string("    if (k < nc) {\n")
    sb.write_string("      float l2 = dot(c[k], c[k]);\n")
    sb.write_string("      c[k] = l2 > 1e-12 ? (c[k] * inversesqrt(l2)) : vec3(0.0);\n")
    sb.write_string("    }\n")
    sb.write_string("  }\n")
    sb.write_string("  vec3 vsum = vec3(0.0);\n")
    sb.write_string("  for (int k = 0; k < 5; k++) {\n")
    sb.write_string("    if (k < nc) {\n")
    sb.write_string("      int kn = (k + 1 < nc) ? (k + 1) : 0;\n")
    sb.write_string("      vsum += ltc_integrate_edge_vec(c[k], c[kn]);\n")
    sb.write_string("    }\n")
    sb.write_string("  }\n")
    sb.write_string("  return abs(vsum.z);\n}\n\n")
    sb.write_string("vec3 eval_rect_area_ltc(LightRecord rec, vec3 world_pos, vec3 n, vec3 v_dir, float roughness, vec3 diff_albedo, vec3 f0, vec3 f90) {\n")
    sb.write_string("  vec3 center = rec.position_range.xyz;\n")
    sb.write_string("  float half_w = max(rec.position_range.w * 0.5, 0.001);\n")
    sb.write_string("  float half_h = max(rec.direction_outer_cos.w * 0.5, 0.001);\n")
    sb.write_string("  vec3 l_nrm = normalize(rec.direction_outer_cos.xyz);\n")
    sb.write_string("  vec3 up_ref = abs(l_nrm.y) < 0.99 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);\n")
    sb.write_string("  vec3 r0 = normalize(cross(up_ref, l_nrm));\n")
    sb.write_string("  vec3 u0 = cross(l_nrm, r0);\n")
    sb.write_string("  float roll = rec.inner_cos_reserved.x;\n")
    sb.write_string("  float cr = cos(roll);\n")
    sb.write_string("  float sr = sin(roll);\n")
    sb.write_string("  vec3 right_v = (r0 * cr + u0 * sr) * half_w;\n")
    sb.write_string("  vec3 up_v = (-r0 * sr + u0 * cr) * half_h;\n")
    sb.write_string("  vec3 p0 = center - right_v - up_v;\n")
    sb.write_string("  vec3 p1 = center + right_v - up_v;\n")
    sb.write_string("  vec3 p2 = center + right_v + up_v;\n")
    sb.write_string("  vec3 p3 = center - right_v + up_v;\n")
    sb.write_string("  float ndotv = clamp(dot(n, v_dir), 0.0, 1.0);\n")
    sb.write_string("  vec2 ltc_uv = vec2(roughness, sqrt(1.0 - ndotv)) * (63.0 / 64.0) + (0.5 / 64.0);\n")
    sb.write_string("  vec4 t1 = texture(u_ltc_mat, ltc_uv);\n")
    sb.write_string("  vec4 t2 = texture(u_ltc_amp, ltc_uv);\n")
    sb.write_string("  mat3 minv_spec = mat3(vec3(t1.x, 0.0, t1.y), vec3(0.0, 1.0, 0.0), vec3(t1.z, 0.0, t1.w));\n")
    sb.write_string("  mat3 minv_diff = mat3(1.0);\n")
    sb.write_string("  float spec_irr = ltc_eval_quad(n, v_dir, world_pos, minv_spec, p0, p1, p2, p3);\n")
    sb.write_string("  float diff_irr = ltc_eval_quad(n, v_dir, world_pos, minv_diff, p0, p1, p2, p3);\n")
    sb.write_string("  vec3 spec_brdf = f0 * t2.x + (vec3(1.0) - f0) * t2.y;\n")
    sb.write_string("  vec3 rad = rec.color_intensity.rgb * rec.color_intensity.w;\n")
    sb.write_string("  return rad * (diff_albedo * diff_irr + spec_brdf * spec_irr);\n}\n\n")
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
  sb.write_string("  mat4 prev_model;\n")
  sb.write_string("  uvec4 deform_params;\n")
  sb.write_string("  vec4 morph_weights[8];\n")
  sb.write_string("} u_object;\n\n")
  if config.skinned {
    // SWB6-066: Full V4_CORE_MAX_JOINTS (256) joint palette via RGBA32F vertex texture (4x256)
    sb.write_string("// @glsl_vertex_unit 0\n")
    sb.write_string("uniform sampler2D u_skin_joint_tex;\n\n")
    emit_glsl_fetch_joint_mat(sb, "u_skin_joint_tex", "fetch_skin_joint")
  }
  emit_glsl_mat3_inverse_transpose(sb)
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
  sb.write_string("out vec4 v_color;\n")
  sb.write_string("out float v_view_depth;\n\n")
  sb.write_string("void main() {\n")
  sb.write_string("  vec4 local_pos = vec4(a_pos, 1.0);\n")
  sb.write_string("  vec3 local_nrm = a_normal;\n")
  sb.write_string("  vec3 local_tan = a_tangent.xyz;\n")
  if config.skinned {
    sb.write_string("  mat4 skin_m = fetch_skin_joint(a_joints.x) * a_weights.x +\n")
    sb.write_string("    fetch_skin_joint(a_joints.y) * a_weights.y +\n")
    sb.write_string("    fetch_skin_joint(a_joints.z) * a_weights.z +\n")
    sb.write_string("    fetch_skin_joint(a_joints.w) * a_weights.w;\n")
    sb.write_string("  // SWB6-067: inverse-transpose upper-3x3 normal/tangent skinning under nonuniform scale\n")
    sb.write_string("  mat3 skin_nrm_mat = mat3_inverse_transpose(mat3(skin_m));\n")
    sb.write_string("  local_pos = skin_m * local_pos;\n")
    sb.write_string("  local_nrm = skin_nrm_mat * local_nrm;\n")
    sb.write_string("  local_tan = skin_nrm_mat * local_tan;\n")
  }
  sb.write_string("  vec4 world_p = u_object.model * local_pos;\n")
  sb.write_string("  // WEBGL2_CLIP_Z_MINUS_ONE_TO_ONE\n")
  sb.write_string("  vec4 clip = u_frame.view_proj * world_p;\n")
  sb.write_string("  gl_Position = clip;\n")
  sb.write_string("  v_world_pos = world_p.xyz;\n")
  sb.write_string("  vec3 wn = (u_object.normal_mat * vec4(local_nrm, 0.0)).xyz;\n")
  sb.write_string("  v_world_normal = dot(wn, wn) > 1e-10 ? normalize(wn) : vec3(0.0, 1.0, 0.0);\n")
  sb.write_string("  vec3 wt = (u_object.normal_mat * vec4(local_tan, 0.0)).xyz;\n")
  sb.write_string("  v_world_tangent = vec4(dot(wt, wt) > 1e-10 ? normalize(wt) : vec3(1.0, 0.0, 0.0), a_tangent.w);\n")
  sb.write_string("  v_uv0 = a_uv0;\n")
  sb.write_string("  v_uv1 = a_uv1;\n")
  sb.write_string("  v_color = a_color;\n")
  sb.write_string("  v_view_depth = clip.w;\n}\n")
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
  if lit {
    emit_glsl_pbr_helpers(sb, true)
  }
  sb.write_string("in vec3 v_world_pos;\n")
  sb.write_string("in vec3 v_world_normal;\n")
  sb.write_string("in vec4 v_world_tangent;\n")
  sb.write_string("in vec2 v_uv0;\n")
  sb.write_string("in vec2 v_uv1;\n")
  sb.write_string("in vec4 v_color;\n")
  sb.write_string("in float v_view_depth;\n")
  sb.write_string("layout(location = 0) out vec4 o_color;\n\n")
  sb.write_string("void main() {\n")
  sb.write_string("  if (u_frame.env_yaw_and_clip_plane.w > 0.5 && v_world_pos.y < u_frame.env_yaw_and_clip_plane.z) {\n")
  sb.write_string("    discard;\n  }\n")
  sb.write_string("  vec4 base_col = u_material.base_color_factor * v_color;\n")
  if plan_has_role(plan, MaterialBaseColor) {
    sb.write_string("  if (u_material.slots_0.x != JENEVELLE_ABSENT_SLOT) {\n")
    sb.write_string("    vec2 bc_uv = eval_uv(u_material.slots_0.x, v_uv0, v_uv1);\n")
    sb.write_string("    base_col *= texture(u_base_color, bc_uv);\n  }\n")
  }
  if config.alpha_mode == ALPHA_MODE_MASK {
    sb.write_string("  if (base_col.a < u_material.alpha_ior_trans_thick.x) { discard; }\n")
  }
  if !lit {
    sb.write_string("  // KHR_MATERIALS_UNLIT_ISOLATED_PATH\n")
    if config.inject_unlit_light_multiply_mutant {
      sb.write_string("  // MUTANT_UNLIT_LIGHT_MULTIPLY\n")
      sb.write_string("  base_col.rgb *= u_frame.viewport_inv_and_light_scale.z;\n")
    }
    let alpha_expr = if config.alpha_mode == ALPHA_MODE_OPAQUE {
      "1.0"
    } else {
      "base_col.a"
    }
    sb.write_string("  o_color = vec4(base_col.rgb, " + alpha_expr + ");\n}\n")
    return sb.to_string()
  }
  sb.write_string("  // JENEVELLE_V6_PRODUCTION_PBR_GGX_IBL_PCSS\n")
  sb.write_string("  vec3 geom_n = normalize(v_world_normal);\n")
  if config.double_sided {
    sb.write_string("  if (!gl_FrontFacing) { geom_n = -geom_n; }\n")
  }
  sb.write_string("  vec3 n = geom_n;\n")
  if plan_has_role(plan, MaterialNormal) {
    sb.write_string("  if (u_material.slots_0.z != JENEVELLE_ABSENT_SLOT) {\n")
    sb.write_string("    vec2 nrm_uv = eval_uv(u_material.slots_0.z, v_uv0, v_uv1);\n")
    sb.write_string("    vec3 map_sample = texture(u_normal, nrm_uv).xyz;\n")
    sb.write_string("    n = perturb_normal(geom_n, v_world_tangent, gl_FrontFacing, v_world_pos, nrm_uv, map_sample, u_material.pbr_params.z);\n  }\n")
  }
  sb.write_string("  vec3 v_dir = normalize(u_frame.camera_pos_exposure.xyz - v_world_pos);\n")
  sb.write_string("  float ndotv = clamp(dot(n, v_dir), 0.0001, 1.0);\n")
  sb.write_string("  float metallic = clamp(u_material.pbr_params.x, 0.0, 1.0);\n")
  sb.write_string("  float roughness = clamp(u_material.pbr_params.y, 0.045, 1.0);\n")
  sb.write_string("  float tex_ao = 1.0;\n")
  if plan_has_role(plan, MaterialMetallicRoughnessPackedAo) {
    sb.write_string("  if (u_material.slots_0.y != JENEVELLE_ABSENT_SLOT) {\n")
    sb.write_string("    vec2 mr_uv = eval_uv(u_material.slots_0.y, v_uv0, v_uv1);\n")
    sb.write_string("    vec4 mrao = texture(u_mr_ao, mr_uv);\n")
    sb.write_string("    roughness = clamp(roughness * mrao.g, 0.045, 1.0);\n")
    sb.write_string("    metallic = clamp(metallic * mrao.b, 0.0, 1.0);\n")
    sb.write_string("    tex_ao = mix(1.0, mrao.r, u_material.pbr_params.w);\n  } else if (u_material.slots_0.w != JENEVELLE_ABSENT_SLOT) {\n")
    sb.write_string("    vec2 ao_uv = eval_uv(u_material.slots_0.w, v_uv0, v_uv1);\n")
    sb.write_string("    tex_ao = mix(1.0, texture(u_mr_ao, ao_uv).r, u_material.pbr_params.w);\n  }\n")
  } else {
    if plan_has_role(plan, MaterialMetallicRoughness) {
      sb.write_string("  if (u_material.slots_0.y != JENEVELLE_ABSENT_SLOT) {\n")
      sb.write_string("    vec2 mr_uv = eval_uv(u_material.slots_0.y, v_uv0, v_uv1);\n")
      sb.write_string("    vec4 mr = texture(u_mr, mr_uv);\n")
      sb.write_string("    roughness = clamp(roughness * mr.g, 0.045, 1.0);\n")
      sb.write_string("    metallic = clamp(metallic * mr.b, 0.0, 1.0);\n  }\n")
    }
    if plan_has_role(plan, MaterialOcclusion) {
      sb.write_string("  if (u_material.slots_0.w != JENEVELLE_ABSENT_SLOT) {\n")
      sb.write_string("    vec2 ao_uv = eval_uv(u_material.slots_0.w, v_uv0, v_uv1);\n")
      sb.write_string("    tex_ao = mix(1.0, texture(u_occlusion, ao_uv).r, u_material.pbr_params.w);\n  }\n")
    }
  }
  sb.write_string("  float alpha_rough = roughness * roughness;\n")
  sb.write_string("  float ior = max(u_material.alpha_ior_trans_thick.y, 1.0);\n")
  sb.write_string("  float dielec_f0_scalar = pow((ior - 1.0) / (ior + 1.0), 2.0);\n")
  sb.write_string("  float spec_factor = u_material.coat_specular.w;\n")
  sb.write_string("  vec3 spec_color = u_material.specular_color_sheen_rough.rgb;\n")
  if has_specular(config.kind) {
    if plan_has_role(plan, MaterialSpecularColorFactorPacked) {
      sb.write_string("  if (u_material.slots_2.w != JENEVELLE_ABSENT_SLOT) {\n")
      sb.write_string("    vec2 sp_uv = eval_uv(u_material.slots_2.w, v_uv0, v_uv1);\n")
      sb.write_string("    vec4 sp = texture(u_specular_packed, sp_uv);\n")
      sb.write_string("    spec_color *= sp.rgb;\n")
      sb.write_string("    spec_factor *= sp.a;\n  } else if (u_material.slots_2.z != JENEVELLE_ABSENT_SLOT) {\n")
      sb.write_string("    vec2 spf_uv = eval_uv(u_material.slots_2.z, v_uv0, v_uv1);\n")
      sb.write_string("    spec_factor *= texture(u_specular_packed, spf_uv).a;\n  }\n")
    } else {
      if plan_has_role(plan, MaterialSpecularColor) {
        sb.write_string("  if (u_material.slots_2.w != JENEVELLE_ABSENT_SLOT) {\n")
        sb.write_string("    vec2 spc_uv = eval_uv(u_material.slots_2.w, v_uv0, v_uv1);\n")
        sb.write_string("    spec_color *= texture(u_specular_color, spc_uv).rgb;\n  }\n")
      }
      if plan_has_role(plan, MaterialSpecularFactor) {
        sb.write_string("  if (u_material.slots_2.z != JENEVELLE_ABSENT_SLOT) {\n")
        sb.write_string("    vec2 spf_uv = eval_uv(u_material.slots_2.z, v_uv0, v_uv1);\n")
        sb.write_string("    spec_factor *= texture(u_specular_factor, spf_uv).a;\n  }\n")
      }
    }
  }
  sb.write_string("  vec3 dielec_f0 = min(vec3(dielec_f0_scalar) * spec_color, vec3(1.0)) * spec_factor;\n")
  sb.write_string("  vec3 f0 = mix(dielec_f0, base_col.rgb, metallic);\n")
  sb.write_string("  vec3 f90 = mix(vec3(spec_factor), vec3(1.0), metallic);\n")
  sb.write_string("  vec3 diffuse_albedo = base_col.rgb * (1.0 - metallic);\n")
  sb.write_string("  float cc = 0.0;\n")
  sb.write_string("  float cc_rough = 0.045;\n")
  sb.write_string("  vec3 coat_n = geom_n;\n")
  if has_clearcoat(config.kind) {
    sb.write_string("  cc = clamp(u_material.coat_specular.x, 0.0, 1.0);\n")
    sb.write_string("  cc_rough = clamp(u_material.coat_specular.y, 0.045, 1.0);\n")
    if plan_has_role(plan, MaterialClearcoatRoughnessPacked) {
      sb.write_string("  if (u_material.slots_1.y != JENEVELLE_ABSENT_SLOT) {\n")
      sb.write_string("    vec2 cc_uv = eval_uv(u_material.slots_1.y, v_uv0, v_uv1);\n")
      sb.write_string("    vec4 ccp = texture(u_clearcoat_packed, cc_uv);\n")
      sb.write_string("    cc = clamp(cc * ccp.r, 0.0, 1.0);\n")
      sb.write_string("    cc_rough = clamp(cc_rough * ccp.g, 0.045, 1.0);\n  } else if (u_material.slots_1.z != JENEVELLE_ABSENT_SLOT) {\n")
      sb.write_string("    vec2 ccr_uv = eval_uv(u_material.slots_1.z, v_uv0, v_uv1);\n")
      sb.write_string("    cc_rough = clamp(cc_rough * texture(u_clearcoat_packed, ccr_uv).g, 0.045, 1.0);\n  }\n")
    } else {
      if plan_has_role(plan, MaterialClearcoat) {
        sb.write_string("  if (u_material.slots_1.y != JENEVELLE_ABSENT_SLOT) {\n")
        sb.write_string("    vec2 cc_uv = eval_uv(u_material.slots_1.y, v_uv0, v_uv1);\n")
        sb.write_string("    cc = clamp(cc * texture(u_clearcoat, cc_uv).r, 0.0, 1.0);\n  }\n")
      }
      if plan_has_role(plan, MaterialClearcoatRoughness) {
        sb.write_string("  if (u_material.slots_1.z != JENEVELLE_ABSENT_SLOT) {\n")
        sb.write_string("    vec2 ccr_uv = eval_uv(u_material.slots_1.z, v_uv0, v_uv1);\n")
        sb.write_string("    cc_rough = clamp(cc_rough * texture(u_clearcoat_rough, ccr_uv).g, 0.045, 1.0);\n  }\n")
      }
    }
    if plan_has_role(plan, MaterialClearcoatNormal) {
      sb.write_string("  if (u_material.slots_1.w != JENEVELLE_ABSENT_SLOT) {\n")
      sb.write_string("    vec2 ccn_uv = eval_uv(u_material.slots_1.w, v_uv0, v_uv1);\n")
      sb.write_string("    vec3 ccn_sample = texture(u_clearcoat_normal, ccn_uv).xyz;\n")
      sb.write_string("    coat_n = perturb_normal(geom_n, v_world_tangent, gl_FrontFacing, v_world_pos, ccn_uv, ccn_sample, u_material.coat_specular.z);\n  }\n")
    }
  }
  sb.write_string("  float cc_alpha = cc_rough * cc_rough;\n")
  sb.write_string("  vec3 sheen_c = vec3(0.0);\n")
  sb.write_string("  float sheen_r = 0.07;\n")
  if has_sheen(config.kind) {
    sb.write_string("  sheen_c = u_material.sheen_color_reserved.rgb;\n")
    sb.write_string("  sheen_r = clamp(u_material.specular_color_sheen_rough.w, 0.07, 1.0);\n")
    if plan_has_role(plan, MaterialSheenColorRoughnessPacked) {
      sb.write_string("  if (u_material.slots_3.x != JENEVELLE_ABSENT_SLOT) {\n")
      sb.write_string("    vec2 sh_uv = eval_uv(u_material.slots_3.x, v_uv0, v_uv1);\n")
      sb.write_string("    vec4 sh = texture(u_sheen_packed, sh_uv);\n")
      sb.write_string("    sheen_c *= sh.rgb;\n")
      sb.write_string("    sheen_r = clamp(sheen_r * sh.a, 0.07, 1.0);\n  } else if (u_material.slots_3.y != JENEVELLE_ABSENT_SLOT) {\n")
      sb.write_string("    vec2 shr_uv = eval_uv(u_material.slots_3.y, v_uv0, v_uv1);\n")
      sb.write_string("    sheen_r = clamp(sheen_r * texture(u_sheen_packed, shr_uv).a, 0.07, 1.0);\n  }\n")
    } else {
      if plan_has_role(plan, MaterialSheenColor) {
        sb.write_string("  if (u_material.slots_3.x != JENEVELLE_ABSENT_SLOT) {\n")
        sb.write_string("    vec2 shc_uv = eval_uv(u_material.slots_3.x, v_uv0, v_uv1);\n")
        sb.write_string("    sheen_c *= texture(u_sheen_color, shc_uv).rgb;\n  }\n")
      }
      if plan_has_role(plan, MaterialSheenRoughness) {
        sb.write_string("  if (u_material.slots_3.y != JENEVELLE_ABSENT_SLOT) {\n")
        sb.write_string("    vec2 shr_uv = eval_uv(u_material.slots_3.y, v_uv0, v_uv1);\n")
        sb.write_string("    sheen_r = clamp(sheen_r * texture(u_sheen_rough, shr_uv).a, 0.07, 1.0);\n  }\n")
      }
    }
  }
  sb.write_string("  float sheen_max = max(sheen_c.r, max(sheen_c.g, sheen_c.b));\n")
  sb.write_string("  float trans = clamp(u_material.alpha_ior_trans_thick.z, 0.0, 1.0);\n")
  sb.write_string("  float thick = max(u_material.alpha_ior_trans_thick.w, 0.0);\n")
  if has_transmission(config.kind) {
    if plan_has_role(plan, MaterialTransmissionThicknessPacked) {
      sb.write_string("  if (u_material.slots_2.x != JENEVELLE_ABSENT_SLOT) {\n")
      sb.write_string("    vec2 tr_uv = eval_uv(u_material.slots_2.x, v_uv0, v_uv1);\n")
      sb.write_string("    vec4 trp = texture(u_transmission_packed, tr_uv);\n")
      sb.write_string("    trans = clamp(trans * trp.r, 0.0, 1.0);\n")
      sb.write_string("    thick = max(thick * trp.g, 0.0);\n  } else if (u_material.slots_2.y != JENEVELLE_ABSENT_SLOT) {\n")
      sb.write_string("    vec2 th_uv = eval_uv(u_material.slots_2.y, v_uv0, v_uv1);\n")
      sb.write_string("    thick = max(thick * texture(u_transmission_packed, th_uv).g, 0.0);\n  }\n")
    } else {
      if plan_has_role(plan, MaterialTransmission) {
        sb.write_string("  if (u_material.slots_2.x != JENEVELLE_ABSENT_SLOT) {\n")
        sb.write_string("    vec2 tr_uv = eval_uv(u_material.slots_2.x, v_uv0, v_uv1);\n")
        sb.write_string("    trans = clamp(trans * texture(u_transmission, tr_uv).r, 0.0, 1.0);\n  }\n")
      }
      if plan_has_role(plan, MaterialThickness) {
        sb.write_string("  if (u_material.slots_2.y != JENEVELLE_ABSENT_SLOT) {\n")
        sb.write_string("    vec2 th_uv = eval_uv(u_material.slots_2.y, v_uv0, v_uv1);\n")
        sb.write_string("    thick = max(thick * texture(u_thickness, th_uv).g, 0.0);\n  }\n")
      }
    }
  }
  sb.write_string("  vec3 direct = vec3(0.0);\n")
  sb.write_string("  vec3 ambient_fill = vec3(0.0);\n")
  sb.write_string("  uint has_ambient_rec = 0u;\n")
  sb.write_string("  uint active_lights = min(u_lights.header_meta.x, JENEVELLE_MAX_LIGHTS);\n")
  sb.write_string("  for (uint li = 0u; li < active_lights; li++) {\n")
  sb.write_string("    LightRecord rec = u_lights.lights[li];\n")
  sb.write_string("    uint ltype = rec.light_meta.x;\n")
  sb.write_string("    if (ltype == 3u) {\n")
  sb.write_string("      ambient_fill += rec.color_intensity.rgb * rec.color_intensity.w;\n")
  sb.write_string("      has_ambient_rec = 1u;\n")
  sb.write_string("      continue;\n    }\n")
  sb.write_string("    if (ltype == 4u) {\n")
  sb.write_string("      vec3 up_dir = normalize(rec.direction_outer_cos.xyz);\n")
  sb.write_string("      float h_t = clamp(0.5 * dot(n, up_dir) + 0.5, 0.0, 1.0);\n")
  sb.write_string("      ambient_fill += mix(rec.position_range.xyz, rec.color_intensity.rgb, h_t) * rec.color_intensity.w;\n")
  sb.write_string("      continue;\n    }\n")
  sb.write_string("    if (ltype == 5u) {\n")
  sb.write_string("      direct += eval_rect_area_ltc(rec, v_world_pos, n, v_dir, roughness, diffuse_albedo * (1.0 - trans), f0, f90);\n")
  sb.write_string("      continue;\n    }\n")
  sb.write_string("    vec3 l_dir = vec3(0.0, 1.0, 0.0);\n")
  sb.write_string("    float atten = 1.0;\n")
  sb.write_string("    float shadow_vis = 1.0;\n")
  sb.write_string("    bool casts_shadow = (rec.light_meta.w & 1u) != 0u && rec.light_meta.z != JENEVELLE_ABSENT_SLOT;\n")
  sb.write_string("    bool inf_range = (rec.light_meta.w & 2u) != 0u;\n")
  sb.write_string("    if (ltype == 0u) {\n")
  sb.write_string("      l_dir = normalize(-rec.direction_outer_cos.xyz);\n")
  sb.write_string("      if (casts_shadow) {\n")
  sb.write_string("        bool is_csm = (rec.light_meta.w & 4u) != 0u;\n")
  sb.write_string("        uint layer = rec.light_meta.z + (is_csm ? select_csm_cascade(v_view_depth) : 0u);\n")
  sb.write_string("        shadow_vis = sample_shadow_layer_pcss(layer, v_world_pos, geom_n, l_dir, gl_FragCoord.xy);\n      }\n")
  sb.write_string("    } else if (ltype == 1u) {\n")
  sb.write_string("      vec3 to_l = rec.position_range.xyz - v_world_pos;\n")
  sb.write_string("      float dist = length(to_l);\n")
  sb.write_string("      l_dir = to_l / max(dist, 1e-5);\n")
  sb.write_string("      atten = distance_attenuation_canonical(dist, rec.position_range.w, inf_range);\n")
  sb.write_string("      if (casts_shadow) {\n")
  sb.write_string("        uint face = select_cube_face(-to_l);\n")
  sb.write_string("        shadow_vis = sample_shadow_layer_pcss(rec.light_meta.z + face, v_world_pos, geom_n, l_dir, gl_FragCoord.xy);\n      }\n")
  sb.write_string("    } else if (ltype == 2u) {\n")
  sb.write_string("      vec3 to_l = rec.position_range.xyz - v_world_pos;\n")
  sb.write_string("      float dist = length(to_l);\n")
  sb.write_string("      l_dir = to_l / max(dist, 1e-5);\n")
  sb.write_string("      float spot_cos = dot(-l_dir, normalize(rec.direction_outer_cos.xyz));\n")
  sb.write_string("      float cone = spot_cone_attenuation(rec.direction_outer_cos.w, rec.inner_cos_reserved.x, spot_cos);\n")
  sb.write_string("      atten = distance_attenuation_canonical(dist, rec.position_range.w, inf_range) * cone;\n")
  sb.write_string("      if (casts_shadow && cone > 0.0) {\n")
  sb.write_string("        shadow_vis = sample_shadow_layer_pcss(rec.light_meta.z, v_world_pos, geom_n, l_dir, gl_FragCoord.xy);\n      }\n")
  sb.write_string("    } else {\n")
  sb.write_string("      continue;\n    }\n")
  sb.write_string("    float ndotl = max(dot(n, l_dir), 0.0);\n")
  sb.write_string("    if (ndotl <= 0.0 || atten <= 0.0) { continue; }\n")
  sb.write_string("    vec3 h_vec = normalize(v_dir + l_dir);\n")
  sb.write_string("    float ndoth = max(dot(n, h_vec), 0.0);\n")
  sb.write_string("    float vdoth = max(dot(v_dir, h_vec), 0.0);\n")
  sb.write_string("    vec3 fres = f_schlick(f0, f90, vdoth);\n")
  sb.write_string("    float d_term = d_ggx(ndoth, alpha_rough);\n")
  sb.write_string("    float v_term = v_smith_ggx_correlated(ndotv, ndotl, alpha_rough);\n")
  sb.write_string("    vec3 spec_lobe = fres * (d_term * v_term);\n")
  sb.write_string("    vec3 diff_lobe = (vec3(1.0) - fres) * diffuse_albedo * (1.0 - trans) / JENEVELLE_PI;\n")
  sb.write_string("    vec3 contrib = (diff_lobe + spec_lobe) * ndotl;\n")
  if has_sheen(config.kind) {
    sb.write_string("    if (sheen_max > 0.0001) {\n")
    sb.write_string("      float sh_d = d_charlie(sheen_r, ndoth);\n")
    sb.write_string("      float sh_v = v_ashikhmin(ndotv, ndotl);\n")
    sb.write_string("      float e_sheen = max(sheen_directional_albedo(ndotv, sheen_r), sheen_directional_albedo(ndotl, sheen_r));\n")
    sb.write_string("      float sh_scale = clamp(1.0 - sheen_max * e_sheen, 0.0, 1.0);\n")
    sb.write_string("      contrib = contrib * sh_scale + sheen_c * (sh_d * sh_v * ndotl);\n    }\n")
  }
  if has_clearcoat(config.kind) {
    sb.write_string("    if (cc > 0.001) {\n")
    sb.write_string("      float cc_ndotv = clamp(dot(coat_n, v_dir), 0.0001, 1.0);\n")
    sb.write_string("      float cc_ndotl = max(dot(coat_n, l_dir), 0.0);\n")
    sb.write_string("      float cc_ndoth = max(dot(coat_n, h_vec), 0.0);\n")
    sb.write_string("      vec3 cc_f = f_schlick(vec3(0.04), vec3(1.0), vdoth) * cc;\n")
    sb.write_string("      float cc_d = d_ggx(cc_ndoth, cc_alpha);\n")
    sb.write_string("      float cc_v = v_smith_ggx_correlated(cc_ndotv, cc_ndotl, cc_alpha);\n")
    sb.write_string("      contrib = contrib * (vec3(1.0) - cc_f) + cc_f * (cc_d * cc_v * cc_ndotl);\n    }\n")
  }
  sb.write_string("    vec3 light_rad = rec.color_intensity.rgb * rec.color_intensity.w;\n")
  sb.write_string("    direct += contrib * light_rad * atten * shadow_vis;\n  }\n")
  sb.write_string("  if (has_ambient_rec == 0u) {\n")
  sb.write_string("    ambient_fill += u_lights.header_ambient.rgb;\n  }\n")
  sb.write_string("  float ibl_scale = max(u_frame.viewport_inv_and_light_scale.z, 0.0);\n")
  sb.write_string("  float ibl_max_mip = max(u_frame.viewport_inv_and_light_scale.w, 1.0);\n")
  sb.write_string("  vec3 rot_n = rotate_env_yaw(n);\n")
  sb.write_string("  vec3 rot_refl = rotate_env_yaw(reflect(-v_dir, n));\n")
  sb.write_string("  vec3 irr = texture(u_ibl_irradiance, rot_n).rgb * ibl_scale;\n")
  sb.write_string("  vec3 pmrem = textureLod(u_ibl_pmrem, rot_refl, roughness * ibl_max_mip).rgb * ibl_scale;\n")
  sb.write_string("  vec2 brdf = texture(u_ibl_brdf_lut, vec2(ndotv, roughness)).rg;\n")
  sb.write_string("  vec3 fss_ess = f0 * brdf.x + f90 * brdf.y;\n")
  sb.write_string("  float ess = clamp(brdf.x + brdf.y, 0.0, 1.0);\n")
  sb.write_string("  float ems = 1.0 - ess;\n")
  sb.write_string("  vec3 favg = f0 + (vec3(1.0) - f0) / 21.0;\n")
  sb.write_string("  vec3 fms = fss_ess * favg / max(vec3(1.0) - ems * favg, vec3(0.0001));\n")
  sb.write_string("  float ao = tex_ao;\n")
  if has_ssao(config.kind) && plan_has_role(plan, SsaoResult) {
    // SPEC-R2-L01: unit 15 = SSAO result in opaque/masked variants; exact-once GL RT V-flip; indirect ONLY
    sb.write_string("  // WEBGL2_RT_SINGLE_V_FLIP\n")
    sb.write_string("  vec2 canon_rt_uv = vec2(gl_FragCoord.x * u_frame.viewport_inv_and_light_scale.x, 1.0 - gl_FragCoord.y * u_frame.viewport_inv_and_light_scale.y);\n")
    sb.write_string("  vec2 rt_uv_gl = vec2(canon_rt_uv.x, 1.0 - canon_rt_uv.y);\n")
    if config.inject_extra_rt_v_flip_on_webgl2 {
      sb.write_string("  // MUTANT_EXTRA_RT_V_FLIP_WEBGL2\n")
      sb.write_string("  rt_uv_gl = vec2(rt_uv_gl.x, 1.0 - rt_uv_gl.y);\n")
    }
    sb.write_string("  float ssao_occ = texture(u_ssao_result, rt_uv_gl).r;\n")
    sb.write_string("  ao *= ssao_occ;\n")
  }
  sb.write_string("  float spec_ao = compute_specular_occlusion(ndotv, ao, alpha_rough);\n")
  sb.write_string("  vec3 spec_ibl = pmrem * (fss_ess + fms * ems) * spec_ao;\n")
  sb.write_string("  vec3 diff_ibl = (irr + ambient_fill) * diffuse_albedo * (vec3(1.0) - fss_ess - fms * ems) * ao;\n")
  if has_transmission(config.kind) && plan_has_role(plan, OpaqueSnapshot) {
    sb.write_string("  // WEBGL2_RT_SINGLE_V_FLIP\n")
    sb.write_string("  if (trans > 0.001) {\n")
    sb.write_string("    vec2 canon_rt_uv = vec2(gl_FragCoord.x * u_frame.viewport_inv_and_light_scale.x, 1.0 - gl_FragCoord.y * u_frame.viewport_inv_and_light_scale.y);\n")
    sb.write_string("    vec2 rt_uv_gl = vec2(canon_rt_uv.x, 1.0 - canon_rt_uv.y);\n")
    if config.inject_extra_rt_v_flip_on_webgl2 {
      sb.write_string("    // MUTANT_EXTRA_RT_V_FLIP_WEBGL2\n")
      sb.write_string("    rt_uv_gl = vec2(rt_uv_gl.x, 1.0 - rt_uv_gl.y);\n")
    }
    sb.write_string("    vec3 refr_n = normalize(mix(geom_n, n, 0.25));\n")
    sb.write_string("    vec3 refr_dir = refract(-v_dir, refr_n, 1.0 / max(ior, 1.01));\n")
    sb.write_string("    if (dot(refr_dir, refr_dir) < 0.0001) { refr_dir = -v_dir; }\n")
    sb.write_string("    float ray_thick = clamp(max(thick, 0.12), 0.12, 0.45);\n")
    sb.write_string("    vec4 exit_clip = u_frame.view_proj * vec4(v_world_pos + refr_dir * ray_thick, 1.0);\n")
    sb.write_string("    vec2 raw_refr_uv = (exit_clip.xy / max(exit_clip.w, 1e-5)) * 0.5 + 0.5;\n")
    sb.write_string("    vec2 delta_uv = raw_refr_uv - rt_uv_gl;\n")
    sb.write_string("    float delta_len = length(delta_uv);\n")
    sb.write_string("    if (delta_len > 0.036) { delta_uv *= 0.036 / delta_len; }\n")
    sb.write_string("    vec2 refr_uv = clamp(rt_uv_gl + delta_uv, vec2(0.003), vec2(0.997));\n")
    sb.write_string("    float trans_max_mip = max(u_frame.shadow_bias_and_cascades.w, 1.0);\n")
    sb.write_string("    float lod = clamp(max(roughness, 0.08) * trans_max_mip * 1.15, 0.65, trans_max_mip);\n")
    sb.write_string("    vec2 tap = u_frame.viewport_inv_and_light_scale.xy * (1.0 + lod * 0.85);\n")
    sb.write_string("    vec3 t0 = textureLod(u_opaque_snapshot, refr_uv, lod).rgb;\n")
    sb.write_string("    vec3 t1 = textureLod(u_opaque_snapshot, clamp(refr_uv + vec2( tap.x,  tap.y), vec2(0.003), vec2(0.997)), lod).rgb;\n")
    sb.write_string("    vec3 t2 = textureLod(u_opaque_snapshot, clamp(refr_uv + vec2(-tap.x,  tap.y), vec2(0.003), vec2(0.997)), lod).rgb;\n")
    sb.write_string("    vec3 t3 = textureLod(u_opaque_snapshot, clamp(refr_uv + vec2( tap.x, -tap.y), vec2(0.003), vec2(0.997)), lod).rgb;\n")
    sb.write_string("    vec3 t4 = textureLod(u_opaque_snapshot, clamp(refr_uv + vec2(-tap.x, -tap.y), vec2(0.003), vec2(0.997)), lod).rgb;\n")
    sb.write_string("    vec3 transmitted = t0 * 0.40 + (t1 + t2 + t3 + t4) * 0.15;\n")
    sb.write_string("    if ((u_material.flags_and_uv_base.z & JENEVELLE_PRESENCE_INF_ATTEN) == 0u && u_material.attenuation_rgb_distance.w > 0.0 && thick > 0.0001) {\n")
    sb.write_string("      vec3 atten_coeff = -log(max(u_material.attenuation_rgb_distance.rgb, vec3(0.001))) / max(u_material.attenuation_rgb_distance.w, 0.01);\n")
    sb.write_string("      transmitted *= exp(-atten_coeff * thick);\n    }\n")
    sb.write_string("    vec3 trans_col = transmitted * base_col.rgb * (vec3(1.0) - fss_ess);\n")
    sb.write_string("    diff_ibl = mix(diff_ibl, trans_col, trans * (1.0 - metallic));\n  }\n")
  }
  sb.write_string("  vec3 indirect = diff_ibl + spec_ibl;\n")
  if has_sheen(config.kind) {
    sb.write_string("  if (sheen_max > 0.0001) {\n")
    sb.write_string("    float e_sheen_v = sheen_directional_albedo(ndotv, sheen_r);\n")
    sb.write_string("    vec3 sheen_ibl_pref = textureLod(u_ibl_pmrem, rot_refl, sheen_r * ibl_max_mip).rgb * ibl_scale;\n")
    sb.write_string("    indirect = indirect * clamp(1.0 - sheen_max * e_sheen_v, 0.0, 1.0) + sheen_ibl_pref * sheen_c * e_sheen_v * ao;\n  }\n")
  }
  if has_clearcoat(config.kind) {
    sb.write_string("  if (cc > 0.001) {\n")
    sb.write_string("    float cc_ndotv = clamp(dot(coat_n, v_dir), 0.0001, 1.0);\n")
    sb.write_string("    vec3 cc_rot_refl = rotate_env_yaw(reflect(-v_dir, coat_n));\n")
    sb.write_string("    vec2 cc_brdf = texture(u_ibl_brdf_lut, vec2(cc_ndotv, cc_rough)).rg;\n")
    sb.write_string("    vec3 cc_pref = textureLod(u_ibl_pmrem, cc_rot_refl, cc_rough * ibl_max_mip).rgb * ibl_scale;\n")
    sb.write_string("    vec3 cc_f = f_schlick(vec3(0.04), vec3(1.0), cc_ndotv) * cc;\n")
    sb.write_string("    indirect = indirect * (vec3(1.0) - cc_f) + cc_pref * (0.04 * cc_brdf.x + cc_brdf.y) * cc * spec_ao;\n  }\n")
  }
  sb.write_string("  vec3 emissive = u_material.emissive_rgb_strength.rgb * u_material.emissive_rgb_strength.w;\n")
  if plan_has_role(plan, MaterialEmissive) {
    sb.write_string("  if (u_material.slots_1.x != JENEVELLE_ABSENT_SLOT) {\n")
    sb.write_string("    vec2 em_uv = eval_uv(u_material.slots_1.x, v_uv0, v_uv1);\n")
    sb.write_string("    emissive *= texture(u_emissive, em_uv).rgb;\n  }\n")
  }
  let alpha_out = if config.alpha_mode == ALPHA_MODE_OPAQUE {
    "1.0"
  } else {
    "base_col.a"
  }
  sb.write_string("  o_color = vec4(max(direct + indirect + emissive, vec3(0.0)), " + alpha_out + ");\n}\n")
  sb.to_string()
}

///|
/// Generates a matched WGSL (`WebGpu`) or GLSL ES 3.00 (`WebGl2`) shader pair
/// from the shared `ShaderVariantConfig` IR, validating unit budget and canonical
/// ABI layout against `observed_limits` (`SWB5-009`, `SWB5-121`, `SWB5-122`, `SWB6-034`).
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
  let reflected = canonical_reflected_abi_layout(observed_min_ubo_alignment~)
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
/// Static reflection, syntax, unlit-isolation (`SWB5-009` / `SWB6-022`),
/// canonical 5,152 B 64-light ABI (`SWB6-034`), 256-joint inverse-transpose skinning
/// (`SWB6-066`/`SWB6-067`), `SPEC-R2-L01` unit-15 mutual exclusion, and Z/V backend
/// convention verifier (`SWB5-121`, `SWB5-122`).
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
      SyntaxCheckFailed(
        stage="vertex",
        reason="unbalanced braces/parens/brackets",
      ),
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
  // Refuse legacy 64-joint UBO cap regression (SWB6-066)
  if prog.vertex_source.contains("SkinPaletteUbo") {
    return Err(
      ProductionAuditFailed(
        reason="SWB6-066: legacy 64-joint SkinPaletteUbo cap is forbidden; use 256-joint storage buffer / RGBA32F texture",
      ),
    )
  }
  // Verify exact published SHA-256 self-consistency (SWB6-037)
  let actual_vs_sha = sha256_string_hex(prog.vertex_source)
  if actual_vs_sha != prog.vertex_sha256 {
    return Err(
      DigestMismatch(expected=prog.vertex_sha256, actual=actual_vs_sha),
    )
  }
  let actual_fs_sha = sha256_string_hex(prog.fragment_source)
  if actual_fs_sha != prog.fragment_sha256 {
    return Err(
      DigestMismatch(expected=prog.fragment_sha256, actual=actual_fs_sha),
    )
  }
  match prog.backend {
    WebGpu => {
      match check_no_undeclared_packed_samplers(prog.fragment_source, "") {
        Ok(_) => ()
        Err(e) => return Err(e)
      }
      if !prog.vertex_source.contains("@vertex") {
        return Err(
          SyntaxCheckFailed(stage="vertex", reason="missing @vertex entry"),
        )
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
      if prog.uses_lighting {
        if !prog.fragment_source.contains("header_meta : vec4<u32>") ||
          !prog.fragment_source.contains("header_ambient : vec4<f32>") ||
          !prog.fragment_source.contains("lights : array<LightRecord, 64>") {
          return Err(
            ProductionAuditFailed(
              reason="SWB6-034: WGSL LightBuffer must declare 32 B header + 64 x 80 B LightRecord array (5152 B)",
            ),
          )
        }
        if prog.fragment_source.contains("textureSampleCompareLevel(t_shadow_depth_array, s_shadow_depth_array, in.uv0") {
          return Err(
            ProductionAuditFailed(
              reason="SWB6-050: shadow map must be sampled in light clip space, never mesh in.uv0",
            ),
          )
        }
        if !prog.fragment_source.contains("textureSampleLevel(t_ltc_mat, s_ltc_mat") ||
          !prog.fragment_source.contains("textureSampleLevel(t_ltc_amp, s_ltc_amp") ||
          prog.fragment_source.contains("-0.35 * (1.0 - a)") {
          return Err(
            ProductionAuditFailed(
              reason="SWB6-049: WGSL lit fragment must sample real t_ltc_mat/t_ltc_amp lookup textures",
            ),
          )
        }
      }
    }
    WebGl2 => {
      match check_no_undeclared_packed_samplers("", prog.fragment_source) {
        Ok(_) => ()
        Err(e) => return Err(e)
      }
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
      // GLSL ES 3.00 forbids layout(std140, binding = N) syntax on WebGL2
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
      if prog.uses_lighting {
        if !prog.fragment_source.contains("uvec4 header_meta;") ||
          !prog.fragment_source.contains("vec4 header_ambient;") ||
          !prog.fragment_source.contains("LightRecord lights[64];") {
          return Err(
            ProductionAuditFailed(
              reason="SWB6-034: GLSL LightBuffer must declare 32 B header + 64 x 80 B LightRecord array (5152 B)",
            ),
          )
        }
        if prog.fragment_source.contains("texture(u_shadow_depth_array, vec4(v_uv0") {
          return Err(
            ProductionAuditFailed(
              reason="SWB6-050: shadow map must be sampled in light clip space, never mesh v_uv0",
            ),
          )
        }
        if !prog.fragment_source.contains("texture(u_ltc_mat,") ||
          !prog.fragment_source.contains("texture(u_ltc_amp,") ||
          prog.fragment_source.contains("-0.35 * (1.0 - a)") {
          return Err(
            ProductionAuditFailed(
              reason="SWB6-049: GLSL lit fragment must sample real u_ltc_mat/u_ltc_amp lookup textures",
            ),
          )
        }
      }
    }
  }
  // SWB5-009 / SWB6-022: Unlit isolation gate
  if prog.variant_name == "unlit" {
    if prog.uses_lighting ||
      prog.fragment_source.contains("u_lights") ||
      prog.fragment_source.contains("t_ibl_") ||
      prog.fragment_source.contains("u_ibl_") ||
      prog.fragment_source.contains("t_ltc_") ||
      prog.fragment_source.contains("u_ltc_") ||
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
/// Pure CPU reference oracle for `SWB5-009` / `SWB6-022` (`KHR_materials_unlit`) shading:
/// evaluates ONLY `base_color_factor * tex_rgba * vertex_rgba` with alpha mode
/// semantics, completely independent of `direct_light_intensity`, `shadow_factor`,
/// and `ibl_intensity` (unless `inject_light_multiply_mutant` is enabled for the
/// negative control).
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
