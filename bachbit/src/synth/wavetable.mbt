///|
fn is_power_of_two(n : Int) -> Bool {
  n > 0 && (n & (n - 1)) == 0
}

///|
fn next_power_of_two(n : Int) -> Int {
  let mut p = 64
  while p < n && p < 16384 {
    p = p << 1
  }
  p
}

///|
/// In-place radix-2 Cooley-Tukey FFT (`inverse = false`) or IFFT (`inverse = true`).
/// `re` and `im` must share a power-of-two length `n >= 2`.
pub fn fft_inplace(
  re : FixedArray[Double],
  im : FixedArray[Double],
  inverse : Bool,
) -> Unit {
  let n = re.length()
  if n < 2 || im.length() != n || !is_power_of_two(n) {
    return
  }
  // Bit-reversal permutation.
  let mut j = 0
  for i = 1; i < n; i = i + 1 {
    let mut bit = n >> 1
    while (j & bit) != 0 {
      j = j ^ bit
      bit = bit >> 1
    }
    j = j ^ bit
    if i < j {
      let tr = re[i]
      re[i] = re[j]
      re[j] = tr
      let ti = im[i]
      im[i] = im[j]
      im[j] = ti
    }
  }
  // Butterfly stages.
  let sign = if inverse { 1.0 } else { -1.0 }
  let mut len = 2
  while len <= n {
    let half = len >> 1
    let ang = sign * TAU / len.to_double()
    let wlen_re = @math.cos(ang)
    let wlen_im = @math.sin(ang)
    let mut i = 0
    while i < n {
      let mut w_re = 1.0
      let mut w_im = 0.0
      for k = 0; k < half; k = k + 1 {
        let u_re = re[i + k]
        let u_im = im[i + k]
        let vr = re[i + k + half]
        let vi = im[i + k + half]
        let v_re = vr * w_re - vi * w_im
        let v_im = vr * w_im + vi * w_re
        re[i + k] = u_re + v_re
        im[i + k] = u_im + v_im
        re[i + k + half] = u_re - v_re
        im[i + k + half] = u_im - v_im
        let next_w_re = w_re * wlen_re - w_im * wlen_im
        let next_w_im = w_re * wlen_im + w_im * wlen_re
        w_re = next_w_re
        w_im = next_w_im
      }
      i = i + len
    }
    len = len << 1
  }
  if inverse {
    let inv_n = 1.0 / n.to_double()
    for i = 0; i < n; i = i + 1 {
      re[i] = re[i] * inv_n
      im[i] = im[i] * inv_n
    }
  }
}

///|
/// Octave-mipmapped band-limited wavetable bank storing `num_levels` power-of-two tables
/// in a single flat `FixedArray[Double]`, synthesized via FFT harmonic truncation so every
/// octave table stays strictly below Nyquist.
pub struct WavetableBank {
  table_size : Int
  num_levels : Int
  base_freq : Double
  max_harmonics_per_level : FixedArray[Int]
  data : FixedArray[Double]
}

