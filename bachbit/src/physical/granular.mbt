///|
pub const WINDOW_LUT_SIZE : Int = 1024

///|
#derive(Debug, Eq)
pub(all) enum GrainWindow {
  Hann
  Tukey(alpha~ : Double)
}

///|
#derive(Debug, Eq)
pub(all) struct GranularParams {
  grain_size_samples : Int
  density_hz : Double
  pitch_ratio : Double
  position : Double
  pos_jitter : Double
  pitch_jitter : Double
  pan_spread : Double
  window : GrainWindow
}

///|
pub fn GranularParams::default(sample_rate? : Double = 48000.0) -> GranularParams {
  let sr = sanitize_sample_rate(sample_rate)
  let size = (sr * 0.06).floor().to_int()
  {
    grain_size_samples: if size < 64 { 64 } else { size },
    density_hz: 24.0,
    pitch_ratio: 1.0,
    position: 0.25,
    pos_jitter: 0.05,
    pitch_jitter: 0.02,
    pan_spread: 0.6,
    window: GrainWindow::Hann,
  }
}

///|
/// Pure Hann / Tukey window evaluator for normalized phase `u in [0.0, 1.0]`.
pub fn eval_grain_window(window : GrainWindow, u : Double) -> Double {
  let t = clamp_double(u, 0.0, 1.0)
  match window {
    GrainWindow::Hann => 0.5 * (1.0 - @math.cos(TAU * t))
    GrainWindow::Tukey(alpha~) => {
      let a = clamp_double(alpha, 0.01, 1.0)
      let half_a = 0.5 * a
      if t < half_a {
        0.5 * (1.0 - @math.cos(@math.PI * t / half_a))
      } else if t <= 1.0 - half_a {
        1.0
      } else {
        0.5 * (1.0 - @math.cos(@math.PI * (1.0 - t) / half_a))
      }
    }
  }
}

///|
/// Preallocated fixed 32-grain pool stereo granular cloud synthesizer.
/// Performs zero heap allocations during `render_block`.
pub struct GranularCloud {
  priv sample_rate : Double
  priv active : FixedArray[Bool]
  priv read_pos : FixedArray[Double]
  priv pitch_inc : FixedArray[Double]
  priv env_phase : FixedArray[Double]
  priv env_inc : FixedArray[Double]
  priv gain_l : FixedArray[Double]
  priv gain_r : FixedArray[Double]
  priv pre_delay : FixedArray[Int]
  priv window_lut : FixedArray[Double]
  priv mut active_count : Int
  priv mut dropped_triggers : Int
  priv mut spawn_accum : Double
  priv mut params : GranularParams
  priv rng : Rng
}

///|
fn fill_window_lut(lut : FixedArray[Double], window : GrainWindow) -> Unit {
  let denom = WINDOW_LUT_SIZE.to_double()
  for i in 0..<=WINDOW_LUT_SIZE {
    lut[i] = eval_grain_window(window, i.to_double() / denom)
  }
}

///|
pub fn GranularCloud::new(
  sample_rate? : Double = 48000.0,
  params? : GranularParams = GranularParams::default(),
  seed? : UInt = 0x51A7F00DU,
) -> GranularCloud {
  let sr = sanitize_sample_rate(sample_rate)
  let lut = FixedArray::make(WINDOW_LUT_SIZE + 1, 0.0)
  fill_window_lut(lut, params.window)
  {
    sample_rate: sr,
    active: FixedArray::make(GRAIN_POOL_CAPACITY, false),
    read_pos: FixedArray::make(GRAIN_POOL_CAPACITY, 0.0),
    pitch_inc: FixedArray::make(GRAIN_POOL_CAPACITY, 1.0),
    env_phase: FixedArray::make(GRAIN_POOL_CAPACITY, 0.0),
    env_inc: FixedArray::make(GRAIN_POOL_CAPACITY, 0.001),
    gain_l: FixedArray::make(GRAIN_POOL_CAPACITY, 0.70710678),
    gain_r: FixedArray::make(GRAIN_POOL_CAPACITY, 0.70710678),
    pre_delay: FixedArray::make(GRAIN_POOL_CAPACITY, 0),
    window_lut: lut,
    active_count: 0,
    dropped_triggers: 0,
    spawn_accum: 0.0,
    params,
    rng: Rng::new(seed),
  }
}

///|
pub fn GranularCloud::set_params(
  self : GranularCloud,
  params : GranularParams,
) -> Unit {
  if params.window != self.params.window {
    fill_window_lut(self.window_lut, params.window)
  }
  self.params = params
}

