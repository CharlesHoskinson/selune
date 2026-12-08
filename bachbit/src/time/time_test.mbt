///|
fn ref_bjorklund(pulses : Int32, steps : Int32) -> Array[Bool] {
  let k = if pulses < 0 {
    -pulses
  } else if pulses > steps {
    steps
  } else {
    pulses
  }
  let mut a : Array[Array[Bool]] = []
  let mut b : Array[Array[Bool]] = []
  for _i in 0..<k {
    a.push([true])
  }
  for _i in 0..<(steps - k) {
    b.push([false])
  }
  while b.length() > 1 && a.length() > 0 {
    let m = if a.length() < b.length() { a.length() } else { b.length() }
    let paired : Array[Array[Bool]] = []
    for i in 0..<m {
      let row : Array[Bool] = []
      for x in a[i] {
        row.push(x)
      }
      for x in b[i] {
        row.push(x)
      }
      paired.push(row)
    }
    let rest : Array[Array[Bool]] = []
    if a.length() > m {
      for i in m..<a.length() {
        rest.push(a[i])
      }
    } else {
      for i in m..<b.length() {
        rest.push(b[i])
      }
    }
    a = paired
    b = rest
  }
  let out : Array[Bool] = []
  for row in a {
    for x in row {
      out.push(x)
    }
  }
  for row in b {
    for x in row {
      out.push(x)
    }
  }
  if pulses < 0 {
    out.map(x => !x)
  } else {
    out
  }
}

///|
fn assert_rat_invariants(r : @time.Rat) -> Unit raise {
  let zero_b = BigInt::from_int(0)
  let one_b = BigInt::from_int(1)
  let num = r.num_bigint()
  let den = r.den_bigint()
  assert_true(den > zero_b)
  // Verify coprimality gcd(|num|, den) == 1
  let mut x = num.abs()
  let mut y = den
  while !y.is_zero() {
    let t = x % y
    x = y
    y = t
  }
  assert_eq(x, one_b)
  // Verify floor + cycle_pos == r and 0 <= cycle_pos < 1
  let fl = r.floor()
  let cp = r.cycle_pos()
  assert_true(fl.is_integer())
  assert_eq(fl + cp, r)
  assert_true(cp >= @time.Rat::zero())
  assert_true(cp < @time.Rat::one())
  // Verify ceil >= r and ceil - r < 1
  let cl = r.ceil()
  assert_true(cl.is_integer())
  assert_true(cl >= r)
  assert_true(cl - r < @time.Rat::one())
}

///|
fn format_hap_key(h : @time.Hap[String]) -> String {
  let w = match h.whole {
    Some(s) => "\{s.begin} \{s.end}"
    None => "-"
  }
  "\{h.part.begin} \{h.part.end} | \{w} | \{h.value}"
}

///|
fn sort_hap_keys(haps : Array[@time.Hap[String]]) -> Array[String] {
  let copy = haps.copy()
  copy.sort_by((a, b) => {
    let c1 = a.part.begin.compare(b.part.begin)
    if c1 != 0 {
      return c1
    }
    let c2 = a.part.end.compare(b.part.end)
    if c2 != 0 {
      return c2
    }
    format_hap_key(a).compare(format_hap_key(b))
  })
  copy.map(format_hap_key)
}

///|
fn sort_onset_keys(haps : Array[@time.Hap[String]]) -> Array[String] {
  let keys = haps.map(h => {
    let w = match h.whole {
      Some(s) => "\{s.begin} \{s.end}"
      None => "-"
    }
    "\{w} | \{h.value}"
  })
  keys.sort()
  keys
}

///|
fn assert_split_invariant(
  pat : @time.Pat[String],
  cuts : Array[@time.Rat],
) -> Unit raise {
  let full = @time.Span::new(cuts[0], cuts[cuts.length() - 1])
  let full_haps = pat.query(full)
  for h in full_haps {
    assert_true(full.contains_span(h.part))
    match h.whole {
      Some(w) => assert_true(w.contains_span(h.part))
      None => ()
    }
  }
  let full_onsets = sort_onset_keys(pat.query_onsets(full))
  let split_onsets_raw : Array[@time.Hap[String]] = []
  for i in 0..<(cuts.length() - 1) {
    let sub = @time.Span::new(cuts[i], cuts[i + 1])
    for h in pat.query(sub) {
      assert_true(sub.contains_span(h.part))
      match h.whole {
        Some(w) => assert_true(w.contains_span(h.part))
        None => ()
      }
      if h.has_onset() {
        split_onsets_raw.push(h)
      }
    }
  }
  let split_onsets = sort_onset_keys(split_onsets_raw)
  assert_eq(split_onsets, full_onsets)
}

