///|
#derive(Debug, Eq)
pub(all) enum WavetablePreset {
  WarmAnalog
  FormantChoir
  GlassBell
  BrassMorph
}

///|
/// 2D multi-frame band-limited morphing wavetable set (`4..16` octave-mipmapped
/// spectral frames). Evaluates strictly band-limited octave-crossfaded interpolation
/// across both phase and `morph_pos in [0.0, 1.0]` with zero hot-path allocations.
pub struct WavetableSet {
  frames : FixedArray[WavetableBank]
  num_frames : Int
}

///|
fn build_harmonic_frame(
  table_size : Int,
  num_levels : Int,
  max_h : Int,
  amp_fn : (Int) -> Double,
) -> WavetableBank {
  let sin_amps = FixedArray::make(max_h, 0.0)
  let cos_amps = FixedArray::make(max_h, 0.0)
  for h = 1; h <= max_h; h = h + 1 {
    sin_amps[h - 1] = amp_fn(h)
  }
  WavetableBank::from_fourier(sin_amps, cos_amps, table_size~, num_levels~)
}

///|
fn gaussian(x : Double, center : Double, width : Double) -> Double {
  let d = (x - center) / width
  @math.exp(-0.5 * d * d)
}

///|
/// Builds a rich 8-frame band-limited 2D morphing `WavetableSet` preset.
pub fn WavetableSet::preset(
  kind : WavetablePreset,
  table_size? : Int = 1024,
  num_levels? : Int = 9,
) -> WavetableSet {
  let n_frames = 8
  let max_h = 96
  let frames = FixedArray::makei(n_frames, fi => {
    let m = fi.to_double() / (n_frames - 1).to_double()
    match kind {
      WarmAnalog =>
        // Morphs smoothly: pure sine -> warm triangle -> hollow square -> bright saw -> resonant saw.
        build_harmonic_frame(table_size, num_levels, max_h, h => {
          let hd = h.to_double()
          let odd = (h & 1) == 1
          let saw_a = (if odd { 1.0 } else { -1.0 }) / hd
          let sqr_a = if odd { 1.0 / hd } else { 0.0 }
          let tri_a = if odd {
            let s = if ((h - 1) & 2) == 0 { 1.0 } else { -1.0 }
            s / (hd * hd)
          } else {
            0.0
          }
          let rolloff = @math.exp(-hd * (1.0 - m) * 0.14)
          if h == 1 {
            1.0
          } else if m < 0.33 {
            let t = m / 0.33
            tri_a * t * rolloff
          } else if m < 0.66 {
            let t = (m - 0.33) / 0.33
            (tri_a * (1.0 - t) + sqr_a * t) * rolloff
          } else {
            let t = (m - 0.66) / 0.34
            let bright = (sqr_a * (1.0 - t) + saw_a * t) * rolloff
            let res_peak = 1.0 + 0.9 * t * gaussian(hd, 6.0 + 10.0 * t, 2.5)
            bright * res_peak
          }
        })
      FormantChoir =>
        // Morphs across vowel formant clusters (oo -> oh -> ah -> eh -> ee -> airy soprano).
        build_harmonic_frame(table_size, num_levels, max_h, h => {
          let hd = h.to_double()
          let f1 = 1.5 + 3.2 * @math.sin(m * PI)
          let f2 = 3.5 + 9.5 * m
          let f3 = 11.0 + 8.0 * (1.0 - m * 0.5)
          let env = 0.65 * gaussian(hd, f1, 1.3) +
            0.55 * gaussian(hd, f2, 2.0) +
            0.3 * gaussian(hd, f3, 3.0)
          let base = 1.0 / @math.pow(hd, 0.85)
          base * (0.15 + env)
        })
      GlassBell =>
        // Morphs fundamental sine -> crystalline odd/prime harmonic cluster -> shimmering chime.
        build_harmonic_frame(table_size, num_levels, max_h, h => {
          let hd = h.to_double()
          if h == 1 {
            1.0 - 0.25 * m
          } else {
            let bell_cluster = gaussian(hd, 2.75 + 1.5 * m, 0.7) +
              0.8 * gaussian(hd, 5.4 + 3.0 * m, 0.9) +
              0.65 * gaussian(hd, 8.9 + 5.0 * m, 1.2) +
              0.5 * gaussian(hd, 14.2 + 8.0 * m, 1.8)
            let shimmer = if h % 3 == 0 || h % 5 == 0 { 0.45 * m } else { 0.05 * m }
            (bell_cluster * m + shimmer) / @math.pow(hd, 0.65)
          }
        })
      BrassMorph =>
        // Morphs muted warm horn -> rich trumpet -> blazing fortissimo brass spectrum.
        build_harmonic_frame(table_size, num_levels, max_h, h => {
          let hd = h.to_double()
          let cutoff_h = 2.0 + 34.0 * m * m
          let lp = 1.0 / (1.0 + @math.pow(hd / cutoff_h, 2.5))
          let brass_formant = 1.0 + 0.85 * m * gaussian(hd, 3.0 + 6.0 * m, 2.2)
          let sign = if (h & 1) == 1 { 1.0 } else { -1.0 }
          sign * lp * brass_formant / @math.pow(hd, 0.75)
        })
    }
  })
  { frames, num_frames: n_frames }
}

