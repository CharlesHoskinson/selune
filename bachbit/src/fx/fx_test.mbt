///|
/// Blackbox acceptance and negative-control test suite for `hoskinson/walzer_mbt/fx`.
/// Covers OpenSpec WM-013 (Orthogonal FDN Reverb Decay and Delay Bounds) and
/// WM-014 (True Peak Lookahead Mastering Limiter Ceiling), plus convolution, modulation,
/// Mid-Side bass-mono imaging, sidechain ducking, and ADAA saturation.

///|
fn compute_rms(buf : FixedArray[Double], start : Int, len : Int) -> Double {
  let mut sum = 0.0
  for i in 0..<len {
    let v = buf[start + i]
    sum = sum + v * v
  }
  (sum / len.to_double()).sqrt()
}

///|
test "WM-013 acceptance: Hadamard FDN reverb and tempo-synced stereo delay decay monotonically with bounded indices" {
  let sr = 48000.0
  let rev_cfg : @fx.FdnReverbConfig = {
    ..@fx.FdnReverbConfig::default(),
    rt60_sec: 1.6,
    damping_hz: 6000.0,
    mix: 1.0,
    pre_delay_sec: 0.01,
  }
  let rev = @fx.HadamardFdnReverb::new(sr, rev_cfg)
  for line in 0..<8 {
    let g = rev.line_gain(line)
    assert_true(g > 0.0 && g < 1.0)
  }
  let del = @fx.StereoDelay::new(sr, @fx.StereoDelayConfig::default())
  del.set_tempo_sync(120.0, 0.5, 0.75)
  del.set_feedback(0.45, 0.25)
  del.set_mix(0.4)

  // Excite with impulse and run 96000 frames (2.0 seconds @ 48 kHz)
  let total = 96000
  let out_l = FixedArray::make(total, 0.0)
  let out_r = FixedArray::make(total, 0.0)
  for n in 0..<total {
    let inp = if n == 0 {
      @fx.StereoFrame::new(1.0, 0.85)
    } else {
      @fx.StereoFrame::zero()
    }
    let delayed = del.process_frame(inp)
    let wet = rev.process_frame(delayed)
    assert_true(wet.left.is_finite() && wet.right.is_finite())
    if (n & 1023) == 0 {
      assert_true(rev.all_indices_in_bounds())
      let (wl, cl, wr, cr) = del.ring_cursors()
      assert_true(wl >= 0 && wl < cl && wr >= 0 && wr < cr)
    }
    out_l[n] = wet.left
    out_r[n] = wet.right
  }
  assert_true(rev.all_indices_in_bounds())
  // Measure 0.5-second (24000-frame) windows across the 2.0s render: late tail must decay strictly
  let w0 = compute_rms(out_l, 0, 24000)
  let w1 = compute_rms(out_l, 24000, 24000)
  let w2 = compute_rms(out_l, 48000, 24000)
  let w3 = compute_rms(out_l, 72000, 24000)
  assert_true(w0 > 1.0e-4)
  assert_true(w1 < w0)
  assert_true(w2 < w1)
  assert_true(w3 < w2)
  // Stereo decorrelation: L and R should differ meaningfully
  let mut diff_energy = 0.0
  for n in 2000..<12000 {
    let d = out_l[n] - out_r[n]
    diff_energy = diff_energy + d * d
  }
  assert_true(diff_energy > 1.0e-5)
}

///|
test "WM-013 negative control: spectral radius > 1.0 feedback matrix causes growing tail energy" {
  let sr = 48000.0
  let rev_cfg : @fx.FdnReverbConfig = {
    ..@fx.FdnReverbConfig::default(),
    rt60_sec: 4.0,
    damping_hz: 18000.0,
    mix: 1.0,
    pre_delay_sec: 0.0,
    mod_depth_samples: 0.0,
  }
  let rev = @fx.HadamardFdnReverb::new(sr, rev_cfg)
  // Normalized Hadamard scale is 1/sqrt(8) ~= 0.35355; 0.43 pushes spectral radius > 1.21
  let unstable_scale = 0.43
  let total = 72000 // Three 0.5s windows (24000 frames each)
  let out_l = FixedArray::make(total, 0.0)
  for n in 0..<total {
    let inp = if n == 0 {
      @fx.StereoFrame::new(0.1, 0.1)
    } else {
      @fx.StereoFrame::zero()
    }
    let y = rev.process_frame_with_matrix_scale(inp, unstable_scale)
    out_l[n] = y.left
  }
  let w0 = compute_rms(out_l, 0, 24000)
  let w1 = compute_rms(out_l, 24000, 24000)
  let w2 = compute_rms(out_l, 48000, 24000)
  // Negative control proves the monotonic decay assertion detects instability
  let decayed_monotonically = w1 < w0 && w2 < w1
  assert_false(decayed_monotonically)
  assert_true(w2 > w1 && w1 > w0)
}

