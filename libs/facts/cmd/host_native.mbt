///| Native C-FFI bindings to `facts_stub.c` (SQLite3 + POSIX atomic I/O + subprocesses).

///|
#borrow(path_buf)
extern "c" fn ffi_sql_open(path_buf : Bytes, path_len : Int) -> Int = "facts_sql_open"

///|
extern "c" fn ffi_sql_close(db_id : Int) -> Int = "facts_sql_close"

///|
#borrow(sql_buf)
extern "c" fn ffi_sql_exec(db_id : Int, sql_buf : Bytes, sql_len : Int) -> Int = "facts_sql_exec"

///|
#borrow(out_buf)
extern "c" fn ffi_sql_errmsg(db_id : Int, out_buf : FixedArray[Byte], out_cap : Int) -> Int = "facts_sql_errmsg"

///|
extern "c" fn ffi_sql_changes(db_id : Int) -> Int = "facts_sql_changes"

///|
#borrow(sql_buf)
extern "c" fn ffi_sql_prepare(db_id : Int, sql_buf : Bytes, sql_len : Int) -> Int = "facts_sql_prepare"

///|
#borrow(val_buf)
extern "c" fn ffi_sql_bind_text(stmt_id : Int, idx : Int, val_buf : Bytes, val_len : Int) -> Int = "facts_sql_bind_text"

///|
extern "c" fn ffi_sql_bind_int64(stmt_id : Int, idx : Int, val : Int64) -> Int = "facts_sql_bind_int64"

///|
extern "c" fn ffi_sql_bind_null(stmt_id : Int, idx : Int) -> Int = "facts_sql_bind_null"

///|
extern "c" fn ffi_sql_step(stmt_id : Int) -> Int = "facts_sql_step"

///|
extern "c" fn ffi_sql_col_type(stmt_id : Int, col : Int) -> Int = "facts_sql_col_type"

///|
extern "c" fn ffi_sql_col_bytes(stmt_id : Int, col : Int) -> Int = "facts_sql_col_bytes"

///|
#borrow(out_buf)
extern "c" fn ffi_sql_col_text(stmt_id : Int, col : Int, out_buf : FixedArray[Byte], out_cap : Int) -> Int = "facts_sql_col_text"

///|
extern "c" fn ffi_sql_col_int64(stmt_id : Int, col : Int) -> Int64 = "facts_sql_col_int64"

///|
extern "c" fn ffi_sql_finalize(stmt_id : Int) -> Int = "facts_sql_finalize"

///|
#borrow(dest_buf, data_buf)
extern "c" fn ffi_atomic_write(dest_buf : Bytes, dest_len : Int, data_buf : Bytes, data_len : Int) -> Int = "facts_atomic_write"

///|
#borrow(path_buf)
extern "c" fn ffi_file_size(path_buf : Bytes, path_len : Int) -> Int = "facts_file_size"

///|
#borrow(path_buf, out_buf)
extern "c" fn ffi_read_file(path_buf : Bytes, path_len : Int, out_buf : FixedArray[Byte], out_cap : Int) -> Int = "facts_read_file"

///|
#borrow(path_buf)
extern "c" fn ffi_is_dir(path_buf : Bytes, path_len : Int) -> Int = "facts_is_dir"

///|
#borrow(path_buf)
extern "c" fn ffi_is_file(path_buf : Bytes, path_len : Int) -> Int = "facts_is_file"

///|
#borrow(path_buf)
extern "c" fn ffi_mkdir_p(path_buf : Bytes, path_len : Int) -> Int = "facts_mkdir_p"

///|
#borrow(path_buf)
extern "c" fn ffi_unlink(path_buf : Bytes, path_len : Int) -> Int = "facts_unlink"

///|
#borrow(path_buf)
extern "c" fn ffi_rm_rf(path_buf : Bytes, path_len : Int) -> Int = "facts_rm_rf"

///|
#borrow(prefix_buf, out_buf)
extern "c" fn ffi_mkdtemp(prefix_buf : Bytes, prefix_len : Int, out_buf : FixedArray[Byte], out_cap : Int) -> Int = "facts_mkdtemp"

