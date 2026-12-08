///|
fn r(n : Int, d : Int) -> @time.Rat {
  @time.Rat::of_int(n, d) catch {
    _ => @time.Rat::zero()
  }
}

///|
test "BB2-001 six PTM algebraic laws (tempo, transpose, monoid, interchange, involutions, cut/remove)" {
  let q = r(1, 4)
  let h = r(1, 2)
  let m1 : @music.Music[Int] = @music.line([@music.Note(q, 60), @music.Note(q, 62)])
  let m2 : @music.Music[Int] = @music.line([@music.Note(q, 64), @music.Note(q, 65)])
  let m3 : @music.Music[Int] = @music.Note(h, 55)
  let m4 : @music.Music[Int] = @music.line([@music.Note(q, 57), @music.Note(q, 59)])
  // Law 1: Tempo multiplicativity & distributivity over Seq and Par.
  let t1 = r(3, 2)
  let t2 = r(2, 1)
  assert_true(
    @music.same_performance(
      @music.Modify(@music.Tempo(t1), @music.Modify(@music.Tempo(t2), m1)),
      @music.Modify(@music.Tempo(t1 * t2), m1),
    ),
  )
  assert_true(
    @music.same_performance(
      @music.Modify(@music.Tempo(t1), @music.Seq(m1, m2)),
      @music.Seq(
        @music.Modify(@music.Tempo(t1), m1),
        @music.Modify(@music.Tempo(t1), m2),
      ),
    ),
  )
  assert_true(
    @music.same_performance(
      @music.Modify(@music.Tempo(t1), @music.Par(m1, m3)),
      @music.Par(
        @music.Modify(@music.Tempo(t1), m1),
        @music.Modify(@music.Tempo(t1), m3),
      ),
    ),
  )
  // Law 2: Transpose additivity & distributivity + DiatonicTranspose/KeySig.
  assert_true(
    @music.same_performance(
      @music.Modify(@music.Transpose(3), @music.Modify(@music.Transpose(4), m1)),
      @music.Modify(@music.Transpose(7), m1),
    ),
  )
  assert_true(
    @music.same_performance(
      @music.Modify(@music.Transpose(5), @music.Seq(m1, m2)),
      @music.Seq(
        @music.Modify(@music.Transpose(5), m1),
        @music.Modify(@music.Transpose(5), m2),
      ),
    ),
  )
  assert_true(
    @music.same_performance(
      @music.Modify(@music.Transpose(-2), @music.Par(m1, m3)),
      @music.Par(
        @music.Modify(@music.Transpose(-2), m1),
        @music.Modify(@music.Transpose(-2), m3),
      ),
    ),
  )
  let dia_evs = @music.perform_music(
    @music.Modify(
      @music.KeySig(0, @music.Major),
      @music.Modify(@music.DiatonicTranspose(2), @music.Note(q, 60)),
    ),
  )
  assert_eq(dia_evs.length(), 1)
  assert_eq(dia_evs[0].pitch, 64)
  // Law 3: Monoid identities and associativity for Seq and Par with Rest(0).
  let z : @music.Music[Int] = @music.Rest(@time.Rat::zero())
  assert_true(@music.same_performance(@music.Seq(z, m1), m1))
  assert_true(@music.same_performance(@music.Seq(m1, z), m1))
  assert_true(@music.same_performance(@music.Par(z, m1), m1))
  assert_true(@music.same_performance(@music.Par(m1, z), m1))
  assert_true(
    @music.same_performance(
      @music.Seq(@music.Seq(m1, m2), m4),
      @music.Seq(m1, @music.Seq(m2, m4)),
    ),
  )
  assert_true(@music.same_performance(@music.Par(m1, m3), @music.Par(m3, m1)))
  // Law 4: Duration-matched interchange law (dur(m1) == dur(m3) == 1/2).
  assert_eq(@music.dur(m1), @music.dur(m3))
  assert_true(
    @music.same_performance(
      @music.Par(@music.Seq(m1, m2), @music.Seq(m3, m4)),
      @music.Seq(@music.Par(m1, m3), @music.Par(m2, m4)),
    ),
  )
  // Law 5: Involutions for retro (uneven Par!), invert_chromatic/invert_at, invert_diatonic.
  let uneven = @music.Par(@music.Seq(m1, m2), m3) // dur 1 vs dur 1/2
  assert_true(@music.same_performance(@music.retro(@music.retro(uneven)), uneven))
  let transposed = @music.Modify(@music.Transpose(3), @music.Seq(m1, m2))
  assert_true(
    @music.same_performance(
      @music.invert_at(64, @music.invert_at(64, transposed)),
      transposed,
    ),
  )
  let diatonic_phrase = @music.Modify(
    @music.DiatonicTranspose(1),
    @music.line([@music.Note(q, 60), @music.Note(q, 62), @music.Note(q, 64), @music.Note(q, 67)]),
  )
  assert_true(
    @music.same_performance(
      @music.invert_diatonic(
        64,
        0,
        @music.Major,
        @music.invert_diatonic(64, 0, @music.Major, diatonic_phrase),
      ),
      diatonic_phrase,
    ),
  )
  // Law 6: cut, remove, remove_zeros, par_trunc, rep, m_map, m_fold.
  let phrase = @music.Seq(m1, m2) // dur = 1
  let cut_d = r(3, 8)
  assert_eq(@music.dur(@music.cut(cut_d, phrase)), cut_d)
  assert_eq(@music.dur(@music.remove(cut_d, phrase)), @time.Rat::one() - cut_d)
  // On a note boundary (1/2), cut + remove reconstructs the exact phrase; mid-note preserves total duration.
  assert_eq(
    @music.dur(@music.Seq(@music.cut(cut_d, phrase), @music.remove(cut_d, phrase))),
    @music.dur(phrase),
  )
  assert_true(
    @music.same_performance(
      @music.Seq(@music.cut(h, phrase), @music.remove(h, phrase)),
      phrase,
    ),
  )
  let dirty = @music.Seq(
    @music.Rest(@time.Rat::zero()),
    @music.Par(@music.Note(@time.Rat::zero(), 60), phrase),
  )
  assert_true(@music.same_performance(@music.remove_zeros(dirty), phrase))
  assert_eq(@music.dur(@music.par_trunc(phrase, m3)), h)
  let mapped = @music.m_map(p => p + 12, m1)
  assert_true(
    @music.same_performance(mapped, @music.Modify(@music.Transpose(12), m1)),
  )
  let note_count = @music.m_fold(
    (_, _) => 1,
    _ => 0,
    (a, b) => a + b,
    (a, b) => a + b,
    (_, x) => x,
    phrase,
  )
  assert_eq(note_count, 4)
  let fractal = @music.rep(
    m => @music.Modify(@music.Transpose(2), m),
    m => @music.offset(q, m),
    3,
    @music.Note(q, 60),
  )
  assert_eq(@music.perform_music(fractal).length(), 3)
}

