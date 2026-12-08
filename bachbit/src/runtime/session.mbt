///|
/// Portable `RenderSession` providing state-preserving ABI negotiation, binary WZR3
/// score loading, live MIDI injection, and deterministic cross-target stereo rendering
/// using band-limited PolyBLEP/PolyBLAMP oscillators, ZDF TPT filtering, and analog warmth.

///|
pub const MAX_TRACK_TRIMS : Int = 256

///|
pub const MAX_LIVE_QUEUE : Int = 1024

///|
pub struct RenderSession {
  priv mut abi : AbiInfo
  priv mut score : Wzr3Score?
  priv mut cursor : Int
  priv mut intensity : Double
  priv mut gen : Int
  priv track_trims : FixedArray[Double]
  priv live_events : Array[MidiEvent]
  priv mut voice_ic1 : FixedArray[Double]
  priv mut voice_ic2 : FixedArray[Double]
  priv mut master_dc_x1_l : Double
  priv mut master_dc_y1_l : Double
  priv mut master_dc_x1_r : Double
  priv mut master_dc_y1_r : Double
}

///|
pub fn RenderSession::new(
  major : Int,
  minor : Int,
) -> Result[RenderSession, RuntimeError] {
  let info = match abi_handshake(major, minor) {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  Ok({
    abi: info,
    score: None,
    cursor: 0,
    intensity: 0.7,
    gen: 0,
    track_trims: FixedArray::make(MAX_TRACK_TRIMS, 1.0),
    live_events: [],
    voice_ic1: FixedArray::make(0, 0.0),
    voice_ic2: FixedArray::make(0, 0.0),
    master_dc_x1_l: 0.0,
    master_dc_y1_l: 0.0,
    master_dc_x1_r: 0.0,
    master_dc_y1_r: 0.0,
  })
}

///|
fn RenderSession::reset_dsp_state(self : RenderSession) -> Unit {
  for i = 0; i < self.voice_ic1.length(); i = i + 1 {
    self.voice_ic1[i] = 0.0
    self.voice_ic2[i] = 0.0
  }
  self.master_dc_x1_l = 0.0
  self.master_dc_y1_l = 0.0
  self.master_dc_x1_r = 0.0
  self.master_dc_y1_r = 0.0
}

///|
/// Re-verifies ABI compatibility on a live session.
/// On mismatch, returns `Err(AbiMismatch)` without mutating ANY field of `self`.
pub fn RenderSession::handshake(
  self : RenderSession,
  major : Int,
  minor : Int,
) -> Result[AbiInfo, RuntimeError] {
  match abi_handshake(major, minor) {
    Err(e) => Err(e)
    Ok(info) => {
      self.abi = info
      Ok(info)
    }
  }
}

///|
/// Decodes and installs a binary WZR3 score.
/// If decoding fails (truncated, bad magic, CRC mismatch), `self` is NOT mutated.
pub fn RenderSession::load_wzr3_bytes(
  self : RenderSession,
  data : Bytes,
) -> Result[Unit, RuntimeError] {
  let decoded = match decode_wzr3(data) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  self.score = Some(decoded)
  self.cursor = 0
  self.gen = self.gen + 1
  let n = decoded.events.length()
  self.voice_ic1 = FixedArray::make(n, 0.0)
  self.voice_ic2 = FixedArray::make(n, 0.0)
  self.reset_dsp_state()
  Ok(())
}

///|
pub fn RenderSession::set_intensity(
  self : RenderSession,
  value : Double,
) -> Result[Unit, RuntimeError] {
  if !is_finite_double(value) || value < 0.0 || value > 1.0 {
    return Err(
      InvalidArgument(detail="intensity must be finite in [0.0, 1.0]"),
    )
  }
  self.intensity = value
  Ok(())
}

///|
pub fn RenderSession::set_track_trim(
  self : RenderSession,
  track : Int,
  value : Double,
) -> Result[Unit, RuntimeError] {
  if track < 0 || track >= MAX_TRACK_TRIMS {
    return Err(
      InvalidArgument(detail="track index out of [0, 255]"),
    )
  }
  if !is_finite_double(value) || value < 0.0 || value > 4.0 {
    return Err(
      InvalidArgument(detail="track trim must be finite in [0.0, 4.0]"),
    )
  }
  self.track_trims[track] = value
  Ok(())
}

///|
pub fn RenderSession::enqueue_midi(
  self : RenderSession,
  ev : MidiEvent,
) -> Result[Unit, RuntimeError] {
  if self.live_events.length() >= MAX_LIVE_QUEUE {
    return Err(
      BufferOverflow(
        capacity=MAX_LIVE_QUEUE,
        requested=self.live_events.length() + 1,
      ),
    )
  }
  if ev.sample_offset < 0 || ev.sample_offset >= MAX_BLOCK_FRAMES {
    return Err(
      InvalidArgument(detail="MIDI event sample_offset out of block bounds"),
    )
  }
  self.live_events.push(ev)
  Ok(())
}

///|
pub fn RenderSession::seek(
  self : RenderSession,
  frame : Int,
) -> Result[Unit, RuntimeError] {
  if frame < 0 {
    return Err(InvalidArgument(detail="seek frame must be non-negative"))
  }
  self.cursor = frame
  self.reset_dsp_state()
  Ok(())
}

///|
pub fn RenderSession::abi_info(self : RenderSession) -> AbiInfo {
  self.abi
}

///|
pub fn RenderSession::frame_cursor(self : RenderSession) -> Int {
  self.cursor
}

///|
pub fn RenderSession::generation(self : RenderSession) -> Int {
  self.gen
}

///|
pub fn RenderSession::current_intensity(self : RenderSession) -> Double {
  self.intensity
}

///|
pub fn RenderSession::has_score(self : RenderSession) -> Bool {
  self.score is Some(_)
}

///|
pub fn RenderSession::sample_rate(self : RenderSession) -> Int {
  match self.score {
    Some(s) => s.sample_rate
    None => DEFAULT_SAMPLE_RATE
  }
}

///|
/// Pure IEEE-754 deterministic rational approximation of `tan(pi * u)` for `u in [0.0, 0.44]`,
/// ensuring zero 1-ULP libm divergence across `native`, `js`, `wasm`, and `wasm-gc`.
fn tan_pi_deterministic(u : Double) -> Double {
  let uc = if u < 0.0005 {
    0.0005
  } else if u > 0.44 {
    0.44
  } else {
    u
  }
  let x = uc * 3.14159265358979323846
  let x2 = x * x
  // [7/6] Padé continued-fraction approximant of tan(x)
  let num = x * (135135.0 - x2 * (17325.0 - x2 * (378.0 - x2)))
  let den = 135135.0 - x2 * (62370.0 - x2 * (3150.0 - 28.0 * x2))
  num / den
}

///|
/// Single-sample TPT ZDF 2-pole SVF lowpass step returning `(lowpass_out, new_ic1, new_ic2)`.
fn zdf_svf_lp_step(
  v0 : Double,
  g : Double,
  k : Double,
  ic1 : Double,
  ic2 : Double,
) -> (Double, Double, Double) {
  let a1 = 1.0 / (1.0 + g * (g + k))
  let a2 = g * a1
  let a3 = g * a2
  let v3 = v0 - ic2
  let v1 = a1 * ic1 + a2 * v3
  let v2 = ic2 + a2 * ic1 + a3 * v3
  let next_ic1 = 2.0 * v1 - ic1
  let next_ic2 = 2.0 * v2 - ic2
  let clean_ic1 = if next_ic1.abs() < 1.0e-24 { 0.0 } else { next_ic1 }
  let clean_ic2 = if next_ic2.abs() < 1.0e-24 { 0.0 } else { next_ic2 }
  (v2, clean_ic1, clean_ic2)
}

///|
/// Band-limited oscillator evaluation using `@synth` 4-point PolyBLEP/PolyBLAMP kernels.
fn eval_waveform_bandlimited(
  waveform : Int,
  phase : Double,
  dt : Double,
) -> Double {
  let p = phase - phase.floor()
  let safe_dt = if dt < 1.0e-7 {
    1.0e-7
  } else if dt > 0.45 {
    0.45
  } else {
    dt
  }
  match waveform {
    0 => {
      // Warm fundamental sine with subtle 2nd-harmonic body
      let s1 = sin_unit_deterministic(p)
      let p2 = p * 2.0
      let s2 = sin_unit_deterministic(p2 - p2.floor())
      s1 * 0.96 + s2 * 0.04
    }
    1 => @synth.polyblamp_triangle_sample(p, safe_dt)
    2 => @synth.polyblep_saw_sample(p, safe_dt)
    _ => @synth.polyblep_pulse_sample(p, safe_dt, 0.5) * 0.85
  }
}

///|
/// Subtle analog asymmetric warmth + smooth saturation strictly in (-1, 1), zero at 0.0.
fn analog_warm_saturate(x : Double) -> Double {
  if x == 0.0 {
    return 0.0
  }
  // Subtle even-harmonic warmth + algebraic soft clip
  let driven = x * 1.12
  let shaped = driven + 0.045 * driven * driven
  let clipped = shaped / (1.0 + shaped.abs())
  if clipped > 0.999 {
    0.999
  } else if clipped < -0.999 {
    -0.999
  } else {
    clipped
  }
}

///|
fn track_effective_gain(
  score : Wzr3Score,
  trims : FixedArray[Double],
  track_id : Int,
) -> Double {
  let trim = if track_id >= 0 && track_id < MAX_TRACK_TRIMS {
    trims[track_id]
  } else {
    1.0
  }
  for i = 0; i < score.tracks.length(); i = i + 1 {
    if score.tracks[i].id == track_id {
      if score.tracks[i].mute {
        return 0.0
      }
      return score.tracks[i].gain * trim
    }
  }
  trim
}

///|
/// Renders `frames` stereo samples deterministically from the loaded WZR3 score
/// plus any queued live MIDI NoteOn events, advancing `frame_cursor`.
/// Uses band-limited PolyBLEP/PolyBLAMP oscillators, per-voice velocity-modulated
/// ZDF TPT SVF filtering, and DC-blocked analog warmth across all targets including linear Wasm.
pub fn RenderSession::render_block(
  self : RenderSession,
  frames : Int,
) -> Result[StereoBuffer, RuntimeError] {
  if frames <= 0 || frames > MAX_BLOCK_FRAMES {
    return Err(
      InvalidArgument(detail="render frames must be in [1, MAX_BLOCK_FRAMES]"),
    )
  }
  let score = match self.score {
    None =>
      return Err(
        InvalidHandle(slot=0, generation=self.gen),
      )
    Some(s) => s
  }
  let buf = match StereoBuffer::new(frames, sample_rate=score.sample_rate) {
    Err(e) => return Err(e)
    Ok(b) => b
  }
  let sr_d = score.sample_rate.to_double()
  let block_start = self.cursor
  let block_end = block_start + frames
  let seed_u = (score.seed & 0xFFFFUL).to_double() / 65536.0
  let intensity_gain = 0.25 + 0.75 * self.intensity
  // Ensure ZDF state arrays match event count cleanly
  if self.voice_ic1.length() < score.events.length() {
    self.voice_ic1 = FixedArray::make(score.events.length(), 0.0)
    self.voice_ic2 = FixedArray::make(score.events.length(), 0.0)
  }
  for ei = 0; ei < score.events.length(); ei = ei + 1 {
    let ev = score.events[ei]
    let ev_start = ev.start_frame
    let ev_end = ev.start_frame + ev.duration_frames
    if ev_end <= block_start || ev_start >= block_end {
      continue
    }
    let tr_gain = track_effective_gain(score, self.track_trims, ev.track)
    if tr_gain <= 0.0 || ev.velocity <= 0.0 {
      continue
    }
    // Subtle deterministic analog component slop per event
    let h_u = ((ei.reinterpret_as_uint() * 2654435761U) ^
      (score.seed & 0xFFFF_FFFFUL).to_uint()) &
      0xFFFFU
    let detune_cents = (h_u.to_double() / 32768.0 - 1.0) * 4.0
    let freq = midi_to_hz_deterministic(ev.midi_note + detune_cents / 100.0)
    let dt = freq / sr_d
    let phase_offset = ei.to_double() * 0.131 + seed_u * 0.07
    // Constant-power-like smooth stereo pan from [-1, 1]
    let pan01 = 0.5 * (ev.pan + 1.0)
    let clamped_pan = if pan01 < 0.0 {
      0.0
    } else if pan01 > 1.0 {
      1.0
    } else {
      pan01
    }
    let left_pan = (1.0 - clamped_pan).sqrt()
    let right_pan = clamped_pan.sqrt()
    let base_amp = ev.velocity * tr_gain * intensity_gain * 0.42
    let attack_f = if ev.duration_frames / 12 > 4 {
      ev.duration_frames / 12
    } else {
      4
    }
    let release_f = if ev.duration_frames / 5 > 8 {
      ev.duration_frames / 5
    } else {
      8
    }
    let lo = if ev_start > block_start { ev_start } else { block_start }
    let hi = if ev_end < block_end { ev_end } else { block_end }
    if lo == ev_start {
      self.voice_ic1[ei] = 0.0
      self.voice_ic2[ei] = 0.0
    }
    let mut ic1 = self.voice_ic1[ei]
    let mut ic2 = self.voice_ic2[ei]
    // Resonance Q=0.82 -> k = 1/Q = 1.22 (musical analog presence without self-oscillation)
    let k = 1.22
    for f = lo; f < hi; f = f + 1 {
      let rel_frame = f - ev_start
      let remain = ev_end - f
      let env_a = if rel_frame < attack_f {
        rel_frame.to_double() / attack_f.to_double()
      } else {
        1.0
      }
      let env_r = if remain < release_f {
        let r_lin = remain.to_double() / release_f.to_double()
        r_lin * r_lin
      } else {
        1.0
      }
      let env = if env_a < env_r { env_a } else { env_r }
      let phase = phase_offset + rel_frame.to_double() * dt
      let raw = eval_waveform_bandlimited(ev.waveform, phase, dt)
      // Velocity + envelope driven ZDF filter cutoff with gentle key tracking
      let base_cut = 360.0 + freq * 1.8 + 4600.0 * ev.velocity * (0.25 + 0.75 * env)
      let g = tan_pi_deterministic(base_cut / sr_d)
      let (filt, next_ic1, next_ic2) = zdf_svf_lp_step(raw, g, k, ic1, ic2)
      ic1 = next_ic1
      ic2 = next_ic2
      let sample = filt * base_amp * env
      let idx = f - block_start
      buf.left[idx] = buf.left[idx] + sample * left_pan
      buf.right[idx] = buf.right[idx] + sample * right_pan
    }
    self.voice_ic1[ei] = ic1
    self.voice_ic2[ei] = ic2
  }
  // Mix queued live MIDI NoteOn impulses starting at their exact sample_offset
  // using band-limited PolyBLEP sawtooth + ZDF filter warmth
  for mi = 0; mi < self.live_events.length(); mi = mi + 1 {
    let mev = self.live_events[mi]
    match mev.kind {
      NoteOn(note~, velocity~, ..) =>
        if velocity > 0 && mev.sample_offset < frames {
          let vel = velocity.to_double() / 127.0
          let freq = midi_to_hz_deterministic(note.to_double())
          let dt = freq / sr_d
          let amp = vel * intensity_gain * 0.34
          let g = tan_pi_deterministic((500.0 + 4200.0 * vel) / sr_d)
          let mut ic1 = 0.0
          let mut ic2 = 0.0
          for idx = mev.sample_offset; idx < frames; idx = idx + 1 {
            let rel_frame = idx - mev.sample_offset
            let phase = rel_frame.to_double() * dt
            let raw = eval_waveform_bandlimited(2, phase, dt)
            let (filt, n1, n2) = zdf_svf_lp_step(raw, g, 1.25, ic1, ic2)
            ic1 = n1
            ic2 = n2
            let s = filt * amp
            buf.left[idx] = buf.left[idx] + s * 0.7071067811865476
            buf.right[idx] = buf.right[idx] + s * 0.7071067811865476
          }
        }
      _ => ()
    }
  }
  self.live_events.clear()
  // Analog warmth + 1-pole DC blocker (guarantees zero DC from subtle asymmetry and strict (-1, 1) bounds)
  let dc_r = 0.9985
  for i = 0; i < frames; i = i + 1 {
    let wl = analog_warm_saturate(buf.left[i])
    let wr = analog_warm_saturate(buf.right[i])
    let yl = wl - self.master_dc_x1_l + dc_r * self.master_dc_y1_l
    let yr = wr - self.master_dc_x1_r + dc_r * self.master_dc_y1_r
    self.master_dc_x1_l = wl
    self.master_dc_y1_l = if yl.abs() < 1.0e-24 { 0.0 } else { yl }
    self.master_dc_x1_r = wr
    self.master_dc_y1_r = if yr.abs() < 1.0e-24 { 0.0 } else { yr }
    // Preserve exact 0.0 on pure silence
    buf.left[i] = if wl == 0.0 && self.master_dc_y1_l == 0.0 {
      0.0
    } else if yl > 0.999 {
      0.999
    } else if yl < -0.999 {
      -0.999
    } else {
      yl
    }
    buf.right[i] = if wr == 0.0 && self.master_dc_y1_r == 0.0 {
      0.0
    } else if yr > 0.999 {
      0.999
    } else if yr < -0.999 {
      -0.999
    } else {
      yr
    }
  }
  self.cursor = block_end
  Ok(buf)
}

///|
/// Renders the full loop length of the loaded WZR3 score in `MAX_BLOCK_FRAMES` chunks.
pub fn RenderSession::render_full_score(
  self : RenderSession,
) -> Result[StereoBuffer, RuntimeError] {
  let score = match self.score {
    None => return Err(InvalidHandle(slot=0, generation=self.gen))
    Some(s) => s
  }
  let total = score.loop_frames
  let out = match StereoBuffer::new(total, sample_rate=score.sample_rate) {
    Err(e) => return Err(e)
    Ok(b) => b
  }
  self.cursor = 0
  self.reset_dsp_state()
  let mut done = 0
  while done < total {
    let rem = total - done
    let count = if rem < MAX_BLOCK_FRAMES { rem } else { MAX_BLOCK_FRAMES }
    let block = match self.render_block(count) {
      Err(e) => return Err(e)
      Ok(b) => b
    }
    for i = 0; i < count; i = i + 1 {
      out.left[done + i] = block.left[i]
      out.right[done + i] = block.right[i]
    }
    done = done + count
  }
  Ok(out)
}
