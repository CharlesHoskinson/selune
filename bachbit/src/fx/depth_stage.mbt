///|
/// Physical 3D soundstage depth planes enforcing ITDG pre-delay inversion, HF air absorption,
/// direct-to-reverberant ratio, and zero sub-bass reverb pollution (`BB2-014`).
#derive(Debug, Eq)
pub(all) enum StagePlane {
  SubDry
  Foreground
  Midground
  Background
}

///|
/// Acoustic profile for a `StagePlane` (inspectable by engine, specs, and QA gates).
#derive(Debug, Eq)
pub(all) struct StagePlaneParams {
  pre_delay_ms : Double
  air_lpf_hz : Double
  hall_send : Double
  er_send : Double
  delay_send : Double
  direct_gain : Double
  stereo_width : Double
}

///|
/// Canonical physical depth parameters enforcing ITDG pre-delay inversion:
/// `SubDry`: 0 ms, strictly 0.0 wet send, mono;
/// `Foreground`: 38 ms pre-delay, 18 kHz air LPF, 0.10 hall send;
/// `Midground`: 18 ms pre-delay, 8.5 kHz air LPF, 0.28 hall send;
/// `Background`: 4 ms pre-delay, 4.2 kHz air LPF, 0.65 hall send + wide bass-mono stereo.
pub fn StagePlane::params(self : StagePlane) -> StagePlaneParams {
  match self {
    SubDry =>
      {
        pre_delay_ms: 0.0,
        air_lpf_hz: 20000.0,
        hall_send: 0.0,
        er_send: 0.0,
        delay_send: 0.0,
        direct_gain: 1.0,
        stereo_width: 0.0,
      }
    Foreground =>
      {
        pre_delay_ms: 38.0,
        air_lpf_hz: 18000.0,
        hall_send: 0.10,
        er_send: 0.12,
        delay_send: 0.08,
        direct_gain: 1.0,
        stereo_width: 0.85,
      }
    Midground =>
      {
        pre_delay_ms: 18.0,
        air_lpf_hz: 8500.0,
        hall_send: 0.28,
        er_send: 0.25,
        delay_send: 0.18,
        direct_gain: 0.82,
        stereo_width: 1.05,
      }
    Background =>
      {
        pre_delay_ms: 4.0,
        air_lpf_hz: 4200.0,
        hall_send: 0.65,
        er_send: 0.45,
        delay_send: 0.22,
        direct_gain: 0.60,
        stereo_width: 1.30,
      }
  }
}

///|
/// Stereo output breakdown from one `DepthStage::tick_split()` step, separating dry and wet sums
/// for exact acoustic telemetry and `SubDry` zero-bleed verification.
#derive(Debug, Eq)
pub(all) struct DepthStageOut {
  dry : StereoFrame
  wet : StereoFrame
  total : StereoFrame
}

///|
/// Parallel 3D soundstage bus engine routing `SubDry`, `Foreground`, `Midground`, and `Background`
/// through per-plane air-absorption filters, ITDG-inverted pre-delay lines (`38ms > 18ms > 4ms`),
/// shared `EarlyReflections`, `HadamardFdnReverb`, `StereoDelay`, `BbdChorus`, `StereoPhaser`,
/// wide bass-mono `MidSideImager`, and `SpectralDucker` — with zero per-sample heap allocations.
pub struct DepthStage {
  // Per-plane air-absorption lowpass filters (2-pole Butterworth for crisp physical distance cue)
  priv fg_air_l : Biquad
  priv fg_air_r : Biquad
  priv mg_air_l : Biquad
  priv mg_air_r : Biquad
  priv bg_air_l : Biquad
  priv bg_air_r : Biquad
  // Per-plane ITDG pre-delay lines feeding shared ER + FDN hall (SubDry has NO wet path!)
  priv fg_predelay_l : DelayLine
  priv fg_predelay_r : DelayLine
  priv fg_predelay_samples : Int
  priv mg_predelay_l : DelayLine
  priv mg_predelay_r : DelayLine
  priv mg_predelay_samples : Int
  priv bg_predelay_l : DelayLine
  priv bg_predelay_r : DelayLine
  priv bg_predelay_samples : Int
  // Shared parallel spatial & modulation FX buses
  priv early_reflections : EarlyReflections
  priv hall_reverb : HadamardFdnReverb
  priv tempo_delay : StereoDelay
  priv chorus : BbdChorus
  priv phaser : StereoPhaser
  priv bg_imager : MidSideImager
  priv mg_imager : MidSideImager
  priv spectral_ducker : SpectralDucker
  // Per-sample accumulators (cleared automatically on tick)
  priv mut in_sub_l : Double
  priv mut in_sub_r : Double
  priv mut in_fg_l : Double
  priv mut in_fg_r : Double
  priv mut in_mg_l : Double
  priv mut in_mg_r : Double
  priv mut in_bg_l : Double
  priv mut in_bg_r : Double
  priv mut extra_delay_l : Double
  priv mut extra_delay_r : Double
  priv mut chorus_in_l : Double
  priv mut chorus_in_r : Double
  priv mut phaser_in_l : Double
  priv mut phaser_in_r : Double
  priv mut chorus_ever_fed : Bool
  priv mut phaser_ever_fed : Bool
}

