///|
/// Fragment-stage texture & sampler unit budget table (`<= 16` units each),
/// mixed channel packing rules, observed API stage limits, and `SPEC-R2-L01`
/// SSAO unit 15 policy (`SWB5-012`, `SWB5-121`).
///
/// Fixed portable fragment unit map (indices 0..15):
/// - `0..10`: material fragment textures/samplers (11 physical units max;
///   mixed variants pack 12 or 14 logical textures into <= 11 physical units)
/// - `11`: IBL diffuse irradiance
/// - `12`: IBL specular PMREM
/// - `13`: IBL BRDF split-sum LUT
/// - `14`: shadow depth array (comparison-sampled)
/// - `15`: pass-contextual unit (`SPEC-R2-L01`):
///   - `OpaqueOrMasked` pass -> `SsaoResult` (free because opaque snapshot is
///     only resolved AFTER the opaque pass and bound ONLY in foreground
///     transmissive/blended passes)
///   - `TransmissiveOrBlended` pass -> `OpaqueSnapshot` (never samples SSAO)
/// - `PostOrSsao` passes -> units `0..3` only (`<= 4` units each).

///|
pub const FRAGMENT_MAX_TEXTURES : Int = 16

///|
pub const FRAGMENT_MAX_SAMPLERS : Int = 16

///|
pub const FRAGMENT_MAX_UNIT_INDEX : Int = 15

///|
pub const MATERIAL_MAX_PHYSICAL_UNITS : Int = 11

///|
pub const UNIT_LTC_MAT : Int = 9

///|
pub const UNIT_LTC_AMP : Int = 10

///|
pub const UNIT_IBL_IRRADIANCE : Int = 11

///|
pub const UNIT_IBL_PMREM : Int = 12

///|
pub const UNIT_IBL_BRDF_LUT : Int = 13

///|
pub const UNIT_SHADOW_DEPTH_ARRAY : Int = 14

///|
pub const UNIT_CONTEXTUAL_15 : Int = 15

///|
pub const POST_PASS_MAX_UNITS : Int = 4

///|
#derive(Eq, Debug)
pub(all) enum BackendApi {
  WebGpu
  WebGl2
}

///|
#derive(Eq, Debug)
pub(all) enum PassDomain {
  OpaqueOrMasked
  TransmissiveOrBlended
  PostOrSsao
}

///|
#derive(Eq, Debug)
pub(all) enum UnitRole {
  MaterialBaseColor
  MaterialMetallicRoughness
  MaterialMetallicRoughnessPackedAo
  MaterialNormal
  MaterialOcclusion
  MaterialEmissive
  MaterialClearcoat
  MaterialClearcoatRoughness
  MaterialClearcoatRoughnessPacked
  MaterialClearcoatNormal
  MaterialSheenColor
  MaterialSheenRoughness
  MaterialSheenColorRoughnessPacked
  MaterialSpecularColor
  MaterialSpecularFactor
  MaterialSpecularColorFactorPacked
  MaterialTransmission
  MaterialThickness
  MaterialTransmissionThicknessPacked
  LtcMat
  LtcAmp
  IblIrradiance
  IblPmrem
  IblBrdfLut
  ShadowDepthArray
  SsaoResult
  OpaqueSnapshot
  PostInput
}

///|
#derive(Eq, Debug)
pub(all) enum SamplerKind {
  Filtering
  Comparison
}

///|
#derive(Eq, Debug)
pub(all) enum ChannelEncoding {
  LinearRgba
  LinearR
  LinearG
  LinearB
  LinearGb
  LinearRgbAoR
  SrgbRgbLinearA
  SrgbRgb
}

///|
#derive(Eq, Debug)
pub(all) enum ChannelPackRule {
  /// Merge AO R channel into unused R channel of linear metallic-roughness (G, B)
  PackAoIntoMrR
  /// Combine linear sheen roughness into alpha channel of sRGB sheen color (sRGB applies to RGB only)
  PackSheenRoughnessIntoSheenColorA
  /// Combine linear specular factor into alpha channel of sRGB specular color (sRGB applies to RGB only)
  PackSpecularFactorIntoSpecularColorA
}

///|
#derive(Eq, Debug)
pub(all) enum FragmentVariantKind {
  Unlit
  CoreMrIblShadow
  CoreMrIblShadowSsao
  ClearcoatSheenIblShadow
  ClearcoatSheenIblShadowSsao
  MixedClearcoatSheenTransmissionIblShadow
  ExtendedMixedSpecularTransmissionIblShadow
  ExtendedOpaqueClearcoatSheenSpecularIblShadowSsao
  PostOrSsaoPass
}

