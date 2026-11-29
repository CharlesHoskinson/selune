///|
pub struct BucketConfig {
  capacity : Int64
  refill_per_sec : Int64
}

///|
pub fn BucketConfig::new(capacity : Int64, refill_per_sec : Int64) -> BucketConfig {
  {
    capacity: if capacity > 0L { capacity } else { 1L },
    refill_per_sec: if refill_per_sec >= 0L { refill_per_sec } else { 0L },
  }
}

///|
pub struct BucketState {
  mut tokens : Int64
  mut last_refill_ms : Int64
  /// Preserved sub-token refill credit in milli-tokens (`[0, 999]`),
  /// so sub-second intervals accumulate cleanly without rounding loss.
  mut remainder_milli : Int64
}

///|
#derive(Eq, Debug)
pub(all) enum RateLimitDecision {
  Allowed(Int64)
  Throttled(Int64)
  /// Request cost can never be satisfied by this bucket (e.g., `cost > capacity`,
  /// or `refill_per_sec == 0` with insufficient remaining tokens).
  PermanentlyDenied(Int64)
  Unauthorized(@auth.AuthError)
}

///|
/// Per-subject token-bucket rate limiter backed by `@clock.Clock` and keyed `@auth.SigningKey`.
pub struct RateLimiter {
  config : BucketConfig
  signing_key : @auth.SigningKey
  buckets : Map[String, BucketState]
}

///|
pub fn RateLimiter::new(
  config : BucketConfig,
  signing_key : @auth.SigningKey,
) -> RateLimiter {
  { config, signing_key, buckets: Map([]) }
}

///|
/// Evaluates and debits a rate-limit bucket directly by canonicalized subject string.
/// Uses exact `BigInt` intermediate arithmetic so refill & retry calculations never overflow,
/// preserves fractional milli-token remainder across calls, and explicitly returns
/// `PermanentlyDenied` when a request can never be satisfied.
pub fn RateLimiter::allow_subject(
  self : RateLimiter,
  subject : String,
  cost : Int64,
  now_ms : Int64,
) -> RateLimitDecision {
  let effective_cost = if cost <= 0L { 1L } else { cost }
  if effective_cost > self.config.capacity {
    return PermanentlyDenied(effective_cost)
  }
  let key = @auth.normalize_subject(subject)
  let state = match self.buckets.get(key) {
    Some(s) => s
    None => {
      let fresh = {
        tokens: self.config.capacity,
        last_refill_ms: now_ms,
        remainder_milli: 0L,
      }
      self.buckets[key] = fresh
      fresh
    }
  }
  let elapsed_big = if now_ms > state.last_refill_ms {
    @bigint.BigInt::from_int64(now_ms) -
    @bigint.BigInt::from_int64(state.last_refill_ms)
  } else {
    @bigint.BigInt::from_int(0)
  }
  if elapsed_big > @bigint.BigInt::from_int(0) {
    state.last_refill_ms = now_ms
    if self.config.refill_per_sec > 0L {
      let thousand = @bigint.BigInt::from_int(1000)
      let total_milli = elapsed_big *
        @bigint.BigInt::from_int64(self.config.refill_per_sec) +
        @bigint.BigInt::from_int64(state.remainder_milli)
      let gained_big = total_milli / thousand
      let rem_big = total_milli % thousand
      let cap_big = @bigint.BigInt::from_int64(self.config.capacity)
      let cur_big = @bigint.BigInt::from_int64(state.tokens)
      if cur_big + gained_big >= cap_big {
        state.tokens = self.config.capacity
        state.remainder_milli = 0L
      } else {
        state.tokens = (cur_big + gained_big).to_int64()
        state.remainder_milli = rem_big.to_int64()
      }
    }
  }
  if state.tokens >= effective_cost {
    state.tokens = state.tokens - effective_cost
    Allowed(state.tokens)
  } else if self.config.refill_per_sec <= 0L {
    PermanentlyDenied(effective_cost)
  } else {
    // Exact overflow-safe ceil((deficit * 1000 - remainder_milli) / refill_per_sec)
    let thousand = @bigint.BigInt::from_int(1000)
    let deficit_big = @bigint.BigInt::from_int64(effective_cost) -
      @bigint.BigInt::from_int64(state.tokens)
    let needed_milli = deficit_big * thousand -
      @bigint.BigInt::from_int64(state.remainder_milli)
    let rate_big = @bigint.BigInt::from_int64(self.config.refill_per_sec)
    let retry_big = if needed_milli <= @bigint.BigInt::from_int(0) {
      @bigint.BigInt::from_int(1)
    } else {
      (needed_milli + rate_big - @bigint.BigInt::from_int(1)) / rate_big
    }
    let max_i64_big = @bigint.BigInt::from_int64(9223372036854775807L)
    let retry_ms = if retry_big > max_i64_big {
      9223372036854775807L
    } else {
      retry_big.to_int64()
    }
    Throttled(retry_ms)
  }
}

///|
/// Authenticates `token` via keyed `@auth.verify(signing_key, token, clock)` and enforces quota.
pub fn[C : @clock.Clock] RateLimiter::allow(
  self : RateLimiter,
  token : @auth.Token,
  cost : Int64,
  clock : C,
) -> RateLimitDecision {
  match @auth.verify(self.signing_key, token, clock) {
    Ok(claims) => self.allow_subject(claims.subject, cost, clock.now_ms())
    Err(err) => Unauthorized(err)
  }
}

///|
pub fn RateLimiter::remaining(self : RateLimiter, subject : String) -> Int64 {
  let key = @auth.normalize_subject(subject)
  match self.buckets.get(key) {
    Some(s) => s.tokens
    None => self.config.capacity
  }
}
