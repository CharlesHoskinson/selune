///|
/// Core Wave 1 frozen schema types for Jenevelle v5 Blender paired shade
/// comparison, lookdev metrics, six-pair reference calibration, SPEC-R2-M01
/// ROI fault coverage, and RC4 round-trip preservation (`SWB5-068..071`).

///|
pub const V5_LOOKDEV_SCHEMA_VERSION : String = "jenevelle-v5-lookdev-schema/1"

///|
pub const PINNED_BLENDER_VERSION : String = "5.3.0"

///|
pub const PINNED_BLENDER_BUILD_HASH : String = "02f0899d78e3"

///|
pub const PINNED_BLENDER_BINARY_SHA256 : String = "baaa36cb5d7a35092388e6d123739b0829012c252b0705bc2debec292e4ebffb"

///|
pub const PINNED_THREEJS_COMMIT : String = "fd2bd09ef84abb6c80d825066d193812aed1e1e4"

///|
pub const PINNED_RC4_RIG_SHA256 : String = "a3878669dc6f2048804109181d93856f770c4f7710c748e217486369bc332f22"

///|
pub const PINNED_RC4_RIG_META_SHA256 : String = "e5da48d1c182de7c9427af045d343fa125581081e16372a128f9bc3fc8645020"

///|
pub const PINNED_RC4_CRITERIA_VERSION : String = "jenevelle-v4-rt-paired-criteria/1"

///|
pub fn is_finite_double(x : Double) -> Bool {
  !x.is_nan() && !x.is_inf()
}

///|
/// Exact 10-value verification verdict vocabulary (non-upgradable L0-L3 lattice).
#derive(Eq, @debug.Debug)
pub(all) enum LookdevVerdict {
  Proved
  Passed
  Failed
  Disproved
  Counterexample
  Timeout
  Unknown
  Unsupported
  Cancelled
  ToolError
}

///|
pub fn LookdevVerdict::to_wire_string(self : LookdevVerdict) -> String {
  match self {
    Proved => "proved"
    Passed => "passed"
    Failed => "failed"
    Disproved => "disproved"
    Counterexample => "counterexample"
    Timeout => "timeout"
    Unknown => "unknown"
    Unsupported => "unsupported"
    Cancelled => "cancelled"
    ToolError => "tool-error"
  }
}

///|
pub fn LookdevVerdict::from_wire_string(s : String) -> LookdevVerdict? {
  match s {
    "proved" => Some(Proved)
    "passed" => Some(Passed)
    "failed" => Some(Failed)
    "disproved" => Some(Disproved)
    "counterexample" => Some(Counterexample)
    "timeout" => Some(Timeout)
    "unknown" => Some(Unknown)
    "unsupported" => Some(Unsupported)
    "cancelled" => Some(Cancelled)
    "tool-error" => Some(ToolError)
    _ => None
  }
}

///|
pub fn LookdevVerdict::is_pass(self : LookdevVerdict) -> Bool {
  match self {
    Proved | Passed => true
    _ => false
  }
}

///|
pub fn LookdevVerdict::is_inconclusive(self : LookdevVerdict) -> Bool {
  match self {
    Timeout | Unknown | Unsupported | Cancelled | ToolError => true
    _ => false
  }
}

///|
/// Non-upgradable Silverfire assurance lattice tiers.
#derive(Eq, @debug.Debug)
pub(all) enum EvidenceTier {
  L0
  L1
  L2
  L3
}

///|
pub fn EvidenceTier::to_wire_string(self : EvidenceTier) -> String {
  match self {
    L0 => "L0"
    L1 => "L1"
    L2 => "L2"
    L3 => "L3"
  }
}

///|
/// Blender 5.3.0 reference render engines kept as strictly distinct profiles.
#derive(Eq, @debug.Debug)
pub(all) enum ReferenceEngine {
  Cycles
  Eevee
}

///|
pub fn ReferenceEngine::to_wire_string(self : ReferenceEngine) -> String {
  match self {
    Cycles => "cycles"
    Eevee => "eevee"
  }
}

///|
/// Browser/runtime render backends calibrated separately per engine profile.
#derive(Eq, @debug.Debug)
pub(all) enum BackendProfileKind {
  WebGpu
  WebGl2
}

