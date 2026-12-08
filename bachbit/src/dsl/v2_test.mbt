///|
test "BB2-015 acceptance: lossless CST roundtrip on full v2 score and malformed v2 buffers" {
  let v2_src =
    #|// BachBit v2 Expressive Showcase
    #|tempo_map { 0: 108, 12: 112 (smooth), 14: 108 -> 82 (exp) }
    #|scale "D minor"
    #|tuning "5limit"
    #|groove "jazz"
    #|kth "baroque"
    #|stage { tape: 0.35, sympathetic_db: -26.0, room_preset: "hall" }
    #|
    #|harmony main {
    #|  prog: "<Dm7 Bbmaj7 Gm7 A7>"
    #|  cadence: "<D D>"
    #|  voicing: "baroque"
    #|  grammar: "period"
    #|}
    #|
    #|motif subj = note("<[a4:mp (f5 e5 d5) c5 bb4. a4-] [d5:mf <{bb4 c5 d5 f5}>]>")
    #|motif ans = subj.diatonic(4).invert("a4").retro()
    #|track lute = arp("0 1 2 3", over: main).s("pluck").body("guitar").exciter("plectrum").coupled().stage("fg")
    #|track org = bass_root(main).s("saw").lpf(ramp(280, 620, bars: 8)).stage("sub")
    #|track pad = chords(main).voicing("baroque").s("supersaw").lpf(sine.rangex(400, 3600).slow(8)).pan(perlin2(4).range(0.25, 0.75)).vintage(0.3).chorus(0.25).stage("bg")
    #|track fug = (subj + ans).s("vibraphone").mod("bell").humanize(timing_ms: 6, vel: 0.08).stage("mid")
    #|
    #|section intro(4) { lute.dyn(mp), org }
    #|section climax(4) { lute.dyn(f), org, pad.cresc(mp, ff), fug.breath(beats: 0.5) }
    #|section coda(2) { lute.over(main.cadence).rit(0.25), org.over(main.cadence), pad.over(main.cadence).dim(f, pp) }
    #|arrange [intro, climax, coda]
    #|
  let parsed = @dsl.parse_cst(v2_src)
  assert_eq(@dsl.cst_print(parsed.root), v2_src)
  assert_eq(parsed.diagnostics.length(), 0)
  // Malformed v2 buffer still preserves exact byte-for-byte lossless roundtrip!
  let broken_v2 =
    #|tempo_map { 0: 108, 12: 112 ->
    #|harmony h { prog: "<Dm7
    #|motif x = note("c4
    #|arrange [intro
    #|
  let parsed_bad = @dsl.parse_cst(broken_v2)
  assert_eq(@dsl.cst_print(parsed_bad.root), broken_v2)
}

///|
test "BB2-015 acceptance: 100% backwards compatibility with v1 .wzr examples" {
  let v1_src =
    #|// Kanal v1 backwards-compat check
    #|tempo 116
    #|bars 4
    #|scale "C minor"
    #|tuning "12edo"
    #|master { ceiling: -1.0, drive: 0.3 }
    #|kick: s("bd ~ bd ~").gain(0.95).orbit(0)
    #|bass: note("<c2 ab1 f1 g1>").s("saw").ftype("ladder").lpf(480).resonance(1.5).gain(0.9).orbit(1)
    #|chords: chord("<Cm7 Abmaj7 Fm7 G7>").s("supersaw").voicing().lpf(2400).room(0.4).rt60(2.8).gain(0.6).orbit(2)
    #|
  let v1_out = @dsl.compile_wzr(v1_src)
  assert_true(v1_out.ok)
  let v2_out = @dsl.compile_wzr_v2(v1_src)
  assert_false(v2_out.has_v2_features)
  assert_eq(v2_out.total_bars, 4)
  assert_eq(v2_out.song.tracks.length(), 3)
  assert_true(v2_out.events.length() >= 16)
  assert_eq(v2_out.tempo_map.default_bpm, 116.0)
}

