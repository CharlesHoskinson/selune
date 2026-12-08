///|
/// Authoritative MoonBit `v6_bridge` JS ESM foreign library.
/// Exports all 17 production entry points backed directly by Wave 1 MoonBit
/// packages (`v5_shader`, `v5_postfx`, `v4_gltf`, `v4_scene`, `v5_lighting`,
/// `v5_ibl`, `v4_render`, `v5_webgpu_hw`).

///|
/// 1. Emit a production shader pair (GLSL ES 3.00 + WGSL) with SHA-256 digests
/// and ABI digest via `v5_shader::emit_production_shader_entry`.
#export_name("v6_emit_production_shader_json")
pub fn v6_emit_production_shader_json(
  variant_id : Int,
  pass_kind : Int,
  flags : Int,
) -> String {
  let variant_kind : @v5s.FragmentVariantKind = match variant_id {
    0 => @v5s.Unlit
    1 => @v5s.CoreMrIblShadow
    2 => @v5s.CoreMrIblShadowSsao
    3 => @v5s.ClearcoatSheenIblShadow
    4 => @v5s.ClearcoatSheenIblShadowSsao
    5 => @v5s.MixedClearcoatSheenTransmissionIblShadow
    6 => @v5s.ExtendedMixedSpecularTransmissionIblShadow
    7 => @v5s.ExtendedOpaqueClearcoatSheenSpecularIblShadowSsao
    8 => @v5s.PostOrSsaoPass
    _ =>
      return err_json(
        "INVALID_VARIANT_ID",
        "variant_id must be in 0..8, got " + variant_id.to_string(),
      )
  }
  let render_pass : @v5s.RenderPassKind = match pass_kind {
    0 => @v5s.ColorPbr
    1 => @v5s.ShadowDepth
    2 => @v5s.DepthNormalPrepass
    3 => @v5s.PlanarReflection
    4 => @v5s.Velocity
    _ =>
      return err_json(
        "INVALID_PASS_KIND",
        "pass_kind must be in 0..4, got " + pass_kind.to_string(),
      )
  }
  let alpha_mode : UInt = (flags & 3).reinterpret_as_uint()
  let double_sided = (flags & 4) != 0
  let skinned = (flags & 8) != 0
  let morphed = (flags & 16) != 0
  let instanced = (flags & 32) != 0
  let enable_clip_plane = (flags & 64) != 0
  let use_packed_ao_in_mr_r = (flags & 128) != 0
  let use_packed_sheen_rough_in_a = (flags & 256) != 0
  let use_packed_specular_factor_in_a = (flags & 512) != 0
  let base_cfg = @v5s.default_variant_config(
    variant_kind,
    alpha_mode~,
    double_sided~,
    skinned~,
  )
  let variant_cfg : @v5s.ShaderVariantConfig = {
    ..base_cfg,
    use_packed_ao_in_mr_r,
    use_packed_sheen_rough_in_a,
    use_packed_specular_factor_in_a,
  }
  let deform = @v5s.default_deformation_config(skinned~, morphed~, instanced~)
  let spec = @v5s.production_shader_spec(
    render_pass,
    variant_cfg,
    deform,
    enable_clip_plane~,
  )
  let wgpu_limits = @v5s.portable_webgpu_multistage_limits()
  let gl2_limits = @v5s.portable_webgl2_multistage_limits()
  match @v5s.emit_production_shader_entry(spec, wgpu_limits, gl2_limits) {
    Err(e) => err_json("SHADER_EMIT_REFUSED", repr(e))
    Ok(entry) =>
      match @v5s.verify_production_shader_entry(entry) {
        Err(e) => err_json("SHADER_AUDIT_REFUSED", repr(e))
        Ok(_) =>
          j_obj([
            ("ok", j_bool(true)),
            ("variantKey", j_str(entry.variant_key)),
            ("glslVertex", j_str(entry.glsl_vertex)),
            ("glslFragment", j_str(entry.glsl_fragment)),
            ("glsl", j_str(entry.glsl)),
            ("wgslVertex", j_str(entry.wgsl_vertex)),
            ("wgslFragment", j_str(entry.wgsl_fragment)),
            ("wgsl", j_str(entry.wgsl)),
            ("glslVertexSha256", j_str(entry.glsl_vertex_sha256)),
            ("glslFragmentSha256", j_str(entry.glsl_fragment_sha256)),
            ("glslSha256", j_str(entry.glsl_sha256)),
            ("wgslVertexSha256", j_str(entry.wgsl_vertex_sha256)),
            ("wgslFragmentSha256", j_str(entry.wgsl_fragment_sha256)),
            ("wgslSha256", j_str(entry.wgsl_sha256)),
            ("abiDigest", j_str(@v5s.ABI_DESCRIPTOR_SHA256)),
          ]).stringify()
      }
  }
}

///|
/// 2. Emit the full PostFX shader bundle (GTAO, selective bloom, SMAA, TRAA,
/// SSR, DOF, outline, 3D LUT, AgX/ACES/Neutral, FXAA 3.11) via
/// `v5_postfx::emit_post_shader_bundle`.
#export_name("v6_emit_postfx_bundle_json")
pub fn v6_emit_postfx_bundle_json(
  hdr_enabled : Bool,
  format_code : Int,
) -> String {
  let operator : @v5p.ToneMapOperator = match format_code {
    3 | 5 => @v5p.ACESFilmic
    4 | 6 => @v5p.Neutral
    7 => @v5p.Reinhard
    8 => @v5p.Cineon
    9 => @v5p.Linear
    _ => @v5p.AgX
  }
  let probe : @v5p.BackendCapabilityProbe = if hdr_enabled {
    match format_code {
      1 | 5 | 6 =>
        @v5p.default_webgl2_hdr_probe(
          presentation_format=@v5p.Srgb8Alpha8,
        )
      2 =>
        @v5p.default_webgpu_hdr_probe(
          presentation_format=@v5p.Bgra8Unorm,
        )
      _ =>
        @v5p.default_webgpu_hdr_probe(
          presentation_format=@v5p.Bgra8UnormSrgb,
        )
    }
  } else {
    @v5p.default_webgl2_no_float_probe(ldr_supported=true)
  }
  let base_req = @v5p.PostPlanRequest::default_hdr_silhouette(operator~)
  let req : @v5p.PostPlanRequest = {
    ..base_req,
    bloom_profile: @v5p.BloomProfile::default_linear_hdr(enabled=hdr_enabled),
  }
  let plan = match @v5p.compile_post_plan(probe, req) {
    Ok(p) => p
    Err(e) => return err_json(e.code(), repr(e))
  }
  let full_cfg = @v5p.PostShaderBundleConfig::full_production_hdr()
  let cfg : @v5p.PostShaderBundleConfig = {
    ..full_cfg,
    bloom_enabled: hdr_enabled,
  }
  match @v5p.emit_post_shader_bundle(plan, config=cfg) {
    Err(e) => err_json(e.code(), repr(e))
    Ok(bundle) =>
      match @v5p.validate_post_shader_bundle(plan, bundle) {
        Err(e) => err_json(e.code(), repr(e))
        Ok(_) => {
          let variants_arr : Array[@json.Json] = []
          let shaders_pairs : Array[(String, @json.Json)] = []
          for v in bundle.variants {
            let entry_json = j_obj([
              ("variantId", j_str(v.variant_id)),
              ("kind", j_str(v.kind.label())),
              ("enabled", j_bool(v.enabled)),
              ("glslSource", j_str(v.glsl_source)),
              ("glslSha256", j_str(v.glsl_sha256)),
              ("wgslSource", j_str(v.wgsl_source)),
              ("wgslSha256", j_str(v.wgsl_sha256)),
              ("combinedSha256", j_str(v.combined_sha256)),
              ("textureBindingCount", j_int(v.texture_binding_count)),
            ])
            variants_arr.push(entry_json)
            shaders_pairs.push((v.kind.label(), entry_json))
          }
          j_obj([
            ("ok", j_bool(true)),
            ("backend", j_str(bundle.backend.label())),
            ("profileKind", j_str(bundle.profile_kind.label())),
            ("hdrEnabled", j_bool(bundle.hdr_enabled)),
            ("bloomEnabled", j_bool(bundle.bloom_enabled)),
            ("bloomPassCount", j_int(bundle.bloom_pass_count)),
            ("toneMapOperator", j_str(bundle.tone_map_operator.label())),
            ("outputEncoding", j_str(bundle.output_encoding.label())),
            ("srgbEncodeCount", j_int(bundle.srgb_encode_count)),
            ("lutDomain", j_str(bundle.lut_domain.label())),
            ("outlineWidthPx", j_int(bundle.outline_width_px)),
            ("manifestSha256", j_str(bundle.manifest_sha256)),
            ("digestsVerified", j_bool(bundle.verify_all_digests())),
            ("variantCount", j_int(bundle.variants.length())),
            ("enabledVariantCount", j_int(bundle.enabled_variant_count())),
            ("variants", j_arr(variants_arr)),
            ("shaders", j_obj(shaders_pairs)),
          ]).stringify()
        }
      }
  }
}

///|
/// 3. Verify a shader source string against its pinned SHA-256 digest via
/// `v5_postfx::verify_shader_digest` and `v5_shader::sha256_string_hex`.
#export_name("v6_verify_shader_digest")
pub fn v6_verify_shader_digest(
  source : String,
  expected_sha256 : String,
) -> Bool {
  @v5p.verify_shader_digest(source, expected_sha256) &&
  @v5s.sha256_string_hex(source) == expected_sha256
}

