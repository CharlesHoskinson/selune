///|
#derive(Debug, Eq)
pub(all) suberror ScoreValidationError {
  UnsupportedVersion(got~ : Int)
  NonFiniteNumber(path~ : String)
  OutOfRange(path~ : String, value~ : Double, min~ : Double, max~ : Double)
  NonMonotonicAutomation(path~ : String, index~ : Int, prev~ : Double, curr~ : Double)
  InvalidReference(path~ : String, index~ : Int, count~ : Int)
  InvalidLimit(path~ : String, count~ : Int, max~ : Int)
  InvalidAdaptiveRule(path~ : String, reason~ : String)
  InvalidJson(path~ : String, reason~ : String)
}

///|
pub fn is_finite(x : Double) -> Bool {
  !x.is_nan() && !x.is_inf()
}

///|
fn check_finite(path : String, x : Double) -> Unit raise ScoreValidationError {
  if !is_finite(x) {
    raise NonFiniteNumber(path~)
  }
}

///|
fn check_range(
  path : String,
  x : Double,
  min : Double,
  max : Double,
) -> Unit raise ScoreValidationError {
  check_finite(path, x)
  if x < min || x > max {
    raise OutOfRange(path~, value=x, min~, max~)
  }
}

///|
fn check_ref(
  path : String,
  idx : Int,
  count : Int,
) -> Unit raise ScoreValidationError {
  if idx < 0 || idx >= count {
    raise InvalidReference(path~, index=idx, count~)
  }
}

///|
pub fn validate_curve(
  curve : AutoCurve,
  path : String,
) -> Unit raise ScoreValidationError {
  if curve.target_param.length() == 0 {
    raise InvalidAdaptiveRule(path~, reason="empty automation target_param")
  }
  let n = curve.breakpoints.length()
  if n > MAX_BREAKPOINTS {
    raise InvalidLimit(path~, count=n, max=MAX_BREAKPOINTS)
  }
  let mut prev_t = -1.0
  for i in 0..<n {
    let bp = curve.breakpoints[i]
    let bp_path = "\{path}.breakpoints[\{i}]"
    check_finite("\{bp_path}.time_cycles", bp.time_cycles)
    check_finite("\{bp_path}.value", bp.value)
    if bp.time_cycles < 0.0 {
      raise OutOfRange(
        path="\{bp_path}.time_cycles",
        value=bp.time_cycles,
        min=0.0,
        max=MAX_LOOP_CYCLES,
      )
    }
    if i > 0 && bp.time_cycles < prev_t {
      raise NonMonotonicAutomation(
        path="\{bp_path}.time_cycles",
        index=i,
        prev=prev_t,
        curr=bp.time_cycles,
      )
    }
    prev_t = bp.time_cycles
  }
}

