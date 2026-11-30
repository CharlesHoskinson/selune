///|
/// Native C-FFI bindings for Linux AF_UNIX + SO_PEERCRED, OS clocks/entropy,
/// atomic durable witness files, and SQLite3 WAL/FULL control store.

///|
extern "c" fn ffi_svc_getuid() -> Int64 = "ds_svc_getuid"

///|
extern "c" fn ffi_svc_getgid() -> Int64 = "ds_svc_getgid"

///|
extern "c" fn ffi_svc_getpid() -> Int64 = "ds_svc_getpid"

///|
extern "c" fn ffi_svc_monotonic_ms() -> Int64 = "ds_svc_monotonic_ms"

///|
extern "c" fn ffi_svc_realtime_ms() -> Int64 = "ds_svc_realtime_ms"

///|
#borrow(out_buf)
extern "c" fn ffi_svc_getrandom(out_buf : FixedArray[Byte], len : Int) -> Int = "ds_svc_getrandom"

///|
#borrow(out_buf)
extern "c" fn ffi_svc_boot_id(out_buf : FixedArray[Byte], cap : Int) -> Int = "ds_svc_boot_id"

///|
#borrow(path_buf)
extern "c" fn ffi_svc_unix_listen(path_buf : Bytes, path_len : Int) -> Int = "ds_svc_unix_listen"

///|
extern "c" fn ffi_svc_unix_accept(listen_fd : Int, timeout_ms : Int) -> Int = "ds_svc_unix_accept"

///|
#borrow(path_buf)
extern "c" fn ffi_svc_unix_connect(path_buf : Bytes, path_len : Int) -> Int = "ds_svc_unix_connect"

///|
#borrow(out_pair)
extern "c" fn ffi_svc_unix_socketpair(out_pair : FixedArray[Int]) -> Int = "ds_svc_unix_socketpair"

///|
#borrow(out_triple)
extern "c" fn ffi_svc_peercred(fd : Int, out_triple : FixedArray[Int64]) -> Int = "ds_svc_peercred"

///|
#borrow(buf)
extern "c" fn ffi_svc_fd_write_all(fd : Int, buf : Bytes, len : Int) -> Int = "ds_svc_fd_write_all"

///|
#borrow(buf)
extern "c" fn ffi_svc_fd_read_exact(
  fd : Int,
  buf : FixedArray[Byte],
  len : Int,
  timeout_ms : Int,
) -> Int = "ds_svc_fd_read_exact"

///|
extern "c" fn ffi_svc_fd_close(fd : Int) -> Int = "ds_svc_fd_close"

///|
#borrow(path_buf)
extern "c" fn ffi_svc_unlink(path_buf : Bytes, path_len : Int) -> Int = "ds_svc_unlink"

///|
#borrow(path_buf)
extern "c" fn ffi_svc_mkdir_p(path_buf : Bytes, path_len : Int, mode : Int) -> Int = "ds_svc_mkdir_p"

///|
#borrow(path_buf, data_buf)
extern "c" fn ffi_svc_atomic_write_file(
  path_buf : Bytes,
  path_len : Int,
  data_buf : Bytes,
  data_len : Int,
  mode : Int,
) -> Int = "ds_svc_atomic_write_file"

///|
#borrow(path_buf, out_buf)
extern "c" fn ffi_svc_read_file(
  path_buf : Bytes,
  path_len : Int,
  out_buf : FixedArray[Byte],
  cap : Int,
) -> Int = "ds_svc_read_file"

///|
#borrow(path_buf)
extern "c" fn ffi_svc_file_exists(path_buf : Bytes, path_len : Int) -> Int = "ds_svc_file_exists"

///|
#borrow(path_buf)
extern "c" fn ffi_svc_remove_sqlite_files(path_buf : Bytes, path_len : Int) -> Int = "ds_svc_remove_sqlite_files"

///|
#borrow(path_buf)
extern "c" fn ffi_svc_db_open(path_buf : Bytes, path_len : Int) -> Int64 = "ds_svc_db_open"

