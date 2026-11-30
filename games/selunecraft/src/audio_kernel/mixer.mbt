///|
/// Pure-MoonBit spatial audio mixer kernel for SelûneCraft (`SC2-015`).
/// Owns all non-WebAudio-node state, math, routing, LUFS gain normalization,
/// underwater low-pass filter transitions, 4-second dusk/dawn crossfade state,
/// ambience proximity curves, footstep stride accumulation, and cue planning so
/// browser `audio.js` remains a thin Web Audio API driver.

///|
pub const SHRINE_POS_X : Double = 56.5

///|
pub const SHRINE_POS_Y : Double = 20.0

///|
pub const SHRINE_POS_Z : Double = 56.5

///|
pub const UNDERWATER_CUTOFF_HZ : Double = 800.0

///|
pub const AIR_CUTOFF_HZ : Double = 22000.0

///|
pub const UNDERWATER_FILTER_Q : Double = 0.75

///|
pub const UNDERWATER_RAMP_TAU_SEC : Double = 0.08

///|
pub const COMPRESSOR_THRESHOLD_DB : Double = -1.5

///|
pub const COMPRESSOR_KNEE_DB : Double = 2.0

///|
pub const COMPRESSOR_RATIO : Double = 12.0

///|
pub const COMPRESSOR_ATTACK_SEC : Double = 0.002

///|
pub const COMPRESSOR_RELEASE_SEC : Double = 0.08

///|
pub const MASTER_MAX_GAIN : Double = 1.0

///|
pub const POST_COMPRESSOR_BOOST : Double = 1.0

///|
pub const MUSIC_CROSSFADE_SEC : Double = 4.0

///|
pub const FOOTSTEP_STRIDE_BLOCKS : Double = 1.65

///|
pub const FOOTSTEP_GAIN : Double = 0.80

///|
pub const CUE_GAIN_FLOOR : Double = 0.35

///|
pub const FOOTSTEP_AIR_GRACE_FRAMES : Int = 4

///|
pub const SPATIAL_PANNING_MODEL : String = "equalpower"

///|
pub const TOTAL_REGISTERED_CUES : Int32 = 26

///|
pub const SFX_QUEUE_DEFAULT_CAP : Int = 16

///|
pub const SFX_EVENT_TTL_MS : Double = 350.0

///|
pub const DUCK_GAIN_DB : Double = -3.0

///|
pub const DUCK_MIN_DB : Double = -3.5

///|
pub const DUCK_MAX_DB : Double = -2.5

///|
pub const DUCK_ATTACK_SEC : Double = 0.015

///|
pub const DUCK_RELEASE_SEC : Double = 0.18

///|
pub const FOOTSTEP_PITCH_MIN : Double = 0.92

///|
pub const FOOTSTEP_PITCH_SPAN : Double = 0.16

///|
pub const STEP_INTERVAL_WATER_MS : Double = 390.0

///|
pub const STEP_INTERVAL_SPRINT_MS : Double = 250.0

///|
pub const STEP_INTERVAL_WALK_MS : Double = 330.0

///|
pub const BUS_BASE_GAIN_MUSIC : Double = 0.72

///|
pub const BUS_BASE_GAIN_AMBIENCE : Double = 0.15

///|
pub const BUS_BASE_GAIN_SFX : Double = 0.56

///|
pub const DIRECT_OST_MAX_VOLUME : Double = 0.28

///|
pub const SFX_PEAK_CEILING_DBTP : Double = -1.5

///|
/// Max concurrent Web Audio SFX voices; active voices normalize linear gain sum <= 1.0 (`SOL-R1-02`).
pub const SFX_MAX_CONCURRENT_VOICES : Int = 4

///|
/// Conservative upper bound on measured linear peak across all 10 OST assets (max measured -1.74 dBFS = 0.8183).
pub const OST_ASSET_MAX_PEAK_LINEAR : Double = 0.830

///|
/// Conservative upper bound on equal-power two-deck crossfade sum `cos(pi/4)+sin(pi/4)=sqrt(2)=1.4142`.
pub const OST_CROSSFADE_PEAK_SUM : Double = 1.415

///|
/// Conservative upper bound on per-cue post-trim peak (`-1.5 dBTP = 0.8414`, enforced in `plan_cue`).
pub const SFX_PEAK_CEILING_LINEAR : Double = 0.842

///|
/// Conservative upper bound on simultaneous 3-bed ambience linear sum (`wind + cave + shrine`, measured peaks <= -11.36 dBTP).
pub const AMBIENCE_MAX_SUM_PEAK_LINEAR : Double = 0.495

///|
pub const COMBINED_MIX_CEILING_MILLI : Int = 880

///|
pub const BUS_REF_LUFS_MUSIC : Double = -23.0

///|
pub const BUS_REF_LUFS_AMBIENCE : Double = -24.0

///|
pub const BUS_REF_LUFS_SFX : Double = -16.0

///|
pub const LUFS_TRIM_MIN : Double = 0.18

///|
pub const LUFS_TRIM_MAX : Double = 1.5

///|
pub const DEFAULT_VOL_MASTER : Double = 1.0

///|
pub const DEFAULT_VOL_MUSIC : Double = 0.75

///|
pub const DEFAULT_VOL_AMBIENCE : Double = 0.80

///|
pub const DEFAULT_VOL_SFX : Double = 0.90

///|
pub const DEFAULT_BUS_VOL_TAU_SEC : Double = 0.04

///|
pub const DEFAULT_PANNER_REF_DIST : Double = 4.5

///|
pub const DEFAULT_PANNER_MAX_DIST : Double = 48.0

///|
pub const SHRINE_PANNER_REF_DIST : Double = 3.5

///|
pub const SHRINE_PANNER_MAX_DIST : Double = 28.0

///|
pub const PANNER_ROLLOFF_FACTOR : Double = 0.85

///|
pub const SHRINE_PROXIMITY_RADIUS : Double = 24.0

///|
pub const CAVE_MAX_PLAYER_Y : Double = 24.0

///|
pub const CAVE_MAX_SKY_LIGHT : Int32 = 4

///|
pub const DEEP_CAVE_PLAYER_Y : Double = 16.0

///|
pub const AMBIENCE_WIND_TAU_SEC : Double = 0.35

///|
pub const AMBIENCE_CAVE_TAU_SEC : Double = 0.35

///|
pub const AMBIENCE_SHRINE_TAU_SEC : Double = 0.25

///|
pub const AMBIENCE_PROC_TAU_SEC : Double = 0.25

///|
pub const MIN_DB_FLOOR : Double = -120.0

///|
pub const AUDIBLE_RMS_THRESHOLD : Double = 0.001

///|
#derive(Eq, Debug)
pub(all) enum AudioBus {
  Music
  Ambience
  Sfx
}

///|
pub fn AudioBus::name(self : AudioBus) -> String {
  match self {
    Music => "music"
    Ambience => "ambience"
    Sfx => "sfx"
  }
}

///|
pub fn AudioBus::from_name(name : String) -> AudioBus {
  match name {
    "music" => Music
    "ambience" => Ambience
    _ => Sfx
  }
}

///|
#derive(Eq, Debug)
pub(all) struct BusScalarTable {
  music : Double
  ambience : Double
  sfx : Double
}

///|
/// Calibrated per-bus base gains protecting against clipping behind the master soft-limiter.
pub fn bus_base_gains() -> BusScalarTable {
  {
    music: BUS_BASE_GAIN_MUSIC,
    ambience: BUS_BASE_GAIN_AMBIENCE,
    sfx: BUS_BASE_GAIN_SFX,
  }
}

///|
/// Reference integrated loudness (LUFS) per audio bus.
pub fn bus_ref_lufs_table() -> BusScalarTable {
  {
    music: BUS_REF_LUFS_MUSIC,
    ambience: BUS_REF_LUFS_AMBIENCE,
    sfx: BUS_REF_LUFS_SFX,
  }
}

///|
pub fn bus_base_gain(bus : AudioBus) -> Double {
  match bus {
    Music => BUS_BASE_GAIN_MUSIC
    Ambience => BUS_BASE_GAIN_AMBIENCE
    Sfx => BUS_BASE_GAIN_SFX
  }
}

///|
pub fn bus_ref_lufs(bus : AudioBus) -> Double {
  match bus {
    Music => BUS_REF_LUFS_MUSIC
    Ambience => BUS_REF_LUFS_AMBIENCE
    Sfx => BUS_REF_LUFS_SFX
  }
}

///|
pub fn cue_bus_from_meta(category : String, kind : String) -> AudioBus {
  if category == "music" || kind == "music" {
    Music
  } else if category == "ambience" {
    Ambience
  } else {
    Sfx
  }
}

///|
/// Clamps a finite scalar to `[0.0, 1.0]`; non-finite inputs default to `1.0`.
pub fn clamp01(v : Double) -> Double {
  if v.is_nan() || v.is_inf() {
    1.0
  } else if v < 0.0 {
    0.0
  } else if v > 1.0 {
    1.0
  } else {
    v
  }
}

///|
fn is_finite_double(v : Double) -> Bool {
  !v.is_nan() && !v.is_inf()
}

///|
fn clamp_range(v : Double, lo : Double, hi : Double) -> Double {
  if v < lo {
    lo
  } else if v > hi {
    hi
  } else {
    v
  }
}

///|
fn clamp_int(v : Int, lo : Int, hi : Int) -> Int {
  if v < lo {
    lo
  } else if v > hi {
    hi
  } else {
    v
  }
}

///|
fn volume_to_pct(v : Double) -> Int {
  if !is_finite_double(v) {
    100
  } else if v <= -10.0 {
    -1000
  } else if v >= 10.0 {
    1000
  } else {
    @math.round(v * 100.0).to_int()
  }
}

///|
/// Clamps a user mixer volume scalar through `@formal_kernels.clamp_volume_pct`.
pub fn clamp_volume_scalar(v : Double) -> Double {
  @formal_kernels.clamp_volume_pct(volume_to_pct(v)).to_double() / 100.0
}

///|
/// Converts cue measured/target LUFS relative to its bus reference LUFS into a linear
/// trim gain using `@formal_kernels.lufs_trim_delta(ref_lufs_milli, measured_lufs_milli)`
/// (`ref_lufs - lufs`): quiet cues receive positive trim (> 1.0) and loud cues receive
/// negative trim (< 1.0), clamped to `[0.18, 1.5]`. Non-finite inputs return `1.0`.
pub fn lufs_to_trim_gain(target_lufs : Double, bus : AudioBus) -> Double {
  let ref_lufs = bus_ref_lufs(bus)
  if !is_finite_double(target_lufs) {
    return 1.0
  }
  let safe_lufs = clamp_range(target_lufs, -100.0, 100.0)
  let ref_milli = @math.round(ref_lufs * 1000.0).to_int()
  let measured_milli = @math.round(safe_lufs * 1000.0).to_int()
  let delta_milli = @formal_kernels.lufs_trim_delta(ref_milli, measured_milli)
  let db_delta = delta_milli.to_double() / 1000.0
  let linear = @math.pow(10.0, db_delta / 20.0)
  clamp_range(linear, LUFS_TRIM_MIN, LUFS_TRIM_MAX)
}

