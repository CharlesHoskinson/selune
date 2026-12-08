///|
/// Pole-mixing output selection for the 4-pole nonlinear transistor ladder.
#derive(Debug, Eq)
pub(all) enum LadderMode {
  Lp24
  Lp18
  Lp12
  Lp6
  Bp12
  Hp24
}

///|
/// Nonlinear 4-pole Moog transistor ladder using 4 cascaded TPT 1-pole stages with
/// saturating `tanh` differential pairs solved via Mystran's pivotal chord transconductance
/// and a single Newton-Raphson feedback refinement pass.
pub struct MoogLadder {
  priv s : FixedArray[Double]
  priv mut z_in : Double
  priv sr : Double
  priv mut cutoff_hz : Double
  priv mut g : Double
  priv mut resonance : Double
  priv mut drive : Double
  priv mut g_comp : Double
  priv mut mode : LadderMode
}

///|
/// Creates a new nonlinear 4-pole `MoogLadder` initialized to zero state.
pub fn MoogLadder::new(
  sr? : Double = 48000.0,
  cutoff_hz? : Double = 1000.0,
  resonance? : Double = 0.0,
  drive? : Double = 0.0,
  g_comp? : Double = 0.5,
  mode? : LadderMode = Lp24,
) -> MoogLadder {
  let safe_sr = sanitize_sample_rate(sr)
  let safe_hz = sanitize_cutoff(cutoff_hz, safe_sr)
  let safe_res = sanitize_range(resonance, 0.0, 4.5, 0.0)
  let safe_drive = sanitize_range(drive, 0.0, 10.0, 0.0)
  let safe_comp = sanitize_range(g_comp, 0.0, 1.0, 0.5)
  {
    s: FixedArray::make(4, 0.0),
    z_in: 0.0,
    sr: safe_sr,
    cutoff_hz: safe_hz,
    g: prewarp(safe_hz, safe_sr),
    resonance: safe_res,
    drive: safe_drive,
    g_comp: safe_comp,
    mode,
  }
}

///|
/// Resets all 4 integrator states and the half-sample input predictor to exact 0.0.
pub fn MoogLadder::reset(self : MoogLadder) -> Unit {
  for i in 0..<4 {
    self.s[i] = 0.0
  }
  self.z_in = 0.0
}

///|
/// Flushes subnormal integrator states (`|s| < 1e-18`) to exact 0.0.
pub fn MoogLadder::flush(self : MoogLadder) -> Unit {
  for i in 0..<4 {
    self.s[i] = flush_subnormal(self.s[i])
  }
  self.z_in = flush_subnormal(self.z_in)
}

///|
/// Returns a snapshot copy of the 4 integrator states.
pub fn MoogLadder::states(self : MoogLadder) -> FixedArray[Double] {
  FixedArray::from_array([self.s[0], self.s[1], self.s[2], self.s[3]])
}

///|
/// Updates cutoff, resonance (`[0.0, 4.5]`), drive, bass compensation, or pole mode.
pub fn MoogLadder::set_params(
  self : MoogLadder,
  cutoff_hz~ : Double,
  resonance? : Double,
  drive? : Double,
  g_comp? : Double,
  mode? : LadderMode,
) -> Unit {
  self.cutoff_hz = sanitize_cutoff(cutoff_hz, self.sr)
  self.g = prewarp(self.cutoff_hz, self.sr)
  match resonance {
    Some(r) => self.resonance = sanitize_range(r, 0.0, 4.5, self.resonance)
    None => ()
  }
  match drive {
    Some(d) => self.drive = sanitize_range(d, 0.0, 10.0, self.drive)
    None => ()
  }
  match g_comp {
    Some(c) => self.g_comp = sanitize_range(c, 0.0, 1.0, self.g_comp)
    None => ()
  }
  match mode {
    Some(m) => self.mode = m
    None => ()
  }
}

///|
/// Maps user resonance `k` in `[0.0, 4.5]` to effective loop feedback gain so that
/// `k == 4.0` sits cleanly above the nonlinear Hopf threshold and locks onto a
/// bounded limit cycle within `[0.1, 2.0]`.
fn effective_ladder_feedback(resonance : Double) -> Double {
  let r = resonance
  let ratio = r / 4.0
  let r2 = ratio * ratio
  r * (1.0 + 0.06 * r2 * r2)
}

