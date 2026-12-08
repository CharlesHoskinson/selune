///|
fn make_valid_score(
  events : Array[@score.EventV3],
  orbits? : Array[@score.OrbitConfig] = [@score.OrbitConfig::default()],
  adaptive? : @score.AdaptiveGraph = @score.AdaptiveGraph::empty(),
) -> @score.ScoreV3 {
  {
    version: 3,
    cps: 0.5,
    loop_cycles: 2.0,
    sample_rate: 48000.0,
    tracks: [
      @score.TrackV3::default(id=0, name="pad"),
      {
        ..@score.TrackV3::default(id=1, name="lead"),
        intensity_min: 0.5,
        intensity_max: 1.0,
      },
    ],
    events,
    orbits,
    master: @score.MasterConfig::default(),
    adaptive,
  }
}

///|
test "WM-005 acceptance: single-frame and multi-frame hot-swap boundary partition" {
  // cps = 0.5 => 1 cycle = 2.0 s = 96000 frames; loop = 2 cycles = 192000 frames
  // Put events at 0.0, 0.5, 1.0 (exact boundary!), and 1.5 cycles in BOTH gen 1 and gen 2
  let gen1_events = [
    @score.EventV3::default_note(onset_cycles=0.0, dur_cycles=0.25, midi_note=60.0),
    @score.EventV3::default_note(onset_cycles=0.5, dur_cycles=0.25, midi_note=62.0),
    @score.EventV3::default_note(onset_cycles=1.0, dur_cycles=0.25, midi_note=64.0),
    @score.EventV3::default_note(onset_cycles=1.5, dur_cycles=0.25, midi_note=65.0),
  ]
  let gen2_events = [
    @score.EventV3::default_note(onset_cycles=0.0, dur_cycles=0.25, midi_note=72.0),
    @score.EventV3::default_note(onset_cycles=0.5, dur_cycles=0.25, midi_note=74.0),
    @score.EventV3::default_note(onset_cycles=1.0, dur_cycles=0.25, midi_note=76.0),
    @score.EventV3::default_note(onset_cycles=1.5, dur_cycles=0.25, midi_note=77.0),
  ]
  let s1 = make_valid_score(gen1_events)
  let s2 = make_valid_score(gen2_events)
  let boundary = 96000L // exact cycle 1 boundary

  // 1. Multi-frame block (straddling boundary: block 95900..96100)
  let sched_multi = @score.HotSwapScheduler::new(s1)
  assert_eq(sched_multi.active_generation(), 1)
  assert_eq(sched_multi.pending_generation(), 0)
  let diff = sched_multi.stage_generation(s2, boundary)
  assert_eq(sched_multi.pending_generation(), 2)
  assert_eq(diff.length(), 1)
  assert_eq(diff[0].kind, @score.PreserveTail)

  let dispatched_multi : Array[@score.DispatchedEvent] = []
  let mut f = 0L
  let total_frames = 192000L
  while f < total_frames {
    let chunk = sched_multi.dispatch_block(f, 384)
    for i in 0..<chunk.length() {
      dispatched_multi.push(chunk[i])
    }
    f = f + 384L
  }
  assert_eq(sched_multi.active_generation(), 2)
  assert_eq(sched_multi.pending_generation(), 0)
  assert_eq(sched_multi.swaps_committed(), 1)
  assert_eq(dispatched_multi.length(), 4)
  assert_eq(
    @score.audit_boundary_partition(dispatched_multi, 1, 2, boundary),
    @score.Valid,
  )
  // Verify exact midi notes: <B from gen 1 (60, 62), >=B from gen 2 (76, 77)
  assert_eq(dispatched_multi[0].generation, 1)
  assert_eq(dispatched_multi[0].frame, 0L)
  assert_eq(dispatched_multi[0].event.midi_note, 60.0)
  assert_eq(dispatched_multi[1].generation, 1)
  assert_eq(dispatched_multi[1].frame, 48000L)
  assert_eq(dispatched_multi[1].event.midi_note, 62.0)
  assert_eq(dispatched_multi[2].generation, 2)
  assert_eq(dispatched_multi[2].frame, 96000L)
  assert_eq(dispatched_multi[2].event.midi_note, 76.0)
  assert_eq(dispatched_multi[3].generation, 2)
  assert_eq(dispatched_multi[3].frame, 144000L)
  assert_eq(dispatched_multi[3].event.midi_note, 77.0)

  // 2. Single-frame stepping across the boundary window [95995, 96005)
  let sched_single = @score.HotSwapScheduler::new(s1)
  let _ = sched_single.stage_generation(s2, boundary)
  // Add an event at boundary - 1 frame to verify tight adjacent boundary separation
  let eps_events_1 = [
    @score.EventV3::default_note(
      onset_cycles=(95999.0 / 96000.0),
      dur_cycles=0.1,
      midi_note=61.0,
    ),
    @score.EventV3::default_note(onset_cycles=1.0, dur_cycles=0.1, midi_note=64.0),
  ]
  let eps_events_2 = [
    @score.EventV3::default_note(
      onset_cycles=(95999.0 / 96000.0),
      dur_cycles=0.1,
      midi_note=71.0,
    ),
    @score.EventV3::default_note(onset_cycles=1.0, dur_cycles=0.1, midi_note=76.0),
  ]
  let sched_tight = @score.HotSwapScheduler::new(make_valid_score(eps_events_1))
  let _ = sched_tight.stage_generation(make_valid_score(eps_events_2), boundary)
  let tight_out : Array[@score.DispatchedEvent] = []
  for frame_offset in 0..<10 {
    let cur = 95995L + frame_offset.to_int64()
    let got = sched_tight.dispatch_block(cur, 1)
    for j in 0..<got.length() {
      tight_out.push(got[j])
    }
  }
  assert_eq(tight_out.length(), 2)
  assert_eq(tight_out[0].frame, 95999L)
  assert_eq(tight_out[0].generation, 1)
  assert_eq(tight_out[0].event.midi_note, 61.0)
  assert_eq(tight_out[1].frame, 96000L)
  assert_eq(tight_out[1].generation, 2)
  assert_eq(tight_out[1].event.midi_note, 76.0)
  assert_eq(
    @score.audit_boundary_partition(tight_out, 1, 2, boundary),
    @score.Valid,
  )

  // 3. Block-size invariance: prime block size 137 produces identical stream to 384
  let sched_prime = @score.HotSwapScheduler::new(s1)
  let _ = sched_prime.stage_generation(s2, boundary)
  let dispatched_prime : Array[@score.DispatchedEvent] = []
  let mut p = 0L
  while p < total_frames {
    let rem = (total_frames - p).to_int()
    let step = if rem < 137 { rem } else { 137 }
    let chunk = sched_prime.dispatch_block(p, step)
    for i in 0..<chunk.length() {
      dispatched_prime.push(chunk[i])
    }
    p = p + step.to_int64()
  }
  assert_eq(dispatched_prime, dispatched_multi)
}

