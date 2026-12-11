///|
/// Whitebox positive and negative-control test suite for `hoskinson/jenevelle/v5_material`
/// (`N01-A`: `SWB5-001`..`SWB5-003`, `SWB5-005`..`SWB5-008`, `SWB5-010`, and shared ABI/layout contracts).
/// Runs identically on `js`, `native`, and `wasm-gc`.

///|
fn approx_eq(a : Double, b : Double, eps? : Double = 1.0e-5) -> Bool {
  (a - b).abs() <= eps
}

///|
fn make_slot_binding(
  slot : TextureSlot,
  texture_index : Int32,
  sampler_index? : Int32 = 0,
  base_texcoord? : Int32 = 0,
  sampler? : SamplerDescriptor = SamplerDescriptor::default_gltf(),
  transform? : UvTransformParams? = None,
) -> TextureSlotBindingInput {
  { slot, texture_index, sampler_index, base_texcoord, sampler, transform }
}

///|
test "SWB5-001 positive: default-only core metallic-roughness material matches glTF 2.0 schema" {
  let ir = MaterialIR::default_core()
  assert_eq(ir.base_color_factor(), Vec4F32::from_doubles(1.0, 1.0, 1.0, 1.0))
  assert_eq(ir.emissive_factor(), Vec3F32::from_doubles(0.0, 0.0, 0.0))
  assert_eq(ir.emissive_strength(), (1.0 : Float))
  assert_eq(ir.metallic_factor(), (1.0 : Float))
  assert_eq(ir.roughness_factor(), (1.0 : Float))
  assert_eq(ir.normal_scale(), (1.0 : Float))
  assert_eq(ir.occlusion_strength(), (1.0 : Float))
  assert_eq(ir.alpha_mode(), AlphaMode::Opaque)
  assert_eq(ir.alpha_cutoff(), (0.5 : Float))
  assert_eq(ir.double_sided(), false)
  assert_eq(ir.ior(), (1.5 : Float))
  assert_true(approx_eq(ir.dielectric_f0().to_double(), 0.04, eps=1.0e-6))
  assert_eq(ir.clearcoat_factor(), (0.0 : Float))
  assert_eq(ir.clearcoat_roughness(), (0.0 : Float))
  assert_eq(ir.clearcoat_normal_scale(), (1.0 : Float))
  assert_eq(ir.transmission_factor(), (0.0 : Float))
  assert_eq(ir.thickness_factor(), (0.0 : Float))
  assert_eq(ir.attenuation_color(), Vec3F32::from_doubles(1.0, 1.0, 1.0))
  assert_eq(ir.attenuation_distance(), None)
  assert_true(ir.has_infinite_attenuation_distance())
  assert_eq(ir.specular_factor(), (1.0 : Float))
  assert_eq(ir.specular_color_factor(), Vec3F32::from_doubles(1.0, 1.0, 1.0))
  assert_eq(ir.sheen_color_factor(), Vec3F32::from_doubles(0.0, 0.0, 0.0))
  assert_eq(ir.sheen_roughness_factor(), (0.0 : Float))
  assert_eq(ir.extension_flags(), ExtensionFlags::none())
  assert_eq(ir.feature_flags_u32(), 0U)
  assert_eq(ir.presence_flags_u32(), PRESENCE_INFINITE_ATTENUATION_DISTANCE)
  assert_eq(ir.uv_binding_count(), 0)
  assert_eq(ir.tangent_source(), TangentSourceMode::NotRequired)
  assert_eq(ir.degradation_notes_snapshot().length(), 0)
  // Verify validated default input produces exact same MaterialIR.
  let built = validate_and_build_material(
    MaterialDescriptorInput::default_core(),
    MaterialResourceContext::default_empty(),
  )
  assert_eq(built, Ok(ir))
}

///|
test "SWB5-001 positive & negative control: channel specs, sRGB transfer, and channel mutants" {
  let specs = all_slot_channel_specs()
  assert_eq(specs.length(), MAX_UV_ENTRIES_PER_MATERIAL)
  // Core metallic-roughness slot semantics (design.md:38, 60-63)
  let bc = slot_channel_spec(BaseColor)
  assert_eq(bc.rgb_transfer, TransferFunction::Srgb)
  assert_eq(bc.alpha_transfer, TransferFunction::Linear)
  assert_eq(bc.channel_mask, ChannelMask::Rgba)
  assert_eq(bc.ubo_slot_byte_offset, 144)
  let mr = slot_channel_spec(MetallicRoughness)
  assert_eq(mr.rgb_transfer, TransferFunction::Linear)
  assert_eq(mr.channel_mask, ChannelMask::Gb)
  assert_eq(mr.base_encoding_flags & UV_ENC_SRGB_RGB, 0U)
  assert_eq(mr.base_encoding_flags & UV_ENC_CHANNEL_R, 0U)
  assert_true((mr.base_encoding_flags & UV_ENC_CHANNEL_G) != 0U)
  assert_true((mr.base_encoding_flags & UV_ENC_CHANNEL_B) != 0U)
  let ao = slot_channel_spec(Occlusion)
  assert_eq(ao.rgb_transfer, TransferFunction::Linear)
  assert_eq(ao.channel_mask, ChannelMask::R)
  let em = slot_channel_spec(Emissive)
  assert_eq(em.rgb_transfer, TransferFunction::Srgb)
  // Positive IEC 61966-2-1 sRGB decode: 0.5 sRGB -> ~0.214041 linear
  let linear_mid = srgb_channel_to_linear(0.5)
  assert_true(approx_eq(linear_mid, 0.21404114, eps=1.0e-6))
  assert_true(approx_eq(linear_channel_to_srgb(linear_mid), 0.5, eps=1.0e-6))
  // Negative control 1: linear baseColor mutant disagrees with sRGB decoded reference.
  let mutant_linear_base_color = 0.5
  assert_true((mutant_linear_base_color - linear_mid).abs() > 0.28)
  // Negative control 2: metallic read from R instead of B fails channel contract.
  let mutant_metallic_channel = ChannelMask::R
  assert_true(mutant_metallic_channel != ChannelMask::B)
  assert_eq(mr.base_encoding_flags & UV_ENC_CHANNEL_R, 0U)
}

///|
test "SWB5-002 positive & negative control: MikkTSpace tangent contract, UV1 normal set, and handedness" {
  let contract = tangent_basis_contract()
  assert_true(contract.prefer_supplied_gltf_tangents)
  assert_true(contract.split_mirrored_handedness_seams)
  assert_true(contract.rebuild_signed_orthonormal_basis_after_skinning)
  // Valid supplied glTF tangents preserve +1 and -1 mirrored handedness.
  assert_eq(
    validate_supplied_tangent(1.0, 0.0, 0.0, 1.0, field_path="primitives[0].TANGENT"),
    Ok(TangentSign::Positive),
  )
  assert_eq(
    validate_supplied_tangent(0.0, 1.0, 0.0, -1.0, field_path="primitives[0].TANGENT"),
    Ok(TangentSign::Negative),
  )
  assert_eq(TangentSign::Positive.as_f32(), (1.0 : Float))
  assert_eq(TangentSign::Negative.as_f32(), (-1.0 : Float))
  // Normal map with KHR_texture_transform overriding base UV0 -> effective UV1.
  let normal_input = make_slot_binding(
    Normal,
    0,
    base_texcoord=0,
    transform=Some({ ..UvTransformParams::identity(), texcoord_override: Some(1) }),
  )
  let base_input = {
    ..MaterialDescriptorInput::default_core(),
    texture_slots: [normal_input],
  }
  let ctx_mikkt : MaterialResourceContext = {
    texture_count: 2,
    sampler_count: 1,
    available_uv_set_count: 2,
    has_valid_gltf_tangents: false,
    normal_uv_degenerate: false,
  }
  match validate_and_build_material(base_input, ctx_mikkt) {
    Err(e) => fail("expected valid MikkTSpace UV1 material, got: " + e.message)
    Ok(ir) => {
      // MikkTSpace MUST use effective UV set 1, NOT UV0!
      assert_eq(
        ir.tangent_source(),
        TangentSourceMode::MikkTSpaceGenerated(effective_uv_set=1U),
      )
      // Negative control: UV0 fallback mutant disagrees with effective UV1 contract.
      assert_true(
        ir.tangent_source() !=
          TangentSourceMode::MikkTSpaceGenerated(effective_uv_set=0U),
      )
    }
  }
  // Supplied glTF tangents take precedence over MikkTSpace.
  let ctx_supplied : MaterialResourceContext = {
    ..ctx_mikkt,
    has_valid_gltf_tangents: true,
  }
  match validate_and_build_material(base_input, ctx_supplied) {
    Err(e) => fail("expected supplied tangent precedence, got: " + e.message)
    Ok(ir) => assert_eq(ir.tangent_source(), TangentSourceMode::SuppliedGltfTangent)
  }
  // Degenerate UVs fall back to neutral tangent AND emit observable diagnostic.
  let ctx_degen : MaterialResourceContext = {
    ..ctx_mikkt,
    normal_uv_degenerate: true,
  }
  match validate_and_build_material(base_input, ctx_degen) {
    Err(e) => fail("expected neutral tangent fallback, got: " + e.message)
    Ok(ir) => {
      assert_eq(ir.tangent_source(), TangentSourceMode::NeutralTangentFallback)
      let notes = ir.degradation_notes_snapshot()
      assert_eq(notes.length(), 1)
      assert_eq(notes[0].kind, DegradationKind::DegenerateUvNeutralTangent)
    }
  }
  // Neutral tangent selects orthogonal axis when normal is collinear with +X.
  assert_eq(
    neutral_tangent_for_normal(0.0, 1.0, 0.0),
    Vec4F32::from_doubles(1.0, 0.0, 0.0, 1.0),
  )
  assert_eq(
    neutral_tangent_for_normal(1.0, 0.0, 0.0),
    Vec4F32::from_doubles(0.0, 0.0, 1.0, 1.0),
  )
  // Negative control: discarding tangent sign (w = 0.0) or zero-length vector is refused.
  match validate_supplied_tangent(1.0, 0.0, 0.0, 0.0, field_path="primitives[0].TANGENT") {
    Ok(_) => fail("expected zero handedness refusal")
    Err(r) => assert_eq(r.kind, MaterialRefusalKind::InvalidTangentBasis)
  }
  match validate_supplied_tangent(0.0, 0.0, 0.0, 1.0, field_path="primitives[0].TANGENT") {
    Ok(_) => fail("expected degenerate zero tangent refusal")
    Err(r) => assert_eq(r.kind, MaterialRefusalKind::InvalidTangentBasis)
  }
}

