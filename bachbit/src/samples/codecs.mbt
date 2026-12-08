///|
/// Reads a 16-bit unsigned little-endian integer at byte offset `off`.
fn read_u16_le(b : Bytes, off : Int) -> Int {
  b[off].to_int() | (b[off + 1].to_int() << 8)
}

///|
/// Reads a 16-bit signed little-endian integer at byte offset `off`.
fn read_i16_le(b : Bytes, off : Int) -> Int {
  let u = read_u16_le(b, off)
  if u >= 32768 { u - 65536 } else { u }
}

///|
/// Reads a 24-bit signed little-endian integer at byte offset `off`.
fn read_i24_le(b : Bytes, off : Int) -> Int {
  let u = b[off].to_int() |
    (b[off + 1].to_int() << 8) |
    (b[off + 2].to_int() << 16)
  if u >= 8388608 { u - 16777216 } else { u }
}

///|
/// Reads a 32-bit unsigned little-endian integer at byte offset `off`.
fn read_u32_le(b : Bytes, off : Int) -> UInt {
  b[off].to_uint() |
  (b[off + 1].to_uint() << 8) |
  (b[off + 2].to_uint() << 16) |
  (b[off + 3].to_uint() << 24)
}

///|
/// Reads a 32-bit signed little-endian integer at byte offset `off`.
fn read_i32_le(b : Bytes, off : Int) -> Int {
  read_u32_le(b, off).reinterpret_as_int()
}

///|
/// Checks whether 4 bytes at `off` match the ASCII 4CC `a, b, c, d`.
fn match_4cc(
  data : Bytes,
  off : Int,
  a : Byte,
  b : Byte,
  c : Byte,
  d : Byte,
) -> Bool {
  if off + 4 > data.length() {
    false
  } else {
    data[off] == a &&
    data[off + 1] == b &&
    data[off + 2] == c &&
    data[off + 3] == d
  }
}

///|
/// Writes a 16-bit little-endian integer to a @buffer.Buffer.
fn write_u16_le(buf : Buffer, v : Int) -> Unit {
  buf.write_byte((v & 0xFF).to_byte())
  buf.write_byte(((v >> 8) & 0xFF).to_byte())
}

///|
/// Writes a 32-bit little-endian integer to a @buffer.Buffer.
fn write_u32_le(buf : Buffer, v : UInt) -> Unit {
  buf.write_byte((v & 0xFFU).to_byte())
  buf.write_byte(((v >> 8) & 0xFFU).to_byte())
  buf.write_byte(((v >> 16) & 0xFFU).to_byte())
  buf.write_byte(((v >> 24) & 0xFFU).to_byte())
}

