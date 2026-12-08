///|
pub fn synth_kind_to_string(k : SynthKind) -> String {
  match k {
    Sine => "sine"
    Saw => "saw"
    Square => "square"
    Pulse => "pulse"
    Triangle => "triangle"
    Supersaw => "supersaw"
    Wavetable => "wavetable"
    Tzfm => "tzfm"
    KarplusStrong => "karplus_strong"
    Modal => "modal"
    Granular => "granular"
    DrumKick808 => "drum_kick_808"
    DrumSnare909 => "drum_snare_909"
    DrumHat => "drum_hat"
    DrumClap => "drum_clap"
    Zzfx => "zzfx"
    Bytebeat => "bytebeat"
    Sample => "sample"
  }
}

///|
pub fn synth_kind_from_string(
  s : String,
  path : String,
) -> SynthKind raise ScoreValidationError {
  match s {
    "sine" => Sine
    "saw" => Saw
    "square" => Square
    "pulse" => Pulse
    "triangle" => Triangle
    "supersaw" => Supersaw
    "wavetable" => Wavetable
    "tzfm" => Tzfm
    "karplus_strong" => KarplusStrong
    "modal" => Modal
    "granular" => Granular
    "drum_kick_808" => DrumKick808
    "drum_snare_909" => DrumSnare909
    "drum_hat" => DrumHat
    "drum_clap" => DrumClap
    "zzfx" => Zzfx
    "bytebeat" => Bytebeat
    "sample" => Sample
    _ => raise InvalidJson(path~, reason="unknown synth kind: \{s}")
  }
}

///|
pub fn filter_kind_to_string(k : FilterKind) -> String {
  match k {
    SvfLp => "svf_lp"
    SvfHp => "svf_hp"
    SvfBp => "svf_bp"
    SvfNotch => "svf_notch"
    MoogLadder => "moog_ladder"
    SallenKey => "sallen_key"
    Ms20 => "ms20"
    Formant => "formant"
  }
}

///|
pub fn filter_kind_from_string(
  s : String,
  path : String,
) -> FilterKind raise ScoreValidationError {
  match s {
    "svf_lp" => SvfLp
    "svf_hp" => SvfHp
    "svf_bp" => SvfBp
    "svf_notch" => SvfNotch
    "moog_ladder" => MoogLadder
    "sallen_key" => SallenKey
    "ms20" => Ms20
    "formant" => Formant
    _ => raise InvalidJson(path~, reason="unknown filter kind: \{s}")
  }
}

///|
pub fn curve_kind_to_string(k : CurveKind) -> String {
  match k {
    Hold => "hold"
    Linear => "linear"
    Exp => "exp"
    Smoothstep => "smoothstep"
    CubicHermite => "cubic_hermite"
  }
}

///|
pub fn curve_kind_from_string(
  s : String,
  path : String,
) -> CurveKind raise ScoreValidationError {
  match s {
    "hold" => Hold
    "linear" => Linear
    "exp" => Exp
    "smoothstep" => Smoothstep
    "cubic_hermite" => CubicHermite
    _ => raise InvalidJson(path~, reason="unknown curve kind: \{s}")
  }
}

///|
fn breakpoint_to_json(bp : AutoBreakpoint) -> Json {
  let m : Map[String, Json] = Map([])
  m["time_cycles"] = Json::number(bp.time_cycles)
  m["value"] = Json::number(bp.value)
  m["curve"] = Json::string(curve_kind_to_string(bp.curve))
  Json::object(m)
}

///|
fn curve_to_json(c : AutoCurve) -> Json {
  let m : Map[String, Json] = Map([])
  m["target_param"] = Json::string(c.target_param)
  let arr : Array[Json] = []
  for i in 0..<c.breakpoints.length() {
    arr.push(breakpoint_to_json(c.breakpoints[i]))
  }
  m["breakpoints"] = Json::array(arr)
  Json::object(m)
}

