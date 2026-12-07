///|
/// Executable JSON emitter for `hoskinson/jenevelle/v5_shader` (`N02-B2` live GPU QA).
/// Emits the live MoonBit-generated WGSL & GLSL ES 3.00 shader pairs for all 9 canonical
/// variants, negative-control mutants, MoonBit-packed 256 B / 672 B / 80 B / arena buffers,
/// and WebGPU [0,1] vs WebGL2 [-1,1] projection matrices for real browser WebGL2/WebGPU QA.

///|
fn json_str(s : String) -> @json.Json {
  @json.Json::string(s)
}

///|
fn json_num(n : Double) -> @json.Json {
  @json.Json::number(n)
}

///|
fn json_int(n : Int) -> @json.Json {
  @json.Json::number(n.to_double())
}

///|
fn json_bool(b : Bool) -> @json.Json {
  @json.Json::boolean(b)
}

///|
fn mat4_to_json(m : @v5_shader.Mat4) -> @json.Json {
  let arr : Array[@json.Json] = []
  for i = 0; i < 16; i = i + 1 {
    arr.push(json_num(m.m[i]))
  }
  @json.Json::array(arr)
}

///|
fn prog_to_json(p : @v5_shader.GeneratedShaderProgram) -> @json.Json {
  let bindings : Array[@json.Json] = []
  for i = 0; i < p.unit_plan.bindings.length(); i = i + 1 {
    let b = p.unit_plan.bindings[i]
    let obj : Map[String, @json.Json] = Map([])
    obj["unit_index"] = json_int(b.unit_index)
    obj["sampler_index"] = json_int(b.sampler_index)
    obj["srgb_rgb_only"] = json_bool(b.srgb_rgb_only)
    bindings.push(@json.Json::object(obj))
  }
  let o : Map[String, @json.Json] = Map([])
  o["backend"] = json_str(
    match p.backend {
      @v5_shader.WebGpu => "webgpu"
      @v5_shader.WebGl2 => "webgl2"
    },
  )
  o["variant_name"] = json_str(p.variant_name)
  o["vertex_source"] = json_str(p.vertex_source)
  o["fragment_source"] = json_str(p.fragment_source)
  o["vertex_sha256"] = json_str(p.vertex_sha256)
  o["fragment_sha256"] = json_str(p.fragment_sha256)
  o["texture_count"] = json_int(p.unit_summary.texture_count)
  o["sampler_count"] = json_int(p.unit_summary.sampler_count)
  o["max_unit_index"] = json_int(p.unit_summary.max_texture_unit_index)
  o["unit_15_role"] = json_str(p.unit_summary.unit_15_role)
  o["uses_lighting"] = json_bool(p.uses_lighting)
  o["uses_ssao_unit_15"] = json_bool(p.uses_ssao_unit_15)
  o["uses_opaque_snapshot_unit_15"] = json_bool(p.uses_opaque_snapshot_unit_15)
  o["bindings"] = @json.Json::array(bindings)
  @json.Json::object(o)
}

///|
fn extended_material() -> @v5_shader.MaterialUboRecord {
  {
    base_color_r: 0.75,
    base_color_g: 0.5,
    base_color_b: 0.25,
    base_color_a: 0.875,
    emissive_r: 0.25,
    emissive_g: 0.5,
    emissive_b: 1.0,
    emissive_strength: 4.0,
    metallic_factor: 0.25,
    roughness_factor: 0.375,
    normal_scale: 0.75,
    occlusion_strength: 0.5,
    alpha_cutoff: 0.375,
    ior: 1.5,
    transmission_factor: 0.625,
    thickness_factor: 0.125,
    attenuation_r: 0.5,
    attenuation_g: 0.75,
    attenuation_b: 0.875,
    finite_attenuation_distance: 2.5,
    coat_factor: 0.75,
    coat_roughness: 0.125,
    coat_normal_scale: 0.5,
    specular_factor: 0.875,
    specular_color_r: 0.9375,
    specular_color_g: 0.875,
    specular_color_b: 0.75,
    sheen_roughness_factor: 0.375,
    sheen_color_r: 0.625,
    sheen_color_g: 0.5,
    sheen_color_b: 0.375,
    feature_flags: @v5_shader.FEATURE_DOUBLE_SIDED |
    @v5_shader.FEATURE_CLEARCOAT |
    @v5_shader.FEATURE_TRANSMISSION |
    @v5_shader.FEATURE_VOLUME |
    @v5_shader.FEATURE_IOR |
    @v5_shader.FEATURE_SPECULAR |
    @v5_shader.FEATURE_SHEEN |
    @v5_shader.FEATURE_EMISSIVE_STRENGTH |
    @v5_shader.FEATURE_PACKED_AO_IN_MR_R |
    @v5_shader.FEATURE_PACKED_SHEEN_ROUGH_IN_COLOR_A |
    @v5_shader.FEATURE_PACKED_SPECULAR_FACTOR_IN_COLOR_A,
    alpha_mode: @v5_shader.ALPHA_MODE_MASK,
    presence_flags: @v5_shader.PRESENCE_BASE_COLOR_TEX |
    @v5_shader.PRESENCE_METALLIC_ROUGHNESS_TEX |
    @v5_shader.PRESENCE_NORMAL_TEX |
    @v5_shader.PRESENCE_OCCLUSION_TEX |
    @v5_shader.PRESENCE_EMISSIVE_TEX |
    @v5_shader.PRESENCE_CLEARCOAT_TEX |
    @v5_shader.PRESENCE_CLEARCOAT_ROUGHNESS_TEX |
    @v5_shader.PRESENCE_CLEARCOAT_NORMAL_TEX |
    @v5_shader.PRESENCE_TRANSMISSION_TEX |
    @v5_shader.PRESENCE_THICKNESS_TEX |
    @v5_shader.PRESENCE_SPECULAR_FACTOR_TEX |
    @v5_shader.PRESENCE_SPECULAR_COLOR_TEX |
    @v5_shader.PRESENCE_SHEEN_COLOR_TEX |
    @v5_shader.PRESENCE_SHEEN_ROUGHNESS_TEX |
    @v5_shader.PRESENCE_HAS_TANGENTS,
    uv_table_base: 2U,
    base_color_slot: 0U,
    metallic_roughness_slot: 1U,
    normal_slot: 2U,
    occlusion_slot: 3U,
    emissive_slot: 4U,
    clearcoat_slot: 5U,
    clearcoat_roughness_slot: 6U,
    clearcoat_normal_slot: 7U,
    transmission_slot: 8U,
    thickness_slot: 9U,
    specular_factor_slot: 10U,
    specular_color_slot: 11U,
    sheen_color_slot: 12U,
    sheen_roughness_slot: 13U,
  }
}

