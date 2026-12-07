///|
/// Core types, exact rational representation, layer descriptors, frame plans,
/// and fail-closed errors for Jenevelle 2D Parallax (`SWBP-001`–`SWBP-046`).

///|
pub const PARALLAX_SCHEMA_VERSION : String = "jenevelle.v5.parallax/1"

///|
pub const PARALLAX_MIN_AHEAD : Int = 2

///|
pub const PARALLAX_DEFAULT_MAX_VIEWPORT_W : Int = 4096

///|
pub const PARALLAX_DEFAULT_MAX_AHEAD : Int = 16

///|
pub const PARALLAX_LAYER_UBO_BYTES : Int32 = 64

///|
pub const PARALLAX_FRAME_UBO_BYTES : Int32 = 64

///|
pub const PARALLAX_FRAGMENT_TEXTURES : Int32 = 2

///|
pub const PARALLAX_FRAGMENT_SAMPLERS : Int32 = 2

///|
pub const PARALLAX_SLIDE_TOLERANCE_PX : Double = 0.001

///|
pub const PARALLAX_PHASE_PARITY_TOLERANCE_PX : Double = 0.01

///|
pub const PARALLAX_MOUNTAIN_TOP_TOLERANCE : Double = 1.0 / 255.0

///|
/// Exact signed rational number backed by arbitrary-precision `BigInt`.
/// Invariant: `den > 0` and `gcd(|num|, den) == 1` (`0` is `0/1`).
#derive(Eq, Debug)
pub(all) struct Rational {
  num : BigInt
  den : BigInt
}

///|
/// Ordered back-to-front parallax planes (`SWBP-007`).
#derive(Eq, Debug)
pub(all) enum ParallaxPlane {
  Sky
  Background
  Gameplay
  Foreground
}

///|
pub fn ParallaxPlane::ordinal(self : ParallaxPlane) -> Int {
  match self {
    Sky => 0
    Background => 1
    Gameplay => 2
    Foreground => 3
  }
}

///|
pub fn ParallaxPlane::label(self : ParallaxPlane) -> String {
  match self {
    Sky => "sky"
    Background => "background"
    Gameplay => "gameplay"
    Foreground => "foreground"
  }
}

///|
/// Layer repetition / chunking mode (`SWBP-010`–`SWBP-021`).
#derive(Eq, Debug)
pub(all) enum ParallaxMode {
  Anchored
  Repeat(
    period_x~ : Int,
    period_y~ : Int,
    repeat_x~ : Bool,
    repeat_y~ : Bool,
    spare_copies~ : Int
  )
  StripChunks(
    strip_w~ : Int,
    chunk_w~ : Int,
    ahead~ : Int,
    repeat_y~ : Bool,
    period_y~ : Int
  )
  SparseChunks(
    chunk_w~ : Int,
    ahead~ : Int,
    seed~ : Int64,
    density_num~ : Int,
    density_den~ : Int,
    variant_count~ : Int
  )
}

///|
/// Sky-row lookup mode for atmospheric perspective (`SWBP-029`, `SWBP-031`).
#derive(Eq, Debug)
pub(all) enum HazeRowMode {
  Disabled
  AlignedArtRow
  ScreenRow
}

///|
pub fn HazeRowMode::code(self : HazeRowMode) -> Int {
  match self {
    Disabled => 0
    AlignedArtRow => 1
    ScreenRow => 2
  }
}

///|
/// Immutable per-layer haze configuration (`SWBP-028`–`SWBP-036`).
#derive(Eq, Debug)
pub(all) struct LayerHazeConfig {
  mode : HazeRowMode
  amount : Double
  mist : Double
  strength : Double
  art_top : Int
  art_bottom : Int
  art_height : Int
  atlas_offset_y : Int
  atlas_tex_height : Int
  has_visible_art : Bool
}

///|
pub fn LayerHazeConfig::disabled(art_height? : Int = 1) -> LayerHazeConfig {
  {
    mode: Disabled,
    amount: 0.0,
    mist: 0.0,
    strength: 0.0,
    art_top: 0,
    art_bottom: art_height,
    art_height,
    atlas_offset_y: 0,
    atlas_tex_height: art_height,
    has_visible_art: true,
  }
}

///|
/// Immutable 1px-wide linear RGB sky row-average lookup texture (`SWBP-027`).
#derive(Eq, Debug)
pub(all) struct SkyRowLut {
  asset_id : String
  height : Int
  rows : Array[@v5_postfx.LinearRgba]
  lut_sha256 : String
}

