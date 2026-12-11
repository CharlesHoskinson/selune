///|
/// Blackbox end-to-end integration test suite coupling `hoskinson/jenevelle/v5_material`
/// directly with `N02-B`'s `hoskinson/jenevelle/v5_shader` canonical binary packer,
/// validator, and dual WGSL / GLSL ES 3.00 shader program generators (`N01-B2`:
/// `SWB5-001`..`SWB5-003`, `SWB5-005`..`SWB5-008`, `SWB5-010`).
///
/// Runs identically on `js`, `native`, and `wasm-gc`.

///|
fn map_variant_kind(
  key : @v5_material.MaterialVariantKey,
) -> @v5_shader.FragmentVariantKind {
  match key.variant_name {
    "unlit" => @v5_shader.FragmentVariantKind::Unlit
    "core_mr_ibl_shadow" => @v5_shader.FragmentVariantKind::CoreMrIblShadow
    "core_mr_ibl_shadow_ssao" =>
      @v5_shader.FragmentVariantKind::CoreMrIblShadowSsao
    "clearcoat_sheen_ibl_shadow" =>
      @v5_shader.FragmentVariantKind::ClearcoatSheenIblShadow
    "clearcoat_sheen_ibl_shadow_ssao" =>
      @v5_shader.FragmentVariantKind::ClearcoatSheenIblShadowSsao
    "mixed_clearcoat_sheen_transmission_ibl_shadow" =>
      @v5_shader.FragmentVariantKind::MixedClearcoatSheenTransmissionIblShadow
    "extended_mixed_specular_transmission_ibl_shadow" =>
      @v5_shader.FragmentVariantKind::ExtendedMixedSpecularTransmissionIblShadow
    "extended_opaque_clearcoat_sheen_specular_ibl_shadow_ssao" =>
      @v5_shader.FragmentVariantKind::ExtendedOpaqueClearcoatSheenSpecularIblShadowSsao
    _ => @v5_shader.FragmentVariantKind::CoreMrIblShadow
  }
}

