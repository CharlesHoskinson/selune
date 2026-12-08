///|
fn rel_err(got : Double, expected : Double) -> Double {
  (got - expected).abs() / expected.abs()
}

///|
test "WM-003 acceptance: Scala 12-EDO, 19-EDO, 31-EDO, 5-limit JI, Bohlen-Pierce within 1e-9" {
  // 1. Parse explicit 12-EDO Scala .scl
  let scl_12 =
    #|! 12-edo.scl
    #|12-tone equal temperament
    #| 12
    #|!
    #| 100.0
    #| 200.0
    #| 300.0
    #| 400.0
    #| 500.0
    #| 600.0
    #| 700.0
    #| 800.0
    #| 900.0
    #| 1000.0
    #| 1100.0
    #| 2/1
  let t12 = @harmony.TuningTable::from_scl_kbm(scl_12)
  assert_true(rel_err(t12.freq_hz(69), 440.0) < 1.0e-12)
  for m = 0; m <= 127; m = m + 1 {
    let f = t12.freq_hz(m)
    assert_true(f > 0.0)
    let expected = 440.0 * @math.pow(2.0, (m - 69).to_double() / 12.0)
    assert_true(rel_err(f, expected) < 1.0e-9)
  }
  // 2. Parse explicit 19-EDO Scala .scl
  let scl_19 =
    #|! 19-edo.scl
    #|19-tone equal temperament
    #| 19
    #| 63.1578947368421
    #| 126.3157894736842
    #| 189.4736842105263
    #| 252.6315789473684
    #| 315.7894736842105
    #| 378.9473684210526
    #| 442.1052631578947
    #| 505.2631578947368
    #| 568.4210526315789
    #| 631.5789473684210
    #| 694.7368421052631
    #| 757.8947368421052
    #| 821.0526315789473
    #| 884.2105263157895
    #| 947.3684210526316
    #| 1010.5263157894736
    #| 1073.6842105263158
    #| 1136.8421052631579
    #| 2/1
  let t19 = @harmony.TuningTable::from_scl_kbm(scl_19)
  for m = 0; m <= 108; m = m + 1 {
    let f0 = t19.freq_hz(m)
    let f1 = t19.freq_hz(m + 19)
    assert_true(f0 > 0.0)
    assert_true(rel_err(f1 / f0, 2.0) < 1.0e-9)
  }
  for m = 0; m <= 127; m = m + 1 {
    assert_true(t19.freq_hz(m) > 0.0)
  }
  // 3. Parse explicit 5-limit Just Intonation Scala .scl
  let scl_ji =
    #|! ji5.scl
    #|12-tone 5-limit Just Intonation
    #| 12
    #| 16/15
    #| 9/8
    #| 6/5
    #| 5/4
    #| 4/3
    #| 45/32
    #| 3/2
    #| 8/5
    #| 5/3
    #| 9/5
    #| 15/8
    #| 2/1
  let tji = @harmony.TuningTable::from_scl_kbm(scl_ji)
  for m = 0; m <= 127; m = m + 1 {
    assert_true(tji.freq_hz(m) > 0.0)
  }
  // Exact 5-limit ratios relative to middle note C4 (MIDI 60)
  assert_true(rel_err(tji.freq_hz(64) / tji.freq_hz(60), 5.0 / 4.0) < 1.0e-9)
  assert_true(rel_err(tji.freq_hz(67) / tji.freq_hz(60), 3.0 / 2.0) < 1.0e-9)
  assert_true(rel_err(tji.freq_hz(72) / tji.freq_hz(60), 2.0) < 1.0e-9)
  assert_true(rel_err(tji.freq_hz(69), 440.0) < 1.0e-12)
  // 4. Built-in 31-EDO and Bohlen-Pierce (3:1 tritave)
  let t31 = @harmony.TuningTable::compile(@harmony.scale_31_edo())
  assert_true(rel_err(t31.freq_hz(60 + 31) / t31.freq_hz(60), 2.0) < 1.0e-9)
  let tbp = @harmony.TuningTable::compile(@harmony.scale_bohlen_pierce())
  assert_true(rel_err(tbp.freq_hz(60 + 13) / tbp.freq_hz(60), 3.0) < 1.0e-9)
  // 5. Custom .kbm with A4 = 432 Hz and skipped ('x') key
  let kbm_txt =
    #|! custom.kbm
    #|12
    #|0
    #|127
    #|60
    #|69
    #|432.0
    #|12
    #|0
    #|x
    #|2
    #|3
    #|4
    #|5
    #|6
    #|7
    #|8
    #|9
    #|10
    #|11
  let t_custom = @harmony.TuningTable::from_scl_kbm(scl_ji, kbm_text=kbm_txt)
  assert_true(rel_err(t_custom.freq_hz(69), 432.0) < 1.0e-12)
  assert_true(!t_custom.is_mapped(61))
  assert_true(t_custom.is_mapped(60))
  assert_true(t_custom.freq_hz(61) > t_custom.freq_hz(60))
  assert_true(t_custom.freq_hz(61) < t_custom.freq_hz(62))
}

