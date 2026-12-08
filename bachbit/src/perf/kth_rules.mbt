///|
/// Maximum allowable onset drift (0.5 ms) between companion polyphonic voices
/// after KTH SyncOnMel synchronization.
pub const MAX_SYNC_DRIFT_SEC : Double = 0.0005

///|
/// Minimum positive sounding note duration (15 ms) enforced by duration clamps.
pub const MIN_NOTE_DUR_SEC : Double = 0.015

///|
/// Typed validation errors for KTH kinematics, ritardando weights, and microtiming jitter.
#derive(Debug, Eq)
pub(all) suberror PerfError {
  InvalidKinematics(q~ : Double, message~ : String)
  InvalidRitardWeight(k~ : Double, message~ : String)
  InvalidTimingJitter(ms~ : Double, max_ms~ : Double)
  InvalidParameter(message~ : String)
}

///|
/// Configuration weights for the KTH Director Musices expressive performance pipeline.
#derive(Debug, Eq)
pub(all) struct KthConfig {
  k_phrase_arch : Double
  k_final_rit : Double
  k_melodic_charge : Double
  k_harmonic_charge : Double
  k_high_loud : Double
  k_dur_contrast : Double
  k_punctuation : Double
  vibrato_onset_ms : Double
  ritard_q : Double
  turn_frac : Double
}

///|
/// Canonical KTH rule palette (inspired by Director Musices `dm-default.pal`).
pub fn KthConfig::default() -> KthConfig {
  {
    k_phrase_arch: 1.2,
    k_final_rit: 1.0,
    k_melodic_charge: 0.8,
    k_harmonic_charge: 0.8,
    k_high_loud: 0.6,
    k_dur_contrast: 0.7,
    k_punctuation: 0.9,
    vibrato_onset_ms: 350.0,
    ritard_q: 3.0,
    turn_frac: 0.42,
  }
}

///|
/// Neutral zero-weight KTH configuration for literal score playback.
pub fn KthConfig::literal() -> KthConfig {
  {
    k_phrase_arch: 0.0,
    k_final_rit: 0.0,
    k_melodic_charge: 0.0,
    k_harmonic_charge: 0.0,
    k_high_loud: 0.0,
    k_dur_contrast: 0.0,
    k_punctuation: 0.0,
    vibrato_onset_ms: 350.0,
    ritard_q: 3.0,
    turn_frac: 0.45,
  }
}

///|
/// Baroque performance KTH preset: crisp punctuation, moderate phrase arch, clear charge.
pub fn KthConfig::baroque() -> KthConfig {
  {
    k_phrase_arch: 1.0,
    k_final_rit: 0.9,
    k_melodic_charge: 0.9,
    k_harmonic_charge: 0.8,
    k_high_loud: 0.5,
    k_dur_contrast: 0.85,
    k_punctuation: 1.05,
    vibrato_onset_ms: 420.0,
    ritard_q: 3.0,
    turn_frac: 0.38,
  }
}

///|
/// Jazz performance KTH preset: lighter macro rubato so rhythm-section groove leads.
pub fn KthConfig::jazz() -> KthConfig {
  {
    k_phrase_arch: 0.45,
    k_final_rit: 0.4,
    k_melodic_charge: 0.75,
    k_harmonic_charge: 0.7,
    k_high_loud: 0.55,
    k_dur_contrast: 0.5,
    k_punctuation: 0.6,
    vibrato_onset_ms: 350.0,
    ritard_q: 3.0,
    turn_frac: 0.48,
  }
}

///|
/// Romantic/Orchestral KTH preset: broad phrase arches, lush ritardando, rich vibrato.
pub fn KthConfig::orchestral() -> KthConfig {
  {
    k_phrase_arch: 1.45,
    k_final_rit: 1.15,
    k_melodic_charge: 0.95,
    k_harmonic_charge: 1.0,
    k_high_loud: 0.75,
    k_dur_contrast: 0.65,
    k_punctuation: 0.85,
    vibrato_onset_ms: 350.0,
    ritard_q: 3.0,
    turn_frac: 0.44,
  }
}

///|
/// Hierarchical phrase span descriptor (`level` 4=section, 5=phrase, 6=subphrase, 7=motive).
#derive(Debug, Eq)
pub(all) struct PhraseSpan {
  start_sec : Double
  end_sec : Double
  level : Int
  turn_frac : Double
  is_final : Bool
}

///|
/// Expressive performance note carrying nominal/warped timing, harmonic context,
/// delayed vibrato state, and intra-note Score IR v3 automation curves.
#derive(Debug, Eq)
pub(all) struct PerfNote {
  onset_sec : Double
  dur_sec : Double
  midi : Int
  velocity : Double
  track_id : Int
  voice_id : Int
  phrase_pos : Double
  is_final_phrase : Bool
  chord_root_pc : Int
  key_root_pc : Int
  vibrato_depth : Double
  vibrato_delay_ms : Double
  automation : Array[@score.AutoCurve]
}