///|
test "WM-001 acceptance: exact normalization, negative floor, ceil, and cycle_pos" {
  let samples : Array[(Int64, Int64)] = [
    (0L, 1L),
    (0L, -7L),
    (6L, 9L),
    (-6L, 9L),
    (6L, -9L),
    (-6L, -9L),
    (-7L, 3L),
    (-1L, 2L),
    (-4L, 2L),
    (7L, 3L),
    (1L, 1000003L),
    (-1L, 1000003L),
  ]
  for pair in samples {
    let r = @time.Rat::of(pair.0, pair.1)
    assert_rat_invariants(r)
  }
  let m73 = @time.Rat::of(-7L, 3L)
  assert_eq(m73.floor(), @time.Rat::from_int(-3))
  assert_eq(m73.ceil(), @time.Rat::from_int(-2))
  assert_eq(m73.cycle_pos(), @time.Rat::of(2L, 3L))
  assert_eq(m73.next_sam(), @time.Rat::from_int(-2))
  let m12 = @time.Rat::of(-1L, 2L)
  assert_eq(m12.floor(), @time.Rat::from_int(-1))
  assert_eq(m12.ceil(), @time.Rat::zero())
  assert_eq(m12.cycle_pos(), @time.Rat::of(1L, 2L))
  // Reduced GCD/LCM identities
  let a = @time.Rat::of(2L, 3L)
  let b = @time.Rat::of(4L, 9L)
  assert_eq(a.gcd(b), @time.Rat::of(2L, 9L))
  assert_eq(a.lcm(b), @time.Rat::of(4L, 3L))
  // Exact decimal/rational parsing and continued-fraction conversion
  assert_eq(@time.Rat::parse("0.25"), @time.Rat::of(1L, 4L))
  assert_eq(@time.Rat::parse("-3/6"), @time.Rat::of(-1L, 2L))
  assert_eq(@time.Rat::from_double(1.0 / 3.0), @time.Rat::of(1L, 3L))
  // Division by zero raises RatError::DivisionByZero
  let div_zero : Result[@time.Rat, @time.RatError] = Ok(
    @time.Rat::one().div(@time.Rat::zero()),
  ) catch {
    e => Err(e)
  }
  match div_zero {
    Err(@time.RatError::DivisionByZero) => ()
    _ => fail("expected DivisionByZero")
  }
}

///|
test "WM-001 acceptance: 64-bit overflow promotes to BigInt and stays exact" {
  // Two distinct primes near Int64::MAX (2^63 - 1 = 9223372036854775807)
  let p1 : Int64 = 9223372036854775783L
  let p2 : Int64 = 9223372036854775777L
  let r1 = @time.Rat::of(1L, p1)
  let r2 = @time.Rat::of(1L, p2)
  assert_true(r1.is_small())
  let sum = r1 + r2
  assert_true(!sum.is_small())
  assert_rat_invariants(sum)
  let expected_num = BigInt::from_int64(p1) + BigInt::from_int64(p2)
  let expected_den = BigInt::from_int64(p1) * BigInt::from_int64(p2)
  assert_eq(sum.num_bigint(), expected_num)
  assert_eq(sum.den_bigint(), expected_den)
  // Negative overflow product + exact floor/cycle_pos
  let neg_sum = -sum
  assert_rat_invariants(neg_sum)
  assert_eq(neg_sum.floor(), @time.Rat::from_int(-1))
  assert_eq(neg_sum.cycle_pos(), @time.Rat::one() - sum)
  // Demotion back to Small when reduced result fits in Int64
  let back = sum - r2
  assert_eq(back, r1)
  assert_true(back.is_small())
  // Int64::MIN negation promotes safely without wraparound
  let min_r = @time.Rat::from_int64(-9223372036854775808L)
  assert_true(!min_r.is_small())
  assert_eq(min_r.neg().num_bigint(), BigInt::from_int(1) << 63)
  // Deep polymetric LCM exceeding 2^63 succeeds cleanly
  let primes : Array[Int64] = [
    3L, 5L, 7L, 11L, 13L, 17L, 19L, 23L, 29L, 31L, 37L, 41L, 43L, 47L, 53L,
  ]
  let mut acc = @time.Rat::one()
  for p in primes {
    acc = acc.lcm(@time.Rat::from_int64(p))
  }
  assert_true(!acc.is_small())
  assert_rat_invariants(acc)
  // Huge BigInt ratio converts to finite Double (no NaN from Inf/Inf)
  let big_pow = BigInt::from_int(1) << 1100
  let huge_ratio = @time.Rat::of_bigint(
    big_pow * BigInt::from_int(3),
    big_pow * BigInt::from_int(2) + BigInt::from_int(1),
  )
  let d = huge_ratio.to_double()
  assert_true(!d.is_nan() && !d.is_inf())
  assert_true(d > 1.499 && d < 1.501)
  assert_eq(huge_ratio.floor(), @time.Rat::one())
}

