///|
test "SplitMix64 determinism and bounds" {
  let a = @time.SplitMix64::new(0x123456789abcdef0UL)
  let b = @time.SplitMix64::new(0x123456789abcdef0UL)
  for _ in 0..<500 {
    let ua = a.next_u64()
    let ub = b.next_u64()
    assert_eq(ua, ub)
  }
  let r = @time.SplitMix64::new(42UL)
  for _ in 0..<2000 {
    let u = r.next_unit()
    assert_true(u >= 0.0 && u < 1.0)
    let s = r.next_signed()
    assert_true(s >= -1.0 && s < 1.0)
    let k = r.next_range(13)
    assert_true(k >= 0 && k < 13)
  }
  assert_eq(r.next_range(1), 0)
  assert_eq(r.next_range(0), 0)
  assert_eq(r.next_range(-5), 0)
}

///|
fn lag1_autocorr(xs : Array[Double]) -> Double {
  let n = xs.length()
  let mut mean = 0.0
  for x in xs {
    mean = mean + x
  }
  mean = mean / n.to_double()
  let mut num = 0.0
  let mut den = 0.0
  for i in 0..<n {
    let d = xs[i] - mean
    den = den + d * d
    if i + 1 < n {
      num = num + d * (xs[i + 1] - mean)
    }
  }
  if den <= 1.0e-15 {
    0.0
  } else {
    num / den
  }
}

///|
test "PinkVoss bounds, determinism, reset, and alpha spectral monotonicity" {
  let p1 = @time.PinkVoss::new(987654321UL, alpha=1.0)
  let p2 = @time.PinkVoss::new(987654321UL, alpha=1.0)
  assert_eq(p1.octaves(), 16)
  assert_eq(p1.alpha(), 1.0)
  let first_run : Array[Double] = []
  for _ in 0..<4096 {
    let s1 = p1.next_sample()
    let s2 = p2.next()
    assert_eq(s1, s2)
    assert_true(s1 >= -1.0 && s1 <= 1.0)
    first_run.push(s1)
  }
  p1.reset()
  for i in 0..<64 {
    assert_eq(p1.next_sample(), first_run[i])
  }
  // White (alpha=0.0) < Pink (alpha=1.0) < Brownian (alpha=2.0) lag-1 autocorrelation
  let white_gen = @time.PinkVoss::new(777UL, alpha=0.0)
  let pink_gen = @time.PinkVoss::new(777UL, alpha=1.0)
  let red_gen = @time.PinkVoss::new(777UL, alpha=2.0)
  let white_xs : Array[Double] = []
  let pink_xs : Array[Double] = []
  let red_xs : Array[Double] = []
  for _ in 0..<4096 {
    let w = white_gen.next_sample()
    let pk = pink_gen.next_sample()
    let rd = red_gen.next_sample()
    assert_true(w >= -1.0 && w <= 1.0)
    assert_true(pk >= -1.0 && pk <= 1.0)
    assert_true(rd >= -1.0 && rd <= 1.0)
    white_xs.push(w)
    pink_xs.push(pk)
    red_xs.push(rd)
  }
  let c_white = lag1_autocorr(white_xs)
  let c_pink = lag1_autocorr(pink_xs)
  let c_red = lag1_autocorr(red_xs)
  assert_true(c_white < 0.15)
  assert_true(c_pink > 0.50 && c_pink < 0.96)
  assert_true(c_red > 0.96)
  assert_true(c_white < c_pink && c_pink < c_red)
  // Alpha clamping negative control
  let clamped_lo = @time.PinkVoss::new(1UL, alpha=-3.0)
  let clamped_hi = @time.PinkVoss::new(1UL, alpha=9.0)
  assert_eq(clamped_lo.alpha(), 0.0)
  assert_eq(clamped_hi.alpha(), 2.0)
}