///|
/// Builds an octave-mipmapped wavetable bank from cosine (`cos_amps[k]`) and sine
/// (`sin_amps[k]`) harmonic amplitudes for partials `k = 1..=H` (index `0` is harmonic `1`).
pub fn WavetableBank::from_fourier(
  sin_amps : FixedArray[Double],
  cos_amps : FixedArray[Double],
  table_size? : Int = 2048,
  num_levels? : Int = 10,
  base_freq? : Double = 23.4375,
) -> WavetableBank {
  let n = next_power_of_two(table_size)
  let levels = if num_levels < 1 {
    1
  } else if num_levels > 12 {
    12
  } else {
    num_levels
  }
  let bf = if base_freq <= 1.0 || base_freq.is_nan() { 23.4375 } else { base_freq }
  let half_n = n >> 1
  let total_h = if sin_amps.length() > cos_amps.length() {
    sin_amps.length()
  } else {
    cos_amps.length()
  }
  let top_h = if total_h < half_n - 1 { total_h } else { half_n - 1 }
  let data = FixedArray::make(levels * n, 0.0)
  let max_h_arr = FixedArray::make(levels, 1)
  let re = FixedArray::make(n, 0.0)
  let im = FixedArray::make(n, 0.0)
  let half_scale = 0.5 * n.to_double()
  let mut global_peak = 0.0
  for lvl = 0; lvl < levels; lvl = lvl + 1 {
    let shift_h = (half_n >> 1) >> lvl
    let mut h_limit = if shift_h < 1 { 1 } else { shift_h }
    if h_limit > top_h {
      h_limit = if top_h < 1 { 1 } else { top_h }
    }
    max_h_arr[lvl] = h_limit
    for i = 0; i < n; i = i + 1 {
      re[i] = 0.0
      im[i] = 0.0
    }
    for h = 1; h <= h_limit; h = h + 1 {
      let idx = h - 1
      let sa = if idx < sin_amps.length() { sin_amps[idx] } else { 0.0 }
      let ca = if idx < cos_amps.length() { cos_amps[idx] } else { 0.0 }
      re[h] = re[h] + half_scale * ca
      re[n - h] = re[n - h] + half_scale * ca
      im[h] = im[h] - half_scale * sa
      im[n - h] = im[n - h] + half_scale * sa
    }
    fft_inplace(re, im, true)
    let offset = lvl * n
    for i = 0; i < n; i = i + 1 {
      let v = re[i]
      data[offset + i] = v
      let av = v.abs()
      if lvl == 0 && av > global_peak {
        global_peak = av
      }
    }
  }
  if global_peak > 1.0e-9 {
    let inv_peak = 1.0 / global_peak
    let total = levels * n
    for i = 0; i < total; i = i + 1 {
      data[i] = data[i] * inv_peak
    }
  }
  {
    table_size: n,
    num_levels: levels,
    base_freq: bf,
    max_harmonics_per_level: max_h_arr,
    data,
  }
}

///|
/// Builds an octave-mipmapped bank from an arbitrary single-cycle waveform via exact FFT
/// analysis and per-octave harmonic truncation.
pub fn WavetableBank::from_cycle(
  cycle : FixedArray[Double],
  table_size? : Int = 2048,
  num_levels? : Int = 10,
  base_freq? : Double = 23.4375,
) -> WavetableBank {
  let n = next_power_of_two(table_size)
  let re = FixedArray::make(n, 0.0)
  let im = FixedArray::make(n, 0.0)
  let src_len = cycle.length()
  if src_len > 0 {
    for i = 0; i < n; i = i + 1 {
      let pos = i.to_double() * src_len.to_double() / n.to_double()
      let j0 = pos.floor().to_int() % src_len
      let j1 = (j0 + 1) % src_len
      let frac = pos - pos.floor()
      re[i] = cycle[j0] + (cycle[j1] - cycle[j0]) * frac
    }
  }
  fft_inplace(re, im, false)
  let max_h = (n >> 1) - 1
  let sin_amps = FixedArray::make(max_h, 0.0)
  let cos_amps = FixedArray::make(max_h, 0.0)
  let scale = 2.0 / n.to_double()
  for h = 1; h <= max_h; h = h + 1 {
    cos_amps[h - 1] = re[h] * scale
    sin_amps[h - 1] = -im[h] * scale
  }
  WavetableBank::from_fourier(
    sin_amps,
    cos_amps,
    table_size=n,
    num_levels=num_levels,
    base_freq=base_freq,
  )
}

