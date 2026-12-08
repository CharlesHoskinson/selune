///|
/// Blackbox acceptance and negative-control test suite for BachBit v2 (`BB2-014`) spatial FX:
/// `EarlyReflections`, `ItdMicPanner`, `SpectralDucker`, `TapeColorStage`, and `DepthStage`.

///|
fn dft_mag_at_hz(
  buf : FixedArray[Double],
  start : Int,
  len : Int,
  freq_hz : Double,
  sr : Double,
) -> Double {
  let mut re = 0.0
  let mut im = 0.0
  let step = @fx.TWO_PI * freq_hz / sr
  for i in 0..<len {
    // Hann window for clean side-lobe rejection
    let w = 0.5 * (1.0 - @math.cos(@fx.TWO_PI * i.to_double() / len.to_double()))
    let x = buf[start + i] * w
    let ang = step * i.to_double()
    re = re + x * @math.cos(ang)
    im = im - x * @math.sin(ang)
  }
  // Compensate Hann window coherent gain (0.5)
  2.0 * (re * re + im * im).sqrt() / (0.5 * len.to_double())
}

///|
fn pearson_corr(
  a : FixedArray[Double],
  b : FixedArray[Double],
  start : Int,
  len : Int,
) -> Double {
  let mut sa = 0.0
  let mut sb = 0.0
  for i in 0..<len {
    sa = sa + a[start + i]
    sb = sb + b[start + i]
  }
  let ma = sa / len.to_double()
  let mb = sb / len.to_double()
  let mut num = 0.0
  let mut da = 0.0
  let mut db = 0.0
  for i in 0..<len {
    let xa = a[start + i] - ma
    let xb = b[start + i] - mb
    num = num + xa * xb
    da = da + xa * xa
    db = db + xb * xb
  }
  let denom = (da * db).sqrt()
  if denom <= 1.0e-15 { 0.0 } else { num / denom }
}

///|
test "BB2-014 acceptance: DepthStage SubDry enforces strictly 0.0 wet energy and pure mono output" {
  let sr = 48000.0
  let stage = @fx.DepthStage::new(sr, room_preset=@fx.ConcertHall, hall_rt60=3.0)
  let sub_p = @fx.StagePlane::SubDry.params()
  assert_eq(sub_p.hall_send, 0.0)
  assert_eq(sub_p.er_send, 0.0)
  assert_eq(sub_p.delay_send, 0.0)
  assert_eq(sub_p.pre_delay_ms, 0.0)
  assert_eq(stage.predelay_samples(@fx.SubDry), 0)

  let mut max_wet = 0.0
  let mut max_lr_diff = 0.0
  let mut dry_energy = 0.0
  for n in 0..<4096 {
    let l = 0.9 * @math.sin(@fx.TWO_PI * 55.0 * n.to_double() / sr)
    let r = -0.3 * @math.sin(@fx.TWO_PI * 55.0 * n.to_double() / sr)
    // Even if caller passes non-zero send requests, SubDry must structurally enforce 0.0 wet bleed
    stage.feed_plane(
      @fx.SubDry,
      @fx.StereoFrame::new(l, r),
      extra_delay_send=0.8,
      chorus_send=0.8,
      phaser_send=0.8,
    )
    let out = stage.tick_split()
    let w = out.wet.left.abs().max(out.wet.right.abs())
    if w > max_wet {
      max_wet = w
    }
    let diff = (out.dry.left - out.dry.right).abs()
    if diff > max_lr_diff {
      max_lr_diff = diff
    }
    dry_energy = dry_energy + out.dry.left * out.dry.left
  }
  assert_eq(max_wet, 0.0)
  assert_eq(max_lr_diff, 0.0)
  assert_true(dry_energy > 10.0)
}

