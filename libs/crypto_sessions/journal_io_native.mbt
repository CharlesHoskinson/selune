///|
/// Native POSIX atomic fsynced file I/O, exclusive flock, and OS getrandom(2)
/// backend for `DurableJournalStore` and RFC 9591 `nonce_generate`.

///|
#borrow(out_buf)
extern "c" fn ffi_csess_wal_getrandom(
  out_buf : FixedArray[Byte],
  len : Int32,
) -> Int32 = "csess_wal_getrandom"

///|
#borrow(path_buf)
extern "c" fn ffi_csess_wal_lock_open(
  path_buf : Bytes,
  path_len : Int32,
) -> Int32 = "csess_wal_lock_open"

///|
extern "c" fn ffi_csess_wal_lock_close(lock_fd : Int32) -> Int32 = "csess_wal_lock_close"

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
fn wal_io_getrandom(len : Int32) -> Bytes raise SessionError {
  if len <= 0 || len > 4096 {
    raise InvalidConfig("getrandom length out of bounds")
  }
  let buf = FixedArray::make(len, b'\x00')
  let rc = ffi_csess_wal_getrandom(buf, len)
  if rc != 0 {
    raise JournalPersistFailed("OS getrandom(2) entropy failure")
  }
  Bytes::from_array(buf)
}

///|
/// Non-raising 32-byte OS entropy draw for in-memory `DurableJournalStore::new` /
/// `with_sink` lineage ids (mixed with monotonic counter via SHA-256).
/// File-backed `open_file` and RFC 9591 `reserve` ALWAYS use failing-closed `wal_io_getrandom`.
fn wal_io_lineage_entropy() -> Bytes {
  let buf = FixedArray::make(32, b'\x00')
  let _ = ffi_csess_wal_getrandom(buf, 32)
  Bytes::from_array(buf)
}

///|
fn wal_io_lock_open(path : String) -> Int32 raise SessionError {
  let path_bytes = Bytes::from_array(utf8_bytes(path))
  let fd = ffi_csess_wal_lock_open(path_bytes, path_bytes.length())
  if fd == -3 {
    raise JournalLockedByActiveProcess(
      "durable journal file is exclusively locked by another active handle: " +
      path,
    )
  }
  if fd < 0 {
    raise JournalPersistFailed(
      "failed to acquire exclusive flock for durable journal file: " + path,
    )
  }
  fd
}

///|
fn wal_io_lock_close(lock_fd : Int32) -> Unit raise SessionError {
  if lock_fd >= 0 {
    let rc = ffi_csess_wal_lock_close(lock_fd)
    if rc != 0 {
      raise JournalPersistFailed("failed to close durable journal lock fd")
    }
  }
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