///|
/// Round-trips a compiled `@v5_material.CompiledMaterialRecord` through
/// `@v5_shader.validate_material_ubo_bytes`, `@v5_shader.pack_material_ubo`,
/// `@v5_shader.validate_uv_table_bytes`, `@v5_shader.pack_uv_table`, AND generates
/// + audits BOTH WebGPU WGSL and WebGL2 GLSL ES 3.00 shader programs!
fn verify_material_with_produced_shaders(
  rec : @v5_material.CompiledMaterialRecord,
  skinned? : Bool = false,
) -> (@v5_shader.GeneratedShaderProgram, @v5_shader.GeneratedShaderProgram) raise {
  // 1. Validate 256 B material UBO bytes through N02's v5_shader validator & re-packer.
  let shader_ubo = match @v5_shader.validate_material_ubo_bytes(rec.ubo_bytes) {
    Err(_) => fail("v5_shader rejected v5_material UBO bytes")
    Ok(u) => u
  }
  let repacked_ubo = match @v5_shader.pack_material_ubo(shader_ubo) {
    Err(_) => fail("v5_shader re-pack UBO failed")
    Ok(b) => b
  }
  assert_eq(repacked_ubo, rec.ubo_bytes)
  assert_eq(@v5_shader.sha256_bytes_hex(repacked_ubo), rec.ubo_sha256)
  // 2. Validate <= 672 B UV table bytes through N02's v5_shader validator & re-packer.
  if rec.uv_table_bytes.length() > 0 {
    let shader_uvs = match @v5_shader.validate_uv_table_bytes(rec.uv_table_bytes) {
      Err(_) => fail("v5_shader rejected v5_material UV bytes")
      Ok(es) => es
    }
    let repacked_uvs = match @v5_shader.pack_uv_table(shader_uvs) {
      Err(_) => fail("v5_shader re-pack UV table failed")
      Ok(b) => b
    }
    assert_eq(repacked_uvs, rec.uv_table_bytes)
    assert_eq(@v5_shader.sha256_bytes_hex(repacked_uvs), rec.uv_table_sha256)
  }
  // 3. Generate & audit BOTH WGSL (WebGPU) and GLSL ES 3.00 (WebGL2) shader programs.
  let kind = map_variant_kind(rec.variant_key)
  let base_cfg = @v5_shader.default_variant_config(
    kind,
    alpha_mode=rec.variant_key.alpha_mode.as_u32(),
    double_sided=rec.variant_key.double_sided,
    skinned~,
  )
  let cfg : @v5_shader.ShaderVariantConfig = {
    ..base_cfg,
    use_packed_ao_in_mr_r: rec.variant_key.requires_packed_ao_in_mr_r,
    use_packed_sheen_rough_in_a: rec.variant_key.requires_packed_sheen_in_color_a,
    use_packed_specular_factor_in_a: rec.variant_key.requires_packed_specular_in_color_a,
  }
  let wgpu_limits = @v5_shader.portable_webgpu_stage_limits()
  let gl_limits = @v5_shader.portable_webgl2_stage_limits()
  let wgsl = match
    @v5_shader.generate_shader_program(@v5_shader.BackendApi::WebGpu, cfg, wgpu_limits) {
    Err(_) => fail("WGSL shader generation failed")
    Ok(p) => p
  }
  let glsl = match
    @v5_shader.generate_shader_program(@v5_shader.BackendApi::WebGl2, cfg, gl_limits) {
    Err(_) => fail("GLSL ES 3.00 shader generation failed")
    Ok(p) => p
  }
  let wgpu_audit = match
    @v5_shader.verify_generated_shader_program(wgsl, wgpu_limits) {
    Err(_) => fail("WGSL audit failed")
    Ok(r) => r
  }
  let gl_audit = match
    @v5_shader.verify_generated_shader_program(glsl, gl_limits) {
    Err(_) => fail("GLSL audit failed")
    Ok(r) => r
  }
  assert_true(wgpu_audit.texture_count <= @v5_shader.FRAGMENT_MAX_TEXTURES)
  assert_true(wgpu_audit.sampler_count <= @v5_shader.FRAGMENT_MAX_SAMPLERS)
  assert_true(gl_audit.texture_count <= @v5_shader.FRAGMENT_MAX_TEXTURES)
  assert_true(gl_audit.sampler_count <= @v5_shader.FRAGMENT_MAX_SAMPLERS)
  assert_eq(wgpu_audit.variant_name, gl_audit.variant_name)
  (wgsl, glsl)
}

///|
test "N01-B2 SWB5-001 integrated: metallic-roughness glTF fixture + default sibling coupled with v5_shader WGSL/GLSL" {
  let doc_full =
    "{\"samplers\":[{}],\"textures\":[{\"sampler\":0},{\"sampler\":0},{\"sampler\":0},{\"sampler\":0},{\"sampler\":0}]," +
    "\"materials\":[{" +
    "\"name\":\"mr-core\"," +
    "\"pbrMetallicRoughness\":{" +
    "\"baseColorFactor\":[0.8,0.5,0.2,1.0]," +
    "\"metallicFactor\":0.75,\"roughnessFactor\":0.25," +
    "\"baseColorTexture\":{\"index\":0},\"metallicRoughnessTexture\":{\"index\":1}}," +
    "\"normalTexture\":{\"index\":2,\"scale\":1.2}," +
    "\"occlusionTexture\":{\"index\":3,\"strength\":0.8}," +
    "\"emissiveFactor\":[0.1,0.2,0.3],\"emissiveTexture\":{\"index\":4}}," +
    "{}]}"
  let ir_full = match @v5_material.decode_gltf_material_json(doc_full, 0) {
    Err(e) => fail("decode mr-core failed: " + e.message)
    Ok(m) => m
  }
  let ir_def = match @v5_material.decode_gltf_material_json(doc_full, 1) {
    Err(e) => fail("decode default sibling failed: " + e.message)
    Ok(m) => m
  }
  let rec_full = match @v5_material.compile_material_record(ir_full) {
    Err(e) => fail("compile mr-core failed: " + e.message)
    Ok(r) => r
  }
  let rec_def = match @v5_material.compile_material_record(ir_def) {
    Err(e) => fail("compile default sibling failed: " + e.message)
    Ok(r) => r
  }
  let (wgsl, glsl) = verify_material_with_produced_shaders(rec_full)
  let _ = verify_material_with_produced_shaders(rec_def)
  assert_eq(wgsl.variant_name, "core_mr_ibl_shadow")
  assert_eq(glsl.variant_name, "core_mr_ibl_shadow")
  assert_true(wgsl.fragment_source.contains("@group(1) @binding(0)"))
  assert_true(glsl.fragment_source.contains("layout(std140) uniform MaterialUbo"))
  // Negative control: corrupting a reserved padding byte in compiled UBO fails v5_shader validation!
  let bad_ubo = Bytes::makei(rec_full.ubo_bytes.length(), i => {
    if i == 124 { b'\x01' } else { rec_full.ubo_bytes[i] }
  })
  assert_true(@v5_shader.validate_material_ubo_bytes(bad_ubo) is Err(_))
}

