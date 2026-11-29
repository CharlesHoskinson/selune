///|
/// Monotonic millisecond clock abstraction used across auth, ratelimit, and api.
pub(open) trait Clock {
  fn now_ms(Self) -> Int64
}

///|
/// Deterministic mutable clock for tests, simulations, and reproducible CLI demos.
pub struct FakeClock {
  mut current_ms : Int64
}

///|
pub fn FakeClock::new(start_ms : Int64) -> FakeClock {
  { current_ms: start_ms }
}

///|
pub fn FakeClock::advance(self : FakeClock, delta_ms : Int64) -> Unit {
  if delta_ms > 0L {
    let max_i64 = 9223372036854775807L
    if self.current_ms > max_i64 - delta_ms {
      self.current_ms = max_i64
    } else {
      self.current_ms = self.current_ms + delta_ms
    }
  }
}

///|
pub fn FakeClock::set_ms(self : FakeClock, ms : Int64) -> Unit {
  self.current_ms = ms
}

///|
pub fn FakeClock::now_ms(self : FakeClock) -> Int64 {
  self.current_ms
}

///|
pub impl Clock for FakeClock with fn now_ms(self) {
  self.current_ms
}

///|
/// Deterministic immutable clock pinned to an explicit configured timestamp
/// (for reproducible replays and offline fixtures; does not query host OS wall time).
pub struct FixedEpochClock {
  epoch_ms : Int64
}

///|
pub fn FixedEpochClock::new(epoch_ms : Int64) -> FixedEpochClock {
  { epoch_ms, }
}

///|
pub fn FixedEpochClock::now_ms(self : FixedEpochClock) -> Int64 {
  self.epoch_ms
}

///|
pub impl Clock for FixedEpochClock with fn now_ms(self) {
  self.epoch_ms
}

///|
/// Returns true when a deadline `expires_at_ms` has been reached or passed.
pub fn is_expired(expires_at_ms : Int64, now_ms : Int64) -> Bool {
  now_ms >= expires_at_ms
}

///|
/// Aligns `now_ms` to the start of a tumbling time window of length `window_ms`.
pub fn window_start(now_ms : Int64, window_ms : Int64) -> Int64 {
  if window_ms <= 0L {
    return now_ms
  }
  if now_ms < 0L {
    return 0L
  }
  (now_ms / window_ms) * window_ms
}
