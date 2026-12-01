///|
/// Core types, constants, and validation rules for the Silverfire Safe Multicore
/// wire protocol (`SFMT` v1) and deterministic batch execution (`libs/silverfire_mt_web/`).
/// Portable across `native`, `wasm`, `wasm-gc`, and `js`.

///|
/// ASCII `"SFMT"` (`0x53, 0x46, 0x4D, 0x54`) as a little-endian UInt32 magic value.
pub const SFMT_MAGIC : UInt = 0x53464D54U

///|
pub const SFMT_VERSION : UInt16 = 1

///|
/// Exact byte width of the 8-field little-endian SFMT frame header:
/// `magic(4) + version(2) + msg_type(2) + epoch(8) + op_kind(4) + start_slot(4) + item_count(4) + payload_len(4) = 32`.
pub const SFMT_HEADER_BYTES : Int = 32

///|
/// Exact byte width of the READY handshake payload:
/// `worker_id(4) + pid(4) + build_digest(32) + table_digest(32) = 72`.
pub const SFMT_READY_PAYLOAD_BYTES : Int = 72

///|
/// Hard ceiling on a single SFMT frame payload (4 MiB).
pub const MAX_FRAME_BYTES : Int = 4 * 1024 * 1024

///|
/// Hard ceiling on total items in a single batch or binary receipt (1,048,576 items)
/// to prevent untrusted length prefixes from triggering OOM allocations.
pub const MAX_BATCH_ITEMS : Int = 1_048_576

///|
/// Hard ceiling on total CHUNK_RESP frames in a single binary merge bundle.
pub const MAX_BUNDLE_FRAMES : Int = 1_048_576

///|
pub const DEFAULT_CHUNK_SIZE : Int = 16

///|
pub const MIN_CHUNK_SIZE : Int = 1

///|
pub const MAX_CHUNK_SIZE : Int = 256

///|
pub const MIN_WORKERS : Int = 1

///|
pub const MAX_WORKERS : Int = 32

///|
pub const DEFAULT_DEADLINE_MS : Int = 30_000

///|
#derive(Eq, Debug)
pub(all) enum MtOpKind {
  Sha256
  Ed25519Verify
  EcdsaSecp256k1Cip49
  EcdsaSecp256k1Der
  EcdsaP256Der
  ConwayUtxoPrecheck
}

///|
pub fn MtOpKind::to_wire_u32(self : MtOpKind) -> UInt {
  match self {
    Sha256 => 1U
    Ed25519Verify => 2U
    EcdsaSecp256k1Cip49 => 3U
    EcdsaSecp256k1Der => 4U
    EcdsaP256Der => 5U
    ConwayUtxoPrecheck => 6U
  }
}

///|
pub fn MtOpKind::from_wire_u32(tag : UInt) -> MtOpKind? {
  match tag {
    1U => Some(Sha256)
    2U => Some(Ed25519Verify)
    3U => Some(EcdsaSecp256k1Cip49)
    4U => Some(EcdsaSecp256k1Der)
    5U => Some(EcdsaP256Der)
    6U => Some(ConwayUtxoPrecheck)
    _ => None
  }
}

///|
#derive(Eq, Debug)
pub(all) enum MtMsgType {
  Ready
  ChunkReq
  ChunkResp
  Shutdown
  Error
}

///|
pub fn MtMsgType::to_wire_u16(self : MtMsgType) -> UInt16 {
  match self {
    Ready => 1
    ChunkReq => 2
    ChunkResp => 3
    Shutdown => 4
    Error => 5
  }
}

///|
pub fn MtMsgType::from_wire_u16(tag : UInt16) -> MtMsgType? {
  match tag {
    1 => Some(Ready)
    2 => Some(ChunkReq)
    3 => Some(ChunkResp)
    4 => Some(Shutdown)
    5 => Some(Error)
    _ => None
  }
}

///|
#derive(Eq, Debug)
pub(all) struct MtBatchConfig {
  workers : Int
  chunk_size : Int
  deadline_ms : Int
  worker_bin : String
}

///|
pub fn MtBatchConfig::default(
  workers? : Int = 1,
  chunk_size? : Int = DEFAULT_CHUNK_SIZE,
  deadline_ms? : Int = DEFAULT_DEADLINE_MS,
  worker_bin? : String = "",
) -> MtBatchConfig {
  { workers, chunk_size, deadline_ms, worker_bin }
}

