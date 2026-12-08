///|
test "WM-019 acceptance: multi-track .wzr compilation with headers, mini-notation, chords, intensity, effects & live spans" {
  let src =
    #|// Kanal Neon (.wzr)
    #|tempo 124
    #|bars 4
    #|scale "C minor"
    #|tuning "12edo"
    #|master { ceiling: -1.0, drive: 0.2 }
    #|
    #|kick: s("bd*4").gain(0.9).orbit(0).cut(1).drive(0.3)
    #|bass: note("<c2 g1 a1 f1>").s("saw").lpf(600).hpf(35).resonance(2.5).ftype("ladder").duck(0.6).during(0, 4).intensity(0.3, 1.0)
    #|pad: chord("<Cm9 Gm7 Abmaj9 G7>").voicing().s("supersaw").detune(12).attack(0.2).decay(0.4).sustain(0.7).release(0.6).room(0.45).rt60(2.8).delay(0.25).delayfb(0.4).pan(0.5)
    #|bell: note("c5 e5 g5").s("sine").fm(2.5).fmh(3.0).fast(2).slow(1).rev().euclid(3, 8).every(2, rev)
    #|
  let out = @dsl.compile_wzr(src)
  assert_true(out.ok)
  assert_eq(out.diagnostics.length(), 0)
  assert_true(out.fuel_used > 0 && out.fuel_used < out.fuel_limit)
  guard out.program is Some(prog) else { fail("expected compiled program") }
  assert_eq(prog.header.tempo, 124.0)
  assert_eq(prog.header.bars, 4)
  assert_eq(prog.header.scale, "C minor")
  assert_eq(prog.header.tuning, "12edo")
  assert_eq(prog.header.master.ceiling_db, -1.0)
  assert_eq(prog.header.master.drive, 0.2)
  assert_eq(prog.tracks.length(), 4)
  // Verify kick track: 4 bars * 4 hits = 16 events
  let kick = prog.tracks[0]
  assert_eq(kick.name, "kick")
  assert_eq(kick.events.length(), 16)
  assert_eq(kick.params.gain, 0.9)
  assert_eq(kick.params.orbit, 0)
  assert_eq(kick.params.cut, 1)
  assert_eq(kick.params.drive, 0.3)
  // Verify bass track: <c2 g1 a1 f1> cycles across 4 bars = 4 events
  let bass = prog.tracks[1]
  assert_eq(bass.name, "bass")
  assert_eq(bass.events.length(), 4)
  assert_eq(bass.events[0].value, "c2")
  assert_eq(bass.events[1].value, "g1")
  assert_eq(bass.events[2].value, "a1")
  assert_eq(bass.events[3].value, "f1")
  assert_eq(bass.params.sound, "saw")
  assert_eq(bass.params.lpf, 600.0)
  assert_eq(bass.params.hpf, 35.0)
  assert_eq(bass.params.resonance, 2.5)
  assert_eq(bass.params.ftype, "ladder")
  assert_eq(bass.params.duck, 0.6)
  assert_eq(bass.params.during_start, 0.0)
  assert_eq(bass.params.during_end, 4.0)
  assert_eq(bass.params.intensity_min, 0.3)
  assert_eq(bass.params.intensity_max, 1.0)
  // Verify pad track chord voicing + ADSR + FX
  let pad = prog.tracks[2]
  assert_true(pad.params.voicing)
  assert_eq(pad.params.detune, 12.0)
  assert_eq(pad.params.room, 0.45)
  assert_eq(pad.params.rt60, 2.8)
  assert_eq(pad.params.delay, 0.25)
  assert_eq(pad.params.delayfb, 0.4)
  // Verify bell track euclid(3,8) over 4 bars = 12 events
  let bell = prog.tracks[3]
  assert_eq(bell.events.length(), 12)
  assert_eq(bell.params.fm, 2.5)
  assert_eq(bell.params.fmh, 3.0)
  // Verify LiveSpanTable points directly back to source tokens
  assert_true(prog.span_table.spans.length() > 0)
  let first_kick_span = kick.events[0].source_span
  assert_eq(@dsl.slice_span(src, first_kick_span), "bd")
  let first_bass_span = bass.events[0].source_span
  assert_eq(@dsl.slice_span(src, first_bass_span), "c2")
}

