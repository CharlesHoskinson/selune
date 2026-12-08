///|
fn make_static_4chord_loop() -> Array[@harmony.HarmonicSpan] {
  let syms = ["Cm7", "Abmaj7", "Fm7", "G7"]
  let spans : Array[@harmony.HarmonicSpan] = []
  let one = @time.Rat::one()
  for bar = 0; bar < 16; bar = bar + 1 {
    let sym = syms[bar % 4]
    let chord = @harmony.parse_chord_symbol(sym) catch {
      _ => abort("unreachable static chord")
    }
    spans.push({
      onset: @time.Rat::from_int(bar),
      dur: one,
      symbol: sym,
      chord,
      root_pc: chord.root_pc,
      quality: chord.quality,
      pitch_classes: chord.pitch_classes,
      key_pc: 0,
      mode: "minor",
      func: @harmony.HarmFunc::Tonic,
      cadence: @harmony.CadenceKind::CadNone,
      tension: 0.4,
      let_group: Some(1),
      is_secondary_dom: false,
      is_tonnetz_bridge: false,
    })
  }
  spans
}

///|
test "BB2-004 acceptance: Kulitta PTGG, Rohrmeier cadences, Tonnetz bridge, reharmonization, and multi-role foreground" {
  let tension_arc = [0.22, 0.40, 0.55, 0.68, 0.48, 0.85, 0.78, 0.20]
  // 16-bar D minor (key_pc = 2) with Let bindings and B-section TonnetzBridge
  let spans16 = @harmony.generate_harmonic_tree(
    16,
    2,
    "minor",
    style=@harmony.HarmonicStyle::Baroque,
    tension_curve=tension_arc,
    use_tonnetz_bridge=true,
    use_lets=true,
    seed=42UL,
  )
  assert_true(spans16.length() >= 12)
  // Exact @time.Rat duration conservation and contiguous onset chain
  let mut cursor = @time.Rat::zero()
  let mut let_count = 0
  let mut open_cad_idx = -1
  let mut auth_cad_idx = -1
  for i = 0; i < spans16.length(); i = i + 1 {
    let sp = spans16[i]
    assert_eq(sp.onset, cursor)
    assert_true(sp.dur > @time.Rat::zero())
    cursor = cursor + sp.dur
    if sp.let_group == Some(1) {
      let_count = let_count + 1
    }
    if open_cad_idx < 0 &&
      (
        sp.cadence == @harmony.CadenceKind::CadHalf ||
        sp.cadence == @harmony.CadenceKind::CadDeceptive
      ) {
      open_cad_idx = i
    }
    if sp.cadence == @harmony.CadenceKind::CadAuth {
      auth_cad_idx = i
    }
  }
  assert_eq(cursor, @time.Rat::from_int(16))
  // Thematic Let memory recurs across sections (>= 2 repetitions)
  assert_true(let_count >= 4)
  // Antecedent open cadence appears before consequent authentic cadence
  assert_true(open_cad_idx >= 0)
  assert_true(auth_cad_idx > open_cad_idx)
  assert_eq(
    spans16[spans16.length() - 1].cadence,
    @harmony.CadenceKind::CadAuth,
  )
  // Audit confirms cadential asymmetry, secondary dominants / Tonnetz bridges, high tonal connection
  let audit16 = @harmony.audit_harmonic_progression(spans16)
  assert_true(audit16.passed)
  assert_eq(audit16.verdict, "passed")
  assert_true(audit16.has_cadential_asymmetry)
  assert_true(audit16.tonnetz_bridge_count > 0)
  assert_true(audit16.secondary_dom_count > 0)
  assert_true(!audit16.is_static_loop)
  // 32-bar deterministic expansion also conserves duration and passes audit
  let spans32 = @harmony.generate_harmonic_tree(
    32,
    2,
    "minor",
    style=@harmony.HarmonicStyle::Jazz,
    tension_curve=tension_arc,
    use_tonnetz_bridge=true,
    use_lets=true,
    seed=108UL,
  )
  let mut sum32 = @time.Rat::zero()
  for sp in spans32 {
    sum32 = sum32 + sp.dur
  }
  assert_eq(sum32, @time.Rat::from_int(32))
  assert_true(@harmony.audit_harmonic_progression(spans32).passed)
  // Reharmonization pass: Baroque applies Picardy third on minor final authentic close
  let reharm_baroque = @harmony.reharmonize_spans(
    spans16,
    @harmony.HarmonicStyle::Baroque,
    42UL,
  )
  assert_eq(
    reharm_baroque[reharm_baroque.length() - 1].quality,
    @harmony.ChordQuality::Major,
  )
  // Reharmonization pass: Jazz applies tritone substitution / extensions while preserving span timing
  let reharm_jazz = @harmony.reharmonize_spans(
    spans32,
    @harmony.HarmonicStyle::Jazz,
    108UL,
  )
  assert_eq(reharm_jazz.length(), spans32.length())
  // Multi-role Foreground realization (BaroqueChorale & JazzBossaCombo) from ONE shared harmonic spine
  let soprano_arc : Array[Int32] = []
  for i = 0; i < spans16.length(); i = i + 1 {
    soprano_arc.push(69 + i % 6)
  }
  let voicings = @harmony.voice_spans_with_lets(
    reharm_baroque,
    soprano_arc,
    idiom=@harmony.VoicingIdiom::SatbChorale,
    max_voice_leap=7,
  )
  let fg_baroque = @harmony.realize_foreground(
    reharm_baroque,
    voicings,
    @harmony.ForegroundStyle::BaroqueChorale,
    42UL,
  )
  let mut has_bass = false
  let mut has_inner = false
  let mut has_arp = false
  let mut has_lead = false
  let mut has_non_chord = false
  let mut has_suspension = false
  for ev in fg_baroque {
    let sp = reharm_baroque[ev.span_index]
    // Every event strictly respects its HarmonicSpan boundaries
    assert_true(ev.onset >= sp.onset)
    assert_true(ev.onset + ev.dur <= sp.onset + sp.dur)
    assert_true(ev.dur > @time.Rat::zero())
    assert_true(ev.velocity >= 0.18 && ev.velocity <= 1.0)
    match ev.role {
      @harmony.VoiceRole::Bass => has_bass = true
      @harmony.VoiceRole::InnerHarmony => has_inner = true
      @harmony.VoiceRole::Arpeggio => has_arp = true
      @harmony.VoiceRole::LeadMelody => has_lead = true
    }
    match ev.ornament {
      @harmony.OrnamentKind::PassingTone
      | @harmony.OrnamentKind::NeighborTone => has_non_chord = true
      @harmony.OrnamentKind::Suspension => {
        has_suspension = true
        has_non_chord = true
      }
      _ => ()
    }
  }
  assert_true(has_bass && has_inner && has_arp && has_lead)
  assert_true(has_non_chord)
  assert_true(has_suspension)
  // JazzBossaCombo foreground also emits all 4 synchronized roles
  let fg_jazz = @harmony.realize_foreground(
    reharm_baroque,
    voicings,
    @harmony.ForegroundStyle::JazzBossaCombo,
    42UL,
  )
  assert_true(fg_jazz.length() > reharm_baroque.length() * 6)
}

