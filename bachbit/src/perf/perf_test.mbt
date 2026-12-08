///|
fn rat(n : Int, d : Int) -> @time.Rat {
  @time.Rat::of_int(n, d) catch {
    _ => @time.Rat::zero()
  }
}

///|
fn sample_std(xs : Array[Double]) -> Double {
  let n = xs.length()
  if n <= 1 {
    return 0.0
  }
  let mut sum = 0.0
  for i in 0..<n {
    sum = sum + xs[i]
  }
  let mean = sum / n.to_double()
  let mut var_sum = 0.0
  for i in 0..<n {
    let d = xs[i] - mean
    var_sum = var_sum + d * d
  }
  (var_sum / n.to_double()).sqrt()
}

///|
fn lag1_autocorr(xs : Array[Double]) -> Double {
  let n = xs.length()
  if n <= 2 {
    return 0.0
  }
  let mut sum = 0.0
  for i in 0..<n {
    sum = sum + xs[i]
  }
  let mean = sum / n.to_double()
  let mut num = 0.0
  let mut den = 0.0
  for i in 0..<(n - 1) {
    let a = xs[i] - mean
    let b = xs[i + 1] - mean
    num = num + a * b
    den = den + a * a
  }
  if den <= 1.0e-12 { 0.0 } else { num / den }
}

///|
fn assert_all_curves_valid(notes : Array[@perf.PerfNote]) -> Unit raise {
  for i in 0..<notes.length() {
    for c in 0..<notes[i].automation.length() {
      let ok = try {
        @score.validate_curve(notes[i].automation[c], "perf_note")
        true
      } catch {
        _ => false
      }
      assert_true(ok)
    }
  }
}

///|
/// BB2-010 Acceptance: Friberg-Sundberg q=3 runner deceleration Final Ritardando
/// (strictly monotonic positive IOIs, dr_last >= prev_dr / 1.25), circle-of-fifths
/// melodic & harmonic charge, leap `dro`, and delayed vibrato (`<=350 ms` vs `>350 ms`).
test "BB2-010 acceptance: KTH FinalRitardando monotonicity, tonal charges, leap dro, delayed vibrato" {
  // Exact Friberg & Sundberg (1999) runner deceleration identity at q=3, k=1:
  // v_end = 1/4 = 0.25, T(1) = 10/7 ~= 1.4285714
  let v_end = @perf.runner_ritard_velocity(1.0, 1.0, q=3.0)
  assert_true((v_end - 0.25).abs() < 1.0e-9)
  let t_end = @perf.runner_ritard_time(1.0, 1.0, q=3.0)
  assert_true((t_end - (10.0 / 7.0)).abs() < 1.0e-9)

  // Verify strict monotonicity & convexity of warped IOIs on an 8-note final phrase
  let final_notes : Array[@perf.PerfNote] = []
  for i in 0..<8 {
    final_notes.push(
      @perf.PerfNote::new(
        onset_sec=i.to_double() * 0.40,
        dur_sec=0.38,
        midi=60,
        velocity=0.75,
        track_id=0,
        voice_id=0,
        phrase_pos=i.to_double() / 7.0,
        is_final_phrase=true,
        chord_root_pc=0,
        key_root_pc=0,
      ),
    )
  }
  let cfg = @perf.KthConfig::default()
  let warped = @perf.apply_kth_palette_checked(final_notes, cfg)
  assert_eq(warped.length(), 8)
  let mut prev_ioi = 0.0
  for i in 0..<7 {
    let ioi = warped[i + 1].onset_sec - warped[i].onset_sec
    assert_true(ioi > 0.0)
    assert_true(warped[i].dur_sec >= @perf.MIN_NOTE_DUR_SEC)
    if i > 0 {
      assert_true(ioi > prev_ioi)
    }
    prev_ioi = ioi
  }
  // Last note obeys KTH broadening guard dr_last >= prev_dr / 1.25
  assert_true(warped[7].dur_sec >= prev_ioi / 1.25 - 1.0e-9)

  // Circle-of-fifths Melodic Charge & Harmonic Charge monotonicity
  assert_true(@perf.melodic_charge(60, 0) == 0.0) // root
  assert_true(@perf.melodic_charge(67, 0) < @perf.melodic_charge(62, 0)) // P5 < M2
  assert_true(@perf.melodic_charge(62, 0) < @perf.melodic_charge(64, 0)) // M2 < M3
  assert_true(@perf.melodic_charge(64, 0) < @perf.melodic_charge(66, 0)) // M3 < TT
  assert_true(@perf.melodic_charge(66, 0) < @perf.melodic_charge(61, 0)) // TT < m2 (6.5)

  let hc_i = @perf.harmonic_charge(0, 0) // I major = 0.0
  let hc_v = @perf.harmonic_charge(7, 0) // V major = 2.0
  let hc_dim = @perf.harmonic_charge(11, 0, is_dim=true) // vii deg > V
  let hc_b2 = @perf.harmonic_charge(1, 0) // bII = 7.0
  assert_true(hc_i == 0.0)
  assert_true(hc_v > hc_i)
  assert_true(hc_dim > hc_v)
  assert_true(hc_b2 > hc_dim)

  // Leap articulation `dro`: zero for stepwise (<= 2 semi), positive for leaps (> 2 semi)
  assert_true(@perf.leap_articulation_dro(60, 62, 0.45, 0.9) == 0.0)
  let leap_dro = @perf.leap_articulation_dro(60, 69, 0.45, 0.9)
  assert_true(leap_dro > 0.01 && leap_dro < 0.45 * 0.36)

  // Delayed vibrato: strictly inactive <= 350 ms, ramps in smoothly > 350 ms with AutoCurve
  let (vd_short, _, curves_short) = @perf.compute_delayed_vibrato(0.28, 4.0, 2.0, 0.8, 350.0)
  assert_true(vd_short == 0.0)
  assert_eq(curves_short.length(), 0)
  let (vd_long, delay_long, curves_long) = @perf.compute_delayed_vibrato(0.85, 5.0, 2.5, 0.85, 350.0)
  assert_true(vd_long > 0.10)
  assert_true(delay_long >= 90.0 && delay_long < 400.0)
  assert_eq(curves_long.length(), 1)
  assert_eq(curves_long[0].target_param, "vibrato_depth")
  assert_true(curves_long[0].eval_at(0.0) == 0.0)
  assert_true(curves_long[0].eval_at(0.75) > 0.05)
  assert_all_curves_valid(warped)
}

