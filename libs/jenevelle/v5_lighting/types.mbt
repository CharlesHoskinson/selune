///|
/// Core types, ABI constants, coordinate conventions, and frozen shadow/light
/// contracts for `hoskinson/jenevelle/v5_lighting` (`SWB5-021`..`SWB5-029`).
///
/// Reference authority:
/// - `openspec/changes/jenevelle-v5/design.md` (Lighting and shadows; Backend
///   coordinate and depth conventions)
/// - `openspec/changes/jenevelle-v5/specs/lighting-and-shadow-maps/spec.md`
/// - Pinned Three.js `mrdoob/three.js@fd2bd09ef84abb6c80d825066d193812aed1e1e4`

///|
pub const V5_LIGHTING_PROFILE_VERSION : String = "selune.jenevelle.v5.lighting/1"

///|
pub const THREEJS_REFERENCE_COMMIT : String = "fd2bd09ef84abb6c80d825066d193812aed1e1e4"

///|
pub const THREEJS_LIGHT_UTILS_PATH : String = "src/nodes/lighting/LightUtils.js"

///|
pub const THREEJS_CSM_PATH : String = "examples/jsm/csm/CSM.js"

///|
pub const THREEJS_CSM_FRUSTUM_PATH : String = "examples/jsm/csm/CSMFrustum.js"

///|
pub const THREEJS_LIGHTS_PARS_PATH : String = "src/renderers/shaders/ShaderChunk/lights_pars_begin.glsl.js"

///|
/// Pinned Wave 1 frozen schema & profile SHA-256 digests consumed by `N03-B`.
pub const SHADOW_PROFILE_JSON_SHA256 : String = "aca5c4735e7112b1231adeacfb1bf04e626b4e9d40a2c0a8be935a8687d6900f"

///|
pub const ABI_DESCRIPTOR_JSON_SHA256 : String = "3478f4643c87ae2f9eba3875a125a5ab0baf5de8e0557df98bba283381054146"

///|
pub const ABI_VECTORS_JSON_SHA256 : String = "48a3db5e3a3e1a2dde4ef4fc47b364f55239e099b1205b48de39c6d580494f1c"

///|
/// Canonical 80 B light record: 5 aligned `vec4` rows (16 B alignment, LE).
/// Row 0 (offset  0): position.xyz, range (or ground RGB, 0 for hemisphere)
/// Row 1 (offset 16): color.rgb (linear), intensity
/// Row 2 (offset 32): emission_direction.xyz (or up.xyz for hemi), outer_cone_cos
/// Row 3 (offset 48): inner_cone_cos, 0.0, 0.0, 0.0 (reserved strictly zero)
/// Row 4 (offset 64): u32 type, u32 stable_id, u32 shadow_slot, u32 flags
pub const LIGHT_RECORD_BYTES : Int = 80

///|
pub const LIGHT_RECORD_VEC4_COUNT : Int = 5

///|
pub const LIGHT_RECORD_ALIGN_BYTES : Int = 16

///|
pub const LIGHT_RECORD_LANE_COUNT : Int = 20

///|
/// Canonical 32 B light header: 2 aligned `vec4` rows before the light array.
/// Row 0 (offset  0): u32 active_count, u32 overflow_count, u32 shadow_layer_count, u32 flags
/// Row 1 (offset 16): f32 ambient_r, f32 ambient_g, f32 ambient_b, f32 reserved(0.0)
pub const LIGHT_HEADER_BYTES : Int = 32

///|
/// Pinned fragment texture unit reserved for the comparison-sampled shadow depth array.
pub const SHADOW_ARRAY_TEXTURE_UNIT : Int = 14

///|
/// Absent shadow-slot sentinel for unshadowed lights (`0xFFFFFFFF`).
pub const SHADOW_SLOT_NONE : UInt = 0xFFFFFFFFU

///|
/// Punctual light type discriminators packed in Row 4 lane 0 (`u32`).
pub const LIGHT_TYPE_DIRECTIONAL : UInt = 0U

