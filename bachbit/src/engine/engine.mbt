///|
/// Unified end-to-end BachBit audio engine wiring all 13 MoonBit 1.0 RC1
/// packages together: zero-eval .wzr DSL -> exact rational/harmony/microtonal
/// Score v3 IR -> acyclic Audio Graph DAG -> dual-prelude proved kernel guards
/// -> alias-free Synth/Physical/ZDF/FDN/Mastering DSP -> WAV & Spectral QA.

///|
#derive(Debug, Eq)
pub(all) suberror EngineError {
  DslCompileFailed(String)
  ScoreInvalid(String)
  GraphInvalid(String)
  FxFailed(String)
  RuntimeFailed(String)
  InvalidParam(String)
}

///|
pub(all) struct RenderResult {
  buffer : @rt.StereoBuffer
  wav_pcm16 : Bytes
  qa : @qa.AudioQaReport
  loudness : @samp.LoudnessReport
  graph_buffers : Int32
  voices_triggered : Int32
  poly_peak : Int32
  checksum_pcm16 : UInt64
}

///|
fn clamp_d(x : Double, lo : Double, hi : Double) -> Double {
  if x < lo {
    lo
  } else if x > hi {
    hi
  } else {
    x
  }
}

///|
fn resolve_tuning(name : String) -> @harm.TuningTable {
  let key = name.trim().to_lower().to_owned()
  let scl = match key {
    "19edo" | "19-edo" => @harm.scale_19_edo()
    "31edo" | "31-edo" => @harm.scale_31_edo()
    "5limit" | "5-limit" | "ji" => @harm.scale_5_limit_ji()
    "bp" | "bohlen-pierce" => @harm.scale_bohlen_pierce()
    _ => @harm.scale_12_edo()
  }
  @harm.TuningTable::compile(scl) catch {
    _ =>
      @harm.TuningTable::compile(@harm.scale_12_edo()) catch {
        _ => abort("unreachable 12-EDO tuning failure")
      }
  }
}

///|
fn map_synth_kind(sound : String) -> @score.SynthKind {
  let s = sound.trim().to_lower().to_owned()
  match s {
    "bd" | "kick" | "kick808" => @score.SynthKind::DrumKick808
    "sd" | "snare" | "snare909" => @score.SynthKind::DrumSnare909
    "hh" | "oh" | "hat" | "hihat" => @score.SynthKind::DrumHat
    "cp" | "clap" | "clap909" => @score.SynthKind::DrumClap
    "supersaw" | "ssaw" => @score.SynthKind::Supersaw
    "tzfm" | "fm" => @score.SynthKind::Tzfm
    "pulse" | "square" => @score.SynthKind::Pulse
    "triangle" | "tri" => @score.SynthKind::Triangle
    "sine" | "sub" => @score.SynthKind::Sine
    "pluck" | "karplus" | "harp" | "guitar" => @score.SynthKind::KarplusStrong
    "marimba" | "vibraphone" | "bell" | "modal" | "kalimba" =>
      @score.SynthKind::Modal
    "granular" | "cloud" => @score.SynthKind::Granular
    "zzfx" => @score.SynthKind::Zzfx
    "wavetable" | "wt" => @score.SynthKind::Wavetable
    "saw" | "sawtooth" | "" => @score.SynthKind::Saw
    _ => @score.SynthKind::Sample
  }
}

///|
fn map_filter_kind(ftype : String) -> @score.FilterKind {
  let f = ftype.trim().to_lower().to_owned()
  match f {
    "ladder" | "moog" => @score.FilterKind::MoogLadder
    "sallenkey" | "sk" => @score.FilterKind::SallenKey
    "ms20" => @score.FilterKind::Ms20
    "formant" | "vowel" => @score.FilterKind::Formant
    "hp" | "hpf" => @score.FilterKind::SvfHp
    "bp" | "bpf" => @score.FilterKind::SvfBp
    "notch" => @score.FilterKind::SvfNotch
    _ => @score.FilterKind::SvfLp
  }
}