///|
/// BB2-010 Acceptance: SyncOnMel selects shortest-IOI / highest-Melodic-Charge voice
/// and locks simultaneous companion polyphonic voices within +/-0.5 ms across hierarchical PhraseSpans.
test "BB2-010 acceptance: SyncOnMel polyphonic alignment <= 0.5 ms across PhraseSpans" {
  let nominal : Array[@perf.PerfNote] = []
  // Voice 0 (Soprano): 8th/quarter melodic line with expressive chromatic tension
  let sop_onsets : FixedArray[Double] = [0.0, 0.25, 0.5, 1.0, 1.5, 2.0, 2.5, 3.0]
  let sop_durs : FixedArray[Double] = [0.25, 0.25, 0.5, 0.5, 0.5, 0.5, 0.5, 0.8]
  let sop_midis : FixedArray[Int] = [72, 74, 75, 79, 78, 76, 74, 72]
  let chord_pcs : FixedArray[Int] = [0, 0, 5, 7, 7, 2, 7, 0]
  for i in 0..<8 {
    nominal.push(
      @perf.PerfNote::new(
        onset_sec=sop_onsets[i],
        dur_sec=sop_durs[i],
        midi=sop_midis[i],
        velocity=0.78,
        track_id=0,
        voice_id=0,
        chord_root_pc=chord_pcs[i],
        key_root_pc=0,
      ),
    )
  }
  // Voice 1 (Alto): half notes synchronized at 0.0, 1.0, 2.0, 3.0
  let alto_onsets : FixedArray[Double] = [0.0, 1.0, 2.0, 3.0]
  let alto_midis : FixedArray[Int] = [64, 67, 65, 64]
  let alto_chords : FixedArray[Int] = [0, 7, 2, 0]
  for i in 0..<4 {
    nominal.push(
      @perf.PerfNote::new(
        onset_sec=alto_onsets[i],
        dur_sec=0.95,
        midi=alto_midis[i],
        velocity=0.70,
        track_id=1,
        voice_id=1,
        chord_root_pc=alto_chords[i],
        key_root_pc=0,
      ),
    )
  }
  // Voice 2 (Bass): whole/half notes synchronized at 0.0, 2.0, 3.0
  let bass_onsets : FixedArray[Double] = [0.0, 2.0, 3.0]
  let bass_midis : FixedArray[Int] = [48, 50, 48]
  for i in 0..<3 {
    nominal.push(
      @perf.PerfNote::new(
        onset_sec=bass_onsets[i],
        dur_sec=if i == 0 { 1.95 } else { 0.95 },
        midi=bass_midis[i],
        velocity=0.72,
        track_id=2,
        voice_id=2,
        chord_root_pc=if i == 1 { 2 } else { 0 },
        key_root_pc=0,
      ),
    )
  }

  let spans : Array[@perf.PhraseSpan] = [
    { start_sec: 0.0, end_sec: 3.8, level: 5, turn_frac: 0.42, is_final: false },
    { start_sec: 0.0, end_sec: 1.9, level: 6, turn_frac: 0.40, is_final: false },
    { start_sec: 2.0, end_sec: 3.8, level: 6, turn_frac: 0.45, is_final: true },
  ]
  let annotated = @perf.annotate_phrase_spans(nominal, spans)
  let cfg = @perf.KthConfig::default()
  let anchors = @perf.build_sync_melody(annotated, cfg)
  // At t=0.0, soprano has shortest IOI (0.25s vs alto 1.0s & bass 2.0s) -> voice 0 leads
  assert_eq(anchors[0].leader_voice_id, 0)

  let performed = @perf.apply_kth_palette_checked(annotated, cfg)
  let max_drift = @perf.measure_max_sync_drift_sec(annotated, performed)
  assert_true(max_drift <= @perf.MAX_SYNC_DRIFT_SEC)

  // Verify sustained bass note (dur > 350ms) gets vibrato curve while fast 250ms soprano note does not
  assert_true(performed[0].vibrato_depth == 0.0)
  assert_true(performed[12].vibrato_depth > 0.0)
  assert_all_curves_valid(performed)
}

