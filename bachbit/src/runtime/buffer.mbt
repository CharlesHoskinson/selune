///|
/// Planar stereo audio buffer with TPDF dithering, interleaved f32/i16 conversion,
/// and deterministic cross-target parity checksums.

///|
pub const DEFAULT_DITHER_SEED : UInt64 = 0x5741_4C5A_4552_3331UL

///|
pub(all) struct StereoBuffer {
  sample_rate : Int
  frames : Int
  left : FixedArray[Double]
  right : FixedArray[Double]
}

///|
pub fn StereoBuffer::new(
  frames : Int,
  sample_rate? : Int = DEFAULT_SAMPLE_RATE,
) -> Result[StereoBuffer, RuntimeError] {
  if frames < 0 {
    return Err(InvalidArgument(detail="frames must be non-negative"))
  }
  if sample_rate < MIN_SAMPLE_RATE || sample_rate > MAX_SAMPLE_RATE {
    return Err(
      InvalidArgument(detail="sample_rate out of [8000, 384000] range"),
    )
  }
  Ok({
    sample_rate,
    frames,
    left: FixedArray::make(frames, 0.0),
    right: FixedArray::make(frames, 0.0),
  })
}

///|
/// Returns true iff every sample in both channels is finite (no NaN or +/-Inf).
pub fn StereoBuffer::all_finite(self : StereoBuffer) -> Bool {
  for i = 0; i < self.frames; i = i + 1 {
    if !is_finite_double(self.left[i]) || !is_finite_double(self.right[i]) {
      return false
    }
  }
  true
}

///|
pub fn StereoBuffer::validate_finite(
  self : StereoBuffer,
) -> Result[Unit, RuntimeError] {
  for i = 0; i < self.frames; i = i + 1 {
    if !is_finite_double(self.left[i]) {
      return Err(NonFiniteSample(frame=i, channel=0))
    }
    if !is_finite_double(self.right[i]) {
      return Err(NonFiniteSample(frame=i, channel=1))
    }
  }
  Ok(())
}

///|
pub fn StereoBuffer::peak_abs(self : StereoBuffer) -> Double {
  let mut peak = 0.0
  for i = 0; i < self.frames; i = i + 1 {
    let al = self.left[i].abs()
    let ar = self.right[i].abs()
    if al > peak {
      peak = al
    }
    if ar > peak {
      peak = ar
    }
  }
  peak
}

///|
pub fn StereoBuffer::rms(self : StereoBuffer) -> Double {
  if self.frames == 0 {
    return 0.0
  }
  let mut sum = 0.0
  for i = 0; i < self.frames; i = i + 1 {
    sum = sum + self.left[i] * self.left[i] + self.right[i] * self.right[i]
  }
  (sum / (self.frames * 2).to_double()).sqrt()
}

///|
/// Computes the maximum absolute sample difference across both stereo channels.
pub fn StereoBuffer::peak_abs_diff(
  self : StereoBuffer,
  other : StereoBuffer,
) -> Result[Double, RuntimeError] {
  if self.frames != other.frames || self.sample_rate != other.sample_rate {
    return Err(
      InvalidArgument(detail="StereoBuffer dimensions or sample rates differ"),
    )
  }
  let mut max_diff = 0.0
  for i = 0; i < self.frames; i = i + 1 {
    let dl = (self.left[i] - other.left[i]).abs()
    let dr = (self.right[i] - other.right[i]).abs()
    if dl > max_diff {
      max_diff = dl
    }
    if dr > max_diff {
      max_diff = dr
    }
  }
  Ok(max_diff)
}

///|
fn clamp_unit(x : Double) -> Double {
  if x > 1.0 {
    1.0
  } else if x < -1.0 {
    -1.0
  } else {
    x
  }
}

///|
fn round_to_i16_clamped(scaled : Double) -> Int {
  let r = if scaled >= 0.0 {
    (scaled + 0.5).floor().to_int()
  } else {
    (scaled - 0.5).ceil().to_int()
  }
  if r > 32767 {
    32767
  } else if r < -32768 {
    -32768
  } else {
    r
  }
}

///|
/// Converts planar Double samples to interleaved 32-bit IEEE float `[L0, R0, L1, R1, ...]`.
pub fn StereoBuffer::to_interleaved_f32(self : StereoBuffer) -> FixedArray[Float] {
  let out : FixedArray[Float] = FixedArray::make(
    self.frames * 2,
    Float::from_double(0.0),
  )
  for i = 0; i < self.frames; i = i + 1 {
    out[i * 2] = Float::from_double(self.left[i])
    out[i * 2 + 1] = Float::from_double(self.right[i])
  }
  out
}

///|
/// Converts planar Double samples to interleaved signed 16-bit PCM integers using
/// optional deterministic TPDF (triangular PDF) dithering over [-1, +1] LSB.
pub fn StereoBuffer::to_interleaved_i16_tpdf(
  self : StereoBuffer,
  dither? : Bool = true,
  seed? : UInt64 = DEFAULT_DITHER_SEED,
) -> FixedArray[Int] {
  let out : FixedArray[Int] = FixedArray::make(self.frames * 2, 0)
  let rng = SplitMix64::new(seed)
  for i = 0; i < self.frames; i = i + 1 {
    let dl = if dither { rng.next_unit() - rng.next_unit() } else { 0.0 }
    let dr = if dither { rng.next_unit() - rng.next_unit() } else { 0.0 }
    let sl = clamp_unit(self.left[i]) * 32768.0 + dl
    let sr = clamp_unit(self.right[i]) * 32768.0 + dr
    out[i * 2] = round_to_i16_clamped(sl)
    out[i * 2 + 1] = round_to_i16_clamped(sr)
  }
  out
}

///|
/// Deterministic 64-bit FNV-1a checksum over non-dithered PCM16 stereo frames.
pub fn StereoBuffer::checksum_pcm16(self : StereoBuffer) -> UInt64 {
  let mut h = 0xCBF2_9CE4_8422_2325UL
  for i = 0; i < self.frames; i = i + 1 {
    let l = round_to_i16_clamped(clamp_unit(self.left[i]) * 32768.0)
    let r = round_to_i16_clamped(clamp_unit(self.right[i]) * 32768.0)
    h = fnv1a_64_step_u16_le(h, l)
    h = fnv1a_64_step_u16_le(h, r)
  }
  h
}

///|
/// Deterministic 64-bit FNV-1a checksum over IEEE-754 f32 stereo frames.
pub fn StereoBuffer::checksum_f32(self : StereoBuffer) -> UInt64 {
  let mut h = 0xCBF2_9CE4_8422_2325UL
  for i = 0; i < self.frames; i = i + 1 {
    let lb = Float::from_double(self.left[i]).reinterpret_as_uint()
    let rb = Float::from_double(self.right[i]).reinterpret_as_uint()
    h = fnv1a_64_step_u32_le(h, lb)
    h = fnv1a_64_step_u32_le(h, rb)
  }
  h
}
