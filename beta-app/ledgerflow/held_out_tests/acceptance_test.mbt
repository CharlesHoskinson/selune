///|
/// Immutable external held-out acceptance suite (Architecture Sec 9).
/// Never enters agent context packs and is NEVER mutated at runtime by verification harnesses.
fn ho_key() -> @auth.SigningKey {
  match @auth.SigningKey::from_string("held-out-independent-signing-key-v2") {
    Ok(k) => k
    Err(_) => abort("valid held-out key")
  }
}

///|
test "held-out: independent exact BigInt model matches every balance across 60 transfers" {
  let ledger = @ledger.Ledger::new()
  let accts = ["cash", "ar", "rev", "escrow"]
  let model : Map[String, @bigint.BigInt] = Map([])
  for name in accts {
    let _ = ledger.create_account(name, name, @ledger.Asset)
    model[name] = @bigint.BigInt::from_int(0)
  }
  for i = 0; i < 60; i = i + 1 {
    let src = accts[i % 4]
    let dst = accts[(i + 1) % 4]
    let amt = ((i * 37 + 13) % 500 + 1).to_int64()
    assert_eq(
      ledger.transfer("ho-" + i.to_string(), src, dst, amt, "ho", i.to_int64())
      is Ok(_),
      true,
    )
    let amt_b = @bigint.BigInt::from_int64(amt)
    model[src] = model.get(src).unwrap() - amt_b
    model[dst] = model.get(dst).unwrap() + amt_b
  }
  // Independent exact model reconciliation (does NOT rely solely on ledger.verify_conservation!)
  let mut model_sum = @bigint.BigInt::from_int(0)
  for name in accts {
    let expected = model.get(name).unwrap()
    model_sum = model_sum + expected
    assert_eq(ledger.balance(name), Ok(expected.to_int64()))
  }
  assert_eq(model_sum, @bigint.BigInt::from_int(0))
  assert_eq(ledger.entry_count(), 60)
  assert_eq(ledger.trial_balance_exact(), @bigint.BigInt::from_int(0))
}

///|
test "held-out: overflow wraparound and post-commit mutation immunity on public ledger API" {
  let ledger = @ledger.Ledger::new()
  let _ = ledger.create_account("a", "A", @ledger.Asset)
  let _ = ledger.create_account("b", "B", @ledger.Asset)
  let min_i64 = -9223372036854775808L
  let max_i64 = 9223372036854775807L

  // min_i64 + min_i64 wraps to 0 in two's complement -> MUST be rejected
  let wrap_entry = @ledger.Entry::new("ho-wrap", "wrap", 1L, [
    @ledger.Posting::new("a", min_i64),
    @ledger.Posting::new("b", min_i64),
  ])
  assert_eq(ledger.post(wrap_entry) is Err(UnbalancedEntry(_)), true)

  // Fill account b to max_i64, then +1 MUST overflow atomically without changing a or b
  assert_eq(ledger.transfer("ho-max", "a", "b", max_i64, "max", 2L) is Ok(_), true)
  assert_eq(ledger.transfer("ho-ovf", "a", "b", 1L, "ovf", 3L), Err(ArithmeticOverflow("b")))
  assert_eq(ledger.balance("a"), Ok(-max_i64))
  assert_eq(ledger.balance("b"), Ok(max_i64))

  // Defensive copy immunity: mutating caller array and returned postings cannot alter stored journal
  let ledger2 = @ledger.Ledger::new()
  let _ = ledger2.create_account("x", "X", @ledger.Asset)
  let _ = ledger2.create_account("y", "Y", @ledger.Asset)
  let raw_p = [@ledger.Posting::new("y", 100L), @ledger.Posting::new("x", -100L)]
  let e = @ledger.Entry::new("ho-immut", "m", 10L, raw_p)
  raw_p[0] = @ledger.Posting::new("y", 9999L)
  let out = match ledger2.post(e) {
    Ok(v) => v
    Err(_) => abort("expected Ok")
  }
  let ret_p = out.postings_copy()
  ret_p[0] = @ledger.Posting::new("y", 1L)
  assert_eq(
    ledger2.post(@ledger.Entry::new("ho-immut", "m", 10L, [
      @ledger.Posting::new("y", 1L),
      @ledger.Posting::new("x", -1L),
    ])),
    Err(DuplicateTransaction("ho-immut")),
  )
}