///|
test "N01-B2 SWB5-002 integrated: mirrored UV1 normal map MikkTSpace + skinned shader WGSL/GLSL" {
  let doc =
    "{\"samplers\":[{}],\"textures\":[{\"sampler\":0}]," +
    "\"materials\":[{\"normalTexture\":{\"index\":0,\"texCoord\":0," +
    "\"extensions\":{\"KHR_texture_transform\":{\"texCoord\":1}}}}]}"
  let ir = match
    @v5_material.decode_gltf_material_json(
      doc,
      0,
      available_uv_set_count=2,
      has_valid_gltf_tangents=false,
    ) {
    Err(e) => fail("decode SWB5-002 normal fixture failed: " + e.message)
    Ok(m) => m
  }
  assert_eq(
    ir.tangent_source(),
    @v5_material.TangentSourceMode::MikkTSpaceGenerated(effective_uv_set=1U),
  )
  let positions : Array[@v5_material.Vec3F32] = [
    @v5_material.Vec3F32::from_doubles(0.0, 0.0, 0.0),
    @v5_material.Vec3F32::from_doubles(1.0, 0.0, 0.0),
    @v5_material.Vec3F32::from_doubles(1.0, 1.0, 0.0),
    @v5_material.Vec3F32::from_doubles(2.0, 0.0, 0.0),
  ]
  let normals : Array[@v5_material.Vec3F32] = [
    @v5_material.Vec3F32::from_doubles(0.0, 0.0, 1.0),
    @v5_material.Vec3F32::from_doubles(0.0, 0.0, 1.0),
    @v5_material.Vec3F32::from_doubles(0.0, 0.0, 1.0),
    @v5_material.Vec3F32::from_doubles(0.0, 0.0, 1.0),
  ]
  let uv0_zero : Array[(Double, Double)] = [
    (0.0, 0.0), (0.0, 0.0), (0.0, 0.0), (0.0, 0.0),
  ]
  let uv1_mirror : Array[(Double, Double)] = [
    (0.0, 0.0), (1.0, 0.0), (1.0, 1.0), (0.0, 0.0),
  ]
  let tangs = match
    @v5_material.compile_primitive_tangents(
      positions,
      normals,
      [uv0_zero, uv1_mirror],
      [0, 1, 2, 1, 3, 2],
      None,
      ir.uv_binding_for_slot(@v5_material.TextureSlot::Normal),
      field_path="meshes[0].primitives[0]",
    ) {
    Err(e) => fail("compile_primitive_tangents failed: " + e.message)
    Ok(t) => t
  }
  assert_eq(tangs.split_seam_vertices.length(), 2)
  assert_eq(tangs.tangents[tangs.output_indices[0]].w, (1.0 : Float))
  assert_eq(tangs.tangents[tangs.output_indices[4]].w, (-1.0 : Float))
  let rec = match @v5_material.compile_material_record(ir) {
    Err(e) => fail("compile normal material failed: " + e.message)
    Ok(r) => r
  }
  // Verify skinned shader generation on both WGSL & GLSL ES 3.00.
  let (wgsl, glsl) = verify_material_with_produced_shaders(rec, skinned=true)
  assert_true(wgsl.vertex_source.length() > 0)
  assert_true(glsl.vertex_source.length() > 0)
  // Negative control: invalid zero handedness tangent refused.
  assert_true(
    @v5_material.validate_supplied_tangent(
      1.0,
      0.0,
      0.0,
      0.0,
      field_path="meshes[0].primitives[0].TANGENT",
    )
    is Err(_),
  )
}