///|
/// Admit one grain into the preallocated 32-slot pool.
/// Returns `false` and increments `dropped_triggers` when the pool is full (no panic).
pub fn GranularCloud::trigger_grain(
  self : GranularCloud,
  source_len : Int,
  pre_delay? : Int = 0,
) -> Bool {
  if source_len < 4 {
    self.dropped_triggers = self.dropped_triggers + 1
    return false
  }
  let mut slot = -1
  for i in 0..<GRAIN_POOL_CAPACITY {
    if !self.active[i] {
      slot = i
      break
    }
  }
  if slot < 0 {
    self.dropped_triggers = self.dropped_triggers + 1
    return false
  }

  let p = self.params
  let g_size = if p.grain_size_samples < 32 {
    32
  } else if p.grain_size_samples > 65536 {
    65536
  } else {
    p.grain_size_samples
  }
  let base_pos = clamp_double(p.position, 0.0, 1.0)
  let jit_pos = clamp_double(p.pos_jitter, 0.0, 0.5) * self.rng.next_bipolar()
  let norm_pos = clamp_double(base_pos + jit_pos, 0.0, 0.999)
  let start = norm_pos * (source_len - 1).to_double()

  let base_pitch = clamp_double(p.pitch_ratio, 0.125, 4.0)
  let jit_pitch = clamp_double(p.pitch_jitter, 0.0, 0.5) * self.rng.next_bipolar()
  let rate = clamp_double(base_pitch * (1.0 + jit_pitch), 0.125, 4.0)

  let pan = clamp_double(
    0.5 + 0.5 * clamp_double(p.pan_spread, 0.0, 1.0) * self.rng.next_bipolar(),
    0.0,
    1.0,
  )
  let angle = pan * @math.PI * 0.5
  let gl = @math.cos(angle)
  let gr = @math.sin(angle)

  self.active[slot] = true
  self.read_pos[slot] = start
  self.pitch_inc[slot] = rate
  self.env_phase[slot] = 0.0
  self.env_inc[slot] = 1.0 / g_size.to_double()
  self.gain_l[slot] = gl
  self.gain_r[slot] = gr
  self.pre_delay[slot] = if pre_delay < 0 { 0 } else { pre_delay }
  self.active_count = self.active_count + 1
  true
}

///|
/// Fire a burst of `count` simultaneous grains, capping safely at pool capacity.
pub fn GranularCloud::trigger_burst(
  self : GranularCloud,
  count : Int,
  source_len : Int,
) -> Int {
  if count <= 0 {
    return 0
  }
  let mut admitted = 0
  for _i in 0..<count {
    if self.trigger_grain(source_len) {
      admitted = admitted + 1
    }
  }
  admitted
}

///|
fn read_source_hermite(source : FixedArray[Double], pos : Double) -> Double {
  let n = source.length()
  if n == 0 {
    return 0.0
  }
  let nf = n.to_double()
  let mut wrapped = pos % nf
  if wrapped < 0.0 {
    wrapped = wrapped + nf
  }
  let i1 = wrapped.floor().to_int() % n
  let frac = wrapped - wrapped.floor()
  let i0 = if i1 == 0 { n - 1 } else { i1 - 1 }
  let i2 = if i1 + 1 >= n { 0 } else { i1 + 1 }
  let i3 = if i2 + 1 >= n { 0 } else { i2 + 1 }
  hermite4(source[i0], source[i1], source[i2], source[i3], frac)
}

///|
fn lookup_window(lut : FixedArray[Double], phase : Double) -> Double {
  let p = clamp_double(phase, 0.0, 1.0)
  let scaled = p * WINDOW_LUT_SIZE.to_double()
  let idx = scaled.floor().to_int()
  if idx >= WINDOW_LUT_SIZE {
    lut[WINDOW_LUT_SIZE]
  } else {
    let frac = scaled - idx.to_double()
    lut[idx] + frac * (lut[idx + 1] - lut[idx])
  }
}

