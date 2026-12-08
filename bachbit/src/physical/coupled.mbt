///|
pub const MAX_PASSIVE_COUPLING : Double = 0.45

///|
pub const SYMPATHETIC_STRING_COUNT : Int = 6

///|
pub const SYMPATHETIC_DELAY_CAP : Int = 2048

///|
/// Verify passive bridge scattering stability: strictly requires `0.0 <= gamma < 0.5`.
/// At `gamma >= 0.5`, the symmetric mode eigenvalue `1 - 2*gamma` crosses zero into
/// phase inversion and at `gamma > 1.0` diverges exponentially.
pub fn is_passive_coupling(gamma : Double) -> Bool {
  is_finite(gamma) && gamma >= 0.0 && gamma < 0.5
}

///|
/// Validate bridge coupling `gamma`, raising `PhysicalError::InvalidExpression`
/// if passivity (`0.0 <= gamma < 0.5`) is violated.
pub fn validate_coupling(gamma : Double) -> Double raise PhysicalError {
  guard is_passive_coupling(gamma) else {
    raise PhysicalError::InvalidExpression(
      msg="non-passive bridge coupling gamma must be in [0.0, 0.5)",
    )
  }
  gamma
}

///|
/// Sanitize bridge coupling strictly into the safe passive region `[0.0, 0.45]`.
pub fn sanitize_coupling(gamma : Double) -> Double {
  if !is_finite(gamma) || gamma < 0.0 {
    0.0
  } else if gamma > MAX_PASSIVE_COUPLING {
    MAX_PASSIVE_COUPLING
  } else {
    gamma
  }
}

///|
/// Dual detuned (`0.4-2.5 cents`) waveguide string pair coupled through a passive
/// scattering bridge `v_bridge = gamma * (y1 + y2)` (`gamma in [0.0, 0.45]`),
/// with velocity/register-scaled allpass stiffness dispersion and curved-bridge
/// attack pitch flare (`+3..12 cents` decaying over ~60 ms). Produces authentic
/// two-stage acoustic decay (fast symmetric prompt sound + slow antisymmetric aftersound).
pub struct CoupledStringPair {
  priv sample_rate : Double
  priv capacity : Int
  priv ring_a : FixedArray[Double]
  priv ring_b : FixedArray[Double]
  priv disp_ax1 : FixedArray[Double]
  priv disp_ay1 : FixedArray[Double]
  priv disp_bx1 : FixedArray[Double]
  priv disp_by1 : FixedArray[Double]
  priv mut write_idx : Int
  priv mut base_freq : Double
  priv mut detune_cents : Double
  priv mut gamma : Double
  priv mut int_delay_a : Int
  priv mut int_delay_b : Int
  priv mut ap_eta_a : Double
  priv mut ap_eta_b : Double
  priv mut ap_ax1 : Double
  priv mut ap_ay1 : Double
  priv mut ap_bx1 : Double
  priv mut ap_by1 : Double
  priv mut loop_gain : Double
  priv mut lp_alpha : Double
  priv mut lp_a : Double
  priv mut lp_b : Double
  priv mut disp_coeff : Double
  priv mut disp_enable : Double
  priv mut flare_cents : Double
  priv flare_decay : Double
  priv dc_coef : Double
  priv mut dc_ax1 : Double
  priv mut dc_ay1 : Double
  priv mut dc_bx1 : Double
  priv mut dc_by1 : Double
  priv mut velocity : Double
  priv mut attack_age : Int
}

