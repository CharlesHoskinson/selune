///|
/// End-to-end acceptance & negative-control tests for BachBit v2 Living Timbre,
/// Tactile Physical Modeling, Parallel 3D DepthStage, Persistent Drum Pools,
/// TapeColorStage, SpectralDucker, and Dual-Domain QA v1/v2 (`BB2-012`..`BB2-014`).

///|
fn v2_test_rms_slice(buf : FixedArray[Double], start : Int, len : Int) -> Double {
  let end = if start + len < buf.length() { start + len } else { buf.length() }
  if end <= start {
    return 0.0
  }
  let mut acc = 0.0
  let mut n = 0
  for i = start; i < end; i = i + 1 {
    let s = buf[i]
    acc = acc + s * s
    n = n + 1
  }
  if n == 0 {
    0.0
  } else {
    (acc / n.to_double()).sqrt()
  }
}

///|
fn v2_test_diff_rms_db(
  buf : FixedArray[Double],
  start_a : Int,
  start_b : Int,
  len : Int,
) -> Double {
  let mut diff_sq = 0.0
  let mut ref_sq = 0.0
  let mut n = 0
  for i = 0; i < len; i = i + 1 {
    let ia = start_a + i
    let ib = start_b + i
    if ia < buf.length() && ib < buf.length() {
      let a = buf[ia]
      let b = buf[ib]
      let d = a - b
      diff_sq = diff_sq + d * d
      ref_sq = ref_sq + 0.5 * (a * a + b * b)
      n = n + 1
    }
  }
  if n == 0 || ref_sq <= 1.0e-18 {
    return -160.0
  }
  if diff_sq <= 1.0e-24 {
    return -160.0
  }
  10.0 * @math.log10(diff_sq / ref_sq)
}

///|
fn v2_test_peak_lr_diff(l : FixedArray[Double], r : FixedArray[Double]) -> Double {
  let n = if l.length() < r.length() { l.length() } else { r.length() }
  let mut mx = 0.0
  for i = 0; i < n; i = i + 1 {
    let d = (l[i] - r[i]).abs()
    if d > mx {
      mx = d
    }
  }
  mx
}

///|
test "BB2-014 SubDry enforces strict zero wet bleed and mono output vs Background spatial stage" {
  let sr = 24000.0
  let sub_events : Array[@engine.EngineEventV2] = [
    @engine.EngineEventV2::default(
      onset_sec=0.0,
      dur_sec=0.45,
      midi=36.0,
      synth="saw",
      velocity=0.85,
      gain=0.85,
      pan=0.15,
      lpf=420.0,
      stage_plane=@score.DepthPlane::SubDry,
      room=0.9,
      delay=0.65,
      chorus=0.55,
      track_id=0,
    ),
    @engine.EngineEventV2::default(
      onset_sec=0.5,
      dur_sec=0.45,
      midi=43.0,
      synth="saw",
      velocity=0.82,
      gain=0.85,
      pan=0.85,
      lpf=420.0,
      stage_plane=@score.DepthPlane::SubDry,
      room=0.9,
      delay=0.65,
      chorus=0.55,
      track_id=0,
    ),
  ]
  let base = @engine.RenderV2Config::default()
  let sub_cfg : @engine.RenderV2Config = {
    ..base,
    sample_rate: sr,
    bpm: 120.0,
    total_bars: 1,
    tail_sec: 0.6,
    tape_amount: 0.0,
    sympathetic_db: -96.0,
  }
  let sub_res = @engine.render_v2_events(sub_events, sub_cfg)
  assert_eq(sub_res.qa.non_finite_count, 0)
  assert_true(sub_res.qa.sample_peak > 0.05)
  assert_eq(sub_res.subdry_wet_energy, 0.0)
  let lr_diff_sub = v2_test_peak_lr_diff(sub_res.buffer.left, sub_res.buffer.right)
  assert_true(lr_diff_sub <= 1.0e-12)

  // Negative control: moving the same voice to Background produces stereo wet spread & tail
  let bg_events : Array[@engine.EngineEventV2] = [
    { ..sub_events[0], stage_plane: @score.DepthPlane::Background, lpf: 2400.0 },
    { ..sub_events[1], stage_plane: @score.DepthPlane::Background, lpf: 2400.0 },
  ]
  let bg_res = @engine.render_v2_events(bg_events, sub_cfg)
  assert_eq(bg_res.qa.non_finite_count, 0)
  let lr_diff_bg = v2_test_peak_lr_diff(bg_res.buffer.left, bg_res.buffer.right)
  assert_true(lr_diff_bg > 0.01)
  let tail_start = (1.15 * sr).to_int()
  let tail_rms = v2_test_rms_slice(bg_res.buffer.left, tail_start, (0.3 * sr).to_int())
  assert_true(tail_rms > 1.0e-4)
}

