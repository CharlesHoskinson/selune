///|
/// Configuration parameters for Extended Karplus-Strong plucked string synthesis.
#derive(Debug, Eq)
pub(all) struct WaveguideConfig {
  sample_rate : Double
  max_delay : Int
  damping_gain : Double
  brightness : Double
  pluck_position : Double
  pick_direction : Double
  dispersion : Double
}

///|
pub fn WaveguideConfig::default(sample_rate? : Double = 48000.0) -> WaveguideConfig {
  {
    sample_rate: sanitize_sample_rate(sample_rate),
    max_delay: 4096,
    damping_gain: 0.996,
    brightness: 0.65,
    pluck_position: 0.28,
    pick_direction: 0.25,
    dispersion: 0.0,
  }
}

///|
/// Extended Karplus-Strong waveguide string with:
/// - Preallocated circular delay line (`FixedArray[Double]`)
/// - 1st-order Thiran fractional allpass interpolation (`Delta in [0.1, 1.1]`)
/// - Pick-direction lowpass + pick-position comb excitation
/// - Brightness damping lowpass with loop gain strictly clamped `<= 0.9995`
/// - Optional 4-stage allpass dispersion cascade + 20 Hz DC blocker
pub struct WaveguideString {
  priv sample_rate : Double
  priv capacity : Int
  priv delay_line : FixedArray[Double]
  priv exc_buf : FixedArray[Double]
  priv disp_x1 : FixedArray[Double]
  priv disp_y1 : FixedArray[Double]
  priv mut write_idx : Int
  priv mut int_delay : Int
  priv mut allpass_delay : Double
  priv mut allpass_eta : Double
  priv mut ap_x1 : Double
  priv mut ap_y1 : Double
  priv mut loop_gain : Double
  priv mut lp_alpha : Double
  priv mut lp_state : Double
  priv mut disp_coeff : Double
  priv dc_coef : Double
  priv mut dc_x1 : Double
  priv mut dc_y1 : Double
  priv mut pluck_position : Double
  priv mut pick_direction : Double
  priv rng : Rng
}

///|
pub fn WaveguideString::new(
  sample_rate? : Double = 48000.0,
  max_delay? : Int = 4096,
  seed? : UInt = 0x12345678U,
) -> WaveguideString {
  let sr = sanitize_sample_rate(sample_rate)
  let cap = if max_delay < 64 {
    64
  } else if max_delay > 32768 {
    32768
  } else {
    max_delay
  }
  let dc_coef = clamp_double(1.0 - TAU * 20.0 / sr, 0.9, 0.9995)
  let s : WaveguideString = {
    sample_rate: sr,
    capacity: cap,
    delay_line: FixedArray::make(cap, 0.0),
    exc_buf: FixedArray::make(cap, 0.0),
    disp_x1: FixedArray::make(4, 0.0),
    disp_y1: FixedArray::make(4, 0.0),
    write_idx: 0,
    int_delay: 100,
    allpass_delay: 0.5,
    allpass_eta: (1.0 - 0.5) / (1.0 + 0.5),
    ap_x1: 0.0,
    ap_y1: 0.0,
    loop_gain: 0.996,
    lp_alpha: 0.35,
    lp_state: 0.0,
    disp_coeff: 0.0,
    dc_coef,
    dc_x1: 0.0,
    dc_y1: 0.0,
    pluck_position: 0.28,
    pick_direction: 0.25,
    rng: Rng::new(seed),
  }
  s.set_frequency(220.0)
  s
}

///|
pub fn WaveguideString::from_config(
  cfg : WaveguideConfig,
  seed? : UInt = 0x12345678U,
) -> WaveguideString {
  let s = WaveguideString::new(
    sample_rate=cfg.sample_rate,
    max_delay=cfg.max_delay,
    seed~,
  )
  s.set_damping(cfg.damping_gain)
  s.set_brightness(cfg.brightness)
  s.set_dispersion(cfg.dispersion)
  s.pluck_position = clamp_double(cfg.pluck_position, 0.02, 0.98)
  s.pick_direction = clamp_double(cfg.pick_direction, 0.0, 0.95)
  s
}

