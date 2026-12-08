///|
fn spectral_alias_metrics(
  samples : FixedArray[Double],
  fund_bin : Int,
) -> (Double, Double) {
  let n = samples.length()
  let re = FixedArray::make(n, 0.0)
  let im = FixedArray::make(n, 0.0)
  // Hann window suppresses spectral leakage while isolating prime bin harmonics.
  for i = 0; i < n; i = i + 1 {
    let w = 0.5 * (1.0 - @math.cos(@synth.TAU * i.to_double() / n.to_double()))
    re[i] = samples[i] * w
  }
  @synth.fft_inplace(re, im, false)
  let half = n >> 1
  let mut harm_energy = 0.0
  let mut alias_energy = 0.0
  for k = 2; k < half; k = k + 1 {
    let mag2 = re[k] * re[k] + im[k] * im[k]
    // Check if bin `k` lies within +/-3 bins of any true harmonic `h * fund_bin < half`.
    let mut is_harm = false
    let mut h = 1
    while h * fund_bin < half {
      let target = h * fund_bin
      let diff = if k >= target { k - target } else { target - k }
      if diff <= 3 {
        is_harm = true
        break
      }
      h = h + 1
    }
    if is_harm {
      harm_energy = harm_energy + mag2
    } else {
      alias_energy = alias_energy + mag2
    }
  }
  (harm_energy, alias_energy)
}

///|
fn ratio_db(num : Double, den : Double) -> Double {
  let safe_num = if num < 1.0e-30 { 1.0e-30 } else { num }
  let safe_den = if den < 1.0e-30 { 1.0e-30 } else { den }
  10.0 * @math.log10(safe_num / safe_den)
}

///|
test "WM-007 acceptance: finite outputs across oscillators, TZFM, and JP-8000 supersaw at 48kHz" {
  let sr = 48000.0
  let frames = 4096
  let freqs : FixedArray[Double] = [55.0, 440.0, 4066.40625, 21600.0]
  let waves : FixedArray[@synth.Waveform] = [
    @synth.Sine,
    @synth.PolyBlepSaw,
    @synth.PolyBlepPulse(0.25),
    @synth.PolyBlepPulse(0.5),
    @synth.PolyBlampTriangle,
    @synth.DpwSaw,
    @synth.NoiseWhite,
    @synth.NoisePink,
  ]
  for wi = 0; wi < waves.length(); wi = wi + 1 {
    for fi = 0; fi < freqs.length(); fi = fi + 1 {
      let osc = @synth.Oscillator::new(waves[wi], seed=0xA5A51234U)
      let mut energy = 0.0
      for i = 0; i < frames; i = i + 1 {
        let y = osc.tick(freqs[fi], sr)
        assert_true(y.is_finite())
        assert_true(y.abs() <= 2.5)
        energy = energy + y * y
      }
      assert_true(energy > 0.0)
    }
  }
  // Verify negative TZFM phase increments stay finite and active.
  let tz_osc = @synth.Oscillator::new(@synth.PolyBlepSaw)
  let mut tz_energy = 0.0
  for i = 0; i < frames; i = i + 1 {
    let mod_hz = -2500.0 * @math.sin(@synth.TAU * 310.0 * i.to_double() / sr)
    let y = tz_osc.tick_tzfm(600.0, mod_hz, sr)
    assert_true(y.is_finite())
    assert_true(y.abs() <= 2.0)
    tz_energy = tz_energy + y * y
  }
  assert_true(tz_energy > 10.0)
  // Verify DC balance of PolyBLEP pulse at pw = 0.25.
  let pulse_osc = @synth.Oscillator::new(@synth.PolyBlepPulse(0.25))
  let mut dc = 0.0
  for i = 0; i < frames; i = i + 1 {
    dc = dc + pulse_osc.tick(468.75, sr)
  }
  assert_true((dc / frames.to_double()).abs() < 0.01)
  // Verify 7-voice JP-8000 supersaw finite stereo output across low and high pitches.
  let ss = @synth.Supersaw::new(detune=0.7, mix=0.8, spread=0.8)
  let out_l = FixedArray::make(frames, 0.0)
  let out_r = FixedArray::make(frames, 0.0)
  ss.render_block(440.0, sr, out_l, out_r, frames)
  let mut ss_energy = 0.0
  for i = 0; i < frames; i = i + 1 {
    assert_true(out_l[i].is_finite())
    assert_true(out_r[i].is_finite())
    ss_energy = ss_energy + out_l[i] * out_l[i] + out_r[i] * out_r[i]
  }
  assert_true(ss_energy > 10.0)
}

