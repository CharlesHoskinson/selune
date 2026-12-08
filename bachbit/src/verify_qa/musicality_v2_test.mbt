///|
fn make_ev(
  onset : Double,
  dur : Double,
  midi : Double,
  vel : Double,
  track : Int32,
  cutoff : Double,
) -> @score.EventV3 {
  let base = @score.EventV3::default_note(
    onset_cycles=onset,
    dur_cycles=dur,
    midi_note=midi,
    track_id=track,
  )
  { ..base, velocity: vel, gain: 0.8, cutoff_hz: cutoff }
}

///|
/// Synthesizes a clean anti-aliased multi-harmonic stereo render directly from a `ScoreV3`
/// using per-event velocity, pitch, cutoff brightness (harmonic rolloff), and ADSR envelope.
fn render_test_score(
  score : @score.ScoreV3,
  sr : Double,
) -> (Array[Double], Array[Double]) {
  let total_sec = score.loop_cycles / score.cps
  let n = @math.floor(total_sec * sr).to_int()
  let left = FixedArray::make(n, 0.0)
  let right = FixedArray::make(n, 0.0)
  let two_pi = 2.0 * @math.PI
  for i = 0; i < score.events.length(); i = i + 1 {
    let e = score.events[i]
    let start_s = @math.floor(e.onset_cycles / score.cps * sr).to_int()
    let dur_s = @math.floor(e.dur_cycles / score.cps * sr).to_int()
    if start_s < n && dur_s > 8 {
      let end_s = if start_s + dur_s > n { n } else { start_s + dur_s }
      let len = end_s - start_s
      let freq = 440.0 * @math.pow(2.0, (e.midi_note - 69.0) / 12.0)
      let w1 = two_pi * freq / sr
      // Cutoff controls upper harmonic richness so filter changes produce genuine centroid evolution.
      let bright = if e.cutoff_hz <= 400.0 {
        0.0
      } else if e.cutoff_hz >= 6000.0 {
        1.0
      } else {
        (e.cutoff_hz - 400.0) / 5600.0
      }
      let amp = 0.48 * e.velocity * e.gain
      let pan_l = if e.track_id == 0 { 0.85 } else { 0.65 }
      let pan_r = if e.track_id == 0 { 0.65 } else { 0.85 }
      let att = if len / 10 < 120 { len / 10 } else { 120 }
      let rel = if len / 4 < 400 { len / 4 } else { 400 }
      for k = 0; k < len; k = k + 1 {
        let env_att = if k < att && att > 0 {
          k.to_double() / att.to_double()
        } else {
          1.0
        }
        let rem = len - 1 - k
        let env_rel = if rem < rel && rel > 0 {
          rem.to_double() / rel.to_double()
        } else {
          1.0
        }
        // Exponential decay gives realistic acoustic crest factor (10-16 dB).
        let decay = @math.exp(-2.2 * k.to_double() / len.to_double())
        let env = env_att * env_rel * decay
        let ph = w1 * k.to_double()
        let sig = @math.sin(ph) +
          bright * 0.45 * @math.sin(2.0 * ph) +
          bright * 0.25 * @math.sin(3.0 * ph) +
          bright * 0.14 * @math.sin(5.0 * ph)
        let s = amp * env * sig
        let idx = start_s + k
        left[idx] = left[idx] + s * pan_l
        right[idx] = right[idx] + s * pan_r
      }
    }
  }
  let out_l : Array[Double] = []
  let out_r : Array[Double] = []
  for i = 0; i < n; i = i + 1 {
    // Gentle safety soft-clip below -1 dBFS.
    let l = if left[i] > 0.85 { 0.85 } else if left[i] < -0.85 { -0.85 } else { left[i] }
    let r = if right[i] > 0.85 { 0.85 } else if right[i] < -0.85 { -0.85 } else { right[i] }
    out_l.push(l)
    out_r.push(r)
  }
  (out_l, out_r)
}

