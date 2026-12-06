///|
/// Pure MoonBit types for Jenevelle v4 atomic asset publication, hot-reload gating,
/// rollback restoration, failure recovery inspection, and synchronized round-trip
/// review (`SWB4-241`..`SWB4-246`).

///|
pub const V4_ASSETS_NAMESPACE : String = "v4_assets"

///|
pub const V4_ASSETS_IDB_NAME : String = "jenevelle-v4-assets-meta"

///|
pub const V4_ASSETS_META_STORE : String = "active_revision_v4"

///|
pub const V4_ASSETS_HISTORY_STORE : String = "admitted_history_v4"

///|
pub const V4_DEFAULT_REVISION_CEILING : Int = 2147483647

///|
/// Exact 10-value verification evidence vocabulary (non-upgradable).
#derive(Eq, @debug.Debug)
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
/// Only `Proved` and `Passed` are admissible passes; `Timeout`, `Unknown`,
/// `Unsupported`, `Cancelled`, and `ToolError` are never upgraded to pass.
pub fn EvidenceVerdict::is_admissible_pass(self : EvidenceVerdict) -> Bool {
  match self {
    Proved | Passed => true
    _ => false
  }
}

///|
/// Exact rational sample clock `(frame_num / rate_den)` in seconds.
#derive(Eq, @debug.Debug)
pub(all) struct RationalClock {
  frame_num : Int
  rate_den : Int
}

///|
pub fn RationalClock::is_valid(self : RationalClock) -> Bool {
  self.frame_num >= 0 && self.rate_den > 0
}

///|
/// Exact rational equality without floating-point rounding drift.
pub fn RationalClock::equals_rational(
  self : RationalClock,
  other : RationalClock,
) -> Bool {
  if !self.is_valid() || !other.is_valid() {
    return false
  }
  self.frame_num.to_int64() * other.rate_den.to_int64() ==
  other.frame_num.to_int64() * self.rate_den.to_int64()
}

