///|
fn main {
  let signing_key = match
    @auth.SigningKey::from_string("ledgerflow-demo-hmac-signing-key-v2") {
    Ok(k) => k
    Err(_) => abort("invalid demo key")
  }
  let clk = @clock.FakeClock::new(1700000000000L)
  let ledger = @ledger.Ledger::new()
  let _ = ledger.create_account("revenue", "Operating Revenue", @ledger.Revenue)
  let _ = ledger.create_account("cash", "Primary Cash", @ledger.Asset)
  let _ = ledger.create_account("escrow", "Customer Escrow", @ledger.Liability)

  let limiter = @ratelimit.RateLimiter::new(
    @ratelimit.BucketConfig::new(5L, 2L),
    signing_key,
  )
  let gw = @api.Gateway::new(ledger, limiter, signing_key)

  let admin_tok = match
    @auth.issue_token(
      signing_key,
      "  Treasury::Operator  ",
      ["ledger:read", "ledger:write"],
      clk.now_ms(),
      60000L,
    ) {
    Ok(t) => t
    Err(_) => abort("failed to issue demo token")
  }
  let principal = @auth.extract_principal("Principal  Treasury::Operator ")

  let r1 = gw.handle_transfer(
    @api.TransferRequest::new(
      admin_tok,
      "tx-demo-001",
      "revenue",
      "cash",
      10000L,
      "settlement batch #1",
    ),
    clk,
  )
  clk.advance(500L)
  let r1_retry = gw.handle_transfer(
    @api.TransferRequest::new(
      admin_tok,
      "tx-demo-001",
      "revenue",
      "cash",
      10000L,
      "settlement batch #1",
    ),
    clk,
  )
  clk.advance(500L)
  let r2 = gw.handle_transfer(
    @api.TransferRequest::new(
      admin_tok,
      "tx-demo-002",
      "cash",
      "escrow",
      2500L,
      "escrow reserve",
    ),
    clk,
  )
  let cash_bal = gw.handle_balance(@api.BalanceRequest::new(admin_tok, "cash"), clk)
  clk.advance(60000L)
  let expired_res = gw.handle_balance(
    @api.BalanceRequest::new(admin_tok, "cash"),
    clk,
  )

  println("ledgerflow-cli demo")
  println("principal=" + principal)
  println("tx1_ok=" + (r1 == @api.OkTransfer("tx-demo-001", 10000L)).to_string())
  println(
    "tx1_idempotent=" +
    (r1_retry == @api.OkTransfer("tx-demo-001", 10000L)).to_string(),
  )
  println("tx2_ok=" + (r2 == @api.OkTransfer("tx-demo-002", 2500L)).to_string())
  println("cash_bal_ok=" + (cash_bal == @api.OkBalance("cash", 7500L)).to_string())
  println(
    "expired_rejected=" +
    (expired_res is @api.ErrAuth(@auth.ExpiredToken(_, _))).to_string(),
  )
  println("entries=" + ledger.entry_count().to_string())
  println("trial_balance=" + ledger.trial_balance().to_string())
  println("conservation=" + ledger.verify_conservation().to_string())
}