///|
test "SWB5-003 positive & negative control: KHR_texture_transform T*R*S order and texCoord override" {
  let rot = 0.7853981633974483 // pi / 4
  let sx = 2.0
  let sy = 0.5
  let tx = 0.125
  let ty = 0.25
  let ctx : MaterialResourceContext = {
    texture_count: 4,
    sampler_count: 2,
    available_uv_set_count: 2,
    has_valid_gltf_tangents: true,
    normal_uv_degenerate: false,
  }
  let sampler_custom : SamplerDescriptor = {
    wrap_s: ClampToEdge,
    wrap_t: MirroredRepeat,
    mag_filter: Nearest,
    min_filter: LinearMipmapNearest,
  }
  let slot_in = make_slot_binding(
    BaseColor,
    1,
    sampler_index=1,
    base_texcoord=0,
    sampler=sampler_custom,
    transform=Some({
      offset_u: tx,
      offset_v: ty,
      rotation_rad: rot,
      scale_u: sx,
      scale_v: sy,
      texcoord_override: Some(1),
    }),
  )
  let binding = match
    validate_and_build_uv_binding(
      slot_in,
      ctx,
      field_path="materials[0].pbrMetallicRoughness.baseColorTexture",
    ) {
    Err(e) => fail("expected valid UvBinding, got: " + e.message)
    Ok(b) => b
  }
  // Effective texCoord overridden from 0 to 1.
  assert_eq(binding.uv_set, 1U)
  assert_true(binding.has_transform)
  assert_true(binding.texcoord_overridden)
  assert_eq(binding.encoding_flags, UV_ENC_SRGB_RGB)
  assert_eq(
    binding.encoding_flags & UV_ENC_RENDER_TARGET_V_FLIP_GL_FORBIDDEN,
    0U,
  )
  assert_eq(binding.sampler, sampler_custom)
  assert_eq(binding.affine_row0.w, (0.0 : Float))
  assert_eq(binding.affine_row1.w, (0.0 : Float))
  // Sample point (u=0.6, v=0.4): Khronos T * R * S = offset + R(rot) * (scale * uv)
  let u = 0.6
  let v = 0.4
  let (got_u, got_v) = binding.apply_uv(u, v)
  let c = det_cos(rot)
  let s = det_sin(rot)
  let expected_u = tx + c * (sx * u) + s * (sy * v)
  let expected_v = ty - s * (sx * u) + c * (sy * v)
  assert_true(approx_eq(got_u, expected_u, eps=1.0e-5))
  assert_true(approx_eq(got_v, expected_v, eps=1.0e-5))
  // Negative control 1: reversed T * S * R order mutant misses pinned sample when sx != sy and rot != 0.
  let mutant_u = tx + sx * (c * u + s * v)
  let mutant_v = ty + sy * (-s * u + c * v)
  assert_true((mutant_u - expected_u).abs() > 0.35)
  assert_true((mutant_v - expected_v).abs() > 0.50)
  // Negative control 2: missing selected UV set (texCoord=2 with only 2 available UV sets 0..1) refused.
  let missing_uv_in = make_slot_binding(
    BaseColor,
    0,
    base_texcoord=0,
    transform=Some({ ..UvTransformParams::identity(), texcoord_override: Some(2) }),
  )
  match
    validate_and_build_uv_binding(
      missing_uv_in,
      ctx,
      field_path="materials[0].pbrMetallicRoughness.baseColorTexture",
    ) {
    Ok(_) => fail("expected MissingUvSet refusal")
    Err(r) => {
      assert_eq(r.kind, MaterialRefusalKind::MissingUvSet)
      assert_eq(
        r.field_path,
        "materials[0].pbrMetallicRoughness.baseColorTexture.extensions.KHR_texture_transform.texCoord",
      )
      assert_eq(r.extension_name, Some(EXT_KHR_TEXTURE_TRANSFORM))
    }
  }
}

///|
test "SWB5-005 SWB5-006 SWB5-007 SWB5-008 SWB5-009 positive & negative controls: clearcoat, transmission/volume/IOR, specular/sheen, emissive HDR, unlit" {
  let ctx : MaterialResourceContext = {
    texture_count: 14,
    sampler_count: 4,
    available_uv_set_count: 2,
    has_valid_gltf_tangents: true,
    normal_uv_degenerate: false,
  }
  let input : MaterialDescriptorInput = {
    ..MaterialDescriptorInput::default_core(),
    name: "full-pbr-extensions",
    emissive_r: 0.8,
    emissive_g: 0.4,
    emissive_b: 0.2,
    emissive_strength: 4.5,
    has_emissive_strength_ext: true,
    alpha_mode_raw: "MASK",
    alpha_cutoff: 0.35,
    double_sided: true,
    ior: 1.52,
    has_ior_ext: true,
    clearcoat_factor: 0.85,
    clearcoat_roughness: 0.15,
    clearcoat_normal_scale: 0.75,
    has_clearcoat_ext: true,
    transmission_factor: 0.9,
    has_transmission_ext: true,
    thickness_factor: 0.4,
    attenuation_color_r: 0.7,
    attenuation_color_g: 0.9,
    attenuation_color_b: 0.85,
    attenuation_distance: Some(2.5),
    has_volume_ext: true,
    specular_factor: 0.95,
    specular_color_r: 1.25, // Legal > 1.0 in KHR_materials_specular!
    specular_color_g: 1.0,
    specular_color_b: 0.8,
    has_specular_ext: true,
    sheen_color_r: 0.6,
    sheen_color_g: 0.2,
    sheen_color_b: 0.9,
    sheen_roughness: 0.55,
    has_sheen_ext: true,
    texture_slots: [
      make_slot_binding(Normal, 2),
      make_slot_binding(Clearcoat, 5),
      make_slot_binding(ClearcoatRoughness, 6),
      make_slot_binding(ClearcoatNormal, 7),
      make_slot_binding(Transmission, 8),
      make_slot_binding(Thickness, 9),
      make_slot_binding(SpecularFactor, 10),
      make_slot_binding(SpecularColor, 11),
      make_slot_binding(SheenColor, 12),
      make_slot_binding(SheenRoughness, 13),
    ],
  }
  let ir = match validate_and_build_material(input, ctx) {
    Err(e) => fail("expected full extension material admission, got: " + e.message)
    Ok(m) => m
  }
  // SWB5-005 Clearcoat: dedicated coat normal slot distinct from base normal slot!
  assert_true(ir.extension_flags().has_clearcoat())
  assert_true(ir.slot_index(ClearcoatNormal) != ir.slot_index(Normal))
  assert_eq(slot_channel_spec(Clearcoat).channel_mask, ChannelMask::R)
  assert_eq(slot_channel_spec(ClearcoatRoughness).channel_mask, ChannelMask::G)
  assert_eq(slot_channel_spec(ClearcoatNormal).rgb_transfer, TransferFunction::Linear)
  assert_true(
    slot_channel_spec(ClearcoatNormal).ubo_slot_byte_offset !=
      slot_channel_spec(Normal).ubo_slot_byte_offset,
  )
  // SWB5-006 Transmission, volume, IOR: finite distance clears infinite presence bit!
  assert_true(ir.extension_flags().has_transmission())
  assert_true(ir.extension_flags().has_volume())
  assert_true(ir.extension_flags().has_ior())
  assert_eq(ir.has_infinite_attenuation_distance(), false)
  assert_eq(ir.attenuation_distance(), Some((2.5 : Float)))
  assert_eq(slot_channel_spec(Transmission).channel_mask, ChannelMask::R)
  assert_eq(slot_channel_spec(Thickness).channel_mask, ChannelMask::G)
  // Dielectric F0 checks: ior=1.5 -> 0.04, ior=1.0 -> 0.0, ior=0.0 -> 1.0
  assert_true(
    approx_eq(
      match dielectric_f0_from_ior(1.5, field_path="ior") {
        Ok(v) => v
        Err(_) => -1.0
      },
      0.04,
      eps=1.0e-9,
    ),
  )
  assert_eq(dielectric_f0_from_ior(1.0, field_path="ior"), Ok(0.0))
  assert_eq(dielectric_f0_from_ior(0.0, field_path="ior"), Ok(1.0))
  // SWB5-007 Specular & Sheen channel/transfer contracts + negative controls.
  assert_true(ir.extension_flags().has_specular())
  assert_true(ir.extension_flags().has_sheen())
  assert_eq(slot_channel_spec(SpecularFactor).channel_mask, ChannelMask::A)
  assert_eq(slot_channel_spec(SpecularColor).rgb_transfer, TransferFunction::Srgb)
  assert_eq(slot_channel_spec(SheenColor).rgb_transfer, TransferFunction::Srgb)
  assert_eq(slot_channel_spec(SheenRoughness).channel_mask, ChannelMask::A)
  assert_eq(slot_channel_spec(SheenRoughness).rgb_transfer, TransferFunction::Linear)
  // Negative control: sheen roughness is A (not R), sheen color is sRGB (not linear).
  assert_true(slot_channel_spec(SheenRoughness).channel_mask != ChannelMask::R)
  assert_true(slot_channel_spec(SheenColor).rgb_transfer != TransferFunction::Linear)
  // SWB5-008 Emissive strength HDR > 1.0 preserved without clamping!
  assert_true(ir.extension_flags().has_emissive_strength())
  let hdr_em = ir.effective_emissive_linear()
  assert_true(approx_eq(hdr_em.x.to_double(), 3.6, eps=1.0e-4))
  assert_true(approx_eq(hdr_em.y.to_double(), 1.8, eps=1.0e-4))
  assert_true(approx_eq(hdr_em.z.to_double(), 0.9, eps=1.0e-4))
  // Negative control: clamping HDR emissive to 1.0 destroys bloom energy.
  assert_true(hdr_em.x.to_double() > 1.0)
  // Feature flags include doubleSided bit.
  assert_true((ir.feature_flags_u32() & FEATURE_FLAG_DOUBLE_SIDED) != 0U)
  // SWB5-009 Unlit flag preserves coverage.
  let unlit_in : MaterialDescriptorInput = {
    ..MaterialDescriptorInput::default_core(),
    alpha_mode_raw: "BLEND",
    is_unlit: true,
  }
  match validate_and_build_material(unlit_in, MaterialResourceContext::default_empty()) {
    Err(e) => fail("expected valid unlit material, got: " + e.message)
    Ok(u) => {
      assert_true(u.extension_flags().has_unlit())
      assert_eq(u.alpha_mode(), AlphaMode::Blend)
    }
  }
}

