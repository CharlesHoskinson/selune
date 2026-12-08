///|
fn make_sine(n : Int32, sr : Double, hz : Double, amp : Double) -> FixedArray[Double] {
  let out = FixedArray::make(n, 0.0)
  let step = 2.0 * @math.PI * hz / sr
  for i = 0; i < n; i = i + 1 {
    out[i] = amp * @math.sin(step * i.to_double())
  }
  out
}

///|
fn make_chord(n : Int32, sr : Double, amp : Double) -> FixedArray[Double] {
  let out = FixedArray::make(n, 0.0)
  let f1 = 2.0 * @math.PI * 261.625565 / sr
  let f2 = 2.0 * @math.PI * 329.627557 / sr
  let f3 = 2.0 * @math.PI * 391.995436 / sr
  for i = 0; i < n; i = i + 1 {
    let t = i.to_double()
    out[i] = amp * (0.4 * @math.sin(f1 * t) + 0.35 * @math.sin(f2 * t) + 0.25 * @math.sin(f3 * t))
  }
  out
}

///|
test "WM-024 acceptance: clean 48kHz stereo sine and musical chord pass Audio QA" {
  let sr = 48000.0
  // Coherent 750 Hz sine (bin 64 of 4096) at 0.5 amplitude (-6.02 dBFS peak, -9.03 dBFS RMS).
  let s_l = make_sine(4096, sr, 750.0, 0.5)
  let s_r = make_sine(4096, sr, 750.0, 0.5)
  let rep = @verify_qa.evaluate_stereo_qa(s_l, s_r, sr, -0.5)
  assert_eq(rep.verdict, "passed")
  assert_eq(rep.non_finite_count, 0)
  assert_eq(rep.defects.length(), 0)
  assert_true(rep.sample_peak_dbfs <= -5.9 && rep.sample_peak_dbfs >= -6.1)
  assert_true(rep.true_peak_dbtp <= -5.9 && rep.true_peak_dbtp >= -6.1)
  assert_true(rep.max_dc_offset < 1.0e-6)
  assert_true(rep.rms_dbfs <= -8.9 && rep.rms_dbfs >= -9.2)
  assert_true((rep.spectral_centroid_hz - 750.0).abs() < 15.0)

  // Musical C-major triad chord passes strict showcase QA (RMS in [-30, -6] dBFS).
  let c_l = make_chord(4096, sr, 0.65)
  let c_r = make_chord(4096, sr, 0.6)
  let show = @verify_qa.evaluate_showcase_qa(c_l, c_r, sr)
  assert_eq(show.verdict, "passed")
  assert_eq(show.non_finite_count, 0)
  assert_true(show.true_peak_dbtp <= -0.5)
  assert_true(show.max_dc_offset < 0.01)
  assert_true(show.rms_dbfs >= -30.0 && show.rms_dbfs <= -6.0)
  assert_true(show.spectral_centroid_hz > 250.0 && show.spectral_centroid_hz < 420.0)
}

///|
test "WM-024 FFT Blackman-Harris spectrum, THD, and aliasing distinguish clean vs distorted/aliased signals" {
  let sr = 48000.0
  let n = 4096
  // Exact bin-centered 750 Hz pure sine (bin 64): peak ~ -6.02 dBFS, THD & aliasing < -90 dBc.
  let clean = make_sine(n, sr, 750.0, 0.5)
  let spec = @verify_qa.fft_magnitude_db(clean)
  assert_eq(spec.length(), n / 2 + 1)
  assert_true((spec[64] - -6.0206).abs() < 0.05)
  let clean_thd = @verify_qa.measure_thd_and_aliasing_db(clean, sr, 750.0)
  assert_true((clean_thd.fundamental_db - -6.02).abs() < 0.2)
  assert_true(clean_thd.thd_db < -90.0)
  assert_true(clean_thd.aliasing_db < -90.0)

  // Inject -20 dBc third harmonic (2250 Hz, amplitude 0.05 vs 0.5 fundamental): THD ~ -20 dBc.
  let distorted = FixedArray::make(n, 0.0)
  let w1 = 2.0 * @math.PI * 750.0 / sr
  for i = 0; i < n; i = i + 1 {
    let t = i.to_double()
    distorted[i] = 0.5 * @math.sin(w1 * t) + 0.05 * @math.sin(3.0 * w1 * t)
  }
  let dist_thd = @verify_qa.measure_thd_and_aliasing_db(distorted, sr, 750.0)
  assert_true((dist_thd.thd_db - -20.0).abs() < 0.5)
  assert_true(dist_thd.aliasing_db < -85.0)

  // Inject non-harmonic aliasing spur at 1835 Hz (-26 dBc): aliasing_db ~ -26 dBc.
  let aliased = FixedArray::make(n, 0.0)
  let wa = 2.0 * @math.PI * 1835.0 / sr
  for i = 0; i < n; i = i + 1 {
    let t = i.to_double()
    aliased[i] = 0.5 * @math.sin(w1 * t) + 0.025 * @math.sin(wa * t)
  }
  let alias_rep = @verify_qa.measure_thd_and_aliasing_db(aliased, sr, 750.0)
  assert_true((alias_rep.aliasing_db - -26.02).abs() < 1.0)
}