///|
/// Construct a preallocated parallel 3D `DepthStage`.
pub fn DepthStage::new(
  sample_rate : Double,
  room_preset? : RoomSpacePreset = ConcertHall,
  hall_rt60? : Double = 2.6,
  delay_bpm? : Double = 112.0,
) -> DepthStage raise FxError {
  guard sample_rate > 0.0 && sample_rate.is_finite() else {
    raise InvalidSampleRate(sr=sample_rate)
  }
  let fg_p = StagePlane::Foreground.params()
  let mg_p = StagePlane::Midground.params()
  let bg_p = StagePlane::Background.params()
  let fg_pd = (fg_p.pre_delay_ms * 0.001 * sample_rate).round().to_int()
  let mg_pd = (mg_p.pre_delay_ms * 0.001 * sample_rate).round().to_int()
  let bg_pd = (bg_p.pre_delay_ms * 0.001 * sample_rate).round().to_int()
  let fg_pre = if fg_pd < 4 { 4 } else { fg_pd }
  let mg_pre = if mg_pd < 2 { 2 } else { mg_pd }
  let bg_pre = if bg_pd < 1 { 1 } else { bg_pd }
  let early_reflections = EarlyReflections::new(
    sample_rate,
    preset=room_preset,
    mix=1.0,
  )
  // Internal FDN pre_delay is 0.0 because each DepthPlane owns its exact ITDG pre-delay line!
  let hall_reverb = HadamardFdnReverb::new(sample_rate, {
    ..FdnReverbConfig::default(),
    rt60_sec: clamp_double(hall_rt60, 0.25, 12.0),
    damping_hz: 5200.0,
    pre_delay_sec: 0.0,
    mix: 1.0,
    stereo_width: 1.0,
  })
  let tempo_delay = StereoDelay::new(sample_rate, {
    ..StereoDelayConfig::default(),
    feedback: 0.36,
    cross_feedback: 0.22,
    damping_hz: 4800.0,
    mix: 1.0,
  })
  tempo_delay.set_tempo_sync(delay_bpm, 0.5, 0.75)
  let chorus = BbdChorus::new(sample_rate, {
    ..BbdChorusConfig::default(),
    mix: 1.0,
  })
  let phaser = StereoPhaser::new(sample_rate, {
    ..StereoPhaserConfig::default(),
    stages: 6,
    depth: 0.85,
  })
  let bg_imager = MidSideImager::new(
    sample_rate,
    width=bg_p.stereo_width,
    bass_mono_hz=120.0,
  )
  let mg_imager = MidSideImager::new(
    sample_rate,
    width=mg_p.stereo_width,
    bass_mono_hz=120.0,
  )
  let spectral_ducker = SpectralDucker::new(
    sample_rate,
    SpectralDuckerConfig::default(),
  )
  {
    fg_air_l: Biquad::butterworth_lowpass(sample_rate, fg_p.air_lpf_hz),
    fg_air_r: Biquad::butterworth_lowpass(sample_rate, fg_p.air_lpf_hz),
    mg_air_l: Biquad::butterworth_lowpass(sample_rate, mg_p.air_lpf_hz),
    mg_air_r: Biquad::butterworth_lowpass(sample_rate, mg_p.air_lpf_hz),
    bg_air_l: Biquad::butterworth_lowpass(sample_rate, bg_p.air_lpf_hz),
    bg_air_r: Biquad::butterworth_lowpass(sample_rate, bg_p.air_lpf_hz),
    fg_predelay_l: DelayLine::new(fg_pre + 8),
    fg_predelay_r: DelayLine::new(fg_pre + 8),
    fg_predelay_samples: fg_pre,
    mg_predelay_l: DelayLine::new(mg_pre + 8),
    mg_predelay_r: DelayLine::new(mg_pre + 8),
    mg_predelay_samples: mg_pre,
    bg_predelay_l: DelayLine::new(bg_pre + 8),
    bg_predelay_r: DelayLine::new(bg_pre + 8),
    bg_predelay_samples: bg_pre,
    early_reflections,
    hall_reverb,
    tempo_delay,
    chorus,
    phaser,
    bg_imager,
    mg_imager,
    spectral_ducker,
    in_sub_l: 0.0,
    in_sub_r: 0.0,
    in_fg_l: 0.0,
    in_fg_r: 0.0,
    in_mg_l: 0.0,
    in_mg_r: 0.0,
    in_bg_l: 0.0,
    in_bg_r: 0.0,
    extra_delay_l: 0.0,
    extra_delay_r: 0.0,
    chorus_in_l: 0.0,
    chorus_in_r: 0.0,
    phaser_in_l: 0.0,
    phaser_in_r: 0.0,
    chorus_ever_fed: false,
    phaser_ever_fed: false,
  }
}

