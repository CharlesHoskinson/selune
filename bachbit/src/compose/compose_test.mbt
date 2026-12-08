///|
/// Comprehensive BB2-009 acceptance & negative-control test suite for
/// `hoskinson/bachbit/compose` covering 1/f Voss-McCartney fractal melodies,
/// exact-Rat L-systems, Factor Oracle + Somax2 TabooMask, Xenakis Sieves & clouds,
/// and Spiral-Array Tonnetz beam search.

///|
fn rat(num : Int, den : Int) -> @time.Rat {
  @time.Rat::of_int(num, den) catch {
    _ => @time.Rat::zero()
  }
}

///|
test "BB2-009 acceptance & negative control: 1/f pink melody slope, determinism, strong-beat chord gravity, and white-noise control" {
  let chords : Array[Array[Int]] = [
    [2, 5, 9], // Dm
    [10, 2, 5], // Bb
    [7, 10, 2], // Gm
    [9, 1, 4], // A
  ]
  let cfg : @compose.PinkMelodyConfig = {
    alpha: 1.0,
    bars: 8,
    root_midi: 62,
    scale_pcs: [2, 4, 5, 7, 9, 10, 0],
    chord_pcs_per_bar: chords,
    seed: 0x1357_9BDF_2468_ACE0UL,
    density_rest_prob: 0.20,
    phrase_arch_semis: 5.0,
  }
  let m1 = @compose.generate_pink_melody(cfg, steps_per_bar=8)
  let m2 = @compose.generate_pink_melody(cfg, steps_per_bar=8)
  assert_eq(m1, m2) // 100% deterministic replay
  assert_true(m1.length() >= 32)
  // Every strong-beat note must belong strictly to its bar's active chord pitch classes
  let mut strong_checked = 0
  let mut min_vel = 1.0
  let mut max_vel = 0.0
  for n in m1 {
    assert_true(n.velocity >= 0.25 && n.velocity <= 0.96)
    if n.velocity < min_vel {
      min_vel = n.velocity
    }
    if n.velocity > max_vel {
      max_vel = n.velocity
    }
    if n.is_strong_beat {
      let bar = n.onset.floor().to_double().to_int()
      let chord = chords[bar % chords.length()]
      let pc = @harmony.mod_pos(n.midi, 12)
      let mut in_chord = false
      for c in chord {
        if @harmony.mod_pos(c, 12) == pc {
          in_chord = true
        }
      }
      assert_true(in_chord)
      strong_checked = strong_checked + 1
    }
  }
  assert_true(strong_checked >= 8)
  // 1/f micro-velocity must expressively breathe (non-flat velocities)
  assert_true(max_vel - min_vel > 0.12)
  // Verify @music bridges preserve exact note count & non-zero duration
  let ptm = @compose.composed_to_music(m1)
  assert_true(@music.dur(ptm) > @time.Rat::zero())
  let cmaps = @compose.composed_to_control_maps(m1)
  assert_eq(cmaps.length(), m1.length())
  // Spectral periodogram verification: alpha=1.0 lands inside [0.70, 1.35]
  let pink_gen = @time.PinkVoss::new(0xCAFE_BABE_0000_0001UL, alpha=1.0, octaves=10)
  let pink_series : Array[Double] = Array(capacity=512)
  for _i = 0; _i < 512; _i = _i + 1 {
    pink_series.push(pink_gen.next())
  }
  let pink_slope = @compose.estimate_spectral_slope(pink_series)
  assert_true(pink_slope >= 0.70 && pink_slope <= 1.35)
  // Negative control: white noise alpha=0.0 measures slope near 0.0, outside [0.70, 1.35]
  let white_gen = @time.PinkVoss::new(0xCAFE_BABE_0000_0001UL, alpha=0.0, octaves=10)
  let white_series : Array[Double] = Array(capacity=512)
  for _i = 0; _i < 512; _i = _i + 1 {
    white_series.push(white_gen.next())
  }
  let white_slope = @compose.estimate_spectral_slope(white_series)
  assert_true(white_slope < 0.40)
}

