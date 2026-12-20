///|
/// Native POSIX FFI wrappers, filesystem/path helpers, and safe subprocess execution.

///|
extern "C" fn c_now_ms() -> Int64 = "mbt_cli_now_ms"

///|
extern "C" fn c_now_ns() -> Int64 = "mbt_cli_now_ns"

///|
extern "C" fn c_getuid() -> Int = "mbt_cli_getuid"

///|
extern "C" fn c_getgid() -> Int = "mbt_cli_getgid"

///|
extern "C" fn c_getpid() -> Int = "mbt_cli_getpid"

///|
extern "C" fn c_exit(code : Int) -> Unit = "mbt_cli_exit"

///|
#borrow(buf)
extern "C" fn c_write_stdout(buf : Bytes, len : Int) -> Int = "mbt_cli_write_stdout"

///|
#borrow(buf)
extern "C" fn c_write_stderr(buf : Bytes, len : Int) -> Int = "mbt_cli_write_stderr"

///|
#borrow(path)
extern "C" fn c_mkdir_p(path : Bytes) -> Int = "mbt_cli_mkdir_p"

///|
#borrow(path)
extern "C" fn c_rmtree(path : Bytes) -> Int = "mbt_cli_rmtree"

///|
#borrow(path)
extern "C" fn c_lstat_kind(path : Bytes) -> Int = "mbt_cli_lstat_kind"

///|
#borrow(path)
extern "C" fn c_is_exec(path : Bytes) -> Int = "mbt_cli_is_exec"

///|
#borrow(path)
extern "C" fn c_is_exec_follow(path : Bytes) -> Int = "mbt_cli_is_exec_follow"

///|
#borrow(path)
extern "C" fn c_is_owned_exec_file(path : Bytes) -> Int = "mbt_cli_is_owned_exec_file"

///|
#borrow(path)
extern "C" fn c_is_writable_dir(path : Bytes) -> Int = "mbt_cli_is_writable_dir"

///|
#borrow(path)
extern "C" fn c_chmod(path : Bytes, mode : Int) -> Int = "mbt_cli_chmod"

///|
#borrow(path, out_buf)
extern "C" fn c_readlink(
  path : Bytes,
  out_buf : FixedArray[Byte],
  cap : Int,
) -> Int = "mbt_cli_readlink"

///|
#borrow(target, linkpath)
extern "C" fn c_symlink(target : Bytes, linkpath : Bytes) -> Int = "mbt_cli_symlink"

///|
#borrow(path)
extern "C" fn c_unlink(path : Bytes) -> Int = "mbt_cli_unlink"

///|
#borrow(src, dst)
extern "C" fn c_rename(src : Bytes, dst : Bytes) -> Int = "mbt_cli_rename"

///|
#borrow(path, out_buf)
extern "C" fn c_realpath(
  path : Bytes,
  out_buf : FixedArray[Byte],
  cap : Int,
) -> Int = "mbt_cli_realpath"

///|
#borrow(dir, prefix, out_buf)
extern "C" fn c_mkdtemp(
  dir : Bytes,
  prefix : Bytes,
  out_buf : FixedArray[Byte],
  cap : Int,
) -> Int = "mbt_cli_mkdtemp"

///|
#borrow(path, data)
extern "C" fn c_write_atomic(path : Bytes, data : Bytes, len : Int) -> Int = "mbt_cli_write_atomic"

///|
#borrow(path, data)
extern "C" fn c_append_file(path : Bytes, data : Bytes, len : Int) -> Int = "mbt_cli_append_file"

///|
#borrow(name, out_buf)
extern "C" fn c_which(
  name : Bytes,
  out_buf : FixedArray[Byte],
  cap : Int,
) -> Int = "mbt_cli_which"

///|
#borrow(out)
extern "C" fn c_get_rlimits(out : FixedArray[Int64]) -> Int = "mbt_cli_get_rlimits"

///|
#borrow(path)
extern "C" fn c_file_size(path : Bytes) -> Int64 = "mbt_cli_file_size"

