///|
/// High-level musical interpretation presets for `ExpressivePlayer`.
#derive(Debug, Eq)
pub(all) enum PlayerPreset {
  Literal
  Baroque
  Jazz
  Orchestral
}

///|
/// Composable Euterpea-style expressive player realizing `@music.Music[Int]`
/// ornaments, articulations, dynamics, tempo curves, delayed vibrato, KTH rules,
/// `SyncOnMel`, and bounded `1/f` groove humanization.
#derive(Debug, Eq)
pub(all) struct ExpressivePlayer {
  preset : PlayerPreset
  kth : KthConfig
  groove : GrooveStyle
  groove_role : GrooveRole
  max_jitter_ms : Double
  trill_rate_hz : Double
  arpeggio_spread_sec : Double
  baroque_upper_trill : Bool
}

///|
/// Construct an `ExpressivePlayer` calibrated for the chosen `PlayerPreset`.
pub fn ExpressivePlayer::from_preset(preset : PlayerPreset) -> ExpressivePlayer {
  match preset {
    PlayerPreset::Literal =>
      {
        preset,
        kth: KthConfig::literal(),
        groove: GrooveStyle::Straight,
        groove_role: GrooveRole::Solo,
        max_jitter_ms: 0.0,
        trill_rate_hz: 10.0,
        arpeggio_spread_sec: 0.025,
        baroque_upper_trill: false,
      }
    PlayerPreset::Baroque =>
      {
        preset,
        kth: KthConfig::baroque(),
        groove: GrooveStyle::Straight,
        groove_role: GrooveRole::Solo,
        max_jitter_ms: 3.0,
        trill_rate_hz: 11.5,
        arpeggio_spread_sec: 0.024,
        baroque_upper_trill: true,
      }
    PlayerPreset::Jazz =>
      {
        preset,
        kth: KthConfig::jazz(),
        groove: GrooveStyle::JazzSwing,
        groove_role: GrooveRole::Solo,
        max_jitter_ms: 5.5,
        trill_rate_hz: 10.5,
        arpeggio_spread_sec: 0.032,
        baroque_upper_trill: false,
      }
    PlayerPreset::Orchestral =>
      {
        preset,
        kth: KthConfig::orchestral(),
        groove: GrooveStyle::Straight,
        groove_role: GrooveRole::Solo,
        max_jitter_ms: 4.0,
        trill_rate_hz: 10.0,
        arpeggio_spread_sec: 0.030,
        baroque_upper_trill: false,
      }
  }
}

///|
fn mode_scale_intervals(mode : @music.KeyMode) -> FixedArray[Int] {
  match mode {
    @music.KeyMode::Major => [0, 2, 4, 5, 7, 9, 11]
    @music.KeyMode::Minor => [0, 2, 3, 5, 7, 8, 10]
    @music.KeyMode::Dorian => [0, 2, 3, 5, 7, 9, 10]
    @music.KeyMode::Phrygian => [0, 1, 3, 5, 7, 8, 10]
    @music.KeyMode::Lydian => [0, 2, 4, 6, 7, 9, 11]
    @music.KeyMode::Mixolydian => [0, 2, 4, 5, 7, 9, 10]
    @music.KeyMode::Locrian => [0, 1, 3, 5, 6, 8, 10]
  }
}

///|
fn floor_div_mod(a : Int, b : Int) -> (Int, Int) {
  let mut q = a / b
  let mut r = a % b
  if r < 0 {
    r = r + b
    q = q - 1
  }
  (q, r)
}

///|
/// Return `true` iff `midi` lies strictly on one of the 7 diatonic pitch classes
/// of `(key_pc, mode)` with zero out-of-scale accidentals.
pub fn is_in_scale(midi : Int, key_pc : Int, mode : @music.KeyMode) -> Bool {
  let rel = @harmony.mod_pos(midi - key_pc, 12)
  let ints = mode_scale_intervals(mode)
  for i in 0..<7 {
    if ints[i] == rel {
      return true
    }
  }
  false
}

///|
/// Step `midi` by `steps` diatonic scale degrees within `(key_pc, mode)`.
/// Always resolves onto an in-scale diatonic degree (zero out-of-scale accidentals)
/// so ornament auxiliaries (`Trill`, `Mordent`, `Turn`, `Appoggiatura`, `Acciaccatura`,
/// `Arpeggio`) stay strictly key-consistent.
pub fn diatonic_step(
  midi : Int,
  steps : Int,
  key_pc : Int,
  mode : @music.KeyMode,
) -> Int {
  let tonic = @harmony.mod_pos(key_pc, 12)
  let (oct, rel) = floor_div_mod(midi - tonic, 12)
  let ints = mode_scale_intervals(mode)
  let mut deg = 0
  for i in 0..<7 {
    if ints[i] <= rel {
      deg = i
    }
  }
  let target_step = oct * 7 + deg + steps
  let (out_oct, out_deg) = floor_div_mod(target_step, 7)
  let res = tonic + out_oct * 12 + ints[out_deg]
  if res < 0 {
    0
  } else if res > 127 {
    127
  } else {
    res
  }
}