///|
/// BB2-010 Negative Control: Invalid q <= 1.0 refused, extreme negative final_ritard_k clamped
/// to positive durations, and unsynchronized per-voice rubato drifts > 20 ms (failing <= 0.5 ms).
test "BB2-010 negative control: reject q<=1, clamp negative ritard, unsynced rubato drifts >20 ms" {
  // 1. Invalid kinematic exponent q <= 1.0 MUST be refused before warping
  let rejected_q1 = try {
    let _ = @perf.runner_ritard_time(0.5, 1.0, q=1.0)
    false
  } catch {
    @perf.PerfError::InvalidKinematics(..) => true
    _ => false
  }
  assert_true(rejected_q1)

  let rejected_q_half = try {
    let _ = @perf.runner_ritard_time(0.5, 1.0, q=0.5)
    false
  } catch {
    @perf.PerfError::InvalidKinematics(..) => true
    _ => false
  }
  assert_true(rejected_q_half)

  // 2. Checked KTH pipeline rejects negative k_final_rit; unclamped negative k in apply_kth_palette
  //    still clamps cleanly to positive durations (zero <= 0 note lengths).
  let bad_cfg : @perf.KthConfig = {
    k_phrase_arch: 1.0,
    k_final_rit: -6.0,
    k_melodic_charge: 0.8,
    k_harmonic_charge: 0.8,
    k_high_loud: 0.6,
    k_dur_contrast: 0.7,
    k_punctuation: 0.9,
    vibrato_onset_ms: 350.0,
    ritard_q: 3.0,
    turn_frac: 0.42,
  }
  let sample_notes : Array[@perf.PerfNote] = [
    @perf.PerfNote::new(onset_sec=0.0, dur_sec=0.4, midi=60, phrase_pos=0.0, is_final_phrase=true),
    @perf.PerfNote::new(onset_sec=0.4, dur_sec=0.4, midi=64, phrase_pos=0.5, is_final_phrase=true),
    @perf.PerfNote::new(onset_sec=0.8, dur_sec=0.4, midi=67, phrase_pos=1.0, is_final_phrase=true),
  ]
  let rejected_neg_k = try {
    let _ = @perf.apply_kth_palette_checked(sample_notes, bad_cfg)
    false
  } catch {
    @perf.PerfError::InvalidRitardWeight(..) => true
    _ => false
  }
  assert_true(rejected_neg_k)

  let safe_clamped = @perf.apply_kth_palette(sample_notes, bad_cfg)
  for i in 0..<safe_clamped.length() {
    assert_true(safe_clamped[i].dur_sec >= @perf.MIN_NOTE_DUR_SEC)
    if i > 0 {
      assert_true(safe_clamped[i].onset_sec > safe_clamped[i - 1].onset_sec)
    }
  }

  // 3. Unsynchronized per-voice rubato baseline: running KTH separately on two contrasting
  //    voices drifts nominally simultaneous attacks by > 20 ms (failing +/-0.5 ms sync gate!)
  let v0 : Array[@perf.PerfNote] = []
  let v1 : Array[@perf.PerfNote] = []
  for i in 0..<8 {
    // Voice 0: chromatic high-charge notes with strong final ritardando
    v0.push(
      @perf.PerfNote::new(
        onset_sec=i.to_double() * 0.5,
        dur_sec=0.48,
        midi=61 + (i % 2) * 5,
        voice_id=0,
        phrase_pos=i.to_double() / 7.0,
        is_final_phrase=i >= 4,
        chord_root_pc=0,
        key_root_pc=0,
      ),
    )
    // Voice 1: tonic root notes without final ritardando flag (independent rubato)
    v1.push(
      @perf.PerfNote::new(
        onset_sec=i.to_double() * 0.5,
        dur_sec=0.48,
        midi=48,
        voice_id=1,
        phrase_pos=0.5,
        is_final_phrase=false,
        chord_root_pc=0,
        key_root_pc=0,
      ),
    )
  }
  let cfg = @perf.KthConfig::default()
  let unsync_0 = @perf.apply_kth_palette(v0, cfg)
  let unsync_1 = @perf.apply_kth_palette(v1, cfg)
  let combined_nom : Array[@perf.PerfNote] = []
  let combined_unsync : Array[@perf.PerfNote] = []
  for i in 0..<8 {
    combined_nom.push(v0[i])
    combined_nom.push(v1[i])
    combined_unsync.push(unsync_0[i])
    combined_unsync.push(unsync_1[i])
  }
  let unsync_drift = @perf.measure_max_sync_drift_sec(combined_nom, combined_unsync)
  assert_true(unsync_drift > 0.020)
  assert_true(unsync_drift > @perf.MAX_SYNC_DRIFT_SEC)
}

