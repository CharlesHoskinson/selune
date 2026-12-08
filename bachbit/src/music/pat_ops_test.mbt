///|
fn frac(n : Int, d : Int) -> @time.Rat {
  @time.Rat::of_int(n, d) catch {
    _ => @time.Rat::zero()
  }
}

///|
fn sort_ctrl_haps(
  haps : Array[@time.Hap[@music.ControlMap]],
) -> Array[@time.Hap[@music.ControlMap]] {
  let out = haps.copy()
  out.sort_by((a, b) => {
    let aw = a.whole_or_part()
    let bw = b.whole_or_part()
    let c1 = aw.begin.compare(bw.begin)
    if c1 != 0 {
      return c1
    }
    let c2 = aw.end.compare(bw.end)
    if c2 != 0 {
      return c2
    }
    let an = match a.value.note {
      Some(v) => v
      None => -1
    }
    let bn = match b.value.note {
      Some(v) => v
      None => -1
    }
    if an != bn {
      return if an < bn { -1 } else { 1 }
    }
    let ap = match a.value.pan {
      Some(v) => v
      None => -1.0
    }
    let bp = match b.value.pan {
      Some(v) => v
      None => -1.0
    }
    if ap < bp {
      -1
    } else if ap > bp {
      1
    } else {
      0
    }
  })
  out
}

///|
fn count_distinct_doubles(xs : Array[Double]) -> Int {
  let uniq : Array[Double] = []
  for x in xs {
    let mut found = false
    for u in uniq {
      if (x - u).abs() < 1.0e-9 {
        found = true
        break
      }
    }
    if !found {
      uniq.push(x)
    }
  }
  uniq.length()
}