///|
fn validate_event(
  ev : EventV3,
  path : String,
  track_count : Int,
  orbit_count : Int,
  loop_cycles : Double,
  require_inside_loop : Bool,
) -> Unit raise ScoreValidationError {
  check_finite("\{path}.onset_cycles", ev.onset_cycles)
  if ev.onset_cycles < 0.0 ||
    (require_inside_loop && ev.onset_cycles >= loop_cycles) {
    raise OutOfRange(
      path="\{path}.onset_cycles",
      value=ev.onset_cycles,
      min=0.0,
      max=loop_cycles,
    )
  }
  check_finite("\{path}.dur_cycles", ev.dur_cycles)
  if ev.dur_cycles <= 0.0 || ev.dur_cycles > MAX_LOOP_CYCLES {
    raise OutOfRange(
      path="\{path}.dur_cycles",
      value=ev.dur_cycles,
      min=0.0,
      max=MAX_LOOP_CYCLES,
    )
  }
  check_ref("\{path}.track_id", ev.track_id, track_count)
  check_ref("\{path}.orbit", ev.orbit, orbit_count)
  check_range("\{path}.midi_note", ev.midi_note, -24.0, 151.0)
  check_range("\{path}.freq_hz", ev.freq_hz, 0.0, 24000.0)
  check_range("\{path}.velocity", ev.velocity, 0.0, 1.0)
  check_range("\{path}.gain", ev.gain, 0.0, 10.0)
  check_range("\{path}.pan", ev.pan, 0.0, 1.0)
  check_range("\{path}.attack", ev.attack, 0.0, 60.0)
  check_range("\{path}.decay", ev.decay, 0.0, 60.0)
  check_range("\{path}.sustain", ev.sustain, 0.0, 1.0)
  check_range("\{path}.release", ev.release, 0.0, 60.0)
  check_range("\{path}.cutoff_hz", ev.cutoff_hz, 10.0, 24000.0)
  check_range("\{path}.resonance", ev.resonance, 0.0, 50.0)
  check_range("\{path}.fm_index", ev.fm_index, 0.0, 100.0)
  check_range("\{path}.fm_ratio", ev.fm_ratio, 0.0, 100.0)
  check_range("\{path}.detune", ev.detune, -48.0, 48.0)
  check_range("\{path}.pw", ev.pw, 0.01, 0.99)
  check_range("\{path}.drive", ev.drive, 0.0, 50.0)
  check_range("\{path}.duck_amount", ev.duck_amount, 0.0, 1.0)
  check_range("\{path}.intensity_min", ev.intensity_min, 0.0, 1.0)
  check_range("\{path}.intensity_max", ev.intensity_max, 0.0, 1.0)
  if ev.intensity_min > ev.intensity_max {
    raise OutOfRange(
      path="\{path}.intensity_min",
      value=ev.intensity_min,
      min=0.0,
      max=ev.intensity_max,
    )
  }
  check_range("\{path}.mpe_bend", ev.mpe_bend, -96.0, 96.0)
  check_range("\{path}.mpe_slide", ev.mpe_slide, 0.0, 1.0)
  let c_len = ev.automation.length()
  if c_len > MAX_CURVES_PER_EVENT {
    raise InvalidLimit(
      path="\{path}.automation",
      count=c_len,
      max=MAX_CURVES_PER_EVENT,
    )
  }
  for j in 0..<c_len {
    validate_curve(ev.automation[j], "\{path}.automation[\{j}]")
  }
}

