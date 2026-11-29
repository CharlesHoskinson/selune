///|
/// Minimal POSIX C-FFI bindings for the native MoonBit MCP 2026-07-28 server.
/// Backed by `mcp_server_stub.c`.

///|
extern "C" fn c_srv_init() -> Int = "mbt_mcp_srv_init"

///|
extern "C" fn c_srv_now_ms() -> Int64 = "mbt_mcp_srv_now_ms"

///|
#borrow(out)
extern "C" fn c_srv_random_hex(out : FixedArray[Byte], hex_len : Int) -> Int = "mbt_mcp_srv_random_hex"

///|
#borrow(buf, out_len)
extern "C" fn c_srv_read_stdin_line_chunk(
  buf : FixedArray[Byte],
  cap : Int,
  out_len : FixedArray[Int],
) -> Int = "mbt_mcp_srv_read_stdin_line_chunk"

///|
#borrow(data)
extern "C" fn c_srv_write_fd(fd : Int, data : Bytes, len : Int) -> Int = "mbt_mcp_srv_write_fd"

///|
#borrow(host, out_port)
extern "C" fn c_srv_tcp_listen(
  host : Bytes,
  host_len : Int,
  port : Int,
  out_port : FixedArray[Int],
) -> Int = "mbt_mcp_srv_tcp_listen"

///|
extern "C" fn c_srv_tcp_accept(listen_fd : Int) -> Int = "mbt_mcp_srv_tcp_accept"

///|
#borrow(buf)
extern "C" fn c_srv_tcp_read(fd : Int, buf : FixedArray[Byte], cap : Int) -> Int = "mbt_mcp_srv_tcp_read"

///|
extern "C" fn c_srv_tcp_close(fd : Int) -> Int = "mbt_mcp_srv_tcp_close"

///|
#borrow(argv_blob, cwd_blob, env_blob, stdout_buf, stderr_buf, out_meta)
extern "C" fn c_srv_exec(
  argv_blob : Bytes,
  argv_len : Int,
  argc : Int,
  cwd_blob : Bytes,
  cwd_len : Int,
  env_blob : Bytes,
  env_len : Int,
  envc : Int,
  clear_env : Int,
  timeout_ms : Int64,
  stdout_buf : FixedArray[Byte],
  stdout_cap : Int,
  stderr_buf : FixedArray[Byte],
  stderr_cap : Int,
  out_meta : FixedArray[Int64],
) -> Int = "mbt_mcp_srv_exec"

///|
#borrow(p, out)
extern "C" fn c_srv_realpath(
  p : Bytes,
  plen : Int,
  out : FixedArray[Byte],
  cap : Int,
) -> Int = "mbt_mcp_srv_realpath"

///|
#borrow(out)
extern "C" fn c_srv_getcwd(out : FixedArray[Byte], cap : Int) -> Int = "mbt_mcp_srv_getcwd"

///|
#borrow(out)
extern "C" fn c_srv_self_exe(out : FixedArray[Byte], cap : Int) -> Int = "mbt_mcp_srv_self_exe"

///|
#borrow(p)
extern "C" fn c_srv_path_exists(p : Bytes, plen : Int) -> Int = "mbt_mcp_srv_path_exists"

///|
#borrow(p)
extern "C" fn c_srv_is_writable_dir(p : Bytes, plen : Int) -> Int = "mbt_mcp_srv_is_writable_dir"

///|
#borrow(p)
extern "C" fn c_srv_mkdir_p(p : Bytes, plen : Int, mode : Int) -> Int = "mbt_mcp_srv_mkdir_p"

///|
#borrow(tmpl, out)
extern "C" fn c_srv_mkdtemp(
  tmpl : Bytes,
  tlen : Int,
  out : FixedArray[Byte],
  cap : Int,
) -> Int = "mbt_mcp_srv_mkdtemp"

///|
#borrow(p, data)
extern "C" fn c_srv_write_file_mode(
  p : Bytes,
  plen : Int,
  data : Bytes,
  dlen : Int,
  mode : Int,
) -> Int = "mbt_mcp_srv_write_file_mode"