///|
test "BB2-002 acceptance: per-event ControlMap, sig_perlin2_loop, rangex, chunk/off/jux_by/whenmod/ur, split invariance" {
  let base_notes = @music.pat_note([60, 62, 64, 67])
  let lpf_sig = @music.rangex(
    @music.sig_perlin2_loop(0.8).slow(@time.Rat::from_int(7)),
    520.0,
    5600.0,
  )
  let gain_sig = @music.range(@music.sig_sine().slow(@time.Rat::from_int(3)), 0.55, 0.95)
  let modulated = @music.set_gain(@music.set_lpf(base_notes, lpf_sig), gain_sig)
  let section_a = @music.jux_by(
    0.6,
    p => @music.off(frac(1, 8), q => q.map(c => {
      match c.note {
        Some(n) => c.with_note(n + 7)
        None => c
      }
    }), p),
    @music.chunk(4, p => p.fast(@time.Rat::from_int(2)), modulated),
  )
  let section_b = @music.whenmod(
    8,
    6,
    (p : @time.Pat[@music.ControlMap]) => p.rev().map(c => {
      let g = match c.gain {
        Some(v) => v * 0.9
        None => 0.88
      }
      c.with_gain(g)
    }),
    section_a,
  )
  let pat_map : Map[String, @time.Pat[@music.ControlMap]] = Map([])
  pat_map["A"] = section_a
  pat_map["B"] = section_b
  let tx_map : Map[String, (@time.Pat[@music.ControlMap]) -> @time.Pat[@music.ControlMap]] = Map([])
  tx_map["rev"] = p => p.rev()
  let macro_struct = @time.Pat::seq([
    @time.Pat::pure("A"),
    @time.Pat::pure("B"),
    @time.Pat::pure("A:rev"),
    @time.Pat::pure("B"),
  ])
  let piece = @music.ur(@time.Rat::from_int(16), macro_struct, pat_map, transforms=tx_map)
  // Query bars 0..16 in full and verify per-bar lpf/pan/gain diversity + bounds
  let full_span = @time.Span::new(@time.Rat::zero(), @time.Rat::from_int(16))
  let full_onsets = sort_ctrl_haps(piece.query_onsets(full_span))
  assert_true(full_onsets.length() > 100)
  let mut bars_with_distinct_lpf = 0
  let mut bars_with_distinct_pan = 0
  let mut bars_with_distinct_gain = 0
  for bar in 0..<16 {
    let b_span = @time.Span::new(
      @time.Rat::from_int(bar),
      @time.Rat::from_int(bar + 1),
    )
    let lpfs : Array[Double] = []
    let pans : Array[Double] = []
    let gains : Array[Double] = []
    for h in piece.query_onsets(b_span) {
      match h.value.lpf {
        Some(hz) => {
          assert_true(hz >= 520.0 && hz <= 5600.0)
          lpfs.push(hz)
        }
        None => fail("expected per-event lpf")
      }
      match h.value.pan {
        Some(p) => {
          assert_true(p >= 0.0 && p <= 1.0)
          pans.push(p)
        }
        None => fail("expected per-event pan")
      }
      match h.value.gain {
        Some(g) => gains.push(g)
        None => fail("expected per-event gain")
      }
    }
    if count_distinct_doubles(lpfs) >= 2 {
      bars_with_distinct_lpf = bars_with_distinct_lpf + 1
    }
    if count_distinct_doubles(pans) >= 2 {
      bars_with_distinct_pan = bars_with_distinct_pan + 1
    }
    if count_distinct_doubles(gains) >= 2 {
      bars_with_distinct_gain = bars_with_distinct_gain + 1
    }
  }
  assert_eq(bars_with_distinct_lpf, 16)
  assert_eq(bars_with_distinct_pan, 16)
  assert_eq(bars_with_distinct_gain, 16)
  // Split-span invariance across arbitrary non-dyadic cuts over bars 0..16
  let cuts : Array[@time.Rat] = [
    @time.Rat::zero(),
    frac(7, 5),
    frac(19, 4),
    frac(29, 3),
    frac(13, 1),
    @time.Rat::from_int(16),
  ]
  let split_onsets : Array[@time.Hap[@music.ControlMap]] = []
  for i in 0..<(cuts.length() - 1) {
    for h in piece.query_onsets(@time.Span::new(cuts[i], cuts[i + 1])) {
      split_onsets.push(h)
    }
  }
  let sorted_split = sort_ctrl_haps(split_onsets)
  assert_eq(full_onsets.length(), sorted_split.length())
  for i in 0..<full_onsets.length() {
    assert_eq(full_onsets[i].whole, sorted_split[i].whole)
    assert_eq(full_onsets[i].value, sorted_split[i].value)
  }
}

///|
test "BB2-002 circular 2D Perlin zero wrap discontinuity and all continuous signals" {
  let loop_sig = @music.sig_perlin2_loop(0.8)
  let at0 = loop_sig.query(@time.Span::new(@time.Rat::zero(), @time.Rat::zero()))
  let at1 = loop_sig.query(@time.Span::new(@time.Rat::one(), @time.Rat::one()))
  let at7 = loop_sig.query(
    @time.Span::new(@time.Rat::from_int(7), @time.Rat::from_int(7)),
  )
  assert_eq(at0.length(), 1)
  assert_eq(at0[0].whole, None)
  assert_eq(at0[0].value, at1[0].value)
  assert_eq(at0[0].value, at7[0].value)
  // Continuity approaching wrap boundary 1 - 1e-6 -> 1.0 -> 1 + 1e-6
  let eps = frac(1, 1000000)
  let before = loop_sig.query(@time.Span::new(@time.Rat::one() - eps, @time.Rat::one() - eps))[0].value
  let after = loop_sig.query(@time.Span::new(@time.Rat::one() + eps, @time.Rat::one() + eps))[0].value
  assert_true((before - at1[0].value).abs() < 1.0e-4)
  assert_true((after - at1[0].value).abs() < 1.0e-4)
  // Verify all other continuous signals emit whole=None inside [0, 1]
  let sigs = [
    @music.sig_sine(),
    @music.sig_cosine(),
    @music.sig_tri(),
    @music.sig_saw(),
    @music.sig_rand(),
    @music.sig_perlin(),
  ]
  for sig in sigs {
    let haps = sig.query(@time.Span::new(frac(1, 4), frac(1, 2)))
    assert_eq(haps.length(), 1)
    assert_eq(haps[0].whole, None)
    assert_true(haps[0].value >= 0.0 && haps[0].value <= 1.0)
    let disc = @music.segment(4, sig).query_onsets(
      @time.Span::new(@time.Rat::zero(), @time.Rat::one()),
    )
    assert_eq(disc.length(), 4)
    assert_true(disc[0].is_discrete())
  }
}

