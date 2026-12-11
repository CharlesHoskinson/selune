///|
/// Frozen Wave 1 (`N05-A`) and Wave 2 (`N05-B`) typed pass graph IR, HDR
/// capability probe schema, tone mapping & bloom/output profiles, optional pass
/// availability decisions, `SPEC-R2-L01` unit 15 policy, CPU/shader pass types,
/// target pool lifecycle types, and graph hazard refusal errors for
/// `hoskinson/jenevelle/v5_postfx` (`SWB5-061`..`SWB5-067`, `SWB5-072`).

///|
pub const V5_POSTFX_SCHEMA_VERSION : String = "jenevelle.v5.postfx/1"

///|
pub const V5_POSTFX_THREEJS_REF_COMMIT : String = "fd2bd09ef84abb6c80d825066d193812aed1e1e4"

///|
pub const V5_POSTFX_PASS_DESCRIPTOR_MAX_TEXTURES : Int32 = 4

///|
pub const V5_POSTFX_OPAQUE_SNAPSHOT_UNIT : Int32 = 15

///|
pub const V5_POSTFX_SSAO_OPAQUE_UNIT : Int32 = 15

///|
pub const V5_POSTFX_MAX_BLOOM_MIP_LEVELS : Int32 = 8

///|
pub const V5_POSTFX_DEFAULT_EXPOSURE : Double = 1.0

///|
pub const V5_POSTFX_WORKING_COLOR_SPACE : String = "linear-srgb-rec709"

///|
pub const V5_POSTFX_SEPARABLE_AXIS_ORDER : String = "horizontal_then_vertical"

///|
pub const V5_POSTFX_ABI_DESCRIPTOR_SHA256 : String = "3478f4643c87ae2f9eba3875a125a5ab0baf5de8e0557df98bba283381054146"

///|
pub const V5_POSTFX_FIXTURE_SCHEMA_SHA256 : String = "85b93616fefabff2ce0f8bc85f92b7e4f1901261071db3fd638a381014e7bb2f"

///|
#derive(Eq, Debug)
pub(all) enum RenderBackend {
  WebGpu
  WebGl2
}

///|
pub fn RenderBackend::label(self : RenderBackend) -> String {
  match self {
    WebGpu => "webgpu"
    WebGl2 => "webgl2"
  }
}

///|
#derive(Eq, Debug)
pub(all) enum AttachmentFormat {
  Rgba16Float
  Rgba16fHalfFloat
  Rg11b10Ufloat
  Rgba8Unorm
  Rgba8UnormSrgb
  Bgra8Unorm
  Bgra8UnormSrgb
  Srgb8Alpha8
  Depth32Float
  Depth24Plus
  DepthComponent24
  R8Unorm
  Rgba16FloatViewNormal
}

///|
pub fn AttachmentFormat::label(self : AttachmentFormat) -> String {
  match self {
    Rgba16Float => "rgba16float"
    Rgba16fHalfFloat => "RGBA16F+HALF_FLOAT"
    Rg11b10Ufloat => "rg11b10ufloat"
    Rgba8Unorm => "rgba8unorm"
    Rgba8UnormSrgb => "rgba8unorm-srgb"
    Bgra8Unorm => "bgra8unorm"
    Bgra8UnormSrgb => "bgra8unorm-srgb"
    Srgb8Alpha8 => "SRGB8_ALPHA8"
    Depth32Float => "depth32float"
    Depth24Plus => "depth24plus"
    DepthComponent24 => "DEPTH_COMPONENT24"
    R8Unorm => "r8unorm"
    Rgba16FloatViewNormal => "rgba16float-view-normal"
  }
}

///|
pub fn AttachmentFormat::is_hdr_color(self : AttachmentFormat) -> Bool {
  match self {
    Rgba16Float | Rgba16fHalfFloat | Rg11b10Ufloat => true
    Rgba8Unorm
    | Rgba8UnormSrgb
    | Bgra8Unorm
    | Bgra8UnormSrgb
    | Srgb8Alpha8
    | Depth32Float
    | Depth24Plus
    | DepthComponent24
    | R8Unorm
    | Rgba16FloatViewNormal => false
  }
}

///|
pub fn AttachmentFormat::is_srgb_encoded(self : AttachmentFormat) -> Bool {
  match self {
    Rgba8UnormSrgb | Bgra8UnormSrgb | Srgb8Alpha8 => true
    Rgba16Float
    | Rgba16fHalfFloat
    | Rg11b10Ufloat
    | Rgba8Unorm
    | Bgra8Unorm
    | Depth32Float
    | Depth24Plus
    | DepthComponent24
    | R8Unorm
    | Rgba16FloatViewNormal => false
  }
}

///|
pub fn AttachmentFormat::is_depth(self : AttachmentFormat) -> Bool {
  match self {
    Depth32Float | Depth24Plus | DepthComponent24 => true
    Rgba16Float
    | Rgba16fHalfFloat
    | Rg11b10Ufloat
    | Rgba8Unorm
    | Rgba8UnormSrgb
    | Bgra8Unorm
    | Bgra8UnormSrgb
    | Srgb8Alpha8
    | R8Unorm
    | Rgba16FloatViewNormal => false
  }
}

///|
pub fn AttachmentFormat::is_compatible_with_backend(
  self : AttachmentFormat,
  backend : RenderBackend,
) -> Bool {
  match (backend, self) {
    (WebGpu, Rgba16Float)
    | (WebGpu, Rg11b10Ufloat)
    | (WebGpu, Rgba8Unorm)
    | (WebGpu, Rgba8UnormSrgb)
    | (WebGpu, Bgra8Unorm)
    | (WebGpu, Bgra8UnormSrgb)
    | (WebGpu, Depth32Float)
    | (WebGpu, Depth24Plus)
    | (WebGpu, R8Unorm)
    | (WebGpu, Rgba16FloatViewNormal) => true
    (WebGl2, Rgba16fHalfFloat)
    | (WebGl2, Rg11b10Ufloat)
    | (WebGl2, Rgba8Unorm)
    | (WebGl2, Srgb8Alpha8)
    | (WebGl2, DepthComponent24)
    | (WebGl2, R8Unorm)
    | (WebGl2, Rgba16FloatViewNormal) => true
    _ => false
  }
}

