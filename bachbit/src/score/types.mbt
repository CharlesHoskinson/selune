///|
pub const SCORE_IR_VERSION : Int = 3

///|
pub const MAX_EVENTS : Int = 100000

///|
pub const MAX_TRACKS : Int = 32

///|
pub const MAX_ORBITS : Int = 16

///|
pub const MAX_CURVES_PER_EVENT : Int = 16

///|
pub const MAX_BREAKPOINTS : Int = 1024

///|
pub const MIN_CPS : Double = 0.01

///|
pub const MAX_CPS : Double = 10.0

///|
pub const MIN_LOOP_CYCLES : Double = 0.0625

///|
pub const MAX_LOOP_CYCLES : Double = 1024.0

///|
pub const MAX_LOOP_SECONDS : Double = 2048.0

///|
pub const MIN_SAMPLE_RATE : Double = 1000.0

///|
pub const MAX_SAMPLE_RATE : Double = 192000.0

///|
#derive(Debug, Eq)
pub(all) enum SynthKind {
  Sine
  Saw
  Square
  Pulse
  Triangle
  Supersaw
  Wavetable
  Tzfm
  KarplusStrong
  Modal
  Granular
  DrumKick808
  DrumSnare909
  DrumHat
  DrumClap
  Zzfx
  Bytebeat
  Sample
}

///|
#derive(Debug, Eq)
pub(all) enum FilterKind {
  SvfLp
  SvfHp
  SvfBp
  SvfNotch
  MoogLadder
  SallenKey
  Ms20
  Formant
}

///|
#derive(Debug, Eq)
pub(all) enum CurveKind {
  Hold
  Linear
  Exp
  Smoothstep
  CubicHermite
}

///|
#derive(Debug, Eq)
pub(all) struct AutoBreakpoint {
  time_cycles : Double
  value : Double
  curve : CurveKind
}

///|
#derive(Debug, Eq)
pub(all) struct AutoCurve {
  target_param : String
  breakpoints : Array[AutoBreakpoint]
}

///|
pub fn AutoCurve::eval_at(self : AutoCurve, t : Double) -> Double {
  let n = self.breakpoints.length()
  if n == 0 {
    return 0.0
  }
  let first = self.breakpoints[0]
  if t <= first.time_cycles || n == 1 {
    return first.value
  }
  let last = self.breakpoints[n - 1]
  if t >= last.time_cycles {
    return last.value
  }
  // Binary search for largest index lo where breakpoints[lo].time_cycles <= t
  let mut lo = 0
  let mut hi = n - 1
  while lo + 1 < hi {
    let mid = lo + (hi - lo) / 2
    if self.breakpoints[mid].time_cycles <= t {
      lo = mid
    } else {
      hi = mid
    }
  }
  let b0 = self.breakpoints[lo]
  let b1 = self.breakpoints[lo + 1]
  let dt = b1.time_cycles - b0.time_cycles
  if dt <= 0.0 {
    return b1.value
  }
  let raw_u = (t - b0.time_cycles) / dt
  let u = if raw_u < 0.0 {
    0.0
  } else if raw_u > 1.0 {
    1.0
  } else {
    raw_u
  }
  match b0.curve {
    Hold => b0.value
    Linear => b0.value + (b1.value - b0.value) * u
    Exp => {
      let shaped = @math.pow(u, 2.0)
      b0.value + (b1.value - b0.value) * shaped
    }
    Smoothstep => {
      let s = u * u * (3.0 - 2.0 * u)
      b0.value + (b1.value - b0.value) * s
    }
    CubicHermite => {
      // Catmull-Rom tangents in normalized parameter u in [0, 1]
      let p0 = if lo > 0 { self.breakpoints[lo - 1].value } else { b0.value }
      let p1 = b0.value
      let p2 = b1.value
      let p3 = if lo + 2 < n {
        self.breakpoints[lo + 2].value
      } else {
        b1.value
      }
      let m1 = 0.5 * (p2 - p0)
      let m2 = 0.5 * (p3 - p1)
      let u2 = u * u
      let u3 = u2 * u
      let h00 = 2.0 * u3 - 3.0 * u2 + 1.0
      let h10 = u3 - 2.0 * u2 + u
      let h01 = -2.0 * u3 + 3.0 * u2
      let h11 = u3 - u2
      h00 * p1 + h10 * m1 + h01 * p2 + h11 * m2
    }
  }
}

///|
#derive(Debug, Eq)
pub(all) struct EventV3 {
  onset_cycles : Double
  dur_cycles : Double
  track_id : Int
  orbit : Int
  synth : SynthKind
  midi_note : Double
  freq_hz : Double
  velocity : Double
  gain : Double
  pan : Double
  attack : Double
  decay : Double
  sustain : Double
  release : Double
  cutoff_hz : Double
  resonance : Double
  filter_kind : FilterKind
  fm_index : Double
  fm_ratio : Double
  detune : Double
  pw : Double
  drive : Double
  duck_amount : Double
  cut_group : Int
  asset_id : String
  tuning_id : String
  intensity_min : Double
  intensity_max : Double
  mpe_bend : Double
  mpe_slide : Double
  automation : Array[AutoCurve]
}