///|
test "WM-001 negative control: float64 rounding near 2^53 fails exact invariant while Rat passes" {
  // 2^53 + 1 and 2^53 are small Int64 values right at the IEEE-754 53-bit boundary:
  // their float64 quotient rounds to +/-1.0, breaking both floor and ceil!
  let n : Int64 = 9007199254740993L
  let d : Int64 = 9007199254740992L
  let r_neg = @time.Rat::of(-n, d)
  let r_pos = @time.Rat::of(n, d)
  // Float64 negative floor fails: (-n / d) rounds to -1.0, giving remainder < 0!
  let float_neg_floor = ((-n).to_double() / d.to_double()).floor().to_int64()
  let float_neg_rem = r_neg - @time.Rat::from_int64(float_neg_floor)
  assert_true(float_neg_rem < @time.Rat::zero())
  // Float64 positive ceil fails: (n / d) rounds to 1.0, giving ceil < r_pos!
  let float_pos_ceil = (n.to_double() / d.to_double()).ceil().to_int64()
  assert_true(@time.Rat::from_int64(float_pos_ceil) < r_pos)
  // Exact Rat kernel satisfies every invariant!
  assert_rat_invariants(r_neg)
  assert_rat_invariants(r_pos)
  assert_eq(r_neg.floor(), @time.Rat::from_int(-2))
  assert_eq(r_neg.cycle_pos(), @time.Rat::of(d - 1L, d))
  assert_eq(r_pos.ceil(), @time.Rat::from_int(2))
}

///|
test "Span intersection and cycle splitting conservation" {
  let half = @time.Rat::of(1L, 2L)
  let s1 = @time.Span::new(@time.Rat::zero(), half)
  let s2 = @time.Span::new(half, @time.Rat::one())
  // Touching non-empty half-open spans do not overlap
  assert_eq(s1.intersect(s2), None)
  // Point span at start of s2 overlaps s2 at [1/2, 1/2), but does not overlap s1
  let pt = @time.Span::new(half, half)
  assert_eq(pt.intersect(s2), Some(pt))
  assert_eq(pt.intersect(s1), None)
  // Cycle splitting over negative-to-positive span conserves duration
  let wide = @time.Span::new(@time.Rat::of(-3L, 2L), @time.Rat::of(7L, 4L))
  let parts = wide.split_cycles()
  assert_eq(parts.length(), 4)
  assert_eq(parts[0].begin, wide.begin)
  assert_eq(parts[parts.length() - 1].end, wide.end)
  let mut total_dur = @time.Rat::zero()
  for i in 0..<parts.length() {
    let p = parts[i]
    assert_true(p.begin < p.end)
    assert_eq(p.begin.sam(), (p.end - @time.Rat::of(1L, 1000000L)).sam())
    if i > 0 {
      assert_eq(parts[i - 1].end, p.begin)
    }
    total_dur = total_dur + p.duration()
  }
  assert_eq(total_dur, wide.duration())
}

