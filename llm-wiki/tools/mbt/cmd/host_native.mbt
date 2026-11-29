///|
/// Native C-FFI bindings to `host_stub.c`.

///|
#borrow(argv_buf, cwd_buf, out_buf, err_buf)
extern "c" fn ffi_wiki_proc_run(
  argv_buf : Bytes,
  argv_len : Int,
  cwd_buf : Bytes,
  cwd_len : Int,
  out_buf : Bytes,
  out_len : Int,
  err_buf : Bytes,
  err_len : Int,
) -> Int = "wiki_proc_run"

///|
#borrow(path_buf, out_buf)
extern "c" fn ffi_wiki_realpath(
  path_buf : Bytes,
  path_len : Int,
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "wiki_realpath"

///|
#borrow(path_buf)
extern "c" fn ffi_wiki_is_executable(
  path_buf : Bytes,
  path_len : Int,
) -> Int = "wiki_is_executable"

///|
#borrow(exe_buf, out_buf)
extern "c" fn ffi_wiki_which(
  exe_buf : Bytes,
  exe_len : Int,
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "wiki_which"

///|
#borrow(path_buf)
extern "c" fn ffi_wiki_mkdir_p(path_buf : Bytes, path_len : Int) -> Int = "wiki_mkdir_p"

///|
#borrow(prefix_buf, out_buf)
extern "c" fn ffi_wiki_mkdtemp(
  prefix_buf : Bytes,
  prefix_len : Int,
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "wiki_mkdtemp"

///|
#borrow(path_buf)
extern "c" fn ffi_wiki_rm_rf(path_buf : Bytes, path_len : Int) -> Int = "wiki_rm_rf"

///|
#borrow(out_buf)
extern "c" fn ffi_wiki_now_local(
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "wiki_now_local"

///|
#borrow(msg_buf)
extern "c" fn ffi_wiki_eprintln(msg_buf : Bytes, msg_len : Int) -> Int = "wiki_eprintln"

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
  stdout_path : String,
  stderr_path : String,
) -> Int {
  let argv_b = pack_nul_strings(argv)
  let cwd_b = @utf8.encode(cwd)
  let out_b = @utf8.encode(stdout_path)
  let err_b = @utf8.encode(stderr_path)
  ffi_wiki_proc_run(
    argv_b,
    argv_b.length(),
    cwd_b,
    cwd_b.length(),
    out_b,
    out_b.length(),
    err_b,
    err_b.length(),
  )
}

///|
fn host_realpath(path : String) -> String {
  let pb = @utf8.encode(path)
  let out = FixedArray::make(4096, b'\x00')
  let n = ffi_wiki_realpath(pb, pb.length(), out, 4096)
  if n <= 0 {
    @core.path_normalize(path)
  } else {
    decode_out_buf(out, n)
  }
}

///|
fn host_is_executable(path : String) -> Bool {
  let pb = @utf8.encode(path)
  ffi_wiki_is_executable(pb, pb.length()) == 1
}

///|
fn host_which(exe : String) -> String {
  let eb = @utf8.encode(exe)
  let out = FixedArray::make(4096, b'\x00')
  let n = ffi_wiki_which(eb, eb.length(), out, 4096)
  if n <= 0 {
    ""
  } else {
    decode_out_buf(out, n)
  }
}

///|
fn host_mkdir_p(path : String) -> Bool {
  let pb = @utf8.encode(path)
  ffi_wiki_mkdir_p(pb, pb.length()) == 0
}

///|
fn host_mkdtemp(prefix : String) -> String? {
  let pb = @utf8.encode(prefix)
  let out = FixedArray::make(4096, b'\x00')
  let n = ffi_wiki_mkdtemp(pb, pb.length(), out, 4096)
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
    ignore(ffi_wiki_rm_rf(pb, pb.length()))
  }
}

///|
fn host_now_local() -> String {
  let out = FixedArray::make(64, b'\x00')
  let n = ffi_wiki_now_local(out, 64)
  if n <= 0 {
    "1970-01-01T00:00"
  } else {
    decode_out_buf(out, n)
  }
}

///|
fn host_eprintln(msg : String) -> Unit {
  let b = @utf8.encode(msg)
  ignore(ffi_wiki_eprintln(b, b.length()))
}
