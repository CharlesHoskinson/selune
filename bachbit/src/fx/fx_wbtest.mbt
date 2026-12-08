///|
/// Whitebox invariant tests for internal DSP primitives in `hoskinson/walzer_mbt/fx`.

///|
test "hadamard8_inplace preserves exact l2 energy and is self-inverse" {
  let orig : FixedArray[Double] = [1.5, -0.7, 2.3, 0.4, -1.9, 0.8, -0.2, 1.1]
  let v = FixedArray::make(8, 0.0)
  let mut e_in = 0.0
  for i in 0..<8 {
    v[i] = orig[i]
    e_in = e_in + orig[i] * orig[i]
  }
  hadamard8_inplace(v)
  let mut e_out = 0.0
  for i in 0..<8 {
    e_out = e_out + v[i] * v[i]
  }
  assert_true((e_in - e_out).abs() < 1.0e-12)
  // H8 is symmetric orthogonal (H8^2 == I)
  hadamard8_inplace(v)
  for i in 0..<8 {
    assert_true((v[i] - orig[i]).abs() < 1.0e-12)
  }
}

///|
test "O1PeakHold matches brute-force sliding maximum oracle exactly" {
  let win = 16
  let ph = O1PeakHold::new(win, init_val=0.0)
  assert_eq(ph.window_length(), 16)
  let history = FixedArray::make(win, 0.0)
  let mut h_pos = 0
  let mut state : UInt64 = 0x1234_5678_9abc_def0UL
  for _ in 0..<500 {
    // Deterministic SplitMix64 step
    state = state + 0x9e37_79b9_7f4a_7c15UL
    let mut z = state
    z = (z ^ (z >> 30)) * 0xbf58_476d_1ce4_e5b9UL
    z = (z ^ (z >> 27)) * 0x94d0_49bb_1331_11ebUL
    z = z ^ (z >> 31)
    let x = ((z & 0xffffUL).to_double() / 65535.0) * 2.0 - 1.0
    history[h_pos] = x
    h_pos = (h_pos + 1) % win
    let mut oracle = history[0]
    for j in 1..<win {
      if history[j] > oracle {
        oracle = history[j]
      }
    }
    let got = ph.push(x)
    assert_true((got - oracle).abs() < 1.0e-15)
  }
}

///|
test "DelayLine masked indices stay strictly in bounds and Hermite4 reproduces linear ramps" {
  let dl = DelayLine::new(64)
  let cap = dl.capacity()
  assert_true(is_power_of_two(cap))
  for n in 0..<500 {
    dl.write(n.to_double())
    let w = dl.write_index()
    assert_true(w >= 0 && w < cap)
  }
  // Last written sample at write_idx - 1 is 499.0; delay 10.25 should interpolate 489.75
  // Wait: write_idx - 1 holds 499.0 (delay 1.0), so delay d holds 500.0 - d!
  let val = dl.read_hermite(10.25)
  assert_true((val - 489.75).abs() < 1.0e-9)
}

///|
test "FftPlan round-trip forward then inverse recovers arbitrary complex signal" {
  let n = 128
  let plan = FftPlan::new(n)
  let re = FixedArray::make(n, 0.0)
  let im = FixedArray::make(n, 0.0)
  let orig_re = FixedArray::make(n, 0.0)
  let orig_im = FixedArray::make(n, 0.0)
  for k in 0..<n {
    let a = @math.sin(0.23 * k.to_double()) + 0.5 * @math.cos(0.71 * k.to_double())
    let b = @math.cos(0.17 * k.to_double())
    re[k] = a
    im[k] = b
    orig_re[k] = a
    orig_im[k] = b
  }
  plan.transform(re, im, false)
  plan.transform(re, im, true)
  for k in 0..<n {
    assert_true((re[k] - orig_re[k]).abs() < 1.0e-12)
    assert_true((im[k] - orig_im[k]).abs() < 1.0e-12)
  }
}
