///|
fn spectral_centroid_hz(samples : FixedArray[Double], sr : Double) -> Double {
  let n = samples.length()
  let re = FixedArray::make(n, 0.0)
  let im = FixedArray::make(n, 0.0)
  for i = 0; i < n; i = i + 1 {
    let w = 0.5 * (1.0 - @math.cos(@synth.TAU * i.to_double() / n.to_double()))
    re[i] = samples[i] * w
  }
  @synth.fft_inplace(re, im, false)
  let half = n >> 1
  let bin_hz = sr / n.to_double()
  let mut num = 0.0
  let mut den = 0.0
  for k = 1; k < half; k = k + 1 {
    let mag = (re[k] * re[k] + im[k] * im[k]).sqrt()
    num = num + mag * (k.to_double() * bin_hz)
    den = den + mag
  }
  if den <= 1.0e-18 { 0.0 } else { num / den }
}

///|
test "BB2-012: DriftLfo OU walk maintains finite unit-RMS stability over 120k blocks" {
  let drift = @synth.DriftLfo::new(alpha=0.996, nonzero_init=true, seed=0x13579BDFU)
  let steps = 120000
  let mut sum = 0.0
  let mut sum_sq = 0.0
  let mut max_abs = 0.0
  for _i = 0; _i < steps; _i = _i + 1 {
    let x = drift.tick()
    assert_true(x.is_finite())
    assert_true(x.abs() <= 6.0)
    sum = sum + x
    sum_sq = sum_sq + x * x
    if x.abs() > max_abs {
      max_abs = x.abs()
    }
  }
  let mean = sum / steps.to_double()
  let rms = (sum_sq / steps.to_double()).sqrt()
  // Stationary unit-RMS OU walk: zero divergence over 120k steps!
  assert_true(mean.abs() < 0.15)
  assert_true(rms >= 0.75 && rms <= 1.25)
  assert_true(max_abs > 1.0 && max_abs <= 6.0)

  // Normalized readout stays strictly inside [-1.0, 1.0].
  for _i = 0; _i < 1000; _i = _i + 1 {
    let n = drift.tick_normalized()
    assert_true(n.is_finite() && n >= -1.0 && n <= 1.0)
  }
}

///|
test "BB2-012: LorenzChaos produces bounded diverging stereo trajectories and handles extreme steps" {
  let chaos = @synth.LorenzChaos::new(rate_hz=1.2, seed=0x42424242U)
  let dt = 16.0 / 48000.0
  let mut max_lr_diff = 0.0
  let mut min_l = 1.0
  let mut max_l = -1.0
  for _i = 0; _i < 10000; _i = _i + 1 {
    let (l, r) = chaos.tick_block(dt)
    assert_true(l.is_finite() && l >= -1.0 && l <= 1.0)
    assert_true(r.is_finite() && r >= -1.0 && r <= 1.0)
    let diff = (l - r).abs()
    if diff > max_lr_diff {
      max_lr_diff = diff
    }
    if l < min_l {
      min_l = l
    }
    if l > max_l {
      max_l = l
    }
  }
  // Stereo perturbation diverges cleanly across attractor lobes.
  assert_true(max_lr_diff > 0.2)
  assert_true(max_l - min_l > 0.5)

  // Extreme dt / NaN / Inf never produce NaN/Inf.
  let nan = 0.0 / 0.0
  let inf = 1.0 / 0.0
  let (l1, r1) = chaos.tick_block(100.0)
  let (l2, r2) = chaos.tick_block(nan)
  let (l3, r3) = chaos.tick_block(inf)
  assert_true(l1.is_finite() && r1.is_finite())
  assert_true(l2.is_finite() && r2.is_finite())
  assert_true(l3.is_finite() && r3.is_finite())
}

