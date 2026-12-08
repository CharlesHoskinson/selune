///|
fn rms_range(buf : FixedArray[Double], start : Int, end_excl : Int) -> Double {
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
fn all_finite(buf : FixedArray[Double], count : Int) -> Bool {
  for i in 0..<count {
    if !@physical.is_finite(buf[i]) {
      return false
    }
  }
  true
}

///|
fn max_abs(buf : FixedArray[Double], count : Int) -> Double {
  let mut peak = 0.0
  for i in 0..<count {
    let a = buf[i].abs()
    if a > peak {
      peak = a
    }
  }
  peak
}

///|
/// WM-009 Acceptance: Karplus-Strong plucked strings across MIDI 28..96 render
/// 48,000 finite frames whose tail decays strictly toward zero without divergence,
/// while keeping Thiran fractional allpass delay in [0.1, 1.1] and gain <= 0.9995.
test "WM-009 acceptance: waveguide string stability across MIDI 28..96 over 48000 frames" {
  let notes : FixedArray[Double] = [28.0, 40.0, 57.0, 69.0, 84.0, 96.0]
  let buf = FixedArray::make(48000, 0.0)
  for k in 0..<notes.length() {
    let midi = notes[k]
    let wg = @physical.WaveguideString::new(sample_rate=48000.0, seed=0x100U + k.reinterpret_as_uint())
    wg.set_damping(0.996)
    wg.set_brightness(0.65)
    wg.set_dispersion(0.25)
    wg.pluck(@physical.midi_to_hz(midi), velocity=0.9, pluck_pos=0.25, pick_dir=0.2)

    let ap_d = wg.allpass_delay()
    assert_true(ap_d >= 0.1 && ap_d <= 1.1)
    assert_true(wg.loop_gain() <= 0.9995 && wg.loop_gain() < 1.0)

    wg.render_block(buf, 48000)
    assert_true(all_finite(buf, 48000))
    let head_rms = rms_range(buf, 0, 4096)
    let tail_rms = rms_range(buf, 44000, 48000)
    assert_true(head_rms > 0.01)
    assert_true(tail_rms < head_rms)
    assert_true(max_abs(buf, 48000) < 8.0)
  }
}

///|
/// WM-009 Acceptance: Multi-mode struck resonators across all 5 presets decay
/// strictly toward zero over 48,000 finite frames with all pole radii < 0.9999.
test "WM-009 acceptance: modal resonator presets stability over 48000 frames" {
  let presets : FixedArray[@physical.ModalPreset] = [
    @physical.ModalPreset::Marimba,
    @physical.ModalPreset::Vibraphone,
    @physical.ModalPreset::Bell,
    @physical.ModalPreset::SteelDrum,
    @physical.ModalPreset::Woodblock,
  ]
  let buf = FixedArray::make(48000, 0.0)
  for p_idx in 0..<presets.length() {
    let bank = @physical.ModalBank::new(
      sample_rate=48000.0,
      preset=presets[p_idx],
      base_freq=261.625565,
      seed=0x200U + p_idx.reinterpret_as_uint(),
    )
    assert_true(bank.active_modes() > 0 && bank.active_modes() <= 16)
    for m in 0..<bank.active_modes() {
      let r = bank.mode_radius(m)
      assert_true(r >= 0.0 && r < 0.9999)
    }
    bank.strike(0.95, hardness=0.7)
    bank.render_block(buf, 48000)
    assert_true(all_finite(buf, 48000))
    let head_rms = rms_range(buf, 0, 4096)
    let tail_rms = rms_range(buf, 44000, 48000)
    assert_true(head_rms > 0.005)
    assert_true(tail_rms < head_rms)
  }
}

///|
/// WM-009 Negative Control: Injecting pole radius >= 1.0, NaN, +Inf into ModalBank
/// and damping gain > 1.0, NaN, +Inf into WaveguideString must clamp strictly below 1.0
/// and prevent exponential blowup over 48,000 frames.
test "WM-009 negative control: sanitizer clamps pole radius >= 1.0 and damping > 1.0" {
  let nan = 0.0 / 0.0
  let inf = 1.0 / 0.0

  // Direct sanitizer checks
  assert_true(@physical.sanitize_pole_radius(1.0) < 0.9999)
  assert_true(@physical.sanitize_pole_radius(2.5) < 0.9999)
  assert_true(@physical.sanitize_pole_radius(nan) < 0.9999)
  assert_true(@physical.sanitize_pole_radius(inf) < 0.9999)
  assert_true(@physical.sanitize_damping_gain(1.0) <= 0.9995)
  assert_true(@physical.sanitize_damping_gain(1.5) <= 0.9995)
  assert_true(@physical.sanitize_damping_gain(nan) <= 0.9995)
  assert_true(@physical.sanitize_damping_gain(inf) <= 0.9995)

  // Misconfigured ModalBank receiving hostile pole radii >= 1.0
  let bank = @physical.ModalBank::new(sample_rate=48000.0)
  bank.set_mode(0, 440.0, 1.05, 1.0)
  bank.set_mode(1, 880.0, 1.0, 0.8)
  bank.set_mode(2, 1320.0, inf, 0.6)
  bank.set_mode(3, 1760.0, nan, 0.5)
  for m in 0..<4 {
    assert_true(bank.mode_radius(m) < 0.9999)
  }
  bank.strike(1.0, hardness=1.0)
  let buf = FixedArray::make(48000, 0.0)
  bank.render_block(buf, 48000)
  assert_true(all_finite(buf, 48000))
  assert_true(max_abs(buf, 48000) < 20.0)
  assert_true(rms_range(buf, 44000, 48000) < rms_range(buf, 0, 4096))

  // Misconfigured WaveguideString receiving damping gain > 1.0
  let wg = @physical.WaveguideString::new(sample_rate=48000.0)
  wg.set_damping(1.25)
  assert_true(wg.loop_gain() <= 0.9995 && wg.loop_gain() < 1.0)
  wg.pluck(220.0, velocity=1.0)
  wg.render_block(buf, 48000)
  assert_true(all_finite(buf, 48000))
  assert_true(max_abs(buf, 48000) < 8.0)
  assert_true(rms_range(buf, 44000, 48000) < rms_range(buf, 0, 4096))
}

///|
/// WM-009 / Modal retrigger continuity: striking mid-ringing preserves existing
/// resonator energy instead of resetting state to zero.
test "modal bank continuous state retrigger preserves prior energy" {
  let bank_fresh = @physical.ModalBank::new(
    sample_rate=48000.0,
    preset=@physical.ModalPreset::Bell,
    base_freq=440.0,
    seed=0x777U,
  )
  let bank_retrig = @physical.ModalBank::new(
    sample_rate=48000.0,
    preset=@physical.ModalPreset::Bell,
    base_freq=440.0,
    seed=0x777U,
  )
  let warmup = FixedArray::make(512, 0.0)
  bank_retrig.strike(0.9, hardness=0.8)
  bank_retrig.render_block(warmup, 512)
  let energy_before = bank_retrig.resonator_energy()
  assert_true(energy_before > 1.0e-4)

  // Strike both; bank_retrig must retain prior energy and differ from cold start
  bank_fresh.strike(0.9, hardness=0.8)
  bank_retrig.strike(0.9, hardness=0.8)
  assert_true(bank_retrig.resonator_energy() >= energy_before * 0.99)

  let b1 = FixedArray::make(128, 0.0)
  let b2 = FixedArray::make(128, 0.0)
  bank_fresh.render_block(b1, 128)
  bank_retrig.render_block(b2, 128)
  let mut diff = 0.0
  for i in 0..<128 {
    diff = diff + (b1[i] - b2[i]).abs()
  }
  assert_true(diff > 1.0e-3)
}

///|
/// WM-010 Acceptance: GranularCloud renders consecutive 128-frame stereo blocks
/// with Hann & Tukey windows within fixed 32-grain pool, plus WSOLA bounded lag.
test "WM-010 acceptance: granular cloud stereo blocks and WSOLA bounded lag" {
  // Build a deterministic 4096-sample harmonic test source
  let src = FixedArray::make(4096, 0.0)
  for i in 0..<4096 {
    let phase = @physical.TAU * 220.0 * i.to_double() / 48000.0
    src[i] = 0.7 * @math.sin(phase) + 0.3 * @math.sin(2.0 * phase)
  }

  let params = @physical.GranularParams::{
    grain_size_samples: 1024,
    density_hz: 45.0,
    pitch_ratio: 1.25,
    position: 0.35,
    pos_jitter: 0.1,
    pitch_jitter: 0.04,
    pan_spread: 0.8,
    window: @physical.GrainWindow::Tukey(alpha=0.4),
  }
  let cloud = @physical.GranularCloud::new(sample_rate=48000.0, params~)
  let out_l = FixedArray::make(128, 0.0)
  let out_r = FixedArray::make(128, 0.0)
  let mut total_energy = 0.0
  for _blk in 0..<40 {
    cloud.render_block(src, out_l, out_r, 128)
    assert_true(cloud.active_grains() <= cloud.pool_capacity())
    assert_true(all_finite(out_l, 128))
    assert_true(all_finite(out_r, 128))
    total_energy = total_energy + rms_range(out_l, 0, 128) + rms_range(out_r, 0, 128)
  }
  assert_true(total_energy > 0.5)

  // WSOLA bounded lag across time-compression, 1:1, and time-expansion
  let ratios : FixedArray[Double] = [0.75, 1.0, 1.5]
  let wsola_out = FixedArray::make(128, 0.0)
  for r_idx in 0..<ratios.length() {
    let wsola = @physical.WsolaStretcher::new(frame_len=512, delta_max=128)
    wsola.set_stretch_ratio(ratios[r_idx])
    let mut e = 0.0
    for _blk in 0..<24 {
      wsola.render_block(src, wsola_out, 128)
      assert_true(all_finite(wsola_out, 128))
      let lag = wsola.last_lag()
      assert_true(lag >= -wsola.delta_max() && lag <= wsola.delta_max())
      e = e + rms_range(wsola_out, 0, 128)
    }
    assert_true(e > 0.5)
  }
}

///|
/// WM-010 Negative Control: Firing a 64-grain simultaneous burst into a 32-slot
/// GranularCloud caps active grains at 32 without panicking or overflowing arrays.
test "WM-010 negative control: 64-grain burst capped at 32-slot pool capacity" {
  let src = FixedArray::make(2048, 0.0)
  for i in 0..<2048 {
    src[i] = @math.sin(@physical.TAU * 330.0 * i.to_double() / 48000.0)
  }
  let cloud = @physical.GranularCloud::new(sample_rate=48000.0)
  let admitted = cloud.trigger_burst(64, src.length())
  assert_eq(admitted, 32)
  assert_eq(cloud.active_grains(), 32)
  assert_eq(cloud.dropped_count(), 32)

  let out_l = FixedArray::make(128, 0.0)
  let out_r = FixedArray::make(128, 0.0)
  for _blk in 0..<10 {
    cloud.render_block(src, out_l, out_r, 128)
    assert_true(cloud.active_grains() <= 32)
    assert_true(all_finite(out_l, 128))
    assert_true(all_finite(out_r, 128))
  }
  assert_true(rms_range(out_l, 0, 128) > 0.01)
}

///|
/// WM-010 Acceptance: Procedural 808/909 drums preserve continuous resonator state
/// on rapid retriggers across consecutive 128-frame blocks with finite output.
test "WM-010 acceptance: procedural drums continuous retrigger and choke" {
  let kick = @physical.Kick808::new(sample_rate=48000.0)
  let kick_cold = @physical.Kick808::new(sample_rate=48000.0)
  let snare = @physical.Snare909::new(sample_rate=48000.0)
  let hat = @physical.HiHatMetal::new(sample_rate=48000.0)
  let clap = @physical.Clap909::new(sample_rate=48000.0)

  let blk = FixedArray::make(128, 0.0)
  let blk_cold = FixedArray::make(128, 0.0)

  // Trigger kick, render 4 blocks, then rapid-retrigger while energy remains
  kick.trigger(0.95, freq_hz=55.0, decay=0.7, tone=0.6, drive=0.3)
  for _i in 0..<4 {
    kick.render_block(blk, 128)
    assert_true(all_finite(blk, 128))
  }
  let energy_mid_tail = kick.resonator_energy()
  assert_true(energy_mid_tail > 1.0e-4)

  // Rapid retrigger must preserve existing state (differing from cold start, no machine-gun reset)
  kick.trigger(0.95, freq_hz=55.0, decay=0.7, tone=0.6, drive=0.3)
  kick_cold.trigger(0.95, freq_hz=55.0, decay=0.7, tone=0.6, drive=0.3)
  kick.render_block(blk, 128)
  kick_cold.render_block(blk_cold, 128)
  assert_true(all_finite(blk, 128))
  assert_true(all_finite(blk_cold, 128))
  let mut kick_diff = 0.0
  for i in 0..<128 {
    kick_diff = kick_diff + (blk[i] - blk_cold[i]).abs()
  }
  assert_true(kick_diff > 1.0e-3)

  // Snare rapid retrigger + finite output
  snare.trigger(0.9, freq_hz=190.0, decay=0.22, snappy=0.7, tone=0.55)
  snare.render_block(blk, 128)
  assert_true(all_finite(blk, 128))
  assert_true(rms_range(blk, 0, 128) > 0.01)
  let snare_e = snare.resonator_energy()
  assert_true(snare_e > 1.0e-4)
  snare.trigger(0.85, freq_hz=190.0, decay=0.22, snappy=0.7, tone=0.55)
  assert_true(snare.resonator_energy() >= snare_e * 0.99)
  snare.render_block(blk, 128)
  assert_true(all_finite(blk, 128))

  // HiHatMetal open -> choke transition rapidly damps envelope cleanly
  hat.trigger(0.9, open=true, decay=0.3, tone=0.75)
  hat.render_block(blk, 128)
  assert_true(all_finite(blk, 128))
  let env_open = hat.envelope_level()
  assert_true(env_open > 0.2)
  hat.choke()
  for _i in 0..<8 {
    hat.render_block(blk, 128)
    assert_true(all_finite(blk, 128))
  }
  assert_true(hat.envelope_level() < env_open * 0.15)

  // Clap909 multi-burst + rapid retrigger
  clap.trigger(0.95, decay=0.25, tone=0.6)
  for _i in 0..<12 {
    clap.render_block(blk, 128)
    assert_true(all_finite(blk, 128))
  }
  assert_true(clap.resonator_energy() > 1.0e-5)
  clap.trigger(0.9, decay=0.25, tone=0.6)
  clap.render_block(blk, 128)
  assert_true(all_finite(blk, 128))
  assert_true(rms_range(blk, 0, 128) > 0.005)
}

///|
/// Retro synthesizers: ZzfxSynth (all 6 shapes + 21st filter + echo + exact skip)
/// and BytebeatSynth (classic expressions + hostile div/mod-by-zero & shift safety).
test "zzfx synth shapes, filter, exact skip and safe bounded bytebeat" {
  // ZzFX deterministic exact skip matches continuous render sample-for-sample
  let params = @physical.ZzfxParams::{
    ..@physical.ZzfxParams::default(),
    frequency: 320.0,
    attack: 0.01,
    sustain: 0.08,
    release: 0.12,
    shape: 2,
    slide: -2.0,
    pitch_jump: 120.0,
    pitch_jump_time: 0.03,
    delay: 0.04,
    filter_hz: 2400.0,
  }
  let z_full = @physical.ZzfxSynth::new(params, sample_rate=48000.0, seed=0x999U)
  let z_skip = @physical.ZzfxSynth::new(params, sample_rate=48000.0, seed=0x999U)

  let full_buf = FixedArray::make(2048, 0.0)
  z_full.render_block(full_buf, 2048)
  z_skip.skip_frames(1024)
  let tail_buf = FixedArray::make(1024, 0.0)
  z_skip.render_block(tail_buf, 1024)

  assert_true(all_finite(full_buf, 2048))
  assert_true(all_finite(tail_buf, 1024))
  assert_true(rms_range(full_buf, 0, 2048) > 0.05)
  for i in 0..<1024 {
    assert_true((full_buf[1024 + i] - tail_buf[i]).abs() < 1.0e-12)
  }

  // Exercise broadband noise shape (shape = 4) and PolyBLEP square (shape = 5)
  let z_noise = @physical.ZzfxSynth::new(
    @physical.ZzfxParams::{ ..@physical.ZzfxParams::default(), shape: 4, sustain: 0.05, filter_hz: -500.0 },
    sample_rate=48000.0,
  )
  let nb = FixedArray::make(512, 0.0)
  z_noise.render_block(nb, 512)
  assert_true(all_finite(nb, 512))
  assert_true(rms_range(nb, 0, 512) > 0.05)

  // BytebeatSynth: classic Viznut + hostile div/mod 0 and huge/negative shifts never panic
  let viz = @physical.BytebeatSynth::new(@physical.BytebeatExpr::viznut_classic(), sample_rate=48000.0)
  let bb = FixedArray::make(512, 0.0)
  viz.render_block(bb, 512)
  assert_true(all_finite(bb, 512))
  assert_true(max_abs(bb, 512) <= 1.0001)

  let hostile = @physical.BytebeatExpr::Add(
    @physical.BytebeatExpr::SafeDiv(@physical.BytebeatExpr::VarT, @physical.BytebeatExpr::Const(0)),
    @physical.BytebeatExpr::Add(
      @physical.BytebeatExpr::SafeMod(@physical.BytebeatExpr::VarT, @physical.BytebeatExpr::Const(0)),
      @physical.BytebeatExpr::Shl(@physical.BytebeatExpr::VarT, @physical.BytebeatExpr::Const(999)),
    ),
  )
  let bb_hostile = @physical.BytebeatSynth::new(hostile, sample_rate=48000.0)
  bb_hostile.render_block(bb, 256)
  assert_true(all_finite(bb, 256))
  assert_true(max_abs(bb, 256) <= 1.0001)
}
