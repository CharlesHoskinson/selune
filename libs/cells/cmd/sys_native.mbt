///|
/// Native C-FFI bindings and host OS helpers for `libs/cells/cmd`.
/// Pure MoonBit 1.0 RC1 + POSIX + libsqlite3. Zero Python dependency.

// ============================================================================
// Raw C-FFI Declarations
// ============================================================================

///|
#borrow(path_buf)
extern "c" fn ffi_sql_open(path_buf : Bytes, path_len : Int, read_only : Int) -> Int64 = "cells_sql_open"

///|
extern "c" fn ffi_sql_close(db : Int64) -> Int = "cells_sql_close"

///|
#borrow(sql_buf)
extern "c" fn ffi_sql_exec(db : Int64, sql_buf : Bytes, sql_len : Int) -> Int = "cells_sql_exec"

///|
#borrow(sql_buf)
extern "c" fn ffi_sql_prepare(db : Int64, sql_buf : Bytes, sql_len : Int) -> Int64 = "cells_sql_prepare"

///|
#borrow(val_buf)
extern "c" fn ffi_sql_bind_text(stmt : Int64, idx : Int, val_buf : Bytes, val_len : Int) -> Int = "cells_sql_bind_text"

///|
extern "c" fn ffi_sql_bind_int64(stmt : Int64, idx : Int, val : Int64) -> Int = "cells_sql_bind_int64"

///|
extern "c" fn ffi_sql_bind_null(stmt : Int64, idx : Int) -> Int = "cells_sql_bind_null"

///|
extern "c" fn ffi_sql_step(stmt : Int64) -> Int = "cells_sql_step"

///|
extern "c" fn ffi_sql_column_type(stmt : Int64, col : Int) -> Int = "cells_sql_column_type"

///|
extern "c" fn ffi_sql_column_int64(stmt : Int64, col : Int) -> Int64 = "cells_sql_column_int64"

///|
#borrow(out_buf)
extern "c" fn ffi_sql_column_text(stmt : Int64, col : Int, out_buf : FixedArray[Byte], out_cap : Int) -> Int = "cells_sql_column_text"

///|
extern "c" fn ffi_sql_finalize(stmt : Int64) -> Int = "cells_sql_finalize"

///|
extern "c" fn ffi_sql_changes(db : Int64) -> Int = "cells_sql_changes"

///|
#borrow(out_buf)
extern "c" fn ffi_sql_errmsg(db : Int64, out_buf : FixedArray[Byte], out_cap : Int) -> Int = "cells_sql_errmsg"

///|
#borrow(argv_buf, cwd_buf, env_buf, in_buf, out_buf, err_buf)
extern "c" fn ffi_proc_run(
  argv_buf : Bytes,
  argv_len : Int,
  cwd_buf : Bytes,
  cwd_len : Int,
  env_buf : Bytes,
  env_len : Int,
  in_buf : Bytes,
  in_len : Int,
  out_buf : Bytes,
  out_len : Int,
  err_buf : Bytes,
  err_len : Int,
  timeout_ms : Int,
) -> Int = "cells_proc_run"

///|
#borrow(argv_buf, cwd_buf, env_buf, out_buf, err_buf)
extern "c" fn ffi_proc_spawn(
  argv_buf : Bytes,
  argv_len : Int,
  cwd_buf : Bytes,
  cwd_len : Int,
  env_buf : Bytes,
  env_len : Int,
  out_buf : Bytes,
  out_len : Int,
  err_buf : Bytes,
  err_len : Int,
) -> Int = "cells_proc_spawn"

///|
extern "c" fn ffi_proc_poll(pid : Int) -> Int = "cells_proc_poll"

///|
extern "c" fn ffi_proc_wait(pid : Int, timeout_ms : Int) -> Int = "cells_proc_wait"

///|
extern "c" fn ffi_proc_kill(pid : Int, sig : Int) -> Int = "cells_proc_kill"

///|
extern "c" fn ffi_sleep_ms(ms : Int) -> Unit = "cells_sleep_ms"

///|
extern "c" fn ffi_host_os() -> Int = "cells_host_os"

///|
/// OS switch for the hermetic sandbox backend (Gap 25, macOS port).
/// 0 = Linux (`systemd-run` + `bwrap` + cgroup v2), 1 = Darwin
/// (`/usr/bin/sandbox-exec` Seatbelt), 2 = unsupported.
/// `SELUNE_HOST_OS` overrides detection for argv-inspection tests on any host.
fn detect_host_os() -> @cells.HostOS {
  match host_getenv("SELUNE_HOST_OS") {
    Some(v) => match @cells.HostOS::from_wire_string(str_trim(v)) {
      Some(os) => os
      None => host_os_from_ffi()
    }
    _ => host_os_from_ffi()
  }
}

///|
fn host_os_from_ffi() -> @cells.HostOS {
  match ffi_host_os() {
    1 => @cells.Darwin
    _ => @cells.Linux
  }
}

///|
fn index_of_substring(s : String, sub : String, from : Int) -> Int {
  if sub.length() == 0 || sub.length() > s.length() {
    return -1
  }
  let mut i = if from < 0 { 0 } else { from }
  while i + sub.length() <= s.length() {
    let mut j = 0
    let mut matched = true
    while j < sub.length() {
      if s[i + j].to_int() != sub[j].to_int() {
        matched = false
        break
      }
      j = j + 1
    }
    if matched {
      return i
    }
    i = i + 1
  }
  -1
}

