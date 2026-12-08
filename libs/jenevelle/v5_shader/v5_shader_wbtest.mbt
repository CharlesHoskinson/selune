///|
/// Whitebox positive + negative verification suite for `hoskinson/jenevelle/v5_shader`
/// (`N02-A`: `SWB5-011`, `SWB5-012`, `SWB5-029`, `SWB5-121`, `SWB5-122`, `SPEC-R2-L01`).

///|
fn approx_eq(a : Double, b : Double, tol? : Double = 0.000001) -> Bool {
  (a - b).abs() <= tol
}

///|
fn make_extended_material_fixture() -> MaterialUboRecord {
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
    feature_flags: FEATURE_DOUBLE_SIDED |
    FEATURE_CLEARCOAT |
    FEATURE_TRANSMISSION |
    FEATURE_VOLUME |
    FEATURE_IOR |
    FEATURE_SPECULAR |
    FEATURE_SHEEN |
    FEATURE_EMISSIVE_STRENGTH |
    FEATURE_PACKED_AO_IN_MR_R |
    FEATURE_PACKED_SHEEN_ROUGH_IN_COLOR_A |
    FEATURE_PACKED_SPECULAR_FACTOR_IN_COLOR_A,
    alpha_mode: ALPHA_MODE_MASK,
    presence_flags: PRESENCE_BASE_COLOR_TEX |
    PRESENCE_METALLIC_ROUGHNESS_TEX |
    PRESENCE_NORMAL_TEX |
    PRESENCE_OCCLUSION_TEX |
    PRESENCE_EMISSIVE_TEX |
    PRESENCE_CLEARCOAT_TEX |
    PRESENCE_CLEARCOAT_ROUGHNESS_TEX |
    PRESENCE_CLEARCOAT_NORMAL_TEX |
    PRESENCE_TRANSMISSION_TEX |
    PRESENCE_THICKNESS_TEX |
    PRESENCE_SPECULAR_FACTOR_TEX |
    PRESENCE_SPECULAR_COLOR_TEX |
    PRESENCE_SHEEN_COLOR_TEX |
    PRESENCE_SHEEN_ROUGHNESS_TEX |
    PRESENCE_HAS_TANGENTS,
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
fn make_full_14_uv_table_fixture() -> Array[UvTableEntry] {
  let entries : Array[UvTableEntry] = [
    // 0: base color (unit 0, sRGB RGB)
    identity_uv_entry(0U, 0U, 0U, UV_ENC_SRGB_RGB),
    // 1: metallic-roughness (unit 1, linear GB, shared packed with AO)
    identity_uv_entry(
      0U,
      1U,
      1U,
      UV_ENC_LINEAR | UV_ENC_CHANNEL_G | UV_ENC_CHANNEL_B | UV_ENC_PACKED_SHARED,
    ),
    // 2: normal (unit 2, tangent space, transformed UV: scale=(2,2), offset=(0.25,0.5))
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
      encoding_flags: UV_ENC_NORMAL_TANGENT_SPACE,
    },
    // 3: AO packed into MR R (unit 1, linear R, shared packed)
    identity_uv_entry(
      0U,
      1U,
      1U,
      UV_ENC_LINEAR | UV_ENC_CHANNEL_R | UV_ENC_PACKED_SHARED,
    ),
    // 4: emissive (unit 3, sRGB RGB)
    identity_uv_entry(0U, 3U, 3U, UV_ENC_SRGB_RGB),
    // 5: clearcoat factor (unit 4, linear R)
    identity_uv_entry(0U, 4U, 4U, UV_ENC_LINEAR | UV_ENC_CHANNEL_R),
    // 6: clearcoat roughness (unit 5, linear G)
    identity_uv_entry(0U, 5U, 5U, UV_ENC_LINEAR | UV_ENC_CHANNEL_G),
    // 7: clearcoat normal (unit 6, tangent space)
    identity_uv_entry(1U, 6U, 6U, UV_ENC_NORMAL_TANGENT_SPACE),
    // 8: transmission (unit 9, linear R)
    identity_uv_entry(0U, 9U, 9U, UV_ENC_LINEAR | UV_ENC_CHANNEL_R),
    // 9: thickness (unit 10, linear G)
    identity_uv_entry(0U, 10U, 10U, UV_ENC_LINEAR | UV_ENC_CHANNEL_G),
    // 10: specular factor packed into specular color A (unit 8, linear A, shared)
    identity_uv_entry(
      0U,
      8U,
      8U,
      UV_ENC_LINEAR | UV_ENC_CHANNEL_A | UV_ENC_PACKED_SHARED,
    ),
    // 11: specular color (unit 8, sRGB RGB, shared)
    identity_uv_entry(0U, 8U, 8U, UV_ENC_SRGB_RGB | UV_ENC_PACKED_SHARED),
    // 12: sheen color (unit 7, sRGB RGB, shared)
    identity_uv_entry(0U, 7U, 7U, UV_ENC_SRGB_RGB | UV_ENC_PACKED_SHARED),
    // 13: sheen roughness packed into sheen color A (unit 7, linear A, shared)
    identity_uv_entry(
      0U,
      7U,
      7U,
      UV_ENC_LINEAR | UV_ENC_CHANNEL_A | UV_ENC_PACKED_SHARED,
    ),
  ]
  entries
}

///|
fn make_spot_light_fixture() -> LightRecord {
  {
    pos_x: 1.5,
    pos_y: 4.0,
    pos_z: -2.25,
    range: 16.0,
    color_r: 1.0,
    color_g: 0.875,
    color_b: 0.75,
    intensity: 12.5,
    dir_x: 0.0,
    dir_y: -1.0,
    dir_z: 0.0,
    outer_cone_cos: 0.5,
    inner_cone_cos: 0.875,
    light_type: LIGHT_TYPE_SPOT,
    stable_id: 7U,
    shadow_slot: 3U,
    flags: LIGHT_FLAG_CASTS_SHADOW,
  }
}

///|
fn mutate_byte(bytes : Bytes, offset : Int, val : Byte) -> Bytes {
  Bytes::makei(bytes.length(), fn(i) { if i == offset { val } else { bytes[i] } })
}