///|
test "BB2-014 persistent drum pool produces organic non-identical consecutive hits" {
  let sr = 24000.0
  let events : Array[@engine.EngineEventV2] = []
  for i = 0; i < 4; i = i + 1 {
    let t = i.to_double() * 0.5
    events.push(
      @engine.EngineEventV2::default(
        onset_sec=t,
        dur_sec=0.18,
        midi=38.0,
        synth="sn",
        velocity=0.85,
        gain=0.85,
        pan=0.5,
        stage_plane=@score.DepthPlane::Foreground,
        track_id=0,
      ),
    )
    events.push(
      @engine.EngineEventV2::default(
        onset_sec=t + 0.25,
        dur_sec=0.1,
        midi=42.0,
        synth="hh",
        velocity=0.7,
        gain=0.6,
        pan=0.58,
        stage_plane=@score.DepthPlane::Foreground,
        cut_group=1,
        track_id=0,
      ),
    )
  }
  let base = @engine.RenderV2Config::default()
  let cfg : @engine.RenderV2Config = {
    ..base,
    sample_rate: sr,
    bpm: 120.0,
    total_bars: 1,
    tail_sec: 0.4,
    tape_amount: 0.0,
    sympathetic_db: -96.0,
    hall_rt60: 0.6,
  }
  let res = @engine.render_v2_events(events, cfg)
  assert_eq(res.qa.non_finite_count, 0)
  assert_eq(res.voices_triggered, 8)
  let win = (0.20 * sr).to_int()
  let s0 = 0
  let s1 = (0.5 * sr).to_int()
  let s2 = (1.0 * sr).to_int()
  let s3 = (1.5 * sr).to_int()
  let d01 = v2_test_diff_rms_db(res.buffer.left, s0, s1, win)
  let d12 = v2_test_diff_rms_db(res.buffer.left, s1, s2, win)
  let d23 = v2_test_diff_rms_db(res.buffer.left, s2, s3, win)
  // Persistent resonator continuity + seeded +/-1.5% micro-variation keeps hits distinct (> -36 dB)
  assert_true(d01 > -36.0)
  assert_true(d12 > -36.0)
  assert_true(d23 > -36.0)
}

///|
test "BB2-012 2D wavetable + ModMatrix + AutoCurve achieves spectral evolution CoV >= 0.10" {
  let sr = 24000.0
  // 4 bars at 120 BPM (2.0s per bar -> 8.0s total)
  let events : Array[@engine.EngineEventV2] = []
  let pitches : Array[Double] = [48.0, 55.0, 60.0, 63.0]
  for bar = 0; bar < 4; bar = bar + 1 {
    let t = bar.to_double() * 2.0
    for idx = 0; idx < pitches.length(); idx = idx + 1 {
      events.push(
        @engine.EngineEventV2::default(
          onset_sec=t,
          dur_sec=1.9,
          midi=pitches[idx],
          synth=if idx % 2 == 0 { "wavetable" } else { "brass" },
          velocity=0.82,
          gain=0.45,
          pan=0.35 + idx.to_double() * 0.1,
          lpf=600.0,
          resonance=0.9,
          wt_pos=0.1,
          mod_preset="pad",
          vintage=0.3,
          stage_plane=@score.DepthPlane::Midground,
          track_id=0,
          bar_index=bar,
          attack=0.04,
          decay=0.3,
          sustain=0.85,
          release=0.25,
        ),
      )
    }
  }
  let lpf_curve = @score.make_auto_curve(
    "lpf",
    [
      (0.0, 260.0),
      (1.0, 420.0),
      (2.0, 5600.0),
      (3.0, 380.0),
      (4.0, 6200.0),
    ],
    curve=@score.CurveKind::Smoothstep,
  )
  let wt_curve = @score.make_auto_curve(
    "wt",
    [(0.0, 0.0), (2.0, 0.95), (3.0, 0.15), (4.0, 0.9)],
    curve=@score.CurveKind::Linear,
  )
  let pan_curve = @score.make_auto_curve(
    "pan",
    [(0.0, 0.25), (2.0, 0.78), (4.0, 0.3)],
    curve=@score.CurveKind::Smoothstep,
  )
  let room_curve = @score.make_auto_curve(
    "room",
    [(0.0, 0.18), (3.0, 0.65), (4.0, 0.25)],
    curve=@score.CurveKind::Linear,
  )
  let base = @engine.RenderV2Config::default()
  let cfg : @engine.RenderV2Config = {
    ..base,
    sample_rate: sr,
    bpm: 120.0,
    total_bars: 4,
    tail_sec: 0.6,
    tape_amount: 0.25,
    sympathetic_db: -96.0,
    track_curves: [(0, [lpf_curve, wt_curve, pan_curve, room_curve])],
    musicality_profile: @qa.MusicalityProfile::AmbientEvolving,
  }
  let res = @engine.render_v2_events(events, cfg)
  assert_eq(res.qa.non_finite_count, 0)
  assert_true(res.qa.true_peak_dbtp <= -0.5)
  assert_true(res.loudness.integrated_lufs > -60.0)
  assert_true(res.musicality.acoustic_evo.centroid_bar_cov >= 0.10)
}

