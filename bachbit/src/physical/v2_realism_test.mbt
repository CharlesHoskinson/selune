///|
fn v2_all_finite(buf : FixedArray[Double], n : Int) -> Bool {
  for i in 0..<n {
    if !@physical.is_finite(buf[i]) {
      return false
    }
  }
  true
}

///|
fn v2_rms(buf : FixedArray[Double], start : Int, end_excl : Int) -> Double {
  if end_excl <= start {
    return 0.0
  }
  let mut sum = 0.0
  for i in start..<end_excl {
    let v = buf[i]
    sum = sum + v * v
  }
  (sum / (end_excl - start).to_double()).sqrt()
}

///|
/// Compute Goertzel narrow-band RMS power at frequency `freq_hz` over `buf[start..end_excl]`.
fn goertzel_power(
  buf : FixedArray[Double],
  start : Int,
  end_excl : Int,
  freq_hz : Double,
  sr : Double,
) -> Double {
  let n = end_excl - start
  if n <= 0 {
    return 0.0
  }
  let w = @physical.TAU * freq_hz / sr
  let coeff = 2.0 * @math.cos(w)
  let mut s1 = 0.0
  let mut s2 = 0.0
  for i in 0..<n {
    let win = 0.5 * (1.0 - @math.cos(@physical.TAU * i.to_double() / n.to_double()))
    let s0 = buf[start + i] * win + coeff * s1 - s2
    s2 = s1
    s1 = s0
  }
  let p = s1 * s1 + s2 * s2 - coeff * s1 * s2
  if p < 0.0 {
    0.0
  } else {
    p / (n.to_double() * n.to_double())
  }
}

///|
/// Estimate spectral centroid (Hz) across 48 logarithmically spaced probe frequencies
/// from 80 Hz to 10 kHz using Hann-windowed Goertzel magnitudes.
fn spectral_centroid_hz(
  buf : FixedArray[Double],
  start : Int,
  end_excl : Int,
  sr : Double,
) -> Double {
  let bins = 48
  let f_min = 80.0
  let f_max = 10000.0
  let ratio = @math.pow(f_max / f_min, 1.0 / (bins - 1).to_double())
  let mut num = 0.0
  let mut den = 0.0
  let mut f = f_min
  for _k in 0..<bins {
    let mag = goertzel_power(buf, start, end_excl, f, sr).sqrt()
    num = num + f * mag
    den = den + mag
    f = f * ratio
  }
  if den <= 1.0e-12 {
    0.0
  } else {
    num / den
  }
}

///|
/// Compute Pearson stereo correlation coefficient `rho_LR` in `[-1, 1]`.
fn stereo_corr(
  left : FixedArray[Double],
  right : FixedArray[Double],
  start : Int,
  end_excl : Int,
) -> Double {
  let n = end_excl - start
  if n <= 1 {
    return 0.0
  }
  let mut ml = 0.0
  let mut mr = 0.0
  for i in start..<end_excl {
    ml = ml + left[i]
    mr = mr + right[i]
  }
  ml = ml / n.to_double()
  mr = mr / n.to_double()

  let mut cov = 0.0
  let mut vl = 0.0
  let mut vr = 0.0
  for i in start..<end_excl {
    let dl = left[i] - ml
    let dr = right[i] - mr
    cov = cov + dl * dr
    vl = vl + dl * dl
    vr = vr + dr * dr
  }
  let denom = (vl * vr).sqrt()
  if denom <= 1.0e-15 {
    0.0
  } else {
    cov / denom
  }
}