///|
///|
/// Computes the maximum linear cue gain that respects the `-1.5 dBTP` per-cue true-peak ceiling.
/// When `true_peak_dbtp <= -60.0` (unmeasured legacy default), no extra peak ceiling cap is applied.
pub fn cue_peak_ceiling_gain(true_peak_dbtp : Double) -> Double {
  if !is_finite_double(true_peak_dbtp) || true_peak_dbtp <= -60.0 {
    10.0
  } else {
    let raw = @math.pow(10.0, (SFX_PEAK_CEILING_DBTP - true_peak_dbtp) / 20.0)
    clamp_range(raw, 0.05, 0.95)
  }
}

///|
/// Computes sign-correct LUFS trim via `@formal_kernels.lufs_trim_delta` capped by
/// the per-cue `-1.5 dBTP` peak ceiling (`SC2-SFX-005`).
pub fn calibrated_cue_trim_gain(
  measured_lufs : Double,
  bus : AudioBus,
  true_peak_dbtp : Double,
) -> Double {
  let trim = lufs_to_trim_gain(measured_lufs, bus)
  let cap = cue_peak_ceiling_gain(true_peak_dbtp)
  if trim > cap { cap } else { trim }
}

///|
#derive(Eq, Debug)
pub(all) struct HeadroomPlan {
  pre_limiter_master : Double
  downstream_boost : Double
  limiter_threshold_db : Double
  limiter_knee_db : Double
  limiter_ratio : Double
  limiter_attack_sec : Double
  limiter_release_sec : Double
  direct_ost_max_volume : Double
  sfx_bus_base_gain : Double
  ambience_bus_base_gain : Double
  sfx_peak_ceiling_dbtp : Double
  sfx_max_concurrent_voices : Int
  direct_ost_two_deck_peak_linear : Double
  webaudio_worst_case_peak_linear : Double
  combined_peak_linear : Double
  valid : Bool
}

///|
/// Computes and validates the pre-limiter headroom plan via `@formal_kernels.headroom_plan`
/// AND `@formal_kernels.combined_mix_headroom_ok`, capping pre-limiter master gain at `<= 1.0`,
/// forcing zero post-compressor boost (`1.0`), enforcing normative `-1.5 dB / 12:1 / knee 2.0 / 2 ms`,
/// and conservatively bounding TWO overlapping equal-power direct OST decks PLUS polyphony-normalized
/// concurrent Web Audio SFX voices PLUS simultaneous 3-bed ambience (`SOL-R1-02`).
pub fn compute_headroom_plan(
  master_gain : Double,
  downstream_boost~ : Double = POST_COMPRESSOR_BOOST,
  limiter_threshold_db~ : Double = COMPRESSOR_THRESHOLD_DB,
  limiter_ratio~ : Double = COMPRESSOR_RATIO,
) -> HeadroomPlan {
  let raw_master_milli = if !is_finite_double(master_gain) {
    1000
  } else {
    @math.round(clamp_range(master_gain, -10.0, 10.0) * 1000.0).to_int()
  }
  let raw_boost_milli = if !is_finite_double(downstream_boost) {
    2000
  } else {
    @math.round(clamp_range(downstream_boost, -10.0, 10.0) * 1000.0).to_int()
  }
  let thresh_milli_db = if !is_finite_double(limiter_threshold_db) {
    0
  } else {
    @math.round(clamp_range(limiter_threshold_db, -60.0, 60.0) * 1000.0).to_int()
  }
  let ratio_int = if !is_finite_double(limiter_ratio) {
    0
  } else {
    @math.round(clamp_range(limiter_ratio, 0.0, 100.0)).to_int()
  }
  let (clamped_master_milli, clamped_boost_milli, scalar_valid) = @formal_kernels.headroom_plan(
    raw_master_milli, raw_boost_milli, thresh_milli_db, ratio_int,
  )
  let pre_master = clamped_master_milli.to_double() / 1000.0
  // Conservative ceiling conversion (`ceil` -> integer milli, never rounding down):
  // 1) Two overlapping equal-power direct OST decks: ceil(0.28 * 1.415 * 0.830 * 1000) = 329 milli
  let direct_ost_peak_milli = @math.ceil(
    DIRECT_OST_MAX_VOLUME *
    OST_CROSSFADE_PEAK_SUM *
    OST_ASSET_MAX_PEAK_LINEAR *
    1000.0,
  ).to_int()
  // 2) Polyphony-normalized concurrent Web Audio SFX voices (sum of voice gains <= BUS_BASE_GAIN_SFX,
  //    each voice capped at -1.5 dBTP = 0.842): ceil(master * 0.56 * 0.842 * 1000) = 472 milli
  let webaudio_sfx_peak_milli = @math.ceil(
    pre_master * BUS_BASE_GAIN_SFX * SFX_PEAK_CEILING_LINEAR * 1000.0,
  ).to_int()
  // 3) All 3 simultaneous ambience beds at max proximity: ceil(master * 0.15 * 0.495 * 1000) = 75 milli
  let webaudio_amb_peak_milli = @math.ceil(
    pre_master * BUS_BASE_GAIN_AMBIENCE * AMBIENCE_MAX_SUM_PEAK_LINEAR * 1000.0,
  ).to_int()
  let webaudio_peak_milli = webaudio_sfx_peak_milli + webaudio_amb_peak_milli
  let (combined_milli, mix_ok) = @formal_kernels.combined_mix_headroom_ok(
    direct_ost_peak_milli,
    webaudio_peak_milli,
    COMBINED_MIX_CEILING_MILLI,
  )
  {
    pre_limiter_master: pre_master,
    downstream_boost: clamped_boost_milli.to_double() / 1000.0,
    limiter_threshold_db,
    limiter_knee_db: COMPRESSOR_KNEE_DB,
    limiter_ratio,
    limiter_attack_sec: COMPRESSOR_ATTACK_SEC,
    limiter_release_sec: COMPRESSOR_RELEASE_SEC,
    direct_ost_max_volume: DIRECT_OST_MAX_VOLUME,
    sfx_bus_base_gain: BUS_BASE_GAIN_SFX,
    ambience_bus_base_gain: BUS_BASE_GAIN_AMBIENCE,
    sfx_peak_ceiling_dbtp: SFX_PEAK_CEILING_DBTP,
    sfx_max_concurrent_voices: SFX_MAX_CONCURRENT_VOICES,
    direct_ost_two_deck_peak_linear: direct_ost_peak_milli.to_double() / 1000.0,
    webaudio_worst_case_peak_linear: webaudio_peak_milli.to_double() / 1000.0,
    combined_peak_linear: combined_milli.to_double() / 1000.0,
    valid: scalar_valid && mix_ok,
  }
}

///|
#derive(Eq, Debug)
pub(all) struct DuckPlan {
  active : Bool
  gain_db : Double
  linear_gain : Double
  attack_sec : Double
  release_sec : Double
}

///|
/// Returns `true` for foreground transient cues (footsteps, combat, mining) that
/// apply subtle event-driven non-stacking music ducking (`SC2-SFX-007`).
pub fn is_ducking_cue(cue_id : String) -> Bool {
  cue_id.has_prefix("step_") ||
  cue_id.has_prefix("mine_") ||
  cue_id.has_prefix("combat_") ||
  cue_id == "hurt_impact"
}

///|
/// Plans a single bounded event-driven music duck envelope (`-3.0 dB` within
/// `[-3.5, -2.5] dB`, never stacking across repeated cues).
pub fn duck_plan_for_cue(cue_id : String) -> DuckPlan {
  if is_ducking_cue(cue_id) {
    let db = clamp_range(DUCK_GAIN_DB, DUCK_MIN_DB, DUCK_MAX_DB)
    {
      active: true,
      gain_db: db,
      linear_gain: @math.pow(10.0, db / 20.0),
      attack_sec: DUCK_ATTACK_SEC,
      release_sec: DUCK_RELEASE_SEC,
    }
  } else {
    {
      active: false,
      gain_db: 0.0,
      linear_gain: 1.0,
      attack_sec: 0.0,
      release_sec: 0.0,
    }
  }
}

///|
/// Returns `true` for all player-origin cues that MUST always route non-spatially (`SC2-SFX-006`).
pub fn is_player_origin_cue(cue_id : String) -> Bool {
  if cue_id.has_prefix("step_") ||
    cue_id.has_prefix("mine_") ||
    cue_id.has_prefix("combat_") {
    return true
  }
  match cue_id {
    "place_block"
    | "hurt_impact"
    | "ui_click"
    | "eat_food"
    | "craft_anvil"
    | "smelt_fire"
    | "chest_open"
    | "shrine_chime"
    | "splash_water" => true
    _ => false
  }
}

///|
/// Converts linear RMS amplitude to dBFS with `-120.0` silence floor.
pub fn rms_to_db(rms : Double) -> Double {
  if rms.is_nan() || rms.is_inf() || rms <= 0.000001 {
    MIN_DB_FLOOR
  } else {
    20.0 * @math.log10(rms)
  }
}

///|
pub fn is_rms_audible(rms : Double) -> Bool {
  !rms.is_nan() && !rms.is_inf() && rms > AUDIBLE_RMS_THRESHOLD
}

///|
#derive(Eq, Debug)
pub(all) struct Vec3 {
  x : Double
  y : Double
  z : Double
}

///|
pub fn shrine_pos() -> Vec3 {
  { x: SHRINE_POS_X, y: SHRINE_POS_Y, z: SHRINE_POS_Z, }
}

///|
/// Euclidean distance from a world point to the Moonstone Shrine `(56.5, 20.0, 56.5)`.
pub fn distance_to_shrine(pos : Vec3) -> Double {
  let dx = pos.x - SHRINE_POS_X
  let dy = pos.y - SHRINE_POS_Y
  let dz = pos.z - SHRINE_POS_Z
  (dx * dx + dy * dy + dz * dz).sqrt()
}

///|
#derive(Eq, Debug)
pub(all) struct ListenerPose {
  x : Double
  y : Double
  z : Double
  forward_x : Double
  forward_y : Double
  forward_z : Double
  up_x : Double
  up_y : Double
  up_z : Double
}

///|
/// Computes Web Audio `AudioListener` position and unit non-collinear forward/up
/// orientation vectors from camera position and `(yaw, pitch)` radians.
/// Non-finite coordinates are NEVER coerced to `(0, 0, 0)` so callers detect
/// invalid poses and degrade spatial cues cleanly (`SC2-SFX-006`).
pub fn compute_listener_pose(
  x : Double,
  eye_y : Double,
  z : Double,
  yaw : Double,
  pitch : Double,
) -> ListenerPose {
  let clamped_pitch = if is_finite_double(pitch) {
    clamp_range(pitch, -1.54, 1.54)
  } else {
    pitch
  }
  let cp = @math.cos(clamped_pitch)
  {
    x,
    y: eye_y,
    z,
    forward_x: @math.sin(yaw) * cp,
    forward_y: @math.sin(clamped_pitch),
    forward_z: @math.cos(yaw) * cp,
    up_x: 0.0,
    up_y: 1.0,
    up_z: 0.0,
  }
}