///|
pub fn validate_score(score : ScoreV3) -> Unit raise ScoreValidationError {
  if score.version != SCORE_IR_VERSION {
    raise UnsupportedVersion(got=score.version)
  }
  check_range("cps", score.cps, MIN_CPS, MAX_CPS)
  check_range(
    "loop_cycles",
    score.loop_cycles,
    MIN_LOOP_CYCLES,
    MAX_LOOP_CYCLES,
  )
  let loop_seconds = score.loop_cycles / score.cps
  check_finite("loop_seconds", loop_seconds)
  if loop_seconds <= 0.0 || loop_seconds > MAX_LOOP_SECONDS {
    raise OutOfRange(
      path="loop_seconds",
      value=loop_seconds,
      min=0.0,
      max=MAX_LOOP_SECONDS,
    )
  }
  check_range(
    "sample_rate",
    score.sample_rate,
    MIN_SAMPLE_RATE,
    MAX_SAMPLE_RATE,
  )
  let orbit_count = score.orbits.length()
  if orbit_count < 1 || orbit_count > MAX_ORBITS {
    raise InvalidLimit(path="orbits", count=orbit_count, max=MAX_ORBITS)
  }
  let track_count = score.tracks.length()
  if track_count < 1 || track_count > MAX_TRACKS {
    raise InvalidLimit(path="tracks", count=track_count, max=MAX_TRACKS)
  }
  let event_count = score.events.length()
  if event_count > MAX_EVENTS {
    raise InvalidLimit(path="events", count=event_count, max=MAX_EVENTS)
  }
  // Validate tracks
  for i in 0..<track_count {
    let tr = score.tracks[i]
    let p = "tracks[\{i}]"
    if tr.name.length() == 0 {
      raise InvalidAdaptiveRule(path="\{p}.name", reason="empty track name")
    }
    check_range("\{p}.gain", tr.gain, 0.0, 4.0)
    check_range("\{p}.pan", tr.pan, 0.0, 1.0)
    check_ref("\{p}.orbit", tr.orbit, orbit_count)
    check_range("\{p}.intensity_min", tr.intensity_min, 0.0, 1.0)
    check_range("\{p}.intensity_max", tr.intensity_max, 0.0, 1.0)
    if tr.intensity_min > tr.intensity_max {
      raise OutOfRange(
        path="\{p}.intensity_min",
        value=tr.intensity_min,
        min=0.0,
        max=tr.intensity_max,
      )
    }
  }
  // Validate orbits
  for i in 0..<orbit_count {
    let orb = score.orbits[i]
    let p = "orbits[\{i}]"
    check_range("\{p}.reverb_mix", orb.reverb_mix, 0.0, 4.0)
    check_range("\{p}.rt60", orb.rt60, 0.05, 30.0)
    check_range("\{p}.room_damp", orb.room_damp, 0.0, 1.0)
    check_range("\{p}.delay_time", orb.delay_time, 0.0, 4.0)
    check_range("\{p}.delay_fb", orb.delay_fb, 0.0, 0.99)
    check_range("\{p}.delay_mix", orb.delay_mix, 0.0, 4.0)
    check_range("\{p}.chorus_mix", orb.chorus_mix, 0.0, 4.0)
    check_range("\{p}.duck_depth", orb.duck_depth, 0.0, 1.0)
    check_range("\{p}.duck_release", orb.duck_release, 0.001, 10.0)
    if orb.sidechain_source != -1 {
      check_ref("\{p}.sidechain_source", orb.sidechain_source, orbit_count)
    }
  }
  // Validate master
  let m = score.master
  check_range("master.ceiling_db", m.ceiling_db, -24.0, 0.0)
  check_range("master.comp_thresh_db", m.comp_thresh_db, -60.0, 0.0)
  check_range("master.comp_ratio", m.comp_ratio, 1.0, 20.0)
  check_range("master.drive", m.drive, 0.0, 10.0)
  check_range("master.bass_mono_hz", m.bass_mono_hz, 0.0, 500.0)
  // Validate events
  for i in 0..<event_count {
    validate_event(
      score.events[i],
      "events[\{i}]",
      track_count,
      orbit_count,
      score.loop_cycles,
      true,
    )
  }
  // Validate adaptive graph
  let ag = score.adaptive
  if ag.beats_per_cycle < 1 || ag.beats_per_cycle > 32 {
    raise InvalidLimit(
      path="adaptive.beats_per_cycle",
      count=ag.beats_per_cycle,
      max=32,
    )
  }
  for i in 0..<ag.transitions.length() {
    let tr = ag.transitions[i]
    let p = "adaptive.transitions[\{i}]"
    if tr.id.length() == 0 {
      raise InvalidAdaptiveRule(path="\{p}.id", reason="empty transition id")
    }
    check_range("\{p}.quant_beats", tr.quant_beats, 0.0, 256.0)
    check_range("\{p}.crossfade_sec", tr.crossfade_sec, 0.0, 60.0)
  }
  for i in 0..<ag.stingers.length() {
    let st = ag.stingers[i]
    let p = "adaptive.stingers[\{i}]"
    if st.id.length() == 0 {
      raise InvalidAdaptiveRule(path="\{p}.id", reason="empty stinger id")
    }
    check_range("\{p}.quant_beats", st.quant_beats, 0.0, 256.0)
    check_range("\{p}.pickup_sec", st.pickup_sec, 0.0, 30.0)
    for j in 0..<st.events.length() {
      validate_event(
        st.events[j],
        "\{p}.events[\{j}]",
        track_count,
        orbit_count,
        score.loop_cycles,
        false,
      )
    }
  }
}
