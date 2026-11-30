///|
/// Pure-MoonBit 10-track OST adaptive & album anti-churn director ("The Silk of Seven Stars").
/// Wires Z3-proved `@formal_kernels` contracts for track wrapping/stepping,
/// 20s standard / 8s urgent post-commit dwell, 6s continuous confirmation, rolling 60s
/// churn caps (<=3 adaptive, <=2 non-urgent biome), single-flight transition attempts,
/// sky-light cave classification (`sky_light <= 4`), equal-power crossfade weights,
/// and signed LUFS trim calibration.

///|
pub const OST_ALBUM_TITLE : String = "The Silk of Seven Stars"

///|
pub const OST_ALBUM_SUBTITLE : String = "Ten Luminous Chapters from Selûne's Living Dream"

///|
pub const OST_DEFAULT_TRACK_ID : String = "ost_02_sunlit_moonmeadow"

///|
pub const OST_URGENT_TRACK_ID : String = "ost_09_ripples_at_the_edge_of_sleep"

///|
pub const OST_TRACK_COUNT : Int32 = 10

///|
/// Minimum post-commit dwell for standard adaptive OST replacements (20 s > 4.0 s fade).
pub const OST_DWELL_STANDARD_MS : Double = 20000.0

///|
/// Minimum post-commit dwell for urgent adaptive OST replacements (8 s > 4.0 s fade).
pub const OST_DWELL_URGENT_MS : Double = 8000.0

///|
/// Continuous candidate confirmation window before admitting an adaptive switch (6 s).
pub const OST_CONFIRM_MS : Double = 6000.0

///|
/// Rolling churn accounting window length (60 s).
pub const OST_CHURN_WINDOW_MS : Double = 60000.0

///|
/// Maximum committed adaptive switches allowed in any rolling 60 s window.
pub const OST_CHURN_MAX_ADAPTIVE_60S : Int32 = 3

///|
/// Maximum committed non-urgent biome switches allowed in any rolling 60 s window.
pub const OST_CHURN_MAX_BIOME_60S : Int32 = 2

///|
/// Maximum overhead `sky_light` level (inclusive) classifying an OST cave context.
pub const OST_CAVE_MAX_SKY_LIGHT : Int32 = 4

///|
/// Retained aliases matching the anti-churn dwell timing for backwards compatibility.
pub const OST_HYSTERESIS_NORMAL_MS : Double = 20000.0

///|
pub const OST_HYSTERESIS_URGENT_MS : Double = 8000.0

///|
pub const OST_TRIM_REF_LUFS : Double = -21.0

///|
pub const OST_TRIM_SCALE : Double = 0.92

///|
pub const OST_TRIM_MIN : Double = 0.35

///|
pub const OST_TRIM_MAX : Double = 1.15

///|
pub const OST_DEFAULT_LUFS : Double = -18.5

///|
pub const OST_MIN_CROSSFADE_SEC : Double = 0.35

///|
pub const OST_HANDOFF_CROSSFADE_SEC : Double = 4.0

///|
pub const OST_ALBUM_SELECT_CROSSFADE_SEC : Double = 1.6

///|
pub const OST_URGENT_CROSSFADE_SEC : Double = 2.4

///|
pub const OST_DEFAULT_CROSSFADE_SEC : Double = 4.0

///|
#derive(Eq, Debug)
pub(all) enum OstMode {
  Adaptive
  Album
}

///|
pub fn OstMode::name(self : OstMode) -> String {
  match self {
    Adaptive => "adaptive"
    Album => "album"
  }
}

///|
pub fn OstMode::from_name(name : String) -> OstMode {
  if name == "album" {
    Album
  } else {
    Adaptive
  }
}

///|
#derive(Eq, Debug)
pub(all) struct OstTrackMeta {
  track_number : Int32
  id : String
  title : String
  key_mode : String
  looping : Bool
  target_lufs : Double
  fallback_bed : MusicBed
}

///|
/// Built-in 10-track catalog for "The Silk of Seven Stars" matching `ost-album-sheet.json`.
pub fn default_ost_tracks() -> Array[OstTrackMeta] {
  [
    {
      track_number: 1,
      id: "ost_01_awakening_in_the_dream",
      title: "Awakening in the Dream (A Fold in the Silver Mist)",
      key_mode: "D Lydian",
      looping: false,
      target_lufs: -18.5,
      fallback_bed: Day,
    },
    {
      track_number: 2,
      id: "ost_02_sunlit_moonmeadow",
      title: "Sunlit Moonmeadow",
      key_mode: "G Ionian",
      looping: true,
      target_lufs: -18.2,
      fallback_bed: Day,
    },
    {
      track_number: 3,
      id: "ost_03_silverpine_highlands",
      title: "Silverpine Highlands",
      key_mode: "E Dorian",
      looping: true,
      target_lufs: -18.6,
      fallback_bed: Day,
    },
    {
      track_number: 4,
      id: "ost_04_starlight_canyon",
      title: "Starlight Canyon",
      key_mode: "A Mixolydian",
      looping: true,
      target_lufs: -18.3,
      fallback_bed: Day,
    },
    {
      track_number: 5,
      id: "ost_05_caverns_of_liquid_starlight",
      title: "Caverns of Liquid Starlight",
      key_mode: "B Aeolian",
      looping: true,
      target_lufs: -18.9,
      fallback_bed: Night,
    },
    {
      track_number: 6,
      id: "ost_06_hands_of_silverfire",
      title: "Hands of Silverfire (The Co-Dreamer)",
      key_mode: "D Ionian",
      looping: true,
      target_lufs: -18.2,
      fallback_bed: Day,
    },
    {
      track_number: 7,
      id: "ost_07_turning_of_the_eight_moons",
      title: "Turning of the Eight Moons",
      key_mode: "A Dorian",
      looping: true,
      target_lufs: -18.5,
      fallback_bed: Night,
    },
    {
      track_number: 8,
      id: "ost_08_astral_midnight",
      title: "Astral Midnight",
      key_mode: "E Aeolian",
      looping: true,
      target_lufs: -18.9,
      fallback_bed: Night,
    },
    {
      track_number: 9,
      id: "ost_09_ripples_at_the_edge_of_sleep",
      title: "Ripples at the Edge of Sleep",
      key_mode: "B Phrygian",
      looping: true,
      target_lufs: -18.7,
      fallback_bed: Night,
    },
    {
      track_number: 10,
      id: "ost_10_silver_dawn",
      title: "Silver Dawn (The Dream Endures)",
      key_mode: "D Lydian",
      looping: false,
      target_lufs: -18.2,
      fallback_bed: Day,
    },
  ]
}