///|
/// Validates that a `ListenerPose` has finite world coordinates within bounds,
/// unit-length forward and up vectors, and non-collinear orientation (`SC2-SFX-006`).
pub fn validate_listener_pose(pose : ListenerPose) -> Bool {
  if !is_finite_double(pose.x) ||
    !is_finite_double(pose.y) ||
    !is_finite_double(pose.z) ||
    !is_finite_double(pose.forward_x) ||
    !is_finite_double(pose.forward_y) ||
    !is_finite_double(pose.forward_z) ||
    !is_finite_double(pose.up_x) ||
    !is_finite_double(pose.up_y) ||
    !is_finite_double(pose.up_z) {
    return false
  }
  if pose.x.abs() > 1000.0 || pose.y.abs() > 1000.0 || pose.z.abs() > 1000.0 {
    return false
  }
  let flen = (pose.forward_x * pose.forward_x +
    pose.forward_y * pose.forward_y +
    pose.forward_z * pose.forward_z).sqrt()
  let ulen = (pose.up_x * pose.up_x +
    pose.up_y * pose.up_y +
    pose.up_z * pose.up_z).sqrt()
  if !is_finite_double(flen) ||
    !is_finite_double(ulen) ||
    (flen - 1.0).abs() > 1.0e-3 ||
    (ulen - 1.0).abs() > 1.0e-3 {
    return false
  }
  let cx = pose.forward_y * pose.up_z - pose.forward_z * pose.up_y
  let cy = pose.forward_z * pose.up_x - pose.forward_x * pose.up_z
  let cz = pose.forward_x * pose.up_y - pose.forward_y * pose.up_x
  let cross_len = (cx * cx + cy * cy + cz * cz).sqrt()
  is_finite_double(cross_len) && cross_len > 1.0e-3
}

///|
#derive(Eq, Debug)
pub(all) struct SpatialPannerConfig {
  x : Double
  y : Double
  z : Double
  ref_distance : Double
  max_distance : Double
  rolloff_factor : Double
  panning_model : String
}

///|
pub fn default_panner_config(pos : Vec3) -> SpatialPannerConfig {
  {
    x: pos.x,
    y: pos.y,
    z: pos.z,
    ref_distance: DEFAULT_PANNER_REF_DIST,
    max_distance: DEFAULT_PANNER_MAX_DIST,
    rolloff_factor: PANNER_ROLLOFF_FACTOR,
    panning_model: SPATIAL_PANNING_MODEL,
  }
}

///|
pub fn shrine_panner_config() -> SpatialPannerConfig {
  {
    x: SHRINE_POS_X,
    y: SHRINE_POS_Y,
    z: SHRINE_POS_Z,
    ref_distance: SHRINE_PANNER_REF_DIST,
    max_distance: SHRINE_PANNER_MAX_DIST,
    rolloff_factor: PANNER_ROLLOFF_FACTOR,
    panning_model: SPATIAL_PANNING_MODEL,
  }
}

///|
/// Validates panner coordinates, distance range, rolloff, and `equalpower` panning
/// model via `@formal_kernels.validate_panner_coords_mm`, rejecting non-finite and
/// out-of-bounds values before integer quantization (never coercing `NaN` to `0`).
pub fn validate_panner_config(cfg : SpatialPannerConfig) -> Bool {
  if cfg.panning_model != SPATIAL_PANNING_MODEL {
    return false
  }
  if !is_finite_double(cfg.x) ||
    !is_finite_double(cfg.y) ||
    !is_finite_double(cfg.z) ||
    !is_finite_double(cfg.ref_distance) ||
    !is_finite_double(cfg.max_distance) ||
    !is_finite_double(cfg.rolloff_factor) {
    return false
  }
  if cfg.x.abs() > 1000.0 ||
    cfg.y.abs() > 1000.0 ||
    cfg.z.abs() > 1000.0 ||
    cfg.ref_distance <= 0.0 ||
    cfg.max_distance <= 0.0 ||
    cfg.ref_distance >= cfg.max_distance ||
    cfg.max_distance > 1000000.0 ||
    cfg.rolloff_factor < 0.0 ||
    cfg.rolloff_factor > 1000000.0 {
    return false
  }
  let x_mm = @math.round(cfg.x * 1000.0).to_int()
  let y_mm = @math.round(cfg.y * 1000.0).to_int()
  let z_mm = @math.round(cfg.z * 1000.0).to_int()
  let ref_mm = @math.round(cfg.ref_distance * 1000.0).to_int()
  let max_mm = @math.round(cfg.max_distance * 1000.0).to_int()
  let rolloff_milli = @math.round(cfg.rolloff_factor * 1000.0).to_int()
  @formal_kernels.validate_panner_coords_mm(
    x_mm, y_mm, z_mm, ref_mm, max_mm, rolloff_milli,
  )
}

///|
#derive(Eq, Debug)
pub(all) struct CueMeta {
  id : String
  filename : String
  category : String
  kind : String
  looping : Bool
  spatial : Bool
  target_lufs : Double
  measured_lufs : Double
  true_peak_dbtp : Double
  max_peak_gain : Double
  bus : AudioBus
  trim_gain : Double
}

///|
pub fn CueMeta::new(
  id : String,
  filename : String,
  category : String,
  kind : String,
  looping : Bool,
  spatial : Bool,
  target_lufs : Double,
  measured_lufs~ : Double? = None,
  true_peak_dbtp~ : Double = -100.0,
) -> CueMeta {
  let bus = cue_bus_from_meta(category, kind)
  let eff_measured = match measured_lufs {
    Some(v) => if is_finite_double(v) { v } else { target_lufs }
    None => target_lufs
  }
  let max_peak_gain = cue_peak_ceiling_gain(true_peak_dbtp)
  let trim_gain = calibrated_cue_trim_gain(eff_measured, bus, true_peak_dbtp)
  let effective_spatial = spatial && !is_player_origin_cue(id)
  {
    id,
    filename,
    category,
    kind,
    looping,
    spatial: effective_spatial,
    target_lufs,
    measured_lufs: eff_measured,
    true_peak_dbtp,
    max_peak_gain,
    bus,
    trim_gain,
  }
}

///|
/// Closed 26-cue audio manifest registry (`SC2-SFX-004`, `SC2-SFX-006`).
/// Player-origin cues (`step_*`, `mine_*`, `place_block`, `combat_*`, `hurt_impact`,
/// `ui_click`, `eat_food`, `craft_anvil`, `smelt_fire`, `chest_open`, `shrine_chime`,
/// `splash_water`) are non-spatial; remote cues (`mob_slime`, `mob_stalker`,
/// `stalker_telegraph`, `amb_shrine_hum`) use `equalpower` panning.
pub fn fallback_manifest_cues() -> Array[CueMeta] {
  [
    CueMeta::new(
      "music_day_meadow", "music_day_meadow.mp3", "music", "music", true, false,
      -23.0,
    ),
    CueMeta::new(
      "music_astral_midnight", "music_astral_midnight.mp3", "music", "music", true,
      false, -23.0,
    ),
    CueMeta::new(
      "amb_wind_meadow", "amb_wind_meadow.mp3", "ambience", "sfx", true, false, -24.0,
    ),
    CueMeta::new(
      "amb_cave_depths", "amb_cave_depths.mp3", "ambience", "sfx", true, false, -24.0,
    ),
    CueMeta::new(
      "amb_shrine_hum", "amb_shrine_hum.mp3", "ambience", "sfx", true, true, -24.0,
    ),
    CueMeta::new(
      "step_grass", "step_grass.mp3", "footstep", "sfx", false, false, -20.0,
    ),
    CueMeta::new(
      "step_stone", "step_stone.mp3", "footstep", "sfx", false, false, -20.0,
    ),
    CueMeta::new(
      "step_sand", "step_sand.mp3", "footstep", "sfx", false, false, -20.0,
    ),
    CueMeta::new(
      "step_water", "step_water.mp3", "footstep", "sfx", false, false, -20.0,
    ),
    CueMeta::new(
      "mine_stone", "mine_stone.mp3", "mining", "sfx", false, false, -15.0,
    ),
    CueMeta::new(
      "mine_wood", "mine_wood.mp3", "mining", "sfx", false, false, -15.0,
    ),
    CueMeta::new(
      "mine_crystal", "mine_crystal.mp3", "mining", "sfx", false, false, -15.0,
    ),
    CueMeta::new(
      "place_block", "place_block.mp3", "building", "sfx", false, false, -16.0,
    ),
    CueMeta::new(
      "craft_anvil", "craft_anvil.mp3", "crafting", "sfx", false, false, -15.0,
    ),
    CueMeta::new(
      "smelt_fire", "smelt_fire.mp3", "crafting", "sfx", false, false, -16.0,
    ),
    CueMeta::new(
      "splash_water", "splash_water.mp3", "movement", "sfx", false, false, -15.0,
    ),
    CueMeta::new(
      "combat_swing", "combat_swing.mp3", "combat", "sfx", false, false, -16.0,
    ),
    CueMeta::new(
      "combat_glance", "combat_glance.mp3", "combat", "sfx", false, false, -16.0,
    ),
    CueMeta::new(
      "hurt_impact", "hurt_impact.mp3", "combat", "sfx", false, false, -14.0,
    ),
    CueMeta::new(
      "eat_food", "eat_food.mp3", "survival", "sfx", false, false, -16.0,
    ),
    CueMeta::new("mob_slime", "mob_slime.mp3", "mob", "sfx", false, true, -16.0),
    CueMeta::new(
      "mob_stalker", "mob_stalker.mp3", "mob", "sfx", false, true, -15.0,
    ),
    CueMeta::new(
      "stalker_telegraph", "stalker_telegraph.mp3", "mob", "sfx", false, true,
      -15.0,
    ),
    CueMeta::new(
      "shrine_chime", "shrine_chime.mp3", "world", "sfx", false, false, -16.0,
    ),
    CueMeta::new("ui_click", "ui_click.mp3", "ui", "sfx", false, false, -18.0),
    CueMeta::new(
      "chest_open", "chest_open.mp3", "container", "sfx", false, false, -16.0,
    ),
  ]
}

///|
#derive(Eq, Debug)
pub(all) struct ProceduralToneSpec {
  start_hz : Double
  end_hz : Double
  duration_sec : Double
  amplitude : Double
  waveform : String
}