///|
/// Strict RIFF WAVE decoder supporting PCM (8/16/24/32-bit), IEEE Float32,
/// WAVEFORMATEXTENSIBLE (cbSize >= 22 / fmt >= 40), and optional `smpl` sustain loops.
pub fn decode_wav(data : Bytes) -> AudioSample raise CodecError {
  let len = data.length()
  if len < 12 ||
    !match_4cc(data, 0, b'R', b'I', b'F', b'F') ||
    !match_4cc(data, 8, b'W', b'A', b'V', b'E') {
    raise InvalidMagic(expected="RIFF/WAVE")
  }
  let mut fmt_tag = 0
  let mut channels = 0
  let mut sample_rate = 0
  let mut bits_per_sample = 0
  let mut have_fmt = false
  let mut data_start = 0
  let mut data_len = 0
  let mut have_data = false
  let mut loop_start : Int? = None
  let mut loop_end : Int? = None
  let mut root_midi : Double? = None
  let mut at = 12
  while at + 8 <= len {
    let chunk_size_u = read_u32_le(data, at + 4)
    let chunk_size = chunk_size_u.reinterpret_as_int()
    if chunk_size < 0 || chunk_size > len - (at + 8) {
      raise TruncatedStream(offset=at)
    }
    let body = at + 8
    if match_4cc(data, at, b'f', b'm', b't', b' ') {
      if chunk_size < 16 {
        raise UnsupportedFormat(detail="WAV fmt chunk smaller than 16 bytes")
      }
      fmt_tag = read_u16_le(data, body)
      channels = read_u16_le(data, body + 2)
      sample_rate = read_u32_le(data, body + 4).reinterpret_as_int()
      bits_per_sample = read_u16_le(data, body + 14)
      if fmt_tag == 0xFFFE {
        if chunk_size < 40 {
          raise UnsupportedFormat(
            detail="WAVEFORMATEXTENSIBLE requires fmt chunk >= 40 bytes",
          )
        }
        fmt_tag = read_u16_le(data, body + 24)
      }
      have_fmt = true
    } else if match_4cc(data, at, b'd', b'a', b't', b'a') {
      data_start = body
      data_len = chunk_size
      have_data = true
    } else if match_4cc(data, at, b's', b'm', b'p', b'l') && chunk_size >= 36 {
      let unity_note = read_u32_le(data, body + 12).reinterpret_as_int()
      if unity_note >= 0 && unity_note <= 127 {
        root_midi = Some(unity_note.to_double())
      }
      let num_loops = read_u32_le(data, body + 28).reinterpret_as_int()
      if num_loops > 0 && chunk_size >= 36 + 24 {
        let ls = read_u32_le(data, body + 36 + 8).reinterpret_as_int()
        let le = read_u32_le(data, body + 36 + 12).reinterpret_as_int()
        if ls >= 0 && le > ls {
          loop_start = Some(ls)
          loop_end = Some(le)
        }
      }
    }
    let pad = chunk_size & 1
    at = body + chunk_size + pad
  }
  if !have_fmt || !have_data {
    raise UnsupportedFormat(detail="WAV missing required fmt or data chunk")
  }
  if channels < 1 || channels > 8 {
    raise InvalidChannelCount(channels~)
  }
  if sample_rate <= 0 || sample_rate > 384000 {
    raise UnsupportedFormat(detail="WAV sample rate out of range")
  }
  let valid_fmt = (fmt_tag == 1 &&
    (bits_per_sample == 8 ||
    bits_per_sample == 16 ||
    bits_per_sample == 24 ||
    bits_per_sample == 32)) ||
    (fmt_tag == 3 && bits_per_sample == 32)
  if !valid_fmt {
    raise UnsupportedFormat(detail="Unsupported WAV format tag or bit depth")
  }
  let bytes_per_sample = bits_per_sample / 8
  let frame_bytes = bytes_per_sample * channels
  if data_len == 0 || data_len % frame_bytes != 0 {
    raise TruncatedStream(offset=data_start + data_len)
  }
  let frames = data_len / frame_bytes
  let left = FixedArray::make(frames, 0.0)
  let right = if channels >= 2 {
    Some(FixedArray::make(frames, 0.0))
  } else {
    None
  }
  for i in 0..<frames {
    let base = data_start + i * frame_bytes
    left[i] = decode_wav_sample(data, base, fmt_tag, bits_per_sample)
    match right {
      Some(rb) =>
        rb[i] = decode_wav_sample(
          data,
          base + bytes_per_sample,
          fmt_tag,
          bits_per_sample,
        )
      None => ()
    }
  }
  let valid_loop_start = match (loop_start, loop_end) {
    (Some(ls), Some(le)) => if le <= frames { Some(ls) } else { None }
    _ => None
  }
  let valid_loop_end = match (loop_start, loop_end) {
    (Some(_), Some(le)) => if le <= frames { Some(le) } else { None }
    _ => None
  }
  {
    sample_rate,
    channels: if channels >= 2 { 2 } else { 1 },
    frames,
    left,
    right,
    loop_start: valid_loop_start,
    loop_end: valid_loop_end,
    root_midi,
  }
}

///|
/// Decodes one scalar WAV sample at byte offset `off` to Double in [-1.0, 1.0].
fn decode_wav_sample(
  data : Bytes,
  off : Int,
  fmt_tag : Int,
  bits : Int,
) -> Double {
  if fmt_tag == 3 {
    Float::reinterpret_from_uint(read_u32_le(data, off)).to_double()
  } else if bits == 8 {
    (data[off].to_int() - 128).to_double() / 128.0
  } else if bits == 16 {
    read_i16_le(data, off).to_double() / 32768.0
  } else if bits == 24 {
    read_i24_le(data, off).to_double() / 8388608.0
  } else {
    read_i32_le(data, off).to_double() / 2147483648.0
  }
}

