///|
/// Core domain types for Jenevelle v4 runtime GLB 2.0 admission (`SWB4-041`..`SWB4-048`).
/// Pure MoonBit types ready for consumption by `v4_scene`, `v4_render`, and `v4_browser`.

///|
/// Canonical 10-value verification/refusal evidence vocabulary (`spec` skill & `SWB4-039`/`SWB4-048`).
#derive(Debug, Eq)
pub(all) enum V4EvidenceVerdict {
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
/// Returns the exact canonical lowercase string for a `V4EvidenceVerdict`.
pub fn V4EvidenceVerdict::as_str(self : V4EvidenceVerdict) -> String {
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
/// Typed refusal errors emitted across `SWB4-041`..`SWB4-048`.
#derive(Debug, Eq)
pub(all) enum V4GlbError {
  TruncatedHeader(Int)
  BadMagic(UInt)
  UnsupportedVersion(UInt)
  LengthMismatch(declared~ : UInt, actual~ : Int)
  BadAlignment(Int)
  TruncatedChunk(Int)
  BadChunkOrder(String)
  DuplicateChunk(String)
  InvalidPadding(String)
  InvalidJson(String)
  ExternalBuffer(String)
  OutOfBounds(String)
  ArithmeticOverflow(String)
  BadAccessorAlignment(String)
  BadAttributeFormat(String)
  NonFiniteFloat(String)
  IndexOutOfRange(index~ : Int, vertex_count~ : Int)
  InvalidNodeHierarchy(String)
  InvalidTransform(String)
  UnsupportedSkinLayout(String)
  InverseBindCountMismatch(expected~ : Int, actual~ : Int)
  JointIndexOutOfRange(joint_slot~ : Int, joint_count~ : Int)
  InvalidSkinWeights(String)
  InvalidMorphTarget(String)
  InvalidClipIdentity(String)
  InvalidAnimation(String)
  UnsupportedProfileFeature(String)
  UnsupportedRequiredExtension(String)
  MeshoptDecodeFailed(String)
  InvalidManifest(String)
  DigestMismatch(expected~ : String, actual~ : String)
  UnexpectedEagerLoad(String)
  WorkerPoolSaturated(Int)
  StagingBoundsFailed(String)
  StaleTicket(String)
}

///|
/// Parsed and validated 12-byte GLB 2.0 header (`SWB4-041`).
#derive(Debug, Eq)
pub(all) struct V4GlbHeader {
  magic : UInt
  version : UInt
  total_length : Int
}

///|
/// Bounded GLB 2.0 envelope offsets validated BEFORE allocating from declared lengths (`SWB4-041`).
#derive(Debug, Eq)
pub(all) struct V4GlbEnvelope {
  header : V4GlbHeader
  json_offset : Int
  json_length : Int
  has_bin : Bool
  bin_offset : Int
  bin_length : Int
  chunk_count : Int
}

///|
/// Pinned optional glTF 2.0 extensions tracked by the v4 support matrix (`SWB4-044`).
#derive(Debug, Eq)
pub(all) enum V4ExtensionId {
  ExtMeshoptCompression
  KhrDracoMeshCompression
  KhrTextureBasisu
  KhrAnimationPointer
}

///|
/// Canonical glTF 2.0 extension identifier string.
pub fn V4ExtensionId::as_str(self : V4ExtensionId) -> String {
  match self {
    ExtMeshoptCompression => "EXT_meshopt_compression"
    KhrDracoMeshCompression => "KHR_draco_mesh_compression"
    KhrTextureBasisu => "KHR_texture_basisu"
    KhrAnimationPointer => "KHR_animation_pointer"
  }
}

///|
/// Parses a glTF extension name into a pinned optional extension ID if recognized.
pub fn V4ExtensionId::from_str(name : String) -> V4ExtensionId? {
  match name {
    "EXT_meshopt_compression" => Some(ExtMeshoptCompression)
    "KHR_draco_mesh_compression" => Some(KhrDracoMeshCompression)
    "KHR_texture_basisu" => Some(KhrTextureBasisu)
    "KHR_animation_pointer" => Some(KhrAnimationPointer)
    _ => None
  }
}

///|
/// Status of an optional extension in the pinned v4 support matrix (`SWB4-044`).
#derive(Debug, Eq)
pub(all) enum V4ExtensionMatrixStatus {
  AuditedDecoderAvailable
  DisabledInCoreProfile
}

///|
/// Row in the pinned v4 optional extension support matrix (`SWB4-044`).
#derive(Debug, Eq)
pub(all) struct V4ExtensionMatrixEntry {
  extension : V4ExtensionId
  name : String
  status : V4ExtensionMatrixStatus
  decoder_id : String
}

///|
/// Negotiated runtime extension profile (`SWB4-044`).
/// Core profile has all optional extensions disabled.
#derive(Debug, Eq)
pub(all) struct V4ExtensionProfile {
  profile_name : String
  meshopt_enabled : Bool
  draco_enabled : Bool
  ktx2_basisu_enabled : Bool
  animation_pointer_enabled : Bool
}

///|
/// Self-contained core GLB 2.0 profile (no optional extensions enabled).
pub fn V4ExtensionProfile::core() -> V4ExtensionProfile {
  {
    profile_name: "core-glb-2.0",
    meshopt_enabled: false,
    draco_enabled: false,
    ktx2_basisu_enabled: false,
    animation_pointer_enabled: false,
  }
}

///|
/// Core profile plus audited pure-MoonBit `EXT_meshopt_compression` support (`SWB4-044`).
pub fn V4ExtensionProfile::with_meshopt() -> V4ExtensionProfile {
  {
    profile_name: "core-glb-2.0+meshopt",
    meshopt_enabled: true,
    draco_enabled: false,
    ktx2_basisu_enabled: false,
    animation_pointer_enabled: false,
  }
}

///|
/// Returns whether `extension_name` is permitted under this negotiated profile.
pub fn V4ExtensionProfile::supports_name(
  self : V4ExtensionProfile,
  extension_name : String,
) -> Bool {
  match V4ExtensionId::from_str(extension_name) {
    Some(ExtMeshoptCompression) => self.meshopt_enabled
    Some(KhrDracoMeshCompression) => self.draco_enabled
    Some(KhrTextureBasisu) => self.ktx2_basisu_enabled
    Some(KhrAnimationPointer) => self.animation_pointer_enabled
    None => false
  }
}

///|
/// Meshopt compression mode declared on a compressed `bufferView` (`SWB4-044`).
#derive(Debug, Eq)
pub(all) enum V4MeshoptMode {
  Attributes
  Triangles
  Indices
}

///|
/// Meshopt post-decode filter declared on a compressed `bufferView` (`SWB4-044`).
#derive(Debug, Eq)
pub(all) enum V4MeshoptFilter {
  FilterNone
  Octahedral
  Quaternion
  Exponential
  Color
}

///|
/// Validated glTF `bufferView` descriptor (`SWB4-042`).
/// When decoded via `EXT_meshopt_compression`, `decoded_bytes` holds the isolated
/// decompressed view bytes and `byte_offset` inside `decoded_bytes` is `0`.
pub(all) struct V4BufferView {
  buffer_index : Int
  byte_offset : Int
  byte_length : Int
  byte_stride : Int
  decoded_bytes : Bytes?
}

///|
/// Validated glTF `accessor` descriptor (`SWB4-042`).
#derive(Debug, Eq)
pub(all) struct V4Accessor {
  buffer_view : Int
  byte_offset : Int
  component_type : Int
  component_size : Int
  component_count : Int
  count : Int
  normalized : Bool
  ty : String
}

///|
/// 3-component float vector.
#derive(Debug, Eq)
pub(all) struct V4Vec3 {
  x : Float
  y : Float
  z : Float
}

///|
/// Unit quaternion `(x, y, z, w)`.
#derive(Debug, Eq)
pub(all) struct V4Quat {
  x : Float
  y : Float
  z : Float
  w : Float
}

///|
/// Explicit node TRS transform (`SWB4-043`).
#derive(Debug, Eq)
pub(all) struct V4NodeTrs {
  translation : V4Vec3
  rotation : V4Quat
  scale : V4Vec3
}

///|
/// Identity TRS transform.
pub fn V4NodeTrs::identity() -> V4NodeTrs {
  {
    translation: { x: 0.0, y: 0.0, z: 0.0 },
    rotation: { x: 0.0, y: 0.0, z: 0.0, w: 1.0 },
    scale: { x: 1.0, y: 1.0, z: 1.0 },
  }
}

///|
/// Normalized morph target delta buffers (`SWB4-043`).
pub(all) struct V4MorphTarget {
  position_deltas : Array[Float]
  normal_deltas : Array[Float]
}

///|
/// Normalized indexed triangle primitive ready for `v4_scene` / `v4_render` (`SWB4-043`).
/// - `positions`: `vertex_count * 3` finite f32 values
/// - `normals`: `vertex_count * 3` finite f32 values (unit default `(0, 1, 0)` when omitted)
/// - `texcoords`: `vertex_count * 2` finite f32 values (empty if omitted)
/// - `colors`: `vertex_count * 4` finite f32 RGBA values (empty if omitted)
/// - `joints`: `vertex_count * 4` joint indices (`0..skin.joints.length()-1`, empty if unskinned)
/// - `weights`: `vertex_count * 4` normalized finite weights summing to `1.0` (empty if unskinned)
/// - `indices`: `index_count` u32 triangle vertex indices (`< vertex_count`)
pub(all) struct V4NormalizedPrimitive {
  vertex_count : Int
  index_count : Int
  triangle_count : Int
  positions : Array[Float]
  normals : Array[Float]
  texcoords : Array[Float]
  colors : Array[Float]
  joints : Array[Int]
  weights : Array[Float]
  indices : Array[Int]
  morph_targets : Array[V4MorphTarget]
  bounds_min : V4Vec3
  bounds_max : V4Vec3
  is_skinned : Bool
}

///|
/// Normalized mesh containing one or more validated triangle primitives (`SWB4-043`).
pub(all) struct V4NormalizedMesh {
  name : String
  primitives : Array[V4NormalizedPrimitive]
  default_morph_weights : Array[Float]
}

///|
/// Normalized node in a validated acyclic parent-child hierarchy (`SWB4-043`).
#derive(Debug, Eq)
pub(all) struct V4NormalizedNode {
  index : Int
  name : String
  parent : Int
  children : Array[Int]
  mesh : Int
  skin : Int
  trs : V4NodeTrs
  morph_weights : Array[Float]
}

///|
/// Normalized skin definition with validated joints and `16 * joints.length()` finite
/// column-major inverse bind matrix floats (`SWB4-043`).
pub(all) struct V4NormalizedSkin {
  name : String
  skeleton : Int
  joints : Array[Int]
  inverse_bind_matrices : Array[Float]
}

///|
/// Animation interpolation mode (`SWB4-043`).
#derive(Debug, Eq)
pub(all) enum V4Interpolation {
  Step
  Linear
  CubicSpline
}

///|
/// Animation channel target property path (`SWB4-043`).
#derive(Debug, Eq)
pub(all) enum V4AnimPath {
  Translation
  Rotation
  Scale
  Weights
}

///|
/// Validated animation sampler (`SWB4-043`).
pub(all) struct V4AnimSampler {
  interpolation : V4Interpolation
  timestamps : Array[Float]
  values : Array[Float]
  stride_floats : Int
}

///|
/// Validated animation channel binding a sampler to a `(target_node, path)` (`SWB4-043`).
#derive(Debug, Eq)
pub(all) struct V4AnimChannel {
  sampler_index : Int
  target_node : Int
  path : V4AnimPath
}

///|
/// Validated animation clip with canonical unique `clip_id` (`SWB4-043`, `SWB4-047`).
pub(all) struct V4AnimClip {
  clip_id : String
  gltf_index : Int
  duration_sec : Float
  samplers : Array[V4AnimSampler]
  channels : Array[V4AnimChannel]
}

///|
/// Sampled animation pose for one node at an explicit timestamp (oracle helper for `SWB4-043`).
#derive(Debug, Eq)
pub(all) struct V4SampledNodePose {
  node_index : Int
  trs : V4NodeTrs
  morph_weights : Array[Float]
}

///|
/// Complete normalized GLB 2.0 asset admitted for `v4_scene` / `v4_render` (`SWB4-043`, `SWB4-047`).
pub(all) struct V4NormalizedAsset {
  artifact_digest : String
  scene_revision : Int
  profile_name : String
  extensions_used : Array[String]
  root_nodes : Array[Int]
  topological_order : Array[Int]
  nodes : Array[V4NormalizedNode]
  meshes : Array[V4NormalizedMesh]
  skins : Array[V4NormalizedSkin]
  clips : Array[V4AnimClip]
  total_vertices : Int
  total_triangles : Int
}

///|
/// Validated publication manifest checked BEFORE decoding (`SWB4-047`).
#derive(Debug, Eq)
pub(all) struct V4PublicationManifest {
  scene_revision : Int
  asset_filename : String
  payload_sha256 : String
  validation_digest : String
  extension_profile : V4ExtensionProfile
  clip_map : Array[(String, Int)]
  expected_byte_length : Int
}

///|
/// Worker asset decode ticket (`SWB4-046`).
#derive(Debug, Eq)
pub(all) struct V4AssetTicket {
  scene_revision : Int
  clip_id : String
  artifact_digest : String
  request_gen : Int
}

///|
/// Resource categories scheduled by the active asset demand controller (`SWB4-045`).
#derive(Debug, Eq)
pub(all) enum V4ResourceKind {
  CoreClipAsset(revision~ : Int, clip_id~ : String)
  SecondaryClipAsset(revision~ : Int, clip_id~ : String)
  ContactSheet(revision~ : Int, shot_id~ : String)
  OptionalDecoder(extension~ : V4ExtensionId)
}

///|
/// Route asset manifest declaring primary core clip plus deferred secondary payloads (`SWB4-045`).
#derive(Debug, Eq)
pub(all) struct V4RouteManifest {
  scene_revision : Int
  core_clip_id : String
  secondary_clip_ids : Array[String]
  contact_sheet_ids : Array[String]
  optional_decoders : Array[V4ExtensionId]
}

///|
/// Recorded fetch/scheduling event for network-log auditing (`SWB4-045`).
#derive(Debug, Eq)
pub(all) struct V4NetworkRequest {
  seq : Int
  resource : V4ResourceKind
  explicitly_requested : Bool
}

///|
/// Packed staging buffer layout validated across `@arena.StagingArena` (`SWB4-046`).
#derive(Debug, Eq)
pub(all) struct V4PackedStagingLayout {
  arena_offset : Int
  total_bytes : Int
  vertex_offset : Int
  vertex_bytes : Int
  index_offset : Int
  index_bytes : Int
  skin_offset : Int
  skin_bytes : Int
  morph_offset : Int
  morph_bytes : Int
  packed_sha256 : String
}

///|
/// Worker-prepared asset packet waiting for frame-boundary activation (`SWB4-046`).
pub(all) struct V4PreparedAssetPacket {
  ticket : V4AssetTicket
  asset : V4NormalizedAsset
  layout : V4PackedStagingLayout
  arena_generation : Int
}

///|
/// Outcome of settling a worker decode reply or frame boundary (`SWB4-046`).
#derive(Debug, Eq)
pub(all) enum V4LoaderSettlement {
  StagedPendingActivation(V4AssetTicket)
  ActivatedAtFrameBoundary(ticket~ : V4AssetTicket, frame_index~ : Int)
  DiscardedStaleReply(ticket~ : V4AssetTicket, reason~ : String)
  RefusedPreservingActive(V4RefusalDiagnostic)
  NoPendingActivation(Int)
}

///|
/// Structured static refusal diagnostic (`SWB4-048`).
#derive(Debug, Eq)
pub(all) struct V4RefusalDiagnostic {
  requirement_id : String
  verdict : V4EvidenceVerdict
  error : V4GlbError
  reason : String
  offending_subject : String
  recovery_action : String
  aria_live : String
}

///|
/// Last accepted static checkpoint preserved across refusal, cancellation, or late decode (`SWB4-048`).
#derive(Debug, Eq)
pub(all) struct V4StaticCheckpoint {
  scene_revision : Int
  clip_id : String
  artifact_digest : String
  node_count : Int
  triangle_count : Int
  frame_index : Int
  static_preview_label : String
}

///|
/// Rendered presentation payload for HTML status region, viewport status, and Operate workbench (`SWB4-048`).
#derive(Debug, Eq)
pub(all) struct V4AssetViewPresentation {
  checkpoint : V4StaticCheckpoint?
  refusal : V4RefusalDiagnostic?
  html_status_region : String
  viewport_status_line : String
  workbench_detail : String
  scene_cleared : Bool
}
