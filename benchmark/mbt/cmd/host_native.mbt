///|
/// Native POSIX & libsqlite3 host bindings for `benchmark/mbt/cmd`.

///|
extern "c" fn c_monotonic_ns() -> Int64 = "bench_monotonic_ns"

///|
extern "c" fn c_process_cpu_ns() -> Int64 = "bench_process_cpu_ns"

///|
#borrow(argv_blob, cwd_blob, env_blob, stdin_blob, stdout_buf, stderr_buf, out_meta)
extern "c" fn c_exec(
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
) -> Int = "bench_exec"

///|
#borrow(path_buf)
extern "c" fn c_mkdir_p(path_buf : Bytes, path_len : Int) -> Int = "bench_mkdir_p"

///|
#borrow(parent_buf, prefix_buf, out_buf)
extern "c" fn c_mkdtemp_in(
  parent_buf : Bytes,
  parent_len : Int,
  prefix_buf : Bytes,
  prefix_len : Int,
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "bench_mkdtemp_in"

///|
#borrow(path_buf)
extern "c" fn c_rm_rf(path_buf : Bytes, path_len : Int) -> Int = "bench_rm_rf"

///|
#borrow(path_buf)
extern "c" fn c_file_size(path_buf : Bytes, path_len : Int) -> Int64 = "bench_file_size"

///|
#borrow(path_buf)
extern "c" fn c_is_dir(path_buf : Bytes, path_len : Int) -> Int = "bench_is_dir"

///|
#borrow(path_buf)
extern "c" fn c_is_file(path_buf : Bytes, path_len : Int) -> Int = "bench_is_file"

///|
#borrow(path_buf)
extern "c" fn c_chmod_exec(path_buf : Bytes, path_len : Int) -> Int = "bench_chmod_exec"

///|
#borrow(path_buf, out_buf)
extern "c" fn c_list_dir(
  path_buf : Bytes,
  path_len : Int,
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "bench_list_dir"

///|
#borrow(name_buf, out_buf)
extern "c" fn c_getenv(
  name_buf : Bytes,
  name_len : Int,
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "bench_getenv"

///|
#borrow(path_buf, out_buf)
extern "c" fn c_realpath(
  path_buf : Bytes,
  path_len : Int,
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "bench_realpath"

///|
#borrow(out_buf)
extern "c" fn c_getcwd(out_buf : FixedArray[Byte], out_cap : Int) -> Int = "bench_getcwd"

///|
#borrow(exe_buf, path_buf, out_buf)
extern "c" fn c_which(
  exe_buf : Bytes,
  exe_len : Int,
  path_buf : Bytes,
  path_len : Int,
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "bench_which"

///|
#borrow(path_buf)
extern "c" fn c_sqlite_open(path_buf : Bytes, path_len : Int) -> Int = "bench_sqlite_open"

///|
extern "c" fn c_sqlite_close(handle : Int) -> Int = "bench_sqlite_close"

///|
#borrow(sql_buf)
extern "c" fn c_sqlite_exec(handle : Int, sql_buf : Bytes, sql_len : Int) -> Int = "bench_sqlite_exec"

///|
#borrow(sql_buf, params_blob)
extern "c" fn c_sqlite_exec_params(
  handle : Int,
  sql_buf : Bytes,
  sql_len : Int,
  params_blob : Bytes,
  params_len : Int,
  paramc : Int,
) -> Int = "bench_sqlite_exec_params"

///|
#borrow(sql_buf, params_blob, out_buf)
extern "c" fn c_sqlite_query(
  handle : Int,
  sql_buf : Bytes,
  sql_len : Int,
  params_blob : Bytes,
  params_len : Int,
  paramc : Int,
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "bench_sqlite_query"

///|
pub fn monotonic_ns() -> Int64 {
  c_monotonic_ns()
}

///|
pub fn process_cpu_ns() -> Int64 {
  c_process_cpu_ns()
}

///|
fn bytes_to_lossy_string(buf : FixedArray[Byte], len : Int) -> String {
  if len <= 0 {
    return ""
  }
  let arr : Array[Byte] = Array(capacity=len)
  for i = 0; i < len; i = i + 1 {
    arr.push(buf[i])
  }
  let b = Bytes::from_array(arr)
  @utf8.decode_lossy(b[:])
}

///|
fn encode_nul_list(items : Array[String]) -> Bytes {
  let arr : Array[Byte] = []
  for item in items {
    let eb = @utf8.encode(item)
    for i = 0; i < eb.length(); i = i + 1 {
      arr.push(eb[i])
    }
    arr.push(b'\x00')
  }
  Bytes::from_array(arr)
}

///|
pub struct CmdResult {
  rc : Int
  timed_out : Bool
  stdout : String
  stderr : String
  wall_ms : Double
  cpu_ms : Double
}

///|
pub fn run_cmd(
  argv : Array[String],
  cwd : String,
  extra_env? : Array[(String, String)] = [],
  stdin_text? : String = "",
  timeout_ms? : Int64 = 90000L,
) -> CmdResult {
  let argv_blob = encode_nul_list(argv)
  let cwd_blob = @utf8.encode(cwd)
  let env_items : Array[String] = []
  for kv in extra_env {
    env_items.push(kv.0 + "=" + kv.1)
  }
  let env_blob = encode_nul_list(env_items)
  let stdin_blob = @utf8.encode(stdin_text)
  let out_cap = 4 * 1024 * 1024
  let err_cap = 1 * 1024 * 1024
  let out_buf : FixedArray[Byte] = FixedArray::make(out_cap, b'\x00')
  let err_buf : FixedArray[Byte] = FixedArray::make(err_cap, b'\x00')
  let meta : FixedArray[Int64] = FixedArray::make(6, 0L)

  let status = c_exec(
    argv_blob,
    argv_blob.length(),
    argv.length(),
    cwd_blob,
    cwd_blob.length(),
    env_blob,
    env_blob.length(),
    env_items.length(),
    stdin_blob,
    stdin_blob.length(),
    timeout_ms,
    out_buf,
    out_cap,
    err_buf,
    err_cap,
    meta,
  )
  if status != 0 {
    return {
      rc: -1,
      timed_out: false,
      stdout: "",
      stderr: "bench_exec internal error " + status.to_string(),
      wall_ms: 0.0,
      cpu_ms: 0.0,
    }
  }
  {
    rc: meta[0].to_int(),
    timed_out: meta[1] != 0L,
    stdout: bytes_to_lossy_string(out_buf, meta[2].to_int()),
    stderr: bytes_to_lossy_string(err_buf, meta[3].to_int()),
    wall_ms: meta[4].to_double() / 1000000.0,
    cpu_ms: meta[5].to_double() / 1000000.0,
  }
}

///|
pub fn host_getenv(name : String) -> String? {
  let nb = @utf8.encode(name)
  let buf : FixedArray[Byte] = FixedArray::make(8192, b'\x00')
  let n = c_getenv(nb, nb.length(), buf, 8192)
  if n < 0 {
    None
  } else {
    Some(bytes_to_lossy_string(buf, n))
  }
}

///|
pub fn host_getcwd() -> String {
  let buf : FixedArray[Byte] = FixedArray::make(4096, b'\x00')
  let n = c_getcwd(buf, 4096)
  if n <= 0 { "." } else { bytes_to_lossy_string(buf, n) }
}

///|
pub fn host_realpath(path : String) -> String {
  let pb = @utf8.encode(path)
  let buf : FixedArray[Byte] = FixedArray::make(4096, b'\x00')
  let n = c_realpath(pb, pb.length(), buf, 4096)
  if n <= 0 { path } else { bytes_to_lossy_string(buf, n) }
}

///|
pub fn host_which(exe : String, path_override? : String = "") -> String? {
  let eb = @utf8.encode(exe)
  let pb = @utf8.encode(path_override)
  let buf : FixedArray[Byte] = FixedArray::make(4096, b'\x00')
  let n = c_which(eb, eb.length(), pb, pb.length(), buf, 4096)
  if n <= 0 { None } else { Some(bytes_to_lossy_string(buf, n)) }
}

///|
pub fn host_mkdir_p(path : String) -> Bool {
  let pb = @utf8.encode(path)
  c_mkdir_p(pb, pb.length()) == 0
}

///|
pub fn host_mkdtemp_in(parent : String, prefix : String) -> String? {
  let par = @utf8.encode(parent)
  let pre = @utf8.encode(prefix)
  let buf : FixedArray[Byte] = FixedArray::make(4096, b'\x00')
  let n = c_mkdtemp_in(par, par.length(), pre, pre.length(), buf, 4096)
  if n <= 0 { None } else { Some(bytes_to_lossy_string(buf, n)) }
}

///|
pub fn host_rm_rf(path : String) -> Bool {
  if path.length() == 0 || path == "/" {
    return false
  }
  let pb = @utf8.encode(path)
  c_rm_rf(pb, pb.length()) == 0
}

///|
pub fn host_is_dir(path : String) -> Bool {
  let pb = @utf8.encode(path)
  c_is_dir(pb, pb.length()) != 0
}

///|
pub fn host_is_file(path : String) -> Bool {
  let pb = @utf8.encode(path)
  c_is_file(pb, pb.length()) != 0
}

///|
pub fn host_file_size(path : String) -> Int {
  let pb = @utf8.encode(path)
  let sz = c_file_size(pb, pb.length())
  if sz < 0L { 0 } else { sz.to_int() }
}

///|
pub fn host_chmod_exec(path : String) -> Bool {
  let pb = @utf8.encode(path)
  c_chmod_exec(pb, pb.length()) == 0
}

///|
pub fn host_read_text(path : String) -> String {
  @fs.read_file_to_string(path) catch { _ => "" }
}

///|
pub fn host_read_bytes(path : String) -> Bytes {
  @fs.read_file_to_bytes(path) catch { _ => Bytes::make(0, b'\x00') }
}

///|
pub fn host_write_text(path : String, text : String) -> Bool {
  match path.rev_find("/") {
    Some(idx) => {
      let dir = path.clamped_view(start=0, end=idx).to_owned()
      if dir.length() > 0 {
        let _ = host_mkdir_p(dir)
      }
    }
    None => ()
  }
  let ok = try {
    @fs.write_string_to_file(path, text)
    true
  } catch {
    _ => false
  }
  ok
}

///|
pub fn host_write_bytes(path : String, data : Bytes) -> Bool {
  match path.rev_find("/") {
    Some(idx) => {
      let dir = path.clamped_view(start=0, end=idx).to_owned()
      if dir.length() > 0 {
        let _ = host_mkdir_p(dir)
      }
    }
    None => ()
  }
  let ok = try {
    @fs.write_bytes_to_file(path, data)
    true
  } catch {
    _ => false
  }
  ok
}

///|
pub fn host_list_dir(path : String) -> Array[String] {
  let pb = @utf8.encode(path)
  let buf : FixedArray[Byte] = FixedArray::make(256 * 1024, b'\x00')
  let n = c_list_dir(pb, pb.length(), buf, 256 * 1024)
  if n <= 0 {
    return []
  }
  let raw = bytes_to_lossy_string(buf, n)
  let out : Array[String] = []
  for ln in @bench.split_lines(raw) {
    if ln.length() > 0 {
      out.push(ln)
    }
  }
  out.sort()
  out
}

///|
pub fn path_join(a : String, b : String) -> String {
  if a.length() == 0 {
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
  match p.rev_find("/") {
    Some(0) => "/"
    Some(idx) => p.clamped_view(start=0, end=idx).to_owned()
    None => "."
  }
}

///|
pub fn moon_env(extra? : Array[(String, String)] = []) -> Array[(String, String)] {
  let home = match host_getenv("HOME") {
    Some(h) => h
    None => ""
  }
  let cur_path = match host_getenv("PATH") {
    Some(p) => p
    None => "/usr/bin:/bin"
  }
  let full_path = if home.length() > 0 {
    home + "/.moon/bin:" + home + "/.local/bin:" + home + "/.elan/bin:" + cur_path
  } else {
    cur_path
  }
  let env : Array[(String, String)] = [
    ("PATH", full_path),
    ("LC_ALL", "C"),
    ("TZ", "UTC"),
    ("GIT_NO_LAZY_FETCH", "1"),
  ]
  for kv in extra {
    env.push(kv)
  }
  env
}

///|
pub fn moon_path_str() -> String {
  let env = moon_env()
  env[0].1
}

///|
/// Walk all relative file paths under `root`, skipping ignored directory names.
pub fn walk_rel_files(
  root : String,
  skip_dirs? : Array[String] = [".git", "_build", ".mooncakes", ".agentic"],
) -> Array[String] {
  let out : Array[String] = []
  fn go(abs_dir : String, rel_prefix : String) -> Unit {
    for entry in host_list_dir(abs_dir) {
      if entry.has_suffix("/") {
        let dname = entry.clamped_view(start=0, end=entry.length() - 1).to_owned()
        if skip_dirs.contains(dname) {
          continue
        }
        let next_abs = path_join(abs_dir, dname)
        let next_rel = if rel_prefix.length() == 0 {
          dname
        } else {
          rel_prefix + "/" + dname
        }
        go(next_abs, next_rel)
      } else {
        let rel = if rel_prefix.length() == 0 {
          entry
        } else {
          rel_prefix + "/" + entry
        }
        out.push(rel)
      }
    }
  }
  go(root, "")
  out.sort()
  out
}

///|
/// Copy directory tree excluding ignored directory names and file suffixes.
pub fn copy_tree_filtered(
  src_dir : String,
  dst_dir : String,
  skip_dirs? : Array[String] = [".git", "_build", ".mooncakes", ".agentic"],
  skip_files? : Array[String] = ["symbols.jsonl"],
) -> Bool {
  if !host_mkdir_p(dst_dir) {
    return false
  }
  let files = walk_rel_files(src_dir, skip_dirs=skip_dirs)
  for rel in files {
    let fname = match rel.rev_find("/") {
      Some(idx) => rel.clamped_view(start=idx + 1).to_owned()
      None => rel
    }
    if skip_files.contains(fname) ||
      fname.has_suffix(".sqlite") ||
      fname.contains(".sqlite-") {
      continue
    }
    let data = host_read_bytes(path_join(src_dir, rel))
    if !host_write_bytes(path_join(dst_dir, rel), data) {
      return false
    }
  }
  true
}

///|
/// Discover all full relative package paths under `<app_dir>/packages` containing `moon.pkg`.
pub fn discover_moon_packages(app_dir : String) -> Array[String] {
  let pkg_root = path_join(app_dir, "packages")
  if !host_is_dir(pkg_root) {
    return []
  }
  let files = walk_rel_files(pkg_root)
  let pkgs : Array[String] = []
  for rel in files {
    if rel == "moon.pkg" {
      pkgs.push("packages")
    } else if rel.has_suffix("/moon.pkg") {
      let sub = rel.clamped_view(start=0, end=rel.length() - "/moon.pkg".length()).to_owned()
      pkgs.push("packages/" + sub)
    }
  }
  pkgs.sort()
  pkgs
}

///|
/// Stable content digest across all source/doc files (works with or without `.git`).
pub fn compute_repo_content_digest(app_dir : String) -> String {
  let files = walk_rel_files(app_dir)
  let buf : Array[Byte] = []
  for rel in files {
    let fname = match rel.rev_find("/") {
      Some(idx) => rel.clamped_view(start=idx + 1).to_owned()
      None => rel
    }
    let keep = rel.has_suffix(".mbt") ||
      rel.has_suffix(".mbti") ||
      rel.has_suffix(".mbtp") ||
      rel.has_suffix(".md") ||
      rel.has_suffix(".mod") ||
      rel.has_suffix(".pkg") ||
      rel.has_suffix(".json") ||
      fname == "moon.mod" ||
      fname == "moon.pkg"
    if !keep {
      continue
    }
    let rb = @utf8.encode(rel)
    for i = 0; i < rb.length(); i = i + 1 {
      buf.push(rb[i])
    }
    buf.push(b'\x00')
    let fb = host_read_bytes(path_join(app_dir, rel))
    for i = 0; i < fb.length(); i = i + 1 {
      buf.push(fb[i])
    }
    buf.push(b'\n')
  }
  "sha256:" + @bench.sha256_bytes_hex(Bytes::from_array(buf))
}

///|
/// In-process SQLite3 database handle wrapper.
pub struct SqlDb {
  handle : Int
}

///|
pub fn SqlDb::open(path : String) -> SqlDb? {
  let pb = @utf8.encode(path)
  let h = c_sqlite_open(pb, pb.length())
  if h <= 0 { None } else { Some({ handle: h }) }
}

///|
pub fn SqlDb::close(self : SqlDb) -> Unit {
  let _ = c_sqlite_close(self.handle)
}

///|
pub fn SqlDb::exec(self : SqlDb, sql : String) -> Bool {
  let sb = @utf8.encode(sql)
  c_sqlite_exec(self.handle, sb, sb.length()) == 0
}

///|
pub fn SqlDb::exec_params(
  self : SqlDb,
  sql : String,
  params : Array[String],
) -> Bool {
  let sb = @utf8.encode(sql)
  let pb = encode_nul_list(params)
  c_sqlite_exec_params(self.handle, sb, sb.length(), pb, pb.length(), params.length()) == 0
}

///|
/// Execute parameterized SELECT and return rows as `Array[Array[String]]`.
pub fn SqlDb::query_rows(
  self : SqlDb,
  sql : String,
  params : Array[String],
) -> Array[Array[String]] {
  let sb = @utf8.encode(sql)
  let pb = encode_nul_list(params)
  let cap = 2 * 1024 * 1024
  let buf : FixedArray[Byte] = FixedArray::make(cap, b'\x00')
  let n = c_sqlite_query(self.handle, sb, sb.length(), pb, pb.length(), params.length(), buf, cap)
  if n <= 0 {
    return []
  }
  let raw = bytes_to_lossy_string(buf, n)
  let rows : Array[Array[String]] = []
  let row_sb = StringBuilder()
  let mut cur_row : Array[String] = []
  for ch in raw {
    if ch == '\u{001f}' {
      cur_row.push(row_sb.to_string())
      row_sb.reset()
    } else if ch == '\u{001e}' {
      cur_row.push(row_sb.to_string())
      row_sb.reset()
      rows.push(cur_row)
      cur_row = []
    } else {
      row_sb.write_char(ch)
    }
  }
  cur_row.push(row_sb.to_string())
  rows.push(cur_row)
  rows
}

///|
/// Honest Neo4j live reachability probe via explicit `SELUNE_NEO4J_URI` (NEVER fabricates availability).
pub fn probe_neo4j_live(uri_override? : String? = None) -> (Bool, String, String, String?) {
  let uri = match uri_override {
    Some(u) => u.trim().to_owned()
    None =>
      match host_getenv("SELUNE_NEO4J_URI") {
        Some(u) => u.trim().to_owned()
        None => ""
      }
  }
  if uri.length() == 0 {
    return (
      false,
      "NOT_CONFIGURED",
      "No SELUNE_NEO4J_URI configured; no live Neo4j request executed.",
      None,
    )
  }
  if uri.has_prefix("http://") || uri.has_prefix("https://") {
    let endpoint = if uri.contains("/tx/") {
      uri
    } else if uri.has_suffix("/") {
      uri + "db/neo4j/tx/commit"
    } else {
      uri + "/db/neo4j/tx/commit"
    }
    let body = "{\"statements\":[{\"statement\":\"RETURN 1 AS ok\"}]}"
    let res = run_cmd(
      ["curl", "-sS", "-m", "2", "-f", "-H", "Content-Type: application/json", "-d", body, endpoint],
      host_getcwd(),
      timeout_ms=3000L,
    )
    if res.rc != 0 {
      return (false, "UNREACHABLE", "Live Neo4j HTTP request failed: " + res.stderr.trim().to_owned(), Some(uri))
    }
    if res.stdout.contains("\"errors\":[]") || (res.stdout.contains("\"results\"") && !res.stdout.contains("\"code\"")) {
      return (true, "LIVE_HTTP_OK", "Verified live Neo4j HTTP transactional Cypher endpoint.", Some(uri))
    }
    return (false, "QUERY_ERROR", "Neo4j HTTP endpoint returned unexpected payload.", Some(uri))
  }
  if uri.has_prefix("bolt://") ||
    uri.has_prefix("neo4j://") ||
    uri.has_prefix("bolt+s://") ||
    uri.has_prefix("neo4j+s://") {
    return (
      false,
      "DRIVER_UNAVAILABLE",
      "SELUNE_NEO4J_URI uses Bolt scheme; native offline host has no live Bolt session configured.",
      Some(uri),
    )
  }
  (false, "UNSUPPORTED_SCHEME", "Unsupported SELUNE_NEO4J_URI scheme.", Some(uri))
}
