///|
/// WM-021 Acceptance: multi-axis key/velocity/round-robin selection and equal-power crossfade gains.
test "WM-021 acceptance: multi-zone key velocity crossfade and round robin" {
  // Two complementary crossfaded velocity layers on C4..C5, plus 2x round-robin on soft layer.
  let soft_rr1 = @samples.SampleZone::new(
    "piano_soft_rr1",
    60,
    72,
    vel_lo=0,
    vel_hi=80,
    xfout_lo=50,
    xfout_hi=80,
    seq_pos=1,
    seq_len=2,
    root_midi=60.0,
  )
  let soft_rr2 = @samples.SampleZone::new(
    "piano_soft_rr2",
    60,
    72,
    vel_lo=0,
    vel_hi=80,
    xfout_lo=50,
    xfout_hi=80,
    seq_pos=2,
    seq_len=2,
    root_midi=60.0,
  )
  let hard = @samples.SampleZone::new(
    "piano_hard",
    60,
    72,
    vel_lo=50,
    vel_hi=127,
    xfin_lo=50,
    xfin_hi=80,
    seq_pos=1,
    seq_len=1,
    root_midi=60.0,
    fine_tune_cents=0.0,
  )
  let inst = @samples.SampleInstrument::new("grand_piano", [
    soft_rr1, soft_rr2, hard,
  ])
  // Velocity 65 is exact midpoint of [50, 80]: both soft_rr1 and hard must match with equal-power gains.
  let m0 = inst.match_zones(72.0, 65, 0)
  assert_eq(m0.length(), 2)
  assert_eq(m0[0].zone.asset_id, "piano_soft_rr1")
  assert_eq(m0[1].zone.asset_id, "piano_hard")
  let power_sum = m0[0].crossfade_gain * m0[0].crossfade_gain +
    m0[1].crossfade_gain * m0[1].crossfade_gain
  assert_true((power_sum - 1.0).abs() < 1.0e-9)
  assert_true((m0[0].crossfade_gain - 0.7071067811865476).abs() < 1.0e-6)
  // +12 semitones above root 60 => exact pitch ratio 2.0.
  assert_true((m0[0].pitch_ratio - 2.0).abs() < 1.0e-9)

  // Next round-robin step (rr_step = 1) selects piano_soft_rr2 + piano_hard.
  let m1 = inst.match_zones(72.0, 65, 1)
  assert_eq(m1.length(), 2)
  assert_eq(m1[0].zone.asset_id, "piano_soft_rr2")
  assert_eq(m1[1].zone.asset_id, "piano_hard")

  // Stacked full-overlap zones (fixing Walzer's unreachable warmPad zone 1 bug) both fire with unity power.
  let pad_a = @samples.SampleZone::new("warmPad_layer0", 0, 108, root_midi=84.0)
  let pad_b = @samples.SampleZone::new("warmPad_layer1", 0, 108, root_midi=84.0)
  let pad_inst = @samples.SampleInstrument::new("warmPad", [pad_a, pad_b])
  let pad_m = pad_inst.match_zones(60.0, 100, 0)
  assert_eq(pad_m.length(), 2)
  let pad_pow = pad_m[0].crossfade_gain * pad_m[0].crossfade_gain +
    pad_m[1].crossfade_gain * pad_m[1].crossfade_gain
  assert_true((pad_pow - 1.0).abs() < 1.0e-9)
}

///|
/// Helper: builds a periodic sine sample with exact integer cycles over [loop_start, loop_end).
fn make_periodic_sine_loop(
  sr : Int,
  total_frames : Int,
  loop_start : Int,
  loop_len : Int,
  cycles_in_loop : Int,
) -> @samples.AudioSample {
  let data = FixedArray::make(total_frames, 0.0)
  let omega = 6.28318530717958647692 *
    cycles_in_loop.to_double() /
    loop_len.to_double()
  for i in 0..<total_frames {
    data[i] = @math.sin(omega * (i - loop_start).to_double())
  }
  @samples.AudioSample::mono(sr, data).with_loop(
    loop_start,
    loop_start + loop_len,
  )
}

