///| Native POSIX C-FFI bindings for `hoskinson/agentic_policy` CLI.

///|
#borrow(argv_buf, cwd_buf, out_buf, err_buf)
extern "c" fn ffi_policy_proc_run_timeout(
  argv_buf : Bytes,
  argv_len : Int,
  cwd_buf : Bytes,
  cwd_len : Int,
  out_buf : Bytes,
  out_len : Int,
  err_buf : Bytes,
  err_len : Int,
  timeout_s : Int,
) -> Int = "policy_proc_run_timeout"

///|
#borrow(prefix_buf, out_buf)
extern "c" fn ffi_policy_proc_mkdtemp(
  prefix_buf : Bytes,
  prefix_len : Int,
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "policy_proc_mkdtemp"

///|
#borrow(path_buf)
extern "c" fn ffi_policy_proc_rm_rf(path_buf : Bytes, path_len : Int) -> Int = "policy_proc_rm_rf"

///|
#borrow(path_buf, out_buf)
extern "c" fn ffi_policy_proc_realpath(
  path_buf : Bytes,
  path_len : Int,
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "policy_proc_realpath"

///|
#borrow(name_buf, out_buf)
extern "c" fn ffi_policy_proc_getenv(
  name_buf : Bytes,
  name_len : Int,
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "policy_proc_getenv"

///|
#borrow(path_buf)
extern "c" fn ffi_policy_proc_mkdir_p(path_buf : Bytes, path_len : Int) -> Int = "policy_proc_mkdir_p"

///|
#borrow(src_buf, dst_buf)
extern "c" fn ffi_policy_proc_copy_tree(
  src_buf : Bytes,
  src_len : Int,
  dst_buf : Bytes,
  dst_len : Int,
) -> Int = "policy_proc_copy_tree"

///|
#borrow(path_buf)
extern "c" fn ffi_policy_proc_is_file(path_buf : Bytes, path_len : Int) -> Int = "policy_proc_is_file"

///|
#borrow(path_buf)
extern "c" fn ffi_policy_proc_is_dir(path_buf : Bytes, path_len : Int) -> Int = "policy_proc_is_dir"

///|
#borrow(out_buf)
extern "c" fn ffi_policy_proc_rand_hex(
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "policy_proc_rand_hex"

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
fn host_is_native() -> Bool {
  true
}

///|
fn host_run_cmd_timeout(
  argv : Array[String],
  cwd : String,
  stdout_path : String,
  stderr_path : String,
  timeout_s : Int,
) -> Int {
  let argv_b = pack_nul_strings(argv)
  let cwd_b = @utf8.encode(cwd)
  let out_b = @utf8.encode(stdout_path)
  let err_b = @utf8.encode(stderr_path)
  ffi_policy_proc_run_timeout(
    argv_b,
    argv_b.length(),
    cwd_b,
    cwd_b.length(),
    out_b,
    out_b.length(),
    err_b,
    err_b.length(),
    timeout_s,
  )
}

///|
fn host_mkdtemp(prefix : String) -> String? {
  let pb = @utf8.encode(prefix)
  let out = FixedArray::make(4096, b'\x00')
  let n = ffi_policy_proc_mkdtemp(pb, pb.length(), out, 4096)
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
    ignore(ffi_policy_proc_rm_rf(pb, pb.length()))
  }
}

///|
fn host_realpath(path : String) -> String {
  let pb = @utf8.encode(path)
  let out = FixedArray::make(4096, b'\x00')
  let n = ffi_policy_proc_realpath(pb, pb.length(), out, 4096)
  if n <= 0 {
    path
  } else {
    decode_out_buf(out, n)
  }
}

///|
fn host_getenv(name : String) -> String {
  let nb = @utf8.encode(name)
  let out = FixedArray::make(8192, b'\x00')
  let n = ffi_policy_proc_getenv(nb, nb.length(), out, 8192)
  if n < 0 {
    ""
  } else {
    decode_out_buf(out, n)
  }
}

///|
fn host_mkdir_p(path : String) -> Bool {
  let pb = @utf8.encode(path)
  ffi_policy_proc_mkdir_p(pb, pb.length()) == 0
}

///|
fn host_copy_tree(src : String, dst : String) -> Bool {
  let sb = @utf8.encode(src)
  let db = @utf8.encode(dst)
  ffi_policy_proc_copy_tree(sb, sb.length(), db, db.length()) == 0
}

///|
fn host_is_file(path : String) -> Bool {
  let pb = @utf8.encode(path)
  ffi_policy_proc_is_file(pb, pb.length()) == 1
}

///|
fn host_is_dir(path : String) -> Bool {
  let pb = @utf8.encode(path)
  ffi_policy_proc_is_dir(pb, pb.length()) == 1
}

///|
fn host_rand_hex() -> String {
  let out = FixedArray::make(64, b'\x00')
  let n = ffi_policy_proc_rand_hex(out, 64)
  if n == 64 {
    decode_out_buf(out, n)
  } else {
    @policy.sha256_utf8_hex("ephemeral-fallback-" + host_getenv("USER"))
  }
}