///|
/// Compile a zero-eval `.wzr` composition directly into a validated Score IR v3.
pub fn compile_wzr_to_score(
  source : String,
  sample_rate? : Double = 48000.0,
) -> @score.ScoreV3 raise EngineError {
  let out = @dsl.compile_wzr(source)
  if !out.ok {
    let msg = if out.diagnostics.length() > 0 {
      out.diagnostics[0].message
    } else {
      "DSL compile failed"
    }
    raise EngineError::DslCompileFailed(msg)
  }
  guard out.program is Some(prog) else {
    raise EngineError::DslCompileFailed("missing compiled program")
  }
  let tuning = resolve_tuning(prog.header.tuning)
  let cps = clamp_d(prog.header.tempo / 240.0, 0.1, 4.0)
  let loop_cycles = if prog.header.bars > 0 {
    prog.header.bars.to_double()
  } else {
    4.0
  }
  let tracks : Array[@score.TrackV3] = []
  let events : Array[@score.EventV3] = []
  let max_orbits = 4
  let orbits : Array[@score.OrbitConfig] = []
  for o in 0..<max_orbits {
    let cfg = @score.OrbitConfig::default()
    orbits.push({
      ..cfg,
      reverb_mix: if o == 0 { 0.08 } else { 0.24 },
      rt60: if o == 0 { 0.7 } else { 2.0 },
      delay_time: 0.375 / (cps * 2.0),
      delay_fb: if o == 0 { 0.0 } else { 0.28 },
      delay_mix: if o == 0 { 0.0 } else { 0.18 },
      duck_depth: if o == 0 { 0.0 } else { 0.45 },
      duck_release: 0.18,
      sidechain_source: 0,
    })
  }

  for ti in 0..<prog.tracks.length() {
    let tr = prog.tracks[ti]
    let p = tr.params
    let orb = @vk.ring_wrap_index(p.orbit, max_orbits)
    // Pan is uniformly in [0.0, 1.0] (0.0 = left, 0.5 = center, 1.0 = right)
  let track_pan = clamp_d(p.pan, 0.0, 1.0)
  // Update orbit FX config from track params when non-zero
    if p.room > 0.0 || p.delay > 0.0 || p.duck > 0.0 {
      let cur = orbits[orb]
      orbits[orb] = {
        ..cur,
        reverb_mix: if p.room > cur.reverb_mix {
          clamp_d(p.room, 0.0, 0.85)
        } else {
          cur.reverb_mix
        },
        rt60: if p.rt60 > 0.2 {
          clamp_d(p.rt60, 0.2, 6.0)
        } else {
          cur.rt60
        },
        delay_mix: if p.delay > cur.delay_mix {
          clamp_d(p.delay, 0.0, 0.7)
        } else {
          cur.delay_mix
        },
        delay_fb: if p.delayfb > cur.delay_fb {
          clamp_d(p.delayfb, 0.0, 0.75)
        } else {
          cur.delay_fb
        },
        duck_depth: if p.duck > cur.duck_depth {
          clamp_d(p.duck, 0.0, 0.9)
        } else {
          cur.duck_depth
        },
      }
    }

    tracks.push({
      id: ti,
      name: tr.name,
      orbit: orb,
      gain: clamp_d(p.gain, 0.0, 2.0),
      pan: track_pan,
      intensity_min: clamp_d(p.intensity_min, 0.0, 1.0),
      intensity_max: clamp_d(p.intensity_max, 0.0, 1.0),
      muted: false,
    })

    // Collect chord symbols first for Viterbi optimal voice leading!
    let chord_syms : Array[@harm.ChordSymbol] = []
    let chord_evt_indices : Array[Int32] = []
    for ei in 0..<tr.events.length() {
      let ev = tr.events[ei]
      if ev.kind == @dsl.EventKind::Chord {
        let parsed = @harm.parse_chord_symbol(ev.value) catch { _ => continue }
        chord_syms.push(parsed)
        chord_evt_indices.push(ei)
      }
    }
    let voiced_chords : Array[Array[Int32]] = if chord_syms.length() > 0 {
      @harm.voice_progression(chord_syms, min_midi=48, max_midi=76, voices=4)
    } else {
      []
    }
    let mut chord_cursor = 0

    // `dsl.parse_and_expand_mini` already expands events across 0..bars and applies `.during(s, e)`.
    let bar_start_win = if p.during_start >= 0.0 {
      p.during_start
    } else {
      0.0
    }
    let bar_end_win = if p.during_end > bar_start_win &&
      p.during_end <= loop_cycles {
      p.during_end
    } else {
      loop_cycles
    }

    for ei in 0..<tr.events.length() {
      let ev = tr.events[ei]
      if ev.kind == @dsl.EventKind::Rest {
        continue
      }
      let onset = ev.bar_start
      let dur = clamp_d(ev.bar_end - ev.bar_start, 0.02, loop_cycles)
      if onset < bar_start_win - 1.0e-6 || onset >= bar_end_win - 1.0e-6 {
        if ev.kind == @dsl.EventKind::Chord {
          chord_cursor = chord_cursor + 1
        }
        continue
      }
      let synth_kind = match ev.kind {
        @dsl.EventKind::Sound => map_synth_kind(ev.value)
        _ => map_synth_kind(p.sound)
      }
      let fkind = map_filter_kind(p.ftype)
      let cutoff = if p.lpf > 20.0 {
        clamp_d(p.lpf, 40.0, 18000.0)
      } else {
        14000.0
      }
      let res = clamp_d(p.resonance, 0.0, 3.8)
      // Subtle deterministic rhythmic velocity accenting (downbeats slightly stronger)
      let beat_frac = onset - onset.floor()
      let is_downbeat = beat_frac < 0.01 || (beat_frac - 0.5).abs() < 0.01
      let vel_h = @harm.hash_rational(
        (ti * 97 + 13).to_int64().reinterpret_as_uint64(),
        (onset * 64.0).round().to_int64(),
        64L,
      )
      let vel = clamp_d(
        (if is_downbeat { 0.94 } else { 0.80 }) + (vel_h - 0.5) * 0.14,
        0.55,
        1.0,
      )
      let base_ev = @score.EventV3::default_note(
        onset_cycles=onset,
        dur_cycles=dur,
        track_id=ti,
        orbit=orb,
        synth=synth_kind,
      )
      let common = {
        ..base_ev,
        velocity: vel,
        gain: clamp_d(p.gain, 0.0, 2.0),
        pan: track_pan,
        attack: clamp_d(p.attack, 0.002, 2.0),
        decay: clamp_d(p.decay, 0.02, 4.0),
        sustain: clamp_d(p.sustain, 0.0, 1.0),
        release: clamp_d(p.release, 0.02, 4.0),
        cutoff_hz: cutoff,
        resonance: res,
        filter_kind: fkind,
        fm_index: clamp_d(p.fm, 0.0, 12.0),
        fm_ratio: if p.fmh > 0.0 { clamp_d(p.fmh, 0.125, 16.0) } else { 2.0 },
        detune: clamp_d(p.detune, 0.0, 1.0),
        drive: clamp_d(p.drive, 0.0, 8.0),
        duck_amount: clamp_d(p.duck, 0.0, 1.0),
        cut_group: p.cut,
        asset_id: if ev.kind == @dsl.EventKind::Sound {
          ev.value
        } else {
          p.sound
        },
        tuning_id: prog.header.tuning,
        intensity_min: clamp_d(p.intensity_min, 0.0, 1.0),
        intensity_max: clamp_d(p.intensity_max, 0.0, 1.0),
      }

      match ev.kind {
        @dsl.EventKind::Chord => {
          let notes : Array[Int32] = if chord_cursor < voiced_chords.length() {
            voiced_chords[chord_cursor]
          } else {
            [60, 64, 67]
          }
          chord_cursor = chord_cursor + 1
          let note_gain = common.gain / notes.length().to_double().sqrt()
          for ni in 0..<notes.length() {
            let m = notes[ni]
            let hz = tuning.freq_hz(m)
            let spread = if notes.length() > 1 {
              (ni.to_double() / (notes.length() - 1).to_double() - 0.5) * 0.44
            } else {
              0.0
            }
            events.push({
              ..common,
              midi_note: m.to_double(),
              freq_hz: hz,
              gain: note_gain,
              pan: clamp_d(common.pan + spread, 0.05, 0.95),
            })
          }
        }
        @dsl.EventKind::Note => {
          let sp = @harm.parse_note(ev.value) catch {
            _ => {
              let _ = @time.Rat::from_int(0)
              @harm.parse_note("c4") catch {
                _ => abort("unreachable c4 parse")
              }
            }
          }
          let hz = tuning.freq_hz(sp.midi)
          events.push({ ..common, midi_note: sp.midi.to_double(), freq_hz: hz })
        }
        @dsl.EventKind::Sound => {
          let drum_hz = match synth_kind {
            @score.SynthKind::DrumKick808 => 52.0
            @score.SynthKind::DrumSnare909 => 185.0
            @score.SynthKind::DrumHat => 360.0
            @score.SynthKind::DrumClap => 1100.0
            _ => 220.0
          }
          events.push({ ..common, midi_note: 60.0, freq_hz: drum_hz })
        }
        @dsl.EventKind::Rest => ()
      }
    }
  }

  let master_cfg = @score.MasterConfig::{
    ceiling_db: clamp_d(prog.header.master.ceiling_db, -6.0, -0.5),
    comp_thresh_db: -14.0,
    comp_ratio: 2.5,
    drive: clamp_d(prog.header.master.drive, 0.0, 3.0),
    bass_mono_hz: 120.0,
  }
  let score : @score.ScoreV3 = {
    version: 3,
    cps,
    loop_cycles,
    sample_rate,
    tracks,
    events,
    orbits,
    master: master_cfg,
    adaptive: @score.AdaptiveGraph::empty(),
  }
  @score.validate_score(score) catch {
    e => raise EngineError::ScoreInvalid(Debug::to_repr(e).to_string())
  }
  score
}

