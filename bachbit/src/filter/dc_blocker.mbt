///|
/// Zero-Delay Feedback 1-pole highpass DC blocker (`y = x - lp_zdf(x)`).
/// Guarantees `H(1) = 0` (complete steady-state DC rejection), `H(-1) = 1.0` at Nyquist,
/// and `|H(e^{jw})| <= 1.0` across every frequency up to Nyquist.
pub struct DcBlocker {
  priv mut s : Double
  priv sr : Double
  priv mut cutoff_hz : Double
  priv mut big_g : Double
}

///|
/// Creates a new `DcBlocker` with cutoff clamped into `[1.0, 200.0]` Hz (default 10.0 Hz).
pub fn DcBlocker::new(
  sr? : Double = 48000.0,
  cutoff_hz? : Double = 10.0,
) -> DcBlocker {
  let safe_sr = sanitize_sample_rate(sr)
  let safe_hz = sanitize_range(cutoff_hz, 1.0, 200.0, 10.0)
  let g = @math.tan(@math.PI * safe_hz / safe_sr)
  let big_g = g / (1.0 + g)
  { s: 0.0, sr: safe_sr, cutoff_hz: safe_hz, big_g }
}

///|
/// Clears integrator state to exact 0.0.
pub fn DcBlocker::reset(self : DcBlocker) -> Unit {
  self.s = 0.0
}

///|
/// Flushes subnormal integrator state (`|s| < 1e-18`) to exact 0.0.
pub fn DcBlocker::flush(self : DcBlocker) -> Unit {
  self.s = flush_subnormal(self.s)
}

///|
/// Returns the current 1-pole integrator state for inspection and verification.
pub fn DcBlocker::state(self : DcBlocker) -> Double {
  self.s
}

///|
/// Updates the DC blocker corner frequency in `[1.0, 200.0]` Hz.
pub fn DcBlocker::set_cutoff(self : DcBlocker, cutoff_hz~ : Double) -> Unit {
  self.cutoff_hz = sanitize_range(cutoff_hz, 1.0, 200.0, self.cutoff_hz)
  let g = @math.tan(@math.PI * self.cutoff_hz / self.sr)
  self.big_g = g / (1.0 + g)
}

///|
/// Advances one sample through the ZDF 1-pole highpass DC blocker.
pub fn DcBlocker::tick(self : DcBlocker, x : Double) -> Double {
  let x0 = sanitize_sample(x)
  let v = (x0 - self.s) * self.big_g
  let lp = v + self.s
  self.s = lp + v
  x0 - lp
}

///|
/// Processes an audio block in place and flushes subnormal state after the block.
pub fn DcBlocker::process_block(
  self : DcBlocker,
  buf : FixedArray[Double],
) -> Unit {
  let n = buf.length()
  for i in 0..<n {
    buf[i] = self.tick(buf[i])
  }
  self.flush()
}