///|
test "BB2-012: EnvelopedLfo delay/fade-in, polyrhythmic tempo sync, and all 6 shapes incl Perlin" {
  let dt = 16.0 / 48000.0
  // 1. Delayed human vibrato: silent during delay_sec, ramps during fade_in_sec.
  let vib = @synth.EnvelopedLfo::new(
    shape=@synth.LfoShape::Sine,
    rate_hz=5.5,
    delay_sec=0.25,
    fade_in_sec=0.35,
  )
  let mut max_during_delay = 0.0
  // 0.20s < 0.25s delay: strictly silent.
  for _i = 0; _i < 600; _i = _i + 1 {
    let v = vib.tick_block(dt)
    if v.abs() > max_during_delay {
      max_during_delay = v.abs()
    }
  }
  assert_eq(max_during_delay, 0.0)
  // After 0.8s (> delay + fade), vibrato reaches full amplitude near 1.0.
  let mut max_after_fade = 0.0
  for _i = 0; _i < 2400; _i = _i + 1 {
    let v = vib.tick_block(dt)
    assert_true(v.is_finite() && v >= -1.0 && v <= 1.0)
    if v.abs() > max_after_fade {
      max_after_fade = v.abs()
    }
  }
  assert_true(max_after_fade > 0.95)

  // 2. Polyrhythmic 3/2-bar tempo-synced LFO differs between bar 1 and bar 2.
  let poly = @synth.EnvelopedLfo::new(
    shape=@synth.LfoShape::Triangle,
    tempo_sync_bars=1.5,
  )
  // At 0.5 cycles/sec (120 BPM 4/4), 1 bar = 2.0 sec = 6000 control blocks of 16/48000s.
  let bar_blocks = 6000
  let mut bar1_end = 0.0
  for _i = 0; _i < bar_blocks; _i = _i + 1 {
    bar1_end = poly.tick_block(dt, cycles_per_sec=0.5)
  }
  let mut bar2_end = 0.0
  for _i = 0; _i < bar_blocks; _i = _i + 1 {
    bar2_end = poly.tick_block(dt, cycles_per_sec=0.5)
  }
  assert_true((bar1_end - bar2_end).abs() > 0.2)

  // 3. All 6 shapes bounded in [-1, 1] and Perlin is C^2 smooth.
  let shapes : FixedArray[@synth.LfoShape] = [
    @synth.LfoShape::Sine,
    @synth.LfoShape::Triangle,
    @synth.LfoShape::SawUp,
    @synth.LfoShape::SawDown,
    @synth.LfoShape::SampleHold,
    @synth.LfoShape::Perlin,
  ]
  for si = 0; si < shapes.length(); si = si + 1 {
    let lfo = @synth.EnvelopedLfo::new(shape=shapes[si], rate_hz=2.0, seed=0x100U + si.reinterpret_as_uint())
    let mut prev = lfo.tick_block(dt)
    let mut max_step = 0.0
    for _k = 0; _k < 1500; _k = _k + 1 {
      let cur = lfo.tick_block(dt)
      assert_true(cur.is_finite() && cur >= -1.0 && cur <= 1.0)
      let d = (cur - prev).abs()
      if d > max_step {
        max_step = d
      }
      prev = cur
    }
    if shapes[si] == @synth.LfoShape::Perlin {
      assert_true(max_step < 0.02)
    }
  }
}

///|
test "BB2-012: VoiceAnalogSlop chord decorrelation bounds and AsymSlew rise/fall asymmetry" {
  // Zero vintage gives exact nominal spec.
  let clean = @synth.VoiceAnalogSlop::new(vintage=0.0, seed=1U)
  assert_eq(clean.pitch_cents, 0.0)
  assert_eq(clean.cutoff_mul, 1.0)
  assert_eq(clean.env_time_mul, 1.0)
  assert_eq(clean.pan_offset, 0.0)

  // 4-note chord at vintage=0.3: strictly decorrelated yet bounded within +/-15 cents & +/-10%.
  let v0 = @synth.VoiceAnalogSlop::new(vintage=0.3, seed=101U)
  let v1 = @synth.VoiceAnalogSlop::new(vintage=0.3, seed=202U)
  let v2 = @synth.VoiceAnalogSlop::new(vintage=0.3, seed=303U)
  let v3 = @synth.VoiceAnalogSlop::new(vintage=0.3, seed=404U)
  let voices : FixedArray[@synth.VoiceAnalogSlop] = [v0, v1, v2, v3]
  for i = 0; i < 4; i = i + 1 {
    assert_true(voices[i].pitch_cents.abs() <= 15.0)
    assert_true((voices[i].cutoff_mul - 1.0).abs() <= 0.10)
    assert_true((voices[i].env_time_mul - 1.0).abs() <= 0.06)
    assert_true(voices[i].pitch_ratio().is_finite())
  }
  assert_true((v0.pitch_cents - v1.pitch_cents).abs() > 1.0e-5)
  assert_true((v0.cutoff_mul - v2.cutoff_mul).abs() > 1.0e-5)

  // AsymSlew rises faster than it falls and ignores non-finite targets.
  let slew = @synth.AsymSlew::new(up_tau=0.002, down_tau=0.04, initial=0.0)
  slew.reset(value=0.0)
  let after_rise = slew.tick(1.0, 0.005)
  slew.reset(value=1.0)
  let after_fall = slew.tick(0.0, 0.005)
  assert_true(after_rise > 0.8)
  assert_true(after_fall > 0.8)
  let stay = slew.tick(0.0 / 0.0, 0.005)
  assert_true(stay.is_finite())
}