///|
test "positive: default and extended 256 B material UBO round-trip with zero reserved padding" {
  let def_mat = default_material_ubo_record()
  let def_bytes = match pack_material_ubo(def_mat) {
    Ok(b) => b
    Err(_) => fail("pack default material failed")
  }
  assert_eq(def_bytes.length(), MATERIAL_UBO_BYTES)
  assert_eq(get_u32_le(def_bytes, 124), 0U)
  assert_eq(get_u32_le(def_bytes, 144), ABSENT_SLOT_SENTINEL)
  assert_eq(get_u32_le(def_bytes, 200), 0U)
  assert_eq(get_u32_le(def_bytes, 204), 0U)
  assert_eq(get_u32_le(def_bytes, 208), 0U)
  assert_eq(get_u32_le(def_bytes, 224), 0U)
  assert_eq(get_u32_le(def_bytes, 240), 0U)
  let unpacked_def = match validate_material_ubo_bytes(def_bytes) {
    Ok(r) => r
    Err(_) => fail("validate default material failed")
  }
  assert_eq(unpacked_def, def_mat)
  let ext_mat = make_extended_material_fixture()
  let ext_bytes = match pack_material_ubo(ext_mat) {
    Ok(b) => b
    Err(_) => fail("pack extended material failed")
  }
  assert_eq(ext_bytes.length(), 256)
  let unpacked_ext = match validate_material_ubo_bytes(ext_bytes) {
    Ok(r) => r
    Err(_) => fail("validate extended material failed")
  }
  assert_eq(unpacked_ext, ext_mat)
  assert_eq(
    sha256_bytes_hex(def_bytes),
    "e0e32d7c5d93c0ef2f0416b55ee0ad765dae81a09154fe78ee204ca1640ee699",
  )
  assert_eq(
    sha256_bytes_hex(ext_bytes),
    "05ef3fcbd2251bdc12556a7f7cd8959b8859bfdb15b9a0bb0534bd03e5bc62fb",
  )
  // Infinite attenuation material vector (matches abi-vectors.json)
  let inf_mat = {
    ..def_mat,
    transmission_factor: 0.5,
    thickness_factor: 0.25,
    ior: 1.5,
    feature_flags: FEATURE_TRANSMISSION | FEATURE_VOLUME | FEATURE_IOR,
    alpha_mode: ALPHA_MODE_OPAQUE,
    presence_flags: PRESENCE_INFINITE_ATTENUATION_DISTANCE,
  }
  let inf_bytes = match pack_material_ubo(inf_mat) {
    Ok(b) => b
    Err(_) => fail("pack infinite attenuation material failed")
  }
  assert_eq(
    sha256_bytes_hex(inf_bytes),
    "85e0c222d3aa1c2a32113505cddb7106f7d58394271317173fb83c584419065d",
  )
  assert_eq(bytes_to_hex(def_bytes).length(), 512)
}

///|
test "negative: SWB5-011 nonzero reserved padding at offsets 124 and 208..255 refused" {
  let bytes = match pack_material_ubo(default_material_ubo_record()) {
    Ok(b) => b
    Err(_) => fail("unexpected pack error")
  }
  // Mutate reserved float w in row 7 (offset 124)
  let bad_124 = mutate_byte(bytes, 124, b'\x01')
  assert_eq(
    validate_material_ubo_bytes(bad_124),
    Err(NonZeroReservedPadding(byte_offset=124, value=1U)),
  )
  // Mutate reserved u32 slot in row 12 (offset 200)
  let bad_200 = mutate_byte(bytes, 200, b'\x02')
  assert_eq(
    validate_material_ubo_bytes(bad_200),
    Err(NonZeroReservedPadding(byte_offset=200, value=2U)),
  )
  // Mutate reserved vector row 13 (offset 208)
  let bad_208 = mutate_byte(bytes, 208, b'\xFF')
  assert_eq(
    validate_material_ubo_bytes(bad_208),
    Err(NonZeroReservedPadding(byte_offset=208, value=255U)),
  )
  // Mutate reserved vector row 15 (offset 252)
  let bad_252 = mutate_byte(bytes, 252, b'\x80')
  assert_eq(
    validate_material_ubo_bytes(bad_252),
    Err(NonZeroReservedPadding(byte_offset=252, value=128U)),
  )
}

///|
test "negative: SWB5-011 invalid slot index, infinite attenuation conflict, and non-finite float refused" {
  let base = default_material_ubo_record()
  // Slot index 14 (out of local 0..13 bounds and != 0xFFFFFFFFU)
  let bad_slot = { ..base, base_color_slot: 14U }
  assert_eq(
    pack_material_ubo(bad_slot),
    Err(InvalidSlotIndex(field="base_color_slot", value=14U)),
  )
  // Infinite attenuation flag set with nonzero finite_attenuation_distance
  let bad_inf = { ..base, finite_attenuation_distance: 3.0 }
  assert_eq(
    pack_material_ubo(bad_inf),
    Err(InconsistentInfiniteAttenuation(finite_distance=3.0)),
  )
  // NaN float refused
  let nan_val = 0.0 / 0.0
  let bad_nan = { ..base, roughness_factor: nan_val }
  assert_eq(
    pack_material_ubo(bad_nan),
    Err(NonFiniteFloat(field="roughness_factor")),
  )
}

///|
test "positive & negative: 48 B UV table (14 entries = 672 B) vs 15-entry overflow and RT V-flip guard" {
  let entries = make_full_14_uv_table_fixture()
  assert_eq(entries.length(), UV_TABLE_MAX_ENTRIES)
  let packed = match pack_uv_table(entries) {
    Ok(b) => b
    Err(_) => fail("pack 14 UV entries failed")
  }
  assert_eq(packed.length(), UV_TABLE_MAX_BYTES)
  assert_eq(
    sha256_bytes_hex(packed),
    "42cdc957d79a7a84daece234a3b5493c8e48a403fc75047da71503c5ab1dd2c4",
  )
  let unpacked = match validate_uv_table_bytes(packed) {
    Ok(es) => es
    Err(_) => fail("validate 14 UV entries failed")
  }
  assert_eq(unpacked, entries)
  // Verify KHR_texture_transform TRS helper: offset + R(rotation) * (scale * uv)
  let rot_entry = match
    trs_uv_entry(0.25, 0.5, @math.PI * 0.5, 2.0, 4.0, 0U, 0U, 0U, UV_ENC_SRGB_RGB) {
    Ok(e) => e
    Err(_) => fail("trs_uv_entry failed")
  }
  let (u1, v1) = apply_uv_entry(rot_entry, 1.0, 0.5)
  // cos(pi/2)=0, sin(pi/2)=1 -> u' = 0 + 1*(4*0.5) + 0.25 = 2.25; v' = -1*(2*1.0) + 0 + 0.5 = -1.5
  assert_true(approx_eq(u1, 2.25))
  assert_true(approx_eq(v1, -1.5))
  // Negative control (SWB5-011): 15th UV entry MUST be refused
  let over_15 = entries.copy()
  over_15.push(identity_uv_entry(0U, 0U, 0U, UV_ENC_LINEAR))
  assert_eq(pack_uv_table(over_15), Err(UvTableOverflow(count=15, max=14)))
  // Negative control: render-target V-flip flag forbidden on imported material UV entries
  let bad_flip = [
    identity_uv_entry(0U, 0U, 0U, UV_ENC_SRGB_RGB | UV_ENC_RENDER_TARGET_V_FLIP_GL),
  ]
  assert_eq(pack_uv_table(bad_flip), Err(MaterialUvFlipForbidden(entry_index=0)))
  // Negative control: unit index 16 out of portable fragment unit range
  let bad_unit = [identity_uv_entry(0U, 16U, 0U, UV_ENC_LINEAR)]
  assert_eq(
    pack_uv_table(bad_unit),
    Err(
      InvalidUnitReference(
        entry_index=0,
        field="texture_resource_index",
        unit=16U,
      ),
    ),
  )
}

