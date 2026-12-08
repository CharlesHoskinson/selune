///|
pub const MSEG_MAX_STAGES : Int = 8

///|
/// Carson's Rule anti-aliasing FM modulation index ceiling (CCRMA / Chowning):
/// `I_max = (sr * safety_ratio - |fc|) / max(|fm|, 1.0)`.
/// Keeps Bessel sidebands below Nyquist and prevents aliasing blow-up.
pub fn carson_fm_index_cap(
  carrier_hz : Double,
  mod_hz : Double,
  sample_rate : Double,
  safety_ratio? : Double = 0.45,
) -> Double {
  if !carrier_hz.is_finite() ||
    !mod_hz.is_finite() ||
    !sample_rate.is_finite() ||
    sample_rate <= 0.0 {
    return 0.0
  }
  let nyq = sample_rate * clamp_double(safety_ratio, 0.1, 0.49)
  let headroom = nyq - carrier_hz.abs()
  if headroom <= 0.0 {
    return 0.0
  }
  let denom = if mod_hz.abs() < 1.0 { 1.0 } else { mod_hz.abs() }
  clamp_double(headroom / denom, 0.0, 64.0)
}

///|
/// Clamps a raw FM modulation index safely beneath Carson's anti-aliasing bound.
pub fn clamp_fm_index_carson(
  raw_index : Double,
  carrier_hz : Double,
  mod_hz : Double,
  sample_rate : Double,
  safety_ratio? : Double = 0.45,
) -> Double {
  if !raw_index.is_finite() {
    return 0.0
  }
  let cap = carson_fm_index_cap(
    carrier_hz,
    mod_hz,
    sample_rate,
    safety_ratio~,
  )
  clamp_double(raw_index, 0.0, cap)
}

///|
#derive(Debug, Eq)
pub(all) enum MsegCurve {
  Linear
  Exponential(Double)
}

///|
fn eval_mseg_curve(progress : Double, curve_tension : Double) -> Double {
  let x = clamp_double(progress, 0.0, 1.0)
  if curve_tension.abs() <= 1.0e-4 {
    x
  } else {
    let k = clamp_double(curve_tension, -12.0, 12.0)
    let denom = 1.0 - @math.exp(-k)
    if denom.abs() <= 1.0e-9 {
      x
    } else {
      (1.0 - @math.exp(-k * x)) / denom
    }
  }
}

///|
fn curve_to_tension(c : MsegCurve) -> Double {
  match c {
    Linear => 0.0
    Exponential(k) => clamp_double(k, -12.0, 12.0)
  }
}

///|
/// Zero-allocation Multi-Stage Breakpoint Envelope (`MsegEnv`) with up to 8 pre-allocated
/// stages, optional sustain hold or looping segment (`loop_start..=sustain_stage`),
/// dedicated release stage, and per-segment linear/exponential tension curves.
pub struct MsegEnv {
  stage_durs : FixedArray[Double]
  stage_levels : FixedArray[Double]
  stage_tensions : FixedArray[Double]
  mut num_stages : Int
  mut sustain_stage : Int
  mut loop_start : Int
  mut release_stage : Int
  mut current_stage : Int
  mut stage_time : Double
  mut start_level : Double
  mut level : Double
  mut velocity : Double
  mut gate_open : Bool
  mut active : Bool
}

///|
pub fn MsegEnv::new() -> MsegEnv {
  {
    stage_durs: FixedArray::make(MSEG_MAX_STAGES, 0.05),
    stage_levels: FixedArray::make(MSEG_MAX_STAGES, 0.0),
    stage_tensions: FixedArray::make(MSEG_MAX_STAGES, 0.0),
    num_stages: 0,
    sustain_stage: -1,
    loop_start: -1,
    release_stage: -1,
    current_stage: 0,
    stage_time: 0.0,
    start_level: 0.0,
    level: 0.0,
    velocity: 1.0,
    gate_open: false,
    active: false,
  }
}

