///|
/// Bridge from BachBit DSL v2 (`@dsl.compile_wzr_v2`) to Engine v2 (`render_v2_events`).

///|
fn parse_room_preset_v2(name : String) -> @fx.RoomSpacePreset {
  let lo = name.to_lower()
  if lo == "booth" || lo == "studio" || lo == "studiobooth" {
    @fx.RoomSpacePreset::StudioBooth
  } else if lo == "wood" || lo == "livingroom" || lo == "livingroomwood" || lo == "room" {
    @fx.RoomSpacePreset::LivingRoomWood
  } else {
    @fx.RoomSpacePreset::ConcertHall
  }
}

///|
fn adsr_for_synth_v2(synth : String) -> (Double, Double, Double, Double) {
  let s = synth.to_lower()
  if s == "pluck" || s == "harp" || s == "lute" {
    (0.004, 0.25, 0.25, 0.45)
  } else if s == "piano" || s == "felt" || s == "grand" {
    (0.005, 0.35, 0.30, 0.60)
  } else if s == "marimba" || s == "vibraphone" || s == "bell" {
    (0.003, 0.30, 0.20, 0.65)
  } else if s == "choir" || s == "pad" || s == "supersaw" || s == "brass" {
    (0.18, 0.35, 0.80, 0.85)
  } else if s == "cello" || s == "flute" || s == "bow" {
    (0.09, 0.22, 0.82, 0.40)
  } else if s == "tzfm" || s == "fm" {
    (0.008, 0.22, 0.55, 0.32)
  } else if s == "sub" || s == "bass" {
    (0.010, 0.20, 0.80, 0.28)
  } else {
    (0.012, 0.20, 0.72, 0.30)
  }
}

///|
fn compute_sympathetic_chord_hz(scale_name : String) -> Array[Double] {
  let lo = scale_name.to_lower()
  let root_midi = if lo.has_prefix("d ") || lo == "d" {
    50
  } else if lo.has_prefix("g ") || lo == "g" {
    55
  } else if lo.has_prefix("a ") || lo == "a" {
    45
  } else if lo.has_prefix("e ") || lo == "e" {
    52
  } else if lo.has_prefix("f ") || lo == "f" {
    53
  } else {
    48
  }
  let is_minor = lo.contains("minor") || lo.contains("dorian") || lo.contains("phrygian")
  let ivs = if is_minor { [0, 3, 7, 10, 12, 15] } else { [0, 4, 7, 11, 12, 16] }
  let out : Array[Double] = []
  for iv in ivs {
    let m = (root_midi + iv).to_double()
    out.push(440.0 * @math.pow(2.0, (m - 69.0) / 12.0))
  }
  out
}

///|
/// Compile a `.wzr` (v1 or v2) source string via `@dsl.compile_wzr_v2` and render
/// it through the full BachBit v2 living-timbre, acoustic-realism, 3D DepthStage,
/// and Dual-Domain QA v1+v2 mastering pipeline.
pub fn render_wzr_song_v2(
  src : String,
  sample_rate? : Double = 48000.0,
  tail_sec? : Double = 3.5,
  seed? : UInt64 = 0x5EED_BAC1_0002UL,
  profile? : @qa.MusicalityProfile = @qa.MusicalityProfile::ClassicalContrapuntal,
) -> RenderV2Result raise EngineError {
  let compiled = @dsl.compile_wzr_v2(src, seed~) catch {
    e => raise EngineError::DslCompileFailed(Debug::to_repr(e).to_string())
  }
  let events : Array[EngineEventV2] = []
  for ev in compiled.events {
    let (atk, dec, sus, rel) = adsr_for_synth_v2(ev.synth)
    let track_id = if ev.orbit >= 0 { ev.orbit } else { 0 }
    events.push({
      onset_sec: ev.onset_sec,
      dur_sec: ev.dur_sec,
      midi: ev.midi,
      velocity: ev.velocity,
      gain: ev.gain * 1.45,
      pan: ev.pan,
      lpf: ev.lpf,
      hpf: ev.hpf,
      resonance: ev.resonance,
      fm: ev.fm,
      fmh: ev.fmh,
      wt_pos: ev.wt_pos,
      vibrato_depth: ev.vibrato_depth,
      vibrato_delay_ms: ev.vibrato_delay_ms,
      glide_sec: ev.glide_sec,
      synth: ev.synth,
      ftype: ev.ftype,
      sample_name: ev.sample_name,
      stage_plane: ev.stage_plane,
      body_preset: ev.body_preset,
      exciter_kind: ev.exciter_kind,
      coupled: ev.coupled,
      mod_preset: ev.mod_preset,
      vintage: ev.vintage,
      room: ev.room,
      rt60: ev.rt60,
      delay: ev.delay,
      delayfb: ev.delayfb,
      chorus: ev.chorus,
      cut_group: ev.cut_group.to_int(),
      orbit: ev.orbit.to_int(),
      track_id: track_id.to_int(),
      bar_index: ev.bar_index.to_int(),
      attack: atk,
      decay: dec,
      sustain: sus,
      release: rel,
      drive: compiled.song.header.master.drive,
      mpe_bend: 0.0,
      mpe_slide: ev.wt_pos,
      mpe_pressure: ev.velocity,
    })
  }
  let track_curves : Array[(Int32, Array[@score.AutoCurve])] = []
  let mut idx = 0
  for pair in compiled.track_curves {
    track_curves.push((idx.to_int(), pair.1))
    idx += 1
  }
  let mut max_rt60 = 2.4
  for ev in compiled.events {
    if ev.rt60 > max_rt60 {
      max_rt60 = ev.rt60
    }
  }
  let eff_bpm = if compiled.total_sec > 0.5 && compiled.total_bars > 0 {
    (compiled.total_bars.to_double() * 240.0) / compiled.total_sec
  } else {
    compiled.song.header.tempo
  }
  let eff_drive = if compiled.song.header.master.drive < 0.28 {
    0.28
  } else {
    compiled.song.header.master.drive
  }
  let cfg : RenderV2Config = {
    sample_rate,
    bpm: eff_bpm,
    beats_per_bar: 4.0,
    total_bars: compiled.total_bars.to_int(),
    tail_sec,
    max_polyphony: 64,
    seed,
    tuning: compiled.song.header.tuning,
    room_preset: parse_room_preset_v2(compiled.room_preset),
    hall_rt60: max_rt60,
    tape_amount: compiled.tape_amount,
    sympathetic_db: compiled.sympathetic_db,
    sympathetic_chord_hz: compute_sympathetic_chord_hz(compiled.song.header.scale),
    master_ceiling_db: compiled.song.header.master.ceiling_db,
    master_drive: eff_drive,
    track_curves,
    musicality_profile: profile,
  }
  render_v2_events(events, cfg)
}
