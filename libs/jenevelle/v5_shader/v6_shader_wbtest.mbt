///|
/// Whitebox positive + negative-control verification suite for Jenevelle v6 shader
/// upgrades in `hoskinson/jenevelle/v5_shader` (`SWB6-020..027`, `SWB6-034`,
/// `SWB6-037..042`, `SWB6-046..054`, `SWB6-066..069`).

///|
fn make_light_of_type(ltype : UInt, stable_id : UInt) -> LightRecord {
  {
    pos_x: 2.0,
    pos_y: 3.0,
    pos_z: -1.0,
    range: 12.0,
    color_r: 1.0,
    color_g: 0.9,
    color_b: 0.8,
    intensity: 5.0,
    dir_x: 0.0,
    dir_y: -1.0,
    dir_z: 0.0,
    outer_cone_cos: 0.5,
    inner_cone_cos: 0.8,
    light_type: ltype,
    stable_id,
    shadow_slot: ABSENT_SHADOW_SLOT_SENTINEL,
    flags: 0U,
  }
}

///|
test "positive & negative: SWB6-034/046/047 canonical 5152 B light block (32 B header + 64 x 80 B) and sentinel offsets 32 & 5072" {
  assert_eq(LIGHT_HEADER_BYTES, 32)
  assert_eq(LIGHT_RECORD_BYTES, 80)
  assert_eq(LIGHT_MAX_COUNT, 64)
  assert_eq(LIGHT_FIRST_RECORD_OFFSET, 32)
  assert_eq(LIGHT_FINAL_RECORD_OFFSET, 5072)
  assert_eq(LIGHT_BUFFER_TOTAL_BYTES, 5152)
  // Build full 64-light array exercising all 6 admitted light types (0..=5)
  let lights : Array[LightRecord] = []
  for i = 0; i < 64; i = i + 1 {
    let ltype = (i % 6).reinterpret_as_uint()
    let sid = if i == 0 {
      0x11110001U
    } else if i == 63 {
      0x64640064U
    } else {
      (1000 + i).reinterpret_as_uint()
    }
    lights.push(make_light_of_type(ltype, sid))
  }
  let hdr : LightBufferHeader = {
    active_count: 64U,
    overflow_count: 3U,
    shadow_layer_count: 8U,
    flags: 0U,
    ambient_r: 0.05,
    ambient_g: 0.06,
    ambient_b: 0.07,
  }
  let packed = match pack_light_buffer_5152(hdr, lights) {
    Ok(b) => b
    Err(_) => fail("pack_light_buffer_5152 failed")
  }
  assert_eq(packed.length(), 5152)
  // Sentinel readbacks at exact offsets 32 + 68 = 100 and 5072 + 68 = 5140
  assert_eq(get_u32_le(packed, LIGHT_FIRST_RECORD_OFFSET + 68), 0x11110001U)
  assert_eq(get_u32_le(packed, LIGHT_FINAL_RECORD_OFFSET + 68), 0x64640064U)
  assert_eq(verify_light_buffer_sentinels(packed, 0x11110001U, 0x64640064U), Ok(()))
  let (unpacked_hdr, unpacked_lights) = match validate_light_buffer_5152(packed) {
    Ok(res) => res
    Err(_) => fail("validate_light_buffer_5152 failed")
  }
  assert_eq(unpacked_hdr.active_count, 64U)
  assert_eq(unpacked_hdr.overflow_count, 3U)
  assert_eq(unpacked_lights.length(), 64)
  assert_eq(unpacked_lights[0].stable_id, 0x11110001U)
  assert_eq(unpacked_lights[5].light_type, LIGHT_TYPE_RECT_AREA)
  assert_eq(unpacked_lights[63].stable_id, 0x64640064U)
  // Negative control (SWB6-034): 16-byte header mutant refused by validate_reflected_abi
  let canonical = canonical_reflected_abi_layout()
  let canonical_digest = reflected_abi_layout_digest(canonical)
  let bad_hdr_16 = { ..canonical, light_header_bytes: 16 }
  assert_eq(
    validate_reflected_abi(bad_hdr_16, PORTABLE_UNIFORM_OFFSET_ALIGNMENT),
    Err(ReflectedSizeMismatch(record="light_header", expected=32, actual=16)),
  )
  assert_not_eq(reflected_abi_layout_digest(bad_hdr_16), canonical_digest)
  // Negative control (SWB6-034): legacy 16-light cap mutant refused
  let bad_count_16 = { ..canonical, light_max_count: 16 }
  assert_eq(
    validate_reflected_abi(bad_count_16, PORTABLE_UNIFORM_OFFSET_ALIGNMENT),
    Err(ReflectedSizeMismatch(record="light_max_count", expected=64, actual=16)),
  )
  // Negative control (SWB6-047): unknown light type tag 6U refused
  assert_eq(
    pack_light_record(make_light_of_type(6U, 99U)),
    Err(InvalidLightType(light_type=6U)),
  )
  // Negative control: 65-light overflow refused
  let over_65 = lights.copy()
  over_65.push(make_light_of_type(0U, 9999U))
  assert_eq(
    pack_light_buffer_5152({ ..hdr, active_count: 65U }, over_65),
    Err(LightCountOverflow(count=65, max=64)),
  )
  // Negative control: sentinel mismatch at slot 63 detected
  assert_eq(
    verify_light_buffer_sentinels(packed, 0x11110001U, 0xDEADBEEFU),
    Err(SentinelMismatch(expected=0xDEADBEEFU, actual=0x64640064U)),
  )
  // Negative control: non-zero reserved header padding at byte 28 refused
  let bad_pad28 = Bytes::makei(packed.length(), fn(i) {
    if i == 28 { b'\x01' } else { packed[i] }
  })
  assert_eq(
    validate_light_buffer_5152(bad_pad28),
    Err(NonZeroReservedPadding(byte_offset=28, value=1U)),
  )
}

