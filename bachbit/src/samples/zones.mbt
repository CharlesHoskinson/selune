///|
/// A single multisample zone supporting key range, velocity layer, equal-power
/// velocity crossfade, round-robin sequence step, pitch root/fine-tuning, and sustain loop.
#derive(Debug, Eq)
pub(all) struct SampleZone {
  asset_id : String
  key_lo : Int
  key_hi : Int
  vel_lo : Int
  vel_hi : Int
  xfin_lo : Int
  xfin_hi : Int
  xfout_lo : Int
  xfout_hi : Int
  seq_pos : Int
  seq_len : Int
  root_midi : Double
  fine_tune_cents : Double
  loop_mode : LoopMode
  loop_start : Int
  loop_end : Int
  choke_group : Int
  gain : Double
}

///|
/// Constructs a SampleZone with sensible defaults for optional crossfade, round-robin, and loop fields.
pub fn SampleZone::new(
  asset_id : String,
  key_lo : Int,
  key_hi : Int,
  vel_lo? : Int = 0,
  vel_hi? : Int = 127,
  xfin_lo? : Int = 0,
  xfin_hi? : Int = 0,
  xfout_lo? : Int = 127,
  xfout_hi? : Int = 127,
  seq_pos? : Int = 1,
  seq_len? : Int = 1,
  root_midi? : Double = 60.0,
  fine_tune_cents? : Double = 0.0,
  loop_mode? : LoopMode = NoLoop,
  loop_start? : Int = 0,
  loop_end? : Int = 0,
  choke_group? : Int = 0,
  gain? : Double = 1.0,
) -> SampleZone {
  {
    asset_id,
    key_lo,
    key_hi,
    vel_lo,
    vel_hi,
    xfin_lo,
    xfin_hi,
    xfout_lo,
    xfout_hi,
    seq_pos,
    seq_len,
    root_midi,
    fine_tune_cents,
    loop_mode,
    loop_start,
    loop_end,
    choke_group,
    gain,
  }
}

///|
/// Evaluates inclusive key, velocity, and 1-based round-robin predicates (boolean AND).
pub fn SampleZone::matches(
  self : SampleZone,
  midi_note : Double,
  velocity : Int,
  rr_step : Int,
) -> Bool {
  let k_lo = self.key_lo.to_double()
  let k_hi = self.key_hi.to_double()
  let key_ok = midi_note >= k_lo && midi_note <= k_hi
  let vel_ok = velocity >= self.vel_lo && velocity <= self.vel_hi
  let rr_ok = if self.seq_len <= 1 {
    true
  } else {
    let rem = rr_step % self.seq_len
    let pos = if rem < 0 { rem + self.seq_len } else { rem }
    pos + 1 == self.seq_pos
  }
  key_ok && vel_ok && rr_ok
}

///|
/// Computes this zone's equal-power velocity crossfade gain in [0.0, 1.0].
pub fn SampleZone::crossfade_gain(self : SampleZone, velocity : Int) -> Double {
  let v = velocity.to_double()
  let g_in = if self.xfin_hi > self.xfin_lo {
    let t = clamp_double(
      (v - self.xfin_lo.to_double()) /
      (self.xfin_hi - self.xfin_lo).to_double(),
      0.0,
      1.0,
    )
    @math.sin(t * HALF_PI)
  } else {
    1.0
  }
  let g_out = if self.xfout_hi > self.xfout_lo {
    let t = clamp_double(
      (v - self.xfout_lo.to_double()) /
      (self.xfout_hi - self.xfout_lo).to_double(),
      0.0,
      1.0,
    )
    @math.cos(t * HALF_PI)
  } else {
    1.0
  }
  g_in * g_out
}

///|
/// Computes pitch playback multiplier relative to this zone's root key and fine tuning.
pub fn SampleZone::pitch_ratio(self : SampleZone, midi_note : Double) -> Double {
  let semitones = midi_note - self.root_midi + self.fine_tune_cents / 100.0
  @math.pow(2.0, semitones / 12.0)
}