///|
/// WM-021 Acceptance: loop-wrapped windowed-sinc resampling at +12 semitones preserves periodicity across wrap boundary.
test "WM-021 acceptance: loop wrapped windowed sinc at +12 semitones has no splice spike" {
  let loop_start = 64
  let loop_len = 128
  let loop_end = loop_start + loop_len
  let cycles = 11
  // Note: frames after loop_end intentionally contain a sharp step (+1.0) to prove
  // taps truly wrap modulo loop_len instead of bleeding past loop_end!
  let base = make_periodic_sine_loop(48000, 256, loop_start, loop_len, cycles)
  for i in loop_end..<256 {
    base.left[i] = 1.0
  }
  let resampler = @samples.Resampler::new(
    2.0,
    mode=@samples.Adaptive,
    loop_mode=@samples.SustainLoop,
    loop_start=loop_start,
    loop_end=loop_end,
  )
  // Start inside the sustain loop at a fractional phase so rate=2.0 hits [loop_end - 1, loop_end) on every wrap.
  let init_frac = 1.37
  resampler.seek(loop_start.to_double() + init_frac)
  let out_l = FixedArray::make(320, 0.0)
  let out_r = FixedArray::make(320, 0.0)
  let got = resampler.render_block(base, out_l, out_r, 320)
  assert_eq(got, 320)
  let omega_in = 6.28318530717958647692 *
    cycles.to_double() /
    loop_len.to_double()
  let mut max_err = 0.0
  for i in 0..<320 {
    let expected = @math.sin(omega_in * (init_frac + 2.0 * i.to_double()))
    let err = (out_l[i] - expected).abs()
    if err > max_err {
      max_err = err
    }
  }
  // Exact loop-wrapped Kaiser-sinc at +12 semitones matches ideal doubled-frequency sine cleanly!
  assert_true(max_err < 0.01)
}

///|
/// WM-021 Negative Control: naive resampler that clamps tap indices at loop_end fails discontinuity tolerance.
test "WM-021 negative control: naive clamped taps create wrap discontinuity spike" {
  let loop_start = 64
  let loop_len = 128
  let loop_end = loop_start + loop_len
  let cycles = 11
  let base = make_periodic_sine_loop(48000, 256, loop_start, loop_len, cycles)
  // Evaluate naive clamped windowed-sinc (wrap_loop = false, clamping at loop_end - 1) on truncated loop slice.
  let slice = FixedArray::make(loop_end, 0.0)
  for i in 0..<loop_end {
    slice[i] = base.left[i]
  }
  let omega_in = 6.28318530717958647692 *
    cycles.to_double() /
    loop_len.to_double()
  let init_frac = 1.37
  let mut naive_max_err = 0.0
  let mut pos = loop_start.to_double() + init_frac
  for i in 0..<128 {
    let y_naive = @samples.eval_windowed_sinc(
      slice,
      pos,
      2.0,
      loop_start,
      loop_end,
      false,
    )
    let expected = @math.sin(omega_in * (init_frac + 2.0 * i.to_double()))
    let err = (y_naive - expected).abs()
    if err > naive_max_err {
      naive_max_err = err
    }
    pos = pos + 2.0
    if pos >= loop_end.to_double() {
      pos = pos - loop_len.to_double()
    }
  }
  // Clamped taps produce a severe splice error (> 0.15), failing the 0.01 discontinuity tolerance!
  assert_true(naive_max_err > 0.15)
}

