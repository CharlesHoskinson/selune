///|
/// Hard ceiling (10 ms) on correlated `1/f` microtiming humanization jitter
/// (Senn et al. 2016; Datseris et al. 2019 tight-pocket psychophysical threshold).
pub const MAX_HUMANIZER_JITTER_MS : Double = 10.0

///|
/// Genre-calibrated non-isochronous groove profiles.
#derive(Debug, Eq)
pub(all) enum GrooveStyle {
  Straight
  JazzSwing
  FunkPocket
  JDilla
  SambaMsml
  AfroCubanSfl
}

///|
/// Ensemble instrument role for role-dependent pocket offsets and metric accenting.
#derive(Debug, Eq)
pub(all) enum GrooveRole {
  DrumsRide
  DrumsKick
  DrumsSnare
  DrumsHat
  Bass
  Solo
  Comp
}

///|
/// Deterministic `1/f^alpha` pink-noise microtiming & dynamic humanizer backed by
/// `@time.PinkVoss` with a strict hard timing ceiling `<= 10.0 ms`.
pub struct PinkHumanizer {
  priv timing_pink : @time.PinkVoss
  priv velocity_pink : @time.PinkVoss
  priv max_jitter_ms : Double
  priv alpha : Double
}

///|
/// Construct a `PinkHumanizer`, strictly clamping `max_jitter_ms` into `[0.0, 10.0]`.
pub fn PinkHumanizer::new(
  seed : UInt64,
  max_jitter_ms? : Double = 6.0,
  alpha? : Double = 1.0,
) -> PinkHumanizer {
  let cap = clamp_perf(max_jitter_ms, 0.0, MAX_HUMANIZER_JITTER_MS)
  let a = clamp_perf(alpha, 0.0, 2.0)
  {
    timing_pink: @time.PinkVoss::new(seed, alpha=a, octaves=16),
    velocity_pink: @time.PinkVoss::new(
      seed ^ 0x517CC1B727220A95UL,
      alpha=a,
      octaves=16,
    ),
    max_jitter_ms: cap,
    alpha: a,
  }
}

///|
/// Checked constructor refusing excessive timing jitter (`> 10.0 ms`, `< 0.0`, or NaN).
pub fn PinkHumanizer::new_checked(
  seed : UInt64,
  max_jitter_ms? : Double = 6.0,
  alpha? : Double = 1.0,
) -> PinkHumanizer raise PerfError {
  if !is_finite_perf(max_jitter_ms) ||
    max_jitter_ms < 0.0 ||
    max_jitter_ms > MAX_HUMANIZER_JITTER_MS {
    raise PerfError::InvalidTimingJitter(
      ms=max_jitter_ms,
      max_ms=MAX_HUMANIZER_JITTER_MS,
    )
  }
  PinkHumanizer::new(seed, max_jitter_ms~, alpha~)
}

///|
/// Validate that a timing deviation (ms) respects the strict `<= 10.0 ms` pocket cap.
pub fn validate_humanizer_jitter_ms(ms : Double) -> Unit raise PerfError {
  if !is_finite_perf(ms) || ms.abs() > MAX_HUMANIZER_JITTER_MS {
    raise PerfError::InvalidTimingJitter(ms~, max_ms=MAX_HUMANIZER_JITTER_MS)
  }
}

///|
/// Configured maximum timing jitter ceiling in milliseconds (`<= 10.0`).
pub fn PinkHumanizer::max_jitter_ms(self : PinkHumanizer) -> Double {
  self.max_jitter_ms
}

///|
/// Configured `1/f^alpha` spectral exponent.
pub fn PinkHumanizer::alpha(self : PinkHumanizer) -> Double {
  self.alpha
}

///|
/// Reset both internal `PinkVoss` streams to their initial deterministic state.
pub fn PinkHumanizer::reset(self : PinkHumanizer) -> Unit {
  self.timing_pink.reset()
  self.velocity_pink.reset()
}