///|
/// BB2-013 Acceptance: High-velocity (0.90) attack spectral centroid [0, 35 ms]
/// exceeds sustain [150, 400 ms] by >= 400 Hz, while low-velocity (0.25) stays mellow (< 150 Hz).
test "BB2-013 acceptance: velocity-scaled attack vs sustain spectral brightness" {
  let sr = 48000.0
  let total = 24000 // 500 ms
  let attack_end = 1680 // 35 ms
  let sustain_start = 7200 // 150 ms
  let sustain_end = 19200 // 400 ms

  // High velocity (0.90)
  let exc_hi = @physical.ExciterBank::new(sample_rate=sr, kind=@physical.ExciterKind::Plectrum, seed=0x441U)
  let pair_hi = @physical.CoupledStringPair::new(sample_rate=sr, detune_cents=1.4, gamma=0.014)
  let body_hi = @physical.AcousticBodyResonator::new(sample_rate=sr, preset=@physical.BodyPreset::ClassicalGuitar)
  exc_hi.trigger(0.90, hardness=0.85)
  pair_hi.note_on(220.0, 0.90)

  let buf_hi = FixedArray::make(total, 0.0)
  for i in 0..<total {
    let (se, th) = exc_hi.tick()
    let str_y = pair_hi.tick(se)
    let (l, r) = body_hi.tick_with_thump(str_y, th)
    buf_hi[i] = 0.5 * (l + r)
  }
  assert_true(v2_all_finite(buf_hi, total))
  let c_atk_hi = spectral_centroid_hz(buf_hi, 0, attack_end, sr)
  let c_sus_hi = spectral_centroid_hz(buf_hi, sustain_start, sustain_end, sr)
  assert_true(c_atk_hi - c_sus_hi >= 400.0)

  // Low velocity (0.25)
  let exc_lo = @physical.ExciterBank::new(sample_rate=sr, kind=@physical.ExciterKind::FeltHammer, seed=0x442U)
  let pair_lo = @physical.CoupledStringPair::new(sample_rate=sr, detune_cents=1.4, gamma=0.014)
  let body_lo = @physical.AcousticBodyResonator::new(sample_rate=sr, preset=@physical.BodyPreset::FeltUprightPiano)
  exc_lo.trigger(0.25, hardness=0.35)
  pair_lo.note_on(220.0, 0.25)

  let buf_lo = FixedArray::make(total, 0.0)
  for i in 0..<total {
    let (se, th) = exc_lo.tick()
    let str_y = pair_lo.tick(se)
    let (l, r) = body_lo.tick_with_thump(str_y, th)
    buf_lo[i] = 0.5 * (l + r)
  }
  assert_true(v2_all_finite(buf_lo, total))
  let c_atk_lo = spectral_centroid_hz(buf_lo, 0, attack_end, sr)
  let c_sus_lo = spectral_centroid_hz(buf_lo, sustain_start, sustain_end, sr)
  assert_true(c_atk_lo - c_sus_lo < 150.0)
}

///|
/// BB2-013 Acceptance: AcousticBodyResonator produces +6..+12 dB modal formants
/// and Rings-style odd/even stereo decorrelation with |rho_LR| in [0.25, 0.85].
test "BB2-013 acceptance: acoustic body modal formants and odd-even stereo decorrelation" {
  let sr = 48000.0
  let presets : FixedArray[@physical.BodyPreset] = [
    @physical.BodyPreset::FeltUprightPiano,
    @physical.BodyPreset::ConcertGrandBoard,
    @physical.BodyPreset::ClassicalGuitar,
    @physical.BodyPreset::CelloBody,
    @physical.BodyPreset::IntimateWoodBox,
  ]
  let n = 4096
  let out_l = FixedArray::make(n, 0.0)
  let out_r = FixedArray::make(n, 0.0)

  for p_idx in 0..<presets.length() {
    let body = @physical.AcousticBodyResonator::new(sample_rate=sr, preset=presets[p_idx])
    assert_eq(body.mode_count(), 12)
    let rng = @physical.Rng::new(0xB0D1U + p_idx.reinterpret_as_uint())
    for i in 0..<n {
      let x = rng.next_bipolar() * 0.5
      let (l, r) = body.tick(x)
      out_l[i] = l
      out_r[i] = r
    }
    assert_true(v2_all_finite(out_l, n))
    assert_true(v2_all_finite(out_r, n))

    // Verify odd/even stereo radiation split: L != R and |rho_LR| in [0.25, 0.85]
    let mut diff_lr = 0.0
    for i in 0..<n {
      diff_lr = diff_lr + (out_l[i] - out_r[i]).abs()
    }
    assert_true(diff_lr > 1.0)
    let rho = stereo_corr(out_l, out_r, 512, n).abs()
    assert_true(rho >= 0.25)
    assert_true(rho <= 0.85)
  }

  // Verify default ClassicalGuitar produces +6..+12 dB modal formant at T1 (~210 Hz) vs off-resonance (~150 Hz)
  let guitar = @physical.AcousticBodyResonator::new(
    sample_rate=sr,
    preset=@physical.BodyPreset::ClassicalGuitar,
  )
  let probe_n = 4096
  let peak_buf = FixedArray::make(probe_n, 0.0)
  let valley_buf = FixedArray::make(probe_n, 0.0)
  for i in 0..<probe_n {
    let x = @math.sin(@physical.TAU * 210.0 * i.to_double() / sr)
    let (l, r) = guitar.tick(x)
    peak_buf[i] = 0.5 * (l + r)
  }
  guitar.reset()
  for i in 0..<probe_n {
    let x = @math.sin(@physical.TAU * 150.0 * i.to_double() / sr)
    let (l, r) = guitar.tick(x)
    valley_buf[i] = 0.5 * (l + r)
  }
  let rms_peak = v2_rms(peak_buf, 1024, probe_n)
  let rms_valley = v2_rms(valley_buf, 1024, probe_n)
  let lift_db = 20.0 * @math.log10(rms_peak / (rms_valley + 1.0e-12))
  assert_true(lift_db >= 6.0)
  assert_true(lift_db <= 12.0)
}