///|
pub const LIGHT_TYPE_POINT : UInt = 1U

///|
pub const LIGHT_TYPE_SPOT : UInt = 2U

///|
pub const LIGHT_TYPE_AMBIENT : UInt = 3U

///|
pub const LIGHT_TYPE_HEMISPHERE : UInt = 4U

///|
/// Light record flag bits packed in Row 4 lane 3 (`u32`), matching
/// `tools/jenevelle-v5-qa/shader/abi-descriptor.json` (`3478f464...`).
pub const LIGHT_FLAG_CASTS_SHADOW : UInt = 0x1U

///|
pub const LIGHT_FLAG_INFINITE_RANGE : UInt = 0x2U

///|
pub const LIGHT_FLAG_CSM_ENABLED : UInt = 0x4U

///|
/// Pinned Three.js / Frostbite inverse-square distance attenuation constants.
pub const PUNCTUAL_DECAY_EXPONENT : Double = 2.0

///|
pub const DISTANCE_ATTENUATION_MIN_DIST_SQ : Double = 0.01

///|
/// Pinned CSM defaults (`examples/jsm/csm/CSM.js` practical split).
pub const CSM_DEFAULT_CASCADES : Int = 3

///|
pub const CSM_MAX_CASCADES : Int = 4

///|
pub const CSM_PRACTICAL_LAMBDA : Double = 0.5

///|
/// Pinned point-light cube shadow face count (`+X, -X, +Y, -Y, +Z, -Z`).
pub const POINT_SHADOW_FACE_COUNT : Int = 6

///|
/// Fixed quantization scale for light importance before tie-break sorting.
pub const DEFAULT_IMPORTANCE_QUANT_SCALE : Int = 65536

///|
pub const PI : Double = 3.14159265358979323846

///|
pub const HALF_PI : Double = 1.57079632679489661923

///|
/// Minimal right-handed 3D vector (scene-linear RGB or world/view coordinates).
#derive(Eq, Debug)
pub(all) struct Vec3 {
  x : Double
  y : Double
  z : Double
}

///|
/// Minimal 4D homogeneous vector.
#derive(Eq, Debug)
pub(all) struct Vec4 {
  x : Double
  y : Double
  z : Double
  w : Double
}

///|
/// Column-major 4x4 matrix (16 elements, `m[col * 4 + row]`) for column vectors.
#derive(Eq, Debug)
pub(all) struct Mat4 {
  m : FixedArray[Double]
}

///|
/// Axis-aligned bounding box in world or light space.
#derive(Eq, Debug)
pub(all) struct Aabb {
  min : Vec3
  max : Vec3
}

///|
/// Normalized plane `dot(normal, p) + d >= 0` defines the inside half-space.
#derive(Eq, Debug)
pub(all) struct FrustumPlane {
  normal : Vec3
  d : Double
}

///|
/// Six-plane camera view frustum for pre-sort visibility culling.
#derive(Eq, Debug)
pub(all) struct CameraFrustum {
  planes : FixedArray[FrustumPlane]
}

///|
/// Target graphics backend for coordinate, clip-Z, render-target V, and depth format rules.
#derive(Eq, Debug)
pub(all) enum GraphicsBackend {
  WebGpu
  WebGl2
}

///|
pub fn GraphicsBackend::label(self : GraphicsBackend) -> String {
  match self {
    WebGpu => "webgpu"
    WebGl2 => "webgl2"
  }
}

///|
/// Pinned comparison-sampled shadow depth array formats (`SWB5-026`, `SWB5-029`).
#derive(Eq, Debug)
pub(all) enum ShadowDepthFormat {
  Depth32Float
  DepthComponent24
  Depth24Plus
  Depth16Unorm
}

///|
pub fn ShadowDepthFormat::label(self : ShadowDepthFormat) -> String {
  match self {
    Depth32Float => "depth32float"
    DepthComponent24 => "DEPTH_COMPONENT24"
    Depth24Plus => "depth24plus"
    Depth16Unorm => "depth16unorm"
  }
}

