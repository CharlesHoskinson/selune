///|
test "BB2-007 acceptance: NarrativeFormPlanner all 5 templates satisfy phi-climax, breath, Wundt, outro, TempoMap" {
  let templates : Array[(@form.FormTemplate, Int, Double)] = [
    (@form.Sonata, 96, 116.0),
    (@form.Rondo(2), 80, 112.0),
    (@form.ThemeVariations(6), 72, 108.0),
    (@form.Passacaglia(8), 64, 104.0),
    (@form.ThroughComposed(88), 88, 120.0),
  ]
  for ti in 0..<templates.length() {
    let (tmpl, bars, bpm) = templates[ti]
    let plan = @form.NarrativeFormPlanner::plan(
      tmpl,
      bars,
      bpm,
      42UL + ti.to_uint64(),
    )
    assert_eq(plan.total_bars, bars)
    // Golden-ratio climax band [0.55, 0.72]
    assert_true(plan.climax_pos_ratio >= 0.55 && plan.climax_pos_ratio <= 0.72)
    // Total duration >= 120 seconds (2+ minutes!)
    let total_sec = plan.tempo_map.beat_to_sec((bars * 4).to_double())
    assert_true(total_sec >= 120.0)
    // Contiguous full bar coverage + climax breath + outro <= climax - 3 dB
    let mut cursor = 0
    let mut climax_lufs = -60.0
    let mut climax_breath = 0.0
    for i in 0..<plan.nodes.length() {
      let nd = plan.nodes[i]
      assert_eq(nd.start_bar, cursor)
      assert_true(nd.bars > 0)
      cursor = cursor + nd.bars
      if nd.is_climax {
        climax_lufs = nd.target_lufs
        climax_breath = nd.pre_arrival_breath_beats
      }
    }
    assert_eq(cursor, bars)
    assert_true(climax_breath >= 0.5 && climax_breath <= 2.0)
    let last_node = plan.nodes[plan.nodes.length() - 1]
    assert_true(last_node.target_lufs <= climax_lufs - 3.0)
    // Rolling Wundt novelty trace stays inside [0.25, 0.50]
    assert_true(plan.wundt_novelty_trace.length() >= 16)
    for w in 0..<plan.wundt_novelty_trace.length() {
      let nv = plan.wundt_novelty_trace[w]
      assert_true(nv >= 0.25 && nv <= 0.50)
    }
    // TempoMap strictly monotonic & ends with cadential ritardando
    let mid_sec = plan.tempo_map.beat_to_sec((bars * 2).to_double())
    assert_true(mid_sec > 0.0 && mid_sec < total_sec)
    assert_true(plan.tempo_map.bpm_at((bars * 4).to_double() - 0.1) < bpm)
    // Macro AutoCurves monotonic and valid
    assert_eq(plan.macro_curves.length(), 3)
    for c in 0..<plan.macro_curves.length() {
      @score.validate_curve(plan.macro_curves[c], "macro[\{c}]")
    }
  }
}

///|
test "BB2-007 negative controls: verbatim loop trap, zero breath, loud outro, and off-golden climax rejected" {
  // Verbatim 4-bar clone has 0.0 Jaccard novelty (< 0.05)
  assert_eq(@form.compute_jaccard_novelty([0, 4, 7, 11], [0, 4, 7, 11]), 0.0)
  // Structured variation (~38% novelty)
  let varied_nv = @form.compute_jaccard_novelty([0, 2, 4, 7, 9], [0, 2, 4, 5, 11])
  assert_true(varied_nv > 0.25 && varied_nv < 0.70)

  let good = @form.NarrativeFormPlanner::plan(@form.Sonata, 64, 112.0, 7UL)

  // 1. Loop-trap mutant (novelty 0.02 < 0.25) rejected
  let loop_mutant : @form.NarrativePlan = {
    ..good,
    wundt_novelty_trace: [0.02, 0.02, 0.02, 0.02],
  }
  let r_loop : Result[Unit, @form.FormError] = Ok(
    @form.audit_narrative_plan(loop_mutant),
  ) catch {
    e => Err(e)
  }
  assert_true(r_loop is Err(@form.NoveltyOutOfWundtBand(_)))

  // 2. Climax outside golden band [0.55, 0.72] rejected
  let bad_climax : @form.NarrativePlan = { ..good, climax_pos_ratio: 0.20 }
  let r_climax : Result[Unit, @form.FormError] = Ok(
    @form.audit_narrative_plan(bad_climax),
  ) catch {
    e => Err(e)
  }
  assert_true(r_climax is Err(@form.ClimaxOutOfGoldenBand(_)))

  // 3. Zero pre-climax breath rejected
  let no_breath_nodes : Array[@form.ProlongNode] = []
  for i in 0..<good.nodes.length() {
    let nd = good.nodes[i]
    no_breath_nodes.push(
      if nd.is_climax {
        { ..nd, pre_arrival_breath_beats: 0.0 }
      } else {
        nd
      },
    )
  }
  let r_breath : Result[Unit, @form.FormError] = Ok(
    @form.audit_narrative_plan({ ..good, nodes: no_breath_nodes }),
  ) catch {
    e => Err(e)
  }
  assert_true(r_breath is Err(@form.MissingPreClimaxBreath(_)))

  // 4. Outro louder than climax - 3 dB rejected
  let loud_outro_nodes : Array[@form.ProlongNode] = []
  for i in 0..<good.nodes.length() {
    let nd = good.nodes[i]
    loud_outro_nodes.push(
      if i == good.nodes.length() - 1 {
        { ..nd, target_lufs: -9.0 }
      } else {
        nd
      },
    )
  }
  let r_outro : Result[Unit, @form.FormError] = Ok(
    @form.audit_narrative_plan({ ..good, nodes: loud_outro_nodes }),
  ) catch {
    e => Err(e)
  }
  assert_true(r_outro is Err(@form.OutroTooLoud(_)))
}