///|
fn event_to_json(ev : EventV3) -> Json {
  let m : Map[String, Json] = Map([])
  m["onset_cycles"] = Json::number(ev.onset_cycles)
  m["dur_cycles"] = Json::number(ev.dur_cycles)
  m["track_id"] = Json::number(ev.track_id.to_double())
  m["orbit"] = Json::number(ev.orbit.to_double())
  m["synth"] = Json::string(synth_kind_to_string(ev.synth))
  m["midi_note"] = Json::number(ev.midi_note)
  m["freq_hz"] = Json::number(ev.freq_hz)
  m["velocity"] = Json::number(ev.velocity)
  m["gain"] = Json::number(ev.gain)
  m["pan"] = Json::number(ev.pan)
  m["attack"] = Json::number(ev.attack)
  m["decay"] = Json::number(ev.decay)
  m["sustain"] = Json::number(ev.sustain)
  m["release"] = Json::number(ev.release)
  m["cutoff_hz"] = Json::number(ev.cutoff_hz)
  m["resonance"] = Json::number(ev.resonance)
  m["filter_kind"] = Json::string(filter_kind_to_string(ev.filter_kind))
  m["fm_index"] = Json::number(ev.fm_index)
  m["fm_ratio"] = Json::number(ev.fm_ratio)
  m["detune"] = Json::number(ev.detune)
  m["pw"] = Json::number(ev.pw)
  m["drive"] = Json::number(ev.drive)
  m["duck_amount"] = Json::number(ev.duck_amount)
  m["cut_group"] = Json::number(ev.cut_group.to_double())
  m["asset_id"] = Json::string(ev.asset_id)
  m["tuning_id"] = Json::string(ev.tuning_id)
  m["intensity_min"] = Json::number(ev.intensity_min)
  m["intensity_max"] = Json::number(ev.intensity_max)
  m["mpe_bend"] = Json::number(ev.mpe_bend)
  m["mpe_slide"] = Json::number(ev.mpe_slide)
  let autos : Array[Json] = []
  for i in 0..<ev.automation.length() {
    autos.push(curve_to_json(ev.automation[i]))
  }
  m["automation"] = Json::array(autos)
  Json::object(m)
}

///|
fn track_to_json(t : TrackV3) -> Json {
  let m : Map[String, Json] = Map([])
  m["id"] = Json::number(t.id.to_double())
  m["name"] = Json::string(t.name)
  m["gain"] = Json::number(t.gain)
  m["pan"] = Json::number(t.pan)
  m["orbit"] = Json::number(t.orbit.to_double())
  m["intensity_min"] = Json::number(t.intensity_min)
  m["intensity_max"] = Json::number(t.intensity_max)
  m["muted"] = Json::boolean(t.muted)
  Json::object(m)
}

///|
fn orbit_to_json(o : OrbitConfig) -> Json {
  let m : Map[String, Json] = Map([])
  m["reverb_mix"] = Json::number(o.reverb_mix)
  m["rt60"] = Json::number(o.rt60)
  m["room_damp"] = Json::number(o.room_damp)
  m["delay_time"] = Json::number(o.delay_time)
  m["delay_fb"] = Json::number(o.delay_fb)
  m["delay_mix"] = Json::number(o.delay_mix)
  m["chorus_mix"] = Json::number(o.chorus_mix)
  m["duck_depth"] = Json::number(o.duck_depth)
  m["duck_release"] = Json::number(o.duck_release)
  m["sidechain_source"] = Json::number(o.sidechain_source.to_double())
  Json::object(m)
}

///|
fn master_to_json(mc : MasterConfig) -> Json {
  let m : Map[String, Json] = Map([])
  m["ceiling_db"] = Json::number(mc.ceiling_db)
  m["comp_thresh_db"] = Json::number(mc.comp_thresh_db)
  m["comp_ratio"] = Json::number(mc.comp_ratio)
  m["drive"] = Json::number(mc.drive)
  m["bass_mono_hz"] = Json::number(mc.bass_mono_hz)
  Json::object(m)
}

///|
fn transition_to_json(tr : TransitionRule) -> Json {
  let m : Map[String, Json] = Map([])
  m["id"] = Json::string(tr.id)
  m["from_state"] = Json::string(tr.from_state)
  m["to_state"] = Json::string(tr.to_state)
  m["quant_beats"] = Json::number(tr.quant_beats)
  m["priority"] = Json::number(tr.priority.to_double())
  m["crossfade_sec"] = Json::number(tr.crossfade_sec)
  Json::object(m)
}

///|
fn stinger_to_json(st : Stinger) -> Json {
  let m : Map[String, Json] = Map([])
  m["id"] = Json::string(st.id)
  m["quant_beats"] = Json::number(st.quant_beats)
  m["pickup_sec"] = Json::number(st.pickup_sec)
  let evs : Array[Json] = []
  for i in 0..<st.events.length() {
    evs.push(event_to_json(st.events[i]))
  }
  m["events"] = Json::array(evs)
  Json::object(m)
}