///|
/// Partition a desired total delay into integer ring offset and Thiran 1st-order
/// allpass fractional delay strictly within `[0.1, 1.1]` samples.
pub fn partition_thiran_delay(
  total_delay : Double,
  max_int_delay : Int,
) -> (Int, Double, Double) {
  let cap_hi = if max_int_delay < 2 { 2 } else { max_int_delay }
  let safe_total = clamp_double(
    total_delay,
    1.0 + ALLPASS_MIN_DELAY,
    cap_hi.to_double() + ALLPASS_MAX_DELAY,
  )
  let raw_int = (safe_total - ALLPASS_MIN_DELAY).floor().to_int()
  let int_d = if raw_int < 1 {
    1
  } else if raw_int > cap_hi {
    cap_hi
  } else {
    raw_int
  }
  let frac_d = clamp_double(
    safe_total - int_d.to_double(),
    ALLPASS_MIN_DELAY,
    ALLPASS_MAX_DELAY,
  )
  let eta = (1.0 - frac_d) / (1.0 + frac_d)
  (int_d, frac_d, eta)
}

///|
pub fn WaveguideString::set_damping(self : WaveguideString, gain : Double) -> Unit {
  self.loop_gain = sanitize_damping_gain(gain)
}

///|
pub fn WaveguideString::set_brightness(
  self : WaveguideString,
  brightness : Double,
) -> Unit {
  let b = clamp_double(brightness, 0.0, 1.0)
  // One-pole lowpass coefficient: alpha=0 => bright, alpha=0.88 => dark
  self.lp_alpha = 0.88 * (1.0 - b)
}

///|
pub fn WaveguideString::set_dispersion(
  self : WaveguideString,
  dispersion : Double,
) -> Unit {
  // 4-stage allpass coefficient strictly bounded < 0.75 for stability
  let d = clamp_double(dispersion, 0.0, 1.0)
  self.disp_coeff = d * 0.65
}

///|
pub fn WaveguideString::set_frequency(
  self : WaveguideString,
  freq_hz : Double,
) -> Unit {
  let min_f = self.sample_rate / (self.capacity - 4).to_double()
  let max_f = self.sample_rate * 0.35
  let f = clamp_double(freq_hz, min_f, max_f)
  let raw_period = self.sample_rate / f
  // Compensate DC group delay of 1-pole loop lowpass and 4-stage dispersion allpass
  let lp_gd = self.lp_alpha / (1.0 - self.lp_alpha)
  let a = self.disp_coeff
  let disp_gd = 4.0 * (1.0 - a) / (1.0 + a)
  let net_delay = raw_period - lp_gd - disp_gd
  let (int_d, frac_d, eta) = partition_thiran_delay(net_delay, self.capacity - 4)
  self.int_delay = int_d
  self.allpass_delay = frac_d
  self.allpass_eta = eta
}

///|
pub fn WaveguideString::set_midi(self : WaveguideString, midi : Double) -> Unit {
  self.set_frequency(midi_to_hz(midi))
}

///|
/// Excite the waveguide with a pick-direction filtered, pick-position comb-shaped
/// zero-mean noise burst. Uses only preallocated `exc_buf` (zero heap allocations).
pub fn WaveguideString::pluck(
  self : WaveguideString,
  freq_hz : Double,
  velocity? : Double = 0.8,
  pluck_pos? : Double = 0.28,
  pick_dir? : Double = 0.25,
) -> Unit {
  self.set_frequency(freq_hz)
  let vel = clamp_double(velocity, 0.0, 1.0)
  let beta = clamp_double(pluck_pos, 0.02, 0.98)
  let p = clamp_double(pick_dir, 0.0, 0.95)
  self.pluck_position = beta
  self.pick_direction = p

  let n = self.int_delay
  if n <= 0 || n >= self.capacity {
    return
  }

  // Generate pick-direction lowpassed white noise into preallocated exc_buf[0..<n]
  let mut lp = 0.0
  let mut mean = 0.0
  for i in 0..<n {
    let w = self.rng.next_bipolar()
    lp = (1.0 - p) * w + p * lp
    self.exc_buf[i] = lp
    mean = mean + lp
  }
  mean = mean / n.to_double()

  // Pick-position comb filter H_beta(z) = 1 - z^(-floor(beta * N + 0.5))
  let raw_comb = (beta * n.to_double() + 0.5).floor().to_int()
  let comb_lag = if raw_comb < 1 {
    1
  } else if raw_comb >= n {
    n - 1
  } else {
    raw_comb
  }

  // Inject shaped zero-mean excitation into circular delay line behind write_idx
  let mut peak = 1.0e-6
  for i in 0..<n {
    let cur = self.exc_buf[i] - mean
    let delayed = if i >= comb_lag { self.exc_buf[i - comb_lag] - mean } else { 0.0 }
    let shaped = cur - delayed
    let a = shaped.abs()
    if a > peak {
      peak = a
    }
    let idx = ring_back_index(self.write_idx, n - i, self.capacity)
    self.delay_line[idx] = clamp_double(
      self.delay_line[idx] + shaped * vel * 0.5,
      -4.0,
      4.0,
    )
  }
  // Normalize injected burst scale if peak was tiny (no-op safety)
  let _ = peak
}