///|
/// One-shot end-fade regression test (fixes Walzer voice.rs:1821-1828 negative terminal sample bug).
test "one-shot end-fade is strictly non-negative across terminal frame" {
  let ones = FixedArray::make(128, 1.0)
  let sample = @samples.AudioSample::mono(48000, ones)
  let resampler = @samples.Resampler::new(
    2.5,
    mode=@samples.Hermite4,
    loop_mode=@samples.OneShot,
    fade_frames=8.0,
  )
  let out_l = FixedArray::make(128, 0.0)
  let out_r = FixedArray::make(128, 0.0)
  let n = resampler.render_block(sample, out_l, out_r, 128)
  assert_true(n > 0 && n < 128)
  for i in 0..<n {
    assert_true(out_l[i] >= 0.0 && out_l[i] <= 1.0001)
  }
}

///|
/// WM-022 Acceptance: missing drum, bass, piano, pad, bell, and plucked assets route to non-silent procedural fallbacks.
test "WM-022 acceptance: zero-dep procedural fallback renders non-silent class audio" {
  let reg = @samples.SampleRegistry::new()
  let cases : Array[(String, @samples.FallbackClass, Double)] = [
    ("uzu/bd/0", @samples.DrumKick, 36.0),
    ("sp-sn-dolf", @samples.DrumSnare, 38.0),
    ("uzu/hh/0", @samples.DrumHat, 42.0),
    ("gm_acoustic_bass", @samples.Bass, 40.0),
    ("grand_piano", @samples.Piano, 60.0),
    ("warmPad", @samples.Pad, 64.0),
    ("tubularBells", @samples.Bell, 72.0),
    ("concert_harp", @samples.Plucked, 67.0),
  ]
  for item in cases {
    let (name, expected_cls, note) = item
    assert_eq(@samples.classify_asset(name), expected_cls)
    match reg.resolve_event(name, note, 100) {
      @samples.ProceduralFallback(cls~, freq_hz~, missing_asset~) => {
        assert_eq(cls, expected_cls)
        assert_eq(missing_asset, name)
        let audio = @samples.render_fallback_sample(cls, freq_hz, 0.35, 48000)
        assert_true(audio.rms() > 0.02)
        assert_true(audio.peak() <= 0.96)
      }
      @samples.SampleLayers(_) => assert_true(false)
    }
  }
}

///|
/// WM-022 Negative Control: silently dropping an unloaded asset to zeros fails non-silent RMS assertion.
test "WM-022 negative control: silent zero drop fails non-silent RMS check" {
  let dropped_silent = @samples.AudioSample::mono(
    48000,
    FixedArray::make(4800, 0.0),
  )
  let non_silent_threshold = 0.01
  assert_true(dropped_silent.rms() < non_silent_threshold)
  assert_eq(dropped_silent.rms(), 0.0)
}

///|
/// WM-022 Acceptance: ITU-R BS.1770-4 meter measures -18 dBFS 1 kHz stereo reference tone within 0.2 LU of -18.0 LUFS + 4x True Peak.
test "WM-022 acceptance: BS.1770-4 meter measures -18 dBFS 1 kHz stereo tone and 4x true peak" {
  // Check both 48 kHz and 44.1 kHz sample rates.
  let rates : Array[Int] = [48000, 44100]
  let amp = @math.pow(10.0, -18.0 / 20.0)
  for sr in rates {
    let frames = sr * 2
    let left = FixedArray::make(frames, 0.0)
    let right = FixedArray::make(frames, 0.0)
    let omega = 6.28318530717958647692 * 1000.0 / sr.to_double()
    for i in 0..<frames {
      let v = amp * @math.sin(omega * i.to_double())
      left[i] = v
      right[i] = v
    }
    let tone = @samples.AudioSample::stereo(sr, left, right)
    let rep = @samples.measure_loudness(tone)
    assert_true((rep.integrated_lufs - -18.0).abs() < 0.2)
    assert_true((rep.true_peak_dbtp - -18.0).abs() < 0.1)
    assert_true(rep.gated_blocks >= 16)
  }

  // Inter-sample True Peak test: Fs/4 sine sampled at pi/4 + k*pi/2 has sample peak 0.7071 (-3.01 dBFS)
  // but true continuous inter-sample peak 1.0 (0.0 dBTP).
  let n_tp = 4800
  let tp_l = FixedArray::make(n_tp, 0.0)
  let tp_r = FixedArray::make(n_tp, 0.0)
  for i in 0..<n_tp {
    let v = @math.sin(1.57079632679489661923 * i.to_double() + 0.78539816339744830962)
    tp_l[i] = v
    tp_r[i] = v
  }
  let tp_rep = @samples.measure_loudness(@samples.AudioSample::stereo(48000, tp_l, tp_r))
  assert_true(tp_rep.sample_peak_dbfs < -2.9)
  assert_true(tp_rep.true_peak_dbtp > -0.2)
  assert_true(tp_rep.true_peak_dbtp > tp_rep.sample_peak_dbfs + 2.5)

  // Absolute gating: pure silence yields -inf LUFS (never NaN).
  let silent = @samples.AudioSample::stereo(
    48000,
    FixedArray::make(48000, 0.0),
    FixedArray::make(48000, 0.0),
  )
  let silent_rep = @samples.measure_loudness(silent)
  assert_eq(silent_rep.gated_blocks, 0)
  assert_true(silent_rep.integrated_lufs == @double.neg_infinity)
}

