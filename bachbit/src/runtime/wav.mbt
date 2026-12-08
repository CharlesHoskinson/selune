///|
/// Pure-MoonBit RIFF WAVE codec supporting PCM 8/16/24/32-bit and IEEE float 32/64-bit
/// with strict bounds validation and zero panics on malformed or truncated inputs.

///|
pub const WAV_MAX_FRAMES : Int = 67108864

///|
#derive(Debug, Eq)
pub(all) enum WavSampleFormat {
  Pcm8
  Pcm16
  Pcm24
  Pcm32
  Float32
  Float64
}

///|
#derive(Debug, Eq)
pub(all) struct WavMeta {
  sample_rate : Int
  channels : Int
  bits_per_sample : Int
  format : WavSampleFormat
  frames : Int
}

///|
pub(all) struct DecodedWav {
  meta : WavMeta
  buffer : StereoBuffer
}

///|
/// Encodes a stereo buffer as a standard 44-byte header PCM16 stereo RIFF WAVE file.
/// Uses optional deterministic TPDF dithering (`dither=true` by default).
pub fn encode_wav_pcm16(
  buf : StereoBuffer,
  dither? : Bool = true,
  seed? : UInt64 = DEFAULT_DITHER_SEED,
) -> Result[Bytes, RuntimeError] {
  if buf.sample_rate < MIN_SAMPLE_RATE || buf.sample_rate > MAX_SAMPLE_RATE {
    return Err(
      InvalidArgument(detail="WAV sample_rate out of supported range"),
    )
  }
  if buf.frames < 0 || buf.frames > WAV_MAX_FRAMES {
    return Err(
      BufferOverflow(capacity=WAV_MAX_FRAMES, requested=buf.frames),
    )
  }
  match buf.validate_finite() {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let data_bytes = buf.frames * 4
  let riff_size = (36 + data_bytes).reinterpret_as_uint()
  let sr = buf.sample_rate.reinterpret_as_uint()
  let byte_rate = (buf.sample_rate * 4).reinterpret_as_uint()
  let w = ByteWriter::new(44 + data_bytes)
  // RIFF header
  w.write_byte(b'R')
  w.write_byte(b'I')
  w.write_byte(b'F')
  w.write_byte(b'F')
  w.write_u32_le(riff_size)
  w.write_byte(b'W')
  w.write_byte(b'A')
  w.write_byte(b'V')
  w.write_byte(b'E')
  // fmt chunk
  w.write_byte(b'f')
  w.write_byte(b'm')
  w.write_byte(b't')
  w.write_byte(b' ')
  w.write_u32_le(16U)
  w.write_u16_le(1) // WAVE_FORMAT_PCM
  w.write_u16_le(2) // stereo
  w.write_u32_le(sr)
  w.write_u32_le(byte_rate)
  w.write_u16_le(4) // block align: 2 ch * 2 bytes
  w.write_u16_le(16) // bits per sample
  // data chunk
  w.write_byte(b'd')
  w.write_byte(b'a')
  w.write_byte(b't')
  w.write_byte(b'a')
  w.write_u32_le(data_bytes.reinterpret_as_uint())
  let rng = SplitMix64::new(seed)
  for i = 0; i < buf.frames; i = i + 1 {
    let dl = if dither { rng.next_unit() - rng.next_unit() } else { 0.0 }
    let dr = if dither { rng.next_unit() - rng.next_unit() } else { 0.0 }
    let l = round_to_i16_clamped(clamp_unit(buf.left[i]) * 32768.0 + dl)
    let r = round_to_i16_clamped(clamp_unit(buf.right[i]) * 32768.0 + dr)
    w.write_i16_le(l)
    w.write_i16_le(r)
  }
  Ok(w.to_bytes())
}

///|
/// Encodes a stereo buffer as a standard 44-byte header IEEE 32-bit float stereo WAV file.
pub fn encode_wav_f32(buf : StereoBuffer) -> Result[Bytes, RuntimeError] {
  if buf.sample_rate < MIN_SAMPLE_RATE || buf.sample_rate > MAX_SAMPLE_RATE {
    return Err(
      InvalidArgument(detail="WAV sample_rate out of supported range"),
    )
  }
  if buf.frames < 0 || buf.frames > WAV_MAX_FRAMES {
    return Err(
      BufferOverflow(capacity=WAV_MAX_FRAMES, requested=buf.frames),
    )
  }
  match buf.validate_finite() {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let data_bytes = buf.frames * 8
  let riff_size = (36 + data_bytes).reinterpret_as_uint()
  let sr = buf.sample_rate.reinterpret_as_uint()
  let byte_rate = (buf.sample_rate * 8).reinterpret_as_uint()
  let w = ByteWriter::new(44 + data_bytes)
  // RIFF header
  w.write_byte(b'R')
  w.write_byte(b'I')
  w.write_byte(b'F')
  w.write_byte(b'F')
  w.write_u32_le(riff_size)
  w.write_byte(b'W')
  w.write_byte(b'A')
  w.write_byte(b'V')
  w.write_byte(b'E')
  // fmt chunk
  w.write_byte(b'f')
  w.write_byte(b'm')
  w.write_byte(b't')
  w.write_byte(b' ')
  w.write_u32_le(16U)
  w.write_u16_le(3) // WAVE_FORMAT_IEEE_FLOAT
  w.write_u16_le(2) // stereo
  w.write_u32_le(sr)
  w.write_u32_le(byte_rate)
  w.write_u16_le(8) // block align: 2 ch * 4 bytes
  w.write_u16_le(32) // bits per sample
  // data chunk
  w.write_byte(b'd')
  w.write_byte(b'a')
  w.write_byte(b't')
  w.write_byte(b'a')
  w.write_u32_le(data_bytes.reinterpret_as_uint())
  for i = 0; i < buf.frames; i = i + 1 {
    w.write_f32_le(buf.left[i])
    w.write_f32_le(buf.right[i])
  }
  Ok(w.to_bytes())
}

///|
fn read_wav_sample(
  r : ByteReader,
  fmt : WavSampleFormat,
) -> Result[Double, RuntimeError] {
  match fmt {
    Pcm8 =>
      match r.read_u8("WAV") {
        Err(e) => Err(e)
        Ok(u) => Ok((u - 128).to_double() / 128.0)
      }
    Pcm16 =>
      match r.read_i16_le("WAV") {
        Err(e) => Err(e)
        Ok(s) => Ok(s.to_double() / 32768.0)
      }
    Pcm24 =>
      match r.ensure(3, "WAV") {
        Err(e) => Err(e)
        Ok(_) => {
          let b0 = r.data[r.pos].to_int()
          let b1 = r.data[r.pos + 1].to_int()
          let b2 = r.data[r.pos + 2].to_int()
          r.pos = r.pos + 3
          let raw = b0 | (b1 << 8) | (b2 << 16)
          let signed = if (raw & 0x800000) != 0 {
            raw - 0x1000000
          } else {
            raw
          }
          Ok(signed.to_double() / 8388608.0)
        }
      }
    Pcm32 =>
      match r.read_u32_le("WAV") {
        Err(e) => Err(e)
        Ok(u) => Ok(u.reinterpret_as_int().to_double() / 2147483648.0)
      }
    Float32 =>
      match r.read_f32_le("WAV") {
        Err(e) => Err(e)
        Ok(v) => Ok(v)
      }
    Float64 =>
      match r.read_f64_le("WAV") {
        Err(e) => Err(e)
        Ok(v) => Ok(v)
      }
  }
}

///|
/// Decodes a mono or stereo RIFF WAVE file (PCM 8/16/24/32-bit or IEEE float 32/64-bit,
/// including WAVE_FORMAT_EXTENSIBLE) with strict bounds checks.
pub fn decode_wav(data : Bytes) -> Result[DecodedWav, RuntimeError] {
  let len = data.length()
  if len < 44 {
    return Err(TruncatedInput(format="WAV", expected=44, actual=len))
  }
  if !bytes_match_4(data, 0, b'R', b'I', b'F', b'F') ||
    !bytes_match_4(data, 8, b'W', b'A', b'V', b'E') {
    return Err(
      MalformedCodec(format="WAV", detail="missing RIFF/WAVE header magic"),
    )
  }
  let mut has_fmt = false
  let mut format_tag = 0
  let mut channels = 0
  let mut sample_rate = 0
  let mut bits_per_sample = 0
  let mut has_data = false
  let mut data_start = 0
  let mut data_size = 0
  let mut pos = 12
  while pos + 8 <= len {
    let hdr = ByteReader::new(data, pos + 4, len)
    let chunk_size_u = match hdr.read_u32_le("WAV") {
      Err(e) => return Err(e)
      Ok(v) => v
    }
    let body_start = pos + 8
    let rem = len - body_start
    if chunk_size_u > rem.reinterpret_as_uint() {
      return Err(
        TruncatedInput(
          format="WAV",
          expected=body_start + chunk_size_u.reinterpret_as_int(),
          actual=len,
        ),
      )
    }
    let chunk_size = chunk_size_u.reinterpret_as_int()
    if bytes_match_4(data, pos, b'f', b'm', b't', b' ') {
      if chunk_size < 16 {
        return Err(
          MalformedCodec(format="WAV", detail="fmt chunk shorter than 16 bytes"),
        )
      }
      let fr = ByteReader::new(data, body_start, body_start + chunk_size)
      let tag = match fr.read_u16_le("WAV") {
        Err(e) => return Err(e)
        Ok(v) => v
      }
      let ch = match fr.read_u16_le("WAV") {
        Err(e) => return Err(e)
        Ok(v) => v
      }
      let sr_u = match fr.read_u32_le("WAV") {
        Err(e) => return Err(e)
        Ok(v) => v
      }
      // skip byte_rate (4) and block_align (2)
      let _ = match fr.ensure(6, "WAV") {
        Err(e) => return Err(e)
        Ok(_) => {
          fr.pos = fr.pos + 6
        }
      }
      let bps = match fr.read_u16_le("WAV") {
        Err(e) => return Err(e)
        Ok(v) => v
      }
      let mut resolved_tag = tag
      if tag == 0xFFFE {
        if chunk_size < 40 {
          return Err(
            MalformedCodec(
              format="WAV",
              detail="extensible fmt chunk shorter than 40 bytes",
            ),
          )
        }
        // SubFormat GUID starts at offset 24 inside fmt body
        let sub_r = ByteReader::new(
          data,
          body_start + 24,
          body_start + chunk_size,
        )
        resolved_tag = match sub_r.read_u16_le("WAV") {
          Err(e) => return Err(e)
          Ok(v) => v
        }
      }
      if sr_u < MIN_SAMPLE_RATE.reinterpret_as_uint() ||
        sr_u > MAX_SAMPLE_RATE.reinterpret_as_uint() {
        return Err(
          MalformedCodec(
            format="WAV",
            detail="sample rate out of [8000, 384000] range",
          ),
        )
      }
      format_tag = resolved_tag
      channels = ch
      sample_rate = sr_u.reinterpret_as_int()
      bits_per_sample = bps
      has_fmt = true
    } else if bytes_match_4(data, pos, b'd', b'a', b't', b'a') {
      data_start = body_start
      data_size = chunk_size
      has_data = true
    }
    let pad = chunk_size & 1
    let next_pos = body_start + chunk_size + pad
    if next_pos <= pos {
      return Err(
        MalformedCodec(format="WAV", detail="chunk advance overflow"),
      )
    }
    pos = next_pos
  }
  if !has_fmt || !has_data {
    return Err(
      MalformedCodec(format="WAV", detail="missing required fmt or data chunk"),
    )
  }
  if channels < 1 || channels > 2 {
    return Err(
      MalformedCodec(format="WAV", detail="only mono and stereo WAV supported"),
    )
  }
  let sample_fmt = if format_tag == 1 && bits_per_sample == 8 {
    Pcm8
  } else if format_tag == 1 && bits_per_sample == 16 {
    Pcm16
  } else if format_tag == 1 && bits_per_sample == 24 {
    Pcm24
  } else if format_tag == 1 && bits_per_sample == 32 {
    Pcm32
  } else if format_tag == 3 && bits_per_sample == 32 {
    Float32
  } else if format_tag == 3 && bits_per_sample == 64 {
    Float64
  } else {
    return Err(
      MalformedCodec(
        format="WAV",
        detail="unsupported WAV format tag or bit depth",
      ),
    )
  }
  let bytes_per_sample = bits_per_sample / 8
  let frame_stride = bytes_per_sample * channels
  if frame_stride <= 0 || data_size % frame_stride != 0 {
    return Err(
      MalformedCodec(format="WAV", detail="incomplete WAV frame in data chunk"),
    )
  }
  let frames = data_size / frame_stride
  if frames > WAV_MAX_FRAMES {
    return Err(BufferOverflow(capacity=WAV_MAX_FRAMES, requested=frames))
  }
  let buf = match StereoBuffer::new(frames, sample_rate~) {
    Err(e) => return Err(e)
    Ok(b) => b
  }
  let dr = ByteReader::new(data, data_start, data_start + data_size)
  for i = 0; i < frames; i = i + 1 {
    let l = match read_wav_sample(dr, sample_fmt) {
      Err(e) => return Err(e)
      Ok(v) => v
    }
    if !is_finite_double(l) {
      return Err(NonFiniteSample(frame=i, channel=0))
    }
    let r = if channels == 2 {
      match read_wav_sample(dr, sample_fmt) {
        Err(e) => return Err(e)
        Ok(v) => v
      }
    } else {
      l
    }
    if !is_finite_double(r) {
      return Err(NonFiniteSample(frame=i, channel=1))
    }
    buf.left[i] = l
    buf.right[i] = r
  }
  let meta : WavMeta = {
    sample_rate,
    channels,
    bits_per_sample,
    format: sample_fmt,
    frames,
  }
  Ok({ meta, buffer: buf })
}