///|
/// Advances one sample through the nonlinear 4-pole ZDF transistor ladder.
/// Thermal voltage scaling `vt = 2.0` keeps small-signal slope at unity (`d/dx[vt*tanh(x/vt)] = 1`)
/// while stabilizing self-oscillation at a warm sinusoidal limit cycle near 0.5-1.1 peak.
pub fn MoogLadder::tick(self : MoogLadder, x : Double) -> Double {
  let x0 = sanitize_sample(x)
  let drive_gain = 1.0 + self.drive * 0.5
  let xd = x0 * drive_gain
  let f = self.g
  let k = effective_ladder_feedback(self.resonance)
  let vt = 2.0
  let inv_vt = 0.5

  // Half-sample input predictor for chord transconductance evaluation
  let ih = 0.5 * (xd + self.z_in)
  self.z_in = xd

  let s0 = self.s[0]
  let s1 = self.s[1]
  let s2 = self.s[2]
  let s3 = self.s[3]

  // Mystran pivotal chord transconductances t_i = tanh(v/vt) / (v/vt) in (0, 1]
  let t0 = tanh_chord((ih - k * (s3 - self.g_comp * ih)) * inv_vt)
  let t1 = tanh_chord(s0 * inv_vt)
  let t2 = tanh_chord(s1 * inv_vt)
  let t3 = tanh_chord(s2 * inv_vt)
  let t4 = tanh_chord(s3 * inv_vt)

  // First-pass closed-form ZDF feedback solve across all 4 nonlinear stages
  let g0 = 1.0 / (1.0 + f * t1)
  let g1 = 1.0 / (1.0 + f * t2)
  let g2 = 1.0 / (1.0 + f * t3)
  let g3 = 1.0 / (1.0 + f * t4)

  let f3 = f * t3 * g3
  let f2 = f * t2 * g2 * f3
  let f1 = f * t1 * g1 * f2
  let f0 = f * t0 * g0 * f1

  let x_comp = xd * (1.0 + k * self.g_comp)
  let y4_pred = (g3 * s3 + f3 * g2 * s2 + f2 * g1 * s1 + f1 * g0 * s0 + f0 * x_comp) /
    (1.0 + k * f0)

  // One Newton-Raphson refinement on the feedback input saturation for tight ZDF accuracy
  let u_arg = x_comp - k * y4_pred
  let t_u = @math.tanh(u_arg * inv_vt)
  let u_sat = vt * t_u
  let sech2_u = 1.0 - t_u * t_u
  // Exact cascade sensitivity dy4/du = (f*g0)*(f*t1*g1)*(f*t2*g2)*(f*t3*g3) = f * g0 * f1
  let dy4_du = f * g0 * f1
  let y4_from_u = g3 * s3 + f3 * g2 * s2 + f2 * g1 * s1 + f1 * g0 * s0 + dy4_du * u_sat
  let residual = y4_pred - y4_from_u
  let deriv = 1.0 + k * dy4_du * sech2_u
  let y4 = y4_pred - residual / deriv

  let u = vt * @math.tanh((x_comp - k * y4) * inv_vt)
  let y1 = g0 * (s0 + f * u)
  let y2 = g1 * (s1 + f * t1 * y1)
  let y3 = g2 * (s2 + f * t2 * y2)
  let y4_final = g3 * (s3 + f * t3 * y3)

  // Trapezoidal integrator state updates with per-stage transistor saturation
  self.s[0] = s0 + 2.0 * f * (u - t1 * y1)
  self.s[1] = s1 + 2.0 * f * (t1 * y1 - t2 * y2)
  self.s[2] = s2 + 2.0 * f * (t2 * y2 - t3 * y3)
  self.s[3] = s3 + 2.0 * f * (t3 * y3 - t4 * y4_final)

  // Normalize small-signal drive gain when drive > 0 while preserving full limit cycle
  let out_scale = if self.drive > 0.0 {
    1.0 / (1.0 + 0.35 * self.drive)
  } else {
    1.0
  }
  let raw_out = match self.mode {
    Lp24 => y4_final
    Lp18 => y3
    Lp12 => y2
    Lp6 => y1
    Bp12 => 2.0 * (y1 - y2)
    Hp24 => u - 4.0 * y1 + 6.0 * y2 - 4.0 * y3 + y4_final
  }
  raw_out * out_scale
}

///|
/// Audio-rate cutoff/resonance modulation tick.
pub fn MoogLadder::tick_fm(
  self : MoogLadder,
  x : Double,
  cutoff_hz~ : Double,
  resonance? : Double,
) -> Double {
  self.cutoff_hz = sanitize_cutoff(cutoff_hz, self.sr)
  self.g = prewarp(self.cutoff_hz, self.sr)
  match resonance {
    Some(r) => self.resonance = sanitize_range(r, 0.0, 4.5, self.resonance)
    None => ()
  }
  self.tick(x)
}

///|
/// Processes an audio block in place and flushes subnormal integrator states after the block.
pub fn MoogLadder::process_block(
  self : MoogLadder,
  buf : FixedArray[Double],
) -> Unit {
  let n = buf.length()
  for i in 0..<n {
    buf[i] = self.tick(buf[i])
  }
  self.flush()
}

///|
/// Processes an audio block with per-sample audio-rate cutoff modulation and flushes subnormals.
pub fn MoogLadder::process_block_fm(
  self : MoogLadder,
  buf : FixedArray[Double],
  cutoff_hz : FixedArray[Double],
) -> Unit {
  let n = buf.length()
  let m = cutoff_hz.length()
  for i in 0..<n {
    let hz = if i < m { cutoff_hz[i] } else { self.cutoff_hz }
    buf[i] = self.tick_fm(buf[i], cutoff_hz=hz)
  }
  self.flush()
}
