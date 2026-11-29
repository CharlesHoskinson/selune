///|
pub struct TransferRequest {
  token : @auth.Token
  tx_id : String
  from_account : String
  to_account : String
  amount : Int64
  memo : String
}

///|
pub fn TransferRequest::new(
  token : @auth.Token,
  tx_id : String,
  from_account : String,
  to_account : String,
  amount : Int64,
  memo : String,
) -> TransferRequest {
  { token, tx_id, from_account, to_account, amount, memo }
}

///|
pub struct BalanceRequest {
  token : @auth.Token
  account_id : String
}

///|
pub fn BalanceRequest::new(
  token : @auth.Token,
  account_id : String,
) -> BalanceRequest {
  { token, account_id }
}

///|
#derive(Eq, Debug)
pub(all) enum ApiResponse {
  OkTransfer(String, Int64)
  OkBalance(String, Int64)
  ErrAuth(@auth.AuthError)
  ErrForbidden(String)
  ErrRateLimited(Int64)
  ErrRateLimitImpossible(Int64)
  ErrLedger(@ledger.LedgerError)
}

///|
/// Request dispatcher orchestrating keyed HMAC auth + clock expiry, rate limiting, and double-entry posting.
pub struct Gateway {
  ledger : @ledger.Ledger
  limiter : @ratelimit.RateLimiter
  signing_key : @auth.SigningKey
}

///|
pub fn Gateway::new(
  ledger : @ledger.Ledger,
  limiter : @ratelimit.RateLimiter,
  signing_key : @auth.SigningKey,
) -> Gateway {
  { ledger, limiter, signing_key }
}

///|
/// Handles an authenticated, expiry-checked, rate-limited double-entry transfer request.
pub fn[C : @clock.Clock] Gateway::handle_transfer(
  self : Gateway,
  req : TransferRequest,
  clock : C,
) -> ApiResponse {
  let claims = match @auth.verify(self.signing_key, req.token, clock) {
    Ok(c) => c
    Err(e) => return ErrAuth(e)
  }
  if !@auth.has_scope(claims, "ledger:write") {
    return ErrForbidden("ledger:write")
  }
  match self.limiter.allow(req.token, 1L, clock) {
    @ratelimit.Allowed(_) => ()
    @ratelimit.Throttled(retry_ms) => return ErrRateLimited(retry_ms)
    @ratelimit.PermanentlyDenied(cost) => return ErrRateLimitImpossible(cost)
    @ratelimit.Unauthorized(e) => return ErrAuth(e)
  }
  let (debit, credit) = match @ledger.balanced_delta(req.amount) {
    Ok(pair) => pair
    Err(e) => return ErrLedger(e)
  }
  let entry = @ledger.Entry::new(req.tx_id, req.memo, clock.now_ms(), [
    @ledger.Posting::new(req.to_account, debit),
    @ledger.Posting::new(req.from_account, credit),
  ])
  match self.ledger.post(entry) {
    Ok(_) =>
      match self.ledger.balance(req.to_account) {
        Ok(bal) => OkTransfer(req.tx_id, bal)
        Err(e) => ErrLedger(e)
      }
    Err(e) => ErrLedger(e)
  }
}

///|
/// Handles an authenticated, expiry-checked, rate-limited account balance query.
pub fn[C : @clock.Clock] Gateway::handle_balance(
  self : Gateway,
  req : BalanceRequest,
  clock : C,
) -> ApiResponse {
  let claims = match @auth.verify(self.signing_key, req.token, clock) {
    Ok(c) => c
    Err(e) => return ErrAuth(e)
  }
  if !@auth.has_scope(claims, "ledger:read") {
    return ErrForbidden("ledger:read")
  }
  match self.limiter.allow(req.token, 1L, clock) {
    @ratelimit.Allowed(_) => ()
    @ratelimit.Throttled(retry_ms) => return ErrRateLimited(retry_ms)
    @ratelimit.PermanentlyDenied(cost) => return ErrRateLimitImpossible(cost)
    @ratelimit.Unauthorized(e) => return ErrAuth(e)
  }
  match self.ledger.balance(req.account_id) {
    Ok(bal) => OkBalance(req.account_id, bal)
    Err(e) => ErrLedger(e)
  }
}