///|
pub fn ShadowDepthFormat::depth_bits(self : ShadowDepthFormat) -> Int {
  match self {
    Depth32Float => 32
    DepthComponent24 => 24
    Depth24Plus => 24
    Depth16Unorm => 16
  }
}

///|
/// Aligned GPU storage bytes per shadow texel used for conservative memory budgeting.
pub fn ShadowDepthFormat::aligned_bytes_per_texel(
  self : ShadowDepthFormat,
) -> Int {
  match self {
    Depth32Float => 4
    DepthComponent24 => 4
    Depth24Plus => 4
    Depth16Unorm => 2
  }
}

///|
/// Canonical NDC clip-space Z interval.
#derive(Eq, Debug)
pub(all) enum ClipZRange {
  ZeroToOne
  MinusOneToOne
}

///|
/// Render-target image coordinate origin.
#derive(Eq, Debug)
pub(all) enum RenderTargetOrigin {
  TopLeft
  LowerLeft
}

///|
/// Ordinary forward-Z depth comparison function (`clear = 1.0`).
#derive(Eq, Debug)
pub(all) enum DepthCompareOp {
  LessEqual
}

///|
/// Frozen per-backend coordinate, clip-Z, render-target V, and depth convention.
#derive(Eq, Debug)
pub(all) struct BackendConventionProfile {
  backend : GraphicsBackend
  clip_z : ClipZRange
  rt_origin : RenderTargetOrigin
  flip_rt_v_once : Bool
  depth_clear : Double
  depth_compare : DepthCompareOp
  default_shadow_format : ShadowDepthFormat
  right_handed : Bool
  camera_looks_neg_z : Bool
}

///|
/// Canonical cube-map face indices in fixed world-axis order (`+X,-X,+Y,-Y,+Z,-Z`).
#derive(Eq, Debug)
pub(all) enum CubeFace {
  PosX
  NegX
  PosY
  NegY
  PosZ
  NegZ
}

///|
pub fn CubeFace::index(self : CubeFace) -> Int {
  match self {
    PosX => 0
    NegX => 1
    PosY => 2
    NegY => 3
    PosZ => 4
    NegZ => 5
  }
}

///|
pub fn CubeFace::label(self : CubeFace) -> String {
  match self {
    PosX => "+X"
    NegX => "-X"
    PosY => "+Y"
    NegY => "-Y"
    PosZ => "+Z"
    NegZ => "-Z"
  }
}

///|
pub fn CubeFace::all_canonical() -> FixedArray[CubeFace] {
  [PosX, NegX, PosY, NegY, PosZ, NegZ]
}

///|
/// Punctual directional light (`KHR_lights_punctual`, infinite distance, lux).
/// `emission_direction` is the unit world vector along which light rays travel.
#derive(Eq, Debug)
pub(all) struct DirectionalLight {
  stable_id : UInt
  color_linear : Vec3
  intensity : Double
  emission_direction : Vec3
  casts_shadow : Bool
  csm_enabled : Bool
}

///|
/// Punctual point light (`KHR_lights_punctual`, candela).
/// `range == 0.0` denotes unbounded inverse-square falloff; `range > 0.0`
/// applies the pinned Three.js/Frostbite smooth cutoff window.
#derive(Eq, Debug)
pub(all) struct PointLight {
  stable_id : UInt
  position : Vec3
  color_linear : Vec3
  intensity : Double
  range : Double
  casts_shadow : Bool
  shadow_near : Double
}

///|
/// Punctual spot light (`KHR_lights_punctual`, candela).
/// `emission_direction` is the unit world vector along the cone axis (light -> target).
/// Cone angles satisfy `0 <= inner_cone_angle < outer_cone_angle <= PI / 2`.
#derive(Eq, Debug)
pub(all) struct SpotLight {
  stable_id : UInt
  position : Vec3
  emission_direction : Vec3
  color_linear : Vec3
  intensity : Double
  range : Double
  inner_cone_angle : Double
  outer_cone_angle : Double
  casts_shadow : Bool
  shadow_near : Double
}