///|
extern "c" fn ffi_svc_db_close(db : Int64) -> Int = "ds_svc_db_close"

///|
#borrow(sql_buf)
extern "c" fn ffi_svc_db_exec(db : Int64, sql_buf : Bytes, sql_len : Int) -> Int = "ds_svc_db_exec"

///|
#borrow(sql_buf)
extern "c" fn ffi_svc_db_prepare(db : Int64, sql_buf : Bytes, sql_len : Int) -> Int64 = "ds_svc_db_prepare"

///|
#borrow(val_buf)
extern "c" fn ffi_svc_db_bind_text(
  stmt : Int64,
  idx : Int,
  val_buf : Bytes,
  val_len : Int,
) -> Int = "ds_svc_db_bind_text"

///|
#borrow(val_buf)
extern "c" fn ffi_svc_db_bind_blob(
  stmt : Int64,
  idx : Int,
  val_buf : Bytes,
  val_len : Int,
) -> Int = "ds_svc_db_bind_blob"

///|
extern "c" fn ffi_svc_db_bind_int64(stmt : Int64, idx : Int, val : Int64) -> Int = "ds_svc_db_bind_int64"

///|
extern "c" fn ffi_svc_db_step(stmt : Int64) -> Int = "ds_svc_db_step"

///|
extern "c" fn ffi_svc_db_col_int64(stmt : Int64, col : Int) -> Int64 = "ds_svc_db_col_int64"

///|
extern "c" fn ffi_svc_db_col_bytes_len(stmt : Int64, col : Int) -> Int = "ds_svc_db_col_bytes_len"

///|
#borrow(out_buf)
extern "c" fn ffi_svc_db_col_bytes(
  stmt : Int64,
  col : Int,
  out_buf : FixedArray[Byte],
  cap : Int,
) -> Int = "ds_svc_db_col_bytes"

///|
extern "c" fn ffi_svc_db_finalize(stmt : Int64) -> Int = "ds_svc_db_finalize"

///|
extern "c" fn ffi_svc_db_changes(db : Int64) -> Int = "ds_svc_db_changes"

///|
/// Kernel-authenticated Linux `SO_PEERCRED` peer credentials.
#derive(Eq, Debug)
pub(all) struct PeerCredentials {
  pid : Int64
  uid : Int64
  gid : Int64
}

///|
pub fn str_to_utf8(s : String) -> Bytes {
  @utf8.encode(s[:])
}

///|
pub fn utf8_to_str(bs : Bytes) -> Result[String, String] {
  let decoded = @utf8.decode(bs[:]) catch {
    _ => return Err("invalid UTF-8 bytes")
  }
  Ok(decoded)
}

///|
pub fn os_current_peer() -> PeerCredentials {
  { pid: ffi_svc_getpid(), uid: ffi_svc_getuid(), gid: ffi_svc_getgid() }
}

///|
pub fn os_monotonic_ms() -> Int64 {
  ffi_svc_monotonic_ms()
}

///|
pub fn os_realtime_ms() -> Int64 {
  ffi_svc_realtime_ms()
}

///|
pub fn os_random_bytes(len : Int) -> Result[Bytes, String] {
  if len <= 0 {
    return Err("random length must be positive")
  }
  let buf : FixedArray[Byte] = FixedArray::make(len, b'\x00')
  let rc = ffi_svc_getrandom(buf, len)
  if rc != len {
    return Err("getrandom failed")
  }
  Ok(Bytes::makei(len, fn(i) { buf[i] }))
}

///|
pub fn os_boot_id() -> String {
  let buf : FixedArray[Byte] = FixedArray::make(128, b'\x00')
  let n = ffi_svc_boot_id(buf, 128)
  if n <= 0 {
    return "unknown-boot-id"
  }
  let bs = Bytes::makei(n, fn(i) { buf[i] })
  match utf8_to_str(bs) {
    Ok(s) => s
    Err(_) => "unknown-boot-id"
  }
}