///|
test "BB2-013 tactile acoustic body + coupled string pair + sympathetic bus stereo rendering" {
  let sr = 24000.0
  let chord_events : Array[@engine.EngineEventV2] = [
    @engine.EngineEventV2::default(
      onset_sec=0.0,
      dur_sec=0.7,
      midi=50.0,
      synth="felt",
      velocity=0.88,
      gain=0.8,
      pan=0.42,
      coupled=true,
      body_preset="felt_upright",
      exciter_kind="felt_hammer",
      stage_plane=@score.DepthPlane::Midground,
      track_id=0,
    ),
    @engine.EngineEventV2::default(
      onset_sec=0.12,
      dur_sec=0.7,
      midi=57.0,
      synth="piano",
      velocity=0.92,
      gain=0.78,
      pan=0.58,
      coupled=true,
      body_preset="concert_grand",
      exciter_kind="felt_hammer",
      stage_plane=@score.DepthPlane::Midground,
      track_id=0,
    ),
    @engine.EngineEventV2::default(
      onset_sec=0.25,
      dur_sec=0.65,
      midi=62.0,
      synth="lute",
      velocity=0.80,
      gain=0.72,
      pan=0.35,
      coupled=true,
      stage_plane=@score.DepthPlane::Foreground,
      track_id=1,
    ),
    @engine.EngineEventV2::default(
      onset_sec=0.35,
      dur_sec=0.55,
      midi=53.0,
      synth="cello",
      velocity=0.78,
      gain=0.75,
      pan=0.65,
      coupled=true,
      body_preset="cello_body",
      exciter_kind="bow_stick_slip",
      stage_plane=@score.DepthPlane::Midground,
      track_id=2,
    ),
  ]
  let base = @engine.RenderV2Config::default()
  let cfg : @engine.RenderV2Config = {
    ..base,
    sample_rate: sr,
    bpm: 100.0,
    total_bars: 1,
    tail_sec: 1.0,
    room_preset: @fx.RoomSpacePreset::LivingRoomWood,
    hall_rt60: 2.0,
    tape_amount: 0.2,
    sympathetic_db: -18.0,
    sympathetic_chord_hz: [146.83, 220.0, 293.66, 349.23, 440.0, 587.33],
  }
  let res = @engine.render_v2_events(chord_events, cfg)
  assert_eq(res.qa.non_finite_count, 0)
  assert_true(res.qa.sample_peak > 0.05)
  assert_true(res.qa.true_peak_dbtp <= -0.5)
  // 12-mode stereo AcousticBodyResonator + ITD placement produces genuine L/R decorrelation
  let lr_diff = v2_test_peak_lr_diff(res.buffer.left, res.buffer.right)
  assert_true(lr_diff > 0.01)
  // Sympathetic strings + body + hall sustain audibly past note release
  let tail_start = (1.5 * sr).to_int()
  let tail_rms = v2_test_rms_slice(res.buffer.left, tail_start, (0.4 * sr).to_int())
  assert_true(tail_rms > 1.0e-5)

  // Velocity expressivity check: forte felt piano attack is brighter than pianissimo strike
  let soft_ev = [
    @engine.EngineEventV2::default(
      onset_sec=0.0,
      dur_sec=0.4,
      midi=60.0,
      synth="piano",
      velocity=0.22,
      gain=0.9,
      lpf=6000.0,
      coupled=true,
      stage_plane=@score.DepthPlane::Foreground,
    ),
  ]
  let loud_ev = [
    { ..soft_ev[0], velocity: 0.96 },
  ]
  let dry_cfg : @engine.RenderV2Config = {
    ..cfg,
    total_bars: 1,
    tail_sec: 0.2,
    tape_amount: 0.0,
    sympathetic_db: -96.0,
  }
  let soft_res = @engine.render_v2_events(soft_ev, dry_cfg)
  let loud_res = @engine.render_v2_events(loud_ev, dry_cfg)
  assert_true(loud_res.qa.spectral_centroid_hz > soft_res.qa.spectral_centroid_hz)
}

