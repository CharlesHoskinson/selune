///|
fn build_bb2_003_timeline(
  seed : UInt64,
) -> (Array[@music.TimedControlEvent], Array[Int], Array[Int]) raise {
  let brown = @music.p_brown(0.2, 0.9, 0.15, seed)
  let xrand = @music.p_xrand([60, 62, 64, 67, 69], seed ^ 0x11UL)
  let heap = @music.p_heap([60, 64, 67, 72, 76], seed ^ 0x22UL, no_seam_repeat=true)
  let chord_step = @music.p_step([0, 5, 7, 0], [4.0, 4.0, 4.0, 4.0])
  let vel_seg = @music.p_seg(
    [0.35, 0.92, 0.55],
    [8.0, 8.0],
    [@music.Sine, @music.Welch],
  )
  let leg_ring = @music.Ring::of([1.15, 0.65, 1.0, 0.45, 1.25])
  let dur_ring = @music.Ring::of([0.5, 0.25, 0.75])
  let durs : Array[Double] = []
  let legs : Array[Double] = []
  let vels : Array[Double] = []
  let notes : Array[Int] = []
  let mut cursor = 0.0
  for i in 0..<24 {
    let base_note = match heap.next() {
      Some(n) => n
      None => 60
    }
    let chord_off = match chord_step.eval_at(cursor) {
      Some(o) => o
      None => 0
    }
    let d = match dur_ring.at(i) {
      Some(v) => v
      None => 0.5
    }
    let leg = match leg_ring.at(i) {
      Some(v) => v
      None => 0.8
    }
    let b = match brown.next() {
      Some(v) => v
      None => 0.5
    }
    let env_v = vel_seg.eval_at(cursor)
    notes.push(base_note + chord_off)
    durs.push(d)
    legs.push(leg)
    vels.push(0.5 * (env_v + b))
    cursor = cursor + d
  }
  let mono_evs = @music.p_mono_artic(
    @music.p_seq(notes, repeats=1),
    @music.p_seq(durs, repeats=1),
    @music.p_seq(legs, repeats=1),
    velocities=@music.p_seq(vels, repeats=1),
    count=24,
  )
  let omn = @music.OmnPhrase::new(
    [0.5, 0.25, 0.25, 1.0],
    [72, 74, 76],
  )
    .apply_hairpin(0.3, 0.95)
    .apply_length_articulation()
  let spawner = @music.Spawner::new()
  spawner.par(mono_evs)
  spawner.wait(2.0)
  spawner.seq(omn.to_events())
  let xrand_seq = xrand.take(32)
  let heap_long = @music.p_heap([1, 2, 3, 4, 5], seed ^ 0x99UL, no_seam_repeat=true).take(
    500,
  )
  (spawner.collect(), xrand_seq, heap_long)
}

///|
test "BB2-003 acceptance: deterministic timelines, zero heap seam duplicates, p_mono_artic slur/reartic" {
  let seed = 0xdeadbeefcafebabeUL
  let (evs1, xr1, heap1) = build_bb2_003_timeline(seed)
  let (evs2, xr2, heap2) = build_bb2_003_timeline(seed)
  // Bit-identical across independent runs
  assert_eq(evs1, evs2)
  assert_eq(xr1, xr2)
  assert_eq(heap1, heap2)
  assert_eq(evs1.length(), 28)
  // p_xrand never repeats consecutive elements
  for i in 1..<xr1.length() {
    assert_true(xr1[i] != xr1[i - 1])
  }
  // p_heap(no_seam_repeat=true): 500 draws = 100 periods of 5 elements, zero seam repeats
  assert_eq(heap1.length(), 500)
  for period in 0..<100 {
    let seen = FixedArray::make(6, false)
    for k in 0..<5 {
      let val = heap1[period * 5 + k]
      assert_true(val >= 1 && val <= 5)
      assert_true(!seen[val])
      seen[val] = true
    }
    if period > 0 {
      let prev_last = heap1[period * 5 - 1]
      let curr_first = heap1[period * 5]
      assert_true(prev_last != curr_first)
    }
  }
  // p_mono_artic explicitly distinguishes legato >= 1.0 (portamento slur) vs legato < 1.0 (re-articulate)
  let artic = @music.p_mono_artic(
    @music.p_seq([60, 62, 64, 65], repeats=1),
    @music.p_seq([0.5, 0.5, 0.5, 0.5], repeats=1),
    @music.p_seq([1.2, 0.8, 1.0, 0.4], repeats=1),
    count=4,
  )
  assert_eq(artic.length(), 4)
  assert_true(artic[0].portamento && !artic[0].rearticulate)
  assert_eq(artic[0].controls.articulation, Some(@music.Slurred(1.2)))
  assert_true(!artic[1].portamento && artic[1].rearticulate)
  assert_eq(artic[1].controls.articulation, Some(@music.Normal))
  assert_true(artic[2].portamento && !artic[2].rearticulate)
  assert_eq(artic[2].controls.articulation, Some(@music.Slurred(1.0)))
  assert_true(!artic[3].portamento && artic[3].rearticulate)
  assert_eq(artic[3].controls.articulation, Some(@music.Staccato(0.4)))
}

