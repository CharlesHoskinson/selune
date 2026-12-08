///|
/// Second-order direct-form II transposed biquad filter state in Double precision.
priv struct Biquad {
  b0 : Double
  b1 : Double
  b2 : Double
  a1 : Double
  a2 : Double
  mut z1 : Double
  mut z2 : Double
}

///|
fn Biquad::new(
  b0 : Double,
  b1 : Double,
  b2 : Double,
  a1 : Double,
  a2 : Double,
) -> Biquad {
  { b0, b1, b2, a1, a2, z1: 0.0, z2: 0.0 }
}

///|
fn Biquad::process(self : Biquad, x : Double) -> Double {
  let y = self.b0 * x + self.z1
  self.z1 = self.b1 * x - self.a1 * y + self.z2
  self.z2 = self.b2 * x - self.a2 * y
  y
}

///|
/// Builds the two-stage ITU-R BS.1770-4 K-weighting biquads for any sample rate
/// (high-shelf acoustic head pre-filter + RLB high-pass, matching libebur128/ITU spec).
fn make_k_weighting_stage1(sr : Double) -> Biquad {
  let f0 = 1681.974450955533
  let gain_db = 3.999843853973347
  let q = 0.7071752369554196
  let k = @math.tan(PI * f0 / sr)
  let vh = @math.pow(10.0, gain_db / 20.0)
  let vb = @math.pow(vh, 0.4996667741545416)
  let a0 = 1.0 + k / q + k * k
  Biquad::new(
    (vh + vb * k / q + k * k) / a0,
    2.0 * (k * k - vh) / a0,
    (vh - vb * k / q + k * k) / a0,
    2.0 * (k * k - 1.0) / a0,
    (1.0 - k / q + k * k) / a0,
  )
}

///|
fn make_k_weighting_stage2(sr : Double) -> Biquad {
  let f0 = 38.13547087602444
  let q = 0.5003270373238773
  let k = @math.tan(PI * f0 / sr)
  let a0 = 1.0 + k / q + k * k
  Biquad::new(
    1.0,
    -2.0,
    1.0,
    2.0 * (k * k - 1.0) / a0,
    (1.0 - k / q + k * k) / a0,
  )
}

///|
/// 4x polyphase FIR oversampling True Peak detector (4 phases x 12 taps = 48 taps,
/// Kaiser-windowed sinc matching ITU-R BS.1770-4 Annex 2).
priv struct TruePeak4x {
  phases : FixedArray[FixedArray[Double]]
  hist : FixedArray[Double]
  mut head : Int
  mut max_peak : Double
}

///|
fn TruePeak4x::new() -> TruePeak4x {
  let taps_per_phase = 12
  let half = 6.0
  let phases = FixedArray::make(4, FixedArray::make(taps_per_phase, 0.0))
  for p in 0..<4 {
    let coefs = FixedArray::make(taps_per_phase, 0.0)
    let frac = p.to_double() * 0.25
    let mut sum = 0.0
    for k in 0..<taps_per_phase {
      let x = (k - 5).to_double() - frac
      let w = sinc(x) * kaiser_win(x, half, 5.5)
      coefs[k] = w
      sum = sum + w
    }
    for k in 0..<taps_per_phase {
      coefs[k] = coefs[k] / sum
    }
    phases[p] = coefs
  }
  { phases, hist: FixedArray::make(taps_per_phase, 0.0), head: 0, max_peak: 0.0 }
}

///|
fn TruePeak4x::ingest(self : TruePeak4x, x : Double) -> Unit {
  let n = 12
  self.hist[self.head] = x
  self.head = (self.head + 1) % n
  let ax = x.abs()
  if ax > self.max_peak {
    self.max_peak = ax
  }
  for p in 0..<4 {
    let coefs = self.phases[p]
    let mut acc = 0.0
    for k in 0..<n {
      let idx = (self.head + k) % n
      acc = acc + self.hist[idx] * coefs[k]
    }
    let a = acc.abs()
    if a > self.max_peak {
      self.max_peak = a
    }
  }
}

