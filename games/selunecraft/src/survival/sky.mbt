///|
/// Continuous configurable day/night cycle and 8 Selûne lunar phases (`SC2-013`, `SC3-C-007`, `SC3-C-010`).
/// Default day length is 1200 s (`1 / 24000` per 50 ms tick); lunar phase advances by 1
/// strictly upon crossing in-game midnight (`tod == 0.75`), never at the day wrap (`1.0 -> 0.0`).

///|
pub const DAY_TICKS : Int = 24000

///|
pub const DAY_DURATION_S : Double = 1200.0

///|
pub const DEFAULT_DAY_LENGTH_S : Int32 = 1200

///|
pub const MIN_DAY_LENGTH_S : Int32 = 120

///|
pub const MAX_DAY_LENGTH_S : Int32 = 7200

///|
pub const MIDNIGHT_TOD : Double = 0.75

///|
pub const LUNAR_PHASES : Int = 8

///|
pub(all) struct SkyState {
  mut tod : Double
  mut lunar_phase : Int
  mut day_length_s : Int32
}

///|
pub fn SkyState::new(
  tod? : Double = 0.28,
  lunar_phase? : Int = 0,
  day_length_s? : Int32 = DEFAULT_DAY_LENGTH_S,
) -> SkyState {
  let p = ((lunar_phase % LUNAR_PHASES) + LUNAR_PHASES) % LUNAR_PHASES
  let dl = if day_length_s >= MIN_DAY_LENGTH_S &&
    day_length_s <= MAX_DAY_LENGTH_S {
    day_length_s
  } else {
    DEFAULT_DAY_LENGTH_S
  }
  { tod: wrap_tod(tod), lunar_phase: p, day_length_s: dl }
}

///|
/// Sets the day length in real seconds (`120..=7200`, `SC3-C-010`).
/// Rejects `<= 0` or out-of-range values without mutating the current day length.
pub fn SkyState::set_day_length(
  self : SkyState,
  seconds : Int32,
) -> Result[Unit, String] {
  if seconds <= 0 {
    return Err("day length must be positive")
  }
  if seconds < MIN_DAY_LENGTH_S || seconds > MAX_DAY_LENGTH_S {
    return Err("day length must be in 120..=7200 seconds")
  }
  self.day_length_s = seconds
  Ok(())
}

///|
pub fn SkyState::day_length(self : SkyState) -> Int32 {
  self.day_length_s
}

///|
fn wrap_tod(t : Double) -> Double {
  if t.is_nan() || t.is_inf() {
    return 0.0
  }
  let frac = t - @math.floor(t)
  if frac < 0.0 {
    frac + 1.0
  } else if frac >= 1.0 {
    0.0
  } else {
    frac
  }
}

///|
/// Advances `tod` by `dt_seconds / day_length_s` and increments `lunar_phase`
/// modulo 8 ONLY on each crossing of in-game midnight (`tod == 0.75`, `SC3-C-007`).
pub fn SkyState::step(self : SkyState, dt_seconds : Double) -> Unit {
  if dt_seconds <= 0.0 || dt_seconds.is_nan() || dt_seconds.is_inf() {
    return
  }
  let day_len = if self.day_length_s >= MIN_DAY_LENGTH_S &&
    self.day_length_s <= MAX_DAY_LENGTH_S {
    self.day_length_s.to_double()
  } else {
    DAY_DURATION_S
  }
  let prev = wrap_tod(self.tod)
  let raw = prev + dt_seconds / day_len
  let midnights = @math.floor(raw - MIDNIGHT_TOD).to_int() -
    @math.floor(prev - MIDNIGHT_TOD).to_int()
  if midnights > 0 {
    self.lunar_phase = (self.lunar_phase + midnights) % LUNAR_PHASES
  }
  let wraps = @math.floor(raw).to_int()
  let next = raw - wraps.to_double()
  // Snap floating-point near-1.0 after exact 24000 ticks back to clean 0.0 (day wrap only; no lunar phase advance)
  if next >= 0.999999999 {
    self.tod = 0.0
  } else if next < 0.0 {
    self.tod = 0.0
  } else {
    self.tod = next
  }
}

///|
/// Advances the sky clock by `dt_ms` milliseconds (`SC3-C-007`).
pub fn SkyState::advance(self : SkyState, dt_ms : Int32) -> Unit {
  if dt_ms <= 0 {
    return
  }
  self.step(dt_ms.to_double() / 1000.0)
}

///|
/// Advances by one exact 50 ms simulation tick (`1 / 24000` of a day).
pub fn SkyState::step_tick(self : SkyState) -> Unit {
  self.step(0.05)
}

///|
/// Phase display name (`0..7`).
pub fn SkyState::phase_name(self : SkyState) -> String {
  match ((self.lunar_phase % 8) + 8) % 8 {
    0 => "New Moon"
    1 => "Waxing Crescent"
    2 => "First Quarter"
    3 => "Waxing Gibbous"
    4 => "Full Selune"
    5 => "Waning Gibbous"
    6 => "Last Quarter"
    _ => "Waning Crescent"
  }
}

///|
/// Night brightness (`0.15` at New Moon .. `0.45` at Full Selûne, `SC2-013`).
pub fn lunar_night_brightness(phase : Int) -> Double {
  match ((phase % 8) + 8) % 8 {
    0 => 0.15
    1 | 7 => 0.22
    2 | 6 => 0.30
    3 | 5 => 0.38
    _ => 0.45 // 4 = Full Selûne
  }
}

///|
/// Hostile spawn rate multiplier (`1.5` at New Moon .. `0.5` at Full Selûne, `SC2-013`).
pub fn lunar_spawn_mult(phase : Int) -> Double {
  match ((phase % 8) + 8) % 8 {
    0 => 1.5
    1 | 7 => 1.25
    2 | 6 => 1.0
    3 | 5 => 0.75
    _ => 0.5 // 4 = Full Selûne
  }
}

///|
pub fn SkyState::night_brightness(self : SkyState) -> Double {
  lunar_night_brightness(self.lunar_phase)
}

///|
pub fn SkyState::spawn_mult(self : SkyState) -> Double {
  lunar_spawn_mult(self.lunar_phase)
}

///|
/// True during nighttime (`tod in [0.5, 1.0)`).
pub fn SkyState::is_night(self : SkyState) -> Bool {
  self.tod >= 0.5
}

///|
/// Smooth sky daylight factor in `[night_brightness, 1.0]`.
pub fn SkyState::daylight(self : SkyState) -> Double {
  let nb = self.night_brightness()
  let t = self.tod
  // Noon peaks at 0.25, dusk transitions 0.45..0.55, dawn transitions 0.95..0.05
  let sun = if t >= 0.05 && t <= 0.45 {
    1.0
  } else if t > 0.45 && t < 0.55 {
    1.0 - (t - 0.45) / 0.10
  } else if t >= 0.55 && t <= 0.95 {
    0.0
  } else if t > 0.95 {
    (t - 0.95) / 0.10
  } else {
    0.5 + t / 0.10
  }
  let sc = if sun < 0.0 { 0.0 } else if sun > 1.0 { 1.0 } else { sun }
  nb + (1.0 - nb) * sc
}
