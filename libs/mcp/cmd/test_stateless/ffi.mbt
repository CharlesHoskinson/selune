///|
/// Native POSIX C-FFI bindings for the stateless MCP 2026-07-28 integration suite.
/// All process, TCP loopback HTTP, and filesystem primitives are backed by `mcp_test_stub.c`.

///|
#borrow(argv_blob, cwd_blob, env_blob, stdin_blob, stdout_buf, stderr_buf, out_meta)
extern "C" fn c_exec_stdio(
  argv_blob : Bytes,
  argv_len : Int,
  argc : Int,
  cwd_blob : Bytes,
  cwd_len : Int,
  env_blob : Bytes,
  env_len : Int,
  envc : Int,
  stdin_blob : Bytes,
  stdin_len : Int,
  timeout_ms : Int64,
  stdout_buf : FixedArray[Byte],
  stdout_cap : Int,
  stderr_buf : FixedArray[Byte],
  stderr_cap : Int,
  out_meta : FixedArray[Int64],
) -> Int = "mbt_mcp_exec_stdio"

///|
#borrow(argv_blob, cwd_blob, env_blob, log_path_blob)
extern "C" fn c_spawn_bg(
  argv_blob : Bytes,
  argv_len : Int,
  argc : Int,
  cwd_blob : Bytes,
  cwd_len : Int,
  env_blob : Bytes,
  env_len : Int,
  envc : Int,
  log_path_blob : Bytes,
  log_path_len : Int,
) -> Int = "mbt_mcp_spawn_bg"

///|
extern "C" fn c_stop_bg(pid : Int, grace_ms : Int64) -> Int = "mbt_mcp_stop_bg"

///|
extern "C" fn c_is_alive_bg(pid : Int) -> Int = "mbt_mcp_is_alive_bg"

///|
extern "C" fn c_free_port() -> Int = "mbt_mcp_free_port"

///|
#borrow(method_blob, path_blob, headers_blob, body_blob, resp_hdrs_buf, resp_body_buf, out_meta)
extern "C" fn c_http_request(
  port : Int,
  method_blob : Bytes,
  method_len : Int,
  path_blob : Bytes,
  path_len : Int,
  headers_blob : Bytes,
  headers_len : Int,
  body_blob : Bytes,
  body_len : Int,
  timeout_ms : Int64,
  resp_hdrs_buf : FixedArray[Byte],
  resp_hdrs_cap : Int,
  resp_body_buf : FixedArray[Byte],
  resp_body_cap : Int,
  out_meta : FixedArray[Int64],
) -> Int = "mbt_mcp_http_request"

///|
extern "C" fn c_sleep_ms(ms : Int64) -> Int = "mbt_mcp_sleep_ms"

///|
extern "C" fn c_monotonic_ms() -> Int64 = "mbt_mcp_monotonic_ms"

///|
fn monotonic_ms() -> Int64 {
  c_monotonic_ms()
}

///|
#borrow(path_blob)
extern "C" fn c_is_dir_writable(path_blob : Bytes, path_len : Int) -> Int = "mbt_mcp_is_dir_writable"

///|
#borrow(path_blob)
extern "C" fn c_path_exists(path_blob : Bytes, path_len : Int) -> Int = "mbt_mcp_path_exists"