///|
fn round_to_int(v : Double) -> Int32 {
  if v >= 0.0 {
    @math.floor(v + 0.5).to_int()
  } else {
    -@math.floor(-v + 0.5).to_int()
  }
}

///|
fn to_nonneg_ms_int(ms : Double) -> Int32 {
  if ms.is_nan() || ms <= 0.0 {
    0
  } else if ms >= 1000000.0 {
    1000000
  } else {
    @math.floor(ms).to_int()
  }
}

///|
/// Classifies cave context strictly from valid overhead sky light (`0 <= sky_light <= 4`).
/// Never infers cave status from player elevation (`player_y`) or missing light (`< 0`).
pub fn is_ost_cave_context(sky_light : Int32) -> Bool {
  sky_light >= 0 && sky_light <= OST_CAVE_MAX_SKY_LIGHT
}

///|
/// Returns `true` iff `track_id` is one of the three surface biome OST chapters.
pub fn is_biome_ost_track(track_id : String) -> Bool {
  track_id == "ost_02_sunlit_moonmeadow" ||
  track_id == "ost_03_silverpine_highlands" ||
  track_id == "ost_04_starlight_canyon"
}

///|
/// Computes equal-power crossfade `(outgoing_gain, incoming_gain)` weights in `[0.0, 1.0]`
/// backed directly by `@formal_kernels.equal_power_mix_envelope`.
pub fn ost_equal_power_weights(progress : Double) -> (Double, Double) {
  let clamped = if progress.is_nan() {
    0.0
  } else if progress.is_inf() {
    if progress < 0.0 {
      0.0
    } else {
      1.0
    }
  } else {
    clamp_range(progress, 0.0, 1.0)
  }
  let p_milli_raw = round_to_int(clamped * 1000.0)
  let p_milli = if p_milli_raw < 0 {
    0
  } else if p_milli_raw > 1000 {
    1000
  } else {
    p_milli_raw
  }
  let (out_milli, in_milli) = @formal_kernels.equal_power_mix_envelope(p_milli)
  (out_milli.to_double() / 1000.0, in_milli.to_double() / 1000.0)
}

///|
/// Calibrates OST track trim gain relative to the music bus (`-21.0 LUFS` ref, `* 0.92`),
/// backed directly by `@formal_kernels.lufs_trim_delta` and clamped to `[0.35, 1.15]`.
pub fn ost_lufs_to_trim_gain(target_lufs : Double) -> Double {
  let lufs = if target_lufs.is_nan() || target_lufs.is_inf() {
    OST_DEFAULT_LUFS
  } else {
    clamp_range(target_lufs, -60.0, 0.0)
  }
  let ref_milli = round_to_int(OST_TRIM_REF_LUFS * 1000.0)
  let measured_milli = round_to_int(lufs * 1000.0)
  let delta_milli = @formal_kernels.lufs_trim_delta(ref_milli, measured_milli)
  let delta_db = delta_milli.to_double() / 1000.0
  let linear = @math.pow(10.0, delta_db / 20.0) * OST_TRIM_SCALE
  clamp_range(linear, OST_TRIM_MIN, OST_TRIM_MAX)
}

///|
#derive(Eq, Debug)
pub(all) struct OstAdaptiveContext {
  dist_to_shrine : Double
  is_night : Bool
  tod : Double?
  player_y : Double
  sky_light : Int32
  biome : String
  open_screen : String
  nearby_hostile : Bool
  near_world_edge : Bool
  moonbit_ost_track : String?
  active : Bool
}

///|
pub fn OstAdaptiveContext::default() -> OstAdaptiveContext {
  {
    dist_to_shrine: 30.0,
    is_night: false,
    tod: Some(0.25),
    player_y: 20.0,
    sky_light: 15,
    biome: "Moonmeadow",
    open_screen: "",
    nearby_hostile: false,
    near_world_edge: false,
    moonbit_ost_track: None,
    active: true,
  }
}

///|
#derive(Eq, Debug)
pub(all) struct OstSelection {
  track_id : String
  crossfade_sec : Double
  urgent : Bool
}

///|
#derive(Eq, Debug)
pub(all) enum OstPlaybackAction {
  NoChange
  PlayOstTrack(
    track_id~ : String,
    crossfade_sec~ : Double,
    trim_gain~ : Double,
    looping~ : Bool,
    fade_legacy_sec~ : Double,
  )
  FadeOutOst(tau_sec~ : Double, fade_legacy_sec~ : Double)
  FallbackToLegacyBed(bed~ : MusicBed, fade_sec~ : Double)
}