///|
/// Pure-MoonBit WAV PCM16 + smpl loop & Float32 round-trip + negative corruption controls.
test "WAV PCM16 and Float32 codec round-trip and malformed stream refusal" {
  let n = 128
  let l = FixedArray::make(n, 0.0)
  let r = FixedArray::make(n, 0.0)
  for i in 0..<n {
    l[i] = ((i - 64).to_double() / 128.0)
    r[i] = -l[i]
  }
  let orig = @samples.AudioSample::stereo(44100, l, r)
    .with_loop(16, 112)
    .with_root(64.0)
  let wav16 = @samples.encode_wav_pcm16(orig)
  let dec16 = @samples.decode_wav(wav16)
  assert_eq(dec16.sample_rate, 44100)
  assert_eq(dec16.channels, 2)
  assert_eq(dec16.frames, n)
  assert_eq(dec16.loop_start, Some(16))
  assert_eq(dec16.loop_end, Some(112))
  assert_eq(dec16.root_midi, Some(64.0))
  for i in 0..<n {
    assert_true((dec16.left[i] - orig.left[i]).abs() < 1.0 / 32768.0)
  }

  let wav32 = @samples.encode_wav_f32(orig)
  let dec32 = @samples.decode_wav(wav32)
  assert_eq(dec32.frames, n)
  for i in 0..<n {
    assert_true((dec32.left[i] - orig.left[i]).abs() < 1.0e-6)
  }

  // Negative control 1: bad magic rejected with InvalidMagic.
  let mut got_bad_magic = false
  try {
    let _ = @samples.decode_wav(b"NOT_A_WAV_FILE_AT_ALL")
  } catch {
    @samples.InvalidMagic(_) => got_bad_magic = true
    _ => ()
  }
  assert_true(got_bad_magic)

  // Negative control 2: truncated WAV rejected with TruncatedStream.
  let trunc = FixedArray::make(24, b'\x00')
  for i in 0..<24 {
    trunc[i] = wav16[i]
  }
  let mut got_trunc = false
  try {
    let _ = @samples.decode_wav(Bytes::from_array(trunc))
  } catch {
    @samples.TruncatedStream(_) => got_trunc = true
    @samples.UnsupportedFormat(_) => got_trunc = true
    _ => ()
  }
  assert_true(got_trunc)
}