///|
test "BB2-015 acceptance: full v2 compilation lowers tempo_map, harmony, motifs, sections, signals -> AutoCurve & stage realism" {
  let src =
    #|tempo_map { 0: 108, 6: 112 (smooth), 8: 108 -> 84 (exp) }
    #|scale "D minor"
    #|tuning "5limit"
    #|groove "funk"
    #|kth "baroque"
    #|stage { tape: 0.35, sympathetic_db: -26.0, room_preset: "wood" }
    #|
    #|harmony main {
    #|  prog: "<Dm7 Bbmaj7 Gm7 A7>"
    #|  cadence: "<D D>"
    #|  voicing: "baroque"
    #|}
    #|
    #|motif subj = note("<[a4:pp (f5 e5 d5) c5 bb4. a4-] [d5:mf <{bb4 c5 d5 f5}>]>")
    #|motif ans = subj.transpose(5).retro()
    #|track lute = arp("0 1 2 3", over: main).s("pluck").body("guitar").exciter("plectrum").coupled().stage("fg")
    #|track org = bass_root(main).s("saw").lpf(ramp(280, 620, bars: 8)).wt(tri.range(0.1, 0.8).slow(4)).stage("sub")
    #|track pad = chords(main).voicing("baroque").s("supersaw").lpf(sine.rangex(400, 3800).slow(8)).pan(perlin2(4).range(0.2, 0.8)).vintage(0.3).chorus(0.25).mod("pad").stage("bg")
    #|track lead = (subj + ans).s("vibraphone").fm(saw.range(0.5, 2.5).slow(4)).room(perlin.range(0.2, 0.6).slow(4)).humanize(timing_ms: 6, vel: 0.08).stage("mid")
    #|
    #|section intro(4) { lute.dyn(mp), org }
    #|section climax(4) { lute.dyn(f), org, pad.cresc(mp, ff), lead.breath(beats: 0.5) }
    #|section coda(2) { lute.over(main.cadence).rit(0.25), org.over(main.cadence), pad.over(main.cadence).dim(f, pp) }
    #|arrange [intro, climax, coda]
    #|
  let compiled = @dsl.compile_wzr_v2(src)
  assert_true(compiled.has_v2_features)
  assert_eq(compiled.total_bars, 10)
  assert_true(compiled.total_sec > 18.0)
  assert_eq(compiled.tape_amount, 0.35)
  assert_eq(compiled.sympathetic_db, -26.0)
  assert_eq(compiled.room_preset, "wood")
  assert_eq(compiled.section_arcs.length(), 3)
  assert_eq(compiled.section_arcs[0].name, "intro")
  assert_eq(compiled.section_arcs[1].name, "climax")
  assert_true(compiled.section_arcs[1].is_climax)
  assert_true(compiled.section_arcs[1].pre_breath_beats >= 0.5)
  assert_eq(compiled.section_arcs[2].name, "coda")
  // Verify validated AutoCurves emitted from signals!
  assert_true(compiled.track_curves.length() >= 3)
  let mut total_curves = 0
  for pair in compiled.track_curves {
    for ac in pair.1 {
      total_curves = total_curves + 1
      assert_true(ac.breakpoints.length() >= 2)
      assert_true(ac.breakpoints.length() <= @score.MAX_BREAKPOINTS)
      @score.validate_curve(ac, pair.0)
    }
  }
  assert_true(total_curves >= 5)
  // Verify rich events with stage planes, body/exciter/coupled/vintage/chorus metadata
  assert_true(compiled.events.length() >= 40)
  let mut saw_sub = false
  let mut saw_fg = false
  let mut saw_bg = false
  let mut saw_coupled = false
  let mut saw_body = false
  let mut saw_chorus = false
  for ev in compiled.events {
    if ev.stage_plane == @score.SubDry {
      saw_sub = true
    }
    if ev.stage_plane == @score.Foreground {
      saw_fg = true
    }
    if ev.stage_plane == @score.Background {
      saw_bg = true
    }
    if ev.coupled {
      saw_coupled = true
    }
    if ev.body_preset == "guitar" && ev.exciter_kind == "plectrum" {
      saw_body = true
    }
    if ev.chorus > 0.2 && ev.vintage > 0.2 {
      saw_chorus = true
    }
  }
  assert_true(saw_sub)
  assert_true(saw_fg)
  assert_true(saw_bg)
  assert_true(saw_coupled)
  assert_true(saw_body)
  assert_true(saw_chorus)
}

///|
test "BB2-015 acceptance: OMN sticky dynamics, hairpins, slurs, staccato & ornaments yield expressive range" {
  let src =
    #|tempo 120
    #|bars 2
    #|scale "C major"
    #|melody: note("<[c4:pp d4. (e4 f4 g4) a4^] [<{c4 d4 e4 f4 g4 a4 b4 c5}>]>").s("pluck")
    #|orn: note("c5:mf+tr d5:mp+mord e5:f+turn f5:mf+grace").s("pluck")
    #|
  let compiled = @dsl.compile_wzr_v2(src)
  assert_true(compiled.has_v2_features)
  assert_true(compiled.events.length() >= 20)
  // Check dynamic velocity range >= 0.35
  let mut min_v = 1.0
  let mut max_v = 0.0
  let mut min_dur = 10.0
  let mut max_dur = 0.0
  for ev in compiled.events {
    if ev.velocity < min_v {
      min_v = ev.velocity
    }
    if ev.velocity > max_v {
      max_v = ev.velocity
    }
    if ev.dur_sec < min_dur {
      min_dur = ev.dur_sec
    }
    if ev.dur_sec > max_dur {
      max_dur = ev.dur_sec
    }
  }
  assert_true(max_v - min_v >= 0.35)
  // Staccato vs slurred durations produce clear gate contrast!
  assert_true(max_dur > min_dur * 1.8)
}