///|
/// Construct a `PerfNote` with sensible expressive defaults.
pub fn PerfNote::new(
  onset_sec~ : Double,
  dur_sec~ : Double,
  midi~ : Int,
  velocity? : Double = 0.78,
  track_id? : Int = 0,
  voice_id? : Int = 0,
  phrase_pos? : Double = 0.0,
  is_final_phrase? : Bool = false,
  chord_root_pc? : Int = 0,
  key_root_pc? : Int = 0,
  vibrato_depth? : Double = 0.0,
  vibrato_delay_ms? : Double = 350.0,
  automation? : Array[@score.AutoCurve] = [],
) -> PerfNote {
  {
    onset_sec: if onset_sec.is_nan() || onset_sec < 0.0 { 0.0 } else { onset_sec },
    dur_sec: if dur_sec.is_nan() || dur_sec < MIN_NOTE_DUR_SEC {
      MIN_NOTE_DUR_SEC
    } else {
      dur_sec
    },
    midi,
    velocity: clamp_perf(velocity, 0.05, 1.0),
    track_id,
    voice_id,
    phrase_pos: clamp_perf(phrase_pos, 0.0, 1.0),
    is_final_phrase,
    chord_root_pc: @harmony.mod_pos(chord_root_pc, 12),
    key_root_pc: @harmony.mod_pos(key_root_pc, 12),
    vibrato_depth: clamp_perf(vibrato_depth, 0.0, 2.0),
    vibrato_delay_ms: clamp_perf(vibrato_delay_ms, 0.0, 2000.0),
    automation,
  }
}

///|
/// Convert a `PerfNote` into a Score IR v3 `EventV3` at the given cycles-per-second rate.
pub fn PerfNote::to_event_v3(
  self : PerfNote,
  cps? : Double = 0.5,
  orbit? : Int = 0,
  synth? : @score.SynthKind = @score.SynthKind::KarplusStrong,
) -> @score.EventV3 {
  let safe_cps = if cps.is_nan() || cps <= 0.0 { 0.5 } else { cps }
  let onset_cycles = self.onset_sec * safe_cps
  let dur_cycles = if self.dur_sec * safe_cps > 0.0001 {
    self.dur_sec * safe_cps
  } else {
    0.0001
  }
  let base = @score.EventV3::default_note(
    onset_cycles~,
    dur_cycles~,
    midi_note=self.midi.to_double(),
    track_id=self.track_id,
    orbit~,
    synth~,
  )
  let curves : Array[@score.AutoCurve] = []
  for i in 0..<self.automation.length() {
    curves.push(self.automation[i])
  }
  {
    onset_cycles: base.onset_cycles,
    dur_cycles: base.dur_cycles,
    track_id: base.track_id,
    orbit: base.orbit,
    synth: base.synth,
    midi_note: base.midi_note,
    freq_hz: base.freq_hz,
    velocity: clamp_perf(self.velocity, 0.0, 1.0),
    gain: base.gain,
    pan: base.pan,
    attack: base.attack,
    decay: base.decay,
    sustain: base.sustain,
    release: base.release,
    cutoff_hz: base.cutoff_hz,
    resonance: base.resonance,
    filter_kind: base.filter_kind,
    fm_index: base.fm_index,
    fm_ratio: base.fm_ratio,
    detune: base.detune,
    pw: base.pw,
    drive: base.drive,
    duck_amount: base.duck_amount,
    cut_group: base.cut_group,
    asset_id: base.asset_id,
    tuning_id: base.tuning_id,
    intensity_min: base.intensity_min,
    intensity_max: base.intensity_max,
    mpe_bend: base.mpe_bend,
    mpe_slide: base.mpe_slide,
    automation: curves,
  }
}

///|
/// Virtual SyncOnMel anchor pairing a nominal ensemble onset with its warped performance time.
#derive(Debug, Eq)
pub(all) struct SyncAnchor {
  nominal_onset : Double
  warped_onset : Double
  nominal_ioi : Double
  leader_voice_id : Int
  leader_melodic_charge : Double
}

///|
fn clamp_perf(v : Double, lo : Double, hi : Double) -> Double {
  if v.is_nan() {
    lo
  } else if v < lo {
    lo
  } else if v > hi {
    hi
  } else {
    v
  }
}

///|
fn is_finite_perf(v : Double) -> Bool {
  !v.is_nan() && !v.is_inf()
}

///|
fn db_to_gain(db : Double) -> Double {
  @math.pow(10.0, clamp_perf(db, -24.0, 24.0) / 20.0)
}

///|
/// Exact KTH Director Musices circle-of-fifths Melodic Charge (`dm-frules1.lsp`).
/// Measures tonal remarkableness of `midi_or_pc` relative to `chord_root_pc` (0.0..6.5).
pub fn melodic_charge(midi_or_pc : Int, chord_root_pc : Int) -> Double {
  let d = @harmony.mod_pos(midi_or_pc - chord_root_pc, 12)
  match d {
    0 => 0.0 // P1 root
    7 => 1.0 // P5 (+1 fifth)
    2 => 2.0 // M2 (+2 fifths)
    5 => 2.5 // P4 (-1 fifth, subdominant asymmetry)
    9 => 3.0 // M6 (+3 fifths)
    10 => 3.5 // m7 (-2 fifths)
    4 => 4.0 // M3 (+4 fifths)
    3 => 4.5 // m3 (-3 fifths)
    11 => 5.0 // M7 (+5 fifths)
    8 => 5.5 // m6 (-4 fifths)
    6 => 6.0 // TT (+6 fifths)
    _ => 6.5 // m2 (-5 fifths)
  }
}