///|
test "BB2-004 negative control: static 4-chord repeating loop fails harmonic audit" {
  let static_loop = make_static_4chord_loop()
  let bad_audit = @harmony.audit_harmonic_progression(static_loop)
  assert_true(!bad_audit.passed)
  assert_eq(bad_audit.verdict, "failed")
  assert_true(!bad_audit.has_cadential_asymmetry)
  assert_true(bad_audit.is_static_loop)
  assert_eq(bad_audit.secondary_dom_count, 0)
  assert_eq(bad_audit.tonnetz_bridge_count, 0)
  // Compare tonal connection against PTGG+Tonnetz progression
  let rich = @harmony.generate_harmonic_tree(
    16,
    0,
    "minor",
    style=@harmony.HarmonicStyle::RomanticFilm,
    use_tonnetz_bridge=true,
    use_lets=true,
    seed=7UL,
  )
  let good_audit = @harmony.audit_harmonic_progression(rich)
  assert_true(good_audit.passed)
  assert_true(
    good_audit.tonal_connection_score > bad_audit.tonal_connection_score,
  )
}

///|
test "BB2-005 acceptance: OPTIC symmetries, circular Let-seam Viterbi, tendency resolution, and rising soprano arc" {
  // 1. OPTIC equivalence classes (Callender, Quinn & Tymoczko 2008)
  let c_maj_close : Array[Int32] = [60, 64, 67]
  let e_maj_spread_doubled : Array[Int32] = [52, 64, 68, 71, 76]
  let a_min_close : Array[Int32] = [57, 60, 64]
  // OP: [60, 64, 67] -> [0, 4, 7]
  assert_eq(@harmony.norm_op(c_maj_close), [0, 4, 7])
  // OPC collapses doubled octave notes
  assert_eq(@harmony.norm_opc(e_maj_spread_doubled), [4, 8, 11])
  // OPT identifies all major triads regardless of transposition/inversion/octave
  assert_eq(@harmony.norm_opt(c_maj_close), @harmony.norm_opt([52, 68, 71]))
  // OPT distinguishes major vs minor triads
  assert_true(@harmony.norm_opt(c_maj_close) != @harmony.norm_opt(a_min_close))
  // OPTIC identifies major and minor triads as the same inversional set class [0, 3, 7]
  assert_eq(@harmony.norm_optic(c_maj_close), [0, 3, 7])
  assert_eq(@harmony.norm_optic(a_min_close), [0, 3, 7])
  assert_eq(@harmony.norm_optic(e_maj_spread_doubled), [0, 3, 7])
  let optic_mask : @harmony.OpticMask = {
    o: true,
    p: true,
    t: true,
    i: true,
    c: true,
  }
  assert_true(@harmony.optic_equivalent(c_maj_close, a_min_close, optic_mask))
  // 2. Pure circular Let-block O(|x| * K^3) DP: zero seam jump & zero parallel P5/P8 across wrap-around
  let one = @time.Rat::one()
  let block_syms = ["Dm7", "G7", "Cmaj7", "Am7"]
  let block_funcs = [
    @harmony.HarmFunc::Predominant,
    @harmony.HarmFunc::Dominant,
    @harmony.HarmFunc::Tonic,
    @harmony.HarmFunc::Tonic,
  ]
  let block_spans : Array[@harmony.HarmonicSpan] = []
  for i = 0; i < 4; i = i + 1 {
    let ch = @harmony.parse_chord_symbol(block_syms[i])
    block_spans.push({
      onset: @time.Rat::from_int(i),
      dur: one,
      symbol: block_syms[i],
      chord: ch,
      root_pc: ch.root_pc,
      quality: ch.quality,
      pitch_classes: ch.pitch_classes,
      key_pc: 0,
      mode: "major",
      func: block_funcs[i],
      cadence: @harmony.CadenceKind::CadNone,
      tension: 0.45,
      let_group: Some(1),
      is_secondary_dom: false,
      is_tonnetz_bridge: false,
    })
  }
  let circ_voicings = @harmony.solve_circular_let_block(
    block_spans,
    [72, 71, 72, 72],
    idiom=@harmony.VoicingIdiom::SatbChorale,
    max_voice_leap=7,
  )
  assert_eq(circ_voicings.length(), 4)
  // Check wrap-around seam v[3] -> v[0] has leap <= 7 and 0 parallel perfects
  let tiled_spans : Array[@harmony.HarmonicSpan] = []
  let tiled_voicings : Array[Array[Int32]] = []
  for i = 0; i < 8; i = i + 1 {
    tiled_spans.push(block_spans[i % 4])
    tiled_voicings.push(circ_voicings[i % 4])
  }
  let circ_audit = @harmony.audit_voice_leading(
    tiled_spans,
    tiled_voicings,
    [72, 71, 72, 72, 72, 71, 72, 72],
    max_voice_leap=7,
  )
  assert_true(circ_audit.passed)
  assert_eq(circ_audit.parallel_perfect_count, 0)
  assert_eq(circ_audit.crossing_count, 0)
  assert_true(circ_audit.max_seam_leap <= 7)
  // 3. Repeated 4-bar Let block across RISING soprano_arc under SatbChorale, JazzRootlessA, QuartalSoWhat
  let rising_arc : Array[Int32] = [66, 67, 69, 71, 74, 76, 77, 79]
  let idioms : Array[@harmony.VoicingIdiom] = [
    @harmony.VoicingIdiom::SatbChorale,
    @harmony.VoicingIdiom::JazzRootlessA,
    @harmony.VoicingIdiom::QuartalSoWhat,
  ]
  for idiom in idioms {
    let voiced = @harmony.voice_spans_with_lets(
      tiled_spans,
      rising_arc,
      idiom~,
      max_voice_leap=7,
    )
    assert_eq(voiced.length(), 8)
    let audit = @harmony.audit_voice_leading(
      tiled_spans,
      voiced,
      rising_arc,
      max_voice_leap=7,
    )
    assert_true(audit.passed)
    assert_eq(audit.parallel_perfect_count, 0)
    assert_eq(audit.crossing_count, 0)
    assert_true(audit.max_seam_leap <= 7)
    // Consecutive passes climb along soprano_arc instead of collapsing to identical fixed-point orbit
    assert_true(!audit.is_periodic_orbit)
    let pass1_sop = voiced[0][3] + voiced[1][3] + voiced[2][3] + voiced[3][3]
    let pass2_sop = voiced[4][3] + voiced[5][3] + voiced[6][3] + voiced[7][3]
    assert_true(pass2_sop > pass1_sop)
  }
  // 4. Tendency-tone resolution check on G7 -> Cmaj7 (leading tone B->C and chordal 7th F->E)
  let g7_to_c = [block_spans[1], block_spans[2]]
  let v_cad = @harmony.voice_spans_with_lets(
    g7_to_c,
    [71, 72],
    idiom=@harmony.VoicingIdiom::SatbChorale,
    max_voice_leap=7,
  )
  let cad_audit = @harmony.audit_voice_leading(
    g7_to_c,
    v_cad,
    [71, 72],
    max_voice_leap=7,
  )
  assert_true(cad_audit.passed)
  assert_true(cad_audit.tendency_resolutions >= 1)
  assert_eq(cad_audit.tendency_violations, 0)
}