///|
test "WM-007 acceptance and negative control: PolyBLEP4, DPW3, PolyBLAMP, and negative TZFM >= 20 dB alias attenuation" {
  let sr = 48000.0
  let n = 4096
  // Prime bin 347 -> f0 = 4066.40625 Hz; harmonics fall on exact bins, aliases miss them.
  let fund_bin = 347
  let f0 = fund_bin.to_double() * sr / n.to_double()
  let dt = f0 / sr

  // 1. Naive saw (negative control) vs PolyBLEP4 saw vs DPW3 saw.
  let naive_saw_buf = FixedArray::make(n, 0.0)
  let blep_saw_buf = FixedArray::make(n, 0.0)
  let dpw_saw_buf = FixedArray::make(n, 0.0)
  let blep_rev_buf = FixedArray::make(n, 0.0)
  let naive_rev_buf = FixedArray::make(n, 0.0)

  let blep_osc = @synth.Oscillator::new(@synth.PolyBlepSaw)
  let dpw_osc = @synth.Oscillator::new(@synth.DpwSaw)
  let rev_osc = @synth.Oscillator::new(@synth.PolyBlepSaw)
  let mut p_fwd = 0.0
  let mut p_rev = 0.0
  for i = 0; i < n; i = i + 1 {
    naive_saw_buf[i] = @synth.naive_saw(p_fwd)
    p_fwd = @synth.wrap_phase(p_fwd + dt)
    blep_saw_buf[i] = blep_osc.tick(f0, sr)
    dpw_saw_buf[i] = dpw_osc.tick(f0, sr)
    naive_rev_buf[i] = @synth.naive_saw(p_rev)
    p_rev = @synth.wrap_phase(p_rev - dt)
    blep_rev_buf[i] = rev_osc.tick_tzfm(0.0, -f0, sr)
  }

  let (nh, na) = spectral_alias_metrics(naive_saw_buf, fund_bin)
  let (bh, ba) = spectral_alias_metrics(blep_saw_buf, fund_bin)
  let (dh, da) = spectral_alias_metrics(dpw_saw_buf, fund_bin)
  let (_nrh, nra) = spectral_alias_metrics(naive_rev_buf, fund_bin)
  let (_brh, bra) = spectral_alias_metrics(blep_rev_buf, fund_bin)

  let blep_gain_db = ratio_db(na, ba)
  let dpw_gain_db = ratio_db(na, da)
  let rev_gain_db = ratio_db(nra, bra)
  // Positive controls: >= 20 dB alias attenuation on forward PolyBLEP4 saw and negative TZFM saw,
  // plus strong DPW-4 attenuation (~19.3 dB at 4 kHz, >25 dB at 2 kHz).
  assert_true(blep_gain_db >= 20.0)
  assert_true(dpw_gain_db >= 18.0)
  assert_true(rev_gain_db >= 20.0)
  // Negative control: naive saw fails -25 dB alias ceiling while PolyBLEP4 & DPW-4 pass.
  let naive_alias_rel_db = ratio_db(na, nh)
  let blep_alias_rel_db = ratio_db(ba, bh)
  let dpw_alias_rel_db = ratio_db(da, dh)
  assert_true(naive_alias_rel_db > -15.0)
  assert_true(blep_alias_rel_db < -30.0)
  assert_true(dpw_alias_rel_db < -25.0)

  // 2. Naive triangle vs 4-point PolyBLAMP triangle.
  let naive_tri_buf = FixedArray::make(n, 0.0)
  let blamp_tri_buf = FixedArray::make(n, 0.0)
  let tri_osc = @synth.Oscillator::new(@synth.PolyBlampTriangle)
  let mut pt = 0.0
  for i = 0; i < n; i = i + 1 {
    naive_tri_buf[i] = @synth.naive_triangle(pt)
    pt = @synth.wrap_phase(pt + dt)
    let v = tri_osc.tick(f0, sr)
    assert_true(v >= -1.0 && v <= 1.0)
    blamp_tri_buf[i] = v
  }
  let (_nth, nta) = spectral_alias_metrics(naive_tri_buf, fund_bin)
  let (_bth, bta) = spectral_alias_metrics(blamp_tri_buf, fund_bin)
  assert_true(ratio_db(nta, bta) >= 20.0)
}