///|
/// Summary loudness and peak measurement following ITU-R BS.1770-4 / EBU R128.
#derive(Debug, Eq)
pub(all) struct LoudnessReport {
  integrated_lufs : Double
  momentary_max_lufs : Double
  true_peak_dbtp : Double
  sample_peak_dbfs : Double
  gated_blocks : Int
}

///|
/// Streaming ITU-R BS.1770-4 / EBU R128 loudness and 4x True Peak meter.
pub struct LufsMeter {
  sample_rate : Int
  channels : Int
  frames_100ms : Int
  priv stage1 : FixedArray[Biquad]
  priv stage2 : FixedArray[Biquad]
  priv tp : FixedArray[TruePeak4x]
  priv hop_energy : FixedArray[Double]
  mut hop_pos : Int
  priv ring_100ms : FixedArray[Double]
  mut ring_head : Int
  mut hops_filled : Int
  priv block_energies : Array[Double]
  mut momentary_max_energy : Double
  mut max_sample_peak : Double
}

///|
/// Creates a streaming LufsMeter for 1 or 2 channels at `sample_rate` Hz.
pub fn LufsMeter::new(sample_rate : Int, channels? : Int = 2) -> LufsMeter {
  let sr = if sample_rate < 8000 { 48000 } else { sample_rate }
  let ch = if channels <= 1 { 1 } else { 2 }
  let frames_100ms = if sr / 10 > 0 { sr / 10 } else { 1 }
  let sr_f = sr.to_double()
  let stage1 = FixedArray::make(ch, make_k_weighting_stage1(sr_f))
  let stage2 = FixedArray::make(ch, make_k_weighting_stage2(sr_f))
  let tp = FixedArray::make(ch, TruePeak4x::new())
  for c in 0..<ch {
    stage1[c] = make_k_weighting_stage1(sr_f)
    stage2[c] = make_k_weighting_stage2(sr_f)
    tp[c] = TruePeak4x::new()
  }
  {
    sample_rate: sr,
    channels: ch,
    frames_100ms,
    stage1,
    stage2,
    tp,
    hop_energy: FixedArray::make(ch, 0.0),
    hop_pos: 0,
    ring_100ms: FixedArray::make(4, 0.0),
    ring_head: 0,
    hops_filled: 0,
    block_energies: [],
    momentary_max_energy: 0.0,
    max_sample_peak: 0.0,
  }
}

///|
/// Ingests one stereo frame `(l, r)` into the streaming K-weighting, 400ms block, and 4x true-peak pipeline.
pub fn LufsMeter::ingest_frame(
  self : LufsMeter,
  l : Double,
  r : Double,
) -> Unit {
  let al = l.abs()
  if al > self.max_sample_peak {
    self.max_sample_peak = al
  }
  self.tp[0].ingest(l)
  let kl = self.stage2[0].process(self.stage1[0].process(l))
  self.hop_energy[0] = self.hop_energy[0] + kl * kl
  if self.channels >= 2 {
    let ar = r.abs()
    if ar > self.max_sample_peak {
      self.max_sample_peak = ar
    }
    self.tp[1].ingest(r)
    let kr = self.stage2[1].process(self.stage1[1].process(r))
    self.hop_energy[1] = self.hop_energy[1] + kr * kr
  }
  self.hop_pos = self.hop_pos + 1
  if self.hop_pos >= self.frames_100ms {
    let denom = self.frames_100ms.to_double()
    let mut sum_ch = self.hop_energy[0] / denom
    self.hop_energy[0] = 0.0
    if self.channels >= 2 {
      sum_ch = sum_ch + self.hop_energy[1] / denom
      self.hop_energy[1] = 0.0
    }
    self.hop_pos = 0
    self.ring_100ms[self.ring_head] = sum_ch
    self.ring_head = (self.ring_head + 1) % 4
    self.hops_filled = self.hops_filled + 1
    if self.hops_filled >= 4 {
      let block_e = (self.ring_100ms[0] +
        self.ring_100ms[1] +
        self.ring_100ms[2] +
        self.ring_100ms[3]) *
        0.25
      if block_e > self.momentary_max_energy {
        self.momentary_max_energy = block_e
      }
      self.block_energies.push(block_e)
    }
  }
}