///|
test "WM-014 acceptance: 4x true-peak lookahead mastering limiter holds +6 dBFS multitone and transients <= -1.0 dBFS" {
  let sr = 48000.0
  let cfg : @fx.MasterBusConfig = {
    ..@fx.MasterBusConfig::default(),
    ceiling_dbfs: -1.0,
    lookahead_ms: 3.0,
    hold_ms: 2.0,
    release_ms: 50.0,
    sat_drive: 1.3,
    sat_mix: 0.2,
    enable_compressor: true,
    limiter_mode: @fx.TruePeakBrickwall,
  }
  let bus = @fx.MasterBus::new(sr, cfg)
  let ceiling = bus.ceiling_linear()
  // -1.0 dBFS ~= 0.8912509 -> verify ceiling <= 0.8913
  assert_true(ceiling > 0.891 && ceiling < 0.8913)
  let frames = 8192
  let warmup = bus.latency_samples() + 32
  let out_l = FixedArray::make(frames, 0.0)
  let out_r = FixedArray::make(frames, 0.0)
  let hot_gain = @fx.dbfs_to_linear(6.0) // +6 dBFS (~2.0)
  let mut max_sample = 0.0
  for n in 0..<frames {
    let t = n.to_double() / sr
    // Hot multitone + 45-deg Nyquist/4 component + periodic transient impulses
    let multitone = 0.45 * @math.sin(@fx.TWO_PI * 110.0 * t) +
      0.35 * @math.sin(@fx.TWO_PI * 1000.0 * t) +
      0.40 * @math.sin(0.5 * @math.PI * n.to_double() + 0.25 * @math.PI)
    let transient = if n % 1024 == 256 { 1.4 } else { 0.0 }
    let xl = hot_gain * (multitone + transient)
    let xr = hot_gain * (multitone * 0.9 - transient)
    let y = bus.process_frame(@fx.StereoFrame::new(xl, xr))
    assert_true(y.left.is_finite() && y.right.is_finite())
    out_l[n] = y.left
    out_r[n] = y.right
    if n >= warmup {
      let s = y.left.abs().max(y.right.abs())
      if s > max_sample {
        max_sample = s
      }
    }
  }
  let tp_l = @fx.measure_true_peak_4x_from(out_l, warmup)
  let tp_r = @fx.measure_true_peak_4x_from(out_r, warmup)
  let max_tp = tp_l.max(tp_r)
  // Both sample peaks and 4x oversampled true peaks must remain <= -1.0 dBFS linear ceiling
  assert_true(max_sample <= 0.8913)
  assert_true(max_sample <= ceiling + 1.0e-9)
  assert_true(max_tp <= 0.8913)
  assert_true(max_tp <= ceiling + 1.0e-6)
  // Ensure signal was not muted
  assert_true(max_sample > 0.5)
}