///|
/// Zero-error procedural oscillator synthesis parameters for offline/headless playback.
pub fn procedural_fallback_tone(cue_id : String) -> ProceduralToneSpec {
  let waveform = if cue_id == "shrine_chime" || cue_id == "ui_click" {
    "sine"
  } else {
    "triangle"
  }
  match cue_id {
    "ui_click" =>
      {
        start_hz: 540.0,
        end_hz: 660.0,
        duration_sec: 0.04,
        amplitude: 0.05,
        waveform,
      }
    "craft_anvil" =>
      {
        start_hz: 740.0,
        end_hz: 980.0,
        duration_sec: 0.14,
        amplitude: 0.09,
        waveform,
      }
    "shrine_chime" =>
      {
        start_hz: 880.0,
        end_hz: 1320.0,
        duration_sec: 0.28,
        amplitude: 0.07,
        waveform,
      }
    "mine_crystal" =>
      {
        start_hz: 1200.0,
        end_hz: 1760.0,
        duration_sec: 0.18,
        amplitude: 0.08,
        waveform,
      }
    "mine_wood" =>
      {
        start_hz: 210.0,
        end_hz: 120.0,
        duration_sec: 0.08,
        amplitude: 0.09,
        waveform,
      }
    "mine_stone" =>
      {
        start_hz: 165.0,
        end_hz: 80.0,
        duration_sec: 0.09,
        amplitude: 0.09,
        waveform,
      }
    "place_block" =>
      {
        start_hz: 180.0,
        end_hz: 250.0,
        duration_sec: 0.06,
        amplitude: 0.08,
        waveform,
      }
    "hurt_impact" =>
      {
        start_hz: 120.0,
        end_hz: 52.0,
        duration_sec: 0.12,
        amplitude: 0.12,
        waveform,
      }
    "combat_swing" =>
      {
        start_hz: 440.0,
        end_hz: 190.0,
        duration_sec: 0.085,
        amplitude: 0.09,
        waveform,
      }
    "combat_glance" =>
      {
        start_hz: 680.0,
        end_hz: 420.0,
        duration_sec: 0.075,
        amplitude: 0.09,
        waveform,
      }
    "eat_food" =>
      {
        start_hz: 380.0,
        end_hz: 260.0,
        duration_sec: 0.09,
        amplitude: 0.07,
        waveform,
      }
    "chest_open" =>
      {
        start_hz: 260.0,
        end_hz: 190.0,
        duration_sec: 0.12,
        amplitude: 0.08,
        waveform,
      }
    "smelt_fire" =>
      {
        start_hz: 240.0,
        end_hz: 360.0,
        duration_sec: 0.16,
        amplitude: 0.07,
        waveform,
      }
    "splash_water" =>
      {
        start_hz: 310.0,
        end_hz: 140.0,
        duration_sec: 0.18,
        amplitude: 0.08,
        waveform,
      }
    "mob_slime" =>
      {
        start_hz: 290.0,
        end_hz: 420.0,
        duration_sec: 0.14,
        amplitude: 0.08,
        waveform,
      }
    "mob_stalker" =>
      {
        start_hz: 110.0,
        end_hz: 70.0,
        duration_sec: 0.22,
        amplitude: 0.09,
        waveform,
      }
    "stalker_telegraph" =>
      {
        start_hz: 165.0,
        end_hz: 310.0,
        duration_sec: 0.26,
        amplitude: 0.11,
        waveform,
      }
    "step_grass" =>
      {
        start_hz: 190.0,
        end_hz: 115.0,
        duration_sec: 0.055,
        amplitude: 0.07,
        waveform,
      }
    "step_stone" =>
      {
        start_hz: 270.0,
        end_hz: 150.0,
        duration_sec: 0.05,
        amplitude: 0.075,
        waveform,
      }
    "step_sand" =>
      {
        start_hz: 340.0,
        end_hz: 210.0,
        duration_sec: 0.06,
        amplitude: 0.07,
        waveform,
      }
    "step_water" =>
      {
        start_hz: 290.0,
        end_hz: 165.0,
        duration_sec: 0.075,
        amplitude: 0.075,
        waveform,
      }
    _ =>
      {
        start_hz: 320.0,
        end_hz: 220.0,
        duration_sec: 0.06,
        amplitude: 0.05,
        waveform,
      }
  }
}

///|
/// Maps `(block_id, in_water)` to one of the 4 material footstep cues:
/// `step_water` (in_water or Water=5),
/// `step_sand` (Sand=4, Snow=23, Sandstone=26, Starlight Sand=27),
/// `step_stone` (Stone=3, Marble=8, Bedrock=12, Cobblestone=13, Coal/Iron/Moonsteel Ore=15..17, Furnace=19),
/// or `step_grass` (Grass=1, Dirt=2, and default — never stone for dirt!).
pub fn footstep_cue_for_block(block_id : Int32, in_water : Bool) -> String {
  if in_water || block_id == 5 {
    "step_water"
  } else {
    match block_id {
      4 | 23 | 26 | 27 => "step_sand"
      3 | 8 | 12 | 13 | 15 | 16 | 17 | 19 => "step_stone"
      1 | 2 | _ => "step_grass"
    }
  }
}

///|
/// Maps broken `block_id` to its mining cue:
/// `mine_crystal` (Glass=9, Lantern=10, Tears Crystal=11, Torch=21),
/// `mine_wood` (Wood=6, Planks=14, Crafting Table=18, Chest=20, Door=22, Silverpine Log=24),
/// or `mine_stone` (default).
pub fn break_cue_for_block(block_id : Int32) -> String {
  match block_id {
    9 | 10 | 11 | 21 => "mine_crystal"
    6 | 14 | 18 | 20 | 22 | 24 => "mine_wood"
    _ => "mine_stone"
  }
}

///|
/// Maps placed `block_id` to `shrine_chime` (Lantern=10, Tears Crystal=11) or `place_block`.
pub fn place_cue_for_block(block_id : Int32) -> String {
  match block_id {
    10 | 11 => "shrine_chime"
    _ => "place_block"
  }
}

///|
/// Maps a unit value `u in [0.0, 1.0]` to footstep pitch jitter in `[0.92, 1.08]`.
/// Non-finite inputs evaluate to neutral `1.0`.
pub fn footstep_pitch_rate(unit_jitter : Double) -> Double {
  let u = if unit_jitter.is_nan() || unit_jitter.is_inf() {
    0.5
  } else {
    clamp_range(unit_jitter, 0.0, 1.0)
  }
  FOOTSTEP_PITCH_MIN + u * FOOTSTEP_PITCH_SPAN
}

///|
/// Minimum millisecond cadence between rate-limited `play_step` footsteps.
pub fn step_interval_ms(in_water : Bool, sprinting : Bool) -> Double {
  if in_water {
    STEP_INTERVAL_WATER_MS
  } else if sprinting {
    STEP_INTERVAL_SPRINT_MS
  } else {
    STEP_INTERVAL_WALK_MS
  }
}

///|
/// Computes `(cue_id, playback_rate, gain_scale)` for landing impact speed and
/// terrain material (`ground_block_id`, `in_water`). Maps dirt/grass cleanly to
/// `step_grass` (never `step_stone` for dirt or grass!) and respects the `0.35`
/// audible floor on positive impacts (`SC2-SFX-001`, `SC2-SFX-005`).
pub fn land_cue_params(
  impact_speed : Double,
  ground_block_id~ : Int32 = 1,
  in_water~ : Bool = false,
) -> (String, Double, Double) {
  let spd = if impact_speed.is_nan() ||
    impact_speed.is_inf() ||
    impact_speed < 0.0 {
    0.0
  } else {
    impact_speed
  }
  if spd > 7.5 {
    ("hurt_impact", 1.0, clamp_range(spd / 14.0, CUE_GAIN_FLOOR, 1.0))
  } else {
    let cue = footstep_cue_for_block(ground_block_id, in_water)
    let scale = if spd <= 0.0 {
      0.0
    } else {
      clamp_range(spd / 9.0, CUE_GAIN_FLOOR, 1.0)
    }
    (cue, 0.85, scale)
  }
}

///|
#derive(Eq, Debug)
pub(all) enum MusicBed {
  Day
  Night
}

///|
pub fn MusicBed::name(self : MusicBed) -> String {
  match self {
    Day => "day"
    Night => "night"
  }
}

///|
pub fn MusicBed::from_tod(tod : Double) -> MusicBed {
  if !tod.is_nan() && !tod.is_inf() && tod >= 0.5 {
    Night
  } else {
    Day
  }
}

///|
#derive(Eq, Debug)
pub(all) enum RampKind {
  Hold
  ExponentialTarget(Double)
  LinearRamp(Double)
}