///|
test "BB2-009 acceptance & negative control: exact-Rat L-system duration conservation, branches, cadence guard, and 7/8 rule rejection" {
  let axiom : Array[@compose.LSymbol] = [
    @compose.NoteStep(id=0, dur=rat(2, 1), degree_delta=0, vel_scale=1.0),
    @compose.NoteStep(id=1, dur=rat(2, 1), degree_delta=2, vel_scale=0.95),
  ]
  let rules : Array[@compose.LRule] = [
    {
      lhs_id: 0,
      weight: 0.65,
      cadence_only: false,
      children: [
        { kind: @compose.Step(id=0, degree_delta=1, vel_scale=1.0), ratio: rat(1, 2) },
        {
          kind: @compose.SubBranch(children=[
            { kind: @compose.Step(id=1, degree_delta=-2, vel_scale=0.8), ratio: rat(1, 2) },
            { kind: @compose.Step(id=0, degree_delta=1, vel_scale=0.75), ratio: rat(1, 2) },
          ]),
          ratio: rat(1, 2),
        },
        { kind: @compose.Step(id=1, degree_delta=2, vel_scale=0.92), ratio: rat(1, 4) },
        { kind: @compose.Step(id=0, degree_delta=-1, vel_scale=0.88), ratio: rat(1, 4) },
      ],
    },
    {
      lhs_id: 0,
      weight: 0.35,
      cadence_only: false,
      children: [
        { kind: @compose.Step(id=1, degree_delta=2, vel_scale=0.98), ratio: rat(1, 3) },
        { kind: @compose.Silence, ratio: rat(1, 3) },
        { kind: @compose.Step(id=0, degree_delta=-2, vel_scale=0.90), ratio: rat(1, 3) },
      ],
    },
    {
      lhs_id: 1,
      weight: 1.0,
      cadence_only: false,
      children: [
        { kind: @compose.Step(id=0, degree_delta=-1, vel_scale=0.95), ratio: rat(3, 8) },
        { kind: @compose.Step(id=1, degree_delta=1, vel_scale=0.90), ratio: rat(5, 8) },
      ],
    },
    // Cadential depth-0 resolution guard rule (fires on terminal phrase symbol at final gen)
    {
      lhs_id: 1,
      weight: 1.0,
      cadence_only: true,
      children: [
        { kind: @compose.Step(id=99, degree_delta=0, vel_scale=1.05), ratio: rat(1, 1) },
      ],
    },
  ]
  let init_dur = @compose.lsystem_total_duration(axiom)
  assert_eq(init_dur, rat(4, 1))
  let expanded = @compose.expand_lsystem(axiom, rules, 4, 42UL, 20000) catch {
    _ => fail("valid L-system expansion failed")
  }
  // Exact @time.Rat duration conservation across 4 generations!
  assert_eq(@compose.lsystem_total_duration(expanded), init_dur)
  // Terminal sequential symbol must reflect cadential rule (id=99)
  let mut last_id = -1
  for s in expanded {
    match s {
      @compose.NoteStep(id~, ..) => last_id = id
      _ => ()
    }
  }
  assert_eq(last_id, 99)
  // Interpret into polyphonic notes (verifying Branch spawns voice >= 1)
  let notes = @compose.interpret_lsystem_notes(
    expanded,
    62,
    [2, 4, 5, 7, 9, 10, 0],
  )
  let mut has_branch_voice = false
  for n in notes {
    if n.voice > 0 {
      has_branch_voice = true
    }
  }
  assert_true(has_branch_voice)
  // Negative control: rule whose ratios sum to 7/8 != 1 must raise DurationConservationFailed
  let bad_rule : @compose.LRule = {
    lhs_id: 0,
    weight: 1.0,
    cadence_only: false,
    children: [
      { kind: @compose.Step(id=0, degree_delta=1, vel_scale=1.0), ratio: rat(1, 2) },
      { kind: @compose.Step(id=1, degree_delta=-1, vel_scale=1.0), ratio: rat(3, 8) },
    ],
  }
  let mut got_conservation_err = false
  let _ = @compose.expand_lsystem(axiom, [bad_rule], 2, 1UL, 1000) catch {
    @compose.DurationConservationFailed(rule_lhs=0, ..) => {
      got_conservation_err = true
      []
    }
    _ => fail("expected DurationConservationFailed for 7/8 rule")
  }
  assert_true(got_conservation_err)
}

