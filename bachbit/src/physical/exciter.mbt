///|
/// Physical acoustic exciter families generating 15-40 ms tactile attack transients.
#derive(Debug, Eq)
pub(all) enum ExciterKind {
  Plectrum
  FeltHammer
  BowStickSlip
  BreathChiff
}

///|
/// Zero-allocation physical exciter bank producing both primary string/air
/// excitation and an auxiliary mechanical body-thump feed (e.g. 70-180 Hz
/// keybed/felt knock for `FeltHammer`).
pub struct ExciterBank {
  priv sample_rate : Double
  priv mut kind : ExciterKind
  priv mut active : Bool
  priv mut pos : Int
  priv mut total_len : Int
  priv mut contact_len : Int
  priv mut pre_len : Int
  priv mut velocity : Double
  priv mut hardness : Double
  priv mut bow_force : Double
  priv mut bow_vel : Double
  priv mut bow_sticking : Bool
  priv mut jet_state : Double
  priv mut thump_pos : Int
  priv mut thump_len : Int
  priv exc_lp : ZdfSvf
  priv exc_bp : ZdfSvf
  priv thump_bp : ZdfSvf
  priv rng : Rng
}

///|
pub fn ExciterBank::new(
  sample_rate? : Double = 48000.0,
  kind? : ExciterKind = ExciterKind::Plectrum,
  seed? : UInt = 0xE1C17E01U,
) -> ExciterBank {
  let sr = sanitize_sample_rate(sample_rate)
  let exc_lp = ZdfSvf::new()
  let exc_bp = ZdfSvf::new()
  let thump_bp = ZdfSvf::new()
  exc_lp.set_freq_q(2800.0, 0.7071, sr)
  exc_bp.set_freq_q(2400.0, 1.8, sr)
  thump_bp.set_freq_q(118.0, 2.2, sr)
  {
    sample_rate: sr,
    kind,
    active: false,
    pos: 0,
    total_len: 0,
    contact_len: 0,
    pre_len: 0,
    velocity: 0.0,
    hardness: 0.6,
    bow_force: 0.5,
    bow_vel: 0.4,
    bow_sticking: true,
    jet_state: 0.0,
    thump_pos: 0,
    thump_len: 0,
    exc_lp,
    exc_bp,
    thump_bp,
    rng: Rng::new(seed),
  }
}

///|
pub fn ExciterBank::set_kind(self : ExciterBank, kind : ExciterKind) -> Unit {
  self.kind = kind
}

///|
pub fn ExciterBank::kind(self : ExciterBank) -> ExciterKind {
  self.kind
}

///|
pub fn ExciterBank::is_active(self : ExciterBank) -> Bool {
  self.active || self.thump_pos < self.thump_len
}

///|
pub fn ExciterBank::reset(self : ExciterBank) -> Unit {
  self.active = false
  self.pos = 0
  self.total_len = 0
  self.contact_len = 0
  self.pre_len = 0
  self.thump_pos = 0
  self.thump_len = 0
  self.bow_sticking = true
  self.jet_state = 0.0
  self.exc_lp.reset()
  self.exc_bp.reset()
  self.thump_bp.reset()
}