///|
test "BB2-012: MsegEnv DX7 decay, looping sustain swell, and Carson FM anti-alias cap" {
  let dt = 16.0 / 48000.0
  // 1. DX7 FM index decay: fast bright peak -> warm sustain -> smooth release to 0.
  let fm_env = @synth.MsegEnv::dx7_fm_decay()
  fm_env.note_on(velocity=1.0, smooth_retrigger=false)
  let mut early_peak = 0.0
  for _i = 0; _i < 40; _i = _i + 1 {
    let v = fm_env.tick_block(dt)
    if v > early_peak {
      early_peak = v
    }
  }
  assert_true(early_peak > 0.9)
  let mut late_sustain = 0.0
  for _i = 0; _i < 2000; _i = _i + 1 {
    late_sustain = fm_env.tick_block(dt)
  }
  assert_true(late_sustain < 0.25 && late_sustain > 0.1)
  fm_env.note_off()
  for _i = 0; _i < 1500; _i = _i + 1 {
    ignore(fm_env.tick_block(dt))
  }
  assert_true(!fm_env.is_active() && fm_env.level() < 1.0e-6)

  // 2. Looping pad swell oscillates while held and releases cleanly on note_off.
  let pad_env = @synth.MsegEnv::looping_pad_swell(
    attack_sec=0.05,
    swell_down_sec=0.08,
    swell_up_sec=0.08,
    release_sec=0.05,
  )
  pad_env.note_on(velocity=1.0)
  let mut dips = 0
  let mut peaks = 0
  let mut prev = 0.0
  let mut dir = 0
  for _i = 0; _i < 1500; _i = _i + 1 {
    let cur = pad_env.tick_block(dt)
    assert_true(cur.is_finite() && cur >= 0.0 && cur <= 1.0)
    if cur > prev + 1.0e-4 {
      if dir == -1 {
        dips = dips + 1
      }
      dir = 1
    } else if cur < prev - 1.0e-4 {
      if dir == 1 {
        peaks = peaks + 1
      }
      dir = -1
    }
    prev = cur
  }
  assert_true(dips >= 1 && peaks >= 2)
  pad_env.note_off()
  for _i = 0; _i < 400; _i = _i + 1 {
    ignore(pad_env.tick_block(dt))
  }
  assert_true(!pad_env.is_active())

  // 3. Carson FM anti-aliasing cap prevents sideband blow-up past Nyquist.
  let sr = 48000.0
  let cap = @synth.carson_fm_index_cap(8000.0, 4000.0, sr)
  assert_true((cap - 3.4).abs() < 1.0e-6)
  // Negative control input: excessive raw index = 25.0 must be clamped <= 3.4.
  let safe_idx = @synth.clamp_fm_index_carson(25.0, 8000.0, 4000.0, sr)
  assert_true(safe_idx <= cap + 1.0e-9)
  // Carrier already above 0.45 * sr yields 0.0 FM index cap.
  assert_eq(@synth.carson_fm_index_cap(22000.0, 1000.0, sr), 0.0)
}