///|
test "BB2-009 acceptance & negative control: Factor Oracle invariants, beat-phase pruning, and Somax2 TabooMask anti-looping" {
  // Build a 16-step musical motif containing repeated 4-step subphrases (for rich LRS >= 2)
  let raw_pitches : Array[(Int, Int)] = [
    (0, 2), (2, 5), (1, 7), (2, 9), // bar 0 (steps 0..3)
    (0, 2), (2, 5), (1, 7), (3, 10), // bar 1 (shares 3-step prefix with bar 0!)
    (-1, 9), (-2, 5), (-1, 4), (0, 2), // bar 2
    (0, 2), (2, 5), (1, 7), (2, 9), // bar 3 (repeats bar 0 -> LRS = 4)
  ]
  let motif : Array[@compose.OracleSymbol] = []
  for i = 0; i < raw_pitches.length(); i = i + 1 {
    let (deg, pc) = raw_pitches[i]
    motif.push({ degree_step: deg, dur_ticks: 2, beat_phase: i % 4, pitch_class: pc })
  }
  let oracle = @compose.FactorOracle::build(motif) catch {
    _ => fail("FactorOracle::build failed")
  }
  let audit = oracle.audit()
  assert_eq(audit.states, 17)
  assert_true(audit.sfx_bounds_ok)
  assert_true(audit.lrs_bounds_ok)
  assert_true(audit.max_lrs >= 3)
  // Verify per-state bounds directly: 0 <= sfx[i] < i and 0 <= lrs[i] <= i
  for i = 1; i < oracle.state_count(); i = i + 1 {
    assert_true(oracle.sfx_at(i) >= 0 && oracle.sfx_at(i) < i)
    assert_true(oracle.lrs_at(i) >= 0 && oracle.lrs_at(i) <= i)
  }
  let chord_fn = (step : Int) => {
    if (step / 4) % 2 == 0 {
      [2, 5, 9]
    } else {
      [7, 10, 2]
    }
  }
  // Acceptance: taboo_window = 6 prevents short looping and respects beat-phase progression
  let (improv, trace) = oracle.improvise_with_trace(
    32,
    0.75,
    2,
    6,
    chord_fn,
    0x7777_8888_9999UL,
  ) catch {
    _ => fail("FactorOracle::improvise_with_trace failed")
  }
  assert_eq(improv.length(), 32)
  assert_eq(trace.length(), 32)
  assert_true(!@compose.detect_loop_stagnation(trace, max_cycle_len=6, min_repeats=3))
  // Verify deterministic replay
  let improv2 = oracle.improvise(32, 0.75, 2, 6, chord_fn, 0x7777_8888_9999UL) catch {
    _ => fail("FactorOracle replay failed")
  }
  assert_eq(improv, improv2)
  // Negative control: unmasked taboo_window = 0 with p_cont = 0.0 on a tight 4-step
  // periodic seed jumps repeatedly into a short cycle, tripping detect_loop_stagnation!
  let loop_seed : Array[@compose.OracleSymbol] = []
  for i = 0; i < 8; i = i + 1 {
    let p = i % 4
    loop_seed.push({ degree_step: p, dur_ticks: 2, beat_phase: p, pitch_class: (2 + p * 2) % 12 })
  }
  let loop_oracle = @compose.FactorOracle::build(loop_seed) catch {
    _ => fail("loop oracle build failed")
  }
  let (_bad_syms, bad_trace) = loop_oracle.improvise_with_trace(
    24,
    0.0,
    1,
    0,
    chord_fn,
    1234UL,
  ) catch {
    _ => fail("unmasked oracle run failed")
  }
  assert_true(@compose.detect_loop_stagnation(bad_trace, max_cycle_len=8, min_repeats=3))
}