///|
/// 4. Validate, lower to GLSL+WGSL, and CPU-evaluate a shader node graph via
/// `v5_shader::validate_shader_node_graph`, `lower_shader_node_graph`, and
/// `evaluate_shader_node_graph_cpu`.
#export_name("v6_validate_and_lower_node_ir_json")
pub fn v6_validate_and_lower_node_ir_json(graph_json : String) -> String {
  let root = match parse_json_strict(graph_json) {
    Ok(j) =>
      match as_obj(j) {
        Some(o) => o
        None => return err_json("INVALID_GRAPH_JSON", "graph JSON must be an object")
      }
    Err(e) => return err_json("INVALID_GRAPH_JSON", e)
  }
  let name = opt_str(root, "name", "node_graph")
  let base_fragment_texture_units = opt_int(
    root,
    "baseFragmentTextureUnits",
    0,
  )
  let fragment_unit_limit = opt_int(
    root,
    "fragmentUnitLimit",
    @v5s.FRAGMENT_MAX_TEXTURES,
  )
  let functions : Array[@v5s.ShaderIrFunction] = []
  match root.get("functions") {
    Some(Array(fn_arr)) =>
      for fj in fn_arr {
        let fm = match as_obj(fj) {
          Some(o) => o
          None => return err_json("INVALID_FUNCTION", "function entry must be an object")
        }
        let fn_name = opt_str(fm, "name", "")
        let return_type = match
          parse_shader_value_type(opt_str(fm, "returnType", "float")) {
          Ok(t) => t
          Err(e) => return err_json("INVALID_FUNCTION", e)
        }
        let params : Array[@v5s.ShaderIrParam] = []
        match fm.get("params") {
          Some(Array(parr)) =>
            for pj in parr {
              let pm = match as_obj(pj) {
                Some(o) => o
                None => return err_json("INVALID_PARAM", "param entry must be an object")
              }
              let pty = match
                parse_shader_value_type(opt_str(pm, "type", "float")) {
                Ok(t) => t
                Err(e) => return err_json("INVALID_PARAM", e)
              }
              params.push({ name: opt_str(pm, "name", ""), ty: pty })
            }
          _ => ()
        }
        let body_nodes : Array[@v5s.ShaderIrNode] = []
        match fm.get("bodyNodes") {
          Some(Array(bn)) =>
            for nj in bn {
              match parse_shader_node(nj) {
                Ok(n) => body_nodes.push(n)
                Err(e) => return err_json("INVALID_NODE", e)
              }
            }
          _ => ()
        }
        functions.push({
          name: fn_name,
          params,
          return_type,
          body_nodes,
          return_node_id: opt_int(fm, "returnNodeId", 0),
        })
      }
    _ => ()
  }
  let nodes : Array[@v5s.ShaderIrNode] = []
  match root.get("nodes") {
    Some(Array(narr)) =>
      for nj in narr {
        match parse_shader_node(nj) {
          Ok(n) => nodes.push(n)
          Err(e) => return err_json("INVALID_NODE", e)
        }
      }
    _ => return err_json("INVALID_GRAPH_JSON", "nodes array is required")
  }
  let hooks : Array[@v5s.ShaderSlotBinding] = []
  match root.get("hooks") {
    Some(Array(harr)) =>
      for hj in harr {
        let hm = match as_obj(hj) {
          Some(o) => o
          None => return err_json("INVALID_HOOK", "hook entry must be an object")
        }
        let slot = match parse_shader_slot_hook(opt_str(hm, "slot", "")) {
          Ok(s) => s
          Err(e) => return err_json("INVALID_HOOK", e)
        }
        hooks.push({ slot, node_id: opt_int(hm, "nodeId", 0) })
      }
    _ => ()
  }
  let graph : @v5s.ShaderNodeGraph = {
    name,
    functions,
    nodes,
    hooks,
    base_fragment_texture_units,
  }
  let validated = match
    @v5s.validate_shader_node_graph(graph, fragment_unit_limit~) {
    Ok(v) => v
    Err(e) => return err_json("NODE_IR_VALIDATION_REFUSED", repr(e))
  }
  let opts_base = @v5s.default_node_ir_lowering_options()
  let lowering_opts : @v5s.NodeIrLoweringOptions = match root.get("options") {
    Some(Object(om)) => {
      transpose_mat4_on_webgl2_only: opt_bool(
        om,
        "transposeMat4OnWebgl2Only",
        opts_base.transpose_mat4_on_webgl2_only,
      ),
      flip_branch_predicate: opt_bool(
        om,
        "flipBranchPredicate",
        opts_base.flip_branch_predicate,
      ),
      truncate_loop_final_iteration: opt_bool(
        om,
        "truncateLoopFinalIteration",
        opts_base.truncate_loop_final_iteration,
      ),
    }
    _ => opts_base
  }
  let lowered = match
    @v5s.lower_shader_node_graph(
      graph,
      fragment_unit_limit~,
      options=lowering_opts,
    ) {
    Ok(l) => l
    Err(e) => return err_json("NODE_IR_LOWERING_REFUSED", repr(e))
  }
  let cpu_inputs : Map[String, @v5s.ShaderCpuValue] = Map([])
  match root.get("cpuInputs") {
    Some(Object(cm)) =>
      for k, v in cm {
        match parse_shader_cpu_value(v) {
          Ok(cv) => cpu_inputs[k] = cv
          Err(e) => return err_json("INVALID_CPU_INPUT", e)
        }
      }
    _ => ()
  }
  let eval_backend : @v5s.BackendApi = match opt_str(root, "backend", "webgpu") {
    "webgl2" | "WebGl2" => @v5s.WebGl2
    _ => @v5s.WebGpu
  }
  let cpu_eval_json : @json.Json = match
    @v5s.evaluate_shader_node_graph_cpu(
      graph,
      cpu_inputs,
      backend=eval_backend,
      options=lowering_opts,
    ) {
    Ok(res_map) => {
      let pairs : Array[(String, @json.Json)] = []
      for k, v in res_map {
        pairs.push((k, shader_cpu_value_to_json(v)))
      }
      j_obj(pairs)
    }
    Err(e) => return err_json("NODE_IR_CPU_EVAL_REFUSED", repr(e))
  }
  let topo_json : Array[@json.Json] = []
  for id in validated.topo_order {
    topo_json.push(j_int(id))
  }
  j_obj([
    ("ok", j_bool(true)),
    ("graphName", j_str(lowered.graph_name)),
    ("irDigestSha256", j_str(lowered.ir_digest_sha256)),
    ("topoOrder", j_arr(topo_json)),
    ("hookFragmentUnits", j_int(lowered.hook_fragment_units)),
    ("totalFragmentUnits", j_int(lowered.total_fragment_units)),
    ("wgslSource", j_str(lowered.wgsl_source)),
    ("glslSource", j_str(lowered.glsl_source)),
    ("wgslSha256", j_str(lowered.wgsl_sha256)),
    ("glslSha256", j_str(lowered.glsl_sha256)),
    ("cpuEval", cpu_eval_json),
  ]).stringify()
}