///|
test "N01-B2 SWB5-003 integrated: KHR_texture_transform UV UBO parity between v5_material and v5_shader" {
  let doc =
    "{\"samplers\":[{\"wrapS\":33071,\"wrapT\":33648,\"magFilter\":9729,\"minFilter\":9987}]," +
    "\"textures\":[{\"sampler\":0},{\"sampler\":0}]," +
    "\"materials\":[{\"pbrMetallicRoughness\":{\"baseColorTexture\":{\"index\":0,\"texCoord\":0," +
    "\"extensions\":{\"KHR_texture_transform\":{\"offset\":[0.125,0.25],\"rotation\":0.7853981633974483,\"scale\":[2.0,0.5],\"texCoord\":1}}}}," +
    "\"normalTexture\":{\"index\":1,\"texCoord\":1,\"extensions\":{\"KHR_texture_transform\":{\"offset\":[0.25,0.5],\"scale\":[2.0,2.0]}}}}]}"
  let ir = match
    @v5_material.decode_gltf_material_json(doc, 0, available_uv_set_count=2) {
    Err(e) => fail("decode SWB5-003 transform fixture failed: " + e.message)
    Ok(m) => m
  }
  let rec = match @v5_material.compile_material_record(ir) {
    Err(e) => fail("compile SWB5-003 failed: " + e.message)
    Ok(r) => r
  }
  let _ = verify_material_with_produced_shaders(rec)
  // Validate CPU UV evaluation in v5_material matches v5_shader::apply_uv_entry!
  let shader_uvs = match @v5_shader.validate_uv_table_bytes(rec.uv_table_bytes) {
    Err(_) => fail("validate_uv_table_bytes failed")
    Ok(u) => u
  }
  assert_eq(shader_uvs.length(), 2)
  assert_eq(shader_uvs[0].uv_set, 1U)
  let mat_bc = match ir.uv_binding_for_slot(@v5_material.TextureSlot::BaseColor) {
    None => fail("missing BaseColor UvBinding")
    Some(b) => b
  }
  let (mu, mv) = mat_bc.apply_uv(0.6, 0.4)
  let (su, sv) = @v5_shader.apply_uv_entry(shader_uvs[0], 0.6, 0.4)
  assert_true((mu - su).abs() <= 1.0e-5)
  assert_true((mv - sv).abs() <= 1.0e-5)
  // Negative control: missing UV set refused by v5_material before reaching v5_shader!
  assert_true(
    @v5_material.decode_gltf_material_json(doc, 0, available_uv_set_count=1)
    is Err(_),
  )
}