///|
#derive(Eq, Debug)
pub(all) enum AttachmentRole {
  IblEnvironment
  ShadowDepthArray
  SceneColor
  SceneDepth
  OpaqueSnapshot
  SsaoReplayDepth
  SsaoReplayViewNormal
  SsaoOcclusion
  FinalResolvedColor
  BloomDownsampleMip(Int32)
  BloomUpsampleMip(Int32)
  BloomComposite
  ToneMappedSdr
  SdrAntiAliased
  PresentationTarget
}

///|
pub fn AttachmentRole::label(self : AttachmentRole) -> String {
  match self {
    IblEnvironment => "ibl_environment"
    ShadowDepthArray => "shadow_depth_array"
    SceneColor => "scene_color"
    SceneDepth => "scene_depth"
    OpaqueSnapshot => "opaque_snapshot"
    SsaoReplayDepth => "ssao_replay_depth"
    SsaoReplayViewNormal => "ssao_replay_view_normal"
    SsaoOcclusion => "ssao_occlusion"
    FinalResolvedColor => "final_resolved_color"
    BloomDownsampleMip(level) => "bloom_downsample_mip_" + level.to_string()
    BloomUpsampleMip(level) => "bloom_upsample_mip_" + level.to_string()
    BloomComposite => "bloom_composite"
    ToneMappedSdr => "tone_mapped_sdr"
    SdrAntiAliased => "sdr_anti_aliased"
    PresentationTarget => "presentation_target"
  }
}

///|
/// `SPEC-R2-L01` mutually exclusive fragment unit 15 binding role.
#derive(Eq, Debug)
pub(all) enum Unit15Role {
  Unit15Unused
  Unit15SsaoResult
  Unit15OpaqueSnapshot
}

///|
pub fn Unit15Role::label(self : Unit15Role) -> String {
  match self {
    Unit15Unused => "unused"
    Unit15SsaoResult => "ssao_result"
    Unit15OpaqueSnapshot => "opaque_snapshot"
  }
}

///|
#derive(Eq, Debug)
pub(all) enum ColorDomain {
  SceneLinearHdr
  DisplayLinearSrgb
  DisplayEncodedSrgb
  DepthLinear
  ViewSpaceNormal
  ScalarOcclusion
}

///|
pub fn ColorDomain::label(self : ColorDomain) -> String {
  match self {
    SceneLinearHdr => "scene_linear_hdr"
    DisplayLinearSrgb => "display_linear_srgb"
    DisplayEncodedSrgb => "display_encoded_srgb"
    DepthLinear => "depth_linear"
    ViewSpaceNormal => "view_space_normal"
    ScalarOcclusion => "scalar_occlusion"
  }
}

///|
#derive(Eq, Debug)
pub(all) enum HandleLifecycle {
  Staging
  Active
  RetiringFencePending
  Retired
}

///|
pub fn HandleLifecycle::label(self : HandleLifecycle) -> String {
  match self {
    Staging => "staging"
    Active => "active"
    RetiringFencePending => "retiring_fence_pending"
    Retired => "retired"
  }
}

///|
#derive(Eq, Debug)
pub(all) struct AttachmentHandle {
  handle_id : Int32
  name : String
  role : AttachmentRole
  format : AttachmentFormat
  color_domain : ColorDomain
  sample_count : Int32
  width : Int32
  height : Int32
  device_generation : Int32
  target_generation : Int32
  lifecycle : HandleLifecycle
  is_external_upstream : Bool
}

///|
#derive(Eq, Debug)
pub(all) enum ToneMapOperator {
  AgX
  ACESFilmic
  Neutral
  Reinhard
  Cineon
  Linear
}

///|
pub fn ToneMapOperator::label(self : ToneMapOperator) -> String {
  match self {
    AgX => "AgX"
    ACESFilmic => "ACESFilmic"
    Neutral => "Neutral"
    Reinhard => "Reinhard"
    Cineon => "Cineon"
    Linear => "Linear"
  }
}

///|
pub fn ToneMapOperator::threejs_reference_symbol(
  self : ToneMapOperator,
) -> String {
  match self {
    AgX => "agxToneMapping"
    ACESFilmic => "acesFilmicToneMapping"
    Neutral => "neutralToneMapping"
    Reinhard => "reinhardToneMapping"
    Cineon => "cineonToneMapping"
    Linear => "linearToneMapping"
  }
}

///|
/// Core four operators required by `design.md:116` and `SWB5-065`.
pub fn ToneMapOperator::core_v5() -> Array[ToneMapOperator] {
  [AgX, ACESFilmic, Neutral, Reinhard]
}

///|
/// Full Three.js pinned tone-mapping operator catalog.
pub fn ToneMapOperator::all() -> Array[ToneMapOperator] {
  [AgX, ACESFilmic, Neutral, Reinhard, Cineon, Linear]
}

///|
#derive(Eq, Debug)
pub(all) struct ToneMapProfile {
  operator : ToneMapOperator
  exposure : Double
  exposure_applications : Int32
  working_space : String
  threejs_ref_commit : String
}