///|
/// 5. Validate multi-stage fragment+vertex texture unit budgets and unit-15
/// mutual exclusion (SSAO vs opaque transmission snapshot) via
/// `v5_shader::validate_multistage_unit_plan`.
#export_name("v6_validate_multistage_units_json")
pub fn v6_validate_multistage_units_json(
  frag_units : Int,
  vert_units : Int,
  max_frag : Int,
  max_vert : Int,
  max_combined : Int,
  has_ao : Bool,
  has_transmission_copy : Bool,
) -> String {
  if frag_units < 0 || vert_units < 0 {
    return err_json(
      "INVALID_UNIT_COUNT",
      "frag_units and vert_units must be non-negative",
    )
  }
  let mat_roles : Array[@v5s.UnitRole] = [
    @v5s.MaterialBaseColor,
    @v5s.MaterialMetallicRoughness,
    @v5s.MaterialNormal,
    @v5s.MaterialOcclusion,
    @v5s.MaterialEmissive,
    @v5s.MaterialClearcoat,
    @v5s.MaterialClearcoatRoughness,
    @v5s.MaterialClearcoatNormal,
    @v5s.MaterialSheenColor,
    @v5s.MaterialSheenRoughness,
    @v5s.MaterialSpecularColor,
  ]
  let ibl_roles : Array[(@v5s.UnitRole, Int)] = [
    (@v5s.IblIrradiance, @v5s.UNIT_IBL_IRRADIANCE),
    (@v5s.IblPmrem, @v5s.UNIT_IBL_PMREM),
    (@v5s.IblBrdfLut, @v5s.UNIT_IBL_BRDF_LUT),
  ]
  let frag_bindings : Array[@v5s.FragmentUnitBinding] = []
  let mut ssao_units = 0
  let mut opaque_snapshot_units = 0
  let pass_domain : @v5s.PassDomain = if has_transmission_copy && !has_ao {
    @v5s.TransmissiveOrBlended
  } else {
    @v5s.OpaqueOrMasked
  }
  if has_ao {
    ssao_units = 1
    frag_bindings.push({
      unit_index: @v5s.UNIT_CONTEXTUAL_15,
      sampler_index: @v5s.UNIT_CONTEXTUAL_15,
      role: @v5s.SsaoResult,
      sampler_kind: @v5s.Filtering,
      srgb_rgb_only: false,
    })
  }
  if has_transmission_copy {
    opaque_snapshot_units = 1
    frag_bindings.push({
      unit_index: @v5s.UNIT_CONTEXTUAL_15,
      sampler_index: @v5s.UNIT_CONTEXTUAL_15,
      role: @v5s.OpaqueSnapshot,
      sampler_kind: @v5s.Filtering,
      srgb_rgb_only: false,
    })
  }
  let mut remaining = frag_units - (ssao_units + opaque_snapshot_units)
  if remaining < 0 {
    remaining = 0
  }
  let mut mat_count = 0
  let mut ibl_count = 0
  let mut shadow_count = 0
  for i = 0; i < mat_roles.length() && remaining > 0; i = i + 1 {
    frag_bindings.push({
      unit_index: i,
      sampler_index: i,
      role: mat_roles[i],
      sampler_kind: @v5s.Filtering,
      srgb_rgb_only: i == 0 || i == 4,
    })
    mat_count = mat_count + 1
    remaining = remaining - 1
  }
  for i = 0; i < ibl_roles.length() && remaining > 0; i = i + 1 {
    let pair = ibl_roles[i]
    frag_bindings.push({
      unit_index: pair.1,
      sampler_index: pair.1,
      role: pair.0,
      sampler_kind: @v5s.Filtering,
      srgb_rgb_only: false,
    })
    ibl_count = ibl_count + 1
    remaining = remaining - 1
  }
  if remaining > 0 {
    frag_bindings.push({
      unit_index: @v5s.UNIT_SHADOW_DEPTH_ARRAY,
      sampler_index: @v5s.UNIT_SHADOW_DEPTH_ARRAY,
      role: @v5s.ShadowDepthArray,
      sampler_kind: @v5s.Comparison,
      srgb_rgb_only: false,
    })
    shadow_count = shadow_count + 1
    remaining = remaining - 1
  }
  // Any remaining units beyond the 15 fixed slots overflow into invalid indices >= 16
  // so `validate_multistage_unit_plan` refuses the budget overflow directly.
  let mut extra_unit = @v5s.FRAGMENT_MAX_TEXTURES
  while remaining > 0 {
    frag_bindings.push({
      unit_index: extra_unit,
      sampler_index: extra_unit,
      role: @v5s.MaterialSpecularFactor,
      sampler_kind: @v5s.Filtering,
      srgb_rgb_only: false,
    })
    mat_count = mat_count + 1
    extra_unit = extra_unit + 1
    remaining = remaining - 1
  }
  let fragment_plan : @v5s.FragmentVariantPlan = {
    variant_name: "v6_multistage_probe",
    pass_domain,
    logical_material_textures: mat_count,
    physical_material_units: mat_count,
    ibl_units: ibl_count,
    shadow_units: shadow_count,
    ssao_units,
    opaque_snapshot_units,
    bindings: frag_bindings,
  }
  let vertex_bindings : Array[@v5s.VertexUnitBinding] = []
  for v = 0; v < vert_units; v = v + 1 {
    let role : @v5s.VertexUnitRole = match v {
      0 => @v5s.JointPaletteTex
      1 => @v5s.MorphDeltaTex
      2 => @v5s.PrevJointPaletteTex
      _ => @v5s.CustomVertexTex
    }
    vertex_bindings.push({ unit_index: v, sampler_index: v, role })
  }
  let plan : @v5s.MultiStageUnitPlan = {
    fragment_plan,
    vertex_bindings,
    vertex_storage_buffers: 0,
  }
  let observed_frag : @v5s.ObservedStageLimits = {
    backend: @v5s.WebGpu,
    max_sampled_textures_per_shader_stage: Some(max_frag),
    max_samplers_per_shader_stage: Some(max_frag),
    gl_max_texture_image_units: None,
    null_reason: "WebGPU stage limit query; WebGL2 gl_max_texture_image_units is not applicable",
  }
  let limits : @v5s.MultiStageDeviceLimits = {
    backend: @v5s.WebGpu,
    fragment_max_textures: max_frag,
    fragment_max_samplers: max_frag,
    vertex_max_textures: max_vert,
    vertex_max_samplers: max_vert,
    combined_max_textures: max_combined,
    combined_max_samplers: max_combined,
    max_storage_buffers_per_shader_stage: @v5s.WEBGPU_PORTABLE_MAX_STORAGE_BUFFERS,
    observed_fragment_limits: observed_frag,
  }
  match @v5s.validate_multistage_unit_plan(plan, limits) {
    Err(e) => {
      let code = if has_ao && has_transmission_copy {
        "UNIT15_ALIAS_CONFLICT"
      } else {
        "UNIT_BUDGET_REFUSED"
      }
      err_json(code, repr(e))
    }
    Ok(summary) =>
      j_obj([
        ("ok", j_bool(true)),
        ("fragmentTextures", j_int(summary.fragment_summary.texture_count)),
        ("fragmentSamplers", j_int(summary.fragment_summary.sampler_count)),
        ("vertexTextures", j_int(summary.vertex_texture_count)),
        ("vertexSamplers", j_int(summary.vertex_sampler_count)),
        ("combinedTextures", j_int(summary.combined_texture_count)),
        ("combinedSamplers", j_int(summary.combined_sampler_count)),
        ("unit15Role", j_str(summary.fragment_summary.unit_15_role)),
        ("maxVertexUnitIndex", j_int(summary.max_vertex_unit_index)),
      ]).stringify()
  }
}

///|
/// 6. Admit frame lights, select top-64 by importance, pack the exact 5,152-byte
/// light UBO, and verify first/final record sentinels via
/// `v5_lighting::admit_frame_lights`, `select_and_pack_v6_lights_5152b`, and
/// `v5_shader::verify_light_buffer_sentinels`.
#export_name("v6_pack_lights_5152_json")
pub fn v6_pack_lights_5152_json(lights_json : String) -> String {
  let parsed = match parse_json_strict(lights_json) {
    Ok(j) => j
    Err(e) => return err_json("INVALID_LIGHTS_JSON", e)
  }
  let (lights_arr, backend_str, active_gen, owner_gen) = match parsed {
    Array(xs) => (xs, "webgpu", 1, 1)
    Object(m) => {
      let arr = match m.get("lights") {
        Some(Array(xs)) => xs
        _ => return err_json("INVALID_LIGHTS_JSON", "lights array is required")
      }
      (
        arr,
        opt_str(m, "backend", "webgpu"),
        opt_int(m, "activeGeneration", 1),
        opt_int(m, "ownerGeneration", 1),
      )
    }
    _ => return err_json("INVALID_LIGHTS_JSON", "lights input must be an array or object")
  }
  let descriptors = match parse_v6_light_descriptors(lights_arr) {
    Ok(ds) => ds
    Err(e) => return err_json("INVALID_LIGHT_DESCRIPTOR", e)
  }
  let admitted = match @v5l.admit_frame_lights(descriptors) {
    Ok(entries) => entries
    Err(refusal) =>
      return j_obj([
        ("ok", j_bool(false)),
        ("code", j_str(refusal.reason_code)),
        ("error", j_str(refusal.detail)),
        ("rejectedTypeTag", j_str(refusal.rejected_type_tag)),
        ("stableId", j_u32(refusal.stable_id)),
      ]).stringify()
  }
  let profile = match backend_str {
    "webgl2" | "WebGl2" => @v5l.LightBudgetProfile::webgl2_portable()
    _ => @v5l.LightBudgetProfile::webgpu_portable()
  }
  let packed_list = match
    @v5l.select_and_pack_v6_lights_5152b(
      admitted,
      profile~,
      active_generation=active_gen,
      owner_generation=owner_gen,
    ) {
    Ok(ll) => ll
    Err(e) => return err_json("LIGHT_PACK_REFUSED", repr(e))
  }
  let selected_len = packed_list.selected.length()
  let expected_first : UInt = if selected_len > 0 {
    packed_list.selected[0].light.stable_id()
  } else {
    0U
  }
  let expected_final : UInt = if selected_len == @v5s.LIGHT_MAX_COUNT {
    packed_list.selected[@v5s.LIGHT_MAX_COUNT - 1].light.stable_id()
  } else {
    0U
  }
  match
    @v5s.verify_light_buffer_sentinels(
      packed_list.packed_ubo,
      expected_first,
      expected_final,
    ) {
    Err(e) => return err_json("LIGHT_SENTINEL_MISMATCH", repr(e))
    Ok(_) => ()
  }
  let selected_ids_json : Array[@json.Json] = []
  for id in packed_list.selected_ids {
    selected_ids_json.push(j_u32(id))
  }
  j_obj([
    ("ok", j_bool(true)),
    ("byteLength", j_int(packed_list.packed_ubo.length())),
    ("headerBytes", j_int(packed_list.header_bytes)),
    ("recordStrideBytes", j_int(packed_list.record_stride_bytes)),
    ("activeCount", j_int(selected_len)),
    ("visibleCount", j_int(packed_list.visible_count)),
    ("culledCount", j_int(packed_list.culled_count)),
    ("overflowCount", j_int(packed_list.overflow_count)),
    ("effectiveCapacity", j_int(packed_list.effective_capacity)),
    ("shadowLayerCount", j_int(packed_list.shadow_layer_count)),
    ("selectedIds", j_arr(selected_ids_json)),
    ("sentinelsVerified", j_bool(true)),
    ("expectedFirstStableId", j_u32(expected_first)),
    ("expectedFinalStableId", j_u32(expected_final)),
    ("bufferBase64", j_str(encode_base64(packed_list.packed_ubo))),
    ("bufferHex", j_str(@v5l.bytes_to_hex(packed_list.packed_ubo))),
    ("bufferSha256", j_str(@v5s.sha256_bytes_hex(packed_list.packed_ubo))),
    ("abiDigest", j_str(@v5s.ABI_DESCRIPTOR_SHA256)),
  ]).stringify()
}