///|
test "N01-B2 SWB5-005 integrated: KHR_materials_clearcoat dedicated coat normal + WGSL/GLSL audit" {
  let doc =
    "{\"samplers\":[{}],\"textures\":[{\"sampler\":0},{\"sampler\":0},{\"sampler\":0},{\"sampler\":0}]," +
    "\"materials\":[{\"normalTexture\":{\"index\":0,\"scale\":1.0}," +
    "\"extensions\":{\"KHR_materials_clearcoat\":{\"clearcoatFactor\":0.9,\"clearcoatRoughnessFactor\":0.15," +
    "\"clearcoatTexture\":{\"index\":1},\"clearcoatRoughnessTexture\":{\"index\":2}," +
    "\"clearcoatNormalTexture\":{\"index\":3,\"scale\":0.6}}}}]}"
  let ir = match @v5_material.decode_gltf_material_json(doc, 0) {
    Err(e) => fail("decode clearcoat failed: " + e.message)
    Ok(m) => m
  }
  let rec = match @v5_material.compile_material_record(ir) {
    Err(e) => fail("compile clearcoat failed: " + e.message)
    Ok(r) => r
  }
  let (wgsl, glsl) = verify_material_with_produced_shaders(rec)
  assert_eq(wgsl.variant_name, "clearcoat_sheen_ibl_shadow")
  assert_eq(glsl.variant_name, "clearcoat_sheen_ibl_shadow")
  let ubo = match @v5_shader.validate_material_ubo_bytes(rec.ubo_bytes) {
    Err(_) => fail("validate_material_ubo_bytes failed")
    Ok(u) => u
  }
  // Distinct base normal slot vs clearcoat normal slot (negative control: aliasing violates slot separation).
  assert_true(ubo.normal_slot != ubo.clearcoat_normal_slot)
  assert_true((ubo.feature_flags & @v5_shader.FEATURE_CLEARCOAT) != 0U)
}

///|
test "N01-B2 SWB5-006 integrated: transmission, volume & IOR (finite + infinite) + foreground unit-15 WGSL/GLSL" {
  let doc_finite =
    "{\"samplers\":[{}],\"textures\":[{\"sampler\":0},{\"sampler\":0}]," +
    "\"materials\":[{\"extensions\":{" +
    "\"KHR_materials_transmission\":{\"transmissionFactor\":0.9,\"transmissionTexture\":{\"index\":0}}," +
    "\"KHR_materials_volume\":{\"thicknessFactor\":0.5,\"thicknessTexture\":{\"index\":1},\"attenuationColor\":[0.7,0.9,0.85],\"attenuationDistance\":2.5}," +
    "\"KHR_materials_ior\":{\"ior\":1.52}}}]}"
  let doc_inf =
    "{\"materials\":[{\"extensions\":{" +
    "\"KHR_materials_transmission\":{\"transmissionFactor\":0.5}," +
    "\"KHR_materials_volume\":{\"thicknessFactor\":0.25}," +
    "\"KHR_materials_ior\":{\"ior\":1.5}}}]}"
  let ir_fin = match @v5_material.decode_gltf_material_json(doc_finite, 0) {
    Err(e) => fail(e.message)
    Ok(m) => m
  }
  let ir_inf = match @v5_material.decode_gltf_material_json(doc_inf, 0) {
    Err(e) => fail(e.message)
    Ok(m) => m
  }
  // Request SSAO too: SPEC-R2-L01 MUST suppress SSAO on transmissive foreground materials!
  let opts : @v5_material.MaterialPackOptions = {
    ..@v5_material.MaterialPackOptions::default_unpacked(),
    enable_ssao_receiver: true,
  }
  let rec_fin = match @v5_material.compile_material_record(ir_fin, opts~) {
    Err(e) => fail(e.message)
    Ok(r) => r
  }
  let rec_inf = match @v5_material.compile_material_record(ir_inf, opts~) {
    Err(e) => fail(e.message)
    Ok(r) => r
  }
  let (wgsl, glsl) = verify_material_with_produced_shaders(rec_fin)
  let _ = verify_material_with_produced_shaders(rec_inf)
  assert_true(wgsl.uses_opaque_snapshot_unit_15)
  assert_eq(wgsl.uses_ssao_unit_15, false)
  assert_true(glsl.uses_opaque_snapshot_unit_15)
  assert_eq(glsl.uses_ssao_unit_15, false)
  // Verify infinite attenuation flag and golden SHA-256 on infinite sibling!
  assert_eq(
    rec_inf.ubo_sha256,
    "85e0c222d3aa1c2a32113505cddb7106f7d58394271317173fb83c584419065d",
  )
  // Negative control: invalid IOR 0.5 or attenuationDistance 0.0 refused before packing.
  assert_true(
    @v5_material.decode_gltf_material_json(
      "{\"materials\":[{\"extensions\":{\"KHR_materials_ior\":{\"ior\":0.5}}}]}",
      0,
    )
    is Err(_),
  )
  assert_true(
    @v5_material.decode_gltf_material_json(
      "{\"materials\":[{\"extensions\":{\"KHR_materials_volume\":{\"attenuationDistance\":0.0}}}]}",
      0,
    )
    is Err(_),
  )
}