///|
/// Pure-MoonBit RFC 9639 FLAC lossless round-trip + CRC-8 / CRC-16 corruption refusal.
test "RFC 9639 FLAC codec bit-exact round-trip and CRC-8/CRC-16 corruption refusal" {
  let n = 64
  let l = FixedArray::make(n, 0.0)
  let r = FixedArray::make(n, 0.0)
  for i in 0..<n {
    // Exact PCM16 representable fractions k / 32768.0
    l[i] = ((i * 257 - 8192).to_double()) / 32768.0
    r[i] = ((4096 - i * 131).to_double()) / 32768.0
  }
  let orig = @samples.AudioSample::stereo(48000, l, r)
  let encoded = @samples.encode_flac_pcm16(orig)
  let info = @samples.parse_flac_streaminfo(encoded)
  assert_eq(info.sample_rate, 48000)
  assert_eq(info.channels, 2)
  assert_eq(info.bits_per_sample, 16)
  assert_eq(info.total_samples, 64L)

  let decoded = @samples.decode_flac(encoded)
  assert_eq(decoded.frames, n)
  for i in 0..<n {
    assert_eq(decoded.left[i], orig.left[i])
    match (decoded.right, orig.right) {
      (Some(dr), Some(orr)) => assert_eq(dr[i], orr[i])
      _ => assert_true(false)
    }
  }

  // Negative control 1: flip 1 bit in frame header CRC-8 byte (offset first_frame_offset + 7).
  let bad_crc8_arr = FixedArray::make(encoded.length(), b'\x00')
  for i in 0..<encoded.length() {
    bad_crc8_arr[i] = encoded[i]
  }
  let crc8_pos = info.first_frame_offset + 7
  bad_crc8_arr[crc8_pos] = (bad_crc8_arr[crc8_pos].to_int() ^ 0x01).to_byte()
  let mut caught_crc8 = false
  try {
    let _ = @samples.decode_flac(Bytes::from_array(bad_crc8_arr))
  } catch {
    @samples.Crc8Mismatch(_) => caught_crc8 = true
    _ => ()
  }
  assert_true(caught_crc8)

  // Negative control 2: flip 1 bit in frame payload -> must raise Crc16Mismatch.
  let bad_crc16_arr = FixedArray::make(encoded.length(), b'\x00')
  for i in 0..<encoded.length() {
    bad_crc16_arr[i] = encoded[i]
  }
  let payload_pos = encoded.length() - 6
  bad_crc16_arr[payload_pos] = (bad_crc16_arr[payload_pos].to_int() ^ 0x04).to_byte()
  let mut caught_crc16 = false
  try {
    let _ = @samples.decode_flac(Bytes::from_array(bad_crc16_arr))
  } catch {
    @samples.Crc16Mismatch(_) => caught_crc16 = true
    _ => ()
  }
  assert_true(caught_crc16)
}

///|
/// Hierarchical WaveformPyramid monotonicity and LicenseTier cache isolation checks.
test "WaveformPyramid monotonicity and license persistent cache gating" {
  let n = 1024
  let l = FixedArray::make(n, 0.0)
  let r = FixedArray::make(n, 0.0)
  for i in 0..<n {
    l[i] = 0.8 * @math.sin(0.1 * i.to_double())
    r[i] = -0.6 * @math.cos(0.07 * i.to_double())
  }
  l[513] = -0.97
  r[200] = 0.94
  let sample = @samples.AudioSample::stereo(48000, l, r)
  let pyr = @samples.WaveformPyramid::build(sample, base_samples_per_bin=16)
  assert_true(pyr.levels.length() >= 4)
  assert_true((pyr.global_peak - 0.97).abs() < 1.0e-9)
  // Verify monotonicity between every adjacent mipmap level.
  for li in 0..<(pyr.levels.length() - 1) {
    let child = pyr.levels[li].bins
    let parent = pyr.levels[li + 1].bins
    for p in 0..<parent.length() {
      let c0 = child[p * 2]
      assert_true(parent[p].min <= c0.min + 1.0e-12)
      assert_true(parent[p].max >= c0.max - 1.0e-12)
      if p * 2 + 1 < child.length() {
        let c1 = child[p * 2 + 1]
        assert_true(parent[p].min <= c1.min + 1.0e-12)
        assert_true(parent[p].max >= c1.max - 1.0e-12)
      }
    }
  }
  match pyr.query_level(16) {
    Some(lvl) => assert_true(lvl.bins.length() <= 16)
    None => assert_true(false)
  }
  assert_true(@samples.permits_persistent_cache(@samples.Permissive(spdx="CC0-1.0")))
  assert_true(!@samples.permits_persistent_cache(@samples.OptIn(pack="dirt")))
  assert_true(!@samples.permits_persistent_cache(@samples.Unverified))
}