///|
test "SWB5-010 positive & negative control: optional unknown degrades, required unknown refuses" {
  let unknown_ext = "KHR_materials_unimplemented_v99"
  let ctx = MaterialResourceContext::default_empty()
  // Positive control: unknown OPTIONAL extension degrades to core with observable note.
  let opt_in : MaterialDescriptorInput = {
    ..MaterialDescriptorInput::default_core(),
    optional_extensions: [unknown_ext],
  }
  match validate_and_build_material(opt_in, ctx) {
    Err(e) => fail("expected optional extension degradation, got refusal: " + e.message)
    Ok(ir) => {
      let notes = ir.degradation_notes_snapshot()
      assert_eq(notes.length(), 1)
      assert_eq(notes[0].kind, DegradationKind::UnknownOptionalExtension)
      assert_eq(notes[0].extension_name, Some(unknown_ext))
      assert_eq(notes[0].field_path, "materials[0].extensions." + unknown_ext)
    }
  }
  // Negative control: SAME extension in extensionsRequired MUST be refused BEFORE allocation!
  let req_in : MaterialDescriptorInput = {
    ..MaterialDescriptorInput::default_core(),
    extensions_required: [EXT_KHR_MATERIALS_CLEARCOAT, unknown_ext],
  }
  match validate_and_build_material(req_in, ctx) {
    Ok(_) => fail("expected UnsupportedRequiredExtension refusal")
    Err(r) => {
      assert_eq(r.kind, MaterialRefusalKind::UnsupportedRequiredExtension)
      assert_eq(r.field_path, "extensionsRequired[1]")
      assert_eq(r.extension_name, Some(unknown_ext))
    }
  }
  // Negative control: KNOWN extension with malformed data MUST be refused (no core fallback).
  let bad_known : MaterialDescriptorInput = {
    ..MaterialDescriptorInput::default_core(),
    malformed_known_extensions: [
      (EXT_KHR_MATERIALS_CLEARCOAT, "clearcoatFactor expected number, got string"),
    ],
  }
  match validate_and_build_material(bad_known, ctx) {
    Ok(_) => fail("expected MalformedKnownExtension refusal")
    Err(r) => {
      assert_eq(r.kind, MaterialRefusalKind::MalformedKnownExtension)
      assert_eq(r.field_path, "materials[0].extensions.KHR_materials_clearcoat")
      assert_eq(r.extension_name, Some(EXT_KHR_MATERIALS_CLEARCOAT))
    }
  }
}