///|
test "BB2-002 higher-order combinators: every_fn, sometimes_by, degrade_by, iter, palindrome, ply_with, stut_with, swing_by, ribbon, bite, inside/outside" {
  let base = @music.pat_note([60, 64, 67, 72])
  // every_fn & palindrome
  let pal = @music.palindrome(base)
  let c0 = sort_ctrl_haps(
    pal.query_onsets(@time.Span::new(@time.Rat::zero(), @time.Rat::one())),
  )
  let c1 = sort_ctrl_haps(
    pal.query_onsets(@time.Span::new(@time.Rat::one(), @time.Rat::from_int(2))),
  )
  assert_eq(c0[0].value.note, Some(60))
  assert_eq(c1[0].value.note, Some(72))
  assert_eq(c1[3].value.note, Some(60))
  // iter rotates start each cycle
  let it = @music.iter(4, base)
  let it1 = sort_ctrl_haps(
    it.query_onsets(@time.Span::new(@time.Rat::one(), @time.Rat::from_int(2))),
  )
  assert_eq(it1[0].value.note, Some(64))
  // ply_with subdivides each event 3x and applies decay per sub-hit
  let plied = @music.ply_with(
    3,
    (p : @time.Pat[@music.ControlMap]) => p.map(c => {
      let g = match c.gain {
        Some(v) => v * 0.5
        None => 0.5
      }
      c.with_gain(g)
    }),
    @time.Pat::pure(@music.ControlMap::note(60).with_gain(1.0)),
  )
  let p_haps = plied.query_onsets(
    @time.Span::new(@time.Rat::zero(), @time.Rat::one()),
  )
  assert_eq(p_haps.length(), 3)
  assert_eq(p_haps[0].value.gain, Some(1.0))
  assert_eq(p_haps[1].value.gain, Some(0.5))
  assert_eq(p_haps[2].value.gain, Some(0.25))
  // stut_with stacks echoes
  let stut = @music.stut_with(
    3,
    frac(1, 8),
    (p : @time.Pat[@music.ControlMap]) => p.map(c => c.with_gain(0.5)),
    @time.Pat::pure(@music.ControlMap::note(60).with_gain(1.0)),
  )
  assert_eq(
    stut.query_onsets(@time.Span::new(@time.Rat::zero(), @time.Rat::one())).length(),
    3,
  )
  // swing_by(1/3, 1, ...) warps 2nd half [1/2, 1] -> [2/3, 1] with exact rational time
  let two_notes = @music.pat_note([60, 67])
  let swung = @music.swing_by(frac(1, 3), 1, two_notes)
  let sw_haps = swung.query_onsets(
    @time.Span::new(@time.Rat::zero(), @time.Rat::one()),
  )
  assert_eq(sw_haps.length(), 2)
  assert_eq(sw_haps[0].whole, Some(@time.Span::new(@time.Rat::zero(), frac(2, 3))))
  assert_eq(sw_haps[1].whole, Some(@time.Span::new(frac(2, 3), @time.Rat::one())))
  // ribbon loops [1, 2) indefinitely
  let rib = @music.ribbon(@time.Rat::one(), @time.Rat::one(), pal)
  let r0 = sort_ctrl_haps(
    rib.query_onsets(@time.Span::new(@time.Rat::zero(), @time.Rat::one())),
  )
  assert_eq(r0[0].value.note, Some(72))
  // bite re-orders slices
  let bitten = @music.bite(
    4,
    @time.Pat::seq([@time.Pat::pure(3), @time.Pat::pure(0)]),
    base,
  )
  let b_haps = sort_ctrl_haps(
    bitten.query_onsets(@time.Span::new(@time.Rat::zero(), @time.Rat::one())),
  )
  assert_eq(b_haps.length(), 2)
  assert_eq(b_haps[0].value.note, Some(72))
  assert_eq(b_haps[1].value.note, Some(60))
  // every_fn, sometimes_by, degrade_by, inside, outside, superimpose
  let ev = @music.every_fn(2, p => p.rev(), base)
  let ev0 = sort_ctrl_haps(
    ev.query_onsets(@time.Span::new(@time.Rat::zero(), @time.Rat::one())),
  )
  assert_eq(ev0[0].value.note, Some(72))
  assert_eq(
    @music.degrade_by(1.0, base)
      .query_onsets(@time.Span::new(@time.Rat::zero(), @time.Rat::one()))
      .length(),
    0,
  )
  let sup = @music.superimpose(p => p.rev(), base)
  assert_eq(
    sup.query_onsets(@time.Span::new(@time.Rat::zero(), @time.Rat::one())).length(),
    8,
  )
  let sb = @music.sometimes_by(
    0.5,
    (p : @time.Pat[@music.ControlMap]) => p.map(c => c.with_gain(0.4)),
    base,
  )
  assert_true(
    sb.query_onsets(@time.Span::new(@time.Rat::zero(), @time.Rat::from_int(4))).length() >
    0,
  )
  let ins = @music.inside(@time.Rat::from_int(2), p => p.rev(), base)
  let outs = @music.outside(@time.Rat::from_int(2), p => p.rev(), base)
  assert_eq(
    ins.query_onsets(@time.Span::new(@time.Rat::zero(), @time.Rat::one())).length(),
    4,
  )
  assert_eq(
    outs.query_onsets(@time.Span::new(@time.Rat::zero(), @time.Rat::one())).length(),
    4,
  )
}

