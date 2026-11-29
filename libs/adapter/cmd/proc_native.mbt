///| Native POSIX process execution bindings for `hoskinson/agentic_adapter/cmd`.

///|
#borrow(argv_blob, cwd_blob, stdout_buf, stderr_buf, out_meta)
extern "c" fn ffi_adapter_exec(
  argv_blob : Bytes,
  argv_len : Int,
  argc : Int,
  cwd_blob : Bytes,
  cwd_len : Int,
  timeout_ms : Int64,
  stdout_buf : FixedArray[Byte],
  stdout_cap : Int,
  stderr_buf : FixedArray[Byte],
  stderr_cap : Int,
  out_meta : FixedArray[Int64],
) -> Int = "adapter_proc_exec"

///|
#borrow(path_buf, out_buf)
extern "c" fn ffi_adapter_realpath(
  path_buf : Bytes,
  path_len : Int,
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "adapter_proc_realpath"

///|
#borrow(bin_buf, out_buf)
extern "c" fn ffi_adapter_which(
  bin_buf : Bytes,
  bin_len : Int,
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "adapter_proc_which"

///|
#borrow(prefix_buf, out_buf)
extern "c" fn ffi_adapter_mkdtemp(
  prefix_buf : Bytes,
  prefix_len : Int,
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "adapter_proc_mkdtemp"

///|
#borrow(path_buf)
extern "c" fn ffi_adapter_rm_rf(path_buf : Bytes, path_len : Int) -> Int = "adapter_proc_rm_rf"

///|
fn bytes_from_fixed(buf : FixedArray[Byte], len : Int) -> String {
  if len <= 0 {
    return ""
  }
  let arr : Array[Byte] = Array::make(len, b'\x00')
  for i in 0..<len {
    arr[i] = buf[i]
  }
  @utf8.decode_lossy(Bytes::from_array(arr)[:])
}

///|
fn encode_argv_nul(argv : Array[String]) -> Bytes {
  let out : Array[Byte] = []
  for arg in argv {
    let b = @utf8.encode(arg)
    for i in 0..<b.length() {
      out.push(b[i])
    }
    out.push(b'\x00')
  }
  Bytes::from_array(out)
}

///|
fn encode_cstr(s : String) -> Bytes {
  let b = @utf8.encode(s)
  let out : Array[Byte] = Array::make(b.length() + 1, b'\x00')
  for i in 0..<b.length() {
    out[i] = b[i]
  }
  Bytes::from_array(out)
}

///|
fn host_is_native() -> Bool {
  true
}

///|
fn host_exec_cmd(
  argv : Array[String],
  cwd : String,
  timeout_ms : Int64,
) -> AdapterProcResult {
  if argv.is_empty() {
    return {
      supported: true,
      exit_code: -1,
      timed_out: false,
      missing_tool: false,
      cancelled: false,
      stdout: "",
      stderr: "empty command",
      duration_ms: 0L,
    }
  }
  let argv_blob = encode_argv_nul(argv)
  let cwd_blob = if cwd.is_empty() {
    Bytes::make(1, b'\x00')
  } else {
    encode_cstr(cwd)
  }
  let out_cap = 262144
  let err_cap = 262144
  let out_buf : FixedArray[Byte] = FixedArray::make(out_cap, b'\x00')
  let err_buf : FixedArray[Byte] = FixedArray::make(err_cap, b'\x00')
  let meta : FixedArray[Int64] = FixedArray::make(6, 0L)
  let rc = ffi_adapter_exec(
    argv_blob,
    argv_blob.length(),
    argv.length(),
    cwd_blob,
    if cwd.is_empty() { 0 } else { cwd_blob.length() - 1 },
    timeout_ms,
    out_buf,
    out_cap,
    err_buf,
    err_cap,
    meta,
  )
  if rc != 0 {
    return {
      supported: true,
      exit_code: -1,
      timed_out: false,
      missing_tool: false,
      cancelled: false,
      stdout: "",
      stderr: "adapter_proc_exec failed with rc=" + rc.to_string(),
      duration_ms: 0L,
    }
  }
  let exit_code = meta[0].to_int()
  let timed_out = meta[1] != 0L
  let stdout = bytes_from_fixed(out_buf, meta[2].to_int())
  let stderr = bytes_from_fixed(err_buf, meta[3].to_int())
  let duration_ms = meta[4]
  let missing_tool = meta[5] != 0L
  let cancelled = !timed_out && (exit_code == 130 || exit_code == 143)
  {
    supported: true,
    exit_code,
    timed_out,
    missing_tool,
    cancelled,
    stdout,
    stderr,
    duration_ms,
  }
}

///|
fn host_realpath(path : String) -> String? {
  let b = @utf8.encode(path)
  let out : FixedArray[Byte] = FixedArray::make(4096, b'\x00')
  let n = ffi_adapter_realpath(b, b.length(), out, 4096)
  if n > 0 { Some(bytes_from_fixed(out, n)) } else { None }
}

///|
fn host_which(bin : String) -> String? {
  let b = @utf8.encode(bin)
  let out : FixedArray[Byte] = FixedArray::make(4096, b'\x00')
  let n = ffi_adapter_which(b, b.length(), out, 4096)
  if n > 0 { Some(bytes_from_fixed(out, n)) } else { None }
}

///|
pub fn host_mkdtemp(prefix : String) -> String? {
  let b = @utf8.encode(prefix)
  let out : FixedArray[Byte] = FixedArray::make(4096, b'\x00')
  let n = ffi_adapter_mkdtemp(b, b.length(), out, 4096)
  if n > 0 { Some(bytes_from_fixed(out, n)) } else { None }
}

///|
pub fn host_rm_rf(path : String) -> Unit {
  let b = @utf8.encode(path)
  ignore(ffi_adapter_rm_rf(b, b.length()))
}