///|
pub fn MtBatchConfig::validate(
  self : MtBatchConfig,
) -> Result[MtBatchConfig, MtBatchError] {
  if self.workers < MIN_WORKERS || self.workers > MAX_WORKERS {
    return Err(
      InvalidConfig(
        "workers must be in [1, 32], got " + self.workers.to_string(),
      ),
    )
  }
  if self.chunk_size < MIN_CHUNK_SIZE || self.chunk_size > MAX_CHUNK_SIZE {
    return Err(
      InvalidConfig(
        "chunk_size must be in [1, 256], got " + self.chunk_size.to_string(),
      ),
    )
  }
  if self.deadline_ms < 0 {
    return Err(
      InvalidConfig(
        "deadline_ms must be non-negative, got " + self.deadline_ms.to_string(),
      ),
    )
  }
  let resolved_deadline = if self.deadline_ms == 0 {
    DEFAULT_DEADLINE_MS
  } else {
    self.deadline_ms
  }
  Ok({ ..self, deadline_ms: resolved_deadline })
}

///|
#derive(Eq, Debug)
pub(all) struct MtSlotVerdict {
  slot : Int
  code : Int
  payload : Bytes
}

///|
#derive(Eq, Debug)
pub(all) enum MtBatchError {
  InvalidConfig(String)
  SpawnFailed(String)
  HandshakeMismatch(String)
  WorkerLost(Int, Int, Int)
  DeadlineExceeded(Int)
  ProtocolError(String)
  Cancelled
}

///|
#derive(Eq, Debug)
pub(all) struct MtBatchReceipt {
  workers_used : Int
  chunk_size : Int
  epoch : UInt64
  item_count : Int
  first_error_slot : Int
  canonical_digest : Bytes
  verdicts : Array[MtSlotVerdict]
}

///|
#derive(Eq, Debug)
pub(all) struct SfmtHeader {
  magic : UInt
  version : UInt16
  msg_type : MtMsgType
  epoch : UInt64
  op_kind_raw : UInt
  start_slot : UInt
  item_count : UInt
  payload_len : UInt
}

///|
#derive(Eq, Debug)
pub(all) struct ReadyHandshake {
  epoch : UInt64
  worker_id : UInt
  pid : UInt
  build_digest : Bytes
  table_digest : Bytes
}

///|
#derive(Eq, Debug)
pub(all) struct ChunkRequest {
  epoch : UInt64
  op : MtOpKind
  start_slot : Int
  items : Array[Bytes]
}

///|
#derive(Eq, Debug)
pub(all) struct ChunkResponse {
  epoch : UInt64
  op : MtOpKind
  start_slot : Int
  verdicts : Array[MtSlotVerdict]
}

///|
#derive(Eq, Debug)
pub(all) struct WorkerErrorFrame {
  epoch : UInt64
  worker_id : Int
  start_slot : Int
  item_count : Int
  error_code : Int
  message : String
}

///|
/// Direction-indexed wire tag for Host -> Worker messages (`E2`).
/// Adding a variant without handling it in `HostToWorkerTag::to_wire_u16` or
/// `decode_host_to_worker_frame` is a compile error (exhaustive match).
#derive(Eq, Debug)
pub(all) enum HostToWorkerTag {
  ChunkReq
  Shutdown
}

///|
pub fn HostToWorkerTag::to_wire_u16(self : HostToWorkerTag) -> UInt16 {
  match self {
    ChunkReq => 2
    Shutdown => 4
  }
}

///|
pub fn HostToWorkerTag::from_wire_u16(tag : UInt16) -> HostToWorkerTag? {
  match tag {
    2 => Some(ChunkReq)
    4 => Some(Shutdown)
    _ => None
  }
}

///|
/// Direction-indexed wire tag for Worker -> Host messages (`E2`).
/// Adding a variant without handling it in `WorkerToHostTag::to_wire_u16` or
/// `decode_worker_to_host_frame` is a compile error (exhaustive match).
#derive(Eq, Debug)
pub(all) enum WorkerToHostTag {
  Ready
  ChunkResp
  Error
}

///|
pub fn WorkerToHostTag::to_wire_u16(self : WorkerToHostTag) -> UInt16 {
  match self {
    Ready => 1
    ChunkResp => 3
    Error => 5
  }
}

///|
pub fn WorkerToHostTag::from_wire_u16(tag : UInt16) -> WorkerToHostTag? {
  match tag {
    1 => Some(Ready)
    3 => Some(ChunkResp)
    5 => Some(Error)
    _ => None
  }
}

///|
/// Direction-indexed decoded Host -> Worker message (`E2`).
#derive(Eq, Debug)
pub(all) enum HostToWorkerMsg {
  ChunkReq(ChunkRequest)
  Shutdown(UInt64)
}

///|
/// Direction-indexed decoded Worker -> Host message (`E2`).
#derive(Eq, Debug)
pub(all) enum WorkerToHostMsg {
  Ready(ReadyHandshake)
  ChunkResp(ChunkResponse)
  Error(WorkerErrorFrame)
}
