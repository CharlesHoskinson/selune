// Non-native (wasm / wasm-gc / js) stub for FileJournalSink and OS CSPRNG
// preserving 4-target portability (`SCR-008`, `RB-17`). Rejects native POSIX
// filesystem operations and unseeded OS CSPRNG requests fail-closed.

///|
/// Non-native targets have no ambient OS CSPRNG; fail closed so callers MUST supply
/// an explicit 32-byte non-zero `auth_seed` (`RB-17`).
fn platform_csprng_32() -> Bytes raise CustodyError {
  raise CustodyRejected(
    code=@crypto_types.ForbiddenCapability,
    key_id="",
    request_id="",
    reason="missing_journal_auth_seed",
  )
}

///|
fn platform_entropy_32(counter : UInt64) -> Bytes {
  let buf = concat_chunks([
    @utf8.encode("selune:custody:portable-lineage:v1:"),
    encode_i64_be(counter.reinterpret_as_int64()),
  ])
  sha256_digest32(buf).to_bytes()
}

///|
#warnings("-struct_never_constructed")
pub struct FileJournalSink {
  priv dir_path : String
}

///|
pub fn FileJournalSink::is_native_supported() -> Bool {
  false
}

///|
pub fn FileJournalSink::open(
  dir_path : String,
) -> FileJournalSink raise CustodyError {
  let _ = dir_path
  raise CustodyRejected(
    code=@crypto_types.ForbiddenCapability,
    key_id="",
    request_id="",
    reason="native_filesystem_unavailable",
  )
}

///|
pub fn FileJournalSink::open_with_anchor_path(
  dir_path : String,
  anchor_file_path : String,
) -> FileJournalSink raise CustodyError {
  let _ = dir_path
  let _ = anchor_file_path
  raise CustodyRejected(
    code=@crypto_types.ForbiddenCapability,
    key_id="",
    request_id="",
    reason="native_filesystem_unavailable",
  )
}

///|
pub fn FileJournalSink::dir_path(self : FileJournalSink) -> String {
  self.dir_path
}

///|
pub fn FileJournalSink::anchor_file_path(self : FileJournalSink) -> String {
  self.dir_path + "/journal.v3.anchor"
}

///|
pub fn FileJournalSink::is_fenced(self : FileJournalSink) -> Bool {
  let _ = self.dir_path
  false
}

///|
pub fn FileJournalSink::fenced_reason(self : FileJournalSink) -> String? {
  let _ = self.dir_path
  None
}

///|
pub fn FileJournalSink::close(self : FileJournalSink) -> Unit {
  let _ = self.dir_path
}

///|
#warnings("-result_error_return")
pub fn FileJournalSink::read_external_anchor(
  self : FileJournalSink,
) -> Result[ExternalRollbackAnchor?, CustodyError] {
  let _ = self.dir_path
  Err(
    CustodyRejected(
      code=@crypto_types.ForbiddenCapability,
      key_id="",
      request_id="",
      reason="native_filesystem_unavailable",
    ),
  )
}

///|
#warnings("-result_error_return")
pub fn FileJournalSink::read_anchor(
  self : FileJournalSink,
) -> Result[DurableAnchor?, CustodyError] {
  let _ = self.dir_path
  Err(
    CustodyRejected(
      code=@crypto_types.ForbiddenCapability,
      key_id="",
      request_id="",
      reason="native_filesystem_unavailable",
    ),
  )
}

///|
pub fn FileJournalSink::high_water_sequence(self : FileJournalSink) -> UInt64 {
  let _ = self.dir_path
  0UL
}

///|
pub fn FileJournalSink::latest_snapshot(self : FileJournalSink) -> Bytes? {
  let _ = self.dir_path
  None
}

///|
#warnings("-result_error_return")
pub impl DurableJournalSink for FileJournalSink with fn persist_snapshot(
  self,
  _snapshot_bytes,
  _sequence,
) {
  let _ = self.dir_path
  Err(
    CustodyRejected(
      code=@crypto_types.ForbiddenCapability,
      key_id="",
      request_id="",
      reason="native_filesystem_unavailable",
    ),
  )
}

///|
pub impl DurableJournalSink for FileJournalSink with fn high_water_sequence(
  self,
) {
  FileJournalSink::high_water_sequence(self)
}

///|
pub impl DurableJournalSink for FileJournalSink with fn latest_snapshot(self) {
  FileJournalSink::latest_snapshot(self)
}

///|
pub fn FileJournalSink::is_persistent_storage(self : FileJournalSink) -> Bool {
  let _ = self.dir_path
  false
}

///|
#warnings("-result_error_return")
pub impl DurableJournalSink for FileJournalSink with fn read_anchor(self) {
  FileJournalSink::read_anchor(self)
}

///|
pub impl DurableJournalSink for FileJournalSink with fn is_persistent_storage(
  self,
) {
  FileJournalSink::is_persistent_storage(self)
}
