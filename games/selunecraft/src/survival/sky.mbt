///|
/// Continuous 20-minute day/night cycle and 8 Selûne lunar phases (`SC2-013`).
/// `tod` advances at `1 / 24000` per 50 ms tick (`1 / 1200` per second); lunar phase
/// advances by 1 each full day cycle (`0 = New Moon` .. `4 = Full Selûne` .. `7 = Waning Crescent`).

///|
pub const DAY_TICKS : Int = 24000

///|
pub const DAY_DURATION_S : Double = 1200.0

///|
pub const LUNAR_PHASES : Int = 8

///|
pub(all) struct SkyState {
  mut tod : Double
  mut lunar_phase : Int
}

///|
pub fn SkyState::new(tod? : Double = 0.28, lunar_phase? : Int = 0) -> SkyState {
  let p = ((lunar_phase % LUNAR_PHASES) + LUNAR_PHASES) % LUNAR_PHASES
  { tod: wrap_tod(tod), lunar_phase: p }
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
/// Advances `tod` by `dt_seconds / 1200.0` (1/24000 per 50 ms tick) and increments
/// `lunar_phase` modulo 8 on each full day wrap.
pub fn SkyState::step(self : SkyState, dt_seconds : Double) -> Unit {
  if dt_seconds <= 0.0 || dt_seconds.is_nan() || dt_seconds.is_inf() {
    return
  }
  let raw = self.tod + dt_seconds / DAY_DURATION_S
  let wraps = @math.floor(raw).to_int()
  if wraps > 0 {
    self.lunar_phase = (self.lunar_phase + wraps) % LUNAR_PHASES
  }
  let next = raw - wraps.to_double()
  // Snap floating-point near-1.0 after exact 24000 ticks back to clean 0.0
  if next >= 0.999999999 {
    self.tod = 0.0
    self.lunar_phase = (self.lunar_phase + 1) % LUNAR_PHASES
  } else if next < 0.0 {
    self.tod = 0.0
  } else {
    self.tod = next
  }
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