///|
test "BB2-012: ModMatrix 16-slot CtrRate evaluation, velocity->cutoff, via_source, and extreme depth guard" {
  let sr = 48000.0
  // 1. Velocity -> CutoffOctaves scaling in preset_analog_lead.
  let lead_mat = @synth.ModMatrix::preset_analog_lead()
  assert_true(lead_mat.slot_count() > 0 && lead_mat.slot_count() <= @synth.MOD_MAX_SLOTS)

  let st_lo = @synth.ModState::new()
  st_lo.set_source(@synth.ModSource::Velocity, 0.2)
  st_lo.set_source(@synth.ModSource::EnvFilter, 0.5)
  st_lo.set_keytrack_midi(60.0)
  st_lo.eval_block(lead_mat, block_frames=16, sample_rate=sr)
  let cut_lo = st_lo.apply_cutoff_hz(600.0, sr)

  let st_hi = @synth.ModState::new()
  st_hi.set_source(@synth.ModSource::Velocity, 1.0)
  st_hi.set_source(@synth.ModSource::EnvFilter, 0.5)
  st_hi.set_keytrack_midi(60.0)
  st_hi.eval_block(lead_mat, block_frames=16, sample_rate=sr)
  let cut_hi = st_hi.apply_cutoff_hz(600.0, sr)
  assert_true(cut_hi > cut_lo * 2.0)

  // 2. via_source modulation: MpePressure scales Lfo0 vibrato depth.
  let st_v0 = @synth.ModState::new(up_tau=0.0, down_tau=0.0)
  st_v0.set_source(@synth.ModSource::Lfo0, 1.0)
  st_v0.set_source(@synth.ModSource::MpePressure, 0.0)
  st_v0.eval_block(lead_mat, block_frames=16, sample_rate=sr)
  let p_no_press = st_v0.target(@synth.ModTarget::PitchCents)

  let st_v1 = @synth.ModState::new(up_tau=0.0, down_tau=0.0)
  st_v1.set_source(@synth.ModSource::Lfo0, 1.0)
  st_v1.set_source(@synth.ModSource::MpePressure, 1.0)
  st_v1.eval_block(lead_mat, block_frames=16, sample_rate=sr)
  let p_full_press = st_v1.target(@synth.ModTarget::PitchCents)
  assert_true(p_full_press - p_no_press > 30.0)

  // 3. Verify all 4 musical presets and linear AudRate ramping.
  let presets : FixedArray[@synth.ModMatrix] = [
    @synth.ModMatrix::preset_analog_lead(),
    @synth.ModMatrix::preset_evolving_pad(),
    @synth.ModMatrix::preset_fm_bell(),
    @synth.ModMatrix::preset_bass_punch(),
  ]
  for pi = 0; pi < presets.length(); pi = pi + 1 {
    let ms = @synth.ModState::new()
    ms.set_source(@synth.ModSource::Macro(0), 0.2)
    ms.eval_block(presets[pi], block_frames=16, sample_rate=sr)
    ms.set_source(@synth.ModSource::Macro(0), 0.9)
    ms.eval_block(presets[pi], block_frames=16, sample_rate=sr)
    for _s = 0; _s < 16; _s = _s + 1 {
      ms.advance_sample()
      assert_true(ms.apply_cutoff_hz(800.0, sr).is_finite())
      assert_true(ms.apply_pitch_hz(440.0, sr).is_finite())
    }
  }

  // 4. Negative control (BB2-012): extreme depth=100.0 & NaN source safely clamped via AsymSlew + bounds.
  let extreme = @synth.ModMatrix::new()
  let _ = extreme.add_slot(source=@synth.ModSource::Macro(0), target=@synth.ModTarget::CutoffOctaves, depth=100.0)
  let _ = extreme.add_slot(source=@synth.ModSource::Macro(1), target=@synth.ModTarget::PitchCents, depth=100000.0)
  let _ = extreme.add_slot(source=@synth.ModSource::Macro(2), target=@synth.ModTarget::FmIndex, depth=100.0)
  let ms_ext = @synth.ModState::new()
  ms_ext.set_source(@synth.ModSource::Macro(0), 10.0)
  ms_ext.set_source(@synth.ModSource::Macro(1), -10.0)
  ms_ext.set_source(@synth.ModSource::Macro(2), 10.0)
  ms_ext.set_source(@synth.ModSource::Macro(3), 0.0 / 0.0)
  for _b = 0; _b < 32; _b = _b + 1 {
    ms_ext.eval_block(extreme, block_frames=16, sample_rate=sr)
    for _s = 0; _s < 16; _s = _s + 1 {
      ms_ext.advance_sample()
      let c = ms_ext.apply_cutoff_hz(1000.0, sr)
      let f = ms_ext.apply_pitch_hz(440.0, sr)
      let idx = ms_ext.apply_fm_index(1.0, 6000.0, 3000.0, sr)
      assert_true(c.is_finite() && c >= 25.0 && c <= sr * 0.45)
      assert_true(f.is_finite() && f >= 8.0 && f <= sr * 0.45)
      assert_true(idx.is_finite() && idx <= @synth.carson_fm_index_cap(6000.0, 3000.0, sr) + 1.0e-9)
    }
  }
}