///|
pub fn ToneMapProfile::default_for(
  operator : ToneMapOperator,
  exposure~ : Double = V5_POSTFX_DEFAULT_EXPOSURE,
) -> ToneMapProfile {
  {
    operator,
    exposure,
    exposure_applications: 1,
    working_space: V5_POSTFX_WORKING_COLOR_SPACE,
    threejs_ref_commit: V5_POSTFX_THREEJS_REF_COMMIT,
  }
}

///|
#derive(Eq, Debug)
pub(all) enum OutputEncodingMode {
  HardwareSrgbTarget
  ExplicitShaderSrgb
}

///|
pub fn OutputEncodingMode::label(self : OutputEncodingMode) -> String {
  match self {
    HardwareSrgbTarget => "hardware_srgb_target"
    ExplicitShaderSrgb => "explicit_shader_srgb"
  }
}

///|
#derive(Eq, Debug)
pub(all) struct OutputEncodingProfile {
  mode : OutputEncodingMode
  target_format : AttachmentFormat
  shader_encodes_srgb : Bool
  srgb_encode_count : Int32
}

///|
pub fn OutputEncodingProfile::for_target_format(
  target_format : AttachmentFormat,
) -> OutputEncodingProfile {
  if target_format.is_srgb_encoded() {
    {
      mode: HardwareSrgbTarget,
      target_format,
      shader_encodes_srgb: false,
      srgb_encode_count: 1,
    }
  } else {
    {
      mode: ExplicitShaderSrgb,
      target_format,
      shader_encodes_srgb: true,
      srgb_encode_count: 1,
    }
  }
}

///|
#derive(Eq, Debug)
pub(all) struct BloomProfile {
  enabled : Bool
  threshold_linear : Double
  intensity : Double
  mip_levels : Int32
  separable_axis_order : String
  evaluated_pre_tonemap : Bool
  transparent_aware_composite : Bool
}

///|
pub fn BloomProfile::default_linear_hdr(
  enabled~ : Bool = true,
  threshold_linear~ : Double = 1.0,
  intensity~ : Double = 0.35,
  mip_levels~ : Int32 = 4,
) -> BloomProfile {
  {
    enabled,
    threshold_linear,
    intensity,
    mip_levels,
    separable_axis_order: V5_POSTFX_SEPARABLE_AXIS_ORDER,
    evaluated_pre_tonemap: true,
    transparent_aware_composite: true,
  }
}

///|
#derive(Eq, Debug)
pub(all) enum SdrAaMethod {
  None
  Fxaa
  Smaa
}

///|
pub fn SdrAaMethod::label(self : SdrAaMethod) -> String {
  match self {
    None => "none"
    Fxaa => "fxaa"
    Smaa => "smaa"
  }
}

///|
#derive(Eq, Debug)
pub(all) enum OptionalPassKind {
  Ssao
  SdrAntiAliasing
  LinearBloom
}

///|
pub fn OptionalPassKind::label(self : OptionalPassKind) -> String {
  match self {
    Ssao => "ssao"
    SdrAntiAliasing => "sdr_anti_aliasing"
    LinearBloom => "linear_bloom"
  }
}

///|
#derive(Eq, Debug)
pub(all) enum OptionalPassState {
  Enabled
  Omitted
  Degraded
  DisabledUnsupported
}

///|
pub fn OptionalPassState::label(self : OptionalPassState) -> String {
  match self {
    Enabled => "enabled"
    Omitted => "omitted"
    Degraded => "degraded"
    DisabledUnsupported => "disabled_unsupported"
  }
}

///|
#derive(Eq, Debug)
pub(all) struct OptionalPassDecision {
  pass_kind : OptionalPassKind
  requested : Bool
  state : OptionalPassState
  reason_code : String
  required_capabilities : Array[String]
  bound_handles : Array[Int32]
}

///|
#derive(Eq, Debug)
pub(all) struct FormatCapabilityProbe {
  format : AttachmentFormat
  pixel_type_half_float : Bool
  texture_format_supported : Bool
  color_renderable : Bool
  blending_supported : Bool
  linear_filtering_supported : Bool
  msaa_resolve_supported : Bool
  framebuffer_complete : Bool
  supported_sample_counts : Array[Int32]
}

///|
#derive(Eq, Debug)
pub(all) struct BackendCapabilityProbe {
  backend : RenderBackend
  hdr_probe : FormatCapabilityProbe
  ldr_probe : FormatCapabilityProbe
  single_sample_depth_sampling : Bool
  depth_attachment_complete : Bool
  max_pass_descriptor_textures : Int32
  presentation_format : AttachmentFormat
  reduced_feature_profile : Bool
  has_visible_checkpoint : Bool
}

///|
#derive(Eq, Debug)
pub(all) enum TargetProfileKind {
  HdrWebGpuRgba16Float
  HdrWebGl2Rgba16fHalfFloat
  HdrRg11b10UfloatFallback
  LdrDegraded
  StaticCheckpointPreserved
}

///|
pub fn TargetProfileKind::label(self : TargetProfileKind) -> String {
  match self {
    HdrWebGpuRgba16Float => "hdr_webgpu_rgba16float"
    HdrWebGl2Rgba16fHalfFloat => "hdr_webgl2_rgba16f_half_float"
    HdrRg11b10UfloatFallback => "hdr_rg11b10ufloat_fallback"
    LdrDegraded => "ldr_degraded"
    StaticCheckpointPreserved => "static_checkpoint_preserved"
  }
}

///|
#derive(Eq, Debug)
pub(all) struct TargetProfile {
  kind : TargetProfileKind
  backend : RenderBackend
  color_format : AttachmentFormat
  depth_format : AttachmentFormat
  presentation_format : AttachmentFormat
  sample_count : Int32
  hdr_enabled : Bool
  msaa_enabled : Bool
  manual_bilinear_required : Bool
  degradation_reasons : Array[String]
  disabled_hdr_effects : Array[OptionalPassKind]
  preserves_visible_checkpoint : Bool
}