///|
fn adaptive_to_json(ag : AdaptiveGraph) -> Json {
  let m : Map[String, Json] = Map([])
  m["initial_state"] = Json::string(ag.initial_state)
  let states : Array[Json] = []
  for i in 0..<ag.states.length() {
    states.push(Json::string(ag.states[i]))
  }
  m["states"] = Json::array(states)
  let trs : Array[Json] = []
  for i in 0..<ag.transitions.length() {
    trs.push(transition_to_json(ag.transitions[i]))
  }
  m["transitions"] = Json::array(trs)
  let sts : Array[Json] = []
  for i in 0..<ag.stingers.length() {
    sts.push(stinger_to_json(ag.stingers[i]))
  }
  m["stingers"] = Json::array(sts)
  m["beats_per_cycle"] = Json::number(ag.beats_per_cycle.to_double())
  Json::object(m)
}

///|
pub fn to_json(score : ScoreV3) -> Json {
  let m : Map[String, Json] = Map([])
  m["version"] = Json::number(score.version.to_double())
  m["cps"] = Json::number(score.cps)
  m["loop_cycles"] = Json::number(score.loop_cycles)
  m["sample_rate"] = Json::number(score.sample_rate)
  let trs : Array[Json] = []
  for i in 0..<score.tracks.length() {
    trs.push(track_to_json(score.tracks[i]))
  }
  m["tracks"] = Json::array(trs)
  let evs : Array[Json] = []
  for i in 0..<score.events.length() {
    evs.push(event_to_json(score.events[i]))
  }
  m["events"] = Json::array(evs)
  let orbs : Array[Json] = []
  for i in 0..<score.orbits.length() {
    orbs.push(orbit_to_json(score.orbits[i]))
  }
  m["orbits"] = Json::array(orbs)
  m["master"] = master_to_json(score.master)
  m["adaptive"] = adaptive_to_json(score.adaptive)
  Json::object(m)
}

///|
pub fn to_json_string(score : ScoreV3) -> String {
  to_json(score).stringify()
}

///|
fn as_object(
  j : Json,
  path : String,
) -> Map[String, Json] raise ScoreValidationError {
  match j {
    Object(m) => m
    _ => raise InvalidJson(path~, reason="expected JSON object")
  }
}

///|
fn as_array(j : Json, path : String) -> Array[Json] raise ScoreValidationError {
  match j {
    Array(a) => a
    _ => raise InvalidJson(path~, reason="expected JSON array")
  }
}

///|
fn get_field(
  m : Map[String, Json],
  key : String,
  path : String,
) -> Json raise ScoreValidationError {
  match m.get(key) {
    Some(v) => v
    None => raise InvalidJson(path="\{path}.\{key}", reason="missing field")
  }
}

///|
fn get_num(
  m : Map[String, Json],
  key : String,
  path : String,
) -> Double raise ScoreValidationError {
  let full = "\{path}.\{key}"
  match get_field(m, key, path) {
    Number(n, ..) => {
      check_finite(full, n)
      n
    }
    _ => raise InvalidJson(path=full, reason="expected finite number")
  }
}

///|
fn get_int(
  m : Map[String, Json],
  key : String,
  path : String,
) -> Int raise ScoreValidationError {
  let full = "\{path}.\{key}"
  let n = get_num(m, key, path)
  let i = n.to_int()
  if i.to_double() != n {
    raise InvalidJson(path=full, reason="expected integer")
  }
  i
}

///|
fn get_str(
  m : Map[String, Json],
  key : String,
  path : String,
) -> String raise ScoreValidationError {
  let full = "\{path}.\{key}"
  match get_field(m, key, path) {
    String(s) => s
    _ => raise InvalidJson(path=full, reason="expected string")
  }
}

///|
fn get_bool(
  m : Map[String, Json],
  key : String,
  path : String,
) -> Bool raise ScoreValidationError {
  let full = "\{path}.\{key}"
  match get_field(m, key, path) {
    True => true
    False => false
    _ => raise InvalidJson(path=full, reason="expected boolean")
  }
}

///|
fn breakpoint_from_json(
  j : Json,
  path : String,
) -> AutoBreakpoint raise ScoreValidationError {
  let m = as_object(j, path)
  {
    time_cycles: get_num(m, "time_cycles", path),
    value: get_num(m, "value", path),
    curve: curve_kind_from_string(
      get_str(m, "curve", path),
      "\{path}.curve",
    ),
  }
}