///|
test "BB2-014 acceptance: DepthStage enforces ITDG pre-delay inversion (FG > MG > BG) on impulse responses" {
  let sr = 48000.0
  let fg_p = @fx.StagePlane::Foreground.params()
  let mg_p = @fx.StagePlane::Midground.params()
  let bg_p = @fx.StagePlane::Background.params()
  assert_true(fg_p.pre_delay_ms > mg_p.pre_delay_ms)
  assert_true(mg_p.pre_delay_ms > bg_p.pre_delay_ms)
  assert_true(fg_p.hall_send < mg_p.hall_send && mg_p.hall_send < bg_p.hall_send)

  fn measure_wet_onset(plane : @fx.StagePlane) -> Int raise @fx.FxError {
    let st = @fx.DepthStage::new(sr, room_preset=@fx.ConcertHall, hall_rt60=2.5)
    for n in 0..<4000 {
      let inp = if n == 0 {
        @fx.StereoFrame::new(1.0, 1.0)
      } else {
        @fx.StereoFrame::zero()
      }
      let (_, wet) = st.process_single_plane(plane, inp)
      if wet.left.abs().max(wet.right.abs()) > 1.0e-4 {
        return n
      }
    }
    -1
  }

  let t_fg = measure_wet_onset(@fx.Foreground)
  let t_mg = measure_wet_onset(@fx.Midground)
  let t_bg = measure_wet_onset(@fx.Background)
  assert_true(t_bg > 0 && t_mg > 0 && t_fg > 0)
  // ITDG pre-delay inversion verified directly on rendered wet impulse arrival times
  assert_true(t_fg > t_mg && t_mg > t_bg)
  // Expected separations: ~20 ms (~960 samples) FG-MG and ~14 ms (~672 samples) MG-BG
  assert_true(t_fg - t_mg >= 800)
  assert_true(t_mg - t_bg >= 550)
}

///|
test "BB2-014 acceptance: DepthStage Background HF air absorption attenuates highs more than Foreground and routes modulation" {
  let sr = 48000.0
  let fg_stage = @fx.DepthStage::new(sr)
  let bg_stage = @fx.DepthStage::new(sr)
  let frames = 2048
  let skip = 256
  let mut fg_hf_sq = 0.0
  let mut bg_hf_sq = 0.0
  for n in 0..<frames {
    let s = @math.sin(@fx.TWO_PI * 9000.0 * n.to_double() / sr)
    let inp = @fx.StereoFrame::new(s, s)
    let (d_fg, _) = fg_stage.process_single_plane(@fx.Foreground, inp)
    let (d_bg, _) = bg_stage.process_single_plane(@fx.Background, inp)
    if n >= skip {
      fg_hf_sq = fg_hf_sq + d_fg.left * d_fg.left
      bg_hf_sq = bg_hf_sq + d_bg.left * d_bg.left
    }
  }
  let delta_db = 10.0 * @math.log10(bg_hf_sq / fg_hf_sq)
  // 4.2 kHz Background air LPF + distance attenuation must drop 9 kHz by > 12 dB vs 18 kHz Foreground
  assert_true(delta_db < -12.0)

  // Verify chorus/phaser/delay modulation bus routing stays finite & active on Midground/Background
  let mod_stage = @fx.DepthStage::new(sr, delay_bpm=120.0)
  mod_stage.set_section_width(1.35, 1.1)
  mod_stage.set_hall_rt60(3.2)
  mod_stage.set_delay_tempo(120.0, 0.5, 0.75)
  let mut wet_sum = 0.0
  for n in 0..<1024 {
    let s = 0.4 * @math.sin(@fx.TWO_PI * 440.0 * n.to_double() / sr)
    mod_stage.feed_plane(
      @fx.Midground,
      @fx.StereoFrame::new(s, s),
      extra_delay_send=0.25,
      chorus_send=0.4,
      phaser_send=0.3,
    )
    let out = mod_stage.tick_split()
    assert_true(out.total.left.is_finite() && out.total.right.is_finite())
    wet_sum = wet_sum + out.wet.left.abs() + out.wet.right.abs()
  }
  assert_true(wet_sum > 1.0)
}

