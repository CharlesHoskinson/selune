///|
/// Bounds-checked binary readers/writers, IEEE CRC32, FNV-1a 64-bit hash, and SplitMix64 PRNG.

///|
priv struct ByteWriter {
  buf : Array[Byte]
}

///|
fn ByteWriter::new(capacity : Int) -> ByteWriter {
  { buf: Array(capacity~) }
}

///|
fn ByteWriter::write_u8(self : ByteWriter, v : Int) -> Unit {
  self.buf.push((v & 0xFF).to_byte())
}

///|
fn ByteWriter::write_byte(self : ByteWriter, b : Byte) -> Unit {
  self.buf.push(b)
}

///|
fn ByteWriter::write_bytes(self : ByteWriter, data : Bytes) -> Unit {
  for i = 0; i < data.length(); i = i + 1 {
    self.buf.push(data[i])
  }
}

///|
fn ByteWriter::write_u16_le(self : ByteWriter, v : Int) -> Unit {
  self.write_u8(v & 0xFF)
  self.write_u8((v >> 8) & 0xFF)
}

///|
fn ByteWriter::write_i16_le(self : ByteWriter, v : Int) -> Unit {
  self.write_u16_le(v & 0xFFFF)
}

///|
fn ByteWriter::write_u32_le(self : ByteWriter, v : UInt) -> Unit {
  self.buf.push((v & 0xFFU).reinterpret_as_int().to_byte())
  self.buf.push(((v >> 8) & 0xFFU).reinterpret_as_int().to_byte())
  self.buf.push(((v >> 16) & 0xFFU).reinterpret_as_int().to_byte())
  self.buf.push(((v >> 24) & 0xFFU).reinterpret_as_int().to_byte())
}

///|
fn ByteWriter::write_u64_le(self : ByteWriter, v : UInt64) -> Unit {
  self.write_u32_le((v & 0xFFFF_FFFFUL).to_uint())
  self.write_u32_le(((v >> 32) & 0xFFFF_FFFFUL).to_uint())
}

///|
fn ByteWriter::write_f32_le(self : ByteWriter, v : Double) -> Unit {
  let bits = Float::from_double(v).reinterpret_as_uint()
  self.write_u32_le(bits)
}

///|
fn ByteWriter::write_u16_be(self : ByteWriter, v : Int) -> Unit {
  self.write_u8((v >> 8) & 0xFF)
  self.write_u8(v & 0xFF)
}

///|
fn ByteWriter::write_u32_be(self : ByteWriter, v : UInt) -> Unit {
  self.buf.push(((v >> 24) & 0xFFU).reinterpret_as_int().to_byte())
  self.buf.push(((v >> 16) & 0xFFU).reinterpret_as_int().to_byte())
  self.buf.push(((v >> 8) & 0xFFU).reinterpret_as_int().to_byte())
  self.buf.push((v & 0xFFU).reinterpret_as_int().to_byte())
}

///|
fn ByteWriter::write_vlq(
  self : ByteWriter,
  value : Int,
  format : String,
) -> Result[Unit, RuntimeError] {
  if value < 0 || value > 0x0FFF_FFFF {
    return Err(
      MalformedCodec(format~, detail="VLQ value out of 28-bit range"),
    )
  }
  let tmp : FixedArray[Byte] = FixedArray::make(4, b'\x00')
  let mut v = value
  let mut count = 1
  tmp[0] = (v & 0x7F).to_byte()
  v = v >> 7
  while v > 0 {
    tmp[count] = ((v & 0x7F) | 0x80).to_byte()
    v = v >> 7
    count = count + 1
  }
  for i = count - 1; i >= 0; i = i - 1 {
    self.buf.push(tmp[i])
  }
  Ok(())
}

///|
fn ByteWriter::to_bytes(self : ByteWriter) -> Bytes {
  Bytes::from_array(self.buf)
}