///|
/// Build and verify the acyclic multi-orbit Audio Graph DAG (`src/graph`).
pub fn build_engine_audio_graph(
  num_orbits : Int32,
  block_frames? : Int32 = 128,
) -> @graph.CompiledSchedule raise EngineError {
  let b = @graph.AudioGraphBuilder::new()
  let n_orb = if num_orbits < 1 { 1 } else { num_orbits }
  let voice_node = b.add_node(
    key=@graph.NodeKey(1UL),
    name="voice_mixer",
    inputs=0,
    outputs=2,
  ) catch {
    e => raise EngineError::GraphInvalid(Debug::to_repr(e).to_string())
  }
  let master_node = b.add_node(
    key=@graph.NodeKey(2UL),
    name="master_bus",
    inputs=n_orb * 2,
    outputs=2,
  ) catch {
    e => raise EngineError::GraphInvalid(Debug::to_repr(e).to_string())
  }
  for o in 0..<n_orb {
    let orb_node = b.add_node(
      key=@graph.NodeKey((10 + o).to_int64().reinterpret_as_uint64()),
      name="orbit_" + o.to_string(),
      inputs=2,
      outputs=2,
    ) catch {
      e => raise EngineError::GraphInvalid(Debug::to_repr(e).to_string())
    }
    b.connect(src_node=voice_node, src_port=0, dst_node=orb_node, dst_port=0) catch {
      e => raise EngineError::GraphInvalid(Debug::to_repr(e).to_string())
    }
    b.connect(src_node=voice_node, src_port=1, dst_node=orb_node, dst_port=1) catch {
      e => raise EngineError::GraphInvalid(Debug::to_repr(e).to_string())
    }
    b.connect(
      src_node=orb_node,
      src_port=0,
      dst_node=master_node,
      dst_port=o * 2,
    ) catch {
      e => raise EngineError::GraphInvalid(Debug::to_repr(e).to_string())
    }
    b.connect(
      src_node=orb_node,
      src_port=1,
      dst_node=master_node,
      dst_port=o * 2 + 1,
    ) catch {
      e => raise EngineError::GraphInvalid(Debug::to_repr(e).to_string())
    }
  }
  let sched = b.compile(block_frames~, version=1L) catch {
    e => raise EngineError::GraphInvalid(Debug::to_repr(e).to_string())
  }
  if !sched.verify_non_aliasing() || !sched.verify_topological_order(b.edges()) {
    raise EngineError::GraphInvalid("schedule failed DAG/non-aliasing check")
  }
  sched
}