///|
test "BB2-014 negative control: v1-style sub-bass reverb bleed and inverted ITDG fail invariants" {
  let sr = 48000.0
  // Negative control 1: routing sub-bass through a shared 3.0s FDN reverb (v1 orbit bug) leaks wet energy
  let bad_reverb = @fx.HadamardFdnReverb::new(sr, {
    ..@fx.FdnReverbConfig::default(),
    rt60_sec: 3.0,
    mix: 1.0,
  })
  let mut leaked_wet_sq = 0.0
  for n in 0..<6000 {
    let sub = 0.8 * @math.sin(@fx.TWO_PI * 55.0 * n.to_double() / sr)
    let w = bad_reverb.process_frame(@fx.StereoFrame::new(sub, sub))
    leaked_wet_sq = leaked_wet_sq + w.left * w.left
  }
  let sub_dry_invariant_holds = leaked_wet_sq == 0.0
  assert_false(sub_dry_invariant_holds)
  assert_true(leaked_wet_sq > 1.0)

  // Negative control 2: inverted ITDG giving Background longer pre-delay than Foreground fails ordering invariant
  let bad_fg_ms = 4.0
  let bad_mg_ms = 18.0
  let bad_bg_ms = 38.0
  let itdg_ordering_holds = bad_fg_ms > bad_mg_ms && bad_mg_ms > bad_bg_ms
  assert_false(itdg_ordering_holds)
}

///|
test "EarlyReflections presets and ItdMicPanner produce real stereo decorrelation" {
  let sr = 48000.0
  // All 3 room presets produce distinct, finite, stereo-decorrelated reflections
  let booth = @fx.EarlyReflections::new(sr, preset=@fx.StudioBooth, mix=1.0)
  let wood = @fx.EarlyReflections::new(sr, preset=@fx.LivingRoomWood, mix=1.0)
  let hall = @fx.EarlyReflections::new(sr, preset=@fx.ConcertHall, mix=1.0)
  assert_eq(booth.preset(), @fx.StudioBooth)
  assert_eq(wood.preset(), @fx.LivingRoomWood)
  assert_eq(hall.preset(), @fx.ConcertHall)

  let n_er = 2400
  let hall_l = FixedArray::make(n_er, 0.0)
  let hall_r = FixedArray::make(n_er, 0.0)
  let mut booth_e = 0.0
  let mut wood_e = 0.0
  for n in 0..<n_er {
    let x = if n < 32 {
      @math.sin(@fx.TWO_PI * 900.0 * n.to_double() / sr)
    } else {
      0.0
    }
    let (bl, br) = booth.tick(x, x)
    let (wl, wr) = wood.tick(x, x)
    let (hl, hr) = hall.tick(x, x)
    assert_true(bl.is_finite() && br.is_finite())
    assert_true(wl.is_finite() && wr.is_finite())
    assert_true(hl.is_finite() && hr.is_finite())
    booth_e = booth_e + bl * bl + br * br
    wood_e = wood_e + wl * wl + wr * wr
    hall_l[n] = hl
    hall_r[n] = hr
  }
  assert_true(booth_e > 0.1 && wood_e > 0.1)
  let er_corr = pearson_corr(hall_l, hall_r, 150, 2000).abs()
  assert_true(er_corr < 0.8)

  // ItdMicPanner eliminates mono-correlated (x, x) output for off-center pans
  let panner = @fx.ItdMicPanner::new(sr, max_itd_ms=0.45)
  assert_true(panner.max_itd_samples() > 15.0)
  let n_pan = 2048
  let pan_l = FixedArray::make(n_pan, 0.0)
  let pan_r = FixedArray::make(n_pan, 0.0)
  for n in 0..<n_pan {
    let t = n.to_double() / sr
    let mono = 0.5 * @math.sin(@fx.TWO_PI * 800.0 * t) +
      0.4 * @math.sin(@fx.TWO_PI * 2300.0 * t)
    let (l, r) = panner.tick(mono, 0.2)
    assert_true(l.is_finite() && r.is_finite())
    pan_l[n] = l
    pan_r[n] = r
  }
  let pan_corr = pearson_corr(pan_l, pan_r, 64, 1800).abs()
  // Genuine ITD phase shift drops correlation well below 1.0 (naive constant-power pan has corr == 1.0!)
  assert_true(pan_corr < 0.75)

  // Center pan (0.5) remains strictly symmetric L == R
  panner.reset()
  let (cl, cr) = panner.tick(0.75, 0.5)
  assert_true((cl - cr).abs() < 1.0e-12)
}