///|
/// Float conversion only at reporting / renderer boundary.
pub fn RationalClock::to_seconds(self : RationalClock) -> Double {
  self.frame_num.to_double() / self.rate_den.to_double()
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct ClipMappingEntry {
  clip_id : String
  gltf_animation_index : Int
  slot_identifier : String
  display_name : String
  duration_s : Double
  sample_rate : RationalClock
  interpolation : String
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct ExtensionProfileContract {
  profile_id : String
  extensions_used : Array[String]
  extensions_required : Array[String]
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct ToolDigests {
  blender_version : String
  blender_sha256 : String
  gltf_validator_version : String
  gltf_validator_sha256 : String
  exporter_script_sha256 : String
  export_profile_sha256 : String
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct ArtifactManifest {
  scene_revision : Int
  source_scene_digest : String
  glb_sha256 : String
  validation_sha256 : String
  extension_profile : ExtensionProfileContract
  clip_map : Array[ClipMappingEntry]
  duration_s : Double
  sample_rate : RationalClock
  tool_digests : ToolDigests
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct ValidationEvidence {
  scene_revision : Int
  payload_sha256 : String
  report_sha256 : String
  validator_version : String
  error_count : Int
  warning_count : Int
  verdict : EvidenceVerdict
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct PublishCandidate {
  manifest : ArtifactManifest
  payload : Bytes
  validation : ValidationEvidence
  expected_base_revision : Int
  loader_declared_extensions : Array[String]
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct ActiveAssetReference {
  revision : Int
  epoch : Int
  scene_revision : Int
  artifact_digest : String
  validation_digest : String
  namespace_key : String
  manifest : ArtifactManifest
  restored_from_revision : Int?
}

///|
#derive(Eq, @debug.Debug)
pub(all) enum PublishError {
  UnvalidatedArtifact(String)
  DigestMismatch(expected~ : String, actual~ : String)
  ValidationDigestMismatch(expected~ : String, actual~ : String)
  SceneRevisionMismatch(manifest_rev~ : Int, evidence_rev~ : Int)
  ExtensionProfileRejected(String)
  RevisionConflict(expected~ : Int, actual~ : Int)
  RevisionExhausted(Int)
  StorageAuthorityUnavailable(String)
  BlobWriteFailed(String)
  ReadbackVerificationFailed(expected~ : String, actual~ : String)
  CommitInterrupted(String)
  MetadataCommitFailed(String)
  RollbackAuthorityStale(expected_epoch~ : Int, actual_epoch~ : Int)
  RollbackArtifactMissing(String)
  NonMonotonicRollbackRejected(requested~ : Int, current~ : Int)
}

///|
#derive(Eq, @debug.Debug)
pub(all) enum RecoveryAction {
  NoActionNeeded
  RetryAfterStorageRestore
  RevalidateCandidateArtifact
  RefreshBaseRevisionAndRetry
  SwitchStorageAuthority
  RestoreKnownGoodSnapshot(digest~ : String)
  InspectRetainedRevision
}

///|
#derive(Eq, @debug.Debug)
pub(all) enum AssetStorageFault {
  StorageUnavailable(String)
  BlobWriteFailure(String)
  CorruptReadbackByte
  InterruptBetweenStageAndCommit
  InterruptAfterMetadataCommit
  MetadataTxAbort(String)
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct WorkbenchStatus {
  retained_revision : Int?
  retained_digest : String?
  authority : @opfs.StorageAuthority
  last_verdict : EvidenceVerdict
  last_error : PublishError?
  recovery_action : RecoveryAction
  last_commit_succeeded : Bool
}

///|
#derive(Eq, @debug.Debug)
pub(all) enum ConsistencyViolation {
  MisleadingSuccessBadge(reported~ : EvidenceVerdict)
  ActiveRevisionDrift(reported~ : Int?, durable~ : Int?)
  ActiveDigestDrift(reported~ : String?, durable~ : String?)
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct HotReloadOffer {
  revision : Int
  epoch : Int
  scene_revision : Int
  artifact_digest : String
  validation_digest : String
  clip_id : String
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct DecodeTicket {
  ticket_id : Int
  revision : Int
  epoch : Int
  scene_revision : Int
  artifact_digest : String
  clip_id : String
  boundary_frame : Int
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct DecodeCompletion {
  ticket_id : Int
  revision : Int
  epoch : Int
  scene_revision : Int
  artifact_digest : String
  clip_id : String
  decoded_ok : Bool
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct ActiveRuntimeScene {
  revision : Int
  epoch : Int
  scene_revision : Int
  artifact_digest : String
  clip_id : String
  activated_frame : Int
}

///|
#derive(Eq, @debug.Debug)
pub(all) enum HotReloadOutcome {
  TicketIssued(DecodeTicket)
  Activated(ActiveRuntimeScene)
  DiscardedStaleOffer(String)
  DiscardedStaleCompletion(String)
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct RollbackAuthority {
  actor_id : String
  epoch : Int
  authorized : Bool
}

///|
#derive(Eq, @debug.Debug)
pub(all) enum CaptureSource {
  BlenderReference
  BrowserRuntime
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct SampleIdentity {
  scene_revision : Int
  artifact_digest : String
  clip_id : String
  clock : RationalClock
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct JointSample {
  name : String
  x : Double
  y : Double
  z : Double
  qx : Double
  qy : Double
  qz : Double
  qw : Double
}

///|
/// Renderer-independent silhouette metrics (shading/lighting explicitly excluded).
#derive(Eq, @debug.Debug)
pub(all) struct SilhouetteMetrics {
  area_px : Double
  bbox_min_x : Double
  bbox_min_y : Double
  bbox_max_x : Double
  bbox_max_y : Double
  iou_against_reference : Double
  edge_chamfer_px : Double
  mask_digest : String
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct CaptureSample {
  source_kind : CaptureSource
  identity : SampleIdentity
  capture_digest : String
  shading_tag : String
  joints : Array[JointSample]
  silhouette : SilhouetteMetrics
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct RoundTripTolerances {
  criteria_version : String
  max_joint_pos_err_m : Double
  max_joint_rot_err_rad : Double
  min_silhouette_iou : Double
  max_silhouette_chamfer_px : Double
  max_bbox_delta_px : Double
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct JointDiff {
  name : String
  pos_err_m : Double
  rot_err_rad : Double
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct RoundTripReceipt {
  identity : SampleIdentity
  blender_capture_digest : String
  browser_capture_digest : String
  tolerances : RoundTripTolerances
  joint_diffs : Array[JointDiff]
  max_joint_pos_err_m : Double
  max_joint_rot_err_rad : Double
  worst_joint_name : String
  silhouette_iou : Double
  silhouette_chamfer_px : Double
  silhouette_bbox_delta_px : Double
  shading_excluded : Bool
  verdict : EvidenceVerdict
  failure_reasons : Array[String]
}

///|
#derive(Eq, @debug.Debug)
pub(all) enum RoundTripError {
  InvalidCaptureSourceOrder(String)
  InvalidRationalClock(String)
  PairingMismatch(String)
  JointSetMismatch(String)
}