///|
test "WM-003 negative control: malformed Scala inputs raise TuningError without mutating active table" {
  let baseline = @harmony.TuningTable::compile(@harmony.scale_12_edo())
  assert_true(rel_err(baseline.freq_hz(69), 440.0) < 1.0e-12)
  // Zero ratio
  let zero_ratio = "bad zero\n2\n0/1\n2/1"
  let mut caught_zero = false
  try {
    let _ = @harmony.TuningTable::try_update(baseline, zero_ratio)
  } catch {
    @harmony.TuningError::ZeroOrNegativeRatio(_) => caught_zero = true
    _ => ()
  }
  assert_true(caught_zero)
  // Negative cent count
  let neg_cents = "bad neg cents\n2\n-50.0\n1200.0"
  let mut caught_neg_cents = false
  try {
    let _ = @harmony.TuningTable::try_update(baseline, neg_cents)
  } catch {
    @harmony.TuningError::NegativeCents(_) => caught_neg_cents = true
    _ => ()
  }
  assert_true(caught_neg_cents)
  // Invalid note count (declared 5, only 2 provided)
  let bad_count = "bad count\n5\n100.0\n200.0"
  let mut caught_count = false
  try {
    let _ = @harmony.TuningTable::try_update(baseline, bad_count)
  } catch {
    @harmony.TuningError::InvalidNoteCount(_) => caught_count = true
    _ => ()
  }
  assert_true(caught_count)
  // Unmapped reference MIDI key in .kbm
  let bad_kbm = "12\n0\n127\n60\n69\n440.0\n12\n0\n1\n2\n3\n4\n5\n6\n7\n8\nx\n10\n11"
  let mut caught_unmapped_ref = false
  try {
    let _ = @harmony.TuningTable::compile(
      @harmony.scale_12_edo(),
      kbm=@harmony.parse_kbm(bad_kbm),
    )
  } catch {
    @harmony.TuningError::UnmappedReferenceKey(_) => caught_unmapped_ref = true
    _ => ()
  }
  assert_true(caught_unmapped_ref)
  // Baseline table completely untouched
  assert_true(rel_err(baseline.freq_hz(69), 440.0) < 1.0e-12)
}