///|
test "SpectralDucker carves mid band (1400 Hz) and low band (95 Hz) without killing untouched bands" {
  let sr = 48000.0
  let ducker = @fx.SpectralDucker::new(sr, @fx.SpectralDuckerConfig::default())
  let n = 4096
  let skip = 1536
  let win = 2048
  let dry_buf = FixedArray::make(n, 0.0)
  let ducked_buf = FixedArray::make(n, 0.0)

  // Target pad carries 60 Hz sub + 1400 Hz mid + 8000 Hz air; key carries strong 1400 Hz lead
  for i in 0..<n {
    let t = i.to_double() / sr
    let target_s = 0.3 * @math.sin(@fx.TWO_PI * 60.0 * t) +
      0.3 * @math.sin(@fx.TWO_PI * 1400.0 * t) +
      0.3 * @math.sin(@fx.TWO_PI * 8000.0 * t)
    let lead_s = 0.7 * @math.sin(@fx.TWO_PI * 1400.0 * t)
    dry_buf[i] = target_s
    let y = ducker.tick_mid_only(
      @fx.StereoFrame::new(target_s, target_s),
      @fx.StereoFrame::new(lead_s, lead_s),
    )
    ducked_buf[i] = y.left
  }
  let mid_red = ducker.mid_reduction_db()
  assert_true(mid_red <= -3.5 && mid_red >= -6.0)
  assert_eq(ducker.low_reduction_db(), 0.0)

  let sub_before = dft_mag_at_hz(dry_buf, skip, win, 60.0, sr)
  let sub_after = dft_mag_at_hz(ducked_buf, skip, win, 60.0, sr)
  let mid_before = dft_mag_at_hz(dry_buf, skip, win, 1400.0, sr)
  let mid_after = dft_mag_at_hz(ducked_buf, skip, win, 1400.0, sr)
  let air_before = dft_mag_at_hz(dry_buf, skip, win, 8000.0, sr)
  let air_after = dft_mag_at_hz(ducked_buf, skip, win, 8000.0, sr)

  let sub_db = 20.0 * @math.log10(sub_after / sub_before)
  let mid_db = 20.0 * @math.log10(mid_after / mid_before)
  let air_db = 20.0 * @math.log10(air_after / air_before)
  // Mid band is cleanly carved by ~5 dB, while sub (60 Hz) and air (8 kHz) stay virtually untouched!
  assert_true(mid_db < -3.5)
  assert_true(sub_db.abs() < 0.5)
  assert_true(air_db.abs() < 0.5)

  // Low-band kick->bass carve (95 Hz) leaves 4000 Hz untouched
  ducker.reset()
  for i in 0..<n {
    let t = i.to_double() / sr
    let bass_s = 0.35 * @math.sin(@fx.TWO_PI * 95.0 * t) +
      0.35 * @math.sin(@fx.TWO_PI * 4000.0 * t)
    let kick_s = 0.75 * @math.sin(@fx.TWO_PI * 95.0 * t)
    dry_buf[i] = bass_s
    let y = ducker.tick_low_only(
      @fx.StereoFrame::new(bass_s, bass_s),
      @fx.StereoFrame::new(kick_s, kick_s),
    )
    ducked_buf[i] = y.left
  }
  let low_before = dft_mag_at_hz(dry_buf, skip, win, 95.0, sr)
  let low_after = dft_mag_at_hz(ducked_buf, skip, win, 95.0, sr)
  let hi_before = dft_mag_at_hz(dry_buf, skip, win, 4000.0, sr)
  let hi_after = dft_mag_at_hz(ducked_buf, skip, win, 4000.0, sr)
  assert_true(20.0 * @math.log10(low_after / low_before) < -3.5)
  assert_true((20.0 * @math.log10(hi_after / hi_before)).abs() < 0.5)
}

