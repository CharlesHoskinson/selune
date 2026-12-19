///| Native C-FFI bindings to `proc_stub.c` for isolated subprocess execution,
/// realpath canonicalization, and private temp directories.

///|
#borrow(argv_buf, cwd_buf, env_buf, out_buf, err_buf)
extern "c" fn ffi_tc_proc_run(
  argv_buf : Bytes,
  argv_len : Int,
  cwd_buf : Bytes,
  cwd_len : Int,
  env_buf : Bytes,
  env_len : Int,
  clear_env : Int,
  out_buf : Bytes,
  out_len : Int,
  err_buf : Bytes,
  err_len : Int,
) -> Int = "tc_proc_run"

///|
#borrow(prefix_buf, out_buf)
extern "c" fn ffi_tc_proc_mkdtemp(
  prefix_buf : Bytes,
  prefix_len : Int,
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "tc_proc_mkdtemp"

///|
#borrow(path_buf)
extern "c" fn ffi_tc_proc_rm_rf(path_buf : Bytes, path_len : Int) -> Int = "tc_proc_rm_rf"

///|
#borrow(path_buf, out_buf)
extern "c" fn ffi_tc_proc_realpath(
  path_buf : Bytes,
  path_len : Int,
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "tc_proc_realpath"

///|
#borrow(path_buf, out_buf)
extern "c" fn ffi_tc_proc_resolve_exec_path(
  path_buf : Bytes,
  path_len : Int,
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "tc_proc_resolve_exec_path"

///|
#borrow(name_buf, out_buf)
extern "c" fn ffi_tc_proc_getenv(
  name_buf : Bytes,
  name_len : Int,
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "tc_proc_getenv"

///|
#borrow(exe_buf, path_buf, out_buf)
extern "c" fn ffi_tc_proc_which(
  exe_buf : Bytes,
  exe_len : Int,
  path_buf : Bytes,
  path_len : Int,
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "tc_proc_which"

///|
#borrow(path_buf)
extern "c" fn ffi_tc_proc_mkdir_p(path_buf : Bytes, path_len : Int) -> Int = "tc_proc_mkdir_p"

///|
#borrow(out_buf)
extern "c" fn ffi_tc_proc_arch(out_buf : FixedArray[Byte], out_cap : Int) -> Int = "tc_proc_arch"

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
fn host_run_cmd(
  argv : Array[String],
  cwd : String,
  extra_env : Array[(String, String)],
  clear_env : Bool,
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
  ffi_tc_proc_run(
    argv_b,
    argv_b.length(),
    cwd_b,
    cwd_b.length(),
    env_b,
    env_b.length(),
    if clear_env { 1 } else { 0 },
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
  let n = ffi_tc_proc_mkdtemp(pb, pb.length(), out, 4096)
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
    ignore(ffi_tc_proc_rm_rf(pb, pb.length()))
  }
}

///|
fn host_realpath(path : String) -> String {
  let pb = @utf8.encode(path)
  let out = FixedArray::make(4096, b'\x00')
  let n = ffi_tc_proc_realpath(pb, pb.length(), out, 4096)
  if n <= 0 {
    path
  } else {
    decode_out_buf(out, n)
  }
}

///|
/// Resolve an explicit executable pathname ONCE against the caller's working
/// directory into a canonical absolute POSIX path pointing to an existing
/// regular file (resolving relative segments and symlinks via POSIX `realpath`).
/// Returns `None` fail-closed on empty, NUL-containing, nonexistent, directory,
/// or otherwise unresolvable paths.
fn host_resolve_executable_path(path : String) -> String? {
  if path.is_empty() || path.contains("\u0000") {
    return None
  }
  let pb = @utf8.encode(path)
  let out = FixedArray::make(4096, b'\x00')
  let n = ffi_tc_proc_resolve_exec_path(pb, pb.length(), out, 4096)
  if n <= 0 {
    None
  } else {
    let resolved = decode_out_buf(out, n)
    if resolved.has_prefix("/") {
      Some(resolved)
    } else {
      None
    }
  }
}

///|
fn host_getenv(name : String) -> String {
  let nb = @utf8.encode(name)
  let out = FixedArray::make(8192, b'\x00')
  let n = ffi_tc_proc_getenv(nb, nb.length(), out, 8192)
  if n < 0 {
    ""
  } else {
    decode_out_buf(out, n)
  }
}

///|
fn host_which(exe : String, search_path : String) -> String {
  let eb = @utf8.encode(exe)
  let pb = @utf8.encode(search_path)
  let out = FixedArray::make(4096, b'\x00')
  let n = ffi_tc_proc_which(eb, eb.length(), pb, pb.length(), out, 4096)
  if n <= 0 {
    ""
  } else {
    decode_out_buf(out, n)
  }
}

///|
fn host_mkdir_p(path : String) -> Bool {
  let pb = @utf8.encode(path)
  ffi_tc_proc_mkdir_p(pb, pb.length()) == 0
}

///|
fn host_arch_name() -> String {
  let out = FixedArray::make(256, b'\x00')
  let n = ffi_tc_proc_arch(out, 256)
  if n <= 0 {
    ""
  } else {
    decode_out_buf(out, n)
  }
}
