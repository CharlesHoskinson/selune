///|
/// Phase-invariant sinusoid amplitude gain `sqrt(2 * mean(y^2))` over steady state.
fn sine_gain_at(
  hz : Double,
  sr : Double,
  tick_fn : (Double) -> Double,
) -> Double {
  let two_pi = 2.0 * @math.PI
  let mut sum_sq = 0.0
  let mut count = 0
  for i in 0..<24000 {
    let x = @math.sin(two_pi * hz * i.to_double() / sr)
    let y = tick_fn(x)
    if i >= 12000 {
      sum_sq = sum_sq + y * y
      count = count + 1
    }
  }
  (2.0 * sum_sq / count.to_double()).sqrt()
}

///|
test "WM-011 acceptance: NaN and Inf input and cutoff immunity across all ZDF filters" {
  let nan = 0.0 / 0.0
  let pos_inf = 1.0 / 0.0
  let neg_inf = -1.0 / 0.0
  assert_true(nan.is_nan())
  assert_true(pos_inf.is_inf())
  assert_true(neg_inf.is_inf())

  let svf = @filter.ZdfSvf::new(sr=48000.0, cutoff_hz=1000.0, q=2.0)
  let ladder = @filter.MoogLadder::new(
    sr=48000.0,
    cutoff_hz=800.0,
    resonance=3.2,
    drive=1.5,
  )
  let k35 = @filter.SallenKey::new(
    sr=48000.0,
    cutoff_hz=1200.0,
    resonance=0.7,
    drive=1.0,
  )
  let formant = @filter.FormantBank::new(sr=48000.0, vowel=@filter.VowelPreset::A)
  let dc = @filter.DcBlocker::new(sr=48000.0, cutoff_hz=10.0)

  let bad_inputs : FixedArray[Double] = FixedArray::from_array([
    nan, pos_inf, neg_inf, 0.5, nan, -0.5, pos_inf, 0.0,
  ])
  let bad_cutoffs : FixedArray[Double] = FixedArray::from_array([
    nan, pos_inf, neg_inf, -50.0, 999999.0, 1000.0, nan, 2000.0,
  ])

  for i in 0..<bad_inputs.length() {
    let x = bad_inputs[i]
    let fc = bad_cutoffs[i]
    assert_true(@filter.is_finite(svf.tick_fm(x, cutoff_hz=fc)))
    assert_true(@filter.is_finite(ladder.tick_fm(x, cutoff_hz=fc)))
    assert_true(@filter.is_finite(k35.tick_fm(x, cutoff_hz=fc)))
    assert_true(@filter.is_finite(formant.tick(x)))
    assert_true(@filter.is_finite(dc.tick(x)))
  }

  // Propagate 32 zeros and confirm clean finite recovery with zero NaN poisoning
  for _ in 0..<32 {
    assert_true(@filter.is_finite(svf.tick(0.0)))
    assert_true(@filter.is_finite(ladder.tick(0.0)))
    assert_true(@filter.is_finite(k35.tick(0.0)))
    assert_true(@filter.is_finite(formant.tick(0.0)))
    assert_true(@filter.is_finite(dc.tick(0.0)))
  }

  // Flush after block and verify finite states
  svf.flush()
  ladder.flush()
  k35.flush()
  formant.flush()
  dc.flush()
  let (ic1, ic2) = svf.states()
  assert_true(@filter.is_finite(ic1) && @filter.is_finite(ic2))
  assert_true(@filter.is_finite(dc.state()))
}

