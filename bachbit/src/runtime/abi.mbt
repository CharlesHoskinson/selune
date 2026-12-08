///|
/// Walzer-MBT Multi-Target Runtime ABI contract, version handshake, and typed errors.

///|
pub const ABI_MAJOR : Int = 1

///|
pub const ABI_MINOR : Int = 0

///|
pub const MAX_BLOCK_FRAMES : Int = 4096

///|
pub const DEFAULT_SAMPLE_RATE : Int = 48000

///|
pub const MIN_SAMPLE_RATE : Int = 8000

///|
pub const MAX_SAMPLE_RATE : Int = 384000

///|
pub const WASM_SLAB_BYTES : Int = 1048576

///|
pub const WZR3_MAGIC : UInt = 0x575A5233U

///|
pub const WZR3_VERSION : Int = 3

///|
pub const FEATURE_WAV_CODEC : UInt = 1U

///|
pub const FEATURE_SMF_CODEC : UInt = 2U

///|
pub const FEATURE_WZR3_BINARY : UInt = 4U

///|
pub const FEATURE_TPDF_DITHER : UInt = 8U

///|
pub const FEATURE_LIVE_MIDI : UInt = 16U

///|
pub const FEATURE_PLANAR_RT : UInt = 32U

///|
#derive(Debug, Eq)
pub(all) enum RuntimeError {
  AbiMismatch(expected_major~ : Int, got_major~ : Int, got_minor~ : Int)
  MalformedCodec(format~ : String, detail~ : String)
  TruncatedInput(format~ : String, expected~ : Int, actual~ : Int)
  ChecksumMismatch(expected~ : UInt, actual~ : UInt)
  InvalidArgument(detail~ : String)
  InvalidHandle(slot~ : Int, generation~ : Int)
  NonFiniteSample(frame~ : Int, channel~ : Int)
  BufferOverflow(capacity~ : Int, requested~ : Int)
}

///|
#derive(Debug, Eq)
pub(all) enum ProcessStatus {
  Continue
  Tail
  Sleep
  ErrInvalid
  ErrBounds
  ErrAbiMismatch
}

///|
pub fn ProcessStatus::to_code(self : ProcessStatus) -> Int {
  match self {
    Continue => 1
    Tail => 3
    Sleep => 4
    ErrInvalid => -1
    ErrBounds => -2
    ErrAbiMismatch => -3
  }
}

///|
pub fn ProcessStatus::from_code(code : Int) -> ProcessStatus? {
  match code {
    1 => Some(Continue)
    3 => Some(Tail)
    4 => Some(Sleep)
    -1 => Some(ErrInvalid)
    -2 => Some(ErrBounds)
    -3 => Some(ErrAbiMismatch)
    _ => None
  }
}

///|
#derive(Debug, Eq)
pub(all) struct AbiVersion {
  major : Int
  minor : Int
}

///|
#derive(Debug, Eq)
pub(all) struct AbiInfo {
  version : AbiVersion
  max_block_frames : Int
  slab_bytes : Int
  wzr_magic : UInt
  features : UInt
}

///|
pub fn abi_version() -> AbiVersion {
  { major: ABI_MAJOR, minor: ABI_MINOR }
}

///|
/// Negotiates ABI compatibility with a native or WebAssembly host.
/// Rejects any major version != ABI_MAJOR or negative minor version with
/// `RuntimeError::AbiMismatch` without mutating any runtime state.
pub fn abi_handshake(major : Int, minor : Int) -> Result[AbiInfo, RuntimeError] {
  if major != ABI_MAJOR || minor < 0 {
    return Err(
      AbiMismatch(
        expected_major=ABI_MAJOR,
        got_major=major,
        got_minor=minor,
      ),
    )
  }
  let effective_minor = if minor < ABI_MINOR { minor } else { ABI_MINOR }
  let all_features = FEATURE_WAV_CODEC |
    FEATURE_SMF_CODEC |
    FEATURE_WZR3_BINARY |
    FEATURE_TPDF_DITHER |
    FEATURE_LIVE_MIDI |
    FEATURE_PLANAR_RT
  Ok({
    version: { major: ABI_MAJOR, minor: effective_minor },
    max_block_frames: MAX_BLOCK_FRAMES,
    slab_bytes: WASM_SLAB_BYTES,
    wzr_magic: WZR3_MAGIC,
    features: all_features,
  })
}