///|
pub fn CoupledStringPair::new(
  sample_rate? : Double = 48000.0,
  max_delay? : Int = 4096,
  detune_cents? : Double = 1.4,
  gamma? : Double = 0.012,
) -> CoupledStringPair {
  let sr = sanitize_sample_rate(sample_rate)
  let cap = if max_delay < 64 {
    64
  } else if max_delay > 16384 {
    16384
  } else {
    max_delay
  }
  let dc_coef = clamp_double(1.0 - TAU * 18.0 / sr, 0.9, 0.9995)
  let flare_decay = @math.exp(-1.0 / (0.060 * sr))
  let pair : CoupledStringPair = {
    sample_rate: sr,
    capacity: cap,
    ring_a: FixedArray::make(cap, 0.0),
    ring_b: FixedArray::make(cap, 0.0),
    disp_ax1: FixedArray::make(2, 0.0),
    disp_ay1: FixedArray::make(2, 0.0),
    disp_bx1: FixedArray::make(2, 0.0),
    disp_by1: FixedArray::make(2, 0.0),
    write_idx: 0,
    base_freq: 220.0,
    detune_cents: clamp_double(detune_cents, 0.4, 2.5),
    gamma: sanitize_coupling(gamma),
    int_delay_a: 200,
    int_delay_b: 200,
    ap_eta_a: 0.3,
    ap_eta_b: 0.3,
    ap_ax1: 0.0,
    ap_ay1: 0.0,
    ap_bx1: 0.0,
    ap_by1: 0.0,
    loop_gain: 0.9985,
    lp_alpha: 0.28,
    lp_a: 0.0,
    lp_b: 0.0,
    disp_coeff: 0.12,
    disp_enable: 1.0,
    flare_cents: 0.0,
    flare_decay,
    dc_coef,
    dc_ax1: 0.0,
    dc_ay1: 0.0,
    dc_bx1: 0.0,
    dc_by1: 0.0,
    velocity: 0.8,
    attack_age: 0,
  }
  pair.update_tuning(220.0, 0.0)
  pair
}

///|
pub fn CoupledStringPair::set_coupling(
  self : CoupledStringPair,
  gamma : Double,
) -> Unit {
  self.gamma = sanitize_coupling(gamma)
}

///|
pub fn CoupledStringPair::set_coupling_checked(
  self : CoupledStringPair,
  gamma : Double,
) -> Unit raise PhysicalError {
  let valid = validate_coupling(gamma)
  self.gamma = sanitize_coupling(valid)
}

///|
pub fn CoupledStringPair::coupling(self : CoupledStringPair) -> Double {
  self.gamma
}

///|
pub fn CoupledStringPair::set_detune_cents(
  self : CoupledStringPair,
  cents : Double,
) -> Unit {
  self.detune_cents = clamp_double(cents, 0.4, 2.5)
  self.update_tuning(self.base_freq, self.flare_cents)
}

///|
pub fn CoupledStringPair::set_damping(
  self : CoupledStringPair,
  gain : Double,
) -> Unit {
  self.loop_gain = sanitize_damping_gain(gain)
}

///|
pub fn CoupledStringPair::set_dispersion_scale(
  self : CoupledStringPair,
  scale : Double,
) -> Unit {
  self.disp_enable = clamp_double(scale, 0.0, 1.0)
}

///|
fn CoupledStringPair::update_tuning(
  self : CoupledStringPair,
  freq_hz : Double,
  flare_cents : Double,
) -> Unit {
  let sr = self.sample_rate
  let min_f = sr / (self.capacity - 8).to_double()
  let max_f = sr * 0.35
  let f0 = clamp_double(freq_hz, min_f, max_f)
  self.base_freq = f0

  // Apply curved-bridge pitch flare (+cents) and symmetric ±detune_cents/2 split
  let flare_ratio = @math.pow(2.0, clamp_double(flare_cents, 0.0, 20.0) / 1200.0)
  let half_det = self.detune_cents * 0.5
  let fa = clamp_double(f0 * flare_ratio * @math.pow(2.0, -half_det / 1200.0), min_f, max_f)
  let fb = clamp_double(f0 * flare_ratio * @math.pow(2.0, half_det / 1200.0), min_f, max_f)

  let lp_gd = self.lp_alpha / (1.0 - self.lp_alpha)
  let da = self.disp_coeff
  let disp_gd = if da > 1.0e-6 { 2.0 * (1.0 - da) / (1.0 + da) } else { 0.0 }

  let (ia, _fa_d, eta_a) = partition_thiran_delay(sr / fa - lp_gd - disp_gd, self.capacity - 8)
  let (ib, _fb_d, eta_b) = partition_thiran_delay(sr / fb - lp_gd - disp_gd, self.capacity - 8)
  self.int_delay_a = ia
  self.int_delay_b = ib
  self.ap_eta_a = eta_a
  self.ap_eta_b = eta_b
}