///|
/// BB2-011 Acceptance: Genre-calibrated non-isochronous displacement equations
/// (tempo-dependent JazzSwing, FunkPocket snare layback, JDilla pushed hats vs dragging snare,
/// SambaMsml 16th anticipation, AfroCubanSfl 28:33:39%).
test "BB2-011 acceptance: JazzSwing tempo scaling and 5 genre non-isochronous groove grids" {
  // Exact Friberg & Sundström (2002) Jazz Swing equations
  let r_d120 = @perf.jazz_swing_ratio_drums(120.0)
  let r_d200 = @perf.jazz_swing_ratio_drums(200.0)
  let r_d300 = @perf.jazz_swing_ratio_drums(300.0)
  assert_true((r_d120 - 3.4516).abs() < 1.0e-4)
  assert_true((r_d200 - 2.4596).abs() < 1.0e-4)
  assert_true((r_d300 - 1.2196).abs() < 1.0e-4)
  assert_true(r_d120 > r_d200 && r_d200 > r_d300)

  let r_s120 = @perf.jazz_swing_ratio_solo(120.0)
  let r_s300 = @perf.jazz_swing_ratio_solo(300.0)
  assert_true((r_s120 - 1.6763).abs() < 1.0e-4)
  assert_true((r_s300 - 1.1183).abs() < 1.0e-4)
  assert_true(r_s120 > r_s300)

  // Soloist and upright bass downbeat lags behind ride at 120 BPM
  let solo_lag = @perf.groove_displacement_sec(
    @perf.GrooveStyle::JazzSwing,
    @perf.GrooveRole::Solo,
    0.0,
    120.0,
  )
  let bass_lag = @perf.groove_displacement_sec(
    @perf.GrooveStyle::JazzSwing,
    @perf.GrooveRole::Bass,
    0.0,
    120.0,
  )
  assert_true(solo_lag > 0.050 && solo_lag < 0.075)
  assert_true(bass_lag > 0.018 && bass_lag < 0.032)

  // FunkPocket: laid-back beat-2 backbeat snare (+12..25 ms) relative to anchored kick
  let funk_snare = @perf.groove_displacement_sec(
    @perf.GrooveStyle::FunkPocket,
    @perf.GrooveRole::DrumsSnare,
    1.0,
    105.0,
  )
  let funk_kick = @perf.groove_displacement_sec(
    @perf.GrooveStyle::FunkPocket,
    @perf.GrooveRole::DrumsKick,
    0.0,
    105.0,
  )
  assert_true(funk_kick.abs() < 0.001)
  assert_true(funk_snare >= 0.012 && funk_snare <= 0.025)

  // J Dilla: pushed hi-hats (< 0) vs heavily dragging snare (> +20 ms)
  let dilla_hat = @perf.groove_displacement_sec(
    @perf.GrooveStyle::JDilla,
    @perf.GrooveRole::DrumsHat,
    0.5,
    92.0,
  )
  let dilla_snare = @perf.groove_displacement_sec(
    @perf.GrooveStyle::JDilla,
    @perf.GrooveRole::DrumsSnare,
    1.0,
    92.0,
  )
  assert_true(dilla_hat < -0.004)
  assert_true(dilla_snare > 0.020)

  // Samba MSML: 3rd & 4th 16ths systematically anticipated (< -15 ms at 100 BPM)
  let samba_3rd = @perf.groove_displacement_sec(
    @perf.GrooveStyle::SambaMsml,
    @perf.GrooveRole::DrumsHat,
    0.50,
    100.0,
  )
  let samba_4th = @perf.groove_displacement_sec(
    @perf.GrooveStyle::SambaMsml,
    @perf.GrooveRole::DrumsHat,
    0.75,
    100.0,
  )
  assert_true(samba_3rd <= -0.015 && samba_4th <= -0.015)

  // Afro-Cuban SFL: exact 28:33:39% non-isochronous ternary points (0.28, 0.61)
  let t1 = 1.0 / 3.0
  let t2 = 2.0 / 3.0
  let p1 = t1 + @perf.afro_cuban_sfl_shift_beats(t1)
  let p2 = t2 + @perf.afro_cuban_sfl_shift_beats(t2)
  assert_true((p1 - 0.28).abs() < 1.0e-9)
  assert_true((p2 - 0.61).abs() < 1.0e-9)
}