///|
/// Encodes an AudioSample as PCM16 RIFF WAVE with optional TPDF dithering and `smpl` loop chunk.
pub fn encode_wav_pcm16(
  sample : AudioSample,
  dither? : Bool = false,
) -> Bytes {
  let ch = match sample.right {
    Some(_) => 2
    None => 1
  }
  let data_bytes = sample.frames * ch * 2
  let has_smpl = match (sample.loop_start, sample.loop_end) {
    (Some(ls), Some(le)) => ls >= 0 && le > ls
    _ => false
  }
  let smpl_chunk_total = if has_smpl { 8 + 60 } else { 0 }
  let riff_size = 36 + data_bytes + smpl_chunk_total
  let buf = Buffer(capacity=8 + riff_size)
  buf.write_bytesview(b"RIFF")
  write_u32_le(buf, riff_size.reinterpret_as_uint())
  buf.write_bytesview(b"WAVE")
  buf.write_bytesview(b"fmt ")
  write_u32_le(buf, 16U)
  write_u16_le(buf, 1) // PCM
  write_u16_le(buf, ch)
  write_u32_le(buf, sample.sample_rate.reinterpret_as_uint())
  write_u32_le(buf, (sample.sample_rate * ch * 2).reinterpret_as_uint())
  write_u16_le(buf, ch * 2)
  write_u16_le(buf, 16)
  buf.write_bytesview(b"data")
  write_u32_le(buf, data_bytes.reinterpret_as_uint())
  let rng = Ref::{ val: 0x13579BDF2468ACE0UL }
  for i in 0..<sample.frames {
    let l = sample.left[i]
    let dl = if dither { (next_noise(rng) - next_noise(rng)) * 0.5 / 32768.0 } else { 0.0 }
    let ql = clamp_double(((l + dl) * 32768.0).round(), -32768.0, 32767.0).to_int()
    write_u16_le(buf, ql & 0xFFFF)
    match sample.right {
      Some(rb) => {
        let rv = rb[i]
        let dr = if dither {
          (next_noise(rng) - next_noise(rng)) * 0.5 / 32768.0
        } else {
          0.0
        }
        let qr = clamp_double(((rv + dr) * 32768.0).round(), -32768.0, 32767.0).to_int()
        write_u16_le(buf, qr & 0xFFFF)
      }
      None => ()
    }
  }
  if has_smpl {
    let ls = match sample.loop_start {
      Some(v) => v
      None => 0
    }
    let le = match sample.loop_end {
      Some(v) => v
      None => 0
    }
    let unity = match sample.root_midi {
      Some(m) => clamp_double(m.round(), 0.0, 127.0).to_int()
      None => 60
    }
    buf.write_bytesview(b"smpl")
    write_u32_le(buf, 60U)
    write_u32_le(buf, 0U) // manufacturer
    write_u32_le(buf, 0U) // product
    write_u32_le(buf, (1000000000 / sample.sample_rate).reinterpret_as_uint())
    write_u32_le(buf, unity.reinterpret_as_uint())
    write_u32_le(buf, 0U) // pitch fraction
    write_u32_le(buf, 0U) // smpte format
    write_u32_le(buf, 0U) // smpte offset
    write_u32_le(buf, 1U) // 1 loop
    write_u32_le(buf, 0U) // sampler data
    // Loop record (24 bytes)
    write_u32_le(buf, 0U) // cue point id
    write_u32_le(buf, 0U) // forward loop
    write_u32_le(buf, ls.reinterpret_as_uint())
    write_u32_le(buf, le.reinterpret_as_uint())
    write_u32_le(buf, 0U) // fraction
    write_u32_le(buf, 0U) // play count (infinite)
  }
  buf.to_bytes()
}

///|
/// Encodes an AudioSample as IEEE 32-bit float RIFF WAVE.
pub fn encode_wav_f32(sample : AudioSample) -> Bytes {
  let ch = match sample.right {
    Some(_) => 2
    None => 1
  }
  let data_bytes = sample.frames * ch * 4
  let riff_size = 36 + data_bytes
  let buf = Buffer(capacity=8 + riff_size)
  buf.write_bytesview(b"RIFF")
  write_u32_le(buf, riff_size.reinterpret_as_uint())
  buf.write_bytesview(b"WAVE")
  buf.write_bytesview(b"fmt ")
  write_u32_le(buf, 16U)
  write_u16_le(buf, 3) // IEEE float
  write_u16_le(buf, ch)
  write_u32_le(buf, sample.sample_rate.reinterpret_as_uint())
  write_u32_le(buf, (sample.sample_rate * ch * 4).reinterpret_as_uint())
  write_u16_le(buf, ch * 4)
  write_u16_le(buf, 32)
  buf.write_bytesview(b"data")
  write_u32_le(buf, data_bytes.reinterpret_as_uint())
  for i in 0..<sample.frames {
    write_u32_le(buf, Float::from_double(sample.left[i]).reinterpret_as_uint())
    match sample.right {
      Some(rb) =>
        write_u32_le(buf, Float::from_double(rb[i]).reinterpret_as_uint())
      None => ()
    }
  }
  buf.to_bytes()
}

///|
/// RFC 9639 §9.1.8 FLAC frame header CRC-8 (polynomial x^8 + x^2 + x + 1, 0x07, init 0).
pub fn crc8_flac(data : Bytes, start : Int, len : Int) -> UInt {
  let mut crc = 0U
  for i in start..<(start + len) {
    crc = crc ^ data[i].to_uint()
    for _bit in 0..<8 {
      if (crc & 0x80U) != 0U {
        crc = ((crc << 1) ^ 0x07U) & 0xFFU
      } else {
        crc = (crc << 1) & 0xFFU
      }
    }
  }
  crc
}