///|
/// Arm a new note on the coupled string pair: configures velocity/register-scaled
/// stiffness dispersion, curved-bridge attack pitch flare (`+3..12 cents`),
/// and velocity-coupled brightness damping without clearing prior resonant energy.
pub fn CoupledStringPair::note_on(
  self : CoupledStringPair,
  freq_hz : Double,
  velocity : Double,
  damping? : Double = 0.9985,
) -> Unit {
  let vel = clamp_double(velocity, 0.02, 1.0)
  self.velocity = vel
  self.attack_age = 0
  self.loop_gain = sanitize_damping_gain(damping)
  // Soft notes damp high partials quickly; hard notes allow bright attack transient
  // that then naturally darkens over sustain (yields >= 400 Hz centroid drop at vel=0.90).
  self.lp_alpha = clamp_double(0.72 - 0.50 * vel, 0.14, 0.80)

  // Register- & velocity-scaled allpass stiffness dispersion (stiffer at low bass & high velocity)
  let reg_factor = clamp_double(160.0 / clamp_double(freq_hz, 35.0, 2000.0), 0.25, 1.0)
  self.disp_coeff = clamp_double(
    self.disp_enable * (0.08 + 0.28 * reg_factor) * (0.5 + 0.5 * vel),
    0.0,
    0.58,
  )

  // Curved-bridge / tension-modulation attack pitch flare: +3..12 cents decaying over ~60 ms
  self.flare_cents = clamp_double(3.0 + 9.0 * vel * vel, 3.0, 12.0)
  self.update_tuning(freq_hz, self.flare_cents)
}

///|
pub fn CoupledStringPair::reset(self : CoupledStringPair) -> Unit {
  for i in 0..<self.capacity {
    self.ring_a[i] = 0.0
    self.ring_b[i] = 0.0
  }
  for i in 0..<2 {
    self.disp_ax1[i] = 0.0
    self.disp_ay1[i] = 0.0
    self.disp_bx1[i] = 0.0
    self.disp_by1[i] = 0.0
  }
  self.write_idx = 0
  self.ap_ax1 = 0.0
  self.ap_ay1 = 0.0
  self.ap_bx1 = 0.0
  self.ap_by1 = 0.0
  self.lp_a = 0.0
  self.lp_b = 0.0
  self.dc_ax1 = 0.0
  self.dc_ay1 = 0.0
  self.dc_bx1 = 0.0
  self.dc_by1 = 0.0
  self.flare_cents = 0.0
  self.attack_age = 0
}