///|
test "WM-014 negative control: non-lookahead hard clipper exceeds ceiling on 45-deg Nyquist/4 inter-sample peaks" {
  let sr = 48000.0
  let ceiling_dbfs = -1.0
  let ceiling_lin = @fx.dbfs_to_linear(ceiling_dbfs)
  let clip_cfg : @fx.MasterBusConfig = {
    ..@fx.MasterBusConfig::default(),
    sat_mix: 0.0,
    enable_compressor: false,
    limiter_mode: @fx.HardClipNonLookahead,
    ceiling_dbfs,
  }
  let clipper = @fx.MasterBus::new(sr, clip_cfg)
  // 45-deg shifted Nyquist/4 sine wave scaled so sample peaks sit at exact ceiling_lin:
  // x[n] = (ceiling_lin / sin(pi/4)) * sin(pi/2 * n + pi/4) => sample peak == ceiling_lin,
  // but true inter-sample peak is sqrt(2) * ceiling_lin (+3.01 dB overshoot)!
  let amp = ceiling_lin / @math.sin(0.25 * @math.PI)
  let frames = 1024
  let clip_out = FixedArray::make(frames, 0.0)
  let mut clip_sample_max = 0.0
  for n in 0..<frames {
    let s = amp * @math.sin(0.5 * @math.PI * n.to_double() + 0.25 * @math.PI)
    let y = clipper.process_frame(@fx.StereoFrame::new(s, s))
    clip_out[n] = y.left
    if y.left.abs() > clip_sample_max {
      clip_sample_max = y.left.abs()
    }
  }
  let clip_tp = @fx.measure_true_peak_4x(clip_out)
  // Sample peak is clipped at ceiling, yet 4x true peak significantly overshoots ceiling (> +2.5 dB)!
  assert_true(clip_sample_max <= ceiling_lin + 1.0e-9)
  assert_true(clip_tp > ceiling_lin * 1.35)

  // Contrast: TruePeakBrickwall mode on the identical 45-deg Nyquist/4 input stays <= ceiling!
  let brick_cfg : @fx.MasterBusConfig = {
    ..clip_cfg,
    limiter_mode: @fx.TruePeakBrickwall,
  }
  let brick = @fx.MasterBus::new(sr, brick_cfg)
  let brick_frames = 2048
  let warmup = brick.latency_samples() + 32
  let brick_out = FixedArray::make(brick_frames, 0.0)
  for n in 0..<brick_frames {
    let s = amp * @math.sin(0.5 * @math.PI * n.to_double() + 0.25 * @math.PI)
    let y = brick.process_frame(@fx.StereoFrame::new(s, s))
    brick_out[n] = y.left
  }
  let brick_tp = @fx.measure_true_peak_4x_from(brick_out, warmup)
  assert_true(brick_tp <= ceiling_lin + 1.0e-6)
  assert_true(brick_tp > ceiling_lin * 0.9)
}

///|
test "PartitionedConvolver matches direct time-domain convolution within 1e-6 and swaps IRs click-free" {
  let block_size = 64
  let ir_len = 230 // Spans 4 non-aligned partitions
  let ir_l = FixedArray::make(ir_len, 0.0)
  let ir_r = FixedArray::make(ir_len, 0.0)
  for k in 0..<ir_len {
    let env = @math.exp(-k.to_double() / 45.0)
    ir_l[k] = env * @math.cos(0.37 * k.to_double())
    ir_r[k] = env * @math.sin(0.53 * k.to_double() + 0.4)
  }
  let conv = @fx.PartitionedConvolver::new(block_size, ir_l, ir_r)
  assert_eq(conv.num_partitions(), 4)
  assert_eq(conv.latency_samples(), 0)

  let blocks = 8
  let total = blocks * block_size
  let sig_l = FixedArray::make(total, 0.0)
  let sig_r = FixedArray::make(total, 0.0)
  for n in 0..<total {
    sig_l[n] = @math.sin(0.11 * n.to_double()) + 0.4 * @math.cos(0.47 * n.to_double())
    sig_r[n] = @math.cos(0.19 * n.to_double()) - 0.3 * @math.sin(0.61 * n.to_double())
  }
  let ref_l = @fx.direct_convolve(sig_l, ir_l)
  let ref_r = @fx.direct_convolve(sig_r, ir_r)

  let in_l = FixedArray::make(block_size, 0.0)
  let in_r = FixedArray::make(block_size, 0.0)
  let out_l = FixedArray::make(block_size, 0.0)
  let out_r = FixedArray::make(block_size, 0.0)
  let mut max_err = 0.0
  for blk in 0..<blocks {
    let base = blk * block_size
    for k in 0..<block_size {
      in_l[k] = sig_l[base + k]
      in_r[k] = sig_r[base + k]
    }
    conv.process_block(in_l, in_r, out_l, out_r)
    for k in 0..<block_size {
      let el = (out_l[k] - ref_l[base + k]).abs()
      let er = (out_r[k] - ref_r[base + k]).abs()
      if el > max_err {
        max_err = el
      }
      if er > max_err {
        max_err = er
      }
    }
  }
  assert_true(max_err < 1.0e-6)

  // Click-free 1-block crossfade on IR swap (swap DC +1.0 IR to DC -1.0 IR on constant input)
  let ir_pos = FixedArray::make(64, 0.0)
  let ir_neg = FixedArray::make(64, 0.0)
  ir_pos[0] = 1.0
  ir_neg[0] = -1.0
  let swap_conv = @fx.PartitionedConvolver::new(64, ir_pos, ir_pos)
  for k in 0..<64 {
    in_l[k] = 1.0
    in_r[k] = 1.0
  }
  swap_conv.process_block(in_l, in_r, out_l, out_r)
  assert_true((out_l[63] - 1.0).abs() < 1.0e-9)
  let prev_last = out_l[63]
  swap_conv.swap_ir(ir_neg, ir_neg)
  swap_conv.process_block(in_l, in_r, out_l, out_r)
  // Step jump across swap boundary and every sample inside crossfade block must be tiny (<= 2/64 + eps)
  let mut max_step = (out_l[0] - prev_last).abs()
  for k in 1..<64 {
    let step = (out_l[k] - out_l[k - 1]).abs()
    if step > max_step {
      max_step = step
    }
  }
  assert_true(max_step < 0.04)
  assert_true((out_l[63] - -1.0).abs() < 1.0e-9)
}