///|
test "BB2-009 acceptance & negative control: Xenakis Sieve algebra (period=84), Poisson/Cauchy clouds, and modulus<=0 rejection" {
  // Exact BB2-009 sieve expression: (3@0 & !4@0) | 7@2
  let sieve = @compose.Union(
    @compose.Inter(@compose.Residue(3, 0), @compose.Compl(@compose.Residue(4, 0))),
    @compose.Residue(7, 2),
  )
  let period = @compose.sieve_period(sieve) catch {
    _ => fail("sieve_period failed")
  }
  assert_eq(period, 84)
  // Spot check Boolean residue semantics
  assert_true(@compose.sieve_contains(sieve, 3) catch { _ => false }) // 3%3==0 && 3%4!=0
  assert_true(!(@compose.sieve_contains(sieve, 12) catch { _ => true })) // 12%4==0 excluded and 12%7!=2
  assert_true(@compose.sieve_contains(sieve, 9) catch { _ => false }) // 9%7==2 & 9%3==0
  assert_true(@compose.sieve_contains(sieve, 16) catch { _ => false }) // 16%7==2
  // Exact periodicity: contains(n) == contains(n + 84) for all n in 0..84
  for n = 0; n < 84; n = n + 1 {
    let a = @compose.sieve_contains(sieve, n) catch { _ => fail("contains failed") }
    let b = @compose.sieve_contains(sieve, n + 84) catch { _ => fail("contains+84 failed") }
    assert_eq(a, b)
  }
  // SymDiff check
  let sd = @compose.SymDiff(@compose.Residue(2, 0), @compose.Residue(3, 0))
  assert_eq(@compose.sieve_period(sd) catch { _ => 0 }, 6)
  assert_true(!(@compose.sieve_contains(sd, 6) catch { _ => true })) // both true -> false
  assert_true(@compose.sieve_contains(sd, 4) catch { _ => false }) // only mod 2 -> true
  // Poisson/Cauchy stochastic cloud constrained strictly to sieve pitch pool
  let cloud1 = @compose.generate_sieve_cloud(sieve, 4, 2.5, 0xABCD_1234UL) catch {
    _ => fail("generate_sieve_cloud failed")
  }
  let cloud2 = @compose.generate_sieve_cloud(sieve, 4, 2.5, 0xABCD_1234UL) catch {
    _ => fail("generate_sieve_cloud replay failed")
  }
  assert_eq(cloud1, cloud2)
  assert_true(cloud1.length() >= 8)
  for n in cloud1 {
    assert_true(@compose.sieve_contains(sieve, n.midi) catch { _ => false })
    assert_true(n.dur > @time.Rat::zero())
  }
  // Negative control: modulus <= 0 must raise InvalidSieveModulus
  let mut zero_err = false
  let _ = @compose.sieve_period(@compose.Residue(0, 1)) catch {
    @compose.InvalidSieveModulus(modulus=0, ..) => {
      zero_err = true
      0
    }
    _ => fail("expected InvalidSieveModulus for modulus=0")
  }
  assert_true(zero_err)
  let mut neg_err = false
  let _ = @compose.sieve_contains(@compose.Residue(-5, 0), 10) catch {
    @compose.InvalidSieveModulus(modulus=-5, ..) => {
      neg_err = true
      false
    }
    _ => fail("expected InvalidSieveModulus for modulus=-5")
  }
  assert_true(neg_err)
}