///|
test "N01-B2 SWB5-007 integrated: specular & sheen packed 14->11 extended material + WGSL/GLSL <=16 units" {
  let doc =
    "{\"samplers\":[{},{},{},{},{},{},{},{},{},{},{}]," +
    "\"textures\":[{\"sampler\":0},{\"sampler\":1},{\"sampler\":2},{\"sampler\":3},{\"sampler\":4}," +
    "{\"sampler\":5},{\"sampler\":6},{\"sampler\":7},{\"sampler\":8},{\"sampler\":9},{\"sampler\":10}]," +
    "\"materials\":[{\"pbrMetallicRoughness\":{\"baseColorTexture\":{\"index\":0},\"metallicRoughnessTexture\":{\"index\":1}}," +
    "\"normalTexture\":{\"index\":2},\"occlusionTexture\":{\"index\":1},\"emissiveTexture\":{\"index\":3}," +
    "\"extensions\":{" +
    "\"KHR_materials_clearcoat\":{\"clearcoatFactor\":0.5,\"clearcoatTexture\":{\"index\":4},\"clearcoatRoughnessTexture\":{\"index\":5},\"clearcoatNormalTexture\":{\"index\":6}}," +
    "\"KHR_materials_specular\":{\"specularFactor\":0.9,\"specularColorFactor\":[1.25,1.0,0.8],\"specularTexture\":{\"index\":8},\"specularColorTexture\":{\"index\":8}}," +
    "\"KHR_materials_sheen\":{\"sheenColorFactor\":[0.6,0.3,0.9],\"sheenRoughnessFactor\":0.45,\"sheenColorTexture\":{\"index\":7},\"sheenRoughnessTexture\":{\"index\":7}}," +
    "\"KHR_materials_transmission\":{\"transmissionFactor\":0.7,\"transmissionTexture\":{\"index\":9}}," +
    "\"KHR_materials_volume\":{\"thicknessFactor\":0.3,\"thicknessTexture\":{\"index\":10},\"attenuationDistance\":4.0}," +
    "\"KHR_materials_ior\":{\"ior\":1.45}}}]}"
  let ir = match
    @v5_material.decode_gltf_material_json(doc, 0, has_valid_gltf_tangents=true) {
    Err(e) => fail(e.message)
    Ok(m) => m
  }
  let opts : @v5_material.MaterialPackOptions = {
    enable_ssao_receiver: false,
    pack_ao_in_mr_r: true,
    pack_sheen_rough_in_color_a: true,
    pack_specular_factor_in_color_a: true,
  }
  let rec = match @v5_material.compile_material_record(ir, opts~) {
    Err(e) => fail(e.message)
    Ok(r) => r
  }
  assert_eq(rec.variant_key.logical_material_texture_count, 14)
  assert_eq(rec.variant_key.physical_material_unit_count, 11)
  let (wgsl, glsl) = verify_material_with_produced_shaders(rec)
  assert_eq(wgsl.variant_name, "extended_mixed_specular_transmission_ibl_shadow")
  assert_eq(glsl.variant_name, "extended_mixed_specular_transmission_ibl_shadow")
  assert_true(wgsl.unit_summary.texture_count <= 16)
  assert_true(glsl.unit_summary.texture_count <= 16)
}