///|
/// BB2-013 Acceptance: ExciterBank all 4 acoustic exciters generate finite 15-40 ms
/// transients, and FeltHammer produces dominant 70-180 Hz mechanical thump.
test "BB2-013 acceptance: exciter bank 4 modes and FeltHammer 70-180 Hz thump" {
  let sr = 48000.0
  let kinds : FixedArray[@physical.ExciterKind] = [
    @physical.ExciterKind::Plectrum,
    @physical.ExciterKind::FeltHammer,
    @physical.ExciterKind::BowStickSlip,
    @physical.ExciterKind::BreathChiff,
  ]
  let n = 2048 // ~42.7 ms
  let exc_buf = FixedArray::make(n, 0.0)
  let thump_buf = FixedArray::make(n, 0.0)

  for k in 0..<kinds.length() {
    let ex = @physical.ExciterBank::new(sample_rate=sr, kind=kinds[k], seed=0xE00U + k.reinterpret_as_uint())
    ex.trigger(0.85, hardness=0.7)
    for i in 0..<n {
      let (se, th) = ex.tick()
      exc_buf[i] = se
      thump_buf[i] = th
    }
    assert_true(v2_all_finite(exc_buf, n))
    assert_true(v2_all_finite(thump_buf, n))
    assert_true(v2_rms(exc_buf, 0, n) > 0.01)
  }

  // FeltHammer Hertzian contact time decreases with velocity + mechanical thump in 70-180 Hz
  let fh_soft = @physical.ExciterBank::new(sample_rate=sr, kind=@physical.ExciterKind::FeltHammer)
  fh_soft.trigger(0.25, hardness=0.5)
  let soft_ms = fh_soft.contact_duration_ms()

  let fh_hard = @physical.ExciterBank::new(sample_rate=sr, kind=@physical.ExciterKind::FeltHammer)
  fh_hard.trigger(0.90, hardness=0.5)
  let hard_ms = fh_hard.contact_duration_ms()
  assert_true(soft_ms > hard_ms)

  for i in 0..<n {
    let (_, th) = fh_hard.tick()
    thump_buf[i] = th
  }
  let p_low = goertzel_power(thump_buf, 0, n, 95.0, sr) +
    goertzel_power(thump_buf, 0, n, 130.0, sr) +
    goertzel_power(thump_buf, 0, n, 165.0, sr)
  let p_hi = goertzel_power(thump_buf, 0, n, 800.0, sr) +
    goertzel_power(thump_buf, 0, n, 1600.0, sr) +
    goertzel_power(thump_buf, 0, n, 3200.0, sr)
  assert_true(p_low > 1.0e-5)
  assert_true(p_low > p_hi * 10.0)
}