///|
/// A resolved zone layer with its equal-power crossfade gain and pitch ratio.
#derive(Debug, Eq)
pub(all) struct ZoneMatch {
  zone_index : Int
  zone : SampleZone
  crossfade_gain : Double
  pitch_ratio : Double
}

///|
/// Multisample instrument composed of overlapping key/velocity/round-robin zones.
#derive(Debug, Eq)
pub(all) struct SampleInstrument {
  name : String
  zones : Array[SampleZone]
  fallback_class : FallbackClass
  license : LicenseTier
}

///|
/// Constructs a SampleInstrument, inferring its FallbackClass from name if omitted.
pub fn SampleInstrument::new(
  name : String,
  zones : Array[SampleZone],
  fallback_class? : FallbackClass,
  license? : LicenseTier = Permissive(spdx="CC0-1.0"),
) -> SampleInstrument {
  let cls = match fallback_class {
    Some(c) => c
    None => classify_asset(name)
  }
  { name, zones, fallback_class: cls, license }
}

///|
/// Selects ALL zones matching `(midi_note, velocity, rr_step)` with equal-power crossfade gains.
/// If no exact key range holds `midi_note`, falls back to the nearest key zone(s) matching velocity & RR.
pub fn SampleInstrument::match_zones(
  self : SampleInstrument,
  midi_note : Double,
  velocity : Int,
  rr_step : Int,
) -> Array[ZoneMatch] {
  let raw : Array[(Int, SampleZone, Double)] = []
  for i in 0..<self.zones.length() {
    let z = self.zones[i]
    if z.matches(midi_note, velocity, rr_step) {
      let xf = z.crossfade_gain(velocity)
      if xf > 0.0 {
        raw.push((i, z, xf))
      }
    }
  }
  // Nearest-key fallback if note falls outside explicit key ranges.
  if raw.length() == 0 && self.zones.length() > 0 {
    let mut best_dist = 1.0e9
    for i in 0..<self.zones.length() {
      let z = self.zones[i]
      let vel_ok = velocity >= z.vel_lo && velocity <= z.vel_hi
      let rr_ok = if z.seq_len <= 1 {
        true
      } else {
        let rem = rr_step % z.seq_len
        let pos = if rem < 0 { rem + z.seq_len } else { rem }
        pos + 1 == z.seq_pos
      }
      if vel_ok && rr_ok {
        let dist = if midi_note < z.key_lo.to_double() {
          z.key_lo.to_double() - midi_note
        } else if midi_note > z.key_hi.to_double() {
          midi_note - z.key_hi.to_double()
        } else {
          0.0
        }
        if dist < best_dist {
          best_dist = dist
        }
      }
    }
    for i in 0..<self.zones.length() {
      let z = self.zones[i]
      let vel_ok = velocity >= z.vel_lo && velocity <= z.vel_hi
      let rr_ok = if z.seq_len <= 1 {
        true
      } else {
        let rem = rr_step % z.seq_len
        let pos = if rem < 0 { rem + z.seq_len } else { rem }
        pos + 1 == z.seq_pos
      }
      if vel_ok && rr_ok {
        let dist = if midi_note < z.key_lo.to_double() {
          z.key_lo.to_double() - midi_note
        } else if midi_note > z.key_hi.to_double() {
          midi_note - z.key_hi.to_double()
        } else {
          0.0
        }
        if (dist - best_dist).abs() < 1.0e-9 {
          let xf = z.crossfade_gain(velocity)
          if xf > 0.0 {
            raw.push((i, z, xf))
          }
        }
      }
    }
  }
  // Equal-power normalization whenever simultaneous un-faded overlap exceeds unity power.
  let mut sum_sq = 0.0
  for item in raw {
    sum_sq = sum_sq + item.2 * item.2
  }
  let norm = if sum_sq > 1.0 + 1.0e-9 { 1.0 / sum_sq.sqrt() } else { 1.0 }
  let out : Array[ZoneMatch] = []
  for item in raw {
    let (idx, z, xf) = item
    out.push({
      zone_index: idx,
      zone: z,
      crossfade_gain: xf * norm,
      pitch_ratio: z.pitch_ratio(midi_note),
    })
  }
  out
}