///|
test "BB2-015 acceptance: fugue, canon, species counterpoint, generative engines & algebraic combinators" {
  let src =
    #|tempo 108
    #|bars 4
    #|scale "D minor"
    #|harmony h { grammar: "tonnetz", voicing: "jazz" }
    #|fugue bwv { subject: "d4 a4 f4 e4 d4 cs4 d4", voices: 3, answer: "auto", bars: 4, synth: "pluck", body: "felt", stage: "fg" }
    #|canon c1 { subject: "d4 e4 f4 g4", kind: "strict", delay: 1.0, transpose: 0 }
    #|motif cf = note("d4 f4 e4 g4 f4 e4 d4")
    #|track cp = counterpoint(cf, over: h, species: 1, voice: "above").s("marimba")
    #|track pink = pink_melody(bars: 4, alpha: 1.0, seed: 7, over: h).s("vibraphone").every(2, rev).off(0.25, transpose(7))
    #|track lsys_t = lsys(axiom: "A", depth: 2, seed: 5, over: h).s("pluck").whenmod(4, 2, fast(2))
    #|track ora = oracle(seed_motif: cf, bars: 4, min_lrs: 1, seed: 9).s("tzfm").chunk(4, rev)
    #|track sv = sieve("3@0 | 5@2", bars: 4, over: h).s("bell").jux(rev)
    #|track tnz = tonnetz_arch(bars: 4, seed: 3).s("supersaw")
    #|track par_t = (cf | cf.transpose(7)).s("saw")
    #|
  let compiled = @dsl.compile_wzr_v2(src)
  assert_true(compiled.has_v2_features)
  assert_true(compiled.events.length() >= 80)
}

///|
test "BB2-015 negative control: W0015 CyclicReference rejects cyclic motif bindings" {
  let cyclic =
    #|tempo 120
    #|bars 4
    #|motif a = b
    #|motif b = a
    #|track t = a
    #|
  let mut caught_cycle = false
  try {
    let _ = @dsl.compile_wzr_v2(cyclic)
  } catch {
    @dsl.CyclicBinding(name~, cycle~, span~) => {
      caught_cycle = true
      assert_true(name == "a" || name == "b")
      assert_true(cycle.length() >= 3)
      assert_true(span.end > span.start)
    }
    _ => fail("expected CyclicBinding")
  }
  assert_true(caught_cycle)
}

///|
test "BB2-015 negative control: W0020 InvalidSignalRange rejects lo <= 0 in rangex" {
  let bad_sig =
    #|tempo 120
    #|bars 4
    #|pad: note("c4 e4 g4").s("supersaw").lpf(sine.rangex(0, 4200).slow(8))
    #|
  let mut caught_sig = false
  try {
    let _ = @dsl.compile_wzr_v2(bad_sig)
  } catch {
    @dsl.InvalidSignal(message~, span~) => {
      caught_sig = true
      assert_true(message.contains("rangex"))
      assert_true(span.end > span.start)
    }
    _ => fail("expected InvalidSignal")
  }
  assert_true(caught_sig)
}

///|
test "BB2-015 negative control: exponential motif DAG bomb and trill flood halt with FuelLimitExceeded" {
  let dag_bomb =
    #|tempo 120
    #|bars 4
    #|motif m17 = note("c4 d4")
    #|motif m16 = m17 + m17
    #|motif m15 = m16 + m16
    #|motif m14 = m15 + m15
    #|motif m13 = m14 + m14
    #|motif m12 = m13 + m13
    #|motif m11 = m12 + m12
    #|motif m10 = m11 + m11
    #|motif m9 = m10 + m10
    #|motif m8 = m9 + m9
    #|motif m7 = m8 + m8
    #|motif m6 = m7 + m7
    #|motif m5 = m6 + m6
    #|motif m4 = m5 + m5
    #|motif m3 = m4 + m4
    #|motif m2 = m3 + m3
    #|motif m1 = m2 + m2
    #|motif m0 = m1 + m1
    #|track boom = m0
    #|
  let mut dag_caught = false
  try {
    let _ = @dsl.compile_wzr_v2(dag_bomb)
  } catch {
    @dsl.FuelLimitExceeded(used~, limit~, ..) => {
      dag_caught = true
      assert_eq(limit, @dsl.DEFAULT_V2_FUEL_LIMIT)
      assert_true(used <= limit)
    }
    _ => fail("expected FuelLimitExceeded on DAG bomb")
  }
  assert_true(dag_caught)
  // Trill ornament bomb exceeding fuel/ornament cap
  let trill_bomb =
    #|tempo 120
    #|bars 4
    #|track trills = note("c5:tr*2000").s("pluck")
    #|
  let mut trill_caught = false
  try {
    let _ = @dsl.compile_wzr_v2(trill_bomb)
  } catch {
    @dsl.FuelLimitExceeded(used~, limit~, ..) => {
      trill_caught = true
      assert_true(used <= limit)
    }
    _ => fail("expected FuelLimitExceeded on trill bomb")
  }
  assert_true(trill_caught)
}

