///| Native C-FFI bindings to `export_stub.c`.

///|
#borrow(path_buf)
extern "c" fn ffi_exp_sql_open(path_buf : Bytes, path_len : Int) -> Int = "exp_sql_open"

///|
extern "c" fn ffi_exp_sql_close(db_id : Int) -> Int = "exp_sql_close"

///|
#borrow(sql_buf)
extern "c" fn ffi_exp_sql_exec(db_id : Int, sql_buf : Bytes, sql_len : Int) -> Int = "exp_sql_exec"

///|
#borrow(sql_buf)
extern "c" fn ffi_exp_sql_prepare(db_id : Int, sql_buf : Bytes, sql_len : Int) -> Int = "exp_sql_prepare"

///|
#borrow(val_buf)
extern "c" fn ffi_exp_sql_bind_text(stmt_id : Int, idx : Int, val_buf : Bytes, val_len : Int) -> Int = "exp_sql_bind_text"

///|
extern "c" fn ffi_exp_sql_step(stmt_id : Int) -> Int = "exp_sql_step"

///|
extern "c" fn ffi_exp_sql_col_type(stmt_id : Int, col : Int) -> Int = "exp_sql_col_type"

///|
extern "c" fn ffi_exp_sql_col_bytes(stmt_id : Int, col : Int) -> Int = "exp_sql_col_bytes"

///|
#borrow(out_buf)
extern "c" fn ffi_exp_sql_col_text(stmt_id : Int, col : Int, out_buf : FixedArray[Byte], out_cap : Int) -> Int = "exp_sql_col_text"

///|
extern "c" fn ffi_exp_sql_finalize(stmt_id : Int) -> Int = "exp_sql_finalize"

///|
#borrow(dest_buf, data_buf)
extern "c" fn ffi_exp_write_bytes(dest_buf : Bytes, dest_len : Int, data_buf : Bytes, data_len : Int) -> Int = "exp_write_bytes"

///|
#borrow(path_buf)
extern "c" fn ffi_exp_file_size(path_buf : Bytes, path_len : Int) -> Int = "exp_file_size"

///|
#borrow(path_buf, out_buf)
extern "c" fn ffi_exp_read_file(path_buf : Bytes, path_len : Int, out_buf : FixedArray[Byte], out_cap : Int) -> Int = "exp_read_file"

///|
#borrow(prefix_buf, out_buf)
extern "c" fn ffi_exp_mkdtemp(prefix_buf : Bytes, prefix_len : Int, out_buf : FixedArray[Byte], out_cap : Int) -> Int = "exp_mkdtemp"

///|
#borrow(path_buf)
extern "c" fn ffi_exp_rm_rf(path_buf : Bytes, path_len : Int) -> Int = "exp_rm_rf"

///|
extern "c" fn ffi_exp_exit(code : Int) -> Unit = "exp_exit"

///|
fn decode_buf(buf : FixedArray[Byte], n : Int) -> String {
  if n <= 0 {
    return ""
  }
  @utf8.decode_lossy(Bytes::makei(n, fn(i) { buf[i] }))
}

///|
fn host_is_native() -> Bool {
  true
}

///|
fn sql_open(path : String) -> Int {
  let b = @utf8.encode(path)
  ffi_exp_sql_open(b, b.length())
}

///|
fn sql_close(db : Int) -> Unit {
  ignore(ffi_exp_sql_close(db))
}

///|
fn sql_exec(db : Int, sql : String) -> Int {
  let b = @utf8.encode(sql)
  ffi_exp_sql_exec(db, b, b.length())
}

///|
fn sql_prepare(db : Int, sql : String) -> Int {
  let b = @utf8.encode(sql)
  ffi_exp_sql_prepare(db, b, b.length())
}

///|
fn sql_bind_text(stmt : Int, idx : Int, val : String) -> Int {
  let b = @utf8.encode(val)
  ffi_exp_sql_bind_text(stmt, idx, b, b.length())
}

///|
fn sql_step(stmt : Int) -> Int {
  ffi_exp_sql_step(stmt)
}

///|
fn sql_col_text_opt(stmt : Int, col : Int) -> String? {
  if ffi_exp_sql_col_type(stmt, col) == 5 {
    return None
  }
  let sz = ffi_exp_sql_col_bytes(stmt, col)
  if sz < 0 {
    return None
  }
  if sz == 0 {
    return Some("")
  }
  let buf = FixedArray::make(sz, b'\x00')
  let n = ffi_exp_sql_col_text(stmt, col, buf, sz)
  if n < 0 { None } else { Some(decode_buf(buf, n)) }
}

///|
fn sql_col_text(stmt : Int, col : Int) -> String {
  sql_col_text_opt(stmt, col).unwrap_or("")
}

///|
fn sql_finalize(stmt : Int) -> Unit {
  ignore(ffi_exp_sql_finalize(stmt))
}

///|
fn host_write_bytes(dest : String, data : Bytes) -> Bool {
  let db = @utf8.encode(dest)
  ffi_exp_write_bytes(db, db.length(), data, data.length()) == 0
}

///|
fn host_write_string(dest : String, s : String) -> Bool {
  host_write_bytes(dest, @utf8.encode(s))
}

///|
fn host_read_file_bytes(path : String) -> Bytes? {
  let pb = @utf8.encode(path)
  let sz = ffi_exp_file_size(pb, pb.length())
  if sz < 0 {
    return None
  }
  if sz == 0 {
    return Some(Bytes::make(0, b'\x00'))
  }
  let buf = FixedArray::make(sz, b'\x00')
  let n = ffi_exp_read_file(pb, pb.length(), buf, sz)
  if n < 0 { None } else { Some(Bytes::makei(n, fn(i) { buf[i] })) }
}

///|
fn host_read_file_string(path : String) -> String? {
  match host_read_file_bytes(path) {
    Some(b) => Some(@utf8.decode_lossy(b))
    None => None
  }
}

///|
fn host_mkdtemp(prefix : String) -> String? {
  let pb = @utf8.encode(prefix)
  let out = FixedArray::make(4096, b'\x00')
  let n = ffi_exp_mkdtemp(pb, pb.length(), out, 4096)
  if n <= 0 { None } else { Some(decode_buf(out, n)) }
}

///|
fn host_rm_rf(path : String) -> Unit {
  if path.length() > 1 {
    let pb = @utf8.encode(path)
    ignore(ffi_exp_rm_rf(pb, pb.length()))
  }
}

///|
fn host_exit(code : Int) -> Unit {
  ffi_exp_exit(code)
}