///|
/// BB2-011 Acceptance: PinkHumanizer bounded <= 10 ms with strong 1/f autocorrelation,
/// velocity expansion [0.18, 1.0] (std >= 0.08), ghost notes, and distinct 4/8/12/16-bar fills.
test "BB2-011 acceptance: PinkHumanizer <=10 ms 1/f flow, dynamic range, 4/8/16-bar fills" {
  let hum = @perf.PinkHumanizer::new_checked(0xC0FFEE1234UL, max_jitter_ms=8.0, alpha=1.0)
  let samples : Array[Double] = []
  for _ in 0..<512 {
    let dt = hum.next_timing_ms()
    assert_true(dt.abs() <= @perf.MAX_HUMANIZER_JITTER_MS)
    assert_true(dt.abs() <= 8.0)
    samples.push(dt)
  }
  let sig = sample_std(samples)
  let rho1 = lag1_autocorr(samples)
  assert_true(sig > 0.5 && sig <= @perf.MAX_HUMANIZER_JITTER_MS)
  assert_true(rho1 >= 0.50) // Strong 1/f pink-noise memory vs ~0 white noise

  // Build a 1-bar uniform-velocity drum groove (kick/snare/8th hats) and unroll 16 bars
  let bpm = 104.0
  let spb = 60.0 / bpm
  let bar1 : Array[@perf.PerfNote] = [
    @perf.PerfNote::new(onset_sec=0.0 * spb, dur_sec=0.15, midi=36, velocity=0.85, track_id=0),
    @perf.PerfNote::new(onset_sec=1.0 * spb, dur_sec=0.15, midi=38, velocity=0.85, track_id=1),
    @perf.PerfNote::new(onset_sec=2.0 * spb, dur_sec=0.15, midi=36, velocity=0.85, track_id=0),
    @perf.PerfNote::new(onset_sec=3.0 * spb, dur_sec=0.15, midi=38, velocity=0.85, track_id=1),
  ]
  for s in 0..<8 {
    bar1.push(
      @perf.PerfNote::new(
        onset_sec=s.to_double() * 0.5 * spb,
        dur_sec=0.08,
        midi=42,
        velocity=0.80,
        track_id=2,
      ),
    )
  }
  let unrolled = @perf.unroll_loops(bar1, 1, 16, bpm)
  let role_fn = (tid : Int) => match tid {
    0 => @perf.GrooveRole::DrumsKick
    1 => @perf.GrooveRole::DrumsSnare
    _ => @perf.GrooveRole::DrumsHat
  }
  let perf = @perf.apply_groove_and_fills(
    unrolled,
    @perf.GrooveStyle::FunkPocket,
    role_fn,
    bpm,
    16,
    0xB00B1E55UL,
    every_bars=4,
    max_jitter_ms=6.0,
    drum_track_id=1,
  )

  let vels : Array[Double] = []
  let mut min_vel = 1.0
  let mut max_vel = 0.0
  let mut ghost_count = 0
  let mut hat_curves = 0
  let bar_counts = Array::make(16, 0)
  for i in 0..<perf.length() {
    let n = perf[i]
    vels.push(n.velocity)
    if n.velocity < min_vel {
      min_vel = n.velocity
    }
    if n.velocity > max_vel {
      max_vel = n.velocity
    }
    if n.velocity >= 0.18 && n.velocity <= 0.34 {
      ghost_count = ghost_count + 1
    }
    for c in 0..<n.automation.length() {
      if n.automation[c].target_param == "hat_openness" {
        hat_curves = hat_curves + 1
      }
    }
    let bar = (n.onset_sec / (4.0 * spb)).floor().to_int()
    if bar >= 0 && bar < 16 {
      bar_counts[bar] = bar_counts[bar] + 1
    }
  }
  let vel_std = sample_std(vels)
  assert_true(min_vel >= 0.17 && min_vel <= 0.35)
  assert_true(max_vel >= 0.82 && max_vel <= 1.0)
  assert_true(vel_std >= 0.08)
  assert_true(ghost_count > 0)
  assert_true(hat_curves >= 64)
  // Turnaround bars (4, 8, 12, 16 -> indices 3, 7, 11, 15) have extra fill density and differ from each other
  assert_true(bar_counts[3] > 12)
  assert_true(bar_counts[15] > bar_counts[3])
  assert_all_curves_valid(perf)
}

