///|
/// Jenevelle v5 Render Integration Interface Package (`N10-A`, Wave 1).
/// Defines the checked v5 frame-input 8-tuple
/// `(tree, scene_revision, artifact_sha256, clip, rational_sample, scene_ticket, renderer_generation, profile_sha256)`,
/// worker reply identity verification, canonical v5 pass order, hardware WebGPU
/// qualification classification, non-upgradable L0-L3 evidence tier lattice,
/// and exact 10-value verification verdict vocabulary.

///|
pub const V5_ABI_VERSION : Int = 5

///|
pub const V5_ABI_VERSION_STRING : String = "selune.web.v5/5"

///|
pub const V5_LOADER_BROTLI_CAP_BYTES : Int = 16384

///|
pub const V5_LOADER_MAX_EAGER_DELTA_BYTES : Int = 147

///|
pub const V5_MAX_FRAGMENT_TEXTURE_UNITS : Int = 16

///|
pub const V5_MAX_FRAGMENT_SAMPLERS : Int = 16

///|
#derive(Eq, Debug)
pub(all) enum V5Flavor {
  AppFast
  AppBaseline
}

///|
pub fn V5Flavor::label(self : V5Flavor) -> String {
  match self {
    AppFast => "app_fast"
    AppBaseline => "app_baseline"
  }
}

///|
pub fn V5Flavor::parse(raw : String) -> V5Flavor? {
  match raw {
    "app_fast" => Some(AppFast)
    "app_baseline" => Some(AppBaseline)
    _ => None
  }
}

///|
#derive(Eq, Debug)
pub(all) enum EvidenceTier {
  L0
  L1
  L2
  L3
}

///|
pub fn EvidenceTier::label(self : EvidenceTier) -> String {
  match self {
    L0 => "L0"
    L1 => "L1"
    L2 => "L2"
    L3 => "L3"
  }
}

///|
pub fn EvidenceTier::rank(self : EvidenceTier) -> Int {
  match self {
    L0 => 0
    L1 => 1
    L2 => 2
    L3 => 3
  }
}

///|
pub fn EvidenceTier::parse(raw : String) -> EvidenceTier? {
  match raw {
    "L0" => Some(L0)
    "L1" => Some(L1)
    "L2" => Some(L2)
    "L3" => Some(L3)
    _ => None
  }
}

///|
/// Enforces the non-upgradable Silverfire L0-L3 evidence lattice:
/// a claimed tier may never exceed the observed tier.
pub fn can_claim_evidence_tier(
  observed : EvidenceTier,
  claimed : EvidenceTier,
) -> Bool {
  claimed.rank() <= observed.rank()
}