///|
fn uv14_fixture() -> Array[@v5_shader.UvTableEntry] {
  [
    @v5_shader.identity_uv_entry(0U, 0U, 0U, @v5_shader.UV_ENC_SRGB_RGB),
    @v5_shader.identity_uv_entry(
      0U,
      1U,
      1U,
      @v5_shader.UV_ENC_LINEAR |
      @v5_shader.UV_ENC_CHANNEL_G |
      @v5_shader.UV_ENC_CHANNEL_B |
      @v5_shader.UV_ENC_PACKED_SHARED,
    ),
    {
      m00: 2.0,
      m01: 0.0,
      offset_u: 0.25,
      m10: 0.0,
      m11: 2.0,
      offset_v: 0.5,
      uv_set: 1U,
      texture_resource_index: 2U,
      sampler_resource_index: 2U,
      encoding_flags: @v5_shader.UV_ENC_NORMAL_TANGENT_SPACE,
    },
    @v5_shader.identity_uv_entry(
      0U,
      1U,
      1U,
      @v5_shader.UV_ENC_LINEAR |
      @v5_shader.UV_ENC_CHANNEL_R |
      @v5_shader.UV_ENC_PACKED_SHARED,
    ),
    @v5_shader.identity_uv_entry(0U, 3U, 3U, @v5_shader.UV_ENC_SRGB_RGB),
    @v5_shader.identity_uv_entry(
      0U,
      4U,
      4U,
      @v5_shader.UV_ENC_LINEAR | @v5_shader.UV_ENC_CHANNEL_R,
    ),
    @v5_shader.identity_uv_entry(
      0U,
      5U,
      5U,
      @v5_shader.UV_ENC_LINEAR | @v5_shader.UV_ENC_CHANNEL_G,
    ),
    @v5_shader.identity_uv_entry(
      1U,
      6U,
      6U,
      @v5_shader.UV_ENC_NORMAL_TANGENT_SPACE,
    ),
    @v5_shader.identity_uv_entry(
      0U,
      9U,
      9U,
      @v5_shader.UV_ENC_LINEAR | @v5_shader.UV_ENC_CHANNEL_R,
    ),
    @v5_shader.identity_uv_entry(
      0U,
      10U,
      10U,
      @v5_shader.UV_ENC_LINEAR | @v5_shader.UV_ENC_CHANNEL_G,
    ),
    @v5_shader.identity_uv_entry(
      0U,
      8U,
      8U,
      @v5_shader.UV_ENC_LINEAR |
      @v5_shader.UV_ENC_CHANNEL_A |
      @v5_shader.UV_ENC_PACKED_SHARED,
    ),
    @v5_shader.identity_uv_entry(
      0U,
      8U,
      8U,
      @v5_shader.UV_ENC_SRGB_RGB | @v5_shader.UV_ENC_PACKED_SHARED,
    ),
    @v5_shader.identity_uv_entry(
      0U,
      7U,
      7U,
      @v5_shader.UV_ENC_SRGB_RGB | @v5_shader.UV_ENC_PACKED_SHARED,
    ),
    @v5_shader.identity_uv_entry(
      0U,
      7U,
      7U,
      @v5_shader.UV_ENC_LINEAR |
      @v5_shader.UV_ENC_CHANNEL_A |
      @v5_shader.UV_ENC_PACKED_SHARED,
    ),
  ]
}