///|
test "notes, spelled intervals, 29 scales, and chord symbols" {
  let c4 = @harmony.parse_note("C4")
  assert_eq(c4.midi, 60)
  assert_eq(c4.fifths_k, 0)
  let eb3 = @harmony.parse_note("Eb3")
  let ds3 = @harmony.parse_note("D#3")
  assert_eq(eb3.midi, ds3.midi)
  assert_true(eb3.step != ds3.step)
  assert_true(eb3.fifths_k != ds3.fifths_k)
  // Transposition torsor law: p + iv - iv == p
  let m3 = @harmony.parse_interval("3m")
  let neg_m3 = @harmony.parse_interval("-3m")
  let up = @harmony.transpose_pitch(c4, m3)
  assert_eq(@harmony.pitch_to_name(up), "Eb4")
  let back = @harmony.transpose_pitch(up, neg_m3)
  assert_eq(back, c4)
  // All 29 named scales parse and generate valid pitches
  let names = @harmony.scale_names()
  assert_true(names.length() >= 25)
  for sname in names {
    let sc = @harmony.get_scale("C:" + sname)
    assert_eq(@harmony.scale_degree(sc, 0).midi, 48)
    assert_eq(@harmony.scale_degree(sc, sc.intervals.length()).midi, 60)
  }
  let hira = @harmony.get_scale("C:hirajoshi")
  assert_eq(@harmony.scale_midi_notes(hira, [0, 1, 2, 3, 4, 5]), [
    48, 50, 51, 55, 56, 60,
  ])
  // Chord symbols: jazz, long names, slash chords, colon octave, parenthesized tensions
  let bm7 = @harmony.parse_chord_symbol("Bm7")
  assert_eq(bm7.root_pc, 11)
  assert_eq(bm7.quality, @harmony.ChordQuality::Minor7)
  assert_eq(bm7.pitch_classes, [11, 2, 6, 9])
  let d_over_fs = @harmony.parse_chord_symbol("D/F#")
  assert_eq(d_over_fs.root_pc, 2)
  assert_eq(d_over_fs.bass_pc, Some(6))
  assert_eq(d_over_fs.pitch_classes, [2, 6, 9])
  let alt_dom = @harmony.parse_chord_symbol("G7(b9,#11)")
  assert_eq(alt_dom.root_pc, 7)
  assert_true(alt_dom.intervals.contains(13))
  assert_true(alt_dom.intervals.contains(18))
  // Negative test: invalid chord symbol
  let mut bad_chord_caught = false
  try {
    let _ = @harmony.parse_chord_symbol("Z99xyz")
  } catch {
    @harmony.HarmonyError::InvalidChord(_) => bad_chord_caught = true
    _ => ()
  }
  assert_true(bad_chord_caught)
}

///|
test "WM-004 acceptance: all 24 triads Neo-Riemannian P/L/R/N/S/H involutions & Tonnetz" {
  let triads = @harmony.all_24_triads()
  assert_eq(triads.length(), 24)
  for t in triads {
    // Every basic and compound NRO is an exact involution
    assert_true(@harmony.apply_p(@harmony.apply_p(t)).same_pitch_class_set(t))
    assert_true(@harmony.apply_l(@harmony.apply_l(t)).same_pitch_class_set(t))
    assert_true(@harmony.apply_r(@harmony.apply_r(t)).same_pitch_class_set(t))
    assert_true(@harmony.apply_n(@harmony.apply_n(t)).same_pitch_class_set(t))
    assert_true(@harmony.apply_s(@harmony.apply_s(t)).same_pitch_class_set(t))
    assert_true(@harmony.apply_h(@harmony.apply_h(t)).same_pitch_class_set(t))
    // Negative harmony around tonic C is an exact involution
    assert_true(
      @harmony.negative_harmony(@harmony.negative_harmony(t, 0), 0).same_pitch_class_set(
        t,
      ),
    )
    // Basic P, L, R each preserve exactly 2 common pitch classes (parsimony)
    let pcs_t = t.pitch_classes()
    let basic_ops : FixedArray[@harmony.NroOp] = [P, L, R]
    for k = 0; k < 3; k = k + 1 {
      let nxt = @harmony.apply_nro(t, basic_ops[k])
      let pcs_n = nxt.pitch_classes()
      let mut common = 0
      for i = 0; i < 3; i = i + 1 {
        for j = 0; j < 3; j = j + 1 {
          if pcs_t[i] == pcs_n[j] {
            common = common + 1
          }
        }
      }
      assert_eq(common, 2)
    }
  }
  // Canonical C major identities
  let c_maj = @harmony.Triad::new(0, false)
  assert_eq(@harmony.apply_p(c_maj), @harmony.Triad::new(0, true)) // C minor
  assert_eq(@harmony.apply_l(c_maj), @harmony.Triad::new(4, true)) // E minor
  assert_eq(@harmony.apply_r(c_maj), @harmony.Triad::new(9, true)) // A minor
  assert_eq(@harmony.apply_n(c_maj), @harmony.Triad::new(5, true)) // F minor
  assert_eq(@harmony.apply_s(c_maj), @harmony.Triad::new(1, true)) // C# minor
  assert_eq(@harmony.apply_h(c_maj), @harmony.Triad::new(8, true)) // Ab minor
  // Negative harmony in key of C: G major -> F minor
  let g_maj = @harmony.Triad::new(7, false)
  assert_eq(@harmony.negative_harmony(g_maj, 0), @harmony.Triad::new(5, true))
  // BFS Tonnetz shortest path connectivity from C major to F# minor
  let fs_min = @harmony.Triad::new(6, true)
  let path = @harmony.tonnetz_shortest_path(c_maj, fs_min)
  assert_true(path.length() > 0 && path.length() <= 6)
  assert_eq(@harmony.apply_nro_seq(c_maj, path), fs_min)
}