///|
#borrow(path, out_buf)
extern "C" fn c_read_file(
  path : Bytes,
  out_buf : FixedArray[Byte],
  cap : Int,
) -> Int = "mbt_cli_read_file"

///|
#borrow(argv_blob, cwd_blob, env_blob, stdin_blob, stdout_buf, stderr_buf, out_meta)
extern "C" fn c_exec(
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
  rlimit_as_bytes : Int64,
  rlimit_nproc : Int64,
  stdout_buf : FixedArray[Byte],
  stdout_cap : Int,
  stderr_buf : FixedArray[Byte],
  stderr_cap : Int,
  out_meta : FixedArray[Int64],
) -> Int = "mbt_cli_exec"

///|
fn cstr(s : String) -> Bytes {
  let encoded = @utf8.encode(s)
  let buf : Array[Byte] = Array(capacity=encoded.length() + 1)
  for b in encoded {
    buf.push(b)
  }
  buf.push(b'\x00')
  Bytes::from_array(buf)
}

///|
fn nul_joined(items : Array[String]) -> Bytes {
  let buf : Array[Byte] = []
  for item in items {
    let encoded = @utf8.encode(item)
    for b in encoded {
      buf.push(b)
    }
    buf.push(b'\x00')
  }
  if buf.is_empty() {
    buf.push(b'\x00')
  }
  Bytes::from_array(buf)
}

///|
fn fixed_to_bytes(buf : FixedArray[Byte], len : Int) -> Bytes {
  if len <= 0 {
    return Bytes::make(0, b'\x00')
  }
  let arr : Array[Byte] = Array::make(len, b'\x00')
  for i in 0..<len {
    arr[i] = buf[i]
  }
  Bytes::from_array(arr)
}

///|
fn fixed_to_str(buf : FixedArray[Byte], len : Int) -> String {
  if len <= 0 {
    return ""
  }
  let bytes = fixed_to_bytes(buf, len)
  @utf8.decode_lossy(bytes[:])
}

///|
pub fn now_ms() -> Int64 {
  c_now_ms()
}

///|
pub fn now_ns() -> Int64 {
  c_now_ns()
}

///|
pub fn get_uid() -> Int {
  c_getuid()
}

///|
pub fn get_gid() -> Int {
  c_getgid()
}

///|
pub fn get_pid() -> Int {
  c_getpid()
}

///|
pub fn sys_exit(code : Int) -> Unit {
  c_exit(code)
}

///|
pub fn write_stdout(s : String) -> Unit {
  let b = @utf8.encode(s)
  ignore(c_write_stdout(b, b.length()))
}

///|
pub fn write_stderr(s : String) -> Unit {
  let b = @utf8.encode(s)
  ignore(c_write_stderr(b, b.length()))
}

///|
pub fn get_env_opt(key : String) -> String? {
  @env.get_env_vars().get(key)
}

///|
pub fn get_env_or(key : String, fallback : String) -> String {
  match get_env_opt(key) {
    Some(v) => v
    None => fallback
  }
}

///|
pub fn home_dir() -> String {
  get_env_or("HOME", "/tmp")
}

///|
pub fn mkdir_p(path : String) -> Bool {
  c_mkdir_p(cstr(path)) == 0
}

///|
pub fn rmtree(path : String) -> Bool {
  c_rmtree(cstr(path)) == 0
}

///|
/// 0 = missing, 1 = reg, 2 = dir, 3 = symlink, 4 = other
pub fn lstat_kind(path : String) -> Int {
  c_lstat_kind(cstr(path))
}

///|
pub fn is_symlink(path : String) -> Bool {
  lstat_kind(path) == 3
}

///|
pub fn is_reg_file_no_follow(path : String) -> Bool {
  lstat_kind(path) == 1
}

///|
pub fn is_dir_no_follow(path : String) -> Bool {
  lstat_kind(path) == 2
}

///|
pub fn path_exists_any(path : String) -> Bool {
  lstat_kind(path) != 0 || @fs.path_exists(path)
}

///|
pub fn is_file_follow(path : String) -> Bool {
  try @fs.is_file(path) catch {
    _ => false
  }
}