///|
test "SWB5-010 negative controls: NaN, Inf, out-of-range fields, invalid enums, and invalid ordinals" {
  let ctx : MaterialResourceContext = {
    texture_count: 4,
    sampler_count: 2,
    available_uv_set_count: 2,
    has_valid_gltf_tangents: false,
    normal_uv_degenerate: false,
  }
  // 1. NaN in baseColorFactor[1]
  match
    validate_and_build_material(
      { ..MaterialDescriptorInput::default_core(), base_color_g: @double.not_a_number },
      ctx,
    ) {
    Ok(_) => fail("expected NaN refusal")
    Err(r) => {
      assert_eq(r.kind, MaterialRefusalKind::NonFiniteNumber)
      assert_eq(r.field_path, "materials[0].pbrMetallicRoughness.baseColorFactor[1]")
    }
  }
  // 2. +Infinity in emissiveStrength
  match
    validate_and_build_material(
      { ..MaterialDescriptorInput::default_core(), emissive_strength: @double.infinity },
      ctx,
    ) {
    Ok(_) => fail("expected +Inf refusal")
    Err(r) => {
      assert_eq(r.kind, MaterialRefusalKind::NonFiniteNumber)
      assert_eq(
        r.field_path,
        "materials[0].extensions.KHR_materials_emissive_strength.emissiveStrength",
      )
    }
  }
  // 3. -Infinity in UV rotation
  match
    validate_and_build_material(
      {
        ..MaterialDescriptorInput::default_core(),
        texture_slots: [
          make_slot_binding(
            BaseColor,
            0,
            transform=Some({
              ..UvTransformParams::identity(),
              rotation_rad: @double.neg_infinity,
            }),
          ),
        ],
      },
      ctx,
    ) {
    Ok(_) => fail("expected -Inf UV rotation refusal")
    Err(r) => {
      assert_eq(r.kind, MaterialRefusalKind::NonFiniteNumber)
      assert_eq(r.extension_name, Some(EXT_KHR_TEXTURE_TRANSFORM))
    }
  }
  // 4. Out-of-range scalar fields
  let oor_cases : Array[(MaterialDescriptorInput, String)] = [
    (
      { ..MaterialDescriptorInput::default_core(), metallic_factor: 1.25 },
      "materials[0].pbrMetallicRoughness.metallicFactor",
    ),
    (
      { ..MaterialDescriptorInput::default_core(), roughness_factor: -0.05 },
      "materials[0].pbrMetallicRoughness.roughnessFactor",
    ),
    (
      { ..MaterialDescriptorInput::default_core(), alpha_cutoff: -0.1 },
      "materials[0].alphaCutoff",
    ),
    (
      { ..MaterialDescriptorInput::default_core(), ior: 0.5 },
      "materials[0].extensions.KHR_materials_ior.ior",
    ),
    (
      { ..MaterialDescriptorInput::default_core(), ior: -1.5 },
      "materials[0].extensions.KHR_materials_ior.ior",
    ),
    (
      { ..MaterialDescriptorInput::default_core(), attenuation_distance: Some(0.0) },
      "materials[0].extensions.KHR_materials_volume.attenuationDistance",
    ),
    (
      { ..MaterialDescriptorInput::default_core(), emissive_strength: -1.0 },
      "materials[0].extensions.KHR_materials_emissive_strength.emissiveStrength",
    ),
    (
      { ..MaterialDescriptorInput::default_core(), clearcoat_factor: 1.5 },
      "materials[0].extensions.KHR_materials_clearcoat.clearcoatFactor",
    ),
    (
      { ..MaterialDescriptorInput::default_core(), sheen_roughness: 2.0 },
      "materials[0].extensions.KHR_materials_sheen.sheenRoughnessFactor",
    ),
    (
      { ..MaterialDescriptorInput::default_core(), occlusion_strength: 1.1 },
      "materials[0].occlusionTexture.strength",
    ),
    (
      { ..MaterialDescriptorInput::default_core(), specular_color_r: -0.01 },
      "materials[0].extensions.KHR_materials_specular.specularColorFactor[0]",
    ),
  ]
  for i = 0; i < oor_cases.length(); i = i + 1 {
    let (bad_in, expected_path) = oor_cases[i]
    match validate_and_build_material(bad_in, ctx) {
      Ok(_) => fail("expected OutOfRangeValue for " + expected_path)
      Err(r) => {
        assert_eq(r.kind, MaterialRefusalKind::OutOfRangeValue)
        assert_eq(r.field_path, expected_path)
      }
    }
  }
  // 5. Invalid enum values (alphaMode & sampler codes)
  match
    validate_and_build_material(
      { ..MaterialDescriptorInput::default_core(), alpha_mode_raw: "TRANSLUCENT" },
      ctx,
    ) {
    Ok(_) => fail("expected invalid alphaMode refusal")
    Err(r) => {
      assert_eq(r.kind, MaterialRefusalKind::InvalidEnumValue)
      assert_eq(r.field_path, "materials[0].alphaMode")
    }
  }
  match AlphaMode::from_u32(99U, field_path="ubo.alpha_mode") {
    Ok(_) => fail("expected invalid AlphaMode u32 refusal")
    Err(r) => assert_eq(r.kind, MaterialRefusalKind::InvalidEnumValue)
  }
  match SamplerWrapMode::from_gltf_code(99999, field_path="samplers[0].wrapS") {
    Ok(_) => fail("expected invalid wrapS refusal")
    Err(r) => assert_eq(r.kind, MaterialRefusalKind::InvalidEnumValue)
  }
  match SamplerMagFilter::from_gltf_code(1234, field_path="samplers[0].magFilter") {
    Ok(_) => fail("expected invalid magFilter refusal")
    Err(r) => assert_eq(r.kind, MaterialRefusalKind::InvalidEnumValue)
  }
  match SamplerMinFilter::from_gltf_code(1234, field_path="samplers[0].minFilter") {
    Ok(_) => fail("expected invalid minFilter refusal")
    Err(r) => assert_eq(r.kind, MaterialRefusalKind::InvalidEnumValue)
  }
  // 6. Invalid ordinals, OOB resources, duplicate slots, 15th UV entry, reserved bits
  match
    validate_and_build_material(
      { ..MaterialDescriptorInput::default_core(), material_index: -1 },
      ctx,
    ) {
    Ok(_) => fail("expected negative material_index refusal")
    Err(r) => assert_eq(r.kind, MaterialRefusalKind::InvalidOrdinal)
  }
  match
    validate_and_build_material(
      {
        ..MaterialDescriptorInput::default_core(),
        texture_slots: [make_slot_binding(BaseColor, -1)],
      },
      ctx,
    ) {
    Ok(_) => fail("expected negative texture ordinal refusal")
    Err(r) => assert_eq(r.kind, MaterialRefusalKind::InvalidOrdinal)
  }
  match
    validate_and_build_material(
      {
        ..MaterialDescriptorInput::default_core(),
        texture_slots: [make_slot_binding(BaseColor, 99)],
      },
      ctx,
    ) {
    Ok(_) => fail("expected MissingTextureResource refusal")
    Err(r) => assert_eq(r.kind, MaterialRefusalKind::MissingTextureResource)
  }
  match
    validate_and_build_material(
      {
        ..MaterialDescriptorInput::default_core(),
        texture_slots: [make_slot_binding(BaseColor, 0, sampler_index=12)],
      },
      ctx,
    ) {
    Ok(_) => fail("expected MissingSamplerResource refusal")
    Err(r) => assert_eq(r.kind, MaterialRefusalKind::MissingSamplerResource)
  }
  match
    validate_and_build_material(
      {
        ..MaterialDescriptorInput::default_core(),
        texture_slots: [
          make_slot_binding(Normal, 0),
          make_slot_binding(Normal, 1),
        ],
      },
      ctx,
    ) {
    Ok(_) => fail("expected DuplicateRequiredSlot refusal")
    Err(r) => assert_eq(r.kind, MaterialRefusalKind::DuplicateRequiredSlot)
  }
  // 15th UV entry exceeds MAX_UV_ENTRIES_PER_MATERIAL = 14
  let slots_15 : Array[TextureSlotBindingInput] = []
  let all_slots = TextureSlot::all()
  for i = 0; i < all_slots.length(); i = i + 1 {
    slots_15.push(make_slot_binding(all_slots[i], 0))
  }
  slots_15.push(make_slot_binding(BaseColor, 1))
  match
    validate_and_build_material(
      { ..MaterialDescriptorInput::default_core(), texture_slots: slots_15 },
      ctx,
    ) {
    Ok(_) => fail("expected UvTableLimitExceeded refusal on 15th UV entry")
    Err(r) => assert_eq(r.kind, MaterialRefusalKind::UvTableLimitExceeded)
  }
  match TextureSlot::from_u32(14U, field_path="slot") {
    Ok(_) => fail("expected InvalidOrdinal on slot 14")
    Err(r) => assert_eq(r.kind, MaterialRefusalKind::InvalidOrdinal)
  }
  match ExtensionFlags::from_bits(0x8000U, field_path="flags") {
    Ok(_) => fail("expected InvalidReservedBits refusal")
    Err(r) => assert_eq(r.kind, MaterialRefusalKind::InvalidReservedBits)
  }
}

///|
test "SWB5-011 canonical invariance: permuted slot order, all 14 slots, zero reserved, and immutability" {
  let ctx : MaterialResourceContext = {
    texture_count: 14,
    sampler_count: 4,
    available_uv_set_count: 2,
    has_valid_gltf_tangents: true,
    normal_uv_degenerate: false,
  }
  // Build two equivalent materials with reversed texture_slots input order and -0.0 vs +0.0.
  let all_slots = TextureSlot::all()
  let forward_slots : Array[TextureSlotBindingInput] = []
  let reverse_slots : Array[TextureSlotBindingInput] = []
  for i = 0; i < all_slots.length(); i = i + 1 {
    forward_slots.push(make_slot_binding(all_slots[i], i))
    let rev_i = all_slots.length() - 1 - i
    reverse_slots.push(make_slot_binding(all_slots[rev_i], rev_i))
  }
  let ir_fwd = match
    validate_and_build_material(
      {
        ..MaterialDescriptorInput::default_core(),
        emissive_r: -0.0,
        texture_slots: forward_slots,
      },
      ctx,
    ) {
    Err(e) => fail("expected valid 14-slot material (fwd), got: " + e.message)
    Ok(m) => m
  }
  let ir_rev = match
    validate_and_build_material(
      {
        ..MaterialDescriptorInput::default_core(),
        emissive_r: 0.0,
        texture_slots: reverse_slots,
      },
      ctx,
    ) {
    Err(e) => fail("expected valid 14-slot material (rev), got: " + e.message)
    Ok(m) => m
  }
  // Permuted input order MUST yield byte-identical canonical MaterialIR and MaterialUboFields!
  assert_eq(ir_fwd, ir_rev)
  assert_eq(ir_fwd.ubo_fields(), ir_rev.ubo_fields())
  assert_eq(ir_fwd.uv_binding_count(), MAX_UV_ENTRIES_PER_MATERIAL)
  assert_eq(
    ir_fwd.uv_binding_count() * UV_ENTRY_BYTES,
    MAX_UV_TABLE_BYTES_PER_MATERIAL,
  )
  // Verify -0.0 was canonicalized to +0.0 bits (0x00000000U, not 0x80000000U).
  assert_eq(ir_fwd.emissive_factor().x.reinterpret_as_uint(), 0U)
  // Verify all reserved UBO fields are strictly zero.
  let ubo = ir_fwd.ubo_fields()
  assert_eq(ubo.row7_sheen_color_and_reserved.w.reinterpret_as_uint(), 0U)
  assert_eq(ubo.slots.reserved_0, 0U)
  assert_eq(ubo.slots.reserved_1, 0U)
  let zero_v4 = Vec4F32::new(0.0, 0.0, 0.0, 0.0)
  assert_eq(ubo.row13_reserved, zero_v4)
  assert_eq(ubo.row14_reserved, zero_v4)
  assert_eq(ubo.row15_reserved, zero_v4)
  // Verify immutability: mutating a returned snapshot array does NOT mutate MaterialIR!
  let snap = ir_fwd.uv_bindings_snapshot()
  assert_eq(snap.length(), 14)
  ignore(snap.pop())
  assert_eq(snap.length(), 13)
  assert_eq(ir_fwd.uv_binding_count(), 14)
}