///|
/// RFC 9639 §9.3 FLAC frame footer CRC-16 (polynomial x^16 + x^15 + x^2 + 1, 0x8005, init 0).
pub fn crc16_flac(data : Bytes, start : Int, len : Int) -> UInt {
  let mut crc = 0U
  for i in start..<(start + len) {
    crc = crc ^ (data[i].to_uint() << 8)
    for _bit in 0..<8 {
      if (crc & 0x8000U) != 0U {
        crc = ((crc << 1) ^ 0x8005U) & 0xFFFFU
      } else {
        crc = (crc << 1) & 0xFFFFU
      }
    }
  }
  crc
}

///|
/// Parsed RFC 9639 §8.2 FLAC STREAMINFO metadata block.
#derive(Debug, Eq)
pub(all) struct FlacStreamInfo {
  min_block_size : Int
  max_block_size : Int
  min_frame_size : Int
  max_frame_size : Int
  sample_rate : Int
  channels : Int
  bits_per_sample : Int
  total_samples : Int64
  first_frame_offset : Int
}

///|
/// Bit-level big-endian reader over a Bytes buffer for RFC 9639 FLAC bitstreams.
priv struct BitReader {
  data : Bytes
  mut byte_pos : Int
  mut bit_buf : UInt64
  mut bit_count : Int
}

///|
fn BitReader::new(data : Bytes, start : Int) -> BitReader {
  { data, byte_pos: start, bit_buf: 0UL, bit_count: 0 }
}

///|
fn BitReader::read_u64(self : BitReader, n : Int) -> UInt64 raise CodecError {
  if n == 0 {
    return 0UL
  }
  while self.bit_count < n {
    if self.byte_pos >= self.data.length() {
      raise TruncatedStream(offset=self.byte_pos)
    }
    self.bit_buf = (self.bit_buf << 8) | self.data[self.byte_pos].to_uint64()
    self.byte_pos = self.byte_pos + 1
    self.bit_count = self.bit_count + 8
  }
  let shift = self.bit_count - n
  let mask = if n == 64 { 0xFFFFFFFFFFFFFFFFUL } else { (1UL << n) - 1UL }
  let val = (self.bit_buf >> shift) & mask
  self.bit_count = shift
  val
}

///|
fn BitReader::read_int(self : BitReader, n : Int) -> Int raise CodecError {
  self.read_u64(n).to_int()
}

///|
fn BitReader::read_signed_i64(
  self : BitReader,
  n : Int,
) -> Int64 raise CodecError {
  if n == 0 {
    return 0L
  }
  let u = self.read_u64(n)
  let sign_bit = 1UL << (n - 1)
  if (u & sign_bit) != 0UL {
    let ext_mask = if n >= 64 { 0UL } else { 0xFFFFFFFFFFFFFFFFUL << n }
    (u | ext_mask).reinterpret_as_int64()
  } else {
    u.reinterpret_as_int64()
  }
}

///|
fn BitReader::read_unary(self : BitReader) -> Int raise CodecError {
  let mut zeros = 0
  while true {
    let bit = self.read_u64(1)
    if bit == 1UL {
      return zeros
    }
    zeros = zeros + 1
    if zeros > 1000000 {
      raise InvalidSubframe(detail="Unbounded Rice unary prefix")
    }
  }
  zeros
}

///|
fn BitReader::align_zero(self : BitReader) -> Unit raise CodecError {
  if self.bit_count > 0 {
    let rem = self.read_u64(self.bit_count)
    if rem != 0UL {
      raise InvalidSubframe(detail="Non-zero frame footer alignment bits")
    }
  }
}