///|
/// Draw the next `1/f`-correlated timing deviation in milliseconds, strictly bounded
/// to `[-max_jitter_ms, +max_jitter_ms]` (`<= 10.0 ms`).
pub fn PinkHumanizer::next_timing_ms(self : PinkHumanizer) -> Double {
  if self.max_jitter_ms <= 0.0 {
    return 0.0
  }
  // 16-octave PinkVoss has std ~0.14; scaling by 2.4 yields expressive ~0.34*cap sigma
  // while the strict clamp guarantees every hit remains inside tight-pocket bounds.
  let raw = self.timing_pink.next() * 2.4 * self.max_jitter_ms
  clamp_perf(raw, -self.max_jitter_ms, self.max_jitter_ms)
}

///|
/// Draw the next `1/f`-correlated timing deviation in seconds.
pub fn PinkHumanizer::next_timing_sec(self : PinkHumanizer) -> Double {
  self.next_timing_ms() / 1000.0
}

///|
/// Draw the next `1/f`-correlated velocity drift in `[-depth, +depth]`.
pub fn PinkHumanizer::next_velocity_offset(
  self : PinkHumanizer,
  depth? : Double = 0.08,
) -> Double {
  let d = clamp_perf(depth, 0.0, 0.35)
  let raw = self.velocity_pink.next() * 2.4 * d
  clamp_perf(raw, -d, d)
}

///|
/// Friberg & Sundström (2002) tempo-proportional Jazz Ride/Drums Long:Short swing ratio:
/// `clamp(4.9396 - 0.0124 * bpm, 1.0, 3.6)` (~3.45:1 at 120 BPM -> ~1.22:1 at 300 BPM).
pub fn jazz_swing_ratio_drums(bpm : Double) -> Double {
  let safe_bpm = clamp_perf(bpm, 40.0, 360.0)
  clamp_perf(4.9396 - 0.0124 * safe_bpm, 1.0, 3.6)
}

///|
/// Friberg & Sundström (2002) tempo-proportional Jazz Soloist Long:Short swing ratio:
/// `clamp(2.0483 - 0.0031 * bpm, 1.0, 2.2)` (~1.68:1 at 120 BPM -> ~1.12:1 at 300 BPM).
pub fn jazz_swing_ratio_solo(bpm : Double) -> Double {
  let safe_bpm = clamp_perf(bpm, 40.0, 360.0)
  clamp_perf(2.0483 - 0.0031 * safe_bpm, 1.0, 2.2)
}

///|
/// Friberg & Sundström (2002) Jazz soloist downbeat lag behind ride cymbal (ms):
/// `clamp(95.68 - 0.2718 * bpm, 0.0, 75.0)` (~63 ms at 120 BPM).
pub fn jazz_solo_downbeat_lag_ms(bpm : Double) -> Double {
  let safe_bpm = clamp_perf(bpm, 40.0, 360.0)
  clamp_perf(95.68 - 0.2718 * safe_bpm, 0.0, 75.0)
}

///|
/// Friberg & Sundström (2002) Jazz upright bass lag behind ride cymbal (ms):
/// `clamp(31.24 - 0.057 * bpm, 0.0, 35.0)` (~24.4 ms at 120 BPM).
pub fn jazz_bass_lag_ms(bpm : Double) -> Double {
  let safe_bpm = clamp_perf(bpm, 40.0, 360.0)
  clamp_perf(31.24 - 0.057 * safe_bpm, 0.0, 35.0)
}

///|
fn pos_mod_double(x : Double, period : Double) -> Double {
  if period <= 0.0 || x.is_nan() {
    return 0.0
  }
  let q = (x / period).floor()
  let r = x - q * period
  if r < 0.0 {
    r + period
  } else if r >= period {
    r - period
  } else {
    r
  }
}

///|
/// Continuous monotonic piecewise-linear swing warp within one beat `[0, 1)`:
/// maps straight offbeat `0.5` to `ratio / (ratio + 1.0)` and returns delta in beats.
pub fn swing_offbeat_shift_beats(beat_frac : Double, ratio : Double) -> Double {
  let bf = clamp_perf(beat_frac, 0.0, 1.0)
  let r = clamp_perf(ratio, 0.5, 4.0)
  let target = r / (r + 1.0)
  let warped = if bf <= 0.5 {
    (bf / 0.5) * target
  } else {
    target + ((bf - 0.5) / 0.5) * (1.0 - target)
  }
  warped - bf
}

