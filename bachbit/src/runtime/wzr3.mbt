///|
/// Compact binary WZR3 score wire format with "WZR3" magic, version check,
/// IEEE 802.3 CRC32 integrity verification, and strict bounds defense.

///|
pub const WZR3_HEADER_BYTES : Int = 40

///|
pub const WZR3_TRAILER_BYTES : Int = 4

///|
pub const WZR3_MIN_BYTES : Int = 44

///|
pub const WZR3_TRACK_RECORD_BYTES : Int = 8

///|
pub const WZR3_EVENT_RECORD_BYTES : Int = 24

///|
pub const WZR3_MAX_TRACKS : Int = 256

///|
pub const WZR3_MAX_EVENTS : Int = 65536

///|
#derive(Debug, Eq)
pub(all) struct Wzr3Track {
  id : Int
  gain : Double
  mute : Bool
}

///|
#derive(Debug, Eq)
pub(all) struct Wzr3Event {
  track : Int
  waveform : Int
  flags : Int
  start_frame : Int
  duration_frames : Int
  midi_note : Double
  velocity : Double
  pan : Double
}

///|
#derive(Debug, Eq)
pub(all) struct Wzr3Score {
  version : Int
  sample_rate : Int
  bpm : Double
  loop_frames : Int
  seed : UInt64
  tracks : Array[Wzr3Track]
  events : Array[Wzr3Event]
}

///|
/// Normalizes a Double to exact f32 wire precision so encode->decode round-trips bit-identically.
pub fn quantize_f32(x : Double) -> Double {
  Float::from_double(x).to_double()
}

///|
/// Encodes a `Wzr3Score` into the compact binary WZR3 wire format with trailing IEEE CRC32.
pub fn encode_wzr3(score : Wzr3Score) -> Result[Bytes, RuntimeError] {
  if score.version != WZR3_VERSION {
    return Err(
      MalformedCodec(format="WZR3", detail="score version must be 3"),
    )
  }
  if score.sample_rate < MIN_SAMPLE_RATE || score.sample_rate > MAX_SAMPLE_RATE {
    return Err(
      MalformedCodec(format="WZR3", detail="sample_rate out of valid range"),
    )
  }
  if !is_finite_double(score.bpm) || score.bpm <= 0.0 {
    return Err(MalformedCodec(format="WZR3", detail="bpm must be finite > 0"))
  }
  if score.loop_frames <= 0 {
    return Err(MalformedCodec(format="WZR3", detail="loop_frames must be > 0"))
  }
  let ntracks = score.tracks.length()
  let nevents = score.events.length()
  if ntracks > WZR3_MAX_TRACKS {
    return Err(BufferOverflow(capacity=WZR3_MAX_TRACKS, requested=ntracks))
  }
  if nevents > WZR3_MAX_EVENTS {
    return Err(BufferOverflow(capacity=WZR3_MAX_EVENTS, requested=nevents))
  }
  let payload_bytes = ntracks * WZR3_TRACK_RECORD_BYTES +
    nevents * WZR3_EVENT_RECORD_BYTES
  let w = ByteWriter::new(WZR3_MIN_BYTES + payload_bytes)
  // 40-byte header
  w.write_byte(b'W')
  w.write_byte(b'Z')
  w.write_byte(b'R')
  w.write_byte(b'3')
  w.write_u16_le(score.version)
  w.write_u16_le(0) // reserved flags
  w.write_u32_le(score.sample_rate.reinterpret_as_uint())
  w.write_f32_le(score.bpm)
  w.write_u32_le(score.loop_frames.reinterpret_as_uint())
  w.write_u64_le(score.seed)
  w.write_u32_le(ntracks.reinterpret_as_uint())
  w.write_u32_le(nevents.reinterpret_as_uint())
  w.write_u32_le(payload_bytes.reinterpret_as_uint())
  // Track records (8 bytes each)
  for i = 0; i < ntracks; i = i + 1 {
    let tr = score.tracks[i]
    if tr.id < 0 || tr.id > 0xFFFF {
      return Err(MalformedCodec(format="WZR3", detail="track id out of u16"))
    }
    if !is_finite_double(tr.gain) || tr.gain < 0.0 || tr.gain > 4.0 {
      return Err(
        MalformedCodec(format="WZR3", detail="track gain out of [0, 4]"),
      )
    }
    w.write_u16_le(tr.id)
    w.write_u8(if tr.mute { 1 } else { 0 })
    w.write_u8(0)
    w.write_f32_le(tr.gain)
  }
  // Event records (24 bytes each)
  for i = 0; i < nevents; i = i + 1 {
    let ev = score.events[i]
    if ev.track < 0 || ev.track > 0xFFFF {
      return Err(MalformedCodec(format="WZR3", detail="event track out of u16"))
    }
    if ev.waveform < 0 || ev.waveform > 3 {
      return Err(MalformedCodec(format="WZR3", detail="event waveform out of 0..3"))
    }
    if ev.start_frame < 0 || ev.duration_frames <= 0 {
      return Err(
        MalformedCodec(format="WZR3", detail="event timing bounds invalid"),
      )
    }
    if !is_finite_double(ev.midi_note) ||
      ev.midi_note < 0.0 ||
      ev.midi_note > 127.0 {
      return Err(
        MalformedCodec(format="WZR3", detail="event midi_note out of [0, 127]"),
      )
    }
    if !is_finite_double(ev.velocity) ||
      ev.velocity < 0.0 ||
      ev.velocity > 1.0 {
      return Err(
        MalformedCodec(format="WZR3", detail="event velocity out of [0, 1]"),
      )
    }
    if !is_finite_double(ev.pan) || ev.pan < -1.0 || ev.pan > 1.0 {
      return Err(
        MalformedCodec(format="WZR3", detail="event pan out of [-1, 1]"),
      )
    }
    w.write_u16_le(ev.track)
    w.write_u8(ev.waveform)
    w.write_u8(ev.flags & 0xFF)
    w.write_u32_le(ev.start_frame.reinterpret_as_uint())
    w.write_u32_le(ev.duration_frames.reinterpret_as_uint())
    w.write_f32_le(ev.midi_note)
    w.write_f32_le(ev.velocity)
    w.write_f32_le(ev.pan)
  }
  let body = w.to_bytes()
  let crc = crc32_ieee(body, 0, body.length())
  w.write_u32_le(crc)
  Ok(w.to_bytes())
}