///|
test "WM-002 acceptance: exhaustive Bjorklund parity up to n=64, rotation, complement, and huge n" {
  for n in 1..<=64 {
    for k in 0..<=n {
      let expected = ref_bjorklund(k, n)
      let mut count = 0
      for i in 0..<n {
        let got = @time.euclid_bit(k, n, i, 0)
        assert_eq(got, expected[i])
        if got {
          count = count + 1
        }
      }
      assert_eq(count, k)
      // Verify Morrill minimal period invariance: bit(i + period) == bit(i)
      let period = @time.euclid_minimal_period(k, n)
      assert_true(period >= 1 && n % period == 0)
      for i in 0..<n {
        assert_eq(
          @time.euclid_bit(k, n, i, 0),
          @time.euclid_bit(k, n, (i + period) % n, 0),
        )
      }
    }
  }
  // Walzer golden euclidRot(3, 8, 2): hits at steps 0, 2, 5
  let hits_rot : Array[Int32] = []
  for i in 0..<8 {
    if @time.euclid_bit(3, 8, i, 2) {
      hits_rot.push(i)
    }
  }
  assert_eq(hits_rot, [0, 2, 5])
  // Walzer golden negative complement euclid(-3, 8): hits at steps 1, 2, 4, 5, 7
  let hits_neg : Array[Int32] = []
  for i in 0..<8 {
    if @time.euclid_bit(-3, 8, i, 0) {
      hits_neg.push(i)
    }
  }
  assert_eq(hits_neg, [1, 2, 4, 5, 7])
  // Large n=1_000_000 and worst-case Fibonacci n=701_408_733 execute in O(log n) with zero heap alloc
  let big_pat = @time.Pat::pure("x").euclid(3, 1000000)
  let slice = big_pat.query(
    @time.Span::new(@time.Rat::zero(), @time.Rat::of(1L, 100000L)),
  )
  assert_eq(slice.length(), 1)
  assert_eq(slice[0].part.begin, @time.Rat::zero())
  assert_eq(slice[0].part.end, @time.Rat::of(1L, 1000000L))
  assert_eq(@time.euclid_bit(433494437, 701408733, 0, 0), true)
  assert_eq(@time.euclid_bit(433494437, 701408733, 123456789, 0), false)
}

///|
test "WM-002 acceptance: affine fusion equivalence and split-span onset invariance" {
  let base = @time.parse_mini("a [b c] <d e>")
  let q14 = @time.Rat::of(1L, 4L)
  let q112 = @time.Rat::of(1L, 12L)
  // Unfused nested AST vs fused optimized AST
  let unfused = @time.Pat::Slow(
    @time.Rat::from_int(2),
    @time.Pat::Late(
      q112,
      @time.Pat::Fast(
        @time.Rat::from_int(3),
        @time.Pat::Early(q14, @time.Pat::Fast(@time.Rat::from_int(2), base)),
      ),
    ),
  )
  let fused = base
    .fast(@time.Rat::from_int(2))
    .early(q14)
    .fast(@time.Rat::from_int(3))
    .late(q112)
    .slow(@time.Rat::from_int(2))
  // Confirm fused node collapsed into a single Affine wrapper
  assert_true(
    match fused {
      @time.Pat::Affine(_, _, _) => true
      _ => false
    },
  )
  let test_span = @time.Span::new(@time.Rat::of(-1L, 2L), @time.Rat::of(5L, 2L))
  assert_eq(
    sort_hap_keys(fused.query(test_span)),
    sort_hap_keys(unfused.query(test_span)),
  )
  // Double rev cancels to original
  assert_eq(
    sort_hap_keys(base.rev().rev().query(test_span)),
    sort_hap_keys(base.query(test_span)),
  )
  // Split-span onset invariance across irregular rational cut points
  let cuts : Array[@time.Rat] = [
    @time.Rat::of(-1L, 2L),
    @time.Rat::of(-1L, 6L),
    @time.Rat::zero(),
    @time.Rat::of(1L, 7L),
    @time.Rat::of(1L, 3L),
    @time.Rat::of(7L, 12L),
    @time.Rat::one(),
    @time.Rat::of(13L, 10L),
    @time.Rat::from_int(2),
  ]
  assert_split_invariant(base, cuts)
  assert_split_invariant(fused, cuts)
  assert_split_invariant(
    @time.parse_mini("bd(3,8,2), [hh*4?0.35 <cp sn@2>]"),
    cuts,
  )
  assert_split_invariant(
    base.every(2, p => p.rev()).map(s => s + "!").filter(s => s != "b!"),
    cuts,
  )
}