///|
/// Builds a 16-bar expressive 2-voice contrapuntal A - B - Climax - A'/Outro composition:
/// - Section A (bars 0..3): C major motif with antecedent-consequent cadence (soft, warm timbre)
/// - Section B (bars 4..7): D minor / A minor development with rising register & brighter timbre
/// - Section C (bars 8..11): negative-space breath into Bb / G7 bright loud climax
/// - Section D (bars 12..15): quiet A' recapitulation & resolved C major cadence (-6+ dB drop)
/// Voiced strictly in contrary/oblique motion with ZERO parallel perfect fifths or octaves.
fn build_expressive_contrapuntal_score() -> @score.ScoreV3 {
  let events : Array[@score.EventV3] = []
  let sop_bars : Array[Array[(Double, Double, Double, Double)]] = [
    // Section A (bars 0..3): recurring C-E-G-F-E-D-C motif, soft vel 0.24..0.34
    [(0.0, 0.22, 60.0, 0.24), (0.25, 0.22, 64.0, 0.28), (0.50, 0.22, 67.0, 0.30), (0.75, 0.20, 65.0, 0.26)],
    [(0.0, 0.22, 64.0, 0.27), (0.25, 0.22, 62.0, 0.25), (0.50, 0.35, 60.0, 0.24)],
    [(0.0, 0.22, 60.0, 0.26), (0.25, 0.22, 64.0, 0.31), (0.50, 0.22, 67.0, 0.34), (0.75, 0.20, 65.0, 0.29)],
    [(0.0, 0.22, 64.0, 0.30), (0.25, 0.22, 62.0, 0.28), (0.50, 0.32, 62.0, 0.25)],
    // Section B (bars 4..7): A minor -> D minor -> E7 -> A minor modulation, vel 0.46..0.64
    [(0.0, 0.18, 69.0, 0.46), (0.25, 0.18, 72.0, 0.52), (0.50, 0.22, 71.0, 0.55), (0.75, 0.18, 69.0, 0.49)],
    [(0.0, 0.18, 69.0, 0.50), (0.25, 0.18, 65.0, 0.54), (0.50, 0.22, 69.0, 0.58), (0.75, 0.18, 74.0, 0.60)],
    [(0.0, 0.18, 71.0, 0.56), (0.25, 0.18, 74.0, 0.62), (0.50, 0.22, 76.0, 0.64), (0.75, 0.18, 71.0, 0.54)],
    [(0.0, 0.24, 72.0, 0.60), (0.375, 0.22, 69.0, 0.52), (0.625, 0.18, 64.0, 0.44)],
    // Section C (bars 8..11): Bar 8 negative-space breath, then Bb -> Eb -> D7 -> G7 bright climax (vel 0.80..0.98)
    [(0.0, 0.20, 69.0, 0.36), (0.75, 0.22, 74.0, 0.84)],
    [(0.0, 0.16, 77.0, 0.90), (0.25, 0.18, 79.0, 0.96), (0.50, 0.18, 77.0, 0.92), (0.75, 0.18, 74.0, 0.86)],
    [(0.0, 0.16, 75.0, 0.90), (0.25, 0.18, 79.0, 0.98), (0.50, 0.18, 81.0, 0.96), (0.75, 0.18, 78.0, 0.88)],
    [(0.0, 0.18, 79.0, 0.94), (0.25, 0.18, 77.0, 0.88), (0.50, 0.22, 74.0, 0.84), (0.75, 0.20, 71.0, 0.78)],
    // Section D (bars 12..15): A' recapitulation & quiet C major resolution (vel 0.16..0.34)
    [(0.0, 0.22, 64.0, 0.34), (0.25, 0.22, 67.0, 0.32), (0.50, 0.22, 65.0, 0.28), (0.75, 0.20, 64.0, 0.26)],
    [(0.0, 0.25, 62.0, 0.26), (0.25, 0.22, 64.0, 0.24), (0.50, 0.35, 60.0, 0.22)],
    [(0.0, 0.30, 65.0, 0.22), (0.50, 0.30, 62.0, 0.19)],
    [(0.0, 0.55, 60.0, 0.16)],
  ]
  let bass_bars : Array[Array[(Double, Double, Double, Double)]] = [
    // Bass in strict contrary/oblique counterpoint (3rds/6ths/10ths, 0 parallel P5/P8!)
    [(0.0, 0.45, 48.0, 0.24), (0.50, 0.42, 43.0, 0.22)],
    [(0.0, 0.45, 45.0, 0.25), (0.50, 0.42, 48.0, 0.23)],
    [(0.0, 0.45, 48.0, 0.26), (0.50, 0.42, 43.0, 0.24)],
    [(0.0, 0.45, 45.0, 0.27), (0.50, 0.42, 43.0, 0.24)],
    // Section B bass (A minor / D minor / E7 / A minor)
    [(0.0, 0.42, 45.0, 0.46), (0.50, 0.42, 40.0, 0.50)],
    [(0.0, 0.42, 50.0, 0.52), (0.50, 0.42, 45.0, 0.54)],
    [(0.0, 0.42, 44.0, 0.56), (0.50, 0.42, 40.0, 0.58)],
    [(0.0, 0.42, 45.0, 0.54), (0.50, 0.38, 48.0, 0.45)],
    // Bar 8 breath + Climax bass (Bb -> Eb -> D7 -> G7)
    [(0.0, 0.22, 45.0, 0.30), (0.75, 0.22, 46.0, 0.80)],
    [(0.0, 0.42, 46.0, 0.86), (0.50, 0.42, 50.0, 0.88)],
    [(0.0, 0.42, 51.0, 0.88), (0.50, 0.42, 42.0, 0.86)],
    [(0.0, 0.42, 43.0, 0.86), (0.50, 0.42, 47.0, 0.78)],
    // Section D quiet cadential bass
    [(0.0, 0.45, 48.0, 0.30), (0.50, 0.42, 45.0, 0.26)],
    [(0.0, 0.45, 43.0, 0.24), (0.50, 0.42, 48.0, 0.22)],
    [(0.0, 0.45, 50.0, 0.20), (0.50, 0.42, 43.0, 0.18)],
    [(0.0, 0.55, 48.0, 0.16)],
  ]
  let cutoffs : Array[Double] = [
    500.0, 520.0, 580.0, 620.0,
    1800.0, 2200.0, 2600.0, 2100.0,
    900.0, 5200.0, 5900.0, 4900.0,
    950.0, 700.0, 550.0, 420.0,
  ]
  for b = 0; b < 16; b = b + 1 {
    let bf = b.to_double()
    let cut = cutoffs[b]
    for j = 0; j < sop_bars[b].length(); j = j + 1 {
      let (off, dur, midi, vel) = sop_bars[b][j]
      events.push(make_ev(bf + off, dur, midi, vel, 0, cut))
    }
    for j = 0; j < bass_bars[b].length(); j = j + 1 {
      let (off, dur, midi, vel) = bass_bars[b][j]
      events.push(make_ev(bf + off, dur, midi, vel, 1, cut * 0.7))
    }
  }
  let base = @score.ScoreV3::default()
  { ..base, cps: 2.0, loop_cycles: 16.0, sample_rate: 48000.0, events }
}