///|
test "BB2-001 quadratic rubato Ritardando(0.25) and Accelerando(0.30) gaplessness & total duration" {
  let q = r(1, 4)
  let base = @music.line([
    @music.Note(q, 60),
    @music.Note(q, 62),
    @music.Note(q, 64),
    @music.Note(q, 65),
  ])
  let orig_dur = @music.dur(base) // 1
  assert_eq(orig_dur, @time.Rat::one())
  // Ritardando(0.25): total stretched duration == 1.25 * D == 5/4
  let rit = @music.Modify(
    @music.Phrase([@music.Tmp(@music.Ritardando(0.25))]),
    base,
  )
  let (rit_evs, rit_total) = @music.perform_music_checked(rit)
  assert_eq(rit_evs.length(), 4)
  assert_eq(rit_total, r(5, 4))
  let mut prev_end = @time.Rat::zero()
  for i in 0..<rit_evs.length() {
    assert_true(rit_evs[i].dur > @time.Rat::zero())
    assert_eq(rit_evs[i].onset, prev_end)
    prev_end = rit_evs[i].onset + rit_evs[i].dur
    if i > 0 {
      // Ritardando strictly lengthens later equal notes.
      assert_true(rit_evs[i].dur > rit_evs[i - 1].dur)
    }
  }
  assert_eq(prev_end, rit_total)
  // Accelerando(0.30): x = -0.30 -> total stretched duration == 0.70 * D == 7/10
  let acc = @music.Modify(
    @music.Phrase([@music.Tmp(@music.Accelerando(0.30))]),
    base,
  )
  let (acc_evs, acc_total) = @music.perform_music_checked(acc)
  assert_eq(acc_evs.length(), 4)
  assert_eq(acc_total, r(7, 10))
  prev_end = @time.Rat::zero()
  for i in 0..<acc_evs.length() {
    assert_true(acc_evs[i].dur > @time.Rat::zero())
    assert_eq(acc_evs[i].onset, prev_end)
    prev_end = acc_evs[i].onset + acc_evs[i].dur
    if i > 0 {
      // Accelerando strictly shortens later equal notes.
      assert_true(acc_evs[i].dur < acc_evs[i - 1].dur)
    }
  }
  assert_eq(prev_end, acc_total)
}