///|
priv enum ActiveVoiceKind {
  Osc(@synth.Oscillator)
  Supersaw(@synth.Supersaw)
  Tzfm(@synth.TzfmSynth)
  Waveguide(@phys.WaveguideString)
  Modal(@phys.ModalBank)
  Kick(@phys.Kick808)
  Snare(@phys.Snare909)
  Hat(@phys.HiHatMetal)
  Clap(@phys.Clap909)
  Fallback(@samp.AudioSample, Int32)
}

///|
priv enum VoiceFilter {
  Svf(@filt.ZdfSvf)
  Ladder(@filt.MoogLadder)
  Sk(@filt.SallenKey)
  Formant(@filt.FormantBank)
}

///|
priv struct ActiveVoice {
  mut kind : ActiveVoiceKind
  env : @synth.AdsrEnv
  filt_l : VoiceFilter
  filt_r : VoiceFilter
  shaper_l : @synth.AdaaTanh
  shaper_r : @synth.AdaaTanh
  freq_hz : Double
  base_cutoff : Double
  gain : Double
  pan_l : Double
  pan_r : Double
  orbit : Int32
  cut_group : Int32
  off_frame : Int32
  mut note_off_sent : Bool
  mut active : Bool
  mut age : Int32
  mut fading_steal : Bool
  mut steal_fade_left : Int32
  max_frames : Int32
}

///|
fn make_voice_filter(ev : @score.EventV3, sr : Double, cutoff : Double) -> VoiceFilter {
  match ev.filter_kind {
    @score.FilterKind::MoogLadder =>
      VoiceFilter::Ladder(
        @filt.MoogLadder::new(
          sr~,
          cutoff_hz=cutoff,
          resonance=clamp_d(ev.resonance, 0.0, 3.6),
          drive=1.0 + clamp_d(ev.drive, 0.0, 4.0) * 0.3,
        ),
      )
    @score.FilterKind::SallenKey | @score.FilterKind::Ms20 =>
      VoiceFilter::Sk(
        @filt.SallenKey::new(
          sr~,
          cutoff_hz=cutoff,
          resonance=clamp_d(ev.resonance, 0.0, 1.9),
          drive=1.0 + clamp_d(ev.drive, 0.0, 4.0) * 0.25,
        ),
      )
    @score.FilterKind::Formant =>
      VoiceFilter::Formant(
        @filt.FormantBank::new(sr~, vowel=@filt.VowelPreset::A),
      )
    @score.FilterKind::SvfHp =>
      VoiceFilter::Svf(
        @filt.ZdfSvf::new(
          sr~,
          cutoff_hz=cutoff,
          q=clamp_d(0.707 + ev.resonance * 0.8, 0.5, 8.0),
          mode=@filt.SvfMode::Highpass,
        ),
      )
    @score.FilterKind::SvfBp =>
      VoiceFilter::Svf(
        @filt.ZdfSvf::new(
          sr~,
          cutoff_hz=cutoff,
          q=clamp_d(0.707 + ev.resonance * 0.8, 0.5, 8.0),
          mode=@filt.SvfMode::Bandpass,
        ),
      )
    _ =>
      VoiceFilter::Svf(
        @filt.ZdfSvf::new(
          sr~,
          cutoff_hz=cutoff,
          q=clamp_d(0.707 + ev.resonance * 0.8, 0.5, 8.0),
          mode=@filt.SvfMode::Lowpass,
        ),
      )
  }
}

///|
fn tick_voice_filter(
  f : VoiceFilter,
  x : Double,
  dyn_cutoff : Double,
) -> Double {
  match f {
    VoiceFilter::Svf(svf) => svf.tick_fm(x, cutoff_hz=dyn_cutoff)
    VoiceFilter::Ladder(lad) => lad.tick_fm(x, cutoff_hz=dyn_cutoff)
    VoiceFilter::Sk(sk) => sk.tick_fm(x, cutoff_hz=dyn_cutoff)
    VoiceFilter::Formant(fb) => fb.tick(x)
  }
}