///|
test "positive & negative: 80 B light record layout and zero reserved lanes" {
  let light = make_spot_light_fixture()
  let bytes = match pack_light_record(light) {
    Ok(b) => b
    Err(_) => fail("pack light failed")
  }
  assert_eq(bytes.length(), LIGHT_RECORD_BYTES)
  assert_eq(
    sha256_bytes_hex(bytes),
    "ca62179b35a018a2056dccf637a913f6d66cfa8a05a5cb9c2cbffb7fbc29636c",
  )
  assert_eq(get_u32_le(bytes, 52), 0U)
  assert_eq(get_u32_le(bytes, 56), 0U)
  assert_eq(get_u32_le(bytes, 60), 0U)
  let unpacked = match validate_light_record_bytes(bytes) {
    Ok(l) => l
    Err(_) => fail("validate light failed")
  }
  assert_eq(unpacked, light)
  // Negative: nonzero reserved lane at offset 56
  let bad_pad = mutate_byte(bytes, 56, b'\x01')
  assert_eq(
    validate_light_record_bytes(bad_pad),
    Err(NonZeroReservedPadding(byte_offset=56, value=1U)),
  )
  // Negative: invalid light type
  let bad_type = { ..light, light_type: 9U }
  assert_eq(pack_light_record(bad_type), Err(InvalidLightType(light_type=9U)))
}

///|
test "positive & negative: SWB5-121 reflected ABI descriptor, alignment, and sentinel validation" {
  let canonical = canonical_reflected_abi_layout()
  assert_eq(validate_reflected_abi(canonical, PORTABLE_UNIFORM_OFFSET_ALIGNMENT), Ok(()))
  // Check logical groups 0..3
  let groups = canonical_logical_groups()
  assert_eq(groups.length(), LOGICAL_GROUP_COUNT)
  assert_eq(groups[1].glsl_ubo_points, [4, 5])
  // Alignment & checked record offset
  assert_eq(align_up_checked_spec(UV_TABLE_MAX_BYTES, 256, 4096), Ok(768))
  assert_eq(checked_record_offset_spec(0, 3, 256, 256, 1024), Ok(768))
  assert_eq(
    checked_record_offset_spec(0, 4, 256, 256, 1024),
    Err(OffsetOutOfBounds(reason="record range exceeds buffer capacity")),
  )
  // Negative: shifted material field offset
  let shifted_fields = canonical_material_field_offsets()
  shifted_fields[2] = { name: "pbr_params", byte_offset: 36 }
  let bad_offset = { ..canonical, material_field_offsets: shifted_fields }
  assert_eq(
    validate_reflected_abi(bad_offset, 256),
    Err(ReflectedOffsetMismatch(field="pbr_params", expected=32, actual=36)),
  )
  // Negative: wrong absent-slot sentinel
  let bad_sentinel = { ..canonical, absent_slot_sentinel: 0U }
  assert_eq(
    validate_reflected_abi(bad_sentinel, 256),
    Err(SentinelMismatch(expected=ABSENT_SLOT_SENTINEL, actual=0U)),
  )
  // Negative: unaligned dynamic offset
  let bad_dyn = { ..canonical, dynamic_offset_example: 128 }
  assert_eq(
    validate_reflected_abi(bad_dyn, 256),
    Err(UnalignedDynamicOffset(offset=128, alignment=256)),
  )
  // Negative: wrong UV UBO GLSL binding point
  let bad_bind = { ..canonical, uv_table_glsl_point: 6 }
  assert_eq(
    validate_reflected_abi(bad_bind, 256),
    Err(
      ReflectedBindingMismatch(
        resource="uv_table_glsl",
        expected="binding=5",
        actual="binding=6",
      ),
    ),
  )
}

///|
test "positive: all 9 canonical fragment unit plans pass WebGPU and WebGL2 <= 16 limits incl. SPEC-R2-L01 SSAO unit 15" {
  let wgpu = portable_webgpu_stage_limits()
  let gl2 = portable_webgl2_stage_limits()
  let all_variants : Array[(FragmentVariantKind, Int, String)] = [
    (Unlit, 1, "unused"),
    (CoreMrIblShadow, 11, "unused"),
    (CoreMrIblShadowSsao, 12, "ssao_result"),
    (ClearcoatSheenIblShadow, 14, "unused"),
    (ClearcoatSheenIblShadowSsao, 15, "ssao_result"),
    (MixedClearcoatSheenTransmissionIblShadow, 16, "opaque_snapshot"),
    (ExtendedMixedSpecularTransmissionIblShadow, 16, "opaque_snapshot"),
    (ExtendedOpaqueClearcoatSheenSpecularIblShadowSsao, 16, "ssao_result"),
    (PostOrSsaoPass, 4, "unused"),
  ]
  for i = 0; i < all_variants.length(); i = i + 1 {
    let (kind, exp_count, exp_u15) = all_variants[i]
    let plan = canonical_fragment_variant_plan(kind)
    let r_wgpu = match validate_fragment_unit_plan(plan, wgpu) {
      Ok(s) => s
      Err(_) => fail("WebGPU unit plan failed for " + plan.variant_name)
    }
    let r_gl2 = match validate_fragment_unit_plan(plan, gl2) {
      Ok(s) => s
      Err(_) => fail("WebGL2 unit plan failed for " + plan.variant_name)
    }
    assert_eq(r_wgpu, r_gl2)
    assert_eq(r_wgpu.texture_count, exp_count)
    assert_eq(r_wgpu.sampler_count, exp_count)
    assert_true(r_wgpu.texture_count <= FRAGMENT_MAX_TEXTURES)
    assert_true(r_wgpu.max_texture_unit_index <= FRAGMENT_MAX_UNIT_INDEX)
    assert_eq(r_wgpu.unit_15_role, exp_u15)
  }
}