///|
/// Viewport capacity and gameplay reference profile (`SWBP-006`, `SWBP-009`, `SWBP-017`).
#derive(Eq, Debug)
pub(all) struct ParallaxViewportProfile {
  max_visible_width : Int
  max_ahead : Int
  gameplay_z : Int
  gameplay_ahead : Int
  gameplay_repeat_spares : Int
}

///|
pub fn ParallaxViewportProfile::default() -> ParallaxViewportProfile {
  {
    max_visible_width: PARALLAX_DEFAULT_MAX_VIEWPORT_W,
    max_ahead: PARALLAX_DEFAULT_MAX_AHEAD,
    gameplay_z: 0,
    gameplay_ahead: PARALLAX_MIN_AHEAD,
    gameplay_repeat_spares: PARALLAX_MIN_AHEAD,
  }
}

///|
/// Layer descriptor admitted by the parallax planner.
#derive(Eq, Debug)
pub(all) struct ParallaxLayerConfig {
  layer_id : String
  asset_id : String
  asset_sha256 : String
  plane : ParallaxPlane
  z_order : Int
  authored_ordinal : Int
  scroll_x : Rational
  scroll_y : Rational
  art_scale : Int
  art_width : Int
  art_height : Int
  vertical_offset_px : Rational
  mode : ParallaxMode
  haze : LayerHazeConfig
  bypass_haze : Bool
}

///|
/// Committed frame snapshot binding camera state, viewport identity, and v5 frame authority (`SWBP-001`).
#derive(Eq, Debug)
pub(all) struct ParallaxCameraSnapshot {
  frame : @v5_render.FrameInput
  viewport : @canvas.ViewportSnapshot
  center_x : Rational
  center_y : Rational
  zoom : Rational
  haze_strength_override : Double?
}

///|
/// Deterministic sparse prop lookup result (`SWBP-019`).
#derive(Eq, Debug)
pub(all) enum SparseSlotContent {
  Empty
  Piece(variant~ : Int)
}

///|
/// Per-layer exact transform, phase, and window placement output.
#derive(Eq, Debug)
pub(all) struct ParallaxLayerPlacement {
  layer_id : String
  plane : ParallaxPlane
  z_order : Int
  authored_ordinal : Int
  grow_exact : Rational
  layer_scale_exact : Rational
  pivot_x : Rational
  pivot_y : Rational
  visible_left_x : Rational
  visible_right_x : Rational
  visible_top_y : Rational
  visible_bottom_y : Rational
  layer_origin_x : Rational
  layer_origin_y : Rational
  screen_offset_x : Rational
  screen_offset_y : Rational
  backing_offset_x : Double
  backing_offset_y : Double
  phase_x_q : BigInt
  phase_x_r : Rational
  phase_y_q : BigInt
  phase_y_r : Rational
  chunk_first : Int?
  chunk_last : Int?
  window_capacity_bound : Int?
  repeat_span_count_x : Int?
  skip_draw : Bool
}

///|
/// Viewport-local draw submission emitted for a layer or chunk (`SWBP-007`, `SWBP-039`).
#derive(Eq, Debug)
pub(all) struct ParallaxDrawRecord {
  layer_id : String
  asset_id : String
  asset_sha256 : String
  plane : ParallaxPlane
  z_order : Int
  authored_ordinal : Int
  art_scale : Int
  viewport_local_x : Float
  viewport_local_y : Float
  draw_width : Float
  draw_height : Float
  uv_offset_x : Float
  uv_offset_y : Float
  uv_scale_x : Float
  uv_scale_y : Float
  repeat_x : Bool
  repeat_y : Bool
  haze_mode : HazeRowMode
  haze_amount : Float
  haze_mist : Float
  haze_strength : Float
  art_top : Int
  art_bottom : Int
  art_height : Int
  atlas_offset_y : Int
  atlas_tex_height : Int
  chunk_idx : Int?
  sparse_variant : Int?
  layer_ubo_bytes : Bytes
}

///|
/// Admitted immutable frame plan produced from one committed camera snapshot.
#derive(Eq, Debug)
pub(all) struct ParallaxFramePlan {
  schema_version : String
  snapshot : ParallaxCameraSnapshot
  sky_lut_sha256 : String
  placements : Array[ParallaxLayerPlacement]
  draws : Array[ParallaxDrawRecord]
  plan_digest_sha256 : String
}