///|
#derive(Eq, Debug)
pub(all) struct FragmentUnitBinding {
  unit_index : Int
  sampler_index : Int
  role : UnitRole
  sampler_kind : SamplerKind
  srgb_rgb_only : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct FragmentVariantPlan {
  variant_name : String
  pass_domain : PassDomain
  logical_material_textures : Int
  physical_material_units : Int
  ibl_units : Int
  shadow_units : Int
  ssao_units : Int
  opaque_snapshot_units : Int
  bindings : Array[FragmentUnitBinding]
}

///|
#derive(Eq, Debug)
pub(all) struct ObservedStageLimits {
  backend : BackendApi
  max_sampled_textures_per_shader_stage : Int?
  max_samplers_per_shader_stage : Int?
  gl_max_texture_image_units : Int?
  null_reason : String
}

///|
#derive(Eq, Debug)
pub(all) struct SamplerParamsKey {
  address_u : Int
  address_v : Int
  min_filter : Int
  mag_filter : Int
  mip_filter : Int
  max_anisotropy : Int
}

///|
#derive(Eq, Debug)
pub(all) struct TexturePackSource {
  slot_name : String
  uv_set : UInt
  affine_m00 : Double
  affine_m01 : Double
  affine_offset_u : Double
  affine_m10 : Double
  affine_m11 : Double
  affine_offset_v : Double
  width : Int
  height : Int
  mip_policy : String
  sampler : SamplerParamsKey
  encoding : ChannelEncoding
  digest_sha256 : String
}

///|
#derive(Eq, Debug)
pub(all) struct PackedChannelReceipt {
  rule : ChannelPackRule
  primary_digest_sha256 : String
  secondary_digest_sha256 : String
  packed_digest_sha256 : String
  target_unit : Int
  srgb_rgb_only : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct UnitBudgetSummary {
  variant_name : String
  texture_count : Int
  sampler_count : Int
  max_texture_unit_index : Int
  max_sampler_unit_index : Int
  unit_15_role : String
}

///|
#derive(Eq, Debug)
pub(all) enum UnitBudgetError {
  InvalidObservedLimits(reason~ : String)
  ObservedLimitBelowPortableCap(field~ : String, observed~ : Int, required~ : Int)
  TextureBudgetExceeded(count~ : Int, limit~ : Int)
  SamplerBudgetExceeded(count~ : Int, limit~ : Int)
  PostPassUnitBudgetExceeded(count~ : Int, limit~ : Int)
  UnitIndexOutOfRange(kind~ : String, index~ : Int, max_index~ : Int)
  DuplicateTextureUnit(unit_index~ : Int)
  DuplicateSamplerUnit(sampler_index~ : Int)
  FixedUnitPlacementViolation(role~ : String, expected_range~ : String, actual_unit~ : Int)
  ShadowSamplerMustBeComparison(unit_index~ : Int)
  Unit15PolicyViolation(reason~ : String)
  SummaryCountMismatch(field~ : String, declared~ : Int, actual~ : Int)
  IncompatiblePacking(rule~ : ChannelPackRule, reason~ : String)
  VertexTextureBudgetExceeded(count~ : Int, limit~ : Int)
  VertexSamplerBudgetExceeded(count~ : Int, limit~ : Int)
  CombinedTextureBudgetExceeded(count~ : Int, limit~ : Int)
  CombinedSamplerBudgetExceeded(count~ : Int, limit~ : Int)
  VertexStorageBufferBudgetExceeded(count~ : Int, limit~ : Int)
  DuplicateVertexTextureUnit(unit_index~ : Int)
  DuplicateVertexSamplerUnit(sampler_index~ : Int)
}

///|
/// Portable WebGPU stage limits (16 sampled textures, 16 samplers; GL field null).
pub fn portable_webgpu_stage_limits() -> ObservedStageLimits {
  {
    backend: WebGpu,
    max_sampled_textures_per_shader_stage: Some(16),
    max_samplers_per_shader_stage: Some(16),
    gl_max_texture_image_units: None,
    null_reason: "MAX_TEXTURE_IMAGE_UNITS is a WebGL2-only parameter unavailable in WebGPU",
  }
}

///|
/// Portable WebGL2 stage limits (16 texture image units; WebGPU fields null).
pub fn portable_webgl2_stage_limits() -> ObservedStageLimits {
  {
    backend: WebGl2,
    max_sampled_textures_per_shader_stage: None,
    max_samplers_per_shader_stage: None,
    gl_max_texture_image_units: Some(16),
    null_reason: "maxSampledTexturesPerShaderStage and maxSamplersPerShaderStage are WebGPU-only limits unavailable in WebGL2",
  }
}

///|
/// Validates observed API stage limits and returns `(effective_max_textures, effective_max_samplers)`
/// clamped to the portable cap (`<= 16` each).
pub fn validate_observed_stage_limits(
  limits : ObservedStageLimits,
) -> Result[(Int, Int), UnitBudgetError] {
  if limits.null_reason.length() == 0 {
    return Err(InvalidObservedLimits(reason="null_reason must explain unavailable cross-API fields"))
  }
  match limits.backend {
    WebGpu => {
      if limits.gl_max_texture_image_units is Some(_) {
        return Err(
          InvalidObservedLimits(
            reason="WebGPU receipt must keep gl_max_texture_image_units null",
          ),
        )
      }
      match
        (
          limits.max_sampled_textures_per_shader_stage,
          limits.max_samplers_per_shader_stage,
        ) {
        (Some(tex_lim), Some(samp_lim)) => {
          if tex_lim < FRAGMENT_MAX_TEXTURES {
            return Err(
              ObservedLimitBelowPortableCap(
                field="maxSampledTexturesPerShaderStage",
                observed=tex_lim,
                required=FRAGMENT_MAX_TEXTURES,
              ),
            )
          }
          if samp_lim < FRAGMENT_MAX_SAMPLERS {
            return Err(
              ObservedLimitBelowPortableCap(
                field="maxSamplersPerShaderStage",
                observed=samp_lim,
                required=FRAGMENT_MAX_SAMPLERS,
              ),
            )
          }
          Ok((FRAGMENT_MAX_TEXTURES, FRAGMENT_MAX_SAMPLERS))
        }
        _ =>
          Err(
            InvalidObservedLimits(
              reason="WebGPU receipt requires both maxSampledTexturesPerShaderStage and maxSamplersPerShaderStage",
            ),
          )
      }
    }
    WebGl2 => {
      if limits.max_sampled_textures_per_shader_stage is Some(_) ||
        limits.max_samplers_per_shader_stage is Some(_) {
        return Err(
          InvalidObservedLimits(
            reason="WebGL2 receipt must keep WebGPU stage limits null",
          ),
        )
      }
      match limits.gl_max_texture_image_units {
        Some(gl_lim) => {
          if gl_lim < FRAGMENT_MAX_TEXTURES {
            return Err(
              ObservedLimitBelowPortableCap(
                field="MAX_TEXTURE_IMAGE_UNITS",
                observed=gl_lim,
                required=FRAGMENT_MAX_TEXTURES,
              ),
            )
          }
          Ok((FRAGMENT_MAX_TEXTURES, FRAGMENT_MAX_SAMPLERS))
        }
        None =>
          Err(
            InvalidObservedLimits(
              reason="WebGL2 receipt requires MAX_TEXTURE_IMAGE_UNITS",
            ),
          )
      }
    }
  }
}

///|
fn is_material_role(role : UnitRole) -> Bool {
  match role {
    MaterialBaseColor
    | MaterialMetallicRoughness
    | MaterialMetallicRoughnessPackedAo
    | MaterialNormal
    | MaterialOcclusion
    | MaterialEmissive
    | MaterialClearcoat
    | MaterialClearcoatRoughness
    | MaterialClearcoatRoughnessPacked
    | MaterialClearcoatNormal
    | MaterialSheenColor
    | MaterialSheenRoughness
    | MaterialSheenColorRoughnessPacked
    | MaterialSpecularColor
    | MaterialSpecularFactor
    | MaterialSpecularColorFactorPacked
    | MaterialTransmission
    | MaterialThickness
    | MaterialTransmissionThicknessPacked => true
    _ => false
  }
}

///|
fn is_ltc_role(role : UnitRole) -> Bool {
  match role {
    LtcMat | LtcAmp => true
    _ => false
  }
}

///|
fn is_ibl_role(role : UnitRole) -> Bool {
  match role {
    IblIrradiance | IblPmrem | IblBrdfLut => true
    _ => false
  }
}

///|
fn unit_binding(
  unit_index : Int,
  role : UnitRole,
  sampler_kind? : SamplerKind = Filtering,
  srgb_rgb_only? : Bool = false,
) -> FragmentUnitBinding {
  { unit_index, sampler_index: unit_index, role, sampler_kind, srgb_rgb_only }
}

///|
/// Builds the canonical frozen `FragmentVariantPlan` for each profiled v5 variant,
/// including `SPEC-R2-L01` SSAO on unit 15 in opaque variants and opaque snapshot on
/// unit 15 in foreground transmissive/blended variants.
pub fn canonical_fragment_variant_plan(
  kind : FragmentVariantKind,
) -> FragmentVariantPlan {
  match kind {
    Unlit =>
      {
        variant_name: "unlit",
        pass_domain: OpaqueOrMasked,
        logical_material_textures: 1,
        physical_material_units: 1,
        ibl_units: 0,
        shadow_units: 0,
        ssao_units: 0,
        opaque_snapshot_units: 0,
        bindings: [unit_binding(0, MaterialBaseColor, srgb_rgb_only=true)],
      }
    CoreMrIblShadow =>
      {
        variant_name: "core_mr_ibl_shadow",
        pass_domain: OpaqueOrMasked,
        logical_material_textures: 5,
        physical_material_units: 5,
        ibl_units: 3,
        shadow_units: 1,
        ssao_units: 0,
        opaque_snapshot_units: 0,
        bindings: [
          unit_binding(0, MaterialBaseColor, srgb_rgb_only=true),
          unit_binding(1, MaterialMetallicRoughness),
          unit_binding(2, MaterialNormal),
          unit_binding(3, MaterialOcclusion),
          unit_binding(4, MaterialEmissive, srgb_rgb_only=true),
          unit_binding(UNIT_LTC_MAT, LtcMat),
          unit_binding(UNIT_LTC_AMP, LtcAmp),
          unit_binding(UNIT_IBL_IRRADIANCE, IblIrradiance),
          unit_binding(UNIT_IBL_PMREM, IblPmrem),
          unit_binding(UNIT_IBL_BRDF_LUT, IblBrdfLut),
          unit_binding(UNIT_SHADOW_DEPTH_ARRAY, ShadowDepthArray, sampler_kind=Comparison),
        ],
      }
    CoreMrIblShadowSsao =>
      {
        variant_name: "core_mr_ibl_shadow_ssao",
        pass_domain: OpaqueOrMasked,
        logical_material_textures: 5,
        physical_material_units: 5,
        ibl_units: 3,
        shadow_units: 1,
        ssao_units: 1,
        opaque_snapshot_units: 0,
        bindings: [
          unit_binding(0, MaterialBaseColor, srgb_rgb_only=true),
          unit_binding(1, MaterialMetallicRoughness),
          unit_binding(2, MaterialNormal),
          unit_binding(3, MaterialOcclusion),
          unit_binding(4, MaterialEmissive, srgb_rgb_only=true),
          unit_binding(UNIT_LTC_MAT, LtcMat),
          unit_binding(UNIT_LTC_AMP, LtcAmp),
          unit_binding(UNIT_IBL_IRRADIANCE, IblIrradiance),
          unit_binding(UNIT_IBL_PMREM, IblPmrem),
          unit_binding(UNIT_IBL_BRDF_LUT, IblBrdfLut),
          unit_binding(UNIT_SHADOW_DEPTH_ARRAY, ShadowDepthArray, sampler_kind=Comparison),
          unit_binding(UNIT_CONTEXTUAL_15, SsaoResult),
        ],
      }
    ClearcoatSheenIblShadow =>
      // 10 logical material textures packed into 8 physical units (AO R -> MR R,
      // sheen roughness -> sheen color A; keeps clearcoat & clearcoatRoughness separate)
      // + 2 LTC (9..10) + 3 IBL (11..13) + 1 Shadow (14) = 14 units total.
      {
        variant_name: "clearcoat_sheen_ibl_shadow",
        pass_domain: OpaqueOrMasked,
        logical_material_textures: 10,
        physical_material_units: 8,
        ibl_units: 3,
        shadow_units: 1,
        ssao_units: 0,
        opaque_snapshot_units: 0,
        bindings: [
          unit_binding(0, MaterialBaseColor, srgb_rgb_only=true),
          unit_binding(1, MaterialMetallicRoughnessPackedAo),
          unit_binding(2, MaterialNormal),
          unit_binding(3, MaterialEmissive, srgb_rgb_only=true),
          unit_binding(4, MaterialClearcoat),
          unit_binding(5, MaterialClearcoatRoughness),
          unit_binding(6, MaterialClearcoatNormal),
          unit_binding(7, MaterialSheenColorRoughnessPacked, srgb_rgb_only=true),
          unit_binding(UNIT_LTC_MAT, LtcMat),
          unit_binding(UNIT_LTC_AMP, LtcAmp),
          unit_binding(UNIT_IBL_IRRADIANCE, IblIrradiance),
          unit_binding(UNIT_IBL_PMREM, IblPmrem),
          unit_binding(UNIT_IBL_BRDF_LUT, IblBrdfLut),
          unit_binding(UNIT_SHADOW_DEPTH_ARRAY, ShadowDepthArray, sampler_kind=Comparison),
        ],
      }
    ClearcoatSheenIblShadowSsao =>
      // 10 logical material textures packed into 8 physical units
      // + 2 LTC (9..10) + 3 IBL (11..13) + 1 Shadow (14) + 1 SSAO (15) = 15 units total.
      {
        variant_name: "clearcoat_sheen_ibl_shadow_ssao",
        pass_domain: OpaqueOrMasked,
        logical_material_textures: 10,
        physical_material_units: 8,
        ibl_units: 3,
        shadow_units: 1,
        ssao_units: 1,
        opaque_snapshot_units: 0,
        bindings: [
          unit_binding(0, MaterialBaseColor, srgb_rgb_only=true),
          unit_binding(1, MaterialMetallicRoughnessPackedAo),
          unit_binding(2, MaterialNormal),
          unit_binding(3, MaterialEmissive, srgb_rgb_only=true),
          unit_binding(4, MaterialClearcoat),
          unit_binding(5, MaterialClearcoatRoughness),
          unit_binding(6, MaterialClearcoatNormal),
          unit_binding(7, MaterialSheenColorRoughnessPacked, srgb_rgb_only=true),
          unit_binding(UNIT_LTC_MAT, LtcMat),
          unit_binding(UNIT_LTC_AMP, LtcAmp),
          unit_binding(UNIT_IBL_IRRADIANCE, IblIrradiance),
          unit_binding(UNIT_IBL_PMREM, IblPmrem),
          unit_binding(UNIT_IBL_BRDF_LUT, IblBrdfLut),
          unit_binding(UNIT_SHADOW_DEPTH_ARRAY, ShadowDepthArray, sampler_kind=Comparison),
          unit_binding(UNIT_CONTEXTUAL_15, SsaoResult),
        ],
      }
    MixedClearcoatSheenTransmissionIblShadow =>
      // 12 logical textures packed into 9 physical units (AO R -> MR R,
      // clearcoat R + clearcoatRoughness G -> RG, sheen roughness -> sheen color A;
      // keeps transmission & thickness separate),
      // + 2 LTC (9..10) + 3 IBL (11..13) + 1 Shadow (14) + 1 Opaque Snapshot (15) = 16 units total.
      {
        variant_name: "mixed_clearcoat_sheen_transmission_ibl_shadow",
        pass_domain: TransmissiveOrBlended,
        logical_material_textures: 12,
        physical_material_units: 9,
        ibl_units: 3,
        shadow_units: 1,
        ssao_units: 0,
        opaque_snapshot_units: 1,
        bindings: [
          unit_binding(0, MaterialBaseColor, srgb_rgb_only=true),
          unit_binding(1, MaterialMetallicRoughnessPackedAo),
          unit_binding(2, MaterialNormal),
          unit_binding(3, MaterialEmissive, srgb_rgb_only=true),
          unit_binding(4, MaterialClearcoatRoughnessPacked),
          unit_binding(5, MaterialClearcoatNormal),
          unit_binding(6, MaterialSheenColorRoughnessPacked, srgb_rgb_only=true),
          unit_binding(7, MaterialTransmission),
          unit_binding(8, MaterialThickness),
          unit_binding(UNIT_LTC_MAT, LtcMat),
          unit_binding(UNIT_LTC_AMP, LtcAmp),
          unit_binding(UNIT_IBL_IRRADIANCE, IblIrradiance),
          unit_binding(UNIT_IBL_PMREM, IblPmrem),
          unit_binding(UNIT_IBL_BRDF_LUT, IblBrdfLut),
          unit_binding(UNIT_SHADOW_DEPTH_ARRAY, ShadowDepthArray, sampler_kind=Comparison),
          unit_binding(UNIT_CONTEXTUAL_15, OpaqueSnapshot),
        ],
      }
    ExtendedMixedSpecularTransmissionIblShadow =>
      // 14 logical textures packed into 9 physical units
      // (AO R -> MR R, clearcoat+rough -> RG, sheen roughness -> sheen color A,
      // specular factor -> specular color A, transmission+thickness -> RG),
      // + 2 LTC (9..10) + 3 IBL (11..13) + 1 Shadow (14) + 1 Opaque Snapshot (15) = 16 units total.
      {
        variant_name: "extended_mixed_specular_transmission_ibl_shadow",
        pass_domain: TransmissiveOrBlended,
        logical_material_textures: 14,
        physical_material_units: 9,
        ibl_units: 3,
        shadow_units: 1,
        ssao_units: 0,
        opaque_snapshot_units: 1,
        bindings: [
          unit_binding(0, MaterialBaseColor, srgb_rgb_only=true),
          unit_binding(1, MaterialMetallicRoughnessPackedAo),
          unit_binding(2, MaterialNormal),
          unit_binding(3, MaterialEmissive, srgb_rgb_only=true),
          unit_binding(4, MaterialClearcoatRoughnessPacked),
          unit_binding(5, MaterialClearcoatNormal),
          unit_binding(6, MaterialSheenColorRoughnessPacked, srgb_rgb_only=true),
          unit_binding(7, MaterialSpecularColorFactorPacked, srgb_rgb_only=true),
          unit_binding(8, MaterialTransmissionThicknessPacked),
          unit_binding(UNIT_LTC_MAT, LtcMat),
          unit_binding(UNIT_LTC_AMP, LtcAmp),
          unit_binding(UNIT_IBL_IRRADIANCE, IblIrradiance),
          unit_binding(UNIT_IBL_PMREM, IblPmrem),
          unit_binding(UNIT_IBL_BRDF_LUT, IblBrdfLut),
          unit_binding(UNIT_SHADOW_DEPTH_ARRAY, ShadowDepthArray, sampler_kind=Comparison),
          unit_binding(UNIT_CONTEXTUAL_15, OpaqueSnapshot),
        ],
      }
    ExtendedOpaqueClearcoatSheenSpecularIblShadowSsao =>
      // SPEC-R2-L01 tight bound: full opaque clearcoat + sheen + specular (12 logical textures,
      // AO R -> MR R, sheen rough -> sheen color A, spec factor -> spec color A -> 9 physical
      // material units 0..8, keeping clearcoat & clearcoatRoughness separate) + 2 LTC (9..10) +
      // 3 IBL (11..13) + 1 Shadow (14) + 1 SSAO result (15) = 16 units exact.
      {
        variant_name: "extended_opaque_clearcoat_sheen_specular_ibl_shadow_ssao",
        pass_domain: OpaqueOrMasked,
        logical_material_textures: 12,
        physical_material_units: 9,
        ibl_units: 3,
        shadow_units: 1,
        ssao_units: 1,
        opaque_snapshot_units: 0,
        bindings: [
          unit_binding(0, MaterialBaseColor, srgb_rgb_only=true),
          unit_binding(1, MaterialMetallicRoughnessPackedAo),
          unit_binding(2, MaterialNormal),
          unit_binding(3, MaterialEmissive, srgb_rgb_only=true),
          unit_binding(4, MaterialClearcoat),
          unit_binding(5, MaterialClearcoatRoughness),
          unit_binding(6, MaterialClearcoatNormal),
          unit_binding(7, MaterialSheenColorRoughnessPacked, srgb_rgb_only=true),
          unit_binding(8, MaterialSpecularColorFactorPacked, srgb_rgb_only=true),
          unit_binding(UNIT_LTC_MAT, LtcMat),
          unit_binding(UNIT_LTC_AMP, LtcAmp),
          unit_binding(UNIT_IBL_IRRADIANCE, IblIrradiance),
          unit_binding(UNIT_IBL_PMREM, IblPmrem),
          unit_binding(UNIT_IBL_BRDF_LUT, IblBrdfLut),
          unit_binding(UNIT_SHADOW_DEPTH_ARRAY, ShadowDepthArray, sampler_kind=Comparison),
          unit_binding(UNIT_CONTEXTUAL_15, SsaoResult),
        ],
      }
    PostOrSsaoPass =>
      {
        variant_name: "ssao_and_post_passes",
        pass_domain: PostOrSsao,
        logical_material_textures: 0,
        physical_material_units: 0,
        ibl_units: 0,
        shadow_units: 0,
        ssao_units: 0,
        opaque_snapshot_units: 0,
        bindings: [
          unit_binding(0, PostInput),
          unit_binding(1, PostInput),
          unit_binding(2, PostInput),
          unit_binding(3, PostInput),
        ],
      }
  }
}

///|
/// Validates a `FragmentVariantPlan` against the frozen 16-unit portable budget,
/// observed API stage limits, duplicate texture/sampler unit prohibitions, fixed
/// reservations (0..10 material, 11..13 IBL, 14 comparison shadow), and `SPEC-R2-L01`
/// unit-15 mutual exclusion (SSAO in opaque passes only; opaque snapshot in foreground
/// transmissive/blended passes only).
pub fn validate_fragment_unit_plan(
  plan : FragmentVariantPlan,
  observed_limits : ObservedStageLimits,
) -> Result[UnitBudgetSummary, UnitBudgetError] {
  let (tex_limit, samp_limit) = match validate_observed_stage_limits(observed_limits) {
    Ok(pair) => pair
    Err(e) => return Err(e)
  }
  let count = plan.bindings.length()
  match plan.pass_domain {
    PostOrSsao =>
      if count > POST_PASS_MAX_UNITS {
        return Err(
          PostPassUnitBudgetExceeded(count~, limit=POST_PASS_MAX_UNITS),
        )
      }
    _ => ()
  }
  if count > tex_limit {
    return Err(TextureBudgetExceeded(count~, limit=tex_limit))
  }
  if count > samp_limit {
    return Err(SamplerBudgetExceeded(count~, limit=samp_limit))
  }
  let seen_tex : FixedArray[Bool] = FixedArray::make(FRAGMENT_MAX_TEXTURES, false)
  let seen_samp : FixedArray[Bool] = FixedArray::make(FRAGMENT_MAX_SAMPLERS, false)
  let mut max_tex_unit = -1
  let mut max_samp_unit = -1
  let mut mat_count = 0
  let mut ltc_count = 0
  let mut ibl_count = 0
  let mut shadow_count = 0
  let mut ssao_count = 0
  let mut snapshot_count = 0
  let mut unit_15_role = "unused"
  for i = 0; i < count; i = i + 1 {
    let b = plan.bindings[i]
    let max_idx = match plan.pass_domain {
      PostOrSsao => POST_PASS_MAX_UNITS - 1
      _ => FRAGMENT_MAX_UNIT_INDEX
    }
    if b.unit_index < 0 || b.unit_index > max_idx {
      return Err(
        UnitIndexOutOfRange(kind="texture", index=b.unit_index, max_index=max_idx),
      )
    }
    if b.sampler_index < 0 || b.sampler_index > max_idx {
      return Err(
        UnitIndexOutOfRange(
          kind="sampler",
          index=b.sampler_index,
          max_index=max_idx,
        ),
      )
    }
    if seen_tex[b.unit_index] {
      return Err(DuplicateTextureUnit(unit_index=b.unit_index))
    }
    if seen_samp[b.sampler_index] {
      return Err(DuplicateSamplerUnit(sampler_index=b.sampler_index))
    }
    seen_tex[b.unit_index] = true
    seen_samp[b.sampler_index] = true
    if b.unit_index > max_tex_unit {
      max_tex_unit = b.unit_index
    }
    if b.sampler_index > max_samp_unit {
      max_samp_unit = b.sampler_index
    }
    match plan.pass_domain {
      PostOrSsao =>
        match b.role {
          PostInput => ()
          _ =>
            return Err(
              FixedUnitPlacementViolation(
                role="non_post_in_post_pass",
                expected_range="PostInput on units 0..3",
                actual_unit=b.unit_index,
              ),
            )
        }
      OpaqueOrMasked | TransmissiveOrBlended =>
        if is_material_role(b.role) {
          if b.unit_index < 0 || b.unit_index >= MATERIAL_MAX_PHYSICAL_UNITS {
            return Err(
              FixedUnitPlacementViolation(
                role="material",
                expected_range="0..10",
                actual_unit=b.unit_index,
              ),
            )
          }
          mat_count = mat_count + 1
        } else if is_ltc_role(b.role) {
          let exp_unit = match b.role {
            LtcMat => UNIT_LTC_MAT
            _ => UNIT_LTC_AMP
          }
          if b.unit_index != exp_unit {
            return Err(
              FixedUnitPlacementViolation(
                role="ltc",
                expected_range=exp_unit.to_string(),
                actual_unit=b.unit_index,
              ),
            )
          }
          ltc_count = ltc_count + 1
        } else if is_ibl_role(b.role) {
          let exp_unit = match b.role {
            IblIrradiance => UNIT_IBL_IRRADIANCE
            IblPmrem => UNIT_IBL_PMREM
            _ => UNIT_IBL_BRDF_LUT
          }
          if b.unit_index != exp_unit {
            return Err(
              FixedUnitPlacementViolation(
                role="ibl",
                expected_range=exp_unit.to_string(),
                actual_unit=b.unit_index,
              ),
            )
          }
          ibl_count = ibl_count + 1
        } else {
          match b.role {
            ShadowDepthArray => {
              if b.unit_index != UNIT_SHADOW_DEPTH_ARRAY {
                return Err(
                  FixedUnitPlacementViolation(
                    role="shadow_depth_array",
                    expected_range="14",
                    actual_unit=b.unit_index,
                  ),
                )
              }
              match b.sampler_kind {
                Comparison => ()
                Filtering =>
                  return Err(ShadowSamplerMustBeComparison(unit_index=b.unit_index))
              }
              shadow_count = shadow_count + 1
            }
            SsaoResult => {
              if b.unit_index != UNIT_CONTEXTUAL_15 {
                return Err(
                  FixedUnitPlacementViolation(
                    role="ssao_result",
                    expected_range="15",
                    actual_unit=b.unit_index,
                  ),
                )
              }
              match plan.pass_domain {
                OpaqueOrMasked => ()
                _ =>
                  return Err(
                    Unit15PolicyViolation(
                      reason="SPEC-R2-L01: SSAO unit 15 is allowed only in opaque/masked variants",
                    ),
                  )
              }
              ssao_count = ssao_count + 1
              unit_15_role = "ssao_result"
            }
            OpaqueSnapshot => {
              if b.unit_index != UNIT_CONTEXTUAL_15 {
                return Err(
                  FixedUnitPlacementViolation(
                    role="opaque_snapshot",
                    expected_range="15",
                    actual_unit=b.unit_index,
                  ),
                )
              }
              match plan.pass_domain {
                TransmissiveOrBlended => ()
                _ =>
                  return Err(
                    Unit15PolicyViolation(
                      reason="SPEC-R2-L01: opaque snapshot unit 15 is allowed only in foreground transmissive/blended passes",
                    ),
                  )
              }
              snapshot_count = snapshot_count + 1
              unit_15_role = "opaque_snapshot"
            }
            PostInput =>
              return Err(
                FixedUnitPlacementViolation(
                  role="post_input_in_scene_pass",
                  expected_range="PostOrSsao pass only",
                  actual_unit=b.unit_index,
                ),
              )
            _ => ()
          }
        }
    }
  }
  if ltc_count != 0 && ltc_count != 2 {
    return Err(
      FixedUnitPlacementViolation(
        role="ltc_lut_pair",
        expected_range="9..10 (both LtcMat and LtcAmp)",
        actual_unit=ltc_count,
      ),
    )
  }
  if ssao_count > 0 && snapshot_count > 0 {
    return Err(
      Unit15PolicyViolation(
        reason="SPEC-R2-L01: SSAO result and opaque snapshot are mutually exclusive on unit 15",
      ),
    )
  }
  if mat_count != plan.physical_material_units {
    return Err(
      SummaryCountMismatch(
        field="physical_material_units",
        declared=plan.physical_material_units,
        actual=mat_count,
      ),
    )
  }
  if ibl_count != plan.ibl_units {
    return Err(
      SummaryCountMismatch(
        field="ibl_units",
        declared=plan.ibl_units,
        actual=ibl_count,
      ),
    )
  }
  if shadow_count != plan.shadow_units {
    return Err(
      SummaryCountMismatch(
        field="shadow_units",
        declared=plan.shadow_units,
        actual=shadow_count,
      ),
    )
  }
  if ssao_count != plan.ssao_units {
    return Err(
      SummaryCountMismatch(
        field="ssao_units",
        declared=plan.ssao_units,
        actual=ssao_count,
      ),
    )
  }
  if snapshot_count != plan.opaque_snapshot_units {
    return Err(
      SummaryCountMismatch(
        field="opaque_snapshot_units",
        declared=plan.opaque_snapshot_units,
        actual=snapshot_count,
      ),
    )
  }
  Ok({
    variant_name: plan.variant_name,
    texture_count: count,
    sampler_count: count,
    max_texture_unit_index: max_tex_unit,
    max_sampler_unit_index: max_samp_unit,
    unit_15_role,
  })
}

///|
fn is_hex_sha256(s : String) -> Bool {
  if s.length() != 64 {
    return false
  }
  for i = 0; i < 64; i = i + 1 {
    let c = s[i].to_int()
    let digit = c >= 48 && c <= 57
    let lower = c >= 97 && c <= 102
    if !(digit || lower) {
      return false
    }
  }
  true
}

///|
/// Validates mixed-fixture channel packing preconditions per `design.md` line 86:
/// identical UV coordinates/transform, dimensions, mip policy, sampler parameters,
/// lossless compatible channel encoding, and pinned 64-hex SHA-256 digests.
pub fn validate_channel_packing(
  rule : ChannelPackRule,
  primary : TexturePackSource,
  secondary : TexturePackSource,
  packed_digest_sha256 : String,
) -> Result[PackedChannelReceipt, UnitBudgetError] {
  if primary.width <= 0 || primary.height <= 0 {
    return Err(IncompatiblePacking(rule~, reason="non-positive texture dimensions"))
  }
  if primary.width != secondary.width || primary.height != secondary.height {
    return Err(IncompatiblePacking(rule~, reason="texture dimensions differ"))
  }
  if primary.uv_set != secondary.uv_set {
    return Err(IncompatiblePacking(rule~, reason="uv_set indices differ"))
  }
  if primary.affine_m00 != secondary.affine_m00 ||
    primary.affine_m01 != secondary.affine_m01 ||
    primary.affine_offset_u != secondary.affine_offset_u ||
    primary.affine_m10 != secondary.affine_m10 ||
    primary.affine_m11 != secondary.affine_m11 ||
    primary.affine_offset_v != secondary.affine_offset_v {
    return Err(IncompatiblePacking(rule~, reason="UV affine transforms differ"))
  }
  if primary.mip_policy != secondary.mip_policy {
    return Err(IncompatiblePacking(rule~, reason="mip policy differs"))
  }
  if primary.sampler != secondary.sampler {
    return Err(IncompatiblePacking(rule~, reason="sampler parameters differ"))
  }
  if !is_hex_sha256(primary.digest_sha256) ||
    !is_hex_sha256(secondary.digest_sha256) ||
    !is_hex_sha256(packed_digest_sha256) {
    return Err(
      IncompatiblePacking(
        rule~,
        reason="source and packed image digests must be 64-char lowercase SHA-256 hex",
      ),
    )
  }
  match rule {
    PackAoIntoMrR => {
      let ok_pri = match primary.encoding {
        LinearGb | LinearRgba => true
        _ => false
      }
      let ok_sec = match secondary.encoding {
        LinearR | LinearRgba => true
        _ => false
      }
      if !(ok_pri && ok_sec) {
        return Err(
          IncompatiblePacking(
            rule~,
            reason="AO->MR_R packing requires linear metallic-roughness (GB) and linear AO (R)",
          ),
        )
      }
      Ok({
        rule,
        primary_digest_sha256: primary.digest_sha256,
        secondary_digest_sha256: secondary.digest_sha256,
        packed_digest_sha256,
        target_unit: 1,
        srgb_rgb_only: false,
      })
    }
    PackSheenRoughnessIntoSheenColorA => {
      let ok_pri = match primary.encoding {
        SrgbRgb | SrgbRgbLinearA => true
        _ => false
      }
      let ok_sec = match secondary.encoding {
        LinearRgba | LinearR | LinearG => true
        _ => false
      }
      if !(ok_pri && ok_sec) {
        return Err(
          IncompatiblePacking(
            rule~,
            reason="sheen roughness->sheen color A requires sRGB RGB primary and linear secondary",
          ),
        )
      }
      Ok({
        rule,
        primary_digest_sha256: primary.digest_sha256,
        secondary_digest_sha256: secondary.digest_sha256,
        packed_digest_sha256,
        target_unit: 7,
        srgb_rgb_only: true,
      })
    }
    PackSpecularFactorIntoSpecularColorA => {
      let ok_pri = match primary.encoding {
        SrgbRgb | SrgbRgbLinearA => true
        _ => false
      }
      let ok_sec = match secondary.encoding {
        LinearRgba | LinearR | LinearG => true
        _ => false
      }
      if !(ok_pri && ok_sec) {
        return Err(
          IncompatiblePacking(
            rule~,
            reason="specular factor->specular color A requires sRGB RGB primary and linear secondary",
          ),
        )
      }
      Ok({
        rule,
        primary_digest_sha256: primary.digest_sha256,
        secondary_digest_sha256: secondary.digest_sha256,
        packed_digest_sha256,
        target_unit: 8,
        srgb_rgb_only: true,
      })
    }
  }
}

///|
/// Portable WebGL2 / WebGPU vertex-stage texture unit floor (`SWB6-021`).
pub const VERTEX_PORTABLE_MAX_TEXTURES : Int = 16

///|
/// Portable combined fragment + vertex texture image unit floor (`SWB6-021`).
pub const COMBINED_PORTABLE_MAX_TEXTURES : Int = 32

///|
/// Portable WebGPU minimum `maxStorageBuffersPerShaderStage`.
pub const WEBGPU_PORTABLE_MAX_STORAGE_BUFFERS : Int = 8

///|
/// Canonical vertex-stage texture unit slot for the WebGL2 256-joint `RGBA32F` palette.
pub const VERTEX_UNIT_JOINT_PALETTE : Int = 0

///|
/// Canonical vertex-stage texture unit slot for the WebGL2 32-target morph delta `RGBA32F` texture.
pub const VERTEX_UNIT_MORPH_DELTAS : Int = 1

///|
/// Canonical vertex-stage texture unit slot for the WebGL2 previous-frame 256-joint palette (velocity pass).
pub const VERTEX_UNIT_PREV_JOINT_PALETTE : Int = 2

///|
#derive(Eq, Debug)
pub(all) enum VertexUnitRole {
  JointPaletteTex
  MorphDeltaTex
  PrevJointPaletteTex
  CustomVertexTex
}

///|
#derive(Eq, Debug)
pub(all) struct VertexUnitBinding {
  unit_index : Int
  sampler_index : Int
  role : VertexUnitRole
}

///|
/// Queried multi-stage device limits covering fragment, vertex, combined texture/sampler
/// budgets, and vertex-stage storage buffers (`SWB6-021`).
#derive(Eq, Debug)
pub(all) struct MultiStageDeviceLimits {
  backend : BackendApi
  fragment_max_textures : Int
  fragment_max_samplers : Int
  vertex_max_textures : Int
  vertex_max_samplers : Int
  combined_max_textures : Int
  combined_max_samplers : Int
  max_storage_buffers_per_shader_stage : Int
  observed_fragment_limits : ObservedStageLimits
}

///|
/// Full pre-compile multi-stage resource plan combining fragment texture units,
/// vertex deformation textures (WebGL2 `RGBA32F` joint/morph textures), and
/// vertex storage buffers (WebGPU joint/morph storage buffers) (`SWB6-021`).
#derive(Eq, Debug)
pub(all) struct MultiStageUnitPlan {
  fragment_plan : FragmentVariantPlan
  vertex_bindings : Array[VertexUnitBinding]
  vertex_storage_buffers : Int
}

///|
#derive(Eq, Debug)
pub(all) struct StageUnitBudgetSummary {
  fragment_summary : UnitBudgetSummary
  vertex_texture_count : Int
  vertex_sampler_count : Int
  vertex_storage_buffer_count : Int
  combined_texture_count : Int
  combined_sampler_count : Int
  max_vertex_unit_index : Int
}

///|
/// Portable WebGPU multi-stage device limits (`16` per stage, `32` combined, `8` storage buffers).
pub fn portable_webgpu_multistage_limits() -> MultiStageDeviceLimits {
  {
    backend: WebGpu,
    fragment_max_textures: FRAGMENT_MAX_TEXTURES,
    fragment_max_samplers: FRAGMENT_MAX_SAMPLERS,
    vertex_max_textures: VERTEX_PORTABLE_MAX_TEXTURES,
    vertex_max_samplers: VERTEX_PORTABLE_MAX_TEXTURES,
    combined_max_textures: COMBINED_PORTABLE_MAX_TEXTURES,
    combined_max_samplers: COMBINED_PORTABLE_MAX_TEXTURES,
    max_storage_buffers_per_shader_stage: WEBGPU_PORTABLE_MAX_STORAGE_BUFFERS,
    observed_fragment_limits: portable_webgpu_stage_limits(),
  }
}

///|
/// Portable WebGL2 multi-stage device limits (`16` fragment, `16` vertex, `32` combined, `0` storage buffers).
pub fn portable_webgl2_multistage_limits() -> MultiStageDeviceLimits {
  {
    backend: WebGl2,
    fragment_max_textures: FRAGMENT_MAX_TEXTURES,
    fragment_max_samplers: FRAGMENT_MAX_SAMPLERS,
    vertex_max_textures: VERTEX_PORTABLE_MAX_TEXTURES,
    vertex_max_samplers: VERTEX_PORTABLE_MAX_TEXTURES,
    combined_max_textures: COMBINED_PORTABLE_MAX_TEXTURES,
    combined_max_samplers: COMBINED_PORTABLE_MAX_TEXTURES,
    max_storage_buffers_per_shader_stage: 0,
    observed_fragment_limits: portable_webgl2_stage_limits(),
  }
}

///|
/// Computes canonical vertex-stage deformation bindings for skinning (`256` joints)
/// and pre-skinning GPU morphing (`32` targets):
/// - WebGPU uses read-only storage buffers (`0` vertex texture units).
/// - WebGL2 uses `RGBA32F` vertex textures explicitly budgeted against `vertex_max_textures`
///   and `combined_max_textures` (`SWB6-021`, `SWB6-066`, `SWB6-068`).
pub fn canonical_deformation_vertex_bindings(
  backend : BackendApi,
  skinned : Bool,
  morphed : Bool,
  velocity_pass? : Bool = false,
) -> (Array[VertexUnitBinding], Int) {
  match backend {
    WebGpu => {
      let mut storage = 0
      if skinned {
        storage = storage + 1
        if velocity_pass {
          storage = storage + 1
        }
      }
      if morphed {
        storage = storage + 1
      }
      ([], storage)
    }
    WebGl2 => {
      let bindings : Array[VertexUnitBinding] = []
      if skinned {
        bindings.push({
          unit_index: VERTEX_UNIT_JOINT_PALETTE,
          sampler_index: VERTEX_UNIT_JOINT_PALETTE,
          role: JointPaletteTex,
        })
      }
      if morphed {
        bindings.push({
          unit_index: VERTEX_UNIT_MORPH_DELTAS,
          sampler_index: VERTEX_UNIT_MORPH_DELTAS,
          role: MorphDeltaTex,
        })
      }
      if velocity_pass && skinned {
        bindings.push({
          unit_index: VERTEX_UNIT_PREV_JOINT_PALETTE,
          sampler_index: VERTEX_UNIT_PREV_JOINT_PALETTE,
          role: PrevJointPaletteTex,
        })
      }
      (bindings, 0)
    }
  }
}

///|
/// Enforces queried fragment-stage, vertex-stage, storage-buffer, and combined
/// texture/sampler unit limits before shader compilation (`SWB6-021`).
/// Refuses any variant that exceeds any individual stage or combined cap by even 1 unit.
pub fn validate_multistage_unit_plan(
  plan : MultiStageUnitPlan,
  limits : MultiStageDeviceLimits,
) -> Result[StageUnitBudgetSummary, UnitBudgetError] {
  if limits.observed_fragment_limits.backend != limits.backend {
    return Err(
      InvalidObservedLimits(
        reason="MultiStageDeviceLimits.backend does not match observed_fragment_limits.backend",
      ),
    )
  }
  if limits.fragment_max_textures <= 0 ||
    limits.fragment_max_samplers <= 0 ||
    limits.vertex_max_textures < 0 ||
    limits.vertex_max_samplers < 0 ||
    limits.combined_max_textures <= 0 ||
    limits.combined_max_samplers <= 0 ||
    limits.max_storage_buffers_per_shader_stage < 0 {
    return Err(
      InvalidObservedLimits(
        reason="queried multi-stage device limits must be non-negative (and fragment/combined > 0)",
      ),
    )
  }
  if plan.vertex_storage_buffers < 0 {
    return Err(
      InvalidObservedLimits(reason="vertex_storage_buffers must be non-negative"),
    )
  }
  // 1. Validate fragment stage plan against observed portable limits & queried fragment cap
  let frag_summary = match
    validate_fragment_unit_plan(plan.fragment_plan, limits.observed_fragment_limits) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  if frag_summary.texture_count > limits.fragment_max_textures {
    return Err(
      TextureBudgetExceeded(
        count=frag_summary.texture_count,
        limit=limits.fragment_max_textures,
      ),
    )
  }
  if frag_summary.sampler_count > limits.fragment_max_samplers {
    return Err(
      SamplerBudgetExceeded(
        count=frag_summary.sampler_count,
        limit=limits.fragment_max_samplers,
      ),
    )
  }
  // 2. Validate vertex storage buffer cap (WebGPU storage buffers; WebGL2 cap = 0)
  if plan.vertex_storage_buffers > limits.max_storage_buffers_per_shader_stage {
    return Err(
      VertexStorageBufferBudgetExceeded(
        count=plan.vertex_storage_buffers,
        limit=limits.max_storage_buffers_per_shader_stage,
      ),
    )
  }
  // 3. Validate vertex texture & sampler unit bindings
  let v_count = plan.vertex_bindings.length()
  if v_count > limits.vertex_max_textures {
    return Err(
      VertexTextureBudgetExceeded(
        count=v_count,
        limit=limits.vertex_max_textures,
      ),
    )
  }
  if v_count > limits.vertex_max_samplers {
    return Err(
      VertexSamplerBudgetExceeded(
        count=v_count,
        limit=limits.vertex_max_samplers,
      ),
    )
  }
  let seen_v_tex : Array[Int] = []
  let seen_v_samp : Array[Int] = []
  let mut max_v_unit = -1
  for i = 0; i < v_count; i = i + 1 {
    let b = plan.vertex_bindings[i]
    if b.unit_index < 0 || b.unit_index >= limits.vertex_max_textures {
      return Err(
        UnitIndexOutOfRange(
          kind="vertex_texture",
          index=b.unit_index,
          max_index=limits.vertex_max_textures - 1,
        ),
      )
    }
    if b.sampler_index < 0 || b.sampler_index >= limits.vertex_max_samplers {
      return Err(
        UnitIndexOutOfRange(
          kind="vertex_sampler",
          index=b.sampler_index,
          max_index=limits.vertex_max_samplers - 1,
        ),
      )
    }
    for j = 0; j < seen_v_tex.length(); j = j + 1 {
      if seen_v_tex[j] == b.unit_index {
        return Err(DuplicateVertexTextureUnit(unit_index=b.unit_index))
      }
    }
    for j = 0; j < seen_v_samp.length(); j = j + 1 {
      if seen_v_samp[j] == b.sampler_index {
        return Err(DuplicateVertexSamplerUnit(sampler_index=b.sampler_index))
      }
    }
    seen_v_tex.push(b.unit_index)
    seen_v_samp.push(b.sampler_index)
    if b.unit_index > max_v_unit {
      max_v_unit = b.unit_index
    }
  }
  // 4. Validate combined fragment + vertex texture/sampler budgets via proved v6 kernel (SWB6-021)
  let (tex_ok, combined_tex) = @v6p.texture_unit_budget_checked(
    frag_summary.texture_count,
    v_count,
    limits.fragment_max_textures,
    limits.vertex_max_textures,
    limits.combined_max_textures,
  )
  if !tex_ok {
    return Err(
      CombinedTextureBudgetExceeded(
        count=frag_summary.texture_count + v_count,
        limit=limits.combined_max_textures,
      ),
    )
  }
  let (samp_ok, combined_samp) = @v6p.texture_unit_budget_checked(
    frag_summary.sampler_count,
    v_count,
    limits.fragment_max_samplers,
    limits.vertex_max_samplers,
    limits.combined_max_samplers,
  )
  if !samp_ok {
    return Err(
      CombinedSamplerBudgetExceeded(
        count=frag_summary.sampler_count + v_count,
        limit=limits.combined_max_samplers,
      ),
    )
  }
  Ok({
    fragment_summary: frag_summary,
    vertex_texture_count: v_count,
    vertex_sampler_count: v_count,
    vertex_storage_buffer_count: plan.vertex_storage_buffers,
    combined_texture_count: combined_tex,
    combined_sampler_count: combined_samp,
    max_vertex_unit_index: max_v_unit,
  })
}