///|
pub fn BackendProfileKind::to_wire_string(self : BackendProfileKind) -> String {
  match self {
    WebGpu => "webgpu"
    WebGl2 => "webgl2"
  }
}

///|
/// Five required lookdev acceptance fixtures (`design.md:140-146`).
#derive(Eq, @debug.Debug)
pub(all) enum FixtureKind {
  MacbethChart
  Grayball
  ChromeSphere
  MaterialBall
  AnimatedAsymmetricRig
}

///|
pub fn FixtureKind::to_wire_string(self : FixtureKind) -> String {
  match self {
    MacbethChart => "macbeth_chart"
    Grayball => "grayball"
    ChromeSphere => "chrome_sphere"
    MaterialBall => "material_ball"
    AnimatedAsymmetricRig => "animated_asymmetric_rig"
  }
}

///|
pub fn all_required_fixtures() -> Array[FixtureKind] {
  [MacbethChart, Grayball, ChromeSphere, MaterialBall, AnimatedAsymmetricRig]
}

///|
/// Capture provenance role separating pinned reference captures from candidate
/// captures so candidate outputs can never contaminate calibration envelopes.
#derive(Eq, @debug.Debug)
pub(all) enum CaptureRole {
  ThreeJsClean0
  ThreeJsClean1
  BlenderClean0
  BlenderClean1
  ThreeJsFault(String)
  Candidate
}

///|
pub fn CaptureRole::to_wire_string(self : CaptureRole) -> String {
  match self {
    ThreeJsClean0 => "T0"
    ThreeJsClean1 => "T1"
    BlenderClean0 => "B0"
    BlenderClean1 => "B1"
    ThreeJsFault(fault_id) => "T0_fault:" + fault_id
    Candidate => "candidate"
  }
}

///|
pub fn CaptureRole::is_candidate(self : CaptureRole) -> Bool {
  self == Candidate
}

///|
pub fn CaptureRole::is_clean_reference(self : CaptureRole) -> Bool {
  match self {
    ThreeJsClean0 | ThreeJsClean1 | BlenderClean0 | BlenderClean1 => true
    _ => false
  }
}

///|
/// Color primaries for scene-linear and output presentation.
#derive(Eq, @debug.Debug)
pub(all) enum ColorPrimaries {
  SrgbRec709
  DisplayP3
  Rec2020
}

///|
pub fn ColorPrimaries::to_wire_string(self : ColorPrimaries) -> String {
  match self {
    SrgbRec709 => "srgb_rec709"
    DisplayP3 => "display_p3"
    Rec2020 => "rec2020"
  }
}

///|
/// Output electro-optical transfer encoding.
#derive(Eq, @debug.Debug)
pub(all) enum TransferFunction {
  Linear
  SrgbOetf
  PqSt2084
}

///|
pub fn TransferFunction::to_wire_string(self : TransferFunction) -> String {
  match self {
    Linear => "linear"
    SrgbOetf => "srgb_oetf"
    PqSt2084 => "pq_st2084"
  }
}

///|
/// Pinned Three.js / v5 tone mapping operators (`SWB5-065`).
#derive(Eq, @debug.Debug)
pub(all) enum TonemapperKind {
  AgX
  AcesFilmic
  Neutral
  Reinhard
  NoneLinear
}

///|
pub fn TonemapperKind::to_wire_string(self : TonemapperKind) -> String {
  match self {
    AgX => "AgX"
    AcesFilmic => "ACESFilmic"
    Neutral => "Neutral"
    Reinhard => "Reinhard"
    NoneLinear => "None"
  }
}

///|
/// Explicit radiometric vs perceptual comparison domains (`design.md:148`).
#derive(Eq, @debug.Debug)
pub(all) enum ColorDomain {
  PreTonemapSceneLinearRgb
  PostTonemapDisplaySrgbD65Lab
  PostTonemapDisplayLuminance
}

///|
pub fn ColorDomain::to_wire_string(self : ColorDomain) -> String {
  match self {
    PreTonemapSceneLinearRgb => "pre_tonemap_scene_linear_rgb"
    PostTonemapDisplaySrgbD65Lab => "post_tonemap_display_srgb_d65_lab"
    PostTonemapDisplayLuminance => "post_tonemap_display_luminance"
  }
}

