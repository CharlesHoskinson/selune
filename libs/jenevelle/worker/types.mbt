///|
/// Core types, protocol envelopes, single-use transfer handles, and startup
/// validation for the Jenevelle v3 Web Worker pool (`SWB3-048`..`SWB3-057`).

///|
pub const WORKER_ABI_VERSION : String = "selune.web.v3/3"

///|
pub const WORKER_SCHEMA_VERSION : Int = 1

///|
pub const WORKER_MAX_IN_FLIGHT : Int = 4

///|
pub const WORKER_REQUEST_DEADLINE_MS : Int64 = 4000L

///|
pub const WORKER_MAX_CONSECUTIVE_TIMEOUTS : Int = 3

///|
pub const WORKER_DEFAULT_MAX_RETRIES : Int = 3

///|
/// Exact byte length of a SelûneCraft v3 worker chunk envelope:
/// 28-byte header ("SC3C" + cx + cz + residency + seed_lo + seed_hi) + 24,576 voxel bytes.
pub const WORKER_ENVELOPE_BYTES : Int = 24604

///|
/// Exact byte length of a canonical durable chunk (`SC3C` + cx + cz + 24,576 voxel bytes).
/// Must NEVER be accepted in place of a 24,604-byte worker envelope (`SWB3-054`).
pub const CANONICAL_CHUNK_BYTES : Int = 24588

///|
pub const WORKER_VOXEL_BYTES : Int = 24576

///|
#derive(Eq, Compare, Hash, Debug)
pub(all) struct ChunkKey {
  cx : Int
  cz : Int
}

///|
#derive(Eq, Debug)
pub(all) struct WorkerModuleConfig {
  pinned_url : String
  expected_digest : String
  abi_version : String
  schema_version : Int
}

///|
#derive(Eq, Debug)
pub(all) struct WorkerHandshake {
  abi_version : String
  module_id : String
  bundle_digest : String
  schema_version : Int
}

///|
#derive(Eq, Debug)
pub(all) struct WorkerRequestTag {
  worker_gen : UInt
  req_id : UInt64
  world_epoch : UInt64
  cx : Int
  cz : Int
  residency : UInt64
  seed_lo : Int
  seed_hi : Int
  gen_ver : Int
}

///|
#derive(Eq, Debug)
pub(all) struct WorkerEnvelopeHeader {
  cx : Int
  cz : Int
  residency : Int64
  seed_lo : Int
  seed_hi : Int
}

///|
#derive(Eq, Debug)
pub(all) enum WorkerError {
  InvalidModuleUrl(String)
  HandshakeMismatch(String)
  WorkerUnavailable(String)
  WorkerCrashed(String)
  RequestTimedOut(UInt64)
  UseAfterTransfer
  BadEnvelopeLength(Int)
  BadEnvelopeMagic
  EnvelopeTagMismatch(String)
  PoolSaturated
  WorldReplaced(UInt64)
}

///|
#derive(Eq, Debug)
pub(all) enum WorkerLifecycle {
  Idle
  Starting
  Ready
  Unavailable(String)
  Terminated
}

///|
/// Single-use owned byte buffer handle modeling transferable ArrayBuffer
/// ownership across the worker boundary (`SWB3-053`, `SWB3-057`).
/// Moving via `take_transfer()` detaches the handle; any subsequent access
/// fails deterministically with `UseAfterTransfer`.
pub struct TransferBytes {
  priv mut payload : Bytes?
  priv mut transferred : Bool
}

///|
pub fn TransferBytes::new(bytes : Bytes) -> TransferBytes {
  { payload: Some(bytes), transferred: false }
}

///|
pub fn TransferBytes::is_transferred(self : TransferBytes) -> Bool {
  self.transferred
}

///|
pub fn TransferBytes::byte_length(self : TransferBytes) -> Int {
  match self.payload {
    Some(b) => b.length()
    None => 0
  }
}

///|
pub fn TransferBytes::peek_bytes(
  self : TransferBytes,
) -> Result[Bytes, WorkerError] {
  if self.transferred {
    return Err(UseAfterTransfer)
  }
  match self.payload {
    Some(b) => Ok(b)
    None => Err(UseAfterTransfer)
  }
}

///|
pub fn TransferBytes::take_transfer(
  self : TransferBytes,
) -> Result[Bytes, WorkerError] {
  if self.transferred {
    return Err(UseAfterTransfer)
  }
  match self.payload {
    Some(b) => {
      self.payload = None
      self.transferred = true
      Ok(b)
    }
    None => {
      self.transferred = true
      Err(UseAfterTransfer)
    }
  }
}

