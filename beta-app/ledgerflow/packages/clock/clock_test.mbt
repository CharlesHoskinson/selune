///|
test "fake clock advances deterministically and saturates safely" {
  let clk = @clock.FakeClock::new(1000L)
  assert_eq(clk.now_ms(), 1000L)
  clk.advance(250L)
  assert_eq(clk.now_ms(), 1250L)
  // Negative advances are ignored for monotonicity
  clk.advance(-50L)
  assert_eq(clk.now_ms(), 1250L)
  clk.set_ms(9223372036854775800L)
  clk.advance(100L)
  assert_eq(clk.now_ms(), 9223372036854775807L)
}

///|
test "fixed epoch clock reports configured timestamp" {
  let w = @clock.FixedEpochClock::new(1730000000000L)
  assert_eq(w.now_ms(), 1730000000000L)
}

///|
test "is_expired and window_start boundaries" {
  assert_eq(@clock.is_expired(2000L, 1999L), false)
  assert_eq(@clock.is_expired(2000L, 2000L), true)
  assert_eq(@clock.is_expired(2000L, 2500L), true)
  assert_eq(@clock.window_start(1750L, 1000L), 1000L)
  assert_eq(@clock.window_start(2000L, 1000L), 2000L)
  assert_eq(@clock.window_start(1750L, 0L), 1750L)
  assert_eq(@clock.window_start(-50L, 1000L), 0L)
}