///|
/// 7. Compute canonical point-light distance attenuation via
/// `v5_lighting::canonical_point_distance_attenuation`.
#export_name("v6_canonical_point_falloff")
pub fn v6_canonical_point_falloff(distance : Double, range : Double) -> Double {
  match @v5l.canonical_point_distance_attenuation(distance, range) {
    Ok(v) => v
    Err(_) => 0.0 / 0.0
  }
}

///|
/// 8. Plan the v6 shadow layer budget, verify layer allocations are strictly
/// disjoint, and fit CSM cascades via `v5_lighting::plan_v6_shadow_budget`,
/// `fit_v6_csm_cascades`, and `verify_v6_shadow_allocations_disjoint`.
#export_name("v6_plan_shadow_budget_json")
pub fn v6_plan_shadow_budget_json(req_json : String) -> String {
  let root = match parse_json_strict(req_json) {
    Ok(j) =>
      match as_obj(j) {
        Some(o) => o
        None => return err_json("INVALID_SHADOW_REQ", "request must be a JSON object")
      }
    Err(e) => return err_json("INVALID_SHADOW_REQ", e)
  }
  let backend_str = opt_str(root, "backend", "webgpu")
  let backend : @v5l.GraphicsBackend = match backend_str {
    "webgl2" | "WebGl2" => @v5l.WebGl2
    _ => @v5l.WebGpu
  }
  let lights_arr = match root.get("lights") {
    Some(Array(xs)) => xs
    _ => return err_json("INVALID_SHADOW_REQ", "lights array is required")
  }
  let descriptors = match parse_v6_light_descriptors(lights_arr) {
    Ok(ds) => ds
    Err(e) => return err_json("INVALID_LIGHT_DESCRIPTOR", e)
  }
  let admitted = match @v5l.admit_frame_lights(descriptors) {
    Ok(es) => es
    Err(r) => return err_json(r.reason_code, r.detail)
  }
  let base_profile = match backend {
    @v5l.WebGpu => @v5l.LightBudgetProfile::webgpu_portable()
    @v5l.WebGl2 => @v5l.LightBudgetProfile::webgl2_portable()
  }
  let profile : @v5l.LightBudgetProfile = {
    ..base_profile,
    max_shadow_layers: opt_int(
      root,
      "maxShadowLayers",
      base_profile.max_shadow_layers,
    ),
    max_shadow_map_resolution: opt_int(
      root,
      "maxShadowMapResolution",
      base_profile.max_shadow_map_resolution,
    ),
    max_shadow_bytes: opt_int(
      root,
      "maxShadowBytes",
      base_profile.max_shadow_bytes,
    ),
  }
  let active_generation = opt_int(root, "activeGeneration", 1)
  let owner_generation = opt_int(root, "ownerGeneration", active_generation)
  let light_list = match
    @v5l.select_and_pack_v6_lights_5152b(
      admitted,
      profile~,
      active_generation~,
      owner_generation~,
    ) {
    Ok(ll) => ll
    Err(e) => return err_json("LIGHT_PACK_REFUSED", repr(e))
  }
  let base_csm = match backend {
    @v5l.WebGpu => @v5l.CsmProfile::default_webgpu()
    @v5l.WebGl2 => @v5l.CsmProfile::default_webgl2()
  }
  let csm : @v5l.CsmProfile = match root.get("csm") {
    Some(Object(cm)) => {
      let split_mode : @v5l.CsmSplitMode = match
        opt_str(cm, "splitMode", "practical") {
        "uniform" => @v5l.Uniform
        "logarithmic" => @v5l.Logarithmic
        _ => @v5l.Practical(opt_num(cm, "lambda", @v5l.CSM_PRACTICAL_LAMBDA))
      }
      {
        ..base_csm,
        cascade_count: opt_int(cm, "cascadeCount", base_csm.cascade_count),
        split_mode,
        camera_near: opt_num(cm, "cameraNear", base_csm.camera_near),
        camera_far: opt_num(cm, "cameraFar", base_csm.camera_far),
        max_shadow_distance: opt_num(
          cm,
          "maxShadowDistance",
          base_csm.max_shadow_distance,
        ),
        map_resolution: opt_int(cm, "mapResolution", base_csm.map_resolution),
      }
    }
    _ => base_csm
  }
  let pose_num = opt_int(root, "poseSampleNum", 0)
  let pose_den = opt_int(root, "poseSampleDen", 60)
  let casters : Array[@v5l.ShadowCasterDesc] = []
  match root.get("casters") {
    Some(Array(carr)) =>
      for idx = 0; idx < carr.length(); idx = idx + 1 {
        let cm = match as_obj(carr[idx]) {
          Some(o) => o
          None => return err_json("INVALID_CASTER", "caster must be an object")
        }
        casters.push({
          caster_id: opt_u32(cm, "casterId", (idx + 1).reinterpret_as_uint()),
          is_skinned: opt_bool(cm, "isSkinned", false),
          pose_sample_num: opt_int(cm, "poseSampleNum", pose_num),
          pose_sample_den: opt_int(cm, "poseSampleDen", pose_den),
          alpha_mask_enabled: opt_bool(cm, "alphaMaskEnabled", false),
          alpha_cutoff: opt_num(cm, "alphaCutoff", 0.5),
          world_bounds: {
            min: parse_v5l_vec3(cm.get("min"), @v5l.vec3(-1.0, -1.0, -1.0)),
            max: parse_v5l_vec3(cm.get("max"), @v5l.vec3(1.0, 1.0, 1.0)),
          },
        })
      }
    _ =>
      casters.push({
        caster_id: 1U,
        is_skinned: false,
        pose_sample_num: pose_num,
        pose_sample_den: pose_den,
        alpha_mask_enabled: false,
        alpha_cutoff: 0.5,
        world_bounds: {
          min: @v5l.vec3(-5.0, -1.0, -5.0),
          max: @v5l.vec3(5.0, 5.0, 5.0),
        },
      })
  }
  let scene_bounds : @v5l.Aabb = match root.get("sceneBounds") {
    Some(Object(bm)) => {
      min: parse_v5l_vec3(bm.get("min"), @v5l.vec3(-20.0, -5.0, -20.0)),
      max: parse_v5l_vec3(bm.get("max"), @v5l.vec3(20.0, 20.0, 20.0)),
    }
    _ => {
      min: @v5l.vec3(-20.0, -5.0, -20.0),
      max: @v5l.vec3(20.0, 20.0, 20.0),
    }
  }
  let plan = match
    @v5l.plan_v6_shadow_budget(
      light_list,
      backend,
      profile,
      csm,
      casters,
      pose_num,
      pose_den,
      scene_bounds,
      active_generation~,
      owner_generation~,
    ) {
    Ok(p) => p
    Err(e) => return err_json("SHADOW_BUDGET_REFUSED", repr(e))
  }
  match @v5l.verify_v6_shadow_allocations_disjoint(plan) {
    Err(e) => return err_json("SHADOW_OVERLAP_DETECTED", repr(e))
    Ok(_) => ()
  }
  let bound_ubo = match @v5l.bind_v6_shadow_plan_to_ubo(light_list, plan) {
    Ok(b) => b
    Err(e) => return err_json("SHADOW_UBO_BIND_REFUSED", repr(e))
  }
  let camera : @v5l.CameraPose = match root.get("camera") {
    Some(Object(cam)) => {
      eye: parse_v5l_vec3(cam.get("eye"), @v5l.vec3(0.0, 4.0, 10.0)),
      target: parse_v5l_vec3(cam.get("target"), @v5l.vec3(0.0, 0.0, 0.0)),
      up: parse_v5l_vec3(cam.get("up"), @v5l.vec3(0.0, 1.0, 0.0)),
      fov_y_rad: opt_num(cam, "fovYRad", 0.7853981633974483),
      aspect: opt_num(cam, "aspect", 16.0 / 9.0),
      near: opt_num(cam, "near", csm.camera_near),
      far: opt_num(cam, "far", csm.camera_far),
    }
    _ => {
      eye: @v5l.vec3(0.0, 4.0, 10.0),
      target: @v5l.vec3(0.0, 0.0, 0.0),
      up: @v5l.vec3(0.0, 1.0, 0.0),
      fov_y_rad: 0.7853981633974483,
      aspect: 16.0 / 9.0,
      near: csm.camera_near,
      far: csm.camera_far,
    }
  }
  let mut dir_vec = parse_v5l_vec3(
    root.get("lightDirection"),
    @v5l.vec3(-0.4, -1.0, -0.3),
  )
  for s in light_list.selected {
    match s.light {
      @v5l.V6Light::Directional(d) => {
        dir_vec = d.emission_direction
        break
      }
      _ => ()
    }
  }
  let cascades = match
    @v5l.fit_v6_csm_cascades(csm, camera, dir_vec, casters, backend) {
    Ok(cs) => cs
    Err(e) => return err_json("CSM_FIT_REFUSED", repr(e))
  }
  let allocs_json : Array[@json.Json] = []
  for a in plan.live_allocations {
    allocs_json.push(
      j_obj([
        ("lightStableId", j_u32(a.light_stable_id)),
        ("lightKind", j_str(a.light_kind.canonical_tag())),
        ("declaredPriority", j_int(a.declared_priority)),
        ("startLayer", j_int(a.start_layer)),
        ("layerCount", j_int(a.layer_count)),
      ]),
    )
  }
  let deg_json : Array[@json.Json] = []
  for d in plan.degradations {
    deg_json.push(
      j_obj([
        ("lightStableId", j_u32(d.light_stable_id)),
        ("lightKind", j_str(d.light_kind.canonical_tag())),
        ("declaredPriority", j_int(d.declared_priority)),
        ("requestedLayers", j_int(d.requested_layers)),
        ("remainingLayers", j_int(d.remaining_layers)),
        ("reasonCode", j_str(d.reason_code)),
        ("detail", j_str(d.detail)),
      ]),
    )
  }
  let cascades_json : Array[@json.Json] = []
  for c in cascades {
    cascades_json.push(
      j_obj([
        ("cascadeIndex", j_int(c.cascade_index)),
        ("nearDistance", j_num(c.split.near_distance)),
        ("farDistance", j_num(c.split.far_distance)),
        ("breakFraction", j_num(c.split.break_fraction)),
        ("orthoHalfExtent", j_num(c.ortho_half_extent)),
        ("worldUnitsPerTexel", j_num(c.world_units_per_texel)),
        ("nearPlane", j_num(c.near_plane)),
        ("farPlane", j_num(c.far_plane)),
      ]),
    )
  }
  j_obj([
    ("ok", j_bool(true)),
    ("backend", j_str(plan.backend.label())),
    ("depthFormat", j_str(plan.depth_format.label())),
    ("mapResolution", j_int(plan.map_resolution)),
    ("layerBudget", j_int(plan.layer_budget)),
    ("usedLayers", j_int(plan.used_layers)),
    ("remainingLayers", j_int(plan.remaining_layers)),
    ("estimatedShadowBytes", j_int(plan.estimated_shadow_bytes)),
    ("allocationsDisjoint", j_bool(true)),
    ("liveAllocations", j_arr(allocs_json)),
    ("degradations", j_arr(deg_json)),
    ("passCount", j_int(plan.passes.length())),
    ("cascadeCount", j_int(cascades.length())),
    ("cascades", j_arr(cascades_json)),
    ("uboSha256", j_str(@v5s.sha256_bytes_hex(bound_ubo.packed_ubo))),
  ]).stringify()
}