///|
test "WM-011 acceptance: post-block subnormal flush zeroes states below 1e-18" {
  let svf = @filter.ZdfSvf::new(sr=48000.0, cutoff_hz=4000.0, q=0.7071)
  let ladder = @filter.MoogLadder::new(sr=48000.0, cutoff_hz=4000.0, resonance=0.0)
  let k35 = @filter.SallenKey::new(sr=48000.0, cutoff_hz=4000.0, resonance=0.0)
  let formant = @filter.FormantBank::new(sr=48000.0, vowel=@filter.VowelPreset::A)
  let dc = @filter.DcBlocker::new(sr=48000.0, cutoff_hz=50.0)

  // Excite with a tiny pulse then decay through a quiet block so states fall below 1e-18
  let buf_svf = FixedArray::make(2048, 0.0)
  let buf_lad = FixedArray::make(2048, 0.0)
  let buf_k35 = FixedArray::make(2048, 0.0)
  let buf_fmt = FixedArray::make(8192, 0.0)
  let buf_dc = FixedArray::make(8192, 0.0)
  buf_svf[0] = 1.0e-12
  buf_lad[0] = 1.0e-12
  buf_k35[0] = 1.0e-12
  buf_fmt[0] = 1.0e-16
  buf_dc[0] = 1.0e-14

  svf.process_block(buf_svf)
  ladder.process_block(buf_lad)
  k35.process_block(buf_k35)
  formant.process_block(buf_fmt)
  dc.process_block(buf_dc)

  let (ic1, ic2) = svf.states()
  assert_eq(ic1, 0.0)
  assert_eq(ic2, 0.0)

  let ls = ladder.states()
  for i in 0..<4 {
    assert_eq(ls[i], 0.0)
  }

  let (ks1, ks2, ks3) = k35.states()
  assert_eq(ks1, 0.0)
  assert_eq(ks2, 0.0)
  assert_eq(ks3, 0.0)

  let fs = formant.states()
  for i in 0..<5 {
    let (a, b) = fs[i]
    assert_true(a == 0.0 || a.abs() >= @filter.SUBNORMAL_FLOOR)
    assert_true(b == 0.0 || b.abs() >= @filter.SUBNORMAL_FLOOR)
  }

  assert_eq(dc.state(), 0.0)

  // Direct guard sanity on subnormal boundary
  assert_eq(@filter.flush_subnormal(5.0e-19), 0.0)
  assert_eq(@filter.flush_subnormal(-9.9e-19), 0.0)
  assert_eq(@filter.flush_subnormal(1.0e-300), 0.0)
  assert_eq(@filter.flush_subnormal(2.0e-18), 2.0e-18)
}

///|
test "WM-012 acceptance: ZDF DC blocker >= 80 dB DC rejection and <= 1.0 gain to Nyquist" {
  let sr = 48000.0
  let dc = @filter.DcBlocker::new(sr~, cutoff_hz=10.0)
  let mut tail_peak = 0.0
  for i in 0..<48000 {
    let y = dc.tick(1.0)
    assert_true(@filter.is_finite(y))
    if i >= 47000 {
      let ay = y.abs()
      if ay > tail_peak {
        tail_peak = ay
      }
    }
  }
  // -80 dB corresponds to 1e-4
  assert_true(tail_peak < 1.0e-4)

  // Verify magnitude gain <= 1.0 across passband up to near-Nyquist
  let freqs : FixedArray[Double] = FixedArray::from_array([
    100.0, 1000.0, 5000.0, 12000.0, 20000.0, 23900.0,
  ])
  for j in 0..<freqs.length() {
    let hz = freqs[j]
    let f = @filter.DcBlocker::new(sr~, cutoff_hz=10.0)
    let g = sine_gain_at(hz, sr, fn(x) { f.tick(x) })
    assert_true(g <= 1.0 + 1.0e-6)
    if hz >= 1000.0 {
      assert_true(g > 0.995)
    }
  }
}

///|
test "WM-025 acceptance: nonlinear 4-pole Moog ladder self-oscillates in [0.1, 2.0] at k=4.0" {
  let sr = 48000.0
  let test_freqs : FixedArray[Double] = FixedArray::from_array([440.0, 1000.0, 2500.0])
  for fi in 0..<test_freqs.length() {
    let fc = test_freqs[fi]
    let ladder = @filter.MoogLadder::new(
      sr~,
      cutoff_hz=fc,
      resonance=4.0,
      drive=0.0,
    )
    let mut tail_peak = 0.0
    let mut global_peak = 0.0
    for i in 0..<48000 {
      let x = if i == 0 { 1.0 } else { 0.0 }
      let y = ladder.tick(x)
      assert_true(@filter.is_finite(y))
      let ay = y.abs()
      if ay > global_peak {
        global_peak = ay
      }
      if i >= 40000 && ay > tail_peak {
        tail_peak = ay
      }
    }
    assert_true(tail_peak >= 0.1 && tail_peak <= 2.0)
    assert_true(global_peak <= 2.5)
  }
}