///|
/// Lower-is-better radiometric and perceptual lookdev metrics (`SWB5-069`).
#derive(Eq, @debug.Debug)
pub(all) enum MetricKind {
  MeanLinearRgbErr
  MaxLinearRgbErr
  Ciede2000D65Lab
  OneMinusSsimLuma
  HdrPeakLocationErrPx
  RoiEnergyRelErr
  HighlightWidthRelErr
}

///|
pub fn MetricKind::to_wire_string(self : MetricKind) -> String {
  match self {
    MeanLinearRgbErr => "mean_linear_rgb_err"
    MaxLinearRgbErr => "max_linear_rgb_err"
    Ciede2000D65Lab => "ciede2000_d65_lab"
    OneMinusSsimLuma => "one_minus_ssim_luma"
    HdrPeakLocationErrPx => "hdr_peak_location_err_px"
    RoiEnergyRelErr => "roi_energy_rel_err"
    HighlightWidthRelErr => "highlight_width_rel_err"
  }
}

///|
pub fn MetricKind::expected_domain(self : MetricKind) -> ColorDomain {
  match self {
    MeanLinearRgbErr
    | MaxLinearRgbErr
    | HdrPeakLocationErrPx
    | RoiEnergyRelErr
    | HighlightWidthRelErr => PreTonemapSceneLinearRgb
    Ciede2000D65Lab => PostTonemapDisplaySrgbD65Lab
    OneMinusSsimLuma => PostTonemapDisplayLuminance
  }
}

///|
/// Border policy for local Gaussian SSIM window evaluation.
#derive(Eq, @debug.Debug)
pub(all) enum SsimBorderMode {
  Reflect101
  Valid
  ClampEdge
}

///|
pub fn SsimBorderMode::to_wire_string(self : SsimBorderMode) -> String {
  match self {
    Reflect101 => "reflect_101"
    Valid => "valid"
    ClampEdge => "clamp_edge"
  }
}

///|
/// Frozen local Gaussian SSIM parameters in normalized display luminance.
/// Automatic exposure fitting and geometric registration are strictly forbidden.
#derive(Eq, @debug.Debug)
pub(all) struct SsimKernelProfile {
  window_size : Int
  sigma : Double
  border_mode : SsimBorderMode
  k1 : Double
  k2 : Double
  dynamic_range_l : Double
  luma_r : Double
  luma_g : Double
  luma_b : Double
  auto_exposure_allowed : Bool
  geometric_registration_allowed : Bool
}

///|
pub fn SsimKernelProfile::canonical_default() -> SsimKernelProfile {
  {
    window_size: 11,
    sigma: 1.5,
    border_mode: Reflect101,
    k1: 0.01,
    k2: 0.03,
    dynamic_range_l: 1.0,
    luma_r: 0.2126,
    luma_g: 0.7152,
    luma_b: 0.0722,
    auto_exposure_allowed: false,
    geometric_registration_allowed: false,
  }
}

///|
/// Exact rational animation/capture sample time (`num / den` seconds).
#derive(Eq, @debug.Debug)
pub(all) struct RationalSample {
  num : Int64
  den : Int64
}

///|
fn gcd_i64(a : Int64, b : Int64) -> Int64 {
  let mut x = if a < 0L { -a } else { a }
  let mut y = if b < 0L { -b } else { b }
  while y != 0L {
    let r = x % y
    x = y
    y = r
  }
  if x == 0L {
    1L
  } else {
    x
  }
}

///|
pub fn RationalSample::is_valid(self : RationalSample) -> Bool {
  self.den > 0L && self.num >= 0L
}

///|
pub fn RationalSample::canonicalize(self : RationalSample) -> RationalSample? {
  if !self.is_valid() {
    return None
  }
  if self.num == 0L {
    return Some({ num: 0L, den: 1L })
  }
  let g = gcd_i64(self.num, self.den)
  Some({ num: self.num / g, den: self.den / g })
}

///|
pub fn RationalSample::equals_canonical(
  self : RationalSample,
  other : RationalSample,
) -> Bool {
  match (self.canonicalize(), other.canonicalize()) {
    (Some(a), Some(b)) => a.num == b.num && a.den == b.den
    _ => false
  }
}