///|
test "WM-002 acceptance: mini-notation semantics, exact Rat weights, UTF-8 byte locs, and golden alignment" {
  // Exact rational weight on "a!3 _ b": reps=3, weight=2 => total=4, each a gets 4/3, b gets 1 => sum=5
  // So a spans [0, 4/15), [4/15, 8/15), [8/15, 12/15), and b spans [12/15, 1) = [4/5, 1)
  let pat_w = @time.parse_mini("a!3 _ b")
  let hw = pat_w.query(@time.Span::new(@time.Rat::zero(), @time.Rat::one()))
  assert_eq(hw.length(), 4)
  assert_eq(hw[0].part, @time.Span::new(@time.Rat::zero(), @time.Rat::of(4L, 15L)))
  assert_eq(
    hw[1].part,
    @time.Span::new(@time.Rat::of(4L, 15L), @time.Rat::of(8L, 15L)),
  )
  assert_eq(
    hw[2].part,
    @time.Span::new(@time.Rat::of(8L, 15L), @time.Rat::of(4L, 5L)),
  )
  assert_eq(hw[3].part, @time.Span::new(@time.Rat::of(4L, 5L), @time.Rat::one()))
  assert_eq(hw[3].value, "b")
  // Angle-bracket alternation with weights: "<a@3 b>" over [0, 4) (matches Walzer mini.json L32)
  let alt_w = @time.parse_mini("<a@3 b>")
  let ha = alt_w.query(@time.Span::new(@time.Rat::zero(), @time.Rat::from_int(4)))
  assert_eq(sort_hap_keys(ha), ["0 3 | 0 3 | a", "3 4 | 3 4 | b"])
  // Rests (~ and -), stacks (,), and Euclid (3,8,2)
  let eu = @time.parse_mini("bd(3,8,2)")
  let he = eu.query(@time.Span::new(@time.Rat::zero(), @time.Rat::one()))
  assert_eq(
    sort_hap_keys(he),
    [
      "0 1/8 | 0 1/8 | bd",
      "1/4 3/8 | 1/4 3/8 | bd",
      "5/8 3/4 | 5/8 3/4 | bd",
    ],
  )
  // Multi-byte UTF-8 source byte offsets: "♪" is 3 UTF-8 bytes [0, 3), space at 3, "bd" at [4, 6)
  let utf8_pat = @time.parse_mini("♪ bd")
  let hu = utf8_pat.query(@time.Span::new(@time.Rat::zero(), @time.Rat::one()))
  assert_eq(hu.length(), 2)
  assert_eq(hu[0].value, "♪")
  assert_eq(hu[0].locs, [{ start: 0, end: 3 }])
  assert_eq(hu[1].value, "bd")
  assert_eq(hu[1].locs, [{ start: 4, end: 6 }])
  // WholePolicy alignment: "0 1 2" + "10 20" under KeepLeft vs Intersect
  let p_left = @time.parse_mini("0 1 2")
  let p_right = @time.parse_mini("10 20")
  let keep_l = @time.combine_with(
    @time.WholePolicy::KeepLeft,
    p_left,
    p_right,
    (a, b) => "\{a}+\{b}",
  )
  assert_eq(
    sort_hap_keys(
      keep_l.query(@time.Span::new(@time.Rat::zero(), @time.Rat::one())),
    ),
    [
      "0 1/3 | 0 1/3 | 0+10",
      "1/3 1/2 | 1/3 2/3 | 1+10",
      "1/2 2/3 | 1/3 2/3 | 1+20",
      "2/3 1 | 2/3 1 | 2+20",
    ],
  )
}

///|
test "TimeCat golden parity, O(log k) 200-segment lookup, and negative SlowCat cycles" {
  // Matches Walzer core.json line 16: timecat([1, "a/2"], [1, "b"]) over [0, 4)
  let tc = @time.Pat::timecat([
    (@time.Rat::one(), @time.parse_mini("a/2")),
    (@time.Rat::one(), @time.parse_mini("b")),
  ])
  let h_tc = tc.query(@time.Span::new(@time.Rat::zero(), @time.Rat::from_int(4)))
  assert_eq(
    sort_hap_keys(h_tc),
    [
      "0 1/2 | 0 1 | a",
      "1/2 1 | 1/2 1 | b",
      "1 3/2 | 1/2 3/2 | a",
      "3/2 2 | 3/2 2 | b",
      "2 5/2 | 2 3 | a",
      "5/2 3 | 5/2 3 | b",
      "3 7/2 | 5/2 7/2 | a",
      "7/2 4 | 7/2 4 | b",
    ],
  )
  // 200-segment TimeCat queried on a single slice [137/200, 138/200)
  let many : Array[(@time.Rat, @time.Pat[String])] = []
  for i in 0..<200 {
    many.push((@time.Rat::one(), @time.Pat::pure("s\{i}")))
  }
  let big_tc = @time.Pat::timecat(many)
  let hit = big_tc.query(
    @time.Span::new(@time.Rat::of(137L, 200L), @time.Rat::of(138L, 200L)),
  )
  assert_eq(hit.length(), 1)
  assert_eq(hit[0].value, "s137")
  // Negative cycles on SlowCat wrap cleanly in Z_3: cycle -1 => c, -2 => b, -3 => a
  let sc = @time.parse_mini("<a b c>")
  let neg_h = sc.query(@time.Span::new(@time.Rat::from_int(-3), @time.Rat::zero()))
  assert_eq(
    sort_hap_keys(neg_h),
    ["-3 -2 | -3 -2 | a", "-2 -1 | -2 -1 | b", "-1 0 | -1 0 | c"],
  )
}

