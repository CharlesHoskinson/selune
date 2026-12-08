///|
/// BachBit v2 Parallel 3D `DepthStage` Renderer, AutoCurve Evaluator, Persistent
/// Percussion Pools, Sympathetic Bus, Spectral Ducking, Tape Coloration, and
/// Dual-Domain Technical + Musicality QA v2 (`BB2-012`, `BB2-013`, `BB2-014`).

///|
priv struct TrackCurveEval {
  mut lpf : Double?
  mut pan : Double?
  mut gain : Double?
  mut wt : Double?
  mut fm : Double?
  mut res : Double?
  mut room : Double?
  mut delay : Double?
  mut chorus : Double?
  macros : FixedArray[Double]
}

///|
fn TrackCurveEval::empty() -> TrackCurveEval {
  {
    lpf: None,
    pan: None,
    gain: None,
    wt: None,
    fm: None,
    res: None,
    room: None,
    delay: None,
    chorus: None,
    macros: FixedArray::make(8, 0.0),
  }
}

///|
fn TrackCurveEval::reset(self : TrackCurveEval) -> Unit {
  self.lpf = None
  self.pan = None
  self.gain = None
  self.wt = None
  self.fm = None
  self.res = None
  self.room = None
  self.delay = None
  self.chorus = None
  for i = 0; i < 8; i = i + 1 {
    self.macros[i] = 0.0
  }
}

///|
fn eval_track_curves_into(
  curves : Array[@score.AutoCurve],
  cycle_pos : Double,
  out : TrackCurveEval,
) -> Unit {
  out.reset()
  for curve in curves {
    let val = @score.eval_auto_curve(curve, cycle_pos)
    if val.is_nan() || val.is_inf() {
      continue
    }
    match curve.target_param {
      "lpf" | "cutoff" | "cutoff_hz" => out.lpf = Some(val)
      "pan" => out.pan = Some(val)
      "gain" => out.gain = Some(val)
      "wt" | "wt_pos" | "wavetable" => out.wt = Some(val)
      "fm" | "fm_index" => out.fm = Some(val)
      "resonance" | "res" => out.res = Some(val)
      "room" | "reverb" => out.room = Some(val)
      "delay" => out.delay = Some(val)
      "chorus" => out.chorus = Some(val)
      "macro0" => out.macros[0] = val
      "macro1" => out.macros[1] = val
      "macro2" => out.macros[2] = val
      "macro3" => out.macros[3] = val
      "macro4" => out.macros[4] = val
      "macro5" => out.macros[5] = val
      "macro6" => out.macros[6] = val
      "macro7" => out.macros[7] = val
      _ => ()
    }
  }
}

///|
fn build_tape_config(tape_amount : Double) -> @fx.TapeColorConfig {
  let a = v2_clamp(tape_amount, 0.0, 1.0)
  let base = @fx.TapeColorConfig::default()
  {
    ..base,
    head_bump_db: base.head_bump_db * a,
    hf_rolloff_mix: base.hf_rolloff_mix * a,
    drive: 1.0 + (base.drive - 1.0) * a,
    asymmetry: base.asymmetry * a,
    wow_depth_ms: base.wow_depth_ms * a,
    flutter_depth_ms: base.flutter_depth_ms * a,
    enable_air_floor: a > 0.05,
  }
}

///|
fn v2_map_synth_kind(synth : String) -> @score.SynthKind {
  match synth {
    "choir" | "glass" | "brass" | "pad" | "wavetable" =>
      @score.SynthKind::Wavetable
    "piano" | "felt" | "lute" | "cello" | "flute" | "harp" | "pluck" =>
      @score.SynthKind::KarplusStrong
    "sn" | "snare" => @score.SynthKind::DrumSnare909
    "bd" | "kick" => @score.SynthKind::DrumKick808
    "hh" | "hat" | "ch" | "oh" => @score.SynthKind::DrumHat
    "cp" | "clap" => @score.SynthKind::DrumClap
    "marimba" | "vibraphone" | "bell" | "steeldrum" | "woodblock" =>
      @score.SynthKind::Modal
    _ => map_synth_kind(synth)
  }
}