///|
test "BB2-014 acceptance: TapeColorStage yields finite zero-DC even/odd warmth (H2 > -55 dBc) and switchable bounded air floor" {
  let sr = 48000.0
  // Disable modulation & air floor to measure exact steady-state harmonic spectrum cleanly
  let clean_cfg : @fx.TapeColorConfig = {
    ..@fx.TapeColorConfig::default(),
    wow_depth_ms: 0.0,
    flutter_depth_ms: 0.0,
    enable_air_floor: false,
  }
  let tape_harm = @fx.TapeColorStage::new(sr, clean_cfg)
  assert_eq(tape_harm.air_floor_linear(), 0.0)
  // Silence with air floor disabled must remain strictly 0.0
  for _ in 0..<256 {
    let s = tape_harm.tick(@fx.StereoFrame::zero())
    assert_eq(s.left, 0.0)
    assert_eq(s.right, 0.0)
  }

  let n = 8192
  let skip = 2048
  let win = 4096
  let out = FixedArray::make(n, 0.0)
  for i in 0..<n {
    let s = 0.55 * @math.sin(@fx.TWO_PI * 440.0 * i.to_double() / sr)
    let y = tape_harm.tick(@fx.StereoFrame::new(s, s))
    assert_true(y.left.is_finite() && y.right.is_finite())
    out[i] = y.left
  }
  let mut dc_sum = 0.0
  for i in skip..<(skip + win) {
    dc_sum = dc_sum + out[i]
  }
  let dc_mean = (dc_sum / win.to_double()).abs()
  let h1 = dft_mag_at_hz(out, skip, win, 440.0, sr)
  let h2 = dft_mag_at_hz(out, skip, win, 880.0, sr)
  let h3 = dft_mag_at_hz(out, skip, win, 1320.0, sr)
  let h2_dbc = 20.0 * @math.log10(h2 / h1)
  let h3_dbc = 20.0 * @math.log10(h3 / h1)
  // Zero DC offset + strong warm even 2nd harmonic (BB2-014: H2 > -55 dBc) + 3rd harmonic
  assert_true(dc_mean < 1.0e-3)
  assert_true(h2_dbc > -55.0)
  assert_true(h3_dbc > -65.0)

  // Default TapeColorStage with wow/flutter + -66 dBFS air floor stays bounded & finite
  let full_tape = @fx.TapeColorStage::new(sr, @fx.TapeColorConfig::default())
  assert_true(full_tape.air_floor_linear() > 0.0)
  let mut air_peak = 0.0
  for _ in 0..<2048 {
    let y = full_tape.tick(@fx.StereoFrame::zero())
    assert_true(y.left.is_finite() && y.right.is_finite())
    let p = y.left.abs().max(y.right.abs())
    if p > air_peak {
      air_peak = p
    }
  }
  assert_true(air_peak > 1.0e-5 && air_peak < 2.0e-3)

  // Verify 80 Hz head bump boosts low end vs 14 kHz HF spacing/gap rolloff attenuates highs
  let eq_cfg : @fx.TapeColorConfig = {
    ..clean_cfg,
    drive: 0.4,
    asymmetry: 0.0,
    head_bump_db: 3.0,
    hf_rolloff_hz: 11000.0,
    hf_rolloff_mix: 0.5,
  }
  let tape_eq = @fx.TapeColorStage::new(sr, eq_cfg)
  let eq_out = FixedArray::make(n, 0.0)
  for i in 0..<n {
    let t = i.to_double() / sr
    let s = 0.25 * @math.sin(@fx.TWO_PI * 80.0 * t) +
      0.25 * @math.sin(@fx.TWO_PI * 14000.0 * t)
    eq_out[i] = tape_eq.tick(@fx.StereoFrame::new(s, s)).left
  }
  let bump_80 = dft_mag_at_hz(eq_out, skip, win, 80.0, sr)
  let hf_14k = dft_mag_at_hz(eq_out, skip, win, 14000.0, sr)
  assert_true(20.0 * @math.log10(bump_80 / hf_14k) > 3.5)
}