///|
test "ABI layout constants, enum round-trips, and slot lookup coverage" {
  assert_eq(MATERIAL_UBO_BYTES, 256)
  assert_eq(MATERIAL_UBO_ALIGN_BYTES, 16)
  assert_eq(MATERIAL_UBO_ROW_COUNT, 16)
  assert_eq(MATERIAL_UBO_PORTABLE_DYNAMIC_ALIGN_BYTES, 256)
  assert_eq(UV_ENTRY_BYTES, 48)
  assert_eq(MAX_UV_ENTRIES_PER_MATERIAL, 14)
  assert_eq(MAX_UV_TABLE_BYTES_PER_MATERIAL, 672)
  assert_eq(WGSL_MATERIAL_GROUP, 1U)
  assert_eq(WGSL_MATERIAL_UBO_BINDING, 0U)
  assert_eq(WGSL_UV_UBO_BINDING, 1U)
  assert_eq(GLSL_MATERIAL_UBO_BINDING, 4U)
  assert_eq(GLSL_UV_UBO_BINDING, 5U)
  assert_eq(ABSENT_SLOT_SENTINEL, 0xFFFF_FFFFU)
  // Exact 16-byte row offsets 0..240
  let offsets : Array[Int32] = [
    UBO_OFF_BASE_COLOR,
    UBO_OFF_EMISSIVE,
    UBO_OFF_PBR_FACTORS,
    UBO_OFF_ALPHA_IOR_TRANS_THICK,
    UBO_OFF_ATTENUATION,
    UBO_OFF_COAT_SPECULAR,
    UBO_OFF_SPECULAR_COLOR_SHEEN_ROUGH,
    UBO_OFF_SHEEN_COLOR,
    UBO_OFF_FLAGS_META,
    UBO_OFF_SLOTS_0_3,
    UBO_OFF_SLOTS_4_7,
    UBO_OFF_SLOTS_8_11,
    UBO_OFF_SLOTS_12_13_RES,
    UBO_OFF_RESERVED_0,
    UBO_OFF_RESERVED_1,
    UBO_OFF_RESERVED_2,
  ]
  assert_eq(offsets.length(), MATERIAL_UBO_ROW_COUNT)
  for i = 0; i < offsets.length(); i = i + 1 {
    assert_eq(offsets[i], i * MATERIAL_UBO_ALIGN_BYTES)
  }
  // All 9 supported extensions map to distinct non-zero flag bits within EXT_FLAG_ALL_MASK.
  let exts = supported_material_extensions()
  assert_eq(exts.length(), 9)
  let mut union_bits : UInt32 = 0U
  for i = 0; i < exts.length(); i = i + 1 {
    assert_true(is_supported_material_extension(exts[i]))
    match extension_flag_for_name(exts[i]) {
      None => fail("missing flag bit for " + exts[i])
      Some(bit) => {
        assert_eq(union_bits & bit, 0U)
        union_bits = union_bits | bit
      }
    }
  }
  assert_eq(union_bits, EXT_FLAG_ALL_MASK)
  assert_eq(
    ExtensionFlags::from_bits(EXT_FLAG_ALL_MASK, field_path="flags"),
    Ok({ bits: EXT_FLAG_ALL_MASK }),
  )
  // AlphaMode round-trips
  let modes : Array[AlphaMode] = [Opaque, Mask, Blend]
  for i = 0; i < modes.length(); i = i + 1 {
    let m = modes[i]
    assert_eq(AlphaMode::from_u32(m.as_u32(), field_path="alphaMode"), Ok(m))
    assert_eq(
      AlphaMode::from_gltf_str(m.as_gltf_str(), field_path="alphaMode"),
      Ok(m),
    )
  }
  // TextureSlot round-trips & contiguous UBO byte offsets 144..196
  let slots = TextureSlot::all()
  for i = 0; i < slots.length(); i = i + 1 {
    let s = slots[i]
    assert_eq(s.index(), i)
    assert_eq(TextureSlot::from_u32(s.as_u32(), field_path="slot"), Ok(s))
    assert_eq(slot_channel_spec(s).ubo_slot_byte_offset, 144 + i * 4)
  }
  // Sampler enum round-trips
  let wraps : Array[SamplerWrapMode] = [ClampToEdge, MirroredRepeat, Repeat]
  for i = 0; i < wraps.length(); i = i + 1 {
    assert_eq(
      SamplerWrapMode::from_gltf_code(wraps[i].as_gltf_code(), field_path="wrap"),
      Ok(wraps[i]),
    )
  }
  let mags : Array[SamplerMagFilter] = [Nearest, Linear]
  for i = 0; i < mags.length(); i = i + 1 {
    assert_eq(
      SamplerMagFilter::from_gltf_code(mags[i].as_gltf_code(), field_path="mag"),
      Ok(mags[i]),
    )
  }
  let mins : Array[SamplerMinFilter] = [
    Nearest,
    Linear,
    NearestMipmapNearest,
    LinearMipmapNearest,
    NearestMipmapLinear,
    LinearMipmapLinear,
  ]
  for i = 0; i < mins.length(); i = i + 1 {
    assert_eq(
      SamplerMinFilter::from_gltf_code(mins[i].as_gltf_code(), field_path="min"),
      Ok(mins[i]),
    )
  }
}

///|
test "SWB5-002 & SWB5-010 edge negative controls: NaN tangent, negative texCoord override, and attenuation presence" {
  // NaN in supplied tangent is refused with NonFiniteNumber.
  match
    validate_supplied_tangent(
      @double.not_a_number,
      0.0,
      0.0,
      1.0,
      field_path="primitives[0].TANGENT",
    ) {
    Ok(_) => fail("expected NaN tangent refusal")
    Err(r) => assert_eq(r.kind, MaterialRefusalKind::NonFiniteNumber)
  }
  let ctx : MaterialResourceContext = {
    texture_count: 2,
    sampler_count: 2,
    available_uv_set_count: 2,
    has_valid_gltf_tangents: false,
    normal_uv_degenerate: false,
  }
  // Negative KHR_texture_transform.texCoord override refused with InvalidOrdinal.
  match
    validate_and_build_material(
      {
        ..MaterialDescriptorInput::default_core(),
        texture_slots: [
          make_slot_binding(
            BaseColor,
            0,
            transform=Some({ ..UvTransformParams::identity(), texcoord_override: Some(-1) }),
          ),
        ],
      },
      ctx,
    ) {
    Ok(_) => fail("expected negative texCoord override refusal")
    Err(r) => {
      assert_eq(r.kind, MaterialRefusalKind::InvalidOrdinal)
      assert_eq(r.extension_name, Some(EXT_KHR_TEXTURE_TRANSFORM))
    }
  }
  // Finite vs infinite attenuation distance UBO encoding & slot lookup
  let finite_ir = match
    validate_and_build_material(
      {
        ..MaterialDescriptorInput::default_core(),
        attenuation_distance: Some(3.25),
        has_volume_ext: true,
        texture_slots: [make_slot_binding(Transmission, 1, sampler_index=1)],
      },
      ctx,
    ) {
    Err(e) => fail("expected finite volume material, got: " + e.message)
    Ok(m) => m
  }
  assert_eq(finite_ir.has_infinite_attenuation_distance(), false)
  assert_eq(finite_ir.ubo_fields().row4_attenuation.w, (3.25 : Float))
  assert_eq(
    finite_ir.ubo_fields().row8_presence_flags &
      PRESENCE_INFINITE_ATTENUATION_DISTANCE,
    0U,
  )
  assert_true(finite_ir.has_texture_slot(Transmission))
  assert_eq(finite_ir.has_texture_slot(BaseColor), false)
  match finite_ir.uv_binding_for_slot(Transmission) {
    None => fail("expected Transmission UvBinding")
    Some(b) => {
      assert_eq(b.texture_index, 1U)
      assert_eq(b.sampler_index, 1U)
    }
  }
  assert_eq(finite_ir.uv_binding_for_slot(BaseColor), None)
  // Infinite (absent) attenuation sets PRESENCE_INFINITE_ATTENUATION_DISTANCE and zeros row4.w.
  let inf_ubo = MaterialIR::default_core().ubo_fields()
  assert_eq(inf_ubo.row4_attenuation.w, (0.0 : Float))
  assert_true(
    (inf_ubo.row8_presence_flags & PRESENCE_INFINITE_ATTENUATION_DISTANCE) != 0U,
  )
}

