///|
/// Frozen Wave 1 hardware qualification, device generation, recovery snapshot,
/// and native run provenance contract for `hoskinson/jenevelle/v5_webgpu_hw`
/// (`SWB5-081..088`, `SWB5-104`, `SPEC-R1-C01`).

///|
pub const V5_WEBGPU_HW_SCHEMA_VERSION : String = "jenevelle-v5-hardware-qualification/1"

///|
/// Exact 10-value verification verdict vocabulary (non-upgradable L0-L3 lattice).
#derive(Eq, Debug)
pub(all) enum EvidenceVerdict {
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
pub fn EvidenceVerdict::to_wire_string(self : EvidenceVerdict) -> String {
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
pub fn EvidenceVerdict::from_wire_string(s : String) -> EvidenceVerdict? {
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
/// True strictly for `Proved` or `Passed`. Never upgrades `Timeout`,
/// `Unknown`, `Unsupported`, `Cancelled`, or `ToolError`.
pub fn EvidenceVerdict::is_positive_pass(self : EvidenceVerdict) -> Bool {
  match self {
    Proved | Passed => true
    _ => false
  }
}

///|
/// Observed hardware evidence classification (`SWB5-081`, `SWB5-088`, `SWB5-104`).
#derive(Eq, Debug)
pub(all) enum HardwareEvidenceClass {
  HardwareWebGpu
  SoftwareWebGpu
  WebGl2Fallback
  InconclusiveUnknown
  Unsupported
}

///|
pub fn HardwareEvidenceClass::to_wire_string(
  self : HardwareEvidenceClass,
) -> String {
  match self {
    HardwareWebGpu => "hardware_webgpu"
    SoftwareWebGpu => "software_webgpu"
    WebGl2Fallback => "webgl2_fallback"
    InconclusiveUnknown => "unknown"
    Unsupported => "unsupported"
  }
}

///|
pub fn HardwareEvidenceClass::from_wire_string(
  s : String,
) -> HardwareEvidenceClass? {
  match s {
    "hardware_webgpu" => Some(HardwareWebGpu)
    "software_webgpu" => Some(SoftwareWebGpu)
    "webgl2_fallback" => Some(WebGl2Fallback)
    "unknown" => Some(InconclusiveUnknown)
    "unsupported" => Some(Unsupported)
    _ => None
  }
}

///|
/// True strictly for `HardwareWebGpu`.
pub fn HardwareEvidenceClass::is_qualified_hardware(
  self : HardwareEvidenceClass,
) -> Bool {
  match self {
    HardwareWebGpu => true
    _ => false
  }
}

///|
/// Maps an observed `HardwareEvidenceClass` to its non-upgradable native
/// hardware gate verdict (`SWB5-088`): only executed and corroborated
/// `HardwareWebGpu` yields `Passed`; software WebGPU, WebGL2 fallback, and
/// incomplete runs stay `Unknown`; explicit unavailability stays `Unsupported`.
pub fn HardwareEvidenceClass::native_hardware_verdict(
  self : HardwareEvidenceClass,
) -> EvidenceVerdict {
  match self {
    HardwareWebGpu => Passed
    SoftwareWebGpu | WebGl2Fallback | InconclusiveUnknown => Unknown
    Unsupported => Unsupported
  }
}

///|
/// Verbatim browser `navigator.gpu` / `GPUAdapter` / `GPUAdapterInfo` observation.
///
/// Per `SPEC-R1-C01` and `SWB5-081` / `SWB5-087`:
/// - `vendor`, `architecture`, `device`, and `description` MUST be stored verbatim.
/// - Empty `device` and `description` strings are valid browser observations
///   (e.g. Chromium 158 NVIDIA Blackwell and Apple Metal-3 shapes) and have zero
///   negative effect on hardware qualification.
/// - `is_fallback_adapter == None` represents a missing fallback observation and
///   is treated as missing evidence.
#derive(Eq, Debug)
pub(all) struct AdapterObservation {
  has_gpu_api : Bool
  adapter_present : Bool
  is_fallback_adapter : Bool?
  vendor : String
  architecture : String
  device : String
  description : String
}

///|
pub fn AdapterObservation::new(
  has_gpu_api : Bool,
  adapter_present : Bool,
  is_fallback_adapter : Bool?,
  vendor : String,
  architecture : String,
  device : String,
  description : String,
) -> AdapterObservation {
  {
    has_gpu_api,
    adapter_present,
    is_fallback_adapter,
    vendor,
    architecture,
    device,
    description,
  }
}

///|
/// Pinned observed Chromium 158 NVIDIA Blackwell adapter shape (`SPEC-R1-C01`:
/// empty `device` and `description` preserved verbatim).
pub fn AdapterObservation::nvidia_blackwell_chromium158() -> AdapterObservation {
  {
    has_gpu_api: true,
    adapter_present: true,
    is_fallback_adapter: Some(false),
    vendor: "nvidia",
    architecture: "blackwell",
    device: "",
    description: "",
  }
}

///|
/// Pinned observed Chromium 158 macOS Apple Metal-3 adapter shape (`SPEC-R1-C01`:
/// empty `device` and `description` preserved verbatim).
pub fn AdapterObservation::apple_metal3_chromium158() -> AdapterObservation {
  {
    has_gpu_api: true,
    adapter_present: true,
    is_fallback_adapter: Some(false),
    vendor: "apple",
    architecture: "metal-3",
    device: "",
    description: "",
  }
}

///|
pub fn AdapterObservation::unavailable(
  has_gpu_api? : Bool = false,
) -> AdapterObservation {
  {
    has_gpu_api,
    adapter_present: false,
    is_fallback_adapter: None,
    vendor: "",
    architecture: "",
    device: "",
    description: "",
  }
}

///|
/// Provenance source for `HostGraphicsRecord`.
/// Only `NativeHostProbe` and `CloudProviderGraphicsRecord` corroborate hardware;
/// `RequestedCapabilityOnly` (copied from requested options) and `Unverified`
/// MUST NOT qualify hardware (`SWB5-081`, `SWB5-104`).
#derive(Eq, Debug)
pub(all) enum GraphicsCorroborationSource {
  NativeHostProbe
  CloudProviderGraphicsRecord
  RequestedCapabilityOnly
  Unverified
}

///|
pub fn GraphicsCorroborationSource::to_wire_string(
  self : GraphicsCorroborationSource,
) -> String {
  match self {
    NativeHostProbe => "native_host_probe"
    CloudProviderGraphicsRecord => "cloud_provider_graphics_record"
    RequestedCapabilityOnly => "requested_capability_only"
    Unverified => "unverified"
  }
}

///|
pub fn GraphicsCorroborationSource::is_trusted_corroboration(
  self : GraphicsCorroborationSource,
) -> Bool {
  match self {
    NativeHostProbe | CloudProviderGraphicsRecord => true
    RequestedCapabilityOnly | Unverified => false
  }
}

///|
/// Separate trusted host or provider graphics record tied to the same execution
/// establishing GPU model, driver, and graphics backend (`SWB5-081`, `SWB5-087`,
/// `SWB5-104`). Never copied into `AdapterObservation` browser fields.
#derive(Eq, Debug)
pub(all) struct HostGraphicsRecord {
  source : GraphicsCorroborationSource
  execution_id : String
  gpu_model : String
  driver : String
  graphics_backend : String
}

///|
pub fn HostGraphicsRecord::new(
  source : GraphicsCorroborationSource,
  execution_id : String,
  gpu_model : String,
  driver : String,
  graphics_backend : String,
) -> HostGraphicsRecord {
  { source, execution_id, gpu_model, driver, graphics_backend }
}

///|
/// Observed real `GPUDevice` native WGSL execution and readback counters
/// (`SWB5-081`, `SWB5-082`).
#derive(Eq, Debug)
pub(all) struct NativeWgslExecutionEvidence {
  real_gpu_device : Bool
  wgsl_submissions_succeeded : Int
  readbacks_succeeded : Int
  pbr_pass_verified : Bool
  shadow_pass_verified : Bool
  post_pass_verified : Bool
}

///|
pub fn NativeWgslExecutionEvidence::none() -> NativeWgslExecutionEvidence {
  {
    real_gpu_device: false,
    wgsl_submissions_succeeded: 0,
    readbacks_succeeded: 0,
    pbr_pass_verified: false,
    shadow_pass_verified: false,
    post_pass_verified: false,
  }
}

///|
pub fn NativeWgslExecutionEvidence::shaded_complete(
  submissions? : Int = 3,
  readbacks? : Int = 3,
) -> NativeWgslExecutionEvidence {
  {
    real_gpu_device: true,
    wgsl_submissions_succeeded: submissions,
    readbacks_succeeded: readbacks,
    pbr_pass_verified: true,
    shadow_pass_verified: true,
    post_pass_verified: true,
  }
}

///|
/// Observed live WebGL2 execution evidence (`SWB5-081`, `SWB5-085`, `SWB5-104`).
#derive(Eq, Debug)
pub(all) struct WebGl2Observation {
  context_acquired : Bool
  live_pixels_verified : Bool
  renderer_string : String
}

///|
pub fn WebGl2Observation::none() -> WebGl2Observation {
  { context_acquired: false, live_pixels_verified: false, renderer_string: "" }
}

///|
pub fn WebGl2Observation::live(
  renderer_string? : String = "ANGLE (WebGL2)",
) -> WebGl2Observation {
  { context_acquired: true, live_pixels_verified: true, renderer_string }
}

///|
/// Requested rendering mode recorded independently of observed outcome.
#derive(Eq, Debug)
pub(all) enum RequestedRenderMode {
  HardwareWebGpuMode
  PreferredWebGpuMode
  ForcedWebGl2Mode
}

///|
pub fn RequestedRenderMode::to_wire_string(
  self : RequestedRenderMode,
) -> String {
  match self {
    HardwareWebGpuMode => "hardware_webgpu"
    PreferredWebGpuMode => "preferred_webgpu"
    ForcedWebGl2Mode => "forced_webgl2"
  }
}

///|
/// Complete input bundle for hardware evidence classification (`SWB5-081`, `SWB5-104`).
#derive(Eq, Debug)
pub(all) struct QualificationInput {
  execution_id : String
  requested_mode : RequestedRenderMode
  adapter : AdapterObservation
  wgsl_execution : NativeWgslExecutionEvidence
  webgl2 : WebGl2Observation
  host_graphics : HostGraphicsRecord?
  webgpu_explicitly_unsupported : Bool
}

///|
/// Typed reason explaining a qualification outcome or refusal.
#derive(Eq, Debug)
pub(all) enum QualificationReason {
  QualifiedHardwareWebGpu
  SoftwareRendererObserved(String)
  FallbackAdapterFlagSet
  LiveWebGl2FallbackObserved
  WebGpuApiOrAdapterUnavailable
  MissingFallbackObservation
  EmptyAdapterVendor
  EmptyAdapterArchitecture
  MissingRealGpuDevice
  NoNativeWgslSubmissions
  NoNativeReadbacks
  MissingShadedPipelinePass(String)
  MissingHostGraphicsRecord
  UncorroboratedGraphicsSource
  ExecutionIdentityMismatch
  IncompleteHostGraphicsRecord(String)
  ForcedWebGl2MissingLivePixels
}

///|
/// Pure classification outcome preserving the observed 4 browser `adapter.info`
/// fields verbatim alongside the derived evidence class and hardware verdict.
#derive(Eq, Debug)
pub(all) struct QualificationResult {
  evidence_class : HardwareEvidenceClass
  hardware_verdict : EvidenceVerdict
  primary_reason : QualificationReason
  failed_conditions : Array[QualificationReason]
  observed_adapter : AdapterObservation
  corroborated_graphics : HostGraphicsRecord?
}

///|
/// GPU resource category bound to a `DeviceGenerationHandle` (`SWB5-084`).
#derive(Eq, Debug)
pub(all) enum GpuResourceKind {
  Buffer
  Texture
  BindGroup
  RenderPipeline
  ComputePipeline
  Sampler
  CommandBuffer
  QueuedCallback
}

///|
/// Generation-tagged GPU resource or queued callback handle (`SWB5-084`).
/// Wave 2 (`N07-B`) binds `generation` checks directly to `v5_proofs::generation_equal`.
#derive(Eq, Debug)
pub(all) struct DeviceGenerationHandle {
  generation : Int
  resource_id : Int
  kind : GpuResourceKind
  canvas_id : Int
  retired : Bool
}

///|
pub fn DeviceGenerationHandle::new(
  generation : Int,
  resource_id : Int,
  kind : GpuResourceKind,
  canvas_id : Int,
) -> DeviceGenerationHandle {
  { generation, resource_id, kind, canvas_id, retired: false }
}

///|
pub fn DeviceGenerationHandle::retire(
  self : DeviceGenerationHandle,
) -> DeviceGenerationHandle {
  { ..self, retired: true }
}

///|
/// Exact reduced rational timestamp (`denominator > 0`, `gcd(|numerator|, denominator) == 1`)
/// for deterministic cross-target snapshot preservation (`SWB5-083`).
#derive(Eq, Debug)
pub(all) struct RationalTime {
  numerator : Int
  denominator : Int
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
/// Construct a canonical reduced `RationalTime`, rejecting non-positive denominators.
pub fn RationalTime::canonical(
  numerator : Int,
  denominator : Int,
) -> Result[RationalTime, String] {
  if denominator <= 0 {
    return Err("rational time denominator must be positive")
  }
  if numerator == 0 {
    return Ok({ numerator: 0, denominator: 1 })
  }
  let n64 = numerator.to_int64()
  let d64 = denominator.to_int64()
  let g = gcd_i64(n64, d64)
  Ok({ numerator: (n64 / g).to_int(), denominator: (d64 / g).to_int() })
}

///|
/// Exact integer-scaled camera bookmark preserved across device loss recovery.
#derive(Eq, Debug)
pub(all) struct CameraBookmark {
  name : String
  yaw_deg : Int
  pitch_deg : Int
  distance_cm : Int
}

///|
/// Active runtime snapshot preserved verbatim across real WebGPU device loss
/// and fallback recovery (`SWB5-083`): scene, clip, rational time, bone,
/// camera, and focus.
#derive(Eq, Debug)
pub(all) struct RecoverySnapshot {
  scene_id : String
  scene_revision : Int
  clip_id : String
  rational_time : RationalTime
  frame_index : Int
  selected_bone : String
  camera : CameraBookmark
  focus_element_id : String
}

///|
pub fn RecoverySnapshot::pinned_asymmetric_rig() -> RecoverySnapshot {
  {
    scene_id: "asymmetric_rig_v5",
    scene_revision: 1,
    clip_id: "walk_cycle_01",
    rational_time: { numerator: 1, denominator: 2 },
    frame_index: 12,
    selected_bone: "spine_upper",
    camera: {
      name: "MainShotCam (50mm)",
      yaw_deg: 31,
      pitch_deg: 16,
      distance_cm: 420,
    },
    focus_element_id: "timeline-scrubber",
  }
}

///|
/// Source of a device-loss signal (`SWB5-083`). Only real `device.destroy()` /
/// `device.lost` observations pass native recovery; synthetic events remain
/// independent controls.
#derive(Eq, Debug)
pub(all) enum DeviceLossSource {
  NativeDeviceDestroyed
  NativeDeviceLostUnknown
  SyntheticControlEvent
}

///|
pub fn DeviceLossSource::is_native_device_loss(
  self : DeviceLossSource,
) -> Bool {
  match self {
    NativeDeviceDestroyed | NativeDeviceLostUnknown => true
    SyntheticControlEvent => false
  }
}

///|
/// Fallback destination selected after native loss or post-binding startup
/// failure (`SWB5-083`, `SWB5-085`).
#derive(Eq, Debug)
pub(all) enum RecoveryFallbackTarget {
  WebGl2FreshCanvas
  SemanticStaticCheckpoint
}

///|
/// Canvas context-binding transition record (`SWB5-083`, `SWB5-085`).
#derive(Eq, Debug)
pub(all) struct CanvasReplacementRecord {
  old_canvas_id : Int
  old_context_unconfigured : Bool
  new_canvas_id : Int
  target : RecoveryFallbackTarget
}

///|
/// Launch configuration for an isolated Windows Brave hardware run (`SWB5-086`).
#derive(Eq, Debug)
pub(all) struct DisposableBrowserProfileConfig {
  browser_executable : String
  user_data_dir : String
  is_disposable_temp_dir : Bool
  run_id : String
}

///|
/// Typed refusal errors for receipt binding, verbatim field auditing,
/// generation fencing, startup recovery, and profile isolation (`SWB5-083..088`).
#derive(Eq, Debug)
pub(all) enum HardwareContractError {
  NormalizedBrowserFieldDetected(String)
  VerbatimAdapterFieldMismatch(String)
  FallbackFlagMismatch
  EvidenceUpgradeRejected(String)
  StaleDeviceGeneration(Int, Int)
  RetiredHandleSubmitted(Int)
  SyntheticLossRejectedForNativeGate
  WebGpuCanvasReusedForWebGl2(Int)
  OldWebGpuContextNotUnconfigured(Int)
  RecoverySnapshotDrifted(String)
  InvalidRationalTime(String)
  MissingDisposableUserDataDir
  NonDisposableUserDataDir(String)
  PersonalBrowserProfileForbidden(String)
  MissingBrowserExecutable
  ReceiptTreeMismatch(String, String)
  ReceiptDigestMissing(String)
  DeviceNotLive
  InvalidCanvasId(Int)
  WrongActiveBackend(String)
  HandleCanvasMismatch(Int, Int)
  BufferSliceOwnershipOrOverlapRejected(Int, Int)
  EmptySubmissionSlices
  BlankShadedReadback(Int, Int)
  ShadedAbiSentinelMismatch(UInt, UInt)
  ShadedAbiLayoutMismatch(String, Int, Int)
  UnqualifiedNativeSubmission(HardwareEvidenceClass)
  CallbackKindRequired
  RecoveryContextDrifted(String)
  InvalidWindowsDisposablePrefix(String)
  RetiredGenerationLeak(Int, Int, Int)
}

///|
/// Active runtime backend state for `NativeGpuLifecycleRuntime` (`SWB5-083`, `SWB5-085`).
#derive(Eq, Debug)
pub(all) enum ActiveRuntimeBackend {
  NativeWebGpu
  WebGl2FallbackBackend
  StaticSemanticCheckpoint
}

///|
pub fn ActiveRuntimeBackend::to_wire_string(
  self : ActiveRuntimeBackend,
) -> String {
  match self {
    NativeWebGpu => "webgpu"
    WebGl2FallbackBackend => "webgl2"
    StaticSemanticCheckpoint => "static-checkpoint"
  }
}

///|
/// Extended UI and asset-generation context preserved alongside `RecoverySnapshot`
/// across real `GPUDevice.destroy()` -> `device.lost` recovery (`SWB5-083`).
#derive(Eq, Debug)
pub(all) struct RecoveryContextState {
  theme_id : String
  focus_ring_visible : Bool
  material_generation : Int
  environment_generation : Int
  reduced_motion_step : Bool
}

///|
pub fn RecoveryContextState::pinned_default() -> RecoveryContextState {
  {
    theme_id: "astral-midnight",
    focus_ring_visible: true,
    material_generation: 1,
    environment_generation: 1,
    reduced_motion_step: false,
  }
}

///|
/// Bounded command/staging buffer slice tagged with its owning
/// `DeviceGenerationHandle` (`SWB5-082`, `SWB5-084`).
#derive(Eq, Debug)
pub(all) struct BufferSliceSubmission {
  handle : DeviceGenerationHandle
  offset_bytes : Int
  length_bytes : Int
  pass_tag : String
}

///|
pub fn BufferSliceSubmission::new(
  handle : DeviceGenerationHandle,
  offset_bytes : Int,
  length_bytes : Int,
  pass_tag : String,
) -> BufferSliceSubmission {
  { handle, offset_bytes, length_bytes, pass_tag }
}

///|
/// Observed pixel and ABI sentinel readback checkpoint for a native WGSL
/// shaded submission (`SWB5-082`).
#derive(Eq, Debug)
pub(all) struct NativeReadbackCheckpoint {
  checkpoint_name : String
  width : Int
  height : Int
  non_background_pixels : Int
  total_pixels : Int
  readback_sha256 : String
  abi_absent_slot_sentinel : UInt
  material_ubo_bytes : Int
  uniform_offset_alignment : Int
}

///|
/// Receipt returned when a native WGSL shaded frame submission passes
/// qualification, generation fencing, disjoint slice ownership, and readback checks.
#derive(Eq, Debug)
pub(all) struct ShadedSubmissionReceipt {
  generation : Int
  canvas_id : Int
  submitted_handle_count : Int
  submitted_slice_count : Int
  queue_submission_index : Int
  checkpoint_name : String
  readback_sha256 : String
  evidence_class : HardwareEvidenceClass
  hardware_verdict : EvidenceVerdict
}

///|
/// Structured transition record for real device loss (`SWB5-083`) or
/// post-binding WebGPU startup recovery (`SWB5-085`).
#derive(Eq, Debug)
pub(all) struct RecoveryTransitionReceipt {
  loss_source : DeviceLossSource
  retired_generation : Int
  new_generation : Int
  retired_resource_count : Int
  live_resources_in_retired_gen : Int
  old_gen_submissions_after_loss : Int
  canvas_transition : CanvasReplacementRecord
  active_backend_after : ActiveRuntimeBackend
  preserved_snapshot : RecoverySnapshot
  preserved_context : RecoveryContextState
  passes_native_loss_gate : Bool
}
