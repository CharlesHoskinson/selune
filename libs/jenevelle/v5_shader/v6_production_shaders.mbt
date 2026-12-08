///|
/// Jenevelle v6 Production Multi-Pass Shader Emitter & SHA-256 Source Identity Registry
/// (`SWB6-020..027`, `SWB6-034`, `SWB6-037`, `SWB6-047..054`, `SWB6-066..069`).
///
/// Emits coherent dual WGSL (WebGPU) and GLSL ES 3.00 (WebGL2) shader programs across
/// all five 3D render passes (`ColorPbr`, `ShadowDepth`, `DepthNormalPrepass`,
/// `PlanarReflection`, `Velocity`) and all vertex deformation modes (`static`,
/// `instanced`, `skinned` up to `256` joints with inverse-transpose upper-3x3 normal/tangent
/// skinning, and `morphed` up to `32` pre-skinning targets), publishing FIPS 180-4
/// SHA-256 source digests for every program.

///|
#derive(Eq, Debug)
pub(all) enum RenderPassKind {
  ColorPbr
  ShadowDepth
  DepthNormalPrepass
  PlanarReflection
  Velocity
}

///|
#derive(Eq, Debug)
pub(all) struct DeformationConfig {
  skinned : Bool
  morphed : Bool
  instanced : Bool
  /// Negative-control fault hook (`SWB6-067`): multiply normal by raw skin_m instead of inverse-transpose
  inject_raw_skin_normal_mutant : Bool
  /// Negative-control fault hook (`SWB6-068`): skip pre-skinning morph target accumulation
  inject_ignore_morph_mutant : Bool
  /// Negative-control fault hook (`SWB6-025`/`SWB6-037`): substitute single-light diffuse scaffold
  inject_single_light_diffuse_mutant : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct ProductionShaderSpec {
  pass_kind : RenderPassKind
  variant_config : ShaderVariantConfig
  deformation : DeformationConfig
  enable_clip_plane : Bool
}

///|
/// Published SHA-256 Source Identity Registry entry (`SWB6-037`).
/// Contains exact dual WGSL and GLSL ES 3.00 sources plus FIPS 180-4 SHA-256 digests
/// and validated multi-stage (fragment + vertex + combined) unit budget summaries.
#derive(Eq, Debug)
pub(all) struct ShaderRegistryEntry {
  variant_key : String
  pass_kind : RenderPassKind
  glsl_vertex : String
  glsl_fragment : String
  glsl : String
  wgsl_vertex : String
  wgsl_fragment : String
  wgsl : String
  glsl_vertex_sha256 : String
  glsl_fragment_sha256 : String
  glsl_sha256 : String
  wgsl_vertex_sha256 : String
  wgsl_fragment_sha256 : String
  wgsl_sha256 : String
  wgpu_unit_budget : StageUnitBudgetSummary
  gl2_unit_budget : StageUnitBudgetSummary
}

///|
pub fn default_deformation_config(
  skinned? : Bool = false,
  morphed? : Bool = false,
  instanced? : Bool = false,
) -> DeformationConfig {
  {
    skinned,
    morphed,
    instanced,
    inject_raw_skin_normal_mutant: false,
    inject_ignore_morph_mutant: false,
    inject_single_light_diffuse_mutant: false,
  }
}

///|
pub fn production_shader_spec(
  pass_kind : RenderPassKind,
  variant_config : ShaderVariantConfig,
  deformation : DeformationConfig,
  enable_clip_plane? : Bool = false,
) -> ProductionShaderSpec {
  {
    pass_kind,
    variant_config,
    deformation,
    enable_clip_plane: enable_clip_plane ||
    (match pass_kind {
      PlanarReflection => true
      _ => false
    }),
  }
}

///|
fn pass_kind_tag(pass_kind : RenderPassKind) -> String {
  match pass_kind {
    ColorPbr => "color_pbr"
    ShadowDepth => "shadow_depth"
    DepthNormalPrepass => "depth_normal_prepass"
    PlanarReflection => "planar_reflection"
    Velocity => "velocity"
  }
}

///|
pub fn production_variant_key(spec : ProductionShaderSpec) -> String {
  let plan = canonical_fragment_variant_plan(spec.variant_config.kind)
  let sb = StringBuilder()
  sb.write_string("v6/")
  sb.write_string(pass_kind_tag(spec.pass_kind))
  sb.write_string("/")
  sb.write_string(plan.variant_name)
  sb.write_string("/alpha=")
  sb.write_string(spec.variant_config.alpha_mode.to_string())
  if spec.variant_config.double_sided {
    sb.write_string("+2sided")
  }
  if spec.deformation.skinned {
    sb.write_string("+skin256")
  }
  if spec.deformation.morphed {
    sb.write_string("+morph32")
  }
  if spec.deformation.instanced {
    sb.write_string("+inst")
  }
  if spec.enable_clip_plane {
    sb.write_string("+clip")
  }
  sb.to_string()
}

///|
fn pass_fragment_plan(spec : ProductionShaderSpec) -> FragmentVariantPlan {
  match spec.pass_kind {
    ColorPbr | PlanarReflection =>
      canonical_fragment_variant_plan(spec.variant_config.kind)
    ShadowDepth | Velocity =>
      if spec.variant_config.alpha_mode == ALPHA_MODE_MASK {
        canonical_fragment_variant_plan(Unlit)
      } else {
        {
          variant_name: pass_kind_tag(spec.pass_kind) + "_opaque",
          pass_domain: OpaqueOrMasked,
          logical_material_textures: 0,
          physical_material_units: 0,
          ibl_units: 0,
          shadow_units: 0,
          ssao_units: 0,
          opaque_snapshot_units: 0,
          bindings: [],
        }
      }
    DepthNormalPrepass => {
      let bindings : Array[FragmentUnitBinding] = [
        {
          unit_index: 0,
          sampler_index: 0,
          role: MaterialBaseColor,
          sampler_kind: Filtering,
          srgb_rgb_only: true,
        },
        {
          unit_index: 1,
          sampler_index: 1,
          role: MaterialMetallicRoughness,
          sampler_kind: Filtering,
          srgb_rgb_only: false,
        },
        {
          unit_index: 2,
          sampler_index: 2,
          role: MaterialNormal,
          sampler_kind: Filtering,
          srgb_rgb_only: false,
        },
      ]
      {
        variant_name: "depth_normal_prepass",
        pass_domain: OpaqueOrMasked,
        logical_material_textures: 3,
        physical_material_units: 3,
        ibl_units: 0,
        shadow_units: 0,
        ssao_units: 0,
        opaque_snapshot_units: 0,
        bindings,
      }
    }
  }
}

///|
fn emit_wgsl_morph_helper(sb : StringBuilder) -> Unit {
  sb.write_string("fn read_morph_weight(idx : u32) -> f32 {\n")
  sb.write_string("  let v = u_object.morph_weights[idx >> 2u];\n")
  sb.write_string("  let lane = idx & 3u;\n")
  sb.write_string("  if (lane == 0u) { return v.x; }\n")
  sb.write_string("  if (lane == 1u) { return v.y; }\n")
  sb.write_string("  if (lane == 2u) { return v.z; }\n")
  sb.write_string("  return v.w;\n}\n\n")
}

///|
fn emit_glsl_morph_helper(sb : StringBuilder) -> Unit {
  sb.write_string("float read_morph_weight(uint idx) {\n")
  sb.write_string("  vec4 v = u_object.morph_weights[idx >> 2u];\n")
  sb.write_string("  uint lane = idx & 3u;\n")
  sb.write_string("  if (lane == 0u) { return v.x; }\n")
  sb.write_string("  if (lane == 1u) { return v.y; }\n")
  sb.write_string("  if (lane == 2u) { return v.z; }\n")
  sb.write_string("  return v.w;\n}\n\n")
}

///|
fn emit_v6_wgsl_vertex(spec : ProductionShaderSpec) -> String {
  match (spec.pass_kind, spec.variant_config.kind) {
    (ColorPbr | PlanarReflection, PostOrSsaoPass) =>
      return generate_wgsl_vertex(spec.variant_config)
    _ => ()
  }
  let sb = StringBuilder()
  let def = spec.deformation
  let is_vel = match spec.pass_kind {
    Velocity => true
    _ => false
  }
  let is_shadow = match spec.pass_kind {
    ShadowDepth => true
    _ => false
  }
  let is_lit = match spec.pass_kind {
    ColorPbr | PlanarReflection => is_lit_variant(spec.variant_config.kind)
    _ => false
  }
  emit_wgsl_abi_structs(sb, is_lit, false)
  sb.write_string("@group(0) @binding(0) var<uniform> u_frame : FrameUbo;\n")
  sb.write_string("@group(2) @binding(0) var<uniform> u_object : ObjectUbo;\n")
  if def.skinned {
    sb.write_string("@group(2) @binding(1) var<storage, read> u_skin_joints : array<mat4x4<f32>>;\n")
    if is_vel {
      sb.write_string("@group(2) @binding(3) var<storage, read> u_prev_skin_joints : array<mat4x4<f32>>;\n")
    }
  }
  if def.morphed {
    sb.write_string("@group(2) @binding(2) var<storage, read> u_morph_deltas : array<vec4<f32>>;\n")
  }
  sb.write_string("\n")
  emit_wgsl_mat3_inverse_transpose(sb)
  if def.morphed {
    emit_wgsl_morph_helper(sb)
  }
  sb.write_string("struct VsIn {\n")
  sb.write_string("  @builtin(vertex_index) vertex_id : u32,\n")
  sb.write_string("  @location(0) pos : vec3<f32>,\n")
  sb.write_string("  @location(1) normal : vec3<f32>,\n")
  sb.write_string("  @location(2) tangent : vec4<f32>,\n")
  sb.write_string("  @location(3) uv0 : vec2<f32>,\n")
  sb.write_string("  @location(4) uv1 : vec2<f32>,\n")
  sb.write_string("  @location(5) color : vec4<f32>,\n")
  if def.skinned {
    sb.write_string("  @location(6) joints : vec4<u32>,\n")
    sb.write_string("  @location(7) weights : vec4<f32>,\n")
  }
  if def.instanced {
    sb.write_string("  @location(8) inst_col0 : vec4<f32>,\n")
    sb.write_string("  @location(9) inst_col1 : vec4<f32>,\n")
    sb.write_string("  @location(10) inst_col2 : vec4<f32>,\n")
    sb.write_string("  @location(11) inst_col3 : vec4<f32>,\n")
    sb.write_string("  @location(12) inst_color : vec4<f32>,\n")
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
  if is_vel {
    sb.write_string("  @location(7) curr_clip : vec4<f32>,\n")
    sb.write_string("  @location(8) prev_clip : vec4<f32>,\n")
  }
  sb.write_string("};\n\n")
  sb.write_string("@vertex\nfn vs_main(in : VsIn) -> VsOut {\n")
  sb.write_string("  var morphed_pos = in.pos;\n")
  sb.write_string("  var morphed_nrm = in.normal;\n")
  sb.write_string("  var morphed_tan = in.tangent.xyz;\n")
  if def.morphed {
    if def.inject_ignore_morph_mutant {
      sb.write_string("  // MUTANT_IGNORE_MORPH_TARGETS\n")
    } else {
      // SWB6-068: pre-skinning GPU morph target accumulation (0..31 targets)
      sb.write_string("  // JENEVELLE_PRE_SKINNING_MORPH_32\n")
      sb.write_string("  let target_count = min(u_object.deform_params.y, JENEVELLE_MAX_MORPH_TARGETS);\n")
      sb.write_string("  let v_stride = max(u_object.deform_params.w, 1u);\n")
      sb.write_string("  for (var mt : u32 = 0u; mt < target_count; mt = mt + 1u) {\n")
      sb.write_string("    let w = read_morph_weight(mt);\n")
      sb.write_string("    if (abs(w) > 1e-6) {\n")
      sb.write_string("      let base_idx = (mt * v_stride + in.vertex_id) * 3u;\n")
      sb.write_string("      morphed_pos = morphed_pos + u_morph_deltas[base_idx].xyz * w;\n")
      sb.write_string("      morphed_nrm = morphed_nrm + u_morph_deltas[base_idx + 1u].xyz * w;\n")
      sb.write_string("      morphed_tan = morphed_tan + u_morph_deltas[base_idx + 2u].xyz * w;\n    }\n  }\n")
    }
  }
  sb.write_string("  var local_pos = vec4<f32>(morphed_pos, 1.0);\n")
  sb.write_string("  var prev_local_pos = vec4<f32>(morphed_pos, 1.0);\n")
  sb.write_string("  var local_nrm = morphed_nrm;\n")
  sb.write_string("  var local_tan = morphed_tan;\n")
  if def.skinned {
    sb.write_string("  // JENEVELLE_SKIN_PALETTE_256\n")
    sb.write_string("  let j0 = min(in.joints.x, JENEVELLE_MAX_JOINTS - 1u);\n")
    sb.write_string("  let j1 = min(in.joints.y, JENEVELLE_MAX_JOINTS - 1u);\n")
    sb.write_string("  let j2 = min(in.joints.z, JENEVELLE_MAX_JOINTS - 1u);\n")
    sb.write_string("  let j3 = min(in.joints.w, JENEVELLE_MAX_JOINTS - 1u);\n")
    sb.write_string("  let skin_m = u_skin_joints[j0] * in.weights.x +\n")
    sb.write_string("    u_skin_joints[j1] * in.weights.y +\n")
    sb.write_string("    u_skin_joints[j2] * in.weights.z +\n")
    sb.write_string("    u_skin_joints[j3] * in.weights.w;\n")
    sb.write_string("  local_pos = skin_m * local_pos;\n")
    if def.inject_raw_skin_normal_mutant {
      sb.write_string("  // MUTANT_RAW_SKIN_NORMAL\n")
      sb.write_string("  local_nrm = (skin_m * vec4<f32>(local_nrm, 0.0)).xyz;\n")
      sb.write_string("  local_tan = (skin_m * vec4<f32>(local_tan, 0.0)).xyz;\n")
    } else {
      sb.write_string("  let skin_3x3 = mat3x3<f32>(skin_m[0].xyz, skin_m[1].xyz, skin_m[2].xyz);\n")
      sb.write_string("  let skin_nrm_mat = mat3_inverse_transpose(skin_3x3);\n")
      sb.write_string("  local_nrm = skin_nrm_mat * local_nrm;\n")
      sb.write_string("  local_tan = skin_nrm_mat * local_tan;\n")
    }
    if is_vel {
      sb.write_string("  let prev_skin_m = u_prev_skin_joints[j0] * in.weights.x +\n")
      sb.write_string("    u_prev_skin_joints[j1] * in.weights.y +\n")
      sb.write_string("    u_prev_skin_joints[j2] * in.weights.z +\n")
      sb.write_string("    u_prev_skin_joints[j3] * in.weights.w;\n")
      sb.write_string("  prev_local_pos = prev_skin_m * prev_local_pos;\n")
    }
  }
  if def.instanced {
    sb.write_string("  // JENEVELLE_PER_INSTANCE_TRANSFORM_AND_COLOR\n")
    sb.write_string("  let inst_m = mat4x4<f32>(in.inst_col0, in.inst_col1, in.inst_col2, in.inst_col3);\n")
    sb.write_string("  let model_m = u_object.model * inst_m;\n")
    sb.write_string("  let prev_model_m = u_object.prev_model * inst_m;\n")
    sb.write_string("  let model_3x3 = mat3x3<f32>(model_m[0].xyz, model_m[1].xyz, model_m[2].xyz);\n")
    sb.write_string("  let nrm_m = mat3_inverse_transpose(model_3x3);\n")
    sb.write_string("  let v_col = in.color * in.inst_color;\n")
  } else {
    sb.write_string("  let model_m = u_object.model;\n")
    sb.write_string("  let prev_model_m = u_object.prev_model;\n")
    sb.write_string("  let nrm_m = mat3x3<f32>(u_object.normal_mat[0].xyz, u_object.normal_mat[1].xyz, u_object.normal_mat[2].xyz);\n")
    sb.write_string("  let v_col = in.color;\n")
  }
  sb.write_string("  let world_p = model_m * local_pos;\n")
  sb.write_string("  // WEBGPU_CLIP_Z_ZERO_TO_ONE\n")
  sb.write_string("  let clip = u_frame.view_proj * world_p;\n")
  sb.write_string("  var out : VsOut;\n")
  sb.write_string("  out.clip_pos = clip;\n")
  sb.write_string("  out.world_pos = world_p.xyz;\n")
  sb.write_string("  let wn = nrm_m * local_nrm;\n")
  sb.write_string("  out.world_normal = select(vec3<f32>(0.0, 1.0, 0.0), normalize(wn), dot(wn, wn) > 1e-10);\n")
  sb.write_string("  let wt = nrm_m * local_tan;\n")
  sb.write_string("  out.world_tangent = vec4<f32>(select(vec3<f32>(1.0, 0.0, 0.0), normalize(wt), dot(wt, wt) > 1e-10), in.tangent.w);\n")
  sb.write_string("  out.uv0 = in.uv0;\n")
  sb.write_string("  out.uv1 = in.uv1;\n")
  sb.write_string("  out.color = v_col;\n")
  sb.write_string("  out.view_depth = clip.w;\n")
  if is_vel {
    sb.write_string("  out.curr_clip = clip;\n")
    sb.write_string("  out.prev_clip = u_frame.prev_view_proj * (prev_model_m * prev_local_pos);\n")
  }
  if is_shadow {
    sb.write_string("  // SHADOW_DEPTH_COHERENT_DEFORMATION_PASS\n")
  }
  sb.write_string("  return out;\n}\n")
  sb.to_string()
}

///|
fn emit_v6_glsl_vertex(spec : ProductionShaderSpec) -> String {
  match (spec.pass_kind, spec.variant_config.kind) {
    (ColorPbr | PlanarReflection, PostOrSsaoPass) =>
      return generate_glsl_vertex(spec.variant_config)
    _ => ()
  }
  let sb = StringBuilder()
  let def = spec.deformation
  let is_vel = match spec.pass_kind {
    Velocity => true
    _ => false
  }
  let is_shadow = match spec.pass_kind {
    ShadowDepth => true
    _ => false
  }
  let is_lit = match spec.pass_kind {
    ColorPbr | PlanarReflection => is_lit_variant(spec.variant_config.kind)
    _ => false
  }
  emit_glsl_abi_blocks(sb, is_lit, false)
  sb.write_string("// @glsl_ubo_point 6\n")
  sb.write_string("layout(std140) uniform ObjectUbo {\n")
  sb.write_string("  mat4 model;\n")
  sb.write_string("  mat4 normal_mat;\n")
  sb.write_string("  mat4 prev_model;\n")
  sb.write_string("  uvec4 deform_params;\n")
  sb.write_string("  vec4 morph_weights[8];\n")
  sb.write_string("} u_object;\n\n")
  if def.skinned {
    sb.write_string("// @glsl_vertex_unit 0\n")
    sb.write_string("uniform sampler2D u_skin_joint_tex;\n")
    if is_vel {
      sb.write_string("// @glsl_vertex_unit 2\n")
      sb.write_string("uniform sampler2D u_prev_skin_joint_tex;\n")
    }
    sb.write_string("\n")
    emit_glsl_fetch_joint_mat(sb, "u_skin_joint_tex", "fetch_skin_joint")
    if is_vel {
      emit_glsl_fetch_joint_mat(
        sb,
        "u_prev_skin_joint_tex",
        "fetch_prev_skin_joint",
      )
    }
  }
  if def.morphed {
    sb.write_string("// @glsl_vertex_unit 1\n")
    sb.write_string("uniform sampler2D u_morph_delta_tex;\n\n")
    emit_glsl_morph_helper(sb)
  }
  emit_glsl_mat3_inverse_transpose(sb)
  sb.write_string("layout(location = 0) in vec3 a_pos;\n")
  sb.write_string("layout(location = 1) in vec3 a_normal;\n")
  sb.write_string("layout(location = 2) in vec4 a_tangent;\n")
  sb.write_string("layout(location = 3) in vec2 a_uv0;\n")
  sb.write_string("layout(location = 4) in vec2 a_uv1;\n")
  sb.write_string("layout(location = 5) in vec4 a_color;\n")
  if def.skinned {
    sb.write_string("layout(location = 6) in uvec4 a_joints;\n")
    sb.write_string("layout(location = 7) in vec4 a_weights;\n")
  }
  if def.instanced {
    sb.write_string("layout(location = 8) in vec4 a_inst_col0;\n")
    sb.write_string("layout(location = 9) in vec4 a_inst_col1;\n")
    sb.write_string("layout(location = 10) in vec4 a_inst_col2;\n")
    sb.write_string("layout(location = 11) in vec4 a_inst_col3;\n")
    sb.write_string("layout(location = 12) in vec4 a_inst_color;\n")
  }
  sb.write_string("out vec3 v_world_pos;\n")
  sb.write_string("out vec3 v_world_normal;\n")
  sb.write_string("out vec4 v_world_tangent;\n")
  sb.write_string("out vec2 v_uv0;\n")
  sb.write_string("out vec2 v_uv1;\n")
  sb.write_string("out vec4 v_color;\n")
  sb.write_string("out float v_view_depth;\n")
  if is_vel {
    sb.write_string("out vec4 v_curr_clip;\n")
    sb.write_string("out vec4 v_prev_clip;\n")
  }
  sb.write_string("\nvoid main() {\n")
  sb.write_string("  vec3 morphed_pos = a_pos;\n")
  sb.write_string("  vec3 morphed_nrm = a_normal;\n")
  sb.write_string("  vec3 morphed_tan = a_tangent.xyz;\n")
  if def.morphed {
    if def.inject_ignore_morph_mutant {
      sb.write_string("  // MUTANT_IGNORE_MORPH_TARGETS\n")
    } else {
      sb.write_string("  // JENEVELLE_PRE_SKINNING_MORPH_32\n")
      sb.write_string("  uint target_count = min(u_object.deform_params.y, JENEVELLE_MAX_MORPH_TARGETS);\n")
      sb.write_string("  int vid = gl_VertexID;\n")
      sb.write_string("  for (uint mt = 0u; mt < target_count; mt++) {\n")
      sb.write_string("    float w = read_morph_weight(mt);\n")
      sb.write_string("    if (abs(w) > 1e-6) {\n")
      sb.write_string("      int row = int(mt) * 3;\n")
      sb.write_string("      morphed_pos += texelFetch(u_morph_delta_tex, ivec2(vid, row), 0).xyz * w;\n")
      sb.write_string("      morphed_nrm += texelFetch(u_morph_delta_tex, ivec2(vid, row + 1), 0).xyz * w;\n")
      sb.write_string("      morphed_tan += texelFetch(u_morph_delta_tex, ivec2(vid, row + 2), 0).xyz * w;\n    }\n  }\n")
    }
  }
  sb.write_string("  vec4 local_pos = vec4(morphed_pos, 1.0);\n")
  sb.write_string("  vec4 prev_local_pos = vec4(morphed_pos, 1.0);\n")
  sb.write_string("  vec3 local_nrm = morphed_nrm;\n")
  sb.write_string("  vec3 local_tan = morphed_tan;\n")
  if def.skinned {
    sb.write_string("  // JENEVELLE_SKIN_PALETTE_256\n")
    sb.write_string("  mat4 skin_m = fetch_skin_joint(a_joints.x) * a_weights.x +\n")
    sb.write_string("    fetch_skin_joint(a_joints.y) * a_weights.y +\n")
    sb.write_string("    fetch_skin_joint(a_joints.z) * a_weights.z +\n")
    sb.write_string("    fetch_skin_joint(a_joints.w) * a_weights.w;\n")
    sb.write_string("  local_pos = skin_m * local_pos;\n")
    if def.inject_raw_skin_normal_mutant {
      sb.write_string("  // MUTANT_RAW_SKIN_NORMAL\n")
      sb.write_string("  local_nrm = (skin_m * vec4(local_nrm, 0.0)).xyz;\n")
      sb.write_string("  local_tan = (skin_m * vec4(local_tan, 0.0)).xyz;\n")
    } else {
      sb.write_string("  mat3 skin_nrm_mat = mat3_inverse_transpose(mat3(skin_m));\n")
      sb.write_string("  local_nrm = skin_nrm_mat * local_nrm;\n")
      sb.write_string("  local_tan = skin_nrm_mat * local_tan;\n")
    }
    if is_vel {
      sb.write_string("  mat4 prev_skin_m = fetch_prev_skin_joint(a_joints.x) * a_weights.x +\n")
      sb.write_string("    fetch_prev_skin_joint(a_joints.y) * a_weights.y +\n")
      sb.write_string("    fetch_prev_skin_joint(a_joints.z) * a_weights.z +\n")
      sb.write_string("    fetch_prev_skin_joint(a_joints.w) * a_weights.w;\n")
      sb.write_string("  prev_local_pos = prev_skin_m * prev_local_pos;\n")
    }
  }
  if def.instanced {
    sb.write_string("  // JENEVELLE_PER_INSTANCE_TRANSFORM_AND_COLOR\n")
    sb.write_string("  mat4 inst_m = mat4(a_inst_col0, a_inst_col1, a_inst_col2, a_inst_col3);\n")
    sb.write_string("  mat4 model_m = u_object.model * inst_m;\n")
    sb.write_string("  mat4 prev_model_m = u_object.prev_model * inst_m;\n")
    sb.write_string("  mat3 nrm_m = mat3_inverse_transpose(mat3(model_m));\n")
    sb.write_string("  vec4 v_col = a_color * a_inst_color;\n")
  } else {
    sb.write_string("  mat4 model_m = u_object.model;\n")
    sb.write_string("  mat4 prev_model_m = u_object.prev_model;\n")
    sb.write_string("  mat3 nrm_m = mat3(u_object.normal_mat);\n")
    sb.write_string("  vec4 v_col = a_color;\n")
  }
  sb.write_string("  vec4 world_p = model_m * local_pos;\n")
  sb.write_string("  // WEBGL2_CLIP_Z_MINUS_ONE_TO_ONE\n")
  sb.write_string("  vec4 clip = u_frame.view_proj * world_p;\n")
  sb.write_string("  gl_Position = clip;\n")
  sb.write_string("  v_world_pos = world_p.xyz;\n")
  sb.write_string("  vec3 wn = nrm_m * local_nrm;\n")
  sb.write_string("  v_world_normal = dot(wn, wn) > 1e-10 ? normalize(wn) : vec3(0.0, 1.0, 0.0);\n")
  sb.write_string("  vec3 wt = nrm_m * local_tan;\n")
  sb.write_string("  v_world_tangent = vec4(dot(wt, wt) > 1e-10 ? normalize(wt) : vec3(1.0, 0.0, 0.0), a_tangent.w);\n")
  sb.write_string("  v_uv0 = a_uv0;\n")
  sb.write_string("  v_uv1 = a_uv1;\n")
  sb.write_string("  v_color = v_col;\n")
  sb.write_string("  v_view_depth = clip.w;\n")
  if is_vel {
    sb.write_string("  v_curr_clip = clip;\n")
    sb.write_string("  v_prev_clip = u_frame.prev_view_proj * (prev_model_m * prev_local_pos);\n")
  }
  if is_shadow {
    sb.write_string("  // SHADOW_DEPTH_COHERENT_DEFORMATION_PASS\n")
  }
  sb.write_string("}\n")
  sb.to_string()
}

///|
fn emit_v6_wgsl_fragment(
  spec : ProductionShaderSpec,
  frag_plan : FragmentVariantPlan,
) -> String {
  match spec.pass_kind {
    ColorPbr | PlanarReflection => {
      if spec.deformation.inject_single_light_diffuse_mutant {
        let sb = StringBuilder()
        emit_wgsl_abi_structs(sb, true, false)
        sb.write_string("// MUTANT_SINGLE_LIGHT_DIFFUSE_SCAFFOLD\n")
        sb.write_string("@group(0) @binding(1) var<uniform> u_lights : LightBuffer;\n")
        sb.write_string("@group(1) @binding(0) var<uniform> u_material : MaterialUbo;\n")
        sb.write_string("@group(1) @binding(1) var<uniform> u_uv_table : UvTableUbo;\n")
        sb.write_string("@fragment\nfn fs_main(@location(1) world_normal : vec3<f32>) -> @location(0) vec4<f32> {\n")
        sb.write_string("  let l0 = u_lights.lights[0];\n")
        sb.write_string("  let ndotl = max(dot(normalize(world_normal), normalize(-l0.direction_outer_cos.xyz)), 0.0);\n")
        sb.write_string("  return vec4<f32>(u_material.base_color_factor.rgb * ndotl, 1.0);\n}\n")
        return sb.to_string()
      }
      generate_wgsl_fragment(spec.variant_config, frag_plan)
    }
    ShadowDepth => {
      let sb = StringBuilder()
      emit_wgsl_abi_structs(sb, false, false)
      sb.write_string("@group(1) @binding(0) var<uniform> u_material : MaterialUbo;\n")
      sb.write_string("@group(1) @binding(1) var<uniform> u_uv_table : UvTableUbo;\n")
      if spec.variant_config.alpha_mode == ALPHA_MODE_MASK {
        sb.write_string("@group(1) @binding(2) var t_base_color : texture_2d<f32>;\n")
        sb.write_string("@group(1) @binding(3) var s_base_color : sampler;\n")
        sb.write_string("\nfn eval_uv(slot : u32, uv0 : vec2<f32>, uv1 : vec2<f32>) -> vec2<f32> {\n")
        sb.write_string("  if (slot == JENEVELLE_ABSENT_SLOT || slot >= JENEVELLE_UV_MAX_ENTRIES) { return uv0; }\n")
        sb.write_string("  let e = u_uv_table.entries[slot];\n")
        sb.write_string("  let base_uv = select(uv0, uv1, e.resource_meta.x != 0u);\n")
        sb.write_string("  return vec2<f32>(dot(e.affine_row0.xy, base_uv) + e.affine_row0.z, dot(e.affine_row1.xy, base_uv) + e.affine_row1.z);\n}\n")
      }
      sb.write_string("\n@fragment\nfn fs_main(@location(3) uv0 : vec2<f32>, @location(4) uv1 : vec2<f32>, @location(5) color : vec4<f32>) {\n")
      sb.write_string("  // JENEVELLE_V6_SHADOW_DEPTH_FRAGMENT\n")
      if spec.variant_config.alpha_mode == ALPHA_MODE_MASK {
        sb.write_string("  var a = u_material.base_color_factor.a * color.a;\n")
        sb.write_string("  if (u_material.slots_0.x != JENEVELLE_ABSENT_SLOT) {\n")
        sb.write_string("    a = a * textureSample(t_base_color, s_base_color, eval_uv(u_material.slots_0.x, uv0, uv1)).a;\n  }\n")
        sb.write_string("  if (a < u_material.alpha_ior_trans_thick.x) { discard; }\n")
      }
      sb.write_string("}\n")
      sb.to_string()
    }
    DepthNormalPrepass => {
      let sb = StringBuilder()
      emit_wgsl_abi_structs(sb, false, false)
      sb.write_string("@group(0) @binding(0) var<uniform> u_frame : FrameUbo;\n")
      sb.write_string("@group(1) @binding(0) var<uniform> u_material : MaterialUbo;\n")
      sb.write_string("@group(1) @binding(1) var<uniform> u_uv_table : UvTableUbo;\n")
      sb.write_string("@group(1) @binding(2) var t_base_color : texture_2d<f32>;\n")
      sb.write_string("@group(1) @binding(3) var s_base_color : sampler;\n")
      sb.write_string("@group(1) @binding(4) var t_mr : texture_2d<f32>;\n")
      sb.write_string("@group(1) @binding(5) var s_mr : sampler;\n")
      sb.write_string("@group(1) @binding(6) var t_normal : texture_2d<f32>;\n")
      sb.write_string("@group(1) @binding(7) var s_normal : sampler;\n\n")
      sb.write_string("fn eval_uv(slot : u32, uv0 : vec2<f32>, uv1 : vec2<f32>) -> vec2<f32> {\n")
      sb.write_string("  if (slot == JENEVELLE_ABSENT_SLOT || slot >= JENEVELLE_UV_MAX_ENTRIES) { return uv0; }\n")
      sb.write_string("  let e = u_uv_table.entries[slot];\n")
      sb.write_string("  let base_uv = select(uv0, uv1, e.resource_meta.x != 0u);\n")
      sb.write_string("  return vec2<f32>(dot(e.affine_row0.xy, base_uv) + e.affine_row0.z, dot(e.affine_row1.xy, base_uv) + e.affine_row1.z);\n}\n\n")
      sb.write_string("@fragment\nfn fs_main(@builtin(front_facing) front_facing : bool, @location(0) world_pos : vec3<f32>, @location(1) world_normal : vec3<f32>, @location(2) world_tangent : vec4<f32>, @location(3) uv0 : vec2<f32>, @location(4) uv1 : vec2<f32>, @location(5) color : vec4<f32>) -> @location(0) vec4<f32> {\n")
      sb.write_string("  // JENEVELLE_V6_DEPTH_NORMAL_PREPASS\n")
      if spec.variant_config.alpha_mode == ALPHA_MODE_MASK {
        sb.write_string("  var a = u_material.base_color_factor.a * color.a;\n")
        sb.write_string("  if (u_material.slots_0.x != JENEVELLE_ABSENT_SLOT) {\n")
        sb.write_string("    a = a * textureSample(t_base_color, s_base_color, eval_uv(u_material.slots_0.x, uv0, uv1)).a;\n  }\n")
        sb.write_string("  if (a < u_material.alpha_ior_trans_thick.x) { discard; }\n")
      }
      sb.write_string("  var n = normalize(world_normal);\n")
      if spec.variant_config.double_sided {
        sb.write_string("  if (!front_facing) { n = -n; }\n")
      }
      sb.write_string("  if (u_material.slots_0.z != JENEVELLE_ABSENT_SLOT) {\n")
      sb.write_string("    let nuv = eval_uv(u_material.slots_0.z, uv0, uv1);\n")
      sb.write_string("    var mn = textureSample(t_normal, s_normal, nuv).xyz * 2.0 - vec3<f32>(1.0);\n")
      sb.write_string("    mn = vec3<f32>(mn.x * u_material.pbr_params.z, mn.y * u_material.pbr_params.z, mn.z);\n")
      sb.write_string("    let t_o = normalize(world_tangent.xyz - n * dot(n, world_tangent.xyz));\n")
      sb.write_string("    let b_o = cross(n, t_o) * select(-1.0, 1.0, world_tangent.w >= 0.0);\n")
      sb.write_string("    n = normalize(mat3x3<f32>(t_o, b_o, n) * mn);\n  }\n")
      sb.write_string("  var r = clamp(u_material.pbr_params.y, 0.045, 1.0);\n")
      sb.write_string("  if (u_material.slots_0.y != JENEVELLE_ABSENT_SLOT) {\n")
      sb.write_string("    r = clamp(r * textureSample(t_mr, s_mr, eval_uv(u_material.slots_0.y, uv0, uv1)).g, 0.045, 1.0);\n  }\n")
      sb.write_string("  return vec4<f32>(n * 0.5 + vec3<f32>(0.5), r);\n}\n")
      sb.to_string()
    }
    Velocity => {
      let sb = StringBuilder()
      emit_wgsl_abi_structs(sb, false, false)
      sb.write_string("@group(1) @binding(0) var<uniform> u_material : MaterialUbo;\n")
      sb.write_string("@group(1) @binding(1) var<uniform> u_uv_table : UvTableUbo;\n")
      if spec.variant_config.alpha_mode == ALPHA_MODE_MASK {
        sb.write_string("@group(1) @binding(2) var t_base_color : texture_2d<f32>;\n")
        sb.write_string("@group(1) @binding(3) var s_base_color : sampler;\n")
        sb.write_string("\nfn eval_uv(slot : u32, uv0 : vec2<f32>, uv1 : vec2<f32>) -> vec2<f32> {\n")
        sb.write_string("  if (slot == JENEVELLE_ABSENT_SLOT || slot >= JENEVELLE_UV_MAX_ENTRIES) { return uv0; }\n")
        sb.write_string("  let e = u_uv_table.entries[slot];\n")
        sb.write_string("  let base_uv = select(uv0, uv1, e.resource_meta.x != 0u);\n")
        sb.write_string("  return vec2<f32>(dot(e.affine_row0.xy, base_uv) + e.affine_row0.z, dot(e.affine_row1.xy, base_uv) + e.affine_row1.z);\n}\n")
      }
      sb.write_string("\n@fragment\nfn fs_main(@location(3) uv0 : vec2<f32>, @location(4) uv1 : vec2<f32>, @location(5) color : vec4<f32>, @location(7) curr_clip : vec4<f32>, @location(8) prev_clip : vec4<f32>) -> @location(0) vec4<f32> {\n")
      sb.write_string("  // JENEVELLE_V6_VELOCITY_PASS\n")
      if spec.variant_config.alpha_mode == ALPHA_MODE_MASK {
        sb.write_string("  var a = u_material.base_color_factor.a * color.a;\n")
        sb.write_string("  if (u_material.slots_0.x != JENEVELLE_ABSENT_SLOT) {\n")
        sb.write_string("    a = a * textureSample(t_base_color, s_base_color, eval_uv(u_material.slots_0.x, uv0, uv1)).a;\n  }\n")
        sb.write_string("  if (a < u_material.alpha_ior_trans_thick.x) { discard; }\n")
      }
      sb.write_string("  let curr_ndc = curr_clip.xy / max(abs(curr_clip.w), 1e-6);\n")
      sb.write_string("  let prev_ndc = prev_clip.xy / max(abs(prev_clip.w), 1e-6);\n")
      sb.write_string("  let vel = (curr_ndc - prev_ndc) * 0.5;\n")
      sb.write_string("  return vec4<f32>(vel, 0.0, 1.0);\n}\n")
      sb.to_string()
    }
  }
}

///|
fn emit_v6_glsl_fragment(
  spec : ProductionShaderSpec,
  frag_plan : FragmentVariantPlan,
) -> String {
  match spec.pass_kind {
    ColorPbr | PlanarReflection => {
      if spec.deformation.inject_single_light_diffuse_mutant {
        let sb = StringBuilder()
        emit_glsl_abi_blocks(sb, true, false)
        sb.write_string("// MUTANT_SINGLE_LIGHT_DIFFUSE_SCAFFOLD\n")
        sb.write_string("in vec3 v_world_normal;\n")
        sb.write_string("layout(location = 0) out vec4 o_color;\n")
        sb.write_string("void main() {\n")
        sb.write_string("  LightRecord l0 = u_lights.lights[0];\n")
        sb.write_string("  float ndotl = max(dot(normalize(v_world_normal), normalize(-l0.direction_outer_cos.xyz)), 0.0);\n")
        sb.write_string("  o_color = vec4(u_material.base_color_factor.rgb * ndotl, 1.0);\n}\n")
        return sb.to_string()
      }
      generate_glsl_fragment(spec.variant_config, frag_plan)
    }
    ShadowDepth => {
      let sb = StringBuilder()
      emit_glsl_abi_blocks(sb, false, false)
      if spec.variant_config.alpha_mode == ALPHA_MODE_MASK {
        sb.write_string("// @glsl_unit 0\nuniform sampler2D u_base_color;\n")
        sb.write_string("vec2 eval_uv(uint slot, vec2 uv0, vec2 uv1) {\n")
        sb.write_string("  if (slot == JENEVELLE_ABSENT_SLOT || slot >= JENEVELLE_UV_MAX_ENTRIES) { return uv0; }\n")
        sb.write_string("  UvTableEntry e = u_uv_table.entries[slot];\n")
        sb.write_string("  vec2 base_uv = (e.resource_meta.x != 0u) ? uv1 : uv0;\n")
        sb.write_string("  return vec2(dot(e.affine_row0.xy, base_uv) + e.affine_row0.z, dot(e.affine_row1.xy, base_uv) + e.affine_row1.z);\n}\n")
      }
      sb.write_string("in vec2 v_uv0;\nin vec2 v_uv1;\nin vec4 v_color;\n")
      sb.write_string("void main() {\n")
      sb.write_string("  // JENEVELLE_V6_SHADOW_DEPTH_FRAGMENT\n")
      if spec.variant_config.alpha_mode == ALPHA_MODE_MASK {
        sb.write_string("  float a = u_material.base_color_factor.a * v_color.a;\n")
        sb.write_string("  if (u_material.slots_0.x != JENEVELLE_ABSENT_SLOT) {\n")
        sb.write_string("    a *= texture(u_base_color, eval_uv(u_material.slots_0.x, v_uv0, v_uv1)).a;\n  }\n")
        sb.write_string("  if (a < u_material.alpha_ior_trans_thick.x) { discard; }\n")
      }
      sb.write_string("}\n")
      sb.to_string()
    }
    DepthNormalPrepass => {
      let sb = StringBuilder()
      emit_glsl_abi_blocks(sb, false, false)
      sb.write_string("// @glsl_unit 0\nuniform sampler2D u_base_color;\n")
      sb.write_string("// @glsl_unit 1\nuniform sampler2D u_mr;\n")
      sb.write_string("// @glsl_unit 2\nuniform sampler2D u_normal;\n\n")
      sb.write_string("vec2 eval_uv(uint slot, vec2 uv0, vec2 uv1) {\n")
      sb.write_string("  if (slot == JENEVELLE_ABSENT_SLOT || slot >= JENEVELLE_UV_MAX_ENTRIES) { return uv0; }\n")
      sb.write_string("  UvTableEntry e = u_uv_table.entries[slot];\n")
      sb.write_string("  vec2 base_uv = (e.resource_meta.x != 0u) ? uv1 : uv0;\n")
      sb.write_string("  return vec2(dot(e.affine_row0.xy, base_uv) + e.affine_row0.z, dot(e.affine_row1.xy, base_uv) + e.affine_row1.z);\n}\n\n")
      sb.write_string("in vec3 v_world_pos;\nin vec3 v_world_normal;\nin vec4 v_world_tangent;\nin vec2 v_uv0;\nin vec2 v_uv1;\nin vec4 v_color;\n")
      sb.write_string("layout(location = 0) out vec4 o_normal_rough;\n\n")
      sb.write_string("void main() {\n")
      sb.write_string("  // JENEVELLE_V6_DEPTH_NORMAL_PREPASS\n")
      if spec.variant_config.alpha_mode == ALPHA_MODE_MASK {
        sb.write_string("  float a = u_material.base_color_factor.a * v_color.a;\n")
        sb.write_string("  if (u_material.slots_0.x != JENEVELLE_ABSENT_SLOT) {\n")
        sb.write_string("    a *= texture(u_base_color, eval_uv(u_material.slots_0.x, v_uv0, v_uv1)).a;\n  }\n")
        sb.write_string("  if (a < u_material.alpha_ior_trans_thick.x) { discard; }\n")
      }
      sb.write_string("  vec3 n = normalize(v_world_normal);\n")
      if spec.variant_config.double_sided {
        sb.write_string("  if (!gl_FrontFacing) { n = -n; }\n")
      }
      sb.write_string("  if (u_material.slots_0.z != JENEVELLE_ABSENT_SLOT) {\n")
      sb.write_string("    vec2 nuv = eval_uv(u_material.slots_0.z, v_uv0, v_uv1);\n")
      sb.write_string("    vec3 mn = texture(u_normal, nuv).xyz * 2.0 - vec3(1.0);\n")
      sb.write_string("    mn.xy *= u_material.pbr_params.z;\n")
      sb.write_string("    vec3 t_o = normalize(v_world_tangent.xyz - n * dot(n, v_world_tangent.xyz));\n")
      sb.write_string("    vec3 b_o = cross(n, t_o) * (v_world_tangent.w >= 0.0 ? 1.0 : -1.0);\n")
      sb.write_string("    n = normalize(mat3(t_o, b_o, n) * mn);\n  }\n")
      sb.write_string("  float r = clamp(u_material.pbr_params.y, 0.045, 1.0);\n")
      sb.write_string("  if (u_material.slots_0.y != JENEVELLE_ABSENT_SLOT) {\n")
      sb.write_string("    r = clamp(r * texture(u_mr, eval_uv(u_material.slots_0.y, v_uv0, v_uv1)).g, 0.045, 1.0);\n  }\n")
      sb.write_string("  o_normal_rough = vec4(n * 0.5 + vec3(0.5), r);\n}\n")
      sb.to_string()
    }
    Velocity => {
      let sb = StringBuilder()
      emit_glsl_abi_blocks(sb, false, false)
      if spec.variant_config.alpha_mode == ALPHA_MODE_MASK {
        sb.write_string("// @glsl_unit 0\nuniform sampler2D u_base_color;\n")
        sb.write_string("vec2 eval_uv(uint slot, vec2 uv0, vec2 uv1) {\n")
        sb.write_string("  if (slot == JENEVELLE_ABSENT_SLOT || slot >= JENEVELLE_UV_MAX_ENTRIES) { return uv0; }\n")
        sb.write_string("  UvTableEntry e = u_uv_table.entries[slot];\n")
        sb.write_string("  vec2 base_uv = (e.resource_meta.x != 0u) ? uv1 : uv0;\n")
        sb.write_string("  return vec2(dot(e.affine_row0.xy, base_uv) + e.affine_row0.z, dot(e.affine_row1.xy, base_uv) + e.affine_row1.z);\n}\n")
      }
      sb.write_string("in vec2 v_uv0;\nin vec2 v_uv1;\nin vec4 v_color;\nin vec4 v_curr_clip;\nin vec4 v_prev_clip;\n")
      sb.write_string("layout(location = 0) out vec4 o_velocity;\n\n")
      sb.write_string("void main() {\n")
      sb.write_string("  // JENEVELLE_V6_VELOCITY_PASS\n")
      if spec.variant_config.alpha_mode == ALPHA_MODE_MASK {
        sb.write_string("  float a = u_material.base_color_factor.a * v_color.a;\n")
        sb.write_string("  if (u_material.slots_0.x != JENEVELLE_ABSENT_SLOT) {\n")
        sb.write_string("    a *= texture(u_base_color, eval_uv(u_material.slots_0.x, v_uv0, v_uv1)).a;\n  }\n")
        sb.write_string("  if (a < u_material.alpha_ior_trans_thick.x) { discard; }\n")
      }
      sb.write_string("  vec2 curr_ndc = v_curr_clip.xy / max(abs(v_curr_clip.w), 1e-6);\n")
      sb.write_string("  vec2 prev_ndc = v_prev_clip.xy / max(abs(v_prev_clip.w), 1e-6);\n")
      sb.write_string("  vec2 vel = (curr_ndc - prev_ndc) * 0.5;\n")
      sb.write_string("  o_velocity = vec4(vel, 0.0, 1.0);\n}\n")
      sb.to_string()
    }
  }
}

///|
fn bundle_stage_sources(vertex_src : String, fragment_src : String) -> String {
  "// === VERTEX ===\n" + vertex_src + "\n// === FRAGMENT ===\n" + fragment_src
}

///|
/// Emits a dual WGSL + GLSL ES 3.00 `ShaderRegistryEntry` with published FIPS 180-4
/// SHA-256 digests (`SWB6-037`) after validating multi-stage fragment + vertex + combined
/// texture/sampler and storage-buffer budgets (`SWB6-021`) and canonical ABI layout (`SWB6-034`).
pub fn emit_production_shader_entry(
  spec : ProductionShaderSpec,
  wgpu_limits : MultiStageDeviceLimits,
  gl2_limits : MultiStageDeviceLimits,
  observed_min_ubo_alignment? : Int = PORTABLE_UNIFORM_OFFSET_ALIGNMENT,
) -> Result[ShaderRegistryEntry, ShaderGenError] {
  if spec.variant_config.alpha_mode > ALPHA_MODE_BLEND {
    return Err(InvalidAlphaModeConfig(alpha_mode=spec.variant_config.alpha_mode))
  }
  let reflected = canonical_reflected_abi_layout(observed_min_ubo_alignment~)
  match validate_reflected_abi(reflected, observed_min_ubo_alignment) {
    Ok(_) => ()
    Err(e) => return Err(AbiValidationFailed(e))
  }
  let frag_plan = pass_fragment_plan(spec)
  let is_vel = match spec.pass_kind {
    Velocity => true
    _ => false
  }
  let (wgpu_vb, wgpu_sb) = canonical_deformation_vertex_bindings(
    WebGpu,
    spec.deformation.skinned,
    spec.deformation.morphed,
    velocity_pass=is_vel,
  )
  let (gl2_vb, gl2_sb) = canonical_deformation_vertex_bindings(
    WebGl2,
    spec.deformation.skinned,
    spec.deformation.morphed,
    velocity_pass=is_vel,
  )
  let wgpu_budget = match
    validate_multistage_unit_plan(
      {
        fragment_plan: frag_plan,
        vertex_bindings: wgpu_vb,
        vertex_storage_buffers: wgpu_sb,
      },
      wgpu_limits,
    ) {
    Ok(s) => s
    Err(e) => return Err(UnitBudgetFailed(e))
  }
  let gl2_budget = match
    validate_multistage_unit_plan(
      {
        fragment_plan: frag_plan,
        vertex_bindings: gl2_vb,
        vertex_storage_buffers: gl2_sb,
      },
      gl2_limits,
    ) {
    Ok(s) => s
    Err(e) => return Err(UnitBudgetFailed(e))
  }
  let wgsl_vertex = emit_v6_wgsl_vertex(spec)
  let wgsl_fragment = emit_v6_wgsl_fragment(spec, frag_plan)
  let wgsl = bundle_stage_sources(wgsl_vertex, wgsl_fragment)
  let glsl_vertex = emit_v6_glsl_vertex(spec)
  let glsl_fragment = emit_v6_glsl_fragment(spec, frag_plan)
  let glsl = bundle_stage_sources(glsl_vertex, glsl_fragment)
  Ok({
    variant_key: production_variant_key(spec),
    pass_kind: spec.pass_kind,
    glsl_vertex,
    glsl_fragment,
    glsl,
    wgsl_vertex,
    wgsl_fragment,
    wgsl,
    glsl_vertex_sha256: sha256_string_hex(glsl_vertex),
    glsl_fragment_sha256: sha256_string_hex(glsl_fragment),
    glsl_sha256: sha256_string_hex(glsl),
    wgsl_vertex_sha256: sha256_string_hex(wgsl_vertex),
    wgsl_fragment_sha256: sha256_string_hex(wgsl_fragment),
    wgsl_sha256: sha256_string_hex(wgsl),
    wgpu_unit_budget: wgpu_budget,
    gl2_unit_budget: gl2_budget,
  })
}

///|
/// Builds the full production SHA-256 shader source identity registry across all supplied specs.
pub fn build_production_shader_registry(
  specs : Array[ProductionShaderSpec],
  wgpu_limits : MultiStageDeviceLimits,
  gl2_limits : MultiStageDeviceLimits,
) -> Result[Array[ShaderRegistryEntry], ShaderGenError] {
  let out : Array[ShaderRegistryEntry] = []
  for i = 0; i < specs.length(); i = i + 1 {
    match emit_production_shader_entry(specs[i], wgpu_limits, gl2_limits) {
      Ok(entry) => out.push(entry)
      Err(e) => return Err(e)
    }
  }
  Ok(out)
}

///|
/// Returns a canonical cross-pass production shader matrix covering all 5 passes
/// (`ColorPbr`, `ShadowDepth`, `DepthNormalPrepass`, `PlanarReflection`, `Velocity`)
/// and deformation modes (`static`, `instanced`, `skinned`, `skinned+morphed`).
pub fn canonical_v6_production_specs() -> Array[ProductionShaderSpec] {
  let core_cfg = default_variant_config(CoreMrIblShadowSsao, double_sided=true)
  let ext_trans_cfg = default_variant_config(
    ExtendedMixedSpecularTransmissionIblShadow,
    alpha_mode=ALPHA_MODE_BLEND,
    double_sided=true,
  )
  let unlit_cfg = default_variant_config(Unlit, alpha_mode=ALPHA_MODE_MASK)
  let def_static = default_deformation_config()
  let def_inst = default_deformation_config(instanced=true)
  let def_skin_morph = default_deformation_config(skinned=true, morphed=true)
  let def_all = default_deformation_config(
    skinned=true,
    morphed=true,
    instanced=true,
  )
  [
    production_shader_spec(ColorPbr, core_cfg, def_static),
    production_shader_spec(ColorPbr, ext_trans_cfg, def_skin_morph),
    production_shader_spec(ColorPbr, unlit_cfg, def_inst),
    production_shader_spec(ShadowDepth, core_cfg, def_all),
    production_shader_spec(DepthNormalPrepass, core_cfg, def_skin_morph),
    production_shader_spec(PlanarReflection, core_cfg, def_skin_morph),
    production_shader_spec(Velocity, core_cfg, def_all),
  ]
}

///|
/// Runtime shader-loader SHA-256 verification gate (`SWB6-037`).
/// Refuses any shader program whose source text differs by even one character
/// from the published MoonBit generator SHA-256 digest.
pub fn verify_shader_source_digest(
  entry : ShaderRegistryEntry,
  backend : BackendApi,
  observed_source : String,
) -> Result[Unit, ShaderGenError] {
  let expected = match backend {
    WebGpu => entry.wgsl_sha256
    WebGl2 => entry.glsl_sha256
  }
  let actual = sha256_string_hex(observed_source)
  if actual != expected {
    return Err(DigestMismatch(expected~, actual~))
  }
  Ok(())
}

///|
/// Static production-readiness audit for a `ShaderRegistryEntry`, checking
/// balanced delimiters, exact SHA-256 digest consistency, canonical 5,152 B light block,
/// absence of legacy 64-joint UBO caps, inverse-transpose normal skinning, pre-skinning
/// morph accumulation, and refusal of single-light diffuse / fault-control mutants.
pub fn verify_production_shader_entry(
  entry : ShaderRegistryEntry,
) -> Result[Unit, ShaderGenError] {
  if !check_balanced_delimiters(entry.wgsl_vertex) ||
    !check_balanced_delimiters(entry.wgsl_fragment) ||
    !check_balanced_delimiters(entry.glsl_vertex) ||
    !check_balanced_delimiters(entry.glsl_fragment) {
    return Err(
      SyntaxCheckFailed(
        stage="production",
        reason="unbalanced delimiters in emitted WGSL or GLSL ES 3.00 source",
      ),
    )
  }
  match verify_shader_source_digest(entry, WebGpu, entry.wgsl) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  match verify_shader_source_digest(entry, WebGl2, entry.glsl) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  if entry.wgsl_fragment.contains("MUTANT_SINGLE_LIGHT_DIFFUSE_SCAFFOLD") ||
    entry.glsl_fragment.contains("MUTANT_SINGLE_LIGHT_DIFFUSE_SCAFFOLD") {
    return Err(
      ProductionAuditFailed(
        reason="SWB6-037: single-light diffuse scaffold is refused on production PBR path",
      ),
    )
  }
  if entry.wgsl_vertex.contains("MUTANT_RAW_SKIN_NORMAL") ||
    entry.glsl_vertex.contains("MUTANT_RAW_SKIN_NORMAL") {
    return Err(
      ProductionAuditFailed(
        reason="SWB6-067: raw skin matrix normal transform is refused; must use inverse-transpose 3x3",
      ),
    )
  }
  if entry.wgsl_vertex.contains("MUTANT_IGNORE_MORPH_TARGETS") ||
    entry.glsl_vertex.contains("MUTANT_IGNORE_MORPH_TARGETS") {
    return Err(
      ProductionAuditFailed(
        reason="SWB6-068: ignoring active GPU morph targets is refused",
      ),
    )
  }
  if entry.wgsl_vertex.contains("SkinPaletteUbo") ||
    entry.glsl_vertex.contains("SkinPaletteUbo") {
    return Err(
      ProductionAuditFailed(
        reason="SWB6-066: legacy 64-joint UBO cap is forbidden",
      ),
    )
  }
  if entry.glsl_vertex.contains("layout(std140, binding") ||
    entry.glsl_fragment.contains("layout(std140, binding") {
    return Err(
      SyntaxCheckFailed(
        stage="glsl",
        reason="GLSL ES 3.00 forbids layout(std140, binding = N)",
      ),
    )
  }
  match check_no_undeclared_packed_samplers(entry.wgsl_fragment, entry.glsl_fragment) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  if entry.wgsl_fragment.contains("eval_rect_area_ltc") {
    if !entry.wgsl_fragment.contains("textureSampleLevel(t_ltc_mat, s_ltc_mat") ||
      !entry.wgsl_fragment.contains("textureSampleLevel(t_ltc_amp, s_ltc_amp") ||
      entry.wgsl_fragment.contains("-0.35 * (1.0 - a)") {
      return Err(
        ProductionAuditFailed(
          reason="SWB6-049: WGSL production shader must sample t_ltc_mat and t_ltc_amp LUTs",
        ),
      )
    }
  }
  if entry.glsl_fragment.contains("eval_rect_area_ltc") {
    if !entry.glsl_fragment.contains("texture(u_ltc_mat,") ||
      !entry.glsl_fragment.contains("texture(u_ltc_amp,") ||
      entry.glsl_fragment.contains("-0.35 * (1.0 - a)") {
      return Err(
        ProductionAuditFailed(
          reason="SWB6-049: GLSL production shader must sample u_ltc_mat and u_ltc_amp LUTs",
        ),
      )
    }
  }
  Ok(())
}