///|
/// Render `frames` stereo samples into preallocated `out_l`, `out_r` buffers.
/// Strictly zero heap allocations during render.
pub fn GranularCloud::render_block(
  self : GranularCloud,
  source : FixedArray[Double],
  out_l : FixedArray[Double],
  out_r : FixedArray[Double],
  frames : Int,
) -> Unit {
  let mut n = frames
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
    out_l[i] = 0.0
    out_r[i] = 0.0
  }

  let src_len = source.length()
  if src_len < 4 {
    return
  }

  // Schedule density-driven grains with sample-accurate sub-block pre_delay
  let density = clamp_double(self.params.density_hz, 0.0, 400.0)
  let step_per_sample = density / self.sample_rate
  if step_per_sample > 0.0 {
    for sample_idx in 0..<n {
      self.spawn_accum = self.spawn_accum + step_per_sample
      if self.spawn_accum >= 1.0 {
        self.spawn_accum = self.spawn_accum - 1.0
        let _ = self.trigger_grain(src_len, pre_delay=sample_idx)
      }
    }
  }

  // Overlap-add all active grains in the fixed 32-slot pool
  let norm = 1.0 / (if self.active_count > 1 {
    self.active_count.to_double().sqrt()
  } else {
    1.0
  })

  for g in 0..<GRAIN_POOL_CAPACITY {
    if !self.active[g] {
      continue
    }
    let mut pd = self.pre_delay[g]
    let mut rpos = self.read_pos[g]
    let rinc = self.pitch_inc[g]
    let mut eph = self.env_phase[g]
    let einc = self.env_inc[g]
    let gl = self.gain_l[g] * norm
    let gr = self.gain_r[g] * norm

    for i in 0..<n {
      if pd > 0 {
        pd = pd - 1
        continue
      }
      if eph >= 1.0 {
        self.active[g] = false
        if self.active_count > 0 {
          self.active_count = self.active_count - 1
        }
        break
      }
      let w = lookup_window(self.window_lut, eph)
      let sample = sanitize_finite(read_source_hermite(source, rpos) * w)
      out_l[i] = sanitize_finite(out_l[i] + sample * gl)
      out_r[i] = sanitize_finite(out_r[i] + sample * gr)
      rpos = rpos + rinc
      eph = eph + einc
    }

    if self.active[g] {
      self.pre_delay[g] = pd
      self.read_pos[g] = rpos
      self.env_phase[g] = eph
    }
  }
}

///|
pub fn GranularCloud::active_grains(self : GranularCloud) -> Int {
  self.active_count
}

///|
pub fn GranularCloud::pool_capacity(self : GranularCloud) -> Int {
  self.active.length()
}

///|
pub fn GranularCloud::dropped_count(self : GranularCloud) -> Int {
  self.dropped_triggers
}

///|
pub fn GranularCloud::reset(self : GranularCloud) -> Unit {
  for i in 0..<GRAIN_POOL_CAPACITY {
    self.active[i] = false
    self.read_pos[i] = 0.0
    self.env_phase[i] = 0.0
    self.pre_delay[i] = 0
  }
  self.active_count = 0
  self.dropped_triggers = 0
  self.spawn_accum = 0.0
}

///|
/// Clamp a WSOLA lag adjustment strictly within `[-delta_max, +delta_max]`.
pub fn clamp_wsola_lag(lag : Int, delta_max : Int) -> Int {
  let bound = if delta_max < 0 { 0 } else { delta_max }
  if lag < -bound {
    -bound
  } else if lag > bound {
    bound
  } else {
    lag
  }
}

///|
/// Preallocated Waveform Similarity Overlap-Add (WSOLA) time-scale modifier.
/// Uses 50% overlapping Hann windows (COLA unity sum = 1.0) and bounded
/// cross-correlation search strictly inside `[-delta_max, +delta_max]`.
pub struct WsolaStretcher {
  priv frame_len : Int
  priv synth_hop : Int
  priv delta_max : Int
  priv hann_lut : FixedArray[Double]
  priv prev_natural : FixedArray[Double]
  priv overlap_buf : FixedArray[Double]
  priv mut stretch_ratio : Double
  priv mut analysis_pos : Double
  priv mut last_lag : Int
  priv mut out_cursor : Int
  priv mut primed : Bool
}

///|
pub fn WsolaStretcher::new(
  frame_len? : Int = 1024,
  delta_max? : Int = 256,
) -> WsolaStretcher {
  let raw_fl = if frame_len < 64 {
    64
  } else if frame_len > 8192 {
    8192
  } else {
    frame_len
  }
  // Force even frame length so synth_hop = frame_len / 2 gives exact Hann COLA
  let fl = (raw_fl / 2) * 2
  let hop = fl / 2
  let dmax = if delta_max < 0 {
    0
  } else if delta_max > hop {
    hop
  } else {
    delta_max
  }
  let hann = FixedArray::make(fl, 0.0)
  for i in 0..<fl {
    hann[i] = 0.5 * (1.0 - @math.cos(TAU * i.to_double() / fl.to_double()))
  }
  {
    frame_len: fl,
    synth_hop: hop,
    delta_max: dmax,
    hann_lut: hann,
    prev_natural: FixedArray::make(fl, 0.0),
    overlap_buf: FixedArray::make(fl, 0.0),
    stretch_ratio: 1.0,
    analysis_pos: 0.0,
    last_lag: 0,
    out_cursor: hop,
    primed: false,
  }
}