///|
test "MidSideImager bass-mono crossover attenuates low-frequency Side energy while preserving high-band Side" {
  let sr = 48000.0
  let imager = @fx.MidSideImager::new(sr, width=1.0, bass_mono_hz=180.0)
  let frames = 4096
  let skip = 1024
  // Pure Side low-frequency tone at 50 Hz (well below 180 Hz bass-mono crossover)
  let mut low_side_in_sq = 0.0
  let mut low_side_out_sq = 0.0
  for n in 0..<frames {
    let s = @math.sin(@fx.TWO_PI * 50.0 * n.to_double() / sr)
    let y = imager.process_frame(@fx.StereoFrame::new(s, -s))
    if n >= skip {
      let side_out = 0.5 * (y.left - y.right)
      low_side_in_sq = low_side_in_sq + s * s
      low_side_out_sq = low_side_out_sq + side_out * side_out
    }
  }
  let low_ratio_db = 10.0 * @math.log10(low_side_out_sq / low_side_in_sq)
  // 4th-order LR4 at 50 Hz vs 180 Hz gives > 35 dB attenuation of Side energy
  assert_true(low_ratio_db < -30.0)

  // Pure Side high-frequency tone at 2400 Hz (well above 180 Hz crossover) should pass near 0 dB
  imager.reset()
  let mut hi_side_in_sq = 0.0
  let mut hi_side_out_sq = 0.0
  for n in 0..<frames {
    let s = @math.sin(@fx.TWO_PI * 2400.0 * n.to_double() / sr)
    let y = imager.process_frame(@fx.StereoFrame::new(s, -s))
    if n >= skip {
      let side_out = 0.5 * (y.left - y.right)
      hi_side_in_sq = hi_side_in_sq + s * s
      hi_side_out_sq = hi_side_out_sq + side_out * side_out
    }
  }
  let hi_ratio_db = 10.0 * @math.log10(hi_side_out_sq / hi_side_in_sq)
  assert_true(hi_ratio_db > -0.5 && hi_ratio_db < 0.5)
}