///|
fn spawn_voice(
  ev : @score.EventV3,
  sr : Double,
  start_frame : Int32,
  dur_frames : Int32,
  seed : UInt32,
) -> ActiveVoice {
  let freq = clamp_d(ev.freq_hz, 20.0, sr * 0.44)
  let kind : ActiveVoiceKind = match ev.synth {
    @score.SynthKind::Sine =>
      ActiveVoiceKind::Osc(@synth.Oscillator::new(@synth.Waveform::Sine, seed~))
    @score.SynthKind::Saw =>
      ActiveVoiceKind::Osc(
        @synth.Oscillator::new(@synth.Waveform::PolyBlepSaw, seed~),
      )
    @score.SynthKind::Square | @score.SynthKind::Pulse =>
      ActiveVoiceKind::Osc(
        @synth.Oscillator::new(
          @synth.Waveform::PolyBlepPulse(clamp_d(ev.pw, 0.08, 0.92)),
          seed~,
        ),
      )
    @score.SynthKind::Triangle =>
      ActiveVoiceKind::Osc(
        @synth.Oscillator::new(@synth.Waveform::PolyBlampTriangle, seed~),
      )
    @score.SynthKind::Supersaw =>
      ActiveVoiceKind::Supersaw(
        @synth.Supersaw::new(
          detune=if ev.detune > 0.0 { ev.detune } else { 0.45 },
          mix=0.72,
          spread=0.8,
          seed~,
        ),
      )
    @score.SynthKind::Tzfm => {
      let fm = @synth.TzfmSynth::new()
      let ratio = if ev.fm_ratio > 0.0 { ev.fm_ratio } else { 2.0 }
      let idx = if ev.fm_index > 0.0 { ev.fm_index } else { 1.8 }
      fm.set_op(0, ratio=1.0, level=1.0, out_gain=1.0)
      fm.set_op(1, ratio~, level=1.0, feedback=0.15, out_gain=0.0)
      fm.set_mod(src=1, dst=0, amount=idx)
      ActiveVoiceKind::Tzfm(fm)
    }
    @score.SynthKind::KarplusStrong => {
      let wg = @phys.WaveguideString::new(sample_rate=sr, seed~)
      wg.set_brightness(0.75)
      wg.set_damping(0.996)
      wg.pluck(freq, velocity=ev.velocity, pluck_pos=0.28)
      ActiveVoiceKind::Waveguide(wg)
    }
    @score.SynthKind::Modal => {
      let preset = match ev.asset_id.to_lower() {
        "vibraphone" => @phys.ModalPreset::Vibraphone
        "bell" => @phys.ModalPreset::Bell
        "steeldrum" => @phys.ModalPreset::SteelDrum
        "woodblock" => @phys.ModalPreset::Woodblock
        _ => @phys.ModalPreset::Marimba
      }
      let mb = @phys.ModalBank::new(sample_rate=sr, preset~, base_freq=freq, seed~)
      mb.strike(ev.velocity, hardness=0.7)
      ActiveVoiceKind::Modal(mb)
    }
    @score.SynthKind::DrumKick808 => {
      let k = @phys.Kick808::new(sample_rate=sr, seed~)
      k.trigger(ev.velocity, freq_hz=freq, decay=0.38, tone=0.45, drive=1.4)
      ActiveVoiceKind::Kick(k)
    }
    @score.SynthKind::DrumSnare909 => {
      let sn = @phys.Snare909::new(sample_rate=sr, seed~)
      sn.trigger(ev.velocity, freq_hz=freq, decay=0.22, snappy=0.72, tone=0.55)
      ActiveVoiceKind::Snare(sn)
    }
    @score.SynthKind::DrumHat => {
      let hh = @phys.HiHatMetal::new(sample_rate=sr, seed~)
      let is_open = ev.asset_id.to_lower() == "oh"
      hh.trigger(
        ev.velocity,
        open=is_open,
        decay=if is_open { 0.32 } else { 0.065 },
        tone=0.7,
      )
      ActiveVoiceKind::Hat(hh)
    }
    @score.SynthKind::DrumClap => {
      let cp = @phys.Clap909::new(sample_rate=sr, seed~)
      cp.trigger(ev.velocity, decay=0.24, tone=0.6)
      ActiveVoiceKind::Clap(cp)
    }
    _ => {
      let cls = @samp.classify_asset(ev.asset_id)
      let rendered = @samp.render_fallback_sample(
        cls,
        freq,
        clamp_d(dur_frames.to_double() / sr + ev.release, 0.12, 4.0),
        sr.to_int(),
      )
      ActiveVoiceKind::Fallback(rendered, 0)
    }
  }

  let env = @synth.AdsrEnv::new(
    attack=clamp_d(ev.attack, 0.002, 2.0),
    decay=clamp_d(ev.decay, 0.02, 4.0),
    sustain=clamp_d(ev.sustain, 0.05, 1.0),
    release=clamp_d(ev.release, 0.02, 4.0),
  )
  env.note_on(velocity=ev.velocity)

  let cutoff = clamp_d(ev.cutoff_hz, 60.0, sr * 0.42)
  let filt_l = make_voice_filter(ev, sr, cutoff)
  let filt_r = make_voice_filter(ev, sr, cutoff)

  let p_ang = clamp_d(ev.pan, 0.0, 1.0) * 0.5 * 3.141592653589793
  let (pl, pr) = (@math.cos(p_ang), @math.sin(p_ang))
  let shaper_l = @synth.AdaaTanh::new(
    order=@synth.AdaaOrder::First,
    drive=1.0 + clamp_d(ev.drive, 0.0, 6.0) * 0.5,
  )
  let shaper_r = @synth.AdaaTanh::new(
    order=@synth.AdaaOrder::First,
    drive=1.0 + clamp_d(ev.drive, 0.0, 6.0) * 0.5,
  )
  let is_perc = match kind {
    ActiveVoiceKind::Kick(_)
    | ActiveVoiceKind::Snare(_)
    | ActiveVoiceKind::Hat(_)
    | ActiveVoiceKind::Clap(_)
    | ActiveVoiceKind::Waveguide(_)
    | ActiveVoiceKind::Modal(_) => true
    _ => false
  }
  let max_frames = if is_perc {
    (sr * 2.8).to_int()
  } else {
    dur_frames + (ev.release * sr).to_int() + 2048
  }
  {
    kind,
    env,
    filt_l,
    filt_r,
    shaper_l,
    shaper_r,
    freq_hz: freq,
    base_cutoff: cutoff,
    gain: ev.gain * 0.68,
    pan_l: pl,
    pan_r: pr,
    orbit: ev.orbit,
    cut_group: ev.cut_group,
    off_frame: start_frame + dur_frames,
    note_off_sent: false,
    active: true,
    age: 0,
    fading_steal: false,
    steal_fade_left: 0,
    max_frames,
  }
}

///|
priv struct OrbitBus {
  ducker : @fx.SidechainDucker
  delay : @fx.StereoDelay
  reverb : @fx.HadamardFdnReverb
  imager : @fx.MidSideImager
  duck_depth : Double
  duck_release : Double
  sidechain_src : Int32
}