///|
pub fn is_dir_follow(path : String) -> Bool {
  try @fs.is_dir(path) catch {
    _ => false
  }
}

///|
pub fn is_exec_file(path : String) -> Bool {
  c_is_exec(cstr(path)) != 0
}

///|
fn is_executable_file(path : String) -> Bool {
  !path.is_empty() && c_is_exec_follow(cstr(path)) != 0
}

///|
fn is_owned_exec_file(path : String) -> Bool {
  !path.is_empty() && c_is_owned_exec_file(cstr(path)) != 0
}

///|
pub fn chmod_path(path : String, mode : Int) -> Bool {
  c_chmod(cstr(path), mode) == 0
}

///|
pub fn readlink_path(path : String) -> String? {
  let buf : FixedArray[Byte] = FixedArray::make(4096, b'\x00')
  let n = c_readlink(cstr(path), buf, 4096)
  if n < 0 {
    None
  } else {
    Some(fixed_to_str(buf, n))
  }
}

///|
pub fn create_symlink(target : String, linkpath : String) -> Bool {
  c_symlink(cstr(target), cstr(linkpath)) == 0
}

///|
pub fn unlink_path(path : String) -> Bool {
  c_unlink(cstr(path)) == 0
}

///|
pub fn rename_path(src : String, dst : String) -> Bool {
  c_rename(cstr(src), cstr(dst)) == 0
}

///|
pub fn realpath_or(path : String) -> String {
  let buf : FixedArray[Byte] = FixedArray::make(4096, b'\x00')
  let n = c_realpath(cstr(path), buf, 4096)
  if n <= 0 {
    path
  } else {
    fixed_to_str(buf, n)
  }
}

///|
pub fn mkdtemp(base_dir : String, prefix : String) -> Result[String, String] {
  ignore(mkdir_p(base_dir))
  let buf : FixedArray[Byte] = FixedArray::make(4096, b'\x00')
  let n = c_mkdtemp(cstr(base_dir), cstr(prefix), buf, 4096)
  if n <= 0 {
    Err("mkdtemp failed in \{base_dir} with prefix \{prefix}")
  } else {
    Ok(fixed_to_str(buf, n))
  }
}

///|
fn is_writable_dir(path : String) -> Bool {
  !path.is_empty() && c_is_writable_dir(cstr(path)) != 0
}

///|
fn scratch_tmp_root_for(
  tmpdir_opt : String?,
  default_scratch : String,
) -> String {
  match tmpdir_opt {
    Some(d) => if is_writable_dir(d) { d } else { "/tmp" }
    None => if is_writable_dir(default_scratch) { default_scratch } else { "/tmp" }
  }
}

///|
pub fn scratch_tmp_root() -> String {
  scratch_tmp_root_for(get_env_opt("TMPDIR"), "/mnt/ai-scratch")
}

///|
pub fn which_bin(name : String) -> String? {
  let buf : FixedArray[Byte] = FixedArray::make(4096, b'\x00')
  let n = c_which(cstr(name), buf, 4096)
  if n <= 0 {
    None
  } else {
    Some(fixed_to_str(buf, n))
  }
}

///|
pub fn get_hard_rlimits() -> Result[(Int64, Int64), String] {
  let out : FixedArray[Int64] = FixedArray::make(2, 0L)
  if c_get_rlimits(out) != 0 {
    Err("getrlimit failed")
  } else {
    Ok((out[0], out[1]))
  }
}

///|
pub fn read_file_bytes(path : String) -> Result[Bytes, String] {
  let sz = c_file_size(cstr(path))
  if sz < 0L {
    return Err("failed to stat file: \{path}")
  }
  if sz == 0L {
    return Ok(Bytes::make(0, b'\x00'))
  }
  if sz > 64L * 1024L * 1024L {
    return Err("file too large (>64MiB): \{path}")
  }
  let cap = sz.to_int()
  let buf : FixedArray[Byte] = FixedArray::make(cap, b'\x00')
  let n = c_read_file(cstr(path), buf, cap)
  if n < 0 {
    Err("failed to read file: \{path}")
  } else {
    Ok(fixed_to_bytes(buf, n))
  }
}