///|
/// Advance the coupled string pair by one sample with input excitation `exc`.
/// Strictly zero heap allocations and mathematically passive for all `gamma in [0, 0.45]`.
pub fn CoupledStringPair::tick(self : CoupledStringPair, exc : Double) -> Double {
  let safe_exc = clamp_double(sanitize_finite(exc), -4.0, 4.0)

  // Decay curved-bridge attack pitch flare smoothly over ~60 ms (update every 16 samples)
  if self.flare_cents > 0.02 {
    self.flare_cents = self.flare_cents * self.flare_decay
    if self.attack_age % 16 == 0 {
      self.update_tuning(self.base_freq, self.flare_cents)
    }
  }
  self.attack_age = self.attack_age + 1

  // 1. Read both delay lines + 1st-order Thiran fractional allpass
  let ra = ring_back_index(self.write_idx, self.int_delay_a, self.capacity)
  let rb = ring_back_index(self.write_idx, self.int_delay_b, self.capacity)
  let del_a = self.ring_a[ra]
  let del_b = self.ring_b[rb]

  let ap_a = sanitize_finite(self.ap_eta_a * (del_a - self.ap_ay1) + self.ap_ax1)
  self.ap_ax1 = del_a
  self.ap_ay1 = ap_a

  let ap_b = sanitize_finite(self.ap_eta_b * (del_b - self.ap_by1) + self.ap_bx1)
  self.ap_bx1 = del_b
  self.ap_by1 = ap_b

  // 2. 2-stage allpass stiffness dispersion per string (unity magnitude |H_s| = 1)
  let mut sa = ap_a
  let mut sb = ap_b
  let da = self.disp_coeff
  if da > 1.0e-6 {
    for st in 0..<2 {
      let ya = sanitize_finite(da * (sa - self.disp_ay1[st]) + self.disp_ax1[st])
      self.disp_ax1[st] = sa
      self.disp_ay1[st] = ya
      sa = ya

      let yb = sanitize_finite(da * (sb - self.disp_by1[st]) + self.disp_bx1[st])
      self.disp_bx1[st] = sb
      self.disp_by1[st] = yb
      sb = yb
    }
  }

  // 3. Frequency-dependent string damping (strictly passive: |H_lp| <= 1, loop_gain <= 0.9995)
  // Slightly darker sustain damping lets bright attack harmonics roll off naturally.
  let lp_a_next = sanitize_finite((1.0 - self.lp_alpha) * sa + self.lp_alpha * self.lp_a)
  let lp_b_next = sanitize_finite((1.0 - self.lp_alpha) * sb + self.lp_alpha * self.lp_b)
  self.lp_a = lp_a_next
  self.lp_b = lp_b_next

  let y1 = lp_a_next * self.loop_gain
  let y2 = lp_b_next * self.loop_gain

  // 4. Passive bridge scattering junction:
  //    v_bridge = gamma * (y1 + y2), gamma in [0, 0.45] < 0.5
  //    Eigenvalues: symmetric (1 - 2*gamma) decays fast (prompt sound),
  //                 antisymmetric (1.0) decays slow (lingering aftersound).
  let v_bridge = self.gamma * (y1 + y2)
  let ref_a = y1 - v_bridge
  let ref_b = y2 - v_bridge

  // 5. DC blockers (prevent DC buildup in high-Q coupled loops)
  let dc_a = sanitize_finite(ref_a - self.dc_ax1 + self.dc_coef * self.dc_ay1)
  self.dc_ax1 = ref_a
  self.dc_ay1 = dc_a

  let dc_b = sanitize_finite(ref_b - self.dc_bx1 + self.dc_coef * self.dc_by1)
  self.dc_bx1 = ref_b
  self.dc_by1 = dc_b

  // 6. Inject excitation slightly asymmetrically (1.0 vs 0.88) to seed both
  //    strong symmetric prompt radiation and warm antisymmetric aftersound.
  self.ring_a[self.write_idx] = clamp_double(dc_a + safe_exc, -8.0, 8.0)
  self.ring_b[self.write_idx] = clamp_double(dc_b + safe_exc * 0.88, -8.0, 8.0)
  self.write_idx = self.write_idx + 1
  if self.write_idx >= self.capacity {
    self.write_idx = 0
  }

  // Output combines strong symmetric bridge radiation + subtle aftersound polarization
  let prompt_rad = 0.55 * (ap_a + ap_b)
  let after_rad = 0.14 * (ap_a - ap_b)
  // Subtle direct-attack transient component at high velocity
  let transient_bleed = safe_exc * (0.12 + 0.25 * self.velocity * self.velocity)
  sanitize_finite(prompt_rad + after_rad + transient_bleed)
}

///|
pub fn CoupledStringPair::flare_cents(self : CoupledStringPair) -> Double {
  self.flare_cents
}