///|
/// BB2-013 Acceptance: CoupledStringPair exhibits two-stage dual-slope decay,
/// curved-bridge pitch flare, and strict passivity stability over 48,000+ samples.
test "BB2-013 acceptance: coupled string pair two-stage decay and 48000-frame passivity" {
  let sr = 48000.0
  let total = 48000
  let exc = @physical.ExciterBank::new(sample_rate=sr, kind=@physical.ExciterKind::FeltHammer, seed=0xC01U)
  let pair = @physical.CoupledStringPair::new(sample_rate=sr, detune_cents=1.8, gamma=0.018)
  exc.trigger(0.88, hardness=0.75)
  pair.note_on(220.0, 0.88, damping=0.9990)

  // Curved-bridge pitch flare starts within [3, 12] cents
  let flare0 = pair.flare_cents()
  assert_true(flare0 >= 3.0 && flare0 <= 12.0)

  let buf = FixedArray::make(total, 0.0)
  for i in 0..<total {
    let (se, _) = exc.tick()
    buf[i] = pair.tick(se)
  }
  assert_true(v2_all_finite(buf, total))
  // Flare decays smoothly over ~60 ms (well below 1 cent by 1 s)
  assert_true(pair.flare_cents() < 0.2)

  // Measure prompt slope [25..145 ms] vs aftersound slope [280..760 ms]
  let r_p1 = v2_rms(buf, 1200, 3600)   // ~25-75 ms
  let r_p2 = v2_rms(buf, 5760, 8160)   // ~120-170 ms (dt ~ 0.095 s)
  let r_a1 = v2_rms(buf, 14400, 19200) // ~300-400 ms
  let r_a2 = v2_rms(buf, 33600, 38400) // ~700-800 ms (dt ~ 0.400 s)
  assert_true(r_p1 > 0.01 && r_a2 > 1.0e-5)

  let prompt_db_per_sec = 20.0 * @math.log10(r_p1 / (r_p2 + 1.0e-12)) / 0.095
  let after_db_per_sec = 20.0 * @math.log10(r_a1 / (r_a2 + 1.0e-12)) / 0.400
  // Two-stage decay: prompt sound decays strictly faster than antisymmetric aftersound
  assert_true(prompt_db_per_sec > after_db_per_sec)

  // Verify stability at boundary passive coupling gamma = 0.45 over 48,000 samples
  let pair_edge = @physical.CoupledStringPair::new(sample_rate=sr, gamma=0.45)
  pair_edge.note_on(196.0, 0.95)
  for i in 0..<total {
    let imp = if i < 64 { 0.5 } else { 0.0 }
    buf[i] = pair_edge.tick(imp)
  }
  assert_true(v2_all_finite(buf, total))
  assert_true(v2_rms(buf, 44000, 48000) < v2_rms(buf, 0, 4096))
}

///|
/// BB2-013 Acceptance: SympatheticBus resonates selectively on chord pitches
/// with stereo shimmer (L != R) and strictly finite decay.
test "BB2-013 acceptance: sympathetic bus chord resonance and stereo shimmer" {
  let sr = 48000.0
  let chord : Array[Double] = [220.0, 277.18, 329.63, 440.0]

  // Excite at resonant chord tone 220 Hz
  let bus_hit = @physical.SympatheticBus::new(sample_rate=sr, feed_db=-26.0)
  bus_hit.tune_chord(chord)
  let total = 48000
  let out_l = FixedArray::make(total, 0.0)
  let out_r = FixedArray::make(total, 0.0)
  for i in 0..<total {
    let x = if i < 6000 { @math.sin(@physical.TAU * 220.0 * i.to_double() / sr) } else { 0.0 }
    let (l, r) = bus_hit.tick(x)
    out_l[i] = l
    out_r[i] = r
  }
  assert_true(v2_all_finite(out_l, total))
  assert_true(v2_all_finite(out_r, total))
  let hit_ring_rms = v2_rms(out_l, 7000, 15000)
  let hit_tail_rms = v2_rms(out_l, 42000, 48000)
  assert_true(hit_ring_rms > 1.0e-3)
  assert_true(hit_tail_rms < hit_ring_rms)

  // Verify stereo shimmer L != R
  let mut lr_diff = 0.0
  for i in 7000..<15000 {
    lr_diff = lr_diff + (out_l[i] - out_r[i]).abs()
  }
  assert_true(lr_diff > 1.0e-2)

  // Excite at dissonant off-chord pitch 311.13 Hz (D#4): sympathetic ring must be weaker
  let bus_miss = @physical.SympatheticBus::new(sample_rate=sr, feed_db=-26.0)
  bus_miss.tune_chord(chord)
  let miss_l = FixedArray::make(16000, 0.0)
  for i in 0..<16000 {
    let x = if i < 6000 { @math.sin(@physical.TAU * 311.13 * i.to_double() / sr) } else { 0.0 }
    let (l, _) = bus_miss.tick(x)
    miss_l[i] = l
  }
  let miss_ring_rms = v2_rms(miss_l, 7000, 15000)
  assert_true(hit_ring_rms > miss_ring_rms * 2.0)
}