///|
test "BbdChorus, StereoPhaser (4 & 6 stage), SidechainDucker, and AdaaSaturator stay finite and well-behaved" {
  let sr = 48000.0
  let chorus = @fx.BbdChorus::new(sr, @fx.BbdChorusConfig::default())
  let phaser4 = @fx.StereoPhaser::new(sr, @fx.StereoPhaserConfig::default())
  let phaser6 = @fx.StereoPhaser::new(
    sr,
    { ..@fx.StereoPhaserConfig::default(), stages: 6 },
  )
  assert_eq(phaser4.stages(), 4)
  assert_eq(phaser6.stages(), 6)
  let ducker = @fx.SidechainDucker::new(sr)
  let sat = @fx.AdaaSaturator::new(sr, drive=4.0, mix=1.0)

  // Mono input into BbdChorus should widen into distinct L/R stereo channels
  let mut chorus_stereo_diff = 0.0
  let mut phaser_stereo_diff = 0.0
  for n in 0..<2400 {
    let mono = 0.6 * @math.sin(@fx.TWO_PI * 330.0 * n.to_double() / sr)
    let c = chorus.process_frame(@fx.StereoFrame::new(mono, mono))
    let p4 = phaser4.process_frame(@fx.StereoFrame::new(mono, mono))
    let p6 = phaser6.process_frame(@fx.StereoFrame::new(mono, mono))
    assert_true(c.left.is_finite() && c.right.is_finite())
    assert_true(p4.left.is_finite() && p4.right.is_finite())
    assert_true(p6.left.is_finite() && p6.right.is_finite())
    if n >= 800 {
      chorus_stereo_diff = chorus_stereo_diff + (c.left - c.right).abs()
      phaser_stereo_diff = phaser_stereo_diff + (p4.left - p4.right).abs()
    }
  }
  assert_true(chorus_stereo_diff > 5.0)
  assert_true(phaser_stereo_diff > 1.0)

  // SidechainDucker dips smoothly to floor 0.2 and recovers cleanly to 1.0
  ducker.trigger(0.8, 0.01, 0.05)
  let mut min_g = 1.0
  let mut last_g = 0.0
  for _ in 0..<3200 {
    let g = ducker.tick_gain()
    assert_true(g >= 0.199999 && g <= 1.000001)
    if g < min_g {
      min_g = g
    }
    last_g = g
  }
  assert_true((min_g - 0.2).abs() < 1.0e-5)
  assert_true((last_g - 1.0).abs() < 1.0e-9)

  // AdaaSaturator tolerance guard handles identical consecutive samples without NaN/Inf
  let s1 = sat.process_frame(@fx.StereoFrame::new(0.5, -0.5))
  let s2 = sat.process_frame(@fx.StereoFrame::new(0.5, -0.5))
  let s3 = sat.process_frame(@fx.StereoFrame::new(50.0, -50.0))
  assert_true(s1.left.is_finite() && s2.left.is_finite() && s3.left.is_finite())
  assert_true(s1.right.is_finite() && s2.right.is_finite() && s3.right.is_finite())
}

///|
test "PartitionedConvolver expanding IR swap preserves FDL history and invalid configs raise typed FxError" {
  // Expand from 1-partition IR (32 samples) to 3-partition IR (160 samples) mid-stream
  let ir_short = FixedArray::make(32, 0.0)
  ir_short[0] = 1.0
  let ir_long = FixedArray::make(160, 0.0)
  ir_long[0] = 0.5
  ir_long[128] = 0.25
  let conv = @fx.PartitionedConvolver::new(64, ir_short, ir_short)
  assert_eq(conv.num_partitions(), 1)
  let in_l = FixedArray::make(64, 1.0)
  let in_r = FixedArray::make(64, 1.0)
  let out_l = FixedArray::make(64, 0.0)
  let out_r = FixedArray::make(64, 0.0)
  conv.process_block(in_l, in_r, out_l, out_r)
  conv.process_block(in_l, in_r, out_l, out_r)
  conv.swap_ir(ir_long, ir_long)
  assert_eq(conv.num_partitions(), 3)
  conv.process_block(in_l, in_r, out_l, out_r)
  // After crossfade block finishes, next block reflects full 0.5 + 0.25 = 0.75 DC sum from preserved FDL
  conv.process_block(in_l, in_r, out_l, out_r)
  assert_true((out_l[63] - 0.75).abs() < 1.0e-9)

  // Typed FxError validation checks
  let bad_sr : Result[@fx.HadamardFdnReverb, @fx.FxError] = Ok(
    @fx.HadamardFdnReverb::new(-48000.0, @fx.FdnReverbConfig::default()),
  ) catch {
    e => Err(e)
  }
  assert_true(bad_sr is Err(@fx.InvalidSampleRate(..)))
  let empty_ir : FixedArray[Double] = []
  let bad_ir : Result[@fx.PartitionedConvolver, @fx.FxError] = Ok(
    @fx.PartitionedConvolver::new(64, empty_ir, empty_ir),
  ) catch {
    e => Err(e)
  }
  assert_true(bad_ir is Err(@fx.EmptyImpulseResponse))
  let bad_dl : Result[@fx.DelayLine, @fx.FxError] = Ok(@fx.DelayLine::new(0)) catch {
    e => Err(e)
  }
  assert_true(bad_dl is Err(@fx.InvalidBufferSize(..)))
}