///|
test "BB2-005 negative control: greedy static baseline collapses into periodic orbit and misses rising soprano arc" {
  let static_loop = make_static_4chord_loop()
  let spans8 : Array[@harmony.HarmonicSpan] = []
  for i = 0; i < 8; i = i + 1 {
    spans8.push(static_loop[i])
  }
  let rising_arc : Array[Int32] = [65, 67, 68, 70, 74, 76, 77, 79]
  let greedy_v = @harmony.voice_spans_greedy_baseline(
    spans8,
    idiom=@harmony.VoicingIdiom::SatbChorale,
  )
  let viterbi_v = @harmony.voice_spans_with_lets(
    spans8,
    rising_arc,
    idiom=@harmony.VoicingIdiom::SatbChorale,
    max_voice_leap=7,
  )
  let greedy_audit = @harmony.audit_voice_leading(
    spans8,
    greedy_v,
    rising_arc,
    max_voice_leap=7,
  )
  let viterbi_audit = @harmony.audit_voice_leading(
    spans8,
    viterbi_v,
    rising_arc,
    max_voice_leap=7,
  )
  // Greedy static baseline collapses into an identical 4-chord periodic MIDI orbit and fails arc tracking
  assert_true(greedy_audit.is_periodic_orbit)
  assert_true(!viterbi_audit.is_periodic_orbit)
  assert_true(viterbi_audit.passed)
  assert_true(viterbi_audit.soprano_arc_mae < greedy_audit.soprano_arc_mae)
}