///|
test "BB2-003 streams, p_seg curves, OMN phrasing, and circular Ring operations" {
  // p_wrand, p_gauss, p_slide, p_accumulation, p_markov
  let wr = @music.p_wrand([10, 20, 30], [0.1, 0.3, 0.6], 123UL, repeats=20)
  assert_eq(wr.take(25).length(), 20)
  let gs = @music.p_gauss(60.0, 2.0, 456UL, length=10).take(10)
  assert_eq(gs.length(), 10)
  for x in gs {
    assert_true(!x.is_nan() && !x.is_inf())
  }
  let sl = @music.p_slide([1, 2, 3, 4], 3, 3, step=1).take(20)
  assert_eq(sl, [1, 2, 3, 2, 3, 4, 3, 4, 1])
  let acc = @music.p_accumulation([1, 2, 3], repeats=1).take(10)
  assert_eq(acc, [1, 1, 2, 1, 2, 3])
  let mk = @music.p_markov(
    ["I", "IV", "V"],
    [[0.0, 0.5, 0.5], [0.0, 0.0, 1.0], [1.0, 0.0, 0.0]],
    0,
    789UL,
    length=8,
  ).take(8)
  assert_eq(mk.length(), 8)
  assert_eq(mk[0], "I")
  // p_seg all 6 curves
  let seg = @music.p_seg(
    [0.1, 0.9, 0.2, 0.8, 0.4, 0.6, 1.0],
    [1.0, 1.0, 1.0, 1.0, 1.0, 1.0],
    [
      @music.Linear,
      @music.Exp,
      @music.Sine,
      @music.Welch,
      @music.Step,
      @music.Power(2.0),
    ],
  )
  assert_eq(seg.total_dur(), 6.0)
  assert_true((seg.eval_at(0.5) - 0.5).abs() < 1.0e-9) // Linear midpoint
  assert_true((seg.eval_at(1.5) - (0.9 * 0.2).sqrt()).abs() < 1.0e-9) // Exp geometric mean
  assert_true((seg.eval_at(2.5) - 0.5).abs() < 1.0e-9) // Sine midpoint
  assert_true(seg.eval_at(3.5) > 0.4 && seg.eval_at(3.5) < 0.8) // Welch
  assert_eq(seg.eval_at(4.5), 0.4) // Step holds start level
  assert_true((seg.eval_at(5.5) - 0.7).abs() < 1.0e-9) // Power(2): 0.6 + 0.4 * 0.25 = 0.7
  // vector_to_scale_pitches
  let quant = @music.vector_to_scale_pitches(
    [0.0, 0.5, 1.0],
    [0, 2, 4, 5, 7, 9, 11],
    base_oct=4,
    span_octaves=1,
  )
  assert_eq(quant, [48, 53, 59])
  // OmnPhrase hairpin monotonicity
  let hp = @music.OmnPhrase::new([0.25, 0.5, 0.5, 1.0], [60, 64, 67]).apply_hairpin(
    0.2, 0.8,
  )
  assert_eq(hp.velocities.length(), 4)
  assert_true((hp.velocities[0] - 0.2).abs() < 1.0e-9)
  assert_true((hp.velocities[3] - 0.8).abs() < 1.0e-9)
  assert_true(hp.velocities[0] < hp.velocities[1] && hp.velocities[1] < hp.velocities[2])
  // Ring operations: at (negative & coprime), reflect, mirror, knit, ring_spread
  let ring = @music.Ring::of([1, 2, 3, 4])
  assert_eq(ring.at(-1), Some(4))
  assert_eq(ring.at(5), Some(2))
  assert_eq(ring.reflect().to_array(), [1, 2, 3, 4, 3, 2])
  assert_eq(ring.mirror().to_array(), [1, 2, 3, 4, 4, 3, 2, 1])
  assert_eq(@music.Ring::knit([(60, 2), (67, 3)]).to_array(), [60, 60, 67, 67, 67])
  let tresillo = @music.ring_spread(3, 8)
  assert_eq(tresillo.length(), 8)
  let mut hits = 0
  for i in 0..<8 {
    if tresillo.at(i) == Some(true) {
      hits = hits + 1
    }
  }
  assert_eq(hits, 3)
}