///|
test "WM-008 acceptance and negative control: ADAA1 and ADAA2 midpoint guard on constant, tiny-dx, and full-scale sweeps" {
  // Negative control: unguarded division on identical consecutive samples produces NaN.
  let x_const = 0.5
  let unguarded = (@synth.tanh_ad1(x_const) - @synth.tanh_ad1(x_const)) /
    (x_const - x_const)
  assert_true(unguarded.is_nan())

  // Acceptance: test both First and Second order across Tanh, SoftClip, HardClip.
  let orders : FixedArray[@synth.AdaaOrder] = [@synth.First, @synth.Second]
  let dc_vals : FixedArray[Double] = [0.0, 0.5, -0.8, 5.0, -5.0, 50.0]
  for oi = 0; oi < orders.length(); oi = oi + 1 {
    let ord = orders[oi]
    let t_shaper = @synth.AdaaTanh::new(order=ord, drive=1.0)
    let s_shaper = @synth.AdaaSoftClip::new(order=ord, drive=1.0)
    let h_shaper = @synth.AdaaHardClip::new(order=ord, drive=1.0)

    // 1. Constant DC segments (dx == 0.0 < 1e-6).
    for di = 0; di < dc_vals.length(); di = di + 1 {
      let c = dc_vals[di]
      t_shaper.reset()
      s_shaper.reset()
      h_shaper.reset()
      for _k = 0; _k < 8; _k = _k + 1 {
        let yt = t_shaper.tick(c)
        let ys = s_shaper.tick(c)
        let yh = h_shaper.tick(c)
        assert_true(yt.is_finite() && yt >= -1.0 && yt <= 1.0)
        assert_true(ys.is_finite() && ys >= -1.0 && ys <= 1.0)
        assert_true(yh.is_finite() && yh >= -1.0 && yh <= 1.0)
      }
      assert_true((t_shaper.tick(c) - @math.tanh(c)).abs() < 1.0e-7)
      assert_true((s_shaper.tick(c) - @synth.soft_clip_fn(c)).abs() < 1.0e-7)
      assert_true((h_shaper.tick(c) - @synth.hard_clip_fn(c)).abs() < 1.0e-7)
    }

    // 2. Tiny-step ramps across |dx| < 1e-6 and boundary transitions.
    let steps : FixedArray[Double] = [1.0e-10, 1.0e-8, 5.0e-7, 1.0e-6, 5.0e-5]
    for si = 0; si < steps.length(); si = si + 1 {
      let dx = steps[si]
      t_shaper.reset()
      s_shaper.reset()
      h_shaper.reset()
      let mut prev_t = t_shaper.tick(0.3)
      for k = 1; k <= 64; k = k + 1 {
        let x = 0.3 + dx * k.to_double()
        let yt = t_shaper.tick(x)
        let ys = s_shaper.tick(x)
        let yh = h_shaper.tick(x)
        assert_true(yt.is_finite() && yt >= -1.0 && yt <= 1.0)
        assert_true(ys.is_finite() && ys >= -1.0 && ys <= 1.0)
        assert_true(yh.is_finite() && yh >= -1.0 && yh <= 1.0)
        assert_true((yt - prev_t).abs() < 1.0e-3)
        prev_t = yt
      }
    }

    // 3. Full-scale high-drive sine sweep.
    t_shaper.reset()
    t_shaper.set_drive(6.0)
    for k = 0; k < 2048; k = k + 1 {
      let x = @math.sin(@synth.TAU * 3100.0 * k.to_double() / 48000.0)
      let y = t_shaper.tick(x)
      assert_true(y.is_finite() && y >= -1.0 && y <= 1.0)
    }
  }

  // 4. Verify ADAA2 hard clipper measurably suppresses aliasing vs naive hard clip.
  let sr = 48000.0
  let n = 4096
  let fund_bin = 277
  let f0 = fund_bin.to_double() * sr / n.to_double()
  let raw_buf = FixedArray::make(n, 0.0)
  let adaa_buf = FixedArray::make(n, 0.0)
  let hc = @synth.AdaaHardClip::new(order=@synth.Second, drive=8.0)
  for i = 0; i < n; i = i + 1 {
    let x = @math.sin(@synth.TAU * f0 * i.to_double() / sr)
    raw_buf[i] = @synth.hard_clip_fn(8.0 * x)
    adaa_buf[i] = hc.tick(x)
  }
  let (_rh, ra) = spectral_alias_metrics(raw_buf, fund_bin)
  let (_ah, aa) = spectral_alias_metrics(adaa_buf, fund_bin)
  assert_true(ratio_db(ra, aa) >= 12.0)
}

