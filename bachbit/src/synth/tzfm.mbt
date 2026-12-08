///|
#derive(Debug, Eq)
pub(all) enum FmMode {
  TzLinearFm
  PhaseMod
}

///|
pub const FM_OPS : Int = 4

///|
/// 4-operator Through-Zero Linear FM & Phase Modulation matrix synthesizer
/// with 2-sample averaged self-feedback damping and zero-allocation hot rendering.
pub struct TzfmSynth {
  mut mode : FmMode
  phases : FixedArray[Double]
  ratios : FixedArray[Double]
  detune_hz : FixedArray[Double]
  levels : FixedArray[Double]
  feedback : FixedArray[Double]
  out_gains : FixedArray[Double]
  mod_matrix : FixedArray[Double]
  prev1 : FixedArray[Double]
  prev2 : FixedArray[Double]
  op_out : FixedArray[Double]
}

///|
/// Creates a 4-operator TZFM/PM synth. By default operator 0 is carrier (`out_gain = 1.0`)
/// and operators 1..3 are harmonic modulators (`ratio = 1, 2, 3, 4`).
pub fn TzfmSynth::new(mode? : FmMode = TzLinearFm) -> TzfmSynth {
  let ratios : FixedArray[Double] = [1.0, 2.0, 3.0, 4.0]
  let out_gains : FixedArray[Double] = [1.0, 0.0, 0.0, 0.0]
  let levels : FixedArray[Double] = [1.0, 1.0, 1.0, 1.0]
  {
    mode,
    phases: FixedArray::make(FM_OPS, 0.0),
    ratios,
    detune_hz: FixedArray::make(FM_OPS, 0.0),
    levels,
    feedback: FixedArray::make(FM_OPS, 0.0),
    out_gains,
    mod_matrix: FixedArray::make(FM_OPS * FM_OPS, 0.0),
    prev1: FixedArray::make(FM_OPS, 0.0),
    prev2: FixedArray::make(FM_OPS, 0.0),
    op_out: FixedArray::make(FM_OPS, 0.0),
  }
}

///|
pub fn TzfmSynth::set_mode(self : TzfmSynth, mode : FmMode) -> Unit {
  self.mode = mode
}

///|
/// Configures operator `idx in 0..<4`. Out-of-range indices are ignored safely.
pub fn TzfmSynth::set_op(
  self : TzfmSynth,
  idx : Int,
  ratio? : Double = 1.0,
  detune_hz? : Double = 0.0,
  level? : Double = 1.0,
  feedback? : Double = 0.0,
  out_gain? : Double = 0.0,
) -> Unit {
  if idx < 0 || idx >= FM_OPS {
    return
  }
  self.ratios[idx] = clamp_double(ratio, 0.0, 64.0)
  self.detune_hz[idx] = clamp_double(detune_hz, -10000.0, 10000.0)
  self.levels[idx] = clamp_double(level, 0.0, 16.0)
  self.feedback[idx] = clamp_double(feedback, -4.0, 4.0)
  self.out_gains[idx] = clamp_double(out_gain, 0.0, 4.0)
}

///|
/// Sets modulation depth from source operator `src` into destination operator `dst`.
/// In `TzLinearFm` mode `amount` is a linear frequency-index multiplier (may drive `dst`
/// frequency through zero into negative phase increments); in `PhaseMod` mode it is radians.
pub fn TzfmSynth::set_mod(
  self : TzfmSynth,
  src~ : Int,
  dst~ : Int,
  amount~ : Double,
) -> Unit {
  if src < 0 || src >= FM_OPS || dst < 0 || dst >= FM_OPS {
    return
  }
  self.mod_matrix[dst * FM_OPS + src] = clamp_double(amount, -64.0, 64.0)
}

///|
pub fn TzfmSynth::reset(self : TzfmSynth) -> Unit {
  for i = 0; i < FM_OPS; i = i + 1 {
    self.phases[i] = 0.0
    self.prev1[i] = 0.0
    self.prev2[i] = 0.0
    self.op_out[i] = 0.0
  }
}