///|
/// Diatonic transposition preserving chromatic alteration (matches `src/music/ptm.mbt`).
fn diatonic_transpose_note(
  midi : Int,
  shift : Int,
  key_pc : Int,
  mode : @music.KeyMode,
) -> Int {
  if shift == 0 {
    return midi
  }
  let tonic = @harmony.mod_pos(key_pc, 12)
  let (oct, rel) = floor_div_mod(midi - tonic, 12)
  let ints = mode_scale_intervals(mode)
  let mut deg = 0
  for i in 0..<7 {
    if ints[i] <= rel {
      deg = i
    }
  }
  let acc = rel - ints[deg]
  let (out_oct, out_deg) = floor_div_mod(oct * 7 + deg + shift, 7)
  tonic + out_oct * 12 + ints[out_deg] + acc
}

///|
priv struct EvalNote {
  onset_sec : Double
  dur_sec : Double
  midi : Int
  velocity : Double
  track_id : Int
  voice_id : Int
  phrase_pos : Double
  has_phrase_pos : Bool
  key_pc : Int
  key_mode : @music.KeyMode
  chord_root_pc : Int
  automation : Array[@score.AutoCurve]
}

///|
priv struct WalkCtx {
  bpm : Double
  tempo_mult : Double
  transpose : Int
  diatonic_shift : Int
  key_pc : Int
  key_mode : @music.KeyMode
  velocity : Double
  track_id : Int
  voice_id : Int
}

///|
priv struct VoiceAllocator {
  mut next_voice : Int
}

///|
fn VoiceAllocator::alloc(self : VoiceAllocator) -> Int {
  let v = self.next_voice
  self.next_voice = self.next_voice + 1
  v
}

///|
fn instrument_to_track_id(name : String) -> Int {
  if name == "" || name == "default" {
    return 0
  }
  let mut h : Int = 5381
  for i in 0..<name.length() {
    h = (h * 33 + name[i].to_int()) & 0x7FFFFFFF
  }
  (h % 15) + 1
}

///|
fn clone_curves(src : Array[@score.AutoCurve]) -> Array[@score.AutoCurve] {
  let out : Array[@score.AutoCurve] = []
  for i in 0..<src.length() {
    out.push(src[i])
  }
  out
}

///|
fn make_eval_note(
  onset_sec : Double,
  dur_sec : Double,
  midi : Int,
  velocity : Double,
  base : EvalNote,
  extra_curve : @score.AutoCurve?,
) -> EvalNote {
  let curves = clone_curves(base.automation)
  match extra_curve {
    Some(c) => curves.push(c)
    None => ()
  }
  {
    onset_sec,
    dur_sec: if dur_sec >= MIN_NOTE_DUR_SEC { dur_sec } else { MIN_NOTE_DUR_SEC },
    midi,
    velocity: clamp_perf(velocity, 0.12, 1.0),
    track_id: base.track_id,
    voice_id: base.voice_id,
    phrase_pos: base.phrase_pos,
    has_phrase_pos: base.has_phrase_pos,
    key_pc: base.key_pc,
    key_mode: base.key_mode,
    chord_root_pc: base.chord_root_pc,
    automation: curves,
  }
}