///|
test "BB2-001 negative controls: x <= -0.5 refused/clamped and rest-only phrase safe" {
  let q = r(1, 4)
  let one = @time.Rat::one()
  // Direct stretch_event rejects x = -0.5 and x = -0.8
  let res_boundary : Result[(@time.Rat, @time.Rat), @music.PtmError] = try Ok(
    @music.stretch_event(@time.Rat::zero(), q, one, -0.5),
  ) catch {
    e => Err(e)
  }
  match res_boundary {
    Err(@music.InvalidStretch(..)) => ()
    _ => fail("expected InvalidStretch for x == -0.5")
  }
  let res_adv : Result[(@time.Rat, @time.Rat), @music.PtmError] = try Ok(
    @music.stretch_event(r(3, 4), q, one, -0.8),
  ) catch {
    e => Err(e)
  }
  match res_adv {
    Err(@music.InvalidStretch(..)) => ()
    _ => fail("expected InvalidStretch for x == -0.8")
  }
  // Strict checked evaluator rejects Accelerando(0.6) (x = -0.6 <= -0.5)
  let bad_accel = @music.Modify(
    @music.Phrase([@music.Tmp(@music.Accelerando(0.6))]),
    @music.line([@music.Note(q, 60), @music.Note(q, 64)]),
  )
  let checked_res : Result[(Array[@music.PerfEvent], @time.Rat), @music.PtmError] = try Ok(
    @music.perform_music_checked(bad_accel),
  ) catch {
    e => Err(e)
  }
  match checked_res {
    Err(@music.InvalidStretch(..)) => ()
    _ => fail("expected InvalidStretch from perform_music_checked")
  }
  // Clamped perform_music never yields zero or negative durations and preserves gaplessness
  let clamped_evs = @music.perform_music(bad_accel)
  assert_eq(clamped_evs.length(), 2)
  assert_true(clamped_evs[0].dur > @time.Rat::zero())
  assert_true(clamped_evs[1].dur > @time.Rat::zero())
  assert_eq(clamped_evs[0].onset + clamped_evs[0].dur, clamped_evs[1].onset)
  // Rest-only empty phrase under stretch does not panic
  let rest_only : @music.Music[Int] = @music.Modify(
    @music.Phrase([@music.Tmp(@music.Ritardando(0.25))]),
    @music.Rest(@time.Rat::from_int(4)),
  )
  let (rest_evs, rest_total) = @music.perform_music_checked(rest_only)
  assert_eq(rest_evs.length(), 0)
  assert_eq(rest_total, @time.Rat::from_int(5))
  let zero_rest : @music.Music[Int] = @music.Modify(
    @music.Phrase([@music.Tmp(@music.Accelerando(0.2))]),
    @music.Rest(@time.Rat::zero()),
  )
  assert_eq(@music.perform_music(zero_rest).length(), 0)
}

///|
test "BB2-001 bidirectional pat_to_music and music_to_pat roundtrip" {
  let q = r(1, 4)
  let m = @music.Par(
    @music.line([@music.Note(q, 60), @music.Note(q, 62), @music.Note(q, 64), @music.Note(q, 67)]),
    @music.line([@music.Note(r(1, 2), 48), @music.Note(r(1, 2), 55)]),
  )
  let pat = @music.music_to_pat(m)
  let unit_span = @time.Span::new(@time.Rat::zero(), @time.Rat::one())
  let roundtrip = @music.pat_to_music(pat, unit_span)
  assert_true(@music.same_performance(m, roundtrip))
  // Split-span invariance on music_to_pat across 2 cycles
  let full = pat.query_onsets(
    @time.Span::new(@time.Rat::zero(), @time.Rat::from_int(2)),
  )
  let p1 = pat.query_onsets(@time.Span::new(@time.Rat::zero(), r(5, 7)))
  let p2 = pat.query_onsets(@time.Span::new(r(5, 7), r(4, 3)))
  let p3 = pat.query_onsets(@time.Span::new(r(4, 3), @time.Rat::from_int(2)))
  assert_eq(full.length(), p1.length() + p2.length() + p3.length())
  assert_eq(full.length(), 12)
}
