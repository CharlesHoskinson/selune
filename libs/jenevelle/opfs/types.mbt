///|
/// Pure-MoonBit OPFS 32x32 region-file storage types (`SWB3-033`..`SWB3-047`).
/// Byte-identical `.mbti` across `native`, `js`, and `wasm-gc`.

///|
pub const REGION_SIZE : Int = 32

///|
pub const CHUNKS_PER_REGION : Int = 1024

///|
pub const REGION_MAGIC : UInt = 0x53435233U // "SCR3"

///|
pub const REGION_FORMAT_VERSION : UInt = 1U

///|
pub const CHUNK_ENTRY_MAGIC : UInt = 0x53434333U // "SCC3"

///|
pub const SC3C_MAGIC : UInt = 0x53433343U // "SC3C"

///|
pub const REGION_HEADER_BYTES : Int = 16

///|
pub const SLOT_ENTRY_BYTES : Int = 24

///|
pub const CHUNK_HEADER_BYTES : Int = 24

///|
pub const DATA_START_OFFSET : Int = 24592 // 16 + 1024 * 24

///|
pub const CANONICAL_CHUNK_BYTES : Int = 24588

///|
pub const FLAG_NORMAL : UInt = 0U

///|
pub const FLAG_QUARANTINED : UInt = 1U

///|
pub const DEFAULT_WAITER_DEADLINE_MS : Int64 = 15000L

///|
pub const DEFAULT_PRE_COMMIT_DEADLINE_MS : Int64 = 15000L

///|
pub const DEFAULT_MAX_WAITERS : Int = 64

///|
#derive(Eq, @debug.Debug)
pub(all) struct ChunkCoord {
  cx : Int
  cz : Int
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct RegionCoord {
  rx : Int
  rz : Int
}

///|
#derive(Eq, @debug.Debug)
pub(all) enum StorageAuthority {
  OpfsAuthority
  IndexedDbAuthority
  UnsavedAuthority
}

///|
#derive(Eq, @debug.Debug)
pub(all) enum LockPhase {
  WaiterQueued
  PreCommit
  Committing
  Released
}

///|
#derive(Eq, @debug.Debug)
pub(all) enum OpfsError {
  LockTimeout(String)
  WaiterTimeout(String)
  PreCommitAborted(String)
  ReadbackMismatch(String)
  CorruptRegion(String)
  AuthorityUnavailable(String)
  IoFailure(String)
  UnsupportedTarget(String)
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct ChunkRecord {
  cx : Int
  cz : Int
  revision : UInt64
  payload : Bytes
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct QuarantinedSlot {
  slot : Int
  cx : Int
  cz : Int
  revision : UInt64
  raw_bytes : Bytes
  reason : String
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct DecodedRegion {
  rx : Int
  rz : Int
  chunks : Array[ChunkRecord]
  quarantined : Array[QuarantinedSlot]
}

///|
#derive(Eq, @debug.Debug)
pub(all) enum ChunkReadOutcome {
  Found(ChunkRecord)
  Missing
  Quarantined(QuarantinedSlot)
}

///|
#derive(Eq, @debug.Debug)
pub(all) enum ChunkWriteOutcome {
  Durable(revision~ : UInt64, unchanged~ : Bool)
  RejectedStale(durable_revision~ : UInt64)
  RejectedConflict(durable_revision~ : UInt64)
  Failed(OpfsError)
}
