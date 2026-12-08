///|
/// Zero-delay-feedback (TPT) State Variable Filter cell used for exact zero-allocation
/// dynamic bell EQ and sidechain bandpass detection (`SpectralDucker`, `TapeColorStage`).
struct TptSvf {
  k : Double
  a1 : Double
  a2 : Double
  a3 : Double
  mut ic1eq : Double
  mut ic2eq : Double
}

///|
fn TptSvf::new(sample_rate : Double, cutoff_hz : Double, q : Double) -> TptSvf {
  let fc = clamp_double(cutoff_hz, 20.0, sample_rate * 0.44)
  let safe_q = clamp_double(q, 0.25, 16.0)
  let g = @math.tan(@math.PI * fc / sample_rate)
  let k = 1.0 / safe_q
  let a1 = 1.0 / (1.0 + g * (g + k))
  let a2 = g * a1
  let a3 = g * a2
  { k, a1, a2, a3, ic1eq: 0.0, ic2eq: 0.0 }
}

///|
/// Advance the SVF one sample and return the exact unit-peak bandpass output `k * band`.
/// At `f == cutoff_hz`, gain is exactly `1.0` with `0` phase shift; at DC and Nyquist, `0.0`.
fn TptSvf::tick_unit_bandpass(self : TptSvf, x : Double) -> Double {
  let v3 = x - self.ic2eq
  let v1 = self.a1 * self.ic1eq + self.a2 * v3
  let v2 = self.ic2eq + self.a2 * self.ic1eq + self.a3 * v3
  self.ic1eq = flush_denormal(2.0 * v1 - self.ic1eq)
  self.ic2eq = flush_denormal(2.0 * v2 - self.ic2eq)
  self.k * v1
}

///|
/// Apply exact dynamic peaking bell EQ (`gain_lin = 10^(gain_db / 20)`) with zero per-sample
/// coefficient recomputation: `y = x + (gain_lin - 1.0) * tick_unit_bandpass(x)`.
fn TptSvf::tick_bell(self : TptSvf, x : Double, gain_lin : Double) -> Double {
  let bp = self.tick_unit_bandpass(x)
  x + (gain_lin - 1.0) * bp
}

///|
fn TptSvf::reset(self : TptSvf) -> Unit {
  self.ic1eq = 0.0
  self.ic2eq = 0.0
}

///|
/// Configuration for the 2-band dynamic bell EQ `SpectralDucker`.
#derive(Debug, Eq)
pub(all) struct SpectralDuckerConfig {
  low_hz : Double
  low_q : Double
  low_max_cut_db : Double
  low_threshold_db : Double
  mid_hz : Double
  mid_q : Double
  mid_max_cut_db : Double
  mid_threshold_db : Double
  attack_ms : Double
  release_ms : Double
}

///|
/// Default spectral carving preset: `95 Hz` kick->bass pocket and `1400 Hz` lead->pad pocket
/// (`-5.5 dB` max dynamic bell reduction, zero broadband pumping).
pub fn SpectralDuckerConfig::default() -> SpectralDuckerConfig {
  {
    low_hz: 95.0,
    low_q: 1.1,
    low_max_cut_db: -5.5,
    low_threshold_db: -28.0,
    mid_hz: 1400.0,
    mid_q: 1.15,
    mid_max_cut_db: -5.5,
    mid_threshold_db: -30.0,
    attack_ms: 4.0,
    release_ms: 90.0,
  }
}

///|
/// 2-band frequency-selective dynamic bell EQ ducker.
/// Uses sidechain bandpass detectors and TPT SVF dynamic bells (`low_hz=95.0`, `mid_hz=1400.0`)
/// to carve `-1..-6 dB` pockets strictly in colliding bands while leaving lows/highs untouched.
pub struct SpectralDucker {
  priv low_sc : TptSvf
  priv mid_sc : TptSvf
  priv low_eq_l : TptSvf
  priv low_eq_r : TptSvf
  priv mid_eq_l : TptSvf
  priv mid_eq_r : TptSvf
  priv low_max_cut_db : Double
  priv low_thresh_lin : Double
  priv mid_max_cut_db : Double
  priv mid_thresh_lin : Double
  priv attack_coeff : Double
  priv release_coeff : Double
  priv mut low_env : Double
  priv mut mid_env : Double
  priv mut low_gain_db : Double
  priv mut mid_gain_db : Double
}