///|
pub fn read_file_str(path : String) -> Result[String, String] {
  match read_file_bytes(path) {
    Ok(b) => Ok(@utf8.decode_lossy(b[:]))
    Err(e) => Err(e)
  }
}

///|
pub fn write_file_bytes_atomic(path : String, data : Bytes) -> Result[Unit, String] {
  if c_write_atomic(cstr(path), data, data.length()) == 0 {
    Ok(())
  } else {
    Err("atomic write failed: \{path}")
  }
}

///|
pub fn write_file_str_atomic(path : String, text : String) -> Result[Unit, String] {
  write_file_bytes_atomic(path, @utf8.encode(text))
}

///|
pub fn append_file_str(path : String, text : String) -> Result[Unit, String] {
  let b = @utf8.encode(text)
  if c_append_file(cstr(path), b, b.length()) == 0 {
    Ok(())
  } else {
    Err("append write failed: \{path}")
  }
}

///|
/// Lexicographic (UTF-16 code unit / ASCII) comparator — NOT shortlex!
/// MoonBit 1.0 RC1 `String::compare` is length-first shortlex; canonical JSON
/// and deterministic digests require strict lexicographic ordering matching Python `sort_keys=True`.
pub fn lex_compare(a : String, b : String) -> Int {
  let na = a.length()
  let nb = b.length()
  let lim = if na < nb { na } else { nb }
  for i = 0; i < lim; i = i + 1 {
    let ca = a[i].to_int()
    let cb = b[i].to_int()
    if ca != cb {
      return if ca < cb { -1 } else { 1 }
    }
  }
  if na < nb {
    -1
  } else if na > nb {
    1
  } else {
    0
  }
}

///|
pub fn sort_strings_lex(arr : Array[String]) -> Unit {
  arr.sort_by(lex_compare)
}

///|
pub fn list_dir_sorted(dir : String) -> Array[String] {
  let raw = try @fs.read_dir(dir) catch {
    _ => []
  }
  let items : Array[String] = []
  for x in raw {
    items.push(x)
  }
  sort_strings_lex(items)
  items
}

///|
pub struct ExecResult {
  exit_code : Int
  timed_out : Bool
  stdout : String
  stderr : String
  stdout_truncated : Bool
  stderr_truncated : Bool
}

///|
pub fn exec_cmd(
  argv : Array[String],
  cwd? : String? = None,
  env? : Map[String, String] = Map([]),
  stdin_bytes? : Bytes = Bytes::make(0, b'\x00'),
  timeout_ms? : Int64 = 120000L,
  rlimit_as_bytes? : Int64 = 0L,
  rlimit_nproc? : Int64 = 0L,
  max_output_bytes? : Int = 2097152,
) -> Result[ExecResult, String] {
  if argv.is_empty() {
    return Err("exec_cmd: empty argv")
  }
  let argv_blob = nul_joined(argv)
  let (cwd_blob, cwd_len) = match cwd {
    Some(d) => {
      let b = cstr(d)
      (b, b.length())
    }
    None => (Bytes::from_array([b'\x00']), 0)
  }
  let env_items : Array[String] = []
  env.each((k, v) => env_items.push("\{k}=\{v}"))
  let env_blob = nul_joined(env_items)
  let cap = if max_output_bytes < 4096 { 4096 } else { max_output_bytes }
  let stdout_buf : FixedArray[Byte] = FixedArray::make(cap, b'\x00')
  let stderr_buf : FixedArray[Byte] = FixedArray::make(cap, b'\x00')
  let meta : FixedArray[Int64] = FixedArray::make(6, 0L)
  let rc = c_exec(
    argv_blob,
    argv_blob.length(),
    argv.length(),
    cwd_blob,
    cwd_len,
    env_blob,
    env_blob.length(),
    env_items.length(),
    stdin_bytes,
    stdin_bytes.length(),
    timeout_ms,
    rlimit_as_bytes,
    rlimit_nproc,
    stdout_buf,
    cap,
    stderr_buf,
    cap,
    meta,
  )
  if rc != 0 {
    return Err("c_exec failed with internal code \{rc} for \{argv[0]}")
  }
  Ok({
    exit_code: meta[0].to_int(),
    timed_out: meta[1] != 0L,
    stdout: fixed_to_str(stdout_buf, meta[2].to_int()),
    stderr: fixed_to_str(stderr_buf, meta[3].to_int()),
    stdout_truncated: meta[4] != 0L,
    stderr_truncated: meta[5] != 0L,
  })
}