///|
/// Brazilian Samba (*Suinge Baiano*) quaternary MSML (Medium-Short-Medium-Long)
/// 16th-note warp (`[0.00, 0.24, 0.45, 0.70, 1.00]`): 3rd & 4th 16ths anticipate
/// pulling forward into the next tactus (Gerischer 2003/2006; Polak 2010).
pub fn samba_msml_shift_beats(beat_frac : Double) -> Double {
  let bf = clamp_perf(beat_frac, 0.0, 1.0)
  let warped = if bf <= 0.25 {
    (bf / 0.25) * 0.24
  } else if bf <= 0.50 {
    0.24 + ((bf - 0.25) / 0.25) * (0.45 - 0.24)
  } else if bf <= 0.75 {
    0.45 + ((bf - 0.50) / 0.25) * (0.70 - 0.45)
  } else {
    0.70 + ((bf - 0.75) / 0.25) * (1.00 - 0.70)
  }
  warped - bf
}

///|
/// Afro-Cuban / West African non-isochronous ternary SFL (`28:33:39%`) beat warp
/// mapping isochronous triplets `[0, 1/3, 2/3, 1]` to `[0.00, 0.28, 0.61, 1.00]` (Polak 2010).
pub fn afro_cuban_sfl_shift_beats(beat_frac : Double) -> Double {
  let bf = clamp_perf(beat_frac, 0.0, 1.0)
  let t1 = 1.0 / 3.0
  let t2 = 2.0 / 3.0
  let warped = if bf <= t1 {
    (bf / t1) * 0.28
  } else if bf <= t2 {
    0.28 + ((bf - t1) / (t2 - t1)) * (0.61 - 0.28)
  } else {
    0.61 + ((bf - t2) / (1.0 - t2)) * (1.0 - 0.61)
  }
  warped - bf
}

///|
fn is_near_beat_index(beat_in_bar : Double, target : Double, tol : Double) -> Bool {
  (beat_in_bar - target).abs() <= tol
}