///|
fn main {
  let wgpu_lim = @v5_shader.portable_webgpu_stage_limits()
  let gl2_lim = @v5_shader.portable_webgl2_stage_limits()
  let kinds : Array[@v5_shader.FragmentVariantKind] = [
    @v5_shader.Unlit,
    @v5_shader.CoreMrIblShadow,
    @v5_shader.CoreMrIblShadowSsao,
    @v5_shader.ClearcoatSheenIblShadow,
    @v5_shader.ClearcoatSheenIblShadowSsao,
    @v5_shader.MixedClearcoatSheenTransmissionIblShadow,
    @v5_shader.ExtendedMixedSpecularTransmissionIblShadow,
    @v5_shader.ExtendedOpaqueClearcoatSheenSpecularIblShadowSsao,
    @v5_shader.PostOrSsaoPass,
  ]
  let wgsl_list : Array[@json.Json] = []
  let glsl_list : Array[@json.Json] = []
  for i = 0; i < kinds.length(); i = i + 1 {
    let cfg = @v5_shader.default_variant_config(kinds[i])
    match @v5_shader.generate_shader_program(@v5_shader.WebGpu, cfg, wgpu_lim) {
      Ok(p) => wgsl_list.push(prog_to_json(p))
      Err(_) => abort("wgsl generation failed")
    }
    match @v5_shader.generate_shader_program(@v5_shader.WebGl2, cfg, gl2_lim) {
      Ok(p) => glsl_list.push(prog_to_json(p))
      Err(_) => abort("glsl generation failed")
    }
  }
  let ext_mat = extended_material()
  let uv14 = uv14_fixture()
  let mat_bytes = match @v5_shader.pack_material_ubo(ext_mat) {
    Ok(b) => b
    Err(_) => abort("pack_material_ubo failed")
  }
  let uv_bytes = match @v5_shader.pack_uv_table(uv14) {
    Ok(b) => b
    Err(_) => abort("pack_uv_table failed")
  }
  let def_mat = @v5_shader.default_material_ubo_record()
  let arena = match
    @v5_shader.pack_material_uv_arena(
      [
        { record: def_mat, uv_entries: [] },
        { record: ext_mat, uv_entries: uv14 },
      ],
      256,
      4096,
    ) {
    Ok(a) => a
    Err(_) => abort("pack_material_uv_arena failed")
  }
  let p_gl = match
    @v5_shader.perspective_matrix_from_tan_half_fov(
      @v5_shader.WebGl2,
      1.0,
      1.0,
      0.5,
      10.5,
    ) {
    Ok(m) => m
    Err(_) => abort("p_gl failed")
  }
  let p_wgpu = match
    @v5_shader.perspective_matrix_from_tan_half_fov(
      @v5_shader.WebGpu,
      1.0,
      1.0,
      0.5,
      10.5,
    ) {
    Ok(m) => m
    Err(_) => abort("p_wgpu failed")
  }
  let root : Map[String, @json.Json] = Map([])
  root["schema"] = json_str("jenevelle-v5-shader-dump/1")
  root["abi_descriptor_sha256"] = json_str(@v5_shader.ABI_DESCRIPTOR_SHA256)
  root["abi_vectors_sha256"] = json_str(@v5_shader.ABI_VECTORS_SHA256)
  root["wgsl_variants"] = @json.Json::array(wgsl_list)
  root["glsl_variants"] = @json.Json::array(glsl_list)
  let payloads : Map[String, @json.Json] = Map([])
  payloads["extended_material_256b_hex"] = json_str(
    @v5_shader.bytes_to_hex(mat_bytes),
  )
  payloads["extended_material_256b_sha256"] = json_str(
    @v5_shader.sha256_bytes_hex(mat_bytes),
  )
  payloads["uv_table_14_672b_hex"] = json_str(@v5_shader.bytes_to_hex(uv_bytes))
  payloads["uv_table_14_672b_sha256"] = json_str(
    @v5_shader.sha256_bytes_hex(uv_bytes),
  )
  payloads["arena_total_bytes"] = json_int(arena.total_bytes)
  payloads["arena_sha256"] = json_str(arena.arena_sha256)
  payloads["arena_material_offsets"] = @json.Json::array(
    arena.material_offsets.map(fn(x) { json_int(x) }),
  )
  payloads["arena_uv_table_offsets"] = @json.Json::array(
    arena.uv_table_offsets.map(fn(x) { json_int(x) }),
  )
  root["packed_payloads"] = @json.Json::object(payloads)
  let projs : Map[String, @json.Json] = Map([])
  projs["perspective_webgl2_n05_f105"] = mat4_to_json(p_gl)
  projs["perspective_webgpu_n05_f105"] = mat4_to_json(p_wgpu)
  root["projections"] = @json.Json::object(projs)
  println(@json.Json::object(root).stringify())
}