///|
fn build_synthetic_score_v3(
  events : Array[EngineEventV2],
  cfg : RenderV2Config,
) -> @score.ScoreV3 {
  let bar_sec = (60.0 / v2_clamp(cfg.bpm, 20.0, 300.0)) *
    v2_clamp(cfg.beats_per_bar, 1.0, 16.0)
  let cps = if bar_sec > 0.0 { 1.0 / bar_sec } else { 0.5 }
  let max_tid = {
    let mut m : Int32 = 0
    for ev in events {
      if ev.track_id > m {
        m = ev.track_id
      }
    }
    if m >= V2_MAX_TRACKS {
      V2_MAX_TRACKS - 1
    } else {
      m
    }
  }
  let tracks : Array[@score.TrackV3] = []
  for t = 0; t <= max_tid; t = t + 1 {
    tracks.push(@score.TrackV3::default(id=t, name="track_\{t}"))
  }
  let v3_events : Array[@score.EventV3] = []
  let mut max_end_cycle = cfg.total_bars.to_double()
  for ev in events {
    let onset_c = v2_clamp(ev.onset_sec * cps, 0.0, 1024.0)
    let dur_c = v2_clamp(ev.dur_sec * cps, 0.005, 64.0)
    if onset_c + dur_c > max_end_cycle {
      max_end_cycle = onset_c + dur_c
    }
    let tid = if ev.track_id >= 0 && ev.track_id <= max_tid {
      ev.track_id
    } else {
      0
    }
    let synth_k = v2_map_synth_kind(ev.synth)
    let base_ev = @score.EventV3::default_note(
      onset_cycles=onset_c,
      dur_cycles=dur_c,
      midi_note=v2_clamp(ev.midi, 0.0, 127.0),
      track_id=tid,
      orbit=v2_clamp(ev.orbit.to_double(), 0.0, 15.0).to_int(),
      synth=synth_k,
    )
    v3_events.push({
      ..base_ev,
      velocity: v2_clamp(ev.velocity, 0.0, 1.0),
      gain: v2_clamp(ev.gain, 0.0, 2.0),
      pan: v2_clamp(ev.pan, 0.0, 1.0),
      cutoff_hz: v2_clamp(ev.lpf, 20.0, 20000.0),
      resonance: v2_clamp(ev.resonance, 0.0, 0.99),
      fm_index: v2_clamp(ev.fm, 0.0, 32.0),
      fm_ratio: v2_clamp(ev.fmh, 0.05, 32.0),
      cut_group: ev.cut_group,
      mpe_bend: ev.mpe_bend,
      mpe_slide: ev.mpe_slide,
    })
  }
  {
    ..@score.ScoreV3::default(),
    cps: v2_clamp(cps, @score.MIN_CPS, @score.MAX_CPS),
    loop_cycles: v2_clamp(
      max_end_cycle,
      @score.MIN_LOOP_CYCLES,
      @score.MAX_LOOP_CYCLES,
    ),
    sample_rate: cfg.sample_rate,
    tracks,
    events: v3_events,
  }
}