///|
#derive(Eq, Debug)
pub(all) enum PostPassKind {
  SkinAndStage
  ShadowDepth
  SsaoInputReplay
  SsaoOcclusion
  OpaqueMaskedScene
  OpaqueSnapshotResolve
  ForegroundTransmissiveTransparent
  FinalColorResolve
  LinearHdrBloomDownsample(Int32)
  LinearHdrBloomUpsample(Int32)
  LinearHdrBloomComposite
  ToneMapping
  OptionalSdrAntiAliasing
  SrgbPresentation
}

///|
pub fn PostPassKind::label(self : PostPassKind) -> String {
  match self {
    SkinAndStage => "skin_and_stage"
    ShadowDepth => "shadow_depth"
    SsaoInputReplay => "ssao_input_replay"
    SsaoOcclusion => "ssao_occlusion"
    OpaqueMaskedScene => "opaque_masked_scene"
    OpaqueSnapshotResolve => "opaque_snapshot_resolve"
    ForegroundTransmissiveTransparent => "foreground_transmissive_transparent"
    FinalColorResolve => "final_color_resolve"
    LinearHdrBloomDownsample(level) =>
      "linear_hdr_bloom_downsample_" + level.to_string()
    LinearHdrBloomUpsample(level) =>
      "linear_hdr_bloom_upsample_" + level.to_string()
    LinearHdrBloomComposite => "linear_hdr_bloom_composite"
    ToneMapping => "tone_mapping"
    OptionalSdrAntiAliasing => "optional_sdr_anti_aliasing"
    SrgbPresentation => "srgb_presentation"
  }
}

///|
pub fn PostPassKind::is_post_sampling_stage(self : PostPassKind) -> Bool {
  match self {
    LinearHdrBloomDownsample(_)
    | LinearHdrBloomUpsample(_)
    | LinearHdrBloomComposite
    | ToneMapping
    | OptionalSdrAntiAliasing
    | SrgbPresentation => true
    SkinAndStage
    | ShadowDepth
    | SsaoInputReplay
    | SsaoOcclusion
    | OpaqueMaskedScene
    | OpaqueSnapshotResolve
    | ForegroundTransmissiveTransparent
    | FinalColorResolve => false
  }
}

///|
pub fn PostPassKind::is_bloom_stage(self : PostPassKind) -> Bool {
  match self {
    LinearHdrBloomDownsample(_)
    | LinearHdrBloomUpsample(_)
    | LinearHdrBloomComposite => true
    _ => false
  }
}

///|
#derive(Eq, Debug)
pub(all) struct PostPassNode {
  pass_id : String
  kind : PostPassKind
  reads : Array[Int32]
  writes : Array[Int32]
  resolve_source : Int32?
  resolve_target : Int32?
  preserves_msaa_color : Bool
  preserves_msaa_depth : Bool
  depth_test_enabled : Bool
  depth_write_enabled : Bool
  alpha_blend_depth_write_disabled : Bool
  uses_msaa_depth_blit : Bool
  ssao_indirect_only : Bool
  descriptor_texture_count : Int32
}

///|
#derive(Eq, Debug)
pub(all) struct PostPlanRequest {
  width : Int32
  height : Int32
  device_generation : Int32
  target_generation : Int32
  requested_sample_count : Int32
  ssao_requested : Bool
  bloom_profile : BloomProfile
  tone_map_profile : ToneMapProfile
  sdr_aa_method : SdrAaMethod
  has_transmissive_or_transparent : Bool
}

///|
pub fn PostPlanRequest::default_hdr_silhouette(
  width~ : Int32 = 1280,
  height~ : Int32 = 720,
  device_generation~ : Int32 = 1,
  target_generation~ : Int32 = 1,
  requested_sample_count~ : Int32 = 4,
  operator~ : ToneMapOperator = AgX,
) -> PostPlanRequest {
  {
    width,
    height,
    device_generation,
    target_generation,
    requested_sample_count,
    ssao_requested: true,
    bloom_profile: BloomProfile::default_linear_hdr(),
    tone_map_profile: ToneMapProfile::default_for(operator),
    sdr_aa_method: Fxaa,
    has_transmissive_or_transparent: true,
  }
}

///|
#derive(Eq, Debug)
pub(all) struct PostPlan {
  schema_version : String
  backend : RenderBackend
  profile : TargetProfile
  width : Int32
  height : Int32
  device_generation : Int32
  target_generation : Int32
  handles : Array[AttachmentHandle]
  passes : Array[PostPassNode]
  optional_decisions : Array[OptionalPassDecision]
  bloom_profile : BloomProfile
  tone_map_profile : ToneMapProfile
  output_encoding : OutputEncodingProfile
}

///|
#derive(Eq, Debug)
pub(all) struct TargetPoolState {
  active_device_generation : Int32
  active_target_generation : Int32
  active_width : Int32
  active_height : Int32
  active_profile : TargetProfile
  active_handles : Array[AttachmentHandle]
  retiring_handles : Array[AttachmentHandle]
  last_completed_fence_generation : Int32
}

///|
#derive(Eq, Debug)
pub(all) struct PostGraphController {
  mut active_plan : PostPlan?
  mut active_pool : TargetPoolState?
}

///|
pub fn PostGraphController::new() -> PostGraphController {
  { active_plan: None, active_pool: None, }
}

///|
#derive(Eq, Debug)
pub(all) struct PostGraphAdmissionSummary {
  capability_supported : Bool
  all_reads_resolved : Bool
  acyclic : Bool
  no_read_write_feedback : Bool
  distinct_write_attachments : Bool
  opaque_resolved_before_foreground : Bool
  foreground_preserves_msaa_depth : Bool
  final_resolved_before_post : Bool
  ssao_uses_single_sample_replay_only : Bool
  bloom_pre_tonemap_linear : Bool
  exposure_applied_once : Bool
  srgb_encoded_once : Bool
  optional_decisions_consistent : Bool
  all_handles_current_generation : Bool
  pass_count : Int32
  handle_count : Int32
}