///|
/// Reflected layout & source bundle for a dual-backend parallax shader pass (`SWBP-039`).
#derive(Eq, Debug)
pub(all) struct EmittedParallaxShaders {
  backend : @v5_shader.BackendApi
  abi_descriptor_sha256 : String
  frame_ubo_bytes : Int32
  layer_ubo_bytes : Int32
  layer_ubo_wgsl_group : Int32
  layer_ubo_wgsl_binding : Int32
  layer_ubo_glsl_point : Int32
  texture_count : Int32
  sampler_count : Int32
  vertex_source : String
  fragment_source : String
  vertex_sha256 : String
  fragment_sha256 : String
  display_vertex_source : String
  display_fragment_source : String
  display_vertex_sha256 : String
  display_fragment_sha256 : String
}

///|
/// Chunk window reconciliation delta & telemetry (`SWBP-018`, `SWBP-020`, `SWBP-021`).
#derive(Eq, Debug)
pub(all) struct ChunkReconcileDelta {
  first : Int
  last : Int
  live_slot_count : Int
  live_sprite_count : Int
  retained_slots : Array[Int]
  spawned_slots : Array[Int]
  freed_slots : Array[Int]
  spawned_sprites : Array[Int]
  freed_sprites : Array[Int]
}

///|
/// Fail-closed parallax planner, math, haze, chunk, and evidence errors.
#derive(Eq, Debug)
pub(all) enum ParallaxError {
  NonFiniteInput(field~ : String)
  InvalidRational(reason~ : String)
  InvalidZoom(reason~ : String)
  NonPositiveGrowth(layer_id~ : String, reason~ : String)
  ForegroundDepthViolation(layer_id~ : String, z_order~ : Int, gameplay_z~ : Int)
  ForegroundMarginNotElevated(
    layer_id~ : String,
    layer_margin~ : Int,
    gameplay_margin~ : Int
  )
  InvalidDimension(layer_id~ : String, field~ : String, value~ : Int)
  NonDividingChunkWidth(layer_id~ : String, strip_w~ : Int, chunk_w~ : Int)
  AheadBelowMinimum(layer_id~ : String, ahead~ : Int)
  CapacityExceeded(layer_id~ : String, needed~ : Int, capacity~ : Int)
  StaleFrameRevision(expected_min~ : Int32, actual~ : Int32)
  StaleRendererGeneration(expected_min~ : Int32, actual~ : Int32)
  StaleViewportSnapshot(expected_min~ : Int32, actual~ : Int32)
  InvalidFrameInput(String)
  InvalidHazeParameter(layer_id~ : String, field~ : String, reason~ : String)
  EmptySkyImage(reason~ : String)
  DuplicateLayerId(String)
  StagingAllocationFailed(layer_id~ : String, chunk_idx~ : Int)
  ShaderAbiViolation(String)
  EvidenceGateRejected(String)
}

///|
pub fn ParallaxError::code(self : ParallaxError) -> String {
  match self {
    NonFiniteInput(_) => "NON_FINITE_INPUT"
    InvalidRational(_) => "INVALID_RATIONAL"
    InvalidZoom(_) => "INVALID_ZOOM"
    NonPositiveGrowth(_) => "NON_POSITIVE_GROWTH"
    ForegroundDepthViolation(_) => "FOREGROUND_DEPTH_VIOLATION"
    ForegroundMarginNotElevated(_) => "FOREGROUND_MARGIN_NOT_ELEVATED"
    InvalidDimension(_) => "INVALID_DIMENSION"
    NonDividingChunkWidth(_) => "NON_DIVIDING_CHUNK_WIDTH"
    AheadBelowMinimum(_) => "AHEAD_BELOW_MINIMUM"
    CapacityExceeded(_) => "CAPACITY_EXCEEDED"
    StaleFrameRevision(_) => "STALE_FRAME_REVISION"
    StaleRendererGeneration(_) => "STALE_RENDERER_GENERATION"
    StaleViewportSnapshot(_) => "STALE_VIEWPORT_SNAPSHOT"
    InvalidFrameInput(_) => "INVALID_FRAME_INPUT"
    InvalidHazeParameter(_) => "INVALID_HAZE_PARAMETER"
    EmptySkyImage(_) => "EMPTY_SKY_IMAGE"
    DuplicateLayerId(_) => "DUPLICATE_LAYER_ID"
    StagingAllocationFailed(_) => "STAGING_ALLOCATION_FAILED"
    ShaderAbiViolation(_) => "SHADER_ABI_VIOLATION"
    EvidenceGateRejected(_) => "EVIDENCE_GATE_REJECTED"
  }
}