///|
test "BB2-015 negative control: unknown motif, harmony, section and invalid dynamic mark emit W0016..W0019" {
  let bad_refs =
    #|tempo 120
    #|bars 4
    #|track t1 = missing_motif
    #|track t2 = arp("0 1 2", over: missing_harmony)
    #|track t3 = note("c4:bogusdyn").s("pluck")
    #|section s1(4) { t1 }
    #|arrange [s1, missing_section]
    #|
  let mut saw_w16 = false
  let mut saw_w17 = false
  let mut saw_w18 = false
  let mut saw_w19 = false
  try {
    let _ = @dsl.compile_wzr_v2(bad_refs)
  } catch {
    @dsl.CompileFailed(diagnostics~, ..) =>
      for d in diagnostics {
        if d.code == @dsl.UnknownMotif && d.code.code_str() == "W0016" {
          saw_w16 = true
        }
        if d.code == @dsl.UnknownHarmony && d.code.code_str() == "W0017" {
          saw_w17 = true
        }
        if d.code == @dsl.UnknownSection && d.code.code_str() == "W0018" {
          saw_w18 = true
        }
        if d.code == @dsl.InvalidDynamicMark && d.code.code_str() == "W0019" {
          saw_w19 = true
        }
      }
    _ => fail("expected CompileFailed with W0016..W0019")
  }
  assert_true(saw_w16)
  assert_true(saw_w17)
  assert_true(saw_w18)
  assert_true(saw_w19)
}

///|
test "BB2-015 acceptance: env() pwl curves, crab/mirror canon, 4th-species counterpoint & ritardando timing expansion" {
  let src =
    #|tempo 120
    #|bars 4
    #|scale "D minor"
    #|// Preserve this comment through bidirectional lens edits
    #|harmony h { prog: "<Dm7 Gm7 A7 Dm7>", voicing: "open" }
    #|let base_line = note("d4 f4 a4 g4 f4 e4 d4")
    #|canon crab_c { subject: "d4 e4 f4 g4", kind: "crab", delay: 1.0, transpose: 0 }
    #|canon mir_c { subject: "d4 e4 f4 g4", kind: "mirror", delay: 0.5, transpose: -2 }
    #|track sp4 = counterpoint(base_line, over: h, species: 4, voice: "below").s("cello").body("cello").exciter("bow")
    #|track env_pad = chords(h).s("supersaw").lpf(env([(0, 400), (2, 3200), (4, 900)], curve: "smooth")).rit(0.30)
    #|
  assert_eq(@dsl.cst_print(@dsl.parse_cst(src).root), src)
  let compiled = @dsl.compile_wzr_v2(src)
  assert_true(compiled.has_v2_features)
  assert_true(compiled.events.length() >= 30)
  let mut saw_env_curve = false
  for pair in compiled.track_curves {
    for ac in pair.1 {
      if ac.target_param == "cutoff_hz" && ac.breakpoints.length() == 3 {
        saw_env_curve = true
        @score.validate_curve(ac, pair.0)
      }
    }
  }
  assert_true(saw_env_curve)
  // Verify bidirectional lens still rewrites `.lpf(...)` cleanly while keeping comments intact
  let lens_src = "// header\ntempo 120\nbars 4\nlead: note(\"d4 f4\").s(\"saw\").lpf(800) // keep me\n"
  guard @dsl.update_track_control(lens_src, "lead", "lpf", "1600") is Some(ed) else {
    fail("expected lens edit")
  }
  let patched = @dsl.apply_text_edit(lens_src, ed)
  assert_true(patched.contains("// header"))
  assert_true(patched.contains(".lpf(1600) // keep me"))
  assert_eq(@dsl.cst_print(@dsl.parse_cst(patched).root), patched)
}
