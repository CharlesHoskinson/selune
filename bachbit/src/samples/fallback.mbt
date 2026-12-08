///|
/// Semantic instrument classes for zero-dependency procedural synthesis fallback.
#derive(Debug, Eq)
pub(all) enum FallbackClass {
  DrumKick
  DrumSnare
  DrumHat
  Piano
  Bass
  Pad
  Bell
  Plucked
}

///|
/// Deterministic SplitMix64 PRNG step returning a bipolar Double in [-1.0, 1.0].
fn next_noise(state : Ref[UInt64]) -> Double {
  state.val = state.val + 0x9E3779B97F4A7C15UL
  let mut z = state.val
  z = (z ^ (z >> 30)) * 0xBF58476D1CE4E5B9UL
  z = (z ^ (z >> 27)) * 0x94D049BB133111EBUL
  z = z ^ (z >> 31)
  let top = (z >> 40).to_int()
  top.to_double() / 8388608.0 - 1.0
}

///|
/// Returns true if `haystack` contains `needle` as a substring.
fn str_contains(haystack : String, needle : String) -> Bool {
  haystack.contains(needle)
}

///|
/// Classifies an arbitrary sample/instrument asset name into a FallbackClass.
pub fn classify_asset(name : String) -> FallbackClass {
  let s = name.to_lower()
  if str_contains(s, "kick") ||
    str_contains(s, "bd") ||
    str_contains(s, "bassdrum") ||
    str_contains(s, "bass_drum") ||
    str_contains(s, "bass-drum") ||
    str_contains(s, "808") {
    return DrumKick
  }
  if str_contains(s, "snare") ||
    str_contains(s, "sd") ||
    str_contains(s, "-sn-") ||
    str_contains(s, "_sn_") ||
    str_contains(s, "/sn") ||
    str_contains(s, "clap") ||
    str_contains(s, "cp") ||
    str_contains(s, "rim") ||
    str_contains(s, "snap") {
    return DrumSnare
  }
  if str_contains(s, "hat") ||
    str_contains(s, "hh") ||
    str_contains(s, "oh") ||
    str_contains(s, "cymbal") ||
    str_contains(s, "crash") ||
    str_contains(s, "ride") ||
    str_contains(s, "shaker") ||
    str_contains(s, "cb") ||
    str_contains(s, "cr") ||
    str_contains(s, "rd") {
    return DrumHat
  }
  if str_contains(s, "bell") ||
    str_contains(s, "vibe") ||
    str_contains(s, "marimba") ||
    str_contains(s, "kalimba") ||
    str_contains(s, "gong") ||
    str_contains(s, "glock") ||
    str_contains(s, "timpani") ||
    str_contains(s, "celesta") ||
    str_contains(s, "glass") {
    return Bell
  }
  if str_contains(s, "bass") || str_contains(s, "sub") || str_contains(s, "303") {
    return Bass
  }
  if str_contains(s, "pad") ||
    str_contains(s, "string") ||
    str_contains(s, "choir") ||
    str_contains(s, "vox") ||
    str_contains(s, "brass") ||
    str_contains(s, "warm") ||
    str_contains(s, "organ") ||
    str_contains(s, "lead") {
    return Pad
  }
  if str_contains(s, "pluck") ||
    str_contains(s, "guitar") ||
    str_contains(s, "harp") ||
    str_contains(s, "koto") ||
    str_contains(s, "banjo") ||
    str_contains(s, "sitar") ||
    str_contains(s, "pizz") {
    return Plucked
  }
  Piano
}