///|
/// Outcome of resolving a musical event against the SampleRegistry.
/// Missing or unloaded assets never drop silently; they route to ProceduralFallback.
#derive(Debug, Eq)
pub(all) enum ResolvedPlayback {
  SampleLayers(Array[(ZoneMatch, AudioSample)])
  ProceduralFallback(cls~ : FallbackClass, freq_hz~ : Double, missing_asset~ : String)
}

///|
/// Registry holding multisample instruments, decoded AudioSample PCM buffers, and round-robin counters.
pub struct SampleRegistry {
  priv instruments : Map[String, SampleInstrument]
  priv samples : Map[String, AudioSample]
  priv rr_counters : Map[String, Int]
}

///|
/// Creates an empty SampleRegistry.
pub fn SampleRegistry::new() -> SampleRegistry {
  { instruments: Map([]), samples: Map([]), rr_counters: Map([]) }
}

///|
/// Registers a multisample instrument by name.
pub fn SampleRegistry::register_instrument(
  self : SampleRegistry,
  inst : SampleInstrument,
) -> Unit {
  self.instruments[inst.name] = inst
}

///|
/// Registers a decoded PCM AudioSample by asset ID.
pub fn SampleRegistry::register_sample(
  self : SampleRegistry,
  asset_id : String,
  sample : AudioSample,
) -> Unit {
  self.samples[asset_id] = sample
}

///|
/// Returns true when the given asset ID has decoded PCM loaded in the registry.
pub fn SampleRegistry::has_sample(
  self : SampleRegistry,
  asset_id : String,
) -> Bool {
  match self.samples.get(asset_id) {
    Some(_) => true
    None => false
  }
}

///|
/// Resolves a note event to loaded multisample layers or a class-matched procedural fallback.
pub fn SampleRegistry::resolve_event(
  self : SampleRegistry,
  name : String,
  midi_note : Double,
  velocity : Int,
) -> ResolvedPlayback {
  let freq = midi_to_hz(midi_note)
  let step = match self.rr_counters.get(name) {
    Some(c) => c
    None => 0
  }
  self.rr_counters[name] = step + 1
  match self.instruments.get(name) {
    Some(inst) => {
      let matches = inst.match_zones(midi_note, velocity, step)
      let layers : Array[(ZoneMatch, AudioSample)] = []
      let mut missing_id = name
      for m in matches {
        match self.samples.get(m.zone.asset_id) {
          Some(pcm) => layers.push((m, pcm))
          None => missing_id = m.zone.asset_id
        }
      }
      if layers.length() > 0 {
        SampleLayers(layers)
      } else {
        ProceduralFallback(
          cls=inst.fallback_class,
          freq_hz=freq,
          missing_asset=missing_id,
        )
      }
    }
    None =>
      match self.samples.get(name) {
        Some(pcm) => {
          let z = SampleZone::new(name, 0, 127)
          let zm : ZoneMatch = {
            zone_index: 0,
            zone: z,
            crossfade_gain: 1.0,
            pitch_ratio: z.pitch_ratio(midi_note),
          }
          SampleLayers([(zm, pcm)])
        }
        None =>
          ProceduralFallback(
            cls=classify_asset(name),
            freq_hz=freq,
            missing_asset=name,
          )
      }
  }
}

///|
/// Resolves an event and renders a non-silent AudioSample directly, seamlessly invoking
/// the class-aware procedural fallback when the referenced asset is absent.
pub fn SampleRegistry::resolve_or_synthesize(
  self : SampleRegistry,
  name : String,
  midi_note : Double,
  velocity : Int,
  dur_sec : Double,
  sr : Int,
) -> AudioSample {
  match self.resolve_event(name, midi_note, velocity) {
    SampleLayers(layers) => layers[0].1
    ProceduralFallback(cls~, freq_hz~, ..) =>
      render_fallback_sample(cls, freq_hz, dur_sec, sr)
  }
}