///|
test "negative: over-budget 17 units, duplicate sampler, out-of-range index 16, and SPEC-R2-L01 unit 15 collisions refused" {
  let wgpu = portable_webgpu_stage_limits()
  // 1. Over-budget 17 textures/samplers
  let mixed = canonical_fragment_variant_plan(
    ExtendedMixedSpecularTransmissionIblShadow,
  )
  let over_bindings = mixed.bindings.copy()
  over_bindings.push({
    unit_index: 16,
    sampler_index: 16,
    role: MaterialOcclusion,
    sampler_kind: Filtering,
    srgb_rgb_only: false,
  })
  let over_plan = { ..mixed, bindings: over_bindings }
  assert_eq(
    validate_fragment_unit_plan(over_plan, wgpu),
    Err(TextureBudgetExceeded(count=17, limit=16)),
  )
  // 2. Duplicate sampler index
  let core = canonical_fragment_variant_plan(CoreMrIblShadow)
  let dup_samp_bindings = core.bindings.copy()
  dup_samp_bindings[1] = { ..dup_samp_bindings[1], sampler_index: 0 }
  let dup_samp_plan = { ..core, bindings: dup_samp_bindings }
  assert_eq(
    validate_fragment_unit_plan(dup_samp_plan, wgpu),
    Err(DuplicateSamplerUnit(sampler_index=0)),
  )
  // 2b. Duplicate texture unit index
  let dup_tex_bindings = core.bindings.copy()
  dup_tex_bindings[2] = { ..dup_tex_bindings[2], unit_index: 1 }
  let dup_tex_plan = { ..core, bindings: dup_tex_bindings }
  assert_eq(
    validate_fragment_unit_plan(dup_tex_plan, wgpu),
    Err(DuplicateTextureUnit(unit_index=1)),
  )
  // 2c. Shadow depth array sampler MUST be Comparison, not Filtering
  let bad_shadow_bindings = core.bindings.copy()
  let shadow_idx = bad_shadow_bindings.length() - 1
  bad_shadow_bindings[shadow_idx] = {
    ..bad_shadow_bindings[shadow_idx],
    sampler_kind: Filtering,
  }
  assert_eq(
    validate_fragment_unit_plan({ ..core, bindings: bad_shadow_bindings }, wgpu),
    Err(ShadowSamplerMustBeComparison(unit_index=14)),
  )
  // 3. Out-of-range binding index 16 even when total count <= 16
  let oor_bindings = [
    {
      unit_index: 16,
      sampler_index: 0,
      role: MaterialBaseColor,
      sampler_kind: Filtering,
      srgb_rgb_only: true,
    },
  ]
  let oor_plan = {
    ..canonical_fragment_variant_plan(Unlit),
    bindings: oor_bindings,
  }
  assert_eq(
    validate_fragment_unit_plan(oor_plan, wgpu),
    Err(UnitIndexOutOfRange(kind="texture", index=16, max_index=15)),
  )
  // 4. SPEC-R2-L01: SSAO bound inside foreground transmissive pass MUST fail
  let bad_ssao_in_trans = {
    ..canonical_fragment_variant_plan(CoreMrIblShadowSsao),
    pass_domain: TransmissiveOrBlended,
  }
  assert_eq(
    validate_fragment_unit_plan(bad_ssao_in_trans, wgpu),
    Err(
      Unit15PolicyViolation(
        reason="SPEC-R2-L01: SSAO unit 15 is allowed only in opaque/masked variants",
      ),
    ),
  )
  // 5. SPEC-R2-L01: Opaque snapshot bound inside opaque pass MUST fail
  let bad_snap_in_opaque = {
    ..canonical_fragment_variant_plan(MixedClearcoatSheenTransmissionIblShadow),
    pass_domain: OpaqueOrMasked,
  }
  assert_eq(
    validate_fragment_unit_plan(bad_snap_in_opaque, wgpu),
    Err(
      Unit15PolicyViolation(
        reason="SPEC-R2-L01: opaque snapshot unit 15 is allowed only in foreground transmissive/blended passes",
      ),
    ),
  )
  // 6. Post pass exceeding 4-unit cap MUST fail
  let post = canonical_fragment_variant_plan(PostOrSsaoPass)
  let post5 = post.bindings.copy()
  post5.push({
    unit_index: 4,
    sampler_index: 4,
    role: PostInput,
    sampler_kind: Filtering,
    srgb_rgb_only: false,
  })
  assert_eq(
    validate_fragment_unit_plan({ ..post, bindings: post5 }, wgpu),
    Err(PostPassUnitBudgetExceeded(count=5, limit=4)),
  )
  // 7. Observed stage limit below portable cap 16 refused
  let low_gl : ObservedStageLimits = {
    backend: WebGl2,
    max_sampled_textures_per_shader_stage: None,
    max_samplers_per_shader_stage: None,
    gl_max_texture_image_units: Some(8),
    null_reason: "WebGPU limits unavailable in WebGL2",
  }
  assert_eq(
    validate_fragment_unit_plan(core, low_gl),
    Err(
      ObservedLimitBelowPortableCap(
        field="MAX_TEXTURE_IMAGE_UNITS",
        observed=8,
        required=16,
      ),
    ),
  )
}

///|
test "positive & negative: SWB5-012 mixed channel packing compatibility and refusal" {
  let samp : SamplerParamsKey = {
    address_u: 10497,
    address_v: 10497,
    min_filter: 9987,
    mag_filter: 9729,
    mip_filter: 9729,
    max_anisotropy: 4,
  }
  let d1 = sha256_string_hex("primary-source-tex")
  let d2 = sha256_string_hex("secondary-source-tex")
  let dp = sha256_string_hex("packed-output-tex")
  let mr : TexturePackSource = {
    slot_name: "metallic_roughness",
    uv_set: 0U,
    affine_m00: 1.0,
    affine_m01: 0.0,
    affine_offset_u: 0.0,
    affine_m10: 0.0,
    affine_m11: 1.0,
    affine_offset_v: 0.0,
    width: 1024,
    height: 1024,
    mip_policy: "full_chain",
    sampler: samp,
    encoding: LinearGb,
    digest_sha256: d1,
  }
  let ao : TexturePackSource = {
    ..mr,
    slot_name: "occlusion",
    encoding: LinearR,
    digest_sha256: d2,
  }
  assert_eq(
    validate_channel_packing(PackAoIntoMrR, mr, ao, dp),
    Ok({
      rule: PackAoIntoMrR,
      primary_digest_sha256: d1,
      secondary_digest_sha256: d2,
      packed_digest_sha256: dp,
      target_unit: 1,
      srgb_rgb_only: false,
    }),
  )
  let sheen_col = { ..mr, slot_name: "sheen_color", encoding: SrgbRgb }
  let sheen_r = { ..ao, slot_name: "sheen_roughness", encoding: LinearRgba }
  assert_eq(
    validate_channel_packing(
      PackSheenRoughnessIntoSheenColorA,
      sheen_col,
      sheen_r,
      dp,
    ),
    Ok({
      rule: PackSheenRoughnessIntoSheenColorA,
      primary_digest_sha256: d1,
      secondary_digest_sha256: d2,
      packed_digest_sha256: dp,
      target_unit: 7,
      srgb_rgb_only: true,
    }),
  )
  let spec_col = { ..mr, slot_name: "specular_color", encoding: SrgbRgb }
  let spec_fac = { ..ao, slot_name: "specular_factor", encoding: LinearRgba }
  assert_eq(
    validate_channel_packing(
      PackSpecularFactorIntoSpecularColorA,
      spec_col,
      spec_fac,
      dp,
    ),
    Ok({
      rule: PackSpecularFactorIntoSpecularColorA,
      primary_digest_sha256: d1,
      secondary_digest_sha256: d2,
      packed_digest_sha256: dp,
      target_unit: 8,
      srgb_rgb_only: true,
    }),
  )
  // Negative control: differing UV set refused
  let ao_bad_uv = { ..ao, uv_set: 1U }
  assert_eq(
    validate_channel_packing(PackAoIntoMrR, mr, ao_bad_uv, dp),
    Err(IncompatiblePacking(rule=PackAoIntoMrR, reason="uv_set indices differ")),
  )
  // Negative control: sRGB AO incompatible with linear MR_R pack
  let ao_bad_enc = { ..ao, encoding: SrgbRgb }
  assert_eq(
    validate_channel_packing(PackAoIntoMrR, mr, ao_bad_enc, dp),
    Err(
      IncompatiblePacking(
        rule=PackAoIntoMrR,
        reason="AO->MR_R packing requires linear metallic-roughness (GB) and linear AO (R)",
      ),
    ),
  )
}