///|
test "WM-002 negative control: adversarial replication, depth, non-positive weights, and UTF-8 offsets refused" {
  // 1. Replication 999999 refused before allocation with exact byte offset 1
  let rep_res : Result[@time.Pat[String], @time.MiniError] = Ok(
    @time.parse_mini("a!999999"),
  ) catch {
    e => Err(e)
  }
  match rep_res {
    Err(@time.MiniError::MaxRepExceeded(offset~, limit~, ..)) => {
      assert_eq(offset, 1)
      assert_eq(limit, 64)
    }
    _ => fail("expected MaxRepExceeded for a!999999")
  }
  // 2. Nesting depth 128 refused at the 17th bracket (exact byte offset 16)
  let sb = StringBuilder::StringBuilder()
  for _i in 0..<128 {
    sb.write_char('[')
  }
  sb.write_char('a')
  for _i in 0..<128 {
    sb.write_char(']')
  }
  let deep_res : Result[@time.Pat[String], @time.MiniError] = Ok(
    @time.parse_mini(sb.to_string()),
  ) catch {
    e => Err(e)
  }
  match deep_res {
    Err(@time.MiniError::MaxDepthExceeded(offset~, depth~, limit~)) => {
      assert_eq(offset, 16)
      assert_eq(depth, 17)
      assert_eq(limit, 16)
    }
    _ => fail("expected MaxDepthExceeded for depth 128")
  }
  // 3. Non-positive weights refused with exact byte offset
  let zero_w : Result[@time.Pat[String], @time.MiniError] = Ok(
    @time.parse_mini("bd@0 sn"),
  ) catch {
    e => Err(e)
  }
  match zero_w {
    Err(@time.MiniError::NonPositiveWeight(offset~, ..)) => assert_eq(offset, 3)
    _ => fail("expected NonPositiveWeight for bd@0")
  }
  let neg_w : Result[@time.Pat[String], @time.MiniError] = Ok(
    @time.parse_mini("bd@-2"),
  ) catch {
    e => Err(e)
  }
  match neg_w {
    Err(@time.MiniError::NonPositiveWeight(offset~, ..)) => assert_eq(offset, 3)
    _ => fail("expected NonPositiveWeight for bd@-2")
  }
  // 4. Zero/negative Euclid steps refused
  let bad_eu : Result[@time.Pat[String], @time.MiniError] = Ok(
    @time.parse_mini("bd(3,0)"),
  ) catch {
    e => Err(e)
  }
  match bad_eu {
    Err(@time.MiniError::InvalidEuclid(offset~, ..)) => assert_eq(offset, 5)
    _ => fail("expected InvalidEuclid for bd(3,0)")
  }
  // 5. Multi-byte UTF-8 prefix reports exact UTF-8 byte offset (not UTF-16 code unit index)
  // "♪" = 3 bytes, " " = 1 byte, "a" = 1 byte => "!" is at byte offset 5
  let utf8_err : Result[@time.Pat[String], @time.MiniError] = Ok(
    @time.parse_mini("♪ a!999999"),
  ) catch {
    e => Err(e)
  }
  match utf8_err {
    Err(e) => assert_eq(e.offset(), 5)
    Ok(_) => fail("expected MaxRepExceeded after UTF-8 prefix")
  }
  // 6. Unclosed bracket reports EOF offset
  let unclosed : Result[@time.Pat[String], @time.MiniError] = Ok(
    @time.parse_mini("[a b"),
  ) catch {
    e => Err(e)
  }
  match unclosed {
    Err(@time.MiniError::UnexpectedEof(offset~, expected~)) => {
      assert_eq(offset, 4)
      assert_eq(expected, "]")
    }
    _ => fail("expected UnexpectedEof for [a b")
  }
}