///|
fn make_orbit_bus(cfg : @score.OrbitConfig, sr : Double) -> OrbitBus raise EngineError {
  let ducker = @fx.SidechainDucker::new(sr) catch {
    e => raise EngineError::FxFailed(Debug::to_repr(e).to_string())
  }
  let delay = @fx.StereoDelay::new(sr, {
    ..@fx.StereoDelayConfig::default(),
    delay_l_sec: clamp_d(cfg.delay_time, 0.05, 1.2),
    delay_r_sec: clamp_d(cfg.delay_time * 1.333, 0.05, 1.5),
    feedback: clamp_d(cfg.delay_fb, 0.0, 0.72),
    cross_feedback: 0.2,
    damping_hz: 4500.0,
    mix: clamp_d(cfg.delay_mix, 0.0, 0.65),
  }) catch {
    e => raise EngineError::FxFailed(Debug::to_repr(e).to_string())
  }
  let reverb = @fx.HadamardFdnReverb::new(sr, {
    ..@fx.FdnReverbConfig::default(),
    rt60_sec: clamp_d(cfg.rt60, 0.25, 6.0),
    damping_hz: 5200.0,
    mix: clamp_d(cfg.reverb_mix, 0.0, 0.75),
    stereo_width: 0.9,
  }) catch {
    e => raise EngineError::FxFailed(Debug::to_repr(e).to_string())
  }
  let imager = @fx.MidSideImager::new(sr, width=1.1, bass_mono_hz=120.0) catch {
    e => raise EngineError::FxFailed(Debug::to_repr(e).to_string())
  }
  {
    ducker,
    delay,
    reverb,
    imager,
    duck_depth: cfg.duck_depth,
    duck_release: cfg.duck_release,
    sidechain_src: cfg.sidechain_source,
  }
}