///|
test "ZdfSvf simultaneous LP/HP/BP/Notch/Peak/Bell responses and Kirchhoff conservation" {
  let sr = 48000.0
  let lp_lo = @filter.ZdfSvf::new(sr~, cutoff_hz=1000.0, q=0.70710678, mode=@filter.SvfMode::Lowpass)
  let lp_hi = @filter.ZdfSvf::new(sr~, cutoff_hz=1000.0, q=0.70710678, mode=@filter.SvfMode::Lowpass)
  assert_true(sine_gain_at(100.0, sr, fn(x) { lp_lo.tick(x) }) > 0.98)
  assert_true(sine_gain_at(10000.0, sr, fn(x) { lp_hi.tick(x) }) < 0.02)

  let hp_lo = @filter.ZdfSvf::new(sr~, cutoff_hz=1000.0, q=0.70710678, mode=@filter.SvfMode::Highpass)
  let hp_hi = @filter.ZdfSvf::new(sr~, cutoff_hz=1000.0, q=0.70710678, mode=@filter.SvfMode::Highpass)
  assert_true(sine_gain_at(100.0, sr, fn(x) { hp_lo.tick(x) }) < 0.02)
  assert_true(sine_gain_at(10000.0, sr, fn(x) { hp_hi.tick(x) }) > 0.98)

  let bp = @filter.ZdfSvf::new(sr~, cutoff_hz=1000.0, q=2.0, mode=@filter.SvfMode::Bandpass)
  assert_true((sine_gain_at(1000.0, sr, fn(x) { bp.tick(x) }) - 1.0).abs() < 0.01)

  let notch = @filter.ZdfSvf::new(sr~, cutoff_hz=1000.0, q=2.0, mode=@filter.SvfMode::Notch)
  assert_true(sine_gain_at(1000.0, sr, fn(x) { notch.tick(x) }) < 0.02)

  let peak_f = @filter.ZdfSvf::new(sr~, cutoff_hz=1000.0, q=1.0, mode=@filter.SvfMode::Peak)
  assert_true(sine_gain_at(100.0, sr, fn(x) { peak_f.tick(x) }) > 0.95)
  assert_true(sine_gain_at(10000.0, sr, fn(x) { peak_f.tick(x) }) > 0.95)

  let bell = @filter.ZdfSvf::new(
    sr~,
    cutoff_hz=1000.0,
    q=2.0,
    mode=@filter.SvfMode::Bell,
    bell_gain_db=6.0,
  )
  let bell_gain = sine_gain_at(1000.0, sr, fn(x) { bell.tick(x) })
  // +6 dB is approximately 1.9953
  assert_true((bell_gain - 1.9953).abs() < 0.05)

  // Kirchhoff conservation identity: x == high + band + low (band already includes k)
  let svf = @filter.ZdfSvf::new(sr~, cutoff_hz=1350.0, q=3.5)
  for i in 0..<256 {
    let x = @math.sin(i.to_double() * 0.27)
    let fr = svf.tick_all(x)
    assert_true((x - (fr.high + fr.band + fr.low)).abs() < 1.0e-12)
  }
}

///|
test "Audio-rate cutoff FM sweep stays finite and bounded across ZdfSvf, MoogLadder, and SallenKey" {
  let sr = 48000.0
  let svf = @filter.ZdfSvf::new(sr~, cutoff_hz=1000.0, q=1.5, mode=@filter.SvfMode::Lowpass)
  let ladder = @filter.MoogLadder::new(sr~, cutoff_hz=1000.0, resonance=2.5, drive=1.0)
  let k35 = @filter.SallenKey::new(sr~, cutoff_hz=1000.0, resonance=0.6, drive=1.0)

  let n = 4096
  let b_svf = FixedArray::make(n, 0.0)
  let b_lad = FixedArray::make(n, 0.0)
  let b_k35 = FixedArray::make(n, 0.0)
  let fm_hz = FixedArray::make(n, 1000.0)

  for i in 0..<n {
    let t = i.to_double() / sr
    // Unit-amplitude saw-like carrier plus impulse at i==0
    let sig = if i == 0 {
      1.0
    } else {
      0.5 * @math.sin(2.0 * @math.PI * 220.0 * t) +
      0.3 * @math.sin(2.0 * @math.PI * 660.0 * t)
    }
    // Extreme 880 Hz audio-rate cutoff FM spanning 120 Hz .. 14000 Hz
    let mod_fc = 7060.0 + 6940.0 * @math.sin(2.0 * @math.PI * 880.0 * t)
    b_svf[i] = sig
    b_lad[i] = sig
    b_k35[i] = sig
    fm_hz[i] = mod_fc
  }

  svf.process_block_fm(b_svf, fm_hz)
  ladder.process_block_fm(b_lad, fm_hz)
  k35.process_block_fm(b_k35, fm_hz)

  for i in 0..<n {
    assert_true(@filter.is_finite(b_svf[i]) && b_svf[i].abs() < 4.0)
    assert_true(@filter.is_finite(b_lad[i]) && b_lad[i].abs() < 4.0)
    assert_true(@filter.is_finite(b_k35[i]) && b_k35[i].abs() < 4.0)
  }
}