///|
/// Expand a single `@music.Ornament` over a note array using each note's active
/// diatonic `(key_pc, key_mode)` so every ornament sub-note is strictly in-scale.
fn apply_ornament_attr(
  notes : Array[EvalNote],
  orn : @music.Ornament,
  player : ExpressivePlayer,
) -> Array[EvalNote] {
  if notes.is_empty() {
    return []
  }
  match orn {
    @music.Ornament::Arpeggio => {
      // Group simultaneous chord notes (within 0.1 ms) and roll bottom-to-top
      let sorted : Array[EvalNote] = []
      for i in 0..<notes.length() {
        sorted.push(notes[i])
      }
      sorted.sort_by((a, b) => {
        let dt = compare_double(a.onset_sec, b.onset_sec)
        if dt != 0 {
          dt
        } else if a.midi < b.midi {
          -1
        } else if a.midi > b.midi {
          1
        } else {
          0
        }
      })
      let out : Array[EvalNote] = []
      let mut i = 0
      while i < sorted.length() {
        let t0 = sorted[i].onset_sec
        let mut j = i + 1
        while j < sorted.length() && (sorted[j].onset_sec - t0).abs() <= 1.0e-4 {
          j = j + 1
        }
        let count = j - i
        if count >= 2 {
          let mut min_dur = sorted[i].dur_sec
          for k in (i + 1)..<j {
            if sorted[k].dur_sec < min_dur {
              min_dur = sorted[k].dur_sec
            }
          }
          let max_spread = (min_dur * 0.45) / (count - 1).to_double()
          let spread = if player.arpeggio_spread_sec < max_spread {
            player.arpeggio_spread_sec
          } else {
            max_spread
          }
          for k in i..<j {
            let idx = k - i
            let n = sorted[k]
            let shift = idx.to_double() * spread
            let new_dur = n.dur_sec - shift
            let vel_lift = 1.0 + 0.03 * idx.to_double()
            out.push(
              make_eval_note(
                n.onset_sec + shift,
                new_dur,
                n.midi,
                n.velocity * vel_lift,
                n,
                None,
              ),
            )
          }
        } else {
          // Single note decorated with Arpeggio -> rolled 3-note diatonic triad (0, +2, +4)
          let n = sorted[i]
          let third = diatonic_step(n.midi, 2, n.key_pc, n.key_mode)
          let fifth = diatonic_step(n.midi, 4, n.key_pc, n.key_mode)
          let max_spread = n.dur_sec * 0.22
          let spread = if player.arpeggio_spread_sec < max_spread {
            player.arpeggio_spread_sec
          } else {
            max_spread
          }
          let triad : FixedArray[Int] = [n.midi, third, fifth]
          for k in 0..<3 {
            let shift = k.to_double() * spread
            out.push(
              make_eval_note(
                n.onset_sec + shift,
                n.dur_sec - shift,
                triad[k],
                n.velocity * (0.92 + 0.05 * k.to_double()),
                n,
                None,
              ),
            )
          }
        }
        i = j
      }
      out
    }
    @music.Ornament::Trill => {
      let out : Array[EvalNote] = []
      for i in 0..<notes.length() {
        let n = notes[i]
        let upper = diatonic_step(n.midi, 1, n.key_pc, n.key_mode)
        let ideal_steps = (n.dur_sec * player.trill_rate_hz).round().to_int()
        let raw_steps = if ideal_steps < 4 { 4 } else if ideal_steps > 16 { 16 } else { ideal_steps }
        // Keep sub-note durations above MIN_NOTE_DUR_SEC
        let max_by_dur = (n.dur_sec / MIN_NOTE_DUR_SEC).floor().to_int()
        let steps = if max_by_dur < 2 {
          1
        } else if raw_steps > max_by_dur {
          max_by_dur
        } else {
          raw_steps
        }
        let step_dur = n.dur_sec / steps.to_double()
        for k in 0..<steps {
          let use_upper = if player.baroque_upper_trill {
            k % 2 == 0
          } else {
            k % 2 == 1
          }
          let pitch = if use_upper { upper } else { n.midi }
          let frac = k.to_double() / steps.to_double()
          let arch = 0.92 + 0.14 * @math.sin(3.141592653589793 * frac)
          out.push(
            make_eval_note(
              n.onset_sec + k.to_double() * step_dur,
              step_dur,
              pitch,
              n.velocity * arch,
              n,
              None,
            ),
          )
        }
      }
      out
    }
    @music.Ornament::Mordent => {
      let out : Array[EvalNote] = []
      for i in 0..<notes.length() {
        let n = notes[i]
        let lower = diatonic_step(n.midi, -1, n.key_pc, n.key_mode)
        let quick = clamp_perf(n.dur_sec * 0.16, MIN_NOTE_DUR_SEC, 0.065)
        if n.dur_sec <= quick * 2.5 {
          let d = n.dur_sec / 3.0
          out.push(make_eval_note(n.onset_sec, d, n.midi, n.velocity, n, None))
          out.push(make_eval_note(n.onset_sec + d, d, lower, n.velocity * 0.92, n, None))
          out.push(
            make_eval_note(
              n.onset_sec + 2.0 * d,
              n.dur_sec - 2.0 * d,
              n.midi,
              n.velocity * 1.03,
              n,
              None,
            ),
          )
        } else {
          let hold = n.dur_sec - 2.0 * quick
          out.push(make_eval_note(n.onset_sec, quick, n.midi, n.velocity, n, None))
          out.push(
            make_eval_note(n.onset_sec + quick, quick, lower, n.velocity * 0.90, n, None),
          )
          out.push(
            make_eval_note(
              n.onset_sec + 2.0 * quick,
              hold,
              n.midi,
              n.velocity * 1.04,
              n,
              None,
            ),
          )
        }
      }
      out
    }
    @music.Ornament::Turn => {
      let out : Array[EvalNote] = []
      for i in 0..<notes.length() {
        let n = notes[i]
        let upper = diatonic_step(n.midi, 1, n.key_pc, n.key_mode)
        let lower = diatonic_step(n.midi, -1, n.key_pc, n.key_mode)
        let step_d = clamp_perf(n.dur_sec * 0.16, MIN_NOTE_DUR_SEC, 0.12)
        let actual_step = if step_d * 3.5 > n.dur_sec {
          n.dur_sec / 4.0
        } else {
          step_d
        }
        let tail = n.dur_sec - 3.0 * actual_step
        out.push(
          make_eval_note(n.onset_sec, actual_step, upper, n.velocity * 0.96, n, None),
        )
        out.push(
          make_eval_note(
            n.onset_sec + actual_step,
            actual_step,
            n.midi,
            n.velocity,
            n,
            None,
          ),
        )
        out.push(
          make_eval_note(
            n.onset_sec + 2.0 * actual_step,
            actual_step,
            lower,
            n.velocity * 0.92,
            n,
            None,
          ),
        )
        out.push(
          make_eval_note(
            n.onset_sec + 3.0 * actual_step,
            tail,
            n.midi,
            n.velocity * 1.02,
            n,
            None,
          ),
        )
      }
      out
    }
    @music.Ornament::Appoggiatura => {
      let out : Array[EvalNote] = []
      for i in 0..<notes.length() {
        let n = notes[i]
        let upper = diatonic_step(n.midi, 1, n.key_pc, n.key_mode)
        let lean_dur = n.dur_sec * 0.5
        let res_dur = n.dur_sec - lean_dur
        out.push(
          make_eval_note(n.onset_sec, lean_dur, upper, n.velocity * 1.08, n, None),
        )
        out.push(
          make_eval_note(
            n.onset_sec + lean_dur,
            res_dur,
            n.midi,
            n.velocity * 0.90,
            n,
            None,
          ),
        )
      }
      out
    }
    @music.Ornament::Acciaccatura => {
      let out : Array[EvalNote] = []
      for i in 0..<notes.length() {
        let n = notes[i]
        let grace_pitch = match player.preset {
          PlayerPreset::Jazz => diatonic_step(n.midi, -1, n.key_pc, n.key_mode)
          _ => diatonic_step(n.midi, 1, n.key_pc, n.key_mode)
        }
        let max_grace = n.dur_sec * 0.25
        let grace_dur = clamp_perf(
          0.032,
          MIN_NOTE_DUR_SEC,
          if max_grace > MIN_NOTE_DUR_SEC { max_grace } else { MIN_NOTE_DUR_SEC },
        )
        let main_dur = n.dur_sec - grace_dur
        let slide_curve : @score.AutoCurve? = match player.preset {
          PlayerPreset::Jazz | PlayerPreset::Orchestral => {
            let semi_from = (grace_pitch - n.midi).to_double() * 0.35
            Some(
              @score.make_auto_curve_typed("pitch_bend", [
                (0.0, semi_from, @score.CurveKind::Smoothstep),
                (0.18, 0.0, @score.CurveKind::Hold),
                (1.0, 0.0, @score.CurveKind::Hold),
              ]),
            )
          }
          _ => None
        }
        out.push(
          make_eval_note(n.onset_sec, grace_dur, grace_pitch, n.velocity * 0.84, n, None),
        )
        out.push(
          make_eval_note(
            n.onset_sec + grace_dur,
            main_dur,
            n.midi,
            n.velocity * 1.03,
            n,
            slide_curve,
          ),
        )
      }
      out
    }
  }
}