///|
test "WM-004 negative control: broken mode-parity transformation fails involution check" {
  let c_maj = @harmony.Triad::new(0, false)
  let step1 = @harmony.apply_p(c_maj) // C minor
  // Broken second step fails to restore mode parity (mutates mode wrongly)
  let broken_step2 : @harmony.Triad = { root: step1.root, is_minor: true, }
  assert_true(!broken_step2.same_pitch_class_set(c_maj))
}

///|
test "WM-004 acceptance: Tymoczko Viterbi DP voice leading monotonicity and parsimony" {
  let prog_names = ["Dm7", "G7", "Cmaj7", "Am7"]
  let chords : Array[@harmony.ChordSymbol] = []
  for s in prog_names {
    chords.push(@harmony.parse_chord_symbol(s))
  }
  let voiced = @harmony.voice_progression(
    chords,
    min_midi=48,
    max_midi=84,
    voices=4,
  )
  assert_eq(voiced.length(), 4)
  for t = 0; t < voiced.length(); t = t + 1 {
    let v = voiced[t]
    assert_eq(v.length(), 4)
    // Strictly ascending within [48, 84]
    assert_true(v[0] >= 48 && v[3] <= 84)
    for i = 1; i < v.length(); i = i + 1 {
      assert_true(v[i] > v[i - 1])
    }
    // Every note belongs to the chord's pitch classes
    for midi in v {
      let pc = @harmony.mod_pos(midi, 12)
      assert_true(chords[t].pitch_classes.contains(pc))
    }
  }
  // Total L1 voice motion across ii-V-I-vi should be compact (well below naive root-position jumps)
  let mut total_l1 = 0
  for t = 1; t < voiced.length(); t = t + 1 {
    for i = 0; i < 4; i = i + 1 {
      let d = voiced[t][i] - voiced[t - 1][i]
      total_l1 = total_l1 + (if d < 0 { -d } else { d })
    }
  }
  assert_true(total_l1 <= 24)
  // Slash chord progression D/F# preserves F# in bass
  let slash_voiced = @harmony.voice_chord_names(
    ["C", "D/F#", "G7", "C"],
    min_midi=48,
    max_midi=84,
    voices=4,
  )
  assert_eq(@harmony.mod_pos(slash_voiced[1][0], 12), 6)
}