///|
pub fn WaveguideString::reset(self : WaveguideString) -> Unit {
  for i in 0..<self.capacity {
    self.delay_line[i] = 0.0
    self.exc_buf[i] = 0.0
  }
  for i in 0..<4 {
    self.disp_x1[i] = 0.0
    self.disp_y1[i] = 0.0
  }
  self.write_idx = 0
  self.ap_x1 = 0.0
  self.ap_y1 = 0.0
  self.lp_state = 0.0
  self.dc_x1 = 0.0
  self.dc_y1 = 0.0
}

///|
/// Render one sample of the Extended Karplus-Strong feedback loop.
pub fn WaveguideString::tick(self : WaveguideString) -> Double {
  let read_idx = ring_back_index(self.write_idx, self.int_delay, self.capacity)
  let delayed = self.delay_line[read_idx]

  // 1. Thiran 1st-order fractional tuning allpass: y[n] = eta*(x[n] - y[n-1]) + x[n-1]
  let ap_out = self.allpass_eta * (delayed - self.ap_y1) + self.ap_x1
  self.ap_x1 = delayed
  self.ap_y1 = sanitize_finite(ap_out)

  // 2. 4-stage allpass dispersion cascade (unity magnitude |H_s| = 1)
  let mut sig = self.ap_y1
  let da = self.disp_coeff
  if da > 1.0e-6 {
    for stage in 0..<4 {
      let y = da * (sig - self.disp_y1[stage]) + self.disp_x1[stage]
      self.disp_x1[stage] = sig
      let sy = sanitize_finite(y)
      self.disp_y1[stage] = sy
      sig = sy
    }
  }

  // 3. Brightness lowpass damping with strict loop_gain <= 0.9995 < 1.0
  let lp_raw = (1.0 - self.lp_alpha) * sig + self.lp_alpha * self.lp_state
  self.lp_state = sanitize_finite(lp_raw)
  let damped = self.lp_state * self.loop_gain

  // 4. 20 Hz DC blocker: y[n] = x[n] - x[n-1] + R * y[n-1]
  let dc_out = sanitize_finite(damped - self.dc_x1 + self.dc_coef * self.dc_y1)
  self.dc_x1 = damped
  self.dc_y1 = dc_out

  // 5. Write back into circular ring buffer
  self.delay_line[self.write_idx] = clamp_double(dc_out, -8.0, 8.0)
  self.write_idx = self.write_idx + 1
  if self.write_idx >= self.capacity {
    self.write_idx = 0
  }

  sanitize_finite(self.ap_y1)
}

///|
pub fn WaveguideString::render_block(
  self : WaveguideString,
  out : FixedArray[Double],
  frames : Int,
) -> Unit {
  let n = if frames < out.length() { frames } else { out.length() }
  if n <= 0 {
    return
  }
  for i in 0..<n {
    out[i] = self.tick()
  }
}

///|
pub fn WaveguideString::loop_gain(self : WaveguideString) -> Double {
  self.loop_gain
}

///|
pub fn WaveguideString::allpass_delay(self : WaveguideString) -> Double {
  self.allpass_delay
}

///|
pub fn WaveguideString::allpass_eta(self : WaveguideString) -> Double {
  self.allpass_eta
}

///|
pub fn WaveguideString::pluck_position(self : WaveguideString) -> Double {
  self.pluck_position
}

///|
pub fn WaveguideString::pick_direction(self : WaveguideString) -> Double {
  self.pick_direction
}

///|
pub fn WaveguideString::delay_line_energy(self : WaveguideString) -> Double {
  let mut sum = 0.0
  for i in 0..<self.int_delay {
    let idx = ring_back_index(self.write_idx, i + 1, self.capacity)
    let v = self.delay_line[idx]
    sum = sum + v * v
  }
  sum / (if self.int_delay > 0 { self.int_delay.to_double() } else { 1.0 })
}