///|
/// RFC 9639 FLAC FIXED order-1 Rice subframe decoding & invalid partition order refusal.
test "RFC 9639 FLAC FIXED order-1 Rice decode and bad partition order rejection" {
  // Hand-assembled minimal RFC 9639 mono 16-bit 48kHz FLAC stream with block_size=16,
  // FIXED order=1 subframe, Rice4 partition_order=0, Rice k=0, 15 zero residuals => constant ramp?
  // Wait: order-1 predictor is out[i] = out[i-1] + res[i]; with warmup=1024 and 15 residuals = +1 (zigzag 2 => unary 2 = 0b001),
  // we get exact arithmetic ramp 1024, 1025, ..., 1039!
  let buf = Buffer()
  buf.write_bytesview(b"fLaC")
  // Last metadata block: STREAMINFO (type 0, len 34)
  buf.write_byte(0x80)
  buf.write_byte(0x00)
  buf.write_byte(0x00)
  buf.write_byte(0x22)
  // min_bs=16, max_bs=16, min_fs=0, max_fs=0
  buf.write_bytesview(b"\x00\x10\x00\x10\x00\x00\x00\x00\x00\x00")
  // sr=48000 (0x0BB80), ch=1 (0), bps=16 (15), total_samples=16
  // 20b sr: 0000 1011 1011 1000 0000 | 3b ch: 000 | 5b bps: 01111 | 36b total: 0..0 0001 0000
  buf.write_bytesview(b"\x0B\xB8\x00\xF0\x00\x00\x00\x10")
  for _i in 0..<16 {
    buf.write_byte(0x00)
  }
  // Frame header: sync 0x3FFE (14b) + 00 (2b) = 0xFF 0xF8
  // bs_code=6 (8-bit bs-1), sr_code=0 (from STREAMINFO) => 0x60
  // ch_assign=0 (mono), bps_code=4 (16-bit), res=0 => 0x08
  // frame_num=0 => 0x00; bs-1=15 => 0x0F
  let hdr = b"\xFF\xF8\x60\x08\x00\x0F"
  let c8 = @samples.crc8_flac(hdr, 0, hdr.length())
  let frame = Buffer()
  frame.write_bytesview(hdr)
  frame.write_byte(c8.to_byte())
  // Subframe header: 0 pad | type=9 (FIXED order 1: 0b001001) | 0 wasted => 0x12
  frame.write_byte(0x12)
  // Warmup sample (16-bit signed): 1024 = 0x0400
  frame.write_bytesview(b"\x04\x00")
  // Residual: method=00 (2b), part_order=0000 (4b), k=0000 (4b), then 15x folded=2 (unary 001 -> 3 bits each = 45 bits)
  // Total residual bits = 2 + 4 + 4 + 45 = 55 bits -> 1 zero pad bit = 56 bits = 7 bytes!
  // Let's pack these 56 bits explicitly:
  // Bits [0..9]: 00_0000_0000 (10 zeros)
  // Bits [10..54]: 15 copies of 001
  // Bit [55]: 0 pad
  let mut acc = 0UL
  let mut bc = 0
  let push_bits = fn(v : UInt64, n : Int) {
    acc = (acc << n) | (v & ((1UL << n) - 1UL))
    bc = bc + n
    while bc >= 8 {
      bc = bc - 8
      frame.write_byte(((acc >> bc) & 0xFFUL).to_byte())
    }
  }
  push_bits(0UL, 2) // Rice4
  push_bits(0UL, 4) // partition_order = 0
  push_bits(0UL, 4) // k = 0
  for _j in 0..<15 {
    push_bits(0b001UL, 3) // folded = 2 => residual = +1
  }
  push_bits(0UL, 1) // align to byte boundary
  let frame_bytes = frame.to_bytes()
  let c16 = @samples.crc16_flac(frame_bytes, 0, frame_bytes.length())
  buf.write_bytesview(frame_bytes)
  buf.write_byte(((c16 >> 8) & 0xFFU).to_byte())
  buf.write_byte((c16 & 0xFFU).to_byte())
  let flac_bytes = buf.to_bytes()
  let decoded = @samples.decode_flac(flac_bytes)
  assert_eq(decoded.frames, 16)
  for i in 0..<16 {
    let expected = (1024 + i).to_double() / 32768.0
    assert_eq(decoded.left[i], expected)
  }

  // Negative control: invalid partition_order=4 (16 >> 4 == 1 <= pred_order 1) must raise InvalidPartitionOrder.
  let bad_frame = Buffer()
  bad_frame.write_bytesview(hdr)
  bad_frame.write_byte(c8.to_byte())
  bad_frame.write_byte(0x12)
  bad_frame.write_bytesview(b"\x04\x00")
  // method=00 (2b), part_order=0100 (4b => 16 partitions, per=1 <= order=1!), pad 2b => 0x10
  bad_frame.write_byte(0x10)
  let bad_fb = bad_frame.to_bytes()
  let bad_c16 = @samples.crc16_flac(bad_fb, 0, bad_fb.length())
  let bad_stream = Buffer()
  for i in 0..<42 {
    bad_stream.write_byte(flac_bytes[i])
  }
  bad_stream.write_bytesview(bad_fb)
  bad_stream.write_byte(((bad_c16 >> 8) & 0xFFU).to_byte())
  bad_stream.write_byte((bad_c16 & 0xFFU).to_byte())
  let mut caught_part = false
  try {
    let _ = @samples.decode_flac(bad_stream.to_bytes())
  } catch {
    @samples.InvalidPartitionOrder(_) => caught_part = true
    _ => ()
  }
  assert_true(caught_part)
}

