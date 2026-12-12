///| Native C-FFI bindings to `sandbox_stub.c` and `sqlite_stub.c`.

///|
extern "c" fn ffi_monotonic_ms() -> Int64 = "val_monotonic_ms"

///|
extern "c" fn ffi_monotonic_ns() -> Int64 = "val_monotonic_ns"

///|
extern "c" fn ffi_unix_time_f64() -> Double = "val_unix_time_f64"

///|
extern "c" fn ffi_getuid() -> Int = "val_getuid"

///|
extern "c" fn ffi_getgid() -> Int = "val_getgid"

///|
extern "c" fn ffi_getpid() -> Int = "val_getpid"

///|
#borrow(name_buf, out_buf)
extern "c" fn ffi_getenv(
  name_buf : Bytes,
  name_len : Int,
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "val_getenv"

///|
#borrow(name_buf, val_buf)
extern "c" fn ffi_setenv(
  name_buf : Bytes,
  name_len : Int,
  val_buf : Bytes,
  val_len : Int,
) -> Int = "val_setenv"

///|
#borrow(name_buf)
extern "c" fn ffi_unsetenv(name_buf : Bytes, name_len : Int) -> Int = "val_unsetenv"

///|
#borrow(buf)
extern "c" fn ffi_write_fd(fd : Int, buf : Bytes, len : Int) -> Int = "val_write_fd"

///|
#borrow(out_buf)
extern "c" fn ffi_random_bytes(out_buf : FixedArray[Byte], len : Int) -> Int = "val_random_bytes"

///|
#borrow(out_buf)
extern "c" fn ffi_getcwd(out_buf : FixedArray[Byte], out_cap : Int) -> Int = "val_getcwd"

///|
#borrow(out_buf)
extern "c" fn ffi_self_exe(out_buf : FixedArray[Byte], out_cap : Int) -> Int = "val_self_exe"

///|
#borrow(path_buf)
extern "c" fn ffi_is_dir(path_buf : Bytes, path_len : Int) -> Int = "val_is_dir"

///|
#borrow(path_buf)
extern "c" fn ffi_is_file(path_buf : Bytes, path_len : Int) -> Int = "val_is_file"

///|
#borrow(path_buf)
extern "c" fn ffi_path_exists(path_buf : Bytes, path_len : Int) -> Int = "val_path_exists"

///|
#borrow(path_buf, out_buf)
extern "c" fn ffi_abspath(
  path_buf : Bytes,
  path_len : Int,
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "val_abspath"

///|
#borrow(exe_buf, out_buf)
extern "c" fn ffi_which(
  exe_buf : Bytes,
  exe_len : Int,
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "val_which"

///|
#borrow(prefix_buf, out_buf)
extern "c" fn ffi_mkdtemp(
  prefix_buf : Bytes,
  prefix_len : Int,
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "val_mkdtemp"

///|
#borrow(path_buf)
extern "c" fn ffi_rm_rf(path_buf : Bytes, path_len : Int) -> Int = "val_rm_rf"

///|
#borrow(path_buf)
extern "c" fn ffi_mkdir_p(path_buf : Bytes, path_len : Int) -> Int = "val_mkdir_p"

///|
#borrow(argv_buf, strip_buf)
extern "c" fn ffi_run_proc(
  argv_buf : Bytes,
  argv_len : Int,
  strip_buf : Bytes,
  strip_len : Int,
  use_rlimit : Int,
  rlimit_mem_bytes : Int64,
  rlimit_nproc : Int64,
  timeout_ms : Int,
  max_output_bytes : Int,
) -> Int64 = "val_run_proc"

///|
extern "c" fn ffi_proc_meta(handle : Int64, idx : Int) -> Int64 = "val_proc_meta"

///|
#borrow(out_buf)
extern "c" fn ffi_proc_copy_stdout(
  handle : Int64,
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "val_proc_copy_stdout"

///|
#borrow(out_buf)
extern "c" fn ffi_proc_copy_stderr(
  handle : Int64,
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "val_proc_copy_stderr"

///|
extern "c" fn ffi_proc_free(handle : Int64) -> Unit = "val_proc_free"

///|
extern "c" fn ffi_tcp_listener_start() -> Int64 = "val_tcp_listener_start"

///|
extern "c" fn ffi_tcp_listener_port(handle : Int64) -> Int = "val_tcp_listener_port"

///|
extern "c" fn ffi_tcp_listener_hits(handle : Int64) -> Int = "val_tcp_listener_hits"

///|
extern "c" fn ffi_tcp_listener_stop(handle : Int64) -> Unit = "val_tcp_listener_stop"

///|
#borrow(path_buf)
extern "c" fn ffi_unix_listener_start(path_buf : Bytes, path_len : Int) -> Int = "val_unix_listener_start"

///|
extern "c" fn ffi_close_fd(fd : Int) -> Unit = "val_close_fd"

///|
#borrow(ip_buf)
extern "c" fn ffi_probe_tcp_connect(
  ip_buf : Bytes,
  ip_len : Int,
  port : Int,
  is_v6 : Int,
  timeout_ms : Int,
) -> Int = "val_probe_tcp_connect"

///|
#borrow(ip_buf)
extern "c" fn ffi_probe_udp_sendto(
  ip_buf : Bytes,
  ip_len : Int,
  port : Int,
) -> Int = "val_probe_udp_sendto"

///|
#borrow(path_buf)
extern "c" fn ffi_probe_unix_connect(path_buf : Bytes, path_len : Int) -> Int = "val_probe_unix_connect"

///|
#borrow(path_buf, data_buf)
extern "c" fn ffi_probe_try_write_file(
  path_buf : Bytes,
  path_len : Int,
  data_buf : Bytes,
  data_len : Int,
) -> Int = "val_probe_try_write_file"

///|
#borrow(out_buf)
extern "c" fn ffi_probe_gethostname(
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "val_probe_gethostname"

///|
extern "c" fn ffi_probe_proc_pid_count() -> Int = "val_probe_proc_pid_count"

///|
#borrow(out_buf)
extern "c" fn ffi_probe_list_env_keys(
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "val_probe_list_env_keys"

///|
extern "c" fn ffi_probe_dirty_mem_mb(mb : Int) -> Int = "val_probe_dirty_mem_mb"

///| SQLite3 FFI bindings
#borrow(path_buf)
extern "c" fn ffi_sqlite_open(path_buf : Bytes, path_len : Int) -> Int64 = "val_sqlite_open"

///|
extern "c" fn ffi_sqlite_close(handle : Int64) -> Unit = "val_sqlite_close"

///|
#borrow(ev_buf, ck_buf, ob_buf, st_buf, wid_buf, det_buf)
extern "c" fn ffi_sqlite_audit(
  handle : Int64,
  ev_buf : Bytes,
  ev_len : Int,
  has_ck : Int,
  ck_buf : Bytes,
  ck_len : Int,
  has_ob : Int,
  ob_buf : Bytes,
  ob_len : Int,
  has_st : Int,
  st_buf : Bytes,
  st_len : Int,
  has_wid : Int,
  wid_buf : Bytes,
  wid_len : Int,
  det_buf : Bytes,
  det_len : Int,
  created_at : Double,
) -> Int = "val_sqlite_audit"

///|
#borrow(ob_buf, reason_buf)
extern "c" fn ffi_sqlite_quarantine(
  handle : Int64,
  ob_buf : Bytes,
  ob_len : Int,
  reason_buf : Bytes,
  reason_len : Int,
  created_at : Double,
) -> Int = "val_sqlite_quarantine"

///|
#borrow(ob_buf)
extern "c" fn ffi_sqlite_is_quarantined(
  handle : Int64,
  ob_buf : Bytes,
  ob_len : Int,
) -> Int = "val_sqlite_is_quarantined"

///|
#borrow(target_buf, by_buf, reason_buf)
extern "c" fn ffi_sqlite_supersede(
  handle : Int64,
  target_buf : Bytes,
  target_len : Int,
  by_buf : Bytes,
  by_len : Int,
  reason_buf : Bytes,
  reason_len : Int,
  created_at : Double,
) -> Int = "val_sqlite_supersede"

///|
#borrow(target_buf)
extern "c" fn ffi_sqlite_is_superseded(
  handle : Int64,
  target_buf : Bytes,
  target_len : Int,
) -> Int = "val_sqlite_is_superseded"

///|
#borrow(ck_buf, ob_buf, meth_buf, spec_buf, st_buf, wid_buf, wsig_buf, rec_buf, att_buf)
extern "c" fn ffi_sqlite_store_entry(
  handle : Int64,
  ck_buf : Bytes,
  ck_len : Int,
  ob_buf : Bytes,
  ob_len : Int,
  meth_buf : Bytes,
  meth_len : Int,
  spec_buf : Bytes,
  spec_len : Int,
  st_buf : Bytes,
  st_len : Int,
  wid_buf : Bytes,
  wid_len : Int,
  wsig_buf : Bytes,
  wsig_len : Int,
  rec_buf : Bytes,
  rec_len : Int,
  has_att : Int,
  att_buf : Bytes,
  att_len : Int,
  created_at : Double,
) -> Int = "val_sqlite_store_entry"

///|
#borrow(ck_buf)
extern "c" fn ffi_sqlite_delete_entry(
  handle : Int64,
  ck_buf : Bytes,
  ck_len : Int,
) -> Int = "val_sqlite_delete_entry"

///|
#borrow(ck_buf, sig_buf)
extern "c" fn ffi_sqlite_tamper_writer_sig(
  handle : Int64,
  ck_buf : Bytes,
  ck_len : Int,
  sig_buf : Bytes,
  sig_len : Int,
) -> Int = "val_sqlite_tamper_writer_sig"

///|
#borrow(ck_buf)
extern "c" fn ffi_sqlite_get_entry(
  handle : Int64,
  ck_buf : Bytes,
  ck_len : Int,
) -> Int64 = "val_sqlite_get_entry"

///|
extern "c" fn ffi_sqlite_row_col_len(row_handle : Int64, col : Int) -> Int = "val_sqlite_row_col_len"

///|
#borrow(out_buf)
extern "c" fn ffi_sqlite_row_col_copy(
  row_handle : Int64,
  col : Int,
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "val_sqlite_row_col_copy"

///|
extern "c" fn ffi_sqlite_row_free(row_handle : Int64) -> Unit = "val_sqlite_row_free"

///| ==================== MoonBit Helper Wrappers ====================

///|
fn decode_buf_utf8(buf : FixedArray[Byte], n : Int) -> String {
  if n <= 0 {
    return ""
  }
  let b = Bytes::makei(n, fn(i) { buf[i] })
  @utf8.decode_lossy(b)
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
fn host_getenv_opt(name : String) -> String? {
  let nb = @utf8.encode(name)
  let out = FixedArray::make(65536, b'\x00')
  let n = ffi_getenv(nb, nb.length(), out, 65536)
  if n < 0 {
    None
  } else {
    Some(decode_buf_utf8(out, n))
  }
}

///|
fn host_getenv(name : String) -> String {
  host_getenv_opt(name).unwrap_or("")
}

///|
fn host_setenv(name : String, val : String) -> Unit {
  let nb = @utf8.encode(name)
  let vb = @utf8.encode(val)
  ignore(ffi_setenv(nb, nb.length(), vb, vb.length()))
}

///|
fn host_unsetenv(name : String) -> Unit {
  let nb = @utf8.encode(name)
  ignore(ffi_unsetenv(nb, nb.length()))
}

///|
/// Toolchain root for a `moon` binary path: `/x/bin/moon` maps to `/x`.
/// Returns an empty string when the path has no `/bin/moon` suffix.
fn moon_home_from_moon_bin(moon_bin : String) -> String {
  let suffix = "/bin/moon"
  if moon_bin.length() > suffix.length() && moon_bin.has_suffix(suffix) {
    str_slice(moon_bin, 0, moon_bin.length() - suffix.length())
  } else {
    ""
  }
}

///|
/// Resolve the host MoonBit toolchain root that the sandbox binds to
/// `/opt/moon`. Resolution mirrors the wrapper: an explicit `MOON_HOME`
/// wins, then the `moon` binary found on `PATH` (canonicalized, so a
/// `~/.local/bin/moon` symlink resolves to its real toolchain root), then
/// the conventional `$HOME/.moon`. Only the toolchain root itself is ever
/// bound, never `$HOME` or `~/.local` as a whole.
fn host_default_moon_home() -> String {
  let env_home = host_getenv("MOON_HOME")
  if env_home.length() > 0 && host_is_file(env_home + "/bin/moon") {
    return host_abspath(env_home)
  }
  match host_which("moon") {
    Some(moon_bin) => {
      let root = moon_home_from_moon_bin(host_abspath(moon_bin))
      if root.length() > 0 && host_is_file(root + "/bin/moon") {
        return root
      }
    }
    None => ()
  }
  let home = host_getenv("HOME")
  if home.length() > 0 {
    home + "/.moon"
  } else {
    "/opt/moon"
  }
}

///|
fn host_stdout_line(s : String) -> Unit {
  let b = @utf8.encode(s + "\n")
  ignore(ffi_write_fd(1, b, b.length()))
}

///|
fn host_stderr_line(s : String) -> Unit {
  let b = @utf8.encode(s + "\n")
  ignore(ffi_write_fd(2, b, b.length()))
}

///|
fn host_random_bytes(len : Int) -> Bytes {
  let buf = FixedArray::make(len, b'\x00')
  let n = ffi_random_bytes(buf, len)
  if n != len {
    abort("failed to read /dev/urandom")
  }
  Bytes::makei(len, fn(i) { buf[i] })
}

///|
fn host_getcwd() -> String {
  let out = FixedArray::make(4096, b'\x00')
  let n = ffi_getcwd(out, 4096)
  if n <= 0 {
    "."
  } else {
    decode_buf_utf8(out, n)
  }
}

///|
fn host_self_exe() -> String {
  let out = FixedArray::make(4096, b'\x00')
  let n = ffi_self_exe(out, 4096)
  if n <= 0 {
    ""
  } else {
    decode_buf_utf8(out, n)
  }
}

///|
fn host_is_dir(path : String) -> Bool {
  let pb = @utf8.encode(path)
  ffi_is_dir(pb, pb.length()) != 0
}

///|
fn host_is_file(path : String) -> Bool {
  let pb = @utf8.encode(path)
  ffi_is_file(pb, pb.length()) != 0
}

///|
fn host_path_exists(path : String) -> Bool {
  let pb = @utf8.encode(path)
  ffi_path_exists(pb, pb.length()) != 0
}

///|
fn host_abspath(path : String) -> String {
  if path.length() == 0 {
    return ""
  }
  let pb = @utf8.encode(path)
  let out = FixedArray::make(4096, b'\x00')
  let n = ffi_abspath(pb, pb.length(), out, 4096)
  if n <= 0 {
    path
  } else {
    decode_buf_utf8(out, n)
  }
}

///|
fn host_which(exe : String) -> String? {
  let eb = @utf8.encode(exe)
  let out = FixedArray::make(4096, b'\x00')
  let n = ffi_which(eb, eb.length(), out, 4096)
  if n <= 0 {
    None
  } else {
    Some(decode_buf_utf8(out, n))
  }
}

///|
fn host_mkdtemp(prefix : String) -> String? {
  let pb = @utf8.encode(prefix)
  let out = FixedArray::make(4096, b'\x00')
  let n = ffi_mkdtemp(pb, pb.length(), out, 4096)
  if n <= 0 {
    None
  } else {
    Some(decode_buf_utf8(out, n))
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
fn host_mkdir_p(path : String) -> Bool {
  let pb = @utf8.encode(path)
  ffi_mkdir_p(pb, pb.length()) == 0
}

///|
struct ProcOutcome {
  exit_code : Int?
  timed_out : Bool
  stdout : String
  stderr : String
  stdout_truncated : Bool
  stderr_truncated : Bool
  duration_ms : Int
  rlimit_failed : Bool
  enforced_mem_mb : Int
  enforced_tasks_max : Int
}

///|
fn host_run_proc(
  argv : Array[String],
  strip_env_prefix? : String = "",
  use_rlimit? : Bool = false,
  rlimit_mem_bytes? : Int64 = 0L,
  rlimit_nproc? : Int64 = 512L,
  timeout_ms? : Int = 60000,
  max_output_bytes? : Int = 4194304,
) -> Result[ProcOutcome, String] {
  let argv_b = pack_nul_strings(argv)
  let strip_b = @utf8.encode(strip_env_prefix)
  let h = ffi_run_proc(
    argv_b,
    argv_b.length(),
    strip_b,
    strip_b.length(),
    if use_rlimit { 1 } else { 0 },
    rlimit_mem_bytes,
    rlimit_nproc,
    timeout_ms,
    max_output_bytes,
  )
  if h == 0L {
    return Err("failed to spawn subprocess")
  }
  let raw_exit = ffi_proc_meta(h, 0)
  let timed_out = ffi_proc_meta(h, 1) != 0L
  let stdout_truncated = ffi_proc_meta(h, 2) != 0L
  let stderr_truncated = ffi_proc_meta(h, 3) != 0L
  let duration_ms = ffi_proc_meta(h, 4).to_int()
  let rlimit_failed = ffi_proc_meta(h, 5) != 0L
  let enforced_mem_mb = ffi_proc_meta(h, 6).to_int()
  let enforced_tasks_max = ffi_proc_meta(h, 7).to_int()
  let out_len = ffi_proc_meta(h, 8).to_int()
  let err_len = ffi_proc_meta(h, 9).to_int()

  let stdout_str = if out_len > 0 {
    let obuf = FixedArray::make(out_len, b'\x00')
    let n = ffi_proc_copy_stdout(h, obuf, out_len)
    decode_buf_utf8(obuf, n)
  } else {
    ""
  }
  let stderr_str = if err_len > 0 {
    let ebuf = FixedArray::make(err_len, b'\x00')
    let n = ffi_proc_copy_stderr(h, ebuf, err_len)
    decode_buf_utf8(ebuf, n)
  } else {
    ""
  }
  ffi_proc_free(h)

  let exit_code : Int? = if timed_out || raw_exit == -999999L {
    None
  } else {
    Some(raw_exit.to_int())
  }
  Ok({
    exit_code,
    timed_out,
    stdout: stdout_str,
    stderr: stderr_str,
    stdout_truncated,
    stderr_truncated,
    duration_ms,
    rlimit_failed,
    enforced_mem_mb,
    enforced_tasks_max,
  })
}

///|
fn bytes_to_hex(data : Bytes) -> String {
  let digits = "0123456789abcdef"
  let buf = StringBuilder()
  for i = 0; i < data.length(); i = i + 1 {
    let b = data[i].to_int()
    buf.write_char(digits.code_unit_at((b >> 4) & 0x0f).to_int().unsafe_to_char())
    buf.write_char(digits.code_unit_at(b & 0x0f).to_int().unsafe_to_char())
  }
  buf.to_string()
}

///|
fn hex_nibble(c : Int) -> Int {
  if c >= 48 && c <= 57 {
    c - 48
  } else if c >= 97 && c <= 102 {
    c - 97 + 10
  } else if c >= 65 && c <= 70 {
    c - 65 + 10
  } else {
    -1
  }
}

///|
fn hex_to_bytes(hex : String) -> Result[Bytes, String] {
  if hex.length() % 2 != 0 {
    return Err("odd hex length")
  }
  let n = hex.length() / 2
  let arr = FixedArray::make(n, b'\x00')
  for i = 0; i < n; i = i + 1 {
    let hi = hex_nibble(hex.code_unit_at(i * 2).to_int())
    let lo = hex_nibble(hex.code_unit_at(i * 2 + 1).to_int())
    if hi < 0 || lo < 0 {
      return Err("invalid hex character")
    }
    arr[i] = ((hi << 4) | lo).to_byte()
  }
  Ok(Bytes::makei(n, fn(i) { arr[i] }))
}

///|
fn trim_ws(s : String) -> String {
  let mut start = 0
  let mut end_excl = s.length()
  while start < end_excl {
    let c = s.code_unit_at(start).to_int()
    if c == 32 || c == 9 || c == 13 || c == 10 {
      start = start + 1
    } else {
      break
    }
  }
  while end_excl > start {
    let c = s.code_unit_at(end_excl - 1).to_int()
    if c == 32 || c == 9 || c == 13 || c == 10 {
      end_excl = end_excl - 1
    } else {
      break
    }
  }
  let buf = StringBuilder()
  for i = start; i < end_excl; i = i + 1 {
    buf.write_char(s.code_unit_at(i).to_int().unsafe_to_char())
  }
  buf.to_string()
}

///|
fn str_slice(s : String, start : Int, end_excl : Int) -> String {
  let buf = StringBuilder()
  let s0 = if start < 0 { 0 } else { start }
  let e0 = if end_excl > s.length() { s.length() } else { end_excl }
  for i = s0; i < e0; i = i + 1 {
    buf.write_char(s.code_unit_at(i).to_int().unsafe_to_char())
  }
  buf.to_string()
}

///|
fn parse_int_strict(s : String) -> Int? {
  let t = trim_ws(s)
  if t.length() == 0 {
    return None
  }
  let mut i = 0
  let mut neg = false
  if t.code_unit_at(0).to_int() == 45 {
    neg = true
    i = 1
  }
  if i >= t.length() {
    return None
  }
  let mut val = 0
  while i < t.length() {
    let c = t.code_unit_at(i).to_int()
    if c < 48 || c > 57 {
      return None
    }
    val = val * 10 + (c - 48)
    i = i + 1
  }
  Some(if neg { -val } else { val })
}

///|
fn opt_int_str(v : Int?) -> String {
  match v {
    Some(n) => n.to_string()
    None => "none"
  }
}

///|
fn read_text_file(path : String) -> Result[String, String] {
  let content = @fs.read_file_to_string(path) catch {
    _ => return Err("failed to read " + path)
  }
  Ok(content)
}

///|
fn write_text_file(path : String, content : String) -> Result[Unit, String] {
  @fs.write_string_to_file(path, content) catch {
    _ => return Err("failed to write " + path)
  }
  Ok(())
}
