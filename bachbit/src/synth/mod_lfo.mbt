///|
const SQRT3 : Double = 1.7320508075688772

///|
#derive(Debug, Eq)
pub(all) enum LfoShape {
  Sine
  Triangle
  SawUp
  SawDown
  SampleHold
  Perlin
}

///|
/// Per-voice or global low-frequency oscillator with delay + fade-in envelope,
/// optional polyrhythmic tempo-sync bar ratios (e.g. 3/2, 5/4, 7/4), phase
/// randomization, and C^2 quintic Perlin interpolation. Zero allocations per block.
pub struct EnvelopedLfo {
  mut shape : LfoShape
  mut rate_hz : Double
  mut tempo_sync_bars : Double
  mut delay_sec : Double
  mut fade_in_sec : Double
  mut phase : Double
  mut elapsed_sec : Double
  mut last_rand : Double
  mut next_rand : Double
  mut current : Double
  rng : Rng
}

///|
pub fn EnvelopedLfo::new(
  shape? : LfoShape = Sine,
  rate_hz? : Double = 5.0,
  tempo_sync_bars? : Double = 0.0,
  delay_sec? : Double = 0.0,
  fade_in_sec? : Double = 0.0,
  phase? : Double = 0.0,
  phase_rand? : Double = 0.0,
  seed? : UInt = 0x51A7BEEFU,
) -> EnvelopedLfo {
  let rng = Rng::new(seed)
  let pr = clamp_double(phase_rand, 0.0, 1.0)
  let init_phase = wrap_phase(phase + rng.unipolar() * pr)
  let r0 = rng.bipolar()
  let r1 = rng.bipolar()
  {
    shape,
    rate_hz: clamp_double(rate_hz, 0.0, 200.0),
    tempo_sync_bars: clamp_double(tempo_sync_bars, 0.0, 64.0),
    delay_sec: clamp_double(delay_sec, 0.0, 30.0),
    fade_in_sec: clamp_double(fade_in_sec, 0.0, 30.0),
    phase: init_phase,
    elapsed_sec: 0.0,
    last_rand: r0,
    next_rand: r1,
    current: 0.0,
    rng,
  }
}

///|
pub fn EnvelopedLfo::reset(self : EnvelopedLfo, phase? : Double = 0.0) -> Unit {
  self.phase = wrap_phase(phase)
  self.elapsed_sec = 0.0
  self.current = 0.0
}

///|
pub fn EnvelopedLfo::set_shape(self : EnvelopedLfo, shape : LfoShape) -> Unit {
  self.shape = shape
}

///|
pub fn EnvelopedLfo::set_rate_hz(
  self : EnvelopedLfo,
  rate_hz : Double,
) -> Unit {
  self.rate_hz = clamp_double(rate_hz, 0.0, 200.0)
}

///|
pub fn EnvelopedLfo::set_tempo_sync_bars(
  self : EnvelopedLfo,
  bars : Double,
) -> Unit {
  self.tempo_sync_bars = clamp_double(bars, 0.0, 64.0)
}

///|
pub fn EnvelopedLfo::set_envelope(
  self : EnvelopedLfo,
  delay_sec : Double,
  fade_in_sec : Double,
) -> Unit {
  self.delay_sec = clamp_double(delay_sec, 0.0, 30.0)
  self.fade_in_sec = clamp_double(fade_in_sec, 0.0, 30.0)
}

///|
pub fn EnvelopedLfo::value(self : EnvelopedLfo) -> Double {
  self.current
}