///|
test "BB2-007 acceptance: Sentence continuation acceleration, Period HC vs PAC contrast, hypermeter & MotivicOps" {
  let c_major = [0, 2, 4, 5, 7, 9, 11]
  let q = @time.Rat::one()
  let bi : Array[@form.MotifNote] = [
    { midi: 60, dur_beats: q, velocity: 0.90, is_rest: false },
    { midi: 64, dur_beats: q, velocity: 0.85, is_rest: false },
    { midi: 67, dur_beats: q, velocity: 0.88, is_rest: false },
    { midi: 65, dur_beats: q, velocity: 0.82, is_rest: false },
  ]

  // Sentence exhibits >= 1.5x continuation rhythmic/fragmentation density
  let sent = @form.MotivicPhraseEngine::compile_sentence(bi, 8, c_major)
  assert_eq(sent.form, @form.Sentence)
  assert_eq(sent.bars, 8)
  assert_true(sent.continuation_density >= sent.presentation_density * 1.5)
  assert_eq(sent.consequent_cadence, @form.PerfectAuth)

  // Period contrasts HalfCadence (antecedent) against PerfectAuth (consequent)
  let per = @form.MotivicPhraseEngine::compile_period(bi, 8, c_major)
  assert_eq(per.form, @form.Period)
  assert_eq(per.antecedent_cadence, @form.HalfCadence)
  assert_eq(per.consequent_cadence, @form.PerfectAuth)
  assert_true(per.antecedent_cadence != per.consequent_cadence)
  // Consequent final note resolves to tonic PC 0
  let final_note = per.notes[per.notes.length() - 1]
  assert_eq(@harmony.mod_pos(final_note.midi, 12), 0)

  // CompoundPeriod bridges cleanly to @music.Music[Int]
  let cper = @form.MotivicPhraseEngine::compile_compound_period(bi, 16, c_major)
  assert_eq(cper.form, @form.CompoundPeriod)
  let m = cper.to_music()
  assert_true(@music.dur(m).to_double() > 0.0)

  // GTTM hypermetric weight ordering: bar 1 > bar 3 > bar 2 > bar 4
  let w1 = @form.hypermetric_weight(0, 0.0)
  let w2 = @form.hypermetric_weight(1, 0.0)
  let w3 = @form.hypermetric_weight(2, 0.0)
  let w4 = @form.hypermetric_weight(3, 0.0)
  assert_true(w1 > w3 && w3 > w2 && w2 > w4)

  // MotivicOps algebraic checks
  let transposed = @form.apply_motivic_op(bi, @form.DiatonicTranspose(2), c_major)
  assert_eq(transposed[0].midi, 64) // C4 + 2 diatonic steps => E4
  let seq = @form.apply_motivic_op(bi, @form.Sequence(1, 3), c_major)
  assert_eq(seq.length(), 12)
  let frag = @form.apply_motivic_op(bi, @form.Fragment(2), c_major)
  assert_eq(frag.length(), 2)
  let retro = @form.apply_motivic_op(bi, @form.Retrograde, c_major)
  assert_eq(retro[0].midi, 65)
  assert_eq(retro[3].midi, 60)
  let inv = @form.apply_motivic_op(bi, @form.Invert(60), c_major)
  assert_eq(inv[0].midi, 60)
  assert_true(inv[1].midi < 60) // E4 (+2 deg) inverts to A3 (-2 deg)
  let exp = @form.apply_motivic_op(bi, @form.IntervalExpand(1), c_major)
  assert_true(exp[1].midi > bi[1].midi)
  let two = @time.Rat::from_int(2)
  let aug = @form.apply_motivic_op(bi, @form.RhythmicScale(two), c_major)
  assert_eq(aug[0].dur_beats, two)
  let liq = @form.apply_motivic_op(bi, @form.Liquidate, c_major)
  assert_eq(liq.length(), 4)
}