///|
test "SallenKey K35 lowpass, highpass, and resonant nonlinear drive" {
  let sr = 48000.0
  let lp_lo = @filter.SallenKey::new(sr~, cutoff_hz=1000.0, resonance=0.1, drive=0.0, mode=@filter.SallenKeyMode::Lowpass)
  let lp_hi = @filter.SallenKey::new(sr~, cutoff_hz=1000.0, resonance=0.1, drive=0.0, mode=@filter.SallenKeyMode::Lowpass)
  assert_true(sine_gain_at(100.0, sr, fn(x) { lp_lo.tick(x) }) > 0.9)
  assert_true(sine_gain_at(10000.0, sr, fn(x) { lp_hi.tick(x) }) < 0.05)

  let hp_lo = @filter.SallenKey::new(sr~, cutoff_hz=1000.0, resonance=0.1, drive=0.0, mode=@filter.SallenKeyMode::Highpass)
  let hp_hi = @filter.SallenKey::new(sr~, cutoff_hz=1000.0, resonance=0.1, drive=0.0, mode=@filter.SallenKeyMode::Highpass)
  assert_true(sine_gain_at(100.0, sr, fn(x) { hp_lo.tick(x) }) < 0.05)
  assert_true(sine_gain_at(10000.0, sr, fn(x) { hp_hi.tick(x) }) > 0.9)

  // High resonance + drive stays finite and bounded
  let hot = @filter.SallenKey::new(sr~, cutoff_hz=1200.0, resonance=0.95, drive=3.0)
  for i in 0..<4096 {
    let x = @math.sin(2.0 * @math.PI * 1200.0 * i.to_double() / sr)
    let y = hot.tick(x)
    assert_true(@filter.is_finite(y) && y.abs() < 3.0)
  }
}

///|
test "FormantBank vowel separation and click-free smooth morph (< 6 dB transient)" {
  let sr = 48000.0
  // Vowel A (F1=650 Hz) vs Vowel I (F1=290 Hz): spectral peak discrimination
  let va_650 = @filter.FormantBank::new(sr~, vowel=@filter.VowelPreset::A)
  let vi_650 = @filter.FormantBank::new(sr~, vowel=@filter.VowelPreset::I)
  let gain_a_at_650 = sine_gain_at(650.0, sr, fn(x) { va_650.tick(x) })
  let gain_i_at_650 = sine_gain_at(650.0, sr, fn(x) { vi_650.tick(x) })
  assert_true(gain_a_at_650 > gain_i_at_650 * 3.0)

  // Measure steady-state peak on rich harmonic buzz for vowels A and I
  let steady_i = @filter.FormantBank::new(sr~, vowel=@filter.VowelPreset::I, shift=1.3)
  let mut steady_peak = 0.0
  for i in 0..<16000 {
    let t = i.to_double() / sr
    let buzz = 0.35 * @math.sin(2.0 * @math.PI * 130.0 * t) +
      0.25 * @math.sin(2.0 * @math.PI * 390.0 * t) +
      0.20 * @math.sin(2.0 * @math.PI * 650.0 * t) +
      0.15 * @math.sin(2.0 * @math.PI * 1820.0 * t)
    let y = steady_i.tick(buzz)
    if i >= 8000 && y.abs() > steady_peak {
      steady_peak = y.abs()
    }
  }
  assert_true(steady_peak > 0.05)

  // Now start on vowel A, abruptly switch mid-stream to vowel I + formant shift 1.3
  let morph = @filter.FormantBank::new(sr~, vowel=@filter.VowelPreset::A, smooth_ms=10.0)
  let mut morph_peak = 0.0
  for i in 0..<16000 {
    if i == 4000 {
      morph.set_morph(a=@filter.VowelPreset::A, b=@filter.VowelPreset::I, mix=1.0, shift=1.3)
    }
    let t = i.to_double() / sr
    let buzz = 0.35 * @math.sin(2.0 * @math.PI * 130.0 * t) +
      0.25 * @math.sin(2.0 * @math.PI * 390.0 * t) +
      0.20 * @math.sin(2.0 * @math.PI * 650.0 * t) +
      0.15 * @math.sin(2.0 * @math.PI * 1820.0 * t)
    let y = morph.tick(buzz)
    assert_true(@filter.is_finite(y))
    if i >= 4000 && i < 8000 && y.abs() > morph_peak {
      morph_peak = y.abs()
    }
  }
  // Transient peak during morph must not exceed +6 dB (2.0x) above steady-state target peak
  assert_true(morph_peak <= steady_peak * 2.0)
}