///|
test "N01-B2 SWB5-008 integrated: KHR_materials_emissive_strength HDR > 1.0 preserved through v5_shader UBO" {
  let doc =
    "{\"samplers\":[{}],\"textures\":[{\"sampler\":0}]," +
    "\"materials\":[{\"emissiveFactor\":[0.8,0.4,0.2],\"emissiveTexture\":{\"index\":0}," +
    "\"extensions\":{\"KHR_materials_emissive_strength\":{\"emissiveStrength\":5.0}}}]}"
  let ir = match @v5_material.decode_gltf_material_json(doc, 0) {
    Err(e) => fail(e.message)
    Ok(m) => m
  }
  let rec = match @v5_material.compile_material_record(ir) {
    Err(e) => fail(e.message)
    Ok(r) => r
  }
  let _ = verify_material_with_produced_shaders(rec)
  let ubo = match @v5_shader.validate_material_ubo_bytes(rec.ubo_bytes) {
    Err(_) => fail("validate_material_ubo_bytes failed")
    Ok(u) => u
  }
  assert_eq(ubo.emissive_strength, 5.0)
  assert_true((ubo.feature_flags & @v5_shader.FEATURE_EMISSIVE_STRENGTH) != 0U)
  // Negative control: negative emissiveStrength refused before UBO packing.
  assert_true(
    @v5_material.decode_gltf_material_json(
      "{\"materials\":[{\"extensions\":{\"KHR_materials_emissive_strength\":{\"emissiveStrength\":-1.0}}}]}",
      0,
    )
    is Err(_),
  )
}

///|
test "N01-B2 SWB5-010 integrated: malformed & unsupported extensionsRequired refused before v5_shader activation" {
  let valid_doc = "{\"materials\":[{\"name\":\"live-frame\"}]}"
  let live_ir = match @v5_material.decode_gltf_material_json(valid_doc, 0) {
    Err(e) => fail(e.message)
    Ok(m) => m
  }
  let live_rec = match @v5_material.compile_material_record(live_ir) {
    Err(e) => fail(e.message)
    Ok(r) => r
  }
  let _ = verify_material_with_produced_shaders(live_rec)
  // Paired required vs optional unknown extension control:
  let req_doc = "{\"extensionsRequired\":[\"KHR_materials_future_unsupported\"],\"materials\":[{}]}"
  let opt_doc = "{\"extensionsUsed\":[\"KHR_materials_future_unsupported\"],\"materials\":[{\"extensions\":{\"KHR_materials_future_unsupported\":{}}}]}"
  let (after_req, res_req) = @v5_material.admit_material_preserving_active(
    Some(live_ir),
    req_doc,
    0,
  )
  assert_eq(after_req, Some(live_ir))
  match res_req {
    Ok(_) => fail("unsupported extensionsRequired MUST refuse")
    Err(r) => {
      assert_eq(r.kind, @v5_material.MaterialRefusalKind::UnsupportedRequiredExtension)
      assert_eq(r.extension_name, Some("KHR_materials_future_unsupported"))
      assert_eq(r.field_path, "extensionsRequired[0]")
    }
  }
  let (after_opt, res_opt) = @v5_material.admit_material_preserving_active(
    Some(live_ir),
    opt_doc,
    0,
  )
  assert_true(after_opt is Some(_))
  match res_opt {
    Err(e) => fail("optional unknown extension should degrade cleanly: " + e.message)
    Ok(deg_ir) => {
      assert_eq(deg_ir.degradation_notes_snapshot().length(), 1)
      let deg_rec = match @v5_material.compile_material_record(deg_ir) {
        Err(e) => fail(e.message)
        Ok(r) => r
      }
      let _ = verify_material_with_produced_shaders(deg_rec)
    }
  }
}