///|
/// Ingests an entire AudioSample into the LufsMeter.
pub fn LufsMeter::ingest_sample(
  self : LufsMeter,
  sample : AudioSample,
) -> Unit {
  for i in 0..<sample.frames {
    let l = sample.left[i]
    let r = match sample.right {
      Some(rb) => rb[i]
      None => l
    }
    self.ingest_frame(l, r)
  }
}

///|
/// Converts mean weighted K-filtered energy to LUFS: L_K = -0.691 + 10 * log10(energy).
fn energy_to_lufs(energy : Double) -> Double {
  if energy <= 0.0 {
    @double.neg_infinity
  } else {
    -0.691 + 10.0 * @math.log10(energy)
  }
}

///|
/// Converts linear amplitude to dBFS / dBTP.
fn amp_to_db(amp : Double) -> Double {
  if amp <= 0.0 {
    @double.neg_infinity
  } else {
    20.0 * @math.log10(amp)
  }
}

///|
/// Computes two-stage BS.1770-4 gated integrated loudness in LUFS (-70.0 LUFS absolute, -10.0 LU relative).
pub fn LufsMeter::integrated_lufs(self : LufsMeter) -> Double {
  // Absolute gate energy threshold corresponding to -70.0 LUFS.
  let abs_gate = @math.pow(10.0, (-70.0 + 0.691) / 10.0)
  let mut abs_sum = 0.0
  let mut abs_count = 0
  for e in self.block_energies {
    if e >= abs_gate {
      abs_sum = abs_sum + e
      abs_count = abs_count + 1
    }
  }
  if abs_count == 0 {
    return @double.neg_infinity
  }
  let ungated_mean = abs_sum / abs_count.to_double()
  // Relative gate: -10.0 LU below ungated mean (factor 0.1 in linear energy).
  let rel_gate = ungated_mean * 0.1
  let mut rel_sum = 0.0
  let mut rel_count = 0
  for e in self.block_energies {
    if e >= abs_gate && e >= rel_gate {
      rel_sum = rel_sum + e
      rel_count = rel_count + 1
    }
  }
  if rel_count == 0 {
    @double.neg_infinity
  } else {
    energy_to_lufs(rel_sum / rel_count.to_double())
  }
}

///|
/// Returns the maximum 4x oversampled True Peak across all ingested channels in linear amplitude.
pub fn LufsMeter::true_peak_linear(self : LufsMeter) -> Double {
  let mut pk = self.tp[0].max_peak
  if self.channels >= 2 && self.tp[1].max_peak > pk {
    pk = self.tp[1].max_peak
  }
  pk
}

///|
/// Returns the maximum 4x oversampled True Peak in dBTP.
pub fn LufsMeter::true_peak_dbtp(self : LufsMeter) -> Double {
  amp_to_db(self.true_peak_linear())
}

///|
/// Produces a full LoudnessReport snapshot from the current meter state.
pub fn LufsMeter::report(self : LufsMeter) -> LoudnessReport {
  let abs_gate = @math.pow(10.0, (-70.0 + 0.691) / 10.0)
  let mut abs_sum = 0.0
  let mut abs_count = 0
  for e in self.block_energies {
    if e >= abs_gate {
      abs_sum = abs_sum + e
      abs_count = abs_count + 1
    }
  }
  let mut rel_count = 0
  let mut rel_sum = 0.0
  if abs_count > 0 {
    let rel_gate = abs_sum / abs_count.to_double() * 0.1
    for e in self.block_energies {
      if e >= abs_gate && e >= rel_gate {
        rel_sum = rel_sum + e
        rel_count = rel_count + 1
      }
    }
  }
  let integrated = if rel_count > 0 {
    energy_to_lufs(rel_sum / rel_count.to_double())
  } else {
    @double.neg_infinity
  }
  {
    integrated_lufs: integrated,
    momentary_max_lufs: energy_to_lufs(self.momentary_max_energy),
    true_peak_dbtp: self.true_peak_dbtp(),
    sample_peak_dbfs: amp_to_db(self.max_sample_peak),
    gated_blocks: rel_count,
  }
}

