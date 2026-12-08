///|
/// Pure-MoonBit Standard MIDI File (SMF Format 0/1) codec and sample-accurate
/// live Web MIDI / native MIDI event parser & timestamp mapper.

///|
pub const SMF_MAX_TRACKS : Int = 256

///|
pub const SMF_MAX_EVENTS_PER_TRACK : Int = 131072

///|
#derive(Debug, Eq)
pub(all) enum MidiEventKind {
  NoteOff(channel~ : Int, note~ : Int, velocity~ : Int)
  NoteOn(channel~ : Int, note~ : Int, velocity~ : Int)
  PolyAftertouch(channel~ : Int, note~ : Int, pressure~ : Int)
  ControlChange(channel~ : Int, controller~ : Int, value~ : Int)
  ProgramChange(channel~ : Int, program~ : Int)
  ChannelAftertouch(channel~ : Int, pressure~ : Int)
  PitchBend(channel~ : Int, value~ : Int)
  SetTempo(micros_per_quarter~ : Int)
  TrackName(name~ : String)
  EndOfTrack
  MetaOther(meta_type~ : Int, payload~ : Bytes)
  SysEx(payload~ : Bytes)
}

///|
#derive(Debug, Eq)
pub(all) struct SmfEvent {
  delta_ticks : Int
  kind : MidiEventKind
}

///|
#derive(Debug, Eq)
pub(all) struct SmfTrack {
  events : Array[SmfEvent]
}

///|
#derive(Debug, Eq)
pub(all) struct SmfDocument {
  format : Int
  division : Int
  tracks : Array[SmfTrack]
}

///|
/// Sample-accurate live MIDI event stamped to [0, frames - 1] inside an audio block.
#derive(Debug, Eq)
pub(all) struct MidiEvent {
  sample_offset : Int
  kind : MidiEventKind
}

///|
fn check_midi_ch(ch : Int) -> Result[Unit, RuntimeError] {
  if ch < 0 || ch > 15 {
    return Err(MalformedCodec(format="SMF", detail="MIDI channel out of 0..15"))
  }
  Ok(())
}

///|
fn check_midi_7bit(v : Int, label : String) -> Result[Unit, RuntimeError] {
  if v < 0 || v > 127 {
    return Err(MalformedCodec(format="SMF", detail=label + " out of 0..127"))
  }
  Ok(())
}

///|
fn encode_ascii_bytes(s : String) -> Bytes {
  let w = ByteWriter::new(s.length())
  for ch in s {
    let cp = ch.to_int()
    w.write_u8(if cp >= 0 && cp <= 127 { cp } else { 0x3F })
  }
  w.to_bytes()
}

///|
fn decode_ascii_string(b : Bytes) -> String {
  let sb = StringBuilder(capacity=b.length())
  for i = 0; i < b.length(); i = i + 1 {
    let v = b[i].to_int()
    let safe = if v >= 0x20 && v <= 0x7E { v } else { 0x3F }
    match safe.to_char() {
      Some(c) => sb.write_char(c)
      None => sb.write_char('?')
    }
  }
  sb.to_string()
}