///|
/// 9. Admit and normalize a binary `.glb` payload via `v4_gltf::decode_glb_v6`.
#export_name("v6_admit_glb_bytes_json")
pub fn v6_admit_glb_bytes_json(glb_bytes : Bytes) -> String {
  match
    @v4g.decode_glb_v6(
      glb_bytes,
      profile=@v4g.V6Unified,
      ext_profile=@v4g.V4ExtensionProfile::with_meshopt(),
    ) {
    Ok(asset) => serialize_gltf_asset(asset)
    Err(e) => serialize_gltf_refusal(e)
  }
}

///|
/// 10. Admit and normalize a text `.gltf` + `.bin` payload via
/// `v4_gltf::decode_gltf_v6`, producing the exact same schema and matching
/// `canonicalDigest` as `v6_admit_glb_bytes_json`.
#export_name("v6_admit_gltf_text_json")
pub fn v6_admit_gltf_text_json(gltf_json : String, bin_bytes : Bytes) -> String {
  let external_buffers : Array[Bytes] = if bin_bytes.length() > 0 {
    [bin_bytes]
  } else {
    []
  }
  match
    @v4g.decode_gltf_v6(
      gltf_json,
      external_buffers,
      profile=@v4g.V6Unified,
      ext_profile=@v4g.V4ExtensionProfile::with_meshopt(),
    ) {
    Ok(asset) => serialize_gltf_asset(asset)
    Err(e) => serialize_gltf_refusal(e)
  }
}

///|
/// 10b. Decode a binary `.glb` payload via `v4_gltf::decode_glb_v6` +
/// `v4_gltf::extract_v6_decoded_payload`, exporting all decoded Meshopt/sparse/
/// skin/morph/instancing/animation/image byte buffers as base64 LE payloads.
#export_name("v6_decode_glb_payload_json")
pub fn v6_decode_glb_payload_json(glb_bytes : Bytes) -> String {
  match
    @v4g.decode_glb_v6(
      glb_bytes,
      profile=@v4g.V6Unified,
      ext_profile=@v4g.V4ExtensionProfile::with_meshopt(),
    ) {
    Ok(asset) => serialize_gltf_decoded_payload(asset)
    Err(e) => serialize_gltf_decoded_payload_refusal(e)
  }
}

///|
/// 10c. Decode a text `.gltf` + `.bin` payload via `v4_gltf::decode_gltf_v6` +
/// `v4_gltf::extract_v6_decoded_payload`, exporting the exact same typed byte
/// payloads and `canonicalDigest` as `v6_decode_glb_payload_json`.
#export_name("v6_decode_gltf_payload_json")
pub fn v6_decode_gltf_payload_json(
  gltf_json : String,
  bin_bytes : Bytes,
) -> String {
  let external_buffers : Array[Bytes] = if bin_bytes.length() > 0 {
    [bin_bytes]
  } else {
    []
  }
  match
    @v4g.decode_gltf_v6(
      gltf_json,
      external_buffers,
      profile=@v4g.V6Unified,
      ext_profile=@v4g.V4ExtensionProfile::with_meshopt(),
    ) {
    Ok(asset) => serialize_gltf_decoded_payload(asset)
    Err(e) => serialize_gltf_decoded_payload_refusal(e)
  }
}

///|
/// 11. Decode a Radiance `.hdr` RGBE environment map via
/// `v5_ibl::decode_rgbe_environment`.
#export_name("v6_decode_rgbe_hdr_json")
pub fn v6_decode_rgbe_hdr_json(hdr_bytes : Bytes) -> String {
  match @v5i.decode_rgbe_environment("v6_bridge.hdr", hdr_bytes) {
    Err(e) =>
      j_obj([
        ("ok", j_bool(false)),
        ("width", j_int(0)),
        ("height", j_int(0)),
        ("digest", j_str("")),
        ("rgbBase64", j_str("")),
        (
          "refusal",
          j_obj([
            ("code", j_str("RGBE_DECODE_REFUSED")),
            ("reason", j_str(repr(e))),
          ]),
        ),
      ]).stringify()
    Ok(decoded) => {
      let rgb_bytes = encode_rgb_f32_le_bytes(decoded.linear_rgba)
      j_obj([
        ("ok", j_bool(true)),
        ("width", j_int(decoded.source.width)),
        ("height", j_int(decoded.source.height)),
        ("digest", j_str(decoded.source.linear_sha256)),
        ("hdrSha256", j_str(decoded.source.hdr_sha256)),
        ("halfFloatSha256", j_str(decoded.source.half_float_sha256)),
        ("rgbBase64", j_str(encode_base64(rgb_bytes))),
        (
          "halfFloatRgbaBase64",
          j_str(encode_base64(decoded.upload.upload_bytes)),
        ),
        ("exposure", j_num(decoded.source.exposure)),
        ("orientation", j_str(decoded.source.orientation.as_str())),
        ("clampedCount", j_int(decoded.source.clamp_stats.clamped_count)),
        ("refusal", j_null()),
      ]).stringify()
    }
  }
}

