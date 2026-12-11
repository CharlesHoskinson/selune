///|
/// Callback-only asynchronous OPFS storage port (`SWB3-033`..`SWB3-045`).
/// Zero public `Promise` types; every async operation returns `@web.AbortHandle`.

///|
pub(open) trait OpfsPort {
  open_world(Self, String, (Result[StorageAuthority, OpfsError]) -> Unit) -> @web.AbortHandle
  read_chunk(
    Self,
    String,
    Int,
    Int,
    (Result[ChunkReadOutcome, OpfsError]) -> Unit,
  ) -> @web.AbortHandle
  write_chunk(
    Self,
    String,
    Int,
    Int,
    UInt64,
    Bytes,
    (ChunkWriteOutcome) -> Unit,
  ) -> @web.AbortHandle
  load_region(
    Self,
    String,
    Int,
    Int,
    (Result[DecodedRegion, OpfsError]) -> Unit,
  ) -> @web.AbortHandle
  quarantined(Self, String) -> Array[QuarantinedSlot]
  close(Self) -> Unit
}