///|
/// Render a validated Score IR v3 offline to stereo 48 kHz PCM + WAV + Spectral/LUFS QA.
/// Calls dual-prelude proved kernels (`@vk`) directly on the production path!
pub fn render_score(
  score : @score.ScoreV3,
  loops? : Int32 = 1,
  tail_sec? : Double = 1.5,
  intensity? : Double = 0.85,
  block_size? : Int32 = 128,
  max_polyphony? : Int32 = 32,
) -> RenderResult raise EngineError {
  @score.validate_score(score) catch {
    e => raise EngineError::ScoreInvalid(Debug::to_repr(e).to_string())
  }
  let sr = score.sample_rate
  let loop_sec = score.loop_cycles / score.cps
  let loop_frames = (loop_sec * sr).round().to_int()
  let n_loops = if loops < 1 { 1 } else { loops }
  let tail_frames = (clamp_d(tail_sec, 0.0, 10.0) * sr).round().to_int()
  let total_frames = loop_frames * n_loops + tail_frames
  if total_frames <= 0 {
    raise EngineError::InvalidParam("total_frames must be positive")
  }

  let n_orbits = if score.orbits.length() > 0 {
    score.orbits.length()
  } else {
    1
  }
  let sched = build_engine_audio_graph(n_orbits, block_frames=block_size)

  let orbit_buses : Array[OrbitBus] = []
  for o in 0..<n_orbits {
    let cfg = if o < score.orbits.length() {
      score.orbits[o]
    } else {
      @score.OrbitConfig::default()
    }
    orbit_buses.push(make_orbit_bus(cfg, sr))
  }

  let master_cfg = @fx.MasterBusConfig::{
    ..@fx.MasterBusConfig::default(),
    input_gain_db: 3.0,
    sat_drive: 1.15 + clamp_d(score.master.drive, 0.0, 3.0) * 0.35,
    sat_mix: 0.4,
    limiter_mode: @fx.MasterLimiterMode::TruePeakBrickwall,
    ceiling_dbfs: clamp_d(score.master.ceiling_db, -6.0, -0.5),
  }
  let master = @fx.MasterBus::new(sr, master_cfg) catch {
    e => raise EngineError::FxFailed(Debug::to_repr(e).to_string())
  }
  let dc_l = @filt.DcBlocker::new(sr~, cutoff_hz=8.0)
  let dc_r = @filt.DcBlocker::new(sr~, cutoff_hz=8.0)

  // Schedule concrete timeline events across n_loops
  let scheduled_frames : Array[Int32] = []
  let scheduled_events : Array[@score.EventV3] = []
  let scheduled_durs : Array[Int32] = []
  for lp in 0..<n_loops {
    let base_frame = lp * loop_frames
    for ev in score.events {
      if !@score.is_event_active_at_intensity(ev, intensity) {
        continue
      }
      let f = base_frame + (ev.onset_cycles / score.cps * sr).round().to_int()
      let d = (ev.dur_cycles / score.cps * sr).round().to_int()
      scheduled_frames.push(f)
      scheduled_events.push(ev)
      scheduled_durs.push(if d < 128 { 128 } else { d })
    }
  }
  // Sort indices by onset frame (insertion sort on index array)
  let order : Array[Int32] = Array::makei(scheduled_frames.length(), i => i)
  for i in 1..<order.length() {
    let key = order[i]
    let key_f = scheduled_frames[key]
    let mut j = i - 1
    while j >= 0 && scheduled_frames[order[j]] > key_f {
      order[j + 1] = order[j]
      j = j - 1
    }
    order[j + 1] = key
  }

  let out_l = FixedArray::make(total_frames, 0.0)
  let out_r = FixedArray::make(total_frames, 0.0)
  let orb_l = FixedArray::make(n_orbits, 0.0)
  let orb_r = FixedArray::make(n_orbits, 0.0)
  let voices : Array[ActiveVoice] = []
  let fade_reserve = 8
  let mut active_count = 0
  let mut fading_count = 0
  let mut next_ev = 0
  let mut voices_triggered = 0
  let mut poly_peak = 0
  let mut seed_counter : UInt32 = 0x1357_9BDFU

  let mut cur_frame = 0
  while cur_frame < total_frames {
    let rem = total_frames - cur_frame
    let next_delta = if next_ev < order.length() {
      let nf = scheduled_frames[order[next_ev]]
      if nf > cur_frame {
        nf - cur_frame
      } else {
        1
      }
    } else {
      rem
    }
    // Use proved dual-prelude kernel for exact block slice calculation!
    let slice_lim = if block_size < rem { block_size } else { rem }
    let step_len = @vk.block_slice_len(slice_lim, next_delta)

    for s in 0..<step_len {
      let frame = cur_frame + s

      // Trigger all events scheduled at exact frame
      while next_ev < order.length() && scheduled_frames[order[next_ev]] <= frame {
        let idx = order[next_ev]
        let ev = scheduled_events[idx]
        let dur_f = scheduled_durs[idx]
        next_ev = next_ev + 1

        // Apply cut groups (e.g. closed hi-hat choking open hi-hat)
        if ev.cut_group > 0 {
          for v in voices {
            if v.active && v.cut_group == ev.cut_group {
              v.fading_steal = true
              v.steal_fade_left = 64
            }
          }
        }

        // Sidechain trigger when kick hits orbit 0
        if ev.synth == @score.SynthKind::DrumKick808 {
          for o in 0..<n_orbits {
            if orbit_buses[o].duck_depth > 0.01 &&
              orbit_buses[o].sidechain_src == ev.orbit {
              orbit_buses[o].ducker.trigger(
                orbit_buses[o].duck_depth,
                0.004,
                orbit_buses[o].duck_release,
              )
            }
          }
        }

        // Enforce proved polyphony admission step!
        let (next_a, next_f) = @vk.polyphony_admit_step(
          active_count,
          fading_count,
          max_polyphony,
          fade_reserve,
        )
        if next_f > fading_count {
          // Steal oldest active non-fading voice cleanly
          let mut victim_idx = -1
          let mut max_age = -1
          for vi in 0..<voices.length() {
            let v = voices[vi]
            if v.active && !v.fading_steal && v.age > max_age {
              max_age = v.age
              victim_idx = vi
            }
          }
          if victim_idx >= 0 {
            voices[victim_idx].fading_steal = true
            voices[victim_idx].steal_fade_left = 128
          }
        }
        active_count = next_a
        fading_count = next_f
        if active_count > poly_peak {
          poly_peak = active_count
        }
        seed_counter = seed_counter * 1664525U + 1013904223U
        voices.push(spawn_voice(ev, sr, frame, dur_f, seed_counter))
        voices_triggered = voices_triggered + 1
      }

      // Clear orbit accumulators
      for o in 0..<n_orbits {
        orb_l[o] = 0.0
        orb_r[o] = 0.0
      }

      // Tick all active voices
      let mut alive_a = 0
      let mut alive_f = 0
      for vi in 0..<voices.length() {
        let v = voices[vi]
        if !v.active {
          continue
        }
        if !v.note_off_sent && frame >= v.off_frame {
          v.env.note_off()
          v.note_off_sent = true
        }
        let (raw_l, raw_r) = match v.kind {
          ActiveVoiceKind::Osc(osc) => {
            let x = osc.tick(v.freq_hz, sr)
            (x, x)
          }
          ActiveVoiceKind::Supersaw(ss) => ss.tick_stereo(v.freq_hz, sr)
          ActiveVoiceKind::Tzfm(fm) => {
            let x = fm.tick(v.freq_hz, sr)
            (x, x)
          }
          ActiveVoiceKind::Waveguide(wg) => {
            let x = wg.tick()
            (x, x)
          }
          ActiveVoiceKind::Modal(mb) => {
            let x = mb.tick()
            (x, x)
          }
          ActiveVoiceKind::Kick(k) => {
            let x = k.tick()
            (x, x)
          }
          ActiveVoiceKind::Snare(sn) => {
            let x = sn.tick()
            (x, x)
          }
          ActiveVoiceKind::Hat(hh) => {
            let x = hh.tick()
            (x, x)
          }
          ActiveVoiceKind::Clap(cp) => {
            let x = cp.tick()
            (x, x)
          }
          ActiveVoiceKind::Fallback(smp, pos) =>
            if pos < smp.frames {
              v.kind = ActiveVoiceKind::Fallback(smp, pos + 1)
              let r_val = match smp.right {
                Some(rb) => rb[pos]
                None => smp.left[pos]
              }
              (smp.left[pos], r_val)
            } else {
              v.active = false
              (0.0, 0.0)
            }
        }
        let is_self_env = match v.kind {
          ActiveVoiceKind::Kick(_)
          | ActiveVoiceKind::Snare(_)
          | ActiveVoiceKind::Hat(_)
          | ActiveVoiceKind::Clap(_)
          | ActiveVoiceKind::Waveguide(_)
          | ActiveVoiceKind::Modal(_)
          | ActiveVoiceKind::Fallback(_, _) => true
          _ => false
        }
        let env_amp = if is_self_env { 1.0 } else { v.env.tick(sr) }
        // Musical filter envelope: opens gently with envelope amplitude on tonal synths
        let dyn_cut = if is_self_env {
          v.base_cutoff
        } else {
          clamp_d(v.base_cutoff * (0.65 + 0.95 * env_amp), 60.0, sr * 0.42)
        }
        let filt_l = tick_voice_filter(v.filt_l, raw_l, dyn_cut)
        let filt_r = if raw_r == raw_l {
          filt_l
        } else {
          tick_voice_filter(v.filt_r, raw_r, dyn_cut)
        }
        let shaped_l = v.shaper_l.tick(filt_l * env_amp) * v.gain
        let shaped_r = if filt_r == filt_l {
          shaped_l
        } else {
          v.shaper_r.tick(filt_r * env_amp) * v.gain
        }
        let steal_g = if v.fading_steal {
          if v.steal_fade_left <= 0 {
            v.active = false
            0.0
          } else {
            let g = v.steal_fade_left.to_double() / 128.0
            v.steal_fade_left = v.steal_fade_left - 1
            g
          }
        } else {
          1.0
        }
        let orb = @vk.ring_wrap_index(v.orbit, n_orbits)
        orb_l[orb] = orb_l[orb] + shaped_l * v.pan_l * steal_g
        orb_r[orb] = orb_r[orb] + shaped_r * v.pan_r * steal_g
        v.age = v.age + 1
        if v.age >= v.max_frames || (!is_self_env && !v.env.is_active()) {
          v.active = false
        }
        if v.active {
          if v.fading_steal {
            alive_f = alive_f + 1
          } else {
            alive_a = alive_a + 1
          }
        }
      }
      active_count = alive_a
      fading_count = alive_f

      // Process each orbit bus (Sidechain -> StereoDelay -> Hadamard FDN Reverb -> Mid-Side)
      let mut sum_l = 0.0
      let mut sum_r = 0.0
      for o in 0..<n_orbits {
        let f0 = @fx.StereoFrame::new(orb_l[o], orb_r[o])
        let f1 = orbit_buses[o].ducker.process_frame(f0)
        let f2 = orbit_buses[o].delay.process_frame(f1)
        let f3 = orbit_buses[o].reverb.process_frame(f2)
        let f4 = orbit_buses[o].imager.process_frame(f3)
        sum_l = sum_l + f4.left
        sum_r = sum_r + f4.right
      }

      // Master stage: DC blocker -> ADAA glue + compressor + 4x True-Peak Lookahead Brickwall Limiter
      let m_in = @fx.StereoFrame::new(dc_l.tick(sum_l), dc_r.tick(sum_r))
      let m_out = master.process_frame(m_in)
      out_l[frame] = m_out.left
      out_r[frame] = m_out.right
    }
    cur_frame = cur_frame + step_len
  }

  let stereo = @rt.StereoBuffer::{
    sample_rate: sr.to_int(),
    frames: total_frames,
    left: out_l,
    right: out_r,
  }
  let wav_pcm16 = match @rt.encode_wav_pcm16(stereo, dither=true) {
    Ok(b) => b
    Err(e) => raise EngineError::RuntimeFailed(Debug::to_repr(e).to_string())
  }
  let qa = @qa.evaluate_showcase_qa(out_l, out_r, sr)
  let smp = @samp.AudioSample::stereo(sr.to_int(), out_l, out_r)
  let loudness = @samp.measure_loudness(smp)
  {
    buffer: stereo,
    wav_pcm16,
    qa,
    loudness,
    graph_buffers: sched.num_buffers(),
    voices_triggered,
    poly_peak,
    checksum_pcm16: stereo.checksum_pcm16(),
  }
}