///|
/// Convenience one-shot BS.1770-4 loudness and 4x true-peak analysis of an AudioSample.
pub fn measure_loudness(sample : AudioSample) -> LoudnessReport {
  let meter = LufsMeter::new(sample.sample_rate, channels=sample.channels)
  meter.ingest_sample(sample)
  meter.report()
}

///|
/// Minimum and maximum stereo-union extrema for one waveform peak bin.
#derive(Debug, Eq)
pub(all) struct PeakBin {
  min : Double
  max : Double
}

///|
/// One mipmap resolution level in a hierarchical WaveformPyramid.
#derive(Debug, Eq)
pub(all) struct PeakLevel {
  samples_per_bin : Int
  bins : FixedArray[PeakBin]
}

///|
/// Full-rate single-pass hierarchical waveform peak pyramid supporting O(1) zoom folding.
#derive(Debug, Eq)
pub(all) struct WaveformPyramid {
  sample_rate : Int
  total_frames : Int
  global_peak : Double
  levels : Array[PeakLevel]
}

///|
/// Builds a hierarchical min/max waveform peak pyramid at full audio rate with power-of-two mipmaps.
pub fn WaveformPyramid::build(
  sample : AudioSample,
  base_samples_per_bin? : Int = 64,
) -> WaveformPyramid {
  let step = if base_samples_per_bin < 1 { 1 } else { base_samples_per_bin }
  let total = sample.frames
  if total <= 0 {
    return {
      sample_rate: sample.sample_rate,
      total_frames: 0,
      global_peak: 0.0,
      levels: [],
    }
  }
  let base_count = (total + step - 1) / step
  let base_bins = FixedArray::make(base_count, { min: 0.0, max: 0.0 })
  let mut gpeak = 0.0
  for b in 0..<base_count {
    let start = b * step
    let end = if start + step < total { start + step } else { total }
    let mut lo = 1.0e9
    let mut hi = -1.0e9
    for i in start..<end {
      let l = sample.left[i]
      if l < lo {
        lo = l
      }
      if l > hi {
        hi = l
      }
      match sample.right {
        Some(rb) => {
          let r = rb[i]
          if r < lo {
            lo = r
          }
          if r > hi {
            hi = r
          }
        }
        None => ()
      }
    }
    if -lo > gpeak {
      gpeak = -lo
    }
    if hi > gpeak {
      gpeak = hi
    }
    base_bins[b] = { min: lo, max: hi }
  }
  let levels : Array[PeakLevel] = [{ samples_per_bin: step, bins: base_bins }]
  let mut cur_step = step
  let mut cur_bins = base_bins
  while cur_bins.length() > 1 {
    let parent_len = (cur_bins.length() + 1) / 2
    let parent = FixedArray::make(parent_len, { min: 0.0, max: 0.0 })
    for p in 0..<parent_len {
      let left_bin = cur_bins[p * 2]
      let right_idx = p * 2 + 1
      if right_idx < cur_bins.length() {
        let right_bin = cur_bins[right_idx]
        let mn = if left_bin.min < right_bin.min {
          left_bin.min
        } else {
          right_bin.min
        }
        let mx = if left_bin.max > right_bin.max {
          left_bin.max
        } else {
          right_bin.max
        }
        parent[p] = { min: mn, max: mx }
      } else {
        parent[p] = left_bin
      }
    }
    cur_step = cur_step * 2
    cur_bins = parent
    levels.push({ samples_per_bin: cur_step, bins: parent })
  }
  { sample_rate: sample.sample_rate, total_frames: total, global_peak: gpeak, levels }
}

///|
/// Selects the finest pyramid mipmap level whose bin count is at most `max_bins`.
pub fn WaveformPyramid::query_level(
  self : WaveformPyramid,
  max_bins : Int,
) -> PeakLevel? {
  if self.levels.length() == 0 {
    return None
  }
  for lvl in self.levels {
    if lvl.bins.length() <= max_bins {
      return Some(lvl)
    }
  }
  Some(self.levels[self.levels.length() - 1])
}