///|
/// Constant diffuse ambient fill in scene-linear units.
#derive(Eq, Debug)
pub(all) struct AmbientLight {
  stable_id : UInt
  color_linear : Vec3
  intensity : Double
}

///|
/// Hemisphere diffuse fill interpolating ground and sky by signed world normal.
#derive(Eq, Debug)
pub(all) struct HemisphereLight {
  stable_id : UInt
  sky_color_linear : Vec3
  ground_color_linear : Vec3
  intensity : Double
  up_direction : Vec3
}

///|
/// Unified Jenevelle v5 light sum type.
#derive(Eq, Debug)
pub(all) enum Light {
  Directional(DirectionalLight)
  Point(PointLight)
  Spot(SpotLight)
  Ambient(AmbientLight)
  Hemisphere(HemisphereLight)
}

///|
pub fn Light::stable_id(self : Light) -> UInt {
  match self {
    Directional(l) => l.stable_id
    Point(l) => l.stable_id
    Spot(l) => l.stable_id
    Ambient(l) => l.stable_id
    Hemisphere(l) => l.stable_id
  }
}

///|
pub fn Light::type_code(self : Light) -> UInt {
  match self {
    Directional(_) => LIGHT_TYPE_DIRECTIONAL
    Point(_) => LIGHT_TYPE_POINT
    Spot(_) => LIGHT_TYPE_SPOT
    Ambient(_) => LIGHT_TYPE_AMBIENT
    Hemisphere(_) => LIGHT_TYPE_HEMISPHERE
  }
}

///|
pub fn Light::casts_shadow(self : Light) -> Bool {
  match self {
    Directional(l) => l.casts_shadow
    Point(l) => l.casts_shadow
    Spot(l) => l.casts_shadow
    Ambient(_) => false
    Hemisphere(_) => false
  }
}

///|
/// Scene light candidate with declared priority and raw floating-point importance
/// prior to deterministic quantization, frustum/range culling, and sorting.
#derive(Eq, Debug)
pub(all) struct LightEntry {
  light : Light
  declared_priority : Int
  importance_score : Double
  enabled : Bool
}

///|
/// Unpacked view of one canonical 80 B (`5 vec4`) light record.
#derive(Eq, Debug)
pub(all) struct PackedLightRecord {
  row0_x : Float
  row0_y : Float
  row0_z : Float
  row0_w : Float
  row1_x : Float
  row1_y : Float
  row1_z : Float
  row1_w : Float
  row2_x : Float
  row2_y : Float
  row2_z : Float
  row2_w : Float
  row3_x : Float
  row3_y : Float
  row3_z : Float
  row3_w : Float
  light_type : UInt
  stable_id : UInt
  shadow_slot : UInt
  flags : UInt
}

///|
/// Selected light entry after deterministic visibility culling and ranking.
#derive(Eq, Debug)
pub(all) struct SelectedLight {
  light : Light
  declared_priority : Int
  quantized_importance : UInt
  shadow_slot : UInt
}

///|
/// Resource budget profile bounding light counts, UBO size, and shadow capacity.
#derive(Eq, Debug)
pub(all) struct LightBudgetProfile {
  profile_id : String
  backend : GraphicsBackend
  depth_format : ShadowDepthFormat
  max_lights : Int
  max_ubo_bytes : Int
  max_shadow_layers : Int
  max_shadow_map_resolution : Int
  max_shadow_bytes : Int
  max_allocation_bytes : Int
  importance_quant_scale : Int
  retained_lighting_mode : String
}

///|
/// Deterministic bounded light selection and aligned upload payload (`SWB5-023`).
#derive(Eq, Debug)
pub(all) struct LightList {
  active_generation : Int
  owner_generation : Int
  selected : Array[SelectedLight]
  selected_ids : Array[UInt]
  effective_capacity : Int
  visible_count : Int
  culled_count : Int
  overflow_count : Int
  ambient_sum_linear : Vec3
  header_bytes : Int
  record_stride_bytes : Int
  total_upload_bytes : Int
  packed_upload : Bytes
}