///|
/// Linear or display RGBA pixel record for CPU production post-processing kernels.
#derive(Eq, Debug)
pub(all) struct LinearRgba {
  r : Double
  g : Double
  b : Double
  a : Double
}

///|
pub fn LinearRgba::new(
  r : Double,
  g : Double,
  b : Double,
  a : Double,
) -> LinearRgba {
  { r, g, b, a, }
}

///|
pub fn LinearRgba::black() -> LinearRgba {
  { r: 0.0, g: 0.0, b: 0.0, a: 1.0, }
}

///|
/// Tagged 2D pixel buffer carrying explicit `ColorDomain` and sample count.
#derive(Eq, Debug)
pub(all) struct HdrImage {
  width : Int32
  height : Int32
  domain : ColorDomain
  sample_count : Int32
  pixels : Array[LinearRgba]
}

///|
/// Single-sample replayed opaque+masked depth & view-normal inputs for SSAO (`SWB5-062`, `SWB5-067`).
#derive(Eq, Debug)
pub(all) struct SsaoReplayBuffer {
  width : Int32
  height : Int32
  sample_count : Int32
  depth : Array[Double]
  normal_x : Array[Double]
  normal_y : Array[Double]
  normal_z : Array[Double]
}

///|
/// Complete linear HDR bloom pyramid output including intermediate levels for inspection (`SWB5-064`).
#derive(Eq, Debug)
pub(all) struct BloomPyramidResult {
  bright_pass : HdrImage
  downsample_mips : Array[HdrImage]
  upsample_mips : Array[HdrImage]
  composite_hdr : HdrImage
}

///|
/// Output presentation result separating pre-encoding display linear values from
/// presented sRGB-encoded 8-bit pixels (`SWB5-066`, `design.md:116`).
#derive(Eq, Debug)
pub(all) struct PresentedFrame {
  width : Int32
  height : Int32
  encoding : OutputEncodingProfile
  pre_encoding_linear : HdrImage
  shader_written_rgb : HdrImage
  presented_srgb_u8 : Array[Int32]
}

///|
/// Production execution inputs for one full HDR/post frame through `PostGraphController::execute_frame`.
#derive(Eq, Debug)
pub(all) struct PostFrameInputs {
  opaque_direct_msaa : Array[HdrImage]
  opaque_indirect_msaa : Array[HdrImage]
  ssao_replay : SsaoReplayBuffer?
  transmissive_mask : Array[Double]
  transmissive_ior_tint : LinearRgba
  blend_overlay_msaa : Array[HdrImage]
}

///|
/// Recorded checkpoints emitted by a complete production `execute_frame` pass sequence.
#derive(Eq, Debug)
pub(all) struct PostFrameOutput {
  device_generation : Int32
  target_generation : Int32
  opaque_snapshot : HdrImage
  ssao_occlusion : HdrImage?
  final_resolved_hdr : HdrImage
  bloom_result : BloomPyramidResult?
  tonemapped_sdr : HdrImage
  sdr_aa_output : HdrImage?
  presented : PresentedFrame
  unit15_opaque_role : Unit15Role
  unit15_foreground_role : Unit15Role
}

///|
/// Paired WGSL and GLSL ES 3.00 post-processing fragment shader emitters generated
/// from a validated `PostPlan` (`design.md:118`).
#derive(Eq, Debug)
pub(all) struct EmittedPostShaders {
  backend : RenderBackend
  tone_map_operator : ToneMapOperator
  output_encoding : OutputEncodingMode
  bloom_enabled : Bool
  ssao_enabled : Bool
  sdr_aa_method : SdrAaMethod
  wgsl_bloom_bright : String
  wgsl_bloom_blur : String
  wgsl_output_tonemap : String
  wgsl_ssao : String
  glsl_bloom_bright : String
  glsl_bloom_blur : String
  glsl_output_tonemap : String
  glsl_ssao : String
}