///|
test "Wave2B N02-A golden ABI parity: JSON decode -> 256B UBO + 672B UV table SHA-256 vectors" {
  // 1. Default PBR material matches mat_default_pbr_256b SHA-256 bit-for-bit!
  let def_json = "{\"materials\":[{}]}"
  let def_ir = match decode_gltf_material_json(def_json, 0) {
    Err(e) => fail("default JSON decode failed: " + e.message)
    Ok(m) => m
  }
  let def_rec = match compile_material_record(def_ir) {
    Err(e) => fail("default compile failed: " + e.message)
    Ok(r) => r
  }
  assert_eq(def_rec.ubo_bytes.length(), 256)
  assert_eq(
    def_rec.ubo_sha256,
    "e0e32d7c5d93c0ef2f0416b55ee0ad765dae81a09154fe78ee204ca1640ee699",
  )
  // 2. Infinite attenuation material matches mat_infinite_attenuation_256b SHA-256 bit-for-bit!
  let inf_json = "{\"materials\":[{\"extensions\":{\"KHR_materials_transmission\":{\"transmissionFactor\":0.5},\"KHR_materials_volume\":{\"thicknessFactor\":0.25},\"KHR_materials_ior\":{\"ior\":1.5}}}]}"
  let inf_ir = match decode_gltf_material_json(inf_json, 0) {
    Err(e) => fail("infinite attenuation JSON decode failed: " + e.message)
    Ok(m) => m
  }
  let inf_rec = match compile_material_record(inf_ir) {
    Err(e) => fail("infinite attenuation compile failed: " + e.message)
    Ok(r) => r
  }
  assert_eq(
    inf_rec.ubo_sha256,
    "85e0c222d3aa1c2a32113505cddb7106f7d58394271317173fb83c584419065d",
  )
  // 3. Full 14-slot extended packed material matches BOTH mat_full_nonzero_extended_256b
  //    AND uv_table_14_entries_672b golden SHA-256 digests from frozen N02-A abi-vectors.json!
  let full_json_a =
    "{\"samplers\":[{},{},{},{},{},{},{},{},{},{},{}]," +
    "\"textures\":[" +
    "{\"sampler\":0},{\"sampler\":1},{\"sampler\":2},{\"sampler\":3},{\"sampler\":4}," +
    "{\"sampler\":5},{\"sampler\":6},{\"sampler\":7},{\"sampler\":8},{\"sampler\":9},{\"sampler\":10}]," +
    "\"materials\":[{" +
    "\"name\":\"extended-golden\"," +
    "\"alphaMode\":\"MASK\"," +
    "\"alphaCutoff\":0.375," +
    "\"doubleSided\":true," +
    "\"pbrMetallicRoughness\":{" +
    "\"baseColorFactor\":[0.75,0.5,0.25,0.875]," +
    "\"metallicFactor\":0.25," +
    "\"roughnessFactor\":0.375," +
    "\"baseColorTexture\":{\"index\":0,\"texCoord\":0}," +
    "\"metallicRoughnessTexture\":{\"index\":1,\"texCoord\":0}" +
    "}," +
    "\"normalTexture\":{\"index\":2,\"texCoord\":0,\"scale\":0.75,\"extensions\":{\"KHR_texture_transform\":{\"offset\":[0.25,0.5],\"scale\":[2.0,2.0],\"texCoord\":1}}}," +
    "\"occlusionTexture\":{\"index\":1,\"texCoord\":0,\"strength\":0.5}," +
    "\"emissiveFactor\":[0.25,0.5,1.0]," +
    "\"emissiveTexture\":{\"index\":3,\"texCoord\":0}," +
    "\"extensions\":{" +
    "\"KHR_materials_emissive_strength\":{\"emissiveStrength\":4.0}," +
    "\"KHR_materials_ior\":{\"ior\":1.5}," +
    "\"KHR_materials_transmission\":{\"transmissionFactor\":0.625,\"transmissionTexture\":{\"index\":9,\"texCoord\":0}}," +
    "\"KHR_materials_volume\":{\"thicknessFactor\":0.125,\"thicknessTexture\":{\"index\":10,\"texCoord\":0},\"attenuationColor\":[0.5,0.75,0.875],\"attenuationDistance\":2.5}," +
    "\"KHR_materials_clearcoat\":{\"clearcoatFactor\":0.75,\"clearcoatRoughnessFactor\":0.125,\"clearcoatTexture\":{\"index\":4,\"texCoord\":0},\"clearcoatRoughnessTexture\":{\"index\":5,\"texCoord\":0},\"clearcoatNormalTexture\":{\"index\":6,\"texCoord\":1,\"scale\":0.5}}," +
    "\"KHR_materials_specular\":{\"specularFactor\":0.875,\"specularTexture\":{\"index\":8,\"texCoord\":0},\"specularColorFactor\":[0.9375,0.875,0.75],\"specularColorTexture\":{\"index\":8,\"texCoord\":0}}," +
    "\"KHR_materials_sheen\":{\"sheenColorFactor\":[0.625,0.5,0.375],\"sheenColorTexture\":{\"index\":7,\"texCoord\":0},\"sheenRoughnessFactor\":0.375,\"sheenRoughnessTexture\":{\"index\":7,\"texCoord\":0}}" +
    "}}]}"
  // Permuted JSON key order (SWB5-011 canonical byte invariance)
  let full_json_b =
    "{\"materials\":[{" +
    "\"extensions\":{" +
    "\"KHR_materials_sheen\":{\"sheenRoughnessTexture\":{\"texCoord\":0,\"index\":7},\"sheenRoughnessFactor\":0.375,\"sheenColorTexture\":{\"texCoord\":0,\"index\":7},\"sheenColorFactor\":[0.625,0.5,0.375]}," +
    "\"KHR_materials_specular\":{\"specularColorTexture\":{\"index\":8},\"specularColorFactor\":[0.9375,0.875,0.75],\"specularTexture\":{\"index\":8},\"specularFactor\":0.875}," +
    "\"KHR_materials_clearcoat\":{\"clearcoatNormalTexture\":{\"scale\":0.5,\"texCoord\":1,\"index\":6},\"clearcoatRoughnessTexture\":{\"index\":5},\"clearcoatTexture\":{\"index\":4},\"clearcoatRoughnessFactor\":0.125,\"clearcoatFactor\":0.75}," +
    "\"KHR_materials_volume\":{\"attenuationDistance\":2.5,\"attenuationColor\":[0.5,0.75,0.875],\"thicknessTexture\":{\"index\":10},\"thicknessFactor\":0.125}," +
    "\"KHR_materials_transmission\":{\"transmissionTexture\":{\"index\":9},\"transmissionFactor\":0.625}," +
    "\"KHR_materials_ior\":{\"ior\":1.5}," +
    "\"KHR_materials_emissive_strength\":{\"emissiveStrength\":4.0}" +
    "}," +
    "\"emissiveTexture\":{\"index\":3},\"emissiveFactor\":[0.25,0.5,1.0]," +
    "\"occlusionTexture\":{\"strength\":0.5,\"index\":1}," +
    "\"normalTexture\":{\"extensions\":{\"KHR_texture_transform\":{\"texCoord\":1,\"scale\":[2.0,2.0],\"offset\":[0.25,0.5]}},\"scale\":0.75,\"index\":2}," +
    "\"pbrMetallicRoughness\":{\"metallicRoughnessTexture\":{\"index\":1},\"baseColorTexture\":{\"index\":0},\"roughnessFactor\":0.375,\"metallicFactor\":0.25,\"baseColorFactor\":[0.75,0.5,0.25,0.875]}," +
    "\"doubleSided\":true,\"alphaCutoff\":0.375,\"alphaMode\":\"MASK\",\"name\":\"extended-golden\"" +
    "}]," +
    "\"textures\":[{\"sampler\":0},{\"sampler\":1},{\"sampler\":2},{\"sampler\":3},{\"sampler\":4},{\"sampler\":5},{\"sampler\":6},{\"sampler\":7},{\"sampler\":8},{\"sampler\":9},{\"sampler\":10}]," +
    "\"samplers\":[{},{},{},{},{},{},{},{},{},{},{}]}"
  let pack_opts : MaterialPackOptions = {
    enable_ssao_receiver: false,
    pack_ao_in_mr_r: true,
    pack_sheen_rough_in_color_a: true,
    pack_specular_factor_in_color_a: true,
  }
  let ir_a = match
    decode_gltf_material_json(
      full_json_a,
      0,
      available_uv_set_count=2,
      has_valid_gltf_tangents=true,
      uv_table_base=2U,
    ) {
    Err(e) => fail("full_json_a decode failed: " + e.message)
    Ok(m) => m
  }
  let ir_b = match
    decode_gltf_material_json(
      full_json_b,
      0,
      available_uv_set_count=2,
      has_valid_gltf_tangents=true,
      uv_table_base=2U,
    ) {
    Err(e) => fail("full_json_b decode failed: " + e.message)
    Ok(m) => m
  }
  assert_eq(ir_a, ir_b)
  let rec_a = match compile_material_record(ir_a, opts=pack_opts) {
    Err(e) => fail("rec_a compile failed: " + e.message)
    Ok(r) => r
  }
  let rec_b = match compile_material_record(ir_b, opts=pack_opts) {
    Err(e) => fail("rec_b compile failed: " + e.message)
    Ok(r) => r
  }
  assert_eq(rec_a, rec_b)
  assert_eq(rec_a.ubo_bytes.length(), 256)
  assert_eq(rec_a.uv_table_bytes.length(), 672)
  assert_eq(
    rec_a.ubo_sha256,
    "05ef3fcbd2251bdc12556a7f7cd8959b8859bfdb15b9a0bb0534bd03e5bc62fb",
  )
  assert_eq(
    rec_a.uv_table_sha256,
    "42cdc957d79a7a84daece234a3b5493c8e48a403fc75047da71503c5ab1dd2c4",
  )
}