///|
test "WM-019 negative control: adversarial repetition exceeds fuel budget and halts with FuelExhausted" {
  let adversarial_repeat = "tempo 120\nbars 4\nboom: s(\"bd*999999\").gain(0.5)\n"
  let out1 = @dsl.compile_wzr(adversarial_repeat, fuel_limit=500)
  assert_false(out1.ok)
  assert_eq(out1.program, None)
  assert_true(out1.diagnostics.length() >= 1)
  let mut saw_fuel = false
  for d in out1.diagnostics {
    if d.code == @dsl.FuelExhausted {
      saw_fuel = true
      assert_eq(d.code.code_str(), "W0010")
    }
  }
  assert_true(saw_fuel)
  assert_true(out1.fuel_used <= 500)
  // Nested multiplicative repetition bomb
  let nested_bomb = "bars 4\nbomb: s(\"[[bd*40]*40]*40\")\n"
  let out2 = @dsl.compile_wzr(nested_bomb, fuel_limit=1000)
  assert_false(out2.ok)
  assert_eq(out2.program, None)
  assert_true(out2.diagnostics.iter().any(d => d.code == @dsl.FuelExhausted))
  // Chained .fast amplification bomb
  let fast_bomb = "bars 4\nfastbomb: s(\"bd*8\").fast(32).fast(32)\n"
  let out3 = @dsl.compile_wzr(fast_bomb, fuel_limit=800)
  assert_false(out3.ok)
  assert_eq(out3.program, None)
  assert_true(out3.diagnostics.iter().any(d => d.code == @dsl.FuelExhausted))
}

///|
test "WM-020 acceptance: typo control emits span, canonical code & Levenshtein fix while retaining active score" {
  let good =
    #|tempo 124
    #|bars 4
    #|kick: s("bd*4").gain(0.9)
    #|bass: note("<c2 g1 a1 f1>").s("saw").lpf(600)
    #|
  let session = @dsl.LiveSession::new(good)
  assert_eq(session.generation(), 1)
  guard session.active_program() is Some(initial_prog) else {
    fail("initial session should hold valid compiled program")
  }
  let rev1 = session.current_rev()
  // Introduce typo control `.lfp(600)` (transposed letters of `lpf`)
  let broken =
    #|tempo 124
    #|bars 4
    #|kick: s("bd*4").gain(0.9)
    #|bass: note("<c2 g1 a1 f1>").s("saw").lfp(600)
    #|
  let res = session.apply_edit(rev1, broken)
  assert_true(res.accepted)
  assert_false(res.compiled_ok)
  // Active score & generation MUST remain unchanged!
  assert_eq(res.generation, 1)
  assert_eq(session.generation(), 1)
  assert_eq(session.active_program(), Some(initial_prog))
  // Structured diagnostic checks: exact byte span, canonical code, Levenshtein MachineApplicable fix
  assert_true(res.diagnostics.length() >= 1)
  let d = res.diagnostics[0]
  assert_eq(d.code, @dsl.UnknownControl)
  assert_eq(d.code.code_str(), "W0005")
  assert_eq(@dsl.slice_span(broken, d.primary_span), "lfp")
  assert_true(d.fixes.length() >= 1)
  let fix = d.fixes[0]
  assert_eq(fix.applicability, @dsl.MachineApplicable)
  assert_eq(fix.edits.length(), 1)
  assert_eq(fix.edits[0].replacement, "lpf")
  // Applying the MachineApplicable fix heals the live session and advances generation to 2!
  let rev2 = session.current_rev()
  let healed = session.apply_suggested_fix(rev2, fix)
  assert_true(healed.accepted)
  assert_true(healed.compiled_ok)
  assert_eq(healed.generation, 2)
  assert_eq(healed.diagnostics.length(), 0)
  assert_eq(session.current_source(), good)
}