///|
test "WM-005 negative control: duplicate boundary dispatch detected by partition audit" {
  let boundary = 96000L
  let ev1 = @score.EventV3::default_note(
    onset_cycles=1.0,
    dur_cycles=0.25,
    midi_note=64.0,
  )
  let ev2 = @score.EventV3::default_note(
    onset_cycles=1.0,
    dur_cycles=0.25,
    midi_note=76.0,
  )
  let defective : Array[@score.DispatchedEvent] = [
    { generation: 1, frame: boundary, pass: 0L, event_index: 0, event: ev1 },
    { generation: 2, frame: boundary, pass: 0L, event_index: 0, event: ev2 },
  ]
  assert_eq(
    @score.audit_boundary_partition(defective, 1, 2, boundary),
    @score.DuplicateBoundary(frame=boundary, gen_a=1, gen_b=2),
  )
  let wrong_before : Array[@score.DispatchedEvent] = [
    {
      generation: 2,
      frame: boundary - 1L,
      pass: 0L,
      event_index: 0,
      event: ev2,
    },
  ]
  assert_eq(
    @score.audit_boundary_partition(wrong_before, 1, 2, boundary),
    @score.WrongGenerationBefore(
      frame=boundary - 1L,
      expected_gen=1,
      got_gen=2,
    ),
  )
}