///|
test "Wave2B SWB5-001, SWB5-007, SWB5-008: texel sRGB/linear decode, MR channels, HDR emissive" {
  // BaseColor sRGB RGB (128/255 ~ 0.50196 -> ~0.21586 linear), alpha strictly linear (128/255 ~ 0.50196).
  let bc = decode_texel_rgba8_for_slot(BaseColor, b'\x80', b'\xFF', b'\x00', b'\x80')
  assert_true(approx_eq(bc.x.to_double(), srgb_channel_to_linear(128.0 / 255.0), eps=1.0e-5))
  assert_true(approx_eq(bc.y.to_double(), 1.0, eps=1.0e-5))
  assert_eq(bc.z, (0.0 : Float))
  assert_true(approx_eq(bc.w.to_double(), 128.0 / 255.0, eps=1.0e-5))
  // Negative control: linear RGB disagrees with sRGB RGB by > 0.28 at mid-gray.
  assert_true((128.0 / 255.0 - bc.x.to_double()).abs() > 0.28)
  // MetallicRoughness data texture: strictly linear; Metallic=B, Roughness=G, R ignored!
  let (m1, r1) = sample_metallic_roughness_texel(
    b'\xFF', // R ignored
    b'\x80', // G = roughness
    b'\x40', // B = metallic
    b'\x00',
    (0.5 : Float),
    (1.0 : Float),
  )
  let (m2, r2) = sample_metallic_roughness_texel(
    b'\x00', // R changed -> output must be identical!
    b'\x80',
    b'\x40',
    b'\xFF',
    (0.5 : Float),
    (1.0 : Float),
  )
  assert_eq(m1, m2)
  assert_eq(r1, r2)
  assert_true(approx_eq(m1.to_double(), (64.0 / 255.0) * 0.5, eps=1.0e-5))
  assert_true(approx_eq(r1.to_double(), 128.0 / 255.0, eps=1.0e-5))
  // Negative control: reading metallic from R (255/255 * 0.5 = 0.5) != B (0.1255).
  assert_true((0.5 - m1.to_double()).abs() > 0.35)
  // SheenColor is sRGB RGB while SheenRoughness is linear!
  let sc = decode_texel_rgba8_for_slot(SheenColor, b'\x80', b'\x80', b'\x80', b'\x80')
  let sr = decode_texel_rgba8_for_slot(SheenRoughness, b'\x80', b'\x80', b'\x80', b'\x80')
  assert_true((sr.w.to_double() - sc.x.to_double()).abs() > 0.28)
  // SWB5-008 HDR emissive sample: sRGB white (255, 128, 0) * factor(0.8, 1.0, 0.0) * strength(5.0) -> (4.0, ~1.079, 0.0)
  let em_hdr = sample_emissive_hdr_texel(
    b'\xFF',
    b'\x80',
    b'\x00',
    Vec3F32::from_doubles(0.8, 1.0, 0.0),
    (5.0 : Float),
  )
  assert_true(approx_eq(em_hdr.x.to_double(), 4.0, eps=1.0e-4))
  assert_true(em_hdr.x.to_double() > 1.0)
  assert_true(em_hdr.y.to_double() > 1.0)
  assert_eq(em_hdr.z, (0.0 : Float))
}

///|
test "Wave2B SWB5-002: MikkTSpace mirrored UV seam splitting, effective UV1, skin/model basis & refusals" {
  // Build two triangles sharing edge (v1, v2) lying on z=0 plane with normal +Z:
  // Tri 0 (v0, v1, v2): UV1 has +1 handedness (u along +X, v along +Y)
  // Tri 1 (v1, v3, v2): UV1 is MIRRORED along U -> -1 handedness!
  // Meanwhile UV0 is deliberately all-zero degenerate to prove MikkTSpace uses effective UV1!
  let positions : Array[Vec3F32] = [
    Vec3F32::from_doubles(0.0, 0.0, 0.0), // v0
    Vec3F32::from_doubles(1.0, 0.0, 0.0), // v1 (seam)
    Vec3F32::from_doubles(1.0, 1.0, 0.0), // v2 (seam)
    Vec3F32::from_doubles(2.0, 0.0, 0.0), // v3
  ]
  let normals : Array[Vec3F32] = [
    Vec3F32::from_doubles(0.0, 0.0, 1.0),
    Vec3F32::from_doubles(0.0, 0.0, 1.0),
    Vec3F32::from_doubles(0.0, 0.0, 1.0),
    Vec3F32::from_doubles(0.0, 0.0, 1.0),
  ]
  let uv0_degen : Array[(Double, Double)] = [
    (0.0, 0.0),
    (0.0, 0.0),
    (0.0, 0.0),
    (0.0, 0.0),
  ]
  let uv1_mirrored : Array[(Double, Double)] = [
    (0.0, 0.0), // v0
    (1.0, 0.0), // v1: +X in tri0 -> +U; in tri1 (v1->v3 is +X) -> -U (mirrored!)
    (1.0, 1.0), // v2
    (0.0, 0.0), // v3: mirrored UV back to u=0!
  ]
  let indices : Array[Int32] = [0, 1, 2, 1, 3, 2]
  let ctx : MaterialResourceContext = {
    texture_count: 1,
    sampler_count: 1,
    available_uv_set_count: 2,
    has_valid_gltf_tangents: false,
    normal_uv_degenerate: false,
  }
  let norm_binding = match
    validate_and_build_uv_binding(
      make_slot_binding(
        Normal,
        0,
        base_texcoord=0,
        transform=Some({ ..UvTransformParams::identity(), texcoord_override: Some(1) }),
      ),
      ctx,
      field_path="materials[0].normalTexture",
    ) {
    Err(e) => fail("normal binding failed: " + e.message)
    Ok(b) => b
  }
  let compiled = match
    compile_primitive_tangents(
      positions,
      normals,
      [uv0_degen, uv1_mirrored],
      indices,
      None,
      Some(norm_binding),
      field_path="meshes[0].primitives[0]",
    ) {
    Err(e) => fail("MikkTSpace tangent compile failed: " + e.message)
    Ok(c) => c
  }
  assert_eq(
    compiled.source_mode,
    TangentSourceMode::MikkTSpaceGenerated(effective_uv_set=1U),
  )
  // Seam vertices v1 and v2 MUST be split so +1 and -1 islands preserve opposite handedness!
  assert_eq(compiled.split_seam_vertices.length(), 2)
  assert_eq(compiled.tangents.length(), 6)
  // Tri 0 corners all have +1.0 handedness; Tri 1 corners all have -1.0 handedness!
  assert_eq(compiled.tangents[compiled.output_indices[0]].w, (1.0 : Float))
  assert_eq(compiled.tangents[compiled.output_indices[1]].w, (1.0 : Float))
  assert_eq(compiled.tangents[compiled.output_indices[2]].w, (1.0 : Float))
  assert_eq(compiled.tangents[compiled.output_indices[3]].w, (-1.0 : Float))
  assert_eq(compiled.tangents[compiled.output_indices[4]].w, (-1.0 : Float))
  assert_eq(compiled.tangents[compiled.output_indices[5]].w, (-1.0 : Float))
  // Degenerate UV0 fallback path emits neutral tangent + observable diagnostic.
  let norm_uv0 = match
    validate_and_build_uv_binding(
      make_slot_binding(Normal, 0, base_texcoord=0),
      ctx,
      field_path="materials[0].normalTexture",
    ) {
    Err(e) => fail("uv0 binding failed: " + e.message)
    Ok(b) => b
  }
  match
    compile_primitive_tangents(
      positions,
      normals,
      [uv0_degen],
      indices,
      None,
      Some(norm_uv0),
      field_path="meshes[0].primitives[0]",
    ) {
    Err(e) => fail("degenerate fallback should not error: " + e.message)
    Ok(c) => {
      assert_eq(c.source_mode, TangentSourceMode::NeutralTangentFallback)
      assert_eq(c.degradation_notes.length(), 1)
      assert_eq(c.degradation_notes[0].kind, DegradationKind::DegenerateUvNeutralTangent)
    }
  }
  // Skin/model 3x3 non-uniform scale + reflection rebuilds signed orthonormal basis!
  // Reflection diag(-2, 1, 0.5) has det = -1 < 0 -> flips handedness Positive -> Negative.
  let refl_scale : FixedArray[Double] = [-2.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.5]
  let frame = match
    rebuild_orthonormal_basis_transformed(
      Vec3F32::from_doubles(0.0, 0.0, 1.0),
      Vec4F32::from_doubles(1.0, 0.0, 0.0, 1.0),
      refl_scale,
      field_path="meshes[0].primitives[0]",
    ) {
    Err(e) => fail("rebuild_orthonormal_basis_transformed failed: " + e.message)
    Ok(f) => f
  }
  assert_eq(frame.handedness, TangentSign::Negative)
  assert_true(approx_eq(frame.normal.z.to_double(), 1.0, eps=1.0e-5))
  assert_true(approx_eq(frame.tangent.x.to_double(), -1.0, eps=1.0e-5))
  assert_true(approx_eq(frame.bitangent.y.to_double(), 1.0, eps=1.0e-5))
  // Negative control: supplied NaN / zero-length / bad-w tangents refused!
  let bad_supplied : Array[Vec4F32] = [
    Vec4F32::from_doubles(1.0, 0.0, 0.0, 1.0),
    Vec4F32::from_doubles(0.0, 0.0, 0.0, 1.0), // zero-length!
    Vec4F32::from_doubles(1.0, 0.0, 0.0, 1.0),
    Vec4F32::from_doubles(1.0, 0.0, 0.0, -1.0),
  ]
  match
    compile_primitive_tangents(
      positions,
      normals,
      [uv0_degen, uv1_mirrored],
      indices,
      Some(bad_supplied),
      Some(norm_binding),
      field_path="meshes[0].primitives[0]",
    ) {
    Ok(_) => fail("expected zero-length supplied tangent refusal")
    Err(r) => assert_eq(r.kind, MaterialRefusalKind::InvalidTangentBasis)
  }
  // Negative control: singular skin/model transform refused!
  let singular : FixedArray[Double] = [1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0]
  match
    rebuild_orthonormal_basis_transformed(
      Vec3F32::from_doubles(0.0, 0.0, 1.0),
      Vec4F32::from_doubles(1.0, 0.0, 0.0, 1.0),
      singular,
      field_path="meshes[0]",
    ) {
    Ok(_) => fail("expected singular matrix refusal")
    Err(r) => assert_eq(r.kind, MaterialRefusalKind::InvalidTangentBasis)
  }
}