///|
test "positive & negative: SWB5-029 & SWB5-122 WebGPU [0,1] vs WebGL2 [-1,1] projection, depth, V-flip, cube faces" {
  // 1. Perspective: M_gl_to_wgpu * P_gl == P_wgpu
  let p_gl = match perspective_matrix_from_tan_half_fov(WebGl2, 1.0, 1.0, 0.5, 10.5) {
    Ok(m) => m
    Err(_) => fail("p_gl failed")
  }
  let p_wgpu = match
    perspective_matrix_from_tan_half_fov(WebGpu, 1.0, 1.0, 0.5, 10.5) {
    Ok(m) => m
    Err(_) => fail("p_wgpu failed")
  }
  let p_mul = mat4_mul(gl_to_wgpu_z_matrix(), p_gl)
  for i = 0; i < 16; i = i + 1 {
    assert_true(approx_eq(p_mul.m[i], p_wgpu.m[i], tol=0.0000000001))
  }
  // Near (-0.5) and far (-10.5) clip Z boundaries
  let near_gl = match project_view_point_to_ndc(p_gl, { x: 0.0, y: 0.0, z: -0.5 }) {
    Ok(v) => v
    Err(_) => fail("near_gl")
  }
  let far_gl = match project_view_point_to_ndc(p_gl, { x: 0.0, y: 0.0, z: -10.5 }) {
    Ok(v) => v
    Err(_) => fail("far_gl")
  }
  let near_wgpu = match
    project_view_point_to_ndc(p_wgpu, { x: 0.0, y: 0.0, z: -0.5 }) {
    Ok(v) => v
    Err(_) => fail("near_wgpu")
  }
  let far_wgpu = match
    project_view_point_to_ndc(p_wgpu, { x: 0.0, y: 0.0, z: -10.5 }) {
    Ok(v) => v
    Err(_) => fail("far_wgpu")
  }
  assert_true(approx_eq(near_gl.z, -1.0))
  assert_true(approx_eq(far_gl.z, 1.0))
  assert_true(approx_eq(near_wgpu.z, 0.0))
  assert_true(approx_eq(far_wgpu.z, 1.0))
  // Midpoint (-1.0): equivalent stored window depth on both backends
  let mid_gl = match project_view_point_to_ndc(p_gl, { x: 0.0, y: 0.0, z: -1.0 }) {
    Ok(v) => v
    Err(_) => fail("mid_gl")
  }
  let mid_wgpu = match
    project_view_point_to_ndc(p_wgpu, { x: 0.0, y: 0.0, z: -1.0 }) {
    Ok(v) => v
    Err(_) => fail("mid_wgpu")
  }
  let d_gl = match clip_z_to_window_depth(WebGl2, mid_gl.z) {
    Ok(d) => d
    Err(_) => fail("d_gl")
  }
  let d_wgpu = match clip_z_to_window_depth(WebGpu, mid_wgpu.z) {
    Ok(d) => d
    Err(_) => fail("d_wgpu")
  }
  assert_true(approx_eq(d_gl, d_wgpu))
  assert_true(approx_eq(mid_gl.z, 0.05))
  assert_true(approx_eq(mid_wgpu.z, 0.525))
  assert_true(approx_eq(d_gl, 0.525))
  let recon_gl = match window_depth_to_clip_z(WebGl2, d_gl) {
    Ok(z) => z
    Err(_) => fail("recon_gl")
  }
  let recon_wgpu = match window_depth_to_clip_z(WebGpu, d_wgpu) {
    Ok(z) => z
    Err(_) => fail("recon_wgpu")
  }
  assert_true(approx_eq(recon_gl, mid_gl.z))
  assert_true(approx_eq(recon_wgpu, mid_wgpu.z))
  // Negative control (SWB5-029 / SWB5-122): GL projection used unchanged on WebGPU
  // produces negative z_ndc for point at z = -0.75 -> clipped outside WebGPU [0, 1]!
  let wrong_z = match project_view_point_to_ndc(p_gl, { x: 0.0, y: 0.0, z: -0.75 }) {
    Ok(v) => v
    Err(_) => fail("wrong_z")
  }
  assert_true(is_in_clip_z_volume(WebGl2, wrong_z.z))
  assert_false(is_in_clip_z_volume(WebGpu, wrong_z.z))
  assert_eq(
    clip_z_to_window_depth(WebGpu, wrong_z.z),
    Err(WrongClipZConvention(backend=WebGpu, z_ndc=wrong_z.z)),
  )
  // 2. Orthographic: M_gl_to_wgpu * O_gl == O_wgpu
  let o_gl = match orthographic_matrix(WebGl2, -2.0, 2.0, -2.0, 2.0, 1.0, 9.0) {
    Ok(m) => m
    Err(_) => fail("o_gl")
  }
  let o_wgpu = match orthographic_matrix(WebGpu, -2.0, 2.0, -2.0, 2.0, 1.0, 9.0) {
    Ok(m) => m
    Err(_) => fail("o_wgpu")
  }
  let o_mul = mat4_mul(gl_to_wgpu_z_matrix(), o_gl)
  for i = 0; i < 16; i = i + 1 {
    assert_true(approx_eq(o_mul.m[i], o_wgpu.m[i], tol=0.0000000001))
  }
  // 3. Render-target V flip vs untouched material UV + extra-V-flip negative control
  assert_true(approx_eq(sample_render_target_v(WebGpu, 0.25), 0.25))
  assert_true(approx_eq(sample_render_target_v(WebGl2, 0.25), 0.75))
  assert_true(approx_eq(sample_material_uv_v(WebGpu, 0.25), 0.25))
  assert_true(approx_eq(sample_material_uv_v(WebGl2, 0.25), 0.25))
  assert_eq(verify_render_target_sample_v(WebGl2, 0.25, 0.75), Ok(()))
  // Extra V-flip mutant on WebGL2 flips twice -> 1 - (1 - 0.25) = 0.25 != 0.75
  assert_eq(
    verify_render_target_sample_v(WebGl2, 0.25, 0.25),
    Err(ExtraRenderTargetVFlip(expected_v=0.75, actual_v=0.25)),
  )
  assert_eq(readback_row_index(WebGpu, 0, 256), Ok(0))
  assert_eq(readback_row_index(WebGl2, 0, 256), Ok(255))
  // 4. Cube-face directions & seam adjacency
  assert_eq(cube_face_direction(PosX, 0.0, 0.0), { x: 1.0, y: 0.0, z: 0.0 })
  assert_eq(cube_face_direction(NegX, 0.0, 0.0), { x: -1.0, y: 0.0, z: 0.0 })
  assert_eq(cube_face_direction(PosY, 0.0, 0.0), { x: 0.0, y: 1.0, z: 0.0 })
  assert_eq(cube_face_direction(NegY, 0.0, 0.0), { x: 0.0, y: -1.0, z: 0.0 })
  assert_eq(cube_face_direction(PosZ, 0.0, 0.0), { x: 0.0, y: 0.0, z: 1.0 })
  assert_eq(cube_face_direction(NegZ, 0.0, 0.0), { x: 0.0, y: 0.0, z: -1.0 })
  // Seam adjacency: PosZ right edge (s=+1, t=0) == PosX left edge (s=-1, t=0)
  assert_eq(
    cube_face_direction(PosZ, 1.0, 0.0),
    cube_face_direction(PosX, -1.0, 0.0),
  )
  // Seam adjacency: PosZ top edge (s=0, t=-1) == PosY bottom edge (s=0, t=+1)
  assert_eq(
    cube_face_direction(PosZ, 0.0, -1.0),
    cube_face_direction(PosY, 0.0, 1.0),
  )
  // Seam adjacency: PosX right edge (s=+1, t=0) == NegZ left edge (s=-1, t=0)
  assert_eq(
    cube_face_direction(PosX, 1.0, 0.0),
    cube_face_direction(NegZ, -1.0, 0.0),
  )
  // Seam adjacency: PosZ bottom edge (s=0, t=+1) == NegY top edge (s=0, t=-1)
  assert_eq(
    cube_face_direction(PosZ, 0.0, 1.0),
    cube_face_direction(NegY, 0.0, -1.0),
  )
  // 5. Shadow depth format profiles
  let prof_wgpu = backend_convention_profile(WebGpu)
  let prof_gl2 = backend_convention_profile(WebGl2)
  assert_eq(prof_wgpu.shadow_depth_format, "depth32float")
  assert_eq(prof_gl2.shadow_depth_format, "DEPTH_COMPONENT24")
  assert_eq(prof_wgpu.depth_compare_op, "less-equal")
  assert_eq(prof_gl2.depth_compare_op, "LEQUAL")
  assert_eq(prof_wgpu.depth_clear, 1.0)
  assert_eq(prof_gl2.depth_clear, 1.0)
}