///|
test "WM-005 multi-generation sequential swaps and orbit tail preservation diff" {
  let orb0 = @score.OrbitConfig::default()
  let orb1 : @score.OrbitConfig = { ..orb0, delay_mix: 0.4, rt60: 2.5 }
  let orb1_param_only : @score.OrbitConfig = { ..orb1, delay_mix: 0.7 }
  let orb1_new_reverb : @score.OrbitConfig = { ..orb1, rt60: 4.5 }
  let orb2 : @score.OrbitConfig = { ..orb0, chorus_mix: 0.5 }

  let s1 = make_valid_score(
    [@score.EventV3::default_note(onset_cycles=0.0, dur_cycles=0.5, midi_note=60.0)],
    orbits=[orb0, orb1],
  )
  let s2 = make_valid_score(
    [@score.EventV3::default_note(onset_cycles=0.0, dur_cycles=0.5, midi_note=64.0)],
    orbits=[orb0, orb1_param_only, orb2],
  )
  let s3 = make_valid_score(
    [@score.EventV3::default_note(onset_cycles=0.0, dur_cycles=0.5, midi_note=67.0)],
    orbits=[orb0, orb1_new_reverb],
  )
  let s4 = make_valid_score(
    [@score.EventV3::default_note(onset_cycles=0.0, dur_cycles=0.5, midi_note=72.0)],
    orbits=[orb0, orb1_new_reverb],
  )

  let sched = @score.HotSwapScheduler::new(s1)
  // Gen 1 -> Gen 2: orbit 0 preserved, orbit 1 param-only update, orbit 2 added
  let diff12 = sched.stage_generation(s2, 192000L)
  assert_eq(diff12.length(), 3)
  assert_eq(diff12[0].kind, @score.PreserveTail)
  assert_eq(diff12[1].kind, @score.UpdateParams(orb1_param_only))
  assert_eq(diff12[2].kind, @score.Added(orb2))
  let b1 = sched.dispatch_block(192000L, 64)
  assert_eq(b1.length(), 1)
  assert_eq(b1[0].generation, 2)
  assert_eq(b1[0].event.midi_note, 64.0)

  // Gen 2 -> Gen 3: orbit 0 preserved, orbit 1 reverb crossfade, orbit 2 removed
  let diff23 = sched.stage_generation(s3, 384000L)
  assert_eq(diff23[0].kind, @score.PreserveTail)
  assert_eq(diff23[1].kind, @score.CrossfadeReverb(orb1_new_reverb))
  assert_eq(diff23[2].kind, @score.Removed)
  let b2 = sched.dispatch_block(384000L, 64)
  assert_eq(b2[0].generation, 3)
  assert_eq(b2[0].event.midi_note, 67.0)

  // Gen 3 -> Gen 4: proves > 2 consecutive swaps succeed cleanly without MAX_RETIRING cap
  let diff34 = sched.stage_generation(s4, 576000L)
  assert_eq(diff34[0].kind, @score.PreserveTail)
  assert_eq(diff34[1].kind, @score.PreserveTail)
  let b3 = sched.dispatch_block(576000L, 64)
  assert_eq(b3[0].generation, 4)
  assert_eq(b3[0].event.midi_note, 72.0)
  assert_eq(sched.swaps_committed(), 3)
}