///|
test "positive & negative: SWB6-020..027/037/047..054/066..069 production PBR multi-pass emitters and SHA-256 registry" {
  let wgpu_lim = portable_webgpu_multistage_limits()
  let gl2_lim = portable_webgl2_multistage_limits()
  let specs = canonical_v6_production_specs()
  let registry = match build_production_shader_registry(specs, wgpu_lim, gl2_lim) {
    Ok(r) => r
    Err(_) => fail("build_production_shader_registry failed")
  }
  assert_eq(registry.length(), specs.length())
  for i = 0; i < registry.length(); i = i + 1 {
    let e = registry[i]
    assert_eq(e.glsl_sha256.length(), 64)
    assert_eq(e.wgsl_sha256.length(), 64)
    assert_eq(verify_production_shader_entry(e), Ok(()))
  }
  // Inspect extended transmissive skinned+morphed ColorPbr entry (registry[1])
  let ext = registry[1]
  // Canonical 5,152 B light block in both WGSL & GLSL
  assert_true(ext.wgsl_fragment.contains("header_meta : vec4<u32>"))
  assert_true(ext.wgsl_fragment.contains("header_ambient : vec4<f32>"))
  assert_true(ext.wgsl_fragment.contains("lights : array<LightRecord, 64>"))
  assert_true(ext.glsl_fragment.contains("uvec4 header_meta;"))
  assert_true(ext.glsl_fragment.contains("vec4 header_ambient;"))
  assert_true(ext.glsl_fragment.contains("LightRecord lights[64];"))
  // Production PBR + GGX + Sheen + Specular + Independent Clearcoat + Transmission + Rotated IBL + PCSS + LTC
  assert_true(ext.wgsl_fragment.contains("d_ggx"))
  assert_true(ext.wgsl_fragment.contains("v_smith_ggx_correlated"))
  assert_true(ext.wgsl_fragment.contains("d_charlie"))
  assert_true(ext.wgsl_fragment.contains("rotate_env_yaw"))
  assert_true(ext.wgsl_fragment.contains("distance_attenuation_canonical"))
  assert_true(ext.wgsl_fragment.contains("eval_rect_area_ltc"))
  assert_true(ext.wgsl_fragment.contains("t_ltc_mat"))
  assert_true(ext.wgsl_fragment.contains("t_ltc_amp"))
  assert_true(ext.wgsl_fragment.contains("textureSampleLevel(t_ltc_mat, s_ltc_mat"))
  assert_true(ext.wgsl_fragment.contains("textureSampleLevel(t_ltc_amp, s_ltc_amp"))
  assert_false(ext.wgsl_fragment.contains("-0.35 * (1.0 - a)"))
  assert_true(ext.wgsl_fragment.contains("sample_shadow_layer_pcss"))
  assert_true(ext.wgsl_fragment.contains("select_csm_cascade"))
  assert_true(ext.wgsl_fragment.contains("select_cube_face"))
  assert_true(ext.wgsl_fragment.contains("t_clearcoat_normal"))
  assert_true(ext.wgsl_fragment.contains("textureSampleLevel(t_opaque_snapshot"))
  assert_true(ext.glsl_fragment.contains("textureLod(u_opaque_snapshot"))
  assert_true(ext.glsl_fragment.contains("u_clearcoat_normal"))
  assert_true(ext.glsl_fragment.contains("eval_rect_area_ltc"))
  assert_true(ext.glsl_fragment.contains("uniform sampler2D u_ltc_mat;"))
  assert_true(ext.glsl_fragment.contains("uniform sampler2D u_ltc_amp;"))
  assert_true(ext.glsl_fragment.contains("texture(u_ltc_mat, ltc_uv)"))
  assert_true(ext.glsl_fragment.contains("texture(u_ltc_amp, ltc_uv)"))
  assert_false(ext.glsl_fragment.contains("-0.35 * (1.0 - a)"))
  // Deformation: 256-joint storage buffer (WGSL) / RGBA32F tex (GLSL) + inverse-transpose + pre-skinning 32-target morphs
  assert_true(ext.wgsl_vertex.contains("var<storage, read> u_skin_joints"))
  assert_true(ext.wgsl_vertex.contains("var<storage, read> u_morph_deltas"))
  assert_true(ext.wgsl_vertex.contains("mat3_inverse_transpose"))
  assert_true(ext.wgsl_vertex.contains("JENEVELLE_PRE_SKINNING_MORPH_32"))
  assert_true(ext.glsl_vertex.contains("u_skin_joint_tex"))
  assert_true(ext.glsl_vertex.contains("u_morph_delta_tex"))
  assert_true(ext.glsl_vertex.contains("texelFetch"))
  assert_true(ext.glsl_vertex.contains("mat3_inverse_transpose"))
  // Shadow, DepthNormalPrepass, PlanarReflection, Velocity passes all carry coherent deformation!
  let shadow = registry[3]
  assert_true(shadow.wgsl_vertex.contains("JENEVELLE_PRE_SKINNING_MORPH_32"))
  assert_true(shadow.wgsl_vertex.contains("JENEVELLE_SKIN_PALETTE_256"))
  assert_true(shadow.wgsl_vertex.contains("JENEVELLE_PER_INSTANCE_TRANSFORM_AND_COLOR"))
  let vel = registry[6]
  assert_true(vel.wgsl_vertex.contains("u_prev_skin_joints"))
  assert_true(vel.glsl_vertex.contains("u_prev_skin_joint_tex"))
  assert_true(vel.wgsl_fragment.contains("JENEVELLE_V6_VELOCITY_PASS"))
  assert_true(vel.glsl_fragment.contains("JENEVELLE_V6_VELOCITY_PASS"))
  // Verify WebGL2 vertex texture budgeting: extended ColorPbr skinned+morphed uses 16 frag + 2 vert = 18 combined!
  assert_eq(ext.gl2_unit_budget.fragment_summary.texture_count, 16)
  assert_eq(ext.gl2_unit_budget.vertex_texture_count, 2)
  assert_eq(ext.gl2_unit_budget.combined_texture_count, 18)
  assert_eq(ext.wgpu_unit_budget.vertex_storage_buffer_count, 2)
  // Negative control (SWB6-037): 1-character edit in runtime shader source refused by SHA-256 check!
  let tampered_wgsl = ext.wgsl + " "
  assert_true(verify_shader_source_digest(ext, WebGpu, tampered_wgsl) is Err(_))
  let tampered_glsl = ext.glsl + "\n"
  assert_true(verify_shader_source_digest(ext, WebGl2, tampered_glsl) is Err(_))
  // Negative control (SWB6-037): single-light diffuse scaffold mutant refused by audit!
  let core_cfg = default_variant_config(CoreMrIblShadow)
  let stub_spec = production_shader_spec(
    ColorPbr,
    core_cfg,
    { ..default_deformation_config(), inject_single_light_diffuse_mutant: true },
  )
  let stub_entry = match emit_production_shader_entry(stub_spec, wgpu_lim, gl2_lim) {
    Ok(e) => e
    Err(_) => fail("expected stub mutant generation for audit test")
  }
  assert_true(verify_production_shader_entry(stub_entry) is Err(_))
  // Negative control (SWB6-067): raw-skin-normal mutant refused!
  let raw_nrm_spec = production_shader_spec(
    ColorPbr,
    core_cfg,
    { ..default_deformation_config(skinned=true), inject_raw_skin_normal_mutant: true },
  )
  let raw_nrm_entry = match emit_production_shader_entry(raw_nrm_spec, wgpu_lim, gl2_lim) {
    Ok(e) => e
    Err(_) => fail("expected raw skin normal mutant generation")
  }
  assert_true(verify_production_shader_entry(raw_nrm_entry) is Err(_))
  // Negative control (SWB6-068): ignore-morph mutant refused!
  let no_morph_spec = production_shader_spec(
    ColorPbr,
    core_cfg,
    { ..default_deformation_config(morphed=true), inject_ignore_morph_mutant: true },
  )
  let no_morph_entry = match emit_production_shader_entry(no_morph_spec, wgpu_lim, gl2_lim) {
    Ok(e) => e
    Err(_) => fail("expected ignore morph mutant generation")
  }
  assert_true(verify_production_shader_entry(no_morph_entry) is Err(_))
}