///|
pub fn unix_listen(path : String) -> Result[Int, String] {
  let pb = str_to_utf8(path)
  let fd = ffi_svc_unix_listen(pb, pb.length())
  if fd < 0 {
    Err("unix_listen failed: errno=" + (-fd).to_string())
  } else {
    Ok(fd)
  }
}

///|
pub fn unix_accept(listen_fd : Int, timeout_ms : Int) -> Result[Int, String] {
  let fd = ffi_svc_unix_accept(listen_fd, timeout_ms)
  if fd < 0 {
    Err("unix_accept failed: errno=" + (-fd).to_string())
  } else {
    Ok(fd)
  }
}

///|
pub fn unix_connect(path : String) -> Result[Int, String] {
  let pb = str_to_utf8(path)
  let fd = ffi_svc_unix_connect(pb, pb.length())
  if fd < 0 {
    Err("unix_connect failed: errno=" + (-fd).to_string())
  } else {
    Ok(fd)
  }
}

///|
pub fn unix_socketpair() -> Result[(Int, Int), String] {
  let pair : FixedArray[Int] = [-1, -1]
  let rc = ffi_svc_unix_socketpair(pair)
  if rc < 0 {
    Err("unix_socketpair failed: errno=" + (-rc).to_string())
  } else {
    Ok((pair[0], pair[1]))
  }
}

///|
pub fn unix_peercred(fd : Int) -> Result[PeerCredentials, String] {
  let triple : FixedArray[Int64] = [0L, 0L, 0L]
  let rc = ffi_svc_peercred(fd, triple)
  if rc < 0 {
    Err("SO_PEERCRED failed: errno=" + (-rc).to_string())
  } else {
    Ok({ pid: triple[0], uid: triple[1], gid: triple[2] })
  }
}

///|
pub fn unix_write_all(fd : Int, data : Bytes) -> Result[Unit, String] {
  let rc = ffi_svc_fd_write_all(fd, data, data.length())
  if rc != data.length() {
    Err("fd write failed: rc=" + rc.to_string())
  } else {
    Ok(())
  }
}

///|
pub fn unix_read_exact(
  fd : Int,
  len : Int,
  timeout_ms : Int,
) -> Result[Bytes, String] {
  if len < 0 {
    return Err("negative read length")
  }
  if len == 0 {
    return Ok(Bytes::make(0, b'\x00'))
  }
  let buf : FixedArray[Byte] = FixedArray::make(len, b'\x00')
  let rc = ffi_svc_fd_read_exact(fd, buf, len, timeout_ms)
  if rc != len {
    Err("fd read failed: rc=" + rc.to_string())
  } else {
    Ok(Bytes::makei(len, fn(i) { buf[i] }))
  }
}

///|
pub fn unix_close(fd : Int) -> Unit {
  let _ = ffi_svc_fd_close(fd)
}

///|
pub fn fs_unlink(path : String) -> Unit {
  let pb = str_to_utf8(path)
  let _ = ffi_svc_unlink(pb, pb.length())
}

///|
pub fn fs_mkdir_p(path : String, mode : Int) -> Result[Unit, String] {
  let pb = str_to_utf8(path)
  let rc = ffi_svc_mkdir_p(pb, pb.length(), mode)
  if rc < 0 {
    Err("mkdir_p failed: errno=" + (-rc).to_string())
  } else {
    Ok(())
  }
}

///|
pub fn fs_atomic_write(
  path : String,
  data : Bytes,
  mode : Int,
) -> Result[Unit, String] {
  let pb = str_to_utf8(path)
  let rc = ffi_svc_atomic_write_file(pb, pb.length(), data, data.length(), mode)
  if rc < 0 {
    Err("atomic_write failed: errno=" + (-rc).to_string())
  } else {
    Ok(())
  }
}

///|
pub fn fs_read_file(path : String, max_bytes : Int) -> Result[Bytes, String] {
  let pb = str_to_utf8(path)
  let buf : FixedArray[Byte] = FixedArray::make(max_bytes, b'\x00')
  let n = ffi_svc_read_file(pb, pb.length(), buf, max_bytes)
  if n < 0 {
    Err("read_file failed: errno=" + (-n).to_string())
  } else {
    Ok(Bytes::makei(n, fn(i) { buf[i] }))
  }
}