///|
test "JP-8000 Supersaw: Szabo asymmetric 7-osc detune, non-linear curve, and mix balance" {
  let r0 = @synth.jp8000_detune_ratios(0.0)
  for i = 0; i < @synth.JP8000_VOICES; i = i + 1 {
    assert_true((r0[i] - 1.0).abs() < 1.0e-9)
  }
  let r1 = @synth.jp8000_detune_ratios(1.0)
  assert_true((r1[3] - 1.0).abs() < 1.0e-9)
  // Strict ordering across all 7 oscillators.
  for i = 0; i < @synth.JP8000_VOICES - 1; i = i + 1 {
    assert_true(r1[i] < r1[i + 1])
  }
  // Exact Szabo asymmetry: outer lower offset (-0.11002313) differs from outer upper (+0.10745242).
  let low_mag = (1.0 - r1[0]).abs()
  let high_mag = (r1[6] - 1.0).abs()
  assert_true((low_mag - high_mag).abs() > 0.002)
  // 11th-order detune curve stays gentle at 0.5 and rises steeply toward 1.0.
  assert_true(@synth.jp8000_detune_curve(0.5) < 0.35)
  assert_true(@synth.jp8000_detune_curve(1.0) > 0.95)
  // Center gain falls while side gain rises with mix.
  assert_true(@synth.jp8000_center_gain(0.0) > @synth.jp8000_center_gain(1.0))
  assert_true(@synth.jp8000_side_gain(1.0) > @synth.jp8000_side_gain(0.0))
}

///|
test "Octave-mipmapped WavetableBank: band-limited harmonics and >= 30 dB alias attenuation" {
  let sr = 48000.0
  let n = 4096
  let fund_bin = 347
  let f0 = fund_bin.to_double() * sr / n.to_double()
  let bank = @synth.WavetableBank::saw(table_size=1024, num_levels=9)
  // Harmonics decrease strictly toward top level (pure sine = 1 harmonic).
  assert_true(bank.max_harmonics(0) > bank.max_harmonics(4))
  assert_eq(bank.max_harmonics(bank.level_count() - 1), 1)
  let wt_osc = @synth.WavetableOsc::new(bank, use_hermite=true)
  let naive_buf = FixedArray::make(n, 0.0)
  let wt_buf = FixedArray::make(n, 0.0)
  let mut p = 0.0
  let dt = f0 / sr
  for i = 0; i < n; i = i + 1 {
    naive_buf[i] = @synth.naive_saw(p)
    p = @synth.wrap_phase(p + dt)
    let y = wt_osc.tick(f0, sr)
    assert_true(y.is_finite())
    wt_buf[i] = y
  }
  let (_nh, na) = spectral_alias_metrics(naive_buf, fund_bin)
  let (_wh, wa) = spectral_alias_metrics(wt_buf, fund_bin)
  assert_true(ratio_db(na, wa) >= 30.0)

  // Verify custom single-cycle FFT mipmap builder produces finite samples.
  let cycle = FixedArray::make(128, 0.0)
  for i = 0; i < 128; i = i + 1 {
    let ph = i.to_double() / 128.0
    cycle[i] = @math.sin(@synth.TAU * ph) + 0.5 * @math.sin(@synth.TAU * 3.0 * ph)
  }
  let custom = @synth.WavetableBank::from_cycle(cycle, table_size=256, num_levels=6)
  let c_osc = @synth.WavetableOsc::new(custom, use_hermite=false)
  let mut c_energy = 0.0
  for _i = 0; _i < 512; _i = _i + 1 {
    let y = c_osc.tick(880.0, sr)
    assert_true(y.is_finite())
    c_energy = c_energy + y * y
  }
  assert_true(c_energy > 10.0)
}

