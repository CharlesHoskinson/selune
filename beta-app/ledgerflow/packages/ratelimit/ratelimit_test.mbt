///|
fn rl_key() -> @auth.SigningKey {
  match @auth.SigningKey::from_string("ledgerflow-ratelimit-test-key-001") {
    Ok(k) => k
    Err(_) => abort("valid key")
  }
}

///|
test "rate limiter allows bursts, throttles excess, and preserves fractional refill" {
  let key = rl_key()
  let clk = @clock.FakeClock::new(1000L)
  let limiter = @ratelimit.RateLimiter::new(@ratelimit.BucketConfig::new(2L, 1L), key)
  let tok = match @auth.issue_token(key, "Alice:Ops", ["ledger:write"], 1000L, 60000L) {
    Ok(t) => t
    Err(_) => abort("valid token")
  }

  assert_eq(limiter.allow(tok, 1L, clk), Allowed(1L))
  assert_eq(limiter.allow(tok, 1L, clk), Allowed(0L))
  assert_eq(limiter.allow(tok, 1L, clk), Throttled(1000L))

  // 9 increments of 100ms (900ms total): still throttled, remaining wait is 100ms!
  for _i = 0; _i < 9; _i = _i + 1 {
    clk.advance(100L)
    assert_eq(limiter.allow(tok, 1L, clk) is Throttled(_), true)
  }
  // 10th increment of 100ms reaches 1000ms total -> fractional credit produces 1 full token!
  clk.advance(100L)
  assert_eq(limiter.allow(tok, 1L, clk), Allowed(0L))
  assert_eq(limiter.remaining("alice:ops"), 0L)
}

///|
test "rate limiter permanently denies impossible cost and handles overflow-safe intervals" {
  let key = rl_key()
  let clk = @clock.FakeClock::new(1000L)
  let limiter = @ratelimit.RateLimiter::new(@ratelimit.BucketConfig::new(5L, 1L), key)

  // Cost exceeding bucket capacity is permanently denied (never fake Throttled)
  assert_eq(limiter.allow_subject("alice", 6L, 1000L), PermanentlyDenied(6L))

  // Zero-refill bucket permanently denies once exhausted
  let zero_rl = @ratelimit.RateLimiter::new(@ratelimit.BucketConfig::new(1L, 0L), key)
  assert_eq(zero_rl.allow_subject("bob", 1L, 1000L), Allowed(0L))
  assert_eq(zero_rl.allow_subject("bob", 1L, 50000L), PermanentlyDenied(1L))

  // Overflow-safe huge elapsed time clamps cleanly to capacity
  assert_eq(limiter.allow_subject("carol", 5L, 1000L), Allowed(0L))
  assert_eq(limiter.allow_subject("carol", 1L, 9223372036854775807L), Allowed(4L))

  // Invalid or expired tokens rejected before debiting
  let bad = @auth.Token::new("not-a-valid-token")
  assert_eq(limiter.allow(bad, 1L, clk) is Unauthorized(MalformedToken), true)
  let short_tok = match @auth.issue_token(key, "alice", ["ledger:read"], 1000L, 500L) {
    Ok(t) => t
    Err(_) => abort("valid token")
  }
  clk.set_ms(1500L)
  assert_eq(limiter.allow(short_tok, 1L, clk) is Unauthorized(ExpiredToken(_, _)), true)
}