///|
/// Validates and parses a FLAC stream's fLaC marker and STREAMINFO metadata block (RFC 9639 §8.2).
pub fn parse_flac_streaminfo(data : Bytes) -> FlacStreamInfo raise CodecError {
  let len = data.length()
  if len < 42 || !match_4cc(data, 0, b'f', b'L', b'a', b'C') {
    raise InvalidMagic(expected="fLaC")
  }
  let mut at = 4
  let mut info : FlacStreamInfo? = None
  let mut is_first = true
  while true {
    if at + 4 > len {
      raise TruncatedStream(offset=at)
    }
    let head = data[at].to_int()
    let is_last = (head & 0x80) != 0
    let block_type = head & 0x7F
    if block_type == 127 {
      raise UnsupportedFormat(detail="Forbidden FLAC metadata block type 127")
    }
    let block_len = (data[at + 1].to_int() << 16) |
      (data[at + 2].to_int() << 8) |
      data[at + 3].to_int()
    if at + 4 + block_len > len {
      raise TruncatedStream(offset=at)
    }
    let body = at + 4
    if is_first {
      if block_type != 0 || block_len != 34 {
        raise UnsupportedFormat(
          detail="RFC 9639 requires first metadata block to be 34-byte STREAMINFO",
        )
      }
      let min_bs = (data[body].to_int() << 8) | data[body + 1].to_int()
      let max_bs = (data[body + 2].to_int() << 8) | data[body + 3].to_int()
      if min_bs < 16 || max_bs < min_bs || max_bs > 65535 {
        raise InvalidBlockSize(size=min_bs)
      }
      let min_fs = (data[body + 4].to_int() << 16) |
        (data[body + 5].to_int() << 8) |
        data[body + 6].to_int()
      let max_fs = (data[body + 7].to_int() << 16) |
        (data[body + 8].to_int() << 8) |
        data[body + 9].to_int()
      let r = BitReader::new(data, body + 10)
      let sr = r.read_int(20)
      let ch = r.read_int(3) + 1
      let bps = r.read_int(5) + 1
      let total = r.read_u64(36).reinterpret_as_int64()
      if sr <= 0 {
        raise UnsupportedFormat(detail="FLAC STREAMINFO sample rate is zero")
      }
      if ch < 1 || ch > 8 {
        raise InvalidChannelCount(channels=ch)
      }
      if bps < 4 || bps > 32 {
        raise InvalidBitDepth(bits=bps)
      }
      info = Some({
        min_block_size: min_bs,
        max_block_size: max_bs,
        min_frame_size: min_fs,
        max_frame_size: max_fs,
        sample_rate: sr,
        channels: ch,
        bits_per_sample: bps,
        total_samples: total,
        first_frame_offset: 0,
      })
      is_first = false
    } else if block_type == 0 {
      raise UnsupportedFormat(detail="Duplicate FLAC STREAMINFO block")
    }
    at = body + block_len
    if is_last {
      break
    }
  }
  match info {
    Some(si) => { ..si, first_frame_offset: at }
    None => raise UnsupportedFormat(detail="Missing FLAC STREAMINFO block")
  }
}

///|
/// Decodes a FLAC Rice-coded residual partition with strict RFC 9639 §9.2.7 bounds checks.
fn decode_flac_residual(
  r : BitReader,
  pred_order : Int,
  block_size : Int,
  out : FixedArray[Int64],
) -> Unit raise CodecError {
  let coding_method = r.read_int(2)
  if coding_method > 1 {
    raise InvalidSubframe(detail="Reserved FLAC residual coding method")
  }
  let param_bits = if coding_method == 0 { 4 } else { 5 }
  let escape_code = if coding_method == 0 { 15 } else { 31 }
  let part_order = r.read_int(4)
  let partitions = 1 << part_order
  if block_size % partitions != 0 {
    raise InvalidPartitionOrder(block_size~, order=part_order, pred_order~)
  }
  let per = block_size >> part_order
  if per <= pred_order {
    raise InvalidPartitionOrder(block_size~, order=part_order, pred_order~)
  }
  let mut idx = pred_order
  for p in 0..<partitions {
    let count = if p == 0 { per - pred_order } else { per }
    let k = r.read_int(param_bits)
    if k == escape_code {
      let bits = r.read_int(5)
      for _i in 0..<count {
        out[idx] = r.read_signed_i64(bits)
        idx = idx + 1
      }
    } else {
      for _i in 0..<count {
        let q = r.read_unary().to_uint64()
        let rem = r.read_u64(k)
        let folded = (q << k) | rem
        // Zigzag unfold: even -> folded >> 1, odd -> -(folded >> 1) - 1.
        let half = (folded >> 1).reinterpret_as_int64()
        let val = if (folded & 1UL) == 0UL { half } else { -half - 1L }
        if val <= -2147483648L || val > 2147483647L {
          raise InvalidSubframe(
            detail="RFC 9639 residual value exceeds signed 32-bit one's complement limit",
          )
        }
        out[idx] = val
        idx = idx + 1
      }
    }
  }
}