///|
test "BB2-003 negative controls: single-element p_heap terminates, invalid p_seg & OmnPhrase rejected" {
  // Single-element and all-identical p_heap terminate deterministically without infinite loop
  let single = @music.p_heap([42], 101UL, repeats=5, no_seam_repeat=true).take(10)
  assert_eq(single, [42, 42, 42, 42, 42])
  let identical = @music.p_heap([7, 7, 7], 202UL, repeats=3, no_seam_repeat=true).take(
    20,
  )
  assert_eq(identical.length(), 9)
  let single_xr = @music.p_xrand([99], 303UL, repeats=4).take(10)
  assert_eq(single_xr, [99, 99, 99, 99])
  // Negative and zero p_seg durations fail cleanly with typed error
  let neg_seg : Result[@music.SegStream, @music.StreamError] = try Ok(
    @music.p_seg([0.0, 1.0], [-0.5], [@music.Linear]),
  ) catch {
    e => Err(e)
  }
  match neg_seg {
    Err(@music.NonPositiveDuration(..)) => ()
    _ => fail("expected NonPositiveDuration for negative p_seg dur")
  }
  let zero_seg : Result[@music.SegStream, @music.StreamError] = try Ok(
    @music.p_seg([0.0, 1.0], [0.0], [@music.Linear]),
  ) catch {
    e => Err(e)
  }
  match zero_seg {
    Err(@music.NonPositiveDuration(..)) => ()
    _ => fail("expected NonPositiveDuration for zero p_seg dur")
  }
  // Negative p_step duration fails cleanly
  let neg_step : Result[@music.StepStream[Int], @music.StreamError] = try Ok(
    @music.p_step([0, 5], [2.0, -1.0]),
  ) catch {
    e => Err(e)
  }
  match neg_step {
    Err(@music.NonPositiveDuration(..)) => ()
    _ => fail("expected NonPositiveDuration for negative p_step dur")
  }
  // OmnPhrase zero and negative lengths fail cleanly with typed error
  let zero_omn : Result[@music.OmnPhrase, @music.OmnError] = try Ok(
    @music.OmnPhrase::new([0.5, 0.0, 0.5], [60, 62]),
  ) catch {
    e => Err(e)
  }
  match zero_omn {
    Err(@music.NonPositiveLength(..)) => ()
    _ => fail("expected NonPositiveLength for zero OmnPhrase length")
  }
  let neg_omn : Result[@music.OmnPhrase, @music.OmnError] = try Ok(
    @music.OmnPhrase::new([-0.25], [60]),
  ) catch {
    e => Err(e)
  }
  match neg_omn {
    Err(@music.NonPositiveLength(..)) => ()
    _ => fail("expected NonPositiveLength for negative OmnPhrase length")
  }
}

///|
fn mix_digest(acc : UInt64, v : UInt64) -> UInt64 {
  let mut z = (acc ^ v) + 0x9e3779b97f4a7c15UL
  z = (z ^ (z >> 30)) * 0xbf58476d1ce4e5b9UL
  z = (z ^ (z >> 27)) * 0x94d049bb133111ebUL
  z ^ (z >> 31)
}

///|
test "BB2-003 cross-target bit-exact golden digest (native == js)" {
  let seed = 0xdeadbeefcafebabeUL
  let brown = @music.p_brown(0.25, 0.75, 0.125, seed)
  let heap = @music.p_heap([60, 64, 67, 72, 76], seed ^ 0x22UL, no_seam_repeat=true)
  let chord_step = @music.p_step([0, 5, 7, 0], [4.0, 4.0, 4.0, 4.0])
  let vel_seg = @music.p_seg([0.25, 0.75, 0.5], [4.0, 4.0], [@music.Linear, @music.Power(2.0)])
  let dur_ring = @music.Ring::of([0.5, 0.25, 0.75])
  let leg_ring = @music.Ring::of([1.25, 0.5, 1.0, 0.75, 1.5])
  let notes : Array[Int] = []
  let durs : Array[Double] = []
  let legs : Array[Double] = []
  let vels : Array[Double] = []
  let mut cursor = 0.0
  for i in 0..<16 {
    let n = match heap.next() {
      Some(x) => x
      None => 60
    }
    let ch = match chord_step.eval_at(cursor) {
      Some(x) => x
      None => 0
    }
    let d = match dur_ring.at(i) {
      Some(x) => x
      None => 0.5
    }
    let l = match leg_ring.at(i) {
      Some(x) => x
      None => 0.5
    }
    let b = match brown.next() {
      Some(x) => x
      None => 0.5
    }
    notes.push(n + ch)
    durs.push(d)
    legs.push(l)
    vels.push(0.5 * (vel_seg.eval_at(cursor) + b))
    cursor = cursor + d
  }
  let evs = @music.p_mono_artic(
    @music.p_seq(notes, repeats=1),
    @music.p_seq(durs, repeats=1),
    @music.p_seq(legs, repeats=1),
    velocities=@music.p_seq(vels, repeats=1),
    count=16,
  )
  let mut h = 0xcbf29ce484222325UL
  for ev in evs {
    h = mix_digest(h, ev.onset.reinterpret_as_uint64())
    h = mix_digest(h, ev.dur.reinterpret_as_uint64())
    h = mix_digest(h, ev.sustain.reinterpret_as_uint64())
    h = mix_digest(h, if ev.portamento { 1UL } else { 0UL })
    h = mix_digest(h, if ev.rearticulate { 1UL } else { 0UL })
    let note_bits = match ev.controls.note {
      Some(v) => v.to_uint64()
      None => 0UL
    }
    let vel_bits = match ev.controls.velocity {
      Some(v) => v.reinterpret_as_uint64()
      None => 0UL
    }
    let leg_bits = match ev.controls.legato {
      Some(v) => v.reinterpret_as_uint64()
      None => 0UL
    }
    h = mix_digest(h, note_bits)
    h = mix_digest(h, vel_bits)
    h = mix_digest(h, leg_bits)
  }
  assert_eq(h, 49479453550817027UL)
}