///|
#borrow(p)
extern "C" fn c_srv_rmtree(p : Bytes, plen : Int) -> Int = "mbt_mcp_srv_rmtree"

///|
fn bytes_from_fixed_prefix(buf : FixedArray[Byte], len : Int) -> Bytes {
  let out : Array[Byte] = Array::make(len, b'\x00')
  for i = 0; i < len; i = i + 1 {
    out[i] = buf[i]
  }
  Bytes::from_array(out)
}

///|
fn utf8_decode_lossy(b : Bytes) -> String {
  @utf8.decode_lossy(b[:])
}

///|
fn encode_nul_vec(items : Array[String]) -> Bytes {
  let out : Array[Byte] = []
  for s in items {
    let eb = @utf8.encode(s)
    for i = 0; i < eb.length(); i = i + 1 {
      out.push(eb[i])
    }
    out.push(b'\x00')
  }
  Bytes::from_array(out)
}

///|
fn srv_init_pid() -> Int {
  c_srv_init()
}

///|
fn srv_now_ms() -> Int64 {
  c_srv_now_ms()
}

///|
fn srv_random_hex(n : Int) -> String {
  let buf : FixedArray[Byte] = FixedArray::make(n, b'0')
  let got = c_srv_random_hex(buf, n)
  if got <= 0 {
    "00000000"
  } else {
    utf8_decode_lossy(bytes_from_fixed_prefix(buf, got))
  }
}

///|
fn srv_write_stdout(s : String) -> Unit {
  let b = @utf8.encode(s)
  let _ = c_srv_write_fd(1, b, b.length())
}

///|
fn srv_write_stderr(s : String) -> Unit {
  let b = @utf8.encode(s)
  let _ = c_srv_write_fd(2, b, b.length())
}

///|
fn srv_write_fd_bytes(fd : Int, b : Bytes) -> Bool {
  c_srv_write_fd(fd, b, b.length()) == 0
}

///|
fn srv_read_stdin_line() -> String? {
  let chunk : FixedArray[Byte] = FixedArray::make(16384, b'\x00')
  let out_len : FixedArray[Int] = FixedArray::make(1, 0)
  let acc : Array[Byte] = []
  while true {
    let st = c_srv_read_stdin_line_chunk(chunk, 16384, out_len)
    let n = out_len[0]
    for i = 0; i < n; i = i + 1 {
      acc.push(chunk[i])
    }
    if st == 0 {
      if acc.length() == 0 {
        return None
      }
      return Some(utf8_decode_lossy(Bytes::from_array(acc)))
    }
    if st == 1 {
      return Some(utf8_decode_lossy(Bytes::from_array(acc)))
    }
    if st < 0 {
      return None
    }
  }
  None
}

///|
fn srv_tcp_listen(host : String, port : Int) -> Result[(Int, Int), String] {
  let hb = @utf8.encode(host)
  let out_port : FixedArray[Int] = FixedArray::make(1, 0)
  let fd = c_srv_tcp_listen(hb, hb.length(), port, out_port)
  if fd < 0 {
    Err("Failed to listen on \{host}:\{port} (code=\{fd})")
  } else {
    Ok((fd, out_port[0]))
  }
}

///|
fn srv_tcp_accept(listen_fd : Int) -> Int {
  c_srv_tcp_accept(listen_fd)
}

///|
fn srv_tcp_read(fd : Int, buf : FixedArray[Byte], cap : Int) -> Int {
  c_srv_tcp_read(fd, buf, cap)
}

///|
fn srv_tcp_close(fd : Int) -> Unit {
  let _ = c_srv_tcp_close(fd)
}

///|
struct ExecResult {
  exit_code : Int
  stdout : String
  stderr : String
  timed_out : Bool
}