///|
/// Path manipulation helpers
pub fn path_join(a : String, b : String) -> String {
  if b.has_prefix("/") {
    return b
  }
  if a.is_empty() || a == "." {
    return b
  }
  if a.has_suffix("/") {
    a + b
  } else {
    a + "/" + b
  }
}

///|
pub fn path_parent(p : String) -> String {
  let clean = strip_trailing_slashes(p)
  let mut last_slash = -1
  for i = 0; i < clean.length(); i = i + 1 {
    if clean[i] == '/' {
      last_slash = i
    }
  }
  if last_slash < 0 {
    "."
  } else if last_slash == 0 {
    "/"
  } else {
    substr(clean, 0, last_slash)
  }
}

///|
pub fn path_basename(p : String) -> String {
  let clean = strip_trailing_slashes(p)
  let mut last_slash = -1
  for i = 0; i < clean.length(); i = i + 1 {
    if clean[i] == '/' {
      last_slash = i
    }
  }
  if last_slash < 0 {
    clean
  } else {
    substr(clean, last_slash + 1, clean.length())
  }
}

///|
pub fn path_stem(p : String) -> String {
  let base = path_basename(p)
  let mut dot = -1
  for i = base.length() - 1; i >= 0; i = i - 1 {
    if base[i] == '.' {
      dot = i
      break
    }
  }
  if dot <= 0 {
    base
  } else {
    substr(base, 0, dot)
  }
}

///|
pub fn strip_trailing_slashes(p : String) -> String {
  let mut end = p.length()
  while end > 1 && p[end - 1] == '/' {
    end = end - 1
  }
  substr(p, 0, end)
}

///|
pub fn path_relative_to(full : String, root : String) -> String? {
  let r = strip_trailing_slashes(root)
  if full == r {
    return Some(".")
  }
  let prefix = if r == "/" { "/" } else { r + "/" }
  if full.has_prefix(prefix) {
    Some(substr(full, prefix.length(), full.length()))
  } else {
    None
  }
}

///|
pub fn substr(s : String, start : Int, end : Int) -> String {
  let st = if start < 0 { 0 } else if start > s.length() { s.length() } else { start }
  let en = if end < st { st } else if end > s.length() { s.length() } else { end }
  let buf = StringBuilder(capacity=en - st)
  for i = st; i < en; i = i + 1 {
    buf.write_char(s[i].to_int().unsafe_to_char())
  }
  buf.to_string()
}

///|
pub fn split_lines(s : String) -> Array[String] {
  let out : Array[String] = []
  let mut start = 0
  let n = s.length()
  for i = 0; i < n; i = i + 1 {
    if s[i] == '\n' {
      let end = if i > start && s[i - 1] == '\r' { i - 1 } else { i }
      out.push(substr(s, start, end))
      start = i + 1
    }
  }
  if start < n {
    let end = if n > start && s[n - 1] == '\r' { n - 1 } else { n }
    out.push(substr(s, start, end))
  }
  out
}

///|
pub fn split_char(s : String, sep : Char) -> Array[String] {
  let out : Array[String] = []
  let sep_u = sep.to_int().to_uint16()
  let mut start = 0
  let n = s.length()
  for i = 0; i < n; i = i + 1 {
    if s[i] == sep_u {
      out.push(substr(s, start, i))
      start = i + 1
    }
  }
  out.push(substr(s, start, n))
  out
}