///|
/// Best-effort liveness scan on Darwin (no cgroups): list processes whose
/// environment (visible via `ps eww`) carries the sandbox `CELL_ID=<cell_id>`
/// marker. Returns the matching pids, or None when the scan cannot run
/// (fail-closed: callers surface ObservationError, never a silent empty set).
fn darwin_scan_cell_pids(cell_id : String) -> Array[Int]? {
  let marker = "CELL_ID=" + cell_id
  let ps = run_cmd(["/bin/ps", "eww", "-axo", "pid=,command="], timeout_ms=10_000)
  if ps.timed_out || ps.returncode != 0 {
    return None
  }
  let pids : Array[Int] = []
  let self_pid = ffi_getpid()
  for raw_line in str_split_lines(ps.stdout) {
    let line = str_trim(raw_line)
    if line.length() == 0 {
      continue
    }
    let marker_idx = index_of_substring(line, marker, 0)
    if marker_idx < 0 {
      continue
    }
    // Require a token boundary after the marker so CELL_ID=c-1 does not match CELL_ID=c-12.
    let after = marker_idx + marker.length()
    let boundary_ok = after >= line.length() ||
      line[after].to_int() == 32 ||
      line[after].to_int() == 9
    if !boundary_ok {
      continue
    }
    let first_ws = index_of_substring(line, " ", 0)
    let pid_str = if first_ws > 0 { str_slice(line, 0, first_ws) } else { line }
    match parse_i64_strict(pid_str) {
      Some(pid) if pid > 0L && pid.to_int() != self_pid => pids.push(pid.to_int())
      _ => ()
    }
  }
  Some(pids)
}

///|
/// Best-effort process kill on Darwin: SIGKILL every process carrying the
/// sandbox `CELL_ID=<cell_id>` environment marker (the cgroup.kill analogue).
/// Returns the number of signals sent; the caller re-observes afterwards.
fn darwin_kill_cell_processes(cell_id : String) -> Int {
  match darwin_scan_cell_pids(cell_id) {
    None => -1
    Some(pids) => {
      let mut killed = 0
      for pid in pids {
        if ffi_proc_kill(pid, 9) == 0 {
          killed = killed + 1
        }
      }
      killed
    }
  }
}

///|
extern "c" fn ffi_time_now_ms() -> Int64 = "cells_time_now_ms"

///|
extern "c" fn ffi_mono_now_ms() -> Int64 = "cells_mono_now_ms"

///|
extern "c" fn ffi_time_now_ns() -> Int64 = "cells_time_now_ns"

///|
extern "c" fn ffi_getuid() -> Int = "cells_getuid"

///|
extern "c" fn ffi_geteuid() -> Int = "cells_geteuid"

///|
extern "c" fn ffi_getegid() -> Int = "cells_getegid"

///|
extern "c" fn ffi_getpid() -> Int = "cells_getpid"

///|
#borrow(out_buf)
extern "c" fn ffi_gethostname(out_buf : FixedArray[Byte], out_cap : Int) -> Int = "cells_gethostname"

///|
#borrow(out_buf)
extern "c" fn ffi_random_hex(nbytes : Int, out_buf : FixedArray[Byte], out_cap : Int) -> Int = "cells_random_hex"

///|
#borrow(name_buf, out_buf)
extern "c" fn ffi_getenv(name_buf : Bytes, name_len : Int, out_buf : FixedArray[Byte], out_cap : Int) -> Int = "cells_getenv"

///|
#borrow(k_buf, v_buf)
extern "c" fn ffi_setenv(k_buf : Bytes, k_len : Int, v_buf : Bytes, v_len : Int) -> Int = "cells_setenv"

///|
#borrow(k_buf)
extern "c" fn ffi_unsetenv(k_buf : Bytes, k_len : Int) -> Int = "cells_unsetenv"

///|
#borrow(out_buf)
extern "c" fn ffi_self_exe(out_buf : FixedArray[Byte], out_cap : Int) -> Int = "cells_self_exe"

///|
#borrow(path_buf, out6)
extern "c" fn ffi_lstat_info(path_buf : Bytes, path_len : Int, out6 : FixedArray[Int64]) -> Int = "cells_lstat_info"

///|
#borrow(path_buf)
extern "c" fn ffi_chmod(path_buf : Bytes, path_len : Int, mode : Int) -> Int = "cells_chmod"

///|
#borrow(src_buf, dst_buf)
extern "c" fn ffi_rename(src_buf : Bytes, src_len : Int, dst_buf : Bytes, dst_len : Int) -> Int = "cells_rename"

///|
#borrow(path_buf)
extern "c" fn ffi_unlink(path_buf : Bytes, path_len : Int) -> Int = "cells_unlink"

///|
#borrow(path_buf)
extern "c" fn ffi_rmdir(path_buf : Bytes, path_len : Int) -> Int = "cells_rmdir"

///|
#borrow(target_buf, link_buf)
extern "c" fn ffi_symlink(target_buf : Bytes, target_len : Int, link_buf : Bytes, link_len : Int) -> Int = "cells_symlink"

///|
#borrow(path_buf)
extern "c" fn ffi_mkdir_p(path_buf : Bytes, path_len : Int, mode : Int) -> Int = "cells_mkdir_p"

///|
#borrow(path_buf)
extern "c" fn ffi_rm_rf(path_buf : Bytes, path_len : Int) -> Int = "cells_rm_rf"

///|
#borrow(path_buf)
extern "c" fn ffi_dir_size_bytes(path_buf : Bytes, path_len : Int) -> Int64 = "cells_dir_size_bytes"

///|
#borrow(path_buf, out_buf)
extern "c" fn ffi_realpath(path_buf : Bytes, path_len : Int, out_buf : FixedArray[Byte], out_cap : Int) -> Int = "cells_realpath"

///|
#borrow(out_buf)
extern "c" fn ffi_getcwd(out_buf : FixedArray[Byte], out_cap : Int) -> Int = "cells_getcwd"

///|
#borrow(path_buf, out_buf)
extern "c" fn ffi_listdir(path_buf : Bytes, path_len : Int, out_buf : FixedArray[Byte], out_cap : Int) -> Int = "cells_listdir"

///|
#borrow(path_buf, out_buf)
extern "c" fn ffi_read_file_strict(path_buf : Bytes, path_len : Int, out_buf : FixedArray[Byte], out_cap : Int) -> Int = "cells_read_file_strict"

///|
#borrow(path_buf, data_buf)
extern "c" fn ffi_write_file_strict(path_buf : Bytes, path_len : Int, data_buf : Bytes, data_len : Int, mode : Int) -> Int = "cells_write_file_strict"