///|
test "BB2-014 TapeColorStage warmth and full 4-plane spectral ducking stage mix" {
  let sr = 24000.0
  let tone_ev : Array[@engine.EngineEventV2] = [
    @engine.EngineEventV2::default(
      onset_sec=0.0,
      dur_sec=0.6,
      midi=57.0,
      synth="sine",
      velocity=0.85,
      gain=0.9,
      lpf=12000.0,
      stage_plane=@score.DepthPlane::Foreground,
      track_id=0,
    ),
    @engine.EngineEventV2::default(
      onset_sec=0.0,
      dur_sec=0.6,
      midi=64.0,
      synth="choir",
      velocity=0.75,
      gain=0.55,
      lpf=4200.0,
      wt_pos=0.4,
      stage_plane=@score.DepthPlane::Midground,
      track_id=1,
    ),
  ]
  let base = @engine.RenderV2Config::default()
  let clean_cfg : @engine.RenderV2Config = {
    ..base,
    sample_rate: sr,
    bpm: 120.0,
    total_bars: 1,
    tail_sec: 0.3,
    tape_amount: 0.0,
    sympathetic_db: -96.0,
  }
  let tape_cfg : @engine.RenderV2Config = { ..clean_cfg, tape_amount: 0.85 }
  let clean_res = @engine.render_v2_events(tone_ev, clean_cfg)
  let tape_res = @engine.render_v2_events(tone_ev, tape_cfg)
  assert_eq(clean_res.qa.non_finite_count, 0)
  assert_eq(tape_res.qa.non_finite_count, 0)
  assert_true(tape_res.qa.true_peak_dbtp <= -0.5)
  let mut sq = 0.0
  let n = clean_res.buffer.frames
  for i = 0; i < n; i = i + 1 {
    let d = tape_res.buffer.left[i] - clean_res.buffer.left[i]
    sq = sq + d * d
  }
  let rms_diff = (sq / n.to_double()).sqrt()
  assert_true(rms_diff > 0.002)

  // Full 4-plane ensemble exercising SubDry bass, FG kick+lead, MG piano+marimba, BG pad+delay+chorus
  let full_mix : Array[@engine.EngineEventV2] = [
    @engine.EngineEventV2::default(
      onset_sec=0.0,
      dur_sec=0.9,
      midi=38.0,
      synth="saw",
      ftype="ladder",
      lpf=480.0,
      resonance=1.2,
      stage_plane=@score.DepthPlane::SubDry,
      track_id=0,
    ),
    @engine.EngineEventV2::default(
      onset_sec=0.0,
      dur_sec=0.25,
      midi=36.0,
      synth="bd",
      velocity=0.95,
      gain=0.95,
      stage_plane=@score.DepthPlane::Foreground,
      track_id=1,
    ),
    @engine.EngineEventV2::default(
      onset_sec=0.5,
      dur_sec=0.25,
      midi=36.0,
      synth="bd",
      velocity=0.95,
      gain=0.95,
      stage_plane=@score.DepthPlane::Foreground,
      track_id=1,
    ),
    @engine.EngineEventV2::default(
      onset_sec=0.1,
      dur_sec=0.5,
      midi=69.0,
      synth="tzfm",
      fm=2.4,
      fmh=2.0,
      vibrato_depth=18.0,
      vibrato_delay_ms=120.0,
      stage_plane=@score.DepthPlane::Foreground,
      delay=0.25,
      track_id=2,
    ),
    @engine.EngineEventV2::default(
      onset_sec=0.6,
      dur_sec=0.5,
      midi=74.0,
      synth="tzfm",
      fm=2.0,
      fmh=2.0,
      glide_sec=0.08,
      stage_plane=@score.DepthPlane::Foreground,
      delay=0.25,
      track_id=2,
    ),
    @engine.EngineEventV2::default(
      onset_sec=0.0,
      dur_sec=1.0,
      midi=57.0,
      synth="pad",
      wt_pos=0.5,
      chorus=0.45,
      stage_plane=@score.DepthPlane::Background,
      track_id=3,
    ),
    @engine.EngineEventV2::default(
      onset_sec=0.25,
      dur_sec=0.35,
      midi=72.0,
      synth="marimba",
      stage_plane=@score.DepthPlane::Midground,
      track_id=4,
    ),
  ]
  let mix_res = @engine.render_v2_events(full_mix, tape_cfg)
  assert_eq(mix_res.qa.non_finite_count, 0)
  assert_true(mix_res.qa.true_peak_dbtp <= -0.5)
  assert_true(mix_res.poly_peak >= 2)
  assert_true(mix_res.wav_pcm16.length() > 44)
}