///|
pub fn RationalSample::to_wire_string(self : RationalSample) -> String {
  self.num.to_string() + "/" + self.den.to_string()
}

///|
/// Frozen camera transform and projection tuple for capture pairing (`SWB5-068`).
#derive(Eq, @debug.Debug)
pub(all) struct CameraTransform {
  matrix_col_major : Array[Double]
  yfov_deg : Double
  near_m : Double
  far_m : Double
  projection_kind : String
  transform_digest : String
}

///|
/// Pixel dimensions for capture identity matching.
#derive(Eq, @debug.Debug)
pub(all) struct CaptureResolution {
  width : Int
  height : Int
}

///|
pub fn CaptureResolution::is_valid(self : CaptureResolution) -> Bool {
  self.width > 0 && self.height > 0
}

///|
/// Full 14-field capture identity tuple (`design.md:138`, `SWB5-068`).
/// Every field must be valid and equal across compared pairs before scoring.
#derive(Eq, @debug.Debug)
pub(all) struct LookdevCaptureIdentity {
  scene_asset_digest : String
  renderer_profile_digest : String
  fixture_digest : String
  mask_digest : String
  clip_id : String
  rational_sample : RationalSample
  camera_transform : CameraTransform
  resolution : CaptureResolution
  hdr_env_digest : String
  lighting_setup_digest : String
  exposure_ev : Double
  output_primaries : ColorPrimaries
  transfer_function : TransferFunction
  tonemapper : TonemapperKind
}

///|
/// Full capture record keeping scene-linear and display-encoded output digests
/// strictly distinct alongside renderer provenance and capture identity.
#derive(Eq, @debug.Debug)
pub(all) struct LookdevCaptureRecord {
  capture_id : String
  role : CaptureRole
  engine : ReferenceEngine?
  backend : BackendProfileKind?
  renderer_version : String
  renderer_build_hash : String
  identity : LookdevCaptureIdentity
  scene_linear_output_sha256 : String
  display_encoded_output_sha256 : String
}

///|
/// Per-ROI radiometric and perceptual metric observation (`SWB5-069`).
#derive(Eq, @debug.Debug)
pub(all) struct LookdevMetricRecord {
  fixture : FixtureKind
  roi_id : String
  mask_digest : String
  linear_domain : ColorDomain
  display_domain : ColorDomain
  ssim_domain : ColorDomain
  mean_linear_rgb_err : Double
  max_linear_rgb_err : Double
  ciede2000_d65_lab : Double
  one_minus_ssim_luma : Double
  ssim_profile : SsimKernelProfile
  hdr_peak_location_err_px : Double?
  roi_energy_rel_err : Double?
  highlight_width_rel_err : Double?
}

///|
/// Exact six positive reference pairs required to compute `P` (`design.md:150`).
#derive(Eq, @debug.Debug)
pub(all) enum PositivePairKind {
  T0T1
  B0B1
  T0B0
  T0B1
  T1B0
  T1B1
}

///|
pub fn all_six_positive_pairs() -> Array[PositivePairKind] {
  [T0T1, B0B1, T0B0, T0B1, T1B0, T1B1]
}

///|
pub fn PositivePairKind::to_wire_string(self : PositivePairKind) -> String {
  match self {
    T0T1 => "T0/T1"
    B0B1 => "B0/B1"
    T0B0 => "T0/B0"
    T0B1 => "T0/B1"
    T1B0 => "T1/B0"
    T1B1 => "T1/B1"
  }
}

///|
pub fn PositivePairKind::expected_roles(
  self : PositivePairKind,
) -> (CaptureRole, CaptureRole) {
  match self {
    T0T1 => (ThreeJsClean0, ThreeJsClean1)
    B0B1 => (BlenderClean0, BlenderClean1)
    T0B0 => (ThreeJsClean0, BlenderClean0)
    T0B1 => (ThreeJsClean0, BlenderClean1)
    T1B0 => (ThreeJsClean1, BlenderClean0)
    T1B1 => (ThreeJsClean1, BlenderClean1)
  }
}