///|
/// 12. Validate and schedule a composable PostFX render graph via
/// `v5_postfx::compile_composable_post_graph` /
/// `validate_ordered_composable_graph`.
#export_name("v6_validate_post_graph_json")
pub fn v6_validate_post_graph_json(graph_json : String) -> String {
  let root = match parse_json_strict(graph_json) {
    Ok(j) =>
      match as_obj(j) {
        Some(o) => o
        None => return err_json("INVALID_POST_GRAPH", "graph JSON must be an object")
      }
    Err(e) => return err_json("INVALID_POST_GRAPH", e)
  }
  let backend : @v5p.RenderBackend = match opt_str(root, "backend", "webgpu") {
    "webgl2" | "WebGl2" => @v5p.WebGl2
    _ => @v5p.WebGpu
  }
  let width = opt_int(root, "width", 1280)
  let height = opt_int(root, "height", 720)
  let enforce_jitter = opt_bool(root, "enforceJitterCoherence", true)
  let preserve_order = opt_bool(root, "preserveOrder", false)
  let mut graph : @v5p.ComposablePostGraph = match
    opt_str(root, "preset", "") {
    "default_hdr" => {
      let sc_fmt = match
        parse_post_format(opt_str(root, "sceneColorFormat", "rgba16float")) {
        Ok(f) => f
        Err(e) => return err_json("INVALID_POST_GRAPH", e)
      }
      let pres_fmt = match
        parse_post_format(
          opt_str(root, "presentationFormat", "bgra8unorm-srgb"),
        ) {
        Ok(f) => f
        Err(e) => return err_json("INVALID_POST_GRAPH", e)
      }
      @v5p.ComposablePostGraph::default_hdr_graph(
        backend~,
        width~,
        height~,
        scene_color_format=sc_fmt,
        presentation_format=pres_fmt,
        temporal_jitter_enabled=opt_bool(root, "temporalJitterEnabled", false),
        bloom_enabled=opt_bool(root, "bloomEnabled", true),
        gtao_enabled=opt_bool(root, "gtaoEnabled", true),
        ssr_enabled=opt_bool(root, "ssrEnabled", false),
        dof_enabled=opt_bool(root, "dofEnabled", false),
        outline_enabled=opt_bool(root, "outlineEnabled", false),
        lut_enabled=opt_bool(root, "lutEnabled", false),
      )
    }
    "default_ldr_rgba8" => {
      let pres_fmt = match
        parse_post_format(opt_str(root, "presentationFormat", "rgba8unorm")) {
        Ok(f) => f
        Err(e) => return err_json("INVALID_POST_GRAPH", e)
      }
      @v5p.ComposablePostGraph::default_ldr_rgba8_graph(
        backend~,
        width~,
        height~,
        presentation_format=pres_fmt,
      )
    }
    _ => {
      let sc_fmt = match
        parse_post_format(opt_str(root, "sceneColorFormat", "rgba16float")) {
        Ok(f) => f
        Err(e) => return err_json("INVALID_POST_GRAPH", e)
      }
      let pres_fmt = match
        parse_post_format(
          opt_str(root, "presentationFormat", "bgra8unorm-srgb"),
        ) {
        Ok(f) => f
        Err(e) => return err_json("INVALID_POST_GRAPH", e)
      }
      let attachments : Array[@v5p.ComposableAttachmentDecl] = []
      match root.get("attachments") {
        Some(Array(aarr)) =>
          for aj in aarr {
            match parse_post_attachment(aj, width, height) {
              Ok(a) => attachments.push(a)
              Err(e) => return err_json("INVALID_POST_GRAPH", e)
            }
          }
        _ => ()
      }
      let passes : Array[@v5p.ComposablePassDecl] = []
      match root.get("passes") {
        Some(Array(parr)) =>
          for pj in parr {
            match parse_post_pass(pj) {
              Ok(p) => passes.push(p)
              Err(e) => return err_json("INVALID_POST_GRAPH", e)
            }
          }
        _ => ()
      }
      {
        backend,
        scene_color_format: sc_fmt,
        presentation_format: pres_fmt,
        width,
        height,
        temporal_jitter_enabled: opt_bool(root, "temporalJitterEnabled", false),
        jitter_offset_x: opt_num(root, "jitterOffsetX", 0.0),
        jitter_offset_y: opt_num(root, "jitterOffsetY", 0.0),
        attachments,
        passes,
      }
    }
  }
  match root.get("extraAttachments") {
    Some(Array(aarr)) =>
      for aj in aarr {
        match parse_post_attachment(aj, width, height) {
          Ok(a) => graph = graph.with_attachment(a)
          Err(e) => return err_json("INVALID_POST_GRAPH", e)
        }
      }
    _ => ()
  }
  match root.get("customPasses") {
    Some(Array(parr)) =>
      for pj in parr {
        match parse_post_pass(pj) {
          Ok(p) => graph = graph.with_custom_pass(p)
          Err(e) => return err_json("INVALID_POST_GRAPH", e)
        }
      }
    _ => ()
  }
  let res = if preserve_order {
    @v5p.validate_ordered_composable_graph(
      graph,
      enforce_jitter_coherence=enforce_jitter,
    )
  } else {
    @v5p.compile_composable_post_graph(
      graph,
      enforce_jitter_coherence=enforce_jitter,
    )
  }
  match res {
    Err(e) =>
      j_obj([
        ("ok", j_bool(false)),
        ("code", j_str(e.code())),
        ("error", j_str(repr(e))),
        ("bloomDrawCount", j_int(0)),
      ]).stringify()
    Ok(sched) => {
      let ordered_json : Array[@json.Json] = []
      for sp in sched.ordered_passes {
        ordered_json.push(
          j_obj([
            ("orderIndex", j_int(sp.order_index)),
            ("passId", j_str(sp.pass_id)),
            ("stage", j_str(sp.stage.label())),
            ("receivesSubpixelJitter", j_bool(sp.receives_subpixel_jitter)),
            ("appliesSrgbEncode", j_bool(sp.applies_srgb_encode)),
          ]),
        )
      }
      j_obj([
        ("ok", j_bool(true)),
        ("hdrEnabled", j_bool(sched.hdr_enabled)),
        ("totalPassCount", j_int(sched.total_pass_count)),
        ("bloomDrawCount", j_int(sched.bloom_pass_count)),
        ("bloomPassCount", j_int(sched.bloom_pass_count)),
        ("customPassCount", j_int(sched.custom_pass_count)),
        ("srgbEncodeCount", j_int(sched.srgb_encode_count)),
        (
          "pooledTransientSlotCount",
          j_int(sched.pooled_transient_slot_count),
        ),
        ("gpuTargetsAllocated", j_int(sched.gpu_targets_allocated)),
        ("scheduleSha256", j_str(sched.schedule_sha256)),
        (
          "jitterReport",
          j_obj([
            (
              "temporalJitterEnabled",
              j_bool(sched.jitter_report.temporal_jitter_enabled),
            ),
            ("jitterOffsetX", j_num(sched.jitter_report.jitter_offset_x)),
            ("jitterOffsetY", j_num(sched.jitter_report.jitter_offset_y)),
            (
              "opaqueJitterPropagated",
              j_bool(sched.jitter_report.opaque_jitter_propagated),
            ),
            (
              "transmissionJitterPropagated",
              j_bool(sched.jitter_report.transmission_jitter_propagated),
            ),
            (
              "reflectionJitterPropagated",
              j_bool(sched.jitter_report.reflection_jitter_propagated),
            ),
            ("coherent", j_bool(sched.jitter_report.coherent)),
          ]),
        ),
        ("orderedPasses", j_arr(ordered_json)),
      ]).stringify()
    }
  }
}

///|
/// 13. Atomic pre-GPU `FrameEnvelope` validator via
/// `v4_render::validate_frame_envelope` and ABI digest verification.
/// Guarantees `gpuCallsPermitted: 0` on every refusal before any GPU API call.
#export_name("v6_admit_frame_envelope_json")
pub fn v6_admit_frame_envelope_json(
  abi_digest : String,
  frame_rev : Int,
  expected_gen : Int,
  actual_gen : Int,
  arena_bytes : Int,
  spans_json : String,
) -> String {
  if !@v4r.is_valid_sha256_hex(abi_digest) ||
    !@v4r.sha256_full_digest_equal(abi_digest, @v5s.ABI_DESCRIPTOR_SHA256) {
    return j_obj([
      ("ok", j_bool(false)),
      ("code", j_str("ABI_DIGEST_MISMATCH")),
      (
        "error",
        j_str(
          "ABI digest mismatch: expected " +
          @v5s.ABI_DESCRIPTOR_SHA256 +
          ", got " +
          abi_digest,
        ),
      ),
      ("gpuCallsPermitted", j_int(0)),
      ("spanCount", j_int(0)),
      ("drawCount", j_int(0)),
    ]).stringify()
  }
  let parsed = match parse_json_strict(spans_json) {
    Ok(j) => j
    Err(e) =>
      return j_obj([
        ("ok", j_bool(false)),
        ("code", j_str("INVALID_SPANS_JSON")),
        ("error", j_str(e)),
        ("gpuCallsPermitted", j_int(0)),
        ("spanCount", j_int(0)),
        ("drawCount", j_int(0)),
      ]).stringify()
  }
  let (spans_raw, draws_raw, frame_index, device_live) = match parsed {
    Array(xs) => (xs, [], frame_rev, true)
    Object(m) => {
      let s_arr = match m.get("spans") {
        Some(Array(xs)) => xs
        _ => []
      }
      let d_arr = match m.get("draws") {
        Some(Array(xs)) => xs
        _ => []
      }
      (
        s_arr,
        d_arr,
        opt_int(m, "frameIndex", frame_rev),
        opt_bool(m, "deviceLive", true),
      )
    }
    _ =>
      return j_obj([
        ("ok", j_bool(false)),
        ("code", j_str("INVALID_SPANS_JSON")),
        ("error", j_str("spans_json must be an array or object")),
        ("gpuCallsPermitted", j_int(0)),
        ("spanCount", j_int(0)),
        ("drawCount", j_int(0)),
      ]).stringify()
  }
  let spans : Array[@v4r.BufferSpan] = []
  for sj in spans_raw {
    let sm = match as_obj(sj) {
      Some(o) => o
      None =>
        return j_obj([
          ("ok", j_bool(false)),
          ("code", j_str("INVALID_SPAN")),
          ("error", j_str("span entry must be a JSON object")),
          ("gpuCallsPermitted", j_int(0)),
          ("spanCount", j_int(0)),
          ("drawCount", j_int(0)),
        ]).stringify()
    }
    spans.push({
      dest_buffer_id: opt_int(sm, "destBufferId", 1),
      handle_gen: opt_int(sm, "handleGen", actual_gen),
      arena_offset: opt_int(sm, "arenaOffset", 0),
      byte_len: opt_int(sm, "byteLen", 0),
      align: opt_int(sm, "align", @v4r.V4_DEFAULT_SPAN_ALIGN),
      dest_offset: opt_int(sm, "destOffset", 0),
    })
  }
  let draw_cmds : Array[@v4r.DrawCommand] = []
  for dj in draws_raw {
    let dm = match as_obj(dj) {
      Some(o) => o
      None =>
        return j_obj([
          ("ok", j_bool(false)),
          ("code", j_str("INVALID_DRAW")),
          ("error", j_str("draw entry must be a JSON object")),
          ("gpuCallsPermitted", j_int(0)),
          ("spanCount", j_int(0)),
          ("drawCount", j_int(0)),
        ]).stringify()
    }
    draw_cmds.push({
      pipeline_id: opt_int(dm, "pipelineId", 1),
      vertex_buffer_id: opt_int(dm, "vertexBufferId", 1),
      index_buffer_id: opt_int(dm, "indexBufferId", 0),
      handle_gen: opt_int(dm, "handleGen", actual_gen),
      element_count: opt_int(dm, "elementCount", 3),
      instance_count: opt_int(dm, "instanceCount", 1),
    })
  }
  let envelope : @v4r.FrameEnvelope = {
    scene_revision: frame_rev,
    frame_index,
    renderer_gen: actual_gen,
    arena_gen: actual_gen,
    view_gen: actual_gen,
    spans,
    draw_cmds,
  }
  match
    @v4r.validate_frame_envelope(
      envelope,
      expected_gen,
      expected_gen,
      expected_gen,
      arena_bytes,
      device_live,
    ) {
    Err(e) =>
      j_obj([
        ("ok", j_bool(false)),
        ("code", j_str("FRAME_ENVELOPE_REFUSED")),
        ("error", j_str(repr(e))),
        ("gpuCallsPermitted", j_int(0)),
        ("spanCount", j_int(0)),
        ("drawCount", j_int(0)),
      ]).stringify()
    Ok(batch) => {
      let permitted = batch.writes.length() + batch.draw_cmds.length()
      j_obj([
        ("ok", j_bool(true)),
        ("gpuCallsPermitted", j_int(permitted)),
        ("hostCrossings", j_int(@v4r.PHASE0_HOST_CROSSINGS_PER_FRAME)),
        ("sceneRevision", j_int(batch.scene_revision)),
        ("frameIndex", j_int(batch.frame_index)),
        ("rendererGen", j_int(batch.renderer_gen)),
        ("spanCount", j_int(batch.writes.length())),
        ("drawCount", j_int(batch.draw_cmds.length())),
        ("abiDigest", j_str(@v5s.ABI_DESCRIPTOR_SHA256)),
      ]).stringify()
    }
  }
}