///|
test "WM-006 acceptance: valid score, monotonic curves, transitions, and pickup stingers" {
  let curve : @score.AutoCurve = {
    target_param: "cutoff_hz",
    breakpoints: [
      { time_cycles: 0.0, value: 400.0, curve: @score.Linear },
      { time_cycles: 0.5, value: 2400.0, curve: @score.Smoothstep },
      { time_cycles: 1.0, value: 800.0, curve: @score.Hold },
    ],
  }
  assert_eq(curve.eval_at(-0.5), 400.0)
  assert_eq(curve.eval_at(0.0), 400.0)
  assert_eq(curve.eval_at(0.25), 1400.0)
  assert_eq(curve.eval_at(0.5), 2400.0)
  assert_eq(curve.eval_at(0.75), 1600.0)
  assert_eq(curve.eval_at(1.0), 800.0)
  assert_eq(curve.eval_at(2.0), 800.0)

  let ev : @score.EventV3 = {
    ..@score.EventV3::default_note(
      onset_cycles=0.25,
      dur_cycles=0.75,
      midi_note=60.0,
      synth=@score.Supersaw,
    ),
    filter_kind: @score.MoogLadder,
    automation: [curve],
  }
  let graph : @score.AdaptiveGraph = {
    initial_state: "explore",
    states: ["explore", "combat", "boss"],
    transitions: [
      {
        id: "any_to_combat",
        from_state: "*",
        to_state: "combat",
        quant_beats: 4.0,
        priority: 10,
        crossfade_sec: 0.5,
      },
      {
        id: "explore_to_combat_fast",
        from_state: "explore",
        to_state: "combat",
        quant_beats: 1.0,
        priority: 2,
        crossfade_sec: 0.25,
      },
      {
        id: "explore_to_combat_slow",
        from_state: "explore",
        to_state: "combat",
        quant_beats: 8.0,
        priority: 5,
        crossfade_sec: 1.0,
      },
    ],
    stingers: [
      {
        id: "cymbal_swell",
        quant_beats: 4.0,
        pickup_sec: 0.5,
        events: [
          @score.EventV3::default_note(
            onset_cycles=0.0,
            dur_cycles=0.5,
            midi_note=72.0,
            synth=@score.DrumHat,
          ),
        ],
      },
    ],
    beats_per_cycle: 4,
  }
  let score = make_valid_score([ev], adaptive=graph)
  @score.validate_score(score)

  // Lowest priority index wins deterministically
  match @score.select_transition(graph, "explore", "combat") {
    Some(r) => assert_eq(r.id, "explore_to_combat_fast")
    None => panic()
  }
  // Wildcard fallback applies when no exact rule matches
  match @score.select_transition(graph, "boss", "combat") {
    Some(r) => assert_eq(r.id, "any_to_combat")
    None => panic()
  }
  // No match returns None
  assert_eq(@score.select_transition(graph, "combat", "explore"), None)

  // Stinger pickup scheduling: boundary 96000, pickup 24000 (0.5 s @ 48 kHz)
  assert_eq(@score.schedule_stinger_onset(50000L, 96000L, 24000L), 72000L)
  // If boundary is too close for full pickup, clamp onset to now_frame
  assert_eq(@score.schedule_stinger_onset(80000L, 96000L, 24000L), 80000L)
  // Quantized pickup helper advances to next reachable bar boundary so apex hits grid
  let (onset, apex) = @score.schedule_stinger_quantized(80000L, 96000L, 24000L)
  assert_eq(apex, 192000L)
  assert_eq(onset, 168000L)
  assert_eq(onset + 24000L, apex)
}

///|
test "WM-006 negative controls: NaN breakpoint, Inf param, reversed curve timestamps, invalid limits" {
  // 1. NaN in automation breakpoint rejected & does not activate in HotSwapScheduler
  let bad_nan_curve : @score.AutoCurve = {
    target_param: "cutoff_hz",
    breakpoints: [
      { time_cycles: 0.0, value: 400.0, curve: @score.Linear },
      { time_cycles: 0.5, value: 0.0 / 0.0, curve: @score.Linear },
    ],
  }
  let bad_nan_ev : @score.EventV3 = {
    ..@score.EventV3::default_note(onset_cycles=0.0, dur_cycles=0.5),
    automation: [bad_nan_curve],
  }
  let bad_nan_score = make_valid_score([bad_nan_ev])
  let nan_res : Result[Unit, @score.ScoreValidationError] = Ok(
    @score.validate_score(bad_nan_score),
  ) catch {
    e => Err(e)
  }
  match nan_res {
    Err(@score.NonFiniteNumber(path~)) =>
      assert_true(path.contains("breakpoints[1].value"))
    _ => panic()
  }

  // 2. Reversed curve timestamps rejected
  let bad_order_curve : @score.AutoCurve = {
    target_param: "pan",
    breakpoints: [
      { time_cycles: 0.75, value: 0.2, curve: @score.Linear },
      { time_cycles: 0.25, value: 0.8, curve: @score.Linear },
    ],
  }
  let bad_order_ev : @score.EventV3 = {
    ..@score.EventV3::default_note(onset_cycles=0.0, dur_cycles=0.5),
    automation: [bad_order_curve],
  }
  let bad_order_score = make_valid_score([bad_order_ev])
  let order_res : Result[Unit, @score.ScoreValidationError] = Ok(
    @score.validate_score(bad_order_score),
  ) catch {
    e => Err(e)
  }
  match order_res {
    Err(@score.NonMonotonicAutomation(index~, ..)) => assert_eq(index, 1)
    _ => panic()
  }

  // 3. Staging an invalid score MUST NOT mutate active/pending scheduler state
  let good = make_valid_score([
    @score.EventV3::default_note(onset_cycles=0.0, dur_cycles=0.5),
  ])
  let sched = @score.HotSwapScheduler::new(good)
  let stage_res : Result[
    Array[@score.OrbitDiffEntry],
    @score.ScoreValidationError,
  ] = Ok(sched.stage_generation(bad_order_score, 96000L)) catch {
    e => Err(e)
  }
  assert_true(stage_res is Err(_))
  assert_eq(sched.active_generation(), 1)
  assert_eq(sched.pending_generation(), 0)
  assert_eq(sched.is_swap_pending(), false)

  // 4. Infinite CPS and out-of-range orbit reference rejected
  let inf_score : @score.ScoreV3 = { ..good, cps: 1.0 / 0.0 }
  let inf_res : Result[Unit, @score.ScoreValidationError] = Ok(
    @score.validate_score(inf_score),
  ) catch {
    e => Err(e)
  }
  assert_true(inf_res is Err(@score.NonFiniteNumber(_)))

  let bad_orbit_ev = @score.EventV3::default_note(
    onset_cycles=0.0,
    dur_cycles=0.5,
    orbit=9,
  )
  let bad_orbit_res : Result[Unit, @score.ScoreValidationError] = Ok(
    @score.validate_score(make_valid_score([bad_orbit_ev])),
  ) catch {
    e => Err(e)
  }
  assert_true(bad_orbit_res is Err(@score.InvalidReference(_)))
}