///|
/// Exact KTH Director Musices Harmonic Charge (`dm-frules1.lsp`):
/// `max(0, C_M(root) + 2/3 * C_M(3rd) + 1/3 * C_M(5th) - 3.0)` relative to key tonic.
pub fn harmonic_charge(
  chord_root_pc : Int,
  key_root_pc : Int,
  is_minor? : Bool = false,
  is_dim? : Bool = false,
) -> Double {
  let third_iv = if is_minor || is_dim { 3 } else { 4 }
  let fifth_iv = if is_dim { 6 } else { 7 }
  let r = @harmony.mod_pos(chord_root_pc, 12)
  let k = @harmony.mod_pos(key_root_pc, 12)
  let c1 = melodic_charge(r, k)
  let c3 = melodic_charge(r + third_iv, k)
  let c5 = melodic_charge(r + fifth_iv, k)
  let raw = c1 + (2.0 / 3.0) * c3 + (1.0 / 3.0) * c5 - 3.0
  if raw < 0.0 { 0.0 } else { raw }
}

///|
/// Compute KTH Harmonic Charge directly from a Wave-1 `@harmony.HarmonicSpan`.
pub fn harmonic_charge_from_span(span : @harmony.HarmonicSpan) -> Double {
  let is_dim = match span.quality {
    @harmony.ChordQuality::Diminished
    | @harmony.ChordQuality::Diminished7
    | @harmony.ChordQuality::HalfDiminished7 => true
    _ => false
  }
  let is_minor = match span.quality {
    @harmony.ChordQuality::Minor
    | @harmony.ChordQuality::Minor7
    | @harmony.ChordQuality::MinorMajor7
    | @harmony.ChordQuality::Minor6
    | @harmony.ChordQuality::MinorAdd9
    | @harmony.ChordQuality::Minor9
    | @harmony.ChordQuality::Minor11 => true
    _ => false
  }
  harmonic_charge(span.root_pc, span.key_pc, is_minor~, is_dim~)
}

///|
/// Validate Friberg & Sundberg (1999) runner-deceleration parameters before warping.
/// Refuses non-finite values, kinematic exponent `q <= 1.0`, or negative `k < 0.0`.
pub fn validate_ritard_params(k : Double, q : Double) -> Unit raise PerfError {
  if !is_finite_perf(q) || q <= 1.0 {
    raise PerfError::InvalidKinematics(
      q~,
      message="Final ritardando kinematic exponent q must be finite and strictly > 1.0",
    )
  }
  if !is_finite_perf(k) || k < 0.0 {
    raise PerfError::InvalidRitardWeight(
      k~,
      message="Final ritardando weight k must be finite and >= 0.0",
    )
  }
}

///|
/// Friberg & Sundberg (1999) runner-deceleration normalized tempo velocity `v(x)`:
/// `v(x) = (1 + (v_end^q - 1) * x)^(1/q)` where `v_end = 1 / (1 + 3*k)` and `q = 3.0`.
pub fn runner_ritard_velocity(
  x_norm : Double,
  k : Double,
  q? : Double = 3.0,
) -> Double raise PerfError {
  validate_ritard_params(k, q)
  if !is_finite_perf(x_norm) {
    raise PerfError::InvalidParameter(message="x_norm must be finite")
  }
  let x = clamp_perf(x_norm, 0.0, 1.0)
  if k <= 1.0e-12 {
    return 1.0
  }
  let v_end = 1.0 / (1.0 + 3.0 * k)
  let kappa = @math.pow(v_end, q) - 1.0
  let u = 1.0 + kappa * x
  @math.pow(if u > 1.0e-12 { u } else { 1.0e-12 }, 1.0 / q)
}

///|
/// Exact analytical time-integral `T(x)` of the Friberg & Sundberg (1999) runner deceleration:
/// `T(x) = (q / ((q - 1) * kappa)) * ((1 + kappa * x)^((q - 1) / q) - 1)`,
/// where `kappa = (1 / (1 + 3*k))^q - 1`. Strictly increasing and convex for `q > 1, k > 0`.
pub fn runner_ritard_time(
  x_norm : Double,
  k : Double,
  q? : Double = 3.0,
) -> Double raise PerfError {
  validate_ritard_params(k, q)
  if !is_finite_perf(x_norm) {
    raise PerfError::InvalidParameter(message="x_norm must be finite")
  }
  let x = clamp_perf(x_norm, 0.0, 1.0)
  if k <= 1.0e-12 || x <= 0.0 {
    return x
  }
  let v_end = 1.0 / (1.0 + 3.0 * k)
  let kappa = @math.pow(v_end, q) - 1.0
  if kappa.abs() <= 1.0e-12 {
    return x
  }
  let exp = (q - 1.0) / q
  let u = 1.0 + kappa * x
  let safe_u = if u > 1.0e-12 { u } else { 1.0e-12 }
  (q / ((q - 1.0) * kappa)) * (@math.pow(safe_u, exp) - 1.0)
}

///|
/// Quadratic KTH Phrase Arch IOI scaling factor (`accelerando` into `turn_frac`, `ritardando` out).
pub fn phrase_arch_ioi_factor(
  phrase_pos : Double,
  turn_frac : Double,
  k : Double,
  boundary_scale? : Double = 1.0,
) -> Double {
  let pos = clamp_perf(phrase_pos, 0.0, 1.0)
  let turn = clamp_perf(turn_frac, 0.15, 0.85)
  let kw = clamp_perf(k, 0.0, 3.0)
  let bscale = clamp_perf(boundary_scale, 0.5, 2.5)
  if kw <= 1.0e-12 {
    return 1.0
  }
  if pos <= turn {
    let u = (turn - pos) / turn
    // Slight start lengthening decelerating cleanly into turning point (accelerando)
    1.0 + 0.10 * kw * u * u
  } else {
    let u = (pos - turn) / (1.0 - turn)
    // Quadratic lengthening into phrase boundary (ritardando)
    1.0 + 0.20 * kw * bscale * u * u
  }
}