///|
pub fn PositivePairKind::is_cross_renderer(self : PositivePairKind) -> Bool {
  match self {
    T0B0 | T0B1 | T1B0 | T1B1 => true
    T0T1 | B0B1 => false
  }
}

///|
/// Pinned clean reference quad hashes (`T0`, `T1`, `B0`, `B1`) per engine,
/// backend, fixture, and sample (`design.md:150`, `SWB5-070`).
#derive(Eq, @debug.Debug)
pub(all) struct ReferenceQuadPins {
  engine : ReferenceEngine
  backend : BackendProfileKind
  fixture : FixtureKind
  rational_sample : RationalSample
  seed : Int
  blender_version : String
  blender_build_hash : String
  blender_binary_sha256 : String
  threejs_commit : String
  t0_linear_sha256 : String
  t0_display_sha256 : String
  t1_linear_sha256 : String
  t1_display_sha256 : String
  b0_linear_sha256 : String
  b0_display_sha256 : String
  b1_linear_sha256 : String
  b1_display_sha256 : String
}

///|
/// One positive reference pair score participating in `P = max(6 pairs)`.
#derive(Eq, @debug.Debug)
pub(all) struct PositivePairObservation {
  pair_kind : PositivePairKind
  left_role : CaptureRole
  right_role : CaptureRole
  domain : ColorDomain
  metric : MetricKind
  score : Double
}

///|
/// One pinned single-fault negative control derived from `T0` and compared
/// against both `B0` and `B1` (`design.md:152-160`, `SPEC-R2-M01`).
#derive(Eq, @debug.Debug)
pub(all) struct FaultControlObservation {
  fault_id : String
  fault_magnitude_spec : String
  source_role : CaptureRole
  original_t0_digest : String
  fault_image_digest : String
  fixture : FixtureKind
  roi_id : String
  domain : ColorDomain
  metric : MetricKind
  score_vs_b0 : Double
  score_vs_b1 : Double
}

///|
/// Required ROI and its accepted metrics in the v5 lookdev calibration matrix.
#derive(Eq, @debug.Debug)
pub(all) struct RequiredRoiSpec {
  fixture : FixtureKind
  roi_id : String
  observable_summary : String
  required_metrics : Array[MetricKind]
}

///|
/// Pinned mapping from a required ROI + metric set to a deterministic single
/// fault injected on clean Three.js `T0` (`SPEC-R2-M01`).
#derive(Eq, @debug.Debug)
pub(all) struct RoiFaultMappingEntry {
  fault_id : String
  fixture : FixtureKind
  roi_id : String
  derived_from_role : CaptureRole
  magnitude_spec : String
  injection_point : String
  covered_metrics : Array[MetricKind]
}

///|
/// Sealed reference-derived tolerance envelope for one `(engine, backend,
/// fixture, sample, roi, metric)` cell (`SWB5-070`).
#derive(Eq, @debug.Debug)
pub(all) struct SealedRoiEnvelope {
  profile_id : String
  engine : ReferenceEngine
  backend : BackendProfileKind
  fixture : FixtureKind
  roi_id : String
  mask_digest : String
  rational_sample : RationalSample
  domain : ColorDomain
  metric : MetricKind
  reference_pins : ReferenceQuadPins
  candidate_reference_target : CaptureRole
  positive_p : Double
  negative_n : Double
  threshold : Double?
  separation_margin : Double
  mapped_fault_ids : Array[String]
  verdict : LookdevVerdict
  blocks_qualification : Bool
  reason : String
}

///|
/// Candidate evaluation against `B0` and the sealed reference envelope (`SWB5-069`).
#derive(Eq, @debug.Debug)
pub(all) struct CandidateMetricEvaluation {
  profile_id : String
  engine : ReferenceEngine
  backend : BackendProfileKind
  fixture : FixtureKind
  roi_id : String
  metric : MetricKind
  domain : ColorDomain
  reference_role : CaptureRole
  reference_linear_sha256 : String
  reference_display_sha256 : String
  candidate_linear_sha256 : String
  candidate_display_sha256 : String
  observed_score : Double
  frozen_threshold : Double?
  verdict : LookdevVerdict
  reason : String
}