///|
/// Return the exact integer ITDG pre-delay in samples for `plane`.
/// Invariant: `predelay_samples(Foreground) > predelay_samples(Midground) > predelay_samples(Background) > predelay_samples(SubDry) == 0`.
pub fn DepthStage::predelay_samples(
  self : DepthStage,
  plane : StagePlane,
) -> Int {
  match plane {
    SubDry => 0
    Foreground => self.fg_predelay_samples
    Midground => self.mg_predelay_samples
    Background => self.bg_predelay_samples
  }
}

///|
/// Update background and midground stereo widths dynamically across song sections.
pub fn DepthStage::set_section_width(
  self : DepthStage,
  bg_width : Double,
  mg_width : Double,
) -> Unit {
  self.bg_imager.set_width(bg_width)
  self.mg_imager.set_width(mg_width)
}

///|
/// Update shared hall FDN RT60 decay time in seconds.
pub fn DepthStage::set_hall_rt60(self : DepthStage, rt60_sec : Double) -> Unit {
  self.hall_reverb.set_rt60(rt60_sec)
}

///|
/// Synchronize the parallel stereo delay bus to `bpm` and L/R beat subdivisions.
pub fn DepthStage::set_delay_tempo(
  self : DepthStage,
  bpm : Double,
  beats_l : Double,
  beats_r : Double,
) -> Unit {
  self.tempo_delay.set_tempo_sync(bpm, beats_l, beats_r)
}

///|
/// Clear per-sample plane input accumulators without modifying stateful DSP history.
pub fn DepthStage::clear_sends(self : DepthStage) -> Unit {
  self.in_sub_l = 0.0
  self.in_sub_r = 0.0
  self.in_fg_l = 0.0
  self.in_fg_r = 0.0
  self.in_mg_l = 0.0
  self.in_mg_r = 0.0
  self.in_bg_l = 0.0
  self.in_bg_r = 0.0
  self.extra_delay_l = 0.0
  self.extra_delay_r = 0.0
  self.chorus_in_l = 0.0
  self.chorus_in_r = 0.0
  self.phaser_in_l = 0.0
  self.phaser_in_r = 0.0
}