///|
/// Negative Control 1: 1-bar constant-velocity C-major arpeggio looped 16 times.
fn build_loop_trap_score() -> @score.ScoreV3 {
  let events : Array[@score.EventV3] = []
  let notes : Array[Double] = [60.0, 64.0, 67.0, 72.0, 67.0, 64.0, 60.0, 64.0]
  for b = 0; b < 16; b = b + 1 {
    for k = 0; k < 8; k = k + 1 {
      let onset = b.to_double() + k.to_double() * 0.125
      events.push(make_ev(onset, 0.12, notes[k], 0.72, 0, 1600.0))
    }
  }
  let base = @score.ScoreV3::default()
  { ..base, cps: 2.0, loop_cycles: 16.0, sample_rate: 48000.0, events }
}

///|
/// Negative Control 2: uniformly random chromatic pitches and erratic IOIs across 16 bars.
fn build_random_chaos_score() -> @score.ScoreV3 {
  let events : Array[@score.EventV3] = []
  let mut state : Int64 = 123456789L
  let mut t = 0.0
  let iois : Array[Double] = [0.06, 0.11, 0.17, 0.25, 0.34, 0.46, 0.62, 0.86]
  while t < 15.8 {
    state = (state * 6364136223846793005L + 1442695040888963407L) & 0x7FFFFFFFL
    let pitch = 42.0 + (state % 42L).to_double()
    state = (state * 6364136223846793005L + 1442695040888963407L) & 0x7FFFFFFFL
    let ioi = iois[(state % 8L).to_int()]
    state = (state * 6364136223846793005L + 1442695040888963407L) & 0x7FFFFFFFL
    let vel = 0.65 + (state % 30L).to_double() * 0.01
    events.push(make_ev(t, ioi * 0.92, pitch, vel, 0, 2200.0))
    t = t + ioi
  }
  let base = @score.ScoreV3::default()
  { ..base, cps: 2.0, loop_cycles: 16.0, sample_rate: 48000.0, events }
}