///|
pub fn TransferBytes::release(self : TransferBytes) -> Unit {
  self.payload = None
  self.transferred = true
}

///|
pub(all) enum WorkerReplyMsg {
  HandshakeReply(WorkerHandshake)
  ChunkPayload(WorkerRequestTag, TransferBytes)
  JobError(WorkerRequestTag, String)
  RuntimeCrash(String)
}

///|
#derive(Eq, Debug)
pub(all) enum Settlement {
  Published(WorkerRequestTag, Bytes)
  TimedOut(WorkerRequestTag, Bool)
  Failed(WorkerRequestTag, WorkerError)
  Requeued(WorkerRequestTag, Int)
  TargetedFallback(ChunkKey, UInt64, WorkerError)
  DiscardedStale(WorkerRequestTag, String)
  CancelledByWorldSwitch(WorkerRequestTag)
}

///|
#derive(Eq, Debug)
pub(all) struct PendingJob {
  cx : Int
  cz : Int
  residency : UInt64
  seed_lo : Int
  seed_hi : Int
  gen_ver : Int
}

///|
#derive(Eq, Debug)
pub(all) struct PoolMetrics {
  mut posted : Int
  mut completed : Int
  mut timed_out : Int
  mut stale_discarded : Int
  mut peak_in_flight : Int
  mut targeted_fallbacks : Int
  mut bounded_dead_fallbacks : Int
  mut respawns : Int
}

///|
pub fn PoolMetrics::empty() -> PoolMetrics {
  {
    posted: 0,
    completed: 0,
    timed_out: 0,
    stale_discarded: 0,
    peak_in_flight: 0,
    targeted_fallbacks: 0,
    bounded_dead_fallbacks: 0,
    respawns: 0,
  }
}

///|
fn str_has_prefix(s : String, prefix : String) -> Bool {
  if prefix.length() > s.length() {
    return false
  }
  for i in 0..<prefix.length() {
    if s[i] != prefix[i] {
      return false
    }
  }
  true
}

///|
fn str_contains(s : String, needle : String) -> Bool {
  let n = needle.length()
  if n == 0 {
    return true
  }
  if n > s.length() {
    return false
  }
  let limit = s.length() - n + 1
  for start in 0..<limit {
    let mut matched = true
    for j in 0..<n {
      if s[start + j] != needle[j] {
        matched = false
        break
      }
    }
    if matched {
      return true
    }
  }
  false
}

///|
/// Validates worker startup module eligibility (`SWB3-048`):
/// - Must be a same-origin relative path (`./...` or `/...`, never `//`, `http:`, `https:`, `blob:`, `data:`, `javascript:`).
/// - Must carry an explicit version query pin (`?v=`) and non-empty bundle digest.
/// - Must match `WORKER_ABI_VERSION` and `WORKER_SCHEMA_VERSION`.
pub fn validate_module_config(
  cfg : WorkerModuleConfig,
) -> Result[Unit, WorkerError] {
  let url = cfg.pinned_url
  if url.length() == 0 {
    return Err(InvalidModuleUrl("empty worker module URL"))
  }
  if str_has_prefix(url, "blob:") ||
    str_has_prefix(url, "data:") ||
    str_has_prefix(url, "javascript:") ||
    str_has_prefix(url, "http:") ||
    str_has_prefix(url, "https:") ||
    str_has_prefix(url, "//") {
    return Err(InvalidModuleUrl("non-same-origin or dynamic worker scheme"))
  }
  if !str_has_prefix(url, "./") && !str_has_prefix(url, "/") {
    return Err(InvalidModuleUrl("worker URL must be a same-origin path"))
  }
  if str_contains(url, "..") {
    return Err(InvalidModuleUrl("parent path traversal forbidden"))
  }
  if !str_contains(url, "?v=") || str_contains(url, "?v=&") || url.has_suffix("?v=") {
    return Err(InvalidModuleUrl("worker URL missing pinned ?v= version tag"))
  }
  if cfg.expected_digest.length() == 0 {
    return Err(InvalidModuleUrl("missing expected bundle digest"))
  }
  if cfg.abi_version != WORKER_ABI_VERSION {
    return Err(HandshakeMismatch("unsupported worker ABI version"))
  }
  if cfg.schema_version != WORKER_SCHEMA_VERSION {
    return Err(HandshakeMismatch("unsupported worker schema version"))
  }
  Ok(())
}