///|
/// 14. Atomically apply a scene edit batch via `v4_scene::apply_edit_batch` and
/// evaluate dirty transforms via `evaluate_dirty_transforms_detailed`, rolling
/// back the entire batch on cycle/invalid node and returning exact
/// `matrixMulCount`.
#export_name("v6_apply_scene_edit_batch_json")
pub fn v6_apply_scene_edit_batch_json(
  state_json : String,
  batch_json : String,
) -> String {
  let sm = match parse_json_strict(state_json) {
    Ok(j) =>
      match as_obj(j) {
        Some(o) => o
        None => return err_json("INVALID_STATE_JSON", "state_json must be an object")
      }
    Err(e) => return err_json("INVALID_STATE_JSON", e)
  }
  let revision = opt_int(sm, "revision", 1)
  let node_ids = opt_int_arr(sm, "nodeIds")
  let parent_indices = opt_int_arr(sm, "parentIndices")
  let local_trs : Array[@v4sc.Trs] = []
  match sm.get("localTrs") {
    Some(Array(tarr)) =>
      for tj in tarr {
        local_trs.push(parse_v4sc_trs(Some(tj)))
      }
    _ =>
      for _i = 0; _i < node_ids.length(); _i = _i + 1 {
        local_trs.push(@v4sc.Trs::identity())
      }
  }
  let initial_dirty = opt_bool(sm, "initialDirty", false)
  let snap : @v4sc.SceneSnapshot = {
    revision,
    node_ids,
    parent_indices,
    local_trs,
  }
  let graph = match @v4sc.SceneGraph::from_snapshot(snap) {
    Ok(g) => g
    Err(e) => return err_json("INVALID_SCENE_SNAPSHOT", repr(e))
  }
  if !initial_dirty {
    match graph.evaluate_dirty_transforms() {
      Ok(_) => ()
      Err(e) => return err_json("SCENE_WARMUP_FAILED", repr(e))
    }
  }
  let before_snap = graph.snapshot()
  let before_world = graph.cached_world_transforms()
  let batch_parsed = match parse_json_strict(batch_json) {
    Ok(j) => j
    Err(e) => return err_json("INVALID_BATCH_JSON", e)
  }
  let edits_raw = match batch_parsed {
    Array(xs) => xs
    Object(bm) =>
      match bm.get("edits") {
        Some(Array(xs)) => xs
        _ => return err_json("INVALID_BATCH_JSON", "edits array is required")
      }
    _ => return err_json("INVALID_BATCH_JSON", "batch_json must be an array or object")
  }
  let edits : Array[@v4sc.SceneEdit] = []
  for ej in edits_raw {
    let em = match as_obj(ej) {
      Some(o) => o
      None => return err_json("INVALID_EDIT", "edit entry must be an object")
    }
    let kind = opt_str(em, "op", opt_str(em, "kind", ""))
    match kind {
      "reparent" | "Reparent" => {
        let new_parent_id : Int? = match em.get("newParentId") {
          Some(Null) | None => None
          Some(v) => as_int(v)
        }
        edits.push(
          @v4sc.Reparent(node_id=opt_int(em, "nodeId", -1), new_parent_id~),
        )
      }
      "reparentByIndex" | "ReparentByIndex" =>
        edits.push(
          @v4sc.ReparentByIndex(
            node_idx=opt_int(em, "nodeIdx", -1),
            new_parent_idx=opt_int(em, "newParentIdx", -1),
          ),
        )
      "setLocalTrs" | "SetLocalTrs" =>
        edits.push(
          @v4sc.SetLocalTrs(
            node_id=opt_int(em, "nodeId", -1),
            trs=parse_v4sc_trs(em.get("trs")),
          ),
        )
      "addNode" | "AddNode" => {
        let parent_id : Int? = match em.get("parentId") {
          Some(Null) | None => None
          Some(v) => as_int(v)
        }
        edits.push(
          @v4sc.AddNode(
            node_id=opt_int(em, "nodeId", -1),
            parent_id~,
            trs=parse_v4sc_trs(em.get("trs")),
          ),
        )
      }
      _ => return err_json("INVALID_EDIT", "unknown scene edit op: " + kind)
    }
  }
  match @v4sc.apply_edit_batch(graph, edits) {
    Err(e) => {
      let rolled_back = @v4sc.verify_atomic_batch_rollback(
        before_snap,
        before_world,
        graph,
      )
      j_obj([
        ("ok", j_bool(false)),
        ("code", j_str("SCENE_EDIT_BATCH_ROLLED_BACK")),
        ("error", j_str(repr(e))),
        ("rolledBack", j_bool(rolled_back)),
        ("revision", j_int(graph.revision())),
        ("nodeCount", j_int(graph.node_count())),
        ("matrixMulCount", j_int(0)),
        ("recomputedCount", j_int(0)),
        ("state", snapshot_to_json(graph.snapshot())),
      ]).stringify()
    }
    Ok(new_rev) =>
      match graph.evaluate_dirty_transforms_detailed() {
        Err(e) => err_json("TRANSFORM_EVAL_FAILED", repr(e))
        Ok(report) => {
          let recomputed_json : Array[@json.Json] = []
          for idx in report.recomputed_node_indices {
            recomputed_json.push(j_int(idx))
          }
          let per_node_json : Array[@json.Json] = []
          for c in report.per_node_mul_counts {
            per_node_json.push(j_int(c))
          }
          let mats_json : Array[@json.Json] = []
          for mat in report.world_matrices {
            let entries : Array[@json.Json] = []
            for v in mat.m {
              entries.push(j_num(v))
            }
            mats_json.push(j_arr(entries))
          }
          j_obj([
            ("ok", j_bool(true)),
            ("rolledBack", j_bool(false)),
            ("revision", j_int(new_rev)),
            ("nodeCount", j_int(graph.node_count())),
            ("matrixMulCount", j_int(report.matrix_mul_count)),
            ("recomputedCount", j_int(report.recomputed_count)),
            ("recomputedNodeIndices", j_arr(recomputed_json)),
            ("perNodeMulCounts", j_arr(per_node_json)),
            ("worldMatrices", j_arr(mats_json)),
            ("state", snapshot_to_json(graph.snapshot())),
          ]).stringify()
        }
      }
  }
}