///|
fn curve_from_json(
  j : Json,
  path : String,
) -> AutoCurve raise ScoreValidationError {
  let m = as_object(j, path)
  let target_param = get_str(m, "target_param", path)
  let raw_bps = as_array(
    get_field(m, "breakpoints", path),
    "\{path}.breakpoints",
  )
  let breakpoints : Array[AutoBreakpoint] = []
  for i in 0..<raw_bps.length() {
    breakpoints.push(
      breakpoint_from_json(raw_bps[i], "\{path}.breakpoints[\{i}]"),
    )
  }
  { target_param, breakpoints }
}

///|
fn event_from_json(
  j : Json,
  path : String,
) -> EventV3 raise ScoreValidationError {
  let m = as_object(j, path)
  let raw_auto = as_array(
    get_field(m, "automation", path),
    "\{path}.automation",
  )
  let automation : Array[AutoCurve] = []
  for i in 0..<raw_auto.length() {
    automation.push(curve_from_json(raw_auto[i], "\{path}.automation[\{i}]"))
  }
  {
    onset_cycles: get_num(m, "onset_cycles", path),
    dur_cycles: get_num(m, "dur_cycles", path),
    track_id: get_int(m, "track_id", path),
    orbit: get_int(m, "orbit", path),
    synth: synth_kind_from_string(get_str(m, "synth", path), "\{path}.synth"),
    midi_note: get_num(m, "midi_note", path),
    freq_hz: get_num(m, "freq_hz", path),
    velocity: get_num(m, "velocity", path),
    gain: get_num(m, "gain", path),
    pan: get_num(m, "pan", path),
    attack: get_num(m, "attack", path),
    decay: get_num(m, "decay", path),
    sustain: get_num(m, "sustain", path),
    release: get_num(m, "release", path),
    cutoff_hz: get_num(m, "cutoff_hz", path),
    resonance: get_num(m, "resonance", path),
    filter_kind: filter_kind_from_string(
      get_str(m, "filter_kind", path),
      "\{path}.filter_kind",
    ),
    fm_index: get_num(m, "fm_index", path),
    fm_ratio: get_num(m, "fm_ratio", path),
    detune: get_num(m, "detune", path),
    pw: get_num(m, "pw", path),
    drive: get_num(m, "drive", path),
    duck_amount: get_num(m, "duck_amount", path),
    cut_group: get_int(m, "cut_group", path),
    asset_id: get_str(m, "asset_id", path),
    tuning_id: get_str(m, "tuning_id", path),
    intensity_min: get_num(m, "intensity_min", path),
    intensity_max: get_num(m, "intensity_max", path),
    mpe_bend: get_num(m, "mpe_bend", path),
    mpe_slide: get_num(m, "mpe_slide", path),
    automation,
  }
}

///|
fn track_from_json(
  j : Json,
  path : String,
) -> TrackV3 raise ScoreValidationError {
  let m = as_object(j, path)
  {
    id: get_int(m, "id", path),
    name: get_str(m, "name", path),
    gain: get_num(m, "gain", path),
    pan: get_num(m, "pan", path),
    orbit: get_int(m, "orbit", path),
    intensity_min: get_num(m, "intensity_min", path),
    intensity_max: get_num(m, "intensity_max", path),
    muted: get_bool(m, "muted", path),
  }
}

///|
fn orbit_from_json(
  j : Json,
  path : String,
) -> OrbitConfig raise ScoreValidationError {
  let m = as_object(j, path)
  {
    reverb_mix: get_num(m, "reverb_mix", path),
    rt60: get_num(m, "rt60", path),
    room_damp: get_num(m, "room_damp", path),
    delay_time: get_num(m, "delay_time", path),
    delay_fb: get_num(m, "delay_fb", path),
    delay_mix: get_num(m, "delay_mix", path),
    chorus_mix: get_num(m, "chorus_mix", path),
    duck_depth: get_num(m, "duck_depth", path),
    duck_release: get_num(m, "duck_release", path),
    sidechain_source: get_int(m, "sidechain_source", path),
  }
}

///|
fn master_from_json(
  j : Json,
  path : String,
) -> MasterConfig raise ScoreValidationError {
  let m = as_object(j, path)
  {
    ceiling_db: get_num(m, "ceiling_db", path),
    comp_thresh_db: get_num(m, "comp_thresh_db", path),
    comp_ratio: get_num(m, "comp_ratio", path),
    drive: get_num(m, "drive", path),
    bass_mono_hz: get_num(m, "bass_mono_hz", path),
  }
}

