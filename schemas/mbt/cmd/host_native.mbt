///| Native C-FFI bindings to `sqlite_stub.c` (linked with `-lsqlite3`) for
/// live in-memory SQLite DDL constraint and trigger verification.

///|
extern "c" fn ffi_sqlite_open_memory() -> Int = "schemas_sqlite_open_memory"

///|
extern "c" fn ffi_sqlite_close(handle : Int) -> Int = "schemas_sqlite_close"

///|
#borrow(sql_buf, err_buf)
extern "c" fn ffi_sqlite_exec(
  handle : Int,
  sql_buf : Bytes,
  sql_len : Int,
  err_buf : FixedArray[Byte],
  err_cap : Int,
) -> Int = "schemas_sqlite_exec"

///|
#borrow(sql_buf, out_pair)
extern "c" fn ffi_sqlite_query_int(
  handle : Int,
  sql_buf : Bytes,
  sql_len : Int,
  out_pair : FixedArray[Int],
) -> Int = "schemas_sqlite_query_int"

///|
#borrow(path_buf, out_buf)
extern "c" fn ffi_run_scip_lint(
  path_buf : Bytes,
  path_len : Int,
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "schemas_run_scip_lint"

///|
fn decode_cstr_buf(buf : FixedArray[Byte]) -> String {
  let mut n = 0
  while n < buf.length() && buf[n] != b'\x00' {
    n = n + 1
  }
  if n == 0 {
    return ""
  }
  let b = Bytes::makei(n, fn(i) { buf[i] })
  @utf8.decode_lossy(b)
}

///|
fn host_is_native() -> Bool {
  true
}

///|
fn host_sqlite_open_memory() -> Int {
  ffi_sqlite_open_memory()
}

///|
fn host_sqlite_close(handle : Int) -> Unit {
  ignore(ffi_sqlite_close(handle))
}

///|
fn host_sqlite_exec(handle : Int, sql : String) -> (Int, String) {
  let sb = @utf8.encode(sql)
  let err_buf = FixedArray::make(2048, b'\x00')
  let rc = ffi_sqlite_exec(handle, sb, sb.length(), err_buf, 2048)
  (rc, decode_cstr_buf(err_buf))
}

///|
fn host_sqlite_query_int(handle : Int, sql : String) -> (Int, Int) {
  let sb = @utf8.encode(sql)
  let out_pair = FixedArray::make(2, 0)
  let rc = ffi_sqlite_query_int(handle, sb, sb.length(), out_pair)
  (rc, out_pair[1])
}

///|
fn host_run_scip_lint(scip_path : String) -> (Int, String) {
  let pb = @utf8.encode(scip_path)
  let out_buf = FixedArray::make(4096, b'\x00')
  let rc = ffi_run_scip_lint(pb, pb.length(), out_buf, 4096)
  (rc, decode_cstr_buf(out_buf))
}