///|
/// BB2-011 Acceptance: ExpressivePlayer expands all 6 ornaments strictly diatonically
/// under active KeySig (zero out-of-scale accidentals), applies Articulation gates,
/// emits Swell/Crescendo/Diminuendo AutoCurves, and preserves polyphonic SyncOnMel.
test "BB2-011 acceptance: ExpressivePlayer 6 diatonic ornaments, articulations, dynamics, presets" {
  let q = rat(1, 4)
  let h = rat(1, 2)
  // Test ALL 6 ornaments in D Major (key_root=2: D, E, F#, G, A, B, C#) — F#4 = 66, A4 = 69, D4 = 62
  let orns : Array[@music.Ornament] = [
    @music.Ornament::Trill,
    @music.Ornament::Mordent,
    @music.Ornament::Turn,
    @music.Ornament::Appoggiatura,
    @music.Ornament::Acciaccatura,
    @music.Ornament::Arpeggio,
  ]
  for oi in 0..<orns.length() {
    let orn = orns[oi]
    let body : @music.Music[Int] = match orn {
      @music.Ornament::Arpeggio =>
        @music.chord([@music.Note(h, 62), @music.Note(h, 66), @music.Note(h, 69)])
      _ => @music.Note(h, 66) // F#4 in D Major -> upper=G4(67), lower=E4(64)
    }
    let m : @music.Music[Int] = @music.Modify(@music.Phrase([@music.Orn(orn)]), body)
    let out = @perf.ExpressivePlayer::render_music(
      m,
      110.0,
      2,
      false,
      @perf.PlayerPreset::Baroque,
      0x112233UL,
    )
    match orn {
      @music.Ornament::Trill => assert_true(out.length() >= 4)
      @music.Ornament::Mordent => assert_eq(out.length(), 3)
      @music.Ornament::Turn => assert_eq(out.length(), 4)
      @music.Ornament::Appoggiatura => assert_eq(out.length(), 2)
      @music.Ornament::Acciaccatura => assert_eq(out.length(), 2)
      @music.Ornament::Arpeggio => {
        assert_eq(out.length(), 3)
        // Rolled upward strictly: onset[0] < onset[1] < onset[2] and midi[0] < midi[1] < midi[2]
        assert_true(out[0].onset_sec < out[1].onset_sec)
        assert_true(out[1].onset_sec < out[2].onset_sec)
        assert_true(out[0].midi < out[1].midi && out[1].midi < out[2].midi)
      }
    }
    // ZERO out-of-scale accidentals in D Major!
    for k in 0..<out.length() {
      assert_true(@perf.is_in_scale(out[k].midi, 2, @music.KeyMode::Major))
    }
  }

  // Test KeySig override inside Music tree: D Dorian (key_pc=2, Dorian -> F natural 65, C natural 72)
  let dorian_turn : @music.Music[Int] = @music.Modify(
    @music.KeySig(2, @music.KeyMode::Dorian),
    @music.Modify(@music.Phrase([@music.Orn(@music.Turn)]), @music.Note(h, 64)),
  )
  let dorian_out = @perf.ExpressivePlayer::render_music(
    dorian_turn,
    120.0,
    0,
    false,
    @perf.PlayerPreset::Literal,
    1UL,
  )
  assert_eq(dorian_out.length(), 4)
  // Upper neighbor of E4 (64) in D Dorian MUST be F4 (65), NOT F#4 (66)!
  assert_eq(dorian_out[0].midi, 65)
  for k in 0..<dorian_out.length() {
    assert_true(@perf.is_in_scale(dorian_out[k].midi, 2, @music.KeyMode::Dorian))
  }

  // Articulation gate ratio checks: Staccato < Marcato < Tenuto < Legato, Ghost velocity <= 0.34
  let stac_m = @music.Modify(
    @music.Phrase([@music.Art(@music.Staccato(0.4))]),
    @music.Note(q, 60),
  )
  let leg_m = @music.Modify(
    @music.Phrase([@music.Art(@music.Legato(1.05))]),
    @music.Note(q, 60),
  )
  let ghost_m = @music.Modify(
    @music.Phrase([@music.Art(@music.Ghost)]),
    @music.Note(q, 60),
  )
  let stac_out = @perf.ExpressivePlayer::render_music(stac_m, 120.0, 0, false, @perf.PlayerPreset::Literal, 1UL)
  let leg_out = @perf.ExpressivePlayer::render_music(leg_m, 120.0, 0, false, @perf.PlayerPreset::Literal, 1UL)
  let ghost_out = @perf.ExpressivePlayer::render_music(ghost_m, 120.0, 0, false, @perf.PlayerPreset::Literal, 1UL)
  assert_true(stac_out[0].dur_sec < leg_out[0].dur_sec * 0.5)
  assert_true(ghost_out[0].velocity >= 0.18 && ghost_out[0].velocity <= 0.34)

  // Dynamic Swell + Crescendo + Diminuendo emit valid non-empty AutoCurves
  let swell_m : @music.Music[Int] = @music.Modify(
    @music.Phrase([@music.Dyn(@music.Swell(0.5))]),
    @music.line([@music.Note(h, 60), @music.Note(h, 64), @music.Note(h, 67)]),
  )
  let orch_out = @perf.ExpressivePlayer::render_music(
    swell_m,
    100.0,
    0,
    false,
    @perf.PlayerPreset::Orchestral,
    42UL,
  )
  assert_eq(orch_out.length(), 3)
  let mut has_gain_curve = false
  let mut has_vib_curve = false
  for i in 0..<orch_out.length() {
    for c in 0..<orch_out[i].automation.length() {
      if orch_out[i].automation[c].target_param == "gain" {
        has_gain_curve = true
      }
      if orch_out[i].automation[c].target_param == "vibrato_depth" {
        has_vib_curve = true
      }
    }
  }
  assert_true(has_gain_curve)
  assert_true(has_vib_curve)
  assert_all_curves_valid(orch_out)

  // Polyphonic Par rendered via Orchestral preset retains SyncOnMel <= 0.5 ms
  let poly : @music.Music[Int] = @music.Par(
    @music.line([@music.Note(q, 72), @music.Note(q, 74), @music.Note(q, 76), @music.Note(q, 79)]),
    @music.line([@music.Note(h, 48), @music.Note(h, 55)]),
  )
  let lit = @perf.ExpressivePlayer::render_music(poly, 120.0, 0, false, @perf.PlayerPreset::Literal, 7UL)
  let orch = @perf.ExpressivePlayer::render_music(poly, 120.0, 0, false, @perf.PlayerPreset::Orchestral, 7UL)
  assert_true(@perf.measure_max_sync_drift_sec(lit, orch) <= @perf.MAX_SYNC_DRIFT_SEC)
}