///|
#derive(Eq, Debug)
pub(all) struct MusicBedCommand {
  active_bed : MusicBed
  music_active : Bool
  day_target : Double
  night_target : Double
  ramp : RampKind
  crossfading_until : Double
  crossfade_started : Bool
  changed : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct VolumeSettings {
  mut master : Double
  mut music : Double
  mut ambience : Double
  mut sfx : Double
}

///|
pub fn VolumeSettings::default() -> VolumeSettings {
  {
    master: DEFAULT_VOL_MASTER,
    music: DEFAULT_VOL_MUSIC,
    ambience: DEFAULT_VOL_AMBIENCE,
    sfx: DEFAULT_VOL_SFX,
  }
}

///|
#derive(Eq, Debug)
pub(all) struct BusGainTargets {
  master : Double
  music : Double
  ambience : Double
  sfx : Double
  tau_sec : Double
}

///|
#derive(Eq, Debug)
pub(all) struct FilterTarget {
  eye_underwater : Bool
  cutoff_hz : Double
  q : Double
  tau_sec : Double
  changed : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct AmbienceInput {
  dist_to_shrine : Double
  is_night : Bool
  eye_in_water : Bool
  player_y : Double
  sky_light : Int32
  active : Bool
}

///|
pub fn AmbienceInput::default() -> AmbienceInput {
  {
    dist_to_shrine: 30.0,
    is_night: false,
    eye_in_water: false,
    player_y: 20.0,
    sky_light: 15,
    active: true,
  }
}

///|
#derive(Eq, Debug)
pub(all) struct AmbienceGainTargets {
  in_cave : Bool
  shrine_proximity : Double
  wind_raw : Double
  cave_raw : Double
  shrine_raw : Double
  wind_gain : Double
  cave_gain : Double
  shrine_gain : Double
  proc_wind_gain : Double
  proc_shrine_gain : Double
  wind_tau_sec : Double
  cave_tau_sec : Double
  shrine_tau_sec : Double
  proc_tau_sec : Double
}

///|
/// Computes looping wind, cave, spatial shrine, and procedural fallback ambience gain targets.
pub fn compute_ambience_targets(
  input : AmbienceInput,
  muted : Bool,
  wind_trim~ : Double = 1.0,
  cave_trim~ : Double = 1.0,
  shrine_trim~ : Double = 1.0,
) -> AmbienceGainTargets {
  // Classify cave strictly by observed overhead skyLight <= 4 (`SC2-OST-001`):
  // never infer cave cover from low elevation alone, and reject missing light (< 0).
  let in_cave = input.sky_light >= 0 && input.sky_light <= CAVE_MAX_SKY_LIGHT
  let dist = if input.dist_to_shrine.is_nan() || input.dist_to_shrine.is_inf() {
    SHRINE_PROXIMITY_RADIUS
  } else if input.dist_to_shrine < 0.0 {
    0.0
  } else {
    input.dist_to_shrine
  }
  let shrine_prox = clamp_range(1.0 - dist / SHRINE_PROXIMITY_RADIUS, 0.0, 1.0)
  let silenced = !input.active || muted

  let wind_raw = if silenced {
    0.0
  } else if in_cave {
    0.08
  } else if input.eye_in_water {
    0.22
  } else if input.is_night {
    0.55
  } else {
    0.85
  }

  let cave_raw = if silenced {
    0.0
  } else if in_cave {
    0.90
  } else {
    0.0
  }

  let shrine_raw = if silenced {
    0.0
  } else {
    shrine_prox * (if input.is_night { 1.0 } else { 0.72 })
  }

  let proc_wind_gain = if silenced {
    0.0
  } else if input.eye_in_water {
    0.04
  } else {
    0.024
  }

  let proc_shrine_gain = if silenced {
    0.0
  } else {
    shrine_prox * shrine_prox * (if input.is_night { 0.022 } else { 0.012 })
  }

  {
    in_cave,
    shrine_proximity: shrine_prox,
    wind_raw,
    cave_raw,
    shrine_raw,
    wind_gain: wind_raw * wind_trim,
    cave_gain: cave_raw * cave_trim,
    shrine_gain: shrine_raw * shrine_trim,
    proc_wind_gain,
    proc_shrine_gain,
    wind_tau_sec: AMBIENCE_WIND_TAU_SEC,
    cave_tau_sec: AMBIENCE_CAVE_TAU_SEC,
    shrine_tau_sec: AMBIENCE_SHRINE_TAU_SEC,
    proc_tau_sec: AMBIENCE_PROC_TAU_SEC,
  }
}

///|
#derive(Eq, Debug)
pub(all) struct CueCommand {
  cue_id : String
  bus : AudioBus
  gain : Double
  playback_rate : Double
  spatial : Bool
  panner : SpatialPannerConfig?
  fallback_tone : ProceduralToneSpec
  duck : DuckPlan
}

///|
#derive(Eq, Debug)
pub(all) enum SfxDisposition {
  RejectedDuplicate
  Played
  Queued
  Expired
  OverflowDropped
}

///|
#derive(Eq, Debug)
pub(all) struct QueuedSfxEvent {
  id : Int
  cue_id : String
  gain_scale : Double
  playback_rate : Double
  pos : Vec3?
  epoch : Int
  enqueued_at_ms : Double
  expires_at_ms : Double
}

///|
#derive(Eq, Debug)
pub(all) struct SfxAdmitResult {
  id : Int
  disposition : SfxDisposition
  command : CueCommand?
  queue_len : Int
}

///|
#derive(Eq, Debug)
pub(all) struct FrameAudioCommands {
  filter : FilterTarget
  music : MusicBedCommand
  ambience : AmbienceGainTargets
  ost_action : OstPlaybackAction
}

///|
/// Stateful pure-MoonBit spatial audio mixer kernel combining bus gain calculation,
/// underwater low-pass state, 4-second dusk/dawn music crossfades, biome/shrine ambience
/// gain curves, footstep accumulation with 4-frame air grace, listener-before-spatial
/// ordering, bounded SFX queue admission, event-driven music ducking, cue planning,
/// and the 10-track OST state machine.
pub(all) struct AudioMixerKernel {
  volumes : VolumeSettings
  mut muted : Bool
  mut eye_underwater : Bool
  cue_meta : Map[String, CueMeta]
  mut music_started : Bool
  mut music_active : Bool
  mut active_music_bed : MusicBed
  mut last_music_crossfade_at : Double
  mut music_crossfading_until : Double
  mut ambience_started : Bool
  mut walk_accum : Double
  mut air_frames : Int
  mut last_step_at_ms : Double
  mut last_cue : String?
  mut events_played : Int32
  mut fallback_count : Int32
  mut unregistered_cue_count : Int32
  mut current_frame : Int
  mut current_epoch : Int
  mut listener_frame : Int
  mut listener_epoch : Int
  mut listener_finite : Bool
  mut listener_writes : Int32
  mut listener_order_violations : Int32
  mut spatial_degraded_count : Int32
  mut last_listener_pose : ListenerPose?
  mut sfx_ctx_running : Bool
  mut sfx_queue_cap : Int
  sfx_queue : Array[QueuedSfxEvent]
  sfx_terminal_ids : Map[Int, Bool]
  mut sfx_dropped_count : Int32
  mut sfx_expired_count : Int32
  mut sfx_played_count : Int32
  mut last_duck_db : Double
  mut rng_state : UInt64
  ost : OstPlaylistState
}

///|
pub fn AudioMixerKernel::new() -> AudioMixerKernel {
  let cue_meta : Map[String, CueMeta] = Map([])
  for c in fallback_manifest_cues() {
    cue_meta[c.id] = c
  }
  {
    volumes: VolumeSettings::default(),
    muted: false,
    eye_underwater: false,
    cue_meta,
    music_started: false,
    music_active: false,
    active_music_bed: Day,
    last_music_crossfade_at: 0.0,
    music_crossfading_until: 0.0,
    ambience_started: false,
    walk_accum: 0.0,
    air_frames: 0,
    last_step_at_ms: 0.0,
    last_cue: None,
    events_played: 0,
    fallback_count: 0,
    unregistered_cue_count: 0,
    current_frame: 0,
    current_epoch: 0,
    listener_frame: -1,
    listener_epoch: -1,
    listener_finite: false,
    listener_writes: 0,
    listener_order_violations: 0,
    spatial_degraded_count: 0,
    last_listener_pose: None,
    sfx_ctx_running: true,
    sfx_queue_cap: SFX_QUEUE_DEFAULT_CAP,
    sfx_queue: [],
    sfx_terminal_ids: Map([]),
    sfx_dropped_count: 0,
    sfx_expired_count: 0,
    sfx_played_count: 0,
    last_duck_db: 0.0,
    rng_state: 0x9E3779B97F4A7C15UL,
    ost: OstPlaylistState::new(),
  }
}

///|
/// Deterministic unit jitter in `[0.0, 1.0)` for pure footstep pitch variation.
pub fn AudioMixerKernel::next_unit_jitter(self : AudioMixerKernel) -> Double {
  let mut x = self.rng_state
  x = x ^ (x >> 12)
  x = x ^ (x << 25)
  x = x ^ (x >> 27)
  self.rng_state = x
  let mixed = (x * 0x2545F4914F6CDD1DUL) >> 40
  mixed.to_double() / 16777216.0
}

///|
/// Registers or updates a manifest cue entry and recomputes its calibrated LUFS trim gain.
pub fn AudioMixerKernel::register_cue(
  self : AudioMixerKernel,
  id : String,
  filename : String,
  category : String,
  kind : String,
  looping : Bool,
  spatial : Bool,
  target_lufs : Double,
  measured_lufs~ : Double? = None,
  true_peak_dbtp~ : Double = -100.0,
) -> CueMeta {
  let meta = CueMeta::new(
    id,
    filename,
    category,
    kind,
    looping,
    spatial,
    target_lufs,
    measured_lufs~,
    true_peak_dbtp~,
  )
  self.cue_meta[id] = meta
  meta
}

///|
pub fn AudioMixerKernel::cue_count(self : AudioMixerKernel) -> Int32 {
  self.cue_meta.length()
}

///|
pub fn AudioMixerKernel::is_registered_cue(
  self : AudioMixerKernel,
  cue_id : String,
) -> Bool {
  self.cue_meta.contains(cue_id)
}

///|
pub fn AudioMixerKernel::cue_trim_gain(
  self : AudioMixerKernel,
  cue_id : String,
) -> Double {
  match self.cue_meta.get(cue_id) {
    Some(meta) => meta.trim_gain
    None => 1.0
  }
}

///|
/// Returns the proved effective percentage `[0..100]` for a bus through
/// `@formal_kernels.effective_volume_pct`.
pub fn AudioMixerKernel::effective_bus_pct(
  self : AudioMixerKernel,
  bus : AudioBus,
) -> Int {
  let raw = match bus {
    Music => self.volumes.music
    Ambience => self.volumes.ambience
    Sfx => self.volumes.sfx
  }
  @formal_kernels.effective_volume_pct(volume_to_pct(raw), self.muted)
}

///|
/// Returns the active pre-limiter headroom plan via `@formal_kernels.headroom_plan`
/// (`pre_limiter_master <= 1.0`, `downstream_boost == 1.0`, `-1.5 dB` threshold, `12:1` ratio).
pub fn AudioMixerKernel::plan_headroom(self : AudioMixerKernel) -> HeadroomPlan {
  let master_pct = @formal_kernels.effective_volume_pct(
    volume_to_pct(self.volumes.master),
    self.muted,
  )
  compute_headroom_plan(master_pct.to_double() / 100.0)
}

///|
pub fn AudioMixerKernel::bus_gain_targets(
  self : AudioMixerKernel,
  tau_sec~ : Double = DEFAULT_BUS_VOL_TAU_SEC,
) -> BusGainTargets {
  let hr = self.plan_headroom()
  let music_val = @formal_kernels.clamp_volume_pct(
    volume_to_pct(self.volumes.music),
  ).to_double() /
    100.0
  let ambience_val = @formal_kernels.clamp_volume_pct(
    volume_to_pct(self.volumes.ambience),
  ).to_double() /
    100.0
  let sfx_val = @formal_kernels.clamp_volume_pct(
    volume_to_pct(self.volumes.sfx),
  ).to_double() /
    100.0
  {
    master: hr.pre_limiter_master,
    music: BUS_BASE_GAIN_MUSIC * music_val,
    ambience: BUS_BASE_GAIN_AMBIENCE * ambience_val,
    sfx: BUS_BASE_GAIN_SFX * sfx_val,
    tau_sec,
  }
}

///|
/// Updates any supplied user volume sliders (clamped through `@formal_kernels.clamp_volume_pct`)
/// and returns the new numeric gain targets for all 4 bus gain nodes.
pub fn AudioMixerKernel::set_volumes(
  self : AudioMixerKernel,
  master~ : Double? = None,
  music~ : Double? = None,
  ambience~ : Double? = None,
  sfx~ : Double? = None,
  tau_sec~ : Double = DEFAULT_BUS_VOL_TAU_SEC,
) -> BusGainTargets {
  match master {
    Some(v) => self.volumes.master = clamp_volume_scalar(v)
    None => ()
  }
  match music {
    Some(v) => self.volumes.music = clamp_volume_scalar(v)
    None => ()
  }
  match ambience {
    Some(v) => self.volumes.ambience = clamp_volume_scalar(v)
    None => ()
  }
  match sfx {
    Some(v) => self.volumes.sfx = clamp_volume_scalar(v)
    None => ()
  }
  self.bus_gain_targets(tau_sec~)
}

///|
pub fn AudioMixerKernel::toggle_mute(
  self : AudioMixerKernel,
  tau_sec~ : Double = DEFAULT_BUS_VOL_TAU_SEC,
) -> BusGainTargets {
  self.muted = !self.muted
  self.bus_gain_targets(tau_sec~)
}

///|
pub fn AudioMixerKernel::set_muted(
  self : AudioMixerKernel,
  muted : Bool,
  tau_sec~ : Double = DEFAULT_BUS_VOL_TAU_SEC,
) -> BusGainTargets {
  self.muted = muted
  self.bus_gain_targets(tau_sec~)
}

///|
pub fn AudioMixerKernel::current_filter_target(
  self : AudioMixerKernel,
) -> FilterTarget {
  {
    eye_underwater: self.eye_underwater,
    cutoff_hz: @formal_kernels.underwater_cutoff_hz(self.eye_underwater).to_double(),
    q: UNDERWATER_FILTER_Q,
    tau_sec: UNDERWATER_RAMP_TAU_SEC,
    changed: false,
  }
}

///|
/// Updates eye-submerged state and emits a `FilterTarget` (`800 Hz` underwater vs `22000 Hz` air)
/// via `@formal_kernels.underwater_cutoff_hz`.
pub fn AudioMixerKernel::set_underwater(
  self : AudioMixerKernel,
  is_eye_underwater : Bool,
) -> FilterTarget {
  let changed = is_eye_underwater != self.eye_underwater
  self.eye_underwater = is_eye_underwater
  {
    eye_underwater: self.eye_underwater,
    cutoff_hz: @formal_kernels.underwater_cutoff_hz(self.eye_underwater).to_double(),
    q: UNDERWATER_FILTER_Q,
    tau_sec: UNDERWATER_RAMP_TAU_SEC,
    changed,
  }
}

///|
pub fn AudioMixerKernel::mark_music_started(
  self : AudioMixerKernel,
  started : Bool,
) -> Unit {
  self.music_started = started
}

///|
pub fn AudioMixerKernel::mark_ambience_started(
  self : AudioMixerKernel,
  started : Bool,
) -> Unit {
  self.ambience_started = started
}

///|
pub fn AudioMixerKernel::record_fallback(self : AudioMixerKernel) -> Unit {
  self.fallback_count = self.fallback_count + 1
}

///|
fn AudioMixerKernel::hold_music_cmd(self : AudioMixerKernel) -> MusicBedCommand {
  let day_trim = self.cue_trim_gain("music_day_meadow")
  let night_trim = self.cue_trim_gain("music_astral_midnight")
  {
    active_bed: self.active_music_bed,
    music_active: self.music_active,
    day_target: if self.music_active && self.active_music_bed == Day {
      day_trim
    } else {
      0.0
    },
    night_target: if self.music_active && self.active_music_bed == Night {
      night_trim
    } else {
      0.0
    },
    ramp: Hold,
    crossfading_until: self.music_crossfading_until,
    crossfade_started: false,
    changed: false,
  }
}

///|
/// Reconciles legacy day/night music bed gains without interrupting an active 4s crossfade.
pub fn AudioMixerKernel::sync_music_gains(
  self : AudioMixerKernel,
  now_sec : Double,
  fade_sec~ : Double = 0.45,
) -> MusicBedCommand {
  if !self.music_started {
    return self.hold_music_cmd()
  }
  if self.music_active && now_sec < self.music_crossfading_until {
    return self.hold_music_cmd()
  }
  let day_trim = self.cue_trim_gain("music_day_meadow")
  let night_trim = self.cue_trim_gain("music_astral_midnight")
  let day_target = if self.music_active && self.active_music_bed == Day {
    day_trim
  } else {
    0.0
  }
  let night_target = if self.music_active && self.active_music_bed == Night {
    night_trim
  } else {
    0.0
  }
  let raw_tau = fade_sec * 0.35
  let tau = if raw_tau < 0.05 { 0.05 } else { raw_tau }
  {
    active_bed: self.active_music_bed,
    music_active: self.music_active,
    day_target,
    night_target,
    ramp: ExponentialTarget(tau),
    crossfading_until: self.music_crossfading_until,
    crossfade_started: false,
    changed: true,
  }
}

///|
/// Smoothly fades out both legacy day/night music beds (e.g. when handing off to rendered OST).
pub fn AudioMixerKernel::fade_out_legacy_beds(
  self : AudioMixerKernel,
  fade_sec~ : Double = 1.8,
) -> MusicBedCommand {
  if !self.music_started {
    return self.hold_music_cmd()
  }
  let raw_tau = fade_sec * 0.35
  let tau = if raw_tau < 0.08 { 0.08 } else { raw_tau }
  {
    active_bed: self.active_music_bed,
    music_active: self.music_active,
    day_target: 0.0,
    night_target: 0.0,
    ramp: ExponentialTarget(tau),
    crossfading_until: self.music_crossfading_until,
    crossfade_started: false,
    changed: true,
  }
}

///|
/// Transitions from title/menu into active gameplay at `tod`.
pub fn AudioMixerKernel::start_playing(
  self : AudioMixerKernel,
  tod : Double,
  now_sec : Double,
) -> (MusicBedCommand, OstPlaybackAction) {
  self.music_active = true
  self.ost.preview_active = false
  self.active_music_bed = MusicBed::from_tod(tod)
  if self.ost.using_album_audio() {
    let ost_act = self.ost.issue_owned_play(self.ost.current_track_id, 1.0)
    let music_cmd = match self.ost.active_playing_id {
      Some(_) => self.hold_music_cmd()
      None => self.sync_music_gains(now_sec, fade_sec=0.35)
    }
    (music_cmd, ost_act)
  } else {
    (self.sync_music_gains(now_sec, fade_sec=0.35), NoChange)
  }
}

///|
/// Drives the 4-second dusk/dawn linear crossfade between `music_day_meadow` and
/// `music_astral_midnight`, pause/resume restoration, and low-gain self-heal recovery.
pub fn AudioMixerKernel::update_music(
  self : AudioMixerKernel,
  tod : Double,
  active : Bool,
  now_sec : Double,
  current_day_gain~ : Double = 1.0,
  current_night_gain~ : Double = 1.0,
) -> MusicBedCommand {
  let desired_bed = MusicBed::from_tod(tod)
  let was_active = self.music_active
  self.music_active = active

  if !self.music_started {
    self.active_music_bed = desired_bed
    return self.hold_music_cmd()
  }

  if !self.music_active {
    self.music_crossfading_until = 0.0
    return {
      active_bed: self.active_music_bed,
      music_active: false,
      day_target: 0.0,
      night_target: 0.0,
      ramp: ExponentialTarget(0.25),
      crossfading_until: 0.0,
      crossfade_started: false,
      changed: true,
    }
  }

  // Resuming from title/pause -> active gameplay immediately restores the active bed.
  if !was_active {
    self.active_music_bed = desired_bed
    self.music_crossfading_until = 0.0
    return self.sync_music_gains(now_sec, fade_sec=0.6)
  }

  let day_trim = self.cue_trim_gain("music_day_meadow")
  let night_trim = self.cue_trim_gain("music_astral_midnight")

  if desired_bed != self.active_music_bed {
    self.active_music_bed = desired_bed
    self.last_music_crossfade_at = now_sec
    self.music_crossfading_until = now_sec + MUSIC_CROSSFADE_SEC
    let to_day = desired_bed == Day
    return {
      active_bed: desired_bed,
      music_active: true,
      day_target: if to_day {
        day_trim
      } else {
        0.0
      },
      night_target: if to_day {
        0.0
      } else {
        night_trim
      },
      ramp: LinearRamp(MUSIC_CROSSFADE_SEC),
      crossfading_until: self.music_crossfading_until,
      crossfade_started: true,
      changed: true,
    }
  }

  // Self-heal if audio context resumed after pause left the active bed near zero.
  if now_sec >= self.music_crossfading_until {
    let active_gain = if desired_bed == Day {
      current_day_gain
    } else {
      current_night_gain
    }
    let active_trim = if desired_bed == Day { day_trim } else { night_trim }
    if active_gain < active_trim * 0.5 {
      return self.sync_music_gains(now_sec, fade_sec=0.45)
    }
  }

  self.hold_music_cmd()
}

///|
/// Explicitly pauses gameplay audio: cancels crossfade, fades beds/OST to zero,
/// zeroes ambience targets, and clears footstep stride accumulation.
pub fn AudioMixerKernel::pause(
  self : AudioMixerKernel,
  now_sec : Double,
) -> (MusicBedCommand, OstPlaybackAction, AmbienceGainTargets) {
  self.walk_accum = 0.0
  self.air_frames = 0
  let music_cmd = self.update_music(
    if self.active_music_bed == Night {
      0.75
    } else {
      0.25
    },
    false,
    now_sec,
  )
  let ost_act : OstPlaybackAction = if self.ost.using_album_audio() &&
    !self.ost.preview_active {
    FadeOutOst(tau_sec=0.25, fade_legacy_sec=0.6)
  } else {
    NoChange
  }
  let amb = compute_ambience_targets(
    { ..AmbienceInput::default(), active: false, },
    self.muted,
    wind_trim=self.cue_trim_gain("amb_wind_meadow"),
    cave_trim=self.cue_trim_gain("amb_cave_depths"),
    shrine_trim=self.cue_trim_gain("amb_shrine_hum"),
  )
  (music_cmd, ost_act, amb)
}

///|
/// Resumes gameplay audio from pause/title, restoring music bed/OST and ambience targets.
pub fn AudioMixerKernel::resume_playback(
  self : AudioMixerKernel,
  tod : Double,
  now_sec : Double,
  ambience_input~ : AmbienceInput = AmbienceInput::default(),
) -> (MusicBedCommand, OstPlaybackAction, AmbienceGainTargets) {
  self.ost.preview_active = false
  let ost_act : OstPlaybackAction = if self.ost.using_album_audio() {
    self.ost.issue_owned_play(self.ost.current_track_id, 2.0)
  } else {
    NoChange
  }
  let music_cmd = if self.ost.using_album_audio() &&
    self.ost.active_playing_id is Some(_) {
    self.music_active = true
    self.hold_music_cmd()
  } else {
    self.update_music(tod, true, now_sec)
  }
  let amb = compute_ambience_targets(
    { ..ambience_input, active: true, },
    self.muted,
    wind_trim=self.cue_trim_gain("amb_wind_meadow"),
    cave_trim=self.cue_trim_gain("amb_cave_depths"),
    shrine_trim=self.cue_trim_gain("amb_shrine_hum"),
  )
  (music_cmd, ost_act, amb)
}

///|
/// Per-frame ambience, underwater filter, legacy music crossfade, and 10-track OST update.
pub fn AudioMixerKernel::update_ambient(
  self : AudioMixerKernel,
  ambience : AmbienceInput,
  ost_ctx : OstAdaptiveContext,
  now_sec : Double,
  now_ms : Double,
  current_day_gain~ : Double = 1.0,
  current_night_gain~ : Double = 1.0,
) -> FrameAudioCommands {
  let filter = self.set_underwater(ambience.eye_in_water)
  let ost_action = self.ost.update(ost_ctx, now_ms)

  let fallback_tod = match ost_ctx.tod {
    Some(t) => t
    None => if ambience.is_night { 0.75 } else { 0.25 }
  }

  let music = if self.ost.using_album_audio() {
    if ambience.active || self.ost.preview_active {
      // Zero-silence bridge: keep legacy day/night bed playing until OST buffer starts.
      match self.ost.active_playing_id {
        None =>
          self.update_music(
            fallback_tod,
            true,
            now_sec,
            current_day_gain~,
            current_night_gain~,
          )
        Some(_) => {
          self.music_active = ambience.active
          self.hold_music_cmd()
        }
      }
    } else {
      self.music_active = false
      self.fade_out_legacy_beds(fade_sec=0.6)
    }
  } else if !ambience.active && self.ost.preview_active {
    let preview_tod = match self.ost.current_track_meta() {
      Some(tr) => if tr.fallback_bed == Night { 0.75 } else { 0.25 }
      None => 0.25
    }
    self.update_music(
      preview_tod,
      true,
      now_sec,
      current_day_gain~,
      current_night_gain~,
    )
  } else {
    self.update_music(
      fallback_tod,
      ambience.active,
      now_sec,
      current_day_gain~,
      current_night_gain~,
    )
  }

  let amb_targets = compute_ambience_targets(
    ambience,
    self.muted,
    wind_trim=self.cue_trim_gain("amb_wind_meadow"),
    cave_trim=self.cue_trim_gain("amb_cave_depths"),
    shrine_trim=self.cue_trim_gain("amb_shrine_hum"),
  )

  { filter, music, ambience: amb_targets, ost_action, }
}

///|
/// Advances the active audio frame counter (and optionally ownership epoch) before
/// listener publication and spatial cue planning (`SC2-SFX-006`).
pub fn AudioMixerKernel::begin_frame(
  self : AudioMixerKernel,
  frame : Int,
  epoch~ : Int? = None,
) -> Unit {
  self.current_frame = frame
  match epoch {
    Some(e) => self.current_epoch = e
    None => ()
  }
}

///|
/// Advances the audio ownership epoch (e.g. on world start, respawn, or teleport),
/// requiring a fresh `update_listener` write before remote spatial cues are emitted.
pub fn AudioMixerKernel::bump_epoch(self : AudioMixerKernel) -> Int {
  self.current_epoch = self.current_epoch + 1
  self.current_epoch
}

///|
/// Publishes the current-frame listener pose and records validity for
/// `@formal_kernels.listener_sync_valid`. Non-finite coordinates mark the listener
/// invalid without coercing `NaN` to `(0, 0, 0)`.
pub fn AudioMixerKernel::update_listener(
  self : AudioMixerKernel,
  x : Double,
  eye_y : Double,
  z : Double,
  yaw : Double,
  pitch : Double,
  frame~ : Int? = None,
  epoch~ : Int? = None,
) -> (ListenerPose, Bool) {
  match frame {
    Some(f) => self.current_frame = f
    None => ()
  }
  match epoch {
    Some(e) => self.current_epoch = e
    None => ()
  }
  let pose = compute_listener_pose(x, eye_y, z, yaw, pitch)
  let valid = is_finite_double(x) &&
    is_finite_double(eye_y) &&
    is_finite_double(z) &&
    is_finite_double(yaw) &&
    is_finite_double(pitch) &&
    validate_listener_pose(pose)
  if valid {
    self.listener_frame = self.current_frame
    self.listener_epoch = self.current_epoch
    self.listener_finite = true
    self.listener_writes = self.listener_writes + 1
    self.last_listener_pose = Some(pose)
  } else {
    self.listener_finite = false
  }
  (pose, valid)
}

///|
/// Updates independent Web Audio SFX context readiness (`SC2-SFX-004`, `SC2-SFX-007`).
pub fn AudioMixerKernel::set_sfx_context_running(
  self : AudioMixerKernel,
  running : Bool,
) -> Unit {
  self.sfx_ctx_running = running
}

///|
/// Configures the bounded SFX queue capacity (clamped to `>= 1`).
pub fn AudioMixerKernel::set_sfx_queue_cap(
  self : AudioMixerKernel,
  cap : Int,
) -> Unit {
  self.sfx_queue_cap = if cap < 1 { 1 } else { cap }
}

///|
fn AudioMixerKernel::is_event_queued(
  self : AudioMixerKernel,
  event_id : Int,
) -> Bool {
  for ev in self.sfx_queue {
    if ev.id == event_id {
      return true
    }
  }
  false
}

///|
/// Admits a sequenced SFX event through `@formal_kernels.sfx_queue_step`,
/// enforcing bounded queue capacity, single terminal disposition per event ID,
/// explicit expiry/overflow accounting, and non-blocking queuing while the Web Audio
/// context is resuming (`SC2-SFX-004`).
pub fn AudioMixerKernel::admit_sfx_event(
  self : AudioMixerKernel,
  event_id : Int,
  cue_id : String,
  now_ms : Double,
  ctx_running~ : Bool? = None,
  expires_at_ms~ : Double? = None,
  gain_scale~ : Double = 1.0,
  playback_rate~ : Double = 1.0,
  pos~ : Vec3? = None,
) -> SfxAdmitResult {
  let running = match ctx_running {
    Some(r) => r
    None => self.sfx_ctx_running
  }
  let exp_ms = match expires_at_ms {
    Some(e) => e
    None => now_ms + SFX_EVENT_TTL_MS
  }
  let already_terminal = self.sfx_terminal_ids.contains(event_id) ||
    self.is_event_queued(event_id)
  let expired = is_finite_double(now_ms) &&
    is_finite_double(exp_ms) &&
    now_ms > exp_ms
  let (_next_len, disp_code) = @formal_kernels.sfx_queue_step(
    self.sfx_queue.length(),
    self.sfx_queue_cap,
    running,
    expired,
    already_terminal,
  )
  match disp_code {
    0 =>
      {
        id: event_id,
        disposition: RejectedDuplicate,
        command: None,
        queue_len: self.sfx_queue.length(),
      }
    1 => {
      self.sfx_terminal_ids[event_id] = true
      let cmd = self.plan_cue(cue_id, gain_scale~, playback_rate~, pos~)
      if cmd is Some(_) {
        self.sfx_played_count = self.sfx_played_count + 1
      }
      {
        id: event_id,
        disposition: Played,
        command: cmd,
        queue_len: self.sfx_queue.length(),
      }
    }
    2 => {
      self.sfx_queue.push({
        id: event_id,
        cue_id,
        gain_scale,
        playback_rate,
        pos,
        epoch: self.current_epoch,
        enqueued_at_ms: now_ms,
        expires_at_ms: exp_ms,
      })
      {
        id: event_id,
        disposition: Queued,
        command: None,
        queue_len: self.sfx_queue.length(),
      }
    }
    3 => {
      self.sfx_terminal_ids[event_id] = true
      self.sfx_expired_count = self.sfx_expired_count + 1
      {
        id: event_id,
        disposition: Expired,
        command: None,
        queue_len: self.sfx_queue.length(),
      }
    }
    _ => {
      self.sfx_terminal_ids[event_id] = true
      self.sfx_dropped_count = self.sfx_dropped_count + 1
      {
        id: event_id,
        disposition: OverflowDropped,
        command: None,
        queue_len: self.sfx_queue.length(),
      }
    }
  }
}

///|
/// Drains queued SFX events once the Web Audio context resumes (or purges expired
/// and stale-epoch events while suspended), routing every transition through
/// `@formal_kernels.sfx_queue_step` so stale combat cues never burst after unlock.
/// Any cue ID listed in `pending_cues_csv` (still actively decoding, not yet ready
/// or failed) remains queued under its ORIGINAL `id` and IMMUTABLE `expires_at_ms`
/// deadline without being marked `Played` or refreshed (`SOL-R3-02`).
pub fn AudioMixerKernel::drain_sfx_queue(
  self : AudioMixerKernel,
  now_ms : Double,
  ctx_running~ : Bool? = None,
  pending_cues_csv~ : String = "",
) -> Array[SfxAdmitResult] {
  let running = match ctx_running {
    Some(r) => r
    None => self.sfx_ctx_running
  }
  let pending_set : Map[String, Bool] = Map([])
  if pending_cues_csv.length() > 0 {
    for part in pending_cues_csv.split(",") {
      let s = part.to_owned()
      if s.length() > 0 {
        pending_set[s] = true
      }
    }
  }
  let results : Array[SfxAdmitResult] = []
  let kept : Array[QueuedSfxEvent] = []
  for ev in self.sfx_queue {
    let stale_epoch = ev.epoch != self.current_epoch
    let expired = stale_epoch ||
      (is_finite_double(now_ms) &&
      is_finite_double(ev.expires_at_ms) &&
      now_ms > ev.expires_at_ms)
    let already_terminal = self.sfx_terminal_ids.contains(ev.id)
    let waiting_decode = !expired &&
      !already_terminal &&
      pending_set.contains(ev.cue_id)
    if waiting_decode {
      // Keep original ID and immutable absolute deadline while decode is still in flight.
      kept.push(ev)
    } else if running {
      let (_n, code) = @formal_kernels.sfx_queue_step(
        0,
        self.sfx_queue_cap,
        true,
        expired,
        already_terminal,
      )
      match code {
        0 =>
          results.push({
            id: ev.id,
            disposition: RejectedDuplicate,
            command: None,
            queue_len: kept.length(),
          })
        1 => {
          self.sfx_terminal_ids[ev.id] = true
          let cmd = self.plan_cue(
            ev.cue_id,
            gain_scale=ev.gain_scale,
            playback_rate=ev.playback_rate,
            pos=ev.pos,
          )
          if cmd is Some(_) {
            self.sfx_played_count = self.sfx_played_count + 1
          }
          results.push({
            id: ev.id,
            disposition: Played,
            command: cmd,
            queue_len: kept.length(),
          })
        }
        _ => {
          self.sfx_terminal_ids[ev.id] = true
          self.sfx_expired_count = self.sfx_expired_count + 1
          results.push({
            id: ev.id,
            disposition: Expired,
            command: None,
            queue_len: kept.length(),
          })
        }
      }
    } else if expired {
      let (_n, code) = @formal_kernels.sfx_queue_step(
        kept.length(),
        self.sfx_queue_cap,
        false,
        true,
        already_terminal,
      )
      if code == 3 {
        self.sfx_terminal_ids[ev.id] = true
        self.sfx_expired_count = self.sfx_expired_count + 1
        results.push({
          id: ev.id,
          disposition: Expired,
          command: None,
          queue_len: kept.length(),
        })
      } else {
        results.push({
          id: ev.id,
          disposition: RejectedDuplicate,
          command: None,
          queue_len: kept.length(),
        })
      }
    } else {
      kept.push(ev)
    }
  }
  self.sfx_queue.clear()
  for ev in kept {
    self.sfx_queue.push(ev)
  }
  results
}

///|
/// Plans a named cue playback command through the closed 26-cue registry with
/// sign-correct LUFS trim gain, bus routing, listener-before-spatial epoch &
/// coordinate validation (`equalpower` panning for remote cues; non-spatial for
/// player-origin cues or invalid poses), event-driven `-3.0 dB` ducking plan,
/// and procedural fallback tone spec. Returns `None` while muted or unregistered.
pub fn AudioMixerKernel::plan_cue(
  self : AudioMixerKernel,
  cue_id : String,
  gain_scale~ : Double = 1.0,
  playback_rate~ : Double = 1.0,
  pos~ : Vec3? = None,
) -> CueCommand? {
  if self.muted {
    return None
  }
  let meta = match self.cue_meta.get(cue_id) {
    Some(m) => m
    None => {
      self.unregistered_cue_count = self.unregistered_cue_count + 1
      return None
    }
  }
  let bus = meta.bus
  let trim = meta.trim_gain
  let cue_spatial = meta.spatial
  let rate = if !is_finite_double(playback_rate) {
    1.0
  } else {
    playback_rate
  }
  let scale = if !is_finite_double(gain_scale) { 1.0 } else { gain_scale }
  let player_origin = is_player_origin_cue(cue_id) || !cue_spatial
  let (spatial, panner) = match pos {
    Some(p) =>
      if player_origin {
        let (use_spatial, _) = @formal_kernels.listener_sync_valid(
          self.listener_frame,
          self.current_frame,
          self.listener_epoch,
          self.current_epoch,
          self.listener_finite,
          true,
          true,
        )
        (use_spatial, None)
      } else {
        let cfg = default_panner_config(p)
        let source_valid = validate_panner_config(cfg)
        let (use_spatial, valid_order) = @formal_kernels.listener_sync_valid(
          self.listener_frame,
          self.current_frame,
          self.listener_epoch,
          self.current_epoch,
          self.listener_finite,
          source_valid,
          false,
        )
        if use_spatial && valid_order {
          (true, Some(cfg))
        } else {
          if self.listener_frame != self.current_frame ||
            self.listener_epoch != self.current_epoch {
            self.listener_order_violations = self.listener_order_violations + 1
          }
          self.spatial_degraded_count = self.spatial_degraded_count + 1
          (false, None)
        }
      }
    None => {
      let (use_spatial, _) = @formal_kernels.listener_sync_valid(
        self.listener_frame,
        self.current_frame,
        self.listener_epoch,
        self.current_epoch,
        self.listener_finite,
        false,
        player_origin,
      )
      (use_spatial, None)
    }
  }
  let duck = duck_plan_for_cue(cue_id)
  if duck.active {
    self.last_duck_db = duck.gain_db
  }
  // Authoritative single-path gain: sign-correct LUFS trim * scale, calibrated
  // foreground floor for footstep/mining/combat, capped by per-cue -1.5 dBTP ceiling.
  let mut final_gain = trim * scale
  if is_ducking_cue(cue_id) ||
    meta.category == "footstep" ||
    meta.category == "mining" ||
    meta.category == "combat" {
    if final_gain < CUE_GAIN_FLOOR {
      final_gain = CUE_GAIN_FLOOR
    }
  }
  if final_gain > meta.max_peak_gain {
    final_gain = meta.max_peak_gain
  }
  if final_gain < 0.02 {
    final_gain = 0.02
  }
  self.last_cue = Some(cue_id)
  self.events_played = self.events_played + 1
  Some({
    cue_id,
    bus,
    gain: final_gain,
    playback_rate: rate,
    spatial,
    panner,
    fallback_tone: procedural_fallback_tone(cue_id),
    duck,
  })
}

///|
/// Plans a queued engine frame event (`mc_audio_events`), applying footstep pitch jitter
/// automatically whenever `cue_id` starts with `"step_"`.
pub fn AudioMixerKernel::plan_frame_event(
  self : AudioMixerKernel,
  cue_id : String,
  pos~ : Vec3? = None,
  unit_jitter~ : Double? = None,
) -> CueCommand? {
  let rate = if cue_id.has_prefix("step_") {
    let u = match unit_jitter {
      Some(v) => v
      None => self.next_unit_jitter()
    }
    footstep_pitch_rate(u)
  } else {
    1.0
  }
  self.plan_cue(cue_id, playback_rate=rate, pos~)
}

///|
/// Accumulates horizontal travel distance via `@formal_kernels.step_footstep_with_grace`
/// with a 4-frame airborne grace window (retaining stride across 1-block step-downs
/// and resetting on sustained airborne/flying state) and emits a material footstep cue
/// every `1.65` blocks with `[0.92, 1.08]` pitch jitter and `FOOTSTEP_GAIN = 0.80`.
pub fn AudioMixerKernel::update_footsteps(
  self : AudioMixerKernel,
  horiz_dist : Double,
  in_water~ : Bool = false,
  on_ground~ : Bool = true,
  flying~ : Bool = false,
  ground_block_id~ : Int32 = 1,
  active~ : Bool = true,
  unit_jitter~ : Double? = None,
) -> CueCommand? {
  let accum_mm = clamp_int(
    @math.round(self.walk_accum * 1000.0).to_int(),
    0,
    1649,
  )
  let d = if !is_finite_double(horiz_dist) || horiz_dist < 0.0 {
    0.0
  } else {
    clamp_range(horiz_dist, 0.0, 100.0)
  }
  let dist_mm = @math.round(d * 1000.0).to_int()
  let (next_accum_mm, next_air_frames, fired) = @formal_kernels.step_footstep_with_grace(
    accum_mm,
    dist_mm,
    self.air_frames,
    active,
    on_ground,
    in_water,
    flying,
  )
  self.walk_accum = next_accum_mm.to_double() / 1000.0
  self.air_frames = next_air_frames
  if !fired {
    return None
  }
  let cue_id = footstep_cue_for_block(ground_block_id, in_water)
  let u = match unit_jitter {
    Some(v) => v
    None => self.next_unit_jitter()
  }
  let rate = footstep_pitch_rate(u)
  self.plan_cue(cue_id, playback_rate=rate, gain_scale=FOOTSTEP_GAIN)
}

///|
/// Rate-limited footstep trigger (`390 ms` water, `250 ms` sprinting, `330 ms` walking),
/// advancing stride directly through `@formal_kernels.step_footstep_stride`.
pub fn AudioMixerKernel::play_step(
  self : AudioMixerKernel,
  now_ms : Double,
  in_water~ : Bool = false,
  sprinting~ : Bool = false,
  ground_block_id~ : Int32 = 1,
  unit_jitter~ : Double? = None,
) -> CueCommand? {
  let interval = step_interval_ms(in_water, sprinting)
  if now_ms - self.last_step_at_ms < interval {
    return None
  }
  self.last_step_at_ms = now_ms
  let accum_mm = clamp_int(
    @math.round(self.walk_accum * 1000.0).to_int(),
    0,
    1649,
  )
  let (next_accum_mm, fired) = @formal_kernels.step_footstep_stride(
    accum_mm, 1650, true, true, in_water, false,
  )
  self.walk_accum = next_accum_mm.to_double() / 1000.0
  self.air_frames = 0
  if !fired {
    return None
  }
  let cue_id = footstep_cue_for_block(ground_block_id, in_water)
  let u = match unit_jitter {
    Some(v) => v
    None => self.next_unit_jitter()
  }
  let rate = footstep_pitch_rate(u)
  self.plan_cue(cue_id, playback_rate=rate, gain_scale=FOOTSTEP_GAIN)
}

///|
pub fn AudioMixerKernel::plan_break(
  self : AudioMixerKernel,
  block_id : Int32,
  pos~ : Vec3? = None,
  gain_scale~ : Double = 1.0,
) -> CueCommand? {
  self.plan_cue(break_cue_for_block(block_id), gain_scale~, pos~)
}

///|
pub fn AudioMixerKernel::plan_place(
  self : AudioMixerKernel,
  block_id : Int32,
  pos~ : Vec3? = None,
) -> CueCommand? {
  self.plan_cue(place_cue_for_block(block_id), pos~)
}

///|
pub fn AudioMixerKernel::plan_splash(
  self : AudioMixerKernel,
  entering~ : Bool = true,
  pos~ : Vec3? = None,
) -> CueCommand? {
  if !entering {
    return None
  }
  self.plan_cue("splash_water", pos~)
}

///|
pub fn AudioMixerKernel::plan_land(
  self : AudioMixerKernel,
  impact_speed~ : Double = 5.0,
  ground_block_id~ : Int32 = 1,
  in_water~ : Bool = false,
) -> CueCommand? {
  let (cue_id, rate, scale) = land_cue_params(
    impact_speed,
    ground_block_id~,
    in_water~,
  )
  self.plan_cue(cue_id, playback_rate=rate, gain_scale=scale)
}

///|
pub fn AudioMixerKernel::plan_combat_swing(
  self : AudioMixerKernel,
) -> CueCommand? {
  self.plan_cue("combat_swing")
}

///|
pub fn AudioMixerKernel::plan_combat_glance(
  self : AudioMixerKernel,
) -> CueCommand? {
  self.plan_cue("combat_glance")
}

///|
pub fn AudioMixerKernel::plan_stalker_telegraph(
  self : AudioMixerKernel,
  pos~ : Vec3? = None,
) -> CueCommand? {
  self.plan_cue("stalker_telegraph", pos~)
}

///|
pub fn AudioMixerKernel::plan_slot(self : AudioMixerKernel) -> CueCommand? {
  self.plan_cue("ui_click", gain_scale=1.45)
}

///|
pub fn AudioMixerKernel::plan_ui_click(self : AudioMixerKernel) -> CueCommand? {
  self.plan_cue("ui_click", gain_scale=1.45)
}

///|
pub fn AudioMixerKernel::plan_craft(self : AudioMixerKernel) -> CueCommand? {
  self.plan_cue("craft_anvil")
}

///|
pub fn AudioMixerKernel::plan_chest_open(
  self : AudioMixerKernel,
  pos~ : Vec3? = None,
) -> CueCommand? {
  self.plan_cue("chest_open", pos~)
}

///|
pub fn AudioMixerKernel::plan_smelt(
  self : AudioMixerKernel,
  pos~ : Vec3? = None,
) -> CueCommand? {
  self.plan_cue("smelt_fire", pos~)
}

///|
pub fn AudioMixerKernel::plan_eat(self : AudioMixerKernel) -> CueCommand? {
  self.plan_cue("eat_food")
}

///|
pub fn AudioMixerKernel::plan_hurt(self : AudioMixerKernel) -> CueCommand? {
  self.plan_cue("hurt_impact")
}

///|
pub fn AudioMixerKernel::plan_shrine_chime(
  self : AudioMixerKernel,
  pos~ : Vec3? = None,
) -> CueCommand? {
  let target_pos = match pos {
    Some(p) => Some(p)
    None => Some(shrine_pos())
  }
  self.plan_cue("shrine_chime", pos=target_pos)
}

///|
pub fn AudioMixerKernel::plan_toggle_time(
  self : AudioMixerKernel,
  is_midnight : Bool,
  now_sec : Double,
  current_day_gain~ : Double = 1.0,
  current_night_gain~ : Double = 1.0,
) -> (MusicBedCommand, CueCommand?) {
  let target_tod = if is_midnight { 0.75 } else { 0.25 }
  // When the 10-track OST owns the music bus, NEVER raise legacy beds underneath it.
  // Otherwise (legacy-only fallback), run the 4s day/night bed crossfade as before.
  let music_cmd = if self.ost.using_album_audio() {
    self.active_music_bed = MusicBed::from_tod(target_tod)
    self.hold_music_cmd()
  } else {
    self.update_music(
      target_tod,
      true,
      now_sec,
      current_day_gain~,
      current_night_gain~,
    )
  }
  // Non-spatial confirmation chime so Day/Night toggle is clearly audible anywhere in the world.
  let chime = match self.plan_cue("shrine_chime", pos=None, gain_scale=0.65) {
    Some(c) => Some({ ..c, spatial: false, panner: None })
    None => None
  }
  (music_cmd, chime)
}