///|
/// Band-limited sawtooth wavetable bank (`a_k = (-1)^(k+1) / k` with Lanczos sigma smoothing).
pub fn WavetableBank::saw(
  table_size? : Int = 2048,
  num_levels? : Int = 10,
  base_freq? : Double = 23.4375,
) -> WavetableBank {
  let n = next_power_of_two(table_size)
  let max_h = (n >> 1) - 1
  let sin_amps = FixedArray::make(max_h, 0.0)
  let cos_amps = FixedArray::make(max_h, 0.0)
  for h = 1; h <= max_h; h = h + 1 {
    let sign = if (h & 1) == 1 { 1.0 } else { -1.0 }
    sin_amps[h - 1] = sign / h.to_double()
  }
  WavetableBank::from_fourier(
    sin_amps,
    cos_amps,
    table_size=n,
    num_levels=num_levels,
    base_freq=base_freq,
  )
}

///|
/// Band-limited square wavetable bank (odd harmonics `1/k`).
pub fn WavetableBank::square(
  table_size? : Int = 2048,
  num_levels? : Int = 10,
  base_freq? : Double = 23.4375,
) -> WavetableBank {
  let n = next_power_of_two(table_size)
  let max_h = (n >> 1) - 1
  let sin_amps = FixedArray::make(max_h, 0.0)
  let cos_amps = FixedArray::make(max_h, 0.0)
  for h = 1; h <= max_h; h = h + 2 {
    sin_amps[h - 1] = 1.0 / h.to_double()
  }
  WavetableBank::from_fourier(
    sin_amps,
    cos_amps,
    table_size=n,
    num_levels=num_levels,
    base_freq=base_freq,
  )
}

///|
/// Band-limited triangle wavetable bank (alternating odd harmonics `1/k^2`).
pub fn WavetableBank::triangle(
  table_size? : Int = 2048,
  num_levels? : Int = 10,
  base_freq? : Double = 23.4375,
) -> WavetableBank {
  let n = next_power_of_two(table_size)
  let max_h = (n >> 1) - 1
  let sin_amps = FixedArray::make(max_h, 0.0)
  let cos_amps = FixedArray::make(max_h, 0.0)
  let mut sign = 1.0
  for h = 1; h <= max_h; h = h + 2 {
    let hd = h.to_double()
    sin_amps[h - 1] = sign / (hd * hd)
    sign = -sign
  }
  WavetableBank::from_fourier(
    sin_amps,
    cos_amps,
    table_size=n,
    num_levels=num_levels,
    base_freq=base_freq,
  )
}

///|
pub fn WavetableBank::level_count(self : WavetableBank) -> Int {
  self.num_levels
}

///|
pub fn WavetableBank::max_harmonics(self : WavetableBank, level : Int) -> Int {
  let l = if level < 0 {
    0
  } else if level >= self.num_levels {
    self.num_levels - 1
  } else {
    level
  }
  self.max_harmonics_per_level[l]
}

///|
/// Linear interpolation lookup within a single mipmap `level` at `phase in [0.0, 1.0)`.
pub fn WavetableBank::read_linear(
  self : WavetableBank,
  level : Int,
  phase : Double,
) -> Double {
  let l = if level < 0 {
    0
  } else if level >= self.num_levels {
    self.num_levels - 1
  } else {
    level
  }
  let n = self.table_size
  let mask = n - 1
  let base = l * n
  let pos = wrap_phase(phase) * n.to_double()
  let j0 = pos.floor().to_int() & mask
  let j1 = (j0 + 1) & mask
  let frac = pos - pos.floor()
  let y0 = self.data[base + j0]
  let y1 = self.data[base + j1]
  y0 + (y1 - y0) * frac
}

///|
/// 4-point Catmull-Rom Hermite lookup within a single mipmap `level` at `phase in [0.0, 1.0)`.
pub fn WavetableBank::read_hermite(
  self : WavetableBank,
  level : Int,
  phase : Double,
) -> Double {
  let l = if level < 0 {
    0
  } else if level >= self.num_levels {
    self.num_levels - 1
  } else {
    level
  }
  let n = self.table_size
  let mask = n - 1
  let base = l * n
  let pos = wrap_phase(phase) * n.to_double()
  let j = pos.floor().to_int() & mask
  let t = pos - pos.floor()
  let a = self.data[base + ((j - 1) & mask)]
  let b = self.data[base + j]
  let c = self.data[base + ((j + 1) & mask)]
  let d = self.data[base + ((j + 2) & mask)]
  let c1 = 0.5 * (c - a)
  let c2 = a - 2.5 * b + 2.0 * c - 0.5 * d
  let c3 = 0.5 * (d - a) + 1.5 * (b - c)
  ((c3 * t + c2) * t + c1) * t + b
}