///|
/// Advances one control block of duration `dt_sec` seconds (optionally synced to
/// `cycles_per_sec` bars/sec when `tempo_sync_bars > 0.0`) and returns output in `[-1.0, 1.0]`.
pub fn EnvelopedLfo::tick_block(
  self : EnvelopedLfo,
  dt_sec : Double,
  cycles_per_sec? : Double = 0.5,
) -> Double {
  if dt_sec <= 0.0 || dt_sec.is_nan() || dt_sec.is_inf() {
    return self.current
  }
  self.elapsed_sec = self.elapsed_sec + dt_sec
  let eff_rate = if self.tempo_sync_bars > 0.0 {
    let cps = clamp_double(cycles_per_sec, 0.01, 20.0)
    cps / self.tempo_sync_bars
  } else {
    self.rate_hz
  }
  let raw_next = self.phase + eff_rate * dt_sec
  if raw_next >= 1.0 {
    let wraps = raw_next.floor().to_int()
    let step_cap = if wraps > 4 { 4 } else { wraps }
    for _i = 0; _i < step_cap; _i = _i + 1 {
      self.last_rand = self.next_rand
      self.next_rand = self.rng.bipolar()
    }
  }
  self.phase = wrap_phase(raw_next)
  let p = self.phase
  let raw = match self.shape {
    Sine => @math.sin(TAU * p)
    Triangle => naive_triangle(p)
    SawUp => 2.0 * p - 1.0
    SawDown => 1.0 - 2.0 * p
    SampleHold => self.last_rand
    Perlin => {
      // C^2 quintic fade curve: 6p^5 - 15p^4 + 10p^3
      let s = p * p * p * (p * (p * 6.0 - 15.0) + 10.0)
      self.last_rand + (self.next_rand - self.last_rand) * s
    }
  }
  let env_gain = if self.elapsed_sec < self.delay_sec {
    0.0
  } else if self.fade_in_sec <= 1.0e-6 {
    1.0
  } else {
    clamp_double(
      (self.elapsed_sec - self.delay_sec) / self.fade_in_sec,
      0.0,
      1.0,
    )
  }
  self.current = clamp_double(raw * env_gain, -1.0, 1.0)
  self.current
}

///|
/// Variance-normalized Ornstein-Uhlenbeck thermal walk (Surge SST DriftLFO family):
/// `out = last * alpha + noise * sqrt(1 - alpha^2)` maintaining exact unit RMS
/// stationary variance (`~1.0`) with zero drift divergence over >100k blocks.
pub struct DriftLfo {
  alpha : Double
  beta : Double
  mut state : Double
  rng : Rng
}

///|
pub fn DriftLfo::new(
  alpha? : Double = 0.996,
  nonzero_init? : Bool = true,
  seed? : UInt = 0xD1F71F05U,
) -> DriftLfo {
  let a = clamp_double(alpha, 0.0, 0.99999)
  let b = (1.0 - a * a).sqrt()
  let rng = Rng::new(seed)
  let init_state = if nonzero_init { rng.bipolar() } else { 0.0 }
  { alpha: a, beta: b, state: init_state, rng }
}

///|
pub fn DriftLfo::value(self : DriftLfo) -> Double {
  self.state
}

///|
/// Advances one control step preserving exact unit-RMS Ornstein-Uhlenbeck variance.
/// Guaranteed finite and bounded within `[-6.0, 6.0]`.
pub fn DriftLfo::tick(self : DriftLfo) -> Double {
  // Unit-variance uniform noise in [-sqrt(3), +sqrt(3)] -> stationary Var(state) == 1.0.
  let noise = self.rng.bipolar() * SQRT3
  let next = self.state * self.alpha + noise * self.beta
  self.state = clamp_double(next, -6.0, 6.0)
  self.state
}

///|
/// Advances one control step and maps into `[-1.0, 1.0]` for direct ModMatrix routing.
pub fn DriftLfo::tick_normalized(self : DriftLfo) -> Double {
  clamp_double(self.tick() / 3.0, -1.0, 1.0)
}

///|
/// Vital-style bounded stereo 3-ODE Lorenz chaotic attractor (`sigma=10, rho=28, beta=8/3`).
/// Left and right trajectories receive a tiny initial perturbation so they diverge
/// organically into non-repeating stereo shimmer, strictly clamped to `[-1.0, 1.0]`.
pub struct LorenzChaos {
  mut rate_hz : Double
  mut xl : Double
  mut yl : Double
  mut zl : Double
  mut xr : Double
  mut yr : Double
  mut zr : Double
  mut out_l : Double
  mut out_r : Double
}