///|
pub fn CoupledStringPair::energy(self : CoupledStringPair) -> Double {
  let mut sum = 0.0
  let n = self.int_delay_a
  for i in 0..<n {
    let idx = ring_back_index(self.write_idx, i + 1, self.capacity)
    let a = self.ring_a[idx]
    let b = self.ring_b[idx]
    sum = sum + a * a + b * b
  }
  sum / (if n > 0 { n.to_double() } else { 1.0 })
}

///|
/// Shared 6-string chord-tuned sympathetic resonance bus fed subtly (`-26 dB`
/// default) with prime-frequency damping modulation for organic stereo shimmer.
pub struct SympatheticBus {
  priv sample_rate : Double
  priv mut feed_gain : Double
  priv rings : FixedArray[Double]      // flat 6 * SYMPATHETIC_DELAY_CAP workspace
  priv write_idx : FixedArray[Int]
  priv int_delays : FixedArray[Int]
  priv ap_etas : FixedArray[Double]
  priv ap_x1 : FixedArray[Double]
  priv ap_y1 : FixedArray[Double]
  priv lp_state : FixedArray[Double]
  priv lfo_phase : FixedArray[Double]
  priv lfo_inc : FixedArray[Double]
  priv freqs : FixedArray[Double]
}

///|
pub fn SympatheticBus::new(
  sample_rate? : Double = 48000.0,
  feed_db? : Double = -26.0,
) -> SympatheticBus {
  let sr = sanitize_sample_rate(sample_rate)
  let safe_db = clamp_double(feed_db, -60.0, -6.0)
  let feed_gain = @math.pow(10.0, safe_db / 20.0)
  // Mutually prime slow modulation rates (Hz) preventing synchronous beating
  let prime_hz : FixedArray[Double] = [0.13, 0.17, 0.23, 0.29, 0.37, 0.43]
  let lfo_inc = FixedArray::makei(SYMPATHETIC_STRING_COUNT, i => prime_hz[i] / sr)
  let bus : SympatheticBus = {
    sample_rate: sr,
    feed_gain,
    rings: FixedArray::make(SYMPATHETIC_STRING_COUNT * SYMPATHETIC_DELAY_CAP, 0.0),
    write_idx: FixedArray::make(SYMPATHETIC_STRING_COUNT, 0),
    int_delays: FixedArray::make(SYMPATHETIC_STRING_COUNT, 200),
    ap_etas: FixedArray::make(SYMPATHETIC_STRING_COUNT, 0.3),
    ap_x1: FixedArray::make(SYMPATHETIC_STRING_COUNT, 0.0),
    ap_y1: FixedArray::make(SYMPATHETIC_STRING_COUNT, 0.0),
    lp_state: FixedArray::make(SYMPATHETIC_STRING_COUNT, 0.0),
    lfo_phase: FixedArray::make(SYMPATHETIC_STRING_COUNT, 0.0),
    lfo_inc,
    freqs: FixedArray::make(SYMPATHETIC_STRING_COUNT, 220.0),
  }
  bus.tune_chord([220.0, 261.63, 329.63, 392.0, 440.0, 523.25])
  bus
}

///|
/// Tune the 6 sympathetic strings to the active chord frequencies (octave-spreading
/// gracefully when fewer than 6 frequencies are given).
pub fn SympatheticBus::tune_chord(
  self : SympatheticBus,
  freqs_hz : Array[Double],
) -> Unit {
  let sr = self.sample_rate
  let count = freqs_hz.length()
  let min_f = sr / (SYMPATHETIC_DELAY_CAP - 8).to_double()
  let max_f = sr * 0.35
  for s in 0..<SYMPATHETIC_STRING_COUNT {
    let raw_f = if count == 0 {
      220.0 * (s + 1).to_double() * 0.5
    } else {
      let base = freqs_hz[s % count]
      if s >= count { base * 2.0 } else { base }
    }
    let f = clamp_double(raw_f, min_f, max_f)
    self.freqs[s] = f
    // Compensate 1-pole loop LPF DC group delay (alpha = 0.25 -> gd = 0.333)
    let (int_d, _fd, eta) = partition_thiran_delay(
      sr / f - 0.333333,
      SYMPATHETIC_DELAY_CAP - 8,
    )
    self.int_delays[s] = int_d
    self.ap_etas[s] = eta
  }
}