///|
/// Quadratic KTH Phrase Arch loudness contour in dB (swells into `turn_frac`, softens out).
pub fn phrase_arch_db(
  phrase_pos : Double,
  turn_frac : Double,
  k : Double,
) -> Double {
  let pos = clamp_perf(phrase_pos, 0.0, 1.0)
  let turn = clamp_perf(turn_frac, 0.15, 0.85)
  let kw = clamp_perf(k, 0.0, 3.0)
  if kw <= 1.0e-12 {
    return 0.0
  }
  if pos <= turn {
    let u = (turn - pos) / turn
    0.5 * kw * (1.0 - u * u)
  } else {
    let u = (pos - turn) / (1.0 - turn)
    0.5 * kw - 1.5 * kw * u * u
  }
}

///|
/// Compressed square-root KTH High-Loud rule (`sign(df) * 0.60 * k * sqrt(|df|)` dB).
pub fn high_loud_db(midi : Int, mean_midi : Double, k : Double) -> Double {
  let kw = clamp_perf(k, 0.0, 3.0)
  let df = midi.to_double() - mean_midi
  let mag = df.abs().sqrt()
  let raw = if df >= 0.0 { 0.60 * kw * mag } else { -0.60 * kw * mag }
  clamp_perf(raw, -6.0, 6.0)
}

///|
/// KTH Duration Contrast rule (`dm-frules2.lsp`): sharpens rhythmic contrast by subtly
/// shortening and softening short notes (`30..600 ms`, peaking at `200 ms`).
/// Returns `(dur_scale, db_delta)`.
pub fn duration_contrast_scale(ioi_sec : Double, k : Double) -> (Double, Double) {
  let kw = clamp_perf(k, 0.0, 3.0)
  if kw <= 1.0e-12 || ioi_sec <= 0.030 {
    return (1.0, 0.0)
  }
  let ms = ioi_sec * 1000.0
  if ms < 600.0 {
    // Piecewise triangle peaking at 200 ms (-11 ms * k)
    let shape = if ms <= 200.0 {
      (ms - 30.0) / 170.0
    } else {
      (600.0 - ms) / 400.0
    }
    let delta_ms = -11.0 * kw * clamp_perf(shape, 0.0, 1.0)
    let scale = clamp_perf((ms + delta_ms) / ms, 0.72, 1.0)
    let db = -1.2 * kw * clamp_perf(shape, 0.0, 1.0)
    (scale, db)
  } else {
    // Long notes gain subtle broadening and fullness
    (1.0 + 0.02 * kw, 0.35 * kw)
  }
}

///|
/// KTH Punctuation / Leap Articulation micropause (`dro`, in seconds) inserted at the end
/// of a note preceding a melodic leap (`2 < |delta_semi| <= 12`, note `> 100 ms`).
pub fn leap_articulation_dro(
  prev_midi : Int,
  next_midi : Int,
  dur_sec : Double,
  k : Double,
) -> Double {
  let kw = clamp_perf(k, 0.0, 3.0)
  let delta = (next_midi - prev_midi).abs()
  if kw <= 1.0e-12 || delta <= 2 || dur_sec <= 0.100 {
    return 0.0
  }
  let jump = if delta > 9 { 9.0 } else { delta.to_double() }
  let dr_ms = dur_sec * 1000.0
  let dro_ms = 8.0 * jump * kw * ((0.3 / 600.0) * (dr_ms - 100.0) + 0.3)
  let dro_sec = dro_ms / 1000.0
  // Clamp micropause strictly so sounding duration always stays positive and musical
  let max_dro = dur_sec * 0.35
  let clamped = clamp_perf(dro_sec, 0.0, max_dro)
  if dur_sec - clamped < MIN_NOTE_DUR_SEC {
    let avail = dur_sec - MIN_NOTE_DUR_SEC
    if avail > 0.0 { avail } else { 0.0 }
  } else {
    clamped
  }
}

///|
/// Delayed violin/lead vibrato model (`dm-violinvibrato.lsp`):
/// strictly inactive on notes `<= onset_threshold_ms` (default 350 ms), and smoothly
/// ramps in via a monotonic `@score.AutoCurve` on sustained notes `> onset_threshold_ms`.
/// Returns `(vibrato_depth_semitones, vibrato_delay_ms, curves)`.
pub fn compute_delayed_vibrato(
  dur_sec : Double,
  mel_charge : Double,
  harm_charge : Double,
  velocity : Double,
  onset_threshold_ms : Double,
) -> (Double, Double, Array[@score.AutoCurve]) {
  let thresh = clamp_perf(onset_threshold_ms, 50.0, 2000.0)
  let dur_ms = dur_sec * 1000.0
  if dur_ms <= thresh {
    return (0.0, thresh, [])
  }
  // Delay scales smoothly with note duration while leaving room for attack ramp
  let raw_delay = 120.0 + (dur_ms - thresh) * 0.25
  let delay_ms = clamp_perf(raw_delay, 90.0, dur_ms * 0.42)
  let delay_frac = clamp_perf(delay_ms / dur_ms, 0.05, 0.45)
  let peak_frac = clamp_perf(delay_frac + 0.35, delay_frac + 0.08, 0.88)
  let excess_mc = if mel_charge > 3.25 { mel_charge - 3.25 } else { 0.0 }
  let depth_cents = clamp_perf(
    14.0 + 3.0 * excess_mc + 1.8 * harm_charge + 6.0 * velocity,
    8.0,
    45.0,
  )
  let depth_semi = depth_cents / 100.0
  let curve = @score.make_auto_curve_typed("vibrato_depth", [
    (0.0, 0.0, @score.CurveKind::Hold),
    (delay_frac, 0.0, @score.CurveKind::Smoothstep),
    (peak_frac, depth_semi, @score.CurveKind::Smoothstep),
    (1.0, depth_semi * 0.72, @score.CurveKind::Linear),
  ])
  (depth_semi, delay_ms, [curve])
}