///|
/// Appends one stage `(duration_sec, target_level, curve)` up to `MSEG_MAX_STAGES`.
pub fn MsegEnv::add_stage(
  self : MsegEnv,
  duration_sec : Double,
  target_level : Double,
  curve? : MsegCurve = Linear,
) -> Bool {
  if self.num_stages >= MSEG_MAX_STAGES {
    return false
  }
  let idx = self.num_stages
  self.stage_durs[idx] = clamp_double(duration_sec, 0.0, 60.0)
  self.stage_levels[idx] = clamp_double(target_level, 0.0, 1.0)
  self.stage_tensions[idx] = curve_to_tension(curve)
  self.num_stages = idx + 1
  true
}

///|
/// Configures sustain/loop/release stage indices (`-1` disables a marker).
pub fn MsegEnv::set_markers(
  self : MsegEnv,
  sustain_stage? : Int = -1,
  loop_start? : Int = -1,
  release_stage? : Int = -1,
) -> Unit {
  self.sustain_stage = sustain_stage
  self.loop_start = loop_start
  self.release_stage = release_stage
}

///|
/// Chowning / DX7-style 4-rate, 4-level FM-index decay preset:
/// fast bright transient (`L1=1.0`), sharp initial drop (`L2=body_level`),
/// warm held plateau (`L3=sustain_level`), smooth release to `0.0`.
pub fn MsegEnv::dx7_fm_decay(
  attack_sec? : Double = 0.004,
  decay1_sec? : Double = 0.075,
  decay2_sec? : Double = 0.35,
  release_sec? : Double = 0.25,
  body_level? : Double = 0.42,
  sustain_level? : Double = 0.16,
) -> MsegEnv {
  let e = MsegEnv::new()
  let _ = e.add_stage(attack_sec, 1.0, curve=Exponential(4.0))
  let _ = e.add_stage(decay1_sec, body_level, curve=Exponential(5.0))
  let _ = e.add_stage(decay2_sec, sustain_level, curve=Exponential(3.5))
  let _ = e.add_stage(release_sec, 0.0, curve=Exponential(4.5))
  e.set_markers(sustain_stage=2, loop_start=-1, release_stage=3)
  e
}

///|
/// Chowning brass spectral bloom preset (`0 -> 1.0 -> 0.65 -> 0.55 -> 0.0`).
pub fn MsegEnv::brass_bloom(
  attack_sec? : Double = 0.08,
  settle_sec? : Double = 0.14,
  sustain_sec? : Double = 0.4,
  release_sec? : Double = 0.22,
) -> MsegEnv {
  let e = MsegEnv::new()
  let _ = e.add_stage(attack_sec, 1.0, curve=Exponential(-2.5))
  let _ = e.add_stage(settle_sec, 0.65, curve=Exponential(3.0))
  let _ = e.add_stage(sustain_sec, 0.55, curve=Linear)
  let _ = e.add_stage(release_sec, 0.0, curve=Exponential(4.0))
  e.set_markers(sustain_stage=2, loop_start=-1, release_stage=3)
  e
}

///|
/// Looping pad swell preset: attacks to `0.85`, oscillates smoothly between `0.45` and
/// `0.95` while the gate remains open, and releases smoothly on `note_off`.
pub fn MsegEnv::looping_pad_swell(
  attack_sec? : Double = 0.35,
  swell_down_sec? : Double = 0.9,
  swell_up_sec? : Double = 0.9,
  release_sec? : Double = 0.8,
) -> MsegEnv {
  let e = MsegEnv::new()
  let _ = e.add_stage(attack_sec, 0.85, curve=Exponential(2.5))
  let _ = e.add_stage(swell_down_sec, 0.45, curve=Linear)
  let _ = e.add_stage(swell_up_sec, 0.95, curve=Linear)
  let _ = e.add_stage(release_sec, 0.0, curve=Exponential(4.0))
  e.set_markers(sustain_stage=2, loop_start=1, release_stage=3)
  e
}