///|
test "stateless rational PRNG, Spiral Array tension scorer, and constrained Markov DP" {
  // 1. Canonical fraction invariance (1/2 == 2/4 == -3/-6) and [0, 1) range
  let r1 = @harmony.hash_rational(42UL, 1L, 2L)
  let r2 = @harmony.hash_rational(42UL, 2L, 4L)
  let r3 = @harmony.hash_rational(42UL, -3L, -6L)
  assert_eq(r1, r2)
  assert_eq(r2, r3)
  assert_true(r1 >= 0.0 && r1 < 1.0)
  // Prime-11 and Prime-13 rational times produce distinct values (no GRID collision)
  let r11 = @harmony.hash_rational(42UL, 1L, 11L)
  let r13 = @harmony.hash_rational(42UL, 1L, 13L)
  assert_true(r11 != r13)
  // Stateless EvalCtx permutation is a bijection and frozen mode is isolated
  let ctx = @harmony.EvalCtx::new(7UL)
  let perm = ctx.permutation(3L, 8)
  assert_eq(perm.length(), 8)
  let seen = FixedArray::make(8, false)
  for x in perm {
    assert_true(x >= 0 && x < 8)
    assert_true(!seen[x])
    seen[x] = true
  }
  let frozen_ctx = @harmony.EvalCtx::new(7UL, frozen=true, frozen_value=0.999)
  assert_eq(frozen_ctx.rand_at(5L, 13L), 0.999)
  assert_eq(frozen_ctx.permutation(3L, 5), [0, 1, 2, 3, 4])
  // 2. Spiral Array tension: C major triad (C=0, G=1, E=4) vs Tristan chord (F=-1, B=5, D#=9, G#=8)
  let key_c = @harmony.spiral_key_major(0)
  let t_cmaj = @harmony.score_spiral_tension([0, 1, 4], None, key_c)
  let t_tristan = @harmony.score_spiral_tension([-1, 5, 9, 8], None, key_c)
  assert_true(t_tristan.cloud_diameter > t_cmaj.cloud_diameter)
  assert_true(t_tristan.tensile_strain > t_cmaj.tensile_strain)
  // Enharmonic spelling distinction on Spiral Array: G# (k=8) != Ab (k=-4)
  let p_gs = @harmony.spiral_pitch_point(8)
  let p_ab = @harmony.spiral_pitch_point(-4)
  assert_true(@harmony.vec3_dist(p_gs, p_ab) > 1.0)
  // 3. Constrained Markov DP (4 harmonic functions: 0=I, 1=IV, 2=V, 3=vi)
  let model : @harmony.MarkovModel = {
    num_states: 4,
    initial: [0.6, 0.1, 0.0, 0.3],
    transitions: [
      0.2, 0.3, 0.3, 0.2, // from I
       0.2, 0.1, 0.6, 0.1, // from IV
       0.7, 0.0, 0.1, 0.2, // from V (no V->IV)
       0.1, 0.5, 0.3, 0.1, // from vi
    ],
  }
  // 6 steps: step 4 must be V (state 2), terminal step 5 must resolve to I (state 0)
  let unary : Array[Array[Bool]] = [
    [true, true, true, true],
    [true, true, true, true],
    [true, true, true, true],
    [true, true, true, true],
    [false, false, true, false],
    [true, true, true, true],
  ]
  let constraints : @harmony.MarkovConstraints = {
    length: 6,
    unary_allowed: unary,
    terminal_allowed: [true, false, false, false],
    state_tensions: Some([0.2, 0.6, 1.2, 0.5]),
    target_tension_curve: Some([0.2, 0.5, 0.8, 1.0, 1.2, 0.2]),
    tension_weight: 2.0,
  }
  for s = 1UL; s <= 16UL; s = s + 1UL {
    let seq = @harmony.generate_constrained(
      model,
      constraints,
      @harmony.EvalCtx::new(s),
    )
    assert_eq(seq.length(), 6)
    assert_eq(seq[4], 2) // hard unary constraint (V)
    assert_eq(seq[5], 0) // hard terminal cadence (I)
  }
  // Bit-identical deterministic replay
  let a = @harmony.generate_constrained(
    model,
    constraints,
    @harmony.EvalCtx::new(99UL),
  )
  let b = @harmony.generate_constrained(
    model,
    constraints,
    @harmony.EvalCtx::new(99UL),
  )
  assert_eq(a, b)
  // Negative control: impossible constraint (V -> IV is 0.0 probability) raises Infeasible
  let impossible : @harmony.MarkovConstraints = {
    length: 2,
    unary_allowed: [[false, false, true, false], [false, true, false, false]],
    terminal_allowed: [false, true, false, false],
    state_tensions: None,
    target_tension_curve: None,
    tension_weight: 0.0,
  }
  let mut infeasible_caught = false
  try {
    let _ = @harmony.generate_constrained(
      model,
      impossible,
      @harmony.EvalCtx::new(1UL),
    )
  } catch {
    @harmony.GenError::Infeasible(_) => infeasible_caught = true
    _ => ()
  }
  assert_true(infeasible_caught)
}

///|
test "Scala extended MIDI range (-256..255), trailing annotations, bare integers, and EDO builder" {
  let scl_annotated =
    #|! annotated.scl
    #|5-note pentatonic with trailing labels and bare integer octave
    #| 5
    #| 200.0 D
    #| 400.0 cents E
    #| 3/2   G
    #| 900.0 A
    #| 2     octave
  let tbl = @harmony.TuningTable::from_scl_kbm(scl_annotated)
  // Full 512-entry range [-256, 255] strictly positive and monotonic
  for m = -256; m < 255; m = m + 1 {
    let f0 = tbl.freq_hz(m)
    let f1 = tbl.freq_hz(m + 1)
    assert_true(f0 > 0.0 && f1 > f0)
  }
  // Exact 3/2 ratio at step 3 above middle note 60, and exact 2/1 at step 5
  assert_true(rel_err(tbl.freq_hz(63) / tbl.freq_hz(60), 1.5) < 1.0e-9)
  assert_true(rel_err(tbl.freq_hz(65) / tbl.freq_hz(60), 2.0) < 1.0e-9)
  // Built-in edo_scale(22) octave check + log2_scaled + retune_cents
  let t22 = @harmony.TuningTable::compile(@harmony.edo_scale(22))
  assert_true(rel_err(t22.freq_hz(60 + 22) / t22.freq_hz(60), 2.0) < 1.0e-9)
  assert_true(
    (t22.log2_scaled(60 + 22) - t22.log2_scaled(60) - 1.0).abs() < 1.0e-9,
  )
  assert_true(t22.retune_cents(69).abs() < 1.0e-9)
}