///|
test "BB2-009 acceptance: Tonnetz beam search matches Spiral-Array tension arch and resolves to tonic" {
  // 8-bar dramatic arch: gentle start -> rising build -> peak at bars 5..6 -> tonic resolution bar 7
  let arch : Array[Double] = [0.10, 0.35, 0.55, 0.45, 0.70, 0.88, 0.80, 0.10]
  let path1 = @compose.beam_search_tonnetz(2, false, arch, 24, 0x55AA_33CCUL) catch {
    _ => fail("beam_search_tonnetz failed")
  }
  let path2 = @compose.beam_search_tonnetz(2, false, arch, 24, 0x55AA_33CCUL) catch {
    _ => fail("beam_search_tonnetz replay failed")
  }
  assert_eq(path1, path2) // deterministic replay
  assert_eq(path1.length(), 8)
  // Starts and cadences cleanly on home tonic D minor (root=2, is_minor=true)
  assert_eq(path1[0].triad, @harmony.Triad::new(2, true))
  assert_eq(path1[7].triad, @harmony.Triad::new(2, true))
  assert_true(!path1[7].is_dom7)
  // Tension curve positively correlates with target arch
  let actual_t : Array[Double] = []
  let mut distinct_roots = 0
  let seen : Array[Int] = []
  for st in path1 {
    actual_t.push(st.spiral_tension)
    let code = st.triad.root * 2 + (if st.triad.is_minor { 1 } else { 0 })
    let mut found = false
    for x in seen {
      if x == code {
        found = true
      }
    }
    if !found {
      seen.push(code)
      distinct_roots = distinct_roots + 1
    }
  }
  let r = @compose.pearson_correlation(arch, actual_t)
  assert_true(r >= 0.75)
  assert_true(distinct_roots >= 4) // non-static progression
  // Negative control: empty arch or beam_width <= 0 raises InvalidBeamInput
  let mut bad_beam = false
  let _ = @compose.beam_search_tonnetz(0, true, [], 16, 1UL) catch {
    @compose.InvalidBeamInput(..) => {
      bad_beam = true
      []
    }
    _ => fail("expected InvalidBeamInput on empty arc")
  }
  assert_true(bad_beam)
}

///|
test "BB2-009 negative control: L-system fuel exhaustion, branch ratio violation, and Rest preservation" {
  let axiom : Array[@compose.LSymbol] = [
    @compose.NoteStep(id=0, dur=rat(1, 1), degree_delta=0, vel_scale=1.0),
    @compose.Rest(dur=rat(1, 2)),
  ]
  let rule_ok : @compose.LRule = {
    lhs_id: 0,
    weight: 1.0,
    cadence_only: false,
    children: [
      { kind: @compose.Step(id=0, degree_delta=1, vel_scale=1.0), ratio: rat(1, 2) },
      { kind: @compose.Step(id=0, degree_delta=-1, vel_scale=1.0), ratio: rat(1, 2) },
    ],
  }
  // Rest is preserved and exact total duration remains 3/2
  let exp_ok = @compose.expand_lsystem(axiom, [rule_ok], 3, 7UL, 500) catch {
    _ => fail("valid expansion with Rest failed")
  }
  assert_eq(@compose.lsystem_total_duration(exp_ok), rat(3, 2))
  // Fuel exhaustion guard prevents exponential blowup
  let mut got_fuel_err = false
  let _ = @compose.expand_lsystem(axiom, [rule_ok], 6, 7UL, 10) catch {
    @compose.FuelExhausted(limit=10) => {
      got_fuel_err = true
      []
    }
    _ => fail("expected FuelExhausted when max_fuel=10")
  }
  assert_true(got_fuel_err)
  // SubBranch exceeding 1.0 raises DurationConservationFailed
  let bad_branch : @compose.LRule = {
    lhs_id: 0,
    weight: 1.0,
    cadence_only: false,
    children: [
      {
        kind: @compose.SubBranch(children=[
          { kind: @compose.Step(id=0, degree_delta=0, vel_scale=1.0), ratio: rat(3, 4) },
          { kind: @compose.Step(id=0, degree_delta=1, vel_scale=1.0), ratio: rat(3, 4) },
        ]),
        ratio: rat(1, 1),
      },
      { kind: @compose.Step(id=0, degree_delta=0, vel_scale=1.0), ratio: rat(1, 1) },
    ],
  }
  let mut got_branch_err = false
  let _ = @compose.expand_lsystem(axiom, [bad_branch], 1, 7UL, 500) catch {
    @compose.DurationConservationFailed(..) => {
      got_branch_err = true
      []
    }
    _ => fail("expected DurationConservationFailed for overflowing SubBranch")
  }
  assert_true(got_branch_err)
}