///|
/// Decodes one FLAC subframe (CONSTANT, VERBATIM, FIXED 0..4, LPC 1..32) in exact Int64.
fn decode_flac_subframe(
  r : BitReader,
  sub_bits : Int,
  block_size : Int,
  out : FixedArray[Int64],
) -> Unit raise CodecError {
  if r.read_int(1) != 0 {
    raise InvalidSubframe(detail="Non-zero FLAC subframe header padding bit")
  }
  let stype = r.read_int(6)
  let wasted = if r.read_int(1) != 0 { r.read_unary() + 1 } else { 0 }
  let bits = sub_bits - wasted
  if bits <= 0 || bits > 33 {
    raise InvalidBitDepth(bits~)
  }
  if stype == 0 {
    // CONSTANT
    let v = r.read_signed_i64(bits)
    for i in 0..<block_size {
      out[i] = v
    }
  } else if stype == 1 {
    // VERBATIM
    for i in 0..<block_size {
      out[i] = r.read_signed_i64(bits)
    }
  } else if stype >= 8 && stype <= 12 {
    // FIXED order 0..4
    let order = stype - 8
    if order > block_size {
      raise InvalidSubframe(detail="FIXED order exceeds block size")
    }
    for i in 0..<order {
      out[i] = r.read_signed_i64(bits)
    }
    decode_flac_residual(r, order, block_size, out)
    for i in order..<block_size {
      let pred = if order == 0 {
        0L
      } else if order == 1 {
        out[i - 1]
      } else if order == 2 {
        2L * out[i - 1] - out[i - 2]
      } else if order == 3 {
        3L * out[i - 1] - 3L * out[i - 2] + out[i - 3]
      } else {
        4L * out[i - 1] - 6L * out[i - 2] + 4L * out[i - 3] - out[i - 4]
      }
      out[i] = out[i] + pred
    }
  } else if stype >= 32 {
    // LPC order 1..32
    let order = stype - 31
    if order > block_size {
      raise InvalidSubframe(detail="LPC order exceeds block size")
    }
    for i in 0..<order {
      out[i] = r.read_signed_i64(bits)
    }
    let precision = r.read_int(4) + 1
    if precision == 16 {
      raise InvalidSubframe(detail="Forbidden FLAC LPC precision 0b1111")
    }
    let shift = r.read_signed_i64(5).to_int()
    if shift < 0 {
      raise InvalidSubframe(detail="Forbidden negative FLAC LPC shift")
    }
    let coefs = FixedArray::make(order, 0L)
    for j in 0..<order {
      coefs[j] = r.read_signed_i64(precision)
    }
    decode_flac_residual(r, order, block_size, out)
    for i in order..<block_size {
      let mut sum = 0L
      for j in 0..<order {
        sum = sum + coefs[j] * out[i - 1 - j]
      }
      out[i] = out[i] + (sum >> shift)
    }
  } else {
    raise InvalidSubframe(detail="Reserved FLAC subframe type")
  }
  if wasted > 0 {
    for i in 0..<block_size {
      out[i] = out[i] << wasted
    }
  }
}