///|
/// Accumulate a stereo voice signal into `plane` for the current sample frame.
/// `SubDry` strictly ignores all delay/chorus/phaser/reverb send requests (zero wet bleed!).
pub fn DepthStage::feed_plane(
  self : DepthStage,
  plane : StagePlane,
  input : StereoFrame,
  extra_delay_send? : Double = 0.0,
  chorus_send? : Double = 0.0,
  phaser_send? : Double = 0.0,
) -> Unit {
  match plane {
    SubDry => {
      // Strictly mono, strictly 0.0 wet send enforced structurally
      let mono = 0.5 * (input.left + input.right)
      self.in_sub_l = self.in_sub_l + mono
      self.in_sub_r = self.in_sub_r + mono
    }
    Foreground => {
      self.in_fg_l = self.in_fg_l + input.left
      self.in_fg_r = self.in_fg_r + input.right
      self.add_optional_mod_sends(input, extra_delay_send, chorus_send, phaser_send)
    }
    Midground => {
      self.in_mg_l = self.in_mg_l + input.left
      self.in_mg_r = self.in_mg_r + input.right
      self.add_optional_mod_sends(input, extra_delay_send, chorus_send, phaser_send)
    }
    Background => {
      self.in_bg_l = self.in_bg_l + input.left
      self.in_bg_r = self.in_bg_r + input.right
      self.add_optional_mod_sends(input, extra_delay_send, chorus_send, phaser_send)
    }
  }
}

///|
fn DepthStage::add_optional_mod_sends(
  self : DepthStage,
  input : StereoFrame,
  extra_delay_send : Double,
  chorus_send : Double,
  phaser_send : Double,
) -> Unit {
  let ds = clamp_double(extra_delay_send, 0.0, 1.0)
  if ds > 0.0 {
    self.extra_delay_l = self.extra_delay_l + input.left * ds
    self.extra_delay_r = self.extra_delay_r + input.right * ds
  }
  let cs = clamp_double(chorus_send, 0.0, 1.0)
  if cs > 0.0 {
    self.chorus_in_l = self.chorus_in_l + input.left * cs
    self.chorus_in_r = self.chorus_in_r + input.right * cs
    self.chorus_ever_fed = true
  }
  let ps = clamp_double(phaser_send, 0.0, 1.0)
  if ps > 0.0 {
    self.phaser_in_l = self.phaser_in_l + input.left * ps
    self.phaser_in_r = self.phaser_in_r + input.right * ps
    self.phaser_ever_fed = true
  }
}