///|
/// Convert a `ScoreV3` (plus optional `ExpressiveMeta`) into `EngineEventV2` + `RenderV2Config`.
pub fn convert_score_v3_to_v2_events(
  score : @score.ScoreV3,
  meta? : @score.ExpressiveMeta = @score.ExpressiveMeta::empty(),
) -> (Array[EngineEventV2], RenderV2Config) {
  let sec_per_cycle = if score.cps > 0.0 { 1.0 / score.cps } else { 2.0 }
  let bpm = v2_clamp(score.cps * 240.0, 20.0, 300.0)
  let out : Array[EngineEventV2] = []
  for ev in score.events {
    let plane = meta.plane_for_track(ev.track_id)
    let synth_name = match ev.synth {
      @score.SynthKind::Sine => "sine"
      @score.SynthKind::Saw => "saw"
      @score.SynthKind::Square => "square"
      @score.SynthKind::Pulse => "pulse"
      @score.SynthKind::Triangle => "triangle"
      @score.SynthKind::Supersaw => "supersaw"
      @score.SynthKind::Wavetable => "wavetable"
      @score.SynthKind::Tzfm => "tzfm"
      @score.SynthKind::KarplusStrong => "pluck"
      @score.SynthKind::Modal => "vibraphone"
      @score.SynthKind::DrumKick808 => "bd"
      @score.SynthKind::DrumSnare909 => "sn"
      @score.SynthKind::DrumHat => "hh"
      @score.SynthKind::DrumClap => "cp"
      @score.SynthKind::Sample => "sample"
      _ => "saw"
    }
    let ftype_name = match ev.filter_kind {
      @score.FilterKind::MoogLadder => "ladder"
      @score.FilterKind::SallenKey => "sallenkey"
      @score.FilterKind::Ms20 => "ms20"
      @score.FilterKind::Formant => "formant"
      @score.FilterKind::SvfHp => "hp"
      @score.FilterKind::SvfBp => "bp"
      @score.FilterKind::SvfNotch => "notch"
      @score.FilterKind::SvfLp => "svf"
    }
    let orb = if ev.orbit >= 0 && ev.orbit < score.orbits.length() {
      score.orbits[ev.orbit]
    } else {
      @score.OrbitConfig::default()
    }
    out.push(
      EngineEventV2::default(
        onset_sec=ev.onset_cycles * sec_per_cycle,
        dur_sec=ev.dur_cycles * sec_per_cycle,
        midi=ev.midi_note,
        synth=synth_name,
        velocity=ev.velocity,
        gain=ev.gain,
        pan=ev.pan,
        lpf=ev.cutoff_hz,
        resonance=ev.resonance,
        fm=ev.fm_index,
        fmh=ev.fm_ratio,
        ftype=ftype_name,
        sample_name=ev.asset_id,
        stage_plane=plane,
        room=orb.reverb_mix,
        rt60=orb.rt60,
        delay=orb.delay_mix,
        delayfb=orb.delay_fb,
        chorus=orb.chorus_mix,
        cut_group=ev.cut_group,
        orbit=ev.orbit,
        track_id=ev.track_id,
        bar_index=ev.onset_cycles.floor().to_int(),
        attack=ev.attack,
        decay=ev.decay,
        sustain=ev.sustain,
        release=ev.release,
        drive=ev.drive,
        mpe_bend=ev.mpe_bend,
        mpe_slide=ev.mpe_slide,
      ),
    )
  }
  let base_cfg = RenderV2Config::default()
  let cfg : RenderV2Config = {
    ..base_cfg,
    sample_rate: score.sample_rate,
    bpm,
    total_bars: v2_clamp(score.loop_cycles.ceil(), 1.0, 1024.0).to_int(),
    master_ceiling_db: score.master.ceiling_db,
    master_drive: score.master.drive,
    track_curves: meta.track_macros,
  }
  (out, cfg)
}

///|
/// Render `ScoreV3` + `ExpressiveMeta` directly through the BachBit v2 living stage core.
pub fn render_score_v2(
  score : @score.ScoreV3,
  meta? : @score.ExpressiveMeta = @score.ExpressiveMeta::empty(),
  cfg? : RenderV2Config? = None,
) -> RenderV2Result raise EngineError {
  let (events, derived_cfg) = convert_score_v3_to_v2_events(score, meta~)
  let eff_cfg = match cfg {
    Some(c) => c
    None => derived_cfg
  }
  render_v2_events(events, eff_cfg)
}