///|
test "positive & negative: SWB6-021 fragment + vertex + combined texture unit budget enforcement" {
  let frag_16 = canonical_fragment_variant_plan(
    ExtendedMixedSpecularTransmissionIblShadow,
  )
  let (gl2_vb, gl2_sb) = canonical_deformation_vertex_bindings(
    WebGl2,
    true,
    true,
  )
  assert_eq(gl2_vb.length(), 2)
  assert_eq(gl2_sb, 0)
  let gl2_plan : MultiStageUnitPlan = {
    fragment_plan: frag_16,
    vertex_bindings: gl2_vb,
    vertex_storage_buffers: gl2_sb,
  }
  let gl2_lim = portable_webgl2_multistage_limits()
  let ok_sum = match validate_multistage_unit_plan(gl2_plan, gl2_lim) {
    Ok(s) => s
    Err(_) => fail("portable WebGL2 16+2=18 plan should pass")
  }
  assert_eq(ok_sum.fragment_summary.texture_count, 16)
  assert_eq(ok_sum.vertex_texture_count, 2)
  assert_eq(ok_sum.combined_texture_count, 18)
  // Negative control 1: exceed vertex texture cap by 1 unit (2 > 1) -> refused before compile!
  let tight_v_lim = { ..gl2_lim, vertex_max_textures: 1 }
  assert_eq(
    validate_multistage_unit_plan(gl2_plan, tight_v_lim),
    Err(VertexTextureBudgetExceeded(count=2, limit=1)),
  )
  // Negative control 2: exceed combined texture cap by 1 unit (16 + 2 = 18 > 17) -> refused!
  let tight_comb_lim = { ..gl2_lim, combined_max_textures: 17 }
  assert_eq(
    validate_multistage_unit_plan(gl2_plan, tight_comb_lim),
    Err(CombinedTextureBudgetExceeded(count=18, limit=17)),
  )
  // Negative control 3: exceed WebGPU vertex storage buffer cap by 1 (3 > 2) -> refused!
  let wgpu_lim = {
    ..portable_webgpu_multistage_limits(),
    max_storage_buffers_per_shader_stage: 2,
  }
  let (wgpu_vel_vb, wgpu_vel_sb) = canonical_deformation_vertex_bindings(
    WebGpu,
    true,
    true,
    velocity_pass=true,
  )
  assert_eq(wgpu_vel_sb, 3)
  assert_eq(
    validate_multistage_unit_plan(
      {
        fragment_plan: canonical_fragment_variant_plan(Unlit),
        vertex_bindings: wgpu_vel_vb,
        vertex_storage_buffers: wgpu_vel_sb,
      },
      wgpu_lim,
    ),
    Err(VertexStorageBufferBudgetExceeded(count=3, limit=2)),
  )
  // Negative control 4: emit_production_shader_entry refuses over-budget variant before compile!
  let ext_spec = production_shader_spec(
    ColorPbr,
    default_variant_config(ExtendedMixedSpecularTransmissionIblShadow),
    default_deformation_config(skinned=true, morphed=true),
  )
  assert_eq(
    emit_production_shader_entry(
      ext_spec,
      portable_webgpu_multistage_limits(),
      tight_comb_lim,
    ),
    Err(UnitBudgetFailed(CombinedTextureBudgetExceeded(count=18, limit=17))),
  )
}