///|
#borrow(dir_buf, pref_buf, out_buf)
extern "c" fn ffi_mkdtemp(dir_buf : Bytes, dir_len : Int, pref_buf : Bytes, pref_len : Int, out_buf : FixedArray[Byte], out_cap : Int) -> Int = "cells_mkdtemp"

///|
#borrow(exe_buf, out_buf)
extern "c" fn ffi_which(exe_buf : Bytes, exe_len : Int, out_buf : FixedArray[Byte], out_cap : Int) -> Int = "cells_which"

///|
#borrow(path_buf)
extern "c" fn ffi_fs_used_bps(path_buf : Bytes, path_len : Int) -> Int = "cells_fs_used_bps"

///|
#borrow(path_buf)
extern "c" fn ffi_access_w(path_buf : Bytes, path_len : Int) -> Int = "cells_access_w"

// ============================================================================
// Constants & Basic Wrappers
// ============================================================================

///|
const SQLITE_OK : Int = 0
///|
const SQLITE_ROW : Int = 100
///|
const SQLITE_DONE : Int = 101
///|
const SQLITE_NULL : Int = 5
///|
const SIGKILL : Int = 9
///|
const ENOENT : Int = 2

///|
#derive(Eq, Debug)
pub(all) enum HostError {
  CellErr(String)
  CasVersionMismatch(String)
  CollectorFenceMismatch(String)
  UnauthorizedRole(String)
  InvalidTransition(String)
  InvalidPath(String)
  RegistryUnreachable(String)
  AdmissionRejected(String)
  LeaseExpired(String)
  ProcessesStillAlive(String)
  ProcessObservationError(String)
  ValidationRequired(String)
  ValidationSlotBusy(String)
  TreeMismatch(String)
  StaleHeadCas(String)
  SupervisorBoundaryError(String)
  MemberCommitMismatch(String)
  LiveCellsActive(String)
  SubprocessFailed(String)
  UsageError(String)
}

///|
fn cell_err_to_string(e : @cells.CellError) -> String {
  match e {
    @cells.CellNotFound(s) => "CellNotFound(" + s + ")"
    @cells.CellAlreadyExists(s) => "CellAlreadyExists(" + s + ")"
    @cells.CasVersionMismatch(cell~, expected~, actual~) =>
      "CasVersionMismatch(" + cell + ": expected=" + expected.to_string() + ", actual=" + actual.to_string() + ")"
    @cells.UnauthorizedRole(action~, ..) => "UnauthorizedRole(" + action + ")"
    @cells.InvalidTransition(cell~, ..) => "InvalidTransition(" + cell + ")"
    @cells.InvalidPath(s) => "InvalidPath(" + s + ")"
    @cells.InvalidRef(s) => "InvalidRef(" + s + ")"
    @cells.RegistryUnreachable(s) => "RegistryUnreachable(" + s + ")"
    @cells.AdmissionRejected(reason~) => "AdmissionRejected(" + reason + ")"
    @cells.LeaseExpired(cell~, ..) => "LeaseExpired(" + cell + ")"
    @cells.StaleHeadCas(expected~, actual~) => "StaleHeadCas(" + expected + " != " + actual + ")"
    @cells.MergeConflict(candidate~, ..) => "MergeConflict(" + candidate + ")"
    @cells.ProcessesStillAlive(cell~) => "ProcessesStillAlive(" + cell + ")"
    @cells.ProcessObservationError(cell~, detail~) => "ProcessObservationError(" + cell + ": " + detail + ")"
    @cells.CollectorFenceMismatch(cell~, expected~, actual~) =>
      "CollectorFenceMismatch(" + cell + ": expected=" + expected.to_string() + ", actual=" + actual.to_string() + ")"
    @cells.ValidationRequired(s) => "ValidationRequired(" + s + ")"
    @cells.ValidationSlotBusy(s) => "ValidationSlotBusy(" + s + ")"
    @cells.TreeMismatch(expected~, actual~) => "TreeMismatch(" + expected + " != " + actual + ")"
    @cells.UnmanagedWorktreeProtected(path~) => "UnmanagedWorktreeProtected(" + path + ")"
    @cells.LiveCellsActive(s) => "LiveCellsActive(" + s + ")"
    @cells.UnsafeSystemdArg(reason~) => "UnsafeSystemdArg(" + reason + ")"
    @cells.UnsafeRmCommand(reason~) => "UnsafeRmCommand(" + reason + ")"
    @cells.InvalidScratchAccounting(reason~) => "InvalidScratchAccounting(" + reason + ")"
    @cells.UsageError(s) => "UsageError(" + s + ")"
  }
}

///|
fn HostError::tag(self : HostError) -> String {
  match self {
    CellErr(_) => "CellError"
    CasVersionMismatch(_) => "CasVersionMismatch"
    CollectorFenceMismatch(_) => "CollectorFenceMismatch"
    UnauthorizedRole(_) => "UnauthorizedRole"
    InvalidTransition(_) => "InvalidTransition"
    InvalidPath(_) => "InvalidPath"
    RegistryUnreachable(_) => "RegistryUnreachable"
    AdmissionRejected(_) => "AdmissionRejected"
    LeaseExpired(_) => "LeaseExpired"
    ProcessesStillAlive(_) => "ProcessesStillAlive"
    ProcessObservationError(_) => "ProcessObservationError"
    ValidationRequired(_) => "ValidationRequired"
    ValidationSlotBusy(_) => "ValidationSlotBusy"
    TreeMismatch(_) => "TreeMismatch"
    StaleHeadCas(_) => "StaleHeadCas"
    SupervisorBoundaryError(_) => "SupervisorBoundaryError"
    MemberCommitMismatch(_) => "MemberCommitMismatch"
    LiveCellsActive(_) => "LiveCellsActive"
    SubprocessFailed(_) => "SubprocessFailed"
    UsageError(_) => "UsageError"
  }
}

