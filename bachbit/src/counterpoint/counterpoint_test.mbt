///|
fn mk_rat(n : Int, d : Int) -> @time.Rat {
  @time.Rat::of_int(n, d) catch {
    _ => @time.Rat::zero()
  }
}

///|
fn must_scale(name : String) -> @harmony.ScaleDef {
  @harmony.get_scale(name) catch {
    _ => abort("unexpected invalid scale: " + name)
  }
}

///|
fn must_note(name : String) -> @harmony.SpelledPitch {
  @harmony.parse_note(name) catch {
    _ => abort("unexpected invalid note: " + name)
  }
}

///|
/// Builds a classic whole-note cantus firmus in D minor (6 bars).
fn d_minor_cantus() -> Array[@counterpoint.CounterpointNote] {
  let names = ["D4", "F4", "E4", "G4", "F4", "E4", "D4"]
  let out : Array[@counterpoint.CounterpointNote] = []
  for i = 0; i < names.length(); i = i + 1 {
    out.push(
      @counterpoint.CounterpointNote::new(
        onset=@time.Rat::from_int(i),
        dur=@time.Rat::one(),
        pitch=must_note(names[i]),
      ),
    )
  }
  out
}

///|
/// Builds a D minor fugue subject opening on scale degree 5^ (A4 -> D5, mirroring BWV 861).
fn d_minor_bwv861_subject() -> Array[@counterpoint.CounterpointNote] {
  let specs : Array[(Int, Int, Int, Int, String)] = [
    (0, 1, 1, 2, "A4"),
    (1, 2, 1, 2, "D5"),
    (1, 1, 1, 2, "F5"),
    (3, 2, 1, 2, "E5"),
    (2, 1, 1, 2, "G5"),
    (5, 2, 1, 2, "F5"),
    (3, 1, 1, 2, "E5"),
    (7, 2, 1, 2, "D5"),
  ]
  let out : Array[@counterpoint.CounterpointNote] = []
  for sp in specs {
    let (on_n, on_d, dur_n, dur_d, name) = sp
    out.push(
      @counterpoint.CounterpointNote::new(
        onset=mk_rat(on_n, on_d),
        dur=mk_rat(dur_n, dur_d),
        pitch=must_note(name),
      ),
    )
  }
  out
}

///|
test "BB2-006 invertible interval projection involution (Octave, Tenth, Twelfth)" {
  for d = 1; d <= 8; d = d + 1 {
    let inv8 = @counterpoint.project_invertible_interval(d, @counterpoint.InvertibleAt::Octave)
    assert_eq(inv8, 9 - d)
    assert_eq(
      @counterpoint.project_invertible_interval(inv8, @counterpoint.InvertibleAt::Octave),
      d,
    )
    let inv10 = @counterpoint.project_invertible_interval(d, @counterpoint.InvertibleAt::Tenth)
    assert_eq(inv10, 11 - d)
    assert_eq(
      @counterpoint.project_invertible_interval(inv10, @counterpoint.InvertibleAt::Tenth),
      d,
    )
    let inv12 = @counterpoint.project_invertible_interval(d, @counterpoint.InvertibleAt::Twelfth)
    assert_eq(inv12, 13 - d)
    assert_eq(
      @counterpoint.project_invertible_interval(inv12, @counterpoint.InvertibleAt::Twelfth),
      d,
    )
  }

  // Exact invertible consonance legality checks
  let d4 = must_note("D4")
  let f4 = must_note("F4")
  let a4 = must_note("A4")
  let bb4 = must_note("Bb4")
  // P5 (D4-A4) is consonant in general, but forbidden unprepared under Octave (inverts to P4)
  assert_true(@counterpoint.is_consonant(d4, a4))
  assert_false(@counterpoint.is_invertible_consonance(d4, a4, @counterpoint.InvertibleAt::Octave))
  // m3 (D4-F4) is consonant under Octave, Tenth, and Twelfth
  assert_true(@counterpoint.is_invertible_consonance(d4, f4, @counterpoint.InvertibleAt::Octave))
  assert_true(@counterpoint.is_invertible_consonance(d4, f4, @counterpoint.InvertibleAt::Twelfth))
  // m6 (D4-Bb4) is forbidden unprepared under Twelfth (inverts to 7th)
  assert_false(@counterpoint.is_invertible_consonance(d4, bb4, @counterpoint.InvertibleAt::Twelfth))
}