///|
/// Apply an `@music.Articulation` gate ratio & velocity accent over a phrase's notes.
fn apply_articulation_attr(
  notes : Array[EvalNote],
  art : @music.Articulation,
) -> Array[EvalNote] {
  if notes.is_empty() {
    return []
  }
  let mut max_onset = notes[0].onset_sec
  for i in 1..<notes.length() {
    if notes[i].onset_sec > max_onset {
      max_onset = notes[i].onset_sec
    }
  }
  let out : Array[EvalNote] = []
  for i in 0..<notes.length() {
    let n = notes[i]
    let is_last = (n.onset_sec - max_onset).abs() <= 1.0e-4
    let (gate, vel_mult, ghost_clamp) = match art {
      @music.Articulation::Normal => (0.92, 1.00, false)
      @music.Articulation::Staccato(x) =>
        (clamp_perf(if x > 0.0 { x } else { 0.45 }, 0.20, 0.70), 1.04, false)
      @music.Articulation::Legato(x) =>
        (clamp_perf(if x > 0.0 { x } else { 1.02 }, 0.96, 1.12), 1.00, false)
      @music.Articulation::Slurred(x) =>
        if is_last {
          (0.85, 0.96, false)
        } else {
          (clamp_perf(if x > 0.0 { x } else { 1.02 }, 0.95, 1.08), 1.00, false)
        }
      @music.Articulation::Tenuto => (0.98, 1.05, false)
      @music.Articulation::Marcato => (0.78, 1.18, false)
      @music.Articulation::Ghost => (0.55, 0.34, true)
    }
    let raw_vel = n.velocity * vel_mult
    let new_vel = if ghost_clamp {
      clamp_perf(raw_vel, 0.18, 0.34)
    } else {
      clamp_perf(raw_vel, 0.12, 1.0)
    }
    out.push(
      make_eval_note(n.onset_sec, n.dur_sec * gate, n.midi, new_vel, n, None),
    )
  }
  out
}