///|
/// Annotate a note array's `phrase_pos` and `is_final_phrase` from hierarchical `PhraseSpan`s
/// (prefers the finest matching level, e.g. level 6 subphrase nested inside level 5 phrase).
pub fn annotate_phrase_spans(
  notes : Array[PerfNote],
  spans : Array[PhraseSpan],
) -> Array[PerfNote] {
  let out : Array[PerfNote] = []
  for i in 0..<notes.length() {
    let n = notes[i]
    let mut best_pos = n.phrase_pos
    let mut best_final = n.is_final_phrase
    let mut best_level = -1
    for s in 0..<spans.length() {
      let sp = spans[s]
      let span_len = sp.end_sec - sp.start_sec
      if span_len > 1.0e-6 &&
        n.onset_sec >= sp.start_sec - 1.0e-6 &&
        n.onset_sec <= sp.end_sec + 1.0e-6 {
        if sp.is_final {
          best_final = true
        }
        if sp.level >= best_level {
          best_level = sp.level
          best_pos = clamp_perf((n.onset_sec - sp.start_sec) / span_len, 0.0, 1.0)
        }
      }
    }
    out.push({
      onset_sec: n.onset_sec,
      dur_sec: n.dur_sec,
      midi: n.midi,
      velocity: n.velocity,
      track_id: n.track_id,
      voice_id: n.voice_id,
      phrase_pos: best_pos,
      is_final_phrase: best_final,
      chord_root_pc: n.chord_root_pc,
      key_root_pc: n.key_root_pc,
      vibrato_depth: n.vibrato_depth,
      vibrato_delay_ms: n.vibrato_delay_ms,
      automation: n.automation,
    })
  }
  out
}

///|
fn compare_double(a : Double, b : Double) -> Int {
  if a < b {
    -1
  } else if a > b {
    1
  } else {
    0
  }
}

///|
/// Compute each note's nominal inter-onset interval (IOI) within its own `(track_id, voice_id)`.
fn compute_voice_nominal_iois(notes : Array[PerfNote]) -> Array[Double] {
  let n = notes.length()
  let iois = Array::make(n, MIN_NOTE_DUR_SEC)
  for i in 0..<n {
    let cur = notes[i]
    let mut next_onset = 1.0e18
    let mut found = false
    for j in 0..<n {
      if j != i &&
        notes[j].track_id == cur.track_id &&
        notes[j].voice_id == cur.voice_id &&
        notes[j].onset_sec > cur.onset_sec + 1.0e-5 &&
        notes[j].onset_sec < next_onset {
        next_onset = notes[j].onset_sec
        found = true
      }
    }
    let ioi = if found { next_onset - cur.onset_sec } else { cur.dur_sec }
    iois[i] = if ioi > MIN_NOTE_DUR_SEC { ioi } else { MIN_NOTE_DUR_SEC }
  }
  iois
}

