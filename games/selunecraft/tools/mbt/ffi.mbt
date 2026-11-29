///| Native POSIX C-FFI bindings to `tool_stub.c` for process execution,
/// file I/O, environment variables, and temp directory management.

///|
#borrow(argv_buf, cwd_buf, env_buf, out_buf, err_buf)
extern "c" fn ffi_proc_run(
  argv_buf : Bytes,
  argv_len : Int,
  cwd_buf : Bytes,
  cwd_len : Int,
  env_buf : Bytes,
  env_len : Int,
  out_buf : Bytes,
  out_len : Int,
  err_buf : Bytes,
  err_len : Int,
) -> Int = "sc2_proc_run"

///|
#borrow(prefix_buf, out_buf)
extern "c" fn ffi_mkdtemp(
  prefix_buf : Bytes,
  prefix_len : Int,
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "sc2_mkdtemp"

///|
#borrow(path_buf)
extern "c" fn ffi_rm_rf(path_buf : Bytes, path_len : Int) -> Int = "sc2_rm_rf"

///|
#borrow(path_buf)
extern "c" fn ffi_unlink(path_buf : Bytes, path_len : Int) -> Int = "sc2_unlink"

///|
#borrow(path_buf)
extern "c" fn ffi_mkdir_p_open_nofollow(path_buf : Bytes, path_len : Int) -> Int = "sc2_mkdir_p_open_nofollow"

///|
#borrow(name_buf, out_buf)
extern "c" fn ffi_getenv(
  name_buf : Bytes,
  name_len : Int,
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "sc2_getenv"

///|
extern "c" fn ffi_getuid() -> Int = "sc2_getuid"

///|
#borrow(exe_buf, out_buf)
extern "c" fn ffi_which(
  exe_buf : Bytes,
  exe_len : Int,
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "sc2_which"

///|
#borrow(path_buf)
extern "c" fn ffi_is_file(path_buf : Bytes, path_len : Int) -> Int = "sc2_is_file"

///|
#borrow(path_buf)
extern "c" fn ffi_file_size(path_buf : Bytes, path_len : Int) -> Int64 = "sc2_file_size"

///|
#borrow(path_buf, out_buf)
extern "c" fn ffi_read_file(
  path_buf : Bytes,
  path_len : Int,
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "sc2_read_file"

///|
#borrow(path_buf, data_buf)
extern "c" fn ffi_write_file(
  path_buf : Bytes,
  path_len : Int,
  data_buf : Bytes,
  data_len : Int,
  mode : Int,
) -> Int = "sc2_write_file"

///|
extern "c" fn ffi_sleep_ms(ms : Int) -> Int = "sc2_sleep_ms"

///|
extern "c" fn ffi_monotonic_ms() -> Int64 = "sc2_monotonic_ms"

///|
#borrow(path_buf)
extern "c" fn ffi_open_dir_nofollow(path_buf : Bytes, path_len : Int) -> Int = "sc2_open_dir_nofollow"

///|
extern "c" fn ffi_close_fd(fd : Int) -> Int = "sc2_close_fd"

///|
#borrow(name_buf)
extern "c" fn ffi_stat_at_nofollow(
  dir_fd : Int,
  name_buf : Bytes,
  name_len : Int,
) -> Int64 = "sc2_stat_at_nofollow"

///|
#borrow(name_buf, out_buf)
extern "c" fn ffi_read_at_nofollow(
  dir_fd : Int,
  name_buf : Bytes,
  name_len : Int,
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "sc2_read_at_nofollow"

///|
#borrow(name_buf, data_buf)
extern "c" fn ffi_write_at_nofollow(
  dir_fd : Int,
  name_buf : Bytes,
  name_len : Int,
  data_buf : Bytes,
  data_len : Int,
  mode : Int,
) -> Int = "sc2_write_at_nofollow"

///|
#borrow(target_buf, out_buf)
extern "c" fn ffi_mkstage_sibling(
  target_buf : Bytes,
  target_len : Int,
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "sc2_mkstage_sibling"

///|
#borrow(src_buf, stage_buf)
extern "c" fn ffi_preserve_bank_siblings(
  src_buf : Bytes,
  src_len : Int,
  stage_buf : Bytes,
  stage_len : Int,
) -> Int = "sc2_preserve_bank_siblings"

///|
#borrow(stage_buf, target_buf)
extern "c" fn ffi_atomic_swap_dir(
  stage_buf : Bytes,
  stage_len : Int,
  target_buf : Bytes,
  target_len : Int,
) -> Int = "sc2_atomic_swap_dir"

///|
fn pack_nul_strings(items : Array[String]) -> Bytes {
  let chunks : Array[Bytes] = []
  let mut total = 0
  for item in items {
    let b = @utf8.encode(item)
    chunks.push(b)
    total = total + b.length() + 1
  }
  let buf = FixedArray::make(total, b'\x00')
  let mut off = 0
  for c in chunks {
    for i = 0; i < c.length(); i = i + 1 {
      buf[off + i] = c[i]
    }
    buf[off + c.length()] = b'\x00'
    off = off + c.length() + 1
  }
  Bytes::makei(total, fn(i) { buf[i] })
}

///|
fn decode_out_buf(buf : FixedArray[Byte], n : Int) -> String {
  if n <= 0 {
    return ""
  }
  let b = Bytes::makei(n, fn(i) { buf[i] })
  @utf8.decode_lossy(b)
}

///|
fn host_run_cmd(
  argv : Array[String],
  cwd : String,
  extra_env : Array[(String, String)],
  stdout_path : String,
  stderr_path : String,
) -> Int {
  let argv_b = pack_nul_strings(argv)
  let cwd_b = @utf8.encode(cwd)
  let env_items : Array[String] = []
  for pair in extra_env {
    env_items.push(pair.0 + "=" + pair.1)
  }
  let env_b = pack_nul_strings(env_items)
  let out_b = @utf8.encode(stdout_path)
  let err_b = @utf8.encode(stderr_path)
  ffi_proc_run(
    argv_b,
    argv_b.length(),
    cwd_b,
    cwd_b.length(),
    env_b,
    env_b.length(),
    out_b,
    out_b.length(),
    err_b,
    err_b.length(),
  )
}

///|
fn host_mkdtemp(prefix : String) -> String? {
  let pb = @utf8.encode(prefix)
  let out = FixedArray::make(4096, b'\x00')
  let n = ffi_mkdtemp(pb, pb.length(), out, 4096)
  if n <= 0 {
    None
  } else {
    Some(decode_out_buf(out, n))
  }
}

///|
fn host_rm_rf(path : String) -> Unit {
  if path.length() > 1 {
    let pb = @utf8.encode(path)
    ignore(ffi_rm_rf(pb, pb.length()))
  }
}

///|
fn host_unlink(path : String) -> Bool {
  let pb = @utf8.encode(path)
  ffi_unlink(pb, pb.length()) == 0
}

///|
fn host_mkdir_p_open_nofollow(path : String) -> Int? {
  let pb = @utf8.encode(path)
  let fd = ffi_mkdir_p_open_nofollow(pb, pb.length())
  if fd < 0 {
    None
  } else {
    Some(fd)
  }
}

///|
fn host_getenv(name : String) -> String? {
  let nb = @utf8.encode(name)
  let out = FixedArray::make(8192, b'\x00')
  let n = ffi_getenv(nb, nb.length(), out, 8192)
  if n < 0 {
    None
  } else {
    Some(decode_out_buf(out, n))
  }
}

///|
fn host_getuid() -> Int {
  ffi_getuid()
}

///|
fn host_which(exe : String) -> String? {
  let eb = @utf8.encode(exe)
  let out = FixedArray::make(4096, b'\x00')
  let n = ffi_which(eb, eb.length(), out, 4096)
  if n <= 0 {
    None
  } else {
    Some(decode_out_buf(out, n))
  }
}

///|
fn host_is_file(path : String) -> Bool {
  let pb = @utf8.encode(path)
  ffi_is_file(pb, pb.length()) == 1
}

///|
fn host_file_size(path : String) -> Int64 {
  let pb = @utf8.encode(path)
  ffi_file_size(pb, pb.length())
}

///|
fn host_read_bytes(path : String) -> Bytes? {
  let sz = host_file_size(path)
  if sz < 0L || sz > 268435456L {
    return None
  }
  let len = sz.to_int()
  if len == 0 {
    return Some(Bytes::makei(0, fn(_) { b'\x00' }))
  }
  let pb = @utf8.encode(path)
  let buf = FixedArray::make(len, b'\x00')
  let n = ffi_read_file(pb, pb.length(), buf, len)
  if n < 0 {
    None
  } else {
    Some(Bytes::makei(n, fn(i) { buf[i] }))
  }
}

///|
fn host_read_string(path : String) -> String? {
  match host_read_bytes(path) {
    Some(b) => Some(@utf8.decode_lossy(b))
    None => None
  }
}

///|
fn host_write_bytes(path : String, data : Bytes, mode : Int) -> Bool {
  let pb = @utf8.encode(path)
  ffi_write_file(pb, pb.length(), data, data.length(), mode) == 0
}

///|
fn host_write_string(path : String, content : String, mode : Int) -> Bool {
  host_write_bytes(path, @utf8.encode(content), mode)
}

///|
fn host_sleep_ms(ms : Int) -> Unit {
  ignore(ffi_sleep_ms(ms))
}

///|
fn host_monotonic_ms() -> Int64 {
  ffi_monotonic_ms()
}

///|
fn host_open_dir_nofollow(path : String) -> Int? {
  let pb = @utf8.encode(path)
  let fd = ffi_open_dir_nofollow(pb, pb.length())
  if fd < 0 {
    None
  } else {
    Some(fd)
  }
}

///|
fn host_close_fd(fd : Int) -> Unit {
  ignore(ffi_close_fd(fd))
}

///|
/// Returns `>= 0L` byte size for regular file, `-2L` if symlink, `-1L` if missing/other.
fn host_stat_at_nofollow(dir_fd : Int, name : String) -> Int64 {
  let nb = @utf8.encode(name)
  ffi_stat_at_nofollow(dir_fd, nb, nb.length())
}

///|
fn host_read_at_nofollow(dir_fd : Int, name : String) -> Bytes? {
  let sz = host_stat_at_nofollow(dir_fd, name)
  if sz < 0L || sz > 268435456L {
    return None
  }
  let len = sz.to_int()
  if len == 0 {
    return Some(Bytes::makei(0, fn(_) { b'\x00' }))
  }
  let nb = @utf8.encode(name)
  let buf = FixedArray::make(len, b'\x00')
  let n = ffi_read_at_nofollow(dir_fd, nb, nb.length(), buf, len)
  if n < 0 {
    None
  } else {
    Some(Bytes::makei(n, fn(i) { buf[i] }))
  }
}

///|
fn host_write_at_nofollow(
  dir_fd : Int,
  name : String,
  data : Bytes,
  mode : Int,
) -> Bool {
  let nb = @utf8.encode(name)
  ffi_write_at_nofollow(dir_fd, nb, nb.length(), data, data.length(), mode) == 0
}

///|
fn host_mkstage_sibling(target_dir : String) -> String? {
  let tb = @utf8.encode(target_dir)
  let out = FixedArray::make(4096, b'\x00')
  let n = ffi_mkstage_sibling(tb, tb.length(), out, 4096)
  if n <= 0 {
    None
  } else {
    Some(decode_out_buf(out, n))
  }
}

///|
fn host_preserve_bank_siblings(src_dir : String, stage_dir : String) -> Bool {
  let sb = @utf8.encode(src_dir)
  let db = @utf8.encode(stage_dir)
  ffi_preserve_bank_siblings(sb, sb.length(), db, db.length()) == 0
}

///|
fn host_atomic_swap_dir(stage_dir : String, target_dir : String) -> Bool {
  let sb = @utf8.encode(stage_dir)
  let tb = @utf8.encode(target_dir)
  ffi_atomic_swap_dir(sb, sb.length(), tb, tb.length()) == 0
}

///|
fn path_join(dir : String, name : String) -> String {
  if dir == "" || dir == "." {
    name
  } else if dir.has_suffix("/") {
    dir + name
  } else {
    dir + "/" + name
  }
}