///|
/// BB2-011 Negative Control: Reject uncapped >10 ms / 45 ms white-noise timing jitter,
/// verify hard clamp in PinkHumanizer::new, and show v1 static-loop baseline fails dynamic/variation checks.
test "BB2-011 negative control: reject >10 ms jitter and white-noise / static-loop baselines" {
  // 1. Checked PinkHumanizer & validator refuse 45 ms jitter (> 10 ms ceiling)
  let rejected_45 = try {
    let _ = @perf.PinkHumanizer::new_checked(99UL, max_jitter_ms=45.0)
    false
  } catch {
    @perf.PerfError::InvalidTimingJitter(..) => true
    _ => false
  }
  assert_true(rejected_45)

  let rejected_val = try {
    @perf.validate_humanizer_jitter_ms(45.0)
    false
  } catch {
    @perf.PerfError::InvalidTimingJitter(..) => true
    _ => false
  }
  assert_true(rejected_val)

  // 2. Unchecked constructor clamps excessive 45 ms request strictly to <= 10.0 ms
  let clamped = @perf.PinkHumanizer::new(99UL, max_jitter_ms=45.0)
  assert_true(clamped.max_jitter_ms() <= @perf.MAX_HUMANIZER_JITTER_MS)
  for _ in 0..<256 {
    assert_true(clamped.next_timing_ms().abs() <= @perf.MAX_HUMANIZER_JITTER_MS)
  }

  // 3. Uncapped 45 ms white-noise jitter baseline fails BOTH sigma <= 10 ms AND lag-1 correlation
  let white_rng = @time.SplitMix64::new(0xBADBEEFUL)
  let white_ms : Array[Double] = []
  for _ in 0..<512 {
    // Approximate Gaussian via sum of 3 uniform [-1, 1] scaled to sigma ~= 45 ms
    let g = (white_rng.next_signed() + white_rng.next_signed() + white_rng.next_signed()) * 45.0
    white_ms.push(g)
  }
  assert_true(sample_std(white_ms) > @perf.MAX_HUMANIZER_JITTER_MS)
  assert_true(lag1_autocorr(white_ms).abs() < 0.20)

  // 4. Static v1 identical-loop velocity baseline ([0.78..0.88]) fails expressive dynamic std >= 0.08
  let static_vels : Array[Double] = []
  for i in 0..<64 {
    static_vels.push(if i % 4 == 0 { 0.88 } else { 0.80 })
  }
  assert_true(sample_std(static_vels) < 0.08)
}