///|
#borrow(path_buf, out_buf)
extern "c" fn ffi_list_dir(path_buf : Bytes, path_len : Int, out_buf : FixedArray[Byte], out_cap : Int) -> Int = "facts_list_dir"

///|
#borrow(path_buf, out_buf)
extern "c" fn ffi_realpath(path_buf : Bytes, path_len : Int, out_buf : FixedArray[Byte], out_cap : Int) -> Int = "facts_realpath"

///|
#borrow(out_buf)
extern "c" fn ffi_get_self_exe(out_buf : FixedArray[Byte], out_cap : Int) -> Int = "facts_get_self_exe"

///|
extern "c" fn ffi_time_unix_s() -> Int64 = "facts_time_unix_s"

///|
extern "c" fn ffi_sleep_ms(ms : Int) -> Unit = "facts_sleep_ms"

///|
#borrow(argv_buf, cwd_buf, env_buf, out_buf, err_buf)
extern "c" fn ffi_proc_spawn(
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
) -> Int = "facts_proc_spawn"

///|
extern "c" fn ffi_proc_wait(pid : Int) -> Int = "facts_proc_wait"

///|
extern "c" fn ffi_exit(code : Int) -> Unit = "facts_exit"

///|
fn decode_buf(buf : FixedArray[Byte], n : Int) -> String {
  if n <= 0 {
    return ""
  }
  @utf8.decode_lossy(Bytes::makei(n, fn(i) { buf[i] }))
}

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
fn host_is_native() -> Bool {
  true
}

///|
fn sql_open(path : String) -> Int {
  let b = @utf8.encode(path)
  ffi_sql_open(b, b.length())
}

///|
fn sql_close(db : Int) -> Int {
  ffi_sql_close(db)
}

///|
fn sql_exec(db : Int, sql : String) -> Int {
  let b = @utf8.encode(sql)
  ffi_sql_exec(db, b, b.length())
}

///|
fn sql_errmsg(db : Int) -> String {
  let buf = FixedArray::make(1024, b'\x00')
  let n = ffi_sql_errmsg(db, buf, 1024)
  decode_buf(buf, n)
}

///|
fn sql_changes(db : Int) -> Int {
  ffi_sql_changes(db)
}

///|
fn sql_prepare(db : Int, sql : String) -> Int {
  let b = @utf8.encode(sql)
  ffi_sql_prepare(db, b, b.length())
}

///|
fn sql_bind_text(stmt : Int, idx : Int, val : String) -> Int {
  let b = @utf8.encode(val)
  ffi_sql_bind_text(stmt, idx, b, b.length())
}

///|
fn sql_bind_opt_text(stmt : Int, idx : Int, val : String?) -> Int {
  match val {
    Some(s) => sql_bind_text(stmt, idx, s)
    None => ffi_sql_bind_null(stmt, idx)
  }
}

///|
fn sql_bind_int64(stmt : Int, idx : Int, val : Int64) -> Int {
  ffi_sql_bind_int64(stmt, idx, val)
}

///|
fn sql_bind_opt_int64(stmt : Int, idx : Int, val : Int64?) -> Int {
  match val {
    Some(v) => ffi_sql_bind_int64(stmt, idx, v)
    None => ffi_sql_bind_null(stmt, idx)
  }
}

///|
fn sql_step(stmt : Int) -> Int {
  ffi_sql_step(stmt)
}

///|
fn sql_col_text_opt(stmt : Int, col : Int) -> String? {
  if ffi_sql_col_type(stmt, col) == 5 {
    return None
  }
  let sz = ffi_sql_col_bytes(stmt, col)
  if sz < 0 {
    return None
  }
  if sz == 0 {
    return Some("")
  }
  let buf = FixedArray::make(sz, b'\x00')
  let n = ffi_sql_col_text(stmt, col, buf, sz)
  if n < 0 {
    None
  } else {
    Some(decode_buf(buf, n))
  }
}

///|
fn sql_col_text(stmt : Int, col : Int) -> String {
  sql_col_text_opt(stmt, col).unwrap_or("")
}

///|
fn sql_col_int64(stmt : Int, col : Int) -> Int64 {
  ffi_sql_col_int64(stmt, col)
}