///|
test "AutoCurve Exp, Hold, and CubicHermite evaluation bounds" {
  let exp_curve : @score.AutoCurve = {
    target_param: "gain",
    breakpoints: [
      { time_cycles: 0.0, value: 0.0, curve: @score.Exp },
      { time_cycles: 1.0, value: 1.0, curve: @score.Hold },
    ],
  }
  assert_eq(exp_curve.eval_at(0.5), 0.25)

  let hold_curve : @score.AutoCurve = {
    target_param: "gate",
    breakpoints: [
      { time_cycles: 0.0, value: 1.0, curve: @score.Hold },
      { time_cycles: 1.0, value: 0.0, curve: @score.Hold },
    ],
  }
  assert_eq(hold_curve.eval_at(0.99), 1.0)
  assert_eq(hold_curve.eval_at(1.0), 0.0)

  let hermite : @score.AutoCurve = {
    target_param: "bend",
    breakpoints: [
      { time_cycles: 0.0, value: 0.0, curve: @score.CubicHermite },
      { time_cycles: 1.0, value: 2.0, curve: @score.CubicHermite },
      { time_cycles: 2.0, value: 2.0, curve: @score.CubicHermite },
      { time_cycles: 3.0, value: 0.0, curve: @score.CubicHermite },
    ],
  }
  assert_eq(hermite.eval_at(0.0), 0.0)
  assert_eq(hermite.eval_at(1.0), 2.0)
  assert_eq(hermite.eval_at(2.0), 2.0)
  assert_eq(hermite.eval_at(3.0), 0.0)
  let mid = hermite.eval_at(1.5)
  assert_true(@score.is_finite(mid) && mid >= 1.9 && mid <= 2.3)
}

///|
test "JSON codec round-trip for ScoreV3 and rejection of duplicate keys" {
  let synths : Array[@score.SynthKind] = [
    @score.Sine,
    @score.Saw,
    @score.Square,
    @score.Pulse,
    @score.Triangle,
    @score.Supersaw,
    @score.Wavetable,
    @score.Tzfm,
    @score.KarplusStrong,
    @score.Modal,
    @score.Granular,
    @score.DrumKick808,
    @score.DrumSnare909,
    @score.DrumHat,
    @score.DrumClap,
    @score.Zzfx,
    @score.Bytebeat,
    @score.Sample,
  ]
  let filters : Array[@score.FilterKind] = [
    @score.SvfLp,
    @score.SvfHp,
    @score.SvfBp,
    @score.SvfNotch,
    @score.MoogLadder,
    @score.SallenKey,
    @score.Ms20,
    @score.Formant,
  ]
  let events : Array[@score.EventV3] = []
  for i in 0..<synths.length() {
    let fkind = filters[i % filters.length()]
    events.push({
      ..@score.EventV3::default_note(
        onset_cycles=i.to_double() * 0.05,
        dur_cycles=0.1,
        midi_note=48.0 + i.to_double(),
        synth=synths[i],
      ),
      filter_kind: fkind,
      automation: [
        {
          target_param: "cutoff_hz",
          breakpoints: [
            { time_cycles: 0.0, value: 500.0, curve: @score.CubicHermite },
            { time_cycles: 0.1, value: 4000.0, curve: @score.Exp },
          ],
        },
      ],
    })
  }
  let graph : @score.AdaptiveGraph = {
    initial_state: "explore",
    states: ["explore", "combat"],
    transitions: [
      {
        id: "t1",
        from_state: "explore",
        to_state: "combat",
        quant_beats: 4.0,
        priority: 1,
        crossfade_sec: 0.5,
      },
    ],
    stingers: [
      {
        id: "hit",
        quant_beats: 1.0,
        pickup_sec: 0.2,
        events: [
          @score.EventV3::default_note(
            onset_cycles=0.0,
            dur_cycles=0.25,
            synth=@score.DrumClap,
          ),
        ],
      },
    ],
    beats_per_cycle: 4,
  }
  let original = make_valid_score(events, adaptive=graph)
  let raw = @score.to_json_string(original)
  let decoded = @score.from_json_string(raw)
  assert_eq(decoded, original)

  // Duplicate JSON key rejected cleanly
  let dup_res : Result[@score.ScoreV3, @score.ScoreValidationError] = Ok(
    @score.from_json_string("{\"version\":3,\"version\":3}"),
  ) catch {
    e => Err(e)
  }
  assert_true(dup_res is Err(@score.InvalidJson(_)))

  // Wrong score version rejected
  let bad_ver_json = raw.replace(old="\"version\":3", new="\"version\":2")
  let ver_res : Result[@score.ScoreV3, @score.ScoreValidationError] = Ok(
    @score.from_json_string(bad_ver_json),
  ) catch {
    e => Err(e)
  }
  assert_true(ver_res is Err(@score.UnsupportedVersion(got=2)))
}