///|
#derive(Eq, Debug)
pub(all) enum PostGraphError {
  InvalidDimensions(width~ : Int32, height~ : Int32)
  InvalidGeneration(device_generation~ : Int32, target_generation~ : Int32)
  NoAdmissibleTargetProfile(reason~ : String)
  IncompleteFramebufferRefused(
    backend~ : RenderBackend,
    format~ : AttachmentFormat,
  )
  CapabilityMismatch(pass_id~ : String, reason~ : String)
  DuplicateHandleId(handle_id~ : Int32)
  DuplicatePassId(pass_id~ : String)
  UnknownHandleReference(pass_id~ : String, handle_id~ : Int32)
  UnresolvedRead(pass_id~ : String, handle_id~ : Int32)
  CyclicDependency(pass_ids~ : Array[String])
  ReadWriteFeedbackHazard(pass_id~ : String, handle_id~ : Int32)
  PingPongAliasHazard(pass_id~ : String, handle_id~ : Int32)
  EarlyResolveHazard(pass_id~ : String, reason~ : String)
  UnresolvedMsaaPostRead(pass_id~ : String, handle_id~ : Int32)
  ForegroundMsaaDepthLost(pass_id~ : String, reason~ : String)
  MsaaDepthBlitRefused(pass_id~ : String, handle_id~ : Int32, reason~ : String)
  InvalidSsaoSource(pass_id~ : String, handle_id~ : Int32, reason~ : String)
  PassOrderViolation(
    pass_id~ : String,
    expected_after~ : String,
    reason~ : String,
  )
  BloomAfterToneMapHazard(pass_id~ : String, reason~ : String)
  BloomPyramidHazard(pass_id~ : String, reason~ : String)
  InvalidToneMapConfig(reason~ : String)
  DuplicateExposureHazard(applications~ : Int32)
  DoubleSrgbEncodingHazard(target_format~ : AttachmentFormat)
  MissingSrgbEncodingHazard(target_format~ : AttachmentFormat)
  OptionalPassDecisionMismatch(pass_kind~ : OptionalPassKind, reason~ : String)
  DisabledOptionalPassSampled(
    pass_id~ : String,
    pass_kind~ : OptionalPassKind,
    handle_id~ : Int32,
  )
  PassDescriptorTextureBudgetExceeded(
    pass_id~ : String,
    count~ : Int32,
    limit~ : Int32,
  )
  StaleGenerationRefused(
    expected_device_gen~ : Int32,
    actual_device_gen~ : Int32,
    expected_target_gen~ : Int32,
    actual_target_gen~ : Int32,
  )
  DimensionMismatchRefused(
    handle_id~ : Int32,
    expected_width~ : Int32,
    expected_height~ : Int32,
    actual_width~ : Int32,
    actual_height~ : Int32,
  )
  RetiredHandleRefused(pass_id~ : String, handle_id~ : Int32)
  IncompleteTargetSetRefused(reason~ : String)
  Unit15BindingConflict(pass_id~ : String, reason~ : String)
  BloomOnLdrTargetRefused(
    pass_id~ : String,
    format~ : AttachmentFormat,
    reason~ : String,
  )
  ShaderDigestMismatch(
    variant_id~ : String,
    expected_sha256~ : String,
    actual_sha256~ : String,
  )
  ShaderStubRefused(variant_id~ : String, reason~ : String)
  JitterCoherenceHazard(pass_id~ : String, stage~ : String, reason~ : String)
  DuplicateAttachmentId(attachment_id~ : String)
  UnknownAttachmentReference(pass_id~ : String, attachment_id~ : String)
  ReadBeforeWriteHazard(
    pass_id~ : String,
    attachment_id~ : String,
    reason~ : String,
  )
  SamePassAttachmentAlias(pass_id~ : String, attachment_id~ : String)
}

///|
pub fn PostGraphError::code(self : PostGraphError) -> String {
  match self {
    InvalidDimensions(..) => "invalid_dimensions"
    InvalidGeneration(..) => "invalid_generation"
    NoAdmissibleTargetProfile(..) => "no_admissible_target_profile"
    IncompleteFramebufferRefused(..) => "incomplete_framebuffer_refused"
    CapabilityMismatch(..) => "capability_mismatch"
    DuplicateHandleId(..) => "duplicate_handle_id"
    DuplicatePassId(..) => "duplicate_pass_id"
    UnknownHandleReference(..) => "unknown_handle_reference"
    UnresolvedRead(..) => "unresolved_read"
    CyclicDependency(..) => "cyclic_dependency"
    ReadWriteFeedbackHazard(..) => "read_write_feedback_hazard"
    PingPongAliasHazard(..) => "ping_pong_alias_hazard"
    EarlyResolveHazard(..) => "early_resolve_hazard"
    UnresolvedMsaaPostRead(..) => "unresolved_msaa_post_read"
    ForegroundMsaaDepthLost(..) => "foreground_msaa_depth_lost"
    MsaaDepthBlitRefused(..) => "msaa_depth_blit_refused"
    InvalidSsaoSource(..) => "invalid_ssao_source"
    PassOrderViolation(..) => "pass_order_violation"
    BloomAfterToneMapHazard(..) => "bloom_after_tonemap_hazard"
    BloomPyramidHazard(..) => "bloom_pyramid_hazard"
    InvalidToneMapConfig(..) => "invalid_tonemap_config"
    DuplicateExposureHazard(..) => "duplicate_exposure_hazard"
    DoubleSrgbEncodingHazard(..) => "double_srgb_encoding_hazard"
    MissingSrgbEncodingHazard(..) => "missing_srgb_encoding_hazard"
    OptionalPassDecisionMismatch(..) => "optional_pass_decision_mismatch"
    DisabledOptionalPassSampled(..) => "disabled_optional_pass_sampled"
    PassDescriptorTextureBudgetExceeded(..) =>
      "pass_descriptor_texture_budget_exceeded"
    StaleGenerationRefused(..) => "stale_generation_refused"
    DimensionMismatchRefused(..) => "dimension_mismatch_refused"
    RetiredHandleRefused(..) => "retired_handle_refused"
    IncompleteTargetSetRefused(..) => "incomplete_target_set_refused"
    Unit15BindingConflict(..) => "unit15_binding_conflict"
    BloomOnLdrTargetRefused(..) => "bloom_on_ldr_target_refused"
    ShaderDigestMismatch(..) => "shader_digest_mismatch"
    ShaderStubRefused(..) => "shader_stub_refused"
    JitterCoherenceHazard(..) => "jitter_coherence_hazard"
    DuplicateAttachmentId(..) => "duplicate_attachment_id"
    UnknownAttachmentReference(..) => "unknown_attachment_reference"
    ReadBeforeWriteHazard(..) => "read_before_write_hazard"
    SamePassAttachmentAlias(..) => "same_pass_attachment_alias"
  }
}

///|
/// SHA-256 digests for all WGSL and GLSL ES 3.00 shaders in `EmittedPostShaders`
/// (`SWB6-037`).
#derive(Eq, Debug)
pub(all) struct EmittedPostShaderDigests {
  wgsl_bloom_bright_sha256 : String
  wgsl_bloom_blur_sha256 : String
  wgsl_output_tonemap_sha256 : String
  wgsl_ssao_sha256 : String
  glsl_bloom_bright_sha256 : String
  glsl_bloom_blur_sha256 : String
  glsl_output_tonemap_sha256 : String
  glsl_ssao_sha256 : String
  combined_sha256 : String
}

