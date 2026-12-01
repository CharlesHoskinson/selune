///|
/// Non-native (`wasm`, `wasm-gc`, `js`) fallback for file-backed `DurableJournalStore`.

///|
pub fn native_durable_file_wal_available() -> Bool {
  false
}

///|
fn wal_io_read_file(_path : String) -> Bytes? raise SessionError {
  raise JournalPersistFailed(
    "POSIX file-backed DurableJournalStore requires native target",
  )
}

///|
fn wal_io_atomic_write(
  _path : String,
  _data : Bytes,
) -> Unit raise SessionError {
  raise JournalPersistFailed(
    "POSIX file-backed DurableJournalStore requires native target",
  )
}