///|
/// 15. Extract frustum planes, cull AABB candidates, and deterministically sort
/// visible draws via `v4_scene::extract_frustum_planes`,
/// `cull_candidates_for_view`, and `sort_draw_items`.
#export_name("v6_cull_and_sort_json")
pub fn v6_cull_and_sort_json(
  view_proj_json : String,
  candidates_json : String,
) -> String {
  let vp_parsed = match parse_json_strict(view_proj_json) {
    Ok(j) => j
    Err(e) => return err_json("INVALID_VIEW_PROJ", e)
  }
  let (mat_arr, clip_backend, active_layer_mask) = match vp_parsed {
    Array(xs) => {
      let nums : Array[Double] = []
      for x in xs {
        match as_num(x) {
          Some(n) => nums.push(n)
          None => return err_json("INVALID_VIEW_PROJ", "matrix elements must be numbers")
        }
      }
      (nums, @v4sc.WebGpuZeroToOne, 0xFFFFFFFFU)
    }
    Object(m) => {
      let nums = opt_num_arr(m, "matrix")
      let cb : @v4sc.ClipDepthBackend = match opt_str(m, "backend", "webgpu") {
        "webgl2" | "opengl" | "OpenGlNegOneToOne" => @v4sc.OpenGlNegOneToOne
        _ => @v4sc.WebGpuZeroToOne
      }
      (nums, cb, opt_u32(m, "activeLayerMask", 0xFFFFFFFFU))
    }
    _ => return err_json("INVALID_VIEW_PROJ", "view_proj_json must be an array or object")
  }
  let vp = match @v4sc.Mat4::from_column_major(mat_arr) {
    Some(m) => m
    None =>
      return err_json(
        "INVALID_VIEW_PROJ",
        "view_proj matrix must contain 16 finite numbers",
      )
  }
  let frustum = match @v4sc.extract_frustum_planes(vp, clip_backend) {
    Ok(f) => f
    Err(e) => return err_json("FRUSTUM_EXTRACT_REFUSED", repr(e))
  }
  let cand_parsed = match parse_json_strict(candidates_json) {
    Ok(j) =>
      match as_arr(j) {
        Some(xs) => xs
        None => return err_json("INVALID_CANDIDATES", "candidates_json must be an array")
      }
    Err(e) => return err_json("INVALID_CANDIDATES", e)
  }
  let cull_candidates : Array[@v4sc.CullCandidate] = []
  let draw_items_by_id : Map[Int, @v4sc.DrawSortItem] = Map([])
  for idx = 0; idx < cand_parsed.length(); idx = idx + 1 {
    let cm = match as_obj(cand_parsed[idx]) {
      Some(o) => o
      None => return err_json("INVALID_CANDIDATE", "candidate entry must be an object")
    }
    let obj_id = opt_int(cm, "objectId", opt_int(cm, "id", idx + 1))
    let min_v = parse_v4sc_vec3(cm.get("min"), @v4sc.Vec3::new(-1.0, -1.0, -1.0))
    let max_v = parse_v4sc_vec3(cm.get("max"), @v4sc.Vec3::new(1.0, 1.0, 1.0))
    let bounds = match @v4sc.Aabb::new(min_v, max_v) {
      Ok(b) => b
      Err(e) => return err_json("INVALID_BOUNDS", repr(e))
    }
    let layer_mask = opt_u32(cm, "layerMask", 1U)
    cull_candidates.push({ object_id: obj_id, world_bounds: bounds, layer_mask })
    let pass_kind : @v4sc.DrawPassKind = match
      opt_str(cm, "passKind", "opaque") {
      "blended" | "transparent" | "Blended" => @v4sc.Blended
      _ => @v4sc.Opaque
    }
    draw_items_by_id[obj_id] = {
      stable_id: obj_id,
      pass_kind,
      view_depth: opt_num(cm, "viewDepth", 1.0),
      pipeline_key: opt_int(cm, "pipelineKey", 0),
      material_key: opt_int(cm, "materialKey", 0),
    }
  }
  let visible_ids = match
    @v4sc.cull_candidates_for_view(
      vp,
      clip_backend,
      cull_candidates,
      active_layer_mask~,
    ) {
    Ok(ids) => ids
    Err(e) => return err_json("CULL_REFUSED", repr(e))
  }
  let visible_draws : Array[@v4sc.DrawSortItem] = []
  for id in visible_ids {
    match draw_items_by_id.get(id) {
      Some(item) => visible_draws.push(item)
      None => ()
    }
  }
  let sorted = match @v4sc.sort_draw_items(visible_draws) {
    Ok(s) => s
    Err(e) => return err_json("SORT_REFUSED", repr(e))
  }
  let planes_json : Array[@json.Json] = []
  for p in frustum.planes {
    planes_json.push(
      j_obj([
        (
          "normal",
          j_arr([j_num(p.normal.x), j_num(p.normal.y), j_num(p.normal.z)]),
        ),
        ("d", j_num(p.d)),
      ]),
    )
  }
  let visible_ids_json : Array[@json.Json] = []
  for id in visible_ids {
    visible_ids_json.push(j_int(id))
  }
  let sorted_json : Array[@json.Json] = []
  for d in sorted {
    let pk = match d.pass_kind {
      @v4sc.Opaque => "opaque"
      @v4sc.Blended => "blended"
    }
    sorted_json.push(
      j_obj([
        ("stableId", j_int(d.stable_id)),
        ("passKind", j_str(pk)),
        ("viewDepth", j_num(d.view_depth)),
        ("pipelineKey", j_int(d.pipeline_key)),
        ("materialKey", j_int(d.material_key)),
      ]),
    )
  }
  j_obj([
    ("ok", j_bool(true)),
    ("planeCount", j_int(frustum.planes.length())),
    ("planes", j_arr(planes_json)),
    ("visibleIds", j_arr(visible_ids_json)),
    ("visibleCount", j_int(visible_ids.length())),
    ("culledCount", j_int(cull_candidates.length() - visible_ids.length())),
    ("sortedDraws", j_arr(sorted_json)),
  ]).stringify()
}

///|
/// 16. Classify a GPU adapter observation against strict hardware qualification
/// rules via `v5_webgpu_hw::classify_hardware_evidence`.
#export_name("v6_classify_adapter_json")
pub fn v6_classify_adapter_json(
  vendor : String,
  arch : String,
  desc : String,
  is_fallback : Bool,
  shaded_ok : Bool,
) -> String {
  let adapter_present = vendor != "" || arch != "" || desc != "" || is_fallback
  let adapter = @v5hw.AdapterObservation::new(
    adapter_present,
    adapter_present,
    Some(is_fallback),
    vendor,
    arch,
    "",
    desc,
  )
  let wgsl_execution = if shaded_ok {
    @v5hw.NativeWgslExecutionEvidence::shaded_complete()
  } else {
    @v5hw.NativeWgslExecutionEvidence::none()
  }
  let exec_id = "v6-bridge-adapter-qual"
  let gpu_model = if desc != "" {
    desc
  } else if vendor != "" && arch != "" {
    vendor + " " + arch
  } else {
    vendor
  }
  let host_graphics : @v5hw.HostGraphicsRecord? = if adapter_present &&
    shaded_ok &&
    gpu_model != "" {
    Some(
      @v5hw.HostGraphicsRecord::new(
        @v5hw.NativeHostProbe,
        exec_id,
        gpu_model,
        "native-host-driver",
        "webgpu",
      ),
    )
  } else {
    None
  }
  let input : @v5hw.QualificationInput = {
    execution_id: exec_id,
    requested_mode: @v5hw.HardwareWebGpuMode,
    adapter,
    wgsl_execution,
    webgl2: @v5hw.WebGl2Observation::none(),
    host_graphics,
    webgpu_explicitly_unsupported: !adapter_present,
  }
  let result = @v5hw.classify_hardware_evidence(input)
  let failed_json : Array[@json.Json] = []
  for r in result.failed_conditions {
    failed_json.push(j_str(repr(r)))
  }
  j_obj([
    ("ok", j_bool(true)),
    ("adapterClass", j_str(result.evidence_class.to_wire_string())),
    ("isHardware", j_bool(result.evidence_class.is_qualified_hardware())),
    ("hardwareVerdict", j_str(result.hardware_verdict.to_wire_string())),
    ("reason", j_str(repr(result.primary_reason))),
    ("failedConditions", j_arr(failed_json)),
  ]).stringify()
}

///|
/// 17. Return the exact pinned light/skin/morph/loader ABI constants directly
/// from `v5_shader` and `v4_render`.
#export_name("v6_light_abi_constants_json")
pub fn v6_light_abi_constants_json() -> String {
  j_obj([
    ("ok", j_bool(true)),
    ("headerBytes", j_int(@v5s.LIGHT_HEADER_BYTES)),
    ("recordStride", j_int(@v5s.LIGHT_RECORD_BYTES)),
    ("maxLights", j_int(@v5s.LIGHT_MAX_COUNT)),
    ("totalBytes", j_int(@v5s.LIGHT_BUFFER_TOTAL_BYTES)),
    ("firstRecordOffset", j_int(@v5s.LIGHT_FIRST_RECORD_OFFSET)),
    ("finalRecordOffset", j_int(@v5s.LIGHT_FINAL_RECORD_OFFSET)),
    ("maxJoints", j_int(@v5s.V6_MAX_JOINTS)),
    ("maxMorphTargets", j_int(@v5s.V6_MAX_MORPH_TARGETS)),
    (
      "eagerLoaderMaxBytes",
      j_int(@v4r.PHASE0_RELEASE_LOADER_BROTLI_LIMIT_BYTES),
    ),
    ("abiDigest", j_str(@v5s.ABI_DESCRIPTOR_SHA256)),
  ]).stringify()
}