///|
test "BB2-014 bit-exact determinism and ScoreV3 + ExpressiveMeta bridge" {
  let sr = 24000.0
  let events : Array[@engine.EngineEventV2] = [
    @engine.EngineEventV2::default(
      onset_sec=0.0,
      dur_sec=0.5,
      midi=60.0,
      synth="glass",
      wt_pos=0.35,
      vintage=0.4,
      stage_plane=@score.DepthPlane::Midground,
      track_id=0,
    ),
    @engine.EngineEventV2::default(
      onset_sec=0.25,
      dur_sec=0.5,
      midi=67.0,
      synth="flute",
      coupled=true,
      stage_plane=@score.DepthPlane::Foreground,
      track_id=1,
    ),
  ]
  let base = @engine.RenderV2Config::default()
  let cfg : @engine.RenderV2Config = {
    ..base,
    sample_rate: sr,
    bpm: 120.0,
    total_bars: 1,
    tail_sec: 0.4,
    seed: 0x1234_5678_9ABC_DEF0UL,
  }
  let r1 = @engine.render_v2_events(events, cfg)
  let r2 = @engine.render_v2_events(events, cfg)
  assert_eq(r1.checksum_pcm16, r2.checksum_pcm16)
  assert_eq(r1.wav_pcm16, r2.wav_pcm16)
  let mut max_diff = 0.0
  for i = 0; i < r1.buffer.frames; i = i + 1 {
    let dl = (r1.buffer.left[i] - r2.buffer.left[i]).abs()
    let dr = (r1.buffer.right[i] - r2.buffer.right[i]).abs()
    if dl > max_diff {
      max_diff = dl
    }
    if dr > max_diff {
      max_diff = dr
    }
  }
  assert_eq(max_diff, 0.0)

  // Verify ScoreV3 + ExpressiveMeta round-trip through render_score_v2
  let base_score = @score.ScoreV3::default()
  let ev1 = @score.EventV3::default_note(
    onset_cycles=0.0,
    dur_cycles=0.45,
    midi_note=48.0,
    track_id=0,
    orbit=1,
    synth=@score.SynthKind::Saw,
  )
  let ev2 = @score.EventV3::default_note(
    onset_cycles=0.25,
    dur_cycles=0.45,
    midi_note=64.0,
    track_id=1,
    orbit=2,
    synth=@score.SynthKind::Wavetable,
  )
  let sc : @score.ScoreV3 = {
    ..base_score,
    cps: 0.5,
    loop_cycles: 1.0,
    sample_rate: sr,
    tracks: [
      @score.TrackV3::default(id=0, name="bass"),
      @score.TrackV3::default(id=1, name="lead"),
    ],
    events: [ev1, ev2],
  }
  let meta : @score.ExpressiveMeta = {
    ..@score.ExpressiveMeta::empty(),
    track_planes: [(0, @score.DepthPlane::SubDry), (1, @score.DepthPlane::Foreground)],
  }
  let sc_res = @engine.render_score_v2(sc, meta~)
  assert_eq(sc_res.qa.non_finite_count, 0)
  assert_eq(sc_res.voices_triggered, 2)
  assert_true(sc_res.musicality.score >= 0.0)
}