///|
/// Renders a deterministic, non-silent, class-matched zero-dependency procedural sample.
pub fn render_fallback_sample(
  cls : FallbackClass,
  freq_hz : Double,
  dur_sec : Double,
  sr : Int,
) -> AudioSample {
  let rate = if sr < 8000 { 44100 } else { sr }
  let dur = if dur_sec < 0.02 { 0.02 } else if dur_sec > 10.0 { 10.0 } else { dur_sec }
  let f0 = clamp_double(freq_hz, 20.0, rate.to_double() * 0.42)
  let frames = (dur * rate.to_double()).to_int()
  let n = if frames < 16 { 16 } else { frames }
  let left = FixedArray::make(n, 0.0)
  let right = FixedArray::make(n, 0.0)
  let sr_f = rate.to_double()
  let rng = Ref::{ val: 0x243F6A8885A308D3UL }
  match cls {
    DrumKick => {
      // Exponential pitch-swept sine + transient click (TR-808 style).
      let base_f = clamp_double(f0, 38.0, 95.0)
      let mut phase = 0.0
      for i in 0..<n {
        let t = i.to_double() / sr_f
        let f = base_f * (1.0 + 3.2 * @math.exp(-t / 0.028))
        phase = phase + TWO_PI * f / sr_f
        let body = @math.sin(phase) * @math.exp(-t / 0.16)
        let click = @math.sin(TWO_PI * 1600.0 * t) * @math.exp(-t / 0.003) * 0.35
        let env_in = if t < 0.001 { t / 0.001 } else { 1.0 }
        let v = clamp_double((body + click) * env_in * 0.78, -0.95, 0.95)
        left[i] = v
        right[i] = v
      }
    }
    DrumSnare => {
      // Dual-mode shell body + high-passed deterministic noise burst.
      let mut hp_prev_x = 0.0
      let mut hp_prev_y = 0.0
      let mut p1 = 0.0
      let mut p2 = 0.0
      for i in 0..<n {
        let t = i.to_double() / sr_f
        p1 = p1 + TWO_PI * 185.0 / sr_f
        p2 = p2 + TWO_PI * 330.0 / sr_f
        let tone = (@math.sin(p1) * 0.65 + @math.sin(p2) * 0.35) *
          @math.exp(-t / 0.065)
        let nx = next_noise(rng)
        let hp = 0.88 * (hp_prev_y + nx - hp_prev_x)
        hp_prev_x = nx
        hp_prev_y = hp
        let wires = hp * @math.exp(-t / 0.11) * 0.65
        let v = clamp_double((tone * 0.55 + wires) * 0.8, -0.95, 0.95)
        left[i] = v
        right[i] = clamp_double((tone * 0.55 - wires * 0.95) * 0.8, -0.95, 0.95)
      }
    }
    DrumHat => {
      // TR-808 6-oscillator inharmonic metallic square cluster + HPF noise.
      let freqs : FixedArray[Double] = [
        205.3, 304.4, 369.6, 522.7, 540.0, 800.0,
      ]
      let phases = FixedArray::make(6, 0.0)
      let mut hp_x = 0.0
      let mut hp_y = 0.0
      for i in 0..<n {
        let t = i.to_double() / sr_f
        let mut metal = 0.0
        for k in 0..<6 {
          phases[k] = phases[k] + freqs[k] / sr_f
          if phases[k] >= 1.0 {
            phases[k] = phases[k] - 1.0
          }
          metal = metal + (if phases[k] < 0.5 { 1.0 } else { -1.0 })
        }
        let raw = metal / 6.0 * 0.55 + next_noise(rng) * 0.45
        let hp = 0.92 * (hp_y + raw - hp_x)
        hp_x = raw
        hp_y = hp
        let env = @math.exp(-t / 0.045)
        let v = clamp_double(hp * env * 0.72, -0.95, 0.95)
        left[i] = v
        right[i] = v
      }
    }
    Piano => {
      // 2-operator FM electric/acoustic piano with hammer decay & gentle stereo spread.
      let mut c_l = 0.0
      let mut c_r = 0.0
      let mut m_p = 0.0
      let detune = 1.0008
      for i in 0..<n {
        let t = i.to_double() / sr_f
        let env = (1.0 - @math.exp(-t / 0.004)) * @math.exp(-t / 0.65)
        let mod_idx = 1.8 * @math.exp(-t / 0.22) + 0.15
        m_p = m_p + TWO_PI * (f0 * 2.0) / sr_f
        c_l = c_l + TWO_PI * f0 / sr_f
        c_r = c_r + TWO_PI * (f0 * detune) / sr_f
        let m = @math.sin(m_p) * mod_idx
        left[i] = clamp_double(@math.sin(c_l + m) * env * 0.55, -0.95, 0.95)
        right[i] = clamp_double(@math.sin(c_r + m) * env * 0.55, -0.95, 0.95)
      }
    }
    Bass => {
      // Sub-sine + lowpass-filtered sawtooth with filter envelope sweep.
      let mut saw_p = 0.0
      let mut sub_p = 0.0
      let mut lp = 0.0
      for i in 0..<n {
        let t = i.to_double() / sr_f
        saw_p = saw_p + f0 / sr_f
        if saw_p >= 1.0 {
          saw_p = saw_p - 1.0
        }
        sub_p = sub_p + TWO_PI * f0 / sr_f
        let saw = 2.0 * saw_p - 1.0
        let cut_hz = f0 * (1.5 + 5.0 * @math.exp(-t / 0.12))
        let alpha = clamp_double(TWO_PI * cut_hz / sr_f, 0.002, 0.45)
        lp = lp + alpha * (saw - lp)
        let env = (1.0 - @math.exp(-t / 0.005)) * @math.exp(-t / 0.42)
        let v = clamp_double((lp * 0.65 + @math.sin(sub_p) * 0.55) * env * 0.65, -0.95, 0.95)
        left[i] = v
        right[i] = v
      }
    }
    Pad => {
      // 3-voice detuned stereo supersaw with warm one-pole lowpass & smooth envelope.
      let ratios : FixedArray[Double] = [0.996, 1.0, 1.004]
      let phases = FixedArray::make(3, 0.0)
      let mut lp_l = 0.0
      let mut lp_r = 0.0
      let alpha = clamp_double(TWO_PI * 1600.0 / sr_f, 0.005, 0.35)
      let rel_start = dur * 0.75
      for i in 0..<n {
        let t = i.to_double() / sr_f
        for k in 0..<3 {
          phases[k] = phases[k] + f0 * ratios[k] / sr_f
          if phases[k] >= 1.0 {
            phases[k] = phases[k] - 1.0
          }
        }
        let s0 = 2.0 * phases[0] - 1.0
        let s1 = 2.0 * phases[1] - 1.0
        let s2 = 2.0 * phases[2] - 1.0
        let raw_l = (s0 * 0.45 + s1 * 0.35 + s2 * 0.2)
        let raw_r = (s0 * 0.2 + s1 * 0.35 + s2 * 0.45)
        lp_l = lp_l + alpha * (raw_l - lp_l)
        lp_r = lp_r + alpha * (raw_r - lp_r)
        let atk = clamp_double(t / 0.08, 0.0, 1.0)
        let rel = if t > rel_start {
          clamp_double((dur - t) / (dur - rel_start + 1.0e-6), 0.0, 1.0)
        } else {
          1.0
        }
        let env = atk * rel
        left[i] = clamp_double(lp_l * env * 0.62, -0.95, 0.95)
        right[i] = clamp_double(lp_r * env * 0.62, -0.95, 0.95)
      }
    }
    Bell => {
      // Inharmonic modal resonator bank (tubular bell / vibraphone partials).
      let ratios : FixedArray[Double] = [1.0, 2.0, 2.756, 5.404, 8.933]
      let amps : FixedArray[Double] = [0.45, 0.28, 0.16, 0.08, 0.04]
      let decays : FixedArray[Double] = [1.2, 0.75, 0.5, 0.28, 0.15]
      for i in 0..<n {
        let t = i.to_double() / sr_f
        let atk = 1.0 - @math.exp(-t / 0.002)
        let mut sum_l = 0.0
        let mut sum_r = 0.0
        for k in 0..<5 {
          let fk = f0 * ratios[k]
          if fk < sr_f * 0.45 {
            let e = amps[k] * @math.exp(-t / decays[k])
            sum_l = sum_l + @math.sin(TWO_PI * fk * t) * e
            sum_r = sum_r + @math.sin(TWO_PI * (fk * 1.001) * t) * e
          }
        }
        left[i] = clamp_double(sum_l * atk * 0.72, -0.95, 0.95)
        right[i] = clamp_double(sum_r * atk * 0.72, -0.95, 0.95)
      }
    }
    Plucked => {
      // Extended Karplus-Strong (Jaffe & Smith 1983): pick-position comb + passive
      // loop damping (|H_d| <= 1) + first-order Thiran fractional-delay allpass tuning.
      let period = sr_f / f0
      let delay_int = (period - 0.5).floor().to_int()
      let d_len = if delay_int < 2 { 2 } else { delay_int }
      let frac = clamp_double(period - d_len.to_double() - 0.5, 0.05, 1.15)
      let eta = clamp_double((1.0 - frac) / (1.0 + frac), -0.09, 0.66)
      let buf = FixedArray::make(d_len, 0.0)
      // Fill delay line with pick-position comb-filtered zero-mean noise burst.
      let pick_offset = if d_len / 5 > 0 { d_len / 5 } else { 1 }
      let exc = FixedArray::make(d_len, 0.0)
      let mut mean = 0.0
      for i in 0..<d_len {
        exc[i] = next_noise(rng)
        mean = mean + exc[i]
      }
      mean = mean / d_len.to_double()
      for i in 0..<d_len {
        let a = exc[i] - mean
        let b = if i >= pick_offset { exc[i - pick_offset] - mean } else { 0.0 }
        buf[i] = (a - 0.55 * b) * 0.65
      }
      let mut idx = 0
      let mut prev_lp = 0.0
      let mut ap_x1 = 0.0
      let mut ap_y1 = 0.0
      for i in 0..<n {
        let cur = buf[idx]
        // Passive 2-point averaging filter (|H_d(e^jw)| <= 0.996 < 1.0 => strictly stable).
        let damped = 0.498 * (cur + prev_lp)
        prev_lp = cur
        // First-order Thiran tuning allpass: y[n] = eta * x[n] + x[n-1] - eta * y[n-1].
        let tuned = eta * damped + ap_x1 - eta * ap_y1
        ap_x1 = damped
        ap_y1 = tuned
        buf[idx] = tuned
        idx = idx + 1
        if idx >= d_len {
          idx = 0
        }
        let v = clamp_double(cur, -0.95, 0.95)
        left[i] = v
        right[i] = clamp_double(tuned, -0.95, 0.95)
      }
    }
  }
  AudioSample::stereo(rate, left, right)
}