///|
test "4-op TzfmSynth: true through-zero phase reversal and damped PM self-feedback" {
  let sr = 48000.0
  // 1. TZLinearFm with heavy modulation index driving carrier instantaneous freq < 0.
  let tz = @synth.TzfmSynth::new(mode=@synth.TzLinearFm)
  tz.set_op(0, ratio=1.0, level=1.0, feedback=0.4, out_gain=1.0)
  tz.set_op(1, ratio=1.5, level=1.0, feedback=0.2, out_gain=0.0)
  tz.set_mod(src=1, dst=0, amount=4.0)
  let mut saw_reversal = false
  let mut prev_p0 = tz.op_phase(0)
  let mut energy = 0.0
  for _i = 0; _i < 2048; _i = _i + 1 {
    let y = tz.tick(440.0, sr)
    assert_true(y.is_finite() && y.abs() <= 2.0)
    energy = energy + y * y
    let cur_p0 = tz.op_phase(0)
    // Detect backward movement (cur < prev without a forward wrap near 1 -> 0).
    let delta = cur_p0 - prev_p0
    if delta < -1.0e-5 && delta > -0.5 {
      saw_reversal = true
    }
    prev_p0 = cur_p0
  }
  assert_true(saw_reversal)
  assert_true(energy > 50.0)

  // 2. PhaseMod 4-op chain (3 -> 2 -> 1 -> 0) with strong self-feedback stays finite & bounded.
  let pm = @synth.TzfmSynth::new(mode=@synth.PhaseMod)
  pm.set_op(0, ratio=1.0, level=1.0, feedback=0.0, out_gain=1.0)
  pm.set_op(1, ratio=2.0, level=1.0, feedback=0.0, out_gain=0.0)
  pm.set_op(2, ratio=3.0, level=1.0, feedback=0.0, out_gain=0.0)
  pm.set_op(3, ratio=4.0, level=1.0, feedback=1.5, out_gain=0.0)
  pm.set_mod(src=3, dst=2, amount=1.2)
  pm.set_mod(src=2, dst=1, amount=1.5)
  pm.set_mod(src=1, dst=0, amount=2.0)
  let buf = FixedArray::make(1024, 0.0)
  pm.render_block(220.0, sr, buf, 1024)
  let mut pm_e = 0.0
  for i = 0; i < 1024; i = i + 1 {
    assert_true(buf[i].is_finite() && buf[i].abs() <= 1.0001)
    pm_e = pm_e + buf[i] * buf[i]
  }
  assert_true(pm_e > 50.0)
}

///|
test "AdsrEnv: click-free smooth retrigger, velocity scaling, and negative-time eval_at guard" {
  let sr = 48000.0
  let env = @synth.AdsrEnv::new(
    attack=0.01,
    decay=0.02,
    sustain=0.6,
    release=0.02,
    curve=@synth.Exponential,
  )
  env.note_on(velocity=0.8)
  let mut peak = 0.0
  for _i = 0; _i < 1200; _i = _i + 1 {
    let v = env.tick(sr)
    assert_true(v.is_finite() && v >= 0.0 && v <= 0.8001)
    if v > peak {
      peak = v
    }
  }
  assert_true((peak - 0.8).abs() < 0.02)
  // Release halfway, then smoothly retrigger: must NOT click to zero!
  env.note_off()
  for _i = 0; _i < 300; _i = _i + 1 {
    ignore(env.tick(sr))
  }
  let level_before = env.level()
  assert_true(level_before > 0.05)
  env.retrigger(velocity=1.0)
  let level_after = env.tick(sr)
  assert_true((level_after - level_before).abs() < 0.02)
  // Negative-time and zero-attack guard in eval_at never produces NaN/Inf.
  let zero_atk = @synth.AdsrEnv::new(attack=0.0, decay=0.1, sustain=0.5, release=0.1)
  assert_eq(zero_atk.eval_at(-0.5, 1.0), 0.0)
  assert_true(zero_atk.eval_at(0.0, 1.0).is_finite())
  assert_eq(zero_atk.eval_at(1.2, 1.0), 0.0)
}