///|
fn srv_exec(
  argv : Array[String],
  cwd? : String = "",
  env? : Array[String] = [],
  clear_env? : Bool = false,
  timeout_ms? : Int64 = 120000L,
  stdout_cap? : Int = 8 * 1024 * 1024,
  stderr_cap? : Int = 1024 * 1024,
) -> Result[ExecResult, String] {
  let argv_blob = encode_nul_vec(argv)
  let cwd_blob = @utf8.encode(cwd)
  let env_blob = encode_nul_vec(env)
  let stdout_buf : FixedArray[Byte] = FixedArray::make(stdout_cap, b'\x00')
  let stderr_buf : FixedArray[Byte] = FixedArray::make(stderr_cap, b'\x00')
  let out_meta : FixedArray[Int64] = FixedArray::make(4, 0L)
  let rc = c_srv_exec(
    argv_blob,
    argv_blob.length(),
    argv.length(),
    cwd_blob,
    cwd_blob.length(),
    env_blob,
    env_blob.length(),
    env.length(),
    if clear_env { 1 } else { 0 },
    timeout_ms,
    stdout_buf,
    stdout_cap,
    stderr_buf,
    stderr_cap,
    out_meta,
  )
  if rc != 0 {
    return Err("exec spawn failed (rc=\{rc})")
  }
  let out_len = out_meta[1].to_int()
  let err_len = out_meta[2].to_int()
  Ok({
    exit_code: out_meta[0].to_int(),
    stdout: utf8_decode_lossy(bytes_from_fixed_prefix(stdout_buf, out_len)),
    stderr: utf8_decode_lossy(bytes_from_fixed_prefix(stderr_buf, err_len)),
    timed_out: out_meta[3] != 0L,
  })
}

///|
fn srv_realpath(p : String) -> String? {
  let pb = @utf8.encode(p)
  let out : FixedArray[Byte] = FixedArray::make(4096, b'\x00')
  let n = c_srv_realpath(pb, pb.length(), out, 4096)
  if n < 0 {
    None
  } else {
    Some(utf8_decode_lossy(bytes_from_fixed_prefix(out, n)))
  }
}

///|
fn srv_getcwd() -> String {
  let out : FixedArray[Byte] = FixedArray::make(4096, b'\x00')
  let n = c_srv_getcwd(out, 4096)
  if n <= 0 {
    "."
  } else {
    utf8_decode_lossy(bytes_from_fixed_prefix(out, n))
  }
}

///|
fn srv_self_exe() -> String? {
  let out : FixedArray[Byte] = FixedArray::make(4096, b'\x00')
  let n = c_srv_self_exe(out, 4096)
  if n <= 0 {
    None
  } else {
    Some(utf8_decode_lossy(bytes_from_fixed_prefix(out, n)))
  }
}

///|
fn srv_path_exists(p : String) -> Bool {
  let pb = @utf8.encode(p)
  c_srv_path_exists(pb, pb.length()) != 0
}

///|
fn srv_is_writable_dir(p : String) -> Bool {
  let pb = @utf8.encode(p)
  c_srv_is_writable_dir(pb, pb.length()) != 0
}

///|
fn srv_mkdir_p(p : String, mode? : Int = 0o755) -> Bool {
  let pb = @utf8.encode(p)
  c_srv_mkdir_p(pb, pb.length(), mode) == 0
}

///|
fn srv_mkdtemp(tmpl : String) -> String? {
  let tb = @utf8.encode(tmpl)
  let out : FixedArray[Byte] = FixedArray::make(4096, b'\x00')
  let n = c_srv_mkdtemp(tb, tb.length(), out, 4096)
  if n <= 0 {
    None
  } else {
    Some(utf8_decode_lossy(bytes_from_fixed_prefix(out, n)))
  }
}

///|
fn srv_write_file_mode(p : String, content : String, mode? : Int = 0o600) -> Bool {
  let pb = @utf8.encode(p)
  let db = @utf8.encode(content)
  c_srv_write_file_mode(pb, pb.length(), db, db.length(), mode) == 0
}

///|
fn srv_rmtree(p : String) -> Unit {
  let pb = @utf8.encode(p)
  let _ = c_srv_rmtree(pb, pb.length())
}