///|
/// Validates the worker startup handshake against the pinned `WorkerModuleConfig` (`SWB3-048`).
pub fn validate_handshake(
  cfg : WorkerModuleConfig,
  hs : WorkerHandshake,
) -> Result[Unit, WorkerError] {
  if hs.abi_version != cfg.abi_version {
    return Err(HandshakeMismatch("ABI mismatch: " + hs.abi_version))
  }
  if hs.schema_version != cfg.schema_version {
    return Err(HandshakeMismatch("schema version mismatch"))
  }
  if hs.bundle_digest != cfg.expected_digest {
    return Err(HandshakeMismatch("bundle digest mismatch"))
  }
  if hs.module_id.length() == 0 {
    return Err(HandshakeMismatch("empty worker module_id"))
  }
  Ok(())
}

///|
fn write_i32_le(buf : FixedArray[Byte], offset : Int, value : Int) -> Unit {
  let u = value.reinterpret_as_uint()
  buf[offset] = (u & 0xFFU).to_byte()
  buf[offset + 1] = ((u >> 8) & 0xFFU).to_byte()
  buf[offset + 2] = ((u >> 16) & 0xFFU).to_byte()
  buf[offset + 3] = ((u >> 24) & 0xFFU).to_byte()
}

///|
fn write_i64_le(buf : FixedArray[Byte], offset : Int, value : Int64) -> Unit {
  let u = value.reinterpret_as_uint64()
  for i in 0..<8 {
    buf[offset + i] = ((u >> (i * 8)) & 0xFFUL).to_byte()
  }
}

///|
fn read_i32_le(bytes : Bytes, offset : Int) -> Int {
  let b0 = bytes[offset].to_uint()
  let b1 = bytes[offset + 1].to_uint()
  let b2 = bytes[offset + 2].to_uint()
  let b3 = bytes[offset + 3].to_uint()
  (b0 | (b1 << 8) | (b2 << 16) | (b3 << 24)).reinterpret_as_int()
}

///|
fn read_i64_le(bytes : Bytes, offset : Int) -> Int64 {
  let mut acc = 0UL
  for i in 0..<8 {
    acc = acc | (bytes[offset + i].to_uint64() << (i * 8))
  }
  acc.reinterpret_as_int64()
}

///|
/// Encodes a canonical 24,604-byte worker chunk envelope matching `mc_gen_chunk_with_params`.
pub fn encode_worker_envelope(
  cx : Int,
  cz : Int,
  residency : Int64,
  seed_lo : Int,
  seed_hi : Int,
  voxel_bytes : Bytes,
) -> Result[Bytes, WorkerError] {
  if voxel_bytes.length() != WORKER_VOXEL_BYTES {
    return Err(BadEnvelopeLength(28 + voxel_bytes.length()))
  }
  let out = FixedArray::make(WORKER_ENVELOPE_BYTES, b'\x00')
  out[0] = b'S'
  out[1] = b'C'
  out[2] = b'3'
  out[3] = b'C'
  write_i32_le(out, 4, cx)
  write_i32_le(out, 8, cz)
  write_i64_le(out, 12, residency)
  write_i32_le(out, 20, seed_lo)
  write_i32_le(out, 24, seed_hi)
  for i in 0..<WORKER_VOXEL_BYTES {
    out[28 + i] = voxel_bytes[i]
  }
  Ok(Bytes::from_array(out))
}

///|
/// Strictly validates a 24,604-byte worker envelope (`SWB3-054`).
/// Explicitly rejects 24,588-byte canonical durable chunks and any magic/tag mismatch.
pub fn validate_worker_envelope(
  payload : Bytes,
  expected_cx : Int,
  expected_cz : Int,
  expected_residency : UInt64,
  expected_seed_lo : Int,
  expected_seed_hi : Int,
) -> Result[WorkerEnvelopeHeader, WorkerError] {
  if payload.length() != WORKER_ENVELOPE_BYTES {
    return Err(BadEnvelopeLength(payload.length()))
  }
  if payload[0] != b'S' ||
    payload[1] != b'C' ||
    payload[2] != b'3' ||
    payload[3] != b'C' {
    return Err(BadEnvelopeMagic)
  }
  let cx = read_i32_le(payload, 4)
  let cz = read_i32_le(payload, 8)
  let residency = read_i64_le(payload, 12)
  let seed_lo = read_i32_le(payload, 20)
  let seed_hi = read_i32_le(payload, 24)
  if cx != expected_cx || cz != expected_cz {
    return Err(EnvelopeTagMismatch("chunk coordinate mismatch"))
  }
  if residency.reinterpret_as_uint64() != expected_residency {
    return Err(EnvelopeTagMismatch("residency mismatch"))
  }
  if seed_lo != expected_seed_lo || seed_hi != expected_seed_hi {
    return Err(EnvelopeTagMismatch("seed mismatch"))
  }
  Ok({ cx, cz, residency, seed_lo, seed_hi })
}