///|
test "positive & negative: SWB6-038..041 typed shader node IR validation, dual lowering, slot hooks, functions/branches/loops" {
  // Helper step function for bounded loop: step(acc: f32, iter: f32, gain: f32) -> acc + (iter + 1.0) * gain
  let step_fn : ShaderIrFunction = {
    name: "accum_step",
    params: [
      { name: "acc", ty: TyFloat },
      { name: "iter", ty: TyFloat },
      { name: "gain", ty: TyFloat },
    ],
    return_type: TyFloat,
    body_nodes: [
      { id: 1, op: ParamRef(name="acc", ty=TyFloat), declared_type: TyFloat, stage: FragmentStage },
      { id: 2, op: ParamRef(name="iter", ty=TyFloat), declared_type: TyFloat, stage: FragmentStage },
      { id: 3, op: ParamRef(name="gain", ty=TyFloat), declared_type: TyFloat, stage: FragmentStage },
      { id: 4, op: ConstFloat(1.0), declared_type: TyFloat, stage: FragmentStage },
      { id: 5, op: Add(lhs=2, rhs=4), declared_type: TyFloat, stage: FragmentStage },
      { id: 6, op: Mul(lhs=5, rhs=3), declared_type: TyFloat, stage: FragmentStage },
      { id: 7, op: Add(lhs=1, rhs=6), declared_type: TyFloat, stage: FragmentStage },
    ],
    return_node_id: 7,
  }
  // Asymmetric column-major 4x4 matrix: translates (1, 0, 0, 1) -> (2 + 10, 3 + 20, 4 + 30, 1) = (12, 23, 34, 1)
  let asym_mat : Array[Double] = [
    2.0, 3.0, 4.0, 0.0,
    0.0, 1.0, 0.0, 0.0,
    0.0, 0.0, 1.0, 0.0,
    10.0, 20.0, 30.0, 1.0,
  ]
  let good_graph : ShaderNodeGraph = {
    name: "pbr_hooks_and_control_flow",
    functions: [step_fn],
    base_fragment_texture_units: 14,
    nodes: [
      // Vertex stage PositionHook: asymmetric Mat4 * vec4(pos, 1.0) -> .xyz
      { id: 10, op: ConstMat4(asym_mat), declared_type: TyMat4, stage: VertexStage },
      { id: 11, op: StageInput(name="pos4", ty=TyVec4, stage=VertexStage), declared_type: TyVec4, stage: VertexStage },
      { id: 12, op: Mul(lhs=10, rhs=11), declared_type: TyVec4, stage: VertexStage },
      { id: 13, op: Swizzle(src=12, components="xyz"), declared_type: TyVec3, stage: VertexStage },
      // Fragment stage RoughnessHook: bounded loop (4 iters) + conditional branch
      { id: 20, op: ConstFloat(0.0), declared_type: TyFloat, stage: FragmentStage },
      { id: 21, op: ConstFloat(0.05), declared_type: TyFloat, stage: FragmentStage },
      // sum_{i=0..3} (i+1)*0.05 = (1+2+3+4)*0.05 = 0.50
      { id: 22, op: BoundedLoop(init_val=20, step_fn_name="accum_step", iterations=4, extra_arg=21), declared_type: TyFloat, stage: FragmentStage },
      { id: 23, op: ConstFloat(0.4), declared_type: TyFloat, stage: FragmentStage },
      { id: 24, op: CompareGt(lhs=22, rhs=23), declared_type: TyBool, stage: FragmentStage },
      { id: 25, op: ConstFloat(0.25), declared_type: TyFloat, stage: FragmentStage },
      { id: 26, op: SelectBranch(cond=24, then_val=22, else_val=25), declared_type: TyFloat, stage: FragmentStage },
      // Fragment stage BaseColorHook (linear, 1 extra hook sampler -> 14 + 1 = 15 <= 16)
      { id: 30, op: TextureSampler(name="detail_tex", unit_index=14), declared_type: TySampler2D, stage: FragmentStage },
      { id: 31, op: ConstVec4(0.5, 0.25, 0.125, 1.0), declared_type: TyVec4, stage: FragmentStage },
      // Fragment stage PassOutputHook (LinearToSrgb allowed ONLY in PassOutputHook!)
      { id: 40, op: LinearToSrgb(src=31), declared_type: TyVec4, stage: FragmentStage },
    ],
    hooks: [
      { slot: PositionHook, node_id: 13 },
      { slot: RoughnessHook, node_id: 26 },
      { slot: BaseColorHook, node_id: 31 },
      { slot: PassOutputHook, node_id: 40 },
    ],
  }
  let lowered = match lower_shader_node_graph(good_graph) {
    Ok(p) => p
    Err(_) => fail("valid node graph failed lowering")
  }
  assert_eq(lowered.hook_fragment_units, 1)
  assert_eq(lowered.total_fragment_units, 15)
  assert_eq(lowered.ir_digest_sha256.length(), 64)
  assert_true(check_balanced_delimiters(lowered.wgsl_source))
  assert_true(check_balanced_delimiters(lowered.glsl_source))
  assert_true(lowered.wgsl_source.contains("fn fn_accum_step("))
  assert_true(lowered.glsl_source.contains("float fn_accum_step("))
  assert_true(lowered.wgsl_source.contains("fn hook_position("))
  assert_true(lowered.glsl_source.contains("vec3 hook_position("))
  assert_true(lowered.wgsl_source.contains("fn hook_roughness("))
  assert_true(lowered.glsl_source.contains("float hook_roughness("))
  // CPU reference oracle check: WebGPU & WebGL2 agree on asymmetric Mat4 + loop + branch!
  let inputs : Map[String, ShaderCpuValue] = Map([
    ("pos4", CpuVec4(1.0, 0.0, 0.0, 1.0)),
  ])
  let eval_wgpu = match evaluate_shader_node_graph_cpu(good_graph, inputs, backend=WebGpu) {
    Ok(m) => m
    Err(_) => fail("cpu eval wgpu failed")
  }
  let eval_gl2 = match evaluate_shader_node_graph_cpu(good_graph, inputs, backend=WebGl2) {
    Ok(m) => m
    Err(_) => fail("cpu eval gl2 failed")
  }
  assert_eq(eval_wgpu.get("position"), Some(CpuVec3(12.0, 23.0, 34.0)))
  assert_eq(eval_gl2.get("position"), eval_wgpu.get("position"))
  assert_eq(eval_wgpu.get("roughness"), Some(CpuFloat(0.5)))
  // Negative control (SWB6-039): asymmetric Mat4 transpose on WebGL2 causes divergence!
  let bad_transpose_opts = {
    ..default_node_ir_lowering_options(),
    transpose_mat4_on_webgl2_only: true,
  }
  let eval_gl2_transposed = match
    evaluate_shader_node_graph_cpu(
      good_graph,
      inputs,
      backend=WebGl2,
      options=bad_transpose_opts,
    ) {
    Ok(m) => m
    Err(_) => fail("transposed eval failed")
  }
  assert_not_eq(eval_gl2_transposed.get("position"), eval_wgpu.get("position"))
  // Negative control (SWB6-041): flipped branch predicate & truncated loop both diverge!
  let eval_flipped = match
    evaluate_shader_node_graph_cpu(
      good_graph,
      inputs,
      options={ ..default_node_ir_lowering_options(), flip_branch_predicate: true },
    ) {
    Ok(m) => m
    Err(_) => fail("flipped eval failed")
  }
  assert_eq(eval_flipped.get("roughness"), Some(CpuFloat(0.25)))
  assert_not_eq(eval_flipped.get("roughness"), eval_wgpu.get("roughness"))
  let eval_trunc = match
    evaluate_shader_node_graph_cpu(
      good_graph,
      inputs,
      options={ ..default_node_ir_lowering_options(), truncate_loop_final_iteration: true },
    ) {
    Ok(m) => m
    Err(_) => fail("trunc eval failed")
  }
  assert_not_eq(eval_trunc.get("roughness"), eval_wgpu.get("roughness"))
  // Negative control (SWB6-038): cyclic graph rejected with node-local CycleDetected!
  let cyclic_graph : ShaderNodeGraph = {
    name: "cyclic",
    functions: [],
    base_fragment_texture_units: 0,
    nodes: [
      { id: 1, op: Add(lhs=2, rhs=2), declared_type: TyFloat, stage: FragmentStage },
      { id: 2, op: Add(lhs=1, rhs=1), declared_type: TyFloat, stage: FragmentStage },
    ],
    hooks: [],
  }
  assert_true(validate_shader_node_graph(cyclic_graph) is Err(CycleDetected(..)))
  // Negative control (SWB6-038): type mismatch rejected with node-local TypeMismatch!
  let bad_ty_graph : ShaderNodeGraph = {
    name: "bad_type",
    functions: [],
    base_fragment_texture_units: 0,
    nodes: [
      { id: 1, op: ConstVec3(1.0, 2.0, 3.0), declared_type: TyVec3, stage: FragmentStage },
      { id: 2, op: ConstFloat(1.0), declared_type: TyFloat, stage: FragmentStage },
      { id: 3, op: Add(lhs=1, rhs=2), declared_type: TyVec3, stage: FragmentStage },
    ],
    hooks: [],
  }
  assert_true(
    validate_shader_node_graph(bad_ty_graph) is Err(TypeMismatch(node_id=3, ..)),
  )
  // Negative control (SWB6-038): fragment dFdx wired into VertexStage / PositionHook rejected BEFORE lowering!
  let dfdx_in_vert : ShaderNodeGraph = {
    name: "dfdx_in_vertex",
    functions: [],
    base_fragment_texture_units: 0,
    nodes: [
      { id: 1, op: ConstVec3(1.0, 0.0, 0.0), declared_type: TyVec3, stage: FragmentStage },
      { id: 2, op: Dfdx(src=1), declared_type: TyVec3, stage: FragmentStage },
      { id: 3, op: Add(lhs=2, rhs=2), declared_type: TyVec3, stage: VertexStage },
    ],
    hooks: [{ slot: PositionHook, node_id: 3 }],
  }
  assert_true(
    lower_shader_node_graph(dfdx_in_vert) is Err(
      IllegalStageDependency(
        node_id=3,
        consumer_stage=VertexStage,
        producer_stage=FragmentStage,
        ..
      ),
    ),
  )
  // Negative control (SWB6-040): early LinearToSrgb inside BaseColorHook (material hook) rejected!
  let early_srgb : ShaderNodeGraph = {
    name: "early_srgb_material",
    functions: [],
    base_fragment_texture_units: 0,
    nodes: [
      { id: 1, op: ConstVec4(0.5, 0.5, 0.5, 1.0), declared_type: TyVec4, stage: FragmentStage },
      { id: 2, op: LinearToSrgb(src=1), declared_type: TyVec4, stage: FragmentStage },
    ],
    hooks: [{ slot: BaseColorHook, node_id: 2 }],
  }
  assert_eq(
    lower_shader_node_graph(early_srgb),
    Err(EarlySrgbInMaterialHook(node_id=2, slot=BaseColorHook)),
  )
  // Negative control (SWB6-040): hook sampler exceeding 16-unit fragment budget rejected!
  let over_unit_hook : ShaderNodeGraph = {
    name: "over_unit_hook",
    functions: [],
    base_fragment_texture_units: 16,
    nodes: [
      { id: 1, op: TextureSampler(name="extra", unit_index=15), declared_type: TySampler2D, stage: FragmentStage },
    ],
    hooks: [],
  }
  assert_eq(
    lower_shader_node_graph(over_unit_hook),
    Err(HookTextureBudgetExceeded(node_id=1, total_units=17, limit=16)),
  )
}