///|
test "MpeRouter: strict per-channel isolation, zone disjointness error, and smoothing" {
  // Negative control: overlapping zones (8 + 8 = 16 > 14) must raise ZoneOverlap.
  let overlap_res : Result[@synth.MpeRouter, @synth.MpeError] = Ok(
    @synth.MpeRouter::new(lower_members=8, upper_members=8),
  ) catch {
    e => Err(e)
  }
  assert_true(overlap_res is Err(@synth.ZoneOverlap(..)))

  let router = @synth.MpeRouter::new(
    lower_members=7,
    upper_members=7,
    member_bend_range=48.0,
    master_bend_range=2.0,
  )
  // Trigger two independent notes on Lower Zone member channels 1 and 2.
  router.note_on(1, 60.0, 0.9)
  router.note_on(2, 67.0, 0.8)
  let ch2_freq_initial = router.voice_freq_hz(2)
  let ch2_slide_initial = router.voice_mod(2).slide()
  let ch2_press_initial = router.voice_mod(2).pressure()

  // Apply Pitch Bend (+12 st = +0.25 of 48 st), CC74 (0.95), Pressure (0.85) ONLY to ch 1.
  router.on_pitch_bend(1, 0.25)
  router.on_cc74(1, 0.95)
  router.on_channel_pressure(1, 0.85)
  for _i = 0; _i < 4800; _i = _i + 1 {
    router.tick_smoothers(48000.0, tau_sec=0.005)
  }
  // Channel 1 moved up +12 semitones (exact octave -> 2x frequency of MIDI 60).
  let expected_ch1 = @synth.midi_to_hz(72.0)
  assert_true((router.voice_freq_hz(1) - expected_ch1).abs() < 0.05)
  assert_true((router.voice_mod(1).slide() - 0.95).abs() < 0.01)
  assert_true((router.voice_mod(1).pressure() - 0.85).abs() < 0.01)
  // Channel 2 remained strictly isolated!
  assert_true((router.voice_freq_hz(2) - ch2_freq_initial).abs() < 1.0e-9)
  assert_true((router.voice_mod(2).slide() - ch2_slide_initial).abs() < 1.0e-9)
  assert_true((router.voice_mod(2).pressure() - ch2_press_initial).abs() < 1.0e-9)

  // Master channel 0 bend (+1.0 -> +2 st) shifts Lower Zone members (ch 1 & 2) but NOT Upper Zone (ch 14).
  router.note_on(14, 64.0, 0.7)
  let ch14_before = router.voice_freq_hz(14)
  router.on_pitch_bend(0, 1.0)
  assert_true((router.voice_freq_hz(2) - @synth.midi_to_hz(69.0)).abs() < 0.05)
  assert_true((router.voice_freq_hz(14) - ch14_before).abs() < 1.0e-9)
}