///|
pub fn LorenzChaos::new(
  rate_hz? : Double = 0.35,
  seed? : UInt = 0xC4A05001U,
) -> LorenzChaos {
  let rng = Rng::new(seed)
  let jx = rng.bipolar() * 0.4
  let jy = rng.bipolar() * 0.4
  {
    rate_hz: clamp_double(rate_hz, 0.01, 20.0),
    xl: 0.1 + jx,
    yl: 0.0 + jy,
    zl: 25.0,
    xr: 0.15 + jx,
    yr: -0.05 + jy,
    zr: 25.0,
    out_l: 0.0,
    out_r: 0.0,
  }
}

///|
pub fn LorenzChaos::set_rate_hz(self : LorenzChaos, rate_hz : Double) -> Unit {
  self.rate_hz = clamp_double(rate_hz, 0.01, 20.0)
}

///|
pub fn LorenzChaos::left(self : LorenzChaos) -> Double {
  self.out_l
}

///|
pub fn LorenzChaos::right(self : LorenzChaos) -> Double {
  self.out_r
}

///|
fn step_lorenz_rk2(
  x : Double,
  y : Double,
  z : Double,
  h : Double,
) -> (Double, Double, Double) {
  let sigma = 10.0
  let rho = 28.0
  let beta = 8.0 / 3.0
  // RK2 midpoint integration for unconditional smoothness at bounded `h <= 0.005`.
  let dx1 = sigma * (y - x)
  let dy1 = x * (rho - z) - y
  let dz1 = x * y - beta * z
  let xm = x + 0.5 * h * dx1
  let ym = y + 0.5 * h * dy1
  let zm = z + 0.5 * h * dz1
  let dx2 = sigma * (ym - xm)
  let dy2 = xm * (rho - zm) - ym
  let dz2 = xm * ym - beta * zm
  let nx = x + h * dx2
  let ny = y + h * dy2
  let nz = z + h * dz2
  if !nx.is_finite() ||
    !ny.is_finite() ||
    !nz.is_finite() ||
    nx.abs() > 60.0 ||
    ny.abs() > 60.0 ||
    nz.abs() > 80.0 {
    (0.1, 0.0, 25.0)
  } else {
    (nx, ny, nz)
  }
}

///|
/// Advances both stereo Lorenz trajectories by `dt_sec` seconds and returns `(left, right)`
/// normalized cleanly within `[-1.0, 1.0]`.
pub fn LorenzChaos::tick_block(
  self : LorenzChaos,
  dt_sec : Double,
) -> (Double, Double) {
  if dt_sec <= 0.0 || dt_sec.is_nan() || dt_sec.is_inf() {
    return (self.out_l, self.out_r)
  }
  let total_h = clamp_double(self.rate_hz * dt_sec * 1.2, 0.0, 0.04)
  let substeps = if total_h > 0.005 {
    let s = (total_h / 0.005).ceil().to_int()
    if s > 8 { 8 } else { s }
  } else {
    1
  }
  let h = total_h / substeps.to_double()
  for _i = 0; _i < substeps; _i = _i + 1 {
    let (nxl, nyl, nzl) = step_lorenz_rk2(self.xl, self.yl, self.zl, h)
    self.xl = nxl
    self.yl = nyl
    self.zl = nzl
    let (nxr, nyr, nzr) = step_lorenz_rk2(self.xr, self.yr, self.zr, h)
    self.xr = nxr
    self.yr = nyr
    self.zr = nzr
  }
  self.out_l = clamp_double(self.xl / 20.0, -1.0, 1.0)
  self.out_r = clamp_double(self.xr / 20.0, -1.0, 1.0)
  (self.out_l, self.out_r)
}