///|
/// Systematic genre-calibrated microtiming displacement (in seconds) for a given
/// `GrooveStyle`, `GrooveRole`, continuous beat position `beat_pos`, and tempo `bpm`.
pub fn groove_displacement_sec(
  style : GrooveStyle,
  role : GrooveRole,
  beat_pos : Double,
  bpm : Double,
) -> Double {
  let safe_bpm = clamp_perf(bpm, 40.0, 360.0)
  let spb = 60.0 / safe_bpm
  let bf = pos_mod_double(beat_pos, 1.0)
  let beat_in_bar = pos_mod_double(beat_pos, 4.0)
  let beat_in_2bars = pos_mod_double(beat_pos, 8.0)

  match style {
    GrooveStyle::Straight => 0.0
    GrooveStyle::JazzSwing => {
      let r_drums = jazz_swing_ratio_drums(safe_bpm)
      let r_solo = jazz_swing_ratio_solo(safe_bpm)
      match role {
        DrumsRide | DrumsHat | DrumsKick | DrumsSnare =>
          swing_offbeat_shift_beats(bf, r_drums) * spb
        Comp =>
          swing_offbeat_shift_beats(bf, 0.5 * (r_drums + r_solo)) * spb + 0.008
        Bass =>
          swing_offbeat_shift_beats(bf, r_solo) * spb +
          jazz_bass_lag_ms(safe_bpm) / 1000.0
        Solo => {
          // Soloist delays downbeat by empirical lag while syncing closer to ride on offbeats
          let lag = jazz_solo_downbeat_lag_ms(safe_bpm) / 1000.0
          let off_shift = swing_offbeat_shift_beats(bf, r_solo) * spb
          lag + off_shift
        }
      }
    }
    GrooveStyle::FunkPocket => {
      // Subtle 54% 16th-note groove bounce
      let eighth_frac = pos_mod_double(beat_pos * 2.0, 1.0)
      let swing16 = swing_offbeat_shift_beats(eighth_frac, 54.0 / 46.0) * 0.5 * spb
      match role {
        DrumsSnare => {
          let is_backbeat = is_near_beat_index(beat_in_bar, 1.0, 0.12) ||
            is_near_beat_index(beat_in_bar, 3.0, 0.12)
          // Empirical laid-back backbeat snare (+18 ms, inside +12..25 ms pocket)
          swing16 + (if is_backbeat { 0.018 } else { 0.014 })
        }
        DrumsKick => {
          let on_down = is_near_beat_index(beat_in_bar, 0.0, 0.08) ||
            is_near_beat_index(beat_in_bar, 2.0, 0.08)
          if on_down { 0.0 } else { swing16 + 0.002 }
        }
        DrumsHat => {
          // 2-bar Porcaro/Räsänen periodic microtiming wave (±3 ms)
          let two_bar_wave = 0.003 * @math.sin(6.283185307179586 * beat_in_2bars / 8.0)
          swing16 + two_bar_wave
        }
        Bass => {
          let on_one = is_near_beat_index(beat_in_bar, 0.0, 0.08)
          swing16 + (if on_one { 0.004 } else { 0.012 })
        }
        DrumsRide | Comp | Solo => swing16 + 0.006
      }
    }
    GrooveStyle::JDilla =>
      match role {
        // Pushed/rushed straight hi-hats creating deliberate P-center friction against snare
        DrumsHat | DrumsRide =>
          if bf < 0.12 || (bf - 0.5).abs() < 0.12 {
            -0.008
          } else {
            -0.005
          }
        // Heavily dragging laid-back snare (+22..28 ms)
        DrumsSnare => {
          let is_backbeat = is_near_beat_index(beat_in_bar, 1.0, 0.12) ||
            is_near_beat_index(beat_in_bar, 3.0, 0.12)
          if is_backbeat { 0.026 } else { 0.020 }
        }
        // Unquantized asymmetric kick: anticipates pickup, drags beat 3
        DrumsKick =>
          if beat_in_bar >= 3.20 {
            -0.010
          } else if is_near_beat_index(beat_in_bar, 2.0, 0.15) {
            0.014
          } else {
            0.004
          }
        Bass | Comp | Solo =>
          0.014 + 0.006 * @math.sin(6.283185307179586 * beat_in_bar / 4.0)
      }
    GrooveStyle::SambaMsml => {
      let raw = samba_msml_shift_beats(bf) * spb
      let clamped = clamp_perf(raw, -0.030, 0.012)
      match role {
        DrumsKick => clamped * 0.45 // Surdo anchors the tactus
        _ => clamped
      }
    }
    GrooveStyle::AfroCubanSfl => {
      let sfl = afro_cuban_sfl_shift_beats(bf) * spb
      match role {
        // Tumbao bass anticipates beat 4& into next bar's downbeat
        Bass => if beat_in_bar >= 3.40 { sfl - 0.012 } else { sfl }
        _ => sfl
      }
    }
  }
}