///|
/// Build the KTH `SyncOnMel` virtual synchronization track from polyphonic notes.
/// At every distinct nominal ensemble onset, selects the voice with the shortest
/// nominal IOI (breaking ties by highest Melodic Charge), warps the resulting
/// sync track with Phrase Arch, Melodic/Harmonic Charge, Duration Contrast, and
/// Friberg-Sundberg Final Ritardando, and returns strictly monotonic `SyncAnchor`s.
pub fn build_sync_melody(
  notes : Array[PerfNote],
  cfg : KthConfig,
) -> Array[SyncAnchor] {
  if notes.is_empty() {
    return []
  }
  let n = notes.length()
  let voice_iois = compute_voice_nominal_iois(notes)

  // Collect sorted unique nominal onsets (merging simultaneous hits within 0.1 ms)
  let raw_onsets : Array[Double] = []
  for i in 0..<n {
    raw_onsets.push(notes[i].onset_sec)
  }
  raw_onsets.sort_by(compare_double)
  let unique_onsets : Array[Double] = []
  for i in 0..<raw_onsets.length() {
    let t = raw_onsets[i]
    if unique_onsets.is_empty() ||
      (t - unique_onsets[unique_onsets.length() - 1]).abs() > 1.0e-4 {
      unique_onsets.push(t)
    }
  }

  let m = unique_onsets.length()
  let leader_idx = Array::make(m, 0)
  let leader_iois = Array::make(m, MIN_NOTE_DUR_SEC)
  let leader_mcs = Array::make(m, 0.0)

  // Pick SyncOnMel leader at every simultaneous ensemble onset
  for k in 0..<m {
    let t = unique_onsets[k]
    let mut best_i = -1
    let mut best_ioi = 1.0e18
    let mut best_mc = -1.0
    for i in 0..<n {
      if (notes[i].onset_sec - t).abs() <= 1.0e-4 {
        let ioi = voice_iois[i]
        let mc = melodic_charge(notes[i].midi, notes[i].chord_root_pc)
        let better = if best_i < 0 {
          true
        } else if ioi < best_ioi - 1.0e-6 {
          true
        } else if (ioi - best_ioi).abs() <= 1.0e-6 && mc > best_mc {
          true
        } else {
          false
        }
        if better {
          best_i = i
          best_ioi = ioi
          best_mc = mc
        }
      }
    }
    leader_idx[k] = if best_i >= 0 { best_i } else { 0 }
    leader_iois[k] = best_ioi
    leader_mcs[k] = best_mc
  }

  // Locate final-phrase span for Friberg & Sundberg (1999) runner deceleration
  let mut final_start_idx = -1
  for k in 0..<m {
    if notes[leader_idx[k]].is_final_phrase {
      final_start_idx = k
      break
    }
  }
  let safe_k_rit = if is_finite_perf(cfg.k_final_rit) && cfg.k_final_rit > 0.0 {
    clamp_perf(cfg.k_final_rit, 0.0, 4.0)
  } else {
    0.0
  }
  let safe_q = if is_finite_perf(cfg.ritard_q) && cfg.ritard_q > 1.0 {
    clamp_perf(cfg.ritard_q, 1.05, 8.0)
  } else {
    3.0
  }

  let final_t_start = if final_start_idx >= 0 {
    unique_onsets[final_start_idx]
  } else {
    0.0
  }
  let last_note = notes[leader_idx[m - 1]]
  let final_t_end = unique_onsets[m - 1] + last_note.dur_sec
  let final_span = final_t_end - final_t_start

  let warped_onsets = Array::make(m, unique_onsets[0])
  let mut prev_warped_ioi = 0.0
  for k in 0..<(m - 1) {
    let lead = notes[leader_idx[k]]
    let nom_ioi = unique_onsets[k + 1] - unique_onsets[k]
    let safe_nom = if nom_ioi > 1.0e-5 { nom_ioi } else { MIN_NOTE_DUR_SEC }
    let mc = leader_mcs[k]
    let hc = harmonic_charge(lead.chord_root_pc, lead.key_root_pc)

    // On non-final phrases apply the full quadratic Phrase Arch (accel -> turn -> ritard);
    // when Final Ritardando owns the final span, let Friberg-Sundberg kinematics govern
    // timing deceleration cleanly without competing early accelerando.
    let arch_scale = if lead.is_final_phrase && safe_k_rit > 0.0 {
      1.0
    } else {
      phrase_arch_ioi_factor(
        lead.phrase_pos,
        cfg.turn_frac,
        cfg.k_phrase_arch,
        boundary_scale=1.0,
      )
    }
    let mc_scale = 1.0 + (2.0 / 300.0) * mc * clamp_perf(cfg.k_melodic_charge, 0.0, 3.0)
    let hc_scale = (
      1.0 + 0.018 * hc * clamp_perf(cfg.k_harmonic_charge, 0.0, 3.0)
    ).sqrt()
    let (dc_scale, _) = duration_contrast_scale(safe_nom, cfg.k_dur_contrast)

    let mut rit_scale = 1.0
    if safe_k_rit > 0.0 &&
      final_start_idx >= 0 &&
      k >= final_start_idx &&
      final_span > 1.0e-5 {
      let x0 = clamp_perf((unique_onsets[k] - final_t_start) / final_span, 0.0, 1.0)
      let x1 = clamp_perf((unique_onsets[k + 1] - final_t_start) / final_span, 0.0, 1.0)
      if x1 > x0 + 1.0e-9 {
        let t0 = runner_ritard_time(x0, safe_k_rit, q=safe_q) catch { _ => x0 }
        let t1 = runner_ritard_time(x1, safe_k_rit, q=safe_q) catch { _ => x1 }
        rit_scale = (t1 - t0) / (x1 - x0)
      }
    }

    let mut w_ioi = safe_nom * arch_scale * mc_scale * hc_scale * dc_scale * rit_scale
    let min_allowed = if safe_nom * 0.25 > MIN_NOTE_DUR_SEC {
      safe_nom * 0.25
    } else {
      MIN_NOTE_DUR_SEC
    }
    if w_ioi < min_allowed {
      w_ioi = min_allowed
    }
    // Enforce KTH final ritardando broadening floor (`dr_last >= prev_dr / 1.25`)
    if safe_k_rit > 0.0 &&
      final_start_idx >= 0 &&
      k == m - 2 &&
      prev_warped_ioi > 0.0 &&
      w_ioi < prev_warped_ioi / 1.25 {
      w_ioi = prev_warped_ioi / 1.25
    }
    warped_onsets[k + 1] = warped_onsets[k] + w_ioi
    prev_warped_ioi = w_ioi
  }

  let anchors : Array[SyncAnchor] = []
  for k in 0..<m {
    let lead = notes[leader_idx[k]]
    anchors.push({
      nominal_onset: unique_onsets[k],
      warped_onset: warped_onsets[k],
      nominal_ioi: leader_iois[k],
      leader_voice_id: lead.voice_id,
      leader_melodic_charge: leader_mcs[k],
    })
  }
  anchors
}