///|
/// Decodes an RFC 9639 FLAC stream with mandatory CRC-8 and CRC-16 validation.
pub fn decode_flac(data : Bytes) -> AudioSample raise CodecError {
  let info = parse_flac_streaminfo(data)
  let r = BitReader::new(data, info.first_frame_offset)
  let left_arr : Array[Double] = []
  let right_arr : Array[Double] = []
  let work_a = FixedArray::make(65536, 0L)
  let work_b = FixedArray::make(65536, 0L)
  let scale = 1.0 / @math.pow(2.0, (info.bits_per_sample - 1).to_double())
  let mut frame_idx = 0
  while r.byte_pos + 2 <= data.length() {
    let frame_start = r.byte_pos
    let sync = r.read_int(14)
    if sync != 0x3FFE {
      raise InvalidMagic(expected="FLAC frame sync 0x3FFE")
    }
    let reserved = r.read_int(1)
    if reserved != 0 {
      raise UnsupportedFormat(detail="FLAC frame header reserved bit is 1")
    }
    let _blocking = r.read_int(1)
    let bs_code = r.read_int(4)
    let sr_code = r.read_int(4)
    let ch_assign = r.read_int(4)
    let bps_code = r.read_int(3)
    if r.read_int(1) != 0 {
      raise UnsupportedFormat(detail="FLAC frame header trailing bit is 1")
    }
    if bs_code == 0 {
      raise InvalidBlockSize(size=0)
    }
    if sr_code == 15 {
      raise UnsupportedFormat(detail="Forbidden FLAC sample rate code 0b1111")
    }
    // UTF-8 coded frame or sample number (1 to 7 bytes).
    let first = r.read_int(8)
    if (first & 0x80) != 0 {
      let mut extra = 0
      let mut mask = 0x80
      while (first & mask) != 0 && mask > 1 {
        extra = extra + 1
        mask = mask >> 1
      }
      if extra < 2 || extra > 7 {
        raise UnsupportedFormat(detail="Invalid UTF-8 coded FLAC frame number")
      }
      for _k in 1..<extra {
        let cont = r.read_int(8)
        if (cont & 0xC0) != 0x80 {
          raise UnsupportedFormat(
            detail="Invalid continuation byte in FLAC frame number",
          )
        }
      }
    }
    let block_size = match bs_code {
      1 => 192
      2 => 576
      3 => 1152
      4 => 2304
      5 => 4608
      6 => r.read_int(8) + 1
      7 => r.read_int(16) + 1
      8 => 256
      9 => 512
      10 => 1024
      11 => 2048
      12 => 4096
      13 => 8192
      14 => 16384
      15 => 32768
      _ => raise InvalidBlockSize(size=0)
    }
    if sr_code == 12 {
      let _ = r.read_int(8)
    } else if sr_code == 13 || sr_code == 14 {
      let _ = r.read_int(16)
    }
    let header_end = r.byte_pos
    let expected_crc8 = crc8_flac(data, frame_start, header_end - frame_start)
    let got_crc8 = r.read_int(8).reinterpret_as_uint()
    if got_crc8 != expected_crc8 {
      raise Crc8Mismatch(frame=frame_idx, got=got_crc8, expected=expected_crc8)
    }
    let frame_bits = match bps_code {
      0 => info.bits_per_sample
      1 => 8
      2 => 12
      4 => 16
      5 => 20
      6 => 24
      7 => 32
      _ => raise InvalidBitDepth(bits=0)
    }
    let frame_ch = if ch_assign < 8 {
      ch_assign + 1
    } else if ch_assign <= 10 {
      2
    } else {
      raise InvalidChannelCount(channels=0)
    }
    if frame_ch != info.channels {
      raise InvalidChannelCount(channels=frame_ch)
    }
    let dummy_work = FixedArray::make(if frame_ch > 2 { block_size } else { 1 }, 0L)
    for c in 0..<frame_ch {
      let is_side = (ch_assign == 8 && c == 1) ||
        (ch_assign == 9 && c == 0) ||
        (ch_assign == 10 && c == 1)
      let sub_bits = frame_bits + (if is_side { 1 } else { 0 })
      let dst = if c == 0 {
        work_a
      } else if c == 1 {
        work_b
      } else {
        dummy_work
      }
      decode_flac_subframe(r, sub_bits, block_size, dst)
    }
    r.align_zero()
    let footer_start = r.byte_pos
    let expected_crc16 = crc16_flac(
      data,
      frame_start,
      footer_start - frame_start,
    )
    let got_crc16 = r.read_int(16).reinterpret_as_uint()
    if got_crc16 != expected_crc16 {
      raise Crc16Mismatch(
        frame=frame_idx,
        got=got_crc16,
        expected=expected_crc16,
      )
    }
    for i in 0..<block_size {
      let mut l = work_a[i]
      let mut rv = if frame_ch > 1 { work_b[i] } else { 0L }
      if ch_assign == 8 {
        rv = l - rv
      } else if ch_assign == 9 {
        l = l + rv
      } else if ch_assign == 10 {
        let side = rv
        let mid = (l << 1) | (side & 1L)
        l = (mid + side) >> 1
        rv = (mid - side) >> 1
      }
      left_arr.push(l.to_double() * scale)
      if frame_ch > 1 {
        right_arr.push(rv.to_double() * scale)
      }
    }
    frame_idx = frame_idx + 1
    if info.total_samples > 0L && left_arr.length().to_int64() >= info.total_samples {
      break
    }
  }
  let out_frames = if info.total_samples > 0L &&
    info.total_samples < left_arr.length().to_int64() {
    info.total_samples.to_int()
  } else {
    left_arr.length()
  }
  if out_frames == 0 ||
    (info.total_samples > 0L && left_arr.length().to_int64() < info.total_samples) {
    raise TruncatedStream(offset=r.byte_pos)
  }
  let left = FixedArray::make(out_frames, 0.0)
  for i in 0..<out_frames {
    left[i] = left_arr[i]
  }
  if info.channels > 1 {
    let right = FixedArray::make(out_frames, 0.0)
    for i in 0..<out_frames {
      right[i] = right_arr[i]
    }
    AudioSample::stereo(info.sample_rate, left, right)
  } else {
    AudioSample::mono(info.sample_rate, left)
  }
}

///|
/// Minimal RFC 9639 bit-writer for lossless FLAC encoding (VERBATIM/FIXED frames + CRC-8/CRC-16).
priv struct BitWriter {
  buf : Buffer
  mut bit_buf : UInt64
  mut bit_count : Int
}

///|
fn BitWriter::new() -> BitWriter {
  { buf: Buffer(), bit_buf: 0UL, bit_count: 0 }
}