///|
/// Realize `@music.Dynamic` over a phrase span, shaping note velocities and emitting
/// monotonic `@score.AutoCurve` gain/timbre automation for `Crescendo`, `Diminuendo`, `Swell`.
fn apply_dynamic_attr(
  notes : Array[EvalNote],
  dyn_attr : @music.Dynamic,
  span_start : Double,
  span_dur : Double,
) -> Array[EvalNote] {
  if notes.is_empty() {
    return []
  }
  let safe_span = if span_dur > 1.0e-5 { span_dur } else { 1.0 }
  let out : Array[EvalNote] = []
  for i in 0..<notes.length() {
    let n = notes[i]
    let p0 = clamp_perf((n.onset_sec - span_start) / safe_span, 0.0, 1.0)
    let p1 = clamp_perf((n.onset_sec + n.dur_sec - span_start) / safe_span, p0, 1.0)
    match dyn_attr {
      @music.Dynamic::Accent(x) => {
        let mult = clamp_perf(if x > 0.0 { x } else { 1.15 }, 0.2, 2.0)
        out.push(
          make_eval_note(n.onset_sec, n.dur_sec, n.midi, n.velocity * mult, n, None),
        )
      }
      @music.Dynamic::Loudness(x) => {
        let v = clamp_perf(x, 0.12, 1.0)
        out.push(make_eval_note(n.onset_sec, n.dur_sec, n.midi, v, n, None))
      }
      @music.Dynamic::Crescendo(x) => {
        let amt = clamp_perf(if x > 0.0 { x } else { 0.35 }, 0.05, 1.5)
        let g0 = 1.0 + amt * p0
        let g1 = 1.0 + amt * p1
        let g_mid = 0.5 * (g0 + g1)
        let curve = @score.make_auto_curve(
          "gain",
          [(0.0, clamp_perf(n.velocity * g0, 0.12, 1.0)), (1.0, clamp_perf(n.velocity * g1, 0.12, 1.0))],
          curve=@score.CurveKind::Linear,
        )
        out.push(
          make_eval_note(
            n.onset_sec,
            n.dur_sec,
            n.midi,
            n.velocity * g_mid,
            n,
            Some(curve),
          ),
        )
      }
      @music.Dynamic::Diminuendo(x) => {
        let amt = clamp_perf(if x > 0.0 { x } else { 0.35 }, 0.05, 0.85)
        let g0 = clamp_perf(1.0 - amt * p0, 0.18, 1.0)
        let g1 = clamp_perf(1.0 - amt * p1, 0.18, 1.0)
        let g_mid = 0.5 * (g0 + g1)
        let curve = @score.make_auto_curve(
          "gain",
          [(0.0, clamp_perf(n.velocity * g0, 0.12, 1.0)), (1.0, clamp_perf(n.velocity * g1, 0.12, 1.0))],
          curve=@score.CurveKind::Linear,
        )
        out.push(
          make_eval_note(
            n.onset_sec,
            n.dur_sec,
            n.midi,
            n.velocity * g_mid,
            n,
            Some(curve),
          ),
        )
      }
      @music.Dynamic::Swell(x) => {
        let amt = clamp_perf(if x > 0.0 { x } else { 0.40 }, 0.10, 1.2)
        // Smooth hairpin arch peaking at 0.5 of phrase/note
        let base_g = clamp_perf(n.velocity * 0.72, 0.18, 0.85)
        let peak_g = clamp_perf(base_g * (1.0 + amt), base_g + 0.05, 1.0)
        let end_g = clamp_perf(base_g * 0.92, 0.16, peak_g)
        let phrase_arch = @math.sin(3.141592653589793 * 0.5 * (p0 + p1))
        let note_vel = clamp_perf(base_g + (peak_g - base_g) * phrase_arch, 0.18, 1.0)
        let curve = @score.make_auto_curve_typed("gain", [
          (0.0, base_g, @score.CurveKind::Smoothstep),
          (0.5, peak_g, @score.CurveKind::Smoothstep),
          (1.0, end_g, @score.CurveKind::Linear),
        ])
        out.push(
          make_eval_note(n.onset_sec, n.dur_sec, n.midi, note_vel, n, Some(curve)),
        )
      }
    }
  }
  out
}

///|
/// Apply Euterpea quadratic `TempoCurve` (`Ritardando` / `Accelerando`) over `[span_start, span_start + span_dur]`
/// with strict `x > -0.5` gapless positivity clamp. Returns `(warped_notes, warped_span_dur)`.
fn apply_tempo_curve_attr(
  notes : Array[EvalNote],
  tmp : @music.TempoCurve,
  span_start : Double,
  span_dur : Double,
) -> (Array[EvalNote], Double) {
  if span_dur <= 1.0e-6 {
    return (notes, span_dur)
  }
  let x = match tmp {
    @music.TempoCurve::Ritardando(v) => clamp_perf(v, -0.45, 2.0)
    @music.TempoCurve::Accelerando(v) => -clamp_perf(v, 0.0, 0.45)
  }
  let r = x / span_dur
  let out : Array[EvalNote] = []
  for i in 0..<notes.length() {
    let n = notes[i]
    let dt = n.onset_sec - span_start
    let d = n.dur_sec
    let new_onset = span_start + (1.0 + dt * r) * dt
    let raw_dur = (1.0 + (2.0 * dt + d) * r) * d
    let new_dur = if raw_dur >= MIN_NOTE_DUR_SEC { raw_dur } else { MIN_NOTE_DUR_SEC }
    out.push(make_eval_note(new_onset, new_dur, n.midi, n.velocity, n, None))
  }
  let new_span = (1.0 + x) * span_dur
  (out, if new_span > 0.0 { new_span } else { span_dur })
}