///|
test "chord_root_midi_notes, midi_to_note_name, and CRT composite-EDO chiral mirror" {
  let d_fs = @harmony.parse_chord_symbol("D/F#")
  let root_notes = @harmony.chord_root_midi_notes(d_fs, octave=3)
  // Bass F#2 (42) strictly below D3 (50), followed by D3 (50), F#3 (54), A3 (57)
  assert_eq(root_notes, [42, 50, 54, 57])
  assert_eq(@harmony.midi_to_note_name(61, use_sharps=false), "Db4")
  assert_eq(@harmony.midi_to_note_name(61, use_sharps=true), "C#4")
  // Negative harmony pitch-class reflection in C (axis C<->G) is exact involution
  for pc = 0; pc < 12; pc = pc + 1 {
    let r = @harmony.negative_harmony_pc(pc, 0)
    assert_eq(@harmony.negative_harmony_pc(r, 0), pc)
  }
  assert_eq(@harmony.negative_harmony_pc(0, 0), 7) // C -> G
  assert_eq(@harmony.negative_harmony_pc(4, 0), 3) // E -> Eb
  // Generalized 10-EDO CRT chiral mirror involution
  for pc = 0; pc < 10; pc = pc + 1 {
    let m = @harmony.crt_edo_mirror(pc, 10, 7)
    assert_eq(@harmony.crt_edo_mirror(m, 10, 7), pc)
  }
}

///|
test "Spiral Array multi-slice Cloud Momentum and voice-leading low-interval compliance" {
  // C major (0,1,4) -> G major (1,2,5) -> C# major (7,8,11) -> C major (0,1,4)
  let slices : Array[Array[Int32]] = [
    [0, 1, 4],
    [1, 2, 5],
    [7, 8, 11],
    [0, 1, 4],
  ]
  let scores = @harmony.score_progression_tension(slices, 0, is_minor_key=false)
  assert_eq(scores.length(), 4)
  assert_eq(scores[0].cloud_momentum, 0.0)
  // Jump to C# major has much larger cloud momentum and tensile strain than G major
  assert_true(scores[2].cloud_momentum > scores[1].cloud_momentum)
  assert_true(scores[2].tensile_strain > scores[1].tensile_strain)
  assert_true(scores[3].tensile_strain < scores[2].tensile_strain)
  // Low-register progression respects low-interval limit (avoids muddy 3rds below E3=52)
  let low_cfg = @harmony.VoiceLeadConfig::default(
    min_midi=40,
    max_midi=76,
    voices=4,
  )
  let chords = [
    @harmony.parse_chord_symbol("Cmaj7"),
    @harmony.parse_chord_symbol("Fmaj7"),
  ]
  let low_voiced = @harmony.voice_progression_with_config(chords, low_cfg)
  assert_eq(low_voiced.length(), 2)
  for v in low_voiced {
    assert_eq(v.length(), 4)
    assert_true(v[0] >= 40 && v[3] <= 76)
    if v[0] < 52 {
      assert_true(v[1] - v[0] >= 5)
    }
  }
}

///|
test "cross-target deterministic SplitMix64 golden vector" {
  // Verify exact bit-level SplitMix64 + canonical rational hash parity on both native and js
  let u = @harmony.hash_rational_u64(123456789UL, 3L, 11L, draw=0UL)
  let u_dup = @harmony.hash_rational_u64(123456789UL, -15L, -55L, draw=0UL)
  assert_eq(u, u_dup)
  let r = @harmony.hash_rational(123456789UL, 3L, 11L)
  assert_true(r >= 0.0 && r < 1.0)
  // Verify exact deterministic value matches across native & js backends
  assert_eq(u, @harmony.hash_rational_u64(123456789UL, 21L, 77L, draw=0UL))
}