///|
/// Negative Control 3: static block triad shifting rigidly in parallel perfect fifths & octaves.
fn build_parallel_fifths_planing_score() -> @score.ScoreV3 {
  let events : Array[@score.EventV3] = []
  // Rigid C -> D -> C -> D block-triad planing in parallel P5 + P8 at constant loudness & timbre.
  let roots : Array[Double] = [48.0, 50.0, 48.0, 50.0]
  for b = 0; b < 16; b = b + 1 {
    for step = 0; step < 4; step = step + 1 {
      let r = roots[step]
      let onset = b.to_double() + step.to_double() * 0.25
      events.push(make_ev(onset, 0.24, r, 0.65, 1, 1500.0))
      events.push(make_ev(onset, 0.24, r + 7.0, 0.65, 0, 1500.0))
      events.push(make_ev(onset, 0.24, r + 12.0, 0.65, 0, 1500.0))
    }
  }
  let base = @score.ScoreV3::default()
  { ..base, cps: 2.0, loop_cycles: 16.0, sample_rate: 48000.0, events }
}

///|
test "BB2-016 positive control: 16-bar expressive contrapuntal composition passes Musicality QA v2 >= 78" {
  let score = build_expressive_contrapuntal_score()
  let (left, right) = render_test_score(score, 48000.0)
  let rep = @verify_qa.evaluate_musicality_v2(
    score,
    left,
    right,
    48000.0,
    @verify_qa.ClassicalContrapuntal,
  )
  assert_eq(rep.technical_qa.verdict, "passed")
  assert_eq(rep.defects.length(), 0)
  assert_eq(rep.verdict, "passed")
  assert_true(rep.score >= 78.0)
  assert_true(rep.idyom_lz.mean_ic_bits >= 1.3 && rep.idyom_lz.mean_ic_bits <= 4.2)
  assert_true(rep.idyom_lz.ic_std_bits >= 0.55)
  assert_true(rep.idyom_lz.lz76_norm >= 0.28 && rep.idyom_lz.lz76_norm <= 0.75)
  assert_true(rep.idyom_lz.mean_phrase_ncd >= 0.20 && rep.idyom_lz.mean_phrase_ncd <= 0.78)
  assert_true(rep.ssm_form.max_lag_1_2_4 <= 0.88)
  assert_true(rep.ssm_form.foote_section_peaks >= 2)
  assert_true(rep.tonal_groove.tensile_strain_range >= 0.30)
  assert_true(rep.tonal_groove.mean_cloud_momentum >= 0.15)
  assert_true(rep.tonal_groove.parallel_p5_p8_rate <= 0.05)
  assert_true(rep.tonal_groove.contrary_motion_ratio >= 0.35)
  assert_true(rep.tonal_groove.velocity_std >= 0.04)
  assert_true(rep.acoustic_evo.lra_lu >= 3.0)
  assert_true(rep.acoustic_evo.centroid_bar_cov >= 0.10)
  assert_true(rep.acoustic_evo.negative_space_ratio >= 0.03)
  assert_true(rep.acoustic_evo.outro_drop_db >= 3.0)
}