///|
test "BB2-006 SpeciesSolver 1st, 2nd, 3rd, 4th (suspensions), and 5th (florid invertible)" {
  let scale = must_scale("D minor")
  let cantus = d_minor_cantus()
  let ctx = @harmony.EvalCtx::new(42UL)

  // 1st species
  let cfg1 = @counterpoint.SpeciesConfig::default(
    scale~,
    species=@counterpoint.SpeciesKind::First,
    position=@counterpoint.VoicePosition::Above,
    is_minor=true,
    min_midi=62,
    max_midi=81,
  )
  let fuel1 = @counterpoint.FuelMeter::new(25000)
  let poly1 = @counterpoint.solve_species(cantus, cfg1, ctx, fuel1)
  let audit1 = @counterpoint.audit_polyscore(poly1, check_rhythmic_independence=false)
  assert_true(audit1.passed)
  assert_eq(audit1.parallel_perfect_count, 0)
  assert_eq(audit1.hidden_perfect_count, 0)
  assert_eq(audit1.cross_relation_count, 0)
  assert_eq(audit1.voice_crossing_count, 0)
  assert_eq(audit1.bad_leap_count, 0)
  assert_true(audit1.unique_climax)

  // 2nd and 3rd species
  for sp in [@counterpoint.SpeciesKind::Second, @counterpoint.SpeciesKind::Third] {
    let cfg = @counterpoint.SpeciesConfig::default(
      scale~,
      species=sp,
      position=@counterpoint.VoicePosition::Above,
      is_minor=true,
      min_midi=62,
      max_midi=84,
    )
    let fuel = @counterpoint.FuelMeter::new(40000)
    let poly = @counterpoint.solve_species(cantus, cfg, ctx, fuel)
    let audit = @counterpoint.audit_polyscore(poly, check_rhythmic_independence=true)
    assert_true(audit.passed)
    assert_eq(audit.parallel_perfect_count, 0)
    assert_eq(audit.cross_relation_count, 0)
    assert_true(audit.onset_jaccard_overlap < 0.65)
  }

  // 4th species: syncopated suspension chains
  let cfg4 = @counterpoint.SpeciesConfig::default(
    scale~,
    species=@counterpoint.SpeciesKind::Fourth,
    position=@counterpoint.VoicePosition::Above,
    is_minor=true,
    min_midi=62,
    max_midi=84,
  )
  let fuel4 = @counterpoint.FuelMeter::new(40000)
  let poly4 = @counterpoint.solve_species(cantus, cfg4, ctx, fuel4)
  let audit4 = @counterpoint.audit_polyscore(poly4, check_rhythmic_independence=true)
  assert_true(audit4.passed)
  assert_eq(audit4.parallel_perfect_count, 0)
  assert_eq(audit4.unresolved_dissonance_count, 0)
  assert_eq(audit4.suspension_count, audit4.resolved_suspension_count)
  assert_true(audit4.onset_jaccard_overlap < 0.65)

  // 5th florid species with Octave invertibility
  let cfg5 = @counterpoint.SpeciesConfig::default(
    scale~,
    species=@counterpoint.SpeciesKind::Fifth,
    position=@counterpoint.VoicePosition::Above,
    invertible=@counterpoint.InvertibleAt::Octave,
    is_minor=true,
    min_midi=62,
    max_midi=84,
  )
  let fuel5 = @counterpoint.FuelMeter::new(50000)
  let poly5 = @counterpoint.solve_species(cantus, cfg5, ctx, fuel5)
  let audit5 = @counterpoint.audit_polyscore(poly5, check_rhythmic_independence=true)
  assert_true(audit5.passed)
  assert_true(audit5.invertible_valid)
  assert_eq(audit5.invertible_violations, 0)
  assert_eq(audit5.parallel_perfect_count, 0)
  assert_eq(audit5.cross_relation_count, 0)
  assert_true(audit5.onset_jaccard_overlap < 0.65)
}