///|
fn BitWriter::write_bits(self : BitWriter, val : UInt64, n : Int) -> Unit {
  if n == 0 {
    return
  }
  let mask = if n == 64 { 0xFFFFFFFFFFFFFFFFUL } else { (1UL << n) - 1UL }
  self.bit_buf = (self.bit_buf << n) | (val & mask)
  self.bit_count = self.bit_count + n
  while self.bit_count >= 8 {
    self.bit_count = self.bit_count - 8
    let b = ((self.bit_buf >> self.bit_count) & 0xFFUL).to_byte()
    self.buf.write_byte(b)
  }
}

///|
fn BitWriter::align_zero(self : BitWriter) -> Unit {
  if self.bit_count > 0 {
    self.write_bits(0UL, 8 - self.bit_count)
  }
}

///|
/// Encodes a mono or stereo AudioSample into a valid RFC 9639 PCM16 FLAC stream
/// complete with STREAMINFO metadata block, verbatim subframes, CRC-8, and CRC-16.
pub fn encode_flac_pcm16(sample : AudioSample) -> Bytes {
  let ch = match sample.right {
    Some(_) => 2
    None => 1
  }
  let frames = sample.frames
  let bs = if frames < 16 { 16 } else if frames > 4096 { 4096 } else { frames }
  let out = Buffer()
  // Magic + last-metadata STREAMINFO (type 0, len 34).
  out.write_bytesview(b"fLaC")
  out.write_byte(0x80)
  out.write_byte(0x00)
  out.write_byte(0x00)
  out.write_byte(0x22)
  let si = BitWriter::new()
  si.write_bits(bs.to_uint64(), 16)
  si.write_bits(bs.to_uint64(), 16)
  si.write_bits(0UL, 24)
  si.write_bits(0UL, 24)
  si.write_bits(sample.sample_rate.to_uint64(), 20)
  si.write_bits((ch - 1).to_uint64(), 3)
  si.write_bits(15UL, 5) // 16 bits - 1
  si.write_bits(frames.to_uint64(), 36)
  for _z in 0..<16 {
    si.write_bits(0UL, 8) // unknown MD5 (0 per RFC 9639 §8.2)
  }
  out.write_bytesview(si.buf.to_bytes())
  let mut pos = 0
  let mut frame_num = 0
  while pos < frames {
    let n = if frames - pos < bs { frames - pos } else { bs }
    let fw = BitWriter::new()
    fw.write_bits(0x3FFEUL, 14) // sync
    fw.write_bits(0UL, 1) // reserved
    fw.write_bits(0UL, 1) // fixed blocksize strategy
    fw.write_bits(7UL, 4) // 16-bit uncommon block size
    fw.write_bits(0UL, 4) // get sample rate from STREAMINFO
    fw.write_bits((ch - 1).to_uint64(), 4) // independent channels
    fw.write_bits(4UL, 3) // 16-bit
    fw.write_bits(0UL, 1) // reserved
    // Single-byte UTF-8 frame number for <128 frames, 2-byte for <2048.
    if frame_num < 128 {
      fw.write_bits(frame_num.to_uint64(), 8)
    } else {
      fw.write_bits((0xC0 | (frame_num >> 6)).to_uint64(), 8)
      fw.write_bits((0x80 | (frame_num & 0x3F)).to_uint64(), 8)
    }
    fw.write_bits((n - 1).to_uint64(), 16)
    let hdr_bytes = fw.buf.to_bytes()
    let c8 = crc8_flac(hdr_bytes, 0, hdr_bytes.length())
    fw.write_bits(c8.to_uint64(), 8)
    for c in 0..<ch {
      // Subframe header: 0 pad, type 1 (VERBATIM), 0 wasted.
      fw.write_bits(0UL, 1)
      fw.write_bits(1UL, 6)
      fw.write_bits(0UL, 1)
      for i in 0..<n {
        let v = if c == 0 {
          sample.left[pos + i]
        } else {
          match sample.right {
            Some(rb) => rb[pos + i]
            None => 0.0
          }
        }
        let q = clamp_double((v * 32768.0).round(), -32768.0, 32767.0).to_int()
        fw.write_bits((q & 0xFFFF).to_uint64(), 16)
      }
    }
    fw.align_zero()
    let frame_body = fw.buf.to_bytes()
    let c16 = crc16_flac(frame_body, 0, frame_body.length())
    out.write_bytesview(frame_body)
    out.write_byte(((c16 >> 8) & 0xFFU).to_byte())
    out.write_byte((c16 & 0xFFU).to_byte())
    pos = pos + n
    frame_num = frame_num + 1
  }
  out.to_bytes()
}