///|
/// Explicit write-slice ownership claim admitted via `v5_proofs::owns_disjoint_slice`.
#derive(Eq, Debug)
pub(all) struct WriteSliceClaim {
  owner_generation : Int
  offset : Int
  length : Int
}

///|
/// Active camera pose for full perspective frustum CSM cascade fitting (`SWB5-025`).
#derive(Eq, Debug)
pub(all) struct CameraPose {
  eye : Vec3
  target : Vec3
  up : Vec3
  fov_y_rad : Double
  aspect : Double
  near : Double
  far : Double
}

///|
/// Current-frame animated skinned caster input before bone-pose AABB evaluation (`SWB5-024`).
#derive(Eq, Debug)
pub(all) struct SkinnedCasterPoseInput {
  caster_id : UInt
  bind_bounds : Aabb
  bone_matrices : Array[Mat4]
  pose_sample_num : Int
  pose_sample_den : Int
  alpha_mask_enabled : Bool
  alpha_cutoff : Double
}

///|
/// Combined scene-linear diffuse/direct irradiance at one shading surface point.
#derive(Eq, Debug)
pub(all) struct SurfaceLightingResult {
  direct_punctual_linear : Vec3
  ambient_fill_linear : Vec3
  hemisphere_fill_linear : Vec3
  total_linear : Vec3
}

///|
/// Sampleable shadow depth map buffer for deterministic CPU PCF evaluation (`SWB5-026`).
#derive(Eq, Debug)
pub(all) struct ShadowDepthMap {
  width : Int
  height : Int
  backend : GraphicsBackend
  depth_format : ShadowDepthFormat
  depths : FixedArray[Double]
}

///|
/// Resolved point-light cubemap array lookup in shadow depth array unit 14 (`SWB5-029`).
#derive(Eq, Debug)
pub(all) struct PointShadowLookup {
  light_stable_id : UInt
  face : CubeFace
  face_index : Int
  array_layer : Int
  shadow_array_texture_unit : Int
  u : Double
  v_canonical : Double
  v_sample : Double
  compare_depth : Double
  in_clip_range : Bool
  backend : GraphicsBackend
}

///|
/// Resolved spot-light perspective shadow lookup in shadow depth array unit 14 (`SWB5-029`).
#derive(Eq, Debug)
pub(all) struct SpotShadowLookup {
  light_stable_id : UInt
  array_layer : Int
  shadow_array_texture_unit : Int
  u : Double
  v_canonical : Double
  v_sample : Double
  compare_depth : Double
  in_frustum : Bool
  backend : GraphicsBackend
}

///|
/// CSM split distribution scheme (`examples/jsm/csm/CSM.js`).
#derive(Eq, Debug)
pub(all) enum CsmSplitMode {
  Practical(Double)
  Uniform
  Logarithmic
}

///|
/// Frozen directional cascaded shadow map profile (`SWB5-025`).
#derive(Eq, Debug)
pub(all) struct CsmProfile {
  profile_id : String
  backend : GraphicsBackend
  cascade_count : Int
  split_mode : CsmSplitMode
  camera_near : Double
  camera_far : Double
  max_shadow_distance : Double
  map_resolution : Int
  blend_region_fraction : Double
  light_margin : Double
  pcf_footprint_texels : Int
}

///|
/// Computed camera-space split interval for one CSM cascade.
#derive(Eq, Debug)
pub(all) struct CascadeSplit {
  cascade_index : Int
  near_distance : Double
  far_distance : Double
  break_fraction : Double
}