///|
/// Recursively evaluate `@music.Music[Int]` into `EvalNote`s in seconds while
/// interpreting `KeySig`, `Tempo`, `Transpose`, `DiatonicTranspose`, `Instrument`,
/// `Par` voice allocation, and `Phrase(Array[PhraseAttr])`.
fn eval_music_tree(
  m : @music.Music[Int],
  onset_sec : Double,
  ctx : WalkCtx,
  voices : VoiceAllocator,
  player : ExpressivePlayer,
) -> (Array[EvalNote], Double) {
  let whole_sec = (240.0 / ctx.bpm) / ctx.tempo_mult
  match m {
    @music.Music::Rest(d) => {
      let dur_s = d.to_double() * whole_sec
      ([], if dur_s > 0.0 { dur_s } else { 0.0 })
    }
    @music.Music::Note(d, pitch) => {
      let dur_s = d.to_double() * whole_sec
      if dur_s <= 0.0 {
        return ([], 0.0)
      }
      let p_dia = diatonic_transpose_note(
        pitch,
        ctx.diatonic_shift,
        ctx.key_pc,
        ctx.key_mode,
      )
      let p_final = p_dia + ctx.transpose
      let clamped_midi = if p_final < 0 {
        0
      } else if p_final > 127 {
        127
      } else {
        p_final
      }
      let note : EvalNote = {
        onset_sec,
        dur_sec: if dur_s >= MIN_NOTE_DUR_SEC { dur_s } else { MIN_NOTE_DUR_SEC },
        midi: clamped_midi,
        velocity: ctx.velocity,
        track_id: ctx.track_id,
        voice_id: ctx.voice_id,
        phrase_pos: 0.0,
        has_phrase_pos: false,
        key_pc: ctx.key_pc,
        key_mode: ctx.key_mode,
        chord_root_pc: ctx.key_pc,
        automation: [],
      }
      ([note], dur_s)
    }
    @music.Music::Seq(a, b) => {
      let (na, da) = eval_music_tree(a, onset_sec, ctx, voices, player)
      let (nb, db) = eval_music_tree(b, onset_sec + da, ctx, voices, player)
      let out : Array[EvalNote] = []
      for i in 0..<na.length() {
        out.push(na[i])
      }
      for i in 0..<nb.length() {
        out.push(nb[i])
      }
      (out, da + db)
    }
    @music.Music::Par(a, b) => {
      let (na, da) = eval_music_tree(a, onset_sec, ctx, voices, player)
      let ctx_b : WalkCtx = {
        bpm: ctx.bpm,
        tempo_mult: ctx.tempo_mult,
        transpose: ctx.transpose,
        diatonic_shift: ctx.diatonic_shift,
        key_pc: ctx.key_pc,
        key_mode: ctx.key_mode,
        velocity: ctx.velocity,
        track_id: ctx.track_id,
        voice_id: voices.alloc(),
      }
      let (nb, db) = eval_music_tree(b, onset_sec, ctx_b, voices, player)
      let out : Array[EvalNote] = []
      for i in 0..<na.length() {
        out.push(na[i])
      }
      for i in 0..<nb.length() {
        out.push(nb[i])
      }
      (out, if da > db { da } else { db })
    }
    @music.Music::Modify(ctrl, inner) =>
      match ctrl {
        @music.Control::Tempo(t) => {
          let t_val = t.to_double()
          let mult = if t_val > 0.01 { ctx.tempo_mult * t_val } else { ctx.tempo_mult }
          let next_ctx : WalkCtx = {
            bpm: ctx.bpm,
            tempo_mult: mult,
            transpose: ctx.transpose,
            diatonic_shift: ctx.diatonic_shift,
            key_pc: ctx.key_pc,
            key_mode: ctx.key_mode,
            velocity: ctx.velocity,
            track_id: ctx.track_id,
            voice_id: ctx.voice_id,
          }
          eval_music_tree(inner, onset_sec, next_ctx, voices, player)
        }
        @music.Control::Transpose(semi) => {
          let next_ctx : WalkCtx = {
            bpm: ctx.bpm,
            tempo_mult: ctx.tempo_mult,
            transpose: ctx.transpose + semi,
            diatonic_shift: ctx.diatonic_shift,
            key_pc: ctx.key_pc,
            key_mode: ctx.key_mode,
            velocity: ctx.velocity,
            track_id: ctx.track_id,
            voice_id: ctx.voice_id,
          }
          eval_music_tree(inner, onset_sec, next_ctx, voices, player)
        }
        @music.Control::DiatonicTranspose(steps) => {
          let next_ctx : WalkCtx = {
            bpm: ctx.bpm,
            tempo_mult: ctx.tempo_mult,
            transpose: ctx.transpose,
            diatonic_shift: ctx.diatonic_shift + steps,
            key_pc: ctx.key_pc,
            key_mode: ctx.key_mode,
            velocity: ctx.velocity,
            track_id: ctx.track_id,
            voice_id: ctx.voice_id,
          }
          eval_music_tree(inner, onset_sec, next_ctx, voices, player)
        }
        @music.Control::KeySig(pc, mode) => {
          let next_ctx : WalkCtx = {
            bpm: ctx.bpm,
            tempo_mult: ctx.tempo_mult,
            transpose: ctx.transpose,
            diatonic_shift: ctx.diatonic_shift,
            key_pc: @harmony.mod_pos(pc, 12),
            key_mode: mode,
            velocity: ctx.velocity,
            track_id: ctx.track_id,
            voice_id: ctx.voice_id,
          }
          eval_music_tree(inner, onset_sec, next_ctx, voices, player)
        }
        @music.Control::Instrument(name) => {
          let next_ctx : WalkCtx = {
            bpm: ctx.bpm,
            tempo_mult: ctx.tempo_mult,
            transpose: ctx.transpose,
            diatonic_shift: ctx.diatonic_shift,
            key_pc: ctx.key_pc,
            key_mode: ctx.key_mode,
            velocity: ctx.velocity,
            track_id: instrument_to_track_id(name),
            voice_id: ctx.voice_id,
          }
          eval_music_tree(inner, onset_sec, next_ctx, voices, player)
        }
        @music.Control::Custom(_) =>
          eval_music_tree(inner, onset_sec, ctx, voices, player)
        @music.Control::Phrase(attrs) => {
          let (init_notes, init_dur) = eval_music_tree(
            inner,
            onset_sec,
            ctx,
            voices,
            player,
          )
          let mut sub_notes = init_notes
          let mut sub_dur = init_dur
          // 1. Expand ornaments first (key-signature-aware)
          for a in 0..<attrs.length() {
            match attrs[a] {
              @music.PhraseAttr::Orn(orn) =>
                sub_notes = apply_ornament_attr(sub_notes, orn, player)
              _ => ()
            }
          }
          // 2. Apply articulations
          for a in 0..<attrs.length() {
            match attrs[a] {
              @music.PhraseAttr::Art(art) =>
                sub_notes = apply_articulation_attr(sub_notes, art)
              _ => ()
            }
          }
          // 3. Apply dynamics & AutoCurve emission
          for a in 0..<attrs.length() {
            match attrs[a] {
              @music.PhraseAttr::Dyn(dyn_attr) =>
                sub_notes = apply_dynamic_attr(sub_notes, dyn_attr, onset_sec, sub_dur)
              _ => ()
            }
          }
          // 4. Apply phrase-level TempoCurve (Ritardando / Accelerando)
          for a in 0..<attrs.length() {
            match attrs[a] {
              @music.PhraseAttr::Tmp(tmp_attr) => {
                let (w_notes, w_dur) = apply_tempo_curve_attr(
                  sub_notes,
                  tmp_attr,
                  onset_sec,
                  sub_dur,
                )
                sub_notes = w_notes
                sub_dur = w_dur
              }
              _ => ()
            }
          }
          // 5. Annotate local phrase position `[0, 1]` on notes in this phrase
          let safe_span = if sub_dur > 1.0e-5 { sub_dur } else { 1.0 }
          let tagged : Array[EvalNote] = []
          for i in 0..<sub_notes.length() {
            let n = sub_notes[i]
            tagged.push({
              onset_sec: n.onset_sec,
              dur_sec: n.dur_sec,
              midi: n.midi,
              velocity: n.velocity,
              track_id: n.track_id,
              voice_id: n.voice_id,
              phrase_pos: clamp_perf((n.onset_sec - onset_sec) / safe_span, 0.0, 1.0),
              has_phrase_pos: true,
              key_pc: n.key_pc,
              key_mode: n.key_mode,
              chord_root_pc: n.chord_root_pc,
              automation: n.automation,
            })
          }
          (tagged, sub_dur)
        }
      }
  }
}