///|
/// Map any nominal time `t` onto the warped `SyncOnMel` timeline via monotonic piecewise-linear
/// interpolation, extrapolating smoothly with the final local tempo ratio past the last anchor.
fn map_time_via_sync(
  t : Double,
  anchors : Array[SyncAnchor],
  tail_scale : Double,
) -> Double {
  let m = anchors.length()
  if m == 0 {
    return t
  }
  if m == 1 {
    return anchors[0].warped_onset + (t - anchors[0].nominal_onset) * tail_scale
  }
  if t <= anchors[0].nominal_onset {
    return anchors[0].warped_onset + (t - anchors[0].nominal_onset)
  }
  for k in 0..<(m - 1) {
    let a0 = anchors[k]
    let a1 = anchors[k + 1]
    if (t - a0.nominal_onset).abs() <= 1.0e-4 {
      return a0.warped_onset
    }
    if t <= a1.nominal_onset {
      let span = a1.nominal_onset - a0.nominal_onset
      if span <= 1.0e-9 {
        return a0.warped_onset
      }
      let frac = (t - a0.nominal_onset) / span
      return a0.warped_onset + frac * (a1.warped_onset - a0.warped_onset)
    }
  }
  let last = anchors[m - 1]
  if (t - last.nominal_onset).abs() <= 1.0e-4 {
    last.warped_onset
  } else {
    last.warped_onset + (t - last.nominal_onset) * tail_scale
  }
}

///|
/// Compute the final-note broadening scale factor for notes extending past the last sync anchor.
fn compute_tail_scale(
  notes : Array[PerfNote],
  anchors : Array[SyncAnchor],
  cfg : KthConfig,
) -> Double {
  let m = anchors.length()
  if m == 0 {
    return 1.0
  }
  let last_onset = anchors[m - 1].nominal_onset
  let mut has_final = false
  let mut max_tail_dur = MIN_NOTE_DUR_SEC
  for i in 0..<notes.length() {
    if (notes[i].onset_sec - last_onset).abs() <= 1.0e-4 {
      if notes[i].is_final_phrase {
        has_final = true
      }
      if notes[i].dur_sec > max_tail_dur {
        max_tail_dur = notes[i].dur_sec
      }
    }
  }
  let mut base_scale = 1.0
  if m >= 2 {
    let prev_nom = anchors[m - 1].nominal_onset - anchors[m - 2].nominal_onset
    let prev_warp = anchors[m - 1].warped_onset - anchors[m - 2].warped_onset
    if prev_nom > 1.0e-6 {
      base_scale = clamp_perf(prev_warp / prev_nom, 0.5, 4.5)
    }
  }
  let safe_k_rit = if is_finite_perf(cfg.k_final_rit) && cfg.k_final_rit > 0.0 {
    clamp_perf(cfg.k_final_rit, 0.0, 4.0)
  } else {
    0.0
  }
  if has_final && safe_k_rit > 0.0 {
    let safe_q = if is_finite_perf(cfg.ritard_q) && cfg.ritard_q > 1.0 {
      clamp_perf(cfg.ritard_q, 1.05, 8.0)
    } else {
      3.0
    }
    // Tail of final note decelerates toward v_end = 1 / (1 + 3*k)
    let end_vel = runner_ritard_velocity(0.85, safe_k_rit, q=safe_q) catch { _ => 1.0 }
    let rit_tail = if end_vel > 0.1 { 1.0 / end_vel } else { 4.0 }
    let mut s = if rit_tail > base_scale { rit_tail } else { base_scale }
    // Ensure final note meets `dr_last >= prev_dr / 1.25`
    if m >= 2 {
      let prev_warp = anchors[m - 1].warped_onset - anchors[m - 2].warped_onset
      let min_tail_dur = prev_warp / 1.25
      if max_tail_dur * s < min_tail_dur {
        s = min_tail_dur / max_tail_dur
      }
    }
    clamp_perf(s, 0.5, 6.0)
  } else {
    base_scale
  }
}