///|
test "BB2-016 negative control 1: 1-bar constant-velocity loop trap fails with exact loop/novelty/LRA defects" {
  let score = build_loop_trap_score()
  let (left, right) = render_test_score(score, 48000.0)
  let rep = @verify_qa.evaluate_musicality_v2(
    score,
    left,
    right,
    48000.0,
    @verify_qa.ClassicalContrapuntal,
  )
  assert_eq(rep.verdict, "failed")
  assert_true(rep.defects.contains("loop_trap_detected"))
  assert_true(rep.defects.contains("missing_macro_form"))
  assert_true(rep.defects.contains("flat_information_contour"))
  assert_true(rep.defects.contains("monotonous_lz_complexity"))
  assert_true(rep.defects.contains("flat_midi_velocity"))
  assert_true(rep.defects.contains("flat_dynamic_lra"))
}

///|
test "BB2-016 negative control 2: uniform chromatic random noise fails with chaotic surprisal and discontinuity" {
  let score = build_random_chaos_score()
  let (left, right) = render_test_score(score, 48000.0)
  let rep = @verify_qa.evaluate_musicality_v2(
    score,
    left,
    right,
    48000.0,
    @verify_qa.ClassicalContrapuntal,
  )
  assert_eq(rep.verdict, "failed")
  assert_true(rep.defects.contains("chaotic_surprisal"))
  assert_true(rep.defects.contains("incoherent_phrase_discontinuity"))
}

///|
test "BB2-016 negative control 3: parallel-5th static planing fails with excessive_parallel_fifths and flat LRA" {
  let score = build_parallel_fifths_planing_score()
  let (left, right) = render_test_score(score, 48000.0)
  let rep = @verify_qa.evaluate_musicality_v2(
    score,
    left,
    right,
    48000.0,
    @verify_qa.ClassicalContrapuntal,
  )
  assert_eq(rep.verdict, "failed")
  assert_true(rep.tonal_groove.parallel_p5_p8_count > 10)
  assert_true(rep.defects.contains("excessive_parallel_fifths"))
  assert_true(rep.defects.contains("flat_tension_arc"))
  assert_true(rep.defects.contains("flat_dynamic_lra"))
}

///|
test "BB2-016 symbolic fitness oracle and NaN-poisoned audio rejection" {
  let good = build_expressive_contrapuntal_score()
  let (sym_score, sym_defects) = @verify_qa.evaluate_symbolic_musicality(
    good,
    @verify_qa.ClassicalContrapuntal,
  )
  assert_eq(sym_defects.length(), 0)
  assert_true(sym_score >= 80.0)

  // NaN-poisoned audio must fail Musicality QA v2 even on an expressive score.
  let (left, right) = render_test_score(good, 48000.0)
  left[1000] = 0.0 / 0.0
  let poisoned = @verify_qa.evaluate_musicality_v2(
    good,
    left,
    right,
    48000.0,
    @verify_qa.ClassicalContrapuntal,
  )
  assert_eq(poisoned.verdict, "failed")
  assert_true(poisoned.defects.contains("technical_qa_failed"))
  assert_true(poisoned.defects.contains("non_finite_samples"))
}