///|
test "Track intensity culling and quantization boundary calculation" {
  let track : @score.TrackV3 = {
    ..@score.TrackV3::default(id=1, name="combat_lead"),
    gain: 0.8,
    intensity_min: 0.6,
    intensity_max: 1.0,
  }
  // Below threshold - 0.12 => strictly zero gain (cullable!)
  assert_eq(@score.track_intensity_gain(track, 0.2), 0.0)
  // At threshold => smoothstep(0.5) = 0.5 => 0.4
  let mid = @score.track_intensity_gain(track, 0.6)
  assert_true((mid - 0.4).abs() < 1.0e-9)
  // Above threshold + 0.12 => full written gain 0.8
  assert_eq(@score.track_intensity_gain(track, 0.8), 0.8)
  // Muted track always returns 0.0
  let muted : @score.TrackV3 = { ..track, muted: true }
  assert_eq(@score.track_intensity_gain(muted, 0.9), 0.0)

  // Quantization boundary at 0.5 cps, 4 beats/cycle, 48 kHz => 1 beat = 24000 frames
  assert_eq(@score.next_quant_boundary_frame(1L, 0.5, 4, 48000.0, 1.0), 24000L)
  assert_eq(
    @score.next_quant_boundary_frame(24000L, 0.5, 4, 48000.0, 1.0),
    24000L,
  )
  assert_eq(
    @score.next_quant_boundary_frame(24001L, 0.5, 4, 48000.0, 4.0),
    96000L,
  )
}

///|
test "Unsorted events sorted stably and loop wraparound stays drift-free across passes" {
  // Unsorted input with tie at 0.5 cycles; loop = 2 cycles = 192000 frames
  let unsorted = [
    @score.EventV3::default_note(onset_cycles=1.5, dur_cycles=0.25, midi_note=67.0),
    @score.EventV3::default_note(onset_cycles=0.5, dur_cycles=0.25, midi_note=62.0),
    @score.EventV3::default_note(onset_cycles=0.5, dur_cycles=0.25, midi_note=64.0),
    @score.EventV3::default_note(onset_cycles=0.0, dur_cycles=0.25, midi_note=60.0),
  ]
  let sched = @score.HotSwapScheduler::new(make_valid_score(unsorted))
  // Render 2.5 loops (480000 frames) in 512-frame blocks
  let all : Array[@score.DispatchedEvent] = []
  let mut f = 0L
  while f < 480000L {
    let step = if 480000L - f < 512L { (480000L - f).to_int() } else { 512 }
    let chunk = sched.dispatch_block(f, step)
    for i in 0..<chunk.length() {
      all.push(chunk[i])
    }
    f = f + step.to_int64()
  }
  // Pass 0: 4 events, Pass 1: 4 events, Pass 2 [384000, 480000): onset 0.0 (384000) & two at 0.5 (432000) => 11 events
  assert_eq(all.length(), 11)
  // Verify stable tie ordering: index 1 (midi 62) precedes index 2 (midi 64) at frame 48000
  assert_eq(all[0].frame, 0L)
  assert_eq(all[0].event.midi_note, 60.0)
  assert_eq(all[1].frame, 48000L)
  assert_eq(all[1].event_index, 1)
  assert_eq(all[1].event.midi_note, 62.0)
  assert_eq(all[2].frame, 48000L)
  assert_eq(all[2].event_index, 2)
  assert_eq(all[2].event.midi_note, 64.0)
  assert_eq(all[3].frame, 144000L)
  assert_eq(all[4].frame, 192000L)
  assert_eq(all[4].pass, 1L)
  assert_eq(all[8].frame, 384000L)
  assert_eq(all[8].pass, 2L)
}