///|
priv struct ByteReader {
  data : Bytes
  mut pos : Int
  limit : Int
}

///|
fn ByteReader::new(data : Bytes, start : Int, limit : Int) -> ByteReader {
  { data, pos: start, limit }
}

///|
fn ByteReader::remaining(self : ByteReader) -> Int {
  self.limit - self.pos
}

///|
fn ByteReader::ensure(
  self : ByteReader,
  n : Int,
  format : String,
) -> Result[Unit, RuntimeError] {
  if n < 0 || self.remaining() < n {
    return Err(
      TruncatedInput(format~, expected=self.pos + n, actual=self.limit),
    )
  }
  Ok(())
}

///|
fn ByteReader::read_u8(
  self : ByteReader,
  format : String,
) -> Result[Int, RuntimeError] {
  match self.ensure(1, format) {
    Err(e) => Err(e)
    Ok(_) => {
      let b = self.data[self.pos].to_int()
      self.pos = self.pos + 1
      Ok(b)
    }
  }
}

///|
fn ByteReader::read_u16_le(
  self : ByteReader,
  format : String,
) -> Result[Int, RuntimeError] {
  match self.ensure(2, format) {
    Err(e) => Err(e)
    Ok(_) => {
      let b0 = self.data[self.pos].to_int()
      let b1 = self.data[self.pos + 1].to_int()
      self.pos = self.pos + 2
      Ok(b0 | (b1 << 8))
    }
  }
}

///|
fn ByteReader::read_i16_le(
  self : ByteReader,
  format : String,
) -> Result[Int, RuntimeError] {
  match self.read_u16_le(format) {
    Err(e) => Err(e)
    Ok(u) => Ok(if u >= 32768 { u - 65536 } else { u })
  }
}

///|
fn ByteReader::read_u32_le(
  self : ByteReader,
  format : String,
) -> Result[UInt, RuntimeError] {
  match self.ensure(4, format) {
    Err(e) => Err(e)
    Ok(_) => {
      let b0 = self.data[self.pos].to_int().reinterpret_as_uint()
      let b1 = self.data[self.pos + 1].to_int().reinterpret_as_uint()
      let b2 = self.data[self.pos + 2].to_int().reinterpret_as_uint()
      let b3 = self.data[self.pos + 3].to_int().reinterpret_as_uint()
      self.pos = self.pos + 4
      Ok(b0 | (b1 << 8) | (b2 << 16) | (b3 << 24))
    }
  }
}

///|
fn ByteReader::read_u64_le(
  self : ByteReader,
  format : String,
) -> Result[UInt64, RuntimeError] {
  match self.read_u32_le(format) {
    Err(e) => Err(e)
    Ok(lo) =>
      match self.read_u32_le(format) {
        Err(e) => Err(e)
        Ok(hi) => Ok(lo.to_uint64() | (hi.to_uint64() << 32))
      }
  }
}

///|
fn ByteReader::read_f32_le(
  self : ByteReader,
  format : String,
) -> Result[Double, RuntimeError] {
  match self.read_u32_le(format) {
    Err(e) => Err(e)
    Ok(bits) => Ok(Float::reinterpret_from_uint(bits).to_double())
  }
}

///|
fn ByteReader::read_f64_le(
  self : ByteReader,
  format : String,
) -> Result[Double, RuntimeError] {
  match self.read_u64_le(format) {
    Err(e) => Err(e)
    Ok(bits) => Ok(bits.reinterpret_as_double())
  }
}

///|
fn ByteReader::read_u16_be(
  self : ByteReader,
  format : String,
) -> Result[Int, RuntimeError] {
  match self.ensure(2, format) {
    Err(e) => Err(e)
    Ok(_) => {
      let b0 = self.data[self.pos].to_int()
      let b1 = self.data[self.pos + 1].to_int()
      self.pos = self.pos + 2
      Ok((b0 << 8) | b1)
    }
  }
}

