///|
test "whitebox: Hann COLA partition of unity in WsolaStretcher" {
  let wsola = WsolaStretcher::new(frame_len=512, delta_max=128)
  let hop = wsola.synth_hop
  for i in 0..<hop {
    let sum = wsola.hann_lut[i] + wsola.hann_lut[i + hop]
    assert_true((sum - 1.0).abs() < 1.0e-12)
  }
}

///|
test "whitebox: partition_thiran_delay enforces [0.1, 1.1] and |eta| < 1" {
  let delays : FixedArray[Double] = [0.0, 1.0, 2.0, 2.05, 10.0, 10.001, 440.5, 99999.0]
  for i in 0..<delays.length() {
    let (int_d, frac_d, eta) = partition_thiran_delay(delays[i], 4092)
    assert_true(int_d >= 1 && int_d <= 4092)
    assert_true(frac_d >= ALLPASS_MIN_DELAY && frac_d <= ALLPASS_MAX_DELAY)
    assert_true(eta.abs() < 0.85)
  }
}

///|
test "whitebox: typed PhysicalError validation guards reject invalid inputs" {
  let mut caught_sr = false
  try {
    let _ = validate_sample_rate(-44100.0)
  } catch {
    PhysicalError::InvalidSampleRate(_) => caught_sr = true
    _ => ()
  }
  assert_true(caught_sr)

  let mut caught_freq = false
  try {
    let _ = validate_frequency(30000.0, 48000.0)
  } catch {
    PhysicalError::InvalidFrequency(_) => caught_freq = true
    _ => ()
  }
  assert_true(caught_freq)

  let mut caught_cap = false
  try {
    let _ = validate_capacity(8)
  } catch {
    PhysicalError::InvalidCapacity(_) => caught_cap = true
    _ => ()
  }
  assert_true(caught_cap)

  let mut caught_expr = false
  try {
    let _ = validate_bytebeat_depth(0)
  } catch {
    PhysicalError::InvalidExpression(_) => caught_expr = true
    _ => ()
  }
  assert_true(caught_expr)
}

///|
test "whitebox: sample-rate invariance across 44.1k, 48k, 96k for drums and waveguide" {
  let rates : FixedArray[Double] = [44100.0, 48000.0, 96000.0]
  for r_idx in 0..<rates.length() {
    let sr = rates[r_idx]
    let wg = WaveguideString::new(sample_rate=sr)
    wg.pluck(220.0, velocity=0.9)
    let buf = FixedArray::make(256, 0.0)
    wg.render_block(buf, 256)
    for i in 0..<256 {
      assert_true(is_finite(buf[i]))
    }

    let kick = Kick808::new(sample_rate=sr)
    kick.trigger(0.9, freq_hz=54.0, decay=0.4)
    kick.render_block(buf, 256)
    for i in 0..<256 {
      assert_true(is_finite(buf[i]))
    }

    let snare = Snare909::new(sample_rate=sr)
    snare.trigger(0.9, freq_hz=185.0, decay=0.2)
    snare.render_block(buf, 256)
    for i in 0..<256 {
      assert_true(is_finite(buf[i]))
    }
  }
}
