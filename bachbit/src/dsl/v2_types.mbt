///|
pub type ParsedSong = CompiledProgram

///|
#derive(Debug, Eq)
pub(all) suberror DslError {
  CompileFailed(diagnostics~ : Array[Diagnostic], message~ : String)
  CyclicBinding(name~ : String, cycle~ : Array[String], span~ : TextSpan)
  FuelLimitExceeded(used~ : Int, limit~ : Int, span~ : TextSpan)
  InvalidSignal(message~ : String, span~ : TextSpan)
}

///|
#derive(Debug, Eq)
pub(all) struct EventV2 {
  onset_sec : Double
  dur_sec : Double
  midi : Double
  velocity : Double
  gain : Double
  pan : Double
  lpf : Double
  hpf : Double
  resonance : Double
  fm : Double
  fmh : Double
  wt_pos : Double
  vibrato_depth : Double
  vibrato_delay_ms : Double
  glide_sec : Double
  synth : String
  ftype : String
  sample_name : String
  stage_plane : @score.DepthPlane
  body_preset : String
  exciter_kind : String
  coupled : Bool
  mod_preset : String
  vintage : Double
  room : Double
  rt60 : Double
  delay : Double
  delayfb : Double
  chorus : Double
  cut_group : Int
  orbit : Int
  bar_index : Int
}

///|
pub fn EventV2::default() -> EventV2 {
  {
    onset_sec: 0.0,
    dur_sec: 0.25,
    midi: 60.0,
    velocity: 0.8,
    gain: 0.8,
    pan: 0.5,
    lpf: 14000.0,
    hpf: 20.0,
    resonance: 1.0,
    fm: 0.0,
    fmh: 1.0,
    wt_pos: 0.0,
    vibrato_depth: 0.0,
    vibrato_delay_ms: 250.0,
    glide_sec: 0.0,
    synth: "sine",
    ftype: "svf",
    sample_name: "",
    stage_plane: @score.Midground,
    body_preset: "",
    exciter_kind: "",
    coupled: false,
    mod_preset: "",
    vintage: 0.0,
    room: 0.0,
    rt60: 1.5,
    delay: 0.0,
    delayfb: 0.3,
    chorus: 0.0,
    cut_group: 0,
    orbit: 0,
    bar_index: 0,
  }
}

///|
#derive(Debug, Eq)
pub(all) struct CompiledSongV2 {
  song : ParsedSong
  tempo_map : @score.TempoMap
  total_bars : Int
  total_sec : Double
  section_arcs : Array[@score.SectionArc]
  track_curves : Array[(String, Array[@score.AutoCurve])]
  tape_amount : Double
  sympathetic_db : Double
  room_preset : String
  events : Array[EventV2]
  diagnostics : Array[Diagnostic]
  has_v2_features : Bool
}

///|
#derive(Debug, Eq)
pub(all) enum SignalWave {
  SigSine
  SigTri
  SigSaw
  SigCosine
  SigPerlin
  SigPerlin2
  SigRand
}

///|
#derive(Debug, Eq)
pub(all) enum SignalExpr {
  Const(Double)
  Wave(
    kind~ : SignalWave,
    rate~ : Double,
    lo~ : Double,
    hi~ : Double,
    is_exp~ : Bool,
    phase~ : Double,
    loop_bars~ : Double,
    seed~ : UInt64,
    span~ : TextSpan
  )
  Ramp(
    from~ : Double,
    to~ : Double,
    bars~ : Double,
    curve~ : @score.CurveKind,
    span~ : TextSpan
  )
  Env(
    points~ : Array[(Double, Double)],
    curve~ : @score.CurveKind,
    span~ : TextSpan
  )
}

///|
#derive(Debug, Eq)
pub(all) struct StageConfig {
  tape_amount : Double
  sympathetic_db : Double
  room_preset : String
}

///|
pub fn StageConfig::default() -> StageConfig {
  { tape_amount: 0.0, sympathetic_db: -36.0, room_preset: "hall" }
}

///|
#derive(Debug, Eq)
pub(all) struct HarmonySpec {
  name : String
  spans : Array[@harmony.HarmonicSpan]
  cadence_spans : Array[@harmony.HarmonicSpan]
  voicings : Array[Array[Int]]
  cadence_voicings : Array[Array[Int]]
  idiom : @harmony.VoicingIdiom
}

///|
#derive(Debug, Eq)
pub(all) struct V2Event {
  bar_start : Double
  bar_end : Double
  midi : Double
  is_sound : Bool
  sample_name : String
  velocity : Double
  gate_ratio : Double
  glide_sec : Double
  vibrato_depth : Double
  vibrato_delay_ms : Double
  ornament : @music.Ornament?
  span : TextSpan
}

///|
#derive(Debug, Eq)
pub(all) struct V2TrackState {
  sound : String
  ftype : String
  gain : Double
  pan : Double
  lpf : Double
  hpf : Double
  resonance : Double
  fm : Double
  fmh : Double
  wt_pos : Double
  detune : Double
  attack : Double
  decay : Double
  sustain : Double
  release : Double
  room : Double
  rt60 : Double
  delay : Double
  delayfb : Double
  chorus : Double
  duck : Double
  drive : Double
  cut_group : Int
  orbit : Int
  stage_plane : @score.DepthPlane
  body_preset : String
  exciter_kind : String
  coupled : Bool
  mod_preset : String
  vintage : Double
  rit_amount : Double
  humanize_ms : Double
  humanize_vel : Double
  breath_beats : Double
  during_start : Double
  during_end : Double
  intensity_min : Double
  intensity_max : Double
  voicing : Bool
  signals : Array[(String, SignalExpr)]
}

///|
pub fn V2TrackState::default(bars : Int) -> V2TrackState {
  {
    sound: "sine",
    ftype: "svf",
    gain: 0.8,
    pan: 0.5,
    lpf: 14000.0,
    hpf: 20.0,
    resonance: 1.0,
    fm: 0.0,
    fmh: 1.0,
    wt_pos: 0.0,
    detune: 0.0,
    attack: 0.005,
    decay: 0.1,
    sustain: 0.8,
    release: 0.1,
    room: 0.0,
    rt60: 1.5,
    delay: 0.0,
    delayfb: 0.3,
    chorus: 0.0,
    duck: 0.0,
    drive: 0.0,
    cut_group: 0,
    orbit: 0,
    stage_plane: @score.Midground,
    body_preset: "",
    exciter_kind: "",
    coupled: false,
    mod_preset: "",
    vintage: 0.0,
    rit_amount: 0.0,
    humanize_ms: 0.0,
    humanize_vel: 0.0,
    breath_beats: 0.0,
    during_start: 0.0,
    during_end: bars.to_double(),
    intensity_min: 0.0,
    intensity_max: 1.0,
    voicing: false,
    signals: [],
  }
}

///|
#derive(Debug, Eq)
pub(all) struct V2PatternValue {
  events : Array[V2Event]
  bars : Int
  state : V2TrackState
}