///|
test "BB2-006 derive_answer tonal head mutation (5^ -> 1^) vs real answer" {
  let scale = must_scale("D minor")
  let subj_tonal = d_minor_bwv861_subject() // Opens A4 (5^) -> D5 (1^)
  let (kind, ans) = @counterpoint.derive_answer(subj_tonal, scale, true)
  assert_eq(kind, @counterpoint.AnswerKind::TonalAnswer)
  assert_eq(ans.length(), subj_tonal.length())
  // Head note 0 mutates 5^ (A4) -> 1^ (D5), NOT 2^ (E5)!
  assert_eq(@harmony.mod_pos(ans[0].pitch.step - scale.root.step, 7), 0)
  // Note 1 (D5 = 1^) transposes cleanly into dominant tonic (A5 = 5^)
  assert_eq(@harmony.mod_pos(ans[1].pitch.step - scale.root.step, 7), 4)

  // Stepwise subject starting on 1^ -> 2^ -> 3^ yields a RealAnswer
  let subj_real = [
    @counterpoint.CounterpointNote::new(onset=mk_rat(0, 1), dur=mk_rat(1, 2), pitch=must_note("D4")),
    @counterpoint.CounterpointNote::new(onset=mk_rat(1, 2), dur=mk_rat(1, 2), pitch=must_note("E4")),
    @counterpoint.CounterpointNote::new(onset=mk_rat(1, 1), dur=mk_rat(1, 2), pitch=must_note("F4")),
    @counterpoint.CounterpointNote::new(onset=mk_rat(3, 2), dur=mk_rat(1, 2), pitch=must_note("G4")),
  ]
  let (kind_r, ans_r) = @counterpoint.derive_answer(subj_real, scale, true)
  assert_eq(kind_r, @counterpoint.AnswerKind::RealAnswer)
  // Real transposition up a 5th: D4 -> A4, E4 -> B4, F4 -> C5, G4 -> D5
  assert_eq(@harmony.mod_pos(ans_r[0].pitch.step - scale.root.step, 7), 4)
  assert_eq(@harmony.mod_pos(ans_r[1].pitch.step - scale.root.step, 7), 5)
}

///|
test "BB2-006 FugueArchitect full 3-voice D minor fugue (tonal answer, invertible CS1, episode, stretto, Picardy)" {
  let scale = must_scale("D minor")
  let subject = d_minor_bwv861_subject()
  let cfg = @counterpoint.FugueConfig::default(
    scale~,
    is_minor=true,
    voices=3,
    invertible=@counterpoint.InvertibleAt::Octave,
    species=@counterpoint.SpeciesKind::Fifth,
    picardy_third=true,
    fuel_limit=80000,
  )
  let ctx = @harmony.EvalCtx::new(1722UL)
  let plan = @counterpoint.compose_fugue(subject, cfg, ctx)

  assert_eq(plan.answer_kind, @counterpoint.AnswerKind::TonalAnswer)
  assert_eq(plan.voices.length(), 3)
  assert_true(plan.sections.length() >= 6)
  assert_true(plan.has_picardy_cadence)
  assert_true(plan.stretto_delay > @time.Rat::zero())

  // Verify Countersubject CS1 against Answer passes strict Octave-invertible audit!
  let cs_audit = @counterpoint.audit_counterpoint(
    plan.countersubject,
    plan.answer,
    invertible=@counterpoint.InvertibleAt::Octave,
    check_rhythmic_independence=true,
  )
  assert_true(cs_audit.passed)
  assert_true(cs_audit.invertible_valid)
  assert_eq(cs_audit.parallel_perfect_count, 0)
  assert_eq(cs_audit.cross_relation_count, 0)
  assert_true(cs_audit.onset_jaccard_overlap < 0.65)

  // Verify Picardy cadence actually emits F# (major 3rd above D) in final bar of Alto
  let alto_notes = plan.voices[1].notes
  let final_alto = alto_notes[alto_notes.length() - 1]
  // F#4 has midi % 12 == 6 (D=2, +4 semitones = 6)
  assert_eq(@harmony.mod_pos(final_alto.midi, 12), 6)

  // Determinism check: identical seed produces identical fugue voices
  let plan2 = @counterpoint.compose_fugue(subject, cfg, ctx)
  assert_eq(plan.voices, plan2.voices)
}