///|
/// End-to-end helper: compile `.wzr` DSL source and render to stereo WAV + QA report.
pub fn render_wzr_song(
  source : String,
  sample_rate? : Double = 48000.0,
  loops? : Int32 = 1,
  tail_sec? : Double = 1.5,
  intensity? : Double = 0.85,
) -> RenderResult raise EngineError {
  let score = compile_wzr_to_score(source, sample_rate~)
  render_score(score, loops~, tail_sec~, intensity~)
}

///|
/// Demonstrate single-engine generation-pinned hot-swap across a cycle boundary
/// using both `@score.HotSwapScheduler` and proved `@vk.hotswap_partition_gen`.
pub fn verify_live_hotswap_transition(
  gen1_source : String,
  gen2_source : String,
  boundary_cycle : Double,
) -> (Int32, Int32, Bool) raise EngineError {
  let s1 = compile_wzr_to_score(gen1_source)
  let s2 = compile_wzr_to_score(gen2_source)
  let sched = @score.HotSwapScheduler::new(s1) catch {
    e => raise EngineError::ScoreInvalid(Debug::to_repr(e).to_string())
  }
  let boundary_frame = (boundary_cycle / s1.cps * s1.sample_rate)
    .round()
    .to_int64()
  let _ = sched.stage_generation(s2, boundary_frame) catch {
    e => raise EngineError::ScoreInvalid(Debug::to_repr(e).to_string())
  }
  let all_ev : Array[@score.DispatchedEvent] = []
  let total = (s1.loop_cycles / s1.cps * s1.sample_rate).round().to_int64()
  let mut pos = 0L
  while pos < total {
    let evs = sched.dispatch_block(pos, 128)
    for ev in evs {
      all_ev.push(ev)
    }
    pos = pos + 128L
  }
  let mut g1_cnt = 0
  let mut g2_cnt = 0
  let mut partition_ok = true
  for ev in all_ev {
    let expected_gen = @vk.hotswap_partition_gen(
      ev.frame.to_int(),
      boundary_frame.to_int(),
      1,
      2,
    )
    if ev.generation != expected_gen {
      partition_ok = false
    }
    if ev.generation == 1 {
      g1_cnt = g1_cnt + 1
    } else if ev.generation == 2 {
      g2_cnt = g2_cnt + 1
    }
  }
  let audit = @score.audit_boundary_partition(all_ev, 1, 2, boundary_frame)
  let ok = partition_ok && audit == @score.PartitionAuditResult::Valid
  (g1_cnt, g2_cnt, ok)
}