///|
/// Unchanged RC4 `SWB4-244` asymmetric rig round-trip tolerances carried
/// forward into `SWB5-071`.
#derive(Eq, @debug.Debug)
pub(all) struct Rc4RoundTripCarryForward {
  criteria_version : String
  asymmetric_rig_sha256 : String
  asymmetric_rig_meta_sha256 : String
  rational_samples : Array[RationalSample]
  max_joint_pos_err_m : Double
  max_joint_rot_err_rad : Double
  min_silhouette_iou : Double
  max_silhouette_chamfer_px : Double
  max_bbox_delta_px : Double
  required_negative_controls : Array[String]
}

///|
/// Normalized 8-slot integer identity key bound directly into
/// `hoskinson/jenevelle/v5_proofs::capture_identity_equal` (`WD-SF-008`).
#derive(Eq, @debug.Debug)
pub(all) struct NormalizedCaptureIdentityKey {
  asset_id : Int
  profile_id : Int
  fixture_id : Int
  clip_id : Int
  sample_num : Int
  sample_den : Int
  scene_setup_id : Int
  color_profile_id : Int
}

///|
/// Radiometric scene-linear ROI comparison metrics (`SWB5-069`).
#derive(Eq, @debug.Debug)
pub(all) struct LinearRoiMetrics {
  pixel_count : Int
  mean_linear_rgb_err : Double
  max_linear_rgb_err : Double
  ref_roi_energy : Double
  cand_roi_energy : Double
  roi_energy_rel_err : Double
  hdr_peak_location_err_px : Double
  highlight_width_rel_err : Double
}

///|
/// Perceptual display-encoded ROI comparison metrics (`SWB5-069`).
#derive(Eq, @debug.Debug)
pub(all) struct PerceptualRoiMetrics {
  pixel_count : Int
  ciede2000_d65_lab : Double
  ssim_luma : Double
  one_minus_ssim_luma : Double
  psnr_db : Double
}

///|
/// Per-joint error observation for RC4 `SWB4-244` carry-forward (`SWB5-071`).
#derive(Eq, @debug.Debug)
pub(all) struct Rc4JointObservation {
  name : String
  pos_err_m : Double
  rot_err_rad : Double
}

///|
/// Observed round-trip pose & shading-excluded silhouette sample (`SWB5-071`).
#derive(Eq, @debug.Debug)
pub(all) struct Rc4RoundTripObservation {
  scene_revision : Int
  expected_scene_revision : Int
  clip_id : String
  expected_clip_id : String
  artifact_digest : String
  expected_artifact_digest : String
  rational_sample : RationalSample
  joints : Array[Rc4JointObservation]
  silhouette_iou : Double
  silhouette_chamfer_px : Double
  bbox_delta_px : Double
  shading_excluded : Bool
}

///|
/// Verdict for RC4 asymmetric rig round-trip preservation (`SWB5-071`).
#derive(Eq, @debug.Debug)
pub(all) struct Rc4RoundTripPreservationVerdict {
  criteria_version : String
  rational_sample : RationalSample
  max_joint_pos_err_m : Double
  max_joint_rot_err_rad : Double
  silhouette_iou : Double
  silhouette_chamfer_px : Double
  bbox_delta_px : Double
  verdict : LookdevVerdict
  failure_reasons : Array[String]
}

///|
/// Aggregate seal summary for one engine/backend calibration profile (`SWB5-070`).
#derive(Eq, @debug.Debug)
pub(all) struct CalibratedProfileSummary {
  profile_id : String
  engine : ReferenceEngine
  backend : BackendProfileKind
  total_envelopes : Int
  separating_count : Int
  unknown_count : Int
  verdict : LookdevVerdict
}

///|
/// Typed refusal errors emitted before scoring or calibration sealing.
#derive(Eq, @debug.Debug)
pub(all) enum LookdevError {
  InvalidIdentityField(String, String)
  IdentityMismatch(String, String, String)
  InvalidCaptureRole(String)
  CandidateContamination(String)
  MissingReferencePin(String)
  MissingPositivePair(String)
  DuplicatePositivePair(String)
  MissingFaultControl(String)
  InvalidFaultControl(String)
  UnmappedRoiFault(String)
  DomainMismatch(String)
  MetricMismatch(String)
  InvalidSsimProfile(String)
  NonFiniteScore(String)
  InvalidMetricRecord(String)
}