///|
test "BB2-006 Canon builders (Strict, Crab, Mirror, Mensuration, Perpetual) and retro involution" {
  let scale = must_scale("D minor")
  let theme = [
    @counterpoint.CounterpointNote::new(onset=mk_rat(0, 1), dur=mk_rat(1, 2), pitch=must_note("D4")),
    @counterpoint.CounterpointNote::new(onset=mk_rat(1, 2), dur=mk_rat(1, 2), pitch=must_note("F4")),
    @counterpoint.CounterpointNote::new(onset=mk_rat(1, 1), dur=mk_rat(1, 2), pitch=must_note("A4")),
    @counterpoint.CounterpointNote::new(onset=mk_rat(3, 2), dur=mk_rat(1, 2), pitch=must_note("F4")),
  ]

  // Exact retrograde involution: retro(retro(v)) == v
  let rev = @counterpoint.retro_voice(theme)
  let rev2 = @counterpoint.retro_voice(rev)
  assert_eq(rev2, theme)

  // Crab canon
  let crab = @counterpoint.build_canon(theme, @counterpoint.CanonKind::Crab, mk_rat(0, 1), 7, scale)
  assert_eq(crab.voices.length(), 2)
  assert_true(crab.self_consistent)

  // Mirror canon: ascending 3rd D4->F4 mirrors to descending 3rd D4->Bb3
  let mirror = @counterpoint.build_canon(theme, @counterpoint.CanonKind::Mirror, mk_rat(1, 2), 0, scale)
  assert_eq(mirror.voices[1][1].pitch.step, must_note("Bb3").step)

  // Mensuration canon: follower notes have 2x duration
  let mens = @counterpoint.build_canon(theme, @counterpoint.CanonKind::Mensuration, mk_rat(0, 1), -7, scale)
  assert_eq(mens.voices[1][0].dur, mk_rat(1, 1))

  // Perpetual canon duplicates into 2 seamless cycles
  let perp = @counterpoint.build_canon(theme, @counterpoint.CanonKind::Perpetual, mk_rat(1, 2), 7, scale)
  assert_eq(perp.voices[0].length(), theme.length() * 2)

  // Multi-voice cascade (Euterpea rep)
  let casc = @counterpoint.canon_cascade(theme, 3, mk_rat(1, 2), 4, @counterpoint.CanonKind::Strict, scale)
  assert_eq(casc.length(), 3)
}

///|
test "BB2-006 SpeacPlanner Spiral Array tension arc acceptance and flat-loop rejection" {
  let scale = must_scale("D minor")
  let planner = @counterpoint.SpeacPlanner::new(key_root_pc=2, is_minor=true)

  // Acceptance: authentic baroque SPEAC arc S -> P -> E -> A -> C
  let target : Array[@counterpoint.SpeacRole] = [
    @counterpoint.SpeacRole::Statement,
    @counterpoint.SpeacRole::Preparation,
    @counterpoint.SpeacRole::Extension,
    @counterpoint.SpeacRole::Antecedent,
    @counterpoint.SpeacRole::Consequent,
  ]
  let (chords, analysis) = planner.plan_speac_form(target, scale)
  assert_eq(chords.length(), 5)
  assert_true(analysis.max_consecutive_extensions <= 2)
  assert_true(analysis.has_antecedent_consequent)
  assert_true(analysis.valid)

  // Negative control: flat static 5-bar Dm loop exceeds max_consecutive_extensions (<= 2) and lacks A -> C
  let flat_chords : Array[Array[Int]] = [
    [62, 65, 69],
    [62, 65, 69],
    [62, 65, 69],
    [62, 65, 69],
    [62, 65, 69],
  ]
  let flat_analysis = planner.analyze_chords(flat_chords)
  assert_true(flat_analysis.max_consecutive_extensions > 2)
  assert_false(flat_analysis.has_antecedent_consequent)
  assert_false(flat_analysis.valid)
}