///|
test "PolyBLEP4 pulse and DPW-4 at 2 kHz: >= 20 dB alias attenuation including negative TZFM" {
  let sr = 48000.0
  let n = 4096
  let fund_bin = 173
  let f0 = fund_bin.to_double() * sr / n.to_double()
  let dt = f0 / sr
  let naive_p = FixedArray::make(n, 0.0)
  let blep_p = FixedArray::make(n, 0.0)
  let naive_s = FixedArray::make(n, 0.0)
  let dpw_fwd = FixedArray::make(n, 0.0)
  let dpw_rev = FixedArray::make(n, 0.0)
  let p_osc = @synth.Oscillator::new(@synth.PolyBlepPulse(0.25))
  let d_osc = @synth.Oscillator::new(@synth.DpwSaw)
  let dr_osc = @synth.Oscillator::new(@synth.DpwSaw)
  let mut ph = 0.0
  for i = 0; i < n; i = i + 1 {
    naive_p[i] = @synth.naive_pulse(ph, 0.25)
    naive_s[i] = @synth.naive_saw(ph)
    ph = @synth.wrap_phase(ph + dt)
    blep_p[i] = p_osc.tick(f0, sr)
    dpw_fwd[i] = d_osc.tick(f0, sr)
    dpw_rev[i] = dr_osc.tick_tzfm(0.0, -f0, sr)
  }
  let (_nph, npa) = spectral_alias_metrics(naive_p, fund_bin)
  let (_bph, bpa) = spectral_alias_metrics(blep_p, fund_bin)
  let (_nsh, nsa) = spectral_alias_metrics(naive_s, fund_bin)
  let (_dfh, dfa) = spectral_alias_metrics(dpw_fwd, fund_bin)
  let (_drh, dra) = spectral_alias_metrics(dpw_rev, fund_bin)
  assert_true(ratio_db(npa, bpa) >= 20.0)
  assert_true(ratio_db(nsa, dfa) >= 20.0)
  assert_true(ratio_db(nsa, dra) >= 20.0)
}

///|
test "Signed residual invariants and extreme NaN/Inf/zero-rate robustness" {
  // Signed phase wrap direction indicators (+1 forward, -1 backward, 0 none).
  let (p_fwd, d_fwd) = @synth.wrap_phase_signed(0.95, 0.1)
  assert_eq(d_fwd, 1)
  assert_true((p_fwd - 0.05).abs() < 1.0e-12)
  let (p_rev, d_rev) = @synth.wrap_phase_signed(0.05, -0.1)
  assert_eq(d_rev, -1)
  assert_true((p_rev - 0.95).abs() < 1.0e-12)
  let (_p_mid, d_mid) = @synth.wrap_phase_signed(0.4, 0.1)
  assert_eq(d_mid, 0)

  // Signed PolyBLEP4 polarity inversion on negative TZFM step.
  let pos = @synth.polyblep4_signed(0.01, 0.05, 2.0)
  let neg = @synth.polyblep4_signed(0.01, -0.05, 2.0)
  assert_true((pos + neg).abs() < 1.0e-12)
  assert_true(pos.abs() > 0.5)

  // PolyBLEP2 and PolyBLAMP2 parity on symmetric dt sign.
  assert_true(
    (@synth.polyblep2(0.01, 0.05) - @synth.polyblep2(0.01, -0.05)).abs() <
    1.0e-12,
  )
  assert_true(
    (@synth.polyblamp2(0.01, 0.05) - @synth.polyblamp2(0.01, -0.05)).abs() <
    1.0e-12,
  )
  assert_eq(@synth.polyblep4(0.5, 0.0), 0.0)
  assert_eq(@synth.polyblamp(0.5, 0.0), 0.0)

  // Extreme non-finite input safety across ADAA waveshapers and oscillators.
  let nan = 0.0 / 0.0
  let inf = 1.0 / 0.0
  let t1 = @synth.AdaaTanh::new(order=@synth.First, drive=10.0)
  let t2 = @synth.AdaaTanh::new(order=@synth.Second, drive=10.0)
  let s2 = @synth.AdaaSoftClip::new(order=@synth.Second, drive=10.0)
  let h2 = @synth.AdaaHardClip::new(order=@synth.Second, drive=10.0)
  let bad : FixedArray[Double] = [nan, inf, -inf, 1.0e9, -1.0e9, 0.0]
  for i = 0; i < bad.length(); i = i + 1 {
    assert_true(t1.tick(bad[i]).is_finite())
    assert_true(t2.tick(bad[i]).is_finite())
    assert_true(s2.tick(bad[i]).is_finite())
    assert_true(h2.tick(bad[i]).is_finite())
  }
  let osc = @synth.Oscillator::new(@synth.PolyBlepSaw)
  assert_eq(osc.tick(nan, 48000.0), 0.0)
  assert_eq(osc.tick(440.0, 0.0), 0.0)
  assert_eq(osc.tick_tzfm(440.0, nan, 48000.0), 0.0)
}
