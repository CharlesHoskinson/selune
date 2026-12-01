///|
/// Dreamscape (Selune RAM Disk & Anti-Rot Context Engine) CLI Entrypoint
/// and Full Live Subsystem Wiring (`@ramdisk.*` + `@proofs.*`).

// ============================================================================
// Native Process Argv, Stderr & Exit FFI
// ============================================================================

///|
extern "c" fn ffi_get_cli_args() -> FixedArray[Bytes] = "moonbit_rt_get_cli_args"

///|
extern "c" fn ffi_exit(code : Int) -> Unit = "exit"

///|
#borrow(buf)
extern "c" fn ffi_write_fd(fd : Int, buf : Bytes, len : Int64) -> Int64 = "write"

///|
fn bytes_to_utf8_string(bs : Bytes) -> String {
  let len = bs.length()
  if len <= 0 {
    return ""
  }
  let buf : FixedArray[Byte] = FixedArray::make(len, b'\x00')
  for i = 0; i < len; i = i + 1 {
    buf[i] = bs[i]
  }
  @ramdisk.fixed_bytes_to_string(buf, len)
}

///|
fn get_process_args() -> Array[String] {
  let raw = ffi_get_cli_args()
  let out : Array[String] = []
  for i = 1; i < raw.length(); i = i + 1 {
    out.push(bytes_to_utf8_string(raw[i]))
  }
  out
}

///|
fn write_stderr_line(msg : String) -> Unit {
  let bs = @ramdisk.str_to_utf8(msg + "\n")
  ignore(ffi_write_fd(2, bs, bs.length().to_int64()))
}

// ============================================================================
// Runtime Path Resolution & Test Isolation Overrides
// ============================================================================

///|
let cli_state_root_override : Ref[String] = { val: "" }

///|
let cli_scratch_mount_override : Ref[String] = { val: "" }

///|
let cli_mount_stat_override : Ref[@ramdisk.MountStat?] = { val: None }

///|
let cli_boottime_override : Ref[Int64?] = { val: None }

///|
let cli_active_pids_override : Ref[Array[Int]?] = { val: None }

///|
let cli_owner_key_file_override : Ref[String] = { val: "" }

///|
let cli_mountinfo_override : Ref[String?] = { val: None }

///|
let cli_entropy_fail_override : Ref[Bool] = { val: false }

///|
let cli_kg_hydrate_fail_override : Ref[Bool] = { val: false }

///|
let cli_mid_recall_hook : Ref[(() -> Unit)?] = { val: None }

///|
let cli_mid_kg_query_hook : Ref[(() -> Unit)?] = { val: None }

///|
let cli_state_lock_depth : Ref[Int] = { val: 0 }

///|
fn cli_now_boottime_ms() -> Int64 {
  match cli_boottime_override.val {
    Some(t) => t
    None => @ramdisk.clock_boottime_ms()
  }
}

///|
fn trim_ascii_whitespace(s : String) -> String {
  let chars = s.to_array()
  let mut lo = 0
  let mut hi = chars.length()
  while lo < hi &&
    (chars[lo] == ' ' || chars[lo] == '\t' || chars[lo] == '\r' || chars[lo] == '\n') {
    lo = lo + 1
  }
  while hi > lo &&
    (
      chars[hi - 1] == ' ' ||
      chars[hi - 1] == '\t' ||
      chars[hi - 1] == '\r' ||
      chars[hi - 1] == '\n'
    ) {
    hi = hi - 1
  }
  let sb = StringBuilder()
  for i = lo; i < hi; i = i + 1 {
    sb.write_char(chars[i])
  }
  sb.to_string()
}

///|
fn str_starts_with(s : String, prefix : String) -> Bool {
  let sc = s.to_array()
  let pc = prefix.to_array()
  if pc.length() > sc.length() {
    return false
  }
  for i = 0; i < pc.length(); i = i + 1 {
    if sc[i] != pc[i] {
      return false
    }
  }
  true
}

///|
fn str_ends_with(s : String, suffix : String) -> Bool {
  let sc = s.to_array()
  let pc = suffix.to_array()
  if pc.length() > sc.length() {
    return false
  }
  let off = sc.length() - pc.length()
  for i = 0; i < pc.length(); i = i + 1 {
    if sc[off + i] != pc[i] {
      return false
    }
  }
  true
}

///|
fn strip_suffix(s : String, suffix : String) -> String {
  if !str_ends_with(s, suffix) {
    return s
  }
  let sc = s.to_array()
  let pc = suffix.to_array()
  let sb = StringBuilder()
  for i = 0; i < sc.length() - pc.length(); i = i + 1 {
    sb.write_char(sc[i])
  }
  sb.to_string()
}

///|
fn path_basename(path : String) -> String {
  let chars = path.to_array()
  let mut end = chars.length()
  while end > 0 && chars[end - 1] == '/' {
    end = end - 1
  }
  if end == 0 {
    return ""
  }
  let mut start = end
  while start > 0 && chars[start - 1] != '/' {
    start = start - 1
  }
  let sb = StringBuilder()
  for i = start; i < end; i = i + 1 {
    sb.write_char(chars[i])
  }
  sb.to_string()
}

///|
fn sanitize_branch_name(branch : String) -> String {
  let sb = StringBuilder()
  for c in branch.to_array() {
    if is_safe_id_char(c) {
      sb.write_char(c)
    } else {
      sb.write_char('-')
    }
  }
  let out = sb.to_string()
  if out.length() == 0 { "worktree" } else { out }
}

///|
fn bool_json(b : Bool) -> String {
  if b { "true" } else { "false" }
}

///|
fn opt_str_json(v : String?) -> String {
  match v {
    Some(s) => @ramdisk.json_quote(s)
    None => "null"
  }
}

///|
fn json_raw_array(items : Array[String]) -> String {
  let sb = StringBuilder()
  sb.write_char('[')
  for i = 0; i < items.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    sb.write_string(items[i])
  }
  sb.write_char(']')
  sb.to_string()
}

///|
fn format_sqlite_version(v : Int) -> String {
  let major = v / 1_000_000
  let minor = (v / 1_000) % 1_000
  let patch = v % 1_000
  major.to_string() + "." + minor.to_string() + "." + patch.to_string()
}

///|
fn resolve_user_home_dir() -> String {
  let uid_str = @ramdisk.getuid().to_string()
  match @ramdisk.read_file_text("/etc/passwd", max_bytes=262144) {
    Ok(content) =>
      for line_view in content.split("\n") {
        let line = trim_ascii_whitespace(line_view.to_owned())
        if line.length() == 0 {
          continue
        }
        let fields : Array[String] = []
        for f in line.split(":") {
          fields.push(f.to_owned())
        }
        if fields.length() >= 6 && fields[2] == uid_str && fields[5].length() > 0 {
          return fields[5]
        }
      }
    Err(_) => ()
  }
  ""
}

///|
fn get_state_root() -> String {
  if cli_state_root_override.val.length() > 0 {
    return cli_state_root_override.val
  }
  match @env.get_env_var("DREAMSCAPE_STATE_DIR") {
    Some(root) if str_starts_with(root, "/") && @ramdisk.getuid() == @ramdisk.geteuid() =>
      return root
    _ => ()
  }
  let home = resolve_user_home_dir()
  if home.length() > 0 {
    @ramdisk.path_join(home, ".local/share/dreamscape")
  } else {
    "/tmp/dreamscape-state-" + @ramdisk.getuid().to_string()
  }
}

///|
fn get_scratch_mount() -> String {
  if cli_scratch_mount_override.val.length() > 0 {
    cli_scratch_mount_override.val
  } else {
    DEFAULT_MOUNT_PATH
  }
}

///|
fn staged_registry_dir() -> String {
  @ramdisk.path_join(get_state_root(), "staged")
}

///|
fn staged_reg_path(workspace : String) -> String {
  @ramdisk.path_join(staged_registry_dir(), workspace + ".reg")
}

///|
fn staged_managed_marker_path(workspace : String) -> String {
  @ramdisk.path_join(staged_registry_dir(), workspace + ".managed")
}

///|
fn checkpoint_root_dir() -> String {
  @ramdisk.path_join(get_state_root(), "checkpoints")
}

///|
fn workspace_state_dir(workspace : String) -> String {
  @ramdisk.path_join(@ramdisk.path_join(get_state_root(), "workspaces"), workspace)
}

///|
fn workspace_authority_db_path(workspace : String) -> String {
  @ramdisk.path_join(workspace_state_dir(workspace), "authority.sqlite")
}

///|
fn workspace_kg_db_path(workspace : String) -> String {
  @ramdisk.path_join(workspace_state_dir(workspace), "kg.sqlite")
}

///|
fn workspace_k15_event_store_path(workspace : String) -> String {
  @ramdisk.path_join(workspace_state_dir(workspace), "k15_events.json")
}

///|
fn mount_registry_path() -> String {
  @ramdisk.path_join(get_state_root(), "mount_registry.json")
}

///|
fn workspace_registry_path() -> String {
  @ramdisk.path_join(get_state_root(), "workspace_registry.json")
}

///|
fn worktree_registry_path() -> String {
  @ramdisk.path_join(get_state_root(), "worktree_registry.json")
}

///|
fn state_lock_path() -> String {
  @ramdisk.path_join(get_state_root(), ".state.lock")
}

///|
fn validate_state_dir_stat_output(
  raw : String,
  expected_uid : Int,
  dir : String,
  require_private_mode? : Bool = false,
) -> Result[Unit, @ramdisk.DreamscapeError] {
  let trimmed = trim_ascii_whitespace(raw)
  let parts : Array[String] = []
  for seg in trimmed.split(" ") {
    let s = trim_ascii_whitespace(seg.to_owned())
    if s.length() > 0 {
      parts.push(s)
    }
  }
  if parts.length() < 3 {
    return Err(
      AuthorizationDenied("unable to verify ownership of state directory: " + dir),
    )
  }
  let owner_uid = parts[0]
  let mode_octal = parts[1]
  let kind = parts[2]
  if kind != "directory" {
    return Err(
      WorkspaceScopeError(
        "state directory '" + dir + "' is not a regular directory (kind=" + kind + ")",
      ),
    )
  }
  if owner_uid != expected_uid.to_string() {
    return Err(
      AuthorizationDenied(
        "state directory '" +
        dir +
        "' is owned by foreign uid " +
        owner_uid +
        " (expected uid " +
        expected_uid.to_string() +
        ")",
      ),
    )
  }
  if require_private_mode && mode_octal != "700" {
    return Err(
      AuthorizationDenied(
        "state directory '" +
        dir +
        "' must have owner-only mode 0700 (observed " +
        mode_octal +
        ")",
      ),
    )
  }
  Ok(())
}

///|
fn format_octal_mode(mode : Int) -> String {
  let perms = mode & 0o7777
  if perms == 0 {
    return "0"
  }
  let digits : Array[Char] = []
  let mut v = perms
  while v > 0 {
    digits.push(((v & 7) + 48).unsafe_to_char())
    v = v >> 3
  }
  let sb = StringBuilder()
  for i = digits.length() - 1; i >= 0; i = i - 1 {
    sb.write_char(digits[i])
  }
  sb.to_string()
}

///|
fn verify_path_owned_by_current_uid(
  path : String,
  expect_dir : Bool,
) -> Result[Unit, @ramdisk.DreamscapeError] {
  let (uid, mode, _dev_id) = match @ramdisk.stat_path_owner_mode(path) {
    Ok(v) => v
    Err(e) =>
      return Err(
        AuthorizationDenied(
          "failed to verify owner of '" + path + "': " + e.message(),
        ),
      )
  }
  let kind_id = @ramdisk.path_kind(path)
  let kind_label = if kind_id == 1 {
    "regular"
  } else if kind_id == 2 {
    "directory"
  } else if kind_id == 3 {
    "symbolic link"
  } else {
    "other"
  }
  if expect_dir {
    let synthetic = uid.to_string() +
      " " +
      format_octal_mode(mode) +
      " " +
      kind_label
    validate_state_dir_stat_output(synthetic, @ramdisk.getuid(), path)
  } else {
    if uid != @ramdisk.getuid() {
      return Err(
        AuthorizationDenied(
          "file '" +
          path +
          "' is owned by foreign uid " +
          uid.to_string() +
          " (expected uid " +
          @ramdisk.getuid().to_string() +
          ")",
        ),
      )
    }
    if kind_id != 1 {
      return Err(
        AuthorizationDenied(
          "file '" +
          path +
          "' must be a regular file (kind=" +
          kind_label +
          ")",
        ),
      )
    }
    Ok(())
  }
}

///|
/// Ensures `get_state_root()` exists as a non-symlink directory owned by the
/// current UID, enforcing `0700` on `/tmp/dreamscape-state-<uid>` fallback dirs.
fn ensure_state_root_dir() -> Result[String, @ramdisk.DreamscapeError] {
  let root = get_state_root()
  if @ramdisk.is_symlink(root) {
    return Err(WorkspaceScopeError("refusing symlink state directory: " + root))
  }
  let created = !@ramdisk.path_exists(root)
  if created {
    match @ramdisk.mkdir_p(root, mode=0o700) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
  }
  if @ramdisk.is_symlink(root) || !@ramdisk.is_dir(root) {
    return Err(WorkspaceScopeError("state directory is not a regular directory: " + root))
  }
  match verify_path_owned_by_current_uid(root, true) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let tmp_fallback = "/tmp/dreamscape-state-" + @ramdisk.getuid().to_string()
  if created || root == tmp_fallback {
    match @ramdisk.file_mode(root) {
      Err(e) => return Err(e)
      Ok(mode) =>
        if (mode & 0o077) != 0 {
          match @ramdisk.chmod(root, 0o700) {
            Err(e) => return Err(e)
            Ok(_) => ()
          }
          match @ramdisk.file_mode(root) {
            Err(e) => return Err(e)
            Ok(rechecked) =>
              if (rechecked & 0o777) != 0o700 {
                return Err(
                  AuthorizationDenied(
                    "state directory '" + root + "' did not retain mode 0700",
                  ),
                )
              }
          }
        }
    }
  }
  Ok(root)
}

///|
/// Serializes all state-directory read-modify-write mutations across processes
/// using an OS `flock` (`LOCK_EX`) on `state_dir/.state.lock` (`Sol H4`, `Fable N4`).
fn[T] with_state_lock(
  f : () -> Result[T, @ramdisk.DreamscapeError],
) -> Result[T, @ramdisk.DreamscapeError] {
  if cli_state_lock_depth.val > 0 {
    return f()
  }
  ignore(
    match ensure_state_root_dir() {
      Ok(r) => r
      Err(e) => return Err(e)
    },
  )
  let lock_path = state_lock_path()
  if @ramdisk.is_symlink(lock_path) {
    return Err(StorageError("refusing symlink state lock file: " + lock_path))
  }
  let fd = match @ramdisk.flock_acquire(lock_path) {
    Ok(fd) => fd
    Err(e) => return Err(e)
  }
  cli_state_lock_depth.val = cli_state_lock_depth.val + 1
  defer {
    cli_state_lock_depth.val = cli_state_lock_depth.val - 1
    ignore(@ramdisk.flock_release(fd))
  }
  f()
}

///|
fn canonicalize_existing_path(
  path : String,
) -> Result[String, @ramdisk.DreamscapeError] {
  match @ramdisk.canonicalize_path(path) {
    Ok(canon) =>
      if canon.length() == 0 {
        Err(WorkspaceScopeError("empty canonical path for '" + path + "'"))
      } else {
        Ok(canon)
      }
    Err(e) =>
      Err(
        WorkspaceScopeError(
          "cannot canonicalize path '" + path + "': " + e.message(),
        ),
      )
  }
}

///|
fn owner_auth_dir() -> String {
  @ramdisk.path_join(get_state_root(), "owner_auth")
}

///|
fn owner_signing_key_path() -> String {
  @ramdisk.path_join(owner_auth_dir(), "signing.key")
}

///|
fn owner_nonces_path() -> String {
  @ramdisk.path_join(owner_auth_dir(), "consumed_nonces.json")
}

///|
fn broker_dir() -> String {
  @ramdisk.path_join(get_state_root(), "broker")
}

///|
fn broker_key_path() -> String {
  @ramdisk.path_join(broker_dir(), "broker.key")
}

///|
fn broker_state_path() -> String {
  @ramdisk.path_join(broker_dir(), "state.json")
}

///|
/// Generates a 256-bit secret strictly from kernel CSPRNG (`getrandom(2)` via
/// `@ramdisk.os_random_hex(32)`), failing closed on any entropy error with ZERO
/// `/proc/sys/kernel/random/uuid`, PID, or clock fallback (`Sol M4`, `Fable N3`).
fn generate_cli_secret_hex(
  domain : String,
) -> Result[String, @ramdisk.DreamscapeError] {
  if cli_entropy_fail_override.val {
    return Err(
      StorageError(
        "kernel CSPRNG entropy unavailable for '" + domain + "' (injected failure)",
      ),
    )
  }
  let raw = match @ramdisk.os_random_hex(32) {
    Ok(h) => h
    Err(e) =>
      return Err(
        StorageError(
          "kernel CSPRNG entropy unavailable for '" + domain + "': " + e.message(),
        ),
      )
  }
  if raw.length() != 64 {
    return Err(
      StorageError(
        "kernel CSPRNG returned unexpected entropy length for '" + domain + "'",
      ),
    )
  }
  Ok(@ramdisk.sha256_hex("dreamscape.cli.secret.v2|" + domain + "|" + raw))
}

///|
fn link_backup_dir(target : String) -> String {
  @ramdisk.path_join(
    @ramdisk.path_join(get_state_root(), "link-backups"),
    @ramdisk.sha256_hex(target),
  )
}

///|
fn cleanup_sqlite_files(db_path : String) -> Unit {
  ignore(@ramdisk.remove_file(db_path))
  ignore(@ramdisk.remove_file(db_path + "-wal"))
  ignore(@ramdisk.remove_file(db_path + "-shm"))
  ignore(@ramdisk.remove_file(db_path + "-journal"))
}

///|
fn checked_gib_to_bytes(size_gib : Int64) -> Result[Int64, @ramdisk.DreamscapeError] {
  let max_safe_gib = 9223372036854775807L / @ramdisk.GIB
  if size_gib <= 0L {
    return Err(InvalidInput("--size-gib must be positive"))
  }
  if size_gib > max_safe_gib {
    return Err(CapacityExceeded("requested --size-gib exceeds Int64 byte range"))
  }
  Ok(size_gib * @ramdisk.GIB)
}

///|
fn live_host_mem_total_bytes() -> Int64 {
  match @ramdisk.read_file_text("/proc/meminfo", max_bytes=65536) {
    Ok(raw) =>
      match @ramdisk.parse_proc_meminfo(raw) {
        Ok(mi) => if mi.mem_total_bytes > 0L { mi.mem_total_bytes } else { 128L * @ramdisk.GIB }
        Err(_) => 128L * @ramdisk.GIB
      }
    Err(_) => 128L * @ramdisk.GIB
  }
}

// ============================================================================
// Persisted Mount Registry (`state_dir/mount_registry.json`)
// ============================================================================

///|
#derive(ToJson, FromJson)
struct MountRegistryEntry {
  mount_path : String
  expected_dev_id : Int64
  expected_mnt_id : Int64
  fs_magic : Int64
  registered_ms : Int64
}

///|
#derive(ToJson, FromJson)
struct MountRegistryFile {
  version : Int
  entries : Array[MountRegistryEntry]
}

///|
fn parse_json_int64_field(v : Json) -> Int64? {
  match v {
    Number(n, ..) => Some(n.to_int64())
    String(s) => {
      if s.length() == 0 {
        return None
      }
      let chars = s.to_array()
      let mut i = 0
      let mut neg = false
      if chars[0] == '-' {
        neg = true
        i = 1
      }
      if i >= chars.length() {
        return None
      }
      let mut acc = 0L
      while i < chars.length() {
        let c = chars[i]
        if c < '0' || c > '9' {
          return None
        }
        acc = acc * 10L + (c.to_int() - '0'.to_int()).to_int64()
        i = i + 1
      }
      Some(if neg { -acc } else { acc })
    }
    _ => None
  }
}

///|
fn load_mount_registry() -> Result[MountRegistryFile, @ramdisk.DreamscapeError] {
  let path = mount_registry_path()
  if !@ramdisk.path_exists(path) {
    return Ok({ version: 2, entries: [] })
  }
  if @ramdisk.is_symlink(path) {
    return Err(WorkspaceScopeError("refusing symlink mount registry"))
  }
  let raw = match @ramdisk.read_file_text(path, max_bytes=1_048_576) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let val = try @json.parse(raw, reject_duplicate_keys=true) catch {
    _ => return Err(CorruptStorage("corrupt mount_registry.json"))
  }
  match val {
    Object(root) => {
      let version = match root.get("version") {
        Some(Number(n, ..)) => n.to_int()
        _ => return Err(CorruptStorage("invalid version in mount_registry.json"))
      }
      let entries : Array[MountRegistryEntry] = []
      match root.get("entries") {
        Some(Array(items)) =>
          for item in items {
            match item {
              Object(m) => {
                let mount_path = match m.get("mount_path") {
                  Some(String(s)) => s
                  _ => return Err(CorruptStorage("invalid mount_path in mount_registry.json"))
                }
                let expected_dev_id = match m.get("expected_dev_id") {
                  Some(v) =>
                    match parse_json_int64_field(v) {
                      Some(n) => n
                      None => return Err(CorruptStorage("invalid expected_dev_id in mount_registry.json"))
                    }
                  None => return Err(CorruptStorage("invalid expected_dev_id in mount_registry.json"))
                }
                let expected_mnt_id = match m.get("expected_mnt_id") {
                  None | Some(Null) => 0L
                  Some(v) =>
                    match parse_json_int64_field(v) {
                      Some(n) => n
                      None => return Err(CorruptStorage("invalid expected_mnt_id in mount_registry.json"))
                    }
                }
                let fs_magic = match m.get("fs_magic") {
                  Some(v) =>
                    match parse_json_int64_field(v) {
                      Some(n) => n
                      None => return Err(CorruptStorage("invalid fs_magic in mount_registry.json"))
                    }
                  None => return Err(CorruptStorage("invalid fs_magic in mount_registry.json"))
                }
                let registered_ms = match m.get("registered_ms") {
                  Some(v) =>
                    match parse_json_int64_field(v) {
                      Some(n) => n
                      None => return Err(CorruptStorage("invalid registered_ms in mount_registry.json"))
                    }
                  None => return Err(CorruptStorage("invalid registered_ms in mount_registry.json"))
                }
                entries.push({
                  mount_path,
                  expected_dev_id,
                  expected_mnt_id,
                  fs_magic,
                  registered_ms,
                })
              }
              _ => return Err(CorruptStorage("invalid entry in mount_registry.json"))
            }
          }
        _ => return Err(CorruptStorage("invalid entries in mount_registry.json"))
      }
      Ok({ version, entries })
    }
    _ => Err(CorruptStorage("invalid schema in mount_registry.json"))
  }
}

///|
fn save_mount_registry(reg : MountRegistryFile) -> Result[Unit, @ramdisk.DreamscapeError] {
  match ensure_state_root_dir() {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  @ramdisk.write_file_atomic(
    mount_registry_path(),
    @json.to_json(reg).stringify() + "\n",
    mode=0o600,
  )
}

///|
fn register_mount_identity(
  mount_path : String,
  dev_id : Int64,
  fs_magic? : Int64 = @ramdisk.TMPFS_MAGIC,
  mnt_id? : Int64 = 0L,
) -> Result[MountRegistryEntry, @ramdisk.DreamscapeError] {
  if dev_id <= 0L {
    return Err(MountInvalid("cannot register non-positive mount dev_id"))
  }
  if fs_magic != @ramdisk.TMPFS_MAGIC {
    return Err(
      MountInvalid(
        "refusing to register non-tmpfs mount (fs_magic=" +
        fs_magic.to_string() +
        ", expected TMPFS_MAGIC=" +
        @ramdisk.TMPFS_MAGIC.to_string() +
        ")",
      ),
    )
  }
  let resolved_mnt_id = if mnt_id > 0L {
    mnt_id
  } else {
    match @ramdisk.stat_mount_id(mount_path) {
      Ok(id) => id
      Err(_) => 0L
    }
  }
  with_state_lock(fn() {
    let reg = match load_mount_registry() {
      Ok(r) => r
      Err(e) => return Err(e)
    }
    let entry : MountRegistryEntry = {
      mount_path,
      expected_dev_id: dev_id,
      expected_mnt_id: resolved_mnt_id,
      fs_magic,
      registered_ms: @ramdisk.clock_realtime_ms(),
    }
    let next_entries : Array[MountRegistryEntry] = []
    let mut replaced = false
    for existing in reg.entries {
      if existing.mount_path == mount_path {
        next_entries.push(entry)
        replaced = true
      } else {
        next_entries.push(existing)
      }
    }
    if !replaced {
      next_entries.push(entry)
    }
    match save_mount_registry({ version: 2, entries: next_entries }) {
      Err(e) => Err(e)
      Ok(_) => Ok(entry)
    }
  })
}

///|
fn lookup_expected_mount_identity(
  mount_path : String,
) -> Result[(Int64, Int64)?, @ramdisk.DreamscapeError] {
  let reg = match load_mount_registry() {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  for entry in reg.entries {
    if entry.mount_path == mount_path {
      if entry.expected_dev_id > 0L && entry.fs_magic == @ramdisk.TMPFS_MAGIC {
        return Ok(Some((entry.expected_dev_id, entry.expected_mnt_id)))
      } else {
        return Ok(None)
      }
    }
  }
  Ok(None)
}

///|
fn lookup_expected_mount_dev_id(
  mount_path : String,
) -> Result[Int64?, @ramdisk.DreamscapeError] {
  match lookup_expected_mount_identity(mount_path) {
    Ok(Some((dev, _))) => Ok(Some(dev))
    Ok(None) => Ok(None)
    Err(e) => Err(e)
  }
}

///|
fn live_mount_stat(mount_path : String) -> @ramdisk.MountStat? {
  match cli_mount_stat_override.val {
    Some(ms) => Some(ms)
    None =>
      match @ramdisk.stat_mount(mount_path) {
        Ok(ms) => Some(ms)
        Err(_) => None
      }
  }
}

///|
fn verify_registered_tmpfs_mount(
  mount_path : String,
) -> Result[(Int64, @ramdisk.MountStat), @ramdisk.DreamscapeError] {
  let (expected_dev, expected_mnt_id) = match
    lookup_expected_mount_identity(mount_path) {
    Err(e) => return Err(e)
    Ok(Some(pair)) => pair
    Ok(None) =>
      return Err(
        MountInvalid(
          "mount '" +
          mount_path +
          "' is not registered in " +
          mount_registry_path() +
          " (run owner-approved 'setup --register-mount' first)",
        ),
      )
  }
  let ms = match live_mount_stat(mount_path) {
    Some(s) => s
    None =>
      return Err(MountInvalid("cannot stat target scratch mount: " + mount_path))
  }
  if !ms.is_tmpfs || ms.fs_magic != @ramdisk.TMPFS_MAGIC {
    return Err(
      MountInvalid(
        "target mount '" +
        mount_path +
        "' is not a verified tmpfs (fs_magic=" +
        ms.fs_magic.to_string() +
        ")",
      ),
    )
  }
  if ms.dev_id <= 0L || ms.dev_id != expected_dev {
    return Err(
      MountInvalid(
        "mount device identity mismatch for '" +
        mount_path +
        "' (observed dev_id=" +
        ms.dev_id.to_string() +
        ", registered expected_dev_id=" +
        expected_dev.to_string() +
        ")",
      ),
    )
  }
  if cli_mount_stat_override.val is None && expected_mnt_id > 0L {
    match @ramdisk.stat_mount_id(mount_path) {
      Ok(live_mnt) if live_mnt == expected_mnt_id => ()
      Ok(live_mnt) =>
        return Err(
          MountInvalid(
            "mount_id mismatch for '" +
            mount_path +
            "' (observed mnt_id=" +
            live_mnt.to_string() +
            ", registered expected_mnt_id=" +
            expected_mnt_id.to_string() +
            "; bind-mount or remount rejected)",
          ),
        )
      Err(e) => return Err(e)
    }
  }
  Ok((expected_dev, ms))
}

// ============================================================================
// Persisted Worktree-to-Workspace Registry (`state_dir/worktree_registry.json`)
// ============================================================================

///|
#derive(ToJson, FromJson)
struct WorktreeRegistryEntry {
  workspace_id : String
  worktree_path : String
  repo_dir : String
  branch : String
  registered_ms : Int64
}

///|
#derive(ToJson, FromJson)
struct WorktreeRegistryFile {
  version : Int
  entries : Array[WorktreeRegistryEntry]
}

///|
fn load_worktree_registry() -> Result[WorktreeRegistryFile, @ramdisk.DreamscapeError] {
  let path = worktree_registry_path()
  if !@ramdisk.path_exists(path) {
    return Ok({ version: 1, entries: [] })
  }
  if @ramdisk.is_symlink(path) {
    return Err(WorkspaceScopeError("refusing symlink worktree registry"))
  }
  let raw = match @ramdisk.read_file_text(path, max_bytes=2_097_152) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let val = try @json.parse(raw, reject_duplicate_keys=true) catch {
    _ => return Err(CorruptStorage("corrupt worktree_registry.json"))
  }
  try Ok(@json.from_json(val)) catch {
    _ => Err(CorruptStorage("invalid schema in worktree_registry.json"))
  }
}

///|
fn save_worktree_registry(
  file : WorktreeRegistryFile,
) -> Result[Unit, @ramdisk.DreamscapeError] {
  match ensure_state_root_dir() {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  @ramdisk.write_file_atomic(
    worktree_registry_path(),
    @json.to_json(file).stringify() + "\n",
    mode=0o600,
  )
}

///|
fn register_worktree_binding(
  workspace_id : String,
  worktree_path : String,
  repo_dir : String,
  branch : String,
) -> Result[WorktreeRegistryEntry, @ramdisk.DreamscapeError] {
  let canon_wt = match canonicalize_existing_path(worktree_path) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  let canon_repo = match canonicalize_existing_path(repo_dir) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  with_state_lock(fn() {
    let reg = match load_worktree_registry() {
      Ok(r) => r
      Err(e) => return Err(e)
    }
    let entry : WorktreeRegistryEntry = {
      workspace_id,
      worktree_path: canon_wt,
      repo_dir: canon_repo,
      branch,
      registered_ms: @ramdisk.clock_realtime_ms(),
    }
    let next_entries : Array[WorktreeRegistryEntry] = []
    let mut replaced = false
    for existing in reg.entries {
      if existing.worktree_path == canon_wt {
        next_entries.push(entry)
        replaced = true
      } else {
        next_entries.push(existing)
      }
    }
    if !replaced {
      next_entries.push(entry)
    }
    match save_worktree_registry({ version: 1, entries: next_entries }) {
      Err(e) => Err(e)
      Ok(_) => Ok(entry)
    }
  })
}

///|
fn unregister_worktree_binding(
  worktree_path : String,
) -> Result[Unit, @ramdisk.DreamscapeError] {
  let target = match canonicalize_existing_path(worktree_path) {
    Ok(p) => p
    Err(_) => worktree_path
  }
  with_state_lock(fn() {
    let reg = match load_worktree_registry() {
      Ok(r) => r
      Err(e) => return Err(e)
    }
    let next_entries : Array[WorktreeRegistryEntry] = []
    for existing in reg.entries {
      if existing.worktree_path != target && existing.worktree_path != worktree_path {
        next_entries.push(existing)
      }
    }
    save_worktree_registry({ version: 1, entries: next_entries })
  })
}

///|
/// Verifies that `worktree_path` is a non-symlink directory registered to
/// `expected_workspace` in `worktree_registry.json` and still linked to its
/// registered Git repository (`Sol New High 3`, `Fable N8`).
fn verify_worktree_belongs_to_workspace(
  expected_workspace : String,
  worktree_path : String,
) -> Result[WorktreeRegistryEntry, @ramdisk.DreamscapeError] {
  if @ramdisk.is_symlink(worktree_path) {
    return Err(
      WorkspaceScopeError("refusing symlink worktree target: " + worktree_path),
    )
  }
  let canon_wt = match canonicalize_existing_path(worktree_path) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  let reg = match load_worktree_registry() {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  let mut matched : WorktreeRegistryEntry? = None
  for entry in reg.entries {
    if entry.worktree_path == canon_wt {
      matched = Some(entry)
      break
    }
  }
  let bound = match matched {
    None =>
      return Err(
        WorkspaceScopeError(
          "worktree '" +
          canon_wt +
          "' is not registered under workspace '" +
          expected_workspace +
          "' (create via 'worktree add --workspace " +
          expected_workspace +
          "' first)",
        ),
      )
    Some(e) => e
  }
  if bound.workspace_id != expected_workspace {
    return Err(
      WorkspaceScopeError(
        "cross-workspace commit refused: worktree '" +
        canon_wt +
        "' is registered to workspace '" +
        bound.workspace_id +
        "', not '" +
        expected_workspace +
        "'",
      ),
    )
  }
  let st = match @ramdisk.worktree_status(canon_wt) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  if st.common_git_dir.length() == 0 {
    return Err(
      WorkspaceScopeError(
        "worktree '" + canon_wt + "' has no verifiable durable Git repository",
      ),
    )
  }
  let live_repo = derive_repo_from_common_git_dir(st.common_git_dir)
  let canon_live_repo = match canonicalize_existing_path(live_repo) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  if canon_live_repo != bound.repo_dir {
    return Err(
      WorkspaceScopeError(
        "worktree '" +
        canon_wt +
        "' repository binding mismatch (live='" +
        canon_live_repo +
        "', registered='" +
        bound.repo_dir +
        "')",
      ),
    )
  }
  Ok(bound)
}

// ============================================================================
// Persisted Workspace Registry (`state_dir/workspace_registry.json`)
// ============================================================================

///|
#derive(ToJson, FromJson)
struct WorkspaceRegistryEntryJson {
  workspace_id : String
  trusted_scope : String
  ssd_db_path : String
  ram_mirror_dir : String
  backup_dir : String
  registered_ms : Int64
  active : Bool
}

///|
#derive(ToJson, FromJson)
struct WorkspaceRegistryFile {
  version : Int
  entries : Array[WorkspaceRegistryEntryJson]
}

///|
fn load_workspace_registry_file() -> Result[WorkspaceRegistryFile, @ramdisk.DreamscapeError] {
  let path = workspace_registry_path()
  if !@ramdisk.path_exists(path) {
    return Ok({ version: 1, entries: [] })
  }
  if @ramdisk.is_symlink(path) {
    return Err(WorkspaceScopeError("refusing symlink workspace registry"))
  }
  let raw = match @ramdisk.read_file_text(path, max_bytes=2_097_152) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let val = try @json.parse(raw, reject_duplicate_keys=true) catch {
    _ => return Err(CorruptStorage("corrupt workspace_registry.json"))
  }
  try Ok(@json.from_json(val)) catch {
    _ => Err(CorruptStorage("invalid schema in workspace_registry.json"))
  }
}

///|
fn save_workspace_registry_file(
  file : WorkspaceRegistryFile,
) -> Result[Unit, @ramdisk.DreamscapeError] {
  match ensure_state_root_dir() {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  @ramdisk.write_file_atomic(
    workspace_registry_path(),
    @json.to_json(file).stringify() + "\n",
    mode=0o600,
  )
}

///|
fn build_ramdisk_workspace_registry(
  file : WorkspaceRegistryFile,
) -> Result[@ramdisk.WorkspaceRegistry, @ramdisk.DreamscapeError] {
  let reg = @ramdisk.WorkspaceRegistry::new()
  for e in file.entries {
    match
      reg.register({
        workspace_id: e.workspace_id,
        trusted_scope: e.trusted_scope,
        ssd_db_path: e.ssd_db_path,
        ram_mirror_dir: e.ram_mirror_dir,
        backup_dir: e.backup_dir,
        registered_ms: e.registered_ms,
        active: e.active,
      }) {
      Err(err) => return Err(err)
      Ok(_) => ()
    }
  }
  Ok(reg)
}

///|
fn register_cli_workspace(
  workspace : String,
) -> Result[(WorkspaceRegistryEntryJson, @ramdisk.WorkspaceRegistry), @ramdisk.DreamscapeError] {
  with_state_lock(fn() {
    let file = match load_workspace_registry_file() {
      Ok(f) => f
      Err(e) => return Err(e)
    }
    let expected_db = workspace_authority_db_path(workspace)
    for existing in file.entries {
      if existing.workspace_id == workspace {
        if !existing.active {
          return Err(
            WorkspaceScopeError("workspace '" + workspace + "' is deactivated"),
          )
        }
        if existing.ssd_db_path != expected_db {
          return Err(
            WorkspaceScopeError(
              "registered ssd_db_path mismatch for workspace '" + workspace + "'",
            ),
          )
        }
        let reg = match build_ramdisk_workspace_registry(file) {
          Ok(r) => r
          Err(e) => return Err(e)
        }
        return Ok((existing, reg))
      }
    }
    let entry : WorkspaceRegistryEntryJson = {
      workspace_id: workspace,
      trusted_scope: "cli:" + workspace,
      ssd_db_path: expected_db,
      ram_mirror_dir: @ramdisk.path_join(get_scratch_mount(), "context/" + workspace),
      backup_dir: @ramdisk.path_join(workspace_state_dir(workspace), "backups"),
      registered_ms: @ramdisk.clock_realtime_ms(),
      active: true,
    }
    let next_entries : Array[WorkspaceRegistryEntryJson] = []
    for existing in file.entries {
      next_entries.push(existing)
    }
    next_entries.push(entry)
    let next_file : WorkspaceRegistryFile = { version: 1, entries: next_entries }
    let reg = match build_ramdisk_workspace_registry(next_file) {
      Ok(r) => r
      Err(e) => return Err(e)
    }
    match save_workspace_registry_file(next_file) {
      Err(e) => Err(e)
      Ok(_) => Ok((entry, reg))
    }
  })
}

///|
/// Resolves workspace registration for read/recall.
/// Refuses unregistered workspaces rather than synthesizing a trusted scope (`Sol H3`, `Fable N2`).
/// Returns `(trusted_scope, ssd_db_path, is_registered_for_projection, registry)`.
fn resolve_cli_workspace_for_read(
  workspace : String,
) -> Result[(String, String, Bool, @ramdisk.WorkspaceRegistry), @ramdisk.DreamscapeError] {
  let file = match load_workspace_registry_file() {
    Ok(f) => f
    Err(e) => return Err(e)
  }
  let reg = match build_ramdisk_workspace_registry(file) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  let expected_db = workspace_authority_db_path(workspace)
  match reg.get(workspace) {
    Some(entry) =>
      match reg.verify_access(workspace, entry.trusted_scope, expected_db_path=expected_db) {
        Err(e) => Err(e)
        Ok(verified) => Ok((verified.trusted_scope, verified.ssd_db_path, true, reg))
      }
    None =>
      Err(
        WorkspaceScopeError(
          "unregistered workspace '" +
          workspace +
          "' (refusing to synthesize trusted scope; register via owner-authenticated 'context pin' or 'kg ingest' first)",
        ),
      )
  }
}

// ============================================================================
// Persisted PrivilegeDispatcher Owner Auth (`state_dir/owner_auth/`)
// ============================================================================

///|
#derive(ToJson, FromJson)
struct CliOwnerAckWire {
  action : String
  mount_path : String
  size_bytes : Int64
  swap_policy : String
  nonce : String
  expires_boottime_ms : Int64
  signature_hex : String
}

///|
#derive(ToJson, FromJson)
struct ConsumedNonceEntry {
  nonce : String
  consumed_ms : Int64
}

///|
#derive(ToJson, FromJson)
struct ConsumedNoncesFile {
  version : Int
  entries : Array[ConsumedNonceEntry]
}

///|
fn parse_privileged_action_label(
  raw : String,
) -> Result[@ramdisk.PrivilegedAction, @ramdisk.DreamscapeError] {
  match raw {
    "setup_mount" => Ok(SetupMount)
    "resize_mount" => Ok(ResizeMount)
    "teardown_mount" => Ok(TeardownMount)
    "force_flush" => Ok(ForceFlush)
    "override_swap" => Ok(OverrideSwap)
    _ => Err(AuthorizationDenied("unknown privileged action in owner ack"))
  }
}

///|
fn parse_swap_policy_label(
  raw : String,
) -> Result[@ramdisk.SwapPolicy, @ramdisk.DreamscapeError] {
  match raw {
    "noswap" => Ok(NoSwap)
    "swap_approved" => Ok(OwnerApprovedSwap)
    _ => Err(AuthorizationDenied("unknown swap_policy in owner ack"))
  }
}

///|
fn resolve_owner_signing_key_path() -> Result[String, @ramdisk.DreamscapeError] {
  if cli_owner_key_file_override.val.length() > 0 {
    return match
      validate_cli_path(
        cli_owner_key_file_override.val,
        "DREAMSCAPE_OWNER_KEY_FILE",
        require_abs=true,
      ) {
      Ok(p) => Ok(p)
      Err(e) => Err(AuthorizationDenied(e.message()))
    }
  }
  match @env.get_env_var("DREAMSCAPE_OWNER_KEY_FILE") {
    Some(p) if p.length() > 0 => {
      if @ramdisk.getuid() != @ramdisk.geteuid() {
        return Err(
          AuthorizationDenied(
            "DREAMSCAPE_OWNER_KEY_FILE ignored when real and effective UID differ",
          ),
        )
      }
      match validate_cli_path(p, "DREAMSCAPE_OWNER_KEY_FILE", require_abs=true) {
        Ok(valid) => Ok(valid)
        Err(e) => Err(AuthorizationDenied(e.message()))
      }
    }
    _ => Ok(owner_signing_key_path())
  }
}

///|
/// Loads an explicitly owner-provisioned HMAC signing key (`0400`/`0600`).
/// NEVER auto-creates the key during verification; fails closed if missing,
/// symlinked, foreign-owned, or group/world-accessible (`Sol H3`, `Fable N2`).
fn load_owner_signing_key_existing() -> Result[String, @ramdisk.DreamscapeError] {
  let path = match resolve_owner_signing_key_path() {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  if @ramdisk.is_symlink(path) {
    return Err(AuthorizationDenied("refusing symlink owner signing key"))
  }
  if !@ramdisk.is_file(path) {
    return Err(
      AuthorizationDenied(
        "owner ack key not provisioned at '" +
        path +
        "' (provision an owner-only 0400/0600 key file or set DREAMSCAPE_OWNER_KEY_FILE)",
      ),
    )
  }
  match verify_path_owned_by_current_uid(path, false) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match @ramdisk.file_mode(path) {
    Err(e) =>
      return Err(
        AuthorizationDenied(
          "failed to inspect owner signing key permissions: " + e.message(),
        ),
      )
    Ok(mode) =>
      if (mode & 0o077) != 0 {
        return Err(
          AuthorizationDenied(
            "owner signing key '" +
            path +
            "' has group/other permissions; require owner-only 0400 or 0600",
          ),
        )
      }
  }
  let raw = match @ramdisk.read_file_text(path, max_bytes=4096) {
    Ok(s) => trim_ascii_whitespace(s)
    Err(e) => return Err(e)
  }
  if raw.length() < 32 {
    return Err(CorruptStorage("persisted owner signing key is invalid"))
  }
  Ok(raw)
}

///|
fn load_owner_consumed_nonces() -> Result[Array[ConsumedNonceEntry], @ramdisk.DreamscapeError] {
  let path = owner_nonces_path()
  if !@ramdisk.path_exists(path) {
    return Ok([])
  }
  if @ramdisk.is_symlink(path) {
    return Err(AuthorizationDenied("refusing symlink consumed nonce ledger"))
  }
  let raw = match @ramdisk.read_file_text(path, max_bytes=2_097_152) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let val = try @json.parse(raw, reject_duplicate_keys=true) catch {
    _ => return Err(CorruptStorage("corrupt consumed_nonces.json"))
  }
  let parsed : ConsumedNoncesFile = try @json.from_json(val) catch {
    _ => return Err(CorruptStorage("invalid schema in consumed_nonces.json"))
  }
  Ok(parsed.entries)
}

///|
fn save_owner_consumed_nonces(
  entries : Array[ConsumedNonceEntry],
) -> Result[Unit, @ramdisk.DreamscapeError] {
  match ensure_state_root_dir() {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match @ramdisk.mkdir_p(owner_auth_dir(), mode=0o700) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let file : ConsumedNoncesFile = { version: 1, entries }
  @ramdisk.write_file_atomic(
    owner_nonces_path(),
    @json.to_json(file).stringify() + "\n",
    mode=0o600,
  )
}

///|
fn make_cli_privilege_dispatcher() -> Result[@ramdisk.PrivilegeDispatcher, @ramdisk.DreamscapeError] {
  let key = match load_owner_signing_key_existing() {
    Ok(k) => k
    Err(e) => return Err(e)
  }
  @ramdisk.PrivilegeDispatcher::new(key)
}

///|
fn parse_cli_owner_ack_wire(
  raw : String,
) -> Result[@ramdisk.OwnerAck, @ramdisk.DreamscapeError] {
  let val = try @json.parse(raw, reject_duplicate_keys=true) catch {
    _ => return Err(AuthorizationDenied("malformed --owner-ack JSON"))
  }
  let wire : CliOwnerAckWire = try @json.from_json(val) catch {
    _ => return Err(AuthorizationDenied("invalid --owner-ack schema"))
  }
  let action = match parse_privileged_action_label(wire.action) {
    Ok(a) => a
    Err(e) => return Err(e)
  }
  let swap_policy = match parse_swap_policy_label(wire.swap_policy) {
    Ok(sp) => sp
    Err(e) => return Err(e)
  }
  Ok({
    action,
    mount_path: wire.mount_path,
    size_bytes: wire.size_bytes,
    swap_policy,
    nonce: wire.nonce,
    expires_boottime_ms: wire.expires_boottime_ms,
    signature_hex: wire.signature_hex,
  })
}

///|
/// Verifies an owner-signed HMAC `--owner-ack` against the exact action and binding
/// target via `PrivilegeDispatcher`, enforcing single-use nonce persistence on disk.
fn verify_and_consume_cli_owner_ack(
  raw_ack_json : String,
  action : @ramdisk.PrivilegedAction,
  binding_path : String,
  size_bytes : Int64,
  swap_policy : @ramdisk.SwapPolicy,
  reason : String,
) -> Result[@ramdisk.AuthorizedDispatch, @ramdisk.DreamscapeError] {
  let req : @ramdisk.PrivilegedRequest = {
    actor: Owner,
    action,
    mount_path: binding_path,
    size_bytes,
    swap_policy,
    reason,
  }
  if raw_ack_json.length() == 0 {
    let preview = @ramdisk.build_privilege_preview_plan(req)
    return Err(OwnerActionRequired(preview.to_json()))
  }
  let ack = match parse_cli_owner_ack_wire(raw_ack_json) {
    Ok(a) => a
    Err(e) => return Err(e)
  }
  with_state_lock(fn() {
    let consumed = match load_owner_consumed_nonces() {
      Ok(c) => c
      Err(e) => return Err(e)
    }
    for entry in consumed {
      if entry.nonce == ack.nonce {
        return Err(
          AuthorizationDenied("owner ack nonce already consumed (replay rejected)"),
        )
      }
    }
    let dispatcher = match make_cli_privilege_dispatcher() {
      Ok(d) => d
      Err(e) => return Err(e)
    }
    let now_ms = cli_now_boottime_ms()
    let auth = match dispatcher.authorize_and_consume(req, Some(ack), now_ms) {
      Ok(a) => a
      Err(e) => return Err(e)
    }
    consumed.push({ nonce: auth.nonce, consumed_ms: auth.verified_at_boottime_ms })
    match save_owner_consumed_nonces(consumed) {
      Err(e) => Err(e)
      Ok(_) => Ok(auth)
    }
  })
}

// ============================================================================
// Persisted CLI LeaseBroker (`state_dir/broker/`) & Exit-5 Dispatch Gate
// ============================================================================

///|
#derive(ToJson, FromJson)
struct CliBrokerKeyFile {
  broker_instance_id : String
  signing_key : String
}

///|
#derive(ToJson, FromJson)
struct CliBrokerWorkspaceRec {
  workspace_id : String
  authority_view_rev : Int64
  pin_digest : String
}

///|
#derive(ToJson, FromJson)
struct CliAdapterCapabilitiesJson {
  adapter_kind : String
  adapter_name : String
  governs_prompt_dispatch : Bool
  governs_tool_dispatch : Bool
  has_unmanaged_tool_surface : Bool
  observes_session_start : Bool
  has_pre_compact_boundary : Bool
  pre_compact_can_veto : Bool
  observes_post_compact : Bool
  observes_stop : Bool
  observes_session_close : Bool
  has_compensating_broker_boundary : Bool
  trusted_launch_identity : Bool
  supported_native_events : Array[String]
}

///|
fn cli_adapter_capabilities_from_lib(
  c : @ramdisk.AdapterCapabilities,
) -> CliAdapterCapabilitiesJson {
  {
    adapter_kind: c.adapter_kind.label(),
    adapter_name: c.adapter_name,
    governs_prompt_dispatch: c.governs_prompt_dispatch,
    governs_tool_dispatch: c.governs_tool_dispatch,
    has_unmanaged_tool_surface: c.has_unmanaged_tool_surface,
    observes_session_start: c.observes_session_start,
    has_pre_compact_boundary: c.has_pre_compact_boundary,
    pre_compact_can_veto: c.pre_compact_can_veto,
    observes_post_compact: c.observes_post_compact,
    observes_stop: c.observes_stop,
    observes_session_close: c.observes_session_close,
    has_compensating_broker_boundary: c.has_compensating_broker_boundary,
    trusted_launch_identity: c.trusted_launch_identity,
    supported_native_events: c.supported_native_events,
  }
}

///|
fn cli_adapter_capabilities_to_lib(
  c : CliAdapterCapabilitiesJson,
) -> @ramdisk.AdapterCapabilities {
  match @ramdisk.AdapterKind::from_str(c.adapter_kind) {
    Some(kind) =>
      {
        adapter_kind: kind,
        adapter_name: c.adapter_name,
        governs_prompt_dispatch: c.governs_prompt_dispatch,
        governs_tool_dispatch: c.governs_tool_dispatch,
        has_unmanaged_tool_surface: c.has_unmanaged_tool_surface,
        observes_session_start: c.observes_session_start,
        has_pre_compact_boundary: c.has_pre_compact_boundary,
        pre_compact_can_veto: c.pre_compact_can_veto,
        observes_post_compact: c.observes_post_compact,
        observes_stop: c.observes_stop,
        observes_session_close: c.observes_session_close,
        has_compensating_broker_boundary: c.has_compensating_broker_boundary,
        trusted_launch_identity: c.trusted_launch_identity,
        supported_native_events: c.supported_native_events,
      }
    None => @ramdisk.unknown_client_profile_capabilities()
  }
}

///|
fn cli_managed_default_capabilities() -> @ramdisk.AdapterCapabilities {
  {
    adapter_kind: @ramdisk.AdapterKind::Herdr,
    adapter_name: "dreamscape-cli-managed",
    governs_prompt_dispatch: true,
    governs_tool_dispatch: true,
    has_unmanaged_tool_surface: false,
    observes_session_start: true,
    has_pre_compact_boundary: true,
    pre_compact_can_veto: true,
    observes_post_compact: true,
    observes_stop: true,
    observes_session_close: true,
    has_compensating_broker_boundary: true,
    trusted_launch_identity: true,
    supported_native_events: [
      "SessionStart", "PreCompact", "PostCompact", "PreToolUse", "Stop",
      "SessionClose",
    ],
  }
}

///|
fn cli_capabilities_for_profile(
  profile : String,
) -> Result[@ramdisk.AdapterCapabilities, @ramdisk.DreamscapeError] {
  match profile {
    "" | "cli-managed" => Ok(cli_managed_default_capabilities())
    "claude" => Ok(@ramdisk.claude_code_capabilities(trusted_launch=true))
    "codex" =>
      Ok(
        @ramdisk.codex_cli_capabilities(
          broker_covers_hosted_tools=false,
          trusted_launch=true,
        ),
      )
    "codex-enforced" =>
      Ok(
        @ramdisk.codex_cli_capabilities(
          broker_covers_hosted_tools=true,
          trusted_launch=true,
        ),
      )
    "antigravity" =>
      Ok(
        @ramdisk.antigravity_cli_capabilities(
          with_compensating_broker_boundary=false,
          trusted_launch=true,
        ),
      )
    "antigravity-enforced" =>
      Ok(
        @ramdisk.antigravity_cli_capabilities(
          with_compensating_broker_boundary=true,
          trusted_launch=true,
        ),
      )
    "unknown" => Ok(@ramdisk.unknown_client_profile_capabilities())
    _ => Err(InvalidInput("unknown client profile: " + profile))
  }
}

///|
#derive(ToJson, FromJson)
struct CliBrokerSessionRec {
  session_id : String
  launch_id : String
  workspace_id : String
  cell_id : String
  authenticated_scope : String
  compaction_epoch : Int64
  lifecycle_fence_epoch : Int64
  fenced : Bool
  fence_reason : String
  capabilities : CliAdapterCapabilitiesJson
  last_delivery_id : String
  authority_view_rev : Int64
  active_lease_fingerprint : String
  issued_boottime_ms : Int64
  issued_turns : Int64
  issued_tokens : Int64
  current_turns : Int64
  current_tokens : Int64
  pin_digest : String
  packet_digest : String
  policy_version : String
  closed : Bool
  disconnected : Bool
  generation_seq : Int64
}

///|
#derive(ToJson, FromJson)
struct CliPendingDeliveryRec {
  delivery_id : String
  workspace_id : String
  session_id : String
  launch_id : String
  expected_epoch : Int64
  authority_generation : Int64
  authority_view_rev : Int64
  pre_digest : String
  created_generation_seq : Int64
}

///|
#derive(ToJson, FromJson)
struct CliBrokerStateFile {
  version : Int
  workspaces : Array[CliBrokerWorkspaceRec]
  sessions : Array[CliBrokerSessionRec]
  consumed_dispatches : Array[String]
  pending_deliveries : Array[CliPendingDeliveryRec]
}

///|
#derive(ToJson, FromJson)
struct CliLeaseWire {
  broker_instance_id : String
  launch_id : String
  workspace_id : String
  cell_id : String
  session_id : String
  authenticated_scope : String
  compaction_epoch : Int64
  authority_view_rev : Int64
  pin_digest : String
  packet_digest : String
  policy_version : String
  issued_boottime_ms : Int64
  issued_turns : Int64
  issued_tokens : Int64
  signature_hex : String
}

///|
fn cli_lease_wire_to_payload(wire : CliLeaseWire) -> @ramdisk.LeasePayload {
  {
    broker_instance_id: wire.broker_instance_id,
    launch_id: wire.launch_id,
    workspace_id: wire.workspace_id,
    cell_id: wire.cell_id,
    session_id: wire.session_id,
    authenticated_scope: wire.authenticated_scope,
    compaction_epoch: wire.compaction_epoch,
    authority_view_rev: wire.authority_view_rev,
    pin_digest: wire.pin_digest,
    packet_digest: wire.packet_digest,
    policy_version: wire.policy_version,
    issued_boottime_ms: wire.issued_boottime_ms,
    issued_turns: wire.issued_turns,
    issued_tokens: wire.issued_tokens,
  }
}

///|
fn cli_lease_fingerprint(signature_hex : String) -> String {
  @ramdisk.sha256_hex("selune.lease.fp.v1|" + signature_hex)
}

///|
fn load_or_init_cli_broker_key() -> Result[CliBrokerKeyFile, @ramdisk.DreamscapeError] {
  with_state_lock(fn() {
    let path = broker_key_path()
    if @ramdisk.is_symlink(path) {
      return Err(LeaseTampered("refusing symlink broker key file"))
    }
    if @ramdisk.is_file(path) {
      let raw = match @ramdisk.read_file_text(path, max_bytes=16384) {
        Ok(s) => s
        Err(_) => return Err(LeaseTampered("failed to read CLI broker key"))
      }
      let val = try @json.parse(raw, reject_duplicate_keys=true) catch {
        _ => return Err(LeaseTampered("corrupt CLI broker key JSON"))
      }
      let parsed : CliBrokerKeyFile = try @json.from_json(val) catch {
        _ => return Err(LeaseTampered("invalid CLI broker key schema"))
      }
      if parsed.broker_instance_id.length() == 0 ||
        parsed.signing_key.length() < 32 {
        return Err(LeaseTampered("CLI broker key material is incomplete"))
      }
      return Ok(parsed)
    }
    match @ramdisk.mkdir_p(broker_dir(), mode=0o700) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
    let seed_hash = match generate_cli_secret_hex("broker-instance-id") {
      Ok(h) => h
      Err(e) => return Err(e)
    }
    let signing_key = match generate_cli_secret_hex("broker-signing-key") {
      Ok(k) => k
      Err(e) => return Err(e)
    }
    let inst_chars = seed_hash.to_array()
    let sb = StringBuilder()
    sb.write_string("brk-")
    let lim = if inst_chars.length() < 24 { inst_chars.length() } else { 24 }
    for i = 0; i < lim; i = i + 1 {
      sb.write_char(inst_chars[i])
    }
    let key_file : CliBrokerKeyFile = {
      broker_instance_id: sb.to_string(),
      signing_key,
    }
    match
      @ramdisk.write_file_atomic(
        path,
        @json.to_json(key_file).stringify() + "\n",
        mode=0o600,
      ) {
      Err(e) => Err(e)
      Ok(_) => Ok(key_file)
    }
  })
}

///|
fn load_cli_broker_key_existing() -> Result[CliBrokerKeyFile, @ramdisk.DreamscapeError] {
  let path = broker_key_path()
  if @ramdisk.is_symlink(path) {
    return Err(LeaseTampered("refusing symlink broker key file"))
  }
  if !@ramdisk.is_file(path) {
    return Err(
      LeaseExpired(
        "no active CLI broker state; run 'context recall --workspace ID --issue-lease --session SID' first",
      ),
    )
  }
  let raw = match @ramdisk.read_file_text(path, max_bytes=16384) {
    Ok(s) => s
    Err(_) => return Err(LeaseTampered("failed to read CLI broker key"))
  }
  let val = try @json.parse(raw, reject_duplicate_keys=true) catch {
    _ => return Err(LeaseTampered("corrupt CLI broker key JSON"))
  }
  let parsed : CliBrokerKeyFile = try @json.from_json(val) catch {
    _ => return Err(LeaseTampered("invalid CLI broker key schema"))
  }
  if parsed.broker_instance_id.length() == 0 || parsed.signing_key.length() < 32 {
    return Err(LeaseTampered("CLI broker key material is incomplete"))
  }
  Ok(parsed)
}

///|
fn load_cli_broker_state() -> Result[CliBrokerStateFile, @ramdisk.DreamscapeError] {
  let path = broker_state_path()
  if !@ramdisk.path_exists(path) {
    return Ok({
      version: 2,
      workspaces: [],
      sessions: [],
      consumed_dispatches: [],
      pending_deliveries: [],
    })
  }
  if @ramdisk.is_symlink(path) {
    return Err(LeaseTampered("refusing symlink CLI broker state file"))
  }
  let raw = match @ramdisk.read_file_text(path, max_bytes=4_194_304) {
    Ok(s) => s
    Err(_) => return Err(LeaseTampered("failed to read CLI broker state"))
  }
  let val = try @json.parse(raw, reject_duplicate_keys=true) catch {
    _ => return Err(LeaseTampered("corrupt CLI broker state JSON"))
  }
  let normalized = match val {
    Object(obj) =>
      if obj.contains("pending_deliveries") {
        val
      } else {
        let upgraded : Map[String, Json] = Map([])
        for k, v in obj {
          upgraded[k] = v
        }
        upgraded["pending_deliveries"] = Json::array([])
        Json::object(upgraded)
      }
    _ => val
  }
  try Ok(@json.from_json(normalized)) catch {
    _ => Err(LeaseTampered("invalid CLI broker state schema"))
  }
}

///|
fn save_cli_broker_state(
  state : CliBrokerStateFile,
) -> Result[Unit, @ramdisk.DreamscapeError] {
  match ensure_state_root_dir() {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match @ramdisk.mkdir_p(broker_dir(), mode=0o700) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  @ramdisk.write_file_atomic(
    broker_state_path(),
    @json.to_json(state).stringify() + "\n",
    mode=0o600,
  )
}

///|
/// Reads the live authoritative SSD `(generation, authority_view_rev)` strictly fail-closed
/// (`Sol New High 4`, `Fable N4`, `Sol H2`). Any symlink, missing DB, open failure, prepare
/// failure, bind failure, or missing `workspace_meta` row fails closed immediately with
/// `StorageError` — NEVER falls back to a stale persisted broker revision.
fn read_live_ssd_authority_state_strict(
  workspace : String,
) -> Result[(Int64, Int64), @ramdisk.DreamscapeError] {
  let ssd_db_path = workspace_authority_db_path(workspace)
  if @ramdisk.is_symlink(ssd_db_path) {
    return Err(
      StorageError(
        "refusing symlink live SSD authority database during verification: " +
        ssd_db_path,
      ),
    )
  }
  if !@ramdisk.is_file(ssd_db_path) {
    return Err(
      StorageError(
        "live SSD authority database missing for workspace '" +
        workspace +
        "' at " +
        ssd_db_path,
      ),
    )
  }
  let ro_db = match @ramdisk.sql_open(ssd_db_path, read_only=true) {
    Ok(d) => d
    Err(e) =>
      return Err(
        StorageError(
          "failed to open live SSD authority database for workspace '" +
          workspace +
          "': " +
          e.message(),
        ),
      )
  }
  defer ro_db.close()
  let st = match
    ro_db.prepare(
      "SELECT generation, authority_view_rev FROM workspace_meta WHERE workspace_id = ?1;",
    ) {
    Ok(s) => s
    Err(e) =>
      return Err(
        StorageError(
          "failed to prepare live SSD authority query for workspace '" +
          workspace +
          "': " +
          e.message(),
        ),
      )
  }
  defer st.finalize()
  match st.bind_text(1, workspace) {
    Err(e) =>
      return Err(
        StorageError(
          "failed to bind live SSD authority query for workspace '" +
          workspace +
          "': " +
          e.message(),
        ),
      )
    Ok(_) => ()
  }
  if st.step() != @ramdisk.SQLITE_ROW {
    return Err(
      StorageError(
        "live SSD authority workspace_meta row missing or unreadable for workspace '" +
        workspace +
        "'",
      ),
    )
  }
  Ok((st.col_int64(0), st.col_int64(1)))
}

///|
fn read_live_ssd_authority_generation_strict(
  workspace : String,
) -> Result[Int64, @ramdisk.DreamscapeError] {
  match read_live_ssd_authority_state_strict(workspace) {
    Ok((gen, _rev)) => Ok(gen)
    Err(e) => Err(e)
  }
}

///|
/// Reconstructs a `@ramdisk.LeaseBroker` using the session's persisted
/// `AdapterCapabilities` and replayed `compaction_epoch` (`Sol H1`, `Sol H2`).
fn reconstruct_cli_lib_broker(
  cfg : @ramdisk.BrokerConfig,
  entropy_seed : String,
  workspace : String,
  authority_view_rev : Int64,
  pin_digest : String,
  session_id : String,
  launch_id : String,
  cell_id : String,
  trusted_scope : String,
  caps : @ramdisk.AdapterCapabilities,
  compaction_epoch : Int64,
  closed : Bool,
  disconnected : Bool,
) -> Result[@ramdisk.LeaseBroker, @ramdisk.DreamscapeError] {
  if compaction_epoch < 0L || compaction_epoch > 1024L {
    return Err(
      LeaseTampered(
        "invalid or excessive persisted compaction_epoch: " +
        compaction_epoch.to_string(),
      ),
    )
  }
  let broker = @ramdisk.LeaseBroker::new(config=cfg, entropy_seed~)
  match
    broker.set_workspace_authority(
      workspace,
      authority_view_rev,
      pin_digest,
      pin_summary="cli",
    ) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match
    broker.register_session(
      session_id,
      launch_id,
      workspace,
      cell_id,
      trusted_scope,
      caps,
    ) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let mut ep = 0L
  let mut ev_seq = 1L
  while ep < compaction_epoch {
    let cid = "replay-cycle-" + ep.to_string()
    match
      broker.handle_pre_compact(
        session_id,
        "replay-pre-" + ep.to_string(),
        true,
        cycle_id=cid,
        event_seq=ev_seq,
      ) {
      Err(denial) => return Err(denial.reason.to_error(denial.message))
      Ok(o) =>
        if o.ignored_late_event {
          return Err(
            LeaseTampered(
              "broker replay PreCompact unexpectedly ignored as late at epoch " +
              ep.to_string(),
            ),
          )
        }
    }
    ev_seq = ev_seq + 1L
    match
      broker.handle_post_compact(
        session_id,
        "replay-post-" + ep.to_string(),
        cycle_id=cid,
        event_seq=ev_seq,
      ) {
      Err(denial) => return Err(denial.reason.to_error(denial.message))
      Ok(_) => ()
    }
    ev_seq = ev_seq + 1L
    ep = ep + 1L
  }
  if disconnected {
    match
      broker.handle_adapter_disconnect(
        session_id,
        "replay-disconnect",
        reason="persisted_disconnect",
      ) {
      Err(denial) => return Err(denial.reason.to_error(denial.message))
      Ok(_) => ()
    }
  }
  if closed {
    match
      broker.handle_session_close(
        session_id,
        "replay-close",
        true,
      ) {
      Err(denial) => return Err(denial.reason.to_error(denial.message))
      Ok(_) => ()
    }
  }
  Ok(broker)
}

///|
/// Computes the next strictly monotonic lifecycle event sequence from the
/// reconstructed `LeaseBroker` session state so synthetic/CLI fence events can
/// NEVER be dropped as late at high compaction epochs (`Sol Confirm3 High 2`).
fn broker_next_event_seq(
  broker : @ramdisk.LeaseBroker,
  session_id : String,
) -> Int64 {
  match broker.session_state(session_id) {
    Some(st) => if st.last_event_seq >= 0L { st.last_event_seq + 1L } else { 1L }
    None => 1L
  }
}

///|
fn advance_cli_broker_authority_rev(
  workspace : String,
  new_rev : Int64,
  pin_digest : String,
) -> Result[Unit, @ramdisk.DreamscapeError] {
  with_state_lock(fn() {
    if !@ramdisk.path_exists(broker_state_path()) {
      return Ok(())
    }
    let state = match load_cli_broker_state() {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    let next_ws : Array[CliBrokerWorkspaceRec] = []
    let mut updated = false
    for w in state.workspaces {
      if w.workspace_id == workspace {
        next_ws.push({
          workspace_id: workspace,
          authority_view_rev: new_rev,
          pin_digest,
        })
        updated = true
      } else {
        next_ws.push(w)
      }
    }
    if !updated {
      next_ws.push({
        workspace_id: workspace,
        authority_view_rev: new_rev,
        pin_digest,
      })
    }
    // Immediately invalidate active leases for any session bound to this workspace.
    let next_sessions : Array[CliBrokerSessionRec] = []
    for s in state.sessions {
      if s.workspace_id == workspace {
        next_sessions.push({
          ..s,
          active_lease_fingerprint: "",
          generation_seq: s.generation_seq + 1L,
        })
      } else {
        next_sessions.push(s)
      }
    }
    save_cli_broker_state({
      ..state,
      workspaces: next_ws,
      sessions: next_sessions,
    })
  })
}

///|
struct CliRecallBeginSnapshot {
  key : CliBrokerKeyFile
  broker : @ramdisk.LeaseBroker
  launch_id : String
  cell_id : String
  compaction_epoch : Int64
  lifecycle_fence_epoch : Int64
  generation_seq : Int64
  authority_generation : Int64
  authority_view_rev : Int64
  current_turns : Int64
  current_tokens : Int64
  capabilities : @ramdisk.AdapterCapabilities
  pre_delivery_id : String
  pre_digest : String
}

///|
fn abort_cli_pending_delivery(delivery_id : String) -> Unit {
  if delivery_id.length() == 0 {
    return
  }
  ignore(
    with_state_lock(fn() {
      let state = match load_cli_broker_state() {
        Ok(s) => s
        Err(e) => return Err(e)
      }
      let next_pending : Array[CliPendingDeliveryRec] = []
      let mut removed = false
      for p in state.pending_deliveries {
        if p.delivery_id == delivery_id {
          removed = true
        } else {
          next_pending.push(p)
        }
      }
      if !removed {
        return Ok(())
      }
      save_cli_broker_state({ ..state, pending_deliveries: next_pending })
    }),
  )
}

///|
/// Phase 1 of `context recall --issue-lease`: runs BEFORE hydrating/rendering
/// the packet, atomically verifies or binds `(session_id, workspace_id, launch_id)`
/// under `with_state_lock` (NEVER rebinding an existing session across workspaces),
/// calls `LeaseBroker::begin_recall_delivery` ONCE, and persists the REAL pre-render
/// pending delivery record in `broker/state.json` (`Sol H1`, `Sol H2`, `Sol New Blocker 1`).
fn begin_cli_recall_session(
  workspace : String,
  trusted_scope : String,
  session_id : String,
  authority_generation : Int64,
  authority_view_rev : Int64,
  pre_snapshot_digest : String,
  client_profile : String,
) -> Result[CliRecallBeginSnapshot, @ramdisk.DreamscapeError] {
  with_state_lock(fn() {
    let (live_gen, live_auth_rev) = match
      read_live_ssd_authority_state_strict(workspace) {
      Ok(pair) => pair
      Err(e) => return Err(e)
    }
    if live_gen != authority_generation || live_auth_rev != authority_view_rev {
      return Err(
        LeaseExpired(
          "authority changed before recall delivery began (snapshot gen=" +
          authority_generation.to_string() +
          "/rev=" +
          authority_view_rev.to_string() +
          ", live gen=" +
          live_gen.to_string() +
          "/rev=" +
          live_auth_rev.to_string() +
          "); run recall again",
        ),
      )
    }
    let key = match load_or_init_cli_broker_key() {
      Ok(k) => k
      Err(e) => return Err(e)
    }
    let state = match load_cli_broker_state() {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    let mut existing_session : CliBrokerSessionRec? = None
    for s in state.sessions {
      if s.session_id == session_id {
        existing_session = Some(s)
        break
      }
    }
    let (
      launch_id,
      cell_id,
      compaction_epoch,
      lifecycle_fence_epoch,
      cur_turns,
      cur_tokens,
      prev_gen_seq,
      caps,
      closed,
      disconnected,
      is_new_session,
    ) = match existing_session {
      Some(s) => {
        if s.closed {
          return Err(
            LeaseExpired("cannot issue lease for closed session: " + session_id),
          )
        }
        if s.disconnected {
          return Err(
            LeaseExpired(
              "cannot issue lease for disconnected session: " + session_id,
            ),
          )
        }
        if s.workspace_id != workspace {
          return Err(
            WorkspaceScopeError(
              "session '" +
              session_id +
              "' is already bound to workspace '" +
              s.workspace_id +
              "', not '" +
              workspace +
              "'",
            ),
          )
        }
        if s.launch_id.length() == 0 {
          return Err(
            LeaseTampered(
              "persisted session '" + session_id + "' has empty launch_id",
            ),
          )
        }
        let persisted_caps = cli_adapter_capabilities_to_lib(s.capabilities)
        if client_profile.length() > 0 {
          let req_caps = match cli_capabilities_for_profile(client_profile) {
            Ok(c) => c
            Err(e) => return Err(e)
          }
          if req_caps.adapter_name != persisted_caps.adapter_name {
            return Err(
              WorkspaceScopeError(
                "cannot silently change persisted client profile '" +
                persisted_caps.adapter_name +
                "' to '" +
                req_caps.adapter_name +
                "' for session '" +
                session_id +
                "'",
              ),
            )
          }
        }
        (
          s.launch_id,
          s.cell_id,
          s.compaction_epoch,
          s.lifecycle_fence_epoch,
          s.current_turns,
          s.current_tokens,
          s.generation_seq,
          persisted_caps,
          s.closed,
          s.disconnected,
          false,
        )
      }
      None => {
        let new_caps = match cli_capabilities_for_profile(client_profile) {
          Ok(c) => c
          Err(e) => return Err(e)
        }
        let launch_rand = match @ramdisk.os_random_hex(6) {
          Ok(h) => h
          Err(e) => return Err(e)
        }
        (
          "cli-launch-" + session_id + "-" + launch_rand,
          "cli-cell-" + workspace,
          0L,
          0L,
          0L,
          0L,
          1L,
          new_caps,
          false,
          false,
          true,
        )
      }
    }
    let cfg = @ramdisk.BrokerConfig::default()
    let pre_digest = if pre_snapshot_digest.length() > 0 {
      pre_snapshot_digest
    } else {
      @ramdisk.sha256_hex(
        "pre-recall|" +
        workspace +
        "|" +
        authority_generation.to_string() +
        "|" +
        authority_view_rev.to_string(),
      )
    }
    let pre_broker = match
      reconstruct_cli_lib_broker(
        cfg,
        key.broker_instance_id + "|begin|" + session_id + "|" + launch_id,
        workspace,
        authority_generation,
        pre_digest,
        session_id,
        launch_id,
        cell_id,
        trusted_scope,
        caps,
        compaction_epoch,
        closed,
        disconnected,
      ) {
      Ok(b) => b
      Err(e) => return Err(e)
    }
    let pre_rec = match
      pre_broker.begin_recall_delivery(
        session_id,
        trusted_scope,
        compaction_epoch,
        authority_generation,
        pre_digest,
        pre_digest,
      ) {
      Ok(r) => r
      Err(denial) => return Err(denial.reason.to_error(denial.message))
    }
    let next_sessions : Array[CliBrokerSessionRec] = []
    for s in state.sessions {
      next_sessions.push(s)
    }
    if is_new_session {
      next_sessions.push({
        session_id,
        launch_id,
        workspace_id: workspace,
        cell_id,
        authenticated_scope: trusted_scope,
        compaction_epoch: 0L,
        lifecycle_fence_epoch: 0L,
        fenced: false,
        fence_reason: "",
        capabilities: cli_adapter_capabilities_from_lib(caps),
        last_delivery_id: "",
        authority_view_rev: authority_generation,
        active_lease_fingerprint: "",
        issued_boottime_ms: 0L,
        issued_turns: 0L,
        issued_tokens: 0L,
        current_turns: 0L,
        current_tokens: 0L,
        pin_digest: "",
        packet_digest: "",
        policy_version: cfg.policy_version,
        closed: false,
        disconnected: false,
        generation_seq: 1L,
      })
    }
    let next_pending : Array[CliPendingDeliveryRec] = []
    let keep_from = if state.pending_deliveries.length() >= 256 {
      state.pending_deliveries.length() - 255
    } else {
      0
    }
    for i = keep_from; i < state.pending_deliveries.length(); i = i + 1 {
      next_pending.push(state.pending_deliveries[i])
    }
    next_pending.push({
      delivery_id: pre_rec.delivery_id,
      workspace_id: workspace,
      session_id,
      launch_id,
      expected_epoch: compaction_epoch,
      authority_generation,
      authority_view_rev,
      pre_digest,
      created_generation_seq: prev_gen_seq,
    })
    match
      save_cli_broker_state({
        version: 2,
        workspaces: state.workspaces,
        sessions: next_sessions,
        consumed_dispatches: state.consumed_dispatches,
        pending_deliveries: next_pending,
      }) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
    Ok({
      key,
      broker: pre_broker,
      launch_id,
      cell_id,
      compaction_epoch,
      lifecycle_fence_epoch,
      generation_seq: prev_gen_seq,
      authority_generation,
      authority_view_rev,
      current_turns: cur_turns,
      current_tokens: cur_tokens,
      capabilities: caps,
      pre_delivery_id: pre_rec.delivery_id,
      pre_digest,
    })
  })
}

///|
/// Phase 2 of `context recall --issue-lease`: reloads `broker/state.json` under `with_state_lock`,
/// verifies the session STILL matches `(workspace_id, launch_id)`, verifies live SSD
/// `(authority_generation, authority_view_rev)` and session `compaction_epoch` STILL match
/// the persisted pre-render `CliPendingDeliveryRec`, completes THAT exact persisted delivery
/// inside `begin_snap.broker` (NEVER calling `begin_recall_delivery` a second time!),
/// consumes the pending delivery single-use, and mints the lease (`Sol H2`, `Sol New Blocker 1`).
fn complete_cli_recall_and_issue_lease(
  begin_snap : CliRecallBeginSnapshot,
  workspace : String,
  trusted_scope : String,
  session_id : String,
  authority_generation : Int64,
  authority_view_rev : Int64,
  pin_digest : String,
  packet_digest : String,
) -> Result[CliLeaseWire, @ramdisk.DreamscapeError] {
  with_state_lock(fn() {
    let state = match load_cli_broker_state() {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    let mut pending_opt : CliPendingDeliveryRec? = None
    let remaining_pending : Array[CliPendingDeliveryRec] = []
    for p in state.pending_deliveries {
      if p.delivery_id == begin_snap.pre_delivery_id && pending_opt is None {
        pending_opt = Some(p)
      } else {
        remaining_pending.push(p)
      }
    }
    let pending = match pending_opt {
      Some(p) => p
      None =>
        return Err(
          LeaseExpired(
            "pending recall delivery_id '" +
            begin_snap.pre_delivery_id +
            "' is missing or already consumed; run recall again",
          ),
        )
    }
    let burn_and_err = fn(
      err : @ramdisk.DreamscapeError,
    ) -> Result[CliLeaseWire, @ramdisk.DreamscapeError] {
      ignore(
        save_cli_broker_state({
          ..state,
          pending_deliveries: remaining_pending,
        }),
      )
      Err(err)
    }
    if pending.workspace_id != workspace ||
      pending.session_id != session_id ||
      pending.launch_id != begin_snap.launch_id ||
      pending.expected_epoch != begin_snap.compaction_epoch ||
      pending.authority_generation != begin_snap.authority_generation ||
      pending.authority_view_rev != begin_snap.authority_view_rev ||
      pending.created_generation_seq != begin_snap.generation_seq ||
      !@ramdisk.constant_time_eq_str(pending.pre_digest, begin_snap.pre_digest) {
      return burn_and_err(
        WorkspaceScopeError(
          "persisted pending recall delivery '" +
          pending.delivery_id +
          "' does not match session/workspace/launch identity",
        ),
      )
    }
    let mut cur_sess_opt : CliBrokerSessionRec? = None
    for s in state.sessions {
      if s.session_id == session_id {
        cur_sess_opt = Some(s)
        break
      }
    }
    let cs = match cur_sess_opt {
      Some(s) => s
      None =>
        return burn_and_err(
          LeaseExpired(
            "session '" + session_id + "' missing from broker state at recall completion",
          ),
        )
    }
    // Fail closed if session workspace or launch binding changed — NEVER rebind!
    if cs.workspace_id != workspace ||
      cs.workspace_id != pending.workspace_id ||
      cs.launch_id != pending.launch_id {
      return burn_and_err(
        WorkspaceScopeError(
          "session '" +
          session_id +
          "' is bound to workspace '" +
          cs.workspace_id +
          "' (launch '" +
          cs.launch_id +
          "'); refusing rebind to workspace '" +
          workspace +
          "'",
        ),
      )
    }
    let (live_ssd_gen, live_ssd_auth_rev) = match
      read_live_ssd_authority_state_strict(workspace) {
      Ok(pair) => pair
      Err(e) => return burn_and_err(e)
    }
    // Reuse the EXACT pre-render `begin_snap.broker` that owns `pending.delivery_id` —
    // NEVER invoke `begin_recall_delivery` a second time at completion!
    let broker = begin_snap.broker
    let mut final_turns = begin_snap.current_turns
    let mut final_tokens = begin_snap.current_tokens
    if cs.current_turns > final_turns {
      final_turns = cs.current_turns
    }
    if cs.current_tokens > final_tokens {
      final_tokens = cs.current_tokens
    }
    let final_gen_seq = cs.generation_seq
    let final_fence_epoch = cs.lifecycle_fence_epoch

    let mut next_seq = broker_next_event_seq(broker, session_id)
    let fence_changed = cs.compaction_epoch != pending.expected_epoch ||
      cs.lifecycle_fence_epoch != begin_snap.lifecycle_fence_epoch
    if cs.closed {
      match
        broker.handle_session_close(
          session_id,
          "mid-recall-close-" + pending.delivery_id,
          false,
          checkpoint_error="mid_recall_close",
        ) {
        Err(denial) =>
          return burn_and_err(denial.reason.to_error(denial.message))
        Ok(_) => ()
      }
      next_seq = next_seq + 1L
    }
    if cs.disconnected {
      match
        broker.handle_adapter_disconnect(
          session_id,
          "mid-recall-disconnect-" + pending.delivery_id,
          reason="mid_recall_disconnect",
        ) {
        Err(denial) =>
          return burn_and_err(denial.reason.to_error(denial.message))
        Ok(_) => ()
      }
      next_seq = next_seq + 1L
    }
    if fence_changed {
      match
        broker.handle_pre_compact(
          session_id,
          "mid-recall-fence-" +
          cs.lifecycle_fence_epoch.to_string() +
          "-" +
          pending.delivery_id,
          false,
          cycle_id="mid-recall-" + cs.lifecycle_fence_epoch.to_string(),
          event_seq=next_seq,
          checkpoint_error="mid_recall_fence",
        ) {
        Err(denial) =>
          return burn_and_err(denial.reason.to_error(denial.message))
        Ok(outcome) =>
          if outcome.ignored_late_event || !outcome.fence_retained {
            return burn_and_err(
              LeaseExpired(
                "STALE_FENCE: mid-recall PreCompact fence could not be applied cleanly; aborting without overwriting persisted fence",
              ),
            )
          }
      }
      next_seq = next_seq + 1L
    }
    let ssd_changed = live_ssd_gen != pending.authority_generation ||
      live_ssd_auth_rev != pending.authority_view_rev ||
      live_ssd_gen != authority_generation ||
      live_ssd_auth_rev != authority_view_rev
    if ssd_changed {
      match
        broker.advance_authority_rev(
          workspace,
          new_pin_digest=pin_digest,
          new_pin_summary="mid-recall-ssd-advance",
        ) {
        Err(e) => return burn_and_err(e)
        Ok(_) => ()
      }
    }
    let now_boot = cli_now_boottime_ms()
    let lib_lease = match
      broker.complete_recall_and_issue_lease(
        session_id,
        trusted_scope,
        pending.authority_generation,
        pending.pre_digest,
        pending.pre_digest,
        now_boot,
        final_turns,
        final_tokens,
        delivery_id=Some(pending.delivery_id),
        expected_epoch=Some(pending.expected_epoch),
        current_scope=Some(trusted_scope),
      ) {
      Ok(l) => l
      Err(denial) =>
        return burn_and_err(denial.reason.to_error(denial.message))
    }
    // Unconditional fail-closed guard (`Sol Confirm3 High 2`): NEVER skip direct
    // fence/epoch/generation rejection and NEVER overwrite a newer persisted fence!
    if ssd_changed {
      return burn_and_err(
        StaleGeneration(
          "authority changed mid-recall; run recall again",
        ),
      )
    }
    if cs.closed ||
      cs.disconnected ||
      fence_changed ||
      cs.generation_seq != pending.created_generation_seq {
      return burn_and_err(
        LeaseExpired(
          "STALE_FENCE: session state or lifecycle fence advanced while recall was in flight (began at epoch=" +
          pending.expected_epoch.to_string() +
          ", fence=" +
          begin_snap.lifecycle_fence_epoch.to_string() +
          ", gen=" +
          pending.created_generation_seq.to_string() +
          "; current epoch=" +
          cs.compaction_epoch.to_string() +
          ", fence=" +
          cs.lifecycle_fence_epoch.to_string() +
          ", gen=" +
          cs.generation_seq.to_string() +
          "); run recall again",
        ),
      )
    }
    let persisted_payload : @ramdisk.LeasePayload = {
      ..lib_lease.payload,
      broker_instance_id: begin_snap.key.broker_instance_id,
      compaction_epoch: pending.expected_epoch,
      authority_view_rev: pending.authority_generation,
      pin_digest,
      packet_digest,
    }
    let sig_hex = @ramdisk.hmac_sha256_hex(
      begin_snap.key.signing_key,
      persisted_payload.canonical_tuple(),
    )
    let fp = cli_lease_fingerprint(sig_hex)
    let wire : CliLeaseWire = {
      broker_instance_id: persisted_payload.broker_instance_id,
      launch_id: persisted_payload.launch_id,
      workspace_id: persisted_payload.workspace_id,
      cell_id: persisted_payload.cell_id,
      session_id: persisted_payload.session_id,
      authenticated_scope: persisted_payload.authenticated_scope,
      compaction_epoch: persisted_payload.compaction_epoch,
      authority_view_rev: persisted_payload.authority_view_rev,
      pin_digest: persisted_payload.pin_digest,
      packet_digest: persisted_payload.packet_digest,
      policy_version: persisted_payload.policy_version,
      issued_boottime_ms: persisted_payload.issued_boottime_ms,
      issued_turns: persisted_payload.issued_turns,
      issued_tokens: persisted_payload.issued_tokens,
      signature_hex: sig_hex,
    }
    let next_ws : Array[CliBrokerWorkspaceRec] = []
    let mut ws_updated = false
    for w in state.workspaces {
      if w.workspace_id == workspace {
        next_ws.push({
          workspace_id: workspace,
          authority_view_rev: pending.authority_generation,
          pin_digest,
        })
        ws_updated = true
      } else {
        next_ws.push(w)
      }
    }
    if !ws_updated {
      next_ws.push({
        workspace_id: workspace,
        authority_view_rev: pending.authority_generation,
        pin_digest,
      })
    }
    let updated_sess : CliBrokerSessionRec = {
      session_id,
      launch_id: pending.launch_id,
      workspace_id: workspace,
      cell_id: begin_snap.cell_id,
      authenticated_scope: trusted_scope,
      compaction_epoch: pending.expected_epoch,
      lifecycle_fence_epoch: final_fence_epoch,
      fenced: false,
      fence_reason: "",
      capabilities: cli_adapter_capabilities_from_lib(begin_snap.capabilities),
      last_delivery_id: pending.delivery_id,
      authority_view_rev: pending.authority_generation,
      active_lease_fingerprint: fp,
      issued_boottime_ms: now_boot,
      issued_turns: final_turns,
      issued_tokens: final_tokens,
      current_turns: final_turns,
      current_tokens: final_tokens,
      pin_digest,
      packet_digest,
      policy_version: persisted_payload.policy_version,
      closed: false,
      disconnected: false,
      generation_seq: final_gen_seq + 1L,
    }
    let next_sessions : Array[CliBrokerSessionRec] = []
    let mut sess_updated = false
    for s in state.sessions {
      if s.session_id == session_id {
        next_sessions.push(updated_sess)
        sess_updated = true
      } else {
        next_sessions.push(s)
      }
    }
    if !sess_updated {
      next_sessions.push(updated_sess)
    }
    match
      save_cli_broker_state({
        version: 2,
        workspaces: next_ws,
        sessions: next_sessions,
        consumed_dispatches: state.consumed_dispatches,
        pending_deliveries: remaining_pending,
      }) {
      Err(e) => Err(e)
      Ok(_) => Ok(wire)
    }
  })
}

///|
/// Verifies a presented `--lease <LEASE_JSON>` on a mutating managed CLI operation
/// (`flush`, `worktree commit`, `purge`), returning `LeaseExpired` or `LeaseTampered`
/// (exit code 5) with ZERO side effects on any failure. Serialized by state `flock`,
/// checks live SSD authority revision fail-closed, and reconstructs `LeaseBroker`
/// from persisted adapter capabilities and lifecycle fences (`Sol H1`, `H2`, `H4`, `New High 4`).
fn verify_cli_freshness_lease(
  lease_json : String,
  expected_workspace : String?,
  tool_name : String,
  op_digest : String,
  observed_tokens? : Int64? = None,
  dispatch_payload? : String = "",
) -> Result[CliLeaseWire, @ramdisk.DreamscapeError] {
  if lease_json.length() == 0 {
    return Err(
      LeaseExpired(
        "freshness lease required for '" +
        tool_name +
        "': run 'context recall --workspace ID --issue-lease --session SID' and pass --lease <LEASE_JSON>",
      ),
    )
  }
  let val = try @json.parse(lease_json, reject_duplicate_keys=true) catch {
    _ => return Err(LeaseTampered("malformed freshness lease JSON"))
  }
  let wire : CliLeaseWire = try @json.from_json(val) catch {
    _ => return Err(LeaseTampered("invalid freshness lease JSON schema"))
  }
  with_state_lock(fn() {
    let key = match load_cli_broker_key_existing() {
      Ok(k) => k
      Err(e) => return Err(e)
    }
    let state = match load_cli_broker_state() {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    // 1. Broker instance identity binding (constant-time).
    if !@ramdisk.constant_time_eq_str(
        wire.broker_instance_id,
        key.broker_instance_id,
      ) {
      return Err(
        LeaseTampered("lease was signed by an obsolete or foreign broker instance"),
      )
    }
    // 2. Domain-separated RFC 4231 HMAC-SHA-256 signature verification (constant-time).
    let payload = cli_lease_wire_to_payload(wire)
    let expected_sig = @ramdisk.hmac_sha256_hex(
      key.signing_key,
      payload.canonical_tuple(),
    )
    if !@ramdisk.constant_time_eq_str(expected_sig, wire.signature_hex) {
      return Err(LeaseTampered("lease HMAC-SHA-256 signature verification failed"))
    }
    // 3. Policy version binding.
    let cfg = @ramdisk.BrokerConfig::default()
    if wire.policy_version != cfg.policy_version {
      return Err(
        LeaseTampered("lease policy_version does not match active broker policy"),
      )
    }
    // 4. Session existence, lifecycle, fence, identity, epoch, and active-fingerprint binding.
    let mut sess_opt : CliBrokerSessionRec? = None
    for s in state.sessions {
      if s.session_id == wire.session_id {
        sess_opt = Some(s)
        break
      }
    }
    let sess = match sess_opt {
      Some(s) => s
      None =>
        return Err(
          LeaseExpired("lease session is not registered: " + wire.session_id),
        )
    }
    if sess.closed {
      return Err(
        LeaseExpired("lease session is closed; start a new session and recall"),
      )
    }
    if sess.disconnected {
      return Err(
        LeaseExpired("lease session is disconnected; reconnect and recall"),
      )
    }
    if sess.fenced {
      return Err(
        LeaseExpired(
          "lease session is fenced (" +
          sess.fence_reason +
          ", fence_epoch=" +
          sess.lifecycle_fence_epoch.to_string() +
          "); recall required",
        ),
      )
    }
    if wire.launch_id != sess.launch_id ||
      wire.workspace_id != sess.workspace_id ||
      wire.cell_id != sess.cell_id {
      return Err(
        LeaseTampered("lease identity fields do not match registered session"),
      )
    }
    match expected_workspace {
      Some(ws) =>
        if ws.length() > 0 && wire.workspace_id != ws {
          return Err(
            LeaseTampered(
              "lease workspace_id '" +
              wire.workspace_id +
              "' does not match target workspace '" +
              ws +
              "'",
            ),
          )
        }
      None => ()
    }
    if wire.compaction_epoch != sess.compaction_epoch {
      return Err(
        LeaseExpired("lease compaction_epoch is stale; recall required"),
      )
    }
    let presented_fp = cli_lease_fingerprint(wire.signature_hex)
    if sess.active_lease_fingerprint.length() == 0 ||
      !@ramdisk.constant_time_eq_str(sess.active_lease_fingerprint, presented_fp) {
      return Err(
        LeaseExpired(
          "lease has been revoked or superseded by a newer recall or mutation",
        ),
      )
    }
    if wire.authenticated_scope.length() == 0 ||
      wire.authenticated_scope != sess.authenticated_scope {
      return Err(LeaseTampered("lease authenticated_scope mismatch"))
    }
    // 5. Fail-closed live SSD authority revision check (`Sol New High 4`, `Fable N4`).
    let mut persisted_auth_rev = sess.authority_view_rev
    for w in state.workspaces {
      if w.workspace_id == wire.workspace_id {
        persisted_auth_rev = w.authority_view_rev
        break
      }
    }
    let live_gen = match
      read_live_ssd_authority_generation_strict(wire.workspace_id) {
      Ok(g) => g
      Err(e) => return Err(e)
    }
    let current_auth_rev = if live_gen != persisted_auth_rev {
      live_gen
    } else {
      persisted_auth_rev
    }
    if wire.authority_view_rev != current_auth_rev ||
      wire.authority_view_rev != live_gen {
      return Err(
        LeaseExpired(
          "lease authority_view_rev " +
          wire.authority_view_rev.to_string() +
          " is stale against live SSD authority generation " +
          live_gen.to_string() +
          "; recall required",
        ),
      )
    }
    // 6. Freshness window check via formally verified `@proofs.freshness_window` + persisted-capability `LeaseBroker`.
    let now_boot = cli_now_boottime_ms()
    if now_boot < wire.issued_boottime_ms {
      return Err(
        LeaseExpired("boot clock regression detected against lease issuance"),
      )
    }
    let effective_tokens = match observed_tokens {
      Some(obs) => {
        if obs < 0L {
          return Err(
            LeaseExpired("observed token count must be non-negative"),
          )
        }
        if obs < sess.current_tokens {
          return Err(
            LeaseExpired(
              "monotonic observed token high-water regression detected (observed=" +
              obs.to_string() +
              " < persisted=" +
              sess.current_tokens.to_string() +
              "); recall required",
            ),
          )
        }
        if obs < wire.issued_tokens {
          return Err(
            LeaseExpired(
              "observed token count regressed below lease issued_tokens (" +
              obs.to_string() +
              " < " +
              wire.issued_tokens.to_string() +
              "); recall required",
            ),
          )
        }
        obs
      }
      None => {
        // When explicit `--observed-tokens` is omitted (`Sol M4`), NEVER reuse
        // the stale persisted token count unchanged: recompute conservative token
        // drift from the freshly rendered dispatch packet/payload and advance!
        let rendered_packet = if dispatch_payload.length() > 0 {
          tool_name + "|" + op_digest + "|" + dispatch_payload + "|" + lease_json
        } else {
          tool_name + "|" + op_digest + "|" + lease_json
        }
        let delta_tokens = @ramdisk.conservative_token_upper_bound(
          rendered_packet,
        ).to_int64()
        let base_tokens = if sess.current_tokens >= wire.issued_tokens {
          sess.current_tokens
        } else {
          wire.issued_tokens
        }
        base_tokens + delta_tokens
      }
    }
    let age_ms = now_boot - wire.issued_boottime_ms
    let turns_delta = sess.current_turns - wire.issued_turns
    let tokens_delta = effective_tokens - wire.issued_tokens
    if turns_delta < 0L || tokens_delta < 0L {
      return Err(LeaseExpired("monotonic session counter regression detected"))
    }
    let age_ok = @proofs.freshness_window(
      wire.issued_boottime_ms,
      now_boot,
      cfg.max_age_ms,
    )
    let turns_ok = @proofs.freshness_window(
      wire.issued_turns,
      sess.current_turns,
      cfg.max_turns,
    )
    let tokens_ok = @proofs.freshness_window(
      wire.issued_tokens,
      effective_tokens,
      cfg.max_tokens,
    )
    if !age_ok || !turns_ok || !tokens_ok {
      return Err(
        LeaseExpired(
          "freshness lease expired (age_ms=" +
          age_ms.to_string() +
          "/" +
          cfg.max_age_ms.to_string() +
          ", turns=" +
          turns_delta.to_string() +
          "/" +
          cfg.max_turns.to_string() +
          ", tokens=" +
          tokens_delta.to_string() +
          "/" +
          cfg.max_tokens.to_string() +
          "); run 'context recall --workspace " +
          wire.workspace_id +
          " --issue-lease --session " +
          wire.session_id +
          "'",
        ),
      )
    }
    // Cross-check dispatch admission through the library `LeaseBroker` using the
    // session's PERSISTED adapter capabilities and compaction epoch (never hard-coded!).
    let persisted_caps = cli_adapter_capabilities_to_lib(sess.capabilities)
    let broker = match
      reconstruct_cli_lib_broker(
        cfg,
        key.broker_instance_id + "|verify|" + tool_name,
        wire.workspace_id,
        current_auth_rev,
        wire.pin_digest,
        wire.session_id,
        wire.launch_id,
        wire.cell_id,
        wire.authenticated_scope,
        persisted_caps,
        sess.compaction_epoch,
        sess.closed,
        sess.disconnected,
      ) {
      Ok(b) => b
      Err(e) => return Err(e)
    }
    let mirror_delivery = match
      broker.begin_recall_delivery(
        wire.session_id,
        wire.authenticated_scope,
        sess.compaction_epoch,
        current_auth_rev,
        wire.pin_digest,
        wire.packet_digest,
      ) {
      Ok(r) => r
      Err(denial) => return Err(denial.reason.to_error(denial.message))
    }
    let mirror_lease = match
      broker.complete_recall_and_issue_lease(
        wire.session_id,
        wire.authenticated_scope,
        current_auth_rev,
        wire.pin_digest,
        wire.packet_digest,
        wire.issued_boottime_ms,
        wire.issued_turns,
        wire.issued_tokens,
        delivery_id=Some(mirror_delivery.delivery_id),
        current_scope=Some(wire.authenticated_scope),
      ) {
      Ok(l) => l
      Err(denial) => return Err(denial.reason.to_error(denial.message))
    }
    let dispatch_id = tool_name +
      "-" +
      @ramdisk.getpid().to_string() +
      "-" +
      @ramdisk.clock_monotonic_ns().to_string()
    match
      broker.admit_protected_tool_dispatch(
        dispatch_id,
        op_digest,
        wire.session_id,
        tool_name,
        Some(mirror_lease),
        Some(now_boot),
        Some(sess.current_turns),
        Some(effective_tokens),
        Some(wire.authenticated_scope),
        Some(current_auth_rev),
      ) {
      Admitted(_) => ()
      Denied(denial) => return Err(denial.reason.to_error(denial.message))
    }
    // Advance turn counter, persist observed token high-water mark, and record consumed dispatch ID under the same state lock.
    let next_sessions : Array[CliBrokerSessionRec] = []
    for s in state.sessions {
      if s.session_id == wire.session_id {
        next_sessions.push({
          ..s,
          current_turns: s.current_turns + 1L,
          current_tokens: effective_tokens,
        })
      } else {
        next_sessions.push(s)
      }
    }
    let next_dispatches : Array[String] = []
    let keep_from = if state.consumed_dispatches.length() > 128 {
      state.consumed_dispatches.length() - 128
    } else {
      0
    }
    for i = keep_from; i < state.consumed_dispatches.length(); i = i + 1 {
      next_dispatches.push(state.consumed_dispatches[i])
    }
    next_dispatches.push(dispatch_id)
    match
      save_cli_broker_state({
        ..state,
        sessions: next_sessions,
        consumed_dispatches: next_dispatches,
      }) {
      Err(e) => Err(e)
      Ok(_) => Ok(wire)
    }
  })
}

// ============================================================================
// Live Active PID Discovery for Teardown Safety
// ============================================================================

///|
fn parse_pids_from_fuser_stdout(raw : String) -> Array[Int] {
  let pids : Array[Int] = []
  let seen : Map[Int, Bool] = Map([])
  let chars = raw.to_array()
  let mut i = 0
  while i < chars.length() {
    let c = chars[i].to_int()
    if c >= 48 && c <= 57 {
      let mut acc : Int64 = 0L
      while i < chars.length() {
        let d = chars[i].to_int()
        if d >= 48 && d <= 57 {
          if acc < 214748364L {
            acc = acc * 10L + (d - 48).to_int64()
          }
          i = i + 1
        } else {
          break
        }
      }
      if acc > 0L && acc <= 2147483647L {
        let pid = acc.to_int()
        if !seen.contains(pid) {
          seen[pid] = true
          pids.push(pid)
        }
      }
    } else {
      i = i + 1
    }
  }
  pids
}

///|
fn is_all_ascii_digits(s : String) -> Bool {
  let chars = s.to_array()
  if chars.length() == 0 {
    return false
  }
  for c in chars {
    let code = c.to_int()
    if code < 48 || code > 57 {
      return false
    }
  }
  true
}

///|
fn collect_active_pids_from_proc_maps(mount : String) -> Array[Int] {
  let pids : Array[Int] = []
  let prefix = if str_ends_with(mount, "/") { mount } else { mount + "/" }
  match @ramdisk.list_dir("/proc") {
    Err(_) => return pids
    Ok(entries) =>
      for name in entries {
        if !is_all_ascii_digits(name) {
          continue
        }
        let maps_path = "/proc/" + name + "/maps"
        match @ramdisk.read_file_text(maps_path, max_bytes=262144) {
          Ok(content) =>
            if str_has_substr(content, prefix) {
              match parse_positive_int(name, "pid") {
                Ok(pid) => pids.push(pid)
                Err(_) => ()
              }
            }
          Err(_) => ()
        }
      }
  }
  pids
}

///|
fn collect_active_pids_on_mount(
  mount : String,
) -> Result[Array[Int], @ramdisk.DreamscapeError] {
  match cli_active_pids_override.val {
    Some(pids) => return Ok(pids)
    None => ()
  }
  if !@ramdisk.is_dir(mount) {
    return Ok([])
  }
  if @ramdisk.is_file("/usr/bin/fuser") {
    match @ramdisk.run_argv(["/usr/bin/fuser", "-m", "--", mount]) {
      Ok(res) => {
        let parsed = parse_pids_from_fuser_stdout(res.stdout)
        if res.returncode == 0 {
          return Ok(parsed)
        }
        // POSIX fuser returns 1 with empty stdout when no process uses the mount.
        if res.returncode == 1 && parsed.length() == 0 {
          return Ok([])
        }
        return Ok(parsed)
      }
      Err(_) => ()
    }
  }
  Ok(collect_active_pids_from_proc_maps(mount))
}

///|
fn is_managed_origin_root(dir : String) -> Bool {
  @ramdisk.is_dir(@ramdisk.path_join(dir, "generations")) &&
  @ramdisk.is_file(@ramdisk.path_join(dir, "current.gen"))
}

///|
fn discover_active_worktrees(mount : String) -> Array[String] {
  let wt_root = @ramdisk.path_join(mount, "worktrees")
  let found : Array[String] = []
  if !@ramdisk.is_dir(wt_root) {
    return found
  }
  match @ramdisk.list_dir(wt_root) {
    Ok(names) =>
      for name in names {
        let p = @ramdisk.path_join(wt_root, name)
        if @ramdisk.is_dir(p) && @ramdisk.path_exists(@ramdisk.path_join(p, ".git")) {
          found.push(p)
        }
      }
    Err(_) => ()
  }
  found
}

///|
fn collect_dirty_workspaces_under_mount(mount : String) -> Array[String] {
  let dirty : Array[String] = []
  let reg_dir = staged_registry_dir()
  if @ramdisk.is_dir(reg_dir) {
    match @ramdisk.list_dir(reg_dir) {
      Ok(files) =>
        for fname in files {
          if !str_ends_with(fname, ".reg") {
            continue
          }
          let ws_id = strip_suffix(fname, ".reg")
          let reg_file = @ramdisk.path_join(reg_dir, fname)
          match @ramdisk.load_staged_registration(reg_file) {
            Ok(reg) =>
              if reg.staged_dir == mount || str_starts_with(reg.staged_dir, mount + "/") {
                let diff_res = if @ramdisk.is_file(staged_managed_marker_path(ws_id)) {
                  match @ramdisk.read_file_text(staged_managed_marker_path(ws_id)) {
                    Ok(mroot) =>
                      @ramdisk.diff_managed_staged_workspace(
                        trim_ascii_whitespace(mroot),
                        reg.staged_dir,
                        reg.baseline,
                      )
                    Err(_) =>
                      @ramdisk.diff_staged_workspace(
                        reg.origin_dir,
                        reg.staged_dir,
                        reg.baseline,
                      )
                  }
                } else {
                  @ramdisk.diff_staged_workspace(
                    reg.origin_dir,
                    reg.staged_dir,
                    reg.baseline,
                  )
                }
                match diff_res {
                  Ok(d) =>
                    if d.added.length() > 0 ||
                      d.modified.length() > 0 ||
                      d.deleted.length() > 0 ||
                      d.conflicts.length() > 0 {
                      dirty.push(ws_id)
                    }
                  Err(_) => dirty.push(ws_id)
                }
              }
            Err(_) => ()
          }
        }
      Err(_) => ()
    }
  }
  for wt_path in discover_active_worktrees(mount) {
    match @ramdisk.worktree_status(wt_path) {
      Ok(st) =>
        if st.cleanliness == Dirty {
          dirty.push(wt_path)
        }
      Err(_) => ()
    }
  }
  dirty
}

// ============================================================================
// Live Host Telemetry (`status`)
// ============================================================================

///|
fn handle_status(mount_path : String, json : Bool) -> CliOutput {
  let uid = @ramdisk.getuid()
  let gov_stop_path = "/run/user/" + uid.to_string() + "/disk-governor/STOP"
  let telemetry = match
    @ramdisk.collect_host_telemetry(
      mount_path,
      gov_stop_path,
      @ramdisk.DEFAULT_TELEMETRY_MAX_AGE_MS,
      probe_gpu=true,
    ) {
    Ok(t) => t
    Err(e) => return cli_err(e, json)
  }

  let sqlite_ver_num = @ramdisk.sql_libversion_num()
  let sqlite_ver_str = format_sqlite_version(sqlite_ver_num)
  let sqlite_fts5 = @ramdisk.sql_has_fts5()

  let (mount_stat_opt, mount_total_bytes) : (
    @ramdisk.MountStat?,
    Int64,
  ) = match telemetry.scratch {
    Available(ms) => (Some(ms), ms.total_bytes)
    Unavailable(_) => (None, 0L)
  }
  let expected_dev_id = match lookup_expected_mount_dev_id(mount_path) {
    Ok(Some(d)) => d
    Ok(None) => 0L
    Err(e) => return cli_err(e, json)
  }
  let mount_registered = expected_dev_id > 0L
  let origin_decision = @ramdisk.select_read_origin(
    mount_stat_opt,
    expected_dev_id,
    Some(0L),
    0L,
  )
  let cutover_triggered = origin_decision.suspend_volatile_growth
  let fallback_reason_opt : String? = match origin_decision.fallback_reason {
    Some(r) => Some(r.label())
    None => None
  }
  let context_ram_cap = @ramdisk.derived_context_ram_cap_bytes(
    telemetry.meminfo.mem_total_bytes,
    mount_total_bytes,
  )

  if json {
    let sqlite_obj = @ramdisk.json_kv_obj([
      ("libversion_num", sqlite_ver_num.to_string()),
      ("version", @ramdisk.json_quote(sqlite_ver_str)),
      ("fts5", bool_json(sqlite_fts5)),
    ])
    let telemetry_json = @ramdisk.format_telemetry_json(telemetry)
    let out_json = @ramdisk.json_kv_obj([
      ("ok", "true"),
      ("command", @ramdisk.json_quote("status")),
      ("severity", @ramdisk.json_quote(telemetry.severity.label())),
      ("mount_registered", bool_json(mount_registered)),
      ("storage_origin", @ramdisk.json_quote(origin_decision.origin.label())),
      ("cutover_triggered", bool_json(cutover_triggered)),
      ("fallback_reason", opt_str_json(fallback_reason_opt)),
      ("context_ram_cap_bytes", context_ram_cap.to_string()),
      ("workspace_ram_cap_bytes", @ramdisk.DEFAULT_WORKSPACE_RAM_CAP_BYTES.to_string()),
      ("sqlite", sqlite_obj),
      ("telemetry", telemetry_json),
    ])
    cli_ok(out_json)
  } else {
    let sb = StringBuilder()
    sb.write_string("Dreamscape Status\n")
    sb.write_string(@ramdisk.format_telemetry_text(telemetry))
    sb.write_string("mount_registered: " + bool_json(mount_registered) + "\n")
    sb.write_string("storage_origin: " + origin_decision.origin.label() + "\n")
    sb.write_string("cutover_triggered: " + bool_json(cutover_triggered) + "\n")
    sb.write_string("context_ram_cap_bytes: " + context_ram_cap.to_string() + " B\n")
    sb.write_string(
      "sqlite: " +
      sqlite_ver_str +
      " (" +
      sqlite_ver_num.to_string() +
      "), fts5=" +
      bool_json(sqlite_fts5),
    )
    cli_ok(sb.to_string())
  }
}

// ============================================================================
// Owner-Approved Mount Planning & Registry (`setup`, `resize`, `teardown`)
// Note: cmd.exe validates limits/safety and plans host mount operations; it
// never executes privileged host mount(2)/umount(2) syscalls directly.
// ============================================================================

///|
fn unescape_mountinfo_path(raw : String) -> String {
  let cs = raw.to_array()
  let sb = StringBuilder()
  let mut i = 0
  while i < cs.length() {
    if cs[i] == '\\' && i + 3 < cs.length() {
      let d0 = cs[i + 1].to_int() - 48
      let d1 = cs[i + 2].to_int() - 48
      let d2 = cs[i + 3].to_int() - 48
      if d0 >= 0 && d0 <= 7 && d1 >= 0 && d1 <= 7 && d2 >= 0 && d2 <= 7 {
        let code = d0 * 64 + d1 * 8 + d2
        sb.write_char(code.unsafe_to_char())
        i = i + 4
        continue
      }
    }
    sb.write_char(cs[i])
    i = i + 1
  }
  sb.to_string()
}

///|
fn mountinfo_opts_contain(opts : String, target : String) -> Bool {
  for part in opts.split(",") {
    if part.to_owned() == target {
      return true
    }
  }
  false
}

///|
/// Parses `/proc/self/mountinfo` text to locate the deepest active mount covering
/// `mount_path` and verifies `fstype == "tmpfs"` AND the `noswap` mount option (`Sol New Med`).
fn verify_mountinfo_tmpfs_noswap_text(
  mountinfo_text : String,
  mount_path : String,
) -> Result[Unit, @ramdisk.DreamscapeError] {
  let norm_target = if mount_path.length() > 1 && str_ends_with(mount_path, "/") {
    strip_suffix(mount_path, "/")
  } else {
    mount_path
  }
  let mut best_len = -1
  let mut best_mp = ""
  let mut best_fstype = ""
  let mut best_mount_opts = ""
  let mut best_super_opts = ""
  for line_view in mountinfo_text.split("\n") {
    let line = trim_ascii_whitespace(line_view.to_owned())
    if line.length() == 0 {
      continue
    }
    let fields : Array[String] = []
    for f in line.split(" ") {
      fields.push(f.to_owned())
    }
    if fields.length() < 10 {
      continue
    }
    let mut sep_idx = -1
    for j = 6; j < fields.length(); j = j + 1 {
      if fields[j] == "-" {
        sep_idx = j
        break
      }
    }
    if sep_idx < 0 || sep_idx + 3 >= fields.length() {
      continue
    }
    let mp = unescape_mountinfo_path(fields[4])
    let matches_prefix = if mp == "/" {
      str_starts_with(norm_target, "/")
    } else {
      norm_target == mp || str_starts_with(norm_target, mp + "/")
    }
    if matches_prefix && mp.length() >= best_len {
      best_len = mp.length()
      best_mp = mp
      best_mount_opts = fields[5]
      best_fstype = fields[sep_idx + 1]
      best_super_opts = fields[sep_idx + 3]
    }
  }
  if best_len < 0 {
    return Err(
      MountInvalid(
        "mount '" + mount_path + "' not found in /proc/self/mountinfo",
      ),
    )
  }
  if best_fstype != "tmpfs" {
    return Err(
      MountInvalid(
        "mount '" +
        mount_path +
        "' (mountpoint '" +
        best_mp +
        "') has fstype '" +
        best_fstype +
        "', expected 'tmpfs' in /proc/self/mountinfo",
      ),
    )
  }
  if !mountinfo_opts_contain(best_super_opts, "noswap") &&
    !mountinfo_opts_contain(best_mount_opts, "noswap") {
    return Err(
      MountInvalid(
        "tmpfs mount '" +
        mount_path +
        "' (mountpoint '" +
        best_mp +
        "') lacks required 'noswap' option in /proc/self/mountinfo",
      ),
    )
  }
  Ok(())
}

///|
fn verify_live_mount_has_noswap(
  mount_path : String,
) -> Result[Unit, @ramdisk.DreamscapeError] {
  match cli_mountinfo_override.val {
    Some(raw) => verify_mountinfo_tmpfs_noswap_text(raw, mount_path)
    None =>
      match cli_mount_stat_override.val {
        // Test override for /tmp fixtures where host /tmp may omit `noswap`.
        Some(_) => Ok(())
        None =>
          match @ramdisk.verify_mount_noswap(mount_path) {
            Err(e) => Err(e)
            Ok(false) =>
              Err(
                MountInvalid(
                  "tmpfs mount '" +
                  mount_path +
                  "' lacks required 'noswap' option in /proc/self/mountinfo",
                ),
              )
            Ok(true) => Ok(())
          }
      }
  }
}

///|
fn handle_setup(
  size_gib : Int64,
  mount : String,
  dry_run : Bool,
  register_mount : Bool,
  owner_ack : String,
  json : Bool,
) -> CliOutput {
  if register_mount || !dry_run || owner_ack.length() > 0 {
    return v030_with_state_pub_lock(get_state_root(), json, fn() {
      handle_setup_locked(size_gib, mount, dry_run, register_mount, owner_ack, json)
    })
  }
  handle_setup_locked(size_gib, mount, dry_run, register_mount, owner_ack, json)
}

///|
fn handle_setup_locked(
  size_gib : Int64,
  mount : String,
  dry_run : Bool,
  register_mount : Bool,
  owner_ack : String,
  json : Bool,
) -> CliOutput {
  if register_mount || !dry_run || owner_ack.length() > 0 {
    match enforce_cli_post_cutover_legacy_guard(owner_ack, "", json) {
      Some(denied) => return denied
      None => ()
    }
  }
  if register_mount {
    let ms = match live_mount_stat(mount) {
      Some(s) => s
      None =>
        return cli_err(
          MountInvalid("cannot register mount '" + mount + "': mount stat failed"),
          json,
        )
    }
    if !ms.is_tmpfs || ms.fs_magic != @ramdisk.TMPFS_MAGIC {
      return cli_err(
        MountInvalid(
          "cannot register non-tmpfs mount '" +
          mount +
          "' (fs_magic=" +
          ms.fs_magic.to_string() +
          ")",
        ),
        json,
      )
    }
    if ms.dev_id <= 0L {
      return cli_err(MountInvalid("observed mount dev_id must be positive"), json)
    }
    match verify_live_mount_has_noswap(mount) {
      Err(e) => return cli_err(e, json)
      Ok(_) => ()
    }
    let auth = match
      verify_and_consume_cli_owner_ack(
        owner_ack,
        SetupMount,
        mount,
        ms.total_bytes,
        NoSwap,
        "register verified tmpfs mount " +
        mount +
        " (dev_id=" +
        ms.dev_id.to_string() +
        ", total_bytes=" +
        ms.total_bytes.to_string() +
        ")",
      ) {
      Ok(a) => a
      Err(e) => return cli_err(e, json)
    }
    let entry = match register_mount_identity(mount, ms.dev_id, fs_magic=ms.fs_magic) {
      Ok(e) => e
      Err(e) => return cli_err(e, json)
    }
    if json {
      return cli_ok(
        @ramdisk.json_kv_obj([
          ("ok", "true"),
          ("command", @ramdisk.json_quote("setup")),
          ("action", @ramdisk.json_quote("register_mount")),
          ("mount", @ramdisk.json_quote(entry.mount_path)),
          ("expected_dev_id", entry.expected_dev_id.to_string()),
          ("fs_magic", entry.fs_magic.to_string()),
          ("noswap_verified", "true"),
          ("ack_nonce", @ramdisk.json_quote(auth.nonce)),
          ("host_mount_syscall_executed", "false"),
        ]),
      )
    }
    return cli_ok(
      "Registered verified tmpfs mount identity:\n" +
      "  mount: " + entry.mount_path + "\n" +
      "  expected_dev_id: " + entry.expected_dev_id.to_string() + "\n" +
      "  noswap_verified: true\n" +
      "  ack_nonce: " + auth.nonce,
    )
  }

  let req_bytes = match checked_gib_to_bytes(size_gib) {
    Err(e) => return cli_err(e, json)
    Ok(b) => b
  }
  let mem_total = live_host_mem_total_bytes()
  let uid = @ramdisk.getuid()
  let plan = match
    @ramdisk.plan_tmpfs_setup(
      mount,
      mem_total,
      requested_bytes=Some(req_bytes),
      swap_policy=NoSwap,
      owner_approved_swap=false,
      approved_size_override=false,
      owner_uid=uid,
      owner_gid=uid,
    ) {
    Ok(p) => p
    Err(e) => return cli_err(e, json)
  }
  let priv_req : @ramdisk.PrivilegedRequest = {
    actor: Agent,
    action: SetupMount,
    mount_path: plan.mount_path,
    size_bytes: plan.size_bytes,
    swap_policy: plan.swap_policy,
    reason: "plan-only: dreamscape setup for " +
      plan.mount_path +
      " (" +
      size_gib.to_string() +
      " GiB); cmd.exe does not execute host mount(2)",
  }
  if dry_run {
    let preview = @ramdisk.build_privilege_preview_plan(priv_req)
    if json {
      return cli_ok(
        @ramdisk.json_kv_obj([
          ("ok", "true"),
          ("command", @ramdisk.json_quote("setup")),
          ("mode", @ramdisk.json_quote("plan_only")),
          ("dry_run", "true"),
          ("mount", @ramdisk.json_quote(plan.mount_path)),
          ("size_gib", size_gib.to_string()),
          ("requested_bytes", plan.size_bytes.to_string()),
          ("max_inodes", plan.max_inodes.to_string()),
          ("default_ceiling_bytes", plan.default_ceiling_bytes.to_string()),
          ("swap_policy", @ramdisk.json_quote(plan.swap_policy.label())),
          ("options", @ramdisk.json_quote(plan.mount_options)),
          ("mount_argv", @ramdisk.json_str_array(plan.mount_argv)),
          ("owner_action_required", "true"),
          ("host_mount_syscall_executed", "false"),
          ("preview", preview.to_json()),
        ]),
      )
    }
    return cli_ok(
      "Plan-only setup preview (no host mount syscall executed):\n" +
      "  mount: " + plan.mount_path + "\n" +
      "  size_gib: " + size_gib.to_string() + " (" + plan.size_bytes.to_string() + " B)\n" +
      "  max_inodes: " + plan.max_inodes.to_string() + "\n" +
      "  options: " + plan.mount_options + "\n" +
      "  owner_command: " + preview.suggested_owner_command,
    )
  }
  let preview = @ramdisk.build_privilege_preview_plan(priv_req)
  cli_err(OwnerActionRequired(preview.to_json()), json)
}

///|
fn handle_resize(
  size_gib : Int64,
  mount : String,
  json : Bool,
) -> CliOutput {
  let req_bytes = match checked_gib_to_bytes(size_gib) {
    Err(e) => return cli_err(e, json)
    Ok(b) => b
  }
  let mem_total = live_host_mem_total_bytes()
  let mount_stat_opt = live_mount_stat(mount)
  let plan_bytes = match mount_stat_opt {
    Some(ms) => {
      let expected_dev_id = match lookup_expected_mount_dev_id(mount) {
        Ok(Some(d)) => d
        Ok(None) => 0L
        Err(e) => return cli_err(e, json)
      }
      if expected_dev_id > 0L {
        match
          @ramdisk.plan_tmpfs_resize(
            ms,
            req_bytes,
            mem_total,
            false,
            expected_dev_id,
            mount_path=mount,
          ) {
          Ok(plan) => plan.requested_bytes
          Err(e) => return cli_err(e, json)
        }
      } else {
        // Still run strict shrink & ceiling checks before requiring registered mount + owner remount.
        let ceiling = match @ramdisk.compute_default_mount_bytes(mem_total) {
          Ok(c) => c
          Err(e) => return cli_err(e, json)
        }
        if !@proofs.admit_resize_usage(ms.used_bytes, req_bytes, ceiling, 0) {
          return cli_err(
            CapacityExceeded(
              "resize to " +
              size_gib.to_string() +
              " GiB denied (used_bytes=" +
              ms.used_bytes.to_string() +
              ", ceiling=" +
              ceiling.to_string() +
              ")",
            ),
            json,
          )
        }
        return cli_err(
          MountInvalid(
            "mount '" +
            mount +
            "' is not registered in " +
            mount_registry_path() +
            " (register mount identity before resizing)",
          ),
          json,
        )
      }
    }
    None => {
      let ceiling = match @ramdisk.compute_default_mount_bytes(mem_total) {
        Ok(c) => c
        Err(e) => return cli_err(e, json)
      }
      if !@proofs.admit_resize_usage(0L, req_bytes, ceiling, 0) {
        return cli_err(
          CapacityExceeded(
            "resize to " +
            size_gib.to_string() +
            " GiB exceeds safe ceiling (" +
            ceiling.to_string() +
            " bytes)",
          ),
          json,
        )
      }
      req_bytes
    }
  }
  let priv_req : @ramdisk.PrivilegedRequest = {
    actor: Agent,
    action: ResizeMount,
    mount_path: mount,
    size_bytes: plan_bytes,
    swap_policy: NoSwap,
    reason: "plan-only: dreamscape resize of " +
      mount +
      " to " +
      size_gib.to_string() +
      " GiB; cmd.exe validates shrink safety and does not execute host mount(2) remount",
  }
  let preview = @ramdisk.build_privilege_preview_plan(priv_req)
  cli_err(OwnerActionRequired(preview.to_json()), json)
}

///|
fn handle_teardown(mount : String, accept_loss : Bool, json : Bool) -> CliOutput {
  let dirty_workspaces = collect_dirty_workspaces_under_mount(mount)
  let active_pids = match collect_active_pids_on_mount(mount) {
    Ok(pids) => pids
    Err(e) => return cli_err(e, json)
  }
  let safety = @ramdisk.check_teardown_safety(
    dirty_workspaces,
    active_pids,
    accept_loss,
    mount_point=mount,
  )
  if !safety.is_safe_to_unmount {
    match
      @ramdisk.require_teardown_safe(
        dirty_workspaces,
        active_pids,
        accept_loss,
        mount_point=mount,
      ) {
      Err(e) => return cli_err(e, json)
      Ok(_) => ()
    }
  } else {
    match @ramdisk.assert_no_lazy_unmount(safety.unmount_argv) {
      Err(e) => return cli_err(e, json)
      Ok(_) => ()
    }
  }
  let reason = "plan-only: teardown of " +
    mount +
    " requires owner execution of host umount(2) (dirty_workspaces=" +
    dirty_workspaces.length().to_string() +
    ", active_pids=" +
    active_pids.length().to_string() +
    ", accept_loss=" +
    bool_json(accept_loss) +
    ")"
  let priv_req : @ramdisk.PrivilegedRequest = {
    actor: Agent,
    action: TeardownMount,
    mount_path: mount,
    size_bytes: 0L,
    swap_policy: NoSwap,
    reason,
  }
  let preview = @ramdisk.build_privilege_preview_plan(priv_req)
  cli_err(OwnerActionRequired(preview.to_json()), json)
}

// ============================================================================
// Live Deterministic Unit Renderer (`render-units`) & Reversible Hooks (`link`)
// ============================================================================

///|
fn handle_render_units(
  out_dir : String,
  mount : String,
  size_gib : Int64,
  json : Bool,
) -> CliOutput {
  let req_bytes = match checked_gib_to_bytes(size_gib) {
    Err(e) => return cli_err(e, json)
    Ok(b) => b
  }
  if @ramdisk.is_symlink(out_dir) {
    return cli_err(
      InvalidInput("refusing to write units into symlink directory: " + out_dir),
      json,
    )
  }
  let mem_total = live_host_mem_total_bytes()
  let uid = @ramdisk.getuid()
  let setup_plan = match
    @ramdisk.plan_tmpfs_setup(
      mount,
      mem_total,
      requested_bytes=Some(req_bytes),
      swap_policy=NoSwap,
      owner_approved_swap=false,
      approved_size_override=false,
      owner_uid=uid,
      owner_gid=uid,
    ) {
    Ok(p) => p
    Err(e) => return cli_err(e, json)
  }
  let base_cfg = match
    @ramdisk.default_setup_artifact_config(
      mem_total,
      mount_path=setup_plan.mount_path,
      owner_uid=uid,
      owner_gid=uid,
    ) {
    Ok(c) => c
    Err(e) => return cli_err(e, json)
  }
  let cfg : @ramdisk.SetupArtifactConfig = {
    ..base_cfg,
    size_bytes: setup_plan.size_bytes,
    max_inodes: setup_plan.max_inodes,
  }
  let bundle = match @ramdisk.render_setup_artifacts(cfg) {
    Ok(b) => b
    Err(e) => return cli_err(e, json)
  }
  let written = match @ramdisk.write_render_preview_dir(out_dir, bundle) {
    Ok(w) => w
    Err(e) => return cli_err(e, json)
  }

  let file_json_items : Array[String] = []
  let text_sb = StringBuilder()
  text_sb.write_string("Rendered Dreamscape units to " + out_dir + "\n")
  text_sb.write_string("  mount_unit: " + bundle.mount_unit_name + "\n")
  text_sb.write_string("  bundle_digest: " + bundle.bundle_digest_hex + "\n")
  for art in bundle.artifacts {
    let full_path = @ramdisk.path_join(out_dir, art.relative_path)
    file_json_items.push(
      @ramdisk.json_kv_obj([
        ("name", @ramdisk.json_quote(art.relative_path)),
        ("kind", @ramdisk.json_quote(art.kind)),
        ("path", @ramdisk.json_quote(full_path)),
        ("sha256", @ramdisk.json_quote(art.sha256)),
        ("bytes", @ramdisk.str_to_utf8(art.content).length().to_string()),
      ]),
    )
    text_sb.write_string("  " + full_path + " sha256=" + art.sha256 + "\n")
  }
  if bundle.shell_hook_snippet.length() > 0 {
    let snippet_rel = "shell-hook-snippet.sh"
    let full_path = @ramdisk.path_join(out_dir, snippet_rel)
    let digest = @ramdisk.sha256_hex(bundle.shell_hook_snippet)
    file_json_items.push(
      @ramdisk.json_kv_obj([
        ("name", @ramdisk.json_quote(snippet_rel)),
        ("kind", @ramdisk.json_quote("shell_rc_hook")),
        ("path", @ramdisk.json_quote(full_path)),
        ("sha256", @ramdisk.json_quote(digest)),
        ("bytes", @ramdisk.str_to_utf8(bundle.shell_hook_snippet).length().to_string()),
      ]),
    )
    text_sb.write_string("  " + full_path + " sha256=" + digest + "\n")
  }

  if json {
    cli_ok(
      @ramdisk.json_kv_obj([
        ("ok", "true"),
        ("command", @ramdisk.json_quote("render-units")),
        ("out_dir", @ramdisk.json_quote(out_dir)),
        ("mount", @ramdisk.json_quote(setup_plan.mount_path)),
        ("size_gib", size_gib.to_string()),
        ("mount_unit_name", @ramdisk.json_quote(bundle.mount_unit_name)),
        ("bundle_digest_hex", @ramdisk.json_quote(bundle.bundle_digest_hex)),
        ("written_count", written.length().to_string()),
        ("files", json_raw_array(file_json_items)),
      ]),
    )
  } else {
    cli_ok(trim_ascii_whitespace(text_sb.to_string()))
  }
}

///|
fn handle_link(
  target : String,
  unlink : Bool,
  mount : String,
  json : Bool,
) -> CliOutput {
  let backup_dir = link_backup_dir(target)
  if unlink {
    let receipt = match @ramdisk.unlink_user_hooks(target, backup_dir) {
      Ok(r) => r
      Err(e) => return cli_err(e, json)
    }
    if json {
      return cli_ok(
        @ramdisk.json_kv_obj([
          ("ok", "true"),
          ("command", @ramdisk.json_quote("link")),
          ("action", @ramdisk.json_quote("unlink")),
          ("target", @ramdisk.json_quote(target)),
          ("mount", @ramdisk.json_quote(mount)),
          ("backup_dir", @ramdisk.json_quote(backup_dir)),
          ("backup_manifest_path", @ramdisk.json_quote(receipt.backup_manifest_path)),
          ("cleaned_files", @ramdisk.json_str_array(receipt.cleaned_files)),
          ("removed_files", @ramdisk.json_str_array(receipt.removed_files)),
          ("restored_files", @ramdisk.json_str_array(receipt.restored_files)),
        ]),
      )
    }
    return cli_ok(
      "Unlinked Dreamscape user hooks in " +
      target +
      "\n  cleaned: " +
      receipt.cleaned_files.length().to_string() +
      "\n  removed: " +
      receipt.removed_files.length().to_string() +
      "\n  restored: " +
      receipt.restored_files.length().to_string(),
    )
  }

  let mem_total = live_host_mem_total_bytes()
  let uid = @ramdisk.getuid()
  let cfg = match
    @ramdisk.default_setup_artifact_config(
      mem_total,
      mount_path=mount,
      owner_uid=uid,
      owner_gid=uid,
    ) {
    Ok(c) => c
    Err(e) => return cli_err(e, json)
  }
  let bundle = match @ramdisk.render_setup_artifacts(cfg) {
    Ok(b) => b
    Err(e) => return cli_err(e, json)
  }
  let receipt = match @ramdisk.install_user_hooks_reversible(target, bundle, backup_dir) {
    Ok(r) => r
    Err(e) => return cli_err(e, json)
  }
  if json {
    cli_ok(
      @ramdisk.json_kv_obj([
        ("ok", "true"),
        ("command", @ramdisk.json_quote("link")),
        ("action", @ramdisk.json_quote("install")),
        ("target", @ramdisk.json_quote(target)),
        ("mount", @ramdisk.json_quote(mount)),
        ("backup_dir", @ramdisk.json_quote(backup_dir)),
        ("backup_manifest_path", @ramdisk.json_quote(receipt.backup_manifest_path)),
        ("backup_digest_hex", @ramdisk.json_quote(receipt.backup_digest_hex)),
        ("backed_up_files", @ramdisk.json_str_array(receipt.backed_up_files)),
        ("modified_files", @ramdisk.json_str_array(receipt.modified_files)),
        ("created_files", @ramdisk.json_str_array(receipt.created_files)),
        ("skipped_system_units", @ramdisk.json_str_array(receipt.skipped_system_units)),
      ]),
    )
  } else {
    cli_ok(
      "Installed Dreamscape user hooks in " +
      target +
      "\n  backup_manifest: " +
      receipt.backup_manifest_path +
      "\n  created: " +
      receipt.created_files.length().to_string() +
      "\n  modified: " +
      receipt.modified_files.length().to_string() +
      "\n  skipped_system_units: " +
      receipt.skipped_system_units.length().to_string(),
    )
  }
}

// ============================================================================
// Live Staged Workspace, Worktree & Scoped Purge Operations
// ============================================================================

///|
fn handle_stage(origin : String, dest : String, json : Bool) -> CliOutput {
  v030_with_state_pub_lock(get_state_root(), json, fn() {
    handle_stage_locked(origin, dest, json)
  })
}

///|
fn handle_stage_locked(origin : String, dest : String, json : Bool) -> CliOutput {
  match enforce_cli_post_cutover_legacy_guard("", "", json) {
    Some(denied) => return denied
    None => ()
  }
  let ws_id = path_basename(dest)
  match validate_workspace_id(ws_id) {
    Err(e) =>
      return cli_err(
        InvalidInput("cannot derive valid workspace ID from --dest '" + dest + "': " + e.message()),
        json,
      )
    Ok(_) => ()
  }
  match @ramdisk.mkdir_p(staged_registry_dir(), mode=0o700) {
    Err(e) => return cli_err(e, json)
    Ok(_) => ()
  }
  let reg_file = staged_reg_path(ws_id)
  let managed_marker = staged_managed_marker_path(ws_id)
  let is_managed = is_managed_origin_root(origin)
  let reg = if is_managed {
    match @ramdisk.stage_managed_origin(origin, dest, reg_file) {
      Ok(r) => {
        match @ramdisk.write_file_atomic(managed_marker, origin + "\n", mode=0o600) {
          Err(e) => return cli_err(e, json)
          Ok(_) => ()
        }
        r
      }
      Err(e) => return cli_err(e, json)
    }
  } else {
    ignore(@ramdisk.remove_file(managed_marker))
    match @ramdisk.stage_directory(origin, dest, reg_file) {
      Ok(r) => r
      Err(e) => return cli_err(e, json)
    }
  }
  if json {
    cli_ok(
      @ramdisk.json_kv_obj([
        ("ok", "true"),
        ("command", @ramdisk.json_quote("stage")),
        ("workspace", @ramdisk.json_quote(ws_id)),
        ("managed_origin", bool_json(is_managed)),
        ("origin_dir", @ramdisk.json_quote(reg.origin_dir)),
        ("staged_dir", @ramdisk.json_quote(reg.staged_dir)),
        ("reg_file", @ramdisk.json_quote(reg_file)),
        ("entry_count", reg.baseline.entries.length().to_string()),
        ("baseline_digest", @ramdisk.json_quote(reg.baseline.manifest_digest)),
        ("staged_at_ms", reg.staged_at_ms.to_string()),
      ]),
    )
  } else {
    cli_ok(
      "Staged workspace " +
      ws_id +
      "\n  origin: " +
      reg.origin_dir +
      "\n  staged: " +
      reg.staged_dir +
      "\n  entries: " +
      reg.baseline.entries.length().to_string() +
      "\n  baseline_digest: " +
      reg.baseline.manifest_digest,
    )
  }
}

///|
fn format_diff_conflict_json(c : @ramdisk.DiffConflict) -> String {
  @ramdisk.json_kv_obj([
    ("rel_path", @ramdisk.json_quote(c.rel_path)),
    ("kind", @ramdisk.json_quote(c.kind.label())),
    ("baseline_sha256", @ramdisk.json_quote(c.baseline_sha256)),
    ("origin_sha256", @ramdisk.json_quote(c.origin_sha256)),
    ("staged_sha256", @ramdisk.json_quote(c.staged_sha256)),
  ])
}

///|
fn handle_diff(workspace : String, json : Bool) -> CliOutput {
  let reg_file = staged_reg_path(workspace)
  let reg = match @ramdisk.load_staged_registration(reg_file) {
    Ok(r) => r
    Err(e) => return cli_err(e, json)
  }
  let managed_marker = staged_managed_marker_path(workspace)
  let diff = if @ramdisk.is_file(managed_marker) {
    match @ramdisk.read_file_text(managed_marker) {
      Ok(mroot) =>
        match
          @ramdisk.diff_managed_staged_workspace(
            trim_ascii_whitespace(mroot),
            reg.staged_dir,
            reg.baseline,
          ) {
          Ok(d) => d
          Err(e) => return cli_err(e, json)
        }
      Err(e) => return cli_err(e, json)
    }
  } else {
    match @ramdisk.diff_staged_workspace(reg.origin_dir, reg.staged_dir, reg.baseline) {
      Ok(d) => d
      Err(e) => return cli_err(e, json)
    }
  }
  let dirty = diff.added.length() > 0 ||
    diff.modified.length() > 0 ||
    diff.deleted.length() > 0 ||
    diff.conflicts.length() > 0
  if json {
    let conflict_items : Array[String] = []
    for c in diff.conflicts {
      conflict_items.push(format_diff_conflict_json(c))
    }
    cli_ok(
      @ramdisk.json_kv_obj([
        ("ok", "true"),
        ("command", @ramdisk.json_quote("diff")),
        ("workspace", @ramdisk.json_quote(workspace)),
        ("origin_dir", @ramdisk.json_quote(reg.origin_dir)),
        ("staged_dir", @ramdisk.json_quote(reg.staged_dir)),
        ("dirty", bool_json(dirty)),
        ("added", @ramdisk.json_str_array(diff.added)),
        ("modified", @ramdisk.json_str_array(diff.modified)),
        ("deleted", @ramdisk.json_str_array(diff.deleted)),
        ("conflicts", json_raw_array(conflict_items)),
        ("plan_digest", @ramdisk.json_quote(diff.plan_digest)),
      ]),
    )
  } else {
    let sb = StringBuilder()
    sb.write_string("Diff for workspace " + workspace + "\n")
    sb.write_string("  dirty: " + bool_json(dirty) + "\n")
    sb.write_string("  added: " + diff.added.length().to_string() + "\n")
    for p in diff.added {
      sb.write_string("    + " + p + "\n")
    }
    sb.write_string("  modified: " + diff.modified.length().to_string() + "\n")
    for p in diff.modified {
      sb.write_string("    M " + p + "\n")
    }
    sb.write_string("  deleted: " + diff.deleted.length().to_string() + "\n")
    for p in diff.deleted {
      sb.write_string("    - " + p + "\n")
    }
    sb.write_string("  conflicts: " + diff.conflicts.length().to_string() + "\n")
    for c in diff.conflicts {
      sb.write_string("    ! " + c.rel_path + " (" + c.kind.label() + ")\n")
    }
    sb.write_string("  plan_digest: " + diff.plan_digest)
    cli_ok(sb.to_string())
  }
}

///|
fn handle_flush(
  workspace : String,
  delete_manifest : String,
  owner_ack : String,
  lease : String,
  observed_tokens : Int64?,
  json : Bool,
) -> CliOutput {
  v030_with_state_pub_lock(get_state_root(), json, fn() {
    handle_flush_locked(
      workspace, delete_manifest, owner_ack, lease, observed_tokens, json,
    )
  })
}

///|
fn handle_flush_locked(
  workspace : String,
  delete_manifest : String,
  owner_ack : String,
  lease : String,
  observed_tokens : Int64?,
  json : Bool,
) -> CliOutput {
  match enforce_cli_post_cutover_legacy_guard(owner_ack, lease, json) {
    Some(denied) => return denied
    None => ()
  }
  let flush_payload = "flush|" + workspace + "|" + delete_manifest
  let op_digest = @ramdisk.sha256_hex(flush_payload)
  match
    verify_cli_freshness_lease(
      lease,
      Some(workspace),
      "flush",
      op_digest,
      observed_tokens~,
      dispatch_payload=flush_payload,
    ) {
    Err(e) => return cli_err(e, json)
    Ok(_) => ()
  }
  let reg_file = staged_reg_path(workspace)
  let reg = match @ramdisk.load_staged_registration(reg_file) {
    Ok(r) => r
    Err(e) => return cli_err(e, json)
  }
  let managed_marker = staged_managed_marker_path(workspace)
  let managed_root = if @ramdisk.is_file(managed_marker) {
    match @ramdisk.read_file_text(managed_marker) {
      Ok(m) => trim_ascii_whitespace(m)
      Err(e) => return cli_err(e, json)
    }
  } else {
    reg.origin_dir
  }
  let diff = match
    @ramdisk.diff_managed_staged_workspace(managed_root, reg.staged_dir, reg.baseline) {
    Ok(d) => d
    Err(e) => return cli_err(e, json)
  }
  let needs_owner_delete_auth = diff.deleted.length() > 0 || diff.conflicts.length() > 0
  let mut approved_digest : String? = None
  if needs_owner_delete_auth {
    let binding_path = "/dreamscape/flush/" + workspace + "/" + diff.plan_digest
    let destructive_count = (diff.deleted.length() + diff.conflicts.length()).to_int64()
    if delete_manifest.length() == 0 {
      return cli_err(
        OwnerActionRequired(
          "destructive flush on workspace '" +
          workspace +
          "' (deleted=" +
          diff.deleted.length().to_string() +
          ", conflicts=" +
          diff.conflicts.length().to_string() +
          ") requires --delete-manifest " +
          diff.plan_digest +
          " and PrivilegeDispatcher-signed --owner-ack bound to " +
          binding_path,
        ),
        json,
      )
    }
    if !@ramdisk.constant_time_eq_str(delete_manifest, diff.plan_digest) {
      return cli_err(
        AuthorizationDenied(
          "flush --delete-manifest digest does not match reviewed plan (expected=" +
          diff.plan_digest +
          ")",
        ),
        json,
      )
    }
    match
      verify_and_consume_cli_owner_ack(
        owner_ack,
        ForceFlush,
        binding_path,
        destructive_count,
        NoSwap,
        "destructive flush on workspace " +
        workspace +
        " (plan_digest=" +
        diff.plan_digest +
        ", deleted=" +
        diff.deleted.length().to_string() +
        ", conflicts=" +
        diff.conflicts.length().to_string() +
        ")",
      ) {
      Err(e) => return cli_err(e, json)
      Ok(_) => approved_digest = Some(delete_manifest)
    }
  }
  let flush_res = match approved_digest {
    Some(dig) =>
      @ramdisk.flush_staged_managed(
        managed_root,
        reg.staged_dir,
        reg.baseline,
        owner_delete_manifest_digest=dig,
      )
    None =>
      @ramdisk.flush_staged_managed(managed_root, reg.staged_dir, reg.baseline)
  }
  let res = match flush_res {
    Ok(r) => r
    Err(e) => return cli_err(e, json)
  }
  let status_label = match res.status {
    Committed => "committed"
    UncertainPostSwitch(note) => "uncertain_post_switch:" + note
  }
  match res.status {
    UncertainPostSwitch(note) =>
      return cli_err(
        StorageError(
          "flush moved generation pointer to " +
          res.new_generation +
          " with uncertain durability: " +
          note,
        ),
        json,
      )
    Committed => {
      let updated_reg : @ramdisk.StagedRegistration = {
        ..reg,
        origin_dir: res.new_generation_dir,
        baseline: res.new_manifest,
      }
      match @ramdisk.save_staged_registration(reg_file, updated_reg) {
        Err(e) =>
          return cli_err(
            StorageError(
              "flush committed generation " +
              res.new_generation +
              " but failed to persist updated staged baseline registration: " +
              e.message(),
            ),
            json,
          )
        Ok(_) => ()
      }
    }
  }
  if json {
    cli_ok(
      @ramdisk.json_kv_obj([
        ("ok", "true"),
        ("command", @ramdisk.json_quote("flush")),
        ("workspace", @ramdisk.json_quote(workspace)),
        ("managed_root", @ramdisk.json_quote(res.managed_root)),
        ("previous_generation", @ramdisk.json_quote(res.previous_generation)),
        ("new_generation", @ramdisk.json_quote(res.new_generation)),
        ("new_gen_number", res.new_gen_number.to_string()),
        ("new_generation_dir", @ramdisk.json_quote(res.new_generation_dir)),
        ("manifest_digest", @ramdisk.json_quote(res.new_manifest.manifest_digest)),
        ("status", @ramdisk.json_quote(status_label)),
        ("added", @ramdisk.json_str_array(res.diff.added)),
        ("modified", @ramdisk.json_str_array(res.diff.modified)),
        ("deleted", @ramdisk.json_str_array(res.diff.deleted)),
      ]),
    )
  } else {
    cli_ok(
      "Flushed workspace " +
      workspace +
      "\n  managed_root: " +
      res.managed_root +
      "\n  generation: " +
      res.previous_generation +
      " -> " +
      res.new_generation +
      "\n  status: " +
      status_label +
      "\n  manifest_digest: " +
      res.new_manifest.manifest_digest,
    )
  }
}

///|
fn format_checkpoint_result_json(res : @ramdisk.CheckpointResult) -> String {
  @ramdisk.json_kv_obj([
    ("workspace", @ramdisk.json_quote(res.created.workspace_id)),
    ("checkpoint_id", @ramdisk.json_quote(res.created.checkpoint_id)),
    ("generation", res.created.generation.to_string()),
    ("checkpoint_dir", @ramdisk.json_quote(res.created.checkpoint_dir)),
    ("manifest_digest", @ramdisk.json_quote(res.created.manifest_digest)),
    ("entry_count", res.created.entry_count.to_string()),
    ("created_at_ms", res.created.created_at_ms.to_string()),
    ("retained_count", res.retention.retained.length().to_string()),
    ("retired", @ramdisk.json_str_array(res.retention.retired)),
  ])
}

///|
fn handle_checkpoint(workspace : String, keep : Int, json : Bool) -> CliOutput {
  v030_with_state_pub_lock(get_state_root(), json, fn() {
    handle_checkpoint_locked(workspace, keep, json)
  })
}

///|
fn handle_checkpoint_locked(
  workspace : String,
  keep : Int,
  json : Bool,
) -> CliOutput {
  match enforce_cli_post_cutover_legacy_guard("", "", json) {
    Some(denied) => return denied
    None => ()
  }
  let ckpt_root = checkpoint_root_dir()
  if workspace.length() > 0 {
    let reg = match @ramdisk.load_staged_registration(staged_reg_path(workspace)) {
      Ok(r) => r
      Err(e) => return cli_err(e, json)
    }
    let res = match
      @ramdisk.checkpoint_staged_workspace(
        workspace,
        reg.staged_dir,
        ckpt_root,
        keep_count=keep,
      ) {
      Ok(r) => r
      Err(e) => return cli_err(e, json)
    }
    if json {
      return cli_ok(
        @ramdisk.json_kv_obj([
          ("ok", "true"),
          ("command", @ramdisk.json_quote("checkpoint")),
          ("keep", keep.to_string()),
          ("checkpoint", format_checkpoint_result_json(res)),
        ]),
      )
    }
    return cli_ok(
      "Checkpointed workspace " +
      workspace +
      "\n  checkpoint_id: " +
      res.created.checkpoint_id +
      "\n  generation: " +
      res.created.generation.to_string() +
      "\n  manifest_digest: " +
      res.created.manifest_digest +
      "\n  retained: " +
      res.retention.retained.length().to_string() +
      " retired: " +
      res.retention.retired.length().to_string(),
    )
  }

  // Checkpoint all registered staged workspaces
  let reg_dir = staged_registry_dir()
  let results : Array[@ramdisk.CheckpointResult] = []
  if @ramdisk.is_dir(reg_dir) {
    let files = match @ramdisk.list_dir(reg_dir) {
      Ok(fs) => fs
      Err(e) => return cli_err(e, json)
    }
    for fname in files {
      if !str_ends_with(fname, ".reg") {
        continue
      }
      let ws_id = strip_suffix(fname, ".reg")
      let reg = match @ramdisk.load_staged_registration(@ramdisk.path_join(reg_dir, fname)) {
        Ok(r) => r
        Err(e) => return cli_err(e, json)
      }
      let res = match
        @ramdisk.checkpoint_staged_workspace(
          ws_id,
          reg.staged_dir,
          ckpt_root,
          keep_count=keep,
        ) {
        Ok(r) => r
        Err(e) => return cli_err(e, json)
      }
      results.push(res)
    }
  }
  if json {
    let items : Array[String] = []
    for r in results {
      items.push(format_checkpoint_result_json(r))
    }
    cli_ok(
      @ramdisk.json_kv_obj([
        ("ok", "true"),
        ("command", @ramdisk.json_quote("checkpoint")),
        ("keep", keep.to_string()),
        ("count", results.length().to_string()),
        ("checkpoints", json_raw_array(items)),
      ]),
    )
  } else {
    let sb = StringBuilder()
    sb.write_string("Checkpointed " + results.length().to_string() + " workspace(s)")
    for r in results {
      sb.write_string(
        "\n  " +
        r.created.workspace_id +
        " id=" +
        r.created.checkpoint_id +
        " gen=" +
        r.created.generation.to_string() +
        " digest=" +
        r.created.manifest_digest,
      )
    }
    cli_ok(sb.to_string())
  }
}

///|
fn format_worktree_entry_json(e : @ramdisk.WorktreeEntry) -> String {
  @ramdisk.json_kv_obj([
    ("path", @ramdisk.json_quote(e.path)),
    ("head_oid", @ramdisk.json_quote(e.head_oid)),
    ("branch", @ramdisk.json_quote(e.branch)),
    ("is_bare", bool_json(e.is_bare)),
    ("is_detached", bool_json(e.is_detached)),
    ("is_locked", bool_json(e.is_locked)),
    ("is_prunable", bool_json(e.is_prunable)),
  ])
}

///|
fn derive_repo_from_common_git_dir(common_dir : String) -> String {
  if str_ends_with(common_dir, "/.git") {
    @ramdisk.parent_dir(common_dir)
  } else {
    common_dir
  }
}

///|
fn handle_worktree(subcmd : WorktreeCmd) -> CliOutput {
  match subcmd {
    Commit(json~, ..) | Add(json~, ..) | Remove(json~, ..) | Prune(json~, ..) =>
      v030_with_state_pub_lock(get_state_root(), json, fn() {
        handle_worktree_locked(subcmd)
      })
    List(..) => handle_worktree_locked(subcmd)
  }
}

///|
fn handle_worktree_locked(subcmd : WorktreeCmd) -> CliOutput {
  match subcmd {
    Commit(lease~, json~, ..) =>
      match enforce_cli_post_cutover_legacy_guard("", lease, json) {
        Some(denied) => return denied
        None => ()
      }
    Add(json~, ..) | Remove(json~, ..) | Prune(json~, ..) =>
      match enforce_cli_post_cutover_legacy_guard("", "", json) {
        Some(denied) => return denied
        None => ()
      }
    List(..) => ()
  }
  match subcmd {
    Add(repo~, branch~, name~, mount~, base_ref~, workspace~, json~) => {
      let wt_name = if name.length() > 0 { name } else { sanitize_branch_name(branch) }
      let bound_ws = if workspace.length() > 0 { workspace } else { wt_name }
      let wt_parent = @ramdisk.path_join(mount, "worktrees")
      match @ramdisk.mkdir_p(wt_parent, mode=0o755) {
        Err(e) => return cli_err(e, json)
        Ok(_) => ()
      }
      let wt_path = @ramdisk.path_join(wt_parent, wt_name)
      let git_bin = match @ramdisk.resolve_trusted_git() {
        Ok(p) => p
        Err(e) => return cli_err(e, json)
      }
      let branch_exists = match
        @ramdisk.run_argv([
          git_bin, "-C", repo, "show-ref", "--verify", "--quiet", "refs/heads/" + branch,
        ]) {
        Ok(r) => r.returncode == 0
        Err(_) => false
      }
      let create_branch = base_ref.length() > 0 || !branch_exists
      let entry = match
        @ramdisk.worktree_add(
          repo,
          wt_path,
          branch,
          create_branch~,
          start_point=base_ref,
        ) {
        Ok(e) => e
        Err(e) => return cli_err(e, json)
      }
      match register_worktree_binding(bound_ws, entry.path, repo, entry.branch) {
        Err(e) => return cli_err(e, json)
        Ok(_) => ()
      }
      if json {
        cli_ok(
          @ramdisk.json_kv_obj([
            ("ok", "true"),
            ("command", @ramdisk.json_quote("worktree add")),
            ("workspace", @ramdisk.json_quote(bound_ws)),
            ("worktree", format_worktree_entry_json(entry)),
          ]),
        )
      } else {
        cli_ok(
          "Added linked worktree " +
          entry.path +
          "\n  workspace: " +
          bound_ws +
          "\n  branch: " +
          entry.branch +
          "\n  head: " +
          entry.head_oid,
        )
      }
    }
    Commit(worktree~, message~, push~, workspace~, lease~, observed_tokens~, json~) => {
      if workspace.length() == 0 {
        return cli_err(
          InvalidInput("worktree commit requires --workspace ID"),
          json,
        )
      }
      let commit_payload = "worktree_commit|" +
        workspace +
        "|" +
        worktree +
        "|" +
        message
      let op_digest = @ramdisk.sha256_hex(commit_payload)
      match
        verify_cli_freshness_lease(
          lease,
          Some(workspace),
          "worktree_commit",
          op_digest,
          observed_tokens~,
          dispatch_payload=commit_payload,
        ) {
        Err(e) => return cli_err(e, json)
        Ok(_) => ()
      }
      let bound = match verify_worktree_belongs_to_workspace(workspace, worktree) {
        Ok(b) => b
        Err(e) => return cli_err(e, json)
      }
      let oid = match
        @ramdisk.worktree_commit(bound.worktree_path, message, stage_all=true) {
        Ok(o) => o
        Err(e) => return cli_err(e, json)
      }
      let mut pushed = false
      if push {
        let git_bin = match @ramdisk.resolve_trusted_git() {
          Ok(p) => p
          Err(e) => return cli_err(e, json)
        }
        match @ramdisk.run_argv([git_bin, "-C", bound.worktree_path, "push"]) {
          Ok(r) =>
            if r.returncode != 0 {
              return cli_err(
                HostCommandError(
                  "git push failed (" +
                  r.returncode.to_string() +
                  "): " +
                  trim_ascii_whitespace(r.stderr),
                ),
                json,
              )
            } else {
              pushed = true
            }
          Err(e) => return cli_err(e, json)
        }
      }
      if json {
        cli_ok(
          @ramdisk.json_kv_obj([
            ("ok", "true"),
            ("command", @ramdisk.json_quote("worktree commit")),
            ("workspace", @ramdisk.json_quote(workspace)),
            ("worktree", @ramdisk.json_quote(bound.worktree_path)),
            ("commit_oid", @ramdisk.json_quote(oid)),
            ("pushed", bool_json(pushed)),
          ]),
        )
      } else {
        cli_ok(
          "Committed worktree " +
          bound.worktree_path +
          "\n  workspace: " +
          workspace +
          "\n  commit: " +
          oid +
          "\n  pushed: " +
          bool_json(pushed),
        )
      }
    }
    Remove(worktree~, force~, delete_branch~, json~) => {
      let st = match @ramdisk.worktree_status(worktree) {
        Ok(s) => s
        Err(e) => return cli_err(e, json)
      }
      if st.common_git_dir.length() == 0 {
        return cli_err(
          WorkspaceScopeError("cannot determine durable repository for worktree: " + worktree),
          json,
        )
      }
      let repo_dir = derive_repo_from_common_git_dir(st.common_git_dir)
      let mut branch_name = ""
      if delete_branch {
        match @ramdisk.worktree_list(repo_dir) {
          Ok(entries) =>
            for e in entries {
              if e.path == worktree {
                branch_name = e.branch
              }
            }
          Err(_) => ()
        }
      }
      let canon_before_remove = match canonicalize_existing_path(worktree) {
        Ok(p) => p
        Err(_) => worktree
      }
      match @ramdisk.worktree_remove(repo_dir, worktree, force~) {
        Err(e) => return cli_err(e, json)
        Ok(_) => ()
      }
      ignore(unregister_worktree_binding(canon_before_remove))
      let mut branch_deleted = false
      if delete_branch && branch_name.length() > 0 {
        let git_bin = match @ramdisk.resolve_trusted_git() {
          Ok(p) => p
          Err(e) => return cli_err(e, json)
        }
        // Always use safe `git branch -d` (never `-D`) so unmerged branches are preserved.
        match @ramdisk.run_argv([git_bin, "-C", repo_dir, "branch", "-d", branch_name]) {
          Ok(r) =>
            if r.returncode != 0 {
              return cli_err(
                WorkspaceScopeError(
                  "worktree removed, but safe branch deletion refused for '" +
                  branch_name +
                  "': " +
                  trim_ascii_whitespace(r.stderr),
                ),
                json,
              )
            } else {
              branch_deleted = true
            }
          Err(e) => return cli_err(e, json)
        }
      }
      if json {
        cli_ok(
          @ramdisk.json_kv_obj([
            ("ok", "true"),
            ("command", @ramdisk.json_quote("worktree remove")),
            ("worktree", @ramdisk.json_quote(worktree)),
            ("repo_dir", @ramdisk.json_quote(repo_dir)),
            ("removed", "true"),
            ("branch_deleted", bool_json(branch_deleted)),
          ]),
        )
      } else {
        cli_ok(
          "Removed worktree " +
          worktree +
          "\n  repo: " +
          repo_dir +
          "\n  branch_deleted: " +
          bool_json(branch_deleted),
        )
      }
    }
    Prune(repo~, mount~, dry_run~, json~) => {
      if repo.length() > 0 {
        let out = match @ramdisk.worktree_prune(repo, dry_run~) {
          Ok(o) => trim_ascii_whitespace(o)
          Err(e) => return cli_err(e, json)
        }
        if json {
          return cli_ok(
            @ramdisk.json_kv_obj([
              ("ok", "true"),
              ("command", @ramdisk.json_quote("worktree prune")),
              ("repo", @ramdisk.json_quote(repo)),
              ("dry_run", bool_json(dry_run)),
              ("output", @ramdisk.json_quote(out)),
            ]),
          )
        }
        return cli_ok("Pruned worktrees for " + repo + (if out.length() > 0 { "\n" + out } else { "" }))
      }
      // Discover repos linked from mount/worktrees
      let seen : Map[String, Bool] = Map([])
      let pruned_repos : Array[String] = []
      for wt_path in discover_active_worktrees(mount) {
        match @ramdisk.worktree_status(wt_path) {
          Ok(st) =>
            if st.common_git_dir.length() > 0 {
              let rdir = derive_repo_from_common_git_dir(st.common_git_dir)
              if !seen.contains(rdir) {
                seen[rdir] = true
                match @ramdisk.worktree_prune(rdir, dry_run~) {
                  Ok(_) => pruned_repos.push(rdir)
                  Err(e) => return cli_err(e, json)
                }
              }
            }
          Err(_) => ()
        }
      }
      if json {
        cli_ok(
          @ramdisk.json_kv_obj([
            ("ok", "true"),
            ("command", @ramdisk.json_quote("worktree prune")),
            ("mount", @ramdisk.json_quote(mount)),
            ("dry_run", bool_json(dry_run)),
            ("repos_pruned", @ramdisk.json_str_array(pruned_repos)),
          ]),
        )
      } else {
        cli_ok(
          "Pruned " +
          pruned_repos.length().to_string() +
          " discovered repository(ies) under " +
          mount,
        )
      }
    }
    List(repo~, mount~, json~) => {
      let entries : Array[@ramdisk.WorktreeEntry] = []
      if repo.length() > 0 {
        match @ramdisk.worktree_list(repo) {
          Ok(es) =>
            for e in es {
              entries.push(e)
            }
          Err(e) => return cli_err(e, json)
        }
      } else {
        for wt_path in discover_active_worktrees(mount) {
          match @ramdisk.worktree_status(wt_path) {
            Ok(st) =>
              entries.push({
                path: wt_path,
                head_oid: "",
                branch: "",
                is_bare: false,
                is_detached: false,
                is_locked: false,
                is_prunable: !st.is_linked,
                lock_reason: "",
                prunable_reason: "",
              })
            Err(_) => ()
          }
        }
      }
      if json {
        let items : Array[String] = []
        for e in entries {
          items.push(format_worktree_entry_json(e))
        }
        cli_ok(
          @ramdisk.json_kv_obj([
            ("ok", "true"),
            ("command", @ramdisk.json_quote("worktree list")),
            ("count", entries.length().to_string()),
            ("worktrees", json_raw_array(items)),
          ]),
        )
      } else {
        let sb = StringBuilder()
        sb.write_string("Worktrees (" + entries.length().to_string() + ")")
        for e in entries {
          sb.write_string(
            "\n  " +
            e.path +
            (if e.branch.length() > 0 { " [" + e.branch + "]" } else { "" }) +
            (if e.head_oid.length() > 0 { " " + e.head_oid } else { "" }),
          )
        }
        cli_ok(sb.to_string())
      }
    }
  }
}

///|
fn handle_purge(
  caches : Bool,
  confirm : Bool,
  owner_ack : String,
  lease : String,
  observed_tokens : Int64?,
  mount : String,
  json : Bool,
) -> CliOutput {
  v030_with_state_pub_lock(get_state_root(), json, fn() {
    handle_purge_locked(
      caches, confirm, owner_ack, lease, observed_tokens, mount, json,
    )
  })
}

///|
fn handle_purge_locked(
  caches : Bool,
  confirm : Bool,
  owner_ack : String,
  lease : String,
  observed_tokens : Int64?,
  mount : String,
  json : Bool,
) -> CliOutput {
  match enforce_cli_post_cutover_legacy_guard(owner_ack, lease, json) {
    Some(denied) => return denied
    None => ()
  }
  if !caches {
    return cli_err(InvalidInput("purge requires --caches"), json)
  }
  ignore(confirm)
  // Verify mount is a registered verified tmpfs before touching anything.
  let (expected_dev_id, _) = match verify_registered_tmpfs_mount(mount) {
    Err(e) => return cli_err(e, json)
    Ok(v) => v
  }
  let active_wts = discover_active_worktrees(mount)
  let context_dir = @ramdisk.path_join(mount, "context")
  let cache_subdirs = [
    "tmp", "cache", "caches", "uv", "pip", "pytest", "triton", "torchinductor", "cuda",
  ]
  let plan = match
    @ramdisk.plan_scoped_cache_purge(
      mount,
      cache_subdirs,
      active_wts,
      context_dir,
      expected_dev_id~,
    ) {
    Ok(p) => p
    Err(e) => return cli_err(e, json)
  }
  let op_digest = @ramdisk.sha256_hex("purge|" + mount + "|" + plan.plan_digest)
  // If a lease was supplied, validate it immediately so bad/expired/tampered leases exit 5.
  let purge_payload = "purge|" + mount + "|" + plan.plan_digest
  if lease.length() > 0 {
    match
      verify_cli_freshness_lease(
        lease,
        None,
        "purge",
        op_digest,
        observed_tokens~,
        dispatch_payload=purge_payload,
      ) {
      Err(e) => return cli_err(e, json)
      Ok(_) => ()
    }
  }
  let binding_prefix = "/dreamscape/purge" + mount + "/"
  let binding_path = binding_prefix + plan.plan_digest
  if owner_ack.length() == 0 {
    return cli_err(
      OwnerActionRequired(
        "purge --caches on " +
        mount +
        " requires PrivilegeDispatcher-signed --owner-ack bound to " +
        binding_path +
        " and a fresh --lease (plan_digest=" +
        plan.plan_digest +
        ", eligible=" +
        plan.eligible_paths.length().to_string() +
        ")",
      ),
      json,
    )
  }
  if lease.length() == 0 {
    match
      verify_cli_freshness_lease(
        "",
        None,
        "purge",
        op_digest,
        observed_tokens~,
      ) {
      Err(e) => return cli_err(e, json)
      Ok(_) => ()
    }
  }
  let auth = match
    verify_and_consume_cli_owner_ack(
      owner_ack,
      ForceFlush,
      binding_path,
      plan.eligible_paths.length().to_int64(),
      NoSwap,
      "scoped tmpfs cache purge on " +
      mount +
      " (plan_digest=" +
      plan.plan_digest +
      ")",
    ) {
    Ok(a) => a
    Err(e) => return cli_err(e, json)
  }
  // Extract the verified plan digest from the owner-signed binding path (never self-supply).
  if !str_starts_with(auth.mount_path, binding_prefix) {
    return cli_err(
      AuthorizationDenied("owner ack binding path mismatch for purge"),
      json,
    )
  }
  let verified_plan_digest = auth.mount_path[binding_prefix.length():].to_owned()
  // Re-verify live registered tmpfs mount identity right before execution.
  match verify_registered_tmpfs_mount(mount) {
    Err(e) => return cli_err(e, json)
    Ok((reverified_dev_id, _)) =>
      if reverified_dev_id != expected_dev_id {
        return cli_err(
          MountInvalid("registered mount dev_id changed between plan and execute"),
          json,
        )
      }
  }
  let purged = match @ramdisk.execute_scoped_cache_purge(plan, verified_plan_digest) {
    Ok(p) => p
    Err(e) => return cli_err(e, json)
  }
  if json {
    cli_ok(
      @ramdisk.json_kv_obj([
        ("ok", "true"),
        ("command", @ramdisk.json_quote("purge")),
        ("mount", @ramdisk.json_quote(mount)),
        ("plan_digest", @ramdisk.json_quote(plan.plan_digest)),
        ("ack_nonce", @ramdisk.json_quote(auth.nonce)),
        ("purged_paths", @ramdisk.json_str_array(purged)),
        ("protected_paths", @ramdisk.json_str_array(plan.protected_paths)),
        ("skipped_count", plan.skipped.length().to_string()),
      ]),
    )
  } else {
    cli_ok(
      "Purged " +
      purged.length().to_string() +
      " cache directory(ies) under " +
      mount +
      " (plan_digest=" +
      plan.plan_digest +
      ")",
    )
  }
}

// ============================================================================
// Live Owner-Authenticated Tier-0 Pin Write (`context pin`) &
// Anti-Rot Context Recall (`context recall`)
// ============================================================================

///|
fn cli_tier_from_int(v : Int64) -> Result[@ramdisk.ContextTier, @ramdisk.DreamscapeError] {
  if v == 0L {
    Ok(Tier0Authority)
  } else if v == 1L {
    Ok(Tier1Workflow)
  } else if v == 2L {
    Ok(Tier2Compaction)
  } else if v == 3L {
    Ok(Tier3Evidence)
  } else {
    Err(CorruptStorage("invalid context tier value in projection: " + v.to_string()))
  }
}

///|
fn cli_trust_class_from_label(
  s : String,
) -> Result[@ramdisk.TrustClass, @ramdisk.DreamscapeError] {
  if s == "owner_authenticated" {
    Ok(OwnerAuthenticated)
  } else if s == "verified_receipt" {
    Ok(VerifiedReceipt)
  } else if s == "system_checkpoint" {
    Ok(SystemCheckpoint)
  } else if s == "untrusted_evidence" {
    Ok(UntrustedEvidence)
  } else if s == "quarantined" {
    Ok(Quarantined)
  } else {
    Err(CorruptStorage("invalid trust_class value in projection: " + s))
  }
}

///|
/// Canonical digest over an authoritative snapshot's records so a derived tmpfs
/// projection is cryptographically bound to the local-SSD snapshot content,
/// not merely its generation number (`Fable #1`, `Sol High #3, #10`).
fn snapshot_records_digest(records : Array[@ramdisk.AuthorityRecord]) -> String {
  let sb = StringBuilder()
  sb.write_string("dreamscape.snapshot_digest.v1\n")
  for r in records {
    sb.write_string(r.workspace_id)
    sb.write_char('|')
    sb.write_string(r.tier.to_int().to_string())
    sb.write_char('|')
    sb.write_string(r.record_id)
    sb.write_char('|')
    sb.write_string(r.revision.to_string())
    sb.write_char('|')
    match r.superseded_by {
      Some(s) => sb.write_string("sup:" + s)
      None => sb.write_string("active")
    }
    sb.write_char('|')
    sb.write_string(r.trust_class.label())
    sb.write_char('|')
    sb.write_string(@ramdisk.sha256_hex(r.title))
    sb.write_char('|')
    sb.write_string(@ramdisk.sha256_hex(r.body))
    sb.write_char('|')
    sb.write_string(r.content_digest)
    sb.write_char('\n')
  }
  @ramdisk.sha256_hex(sb.to_string())
}

///|
/// Computes a digest over derived (non-Tier-0: Tiers 1/2/3) authority records so
/// Tier-0-stripped tmpfs projections verify exact content parity against SSD (`Sol New High 2`).
fn snapshot_derived_records_digest(
  records : Array[@ramdisk.AuthorityRecord],
) -> String {
  let sb = StringBuilder()
  sb.write_string("dreamscape.derived_snapshot_digest.v1\n")
  for r in records {
    if r.tier == Tier0Authority {
      continue
    }
    sb.write_string(r.workspace_id)
    sb.write_char('|')
    sb.write_string(r.tier.to_int().to_string())
    sb.write_char('|')
    sb.write_string(r.record_id)
    sb.write_char('|')
    sb.write_string(r.revision.to_string())
    sb.write_char('|')
    match r.superseded_by {
      Some(s) => sb.write_string("sup:" + s)
      None => sb.write_string("active")
    }
    sb.write_char('|')
    sb.write_string(r.trust_class.label())
    sb.write_char('|')
    sb.write_string(@ramdisk.sha256_hex(r.title))
    sb.write_char('|')
    sb.write_string(@ramdisk.sha256_hex(r.body))
    sb.write_char('|')
    sb.write_string(r.content_digest)
    sb.write_char('\n')
  }
  @ramdisk.sha256_hex(sb.to_string())
}

///|
/// Verifies that a tmpfs projection database file and its parent directories are
/// non-symlinks and bound to the registered tmpfs `expected_dev_id` (`Sol H10`, `Fable N1`).
fn verify_tmpfs_projection_file_on_mount(
  ram_mount : String,
  workspace : String,
  db_path : String,
  expected_dev_id : Int64,
) -> Bool {
  if expected_dev_id <= 0L {
    return false
  }
  let ctx_root = @ramdisk.path_join(ram_mount, "context")
  let ws_ctx_dir = @ramdisk.path_join(ctx_root, workspace)
  if @ramdisk.is_symlink(ram_mount) ||
    @ramdisk.is_symlink(ctx_root) ||
    @ramdisk.is_symlink(ws_ctx_dir) ||
    @ramdisk.is_symlink(db_path) ||
    !@ramdisk.is_dir(ws_ctx_dir) ||
    !@ramdisk.is_file(db_path) {
    return false
  }
  match cli_mount_stat_override.val {
    None =>
      match (@ramdisk.stat_mount(ws_ctx_dir), @ramdisk.stat_mount(db_path)) {
        (Ok(parent_st), Ok(file_st)) =>
          parent_st.is_tmpfs &&
          parent_st.fs_magic == @ramdisk.TMPFS_MAGIC &&
          parent_st.dev_id == expected_dev_id &&
          file_st.is_tmpfs &&
          file_st.fs_magic == @ramdisk.TMPFS_MAGIC &&
          file_st.dev_id == expected_dev_id
        _ => false
      }
    Some(ov) =>
      if !ov.is_tmpfs ||
        ov.fs_magic != @ramdisk.TMPFS_MAGIC ||
        ov.dev_id != expected_dev_id {
        false
      } else {
        // Even under mount-stat override, bind the opened file & parent to the mount root's real device.
        match
          (
            @ramdisk.stat_mount(ram_mount),
            @ramdisk.stat_mount(ws_ctx_dir),
            @ramdisk.stat_mount(db_path),
          ) {
          (Ok(root_st), Ok(parent_st), Ok(file_st)) =>
            parent_st.dev_id == root_st.dev_id && file_st.dev_id == root_st.dev_id
          _ => false
        }
      }
  }
}

///|
/// Verifies that an already-opened pinned-fd SQLite database handle resides on the
/// persisted registered tmpfs mount device & mount ID (`Sol H10`, `Fable B1/C1`),
/// using real `fstat()` (`SqlDb::file_dev_id()`) and `statx(..., STATX_MNT_ID)`
/// (`SqlDb::file_mnt_id()`) on the handle's pinned OS fd — ZERO pathname re-stat.
fn verify_opened_sql_db_on_mount(
  ram_db : @ramdisk.SqlDb,
  ram_mount : String,
  expected_dev_id : Int64,
  expected_mnt_id? : Int64 = 0L,
) -> Bool {
  if expected_dev_id <= 0L {
    return false
  }
  let opened_dev = match ram_db.file_dev_id() {
    Ok(d) => d
    Err(_) => return false
  }
  let opened_mnt = match ram_db.file_mnt_id() {
    Ok(m) => m
    Err(_) => return false
  }
  match cli_mount_stat_override.val {
    None =>
      opened_dev == expected_dev_id &&
      (expected_mnt_id <= 0L || opened_mnt == expected_mnt_id)
    Some(ov) =>
      if !ov.is_tmpfs ||
        ov.fs_magic != @ramdisk.TMPFS_MAGIC ||
        ov.dev_id != expected_dev_id {
        false
      } else {
        match (@ramdisk.stat_mount(ram_mount), @ramdisk.stat_mount_id(ram_mount)) {
          (Ok(root_st), Ok(root_mnt)) =>
            opened_dev == root_st.dev_id && opened_mnt == root_mnt
          _ => false
        }
      }
  }
}

///|
/// Ensures a private owner-only (`0700`) directory exists under a single pinned
/// `PinnedMountDir` strictly via `O_DIRECTORY | O_NOFOLLOW` dirfd operations
/// checking both `st_dev` and `statx` `mnt_id` (`Sol H10`, `Fable B2`).
fn ensure_private_dir_0700_at_dirfd(
  mount_dir : @ramdisk.PinnedMountDir,
  rel_dir : String,
) -> Result[Unit, @ramdisk.DreamscapeError] {
  match mount_dir.mkdir(rel_dir, mode=0o700) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match mount_dir.chmod_fsync(rel_dir, 0o700) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match mount_dir.stat(rel_dir) {
    Err(e) => Err(e)
    Ok(st) =>
      if st.kind != 2 || st.dev_id != st.base_dev_id {
        Err(
          WorkspaceScopeError(
            "symlink or mount escape rejected for private directory: " +
            rel_dir,
          ),
        )
      } else if (st.mode & 0o777) != 0o700 {
        Err(
          StorageError(
            "private directory did not retain mode 0700: " + rel_dir,
          ),
        )
      } else {
        Ok(())
      }
  }
}

///|
/// Opens a tmpfs RAM authority projection strictly read-only via verified `openat` +
/// `sqlite3_deserialize` (`openat(mount_dirfd, rel, O_RDONLY | O_NOFOLLOW)` -> `fstat`
/// `S_ISREG`/mode `0400` + `fstatfs(TMPFS_MAGIC)` + `statx(STATX_MNT_ID)` -> exact byte
/// read into `:memory:` via `sqlite3_deserialize(..., FREEONCLOSE | READONLY)`, ZERO
/// pathname passed to SQLite) inside ONE SQLite read transaction (`Sol H10`, `Fable C1`).
fn read_ram_authority_projection_readonly_at_dirfd(
  mount_dir : @ramdisk.PinnedMountDir,
  ram_mount : String,
  rel_path : String,
  workspace : String,
  expected_dev_id : Int64,
  expected_mnt_id? : Int64 = 0L,
) -> Result[(Int64, Int64, Array[@ramdisk.AuthorityRecord]), @ramdisk.DreamscapeError] {
  let require_tmpfs = cli_mount_stat_override.val is None
  let pin_dev = if require_tmpfs { expected_dev_id } else { 0L }
  let pin_mnt = if require_tmpfs { expected_mnt_id } else { 0L }
  let db = match
    @ramdisk.sql_open_readonly_at_dirfd(
      mount_dir,
      rel_path,
      expected_dev_id=pin_dev,
      expected_mnt_id=pin_mnt,
      require_tmpfs~,
    ) {
    Ok(d) => d
    Err(e) => return Err(e)
  }
  defer db.close()
  if !verify_opened_sql_db_on_mount(
      db,
      ram_mount,
      expected_dev_id,
      expected_mnt_id~,
    ) {
    return Err(
      MountInvalid(
        "opened tmpfs authority projection is not on registered mount dev_id=" +
        expected_dev_id.to_string(),
      ),
    )
  }
  match db.exec("BEGIN;") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let (gen, auth_rev) = match
    db.prepare(
      "SELECT generation, authority_view_rev FROM workspace_meta WHERE workspace_id = ?1;",
    ) {
    Err(e) => {
      ignore(db.exec("ROLLBACK;"))
      return Err(e)
    }
    Ok(st) => {
      defer st.finalize()
      match st.bind_text(1, workspace) {
        Err(e) => {
          ignore(db.exec("ROLLBACK;"))
          return Err(e)
        }
        Ok(_) => ()
      }
      let rc = st.step()
      if rc != @ramdisk.SQLITE_ROW {
        ignore(db.exec("ROLLBACK;"))
        return Err(CorruptStorage("missing workspace_meta in ram projection"))
      }
      (st.col_int64(0), st.col_int64(1))
    }
  }
  let records : Array[@ramdisk.AuthorityRecord] = []
  match
    db.prepare(
      "SELECT workspace_id, record_id, tier, revision, superseded_by, trust_class, title, body, content_digest, created_ms FROM authority_records WHERE workspace_id = ?1 ORDER BY tier ASC, record_id ASC, revision ASC;",
    ) {
    Err(e) => {
      ignore(db.exec("ROLLBACK;"))
      return Err(e)
    }
    Ok(st) => {
      defer st.finalize()
      match st.bind_text(1, workspace) {
        Err(e) => {
          ignore(db.exec("ROLLBACK;"))
          return Err(e)
        }
        Ok(_) => ()
      }
      let mut rc = st.step()
      while rc == @ramdisk.SQLITE_ROW {
        let tier = match cli_tier_from_int(st.col_int64(2)) {
          Ok(t) => t
          Err(e) => {
            ignore(db.exec("ROLLBACK;"))
            return Err(e)
          }
        }
        let trust = match cli_trust_class_from_label(st.col_text(5)) {
          Ok(tc) => tc
          Err(e) => {
            ignore(db.exec("ROLLBACK;"))
            return Err(e)
          }
        }
        let sup : String? = if st.col_is_null(4) {
          None
        } else {
          Some(st.col_text(4))
        }
        records.push({
          workspace_id: st.col_text(0),
          record_id: st.col_text(1),
          tier,
          revision: st.col_int64(3),
          superseded_by: sup,
          trust_class: trust,
          title: st.col_text(6),
          body: st.col_text(7),
          content_digest: st.col_text(8),
          created_ms: st.col_int64(9),
        })
        rc = st.step()
      }
      if rc != @ramdisk.SQLITE_DONE {
        ignore(db.exec("ROLLBACK;"))
        return Err(StorageError("ram projection scan failed"))
      }
    }
  }
  if !verify_opened_sql_db_on_mount(
      db,
      ram_mount,
      expected_dev_id,
      expected_mnt_id~,
    ) {
    ignore(db.exec("ROLLBACK;"))
    return Err(
      MountInvalid(
        "tmpfs authority projection handle left registered mount dev_id=" +
        expected_dev_id.to_string(),
      ),
    )
  }
  ignore(db.exec("COMMIT;"))
  Ok((gen, auth_rev, records))
}

///|
fn read_ram_authority_projection_readonly(
  ram_mount : String,
  ram_db_path : String,
  workspace : String,
  expected_dev_id : Int64,
  expected_mnt_id? : Int64 = 0L,
) -> Result[(Int64, Int64, Array[@ramdisk.AuthorityRecord]), @ramdisk.DreamscapeError] {
  let expected_rel = "context/" + workspace + "/authority.sqlite"
  let expected_path = @ramdisk.path_join(ram_mount, expected_rel)
  if ram_db_path != expected_path {
    return Err(
      MountInvalid(
        "ram projection path '" +
        ram_db_path +
        "' is outside registered mount '" +
        ram_mount +
        "'",
      ),
    )
  }
  let require_tmpfs = cli_mount_stat_override.val is None
  let pin_dev = if require_tmpfs { expected_dev_id } else { 0L }
  let pin_mnt = if require_tmpfs { expected_mnt_id } else { 0L }
  let mount_dir = match
    @ramdisk.open_mount_dirfd(
      ram_mount,
      expected_dev_id=pin_dev,
      expected_mnt_id=pin_mnt,
      require_tmpfs~,
    ) {
    Ok(d) => d
    Err(e) => return Err(e)
  }
  defer mount_dir.close()
  read_ram_authority_projection_readonly_at_dirfd(
    mount_dir,
    ram_mount,
    expected_rel,
    workspace,
    expected_dev_id,
    expected_mnt_id~,
  )
}

///|
fn handle_context_pin(
  workspace : String,
  record_id : String,
  title : String,
  body : String,
  owner_ack : String,
  json : Bool,
) -> CliOutput {
  v030_with_state_pub_lock(get_state_root(), json, fn() {
    handle_context_pin_locked(workspace, record_id, title, body, owner_ack, json)
  })
}

///|
fn handle_context_pin_locked(
  workspace : String,
  record_id : String,
  title : String,
  body : String,
  owner_ack : String,
  json : Bool,
) -> CliOutput {
  match enforce_cli_post_cutover_legacy_guard(owner_ack, "", json) {
    Some(denied) => return denied
    None => ()
  }
  // Validate Tier-0 framing BEFORE verifying/consuming owner ack or committing (`Sol New High 1`).
  if @ramdisk.tier_has_framing_break_chars(workspace) {
    return cli_err(
      InvalidInput(
        "--workspace contains forbidden control or Tier-0 framing characters",
      ),
      json,
    )
  }
  if @ramdisk.tier_has_framing_break_chars(record_id) {
    return cli_err(
      InvalidInput(
        "--record-id contains forbidden control or Tier-0 framing characters",
      ),
      json,
    )
  }
  match validate_pin_title(title, "--title") {
    Err(e) => return cli_err(e, json)
    Ok(_) => ()
  }
  match validate_pin_body(body, "--body") {
    Err(e) => return cli_err(e, json)
    Ok(_) => ()
  }
  let content_digest = @ramdisk.sha256_hex(title + "\n" + body)
  let binding_path = "/dreamscape/pin/" +
    workspace +
    "/" +
    record_id +
    "/" +
    content_digest
  let body_bytes = @ramdisk.str_to_utf8(body).length().to_int64()
  let auth = match
    verify_and_consume_cli_owner_ack(
      owner_ack,
      ForceFlush,
      binding_path,
      body_bytes,
      NoSwap,
      "commit OwnerAuthenticated Tier 0 pin '" +
      record_id +
      "' in workspace '" +
      workspace +
      "' (content_digest=" +
      content_digest +
      ")",
    ) {
    Ok(a) => a
    Err(e) => return cli_err(e, json)
  }
  let (ws_entry, registry) = match register_cli_workspace(workspace) {
    Ok(v) => v
    Err(e) => return cli_err(e, json)
  }
  let owner_signing_key = match load_owner_signing_key_existing() {
    Ok(k) => k
    Err(e) => return cli_err(e, json)
  }
  let auth_db = match
    registry.open_authority_db(
      workspace,
      ws_entry.trusted_scope,
      owner_verifier_key=owner_signing_key,
    ) {
    Ok(d) => d
    Err(e) => return cli_err(e, json)
  }
  defer auth_db.close()

  let cur_snap = match
    registry.authorized_read_snapshot(auth_db, workspace, ws_entry.trusted_scope) {
    Ok(s) => s
    Err(e) => return cli_err(e, json)
  }
  let mut max_rev : Int64 = 0L
  for rec in cur_snap.records {
    if rec.tier == Tier0Authority &&
      rec.record_id == record_id &&
      rec.revision > max_rev {
      max_rev = rec.revision
    }
  }
  let next_rev = max_rev + 1L
  // Dry-run Tier-0 store hydration BEFORE committing to SSD so `context pin` can
  // NEVER persist a record that `context recall` later rejects (`Sol New High 1`).
  let proposed_records : Array[@ramdisk.AuthorityRecord] = []
  for rec in cur_snap.records {
    proposed_records.push(rec)
  }
  proposed_records.push({
    workspace_id: workspace,
    record_id,
    tier: Tier0Authority,
    revision: next_rev,
    superseded_by: None,
    trust_class: OwnerAuthenticated,
    title,
    body,
    content_digest,
    created_ms: @ramdisk.clock_realtime_ms(),
  })
  let proposed_snap : @ramdisk.AuthoritySnapshot = {
    ..cur_snap,
    generation: cur_snap.generation + 1L,
    authority_view_rev: cur_snap.authority_view_rev + 1L,
    records: proposed_records,
  }
  match hydrate_tiered_store_from_authority_and_derived(workspace, proposed_snap, []) {
    Err(e) => return cli_err(e, json)
    Ok(_) => ()
  }
  let op_id = "cli-pin-" + record_id + "-" + auth.nonce
  let owner_auth : @ramdisk.PinOwnerAuth = {
    owner_id: "cli-owner",
    authenticated: true,
    auth_method: "privilege_dispatcher_hmac",
  }
  let rec_input : @ramdisk.AuthorityRecordInput = {
    record_id,
    tier: Tier0Authority,
    revision: next_rev,
    superseded_by: None,
    trust_class: OwnerAuthenticated,
    title,
    body,
  }
  let signed_caller = match
    @ramdisk.sign_owner_caller(
      owner_signing_key,
      owner_auth,
      workspace,
      op_id,
      rec_input,
    ) {
    Ok(c) => c
    Err(e) => return cli_err(e, json)
  }
  let receipt = match
    registry.authorized_commit(
      auth_db,
      workspace,
      ws_entry.trusted_scope,
      op_id,
      cur_snap.generation,
      rec_input,
      caller=signed_caller,
    ) {
    Ok(r) => r
    Err(e) => return cli_err(e, json)
  }
  // Invalidate any previously issued freshness leases for this workspace.
  let new_snap = match
    registry.authorized_read_snapshot(auth_db, workspace, ws_entry.trusted_scope) {
    Ok(s) => s
    Err(e) => return cli_err(e, json)
  }
  let updated_pin_digest = match
    hydrate_tiered_store_from_authority_and_derived(workspace, new_snap, []) {
    Ok(st) => st.tier0.pin_digest()
    Err(e) => return cli_err(e, json)
  }
  match
    advance_cli_broker_authority_rev(
      workspace,
      receipt.result_generation,
      updated_pin_digest,
    ) {
    Err(e) => return cli_err(e, json)
    Ok(_) => ()
  }
  if json {
    cli_ok(
      @ramdisk.json_kv_obj([
        ("ok", "true"),
        ("command", @ramdisk.json_quote("context pin")),
        ("workspace", @ramdisk.json_quote(workspace)),
        ("record_id", @ramdisk.json_quote(record_id)),
        ("revision", next_rev.to_string()),
        ("result_generation", receipt.result_generation.to_string()),
        ("storage_origin", @ramdisk.json_quote("ssd_direct")),
        ("trust_class", @ramdisk.json_quote("owner_authenticated")),
        ("content_digest", @ramdisk.json_quote(content_digest)),
        ("pin_digest", @ramdisk.json_quote(updated_pin_digest)),
        ("ack_nonce", @ramdisk.json_quote(auth.nonce)),
      ]),
    )
  } else {
    cli_ok(
      "Committed Tier 0 authority pin to SSD:\n" +
      "  workspace: " + workspace + "\n" +
      "  record_id: " + record_id + " (rev=" + next_rev.to_string() + ")\n" +
      "  generation: " + receipt.result_generation.to_string() + "\n" +
      "  pin_digest: " + updated_pin_digest,
    )
  }
}

///|
fn cli_query_pragma_text(
  db : @ramdisk.SqlDb,
  sql : String,
) -> Result[String, @ramdisk.DreamscapeError] {
  let st = match db.prepare(sql) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  defer st.finalize()
  if st.step() == @ramdisk.SQLITE_ROW {
    Ok(st.col_text(0))
  } else {
    Err(StorageError("pragma query returned no rows: " + sql))
  }
}

///|
fn cli_remove_sqlite_sidecars(path : String) -> Result[Unit, @ramdisk.DreamscapeError] {
  for suffix in ["-wal", "-shm", "-journal"] {
    match @ramdisk.remove_file(path + suffix) {
      Err(e) =>
        return Err(
          StorageError(
            "failed to remove SQLite sidecar '" + path + suffix + "': " + e.message(),
          ),
        )
      Ok(_) => ()
    }
  }
  Ok(())
}

///|
/// Removes SQLite `-wal`, `-shm`, and `-journal` sidecars strictly on a single
/// pinned `PinnedMountDir` using `O_DIRECTORY | O_NOFOLLOW` `unlinkat` (`Sol H10`, `Fable B2`).
fn cli_remove_sqlite_sidecars_at_dirfd(
  mount_dir : @ramdisk.PinnedMountDir,
  rel_path : String,
) -> Result[Unit, @ramdisk.DreamscapeError] {
  for suffix in ["-wal", "-shm", "-journal"] {
    match mount_dir.unlink(rel_path + suffix, ignore_missing=true) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
  }
  Ok(())
}

///|
fn cli_cleanup_staged_sqlite(staged : String) -> Unit {
  ignore(@ramdisk.remove_file(staged))
  ignore(@ramdisk.remove_file(staged + "-wal"))
  ignore(@ramdisk.remove_file(staged + "-shm"))
  ignore(@ramdisk.remove_file(staged + "-journal"))
}

///|
/// Materializes a verified, standalone, owner-only read-only (`0400`) SQLite projection
/// under a SINGLE pinned `PinnedMountDir` (`Sol H10` / Confined Hydrate):
/// 1. Stages & verifies (`PRAGMA journal_mode=DELETE`, `PRAGMA integrity_check`,
///    and caller `verify_fn`) inside the private local `staging_dir`.
/// 2. Publishes strictly on the held `mount_dir` fd (never reopening the mount path!)
///    via `mount_dir.write_file` -> `mount_dir.chmod_fsync(0400)` -> `mount_dir.rename`
///    -> `mount_dir.unlink` sidecar cleanup -> `mount_dir.stat`.
fn materialize_readonly_sqlite_projection(
  src_db : @ramdisk.SqlDb,
  staging_dir : String,
  mount_dir : @ramdisk.PinnedMountDir,
  dst_rel : String,
  verify_fn : (@ramdisk.SqlDb) -> Result[Unit, @ramdisk.DreamscapeError],
) -> Result[Unit, @ramdisk.DreamscapeError] {
  if !@ramdisk.is_safe_relative_path(dst_rel) {
    return Err(
      WorkspaceScopeError("unsafe confined projection path: " + dst_rel),
    )
  }
  if @ramdisk.is_symlink(staging_dir) || !@ramdisk.is_dir(staging_dir) {
    return Err(
      StorageError("invalid projection staging directory: " + staging_dir),
    )
  }
  match mount_dir.stat(dst_rel) {
    Err(WorkspaceScopeError(msg)) => return Err(WorkspaceScopeError(msg))
    Err(InvalidInput(msg)) => return Err(InvalidInput(msg))
    Ok(st) =>
      if st.kind != 1 || st.dev_id != st.base_dev_id {
        return Err(
          WorkspaceScopeError(
            "refusing symlink or non-regular projection target: " + dst_rel,
          ),
        )
      }
    Err(_) => ()
  }
  let canon_staging = match @ramdisk.canonicalize_path(staging_dir) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  let suffix = match @ramdisk.os_random_hex(12) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let local_staged_name = ".hydrate.stage." + suffix + ".sqlite"
  let local_staged = @ramdisk.path_join(canon_staging, local_staged_name)
  defer cli_cleanup_staged_sqlite(local_staged)
  match src_db.backup_to_file(local_staged) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match @ramdisk.chmod(local_staged, 0o600) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let verify_res : Result[Unit, @ramdisk.DreamscapeError] = match
    @ramdisk.sql_open(local_staged, read_only=false) {
    Err(e) =>
      Err(
        CorruptStorage(
          "failed to open staged projection for verification: " + e.message(),
        ),
      )
    Ok(staged_db) => {
      defer staged_db.close()
      match cli_query_pragma_text(staged_db, "PRAGMA journal_mode = DELETE;") {
        Err(e) =>
          Err(
            CorruptStorage(
              "failed to set journal_mode=DELETE on staged projection: " +
              e.message(),
            ),
          )
        Ok(mode) =>
          if mode != "delete" && mode != "DELETE" {
            Err(
              CorruptStorage(
                "staged projection journal_mode returned '" +
                mode +
                "', expected delete",
              ),
            )
          } else {
            match cli_query_pragma_text(staged_db, "PRAGMA integrity_check;") {
              Err(e) =>
                Err(
                  CorruptStorage(
                    "staged projection integrity_check failed: " + e.message(),
                  ),
                )
              Ok(ic) =>
                if ic != "ok" && ic != "OK" {
                  Err(
                    CorruptStorage(
                      "staged projection failed integrity_check: " + ic,
                    ),
                  )
                } else {
                  verify_fn(staged_db)
                }
            }
          }
      }
    }
  }
  match verify_res {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match cli_remove_sqlite_sidecars(local_staged) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let db_bytes = match
    @ramdisk.read_file_confined(
      canon_staging,
      local_staged_name,
      max_bytes=268_435_456,
    ) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let staged_rel = dst_rel + ".hydrate." + suffix
  match mount_dir.write_file(staged_rel, db_bytes, mode=0o600) {
    Err(e) => {
      ignore(mount_dir.unlink(staged_rel, ignore_missing=true))
      return Err(e)
    }
    Ok(_) => ()
  }
  match mount_dir.chmod_fsync(staged_rel, 0o400) {
    Err(e) => {
      ignore(mount_dir.unlink(staged_rel, ignore_missing=true))
      return Err(e)
    }
    Ok(_) => ()
  }
  match mount_dir.rename(staged_rel, dst_rel) {
    Err(e) => {
      ignore(mount_dir.unlink(staged_rel, ignore_missing=true))
      return Err(e)
    }
    Ok(_) => ()
  }
  match cli_remove_sqlite_sidecars_at_dirfd(mount_dir, dst_rel) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match mount_dir.stat(dst_rel) {
    Err(e) => Err(e)
    Ok(st) =>
      if st.kind != 1 || st.dev_id != st.base_dev_id {
        Err(
          WorkspaceScopeError(
            "hydrated projection escaped mount confinement: " + dst_rel,
          ),
        )
      } else if (st.mode & 0o777) != 0o400 {
        Err(
          StorageError(
            "hydrated projection did not retain owner read-only mode 0400: " +
            dst_rel,
          ),
        )
      } else {
        Ok(())
      }
  }
}

///|
fn handle_context_hydrate(
  workspace : String,
  mount : String,
  json : Bool,
) -> CliOutput {
  v030_with_state_pub_lock(get_state_root(), json, fn() {
    handle_context_hydrate_locked(workspace, mount, json)
  })
}

///|
fn handle_context_hydrate_locked(
  workspace : String,
  mount : String,
  json : Bool,
) -> CliOutput {
  match enforce_cli_post_cutover_legacy_guard("", "", json) {
    Some(denied) => return denied
    None => ()
  }
  let target_mount = if mount.length() > 0 { mount } else { get_scratch_mount() }
  if @ramdisk.is_symlink(target_mount) {
    return cli_err(
      MountInvalid("refusing symlink scratch mount: " + target_mount),
      json,
    )
  }
  let (expected_dev_id, mount_stat) = match verify_registered_tmpfs_mount(target_mount) {
    Err(e) => return cli_err(e, json)
    Ok(v) => v
  }
  // Enforce the <80% tmpfs cutover ceiling before hydrating onto RAM.
  let origin_check = @ramdisk.select_read_origin(
    Some(mount_stat),
    expected_dev_id,
    Some(1L),
    1L,
  )
  if origin_check.origin != RamTmpfsProjection {
    let reason = match origin_check.fallback_reason {
      Some(r) => r.label()
      None => "tmpfs_ineligible"
    }
    if reason == "tmpfs_block_pressure" || reason == "tmpfs_inode_pressure" {
      return cli_err(
        CapacityExceeded(
          "refusing context hydrate on '" +
          target_mount +
          "': tmpfs occupancy exceeds 80 percent cutover (" +
          reason +
          ")",
        ),
        json,
      )
    }
    return cli_err(
      MountInvalid(
        "refusing context hydrate on '" + target_mount + "': " + reason,
      ),
      json,
    )
  }

  let reg_file = match load_workspace_registry_file() {
    Ok(f) => f
    Err(e) => return cli_err(e, json)
  }
  let registry = match build_ramdisk_workspace_registry(reg_file) {
    Ok(r) => r
    Err(e) => return cli_err(e, json)
  }
  let ws_entry = match registry.get(workspace) {
    Some(entry) => {
      if !entry.active {
        return cli_err(
          WorkspaceScopeError("workspace '" + workspace + "' is deactivated"),
          json,
        )
      }
      entry
    }
    None =>
      return cli_err(
        WorkspaceScopeError(
          "unregistered workspace '" +
          workspace +
          "' (run 'context pin' or 'kg ingest' first)",
        ),
        json,
      )
  }

  let ssd_auth_path = workspace_authority_db_path(workspace)
  let ssd_kg_path = workspace_kg_db_path(workspace)
  let has_ssd_auth = !@ramdisk.is_symlink(ssd_auth_path) &&
    @ramdisk.is_file(ssd_auth_path)
  let has_ssd_kg = !@ramdisk.is_symlink(ssd_kg_path) &&
    @ramdisk.is_file(ssd_kg_path)
  if !has_ssd_auth && !has_ssd_kg {
    return cli_err(
      StorageError(
        "no registered SSD authority.sqlite or kg.sqlite found for workspace '" +
        workspace +
        "'",
      ),
      json,
    )
  }

  let expected_mnt_id = match lookup_expected_mount_identity(target_mount) {
    Ok(Some((_, mnt))) => mnt
    Ok(None) => 0L
    Err(e) => return cli_err(e, json)
  }
  let require_tmpfs = cli_mount_stat_override.val is None
  let pin_dev = if require_tmpfs { expected_dev_id } else { 0L }
  let pin_mnt = if require_tmpfs { expected_mnt_id } else { 0L }
  // Open ONE pinned mount dirfd verified against `TMPFS_MAGIC`, `expected_dev_id`,
  // and Linux `statx` `expected_mnt_id`, and reuse it across the ENTIRE `context hydrate`
  // publication without ever reopening `target_mount` (`Sol H10` / Confined Hydrate).
  let mount_dir = match
    @ramdisk.open_mount_dirfd(
      target_mount,
      expected_dev_id=pin_dev,
      expected_mnt_id=pin_mnt,
      require_tmpfs~,
    ) {
    Ok(d) => d
    Err(e) => return cli_err(e, json)
  }
  defer mount_dir.close()

  let ctx_rel = "context"
  let ws_ctx_rel = "context/" + workspace
  // Enforce owner-only `0700` permissions on both `<mount>/context` and `<mount>/context/<ws>`
  // strictly on the single pinned `mount_dir` fd checking both `st_dev` and `mnt_id`.
  match ensure_private_dir_0700_at_dirfd(mount_dir, ctx_rel) {
    Err(e) => return cli_err(e, json)
    Ok(_) => ()
  }
  match ensure_private_dir_0700_at_dirfd(mount_dir, ws_ctx_rel) {
    Err(e) => return cli_err(e, json)
    Ok(_) => ()
  }
  if require_tmpfs {
    match mount_dir.stat(ws_ctx_rel) {
      Ok(cst) if cst.kind == 2 && cst.dev_id == expected_dev_id => ()
      _ =>
        return cli_err(
          MountInvalid(
            "context projection directory '" +
            ws_ctx_rel +
            "' does not reside on registered tmpfs dev_id=" +
            expected_dev_id.to_string(),
          ),
          json,
        )
    }
  }

  let mut out_generation : Int64 = 0L
  let mut out_auth_view_rev : Int64 = 0L
  let mut kg_hydrated = false

  if has_ssd_auth {
    match
      registry.verify_access(
        workspace,
        ws_entry.trusted_scope,
        expected_db_path=ssd_auth_path,
      ) {
      Err(e) => return cli_err(e, json)
      Ok(_) => ()
    }
    let auth_db = match
      registry.open_authority_db(workspace, ws_entry.trusted_scope) {
      Ok(d) => d
      Err(e) => return cli_err(e, json)
    }
    defer auth_db.close()
    let ssd_snap = match
      registry.authorized_read_snapshot(auth_db, workspace, ws_entry.trusted_scope) {
      Ok(s) => s
      Err(e) => return cli_err(e, json)
    }
    let ssd_derived_digest = snapshot_derived_records_digest(ssd_snap.records)
    // Verify staging parent is NOT a symlink and does NOT reside on tmpfs BEFORE
    // copying the unstripped authority DB (`Sol New Blocker 3`) so Tier-0 bodies
    // NEVER touch tmpfs even if DREAMSCAPE_STATE_DIR or fallback points to tmpfs!
    let staging_parent = workspace_state_dir(workspace)
    if @ramdisk.is_symlink(staging_parent) {
      return cli_err(
        StorageError(
          "context hydrate refuses symlink staging directory: " + staging_parent,
        ),
        json,
      )
    }
    match @ramdisk.stat_mount(staging_parent) {
      Err(e) =>
        return cli_err(
          StorageError(
            "context hydrate failed to verify staging filesystem for '" +
            staging_parent +
            "': " +
            e.message(),
          ),
          json,
        )
      Ok(st) =>
        if st.is_tmpfs || st.fs_magic == @ramdisk.TMPFS_MAGIC {
          return cli_err(
            StorageError(
              "context hydrate refuses staging unstripped authority DB on tmpfs: " +
              staging_parent,
            ),
            json,
          )
        }
    }
    // Strip Tier-0 rows & op_receipts + VACUUM on private local SSD (`0700`) BEFORE
    // publishing onto tmpfs so Tier-0 bodies NEVER touch tmpfs even transiently (`Sol New High 2`).
    let strip_suffix = match @ramdisk.os_random_hex(12) {
      Ok(s) => s
      Err(e) => return cli_err(e, json)
    }
    let ssd_stripped_path = @ramdisk.path_join(
      staging_parent,
      ".authority.stripped." + strip_suffix + ".sqlite",
    )
    defer cli_cleanup_staged_sqlite(ssd_stripped_path)
    match auth_db.db.backup_to_file(ssd_stripped_path) {
      Err(e) => return cli_err(e, json)
      Ok(_) => ()
    }
    match @ramdisk.chmod(ssd_stripped_path, 0o600) {
      Err(e) => return cli_err(e, json)
      Ok(_) => ()
    }
    let strip_res : Result[Unit, @ramdisk.DreamscapeError] = match
      @ramdisk.sql_open(ssd_stripped_path, read_only=false) {
      Err(e) => Err(e)
      Ok(sdb) => {
        defer sdb.close()
        match cli_query_pragma_text(sdb, "PRAGMA journal_mode = DELETE;") {
          Err(e) => Err(e)
          Ok(_) =>
            match sdb.exec("DELETE FROM authority_records WHERE tier = 0;") {
              Err(e) => Err(e)
              Ok(_) =>
                match sdb.exec("DELETE FROM op_receipts;") {
                  Err(e) => Err(e)
                  Ok(_) => sdb.exec("VACUUM;")
                }
            }
        }
      }
    }
    match strip_res {
      Err(e) => return cli_err(e, json)
      Ok(_) => ()
    }
    let stripped_ro = match @ramdisk.sql_open(ssd_stripped_path, read_only=true) {
      Ok(d) => d
      Err(e) => return cli_err(e, json)
    }
    defer stripped_ro.close()

    let ram_auth_rel = ws_ctx_rel + "/authority.sqlite"
    match
      materialize_readonly_sqlite_projection(
        stripped_ro,
        staging_parent,
        mount_dir,
        ram_auth_rel,
        fn(staged_db) {
        let st = match
          staged_db.prepare(
            "SELECT generation, authority_view_rev FROM workspace_meta WHERE workspace_id = ?1;",
          ) {
          Err(e) => return Err(e)
          Ok(s) => s
        }
        defer st.finalize()
        match st.bind_text(1, workspace) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        if st.step() != @ramdisk.SQLITE_ROW {
          return Err(
            CorruptStorage("staged authority projection missing workspace_meta"),
          )
        }
        let sgen = st.col_int64(0)
        let srev = st.col_int64(1)
        if sgen != ssd_snap.generation || srev != ssd_snap.authority_view_rev {
          return Err(
            CorruptStorage(
              "staged authority projection generation/rev mismatch",
            ),
          )
        }
        let t0_st = match
          staged_db.prepare(
            "SELECT COUNT(*) FROM authority_records WHERE tier = 0;",
          ) {
          Err(e) => return Err(e)
          Ok(s) => s
        }
        defer t0_st.finalize()
        if t0_st.step() != @ramdisk.SQLITE_ROW || t0_st.col_int64(0) != 0L {
          return Err(
            CorruptStorage(
              "staged tmpfs authority projection unexpectedly contains Tier-0 rows",
            ),
          )
        }
        Ok(())
      }) {
      Err(e) => return cli_err(e, json)
      Ok(_) => ()
    }
    // Verify the finalized 0400 read-only projection opens cleanly via the SAME
    // pinned `mount_dir`, binds its live pinned fd via real `fstat` + `statx`,
    // has zero Tier-0 rows, and matches SSD derived digest (`Sol H10`, `Fable C1`)!
    match
      read_ram_authority_projection_readonly_at_dirfd(
        mount_dir,
        target_mount,
        ram_auth_rel,
        workspace,
        expected_dev_id,
        expected_mnt_id~,
      ) {
      Err(e) => return cli_err(e, json)
      Ok((rgen, rrev, rrecs)) => {
        for r in rrecs {
          if r.tier == Tier0Authority {
            return cli_err(
              CorruptStorage(
                "hydrated authority projection unexpectedly exposed Tier-0 row",
              ),
              json,
            )
          }
        }
        let ram_derived_digest = snapshot_derived_records_digest(rrecs)
        if rgen != ssd_snap.generation ||
          rrev != ssd_snap.authority_view_rev ||
          !@ramdisk.constant_time_eq_str(ram_derived_digest, ssd_derived_digest) {
          return cli_err(
            CorruptStorage(
              "hydrated authority projection failed post-publish derived digest check",
            ),
            json,
          )
        }
      }
    }
    out_generation = ssd_snap.generation
    out_auth_view_rev = ssd_snap.authority_view_rev
  }

  if has_ssd_kg {
    let ssd_kg = match @ramdisk.sql_open(ssd_kg_path, read_only=true) {
      Ok(d) => d
      Err(e) => return cli_err(e, json)
    }
    defer ssd_kg.close()
    match @ramdisk.kg_verify_schema(ssd_kg) {
      Err(e) => return cli_err(e, json)
      Ok(_) => ()
    }
    let mut ssd_kg_meta = match @ramdisk.kg_read_meta(ssd_kg, workspace) {
      Ok(m) => m
      Err(e) => return cli_err(e, json)
    }
    let ssd_kg_live_digest = match @ramdisk.compute_graph_digest(ssd_kg, workspace) {
      Ok(d) => d
      Err(e) => return cli_err(e, json)
    }
    // Legacy V1 -> V2 KG digest upgrade (`Sol Confirm3 Medium 1`):
    // If SSD `kg_meta.graph_digest` stores a valid legacy V1 digest, verify it
    // against SSD rows, upgrade SSD `kg_meta` to V2 cleanly in a transaction if
    // writable, and ALWAYS stamp the canonical V2 digest into the staged RAM projection.
    match ssd_kg_meta {
      Some(sm) =>
        if !@ramdisk.constant_time_eq_str(sm.graph_digest, ssd_kg_live_digest) {
          let ssd_v1 = match
            @ramdisk.compute_graph_digest_v1_legacy(ssd_kg, workspace) {
            Ok(d) => d
            Err(e) => return cli_err(e, json)
          }
          if !@ramdisk.constant_time_eq_str(sm.graph_digest, ssd_v1) {
            return cli_err(
              CorruptStorage(
                "SSD KG graph_digest matches neither V2 nor legacy V1 digest",
              ),
              json,
            )
          }
          match @ramdisk.sql_open(ssd_kg_path, read_only=false) {
            Ok(ssd_rw) => {
              defer ssd_rw.close()
              match @ramdisk.kg_upgrade_legacy_v1_digest_in_tx(ssd_rw, workspace) {
                Ok((_, upgraded_v2)) =>
                  ssd_kg_meta = Some({ ..sm, graph_digest: upgraded_v2 })
                Err(_) => ()
              }
            }
            Err(_) => ()
          }
        }
      None => ()
    }
    let kg_staging_parent = workspace_state_dir(workspace)
    if @ramdisk.is_symlink(kg_staging_parent) {
      return cli_err(
        StorageError(
          "context hydrate refuses symlink KG staging directory: " +
          kg_staging_parent,
        ),
        json,
      )
    }
    let ram_kg_rel = ws_ctx_rel + "/kg.sqlite"
    match
      materialize_readonly_sqlite_projection(
        ssd_kg,
        kg_staging_parent,
        mount_dir,
        ram_kg_rel,
        fn(staged_db) {
        match @ramdisk.kg_verify_schema(staged_db) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        let staged_meta = match @ramdisk.kg_read_meta(staged_db, workspace) {
          Err(e) => return Err(e)
          Ok(m) => m
        }
        match (ssd_kg_meta, staged_meta) {
          (Some(sm), Some(rm)) => {
            // Upgrade valid legacy V1 digest inside the staged RAM projection to V2
            // before sealing read-only (`Sol Confirm3 Medium 1`).
            let (_, upgraded_digest) = match
              @ramdisk.kg_upgrade_legacy_v1_digest_in_tx(staged_db, workspace) {
              Ok(pair) => pair
              Err(e) => return Err(e)
            }
            let rm_after = match @ramdisk.kg_read_meta(staged_db, workspace) {
              Ok(Some(m)) => m
              Ok(None) =>
                return Err(
                  CorruptStorage("staged KG projection missing kg_meta after upgrade"),
                )
              Err(e) => return Err(e)
            }
            if rm.generation != sm.generation ||
              rm.ontology_version != sm.ontology_version ||
              !@ramdisk.constant_time_eq_str(rm_after.graph_digest, ssd_kg_live_digest) ||
              !@ramdisk.constant_time_eq_str(upgraded_digest, ssd_kg_live_digest) {
              Err(CorruptStorage("staged KG projection digest/generation mismatch"))
            } else {
              Ok(())
            }
          }
          (None, None) => Ok(())
          _ => Err(CorruptStorage("staged KG projection metadata mismatch"))
        }
      }) {
      Err(e) => return cli_err(e, json)
      Ok(_) => ()
    }
    kg_hydrated = true
    if !has_ssd_auth {
      out_generation = match ssd_kg_meta {
        Some(m) => m.generation
        None => 0L
      }
    }
  }

  if json {
    cli_ok(
      @ramdisk.json_kv_obj([
        ("ok", "true"),
        ("command", @ramdisk.json_quote("context hydrate")),
        ("workspace", @ramdisk.json_quote(workspace)),
        ("mount", @ramdisk.json_quote(target_mount)),
        ("storage_origin", @ramdisk.json_quote("ram_tmpfs_projection")),
        ("generation", out_generation.to_string()),
        ("authority_view_rev", out_auth_view_rev.to_string()),
        ("kg_hydrated", if kg_hydrated { "true" } else { "false" }),
      ]),
    )
  } else {
    cli_ok(
      "Hydrated read-only tmpfs context projection:\n" +
      "  workspace: " + workspace + "\n" +
      "  mount: " + target_mount + "\n" +
      "  storage_origin: ram_tmpfs_projection\n" +
      "  generation: " + out_generation.to_string() + "\n" +
      "  authority_view_rev: " + out_auth_view_rev.to_string() + "\n" +
      "  kg_hydrated: " + (if kg_hydrated { "true" } else { "false" }),
    )
  }
}

///|
fn build_cli_recall_budget(budget : Int) -> Result[@ramdisk.RecallBudget, @ramdisk.DreamscapeError] {
  if budget == @ramdisk.DEFAULT_PACKET_TOKEN_LIMIT {
    return Ok(@ramdisk.RecallBudget::default())
  }
  let framing = if budget >= @ramdisk.CONSERVATIVE_FRAMING_TOKEN_LIMIT {
    @ramdisk.CONSERVATIVE_FRAMING_TOKEN_LIMIT
  } else {
    budget
  }
  let tier0 = if budget >= @ramdisk.DEFAULT_TIER0_TOKEN_LIMIT {
    @ramdisk.DEFAULT_TIER0_TOKEN_LIMIT
  } else {
    budget
  }
  let tier1 = if budget >= @ramdisk.DEFAULT_TIER1_TOKEN_LIMIT {
    @ramdisk.DEFAULT_TIER1_TOKEN_LIMIT
  } else {
    budget
  }
  let tier2 = if budget >= @ramdisk.DEFAULT_TIER2_TOKEN_LIMIT {
    @ramdisk.DEFAULT_TIER2_TOKEN_LIMIT
  } else {
    budget
  }
  let tier3 = if budget >= @ramdisk.DEFAULT_TIER3_TOKEN_LIMIT {
    @ramdisk.DEFAULT_TIER3_TOKEN_LIMIT
  } else {
    budget
  }
  @ramdisk.RecallBudget::custom(
    128_000,
    8_192,
    4_096,
    budget,
    framing,
    tier0,
    tier1,
    tier2,
    tier3,
  )
}

///|
/// Hydrates Tier 0, Tier 1, and Tier 2 strictly from the verified local-SSD
/// authoritative snapshot (`ssd_snap`), enforcing `OwnerAuthenticated` trust
/// class on every Tier 0 pin and surfacing all Tier 1/2/3 hydration errors.
/// Derived Tier 3 records may come from a verified read-only tmpfs projection
/// or directly from `ssd_snap`, and can NEVER populate Tier 0.
fn hydrate_tiered_store_from_authority_and_derived(
  workspace : String,
  ssd_snap : @ramdisk.AuthoritySnapshot,
  derived_tier3_records : Array[@ramdisk.AuthorityRecord],
) -> Result[@ramdisk.TieredContextStore, @ramdisk.DreamscapeError] {
  let store = match @ramdisk.TieredContextStore::new(workspace) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let latest_tier0 : Map[String, @ramdisk.AuthorityRecord] = Map([])
  let latest_tier1 : Map[String, @ramdisk.AuthorityRecord] = Map([])
  let latest_tier2 : Map[String, @ramdisk.AuthorityRecord] = Map([])
  for rec in ssd_snap.records {
    if rec.superseded_by is Some(_) {
      continue
    }
    match rec.tier {
      Tier0Authority => {
        if rec.trust_class != OwnerAuthenticated {
          return Err(
            AuthorizationDenied(
              "SSD Tier 0 record '" +
              rec.record_id +
              "' lacks OwnerAuthenticated trust_class (" +
              rec.trust_class.label() +
              ")",
            ),
          )
        }
        match latest_tier0.get(rec.record_id) {
          Some(prev) =>
            if rec.revision >= prev.revision {
              latest_tier0[rec.record_id] = rec
            }
          None => latest_tier0[rec.record_id] = rec
        }
      }
      Tier1Workflow =>
        match latest_tier1.get(rec.record_id) {
          Some(prev) =>
            if rec.revision >= prev.revision {
              latest_tier1[rec.record_id] = rec
            }
          None => latest_tier1[rec.record_id] = rec
        }
      Tier2Compaction =>
        match latest_tier2.get(rec.record_id) {
          Some(prev) =>
            if rec.revision >= prev.revision {
              latest_tier2[rec.record_id] = rec
            }
          None => latest_tier2[rec.record_id] = rec
        }
      Tier3Evidence => ()
    }
  }
  // Hydrate Tier 0 strictly from verified SSD read rows in memory — NEVER
  // synthesize a fake `PinOwnerAuth` or call mutable authority APIs (`Sol H3`).
  let tier0_keys : Array[String] = []
  for k, _ in latest_tier0 {
    tier0_keys.push(k)
  }
  tier0_keys.sort_by((a, b) => a.compare(b))
  for k in tier0_keys {
    let rec = latest_tier0[k]
    match
      store.tier0.hydrate_readonly_verified_pin(
        rec,
        kind=OwnerRuling,
        authority_generation=ssd_snap.generation,
      ) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
  }
  // Hydrate Tier 1 strictly from SSD and propagate every error.
  let tier1_keys : Array[String] = []
  for k, _ in latest_tier1 {
    tier1_keys.push(k)
  }
  tier1_keys.sort_by((a, b) => a.compare(b))
  for k in tier1_keys {
    let rec = latest_tier1[k]
    let prov : @ramdisk.TierProvenance = {
      source_role: "ssd_authority",
      source_id: rec.record_id,
      source_revision: rec.revision.to_string(),
      trust_class: rec.trust_class,
      authority_generation: ssd_snap.generation,
    }
    match rec.trust_class {
      VerifiedReceipt =>
        match
          store.tier1.record_verified_receipt(
            rec.record_id,
            rec.title,
            rec.body,
            rec.content_digest,
            ssd_snap.generation,
            prov,
          ) {
          Ok(_) => ()
          Err(e) => return Err(e)
        }
      _ =>
        match
          store.tier1.record_decision(
            rec.record_id,
            rec.title,
            rec.body,
            "authoritative_ssd_record",
            ssd_snap.generation,
            prov,
          ) {
          Ok(_) => ()
          Err(e) => return Err(e)
        }
    }
  }
  // Hydrate Tier 2 strictly from SSD and propagate every error.
  let tier2_keys : Array[String] = []
  for k, _ in latest_tier2 {
    tier2_keys.push(k)
  }
  tier2_keys.sort_by((a, b) => a.compare(b))
  for k in tier2_keys {
    let rec = latest_tier2[k]
    let prov : @ramdisk.TierProvenance = {
      source_role: "ssd_authority",
      source_id: rec.record_id,
      source_revision: rec.revision.to_string(),
      trust_class: rec.trust_class,
      authority_generation: ssd_snap.generation,
    }
    match
      store.tier2.record_pre_compaction(
        rec.record_id,
        ssd_snap.generation,
        workspace,
        [rec.title],
        "rev:" + rec.revision.to_string(),
        rec.body,
        rec.created_ms,
        prov,
      ) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
  }
  // Hydrate derived Tier 3 evidence (strictly Tier3Evidence; never promoted).
  let latest_tier3 : Map[String, @ramdisk.AuthorityRecord] = Map([])
  for rec in derived_tier3_records {
    if rec.superseded_by is Some(_) || rec.tier != Tier3Evidence {
      continue
    }
    match latest_tier3.get(rec.record_id) {
      Some(prev) =>
        if rec.revision >= prev.revision {
          latest_tier3[rec.record_id] = rec
        }
      None => latest_tier3[rec.record_id] = rec
    }
  }
  let tier3_keys : Array[String] = []
  for k, _ in latest_tier3 {
    tier3_keys.push(k)
  }
  tier3_keys.sort_by((a, b) => a.compare(b))
  for k in tier3_keys {
    let rec = latest_tier3[k]
    let prov : @ramdisk.TierProvenance = {
      source_role: "derived_tier3_projection",
      source_id: rec.record_id,
      source_revision: rec.revision.to_string(),
      trust_class: UntrustedEvidence,
      authority_generation: ssd_snap.generation,
    }
    match
      store.tier3.add_chunk(
        workspace,
        rec.record_id,
        Document,
        rec.title,
        rec.revision.to_string(),
        rec.body,
        prov,
      ) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
  }
  store.tier0.authority_generation = ssd_snap.generation
  Ok(store)
}

///|
fn handle_context_recall(
  workspace : String,
  budget : Int,
  query : String,
  issue_lease : Bool,
  session_id : String,
  client_profile : String,
  json : Bool,
) -> CliOutput {
  if issue_lease {
    return v030_with_state_pub_lock(get_state_root(), json, fn() {
      handle_context_recall_locked(
        workspace, budget, query, issue_lease, session_id, client_profile, json,
      )
    })
  }
  handle_context_recall_locked(
    workspace, budget, query, issue_lease, session_id, client_profile, json,
  )
}

///|
fn handle_context_recall_locked(
  workspace : String,
  budget : Int,
  query : String,
  issue_lease : Bool,
  session_id : String,
  client_profile : String,
  json : Bool,
) -> CliOutput {
  if issue_lease {
    match
      enforce_cli_post_cutover_legacy_guard(
        "",
        "",
        json,
        block_uncredentialed=false,
        is_lease_op=true,
      ) {
      Some(denied) => return denied
      None => ()
    }
  }
  let (admitted, _) = @proofs.admit_packet_item(
    0,
    @ramdisk.DEFAULT_PACKET_TOKEN_LIMIT,
    budget,
  )
  if !admitted {
    return cli_err(
      CapacityExceeded(
        "context recall --budget " +
        budget.to_string() +
        " exceeds packet token ceiling (" +
        @ramdisk.DEFAULT_PACKET_TOKEN_LIMIT.to_string() +
        ")",
      ),
      json,
    )
  }

  let (trusted_scope, _ssd_db_path, is_registered_for_proj, registry) = match
    resolve_cli_workspace_for_read(workspace) {
    Ok(v) => v
    Err(e) => return cli_err(e, json)
  }
  let auth_db = match registry.open_authority_db(workspace, trusted_scope) {
    Ok(d) => d
    Err(e) => return cli_err(e, json)
  }
  defer auth_db.close()

  let ssd_snap = match
    registry.authorized_read_snapshot(auth_db, workspace, trusted_scope) {
    Ok(s) => s
    Err(e) => return cli_err(e, json)
  }
  let ssd_full_digest = snapshot_records_digest(ssd_snap.records)
  let ssd_derived_digest = snapshot_derived_records_digest(ssd_snap.records)

  // Phase 1 (`Sol H1`, `Sol H2`, `Sol New Blocker 1`): when issuing a freshness
  // lease, atomically bind `(session_id, workspace_id, launch_id)` and persist a
  // real pre-render `delivery_id` BEFORE hydrating or rendering the packet.
  let mut pending_delivery_to_abort = ""
  defer {
    if pending_delivery_to_abort.length() > 0 {
      abort_cli_pending_delivery(pending_delivery_to_abort)
    }
  }
  let begin_snap_opt : CliRecallBeginSnapshot? = if issue_lease {
    match
      begin_cli_recall_session(
        workspace,
        trusted_scope,
        session_id,
        ssd_snap.generation,
        ssd_snap.authority_view_rev,
        ssd_full_digest,
        client_profile,
      ) {
      Ok(snap) => {
        pending_delivery_to_abort = snap.pre_delivery_id
        Some(snap)
      }
      Err(e) => return cli_err(e, json)
    }
  } else {
    None
  }

  // Evaluate live 80% block/inode cutover and persisted mount_registry.json (dev_id, mnt_id)
  // BEFORE opening any tmpfs file (and ALWAYS bind parent/file to expected_dev_id & expected_mnt_id).
  let ram_mount = get_scratch_mount()
  let mount_stat_opt = live_mount_stat(ram_mount)
  let (expected_dev_id, expected_mnt_id) = match
    lookup_expected_mount_identity(ram_mount) {
    Ok(Some(pair)) => pair
    Ok(None) => (0L, 0L)
    Err(e) => return cli_err(e, json)
  }
  let pre_decision = @ramdisk.select_read_origin(
    mount_stat_opt,
    expected_dev_id,
    Some(ssd_snap.generation),
    ssd_snap.generation,
  )
  let ram_db_path = @ramdisk.path_join(
    ram_mount,
    "context/" + workspace + "/authority.sqlite",
  )
  let mut ram_gen_opt : Int64? = None
  let mut ram_auth_rev_opt : Int64? = None
  let mut ram_records_opt : Array[@ramdisk.AuthorityRecord]? = None
  if is_registered_for_proj &&
    pre_decision.origin == RamTmpfsProjection &&
    verify_tmpfs_projection_file_on_mount(
      ram_mount,
      workspace,
      ram_db_path,
      expected_dev_id,
    ) {
    match
      read_ram_authority_projection_readonly(
        ram_mount,
        ram_db_path,
        workspace,
        expected_dev_id,
        expected_mnt_id~,
      ) {
      Ok((rgen, rrev, rrecs)) =>
        if verify_tmpfs_projection_file_on_mount(
            ram_mount,
            workspace,
            ram_db_path,
            expected_dev_id,
          ) {
          ram_gen_opt = Some(rgen)
          ram_auth_rev_opt = Some(rrev)
          ram_records_opt = Some(rrecs)
        }
      Err(_) => ()
    }
  }
  let origin_decision = @ramdisk.select_read_origin(
    mount_stat_opt,
    expected_dev_id,
    ram_gen_opt,
    ssd_snap.generation,
  )
  let mut derived_origin = origin_decision.origin
  let mut fallback_label : String? = match origin_decision.fallback_reason {
    Some(r) => Some(r.label())
    None => None
  }
  let mut derived_tier3_records : Array[@ramdisk.AuthorityRecord] = ssd_snap.records
  if !is_registered_for_proj && derived_origin == RamTmpfsProjection {
    derived_origin = SsdAuthoritativeFallback
    fallback_label = Some("workspace_not_registered_for_projection")
  } else if derived_origin == RamTmpfsProjection {
    match (ram_auth_rev_opt, ram_records_opt) {
      (Some(rrev), Some(rrecs)) => {
        let mut ram_has_tier0 = false
        for r in rrecs {
          if r.tier == Tier0Authority {
            ram_has_tier0 = true
            break
          }
        }
        let ram_derived_digest = snapshot_derived_records_digest(rrecs)
        if !ram_has_tier0 &&
          rrev == ssd_snap.authority_view_rev &&
          @ramdisk.constant_time_eq_str(ram_derived_digest, ssd_derived_digest) {
          // Verified Tier-0-free tmpfs projection matching SSD Tier 1/2/3 digest:
          // derived Tier 3 may be served from tmpfs while Tier 0/1/2 ALWAYS come from SSD!
          derived_tier3_records = rrecs
        } else {
          derived_origin = SsdAuthoritativeFallback
          fallback_label = Some("ram_projection_digest_mismatch")
        }
      }
      _ => {
        derived_origin = SsdAuthoritativeFallback
        fallback_label = Some("ram_projection_unreadable")
      }
    }
  }

  let store = match
    hydrate_tiered_store_from_authority_and_derived(
      workspace,
      ssd_snap,
      derived_tier3_records,
    ) {
    Ok(s) => s
    Err(e) => return cli_err(e, json)
  }
  let recall_budget = match build_cli_recall_budget(budget) {
    Ok(b) => b
    Err(e) => return cli_err(e, json)
  }
  let reason = if query.length() > 0 { "cli_query:" + query } else { "cli_recall" }
  let recall_req = @ramdisk.RecallRequest::new(
    if session_id.length() > 0 { session_id } else { "cli-" + workspace },
    reason,
    0L,
    @ramdisk.clock_realtime_ms(),
    storage_origin=derived_origin,
  )
  let pkt = match
    @ramdisk.build_recall_packet(
      store,
      recall_budget,
      ConservativeUpperBound,
      recall_req,
    ) {
    Ok(p) => p
    Err(e) => return cli_err(e, json)
  }

  match cli_mid_recall_hook.val {
    Some(hook) => hook()
    None => ()
  }

  let lease_opt : CliLeaseWire? = match begin_snap_opt {
    Some(begin_snap) => {
      pending_delivery_to_abort = ""
      match
        complete_cli_recall_and_issue_lease(
          begin_snap,
          workspace,
          trusted_scope,
          session_id,
          ssd_snap.generation,
          ssd_snap.authority_view_rev,
          pkt.pin_digest,
          pkt.packet_digest,
        ) {
        Ok(l) => Some(l)
        Err(e) => return cli_err(e, json)
      }
    }
    None => None
  }

  if json {
    let accounting_obj = @ramdisk.json_kv_obj([
      ("packet_budget_limit", pkt.accounting.packet_budget_limit.to_string()),
      ("framing_tokens", pkt.accounting.framing_tokens.to_string()),
      ("tier0_tokens", pkt.accounting.tier0_tokens.to_string()),
      ("tier1_tokens", pkt.accounting.tier1_tokens.to_string()),
      ("tier2_tokens", pkt.accounting.tier2_tokens.to_string()),
      ("tier3_tokens", pkt.accounting.tier3_tokens.to_string()),
      ("total_packet_tokens", pkt.accounting.total_packet_tokens.to_string()),
      ("remaining_packet_tokens", pkt.accounting.remaining_packet_tokens.to_string()),
    ])
    let fields : Array[(String, String)] = [
      ("ok", "true"),
      ("command", @ramdisk.json_quote("context recall")),
      ("workspace", @ramdisk.json_quote(pkt.workspace_id)),
      ("authority_generation", pkt.authority_generation.to_string()),
      ("tier0_origin", @ramdisk.json_quote("ssd_direct")),
      ("storage_origin", @ramdisk.json_quote(pkt.storage_origin.label())),
      ("suspend_volatile_growth", bool_json(origin_decision.suspend_volatile_growth)),
      ("fallback_reason", opt_str_json(fallback_label)),
      ("pin_digest", @ramdisk.json_quote(pkt.pin_digest)),
      ("prefix_digest", @ramdisk.json_quote(pkt.prefix_digest)),
      ("packet_digest", @ramdisk.json_quote(pkt.packet_digest)),
      ("counting_mode", @ramdisk.json_quote(pkt.counting_mode.label())),
      ("accounting", accounting_obj),
      ("included_tier0_ids", @ramdisk.json_str_array(pkt.included_tier0_ids)),
      ("included_tier1_ids", @ramdisk.json_str_array(pkt.included_tier1_ids)),
      ("included_tier2_op_ids", @ramdisk.json_str_array(pkt.included_tier2_op_ids)),
      ("included_tier3_ids", @ramdisk.json_str_array(pkt.included_tier3_ids)),
      ("rendered_packet", @ramdisk.json_quote(pkt.rendered_packet)),
    ]
    match lease_opt {
      Some(l) => fields.push(("lease", @json.to_json(l).stringify()))
      None => ()
    }
    cli_ok(@ramdisk.json_kv_obj(fields))
  } else {
    let sb = StringBuilder()
    sb.write_string("Dreamscape Context Recall\n")
    sb.write_string("  workspace: " + pkt.workspace_id + "\n")
    sb.write_string("  authority_generation: " + pkt.authority_generation.to_string() + "\n")
    sb.write_string("  tier0_origin: ssd_direct\n")
    sb.write_string("  storage_origin: " + pkt.storage_origin.label() + "\n")
    match fallback_label {
      Some(fl) => sb.write_string("  fallback_reason: " + fl + "\n")
      None => ()
    }
    sb.write_string(
      "  tokens: " +
      pkt.accounting.total_packet_tokens.to_string() +
      "/" +
      pkt.accounting.packet_budget_limit.to_string() +
      "\n",
    )
    sb.write_string("  packet_digest: " + pkt.packet_digest + "\n")
    match lease_opt {
      Some(l) =>
        sb.write_string(
          "  lease_session: " +
          l.session_id +
          " (broker=" +
          l.broker_instance_id +
          ", authority_rev=" +
          l.authority_view_rev.to_string() +
          ")\n",
        )
      None => ()
    }
    sb.write_string("\n")
    sb.write_string(pkt.rendered_packet)
    cli_ok(sb.to_string())
  }
}

///|
/// Verifies an on-disk checkpoint file for `context fence` (`Sol H1`):
/// rejects symlinks, reads the regular file via `read_file_confined` (`O_NOFOLLOW`),
/// verifies its actual SHA-256 equals `expected_digest` (constant-time), and calls
/// `fsync_path` before constructing a `DurableCheckpointReceipt` with `fsynced=true`.
fn verify_cli_checkpoint_file(
  checkpoint_path : String,
  expected_digest : String,
) -> Result[(String, String), @ramdisk.DreamscapeError] {
  if @ramdisk.is_symlink(checkpoint_path) {
    return Err(
      InvalidInput("refusing symlink checkpoint file: " + checkpoint_path),
    )
  }
  if !@ramdisk.is_file(checkpoint_path) {
    return Err(
      StorageError("checkpoint file does not exist: " + checkpoint_path),
    )
  }
  let canon = match canonicalize_existing_path(checkpoint_path) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  let bytes = match @ramdisk.read_and_fsync_checkpoint(canon, max_bytes=4_194_304) {
    Ok(b) => b
    Err("checkpoint_receipt_symlink_rejected") =>
      return Err(InvalidInput("refusing symlink checkpoint file: " + canon))
    Err("checkpoint_receipt_not_regular_file") =>
      return Err(InvalidInput("checkpoint path is not a regular file: " + canon))
    Err("checkpoint_receipt_volatile_fs_rejected") =>
      return Err(
        StorageError(
          "refusing volatile tmpfs/ramfs checkpoint file: " + canon,
        ),
      )
    Err(code) =>
      return Err(
        StorageError("checkpoint verification/fsync failed (" + code + "): " + canon),
      )
  }
  let actual_digest = @ramdisk.bytes_to_hex(@ramdisk.sha256_bytes(bytes))
  if !@ramdisk.constant_time_eq_str(actual_digest, expected_digest) {
    return Err(
      CorruptStorage(
        "checkpoint file SHA-256 digest mismatch for " + canon,
      ),
    )
  }
  Ok((canon, actual_digest))
}

///|
/// Production CLI entrypoint `dreamscape context fence` (`Sol H1`, `Sol Confirm3 High 1`):
/// routes normalized adapter lifecycle fence events (`pre_compact`, `post_compact`,
/// `disconnect`, `close`) under `with_state_lock`. For `pre_compact`, freshness revocation
/// and `fenced = true` are persisted unconditionally BEFORE checkpoint verification/fsync so
/// checkpoint validation or fsync failure STILL returns an error while guaranteeing the old
/// lease is ALREADY revoked on disk (`obligations.mars:365`).
fn handle_context_fence(
  workspace : String,
  session_id : String,
  event : ContextFenceEvent,
  checkpoint_path : String,
  checkpoint_digest : String,
  json : Bool,
) -> CliOutput {
  v030_with_state_pub_lock(get_state_root(), json, fn() {
    handle_context_fence_locked(
      workspace, session_id, event, checkpoint_path, checkpoint_digest, json,
    )
  })
}

///|
fn handle_context_fence_locked(
  workspace : String,
  session_id : String,
  event : ContextFenceEvent,
  checkpoint_path : String,
  checkpoint_digest : String,
  json : Bool,
) -> CliOutput {
  match enforce_cli_post_cutover_legacy_guard("", "", json) {
    Some(denied) => return denied
    None => ()
  }
  let res : Result[(@ramdisk.LifecycleFenceTransition, Int64), @ramdisk.DreamscapeError] = with_state_lock(fn() {
    let key = match load_cli_broker_key_existing() {
      Ok(k) => k
      Err(e) => return Err(e)
    }
    let state = match load_cli_broker_state() {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    let mut sess_opt : CliBrokerSessionRec? = None
    for s in state.sessions {
      if s.session_id == session_id {
        sess_opt = Some(s)
        break
      }
    }
    let sess = match sess_opt {
      Some(s) => s
      None =>
        return Err(
          WorkspaceScopeError(
            "cannot fence unregistered CLI session: " + session_id,
          ),
        )
    }
    if sess.workspace_id != workspace {
      return Err(
        WorkspaceScopeError(
          "session '" +
          session_id +
          "' belongs to workspace '" +
          sess.workspace_id +
          "', not '" +
          workspace +
          "'",
        ),
      )
    }
    let (live_gen, _live_rev) = match
      read_live_ssd_authority_state_strict(workspace) {
      Ok(pair) => pair
      Err(e) => return Err(e)
    }
    let cfg = @ramdisk.BrokerConfig::default()
    let persisted_caps = cli_adapter_capabilities_to_lib(sess.capabilities)
    let broker_pin_digest = if sess.pin_digest.length() > 0 {
      sess.pin_digest
    } else {
      @ramdisk.sha256_hex("cli-fence|" + workspace + "|" + live_gen.to_string())
    }
    let broker = match
      reconstruct_cli_lib_broker(
        cfg,
        key.broker_instance_id + "|fence|" + session_id,
        workspace,
        live_gen,
        broker_pin_digest,
        session_id,
        sess.launch_id,
        sess.cell_id,
        sess.authenticated_scope,
        persisted_caps,
        sess.compaction_epoch,
        sess.closed,
        sess.disconnected,
      ) {
      Ok(b) => b
      Err(e) => return Err(e)
    }
    let next_fence_epoch = sess.lifecycle_fence_epoch + 1L

    // Step 1 (`Sol Confirm3 High 1` / `obligations.mars:365`):
    // On `pre_compact`, revoke freshness and persist `fenced = true` on disk
    // UNCONDITIONALLY BEFORE verifying/fsyncing the checkpoint so any checkpoint
    // error still leaves the prior lease revoked!
    let mut cur_state = state
    if event is PreCompact && !sess.closed {
      let pre_sessions : Array[CliBrokerSessionRec] = []
      for s in cur_state.sessions {
        if s.session_id == session_id {
          pre_sessions.push({
            ..s,
            lifecycle_fence_epoch: next_fence_epoch,
            fenced: true,
            fence_reason: "PRE_COMPACT_FENCED",
            active_lease_fingerprint: "",
            generation_seq: s.generation_seq + 1L,
          })
        } else {
          pre_sessions.push(s)
        }
      }
      let next_state = { ..cur_state, sessions: pre_sessions }
      match save_cli_broker_state(next_state) {
        Err(e) => return Err(e)
        Ok(_) => cur_state = next_state
      }
    }

    // Step 2: Verify/fsync checkpoint (if supplied) WITHOUT skipping fence persistence on error.
    let (verified_ckpt, ckpt_err) : (
      (String, String)?,
      @ramdisk.DreamscapeError?,
    ) = if checkpoint_path.length() > 0 {
      match verify_cli_checkpoint_file(checkpoint_path, checkpoint_digest) {
        Ok(pair) => (Some(pair), None)
        Err(e) => (None, Some(e))
      }
    } else {
      (None, None)
    }

    let receipt_opt : @ramdisk.DurableCheckpointReceipt? = match verified_ckpt {
      Some((canon_path, actual_digest)) => {
        let target_epoch = match event {
          PreCompact =>
            @proofs.advance_compaction_epoch(
              sess.compaction_epoch,
              cfg.max_compaction_epoch,
            ).0
          PostCompact | Disconnect | Close => sess.compaction_epoch
        }
        Some({
          workspace_id: workspace,
          session_id,
          compaction_epoch: target_epoch,
          authority_generation: live_gen,
          checkpoint_digest: actual_digest,
          durable_path: canon_path,
          fsynced: true,
        })
      }
      None => None
    }
    let (ev_kind, native_name, cycle_opt) : (
      @ramdisk.NormalizedEventKind,
      String,
      String?,
    ) = match event {
      PreCompact =>
        (
          PreCompact,
          "PreCompact",
          Some("cli-fence-cycle-" + next_fence_epoch.to_string()),
        )
      PostCompact => (PostCompact, "PostCompact", None)
      Disconnect => (AdapterDisconnect, "AdapterDisconnect", None)
      Close => (SessionClose, "SessionClose", None)
    }
    let ev_seq = broker_next_event_seq(broker, session_id)
    let ev : @ramdisk.NormalizedLifecycleEvent = {
      adapter_kind: persisted_caps.adapter_kind,
      native_event_name: native_name,
      kind: ev_kind,
      event_id: "cli-fence-" +
      event.label() +
      "-" +
      next_fence_epoch.to_string() +
      "-" +
      @ramdisk.clock_monotonic_ns().to_string(),
      event_seq: ev_seq,
      launch_id: sess.launch_id,
      session_id,
      workspace_id: workspace,
      cell_id: sess.cell_id,
      cycle_id: cycle_opt,
      tool_name: None,
      scope: Some(sess.authenticated_scope),
      detail: "cli_context_fence:" + event.label(),
    }
    let persist_sink = fn(
      tr : @ramdisk.LifecycleFenceTransition,
    ) -> Result[Unit, @ramdisk.DreamscapeError] {
      let next_sessions : Array[CliBrokerSessionRec] = []
      for s in cur_state.sessions {
        if s.session_id == session_id {
          let next_reason = if tr.fence_reason_code.length() > 0 {
            tr.fence_reason_code
          } else {
            event.label()
          }
          let next_fp = if tr.lease_revoked ||
            tr.session_fenced ||
            tr.session_closed ||
            tr.session_disconnected {
            ""
          } else {
            s.active_lease_fingerprint
          }
          next_sessions.push({
            ..s,
            compaction_epoch: tr.next_compaction_epoch,
            lifecycle_fence_epoch: next_fence_epoch,
            fenced: tr.session_fenced,
            fence_reason: next_reason,
            closed: tr.session_closed,
            disconnected: tr.session_disconnected,
            active_lease_fingerprint: next_fp,
            generation_seq: s.generation_seq + 1L,
          })
        } else {
          next_sessions.push(s)
        }
      }
      save_cli_broker_state({ ..cur_state, sessions: next_sessions })
    }
    match
      @ramdisk.apply_normalized_event_tracked(
        broker,
        ev,
        checkpoint_receipt=receipt_opt,
        persist_transition=Some(persist_sink),
      ) {
      Ok(tracked) =>
        match ckpt_err {
          Some(e) => Err(e)
          None => Ok((tracked.transition, next_fence_epoch))
        }
      Err((denial, _)) =>
        match ckpt_err {
          Some(e) => Err(e)
          None => Err(denial.reason.to_error(denial.message))
        }
    }
  })
  match res {
    Err(e) => cli_err(e, json)
    Ok((tr, fence_epoch)) =>
      if json {
        cli_ok(
          @ramdisk.json_kv_obj([
            ("ok", "true"),
            ("command", @ramdisk.json_quote("context fence")),
            ("workspace", @ramdisk.json_quote(workspace)),
            ("session_id", @ramdisk.json_quote(session_id)),
            ("event", @ramdisk.json_quote(event.label())),
            ("prev_compaction_epoch", tr.prev_compaction_epoch.to_string()),
            ("next_compaction_epoch", tr.next_compaction_epoch.to_string()),
            ("lifecycle_fence_epoch", fence_epoch.to_string()),
            ("fenced", bool_json(tr.session_fenced)),
            ("fence_reason", @ramdisk.json_quote(tr.fence_reason_code)),
            ("lease_revoked", bool_json(tr.lease_revoked)),
            ("closed", bool_json(tr.session_closed)),
            ("disconnected", bool_json(tr.session_disconnected)),
            ("checkpoint_acknowledged", bool_json(tr.checkpoint_acknowledged)),
            ("checkpoint_digest", @ramdisk.json_quote(tr.checkpoint_digest)),
          ]),
        )
      } else {
        cli_ok(
          "Applied lifecycle fence '" +
          event.label() +
          "' to session " +
          session_id +
          " (workspace=" +
          workspace +
          ")\n  compaction_epoch: " +
          tr.prev_compaction_epoch.to_string() +
          " -> " +
          tr.next_compaction_epoch.to_string() +
          "\n  lifecycle_fence_epoch: " +
          fence_epoch.to_string() +
          "\n  fenced: " +
          bool_json(tr.session_fenced) +
          "\n  lease_revoked: " +
          bool_json(tr.lease_revoked) +
          "\n  checkpoint_acknowledged: " +
          bool_json(tr.checkpoint_acknowledged),
        )
      }
  }
}

// ============================================================================
// Live Transactional Closed-World KG Ingest (`kg ingest`)
// ============================================================================

///|
fn kg_json_opt_string(
  obj : Map[String, Json],
  key : String,
) -> Result[String?, @ramdisk.DreamscapeError] {
  match obj.get(key) {
    None | Some(Null) => Ok(None)
    Some(String(s)) => Ok(Some(s))
    Some(_) => Err(InvalidInput("kg ingest field '" + key + "' must be a string"))
  }
}

///|
fn kg_json_req_string(
  obj : Map[String, Json],
  key : String,
  alt_key? : String = "",
) -> Result[String, @ramdisk.DreamscapeError] {
  let raw = match obj.get(key) {
    Some(v) => Some(v)
    None => if alt_key.length() > 0 { obj.get(alt_key) } else { None }
  }
  match raw {
    Some(String(s)) if s.length() > 0 => Ok(s)
    _ => Err(InvalidInput("kg ingest requires non-empty string field '" + key + "'"))
  }
}

///|
fn kg_json_opt_int(
  obj : Map[String, Json],
  key : String,
  default_val : Int,
) -> Result[Int, @ramdisk.DreamscapeError] {
  match obj.get(key) {
    None | Some(Null) => Ok(default_val)
    Some(Number(d, ..)) =>
      if d == d.floor() && d >= -2147483648.0 && d <= 2147483647.0 {
        Ok(d.to_int())
      } else {
        Err(InvalidInput("kg ingest field '" + key + "' must be an integer"))
      }
    Some(_) => Err(InvalidInput("kg ingest field '" + key + "' must be an integer"))
  }
}

///|
fn kg_json_opt_int64(
  obj : Map[String, Json],
  key : String,
) -> Result[Int64?, @ramdisk.DreamscapeError] {
  match obj.get(key) {
    None | Some(Null) => Ok(None)
    Some(Number(d, ..)) =>
      if d == d.floor() && d >= -9007199254740991.0 && d <= 9007199254740991.0 {
        Ok(Some(d.to_int64()))
      } else {
        Err(InvalidInput("kg ingest field '" + key + "' must be an integer"))
      }
    Some(_) => Err(InvalidInput("kg ingest field '" + key + "' must be an integer"))
  }
}

///|
fn kg_json_parse_prop_spec(
  item : Json,
  fixed_class_id : String,
) -> Result[@ramdisk.OntPropertyInput, @ramdisk.DreamscapeError] {
  match item {
    Object(m) => {
      let class_id = if fixed_class_id.length() > 0 {
        fixed_class_id
      } else {
        match kg_json_req_string(m, "class_id") {
          Ok(v) => v
          Err(e) => return Err(e)
        }
      }
      let prop_name = match kg_json_req_string(m, "prop_name", alt_key="name") {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let value_type = match kg_json_req_string(m, "value_type", alt_key="type") {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let min_card = match kg_json_opt_int(m, "min_card", 0) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let max_card = match kg_json_opt_int(m, "max_card", -1) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      Ok({ class_id, prop_name, value_type, min_card, max_card })
    }
    _ => Err(InvalidInput("kg ingest property definition must be a JSON object"))
  }
}

///|
fn read_live_kg_generation_opt(
  ssd_kg_path : String,
  workspace : String,
) -> Result[Int64?, @ramdisk.DreamscapeError] {
  if !@ramdisk.is_file(ssd_kg_path) {
    return Ok(None)
  }
  match @ramdisk.sql_open(ssd_kg_path, read_only=true) {
    Err(e) => Err(e)
    Ok(db) => {
      defer db.close()
      match @ramdisk.kg_read_meta(db, workspace) {
        Err(e) => Err(e)
        Ok(Some(m)) => Ok(Some(m.generation))
        Ok(None) => Ok(None)
      }
    }
  }
}

///|
fn handle_kg_ingest(
  workspace : String,
  input : String,
  hydrate : Bool,
  mount : String,
  allow_empty_reset : Bool,
  owner_ack : String,
  json : Bool,
) -> CliOutput {
  v030_with_state_pub_lock(get_state_root(), json, fn() {
    handle_kg_ingest_locked(
      workspace, input, hydrate, mount, allow_empty_reset, owner_ack, json,
    )
  })
}

///|
fn handle_kg_ingest_locked(
  workspace : String,
  input : String,
  hydrate : Bool,
  mount : String,
  allow_empty_reset : Bool,
  owner_ack : String,
  json : Bool,
) -> CliOutput {
  match enforce_cli_post_cutover_legacy_guard(owner_ack, "", json) {
    Some(denied) => return denied
    None => ()
  }
  if @ramdisk.is_symlink(input) || !@ramdisk.is_file(input) {
    return cli_err(
      StorageError("kg ingest input file unavailable: " + input),
      json,
    )
  }
  let fsize = @ramdisk.file_size(input)
  if fsize < 0L {
    return cli_err(StorageError("failed to stat kg ingest input: " + input), json)
  }
  if fsize > MAX_K15_INPUT_BYTES.to_int64() {
    return cli_err(
      CapacityExceeded("kg ingest input exceeds 4 MiB maximum size"),
      json,
    )
  }
  let raw = match @ramdisk.read_file_text(input, max_bytes=MAX_K15_INPUT_BYTES + 1) {
    Ok(text) => text
    Err(e) => return cli_err(e, json)
  }
  if @ramdisk.str_to_utf8(raw).length() > MAX_K15_INPUT_BYTES {
    return cli_err(
      CapacityExceeded("kg ingest input exceeds 4 MiB maximum size"),
      json,
    )
  }
  // Reject duplicate JSON keys fail-closed (`Sol New Med`, `Fable N8`).
  let parsed_val = try @json.parse(raw, reject_duplicate_keys=true) catch {
    _ => return cli_err(InvalidInput("kg ingest input is not valid JSON (or contains duplicate keys)"), json)
  }
  match check_no_secrets_json(parsed_val, "kg_ingest") {
    Err(e) => return cli_err(e, json)
    Ok(_) => ()
  }
  let root = match parsed_val {
    Object(m) => m
    _ =>
      return cli_err(
        InvalidInput("kg ingest JSON root must be an object"),
        json,
      )
  }
  let allowed_root = [
    "classes", "relations", "properties", "disjoint", "nodes", "edges",
    "ontology_version", "ranking_profile", "source_id", "source_rev",
  ]
  for k, _ in root {
    if !allowed_root.contains(k) {
      return cli_err(
        InvalidInput("unsupported top-level field in kg ingest JSON: " + k),
        json,
      )
    }
  }
  let has_classes_key = match root.get("classes") {
    Some(Array(_)) => true
    _ => false
  }
  let has_nodes_key = match root.get("nodes") {
    Some(Array(_)) => true
    _ => false
  }

  let default_source_id = match kg_json_opt_string(root, "source_id") {
    Err(e) => return cli_err(e, json)
    Ok(Some(s)) if s.length() > 0 => s
    _ => "dreamscape://kg-ingest/" + workspace
  }
  let default_source_rev = match kg_json_opt_string(root, "source_rev") {
    Err(e) => return cli_err(e, json)
    Ok(Some(s)) if s.length() > 0 => s
    _ => "ingest-v1"
  }
  let ontology_version = match kg_json_opt_int64(root, "ontology_version") {
    Err(e) => return cli_err(e, json)
    Ok(Some(v)) if v >= 1L => v
    Ok(Some(_)) =>
      return cli_err(
        InvalidInput("kg ingest ontology_version must be >= 1"),
        json,
      )
    Ok(None) => 1L
  }
  let ranking_profile = match kg_json_opt_string(root, "ranking_profile") {
    Err(e) => return cli_err(e, json)
    Ok(Some(s)) if s.length() > 0 => s
    _ => "default"
  }

  let classes : Array[@ramdisk.OntClassInput] = []
  let declared_classes : Map[String, Bool] = Map([])
  let properties : Array[@ramdisk.OntPropertyInput] = []
  let mut explicit_props = false

  match root.get("classes") {
    None | Some(Null) => ()
    Some(Array(items)) =>
      for item in items {
        match item {
          String(cid) => {
            if cid.length() == 0 {
              return cli_err(InvalidInput("kg ingest class_id must be non-empty"), json)
            }
            classes.push({
              class_id: cid,
              parent_class_id: None,
              extra_parents: [],
              rank_cert: None,
            })
            declared_classes.set(cid, true)
          }
          Object(m) => {
            let cid = match kg_json_req_string(m, "class_id", alt_key="id") {
              Ok(v) => v
              Err(e) => return cli_err(e, json)
            }
            let parent_opt = match kg_json_opt_string(m, "parent_class_id") {
              Err(e) => return cli_err(e, json)
              Ok(Some(p)) if p.length() > 0 => Some(p)
              _ =>
                match kg_json_opt_string(m, "parent") {
                  Err(e) => return cli_err(e, json)
                  Ok(Some(p)) if p.length() > 0 => Some(p)
                  _ => None
                }
            }
            let extra_parents : Array[String] = []
            match m.get("extra_parents") {
              None | Some(Null) => ()
              Some(Array(eps)) =>
                for ep in eps {
                  match ep {
                    String(s) if s.length() > 0 => extra_parents.push(s)
                    _ =>
                      return cli_err(
                        InvalidInput("kg ingest extra_parents entries must be non-empty strings"),
                        json,
                      )
                  }
                }
              Some(_) =>
                return cli_err(
                  InvalidInput("kg ingest extra_parents must be an array"),
                  json,
                )
            }
            let rank_cert = match kg_json_opt_int64(m, "rank_cert") {
              Ok(v) => v
              Err(e) => return cli_err(e, json)
            }
            match m.get("properties") {
              None | Some(Null) => ()
              Some(Array(ps)) => {
                explicit_props = true
                for p in ps {
                  match kg_json_parse_prop_spec(p, cid) {
                    Ok(spec) => properties.push(spec)
                    Err(e) => return cli_err(e, json)
                  }
                }
              }
              Some(_) =>
                return cli_err(
                  InvalidInput("kg ingest class properties must be an array"),
                  json,
                )
            }
            classes.push({
              class_id: cid,
              parent_class_id: parent_opt,
              extra_parents,
              rank_cert,
            })
            declared_classes.set(cid, true)
          }
          _ =>
            return cli_err(
              InvalidInput("kg ingest class entry must be a string or object"),
              json,
            )
        }
      }
    Some(_) =>
      return cli_err(InvalidInput("kg ingest 'classes' must be an array"), json)
  }

  let disjoint : Array[@ramdisk.OntDisjointInput] = []
  match root.get("disjoint") {
    None | Some(Null) => ()
    Some(Array(items)) =>
      for item in items {
        match item {
          Object(m) => {
            let a = match kg_json_req_string(m, "class_a") {
              Ok(v) => v
              Err(e) => return cli_err(e, json)
            }
            let b = match kg_json_req_string(m, "class_b") {
              Ok(v) => v
              Err(e) => return cli_err(e, json)
            }
            disjoint.push({ class_a: a, class_b: b })
          }
          Array(pair) if pair.length() == 2 =>
            match (pair[0], pair[1]) {
              (String(a), String(b)) if a.length() > 0 && b.length() > 0 =>
                disjoint.push({ class_a: a, class_b: b })
              _ =>
                return cli_err(
                  InvalidInput("kg ingest disjoint pair must contain two class names"),
                  json,
                )
            }
          _ =>
            return cli_err(
              InvalidInput("kg ingest disjoint entry must be an object or 2-element array"),
              json,
            )
        }
      }
    Some(_) =>
      return cli_err(InvalidInput("kg ingest 'disjoint' must be an array"), json)
  }

  let relations : Array[@ramdisk.OntRelationInput] = []
  match root.get("relations") {
    None | Some(Null) => ()
    Some(Array(items)) =>
      for item in items {
        match item {
          Object(m) => {
            let rel_name = match kg_json_req_string(m, "rel_name", alt_key="rel") {
              Ok(v) => v
              Err(_) =>
                match kg_json_req_string(m, "name") {
                  Ok(v) => v
                  Err(e) => return cli_err(e, json)
                }
            }
            let domain_class = match
              kg_json_req_string(m, "domain_class", alt_key="domain") {
              Ok(v) => v
              Err(e) => return cli_err(e, json)
            }
            let range_class = match
              kg_json_req_string(m, "range_class", alt_key="range") {
              Ok(v) => v
              Err(e) => return cli_err(e, json)
            }
            let min_card = match kg_json_opt_int(m, "min_card", 0) {
              Ok(v) => v
              Err(e) => return cli_err(e, json)
            }
            let max_card = match kg_json_opt_int(m, "max_card", -1) {
              Ok(v) => v
              Err(e) => return cli_err(e, json)
            }
            relations.push({
              rel_name,
              domain_class,
              range_class,
              min_card,
              max_card,
            })
          }
          _ =>
            return cli_err(
              InvalidInput("kg ingest relation entry must be a JSON object"),
              json,
            )
        }
      }
    Some(_) =>
      return cli_err(InvalidInput("kg ingest 'relations' must be an array"), json)
  }

  match root.get("properties") {
    None | Some(Null) => ()
    Some(Array(items)) => {
      explicit_props = true
      for item in items {
        match kg_json_parse_prop_spec(item, "") {
          Ok(spec) => properties.push(spec)
          Err(e) => return cli_err(e, json)
        }
      }
    }
    Some(_) =>
      return cli_err(InvalidInput("kg ingest 'properties' must be an array"), json)
  }

  // Index explicit property types by (class_id + "\u0000" + prop_name) for uri/float hints.
  let declared_prop_types : Map[String, String] = Map([])
  for p in properties {
    declared_prop_types.set(p.class_id + "\u0000" + p.prop_name, p.value_type)
  }
  let inferred_prop_types : Map[String, String] = Map([])

  let nodes : Array[@ramdisk.KgNodeInput] = []
  let entity_types : Array[@ramdisk.OntEntityTypeInput] = []
  let entity_props : Array[@ramdisk.OntEntityPropInput] = []

  match root.get("nodes") {
    None | Some(Null) => ()
    Some(Array(items)) =>
      for item in items {
        match item {
          Object(m) => {
            let node_id = match kg_json_req_string(m, "node_id", alt_key="id") {
              Ok(v) => v
              Err(e) => return cli_err(e, json)
            }
            let label = match kg_json_req_string(m, "label") {
              Ok(v) => v
              Err(e) => return cli_err(e, json)
            }
            let class_id_opt = match kg_json_opt_string(m, "class_id") {
              Err(e) => return cli_err(e, json)
              Ok(Some(c)) if c.length() > 0 => Some(c)
              _ => None
            }
            let node_classes : Array[String] = []
            match class_id_opt {
              Some(c) => node_classes.push(c)
              None => ()
            }
            match m.get("classes") {
              None | Some(Null) => ()
              Some(Array(cs)) =>
                for c in cs {
                  match c {
                    String(s) if s.length() > 0 =>
                      if !node_classes.contains(s) {
                        node_classes.push(s)
                      }
                    _ =>
                      return cli_err(
                        InvalidInput("kg ingest node classes must be non-empty strings"),
                        json,
                      )
                  }
                }
              Some(_) =>
                return cli_err(
                  InvalidInput("kg ingest node 'classes' must be an array"),
                  json,
                )
            }
            for cid in node_classes {
              entity_types.push({ entity_id: node_id, class_id: cid })
            }
            let kind = match kg_json_opt_string(m, "kind") {
              Err(e) => return cli_err(e, json)
              Ok(Some(k)) if k.length() > 0 => k
              _ =>
                match class_id_opt {
                  Some(c) => c
                  None =>
                    if node_classes.length() > 0 {
                      node_classes[0]
                    } else {
                      "entity"
                    }
                }
            }
            let community_id = match kg_json_opt_string(m, "community_id") {
              Ok(v) => v
              Err(e) => return cli_err(e, json)
            }
            let god_rank : Double? = match m.get("god_rank") {
              None | Some(Null) => None
              Some(Number(d, ..)) => Some(d)
              Some(_) =>
                return cli_err(
                  InvalidInput("kg ingest node god_rank must be a number"),
                  json,
                )
            }
            let src_id = match kg_json_opt_string(m, "source_id") {
              Err(e) => return cli_err(e, json)
              Ok(Some(s)) if s.length() > 0 => s
              _ => default_source_id
            }
            let src_rev = match kg_json_opt_string(m, "source_rev") {
              Err(e) => return cli_err(e, json)
              Ok(Some(s)) if s.length() > 0 => s
              _ => default_source_rev
            }
            nodes.push({
              node_id,
              kind,
              label,
              community_id,
              god_rank,
              source_id: src_id,
              source_rev: src_rev,
              trust_class: UntrustedEvidence,
            })
            match m.get("props") {
              None | Some(Null) => ()
              Some(Object(pmap)) => {
                let primary_class = if node_classes.length() > 0 {
                  node_classes[0]
                } else {
                  ""
                }
                for pname, pval in pmap {
                  if pname.length() == 0 {
                    return cli_err(
                      InvalidInput("kg ingest node property name must be non-empty"),
                      json,
                    )
                  }
                  let declared_hint : String? = if primary_class.length() > 0 {
                    declared_prop_types.get(primary_class + "\u0000" + pname)
                  } else {
                    None
                  }
                  let (val_str, val_type) = match pval {
                    String(s) =>
                      match declared_hint {
                        Some("uri") => (s, "uri")
                        _ => (s, "string")
                      }
                    True => ("true", "bool")
                    False => ("false", "bool")
                    Number(d, ..) =>
                      if d == d.floor() &&
                        d >= -9007199254740991.0 &&
                        d <= 9007199254740991.0 &&
                        declared_hint != Some("float") {
                        (d.to_int64().to_string(), "int")
                      } else {
                        (d.to_string(), "float")
                      }
                    Object(tm) => {
                      let v_s = match kg_json_req_string(tm, "value") {
                        Ok(v) => v
                        Err(e) => return cli_err(e, json)
                      }
                      let t_s = match kg_json_req_string(tm, "value_type", alt_key="type") {
                        Ok(v) => v
                        Err(e) => return cli_err(e, json)
                      }
                      (v_s, t_s)
                    }
                    _ =>
                      return cli_err(
                        InvalidInput(
                          "kg ingest property '" +
                          pname +
                          "' on node '" +
                          node_id +
                          "' must be string, number, bool, or typed object",
                        ),
                        json,
                      )
                  }
                  entity_props.push({
                    entity_id: node_id,
                    prop_name: pname,
                    prop_value: val_str,
                    value_type: val_type,
                  })
                  if !explicit_props &&
                    primary_class.length() > 0 &&
                    declared_classes.contains(primary_class) {
                    let key = primary_class + "\u0000" + pname
                    match inferred_prop_types.get(key) {
                      None => {
                        inferred_prop_types.set(key, val_type)
                        properties.push({
                          class_id: primary_class,
                          prop_name: pname,
                          value_type: val_type,
                          min_card: 0,
                          max_card: -1,
                        })
                      }
                      Some(prev_t) =>
                        if prev_t != val_type {
                          return cli_err(
                            OntologyValidationFailed(
                              "conflicting property types for '" +
                              pname +
                              "' on class '" +
                              primary_class +
                              "': " +
                              prev_t +
                              " vs " +
                              val_type,
                            ),
                            json,
                          )
                        }
                    }
                  }
                }
              }
              Some(_) =>
                return cli_err(
                  InvalidInput("kg ingest node 'props' must be a JSON object"),
                  json,
                )
            }
          }
          _ =>
            return cli_err(
              InvalidInput("kg ingest node entry must be a JSON object"),
              json,
            )
        }
      }
    Some(_) =>
      return cli_err(InvalidInput("kg ingest 'nodes' must be an array"), json)
  }

  let edges : Array[@ramdisk.KgEdgeInput] = []
  match root.get("edges") {
    None | Some(Null) => ()
    Some(Array(items)) =>
      for item in items {
        match item {
          Object(m) => {
            let src_id = match kg_json_req_string(m, "src", alt_key="src_id") {
              Ok(v) => v
              Err(e) => return cli_err(e, json)
            }
            let rel = match kg_json_req_string(m, "rel", alt_key="relation") {
              Ok(v) => v
              Err(e) => return cli_err(e, json)
            }
            let dst_id = match kg_json_req_string(m, "dst", alt_key="dst_id") {
              Ok(v) => v
              Err(e) => return cli_err(e, json)
            }
            let src_cite = match kg_json_opt_string(m, "source_id") {
              Err(e) => return cli_err(e, json)
              Ok(Some(s)) if s.length() > 0 => s
              _ => default_source_id
            }
            let rev_cite = match kg_json_opt_string(m, "source_rev") {
              Err(e) => return cli_err(e, json)
              Ok(Some(s)) if s.length() > 0 => s
              _ => default_source_rev
            }
            edges.push({
              src_id,
              rel,
              dst_id,
              source_id: src_cite,
              source_rev: rev_cite,
              trust_class: UntrustedEvidence,
            })
          }
          _ =>
            return cli_err(
              InvalidInput("kg ingest edge entry must be a JSON object"),
              json,
            )
        }
      }
    Some(_) =>
      return cli_err(InvalidInput("kg ingest 'edges' must be an array"), json)
  }

  // Reject empty `{}` / missing required collections unless explicit
  // `--allow-empty-reset --owner-ack TOKEN` is verified (`Sol New Med`, `Fable N8`).
  let is_empty_payload = (!has_classes_key && !has_nodes_key) ||
    (
      classes.length() == 0 &&
      relations.length() == 0 &&
      nodes.length() == 0 &&
      edges.length() == 0
    )
  if is_empty_payload {
    if !allow_empty_reset {
      return cli_err(
        InvalidInput(
          "kg ingest refuses empty document or missing required collections ('classes'/'nodes'); pass --allow-empty-reset --owner-ack TOKEN to intentionally reset workspace '" +
          workspace +
          "'",
        ),
        json,
      )
    }
    let reset_digest = @ramdisk.sha256_hex(raw)
    let reset_binding = "/dreamscape/kg-reset/" + workspace + "/" + reset_digest
    match
      verify_and_consume_cli_owner_ack(
        owner_ack,
        ForceFlush,
        reset_binding,
        0L,
        NoSwap,
        "allow empty KG reset for workspace '" +
        workspace +
        "' (input_digest=" +
        reset_digest +
        ")",
      ) {
      Ok(_) => ()
      Err(e) => return cli_err(e, json)
    }
  }

  let target_mount = if mount.length() > 0 { mount } else { get_scratch_mount() }
  let snapshot : @ramdisk.KgSnapshotImport = {
    workspace_id: workspace,
    schema_version: @ramdisk.KG_SCHEMA_VERSION,
    expected_source_digest: None,
    ontology_version,
    ranking_profile,
    nodes,
    edges,
    classes,
    disjoint,
    relations,
    properties,
    entity_types,
    entity_props,
  }
  let ws_dir = workspace_state_dir(workspace)
  match @ramdisk.mkdir_p(ws_dir, mode=0o700) {
    Err(e) => return cli_err(e, json)
    Ok(_) => ()
  }
  let ssd_kg_path = workspace_kg_db_path(workspace)
  if @ramdisk.is_symlink(ssd_kg_path) {
    return cli_err(
      StorageError("refusing symlink KG database path: " + ssd_kg_path),
      json,
    )
  }

  if hydrate {
    // Two-phase atomic KG ingest + tmpfs hydration (`SOL-V030-01`, `DMT-027`):
    // Stage & verify BOTH the new authoritative SSD SQLite graph AND the read-only
    // tmpfs RAM projection BEFORE atomically advancing live SSD `kg.sqlite` or
    // publishing `<mount>/context/<ws>/kg.sqlite`. Any hydration/projection error
    // leaves the prior SSD generation completely untouched.
    if @ramdisk.is_symlink(target_mount) {
      return cli_err(
        MountInvalid("refusing symlink scratch mount: " + target_mount),
        json,
      )
    }
    let (expected_dev_id, mount_stat) = match
      verify_registered_tmpfs_mount(target_mount) {
      Err(e) => return cli_err(e, json)
      Ok(v) => v
    }
    let origin_check = @ramdisk.select_read_origin(
      Some(mount_stat),
      expected_dev_id,
      Some(1L),
      1L,
    )
    if origin_check.origin != RamTmpfsProjection {
      let reason = match origin_check.fallback_reason {
        Some(r) => r.label()
        None => "tmpfs_ineligible"
      }
      if reason == "tmpfs_block_pressure" || reason == "tmpfs_inode_pressure" {
        return cli_err(
          CapacityExceeded(
            "refusing kg ingest --hydrate on '" +
            target_mount +
            "': tmpfs occupancy exceeds 80 percent cutover (" +
            reason +
            ")",
          ),
          json,
        )
      }
      return cli_err(
        MountInvalid(
          "refusing kg ingest --hydrate on '" + target_mount + "': " + reason,
        ),
        json,
      )
    }
    let expected_mnt_id = match lookup_expected_mount_identity(target_mount) {
      Ok(Some((_, mnt))) => mnt
      Ok(None) => 0L
      Err(e) => return cli_err(e, json)
    }
    let require_tmpfs = cli_mount_stat_override.val is None
    let pin_dev = if require_tmpfs { expected_dev_id } else { 0L }
    let pin_mnt = if require_tmpfs { expected_mnt_id } else { 0L }
    let mount_dir = match
      @ramdisk.open_mount_dirfd(
        target_mount,
        expected_dev_id=pin_dev,
        expected_mnt_id=pin_mnt,
        require_tmpfs~,
      ) {
      Ok(d) => d
      Err(e) => return cli_err(e, json)
    }
    defer mount_dir.close()

    let ctx_rel = "context"
    let ws_ctx_rel = "context/" + workspace
    match ensure_private_dir_0700_at_dirfd(mount_dir, ctx_rel) {
      Err(e) => return cli_err(e, json)
      Ok(_) => ()
    }
    match ensure_private_dir_0700_at_dirfd(mount_dir, ws_ctx_rel) {
      Err(e) => return cli_err(e, json)
      Ok(_) => ()
    }
    if require_tmpfs {
      match mount_dir.stat(ws_ctx_rel) {
        Ok(cst) if cst.kind == 2 && cst.dev_id == expected_dev_id => ()
        _ =>
          return cli_err(
            MountInvalid(
              "context projection directory '" +
              ws_ctx_rel +
              "' does not reside on registered tmpfs dev_id=" +
              expected_dev_id.to_string(),
            ),
            json,
          )
      }
    }

    let suffix = match @ramdisk.os_random_hex(12) {
      Ok(s) => s
      Err(e) => return cli_err(e, json)
    }
    let staged_ssd_name = ".kg.atomic." + suffix + ".sqlite"
    let staged_ssd_path = @ramdisk.path_join(ws_dir, staged_ssd_name)
    let mut ssd_published = false
    defer {
      if !ssd_published {
        cli_cleanup_staged_sqlite(staged_ssd_path)
      }
    }

    // Capture authoritative live SSD generation UNDER the held state publication lock
    // before backing up into the staged DB (`SOL-V030-01`).
    let base_generation = match read_live_kg_generation_opt(ssd_kg_path, workspace) {
      Ok(g) => g
      Err(e) => return cli_err(e, json)
    }

    // Seed staged SSD DB from existing live SSD `kg.sqlite` (if present) so
    // generation advances monotonically without modifying live `kg.sqlite`.
    if @ramdisk.is_file(ssd_kg_path) {
      let copy_res : Result[Unit, @ramdisk.DreamscapeError] = match
        @ramdisk.sql_open(ssd_kg_path, read_only=true) {
        Err(e) => Err(e)
        Ok(existing_db) => {
          defer existing_db.close()
          existing_db.backup_to_file(staged_ssd_path)
        }
      }
      match copy_res {
        Err(e) => return cli_err(e, json)
        Ok(_) => ()
      }
    }

    let staged_meta_res : Result[@ramdisk.KgMeta, @ramdisk.DreamscapeError] = match
      @ramdisk.sql_open(staged_ssd_path, read_only=false) {
      Err(e) => Err(e)
      Ok(sdb) => {
        defer sdb.close()
        match @ramdisk.kg_init_schema(sdb, mode=SsdAuthoritative) {
          Err(e) => Err(e)
          Ok(_) =>
            match @ramdisk.kg_import_snapshot(sdb, snapshot) {
              Err(e) => Err(e)
              Ok(m) =>
                match cli_query_pragma_text(sdb, "PRAGMA journal_mode = DELETE;") {
                  Err(e) => Err(e)
                  Ok(_) =>
                    match cli_query_pragma_text(sdb, "PRAGMA integrity_check;") {
                      Err(e) => Err(e)
                      Ok(ic) =>
                        if ic != "ok" && ic != "OK" {
                          Err(
                            CorruptStorage(
                              "staged KG database failed integrity_check: " + ic,
                            ),
                          )
                        } else {
                          match @ramdisk.kg_verify_schema(sdb) {
                            Err(e) => Err(e)
                            Ok(_) =>
                              match @ramdisk.compute_graph_digest(sdb, workspace) {
                                Err(e) => Err(e)
                                Ok(dig) =>
                                  if !@ramdisk.constant_time_eq_str(
                                      dig, m.graph_digest,
                                    ) {
                                    Err(
                                      CorruptStorage(
                                        "staged KG graph_digest mismatch before atomic publish",
                                      ),
                                    )
                                  } else {
                                    Ok(m)
                                  }
                              }
                          }
                        }
                    }
                }
            }
        }
      }
    }
    let meta = match staged_meta_res {
      Ok(m) => m
      Err(e) => return cli_err(e, json)
    }
    match cli_remove_sqlite_sidecars(staged_ssd_path) {
      Err(e) => return cli_err(e, json)
      Ok(_) => ()
    }
    match @ramdisk.chmod(staged_ssd_path, 0o600) {
      Err(e) => return cli_err(e, json)
      Ok(_) => ()
    }
    match @ramdisk.fsync_path(staged_ssd_path) {
      Err(e) => return cli_err(e, json)
      Ok(_) => ()
    }

    // Stage & seal the read-only tmpfs projection (`0400`) from the staged SSD DB.
    let db_bytes = match
      @ramdisk.read_file_confined(
        ws_dir,
        staged_ssd_name,
        max_bytes=268_435_456,
      ) {
      Ok(b) => b
      Err(e) => return cli_err(e, json)
    }
    let ram_kg_rel = ws_ctx_rel + "/kg.sqlite"
    let staged_ram_rel = ram_kg_rel + ".hydrate." + suffix
    let mut ram_published = false
    defer {
      if !ram_published {
        ignore(mount_dir.unlink(staged_ram_rel, ignore_missing=true))
      }
    }
    match mount_dir.write_file(staged_ram_rel, db_bytes, mode=0o600) {
      Err(e) => return cli_err(e, json)
      Ok(_) => ()
    }
    match mount_dir.chmod_fsync(staged_ram_rel, 0o400) {
      Err(e) => return cli_err(e, json)
      Ok(_) => ()
    }

    // Whitebox fault-injection seam BEFORE atomic publish (`SOL-V030-01`).
    // Guarantees live SSD `kg.sqlite` generation does NOT advance on projection failure!
    if cli_kg_hydrate_fail_override.val {
      return cli_err(
        StorageError(
          "injected KG hydration projection failure before atomic generation publish",
        ),
        json,
      )
    }

    // Re-check cutover guard AND live SSD base generation immediately BEFORE
    // atomic publication (`SOL-V030-01`, `RB-02`).
    match enforce_cli_post_cutover_legacy_guard(owner_ack, "", json) {
      Some(denied) => return denied
      None => ()
    }
    match read_live_kg_generation_opt(ssd_kg_path, workspace) {
      Err(e) => return cli_err(e, json)
      Ok(live_gen_now) =>
        if live_gen_now != base_generation {
          return cli_err(
            StaleGeneration(
              "live SSD KG generation changed concurrently before atomic publish",
            ),
            json,
          )
        }
    }

    // Phase 2: BOTH staged SSD & staged tmpfs projections are verified; publish atomically!
    match register_cli_workspace(workspace) {
      Err(e) => return cli_err(e, json)
      Ok(_) => ()
    }
    match @ramdisk.rename_confined(ws_dir, staged_ssd_name, "kg.sqlite") {
      Err(e) => return cli_err(e, json)
      Ok(_) => ssd_published = true
    }
    ignore(cli_remove_sqlite_sidecars(ssd_kg_path))
    match @ramdisk.fsync_path(ws_dir) {
      Err(e) => return cli_err(e, json)
      Ok(_) => ()
    }
    match mount_dir.rename(staged_ram_rel, ram_kg_rel) {
      Err(e) => return cli_err(e, json)
      Ok(_) => ram_published = true
    }
    match cli_remove_sqlite_sidecars_at_dirfd(mount_dir, ram_kg_rel) {
      Err(e) => return cli_err(e, json)
      Ok(_) => ()
    }
    match mount_dir.stat(ram_kg_rel) {
      Err(e) => return cli_err(e, json)
      Ok(st) =>
        if st.kind != 1 || st.dev_id != st.base_dev_id || (st.mode & 0o777) != 0o400 {
          return cli_err(
            StorageError(
              "hydrated KG projection failed post-publish confinement/mode verification",
            ),
            json,
          )
        }
    }
    // Verify published RAM projection generation & graph_digest match SSD (`SOL-V030-01`).
    let ram_live_path = @ramdisk.path_join(target_mount, ram_kg_rel)
    let ram_check_res : Result[Unit, @ramdisk.DreamscapeError] = match
      @ramdisk.sql_open(ram_live_path, read_only=true) {
      Err(e) => Err(e)
      Ok(rdb) => {
        defer rdb.close()
        match @ramdisk.kg_read_meta(rdb, workspace) {
          Err(e) => Err(e)
          Ok(Some(rm)) =>
            if rm.generation != meta.generation ||
              !@ramdisk.constant_time_eq_str(rm.graph_digest, meta.graph_digest) {
              Err(
                CorruptStorage(
                  "published RAM KG projection disagrees with published SSD generation/digest",
                ),
              )
            } else {
              Ok(())
            }
          Ok(None) =>
            Err(CorruptStorage("published RAM KG projection missing kg_meta"))
        }
      }
    }
    match ram_check_res {
      Err(e) => return cli_err(e, json)
      Ok(_) => ()
    }

    if json {
      return cli_ok(
        @ramdisk.json_kv_obj([
          ("ok", "true"),
          ("command", @ramdisk.json_quote("kg ingest")),
          ("workspace", @ramdisk.json_quote(workspace)),
          ("classes", classes.length().to_string()),
          ("relations", relations.length().to_string()),
          ("nodes", nodes.length().to_string()),
          ("edges", edges.length().to_string()),
          ("generation", meta.generation.to_string()),
          ("graph_digest", @ramdisk.json_quote(meta.graph_digest)),
          ("kg_hydrated", "true"),
          ("storage_origin", @ramdisk.json_quote("ram_tmpfs_projection")),
          ("mount", @ramdisk.json_quote(target_mount)),
        ]),
      )
    } else {
      return cli_ok(
        "Ingested knowledge graph into SSD and hydrated RAM projection:\n" +
        "  workspace: " + workspace + "\n" +
        "  classes: " + classes.length().to_string() + "\n" +
        "  relations: " + relations.length().to_string() + "\n" +
        "  nodes: " + nodes.length().to_string() + "\n" +
        "  edges: " + edges.length().to_string() + "\n" +
        "  generation: " + meta.generation.to_string() + "\n" +
        "  graph_digest: " + meta.graph_digest + "\n" +
        "  kg_hydrated: true\n" +
        "  storage_origin: ram_tmpfs_projection\n" +
        "  mount: " + target_mount,
      )
    }
  }

  // Non-hydrate SSD-only ingest path (serialized under v030_with_state_pub_lock).
  match enforce_cli_post_cutover_legacy_guard(owner_ack, "", json) {
    Some(denied) => return denied
    None => ()
  }
  match register_cli_workspace(workspace) {
    Err(e) => return cli_err(e, json)
    Ok(_) => ()
  }
  let meta_res : Result[@ramdisk.KgMeta, @ramdisk.DreamscapeError] = match
    @ramdisk.sql_open(ssd_kg_path, read_only=false) {
    Err(e) => Err(e)
    Ok(db) => {
      defer db.close()
      match @ramdisk.kg_init_schema(db, mode=SsdAuthoritative) {
        Err(e) => Err(e)
        Ok(_) =>
          match @ramdisk.kg_import_snapshot(db, snapshot) {
            Err(e) => Err(e)
            Ok(m) => {
              // Flush WAL into kg.sqlite before releasing the unified publication/cutover lock
              // so any subsequent `migrate cutover` copies the exact committed generation!
              ignore(cli_query_pragma_text(db, "PRAGMA wal_checkpoint(TRUNCATE);"))
              Ok(m)
            }
          }
      }
    }
  }
  let meta = match meta_res {
    Ok(m) => m
    Err(e) => return cli_err(e, json)
  }
  ignore(@ramdisk.fsync_path(ssd_kg_path))

  if json {
    cli_ok(
      @ramdisk.json_kv_obj([
        ("ok", "true"),
        ("command", @ramdisk.json_quote("kg ingest")),
        ("workspace", @ramdisk.json_quote(workspace)),
        ("classes", classes.length().to_string()),
        ("relations", relations.length().to_string()),
        ("nodes", nodes.length().to_string()),
        ("edges", edges.length().to_string()),
        ("generation", meta.generation.to_string()),
        ("graph_digest", @ramdisk.json_quote(meta.graph_digest)),
      ]),
    )
  } else {
    cli_ok(
      "Ingested knowledge graph into SSD:\n" +
      "  workspace: " + workspace + "\n" +
      "  classes: " + classes.length().to_string() + "\n" +
      "  relations: " + relations.length().to_string() + "\n" +
      "  nodes: " + nodes.length().to_string() + "\n" +
      "  edges: " + edges.length().to_string() + "\n" +
      "  generation: " + meta.generation.to_string() + "\n" +
      "  graph_digest: " + meta.graph_digest,
    )
  }
}

// ============================================================================
// Live Bounded Knowledge Graph & Ontology Query (`kg query`)
// ============================================================================

///|
fn kg_outcome_label(o : @ramdisk.KgQueryOutcome) -> String {
  match o {
    Completed => "completed"
    CompletedNotFound => "completed_not_found"
    LimitHopsReached => "limit_hops_reached"
    LimitVisitedReached => "limit_visited_reached"
    LimitEdgesReached => "limit_edges_reached"
    LimitResultsReached => "limit_results_reached"
    LimitTimeBudget => "limit_time_budget"
    DegradedLagging(r) => "degraded_lagging:" + r
  }
}

///|
fn format_kg_node_json(n : @ramdisk.KgCitedNode) -> String {
  let rank_json = match n.god_rank {
    Some(r) => r.to_string()
    None => "null"
  }
  @ramdisk.json_kv_obj([
    ("node_id", @ramdisk.json_quote(n.node_id)),
    ("kind", @ramdisk.json_quote(n.kind)),
    ("label", @ramdisk.json_quote(n.label)),
    ("hop", n.hop.to_string()),
    ("community_id", opt_str_json(n.community_id)),
    ("god_rank", rank_json),
    ("source_id", @ramdisk.json_quote(n.source_id)),
    ("source_rev", @ramdisk.json_quote(n.source_rev)),
    ("trust_class", @ramdisk.json_quote(n.trust_class.label())),
    ("classes", @ramdisk.json_str_array(n.classes)),
  ])
}

///|
fn format_kg_edge_json(e : @ramdisk.KgCitedEdge) -> String {
  @ramdisk.json_kv_obj([
    ("src_id", @ramdisk.json_quote(e.src_id)),
    ("rel", @ramdisk.json_quote(e.rel)),
    ("dst_id", @ramdisk.json_quote(e.dst_id)),
    ("source_id", @ramdisk.json_quote(e.source_id)),
    ("source_rev", @ramdisk.json_quote(e.source_rev)),
    ("trust_class", @ramdisk.json_quote(e.trust_class.label())),
  ])
}

///|
fn handle_kg_query(
  workspace : String,
  kind : KgQueryKind,
  node : String,
  dst : String,
  class_name : String,
  relation : String,
  hops : Int,
  limit : Int,
  deadline_ms : Int,
  json : Bool,
) -> CliOutput {
  let (admitted, _, _) = @proofs.admit_graph_expansion(
    0L,
    @ramdisk.DEFAULT_HOT_GRAPH_MAX_HOPS,
    0L,
    @ramdisk.DEFAULT_HOT_GRAPH_MAX_VISITED,
    limit.to_int64(),
  )
  if !admitted || hops.to_int64() > @ramdisk.DEFAULT_HOT_GRAPH_MAX_HOPS {
    return cli_err(
      AdmissionDenied(
        "kg query bounds denied by KernelGraphHopBudgetBound (hops=" +
        hops.to_string() +
        ", limit=" +
        limit.to_string() +
        ")",
      ),
      json,
    )
  }
  let bounded_deadline_ms = if deadline_ms <= 0 {
    DEFAULT_KG_DEADLINE_MS
  } else if deadline_ms > MAX_KG_DEADLINE_MS {
    MAX_KG_DEADLINE_MS
  } else {
    deadline_ms
  }
  let query_start_ms = @ramdisk.clock_monotonic_ms()
  let query_deadline_mono_ms = query_start_ms + bounded_deadline_ms.to_int64()

  let ssd_kg_path = workspace_kg_db_path(workspace)
  if @ramdisk.is_symlink(ssd_kg_path) || !@ramdisk.is_file(ssd_kg_path) {
    return cli_err(
      StorageError(
        "knowledge graph database not found for workspace '" +
        workspace +
        "' at " +
        ssd_kg_path,
      ),
      json,
    )
  }
  // Pin authoritative SSD generation & digest read-only BEFORE checking tmpfs (`Sol High #10`),
  // bounding SQLite busy_timeout AND progress-handler deadline from the caller's KG budget
  // BEFORE `kg_verify_schema`, metadata read, digest verification, and snapshot (`Sol M7`).
  let ssd_db = match
    @ramdisk.sql_open_with_timeout(ssd_kg_path, bounded_deadline_ms, read_only=true) {
    Ok(d) => d
    Err(e) => return cli_err(e, json)
  }
  let mut ssd_open = true
  defer {
    if ssd_open {
      ssd_db.close()
    }
  }
  ssd_db.set_deadline_ms(query_deadline_mono_ms)
  match @ramdisk.kg_verify_schema(ssd_db) {
    Err(e) => return cli_err(e, json)
    Ok(_) => ()
  }
  let ssd_meta_opt = match @ramdisk.kg_read_meta(ssd_db, workspace) {
    Ok(m) => m
    Err(e) => return cli_err(e, json)
  }
  let expected_gen = match ssd_meta_opt {
    Some(m) => m.generation
    None => 0L
  }

  let ram_mount = get_scratch_mount()
  let (expected_dev_id, expected_mnt_id) = match
    lookup_expected_mount_identity(ram_mount) {
    Ok(Some(pair)) => pair
    Ok(None) => (0L, 0L)
    Err(e) => return cli_err(e, json)
  }
  let mount_stat_opt = live_mount_stat(ram_mount)
  let ram_pre = @ramdisk.select_read_origin(
    mount_stat_opt,
    expected_dev_id,
    Some(expected_gen),
    expected_gen,
  )
  // Single read snapshot spanning KG verify + query (`Sol H10`, `Fable B1/C1/C2`):
  // 1. Require `ssd_meta_opt == Some(sm)` (NEVER admit the two-missing-metadata case!).
  // 2. Open pinned `mount_dir` (`open_mount_dirfd`) verified against `TMPFS_MAGIC`,
  //    `expected_dev_id`, and Linux `statx` `expected_mnt_id`, then read exact bytes
  //    of `context/<ws>/kg.sqlite` via `openat(O_RDONLY | O_NOFOLLOW)` and attach to
  //    `:memory:` with `sqlite3_deserialize(..., FREEONCLOSE | READONLY)` (ZERO pathname
  //    passed to SQLite, `sql_open_readonly_at_dirfd`).
  // 3. Arm SQLite deadline/busy_timeout BEFORE `kg_verify_and_begin_snapshot`, verify
  //    immutable `ram_db.file_dev_id()` & `ram_db.file_mnt_id()`, and execute query
  //    inside that single verified `BEGIN DEFERRED` read snapshot.
  let ram_kg_rel = "context/" + workspace + "/kg.sqlite"
  let ram_kg_path = @ramdisk.path_join(ram_mount, ram_kg_rel)
  let mut pinned_ram_db : @ramdisk.SqlDb? = None
  match ssd_meta_opt {
    Some(sm) =>
      if ram_pre.origin == RamTmpfsProjection &&
        verify_tmpfs_projection_file_on_mount(
          ram_mount,
          workspace,
          ram_kg_path,
          expected_dev_id,
        ) {
        let ssd_v2_opt : String? = match
          @ramdisk.compute_graph_digest(ssd_db, workspace) {
          Ok(ssd_digest) =>
            if @ramdisk.constant_time_eq_str(ssd_digest, sm.graph_digest) {
              Some(ssd_digest)
            } else {
              // Accept authentic read-only legacy V1 SSD databases whose rows match
              // legacy V1 digest, while still requiring V2 digest on the hydrated RAM projection.
              match @ramdisk.compute_graph_digest_v1_legacy(ssd_db, workspace) {
                Ok(v1_digest) if @ramdisk.constant_time_eq_str(
                  v1_digest,
                  sm.graph_digest,
                ) => Some(ssd_digest)
                _ => None
              }
            }
          Err(_) => None
        }
        match ssd_v2_opt {
          Some(ssd_digest) => {
            let require_tmpfs = cli_mount_stat_override.val is None
            let pin_dev = if require_tmpfs { expected_dev_id } else { 0L }
            let pin_mnt = if require_tmpfs { expected_mnt_id } else { 0L }
            match
              @ramdisk.open_mount_dirfd(
                ram_mount,
                expected_dev_id=pin_dev,
                expected_mnt_id=pin_mnt,
                require_tmpfs~,
              ) {
              Ok(mount_dir) => {
                defer mount_dir.close()
                match
                  @ramdisk.sql_open_readonly_at_dirfd(
                    mount_dir,
                    ram_kg_rel,
                    expected_dev_id=pin_dev,
                    expected_mnt_id=pin_mnt,
                    require_tmpfs~,
                    busy_timeout_ms=bounded_deadline_ms,
                  ) {
                  Ok(ram_db) => {
                    ram_db.set_deadline_ms(query_deadline_mono_ms)
                    let mut ram_admitted = false
                    if verify_opened_sql_db_on_mount(
                        ram_db,
                        ram_mount,
                        expected_dev_id,
                        expected_mnt_id~,
                      ) {
                      match
                        @ramdisk.kg_verify_and_begin_snapshot(
                          ram_db,
                          workspace,
                          expected_gen,
                          ssd_digest,
                        ) {
                        Ok(_) =>
                          if verify_opened_sql_db_on_mount(
                              ram_db,
                              ram_mount,
                              expected_dev_id,
                              expected_mnt_id~,
                            ) {
                            ram_admitted = true
                            pinned_ram_db = Some(ram_db)
                          } else {
                            @ramdisk.kg_end_snapshot(ram_db)
                          }
                        Err(_) => ()
                      }
                    }
                    if ram_admitted {
                      ssd_db.close()
                      ssd_open = false
                    } else {
                      ram_db.close()
                    }
                  }
                  Err(_) => ()
                }
              }
              Err(_) => ()
            }
          }
          None => ()
        }
      }
    None => ()
  }
  defer {
    match pinned_ram_db {
      Some(rdb) => {
        @ramdisk.kg_end_snapshot(rdb)
        rdb.close()
      }
      None => ()
    }
  }
  match cli_mid_kg_query_hook.val {
    Some(hook) => hook()
    None => ()
  }
  let rem_ms = query_deadline_mono_ms - @ramdisk.clock_monotonic_ms()
  let max_time_us = if rem_ms > 0L { rem_ms * 1000L } else { 1L }
  let rel_filter : Array[String] = if relation.length() > 0 { [relation] } else { [] }
  let class_filter : String? = if class_name.length() > 0 { Some(class_name) } else { None }
  let kind_label = kind.label()

  match kind {
    Neighborhood => {
      if node.length() == 0 {
        return cli_err(
          InvalidInput("kg query --kind neighborhood requires --node ID"),
          json,
        )
      }
      let q_res = match pinned_ram_db {
        Some(rdb) =>
          @ramdisk.query_neighborhood(
            rdb,
            workspace,
            expected_gen,
            node,
            rel_filter~,
            class_filter~,
            max_hops=hops.to_int64(),
            max_results=limit,
            max_time_us~,
            storage_origin=RamTmpfsProjection,
            reuse_active_tx=true,
          )
        None =>
          @ramdisk.query_neighborhood(
            ssd_db,
            workspace,
            expected_gen,
            node,
            rel_filter~,
            class_filter~,
            max_hops=hops.to_int64(),
            max_results=limit,
            max_time_us~,
            storage_origin=SsdAuthoritativeFallback,
          )
      }
      let res = match q_res {
        Ok(r) => r
        Err(e) => return cli_err(e, json)
      }
      if json {
        let node_items : Array[String] = []
        for n in res.nodes {
          node_items.push(format_kg_node_json(n))
        }
        let edge_items : Array[String] = []
        for e in res.edges {
          edge_items.push(format_kg_edge_json(e))
        }
        cli_ok(
          @ramdisk.json_kv_obj([
            ("ok", "true"),
            ("command", @ramdisk.json_quote("kg query")),
            ("kind", @ramdisk.json_quote(kind_label)),
            ("workspace", @ramdisk.json_quote(res.workspace_id)),
            ("generation", res.generation.to_string()),
            ("storage_origin", @ramdisk.json_quote(res.storage_origin.label())),
            ("outcome", @ramdisk.json_quote(kg_outcome_label(res.outcome))),
            ("visited_count", res.visited_count.to_string()),
            ("examined_edges", res.examined_edges.to_string()),
            ("max_hop_reached", res.max_hop_reached.to_string()),
            ("nodes", json_raw_array(node_items)),
            ("edges", json_raw_array(edge_items)),
          ]),
        )
      } else {
        let sb = StringBuilder()
        sb.write_string(
          "KG Neighborhood (" +
          res.workspace_id +
          " gen=" +
          res.generation.to_string() +
          " origin=" +
          res.storage_origin.label() +
          " outcome=" +
          kg_outcome_label(res.outcome) +
          ")\n",
        )
        sb.write_string("  nodes: " + res.nodes.length().to_string() + "\n")
        for n in res.nodes {
          sb.write_string(
            "    " +
            n.node_id +
            " [" +
            n.kind +
            "] hop=" +
            n.hop.to_string() +
            " label=" +
            n.label +
            "\n",
          )
        }
        sb.write_string("  edges: " + res.edges.length().to_string())
        cli_ok(sb.to_string())
      }
    }
    Path => {
      if node.length() == 0 || dst.length() == 0 {
        return cli_err(
          InvalidInput("kg query --kind path requires both --src and --dst"),
          json,
        )
      }
      let q_res = match pinned_ram_db {
        Some(rdb) =>
          @ramdisk.query_shortest_path(
            rdb,
            workspace,
            expected_gen,
            node,
            dst,
            rel_filter~,
            max_hops=hops.to_int64(),
            max_time_us~,
            storage_origin=RamTmpfsProjection,
            reuse_active_tx=true,
          )
        None =>
          @ramdisk.query_shortest_path(
            ssd_db,
            workspace,
            expected_gen,
            node,
            dst,
            rel_filter~,
            max_hops=hops.to_int64(),
            max_time_us~,
            storage_origin=SsdAuthoritativeFallback,
          )
      }
      let res = match q_res {
        Ok(r) => r
        Err(e) => return cli_err(e, json)
      }
      if json {
        let node_items : Array[String] = []
        for n in res.nodes {
          node_items.push(format_kg_node_json(n))
        }
        let edge_items : Array[String] = []
        for e in res.edges {
          edge_items.push(format_kg_edge_json(e))
        }
        cli_ok(
          @ramdisk.json_kv_obj([
            ("ok", "true"),
            ("command", @ramdisk.json_quote("kg query")),
            ("kind", @ramdisk.json_quote(kind_label)),
            ("workspace", @ramdisk.json_quote(res.workspace_id)),
            ("generation", res.generation.to_string()),
            ("storage_origin", @ramdisk.json_quote(res.storage_origin.label())),
            ("outcome", @ramdisk.json_quote(kg_outcome_label(res.outcome))),
            ("found", bool_json(res.found)),
            ("hops", res.hops.to_string()),
            ("visited_count", res.visited_count.to_string()),
            ("examined_edges", res.examined_edges.to_string()),
            ("nodes", json_raw_array(node_items)),
            ("edges", json_raw_array(edge_items)),
          ]),
        )
      } else {
        let sb = StringBuilder()
        sb.write_string(
          "KG Shortest Path (" +
          node +
          " -> " +
          dst +
          " found=" +
          bool_json(res.found) +
          " hops=" +
          res.hops.to_string() +
          " outcome=" +
          kg_outcome_label(res.outcome) +
          ")",
        )
        for n in res.nodes {
          sb.write_string("\n  " + n.node_id + " (" + n.label + ")")
        }
        cli_ok(sb.to_string())
      }
    }
    Class => {
      if class_name.length() == 0 {
        return cli_err(
          InvalidInput("kg query --kind class requires --class NAME"),
          json,
        )
      }
      let q_res = match pinned_ram_db {
        Some(rdb) =>
          @ramdisk.query_class_expansion(
            rdb,
            workspace,
            expected_gen,
            class_name,
            include_entities=true,
            max_results=limit,
            max_time_us~,
            storage_origin=RamTmpfsProjection,
            reuse_active_tx=true,
          )
        None =>
          @ramdisk.query_class_expansion(
            ssd_db,
            workspace,
            expected_gen,
            class_name,
            include_entities=true,
            max_results=limit,
            max_time_us~,
            storage_origin=SsdAuthoritativeFallback,
          )
      }
      let res = match q_res {
        Ok(r) => r
        Err(e) => return cli_err(e, json)
      }
      if json {
        let ent_items : Array[String] = []
        for n in res.entities {
          ent_items.push(format_kg_node_json(n))
        }
        cli_ok(
          @ramdisk.json_kv_obj([
            ("ok", "true"),
            ("command", @ramdisk.json_quote("kg query")),
            ("kind", @ramdisk.json_quote(kind_label)),
            ("workspace", @ramdisk.json_quote(res.workspace_id)),
            ("generation", res.generation.to_string()),
            ("storage_origin", @ramdisk.json_quote(res.storage_origin.label())),
            ("outcome", @ramdisk.json_quote(kg_outcome_label(res.outcome))),
            ("root_class_id", @ramdisk.json_quote(res.root_class_id)),
            ("subclasses", @ramdisk.json_str_array(res.subclasses)),
            ("entities", json_raw_array(ent_items)),
          ]),
        )
      } else {
        let sb = StringBuilder()
        sb.write_string(
          "KG Class Expansion (" +
          res.root_class_id +
          " subclasses=" +
          res.subclasses.length().to_string() +
          " entities=" +
          res.entities.length().to_string() +
          ")",
        )
        for sc in res.subclasses {
          sb.write_string("\n  subclass: " + sc)
        }
        cli_ok(sb.to_string())
      }
    }
    Entities => {
      let target_class = if class_name.length() > 0 { class_name } else { "Entity" }
      let q_res = match pinned_ram_db {
        Some(rdb) =>
          @ramdisk.query_typed_entities(
            rdb,
            workspace,
            expected_gen,
            target_class,
            include_subclasses=true,
            max_results=limit,
            max_time_us~,
            storage_origin=RamTmpfsProjection,
            reuse_active_tx=true,
          )
        None =>
          @ramdisk.query_typed_entities(
            ssd_db,
            workspace,
            expected_gen,
            target_class,
            include_subclasses=true,
            max_results=limit,
            max_time_us~,
            storage_origin=SsdAuthoritativeFallback,
          )
      }
      let res = match q_res {
        Ok(r) => r
        Err(e) => return cli_err(e, json)
      }
      if json {
        let ent_items : Array[String] = []
        for n in res.entities {
          ent_items.push(format_kg_node_json(n))
        }
        cli_ok(
          @ramdisk.json_kv_obj([
            ("ok", "true"),
            ("command", @ramdisk.json_quote("kg query")),
            ("kind", @ramdisk.json_quote(kind_label)),
            ("workspace", @ramdisk.json_quote(res.workspace_id)),
            ("generation", res.generation.to_string()),
            ("storage_origin", @ramdisk.json_quote(res.storage_origin.label())),
            ("outcome", @ramdisk.json_quote(kg_outcome_label(res.outcome))),
            ("class_id", @ramdisk.json_quote(res.class_id)),
            ("entities", json_raw_array(ent_items)),
          ]),
        )
      } else {
        let sb = StringBuilder()
        sb.write_string(
          "KG Typed Entities (" +
          res.class_id +
          " count=" +
          res.entities.length().to_string() +
          " outcome=" +
          kg_outcome_label(res.outcome) +
          ")",
        )
        for n in res.entities {
          sb.write_string("\n  " + n.node_id + " [" + n.kind + "] " + n.label)
        }
        cli_ok(sb.to_string())
      }
    }
  }
}

// ============================================================================
// Live Hot RAG + Hot KG Latency Benchmark (`bench`)
// ============================================================================

///|
fn format_kg_bench_json(r : @ramdisk.KgBenchmarkReport) -> String {
  let per_kind_items : Array[String] = []
  for k in r.per_kind {
    per_kind_items.push(
      @ramdisk.json_kv_obj([
        ("kind", @ramdisk.json_quote(k.kind)),
        ("count", k.count.to_string()),
        ("p50_us", k.p50_us.to_string()),
        ("p95_us", k.p95_us.to_string()),
        ("p99_us", k.p99_us.to_string()),
        ("max_us", k.max_us.to_string()),
        ("limit_hits", k.limit_hits.to_string()),
        ("errors", k.errors.to_string()),
      ]),
    )
  }
  @ramdisk.json_kv_obj([
    ("node_count", r.node_count.to_string()),
    ("edge_count", r.edge_count.to_string()),
    ("total_queries", r.total_queries.to_string()),
    ("p50_us", r.p50_us.to_string()),
    ("p95_us", r.p95_us.to_string()),
    ("p99_us", r.p99_us.to_string()),
    ("max_us", r.max_us.to_string()),
    ("total_limit_hits", r.total_limit_hits.to_string()),
    ("total_errors", r.total_errors.to_string()),
    ("storage_origin", @ramdisk.json_quote(r.storage_origin.label())),
    ("per_kind", json_raw_array(per_kind_items)),
  ])
}

///|
fn handle_bench(
  chunks : Int,
  queries : Int,
  mount : String,
  json : Bool,
) -> CliOutput {
  let tag = @ramdisk.getpid().to_string() + "_" + @ramdisk.clock_monotonic_ns().to_string()
  let hot_dir_candidate = @ramdisk.path_join(mount, "bench")
  let hot_dir = if @ramdisk.is_dir(mount) {
    match @ramdisk.mkdir_p(hot_dir_candidate, mode=0o755) {
      Ok(_) => hot_dir_candidate
      Err(_) => "/tmp/ds_bench_hot_" + tag
    }
  } else {
    "/tmp/ds_bench_hot_" + tag
  }
  let ssd_dir = @ramdisk.path_join(get_state_root(), "bench")
  match @ramdisk.mkdir_p(hot_dir, mode=0o755) {
    Err(e) => return cli_err(e, json)
    Ok(_) => ()
  }
  match @ramdisk.mkdir_p(ssd_dir, mode=0o755) {
    Err(e) => return cli_err(e, json)
    Ok(_) => ()
  }

  let tmpfs_rag_path = @ramdisk.path_join(hot_dir, "rag_hot_" + tag + ".sqlite")
  let ssd_rag_path = @ramdisk.path_join(ssd_dir, "rag_ssd_" + tag + ".sqlite")
  let tmpfs_kg_path = @ramdisk.path_join(hot_dir, "kg_hot_" + tag + ".sqlite")
  defer {
    cleanup_sqlite_files(tmpfs_rag_path)
    cleanup_sqlite_files(ssd_rag_path)
    cleanup_sqlite_files(tmpfs_kg_path)
  }

  let rag_report = match
    @ramdisk.run_hot_rag_benchmark(
      tmpfs_rag_path,
      ssd_rag_path,
      num_chunks=chunks,
      num_queries=queries,
    ) {
    Ok(r) => r
    Err(e) => return cli_err(e, json)
  }

  let kg_db = match @ramdisk.sql_open(tmpfs_kg_path, read_only=false) {
    Ok(d) => d
    Err(e) => return cli_err(e, json)
  }
  defer kg_db.close()

  let kg_nodes = if chunks < 10 { 10 } else { chunks }
  let kg_edges = kg_nodes * 4
  let kg_warmup = if queries < 20 { queries } else { 20 }
  let kg_origin : @ramdisk.StorageOrigin = if rag_report.tmpfs_verified {
    RamTmpfsProjection
  } else {
    SsdDirect
  }
  let kg_report = match
    @ramdisk.run_hot_kg_benchmark(
      kg_db,
      workspace_id="ws-bench-kg",
      node_count=kg_nodes,
      edge_count=kg_edges,
      query_count=queries,
      warmup_count=kg_warmup,
      storage_origin=kg_origin,
    ) {
    Ok(r) => r
    Err(e) => return cli_err(e, json)
  }

  if json {
    cli_ok(
      @ramdisk.json_kv_obj([
        ("ok", "true"),
        ("command", @ramdisk.json_quote("bench")),
        ("mount", @ramdisk.json_quote(mount)),
        ("chunks", chunks.to_string()),
        ("queries", queries.to_string()),
        ("rag", rag_report.to_json()),
        ("kg", format_kg_bench_json(kg_report)),
      ]),
    )
  } else {
    let sb = StringBuilder()
    sb.write_string(rag_report.summary_line() + "\n")
    sb.write_string(
      "KG_BENCH nodes=" +
      kg_report.node_count.to_string() +
      " edges=" +
      kg_report.edge_count.to_string() +
      " queries=" +
      kg_report.total_queries.to_string() +
      " origin=" +
      kg_report.storage_origin.label() +
      " p50_us=" +
      kg_report.p50_us.to_string() +
      " p95_us=" +
      kg_report.p95_us.to_string() +
      " p99_us=" +
      kg_report.p99_us.to_string() +
      " max_us=" +
      kg_report.max_us.to_string() +
      " errors=" +
      kg_report.total_errors.to_string(),
    )
    for k in kg_report.per_kind {
      sb.write_string(
        "\n  kg." +
        k.kind +
        " count=" +
        k.count.to_string() +
        " p50_us=" +
        k.p50_us.to_string() +
        " p95_us=" +
        k.p95_us.to_string() +
        " p99_us=" +
        k.p99_us.to_string(),
      )
    }
    cli_ok(sb.to_string())
  }
}

// ============================================================================
// Live Help Formatter (`help` / `--help`)
// ============================================================================

///|
fn handle_help(topic : String) -> CliOutput {
  match topic {
    "status" =>
      cli_ok(
        "Usage: dreamscape status [--json] [--mount PATH]\n" +
        "Report live host memory, memory PSI, GPU, disk governor, SQLite FTS5, and tmpfs cutover telemetry.",
      )
    "setup" =>
      cli_ok(
        "Usage: dreamscape setup [--size-gib N] [--mount PATH] [--dry-run] [--json]\n" +
        "       dreamscape setup --register-mount --mount PATH --owner-ack TOKEN [--json]\n" +
        "Plan-only verified tmpfs mount setup (no host mount(2) syscall executed), or persist a verified live tmpfs mount's dev_id.",
      )
    "resize" =>
      cli_ok(
        "Usage: dreamscape resize --size-gib N [--mount PATH] [--json]\n" +
        "Plan-only tmpfs resize shrink-safety and ceiling validation (no host mount(2) syscall executed; owner action required).",
      )
    "stage" =>
      cli_ok(
        "Usage: dreamscape stage --origin DIR --dest DIR [--json]\n" +
        "Stage a non-Git origin directory into scratch with canonical baseline manifest.",
      )
    "diff" =>
      cli_ok(
        "Usage: dreamscape diff --workspace ID [--json]\n" +
        "Show a read-only diff between staged workspace scratch and its baseline manifest.",
      )
    "flush" =>
      cli_ok(
        "Usage: dreamscape flush --workspace ID --lease LEASE_JSON [--observed-tokens N] [--delete-manifest DIGEST --owner-ack TOKEN] [--json]\n" +
        "Lease-gated conflict check and atomic publication of a staged workspace back to its managed SSD origin (destructive deletes/conflicts require PrivilegeDispatcher --owner-ack).",
      )
    "worktree" =>
      cli_ok(
        "Usage: dreamscape worktree {add|commit|remove|prune|list} [OPTIONS]\n" +
        "  add    --repo DIR --branch NAME [--name NAME] [--workspace ID] [--mount PATH] [--base REF] [--json]\n" +
        "  commit --worktree PATH --workspace ID --message MSG --lease LEASE_JSON [--observed-tokens N] [--push] [--json]\n" +
        "  remove --worktree PATH [--force] [--delete-branch] [--json]\n" +
        "  prune  [--repo DIR] [--mount PATH] [--dry-run] [--json]\n" +
        "  list   [--repo DIR] [--mount PATH] [--json]",
      )
    "checkpoint" =>
      cli_ok(
        "Usage: dreamscape checkpoint [--workspace ID] [--keep N] [--json]\n" +
        "Save verified SSD checkpoints for staged workspaces and retain at most N copies.",
      )
    "purge" =>
      cli_ok(
        "Usage: dreamscape purge --caches [--mount PATH] [--owner-ack TOKEN --lease LEASE_JSON [--observed-tokens N]] [--json]\n" +
        "Purge rebuildable caches inside a registered verified tmpfs mount (requires PrivilegeDispatcher --owner-ack and fresh --lease).",
      )
    "teardown" =>
      cli_ok(
        "Usage: dreamscape teardown [--mount PATH] [--accept-loss] [--json]\n" +
        "Plan-only teardown safety check (scans dirty workspaces and live active PIDs; no host umount(2) syscall executed).",
      )
    "render-units" =>
      cli_ok(
        "Usage: dreamscape render-units --out DIR [--mount PATH] [--size-gib N] [--json]\n" +
        "Deterministically render systemd mount/checkpoint units and scratch environment hooks.",
      )
    "link" =>
      cli_ok(
        "Usage: dreamscape link --target DIR [--unlink] [--mount PATH] [--json]\n" +
        "Install or reverse managed scratch hooks in a target directory with verified backups.",
      )
    "context" =>
      cli_ok(
        "Usage: dreamscape context pin --workspace ID --record-id RID --title TEXT --body TEXT --owner-ack TOKEN [--json]\n" +
        "       dreamscape context hydrate --workspace ID [--mount PATH] [--json]\n" +
        "       dreamscape context recall --workspace ID [--budget N] [--query TEXT] [--issue-lease --session SID [--client-profile PROFILE]] [--json]\n" +
        "       dreamscape context fence --workspace ID --session SID --event {pre_compact,post_compact,disconnect,close} [--checkpoint-path FILE --checkpoint-digest SHA] [--json]\n" +
        "       dreamscape context handoff --workspace ID [--input FILE] [--ruling-cursor N] [--page-budget N] [--json]",
      )
    "kg" =>
      cli_ok(
        "Usage: dreamscape [--state-dir DIR] kg ingest --workspace ID --input FILE [--hydrate] [--mount PATH] [--allow-empty-reset --owner-ack TOKEN] [--json]\n" +
        "       dreamscape [--state-dir DIR] kg sync-cell --workspace ID --cell-id ID [--wave ID] [--status STATUS] [--artifact PATH]... [--receipt DIGEST]... [--timestamp MS] [--summary TEXT] [--hydrate] [--mount PATH] [--json]\n" +
        "       dreamscape [--state-dir DIR] kg query --workspace ID --kind {neighborhood,path,class,entities} [OPTIONS]\n" +
        "  --node/--src ID  --dst/--target ID  --class NAME  --relation REL  --hops N  --limit N  --deadline-ms N  --json\n" +
        "       dreamscape [--state-dir DIR] kg settled --workspace ID --tree-sha SHA --event-head ID [--json]",
      )
    "sync" =>
      cli_ok(
        "Usage: dreamscape [--state-dir DIR] sync --workspace ID --cell-id ID [--wave ID] [--status {passed,completed,failed,blocked,running,skipped}] [--artifact PATH]... [--receipt DIGEST]... [--timestamp MS] [--summary TEXT] [--hydrate] [--mount PATH] [--json]\n" +
        "Atomically and idempotently record a cell/wave completion into the workspace Dreamscape KG (kg.sqlite) and optionally refresh the 0400 read-only tmpfs projection.",
      )
    "k15" =>
      cli_ok("Usage: dreamscape k15 migrate --workspace ID --input FILE [--json]")
    "bench" =>
      cli_ok(
        "Usage: dreamscape bench [--chunks N] [--queries N] [--mount PATH] [--json]\n" +
        "Run SQLite FTS5 + vector + graph and KG ontology latency benchmarks and report backing tmpfs verification.",
      )
    _ =>
      cli_ok(
        "Dreamscape — Selune RAM Disk & Anti-Rot Context Engine\n\n" +
        "Global Options (accepted before, between, or after subcommands):\n" +
        "  --state-dir DIR | --state-dir=DIR   Override authoritative SSD state root\n\n" +
        "Commands:\n" +
        "  status        [--json] [--mount PATH]\n" +
        "  setup         [--size-gib N] [--mount PATH] [--dry-run] [--register-mount --owner-ack TOKEN] [--json]\n" +
        "  resize        --size-gib N [--mount PATH] [--json]\n" +
        "  stage         --origin DIR --dest DIR [--json]\n" +
        "  diff          --workspace ID [--json]\n" +
        "  flush         --workspace ID --lease LEASE_JSON [--observed-tokens N] [--delete-manifest DIGEST --owner-ack TOKEN] [--json]\n" +
        "  worktree      {add, commit, remove, prune, list} ...\n" +
        "  checkpoint    [--workspace ID] [--keep N] [--json]\n" +
        "  purge         --caches [--mount PATH] [--owner-ack TOKEN --lease LEASE_JSON [--observed-tokens N]] [--json]\n" +
        "  teardown      [--mount PATH] [--accept-loss] [--json]\n" +
        "  render-units  --out DIR [--mount PATH] [--size-gib N] [--json]\n" +
        "  link          --target DIR [--unlink] [--mount PATH] [--json]\n" +
        "  context       pin --workspace ID --record-id RID --title TEXT --body TEXT --owner-ack TOKEN [--json]\n" +
        "  context       hydrate --workspace ID [--mount PATH] [--json]\n" +
        "  context       recall --workspace ID [--budget N] [--query TEXT] [--issue-lease --session SID] [--json]\n" +
        "  context       fence --workspace ID --session SID --event {pre_compact,post_compact,disconnect,close} [--checkpoint-path FILE --checkpoint-digest SHA] [--json]\n" +
        "  context       handoff --workspace ID [--input FILE] [--ruling-cursor N] [--page-budget N] [--json]\n" +
        "  kg            ingest --workspace ID --input FILE [--hydrate] [--json]\n" +
        "  kg            sync-cell --workspace ID --cell-id ID [--wave ID] [--status STATUS] [--artifact PATH]... [--receipt DIGEST]... [--timestamp MS] [--hydrate] [--json]\n" +
        "  kg            query --workspace ID --kind {neighborhood,path,class,entities} [--deadline-ms N] ...\n" +
        "  kg            settled --workspace ID --tree-sha SHA --event-head ID [--json]\n" +
        "  sync          --workspace ID --cell-id ID [--wave ID] [--status STATUS] [--artifact PATH]... [--receipt DIGEST]... [--timestamp MS] [--hydrate] [--json]\n" +
        "  k15           migrate --workspace ID --input FILE [--json]\n" +
        "  ca            init [--state-dir DIR] [--instance-id HEX32] [--vault-locked] [--owner-principal ID] [--json]\n" +
        "  ca            status [--state-dir DIR] [--json]\n" +
        "  tenant        bootstrap [--state-dir DIR] --tenant ID --workspace ID (--mount PATH | --ssd-only) [--json]\n" +
        "  enroll        [--state-dir DIR] --tenant ID --workspace ID --session SID --role {reader,writer} [--json]\n" +
        "  seat          issue-batch [--state-dir DIR] --tenant ID --workspace ID --seats N [--json]\n" +
        "  renew         [--state-dir DIR] --tenant ID --workspace ID --session SID [--json]\n" +
        "  transfer      [--state-dir DIR] --tenant ID --workspace ID --from SID --to SID [--json]\n" +
        "  migrate       cutover [--state-dir DIR] [--owner-principal ID] [--instance-id HEX32] [--workspace ID]... [--json]\n" +
        "  daemon        serve --socket PATH [--state-dir DIR] [--max-requests N] [--accept-timeout-ms N] [--io-timeout-ms N] [--json]\n" +
        "  bench         [--chunks N] [--queries N] [--mount PATH] [--json]\n" +
        "  help          [COMMAND]\n\n" +
        "Exit codes:\n" +
        "  0  ok\n" +
        "  1  generic runtime / storage / conflict error\n" +
        "  2  usage / invalid input error\n" +
        "  3  owner-action-required / authorization denied\n" +
        "  4  admission / capacity / pinned-budget denied\n" +
        "  5  lease / freshness denied",
      )
  }
}

///|
const MAX_K15_INPUT_BYTES : Int = 4_194_304

///|
#derive(ToJson, FromJson)
struct K15HandoffInput {
  workspace_id : String
  initial_holder : String
  events : Array[@ramdisk.K15LogEvent]
}

///|
#derive(ToJson, FromJson)
struct K15DurableEventStore {
  version : Int
  workspace_id : String
  initial_holder : String
  authorized_holders : Array[String]
  head_seq : Int64
  head_hash : String
  events : Array[@ramdisk.K15LogEvent]
  store_mac_hex : String
}

///|
fn k15_events_digest(events : Array[@ramdisk.K15LogEvent]) -> String {
  let sb = StringBuilder()
  sb.write_string("dreamscape.k15_events.v1|")
  sb.write_string(events.length().to_string())
  for ev in events {
    sb.write_char('|')
    sb.write_string(ev.seq.to_string())
    sb.write_char(':')
    sb.write_string(ev.actor)
    sb.write_char(':')
    sb.write_string(ev.event_hash)
  }
  @ramdisk.sha256_hex(sb.to_string())
}

///|
fn k15_store_mac_hex(
  signing_key : String,
  workspace_id : String,
  initial_holder : String,
  authorized_holders : Array[String],
  head_seq : Int64,
  head_hash : String,
  events : Array[@ramdisk.K15LogEvent],
  version? : Int = 1,
) -> String {
  let sb = StringBuilder()
  let domain = if version == 2 {
    "dreamscape.k15_store.v2|"
  } else {
    "dreamscape.k15_store.v1|"
  }
  sb.write_string(domain)
  sb.write_string(workspace_id)
  sb.write_char('|')
  sb.write_string(initial_holder)
  sb.write_char('|')
  sb.write_string(head_seq.to_string())
  sb.write_char('|')
  sb.write_string(head_hash)
  sb.write_char('|')
  sb.write_string(authorized_holders.length().to_string())
  for h in authorized_holders {
    sb.write_char(',')
    sb.write_string(h)
  }
  sb.write_char('|')
  sb.write_string(k15_events_digest(events))
  @ramdisk.hmac_sha256_hex(signing_key, sb.to_string())
}

///|
fn k15_verify_holder_authority(
  initial_holder : String,
  authorized_holders : Array[String],
  events : Array[@ramdisk.K15LogEvent],
  active_holder : String,
) -> Result[Unit, @ramdisk.DreamscapeError] {
  if authorized_holders.length() == 0 {
    return Err(AuthorizationDenied("K15 durable store has empty authorized_holders"))
  }
  if !authorized_holders.contains(initial_holder) {
    return Err(AuthorizationDenied("K15 initial_holder is not authorized"))
  }
  for ev in events {
    if !authorized_holders.contains(ev.actor) {
      return Err(
        AuthorizationDenied("K15 event actor is not in authorized_holders"),
      )
    }
  }
  if !authorized_holders.contains(active_holder) {
    return Err(
      AuthorizationDenied("K15 active handoff holder is not in authorized_holders"),
    )
  }
  Ok(())
}

///|
fn k15_is_ascii_alnum(c : Char) -> Bool {
  (c >= '0' && c <= '9') ||
  (c >= 'a' && c <= 'z') ||
  (c >= 'A' && c <= 'Z')
}

///|
fn k15_is_lower_hex_char(c : Char) -> Bool {
  (c >= '0' && c <= '9') || (c >= 'a' && c <= 'f')
}

///|
fn k15_is_exact_sha256_hex(text : String) -> Bool {
  if text.length() != 64 {
    return false
  }
  for c in text.to_array() {
    if !k15_is_lower_hex_char(c) {
      return false
    }
  }
  true
}

///|
fn k15_is_git_or_sha256_hex(text : String, allow_empty : Bool) -> Bool {
  if text.length() == 0 {
    return allow_empty
  }
  if text.length() != 40 && text.length() != 64 {
    return false
  }
  for c in text.to_array() {
    if !k15_is_lower_hex_char(c) {
      return false
    }
  }
  true
}

///|
fn k15_is_strict_identifier(
  text : String,
  allow_empty : Bool,
  max_len? : Int = 96,
) -> Bool {
  if text.length() == 0 {
    return allow_empty
  }
  if text.length() > max_len || text.contains("..") {
    return false
  }
  for c in text.to_array() {
    if !(k15_is_ascii_alnum(c) ||
      c == '.' ||
      c == '_' ||
      c == '-' ||
      c == ':' ||
      c == '/' ||
      c == '@') {
      return false
    }
  }
  true
}

///|
fn k15_is_strict_path(text : String) -> Bool {
  if text.length() == 0 || text.length() > 256 {
    return false
  }
  if text.contains("..") || text.contains("://") {
    return false
  }
  for c in text.to_array() {
    if !(k15_is_ascii_alnum(c) ||
      c == '.' ||
      c == '_' ||
      c == '-' ||
      c == '/' ||
      c == ':' ||
      c == '@') {
      return false
    }
  }
  true
}

///|
fn k15_parse_strict_int64_str(
  text : String,
  allow_negative : Bool,
) -> Int64? {
  if text.length() == 0 || text.length() > 20 {
    return None
  }
  let cs = text.to_array()
  let mut neg = false
  let mut i = 0
  if cs[0] == '-' {
    if !allow_negative {
      return None
    }
    neg = true
    i = 1
  }
  if i >= cs.length() {
    return None
  }
  let mut acc = 0L
  while i < cs.length() {
    let c = cs[i]
    if c < '0' || c > '9' {
      return None
    }
    let d = (c.to_int() - '0'.to_int()).to_int64()
    if acc > (9223372036854775807L - d) / 10L {
      return None
    }
    acc = acc * 10L + d
    i = i + 1
  }
  Some(if neg { -acc } else { acc })
}

///|
fn k15_segment_is_opaque_secret(seg : String) -> Bool {
  if seg.length() < 20 {
    return false
  }
  // Canonical 40-char git SHA-1 or 64-char lowercase SHA-256 hashes are
  // explicitly permitted ledger values (not opaque mixed-case secrets).
  if seg.length() == 40 || seg.length() == 64 {
    let mut all_lower_hex = true
    for c in seg.to_array() {
      if !k15_is_lower_hex_char(c) {
        all_lower_hex = false
        break
      }
    }
    if all_lower_hex {
      return false
    }
  }
  let mut has_digit = false
  let mut has_alpha = false
  let mut has_upper = false
  let mut has_lower = false
  for c in seg.to_array() {
    if c >= '0' && c <= '9' {
      has_digit = true
    } else if c >= 'A' && c <= 'Z' {
      has_alpha = true
      has_upper = true
    } else if c >= 'a' && c <= 'z' {
      has_alpha = true
      has_lower = true
    }
  }
  (has_digit && has_alpha) || (has_upper && has_lower && seg.length() >= 24)
}

///|
fn k15_looks_like_opaque_secret_word(word : String) -> Bool {
  if word.length() < 20 {
    return false
  }
  let cur = StringBuilder()
  for c in word.to_array() {
    if k15_is_ascii_alnum(c) {
      cur.write_char(c)
    } else {
      let seg = cur.to_string()
      if k15_segment_is_opaque_secret(seg) {
        return true
      }
      cur.reset()
    }
  }
  k15_segment_is_opaque_secret(cur.to_string())
}

///|
fn k15_is_log_level_token(text : String) -> Bool {
  let lower = text.to_lower()
  lower == "info" ||
  lower == "warn" ||
  lower == "warning" ||
  lower == "error" ||
  lower == "err" ||
  lower == "fatal" ||
  lower == "crit" ||
  lower == "critical" ||
  lower == "alert" ||
  lower == "emerg" ||
  lower == "debug" ||
  lower == "trace" ||
  lower == "traceback" ||
  lower == "exception" ||
  lower == "panic" ||
  lower == "crash" ||
  lower == "crashed" ||
  lower == "stdout" ||
  lower == "stderr"
}

///|
/// Strict closed per-object JSON combinators (`Sol Confirm4 M9`):
/// NO global field allowlist, NO arbitrary nesting, NO unrestricted scalar types,
/// NO free-form prose in `summary` or any other field!
fn k15_expect_object(
  value : Json,
  expected_keys : Array[String],
) -> Result[Map[String, Json], @ramdisk.DreamscapeError] {
  match value {
    Object(fields) => {
      for key, _ in fields {
        match @ramdisk.check_no_secrets("field_name", key) {
          Ok(_) => ()
          Err(_) =>
            return Err(AuthorizationDenied("secret-bearing K15 key rejected"))
        }
      }
      if fields.length() != expected_keys.length() {
        return Err(
          AuthorizationDenied(
            "K15 object does not match closed per-object schema",
          ),
        )
      }
      for req in expected_keys {
        if !fields.contains(req) {
          return Err(
            AuthorizationDenied(
              "K15 object missing or unexpected field in closed per-object schema",
            ),
          )
        }
      }
      Ok(fields)
    }
    _ => Err(AuthorizationDenied("K15 schema expects JSON object"))
  }
}

///|
fn k15_expect_array(
  value : Json,
) -> Result[Array[Json], @ramdisk.DreamscapeError] {
  match value {
    Array(items) => Ok(items)
    _ => Err(AuthorizationDenied("K15 schema expects JSON array"))
  }
}

///|
fn k15_expect_bool(
  value : Json,
) -> Result[Bool, @ramdisk.DreamscapeError] {
  match value {
    True => Ok(true)
    False => Ok(false)
    _ => Err(AuthorizationDenied("K15 field expects JSON boolean"))
  }
}

///|
fn k15_expect_int_num(
  value : Json,
  min? : Int = 0,
) -> Result[Int, @ramdisk.DreamscapeError] {
  match value {
    Number(n, ..) => {
      if n.is_nan() ||
        n.is_inf() ||
        n != n.floor() ||
        n < min.to_double() ||
        n > 2147483647.0 {
        return Err(
          AuthorizationDenied("K15 integer field out of bounds or non-integer"),
        )
      }
      Ok(n.to_int())
    }
    _ => Err(AuthorizationDenied("K15 field expects JSON integer"))
  }
}

///|
fn k15_expect_int64_num(
  value : Json,
  min? : Int64 = 0L,
) -> Result[Int64, @ramdisk.DreamscapeError] {
  match value {
    Number(n, ..) => {
      if n.is_nan() ||
        n.is_inf() ||
        n != n.floor() ||
        n < min.to_double() ||
        n > 9007199254740991.0 {
        return Err(
          AuthorizationDenied("K15 int64 field out of bounds or non-integer"),
        )
      }
      Ok(n.to_int64())
    }
    _ => Err(AuthorizationDenied("K15 field expects JSON integer"))
  }
}

///|
fn k15_expect_int64_str(
  value : Json,
  allow_negative? : Bool = false,
) -> Result[Int64, @ramdisk.DreamscapeError] {
  match value {
    String(text) =>
      match k15_parse_strict_int64_str(text, allow_negative) {
        Some(v) => Ok(v)
        None =>
          Err(
            AuthorizationDenied(
              "K15 int64 string field violates strict decimal grammar",
            ),
          )
      }
    _ => Err(AuthorizationDenied("K15 int64 field expects decimal string"))
  }
}

///|
fn k15_expect_int64_field(
  value : Json,
  numeric : Bool,
  allow_negative? : Bool = false,
) -> Result[Int64, @ramdisk.DreamscapeError] {
  if numeric {
    k15_expect_int64_num(
      value,
      min=if allow_negative { -9007199254740991L } else { 0L },
    )
  } else {
    k15_expect_int64_str(value, allow_negative~)
  }
}

///|
fn k15_expect_sha256(
  value : Json,
  field : String,
  allow_genesis? : Bool = false,
) -> Result[String, @ramdisk.DreamscapeError] {
  match value {
    String(text) => {
      match @ramdisk.check_no_secrets(field, text) {
        Ok(_) => ()
        Err(_) =>
          return Err(AuthorizationDenied("secret-bearing K15 value rejected"))
      }
      if allow_genesis && text == "genesis" {
        return Ok(text)
      }
      if !k15_is_exact_sha256_hex(text) {
        return Err(
          AuthorizationDenied(
            "K15 digest field requires exact 64-char lowercase hex SHA-256",
          ),
        )
      }
      Ok(text)
    }
    _ => Err(AuthorizationDenied("K15 digest field expects string"))
  }
}

///|
fn k15_expect_git_or_sha256(
  value : Json,
  field : String,
  allow_empty? : Bool = false,
) -> Result[String, @ramdisk.DreamscapeError] {
  match value {
    String(text) => {
      match @ramdisk.check_no_secrets(field, text) {
        Ok(_) => ()
        Err(_) =>
          return Err(AuthorizationDenied("secret-bearing K15 value rejected"))
      }
      if !k15_is_git_or_sha256_hex(text, allow_empty) {
        return Err(
          AuthorizationDenied(
            "K15 hash field requires 40/64-char lowercase hex",
          ),
        )
      }
      Ok(text)
    }
    _ => Err(AuthorizationDenied("K15 hash field expects string"))
  }
}

///|
fn k15_expect_id(
  value : Json,
  field : String,
  allow_empty? : Bool = false,
  max_len? : Int = 96,
) -> Result[String, @ramdisk.DreamscapeError] {
  match value {
    String(text) => {
      match @ramdisk.check_no_secrets(field, text) {
        Ok(_) => ()
        Err(_) =>
          return Err(AuthorizationDenied("secret-bearing K15 value rejected"))
      }
      if !k15_is_strict_identifier(text, allow_empty, max_len~) ||
        k15_looks_like_opaque_secret_word(text) {
        return Err(
          AuthorizationDenied(
            "K15 identifier field violates strict token grammar",
          ),
        )
      }
      Ok(text)
    }
    _ => Err(AuthorizationDenied("K15 identifier field expects string"))
  }
}

///|
/// Strict structured token/id/code validator for `summary` and directive code
/// fields: ZERO spaces, ZERO free-form prose, ZERO log levels, ZERO opaque secrets.
fn k15_expect_code(
  value : Json,
  field : String,
  allow_empty? : Bool = false,
) -> Result[String, @ramdisk.DreamscapeError] {
  match value {
    String(text) => {
      match @ramdisk.check_no_secrets(field, text) {
        Ok(_) => ()
        Err(_) =>
          return Err(AuthorizationDenied("secret-bearing K15 value rejected"))
      }
      if !k15_is_strict_identifier(text, allow_empty, max_len=128) ||
        k15_is_log_level_token(text) ||
        k15_looks_like_opaque_secret_word(text) {
        return Err(
          AuthorizationDenied(
            "free-form prose or unstructured token rejected on K15 boundary",
          ),
        )
      }
      Ok(text)
    }
    _ => Err(AuthorizationDenied("K15 structured code field expects string"))
  }
}

///|
fn k15_is_goal_action_verb(word : String) -> Bool {
  match word.to_lower() {
    "deploy"
    | "run"
    | "verify"
    | "build"
    | "test"
    | "check"
    | "cut"
    | "freeze"
    | "land"
    | "merge"
    | "ship"
    | "audit"
    | "publish"
    | "hydrate"
    | "flush"
    | "stage"
    | "pin"
    | "migrate"
    | "transfer"
    | "close"
    | "open"
    | "review"
    | "sync"
    | "update"
    | "fix"
    | "harden"
    | "prove"
    | "bench"
    | "monitor"
    | "complete"
    | "prepare"
    | "approve"
    | "release"
    | "restore"
    | "validate"
    | "inspect"
    | "export"
    | "import"
    | "archive"
    | "clean"
    | "reclaim"
    | "confirm"
    | "guard"
    | "enforce"
    | "collect"
    | "bootstrap"
    | "initialize"
    | "register"
    | "resume"
    | "pause"
    | "dispatch"
    | "replay" => true
    _ => false
  }
}

///|
fn k15_is_disallowed_narrative_word(word : String) -> Bool {
  match word.to_lower() {
    "was"
    | "were"
    | "is"
    | "are"
    | "am"
    | "been"
    | "being"
    | "had"
    | "has"
    | "have"
    | "did"
    | "said"
    | "told"
    | "asked"
    | "yesterday"
    | "today"
    | "tomorrow"
    | "ago"
    | "unavailable"
    | "offline"
    | "failed"
    | "failing"
    | "timeout"
    | "timed"
    | "because"
    | "however"
    | "although"
    | "unfortunately"
    | "please"
    | "thanks"
    | "sorry"
    | "hello"
    | "note"
    | "memo"
    | "log"
    | "logs"
    | "segfault"
    | "abort"
    | "oom" => true
    _ => false
  }
}

///|
fn k15_is_digit_char(c : Char) -> Bool {
  c >= '0' && c <= '9'
}

///|
/// Detects embedded dates (`YYYY-MM-DD`, `YYYY/MM/DD`) and clock timestamps
/// (`HH:MM`, `HH:MM:SS`) anywhere inside a string, including compound tokens
/// such as `x_2026-11-29` (`Sol Confirm7 M9`).
fn k15_contains_embedded_date_or_time(text : String) -> Bool {
  let cs = text.to_array()
  let n = cs.length()
  for i = 0; i < n; i = i + 1 {
    // Embedded YYYY-MM-DD or YYYY/MM/DD (10 chars)
    if i + 10 <= n &&
      k15_is_digit_char(cs[i]) &&
      k15_is_digit_char(cs[i + 1]) &&
      k15_is_digit_char(cs[i + 2]) &&
      k15_is_digit_char(cs[i + 3]) &&
      (cs[i + 4] == '-' || cs[i + 4] == '/') &&
      cs[i + 7] == cs[i + 4] &&
      k15_is_digit_char(cs[i + 5]) &&
      k15_is_digit_char(cs[i + 6]) &&
      k15_is_digit_char(cs[i + 8]) &&
      k15_is_digit_char(cs[i + 9]) {
      return true
    }
    // Embedded HH:MM (5 chars)
    if i + 5 <= n &&
      k15_is_digit_char(cs[i]) &&
      k15_is_digit_char(cs[i + 1]) &&
      cs[i + 2] == ':' &&
      k15_is_digit_char(cs[i + 3]) &&
      k15_is_digit_char(cs[i + 4]) {
      return true
    }
  }
  false
}

///|
fn k15_is_date_or_timestamp_word(word : String) -> Bool {
  if k15_contains_embedded_date_or_time(word) {
    return true
  }
  let cs = word.to_array()
  if cs.length() == 0 {
    return false
  }
  let mut digits = 0
  let mut has_alpha = false
  let mut has_sep = false
  for c in cs {
    if k15_is_digit_char(c) {
      digits = digits + 1
    } else if (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') {
      has_alpha = true
    } else if c == ':' || c == '-' || c == '/' {
      has_sep = true
    }
  }
  if !has_alpha && has_sep && digits >= 4 {
    return true
  }
  if digits >= 8 && (word.contains("T") || word.contains("t")) && has_sep {
    return true
  }
  false
}

///|
fn k15_word_has_bad_subtoken(word : String) -> Bool {
  if k15_contains_embedded_date_or_time(word) {
    return true
  }
  let clean = StringBuilder()
  let sub = StringBuilder()
  let cs = word.to_array()
  for i = 0; i < cs.length(); i = i + 1 {
    let c = cs[i]
    if c == '.' && i == cs.length() - 1 {
      continue
    }
    clean.write_char(c)
    if k15_is_ascii_alnum(c) {
      sub.write_char(c)
    } else {
      let piece = sub.to_string()
      if piece.length() > 0 &&
        (k15_is_log_level_token(piece) || k15_is_disallowed_narrative_word(piece)) {
        return true
      }
      sub.reset()
    }
  }
  let tail = sub.to_string()
  if tail.length() > 0 &&
    (k15_is_log_level_token(tail) || k15_is_disallowed_narrative_word(tail)) {
    return true
  }
  let whole = clean.to_string()
  if whole.length() == 0 ||
    k15_is_log_level_token(whole) ||
    k15_is_disallowed_narrative_word(whole) ||
    k15_is_date_or_timestamp_word(whole) ||
    k15_looks_like_opaque_secret_word(whole) {
    return true
  }
  false
}

///|
/// Strict goal field validator (`Sol Confirm7 M9`):
/// - Default (`allow_legacy_v1_signed=false`): STRICT space-free structured code
///   identifier (identical to `title` and `summary`) — ZERO spaces, ZERO prose,
///   ZERO embedded dates/timestamps, ZERO log-level tokens. Used on ALL `version: 2`
///   stores, ALL untrusted/standalone inputs, and ALL new K15 records.
/// - `allow_legacy_v1_signed=true`: Read-only migration compatibility ONLY for
///   pre-existing `version: 1` durable stores whose owner HMAC-SHA-256 `store_mac_hex`
///   (`dreamscape.k15_store.v1|`), hash chain, and holder authority ALREADY verified.
///   Even on authenticated v1 stores, colons, embedded dates/timestamps, log-level
///   tokens, narrative status words, quotes, newlines, and secrets remain rejected.
fn k15_is_bounded_goal_directive(
  text : String,
  allow_legacy_v1_signed? : Bool = false,
) -> Bool {
  if text.length() == 0 || k15_contains_embedded_date_or_time(text) {
    return false
  }
  // Single-token strict code identifier (no spaces)
  if !text.contains(" ") {
    return k15_is_strict_identifier(text, false, max_len=128) &&
      !k15_word_has_bad_subtoken(text)
  }
  // Multi-word values are NEVER permitted on strict v2 or unauthenticated paths!
  if !allow_legacy_v1_signed {
    return false
  }
  // Legacy owner-MAC-authenticated v1 read-only compatibility: bounded length (<=64),
  // 2..=8 words, zero colons (`:`), zero embedded dates/timestamps, imperative verb head,
  // and every word/subtoken screened against log levels, narrative prose, and secrets.
  if text.length() > 64 ||
    text.contains("..") ||
    text.contains("://") ||
    text.contains("  ") ||
    text.contains(":") {
    return false
  }
  let cs = text.to_array()
  if cs[0] == ' ' || cs[cs.length() - 1] == ' ' {
    return false
  }
  let words : Array[String] = []
  let cur = StringBuilder()
  for i = 0; i < cs.length(); i = i + 1 {
    let c = cs[i]
    if c == ' ' {
      let w = cur.to_string()
      if w.length() == 0 {
        return false
      }
      words.push(w)
      if words.length() >= 8 {
        return false
      }
      cur.reset()
      continue
    }
    if !(k15_is_ascii_alnum(c) || c == '.' || c == '_' || c == '-' || c == '/') {
      return false
    }
    cur.write_char(c)
  }
  let last_w = cur.to_string()
  if last_w.length() == 0 {
    return false
  }
  words.push(last_w)
  if words.length() < 2 || words.length() > 8 {
    return false
  }
  if !k15_is_goal_action_verb(words[0]) {
    return false
  }
  for w in words {
    if k15_word_has_bad_subtoken(w) {
      return false
    }
  }
  true
}

///|
fn k15_expect_goal_directive(
  value : Json,
  field : String,
  allow_legacy_v1_signed? : Bool = false,
) -> Result[String, @ramdisk.DreamscapeError] {
  match value {
    String(text) => {
      match @ramdisk.check_no_secrets(field, text) {
        Ok(_) => ()
        Err(_) =>
          return Err(AuthorizationDenied("secret-bearing K15 value rejected"))
      }
      if !k15_is_bounded_goal_directive(text, allow_legacy_v1_signed~) ||
        k15_looks_like_opaque_secret_word(text) {
        return Err(
          AuthorizationDenied(
            "invalid or unstructured K15 goal directive rejected",
          ),
        )
      }
      Ok(text)
    }
    _ => Err(AuthorizationDenied("K15 goal directive field expects string"))
  }
}

///|
fn k15_expect_path(
  value : Json,
  field : String,
) -> Result[String, @ramdisk.DreamscapeError] {
  match value {
    String(text) => {
      match @ramdisk.check_no_secrets(field, text) {
        Ok(_) => ()
        Err(_) =>
          return Err(AuthorizationDenied("secret-bearing K15 value rejected"))
      }
      if !k15_is_strict_path(text) || k15_looks_like_opaque_secret_word(text) {
        return Err(
          AuthorizationDenied("K15 path field violates strict bounded grammar"),
        )
      }
      Ok(text)
    }
    _ => Err(AuthorizationDenied("K15 path field expects string"))
  }
}

///|
fn k15_expect_enum(
  value : Json,
  field : String,
  allowed : Array[String],
) -> Result[String, @ramdisk.DreamscapeError] {
  match value {
    String(text) => {
      match @ramdisk.check_no_secrets(field, text) {
        Ok(_) => ()
        Err(_) =>
          return Err(AuthorizationDenied("secret-bearing K15 value rejected"))
      }
      for item in allowed {
        if text == item {
          return Ok(text)
        }
      }
      Err(AuthorizationDenied("K15 enum field value outside closed allowlist"))
    }
    _ => Err(AuthorizationDenied("K15 enum field expects string"))
  }
}

///|
fn k15_expect_opt_id(
  value : Json,
  field : String,
) -> Result[Unit, @ramdisk.DreamscapeError] {
  match value {
    Null => Ok(())
    String(_) =>
      match k15_expect_id(value, field) {
        Ok(_) => Ok(())
        Err(e) => Err(e)
      }
    _ => Err(AuthorizationDenied("K15 optional identifier expects string or null"))
  }
}

///|
fn k15_expect_id_array(
  value : Json,
  field : String,
) -> Result[Unit, @ramdisk.DreamscapeError] {
  let items = match k15_expect_array(value) {
    Ok(arr) => arr
    Err(e) => return Err(e)
  }
  for item in items {
    match k15_expect_id(item, field) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
  }
  Ok(())
}

///|
fn k15_expect_sha256_array(
  value : Json,
  field : String,
) -> Result[Unit, @ramdisk.DreamscapeError] {
  let items = match k15_expect_array(value) {
    Ok(arr) => arr
    Err(e) => return Err(e)
  }
  for item in items {
    match k15_expect_sha256(item, field) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
  }
  Ok(())
}

///|
fn k15_expect_migration_source_text(
  value : Json,
  field : String,
) -> Result[Unit, @ramdisk.DreamscapeError] {
  match value {
    String(text) =>
      match @ramdisk.check_no_secrets(field, text) {
        Ok(_) => Ok(())
        Err(_) =>
          Err(
            AuthorizationDenied(
              "secret-bearing migration source content rejected",
            ),
          )
      }
    _ => Err(AuthorizationDenied("K15 migration source content expects string"))
  }
}

///|
fn validate_k15_order_payload(
  value : Json,
) -> Result[Unit, @ramdisk.DreamscapeError] {
  let m = match
    k15_expect_object(
      value,
      ["order_id", "title", "source_path", "source_digest", "ruling_epoch"],
    ) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  guard k15_expect_id(m["order_id"], "order_id") is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 order_id"))
  }
  guard k15_expect_code(m["title"], "title") is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 order title"))
  }
  guard k15_expect_path(m["source_path"], "source_path") is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 order source_path"))
  }
  guard k15_expect_sha256(m["source_digest"], "source_digest") is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 order source_digest"))
  }
  guard k15_expect_int64_str(m["ruling_epoch"]) is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 order ruling_epoch"))
  }
  Ok(())
}

///|
fn validate_k15_ruling_payload(
  value : Json,
  numeric_i64 : Bool,
) -> Result[Unit, @ramdisk.DreamscapeError] {
  let m = match
    k15_expect_object(value, [
      "ruling_id",
      "title",
      "summary",
      "source_path",
      "source_digest",
      "supersedes_ruling_id",
      "token_prepare_threshold",
      "token_stop_threshold",
      "token_unit",
    ]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  guard k15_expect_int64_field(m["ruling_id"], numeric_i64) is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 ruling_id"))
  }
  guard k15_expect_code(m["title"], "title") is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 ruling title"))
  }
  guard k15_expect_code(m["summary"], "summary") is Ok(_) else {
    return Err(AuthorizationDenied("free-form prose rejected in K15 ruling summary"))
  }
  guard k15_expect_path(m["source_path"], "source_path") is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 ruling source_path"))
  }
  guard k15_expect_sha256(m["source_digest"], "source_digest") is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 ruling source_digest"))
  }
  guard k15_expect_int64_field(m["supersedes_ruling_id"], numeric_i64) is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 supersedes_ruling_id"))
  }
  guard k15_expect_int64_field(m["token_prepare_threshold"], numeric_i64)
    is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 token_prepare_threshold"))
  }
  guard k15_expect_int64_field(m["token_stop_threshold"], numeric_i64) is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 token_stop_threshold"))
  }
  guard k15_expect_enum(
      m["token_unit"],
      "token_unit",
      ["tokens", "ctx_tokens", "chars", "bytes", "items", ""],
    )
    is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 token_unit"))
  }
  Ok(())
}

///|
fn validate_k15_goal_record(
  value : Json,
  allow_legacy_v1_signed? : Bool = false,
) -> Result[Unit, @ramdisk.DreamscapeError] {
  let m = match
    k15_expect_object(value, [
      "goal_id",
      "title",
      "value",
      "lane",
      "next_step",
      "status",
      "disposition",
    ]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  guard k15_expect_id(m["goal_id"], "goal_id") is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 goal_id"))
  }
  guard k15_expect_code(m["title"], "title") is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 goal title"))
  }
  guard k15_expect_goal_directive(
      m["value"],
      "value",
      allow_legacy_v1_signed~,
    )
    is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 goal value"))
  }
  guard k15_expect_id(m["lane"], "lane") is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 goal lane"))
  }
  guard k15_expect_goal_directive(
      m["next_step"],
      "next_step",
      allow_legacy_v1_signed~,
    )
    is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 goal next_step"))
  }
  guard k15_expect_enum(
      m["status"],
      "status",
      ["open", "closed", "blocked", "paused", "active", "retired", "superseded"],
    )
    is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 goal status"))
  }
  guard k15_expect_enum(
      m["disposition"],
      "disposition",
      ["active", "deferred", "superseded", "done", "blocked", "archived"],
    )
    is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 goal disposition"))
  }
  Ok(())
}

///|
fn validate_k15_workstream_record(
  value : Json,
) -> Result[Unit, @ramdisk.DreamscapeError] {
  let m = match
    k15_expect_object(value, [
      "workstream_id",
      "name",
      "owner",
      "status",
      "pause_reason",
      "per_tick_check",
      "next_action",
      "standing_gate",
    ]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  guard k15_expect_id(m["workstream_id"], "workstream_id") is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 workstream_id"))
  }
  guard k15_expect_code(m["name"], "name") is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 workstream name"))
  }
  guard k15_expect_id(m["owner"], "owner") is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 workstream owner"))
  }
  guard k15_expect_enum(
      m["status"],
      "status",
      ["active", "paused", "blocked", "waiting_ruling", "closed", "superseded", "open"],
    )
    is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 workstream status"))
  }
  guard k15_expect_code(m["pause_reason"], "pause_reason", allow_empty=true)
    is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 workstream pause_reason"))
  }
  guard k15_expect_code(m["per_tick_check"], "per_tick_check", allow_empty=true)
    is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 workstream per_tick_check"))
  }
  guard k15_expect_code(m["next_action"], "next_action", allow_empty=true)
    is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 workstream next_action"))
  }
  guard k15_expect_bool(m["standing_gate"]) is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 workstream standing_gate"))
  }
  Ok(())
}

///|
fn validate_k15_owner_question(
  value : Json,
) -> Result[Unit, @ramdisk.DreamscapeError] {
  let m = match
    k15_expect_object(
      value,
      ["question_id", "prompt", "owner", "status", "resolution"],
    ) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  guard k15_expect_id(m["question_id"], "question_id") is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 question_id"))
  }
  guard k15_expect_code(m["prompt"], "prompt") is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 question prompt"))
  }
  guard k15_expect_id(m["owner"], "owner") is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 question owner"))
  }
  guard k15_expect_enum(
      m["status"],
      "status",
      ["open", "closed", "resolved", "deferred"],
    )
    is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 question status"))
  }
  guard k15_expect_code(m["resolution"], "resolution", allow_empty=true)
    is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 question resolution"))
  }
  Ok(())
}

///|
fn validate_k15_pane_observation(
  value : Json,
  numeric_i64 : Bool,
) -> Result[Unit, @ramdisk.DreamscapeError] {
  let m = match
    k15_expect_object(value, [
      "pane_id",
      "pane_alias",
      "model",
      "effort",
      "pending_input",
      "pending_summary",
      "observed_at_ms",
    ]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  guard k15_expect_id(m["pane_id"], "pane_id") is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 pane_id"))
  }
  guard k15_expect_id(m["pane_alias"], "pane_alias") is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 pane_alias"))
  }
  guard k15_expect_id(m["model"], "model") is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 pane model"))
  }
  guard k15_expect_enum(
      m["effort"],
      "effort",
      ["low", "medium", "high", "xhigh", "max", "default"],
    )
    is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 pane effort"))
  }
  guard k15_expect_bool(m["pending_input"]) is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 pane pending_input"))
  }
  guard k15_expect_code(
      m["pending_summary"],
      "pending_summary",
      allow_empty=true,
    )
    is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 pane pending_summary"))
  }
  guard k15_expect_int64_field(m["observed_at_ms"], numeric_i64) is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 pane observed_at_ms"))
  }
  Ok(())
}

///|
fn validate_k15_epoch_transfer(
  value : Json,
) -> Result[Unit, @ramdisk.DreamscapeError] {
  let m = match
    k15_expect_object(value, [
      "from_holder",
      "to_holder",
      "prev_epoch",
      "next_epoch",
      "verified_head",
      "snapshot_digest",
    ]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  guard k15_expect_id(m["from_holder"], "from_holder") is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 from_holder"))
  }
  guard k15_expect_id(m["to_holder"], "to_holder") is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 to_holder"))
  }
  guard k15_expect_int64_str(m["prev_epoch"]) is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 prev_epoch"))
  }
  guard k15_expect_int64_str(m["next_epoch"]) is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 next_epoch"))
  }
  guard k15_expect_int64_str(m["verified_head"]) is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 verified_head"))
  }
  guard k15_expect_sha256(m["snapshot_digest"], "snapshot_digest") is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 snapshot_digest"))
  }
  Ok(())
}

///|
fn validate_k15_event_kind(
  value : Json,
  allow_legacy_v1_signed? : Bool = false,
) -> Result[Unit, @ramdisk.DreamscapeError] {
  let items = match k15_expect_array(value) {
    Ok(arr) => arr
    Err(e) => return Err(e)
  }
  if items.length() < 2 {
    return Err(AuthorizationDenied("K15 event kind array malformed"))
  }
  let tag = match items[0] {
    String(s) => s
    _ => return Err(AuthorizationDenied("K15 event kind tag must be string"))
  }
  match tag {
    "OrderEvent" =>
      if items.length() != 2 {
        Err(AuthorizationDenied("OrderEvent expects 1 payload"))
      } else {
        validate_k15_order_payload(items[1])
      }
    "RulingEvent" =>
      if items.length() != 2 {
        Err(AuthorizationDenied("RulingEvent expects 1 payload"))
      } else {
        validate_k15_ruling_payload(items[1], false)
      }
    "GoalUpsertEvent" =>
      if items.length() != 2 {
        Err(AuthorizationDenied("GoalUpsertEvent expects 1 payload"))
      } else {
        validate_k15_goal_record(items[1], allow_legacy_v1_signed~)
      }
    "GoalCloseEvent" =>
      if items.length() != 3 {
        Err(AuthorizationDenied("GoalCloseEvent expects 2 payloads"))
      } else {
        guard k15_expect_id(items[1], "goal_id") is Ok(_) else {
          return Err(AuthorizationDenied("invalid GoalCloseEvent goal_id"))
        }
        guard k15_expect_enum(
            items[2],
            "disposition",
            ["active", "deferred", "superseded", "done", "blocked", "archived"],
          )
          is Ok(_) else {
          return Err(AuthorizationDenied("invalid GoalCloseEvent disposition"))
        }
        Ok(())
      }
    "WorkstreamUpsertEvent" =>
      if items.length() != 2 {
        Err(AuthorizationDenied("WorkstreamUpsertEvent expects 1 payload"))
      } else {
        validate_k15_workstream_record(items[1])
      }
    "OwnerQuestionUpsertEvent" =>
      if items.length() != 2 {
        Err(AuthorizationDenied("OwnerQuestionUpsertEvent expects 1 payload"))
      } else {
        validate_k15_owner_question(items[1])
      }
    "OwnerQuestionCloseEvent" =>
      if items.length() != 3 {
        Err(AuthorizationDenied("OwnerQuestionCloseEvent expects 2 payloads"))
      } else {
        guard k15_expect_id(items[1], "question_id") is Ok(_) else {
          return Err(AuthorizationDenied("invalid OwnerQuestionCloseEvent question_id"))
        }
        guard k15_expect_code(items[2], "resolution", allow_empty=true) is Ok(_) else {
          return Err(AuthorizationDenied("invalid OwnerQuestionCloseEvent resolution"))
        }
        Ok(())
      }
    "PaneObservationEvent" =>
      if items.length() != 2 {
        Err(AuthorizationDenied("PaneObservationEvent expects 1 payload"))
      } else {
        validate_k15_pane_observation(items[1], false)
      }
    "HandoffEpochTransferEvent" =>
      if items.length() != 2 {
        Err(AuthorizationDenied("HandoffEpochTransferEvent expects 1 payload"))
      } else {
        validate_k15_epoch_transfer(items[1])
      }
    "FactSupersedeEvent" =>
      if items.length() != 5 {
        Err(AuthorizationDenied("FactSupersedeEvent expects 4 payloads"))
      } else {
        guard k15_expect_id(items[1], "fact_id") is Ok(_) else {
          return Err(AuthorizationDenied("invalid FactSupersedeEvent old fact_id"))
        }
        guard k15_expect_id(items[2], "fact_id") is Ok(_) else {
          return Err(AuthorizationDenied("invalid FactSupersedeEvent new fact_id"))
        }
        guard k15_expect_int64_str(items[3]) is Ok(_) else {
          return Err(AuthorizationDenied("invalid FactSupersedeEvent old epoch"))
        }
        guard k15_expect_int64_str(items[4]) is Ok(_) else {
          return Err(AuthorizationDenied("invalid FactSupersedeEvent new epoch"))
        }
        Ok(())
      }
    _ => Err(AuthorizationDenied("unknown K15 event kind tag rejected"))
  }
}

///|
fn validate_k15_event(
  value : Json,
  allow_legacy_v1_signed? : Bool = false,
) -> Result[Unit, @ramdisk.DreamscapeError] {
  let m = match
    k15_expect_object(value, [
      "seq",
      "op_id",
      "prev_hash",
      "payload_digest",
      "event_hash",
      "timestamp_ms",
      "actor",
      "kind",
    ]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let seq = match k15_expect_int64_str(m["seq"]) {
    Ok(v) if v >= 1L => v
    _ => return Err(AuthorizationDenied("invalid K15 event seq"))
  }
  guard k15_expect_id(m["op_id"], "op_id") is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 event op_id"))
  }
  guard k15_expect_sha256(
      m["prev_hash"],
      "prev_hash",
      allow_genesis=seq == 1L,
    )
    is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 event prev_hash"))
  }
  guard k15_expect_sha256(m["payload_digest"], "payload_digest") is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 event payload_digest"))
  }
  guard k15_expect_sha256(m["event_hash"], "event_hash") is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 event event_hash"))
  }
  guard k15_expect_int64_str(m["timestamp_ms"]) is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 event timestamp_ms"))
  }
  guard k15_expect_id(m["actor"], "actor") is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 event actor"))
  }
  validate_k15_event_kind(m["kind"], allow_legacy_v1_signed~)
}

///|
fn validate_k15_handoff_input(
  value : Json,
  allow_legacy_v1_signed? : Bool = false,
) -> Result[Unit, @ramdisk.DreamscapeError] {
  let m = match
    k15_expect_object(value, ["workspace_id", "initial_holder", "events"]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  guard k15_expect_id(m["workspace_id"], "workspace_id") is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 handoff workspace_id"))
  }
  guard k15_expect_id(m["initial_holder"], "initial_holder") is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 handoff initial_holder"))
  }
  let events = match k15_expect_array(m["events"]) {
    Ok(arr) => arr
    Err(e) => return Err(e)
  }
  for ev in events {
    match validate_k15_event(ev, allow_legacy_v1_signed~) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
  }
  Ok(())
}

///|
fn validate_k15_durable_store(
  value : Json,
  allow_legacy_v1_signed? : Bool = false,
) -> Result[Unit, @ramdisk.DreamscapeError] {
  let m = match
    k15_expect_object(value, [
      "version",
      "workspace_id",
      "initial_holder",
      "authorized_holders",
      "head_seq",
      "head_hash",
      "events",
      "store_mac_hex",
    ]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let store_ver = match k15_expect_int_num(m["version"], min=1) {
    Ok(v) if v == 1 || v == 2 => v
    _ => return Err(AuthorizationDenied("invalid K15 durable store version"))
  }
  guard k15_expect_id(m["workspace_id"], "workspace_id") is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 durable store workspace_id"))
  }
  guard k15_expect_id(m["initial_holder"], "initial_holder") is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 durable store initial_holder"))
  }
  match k15_expect_id_array(m["authorized_holders"], "authorized_holders") {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let head_seq = match k15_expect_int64_str(m["head_seq"]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  guard k15_expect_sha256(
      m["head_hash"],
      "head_hash",
      allow_genesis=head_seq == 0L,
    )
    is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 durable store head_hash"))
  }
  let events = match k15_expect_array(m["events"]) {
    Ok(arr) => arr
    Err(e) => return Err(e)
  }
  let allow_v1 = allow_legacy_v1_signed && store_ver == 1
  for ev in events {
    match validate_k15_event(ev, allow_legacy_v1_signed=allow_v1) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
  }
  guard k15_expect_sha256(m["store_mac_hex"], "store_mac_hex") is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 durable store_mac_hex"))
  }
  Ok(())
}

///|
fn validate_k15_ontology_manifest(
  value : Json,
) -> Result[Unit, @ramdisk.DreamscapeError] {
  let m = match
    k15_expect_object(value, [
      "source_path",
      "source_rev",
      "tree_sha",
      "expected_sha256",
      "verified_signature_digest",
      "signer_id",
    ]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  guard k15_expect_path(m["source_path"], "source_path") is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 ontology source_path"))
  }
  guard k15_expect_git_or_sha256(m["source_rev"], "source_rev") is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 ontology source_rev"))
  }
  guard k15_expect_git_or_sha256(m["tree_sha"], "tree_sha") is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 ontology tree_sha"))
  }
  guard k15_expect_sha256(m["expected_sha256"], "expected_sha256") is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 ontology expected_sha256"))
  }
  guard k15_expect_sha256(
      m["verified_signature_digest"],
      "verified_signature_digest",
    )
    is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 ontology verified_signature_digest"))
  }
  guard k15_expect_id(m["signer_id"], "signer_id") is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 ontology signer_id"))
  }
  Ok(())
}

///|
fn validate_k15_legacy_source_input(
  value : Json,
) -> Result[Unit, @ramdisk.DreamscapeError] {
  let m = match
    k15_expect_object(value, [
      "goals_tsv_path",
      "goals_tsv_content",
      "workstreams_tsv_path",
      "workstreams_tsv_content",
      "rulings_md_path",
      "rulings_md_content",
      "provenance_json_path",
      "provenance_json_content",
      "ontology_yaml_path",
      "ontology_yaml_content",
      "ontology_manifest",
      "source_rev",
      "tree_sha",
      "superseded_rulings",
    ]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  guard k15_expect_path(m["goals_tsv_path"], "goals_tsv_path") is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 goals_tsv_path"))
  }
  match k15_expect_migration_source_text(m["goals_tsv_content"], "goals_tsv_content") {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  guard k15_expect_path(m["workstreams_tsv_path"], "workstreams_tsv_path")
    is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 workstreams_tsv_path"))
  }
  match
    k15_expect_migration_source_text(
      m["workstreams_tsv_content"],
      "workstreams_tsv_content",
    ) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  guard k15_expect_path(m["rulings_md_path"], "rulings_md_path") is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 rulings_md_path"))
  }
  match
    k15_expect_migration_source_text(m["rulings_md_content"], "rulings_md_content") {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  guard k15_expect_path(m["provenance_json_path"], "provenance_json_path")
    is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 provenance_json_path"))
  }
  match
    k15_expect_migration_source_text(
      m["provenance_json_content"],
      "provenance_json_content",
    ) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  guard k15_expect_path(m["ontology_yaml_path"], "ontology_yaml_path") is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 ontology_yaml_path"))
  }
  match
    k15_expect_migration_source_text(
      m["ontology_yaml_content"],
      "ontology_yaml_content",
    ) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  match validate_k15_ontology_manifest(m["ontology_manifest"]) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  guard k15_expect_git_or_sha256(m["source_rev"], "source_rev") is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 migration source_rev"))
  }
  guard k15_expect_git_or_sha256(m["tree_sha"], "tree_sha") is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 migration tree_sha"))
  }
  let pairs = match k15_expect_array(m["superseded_rulings"]) {
    Ok(arr) => arr
    Err(e) => return Err(e)
  }
  for pair_v in pairs {
    let pair = match k15_expect_array(pair_v) {
      Ok(arr) => arr
      Err(e) => return Err(e)
    }
    if pair.length() != 2 {
      return Err(
        AuthorizationDenied("K15 superseded_rulings entry must be 2-tuple"),
      )
    }
    guard k15_expect_id(pair[0], "superseded_rulings") is Ok(_) else {
      return Err(AuthorizationDenied("invalid K15 superseded_rulings item"))
    }
    guard k15_expect_id(pair[1], "superseded_rulings") is Ok(_) else {
      return Err(AuthorizationDenied("invalid K15 superseded_rulings target"))
    }
  }
  Ok(())
}

///|
fn validate_k15_handoff_row(
  value : Json,
  allow_legacy_v1_signed? : Bool = false,
) -> Result[Unit, @ramdisk.DreamscapeError] {
  match value {
    Object(m) =>
      if m.contains("goal_id") {
        validate_k15_goal_record(value, allow_legacy_v1_signed~)
      } else if m.contains("workstream_id") {
        validate_k15_workstream_record(value)
      } else if m.contains("question_id") {
        validate_k15_owner_question(value)
      } else if m.contains("ruling_id") {
        validate_k15_ruling_payload(value, true)
      } else if m.contains("pane_id") {
        validate_k15_pane_observation(value, true)
      } else {
        Err(
          AuthorizationDenied(
            "K15 handoff row does not match any closed row schema",
          ),
        )
      }
    _ => Err(AuthorizationDenied("K15 handoff row expects JSON object"))
  }
}

///|
fn validate_k15_handoff_manifest(
  value : Json,
) -> Result[Unit, @ramdisk.DreamscapeError] {
  let m = match
    k15_expect_object(value, [
      "pinned_head",
      "head_hash",
      "holder",
      "holder_epoch",
      "ruling_cursor",
      "newest_ruling_id",
      "total_rows",
      "total_pages",
      "page_digests",
      "snapshot_digest",
      "completeness_digest",
    ]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let pinned_head = match k15_expect_int64_str(m["pinned_head"]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  guard k15_expect_sha256(
      m["head_hash"],
      "head_hash",
      allow_genesis=pinned_head == 0L,
    )
    is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 manifest head_hash"))
  }
  guard k15_expect_id(m["holder"], "holder") is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 manifest holder"))
  }
  guard k15_expect_int64_str(m["holder_epoch"]) is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 manifest holder_epoch"))
  }
  guard k15_expect_int64_str(m["ruling_cursor"]) is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 manifest ruling_cursor"))
  }
  guard k15_expect_int64_str(m["newest_ruling_id"]) is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 manifest newest_ruling_id"))
  }
  guard k15_expect_int_num(m["total_rows"]) is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 manifest total_rows"))
  }
  guard k15_expect_int_num(m["total_pages"], min=1) is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 manifest total_pages"))
  }
  match k15_expect_sha256_array(m["page_digests"], "page_digests") {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  guard k15_expect_sha256(m["snapshot_digest"], "snapshot_digest") is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 manifest snapshot_digest"))
  }
  guard k15_expect_sha256(m["completeness_digest"], "completeness_digest")
    is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 manifest completeness_digest"))
  }
  Ok(())
}

///|
fn validate_k15_handoff_report(
  value : Json,
  allow_legacy_v1_signed? : Bool = false,
) -> Result[Unit, @ramdisk.DreamscapeError] {
  let m = match
    k15_expect_object(value, [
      "workspace",
      "durable_anchor_head_seq",
      "durable_anchor_head_hash",
      "active_holder",
      "manifest",
      "pages",
    ]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  guard k15_expect_id(m["workspace"], "workspace") is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 handoff workspace"))
  }
  let anchor_seq = match k15_expect_int64_num(m["durable_anchor_head_seq"]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  guard k15_expect_sha256(
      m["durable_anchor_head_hash"],
      "durable_anchor_head_hash",
      allow_genesis=anchor_seq == 0L,
    )
    is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 durable_anchor_head_hash"))
  }
  guard k15_expect_id(m["active_holder"], "active_holder") is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 handoff active_holder"))
  }
  match validate_k15_handoff_manifest(m["manifest"]) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let pages = match k15_expect_array(m["pages"]) {
    Ok(arr) => arr
    Err(e) => return Err(e)
  }
  for page_v in pages {
    let pm = match
      k15_expect_object(page_v, [
        "page_index",
        "page_digest",
        "used_tokens",
        "oversized_single_row",
        "rows",
      ]) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    guard k15_expect_int_num(pm["page_index"]) is Ok(_) else {
      return Err(AuthorizationDenied("invalid K15 page_index"))
    }
    guard k15_expect_sha256(pm["page_digest"], "page_digest") is Ok(_) else {
      return Err(AuthorizationDenied("invalid K15 page_digest"))
    }
    guard k15_expect_int_num(pm["used_tokens"]) is Ok(_) else {
      return Err(AuthorizationDenied("invalid K15 used_tokens"))
    }
    guard k15_expect_bool(pm["oversized_single_row"]) is Ok(_) else {
      return Err(AuthorizationDenied("invalid K15 oversized_single_row"))
    }
    let rows = match k15_expect_array(pm["rows"]) {
      Ok(arr) => arr
      Err(e) => return Err(e)
    }
    for row in rows {
      match validate_k15_handoff_row(row, allow_legacy_v1_signed~) {
        Ok(_) => ()
        Err(e) => return Err(e)
      }
    }
  }
  Ok(())
}

///|
fn validate_k15_settled_program_entry(
  value : Json,
) -> Result[Unit, @ramdisk.DreamscapeError] {
  let m = match
    k15_expect_object(value, [
      "program_id",
      "key_ids",
      "manifest_id",
      "contract_instance",
      "tx_hash",
      "proof_artifact_id",
      "readback_receipt_id",
      "settlement_receipt_id",
      "oracle_verdict",
      "oracle_receipt_id",
      "linked_goals",
      "tree_sha",
      "event_head",
      "settled_at_seq",
    ]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  guard k15_expect_id(m["program_id"], "program_id") is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 settled program_id"))
  }
  match k15_expect_id_array(m["key_ids"], "key_ids") {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  guard k15_expect_id(m["manifest_id"], "manifest_id", allow_empty=true)
    is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 settled manifest_id"))
  }
  guard k15_expect_id(
      m["contract_instance"],
      "contract_instance",
      allow_empty=true,
    )
    is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 settled contract_instance"))
  }
  guard k15_expect_git_or_sha256(m["tx_hash"], "tx_hash", allow_empty=true)
    is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 settled tx_hash"))
  }
  guard k15_expect_id(
      m["proof_artifact_id"],
      "proof_artifact_id",
      allow_empty=true,
    )
    is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 settled proof_artifact_id"))
  }
  guard k15_expect_id(
      m["readback_receipt_id"],
      "readback_receipt_id",
      allow_empty=true,
    )
    is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 settled readback_receipt_id"))
  }
  guard k15_expect_id(
      m["settlement_receipt_id"],
      "settlement_receipt_id",
      allow_empty=true,
    )
    is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 settled settlement_receipt_id"))
  }
  guard k15_expect_enum(
      m["oracle_verdict"],
      "oracle_verdict",
      ["GREEN", "RED", "YELLOW", "UNKNOWN", "PENDING", "PASS", "FAIL", "BLOCKED", ""],
    )
    is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 settled oracle_verdict"))
  }
  guard k15_expect_id(
      m["oracle_receipt_id"],
      "oracle_receipt_id",
      allow_empty=true,
    )
    is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 settled oracle_receipt_id"))
  }
  match k15_expect_id_array(m["linked_goals"], "linked_goals") {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  guard k15_expect_git_or_sha256(m["tree_sha"], "tree_sha") is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 settled tree_sha"))
  }
  guard k15_expect_id(m["event_head"], "event_head", allow_empty=true) is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 settled event_head"))
  }
  guard k15_expect_int64_str(m["settled_at_seq"]) is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 settled_at_seq"))
  }
  Ok(())
}

///|
fn validate_k15_excluded_program_entry(
  value : Json,
) -> Result[Unit, @ramdisk.DreamscapeError] {
  let m = match
    k15_expect_object(value, [
      "program_id",
      "reason",
      "latest_verdict",
      "latest_receipt_id",
      "latest_seq",
    ]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  guard k15_expect_id(m["program_id"], "program_id") is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 excluded program_id"))
  }
  guard k15_expect_code(m["reason"], "reason") is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 excluded reason"))
  }
  guard k15_expect_enum(
      m["latest_verdict"],
      "latest_verdict",
      ["GREEN", "RED", "YELLOW", "UNKNOWN", "PENDING", "PASS", "FAIL", "BLOCKED", ""],
    )
    is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 excluded latest_verdict"))
  }
  guard k15_expect_id(
      m["latest_receipt_id"],
      "latest_receipt_id",
      allow_empty=true,
    )
    is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 excluded latest_receipt_id"))
  }
  guard k15_expect_int64_str(m["latest_seq"]) is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 excluded latest_seq"))
  }
  Ok(())
}

///|
fn validate_k15_settled_report(
  value : Json,
) -> Result[Unit, @ramdisk.DreamscapeError] {
  let m = match
    k15_expect_object(value, [
      "workspace_id",
      "tree_sha",
      "event_head",
      "event_seq",
      "settled_count",
      "settled_programs",
      "excluded_programs",
      "oracle_verdict",
      "oracle_receipt_id",
      "oracle_modules_green",
      "oracle_modules_total",
      "projection_fresh",
      "report_digest",
    ]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  guard k15_expect_id(m["workspace_id"], "workspace_id") is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 settled workspace_id"))
  }
  guard k15_expect_git_or_sha256(m["tree_sha"], "tree_sha") is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 settled tree_sha"))
  }
  guard k15_expect_id(m["event_head"], "event_head", allow_empty=true) is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 settled event_head"))
  }
  guard k15_expect_int64_str(m["event_seq"]) is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 settled event_seq"))
  }
  guard k15_expect_int_num(m["settled_count"]) is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 settled_count"))
  }
  let settled_arr = match k15_expect_array(m["settled_programs"]) {
    Ok(arr) => arr
    Err(e) => return Err(e)
  }
  for item in settled_arr {
    match validate_k15_settled_program_entry(item) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
  }
  let excluded_arr = match k15_expect_array(m["excluded_programs"]) {
    Ok(arr) => arr
    Err(e) => return Err(e)
  }
  for item in excluded_arr {
    match validate_k15_excluded_program_entry(item) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
  }
  guard k15_expect_enum(
      m["oracle_verdict"],
      "oracle_verdict",
      ["GREEN", "RED", "YELLOW", "UNKNOWN", "PENDING", "PASS", "FAIL", "BLOCKED", ""],
    )
    is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 settled oracle_verdict"))
  }
  guard k15_expect_id(
      m["oracle_receipt_id"],
      "oracle_receipt_id",
      allow_empty=true,
    )
    is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 settled oracle_receipt_id"))
  }
  guard k15_expect_int_num(m["oracle_modules_green"]) is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 oracle_modules_green"))
  }
  guard k15_expect_int_num(m["oracle_modules_total"]) is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 oracle_modules_total"))
  }
  guard k15_expect_bool(m["projection_fresh"]) is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 projection_fresh"))
  }
  guard k15_expect_sha256(m["report_digest"], "report_digest") is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 report_digest"))
  }
  Ok(())
}

///|
fn validate_k15_migration_report(
  value : Json,
) -> Result[Unit, @ramdisk.DreamscapeError] {
  let m = match
    k15_expect_object(value, [
      "workspace",
      "tree_sha",
      "source_rev",
      "preview_only",
      "source_bindings",
      "staged_events",
      "conflicts",
      "blocking_conflict_count",
      "superseded_ids",
      "ontology_version",
      "ontology_digest",
      "manifest_digest",
    ]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  guard k15_expect_id(m["workspace"], "workspace") is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 migration workspace"))
  }
  guard k15_expect_git_or_sha256(m["tree_sha"], "tree_sha") is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 migration tree_sha"))
  }
  guard k15_expect_git_or_sha256(m["source_rev"], "source_rev") is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 migration source_rev"))
  }
  guard k15_expect_bool(m["preview_only"]) is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 migration preview_only"))
  }
  let bindings = match k15_expect_array(m["source_bindings"]) {
    Ok(arr) => arr
    Err(e) => return Err(e)
  }
  for b_v in bindings {
    let bm = match
      k15_expect_object(b_v, [
        "source_kind",
        "source_path",
        "source_rev",
        "content_sha256",
        "record_count",
      ]) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    guard k15_expect_enum(
        bm["source_kind"],
        "source_kind",
        ["GOALS_TSV", "ONTOLOGY_YAML", "PROVENANCE_JSON", "RULINGS_MD", "WORKSTREAMS_TSV"],
      )
      is Ok(_) else {
      return Err(AuthorizationDenied("invalid K15 source_binding source_kind"))
    }
    guard k15_expect_path(bm["source_path"], "source_path") is Ok(_) else {
      return Err(AuthorizationDenied("invalid K15 source_binding source_path"))
    }
    guard k15_expect_git_or_sha256(bm["source_rev"], "source_rev") is Ok(_) else {
      return Err(AuthorizationDenied("invalid K15 source_binding source_rev"))
    }
    guard k15_expect_sha256(bm["content_sha256"], "content_sha256") is Ok(_) else {
      return Err(AuthorizationDenied("invalid K15 source_binding content_sha256"))
    }
    guard k15_expect_int_num(bm["record_count"]) is Ok(_) else {
      return Err(AuthorizationDenied("invalid K15 source_binding record_count"))
    }
  }
  let staged = match k15_expect_array(m["staged_events"]) {
    Ok(arr) => arr
    Err(e) => return Err(e)
  }
  for s_v in staged {
    // `superseded_by : String?` is omitted by `#derive(ToJson)` when `None`, or
    // serialized as `String`/`Null` when present. Enforce the exact closed key set!
    let sm = match s_v {
      Object(fields) => {
        for key, _ in fields {
          match @ramdisk.check_no_secrets("field_name", key) {
            Ok(_) => ()
            Err(_) =>
              return Err(AuthorizationDenied("secret-bearing K15 key rejected"))
          }
        }
        let has_sup = fields.contains("superseded_by")
        let expected_len = if has_sup { 11 } else { 10 }
        if fields.length() != expected_len {
          return Err(
            AuthorizationDenied(
              "K15 staged event does not match closed per-object schema",
            ),
          )
        }
        for req in [
          "event_id",
          "kind",
          "item_id",
          "summary",
          "state",
          "source_path",
          "source_rev",
          "source_sha256",
          "payload_sha256",
          "active",
        ] {
          if !fields.contains(req) {
            return Err(
              AuthorizationDenied(
                "K15 staged event missing required field in closed schema",
              ),
            )
          }
        }
        fields
      }
      _ =>
        return Err(
          AuthorizationDenied("K15 staged event schema expects JSON object"),
        )
    }
    guard k15_expect_id(sm["event_id"], "event_id") is Ok(_) else {
      return Err(AuthorizationDenied("invalid K15 staged event_id"))
    }
    guard k15_expect_enum(
        sm["kind"],
        "kind",
        ["ruling", "goal", "workstream", "graph_provenance", "ontology"],
      )
      is Ok(_) else {
      return Err(AuthorizationDenied("invalid K15 staged kind"))
    }
    guard k15_expect_id(sm["item_id"], "item_id") is Ok(_) else {
      return Err(AuthorizationDenied("invalid K15 staged item_id"))
    }
    guard k15_expect_code(sm["summary"], "summary") is Ok(_) else {
      return Err(AuthorizationDenied("free-form prose rejected in K15 staged summary"))
    }
    guard k15_expect_code(sm["state"], "state") is Ok(_) else {
      return Err(AuthorizationDenied("invalid K15 staged state"))
    }
    guard k15_expect_path(sm["source_path"], "source_path") is Ok(_) else {
      return Err(AuthorizationDenied("invalid K15 staged source_path"))
    }
    guard k15_expect_git_or_sha256(sm["source_rev"], "source_rev") is Ok(_) else {
      return Err(AuthorizationDenied("invalid K15 staged source_rev"))
    }
    guard k15_expect_sha256(sm["source_sha256"], "source_sha256") is Ok(_) else {
      return Err(AuthorizationDenied("invalid K15 staged source_sha256"))
    }
    guard k15_expect_sha256(sm["payload_sha256"], "payload_sha256") is Ok(_) else {
      return Err(AuthorizationDenied("invalid K15 staged payload_sha256"))
    }
    match sm.get("superseded_by") {
      Some(sup_v) =>
        match k15_expect_opt_id(sup_v, "superseded_by") {
          Ok(_) => ()
          Err(e) => return Err(e)
        }
      None => ()
    }
    guard k15_expect_bool(sm["active"]) is Ok(_) else {
      return Err(AuthorizationDenied("invalid K15 staged active"))
    }
  }
  let conflicts = match k15_expect_array(m["conflicts"]) {
    Ok(arr) => arr
    Err(e) => return Err(e)
  }
  for c_v in conflicts {
    let cm = match
      k15_expect_object(c_v, ["item_id", "source_path", "reason", "blocking"]) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    guard k15_expect_id(cm["item_id"], "item_id") is Ok(_) else {
      return Err(AuthorizationDenied("invalid K15 conflict item_id"))
    }
    guard k15_expect_path(cm["source_path"], "source_path") is Ok(_) else {
      return Err(AuthorizationDenied("invalid K15 conflict source_path"))
    }
    guard k15_expect_code(cm["reason"], "reason") is Ok(_) else {
      return Err(AuthorizationDenied("invalid K15 conflict reason"))
    }
    guard k15_expect_bool(cm["blocking"]) is Ok(_) else {
      return Err(AuthorizationDenied("invalid K15 conflict blocking"))
    }
  }
  guard k15_expect_int_num(m["blocking_conflict_count"]) is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 blocking_conflict_count"))
  }
  match k15_expect_id_array(m["superseded_ids"], "superseded_ids") {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  guard k15_expect_id(m["ontology_version"], "ontology_version") is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 ontology_version"))
  }
  guard k15_expect_sha256(m["ontology_digest"], "ontology_digest") is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 ontology_digest"))
  }
  guard k15_expect_sha256(m["manifest_digest"], "manifest_digest") is Ok(_) else {
    return Err(AuthorizationDenied("invalid K15 manifest_digest"))
  }
  Ok(())
}

///|
fn validate_k15_envelope(
  value : Json,
  allow_legacy_v1_signed? : Bool = false,
) -> Result[Unit, @ramdisk.DreamscapeError] {
  let m = match k15_expect_object(value, ["ok", "command", "report"]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  guard k15_expect_bool(m["ok"]) is Ok(true) else {
    return Err(AuthorizationDenied("invalid K15 envelope ok flag"))
  }
  let cmd = match
    k15_expect_enum(
      m["command"],
      "command",
      ["context handoff", "kg settled", "k15 migrate"],
    ) {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  match cmd {
    "context handoff" =>
      validate_k15_handoff_report(m["report"], allow_legacy_v1_signed~)
    "kg settled" => validate_k15_settled_report(m["report"])
    "k15 migrate" => validate_k15_migration_report(m["report"])
    _ => Err(AuthorizationDenied("unallowlisted K15 command label rejected"))
  }
}

///|
enum K15InputSchema {
  K15LegacySourceSchema
}

///|
/// Recursive zero-secret screening for non-ledger structured JSON inputs (e.g. `kg ingest`,
/// which validates its own closed KG schema separately).
fn check_no_secrets_json(
  value : Json,
  field : String,
) -> Result[Unit, @ramdisk.DreamscapeError] {
  if @ramdisk.check_no_secrets(field, "") is Err(_) {
    return Err(AuthorizationDenied("secret-bearing field rejected"))
  }
  match value {
    String(text) =>
      match @ramdisk.check_no_secrets(field, text) {
        Ok(_) => Ok(())
        Err(_) => Err(AuthorizationDenied("secret-bearing value rejected"))
      }
    Object(fields) => {
      for key, child in fields {
        match @ramdisk.check_no_secrets("field_name", key) {
          Ok(_) => ()
          Err(_) => return Err(AuthorizationDenied("secret-bearing key rejected"))
        }
        match check_no_secrets_json(child, key) {
          Ok(_) => ()
          Err(e) => return Err(e)
        }
      }
      Ok(())
    }
    Array(items) => {
      for child in items {
        match check_no_secrets_json(child, field) {
          Ok(_) => ()
          Err(e) => return Err(e)
        }
      }
      Ok(())
    }
    Number(_, ..) | True | False | Null => Ok(())
  }
}

///|
/// Bounded strict read for K15 JSON inputs: rejects symlinks and oversized files
/// (never truncating silently) and returns fixed diagnostics without echoing paths (`Sol Med #9`).
fn read_k15_bounded_text(path : String) -> Result[String, @ramdisk.DreamscapeError] {
  if @ramdisk.is_symlink(path) || !@ramdisk.is_file(path) {
    return Err(StorageError("K15 input file unavailable"))
  }
  let sz = @ramdisk.file_size(path)
  if sz < 0L {
    return Err(StorageError("failed to stat K15 input"))
  }
  if sz > MAX_K15_INPUT_BYTES.to_int64() {
    return Err(CapacityExceeded("K15 input exceeds maximum allowed size"))
  }
  match @ramdisk.read_file_text(path, max_bytes=MAX_K15_INPUT_BYTES + 1) {
    Ok(value) =>
      if @ramdisk.str_to_utf8(value).length() > MAX_K15_INPUT_BYTES {
        Err(CapacityExceeded("K15 input exceeds maximum allowed size"))
      } else {
        Ok(value)
      }
    Err(_) => Err(StorageError("failed to read K15 input"))
  }
}

///|
fn[T : @json.FromJson] read_k15_input(
  path : String,
  schema : K15InputSchema,
) -> Result[T, @ramdisk.DreamscapeError] {
  let source = match read_k15_bounded_text(path) {
    Ok(value) => value
    Err(e) => return Err(e)
  }
  let value = try @json.parse(source, reject_duplicate_keys=true) catch {
    _ => return Err(InvalidInput("invalid K15 input JSON"))
  }
  let schema_res = match schema {
    K15LegacySourceSchema => validate_k15_legacy_source_input(value)
  }
  match schema_res {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  try Ok(@json.from_json(value)) catch {
    _ => Err(InvalidInput("K15 input does not match its schema"))
  }
}

///|
fn load_verified_k15_durable_store(
  workspace : String,
) -> Result[(K15DurableEventStore, @ramdisk.K15MaterializedViews), @ramdisk.DreamscapeError] {
  let store_path = workspace_k15_event_store_path(workspace)
  if @ramdisk.is_symlink(store_path) || !@ramdisk.is_file(store_path) {
    return Err(
      StorageError(
        "no registered durable K15 event store for workspace '" + workspace + "'",
      ),
    )
  }
  // Parse bounded JSON (duplicate-key rejection + secret screening) and decode
  // BEFORE closed-schema enforcement so owner MAC + event hash chain authenticate
  // the store FIRST (`Sol Confirm5 M9`).
  let source = match read_k15_bounded_text(store_path) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let value = try @json.parse(source, reject_duplicate_keys=true) catch {
    _ => return Err(InvalidInput("invalid K15 input JSON"))
  }
  match check_no_secrets_json(value, "k15_durable_store") {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let store : K15DurableEventStore = try @json.from_json(value) catch {
    _ => return Err(InvalidInput("K15 input does not match its schema"))
  }
  if store.version != 1 && store.version != 2 {
    return Err(AuthorizationDenied("invalid K15 durable store version"))
  }
  if store.workspace_id != workspace || store.initial_holder.length() == 0 {
    return Err(WorkspaceScopeError("durable K15 event store workspace mismatch"))
  }
  let key = match load_owner_signing_key_existing() {
    Ok(k) => k
    Err(_) => return Err(AuthorizationDenied("missing K15 store verification key"))
  }
  let expected_mac = k15_store_mac_hex(
    key,
    store.workspace_id,
    store.initial_holder,
    store.authorized_holders,
    store.head_seq,
    store.head_hash,
    store.events,
    version=store.version,
  )
  if !@ramdisk.constant_time_eq_str(expected_mac, store.store_mac_hex) {
    return Err(
      AuthorizationDenied("durable K15 event store MAC verification failed"),
    )
  }
  let views = match @ramdisk.replay_k15_views(store.events, store.initial_holder) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if views.head_seq != store.head_seq ||
    !@ramdisk.constant_time_eq_str(views.head_hash, store.head_hash) {
    return Err(
      CorruptStorage("durable K15 event store head does not match replayed log"),
    )
  }
  match
    k15_verify_holder_authority(
      store.initial_holder,
      store.authorized_holders,
      store.events,
      views.holder,
    ) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match
    validate_k15_durable_store(
      value,
      allow_legacy_v1_signed=store.version == 1,
    ) {
    Err(e) => Err(e)
    Ok(_) => Ok((store, views))
  }
}

///|
fn k15_output(
  action : String,
  report : Json,
  allow_legacy_v1_signed? : Bool = false,
) -> Result[String, @ramdisk.DreamscapeError] {
  let envelope : Json = {
    "ok": Json::boolean(true),
    "command": Json::string(action),
    "report": report,
  }
  match validate_k15_envelope(envelope, allow_legacy_v1_signed~) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  Ok(@ramdisk.json_kv_obj([
    ("ok", "true"),
    ("command", @ramdisk.json_quote(action)),
    ("report", report.stringify()),
  ]))
}

///|
fn build_cli_handoff(
  workspace : String,
  input_path : String,
  cursor : Int64,
  budget : Int,
) -> Result[String, @ramdisk.DreamscapeError] {
  // If caller supplied --input FILE, perform bounded parse, secret screen, and
  // closed structural shape check BEFORE loading the durable store, then enforce
  // strict v2 vs authenticated-v1 goal rules against the verified store anchor.
  let caller_input_json_opt : (Json, K15HandoffInput)? = if input_path.length() >
    0 {
    let source = match read_k15_bounded_text(input_path) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let val = try @json.parse(source, reject_duplicate_keys=true) catch {
      _ => return Err(InvalidInput("invalid K15 input JSON"))
    }
    match check_no_secrets_json(val, "k15_handoff_input") {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
    match validate_k15_handoff_input(val, allow_legacy_v1_signed=true) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
    let parsed : K15HandoffInput = try @json.from_json(val) catch {
      _ => return Err(InvalidInput("K15 input does not match its schema"))
    }
    Some((val, parsed))
  } else {
    None
  }
  // Anchor strictly to the registered durable event store under `state_dir` (`Sol High #12`).
  let (store, views) = match load_verified_k15_durable_store(workspace) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let allow_v1 = store.version == 1
  match caller_input_json_opt {
    Some((input_json, input)) => {
      // Enforce strict space-free goal codes whenever the anchored durable store is v2
      if !allow_v1 {
        match validate_k15_handoff_input(input_json, allow_legacy_v1_signed=false) {
          Ok(_) => ()
          Err(e) => return Err(e)
        }
      }
      if input.workspace_id != workspace || input.initial_holder != store.initial_holder {
        return Err(
          WorkspaceScopeError(
            "handoff input does not match registered durable event store workspace or initial holder",
          ),
        )
      }
      let input_views = match @ramdisk.replay_k15_views(input.events, input.initial_holder) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      if input.events.length() != store.events.length() ||
        input_views.head_seq != views.head_seq ||
        !@ramdisk.constant_time_eq_str(input_views.head_hash, views.head_hash) ||
        !@ramdisk.constant_time_eq_str(
          k15_events_digest(input.events),
          k15_events_digest(store.events),
        ) {
        return Err(
          StaleGeneration(
            "unanchored or stale handoff input does not match registered durable K15 event store head",
          ),
        )
      }
    }
    None => ()
  }
  let log : @ramdisk.K15EventLog = {
    ..@ramdisk.K15EventLog::new(store.initial_holder),
    head_seq: views.head_seq,
    head_hash: views.head_hash,
    holder: views.holder,
    holder_epoch: views.holder_epoch,
    events: store.events,
  }
  let snapshot = match @ramdisk.build_k15_handoff_snapshot(log, views.head_seq, cursor, budget, "") {
    Ok(value) => value
    Err(e) => return Err(e)
  }
  let pages = snapshot.pages.map(page => @ramdisk.json_kv_obj([
    ("page_index", page.page_index.to_string()),
    ("page_digest", @ramdisk.json_quote(page.page_digest)),
    ("used_tokens", page.used_tokens.to_string()),
    ("oversized_single_row", bool_json(page.oversized_single_row)),
    ("rows", json_raw_array(page.rows.map(row => row.canonical_json))),
  ]))
  let report = @ramdisk.json_kv_obj([
    ("workspace", @ramdisk.json_quote(workspace)),
    ("durable_anchor_head_seq", views.head_seq.to_string()),
    ("durable_anchor_head_hash", @ramdisk.json_quote(views.head_hash)),
    ("active_holder", @ramdisk.json_quote(views.holder)),
    ("manifest", @json.to_json(snapshot.manifest).stringify()),
    ("pages", json_raw_array(pages)),
  ])
  let value = try @json.parse(report, reject_duplicate_keys=true) catch {
    _ => return Err(CorruptStorage("handoff report has invalid JSON"))
  }
  k15_output("context handoff", value, allow_legacy_v1_signed=allow_v1)
}

///|
fn query_cli_settled(
  workspace : String,
  tree : String,
  head : String,
) -> Result[String, @ramdisk.DreamscapeError] {
  let db = match @ramdisk.sql_open(workspace_kg_db_path(workspace), read_only=true) {
    Ok(value) => value
    Err(e) => return Err(e)
  }
  defer db.close()
  // Hold the head and lineage reads on a single committed snapshot.
  match db.exec("BEGIN") {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let report = match @ramdisk.query_settled_programs(db, workspace, tree, head) {
    Ok(value) => value
    Err(e) => return Err(e)
  }
  match db.exec("COMMIT") {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  k15_output("kg settled", @json.to_json(report))
}

///|
fn build_cli_migration(
  workspace : String,
  path : String,
) -> Result[String, @ramdisk.DreamscapeError] {
  let input : @ramdisk.K15LegacySourceInput = match
    read_k15_input(path, K15LegacySourceSchema) {
    Ok(value) => value
    Err(e) => return Err(e)
  }
  let preview = match @ramdisk.build_k15_migration_preview(workspace, input) {
    Ok(value) => value
    Err(e) => return Err(e)
  }
  let value : Json = {
    "workspace": @json.to_json(preview.workspace_id),
    "tree_sha": @json.to_json(preview.tree_sha),
    "source_rev": @json.to_json(preview.source_rev),
    "preview_only": @json.to_json(preview.preview_only),
    "source_bindings": @json.to_json(preview.source_bindings),
    "staged_events": @json.to_json(preview.staged_events),
    "conflicts": @json.to_json(preview.conflicts),
    "blocking_conflict_count": @json.to_json(preview.blocking_conflict_count),
    "superseded_ids": @json.to_json(preview.superseded_ids),
    "ontology_version": @json.to_json(preview.ontology_version),
    "ontology_digest": @json.to_json(preview.ontology_digest),
    "manifest_digest": @json.to_json(preview.manifest_digest),
  }
  k15_output("k15 migrate", value)
}

///|
fn k15_cli_result(result : Result[String, @ramdisk.DreamscapeError]) -> CliOutput {
  match result {
    Ok(output) => cli_ok(output)
    Err(err) => cli_err(err, true)
  }
}

// ============================================================================
// Top-Level Command Router & Entrypoint
// ============================================================================

///|
fn dispatch_command(cmd : CliCommand) -> CliOutput {
  match cmd {
    Status(json~, mount~) => handle_status(mount, json)
    Setup(size_gib~, mount~, dry_run~, register_mount~, owner_ack~, json~) =>
      handle_setup(size_gib, mount, dry_run, register_mount, owner_ack, json)
    Resize(size_gib~, mount~, json~) =>
      handle_resize(size_gib, mount, json)
    Stage(origin~, dest~, json~) => handle_stage(origin, dest, json)
    Diff(workspace~, json~) => handle_diff(workspace, json)
    Flush(workspace~, delete_manifest~, owner_ack~, lease~, observed_tokens~, json~) =>
      handle_flush(
        workspace,
        delete_manifest,
        owner_ack,
        lease,
        observed_tokens,
        json,
      )
    Worktree(subcmd) => handle_worktree(subcmd)
    Checkpoint(workspace~, keep~, json~) =>
      handle_checkpoint(workspace, keep, json)
    Purge(caches~, confirm~, owner_ack~, lease~, observed_tokens~, mount~, json~) =>
      handle_purge(
        caches,
        confirm,
        owner_ack,
        lease,
        observed_tokens,
        mount,
        json,
      )
    Teardown(mount~, accept_loss~, json~) =>
      handle_teardown(mount, accept_loss, json)
    RenderUnits(out_dir~, mount~, size_gib~, json~) =>
      handle_render_units(out_dir, mount, size_gib, json)
    Link(target~, unlink~, mount~, json~) =>
      handle_link(target, unlink, mount, json)
    ContextPin(workspace~, record_id~, title~, body~, owner_ack~, json~) =>
      handle_context_pin(workspace, record_id, title, body, owner_ack, json)
    ContextHydrate(workspace~, mount~, json~) =>
      handle_context_hydrate(workspace, mount, json)
    ContextRecall(
      workspace~,
      budget~,
      query~,
      issue_lease~,
      session_id~,
      client_profile~,
      json~
    ) =>
      handle_context_recall(
        workspace,
        budget,
        query,
        issue_lease,
        session_id,
        client_profile,
        json,
      )
    ContextFence(
      workspace~,
      session_id~,
      event~,
      checkpoint_path~,
      checkpoint_digest~,
      json~
    ) =>
      handle_context_fence(
        workspace,
        session_id,
        event,
        checkpoint_path,
        checkpoint_digest,
        json,
      )
    ContextHandoff(workspace~, input~, cursor~, budget~) =>
      k15_cli_result(build_cli_handoff(workspace, input, cursor, budget))
    KgSettled(workspace~, tree~, head~) =>
      k15_cli_result(query_cli_settled(workspace, tree, head))
    K15Migrate(workspace~, input~) =>
      k15_cli_result(build_cli_migration(workspace, input))
    KgIngest(
      workspace~,
      input~,
      hydrate~,
      mount~,
      allow_empty_reset~,
      owner_ack~,
      json~
    ) =>
      handle_kg_ingest(
        workspace,
        input,
        hydrate,
        mount,
        allow_empty_reset,
        owner_ack,
        json,
      )
    KgQuery(
      workspace~,
      kind~,
      node~,
      dst~,
      class_name~,
      relation~,
      hops~,
      limit~,
      deadline_ms~,
      json~
    ) =>
      handle_kg_query(
        workspace,
        kind,
        node,
        dst,
        class_name,
        relation,
        hops,
        limit,
        deadline_ms,
        json,
      )
    KgSyncCell(
      workspace~,
      cell_id~,
      wave~,
      status~,
      artifacts~,
      receipts~,
      timestamp_ms~,
      summary~,
      hydrate~,
      mount~,
      state_dir~,
      json~
    ) =>
      handle_kg_sync_cell(
        workspace,
        cell_id,
        wave,
        status,
        artifacts,
        receipts,
        timestamp_ms,
        summary,
        hydrate,
        mount,
        state_dir,
        json,
      )
    Bench(chunks~, queries~, mount~, json~) =>
      handle_bench(chunks, queries, mount, json)
    CaInit(
      state_dir~,
      instance_id~,
      vault_locked~,
      owner_principal~,
      vault_cmd~,
      json~
    ) =>
      handle_ca_init(
        state_dir,
        instance_id,
        vault_locked,
        owner_principal,
        vault_cmd,
        json,
      )
    CaStatus(state_dir~, json~) => handle_ca_status(state_dir, json)
    TenantBootstrap(
      state_dir~,
      tenant~,
      workspace~,
      mount~,
      ssd_only~,
      vault_cmd~,
      json~
    ) =>
      handle_tenant_bootstrap(
        state_dir, tenant, workspace, mount, ssd_only, vault_cmd, json,
      )
    Enroll(
      state_dir~,
      tenant~,
      workspace~,
      session~,
      role~,
      vault_cmd~,
      json~
    ) =>
      handle_enroll(state_dir, tenant, workspace, session, role, vault_cmd, json)
    SeatIssueBatch(state_dir~, tenant~, workspace~, seats~, vault_cmd~, json~) =>
      handle_seat_issue_batch(state_dir, tenant, workspace, seats, vault_cmd, json)
    Renew(state_dir~, tenant~, workspace~, session~, vault_cmd~, json~) =>
      handle_renew(state_dir, tenant, workspace, session, vault_cmd, json)
    Transfer(
      state_dir~,
      tenant~,
      workspace~,
      from_session~,
      to_session~,
      vault_cmd~,
      json~
    ) =>
      handle_transfer(
        state_dir,
        tenant,
        workspace,
        from_session,
        to_session,
        vault_cmd,
        json,
      )
    MigrateCutover(
      state_dir~,
      owner_principal~,
      instance_id~,
      workspaces~,
      json~
    ) =>
      handle_migrate_cutover(
        state_dir, owner_principal, instance_id, workspaces, json,
      )
    DaemonServe(
      socket~,
      state_dir~,
      max_requests~,
      accept_timeout_ms~,
      io_timeout_ms~,
      json~
    ) =>
      handle_daemon_serve(
        socket,
        state_dir,
        max_requests,
        accept_timeout_ms,
        io_timeout_ms,
        json,
      )
    Help(topic~) => handle_help(topic)
  }
}

///|
fn run_cli(args : Array[String]) -> CliOutput {
  let (hoisted_state_dir, cleaned_args) = match extract_global_state_dir(args) {
    Ok(pair) => pair
    Err(e) => return cli_err(e, is_k15_command(args) || argv_has_json(args))
  }
  match parse_cli_args(args) {
    Ok(cmd) =>
      match hoisted_state_dir {
        Some(dir) => {
          let prev = cli_state_root_override.val
          cli_state_root_override.val = dir
          defer {
            cli_state_root_override.val = prev
          }
          dispatch_command(cmd)
        }
        None => dispatch_command(cmd)
      }
    Err(e) => cli_err(e, is_k15_command(cleaned_args) || argv_has_json(args))
  }
}

///|
fn main {
  let out = run_cli(get_process_args())
  if out.stdout.length() > 0 {
    println(out.stdout)
  }
  if out.stderr.length() > 0 {
    write_stderr_line(out.stderr)
  }
  if out.exit_code != EXIT_OK {
    ffi_exit(out.exit_code)
  }
}