///|
test "BB2-002 negative controls: invalid rangex bounds rejected and flat-scalar lacks intra-bar variation" {
  let sig = @music.sig_perlin2_loop(0.8)
  let bad_zero : Result[@time.Pat[Double], @music.MusicError] = try Ok(
    @music.rangex(sig, 0.0, 100.0),
  ) catch {
    e => Err(e)
  }
  match bad_zero {
    Err(@music.InvalidRangeBounds(..)) => ()
    _ => fail("expected InvalidRangeBounds for lo == 0.0")
  }
  let bad_neg : Result[@time.Pat[Double], @music.MusicError] = try Ok(
    @music.rangex(sig, -50.0, 100.0),
  ) catch {
    e => Err(e)
  }
  match bad_neg {
    Err(@music.InvalidRangeBounds(..)) => ()
    _ => fail("expected InvalidRangeBounds for lo < 0.0")
  }
  let bad_inv : Result[@time.Pat[Double], @music.MusicError] = try Ok(
    @music.rangex(sig, 500.0, 100.0),
  ) catch {
    e => Err(e)
  }
  match bad_inv {
    Err(@music.InvalidRangeBounds(..)) => ()
    _ => fail("expected InvalidRangeBounds for hi < lo")
  }
  // Flat-scalar negative control: constant lpf gives only 1 unique value per bar (fails spectral variation)
  let flat_pat = @music.pat_note([60, 62, 64, 67]).map(c => c.with_lpf(1200.0))
  let flat_lpfs : Array[Double] = []
  for h in flat_pat.query_onsets(
    @time.Span::new(@time.Rat::zero(), @time.Rat::one()),
  ) {
    match h.value.lpf {
      Some(hz) => flat_lpfs.push(hz)
      None => ()
    }
  }
  assert_eq(count_distinct_doubles(flat_lpfs), 1)
}