///|
/// Production post-processing shader variant identifier (`SWB6-037`, `SWB6-056`..`SWB6-063`).
#derive(Eq, Debug)
pub(all) enum PostShaderVariantKind {
  GtaoHorizonOcclusion
  BloomMaskedBright
  BloomDownsample
  BloomSeparableBlur
  BloomUpsample
  SmaaEdgeDetect
  SmaaBlendWeights
  SmaaNeighborhoodBlend
  TemporalReprojectionAa
  ScreenSpaceReflections
  DepthOfFieldCoc
  DepthOfFieldBokeh
  StableIdOutline
  ColorGradingLut3d
  OutputToneMap
  Fxaa311Quality
}

///|
pub fn PostShaderVariantKind::label(self : PostShaderVariantKind) -> String {
  match self {
    GtaoHorizonOcclusion => "gtao_horizon_occlusion"
    BloomMaskedBright => "bloom_masked_bright"
    BloomDownsample => "bloom_downsample"
    BloomSeparableBlur => "bloom_separable_blur"
    BloomUpsample => "bloom_upsample"
    SmaaEdgeDetect => "smaa_edge_detect"
    SmaaBlendWeights => "smaa_blend_weights"
    SmaaNeighborhoodBlend => "smaa_neighborhood_blend"
    TemporalReprojectionAa => "temporal_reprojection_aa"
    ScreenSpaceReflections => "screen_space_reflections"
    DepthOfFieldCoc => "depth_of_field_coc"
    DepthOfFieldBokeh => "depth_of_field_bokeh"
    StableIdOutline => "stable_id_outline"
    ColorGradingLut3d => "color_grading_lut3d"
    OutputToneMap => "output_tonemap"
    Fxaa311Quality => "fxaa_311_quality"
  }
}

///|
pub fn PostShaderVariantKind::is_bloom_variant(
  self : PostShaderVariantKind,
) -> Bool {
  match self {
    BloomMaskedBright
    | BloomDownsample
    | BloomSeparableBlur
    | BloomUpsample => true
    _ => false
  }
}

///|
/// Paired WGSL and GLSL ES 3.00 source text plus pure MoonBit FIPS 180-4 SHA-256
/// digests for a single post-processing shader pass (`SWB6-037`, `SWB6-056`..`SWB6-063`).
#derive(Eq, Debug)
pub(all) struct EmittedShaderVariant {
  variant_id : String
  kind : PostShaderVariantKind
  enabled : Bool
  wgsl_source : String
  wgsl_sha256 : String
  glsl_source : String
  glsl_sha256 : String
  combined_sha256 : String
  texture_binding_count : Int32
}

///|
/// Configuration selecting which production post-processing shader variants to emit
/// in `emit_post_shader_bundle` (`SWB6-037`, `SWB6-056`..`SWB6-063`).
#derive(Eq, Debug)
pub(all) struct PostShaderBundleConfig {
  gtao_enabled : Bool
  bloom_enabled : Bool
  bloom_masked_only : Bool
  smaa_enabled : Bool
  traa_enabled : Bool
  ssr_enabled : Bool
  dof_enabled : Bool
  outline_enabled : Bool
  outline_width_px : Int32
  lut_3d_enabled : Bool
  lut_domain : ColorDomain
  fxaa_enabled : Bool
}

///|
pub fn PostShaderBundleConfig::default_for_plan(
  plan : PostPlan,
) -> PostShaderBundleConfig {
  let gtao_enabled = match
    find_optional_decision(plan.optional_decisions, Ssao) {
    Some(d) => d.state == Enabled
    None => true
  }
  let bloom_enabled = if !plan.profile.hdr_enabled {
    false
  } else {
    match find_optional_decision(plan.optional_decisions, LinearBloom) {
      Some(d) => d.state == Enabled
      None => plan.bloom_profile.enabled
    }
  }
  let aa_decision = find_optional_decision(
    plan.optional_decisions,
    SdrAntiAliasing,
  )
  let smaa_enabled = match aa_decision {
    Some(d) => d.state == Enabled && d.reason_code == "admitted_sdr_smaa"
    None => false
  }
  let fxaa_enabled = match aa_decision {
    Some(d) => d.state == Enabled && d.reason_code != "admitted_sdr_smaa"
    None => true
  }
  {
    gtao_enabled,
    bloom_enabled,
    bloom_masked_only: true,
    smaa_enabled,
    traa_enabled: plan.profile.hdr_enabled,
    ssr_enabled: plan.profile.hdr_enabled,
    dof_enabled: plan.profile.hdr_enabled,
    outline_enabled: true,
    outline_width_px: 2,
    lut_3d_enabled: true,
    lut_domain: DisplayLinearSrgb,
    fxaa_enabled,
  }
}

///|
pub fn PostShaderBundleConfig::full_production_hdr(
  outline_width_px~ : Int32 = 2,
  lut_domain~ : ColorDomain = DisplayLinearSrgb,
) -> PostShaderBundleConfig {
  {
    gtao_enabled: true,
    bloom_enabled: true,
    bloom_masked_only: true,
    smaa_enabled: true,
    traa_enabled: true,
    ssr_enabled: true,
    dof_enabled: true,
    outline_enabled: true,
    outline_width_px,
    lut_3d_enabled: true,
    lut_domain,
    fxaa_enabled: true,
  }
}