///|
test "positive & negative: SWB5-012 material binding cache identity discriminates sampler and generation" {
  let k1 : MaterialBindingCacheKey = {
    shader_variant: "extended_mixed_specular_transmission_ibl_shadow",
    abi_sha256: "3478f4643c87ae2f9eba3875a125a5ab0baf5de8e0557df98bba283381054146",
    material_digest_sha256: "05ef3fcbd2251bdc12556a7f7cd8959b8859bfdb15b9a0bb0534bd03e5bc62fb",
    texture_identities: ["tex0", "tex1"],
    sampler_identities: ["samp_linear_repeat", "samp_linear_clamp"],
    transfer_functions: ["srgb", "linear"],
    format_sample_profile: "rgba16float_msaa4",
    backend: "webgpu",
    device_generation: 1,
  }
  let d1 = material_binding_cache_key_digest(k1)
  let d1_again = material_binding_cache_key_digest(k1)
  assert_eq(d1, d1_again)
  assert_eq(d1.length(), 64)
  // Changing sampler identity MUST change cache digest
  let k_samp = {
    ..k1,
    sampler_identities: ["samp_nearest_repeat", "samp_linear_clamp"],
  }
  assert_not_eq(material_binding_cache_key_digest(k_samp), d1)
  // Changing device generation MUST invalidate cache digest
  let k_gen = { ..k1, device_generation: 2 }
  assert_not_eq(material_binding_cache_key_digest(k_gen), d1)
}

///|
test "positive & negative: WD-SF-008 production arena packing via v5_proofs::align_up_checked & checked_record_offset" {
  let def_mat = default_material_ubo_record()
  let ext_mat = make_extended_material_fixture()
  let uv14 = make_full_14_uv_table_fixture()
  let items : Array[MaterialUploadEntry] = [
    { record: def_mat, uv_entries: [] },
    { record: ext_mat, uv_entries: uv14 },
  ]
  // 2 materials * 256 B = 512 B; UV section base = 512; 2 UV tables * 768 B (aligned 672->768) = 1536 B; total = 2048 B
  let arena = match pack_material_uv_arena(items, 256, 4096) {
    Ok(a) => a
    Err(_) => fail("pack_material_uv_arena failed on valid input")
  }
  assert_eq(arena.material_stride, 256)
  assert_eq(arena.uv_table_stride, 768)
  assert_eq(arena.uv_section_base, 512)
  assert_eq(arena.total_bytes, 2048)
  assert_eq(arena.material_offsets, [0, 256])
  assert_eq(arena.uv_table_offsets, [512, 1280])
  assert_eq(arena.bytes.length(), 2048)
  assert_eq(arena.arena_sha256.length(), 64)
  // Slice out second material (offset 256..512) and verify canonical round-trip & bound uv_table_base == 1280
  let mat1_bytes = Bytes::makei(MATERIAL_UBO_BYTES, fn(i) {
    arena.bytes[256 + i]
  })
  let mat1 = match validate_material_ubo_bytes(mat1_bytes) {
    Ok(r) => r
    Err(_) => fail("arena material 1 failed validation")
  }
  assert_eq(mat1.uv_table_base, 1280U)
  // Slice out second UV table (offset 1280..1280+672) and verify exact golden SHA-256!
  let uv1_bytes = Bytes::makei(UV_TABLE_MAX_BYTES, fn(i) {
    arena.bytes[1280 + i]
  })
  assert_eq(
    sha256_bytes_hex(uv1_bytes),
    "42cdc957d79a7a84daece234a3b5493c8e48a403fc75047da71503c5ab1dd2c4",
  )
  // Negative control: insufficient arena capacity (1536 < 2048) refused by @v5_proofs.checked_record_offset
  assert_eq(
    pack_material_uv_arena(items, 256, 1536),
    Err(OffsetOutOfBounds(reason="UV table section exceeds arena capacity")),
  )
  // Negative control: non-power-of-two alignment refused
  assert_eq(
    pack_material_uv_arena(items, 192, 4096),
    Err(InvalidAlignment(alignment=192)),
  )
  // Negative control: capacity too small for UV stride alignment (672 -> 768 > 700)
  assert_eq(
    pack_material_uv_arena(items, 256, 700),
    Err(AlignmentLimitExceeded(aligned=672, max_limit=700)),
  )
  // Production light array arena packing via @v5_proofs.checked_record_offset
  let spot = make_spot_light_fixture()
  let (lbytes, loffs, lsha) = match pack_light_array_arena([spot, spot, spot], 0, 512) {
    Ok(res) => res
    Err(_) => fail("pack_light_array_arena failed")
  }
  assert_eq(lbytes.length(), 240)
  assert_eq(loffs, [0, 80, 160])
  assert_eq(lsha.length(), 64)
  // Negative control: light array exceeds capacity
  assert_eq(
    pack_light_array_arena([spot, spot, spot], 0, 200),
    Err(OffsetOutOfBounds(reason="light array exceeds arena capacity")),
  )
}

