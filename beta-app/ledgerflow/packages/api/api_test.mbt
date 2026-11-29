///|
test "gateway enforces HMAC auth, clock expiry, scope checks, and throttling" {
  let key = match @auth.SigningKey::from_string("ledgerflow-api-test-signing-key-01") {
    Ok(k) => k
    Err(_) => abort("valid key")
  }
  let clk = @clock.FakeClock::new(10000L)
  let ledger = @ledger.Ledger::new()
  let _ = ledger.create_account("revenue", "Revenue", @ledger.Revenue)
  let _ = ledger.create_account("cash", "Cash", @ledger.Asset)
  let limiter = @ratelimit.RateLimiter::new(@ratelimit.BucketConfig::new(2L, 1L), key)
  let gw = @api.Gateway::new(ledger, limiter, key)

  let writer_tok = match @auth.issue_token(
    key,
    "treasury:bot",
    ["ledger:read", "ledger:write"],
    10000L,
    30000L,
  ) {
    Ok(t) => t
    Err(_) => abort("valid writer token")
  }
  let reader_tok = match @auth.issue_token(
    key,
    "audit:bot",
    ["ledger:read"],
    10000L,
    30000L,
  ) {
    Ok(t) => t
    Err(_) => abort("valid reader token")
  }

  // Reader cannot transfer
  let denied = gw.handle_transfer(
    @api.TransferRequest::new(reader_tok, "tx-0", "revenue", "cash", 100L, "nope"),
    clk,
  )
  assert_eq(denied, ErrForbidden("ledger:write"))

  // Writer posts transfer and queries balance
  let ok1 = gw.handle_transfer(
    @api.TransferRequest::new(writer_tok, "tx-1", "revenue", "cash", 750L, "sale"),
    clk,
  )
  assert_eq(ok1, OkTransfer("tx-1", 750L))
  let bal1 = gw.handle_balance(@api.BalanceRequest::new(writer_tok, "cash"), clk)
  assert_eq(bal1, OkBalance("cash", 750L))

  // Third immediate call hits rate limit without corrupting ledger
  let limited = gw.handle_transfer(
    @api.TransferRequest::new(writer_tok, "tx-2", "revenue", "cash", 50L, "burst"),
    clk,
  )
  assert_eq(limited is ErrRateLimited(_), true)

  // Advancing clock past token expiry rejects requests with ErrAuth(ExpiredToken)
  clk.set_ms(40000L)
  let expired = gw.handle_balance(@api.BalanceRequest::new(writer_tok, "cash"), clk)
  assert_eq(expired is ErrAuth(ExpiredToken(40000L, 40000L)), true)

  assert_eq(ledger.verify_conservation(), true)
  assert_eq(ledger.entry_count(), 1)
}