///|
pub fn WsolaStretcher::set_stretch_ratio(
  self : WsolaStretcher,
  ratio : Double,
) -> Unit {
  self.stretch_ratio = clamp_double(ratio, 0.25, 4.0)
}

///|
pub fn WsolaStretcher::reset(self : WsolaStretcher) -> Unit {
  for i in 0..<self.frame_len {
    self.prev_natural[i] = 0.0
    self.overlap_buf[i] = 0.0
  }
  self.analysis_pos = 0.0
  self.last_lag = 0
  self.out_cursor = self.synth_hop
  self.primed = false
}

///|
fn read_clamped(source : FixedArray[Double], idx : Int) -> Double {
  let n = source.length()
  if n == 0 {
    0.0
  } else {
    let wrapped = ((idx % n) + n) % n
    sanitize_finite(source[wrapped])
  }
}

///|
/// Search for the optimal lag in `[-delta_max, +delta_max]` maximizing
/// cross-correlation with the natural progression of the prior frame.
pub fn WsolaStretcher::find_best_lag(
  self : WsolaStretcher,
  source : FixedArray[Double],
  nominal_pos : Int,
) -> Int {
  if !self.primed || self.delta_max == 0 || source.length() == 0 {
    return 0
  }
  let dmax = self.delta_max
  let fl = self.frame_len
  // Subsample stride for fast real-time cross-correlation while scanning full [-delta_max, +delta_max]
  let stride = if fl >= 512 { 4 } else { 2 }
  let mut best_lag = 0
  let mut best_score = -1.0e30
  let mut lag = -dmax
  while lag <= dmax {
    let mut acc = 0.0
    let mut i = 0
    while i < fl {
      acc = acc + self.prev_natural[i] * read_clamped(source, nominal_pos + lag + i)
      i = i + stride
    }
    if acc > best_score {
      best_score = acc
      best_lag = lag
    }
    lag = lag + 1
  }
  clamp_wsola_lag(best_lag, dmax)
}

///|
fn WsolaStretcher::synthesize_next_hop(
  self : WsolaStretcher,
  source : FixedArray[Double],
) -> Unit {
  let fl = self.frame_len
  let hop = self.synth_hop
  let nominal = self.analysis_pos.floor().to_int()
  let lag = self.find_best_lag(source, nominal)
  self.last_lag = lag
  let chosen = nominal + lag

  // Shift second half of overlap_buf into first half and zero tail
  for i in 0..<hop {
    self.overlap_buf[i] = self.overlap_buf[i + hop]
    self.overlap_buf[i + hop] = 0.0
  }

  // Windowed overlap-add using Hann COLA (sum of overlapping halves == 1.0)
  for i in 0..<fl {
    let x = read_clamped(source, chosen + i)
    self.overlap_buf[i] = sanitize_finite(
      self.overlap_buf[i] + x * self.hann_lut[i],
    )
    // Record natural continuation x_tilde_m(r) = x(chosen + hop + r)
    self.prev_natural[i] = read_clamped(source, chosen + hop + i)
  }

  self.primed = true
  let analysis_hop = hop.to_double() / self.stretch_ratio
  self.analysis_pos = self.analysis_pos + analysis_hop
  if source.length() > 0 {
    let nf = source.length().to_double()
    if self.analysis_pos >= nf {
      self.analysis_pos = self.analysis_pos % nf
    }
  }
  self.out_cursor = 0
}

///|
/// Render `frames` time-stretched samples into preallocated `out` buffer.
pub fn WsolaStretcher::render_block(
  self : WsolaStretcher,
  source : FixedArray[Double],
  out : FixedArray[Double],
  frames : Int,
) -> Unit {
  let n = if frames < out.length() { frames } else { out.length() }
  if n <= 0 {
    return
  }
  if source.length() == 0 {
    for i in 0..<n {
      out[i] = 0.0
    }
    return
  }
  for i in 0..<n {
    if self.out_cursor >= self.synth_hop {
      self.synthesize_next_hop(source)
    }
    out[i] = sanitize_finite(self.overlap_buf[self.out_cursor])
    self.out_cursor = self.out_cursor + 1
  }
}

///|
pub fn WsolaStretcher::last_lag(self : WsolaStretcher) -> Int {
  self.last_lag
}

///|
pub fn WsolaStretcher::delta_max(self : WsolaStretcher) -> Int {
  self.delta_max
}