///|
pub fn fs_exists(path : String) -> Bool {
  let pb = str_to_utf8(path)
  ffi_svc_file_exists(pb, pb.length()) == 1
}

///|
pub fn fs_remove_sqlite_files(path : String) -> Unit {
  let pb = str_to_utf8(path)
  let _ = ffi_svc_remove_sqlite_files(pb, pb.length())
}

///|
/// Minimal typed SQLite3 WAL/FULL connection wrapper for control state durability.
pub(all) struct ControlDb {
  handle : Int64
  path : String
}

///|
pub fn ControlDb::open(path : String) -> Result[ControlDb, String] {
  let pb = str_to_utf8(path)
  let h = ffi_svc_db_open(pb, pb.length())
  if h <= 0L {
    Err("failed to open sqlite WAL db: " + path)
  } else {
    Ok({ handle: h, path })
  }
}

///|
pub fn ControlDb::close(self : ControlDb) -> Unit {
  let _ = ffi_svc_db_close(self.handle)
}

///|
pub fn ControlDb::exec(self : ControlDb, sql : String) -> Result[Unit, String] {
  let sb = str_to_utf8(sql)
  let rc = ffi_svc_db_exec(self.handle, sb, sb.length())
  if rc < 0 {
    Err("sqlite exec failed: rc=" + (-rc).to_string())
  } else {
    Ok(())
  }
}

///|
pub fn ControlDb::prepare(
  self : ControlDb,
  sql : String,
) -> Result[Int64, String] {
  let sb = str_to_utf8(sql)
  let st = ffi_svc_db_prepare(self.handle, sb, sb.length())
  if st <= 0L {
    Err("sqlite prepare failed")
  } else {
    Ok(st)
  }
}

///|
pub fn ControlDb::changes(self : ControlDb) -> Int {
  ffi_svc_db_changes(self.handle)
}

///|
pub fn db_bind_text(stmt : Int64, idx : Int, val : String) -> Result[Unit, String] {
  let vb = str_to_utf8(val)
  let rc = ffi_svc_db_bind_text(stmt, idx, vb, vb.length())
  if rc < 0 {
    Err("sqlite bind_text failed")
  } else {
    Ok(())
  }
}

///|
pub fn db_bind_blob(stmt : Int64, idx : Int, val : Bytes) -> Result[Unit, String] {
  let rc = ffi_svc_db_bind_blob(stmt, idx, val, val.length())
  if rc < 0 {
    Err("sqlite bind_blob failed")
  } else {
    Ok(())
  }
}

///|
pub fn db_bind_int64(stmt : Int64, idx : Int, val : Int64) -> Result[Unit, String] {
  let rc = ffi_svc_db_bind_int64(stmt, idx, val)
  if rc < 0 {
    Err("sqlite bind_int64 failed")
  } else {
    Ok(())
  }
}

///|
pub fn db_step(stmt : Int64) -> Int {
  ffi_svc_db_step(stmt)
}

///|
pub fn db_col_int64(stmt : Int64, col : Int) -> Int64 {
  ffi_svc_db_col_int64(stmt, col)
}

///|
pub fn db_col_bytes(stmt : Int64, col : Int) -> Bytes {
  let n = ffi_svc_db_col_bytes_len(stmt, col)
  if n <= 0 {
    return Bytes::make(0, b'\x00')
  }
  let buf : FixedArray[Byte] = FixedArray::make(n, b'\x00')
  let got = ffi_svc_db_col_bytes(stmt, col, buf, n)
  if got <= 0 {
    return Bytes::make(0, b'\x00')
  }
  Bytes::makei(got, fn(i) { buf[i] })
}

///|
pub fn db_col_text(stmt : Int64, col : Int) -> String {
  match utf8_to_str(db_col_bytes(stmt, col)) {
    Ok(s) => s
    Err(_) => ""
  }
}

///|
pub fn db_finalize(stmt : Int64) -> Unit {
  let _ = ffi_svc_db_finalize(stmt)
}