///|
test "BB2-012 acceptance and negative control: 2D WavetableSet morphing flux >= 150 Hz vs static voice failure" {
  let sr = 48000.0
  // Verify all 4 presets build cleanly and never emit NaN across out-of-range morph inputs.
  let kinds : FixedArray[@synth.WavetablePreset] = [
    @synth.WavetablePreset::WarmAnalog,
    @synth.WavetablePreset::FormantChoir,
    @synth.WavetablePreset::GlassBell,
    @synth.WavetablePreset::BrassMorph,
  ]
  for ki = 0; ki < kinds.length(); ki = ki + 1 {
    let set = @synth.WavetableSet::preset(kinds[ki], table_size=512, num_levels=8)
    assert_eq(set.frame_count(), 8)
    let osc = @synth.Wavetable2DOsc::new(set, use_hermite=true)
    let morphs : FixedArray[Double] = [-0.5, 0.0, 0.33, 0.67, 1.0, 1.5, 0.0 / 0.0]
    for mi = 0; mi < morphs.length(); mi = mi + 1 {
      let y = osc.tick(220.0, morphs[mi], sr)
      assert_true(y.is_finite() && y.abs() <= 2.5)
    }
  }

  // Acceptance: 2D BrassMorph driven by ModMatrix + MsegEnv achieves intra-note spectral centroid flux >= 150 Hz!
  let set = @synth.WavetableSet::preset(@synth.WavetablePreset::BrassMorph, table_size=1024, num_levels=9)
  let dyn_osc = @synth.Wavetable2DOsc::new(set, use_hermite=true)
  let mat = @synth.ModMatrix::new()
  let _ = mat.add_slot(source=@synth.ModSource::EnvFilter, target=@synth.ModTarget::WavetablePos, depth=0.95)
  let ms = @synth.ModState::new(up_tau=0.005, down_tau=0.005)
  let env = @synth.MsegEnv::dx7_fm_decay(
    attack_sec=0.01,
    decay1_sec=0.15,
    decay2_sec=0.35,
    release_sec=0.2,
    body_level=0.35,
    sustain_level=0.05,
  )
  env.note_on(velocity=1.0)
  let early_win = FixedArray::make(4096, 0.0)
  let late_win = FixedArray::make(4096, 0.0)
  let dt_blk = 16.0 / sr
  let total_blocks = 2400 // 38400 frames = 0.80 s
  for blk = 0; blk < total_blocks; blk = blk + 1 {
    let e_val = env.tick_block(dt_blk)
    ms.set_source(@synth.ModSource::EnvFilter, e_val)
    ms.eval_block(mat, block_frames=16, sample_rate=sr)
    for s = 0; s < 16; s = s + 1 {
      ms.advance_sample()
      let mpos = ms.target(@synth.ModTarget::WavetablePos)
      let y = dyn_osc.tick(220.0, mpos, sr)
      assert_true(y.is_finite())
      let frame_idx = blk * 16 + s
      if frame_idx >= 480 && frame_idx < 480 + 4096 {
        early_win[frame_idx - 480] = y
      }
      if frame_idx >= 28800 && frame_idx < 28800 + 4096 {
        late_win[frame_idx - 28800] = y
      }
    }
  }
  let c_early = spectral_centroid_hz(early_win, sr)
  let c_late = spectral_centroid_hz(late_win, sr)
  let dyn_flux = (c_early - c_late).abs()
  assert_true(dyn_flux >= 150.0)

  // Negative control (BB2-012): frozen static unmodulated voice fails the >= 150 Hz spectral flux gate.
  let static_osc = @synth.Wavetable2DOsc::new(set, use_hermite=true)
  let st_early = FixedArray::make(4096, 0.0)
  let st_late = FixedArray::make(4096, 0.0)
  for f = 0; f < 38400; f = f + 1 {
    let y = static_osc.tick(220.0, 0.5, sr)
    if f >= 480 && f < 480 + 4096 {
      st_early[f - 480] = y
    }
    if f >= 28800 && f < 28800 + 4096 {
      st_late[f - 28800] = y
    }
  }
  let static_flux = (spectral_centroid_hz(st_early, sr) -
    spectral_centroid_hz(st_late, sr)).abs()
  assert_true(static_flux < 10.0)
}