///|
test "positive & negative: SWB5-012 MaterialBindingCache full-key hit, sampler miss, generation restore, and over-budget refusal" {
  let cache = match MaterialBindingCache::new(1) {
    Ok(c) => c
    Err(_) => fail("cache new failed")
  }
  let wgpu = portable_webgpu_stage_limits()
  let plan = canonical_fragment_variant_plan(
    ExtendedMixedSpecularTransmissionIblShadow,
  )
  let k1 : MaterialBindingCacheKey = {
    shader_variant: plan.variant_name,
    abi_sha256: ABI_DESCRIPTOR_SHA256,
    material_digest_sha256: "05ef3fcbd2251bdc12556a7f7cd8959b8859bfdb15b9a0bb0534bd03e5bc62fb",
    texture_identities: ["tex_bc", "tex_mrao"],
    sampler_identities: ["samp_linear_repeat", "samp_linear_clamp"],
    transfer_functions: ["srgb", "linear"],
    format_sample_profile: "rgba16float_msaa4",
    backend: "webgpu",
    device_generation: 1,
  }
  // 1. First lookup -> miss & create
  let e1 = match cache.resolve_or_insert(k1, plan, wgpu) {
    Ok(CacheMissCreated(e)) => e
    _ => fail("expected CacheMissCreated")
  }
  assert_eq(e1.handle_id, 1)
  assert_eq(cache.miss_count(), 1)
  assert_eq(cache.hit_count(), 0)
  // 2. Identical key -> hit reusing handle_id 1
  let e1_hit = match cache.resolve_or_insert(k1, plan, wgpu) {
    Ok(CacheHit(e)) => e
    _ => fail("expected CacheHit")
  }
  assert_eq(e1_hit.handle_id, e1.handle_id)
  assert_eq(cache.hit_count(), 1)
  assert_eq(cache.validate_handle_for_submission(e1.handle_id, k1), Ok(e1))
  // 3. Different sampler MUST NOT alias handle 1
  let k_samp = {
    ..k1,
    sampler_identities: ["samp_nearest_repeat", "samp_linear_clamp"],
  }
  let e2 = match cache.resolve_or_insert(k_samp, plan, wgpu) {
    Ok(CacheMissCreated(e)) => e
    _ => fail("expected new entry on sampler change")
  }
  assert_not_eq(e2.handle_id, e1.handle_id)
  // Pre-submission gate refuses handle 1 when requested key has different sampler
  assert_eq(
    cache.validate_handle_for_submission(e1.handle_id, k_samp),
    Err(
      KeyFieldMismatch(
        reason="submitted binding handle key does not match requested full key",
      ),
    ),
  )
  // 4. Negative control: over-budget variant (17 units) refused BEFORE cache insertion
  let over_bindings = plan.bindings.copy()
  over_bindings.push({
    unit_index: 16,
    sampler_index: 16,
    role: MaterialOcclusion,
    sampler_kind: Filtering,
    srgb_rgb_only: false,
  })
  assert_eq(
    cache.resolve_or_insert(k1, { ..plan, bindings: over_bindings }, wgpu),
    Err(UnitBudgetRejected(TextureBudgetExceeded(count=17, limit=16))),
  )
  // 5. Negative control: device loss / restore advances generation and invalidates old handles
  assert_eq(cache.advance_generation(2), Ok(2))
  assert_eq(cache.entry_count(), 0)
  assert_eq(cache.eviction_count(), 2)
  assert_eq(
    cache.resolve_or_insert(k1, plan, wgpu),
    Err(StaleDeviceGeneration(entry_gen=1, active_gen=2)),
  )
  let k1_gen2 = { ..k1, device_generation: 2 }
  assert_eq(
    cache.validate_handle_for_submission(e1.handle_id, k1_gen2),
    Err(UnknownOrEvictedHandle(handle_id=1)),
  )
  // 6. Negative control: mismatched ABI hash refused
  let k_bad_abi = {
    ..k1_gen2,
    abi_sha256: "0000000000000000000000000000000000000000000000000000000000000000",
  }
  assert_eq(
    cache.resolve_or_insert(k_bad_abi, plan, wgpu),
    Err(
      AbiDigestMismatch(
        expected=ABI_DESCRIPTOR_SHA256,
        actual="0000000000000000000000000000000000000000000000000000000000000000",
      ),
    ),
  )
}