///|
fn ByteReader::read_u32_be(
  self : ByteReader,
  format : String,
) -> Result[UInt, RuntimeError] {
  match self.ensure(4, format) {
    Err(e) => Err(e)
    Ok(_) => {
      let b0 = self.data[self.pos].to_int().reinterpret_as_uint()
      let b1 = self.data[self.pos + 1].to_int().reinterpret_as_uint()
      let b2 = self.data[self.pos + 2].to_int().reinterpret_as_uint()
      let b3 = self.data[self.pos + 3].to_int().reinterpret_as_uint()
      self.pos = self.pos + 4
      Ok((b0 << 24) | (b1 << 16) | (b2 << 8) | b3)
    }
  }
}

///|
fn ByteReader::read_bytes(
  self : ByteReader,
  n : Int,
  format : String,
) -> Result[Bytes, RuntimeError] {
  match self.ensure(n, format) {
    Err(e) => Err(e)
    Ok(_) => {
      let start = self.pos
      let out = Bytes::makei(n, i => self.data[start + i])
      self.pos = start + n
      Ok(out)
    }
  }
}

///|
fn ByteReader::read_vlq(
  self : ByteReader,
  format : String,
) -> Result[Int, RuntimeError] {
  let mut acc = 0
  for i = 0; i < 4; i = i + 1 {
    match self.read_u8(format) {
      Err(e) => return Err(e)
      Ok(b) => {
        acc = (acc << 7) | (b & 0x7F)
        if (b & 0x80) == 0 {
          return Ok(acc)
        }
      }
    }
  }
  Err(MalformedCodec(format~, detail="VLQ exceeds 4 bytes"))
}

///|
fn bytes_match_4(
  data : Bytes,
  offset : Int,
  b0 : Byte,
  b1 : Byte,
  b2 : Byte,
  b3 : Byte,
) -> Bool {
  if offset < 0 || offset + 4 > data.length() {
    return false
  }
  data[offset] == b0 &&
  data[offset + 1] == b1 &&
  data[offset + 2] == b2 &&
  data[offset + 3] == b3
}

///|
fn is_finite_double(x : Double) -> Bool {
  !x.is_nan() && !x.is_inf()
}

///|
/// Computes standard IEEE 802.3 CRC-32 over `data[start..start+len)`.
pub fn crc32_ieee(data : Bytes, start : Int, len : Int) -> UInt {
  let mut crc = 0xFFFF_FFFFU
  let end = if start + len < data.length() { start + len } else { data.length() }
  let begin = if start < 0 { 0 } else { start }
  for i = begin; i < end; i = i + 1 {
    let b = data[i].to_int().reinterpret_as_uint()
    crc = crc ^ b
    for _bit = 0; _bit < 8; _bit = _bit + 1 {
      if (crc & 1U) != 0U {
        crc = (crc >> 1) ^ 0xEDB88320U
      } else {
        crc = crc >> 1
      }
    }
  }
  crc ^ 0xFFFF_FFFFU
}

///|
/// Computes a deterministic 64-bit FNV-1a checksum over `data`.
pub fn fnv1a_64_bytes(data : Bytes) -> UInt64 {
  let mut h = 0xCBF2_9CE4_8422_2325UL
  let prime = 0x0000_0100_0000_01B3UL
  for i = 0; i < data.length(); i = i + 1 {
    h = h ^ data[i].to_int().to_uint64()
    h = h * prime
  }
  h
}

///|
fn fnv1a_64_step_u16_le(h : UInt64, v : Int) -> UInt64 {
  let prime = 0x0000_0100_0000_01B3UL
  let lo = (v & 0xFF).to_uint64()
  let hi = ((v >> 8) & 0xFF).to_uint64()
  let h1 = (h ^ lo) * prime
  (h1 ^ hi) * prime
}