///|
/// Fitted and texel-snapped directional cascade orthographic transform.
#derive(Eq, Debug)
pub(all) struct CascadeFit {
  cascade_index : Int
  split : CascadeSplit
  light_space_center_raw : Vec3
  light_space_center_snapped : Vec3
  ortho_half_extent : Double
  world_units_per_texel : Double
  near_plane : Double
  far_plane : Double
  view_matrix : Mat4
  projection_matrix : Mat4
  backend : GraphicsBackend
}

///|
/// Single PCF kernel tap offset in texels and normalized weight.
#derive(Eq, Debug)
pub(all) struct PcfTap {
  dx : Double
  dy : Double
  weight : Double
}

///|
/// Frozen explicit PCF filter kernel profile (`SWB5-026`).
#derive(Eq, Debug)
pub(all) struct PcfKernelProfile {
  kernel_id : String
  footprint_texels : Int
  radius_texels : Double
  taps : FixedArray[PcfTap]
}

///|
/// Frozen forced-bias negative control specification for acne or peter-panning.
#derive(Eq, Debug)
pub(all) struct ShadowNegativeControlSpec {
  control_id : String
  fault_kind : String
  forced_depth_bias : Double
  forced_normal_offset_slope_bias : Double
  forced_slope_normal_bias_texels : Double
  min_expected_violations : Int
}

///|
/// Independently frozen per-backend & per-depth-format bias and edge-band profile.
#derive(Eq, Debug)
pub(all) struct ShadowBiasProfile {
  profile_id : String
  backend : GraphicsBackend
  depth_format : ShadowDepthFormat
  map_resolution : Int
  depth_bias : Double
  normal_offset_slope_bias : Double
  slope_normal_bias_texels : Double
  min_ndotl_clamp : Double
  pcf_kernel : PcfKernelProfile
  edge_band_exclusion_texels : Double
  acne_shadow_threshold : Double
  peter_panning_lit_threshold : Double
  allowed_acne_outside_edge_band : Int
  allowed_peter_panning_outside_edge_band : Int
  forced_zero_bias_control : ShadowNegativeControlSpec
  forced_excess_bias_control : ShadowNegativeControlSpec
}

///|
/// Analytic/supersampled receiver pixel classification mask for `SWB5-026`.
#derive(Eq, Debug)
pub(all) enum ShadowMaskPixelClass {
  LitReceiver
  ContactShadow
  EdgeBandExcluded
}

///|
/// Deterministic shadow mask classification report (`SWB5-026`).
#derive(Eq, Debug)
pub(all) struct ShadowClassificationReport {
  profile_id : String
  total_pixels : Int
  lit_receiver_pixels : Int
  contact_shadow_pixels : Int
  edge_band_excluded_pixels : Int
  acne_violations : Int
  peter_panning_violations : Int
  within_profile_bounds : Bool
}

///|
/// Static or animated skinned shadow caster descriptor bound to a rational sample.
#derive(Eq, Debug)
pub(all) struct ShadowCasterDesc {
  caster_id : UInt
  is_skinned : Bool
  pose_sample_num : Int
  pose_sample_den : Int
  alpha_mask_enabled : Bool
  alpha_cutoff : Double
  world_bounds : Aabb
}

///|
/// Spot cone-aligned perspective shadow projection (`SWB5-029`).
#derive(Eq, Debug)
pub(all) struct SpotShadowProjection {
  light_stable_id : UInt
  backend : GraphicsBackend
  fov_y_rad : Double
  aspect : Double
  near_plane : Double
  far_plane : Double
  view_matrix : Mat4
  projection_matrix : Mat4
}

///|
/// One face of a point light's 6-face canonical cube shadow projection.
#derive(Eq, Debug)
pub(all) struct PointFaceProjection {
  face : CubeFace
  face_index : Int
  view_matrix : Mat4
  projection_matrix : Mat4
  winding_flip_required : Bool
}

///|
/// Complete 6-face point light shadow projection in canonical `+X,-X,+Y,-Y,+Z,-Z` order.
#derive(Eq, Debug)
pub(all) struct PointCubeProjection {
  light_stable_id : UInt
  backend : GraphicsBackend
  near_plane : Double
  far_plane : Double
  faces : FixedArray[PointFaceProjection]
}