///|
test "BB2-009 acceptance: Factor Oracle beat-phase progression and sieve_points/sieve_rhythm_onsets" {
  // 16-step corpus with strict 4-step beat phases 0,1,2,3
  let seq : Array[@compose.OracleSymbol] = []
  for i = 0; i < 16; i = i + 1 {
    let phase = i % 4
    let pc = match phase {
      0 => 2 // D
      1 => 5 // F
      2 => 9 // A
      _ => if i < 8 { 7 } else { 4 }
    }
    seq.push({ degree_step: phase, dur_ticks: 2, beat_phase: phase, pitch_class: pc })
  }
  let oracle = @compose.FactorOracle::build(seq) catch {
    _ => fail("oracle build failed")
  }
  let improv = oracle.improvise(
    24,
    0.70,
    1,
    5,
    _step => [2, 5, 9],
    0x1122_3344UL,
  ) catch {
    _ => fail("improvise failed")
  }
  assert_eq(improv.length(), 24)
  // Beat-phase advances strictly mod 4 on every step
  for i = 1; i < improv.length(); i = i + 1 {
    assert_eq(improv[i].beat_phase, (improv[i - 1].beat_phase + 1) % 4)
  }
  // Verify sieve_points and sieve_rhythm_onsets agree on every index
  let sv = @compose.Union(@compose.Residue(3, 0), @compose.Residue(5, 2))
  assert_eq(@compose.sieve_period(sv) catch { _ => 0 }, 15)
  let pts = @compose.sieve_points(sv, 0, 29) catch { _ => fail("sieve_points failed") }
  let mask = @compose.sieve_rhythm_onsets(sv, 30) catch { _ => fail("sieve_rhythm_onsets failed") }
  assert_eq(mask.length(), 30)
  let mut mask_count = 0
  for b in mask {
    if b {
      mask_count = mask_count + 1
    }
  }
  assert_eq(pts.length(), mask_count)
}

///|
test "BB2-009 cross-target golden parity: deterministic bit-identical outputs across native, js, and wasm-gc" {
  // 1. Pink melody pitch sequence checksum
  let pink_notes = @compose.generate_pink_melody(
    @compose.PinkMelodyConfig::new(bars=4, seed=0x4242_0001UL),
    steps_per_bar=8,
  )
  let mut h_pink : UInt64 = 0xCBF2_9CE4_8422_2325UL
  for n in pink_notes {
    h_pink = (h_pink ^ n.midi.to_uint64()) * 0x0000_0100_0000_01B3UL
  }
  // 2. L-system expanded MIDI checksum
  let lsys_axiom : Array[@compose.LSymbol] = [
    @compose.NoteStep(id=0, dur=rat(2, 1), degree_delta=0, vel_scale=1.0),
  ]
  let lsys_rules : Array[@compose.LRule] = [
    {
      lhs_id: 0,
      weight: 1.0,
      cadence_only: false,
      children: [
        { kind: @compose.Step(id=0, degree_delta=1, vel_scale=1.0), ratio: rat(1, 2) },
        { kind: @compose.Step(id=0, degree_delta=-2, vel_scale=0.9), ratio: rat(1, 2) },
      ],
    },
  ]
  let lsys_exp = @compose.expand_lsystem(lsys_axiom, lsys_rules, 3, 99UL, 2000) catch {
    _ => fail("lsys golden failed")
  }
  let lsys_notes = @compose.interpret_lsystem_notes(lsys_exp, 62, [2, 4, 5, 7, 9, 10, 0])
  let mut h_lsys : UInt64 = 0xCBF2_9CE4_8422_2325UL
  for n in lsys_notes {
    h_lsys = (h_lsys ^ n.midi.to_uint64()) * 0x0000_0100_0000_01B3UL
  }
  // 3. Tonnetz beam root+minor checksum
  let beam = @compose.beam_search_tonnetz(
    2,
    false,
    [0.10, 0.40, 0.70, 0.85, 0.10],
    16,
    0x7777UL,
  ) catch {
    _ => fail("beam golden failed")
  }
  let mut h_beam : UInt64 = 0xCBF2_9CE4_8422_2325UL
  for st in beam {
    let code = (st.triad.root * 4 + (if st.triad.is_minor { 2 } else { 0 }) + (if st.is_dom7 { 1 } else { 0 })).to_uint64()
    h_beam = (h_beam ^ code) * 0x0000_0100_0000_01B3UL
  }
  inspect(
    "\{h_pink}:\{h_lsys}:\{h_beam}",
    content="11843746476797357495:5589550716916260529:2449283417318983116",
  )
}