///|
test "WM-020 negative control: syntax error never clears live score slot" {
  let valid = "tempo 120\nbars 2\nkick: s(\"bd*4\").gain(0.8)\n"
  let session = @dsl.LiveSession::new(valid)
  let orig_prog = session.active_program()
  assert_true(orig_prog is Some(_))
  assert_eq(session.generation(), 1)
  // Apply syntax error (unclosed string and missing paren)
  let syntax_broken = "tempo 120\nbars 2\nkick: s(\"bd*4).gain(0.8\n"
  let res = session.apply_edit(session.current_rev(), syntax_broken)
  assert_true(res.accepted)
  assert_false(res.compiled_ok)
  assert_true(res.diagnostics.length() >= 1)
  // Negative-control retention assertion: clearing the score slot MUST fail retention
  let retained = session.active_program()
  assert_true(retained is Some(_))
  assert_eq(retained, orig_prog)
  assert_eq(session.generation(), 1)
  let cleared : @dsl.CompiledProgram? = None
  assert_false(cleared == orig_prog)
}

///|
test "LiveSession optimistic concurrency CAS rejects stale doc_rev" {
  let v1 = "tempo 120\nbars 4\nkick: s(\"bd*4\").gain(0.8)\n"
  let v2 = "tempo 128\nbars 4\nkick: s(\"bd*4\").gain(0.9)\n"
  let session = @dsl.LiveSession::new(v1)
  let rev1 = session.current_rev()
  let ok_edit = session.apply_edit(rev1, v2)
  assert_true(ok_edit.accepted)
  assert_true(ok_edit.compiled_ok)
  assert_eq(session.generation(), 2)
  let rev2 = session.current_rev()
  assert_true(rev1 != rev2)
  // Attempt another edit using stale rev1 -> rejected with StaleRevision
  let stale_res = session.apply_edit(rev1, "tempo 90\nkick: s(\"bd\")\n")
  assert_false(stale_res.accepted)
  assert_false(stale_res.compiled_ok)
  assert_eq(stale_res.doc_rev, rev2)
  assert_eq(stale_res.generation, 2)
  assert_eq(session.current_source(), v2)
  assert_eq(stale_res.diagnostics.length(), 1)
  assert_eq(stale_res.diagnostics[0].code, @dsl.StaleRevision)
  assert_eq(stale_res.diagnostics[0].code.code_str(), "W0011")
}