///|
fn transition_from_json(
  j : Json,
  path : String,
) -> TransitionRule raise ScoreValidationError {
  let m = as_object(j, path)
  {
    id: get_str(m, "id", path),
    from_state: get_str(m, "from_state", path),
    to_state: get_str(m, "to_state", path),
    quant_beats: get_num(m, "quant_beats", path),
    priority: get_int(m, "priority", path),
    crossfade_sec: get_num(m, "crossfade_sec", path),
  }
}

///|
fn stinger_from_json(
  j : Json,
  path : String,
) -> Stinger raise ScoreValidationError {
  let m = as_object(j, path)
  let raw_evs = as_array(get_field(m, "events", path), "\{path}.events")
  let events : Array[EventV3] = []
  for i in 0..<raw_evs.length() {
    events.push(event_from_json(raw_evs[i], "\{path}.events[\{i}]"))
  }
  {
    id: get_str(m, "id", path),
    quant_beats: get_num(m, "quant_beats", path),
    pickup_sec: get_num(m, "pickup_sec", path),
    events,
  }
}

///|
fn adaptive_from_json(
  j : Json,
  path : String,
) -> AdaptiveGraph raise ScoreValidationError {
  let m = as_object(j, path)
  let raw_states = as_array(get_field(m, "states", path), "\{path}.states")
  let states : Array[String] = []
  for i in 0..<raw_states.length() {
    match raw_states[i] {
      String(s) => states.push(s)
      _ =>
        raise InvalidJson(
          path="\{path}.states[\{i}]",
          reason="expected string",
        )
    }
  }
  let raw_trs = as_array(
    get_field(m, "transitions", path),
    "\{path}.transitions",
  )
  let transitions : Array[TransitionRule] = []
  for i in 0..<raw_trs.length() {
    transitions.push(
      transition_from_json(raw_trs[i], "\{path}.transitions[\{i}]"),
    )
  }
  let raw_sts = as_array(get_field(m, "stingers", path), "\{path}.stingers")
  let stingers : Array[Stinger] = []
  for i in 0..<raw_sts.length() {
    stingers.push(stinger_from_json(raw_sts[i], "\{path}.stingers[\{i}]"))
  }
  {
    initial_state: get_str(m, "initial_state", path),
    states,
    transitions,
    stingers,
    beats_per_cycle: get_int(m, "beats_per_cycle", path),
  }
}

///|
pub fn from_json(json : Json) -> ScoreV3 raise ScoreValidationError {
  let m = as_object(json, "score")
  let version = get_int(m, "version", "score")
  if version != SCORE_IR_VERSION {
    raise UnsupportedVersion(got=version)
  }
  let raw_tracks = as_array(get_field(m, "tracks", "score"), "score.tracks")
  let tracks : Array[TrackV3] = []
  for i in 0..<raw_tracks.length() {
    tracks.push(track_from_json(raw_tracks[i], "score.tracks[\{i}]"))
  }
  let raw_events = as_array(get_field(m, "events", "score"), "score.events")
  let events : Array[EventV3] = []
  for i in 0..<raw_events.length() {
    events.push(event_from_json(raw_events[i], "score.events[\{i}]"))
  }
  let raw_orbits = as_array(get_field(m, "orbits", "score"), "score.orbits")
  let orbits : Array[OrbitConfig] = []
  for i in 0..<raw_orbits.length() {
    orbits.push(orbit_from_json(raw_orbits[i], "score.orbits[\{i}]"))
  }
  let score : ScoreV3 = {
    version,
    cps: get_num(m, "cps", "score"),
    loop_cycles: get_num(m, "loop_cycles", "score"),
    sample_rate: get_num(m, "sample_rate", "score"),
    tracks,
    events,
    orbits,
    master: master_from_json(get_field(m, "master", "score"), "score.master"),
    adaptive: adaptive_from_json(
      get_field(m, "adaptive", "score"),
      "score.adaptive",
    ),
  }
  validate_score(score)
  score
}

///|
pub fn from_json_string(input : String) -> ScoreV3 raise ScoreValidationError {
  let parsed = @json.parse(input, reject_duplicate_keys=true) catch {
    err => raise InvalidJson(path="score", reason=err.to_string())
  }
  from_json(parsed)
}