///|
#derive(Eq, Debug)
pub(all) struct OstInfoSnapshot {
  title : String
  subtitle : String
  track_count : Int32
  rendered_count : Int32
  mode : OstMode
  using_album_audio : Bool
  current_track_id : String
  current_track_number : Int32
  current_track_title : String
  current_key_mode : String
  should_loop : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct OstSwitchRecord {
  committed_at_ms : Double
  is_biome : Bool
  urgent : Bool
}

///|
/// Pure-MoonBit 10-track OST playlist & anti-churn director.
pub(all) struct OstPlaylistState {
  tracks : Array[OstTrackMeta]
  rendered_tracks : Map[String, Double]
  mut mode : OstMode
  mut current_track_id : String
  mut desired_track_id : String
  mut preview_active : Bool
  mut has_seen_night : Bool
  mut has_switched : Bool
  mut last_switch_at_ms : Double
  mut switch_pending_id : String?
  mut switch_pending_since_ms : Double
  mut active_playing_id : String?
  mut initial_seeded : Bool
  mut has_committed_start : Bool
  mut last_update_ms : Double
  mut switch_pending_urgent : Bool
  mut next_attempt_id : Int32
  mut pending_attempt_id : Int32
  mut issued_start_attempt_id : Int32
  mut active_attempt_id : Int32
  mut pending_track_id : String?
  mut pending_crossfade_sec : Double
  mut pending_is_adaptive_switch : Bool
  mut pending_is_biome_switch : Bool
  mut pending_is_urgent_switch : Bool
  mut fade_start_ms : Double
  mut fade_end_ms : Double
  adaptive_switch_history : Array[OstSwitchRecord]
  mut adaptive_switch_count : Int32
  mut manual_switch_count : Int32
}

///|
pub fn OstPlaylistState::new() -> OstPlaylistState {
  {
    tracks: default_ost_tracks(),
    rendered_tracks: Map([]),
    mode: Adaptive,
    current_track_id: OST_DEFAULT_TRACK_ID,
    desired_track_id: OST_DEFAULT_TRACK_ID,
    preview_active: false,
    has_seen_night: false,
    has_switched: false,
    last_switch_at_ms: 0.0,
    switch_pending_id: None,
    switch_pending_since_ms: 0.0,
    active_playing_id: None,
    initial_seeded: false,
    has_committed_start: false,
    last_update_ms: 0.0,
    switch_pending_urgent: false,
    next_attempt_id: 0,
    pending_attempt_id: 0,
    issued_start_attempt_id: 0,
    active_attempt_id: 0,
    pending_track_id: None,
    pending_crossfade_sec: 0.0,
    pending_is_adaptive_switch: false,
    pending_is_biome_switch: false,
    pending_is_urgent_switch: false,
    fade_start_ms: 0.0,
    fade_end_ms: 0.0,
    adaptive_switch_history: [],
    adaptive_switch_count: 0,
    manual_switch_count: 0,
  }
}

///|
pub fn OstPlaylistState::find_track_index(
  self : OstPlaylistState,
  track_id : String,
) -> Int32? {
  for i in 0..<self.tracks.length() {
    if self.tracks[i].id == track_id {
      return Some(i)
    }
  }
  None
}

///|
pub fn OstPlaylistState::find_track(
  self : OstPlaylistState,
  track_id : String,
) -> OstTrackMeta? {
  match self.find_track_index(track_id) {
    Some(i) => Some(self.tracks[i])
    None => None
  }
}

///|
pub fn OstPlaylistState::current_track_meta(
  self : OstPlaylistState,
) -> OstTrackMeta? {
  match self.find_track(self.current_track_id) {
    Some(tr) => Some(tr)
    None => if self.tracks.length() > 0 { Some(self.tracks[0]) } else { None }
  }
}

///|
/// Marks a track ID as having a rendered audio asset available in `audio/ost/manifest.json`.
pub fn OstPlaylistState::mark_track_rendered(
  self : OstPlaylistState,
  track_id : String,
  target_lufs~ : Double? = None,
) -> Unit {
  let lufs = match target_lufs {
    Some(v) => v
    None =>
      match self.find_track(track_id) {
        Some(tr) => tr.target_lufs
        None => OST_DEFAULT_LUFS
      }
  }
  self.rendered_tracks[track_id] = lufs
}

///|
/// Marks all 10 tracks of the album as rendered and ready for playback.
pub fn OstPlaylistState::mark_all_tracks_rendered(
  self : OstPlaylistState,
) -> Unit {
  for tr in self.tracks {
    self.rendered_tracks[tr.id] = tr.target_lufs
  }
}

///|
pub fn OstPlaylistState::has_rendered_ost(
  self : OstPlaylistState,
  track_id : String,
) -> Bool {
  self.rendered_tracks.contains(track_id)
}

///|
pub fn OstPlaylistState::using_album_audio(self : OstPlaylistState) -> Bool {
  self.rendered_tracks.length() > 0 &&
  self.has_rendered_ost(self.current_track_id)
}

///|
fn OstPlaylistState::clear_pending_attempt(self : OstPlaylistState) -> Unit {
  self.pending_attempt_id = 0
  self.pending_track_id = None
  self.pending_crossfade_sec = 0.0
  self.pending_is_adaptive_switch = false
  self.pending_is_biome_switch = false
  self.pending_is_urgent_switch = false
}

///|
fn OstPlaylistState::prune_switch_history(
  self : OstPlaylistState,
  now_ms : Double,
) -> Unit {
  if now_ms.is_nan() || now_ms.is_inf() {
    return
  }
  let mut keep = 0
  for i in 0..<self.adaptive_switch_history.length() {
    let rec = self.adaptive_switch_history[i]
    if now_ms - rec.committed_at_ms < OST_CHURN_WINDOW_MS {
      if keep != i {
        self.adaptive_switch_history[keep] = rec
      }
      keep += 1
    }
  }
  while self.adaptive_switch_history.length() > keep {
    let _ = self.adaptive_switch_history.pop()
  }
}

///|
/// Returns the count of committed adaptive switches inside the rolling 60 s window ending at `now_ms`.
pub fn OstPlaylistState::adaptive_switches_in_60s(
  self : OstPlaylistState,
  now_ms : Double,
) -> Int32 {
  let mut count = 0
  for rec in self.adaptive_switch_history {
    if now_ms - rec.committed_at_ms < OST_CHURN_WINDOW_MS {
      count += 1
    }
  }
  count
}

///|
/// Returns the count of committed non-urgent biome switches inside the rolling 60 s window ending at `now_ms`.
pub fn OstPlaylistState::biome_switches_in_60s(
  self : OstPlaylistState,
  now_ms : Double,
) -> Int32 {
  let mut count = 0
  for rec in self.adaptive_switch_history {
    if rec.is_biome &&
      !rec.urgent &&
      now_ms - rec.committed_at_ms < OST_CHURN_WINDOW_MS {
      count += 1
    }
  }
  count
}

///|
/// Returns `true` while a committed crossfade envelope has not yet reached `fade_end_ms`.
pub fn OstPlaylistState::is_fade_active(
  self : OstPlaylistState,
  now_ms : Double,
) -> Bool {
  !now_ms.is_nan() && !now_ms.is_inf() && now_ms < self.fade_end_ms
}

///|
/// Computes equal-power `(outgoing, incoming)` weights for the active fade at `now_ms`.
pub fn OstPlaylistState::current_fade_weights(
  self : OstPlaylistState,
  now_ms : Double,
) -> (Double, Double) {
  let span = self.fade_end_ms - self.fade_start_ms
  if span <= 0.0 ||
    now_ms.is_nan() ||
    now_ms.is_inf() ||
    now_ms >= self.fade_end_ms {
    ost_equal_power_weights(1.0)
  } else if now_ms <= self.fade_start_ms {
    ost_equal_power_weights(0.0)
  } else {
    ost_equal_power_weights((now_ms - self.fade_start_ms) / span)
  }
}

///|
/// Commits a started track attempt via `@formal_kernels.ost_single_flight`.
/// Updates `last_switch_at_ms`, `fade_end_ms`, and rolling 60 s adaptive switch history
/// ONLY when the attempt commits (rejecting stale/mismatched `attempt_id` callbacks).
pub fn OstPlaylistState::mark_track_started(
  self : OstPlaylistState,
  track_id : String,
  attempt_id~ : Int32 = -1,
  now_ms~ : Double? = None,
) -> Unit {
  let commit_ms = match now_ms {
    Some(t) => if t.is_nan() || t.is_inf() { self.last_update_ms } else { t }
    None => self.last_update_ms
  }

  if self.pending_attempt_id > 0 {
    let ev_attempt = if attempt_id >= 0 {
      if self.pending_track_id is Some(expected) && expected != track_id {
        0
      } else {
        attempt_id
      }
    } else if self.pending_track_id == Some(track_id) {
      self.pending_attempt_id
    } else {
      0
    }
    let (next_pending, _keep_old, _issue) = @formal_kernels.ost_single_flight(
      self.pending_attempt_id,
      self.pending_attempt_id,
      ev_attempt,
      self.active_playing_id is Some(_),
      1,
    )
    if next_pending != 0 {
      return
    }
    let cf_sec = self.pending_crossfade_sec
    let was_adaptive = self.pending_is_adaptive_switch
    let was_biome = self.pending_is_biome_switch
    let was_urgent = self.pending_is_urgent_switch
    self.clear_pending_attempt()
    self.active_playing_id = Some(track_id)
    self.active_attempt_id = ev_attempt
    self.last_switch_at_ms = commit_ms
    self.has_committed_start = true
    self.fade_start_ms = commit_ms
    self.fade_end_ms = commit_ms + cf_sec * 1000.0
    if was_adaptive {
      self.has_switched = true
      self.adaptive_switch_count += 1
      self.adaptive_switch_history.push({
        committed_at_ms: commit_ms,
        is_biome: was_biome,
        urgent: was_urgent,
      })
      self.prune_switch_history(commit_ms)
    }
    return
  }

  // No pending attempt: reject any explicit positive attempt_id as a stale late callback.
  if attempt_id > 0 {
    let (next_pending, _keep_old, issue) = @formal_kernels.ost_single_flight(
      self.next_attempt_id,
      0,
      attempt_id,
      self.active_playing_id is Some(_),
      1,
    )
    if next_pending == 0 && !issue {
      return
    }
  }

  self.active_playing_id = Some(track_id)
  self.active_attempt_id = if attempt_id > 0 { attempt_id } else { 0 }
  if self.find_track(track_id) is Some(_) {
    self.current_track_id = track_id
    self.desired_track_id = track_id
  }
  self.last_switch_at_ms = commit_ms
  self.has_committed_start = true
  self.fade_start_ms = commit_ms
  self.fade_end_ms = commit_ms
}

///|
/// Strict attempt-ID-owned commit for `mc_audio_ost_cmd("mark_started")` (`SOL-R1-06`).
/// Rejects `attempt_id <= 0`, mismatched `pending_attempt_id`, mismatched `track_id`,
/// or completions with no pending attempt. Returns `true` iff MoonBit accepted ownership.
pub fn OstPlaylistState::mark_track_started_strict(
  self : OstPlaylistState,
  track_id : String,
  attempt_id : Int32,
  now_ms~ : Double? = None,
) -> Bool {
  if attempt_id <= 0 || self.pending_attempt_id <= 0 {
    return false
  }
  if attempt_id != self.pending_attempt_id ||
    self.pending_track_id != Some(track_id) {
    return false
  }
  let commit_ms = match now_ms {
    Some(t) => if t.is_nan() || t.is_inf() { self.last_update_ms } else { t }
    None => self.last_update_ms
  }
  let (next_pending, _keep_old, _issue) = @formal_kernels.ost_single_flight(
    self.pending_attempt_id,
    self.pending_attempt_id,
    attempt_id,
    self.active_playing_id is Some(_),
    1,
  )
  if next_pending != 0 {
    return false
  }
  let cf_sec = self.pending_crossfade_sec
  let was_adaptive = self.pending_is_adaptive_switch
  let was_biome = self.pending_is_biome_switch
  let was_urgent = self.pending_is_urgent_switch
  self.clear_pending_attempt()
  self.active_playing_id = Some(track_id)
  self.active_attempt_id = attempt_id
  if self.find_track(track_id) is Some(_) {
    self.current_track_id = track_id
    self.desired_track_id = track_id
  }
  self.last_switch_at_ms = commit_ms
  self.has_committed_start = true
  self.fade_start_ms = commit_ms
  self.fade_end_ms = commit_ms + cf_sec * 1000.0
  if was_adaptive {
    self.has_switched = true
    self.adaptive_switch_count += 1
    self.adaptive_switch_history.push({
      committed_at_ms: commit_ms,
      is_biome: was_biome,
      urgent: was_urgent,
    })
    self.prune_switch_history(commit_ms)
  }
  true
}

///|
/// Strict attempt-ID-owned failure handler for `mc_audio_ost_cmd("mark_failed")` (`SOL-R1-06`).
/// Rejects `attempt_id <= 0` or stale/mismatched attempt IDs without mutating director state.
pub fn OstPlaylistState::mark_track_failed_strict(
  self : OstPlaylistState,
  attempt_id : Int32,
  track_id~ : String = "",
) -> Bool {
  if attempt_id <= 0 || self.pending_attempt_id <= 0 {
    return false
  }
  if attempt_id != self.pending_attempt_id {
    return false
  }
  if track_id != "" && self.pending_track_id != Some(track_id) {
    return false
  }
  let (next_pending, keep_old_deck, _issue) = @formal_kernels.ost_single_flight(
    self.pending_attempt_id,
    self.pending_attempt_id,
    attempt_id,
    self.active_playing_id is Some(_),
    2,
  )
  if next_pending != 0 {
    return false
  }
  self.clear_pending_attempt()
  if keep_old_deck {
    match self.active_playing_id {
      Some(old_id) => {
        self.current_track_id = old_id
        self.desired_track_id = old_id
      }
      None => ()
    }
  }
  true
}

///|
/// Strict attempt-ID-owned stop handler for `mc_audio_ost_cmd("mark_stopped")` (`SOL-R1-06`).
/// Allows an explicit global stop (`attempt_id == 0 && track_id == ""`), or an owned
/// stop matching `active_attempt_id` or `pending_attempt_id`; rejects stale/unowned stops.
pub fn OstPlaylistState::mark_track_stopped_strict(
  self : OstPlaylistState,
  attempt_id : Int32,
  track_id~ : String = "",
) -> Bool {
  if attempt_id == 0 && track_id == "" {
    self.active_playing_id = None
    self.active_attempt_id = 0
    self.clear_pending_attempt()
    self.fade_start_ms = self.last_update_ms
    self.fade_end_ms = self.last_update_ms
    return true
  }
  if attempt_id <= 0 {
    return false
  }
  let mut matched = false
  if self.active_attempt_id == attempt_id &&
    (track_id == "" || self.active_playing_id == Some(track_id)) {
    self.active_playing_id = None
    self.active_attempt_id = 0
    self.fade_start_ms = self.last_update_ms
    self.fade_end_ms = self.last_update_ms
    matched = true
  }
  if self.pending_attempt_id == attempt_id &&
    (track_id == "" || self.pending_track_id == Some(track_id)) {
    self.clear_pending_attempt()
    matched = true
  }
  matched
}

///|
/// Issues a fresh single-flight attempt ID for explicit start/resume/retry paths so
/// every deck launch carries a MoonBit-owned `attempt_id > 0` (`SOL-R1-06`).
pub fn OstPlaylistState::issue_owned_play(
  self : OstPlaylistState,
  track_id : String,
  crossfade_sec : Double,
  replace_pending~ : Bool = true,
) -> OstPlaybackAction {
  let target = if track_id.length() > 0 && self.find_track(track_id) is Some(_) {
    track_id
  } else {
    self.current_track_id
  }
  if replace_pending && self.pending_attempt_id > 0 {
    let (next_pending, _keep_old, _issue) = @formal_kernels.ost_single_flight(
      self.pending_attempt_id,
      self.pending_attempt_id,
      self.pending_attempt_id,
      self.active_playing_id is Some(_),
      2,
    )
    if next_pending == 0 {
      self.clear_pending_attempt()
    }
  }
  self.begin_single_flight_play(
    target,
    crossfade_sec,
    is_adaptive=false,
    is_biome=false,
    is_urgent=false,
  )
}

///|
/// Marks a pending transition attempt as failed or cancelled via `@formal_kernels.ost_single_flight`.
/// Preserves the still-active outgoing deck and leaves `last_switch_at_ms` unchanged.
pub fn OstPlaylistState::mark_track_failed(
  self : OstPlaylistState,
  attempt_id~ : Int32 = -1,
  track_id~ : String = "",
) -> Unit {
  if self.pending_attempt_id == 0 {
    return
  }
  let ev_attempt = if attempt_id >= 0 {
    attempt_id
  } else if track_id == "" || self.pending_track_id == Some(track_id) {
    self.pending_attempt_id
  } else {
    0
  }
  let (next_pending, keep_old_deck, _issue) = @formal_kernels.ost_single_flight(
    self.pending_attempt_id,
    self.pending_attempt_id,
    ev_attempt,
    self.active_playing_id is Some(_),
    2,
  )
  if next_pending != 0 {
    return
  }
  self.clear_pending_attempt()
  if keep_old_deck {
    match self.active_playing_id {
      Some(old_id) => {
        self.current_track_id = old_id
        self.desired_track_id = old_id
      }
      None => ()
    }
  }
}

///|
pub fn OstPlaylistState::mark_track_stopped(
  self : OstPlaylistState,
  track_id~ : String = "",
) -> Unit {
  if track_id == "" {
    self.active_playing_id = None
    self.clear_pending_attempt()
    self.fade_start_ms = self.last_update_ms
    self.fade_end_ms = self.last_update_ms
  } else {
    if self.active_playing_id == Some(track_id) {
      self.active_playing_id = None
    }
    if self.pending_track_id == Some(track_id) {
      self.clear_pending_attempt()
    }
  }
}

///|
/// Seeds the initial Adaptive track from the engine's first fresh recommendation
/// at world entry before any track has started. Distinct from adaptive replacement:
/// does NOT count toward adaptive churn and does NOT bypass dwell for the first replacement.
pub fn OstPlaylistState::seed_initial_track(
  self : OstPlaylistState,
  track_id : String,
) -> Unit {
  if self.mode == Adaptive &&
    !self.initial_seeded &&
    !self.has_committed_start &&
    self.active_playing_id == None {
    match self.find_track(track_id) {
      Some(_) => {
        self.current_track_id = track_id
        self.desired_track_id = track_id
        self.initial_seeded = true
        self.switch_pending_id = None
        self.switch_pending_urgent = false
      }
      None => ()
    }
  }
}

///|
pub fn OstPlaylistState::track_trim_gain(
  self : OstPlaylistState,
  track_id : String,
) -> Double {
  let lufs = match self.find_track(track_id) {
    Some(tr) => tr.target_lufs
    None =>
      match self.rendered_tracks.get(track_id) {
        Some(v) => v
        None => OST_DEFAULT_LUFS
      }
  }
  ost_lufs_to_trim_gain(lufs)
}

///|
/// Single canonical source of truth for OST loop behavior:
/// - In `Album` mode, ALL 10 tracks MUST have `loop = false` so `onended`
///   naturally advances Track 1 -> 2 -> ... -> 10 -> 1 without stalling.
/// - In `Adaptive` mode, tracks 2-9 loop and tracks 1 & 10 play once then hand off.
pub fn OstPlaylistState::should_loop_track(
  self : OstPlaylistState,
  track_id : String,
) -> Bool {
  match self.mode {
    Album => false
    Adaptive =>
      match self.find_track(track_id) {
        Some(tr) => tr.looping
        None => true
      }
  }
}

///|
pub fn OstPlaylistState::build_play_action(
  self : OstPlaylistState,
  track_id : String,
  crossfade_sec : Double,
) -> OstPlaybackAction {
  if !self.has_rendered_ost(track_id) {
    let bed = match self.find_track(track_id) {
      Some(tr) => tr.fallback_bed
      None => Day
    }
    return FallbackToLegacyBed(bed~, fade_sec=0.8)
  }
  let cf = if crossfade_sec < OST_MIN_CROSSFADE_SEC {
    OST_MIN_CROSSFADE_SEC
  } else {
    crossfade_sec
  }
  let fade_legacy = if cf < 2.5 { cf } else { 2.5 }
  let looping = self.should_loop_track(track_id)
  let trim_gain = self.track_trim_gain(track_id)
  PlayOstTrack(
    track_id~,
    crossfade_sec=cf,
    trim_gain~,
    looping~,
    fade_legacy_sec=fade_legacy,
  )
}

///|
fn OstPlaylistState::begin_single_flight_play(
  self : OstPlaylistState,
  track_id : String,
  crossfade_sec : Double,
  is_adaptive~ : Bool,
  is_biome~ : Bool,
  is_urgent~ : Bool,
) -> OstPlaybackAction {
  let action = self.build_play_action(track_id, crossfade_sec)
  match action {
    PlayOstTrack(crossfade_sec=cf, ..) => {
      let attempt = self.next_attempt_id + 1
      self.next_attempt_id = attempt
      let (next_pending, _keep_old, issue_start) = @formal_kernels.ost_single_flight(
        attempt,
        self.pending_attempt_id,
        attempt,
        self.active_playing_id is Some(_),
        0,
      )
      self.pending_attempt_id = next_pending
      if issue_start {
        self.issued_start_attempt_id = attempt
        self.pending_track_id = Some(track_id)
        self.pending_crossfade_sec = cf
        self.pending_is_adaptive_switch = is_adaptive
        self.pending_is_biome_switch = is_biome
        self.pending_is_urgent_switch = is_urgent
        action
      } else {
        NoChange
      }
    }
    _ => {
      self.clear_pending_attempt()
      action
    }
  }
}

///|
/// Evaluates the adaptive soundtrack chapter priority rules:
/// crafting/furnace -> caverns (`sky_light <= 4`, never `player_y`) -> night threat/edge (urgent) -> twilight/midnight/dawn -> biome.
pub fn OstPlaylistState::select_adaptive_track(
  self : OstPlaylistState,
  ctx : OstAdaptiveContext,
) -> OstSelection {
  let tod_night_flag = match ctx.tod {
    Some(t) => !t.is_nan() && !t.is_inf() && t >= 0.56
    None => false
  }
  if ctx.is_night || tod_night_flag {
    self.has_seen_night = true
  }

  if ctx.open_screen == "crafting" || ctx.open_screen == "furnace" {
    return {
      track_id: "ost_06_hands_of_silverfire",
      crossfade_sec: 3.0,
      urgent: false,
    }
  }
  if is_ost_cave_context(ctx.sky_light) {
    return {
      track_id: "ost_05_caverns_of_liquid_starlight",
      crossfade_sec: 3.5,
      urgent: false,
    }
  }
  if ctx.is_night && (ctx.nearby_hostile || ctx.near_world_edge) {
    return {
      track_id: OST_URGENT_TRACK_ID,
      crossfade_sec: OST_URGENT_CROSSFADE_SEC,
      urgent: true,
    }
  }
  match ctx.tod {
    Some(t) =>
      if !t.is_nan() && !t.is_inf() {
        if t >= 0.44 && t < 0.58 {
          return {
            track_id: "ost_07_turning_of_the_eight_moons",
            crossfade_sec: 4.5,
            urgent: false,
          }
        }
        if t >= 0.58 {
          return {
            track_id: "ost_08_astral_midnight",
            crossfade_sec: 5.0,
            urgent: false,
          }
        }
        if t >= 0.0 &&
          t < 0.12 &&
          (self.has_seen_night || ctx.dist_to_shrine < 22.0) {
          return {
            track_id: "ost_10_silver_dawn",
            crossfade_sec: 4.0,
            urgent: false,
          }
        }
      }
    None =>
      if ctx.is_night {
        return {
          track_id: "ost_08_astral_midnight",
          crossfade_sec: 4.5,
          urgent: false,
        }
      }
  }
  if ctx.biome == "Starlight Canyon" {
    return {
      track_id: "ost_04_starlight_canyon",
      crossfade_sec: 4.0,
      urgent: false,
    }
  }
  if ctx.biome == "Silverpine Highlands" {
    return {
      track_id: "ost_03_silverpine_highlands",
      crossfade_sec: 4.0,
      urgent: false,
    }
  }
  {
    track_id: OST_DEFAULT_TRACK_ID,
    crossfade_sec: OST_DEFAULT_CROSSFADE_SEC,
    urgent: false,
  }
}

///|
fn OstPlaylistState::resolve_adaptive_choice(
  self : OstPlaylistState,
  ctx : OstAdaptiveContext,
) -> OstSelection {
  let tod_night_flag = match ctx.tod {
    Some(t) => !t.is_nan() && !t.is_inf() && t >= 0.56
    None => false
  }
  if ctx.is_night || tod_night_flag {
    self.has_seen_night = true
  }
  match ctx.moonbit_ost_track {
    Some(tid) =>
      if tid == "ost_05_caverns_of_liquid_starlight" &&
        !is_ost_cave_context(ctx.sky_light) {
        self.select_adaptive_track(ctx)
      } else {
        match self.find_track(tid) {
          Some(_) => {
            let urgent = tid == OST_URGENT_TRACK_ID
            {
              track_id: tid,
              crossfade_sec: if urgent {
                OST_URGENT_CROSSFADE_SEC
              } else {
                OST_DEFAULT_CROSSFADE_SEC
              },
              urgent,
            }
          }
          None => self.select_adaptive_track(ctx)
        }
      }
    None => self.select_adaptive_track(ctx)
  }
}

///|
/// Advances the anti-churn OST director and returns the playback command for this frame.
/// Enforces proved `@formal_kernels.ost_switch_allowed` (20 s standard / 8 s urgent dwell,
/// 6 s continuous confirmation reset on candidate/urgency change, completed crossfade,
/// rolling 60 s churn caps <= 3 adaptive and <= 2 non-urgent biome) and
/// `@formal_kernels.ost_single_flight` (at most one start per attempt; 100 ms ticks while
/// pending return `NoChange`).
pub fn OstPlaylistState::update(
  self : OstPlaylistState,
  ctx : OstAdaptiveContext,
  now_ms : Double,
) -> OstPlaybackAction {
  let safe_now_ms = if now_ms.is_nan() || now_ms.is_inf() {
    self.last_update_ms
  } else {
    now_ms
  }
  self.last_update_ms = safe_now_ms
  self.prune_switch_history(safe_now_ms)

  if ctx.active {
    self.preview_active = false
  }

  if !self.using_album_audio() {
    if !ctx.active && self.preview_active {
      let bed = match self.current_track_meta() {
        Some(tr) => tr.fallback_bed
        None => Day
      }
      return FallbackToLegacyBed(bed~, fade_sec=0.8)
    }
    return NoChange
  }

  if !ctx.active && !self.preview_active {
    self.active_playing_id = None
    self.clear_pending_attempt()
    self.fade_start_ms = safe_now_ms
    self.fade_end_ms = safe_now_ms
    return FadeOutOst(tau_sec=0.25, fade_legacy_sec=0.6)
  }

  // Single-flight gate: while an attempt is preparing/in-flight, return NoChange on every tick.
  if self.pending_attempt_id > 0 {
    let (next_pending, _keep_old, issue_start) = @formal_kernels.ost_single_flight(
      self.pending_attempt_id,
      self.pending_attempt_id,
      self.pending_attempt_id,
      self.active_playing_id is Some(_),
      0,
    )
    self.pending_attempt_id = next_pending
    if !issue_start {
      return NoChange
    }
  }

  // Initial seed start or restart after pause: distinct from adaptive replacement.
  if self.active_playing_id == None {
    return self.begin_single_flight_play(
      self.current_track_id,
      OST_DEFAULT_CROSSFADE_SEC,
      is_adaptive=false,
      is_biome=false,
      is_urgent=false,
    )
  }

  if self.mode == Adaptive {
    let choice = self.resolve_adaptive_choice(ctx)
    if choice.track_id != self.current_track_id {
      if self.switch_pending_id != Some(choice.track_id) ||
        self.switch_pending_urgent != choice.urgent {
        self.switch_pending_id = Some(choice.track_id)
        self.switch_pending_urgent = choice.urgent
        self.switch_pending_since_ms = safe_now_ms
        return NoChange
      }
      let confirm_ms = to_nonneg_ms_int(
        safe_now_ms - self.switch_pending_since_ms,
      )
      let elapsed_since_commit_ms = if self.has_committed_start {
        to_nonneg_ms_int(safe_now_ms - self.last_switch_at_ms)
      } else {
        0
      }
      let fade_active = self.is_fade_active(safe_now_ms)
      let adaptive_in_60s = self.adaptive_switches_in_60s(safe_now_ms)
      let biome_in_60s = self.biome_switches_in_60s(safe_now_ms)
      let is_biome_switch = !choice.urgent &&
        is_biome_ost_track(choice.track_id)

      if @formal_kernels.ost_switch_allowed(
        elapsed_since_commit_ms,
        confirm_ms,
        choice.urgent,
        fade_active,
        adaptive_in_60s,
        biome_in_60s,
        is_biome_switch,
      ) {
        self.current_track_id = choice.track_id
        self.desired_track_id = choice.track_id
        self.switch_pending_id = None
        self.switch_pending_urgent = false
        return self.begin_single_flight_play(
          choice.track_id,
          choice.crossfade_sec,
          is_adaptive=true,
          is_biome=is_biome_switch,
          is_urgent=choice.urgent,
        )
      }
      return NoChange
    } else {
      self.switch_pending_id = None
      self.switch_pending_urgent = false
      return NoChange
    }
  }

  // Album mode: ensure active track matches current selection via single-flight if desynced.
  if self.active_playing_id != Some(self.current_track_id) {
    return self.begin_single_flight_play(
      self.current_track_id,
      OST_ALBUM_SELECT_CROSSFADE_SEC,
      is_adaptive=false,
      is_biome=false,
      is_urgent=false,
    )
  }
  NoChange
}

///|
pub fn OstPlaylistState::set_mode(
  self : OstPlaylistState,
  mode : OstMode,
) -> OstMode {
  self.mode = mode
  if mode == Adaptive {
    self.preview_active = false
  }
  self.mode
}

///|
fn OstPlaylistState::commit_manual_select(
  self : OstPlaylistState,
  track : OstTrackMeta,
  preview : Bool,
) -> (OstTrackMeta?, OstPlaybackAction) {
  if self.pending_attempt_id > 0 {
    let (next_pending, _keep_old, _issue) = @formal_kernels.ost_single_flight(
      self.pending_attempt_id,
      self.pending_attempt_id,
      self.pending_attempt_id,
      self.active_playing_id is Some(_),
      2,
    )
    if next_pending == 0 {
      self.clear_pending_attempt()
    }
  }
  self.mode = Album
  self.current_track_id = track.id
  self.desired_track_id = track.id
  self.preview_active = preview
  self.switch_pending_id = None
  self.switch_pending_urgent = false
  self.manual_switch_count += 1
  let action = if self.has_rendered_ost(track.id) {
    self.begin_single_flight_play(
      track.id,
      OST_ALBUM_SELECT_CROSSFADE_SEC,
      is_adaptive=false,
      is_biome=false,
      is_urgent=false,
    )
  } else {
    FallbackToLegacyBed(bed=track.fallback_bed, fade_sec=0.8)
  }
  (Some(track), action)
}

///|
/// Selects a track by 0-based index (clamped to `[0, len - 1]`, routed through
/// `@formal_kernels.wrap_ost_track_index`), switching into `Album` mode.
pub fn OstPlaylistState::select_track_by_index(
  self : OstPlaylistState,
  index : Int32,
  preview~ : Bool = false,
) -> (OstTrackMeta?, OstPlaybackAction) {
  let n = self.tracks.length()
  if n == 0 {
    return (None, NoChange)
  }
  let clamped = if index < 0 { 0 } else if index >= n { n - 1 } else { index }
  let idx = if n == 10 {
    @formal_kernels.wrap_ost_track_index(clamped)
  } else {
    clamped
  }
  self.commit_manual_select(self.tracks[idx], preview)
}

///|
/// Selects a track by exact track ID, switching into `Album` mode.
pub fn OstPlaylistState::select_track_by_id(
  self : OstPlaylistState,
  track_id : String,
  preview~ : Bool = false,
) -> (OstTrackMeta?, OstPlaybackAction) {
  match self.find_track(track_id) {
    Some(tr) => self.commit_manual_select(tr, preview)
    None => (None, NoChange)
  }
}

///|
/// Steps forward or backward across the 10-track album with proved cyclic wrap-around
/// via `@formal_kernels.wrap_ost_track_index` and `@formal_kernels.step_ost_track_index`.
pub fn OstPlaylistState::step_track(
  self : OstPlaylistState,
  delta~ : Int32 = 1,
  preview~ : Bool = false,
) -> (OstTrackMeta?, OstPlaybackAction) {
  let n = self.tracks.length()
  if n == 0 {
    return (None, NoChange)
  }
  let cur_idx = match self.find_track_index(self.current_track_id) {
    Some(i) => i
    None => 0
  }
  let next_idx = if n == 10 {
    let safe_cur = @formal_kernels.wrap_ost_track_index(cur_idx)
    if delta >= -10 && delta <= 10 {
      @formal_kernels.step_ost_track_index(safe_cur, delta)
    } else {
      let reduced_delta = if delta < -100000 || delta > 100000 {
        delta % 10
      } else {
        delta
      }
      @formal_kernels.wrap_ost_track_index(safe_cur + reduced_delta)
    }
  } else {
    ((cur_idx + delta) % n + n) % n
  }
  self.select_track_by_index(next_idx, preview~)
}

///|
/// Handles natural end-of-buffer (`src.onended`):
/// - Clears `active_playing_id` only when it matches `ended_track_id` (or when unspecified).
/// - If a newer track was already selected (`ended_track_id != current_track_id`), preserves
///   the pending selection and returns `NoChange` instead of skipping ahead.
/// - In `Album` mode (while active or previewing), advances from the ended track to the next track.
/// - In `Adaptive` mode (while active), hands off unlooped Track 1 / Track 10 to `ost_02_sunlit_moonmeadow`.
pub fn OstPlaylistState::on_track_ended(
  self : OstPlaylistState,
  music_active : Bool,
  ended_track_id~ : String = "",
) -> OstPlaybackAction {
  if ended_track_id != "" {
    if self.active_playing_id == Some(ended_track_id) {
      self.active_playing_id = None
    }
    if ended_track_id != self.current_track_id {
      return NoChange
    }
  } else {
    self.active_playing_id = None
  }
  if self.mode == Album && (music_active || self.preview_active) {
    let (_, action) = self.step_track(delta=1, preview=self.preview_active)
    action
  } else if self.mode == Adaptive && music_active {
    if self.pending_attempt_id > 0 {
      let (next_pending, _keep_old, _issue) = @formal_kernels.ost_single_flight(
        self.pending_attempt_id,
        self.pending_attempt_id,
        self.pending_attempt_id,
        self.active_playing_id is Some(_),
        2,
      )
      if next_pending == 0 {
        self.clear_pending_attempt()
      }
    }
    self.current_track_id = OST_DEFAULT_TRACK_ID
    self.desired_track_id = OST_DEFAULT_TRACK_ID
    self.switch_pending_id = None
    self.switch_pending_urgent = false
    self.begin_single_flight_play(
      OST_DEFAULT_TRACK_ID,
      OST_HANDOFF_CROSSFADE_SEC,
      is_adaptive=false,
      is_biome=false,
      is_urgent=false,
    )
  } else {
    NoChange
  }
}

///|
pub fn OstPlaylistState::info(self : OstPlaylistState) -> OstInfoSnapshot {
  let (cur_id, cur_num, cur_title, cur_key) = match self.current_track_meta() {
    Some(tr) => (tr.id, tr.track_number, tr.title, tr.key_mode)
    None => (self.current_track_id, 1, "Sunlit Moonmeadow", "")
  }
  {
    title: OST_ALBUM_TITLE,
    subtitle: OST_ALBUM_SUBTITLE,
    track_count: if self.tracks.length() > 0 {
      self.tracks.length()
    } else {
      OST_TRACK_COUNT
    },
    rendered_count: self.rendered_tracks.length(),
    mode: self.mode,
    using_album_audio: self.using_album_audio(),
    current_track_id: cur_id,
    current_track_number: cur_num,
    current_track_title: cur_title,
    current_key_mode: cur_key,
    should_loop: self.should_loop_track(cur_id),
  }
}