///|
#borrow(tmpl_blob, out_buf)
extern "C" fn c_mkdtemp(
  tmpl_blob : Bytes,
  tmpl_len : Int,
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "mbt_mcp_mkdtemp"

///|
#borrow(path_blob)
extern "C" fn c_mkdir_p(path_blob : Bytes, path_len : Int, mode : Int) -> Int = "mbt_mcp_mkdir_p"

///|
#borrow(path_blob)
extern "C" fn c_chmod(path_blob : Bytes, path_len : Int, mode : Int) -> Int = "mbt_mcp_chmod"

///|
#borrow(target_blob, link_blob)
extern "C" fn c_symlink(
  target_blob : Bytes,
  target_len : Int,
  link_blob : Bytes,
  link_len : Int,
) -> Int = "mbt_mcp_symlink"

///|
#borrow(path_blob)
extern "C" fn c_unlink(path_blob : Bytes, path_len : Int) -> Int = "mbt_mcp_unlink"

///|
#borrow(path_blob)
extern "C" fn c_rmtree(path_blob : Bytes, path_len : Int) -> Int = "mbt_mcp_rmtree"

///|
#borrow(src_blob, dst_blob, ignore_blob)
extern "C" fn c_copytree(
  src_blob : Bytes,
  src_len : Int,
  dst_blob : Bytes,
  dst_len : Int,
  ignore_blob : Bytes,
  ignore_len : Int,
  ignore_count : Int,
) -> Int = "mbt_mcp_copytree"

///|
#borrow(path_blob, out_buf)
extern "C" fn c_realpath(
  path_blob : Bytes,
  path_len : Int,
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "mbt_mcp_realpath"

///|
#borrow(out_buf)
extern "C" fn c_self_exe(out_buf : FixedArray[Byte], out_cap : Int) -> Int = "mbt_mcp_self_exe"

///|
#borrow(out_buf)
extern "C" fn c_getcwd(out_buf : FixedArray[Byte], out_cap : Int) -> Int = "mbt_mcp_getcwd"

///|
fn encode_nul_vec(items : Array[String]) -> Bytes {
  if items.is_empty() {
    return Bytes::from_array([b'\x00'])
  }
  let buf : Array[Byte] = []
  for item in items {
    let encoded = @utf8.encode(item)
    for b in encoded {
      buf.push(b)
    }
    buf.push(b'\x00')
  }
  Bytes::from_array(buf)
}

///|
fn encode_utf8(s : String) -> Bytes {
  @utf8.encode(s)
}

///|
fn decode_buf(buf : FixedArray[Byte], len : Int) -> String {
  if len <= 0 {
    return ""
  }
  let arr : Array[Byte] = Array::make(len, b'\x00')
  for i = 0; i < len; i = i + 1 {
    arr[i] = buf[i]
  }
  let bytes = Bytes::from_array(arr)
  @utf8.decode_lossy(bytes[:])
}

///|
struct ExecResult {
  exit_code : Int
  timed_out : Bool
  stdout : String
  stderr : String
  elapsed_ms : Int64
  frame_times_ms : Array[Int64]
}

///|
struct HttpResponse {
  status : Int
  headers : Map[String, String]
  raw_body : String
}

///|
fn ascii_lower(s : String) -> String {
  let buf = StringBuilder()
  for i = 0; i < s.length(); i = i + 1 {
    let c = s[i].to_int()
    if c >= 65 && c <= 90 {
      buf.write_char((c + 32).unsafe_to_char())
    } else {
      buf.write_char(c.unsafe_to_char())
    }
  }
  buf.to_string()
}

///|
fn trim_ascii(s : String) -> String {
  let n = s.length()
  let mut lo = 0
  while lo < n {
    let c = s[lo].to_int()
    if c == 32 || c == 9 || c == 13 || c == 10 {
      lo = lo + 1
    } else {
      break
    }
  }
  let mut hi = n
  while hi > lo {
    let c = s[hi - 1].to_int()
    if c == 32 || c == 9 || c == 13 || c == 10 {
      hi = hi - 1
    } else {
      break
    }
  }
  if lo == 0 && hi == n {
    s
  } else {
    let buf = StringBuilder()
    for i = lo; i < hi; i = i + 1 {
      buf.write_char(s[i].to_int().unsafe_to_char())
    }
    buf.to_string()
  }
}

///|
fn parse_raw_headers(raw : String) -> Map[String, String] {
  let headers : Map[String, String] = Map([])
  let n = raw.length()
  let mut start = 0
  while start < n {
    let mut end = start
    while end < n && raw[end].to_int() != 10 {
      end = end + 1
    }
    let mut line_end = end
    if line_end > start && raw[line_end - 1].to_int() == 13 {
      line_end = line_end - 1
    }
    let mut colon = -1
    for i = start; i < line_end; i = i + 1 {
      if raw[i].to_int() == 58 {
        colon = i
        break
      }
    }
    if colon > start {
      let kbuf = StringBuilder()
      for i = start; i < colon; i = i + 1 {
        kbuf.write_char(raw[i].to_int().unsafe_to_char())
      }
      let vbuf = StringBuilder()
      for i = colon + 1; i < line_end; i = i + 1 {
        vbuf.write_char(raw[i].to_int().unsafe_to_char())
      }
      let key = ascii_lower(trim_ascii(kbuf.to_string()))
      let val = trim_ascii(vbuf.to_string())
      headers[key] = val
    }
    start = if end < n { end + 1 } else { n }
  }
  headers
}

///|
fn exec_stdio(
  argv : Array[String],
  cwd? : String = "",
  env? : Array[String] = [],
  stdin_text? : String = "",
  timeout_ms? : Int64 = 30000L,
  max_output_bytes? : Int = 1048576,
) -> Result[ExecResult, String] {
  let argv_blob = encode_nul_vec(argv)
  let cwd_blob = encode_utf8(cwd)
  let env_blob = encode_nul_vec(env)
  let stdin_blob = encode_utf8(stdin_text)
  let cap = if max_output_bytes <= 0 { 262144 } else { max_output_bytes }
  let stdout_buf : FixedArray[Byte] = FixedArray::make(cap, b'\x00')
  let stderr_buf : FixedArray[Byte] = FixedArray::make(cap, b'\x00')
  let meta : FixedArray[Int64] = FixedArray::make(22, 0L)
  let rc = c_exec_stdio(
    argv_blob,
    argv_blob.length(),
    argv.length(),
    cwd_blob,
    cwd_blob.length(),
    env_blob,
    env_blob.length(),
    env.length(),
    stdin_blob,
    stdin_blob.length(),
    timeout_ms,
    stdout_buf,
    cap,
    stderr_buf,
    cap,
    meta,
  )
  if rc != 0 {
    return Err("mbt_mcp_exec_stdio failed with rc=\{rc}")
  }
  let frame_count = meta[5].to_int()
  let recorded = if frame_count > 16 { 16 } else if frame_count < 0 { 0 } else { frame_count }
  let frame_times_ms : Array[Int64] = []
  for i = 0; i < recorded; i = i + 1 {
    frame_times_ms.push(meta[6 + i])
  }
  Ok({
    exit_code: meta[0].to_int(),
    timed_out: meta[1] != 0L,
    stdout: decode_buf(stdout_buf, meta[2].to_int()),
    stderr: decode_buf(stderr_buf, meta[3].to_int()),
    elapsed_ms: meta[4],
    frame_times_ms,
  })
}

///|
fn spawn_bg(
  argv : Array[String],
  cwd? : String = "",
  env? : Array[String] = [],
  log_path? : String = "",
) -> Result[Int, String] {
  let argv_blob = encode_nul_vec(argv)
  let cwd_blob = encode_utf8(cwd)
  let env_blob = encode_nul_vec(env)
  let log_blob = encode_utf8(log_path)
  let pid = c_spawn_bg(
    argv_blob,
    argv_blob.length(),
    argv.length(),
    cwd_blob,
    cwd_blob.length(),
    env_blob,
    env_blob.length(),
    env.length(),
    log_blob,
    log_blob.length(),
  )
  if pid <= 0 {
    return Err("mbt_mcp_spawn_bg failed with code=\{pid}")
  }
  Ok(pid)
}

///|
fn stop_bg(pid : Int, grace_ms? : Int64 = 5000L) -> Unit {
  if pid > 0 {
    let _ = c_stop_bg(pid, grace_ms)
  }
}

///|
fn is_alive_bg(pid : Int) -> Bool {
  pid > 0 && c_is_alive_bg(pid) == 1
}

///|
fn free_port() -> Result[Int, String] {
  let p = c_free_port()
  if p <= 0 {
    return Err("mbt_mcp_free_port failed with code=\{p}")
  }
  Ok(p)
}

///|
fn http_request(
  port : Int,
  http_method : String,
  path : String,
  headers : Array[(String, String)],
  body_bytes : Bytes,
  timeout_ms? : Int64 = 45000L,
) -> Result[HttpResponse, String] {
  let hbuf = StringBuilder()
  for pair in headers {
    let (k, v) = pair
    hbuf.write_string(k)
    hbuf.write_string(": ")
    hbuf.write_string(v)
    hbuf.write_string("\r\n")
  }
  let m_blob = encode_utf8(http_method)
  let p_blob = encode_utf8(path)
  let h_blob = encode_utf8(hbuf.to_string())
  let hdr_cap = 65536
  let body_cap = 4194304
  let hdr_buf : FixedArray[Byte] = FixedArray::make(hdr_cap, b'\x00')
  let body_buf : FixedArray[Byte] = FixedArray::make(body_cap, b'\x00')
  let meta : FixedArray[Int64] = FixedArray::make(4, 0L)
  let rc = c_http_request(
    port,
    m_blob,
    m_blob.length(),
    p_blob,
    p_blob.length(),
    h_blob,
    h_blob.length(),
    body_bytes,
    body_bytes.length(),
    timeout_ms,
    hdr_buf,
    hdr_cap,
    body_buf,
    body_cap,
    meta,
  )
  if rc != 0 {
    return Err(
      "mbt_mcp_http_request failed (port=\{port}, path=\{path}, rc=\{rc})",
    )
  }
  if meta[3] != 0L {
    return Err("HTTP response truncated (port=\{port}, path=\{path})")
  }
  let raw_hdrs = decode_buf(hdr_buf, meta[1].to_int())
  let raw_body = decode_buf(body_buf, meta[2].to_int())
  Ok({
    status: meta[0].to_int(),
    headers: parse_raw_headers(raw_hdrs),
    raw_body,
  })
}

///|
fn sleep_ms(ms : Int64) -> Unit {
  let _ = c_sleep_ms(ms)
}

///|
fn is_dir_writable(path : String) -> Bool {
  let b = encode_utf8(path)
  c_is_dir_writable(b, b.length()) == 1
}

///|
fn path_exists(path : String) -> Bool {
  let b = encode_utf8(path)
  c_path_exists(b, b.length()) == 1
}

///|
fn mkdtemp(tmpl : String) -> Result[String, String] {
  let b = encode_utf8(tmpl)
  let out : FixedArray[Byte] = FixedArray::make(4096, b'\x00')
  let n = c_mkdtemp(b, b.length(), out, 4096)
  if n <= 0 {
    return Err("mkdtemp failed for template '\{tmpl}' (rc=\{n})")
  }
  Ok(decode_buf(out, n))
}

///|
fn mkdir_p(path : String, mode? : Int = 0o755) -> Result[Unit, String] {
  let b = encode_utf8(path)
  let rc = c_mkdir_p(b, b.length(), mode)
  if rc != 0 {
    return Err("mkdir_p failed for '\{path}'")
  }
  Ok(())
}

///|
fn chmod_path(path : String, mode : Int) -> Result[Unit, String] {
  let b = encode_utf8(path)
  let rc = c_chmod(b, b.length(), mode)
  if rc != 0 {
    return Err("chmod failed for '\{path}'")
  }
  Ok(())
}

///|
fn symlink_path(target : String, link_path : String) -> Result[Unit, String] {
  let tb = encode_utf8(target)
  let lb = encode_utf8(link_path)
  let rc = c_symlink(tb, tb.length(), lb, lb.length())
  if rc != 0 {
    return Err("symlink failed: '\{link_path}' -> '\{target}'")
  }
  Ok(())
}

///|
fn unlink_path(path : String) -> Unit {
  let b = encode_utf8(path)
  let _ = c_unlink(b, b.length())
}

///|
fn rmtree(path : String) -> Result[Unit, String] {
  let b = encode_utf8(path)
  let rc = c_rmtree(b, b.length())
  if rc != 0 {
    return Err("rmtree failed for '\{path}'")
  }
  Ok(())
}

///|
fn copytree(
  src : String,
  dst : String,
  ignore : Array[String],
) -> Result[Unit, String] {
  let sb = encode_utf8(src)
  let db = encode_utf8(dst)
  let ib = encode_nul_vec(ignore)
  let rc = c_copytree(
    sb,
    sb.length(),
    db,
    db.length(),
    ib,
    ib.length(),
    ignore.length(),
  )
  if rc != 0 {
    return Err("copytree failed: '\{src}' -> '\{dst}' (rc=\{rc})")
  }
  Ok(())
}

///|
fn realpath_of(path : String) -> Result[String, String] {
  let b = encode_utf8(path)
  let out : FixedArray[Byte] = FixedArray::make(4096, b'\x00')
  let n = c_realpath(b, b.length(), out, 4096)
  if n <= 0 {
    return Err("realpath failed for '\{path}'")
  }
  Ok(decode_buf(out, n))
}

///|
fn self_exe_path() -> String? {
  let out : FixedArray[Byte] = FixedArray::make(4096, b'\x00')
  let n = c_self_exe(out, 4096)
  if n <= 0 {
    None
  } else {
    Some(decode_buf(out, n))
  }
}

///|
fn getcwd_path() -> Result[String, String] {
  let out : FixedArray[Byte] = FixedArray::make(4096, b'\x00')
  let n = c_getcwd(out, 4096)
  if n <= 0 {
    return Err("getcwd failed")
  }
  Ok(decode_buf(out, n))
}