///|
/// Decodes and verifies a binary WZR3 score payload, checking magic, version,
/// exact payload length, bounds on every record, and IEEE CRC32 integrity.
pub fn decode_wzr3(data : Bytes) -> Result[Wzr3Score, RuntimeError] {
  let len = data.length()
  if len < WZR3_MIN_BYTES {
    return Err(
      TruncatedInput(format="WZR3", expected=WZR3_MIN_BYTES, actual=len),
    )
  }
  if !bytes_match_4(data, 0, b'W', b'Z', b'R', b'3') {
    return Err(MalformedCodec(format="WZR3", detail="invalid WZR3 magic"))
  }
  let r = ByteReader::new(data, 4, len)
  let version = match r.read_u16_le("WZR3") {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  if version != WZR3_VERSION {
    return Err(
      MalformedCodec(format="WZR3", detail="unsupported WZR3 format version"),
    )
  }
  let _flags = match r.read_u16_le("WZR3") {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  let sr_u = match r.read_u32_le("WZR3") {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  if sr_u < MIN_SAMPLE_RATE.reinterpret_as_uint() ||
    sr_u > MAX_SAMPLE_RATE.reinterpret_as_uint() {
    return Err(
      MalformedCodec(format="WZR3", detail="sample_rate out of valid range"),
    )
  }
  let sample_rate = sr_u.reinterpret_as_int()
  let bpm = match r.read_f32_le("WZR3") {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  if !is_finite_double(bpm) || bpm <= 0.0 {
    return Err(MalformedCodec(format="WZR3", detail="non-finite or <=0 bpm"))
  }
  let loop_u = match r.read_u32_le("WZR3") {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  if loop_u == 0U || loop_u > 0x7FFF_FFFFU {
    return Err(MalformedCodec(format="WZR3", detail="invalid loop_frames"))
  }
  let loop_frames = loop_u.reinterpret_as_int()
  let seed = match r.read_u64_le("WZR3") {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  let ntracks_u = match r.read_u32_le("WZR3") {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  let nevents_u = match r.read_u32_le("WZR3") {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  let payload_u = match r.read_u32_le("WZR3") {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  if ntracks_u > WZR3_MAX_TRACKS.reinterpret_as_uint() {
    return Err(
      BufferOverflow(
        capacity=WZR3_MAX_TRACKS,
        requested=ntracks_u.reinterpret_as_int(),
      ),
    )
  }
  if nevents_u > WZR3_MAX_EVENTS.reinterpret_as_uint() {
    return Err(
      BufferOverflow(
        capacity=WZR3_MAX_EVENTS,
        requested=nevents_u.reinterpret_as_int(),
      ),
    )
  }
  let ntracks = ntracks_u.reinterpret_as_int()
  let nevents = nevents_u.reinterpret_as_int()
  let expected_payload = ntracks * WZR3_TRACK_RECORD_BYTES +
    nevents * WZR3_EVENT_RECORD_BYTES
  if payload_u != expected_payload.reinterpret_as_uint() {
    return Err(
      MalformedCodec(
        format="WZR3",
        detail="header payload_bytes disagrees with track/event counts",
      ),
    )
  }
  let expected_total = WZR3_HEADER_BYTES + expected_payload + WZR3_TRAILER_BYTES
  if len < expected_total {
    return Err(
      TruncatedInput(format="WZR3", expected=expected_total, actual=len),
    )
  }
  if len != expected_total {
    return Err(
      MalformedCodec(format="WZR3", detail="trailing garbage bytes in WZR3"),
    )
  }
  // Verify CRC32 before unpacking records
  let crc_offset = WZR3_HEADER_BYTES + expected_payload
  let cr = ByteReader::new(data, crc_offset, len)
  let stored_crc = match cr.read_u32_le("WZR3") {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  let actual_crc = crc32_ieee(data, 0, crc_offset)
  if stored_crc != actual_crc {
    return Err(ChecksumMismatch(expected=stored_crc, actual=actual_crc))
  }
  let tracks : Array[Wzr3Track] = Array(capacity=ntracks)
  for _i = 0; _i < ntracks; _i = _i + 1 {
    let id = match r.read_u16_le("WZR3") {
      Err(e) => return Err(e)
      Ok(v) => v
    }
    let mute_b = match r.read_u8("WZR3") {
      Err(e) => return Err(e)
      Ok(v) => v
    }
    let _res = match r.read_u8("WZR3") {
      Err(e) => return Err(e)
      Ok(v) => v
    }
    let gain = match r.read_f32_le("WZR3") {
      Err(e) => return Err(e)
      Ok(v) => v
    }
    if !is_finite_double(gain) || gain < 0.0 || gain > 4.0 {
      return Err(
        MalformedCodec(format="WZR3", detail="decoded track gain invalid"),
      )
    }
    tracks.push({ id, gain, mute: mute_b != 0 })
  }
  let events : Array[Wzr3Event] = Array(capacity=nevents)
  for _i = 0; _i < nevents; _i = _i + 1 {
    let track = match r.read_u16_le("WZR3") {
      Err(e) => return Err(e)
      Ok(v) => v
    }
    let waveform = match r.read_u8("WZR3") {
      Err(e) => return Err(e)
      Ok(v) => v
    }
    let flags = match r.read_u8("WZR3") {
      Err(e) => return Err(e)
      Ok(v) => v
    }
    let start_u = match r.read_u32_le("WZR3") {
      Err(e) => return Err(e)
      Ok(v) => v
    }
    let dur_u = match r.read_u32_le("WZR3") {
      Err(e) => return Err(e)
      Ok(v) => v
    }
    let midi_note = match r.read_f32_le("WZR3") {
      Err(e) => return Err(e)
      Ok(v) => v
    }
    let velocity = match r.read_f32_le("WZR3") {
      Err(e) => return Err(e)
      Ok(v) => v
    }
    let pan = match r.read_f32_le("WZR3") {
      Err(e) => return Err(e)
      Ok(v) => v
    }
    if waveform > 3 || start_u > 0x7FFF_FFFFU || dur_u == 0U || dur_u > 0x7FFF_FFFFU {
      return Err(
        MalformedCodec(format="WZR3", detail="decoded event bounds invalid"),
      )
    }
    if !is_finite_double(midi_note) ||
      midi_note < 0.0 ||
      midi_note > 127.0 ||
      !is_finite_double(velocity) ||
      velocity < 0.0 ||
      velocity > 1.0 ||
      !is_finite_double(pan) ||
      pan < -1.0 ||
      pan > 1.0 {
      return Err(
        MalformedCodec(format="WZR3", detail="decoded event float out of range"),
      )
    }
    events.push({
      track,
      waveform,
      flags,
      start_frame: start_u.reinterpret_as_int(),
      duration_frames: dur_u.reinterpret_as_int(),
      midi_note,
      velocity,
      pan,
    })
  }
  Ok({ version, sample_rate, bpm, loop_frames, seed, tracks, events })
}