///|
/// Metric hierarchy and style-calibrated velocity multiplier spanning expressive `[0.18, 1.0]`
/// (`beat 1 > beat 3 > beats 2,4 > 8ths > 16th ghosts`, plus 2-bar hi-hat contour).
pub fn metric_velocity_scale(
  beat_in_bar : Double,
  bar_index : Int,
  role : GrooveRole,
  style : GrooveStyle,
) -> Double {
  let b = pos_mod_double(beat_in_bar, 4.0)
  let bf = pos_mod_double(b, 1.0)
  let hyper = match bar_index % 4 {
    0 => 1.00
    2 => 0.95
    1 => 0.90
    _ => 0.92
  }
  let base = match style {
    GrooveStyle::SambaMsml =>
      // Cyclic 4-step Suinge Baiano 16th contour: [1.0, 0.45, 0.72, 0.58]
      if bf < 0.125 {
        0.96
      } else if bf < 0.375 {
        0.45
      } else if bf < 0.625 {
        0.72
      } else {
        0.58
      }
    GrooveStyle::JazzSwing =>
      match role {
        DrumsRide | DrumsHat =>
          if is_near_beat_index(b, 1.0, 0.10) || is_near_beat_index(b, 3.0, 0.10) {
            0.96 // Strong beats 2 & 4 ride/chick accent
          } else if (bf - 0.5).abs() <= 0.15 {
            0.84 // Swung skip-beat lift
          } else if is_near_beat_index(b, 0.0, 0.10) {
            0.82
          } else {
            0.66
          }
        _ =>
          if is_near_beat_index(b, 0.0, 0.10) {
            0.94
          } else if is_near_beat_index(b, 2.0, 0.10) {
            0.85
          } else if is_near_beat_index(b, 1.0, 0.10) ||
            is_near_beat_index(b, 3.0, 0.10) {
            0.88
          } else if (bf - 0.5).abs() <= 0.15 {
            0.78
          } else {
            0.46
          }
      }
    _ =>
      // Standard metric hierarchy: 1 > 3 > 2,4 > 8ths > weak 16th ghosts
      match role {
        DrumsSnare =>
          if is_near_beat_index(b, 1.0, 0.12) || is_near_beat_index(b, 3.0, 0.12) {
            0.98
          } else if (bf - 0.25).abs() <= 0.10 || (bf - 0.75).abs() <= 0.10 {
            0.26 // Ghost snare pocket (0.18..0.34)
          } else {
            0.52
          }
        _ =>
          if is_near_beat_index(b, 0.0, 0.10) {
            1.00
          } else if is_near_beat_index(b, 2.0, 0.10) {
            0.86
          } else if is_near_beat_index(b, 1.0, 0.10) ||
            is_near_beat_index(b, 3.0, 0.10) {
            0.74
          } else if (bf - 0.5).abs() <= 0.10 {
            0.60
          } else {
            0.34
          }
      }
  }

  let hat_wave = match role {
    DrumsHat => {
      let beat_in_2bars = (bar_index % 2).to_double() * 4.0 + b
      // 2-bar hi-hat amplitude contour (Räsänen et al. 2015)
      1.0 + 0.14 * @math.sin(6.283185307179586 * beat_in_2bars / 8.0)
    }
    _ => 1.0
  }
  clamp_perf(base * hyper * hat_wave, 0.18, 1.0)
}

///|
/// Unroll a short loop (`loop_bars` bars) into `loops` consecutive repetitions
/// so multi-bar groove drift, hi-hat contours, and turnaround fills evolve across passes.
pub fn unroll_loops(
  bar_notes : Array[PerfNote],
  loop_bars : Int,
  loops : Int,
  bpm : Double,
  beats_per_bar? : Double = 4.0,
) -> Array[PerfNote] {
  let safe_bars = if loop_bars > 0 { loop_bars } else { 1 }
  let safe_loops = if loops > 0 { loops } else { 1 }
  let safe_bpm = clamp_perf(bpm, 40.0, 360.0)
  let loop_dur_sec = safe_bars.to_double() * beats_per_bar * (60.0 / safe_bpm)
  let out : Array[PerfNote] = []
  for lp in 0..<safe_loops {
    let offset = lp.to_double() * loop_dur_sec
    for i in 0..<bar_notes.length() {
      let n = bar_notes[i]
      let curves : Array[@score.AutoCurve] = []
      for c in 0..<n.automation.length() {
        curves.push(n.automation[c])
      }
      out.push({
        onset_sec: n.onset_sec + offset,
        dur_sec: n.dur_sec,
        midi: n.midi,
        velocity: n.velocity,
        track_id: n.track_id,
        voice_id: n.voice_id,
        phrase_pos: n.phrase_pos,
        is_final_phrase: n.is_final_phrase,
        chord_root_pc: n.chord_root_pc,
        key_root_pc: n.key_root_pc,
        vibrato_depth: n.vibrato_depth,
        vibrato_delay_ms: n.vibrato_delay_ms,
        automation: curves,
      })
    }
  }
  out
}