///|
pub fn MsegEnv::stage_count(self : MsegEnv) -> Int {
  self.num_stages
}

///|
pub fn MsegEnv::level(self : MsegEnv) -> Double {
  self.level
}

///|
pub fn MsegEnv::is_active(self : MsegEnv) -> Bool {
  self.active
}

///|
pub fn MsegEnv::note_on(
  self : MsegEnv,
  velocity? : Double = 1.0,
  smooth_retrigger? : Bool = true,
) -> Unit {
  if self.num_stages <= 0 {
    self.active = false
    self.level = 0.0
    return
  }
  self.velocity = clamp_double(velocity, 0.0, 1.0)
  self.start_level = if smooth_retrigger { self.level } else { 0.0 }
  self.level = self.start_level
  self.current_stage = 0
  self.stage_time = 0.0
  self.gate_open = true
  self.active = true
}

///|
pub fn MsegEnv::note_off(self : MsegEnv) -> Unit {
  if !self.active {
    return
  }
  self.gate_open = false
  if self.release_stage >= 0 && self.release_stage < self.num_stages {
    self.start_level = self.level
    self.current_stage = self.release_stage
    self.stage_time = 0.0
  }
}

///|
/// Advances the MSEG by `dt_sec` seconds with zero heap allocations.
pub fn MsegEnv::tick_block(self : MsegEnv, dt_sec : Double) -> Double {
  if !self.active ||
    self.num_stages <= 0 ||
    dt_sec <= 0.0 ||
    !dt_sec.is_finite() {
    return self.level
  }
  let mut remaining = dt_sec
  let mut guard_iters = 0
  while remaining > 0.0 && self.active && guard_iters < 16 {
    guard_iters = guard_iters + 1
    let idx = self.current_stage
    if idx < 0 || idx >= self.num_stages {
      self.active = false
      break
    }
    let dur = self.stage_durs[idx]
    let target = self.stage_levels[idx] * self.velocity
    let tension = self.stage_tensions[idx]
    let left = dur - self.stage_time
    if dur <= 1.0e-7 || remaining >= left {
      // Complete this stage.
      self.level = target
      remaining = if dur <= 1.0e-7 { remaining } else { remaining - left }
      self.stage_time = 0.0
      self.start_level = target
      if self.gate_open && idx == self.sustain_stage {
        if self.loop_start >= 0 && self.loop_start <= self.sustain_stage {
          self.current_stage = self.loop_start
        } else {
          // Hold steadily at sustain stage until gate closes.
          remaining = 0.0
        }
      } else {
        let next_idx = idx + 1
        if next_idx >= self.num_stages {
          self.active = false
          remaining = 0.0
        } else {
          self.current_stage = next_idx
        }
      }
    } else {
      self.stage_time = self.stage_time + remaining
      let frac = eval_mseg_curve(self.stage_time / dur, tension)
      self.level = self.start_level + (target - self.start_level) * frac
      remaining = 0.0
    }
  }
  self.level = clamp_double(self.level, 0.0, 1.0)
  self.level
}

///|
/// Convenience per-sample wrapper at `sample_rate` Hz.
pub fn MsegEnv::tick(self : MsegEnv, sample_rate : Double) -> Double {
  if sample_rate <= 0.0 || !sample_rate.is_finite() {
    return self.level
  }
  self.tick_block(1.0 / sample_rate)
}

///|
/// Advances this MSEG as an FM modulation index envelope scaled by `peak_index`,
/// strictly enforcing Carson's anti-aliasing bound `(sr * 0.45 - |fc|) / max(|fm|, 1.0)`.
pub fn MsegEnv::tick_carson_fm(
  self : MsegEnv,
  dt_sec : Double,
  peak_index : Double,
  carrier_hz : Double,
  mod_hz : Double,
  sample_rate : Double,
) -> Double {
  let raw = self.tick_block(dt_sec) * clamp_double(peak_index, 0.0, 64.0)
  clamp_fm_index_carson(raw, carrier_hz, mod_hz, sample_rate)
}
