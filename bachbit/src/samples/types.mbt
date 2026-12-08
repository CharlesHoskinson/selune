///|
const TWO_PI : Double = 6.28318530717958647692

///|
const PI : Double = 3.14159265358979323846

///|
const HALF_PI : Double = 1.57079632679489661923

///|
/// Typed error returned by WAV and RFC 9639 FLAC validators and decoders.
#derive(Debug, Eq)
pub(all) suberror CodecError {
  InvalidMagic(expected~ : String)
  TruncatedStream(offset~ : Int)
  UnsupportedFormat(detail~ : String)
  Crc8Mismatch(frame~ : Int, got~ : UInt, expected~ : UInt)
  Crc16Mismatch(frame~ : Int, got~ : UInt, expected~ : UInt)
  InvalidBlockSize(size~ : Int)
  InvalidChannelCount(channels~ : Int)
  InvalidBitDepth(bits~ : Int)
  InvalidPartitionOrder(block_size~ : Int, order~ : Int, pred_order~ : Int)
  InvalidSubframe(detail~ : String)
}

///|
/// Sample sustain loop mode matching SF2/SFZ conventions.
#derive(Debug, Eq)
pub(all) enum LoopMode {
  NoLoop
  OneShot
  ForwardLoop
  SustainLoop
  PingPong
}

///|
/// License provenance tier governing persistent asset caching.
#derive(Debug, Eq)
pub(all) enum LicenseTier {
  Permissive(spdx~ : String)
  OptIn(pack~ : String)
  Unverified
}

///|
/// Returns true only when an asset's license permits persistent cache storage.
pub fn permits_persistent_cache(tier : LicenseTier) -> Bool {
  match tier {
    Permissive(_) => true
    OptIn(_) => false
    Unverified => false
  }
}

///|
/// Planar audio sample buffer with optional stereo right channel and loop metadata.
#derive(Debug, Eq)
pub(all) struct AudioSample {
  sample_rate : Int
  channels : Int
  frames : Int
  left : FixedArray[Double]
  right : FixedArray[Double]?
  loop_start : Int?
  loop_end : Int?
  root_midi : Double?
}

///|
/// Creates a mono AudioSample from a planar channel buffer.
pub fn AudioSample::mono(
  sample_rate : Int,
  data : FixedArray[Double],
) -> AudioSample {
  {
    sample_rate,
    channels: 1,
    frames: data.length(),
    left: data,
    right: None,
    loop_start: None,
    loop_end: None,
    root_midi: None,
  }
}

///|
/// Creates a stereo AudioSample from left and right channel buffers.
pub fn AudioSample::stereo(
  sample_rate : Int,
  left : FixedArray[Double],
  right : FixedArray[Double],
) -> AudioSample {
  let frames = if left.length() < right.length() {
    left.length()
  } else {
    right.length()
  }
  {
    sample_rate,
    channels: 2,
    frames,
    left,
    right: Some(right),
    loop_start: None,
    loop_end: None,
    root_midi: None,
  }
}

///|
/// Returns a copy of this AudioSample annotated with sustain loop bounds.
pub fn AudioSample::with_loop(
  self : AudioSample,
  loop_start : Int,
  loop_end : Int,
) -> AudioSample {
  { ..self, loop_start: Some(loop_start), loop_end: Some(loop_end) }
}

///|
/// Returns a copy of this AudioSample annotated with a root MIDI pitch.
pub fn AudioSample::with_root(
  self : AudioSample,
  root_midi : Double,
) -> AudioSample {
  { ..self, root_midi: Some(root_midi) }
}

///|
/// Computes root-mean-square energy across all channels and frames.
pub fn AudioSample::rms(self : AudioSample) -> Double {
  if self.frames <= 0 {
    return 0.0
  }
  let mut sum = 0.0
  let mut count = 0
  for i in 0..<self.frames {
    let l = self.left[i]
    sum = sum + l * l
    count = count + 1
    match self.right {
      Some(r) => {
        let rv = r[i]
        sum = sum + rv * rv
        count = count + 1
      }
      None => ()
    }
  }
  if count == 0 {
    0.0
  } else {
    (sum / count.to_double()).sqrt()
  }
}

///|
/// Computes maximum absolute sample peak across all channels and frames.
pub fn AudioSample::peak(self : AudioSample) -> Double {
  let mut pk = 0.0
  for i in 0..<self.frames {
    let l = self.left[i].abs()
    if l > pk {
      pk = l
    }
    match self.right {
      Some(r) => {
        let rv = r[i].abs()
        if rv > pk {
          pk = rv
        }
      }
      None => ()
    }
  }
  pk
}

///|
/// Clamps a double-precision float into [lo, hi].
fn clamp_double(x : Double, lo : Double, hi : Double) -> Double {
  if x < lo {
    lo
  } else if x > hi {
    hi
  } else {
    x
  }
}

///|
/// Converts a MIDI note number to frequency in Hz (A4 = 69 -> 440 Hz).
pub fn midi_to_hz(midi : Double) -> Double {
  440.0 * @math.pow(2.0, (midi - 69.0) / 12.0)
}