///|
test "bidirectional CST lens updates existing and absent controls while preserving comments and sibling tracks" {
  let src =
    #|// Song header comment
    #|tempo 124
    #|bars 4
    #|/* Keep kick punchy */
    #|kick: s("bd*4").gain(0.9).orbit(0) // drum bus
    #|bass: note("<c2 g1 a1 f1>").s("saw").lpf(600).duck(0.6) // sub bass
    #|
  // 1. Update existing `.lpf(600)` on bass -> `1200`
  guard @dsl.update_track_control(src, "bass", "lpf", "1200") is Some(edit1) else {
    fail("expected edit for bass.lpf")
  }
  let after1 = @dsl.apply_text_edit(src, edit1)
  assert_eq(@dsl.read_track_control(after1, "bass", "lpf"), Some("1200"))
  // Verify comments and sibling kick line are untouched byte-for-byte
  assert_true(after1.contains("// Song header comment"))
  assert_true(after1.contains("/* Keep kick punchy */"))
  assert_true(after1.contains("kick: s(\"bd*4\").gain(0.9).orbit(0) // drum bus"))
  assert_true(after1.contains("bass: note(\"<c2 g1 a1 f1>\").s(\"saw\").lpf(1200).duck(0.6) // sub bass"))
  assert_true(@dsl.compile_wzr(after1).ok)
  // 2. Insert absent `.room(0.35)` on kick strictly before trailing inline comment `// drum bus`
  guard @dsl.update_track_control(after1, "kick", "room", "0.35") is Some(edit2) else {
    fail("expected insert edit for kick.room")
  }
  let after2 = @dsl.apply_text_edit(after1, edit2)
  assert_true(
    after2.contains("kick: s(\"bd*4\").gain(0.9).orbit(0).room(0.35) // drum bus"),
  )
  assert_eq(@dsl.read_track_control(after2, "kick", "room"), Some("0.35"))
  assert_true(@dsl.compile_wzr(after2).ok)
  // 3. GetPut law: writing current value returns identity edit
  guard @dsl.update_track_control(after2, "bass", "lpf", "1200") is Some(noop_edit) else {
    fail("expected GetPut edit")
  }
  assert_eq(@dsl.apply_text_edit(after2, noop_edit), after2)
  // 4. PutPut law: sequential puts equal final put directly
  guard @dsl.update_track_control(src, "bass", "lpf", "900") is Some(e_a) else {
    fail("expected e_a")
  }
  let mid = @dsl.apply_text_edit(src, e_a)
  guard @dsl.update_track_control(mid, "bass", "lpf", "1450") is Some(e_b) else {
    fail("expected e_b")
  }
  guard @dsl.update_track_control(src, "bass", "lpf", "1450") is Some(e_direct) else {
    fail("expected e_direct")
  }
  assert_eq(@dsl.apply_text_edit(mid, e_b), @dsl.apply_text_edit(src, e_direct))
  // 5. Unknown track or unknown control returns None cleanly
  assert_eq(@dsl.update_track_control(src, "nonexistent", "lpf", "500"), None)
  assert_eq(@dsl.update_track_control(src, "bass", "not_a_control", "500"), None)
}

///|
test "schema bounds validation emits MachineApplicable clamp and enum fixes" {
  let bad =
    #|tempo 120
    #|bars 2
    #|lead: note("c4 e4").s("saw").lpf(90000).ftype("laddre")
    #|
  let out = @dsl.compile_wzr(bad)
  assert_false(out.ok)
  assert_eq(out.diagnostics.length(), 2)
  assert_eq(out.diagnostics[0].code, @dsl.ControlOutOfRange)
  assert_eq(out.diagnostics[0].fixes[0].applicability, @dsl.MachineApplicable)
  assert_eq(out.diagnostics[1].code, @dsl.InvalidArgument)
  assert_eq(out.diagnostics[1].fixes[0].applicability, @dsl.MachineApplicable)
  // Apply both MachineApplicable fixes simultaneously
  let edits : Array[@dsl.TextEdit] = [
    out.diagnostics[0].fixes[0].edits[0],
    out.diagnostics[1].fixes[0].edits[0],
  ]
  let fixed = @dsl.apply_text_edits(bad, edits)
  let out_fixed = @dsl.compile_wzr(fixed)
  assert_true(out_fixed.ok)
  guard out_fixed.program is Some(p) else { fail("expected fixed program") }
  assert_eq(p.tracks[0].params.lpf, 20000.0)
  assert_eq(p.tracks[0].params.ftype, "ladder")
}