///|
pub fn str_find(haystack : String, needle : String, start? : Int = 0) -> Int {
  let n = haystack.length()
  let m = needle.length()
  if m == 0 {
    return if start <= n { start } else { -1 }
  }
  let st = if start < 0 { 0 } else { start }
  if st + m > n {
    return -1
  }
  for i = st; i <= n - m; i = i + 1 {
    let mut ok = true
    for j = 0; j < m; j = j + 1 {
      if haystack[i + j] != needle[j] {
        ok = false
        break
      }
    }
    if ok {
      return i
    }
  }
  -1
}

///|
pub fn str_replace_all(s : String, old : String, repl : String) -> String {
  if old.is_empty() {
    return s
  }
  let buf = StringBuilder(capacity=s.length())
  let mut pos = 0
  while pos < s.length() {
    let idx = str_find(s, old, start=pos)
    if idx < 0 {
      buf.write_string(substr(s, pos, s.length()))
      break
    }
    buf.write_string(substr(s, pos, idx))
    buf.write_string(repl)
    pos = idx + old.length()
  }
  buf.to_string()
}

///|
pub fn str_replace_first(s : String, old : String, repl : String) -> String {
  let idx = str_find(s, old)
  if idx < 0 {
    s
  } else {
    substr(s, 0, idx) + repl + substr(s, idx + old.length(), s.length())
  }
}