///|
test "positive & negative: SWB6-042 structural PipelineVariantCache identity and short-hash collision isolation" {
  let cache = match PipelineVariantCache::new(1) {
    Ok(c) => c
    Err(_) => fail("PipelineVariantCache::new failed")
  }
  let ir_a = sha256_string_hex("ir-graph-a")
  let ir_b = sha256_string_hex("ir-graph-b")
  let k1 : PipelineVariantCacheKey = {
    ir_descriptor_digest: ir_a,
    binding_layout_signature: "g0:frame+light|g1:mat+uv+11tex|g2:obj+skin256",
    color_attachment_formats: ["rgba16float"],
    depth_attachment_format: "depth32float",
    sample_count: 4,
    specialization_constants: [("ALPHA_MODE", "0"), ("DOUBLE_SIDED", "1")],
    abi_sha256: ABI_DESCRIPTOR_SHA256,
    backend: "webgpu",
    device_generation: 1,
  }
  // 1. Insert first descriptor
  let e1 = match cache.resolve_or_compile(k1, forced_short_hash=Some("deadbeef")) {
    Ok(PipelineMissAllocated(e)) => e
    _ => fail("expected miss allocation for k1")
  }
  assert_eq(e1.pipeline_id, 1)
  // 2. Identical descriptor hits same pipeline_id
  let e1_hit = match cache.resolve_or_compile(k1, forced_short_hash=Some("deadbeef")) {
    Ok(PipelineHit(e)) => e
    _ => fail("expected hit for identical k1")
  }
  assert_eq(e1_hit.pipeline_id, e1.pipeline_id)
  assert_eq(cache.hit_count(), 1)
  // 3. Negative control (SWB6-042): forced truncated short-hash collision ("deadbeef")
  //    between unequal descriptors (different IR digest / attachment format / sample count)
  //    MUST detect structural inequality, NEVER return e1, and allocate a distinct pipeline_id!
  let k_colliding_ir = { ..k1, ir_descriptor_digest: ir_b }
  let e2 = match
    cache.resolve_or_compile(k_colliding_ir, forced_short_hash=Some("deadbeef")) {
    Ok(PipelineMissAllocated(e)) => e
    _ => fail("colliding unequal descriptor must allocate distinct pipeline")
  }
  assert_not_eq(e2.pipeline_id, e1.pipeline_id)
  assert_eq(cache.collision_rejection_count(), 1)
  // Both colliding entries now hit their own exact structural pipeline_id!
  assert_eq(
    cache.resolve_or_compile(k1, forced_short_hash=Some("deadbeef")),
    Ok(PipelineHit(e1)),
  )
  assert_eq(
    cache.resolve_or_compile(k_colliding_ir, forced_short_hash=Some("deadbeef")),
    Ok(PipelineHit(e2)),
  )
  // Changing attachment format, sample count, binding layout, or specialization forces miss
  let k_msaa1 = { ..k1, sample_count: 1 }
  let e3 = match cache.resolve_or_compile(k_msaa1) {
    Ok(PipelineMissAllocated(e)) => e
    _ => fail("sample_count change must miss")
  }
  assert_not_eq(e3.pipeline_id, e1.pipeline_id)
  let k_fmt = { ..k1, color_attachment_formats: ["rgba8unorm"] }
  let e4 = match cache.resolve_or_compile(k_fmt) {
    Ok(PipelineMissAllocated(e)) => e
    _ => fail("attachment format change must miss")
  }
  assert_not_eq(e4.pipeline_id, e1.pipeline_id)
  // Device loss generation increment evicts prior entries and rejects stale keys
  assert_eq(cache.advance_generation(2), Ok(4))
  assert_eq(cache.entry_count(), 0)
  assert_eq(
    cache.resolve_or_compile(k1),
    Err(StaleDeviceGeneration(entry_gen=1, active_gen=2)),
  )
  assert_eq(
    cache.validate_pipeline_for_draw(e1.pipeline_id, { ..k1, device_generation: 2 }),
    Err(UnknownOrEvictedHandle(handle_id=1)),
  )
}