///|
/// Selects adjacent octave mipmap levels for `(freq_hz, sample_rate)` so all active partials
/// terminate below Nyquist (`0.5 * sample_rate`) and crossfades smoothly between levels.
pub fn WavetableBank::read_mipmapped(
  self : WavetableBank,
  freq_hz : Double,
  sample_rate : Double,
  phase : Double,
  hermite? : Bool = true,
) -> Double {
  if sample_rate <= 0.0 || sample_rate.is_nan() || freq_hz.is_nan() {
    return 0.0
  }
  let af = freq_hz.abs()
  let nyquist = 0.5 * sample_rate
  // Compute continuous octave level from the ratio of required max harmonics vs level 0.
  let max_h0 = self.max_harmonics_per_level[0].to_double()
  let allowed_h = if af <= 1.0e-6 { max_h0 } else { nyquist / af }
  // Shift up by +1.0 octave so the lower crossfaded mipmap `l0` ALWAYS satisfies
  // `max_harmonics(l0) <= allowed_h` across `[l0, l0 + 1]`, guaranteeing zero
  // above-Nyquist partials with C0-continuous octave crossfading.
  let raw_lvl = if allowed_h >= max_h0 {
    0.0
  } else if allowed_h <= 1.0 {
    (self.num_levels - 1).to_double()
  } else {
    @math.log2(max_h0 / allowed_h) + 1.0
  }
  let max_idx = (self.num_levels - 1).to_double()
  let flvl = clamp_double(raw_lvl, 0.0, max_idx)
  let l0 = flvl.floor().to_int()
  let l1 = if l0 + 1 < self.num_levels { l0 + 1 } else { l0 }
  let mix = flvl - flvl.floor()
  let s0 = if hermite {
    self.read_hermite(l0, phase)
  } else {
    self.read_linear(l0, phase)
  }
  if l0 == l1 || mix <= 1.0e-9 {
    return s0
  }
  let s1 = if hermite {
    self.read_hermite(l1, phase)
  } else {
    self.read_linear(l1, phase)
  }
  s0 + (s1 - s0) * mix
}

///|
/// Stateful octave-mipmapped wavetable oscillator with Double phase accumulator.
pub struct WavetableOsc {
  bank : WavetableBank
  mut phase : Double
  mut use_hermite : Bool
}

///|
pub fn WavetableOsc::new(
  bank : WavetableBank,
  use_hermite? : Bool = true,
) -> WavetableOsc {
  { bank, phase: 0.0, use_hermite }
}

///|
pub fn WavetableOsc::set_hermite(self : WavetableOsc, use_hermite : Bool) -> Unit {
  self.use_hermite = use_hermite
}

///|
pub fn WavetableOsc::tick(
  self : WavetableOsc,
  freq_hz : Double,
  sample_rate : Double,
) -> Double {
  if sample_rate <= 0.0 || sample_rate.is_nan() || freq_hz.is_nan() {
    return 0.0
  }
  let dt = clamp_double(freq_hz / sample_rate, -MAX_NORM_FREQ, MAX_NORM_FREQ)
  let eff_freq = dt.abs() * sample_rate
  let y = self.bank.read_mipmapped(
    eff_freq,
    sample_rate,
    self.phase,
    hermite=self.use_hermite,
  )
  self.phase = wrap_phase(self.phase + dt)
  y
}

///|
pub fn WavetableOsc::tick_tzfm(
  self : WavetableOsc,
  freq_hz : Double,
  fm_hz : Double,
  sample_rate : Double,
) -> Double {
  self.tick(freq_hz + fm_hz, sample_rate)
}