///|
/// Complete BachBit v2 living soundstage renderer (`BB2-012`, `BB2-013`, `BB2-014`):
/// - Persistent per-track drum & modal resonator pools (never cold-instantiated per hit)
/// - 16-sample `CtrRate` `ModMatrix` + `EnvelopedLfo` + `DriftLfo` + `LorenzChaos` + `VoiceAnalogSlop`
/// - 2D `Wavetable2DOsc` morphing & Chowning `MsegEnv` FM-index decay with Carson bound
/// - Tactile `ExciterBank` -> `CoupledStringPair` -> 12-mode `AcousticBodyResonator` + `SympatheticBus`
/// - Parallel 3D `DepthStage` (`SubDry` 0% wet mono / `Foreground` / `Midground` / `Background`)
///   + `EarlyReflections` + `HadamardFdnReverb` + `StereoDelay` + `BbdChorus`
/// - `SpectralDucker` (kick->bass low-band & lead->pad mid-band) + `TapeColorStage` + `TruePeakLimiter`
/// - Computes both Technical QA v1 and Dual-Domain Musicality QA v2!
pub fn render_v2_events(
  events : Array[EngineEventV2],
  cfg : RenderV2Config,
) -> RenderV2Result raise EngineError {
  let sr = cfg.sample_rate
  if sr < 8000.0 || sr > 192000.0 || sr.is_nan() || sr.is_inf() {
    raise InvalidParam("v2 sample_rate must be in [8000, 192000]")
  }
  let bpm = v2_clamp(cfg.bpm, 20.0, 300.0)
  let beats_per_bar = v2_clamp(cfg.beats_per_bar, 1.0, 16.0)
  let bar_sec = (60.0 / bpm) * beats_per_bar
  let cps = 1.0 / bar_sec
  let max_poly = if cfg.max_polyphony < 4 { 4 } else { cfg.max_polyphony }

  // Determine total render length from max(total_bars * bar_sec, max(ev.onset + ev.dur)) + tail_sec
  let mut content_sec = cfg.total_bars.to_double() * bar_sec
  for ev in events {
    let e_end = ev.onset_sec + ev.dur_sec
    if e_end > content_sec {
      content_sec = e_end
    }
  }
  let total_sec = content_sec + v2_clamp(cfg.tail_sec, 0.05, 16.0)
  let total_frames = (total_sec * sr).ceil().to_int()
  if total_frames <= 0 || total_frames > 48000 * 600 {
    raise InvalidParam("v2 total_frames out of safe render bounds")
  }

  // Sort event schedule by exact onset sample frame
  let schedule : Array[(Int64, Int32, EngineEventV2)] = []
  for idx = 0; idx < events.length(); idx = idx + 1 {
    let ev = events[idx]
    let f = (v2_clamp(ev.onset_sec, 0.0, total_sec) * sr).round().to_int64()
    schedule.push((f, idx, ev))
  }
  schedule.sort_by((a, b) => {
    let c = a.0.compare(b.0)
    if c != 0 {
      c
    } else {
      a.1.compare(b.1)
    }
  })

  // Initialize tuning table, cached 2D wavetables, and per-track persistent pools + curve slots
  let tuning = resolve_tuning(cfg.tuning)
  let wt_cache = V2WavetableCache::new()
  let mut max_tid : Int32 = 0
  for ev in events {
    if ev.track_id > max_tid && ev.track_id < V2_MAX_TRACKS {
      max_tid = ev.track_id
    }
  }
  let num_tracks = max_tid + 1
  let pools : Array[PersistentTrackPool] = []
  let track_curve_lists : Array[Array[@score.AutoCurve]] = []
  let track_evals : Array[TrackCurveEval] = []
  let track_prev_freq : FixedArray[Double] = FixedArray::make(num_tracks, 0.0)
  for t = 0; t < num_tracks; t = t + 1 {
    pools.push(PersistentTrackPool::new(sr, t, cfg.seed))
    track_curve_lists.push([])
    track_evals.push(TrackCurveEval::empty())
  }
  for entry in cfg.track_curves {
    let (tid, curves) = entry
    if tid >= 0 && tid < num_tracks {
      for c in curves {
        track_curve_lists[tid].push(c)
      }
    }
  }

  // Initialize parallel 3D DepthStage, SympatheticBus, kick->bass SpectralDucker, TapeColorStage, MasterBus
  let stage = @fx.DepthStage::new(
    sr,
    room_preset=cfg.room_preset,
    hall_rt60=v2_clamp(cfg.hall_rt60, 0.25, 10.0),
    delay_bpm=bpm,
  ) catch {
    e => raise FxFailed(Debug::to_repr(e).to_string())
  }
  let symp_enabled = cfg.sympathetic_db > -89.0
  let symp_bus = @phys.SympatheticBus::new(
    sample_rate=sr,
    feed_db=v2_clamp(cfg.sympathetic_db, -60.0, -3.0),
  )
  if !cfg.sympathetic_chord_hz.is_empty() {
    symp_bus.tune_chord(cfg.sympathetic_chord_hz)
  }
  let kick_bass_ducker = @fx.SpectralDucker::new(
    sr,
    @fx.SpectralDuckerConfig::default(),
  ) catch {
    e => raise FxFailed(Debug::to_repr(e).to_string())
  }
  let tape_enabled = cfg.tape_amount > 0.001
  let tape_stage = @fx.TapeColorStage::new(
    sr,
    build_tape_config(cfg.tape_amount),
    seed=cfg.seed ^ 0x7A9E_C010UL,
  ) catch {
    e => raise FxFailed(Debug::to_repr(e).to_string())
  }
  let dc_l = @fx.DcBlocker::new(sr, cutoff_hz=12.0)
  let dc_r = @fx.DcBlocker::new(sr, cutoff_hz=12.0)
  let master_cfg : @fx.MasterBusConfig = {
    ..@fx.MasterBusConfig::default(),
    input_gain_db: 1.5,
    sat_drive: 1.0 + v2_clamp(cfg.master_drive, 0.0, 1.0) * 1.5,
    sat_mix: v2_clamp(cfg.master_drive, 0.0, 1.0) * 0.45,
    ceiling_dbfs: v2_clamp(cfg.master_ceiling_db, -6.0, -0.1),
  }
  let master = @fx.MasterBus::new(sr, master_cfg) catch {
    e => raise FxFailed(Debug::to_repr(e).to_string())
  }

  let out_buf = match @rt.StereoBuffer::new(total_frames, sample_rate=sr.to_int()) {
    Ok(b) => b
    Err(e) => raise RuntimeFailed(Debug::to_repr(e).to_string())
  }

  let voices : Array[ActiveVoiceV2] = []
  let mut ev_cursor = 0
  let mut voices_triggered : Int32 = 0
  let mut poly_peak : Int32 = 0
  let mut any_non_subdry = false
  let mut kick_ducker_armed = false
  let mut total_wet_energy = 0.0

  for f = 0; f < total_frames; f = f + 1 {
    let frame64 = f.to_int64()

    // 1. Trigger all events landing on exact sample `frame64`
    while ev_cursor < schedule.length() && schedule[ev_cursor].0 <= frame64 {
      let (_, orig_idx, ev) = schedule[ev_cursor]
      ev_cursor = ev_cursor + 1
      if ev.stage_plane != @score.DepthPlane::SubDry {
        any_non_subdry = true
      }
      let tid = if ev.track_id >= 0 && ev.track_id < num_tracks {
        ev.track_id
      } else {
        0
      }
      // Apply cut-group choke to existing voices and persistent hi-hat pool
      if ev.cut_group >= 0 {
        for v in voices {
          if v.active && v.cut_group == ev.cut_group && v.steal_frames_left == 0 {
            v.steal_frames_left = v.steal_fade_total
          }
        }
        if pools[tid].hat_active && pools[tid].cut_group == ev.cut_group {
          pools[tid].hat.choke()
        }
      }
      if v2_is_percussion_or_modal(ev.synth) {
        if ev.synth == "bd" || ev.synth == "kick" {
          kick_ducker_armed = true
        }
        let freq = v2_midi_to_freq(tuning, ev.midi)
        pools[tid].trigger_event(ev, freq)
        voices_triggered = voices_triggered + 1
      } else {
        // Count non-stealing active melodic voices and enforce bounded polyphony
        let mut active_n : Int32 = 0
        let mut oldest_idx = -1
        for vi = 0; vi < voices.length(); vi = vi + 1 {
          if voices[vi].active && voices[vi].steal_frames_left == 0 {
            active_n = active_n + 1
            if oldest_idx < 0 {
              oldest_idx = vi
            }
          }
        }
        if active_n >= max_poly && oldest_idx >= 0 {
          voices[oldest_idx].steal_frames_left = voices[oldest_idx].steal_fade_total
        }
        let v_seed_u = ((cfg.seed ^
          (orig_idx.to_int64().reinterpret_as_uint64() * 0x9E37_79B9UL) ^
          (frame64.reinterpret_as_uint64() * 0xBF58_476DUL)) &
          0xFFFF_FFFFUL).to_uint()
        let safe_seed = if v_seed_u == 0U { 0xA5A5_5A5AU } else { v_seed_u }
        let prev_f = track_prev_freq[tid]
        let voice = spawn_voice_v2(
          ev,
          frame64,
          sr,
          tuning,
          wt_cache,
          safe_seed,
          prev_f,
        )
        track_prev_freq[tid] = voice.base_freq_hz
        // Reuse an inactive slot if available (zero steady-state voice array growth)
        let mut placed = false
        for vi = 0; vi < voices.length(); vi = vi + 1 {
          if !voices[vi].active {
            voices[vi] = voice
            placed = true
            break
          }
        }
        if !placed {
          voices.push(voice)
        }
        voices_triggered = voices_triggered + 1
        let mut cur_busy : Int32 = 0
        for v in voices {
          if v.active {
            cur_busy = cur_busy + 1
          }
        }
        if cur_busy > poly_peak {
          poly_peak = cur_busy
        }
      }
    }

    // 2. Evaluate 16-sample CtrRate AutoCurves & per-voice ModMatrix
    if f % V2_CTR_BLOCK == 0 {
      let cycle_pos = (f.to_double() / sr) * cps
      for t = 0; t < num_tracks; t = t + 1 {
        if !track_curve_lists[t].is_empty() {
          eval_track_curves_into(track_curve_lists[t], cycle_pos, track_evals[t])
          match track_evals[t].room {
            Some(r) => stage.set_hall_rt60(v2_clamp(0.4 + r * 4.5, 0.3, 8.0))
            None => ()
          }
        }
      }
      for v in voices {
        if v.active {
          let tid = if v.track_id >= 0 && v.track_id < num_tracks {
            v.track_id
          } else {
            0
          }
          let te = track_evals[tid]
          v.eval_control_block(
            sr,
            cps,
            te.lpf,
            te.pan,
            te.gain,
            te.wt,
            te.fm,
            te.res,
            te.macros,
          )
        }
      }
    }

    // 3. Accumulate voices & persistent pools into SubDry vs Spatial Planes + SympatheticBus
    let mut sub_bass_l = 0.0
    let mut sub_bass_r = 0.0
    let mut sub_drum_l = 0.0
    let mut sub_drum_r = 0.0
    let mut kick_key_mono = 0.0
    let mut symp_in = 0.0

    for v in voices {
      if !v.active {
        continue
      }
      let (vl, vr, s_feed) = v.tick(frame64, sr)
      symp_in = symp_in + s_feed
      if v.stage_plane == @score.DepthPlane::SubDry {
        sub_bass_l = sub_bass_l + vl
        sub_bass_r = sub_bass_r + vr
      } else {
        let tid = if v.track_id >= 0 && v.track_id < num_tracks {
          v.track_id
        } else {
          0
        }
        let te = track_evals[tid]
        let del_s = match te.delay {
          Some(d) => v2_clamp(d, 0.0, 1.0)
          None => v.delay_send
        }
        let ch_s = match te.chorus {
          Some(c) => v2_clamp(c, 0.0, 1.0)
          None => v.chorus_send
        }
        stage.feed_plane(
          v2_to_fx_plane(v.stage_plane),
          @fx.StereoFrame::new(vl, vr),
          extra_delay_send=del_s,
          chorus_send=ch_s,
        )
      }
    }

    for t = 0; t < num_tracks; t = t + 1 {
      let pool = pools[t]
      if !pool.kick_active &&
        !pool.snare_active &&
        !pool.hat_active &&
        !pool.clap_active &&
        !pool.modal_active {
        continue
      }
      let (pl, pr, k_mono) = pool.tick()
      kick_key_mono = kick_key_mono + k_mono
      if pool.plane == @score.DepthPlane::SubDry {
        sub_drum_l = sub_drum_l + pl
        sub_drum_r = sub_drum_r + pr
      } else {
        stage.feed_plane(
          v2_to_fx_plane(pool.plane),
          @fx.StereoFrame::new(pl, pr),
          extra_delay_send=pool.delay,
          chorus_send=pool.chorus,
        )
      }
    }

    // 4. Kick -> SubDry low-band SpectralDucker (keeps SubDry 0% wet mono while carving kick punch)
    let sub_bass_frame = if kick_ducker_armed {
      kick_bass_ducker.tick_low_only(
        @fx.StereoFrame::new(sub_bass_l, sub_bass_r),
        @fx.StereoFrame::new(kick_key_mono, kick_key_mono),
      )
    } else {
      @fx.StereoFrame::new(sub_bass_l, sub_bass_r)
    }
    let sub_l = sub_bass_frame.left + sub_drum_l
    let sub_r = sub_bass_frame.right + sub_drum_r
    if sub_l != 0.0 || sub_r != 0.0 {
      stage.feed_plane(@fx.StagePlane::SubDry, @fx.StereoFrame::new(sub_l, sub_r))
    }

    // 5. Sympathetic 6-string bus fed exclusively by non-SubDry acoustic strings
    if symp_enabled && any_non_subdry && symp_in != 0.0 {
      let (sl, sr_v) = symp_bus.tick(symp_in)
      stage.feed_plane(
        @fx.StagePlane::Midground,
        @fx.StereoFrame::new(v2_sanitize(sl), v2_sanitize(sr_v)),
      )
    } else if symp_enabled && any_non_subdry {
      let (sl, sr_v) = symp_bus.tick(0.0)
      if sl != 0.0 || sr_v != 0.0 {
        stage.feed_plane(
          @fx.StagePlane::Midground,
          @fx.StereoFrame::new(v2_sanitize(sl), v2_sanitize(sr_v)),
        )
      }
    }

    // 6. Parallel 3D DepthStage tick (EarlyReflections + FDN Hall + Delay + BbdChorus + FG->BG Mid Duck)
    let st_out = stage.tick_split()
    total_wet_energy = total_wet_energy +
      st_out.wet.left * st_out.wet.left +
      st_out.wet.right * st_out.wet.right

    // 7. Physical Tape Coloration + DC Blocker + Studio MasterBus (TruePeakLimiter -1 dBTP)
    let colored = if tape_enabled {
      tape_stage.tick(st_out.total)
    } else {
      st_out.total
    }
    let clean = @fx.StereoFrame::new(
      dc_l.process_sample(v2_sanitize(colored.left)),
      dc_r.process_sample(v2_sanitize(colored.right)),
    )
    let mastered = master.process_frame(clean)
    out_buf.left[f] = v2_sanitize(mastered.left)
    out_buf.right[f] = v2_sanitize(mastered.right)
  }

  let subdry_wet_energy = if any_non_subdry { 0.0 } else { total_wet_energy }

  // 8. Encode PCM16 WAV + compute BOTH Technical QA v1 AND Dual-Domain Musicality QA v2
  let wav_pcm16 = match @rt.encode_wav_pcm16(out_buf, dither=false) {
    Ok(b) => b
    Err(e) => raise RuntimeFailed(Debug::to_repr(e).to_string())
  }
  let qa = @qa.evaluate_stereo_qa(
    out_buf.left,
    out_buf.right,
    sr,
    cfg.master_ceiling_db + 0.5,
  )
  let audio_sample = @samp.AudioSample::stereo(
    sr.to_int(),
    out_buf.left,
    out_buf.right,
  )
  let loudness = @samp.measure_loudness(audio_sample)
  let score_v3 = build_synthetic_score_v3(events, cfg)
  let left_arr = Array::makei(total_frames, i => out_buf.left[i])
  let right_arr = Array::makei(total_frames, i => out_buf.right[i])
  let musicality = @qa.evaluate_musicality_v2(
    score_v3,
    left_arr,
    right_arr,
    sr,
    cfg.musicality_profile,
  )

  {
    buffer: out_buf,
    wav_pcm16,
    qa,
    loudness,
    musicality,
    voices_triggered,
    poly_peak,
    subdry_wet_energy,
    checksum_pcm16: out_buf.checksum_pcm16(),
  }
}