///|
/// Apply ensemble-locked `1/f` groove displacement & microtiming humanization so
/// simultaneous polyphonic voices share the same beat-level breathing drift
/// (preserving `SyncOnMel` `<= 0.5 ms` alignment across chords/counterpoint).
fn apply_ensemble_groove(
  notes : Array[PerfNote],
  player : ExpressivePlayer,
  bpm : Double,
  seed : UInt64,
) -> Array[PerfNote] {
  if notes.is_empty() ||
    (player.groove == GrooveStyle::Straight && player.max_jitter_ms <= 0.0) {
    return notes
  }
  let spb = 60.0 / clamp_perf(bpm, 40.0, 360.0)
  let hum = PinkHumanizer::new(seed, max_jitter_ms=player.max_jitter_ms, alpha=1.0)

  // Group simultaneous onsets (within 0.1 ms) so chord/counterpoint partners move together
  let out : Array[PerfNote] = []
  let mut i = 0
  while i < notes.length() {
    let t0 = notes[i].onset_sec
    let mut j = i + 1
    while j < notes.length() && (notes[j].onset_sec - t0).abs() <= 1.0e-4 {
      j = j + 1
    }
    let beat_pos = t0 / spb
    let groove_shift = groove_displacement_sec(
      player.groove,
      player.groove_role,
      beat_pos,
      bpm,
    )
    let pink_shift = hum.next_timing_sec()
    let pink_vel = hum.next_velocity_offset(depth=0.05)
    for k in i..<j {
      let n = notes[k]
      let mut shifted = n.onset_sec + groove_shift + pink_shift
      if shifted < 0.0 {
        shifted = 0.0
      }
      out.push({
        onset_sec: shifted,
        dur_sec: n.dur_sec,
        midi: n.midi,
        velocity: clamp_perf(n.velocity + pink_vel, 0.14, 1.0),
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
    i = j
  }
  out
}

///|
/// Interpret `@music.Music[Int]` using this customized `ExpressivePlayer` instance.
pub fn ExpressivePlayer::interpret_music(
  self : ExpressivePlayer,
  m : @music.Music[Int],
  bpm : Double,
  key_root : Int,
  is_minor : Bool,
  seed : UInt64,
) -> Array[PerfNote] {
  let safe_bpm = clamp_perf(bpm, 40.0, 360.0)
  let root_pc = @harmony.mod_pos(key_root, 12)
  let init_mode = if is_minor {
    @music.KeyMode::Minor
  } else {
    @music.KeyMode::Major
  }
  let ctx : WalkCtx = {
    bpm: safe_bpm,
    tempo_mult: 1.0,
    transpose: 0,
    diatonic_shift: 0,
    key_pc: root_pc,
    key_mode: init_mode,
    velocity: 0.78,
    track_id: 0,
    voice_id: 0,
  }
  let voices : VoiceAllocator = { next_voice: 1 }
  let (raw_notes, total_dur) = eval_music_tree(m, 0.0, ctx, voices, self)
  if raw_notes.is_empty() {
    return []
  }

  raw_notes.sort_by((a, b) => {
    let dt = compare_double(a.onset_sec, b.onset_sec)
    if dt != 0 {
      dt
    } else if a.voice_id < b.voice_id {
      -1
    } else if a.voice_id > b.voice_id {
      1
    } else if a.midi < b.midi {
      -1
    } else if a.midi > b.midi {
      1
    } else {
      0
    }
  })

  let safe_total = if total_dur > 1.0e-5 { total_dur } else { 1.0 }
  let enable_final_rit = match self.preset {
    PlayerPreset::Literal => false
    _ => raw_notes.length() >= 4
  }
  let final_threshold = safe_total * 0.72

  let perf_notes : Array[PerfNote] = []
  for i in 0..<raw_notes.length() {
    let n = raw_notes[i]
    let ppos = if n.has_phrase_pos {
      n.phrase_pos
    } else {
      clamp_perf(n.onset_sec / safe_total, 0.0, 1.0)
    }
    let is_final = enable_final_rit && n.onset_sec >= final_threshold - 1.0e-5
    perf_notes.push({
      onset_sec: n.onset_sec,
      dur_sec: n.dur_sec,
      midi: n.midi,
      velocity: n.velocity,
      track_id: n.track_id,
      voice_id: n.voice_id,
      phrase_pos: ppos,
      is_final_phrase: is_final,
      chord_root_pc: n.chord_root_pc,
      key_root_pc: n.key_pc,
      vibrato_depth: 0.0,
      vibrato_delay_ms: self.kth.vibrato_onset_ms,
      automation: n.automation,
    })
  }

  // Pipe through KTH Director Musices + SyncOnMel
  let kth_out = match self.preset {
    PlayerPreset::Literal => perf_notes
    _ => apply_kth_palette(perf_notes, self.kth)
  }

  // Pipe through ensemble-locked groove & 1/f PinkHumanizer
  apply_ensemble_groove(kth_out, self, safe_bpm, seed)
}

///|
/// Canonical one-shot expressive rendering entrypoint:
/// expands all `@music.Ornament`s using active `KeySig`, applies `Articulation` gate ratios,
/// realizes `Dynamic` & delayed vibrato as `@score.AutoCurve`s, and pipes through KTH + `SyncOnMel`.
pub fn ExpressivePlayer::render_music(
  m : @music.Music[Int],
  bpm : Double,
  key_root : Int,
  is_minor : Bool,
  preset : PlayerPreset,
  seed : UInt64,
) -> Array[PerfNote] {
  let player = ExpressivePlayer::from_preset(preset)
  player.interpret_music(m, bpm, key_root, is_minor, seed)
}