///|
fn HostError::message(self : HostError) -> String {
  match self {
    CellErr(m)
    | CasVersionMismatch(m)
    | CollectorFenceMismatch(m)
    | UnauthorizedRole(m)
    | InvalidTransition(m)
    | InvalidPath(m)
    | RegistryUnreachable(m)
    | AdmissionRejected(m)
    | LeaseExpired(m)
    | ProcessesStillAlive(m)
    | ProcessObservationError(m)
    | ValidationRequired(m)
    | ValidationSlotBusy(m)
    | TreeMismatch(m)
    | StaleHeadCas(m)
    | SupervisorBoundaryError(m)
    | MemberCommitMismatch(m)
    | LiveCellsActive(m)
    | SubprocessFailed(m)
    | UsageError(m) => m
  }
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
fn decode_buf(buf : FixedArray[Byte], n : Int) -> String {
  if n <= 0 {
    return ""
  }
  let b = Bytes::makei(n, fn(i) { buf[i] })
  @utf8.decode_lossy(b)
}

///|
fn host_random_hex(nbytes : Int) -> String {
  let out = FixedArray::make(nbytes * 2 + 2, b'\x00')
  let n = ffi_random_hex(nbytes, out, nbytes * 2)
  if n <= 0 {
    // Deterministic fallback only if /dev/urandom fails
    let seed = ffi_time_now_ns().to_string() + ":" + ffi_getpid().to_string()
    let hex = @crypto.bytes_to_hex_string(@crypto.sha256(@utf8.encode(seed)))
    str_prefix(hex, nbytes * 2)
  } else {
    decode_buf(out, n)
  }
}

///|
fn host_getenv(name : String) -> String? {
  let nb = @utf8.encode(name)
  let out = FixedArray::make(8192, b'\x00')
  let n = ffi_getenv(nb, nb.length(), out, 8192)
  if n < 0 {
    None
  } else {
    Some(decode_buf(out, n))
  }
}

///|
fn host_setenv(k : String, v : String) -> Unit {
  let kb = @utf8.encode(k)
  let vb = @utf8.encode(v)
  ignore(ffi_setenv(kb, kb.length(), vb, vb.length()))
}

///|
fn host_unsetenv(k : String) -> Unit {
  let kb = @utf8.encode(k)
  ignore(ffi_unsetenv(kb, kb.length()))
}

///|
fn resolve_cell_host(
  explicit_host : String,
  os_hostname : String,
  env_hostname : String?,
) -> String {
  let e = str_trim(explicit_host)
  if e.length() > 0 {
    return e
  }
  let o = str_trim(os_hostname)
  if o.length() > 0 {
    return o
  }
  match env_hostname {
    Some(h) => {
      let t = str_trim(h)
      if t.length() > 0 { return t }
    }
    None => ()
  }
  "localhost"
}

///|
fn host_hostname() -> String {
  let out = FixedArray::make(256, b'\x00')
  let n = ffi_gethostname(out, 256)
  let os_h = if n > 0 { decode_buf(out, n) } else { "" }
  resolve_cell_host("", os_h, host_getenv("HOSTNAME"))
}

///|
fn host_self_exe() -> String {
  let out = FixedArray::make(4096, b'\x00')
  let n = ffi_self_exe(out, 4096)
  if n <= 0 {
    ""
  } else {
    decode_buf(out, n)
  }
}

///|
fn host_getcwd() -> String {
  let out = FixedArray::make(4096, b'\x00')
  let n = ffi_getcwd(out, 4096)
  if n <= 0 {
    "/"
  } else {
    decode_buf(out, n)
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
    Some(decode_buf(out, n))
  }
}

///|
fn host_realpath(path : String) -> String? {
  let pb = @utf8.encode(path)
  let out = FixedArray::make(4096, b'\x00')
  let n = ffi_realpath(pb, pb.length(), out, 4096)
  if n <= 0 {
    None
  } else {
    Some(decode_buf(out, n))
  }
}

///|
pub struct LstatInfo {
  kind : Int // 1=file, 2=dir, 3=symlink, 4=other
  mode : Int
  uid : Int
  gid : Int
  size : Int64
  mtime_ms : Int64
}

///|
pub enum LstatResult {
  Found(LstatInfo)
  NotFound
  OsErr(Int)
}

///|
fn host_lstat(path : String) -> LstatResult {
  let pb = @utf8.encode(path)
  let out6 = FixedArray::make(6, 0L)
  let rc = ffi_lstat_info(pb, pb.length(), out6)
  if rc == 0 {
    Found({
      kind: out6[0].to_int(),
      mode: out6[1].to_int(),
      uid: out6[2].to_int(),
      gid: out6[3].to_int(),
      size: out6[4],
      mtime_ms: out6[5],
    })
  } else if rc == 1 {
    NotFound
  } else {
    OsErr(-rc)
  }
}

///|
fn path_exists(path : String) -> Bool {
  match host_lstat(path) {
    Found(_) => true
    _ => false
  }
}

///|
fn path_is_dir(path : String) -> Bool {
  match host_lstat(path) {
    Found(st) => st.kind == 2
    _ => false
  }
}

///|
fn path_is_file(path : String) -> Bool {
  match host_lstat(path) {
    Found(st) => st.kind == 1
    _ => false
  }
}

///|
fn path_is_symlink(path : String) -> Bool {
  match host_lstat(path) {
    Found(st) => st.kind == 3
    _ => false
  }
}

///|
fn host_chmod(path : String, mode : Int) -> Int {
  let pb = @utf8.encode(path)
  ffi_chmod(pb, pb.length(), mode)
}

///|
fn host_rename(src : String, dst : String) -> Int {
  let sb = @utf8.encode(src)
  let db = @utf8.encode(dst)
  ffi_rename(sb, sb.length(), db, db.length())
}

///|
fn host_unlink(path : String) -> Int {
  let pb = @utf8.encode(path)
  ffi_unlink(pb, pb.length())
}

///|
fn host_rmdir(path : String) -> Int {
  let pb = @utf8.encode(path)
  ffi_rmdir(pb, pb.length())
}

///|
fn host_symlink(target : String, linkpath : String) -> Int {
  let tb = @utf8.encode(target)
  let lb = @utf8.encode(linkpath)
  ffi_symlink(tb, tb.length(), lb, lb.length())
}

///|
fn host_mkdir_p(path : String, mode? : Int = 0o755) -> Int {
  let pb = @utf8.encode(path)
  ffi_mkdir_p(pb, pb.length(), mode)
}

///|
fn host_rm_rf(path : String) -> Int {
  if path.length() <= 1 || path == "/" {
    return -1
  }
  let pb = @utf8.encode(path)
  ffi_rm_rf(pb, pb.length())
}

///|
fn host_dir_size(path : String) -> Int64 {
  let pb = @utf8.encode(path)
  ffi_dir_size_bytes(pb, pb.length())
}

///|
fn host_listdir(path : String) -> Result[Array[String], Int] {
  let pb = @utf8.encode(path)
  let cap = 524288
  let out = FixedArray::make(cap, b'\x00')
  let n = ffi_listdir(pb, pb.length(), out, cap)
  if n < 0 {
    return Err(-n)
  }
  let items : Array[String] = []
  let mut start = 0
  let mut i = 0
  while i < n {
    if out[i] == b'\x00' {
      let len = i - start
      if len > 0 {
        let b = Bytes::makei(len, fn(k) { out[start + k] })
        items.push(@utf8.decode_lossy(b))
      }
      start = i + 1
    }
    i = i + 1
  }
  sort_strings(items)
  Ok(items)
}

///|
pub enum StrictReadResult {
  ReadOk(String)
  ReadNoEnt
  ReadErr(Int)
}

///|
fn host_read_file_strict(path : String) -> StrictReadResult {
  let pb = @utf8.encode(path)
  let cap = 65536
  let out = FixedArray::make(cap, b'\x00')
  let n = ffi_read_file_strict(pb, pb.length(), out, cap)
  if n == -ENOENT {
    ReadNoEnt
  } else if n < 0 {
    ReadErr(-n)
  } else {
    ReadOk(decode_buf(out, n))
  }
}

///|
fn host_write_file_strict(path : String, content : String, mode? : Int = 0o644) -> Int {
  let pb = @utf8.encode(path)
  let db = @utf8.encode(content)
  ffi_write_file_strict(pb, pb.length(), db, db.length(), mode)
}

///|
fn host_write_bytes_strict(path : String, data : Bytes, mode? : Int = 0o644) -> Int {
  let pb = @utf8.encode(path)
  ffi_write_file_strict(pb, pb.length(), data, data.length(), mode)
}

///|
fn host_read_text_full(path : String) -> Result[String, String] {
  try {
    Ok(@fs.read_file_to_string(path))
  } catch {
    _ => Err("failed to read " + path)
  }
}

///|
fn host_mkdtemp(dir : String, prefix : String) -> Result[String, HostError] {
  let db = @utf8.encode(dir)
  let pb = @utf8.encode(prefix)
  let out = FixedArray::make(4096, b'\x00')
  let n = ffi_mkdtemp(db, db.length(), pb, pb.length(), out, 4096)
  if n <= 0 {
    Err(CellErr("mkdtemp failed in " + dir))
  } else {
    Ok(decode_buf(out, n))
  }
}

///|
fn choose_scratch_parent() -> String {
  let ai = "/mnt/ai-scratch"
  if path_is_dir(ai) {
    let ab = @utf8.encode(ai)
    if ffi_access_w(ab, ab.length()) == 0 {
      let bps = ffi_fs_used_bps(ab, ab.length())
      if bps >= 0 && bps < 8000 {
        let base = ai + "/mbt-work"
        ignore(host_mkdir_p(base))
        return base
      }
    }
  }
  match host_getenv("TMPDIR") {
    Some(t) if t.length() > 0 && path_is_dir(t) => canonical_scratch_dir(t)
    _ => canonical_scratch_dir("/tmp")
  }
}

///|
/// Canonicalize a scratch parent via realpath. On macOS the default TMPDIR
/// starts with `/var/folders/...` where `/var` is a symlink to `/private/var`;
/// cell path validation rejects symlinked parents (security invariant), so the
/// scratch parent is always handed out in canonical form. No-op on Linux.
fn canonical_scratch_dir(dir : String) -> String {
  match host_realpath(dir) {
    Some(rp) if rp.length() > 0 => rp
    _ => dir
  }
}

///|
fn home_dir() -> String {
  match host_getenv("HOME") {
    Some(h) if h.length() > 0 => h
    _ => "/tmp"
  }
}

// ============================================================================
// String & Path Helpers (Zero External Deps)
// ============================================================================

///|
fn str_prefix(s : String, n : Int) -> String {
  let buf = StringBuilder()
  let mut i = 0
  while i < n && i < s.length() {
    buf.write_char(s[i].to_int().unsafe_to_char())
    i = i + 1
  }
  buf.to_string()
}

///|
fn str_slice(s : String, start : Int, end : Int) -> String {
  let buf = StringBuilder()
  let mut i = if start < 0 { 0 } else { start }
  let stop = if end > s.length() { s.length() } else { end }
  while i < stop {
    buf.write_char(s[i].to_int().unsafe_to_char())
    i = i + 1
  }
  buf.to_string()
}

///|
fn str_starts_with(s : String, prefix : String) -> Bool {
  if prefix.length() > s.length() {
    return false
  }
  let mut i = 0
  while i < prefix.length() {
    if s[i] != prefix[i] {
      return false
    }
    i = i + 1
  }
  true
}

///|
fn str_ends_with(s : String, suffix : String) -> Bool {
  if suffix.length() > s.length() {
    return false
  }
  let off = s.length() - suffix.length()
  let mut i = 0
  while i < suffix.length() {
    if s[off + i] != suffix[i] {
      return false
    }
    i = i + 1
  }
  true
}

///|
fn str_trim(s : String) -> String {
  let mut l = 0
  while l < s.length() {
    let c = s[l].to_int()
    if c == 32 || c == 9 || c == 10 || c == 13 {
      l = l + 1
    } else {
      break
    }
  }
  let mut r = s.length()
  while r > l {
    let c = s[r - 1].to_int()
    if c == 32 || c == 9 || c == 10 || c == 13 {
      r = r - 1
    } else {
      break
    }
  }
  str_slice(s, l, r)
}

///|
fn str_split_lines(s : String) -> Array[String] {
  let out : Array[String] = []
  let mut start = 0
  let mut i = 0
  while i < s.length() {
    if s[i].to_int() == 10 {
      let end = if i > start && s[i - 1].to_int() == 13 { i - 1 } else { i }
      out.push(str_slice(s, start, end))
      start = i + 1
    }
    i = i + 1
  }
  if start < s.length() {
    out.push(str_slice(s, start, s.length()))
  }
  out
}

///|
fn str_split_ws(s : String) -> Array[String] {
  let out : Array[String] = []
  let mut i = 0
  while i < s.length() {
    while i < s.length() {
      let c = s[i].to_int()
      if c == 32 || c == 9 || c == 10 || c == 13 {
        i = i + 1
      } else {
        break
      }
    }
    let start = i
    while i < s.length() {
      let c = s[i].to_int()
      if c == 32 || c == 9 || c == 10 || c == 13 {
        break
      }
      i = i + 1
    }
    if i > start {
      out.push(str_slice(s, start, i))
    }
  }
  out
}

///|
fn str_split_char(s : String, sep : Int) -> Array[String] {
  let out : Array[String] = []
  let mut start = 0
  let mut i = 0
  while i < s.length() {
    if s[i].to_int() == sep {
      out.push(str_slice(s, start, i))
      start = i + 1
    }
    i = i + 1
  }
  out.push(str_slice(s, start, s.length()))
  out
}

///|
fn str_index_of(s : String, sub : String) -> Int {
  if sub.length() == 0 {
    return 0
  }
  if sub.length() > s.length() {
    return -1
  }
  let limit = s.length() - sub.length()
  let mut i = 0
  while i <= limit {
    let mut j = 0
    let mut ok = true
    while j < sub.length() {
      if s[i + j] != sub[j] {
        ok = false
        break
      }
      j = j + 1
    }
    if ok {
      return i
    }
    i = i + 1
  }
  -1
}

///|
fn str_join(items : Array[String], sep : String) -> String {
  let buf = StringBuilder()
  let mut i = 0
  while i < items.length() {
    if i > 0 {
      buf.write_string(sep)
    }
    buf.write_string(items[i])
    i = i + 1
  }
  buf.to_string()
}

///|
fn parse_i64_strict(s : String) -> Int64? {
  let t = str_trim(s)
  if t.length() == 0 {
    return None
  }
  let mut i = 0
  let mut neg = false
  if t[0].to_int() == 45 {
    neg = true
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
  Some(if neg { -acc } else { acc })
}

///|
fn parse_int_strict(s : String) -> Int? {
  match parse_i64_strict(s) {
    Some(v) => Some(v.to_int())
    None => None
  }
}

///|
/// Lexicographical UTF-16 code-unit comparison (avoiding MoonBit shortlex String::compare!).
fn str_lex_gt(a : String, b : String) -> Bool {
  let min_len = if a.length() < b.length() { a.length() } else { b.length() }
  let mut i = 0
  while i < min_len {
    let ca = a[i].to_int()
    let cb = b[i].to_int()
    if ca != cb {
      return ca > cb
    }
    i = i + 1
  }
  a.length() > b.length()
}

///|
fn sort_strings(arr : Array[String]) -> Unit {
  let mut i = 1
  while i < arr.length() {
    let key = arr[i]
    let mut j = i - 1
    while j >= 0 && str_lex_gt(arr[j], key) {
      arr[j + 1] = arr[j]
      j = j - 1
    }
    arr[j + 1] = key
    i = i + 1
  }
}

///|
fn path_norm(p : String) -> String {
  if p.length() == 0 {
    return "."
  }
  let is_abs = p[0].to_int() == 47
  let parts = str_split_char(p, 47)
  let stack : Array[String] = []
  for part in parts {
    if part.length() == 0 || part == "." {
      continue
    }
    if part == ".." {
      if stack.length() > 0 && stack[stack.length() - 1] != ".." {
        ignore(stack.pop())
      } else if !is_abs {
        stack.push("..")
      }
    } else {
      stack.push(part)
    }
  }
  if is_abs {
    "/" + str_join(stack, "/")
  } else if stack.length() == 0 {
    "."
  } else {
    str_join(stack, "/")
  }
}

///|
fn path_abs(p : String) -> String {
  if p.length() > 0 && p[0].to_int() == 47 {
    path_norm(p)
  } else {
    path_norm(host_getcwd() + "/" + p)
  }
}

///|
fn path_join(a : String, b : String) -> String {
  if b.length() > 0 && b[0].to_int() == 47 {
    return b
  }
  if a.length() == 0 {
    return b
  }
  if a[a.length() - 1].to_int() == 47 {
    a + b
  } else {
    a + "/" + b
  }
}

///|
fn path_dirname(p : String) -> String {
  let norm = path_norm(p)
  if norm == "/" {
    return "/"
  }
  let mut last = -1
  let mut i = 0
  while i < norm.length() {
    if norm[i].to_int() == 47 {
      last = i
    }
    i = i + 1
  }
  if last < 0 {
    "."
  } else if last == 0 {
    "/"
  } else {
    str_slice(norm, 0, last)
  }
}

///|
fn path_basename(p : String) -> String {
  let norm = path_norm(p)
  let mut last = -1
  let mut i = 0
  while i < norm.length() {
    if norm[i].to_int() == 47 {
      last = i
    }
    i = i + 1
  }
  str_slice(norm, last + 1, norm.length())
}

///|
fn has_symlink_component(path : String) -> Bool {
  if path.length() == 0 || path[0].to_int() != 47 {
    return false
  }
  let parts = str_split_char(path, 47)
  let mut cur = ""
  for part in parts {
    if part.length() == 0 {
      continue
    }
    cur = cur + "/" + part
    if path_is_symlink(cur) {
      return true
    }
  }
  false
}

///|
/// Wired directly into `@cells.validate_cell_path` plus real POSIX symlink component walk!
fn validate_host_cell_path(
  path : String,
  cells_root : String,
  hub_path : String,
) -> Result[Unit, HostError] {
  let norm_p = path_norm(path)
  let stripped = if path.length() > 1 && path[path.length() - 1].to_int() == 47 {
    str_slice(path, 0, path.length() - 1)
  } else {
    path
  }
  if norm_p != stripped {
    return Err(InvalidPath("cell path must be canonical without traversal: " + path))
  }
  let sym = has_symlink_component(path)
  match @cells.validate_cell_path(path, path_norm(cells_root), path_norm(hub_path), sym) {
    Ok(_) => Ok(())
    Err(@cells.InvalidPath(msg)) => Err(InvalidPath(msg))
    Err(e) => Err(InvalidPath(cell_err_to_string(e)))
  }
}

///|
fn sha256_hex(s : String) -> String {
  @crypto.bytes_to_hex_string(@crypto.sha256(@utf8.encode(s)))
}

// ============================================================================
// Subprocess Runner Wrapper (with captured stdout/stderr via private temp dir)
// ============================================================================

///|
pub struct CmdOutput {
  returncode : Int
  stdout : String
  stderr : String
  timed_out : Bool
}

///|
fn run_cmd(
  argv : Array[String],
  cwd? : String = "",
  env? : Array[(String, String)] = [],
  stdin_text? : String? = None,
  timeout_ms? : Int = 120_000,
) -> CmdOutput {
  let tmp_parent = choose_scratch_parent()
  let tag = "cmd-" + ffi_getpid().to_string() + "-" + ffi_time_now_ns().to_string() + "-" + host_random_hex(4)
  let out_path = path_join(tmp_parent, "." + tag + ".out")
  let err_path = path_join(tmp_parent, "." + tag + ".err")
  let in_path = match stdin_text {
    Some(txt) => {
      let p = path_join(tmp_parent, "." + tag + ".in")
      ignore(host_write_file_strict(p, txt, mode=0o600))
      p
    }
    None => ""
  }
  let argv_b = pack_nul_strings(argv)
  let cwd_b = @utf8.encode(cwd)
  let env_items : Array[String] = []
  for kv in env {
    env_items.push(kv.0 + "=" + kv.1)
  }
  let env_b = pack_nul_strings(env_items)
  let in_b = @utf8.encode(in_path)
  let out_b = @utf8.encode(out_path)
  let err_b = @utf8.encode(err_path)
  let rc = ffi_proc_run(
    argv_b, argv_b.length(),
    cwd_b, cwd_b.length(),
    env_b, env_b.length(),
    in_b, in_b.length(),
    out_b, out_b.length(),
    err_b, err_b.length(),
    timeout_ms,
  )
  let stdout = match host_read_text_full(out_path) {
    Ok(s) => s
    Err(_) => ""
  }
  let stderr = match host_read_text_full(err_path) {
    Ok(s) => s
    Err(_) => ""
  }
  ignore(host_unlink(out_path))
  ignore(host_unlink(err_path))
  if in_path.length() > 0 {
    ignore(host_unlink(in_path))
  }
  let timed_out = rc == -124
  { returncode: if timed_out { 124 } else { rc }, stdout, stderr, timed_out }
}

///|
fn run_cmd_checked(
  argv : Array[String],
  cwd? : String = "",
  env? : Array[(String, String)] = [],
  stdin_text? : String? = None,
  timeout_ms? : Int = 120_000,
) -> Result[CmdOutput, HostError] {
  let res = run_cmd(argv, cwd~, env~, stdin_text~, timeout_ms~)
  if res.timed_out {
    return Err(SubprocessFailed("command timed out: " + str_join(argv, " ")))
  }
  if res.returncode != 0 {
    return Err(
      SubprocessFailed(
        "command failed (rc=" + res.returncode.to_string() + "): " +
        str_join(argv, " ") + " | stderr=" + str_trim(res.stderr),
      ),
    )
  }
  Ok(res)
}

///|
/// Run a command with explicit raw stdin/stdout file paths (safe for binary git pack streams!).
fn run_cmd_raw_io(
  argv : Array[String],
  cwd? : String = "",
  env? : Array[(String, String)] = [],
  in_path? : String = "",
  out_path? : String = "",
  err_path? : String = "",
  timeout_ms? : Int = 120_000,
) -> Int {
  let argv_b = pack_nul_strings(argv)
  let cwd_b = @utf8.encode(cwd)
  let env_items : Array[String] = []
  for kv in env {
    env_items.push(kv.0 + "=" + kv.1)
  }
  let env_b = pack_nul_strings(env_items)
  let in_b = @utf8.encode(in_path)
  let out_b = @utf8.encode(out_path)
  let err_b = @utf8.encode(err_path)
  ffi_proc_run(
    argv_b, argv_b.length(),
    cwd_b, cwd_b.length(),
    env_b, env_b.length(),
    in_b, in_b.length(),
    out_b, out_b.length(),
    err_b, err_b.length(),
    timeout_ms,
  )
}

///|
fn spawn_cmd_async(
  argv : Array[String],
  cwd? : String = "",
  env? : Array[(String, String)] = [],
  out_path? : String = "",
  err_path? : String = "",
) -> Int {
  let argv_b = pack_nul_strings(argv)
  let cwd_b = @utf8.encode(cwd)
  let env_items : Array[String] = []
  for kv in env {
    env_items.push(kv.0 + "=" + kv.1)
  }
  let env_b = pack_nul_strings(env_items)
  let out_b = @utf8.encode(out_path)
  let err_b = @utf8.encode(err_path)
  ffi_proc_spawn(
    argv_b, argv_b.length(),
    cwd_b, cwd_b.length(),
    env_b, env_b.length(),
    out_b, out_b.length(),
    err_b, err_b.length(),
  )
}

// ============================================================================
// SQLite3 Ergonomic Wrapper
// ============================================================================

///|
struct SqlConn {
  handle : Int64
}

///|
fn SqlConn::open(path : String, read_only? : Bool = false) -> Result[SqlConn, HostError] {
  let pb = @utf8.encode(path)
  let h = ffi_sql_open(pb, pb.length(), if read_only { 1 } else { 0 })
  if h == 0L {
    Err(RegistryUnreachable("failed to open sqlite db: " + path))
  } else {
    Ok({ handle: h })
  }
}

///|
fn SqlConn::close(self : SqlConn) -> Unit {
  ignore(ffi_sql_close(self.handle))
}

///|
fn SqlConn::errmsg(self : SqlConn) -> String {
  let out = FixedArray::make(1024, b'\x00')
  let n = ffi_sql_errmsg(self.handle, out, 1024)
  decode_buf(out, n)
}

///|
fn SqlConn::exec(self : SqlConn, sql : String) -> Result[Unit, HostError] {
  let sb = @utf8.encode(sql)
  let rc = ffi_sql_exec(self.handle, sb, sb.length())
  if rc != SQLITE_OK {
    Err(RegistryUnreachable("sqlite exec failed (rc=" + rc.to_string() + "): " + self.errmsg()))
  } else {
    Ok(())
  }
}

///|
fn SqlConn::changes(self : SqlConn) -> Int {
  ffi_sql_changes(self.handle)
}

///|
struct SqlStmt {
  handle : Int64
  conn : SqlConn
}

///|
fn SqlConn::prepare(self : SqlConn, sql : String) -> Result[SqlStmt, HostError] {
  let sb = @utf8.encode(sql)
  let h = ffi_sql_prepare(self.handle, sb, sb.length())
  if h == 0L {
    Err(RegistryUnreachable("sqlite prepare failed: " + self.errmsg() + " | sql=" + sql))
  } else {
    Ok({ handle: h, conn: self })
  }
}

///|
fn SqlStmt::bind_text(self : SqlStmt, idx : Int, val : String) -> Unit {
  let vb = @utf8.encode(val)
  ignore(ffi_sql_bind_text(self.handle, idx, vb, vb.length()))
}

///|
fn SqlStmt::bind_opt_text(self : SqlStmt, idx : Int, val : String?) -> Unit {
  match val {
    Some(s) => self.bind_text(idx, s)
    None => ignore(ffi_sql_bind_null(self.handle, idx))
  }
}

///|
fn SqlStmt::bind_i64(self : SqlStmt, idx : Int, val : Int64) -> Unit {
  ignore(ffi_sql_bind_int64(self.handle, idx, val))
}

///|
fn SqlStmt::bind_opt_i64(self : SqlStmt, idx : Int, val : Int64?) -> Unit {
  match val {
    Some(v) => self.bind_i64(idx, v)
    None => ignore(ffi_sql_bind_null(self.handle, idx))
  }
}

///|
fn SqlStmt::step(self : SqlStmt) -> Int {
  ffi_sql_step(self.handle)
}

///|
fn SqlStmt::col_i64(self : SqlStmt, col : Int) -> Int64 {
  ffi_sql_column_int64(self.handle, col)
}

///|
fn SqlStmt::col_opt_i64(self : SqlStmt, col : Int) -> Int64? {
  if ffi_sql_column_type(self.handle, col) == SQLITE_NULL {
    None
  } else {
    Some(ffi_sql_column_int64(self.handle, col))
  }
}

///|
fn SqlStmt::col_text(self : SqlStmt, col : Int) -> String {
  let out = FixedArray::make(65536, b'\x00')
  let n = ffi_sql_column_text(self.handle, col, out, 65536)
  if n <= 0 {
    ""
  } else {
    decode_buf(out, n)
  }
}

///|
fn SqlStmt::col_opt_text(self : SqlStmt, col : Int) -> String? {
  if ffi_sql_column_type(self.handle, col) == SQLITE_NULL {
    None
  } else {
    Some(self.col_text(col))
  }
}

///|
fn SqlStmt::finalize(self : SqlStmt) -> Unit {
  ignore(ffi_sql_finalize(self.handle))
}

///|
fn SqlStmt::exec_done(self : SqlStmt) -> Result[Unit, HostError] {
  let rc = self.step()
  self.finalize()
  if rc != SQLITE_DONE && rc != SQLITE_ROW {
    Err(RegistryUnreachable("sqlite step failed (rc=" + rc.to_string() + "): " + self.conn.errmsg()))
  } else {
    Ok(())
  }
}

// ============================================================================
// JSON Helpers (Deterministic Canonical Encoding via @cells.json_str)
// ============================================================================

///|
fn json_bool(b : Bool) -> String {
  if b { "true" } else { "false" }
}

///|
fn json_str_arr(items : Array[String]) -> String {
  let buf = StringBuilder()
  buf.write_char('[')
  let mut i = 0
  while i < items.length() {
    if i > 0 { buf.write_char(',') }
    buf.write_string(@cells.json_str(items[i]))
    i = i + 1
  }
  buf.write_char(']')
  buf.to_string()
}

///|
fn json_raw_arr(items : Array[String]) -> String {
  let buf = StringBuilder()
  buf.write_char('[')
  let mut i = 0
  while i < items.length() {
    if i > 0 { buf.write_char(',') }
    buf.write_string(items[i])
    i = i + 1
  }
  buf.write_char(']')
  buf.to_string()
}

///|
fn json_obj(fields : Array[(String, String)]) -> String {
  // Sort by key for deterministic canonical JSON (matching sort_keys=True)
  let sorted : Array[(String, String)] = []
  for f in fields {
    sorted.push(f)
  }
  let mut i = 1
  while i < sorted.length() {
    let key = sorted[i]
    let mut j = i - 1
    while j >= 0 && str_lex_gt(sorted[j].0, key.0) {
      sorted[j + 1] = sorted[j]
      j = j - 1
    }
    sorted[j + 1] = key
    i = i + 1
  }
  let buf = StringBuilder()
  buf.write_char('{')
  let mut k = 0
  while k < sorted.length() {
    if k > 0 { buf.write_char(',') }
    buf.write_string(@cells.json_str(sorted[k].0))
    buf.write_char(':')
    buf.write_string(sorted[k].1)
    k = k + 1
  }
  buf.write_char('}')
  buf.to_string()
}