///|
/// Apply systematic non-isochronous groove displacement, bounded `1/f` `PinkHumanizer`
/// timing/velocity drift, metric velocity hierarchy `[0.18, 1.0]`, and 2-bar hi-hat
/// openness curves to an array of `PerfNote`s.
pub fn apply_groove(
  notes : Array[PerfNote],
  style : GrooveStyle,
  role_for_track : (Int) -> GrooveRole,
  bpm : Double,
  humanizer : PinkHumanizer,
  beats_per_bar? : Double = 4.0,
) -> Array[PerfNote] {
  let safe_bpm = clamp_perf(bpm, 40.0, 360.0)
  let spb = 60.0 / safe_bpm
  let bpb = if beats_per_bar > 0.0 { beats_per_bar } else { 4.0 }
  let out : Array[PerfNote] = []

  for i in 0..<notes.length() {
    let n = notes[i]
    let role = role_for_track(n.track_id)
    let beat_pos = n.onset_sec / spb
    let bar_index = (beat_pos / bpb).floor().to_int()
    let beat_in_bar = pos_mod_double(beat_pos, bpb)

    let sys_shift = groove_displacement_sec(style, role, beat_pos, safe_bpm)
    let pink_shift = humanizer.next_timing_sec()
    let mut new_onset = n.onset_sec + sys_shift + pink_shift
    if new_onset < 0.0 {
      new_onset = 0.0
    }

    let metric_scale = metric_velocity_scale(beat_in_bar, bar_index, role, style)
    let pink_vel = humanizer.next_velocity_offset(depth=0.07)
    let new_vel = clamp_perf(n.velocity * metric_scale + pink_vel, 0.18, 1.0)

    let curves : Array[@score.AutoCurve] = []
    for c in 0..<n.automation.length() {
      curves.push(n.automation[c])
    }
    // Emit 2-bar hi-hat openness envelope on hi-hat events
    match role {
      DrumsHat => {
        let beat_in_2bars = (bar_index % 2).to_double() * bpb + beat_in_bar
        let open_base = 0.16 +
          0.12 * (0.5 + 0.5 * @math.sin(6.283185307179586 * beat_in_2bars / (2.0 * bpb)))
        let is_bar4_lift = (bar_index + 1) % 4 == 0 && beat_in_bar >= bpb - 0.75
        let open_peak = if is_bar4_lift { 0.85 } else { open_base }
        curves.push(
          @score.make_auto_curve(
            "hat_openness",
            [(0.0, open_peak), (1.0, open_peak * 0.4)],
            curve=@score.CurveKind::Linear,
          ),
        )
      }
      _ => ()
    }

    out.push({
      onset_sec: new_onset,
      dur_sec: if n.dur_sec >= MIN_NOTE_DUR_SEC {
        n.dur_sec
      } else {
        MIN_NOTE_DUR_SEC
      },
      midi: n.midi,
      velocity: new_vel,
      track_id: n.track_id,
      voice_id: n.voice_id,
      phrase_pos: n.phrase_pos,
      is_final_phrase: n.is_final_phrase,
      chord_root_pc: n.chord_root_pc,
      key_root_pc: n.key_root_pc,
      vibrato_depth: n.vibrato_depth,
      vibrato_delay_ms: n.vibrato_delay_ms,
      automation: curves,
    })
  }
  out
}