///|
test "held-out: keyed HMAC auth, expiry boundaries, and gateway enforcement" {
  let key = ho_key()
  let wrong_key = match @auth.SigningKey::from_string("wrong-external-signing-key-9999") {
    Ok(k) => k
    Err(_) => abort("valid wrong key")
  }
  let clk = @clock.FakeClock::new(1000L)
  let ledger = @ledger.Ledger::new()
  let _ = ledger.create_account("a", "A", @ledger.Asset)
  let _ = ledger.create_account("b", "B", @ledger.Asset)
  let limiter = @ratelimit.RateLimiter::new(@ratelimit.BucketConfig::new(10L, 5L), key)
  let gw = @api.Gateway::new(ledger, limiter, key)

  let tok = match @auth.issue_token(key, "svc", ["ledger:write", "ledger:read"], 1000L, 5000L) {
    Ok(t) => t
    Err(_) => abort("valid token")
  }
  let forged = match @auth.issue_token(wrong_key, "svc", ["ledger:write"], 1000L, 5000L) {
    Ok(t) => t
    Err(_) => abort("valid forged token")
  }

  // Wrong-key token rejected at gateway
  assert_eq(
    gw.handle_transfer(@api.TransferRequest::new(forged, "tx-f", "a", "b", 10L, "f"), clk),
    @api.ErrAuth(@auth.InvalidSignature),
  )

  // Boundary: now == exp - 1 (5999) succeeds; idempotent retry succeeds; conflict fails
  clk.set_ms(5999L)
  assert_eq(
    gw.handle_transfer(@api.TransferRequest::new(tok, "tx-ho-1", "a", "b", 400L, "orig"), clk),
    @api.OkTransfer("tx-ho-1", 400L),
  )
  assert_eq(
    gw.handle_transfer(@api.TransferRequest::new(tok, "tx-ho-1", "a", "b", 400L, "orig"), clk),
    @api.OkTransfer("tx-ho-1", 400L),
  )
  assert_eq(
    gw.handle_transfer(@api.TransferRequest::new(tok, "tx-ho-1", "a", "b", 999L, "conflict"), clk),
    @api.ErrLedger(@ledger.DuplicateTransaction("tx-ho-1")),
  )

  // Boundary: now == exp (6000) and now == exp + 1 (6001) MUST be rejected!
  clk.set_ms(6000L)
  assert_eq(
    gw.handle_balance(@api.BalanceRequest::new(tok, "b"), clk),
    @api.ErrAuth(@auth.ExpiredToken(6000L, 6000L)),
  )
  clk.set_ms(6001L)
  assert_eq(
    gw.handle_transfer(@api.TransferRequest::new(tok, "tx-exp", "a", "b", 1L, "exp"), clk),
    @api.ErrAuth(@auth.ExpiredToken(6000L, 6001L)),
  )
  assert_eq(ledger.verify_conservation(), true)
}

///|
test "held-out: rate limiter burst isolation, fractional refill, and permanent denial" {
  let key = ho_key()
  let clk = @clock.FakeClock::new(5000L)
  let limiter = @ratelimit.RateLimiter::new(@ratelimit.BucketConfig::new(2L, 0L), key)
  let t1 = match @auth.issue_token(key, "  Ops::User ", ["ledger:read"], 5000L, 10000L) {
    Ok(t) => t
    Err(_) => abort("valid t1")
  }
  let t2 = match @auth.issue_token(key, "ops:user", ["ledger:read"], 5000L, 10000L) {
    Ok(t) => t
    Err(_) => abort("valid t2")
  }
  assert_eq(limiter.allow(t1, 1L, clk), @ratelimit.Allowed(1L))
  assert_eq(limiter.allow(t2, 1L, clk), @ratelimit.Allowed(0L))
  // Zero-refill bucket permanently denies once empty (not fake 60s throttle)
  assert_eq(limiter.allow(t1, 1L, clk), @ratelimit.PermanentlyDenied(1L))

  // Fractional refill accumulation: 4 x 250ms at 1 token/sec -> exactly 1 token
  let rl2 = @ratelimit.RateLimiter::new(@ratelimit.BucketConfig::new(1L, 1L), key)
  assert_eq(rl2.allow_subject("frac", 1L, 0L), @ratelimit.Allowed(0L))
  assert_eq(rl2.allow_subject("frac", 1L, 250L), @ratelimit.Throttled(750L))
  assert_eq(rl2.allow_subject("frac", 1L, 500L), @ratelimit.Throttled(500L))
  assert_eq(rl2.allow_subject("frac", 1L, 750L), @ratelimit.Throttled(250L))
  assert_eq(rl2.allow_subject("frac", 1L, 1000L), @ratelimit.Allowed(0L))
  // Impossible request cost > capacity
  assert_eq(rl2.allow_subject("frac", 2L, 1000L), @ratelimit.PermanentlyDenied(2L))
}