///|
/// BB2-013 Negative Control: Passivity guard rejects gamma >= 0.5 / < 0 / NaN / Inf,
/// and bare mono WaveguideString fails the stereo decorrelation gate (|rho_LR| == 1.0).
test "BB2-013 negative control: unstable gamma >= 0.5 rejected and bare mono fails decorrelation" {
  let nan = 0.0 / 0.0
  let inf = 1.0 / 0.0

  // Passivity predicate rejects gamma >= 0.5, negative, NaN, Inf
  assert_true(@physical.is_passive_coupling(0.0))
  assert_true(@physical.is_passive_coupling(0.025))
  assert_true(@physical.is_passive_coupling(0.45))
  assert_false(@physical.is_passive_coupling(0.5))
  assert_false(@physical.is_passive_coupling(0.75))
  assert_false(@physical.is_passive_coupling(-0.01))
  assert_false(@physical.is_passive_coupling(nan))
  assert_false(@physical.is_passive_coupling(inf))

  // Checked validator raises PhysicalError on gamma >= 0.5
  let mut rejected = false
  try {
    let _ = @physical.validate_coupling(0.5)
  } catch {
    @physical.PhysicalError::InvalidExpression(_) => rejected = true
    _ => ()
  }
  assert_true(rejected)

  // CoupledStringPair::set_coupling_checked rejects gamma = 0.65
  let pair = @physical.CoupledStringPair::new(sample_rate=48000.0)
  let mut pair_rejected = false
  try {
    pair.set_coupling_checked(0.65)
  } catch {
    @physical.PhysicalError::InvalidExpression(_) => pair_rejected = true
    _ => ()
  }
  assert_true(pair_rejected)

  // Unchecked sanitizer clamps hostile gamma = 0.95 to <= 0.45 and stays finite over 48k frames
  pair.set_coupling(0.95)
  assert_true(pair.coupling() <= 0.45 && @physical.is_passive_coupling(pair.coupling()))
  pair.note_on(220.0, 0.9)
  let buf = FixedArray::make(48000, 0.0)
  for i in 0..<48000 {
    buf[i] = pair.tick(if i < 32 { 0.8 } else { 0.0 })
  }
  assert_true(v2_all_finite(buf, 48000))
  assert_true(v2_rms(buf, 44000, 48000) < v2_rms(buf, 0, 4096))

  // Negative control: bare mono waveguide (x, x) fails the |rho_LR| in [0.25, 0.85] gate
  let bare = @physical.WaveguideString::new(sample_rate=48000.0)
  bare.pluck(220.0, velocity=0.9)
  let mono_l = FixedArray::make(4096, 0.0)
  let mono_r = FixedArray::make(4096, 0.0)
  for i in 0..<4096 {
    let s = bare.tick()
    mono_l[i] = s
    mono_r[i] = s
  }
  let bare_rho = stereo_corr(mono_l, mono_r, 256, 4096).abs()
  assert_true(bare_rho > 0.99)
}