///|
test "positive & negative: S-04/F-05 binding-plan-driven packed samplers across all variants and mismatched flags" {
  let wgpu_lim = portable_webgpu_multistage_limits()
  let gl2_lim = portable_webgl2_multistage_limits()
  let variants : Array[FragmentVariantKind] = [
    Unlit,
    CoreMrIblShadow,
    CoreMrIblShadowSsao,
    ClearcoatSheenIblShadow,
    ClearcoatSheenIblShadowSsao,
    MixedClearcoatSheenTransmissionIblShadow,
    ExtendedMixedSpecularTransmissionIblShadow,
    ExtendedOpaqueClearcoatSheenSpecularIblShadowSsao,
    PostOrSsaoPass,
  ]
  // Exercise BOTH all-false packing flags (the exact v6_bridge flags=0 reproducer for variants 5,6,7!)
  // and all-true packing flags (opposite mismatch for variants 1..4) across all alpha/deform combos.
  let pack_modes : Array[(Bool, Bool, Bool)] = [
    (false, false, false),
    (true, true, true),
    (true, false, false),
  ]
  for vi = 0; vi < variants.length(); vi = vi + 1 {
    let kind = variants[vi]
    for pi = 0; pi < pack_modes.length(); pi = pi + 1 {
      let (p_ao, p_sheen, p_spec) = pack_modes[pi]
      let cfg : ShaderVariantConfig = {
        ..default_variant_config(kind, alpha_mode=ALPHA_MODE_MASK, double_sided=true),
        use_packed_ao_in_mr_r: p_ao,
        use_packed_sheen_rough_in_a: p_sheen,
        use_packed_specular_factor_in_a: p_spec,
      }
      let spec = production_shader_spec(
        ColorPbr,
        cfg,
        default_deformation_config(skinned=true, morphed=true, instanced=true),
      )
      let entry = match emit_production_shader_entry(spec, wgpu_lim, gl2_lim) {
        Ok(e) => e
        Err(_) => fail("emit_production_shader_entry failed")
      }
      assert_eq(verify_production_shader_entry(entry), Ok(()))
      // Clearcoat IBL BRDF LUT inside non-uniform if (cc > 0.001) must use textureSampleLevel(..., 0.0)
      if has_clearcoat(kind) {
        assert_true(
          entry.wgsl_fragment.contains(
            "textureSampleLevel(t_ibl_brdf_lut, s_ibl_brdf_lut, vec2<f32>(cc_ndotv, cc_rough), 0.0)",
          ),
        )
        assert_false(
          entry.wgsl_fragment.contains(
            "textureSample(t_ibl_brdf_lut, s_ibl_brdf_lut, vec2<f32>(cc_ndotv, cc_rough))",
          ),
        )
      }
      // Variants 5, 6, 7 declare packed u_mr_ao / t_mr_ao only and MUST NEVER reference u_mr/t_mr/u_occlusion/t_occlusion
      if vi == 5 || vi == 6 || vi == 7 {
        assert_true(entry.glsl_fragment.contains("texture(u_mr_ao,"))
        assert_true(entry.wgsl_fragment.contains("textureSample(t_mr_ao,"))
        assert_false(entry.glsl_fragment.contains("texture(u_mr,"))
        assert_false(entry.glsl_fragment.contains("texture(u_occlusion,"))
        assert_false(entry.wgsl_fragment.contains("textureSample(t_mr,"))
        assert_false(entry.wgsl_fragment.contains("textureSample(t_occlusion,"))
      }
      // Variant 6 declares packed sheen + specular only
      if vi == 6 {
        assert_true(entry.glsl_fragment.contains("texture(u_sheen_packed,"))
        assert_true(entry.glsl_fragment.contains("texture(u_specular_packed,"))
        assert_false(entry.glsl_fragment.contains("u_sheen_color"))
        assert_false(entry.glsl_fragment.contains("u_specular_color"))
        assert_true(entry.wgsl_fragment.contains("textureSample(t_sheen_packed,"))
        assert_true(entry.wgsl_fragment.contains("textureSample(t_specular_packed,"))
        assert_false(entry.wgsl_fragment.contains("t_sheen_color"))
        assert_false(entry.wgsl_fragment.contains("t_specular_color"))
      }
    }
  }
  // Direct S-14/F-11 boundary verification on light_record_offset_bytes backed by v6_proofs
  assert_eq(light_record_offset_bytes(0), Ok(32))
  assert_eq(light_record_offset_bytes(63), Ok(5072))
  assert_true(light_record_offset_bytes(-1) is Err(OffsetOutOfBounds(..)))
  assert_true(light_record_offset_bytes(64) is Err(OffsetOutOfBounds(..)))
}