///|
test "WM-006 extended negative controls: stinger bad curve, empty tracks, inverted intensity, event culling" {
  let bad_stinger_ev : @score.EventV3 = {
    ..@score.EventV3::default_note(onset_cycles=0.0, dur_cycles=0.25),
    automation: [
      {
        target_param: "pan",
        breakpoints: [
          { time_cycles: 0.5, value: 0.2, curve: @score.Linear },
          { time_cycles: 0.1, value: 0.8, curve: @score.Linear },
        ],
      },
    ],
  }
  let bad_graph : @score.AdaptiveGraph = {
    ..@score.AdaptiveGraph::empty(),
    stingers: [
      { id: "bad_st", quant_beats: 1.0, pickup_sec: 0.1, events: [bad_stinger_ev] },
    ],
  }
  let st_res : Result[Unit, @score.ScoreValidationError] = Ok(
    @score.validate_score(make_valid_score([], adaptive=bad_graph)),
  ) catch {
    e => Err(e)
  }
  assert_true(st_res is Err(@score.NonMonotonicAutomation(_)))

  // Empty tracks rejected
  let no_tracks : @score.ScoreV3 = { ..@score.ScoreV3::default(), tracks: [] }
  let tr_res : Result[Unit, @score.ScoreValidationError] = Ok(
    @score.validate_score(no_tracks),
  ) catch {
    e => Err(e)
  }
  assert_true(tr_res is Err(@score.InvalidLimit(_)))

  // Inverted event intensity_min > intensity_max rejected
  let inv_ev : @score.EventV3 = {
    ..@score.EventV3::default_note(onset_cycles=0.0, dur_cycles=0.25),
    intensity_min: 0.8,
    intensity_max: 0.3,
  }
  let inv_res : Result[Unit, @score.ScoreValidationError] = Ok(
    @score.validate_score(make_valid_score([inv_ev])),
  ) catch {
    e => Err(e)
  }
  assert_true(inv_res is Err(@score.OutOfRange(_)))

  // Event intensity predicate & stinger lookup
  let ev_hi : @score.EventV3 = {
    ..@score.EventV3::default_note(onset_cycles=0.0, dur_cycles=0.25),
    intensity_min: 0.4,
    intensity_max: 0.9,
  }
  assert_eq(@score.is_event_active_at_intensity(ev_hi, 0.3), false)
  assert_eq(@score.is_event_active_at_intensity(ev_hi, 0.6), true)
  assert_eq(@score.is_event_active_at_intensity(ev_hi, 0.95), false)
  assert_eq(@score.is_event_active_at_intensity(ev_hi, 0.0 / 0.0), false)

  let ok_graph : @score.AdaptiveGraph = {
    ..@score.AdaptiveGraph::empty(),
    stingers: [{ id: "bell", quant_beats: 2.0, pickup_sec: 0.25, events: [] }],
  }
  assert_true(@score.find_stinger(ok_graph, "bell") is Some(_))
  assert_eq(@score.find_stinger(ok_graph, "missing"), None)

  // WrongGenerationAtOrAfter detection in audit_boundary_partition
  let wrong_after : Array[@score.DispatchedEvent] = [
    {
      generation: 1,
      frame: 96005L,
      pass: 0L,
      event_index: 0,
      event: @score.EventV3::default_note(onset_cycles=1.0, dur_cycles=0.25),
    },
  ]
  assert_eq(
    @score.audit_boundary_partition(wrong_after, 1, 2, 96000L),
    @score.WrongGenerationAtOrAfter(
      frame=96005L,
      expected_gen=2,
      got_gen=1,
    ),
  )
}