///|
/// Trigger a tactile excitation transient (15-40 ms) without clearing filter state
/// so rapid repetitions preserve continuous mechanical energy.
pub fn ExciterBank::trigger(
  self : ExciterBank,
  velocity : Double,
  hardness? : Double = 0.65,
) -> Unit {
  let sr = self.sample_rate
  let vel = clamp_double(velocity, 0.02, 1.0)
  let hard = clamp_double(hardness, 0.0, 1.0)
  self.velocity = vel
  self.hardness = hard
  self.pos = 0
  self.active = true

  match self.kind {
    ExciterKind::Plectrum => {
      // Pre-displacement + brief nail/pick click (3.5 ms) followed by snap release (20 ms)
      let pre = (0.0035 * sr).floor().to_int()
      let total = (0.024 * sr).floor().to_int()
      self.pre_len = if pre < 8 { 8 } else { pre }
      self.contact_len = (0.012 * sr).floor().to_int()
      self.total_len = if total < 32 { 32 } else { total }
      // Velocity-controlled transient brightness: soft ~750 Hz, hard ~6200 Hz
      let bright_hz = clamp_double(
        520.0 + vel * vel * (3400.0 + 2600.0 * hard),
        300.0,
        sr * 0.42,
      )
      self.exc_lp.set_freq_q(bright_hz, 0.78, sr)
      self.exc_bp.set_freq_q(
        clamp_double(1600.0 + vel * 2800.0, 900.0, sr * 0.42),
        1.6,
        sr,
      )
      // Subtle pick-knock thump
      self.thump_pos = 0
      self.thump_len = (0.014 * sr).floor().to_int()
      self.thump_bp.set_freq_q(145.0, 2.0, sr)
    }
    ExciterKind::FeltHammer => {
      // Hertzian elastic contact duration T_c proportional to v^(-0.2):
      // Soft hit (~0.25) -> long velvety contact (~14 ms), hard hit (~0.90) -> compressed ~2.2 ms.
      let base_ms = 12.5 - 8.5 * hard
      let vel_hertz = @math.pow(vel, -0.2)
      let nonlinear_compress = 1.0 - 0.62 * vel * vel
      let tc_sec = clamp_double(
        base_ms * 0.001 * vel_hertz * nonlinear_compress,
        0.0016,
        0.022,
      )
      let clen = (tc_sec * sr).floor().to_int()
      self.pre_len = 0
      self.contact_len = if clen < 12 { 12 } else { clen }
      self.total_len = (0.032 * sr).floor().to_int()
      // Soft felt darkens sharply (~420 Hz); hard compressed felt opens to ~5400 Hz
      let felt_hz = clamp_double(
        340.0 + @math.pow(vel, 2.2) * (3200.0 + 2200.0 * hard),
        260.0,
        sr * 0.42,
      )
      self.exc_lp.set_freq_q(felt_hz, 0.72, sr)
      self.exc_bp.set_freq_q(
        clamp_double(1800.0 + vel * 2600.0, 800.0, sr * 0.42),
        1.3,
        sr,
      )
      // Distinct 70-180 Hz keybed / felt hammer mechanical thump routed to AcousticBodyResonator
      self.thump_pos = 0
      self.thump_len = (0.034 * sr).floor().to_int()
      let thump_hz = clamp_double(92.0 + vel * 58.0, 75.0, 165.0)
      self.thump_bp.set_freq_q(thump_hz, 2.6, sr)
    }
    ExciterKind::BowStickSlip => {
      // Two-port friction bite onset (32 ms transient window; continuous via tick_bowed)
      self.pre_len = (0.006 * sr).floor().to_int()
      self.contact_len = (0.026 * sr).floor().to_int()
      self.total_len = (0.036 * sr).floor().to_int()
      self.bow_force = 0.25 + 0.75 * vel
      self.bow_vel = 0.15 + 0.85 * vel
      self.bow_sticking = true
      self.exc_lp.set_freq_q(
        clamp_double(900.0 + vel * 3800.0, 500.0, sr * 0.42),
        0.75,
        sr,
      )
      self.exc_bp.set_freq_q(
        clamp_double(2600.0 + hard * 2200.0, 1200.0, sr * 0.42),
        2.0,
        sr,
      )
      self.thump_pos = 0
      self.thump_len = (0.018 * sr).floor().to_int()
      self.thump_bp.set_freq_q(110.0, 2.0, sr)
    }
    ExciterKind::BreathChiff => {
      // Jet-ratio turbulence burst + onset air noise (30 ms)
      self.pre_len = (0.005 * sr).floor().to_int()
      self.contact_len = (0.022 * sr).floor().to_int()
      self.total_len = (0.034 * sr).floor().to_int()
      self.exc_lp.set_freq_q(
        clamp_double(1200.0 + vel * 4200.0, 600.0, sr * 0.42),
        0.8,
        sr,
      )
      self.exc_bp.set_freq_q(
        clamp_double(1900.0 + vel * 2400.0, 1100.0, sr * 0.42),
        2.2,
        sr,
      )
      self.thump_pos = 0
      self.thump_len = (0.022 * sr).floor().to_int()
      self.thump_bp.set_freq_q(155.0, 1.8, sr)
    }
  }
}