///|
test "ZdfSvf Allpass, LowShelf, HighShelf, Morph, and OTA drive saturation" {
  let sr = 48000.0
  // Allpass preserves unity magnitude at both low and high frequencies
  let ap_lo = @filter.ZdfSvf::new(sr~, cutoff_hz=1000.0, q=0.7071, mode=@filter.SvfMode::Allpass)
  let ap_hi = @filter.ZdfSvf::new(sr~, cutoff_hz=1000.0, q=0.7071, mode=@filter.SvfMode::Allpass)
  assert_true((sine_gain_at(200.0, sr, fn(x) { ap_lo.tick(x) }) - 1.0).abs() < 0.02)
  assert_true((sine_gain_at(6000.0, sr, fn(x) { ap_hi.tick(x) }) - 1.0).abs() < 0.02)

  // LowShelf +6 dB boosts 100 Hz (~2.0) and leaves 10 kHz near unity (~1.0)
  let ls_lo = @filter.ZdfSvf::new(sr~, cutoff_hz=1000.0, q=0.7071, mode=@filter.SvfMode::LowShelf, bell_gain_db=6.0)
  let ls_hi = @filter.ZdfSvf::new(sr~, cutoff_hz=1000.0, q=0.7071, mode=@filter.SvfMode::LowShelf, bell_gain_db=6.0)
  assert_true((sine_gain_at(100.0, sr, fn(x) { ls_lo.tick(x) }) - 1.995).abs() < 0.08)
  assert_true((sine_gain_at(10000.0, sr, fn(x) { ls_hi.tick(x) }) - 1.0).abs() < 0.05)

  // HighShelf +6 dB leaves 100 Hz near unity and boosts 10 kHz (~2.0)
  let hs_lo = @filter.ZdfSvf::new(sr~, cutoff_hz=1000.0, q=0.7071, mode=@filter.SvfMode::HighShelf, bell_gain_db=6.0)
  let hs_hi = @filter.ZdfSvf::new(sr~, cutoff_hz=1000.0, q=0.7071, mode=@filter.SvfMode::HighShelf, bell_gain_db=6.0)
  assert_true((sine_gain_at(100.0, sr, fn(x) { hs_lo.tick(x) }) - 1.0).abs() < 0.05)
  assert_true((sine_gain_at(10000.0, sr, fn(x) { hs_hi.tick(x) }) - 1.995).abs() < 0.08)

  // Morph endpoints 0.0 / 0.5 / 1.0 match LP / BP / HP exactly
  let ref_lp = @filter.ZdfSvf::new(sr~, cutoff_hz=900.0, q=1.2, mode=@filter.SvfMode::Lowpass)
  let m_lp = @filter.ZdfSvf::new(sr~, cutoff_hz=900.0, q=1.2, mode=@filter.SvfMode::Morph(pos=0.0))
  let ref_bp = @filter.ZdfSvf::new(sr~, cutoff_hz=900.0, q=1.2, mode=@filter.SvfMode::Bandpass)
  let m_bp = @filter.ZdfSvf::new(sr~, cutoff_hz=900.0, q=1.2, mode=@filter.SvfMode::Morph(pos=0.5))
  let ref_hp = @filter.ZdfSvf::new(sr~, cutoff_hz=900.0, q=1.2, mode=@filter.SvfMode::Highpass)
  let m_hp = @filter.ZdfSvf::new(sr~, cutoff_hz=900.0, q=1.2, mode=@filter.SvfMode::Morph(pos=1.0))
  for i in 0..<128 {
    let x = @math.sin(i.to_double() * 0.19)
    assert_true((ref_lp.tick(x) - m_lp.tick(x)).abs() < 1.0e-12)
    assert_true((ref_bp.tick(x) - m_bp.tick(x)).abs() < 1.0e-12)
    assert_true((ref_hp.tick(x) - m_hp.tick(x)).abs() < 1.0e-12)
  }

  // High-Q OTA driven SVF self-limits resonant peak cleanly instead of blowing up
  let ota = @filter.ZdfSvf::new(sr~, cutoff_hz=1000.0, q=40.0, mode=@filter.SvfMode::Lowpass, ota_drive=2.0)
  let mut ota_peak = 0.0
  for i in 0..<8192 {
    let y = ota.tick(@math.sin(2.0 * @math.PI * 1000.0 * i.to_double() / sr))
    assert_true(@filter.is_finite(y))
    if y.abs() > ota_peak {
      ota_peak = y.abs()
    }
  }
  assert_true(ota_peak < 6.0)
}