///|
/// Construct a preallocated 2-band `SpectralDucker`.
pub fn SpectralDucker::new(
  sample_rate : Double,
  config : SpectralDuckerConfig,
) -> SpectralDucker raise FxError {
  guard sample_rate > 0.0 && sample_rate.is_finite() else {
    raise InvalidSampleRate(sr=sample_rate)
  }
  let att_s = clamp_double(config.attack_ms, 0.2, 200.0) * 0.001
  let rel_s = clamp_double(config.release_ms, 5.0, 1500.0) * 0.001
  let low_hz = clamp_double(config.low_hz, 35.0, 400.0)
  let mid_hz = clamp_double(config.mid_hz, 300.0, 6000.0)
  let low_q = clamp_double(config.low_q, 0.4, 6.0)
  let mid_q = clamp_double(config.mid_q, 0.4, 6.0)
  {
    low_sc: TptSvf::new(sample_rate, low_hz, low_q),
    mid_sc: TptSvf::new(sample_rate, mid_hz, mid_q),
    low_eq_l: TptSvf::new(sample_rate, low_hz, low_q),
    low_eq_r: TptSvf::new(sample_rate, low_hz, low_q),
    mid_eq_l: TptSvf::new(sample_rate, mid_hz, mid_q),
    mid_eq_r: TptSvf::new(sample_rate, mid_hz, mid_q),
    low_max_cut_db: clamp_double(config.low_max_cut_db, -12.0, 0.0),
    low_thresh_lin: dbfs_to_linear(clamp_double(config.low_threshold_db, -60.0, 0.0)),
    mid_max_cut_db: clamp_double(config.mid_max_cut_db, -12.0, 0.0),
    mid_thresh_lin: dbfs_to_linear(clamp_double(config.mid_threshold_db, -60.0, 0.0)),
    attack_coeff: @math.exp(-1.0 / (att_s * sample_rate)),
    release_coeff: @math.exp(-1.0 / (rel_s * sample_rate)),
    low_env: 0.0,
    mid_env: 0.0,
    low_gain_db: 0.0,
    mid_gain_db: 0.0,
  }
}

///|
/// Convert smoothed sidechain amplitude above threshold to proportional bell cut in dB.
fn env_to_cut_db(env : Double, thresh_lin : Double, max_cut_db : Double) -> Double {
  if env <= thresh_lin || max_cut_db >= 0.0 {
    return 0.0
  }
  // Smooth saturation mapping from threshold to 12 dB above threshold onto [0, max_cut_db]
  let ratio = (env - thresh_lin) / (thresh_lin * 3.0 + 1.0e-6)
  let amt = clamp_double(ratio, 0.0, 1.0)
  max_cut_db * amt
}

///|
/// Return the instantaneous low-band bell gain reduction in dB (`<= 0.0`).
pub fn SpectralDucker::low_reduction_db(self : SpectralDucker) -> Double {
  self.low_gain_db
}

///|
/// Return the instantaneous mid-band bell gain reduction in dB (`<= 0.0`).
pub fn SpectralDucker::mid_reduction_db(self : SpectralDucker) -> Double {
  self.mid_gain_db
}

///|
/// Process one stereo frame of `target` dynamically ducked in the low band by `low_key`
/// (e.g., kick->bass) and in the mid band by `mid_key` (e.g., lead->pad), zero allocations.
pub fn SpectralDucker::tick(
  self : SpectralDucker,
  target : StereoFrame,
  low_key : StereoFrame,
  mid_key : StereoFrame,
) -> StereoFrame {
  // Low-band sidechain detection
  let low_mono = 0.5 * (low_key.left + low_key.right)
  let low_det = self.low_sc.tick_unit_bandpass(low_mono).abs()
  let low_c = if low_det > self.low_env {
    self.attack_coeff
  } else {
    self.release_coeff
  }
  self.low_env = flush_denormal(low_det + low_c * (self.low_env - low_det))
  self.low_gain_db = env_to_cut_db(
    self.low_env,
    self.low_thresh_lin,
    self.low_max_cut_db,
  )
  let low_g = dbfs_to_linear(self.low_gain_db)

  // Mid-band sidechain detection
  let mid_mono = 0.5 * (mid_key.left + mid_key.right)
  let mid_det = self.mid_sc.tick_unit_bandpass(mid_mono).abs()
  let mid_c = if mid_det > self.mid_env {
    self.attack_coeff
  } else {
    self.release_coeff
  }
  self.mid_env = flush_denormal(mid_det + mid_c * (self.mid_env - mid_det))
  self.mid_gain_db = env_to_cut_db(
    self.mid_env,
    self.mid_thresh_lin,
    self.mid_max_cut_db,
  )
  let mid_g = dbfs_to_linear(self.mid_gain_db)

  // Cascade exact TPT SVF dynamic bells on stereo target
  let l1 = self.low_eq_l.tick_bell(target.left, low_g)
  let r1 = self.low_eq_r.tick_bell(target.right, low_g)
  let l2 = self.mid_eq_l.tick_bell(l1, mid_g)
  let r2 = self.mid_eq_r.tick_bell(r1, mid_g)
  { left: l2, right: r2 }
}

///|
/// Convenience method ducking only the mid presence band (e.g., lead carving a pocket in pads).
pub fn SpectralDucker::tick_mid_only(
  self : SpectralDucker,
  target : StereoFrame,
  mid_key : StereoFrame,
) -> StereoFrame {
  self.tick(target, StereoFrame::zero(), mid_key)
}

///|
/// Convenience method ducking only the low band (e.g., kick carving a pocket in bass).
pub fn SpectralDucker::tick_low_only(
  self : SpectralDucker,
  target : StereoFrame,
  low_key : StereoFrame,
) -> StereoFrame {
  self.tick(target, low_key, StereoFrame::zero())
}

///|
/// Reset all sidechain detectors and dynamic EQ states.
pub fn SpectralDucker::reset(self : SpectralDucker) -> Unit {
  self.low_sc.reset()
  self.mid_sc.reset()
  self.low_eq_l.reset()
  self.low_eq_r.reset()
  self.mid_eq_l.reset()
  self.mid_eq_r.reset()
  self.low_env = 0.0
  self.mid_env = 0.0
  self.low_gain_db = 0.0
  self.mid_gain_db = 0.0
}