///|
/// Creates a 2D morphing `WavetableSet` from 1..=16 pre-built octave-mipmapped `WavetableBank`s.
pub fn WavetableSet::from_banks(banks : Array[WavetableBank]) -> WavetableSet {
  let raw_len = banks.length()
  if raw_len <= 0 {
    return WavetableSet::preset(WarmAnalog)
  }
  let n = if raw_len > 16 { 16 } else { raw_len }
  let frames = FixedArray::makei(n, i => banks[i])
  { frames, num_frames: n }
}

///|
pub fn WavetableSet::frame_count(self : WavetableSet) -> Int {
  self.num_frames
}

///|
/// Reads one band-limited sample at `(freq_hz, sample_rate, phase, morph_pos in [0, 1])`
/// with octave mipmap crossfading AND smooth linear frame crossfading. Zero allocations!
pub fn WavetableSet::read(
  self : WavetableSet,
  freq_hz : Double,
  sample_rate : Double,
  phase : Double,
  morph_pos : Double,
  hermite? : Bool = true,
) -> Double {
  if self.num_frames <= 0 ||
    sample_rate <= 0.0 ||
    !sample_rate.is_finite() ||
    !freq_hz.is_finite() {
    return 0.0
  }
  if self.num_frames == 1 {
    return self.frames[0].read_mipmapped(freq_hz, sample_rate, phase, hermite~)
  }
  let m = clamp_double(morph_pos, 0.0, 1.0)
  let scaled = m * (self.num_frames - 1).to_double()
  let i0 = scaled.floor().to_int()
  let i1 = if i0 + 1 < self.num_frames { i0 + 1 } else { i0 }
  let frac = scaled - scaled.floor()
  let s0 = self.frames[i0].read_mipmapped(freq_hz, sample_rate, phase, hermite~)
  if i0 == i1 || frac <= 1.0e-9 {
    return s0
  }
  let s1 = self.frames[i1].read_mipmapped(freq_hz, sample_rate, phase, hermite~)
  s0 + (s1 - s0) * frac
}

///|
/// Stateful 2D morphing wavetable oscillator with `Double` phase accumulator and TZFM support.
pub struct Wavetable2DOsc {
  set : WavetableSet
  mut phase : Double
  mut use_hermite : Bool
}

///|
pub fn Wavetable2DOsc::new(
  set : WavetableSet,
  use_hermite? : Bool = true,
) -> Wavetable2DOsc {
  { set, phase: 0.0, use_hermite }
}

///|
pub fn Wavetable2DOsc::phase(self : Wavetable2DOsc) -> Double {
  self.phase
}

///|
pub fn Wavetable2DOsc::set_phase(self : Wavetable2DOsc, phase : Double) -> Unit {
  self.phase = wrap_phase(phase)
}

///|
pub fn Wavetable2DOsc::set_hermite(
  self : Wavetable2DOsc,
  use_hermite : Bool,
) -> Unit {
  self.use_hermite = use_hermite
}

///|
/// Advances one sample at `(freq_hz, morph_pos, sample_rate)` with zero heap allocations.
pub fn Wavetable2DOsc::tick(
  self : Wavetable2DOsc,
  freq_hz : Double,
  morph_pos : Double,
  sample_rate : Double,
) -> Double {
  if sample_rate <= 0.0 || !sample_rate.is_finite() || !freq_hz.is_finite() {
    return 0.0
  }
  let dt = clamp_double(freq_hz / sample_rate, -MAX_NORM_FREQ, MAX_NORM_FREQ)
  let eff_freq = dt.abs() * sample_rate
  let y = self.set.read(
    eff_freq,
    sample_rate,
    self.phase,
    morph_pos,
    hermite=self.use_hermite,
  )
  self.phase = wrap_phase(self.phase + dt)
  y
}

///|
/// Advances one sample under signed Through-Zero Linear FM while morphing `morph_pos`.
pub fn Wavetable2DOsc::tick_tzfm(
  self : Wavetable2DOsc,
  freq_hz : Double,
  fm_hz : Double,
  morph_pos : Double,
  sample_rate : Double,
) -> Double {
  self.tick(freq_hz + fm_hz, morph_pos, sample_rate)
}

///|
/// Allocation-free block renderer linearly ramping `morph_start -> morph_end` across `frames`.
pub fn Wavetable2DOsc::render_block(
  self : Wavetable2DOsc,
  freq_hz : Double,
  morph_start : Double,
  morph_end : Double,
  sample_rate : Double,
  out : FixedArray[Double],
  frames : Int,
) -> Unit {
  let n = if frames < out.length() { frames } else { out.length() }
  if n <= 0 {
    return
  }
  let m0 = clamp_double(morph_start, 0.0, 1.0)
  let m1 = clamp_double(morph_end, 0.0, 1.0)
  let step = if n > 1 { (m1 - m0) / (n - 1).to_double() } else { 0.0 }
  for i = 0; i < n; i = i + 1 {
    out[i] = self.tick(freq_hz, m0 + step * i.to_double(), sample_rate)
  }
}