///|
test "BB2-008 acceptance: Bark Orchestrator partitioning, textures, handoffs, wedges & ExpressiveMeta" {
  let plan = @form.NarrativeFormPlanner::plan(@form.Sonata, 96, 116.0, 99UL)
  let tracks : Array[(Int, String, @form.VoiceRole)] = [
    (0, "sub_sine", @form.SubBass),
    (1, "upright_bass", @form.Bass),
    (2, "warm_pad", @form.PadSupport),
    (3, "solo_flute", @form.ForegroundLead),
    (4, "counter_viola", @form.CounterMelody),
    (5, "brush_kit", @form.Percussion),
    (6, "celesta_air", @form.Sparkle),
  ]
  let sections = @form.Orchestrator::orchestrate_plan(plan, tracks)
  assert_eq(sections.length(), plan.nodes.length())
  let mut saw_handoff = false
  let mut saw_wedge = false
  let mut saw_climax_tex = false
  let mut saw_morendo = false
  for i in 0..<sections.length() {
    let sec = sections[i]
    @form.Orchestrator::audit_assignments(sec.assignments)
    if sec.handoffs.length() > 0 {
      saw_handoff = true
    }
    match sec.wedge {
      Some(w) => {
        assert_true(w.bass_end_midi < w.bass_start_midi)
        assert_true(w.soprano_end_midi > w.soprano_start_midi)
        saw_wedge = true
      }
      None => ()
    }
    if sec.texture == @form.TuttiClimax {
      saw_climax_tex = true
    }
    if sec.texture == @form.Morendo {
      saw_morendo = true
    }
  }
  assert_true(saw_handoff)
  assert_true(saw_wedge)
  assert_true(saw_climax_tex)
  assert_true(saw_morendo)

  // Verify ExpressiveMeta validates cleanly and preserves SubDry for track 0
  let meta = @form.Orchestrator::build_expressive_meta(plan, sections)
  @score.validate_expressive_meta(meta)
  assert_eq(meta.plane_for_track(0), @score.SubDry)
  assert_eq(meta.plane_for_track(3), @score.Foreground)
  assert_eq(@form.bark_band_hz_range(@form.B0Sub), (20.0, 60.0))
}

///|
test "BB2-008 negative controls: Bark B0Sub collision, pad missing HPF, 5-voice 200..2000 Hz masking rejected" {
  // 1. Two active voices in B0Sub rejected
  let sub_collision : Array[@form.VoiceAssignment] = [
    {
      track_id: 0,
      voice_name: "sub_a",
      role: @form.SubBass,
      band: @form.B0Sub,
      plane: @score.SubDry,
      hpf_hz: 25.0,
      min_midi: 28,
      max_midi: 40,
      active: true,
    },
    {
      track_id: 1,
      voice_name: "sub_b",
      role: @form.SubBass,
      band: @form.B0Sub,
      plane: @score.SubDry,
      hpf_hz: 25.0,
      min_midi: 28,
      max_midi: 40,
      active: true,
    },
  ]
  let r_sub : Result[Unit, @form.OrchestrationError] = Ok(
    @form.Orchestrator::audit_assignments(sub_collision),
  ) catch {
    e => Err(e)
  }
  assert_true(r_sub is Err(@form.SubBandCollision(count=2)))

  // 2. Pad with HPF < 180 Hz rejected
  let muddy_pad : Array[@form.VoiceAssignment] = [
    {
      track_id: 2,
      voice_name: "muddy_pad",
      role: @form.PadSupport,
      band: @form.B2LowMid,
      plane: @score.Background,
      hpf_hz: 60.0,
      min_midi: 48,
      max_midi: 72,
      active: true,
    },
  ]
  let r_pad : Result[Unit, @form.OrchestrationError] = Ok(
    @form.Orchestrator::audit_assignments(muddy_pad),
  ) catch {
    e => Err(e)
  }
  assert_true(r_pad is Err(@form.PadMissingBassClearance(_)))

  // 3. Five full-bandwidth voices piled into 200..2000 Hz (B2LowMid/B3CoreMid) rejected
  let pile : Array[@form.VoiceAssignment] = []
  for i in 0..<5 {
    pile.push({
      track_id: i,
      voice_name: "mud_\{i}",
      role: @form.CounterMelody,
      band: if i % 2 == 0 { @form.B2LowMid } else { @form.B3CoreMid },
      plane: @score.Midground,
      hpf_hz: 220.0,
      min_midi: 55,
      max_midi: 72,
      active: true,
    })
  }
  let r_pile : Result[Unit, @form.OrchestrationError] = Ok(
    @form.Orchestrator::audit_assignments(pile),
  ) catch {
    e => Err(e)
  }
  assert_true(r_pile is Err(@form.CriticalMidOverload(_)))
}