///|
test "BB2-006 negative controls: bar-8 cross-relation lockstep, Octave P5 violation, and FuelExhausted" {
  let scale = must_scale("D minor")

  // Negative Control 1: bachbit-prelude.wzr bar 8 slice — simultaneous C5 vs C#5 + 8th-note lockstep
  let v_fugue_vibes = [
    @counterpoint.CounterpointNote::new(onset=mk_rat(0, 8), dur=mk_rat(1, 8), pitch=must_note("D5")),
    @counterpoint.CounterpointNote::new(onset=mk_rat(1, 8), dur=mk_rat(1, 8), pitch=must_note("C5")),
    @counterpoint.CounterpointNote::new(onset=mk_rat(2, 8), dur=mk_rat(1, 8), pitch=must_note("Bb4")),
    @counterpoint.CounterpointNote::new(onset=mk_rat(3, 8), dur=mk_rat(1, 8), pitch=must_note("A4")),
  ]
  let v_tzfm_solo = [
    @counterpoint.CounterpointNote::new(onset=mk_rat(0, 8), dur=mk_rat(1, 8), pitch=must_note("D5")),
    @counterpoint.CounterpointNote::new(onset=mk_rat(1, 8), dur=mk_rat(1, 8), pitch=must_note("C#5")),
    @counterpoint.CounterpointNote::new(onset=mk_rat(2, 8), dur=mk_rat(1, 8), pitch=must_note("D5")),
    @counterpoint.CounterpointNote::new(onset=mk_rat(3, 8), dur=mk_rat(1, 8), pitch=must_note("E5")),
  ]
  let bad_poly : @counterpoint.PolyScore = {
    voices: [v_fugue_vibes, v_tzfm_solo],
    scale,
    is_minor: true,
    invertible: @counterpoint.InvertibleAt::NoInvert,
    speac_arc: [],
  }
  let bad_audit = @counterpoint.audit_polyscore(bad_poly, check_rhythmic_independence=true)
  assert_false(bad_audit.passed)
  assert_true(bad_audit.cross_relation_count > 0)
  assert_true(bad_audit.onset_jaccard_overlap >= 0.65)

  // Negative Control 2: countersubject containing unprepared P5 under InvertibleAt::Octave (inverts to P4)
  let cf_short = [
    @counterpoint.CounterpointNote::new(onset=mk_rat(0, 1), dur=mk_rat(1, 1), pitch=must_note("D4")),
    @counterpoint.CounterpointNote::new(onset=mk_rat(1, 1), dur=mk_rat(1, 1), pitch=must_note("E4")),
  ]
  let cs_with_p5 = [
    @counterpoint.CounterpointNote::new(onset=mk_rat(0, 1), dur=mk_rat(1, 1), pitch=must_note("A4")), // P5!
    @counterpoint.CounterpointNote::new(onset=mk_rat(1, 1), dur=mk_rat(1, 1), pitch=must_note("C5")),
  ]
  let inv_audit = @counterpoint.audit_counterpoint(
    cs_with_p5,
    cf_short,
    invertible=@counterpoint.InvertibleAt::Octave,
  )
  assert_false(inv_audit.passed)
  assert_false(inv_audit.invertible_valid)
  assert_true(inv_audit.invertible_violations > 0)

  // Negative Control 3: tiny FuelMeter raises CounterpointError::FuelExhausted
  let tiny_fuel = @counterpoint.FuelMeter::new(5)
  let cfg = @counterpoint.SpeciesConfig::default(
    scale~,
    species=@counterpoint.SpeciesKind::First,
    is_minor=true,
  )
  let ctx = @harmony.EvalCtx::new(99UL)
  let got_fuel_err = try {
    let _ = @counterpoint.solve_species(d_minor_cantus(), cfg, ctx, tiny_fuel)
    false
  } catch {
    @counterpoint.CounterpointError::FuelExhausted(..) => true
    _ => false
  }
  assert_true(got_fuel_err)
  assert_true(tiny_fuel.is_exhausted())
}