///|
/// Advance all 4 planes and shared parallel wet/modulation buses by one frame, returning
/// separate `dry`, `wet`, and `total` stereo outputs (zero heap allocations).
pub fn DepthStage::tick_split(self : DepthStage) -> DepthStageOut {
  let fg_p = StagePlane::Foreground.params()
  let mg_p = StagePlane::Midground.params()
  let bg_p = StagePlane::Background.params()

  // 1. Per-plane air absorption & stereo imaging (SubDry stays pristine dry mono)
  let sub_dry = StereoFrame::new(self.in_sub_l, self.in_sub_r)
  let fg_dry = StereoFrame::new(
    self.fg_air_l.process(self.in_fg_l) * fg_p.direct_gain,
    self.fg_air_r.process(self.in_fg_r) * fg_p.direct_gain,
  )
  let mg_raw = StereoFrame::new(
    self.mg_air_l.process(self.in_mg_l) * mg_p.direct_gain,
    self.mg_air_r.process(self.in_mg_r) * mg_p.direct_gain,
  )
  let mg_dry = self.mg_imager.process_frame(mg_raw)
  let bg_raw = StereoFrame::new(
    self.bg_air_l.process(self.in_bg_l) * bg_p.direct_gain,
    self.bg_air_r.process(self.in_bg_r) * bg_p.direct_gain,
  )
  let bg_wide = self.bg_imager.process_frame(bg_raw)
  // Foreground mid presence dynamically carves a clear pocket in Background pads
  let bg_dry = self.spectral_ducker.tick_mid_only(bg_wide, fg_dry)

  let dry = StereoFrame::new(
    sub_dry.left + fg_dry.left + mg_dry.left + bg_dry.left,
    sub_dry.right + fg_dry.right + mg_dry.right + bg_dry.right,
  )

  // 2. Per-plane ITDG-inverted pre-delay lines feeding shared EarlyReflections + FDN hall
  let fg_pd_l = self.fg_predelay_l.push_and_read_int(self.in_fg_l, self.fg_predelay_samples)
  let fg_pd_r = self.fg_predelay_r.push_and_read_int(self.in_fg_r, self.fg_predelay_samples)
  let mg_pd_l = self.mg_predelay_l.push_and_read_int(mg_raw.left, self.mg_predelay_samples)
  let mg_pd_r = self.mg_predelay_r.push_and_read_int(mg_raw.right, self.mg_predelay_samples)
  let bg_pd_l = self.bg_predelay_l.push_and_read_int(bg_raw.left, self.bg_predelay_samples)
  let bg_pd_r = self.bg_predelay_r.push_and_read_int(bg_raw.right, self.bg_predelay_samples)

  let er_in_l = fg_pd_l * fg_p.er_send + mg_pd_l * mg_p.er_send + bg_pd_l * bg_p.er_send
  let er_in_r = fg_pd_r * fg_p.er_send + mg_pd_r * mg_p.er_send + bg_pd_r * bg_p.er_send
  let (er_l, er_r) = self.early_reflections.tick_wet(er_in_l, er_in_r)

  // Early reflections diffuse smoothly into the shared Hadamard FDN hall along with plane hall sends
  let hall_in = StereoFrame::new(
    fg_pd_l * fg_p.hall_send + mg_pd_l * mg_p.hall_send + bg_pd_l * bg_p.hall_send + er_l * 0.35,
    fg_pd_r * fg_p.hall_send + mg_pd_r * mg_p.hall_send + bg_pd_r * bg_p.hall_send + er_r * 0.35,
  )
  let hall_wet = self.hall_reverb.process_frame(hall_in)

  // 3. Parallel tempo-synced delay send (strictly excludes SubDry)
  let del_in = StereoFrame::new(
    fg_dry.left * fg_p.delay_send + mg_dry.left * mg_p.delay_send + bg_dry.left * bg_p.delay_send + self.extra_delay_l,
    fg_dry.right * fg_p.delay_send + mg_dry.right * mg_p.delay_send + bg_dry.right * bg_p.delay_send + self.extra_delay_r,
  )
  let del_wet = self.tempo_delay.process_frame(del_in)

  // 4. Optional parallel BBD Chorus & Stereo Phaser modulation sends
  let ch_wet = if self.chorus_ever_fed {
    self.chorus.process_frame(StereoFrame::new(self.chorus_in_l, self.chorus_in_r))
  } else {
    StereoFrame::zero()
  }
  let ph_wet = if self.phaser_ever_fed {
    self.phaser.process_frame(StereoFrame::new(self.phaser_in_l, self.phaser_in_r))
  } else {
    StereoFrame::zero()
  }

  let wet = StereoFrame::new(
    er_l * 0.55 + hall_wet.left + del_wet.left + ch_wet.left + ph_wet.left,
    er_r * 0.55 + hall_wet.right + del_wet.right + ch_wet.right + ph_wet.right,
  )
  let total = StereoFrame::new(dry.left + wet.left, dry.right + wet.right)

  // Auto-clear accumulators for next frame
  self.clear_sends()
  { dry, wet, total }
}

///|
/// Advance the stage one frame and return the summed stereo output.
pub fn DepthStage::tick(self : DepthStage) -> StereoFrame {
  self.tick_split().total
}

///|
/// Convenience helper routing a single stereo signal into one `plane` and returning `(dry, wet)`.
pub fn DepthStage::process_single_plane(
  self : DepthStage,
  plane : StagePlane,
  input : StereoFrame,
) -> (StereoFrame, StereoFrame) {
  self.clear_sends()
  self.feed_plane(plane, input)
  let out = self.tick_split()
  (out.dry, out.wet)
}

///|
/// Reset every filter, pre-delay line, spatial bus, modulation bus, and spectral ducker.
pub fn DepthStage::reset(self : DepthStage) -> Unit {
  self.fg_air_l.reset()
  self.fg_air_r.reset()
  self.mg_air_l.reset()
  self.mg_air_r.reset()
  self.bg_air_l.reset()
  self.bg_air_r.reset()
  self.fg_predelay_l.clear()
  self.fg_predelay_r.clear()
  self.mg_predelay_l.clear()
  self.mg_predelay_r.clear()
  self.bg_predelay_l.clear()
  self.bg_predelay_r.clear()
  self.early_reflections.reset()
  self.hall_reverb.reset()
  self.tempo_delay.reset()
  self.chorus.reset()
  self.phaser.reset()
  self.bg_imager.reset()
  self.mg_imager.reset()
  self.spectral_ducker.reset()
  self.chorus_ever_fed = false
  self.phaser_ever_fed = false
  self.clear_sends()
}