///|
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
pub fn EvidenceVerdict::label(self : EvidenceVerdict) -> String {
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
pub fn EvidenceVerdict::parse(raw : String) -> EvidenceVerdict? {
  match raw {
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
pub fn EvidenceVerdict::is_inconclusive(self : EvidenceVerdict) -> Bool {
  match self {
    Timeout | Unknown | Unsupported | Cancelled | ToolError => true
    _ => false
  }
}

///|
pub fn EvidenceVerdict::is_failure(self : EvidenceVerdict) -> Bool {
  match self {
    Failed | Disproved | Counterexample | ToolError => true
    _ => false
  }
}

///|
pub fn EvidenceVerdict::is_positive_terminal(self : EvidenceVerdict) -> Bool {
  match self {
    Proved | Passed => true
    _ => false
  }
}

///|
pub fn all_evidence_verdicts() -> Array[EvidenceVerdict] {
  [
    Proved,
    Passed,
    Failed,
    Disproved,
    Counterexample,
    Timeout,
    Unknown,
    Unsupported,
    Cancelled,
    ToolError,
  ]
}

///|
#derive(Eq, Debug)
pub(all) enum BackendExecutionClass {
  HardwareWebGPU
  SoftwareWebGPU
  WebGL2Fallback
  StaticCheckpoint
  Unknown
  Unsupported
}

///|
pub fn BackendExecutionClass::label(self : BackendExecutionClass) -> String {
  match self {
    HardwareWebGPU => "hardware_webgpu"
    SoftwareWebGPU => "software_webgpu"
    WebGL2Fallback => "webgl2_fallback"
    StaticCheckpoint => "static_checkpoint"
    Unknown => "unknown"
    Unsupported => "unsupported"
  }
}

///|
#derive(Eq, Debug)
pub(all) struct HardwareAdapterObservation {
  adapter_present : Bool
  is_fallback_adapter : Bool?
  vendor : String
  architecture : String
  device : String
  description : String
  native_submit_verified : Bool
  host_graphics_corroborated : Bool
  known_software_renderer : Bool
  webgl2_live : Bool
  static_checkpoint_rendered : Bool
}

///|
/// Implements the exact four-condition `hardware_webgpu` qualification rule from
/// `design.md` ("Browser startup and qualifications"):
/// 1. Non-null adapter with observed `isFallbackAdapter == false`.
/// 2. Nonempty `adapter.info.vendor` and `adapter.info.architecture`
///    (empty `device`/`description` strings are preserved verbatim and allowed).
/// 3. Real `GPUDevice` with verified native WGSL submit and readback.
/// 4. Trusted host/provider graphics corroboration tied to the same execution.
/// Known software rendering always classifies as `software_webgpu` even when
/// `isFallbackAdapter` reports `false`.
pub fn classify_backend_execution(
  obs : HardwareAdapterObservation,
) -> BackendExecutionClass {
  if obs.adapter_present {
    if obs.known_software_renderer {
      return SoftwareWebGPU
    }
    match obs.is_fallback_adapter {
      None => return Unknown
      Some(true) => return SoftwareWebGPU
      Some(false) => {
        if obs.vendor.length() > 0 &&
          obs.architecture.length() > 0 &&
          obs.native_submit_verified &&
          obs.host_graphics_corroborated {
          return HardwareWebGPU
        }
        if obs.webgl2_live {
          return WebGL2Fallback
        }
        return Unknown
      }
    }
  }
  if obs.webgl2_live {
    return WebGL2Fallback
  }
  if obs.static_checkpoint_rendered {
    return StaticCheckpoint
  }
  Unsupported
}

///|
#derive(Eq, Debug)
pub(all) struct RationalSample {
  num : Int
  den : Int
}

///|
pub fn RationalSample::is_valid(self : RationalSample) -> Bool {
  self.num >= 0 && self.den > 0
}

///|
/// Exact v5 checked frame-input 8-tuple from `openspec/changes/jenevelle-v5/design.md`.
#derive(Eq, Debug)
pub(all) struct FrameInput {
  tree : String
  scene_revision : String
  artifact_sha256 : String
  clip : String
  rational_sample : RationalSample
  scene_ticket : Int
  renderer_generation : Int
  profile_sha256 : String
}

///|
#derive(Eq, Debug)
pub(all) struct ValidatedBufferDescriptor {
  buffer_id : String
  byte_offset : Int
  byte_length : Int
  align : Int
  generation : Int
}

///|
#derive(Eq, Debug)
pub(all) struct WorkerReplyIdentity {
  frame : FrameInput
  buffers : Array[ValidatedBufferDescriptor]
}

///|
#derive(Eq, Debug)
pub(all) enum FrameValidationError {
  InvalidTree(String)
  InvalidSceneRevisionDigest(String)
  InvalidArtifactDigest(String)
  EmptyClip
  InvalidRationalSample(num~ : Int, den~ : Int)
  NegativeSceneTicket(Int)
  NegativeRendererGeneration(Int)
  InvalidProfileDigest(String)
  StaleSceneTicket(expected~ : Int, actual~ : Int)
  StaleRendererGeneration(expected~ : Int, actual~ : Int)
  FieldMismatch(field~ : String)
  InvalidBufferDescriptor(buffer_id~ : String, reason~ : String)
}

///|
fn is_lower_hex_string(s : String, exact_len : Int) -> Bool {
  if s.length() != exact_len {
    return false
  }
  for i = 0; i < s.length(); i = i + 1 {
    let cu = s.code_unit_at(i).to_int()
    let is_digit = cu >= 0x30 && cu <= 0x39
    let is_hex = cu >= 0x61 && cu <= 0x66
    if !is_digit && !is_hex {
      return false
    }
  }
  true
}

///|
pub fn is_valid_sha256_hex(s : String) -> Bool {
  is_lower_hex_string(s, 64)
}

///|
pub fn is_valid_git_tree_hex(s : String) -> Bool {
  is_lower_hex_string(s, 40) || is_lower_hex_string(s, 64)
}

///|
fn is_power_of_two(n : Int) -> Bool {
  n > 0 && (n & (n - 1)) == 0
}

///|
pub fn validate_frame_input(
  frame : FrameInput,
) -> Result[FrameInput, FrameValidationError] {
  if !is_valid_git_tree_hex(frame.tree) {
    return Err(InvalidTree(frame.tree))
  }
  if !is_valid_sha256_hex(frame.scene_revision) {
    return Err(InvalidSceneRevisionDigest(frame.scene_revision))
  }
  if !is_valid_sha256_hex(frame.artifact_sha256) {
    return Err(InvalidArtifactDigest(frame.artifact_sha256))
  }
  if frame.clip.length() == 0 {
    return Err(EmptyClip)
  }
  if !frame.rational_sample.is_valid() {
    return Err(
      InvalidRationalSample(
        num=frame.rational_sample.num,
        den=frame.rational_sample.den,
      ),
    )
  }
  if frame.scene_ticket < 0 {
    return Err(NegativeSceneTicket(frame.scene_ticket))
  }
  if frame.renderer_generation < 0 {
    return Err(NegativeRendererGeneration(frame.renderer_generation))
  }
  if !is_valid_sha256_hex(frame.profile_sha256) {
    return Err(InvalidProfileDigest(frame.profile_sha256))
  }
  Ok(frame)
}

///|
/// Verifies every component of the 8-tuple frame identity and every attached
/// buffer descriptor before installing bindings or presenting a frame.
pub fn verify_worker_reply(
  expected : FrameInput,
  reply : WorkerReplyIdentity,
) -> Result[Unit, FrameValidationError] {
  match validate_frame_input(expected) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match validate_frame_input(reply.frame) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if reply.frame.scene_ticket != expected.scene_ticket {
    return Err(
      StaleSceneTicket(
        expected=expected.scene_ticket,
        actual=reply.frame.scene_ticket,
      ),
    )
  }
  if reply.frame.renderer_generation != expected.renderer_generation {
    return Err(
      StaleRendererGeneration(
        expected=expected.renderer_generation,
        actual=reply.frame.renderer_generation,
      ),
    )
  }
  if reply.frame.tree != expected.tree {
    return Err(FieldMismatch(field="tree"))
  }
  if reply.frame.scene_revision != expected.scene_revision {
    return Err(FieldMismatch(field="scene_revision"))
  }
  if reply.frame.artifact_sha256 != expected.artifact_sha256 {
    return Err(FieldMismatch(field="artifact_sha256"))
  }
  if reply.frame.clip != expected.clip {
    return Err(FieldMismatch(field="clip"))
  }
  if reply.frame.rational_sample != expected.rational_sample {
    return Err(FieldMismatch(field="rational_sample"))
  }
  if reply.frame.profile_sha256 != expected.profile_sha256 {
    return Err(FieldMismatch(field="profile_sha256"))
  }
  for i = 0; i < reply.buffers.length(); i = i + 1 {
    let buf = reply.buffers[i]
    if buf.buffer_id.length() == 0 {
      return Err(
        InvalidBufferDescriptor(buffer_id="", reason="empty_buffer_id"),
      )
    }
    if buf.generation != expected.renderer_generation {
      return Err(
        InvalidBufferDescriptor(
          buffer_id=buf.buffer_id,
          reason="buffer_generation_mismatch",
        ),
      )
    }
    if buf.byte_offset < 0 || buf.byte_length <= 0 {
      return Err(
        InvalidBufferDescriptor(
          buffer_id=buf.buffer_id,
          reason="invalid_offset_or_length",
        ),
      )
    }
    if !is_power_of_two(buf.align) || buf.byte_offset % buf.align != 0 {
      return Err(
        InvalidBufferDescriptor(
          buffer_id=buf.buffer_id,
          reason="misaligned_offset",
        ),
      )
    }
  }
  Ok(())
}

///|
#derive(Eq, Debug)
pub(all) enum PassOrderStage {
  SkinStage
  ShadowDepth
  SsaoReplay
  OpaqueMaskedMsaa
  OpaqueSnapshotResolve
  TransmissiveTransparentMsaa
  FinalColorResolve
  Bloom
  ToneMapping
  SdrAntiAliasing
  SrgbPresent
}

///|
pub fn PassOrderStage::order(self : PassOrderStage) -> Int {
  match self {
    SkinStage => 0
    ShadowDepth => 1
    SsaoReplay => 2
    OpaqueMaskedMsaa => 3
    OpaqueSnapshotResolve => 4
    TransmissiveTransparentMsaa => 5
    FinalColorResolve => 6
    Bloom => 7
    ToneMapping => 8
    SdrAntiAliasing => 9
    SrgbPresent => 10
  }
}

///|
pub fn PassOrderStage::label(self : PassOrderStage) -> String {
  match self {
    SkinStage => "skin_stage"
    ShadowDepth => "shadow_depth"
    SsaoReplay => "ssao_replay"
    OpaqueMaskedMsaa => "opaque_masked_msaa"
    OpaqueSnapshotResolve => "opaque_snapshot_resolve"
    TransmissiveTransparentMsaa => "transmissive_transparent_msaa"
    FinalColorResolve => "final_color_resolve"
    Bloom => "bloom"
    ToneMapping => "tone_mapping"
    SdrAntiAliasing => "sdr_anti_aliasing"
    SrgbPresent => "srgb_present"
  }
}

///|
/// Validates canonical v5 linear HDR + post pass order (`design.md` line 108):
/// strictly monotonic pass stages, requiring `OpaqueMaskedMsaa`,
/// `FinalColorResolve`, `ToneMapping`, and `SrgbPresent` with `FinalColorResolve`
/// strictly preceding any post stage.
pub fn validate_pass_order(
  stages : Array[PassOrderStage],
) -> Result[Unit, String] {
  if stages.length() == 0 {
    return Err("empty_pass_schedule")
  }
  let mut prev = -1
  let mut saw_opaque = false
  let mut saw_final_resolve = false
  let mut saw_tonemap = false
  let mut saw_present = false
  for i = 0; i < stages.length(); i = i + 1 {
    let cur = stages[i].order()
    if cur <= prev {
      return Err("non_monotonic_pass_order:" + stages[i].label())
    }
    prev = cur
    match stages[i] {
      OpaqueMaskedMsaa => saw_opaque = true
      FinalColorResolve => saw_final_resolve = true
      Bloom =>
        if !saw_final_resolve {
          return Err("post_pass_before_final_resolve:bloom")
        }
      ToneMapping => {
        if !saw_final_resolve {
          return Err("post_pass_before_final_resolve:tone_mapping")
        }
        saw_tonemap = true
      }
      SrgbPresent => {
        if !saw_tonemap {
          return Err("present_before_tone_mapping")
        }
        saw_present = true
      }
      _ => ()
    }
  }
  if !saw_opaque || !saw_final_resolve || !saw_tonemap || !saw_present {
    return Err("missing_required_render_pass")
  }
  Ok(())
}