///|
fn fnv1a_64_step_u32_le(h : UInt64, v : UInt) -> UInt64 {
  let prime = 0x0000_0100_0000_01B3UL
  let b0 = (v & 0xFFU).to_uint64()
  let b1 = ((v >> 8) & 0xFFU).to_uint64()
  let b2 = ((v >> 16) & 0xFFU).to_uint64()
  let b3 = ((v >> 24) & 0xFFU).to_uint64()
  let h1 = (h ^ b0) * prime
  let h2 = (h1 ^ b1) * prime
  let h3 = (h2 ^ b2) * prime
  (h3 ^ b3) * prime
}

///|
priv struct SplitMix64 {
  mut state : UInt64
}

///|
fn SplitMix64::new(seed : UInt64) -> SplitMix64 {
  { state: seed }
}

///|
fn SplitMix64::next_u64(self : SplitMix64) -> UInt64 {
  self.state = self.state + 0x9E37_79B9_7F4A_7C15UL
  let mut z = self.state
  z = (z ^ (z >> 30)) * 0xBF58_476D_1CE4_E5B9UL
  z = (z ^ (z >> 27)) * 0x94D0_49BB_1331_11EBUL
  z ^ (z >> 31)
}

///|
/// Returns a deterministic uniform Double in [0.0, 1.0).
fn SplitMix64::next_unit(self : SplitMix64) -> Double {
  let top53 = (self.next_u64() >> 11).to_double()
  top53 / 9007199254740992.0
}

///|
/// Pure algebraic IEEE-754 odd polynomial approximation of sin(2*pi*phase) for
/// phase in [0, 1). Identical across native, wasm, wasm-gc, and js backends
/// because it relies exclusively on IEEE-754 +, -, and * (zero libm drift).
fn sin_unit_deterministic(phase : Double) -> Double {
  let p = phase - phase.floor()
  // Map p in [0, 1) to x in [-pi/2, pi/2] via quarter-wave symmetry.
  let pi = 3.14159265358979323846
  let half_pi = 1.57079632679489661923
  let x = if p < 0.25 {
    p * 2.0 * pi
  } else if p < 0.75 {
    (0.5 - p) * 2.0 * pi
  } else {
    (p - 1.0) * 2.0 * pi
  }
  let clamped = if x > half_pi {
    half_pi
  } else if x < -half_pi {
    -half_pi
  } else {
    x
  }
  let x2 = clamped * clamped
  // 9th-order Taylor/Horner polynomial on [-pi/2, pi/2]: max error < 4e-6.
  clamped *
  (1.0 +
    x2 *
    (-0.16666666666666666 +
      x2 *
      (0.008333333333333333 +
        x2 * (-0.0001984126984126984 + x2 * 0.0000027557319223985893))))
}

///|
/// Deterministic MIDI note to Hz (440 * 2^((midi - 69)/12)) using exact octave
/// shifts and a 12-semitone algebraic ratio table (zero libm pow drift).
fn midi_to_hz_deterministic(midi : Double) -> Double {
  let semis = midi - 69.0
  let oct_d = (semis / 12.0).floor()
  let mut oct = oct_d.to_int()
  let frac = semis - oct_d * 12.0
  // Clamp fractional semitone to [0, 12) and apply 2^(frac/12) via cubic Horner on y = frac*ln(2)/12.
  let ln2_div_12 = 0.05776226504666210912
  let y = frac * ln2_div_12
  // 7th-order Taylor for exp(y) on [0, ln(2)]: max relative error < 1e-6.
  let exp_y = 1.0 +
    y *
    (1.0 +
      y *
      (0.5 +
        y *
        (0.16666666666666666 +
          y *
          (0.041666666666666664 +
            y *
            (0.008333333333333333 +
              y * (0.001388888888888889 + y * 0.0001984126984126984))))))
  let mut scale = 1.0
  while oct > 0 {
    scale = scale * 2.0
    oct = oct - 1
  }
  while oct < 0 {
    scale = scale * 0.5
    oct = oct + 1
  }
  440.0 * scale * exp_y
}