///|
pub fn ascii_lower(s : String) -> String {
  let buf = StringBuilder(capacity=s.length())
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
pub fn is_ascii_alpha(c : Int) -> Bool {
  (c >= 65 && c <= 90) || (c >= 97 && c <= 122)
}

///|
pub fn is_ascii_digit(c : Int) -> Bool {
  c >= 48 && c <= 57
}

///|
pub fn is_ascii_alnum(c : Int) -> Bool {
  is_ascii_alpha(c) || is_ascii_digit(c)
}

///|
pub fn is_ident_start(c : Int) -> Bool {
  is_ascii_alpha(c) || c == 95
}

///|
pub fn is_ident_char(c : Int) -> Bool {
  is_ascii_alnum(c) || c == 95
}

///|
pub fn is_ws(c : Int) -> Bool {
  c == 32 || c == 9 || c == 10 || c == 13
}

///|
pub fn collapse_ws(s : String) -> String {
  let buf = StringBuilder(capacity=s.length())
  let mut in_ws = true
  for i = 0; i < s.length(); i = i + 1 {
    let c = s[i].to_int()
    if is_ws(c) {
      if !in_ws {
        buf.write_char(' ')
        in_ws = true
      }
    } else {
      buf.write_char(c.unsafe_to_char())
      in_ws = false
    }
  }
  let res = buf.to_string()
  if res.has_suffix(" ") {
    substr(res, 0, res.length() - 1)
  } else {
    res
  }
}

///|
pub fn parse_int64_opt(s : String) -> Int64? {
  let t = s.trim().to_owned()
  if t.is_empty() {
    return None
  }
  let mut sign = 1L
  let mut i = 0
  if t[0] == '-' {
    sign = -1L
    i = 1
  } else if t[0] == '+' {
    i = 1
  }
  if i >= t.length() {
    return None
  }
  let mut acc = 0L
  while i < t.length() {
    let c = t[i].to_int()
    if c < 48 || c > 57 {
      return None
    }
    acc = acc * 10L + (c - 48).to_int64()
    i = i + 1
  }
  Some(acc * sign)
}

///|
pub fn parse_int_opt(s : String) -> Int? {
  let t = s.trim().to_owned()
  if t.is_empty() {
    return None
  }
  let mut sign = 1
  let mut i = 0
  if t[0] == '-' {
    sign = -1
    i = 1
  } else if t[0] == '+' {
    i = 1
  }
  if i >= t.length() {
    return None
  }
  let mut acc = 0
  while i < t.length() {
    let c = t[i].to_int()
    if c < 48 || c > 57 {
      return None
    }
    acc = acc * 10 + (c - 48)
    i = i + 1
  }
  Some(acc * sign)
}

///|
pub fn safe_filename_id(id : String) -> String {
  str_replace_all(id, ":", "_")
}

///|
/// Walk directory tree without following symlinks, invoking callback with `(abs_path, rel_path, kind)`
/// where `kind` is 1=reg, 2=dir, 3=symlink. Skips directory names in `skip_dirs`.
pub fn walk_tree_no_follow(
  root : String,
  skip_dirs : Array[String],
  out : Array[(String, String, Int)],
) -> Unit {
  fn visit(abs_dir : String, rel_prefix : String) -> Unit {
    let names = list_dir_sorted(abs_dir)
    for name in names {
      let abs_p = path_join(abs_dir, name)
      let rel_p = if rel_prefix.is_empty() { name } else { rel_prefix + "/" + name }
      let k = lstat_kind(abs_p)
      if k == 2 {
        let mut skipped = false
        for s in skip_dirs {
          if name == s {
            skipped = true
            break
          }
        }
        if !skipped {
          out.push((abs_p, rel_p, 2))
          visit(abs_p, rel_p)
        }
      } else if k == 1 || k == 3 {
        let mut skipped = false
        for s in skip_dirs {
          if name == s {
            skipped = true
            break
          }
        }
        if !skipped {
          out.push((abs_p, rel_p, k))
        }
      }
    }
  }
  visit(strip_trailing_slashes(root), "")
}

///|
/// Copy directory tree preserving symlinks and executable bits, skipping `skip_names`.
pub fn copy_tree_filtered(
  src : String,
  dst : String,
  skip_names : Array[String],
) -> Result[Unit, String] {
  if !mkdir_p(dst) {
    return Err("mkdir_p failed: \{dst}")
  }
  let entries : Array[(String, String, Int)] = []
  walk_tree_no_follow(src, skip_names, entries)
  for item in entries {
    let (abs_s, rel, kind) = item
    let abs_d = path_join(dst, rel)
    if kind == 2 {
      if !mkdir_p(abs_d) {
        return Err("mkdir_p failed: \{abs_d}")
      }
    } else if kind == 3 {
      match readlink_path(abs_s) {
        Some(target) => {
          ignore(mkdir_p(path_parent(abs_d)))
          ignore(unlink_path(abs_d))
          if !create_symlink(target, abs_d) {
            return Err("symlink failed: \{abs_d}")
          }
        }
        None => return Err("readlink failed: \{abs_s}")
      }
    } else if kind == 1 {
      match read_file_bytes(abs_s) {
        Ok(bytes) => {
          match write_file_bytes_atomic(abs_d, bytes) {
            Ok(_) =>
              if is_exec_file(abs_s) {
                ignore(chmod_path(abs_d, 493)) // 0o755
              }
            Err(e) => return Err(e)
          }
        }
        Err(e) => return Err(e)
      }
    }
  }
  Ok(())
}

///|
pub fn array_contains_str(arr : Array[String], needle : String) -> Bool {
  for s in arr {
    if s == needle {
      return true
    }
  }
  false
}

///|
pub fn dedup_sorted(arr : Array[String]) -> Array[String] {
  let copy = arr.copy()
  sort_strings_lex(copy)
  let out : Array[String] = []
  for s in copy {
    if out.is_empty() || out[out.length() - 1] != s {
      out.push(s)
    }
  }
  out
}

///|
pub fn join_strings(arr : Array[String], sep : String) -> String {
  let buf = StringBuilder()
  for i = 0; i < arr.length(); i = i + 1 {
    if i > 0 {
      buf.write_string(sep)
    }
    buf.write_string(arr[i])
  }
  buf.to_string()
}

///|
pub fn sha256_bytes_hex(data : Bytes) -> String {
  @crypto.bytes_to_hex_string(@crypto.sha256(data))
}

///|
pub fn sha256_str_hex(s : String) -> String {
  sha256_bytes_hex(@utf8.encode(s))
}

///|
pub fn has_any_path_part(rel : String, parts : Array[String]) -> Bool {
  let segs = split_char(str_replace_all(rel, "\\", "/"), '/')
  for seg in segs {
    for p in parts {
      if seg == p {
        return true
      }
    }
  }
  false
}