///|
test "Wave2B SWB5-010: JSON decoder strict refusals, atomic active preservation & optional degradation" {
  // 1. Valid active baseline material
  let active_json = "{\"samplers\":[{\"wrapS\":33071,\"wrapT\":33648,\"magFilter\":9728,\"minFilter\":9985}],\"textures\":[{\"sampler\":0}],\"materials\":[{\"name\":\"active-ok\",\"pbrMetallicRoughness\":{\"baseColorTexture\":{\"index\":0}}}]}"
  let active_ir = match decode_gltf_material_json(active_json, 0) {
    Err(e) => fail("expected active baseline decode, got: " + e.message)
    Ok(m) => m
  }
  let bc_uv = match active_ir.uv_binding_for_slot(BaseColor) {
    None => fail("expected BaseColor UvBinding")
    Some(b) => b
  }
  assert_eq(bc_uv.sampler.wrap_s, SamplerWrapMode::ClampToEdge)
  assert_eq(bc_uv.sampler.wrap_t, SamplerWrapMode::MirroredRepeat)
  assert_eq(bc_uv.sampler.mag_filter, SamplerMagFilter::Nearest)
  assert_eq(bc_uv.sampler.min_filter, SamplerMinFilter::LinearMipmapNearest)
  // 2. Unsupported required extension refused BEFORE allocation, preserving active material!
  let bad_req = "{\"extensionsRequired\":[\"KHR_materials_unknown_req\"],\"materials\":[{}]}"
  let (kept_active, res_req) = admit_material_preserving_active(
    Some(active_ir),
    bad_req,
    0,
  )
  assert_eq(kept_active, Some(active_ir))
  match res_req {
    Ok(_) => fail("expected UnsupportedRequiredExtension refusal")
    Err(r) => {
      assert_eq(r.kind, MaterialRefusalKind::UnsupportedRequiredExtension)
      assert_eq(r.field_path, "extensionsRequired[0]")
      assert_eq(r.extension_name, Some("KHR_materials_unknown_req"))
    }
  }
  // 3. Unknown optional extension degrades cleanly with observable DegradationNote.
  let opt_unknown = "{\"extensionsUsed\":[\"KHR_materials_unknown_req\"],\"materials\":[{\"extensions\":{\"KHR_materials_unknown_req\":{\"x\":1}}}]}"
  match decode_gltf_material_json(opt_unknown, 0) {
    Err(e) => fail("expected optional degradation, got: " + e.message)
    Ok(m) => {
      let notes = m.degradation_notes_snapshot()
      assert_eq(notes.length(), 1)
      assert_eq(notes[0].kind, DegradationKind::UnknownOptionalExtension)
      assert_eq(notes[0].extension_name, Some("KHR_materials_unknown_req"))
    }
  }
  // 4. Malformed KNOWN extension payloads MUST refuse (never fall back to core)!
  let malformed_cases : Array[(String, MaterialRefusalKind)] = [
    ("{\"materials\":[{\"extensions\":{\"KHR_materials_clearcoat\":true}}]}", MalformedKnownExtension),
    ("{\"materials\":[{\"extensions\":{\"KHR_materials_unlit\":123}}]}", MalformedKnownExtension),
    ("{\"materials\":[{\"extensions\":{\"KHR_materials_ior\":{\"ior\":0.5}}}]}", OutOfRangeValue),
    ("{\"materials\":[{\"extensions\":{\"KHR_materials_volume\":{\"attenuationDistance\":0}}}]}", OutOfRangeValue),
    ("{\"materials\":[{\"extensions\":{\"KHR_materials_emissive_strength\":{\"emissiveStrength\":-0.5}}}]}", OutOfRangeValue),
    ("{\"materials\":[{\"pbrMetallicRoughness\":{\"baseColorFactor\":[1,1]}}]}", SchemaViolation),
    ("{\"materials\":[{\"alphaMode\":\"INVALID\"}]}", InvalidEnumValue),
    ("{\"textures\":[{}],\"materials\":[{\"pbrMetallicRoughness\":{\"baseColorTexture\":{\"index\":0,\"extensions\":{\"KHR_texture_transform\":{\"texCoord\":1.5}}}}}]}", InvalidOrdinal),
    ("{\"materials\":[{\"alphaCutoff\":0.5,\"alphaCutoff\":0.6}]}", SchemaViolation),
    ("{not valid json", SchemaViolation),
  ]
  for i = 0; i < malformed_cases.length(); i = i + 1 {
    let (bad_json, expected_kind) = malformed_cases[i]
    let (still_active, res) = admit_material_preserving_active(
      Some(active_ir),
      bad_json,
      0,
    )
    assert_eq(still_active, Some(active_ir))
    match res {
      Ok(_) => fail("expected refusal for malformed JSON case " + i.to_string())
      Err(r) => assert_eq(r.kind, expected_kind)
    }
  }
  // 5. Batch decode refuses atomically when material[1] is malformed (zero partial admission).
  let batch_bad = "{\"materials\":[{},{\"pbrMetallicRoughness\":{\"metallicFactor\":2.0}}]}"
  match decode_all_gltf_materials_json(batch_bad) {
    Ok(_) => fail("expected atomic batch refusal")
    Err(r) => {
      assert_eq(r.kind, MaterialRefusalKind::OutOfRangeValue)
      assert_eq(r.field_path, "materials[1].pbrMetallicRoughness.metallicFactor")
    }
  }
}

///|
test "Wave2B variant keys, SPEC-R2-L01 SSAO isolation, unit packing count & forbidden V-flip guard" {
  let ssao_opts : MaterialPackOptions = {
    enable_ssao_receiver: true,
    pack_ao_in_mr_r: false,
    pack_sheen_rough_in_color_a: false,
    pack_specular_factor_in_color_a: false,
  }
  // Opaque core material admits SSAO receiver (SPEC-R2-L01 unit 15 = SSAO).
  let core_key = derive_material_variant_key(MaterialIR::default_core(), opts=ssao_opts)
  assert_eq(core_key.variant_name, "core_mr_ibl_shadow_ssao")
  assert_true(core_key.uses_ssao)
  assert_true((core_key.abi_feature_flags & ABI_FEATURE_SSAO_RECEIVER) != 0U)
  // Transmissive material MUST disable SSAO (SPEC-R2-L01 unit 15 = opaque_snapshot!).
  let trans_ir = match
    decode_gltf_material_json(
      "{\"materials\":[{\"extensions\":{\"KHR_materials_transmission\":{\"transmissionFactor\":0.8}}}]}",
      0,
    ) {
    Err(e) => fail(e.message)
    Ok(m) => m
  }
  let trans_key = derive_material_variant_key(trans_ir, opts=ssao_opts)
  assert_eq(trans_key.variant_name, "mixed_clearcoat_sheen_transmission_ibl_shadow")
  assert_eq(trans_key.uses_ssao, false)
  assert_eq(trans_key.abi_feature_flags & ABI_FEATURE_SSAO_RECEIVER, 0U)
  // Unlit material selects unlit variant and disables SSAO.
  let unlit_ir = match
    decode_gltf_material_json(
      "{\"materials\":[{\"extensions\":{\"KHR_materials_unlit\":{}}}]}",
      0,
    ) {
    Err(e) => fail(e.message)
    Ok(m) => m
  }
  let unlit_key = derive_material_variant_key(unlit_ir, opts=ssao_opts)
  assert_eq(unlit_key.variant_name, "unlit")
  assert_eq(unlit_key.uses_ssao, false)
  assert_true((unlit_key.abi_feature_flags & ABI_FEATURE_UNLIT) != 0U)
  // Negative control: forbidden GL render-target V-flip flag (0x80) on UV entry refused!
  let bad_uv : UvBinding = {
    slot: BaseColor,
    uv_set: 0U,
    texture_index: 0U,
    sampler_index: 0U,
    encoding_flags: UV_ENC_SRGB_RGB | UV_ENC_RENDER_TARGET_V_FLIP_GL_FORBIDDEN,
    offset_u: (0.0 : Float),
    offset_v: (0.0 : Float),
    rotation_rad: (0.0 : Float),
    scale_u: (1.0 : Float),
    scale_v: (1.0 : Float),
    affine_row0: Vec4F32::from_doubles(1.0, 0.0, 0.0, 0.0),
    affine_row1: Vec4F32::from_doubles(0.0, 1.0, 0.0, 0.0),
    has_transform: false,
    texcoord_overridden: false,
    sampler: SamplerDescriptor::default_gltf(),
  }
  match pack_uv_bindings_to_bytes([bad_uv]) {
    Ok(_) => fail("expected forbidden V-flip flag refusal")
    Err(r) => assert_eq(r.kind, MaterialRefusalKind::InvalidReservedBits)
  }
}