///|
test "positive & negative: SWB5-009 KHR_materials_unlit isolation and mutant rejection on WGSL & GLSL ES 3.00" {
  let wgpu = portable_webgpu_stage_limits()
  let gl2 = portable_webgl2_stage_limits()
  let cfg = default_variant_config(Unlit, alpha_mode=ALPHA_MODE_MASK)
  let prog_wgpu = match generate_shader_program(WebGpu, cfg, wgpu) {
    Ok(p) => p
    Err(_) => fail("unlit WGSL generation failed")
  }
  let prog_gl2 = match generate_shader_program(WebGl2, cfg, gl2) {
    Ok(p) => p
    Err(_) => fail("unlit GLSL generation failed")
  }
  let audit_wgpu = match verify_generated_shader_program(prog_wgpu, wgpu) {
    Ok(a) => a
    Err(_) => fail("unlit WGSL audit failed")
  }
  let audit_gl2 = match verify_generated_shader_program(prog_gl2, gl2) {
    Ok(a) => a
    Err(_) => fail("unlit GLSL audit failed")
  }
  assert_false(audit_wgpu.uses_lighting)
  assert_false(audit_gl2.uses_lighting)
  assert_eq(audit_wgpu.texture_count, 1)
  assert_eq(audit_gl2.texture_count, 1)
  // CPU reference oracle: changing direct light, shadow, and IBL intensities keeps unlit constant
  let s_dark = evaluate_unlit_shading(
    0.8, 0.4, 0.2, 0.9, 0.5, 0.5, 1.0, 1.0, ALPHA_MODE_MASK, 0.5, 0.0, 0.0, 0.0,
  )
  let s_bright = evaluate_unlit_shading(
    0.8, 0.4, 0.2, 0.9, 0.5, 0.5, 1.0, 1.0, ALPHA_MODE_MASK, 0.5, 8.0, 1.0, 5.0,
  )
  assert_eq(s_dark, s_bright)
  assert_false(s_dark.discarded)
  assert_true(approx_eq(s_dark.r, 0.4))
  // Mask cutoff discard
  let s_cut = evaluate_unlit_shading(
    0.8, 0.4, 0.2, 0.2, 0.5, 0.5, 1.0, 1.0, ALPHA_MODE_MASK, 0.5, 1.0, 1.0, 1.0,
  )
  assert_true(s_cut.discarded)
  // Negative control (SWB5-009): unlit mutant multiplying light intensity changes patch & fails shader audit
  let s_mut = evaluate_unlit_shading(
    0.8,
    0.4,
    0.2,
    0.9,
    0.5,
    0.5,
    1.0,
    1.0,
    ALPHA_MODE_MASK,
    0.5,
    8.0,
    1.0,
    5.0,
    inject_light_multiply_mutant=true,
  )
  assert_not_eq(s_mut, s_bright)
  let bad_cfg = { ..cfg, inject_unlit_light_multiply_mutant: true }
  let bad_wgpu = match generate_shader_program(WebGpu, bad_cfg, wgpu) {
    Ok(p) => p
    Err(_) => fail("expected generation of mutant shader")
  }
  let bad_gl2 = match generate_shader_program(WebGl2, bad_cfg, gl2) {
    Ok(p) => p
    Err(_) => fail("expected generation of mutant GLSL shader")
  }
  assert_eq(
    verify_generated_shader_program(bad_wgpu, wgpu),
    Err(
      UnlitLightingLeak(
        reason="SWB5-009: unlit shader must not evaluate or multiply direct lights, shadows, or IBL",
      ),
    ),
  )
  assert_eq(
    verify_generated_shader_program(bad_gl2, gl2),
    Err(
      UnlitLightingLeak(
        reason="SWB5-009: unlit shader must not evaluate or multiply direct lights, shadows, or IBL",
      ),
    ),
  )
}

///|
test "positive & negative: SWB5-121 & SWB5-122 dual WGSL/GLSL ES 3.00 generation across all 9 variants & Z/V fault controls" {
  let wgpu = portable_webgpu_stage_limits()
  let gl2 = portable_webgl2_stage_limits()
  let kinds : Array[FragmentVariantKind] = [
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
  for i = 0; i < kinds.length(); i = i + 1 {
    let k = kinds[i]
    let cfg = default_variant_config(k, double_sided=true, skinned=true)
    let pw = match generate_shader_program(WebGpu, cfg, wgpu) {
      Ok(p) => p
      Err(_) => fail("WGSL gen failed")
    }
    let pg = match generate_shader_program(WebGl2, cfg, gl2) {
      Ok(p) => p
      Err(_) => fail("GLSL gen failed")
    }
    let aw = match verify_generated_shader_program(pw, wgpu) {
      Ok(a) => a
      Err(_) => fail("WGSL audit failed for " + pw.variant_name)
    }
    let ag = match verify_generated_shader_program(pg, gl2) {
      Ok(a) => a
      Err(_) => fail("GLSL audit failed for " + pg.variant_name)
    }
    assert_eq(aw.variant_name, ag.variant_name)
    assert_eq(aw.texture_count, ag.texture_count)
    assert_eq(aw.sampler_count, ag.sampler_count)
    assert_eq(aw.max_unit_index, ag.max_unit_index)
    assert_eq(aw.unit_15_role, ag.unit_15_role)
    assert_eq(aw.uses_lighting, ag.uses_lighting)
    assert_true(aw.texture_count <= FRAGMENT_MAX_TEXTURES)
    assert_true(aw.max_unit_index <= FRAGMENT_MAX_UNIT_INDEX)
  }
  // Negative control (SWB5-122 / SWB5-029): WebGL2 [-1,1] Z projection injected on WebGPU
  let z_mut_cfg = {
    ..default_variant_config(CoreMrIblShadowSsao),
    inject_wrong_gl_z_on_webgpu: true,
  }
  let z_mut_prog = match generate_shader_program(WebGpu, z_mut_cfg, wgpu) {
    Ok(p) => p
    Err(_) => fail("expected z mutant shader")
  }
  assert_eq(
    verify_generated_shader_program(z_mut_prog, wgpu),
    Err(
      CoordinateConventionViolation(
        reason="WebGPU vertex shader uses WebGL2 [-1,1] Z projection unchanged",
      ),
    ),
  )
  // Negative control (SWB5-122 / SWB5-029): extra RT V-flip injected on WebGL2 (SSAO & transmissive & post)
  let v_mut_ssao_cfg = {
    ..default_variant_config(CoreMrIblShadowSsao),
    inject_extra_rt_v_flip_on_webgl2: true,
  }
  let v_mut_ssao = match generate_shader_program(WebGl2, v_mut_ssao_cfg, gl2) {
    Ok(p) => p
    Err(_) => fail("expected v mutant SSAO shader")
  }
  assert_eq(
    verify_generated_shader_program(v_mut_ssao, gl2),
    Err(
      CoordinateConventionViolation(
        reason="WebGL2 fragment shader applies extra render-target V flip",
      ),
    ),
  )
  let v_mut_trans_cfg = {
    ..default_variant_config(ExtendedMixedSpecularTransmissionIblShadow),
    inject_extra_rt_v_flip_on_webgl2: true,
  }
  let v_mut_trans = match generate_shader_program(WebGl2, v_mut_trans_cfg, gl2) {
    Ok(p) => p
    Err(_) => fail("expected v mutant transmissive shader")
  }
  assert_eq(
    verify_generated_shader_program(v_mut_trans, gl2),
    Err(
      CoordinateConventionViolation(
        reason="WebGL2 fragment shader applies extra render-target V flip",
      ),
    ),
  )
}