///|
/// Apply the full KTH Director Musices rule palette + `SyncOnMel` synchronization.
/// Safely clamps negative weights and enforces strictly positive monotonic note timing.
pub fn apply_kth_palette(
  notes : Array[PerfNote],
  cfg : KthConfig,
) -> Array[PerfNote] {
  if notes.is_empty() {
    return []
  }
  let n = notes.length()
  let anchors = build_sync_melody(notes, cfg)
  let tail_scale = compute_tail_scale(notes, anchors, cfg)
  let voice_iois = compute_voice_nominal_iois(notes)

  // Compute mean MIDI pitch per (track_id, voice_id) for track-centered High-Loud
  let mean_midis = Array::make(n, 60.0)
  for i in 0..<n {
    let mut sum = 0.0
    let mut cnt = 0
    for j in 0..<n {
      if notes[j].track_id == notes[i].track_id &&
        notes[j].voice_id == notes[i].voice_id {
        sum = sum + notes[j].midi.to_double()
        cnt = cnt + 1
      }
    }
    mean_midis[i] = if cnt > 0 { sum / cnt.to_double() } else { 60.0 }
  }

  let out : Array[PerfNote] = []
  let last_anchor_onset = anchors[anchors.length() - 1].nominal_onset
  let prev_anchor_ioi = if anchors.length() >= 2 {
    anchors[anchors.length() - 1].warped_onset -
    anchors[anchors.length() - 2].warped_onset
  } else {
    0.0
  }

  for i in 0..<n {
    let cur = notes[i]
    let w_onset = map_time_via_sync(cur.onset_sec, anchors, tail_scale)
    let w_end = map_time_via_sync(cur.onset_sec + cur.dur_sec, anchors, tail_scale)
    let mut w_dur = w_end - w_onset
    if w_dur < MIN_NOTE_DUR_SEC {
      w_dur = MIN_NOTE_DUR_SEC
    }
    // Enforce KTH final-note broadening floor when final ritardando is active
    if cur.is_final_phrase &&
      cfg.k_final_rit > 0.0 &&
      (cur.onset_sec - last_anchor_onset).abs() <= 1.0e-4 &&
      prev_anchor_ioi > 0.0 &&
      w_dur < prev_anchor_ioi / 1.25 {
      w_dur = prev_anchor_ioi / 1.25
    }

    // Find next note in the same voice for leap articulation `dro` and harmonic charge ramp
    let mut next_idx = -1
    let mut next_onset = 1.0e18
    for j in 0..<n {
      if j != i &&
        notes[j].track_id == cur.track_id &&
        notes[j].voice_id == cur.voice_id &&
        notes[j].onset_sec > cur.onset_sec + 1.0e-5 &&
        notes[j].onset_sec < next_onset {
        next_onset = notes[j].onset_sec
        next_idx = j
      }
    }

    let dro = if next_idx >= 0 {
      leap_articulation_dro(cur.midi, notes[next_idx].midi, w_dur, cfg.k_punctuation)
    } else {
      0.0
    }
    let sounding_dur = if w_dur - dro >= MIN_NOTE_DUR_SEC {
      w_dur - dro
    } else {
      MIN_NOTE_DUR_SEC
    }

    // Tonal & phrasing loudness shaping
    let mc = melodic_charge(cur.midi, cur.chord_root_pc)
    let hc = harmonic_charge(cur.chord_root_pc, cur.key_root_pc)
    let next_hc = if next_idx >= 0 {
      harmonic_charge(notes[next_idx].chord_root_pc, notes[next_idx].key_root_pc)
    } else {
      hc
    }
    // Harmonic charge swells toward upcoming chord tension
    let hc_blend = 0.65 * hc + 0.35 * next_hc
    let arch_db = phrase_arch_db(cur.phrase_pos, cfg.turn_frac, cfg.k_phrase_arch)
    let mc_db = 0.25 * mc * clamp_perf(cfg.k_melodic_charge, 0.0, 3.0)
    let hc_db = 0.30 * hc_blend * clamp_perf(cfg.k_harmonic_charge, 0.0, 3.0)
    let hl_db = high_loud_db(cur.midi, mean_midis[i], cfg.k_high_loud)
    let (_, dc_db) = duration_contrast_scale(voice_iois[i], cfg.k_dur_contrast)
    let total_db = arch_db + mc_db + hc_db + hl_db + dc_db
    let new_vel = clamp_perf(cur.velocity * db_to_gain(total_db), 0.12, 1.0)

    // Delayed vibrato (strictly inactive <= vibrato_onset_ms, smooth ramp > vibrato_onset_ms)
    let (vib_depth, vib_delay, vib_curves) = compute_delayed_vibrato(
      sounding_dur,
      mc,
      hc,
      new_vel,
      cfg.vibrato_onset_ms,
    )
    let merged_auto : Array[@score.AutoCurve] = []
    for c in 0..<cur.automation.length() {
      merged_auto.push(cur.automation[c])
    }
    for c in 0..<vib_curves.length() {
      merged_auto.push(vib_curves[c])
    }

    out.push({
      onset_sec: w_onset,
      dur_sec: sounding_dur,
      midi: cur.midi,
      velocity: new_vel,
      track_id: cur.track_id,
      voice_id: cur.voice_id,
      phrase_pos: cur.phrase_pos,
      is_final_phrase: cur.is_final_phrase,
      chord_root_pc: cur.chord_root_pc,
      key_root_pc: cur.key_root_pc,
      vibrato_depth: if vib_depth > cur.vibrato_depth {
        vib_depth
      } else {
        cur.vibrato_depth
      },
      vibrato_delay_ms: vib_delay,
      automation: merged_auto,
    })
  }
  out
}

///|
/// Strict checked entrypoint refusing invalid `ritard_q <= 1.0` or `k_final_rit < 0.0`
/// prior to time-warping, then running `apply_kth_palette`.
pub fn apply_kth_palette_checked(
  notes : Array[PerfNote],
  cfg : KthConfig,
) -> Array[PerfNote] raise PerfError {
  validate_ritard_params(cfg.k_final_rit, cfg.ritard_q)
  apply_kth_palette(notes, cfg)
}

///|
/// Measure maximum onset drift (in seconds) between voices that were nominally simultaneous
/// (within `0.1 ms` in `nominal`) after transformation into `performed`.
pub fn measure_max_sync_drift_sec(
  nominal : Array[PerfNote],
  performed : Array[PerfNote],
) -> Double {
  let n = if nominal.length() < performed.length() {
    nominal.length()
  } else {
    performed.length()
  }
  let mut max_drift = 0.0
  for i in 0..<n {
    for j in (i + 1)..<n {
      if (nominal[i].onset_sec - nominal[j].onset_sec).abs() <= 1.0e-4 {
        let drift = (performed[i].onset_sec - performed[j].onset_sec).abs()
        if drift > max_drift {
          max_drift = drift
        }
      }
    }
  }
  max_drift
}