///|
test "LiveSpanTable monotonic remap shifts untouched spans and invalidates intersected spans" {
  let src = "tempo 120\nbars 1\nkick: s(\"bd sd\")\n"
  let out = @dsl.compile_wzr(src)
  assert_true(out.ok)
  guard out.program is Some(prog) else { fail("expected program") }
  assert_eq(prog.span_table.spans.length(), 2)
  let bd_span = prog.span_table.spans[0].span
  let sd_span = prog.span_table.spans[1].span
  assert_eq(@dsl.slice_span(src, bd_span), "bd")
  assert_eq(@dsl.slice_span(src, sd_span), "sd")
  // Insert 10 bytes BEFORE both spans (inside header)
  let edit_before : @dsl.TextEdit = {
    span: @dsl.TextSpan::new(0, 0),
    replacement: "// header\n",
  }
  let shifted_src = @dsl.apply_text_edit(src, edit_before)
  let shifted_table = @dsl.remap_live_spans(prog.span_table, edit_before)
  assert_true(shifted_table.spans[0].valid)
  assert_true(shifted_table.spans[1].valid)
  assert_eq(@dsl.slice_span(shifted_src, shifted_table.spans[0].span), "bd")
  assert_eq(@dsl.slice_span(shifted_src, shifted_table.spans[1].span), "sd")
  // Now edit INSIDE `bd` span -> invalidates span 0, shifts span 1 monotonically!
  let edit_inside : @dsl.TextEdit = {
    span: shifted_table.spans[0].span,
    replacement: "kick808",
  }
  let src2 = @dsl.apply_text_edit(shifted_src, edit_inside)
  let table2 = @dsl.remap_live_spans(shifted_table, edit_inside)
  assert_false(table2.spans[0].valid)
  assert_true(table2.spans[1].valid)
  assert_eq(@dsl.slice_span(src2, table2.spans[1].span), "sd")
}

///|
test "mini-notation polyphony, sample indices, inline euclid, during gating, stack, bare decimals & multi-line chains" {
  let src =
    #|tempo 130
    #|bars 4
    #|master { ceiling: -1.5, drive: .25 }
    #|// Multi-line chain with inline comments
    #|drums: stack(s("bd(3,8)"), s("~ sd:2"))
    #|  .gain(.75)
    #|  .during(1, 3)
    #|chords: note("[c3,e3,g3] ~ [f3,a3,c4] ~")
    #|  .s("pad")
    #|  .cutoff(1200)
    #|
  let parsed = @dsl.parse_cst(src)
  assert_eq(@dsl.cst_print(parsed.root), src)
  let out = @dsl.compile_wzr(src)
  assert_true(out.ok)
  guard out.program is Some(prog) else { fail("expected compiled program") }
  assert_eq(prog.header.master.drive, 0.25)
  let drums = prog.tracks[0]
  assert_eq(drums.params.gain, 0.75)
  // Gated to bars [1, 3): 2 bars * (3 euclid kicks + 1 snare) = 8 events
  assert_eq(drums.events.length(), 8)
  for ev in drums.events {
    assert_true(ev.bar_start >= 1.0 && ev.bar_start < 3.0)
  }
  let mut saw_sd2 = false
  for ev in drums.events {
    if ev.value == "sd" && ev.sample_index == 2 {
      saw_sd2 = true
    }
  }
  assert_true(saw_sd2)
  // Polyphonic chords: 2 triads per bar * 4 bars = 24 note events
  let chords = prog.tracks[1]
  assert_eq(chords.events.length(), 24)
  assert_eq(chords.params.lpf, 1200.0)
  // Lens alias lookup: updating `lpf` rewrites `.cutoff(1200)` in place
  guard @dsl.update_track_control(src, "chords", "lpf", "1800") is Some(ed) else {
    fail("expected alias lens edit")
  }
  let edited = @dsl.apply_text_edit(src, ed)
  assert_true(edited.contains(".cutoff(1800)"))
  assert_eq(@dsl.read_track_control(edited, "chords", "lpf"), Some("1800"))
  assert_true(@dsl.compile_wzr(edited).ok)
}

///|
test "lossless CST round-trip invariant holds on valid, commented, and malformed .wzr buffers" {
  let buffers = [
    "",
    "   \n// only comments\n/* block */\n",
    "tempo 124\nbars 4\nkick: s(\"bd*4\").gain(0.9)\n",
    "bad_directive 42\nkick: s(\"unterminated\nbass: note(\"c2\").lpf(\n",
  ]
  for buf in buffers {
    let res = @dsl.parse_cst(buf)
    assert_eq(@dsl.cst_print(res.root), buf)
  }
}