///|
test "MoogLadder steep 24 dB/oct lowpass rolloff and pole-mixing modes" {
  let sr = 48000.0
  let lp24_lo = @filter.MoogLadder::new(sr~, cutoff_hz=500.0, resonance=0.0, mode=@filter.LadderMode::Lp24)
  let lp24_hi = @filter.MoogLadder::new(sr~, cutoff_hz=500.0, resonance=0.0, mode=@filter.LadderMode::Lp24)
  let lp12_hi = @filter.MoogLadder::new(sr~, cutoff_hz=500.0, resonance=0.0, mode=@filter.LadderMode::Lp12)
  let hp24_lo = @filter.MoogLadder::new(sr~, cutoff_hz=1000.0, resonance=0.0, mode=@filter.LadderMode::Hp24)
  let hp24_hi = @filter.MoogLadder::new(sr~, cutoff_hz=1000.0, resonance=0.0, mode=@filter.LadderMode::Hp24)

  // Low-amplitude probe stays in linear regime so 24 dB/oct rolloff is steep (< -50 dB at 8*fc)
  let g_lo = sine_gain_at(50.0, sr, fn(x) { lp24_lo.tick(x * 0.1) * 10.0 })
  let g_hi_24 = sine_gain_at(4000.0, sr, fn(x) { lp24_hi.tick(x * 0.1) * 10.0 })
  let g_hi_12 = sine_gain_at(4000.0, sr, fn(x) { lp12_hi.tick(x * 0.1) * 10.0 })
  assert_true(g_lo > 0.90)
  assert_true(g_hi_24 < 0.002)
  assert_true(g_hi_24 < g_hi_12 * 0.1)

  // Hp24 attenuates low frequencies and passes high frequencies
  let g_hp_lo = sine_gain_at(100.0, sr, fn(x) { hp24_lo.tick(x * 0.1) * 10.0 })
  let g_hp_hi = sine_gain_at(10000.0, sr, fn(x) { hp24_hi.tick(x * 0.1) * 10.0 })
  assert_true(g_hp_lo < 0.01)
  assert_true(g_hp_hi > 0.80)
}

///|
test "FormantBank exercises all 5 cardinal vowels and all 5 vocal registers cleanly" {
  let sr = 48000.0
  let vowels : FixedArray[@filter.VowelPreset] = FixedArray::from_array([
    @filter.VowelPreset::A,
    @filter.VowelPreset::E,
    @filter.VowelPreset::I,
    @filter.VowelPreset::O,
    @filter.VowelPreset::U,
  ])
  let regs : FixedArray[@filter.VoiceRegister] = FixedArray::from_array([
    @filter.VoiceRegister::Bass,
    @filter.VoiceRegister::Tenor,
    @filter.VoiceRegister::Countertenor,
    @filter.VoiceRegister::Alto,
    @filter.VoiceRegister::Soprano,
  ])
  for r in 0..<regs.length() {
    for v in 0..<vowels.length() {
      let tbl = @filter.formant_table(vowels[v], register=regs[r])
      assert_eq(tbl.length(), 5)
      let fb = @filter.FormantBank::new(sr~, vowel=vowels[v], register=regs[r])
      let buf = FixedArray::make(256, 0.0)
      buf[0] = 1.0
      fb.process_block(buf)
      let mut energy = 0.0
      for i in 0..<256 {
        assert_true(@filter.is_finite(buf[i]))
        energy = energy + buf[i] * buf[i]
      }
      assert_true(energy > 1.0e-5)
    }
  }
}