///|
test "4x oversampled polyphase FIR true_peak_4x catches inter-sample overs above sample peak" {
  // Smoothly faded fs/4 cosine sampled at +/-45 deg: sample peak = cos(pi/4) = 0.7071 (-3.01 dBFS),
  // while continuous inter-sample true peak = 1.0000 (0.00 dBTP)!
  let n = 512
  let fade = 32
  let buf = FixedArray::make(n, 0.0)
  let half_pi = 0.5 * @math.PI
  let quarter_pi = 0.25 * @math.PI
  for i = 0; i < n; i = i + 1 {
    let env = if i < fade {
      0.5 * (1.0 - @math.cos(@math.PI * i.to_double() / fade.to_double()))
    } else if i >= n - fade {
      0.5 * (1.0 - @math.cos(@math.PI * (n - 1 - i).to_double() / fade.to_double()))
    } else {
      1.0
    }
    buf[i] = env * @math.cos(half_pi * i.to_double() + quarter_pi)
  }
  let mut sp = 0.0
  for i = 0; i < n; i = i + 1 {
    let a = buf[i].abs()
    if a > sp {
      sp = a
    }
  }
  let tp = @verify_qa.true_peak_4x(buf)
  assert_true(sp < 0.72)
  assert_true(tp > 0.99 && tp < 1.01)
  // Gate at -0.5 dBFS must FAIL due to inter-sample true peak exceeding ceiling even though sample peak is -3.01 dBFS!
  let rep = @verify_qa.evaluate_stereo_qa(buf, buf, 48000.0, -0.5)
  assert_eq(rep.verdict, "failed")
  assert_true(rep.defects.contains("true_peak_exceeds_ceiling"))
}

///|
test "WM-024 negative control: NaN-poisoned buffer fails QA naming non_finite_samples" {
  let sr = 48000.0
  let left = make_sine(2048, sr, 440.0, 0.4)
  let right = make_sine(2048, sr, 440.0, 0.4)
  let nan_val = 0.0 / 0.0
  let inf_val = 1.0 / 0.0
  left[512] = nan_val
  right[1024] = inf_val
  let rep = @verify_qa.evaluate_stereo_qa(left, right, sr, -0.5)
  assert_eq(rep.verdict, "failed")
  assert_eq(rep.non_finite_count, 2)
  assert_true(rep.defects.contains("non_finite_samples"))
}

///|
test "WM-024 negative control: +3 dBFS clipped DC-biased buffer fails with peak and DC defects" {
  let sr = 48000.0
  let n = 2048
  // +3 dBFS peak (~1.4125) with heavy +0.25 DC bias.
  let bad_l = FixedArray::make(n, 0.0)
  let bad_r = FixedArray::make(n, 0.0)
  let step = 2.0 * @math.PI * 440.0 / sr
  for i = 0; i < n; i = i + 1 {
    let v = 0.25 + 1.1625 * @math.sin(step * i.to_double())
    bad_l[i] = v
    bad_r[i] = v
  }
  let rep = @verify_qa.evaluate_stereo_qa(bad_l, bad_r, sr, -0.5)
  assert_eq(rep.verdict, "failed")
  assert_true(rep.sample_peak_dbfs > 2.9)
  assert_true(rep.max_dc_offset > 0.2)
  assert_true(rep.defects.contains("sample_peak_exceeds_ceiling"))
  assert_true(rep.defects.contains("true_peak_exceeds_ceiling"))
  assert_true(rep.defects.contains("dc_offset_exceeds_limit"))
}

///|
test "WM-024 negative control: silent buffer fails QA with rms_below_musical_floor" {
  let sr = 48000.0
  let z_l = FixedArray::make(1024, 0.0)
  let z_r = FixedArray::make(1024, 0.0)
  let rep = @verify_qa.evaluate_stereo_qa(z_l, z_r, sr, -0.5)
  assert_eq(rep.verdict, "failed")
  assert_true(rep.defects.contains("rms_below_musical_floor"))
}

///|
test "WM-024 showcase profile rejects excessive loudness (> -6 dBFS RMS) and channel mismatch" {
  let sr = 48000.0
  // Clean 0.9-amplitude sine has peak -0.92 dBFS (<= -0.5) but RMS -3.92 dBFS (> -6.0 showcase max).
  let loud_l = make_sine(2048, sr, 440.0, 0.9)
  let loud_r = make_sine(2048, sr, 440.0, 0.9)
  let rep = @verify_qa.evaluate_showcase_qa(loud_l, loud_r, sr)
  assert_eq(rep.verdict, "failed")
  assert_true(rep.defects.contains("rms_above_loudness_ceiling"))
  // Channel length mismatch fails cleanly.
  let short_r = make_sine(1024, sr, 440.0, 0.4)
  let mismatch = @verify_qa.evaluate_stereo_qa(loud_l, short_r, sr, -0.5)
  assert_eq(mismatch.verdict, "failed")
  assert_true(mismatch.defects.contains("channel_length_mismatch"))
}