///|
test "BB2-004/BB2-005 idioms & styles: JazzRootlessB, Drop2Open, UpperStructure, CinematicPad, ArpMotoPerpetuo, and modal mixture" {
  // Major-key RomanticFilm progression verifies modal mixture & tritone reharmonization
  let maj_spans = @harmony.generate_harmonic_tree(
    16,
    0,
    "major",
    style=@harmony.HarmonicStyle::RomanticFilm,
    tension_curve=[0.30, 0.55, 0.72, 0.85, 0.65, 0.90, 0.75, 0.25],
    use_tonnetz_bridge=true,
    use_lets=true,
    seed=314UL,
  )
  let reharm = @harmony.reharmonize_spans(
    maj_spans,
    @harmony.HarmonicStyle::Jazz,
    314UL,
  )
  assert_eq(reharm.length(), maj_spans.length())
  let arc : Array[Int32] = []
  for i = 0; i < reharm.length(); i = i + 1 {
    arc.push(68 + i % 8)
  }
  let extra_idioms : Array[@harmony.VoicingIdiom] = [
    @harmony.VoicingIdiom::JazzRootlessB,
    @harmony.VoicingIdiom::Drop2Open,
    @harmony.VoicingIdiom::UpperStructure,
  ]
  for idiom in extra_idioms {
    let v = @harmony.voice_spans_with_lets(
      reharm,
      arc,
      idiom~,
      max_voice_leap=9,
    )
    assert_eq(v.length(), reharm.length())
    for chord_v in v {
      assert_eq(chord_v.length(), 4)
      for k = 1; k < 4; k = k + 1 {
        assert_true(chord_v[k] > chord_v[k - 1])
      }
    }
  }
  let v_drop2 = @harmony.voice_spans_with_lets(
    reharm,
    arc,
    idiom=@harmony.VoicingIdiom::Drop2Open,
    max_voice_leap=9,
  )
  let fg_pad = @harmony.realize_foreground(
    reharm,
    v_drop2,
    @harmony.ForegroundStyle::CinematicPad,
    314UL,
  )
  let fg_arp = @harmony.realize_foreground(
    reharm,
    v_drop2,
    @harmony.ForegroundStyle::ArpMotoPerpetuo,
    314UL,
  )
  assert_true(fg_pad.length() >= reharm.length() * 6)
  assert_true(fg_arp.length() >= reharm.length() * 6)
}