///|
test "BB2-008 acceptance & negative controls: EnoAdaptiveDirector coprime silence, passacaglia evolution & stinger alignment" {
  // Negative control: silence_duty < 0.35 rejected
  let r_crowded : Result[@form.CoprimeVoiceLoop, @form.DirectorError] = Ok(
    @form.CoprimeVoiceLoop::new(
      id="crowded",
      period_beats=17.7,
      silence_duty=0.0,
      pitch_pool=[60, 64, 67],
    ),
  ) catch {
    e => Err(e)
  }
  assert_true(r_crowded is Err(@form.InvalidSilenceDuty(_)))

  // Negative control: AdaptiveGraph::empty() rejected
  let r_empty : Result[Unit, @form.DirectorError] = Ok(
    @form.audit_adaptive_graph(@score.AdaptiveGraph::empty()),
  ) catch {
    e => Err(e)
  }
  assert_true(r_empty is Err(@form.EmptyAdaptiveGraph))

  // Acceptance: default Eno coprime loops (17.7, 19.7, 21.3 beats) generate evolving events with automation
  let loops = @form.default_eno_coprime_loops()
  let d_minor = [2, 4, 5, 7, 9, 10, 0]
  let director = @form.EnoAdaptiveDirector::new(loops, d_minor, 1234UL)
  let evs = director.render_coprime_events(256.0)
  assert_true(evs.length() >= 30)
  assert_true(evs[0].automation.length() == 1)

  // Per-pass Passacaglia evolution: consecutive passes never repeat bit-identically
  let q = @time.Rat::one()
  let theme : Array[@form.MotifNote] = [
    { midi: 62, dur_beats: q, velocity: 0.85, is_rest: false },
    { midi: 65, dur_beats: q, velocity: 0.82, is_rest: false },
    { midi: 69, dur_beats: q, velocity: 0.86, is_rest: false },
    { midi: 67, dur_beats: q, velocity: 0.80, is_rest: false },
  ]
  let p0 = director.mutate_passacaglia_pass(theme, 0)
  let p1 = director.mutate_passacaglia_pass(theme, 1)
  let p2 = director.mutate_passacaglia_pass(theme, 2)
  let p3 = director.mutate_passacaglia_pass(theme, 3)
  assert_eq(p0, theme)
  assert_true(p1 != p0)
  assert_true(p2 != p1 && p2 != p0)
  assert_true(p3 != p2 && p3 != p1)
  assert_eq(director.pass_count(), 4)

  // Active AdaptiveGraph built from NarrativePlan passes audit and schedules sample-accurate pickup stinger
  let plan = @form.NarrativeFormPlanner::plan(@form.Rondo(2), 80, 120.0, 55UL)
  let graph = director.build_adaptive_graph(plan)
  @form.audit_adaptive_graph(graph)
  assert_true(graph.states.length() == plan.nodes.length())
  assert_true(
    @score.select_transition(graph, graph.states[0], graph.states[1]) is Some(_),
  )
  // At 0.5 cps (120 BPM, 4 beats/cycle), 1 bar = 96000 frames; pre_climax_swell pickup = 0.5 s = 24000 frames
  match
    director.schedule_section_stinger(
      graph,
      "pre_climax_swell",
      80000L,
      0.5,
      48000.0,
    ) {
    Some((onset, apex)) => {
      assert_eq(apex, 192000L)
      assert_eq(onset, 168000L)
      assert_eq(onset + 24000L, apex)
    }
    None => panic()
  }
}
