///|
/// Whitebox negative-control tests verifying that removing each safety mechanism
/// deterministically trips its corresponding WM-011, WM-012, or WM-025 gate.

///|
test "WM-011 negative control: unsanitized SVF retains NaN across 16 subsequent zeros" {
  let c = SvfCoef::new(1000.0, 1.0, 48000.0)
  let mut ic1 = 0.0
  let mut ic2 = 0.0
  // Inject NaN without sanitization
  let x_bad = 0.0 / 0.0
  assert_true(x_bad.is_nan())
  let v3_0 = x_bad - ic2
  let v1_0 = c.a1 * ic1 + c.a2 * v3_0
  let v2_0 = ic2 + c.a2 * ic1 + c.a3 * v3_0
  ic1 = 2.0 * v1_0 - ic1
  ic2 = 2.0 * v2_0 - ic2

  // Propagate 16 zeros through the unsanitized loop
  let mut last_out = v2_0
  for _ in 0..<16 {
    let v3 = 0.0 - ic2
    let v1 = c.a1 * ic1 + c.a2 * v3
    let v2 = ic2 + c.a2 * ic1 + c.a3 * v3
    ic1 = 2.0 * v1 - ic1
    ic2 = 2.0 * v2 - ic2
    last_out = v2
  }
  assert_true(ic1.is_nan())
  assert_true(ic2.is_nan())
  assert_true(last_out.is_nan())
}

///|
test "WM-012 negative control: broken DC blocker with pole R=1.0 fails 80 dB DC rejection" {
  // Broken difference equation y[n] = x[n] - x[n-1] + 1.0 * y[n-1] -> y[n] == x[n] (passes DC)
  let mut xm1 = 0.0
  let mut ym1 = 0.0
  let mut tail_peak = 0.0
  for i in 0..<48000 {
    let x = 1.0
    let y = x - xm1 + 1.0 * ym1
    xm1 = x
    ym1 = y
    if i >= 47000 && y.abs() > tail_peak {
      tail_peak = y.abs()
    }
  }
  // Fails the < 1e-4 (-80 dB) threshold because DC passes unattenuated at 1.0
  assert_true(tail_peak >= 0.99)
}

///|
test "WM-025 negative control: linear unsaturated ladder at k=4.2 blows past 2.0 bound" {
  let sr = 48000.0
  let g = prewarp(1000.0, sr)
  let big_g = g / (1.0 + g)
  let beta = 1.0 / (1.0 + g)
  let g2 = big_g * big_g
  let k = 4.2
  let s = FixedArray::make(4, 0.0)
  let mut exceeded_bound = false
  for i in 0..<48000 {
    let x = if i == 0 { 1.0 } else { 0.0 }
    let sigma = beta * (g2 * big_g * s[0] + g2 * s[1] + big_g * s[2] + s[3])
    let y4 = (g2 * g2 * x + sigma) / (1.0 + k * g2 * g2)
    let mut u = x - k * y4
    for j in 0..<4 {
      let v = (u - s[j]) * big_g
      let y = v + s[j]
      s[j] = y + v
      u = y
    }
    if !is_finite(u) || u.abs() > 2.0 {
      exceeded_bound = true
      break
    }
  }
  assert_true(exceeded_bound)
}