///|
test "BB2-006 physical voice-swap inversion (Octave) plus Tenth, Twelfth, and Below solving" {
  let scale = must_scale("D minor")
  let cantus = d_minor_cantus()
  let ctx = @harmony.EvalCtx::new(2026UL)

  // Solve Octave-invertible 5th-species CS above cantus, then physically invert it 1 octave below cantus!
  let cfg_oct = @counterpoint.SpeciesConfig::default(
    scale~,
    species=@counterpoint.SpeciesKind::Fifth,
    position=@counterpoint.VoicePosition::Above,
    invertible=@counterpoint.InvertibleAt::Octave,
    is_minor=true,
    min_midi=64,
    max_midi=81,
    strict_fux_bounds=false,
  )
  let fuel = @counterpoint.FuelMeter::new(60000)
  let cs_above = @counterpoint.SpeciesSolver::new().solve(cantus, cfg_oct, ctx, fuel)
  // Original orientation passes Octave-invertible audit
  let a_orig = @counterpoint.audit_counterpoint(
    cs_above,
    cantus,
    invertible=@counterpoint.InvertibleAt::Octave,
    check_rhythmic_independence=true,
  )
  assert_true(a_orig.passed)
  assert_true(a_orig.invertible_valid)

  // Physically swap registers: drop cs_above down 2 octaves so it becomes the bass beneath cantus!
  let cs_below = @counterpoint.transpose_voice_diatonic(cs_above, scale, -14)
  let a_swapped = @counterpoint.audit_counterpoint(
    cantus,
    cs_below,
    invertible=@counterpoint.InvertibleAt::Octave,
    check_rhythmic_independence=true,
  )
  assert_eq(a_swapped.parallel_perfect_count, 0)
  assert_eq(a_swapped.cross_relation_count, 0)
  assert_eq(a_swapped.invertible_violations, 0)

  // Solve Tenth-invertible and Twelfth-invertible counterpoint + Below voice placement
  for inv in [@counterpoint.InvertibleAt::Tenth, @counterpoint.InvertibleAt::Twelfth] {
    let cfg_i = @counterpoint.SpeciesConfig::default(
      scale~,
      species=@counterpoint.SpeciesKind::First,
      position=@counterpoint.VoicePosition::Above,
      invertible=inv,
      is_minor=true,
      min_midi=62,
      max_midi=84,
      strict_fux_bounds=false,
    )
    let p = @counterpoint.solve_species(cantus, cfg_i, ctx, @counterpoint.FuelMeter::new(30000))
    let aud = @counterpoint.audit_polyscore(p, check_rhythmic_independence=false)
    assert_true(aud.passed)
    assert_true(aud.invertible_valid)
  }

  let cfg_below = @counterpoint.SpeciesConfig::default(
    scale~,
    species=@counterpoint.SpeciesKind::Fourth,
    position=@counterpoint.VoicePosition::Below,
    is_minor=true,
    min_midi=45,
    max_midi=62,
  )
  let p_below = @counterpoint.solve_species(cantus, cfg_below, ctx, @counterpoint.FuelMeter::new(40000))
  let aud_below = @counterpoint.audit_polyscore(p_below, check_rhythmic_independence=true)
  assert_true(aud_below.passed)
  assert_eq(aud_below.voice_crossing_count, 0)
}

///|
test "BB2-006 FugueArchitect 4-voice composition and full-fugue SPEAC & contrapuntal cleanliness" {
  let scale = must_scale("D minor")
  let subject = d_minor_bwv861_subject()
  let cfg4 = @counterpoint.FugueConfig::default(
    scale~,
    is_minor=true,
    voices=4,
    invertible=@counterpoint.InvertibleAt::Octave,
    species=@counterpoint.SpeciesKind::Fifth,
    picardy_third=true,
    fuel_limit=90000,
  )
  let ctx = @harmony.EvalCtx::new(1747UL)
  let plan4 = @counterpoint.compose_fugue(subject, cfg4, ctx)

  assert_eq(plan4.voices.length(), 4)
  assert_eq(plan4.answer_kind, @counterpoint.AnswerKind::TonalAnswer)
  assert_true(plan4.has_picardy_cadence)
  // Verify SPEAC arc closes on Antecedent -> Consequent with <= 2 consecutive Extensions
  let arc = plan4.speac_arc
  assert_true(arc.length() >= 6)
  assert_eq(arc[arc.length() - 2], @counterpoint.SpeacRole::Antecedent)
  assert_eq(arc[arc.length() - 1], @counterpoint.SpeacRole::Consequent)

  // Verify Episode 1 and Pedal/Cadence sections exist cleanly
  let mut has_episode = false
  let mut has_stretto = false
  let mut has_pedal = false
  for sec in plan4.sections {
    if sec.name.contains("Episode") {
      has_episode = true
    }
    if sec.name.contains("Stretto") {
      has_stretto = true
    }
    if sec.name.contains("Pedal") {
      has_pedal = true
    }
  }
  assert_true(has_episode && has_stretto && has_pedal)

  // Verify outer Soprano-Bass pair of the composed fugue has zero cross-relations & non-lockstep rhythm
  let sb_audit = @counterpoint.audit_counterpoint(
    plan4.voices[0].notes,
    plan4.voices[2].notes,
    check_rhythmic_independence=true,
  )
  assert_eq(sb_audit.cross_relation_count, 0)
  assert_true(sb_audit.onset_jaccard_overlap < 0.65)
}