///|
/// Generate distinct 4/8/16-bar turnaround fills, ghost-note pickups (`vel 0.18..0.34`),
/// and pre-downbeat breath cutouts across `total_bars`, preventing static loop repetition.
pub fn generate_turnaround_fills(
  notes : Array[PerfNote],
  style : GrooveStyle,
  bpm : Double,
  total_bars : Int,
  seed : UInt64,
  every_bars? : Int = 4,
  beats_per_bar? : Double = 4.0,
  drum_track_id? : Int = 0,
) -> Array[PerfNote] {
  let safe_bpm = clamp_perf(bpm, 40.0, 360.0)
  let spb = 60.0 / safe_bpm
  let bpb = if beats_per_bar > 0.0 { beats_per_bar } else { 4.0 }
  let step = if every_bars > 0 { every_bars } else { 4 }
  let rng = @time.SplitMix64::new(seed ^ 0xA5A5F00D12345678UL)

  // Copy existing notes while applying pre-downbeat breath trim at major 8/16-bar turns
  let out : Array[PerfNote] = []
  for i in 0..<notes.length() {
    let n = notes[i]
    let beat_pos = n.onset_sec / spb
    let bar_idx = (beat_pos / bpb).floor().to_int()
    let beat_in_bar = pos_mod_double(beat_pos, bpb)
    let is_breath_cut = n.track_id == drum_track_id &&
      (bar_idx + 1) % (step * 2) == 0 &&
      beat_in_bar >= bpb - 0.30
    if !is_breath_cut {
      // Trim duration subtly on last beat before phrase turnaround for crisp breath
      let next_bar_sec = (bar_idx + 1).to_double() * bpb * spb
      let breath_gap = 0.032
      let trimmed_dur = if (bar_idx + 1) % step == 0 &&
        n.onset_sec + n.dur_sec > next_bar_sec - breath_gap {
        let d = next_bar_sec - breath_gap - n.onset_sec
        if d >= MIN_NOTE_DUR_SEC { d } else { MIN_NOTE_DUR_SEC }
      } else {
        n.dur_sec
      }
      out.push({
        onset_sec: n.onset_sec,
        dur_sec: trimmed_dur,
        midi: n.midi,
        velocity: n.velocity,
        track_id: n.track_id,
        voice_id: n.voice_id,
        phrase_pos: n.phrase_pos,
        is_final_phrase: n.is_final_phrase,
        chord_root_pc: n.chord_root_pc,
        key_root_pc: n.key_root_pc,
        vibrato_depth: n.vibrato_depth,
        vibrato_delay_ms: n.vibrato_delay_ms,
        automation: n.automation,
      })
    }
  }

  // Add subtle FunkPocket / JDilla weak-16th ghost notes (velocity 0.18..0.34)
  let add_ghosts = match style {
    GrooveStyle::FunkPocket | GrooveStyle::JDilla => true
    _ => false
  }
  if add_ghosts {
    for bar in 0..<total_bars {
      // Weak 16ths on '2a' (1.75) and '4e' (3.25)
      let ghost_beats : FixedArray[Double] = [1.75, 3.25]
      for g in 0..<2 {
        if rng.next_unit() < 0.72 {
          let beat_pos = bar.to_double() * bpb + ghost_beats[g]
          let shift = groove_displacement_sec(style, GrooveRole::DrumsSnare, beat_pos, safe_bpm)
          let vel = 0.19 + rng.next_unit() * 0.13 // strictly inside [0.18, 0.34]
          out.push(
            PerfNote::new(
              onset_sec=beat_pos * spb + shift,
              dur_sec=0.075,
              midi=38, // acoustic snare ghost
              velocity=vel,
              track_id=drum_track_id,
              voice_id=9,
              phrase_pos=clamp_perf(ghost_beats[g] / bpb, 0.0, 1.0),
            ),
          )
        }
      }
    }
  }

  // Insert structurally distinct 4 / 8 / 16-bar turnaround fills
  for bar in 0..<total_bars {
    if (bar + 1) % step != 0 {
      continue
    }
    let bar_start_beat = bar.to_double() * bpb
    let phase_slot = ((bar + 1) / step) % 4
    match phase_slot {
      1 => {
        // Bar 4: ghost snare pickup ('4e', '4a') + open hi-hat lift on '4&'
        let b_e = bar_start_beat + (bpb - 0.75)
        let b_and = bar_start_beat + (bpb - 0.50)
        let b_a = bar_start_beat + (bpb - 0.25)
        out.push(
          PerfNote::new(
            onset_sec=b_e * spb,
            dur_sec=0.07,
            midi=38,
            velocity=0.24 + rng.next_unit() * 0.06,
            track_id=drum_track_id,
            voice_id=10,
          ),
        )
        out.push(
          PerfNote::new(
            onset_sec=b_and * spb,
            dur_sec=0.28 * spb,
            midi=46, // open hi-hat lift
            velocity=0.80,
            track_id=drum_track_id,
            voice_id=10,
            automation=[
              @score.make_auto_curve(
                "hat_openness",
                [(0.0, 0.88), (0.85, 0.75), (1.0, 0.05)],
                curve=@score.CurveKind::Linear,
              ),
            ],
          ),
        )
        out.push(
          PerfNote::new(
            onset_sec=b_a * spb,
            dur_sec=0.07,
            midi=38,
            velocity=0.32 + rng.next_unit() * 0.06,
            track_id=drum_track_id,
            voice_id=10,
          ),
        )
      }
      2 => {
        // Bar 8: 4-step descending tom/snare cascade across beat 4 with crescendo
        let fill_midis : FixedArray[Int] = [38, 47, 45, 43]
        let fill_vels : FixedArray[Double] = [0.42, 0.58, 0.74, 0.90]
        for k in 0..<4 {
          let bf = bar_start_beat + (bpb - 1.0) + k.to_double() * 0.25
          out.push(
            PerfNote::new(
              onset_sec=bf * spb,
              dur_sec=0.11,
              midi=fill_midis[k],
              velocity=clamp_perf(fill_vels[k] + (rng.next_unit() - 0.5) * 0.05, 0.22, 0.98),
              track_id=drum_track_id,
              voice_id=10,
            ),
          )
        }
      }
      3 => {
        // Bar 12: syncopated ghost-to-accent snare roll + rimshot turnaround
        let offsets : FixedArray[Double] = [-1.25, -1.0, -0.75, -0.50, -0.25]
        let vels : FixedArray[Double] = [0.22, 0.64, 0.28, 0.76, 0.88]
        let midis : FixedArray[Int] = [38, 37, 38, 47, 38]
        for k in 0..<5 {
          let bf = bar_start_beat + bpb + offsets[k]
          out.push(
            PerfNote::new(
              onset_sec=bf * spb,
              dur_sec=0.09,
              midi=midis[k],
              velocity=clamp_perf(vels[k] + (rng.next_unit() - 0.5) * 0.05, 0.18, 0.96),
              track_id=drum_track_id,
              voice_id=10,
            ),
          )
        }
      }
      _ => {
        // Bar 16: grand 2-beat climax turnaround fill (beats 3..4) + pre-downbeat breath
        let midis : FixedArray[Int] = [38, 38, 48, 47, 45, 43, 49]
        let offsets : FixedArray[Double] = [-2.0, -1.75, -1.50, -1.25, -1.0, -0.75, -0.50]
        let vels : FixedArray[Double] = [0.26, 0.38, 0.54, 0.66, 0.78, 0.88, 0.96]
        for k in 0..<7 {
          let bf = bar_start_beat + bpb + offsets[k]
          out.push(
            PerfNote::new(
              onset_sec=bf * spb,
              dur_sec=if k == 6 { 0.35 * spb } else { 0.10 },
              midi=midis[k],
              velocity=vels[k],
              track_id=drum_track_id,
              voice_id=10,
            ),
          )
        }
      }
    }
  }

  out.sort_by((a, b) => compare_double(a.onset_sec, b.onset_sec))
  out
}

///|
/// End-to-end groove pipeline combining genre-calibrated non-isochronous displacement,
/// bounded `1/f` `PinkHumanizer` drift (`<= 10 ms`), expressive velocity expansion
/// `[0.18, 1.0]`, ghost notes, and distinct 4/8/16-bar turnaround fills.
pub fn apply_groove_and_fills(
  notes : Array[PerfNote],
  style : GrooveStyle,
  role_for_track : (Int) -> GrooveRole,
  bpm : Double,
  total_bars : Int,
  seed : UInt64,
  every_bars? : Int = 4,
  max_jitter_ms? : Double = 6.0,
  beats_per_bar? : Double = 4.0,
  drum_track_id? : Int = 0,
) -> Array[PerfNote] {
  let humanizer = PinkHumanizer::new(seed, max_jitter_ms~, alpha=1.0)
  let grooved = apply_groove(
    notes,
    style,
    role_for_track,
    bpm,
    humanizer,
    beats_per_bar~,
  )
  generate_turnaround_fills(
    grooved,
    style,
    bpm,
    total_bars,
    seed,
    every_bars~,
    beats_per_bar~,
    drum_track_id~,
  )
}