///|
/// Evaluate two-port bow-string hysteresis friction curve with rosin roughness.
pub fn ExciterBank::tick_bowed(
  self : ExciterBank,
  string_vel : Double,
) -> (Double, Double) {
  let sv = sanitize_finite(string_vel)
  let dv = self.bow_vel - sv
  let abs_dv = dv.abs()
  // Hysteresis between static stick threshold and dynamic slip threshold
  if self.bow_sticking {
    if abs_dv > 0.28 * self.bow_force + 0.06 {
      self.bow_sticking = false
    }
  } else if abs_dv < 0.10 * self.bow_force + 0.02 {
    self.bow_sticking = true
  }
  let mu_s = 0.85
  let mu_d = 0.30
  let v0 = 0.14
  let mu = if self.bow_sticking {
    mu_s
  } else {
    mu_d + (mu_s - mu_d) / (1.0 + abs_dv / v0)
  }
  let sign = if dv >= 0.0 { 1.0 } else { -1.0 }
  let rosin = self.exc_bp.tick_bp(self.rng.next_bipolar()) * 0.08 * self.hardness
  let force = soft_clip((sign * mu * self.bow_force * 0.45 + rosin) * self.velocity)
  let thump = self.thump_bp.tick_bp(force * 0.12) * 0.15
  (sanitize_finite(force), sanitize_finite(thump))
}