///|
fn sql_col_int64_opt(stmt : Int, col : Int) -> Int64? {
  if ffi_sql_col_type(stmt, col) == 5 {
    None
  } else {
    Some(ffi_sql_col_int64(stmt, col))
  }
}

///|
fn sql_finalize(stmt : Int) -> Unit {
  ignore(ffi_sql_finalize(stmt))
}

///|
fn host_atomic_write_string(dest : String, content : String) -> Bool {
  let db = @utf8.encode(dest)
  let cb = @utf8.encode(content)
  ffi_atomic_write(db, db.length(), cb, cb.length()) == 0
}

///|
fn host_read_file_string(path : String) -> String? {
  let pb = @utf8.encode(path)
  let sz = ffi_file_size(pb, pb.length())
  if sz < 0 {
    return None
  }
  if sz == 0 {
    return Some("")
  }
  let buf = FixedArray::make(sz, b'\x00')
  let n = ffi_read_file(pb, pb.length(), buf, sz)
  if n < 0 {
    None
  } else {
    Some(decode_buf(buf, n))
  }
}

///|
fn host_is_dir(path : String) -> Bool {
  let pb = @utf8.encode(path)
  ffi_is_dir(pb, pb.length()) == 1
}

///|
fn host_is_file(path : String) -> Bool {
  let pb = @utf8.encode(path)
  ffi_is_file(pb, pb.length()) == 1
}

///|
fn host_mkdir_p(path : String) -> Bool {
  let pb = @utf8.encode(path)
  ffi_mkdir_p(pb, pb.length()) == 0
}

///|
fn host_unlink(path : String) -> Unit {
  let pb = @utf8.encode(path)
  ignore(ffi_unlink(pb, pb.length()))
}

///|
fn host_rm_rf(path : String) -> Unit {
  if path.length() > 1 {
    let pb = @utf8.encode(path)
    ignore(ffi_rm_rf(pb, pb.length()))
  }
}

///|
fn host_mkdtemp(prefix : String) -> String? {
  let pb = @utf8.encode(prefix)
  let out = FixedArray::make(4096, b'\x00')
  let n = ffi_mkdtemp(pb, pb.length(), out, 4096)
  if n <= 0 { None } else { Some(decode_buf(out, n)) }
}

///|
fn host_list_dir(path : String) -> Array[String] {
  let pb = @utf8.encode(path)
  let cap = 65536
  let out = FixedArray::make(cap, b'\x00')
  let n = ffi_list_dir(pb, pb.length(), out, cap)
  let items : Array[String] = []
  if n <= 0 {
    return items
  }
  let mut start = 0
  for i = 0; i < n; i = i + 1 {
    if out[i] == b'\x00' {
      let len = i - start
      if len > 0 {
        let seg = Bytes::makei(len, fn(k) { out[start + k] })
        items.push(@utf8.decode_lossy(seg))
      }
      start = i + 1
    }
  }
  items.sort_by(@facts.lex_compare)
  items
}

///|
fn host_realpath(path : String) -> String {
  let pb = @utf8.encode(path)
  let out = FixedArray::make(4096, b'\x00')
  let n = ffi_realpath(pb, pb.length(), out, 4096)
  if n <= 0 { path } else { decode_buf(out, n) }
}

///|
fn host_get_self_exe() -> String {
  let out = FixedArray::make(4096, b'\x00')
  let n = ffi_get_self_exe(out, 4096)
  if n <= 0 { "" } else { decode_buf(out, n) }
}

///|
fn host_time_unix_s() -> Int64 {
  ffi_time_unix_s()
}

///|
fn host_sleep_ms(ms : Int) -> Unit {
  ffi_sleep_ms(ms)
}

///|
fn host_proc_spawn(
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
  ffi_proc_spawn(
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
fn host_proc_wait(pid : Int) -> Int {
  ffi_proc_wait(pid)
}

///|
fn host_run_cmd(
  argv : Array[String],
  cwd : String,
  extra_env : Array[(String, String)],
  stdout_path : String,
  stderr_path : String,
) -> Int {
  let pid = host_proc_spawn(argv, cwd, extra_env, stdout_path, stderr_path)
  if pid <= 0 {
    return -1
  }
  host_proc_wait(pid)
}

///|
fn host_exit(code : Int) -> Unit {
  ffi_exit(code)
}