///|
fn encode_smf_event(
  w : ByteWriter,
  ev : SmfEvent,
) -> Result[Unit, RuntimeError] {
  match w.write_vlq(ev.delta_ticks, "SMF") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match ev.kind {
    NoteOff(channel~, note~, velocity~) => {
      match check_midi_ch(channel) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      match check_midi_7bit(note, "note") {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      match check_midi_7bit(velocity, "velocity") {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      w.write_u8(0x80 | channel)
      w.write_u8(note)
      w.write_u8(velocity)
    }
    NoteOn(channel~, note~, velocity~) => {
      match check_midi_ch(channel) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      match check_midi_7bit(note, "note") {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      match check_midi_7bit(velocity, "velocity") {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      w.write_u8(0x90 | channel)
      w.write_u8(note)
      w.write_u8(velocity)
    }
    PolyAftertouch(channel~, note~, pressure~) => {
      match check_midi_ch(channel) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      match check_midi_7bit(note, "note") {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      match check_midi_7bit(pressure, "pressure") {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      w.write_u8(0xA0 | channel)
      w.write_u8(note)
      w.write_u8(pressure)
    }
    ControlChange(channel~, controller~, value~) => {
      match check_midi_ch(channel) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      match check_midi_7bit(controller, "controller") {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      match check_midi_7bit(value, "value") {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      w.write_u8(0xB0 | channel)
      w.write_u8(controller)
      w.write_u8(value)
    }
    ProgramChange(channel~, program~) => {
      match check_midi_ch(channel) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      match check_midi_7bit(program, "program") {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      w.write_u8(0xC0 | channel)
      w.write_u8(program)
    }
    ChannelAftertouch(channel~, pressure~) => {
      match check_midi_ch(channel) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      match check_midi_7bit(pressure, "pressure") {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      w.write_u8(0xD0 | channel)
      w.write_u8(pressure)
    }
    PitchBend(channel~, value~) => {
      match check_midi_ch(channel) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      if value < -8192 || value > 8191 {
        return Err(
          MalformedCodec(format="SMF", detail="pitch bend out of -8192..8191"),
        )
      }
      let raw = value + 8192
      w.write_u8(0xE0 | channel)
      w.write_u8(raw & 0x7F)
      w.write_u8((raw >> 7) & 0x7F)
    }
    SetTempo(micros_per_quarter~) => {
      if micros_per_quarter <= 0 || micros_per_quarter > 0xFFFFFF {
        return Err(
          MalformedCodec(
            format="SMF",
            detail="tempo microseconds out of 24-bit range",
          ),
        )
      }
      w.write_u8(0xFF)
      w.write_u8(0x51)
      w.write_u8(3)
      w.write_u8((micros_per_quarter >> 16) & 0xFF)
      w.write_u8((micros_per_quarter >> 8) & 0xFF)
      w.write_u8(micros_per_quarter & 0xFF)
    }
    TrackName(name~) => {
      let raw = encode_ascii_bytes(name)
      w.write_u8(0xFF)
      w.write_u8(0x03)
      match w.write_vlq(raw.length(), "SMF") {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      w.write_bytes(raw)
    }
    EndOfTrack => {
      w.write_u8(0xFF)
      w.write_u8(0x2F)
      w.write_u8(0)
    }
    MetaOther(meta_type~, payload~) => {
      if meta_type < 0 || meta_type > 127 {
        return Err(
          MalformedCodec(format="SMF", detail="meta type out of 0..127"),
        )
      }
      w.write_u8(0xFF)
      w.write_u8(meta_type)
      match w.write_vlq(payload.length(), "SMF") {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      w.write_bytes(payload)
    }
    SysEx(payload~) => {
      w.write_u8(0xF0)
      match w.write_vlq(payload.length(), "SMF") {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      w.write_bytes(payload)
    }
  }
  Ok(())
}

///|
/// Encodes a Standard MIDI File (Type 1 multi-track format) into canonical bytes.
pub fn encode_smf_type1(doc : SmfDocument) -> Result[Bytes, RuntimeError] {
  if doc.division <= 0 || doc.division > 0x7FFF {
    return Err(
      MalformedCodec(format="SMF", detail="PPQ division must be in 1..32767"),
    )
  }
  let ntracks = doc.tracks.length()
  if ntracks > SMF_MAX_TRACKS {
    return Err(BufferOverflow(capacity=SMF_MAX_TRACKS, requested=ntracks))
  }
  let w = ByteWriter::new(14 + ntracks * 64)
  // MThd header
  w.write_byte(b'M')
  w.write_byte(b'T')
  w.write_byte(b'h')
  w.write_byte(b'd')
  w.write_u32_be(6U)
  w.write_u16_be(1) // Type 1 multi-track
  w.write_u16_be(ntracks)
  w.write_u16_be(doc.division)
  for t = 0; t < ntracks; t = t + 1 {
    let track = doc.tracks[t]
    let tw = ByteWriter::new(track.events.length() * 4 + 4)
    let mut has_eot = false
    for i = 0; i < track.events.length(); i = i + 1 {
      let ev = track.events[i]
      if ev.kind == EndOfTrack {
        has_eot = true
      }
      match encode_smf_event(tw, ev) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
    }
    if !has_eot {
      match encode_smf_event(tw, { delta_ticks: 0, kind: EndOfTrack }) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
    }
    let track_bytes = tw.to_bytes()
    w.write_byte(b'M')
    w.write_byte(b'T')
    w.write_byte(b'r')
    w.write_byte(b'k')
    w.write_u32_be(track_bytes.length().reinterpret_as_uint())
    w.write_bytes(track_bytes)
  }
  Ok(w.to_bytes())
}

///|
fn decode_channel_message(
  status : Int,
  first_data : Int,
  r : ByteReader,
  format : String,
) -> Result[MidiEventKind, RuntimeError] {
  let kind = status & 0xF0
  let ch = status & 0x0F
  match kind {
    0x80 =>
      match r.read_u8(format) {
        Err(e) => Err(e)
        Ok(vel) => Ok(NoteOff(channel=ch, note=first_data & 0x7F, velocity=vel & 0x7F))
      }
    0x90 =>
      match r.read_u8(format) {
        Err(e) => Err(e)
        Ok(vel) => Ok(NoteOn(channel=ch, note=first_data & 0x7F, velocity=vel & 0x7F))
      }
    0xA0 =>
      match r.read_u8(format) {
        Err(e) => Err(e)
        Ok(pr) =>
          Ok(PolyAftertouch(channel=ch, note=first_data & 0x7F, pressure=pr & 0x7F))
      }
    0xB0 =>
      match r.read_u8(format) {
        Err(e) => Err(e)
        Ok(val) =>
          Ok(ControlChange(channel=ch, controller=first_data & 0x7F, value=val & 0x7F))
      }
    0xC0 => Ok(ProgramChange(channel=ch, program=first_data & 0x7F))
    0xD0 => Ok(ChannelAftertouch(channel=ch, pressure=first_data & 0x7F))
    0xE0 =>
      match r.read_u8(format) {
        Err(e) => Err(e)
        Ok(msb) => {
          let raw = (first_data & 0x7F) | ((msb & 0x7F) << 7)
          Ok(PitchBend(channel=ch, value=raw - 8192))
        }
      }
    _ => Err(MalformedCodec(format~, detail="invalid MIDI channel status"))
  }
}

///|
/// Decodes a Standard MIDI File (Format 0, 1, or 2) with strict chunk/VLQ bounds validation
/// and full running-status support.
pub fn decode_smf(data : Bytes) -> Result[SmfDocument, RuntimeError] {
  let len = data.length()
  if len < 14 {
    return Err(TruncatedInput(format="SMF", expected=14, actual=len))
  }
  if !bytes_match_4(data, 0, b'M', b'T', b'h', b'd') {
    return Err(MalformedCodec(format="SMF", detail="missing MThd header magic"))
  }
  let r = ByteReader::new(data, 4, len)
  let hdr_len = match r.read_u32_be("SMF") {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  if hdr_len != 6U {
    return Err(MalformedCodec(format="SMF", detail="MThd length must be 6"))
  }
  let fmt = match r.read_u16_be("SMF") {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  if fmt < 0 || fmt > 2 {
    return Err(MalformedCodec(format="SMF", detail="unsupported SMF format"))
  }
  let ntracks = match r.read_u16_be("SMF") {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  if ntracks > SMF_MAX_TRACKS {
    return Err(BufferOverflow(capacity=SMF_MAX_TRACKS, requested=ntracks))
  }
  let division = match r.read_u16_be("SMF") {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  if division == 0 {
    return Err(MalformedCodec(format="SMF", detail="SMF division cannot be 0"))
  }
  let tracks : Array[SmfTrack] = Array(capacity=ntracks)
  for _t = 0; _t < ntracks; _t = _t + 1 {
    if r.remaining() < 8 {
      return Err(
        TruncatedInput(format="SMF", expected=r.pos + 8, actual=len),
      )
    }
    if !bytes_match_4(data, r.pos, b'M', b'T', b'r', b'k') {
      return Err(MalformedCodec(format="SMF", detail="expected MTrk chunk"))
    }
    r.pos = r.pos + 4
    let trk_len_u = match r.read_u32_be("SMF") {
      Err(e) => return Err(e)
      Ok(v) => v
    }
    if trk_len_u > r.remaining().reinterpret_as_uint() {
      return Err(
        TruncatedInput(
          format="SMF",
          expected=r.pos + trk_len_u.reinterpret_as_int(),
          actual=len,
        ),
      )
    }
    let trk_len = trk_len_u.reinterpret_as_int()
    let tr = ByteReader::new(data, r.pos, r.pos + trk_len)
    r.pos = r.pos + trk_len
    let events : Array[SmfEvent] = []
    let mut running_status = 0
    while tr.remaining() > 0 {
      if events.length() >= SMF_MAX_EVENTS_PER_TRACK {
        return Err(
          BufferOverflow(
            capacity=SMF_MAX_EVENTS_PER_TRACK,
            requested=events.length() + 1,
          ),
        )
      }
      let delta = match tr.read_vlq("SMF") {
        Err(e) => return Err(e)
        Ok(v) => v
      }
      let next_b = match tr.read_u8("SMF") {
        Err(e) => return Err(e)
        Ok(v) => v
      }
      if next_b == 0xFF {
        running_status = 0
        let meta_type = match tr.read_u8("SMF") {
          Err(e) => return Err(e)
          Ok(v) => v
        }
        let mlen = match tr.read_vlq("SMF") {
          Err(e) => return Err(e)
          Ok(v) => v
        }
        let payload = match tr.read_bytes(mlen, "SMF") {
          Err(e) => return Err(e)
          Ok(b) => b
        }
        let kind = if meta_type == 0x2F && mlen == 0 {
          EndOfTrack
        } else if meta_type == 0x51 && mlen == 3 {
          let us = (payload[0].to_int() << 16) |
            (payload[1].to_int() << 8) |
            payload[2].to_int()
          SetTempo(micros_per_quarter=us)
        } else if meta_type == 0x03 {
          TrackName(name=decode_ascii_string(payload))
        } else {
          MetaOther(meta_type~, payload~)
        }
        events.push({ delta_ticks: delta, kind })
      } else if next_b == 0xF0 || next_b == 0xF7 {
        running_status = 0
        let slen = match tr.read_vlq("SMF") {
          Err(e) => return Err(e)
          Ok(v) => v
        }
        let payload = match tr.read_bytes(slen, "SMF") {
          Err(e) => return Err(e)
          Ok(b) => b
        }
        events.push({ delta_ticks: delta, kind: SysEx(payload~) })
      } else if next_b >= 0x80 && next_b <= 0xEF {
        running_status = next_b
        let d1 = match tr.read_u8("SMF") {
          Err(e) => return Err(e)
          Ok(v) => v
        }
        let kind = match decode_channel_message(running_status, d1, tr, "SMF") {
          Err(e) => return Err(e)
          Ok(k) => k
        }
        events.push({ delta_ticks: delta, kind })
      } else if next_b < 0x80 && running_status >= 0x80 && running_status <= 0xEF {
        let kind = match
          decode_channel_message(running_status, next_b, tr, "SMF") {
          Err(e) => return Err(e)
          Ok(k) => k
        }
        events.push({ delta_ticks: delta, kind })
      } else {
        return Err(
          MalformedCodec(format="SMF", detail="unexpected MIDI status byte"),
        )
      }
    }
    tracks.push({ events, })
  }
  Ok({ format: fmt, division, tracks })
}

///|
/// Maps a live Web MIDI or native MIDI event timestamp (milliseconds) relative to the
/// current audio render block start into a bounded sample offset `[0, block_frames - 1]`.
pub fn map_midi_timestamp_to_offset(
  event_time_ms : Double,
  block_start_ms : Double,
  sample_rate : Int,
  block_frames : Int,
) -> Result[Int, RuntimeError] {
  if !is_finite_double(event_time_ms) || !is_finite_double(block_start_ms) {
    return Err(
      InvalidArgument(detail="MIDI timestamps must be finite"),
    )
  }
  if sample_rate < MIN_SAMPLE_RATE || sample_rate > MAX_SAMPLE_RATE {
    return Err(
      InvalidArgument(detail="sample_rate out of [8000, 384000] range"),
    )
  }
  if block_frames <= 0 || block_frames > MAX_BLOCK_FRAMES {
    return Err(
      InvalidArgument(detail="block_frames out of [1, MAX_BLOCK_FRAMES] range"),
    )
  }
  let delta_sec = (event_time_ms - block_start_ms) / 1000.0
  let raw = (delta_sec * sample_rate.to_double() + 0.5).floor().to_int()
  let clamped = if raw < 0 {
    0
  } else if raw >= block_frames {
    block_frames - 1
  } else {
    raw
  }
  Ok(clamped)
}

///|
/// Parses a live MIDI 1.0 packet (channel voice message or SysEx) and binds it to
/// a validated `sample_offset` in `[0, block_frames - 1]`.
pub fn parse_live_midi_message(
  packet : Bytes,
  sample_offset : Int,
  block_frames : Int,
) -> Result[MidiEvent, RuntimeError] {
  if block_frames <= 0 || block_frames > MAX_BLOCK_FRAMES {
    return Err(InvalidArgument(detail="invalid block_frames"))
  }
  if sample_offset < 0 || sample_offset >= block_frames {
    return Err(
      InvalidArgument(detail="MIDI sample_offset out of [0, block_frames - 1]"),
    )
  }
  if packet.length() == 0 {
    return Err(TruncatedInput(format="MIDI", expected=1, actual=0))
  }
  let status = packet[0].to_int()
  if status == 0xF0 {
    let body_len = packet.length() - 1
    let payload = Bytes::makei(body_len, i => packet[1 + i])
    return Ok({ sample_offset, kind: SysEx(payload~) })
  }
  if status < 0x80 || status > 0xEF {
    return Err(
      MalformedCodec(format="MIDI", detail="unsupported live MIDI status byte"),
    )
  }
  let r = ByteReader::new(packet, 1, packet.length())
  let d1 = match r.read_u8("MIDI") {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  let kind = match decode_channel_message(status, d1, r, "MIDI") {
    Err(e) => return Err(e)
    Ok(k) => k
  }
  Ok({ sample_offset, kind })
}