///|
/// Kind and sub-key of a scheduled shadow depth pass.
/// `DirectionalCascade(cascade_index, expected_cascade_count)` pins the full cascade group size.
#derive(Eq, Debug)
pub(all) enum ShadowPassKind {
  DirectionalCascade(Int, Int)
  SpotPerspective
  PointCubeFace(CubeFace)
}

///|
pub fn ShadowPassKind::sub_index(self : ShadowPassKind) -> Int {
  match self {
    DirectionalCascade(c, _) => c
    SpotPerspective => 0
    PointCubeFace(f) => f.index()
  }
}

///|
/// Single dependency-ordered shadow pass descriptor (`SWB5-024`, `SWB5-028`).
#derive(Eq, Debug)
pub(all) struct ShadowPassDescriptor {
  pass_index : Int
  light_stable_id : UInt
  kind : ShadowPassKind
  owner_generation : Int
  target_layer : Int
  map_resolution : Int
  depth_format : ShadowDepthFormat
  near_plane : Double
  far_plane : Double
  view_matrix : Mat4
  projection_matrix : Mat4
  pose_sample_num : Int
  pose_sample_den : Int
  caster_ids : Array[UInt]
  masked_caster_count : Int
  skinned_caster_count : Int
  depends_on_skin_stage : Bool
}

///|
/// Consumer dependency edge tying a shading pass to every shadow slice it reads.
#derive(Eq, Debug)
pub(all) struct ShadowConsumerEdge {
  consumer_pass_name : String
  consumer_order_index : Int
  read_layers : Array[Int]
  depends_on_pass_indices : Array[Int]
}

///|
/// Complete validated shadow pass plan (`SWB5-027`, `SWB5-028`).
#derive(Eq, Debug)
pub(all) struct ShadowPlan {
  active_generation : Int
  backend : GraphicsBackend
  depth_format : ShadowDepthFormat
  map_resolution : Int
  shadow_array_texture_unit : Int
  total_layers : Int
  estimated_shadow_bytes : Int
  pose_sample_num : Int
  pose_sample_den : Int
  passes : Array[ShadowPassDescriptor]
  consumers : Array[ShadowConsumerEdge]
  retained_lighting_mode : String
}

///|
/// Typed capability refusal emitted before GPU allocation (`SWB5-027`).
#derive(Eq, Debug)
pub(all) struct ShadowCapabilityRefusal {
  reason_code : String
  detail : String
  requested_layers : Int
  max_layers : Int
  requested_resolution : Int
  max_resolution : Int
  requested_bytes : Int
  max_bytes : Int
  retained_lighting_mode : String
}

///|
/// Typed errors returned by light validation, packing, CSM fitting, and projections.
#derive(Eq, Debug)
pub(all) enum LightingError {
  NonFiniteInput(String)
  InvalidRange(String)
  InvalidConeAngles(String)
  ZeroLengthVector(String)
  DuplicateStableId(UInt)
  InvalidBudgetProfile(String)
  InvalidRecordLength(Int)
  InvalidPoseSample(String)
  InvalidCascadeProfile(String)
  MaskLengthMismatch(Int, Int)
  ByteBudgetExceeded(Int, Int, Int)
  SliceOwnershipViolation(Int, Int)
}

///|
/// Typed graph/order errors returned by `validate_shadow_plan` (`SWB5-027`, `SWB5-028`).
#derive(Eq, Debug)
pub(all) enum ShadowPlanError {
  DuplicateLayerWrite(Int)
  LayerOutOfBounds(Int, Int)
  NonCanonicalPassOrder(Int)
  ReadBeforeWrite(String, Int)
  IncompleteLightSlices(UInt, Int, Int)
  WrongPointFaceOrder(UInt, Int, Int)
  EmptyShadowArrayWithConsumer(String)
  SliceOwnershipOrOverlapViolation(Int, Int)
  StaleGeneration(Int, Int)
}