///|
/// Complete paired WGSL + GLSL ES 3.00 production post-processing shader bundle
/// with per-variant and manifest-wide SHA-256 digests (`SWB6-037`, `SWB6-056`..`SWB6-063`).
#derive(Eq, Debug)
pub(all) struct EmittedPostShaderBundle {
  backend : RenderBackend
  profile_kind : TargetProfileKind
  hdr_enabled : Bool
  bloom_enabled : Bool
  bloom_pass_count : Int32
  tone_map_operator : ToneMapOperator
  output_encoding : OutputEncodingMode
  srgb_encode_count : Int32
  lut_domain : ColorDomain
  outline_width_px : Int32
  variants : Array[EmittedShaderVariant]
  manifest_sha256 : String
}

///|
/// Logical stage classification for passes registered in a composable post graph
/// (`SWB6-055`, `SWB6-056`, `SWB6-063`).
#derive(Eq, Debug)
pub(all) enum ComposablePassStage {
  DepthPrepass
  GtaoPass
  OpaqueScene
  TransmissionCopy
  ReflectionPass
  TemporalAccumulation
  LinearHdrBloom
  DepthOfField
  StableIdOutlinePass
  ColorGradingLut
  ToneMappingPass
  PostAntiAliasing
  DisplayEncode
  CustomUserPass(String)
}

///|
pub fn ComposablePassStage::label(self : ComposablePassStage) -> String {
  match self {
    DepthPrepass => "depth_prepass"
    GtaoPass => "gtao_pass"
    OpaqueScene => "opaque_scene"
    TransmissionCopy => "transmission_copy"
    ReflectionPass => "reflection_pass"
    TemporalAccumulation => "temporal_accumulation"
    LinearHdrBloom => "linear_hdr_bloom"
    DepthOfField => "depth_of_field"
    StableIdOutlinePass => "stable_id_outline"
    ColorGradingLut => "color_grading_lut"
    ToneMappingPass => "tone_mapping"
    PostAntiAliasing => "post_anti_aliasing"
    DisplayEncode => "display_encode"
    CustomUserPass(name) => "custom:" + name
  }
}

///|
pub fn ComposablePassStage::is_bloom(self : ComposablePassStage) -> Bool {
  match self {
    LinearHdrBloom => true
    _ => false
  }
}

///|
pub fn ComposablePassStage::is_custom(self : ComposablePassStage) -> Bool {
  match self {
    CustomUserPass(_) => true
    _ => false
  }
}

///|
/// Typed attachment declaration in a composable post-processing graph (`SWB6-055`).
#derive(Eq, Debug)
pub(all) struct ComposableAttachmentDecl {
  attachment_id : String
  format : AttachmentFormat
  color_domain : ColorDomain
  width : Int32
  height : Int32
  sample_count : Int32
  is_external_input : Bool
  is_presentation_output : Bool
}

///|
/// Pass declaration in a composable post-processing graph supporting built-in and
/// caller-registered custom passes with typed read/write attachment edges (`SWB6-055`).
#derive(Eq, Debug)
pub(all) struct ComposablePassDecl {
  pass_id : String
  stage : ComposablePassStage
  reads : Array[String]
  writes : Array[String]
  explicit_after : Array[String]
  receives_subpixel_jitter : Bool
  applies_srgb_encode : Bool
  requires_hdr_target : Bool
  texture_binding_count : Int32
}

///|
/// Caller-assembled composable post-processing pass graph validated before GPU
/// target allocation (`SWB6-055`, `SWB6-056`, `SWB6-063`).
#derive(Eq, Debug)
pub(all) struct ComposablePostGraph {
  backend : RenderBackend
  scene_color_format : AttachmentFormat
  presentation_format : AttachmentFormat
  width : Int32
  height : Int32
  temporal_jitter_enabled : Bool
  jitter_offset_x : Double
  jitter_offset_y : Double
  attachments : Array[ComposableAttachmentDecl]
  passes : Array[ComposablePassDecl]
}

///|
/// Computed attachment liveness interval and pooled transient target slot (`SWB6-055`).
#derive(Eq, Debug)
pub(all) struct AttachmentLifetime {
  attachment_id : String
  format : AttachmentFormat
  color_domain : ColorDomain
  first_write_index : Int32
  first_use_index : Int32
  last_use_index : Int32
  allocated_slot : Int32
  is_transient : Bool
}

///|
/// Subpixel jitter propagation summary across opaque, transmission, and reflection
/// passes (`SWB6-063`).
#derive(Eq, Debug)
pub(all) struct JitterPropagationReport {
  temporal_jitter_enabled : Bool
  jitter_offset_x : Double
  jitter_offset_y : Double
  opaque_jitter_propagated : Bool
  transmission_jitter_propagated : Bool
  reflection_jitter_propagated : Bool
  coherent : Bool
}

///|
/// Single pass in a deterministic topologically sorted post-processing schedule.
#derive(Eq, Debug)
pub(all) struct ScheduledPassEntry {
  order_index : Int32
  pass_id : String
  stage : ComposablePassStage
  reads : Array[String]
  writes : Array[String]
  receives_subpixel_jitter : Bool
  applies_srgb_encode : Bool
}

///|
/// Validated, topologically sorted composable post-processing schedule with
/// resource lifetimes, jitter coherence flags, exact pass counts, and digest
/// (`SWB6-055`, `SWB6-056`, `SWB6-063`).
#derive(Eq, Debug)
pub(all) struct ComposablePostSchedule {
  backend : RenderBackend
  scene_color_format : AttachmentFormat
  presentation_format : AttachmentFormat
  hdr_enabled : Bool
  ordered_passes : Array[ScheduledPassEntry]
  lifetimes : Array[AttachmentLifetime]
  pooled_transient_slot_count : Int32
  jitter_report : JitterPropagationReport
  total_pass_count : Int32
  bloom_pass_count : Int32
  custom_pass_count : Int32
  srgb_encode_count : Int32
  gpu_targets_allocated : Int32
  schedule_sha256 : String
}