///|
/// Per-voice deterministic analog component tolerance ("Vintage / Slop" knob):
/// generates bounded pitch cents (`+/-4..10`), filter cutoff multiplier (`+/-4..8%`),
/// envelope time multiplier (`+/-6%`), and micro-pan offset (`+/-5%`).
pub(all) struct VoiceAnalogSlop {
  vintage : Double
  pitch_cents : Double
  cutoff_mul : Double
  env_time_mul : Double
  pan_offset : Double
  voice_random : Double
}

///|
pub fn VoiceAnalogSlop::new(
  vintage? : Double = 0.3,
  seed? : UInt = 0x19780005U,
) -> VoiceAnalogSlop {
  let v = clamp_double(vintage, 0.0, 1.0)
  let rng = Rng::new(seed)
  // Triangularly distributed samples in [-1, 1] cluster naturally near nominal spec.
  let t_pitch = 0.5 * (rng.bipolar() + rng.bipolar())
  let t_cut = 0.5 * (rng.bipolar() + rng.bipolar())
  let t_env = 0.5 * (rng.bipolar() + rng.bipolar())
  let t_pan = 0.5 * (rng.bipolar() + rng.bipolar())
  let vr = rng.bipolar()
  if v <= 0.0 {
    {
      vintage: 0.0,
      pitch_cents: 0.0,
      cutoff_mul: 1.0,
      env_time_mul: 1.0,
      pan_offset: 0.0,
      voice_random: vr,
    }
  } else {
    {
      vintage: v,
      pitch_cents: t_pitch * (10.0 * v),
      cutoff_mul: 1.0 + t_cut * (0.08 * v),
      env_time_mul: 1.0 + t_env * (0.06 * v),
      pan_offset: t_pan * (0.05 * v),
      voice_random: vr,
    }
  }
}

///|
/// Frequency ratio `2^(pitch_cents / 1200)` induced by this voice's analog pitch tolerance.
pub fn VoiceAnalogSlop::pitch_ratio(self : VoiceAnalogSlop) -> Double {
  @math.pow(2.0, self.pitch_cents / 1200.0)
}

///|
/// Faust-style asymmetric one-pole slew limiter (`si.lag_ud(up_tau, down_tau)`).
/// Smooths rapid modulation jumps click-free without allocating memory.
pub struct AsymSlew {
  mut up_tau : Double
  mut down_tau : Double
  mut state : Double
  mut initialized : Bool
}

///|
pub fn AsymSlew::new(
  up_tau? : Double = 0.004,
  down_tau? : Double = 0.015,
  initial? : Double = 0.0,
) -> AsymSlew {
  let init_v = if initial.is_finite() { initial } else { 0.0 }
  {
    up_tau: clamp_double(up_tau, 0.0, 10.0),
    down_tau: clamp_double(down_tau, 0.0, 10.0),
    state: init_v,
    initialized: false,
  }
}

///|
pub fn AsymSlew::reset(self : AsymSlew, value? : Double = 0.0) -> Unit {
  self.state = if value.is_finite() { value } else { 0.0 }
  self.initialized = true
}

///|
pub fn AsymSlew::set_taus(
  self : AsymSlew,
  up_tau : Double,
  down_tau : Double,
) -> Unit {
  self.up_tau = clamp_double(up_tau, 0.0, 10.0)
  self.down_tau = clamp_double(down_tau, 0.0, 10.0)
}

///|
pub fn AsymSlew::value(self : AsymSlew) -> Double {
  self.state
}

///|
/// Advances slew toward `target` over time step `dt_sec`. Non-finite targets are ignored.
pub fn AsymSlew::tick(
  self : AsymSlew,
  target : Double,
  dt_sec : Double,
) -> Double {
  if !target.is_finite() || dt_sec <= 0.0 || !dt_sec.is_finite() {
    return self.state
  }
  if !self.initialized {
    self.state = target
    self.initialized = true
    return self.state
  }
  let tau = if target >= self.state { self.up_tau } else { self.down_tau }
  if tau <= 1.0e-6 {
    self.state = target
  } else {
    let alpha = 1.0 - @math.exp(-dt_sec / tau)
    self.state = self.state + alpha * (target - self.state)
  }
  self.state
}