///|
pub fn SympatheticBus::set_feed_db(self : SympatheticBus, feed_db : Double) -> Unit {
  let safe_db = clamp_double(feed_db, -60.0, -6.0)
  self.feed_gain = @math.pow(10.0, safe_db / 20.0)
}

///|
pub fn SympatheticBus::reset(self : SympatheticBus) -> Unit {
  for i in 0..<self.rings.length() {
    self.rings[i] = 0.0
  }
  for s in 0..<SYMPATHETIC_STRING_COUNT {
    self.write_idx[s] = 0
    self.ap_x1[s] = 0.0
    self.ap_y1[s] = 0.0
    self.lp_state[s] = 0.0
  }
}

///|
/// Process one mono sample into the 6-string sympathetic bank, returning stereo
/// `(L, R)` shimmer with odd/even string pan separation. Zero heap allocations.
pub fn SympatheticBus::tick(
  self : SympatheticBus,
  in_mono : Double,
) -> (Double, Double) {
  let exc = clamp_double(sanitize_finite(in_mono) * self.feed_gain, -1.0, 1.0)
  let mut sum_l = 0.0
  let mut sum_r = 0.0

  for s in 0..<SYMPATHETIC_STRING_COUNT {
    let base_off = s * SYMPATHETIC_DELAY_CAP
    let w = self.write_idx[s]
    let r_local = ring_back_index(w, self.int_delays[s], SYMPATHETIC_DELAY_CAP)
    let delayed = self.rings[base_off + r_local]

    let ap = sanitize_finite(
      self.ap_etas[s] * (delayed - self.ap_y1[s]) + self.ap_x1[s],
    )
    self.ap_x1[s] = delayed
    self.ap_y1[s] = ap

    // Prime-frequency damping LFO strictly bounded inside [0.9962, 0.9990] <= 0.9995
    let ph = self.lfo_phase[s] + self.lfo_inc[s]
    let wrapped_ph = if ph >= 1.0 { ph - 1.0 } else { ph }
    self.lfo_phase[s] = wrapped_ph
    let damp = sanitize_damping_gain(0.9976 + 0.0014 * @math.sin(TAU * wrapped_ph))

    let lp = sanitize_finite(0.75 * ap + 0.25 * self.lp_state[s])
    self.lp_state[s] = lp
    let fb = lp * damp

    self.rings[base_off + w] = clamp_double(fb + exc, -4.0, 4.0)
    let next_w = w + 1
    self.write_idx[s] = if next_w >= SYMPATHETIC_DELAY_CAP { 0 } else { next_w }

    if s % 2 == 0 {
      sum_l = sum_l + ap
    } else {
      sum_r = sum_r + ap
    }
  }

  let norm = 0.35
  let out_l = (sum_l + 0.22 * sum_r) * norm
  let out_r = (sum_r + 0.22 * sum_l) * norm
  (sanitize_finite(out_l), sanitize_finite(out_r))
}

///|
pub fn SympatheticBus::render_block(
  self : SympatheticBus,
  in_mono : FixedArray[Double],
  out_l : FixedArray[Double],
  out_r : FixedArray[Double],
  frames : Int,
) -> Unit {
  let mut n = frames
  if in_mono.length() < n {
    n = in_mono.length()
  }
  if out_l.length() < n {
    n = out_l.length()
  }
  if out_r.length() < n {
    n = out_r.length()
  }
  if n <= 0 {
    return
  }
  for i in 0..<n {
    let (l, r) = self.tick(in_mono[i])
    out_l[i] = l
    out_r[i] = r
  }
}

///|
pub fn SympatheticBus::string_freq(self : SympatheticBus, idx : Int) -> Double {
  if idx < 0 || idx >= SYMPATHETIC_STRING_COUNT {
    0.0
  } else {
    self.freqs[idx]
  }
}