///|
/// PingPong loop mode and SampleRegistry live loaded layer resolution + RR counter increment.
test "PingPong loop stays bounded and SampleRegistry resolves loaded multisamples" {
  let ramp = FixedArray::make(64, 0.0)
  for i in 0..<64 {
    ramp[i] = i.to_double() / 64.0
  }
  let smp = @samples.AudioSample::mono(48000, ramp).with_loop(16, 48)
  let r = @samples.Resampler::new(
    1.5,
    mode=@samples.Hermite4,
    loop_mode=@samples.PingPong,
    loop_start=16,
    loop_end=48,
  )
  let ol = FixedArray::make(256, 0.0)
  let or = FixedArray::make(256, 0.0)
  let got = r.render_block(smp, ol, or, 256)
  assert_eq(got, 256)
  for i in 0..<256 {
    assert_true(ol[i] >= -0.05 && ol[i] <= 1.05)
  }

  let reg = @samples.SampleRegistry::new()
  reg.register_sample("snare_rr1", smp)
  reg.register_sample("snare_rr2", smp)
  let z1 = @samples.SampleZone::new("snare_rr1", 0, 127, seq_pos=1, seq_len=2)
  let z2 = @samples.SampleZone::new("snare_rr2", 0, 127, seq_pos=2, seq_len=2)
  reg.register_instrument(@samples.SampleInstrument::new("kit_snare", [z1, z2]))
  assert_true(reg.has_sample("snare_rr1"))
  match reg.resolve_event("kit_snare", 38.0, 100) {
    @samples.SampleLayers(layers) => {
      assert_eq(layers.length(), 1)
      assert_eq(layers[0].0.zone.asset_id, "snare_rr1")
    }
    _ => assert_true(false)
  }
  match reg.resolve_event("kit_snare", 38.0, 100) {
    @samples.SampleLayers(layers) => {
      assert_eq(layers.length(), 1)
      assert_eq(layers[0].0.zone.asset_id, "snare_rr2")
    }
    _ => assert_true(false)
  }
}