///|
pub fn TzfmSynth::op_phase(self : TzfmSynth, idx : Int) -> Double {
  if idx < 0 || idx >= FM_OPS {
    0.0
  } else {
    self.phases[idx]
  }
}

///|
/// Advances all 4 operators by one sample and returns the mixed carrier output.
pub fn TzfmSynth::tick(
  self : TzfmSynth,
  freq_hz : Double,
  sample_rate : Double,
) -> Double {
  if sample_rate <= 0.0 || sample_rate.is_nan() || freq_hz.is_nan() {
    return 0.0
  }
  let inv_sr = 1.0 / sample_rate
  match self.mode {
    TzLinearFm => {
      // 1. Evaluate all operator sine outputs with 2-sample damped self-feedback.
      for i = 0; i < FM_OPS; i = i + 1 {
        let avg_fb = 0.5 * (self.prev1[i] + self.prev2[i])
        let y = @math.sin(TAU * self.phases[i] + self.feedback[i] * avg_fb)
        self.op_out[i] = y * self.levels[i]
        self.prev2[i] = self.prev1[i]
        self.prev1[i] = y
      }
      // 2. Apply signed through-zero linear frequency modulation & advance phases.
      let mut mix = 0.0
      for dst = 0; dst < FM_OPS; dst = dst + 1 {
        let base_f = freq_hz * self.ratios[dst] + self.detune_hz[dst]
        let mut fm_hz = 0.0
        let row = dst * FM_OPS
        for src = 0; src < FM_OPS; src = src + 1 {
          let amt = self.mod_matrix[row + src]
          if amt != 0.0 {
            fm_hz = fm_hz + amt * self.op_out[src] * freq_hz
          }
        }
        let dt = clamp_double(
          (base_f + fm_hz) * inv_sr,
          -MAX_NORM_FREQ,
          MAX_NORM_FREQ,
        )
        self.phases[dst] = wrap_phase(self.phases[dst] + dt)
        mix = mix + self.op_out[dst] * self.out_gains[dst]
      }
      mix
    }
    PhaseMod => {
      // Evaluate operators top-down (3 -> 0) so cascading modulators apply zero-delay PM,
      // while cyclic paths naturally take the previous sample's output.
      for k = 0; k < FM_OPS; k = k + 1 {
        let dst = FM_OPS - 1 - k
        let row = dst * FM_OPS
        let mut pm = 0.5 * (self.prev1[dst] + self.prev2[dst]) * self.feedback[dst]
        for src = 0; src < FM_OPS; src = src + 1 {
          let amt = self.mod_matrix[row + src]
          if amt != 0.0 {
            pm = pm + amt * self.op_out[src]
          }
        }
        let y = @math.sin(TAU * self.phases[dst] + pm)
        self.op_out[dst] = y * self.levels[dst]
        self.prev2[dst] = self.prev1[dst]
        self.prev1[dst] = y
      }
      let mut mix = 0.0
      for i = 0; i < FM_OPS; i = i + 1 {
        let base_f = freq_hz * self.ratios[i] + self.detune_hz[i]
        let dt = clamp_double(base_f * inv_sr, -MAX_NORM_FREQ, MAX_NORM_FREQ)
        self.phases[i] = wrap_phase(self.phases[i] + dt)
        mix = mix + self.op_out[i] * self.out_gains[i]
      }
      mix
    }
  }
}

///|
pub fn TzfmSynth::render_block(
  self : TzfmSynth,
  freq_hz : Double,
  sample_rate : Double,
  out : FixedArray[Double],
  frames : Int,
) -> Unit {
  let n = if frames < out.length() { frames } else { out.length() }
  for i = 0; i < n; i = i + 1 {
    out[i] = self.tick(freq_hz, sample_rate)
  }
}
