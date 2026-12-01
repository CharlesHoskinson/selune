///|
/// Native POSIX atomic fsynced file I/O backend for `DurableJournalStore::open_file`.

///|
#borrow(path_buf)
extern "c" fn ffi_csess_wal_file_size(
  path_buf : Bytes,
  path_len : Int32,
) -> Int32 = "csess_wal_file_size"

///|
#borrow(path_buf, out_buf)
extern "c" fn ffi_csess_wal_read_file(
  path_buf : Bytes,
  path_len : Int32,
  out_buf : FixedArray[Byte],
  out_cap : Int32,
) -> Int32 = "csess_wal_read_file"

///|
#borrow(path_buf, data_buf)
extern "c" fn ffi_csess_wal_atomic_write(
  path_buf : Bytes,
  path_len : Int32,
  data_buf : Bytes,
  data_len : Int32,
) -> Int32 = "csess_wal_atomic_write"

///|
pub fn native_durable_file_wal_available() -> Bool {
  true
}

///|
fn wal_io_read_file(path : String) -> Bytes? raise SessionError {
  let path_bytes = Bytes::from_array(utf8_bytes(path))
  let sz = ffi_csess_wal_file_size(path_bytes, path_bytes.length())
  if sz == -2 {
    return None
  }
  if sz < 0 {
    raise JournalPersistFailed("failed to stat durable journal file: " + path)
  }
  if sz == 0 {
    raise CorruptedJournal("durable journal file is empty/truncated: " + path)
  }
  let buf = FixedArray::make(sz, b'\x00')
  let n = ffi_csess_wal_read_file(path_bytes, path_bytes.length(), buf, sz)
  if n != sz {
    raise JournalPersistFailed("failed to read durable journal file: " + path)
  }
  Some(Bytes::from_array(buf))
}

///|
fn wal_io_atomic_write(path : String, data : Bytes) -> Unit raise SessionError {
  let path_bytes = Bytes::from_array(utf8_bytes(path))
  let rc = ffi_csess_wal_atomic_write(
    path_bytes,
    path_bytes.length(),
    data,
    data.length(),
  )
  if rc != 0 {
    raise JournalPersistFailed(
      "atomic fsynced write failed for durable journal file: " + path,
    )
  }
}