///|
pub fn EventV3::default_note(
  onset_cycles~ : Double,
  dur_cycles~ : Double,
  midi_note? : Double = 60.0,
  track_id? : Int = 0,
  orbit? : Int = 0,
  synth? : SynthKind = Sine,
) -> EventV3 {
  let freq_hz = 440.0 * @math.pow(2.0, (midi_note - 69.0) / 12.0)
  {
    onset_cycles,
    dur_cycles,
    track_id,
    orbit,
    synth,
    midi_note,
    freq_hz,
    velocity: 0.8,
    gain: 0.8,
    pan: 0.5,
    attack: 0.005,
    decay: 0.08,
    sustain: 0.7,
    release: 0.1,
    cutoff_hz: 16000.0,
    resonance: 0.707,
    filter_kind: SvfLp,
    fm_index: 0.0,
    fm_ratio: 1.0,
    detune: 0.0,
    pw: 0.5,
    drive: 0.0,
    duck_amount: 0.0,
    cut_group: -1,
    asset_id: "",
    tuning_id: "12tet",
    intensity_min: 0.0,
    intensity_max: 1.0,
    mpe_bend: 0.0,
    mpe_slide: 0.0,
    automation: [],
  }
}

///|
#derive(Debug, Eq)
pub(all) struct TrackV3 {
  id : Int
  name : String
  gain : Double
  pan : Double
  orbit : Int
  intensity_min : Double
  intensity_max : Double
  muted : Bool
}

///|
pub fn TrackV3::default(id~ : Int, name~ : String) -> TrackV3 {
  {
    id,
    name,
    gain: 1.0,
    pan: 0.5,
    orbit: 0,
    intensity_min: 0.0,
    intensity_max: 1.0,
    muted: false,
  }
}

///|
#derive(Debug, Eq)
pub(all) struct OrbitConfig {
  reverb_mix : Double
  rt60 : Double
  room_damp : Double
  delay_time : Double
  delay_fb : Double
  delay_mix : Double
  chorus_mix : Double
  duck_depth : Double
  duck_release : Double
  sidechain_source : Int
}

///|
pub fn OrbitConfig::default() -> OrbitConfig {
  {
    reverb_mix: 0.2,
    rt60: 1.8,
    room_damp: 0.35,
    delay_time: 0.25,
    delay_fb: 0.35,
    delay_mix: 0.0,
    chorus_mix: 0.0,
    duck_depth: 0.0,
    duck_release: 0.15,
    sidechain_source: -1,
  }
}

///|
#derive(Debug, Eq)
pub(all) struct MasterConfig {
  ceiling_db : Double
  comp_thresh_db : Double
  comp_ratio : Double
  drive : Double
  bass_mono_hz : Double
}

///|
pub fn MasterConfig::default() -> MasterConfig {
  {
    ceiling_db: -0.5,
    comp_thresh_db: -12.0,
    comp_ratio: 2.5,
    drive: 0.0,
    bass_mono_hz: 120.0,
  }
}

///|
#derive(Debug, Eq)
pub(all) struct TransitionRule {
  id : String
  from_state : String
  to_state : String
  quant_beats : Double
  priority : Int
  crossfade_sec : Double
}

///|
#derive(Debug, Eq)
pub(all) struct Stinger {
  id : String
  quant_beats : Double
  pickup_sec : Double
  events : Array[EventV3]
}

///|
#derive(Debug, Eq)
pub(all) struct AdaptiveGraph {
  initial_state : String
  states : Array[String]
  transitions : Array[TransitionRule]
  stingers : Array[Stinger]
  beats_per_cycle : Int
}

///|
pub fn AdaptiveGraph::empty() -> AdaptiveGraph {
  {
    initial_state: "default",
    states: ["default"],
    transitions: [],
    stingers: [],
    beats_per_cycle: 4,
  }
}

///|
#derive(Debug, Eq)
pub(all) struct ScoreV3 {
  version : Int
  cps : Double
  loop_cycles : Double
  sample_rate : Double
  tracks : Array[TrackV3]
  events : Array[EventV3]
  orbits : Array[OrbitConfig]
  master : MasterConfig
  adaptive : AdaptiveGraph
}

///|
pub fn ScoreV3::default() -> ScoreV3 {
  {
    version: SCORE_IR_VERSION,
    cps: 0.5,
    loop_cycles: 4.0,
    sample_rate: 48000.0,
    tracks: [TrackV3::default(id=0, name="main")],
    events: [],
    orbits: [OrbitConfig::default()],
    master: MasterConfig::default(),
    adaptive: AdaptiveGraph::empty(),
  }
}