///|
/// Advance the exciter by one sample, returning `(string_exc, body_thump)`.
/// Strictly zero heap allocations.
pub fn ExciterBank::tick(self : ExciterBank) -> (Double, Double) {
  let mut string_exc = 0.0
  let mut thump_raw = 0.0

  if self.active && self.pos < self.total_len {
    let vel = self.velocity
    let p = self.pos
    match self.kind {
      ExciterKind::Plectrum => {
        if p < self.pre_len {
          // Negative pre-displacement ramp + subtle pick-scrape click before snap release
          let u = p.to_double() / self.pre_len.to_double()
          let pre_disp = -0.28 * vel * u
          let scrape = self.exc_bp.tick_bp(self.rng.next_bipolar()) * 0.14 * vel * vel
          string_exc = pre_disp + scrape
          thump_raw = -0.25 * vel * u
        } else {
          // Crisp snap release + velocity-scaled bright impulse
          let rel_p = p - self.pre_len
          let rel_len = self.total_len - self.pre_len
          let u = rel_p.to_double() / (if rel_len > 0 { rel_len.to_double() } else { 1.0 })
          let snap_env = @math.exp(-u * 6.5)
          let snap_pulse = if rel_p < 12 {
            (1.0 - rel_p.to_double() / 12.0) * 1.15 * vel
          } else {
            0.0
          }
          let raw_noise = self.rng.next_bipolar() * snap_env * vel
          let filtered = self.exc_lp.tick_lp(raw_noise + snap_pulse)
          let bright_click = self.exc_bp.tick_bp(self.rng.next_bipolar()) *
            @math.exp(-u * 14.0) * vel * vel * 0.45
          string_exc = filtered + bright_click
          thump_raw = snap_pulse * 0.35
        }
      }
      ExciterKind::FeltHammer => {
        if p < self.contact_len {
          let u = p.to_double() / self.contact_len.to_double()
          // Hertzian raised-cosine contact force profile
          let hertz = 0.5 * (1.0 - @math.cos(TAU * u))
          // Velocity-dependent felt compression brightens high-velocity strikes
          let harmonic_bite = hertz * hertz * vel * vel * 0.65
          let felt_noise = self.rng.next_bipolar() * hertz * (0.12 + 0.42 * vel * vel)
          let raw = (hertz * vel + harmonic_bite + felt_noise)
          let shaped = self.exc_lp.tick_lp(raw)
          let high_attack = self.exc_bp.tick_bp(self.rng.next_bipolar() * hertz) *
            vel * vel * vel * 0.55 * self.hardness
          string_exc = shaped + high_attack
        } else {
          // Ring out exc_lp smoothly without click
          string_exc = self.exc_lp.tick_lp(0.0)
        }
      }
      ExciterKind::BowStickSlip => {
        let u = p.to_double() / self.total_len.to_double()
        let attack_env = if p < self.pre_len {
          p.to_double() / (if self.pre_len > 0 { self.pre_len.to_double() } else { 1.0 })
        } else {
          @math.exp(-(u - 0.15) * 4.5)
        }
        // Self-driven slip-stick transient burst
        let fake_sv = 0.35 * @math.sin(u * TAU * 4.0) * attack_env
        let (bf, _) = self.tick_bowed(fake_sv)
        string_exc = self.exc_lp.tick_lp(bf * attack_env * 1.35)
        thump_raw = bf * attack_env * 0.25
      }
      ExciterKind::BreathChiff => {
        let u = p.to_double() / self.total_len.to_double()
        let puff = 0.5 * (1.0 - @math.cos(TAU * clamp_double(u * 1.4, 0.0, 1.0)))
        let turb = self.rng.next_bipolar() * (0.35 + 0.65 * vel)
        // Nonlinear jet curve: x - x^3/3 clipped smoothly
        let jet_in = clamp_double(0.7 * self.jet_state + 0.55 * puff * vel + 0.35 * turb, -1.5, 1.5)
        let jet = soft_clip(jet_in - jet_in * jet_in * jet_in * 0.333333)
        self.jet_state = jet * 0.88
        let chiff_air = self.exc_bp.tick_bp(turb) * puff * vel * 0.65
        string_exc = self.exc_lp.tick_lp(jet * puff * vel + chiff_air)
        thump_raw = puff * vel * 0.3
      }
    }
    self.pos = self.pos + 1
    if self.pos >= self.total_len {
      self.active = false
    }
  } else {
    // Drain filter tails cleanly
    string_exc = self.exc_lp.tick_lp(0.0) * 0.25
  }

  // Dedicated 70-180 Hz mechanical thump generator (strongest on FeltHammer keybed action)
  let mut body_thump = 0.0
  if self.thump_pos < self.thump_len {
    let tu = self.thump_pos.to_double() /
      (if self.thump_len > 0 { self.thump_len.to_double() } else { 1.0 })
    let action_drive = match self.kind {
      ExciterKind::FeltHammer => {
        // Sharp ~3.5 ms felt-on-keybed impact impulse exciting the 70-180 Hz cabinet resonance
        let impact = @math.exp(-tu * 11.0)
        let felt_grain = 1.0 + 0.45 * self.rng.next_bipolar()
        impact * felt_grain * (0.55 + 1.15 * self.velocity)
      }
      _ => {
        let thump_env = 0.5 * (1.0 - @math.cos(TAU * tu)) * @math.exp(-tu * 2.2)
        thump_raw * thump_env * 0.35
      }
    }
    body_thump = self.thump_bp.tick_bp(action_drive) * 0.55
    self.thump_pos = self.thump_pos + 1
  } else {
    body_thump = self.thump_bp.tick_bp(0.0) * 0.55
  }

  (sanitize_finite(string_exc), sanitize_finite(body_thump))
}

///|
pub fn ExciterBank::contact_duration_ms(self : ExciterBank) -> Double {
  self.contact_len.to_double() * 1000.0 / self.sample_rate
}
